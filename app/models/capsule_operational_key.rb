class CapsuleOperationalKey < ApplicationRecord
  self.filter_attributes += %i[wrapped_key key_identity]

  belongs_to :capsule_key_parameter

  def readonly?
    persisted? || super
  end

  def as_json(*)
    super(only: :created_at)
  end
end
