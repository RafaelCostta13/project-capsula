class PublicCapsule < ApplicationRecord
  self.table_name = "public_capsules"
  self.primary_key = "id"

  def readonly?
    true
  end
end
