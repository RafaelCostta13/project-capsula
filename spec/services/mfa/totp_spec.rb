require "rails_helper"
require_relative "../../support/customer_mfa_data"

RSpec.describe Mfa::Totp, type: :model do
  include CustomerMfaData
  include ActiveSupport::Testing::TimeHelpers

  before { stub_mfa_environment }

  it "aceita os vetores SHA1 do RFC 6238 truncados a seis dígitos, inclusive zero inicial" do
    shared_key = ROTP::Base32.encode("12345678901234567890")
    {
      59 => "287082", 1_111_111_109 => "081804", 1_111_111_111 => "050471",
      1_234_567_890 => "005924", 2_000_000_000 => "279037", 20_000_000_000 => "353130"
    }.each do |time, code|
      expect(described_class.verify(shared_key, code, now: Time.at(time))).to eq(time / 30 * 30)
    end
  end

  it "tolera um intervalo de cada lado e rejeita intervalos já usados" do
    secret = described_class.generate
    now = Time.utc(2026, 12, 11, 8, 0, 0)
    prior = totp_at(secret, now - 30)
    future = totp_at(secret, now + 30)
    expect(described_class.verify(secret, prior, now:)).to eq(now.to_i - 30)
    expect(described_class.verify(secret, future, now:)).to eq(now.to_i + 30)
    expect(described_class.verify(secret, prior, now:, after: now.to_i + 30)).to be_nil
    expect(described_class.verify(secret, future, now: now - 30)).to be_nil
    expect(described_class.verify(secret, prior, now: now + 30)).to be_nil
  end

  it "vincula carga cifrada à identidade, ao registro e à finalidade" do
    credential, secret = active_credential(eligible_user)
    expect(described_class.decrypt(credential, purpose: "active")).to eq(secret)
    expect { described_class.decrypt(credential, purpose: "setup") }.to raise_error(Authentication::Configuration::Invalid)
    other = CustomerMfaCredential.new(id: SecureRandom.uuid, user_id: credential.user_id, secret_ciphertext: credential.secret_ciphertext)
    expect { described_class.decrypt(other, purpose: "active") }.to raise_error(Authentication::Configuration::Invalid)
    other.id = credential.id
    other.user_id = SecureRandom.uuid
    expect { described_class.decrypt(other, purpose: "active") }.to raise_error(Authentication::Configuration::Invalid)
  end

  it "retém credenciais ativas e códigos vigentes na limpeza de contextos" do
    user = eligible_user
    credential, = active_credential(user)
    codes = Mfa::Factors.new_codes(credential, now: Time.current)
    user.with_lock { Mfa::SignIn.begin_if_required(user, purpose: "login") }
    travel 8.days
    AuthenticationCleanupJob.perform_now
    expect(CustomerMfaContext.count).to eq(0)
    expect(CustomerMfaCredential.active.sole).to eq(credential)
    expect(CustomerMfaRecoveryCode.current.count).to eq(codes.size)
  end
end
