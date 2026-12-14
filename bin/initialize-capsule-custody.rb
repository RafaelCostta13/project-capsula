# Execute explicitamente com rails runner e a credencial estrutural de DEV/TEST.
ApiProfile.database_role!("capsule_migrate")
secrets = CapsuleCryptography::CustodySecrets.new
begin
  CapsuleKeyCustodyState.transaction do
    if CapsuleKeyCustodyState.exists? || CapsuleOperationalKey.exists?
      abort "A custódia já foi inicializada ou possui registros históricos"
    end

    CapsuleKeyCustodyState.create!(id: 1, kek_id: secrets.kek_id, kek_check: secrets.kek_check,
      identity_check: secrets.identity_check)
  end
rescue ActiveRecord::ActiveRecordError, CapsuleCryptography::KeyCustody::Unavailable
  abort "Não foi possível inicializar a custódia"
ensure
  secrets.clear
end
