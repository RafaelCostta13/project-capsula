module Api
  module V1
    module Auth
      class MfaController < ApplicationController
        include BrowserSessionCookies

        UUID = /\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/

        before_action :require_mfa_context
        around_action :handle_unavailable
        before_action :require_source, except: :complete

        rescue_from Mfa::Management::Invalid, with: :invalid_proof
        rescue_from ContactVerification::Challenges::RateLimited, with: :rate_limited

        def show
          render json: { mfa: manager.status }
        end

        def email_challenge
          body, ip = input
          email = Authentication::LoginEmail.normalize(body["email"])
          purpose = body["purpose"]
          return invalid_input unless body.keys.sort == %w[email purpose] && email && Mfa::EmailProofs.purpose?(purpose)

          id = manager.issue_email(email:, purpose:, ip:)
          render json: { challenge: { id: id } }, status: :accepted
        end

        def setup
          body, ip = input
          return invalid_input unless body.keys.sort == %w[challenge_id code password] && email_fields?(body)

          result = manager.setup(password: body["password"], challenge_id: body["challenge_id"], code: body["code"], ip:)
          render_setup(result)
        end

        def replace
          body, ip = input
          proof = second_factor(body.except("password"))
          return invalid_input unless proof && valid_password?(body["password"])

          render_setup(manager.replace(password: body["password"], **proof, ip:))
        end

        def confirm_setup
          body, ip = input
          return invalid_input unless body.keys.sort == %w[setup_id totp] && uuid?(body["setup_id"]) && otp?(body["totp"])

          codes = manager.confirm(setup_id: body["setup_id"], totp: body["totp"], ip:)
          return invalid_proof unless codes

          clear_authentication_cookies
          render json: { recovery_codes: codes }, status: :created
        end

        def renew
          body, ip = input
          unless body.keys.sort == %w[password totp] && valid_password?(body["password"]) && otp?(body["totp"])
            return invalid_input
          end

          codes = manager.renew(password: body["password"], totp: body["totp"], ip:)
          return invalid_proof unless codes

          render json: { recovery_codes: codes }, status: :created
        end

        def disable
          body, ip = input
          return invalid_input unless body.keys.sort == %w[challenge_id code password totp] && email_fields?(body) && otp?(body["totp"])

          success = manager.disable(password: body["password"], challenge_id: body["challenge_id"],
            code: body["code"], totp: body["totp"], ip:)
          return invalid_proof unless success

          clear_authentication_cookies
          head :no_content
        end

        def proof
          body, ip = input
          return invalid_input unless body.keys.sort == %w[purpose totp] && body["purpose"] == Mfa::Grants::PURPOSE && otp?(body["totp"])

          token = manager.issue_proof(totp: body["totp"], ip:)
          return invalid_proof unless token

          render json: { mfa_proof: token }, status: :created
        end

        def complete
          context = Mfa::SignIn.resolve(request.cookies[session_cookie])
          return failure(401) unless context
          return failure(403) unless valid_csrf?(context)

          body, ip = input
          proof = second_factor(body)
          return invalid_input unless proof

          result = Mfa::SignIn.new(configuration).complete(context, **proof, ip:,
            previous_token: request.cookies[cookie_name("session", namespace: "")])
          return invalid_proof unless result

          render_sign_in(*result)
        end

        private

        def second_factor(body)
          if body.keys == [ "totp" ] && otp?(body["totp"])
            { totp: body["totp"], recovery_code: nil }
          elsif body.keys == [ "mfa_recovery_code" ] && body["mfa_recovery_code"].is_a?(String) &&
              Mfa::Factors::RECOVERY_FORMAT.match?(body["mfa_recovery_code"])
            { totp: nil, recovery_code: body["mfa_recovery_code"] }
          end
        end

        def email_fields?(body)
          valid_password?(body["password"]) && uuid?(body["challenge_id"]) && otp?(body["code"])
        end

        def valid_password?(value)
          Authentication::PasswordPolicy.valid_input?(value)
        end

        def uuid?(value)
          value.is_a?(String) && UUID.match?(value)
        end

        def otp?(value)
          value.is_a?(String) && Mfa::Totp::FORMAT.match?(value)
        end

        def render_sign_in(purpose, issuance)
          clear_cookies
          if purpose == "login"
            session, token, csrf = issuance
            issue_cookies(session, token, csrf, namespace: "")
            render json: { user: { id: session.user.id, name: session.user.name } }
          else
            payload, session, token, csrf = issuance
            issue_cookies(session, token, csrf, namespace: "registration_")
            render json: payload
          end
        end

        def render_setup(result)
          return invalid_proof unless result

          render json: { setup: result }, status: :created
        end

        def clear_authentication_cookies
          clear_cookies
          clear_cookies(namespace: "")
          clear_cookies(namespace: "registration_")
        end

        def require_source
          normal = Authentication::CustomerSessions.new(configuration).resolve(request.cookies[cookie_name("session", namespace: "")])
          restricted = if ::Registration::Flow.enabled?
            ::Registration::Flow.new(configuration).resolve(request.cookies[cookie_name("session", namespace: "registration_")])
          end
          candidates = [ normal, restricted ].compact
          return failure(401) if candidates.empty?

          @source = action_name == "show" ? candidates.first : candidates.find { |session| valid_csrf?(session) }
          failure(403) unless @source
        end

        def require_mfa_context
          failure(404) unless configuration && Mfa::Configuration.enabled?
        end

        def configuration
          request.env["capsule.auth.configuration"]
        end

        def input
          request.env.delete("capsule.mfa.input")
        end

        def cookie_namespace
          "mfa_"
        end

        def manager
          @manager ||= Mfa::Management.new(configuration, @source)
        end

        def valid_csrf?(session)
          Authentication::SessionToken.csrf_valid?(session, request.headers["X-CSRF-Token"])
        end

        def invalid_input
          failure(422, code: "invalid_mfa_input", message: "Dados de MFA inválidos.")
        end

        def invalid_proof
          failure(422, code: "invalid_mfa_proof", message: "Não foi possível comprovar os fatores exigidos.")
        end

        def rate_limited(error)
          response.set_header("Retry-After", error.wait.to_s)
          failure(429)
        end

        def handle_unavailable
          yield
        rescue ActiveRecord::ActiveRecordError, Authentication::Configuration::Invalid, ContactVerification::Challenges::EnqueueFailed
          failure(503)
        end

        def failure(status, **details)
          render json: AuthenticationHttp.error(status, **details), status: status
        end
      end
    end
  end
end
