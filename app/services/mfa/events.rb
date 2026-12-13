module Mfa
  module Events
    def self.record(user, event)
      user.user_emails.where.not(verified_at: nil).find_each do |email|
        notice = CustomerMfaNotification.create!(user:, user_email: email, event:)
        raise ContactVerification::Challenges::EnqueueFailed unless CustomerMfaNotificationJob.perform_later(notice.id)
      end
    rescue SolidQueue::Job::EnqueueError
      raise ContactVerification::Challenges::EnqueueFailed, cause: nil
    end
  end
end
