require "rails_helper"

RSpec.describe CapsuleCryptography::KeyCustody do
  let(:config) { CapsuleCryptography::CustodySecrets }
  let(:owner) { AdminUser.create!(name: "Administrador sintético", email: "custodia@example.invalid") }
  let(:capsule) { Capsule.create!(name: "Custódia sintética", created_by_admin: owner) }
  let(:fields) do
    { capsule_id: capsule.id, environment: "DEV", master_id: " Rótulo histórico 🧪 ", salt: "\0".b * 32,
      crypto_version: 1, key_generation: 1, created_at: Time.current }
  end
  let(:parameters) { CapsuleKeyParameter.create!(fields) }
  let(:key) { "\0".b + "s" * 31 }

  around do |example|
    Dir.mktmpdir do |folder|
      @env = { "CAPSULE_CRYPTO_ENVIRONMENT" => "DEV", "CAPSULE_KEK_ID" => "rf020.1",
        "CAPSULE_KEK_FILE" => File.join(folder, "kek"), "CAPSULE_KEY_IDENTITY_SECRET_FILE" => File.join(folder, "identity") }
      File.write(@env["CAPSULE_KEK_FILE"], (0...32).to_a.pack("C*"), mode: "wb", perm: 0o600)
      File.write(@env["CAPSULE_KEY_IDENTITY_SECRET_FILE"], "i" * 32, mode: "wb", perm: 0o400)
      example.run
    end
  end

  it "confere os dois vetores AES-192-KWP do RFC 5649 com o OpenSSL do runtime" do
    kek = [ "5840df6e29b02af1ab493b705bf16ea1ae8338f4dcc176a8" ].pack("H*")
    vectors = {
      "c37b7e6492584340bed12207808941155068f738" => "138bdeaa9b8fa7fc61f97742e72248ee5ae6ae5360d1ae6a5f54f373fa543b6a",
      "466f7250617369" => "afbeb0f07dfbf5419200f2ccb50bb24f"
    }
    vectors.each do |plain, wrapped|
      cipher = OpenSSL::Cipher.new("id-aes192-wrap-pad").encrypt
      cipher.key = kek
      expect((cipher.update([ plain ].pack("H*")) << cipher.final).unpack1("H*")).to eq(wrapped)
    end
  end

  it "confere AES-256-KWP com referência independente e rejeita adulteração e truncamento" do
    secrets = config.new(env: @env)
    plaintext = (0...97).to_a.pack("C*")
    expected = [ "247d5a6538978cbfdc83e1de999aa5c42a2e46c5cc9178d967ceb263346e9a4d631",
      "61d7263491cc5ce7996d6432aebb678ca4ee0262aec19a5f96bc0382968fc0a991",
      "21fd3fd67c09645cbdf78da420ffb360f822b8332c83502e11545c1c41f946d0d",
      "e70b7c00f4835ab04e6ce77bad" ].join
    ciphertext = secrets.wrap(plaintext)
    expect(ciphertext.unpack1("H*")).to eq(expected)
    expect(secrets.unwrap(ciphertext)).to eq(plaintext)
    mutated = ciphertext.dup
    mutated.setbyte(14, mutated.getbyte(14) ^ 1)
    [ mutated, ciphertext.byteslice(0, 104), ciphertext.byteslice(0, 111) ].each do |invalid|
      expect { secrets.unwrap(invalid) }.to raise_error(described_class::Unavailable)
    end
  ensure
    secrets&.clear
  end

  it "rejeita formatos internos inválidos e a troca entre cápsulas antes de liberar qualquer byte" do
    secrets = config.new(env: @env)
    vault = described_class.new(secrets)
    expect(secrets.as_json).to eq({})
    expect(vault.as_json).to eq({})
    expect(secrets.inspect).to eq("#<CapsuleCryptography::CustodySecrets>")
    record, = vault.provision(parameters, key.unpack1("H*"))
    expect(vault.with_recovered_key(parameters, record) { |material| material.with_bytes { |bytes| bytes == key } }).to be true
    plain = secrets.unwrap(record.wrapped_key)
    expect(plain.byteslice(0, 6)).to eq("CPKW\x01\x01".b)
    expect(plain.byteslice(62, 2).unpack1("n")).to eq(fields.fetch(:master_id).bytesize)
    versions = [ [ 0, 0 ], [ 4, 2 ], [ 5, 0 ], [ 5, 2 ], [ 12, 255 ], [ 28, 255 ],
      [ 57, 2 ], [ 61, 2 ], [ 63, 0 ], [ 64, 0xff ], [ 64, 0x0a ] ]
    invalid = versions.map { |index, value| plain.dup.tap { |bytes| bytes.setbyte(index, value) } }
    invalid.concat([ plain.byteslice(0, 96), plain + "\0" ])
    invalid.each do |bytes|
      record.wrapped_key = secrets.wrap(bytes)
      expect { vault.with_recovered_key(parameters, record) { raise "Liberou bytes" } }.to raise_error(described_class::Unavailable)
    end
    other = Capsule.create!(name: "Outra associação", created_by_admin: owner)
    other_parameters = CapsuleKeyParameter.create!(fields.merge(capsule_id: other.id, salt: "b" * 32))
    record.wrapped_key = secrets.wrap(plain)
    record.capsule_key_parameter = other_parameters
    expect { vault.with_recovered_key(other_parameters, record) { raise "Liberou bytes" } }.to raise_error(described_class::Unavailable)
    record.capsule_key_parameter = parameters
    record.wrap_algorithm = "unknown"
    expect { vault.with_recovered_key(parameters, record) { raise "Liberou bytes" } }.to raise_error(described_class::Unavailable)
  ensure
    secrets&.clear
  end

  it "aceita arquivos privados e falha com configuração, tipo, tamanho ou permissões inválidos" do
    config.new(env: @env).clear
    path = @env.fetch("CAPSULE_KEK_FILE")
    File.chmod(0o640, path)
    expect { config.new(env: @env) }.to raise_error(described_class::Unavailable)
    File.chmod(0o600, path)
    File.binwrite(path, "x" * 31)
    expect { config.new(env: @env) }.to raise_error(described_class::Unavailable)
    File.binwrite(path, "x" * 33)
    expect { config.new(env: @env) }.to raise_error(described_class::Unavailable)
    File.binwrite(path, "i" * 32)
    expect { config.new(env: @env) }.to raise_error(described_class::Unavailable)

    { "CAPSULE_KEK_FILE" => "#{path}.missing", "CAPSULE_KEY_IDENTITY_SECRET_FILE" => File.dirname(path),
      "CAPSULE_KEK_ID" => "bad/id", "CAPSULE_CRYPTO_ENVIRONMENT" => "PROD" }.each do |name, invalid|
      expect { config.new(env: @env.merge(name => invalid)) }.to raise_error(described_class::Unavailable)
    end
    expect { config.new(env: {}) }.to raise_error(described_class::Unavailable)
    expect(File.exist?("#{path}.missing")).to be false
    alias_path = "#{path}.link"
    File.symlink(path, alias_path)
    expect { config.new(env: @env.merge("CAPSULE_KEK_FILE" => alias_path)) }.to raise_error(described_class::Unavailable)
  end

  it "cria o arquivo binário com permissão restrita e recusa sobrescrita" do
    path = "#{@env.fetch('CAPSULE_KEK_FILE')}.new"
    script = Rails.root.join("bin/generate-capsule-secret")
    expect(system(RbConfig.ruby, script.to_s, path, out: File::NULL, err: File::NULL)).to be true
    expect(File.stat(path).mode & 0o777).to eq(0o600)
    generated = File.binread(path)
    expect(generated.bytesize).to eq(32)
    expect(system(RbConfig.ruby, script.to_s, path, out: File::NULL, err: File::NULL)).to be false
    expect(File.binread(path) == generated).to be true
  end
end
