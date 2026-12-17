require "rails_helper"
require "tempfile"

RSpec.describe Storage::S3Adapter do
  let(:configuration) do
    Storage::Configuration.new(:encrypted_ingest, env: {
      "STORAGE_ENCRYPTED_INGEST_ENDPOINT" => "http://storage-primary:8333",
      "STORAGE_ENCRYPTED_INGEST_REGION" => "us-east-1",
      "STORAGE_ENCRYPTED_INGEST_ACCESS_KEY_ID" => "test-ingest",
      "STORAGE_ENCRYPTED_INGEST_SECRET_ACCESS_KEY" => "test-only"
    })
  end
  let(:client) { Storage::ClientFactory.build(configuration, stub_responses: true) }
  let(:adapter) { described_class.new(configuration, client:) }
  let(:key) { "encrypted/v1/test.bin" }

  it "passes an anonymous file by descriptor and requests conditional creation" do
    Tempfile.create("rf023", anonymous: true) do |source|
      source.binmode
      source.write("test")
      source.rewind
      adapter.put(key, source, 4, "application/octet-stream", create_only: true)
      request = client.api_requests.last.fetch(:params)
      expect(request).to include(if_none_match: "*", content_length: 4)
      expect(request.fetch(:body)).to be_an_instance_of(IO)
      expect(request.fetch(:body).fileno).to eq(source.fileno)
      expect(source).not_to be_closed
    end
  end

  it "keeps anonymous read snapshots binary and incremental" do
    bytes = "\xff\x00\x81".b
    client.stub_responses(:get_object, body: bytes, content_length: bytes.bytesize)
    Storage::Service.new(adapter).get_object(key:, anonymous: true) do |snapshot, _|
      expect(snapshot.binmode?).to be(true)
      expect(snapshot.read).to eq(bytes)
    end
  end

  it "distinguishes a missing object from a missing bucket without reading the bucket root" do
    client.stub_responses(:get_object, %w[NoSuchKey NoSuchBucket].map do |code|
      { status_code: 404, headers: { "content-type" => "application/xml" }, body: "<Error><Code>#{code}</Code></Error>" }
    end)
    expect { adapter.read(key) { ->(*) { 0 } } }.to raise_error(Storage::Errors::ObjectNotFoundError)
    expect { adapter.read(key) { ->(*) { 0 } } }.to raise_error(Storage::Errors::BucketUnavailableError)
    expect(client.api_requests.pluck(:operation_name)).to eq(%i[get_object get_object])
  end
end
