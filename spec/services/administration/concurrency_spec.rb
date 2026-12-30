require "rails_helper"
require "timeout"
require_relative "../../support/administration_data"

RSpec.describe "Consumo MFA administrativo em PostgreSQL", type: :model do
  include AdministrationData

  self.use_transactional_tests = false

  before { stub_administration }
  after do
    @capsule&.destroy!
    if @admin
      [ AdminAuditEvent, AdminAuthContext, AdminSession, AdminMfaCode, AdminMfaCredential ].each do |model|
        model.where(admin_user: @admin).delete_all
      end
      @admin.destroy!
    end
    AdminRateLimit.delete_all
  end

  it "emite uma única sessão quando duas conexões apresentam o mesmo intervalo TOTP" do
    @admin, _, secret = enabled_admin
    flow = admin_flow
    contexts = 2.times.map do
      flow.login(email: @admin.email, password: AdministrationData::NEW_PASSWORD, ip: "127.0.0.1").record.id
    end
    value = totp_for(secret)
    ready = Queue.new
    start = Queue.new
    threads = contexts.map do |id|
      Thread.new do
        AdminUser.connection_pool.with_connection do |db|
          ready << db.select_value("SELECT pg_backend_pid()")
          start.pop
          flow.complete_signin(AdminAuthContext.find(id), totp: value, recovery_code: nil, ip: "127.0.0.1")
        end
      end
    end
    Timeout.timeout(15) do
      expect(threads.map { ready.pop }.uniq.size).to eq(2)
      threads.each { start << true }
      expect(threads.map(&:value).compact.size).to eq(1)
    end
    expect(AdminSession.where(admin_user: @admin).count).to eq(1)
    expect(AdminAuditEvent.where(admin_user: @admin, action: "authenticated").count).to eq(1)
  ensure
    threads&.each { |thread| thread.kill.join }
  end
  it "consome cada prova de edição uma única vez entre conexões" do
    @admin, credential, secret = enabled_admin(role: "capsule_operator")
    @capsule = Capsule.create!(created_by_admin: @admin, name: "Original")
    session = AdminSession.create!(admin_user: @admin, credential:,
      token_digest: SecureRandom.hex(32), csrf_token_digest: SecureRandom.hex(32),
      authenticated_at: Time.current, mfa_verified_at: Time.current, last_seen_at: Time.current, expires_at: 8.hours.from_now)
    proof = admin_flow.proof(session, purpose: "capsule_update", password: AdministrationData::NEW_PASSWORD,
      totp: totp_for(secret), ip: "127.0.0.1", capsule_uuid: @capsule.id)
    ready = Queue.new
    start = Queue.new
    threads = [ "Primeira edição", "Segunda edição" ].map do |name|
      Thread.new do
        AdminUser.connection_pool.with_connection do |db|
          ready << db.select_value("SELECT pg_backend_pid()")
          start.pop
          admin_flow.update_capsule(AdminSession.find(session.id), @capsule.id, attributes: { name: }, version: 0, proof:)
          :saved
        rescue Administration::Flow::Conflict, Administration::Flow::Denied
          :rejected
        end
      end
    end
    Timeout.timeout(15) do
      expect(threads.map { ready.pop }.uniq.size).to eq(2)
      threads.each { start << true }
      expect(threads.map(&:value)).to contain_exactly(:saved, :rejected)
    end
    expect(@capsule.reload.lock_version).to eq(1)
    expect(AdminAuthContext.where(admin_user: @admin, purpose: "capsule_update").sole.consumed_at).to be_present
    expect(AdminAuditEvent.where(admin_user: @admin, action: "capsule_updated").count).to eq(1)
  ensure
    threads&.each { |thread| thread.kill.join }
  end
end
