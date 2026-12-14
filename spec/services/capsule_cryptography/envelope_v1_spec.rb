require "rails_helper"
require "stringio"

RSpec.describe CapsuleCryptography::EnvelopeV1 do
  let(:fixtures) { Rails.root.join("tests/fixtures") }
  let(:project) { JSON.parse(File.read(fixtures.join("rf002-v1.json"))).fetch("project") }
  let(:interop) { JSON.parse(File.read(fixtures.join("rf010-interop-v1.json"))) }
  let(:identifiers) do
    { capsule_id: project.fetch("capsule_uuid"), deposit_id: project.fetch("deposit_uuid"),
      object_id: project.fetch("object_uuid"), purpose: "message", crypto_version: 1, key_generation: 1 }
  end
  let(:identity) { CapsuleCryptography::EnvelopeIdentity.new(**identifiers) }
  let(:key) { binary(project.fetch("okm")) }
  let(:nonce) { binary(project.fetch("nonce")) }

  def binary(hex) = [ hex ].pack("H*")

  def encode(plaintext, identity:, key:, nonce:)
    output = StringIO.new("".b)
    sha256 = described_class.encrypt(StringIO.new(plaintext), output, identity:, key:, nonce:, plaintext_size: plaintext.bytesize)
    [ output.string, sha256 ]
  end

  def authenticate(bytes, identity:, key:, sha256: Digest::SHA256.digest(bytes), size: bytes.bytesize)
    described_class.authenticate(StringIO.new(bytes), identity:, key:, envelope_size: size, sha256:)
  end

  it "reproduces the RF002 envelope, field offsets and external digest" do
    plaintext = binary(project.fetch("plaintext"))
    envelope, sha256 = encode(plaintext, identity:, key:, nonce:)
    expect(identity.aad.bytesize).to eq(55)
    expect(envelope.byteslice(0, 6)).to eq(binary("010100000001"))
    { 6 => :capsule_id, 22 => :deposit_id, 38 => :object_id }.each do |offset, field|
      expect(envelope.byteslice(offset, 16)).to eq(binary(identifiers.fetch(field).delete("-")))
    end
    expect(envelope.getbyte(54)).to eq(2)
    expect(envelope.byteslice(55, 12)).to eq(nonce)
    expect(envelope.byteslice(67, plaintext.bytesize)).to eq(binary(project.fetch("ciphertext")))
    expect(envelope.byteslice(-16, 16)).to eq(binary(project.fetch("tag")))
    expect(envelope.bytesize).to eq(plaintext.bytesize + 83)
    expect(envelope).to eq(binary(project.fetch("envelope")))
    expect(sha256).to eq(binary(project.fetch("sha256")))
    expect(authenticate(envelope, identity:, key:, sha256:)).to eq(Digest::SHA256.digest(plaintext))
  end

  it "reproduces and authenticates every Ruby and Python RF010 envelope" do
    interop.fetch("objects").each do |vector|
      fields = vector.fetch("identity")
      expected_identity = CapsuleCryptography::EnvelopeIdentity.new(capsule_id: fields.fetch("capsule_uuid"),
        deposit_id: fields.fetch("deposit_uuid"), object_id: fields.fetch("object_uuid"),
        purpose: fields.fetch("content_type") == 1 ? "video" : "message",
        crypto_version: fields.fetch("crypto_version"), key_generation: fields.fetch("key_generation"))
      plaintext = binary(vector.fetch("plaintext"))
      expected_envelope = binary(vector.fetch("envelope"))
      shared_key = binary(interop.fetch("capsule_key"))
      sha256 = binary(vector.fetch("sha256"))
      expect(expected_identity.aad).to eq(binary(vector.fetch("aad")))
      expect(encode(plaintext, identity: expected_identity, key: shared_key, nonce: binary(vector.fetch("nonce"))))
        .to eq([ expected_envelope, sha256 ])
      expect(authenticate(expected_envelope, identity: expected_identity, key: shared_key, sha256:))
        .to eq(Digest::SHA256.digest(plaintext))
    end
  end

  it "processes several buffers as a single object and changes the envelope with the nonce" do
    plaintext = "\x00\xff\x03".b * (described_class::BUFFER_BYTES + 1)
    envelope, sha256 = encode(plaintext, identity:, key:, nonce:)
    other_envelope, = encode(plaintext, identity:, key:, nonce: CapsuleCryptography::NoncePolicy.nonce(2))
    expect(envelope).not_to eq(other_envelope)
    expect(authenticate(envelope, identity:, key:, sha256:)).to eq(Digest::SHA256.digest(plaintext))
  end

  it "rejects invalid versions and UUIDs before building AAD" do
    [ { crypto_version: 2 }, { key_generation: 2 }, { object_id: "bad" }, { purpose: "title" } ].each do |change|
      expect { CapsuleCryptography::EnvelopeIdentity.new(**identifiers.merge(change)) }.to raise_error(ArgumentError)
    end
  end

  it "rejects any changed byte even when supplied with the new SHA-256" do
    envelope = binary(project.fetch("envelope"))
    [ 0, 1, 5, 6, 22, 38, 54, 55, 67, envelope.bytesize - 1 ].each do |offset|
      changed = envelope.dup
      changed.setbyte(offset, changed.getbyte(offset) ^ 1)
      expect { authenticate(changed, identity:, key:) }.to raise_error(described_class::Failure)
    end
  end

  it "rejects a valid envelope for another reference or with incorrect length, key or digest" do
    bytes = binary(project.fetch("envelope"))
    replacement = "00112233-4455-4677-8899-aabbccddee00"
    [ { capsule_id: replacement }, { deposit_id: replacement }, { object_id: replacement }, { purpose: "video" } ].each do |change|
      expected = CapsuleCryptography::EnvelopeIdentity.new(**identifiers.merge(change))
      expect { authenticate(bytes, identity: expected, key:) }.to raise_error(described_class::Failure, "envelope_identity_mismatch")
    end
    expect { authenticate(bytes, identity:, key: "X" * 32) }.to raise_error(described_class::Failure, "authentication_failed")
    expect { authenticate(bytes, identity:, key:, sha256: "X" * 32) }.to raise_error(described_class::Failure)
    expect { authenticate(bytes.chop, identity:, key:, size: bytes.bytesize) }.to raise_error(described_class::Failure)
    expect { authenticate(bytes.byteslice(0, 82), identity:, key:) }.to raise_error(described_class::Failure)
    expect { authenticate(bytes, identity:, key:, size: described_class::MAX_BYTES + 1) }.to raise_error(described_class::Failure)
  end

  it "rejects short reads and short writes" do
    output = StringIO.new("".b)
    expect do
      described_class.encrypt(StringIO.new("x"), output, identity:, key:, nonce:, plaintext_size: 2)
    end.to raise_error(described_class::Failure, "incomplete_read")

    allow(output).to receive(:write).and_return(0)
    expect do
      described_class.encrypt(StringIO.new("x"), output, identity:, key:, nonce:, plaintext_size: 1)
    end.to raise_error(described_class::Failure, "incomplete_write")
  end
end
