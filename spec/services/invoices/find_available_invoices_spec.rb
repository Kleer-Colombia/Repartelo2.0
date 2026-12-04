require 'rails_helper'
require 'support/sales_invoice_helpers'

describe FindAvailableInvoices do
  include ActiveSupport::Testing::TimeHelpers

  def numbers
    command = FindAvailableInvoices.new(sync: false).call
    expect(command).to be_success
    command.result[:invoices].map { |invoice| invoice[:number] }
  end

  it 'muestra las de los últimos 12 meses no anuladas y no usadas al 100%' do
    create_sales_invoice('A1')
    create_sales_invoice('A2', annulled_by: 'Nota crédito 1')
    create_sales_invoice('A3', issue_date: Date.current - 400)
    used = create_sales_invoice('A4')
    use_in_balance(create_balance, used, percentage: 100)

    expect(numbers).to eq ['A1']
  end

  it 'incluye las usadas en parte aunque sean viejas, con el porcentaje usado' do
    old = create_sales_invoice('B1', issue_date: Date.current - 600)
    use_in_balance(create_balance, old, percentage: 40)

    result = FindAvailableInvoices.new(sync: false).call.result[:invoices]
    expect(result.map { |i| [i[:number], i[:percentageUsed]] }).to eq [['B1', 40.0]]
  end

  it 'el corte de los 12 meses se calcula en hora de Colombia' do
    # 2026-12-05 02:00 UTC es el 4 de diciembre a las 21:00 en Colombia: el
    # corte es el 2025-12-04 (en UTC daría el 5 y dejaría afuera la primera).
    travel_to(Time.find_zone('UTC').parse('2026-12-05 02:00')) do
      create_sales_invoice('C1', issue_date: Date.new(2025, 12, 4))
      create_sales_invoice('C2', issue_date: Date.new(2025, 12, 3))
      expect(numbers).to eq ['C1']
    end
  end
end
