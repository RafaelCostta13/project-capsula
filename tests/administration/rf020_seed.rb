synthetic_name = "Publicador sintético"
abort "Use um banco DEV descartável" unless Rails.env.development? && Capsule.none? &&
  AdminUser.where.not(name: synthetic_name).none?

password = SecureRandom.hex(24)
actors = AdminUser.transaction do
  Array.new(2) do
    admin = AdminUser.create!(name: synthetic_name, email: "#{SecureRandom.hex(8)}@example.invalid",
      password:, role: "capsule_publisher", status: "enabled")
    secret = Mfa::Totp.generate
    id = SecureRandom.uuid
    AdminMfaCredential.create!(id:, admin_user: admin, last_totp_step: (Time.current.to_i / 30 - 2) * 30,
      secret_ciphertext: Administration::Factors.encrypt(secret, admin_id: admin.id, id:, purpose: "active"))
    { email: admin.email, password:, totp_secret: secret }
  end
end
puts JSON.generate(actors:)
