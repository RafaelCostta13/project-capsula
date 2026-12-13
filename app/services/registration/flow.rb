module Registration
  class Flow
    class InvalidCredentials < StandardError; end
    class InvalidSession < StandardError; end
    class Conflict < StandardError; end

    def self.enabled?(env: ENV, environment: Rails.env)
      %w[development test].include?(environment) && env["REGISTRATION_ENABLED"] == "true"
    end

    def initialize(configuration)
      @configuration = configuration
    end

    def create(name:, password:, emails:, whatsapp:)
      User.transaction(requires_new: true) do
        now = Time.current
        user = User.create!(name: name, password: password, adult_declared_at: now,
          registration_status: "pending_verification", registration_started_at: now)
        emails.each { |email| user.user_emails.create!(email: email) }
        user.create_user_phone!(phone_number: whatsapp)
        issue(user)
      end
    end

    def resume(email:, password:)
      user = UserEmail.find_by(email: email)&.user
      unless user
        Authentication::Credentials.matches?(nil, password)
        raise InvalidCredentials
      end

      user.with_lock(requires_new: true) do
        candidate = user if user.restricted_registration? && user.user_emails.lock.find_by(email: email)
        raise InvalidCredentials unless Authentication::Credentials.matches?(candidate, password)

        Mfa::SignIn.begin_if_required(user, purpose: "registration") || issue_after_primary(user)
      end
    end

    def issue_after_primary(user)
      RegistrationSession.revoke_all(user)
      issue(user)
    end

    def resolve(token)
      digest = Authentication::SessionToken.digest(token)
      active_sessions.joins(:user).where(users: { registration_status: User::RESTRICTED_REGISTRATION_STATES }).find_by(token_digest: digest) if digest
    end

    def status(session)
      with_current_session(session) { |user| snapshot(user) }
    end

    def update_contacts(session, version:, password:, emails: nil, whatsapp: nil)
      user = session.user
      user.with_lock(requires_new: true) do
        raise Conflict unless user.registration_version == version
        assert_active!(session, pending: true)
        raise InvalidCredentials unless Authentication::Credentials.matches?(user, password)

        replace_emails(user, emails) if emails
        replace_phone(user, whatsapp) if whatsapp
        user.update!(registration_version: version + 1)
        RegistrationSession.revoke_all(user)
        issue(user)
      end
    end

    def terminate(session)
      session.user.with_lock do
        session.revoke
      end
    end

    def with_current_session(session, pending: false)
      session.user.with_lock(requires_new: true) do
        assert_active!(session, pending: pending)
        session.touch_activity(@configuration)
        yield session.user
      end
    end

    def snapshot(user)
      phone = UserPhone.find_by(user: user)
      {
        registration: {
          user_id: user.id, name: user.name, status: user.registration_status,
          adult_declared: user.adult_declared_at.present?, version: user.registration_version,
          contacts: {
            emails: user.user_emails.order(:email).map { |email| { id: email.id, email: email.email, verified: email.verified_at.present? } },
            whatsapp: phone && { id: phone.id, phone_number: phone.phone_number, verified: phone.verified_at.present? }
          }
        }
      }
    end

    private

    def active_sessions
      RegistrationSession.active_at(Time.current, @configuration.idle_timeout)
    end

    def assert_active!(session, pending: false)
      user = session.user
      raise InvalidSession unless user.restricted_registration? && active_sessions.where(id: session.id).lock.exists?
      raise Conflict if pending && !user.pending_registration?
    end

    def issue(user)
      token = Authentication::SessionToken.generate
      csrf = Authentication::SessionToken.generate
      now = Time.current
      session = user.registration_sessions.create!(
        token_digest: Authentication::SessionToken.digest(token), csrf_token_digest: Authentication::SessionToken.digest(csrf),
        authenticated_at: now, last_seen_at: now, expires_at: now + @configuration.session_ttl
      )
      [ snapshot(user), session, token, csrf ]
    end

    def replace_emails(user, emails)
      current = user.user_emails.order(:id).lock.to_a
      removed = current.reject { |contact| emails.include?(contact.email) }
      raise Conflict if removed.any?(&:verified_at)

      (emails - current.map(&:email)).each { |email| user.user_emails.create!(email: email) }
      removed.each(&:destroy!)
    end

    def replace_phone(user, whatsapp)
      phone = UserPhone.lock.find_by(user: user)
      return if phone&.phone_number == whatsapp
      raise Conflict if phone&.verified_at

      if phone
        ContactVerificationChallenge.revoke_for(phone)
        phone.update!(phone_number: whatsapp, verification_version: phone.verification_version + 1)
      else
        user.create_user_phone!(phone_number: whatsapp)
      end
    end
  end
end
