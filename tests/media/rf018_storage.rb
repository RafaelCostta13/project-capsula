abort "Use o perfil público TEST" unless Rails.env.test? && ApiProfile.current == "public"
ApiProfile.database_role!("capsule_public")

command, identifier = ARGV
config = Storage::Configuration.new(:temporary_videos)
storage = Storage::Registry.fetch(:temporary_videos)

case command
when "transactions"
  count = ApplicationRecord.with_connection do |connection|
    connection.select_value(<<~SQL)
      SELECT count(*) FROM pg_stat_activity
      WHERE usename = current_user AND pid <> pg_backend_pid()
        AND datname = current_database()
        AND state IN ('idle in transaction', 'idle in transaction (aborted)')
    SQL
  end
  puts({ open_transactions: count }.to_json)
when "snapshot"
  video = DepositVideo.find(identifier)
  puts({ source: video.storage_key, output: video.processing&.output_storage_key, video_id: video.id }.to_json)
when "objects"
  keys = JSON.parse(identifier)
  abort "Formato inválido" unless Storage::Service::VIDEO_KEY.match?(keys.fetch("source")) &&
    (keys["output"].nil? || Storage::Service::PROCESSED_KEY.match?(keys["output"]))
  result = keys.slice("source", "output").compact.transform_values do |key|
    begin
      info = storage.head_object(key:)
      digest = Digest::SHA256.new
      storage.stream_object(key:, size: info.size) { |chunk| digest.update(chunk) }
      unsigned = Aws::S3::Client.new(endpoint: config.endpoint, region: config.region,
        force_path_style: true, unsigned_operations: [ :get_object ], credentials: Aws::Credentials.new("anonymous", "anonymous"))
      begin
        unsigned.get_object(bucket: config.bucket, key:)
        abort "Leitura anônima indevidamente permitida"
      rescue Aws::S3::Errors::AccessDenied
        # O objeto está presente e a mesma operação sem assinatura é vedada.
      end
      digest.hexdigest
    rescue Storage::Errors::ObjectNotFoundError
      nil
    end
  end
  result["original_storage_status"] = DepositVideo.find_by(id: keys.fetch("video_id"))&.original_storage_status
  puts(result.to_json)
else
  abort "Comando inválido"
end
