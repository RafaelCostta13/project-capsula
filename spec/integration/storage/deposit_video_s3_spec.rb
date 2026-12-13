require "rails_helper"
require "net/http"
require_relative "../../support/authentication_data"
require_relative "../../support/deposit_video_data"

RSpec.describe "Vídeo de depósito com PostgreSQL e SeaweedFS", temporary_video_s3: true do
  self.use_transactional_tests = false

  include AuthenticationData
  include DepositVideoData

  let(:configuration) { Storage::Configuration.new(:temporary_videos) }
  let(:client) { Storage::ClientFactory.build(configuration) }
  let(:primary) { Storage::Configuration.new(:primary) }
  let(:primary_client) { Storage::ClientFactory.build(primary) }

  def upload(session, deposit, data, status)
    body, content_type = multipart_video(data)
    session.put("/api/v1/deposits/#{deposit.id}/video", params: body, headers: {
      "Origin" => AuthenticationData::ORIGIN, "X-CSRF-Token" => session.cookies["capsule_csrf_dev"],
      "Content-Type" => content_type
    })
    expect(session.response).to have_http_status(status)
    expect(session.response.headers["Cache-Control"]).to eq("no-store")
    session.response.parsed_body.fetch("video")
  end

  it "grava, confirma e substitui com o papel público e acesso S3 restrito" do
    expect(Rails.env).to eq("test")
    admin_database = ActiveRecord::Base.connection_db_config.configuration_hash
    ApiProfile.database_role!("capsule_migrate")
    user = eligible_user
    deposit = video_deposit(user)
    capsule = deposit.capsule
    cover = capsule.cover
    author = capsule.created_by_admin
    keys = []
    ActiveRecord::Base.establish_connection(admin_database.merge(
      username: "capsule_public", password: ENV.fetch("PUBLIC_DB_PASSWORD")
    ))
    ApiProfile.database_role!("capsule_public")

    auth_env = authentication_environment.merge("AUTH_RATE_LIMIT_HMAC_SECRET" => SecureRandom.hex(32))
    auth = Authentication::Configuration.new(env: auth_env)
    allow(Authentication::Configuration).to receive(:new).and_return(auth)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.host! "localhost"
    email = user.user_emails.first.email
    rate_subjects = [
      [ "user_ip", auth.ip_window, "127.0.0.1" ],
      [ "user_identity", auth.identity_window, email ]
    ].map { |parts| OpenSSL::HMAC.hexdigest("SHA256", auth.hmac_key, parts.join("\0")) }
    session.post("/api/v1/auth/login", params: { email:, password: AuthenticationData::PASSWORD },
      as: :json, headers: { "Origin" => AuthenticationData::ORIGIN, "X-Capsule-Client" => "web" })
    expect(session.response).to have_http_status(:ok)

    first = upload(session, deposit, DepositVideoData::MP4, :created)
    keys << DepositVideo.storage_key_for(deposit.id, first.fetch("id"))
    expect(client.get_object(bucket: configuration.bucket, key: keys.first).body.read.b).to eq(DepositVideoData::MP4)

    # The anonymous client and the regular primary identity have no read access to this bucket.
    uri = URI("#{configuration.endpoint}/#{configuration.bucket}/#{keys.first}")
    expect(Net::HTTP.get_response(uri).code).to eq("403")
    expect { primary_client.get_object(bucket: configuration.bucket, key: keys.first) }
      .to raise_error(Aws::S3::Errors::AccessDenied)
    expect { client.list_objects_v2(bucket: configuration.bucket) }.to raise_error(Aws::S3::Errors::AccessDenied)
    expect { client.put_object(bucket: primary.bucket, key: keys.first, body: "synthetic") }
      .to raise_error(Aws::S3::Errors::AccessDenied)
    expect { client.delete_object(bucket: primary.bucket, key: keys.first) }
      .to raise_error(Aws::S3::Errors::AccessDenied)

    second = upload(session, deposit, DepositVideoData::WEBM, :ok)
    keys << DepositVideo.storage_key_for(deposit.id, second.fetch("id"))
    expect { client.head_object(bucket: configuration.bucket, key: keys.first) }.to raise_error(Aws::S3::Errors::NotFound)
    expect(client.get_object(bucket: configuration.bucket, key: keys.last).body.read.b).to eq(DepositVideoData::WEBM)
    expect(DepositVideo.where(deposit_id: deposit.id).sole).to have_attributes(id: second.fetch("id"))
    session.get("/api/v1/deposits/#{deposit.id}/video")
    expect(session.response.parsed_body.fetch("video")).to include(second)
  ensure
    ActiveRecord::Base.establish_connection(admin_database) if admin_database
    if deposit
      DepositVideo.where(deposit_id: deposit.id).delete_all
      deposit.destroy!
      capsule.reload.update!(state: "draft", cover: nil)
      cover.destroy!
      capsule.destroy!
      author.reload.destroy!
    end
    if user
      UserSession.where(user_id: user.id).delete_all
      UserEmail.where(user_id: user.id).delete_all
      UserPhone.where(user_id: user.id).delete_all
      user.reload.destroy!
    end
    AuthenticationRateLimit.where(subject_digest: rate_subjects).delete_all if rate_subjects
    keys&.each { |key| client.delete_object(bucket: configuration.bucket, key:) }
  end
end
