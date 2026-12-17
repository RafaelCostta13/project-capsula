namespace :encrypted_storage do
  desc "Reconcilia uma tentativa sintética de preservação pelo UUID do envelope"
  task :recover, [ :id ] => :environment do |_, args|
    abort "Informe o UUID do envelope" unless CapsuleCryptography::KeyCustody::UUID.match?(args[:id].to_s)

    EncryptedStorage::Preservation.recover(args[:id])
  end
end

namespace :encrypted_storage do
  desc "Prepara os buckets privados de preservação sintética"
  task prepare: :environment do
    EncryptedStorage::BucketSetup.new.call
  end
end
