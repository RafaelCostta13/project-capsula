require "rails_helper"
require "timeout"
require_relative "../../support/password_recovery_data"

RSpec.describe "Recuperação concorrente no PostgreSQL", type: :model do
  include PasswordRecoveryData
  self.use_transactional_tests = false

  let(:ip) { "127.0.0.1" }
  let(:configuration) { Authentication::Configuration.new }
  let(:flow) { PasswordRecovery::Flow.new(configuration) }
  let(:owner) { eligible_user }
  let(:email) { owner.user_emails.order(:email).first.email }

  before { stub_recovery_environment }

  after do
    PasswordRecoveryRequest.where(user: owner).delete_all
    PersonalRecoveryCode.where(user: owner).delete_all
    [ UserSession, RegistrationSession, UserEmail, UserPhone ].each { |model| model.where(user: owner).delete_all }
    owner.reload.destroy!
    helpers = %w[ContactVerificationDeliveryJob PasswordRecoveryNotificationJob]
    SolidQueue::Job.where(class_name: helpers).destroy_all
    AuthenticationRateLimit.where(scope: %w[recovery_ip recovery_identity recovery_contact recovery_request]).delete_all
  end

  def start_thread(entered, &operation)
    Thread.new do
      User.connection_pool.with_connection do |connection|
        entered << connection.select_value("SELECT pg_backend_pid()")
        operation.call
      end
    end
  end

  def complete_with_personal_code
    value = Authentication::SessionToken.generate
    PersonalRecoveryCode.create!(user: owner, code_digest: Authentication::SessionToken.digest(value))
    request, = flow.start(email:, ip:)
    challenge = flow.issue(request, email:, ip:)
    expect(flow.confirm(request.reload, id: challenge, code: delivered_code(challenge), ip:)).to be true
    [ request.reload, value ]
  end

  def finish(request_id, personal_code)
    flow.complete(PasswordRecoveryRequest.find(request_id), password: PasswordRecoveryData::NEW_PASSWORD, personal_code:, ip:)
  end

  it "consome o código pessoal uma vez em conclusões concorrentes" do
    request, code = complete_with_personal_code
    entered = Queue.new
    ready = Queue.new
    workers = 2.times.map do
      start_thread(entered) do
        ready.pop
        finish(request.id, code)
      end
    end
    Timeout.timeout(15) do
      expect(workers.map { entered.pop }.uniq.size).to eq(2)
      workers.each { ready << true }
      expect(workers.map(&:value).count(true)).to eq(1)
    end
    expect(request.reload.completion_method).to eq("email_and_code")
    expect(PersonalRecoveryCode.find_by!(user: owner).consumed_at).to be_present
    expect(PasswordRecoveryNotification.where(user: owner).count).to eq(2)
  ensure
    workers&.each { |worker| worker.kill.join }
  end

  it "recusa a senha antiga de um login iniciado antes do commit da redefinição" do
    request, code = complete_with_personal_code
    entered = Queue.new
    service = Authentication::CustomerSessions.new(configuration)
    address = email
    owner.with_lock do
      waiting = start_thread(entered) { service.login(address, AuthenticationData::PASSWORD) }
      @waiting = waiting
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
      expect(finish(request.id, code)).to be true
    end
    expect(Timeout.timeout(12) { @waiting.value }).to be_nil
    expect(UserSession.where(user: owner)).to be_empty
    expect(service.login(address, PasswordRecoveryData::NEW_PASSWORD).first.user_id).to eq(owner.id)
  ensure
    @waiting&.kill&.join
  end
end
