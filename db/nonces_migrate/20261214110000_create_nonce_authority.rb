class CreateNonceAuthority < ActiveRecord::Migration[8.1]
  def up
    execute Rails.root.join("db/nonce-authority-v1.sql").read
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Preserve a continuidade da autoridade de nonces"
  end
end
