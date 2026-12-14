require "rails_helper"

RSpec.describe DepositVideos::PreviewStream do
  let(:storage) { instance_double(Storage::Service) }
  let(:content) { instance_double(DepositVideos::FinalContent, key: "temporary/synthetic", size: 6, video_id: SecureRandom.uuid) }

  it "interrompe a leitura remota quando o consumidor desconecta" do
    closed = false
    allow(storage).to receive(:stream_object) do |**_options, &consume|
      consume.call("abc")
      raise "A leitura deveria ter parado no primeiro bloco"
    ensure
      closed = true
    end

    expect { described_class.new(storage, content, nil).each { raise Errno::EPIPE } }.to raise_error(Errno::EPIPE)
    expect(closed).to be(true)
    expect(storage).to have_received(:stream_object).once
  end

  it "encerra uma transferência interrompida sem repetir a leitura nem emitir outro corpo" do
    allow(storage).to receive(:stream_object) do |**_options, &consume|
      consume.call("abc")
      raise Storage::Errors::IncompleteReadError
    end
    chunks = []
    expect do
      described_class.new(storage, content, 0..5).each { |chunk| chunks.push(chunk) }
    end.to raise_error(described_class::Interrupted, "video_stream_interrupted")
    expect(chunks).to eq([ "abc" ])
    expect(storage).to have_received(:stream_object).once
  end
end
