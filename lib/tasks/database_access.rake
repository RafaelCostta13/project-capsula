namespace :db do
  desc "Aplica a lista explícita de permissões operacionais depois das migrations"
  task operational_grants: :environment do
    ApiProfile.database_role!("capsule_migrate")
    ActiveRecord::Base.transaction do
      ActiveRecord::Base.connection.execute(Rails.root.join("db/operational-grants.sql").read)
    end
  end
end
