require "rails_helper"
require_relative "../../support/authentication_data"

RSpec.describe Registration::Flow, type: :model do
  include AuthenticationData
  include ActiveSupport::Testing::TimeHelpers

  let(:configuration) { Authentication::Configuration.new(env: authentication_environment) }
  subject(:flow) { described_class.new(configuration) }
  let(:data) do
    { name: "Cliente Sintético", password: AuthenticationData::PASSWORD,
      emails: %w[a@example.invalid b@example.invalid], whatsapp: "+12025550101" }
  end

  [ User, UserEmail, UserPhone, RegistrationSession ].each do |model|
    it "reverte a criação inteira quando a persistência de #{model} falha" do
      fail_write = lambda do |record|
        if model != UserEmail || record.email == "b@example.invalid"
          raise ActiveRecord::StatementInvalid, "falha sintética"
        end
      end
      model.set_callback(:create, :before, fail_write)
      expect { flow.create(**data) }.to raise_error(ActiveRecord::StatementInvalid)
      expect([ User, UserEmail, UserPhone, RegistrationSession ].map(&:count)).to eq([ 0, 0, 0, 0 ])
    ensure
      model.skip_callback(:create, :before, fail_write)
    end
  end

  it "reverte contatos, versão e revogação quando a rotação falha" do
    profile, session, token, = flow.create(**data)
    user = User.find(profile.dig(:registration, :user_id))
    allow(RegistrationSession).to receive(:revoke_all).and_wrap_original do |method, *arguments|
      method.call(*arguments)
      raise ActiveRecord::StatementInvalid, "falha sintética"
    end

    expect {
      flow.update_contacts(session, version: 0, password: data[:password],
        emails: %w[b@example.invalid c@example.invalid], whatsapp: "+12025550102")
    }.to raise_error(ActiveRecord::StatementInvalid)
    expect(user.reload.registration_version).to eq(0)
    expect(user.user_emails.pluck(:email)).to contain_exactly(*data[:emails])
    expect(user.user_phone.phone_number).to eq(data[:whatsapp])
    expect(flow.resolve(token)).to eq(session)
    expect(session.reload.revoked_at).to be_nil
  end

  it "expira por prazo absoluto e mantém a atualização de atividade monotônica" do
    token = nil
    travel_to(Time.utc(2026, 12, 11)) do
      _, session, token, = flow.create(**data)
      original = session.last_seen_at
      expect(flow.resolve(token)).to eq(session)
      expect(session.touch_activity(configuration, now: original + 90)).to eq(1)
      expect(session.touch_activity(configuration, now: original + 80)).to eq(0)
      expect(session.reload.last_seen_at).to eq(original + 90)
      session.update_columns(last_seen_at: session.expires_at - 1)
      expect(session.touch_activity(configuration, now: session.expires_at)).to eq(0)
    end
    travel_to(RegistrationSession.sole.expires_at) { expect(flow.resolve(token)).to be_nil }
  end

  it "rejeita token após inatividade e limpa somente sessões depois da retenção" do
    old = nil
    travel_to(Time.current - 9.days) { _, old, = flow.create(**data) }
    _, active, token, = flow.create(**data.merge(emails: %w[novo1@example.invalid novo2@example.invalid]))
    travel_to(active.last_seen_at + configuration.idle_timeout + 1) { expect(flow.resolve(token)).to be_nil }

    expect { AuthenticationCleanupJob.perform_now }.to change(RegistrationSession, :count).by(-1)
    expect(RegistrationSession.exists?(old.id)).to be false
    expect(RegistrationSession.exists?(active.id)).to be true
    expect(old.user.reload.user_emails.count).to eq(2)
  end
end
