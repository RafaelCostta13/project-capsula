-- Migration principal. Reapply this allowlist after each schema change.
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage, capsule_integrity;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage, capsule_integrity;
REVOKE ALL ON ALL ROUTINES IN SCHEMA public FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage, capsule_integrity;
ALTER DEFAULT PRIVILEGES REVOKE ALL ON ROUTINES FROM PUBLIC;
ALTER DEFAULT PRIVILEGES REVOKE ALL ON TABLES FROM PUBLIC;
ALTER DEFAULT PRIVILEGES REVOKE ALL ON SEQUENCES FROM PUBLIC;

GRANT SELECT, INSERT, UPDATE ON
  users, user_phones, user_sessions, registration_sessions, authentication_rate_limits,
  contact_verification_challenges, password_recovery_requests, personal_recovery_codes,
  customer_mfa_credentials, customer_mfa_contexts, customer_mfa_recovery_codes
TO capsule_public;
GRANT SELECT, INSERT, UPDATE, DELETE ON user_emails TO capsule_public;
GRANT SELECT, INSERT ON password_recovery_notifications, customer_mfa_notifications TO capsule_public;

-- The HTTP producer enqueues immediate jobs. Worker owns queue execution and retention.
GRANT SELECT, INSERT, UPDATE ON solid_queue_jobs, solid_queue_ready_executions, solid_queue_scheduled_executions TO capsule_public;

GRANT SELECT ON users, user_emails, user_phones TO capsule_worker;
-- FOR UPDATE in delivery flows requires UPDATE permission on at least one column.
GRANT UPDATE (updated_at) ON users, user_emails, user_phones, user_sessions, registration_sessions TO capsule_worker;
GRANT UPDATE (revoked_at) ON password_recovery_requests TO capsule_worker;
GRANT SELECT, DELETE ON user_sessions, registration_sessions, authentication_rate_limits,
  password_recovery_requests, personal_recovery_codes, customer_mfa_recovery_codes TO capsule_worker;
GRANT SELECT, UPDATE, DELETE ON contact_verification_challenges, customer_mfa_contexts,
  password_recovery_notifications, customer_mfa_notifications TO capsule_worker;
GRANT SELECT, INSERT, UPDATE, DELETE ON
  solid_queue_jobs, solid_queue_ready_executions, solid_queue_scheduled_executions, solid_queue_batch_executions,
  solid_queue_batches, solid_queue_blocked_executions, solid_queue_claimed_executions, solid_queue_failed_executions,
  solid_queue_pauses, solid_queue_processes, solid_queue_recurring_executions, solid_queue_recurring_tasks,
  solid_queue_semaphores
TO capsule_worker;

DO $$
DECLARE
  mapping record;
  sequence_name text;
BEGIN
  FOR mapping IN
    SELECT who, table_name
    FROM (VALUES
      ('capsule_public', ARRAY['solid_queue_jobs','solid_queue_ready_executions','solid_queue_scheduled_executions']),
      ('capsule_worker', ARRAY['solid_queue_jobs','solid_queue_ready_executions','solid_queue_scheduled_executions',
        'solid_queue_batch_executions','solid_queue_batches','solid_queue_blocked_executions','solid_queue_claimed_executions',
        'solid_queue_failed_executions','solid_queue_pauses','solid_queue_processes','solid_queue_recurring_executions',
        'solid_queue_recurring_tasks','solid_queue_semaphores'])
    ) AS maps(who, tables)
    CROSS JOIN LATERAL unnest(tables) AS table_name
  LOOP
    sequence_name := pg_get_serial_sequence('public.' || mapping.table_name, 'id');
    IF sequence_name IS NOT NULL THEN
      EXECUTE format('GRANT USAGE ON SEQUENCE %s TO %I', sequence_name, mapping.who);
    END IF;
  END LOOP;
END $$;

GRANT SELECT ON admin_users TO capsule_admin, capsule_provision;
GRANT UPDATE (status, password_digest, provisioning_digest, provisioning_expires_at, updated_at) ON admin_users TO capsule_admin;
GRANT INSERT ON admin_users TO capsule_provision;
GRANT UPDATE (status, disabled_at, password_digest, provisioning_digest, provisioning_expires_at, updated_at) ON admin_users TO capsule_provision;
GRANT SELECT, INSERT, UPDATE ON admin_sessions, admin_auth_contexts, admin_mfa_credentials, admin_mfa_codes, admin_rate_limits TO capsule_admin;
GRANT SELECT, DELETE ON admin_sessions, admin_auth_contexts, admin_rate_limits TO capsule_provision;
GRANT UPDATE (revoked_at, updated_at) ON admin_sessions TO capsule_provision;
GRANT UPDATE (revoked_at, secret_ciphertext, proposed_password_digest) ON admin_auth_contexts TO capsule_provision;
GRANT INSERT, SELECT (id) ON admin_audit_events TO capsule_admin, capsule_provision;

GRANT SELECT ON capsules TO capsule_admin;
-- Active Record always includes lock_version when inserting a model with optimistic locking.
GRANT INSERT (created_by_admin_id, name, description, opening_date, price_cents, currency, lock_version, created_at, updated_at)
ON capsules TO capsule_admin;
GRANT UPDATE (name, description, opening_date, price_cents, currency, lock_version, updated_at, state, cover_id)
ON capsules TO capsule_admin;

GRANT SELECT, INSERT ON capsule_publications TO capsule_admin;
GRANT SELECT ON capsule_key_parameters TO capsule_admin;
GRANT INSERT (capsule_id, environment, master_id, salt, crypto_version, key_generation, created_at)
ON capsule_key_parameters TO capsule_admin;
GRANT EXECUTE ON FUNCTION public.capsule_has_crypto_history(uuid) TO capsule_admin;
GRANT SELECT ON capsule_covers TO capsule_admin;
GRANT INSERT (capsule_id, width, height, created_at, updated_at) ON capsule_covers TO capsule_admin;

GRANT SELECT ON public_capsules TO capsule_public;
GRANT SELECT ON deposits TO capsule_public;
GRANT INSERT (user_id, capsule_id, title, created_at, updated_at) ON deposits TO capsule_public;
GRANT UPDATE (title, updated_at) ON deposits TO capsule_public;
GRANT EXECUTE ON FUNCTION public.lock_capsule_for_deposit(uuid) TO capsule_public;
GRANT EXECUTE ON FUNCTION public.capsule_has_deposit_commitments(uuid) TO capsule_admin;
GRANT SELECT, DELETE ON deposit_videos TO capsule_public;
GRANT INSERT (id, deposit_id, storage_key, byte_size, content_type, status, uploaded_at, expires_at, created_at, updated_at)
ON deposit_videos TO capsule_public;
GRANT UPDATE (status, validation_error_code, validation_job_id, validation_requested_at, updated_at, original_storage_status, original_discarded_at)
ON deposit_videos TO capsule_public;
GRANT SELECT (job_id) ON solid_queue_failed_executions TO capsule_public;

GRANT SELECT (id, status, capsule_id) ON deposits TO capsule_worker;
GRANT EXECUTE ON FUNCTION public.lock_capsule_for_deposit(uuid) TO capsule_worker;
GRANT SELECT ON deposit_videos TO capsule_worker;
GRANT UPDATE (status, duration_ms, width, height, video_codec, audio_codec, frame_rate, container_format,
  validated_at, validation_started_at, validation_error_code, validation_job_id, updated_at,
  video_profile, compatibility_status, compatibility_error_code, content_sha256)
ON deposit_videos TO capsule_worker;

GRANT SELECT, DELETE ON deposit_video_processings TO capsule_public;
GRANT INSERT (id, deposit_video_id, video_profile, operation, status, processing_job_id,
  attempt_count, requested_at, started_at, completed_at, processing_error_code, created_at, updated_at)
ON deposit_video_processings TO capsule_public;
GRANT UPDATE (operation, status, processing_job_id, attempt_count, requested_at, started_at, completed_at,
  processing_error_code, updated_at) ON deposit_video_processings TO capsule_public;

GRANT SELECT ON deposit_video_processings TO capsule_worker;
GRANT UPDATE (status, attempt_count, started_at, completed_at, processing_error_code, updated_at,
  output_storage_key, output_byte_size, output_content_type, output_duration_ms, output_width, output_height,
  output_video_codec, output_audio_codec, output_frame_rate, output_sha256, output_version_id) ON deposit_video_processings TO capsule_worker;

GRANT SELECT, DELETE ON deposit_video_approvals TO capsule_public;
GRANT INSERT (id, deposit_video_id, deposit_video_processing_id, content_version_id, source,
  video_profile, content_sha256, byte_size, approved_at, created_at, updated_at)
ON deposit_video_approvals TO capsule_public;

-- Active Record migration check for normal app and workers, without permissions on schema metadata writes.
GRANT SELECT ON schema_migrations, ar_internal_metadata TO capsule_public, capsule_worker, capsule_admin;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'capsule_dev') THEN
    EXECUTE 'REVOKE ALL ON ALL TABLES IN SCHEMA public FROM capsule_dev';
    EXECUTE 'REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM capsule_dev';
    EXECUTE 'REVOKE ALL ON ALL ROUTINES IN SCHEMA public FROM capsule_dev';
  END IF;
END $$;

-- RF020: revoke both relation and column grants before rebuilding the projection.
REVOKE ALL (id, capsule_key_parameter_id, wrapped_key, key_identity, kek_id, wrap_algorithm, wrap_format_version, created_at)
ON capsule_operational_keys FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage;
REVOKE ALL (id, kek_id, kek_check, identity_check)
ON capsule_key_custody_states FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision, capsule_custody, capsule_crypto, capsule_storage;

-- Routine administration reads only the status projection.
GRANT SELECT (capsule_key_parameter_id, created_at) ON capsule_operational_keys TO capsule_admin;
GRANT SELECT (id) ON capsules TO capsule_custody;
GRANT SELECT ON capsule_key_parameters, capsule_operational_keys, capsule_key_custody_states TO capsule_custody;
GRANT INSERT (capsule_key_parameter_id, wrapped_key, key_identity, kek_id, wrap_algorithm, wrap_format_version, created_at)
ON capsule_operational_keys TO capsule_custody;
GRANT SELECT ON admin_users, admin_sessions TO capsule_custody;
-- Row locks coordinate session expiry, revocation and credential replacement.
GRANT UPDATE (updated_at) ON admin_users TO capsule_custody;
GRANT UPDATE (last_seen_at, updated_at) ON admin_sessions TO capsule_custody;
GRANT SELECT (id, admin_user_id, retired_at) ON admin_mfa_credentials TO capsule_custody;
GRANT SELECT (id, token_digest, admin_session_id, admin_user_id, credential_id, purpose, stage, capsule_uuid,
  consumed_at, revoked_at, expires_at, attempts_count, primary_digest) ON admin_auth_contexts TO capsule_custody;
GRANT UPDATE (consumed_at) ON admin_auth_contexts TO capsule_custody;
GRANT INSERT, SELECT (id) ON admin_audit_events TO capsule_custody;
GRANT SELECT ON schema_migrations, ar_internal_metadata TO capsule_custody;

-- RF022: synthetic one-shot encryption reader, with no write or queue privileges.
REVOKE ALL (id, state, opening_date) ON capsules FROM capsule_crypto;
REVOKE ALL (id, capsule_id, user_id, status) ON deposits FROM capsule_crypto;
GRANT SELECT (id, state, opening_date) ON capsules TO capsule_crypto;
GRANT SELECT (id, capsule_id, user_id, status) ON deposits TO capsule_crypto;
GRANT SELECT ON capsule_key_parameters, capsule_operational_keys, capsule_key_custody_states,
  deposit_videos, deposit_video_processings, deposit_video_approvals, schema_migrations, ar_internal_metadata TO capsule_crypto;

-- RF023: use the existing transactional queue with a dedicated consumption profile.
GRANT SELECT, INSERT, UPDATE, DELETE ON
  solid_queue_jobs, solid_queue_ready_executions, solid_queue_scheduled_executions, solid_queue_blocked_executions,
  solid_queue_claimed_executions, solid_queue_failed_executions, solid_queue_pauses, solid_queue_processes,
  solid_queue_recurring_executions, solid_queue_recurring_tasks TO capsule_storage, capsule_integrity;
GRANT SELECT, INSERT, UPDATE ON solid_queue_jobs, solid_queue_ready_executions, solid_queue_scheduled_executions TO capsule_crypto;
DO $$
DECLARE
  seq regclass;
  relation text;
BEGIN
  FOR relation IN SELECT tablename FROM pg_catalog.pg_tables WHERE schemaname = 'public' AND tablename IN (
    'solid_queue_jobs', 'solid_queue_ready_executions', 'solid_queue_scheduled_executions', 'solid_queue_blocked_executions',
    'solid_queue_claimed_executions', 'solid_queue_failed_executions', 'solid_queue_pauses', 'solid_queue_processes',
    'solid_queue_recurring_executions', 'solid_queue_recurring_tasks')
  LOOP
    seq := pg_get_serial_sequence('public.' || relation, 'id');
    IF seq IS NOT NULL THEN
      EXECUTE format('GRANT USAGE ON SEQUENCE %s TO capsule_storage, capsule_integrity', seq);
      IF relation IN ('solid_queue_jobs', 'solid_queue_ready_executions', 'solid_queue_scheduled_executions') THEN
        EXECUTE format('GRANT USAGE ON SEQUENCE %s TO capsule_crypto', seq);
      END IF;
    END IF;
  END LOOP;
END $$;

-- Isolate job rows even though all dispatchers use Solid Queue's shared tables.
DO $$
DECLARE
  relation text;
BEGIN
  FOREACH relation IN ARRAY ARRAY['solid_queue_jobs', 'solid_queue_ready_executions',
    'solid_queue_scheduled_executions', 'solid_queue_blocked_executions', 'solid_queue_pauses',
    'solid_queue_recurring_tasks']
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', relation);
    EXECUTE format('DROP POLICY IF EXISTS isolate_replication_queue ON public.%I', relation);
    EXECUTE format('CREATE POLICY isolate_replication_queue ON public.%I USING (
      CASE
        WHEN current_user IN (''capsule_crypto'', ''capsule_storage'') THEN queue_name = ''encrypted_replication''
        WHEN current_user = ''capsule_integrity'' THEN queue_name IN (''encrypted_integrity'', ''encrypted_integrity_schedule'')
        ELSE queue_name IS NULL OR queue_name NOT IN (''encrypted_replication'', ''encrypted_integrity'', ''encrypted_integrity_schedule'')
      END)', relation);
  END LOOP;

  FOREACH relation IN ARRAY ARRAY['solid_queue_claimed_executions', 'solid_queue_failed_executions',
    'solid_queue_recurring_executions']
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', relation);
    EXECUTE format('DROP POLICY IF EXISTS isolate_replication_queue ON public.%I', relation);
    EXECUTE format('CREATE POLICY isolate_replication_queue ON public.%I USING (
      EXISTS (SELECT 1 FROM public.solid_queue_jobs j WHERE j.id = job_id))', relation);
  END LOOP;
END $$;

GRANT SELECT, INSERT ON encrypted_objects, encrypted_object_replicas, encrypted_object_transfers TO capsule_crypto;
GRANT SELECT ON encrypted_objects, encrypted_object_replicas, encrypted_object_transfers TO capsule_storage;
GRANT INSERT ON encrypted_object_transfers TO capsule_storage;
GRANT UPDATE (state, execution_token, recover_at, updated_at) ON encrypted_objects TO capsule_crypto, capsule_storage;
GRANT UPDATE (redundancy_verified_at, invalidated_at) ON encrypted_objects TO capsule_storage;
GRANT UPDATE (state, selected_transfer_id, verified_size, verified_sha256, verified_at, transfer_attempts,
  last_attempt_at, last_error_code, updated_at) ON encrypted_object_replicas TO capsule_crypto, capsule_storage;

GRANT SELECT (id, capsule_id, user_id, status) ON deposits TO capsule_storage;
GRANT SELECT (capsule_id, environment, master_id, crypto_version, key_generation) ON capsule_key_parameters TO capsule_storage;
GRANT SELECT ON deposit_videos, deposit_video_processings, deposit_video_approvals, schema_migrations, ar_internal_metadata TO capsule_storage;
GRANT EXECUTE ON FUNCTION public.lock_capsule_for_deposit(uuid), public.lock_encrypted_revision(uuid) TO capsule_storage;

-- RF024: the integrity worker sees only envelope metadata and its queue. UPDATE(id) enables row locks;
-- the RF023 identity trigger rejects any change to the identifier.
GRANT SELECT ON encrypted_objects, encrypted_object_replicas, encrypted_object_transfers,
  encrypted_storage_incidents, encrypted_storage_controls, schema_migrations, ar_internal_metadata TO capsule_integrity;
GRANT UPDATE (id) ON encrypted_objects TO capsule_integrity;
GRANT INSERT (encrypted_object_replica_id, id, created_at, replaces_transfer_id, replaced_health_state,
  replaced_observed_size, replaced_observed_sha256) ON encrypted_object_transfers TO capsule_integrity;
GRANT UPDATE (selected_transfer_id, verified_at, verified_size, verified_sha256, updated_at,
  health_state, conclusive_state, last_existence_check_at, last_integrity_check_at, last_successful_integrity_check_at,
  next_existence_check_at, next_integrity_check_at, repair_due_at, dispatch_until, work_token, work_kind, work_until,
  observed_size, observed_sha256, check_failures, repair_attempts, integrity_error_code)
  ON encrypted_object_replicas TO capsule_integrity;
GRANT INSERT, UPDATE ON encrypted_storage_incidents, encrypted_storage_controls TO capsule_integrity;
GRANT SELECT ON encrypted_storage_incidents, encrypted_storage_controls TO capsule_admin;
