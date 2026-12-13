class CreateInitialDomainTables < ActiveRecord::Migration[8.1]
  UUID_V4 = "uuid_extract_version(id) IS NOT DISTINCT FROM 4"
  NAME_PRESENT = "name ~ '[^[:space:]]'"
  EMAIL_ATOM = "[a-z0-9!#$%&'*+/=?^_`{|}~-]+"
  DOMAIN_LABEL = "[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?"
  EMAIL_FORMAT = <<~SQL.squish.freeze
    email COLLATE "C" ~ $address$^#{EMAIL_ATOM}([.]#{EMAIL_ATOM})*@#{DOMAIN_LABEL}([.]#{DOMAIN_LABEL})+$$address$
    AND strpos(email, '@') <= 65
  SQL

  def change
    create_table :users, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.string :name, limit: 150, null: false
      t.datetime :adult_declared_at
      t.timestamps

      t.check_constraint UUID_V4, name: "users_id_uuid_v4"
      t.check_constraint NAME_PRESENT, name: "users_name_nonblank"
    end

    create_table :user_emails, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.string :email, limit: 254, null: false
      t.datetime :verified_at
      t.timestamps

      t.index :email, unique: true
      t.check_constraint UUID_V4, name: "user_emails_id_uuid_v4"
      t.check_constraint EMAIL_FORMAT, name: "user_emails_email_format"
    end

    create_table :user_phones, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :restrict }, index: { unique: true }
      t.string :phone_number, limit: 16, null: false
      t.datetime :verified_at
      t.timestamps

      t.check_constraint UUID_V4, name: "user_phones_id_uuid_v4"
      t.check_constraint "phone_number COLLATE \"C\" ~ '^[+][1-9][0-9]{1,14}$'", name: "user_phones_e164_format"
    end

    create_table :admin_users, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.string :name, limit: 150, null: false
      t.string :email, limit: 254, null: false
      t.timestamps

      t.index :email, unique: true
      t.check_constraint UUID_V4, name: "admin_users_id_uuid_v4"
      t.check_constraint NAME_PRESENT, name: "admin_users_name_nonblank"
      t.check_constraint EMAIL_FORMAT, name: "admin_users_email_format"
    end

    create_table :capsules, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :created_by_admin, type: :uuid, null: false,
        foreign_key: { to_table: :admin_users, on_delete: :restrict }
      t.string :name, limit: 150, null: false
      t.text :description
      t.date :opening_date
      t.timestamps

      t.check_constraint UUID_V4, name: "capsules_id_uuid_v4"
      t.check_constraint NAME_PRESENT, name: "capsules_name_nonblank"
      t.check_constraint "description !~ '</?[A-Za-z]|<[!?]'", name: "capsules_description_plain_text"
    end
  end
end
