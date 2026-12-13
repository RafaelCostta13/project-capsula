require "rails_helper"
require "timeout"
require_relative "../support/deposit_video_data"

RSpec.describe "Concorrência de uploads de vídeo", type: :model do
  self.use_transactional_tests = false

  include DepositVideoData

  let(:user) { User.create!(name: "Titular sintético") }
  let!(:deposit) { video_deposit(user) }
  let(:capsule) { deposit.capsule }
  let(:written) { Queue.new }
  let(:continue) { Queue.new }
  let(:removed) { Queue.new }
  let(:storage) { instance_double(Storage::Service) }

  before do
    allow(Storage::Registry).to receive(:fetch).with(:temporary_videos).and_return(storage)
    allow(storage).to receive(:put_object) do |key:, **|
      Deposit.with_connection { |connection| expect(connection.transaction_open?).to be false }
      written << key
      continue.pop
      info(key)
    end
    allow(storage).to receive(:head_object) { |key:| info(key) }
    allow(storage).to receive(:delete_temporary_video) { |key:| removed << key }
  end

  after do
    @threads&.each { |thread| thread.kill.join }
    DepositVideo.where(deposit_id: deposit.id).delete_all
    deposit.destroy!
    cover = capsule.cover
    capsule.reload.update!(state: "draft", cover: nil)
    cover.destroy!
    capsule.destroy!
    capsule.created_by_admin.reload.destroy!
    user.reload.destroy!
  end

  def info(key)
    Storage::Results::ObjectInfo.new(key:, size: DepositVideoData::MP4.bytesize,
      content_type: "video/mp4", etag: "test", last_modified: nil, version_id: nil)
  end

  def upload
    thread = Thread.new do
      Deposit.cache do
        Tempfile.create("rf015-test-", binmode: true) do |file|
          file.write(DepositVideoData::MP4)
          file.rewind
          DepositVideos::Upload.new(Deposit.find(deposit.id)).call(file)
        end
      end
    rescue DepositVideos::Upload::Conflict, DepositVideos::Upload::Ineligible => error
      error
    end
    (@threads ||= []) << thread
    thread
  end

  [ false, true ].each do |replacement|
    it "protege o vencedor de dois envios concorrentes (substituição: #{replacement})" do
      previous = store_video_fixture(deposit) if replacement

      Timeout.timeout(10) do
        winner = upload
        winner_key = written.pop
        loser = upload
        loser_key = written.pop
        continue << true
        video, replaced = winner.value
        expect(replaced).to eq(replacement)
        expect(video.storage_key).to eq(winner_key)
        continue << true
        expect(loser.value).to be_a(DepositVideos::Upload::Conflict)

        expect(DepositVideo.where(deposit_id: deposit.id).sole.id).to eq(video.id)
        expect(removed.size).to eq(replacement ? 2 : 1)
        expect(removed.pop).to eq(previous.storage_key) if replacement
        expect(removed.pop).to eq(loser_key)
      end
    end
  end

  %w[suspended draft date].each do |change|
    it "reavalia elegibilidade após mudança administrativa de #{change} durante o upload" do
      previous = store_video_fixture(deposit)
      Timeout.timeout(10) do
        uploader = upload
        candidate = written.pop
        if change == "date"
          capsule.update!(opening_date: Capsule.today + 2)
          allow(Capsule).to receive(:today).and_return(capsule.opening_date - 1)
        else
          capsule.update!(state: change)
        end
        continue << true
        expect(uploader.value).to be_a(DepositVideos::Upload::Ineligible)
        expect(removed.size).to eq(1)
        expect(removed.pop).to eq(candidate)
        expect(DepositVideo.where(deposit_id: deposit.id).sole.id).to eq(previous.id)
      end
    end
  end
end
