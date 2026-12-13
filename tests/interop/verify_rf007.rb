# Verificação independente do vetor público do backup físico RF007.
require "json"
require "openssl"

v = JSON.parse(File.read(File.expand_path("../fixtures/rf007-backup-v1.json", __dir__)))
env_code = { "DEV" => 1, "STAGING" => 2, "PROD" => 3 }.fetch(v.fetch("environment"))
id = v.fetch("master_id").delete("-")
master = v.fetch("master_hex")
payload = [ "capsule/master-backup", v.fetch("backup_version"), id, env_code,
           v.fetch("generated_at"), master ].pack("a21CH32Ca10H64")
digest = OpenSSL::Digest::SHA256.hexdigest(payload)
raise "Entrada binária divergente" unless payload.bytesize == 81 &&
                                       payload.unpack1("H*") == v.fetch("canonical_hex")
raise "Digest divergente" unless digest == v.fetch("sha256_hex")
raise "Checksum divergente" unless digest[0, 16] == v.fetch("checksum_hex")
puts "RF007: entrada canônica, SHA-256 e checksum conferidos em Ruby/OpenSSL"
