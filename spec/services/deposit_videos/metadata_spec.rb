require "rails_helper"

RSpec.describe DepositVideos::Metadata do
  let(:video) { { "index" => 1, "codec_type" => "video", "codec_name" => "vp9", "width" => 32, "height" => 24 } }
  let(:format) { { "format_name" => "matroska,webm" } }
  let(:streams) { [ video ] }

  def metadata
    described_class.new({ "format" => format, "streams" => streams }, "video/webm").attributes
  end

  { "1" => 1000, "59.999" => 59_999, "60" => 60_000, "0.000001" => 1 }.each do |seconds, milliseconds|
    it "valida #{seconds} segundos" do
      format["duration"] = seconds
      expect(metadata).to include(duration_ms: milliseconds, audio_codec: nil, container_format: "webm")
    end
  end

  { "0" => "invalid_duration", "NaN" => "invalid_duration", "Infinity" => "invalid_duration",
    "60.000000001" => "duration_exceeded", "60.001" => "duration_exceeded",
    "61" => "duration_exceeded", "N/A" => "duration_unavailable" }.each do |seconds, error|
    it "rejeita #{seconds} com #{error}" do
      format["duration"] = seconds
      expect { metadata }.to raise_error(described_class::Rejected, error)
    end
  end

  it "verifica a duração exata da trilha mesmo com o contêiner arredondado" do
    format["duration"] = "60.000000"
    video.merge!("duration_ts" => 6_000_000_001, "time_base" => "1/100000000")
    expect { metadata }.to raise_error(described_class::Rejected, "duration_exceeded")
  end

  it "seleciona trilhas default, exclui imagens e registra apenas metadados permitidos" do
    format["duration"] = "2"
    video["disposition"] = { "attached_pic" => 1, "default" => 1 }
    streams.concat([
      video.merge("index" => 2, "disposition" => { "timed_thumbnails" => 1 }),
      video.except("disposition").merge("index" => 3),
      video.merge("index" => 5, "disposition" => { "default" => 1 }, "width" => 1920,
        "avg_frame_rate" => "60000/1001", "tags" => { "location" => "synthetic" }),
      { "index" => 6, "codec_type" => "audio", "codec_name" => "opus" }
    ])
    expect(metadata).to eq(duration_ms: 2000, width: 1920, height: 24, video_codec: "vp9", audio_codec: "opus",
      frame_rate: BigDecimal("59.940060"), container_format: "webm")
  end

  it "rejeita dimensões não representáveis e omite FPS indeterminado" do
    format["duration"] = "1"
    video["avg_frame_rate"] = "0/0"
    expect(metadata[:frame_rate]).to be_nil
    video["width"] = 2**31
    expect { metadata }.to raise_error(described_class::Rejected, "invalid_video_dimensions")
  end
end
