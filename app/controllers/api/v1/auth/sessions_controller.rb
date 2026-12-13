module Api
  module V1
    module Auth
      class SessionsController < ApplicationController
        include BrowserSessionCookies

        before_action :require_auth_context
        rescue_from ActiveRecord::ActiveRecordError, Authentication::Configuration::Invalid, with: :unavailable

        def create
          email, password, ip = request.env.delete("capsule.auth.login")
          retry_after = Authentication::RateLimiter.new(configuration).reserve(ip: ip, email: email)
          if retry_after
            response.set_header("Retry-After", retry_after.to_s)
            return failure(429)
          end

          issuance = manager.login(email, password, previous_token: request.cookies[session_cookie])
          unless issuance
            return failure(401, code: "invalid_credentials", message: "Credenciais inválidas.")
          end

          return render_mfa_pending(issuance) if issuance.is_a?(Mfa::SignIn::Pending)

          session, token, csrf = issuance
          issue_cookies(session, token, csrf)
          render_user(session.user)
        end

        def show
          return failure(401) unless current_session

          current_session.touch_activity(configuration)
          render_user(current_session.user)
        end

        def destroy
          if current_session
            unless Authentication::SessionToken.csrf_valid?(current_session, request.headers["X-CSRF-Token"])
              return failure(403)
            end
            current_session.revoke
          end

          clear_cookies
          head :no_content
        end

        private

        def require_auth_context
          failure(403) unless configuration
        end

        def configuration
          request.env["capsule.auth.configuration"]
        end

        def manager
          @manager ||= Authentication::CustomerSessions.new(configuration)
        end

        def current_session
          @current_session ||= manager.resolve(request.cookies[session_cookie])
        end

        def render_user(user)
          render json: { user: { id: user.id, name: user.name } }
        end

        def failure(status, **details)
          render json: AuthenticationHttp.error(status, **details), status: status
        end

        def unavailable
          failure(503)
        end
      end
    end
  end
end
