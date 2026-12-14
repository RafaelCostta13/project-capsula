class CapsuleKeyCustodyState < ApplicationRecord
  self.filter_attributes += %i[kek_check identity_check]

  def readonly?
    persisted? || super
  end
end
