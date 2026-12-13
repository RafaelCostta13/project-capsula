require "rails_helper"
require "stringio"

RSpec.describe Storage::Service do
  let(:key) { "rf003/unit.bin" }
  let(:body) { "\x00\x80\xFFdata".b }
  let(:configuration) do
    Storage::Configuration.new(:primary, env: {
      "STORAGE_PRIMARY_ENDPOINT" => "http://storage-primary:8333",
      "STORAGE_PRIMARY_REGION" => "us-east-1",
      "STORAGE_PRIMARY_BUCKET" => "capsule-dev-objects",
      "STORAGE_PRIMARY_ACCESS_KEY_ID" => "id-for-test-only",
      "STORAGE_PRIMARY_SECRET_ACCESS_KEY" => "secret-for-test-only",
      "STORAGE_MAX_ATTEMPTS" => "2"
    })
  end
  let(:client) { Storage::ClientFactory.build(configuration, stub_responses: true) }
  let(:adapter) { Storage::S3Adapter.new(configuration, client: client) }
  subject(:service) { described_class.new(adapter) }

  it "envia os bytes sem alteração e retorna metadados próprios" do
    client.stub_responses(:put_object, { etag: "optional-tag" })

    result = service.put_object(key: key, body: body, expected_size: body.bytesize)

    expect(client.api_requests.last[:params]).to include(body: body, content_length: body.bytesize)
    expect(result).to have_attributes(key: key, size: body.bytesize, etag: "optional-tag")
  end

  it "aceita File binário e conserva o controle da fonte com o chamador" do
    Tempfile.create("rf003-test", binmode: true) do |source|
      source.write(body)
      source.rewind
      service.put_object(key: key, body: source)
      expect(client.api_requests.last[:params][:body]).to equal(source)
      expect(source).not_to be_closed
    end
  end

  it "valida key, IO, posição, tamanho e Content-Type antes do acesso" do
    expect { service.put_object(key: "../x", body: body) }.to raise_error(Storage::Errors::InvalidInputError)
    expect { service.put_object(key: "", body: body) }.to raise_error(Storage::Errors::InvalidInputError)
    expect { service.put_object(key: key, body: body, expected_size: 10) }.to raise_error(Storage::Errors::InvalidInputError)
    expect { service.put_object(key: key, body: body, content_type: "bad\nheader") }.to raise_error(Storage::Errors::InvalidInputError)
    source = StringIO.new(body)
    source.read(1)
    expect { service.put_object(key: key, body: source) }.to raise_error(Storage::Errors::InvalidInputError)
    IO.pipe do |reader, _writer|
      expect { service.put_object(key: key, body: reader) }.to raise_error(Storage::Errors::InvalidInputError)
    end
    expect(client.api_requests).to be_empty
  end

  it "registra tentativa única e incerteza em caso de erro transitório durante Put" do
    client.stub_responses(:put_object, Seahorse::Client::NetworkingError.new(Timeout::Error.new("secret-for-test-only")))
    logs = StringIO.new
    allow(Rails).to receive(:logger).and_return(Logger.new(logs))

    expect { service.put_object(key: key, body: body) }.to raise_error(Storage::Errors::OperationOutcomeUnknownError) { |error|
      expect(error.cause).to be_nil
      expect(error.message).not_to include("secret-for-test-only")
    }
    expect(client.api_requests.size).to eq(1)
    expect(logs.string).to include("attempts=1", "OperationOutcomeUnknownError")
    expect(logs.string.b).not_to include(body, key, "secret-for-test-only")
  end

  it "preserva a classificação de acesso negado na escrita" do
    client.stub_responses(:put_object, "AccessDenied")

    expect { service.put_object(key: key, body: body) }.to raise_error(Storage::Errors::AccessDeniedError)
    expect(client.api_requests.size).to eq(1)
  end

  it "entrega leitura verificada em arquivo temporário que fecha e some após o bloco" do
    client.stub_responses(:get_object, { body: body, content_length: body.bytesize })
    path = nil
    file = nil

    service.get_object(key: key) do |io, info|
      file = io
      path = io.path
      expect(io.read).to eq(body)
      expect(info.size).to eq(body.bytesize)
    end
    expect(file).to be_closed
    expect(File.exist?(path)).to be false
  end

  it "fecha o arquivo quando o chamador falha durante o consumo" do
    client.stub_responses(:get_object, { body: body, content_length: body.bytesize })
    temporary = nil

    expect {
      service.get_object(key: key) { |file| temporary = file; raise "falha do chamador" }
    }.to raise_error(RuntimeError, "falha do chamador")
    expect(temporary).to be_closed
  end

  it "aborta acima do limite e não entrega leitura parcial" do
    client.stub_responses(:get_object, { body: body, content_length: body.bytesize })

    expect { service.get_object(key: key, max_bytes: 1) { raise "não deveria receber" } }
      .to raise_error(Storage::Errors::SizeLimitError)
    expect(client.api_requests.size).to eq(1)
  end

  it "repete uma leitura parcial desde o início sem concatenar seus bytes" do
    calls = 0
    allow(client).to receive(:get_object) do |**_arguments, &receive|
      calls += 1
      chunk = calls == 1 ? body.byteslice(0, 2) : body
      receive.call(chunk, {})
      Aws::S3::Types::GetObjectOutput.new(content_length: body.bytesize)
    end

    service.get_object(key: key) { |file| expect(file.read).to eq(body) }
    expect(calls).to eq(2)
  end

  it "distingue metadados opcionais, chave ausente, bucket ausente e acesso negado" do
    client.stub_responses(:head_object, { content_length: 7 })
    expect(service.head_object(key: key)).to have_attributes(size: 7, etag: nil, last_modified: nil)
    expect(service.object_exists?(key: key)).to be true

    client.stub_responses(:head_object, { status_code: 404, headers: {}, body: "" })
    expect(service.object_exists?(key: key)).to be false
    client.stub_responses(:head_bucket, { status_code: 404, headers: {}, body: "" })
    expect { service.object_exists?(key: key) }.to raise_error(Storage::Errors::BucketUnavailableError)

    client.stub_responses(:head_object, "AccessDenied")
    expect { service.object_exists?(key: key) }.to raise_error(Storage::Errors::AccessDeniedError)
  end

  it "distingue autenticação, falhas desconhecidas e limite de timeout" do
    client.stub_responses(:get_object, "InvalidAccessKeyId")
    expect { service.get_object(key: key) { } }.to raise_error(Storage::Errors::AuthenticationError)
    client.stub_responses(:get_object, "SomeUnhandledProviderError")
    expect { service.get_object(key: key) { } }.to raise_error(Storage::Errors::UnexpectedStorageError)
    client.stub_responses(:get_object, Seahorse::Client::NetworkingError.new(Timeout::Error.new))
    expect { service.get_object(key: key) { } }.to raise_error(Storage::Errors::TimeoutError)
    expect(client.api_requests.size).to eq(4)
  end

  it "sinaliza que indisponibilidade não confirma inexistência e limita retries" do
    client.stub_responses(:head_object, { status_code: 503, headers: {}, body: "" })
    expect { service.object_exists?(key: key) }.to raise_error(Storage::Errors::StorageUnavailableError)
    expect(client.api_requests.size).to eq(2)
  end

  it "retorna erro de objeto ausente e falha de conexão sem vazar erros do SDK" do
    client.stub_responses(:get_object, { status_code: 404, headers: {}, body: "" })
    expect { service.get_object(key: key) { } }.to raise_error(Storage::Errors::ObjectNotFoundError)
    client.stub_responses(:head_bucket, Seahorse::Client::NetworkingError.new(SocketError.new("endpoint secreto")))
    expect { service.check_connection }.to raise_error(Storage::Errors::ConnectionError) { |e|
      expect(e.cause).to be_nil
    }
  end

  it "verifica SHA-256 incremental e distingue tamanho e digest divergentes" do
    allow(client).to receive(:get_object) do |**_arguments, &receive|
      receive.call(body.byteslice(0, 3), {})
      receive.call(body.byteslice(3..), {})
      Aws::S3::Types::GetObjectOutput.new(content_length: body.bytesize)
    end
    sha = Digest::SHA256.hexdigest(body)

    expect(service.verify_integrity(key: key, expected_sha256: sha).status).to eq(:ok)
    expect(service.verify_integrity(key: key, expected_sha256: "0" * 64).status).to eq(:digest_mismatch)
    expect(service.verify_integrity(key: key, expected_sha256: sha, expected_size: 1).status).to eq(:size_mismatch)
    expect { service.verify_integrity(key: key, expected_sha256: "X" * 64) }.to raise_error(Storage::Errors::InvalidInputError)
  end

  it "reinicia o digest após a interrupção do stream" do
    calls = 0
    allow(client).to receive(:get_object) do |**_arguments, &receive|
      calls += 1
      if calls == 1
        receive.call(body.byteslice(0, 2), {})
        raise Seahorse::Client::NetworkingError.new(Errno::ECONNRESET.new)
      end
      receive.call(body, {})
      Aws::S3::Types::GetObjectOutput.new(content_length: body.bytesize)
    end

    sha = Digest::SHA256.hexdigest(body)
    expect(service.verify_integrity(key: key, expected_sha256: sha).status).to eq(:ok)
    expect(calls).to eq(2)
  end

  it "verifica o SHA-256 conhecido de um objeto vazio" do
    client.stub_responses(:get_object, { body: "", content_length: 0 })
    sha = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

    expect(service.verify_integrity(key: key, expected_sha256: sha, expected_size: 0).status).to eq(:ok)
  end

  it "não oferece exclusão de objetos" do
    expect(service).not_to respond_to(:delete_object)
  end
end
