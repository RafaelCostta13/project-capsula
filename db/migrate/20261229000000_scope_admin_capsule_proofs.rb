class ScopeAdminCapsuleProofs < ActiveRecord::Migration[8.1]
  ACCOUNT = %w[password_change authenticator renew_codes].freeze
  LIFECYCLE = %w[capsule_publish capsule_suspend capsule_resume capsule_unpublish].freeze
  SCOPED = %w[capsule_update capsule_cover_replace capsule_cover_remove capsule_params_backfill].freeze
  UNSCOPED = %w[capsule_create].freeze
  LEGACY = [ *LIFECYCLE, "capsule_terms_update" ].freeze
  CUSTODY = "capsule_key_provision"

  def up
    execute "LOCK TABLE public.admin_sessions, public.admin_auth_contexts IN ACCESS EXCLUSIVE MODE"
    # The former idle cutoff may differ across deployments. Require fresh MFA at cutover.
    execute <<~SQL
      UPDATE public.admin_sessions SET revoked_at = GREATEST(CURRENT_TIMESTAMP, authenticated_at)
      WHERE revoked_at IS NULL
    SQL
    execute <<~SQL
      UPDATE public.admin_auth_contexts SET revoked_at = GREATEST(CURRENT_TIMESTAMP, created_at)
      WHERE purpose IN (#{quoted(LEGACY)}) AND revoked_at IS NULL AND consumed_at IS NULL
    SQL
    replace_constraint(expanded: true)
  end

  def down
    execute "LOCK TABLE public.admin_auth_contexts IN ACCESS EXCLUSIVE MODE"
    if select_value(<<~SQL)
      SELECT EXISTS (
        SELECT 1 FROM public.admin_auth_contexts
        WHERE purpose IN (#{quoted(SCOPED + UNSCOPED)})
           OR (purpose IN (#{quoted(LIFECYCLE)}) AND capsule_uuid IS NOT NULL)
      )
    SQL
      raise ActiveRecord::IrreversibleMigration, "Aguarde a limpeza dos contextos emitidos pelo RF026"
    end

    replace_constraint(expanded: false)
  end

  private

  def quoted(purposes)
    purposes.map { |purpose| quote(purpose) }.join(", ")
  end

  def replace_constraint(expanded:)
    purposes = [ *ACCOUNT, *LEGACY, CUSTODY ]
    purposes += SCOPED + UNSCOPED if expanded
    resource = if expanded
      <<~SQL.squish
        CASE
          WHEN purpose IN (#{quoted([ CUSTODY, *SCOPED ])}) THEN uuid_extract_version(capsule_uuid) IS NOT DISTINCT FROM 4
          WHEN purpose IN (#{quoted(LIFECYCLE)}) THEN uuid_extract_version(capsule_uuid) IS NOT DISTINCT FROM 4
            OR (capsule_uuid IS NULL AND (revoked_at IS NOT NULL OR consumed_at IS NOT NULL))
          WHEN purpose = 'capsule_terms_update' THEN capsule_uuid IS NULL AND (revoked_at IS NOT NULL OR consumed_at IS NOT NULL)
          ELSE capsule_uuid IS NULL
        END
      SQL
    else
      "CASE WHEN purpose = '#{CUSTODY}' THEN uuid_extract_version(capsule_uuid) IS NOT DISTINCT FROM 4 ELSE capsule_uuid IS NULL END"
    end

    remove_check_constraint :admin_auth_contexts, name: "admin_context_kind"
    add_check_constraint :admin_auth_contexts, <<~SQL.squish, name: "admin_context_kind"
      uuid_extract_version(id) IS NOT DISTINCT FROM 4 AND #{digest("primary_digest")} AND #{digest("token_digest")} AND (
        (stage IN ('onboarding','signin','repair') AND admin_session_id IS NULL AND purpose IS NULL AND
          #{digest("csrf_token_digest")} AND csrf_token_digest <> token_digest AND
          (stage = 'onboarding') = (credential_id IS NULL)) OR
        (stage IN ('proof','replace') AND admin_session_id IS NOT NULL AND credential_id IS NOT NULL AND
          csrf_token_digest IS NULL AND purpose IS NOT NULL AND purpose IN (#{quoted(purposes)}) AND
          (stage <> 'replace' OR purpose = 'authenticator'))
      ) AND (#{resource})
    SQL
  end

  def digest(column)
    "#{column} IS NOT NULL AND #{column} COLLATE \"C\" ~ '^[0-9a-f]{64}$'"
  end
end
