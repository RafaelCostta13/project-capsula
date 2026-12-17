DROP TRIGGER schedule_preserved_replica_checks ON public.encrypted_objects;
DROP FUNCTION public.schedule_preserved_replica_checks();
DROP TRIGGER immutable_encrypted_replica ON public.encrypted_object_replicas;
DROP FUNCTION public.protect_encrypted_replica_health();
CREATE TRIGGER immutable_encrypted_replica BEFORE UPDATE ON public.encrypted_object_replicas
FOR EACH ROW EXECUTE FUNCTION public.protect_encrypted_identity(
  'state', 'selected_transfer_id', 'verified_size', 'verified_sha256', 'verified_at',
  'transfer_attempts', 'last_attempt_at', 'last_error_code', 'updated_at');
DROP POLICY encrypted_transfers_insert ON public.encrypted_object_transfers;
CREATE POLICY encrypted_transfers_insert ON public.encrypted_object_transfers FOR INSERT WITH CHECK (
  EXISTS (SELECT 1 FROM public.encrypted_object_replicas r
    WHERE r.id = encrypted_object_replica_id AND
      ((current_user = 'capsule_crypto' AND r.storage_role = 'primary') OR
       (current_user = 'capsule_storage' AND r.storage_role = 'secondary')))
);
