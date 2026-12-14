module Api
  module V1
    module Admin
      class NonceStatusController < BaseController
        before_action { require_session(csrf: false) }

        rescue_from Administration::Flow::CapsuleNotFound, with: :missing
        rescue_from CapsuleCryptography::NonceAuthority::Unavailable, with: :unavailable

        def show
          status = flow.with_session(@session, Administration::Policy::NONCE_STATUS) do
            CapsuleCryptography::NonceAuthority.status(params[:id].to_s)
          end
          render json: status
        end

        private

        def missing
          failure(404, code: "capsule_not_found")
        end

        def unavailable
          failure(503, code: "nonce_authority_unavailable")
        end
      end
    end
  end
end
