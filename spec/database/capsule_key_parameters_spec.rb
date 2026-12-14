require "rails_helper"

RSpec.describe CapsuleKeyParameter, type: :model do
  let(:author) { AdminUser.create!(name: "Admin sintético", email: "rf019@example.invalid") }
  let(:capsule) { Capsule.create!(name: "RF019 sintética", created_by_admin: author) }
  let(:other) { Capsule.create!(name: "Outra cápsula", created_by_admin: author) }
  let(:fields) do
    { capsule_id: capsule.id, environment: "DEV", master_id: "rótulo-teste", salt: "\0".b * 32,
      crypto_version: 1, key_generation: 1, created_at: Time.current }
  end

  def database_rejects(error, &operation)
    expect { ApplicationRecord.transaction(requires_new: true, &operation) }.to raise_error(error)
  end

  it "impõe associação, nulabilidade, unicidade e limites v1 ao inserir diretamente no banco" do
    second_id = other.id
    described_class.insert_all!([ fields ])
    database_rejects(ActiveRecord::RecordNotUnique) { described_class.insert_all!([ fields.merge(salt: "a" * 32) ]) }
    database_rejects(ActiveRecord::RecordNotUnique) { described_class.insert_all!([ fields.merge(capsule_id: second_id) ]) }
    valid = fields.merge(capsule_id: second_id, salt: "b" * 32)
    valid.each_key do |name|
      database_rejects(ActiveRecord::NotNullViolation) { described_class.insert_all!([ valid.merge(name => nil) ]) }
    end
    invalid = [ { salt: "x" * 31 }, { salt: "x" * 33 }, { environment: "TEST" }, { master_id: "" },
      { master_id: "🧪" * 65 }, { crypto_version: 2 }, { key_generation: 2 } ]
    invalid.each do |change|
      expect do
        ApplicationRecord.transaction(requires_new: true) { described_class.insert_all!([ valid.merge(change) ]) }
      end.to raise_error(ActiveRecord::StatementInvalid) { |error| expect(error.cause).to be_a(PG::CheckViolation) }
    end
    database_rejects(ActiveRecord::InvalidForeignKey) do
      described_class.insert_all!([ valid.merge(capsule_id: SecureRandom.uuid) ])
    end
    database_rejects(ActiveRecord::InvalidForeignKey) { Capsule.where(id: capsule.id).delete_all }
    expect(described_class.sole.salt).to eq(fields.fetch(:salt))
  end

  it "impede alterações, exclusão e truncamento por SQL mesmo com o proprietário da tabela" do
    described_class.insert_all!([ fields ])
    record = described_class.sole
    original = record.attributes
    expect { record.update!(master_id: "alterado") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { record.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)

    changes = { capsule_id: other.id, environment: "STAGING", master_id: "outro", salt: "c" * 32, crypto_version: 2,
      key_generation: 2, created_at: 1.day.ago, id: SecureRandom.uuid }
    changes.each do |name, value|
      database_rejects(ActiveRecord::StatementInvalid) { described_class.where(id: record.id).update_all(name => value) }
    end
    database_rejects(ActiveRecord::StatementInvalid) { described_class.where(id: record.id).delete_all }
    database_rejects(ActiveRecord::StatementInvalid) do
      described_class.with_connection { |connection| connection.execute("TRUNCATE public.capsule_key_parameters") }
    end
    database_rejects(ActiveRecord::StatementInvalid) { Capsule.where(id: other.id).update_all(id: SecureRandom.uuid) }
    database_rejects(ActiveRecord::StatementInvalid) { Capsule.where(id: capsule.id).update_all(id: SecureRandom.uuid) }
    expect(described_class.sole.attributes).to eq(original)
    expect(Capsule.find(other.id)).to eq(other)
  end
end
