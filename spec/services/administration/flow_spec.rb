require "rails_helper"
require_relative "../../support/administration_data"

RSpec.describe Administration::Flow, type: :model do
  include AdministrationData

  before { stub_administration }

  it "reverte consumo e sessão se a auditoria obrigatória não puder ser escrita" do
    admin, credential, secret = enabled_admin
    flow = admin_flow
    initial = credential.last_totp_step
    context = flow.login(email: admin.email, password: AdministrationData::NEW_PASSWORD, ip: "127.0.0.1").record
    allow(AdminAuditEvent).to receive(:create!).and_wrap_original do |original, **attributes|
      if attributes[:action] == "authenticated"
        raise ActiveRecord::StatementInvalid, "falha sintética"
      end

      original.call(**attributes)
    end
    expect {
      flow.complete_signin(context, totp: totp_for(secret), recovery_code: nil, ip: "127.0.0.1")
    }.to raise_error(ActiveRecord::StatementInvalid)
    expect(credential.reload.last_totp_step).to eq(initial)
    expect(context.reload.consumed_at).to be_nil
    expect(AdminSession.count).to eq(0)
  end
end
