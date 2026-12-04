require 'rails_helper'

# The Saldos screen hides the tabs of kleerers whose total balance is zero,
# so the kleerers list carries each kleerer's current total.
RSpec.describe 'Kleerers list', type: :request do
  let(:admin) { User.create!(name: 'Admin', email: 'admin-kleerers@example.com', password: 'una-clave-larga-123', admin: true) }
  let(:option) { Option.create!(name: 'opt-kleerers', value: 1) }
  let(:headers) do
    { 'Authorization' => "Bearer #{JwtService.encode(user_id: admin.id, exp: 1.hour.from_now.to_i)}" }
  end

  before { Rack::Attack.reset! }

  def add_saldo(kleerer, amount)
    Saldo.create!(kleerer: kleerer, amount: amount, concept: 'c', reference: 'r')
  end

  def listed(name)
    JSON.parse(response.body)['response'].find { |k| k['name'] == name }
  end

  it 'includes each kleerer total balance, zero when it nets out or has no saldos' do
    with_balance = Kleerer.create!(name: 'ConSaldo', option: option)
    netted_out = Kleerer.create!(name: 'EnCero', option: option)
    Kleerer.create!(name: 'SinSaldos', option: option)
    add_saldo(with_balance, 1500.5)
    add_saldo(with_balance, -500)
    add_saldo(netted_out, 300)
    add_saldo(netted_out, -300)

    get '/api/v1/kleerers/', headers: headers

    expect(response).to have_http_status(:ok)
    expect(listed('ConSaldo')['saldo_total'].to_d).to eq(1000.5)
    expect(listed('EnCero')['saldo_total'].to_d).to eq(0)
    expect(listed('SinSaldos')['saldo_total'].to_d).to eq(0)
    expect(listed('ConSaldo').keys).to include('id', 'name', 'option')
  end

  it 'rounds the total to cents, so a sub-cent remainder counts as zero' do
    residue = Kleerer.create!(name: 'Residuo', option: option)
    one_cent = Kleerer.create!(name: 'UnCentavo', option: option)
    add_saldo(residue, 68_911_572.534)
    add_saldo(residue, -68_911_572.53)
    add_saldo(one_cent, 0.006)

    get '/api/v1/kleerers/', headers: headers

    expect(listed('Residuo')['saldo_total'].to_d).to eq(0)
    expect(listed('UnCentavo')['saldo_total'].to_d).to eq(0.01)
  end

  it 'keeps excluding KleerCo from the filtered list' do
    Kleerer.create!(name: 'KleerCo', option: option)
    Kleerer.create!(name: 'Otro', option: option)

    get '/api/v1/kleerers/filter', headers: headers

    names = JSON.parse(response.body)['response'].map { |k| k['name'] }
    expect(names).to include('Otro')
    expect(names).not_to include('KleerCo')
  end
end
