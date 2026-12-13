class CapsulePublication < ApplicationRecord
  self.primary_key = :capsule_id

  belongs_to :capsule
  attr_readonly :capsule_id, :published_at, :currency
end
