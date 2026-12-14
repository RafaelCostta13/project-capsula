module Api
  module V1
    module Admin
      class BaseController < ApplicationController
        include BrowserSessionCookies

        class InvalidInput < StandardError; end

        before_action :require_admin_profile
        around_action :handle_unavailable

        rescue_from InvalidInput, with: :invalid_input
        rescue_from Administration::Flow::Invalid, with: :invalid_authentication
        rescue_from Administration::Flow::Denied, with: :denied
        rescue_from Administration::Flow::Conflict, with: :invalid_input
        rescue_from ContactVerification::Challenges::RateLimited, with: :rate_limited

        private

        def require_admin_profile
          failure(404) unless ApiProfile.private_http? && configuration
        end

        def require_session(csrf:)
          @session = flow.resolve_session(request.cookies[session_cookie])
          return invalid_authentication unless @session

          if csrf && !Authentication::SessionToken.csrf_valid?(@session, request.headers["X-CSRF-Token"])
            failure(403)
          end
        end

        def cookie_namespace
          "admin_"
        end

        def configuration
          request.env["capsule.auth.configuration"]
        end

        def audit
          @audit ||= Administration::Audit.new(correlation: request.env.fetch("capsule.admin.correlation"))
        end

        def flow
          @flow ||= Administration::Flow.new(configuration, audit)
        end

        def input(keys = nil)
          payload = request.env.fetch("capsule.admin.input").first
          raise InvalidInput if keys && payload.keys.sort != keys

          payload
        end

        def ip
          request.env.fetch("capsule.admin.input").last
        end

        def failure(status, **details)
          render json: AuthenticationHttp.error(status, **details), status: status
        end

        def invalid_input
          failure(422, code: "invalid_admin_input", message: "Dados administrativos inválidos.")
        end

        def invalid_authentication
          failure(401, code: "invalid_admin_authentication", message: "Autenticação administrativa inválida.")
        end

        def denied
          audit.record("authorization_denied", admin: @session&.admin_user, outcome: "denied", resource: @session)
          failure(403)
        rescue ActiveRecord::ActiveRecordError
          failure(503)
        end

        def rate_limited(error)
          response.set_header("Retry-After", error.wait.to_s)
          failure(429)
        end

        def handle_unavailable
          yield
        rescue ActiveRecord::ActiveRecordError, Authentication::Configuration::Invalid
          failure(503)
        end
      end
    end
  end
end
