require "rails_helper"

RSpec.describe "Constraints PostgreSQL do domínio", type: :model do
  let(:user) { User.create!(name: "Pessoa Sintética") }
  let(:admin) { AdminUser.create!(name: "Admin Sintético", email: "admin@example.invalid") }

  def database_rejects(error, &operation)
    expect { ApplicationRecord.transaction(requires_new: true, &operation) }.to raise_error(error)
  end

  def check_rejects(name, &operation)
    expect { ApplicationRecord.transaction(requires_new: true, &operation) }
      .to raise_error(ActiveRecord::StatementInvalid) { |error|
        expect(error.cause).to be_a(PG::CheckViolation)
        expect(error.cause.result.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)).to eq(name)
      }
  end

  it "tipa os relacionamentos como UUID e usa foreign keys restritivas" do
    ApplicationRecord.connection_pool.with_connection do |db|
      { user_emails: :user_id, user_phones: :user_id, capsules: :created_by_admin_id }.each do |table, column|
        foreign_key = db.foreign_keys(table).find { |key| key.column == column.to_s }
        expect(foreign_key).to have_attributes(to_table: table == :capsules ? "admin_users" : "users", on_delete: :restrict)
        expect(db.columns(table).find { |item| item.name == column.to_s }.type).to eq(:uuid)
      end
    end
  end

  it "rejeita órfãos e exclusões de pais mesmo fora dos callbacks" do
    unknown = SecureRandom.uuid
    database_rejects(ActiveRecord::InvalidForeignKey) { UserEmail.insert_all!([ { user_id: unknown, email: "orphan@example.invalid" } ]) }
    database_rejects(ActiveRecord::InvalidForeignKey) { UserPhone.insert_all!([ { user_id: unknown, phone_number: "+12025550101" } ]) }
    database_rejects(ActiveRecord::InvalidForeignKey) { Capsule.insert_all!([ { created_by_admin_id: unknown, name: "Órfã" } ]) }

    email = UserEmail.create!(user: user, email: "preservado@example.invalid")
    phone = UserPhone.create!(user: user, phone_number: "+12025550101")
    capsule = Capsule.create!(created_by_admin: admin, name: "Preservada")
    database_rejects(ActiveRecord::InvalidForeignKey) { User.where(id: user.id).delete_all }
    database_rejects(ActiveRecord::InvalidForeignKey) { AdminUser.where(id: admin.id).delete_all }

    expect(email.reload.user).to eq(user)
    expect(phone.reload.user).to eq(user)
    expect(capsule.reload.created_by_admin).to eq(admin)
  end

  it "rejeita nulos, branco, UUID de versão incorreta e descrição com marcação" do
    admin_id = admin.id
    database_rejects(ActiveRecord::NotNullViolation) { User.insert_all!([ { name: nil } ]) }
    check_rejects("users_name_nonblank") { User.insert_all!([ { name: "\t \n" } ]) }
    database_rejects(ActiveRecord::ValueTooLong) { User.insert_all!([ { name: "x" * 151 } ]) }
    check_rejects("capsules_id_uuid_v4") do
      Capsule.insert_all!([ { id: "11111111-1111-1111-8111-111111111111", created_by_admin_id: admin_id, name: "Inválida" } ])
    end
    check_rejects("users_id_uuid_v4") do
      User.insert_all!([ { id: "11111111-1111-4111-1111-111111111111", name: "Variante inválida" } ])
    end
    check_rejects("capsules_description_plain_text") do
      Capsule.insert_all!([ { created_by_admin_id: admin_id, name: "Inválida", description: "<img src=x>" } ])
    end
  end

  it "protege unicidade em ambos os domínios e cardinalidade do telefone" do
    UserEmail.insert_all!([ { user_id: user.id, email: "reservado@example.invalid" } ])
    database_rejects(ActiveRecord::RecordNotUnique) { UserEmail.insert_all!([ { user_id: user.id, email: " RESERVADO@example.invalid " } ]) }
    email = admin.email
    database_rejects(ActiveRecord::RecordNotUnique) { AdminUser.insert_all!([ { name: "Outro", email: email } ]) }
    UserPhone.insert_all!([ { user_id: user.id, phone_number: "+12025550101" } ])
    database_rejects(ActiveRecord::RecordNotUnique) { UserPhone.insert_all!([ { user_id: user.id, phone_number: "+12025550102" } ]) }
  end

  it "exige forma canônica mesmo com SQL direto e rejeita telefone malformado" do
    owner = user.id
    ApplicationRecord.connection_pool.with_connection do |db|
      check_rejects("user_emails_email_format") do
        db.execute(<<~SQL)
          INSERT INTO user_emails (user_id, email, created_at, updated_at)
          VALUES (#{db.quote(owner)}, ' MAIUSCULO@example.invalid ', now(), now())
        SQL
      end
    end
    check_rejects("user_emails_email_format") { UserEmail.insert_all!([ { user_id: owner, email: "inválido@example.invalid" } ]) }
    check_rejects("user_emails_email_format") { UserEmail.insert_all!([ { user_id: owner, email: "canonical@example.invalid#" } ]) }
    check_rejects("user_phones_e164_format") { UserPhone.insert_all!([ { user_id: owner, phone_number: "+01234" } ]) }
  end

  it "aplica as invariantes de rascunho, moeda, preço e versão em escritas SQL" do
    fields = { created_by_admin_id: admin.id, name: "SQL sintética" }
    {
      "capsules_price_cents_valid" => [ { price_cents: 0, currency: "BRL" }, { price_cents: 1 } ],
      "capsules_currency_brl" => [ { currency: "USD" } ],
      "capsules_publication_state" => [ { state: "published" }, { state: "opened" } ],
      "capsules_lock_version_nonnegative" => [ { lock_version: -1 } ]
    }.each do |constraint, inputs|
      inputs.each do |input|
        check_rejects(constraint) { Capsule.insert_all!([ fields.merge(input) ]) }
      end
    end
  end

  it "impede associação de capa de outra cápsula e alteração da moeda publicada por SQL" do
    original = Capsule.create!(name: "Original", created_by_admin: admin, currency: "BRL")
    another = Capsule.create!(name: "Outra", created_by_admin: admin)
    cover = CapsuleCover.create!(capsule: original, width: 1, height: 1)
    database_rejects(ActiveRecord::InvalidForeignKey) { another.update_columns(cover_id: cover.id) }

    CapsulePublication.create!(capsule_id: original.id, currency: original.currency, published_at: Time.current)
    database_rejects(ActiveRecord::InvalidForeignKey) { original.update_columns(currency: nil) }
  end

  it "limita as colunas dos domínios e filtra dados pessoais" do
    expect(User.column_names).to contain_exactly("id", "name", "adult_declared_at", "password_digest", "created_at", "updated_at",
      "registration_status", "registration_started_at", "registration_completed_at", "registration_version")
    expect(AdminUser.column_names).to contain_exactly("id", "name", "email", "password_digest", "created_at", "updated_at", "status", "role",
      "provisioning_digest", "provisioning_expires_at", "disabled_at")
    expect(Capsule.column_names).to contain_exactly("id", "created_by_admin_id", "name", "description", "opening_date",
      "created_at", "updated_at", "price_cents", "currency", "state", "lock_version", "cover_id")
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    fields = %w[name email phone_number adult_declared_at]
    expect(filter.filter(fields.index_with("sintético"))).to eq(fields.index_with("[FILTERED]"))
  end
end
