require "openssl"

module Authentication
  class RateLimiter
    def initialize(configuration, bucket_model: AuthenticationRateLimit)
      @configuration = configuration
      @bucket_model = bucket_model
    end

    def reserve(ip:, email:, now: Time.current)
      key = @configuration.hmac_key
      AuthenticationRateLimit.transaction do
        reserve_bucket("user_ip", ip, key, @configuration.ip_limit, @configuration.ip_window, now) ||
          reserve_bucket("user_identity", email, key, @configuration.identity_limit, @configuration.identity_window, now)
      end
    end

    REGISTRATION_LIMITS = {
      create: [ 5, nil ], resume: [ 30, 5 ], change: [ 30, 5 ]
    }.freeze

    def reserve_registration(flow, ip:, identity: nil, now: Time.current)
      ip_limit, identity_limit = REGISTRATION_LIMITS.fetch(flow)
      key = @configuration.hmac_key
      AuthenticationRateLimit.transaction do
        wait = reserve_bucket("registration_#{flow}_ip", ip, key, ip_limit, 900, now)
        wait || (identity_limit && reserve_bucket("registration_#{flow}_identity", identity, key, identity_limit, 900, now))
      end
    end

    VERIFICATION_LIMITS = { issue: [ 60, 20, 15 ], confirm: [ 120, 60, 30 ] }.freeze
    VERIFICATION_WINDOW = 3600

    def reserve_verification(operation, ip:, user_id:, contact: nil, now: Time.current)
      ip_limit, user_limit, = VERIFICATION_LIMITS.fetch(operation)
      key = @configuration.hmac_key
      AuthenticationRateLimit.transaction do
        reserve_bucket("verification_#{operation}_ip", ip, key, ip_limit, VERIFICATION_WINDOW, now) ||
          reserve_bucket("verification_#{operation}_user", user_id, key, user_limit, VERIFICATION_WINDOW, now) ||
          (contact && reserve_verification_contact(operation, user_id: user_id, contact: contact, now: now))
      end
    end

    def reserve_verification_contact(operation, user_id:, contact:, now:)
      _, _, limit = VERIFICATION_LIMITS.fetch(operation)
      reserve_bucket("verification_#{operation}_contact", "#{user_id}:#{contact}",
        @configuration.hmac_key, limit, VERIFICATION_WINDOW, now)
    end

    RECOVERY_LIMITS = {
      start: [ 30, 5, nil, nil ], issue: [ 60, 20, 10, 10 ], confirm: [ 120, 60, nil, 25 ],
      complete: [ 40, 20, nil, 8 ], personal_issue: [ 40, 12, 8, nil ], personal_complete: [ 40, 15, nil, 8 ],
      mfa_sign_in: [ 60, 25, nil, 5 ], mfa_manage: [ 60, 30, nil, 10 ], mfa_email: [ 40, 15, 10, nil ]
    }.freeze

    def reserve_recovery(operation, ip:, identity:, contact: nil, request_id: nil, now: Time.current)
      key = @configuration.hmac_key
      limits = RECOVERY_LIMITS.fetch(operation)
      subjects = { ip: ip, identity: identity, contact: contact, request: request_id }
      AuthenticationRateLimit.transaction do
        wait = nil
        subjects.zip(limits).each do |(scope, subject), limit|
          next unless subject && limit

          wait = reserve_bucket("recovery_#{scope}", "#{operation}:#{subject}", key, limit, 3600, now)
          break if wait
        end
        wait
      end
    end

    CATALOG_LIMITS = { list: 30, detail: 120 }.freeze

    def reserve_catalog(operation, ip:, now: Time.current)
      limit = CATALOG_LIMITS.fetch(operation)
      key = @configuration.hmac_key
      @bucket_model.transaction do
        reserve_bucket("catalog_#{operation}_ip", ip, key, limit, 60, now)
      end
    end

    def reserve_admin(operation, ip:, identity: nil, context: nil, now: Time.current)
      key = @configuration.hmac_key
      window = @configuration.ip_window
      @bucket_model.transaction do
        reserve_bucket("#{operation}_ip", ip, key, @configuration.ip_limit, window, now) ||
          (identity && reserve_bucket("#{operation}_identity", identity, key, @configuration.identity_limit, window, now)) ||
          (context && reserve_bucket("#{operation}_context", context, key, 5, window, now))
      end
    end

    def reserve_admin_identity(identity, limit:, now: Time.current)
      @bucket_model.transaction do
        reserve_bucket("session_query_identity", identity, @configuration.hmac_key, limit, 60, now)
      end
    end

    private

    def reserve_bucket(scope, subject, key, max_attempts, window, now)
      start = Time.at((now.to_i / window) * window).utc
      finish = start + window
      digest = OpenSSL::HMAC.hexdigest("SHA256", key, [ scope, window, subject ].join("\0"))
      bucket = @bucket_model.create_or_find_by!(scope: scope, subject_digest: digest, window_started_at: start) do |record|
        record.window_ends_at = finish
      end
      bucket.lock!
      return (finish - now).ceil if bucket.attempts_count >= max_attempts

      bucket.update!(attempts_count: bucket.attempts_count + 1)
      nil
    end
  end
end
