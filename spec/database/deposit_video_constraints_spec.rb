require "rails_helper"
require_relative "../support/deposit_video_data"

RSpec.describe "Constraints de vídeos temporários", type: :model do
  include DepositVideoData

  let!(:deposit) { video_deposit(User.create!(name: "Titular sintético")) }

  it "impede segundo registro por depósito e exclusão em cascata do depósito" do
    store_video_fixture(deposit)
    expect do
      DepositVideo.transaction(requires_new: true) { store_video_fixture(deposit) }
    end.to raise_error(ActiveRecord::RecordNotUnique)
    expect do
      Deposit.transaction(requires_new: true) { deposit.delete }
    end.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "rejeita referências e metadados inválidos no banco" do
    [
      { id: "ac160aa6-5a5b-1ac0-ad49-a172c96e0b55" },
      { storage_key: "sealed/original.mp4" },
      { byte_size: 0 },
      { byte_size: Storage::Service::MAX_BYTES + 1 },
      { content_type: "image/jpeg" },
      { status: "approved" },
      { status: "validating" },
      { status: "validated", validation_started_at: Time.current },
      { status: "rejected", validation_started_at: Time.current, validation_error_code: "private detail" },
      { status: "validation_failed", validation_error_code: nil },
      { duration_ms: 1000 },
      { expires_at: 1.day.ago }
    ].each do |attributes|
      expect do
        DepositVideo.transaction(requires_new: true) { DepositVideo.insert!(video_attributes(deposit, **attributes)) }
      end.to raise_error(ActiveRecord::StatementInvalid, /violates check constraint/)
    end
    missing = Deposit.new(id: SecureRandom.uuid)
    expect do
      DepositVideo.transaction(requires_new: true) { DepositVideo.insert!(video_attributes(missing)) }
    end.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "barra rollback com referências ainda existentes" do
    require Rails.root.join("db/migrate/20261212090000_create_deposit_videos").to_s
    store_video_fixture(deposit)
    expect { CreateDepositVideos.new.down }.to raise_error(ActiveRecord::IrreversibleMigration)
  end
end
