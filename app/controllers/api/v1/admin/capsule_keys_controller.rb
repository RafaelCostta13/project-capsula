module Api
  module V1
    module Admin
      class CapsuleKeysController < BaseController
        Custody = CapsuleCryptography::KeyCustody

        before_action :require_key_session

        rescue_from Custody::InvalidInput, with: :invalid_input
        rescue_from Custody::Conflict, with: :key_conflict
        rescue_from Custody::Unavailable, with: :key_unavailable
        rescue_from Custody::ConfigurationUnavailable, with: :configuration_unavailable
        rescue_from Administration::Flow::Denied, with: :key_denied
        rescue_from Administration::Flow::CapsuleNotFound, with: :capsule_missing
        rescue_from Administration::Flow::CapsuleParametersMissing, with: :parameters_missing

        def create
          return capsule_missing unless Custody::UUID.match?(capsule_id)

          result, created = flow.provision_capsule_key(@session, capsule_id, input:, proof: request.headers["X-Admin-Authorization"])
          render json: result, status: created ? :created : :ok
        end

        def show
          result = flow.with_session(@session, Administration::Policy::KEY_STATUS) do
            parameters = Custody.parameters!(capsule_id)
            record = CapsuleOperationalKey.select(:created_at).find_by(capsule_key_parameter: parameters)
            Custody.status(parameters, record)
          end
          render json: result
        end

        private

        def require_key_session
          require_session(csrf: false)
          return if performed? || action_name != "create"

          unless Authentication::SessionToken.csrf_valid?(@session, request.headers["X-CSRF-Token"])
            rejected(403, "capsule_key_denied")
          end
        end

        def capsule_id
          params[:id].to_s
        end

        def invalid_authentication
          rejected(401, "invalid_admin_authentication")
        end

        def invalid_input
          rejected(422, "invalid_admin_input")
        end

        def key_denied
          rejected(403, "capsule_key_denied")
        end

        def capsule_missing
          rejected(404, "capsule_not_found")
        end

        def parameters_missing
          rejected(409, "crypto_parameters_missing")
        end

        def key_conflict
          rejected(409, "capsule_key_conflict")
        end

        def key_unavailable
          rejected(503, "capsule_key_unavailable")
        end

        def configuration_unavailable
          rejected(503, "capsule_key_unavailable", event: "capsule_key_config_unavailable")
        end

        def rejected(status, code, event: code)
          if ApiProfile.custody? && Custody::UUID.match?(capsule_id)
            audit.record(event, admin: @session&.admin_user, resource: Capsule.new(id: capsule_id),
              outcome: status == 503 ? "failure" : "denied")
          end
          failure(status, code:)
        rescue ActiveRecord::ActiveRecordError
          Rails.logger.warn("Falha na auditoria de custódia #{request.env['capsule.admin.correlation']}")
          failure(503)
        end
      end
    end
  end
end
