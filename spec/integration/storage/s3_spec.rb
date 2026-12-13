require "rails_helper"
require "tempfile"

RSpec.describe "Storage S3 em SeaweedFS DEV", storage_s3: true do
  let(:run_id) { ENV.fetch("STORAGE_RUN_ID") }
  let(:writer) { ENV.fetch("STORAGE_WRITER") }
  let(:ids) { %i[primary secondary] }
  let(:services) { ids.to_h { |id| [ id, Storage::Registry.fetch(id) ] } }
  let(:payloads) do
    {
      "small" => [ "objeto sintético do RF003".b, 1 ],
      "binary" => [ (0..255).to_a.pack("C*"), 1 ],
      "large" => [ Random.new(3175).bytes(64 * 1024), 640 ]
    }
  end

  before do
    expect(run_id).to match(/\Arf003-[a-f0-9]{32}\z|\Arf002-[a-f0-9]{32}\z/)
    expect(writer).to be_in(%w[api worker])
    ids.each do |id|
      config = Storage::Configuration.new(id)
      expect(config).to be_dev_endpoint
      expect(config.bucket).to eq("capsule-#{run_id}".sub("capsule-rf002-", "capsule-rf003-"))
      expect(config.access_key_id).to eq("#{id}-#{run_id}")
    end
  end

  def key(name)
    "#{run_id}/#{writer}/#{name}.bin"
  end

  def expected_digest(chunk, repetitions)
    digest = Digest::SHA256.new
    repetitions.times { digest.update(chunk) }
    digest.hexdigest
  end

  def write_objects
    services.each_value { |service| expect(service.check_connection).to be true }
    missing = "#{run_id}/#{writer}/missing"
    expect(services.fetch(:primary).object_exists?(key: missing)).to be false

    payloads.each do |name, (chunk, repetitions)|
      size = chunk.bytesize * repetitions
      Tempfile.create("rf003-fixture-", binmode: true) do |source|
        repetitions.times { source.write(chunk) }
        services.each do |id, service|
          source.rewind
          result = service.put_object(key: key(name), body: source, expected_size: size)
          expect(result).to have_attributes(size: size, key: key(name))
          next unless id == :primary

          expect(services.fetch(:secondary).object_exists?(key: key(name))).to be false
        end
      end
    end

    ids.each do |id|
      other = id == :primary ? :secondary : :primary
      env = ENV.to_h
      prefix = "STORAGE_#{id.to_s.upcase}_"
      other_prefix = "STORAGE_#{other.to_s.upcase}_"
      %w[ACCESS_KEY_ID SECRET_ACCESS_KEY].each { |field| env[prefix + field] = env.fetch(other_prefix + field) }
      invalid = Storage::Configuration.new(id, env: env)
      service = Storage::Service.new(Storage::S3Adapter.new(invalid))
      expect { service.check_connection }.to raise_error(Storage::Errors::Error) { |error|
        expect(error).to be_a(Storage::Errors::AccessDeniedError).or be_a(Storage::Errors::AuthenticationError)
      }
    end
  end

  def read_objects
    services.each_value do |service|
      payloads.each do |name, (chunk, repetitions)|
        size = chunk.bytesize * repetitions
        sha = expected_digest(chunk, repetitions)
        expect(service.object_exists?(key: key(name))).to be true
        expect(service.head_object(key: key(name))).to have_attributes(size: size, content_type: "application/octet-stream")
        service.get_object(key: key(name)) do |file, info|
          expect(info.size).to eq(size)
          expect(Digest::SHA256.file(file.path).hexdigest).to eq(sha)
        end
        expect(service.verify_integrity(key: key(name), expected_sha256: sha, expected_size: size))
          .to have_attributes(status: :ok, sha256: sha)
      end
    end
  end

  def check_outage
    unavailable = ENV.fetch("STORAGE_UNAVAILABLE").split.map(&:to_sym)
    expect(unavailable).not_to be_empty
    unavailable.each do |id|
      logs = StringIO.new
      allow(Rails).to receive(:logger).and_return(Logger.new(logs))
      Timeout.timeout(22) do
        expect { services.fetch(id).object_exists?(key: key("small")) }
          .to raise_error(Storage::Errors::Error) { |error|
            expect(error).to be_a(Storage::Errors::ConnectionError).or be_a(Storage::Errors::TimeoutError)
          }
      end
      expect(logs.string).to include("target=#{id} attempts=2")
    end
    (ids - unavailable).each do |id|
      expect(services.fetch(id).check_connection).to be true
      sha = expected_digest(*payloads.fetch("small"))
      expect(services.fetch(id).verify_integrity(key: key("small"), expected_sha256: sha).status).to eq(:ok)
    end
  end

  def check_divergence
    primary, secondary = services.values_at(:primary, :secondary)
    original, repetitions = payloads.fetch("binary")
    sha = expected_digest(original, repetitions)
    primary.put_object(key: key("binary"), body: "X".b * original.bytesize)
    expect(secondary.verify_integrity(key: key("binary"), expected_sha256: sha).status).to eq(:ok)
    2.times do
      expect(primary.verify_integrity(key: key("binary"), expected_sha256: sha).status).to eq(:digest_mismatch)
    end
  end

  it "valida a fase solicitada da integração Ruby" do
    case ENV.fetch("STORAGE_PHASE")
    when "write" then write_objects
    when "read" then read_objects
    when "outage" then check_outage
    when "connectivity" then services.each_value { |service| expect(service.check_connection).to be true }
    when "divergence" then check_divergence
    else raise "Fase de integração Storage desconhecida"
    end
  end
end
