require "rails_helper"

RSpec.describe UserPhone, type: :model do
  let(:user) { User.create!(name: "Pessoa Sintética") }

  it "preserva prefixo internacional e verificação opcional" do
    phone = described_class.create!(user: user, phone_number: "+12025550101")

    expect(phone.reload.phone_number).to eq("+12025550101")
    expect(phone.verified_at).to be_nil
  end

  it "rejeita segundo registro na conta e aceita o mesmo número em contas distintas" do
    described_class.create!(user: user, phone_number: "+12025550101")
    expect(described_class.new(user: user, phone_number: "+5511000000000")).not_to be_valid

    other = User.create!(name: "Outra Pessoa Sintética")
    expect(described_class.create!(user: other, phone_number: "+12025550101")).to be_persisted
  end

  it "rejeita telefone inválido e usuário ausente ou inexistente" do
    [ "12025550101", "+012", "+1 2025550101", "+#{'9' * 16}" ].each do |number|
      expect(described_class.new(user: user, phone_number: number)).not_to be_valid
    end
    [ nil, SecureRandom.uuid ].each do |id|
      expect(described_class.new(user_id: id, phone_number: "+12025550101")).not_to be_valid
    end
  end
end
