require "digest"
require "net/http"
require "tempfile"
require Rails.root.join("spec/support/authentication_data")
require Rails.root.join("spec/support/encrypted_storage_data")

module Rf023Journey
  extend AuthenticationData
  extend EncryptedStorageData

  MESSAGE = "Mensagem sintética RF023, e\u0301\r\n".b.freeze

  def self.assert(value, label)
    abort "RF023: #{label}" unless value
  end

  def self.seed
    ApiProfile.database_role!("capsule_migrate")
    if Capsule.none?
      deposit = rf023_deposit
      CapsulePublication.create!(capsule_id: deposit.capsule_id, currency: "BRL", published_at: Time.current)
      processed = Deposit.create!(capsule_id: deposit.capsule_id, user_id: deposit.user_id)
    else
      assert(Capsule.count == 1 && Deposit.count == 2 && DepositVideo.none? && EncryptedObject.none? &&
        CapsuleKeyParameter.exists?(master_id: CapsuleCryptography::SyntheticExecution::MASTER_ID),
        "use banco DEV descartável e vazio")
      deposit, processed = Deposit.order(:created_at).to_a
    end
    video = seed_video(deposit, "processing-landscape.mp4", size: 40_000_000)
    DepositVideos::Approval.new(deposit).approve(video.id, video.content_sha256)
    seed_video(processed, "processing-hevc.mp4")
    request = DepositVideos::ProcessingRequest.new(processed).enqueue
    puts({ capsule_id: deposit.capsule_id, deposit_id: deposit.id, owner_id: deposit.user_id,
      video: video.id, processed_deposit_id: processed.id, processing_id: request.id, message: SecureRandom.uuid }.to_json)
  end

  def self.seed_video(deposit, fixture, size: nil)
    id = SecureRandom.uuid
    key = DepositVideo.storage_key_for(deposit.id, id)
    type = "video/mp4"
    attributes = Tempfile.create("rf023-video-") do |file|
      file.binmode
      IO.copy_stream(Rails.root.join("spec/fixtures/deposit_videos", fixture), file)
      if size
        file.write([ size - file.pos, "free" ].pack("Na4"))
        file.truncate(size)
      end
      file.rewind
      sha256 = Digest::SHA256.file(file.path).hexdigest
      inspection = DepositVideos::Metadata.new(DepositVideos::Probe.new(DepositVideos::ValidationConfiguration.new).call(file), type)
      profile = DepositVideos::Profile.new(inspection, file.size)
      assert(profile.status == (size ? "compatible" : "transcoding_required"), "classificação da fixture #{profile.status}")
      file.rewind
      Storage::Registry.fetch(:temporary_videos).put_object(key:, body: file, content_type: type)
      inspection.attributes.merge(byte_size: file.size, content_sha256: size && sha256, compatibility_status: profile.status)
    end
    now = Time.current.change(usec: 0)
    DepositVideo.create!(**attributes, id:, deposit:, storage_key: key, content_type: type,
      uploaded_at: now, expires_at: now + 24.hours, status: "validated", validated_at: now, validation_started_at: now, video_profile: DepositVideos::Profile::ID)
  end

  def self.replace_failed_fixture(data)
    ApiProfile.database_role!("capsule_migrate")
    deposit = Deposit.find(data.fetch(:processed_deposit_id))
    assert(deposit.video.processing.status == "processing_failed" && deposit.video.approval.nil?, "fixture sem falha de processamento")
    deposit.video.processing.delete
    deposit.video.delete
    seed_video(deposit, "processing-hevc.mp4")
    puts data.merge(processing_id: DepositVideos::ProcessingRequest.new(deposit).enqueue.id).to_json
  end

  def self.approve_processed(data)
    ApiProfile.database_role!("capsule_migrate")
    processing = DepositVideoProcessing.find(data.fetch(:processing_id))
    assert(processing.status == "processed", "processamento #{processing.status} #{processing.processing_error_code}")
    approval, = DepositVideos::Approval.new(Deposit.find(data.fetch(:processed_deposit_id)))
      .approve(processing.output_version_id, processing.output_sha256)
    assert(approval.source == "processed", "aprovação do resultado processado")
    puts approval.content_version_id
  end

  def self.produce(data, type, object_id)
    CapsuleCryptography::SyntheticExecution.validate!
    params = data.slice(:capsule_id, :deposit_id, :owner_id)
    params[:deposit_id] = data.fetch(:processed_deposit_id) if type == "processed"
    params[:object_id] = object_id
    service = CapsuleCryptography::EnvelopeEncryption.new(**params)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    consume = lambda do |result|
      object = EncryptedStorage::Preservation.store(result)
      assert(object.replicas.find_by!(storage_role: "primary").verified?, "gravação primária")
      # Re-deliver the very same artifact while it is still available.
      assert(EncryptedStorage::Preservation.store(result).id == object.id, "reenvio idempotente")
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      rss = File.read("/proc/self/status")[/^VmHWM:\s+(\d+)/, 1]
      puts "rf023_measurement stage=ingest plaintext=#{object.plaintext_size} envelope=#{object.envelope_size} " \
        "digest=#{result.sha256_hex} seconds=#{elapsed.round(3)} peak_rss_kib=#{rss}"
      puts object.id
    end
    if type == "message"
      service.message(plaintext: MESSAGE, size: MESSAGE.bytesize, text: true, &consume)
    else
      service.video(&consume)
    end
  end

  def self.probe_worker
    EncryptedStorage::Preservation.validate_worker!
    assert(ENV.keys.grep(/CAPSULE_(KEK|KEY_IDENTITY)|NONCE_DB|VIDEO_ENCRYPTION/).empty?, "segredos indevidos")
    assert(!File.exist?("/run/secrets/capsule-kek"), "montagem KEK indevida")
    assert(EncryptedObject.connection.select_value("SELECT count(*) FROM solid_queue_jobs WHERE queue_name <> 'encrypted_replication'").zero?,
      "visibilidade de filas não relacionadas")
    [
      "SELECT wrapped_key FROM capsule_operational_keys LIMIT 1",
      "UPDATE encrypted_objects SET envelope_sha256 = NULL WHERE false",
      "DELETE FROM encrypted_objects WHERE false"
    ].each do |statement|
      begin
        EncryptedObject.connection.execute(statement)
        abort "RF023: privilégio PostgreSQL indevido"
      rescue ActiveRecord::StatementInvalid => error
        raise unless error.cause.is_a?(PG::InsufficientPrivilege)
      end
    end
    begin
      Addrinfo.getaddrinfo("nonce-db", 5432)
      abort "RF023: autoridade de nonces visível na rede de replicação"
    rescue SocketError
      true
    end
  end

  def self.verify(id)
    probe_worker
    object = EncryptedObject.find(id)
    assert(object.state == "redundant_verified", "estado #{object.state}")
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    primary, secondary = object.replicas.order(:storage_role).to_a
    stores = %i[encrypted_primary encrypted_secondary].map { |target| Storage::Registry.fetch(target) }
    keys = [ primary, secondary ].map { |replica| replica.key_for(replica.selected_transfer_id) }
    stores.first.get_object(key: keys.first, anonymous: true) do |origin, _|
      stores.last.stream_object(key: keys.last, size: object.envelope_size) do |chunk|
        assert(origin.read(chunk.bytesize) == chunk, "igualdade binária")
      end
      assert(origin.eof?, "tamanho da origem")
    end
    keys.zip(stores, %i[encrypted_primary encrypted_secondary]).each do |key, store, target|
      cfg = Storage::Configuration.new(target)
      digest = object.envelope_sha256.unpack1("H*")
      assert(store.verify_integrity(key:, expected_sha256: digest, expected_size: object.envelope_size).status == :ok, "digest")
      unsigned = Net::HTTP.get_response(URI("#{cfg.endpoint}/#{cfg.bucket}/#{key}"))
      assert(unsigned.code == "403", "leitura anônima bloqueada")
    end
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    rss = File.read("/proc/self/status")[/^VmHWM:\s+(\d+)/, 1]
    puts "rf023_measurement stage=verify copies=2 copy_size=#{object.envelope_size} bytes=#{4 * object.envelope_size} " \
      "seconds=#{elapsed.round(3)} peak_rss_kib=#{rss}"
  end

  def self.authenticate(id)
    ApiProfile.database_role!("capsule_migrate")
    object = EncryptedObject.find(id)
    identity = CapsuleCryptography::EnvelopeIdentity.new(capsule_id: object.capsule_id, deposit_id: object.deposit_id,
      object_id: object.object_uuid, purpose: object.purpose, crypto_version: object.crypto_version, key_generation: object.key_generation)
    expected = object.approved_content&.fetch("content_sha256") || Digest::SHA256.hexdigest(MESSAGE)
    object.replicas.each do |replica|
      store = Storage::Registry.fetch(replica.storage_role == "primary" ? :encrypted_setup_primary : :encrypted_setup_secondary)
      store.get_object(key: replica.key_for(replica.selected_transfer_id), anonymous: true) do |file, _|
        # The verification process has the test key and reads both copies independently.
        actual = CapsuleCryptography::EnvelopeV1.authenticate(file, identity:, key: [ ENV.fetch("RF023_TEST_KEY") ].pack("H*"),
          envelope_size: object.envelope_size, sha256: object.envelope_sha256)
        assert(actual.unpack1("H*") == expected, "autenticação independente #{replica.storage_role}")
      end
    end
    if object.purpose == "video"
      source = object.approved_content
      check = Storage::Registry.fetch(:video_encryption).verify_integrity(key: source.fetch("storage_key"), expected_sha256: expected)
      assert(check.status == :ok && DepositVideoApproval.exists?(object.approval_id), "aprovação e vídeo preservados")
    end
    assert(Deposit.exists?(id: object.deposit_id, status: "draft"), "depósito selado")
    puts "RF023: ambas as cópias autenticadas e depósito draft"
  end

  def self.nonces(data, envelope_ids)
    configuration = CapsuleCryptography::NonceConnection.new("read")
    counts = configuration.open do |connection|
      connection.exec_params("SELECT reserved_operations, consumed_blocks FROM nonce_authority.status($1, $2, $3)",
        [ configuration.authority_id, configuration.environment, data.fetch(:capsule_id) ]).values.first.map(&:to_i)
    end
    attempts = EncryptedObject.where(capsule_id: data.fetch(:capsule_id))
    verified = attempts.where(id: envelope_ids, state: "redundant_verified")
    assert(verified.count == envelope_ids.size, "três jornadas preservadas")
    expected = attempts.sum { |object| CapsuleCryptography::NoncePolicy.blocks(object.plaintext_size) }
    assert(counts == [ attempts.count, expected ], "contadores de nonce divergentes #{counts}")
    puts "RF023: #{counts.first} reservas e #{counts.last} blocos, uma reserva por envelope"
  end
end

abort "RF023: use DEV descartável" unless Rails.env.development?
Rails.logger.level = Logger::WARN
command, *args = ARGV
case command
when "seed" then Rf023Journey.seed
when "replace_failed_fixture" then Rf023Journey.replace_failed_fixture(JSON.parse($stdin.read, symbolize_names: true))
when "processed" then Rf023Journey.approve_processed(JSON.parse($stdin.read, symbolize_names: true))
when "provision"
  ApiProfile.database_role!("capsule_custody")
  parameters = CapsuleKeyParameter.find_by!(capsule_id: args.fetch(0), master_id: CapsuleCryptography::SyntheticExecution::MASTER_ID)
  CapsuleCryptography::KeyCustody.with_secrets { |custody| custody.provision(parameters, ENV.fetch("RF023_TEST_KEY")) }
when "produce" then Rf023Journey.produce(JSON.parse($stdin.read, symbolize_names: true), *args)
when "crash"
  # Kill the one-shot synthetic producer after the recorded PUT and readback,
  # while its completion is deliberately uncommitted.
  fault = Module.new do
    def upload!(*)
      super
      Process.kill("KILL", Process.pid)
    end
  end
  EncryptedStorage::Transfer.prepend(fault)
  Rf023Journey.produce(JSON.parse($stdin.read, symbolize_names: true), "message", args.fetch(0))
when "verify" then Rf023Journey.verify(args.fetch(0))
when "authenticate" then Rf023Journey.authenticate(args.fetch(0))
when "nonces" then Rf023Journey.nonces(JSON.parse($stdin.read, symbolize_names: true), args)
else abort "RF023: modo inválido"
end
