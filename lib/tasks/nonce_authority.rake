namespace :db do
  desc "Aplica migrations na autoridade PostgreSQL independente de DEV/TEST"
  task nonce_migrate: :environment do
    configuration = CapsuleCryptography::NonceConnection.new("migrate")
    options = configuration.options
    ActiveRecord::Base.establish_connection(adapter: "postgresql", host: options.fetch(:host), port: options.fetch(:port),
      database: options.fetch(:dbname), username: options.fetch(:user), password: options.fetch(:password), connect_timeout: 2)
    ApiProfile.database_role!("capsule_nonce_migrate")
    pool = ActiveRecord::Base.connection_pool
    ActiveRecord::MigrationContext.new([ Rails.root.join("db/nonces_migrate").to_s ], pool.schema_migration, pool.internal_metadata).migrate
  end
end
