require "rails_helper"

RSpec.describe User, type: :model do
  it "persiste uma identidade v4 mesmo antes de haver declaração ou contatos" do
    user = described_class.create!(name: "Pessoa Sintética")

    expect(user.id).to match(/\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/)
    expect(user.adult_declared_at).to be_nil
    expect(user.user_emails).to be_empty
    expect(user.user_phone).to be_nil

    id = user.id
    user.update!(name: "Nome Atualizado", adult_declared_at: Time.current)
    expect(user.reload.id).to eq(id)
    expect(user.adult_declared_at).to be_present
    expect { user.update!(id: SecureRandom.uuid) }.to raise_error(ActiveRecord::ReadonlyAttributeError)
  end

  it "rejeita nomes nulos, vazios, brancos ou acima do limite" do
    [ nil, "", " \t\n", "x" * 151 ].each do |name|
      expect(described_class.new(name: name)).not_to be_valid
    end
  end

  it "mantém dois e-mails e um telefone associados sem exclusão dependente" do
    user = described_class.create!(name: "Pessoa Sintética")
    first = user.user_emails.create!(email: "primeiro@example.invalid")
    second = user.user_emails.create!(email: "segundo@example.invalid")
    phone = user.create_user_phone!(phone_number: "+5511000000000")

    expect(user.reload.user_emails).to contain_exactly(first, second)
    expect(user.user_phone).to eq(phone)
    expect(user.destroy).to be false
    expect(first.reload.user).to eq(user)
    expect(phone.reload.user).to eq(user)
  end
end
