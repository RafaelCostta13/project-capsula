require "rails_helper"

RSpec.describe AdminUser, type: :model do
  it "gera UUID e mantém identidade e unicidade em domínio independente" do
    user = User.create!(name: "Pessoa Sintética")
    user.user_emails.create!(email: "contato@example.invalid")
    admin = described_class.create!(name: "Admin Sintético", email: " CONTATO@Example.Invalid ")

    expect(admin.id).not_to eq(user.id)
    expect(admin.id).to match(/\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/)
    expect(admin.reload.email).to eq("contato@example.invalid")
    expect(described_class.find_by(email: " CONTATO@EXAMPLE.INVALID ")).to eq(admin)
    expect(described_class.new(name: "Outro Admin", email: "CONTATO@EXAMPLE.INVALID")).not_to be_valid
    expect(described_class.new(name: " \n", email: "outro@example.invalid")).not_to be_valid
  end

  it "preserva cápsulas ao recusar a remoção do responsável" do
    admin = described_class.create!(name: "Admin Sintético", email: "admin@example.invalid")
    capsule = admin.created_capsules.create!(name: "Cápsula Sintética")

    expect(admin.reload.created_capsules).to contain_exactly(capsule)
    expect(admin.destroy).to be false
    expect(capsule.reload.created_by_admin).to eq(admin)
  end
end
