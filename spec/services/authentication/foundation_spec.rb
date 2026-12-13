require "rails_helper"
require_relative "../../support/authentication_data"

RSpec.describe "Fundação de credenciais e sessões", type: :model do
  include AuthenticationData
  include ActiveSupport::Testing::TimeHelpers

  let(:configuration) { Authentication::Configuration.new(env: authentication_environment) }
  let(:manager) { Authentication::CustomerSessions.new(configuration) }

  it "usa BCrypt com salt por registro e preserva espaços e Unicode" do
    first = User.create!(name: "Sintético", password: AuthenticationData::PASSWORD)
    second = AdminUser.create!(name: "Sintético", email: "admin@example.invalid", password: AuthenticationData::PASSWORD)
    expect(first.password_digest).not_to eq(second.password_digest)
    expect(first.password_digest).not_to include(AuthenticationData::PASSWORD)
    expect(BCrypt::Password.new(first.password_digest).cost).to eq(BCrypt::Engine::MIN_COST)
    expect(first.authenticate(AuthenticationData::PASSWORD)).to eq(first)
    expect(second.authenticate_password(AuthenticationData::PASSWORD)).to eq(second)
    expect(first.authenticate(AuthenticationData::PASSWORD.strip)).to be false
  end

  it "rejeita senhas curtas, NUL e acima de 72 bytes antes de calcular hash" do
    [ "x" * 14, "ü" * 37, "x" * 73, "x" * 15 + "\0" ].each do |invalid|
      user = User.new(name: "Sintético", password: invalid)
      expect(user).not_to be_valid
      expect(user.password_digest).to be_nil
    end

    user = User.create!(name: "Limite", password: "ü" * 36)
    expect(user.authenticate("ü" * 36)).to eq(user)
    expect(user.authenticate("ü" * 36 + "x")).to be false
    expect(User.create!(name: "Sem senha").authenticate("x" * 15)).to be false
  end

  it "separa custo reduzido de test do custo DEV e recusa configuração insegura" do
    expect(Authentication::PasswordPolicy.cost).to eq(BCrypt::Engine::MIN_COST)
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("development"))
    expect(Authentication::PasswordPolicy.cost).to eq(12)
    expect(BCrypt::Engine.cost).to eq(12)
    expect { Authentication::Configuration.new(env: authentication_environment, environment: "production") }
      .to raise_error(Authentication::Configuration::Invalid)
    expect { Authentication::Configuration.new(env: authentication_environment.merge("AUTH_USER_IDLE_TIMEOUT_SECONDS" => "0")) }
      .to raise_error(Authentication::Configuration::Invalid)
  end

  {
    "sem maioridade" => { adult: false },
    "sem senha" => { password: nil },
    "sem e-mails verificados" => { verified: 0 },
    "com um e-mail verificado" => { verified: 1 },
    "com seis e-mails verificados" => { verified: 6 },
    "sem telefone" => { phone: nil },
    "com telefone não verificado" => { phone: :unverified }
  }.each do |description, attributes|
    it "recusa usuário #{description}" do
      user = eligible_user(**attributes)
      email = user.user_emails.first || user.user_emails.create!(email: "undelivered@example.invalid")
      expect(manager.authenticate(email.email, AuthenticationData::PASSWORD)).to be_nil
    end
  end

  [ 2, 5 ].each do |count|
    it "aceita usuário elegível com #{count} contatos verificados" do
      user = eligible_user(verified: count)
      expect(manager.authenticate(user.user_emails.last.email, AuthenticationData::PASSWORD)).to eq(user)
    end
  end

  it "expira sessões absolutamente e por inatividade independentemente da limpeza" do
    travel_to(Time.utc(2026, 1, 1)) do
      user = eligible_user
      session, token, = manager.issue(user)
      expect(manager.resolve(token)).to eq(session)
      expect(manager.resolve(token, now: session.last_seen_at + configuration.idle_timeout)).to be_nil
      session.update_columns(last_seen_at: session.expires_at - 1)
      expect(manager.resolve(token, now: session.expires_at)).to be_nil
      expect(session.touch_activity(configuration, now: session.expires_at)).to eq(0)
    end
  end

  it "estende atividade em intervalos sem retroceder ou prolongar o limite absoluto" do
    travel_to(Time.utc(2026, 1, 1)) do
      session, = manager.issue(eligible_user)
      expires = session.expires_at
      base = session.last_seen_at
      expect(session.touch_activity(configuration, now: base + 20)).to eq(0)
      expect(session.touch_activity(configuration, now: base + 70)).to eq(1)
      expect(session.touch_activity(configuration, now: base + 65)).to eq(0)
      expect(session.reload).to have_attributes(last_seen_at: base + 70, expires_at: expires)
    end
  end

  it "revoga seletivamente, em conjunto e de forma idempotente" do
    user = eligible_user
    first, token, = manager.issue(user)
    second, other, = manager.issue(user)
    third, external_token, = manager.issue(eligible_user)
    expect(first.revoke).to eq(1)
    expect(first.revoke).to eq(0)
    expect(first.touch_activity(configuration, now: Time.current + 70)).to eq(0)
    expect(manager.resolve(token)).to be_nil
    expect(manager.resolve(other)).to eq(second)
    expect(UserSession.revoke_all(user)).to eq(1)
    expect(UserSession.revoke_all(user)).to eq(0)
    expect(manager.resolve(other)).to be_nil
    expect(manager.resolve(external_token)).to eq(third)
  end

  it "rejeita dados irreconciliáveis diretamente nas constraints" do
    user = eligible_user
    session, = manager.issue(user)
    attributes = session.attributes.except("id")
    expect { UserSession.transaction(requires_new: true) { UserSession.insert_all!([ attributes ]) } }
      .to raise_error(ActiveRecord::RecordNotUnique)
    expect { UserSession.transaction(requires_new: true) { session.update_columns(revoked_at: session.authenticated_at - 1) } }
      .to raise_error(ActiveRecord::StatementInvalid)
    admin = AdminUser.create!(name: "Admin sintético", email: "admin@example.invalid")
    admin_attributes = attributes.except("user_id").merge("admin_user_id" => admin.id)
    expect { AdminSession.transaction(requires_new: true) { AdminSession.insert_all!([ admin_attributes ]) } }
      .to raise_error(ActiveRecord::NotNullViolation)
    expect { User.transaction(requires_new: true) { user.update_columns(password_digest: "segredo-em-texto") } }
      .to raise_error(ActiveRecord::StatementInvalid)
  end

  it "limpa apenas registros técnicos que já ultrapassaram a retenção" do
    now = Time.current
    user = eligible_user
    active, = manager.issue(user)
    expired = nil
    revoked = nil
    recent = nil
    travel_to(now - 9.days) do
      expired, = manager.issue(user)
      revoked, = manager.issue(user)
      revoked.revoke
    end
    travel_to(now - 2.days) { recent, = manager.issue(user) }
    limiter = Authentication::RateLimiter.new(configuration)
    limiter.reserve(ip: "192.0.2.10", email: "teste@example.invalid", now: now - 2.days)
    limiter.reserve(ip: "192.0.2.10", email: "teste@example.invalid", now: now)

    expect { AuthenticationCleanupJob.perform_now }.to change(UserSession, :count).by(-2)
      .and change(AuthenticationRateLimit, :count).by(-2)
    expect(UserSession.exists?(id: [ expired.id, revoked.id ])).to be false
    expect(UserSession.where(id: [ active.id, recent.id ]).count).to eq(2)
    expect(AuthenticationRateLimit.count).to eq(2)
    expect { AuthenticationCleanupJob.perform_now }.not_to change(UserSession, :count)
    expect(user.reload).to be_persisted
  end
end
