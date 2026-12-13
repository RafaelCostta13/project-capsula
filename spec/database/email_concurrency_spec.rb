require "rails_helper"
require "timeout"

RSpec.describe "Reserva concorrente de e-mail" do
  self.use_transactional_tests = false

  it "reserva só uma vez o mesmo endereço em duas conexões independentes" do
    email = "race-#{SecureRandom.hex(8)}@example.invalid"
    users = Array.new(2) { User.create!(name: "Pessoa Sintética") }
    owners = users.map(&:id)
    waiting = Queue.new
    start = Queue.new
    writers = owners.zip([ email, " #{email.upcase} " ]).map do |owner, address|
      Thread.new do
        UserEmail.connection_pool.with_connection do |connection|
          waiting << connection.select_value("SELECT pg_backend_pid()")
          start.pop
          UserEmail.insert_all!([ { user_id: owner, email: address } ])
          :persisted
        rescue ActiveRecord::RecordNotUnique
          :conflict
        end
      end
    end

    Timeout.timeout(15) do
      pids = writers.map { waiting.pop }
      expect(pids.uniq.size).to eq(2)
      writers.each { start << true }
      expect(writers.map(&:value)).to contain_exactly(:persisted, :conflict)
    end
    expect(UserEmail.where(email: email).count).to eq(1)
  ensure
    writers&.each { |writer| writer.kill.join }
    if owners
      UserEmail.where(user_id: owners).delete_all
      User.where(id: owners).delete_all
    end
  end
end
