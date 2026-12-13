require "rails_helper"

RSpec.describe UserEmail, type: :model do
  let(:user) { User.create!(name: "Pessoa Sintética") }

  it "normaliza persistência e consulta sem remover pontos ou sufixo" do
    contact = described_class.create!(user: user, email: "  Pessoa.Teste+Tag@Example.Invalid\t")

    expect(contact.reload.email).to eq("pessoa.teste+tag@example.invalid")
    expect(described_class.find_by(email: " PESSOA.TESTE+TAG@EXAMPLE.INVALID ")).to eq(contact)
    expect(contact.verified_at).to be_nil
  end

  it "rejeita duplicatas normalizadas entre usuários" do
    described_class.create!(user: user, email: "endereco@example.invalid")
    other = User.create!(name: "Outra Pessoa Sintética")
    duplicate = described_class.new(user: other, email: " ENDERECO@Example.Invalid ")

    expect(duplicate).not_to be_valid
    expect(duplicate.errors.of_kind?(:email, :taken)).to be true
  end

  it "exige usuário existente e forma inicial de e-mail válida" do
    [ nil, SecureRandom.uuid ].each do |id|
      expect(described_class.new(user_id: id, email: "valido@example.invalid")).not_to be_valid
    end
    [ "sem-dominio", "dois..pontos@example.invalid", "nome@example", "#{'a' * 65}@example.invalid" ].each do |email|
      expect(described_class.new(user: user, email: email)).not_to be_valid
    end
  end
end
