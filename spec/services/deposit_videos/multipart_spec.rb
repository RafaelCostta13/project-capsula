require "rails_helper"
require_relative "../../support/deposit_video_data"

RSpec.describe DepositVideoMultipart do
  include DepositVideoData

  it "rejeita o tamanho declarado excessivo antes de ler bytes" do
    input = instance_double(StringIO)
    expect(input).not_to receive(:read)
    _, content_type = multipart_video
    declared = Storage::Service::MAX_BYTES + described_class::OVERHEAD + 1
    expect { described_class.open(input, content_type, declared.to_s) { } }.to raise_error(described_class::TooLarge)
  end

  [ nil, "1" ].each do |declared|
    it "conta o tamanho efetivo do arquivo quando Content-Length é #{declared.inspect}" do
      body, content_type = multipart_video
      stub_const("Storage::Service::MAX_BYTES", DepositVideoData::MP4.bytesize)
      described_class.open(StringIO.new(body), content_type, declared) do |file|
        expect(file.read).to eq(DepositVideoData::MP4)
      end

      oversized, = multipart_video(DepositVideoData::MP4 + "x")
      expect { described_class.open(StringIO.new(oversized), content_type, declared) { } }
        .to raise_error(described_class::TooLarge)
    end
  end

  it "conta também bytes após o encerramento de multipart" do
    body, content_type = multipart_video
    stub_const("Storage::Service::MAX_BYTES", DepositVideoData::MP4.bytesize)
    oversized = body + "x" * described_class::OVERHEAD
    expect { described_class.open(StringIO.new(oversized), content_type, nil) { } }
      .to raise_error(described_class::TooLarge)
  end
end
