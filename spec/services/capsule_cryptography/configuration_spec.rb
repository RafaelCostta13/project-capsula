require "rails_helper"

RSpec.describe CapsuleCryptography::Configuration do
  let(:settings) { { "CAPSULE_CRYPTO_ENVIRONMENT" => "DEV", "CAPSULE_CRYPTO_MASTER_ID" => " Mãe e\u0301 🧪 " } }

  it "preserva espaços, Unicode e capitalização, com limite de 256 bytes" do
    label = settings.fetch("CAPSULE_CRYPTO_MASTER_ID")
    expect(described_class.new(env: settings)).to have_attributes(environment: "DEV", master_id: label)
    expect(described_class.valid_master_id?("🧪" * 64)).to be true
  end

  it "rejeita dados ausentes, UTF-8 inválido, controles, branco Unicode e excesso de bytes" do
    invalid_labels = [ nil, "", " \u00a0\u2003", "x\0", "x\u0085", "x\t", "🧪" * 64 + "x", "\xed\xa0\x80", "\xff" ]
    invalid_labels.each do |master_id|
      expect { described_class.new(env: settings.merge("CAPSULE_CRYPTO_MASTER_ID" => master_id)) }
        .to raise_error(described_class::Unavailable)
    end
  end

  it "exige DEV explicitamente e restringe a criação aos ambientes Rails locais" do
    [ nil, "", "dev", "STAGING", "PROD", "TEST" ].each do |environment|
      expect { described_class.new(env: settings.merge("CAPSULE_CRYPTO_ENVIRONMENT" => environment)) }
        .to raise_error(described_class::Unavailable)
    end
    %w[staging production].each do |environment|
      allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new(environment))
      expect { described_class.new(env: settings) }.to raise_error(described_class::Unavailable)
    end
  end
end
