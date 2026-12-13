require "rails_helper"
require "timeout"

RSpec.describe "Concorrência entre depósitos e administração", type: :model do
  self.use_transactional_tests = false

  %w[suspended draft opening_date].each do |change|
    it "reavalia a elegibilidade após a alteração concorrente de #{change}" do
      author = AdminUser.create!(name: "Autor sintético", email: "#{SecureRandom.hex(8)}@example.invalid")
      user = User.create!(name: "Titular sintético")
      capsule = Capsule.create!(name: "Cápsula sintética", created_by_admin: author, description: "Texto",
        opening_date: Capsule.today + 4, price_cents: 100, currency: "BRL")
      cover = CapsuleCover.create!(capsule:, width: 1, height: 1)
      capsule.update!(cover:, state: "published")
      connected = Queue.new
      creator = nil

      Timeout.timeout(10) do
        capsule.with_lock do
          if change == "opening_date"
            # Simulate a committed date change followed by the civil cutoff for the waiting request.
            capsule.update!(opening_date: Capsule.today + 2)
            allow(Capsule).to receive(:today).and_return(capsule.opening_date - 1)
          else
            capsule.update!(state: change)
          end
          creator = Thread.new do
            Deposit.with_connection do |db|
              connected << db.raw_connection.backend_pid
              Deposit.start!(user:, capsule_id: capsule.id, title: nil)
            end
          rescue ActiveRecord::RecordNotFound, Deposit::CapsuleUnavailable => error
            error.class
          end
          pid = connected.pop
          Capsule.with_connection do |db|
            sleep 0.01 until db.select_value("SELECT cardinality(pg_blocking_pids(#{pid}))") == 1
          end
        end
        expected = change == "opening_date" ? Deposit::CapsuleUnavailable : ActiveRecord::RecordNotFound
        expect(creator.value).to eq(expected)
      end
      expect(Deposit.where(capsule:)).to be_empty
    ensure
      creator&.kill&.join
      if capsule
        Deposit.where(capsule:).delete_all
        capsule.reload.update!(state: "draft", cover: nil)
        cover&.destroy!
        capsule.destroy!
      end
      user&.reload&.destroy!
      author&.reload&.destroy!
    end
  end
end
