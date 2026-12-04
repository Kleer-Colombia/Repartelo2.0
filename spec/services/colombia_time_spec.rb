require 'rails_helper'

describe ColombiaTime do
  include ActiveSupport::Testing::TimeHelpers

  it 'el día y la hora son los de Colombia aunque el servidor esté en UTC' do
    # 2027-01-01 03:00 UTC es el 31 de diciembre de 2026 a las 22:00 en Colombia.
    travel_to(Time.find_zone('UTC').parse('2027-01-01 03:00')) do
      expect(ColombiaTime.today).to eq Date.new(2026, 12, 31)
      expect(ColombiaTime.now.hour).to eq 22
      expect(ColombiaTime.now.utc_offset).to eq(-5 * 3600)
    end
  end
end
