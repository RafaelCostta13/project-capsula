class Capsule < ApplicationRecord
  NONCOMMERCIAL_SCHEMA_VERSIONS = [ 20261212080000, 20261212090000, 20261212100000, 20261213090000, 20261213100000,
    20261214090000, 20261214100000, 20261214120000, 20261214130000 ].freeze
  STATES = %w[draft published suspended].freeze
  MAX_INTEGER = (2**63) - 1
  EDITABLE_FIELDS = %w[name description opening_date price_cents currency].freeze
  SENSITIVE_FIELDS = %w[opening_date price_cents currency].freeze
  DATE_FORMAT = /\A[0-9]{4}-[0-9]{2}-[0-9]{2}\z/
  UUID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

  # Let PostgreSQL provide the state without granting the API INSERT on that column.
  self.partial_inserts = true

  attr_readonly :id, :created_by_admin_id, :created_at

  belongs_to :created_by_admin, class_name: "AdminUser", inverse_of: :created_capsules

  belongs_to :cover, class_name: "CapsuleCover", optional: true
  has_one :first_publication, class_name: "CapsulePublication"
  has_one :key_parameters, class_name: "CapsuleKeyParameter"
  has_many :deposits

  validates :name, presence: true, length: { maximum: 150 }
  validates :description, format: { without: %r{</?[A-Za-z]|<[!?]} }, allow_nil: true
  validates :state, inclusion: { in: STATES }
  validates :state, inclusion: { in: %w[draft] }, on: :create
  validate :published_fields_complete, unless: :draft?
  validate :published_currency_unchanged, if: :will_save_change_to_currency?
  validate :opening_change_allowed, if: :will_save_change_to_opening_date?
  validates :currency, inclusion: { in: %w[BRL] }, allow_nil: true
  validates :currency, presence: true, if: -> { price_cents.present? }
  validate :valid_price_cents
  validate :future_opening_date, if: :will_save_change_to_opening_date?

  def self.civil_date(value)
    Date.iso8601(value, Date::GREGORIAN) if value.is_a?(String) && DATE_FORMAT.match?(value) && !value.start_with?("0000")
  rescue Date::Error
    nil
  end

  def self.today
    Time.current.in_time_zone("America/Sao_Paulo").to_date
  end

  def self.last_participation_date(opening_date)
    opening_date - 2 if opening_date
  end

  def draft?
    state == "draft"
  end

  def last_participation_date
    self.class.last_participation_date(opening_date)
  end

  def publication_issues(today: self.class.today)
    issues = required_publication_fields
    issues[:opening_date] = :participation_closed if last_participation_date && last_participation_date < today
    issues
  end

  # Any future commercial profile must use a real commitments check under the capsule lock.
  def editable_before_commitments?
    return false unless Rails.env.local? &&
      NONCOMMERCIAL_SCHEMA_VERSIONS.include?(self.class.connection_pool.migration_context.current_version)

    sql = self.class.sanitize_sql_array([ "SELECT public.capsule_has_deposit_commitments(?::uuid)", id ])
    !self.class.with_connection { |connection| connection.select_value(sql) }
  end

  def eligible_for_key_parameters_backfill?
    return false unless editable_before_commitments?

    sql = self.class.sanitize_sql_array([ "SELECT public.capsule_has_crypto_history(?::uuid)", id ])
    !self.class.with_connection { |connection| connection.select_value(sql) }
  end

  private

  def required_publication_fields
    issues = {}
    issues[:name] = :invalid if name.blank? || name.length > 150
    issues[:description] = :blank if description.blank?
    issues[:opening_date] = :blank unless opening_date
    issues[:price_cents] = :invalid unless price_cents&.positive?
    issues[:currency] = :invalid unless currency == "BRL"
    issues[:cover] = :missing unless cover
    issues
  end

  def published_fields_complete
    required_publication_fields.each { |field, issue| errors.add(field, issue) }
  end

  def published_currency_unchanged
    errors.add(:currency, :locked) if persisted? && first_publication
  end

  def opening_change_allowed
    if persisted? && !editable_before_commitments?
      errors.add(:opening_date, :commitments_check_required)
    elsif !draft? && last_participation_date && last_participation_date < self.class.today
      errors.add(:opening_date, :participation_closed)
    end
  end

  def valid_price_cents
    value = price_cents_before_type_cast
    return if value.nil? || (value.is_a?(Integer) && value.between?(1, MAX_INTEGER))

    errors.add(:price_cents, :invalid)
  end

  def future_opening_date
    errors.add(:opening_date, :invalid) if opening_date && opening_date <= self.class.today
  end
end
