require "rails_helper"
require_relative "../../support/deposit_video_data"

RSpec.describe DepositVideos::ContainerType do
  it "identifica MP4, QuickTime e WebM e reposiciona o arquivo para o envio" do
    {
      DepositVideoData::MP4 => "video/mp4",
      [ 20, "ftyp", "qt  ", 0, "qt  " ].pack("Na4a4Na4") => "video/quicktime",
      DepositVideoData::WEBM => "video/webm"
    }.each do |bytes, expected|
      file = StringIO.new(bytes)
      expect(described_class.detect(file)).to eq(expected)
      expect(file.pos).to eq(0)
    end
  end

  it "rejeita caixas truncadas, imagens ISO BMFF e documentos EBML que não sejam WebM" do
    [
      DepositVideoData::MP4.byteslice(0, 11),
      DepositVideoData::MP4.sub("isom", "avif"),
      DepositVideoData::WEBM.sub("webm", "else"),
      DepositVideoData::WEBM.byteslice(0, 8)
    ].each do |bytes|
      expect(described_class.detect(StringIO.new(bytes))).to be_nil
    end
  end
end
