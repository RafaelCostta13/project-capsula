abort "Use somente a custódia DEV descartável" unless Rails.env.development? && ApiProfile.custody?

ApiProfile.database_role!("capsule_custody")
fixture = JSON.parse($stdin.read)
uuid = fixture.fetch("uuid")
parameters = CapsuleKeyParameter.find_by!(capsule_id: uuid)
abort "Associação divergente" unless JSON.parse(parameters.export_json) == fixture.fetch("parameters")

row = CapsuleOperationalKey.find_by!(capsule_key_parameter: parameters)
abort "Registro incompatível" unless row.wrap_algorithm == "AES-256-KWP" &&
  row.wrapped_key.bytesize.between?(112, 360) && row.key_identity.bytesize == 32

expect_failure = ARGV.include?("--wrong-kek")
begin
  result = CapsuleCryptography::KeyCustody.recover(uuid) do |material|
    abort "Chave indevidamente liberada" if expect_failure

    material.with_bytes { |bytes| bytes.bytesize == 32 && Digest::SHA256.hexdigest(bytes) == fixture.fetch("sha256") }
  end
  abort "Chave incorreta" unless result
rescue CapsuleCryptography::KeyCustody::Unavailable
  raise unless expect_failure

  puts "RF020: KEK divergente rejeitada antes de liberar bytes"
else
  puts "RF020: associação histórica e 32 bytes recuperados"
end
