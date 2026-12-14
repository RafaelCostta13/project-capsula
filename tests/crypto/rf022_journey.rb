require "stringio"
require "tempfile"

module Rf022Journey
  CRYPTO = CapsuleCryptography
  MESSAGE = "  e\u0301 e é\r\nMensagem sintética.\n".b.freeze

  def self.assert(value, label)
    abort "RF022: #{label}" unless value
  end

  def self.failure(code)
    yield
    abort "RF022: resultado indevidamente entregue"
  rescue CapsuleCryptography::EnvelopeV1::Failure => error
    assert(error.message == code, "falha divergente #{error.message}")
  end

  def self.run(data, mode, directory, baseline)
    CRYPTO::SyntheticExecution.validate!
    arguments = data.slice(:capsule_id, :deposit_id, :owner_id, :object_id)
    video = CRYPTO::EnvelopeEncryption.new(**arguments)
    message = CRYPTO::EnvelopeEncryption.new(**arguments.merge(object_id: data.fetch(:message_id)))

    case mode
    when "unapproved_video"
      other = CRYPTO::EnvelopeEncryption.new(**arguments.merge(object_id: SecureRandom.uuid))
      failure("video_revision_not_approved") { other.video { abort "resultado indevido" } }
      puts "RF022: revisão não aprovada recusada"
      return
    when "wrong_owner"
      other = CRYPTO::EnvelopeEncryption.new(**arguments.merge(owner_id: SecureRandom.uuid))
      failure("deposit_not_eligible") { other.video { abort "resultado indevido" } }
      puts "RF022: titular divergente recusado"
      return
    when "run"
      # Continue with the integrated exercise.
    else
      failure(mode) { message.message(plaintext: MESSAGE, size: MESSAGE.bytesize) { abort "resultado indevido" } }
      puts "RF022: #{mode} recusado"
      return
    end

    config = Storage::Configuration.new(:video_encryption)
    storage = Storage::Registry.fetch(:video_encryption)
    assert(storage.head_object(key: data.fetch(:object_key)).size == data.fetch(:source_size), "HEAD com papel RF022")
    client = Storage::ClientFactory.build(config)
    begin
      client.put_object(bucket: config.bucket, key: data.fetch(:object_key) + "-forbidden", body: "synthetic")
      abort "RF022: escrita S3 indevidamente autorizada"
    rescue Aws::S3::Errors::AccessDenied
    end

    Tempfile.create("rf022-cipher-failure-", anonymous: true) do |closed_output|
      closed_output.close
      # Real reservation, with a deliberately failing output on the first
      # cipher invocation. The normal attempt below uses a fresh nonce.
      codec = CRYPTO::EnvelopeV1
      codec.singleton_class.prepend(Module.new do
        define_method(:encrypt) do |input, output, **options|
          if closed_output
            failing_output = closed_output
            closed_output = nil
            super(input, failing_output, **options)
          else
            super(input, output, **options)
          end
        end
      end)
      failure("temporary_io_failed") do
        message.message(plaintext: MESSAGE, size: MESSAGE.bytesize) { abort "resultado indevido" }
      end
    end

    rss_before = File.read("/proc/self/status")[/^VmHWM:\s+(\d+)/, 1] if File.readable?("/proc/self/status")
    video_nonce = video.video do |result|
      check_result(result, directory, "video", data.fetch(:source_digest), expected_counter: baseline + 2)
    end
    rss_after = File.read("/proc/self/status")[/^VmHWM:\s+(\d+)/, 1] if rss_before
    message_nonce = message.message(plaintext: MESSAGE, size: MESSAGE.bytesize, text: true) do |result|
      check_result(result, directory, "message", Digest::SHA256.hexdigest(MESSAGE), expected_counter: baseline + 3)
    end
    assert(video_nonce != message_nonce, "nonce repetido")
    assert(Deposit.exists?(id: data.fetch(:deposit_id), status: "draft"), "depósito alterado")
    assert(DepositVideoApproval.exists?(content_version_id: data.fetch(:object_id)), "aprovação alterada")
    assert(storage.verify_integrity(key: data.fetch(:object_key), expected_sha256: data.fetch(:source_digest)).status == :ok,
      "origem alterada")
    puts "RF022: vídeo e mensagem autenticados, contadores #{baseline + 2} e #{baseline + 3} após descarte da reserva #{baseline + 1}"
    puts "RF022: vídeo de #{data.fetch(:source_size)} bytes, pico RSS #{rss_before} → #{rss_after} KiB" if rss_after
    puts "Ruby #{RUBY_VERSION}, ruby-openssl #{OpenSSL::VERSION}, #{OpenSSL::OPENSSL_LIBRARY_VERSION}"
  end

  def self.check_result(result, directory, label, expected_plaintext, expected_counter:)
    output = File.join(directory, "#{label}.envelope")
    File.open(output, "wb", 0o644) do |file|
      result.each_chunk do |bytes|
        assert(bytes.bytesize <= 65_536, "buffer de entrega excedido")
        file.write(bytes)
      end
    end
    File.open(output, "rb") do |file|
      assert(Digest::SHA256.file(output).digest == result.sha256, "SHA-256 do envelope")
      authenticated = CRYPTO::EnvelopeVerification.authenticate(file, identity: result.identity, envelope_size: result.size, sha256: result.sha256)
      assert(authenticated.unpack1("H*") == expected_plaintext, "SHA-256 dos bytes autenticados")
      file.seek(55)
      nonce = file.read(12)
      assert(nonce == CRYPTO::NoncePolicy.nonce(expected_counter), "sequência inesperada")
      nonce
    end
  end
end

abort "Use a jornada descartável RF022" unless Rails.env.local?
mode, directory, baseline = ARGV
data = JSON.parse($stdin.read, symbolize_names: true)
Rf022Journey.run(data, mode, directory, Integer(baseline || "0"))
