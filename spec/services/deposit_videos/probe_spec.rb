require "rails_helper"
require "open3"

RSpec.describe DepositVideos::Probe do
  let(:configuration) { DepositVideos::ValidationConfiguration.new({}) }
  let(:directory) { Rails.root.join("spec/fixtures/deposit_videos") }

  { "valid.mp4" => [ "video/mp4", "h264", "aac", "mp4" ], "valid.mov" => [ "video/quicktime", "mpeg4", nil, "mov" ],
    "valid.webm" => [ "video/webm", "vp9", nil, "webm" ] }.each do |name, (mime, codec, audio, container)|
    it "lê #{name} com o FFprobe isolado" do
      File.open(directory.join(name), "rb") do |file|
        document = described_class.new(configuration).call(file)
        expect(DepositVideos::Metadata.new(document, mime).attributes).to include(
          video_codec: codec, audio_codec: audio, width: 32, height: 24, container_format: container)
        expect(document.to_json).not_to include("synthetic-private-marker")
      end
    end
  end

  %w[audio.mp4 cover.mp4].each do |name|
    it "rejeita #{name} por falta de vídeo real" do
      File.open(directory.join(name), "rb") do |file|
        document = described_class.new(configuration).call(file)
        expect { DepositVideos::Metadata.new(document, "video/mp4").attributes }
          .to raise_error(DepositVideos::Metadata::Rejected, "video_stream_missing")
      end
    end
  end

  it "expõe somente FD como protocolo e rejeita uma URL HTTPS" do
    output, _, status = Open3.capture3(described_class::EXECUTABLE, "-v", "error", "-protocols")
    expect(status).to be_success
    expect(output.lines.map(&:strip).reject(&:empty?)).to eq([ "Supported file protocols:", "Input:", "fd", "Output:", "fd" ])
    _, _, status = Open3.capture3(described_class::EXECUTABLE, "-v", "error", "-protocol_whitelist", "fd",
      "https://127.0.0.1:9/fixture")
    expect(status).not_to be_success
  end

  def fake_probe(script, settings = {})
    Dir.mktmpdir do |tmp|
      executable = File.join(tmp, "probe")
      File.write(executable, "#!#{RbConfig.ruby}\n#{script}\n")
      File.chmod(0o700, executable)
      limits = DepositVideos::ValidationConfiguration.new(settings)
      File.open(directory.join("valid.mp4"), "rb") { |file| return described_class.new(limits, executable:).call(file) }
    end
  end

  it "limita a soma de stdout e stderr" do
    expect { fake_probe('$stdout.write("x" * 800); $stderr.write("x" * 800)', "VIDEO_PROBE_OUTPUT_BYTES" => "1024") }
      .to raise_error(described_class::Failure, "probe_output_invalid")
  end

  it "aplica limites e remove as credenciais do ambiente do processo" do
    result = fake_probe('require "json"; puts JSON.generate([Process.getrlimit(:AS), ENV.keys.sort])')
    expect(result).to eq([ [ 268_435_456, 268_435_456 ], [ "LANG" ] ])
  end

  it "encerra um processo que fecha os descritores de saída e continua em execução" do
    expect { fake_probe("$stdout.close; $stderr.close; sleep(30)", "VIDEO_PROBE_TIMEOUT" => "1") }
      .to raise_error(described_class::Failure, "probe_timeout")
  end

  it "rejeita uma saída JSON inválida como falha técnica" do
    expect { fake_probe('puts "!"') }.to raise_error(described_class::Failure, "probe_output_invalid")
  end

  it "trata a ausência do executável como falha técnica" do
    File.open(directory.join("valid.mp4"), "rb") do |file|
      expect { described_class.new(configuration, executable: "/nonexistent/probe").call(file) }
        .to raise_error(described_class::Failure, "probe_unavailable")
    end
  end
end
