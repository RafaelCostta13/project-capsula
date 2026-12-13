require "rails_helper"
require "timeout"
require_relative "../../support/administration_data"

RSpec.describe "Consumo MFA administrativo em PostgreSQL", type: :model do
  include AdministrationData

  self.use_transactional_tests = false

  before { stub_administration }
  after do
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
end
