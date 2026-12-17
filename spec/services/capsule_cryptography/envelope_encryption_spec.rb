require "rails_helper"

RSpec.describe CapsuleCryptography::EnvelopeEncryption do
  let(:uuid) { SecureRandom.uuid }
  let(:service) { described_class.new(capsule_id: uuid, deposit_id: SecureRandom.uuid, owner_id: SecureRandom.uuid, object_id: SecureRandom.uuid) }
  let(:codec) { CapsuleCryptography::EnvelopeV1 }
  let(:authority) { CapsuleCryptography::NonceAuthority }
  let(:key) { "k" * 32 }
  let(:reference) { instance_double(authority::Reference) }
  let(:client) { instance_double(authority) }
  let(:source) { " linha\r\ne\u0301 \0 ".b }
  let(:profile) { CapsuleCryptography::SyntheticExecution }
  let(:parameters) { instance_double(CapsuleKeyParameter, crypto_version: 1, key_generation: 1) }
  let(:custody) { instance_double(CapsuleOperationalKey) }

  before do
    allow(profile).to receive(:validate!)
    allow(service).to receive(:authorize_deposit!)
  end

  def allow_reservation
    allow(CapsuleCryptography::KeyCustody).to receive(:recover).with(uuid)
      .and_yield(CapsuleCryptography::KeyCustody::RecoveredKey.new(key), parameters, custody)
    allow(authority::Reference).to receive(:from_custody).with(parameters, custody).and_return(reference)
    allow(authority).to receive(:open_for_encryption).and_yield(client)
  end

  it "checks exact bytes before reserving and exposes the artifact only within the consumer block" do
    allow_reservation
    expect(client).to receive(:reserve).with(reference:, purpose: "message", plaintext_bytes: source.bytesize)
      .and_return(CapsuleCryptography::NoncePolicy.nonce(1))

    artifact = service.message(plaintext: source, size: source.bytesize, text: true) do |result|
      bytes = result.each_chunk.to_a.join
      expect(bytes.bytesize).to eq(source.bytesize + 83)
      expect(result.sha256_hex).to eq(Digest::SHA256.hexdigest(bytes))
      expect(codec.authenticate(StringIO.new(bytes), identity: result.identity, key:, envelope_size: result.size, sha256: result.sha256))
        .to eq(Digest::SHA256.digest(source))
      result
    end
    expect { artifact.each_chunk.to_a }.to raise_error(IOError)
  end

  it "rejects invalid UTF-8, truncated or oversized input, digest mismatch and read failure before any reservation" do
    expect(authority).not_to receive(:open_for_encryption)
    expect do
      service.message(plaintext: "\xff".b, size: 1, text: true) { raise "unexpected result" }
    end.to raise_error(codec::Failure, "invalid_utf8")
    [ 1, source.bytesize + 1 ].each do |size|
      expect do
        service.message(plaintext: source, size:) { raise "unexpected result" }
      end.to raise_error(codec::Failure, "source_size_mismatch")
    end
    expect do
      service.message(plaintext: source, size: source.bytesize, expected_sha256: "a" * 64) { raise "unexpected result" }
    end.to raise_error(codec::Failure, "source_digest_mismatch")
    reader = StringIO.new(source)
    allow(reader).to receive(:read).and_raise(IOError)
    expect do
      service.message(plaintext: reader, size: source.bytesize) { raise "unexpected result" }
    end.to raise_error(codec::Failure, "temporary_io_failed")
  end

  it "discards a partial envelope after errors in writing, finalization or tag retrieval" do
    allow_reservation
    expect(client).to receive(:reserve).exactly(3).times.and_return(*[ 1, 2, 3 ].map { |value| CapsuleCryptography::NoncePolicy.nonce(value) })
    real_cipher_constructor = OpenSSL::Cipher.method(:new)
    %i[write final auth_tag].each do |operation|
      cipher = real_cipher_constructor.call("aes-256-gcm")
      allow(OpenSSL::Cipher).to receive(:new).with("aes-256-gcm").and_return(cipher)
      output = nil
      allow(codec).to receive(:encrypt).and_wrap_original do |original, input, file, **options|
        output = file
        if operation == :write
          allow(file).to receive(:write).with(anything).and_raise(Errno::ENOSPC)
        else
          allow(cipher).to receive(operation).and_raise(OpenSSL::Cipher::CipherError)
        end
        original.call(input, file, **options)
      end
      expect do
        service.message(plaintext: source, size: source.bytesize) { raise "unexpected result" }
      end.to raise_error(codec::Failure, operation == :write ? "temporary_io_failed" : "encryption_failed")
      expect(output).to be_closed
    end
  end

  it "does not forward diagnostics supplied by a failing plaintext source" do
    reader = StringIO.new(source)
    allow(reader).to receive(:read).and_raise(codec::Failure.new("conteúdo privado sintético"))
    expect(Rails.logger).to receive(:warn).with("rf022_encryption_failed code=encryption_failed")
    expect(authority).not_to receive(:open_for_encryption)

    expect do
      service.message(plaintext: reader, size: source.bytesize) { raise "unexpected result" }
    end.to raise_error(codec::Failure, "encryption_failed")
  end

  it "withholds the envelope if the approved revision changes after reservation" do
    allow_reservation
    video = instance_double(CapsuleCryptography::ApprovedVideo, size: source.bytesize,
      sha256: Digest::SHA256.hexdigest(source), approval_binding: { id: SecureRandom.uuid, content: {} })
    allow(CapsuleCryptography::ApprovedVideo).to receive(:new).and_return(video)
    allow(video).to receive(:each).and_yield(source)
    expect(video).to receive(:verify_current!).ordered
    expect(client).to receive(:reserve).ordered.and_return(CapsuleCryptography::NoncePolicy.nonce(1))
    expect(video).to receive(:verify_current!).ordered.and_raise(codec::Failure, "video_revision_changed")
    expect { service.video { raise "unexpected result" } }.to raise_error(codec::Failure, "video_revision_changed")
  end
end
