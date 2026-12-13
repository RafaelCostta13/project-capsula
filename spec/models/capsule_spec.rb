require "rails_helper"

RSpec.describe Capsule, type: :model do
  let(:admin) { AdminUser.create!(name: "Admin Sintético", email: "admin@example.invalid") }

  it "gera UUID v4 com descrição e data opcionais mesmo com nome igual" do
    capsule = described_class.create!(name: "Cápsula Sintética", created_by_admin: admin)
    other = described_class.create!(name: capsule.name, created_by_admin: admin)

    expect(capsule.id).to match(/\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/)
    expect(other.id).not_to eq(capsule.id)
    expect(capsule.opening_date).to be_nil
    expect(capsule.description).to be_nil

    id = capsule.id
    date = Date.new(2040, 1, 1)
    capsule.update!(name: "Novo Nome Sintético", opening_date: date, description: "Texto sem marcação")
    expect(capsule.reload).to have_attributes(id: id, opening_date: date)
    expect(capsule.opening_date).to be_a(Date)
    expect { capsule.update!(id: SecureRandom.uuid) }.to raise_error(ActiveRecord::ReadonlyAttributeError)
  end

  it "exige administrador real, nome válido e descrição sem marcação" do
    [ nil, SecureRandom.uuid ].each do |id|
      expect(described_class.new(name: "Cápsula", created_by_admin_id: id)).not_to be_valid
    end
    expect(described_class.new(name: " \t", created_by_admin: admin)).not_to be_valid
    expect(described_class.new(name: "Cápsula", created_by_admin: admin, description: "<script>texto</script>")).not_to be_valid
  end

  it "protege a autoria e a data original persistidas" do
    capsule = described_class.create!(name: "Rascunho", created_by_admin: admin)
    { created_by_admin_id: SecureRandom.uuid, created_at: 1.day.ago }.each do |column, value|
      expect { capsule.public_send("#{column}=", value) }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    end
  end
end
