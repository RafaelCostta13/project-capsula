require "rails_helper"

RSpec.describe Storage::Configuration do
  let(:environment) { "development" }
  let(:env) do
    %i[primary secondary].each_with_object({}) do |id, settings|
      prefix = "STORAGE_#{id.to_s.upcase}_"
      settings.merge!(
        prefix + "ENDPOINT" => "http://storage-#{id}:8333",
        prefix + "REGION" => "us-east-1",
        prefix + "BUCKET" => "capsule-dev-objects",
        prefix + "ACCESS_KEY_ID" => "#{id}-id-synthetic",
        prefix + "SECRET_ACCESS_KEY" => "#{id}-secret-synthetic"
      )
    end
  end

  def build(id = :primary)
    described_class.new(id, env: env, environment: environment)
  end

  it "valida configurações independentes e não exibe segredos em inspect" do
    primary, secondary = %i[primary secondary].map { |id| build(id) }
    expect(primary.id).to eq(:primary)
    expect(secondary.id).to eq(:secondary)
    expect(primary.endpoint).not_to eq(secondary.endpoint)
    expect(primary.secret_access_key).not_to eq(secondary.secret_access_key)
    expect(primary.inspect).not_to include(primary.secret_access_key, primary.access_key_id)
  end

  it "rejeita identidade desconhecida e credencial ausente sem fallback" do
    expect { build(:unknown) }.to raise_error(Storage::Errors::ConfigurationError)
    env.delete("STORAGE_SECONDARY_SECRET_ACCESS_KEY")
    expect { build(:secondary) }.to raise_error(Storage::Errors::ConfigurationError, /SECRET_ACCESS_KEY/)
    expect(build(:primary).id).to eq(:primary)
  end

  {
    "STORAGE_PRIMARY_ENDPOINT" => "https://user:secret@host.example/?token=123",
    "STORAGE_PRIMARY_REGION" => "RX_1",
    "STORAGE_PRIMARY_BUCKET" => "../private",
    "STORAGE_PRIMARY_FORCE_PATH_STYLE" => "false",
    "STORAGE_CONNECT_TIMEOUT" => "-1",
    "STORAGE_READ_TIMEOUT" => "NaN",
    "STORAGE_MAX_ATTEMPTS" => "100"
  }.each do |name, invalid_value|
    it "rejeita #{name} inválido sem revelar o valor" do
      env[name] = invalid_value

      expect { build }.to raise_error(Storage::Errors::ConfigurationError) { |error|
        expect(error.message).not_to include(invalid_value)
        expect(error.cause).to be_nil
      }
    end
  end

  context "em produção" do
    let(:environment) { "production" }

    it "rejeita HTTP mesmo para endereço DEV" do
      expect { build }.to raise_error(Storage::Errors::ConfigurationError)
    end

    it "aceita HTTPS com path-style configurável e bloqueia criação DEV" do
      env["STORAGE_PRIMARY_ENDPOINT"] = "https://private.example"

      expect(build.force_path_style).to be false
      expect(build).not_to be_authorized_dev_bucket
    end
  end

  it "reserva o registro de storage aos objetos primários e secundários" do
    expect { build(:cover) }.to raise_error(Storage::Errors::ConfigurationError, /desconhecido/)
    expect { build(:cover_read) }.to raise_error(Storage::Errors::ConfigurationError, /desconhecido/)
  end

  it "constrói clientes separados com credenciais, opções e limites explícitos" do
    env.merge!("STORAGE_CONNECT_TIMEOUT" => "2", "STORAGE_READ_TIMEOUT" => "9", "STORAGE_MAX_ATTEMPTS" => "2")
    primary, secondary = %i[primary secondary].map { |id| Storage::ClientFactory.build(build(id)) }

    expect(primary).not_to equal(secondary)
    expect(primary.config.credentials).to be_an(Aws::Credentials)
    expect(primary.config.credentials.access_key_id).to eq("primary-id-synthetic")
    expect(secondary.config.credentials.access_key_id).to eq("secondary-id-synthetic")
    expect(primary.config.endpoint.to_s).to eq("http://storage-primary:8333")
    expect(primary.config.region).to eq("us-east-1")
    expect(primary.config.force_path_style).to be true
    expect(primary.config.http_open_timeout).to eq(2)
    expect(primary.config.http_read_timeout).to eq(9)
    expect(primary.config.max_attempts).to eq(1)
    expect(build.max_attempts).to eq(2)
    expect(primary.config.ssl_verify_peer).to be true
  end

  it "seleciona primary e secondary pelo registro explícito" do
    configurations = %i[primary secondary].to_h { |id| [ id, build(id) ] }
    configurations.each do |id, configuration|
      expect(described_class).to receive(:new).with(id).and_return(configuration)
      expect(Storage::Registry.fetch(id)).to be_a(Storage::Service)
    end
  end
end
