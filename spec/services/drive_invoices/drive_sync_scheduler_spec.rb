require 'rails_helper'

describe DriveSyncScheduler do
  include ActiveSupport::Testing::TimeHelpers

  let(:schedule) { DriveSyncSchedule.new(every_minutes: '5', hours: '7-19', days: '1-5') }
  # Viernes 2026-12-04 a las 10:00 en Colombia (15:00 UTC): dentro de la franja.
  let(:inside) { Time.find_zone('UTC').parse('2026-12-04 15:00') }
  # Sábado 2026-12-05 a las 10:00 en Colombia: fuera de la franja.
  let(:outside) { Time.find_zone('UTC').parse('2026-12-05 15:00') }

  def finished_run(mode, at, summary = {})
    DriveSyncRun.create!(mode: mode, started_at: at, finished_at: at, summary: summary)
  end

  # Una lectura falsa del Drive que deja su corrida como la real.
  def expect_read
    sync = instance_double(DriveInvoiceSync)
    expect(DriveInvoiceSync).to receive(:new).with(mode: 'incremental').and_return(sync)
    expect(sync).to receive(:call) do
      finished_run('incremental', Time.current, 'new_invoices' => 1, 'folders_listed' => 32)
    end
  end

  before do
    allow(DriveInvoiceSync).to receive(:configured?).and_return(true)
  end

  around { |example| travel_to(inside) { example.run } }

  describe '.tick' do
    before { finished_run('full', 3.days.ago) }

    it 'lee dentro de la franja si la última lectura tiene más del intervalo' do
      finished_run('incremental', 6.minutes.ago)
      expect_read
      expect(described_class.tick(schedule, now: inside)).to be_a DriveSyncRun
    end

    it 'no lee si la última lectura es más nueva que el intervalo' do
      finished_run('incremental', 4.minutes.ago)
      expect(DriveInvoiceSync).not_to receive(:new)
      expect(described_class.tick(schedule, now: inside)).to be_nil
    end

    it 'no lee fuera de la franja (sábado)' do
      finished_run('incremental', 2.days.ago)
      expect(DriveInvoiceSync).not_to receive(:new)
      expect(described_class.tick(schedule, now: outside)).to be_nil
    end

    it 'no lee si otro proceso tiene el turno' do
      finished_run('incremental', 1.hour.ago)
      other = ActiveRecord::Base.connection_pool.checkout
      begin
        expect(other.select_value("SELECT pg_try_advisory_lock(#{DriveSyncScheduler::LOCK_KEY})")).to be true
        expect(DriveInvoiceSync).not_to receive(:new)
        expect(described_class.tick(schedule, now: inside)).to be_nil
      ensure
        other.execute("SELECT pg_advisory_unlock(#{DriveSyncScheduler::LOCK_KEY})")
        ActiveRecord::Base.connection_pool.checkin(other)
      end
    end

    it 'suelta el turno al terminar: la vuelta siguiente puede leer' do
      finished_run('incremental', 1.hour.ago)
      expect_read
      described_class.tick(schedule, now: inside)
      # Desde otra conexión: en la misma, el lock de Postgres es reentrante.
      other = ActiveRecord::Base.connection_pool.checkout
      begin
        expect(other.select_value("SELECT pg_try_advisory_lock(#{DriveSyncScheduler::LOCK_KEY})")).to be true
        other.execute("SELECT pg_advisory_unlock(#{DriveSyncScheduler::LOCK_KEY})")
      ensure
        ActiveRecord::Base.connection_pool.checkin(other)
      end
    end

    it 'un error de la lectura queda en el log y no corta el reloj' do
      finished_run('incremental', 1.hour.ago)
      allow(DriveInvoiceSync).to receive(:new).and_raise(RuntimeError, 'Drive caído')
      expect(Rails.logger).to receive(:error).with(/reloj: RuntimeError: Drive caído/)
      expect(described_class.tick(schedule, now: inside)).to be_nil
    end

    it 'borra las lecturas incrementales de más de 90 días, pero nunca la carga completa' do
      old_full = finished_run('full', 200.days.ago)
      old = finished_run('incremental', 100.days.ago)
      recent = finished_run('incremental', 1.hour.ago)
      expect_read
      described_class.tick(schedule, now: inside)
      expect(DriveSyncRun.exists?(old.id)).to be false
      expect(DriveSyncRun.exists?(recent.id)).to be true
      expect(DriveSyncRun.exists?(old_full.id)).to be true
    end
  end

  it 'no lee por reloj antes de la carga completa' do
    expect(DriveInvoiceSync).not_to receive(:new)
    expect(described_class.tick(schedule, now: inside)).to be_nil
  end

  describe '.kick (al iniciar sesión)' do
    it 'encola la lectura en segundo plano' do
      expect { described_class.kick }.to have_enqueued_job(DriveSyncJob)
    end

    it 'sin Drive configurado no encola nada' do
      allow(DriveInvoiceSync).to receive(:configured?).and_return(false)
      expect { described_class.kick }.not_to have_enqueued_job(DriveSyncJob)
    end

    it 'la lectura del login se hace a cualquier hora si la última tiene más de 2 minutos' do
      travel_back
      travel_to(outside) # sábado; el `around` vuelve el reloj al terminar
      finished_run('full', 3.days.ago)
      finished_run('incremental', 3.minutes.ago)
      expect_read
      DriveSyncJob.perform_now
    end

    it 'la lectura del login no repite una de hace menos de 2 minutos' do
      finished_run('full', 3.days.ago)
      finished_run('incremental', 1.minute.ago)
      expect(DriveInvoiceSync).not_to receive(:new)
      DriveSyncJob.perform_now
    end
  end

  describe '.start' do
    it 'apagado no arranca ningún hilo' do
      expect(Thread).not_to receive(:new)
      expect(described_class.start(DriveSyncSchedule.new(every_minutes: nil))).to be_nil
    end

    it 'sin Drive configurado no arranca' do
      allow(DriveInvoiceSync).to receive(:configured?).and_return(false)
      expect(Thread).not_to receive(:new)
      expect(described_class.start(schedule)).to be_nil
    end

    it 'con configuración inválida no arranca y lo deja en el log' do
      stub_const('ENV', ENV.to_h.merge('DRIVE_SYNC_EVERY_MINUTES' => '5', 'DRIVE_SYNC_HOURS' => '19-7'))
      expect(Rails.logger).to receive(:error).with(/configuración inválida: DRIVE_SYNC_HOURS/)
      expect(Thread).not_to receive(:new)
      expect(described_class.start).to be_nil
    end
  end
end
