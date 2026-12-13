class AuthenticationRateLimit < ApplicationRecord
  attr_readonly :id, :scope, :subject_digest, :window_started_at, :window_ends_at
end
