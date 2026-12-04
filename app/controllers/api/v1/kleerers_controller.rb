module Api
  module V1
    #TODO cached this service
    class KleerersController < ApiController

      def find_all
        send_response(prepare_info(Kleerer.all))
      end

      def find_without_co
        send_response(prepare_info(Kleerer.where.not(name: 'KleerCo')))
      end

      #TODO: function to find just kleerCo

      private

      # saldo_total: current total balance of each kleerer (sum of all its
      # saldos), computed in one grouped query and rounded to cents, as the
      # screen shows it. The Saldos screen uses it to hide the tabs of
      # kleerers whose total is zero, so a sub-cent remainder left by
      # distribution percentages (shown as $0,00) counts as zero.
      def prepare_info(kleerers)
        totals = Saldo.group(:kleerer_id).sum(:amount)
        data = []
        kleerers.each do |kleerer|
          kjson = {}
          kjson['id'] =  kleerer.id
          kjson['name'] =  kleerer.name
          kjson['option'] =  kleerer.option.name
          kjson['saldo_total'] = totals.fetch(kleerer.id, 0).round(2)
          data << kjson
        end
        data
      end
    end
  end
end
