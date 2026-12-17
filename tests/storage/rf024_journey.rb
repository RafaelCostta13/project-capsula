require "net/http"
require "timeout"

# Run only in the disposable synthetic environment documented in ENCRYPTED_INTEGRITY_DEV.md.
module Rf024Journey
  MESSAGE = "Mensagem sintética RF023, e\u0301\r\n".b.freeze

  def self.assert(condition, message)
    abort "RF024: #{message}" unless condition
  end

  def self.setup_client(role)
    config = Storage::Configuration.new(role == "primary" ? :encrypted_setup_primary : :encrypted_setup_secondary)
    [ Storage::ClientFactory.build(config), config.bucket ]
  end

  def self.role_probe
    EncryptedStorage::Integrity::Policy.validate_worker!
    assert(ENV.keys.grep(/CAPSULE_(KEK|KEY_IDENTITY)|NONCE_DB|VIDEO_ENCRYPTION|ENCRYPTED_SETUP/).empty?, "segredos no perfil")
    assert(!File.exist?("/run/secrets/capsule-kek"), "montagem de custódia")
    [
      "SELECT wrapped_key FROM capsule_operational_keys LIMIT 1",
      "SELECT storage_key FROM deposit_videos LIMIT 1",
      "UPDATE encrypted_objects SET envelope_sha256 = NULL WHERE false",
      "DELETE FROM encrypted_object_transfers WHERE false"
    ].each do |sql|
      begin
        EncryptedObject.with_connection { |connection| connection.execute(sql) }
        abort "RF024: privilégio PostgreSQL indevido"
      rescue ActiveRecord::StatementInvalid => error
        raise unless error.cause.is_a?(PG::InsufficientPrivilege)
      end
    end
    EncryptedObject.with_connection do |connection|
      assert(connection.select_value(<<~SQL).zero?, "filas alheias visíveis")
        SELECT count(*) FROM solid_queue_jobs
        WHERE queue_name NOT IN ('encrypted_integrity', 'encrypted_integrity_schedule')
      SQL
    end
    # The plaintext fixture bucket exists only on the primary endpoint in this topology.
    client = Storage::ClientFactory.build(Storage::Configuration.new(:encrypted_repair_primary))
    begin
      client.head_object(bucket: Storage::Configuration::TEMPORARY_VIDEO_BUCKET, key: "temporary/videos/synthetic.mp4")
      abort "RF024: credencial corretiva com acesso a plaintext"
    rescue Aws::S3::Errors::ServiceError => error
      raise unless error.context.http_response.status_code == 403
    end
    begin
      Addrinfo.getaddrinfo("nonce-db", 5432)
      abort "RF024: rede de nonces acessível"
    rescue SocketError
      true
    end
    puts "RF024: privilégios PostgreSQL e rede de nonces verificados"
  end

  def self.damage(id, target, method)
    ApiProfile.database_role!("capsule_migrate")
    object = EncryptedObject.find(id)
    replica = object.replicas.find_by!(storage_role: target)
    assert(object.replicas.all? { |copy| copy.health_state == "healthy" }, "esperava integridade inicial")
    client, bucket = setup_client(target)
    key = replica.key_for(replica.selected_transfer_id)
    if method == "absent"
      client.delete_object(bucket:, key:)
    elsif method == "corrupt"
      # Only the small synthetic fixtures use this method.
      assert(object.envelope_size < 1.kilobyte, "fixture de corrupção excede o limite")
      bytes = client.get_object(bucket:, key:).body.read
      bytes.setbyte(67, bytes.getbyte(67) ^ 1)
      client.put_object(bucket:, key:, body: bytes)
    else
      abort "RF024: modo de dano inválido"
    end
    replica.update!(next_integrity_check_at: Time.current)
    puts replica.selected_transfer_id
  end

  def self.remove_plaintext(id)
    ApiProfile.database_role!("capsule_migrate")
    object = EncryptedObject.find(id)
    key = object.approved_content.fetch("storage_key")
    storage = Storage::Registry.fetch(:temporary_videos)
    storage.delete_temporary_video(key:)
    assert(!storage.object_exists?(key:), "fixture original ainda disponível")
    assert(DepositVideoApproval.exists?(object.approval_id), "aprovação original ausente")
    puts "RF024: plaintext da fixture indisponível e aprovação original presente"
  end

  def self.prepare_checks(id)
    ApiProfile.database_role!("capsule_migrate")
    object = EncryptedObject.find(id)
    assert(object.state == "redundant_verified", "RF023 ainda não confirmado")
    object.replicas.update_all(next_integrity_check_at: Time.current, dispatch_until: nil)
  end

  def self.wait_for(id, target = nil, previous = nil)
    object = EncryptedObject.find(id)
    Timeout.timeout(90) do
      loop do
        replicas = object.replicas.reload
        break if replicas.size == 2 && replicas.all? { |replica| replica.health_state == "healthy" } &&
          (!target || replicas.find { |replica| replica.storage_role == target }.selected_transfer_id != previous)

        sleep 0.2
      end
    end
    puts "RF024: duas cópias saudáveis"
  end

  def self.compete(id, target, kind)
    EncryptedStorage::Integrity::Policy.validate_worker!
    replica = EncryptedObjectReplica.find_by!(encrypted_object_id: id, storage_role: target)
    original_count = replica.transfers.count
    entered = Queue.new
    release = Queue.new
    reads = Queue.new
    selected_key = replica.key_for(replica.selected_transfer_id)
    if kind == "integrity"
      observer = Module.new do
        define_method(:verify_integrity) do |key:, **options|
          if key == selected_key
            reads << true
            entered << true
            release.pop
          end
          super(key:, **options)
        end
      end
      Storage::Service.prepend(observer)
    else
      observer = Module.new do
        define_method(:with_verified_snapshot) do |&operation|
          reads << true
          entered << true
          release.pop
          super(&operation)
        end
      end
      EncryptedStorage::Transfer.prepend(observer)
    end

    job = kind == "repair" ? EncryptedObjectRepairJob : EncryptedObjectIntegrityJob
    run = lambda do
      Thread.new do
        EncryptedObject.with_connection do |connection|
          pid = connection.select_value("SELECT pg_backend_pid()")
          job.perform_now(replica.id)
          pid
        end
      end
    end
    first = second = nil
    Timeout.timeout(15) do
      first = run.call
      entered.pop
      second = run.call
      second_pid = second.value
      release << true
      assert(first.value != second_pid, "esperava duas conexões PostgreSQL")
    end
    assert(reads.size == 1 && replica.reload.health_state == "healthy", "uma única execução de storage")
    assert(replica.transfers.count == original_count + (kind == "repair" ? 1 : 0), "número de candidatos")
    puts "RF024: #{kind} concorrente em duas conexões PostgreSQL, com uma única execução de storage"
  ensure
    release << true if release
    [ first, second ].compact.each { |thread| thread.join(1) }
  end

  def self.verify(id, target, previous)
    ApiProfile.database_role!("capsule_migrate")
    object = EncryptedObject.find(id)
    replica = object.replicas.find_by!(storage_role: target)
    replacement = replica.transfers.find(replica.selected_transfer_id)
    assert(replacement.replaces_transfer_id == previous && replica.transfers.exists?(previous), "histórico corretivo")
    assert(EncryptedStorageIncident.where(encrypted_object: object, storage_role: target,
      category: %w[copy_corrupted copy_missing], state: "resolved").exists?, "incidente sem resolução")
    identity = CapsuleCryptography::EnvelopeIdentity.new(capsule_id: object.capsule_id, deposit_id: object.deposit_id,
      object_id: object.object_uuid, purpose: object.purpose, crypto_version: object.crypto_version, key_generation: object.key_generation)
    digest = object.approved_content&.fetch("content_sha256") || Digest::SHA256.hexdigest(MESSAGE)
    key = [ ENV.fetch("RF023_TEST_KEY") ].pack("H*")
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    replicas = object.replicas.order(:storage_role).to_a
    stores = %i[encrypted_setup_primary encrypted_setup_secondary].map { |id| Storage::Registry.fetch(id) }
    locations = replicas.map { |copy| copy.key_for(copy.selected_transfer_id) }
    replicas.each_with_index do |copy, index|
      storage_id = copy.storage_role == "primary" ? :encrypted_setup_primary : :encrypted_setup_secondary
      storage = stores.fetch(index)
      location = locations.fetch(index)
      storage.get_object(key: location, anonymous: true) do |file, _|
        if index.zero?
          stores.last.stream_object(key: locations.last, size: object.envelope_size) do |chunk|
            assert(file.read(chunk.bytesize) == chunk, "igualdade binária")
          end
          assert(file.eof?, "tamanho da origem")
          file.rewind
        end
        actual = CapsuleCryptography::EnvelopeV1.authenticate(file, identity:, key:,
          envelope_size: object.envelope_size, sha256: object.envelope_sha256)
        assert(actual.unpack1("H*") == digest, "autenticação independente")
      end
      config = Storage::Configuration.new(storage_id)
      unsigned = Net::HTTP.get_response(URI("#{config.endpoint}/#{config.bucket}/#{location}"))
      assert(unsigned.code == "403", "cópia acessível a conexão anônima")
    end
    assert(Deposit.exists?(id: object.deposit_id, status: "draft"), "depósito deixou de ser rascunho")
    puts "RF024: envelope_bytes=#{object.envelope_size} verified_sha256=#{object.envelope_sha256.unpack1('H*')} " \
      "authentication_seconds=#{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(3)}"
  ensure
    key&.clear
  end
end

abort "RF024: use DEV descartável" unless Rails.env.development?
Rails.logger.level = Logger::WARN
command, *args = ARGV
case command
when "probe" then Rf024Journey.role_probe
when "damage" then Rf024Journey.damage(*args)
when "remove-plaintext" then Rf024Journey.remove_plaintext(*args)
when "prepare-checks" then Rf024Journey.prepare_checks(*args)
when "wait" then Rf024Journey.wait_for(*args)
when "compete" then Rf024Journey.compete(*args)
when "verify" then Rf024Journey.verify(*args)
else abort "RF024: modo inválido"
end
