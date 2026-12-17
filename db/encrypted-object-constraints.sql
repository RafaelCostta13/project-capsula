CREATE OR REPLACE FUNCTION public.protect_encrypted_identity() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
  IF (to_jsonb(OLD) - TG_ARGV) IS DISTINCT FROM (to_jsonb(NEW) - TG_ARGV) THEN
    RAISE EXCEPTION 'encrypted catalog identity is immutable' USING ERRCODE = 'check_violation';
  END IF;
  IF TG_TABLE_NAME = 'encrypted_object_replicas' THEN
    IF OLD.state = 'verified' AND to_jsonb(OLD) IS DISTINCT FROM to_jsonb(NEW) THEN
      RAISE EXCEPTION 'verified encrypted replica is immutable' USING ERRCODE = 'check_violation';
    END IF;
  ELSIF TG_TABLE_NAME = 'encrypted_objects' THEN
    IF OLD.state = 'superseded' OR (OLD.state = 'redundant_verified' AND NEW.state <> 'superseded') THEN
      RAISE EXCEPTION 'encrypted publication is terminal' USING ERRCODE = 'check_violation';
    END IF;
    IF NEW.state = 'redundant_verified' AND (
      OLD.state <> 'replicating' OR 2 <> (
        SELECT count(*) FROM public.encrypted_object_replicas r WHERE r.encrypted_object_id = NEW.id
          AND r.state = 'verified' AND r.verified_size = NEW.envelope_size AND r.verified_sha256 = NEW.envelope_sha256
      )
    ) THEN
      RAISE EXCEPTION 'encrypted publication requires two verified copies' USING ERRCODE = 'check_violation';
    END IF;
  END IF;
  RETURN NEW;
END
$$;
REVOKE ALL ON FUNCTION public.protect_encrypted_identity() FROM PUBLIC;

CREATE TRIGGER immutable_encrypted_object BEFORE UPDATE ON public.encrypted_objects
FOR EACH ROW EXECUTE FUNCTION public.protect_encrypted_identity(
  'state', 'redundancy_verified_at', 'invalidated_at', 'execution_token', 'recover_at', 'updated_at');

CREATE TRIGGER immutable_encrypted_replica BEFORE UPDATE ON public.encrypted_object_replicas
FOR EACH ROW EXECUTE FUNCTION public.protect_encrypted_identity(
  'state', 'selected_transfer_id', 'verified_size', 'verified_sha256', 'verified_at',
  'transfer_attempts', 'last_attempt_at', 'last_error_code', 'updated_at');

-- Lock-only access to the business rows, in RF018 order after locking the capsule.
CREATE OR REPLACE FUNCTION public.lock_encrypted_revision(target_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
DECLARE
  deposit_uuid uuid;
  video_uuid uuid;
BEGIN
  SELECT deposit_id INTO STRICT deposit_uuid FROM public.encrypted_objects WHERE id = target_id;
  PERFORM id FROM public.deposits WHERE id = deposit_uuid FOR NO KEY UPDATE;
  SELECT id INTO video_uuid FROM public.deposit_videos WHERE deposit_id = deposit_uuid FOR UPDATE;
  IF video_uuid IS NOT NULL THEN
    PERFORM id FROM public.deposit_video_processings WHERE deposit_video_id = video_uuid FOR SHARE;
    PERFORM id FROM public.deposit_video_approvals WHERE deposit_video_id = video_uuid FOR SHARE;
  END IF;
END
$$;
REVOKE ALL ON FUNCTION public.lock_encrypted_revision(uuid) FROM PUBLIC;

ALTER TABLE public.encrypted_object_replicas ENABLE ROW LEVEL SECURITY;
CREATE POLICY encrypted_replicas_read ON public.encrypted_object_replicas FOR SELECT USING (true);
CREATE POLICY encrypted_replicas_register ON public.encrypted_object_replicas FOR INSERT WITH CHECK (
  state = 'pending' AND transfer_attempts = 0 AND selected_transfer_id IS NULL
);
CREATE POLICY encrypted_replicas_update ON public.encrypted_object_replicas FOR UPDATE USING (
  current_user <> 'capsule_crypto' OR storage_role = 'primary'
);
ALTER TABLE public.encrypted_object_transfers ENABLE ROW LEVEL SECURITY;
CREATE POLICY encrypted_transfers_read ON public.encrypted_object_transfers FOR SELECT USING (true);
CREATE POLICY encrypted_transfers_insert ON public.encrypted_object_transfers FOR INSERT WITH CHECK (
  EXISTS (SELECT 1 FROM public.encrypted_object_replicas r
    WHERE r.id = encrypted_object_replica_id AND
      ((current_user = 'capsule_crypto' AND r.storage_role = 'primary') OR
       (current_user = 'capsule_storage' AND r.storage_role = 'secondary')))
);

ALTER TABLE public.encrypted_objects ENABLE ROW LEVEL SECURITY;
CREATE POLICY encrypted_objects_read ON public.encrypted_objects FOR SELECT USING (true);
CREATE POLICY encrypted_objects_register ON public.encrypted_objects FOR INSERT WITH CHECK (
  state = 'pending_storage' AND execution_token IS NULL AND redundancy_verified_at IS NULL AND invalidated_at IS NULL
);
CREATE POLICY encrypted_objects_update ON public.encrypted_objects FOR UPDATE USING (true);
