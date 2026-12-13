module Api
  module V1
    module Registration
      class RegistrationsController < ApplicationController
        include BrowserSessionCookies

        before_action :require_registration_context
        around_action :handle_database_failures
        rescue_from ::Registration::Flow::Conflict, with: :conflict
        rescue_from ::Registration::Input::Invalid, with: :invalid_data
        rescue_from ::Registration::Flow::InvalidCredentials, with: :invalid_credentials
        rescue_from ::Registration::Flow::InvalidSession, with: :invalid_session

        rescue_from ContactVerification::Flow::MissingContact, with: :missing_contact
        rescue_from ContactVerification::Flow::AlreadyVerified, with: :conflict
        rescue_from ContactVerification::Flow::RateLimited, with: :verification_rate_limited
        rescue_from ContactVerification::Flow::EnqueueFailed, with: :unavailable

        def create
          payload, ip = request.env.delete("capsule.registration.input")
          input = ::Registration::Input.create(payload)
          return if rate_limited?(:create, ip)

          render_issuance(flow.create(**input), status: :created)
        end

        def resume
          payload, ip = request.env.delete("capsule.registration.input")
          email, password = ::Registration::Input.resume(payload)
          return if rate_limited?(:resume, ip, email)

          issuance = flow.resume(email: email, password: password)
          return render_mfa_pending(issuance) if issuance.is_a?(Mfa::SignIn::Pending)

          render_issuance(issuance)
        end

        def show
          return invalid_session unless current_session

          render json: flow.status(current_session)
        end

        def update
          payload, ip = request.env.delete("capsule.registration.input")
          return invalid_session unless current_session
          return failure(403) unless csrf_valid?

          input = ::Registration::Input.contacts(payload)
          return if rate_limited?(:change, ip, current_session.user_id)

          render_issuance(flow.update_contacts(current_session, **input))
        end

        def issue_verification
          payload, ip = request.env.delete("capsule.registration.input")
          return invalid_session unless current_session
          return failure(403) unless csrf_valid?

          channel, contact_id = payload.values_at("channel", "contact_id")
          unless payload.keys.sort == %w[channel contact_id] && %w[email whatsapp].include?(channel) &&
              contact_id.is_a?(String) && contact_id.match?(/\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/)
            return invalid_data
          end

          render json: verification_flow.issue(current_session, channel: channel, contact_id: contact_id, ip: ip),
            status: :accepted
        end

        def confirm_verification
          payload, ip = request.env.delete("capsule.registration.input")
          return invalid_session unless current_session
          return failure(403) unless csrf_valid?

          code = payload["code"]
          return invalid_data unless payload.keys == [ "code" ] && code.is_a?(String) && ContactVerification::Code::FORMAT.match?(code)

          result = verification_flow.confirm(current_session, id: request.path_parameters.fetch(:id), code: code, ip: ip)
          return render json: result if result

          failure(422, code: "invalid_verification", message: "Não foi possível confirmar a verificação.")
        end

        def destroy
          if current_session
            return failure(403) unless csrf_valid?

            flow.terminate(current_session)
          end
          clear_cookies
          head :no_content
        end

        private

        def cookie_namespace
          "registration_"
        end

        def configuration
          request.env["capsule.auth.configuration"]
        end

        def require_registration_context
          failure(404) unless configuration && ::Registration::Flow.enabled?
        end

        def flow
          @flow ||= ::Registration::Flow.new(configuration)
        end

        def verification_flow
          ContactVerification::Flow.new(configuration, ContactVerification::Configuration.new)
        end

        def missing_contact
          failure(404)
        end

        def verification_rate_limited(error)
          response.set_header("Retry-After", error.wait.to_s)
          failure(429)
        end

        def current_session
          @current_session ||= flow.resolve(request.cookies[session_cookie])
        end

        def csrf_valid?
          Authentication::SessionToken.csrf_valid?(current_session, request.headers["X-CSRF-Token"])
        end

        def rate_limited?(operation, ip, identity = nil)
          wait = Authentication::RateLimiter.new(configuration).reserve_registration(operation, ip: ip, identity: identity)
          return false unless wait

          response.set_header("Retry-After", wait.to_s)
          failure(429)
          true
        end

        def render_issuance(result, status: :ok)
          payload, session, token, csrf = result
          issue_cookies(session, token, csrf)
          render json: payload, status: status
        end

        def handle_database_failures
          yield
        rescue ActiveRecord::RecordNotUnique, ActiveRecord::Deadlocked
          conflict
        rescue ActiveRecord::RecordInvalid => error
          invalid_record(error)
        rescue ActiveRecord::ActiveRecordError, Authentication::Configuration::Invalid
          unavailable
        end

        def invalid_record(error)
          if error.record.is_a?(UserEmail) && error.record.errors.of_kind?(:email, :taken)
            conflict
          else
            invalid_data
          end
        end

        def conflict
          failure(409)
        end

        def invalid_data
          failure(422)
        end

        def invalid_credentials
          failure(401, code: "invalid_credentials", message: "Credenciais inválidas.")
        end

        def invalid_session
          failure(401)
        end

        def unavailable
          failure(503)
        end

        def failure(status, **details)
          render json: AuthenticationHttp.error(status, **details), status: status
        end
      end
    end
  end
end
