module Api
  module V1
    module Auth
      class RecoveryController < ApplicationController
        include BrowserSessionCookies

        UUID = /\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/

        before_action :require_recovery_context
        around_action :handle_unavailable
        before_action :require_recovery_session, only: %i[challenge confirm complete]
        before_action :require_issuer, only: %i[personal_challenge personal_code]

        rescue_from PasswordRecovery::Flow::Invalid, with: :invalid_proof
        rescue_from ContactVerification::Challenges::RateLimited, with: :rate_limited

        def start
          payload, ip = input
          email = email_from(payload)
          return unless email

          context, token, csrf = flow.start(email:, ip:)
          issue_cookies(context, token, csrf)
          render json: { status: "accepted" }, status: :accepted
        end

        def challenge
          payload, ip = input
          email = email_from(payload)
          return unless email

          id = flow.issue(@recovery_session, email:, ip:)
          render json: { challenge: { id: id } }, status: :accepted
        end

        def confirm
          payload, ip = input
          return invalid_input unless payload.keys == [ "code" ] && valid_otp?(payload["code"])

          return invalid_proof unless flow.confirm(@recovery_session, id: request.path_parameters.fetch(:id), code: payload["code"], ip:)

          head :no_content
        end

        def complete
          payload, ip = input
          password, personal_code = payload.values_at("password", "personal_code")
          unless (payload.keys - %w[password personal_code]).empty? && Authentication::PasswordPolicy.acceptable?(password) &&
              (!payload.key?("personal_code") || Authentication::SessionToken.digest(personal_code))
            return invalid_input
          end

          return invalid_proof unless flow.complete(@recovery_session, password:, personal_code:, ip:)

          clear_cookies
          head :no_content
        end

        def personal_challenge
          payload, ip = input
          email = email_from(payload)
          return unless email

          id = personal_codes.issue_challenge(@issuer, email:, ip:)
          render json: { challenge: { id: id } }, status: :accepted
        end

        def personal_code
          payload, ip = input
          challenge_id, code, password = payload.values_at("challenge_id", "code", "password")
          proof = payload["mfa_proof"]
          unless (payload.keys - %w[challenge_id code password mfa_proof]).empty? &&
              (!payload.key?("mfa_proof") || Authentication::SessionToken.digest(proof)) && challenge_id.is_a?(String) && UUID.match?(challenge_id) &&
              valid_otp?(code) && Authentication::PasswordPolicy.valid_input?(password)
            return invalid_input
          end

          value = personal_codes.issue_code(@issuer, challenge_id:, code:, password:, ip:, mfa_proof: proof)
          return invalid_proof unless value

          render json: { recovery_code: value }, status: :created
        end

        private

        def configuration
          request.env["capsule.auth.configuration"]
        end

        def require_recovery_context
          failure(404) unless configuration && PasswordRecovery::Configuration.enabled?
        end

        def require_recovery_session
          digest = Authentication::SessionToken.digest(request.cookies[session_cookie])
          @recovery_session = PasswordRecoveryRequest.active_at(Time.current).find_by(kind: "password_reset", token_digest: digest) if digest
          return failure(401) unless @recovery_session

          failure(403) unless valid_csrf?(@recovery_session)
        end

        def require_issuer
          normal = Authentication::CustomerSessions.new(configuration).resolve(request.cookies[cookie_name("session", namespace: "")])
          registration = if ::Registration::Flow.enabled?
            ::Registration::Flow.new(configuration).resolve(request.cookies[cookie_name("session", namespace: "registration_")])
          end

          candidates = [ normal, registration ].compact
          return failure(401) if candidates.empty?

          @issuer = candidates.find { |session| valid_csrf?(session) }
          failure(403) unless @issuer
        end

        def valid_csrf?(session)
          Authentication::SessionToken.csrf_valid?(session, request.headers["X-CSRF-Token"])
        end

        def cookie_namespace
          "recovery_"
        end

        def input
          request.env.delete("capsule.recovery.input")
        end

        def flow
          @flow ||= PasswordRecovery::Flow.new(configuration)
        end

        def personal_codes
          @personal_codes ||= PasswordRecovery::PersonalCodes.new(configuration)
        end

        def email_from(payload)
          address = Authentication::LoginEmail.normalize(payload["email"]) if payload.keys == [ "email" ]
          invalid_input unless address
          address
        end

        def valid_otp?(code)
          code.is_a?(String) && ContactVerification::Code::FORMAT.match?(code)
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

        def invalid_input
          failure(422, code: "invalid_recovery_input", message: "Dados de recuperação inválidos.")
        end

        def invalid_proof
          failure(422, code: "invalid_recovery_proof", message: "Não foi possível comprovar os fatores de recuperação.")
        end

        def failure(status, **details)
          render json: AuthenticationHttp.error(status, **details), status: status
        end
      end
    end
  end
end
