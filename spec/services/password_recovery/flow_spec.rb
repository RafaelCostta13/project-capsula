require "rails_helper"
require_relative "../../support/password_recovery_data"

RSpec.describe PasswordRecovery::Flow, type: :model do
  include PasswordRecoveryData
  include ActiveSupport::Testing::TimeHelpers

  let(:configuration) { Authentication::Configuration.new }
  let(:user) { eligible_user }
  let(:emails) { user.user_emails.order(:email).pluck(:email) }
  let(:ip) { "127.0.0.1" }
  subject(:flow) { described_class.new(configuration) }

  before { stub_recovery_environment }

  def prove(request, email)
    id = flow.issue(request.reload, email:, ip:)
    expect(flow.confirm(request.reload, id:, code: delivered_code(id), ip:)).to be true
    ContactVerificationChallenge.find(id)
  end

  def ready_request
    request, = flow.start(email: emails.first, ip:)
    emails.each { |email| prove(request, email) }
    request.reload
  end

  it "reverte senha, sessões, consumos e intenções se a fila falhar durante o commit" do
    request = ready_request
    code = PersonalRecoveryCode.create!(user:, code_digest: "a" * 64)
    session, = Authentication::CustomerSessions.new(configuration).issue(user)
    queue_total = SolidQueue::Job.count
    allow(PasswordRecoveryNotificationJob).to receive(:perform_later).and_wrap_original do |original, *arguments|
      original.call(*arguments)
      false
    end
    expect {
      flow.complete(request, password: PasswordRecoveryData::NEW_PASSWORD, personal_code: nil, ip:)
    }.to raise_error(ContactVerification::Challenges::EnqueueFailed)

    expect(user.reload.authenticate(AuthenticationData::PASSWORD)).to eq(user)
    expect(request.reload.completed_at).to be_nil
    expect(code.reload.revoked_at).to be_nil
    expect(session.reload.revoked_at).to be_nil
    expect(PasswordRecoveryNotification.count).to eq(0)
    expect(SolidQueue::Job.count).to eq(queue_total)
  end

  it "mantém a alteração após falha de envio e retenta o mesmo identificador" do
    request = ready_request
    expect(flow.complete(request, password: PasswordRecoveryData::NEW_PASSWORD, personal_code: nil, ip:)).to be true
    notice = PasswordRecoveryNotification.first
    jobs = SolidQueue::Job.where(class_name: "PasswordRecoveryNotificationJob")
    expect(jobs.map { |job| job.arguments.fetch("arguments") }).to match_array(PasswordRecoveryNotification.ids.map { |id| [ id ] })
    allow(ContactVerification::SimulatedDelivery).to receive(:security_notice).and_return(false)
    expect { PasswordRecoveryNotificationJob.perform_now(notice.id) }.to change(SolidQueue::ScheduledExecution, :count).by(1)
    expect(request.reload.completed_at).to be_present
    expect(user.reload.authenticate(PasswordRecoveryData::NEW_PASSWORD)).to eq(user)
    expect(notice.reload.delivered_at).to be_nil
    expect(ContactVerification::SimulatedDelivery).to receive(:security_notice).with(recipient: notice.user_email.email).once.and_call_original
    2.times { PasswordRecoveryNotificationJob.perform_now(notice.id) }
    expect(notice.reload.delivered_at).to be_present
  end

  it "vincula as provas ao endereço corrente e à finalidade no banco" do
    request = ready_request
    challenge = request.challenges.first
    expect {
      ContactVerificationChallenge.transaction(requires_new: true) do
        challenge.update_columns(purpose: "recovery_code")
      end
    }.to raise_error(ActiveRecord::InvalidForeignKey)
    challenge.user_email.update!(email: "alteracao-sintetica@example.invalid")
    expect(flow.complete(request, password: PasswordRecoveryData::NEW_PASSWORD, personal_code: nil, ip:)).to be false
    expect(user.reload.authenticate(AuthenticationData::PASSWORD)).to eq(user)
  end

  it "cifra a carga, não inclui código no job e bloqueia entrega tardia" do
    allow(ContactVerification::Code).to receive(:generate).and_return("071209")
    request, = flow.start(email: emails.first, ip:)
    id = flow.issue(request, email: emails.first, ip:)
    challenge = ContactVerificationChallenge.find(id)
    expect(challenge.attributes.keys).not_to include("code", "recipient")
    expect(challenge.delivery_payload).to be_present
    expect(challenge.delivery_payload).not_to eq("071209")
    expect(SolidQueue::Job.find_by!(class_name: "ContactVerificationDeliveryJob").arguments.fetch("arguments")).to eq([ id ])
    travel 601.seconds
    expect(ContactVerification::SimulatedDelivery).not_to receive(:deliver)
    ContactVerificationDeliveryJob.perform_now(id)
    expect(challenge.reload).to have_attributes(revoked_at: be_present, delivery_payload: nil)
    travel 8.days
    AuthenticationCleanupJob.perform_now
    expect(PasswordRecoveryRequest.count).to eq(0)
    expect(ContactVerificationChallenge.exists?(id)).to be false
    expect(user.user_emails.reload.count).to eq(2)
  end

  it "revoga a prova de emissão quando o contexto de origem é encerrado" do
    source, = Authentication::CustomerSessions.new(configuration).issue(user)
    issuer = PasswordRecovery::PersonalCodes.new(configuration)
    id = issuer.issue_challenge(source, email: emails.first, ip:)
    source.revoke
    expect(ContactVerification::SimulatedDelivery).not_to receive(:deliver)
    ContactVerificationDeliveryJob.perform_now(id)
    expect(ContactVerificationChallenge.find(id)).to have_attributes(delivered_at: nil, revoked_at: be_present, delivery_payload: nil)
    expect { issuer.issue_code(source, challenge_id: id, code: "071209", password: AuthenticationData::PASSWORD, ip:) }
      .to raise_error(PasswordRecovery::Flow::Invalid)
    expect(PersonalRecoveryCode.count).to eq(0)
  end
end
