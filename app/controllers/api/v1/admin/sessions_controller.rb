module Api
  module V1
    module Admin
      class SessionsController < BaseController
        RESTRICTED_ACTIONS = %w[complete initial_setup repair_setup confirm_restricted cancel_context].freeze
        SESSION_ACTIONS = %w[logout proof change_password replacement confirm_replacement renew_codes].freeze

        before_action :require_declared_access

        def login
          body = input(%w[email password])
          email = Authentication::LoginEmail.normalize(body["email"])
          raise InvalidInput unless email && Authentication::PasswordPolicy.valid_input?(body["password"])

          issuance = flow.login(email:, password: body["password"], ip:)
          return invalid_authentication unless issuance

          render_context(issuance)
        end

        def complete
          body = input
          if body.keys == [ "totp" ]
            issuance = flow.complete_signin(@context, totp: totp!(body["totp"]), recovery_code: nil, ip:)
          elsif body.keys == [ "recovery_code" ] && body["recovery_code"].is_a?(String) &&
              Administration::Factors::RECOVERY_FORMAT.match?(body["recovery_code"])
            issuance = flow.complete_signin(@context, totp: nil, recovery_code: body["recovery_code"], ip:)
          else
            raise InvalidInput
          end
          return invalid_authentication unless issuance

          if issuance.record.is_a?(AdminSession)
            clear_cookies(namespace: "admin_context_")
            issue_cookies(issuance.record, issuance.token, issuance.csrf)
            render json: { status: "authenticated" }
          else
            render_context(issuance)
          end
        end

        def initial_setup
          body = input(%w[password provisioning_token])
          fields = { password: new_password!(body["password"]), provisioning_token: token!(body["provisioning_token"]) }
          render_setup(flow.initial_setup(@context, **fields, ip:))
        end

        def repair_setup
          input([])
          render_setup(flow.repair_setup(@context, ip:))
        end

        def confirm_restricted
          body = input(%w[totp])
          codes = flow.confirm_restricted(@context, totp: totp!(body["totp"]), ip:)
          render_codes_and_sign_out(codes)
        end

        def cancel_context
          flow.cancel_context(@context, ip:)
          clear_cookies(namespace: "admin_context_")
          head :no_content
        end

        def identity
          render json: flow.identity(request.cookies[session_cookie], ip:)
        end

        def logout
          flow.logout(@session, ip:)
          clear_cookies
          head :no_content
        end

        def proof
          purpose = input["purpose"]
          custody_proof = purpose == Administration::Policy::KEY_PROVISION_PROOF
          resource_bound = Administration::Policy::RESOURCE_PROOFS.include?(purpose)
          body = input(resource_bound ? %w[capsule_uuid password purpose totp] : %w[password purpose totp])
          uuid = body["capsule_uuid"]
          uuid_format = custody_proof ? CapsuleCryptography::KeyCustody::UUID : Capsule::UUID_FORMAT
          if (resource_bound && !(uuid.is_a?(String) && uuid_format.match?(uuid))) ||
              ((custody_proof || purpose == Administration::Policy::PARAMETERS_BACKFILL) && !Rails.env.local?)
            raise InvalidInput
          end
          raise InvalidInput unless Administration::Policy::PROOF_PURPOSES.include?(purpose) &&
            Authentication::PasswordPolicy.valid_input?(body["password"])

          value = flow.proof(@session, purpose:, password: body["password"], totp: totp!(body["totp"]), ip:, capsule_uuid: uuid&.downcase)
          return invalid_authentication unless value

          render json: { authorization_token: value }, status: :created
        end

        def change_password
          body = input(%w[authorization_token password])
          flow.change_password(@session, proof: token!(body["authorization_token"]), password: new_password!(body["password"]), ip:)
          clear_cookies
          head :no_content
        end

        def replacement
          body = input(%w[authorization_token])
          render_setup(flow.replacement(@session, proof: token!(body["authorization_token"]), ip:))
        end

        def confirm_replacement
          body = input(%w[setup_token totp])
          codes = flow.confirm_replacement(@session, setup_token: token!(body["setup_token"]), totp: totp!(body["totp"]), ip:)
          render_codes_and_sign_out(codes)
        end

        def renew_codes
          body = input(%w[authorization_token])
          codes = flow.renew(@session, proof: token!(body["authorization_token"]), ip:)
          render json: { recovery_codes: codes }, status: :created
        end

        private

        def require_declared_access
          return if %w[login identity].include?(action_name)
          return require_context if RESTRICTED_ACTIONS.include?(action_name)
          return require_session(csrf: true) if SESSION_ACTIONS.include?(action_name)

          failure(403)
        end

        def require_context
          @context = flow.resolve_context(request.cookies[cookie_name("session", namespace: "admin_context_")])
          return invalid_authentication unless @context&.active_at?(Time.current)

          failure(403) unless Authentication::SessionToken.csrf_valid?(@context, request.headers["X-CSRF-Token"])
        end

        def totp!(value)
          raise InvalidInput unless value.is_a?(String) && Mfa::Totp::FORMAT.match?(value)

          value
        end

        def token!(value)
          raise InvalidInput unless Authentication::SessionToken.digest(value)

          value
        end

        def new_password!(value)
          raise InvalidInput unless Authentication::PasswordPolicy.acceptable?(value)

          value
        end

        def render_context(issuance)
          issue_cookies(issuance.record, issuance.token, issuance.csrf, namespace: "admin_context_")
          status = { "onboarding" => "provisioning_required", "signin" => "mfa_required", "repair" => "authenticator_recovery" }
          render json: { status: status.fetch(issuance.record.stage) }, status: :accepted
        end

        def render_setup(setup)
          return invalid_authentication unless setup

          render json: { setup: }, status: :created
        end

        def render_codes_and_sign_out(codes)
          return invalid_authentication unless codes

          clear_cookies(namespace: "admin_context_")
          clear_cookies
          render json: { recovery_codes: codes }, status: :created
        end
      end
    end
  end
end
