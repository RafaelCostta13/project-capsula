require Rails.root.join("spec/support/authentication_data")
include AuthenticationData

abort "Use o banco TEST isolado e vazio" unless Rails.env.test? && [ User, Capsule, Deposit, DepositVideo ].none?(&:exists?) &&
  !SolidQueue::Job.where(finished_at: nil).exists?

owner = eligible_user
other = eligible_user
author = AdminUser.create!(name: "Autor sintético RF018", email: "#{SecureRandom.hex(8)}@example.invalid")
capsule = Capsule.create!(name: "Cápsula sintética RF018", created_by_admin: author, description: "Texto",
  opening_date: Capsule.today + 4, price_cents: 100, currency: "BRL")
cover = CapsuleCover.create!(capsule:, width: 1, height: 1)
capsule.update!(cover:, state: "published")
CapsulePublication.create!(capsule:, currency: capsule.currency, published_at: Time.current)
puts({ owner: owner.user_emails.first.email, other: other.user_emails.first.email,
  password: AuthenticationData::PASSWORD, capsule_id: capsule.id }.to_json)
