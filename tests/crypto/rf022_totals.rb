abort "Use uma autoridade descartável RF022" unless Rails.env.local?
data = JSON.parse($stdin.read)
configuration = CapsuleCryptography::NonceConnection.new("read")
row = configuration.open do |database|
  database.exec_params("SELECT * FROM nonce_authority.status($1, $2, $3)",
    [ configuration.authority_id, configuration.environment, data.fetch("capsule_id") ]).first
end
message_size = "  e\u0301 e é\r\nMensagem sintética.\n".bytesize
expected = CapsuleCryptography::NoncePolicy.blocks(data.fetch("source_size")) + 2 * CapsuleCryptography::NoncePolicy.blocks(message_size)
runs = Integer(ARGV.fetch(0, "1"))
abort "Débito RF022 divergente" unless row.values_at("reserved_operations", "consumed_blocks") == [ (3 * runs).to_s, (expected * runs).to_s ]
puts "RF022: #{3 * runs} reservas duráveis, #{expected * runs} blocos debitados"
