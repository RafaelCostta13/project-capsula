require "rails_helper"
require_relative "../../support/customer_mfa_data"

RSpec.describe CustomerMfaNotificationJob, type: :model do
  include CustomerMfaData

  before { stub_mfa_environment }

  it "enfileira somente UUIDs, registra falha simulada e evita duplicar entregas" do
    user = eligible_user
    Mfa::Events.record(user, "mfa_activated")
    notices = CustomerMfaNotification.where(user:)
    expect(notices.count).to eq(2)
    jobs = SolidQueue::Job.where(class_name: described_class.name)
    expect(jobs.pluck(:arguments).map { |job| job.fetch("arguments").sole }).to match_array(notices.ids)
    notice = notices.first
    message = { recipient: notice.user_email.email, mfa_event: notice.event }
    allow(ContactVerification::SimulatedDelivery).to receive(:security_notice).with(**message).and_return(false)
    expect { described_class.perform_now(notice.id) }.to change(SolidQueue::ScheduledExecution, :count).by(1)
    expect(notice.reload.delivered_at).to be_nil

    expect(ContactVerification::SimulatedDelivery).to receive(:security_notice).with(**message).once.and_call_original
    2.times { described_class.perform_now(notice.id) }
    expect(notice.reload.delivered_at).to be_present
  end
end
