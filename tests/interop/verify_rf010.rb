# frozen_string_literal: true

# Laboratório offline. Todas as mensagens e chaves usadas aqui são públicas e sintéticas.
require "json"
require "openssl"
require "digest"

module RF010
  class Rejection < StandardError; end

  module_function

  def fixture(name)
    JSON.parse(File.binread(File.join(__dir__, "..", "fixtures", name)))
  end

  def binary(value, size: nil, error: "hex")
    unless value.is_a?(String) && /\A(?:[0-9a-f]{2})*\z/.match?(value) &&
           (size.nil? || value.bytesize == size * 2)
      raise Rejection, error
    end

    [ value ].pack("H*")
  end

  def uuid_bytes(value)
    unless value.is_a?(String) &&
           /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/.match?(value)
      raise Rejection, "uuid"
    end

    binary(value.delete("-"), size: 16)
  end

  def uuid_text(value)
    text = value.unpack("H8H4H4H4H12").join("-")
    uuid_bytes(text)
    text
  end

  def aad(identity)
    profile = identity.values_at("envelope_version", "crypto_version", "key_generation")
    kind = identity.fetch("content_type")
    unless profile.eql?([ 1, 1, 1 ]) && [ 1, 2 ].any? { |supported| supported.eql?(kind) }
      raise Rejection, "profile"
    end

    ids = identity.values_at("capsule_uuid", "deposit_uuid", "object_uuid")
    profile.pack("CCN") + ids.map { |id| uuid_bytes(id) }.join + [ kind ].pack("C")
  end

  def derive(vector)
    info = "capsule/key\x01".b + uuid_bytes(vector.fetch("capsule_uuid"))
    master = binary(vector.fetch("master"), size: 32)
    salt = binary(vector.fetch("salt"), size: 32)
    key = OpenSSL::KDF.hkdf(master, salt: salt, info: info, length: 32, hash: "SHA256")
    { "info" => info.unpack1("H*"), "okm" => key.unpack1("H*") }
  end

  def seal(key, vector)
    header = aad(vector.fetch("identity"))
    nonce = binary(vector.fetch("nonce"), size: 12)
    plaintext = binary(vector.fetch("plaintext"))
    cipher = OpenSSL::Cipher.new("aes-256-gcm")
    cipher.encrypt
    cipher.key = key
    cipher.iv = nonce
    cipher.auth_data = header
    ciphertext = (plaintext.empty? ? "".b : cipher.update(plaintext)) + cipher.final
    tag = cipher.auth_tag(16)
    envelope = header + nonce + ciphertext + tag
    {
      "aad" => header.unpack1("H*"), "ciphertext" => ciphertext.unpack1("H*"),
      "tag" => tag.unpack1("H*"), "envelope" => envelope.unpack1("H*"),
      "sha256" => Digest::SHA256.hexdigest(envelope)
    }
  end

  def parse_identity(envelope)
    raise Rejection, "structure" unless envelope.bytesize.between?(83, 4096)

    ev, cv, generation, capsule, deposit, object, kind =
      envelope.unpack("CCNa16a16a16C")
    {
      "envelope_version" => ev, "crypto_version" => cv, "key_generation" => generation,
      "capsule_uuid" => uuid_text(capsule), "deposit_uuid" => uuid_text(deposit),
      "object_uuid" => uuid_text(object), "content_type" => kind
    }
  end

  def authenticate(key, envelope, identity, digest)
    actual_identity = parse_identity(envelope)
    actual_aad = aad(actual_identity)
    raise Rejection, "identity" unless actual_aad == aad(identity)
    unless OpenSSL.fixed_length_secure_compare(Digest::SHA256.digest(envelope), digest)
      raise Rejection, "digest"
    end

    cipher = OpenSSL::Cipher.new("aes-256-gcm")
    cipher.decrypt
    cipher.key = key
    cipher.iv = envelope.byteslice(55, 12)
    cipher.auth_tag = envelope.byteslice(-16, 16)
    cipher.auth_data = actual_aad
    encrypted = envelope.byteslice(67, envelope.bytesize - 83)
    buffered = encrypted.empty? ? "".b : cipher.update(encrypted)
    buffered + cipher.final
  rescue OpenSSL::Cipher::CipherError
    raise Rejection, "authentication"
  end

  def assert(condition, message)
    raise Rejection, message unless condition
  end

  def verify_known(vectors, parameters, derivations, project)
    assert(vectors.fetch("profile_version").eql?(1), "versao_fixture")
    assert(vectors.fetch("parameters").eql?(parameters), "parametros_rf008")
    assert(vectors.fetch("capsule_key") == project.fetch("okm"), "chave_rf002")
    derivations.each do |vector|
      expected = vector.slice("info", "okm")
      assert(derive(vector) == expected && derive(vector) == expected, "hkdf")
    end
    key = binary(vectors.fetch("capsule_key"), size: 32)
    assert(key.unpack1("H*") == vectors.fetch("capsule_key"), "hex")
    padded_hex = "00" + "5a" * 31
    assert(binary(padded_hex, size: 32).unpack1("H*") == padded_hex, "hex_com_zero")
    seen = [ project.fetch("nonce") ]
    vectors.fetch("objects").each do |vector|
      nonce = vector.fetch("nonce")
      assert(!seen.include?(nonce), "nonce_repetido")
      seen << nonce
      result = seal(key, vector)
      assert(result == vector.slice(*result.keys), "envelope_conhecido")
      plaintext = authenticate(
        key, binary(result.fetch("envelope")), vector.fetch("identity"),
        binary(vector.fetch("sha256"), size: 32)
      )
      assert(plaintext == binary(vector.fetch("plaintext")), "plaintext")
    end
    puts "RF010: HKDF, AAD, envelopes, AES-GCM, SHA-256 e parâmetros públicos conferidos"
  end

  def run(args)
    vectors = fixture("rf010-interop-v1.json")
    project = fixture("rf002-v1.json").fetch("project")
    parameters = fixture("rf008-parameters-v1.json")
    derivations = [ project.merge("id" => "rf002") ] + vectors.fetch("derivations")
    return verify_known(vectors, parameters, derivations, project) if args.empty?

    case args
    when [ "derive" ]
      puts JSON.generate(derivations.to_h { |v| [ v.fetch("id"), derive(v) ] })
    when [ "parameters" ]
      puts JSON.generate(parameters)
    when [ "parameters-utf8" ]
      puts JSON.generate(parameters.merge("master_id" => "geração-teste-α"))
    else
      exchange(args, vectors, parameters)
    end
  end

  def exchange(args, vectors, parameters)
    command, id = args
    vector = vectors.fetch("objects").find { |v| v.fetch("id") == id }
    raise Rejection, "request" unless args.size == 2 && vector &&
                                     %w[seal authenticate].include?(command)

    request = JSON.parse($stdin.read(32_768))
    if command == "seal"
      assert(request.is_a?(Hash) && request.keys.sort == %w[capsule_key parameters],
             "request")
      key = binary(request.fetch("capsule_key"), size: 32)
      assert(request.fetch("parameters").eql?(parameters) &&
             key.unpack1("H*") == vectors.fetch("capsule_key") &&
             vector.fetch("direction") == "ruby_para_python", "request")
      puts JSON.generate(seal(key, vector))
    else
      key = binary(request.fetch("capsule_key"), size: 32)
      envelope = binary(request.fetch("envelope"))
      digest = binary(request.fetch("sha256"), size: 32, error: "digest_format")
      plaintext = authenticate(key, envelope, request.fetch("identity"), digest)
      assert(plaintext == binary(vector.fetch("plaintext")), "plaintext")
      puts JSON.generate(status: "accepted")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    RF010.run(ARGV)
  rescue RF010::Rejection => e
    # Razões fixas, sem ecoar dados da solicitação ou resultados parciais.
    if ARGV.empty?
      warn "RF010: falha (#{e.message})"
    else
      puts JSON.generate(status: e.message)
    end
    exit 1
  rescue StandardError
    warn "RF010: entrada inválida ou falha interna de verificação"
    exit 2
  end
end
