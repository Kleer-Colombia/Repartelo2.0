# Lectura del Drive de contabilidad sin que nadie la pida, para que "Buscar
# factura" y Pagos ya tengan las facturas nuevas cuando se abren:
#
#   - por reloj: cada DRIVE_SYNC_EVERY_MINUTES, dentro de la franja de
#     DriveSyncSchedule (hora de Colombia);
#   - al iniciar sesión (`kick`, desde el login), a cualquier hora, si la
#     última lectura tiene más de LOGIN_MIN_AGE.
#
# El reloj es un hilo dentro de cada proceso de Puma (se arranca desde
# config/puma.rb), que se fija una vez por minuto si toca leer. Los procesos
# no se pisan: el turno se toma con un advisory lock de Postgres y, ya con el
# turno, se lee solo si la última lectura terminada es más vieja que el
# intervalo. Antes de la carga completa (facturas:sync_drive_full) no lee,
# igual que DriveInvoiceSync.run_if_stale.
class DriveSyncScheduler
  TICK_SECONDS = 60
  TICK_JITTER_SECONDS = 10
  LOCK_KEY = 72_633_002
  LOGIN_MIN_AGE = 2.minutes
  # Las lecturas incrementales viejas se borran; la carga completa no, porque
  # DriveInvoiceSync.full_sync_done? la necesita.
  KEEP_INCREMENTAL_RUNS = 90.days

  class << self
    # Arranca el reloj en este proceso (una sola vez). Devuelve el hilo, o nil
    # si está apagado o mal configurado.
    def start(schedule = nil)
      schedule ||= DriveSyncSchedule.from_env
      return log(:info, 'lectura periódica apagada (falta DRIVE_SYNC_EVERY_MINUTES)') && nil unless schedule.enabled?
      return log(:warn, 'lectura periódica apagada: el Drive no está configurado') && nil unless DriveInvoiceSync.configured?
      return @thread if @thread&.alive?

      log :info, "lectura periódica #{schedule} (proceso #{Process.pid})"
      @thread = Thread.new { loop_forever(schedule) }
    rescue ArgumentError => e
      log :error, "lectura periódica apagada por configuración inválida: #{e.message}"
      nil
    end

    # Una vuelta del reloj. Devuelve la lectura hecha, o nil.
    def tick(schedule, now: Time.current)
      return nil unless schedule.within?(now)

      run_if_older_than(schedule.every, reason: 'reloj')
    end

    # Al iniciar sesión: lee en segundo plano, sin demorar el login.
    def kick
      DriveSyncJob.perform_later if DriveInvoiceSync.configured?
    rescue StandardError => e
      log :error, "no se pudo encolar la lectura al iniciar sesión: #{e.class}: #{e.message}"
    end

    # Lee el Drive si la última lectura terminada tiene más de `max_age` y
    # nadie más está leyendo por reloj o por login. Devuelve la lectura, o nil.
    def run_if_older_than(max_age, reason:)
      return nil unless DriveInvoiceSync.configured? && DriveInvoiceSync.full_sync_done?

      Rails.application.executor.wrap do
        ActiveRecord::Base.connection_pool.with_connection do
          with_turn { read(reason) if DriveInvoiceSync.stale?(max_age) }
        end
      end
    rescue StandardError => e
      log :error, "#{reason}: #{e.class}: #{e.message}"
      nil
    end

    private

    def loop_forever(schedule)
      Thread.current.name = 'drive-sync' if Thread.current.respond_to?(:name=)
      loop do
        sleep(TICK_SECONDS + rand(TICK_JITTER_SECONDS))
        tick(schedule)
      end
    end

    def read(reason)
      run = DriveInvoiceSync.new(mode: 'incremental').call
      summary = run.summary || {}
      log :info, "#{reason}: #{summary['new_invoices']} nuevas, #{summary['folders_listed']} carpetas, " \
                 "#{(run.finished_at - run.started_at).round(1)} s#{" ERROR #{run.error}" if run.error}"
      DriveSyncRun.where(mode: 'incremental').where('started_at < ?', KEEP_INCREMENTAL_RUNS.ago).delete_all
      run
    end

    # Ejecuta el bloque solo si consigue el turno; si otro proceso lo tiene,
    # no espera. El lock es de la conexión, que es la misma durante el bloque.
    def with_turn
      connection = ActiveRecord::Base.connection
      return nil unless connection.select_value("SELECT pg_try_advisory_lock(#{LOCK_KEY})")

      begin
        yield
      ensure
        connection.execute("SELECT pg_advisory_unlock(#{LOCK_KEY})")
      end
    end

    def log(level, message)
      Rails.logger.public_send(level, "[DriveSyncScheduler] #{message}")
      true
    end
  end
end
