require "rails_helper"

RSpec.describe DepositVideos::Profile do
  def classify(content_type: "video/mp4", video: {}, audio: {}, size: 40_000_000, extra: [])
    streams = [
      { "index" => 0, "codec_type" => "video", "codec_name" => "h264", "pix_fmt" => "yuv420p",
        "width" => 1920, "height" => 1080, "avg_frame_rate" => "30000/1001" }.merge(video)
    ]
    streams << { "index" => 1, "codec_type" => "audio", "codec_name" => "aac", "profile" => "LC", "channels" => 2 }.merge(audio) if audio
    format = content_type == "video/webm" ? "matroska,webm" : "mov,mp4"
    inspection = DepositVideos::Metadata.new({ "streams" => streams + extra,
      "format" => { "format_name" => format, "duration" => "60" } }, content_type)
    described_class.new(inspection, size)
  end

  it "aceita MP4 até o limite mesmo com bitrate maior que a referência" do
    expect(classify(video: { "bit_rate" => "5000000" }).status).to eq("compatible")
    expect(classify(audio: nil).status).to eq("compatible")
  end

  it "seleciona stream copy para MOV e para descartar trilhas auxiliares" do
    expect(classify(content_type: "video/quicktime").status).to eq("remux_required")
    expect(classify(extra: [ { "index" => 2, "codec_type" => "data" } ]).status).to eq("remux_required")
  end

  it "separa a necessidade de recodificar vídeo e áudio" do
    profile = classify(content_type: "video/webm", video: { "codec_name" => "vp9" }, audio: { "codec_name" => "opus" })
    expect(profile).to have_attributes(status: "transcoding_required", video_encode?: true, audio_encode?: true)
    expect(classify(video: { "codec_name" => "hevc" })).to have_attributes(status: "transcoding_required", video_encode?: true)
    expect(classify(audio: { "channels" => 6 })).to have_attributes(video_encode?: false, audio_encode?: true)
  end

  it "marca resolução, FPS, pixels e tamanho acima do perfil" do
    expect(classify(video: { "height" => 1920, "width" => 1080 }).status).to eq("compatible")
    expect(classify(video: { "width" => 1921 })).to have_attributes(resize?: true)
    expect(classify(video: { "avg_frame_rate" => "30001/1000" })).to have_attributes(reduce_fps?: true)
    expect(classify(video: { "pix_fmt" => "yuv422p" })).to have_attributes(video_encode?: true)
    expect(classify(size: 40_000_001)).to have_attributes(video_encode?: true)
  end

  it "recusa codec desconhecido, FPS indeterminado e HDR" do
    expect(classify(video: { "codec_name" => "av1" }).error).to eq("unsupported_input_codec")
    expect(classify(video: { "avg_frame_rate" => "0/0" }).error).to eq("unsupported_video_characteristics")
    expect(classify(video: { "color_transfer" => "smpte2084" }).error).to eq("unsupported_video_characteristics")
    expect(classify(video: { "side_data_list" => [ { "side_data_type" => "DOVI configuration record" } ] }).error)
      .to eq("unsupported_video_characteristics")
  end
end
