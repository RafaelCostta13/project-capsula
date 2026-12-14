class CreateCapsuleKeyParameters < ActiveRecord::Migration[8.1]
  def up
    create_table :capsule_key_parameters, id: :uuid do |t|
      t.references :capsule, type: :uuid, null: false, index: false,
        foreign_key: { on_delete: :restrict, on_update: :restrict }
      t.text :environment, null: false
      t.text :master_id, null: false
      t.binary :salt, null: false
      t.integer :crypto_version, null: false
      t.integer :key_generation, null: false
      t.datetime :created_at, null: false

      t.index %i[capsule_id key_generation], unique: true
      t.index :salt, unique: true
      t.check_constraint "octet_length(salt) = 32", name: "capsule_parameters_salt_length"
      t.check_constraint "environment IN ('DEV', 'STAGING', 'PROD')", name: "capsule_parameters_environment"
      t.check_constraint "octet_length(master_id) BETWEEN 1 AND 256", name: "capsule_parameters_master_id_length"
      t.check_constraint "crypto_version = 1 AND key_generation = 1", name: "capsule_parameters_v1"
    end

    execute <<~SQL
      CREATE FUNCTION public.reject_capsule_identity_change() RETURNS trigger
      LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
      BEGIN
        RAISE EXCEPTION 'Capsule cryptographic identity is immutable' USING ERRCODE = '23000';
      END;
      $$;
      REVOKE ALL ON FUNCTION public.reject_capsule_identity_change() FROM PUBLIC;

      CREATE TRIGGER protect_capsule_uuid AFTER UPDATE ON public.capsules
        FOR EACH ROW WHEN (OLD.id IS DISTINCT FROM NEW.id)
        EXECUTE FUNCTION public.reject_capsule_identity_change();
      CREATE TRIGGER protect_capsule_parameters BEFORE UPDATE OR DELETE OR TRUNCATE ON public.capsule_key_parameters
        FOR EACH STATEMENT EXECUTE FUNCTION public.reject_capsule_identity_change();

      CREATE FUNCTION public.capsule_has_crypto_history(uuid) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
        SELECT EXISTS (
          SELECT 1 FROM public.admin_audit_events
          WHERE resource_kind = 'capsule' AND resource_id = $1 AND outcome = 'success'
            AND action IN ('capsule_parameters_created', 'capsule_parameters_backfilled', 'capsule_parameters_exported')
        )
      $$;
      REVOKE ALL ON FUNCTION public.capsule_has_crypto_history(uuid) FROM PUBLIC;
    SQL
  end

  def down
    execute "LOCK TABLE public.capsule_key_parameters IN ACCESS EXCLUSIVE MODE"
    if select_value("SELECT EXISTS (SELECT 1 FROM public.capsule_key_parameters)")
      raise ActiveRecord::IrreversibleMigration, "Preserve os parâmetros criptográficos históricos"
    end

    drop_table :capsule_key_parameters
    execute "DROP TRIGGER protect_capsule_uuid ON public.capsules"
    execute "DROP FUNCTION public.reject_capsule_identity_change()"
    execute "DROP FUNCTION public.capsule_has_crypto_history(uuid)"
  end
end
