class CreateDeposits < ActiveRecord::Migration[8.1]
  def up
    create_table :deposits, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, index: false, foreign_key: { on_delete: :restrict }
      t.references :capsule, type: :uuid, null: false, foreign_key: { on_delete: :restrict }
      t.string :title, limit: 150
      t.string :status, null: false, default: "draft"
      t.timestamps
      t.index %i[user_id created_at id]
      t.index %i[user_id capsule_id created_at id]
      t.check_constraint "status = 'draft'", name: "deposit_draft_status"
      t.check_constraint "uuid_extract_version(id) IS NOT DISTINCT FROM 4", name: "deposit_uuid_v4"
    end

    # FOR SHARE conflicts with capsule updates and permits simultaneous deposit creations.
    execute <<~SQL
      CREATE FUNCTION public.lock_capsule_for_deposit(uuid) RETURNS date
      LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp
      AS $$
        SELECT opening_date FROM public.capsules
        WHERE id = $1 AND state = 'published'
        FOR SHARE
      $$;
      REVOKE ALL ON FUNCTION public.lock_capsule_for_deposit(uuid) FROM PUBLIC;

      CREATE FUNCTION public.capsule_has_deposit_commitments(uuid) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp
      AS $$
        SELECT EXISTS (
          SELECT 1 FROM public.deposits WHERE capsule_id = $1 AND status <> 'draft'
        )
      $$;
      REVOKE ALL ON FUNCTION public.capsule_has_deposit_commitments(uuid) FROM PUBLIC;
    SQL
  end

  def down
    # A code rollback can keep the additive schema. Preserve deposits if any exist.
    execute "LOCK TABLE public.deposits IN ACCESS EXCLUSIVE MODE"
    if select_value("SELECT EXISTS (SELECT 1 FROM public.deposits)")
      raise ActiveRecord::IrreversibleMigration, "Preserve os depósitos existentes antes de remover o schema"
    end

    execute "DROP FUNCTION public.capsule_has_deposit_commitments(uuid)"
    execute "DROP FUNCTION public.lock_capsule_for_deposit(uuid)"
    drop_table :deposits
  end
end
