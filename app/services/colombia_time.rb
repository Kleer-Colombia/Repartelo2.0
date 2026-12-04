# Hora de Colombia, siempre explícita.
#
# El servidor, el contenedor, Rails y Postgres corren en UTC (verificado en
# producción el 2026-12-04) y la app no configura `config.time_zone`: "hoy" o
# "las 7" calculados sin zona serían los de UTC, cinco horas adelante. Por eso
# todo lo que dependa del día o la hora local pasa por acá. Colombia no tiene
# horario de verano, pero se usa el nombre de la zona y no un desfase fijo.
module ColombiaTime
  ZONE = 'America/Bogota'.freeze

  def self.now
    Time.current.in_time_zone(ZONE)
  end

  def self.today
    now.to_date
  end
end
