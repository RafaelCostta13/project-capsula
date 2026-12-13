# Verificador de laboratório. Lê somente a fixture pública distribuída com o RF002.
require "json"
require "openssl"

def bytes(hex)
  raise "Hexadecimal inválido" unless /\A(?:[0-9a-f]{2})*\z/.match?(hex)
  [ hex ].pack("H*")
end

def check(actual, expected_hex, field)
  raise "Divergência em #{field}" unless actual == bytes(expected_hex)
end

def derive(key, salt, info, length)
  OpenSSL::KDF.hkdf(key, salt: salt, info: info, length: length, hash: "SHA256")
end

def encrypt(key, nonce, aad, plaintext)
  cipher = OpenSSL::Cipher.new("aes-256-gcm")
  cipher.encrypt
  cipher.key = key
  cipher.iv = nonce
  cipher.auth_data = aad
  [ cipher.update(plaintext) + cipher.final, cipher.auth_tag(16) ]
end

vectors = JSON.parse(File.read(File.expand_path("../fixtures/rf002-v1.json", __dir__)))
h, g, s, p = vectors.values_at("rfc5869", "gcm", "sha256", "project")
check(derive(bytes(h.fetch("ikm")), bytes(h.fetch("salt")), bytes(h.fetch("info")), h.fetch("length")), h.fetch("okm"), h.fetch("id"))
ct, tag = encrypt(*g.values_at("key", "nonce", "aad", "plaintext").map { |hex| bytes(hex) })
check(ct, g.fetch("ciphertext"), "GCM público")
check(tag, g.fetch("tag"), "tag pública")
check(OpenSSL::Digest.digest("SHA256", bytes(s.fetch("input"))), s.fetch("digest"), s.fetch("id"))

capsule, deposit, object = p.values_at("capsule_uuid", "deposit_uuid", "object_uuid").map { |uuid| bytes(uuid.delete("-")) }
context = "capsule/key".encode("UTF-8").b
info = context + [ p.fetch("version") ].pack("C") + capsule
check(info, p.fetch("info"), "info")
key = derive(bytes(p.fetch("master")), bytes(p.fetch("salt")), info, 32)
check(key, p.fetch("okm"), "OKM")
aad = p.values_at("envelope_version", "version", "key_generation").pack("CCN") +
      capsule + deposit + object + [ p.fetch("type") ].pack("C")
check(aad, p.fetch("aad"), "AAD")
nonce = bytes(p.fetch("nonce"))
ct, tag = encrypt(key, nonce, aad, bytes(p.fetch("plaintext")))
check(ct, p.fetch("ciphertext"), "ciphertext")
check(tag, p.fetch("tag"), "tag")
envelope = aad + nonce + ct + tag
check(envelope, p.fetch("envelope"), "envelope")
check(OpenSSL::Digest.digest("SHA256", envelope), p.fetch("sha256"), "digest do envelope")
puts "RF002: quatro conjuntos de vetores conferidos em Ruby/OpenSSL"
