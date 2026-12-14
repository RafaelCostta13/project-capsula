maintenance = CapsuleCryptography::NonceMaintenance
case ARGV
in [ "bootstrap", "--new-synthetic-authority" ]
  maintenance.bootstrap
  puts "Autoridade criada em estado suspenso"
in [ "initialize-key", String => uuid, "--new-synthetic-key" ]
  puts maintenance.initialize_key(uuid)
in [ "suspend" ]
  puts maintenance.transition("suspended")
in [ "read-only" ]
  puts maintenance.transition("read_only")
in [ "resume", String => epoch, String => checkpoint, "--continuity-verified" ]
  puts maintenance.transition("active", next_epoch: epoch, checkpoint:)
else
  abort "Operação de manutenção inválida"
end
