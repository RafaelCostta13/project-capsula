require "rails_helper"
require_relative "../../db/migrate/20261212080000_create_deposits"

RSpec.describe Deposit do
  let(:user) { User.create!(name: "Titular sintético") }
  let(:author) { AdminUser.create!(name: "Autor sintético", email: "deposit-constraints@example.invalid") }
  let(:capsule) { Capsule.create!(name: "Cápsula sintética", created_by_admin: author) }

  it "restringe associações e exclui cascata, com UUID gerado e status draft" do
    deposit = user.deposits.create!(capsule:)
    expect(deposit.id).to match(Capsule::UUID_FORMAT)
    expect(deposit.status).to eq("draft")
    expect { deposit.capsule_id = SecureRandom.uuid }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    expect { deposit.user_id = SecureRandom.uuid }.to raise_error(ActiveRecord::ReadonlyAttributeError)

    expect do
      Deposit.transaction(requires_new: true) { Capsule.where(id: capsule.id).delete_all }
    end.to raise_error(ActiveRecord::InvalidForeignKey)
    expect do
      Deposit.transaction(requires_new: true) { User.where(id: user.id).delete_all }
    end.to raise_error(ActiveRecord::InvalidForeignKey)
    expect(deposit.reload).to have_attributes(capsule_id: capsule.id, user_id: user.id)
  end

  it "rejeita FKs inválidas, título excessivo e estados futuros mesmo sem validações Rails" do
    attributes = { user_id: user.id, capsule_id: capsule.id }
    { user_id: SecureRandom.uuid, capsule_id: SecureRandom.uuid }.each do |key, value|
      expect do
        Deposit.transaction(requires_new: true) { Deposit.insert_all!([ attributes.merge(key => value) ]) }
      end.to raise_error(ActiveRecord::InvalidForeignKey)
    end
    expect do
      Deposit.transaction(requires_new: true) { Deposit.insert_all!([ attributes.merge(status: "sealed") ]) }
    end.to raise_error(ActiveRecord::StatementInvalid, /deposit_draft_status/)
    expect do
      Deposit.transaction(requires_new: true) { Deposit.insert_all!([ attributes.merge(title: "é" * 151) ]) }
    end.to raise_error(ActiveRecord::ValueTooLong)
  end

  it "protege dados na tentativa de rollback com depósitos existentes" do
    deposit = user.deposits.create!(capsule:)
    expect { CreateDeposits.new.down }.to raise_error(ActiveRecord::IrreversibleMigration)
    expect(deposit.reload).to be_persisted
  end
end
