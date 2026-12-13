class Deposit < ApplicationRecord
  class CapsuleUnavailable < StandardError; end

  self.partial_inserts = true

  attr_readonly :id, :user_id, :capsule_id, :status, :created_at

  belongs_to :user
  # The public role cannot read the administrative table. The FK validates existence.
  belongs_to :capsule, optional: true
  has_one :video, class_name: "DepositVideo", inverse_of: :deposit

  validates :capsule_id, presence: true
  validates :title, length: { maximum: 150 }, allow_nil: true
  validates :status, inclusion: { in: %w[draft] }

  def self.start!(user:, capsule_id:, title:)
    raise CapsuleUnavailable unless Rails.env.local?

    transaction do
      lock_participating_capsule!(capsule_id)
      user.deposits.create!(capsule_id:, title:)
    end
  end

  def self.lock_participating_capsule!(capsule_id)
    sql = sanitize_sql_array([ "SELECT public.lock_capsule_for_deposit(?::uuid)", capsule_id ])
    opening_date = uncached { with_connection { |connection| connection.select_value(sql) } }
    raise ActiveRecord::RecordNotFound unless opening_date
    raise CapsuleUnavailable if Capsule.today > Capsule.last_participation_date(opening_date)
  end
end
