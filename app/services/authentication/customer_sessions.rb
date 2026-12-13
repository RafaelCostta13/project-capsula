module Authentication
  class CustomerSessions
    def initialize(configuration)
      @configuration = configuration
    end

    def authenticate(email, password)
      return unless PasswordPolicy.valid_input?(password)

      contact = UserEmail.includes(:user).find_by(email: email)
      user = contact&.user
      eligible = contact&.verified_at.present? && eligible?(user)
      user if Credentials.matches?(eligible ? user : nil, password)
    end

    def login(email, password, previous_token: nil)
      return unless PasswordPolicy.valid_input?(password)

      user = UserEmail.where.not(verified_at: nil).find_by(email: email)&.user
      unless user
        Credentials.matches?(nil, password)
        return
      end

      user.with_lock(requires_new: true) do
        verified_email = user.user_emails.lock.where.not(verified_at: nil).exists?(email: email)
        candidate = user if verified_email && eligible?(user)
        if Credentials.matches?(candidate, password)
          Mfa::SignIn.begin_if_required(user, purpose: "login") || issue(user, previous_token:)
        end
      end
    end

    def resolve(token, now: Time.current)
      digest = SessionToken.digest(token)
      return unless digest

      session = UserSession.active_at(now, @configuration.idle_timeout).includes(:user).find_by(token_digest: digest)
      session if session && eligible?(session.user)
    end

    def issue(user, previous_token: nil)
      token = SessionToken.generate
      csrf = SessionToken.generate
      now = Time.current
      session = UserSession.transaction do
        previous_digest = SessionToken.digest(previous_token)
        if previous_digest
          UserSession.active_at(now, @configuration.idle_timeout).where(token_digest: previous_digest)
            .update_all(revoked_at: now, updated_at: now)
        end
        user.user_sessions.create!(token_digest: SessionToken.digest(token), csrf_token_digest: SessionToken.digest(csrf),
          authenticated_at: now, last_seen_at: now, expires_at: now + @configuration.session_ttl)
      end
      [ session, token, csrf ]
    end

    def eligible?(user)
      return false unless user&.password_digest.present? && user.adult_declared_at.present? && user.registration_status == "incomplete"

      user.user_emails.where.not(verified_at: nil).limit(6).count.between?(2, 5) &&
        user.user_phone&.verified_at.present?
    end
  end
end
