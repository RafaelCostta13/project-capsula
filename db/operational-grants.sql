-- Migration principal. Reapply this allowlist after each schema change.
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision;
REVOKE ALL ON ALL ROUTINES IN SCHEMA public FROM PUBLIC, capsule_public, capsule_admin, capsule_worker, capsule_provision;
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
GRANT UPDATE (status, validation_error_code, validation_job_id, validation_requested_at, updated_at)
ON deposit_videos TO capsule_public;
GRANT SELECT (job_id) ON solid_queue_failed_executions TO capsule_public;

GRANT SELECT (id, status) ON deposits TO capsule_worker;
GRANT SELECT ON deposit_videos TO capsule_worker;
GRANT UPDATE (status, duration_ms, width, height, video_codec, audio_codec, frame_rate, container_format,
  validated_at, validation_started_at, validation_error_code, validation_job_id, updated_at)
ON deposit_videos TO capsule_worker;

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
