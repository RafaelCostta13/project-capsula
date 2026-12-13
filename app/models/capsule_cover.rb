class CapsuleCover < ApplicationRecord
  self.partial_inserts = true

  belongs_to :capsule

  def metadata
    { content_type: Administration::CoverImage::CONTENT_TYPE, width:, height: }
  end
end
