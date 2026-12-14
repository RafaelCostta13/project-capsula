CREATE SCHEMA nonce_authority;
REVOKE ALL ON SCHEMA nonce_authority FROM PUBLIC;

CREATE TABLE nonce_authority.control (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  authority_id uuid NOT NULL,
  epoch uuid NOT NULL,
  opened_on_postmaster timestamptz,
  custody_identity_check bytea NOT NULL CHECK (octet_length(custody_identity_check) = 32),
  environment text NOT NULL CHECK (environment IN ('DEV', 'TEST')),
  policy_version integer NOT NULL DEFAULT 1 CHECK (policy_version = 1),
  write_state text NOT NULL CHECK (write_state IN ('active', 'suspended', 'read_only')),
  CHECK (write_state <> 'active' OR opened_on_postmaster IS NOT NULL)
);

CREATE TABLE nonce_authority.capsule_nonce_states (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  key_identity bytea NOT NULL UNIQUE CHECK (octet_length(key_identity) = 32),
  capsule_uuid uuid NOT NULL UNIQUE CHECK (uuid_extract_version(capsule_uuid) IS NOT DISTINCT FROM 4),
  environment text NOT NULL CHECK (environment = 'DEV'),
  crypto_version integer NOT NULL CHECK (crypto_version = 1),
  key_generation integer NOT NULL CHECK (key_generation = 1),
  policy_version integer NOT NULL CHECK (policy_version = 1),
  last_reserved_nonce bigint NOT NULL DEFAULT 0,
  reserved_operations bigint NOT NULL DEFAULT 0 CHECK (reserved_operations BETWEEN 0 AND 67108864),
  consumed_blocks bigint NOT NULL DEFAULT 0 CHECK (consumed_blocks BETWEEN 0 AND 35184372088832),
  write_state text NOT NULL DEFAULT 'active' CHECK (write_state IN ('active', 'suspended', 'read_only', 'exhausted')),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK (last_reserved_nonce = reserved_operations),
  CHECK (consumed_blocks BETWEEN reserved_operations * 6 AND reserved_operations * 67108869),
  CHECK ((write_state = 'exhausted') = (reserved_operations = 67108864 OR consumed_blocks > 35184372088826))
);

CREATE TABLE nonce_authority.events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  operation text NOT NULL,
  capsule_uuid uuid,
  level text,
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE UNIQUE INDEX nonce_budget_rejected_once ON nonce_authority.events(capsule_uuid) WHERE operation = 'budget_rejected';

CREATE FUNCTION nonce_authority.guard_history() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF TG_OP <> 'UPDATE' THEN
    RAISE EXCEPTION 'Nonce history is permanent';
  END IF;
  IF ROW(NEW.id, NEW.key_identity, NEW.capsule_uuid, NEW.environment, NEW.crypto_version,
      NEW.key_generation, NEW.policy_version, NEW.created_at) IS DISTINCT FROM
      ROW(OLD.id, OLD.key_identity, OLD.capsule_uuid, OLD.environment, OLD.crypto_version,
      OLD.key_generation, OLD.policy_version, OLD.created_at)
    OR NEW.last_reserved_nonce < OLD.last_reserved_nonce OR NEW.consumed_blocks < OLD.consumed_blocks
    OR OLD.write_state IN ('read_only', 'exhausted') AND NEW.write_state <> OLD.write_state THEN
    RAISE EXCEPTION 'Nonce history cannot regress';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER protect_nonce_history
BEFORE UPDATE OR DELETE ON nonce_authority.capsule_nonce_states
FOR EACH ROW EXECUTE FUNCTION nonce_authority.guard_history();
CREATE TRIGGER protect_nonce_truncate BEFORE TRUNCATE ON nonce_authority.capsule_nonce_states
FOR EACH STATEMENT EXECUTE FUNCTION nonce_authority.guard_history();

CREATE FUNCTION nonce_authority.capacity(operations bigint, blocks bigint) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT CASE
    WHEN operations >= 67108864 OR blocks > 35184372088826 THEN 'exhausted'
    WHEN operations * 100 >= 67108864::bigint * 90 OR blocks * 100 >= 35184372088832 * 90 THEN 'critical'
    WHEN operations * 100 >= 67108864::bigint * 70 OR blocks * 100 >= 35184372088832 * 70 THEN 'warning'
    ELSE 'normal'
  END
$$;

CREATE FUNCTION nonce_authority.require_writer(authority uuid, expected_epoch uuid, runtime text, custody_check bytea) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF current_setting('fsync') <> 'on' OR current_setting('full_page_writes') <> 'on'
    OR current_setting('synchronous_commit') <> 'on' OR pg_is_in_recovery() THEN
    RAISE EXCEPTION 'Nonce durability unavailable' USING ERRCODE = 'P0021';
  END IF;
  PERFORM 1 FROM nonce_authority.control c
    WHERE c.authority_id = authority AND c.epoch = expected_epoch AND c.environment = runtime
      AND c.policy_version = 1 AND c.custody_identity_check = custody_check AND c.write_state = 'active'
      AND c.opened_on_postmaster = pg_postmaster_start_time() FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Nonce writer not authorized' USING ERRCODE = 'P0021';
  END IF;
END;
$$;

CREATE FUNCTION nonce_authority.initialize_key(authority uuid, expected_epoch uuid, runtime text, custody_check bytea,
    capsule uuid, identity_bytes bytea, version integer, generation integer) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE state nonce_authority.capsule_nonce_states%ROWTYPE;
BEGIN
  PERFORM nonce_authority.require_writer(authority, expected_epoch, runtime, custody_check);
  INSERT INTO nonce_authority.capsule_nonce_states
    (capsule_uuid, key_identity, environment, crypto_version, key_generation, policy_version)
    VALUES (capsule, identity_bytes, 'DEV', version, generation, 1)
    ON CONFLICT DO NOTHING RETURNING * INTO state;
  IF FOUND THEN
    INSERT INTO nonce_authority.events(operation, capsule_uuid) VALUES ('initialized', capsule);
    RETURN state.write_state;
  END IF;
  SELECT * INTO state FROM nonce_authority.capsule_nonce_states s WHERE s.capsule_uuid = capsule;
  IF NOT FOUND OR state.key_identity IS DISTINCT FROM identity_bytes OR state.crypto_version IS DISTINCT FROM version
    OR state.key_generation IS DISTINCT FROM generation OR state.policy_version <> 1 THEN
    RAISE EXCEPTION 'Nonce association conflict' USING ERRCODE = 'P0022';
  END IF;
  RETURN state.write_state;
END;
$$;

CREATE FUNCTION nonce_authority.reserve(authority uuid, expected_epoch uuid, runtime text, custody_check bytea,
    capsule uuid, identity_bytes bytea, version integer, generation integer, purpose text, byte_size bigint)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE state nonce_authority.capsule_nonce_states%ROWTYPE;
DECLARE debit bigint;
DECLARE previous_level text;
DECLARE next_level text;
BEGIN
  PERFORM nonce_authority.require_writer(authority, expected_epoch, runtime, custody_check);
  IF purpose IS NULL OR purpose NOT IN ('video', 'message') OR byte_size IS NULL OR byte_size NOT BETWEEN 1 AND 1073741824 THEN
    RAISE EXCEPTION 'Invalid nonce request' USING ERRCODE = '22023';
  END IF;
  debit := (byte_size + 15) / 16 + 5;
  SELECT * INTO state FROM nonce_authority.capsule_nonce_states s
    WHERE s.capsule_uuid = capsule AND s.key_identity = identity_bytes AND s.crypto_version = version
      AND s.key_generation = generation AND s.policy_version = 1 FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Nonce association unavailable' USING ERRCODE = 'P0022';
  END IF;
  IF state.write_state NOT IN ('active', 'exhausted') THEN
    RAISE EXCEPTION 'Nonce writes blocked' USING ERRCODE = 'P0021';
  END IF;
  IF state.reserved_operations >= 67108864 OR debit > 35184372088832 - state.consumed_blocks THEN
    INSERT INTO nonce_authority.events(operation, capsule_uuid) VALUES ('budget_rejected', capsule) ON CONFLICT DO NOTHING;
    RETURN NULL;
  END IF;
  previous_level := nonce_authority.capacity(state.reserved_operations, state.consumed_blocks);
  next_level := nonce_authority.capacity(state.reserved_operations + 1, state.consumed_blocks + debit);
  UPDATE nonce_authority.capsule_nonce_states s
    SET last_reserved_nonce = s.last_reserved_nonce + 1, reserved_operations = s.reserved_operations + 1,
      consumed_blocks = s.consumed_blocks + debit, updated_at = clock_timestamp(),
      write_state = CASE WHEN next_level = 'exhausted' THEN 'exhausted' ELSE 'active' END
    WHERE s.id = state.id;
  IF previous_level <> next_level THEN
    INSERT INTO nonce_authority.events(operation, capsule_uuid, level) VALUES ('capacity_changed', capsule, next_level);
  END IF;
  RETURN state.last_reserved_nonce + 1;
END;
$$;

CREATE FUNCTION nonce_authority.status(authority uuid, runtime text, capsule uuid)
RETURNS TABLE (status text, policy_version integer, reserved_operations bigint, consumed_blocks bigint, capacity_level text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT CASE WHEN c.write_state <> 'active' THEN c.write_state
      WHEN c.opened_on_postmaster IS DISTINCT FROM pg_postmaster_start_time() OR pg_is_in_recovery() THEN 'suspended'
      WHEN s.id IS NULL THEN 'not_initialized' ELSE s.write_state END,
    s.policy_version, s.reserved_operations, s.consumed_blocks,
    CASE WHEN s.id IS NOT NULL THEN nonce_authority.capacity(s.reserved_operations, s.consumed_blocks) END
  FROM nonce_authority.control c LEFT JOIN nonce_authority.capsule_nonce_states s ON s.capsule_uuid = capsule
  WHERE c.authority_id = authority AND c.environment = runtime AND c.policy_version = 1
$$;

CREATE FUNCTION nonce_authority.checkpoint() RETURNS text
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT encode(sha256(convert_to(coalesce(string_agg(
    concat_ws(':', s.capsule_uuid, encode(s.key_identity, 'hex'), s.environment, s.crypto_version,
      s.key_generation, s.policy_version, s.last_reserved_nonce, s.reserved_operations, s.consumed_blocks, s.write_state),
    ',' ORDER BY s.capsule_uuid), ''), 'UTF8')), 'hex')
  FROM nonce_authority.capsule_nonce_states s
$$;

CREATE FUNCTION nonce_authority.transition(authority uuid, expected_epoch uuid, runtime text, custody_check bytea,
    target text, next_epoch uuid, expected_checkpoint text) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE control_row nonce_authority.control%ROWTYPE;
BEGIN
  SELECT * INTO control_row FROM nonce_authority.control c
    WHERE c.authority_id = authority AND c.epoch = expected_epoch AND c.environment = runtime
      FOR UPDATE;
  IF NOT FOUND OR control_row.write_state = 'read_only' OR target IS NULL OR target NOT IN ('active', 'suspended', 'read_only') THEN
    RAISE EXCEPTION 'Nonce transition refused' USING ERRCODE = 'P0021';
  END IF;
  IF target = 'active' AND (control_row.write_state <> 'suspended' OR next_epoch IS NULL OR next_epoch = expected_epoch
      OR control_row.custody_identity_check IS DISTINCT FROM custody_check
      OR expected_checkpoint IS DISTINCT FROM nonce_authority.checkpoint()) THEN
    RAISE EXCEPTION 'Nonce continuity unverified' USING ERRCODE = 'P0021';
  END IF;
  IF target <> control_row.write_state THEN
    UPDATE nonce_authority.control SET write_state = target,
      epoch = CASE WHEN target = 'active' THEN next_epoch ELSE epoch END,
      opened_on_postmaster = CASE WHEN target = 'active' THEN pg_postmaster_start_time() ELSE NULL END;
    INSERT INTO nonce_authority.events(operation, level) VALUES ('authority_state_changed', target);
  END IF;
  RETURN nonce_authority.checkpoint();
END;
$$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA nonce_authority FROM PUBLIC;
GRANT USAGE ON SCHEMA nonce_authority TO capsule_nonce_read, capsule_nonce_reserve, capsule_nonce_operator;
GRANT EXECUTE ON FUNCTION nonce_authority.status(uuid, text, uuid) TO capsule_nonce_read;
GRANT EXECUTE ON FUNCTION nonce_authority.reserve(uuid, uuid, text, bytea, uuid, bytea, integer, integer, text, bigint)
  TO capsule_nonce_reserve;
GRANT EXECUTE ON FUNCTION nonce_authority.initialize_key(uuid, uuid, text, bytea, uuid, bytea, integer, integer),
  nonce_authority.transition(uuid, uuid, text, bytea, text, uuid, text) TO capsule_nonce_operator;
GRANT SELECT (capsule_uuid, key_identity, environment, crypto_version, key_generation)
  ON nonce_authority.capsule_nonce_states TO capsule_nonce_operator;
