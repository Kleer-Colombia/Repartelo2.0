# Cuándo se lee el Drive por reloj (DriveSyncScheduler), en hora de Colombia.
# Se configura con variables de entorno (config/deploy.yml):
#
#   DRIVE_SYNC_EVERY_MINUTES  cada cuántos minutos. Vacío o 0: apagado.
#   DRIVE_SYNC_HOURS          franja "desde-hasta" en horas enteras; "7-19" es
#                             de 7:00 a 18:59. Por defecto, 7-19.
#   DRIVE_SYNC_DAYS           días ISO (1 = lunes … 7 = domingo), como rango
#                             o lista: "1-5", "1,3,5", "1-5,6". Por defecto, 1-5.
#
# Una configuración inválida levanta ArgumentError: el reloj no arranca y lo
# deja en el log, pero la app sigue funcionando.
class DriveSyncSchedule
  DEFAULT_HOURS = '7-19'.freeze
  DEFAULT_DAYS = '1-5'.freeze

  attr_reader :every, :hours, :days

  def self.from_env(env = ENV)
    new(every_minutes: env['DRIVE_SYNC_EVERY_MINUTES'],
        hours: env['DRIVE_SYNC_HOURS'].presence || DEFAULT_HOURS,
        days: env['DRIVE_SYNC_DAYS'].presence || DEFAULT_DAYS)
  end

  def initialize(every_minutes:, hours: DEFAULT_HOURS, days: DEFAULT_DAYS)
    @every = parse_every(every_minutes.to_s.strip)
    @hours = parse_hours(hours.to_s.strip)
    @days = parse_days(days.to_s.strip)
  end

  def enabled?
    !every.nil?
  end

  # ¿`time` (en cualquier zona) cae dentro de la franja, en hora de Colombia?
  def within?(time)
    local = time.in_time_zone(ColombiaTime::ZONE)
    days.include?(local.to_date.cwday) && hours.cover?(local.hour)
  end

  def to_s
    return 'apagada' unless enabled?

    "cada #{every.to_i / 60} min, de #{hours.first}:00 a #{hours.last}:00, días #{days.join(',')} (hora de Colombia)"
  end

  private

  def parse_every(value)
    return nil if value.empty? || value == '0'
    raise ArgumentError, "DRIVE_SYNC_EVERY_MINUTES inválido: #{value.inspect}" unless value.match?(/\A\d+\z/)

    value.to_i.minutes
  end

  def parse_hours(value)
    match = value.match(/\A(\d{1,2})-(\d{1,2})\z/)
    from, to = match && [match[1].to_i, match[2].to_i]
    raise ArgumentError, "DRIVE_SYNC_HOURS inválido: #{value.inspect}" unless from && from < to && to <= 24

    from...to
  end

  def parse_days(value)
    days = value.split(',').flat_map do |item|
      match = item.strip.match(/\A([1-7])(?:-([1-7]))?\z/)
      raise ArgumentError, "DRIVE_SYNC_DAYS inválido: #{value.inspect}" unless match

      (match[1].to_i..(match[2] || match[1]).to_i).to_a
    end
    raise ArgumentError, "DRIVE_SYNC_DAYS inválido: #{value.inspect}" if days.empty?

    days.uniq.sort
  end
end
