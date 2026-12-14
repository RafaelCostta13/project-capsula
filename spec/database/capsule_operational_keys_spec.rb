require "rails_helper"

RSpec.describe CapsuleOperationalKey, type: :model do
  let(:owner) { AdminUser.create!(name: "Proprietário sintético", email: "custody-db@example.invalid") }
  let(:parameters) do
    2.times.map do
      capsule = Capsule.create!(name: "Cápsula sintética", created_by_admin: owner)
      CapsuleKeyParameter.create!(capsule:, environment: "DEV", master_id: "sintético", salt: SecureRandom.random_bytes(32),
        crypto_version: 1, key_generation: 1, created_at: Time.current)
    end
  end
  let(:fields) do
    { capsule_key_parameter_id: parameters.first.id, wrapped_key: "w" * 112, key_identity: "i" * 32,
      kek_id: "dev-test", wrap_algorithm: "AES-256-KWP", wrap_format_version: 1, created_at: Time.current }
  end

  def database_rejects(error, &operation)
    expect { ApplicationRecord.transaction(requires_new: true, &operation) }.to raise_error(error)
  end

  it "impõe faixa KWP, identidade, vínculo e unicidade no PostgreSQL" do
    described_class.create!(fields)
    second = fields.merge(capsule_key_parameter_id: parameters.last.id)
    database_rejects(ActiveRecord::RecordNotUnique) { described_class.insert_all!([ second ]) }
    database_rejects(ActiveRecord::RecordNotUnique) { described_class.insert_all!([ fields.merge(key_identity: "j" * 32) ]) }
    second[:key_identity] = "j" * 32
    second.each_key do |name|
      database_rejects(ActiveRecord::NotNullViolation) { described_class.insert_all!([ second.merge(name => nil) ]) }
    end
    [ { wrapped_key: "" }, { wrapped_key: "w" * 111 }, { wrapped_key: "w" * 113 }, { wrapped_key: "w" * 368 },
      { key_identity: "i" * 31 }, { kek_id: "bad/id" }, { kek_id: "a\n" },
      { wrap_algorithm: "AES-256-GCM" }, { wrap_format_version: 2 } ].each do |invalid|
      database_rejects(ActiveRecord::StatementInvalid) { described_class.insert_all!([ second.merge(invalid) ]) }
    end
    database_rejects(ActiveRecord::InvalidForeignKey) do
      described_class.insert_all!([ second.merge(capsule_key_parameter_id: SecureRandom.uuid) ])
    end
    expect(described_class.create!(second.merge(wrapped_key: "w" * 360))).to be_persisted
  end

  it "mantém os registros imutáveis mesmo como proprietário da tabela" do
    record = described_class.create!(fields)
    expect { record.update!(kek_id: "outra") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { record.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect(record.as_json.keys).to eq([ "created_at" ])
    expect(record.inspect).to include("wrapped_key: [FILTERED]", "key_identity: [FILTERED]")

    database_rejects(ActiveRecord::StatementInvalid) { described_class.update_all(kek_id: "outra") }
    database_rejects(ActiveRecord::StatementInvalid) { described_class.delete_all }
    database_rejects(ActiveRecord::StatementInvalid) do
      ApplicationRecord.connection.execute("TRUNCATE capsule_operational_keys")
    end
    expect(described_class.sole.kek_id).to eq("dev-test")
  end
end
