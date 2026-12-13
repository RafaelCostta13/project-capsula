require "rails_helper"
require "timeout"
require_relative "../../support/customer_mfa_data"

RSpec.describe "Consumo concorrente de MFA no PostgreSQL", type: :model do
  include CustomerMfaData
  self.use_transactional_tests = false

  let(:user) { eligible_user }
  let(:auth) { Authentication::Configuration.new }
  let(:service) { Mfa::SignIn.new(auth) }

  before { stub_mfa_environment }

  after do
    notice_ids = CustomerMfaNotification.where(user:).ids
    SolidQueue::Job.where(class_name: "CustomerMfaNotificationJob").find_each do |job|
      job.destroy! if notice_ids.include?(job.arguments.fetch("arguments").sole)
    end
    [ CustomerMfaNotification, CustomerMfaContext, CustomerMfaRecoveryCode, CustomerMfaCredential, UserSession, UserEmail, UserPhone ].each do |model|
      model.where(user:).delete_all
    end
    user.reload.destroy!
    AuthenticationRateLimit.where(scope: %w[recovery_ip recovery_identity recovery_request]).delete_all
  end

  def race(factors)
    manager = service
    contexts = 2.times.map { user.with_lock { Mfa::SignIn.begin_if_required(user, purpose: "login").context.id } }
    entered = Queue.new
    start = Queue.new
    threads = contexts.map do |id|
      Thread.new do
        User.connection_pool.with_connection do |connection|
          entered << connection.select_value("SELECT pg_backend_pid()")
          start.pop
          manager.complete(CustomerMfaContext.find(id), **factors, ip: "127.0.0.1", previous_token: nil)
        end
      end
    end
    Timeout.timeout(15) do
      expect(threads.map { entered.pop }.uniq.size).to eq(2)
      threads.each { start << true }
      expect(threads.map(&:value).compact.size).to eq(1)
    end
    expect(UserSession.where(user:).count).to eq(1)
    expect(CustomerMfaContext.where(user:).where.not(consumed_at: nil).count).to eq(1)
  ensure
    threads&.each { |thread| thread.kill.join }
  end

  it "emite uma sessão quando duas conexões usam o mesmo intervalo" do
    _, secret = active_credential(user)
    race(totp: totp_at(secret), recovery_code: nil)
  end

  it "emite uma sessão quando duas conexões usam o mesmo código de recuperação" do
    credential, = active_credential(user)
    codes = Mfa::Factors.new_codes(credential, now: Time.current)
    race(totp: nil, recovery_code: codes.first)
    expect(CustomerMfaRecoveryCode.current.count).to eq(9)
    expect(CustomerMfaNotification.where(user:, event: "mfa_code_used").count).to eq(2)
  end
  it "recusa o segundo fator anterior quando uma substituição vence a disputa pelo lock" do
    _, secret = active_credential(user)
    session, = Authentication::CustomerSessions.new(auth).issue(user)
    manager = Mfa::Management.new(auth, session)
    setup = manager.replace(password: AuthenticationData::PASSWORD, totp: totp_at(secret), recovery_code: nil, ip: "127.0.0.1")
    old_context = user.with_lock { Mfa::SignIn.begin_if_required(user, purpose: "login").context }
    verifier = service
    old_totp = totp_at(secret, Time.current + 30)
    entered = Queue.new
    contender = nil

    user.with_lock do
      contender = Thread.new do
        User.connection_pool.with_connection do |connection|
          entered << connection.select_value("SELECT pg_backend_pid()")
          verifier.complete(old_context.reload, totp: old_totp, recovery_code: nil, ip: "127.0.0.1", previous_token: nil)
        end
      end
      Timeout.timeout(12) do
        pid = entered.pop
        loop do
          lock = User.connection_pool.with_connection do |connection|
            connection.select_value("SELECT wait_event_type FROM pg_stat_activity WHERE pid = #{Integer(pid)}")
          end
          break if lock == "Lock"

          sleep 0.01
        end
      end
      codes = manager.confirm(setup_id: setup.fetch(:id), totp: totp_at(setup.fetch(:secret)), ip: "127.0.0.1")
      expect(codes.size).to eq(10)
    end

    expect(Timeout.timeout(12) { contender.value }).to be_nil
    expect(old_context.reload.revoked_at).to be_present
    expect(UserSession.where(user:, revoked_at: nil)).to be_empty
  ensure
    contender&.kill&.join
  end
end
