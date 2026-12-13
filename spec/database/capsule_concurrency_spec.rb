require "rails_helper"
require "timeout"

RSpec.describe "Concorrência de cápsulas no PostgreSQL", type: :model do
  self.use_transactional_tests = false

  it "arbitra dois escritores que carregaram a mesma versão em conexões independentes" do
    admin = AdminUser.create!(name: "Responsável sintético", email: "#{SecureRandom.hex(8)}@example.invalid")
    capsule = Capsule.create!(name: "Rascunho", created_by_admin: admin)
    loaded = Queue.new
    start = Queue.new
    threads = %w[Primeira Segunda].map do |name|
      Thread.new do
        Capsule.connection_pool.with_connection do |db|
          copy = Capsule.find(capsule.id)
          loaded << [ db.select_value("SELECT pg_backend_pid()"), copy.lock_version ]
          start.pop
          copy.update!(name:)
          :success
        rescue ActiveRecord::StaleObjectError
          :stale
        end
      end
    end
    Timeout.timeout(15) do
      connections = 2.times.map { loaded.pop }
      expect(connections.map(&:first).uniq.size).to eq(2)
      expect(connections.map(&:last)).to eq([ 0, 0 ])
      2.times { start << true }
      expect(threads.map(&:value)).to contain_exactly(:success, :stale)
    end
    expect(capsule.reload.lock_version).to eq(1)
    expect(%w[Primeira Segunda]).to include(capsule.name)
  ensure
    threads&.each { |thread| thread.kill.join }
    capsule&.reload&.destroy!
    admin&.reload&.destroy!
  end
end
