module DepositVideoData
  MP4 = [ 20, "ftyp", "isom", 0, "mp42" ].pack("Na4a4Na4").freeze
  WEBM = "\x1a\x45\xdf\xa3\x87\x42\x82\x84webm".b.freeze

  def video_deposit(user)
    author = AdminUser.create!(name: "Autor sintético", email: "#{SecureRandom.hex(8)}@example.invalid")
    capsule = Capsule.create!(name: "Cápsula sintética", created_by_admin: author, description: "Texto",
      opening_date: Capsule.today + 4, price_cents: 100, currency: "BRL")
    cover = CapsuleCover.create!(capsule:, width: 1, height: 1)
    capsule.update!(cover:, state: "published")
    user.deposits.create!(capsule:)
  end

  def multipart_video(data = MP4, parts: nil)
    boundary = "capsule-rf015-synthetic"
    parts ||= [ [ "video", "original-privado.txt", data ] ]
    body = parts.map do |name, filename, bytes|
      disposition = "Content-Disposition: form-data; name=\"#{name}\""
      disposition += "; filename=\"#{filename}\"" if filename
      "--#{boundary}\r\n#{disposition}\r\nContent-Type: text/plain\r\n\r\n".b + bytes + "\r\n"
    end.join + "--#{boundary}--\r\n"
    [ body, "multipart/form-data; boundary=#{boundary}" ]
  end

  def store_video_fixture(deposit, **attributes)
    DepositVideo.create!(video_attributes(deposit, **attributes))
  end

  def video_attributes(deposit, **attributes)
    id = attributes.fetch(:id, SecureRandom.uuid)
    uploaded_at = Time.current
    default = { id:, deposit_id: deposit.id, storage_key: DepositVideo.storage_key_for(deposit.id, id),
      byte_size: MP4.bytesize, content_type: "video/mp4", status: "uploaded",
      uploaded_at:, expires_at: uploaded_at + 24.hours }
    default.merge(attributes)
  end
end
