-- Replace the replica-only trigger while preserving the RF023 envelope guard.
DROP TRIGGER immutable_encrypted_replica ON public.encrypted_object_replicas;
CREATE FUNCTION public.protect_encrypted_replica_health() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
  fields text[] := ARRAY['health_state', 'conclusive_state', 'last_existence_check_at',
    'last_integrity_check_at', 'last_successful_integrity_check_at', 'next_existence_check_at',
    'next_integrity_check_at', 'repair_due_at', 'dispatch_until', 'work_token', 'work_kind', 'work_until',
    'observed_size', 'observed_sha256', 'check_failures', 'repair_attempts', 'integrity_error_code'];
  envelope public.encrypted_objects%ROWTYPE;
BEGIN
  IF (NEW.id, NEW.encrypted_object_id, NEW.storage_role, NEW.storage_key_prefix, NEW.created_at)
       IS DISTINCT FROM (OLD.id, OLD.encrypted_object_id, OLD.storage_role, OLD.storage_key_prefix, OLD.created_at) THEN
    RAISE EXCEPTION 'encrypted replica identity is immutable' USING ERRCODE = 'check_violation';
  END IF;
  IF OLD.state = 'verified' AND (to_jsonb(NEW) - fields - 'updated_at') IS DISTINCT FROM
     (to_jsonb(OLD) - fields - 'updated_at') THEN
    SELECT * INTO STRICT envelope FROM public.encrypted_objects WHERE id = OLD.encrypted_object_id;
    IF current_user IN ('capsule_crypto', 'capsule_storage') OR envelope.state <> 'redundant_verified'
       OR OLD.work_kind IS DISTINCT FROM 'repair' OR OLD.work_token IS NULL OR OLD.work_until <= clock_timestamp()
       OR (to_jsonb(NEW) - fields - ARRAY['updated_at','selected_transfer_id','verified_at','verified_size','verified_sha256'])
          IS DISTINCT FROM
          (to_jsonb(OLD) - fields - ARRAY['updated_at','selected_transfer_id','verified_at','verified_size','verified_sha256'])
       OR NEW.selected_transfer_id IS NOT DISTINCT FROM OLD.selected_transfer_id
       OR NEW.verified_size IS DISTINCT FROM envelope.envelope_size
       OR NEW.verified_sha256 IS DISTINCT FROM envelope.envelope_sha256
       OR NOT EXISTS (SELECT 1 FROM public.encrypted_object_transfers t
          WHERE t.id = NEW.selected_transfer_id AND t.encrypted_object_replica_id = OLD.id
            AND t.replaces_transfer_id = OLD.selected_transfer_id) THEN
      RAISE EXCEPTION 'invalid corrective selection' USING ERRCODE = 'check_violation';
    END IF;
  END IF;
  RETURN NEW;
END
$$;
REVOKE ALL ON FUNCTION public.protect_encrypted_replica_health() FROM PUBLIC;
CREATE TRIGGER immutable_encrypted_replica BEFORE UPDATE ON public.encrypted_object_replicas
FOR EACH ROW EXECUTE FUNCTION public.protect_encrypted_replica_health();

-- Seed scheduling only after RF023 has finished the initial two-copy confirmation.
CREATE FUNCTION public.schedule_preserved_replica_checks() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
BEGIN
  IF NEW.state = 'redundant_verified' AND OLD.state <> NEW.state THEN
    UPDATE public.encrypted_object_replicas
       SET next_existence_check_at = NEW.redundancy_verified_at,
           next_integrity_check_at = NEW.redundancy_verified_at
     WHERE encrypted_object_id = NEW.id;
  ELSIF OLD.state = 'redundant_verified' AND NEW.state = 'superseded' THEN
    UPDATE public.encrypted_object_replicas
       SET next_existence_check_at = NULL, next_integrity_check_at = NULL, repair_due_at = NULL,
           dispatch_until = NULL, work_token = NULL, work_kind = NULL, work_until = NULL
     WHERE encrypted_object_id = NEW.id;
  END IF;
  RETURN NEW;
END
$$;
REVOKE ALL ON FUNCTION public.schedule_preserved_replica_checks() FROM PUBLIC;
CREATE TRIGGER schedule_preserved_replica_checks AFTER UPDATE OF state ON public.encrypted_objects
FOR EACH ROW EXECUTE FUNCTION public.schedule_preserved_replica_checks();

DROP POLICY encrypted_transfers_insert ON public.encrypted_object_transfers;
CREATE POLICY encrypted_transfers_insert ON public.encrypted_object_transfers FOR INSERT WITH CHECK (
  EXISTS (SELECT 1 FROM public.encrypted_object_replicas r WHERE r.id = encrypted_object_replica_id AND
    ((replaces_transfer_id IS NULL AND
      ((current_user = 'capsule_crypto' AND r.storage_role = 'primary') OR
       (current_user = 'capsule_storage' AND r.storage_role = 'secondary')))
     OR (current_user = 'capsule_integrity' AND r.selected_transfer_id = replaces_transfer_id
       AND r.work_kind = 'repair' AND r.work_until > clock_timestamp())))
);
