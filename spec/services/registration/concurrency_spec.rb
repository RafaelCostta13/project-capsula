require "rails_helper"
require "timeout"
require_relative "../../support/authentication_data"

RSpec.describe "Concorrência de cadastro PostgreSQL", type: :model do
  include AuthenticationData
  self.use_transactional_tests = false

  let(:configuration) { Authentication::Configuration.new(env: authentication_environment) }
  let(:tag) { SecureRandom.hex(8) }
  let(:account_name) { "Cadastro sintético #{tag}" }
  let(:email) { "#{tag}@example.invalid" }
  let(:other_email) { "#{tag}+alt@example.invalid" }
  let(:data) { { name: account_name, password: AuthenticationData::PASSWORD, emails: [ email, other_email ], whatsapp: "+12025550101" } }

  def run_concurrently(*operations)
    ready = Queue.new
    start = Queue.new
    writers = operations.map do |operation|
      Thread.new do
        User.connection_pool.with_connection do |db|
          ready << db.select_value("SELECT pg_backend_pid()")
          start.pop
          operation.call
        rescue Registration::Flow::Conflict, ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
          :conflict
        end
      end
    end
    Timeout.timeout(15) do
      expect(writers.map { ready.pop }.uniq.size).to eq(2)
      writers.each { start << true }
      writers.map(&:value)
    end
  ensure
    writers&.each { |writer| writer.kill.join }
  end

  after do
    users = User.where(name: account_name)
    [ RegistrationSession, UserEmail, UserPhone ].each { |model| model.where(user_id: users.select(:id)).delete_all }
    users.delete_all
  end

  it "confirma um cadastro concorrente e reverte a identidade perdedora" do
    first = data
    second = data.merge(emails: [ "#{tag}+different@example.invalid", email.upcase ])
    config = configuration
    result = run_concurrently(
      -> { Registration::Flow.new(config).create(**first); :created },
      -> { Registration::Flow.new(config).create(**second); :created }
    )
    expect(result).to contain_exactly(:created, :conflict)
    owner = User.where(name: account_name).sole
    expect(owner.user_emails.count).to eq(2)
    expect(UserEmail.where(email: email).count).to eq(1)
    expect(owner.registration_sessions.count).to eq(1)
    expect(owner.user_phone).to be_present
  end

  it "serializa duas alterações e mantém uma sessão ativa e o contato verificado" do
    config = configuration
    flow = Registration::Flow.new(config)
    _, session, token, = flow.create(**data)
    session.user.user_emails.find_by!(email: email).update!(verified_at: Time.current)
    owner_id = session.user_id
    id = session.id
    password, preserved, prefix = [ data[:password], email, tag ]
    operations = %w[first second].map do |suffix|
      lambda do
        Registration::Flow.new(config).update_contacts(RegistrationSession.find(id),
          version: 0, password: password, emails: [ preserved, "#{prefix}+#{suffix}@example.invalid" ])
        :updated
      end
    end
    expect(run_concurrently(*operations)).to contain_exactly(:updated, :conflict)
    user = User.find(owner_id)
    expect(user.registration_version).to eq(1)
    expect(user.user_emails.count).to eq(2)
    expect(user.user_emails.find_by!(email: email).verified_at).to be_present
    expect(UserPhone.where(user: user).count).to eq(1)
    expect(user.registration_sessions.where(revoked_at: nil).count).to eq(1)
    expect(flow.resolve(token)).to be_nil
    expect(session.touch_activity(config, now: Time.current + 70)).to eq(0)
  end
end
