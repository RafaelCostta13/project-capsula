require "rails_helper"

RSpec.describe DepositVideos::Encoder do
  let(:configuration) { DepositVideos::ProcessingConfiguration.new }
  let(:probe) { DepositVideos::Probe.new(DepositVideos::ValidationConfiguration.new) }

  def transform(name, type = "video/mp4", encoder: described_class.new(configuration))
    File.open(Rails.root.join("spec/fixtures/deposit_videos", name), "rb") do |input|
      original = DepositVideos::Metadata.new(probe.call(input), type)
      source = DepositVideos::Profile.new(original, input.size)
      Tempfile.create([ "video-processing-test", ".mp4" ], binmode: true) do |output|
        encoder.call(input, output, source)
        expect(DepositVideos::ContainerType.detect(output)).to eq("video/mp4")
        result = DepositVideos::Metadata.new(probe.call(output), "video/mp4")
        final = DepositVideos::Profile.new(result, output.size)
        expect(final.status).to eq("compatible")
        expect((original.attributes.fetch(:duration_ms) - result.attributes.fetch(:duration_ms)).abs).to be <= 100
        yield source, final, result
      end
    end
  end

  it "reduz resolução horizontal e FPS sem criar quadros" do
    transform("processing-landscape.mp4") do |source, final, _result|
      expect(source).to have_attributes(width: 1936, height: 1088, fps: 60)
      expect(final).to have_attributes(width: 1920, fps: 30)
      expect(final.height).to be <= 1080
      expect(final.display_ratio).to be_within(0.001).of(source.display_ratio)
    end
  end

  it "reduz a resolução vertical e mantém os 25 FPS" do
    transform("processing-portrait.mp4") do |source, final, _result|
      expect(source).to have_attributes(width: 1096, height: 1936)
      expect(final).to have_attributes(width: 1080, fps: 25)
      expect(final.height).to be <= 1920
      expect(final.display_ratio).to be_within(0.001).of(source.display_ratio)
    end
  end

  it "normaliza a rotação uma única vez ao transcodificar" do
    transform("processing-rotated.mov", "video/quicktime") do |source, final, _result|
      expect(source).to have_attributes(width: 1088, height: 1936, rotation: 90)
      expect(final.rotation).to eq(0)
      expect(final.width).to be < final.height
      expect(final.display_ratio).to be_within(0.001).of(source.display_ratio)
    end
  end

  it "mantém resolução e FPS inferiores ao converter HEVC para H.264" do
    transform("processing-hevc.mp4") do |_source, final, result|
      expect(final).to have_attributes(width: 64, height: 32, fps: 24)
      expect(result.attributes).to include(video_codec: "h264", audio_codec: nil)
    end
  end

  it "copia H.264 e converte apenas Opus para AAC-LC mono" do
    transform("processing-opus.mp4") do |source, final, result|
      expect(source).to have_attributes(video_encode?: false, audio_encode?: true)
      expect(final).to have_attributes(channels: 1, width: 64, height: 32, fps: 24)
      expect(result.selected_streams.last["profile"]).to eq("LC")
    end
  end

  it "encerra o FFmpeg ao atingir o limite de tamanho em disco" do
    limit = DepositVideos::ProcessingConfiguration.new("VIDEO_PROCESSING_MAX_FILE_BYTES" => "512")
    expect do
      transform("processing-hevc.mp4", encoder: described_class.new(limit)) { raise "Resultado acima do limite" }
    end.to raise_error(DepositVideos::Encoder::Failure, "output_size_exceeded")
  end

  it "restringe a abertura de arquivos e protocolos ao sandbox operacional" do
    input = Rails.root.join("spec/fixtures/deposit_videos/processing-hevc.mp4")
    Tempfile.create([ "video-processing-test", ".mp4" ], binmode: true) do |output|
      command = DepositVideos::MediaCommand.new(configuration)
      launcher = described_class::EXECUTABLE
      status, _, errors = command.call(launcher, [ "-hide_banner", "-loglevel", "error",
        "-i", "file:#{input}", "-f", "mp4", output.path ], input: File::NULL)
      expect(status).not_to be_success
      expect(errors).to match(/Permission denied/)
      status, _, errors = command.call(launcher, [ "-hide_banner", "-loglevel", "error",
        "-i", "https://example.invalid/video", "-f", "mp4", output.path ], input: File::NULL)
      expect(status).not_to be_success
      expect(errors).to match(/Protocol not found/)
    end
  end
end
