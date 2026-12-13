require "timeout"

module Api
  module V1
    class HealthController < ApplicationController
      def live
        render json: { status: "ok" }
      end

      def ready
        Timeout.timeout(2, Timeout::Error) do
          ActiveRecord::Base.connection_pool.with_connection do |connection|
            connection.select_value("SELECT 1")
          rescue Timeout::Error
            connection.disconnect!
            raise
          end
        end

        render json: { status: "ok" }
      rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::StatementInvalid, PG::Error, Timeout::Error
        render json: { status: "unavailable" }, status: :service_unavailable
      end
    end
  end
end
