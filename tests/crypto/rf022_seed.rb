require Rails.root.join("spec/support/authentication_data")
require "tempfile"
include AuthenticationData

abort "Use um banco DEV descartável sem vídeos" unless Rails.env.development? && DepositVideo.none?
ApiProfile.database_role!("capsule_migrate")
Rails.logger.level = Logger::WARN

parameters = JSON.parse($stdin.read).first
capsule = Capsule.find(parameters.fetch("capsule_uuid"))
abort "Use a associação sintética RF022" unless capsule.key_parameters.master_id == CapsuleCryptography::SyntheticExecution::MASTER_ID

unless capsule.state == "published"
  cover = CapsuleCover.create!(capsule:, width: 1, height: 1)
  capsule.update!(cover:, state: "published", description: "Ensaio sintético RF022",
    opening_date: Capsule.today + 5, price_cents: 100, currency: "BRL")
  CapsulePublication.create!(capsule:, currency: capsule.currency, published_at: Time.current)
end

deposit = Deposit.find_by(capsule_id: capsule.id, title: "Título público") ||
  Deposit.start!(user: eligible_user, capsule_id: capsule.id, title: "Título público")
id = SecureRandom.uuid
key = DepositVideo.storage_key_for(deposit.id, id)
fixture = Rails.root.join("spec/fixtures/deposit_videos/processing-landscape.mp4")
size = 40_000_000
storage = Storage::Registry.fetch(:temporary_videos)

sha256 = Tempfile.create("rf022-synthetic-video-") do |file|
  file.binmode
  IO.copy_stream(fixture, file)
  file.write([ size - file.pos, "free" ].pack("Na4"))
  file.truncate(size)
  file.rewind
  digest = Digest::SHA256.file(file.path).hexdigest
  storage.put_object(key:, body: file, expected_size: size, content_type: "video/mp4")
  digest
end
uploaded_at = Time.current
video = DepositVideo.create!(id:, deposit:, storage_key: key, byte_size: size, content_type: "video/mp4",
  uploaded_at:, expires_at: uploaded_at + 24.hours, status: "validated", validated_at: uploaded_at,
  validation_started_at: uploaded_at, video_codec: "h264", container_format: "mp4",
  compatibility_status: "compatible", video_profile: DepositVideos::Profile::ID, content_sha256: sha256,
  duration_ms: 1_000, width: 320, height: 240, frame_rate: 24.0)
approval, = DepositVideos::Approval.new(deposit).approve(video.id, sha256)
puts JSON.generate(capsule_id: capsule.id, deposit_id: deposit.id, owner_id: deposit.user_id, object_id: approval.content_version_id,
  object_key: key, source_digest: sha256, source_size: size, message_id: SecureRandom.uuid, parameters:)
