require "rails_helper"
require "timeout"
require_relative "../../support/contact_verification_data"

RSpec.describe "Concorrência de verificação no PostgreSQL", type: :model do
  include ContactVerificationData

  self.use_transactional_tests = false

  before { stub_verification_environment }

  let(:registration) { Registration::Flow.new(Authentication::Configuration.new) }
  let(:flow) { ContactVerification::Flow.new(Authentication::Configuration.new, ContactVerification::Configuration.new) }
  let(:account_name) { "RF007 concorrência #{SecureRandom.hex(8)}" }

  def race(*operations)
    entered = Queue.new
    start = Queue.new
    threads = operations.map do |operation|
      Thread.new do
        User.connection_pool.with_connection do |connection|
          entered << connection.select_value("SELECT pg_backend_pid()")
          start.pop
          operation.call
        rescue Registration::Flow::Conflict, Registration::Flow::InvalidSession
          :conflict
        end
      end
    end
    Timeout.timeout(15) do
      expect(threads.map { entered.pop }.uniq.size).to eq(2)
      threads.each { start << true }
      threads.map(&:value)
    end
  ensure
    threads&.each { |thread| thread.kill.join }
  end

  after do
    users = User.where(name: account_name)
    challenges = ContactVerificationChallenge.where(user_id: users.select(:id))
    SolidQueue::Job.where(class_name: "ContactVerificationDeliveryJob").find_each do |job|
      job.destroy! if challenges.exists?(job.arguments.fetch("arguments").sole)
    end
    [ ContactVerificationChallenge, RegistrationSession, UserEmail, UserPhone ].each do |model|
      model.where(user_id: users.select(:id)).delete_all
    end
    users.delete_all
    AuthenticationRateLimit.where(scope: %w[verification_issue_ip verification_issue_user verification_issue_contact
      verification_confirm_ip verification_confirm_user verification_confirm_contact]).delete_all
  end

  it "consome no máximo uma vez e completa a conta uma única vez" do
    _, session, = create_verification_account(registration, name: account_name)
    contact = session.user.user_phone
    session.user.user_emails.update_all(verified_at: Time.current)
    allow(ContactVerification::Code).to receive(:generate).and_return("092817")
    id = flow.issue(session, channel: "whatsapp", contact_id: contact.id, ip: "127.0.0.1").dig(:verification, :id)
    ContactVerificationDeliveryJob.perform_now(id)
    verifier = flow
    operations = 2.times.map do
      -> { verifier.confirm(RegistrationSession.find(session.id), id:, code: "092817", ip: "127.0.0.1") }
    end
    results = race(*operations)
    expect(results.grep(Hash).size).to eq(1)
    expect(results - results.grep(Hash)).to all(be_in([ false, :conflict ]))
    expect(ContactVerificationChallenge.find(id)).to have_attributes(consumed_at: be_present, attempts_count: 1)
    expect(session.user.reload.registration_status).to eq("contacts_verified")
  end

  it "arbitra confirmação e troca concorrente do WhatsApp sem verificar o número substituto" do
    _, session, = create_verification_account(registration, name: account_name)
    phone = session.user.user_phone
    allow(ContactVerification::Code).to receive(:generate).and_return("092817")
    id = flow.issue(session, channel: "whatsapp", contact_id: phone.id, ip: "127.0.0.1").dig(:verification, :id)
    ContactVerificationDeliveryJob.perform_now(id)
    verifier, registrar = [ flow, registration ]
    confirmation = -> { verifier.confirm(RegistrationSession.find(session.id), id:, code: "092817", ip: "127.0.0.1") }
    correction = lambda do
      registrar.update_contacts(RegistrationSession.find(session.id), version: 0,
        password: AuthenticationData::PASSWORD, whatsapp: "+12025550102")
      :updated
    end

    result = race(confirmation, correction)
    challenge = ContactVerificationChallenge.find(id)
    phone.reload
    if result.include?(:updated)
      expect(phone).to have_attributes(phone_number: "+12025550102", verified_at: nil, verification_version: 1)
      expect(challenge).to have_attributes(revoked_at: be_present, consumed_at: nil)
    else
      expect(result.first).to be_a(Hash)
      expect(phone).to have_attributes(phone_number: "+12025550101", verified_at: be_present, verification_version: 0)
      expect(challenge.consumed_at).to be_present
    end
  end
end
