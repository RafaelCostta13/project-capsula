require "rails_helper"
require "timeout"
require_relative "../../support/authentication_data"

RSpec.describe Authentication::RateLimiter, type: :model do
  include AuthenticationData

  it "reserva cada janela separadamente, limita IP e identidade e descarta identificadores brutos" do
    configuration = Authentication::Configuration.new(env: authentication_environment.merge(
      "AUTH_LOGIN_IP_MAX_ATTEMPTS" => "2", "AUTH_LOGIN_IDENTITY_MAX_ATTEMPTS" => "1",
      "AUTH_LOGIN_IP_WINDOW_SECONDS" => "60", "AUTH_LOGIN_IDENTITY_WINDOW_SECONDS" => "60"
    ))
    limiter = described_class.new(configuration)
    now = Time.utc(2026, 1, 1, 0, 0, 10)
    ip = "192.0.2.2"
    email = "cliente@example.invalid"

    expect(limiter.reserve(ip: ip, email: email, now: now)).to be_nil
    expect(limiter.reserve(ip: ip, email: email, now: now)).to eq(50)
    expect(limiter.reserve(ip: ip, email: "outra@example.invalid", now: now)).to eq(50)
    expect(AuthenticationRateLimit.where(scope: "user_identity").count).to eq(1)
    expect(AuthenticationRateLimit.pluck(:subject_digest)).to all(match(/\A[0-9a-f]{64}\z/))
    expect(AuthenticationRateLimit.pluck(:subject_digest)).not_to include(ip, email)
    expect(limiter.reserve(ip: ip, email: email, now: now + 60)).to be_nil
  end
end

RSpec.describe "Concorrência da autenticação", type: :model do
  include AuthenticationData
  self.use_transactional_tests = false

  it "mantém a cota atômica em quatro conexões PostgreSQL" do
    configuration = Authentication::Configuration.new(env: authentication_environment.merge(
      "AUTH_RATE_LIMIT_HMAC_SECRET" => SecureRandom.hex(32), "AUTH_LOGIN_IDENTITY_MAX_ATTEMPTS" => "2"
    ))
    now = Time.current
    email = "corrida@example.invalid"
    ip = "192.0.2.40"
    digests = [ [ "user_identity", email ], [ "user_ip", ip ] ].map do |scope, subject|
      OpenSSL::HMAC.hexdigest("SHA256", configuration.hmac_key, [ scope, 900, subject ].join("\0"))
    end

    ready = Queue.new
    start = Queue.new
    writers = Array.new(4) do
      Thread.new do
        AuthenticationRateLimit.connection_pool.with_connection do |db|
          ready << db.select_value("SELECT pg_backend_pid()")
          start.pop
          Authentication::RateLimiter.new(configuration).reserve(ip: ip, email: email, now: now)
        end
      end
    end
    Timeout.timeout(15) do
      expect(writers.map { ready.pop }.uniq.size).to eq(4)
      writers.each { start << true }
      expect(writers.map(&:value).count(&:nil?)).to eq(2)
    end
    expect(AuthenticationRateLimit.where(subject_digest: digests).pluck(:attempts_count)).to contain_exactly(2, 4)
  ensure
    writers&.each { |writer| writer.kill.join }
    AuthenticationRateLimit.where(subject_digest: digests).delete_all if digests
  end

  it "preserva revogação, atividade monotônica e expiração durante atualizações concorrentes" do
    configuration = Authentication::Configuration.new(env: authentication_environment)
    user = eligible_user
    session, = Authentication::CustomerSessions.new(configuration).issue(user)
    now = session.last_seen_at + 100
    expires = session.expires_at
    ready = Queue.new
    start = Queue.new
    operations = [
      -> { session.touch_activity(configuration, now: now + 1) },
      -> { session.touch_activity(configuration, now: now) },
      -> { session.revoke(now: now) }
    ]
    writers = operations.map do |operation|
      Thread.new do
        UserSession.connection_pool.with_connection do |db|
          ready << db.select_value("SELECT pg_backend_pid()")
          start.pop
          operation.call
        end
      end
    end
    Timeout.timeout(15) do
      expect(writers.map { ready.pop }.uniq.size).to eq(3)
      writers.each { start << true }
      writers.each(&:value)
    end
    expect(session.reload).to have_attributes(expires_at: expires, revoked_at: be_within(0.001).of(now))
    expect(session.touch_activity(configuration, now: now + 80)).to eq(0)
  ensure
    writers&.each { |writer| writer.kill.join }
    if user
      UserSession.where(user: user).delete_all
      UserEmail.where(user: user).delete_all
      UserPhone.where(user: user).delete_all
      User.where(id: user.id).delete_all
    end
  end
end
