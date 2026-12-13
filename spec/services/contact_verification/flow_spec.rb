require "rails_helper"
require_relative "../../support/contact_verification_data"

RSpec.describe ContactVerification::Flow, type: :model do
  include ContactVerificationData
  include ActiveSupport::Testing::TimeHelpers

  let(:registration) { Registration::Flow.new(Authentication::Configuration.new) }
  let(:configuration) { ContactVerification::Configuration.new }
  let(:session) { create_verification_account(registration)[1] }
  let(:contact) { session.user.user_emails.first }
  subject(:flow) { described_class.new(Authentication::Configuration.new, configuration) }

  before { stub_verification_environment }

  def issue
    flow.issue(session, channel: "email", contact_id: contact.id, ip: "127.0.0.1").dig(:verification, :id)
  end

  it "enfileira apenas o ID e descarta a carga protegida após entrega" do
    allow(ContactVerification::Code).to receive(:generate).and_return("092817")
    id = issue
    job = SolidQueue::Job.find_by!(class_name: "ContactVerificationDeliveryJob")
    expect(job.arguments.fetch("arguments")).to eq([ id ])
    challenge = ContactVerificationChallenge.find(id)
    expect(challenge.code_digest).to match(/\A[0-9a-f]{64}\z/)
    expect(challenge.attributes.to_json).not_to include("092817", contact.email, verification_environment["CONTACT_VERIFICATION_HMAC_SECRET"])
    expect(ContactVerification::SimulatedDelivery).to receive(:deliver)
      .with(channel: "email", recipient: contact.email, code: "092817").once.and_call_original
    2.times { ContactVerificationDeliveryJob.perform_now(id) }
    expect(challenge.reload).to have_attributes(delivered_at: be_present, delivery_payload: nil, consumed_at: nil)
  end

  it "registra tentativa de envio novamente sem criar desafio e sem permitir confirmação antes da entrega" do
    allow(ContactVerification::Code).to receive(:generate).and_return("092817")
    id = issue
    allow(ContactVerification::SimulatedDelivery).to receive(:deliver).and_return(false)
    expect { ContactVerificationDeliveryJob.perform_now(id) }.to change(SolidQueue::ScheduledExecution, :count).by(1)
    expect(ContactVerificationChallenge.sole).to have_attributes(delivered_at: nil, delivery_payload: be_present)
    expect(flow.confirm(session, id:, code: "092817", ip: "127.0.0.1")).to be false
    expect(ContactVerificationChallenge.sole.attempts_count).to eq(0)
    allow(ContactVerification::SimulatedDelivery).to receive(:deliver).and_call_original
    ContactVerificationDeliveryJob.perform_now(id)
    expect(flow.confirm(session, id:, code: "092817", ip: "127.0.0.1")).to be_a(Hash)
    expect(ContactVerificationChallenge.count).to eq(1)
  end

  it "não envia quando o desafio expirou ou foi revogado, preservando as reservas" do
    expired = issue
    travel 601.seconds
    expect(ContactVerification::SimulatedDelivery).not_to receive(:deliver)
    ContactVerificationDeliveryJob.perform_now(expired)
    expect(ContactVerificationChallenge.find(expired)).to have_attributes(delivery_payload: nil, revoked_at: be_present)
    revoked = issue
    travel 61.seconds
    pending = issue
    ContactVerificationDeliveryJob.perform_now(revoked)
    travel 601.seconds
    AuthenticationCleanupJob.perform_now
    expect(ContactVerificationChallenge.find(pending).delivery_payload).to be_nil
    travel 8.days
    AuthenticationCleanupJob.perform_now
    expect(ContactVerificationChallenge.count).to eq(0)
    expect(UserEmail.find(contact.id).verified_at).to be_nil
  end

  it "mantém o desafio anterior se o novo enqueue falhar" do
    id = issue
    travel 61.seconds
    allow(ContactVerificationDeliveryJob).to receive(:perform_later).and_wrap_original do |original, *arguments|
      original.call(*arguments)
      raise ContactVerification::Flow::EnqueueFailed
    end
    expect { issue }.to raise_error(ContactVerification::Flow::EnqueueFailed)
    expect(ContactVerificationChallenge.open.sole.id).to eq(id)
    expect(SolidQueue::Job.where(class_name: "ContactVerificationDeliveryJob").count).to eq(1)
  end

  it "reverte contato, tentativa, consumo e conclusão diante de falha transacional" do
    contact_id = contact.id
    session.user.user_emails.where.not(id: contact_id).update_all(verified_at: Time.current)
    session.user.user_phone.update!(verified_at: Time.current)
    allow(ContactVerification::Code).to receive(:generate).and_return("092817")
    id = issue
    ContactVerificationDeliveryJob.perform_now(id)
    user = session.user
    allow(user).to receive(:update!).and_wrap_original do |method, **attributes|
      method.call(**attributes)
      raise ActiveRecord::StatementInvalid, "falha sintética"
    end

    expect { flow.confirm(session, id:, code: "092817", ip: "127.0.0.1") }.to raise_error(ActiveRecord::StatementInvalid)
    expect(contact.reload.verified_at).to be_nil
    expect(user.reload).to have_attributes(registration_status: "pending_verification", registration_completed_at: nil)
    expect(ContactVerificationChallenge.find(id)).to have_attributes(consumed_at: nil, attempts_count: 0)
  end

  it "preserva integridade referencial para contato de outro usuário" do
    id = issue
    foreign = create_verification_account(registration)[1].user.user_emails.first
    expect {
      ContactVerificationChallenge.transaction(requires_new: true) do
        ContactVerificationChallenge.find(id).update_columns(user_email_id: foreign.id)
      end
    }.to raise_error(ActiveRecord::InvalidForeignKey)
    expect(ContactVerificationChallenge.find(id).user_email_id).to eq(contact.id)
  end

  it "limita solicitações separadamente por usuário, IP e contato" do
    limiter = Authentication::RateLimiter.new(Authentication::Configuration.new)
    now = Time.utc(2026, 12, 11, 8, 0, 0)
    15.times { expect(limiter.reserve_verification(:issue, ip: "127.0.0.1", user_id: session.user_id, contact: contact.id, now:)).to be_nil }
    expect(limiter.reserve_verification(:issue, ip: "127.0.0.2", user_id: session.user_id, contact: contact.id, now:)).to eq(3600)
    4.times { expect(limiter.reserve_verification(:issue, ip: "127.0.0.1", user_id: session.user_id, now:)).to be_nil }
    expect(limiter.reserve_verification(:issue, ip: "127.0.0.2", user_id: session.user_id, now:)).to eq(3600)
    60.times { expect(limiter.reserve_verification(:issue, ip: "127.0.0.3", user_id: SecureRandom.uuid, now:)).to be_nil }
    expect(limiter.reserve_verification(:issue, ip: "127.0.0.3", user_id: SecureRandom.uuid, now:)).to eq(3600)
    expect(limiter.reserve_verification(:confirm, ip: "127.0.0.3", user_id: session.user_id, now:)).to be_nil
  end

  it "recusa reutilização de chaves e configurações fora do intervalo" do
    env = verification_environment
    expect { ContactVerification::Configuration.new(env: env.merge("CONTACT_VERIFICATION_HMAC_SECRET" => env["AUTH_RATE_LIMIT_HMAC_SECRET"])) }
      .to raise_error(Authentication::Configuration::Invalid)
    expect { ContactVerification::Configuration.new(env: env.merge("CONTACT_VERIFICATION_TTL_SECONDS" => "0")) }
      .to raise_error(Authentication::Configuration::Invalid)
  end
end
