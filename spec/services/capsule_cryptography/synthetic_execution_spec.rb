require "rails_helper"

RSpec.describe CapsuleCryptography::SyntheticExecution do
  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("RF022_SYNTHETIC_EXECUTION").and_return("true")
  end

  it "rejects HTTP, nonce validation and generic worker processes before any database access" do
    expect(ApiProfile).not_to receive(:database_role!)
    %w[public admin custody worker nonce_validation].each do |profile|
      allow(ApiProfile).to receive(:current).and_return(profile)
      expect { described_class.validate! }.to raise_error(described_class::Unauthorized)
    end
  end

  it "requires the worker profile, explicit enablement and its own PostgreSQL login" do
    allow(ApiProfile).to receive(:current).and_return("worker-crypto")
    expect(ApiProfile).to receive(:database_role!).with("capsule_crypto").once
    described_class.validate!
    allow(ENV).to receive(:[]).with("RF022_SYNTHETIC_EXECUTION").and_return(nil)
    expect { described_class.validate! }.to raise_error(described_class::Unauthorized)
  end

  it "rejects production independently of the profile and flag" do
    allow(ApiProfile).to receive(:current).and_return("worker-crypto")
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))
    expect(ApiProfile).not_to receive(:database_role!)
    expect { described_class.validate! }.to raise_error(described_class::Unauthorized)
  end
end
