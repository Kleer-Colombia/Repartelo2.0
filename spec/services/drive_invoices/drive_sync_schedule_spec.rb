require 'rails_helper'

# El servidor corre en UTC: los horarios se prueban con horas UTC y se
# comprueba que la franja se interpreta en hora de Colombia (UTC−5).
describe DriveSyncSchedule do
  let(:schedule) { described_class.new(every_minutes: '5', hours: '7-19', days: '1-5') }

  def utc(text)
    Time.find_zone('UTC').parse(text)
  end

  describe '#within? (2026-12-04 es viernes)' do
    {
      '2026-12-04 11:59' => false, # 6:59 del viernes en Colombia
      '2026-12-04 12:00' => true,  # 7:00
      '2026-12-04 23:59' => true,  # 18:59
      '2026-12-05 00:00' => false, # 19:00 del viernes (en UTC ya es sábado)
      '2026-12-05 00:30' => false, # 19:30 del viernes
      '2026-12-05 12:00' => false, # 7:00 del sábado
      '2026-12-07 12:00' => true,  # 7:00 del lunes
      '2026-12-07 04:30' => false  # 23:30 del domingo (en UTC ya es lunes)
    }.each do |at, expected|
      it "#{at} UTC → #{expected ? 'dentro' : 'fuera'}" do
        expect(schedule.within?(utc(at))).to be expected
      end
    end

    it 'da lo mismo la zona en que venga la hora' do
      expect(schedule.within?(Time.find_zone('America/Bogota').parse('2026-12-04 07:00'))).to be true
      expect(schedule.within?(Time.find_zone('Asia/Tokyo').parse('2026-12-05 08:59'))).to be true  # 18:59 del viernes en Colombia
      expect(schedule.within?(Time.find_zone('Asia/Tokyo').parse('2026-12-05 09:00'))).to be false # 19:00 del viernes en Colombia
    end
  end

  it 'se apaga con el intervalo vacío o 0' do
    expect(described_class.new(every_minutes: nil)).not_to be_enabled
    expect(described_class.new(every_minutes: '0')).not_to be_enabled
    expect(schedule).to be_enabled
    expect(schedule.every).to eq 5.minutes
  end

  it 'toma valores por defecto de lunes a viernes de 7 a 19' do
    from_env = described_class.from_env('DRIVE_SYNC_EVERY_MINUTES' => '5')
    expect(from_env.hours).to eq(7...19)
    expect(from_env.days).to eq [1, 2, 3, 4, 5]
  end

  it 'acepta días como lista y rangos combinados' do
    expect(described_class.new(every_minutes: '5', days: '1-5,6').days).to eq [1, 2, 3, 4, 5, 6]
    expect(described_class.new(every_minutes: '5', days: '1, 3,5').days).to eq [1, 3, 5]
  end

  it 'rechaza configuraciones inválidas' do
    expect { described_class.new(every_minutes: 'cinco') }.to raise_error(ArgumentError, /EVERY_MINUTES/)
    expect { described_class.new(every_minutes: '5', hours: '19-7') }.to raise_error(ArgumentError, /HOURS/)
    expect { described_class.new(every_minutes: '5', hours: '7-25') }.to raise_error(ArgumentError, /HOURS/)
    expect { described_class.new(every_minutes: '5', days: '0-5') }.to raise_error(ArgumentError, /DAYS/)
    expect { described_class.new(every_minutes: '5', days: '') }.to raise_error(ArgumentError, /DAYS/)
  end

  it 'se describe para el log' do
    expect(schedule.to_s).to eq 'cada 5 min, de 7:00 a 19:00, días 1,2,3,4,5 (hora de Colombia)'
  end
end
