SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: btree_gist; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;


--
-- Name: EXTENSION btree_gist; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION btree_gist IS 'support for indexing common datatypes in GiST';


--
-- Name: pgcrypto; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;


--
-- Name: EXTENSION pgcrypto; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pgcrypto IS 'cryptographic functions';


--
-- Name: assert_payment_successful_total_consistent(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.assert_payment_successful_total_consistent(target_payment_id uuid) RETURNS void
    LANGUAGE plpgsql
    AS $$
DECLARE
  payment_record payments%ROWTYPE;
  attempt_total numeric;
BEGIN
  SELECT *
  INTO payment_record
  FROM payments
  WHERE id = target_payment_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  SELECT COALESCE(SUM(confirmed_amount), 0)
  INTO attempt_total
  FROM payment_attempts
  WHERE payment_id = target_payment_id
    AND status = 'succeeded';

  IF payment_record.successful_amount <> attempt_total THEN
    RAISE EXCEPTION
      'Payment successful_amount must equal its succeeded Payment Attempt total'
      USING ERRCODE = '23514';
  END IF;

  IF payment_record.funding_status = 'fully_paid'
    AND attempt_total <> payment_record.target_amount THEN
    RAISE EXCEPTION
      'A fully paid Payment requires exact successful Payment Attempt funding'
      USING ERRCODE = '23514';
  END IF;
END;
$$;


--
-- Name: audit_evidence_append_organization_event(uuid, uuid, uuid, character varying, character varying, character varying, character varying, smallint, timestamp with time zone, uuid, uuid, uuid, uuid, character varying, uuid, character varying, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_append_organization_event(p_event_id uuid, p_organization_id uuid, p_registration_id uuid, p_registration_failure_class character varying, p_producer_key character varying, p_stable_attempt_key character varying, p_event_type character varying, p_event_version smallint, p_occurred_at timestamp with time zone, p_actor_user_id uuid, p_actor_session_id uuid, p_correlation_id uuid, p_causation_id uuid, p_target_type character varying, p_target_id uuid, p_outcome character varying, p_metadata jsonb) RETURNS TABLE(event_id uuid, recorded_at timestamp with time zone, disposition character varying)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_catalog public.organization_audit_event_catalog%ROWTYPE;
  v_existing public.organization_audit_events%ROWTYPE;
  v_inserted_id uuid;
  v_inserted_recorded_at timestamptz;
  v_metadata_keys text[];
BEGIN
  IF pg_catalog.current_setting('server_encoding') COLLATE "C" IS DISTINCT FROM 'UTF8' COLLATE "C"
     OR pg_catalog.current_setting('client_encoding') COLLATE "C" IS DISTINCT FROM 'UTF8' COLLATE "C" THEN
    RAISE EXCEPTION USING ERRCODE = 'AUE02', MESSAGE = 'organization audit encoding invariant failed';
  END IF;

  IF p_event_id IS NULL OR p_organization_id IS NULL OR p_registration_id IS NULL
     OR p_registration_failure_class IS NULL OR char_length(p_registration_failure_class) > 40
     OR p_registration_failure_class COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
     OR p_producer_key IS NULL OR char_length(p_producer_key) > 100
     OR p_producer_key COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
     OR p_stable_attempt_key IS NULL OR char_length(p_stable_attempt_key) > 255
     OR p_stable_attempt_key COLLATE "C" !~ '^[A-Za-z0-9][A-Za-z0-9._:/-]*$'
     OR p_event_type IS NULL OR char_length(p_event_type) > 160
     OR p_event_type COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
     OR p_event_version IS NULL OR p_event_version <= 0 OR p_occurred_at IS NULL OR NOT isfinite(p_occurred_at)
     OR p_actor_user_id IS NULL OR p_outcome IS NULL OR char_length(p_outcome) > 24
     OR p_outcome COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$' OR p_metadata IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit append request';
  END IF;

  SELECT c.* INTO v_catalog FROM public.organization_audit_event_catalog AS c
   WHERE c.registration_id = p_registration_id
     AND c.failure_class = p_registration_failure_class COLLATE "C"
     AND c.producer_key = p_producer_key COLLATE "C"
     AND c.event_type = p_event_type COLLATE "C" AND c.event_version = p_event_version;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'AUE01', MESSAGE = 'organization audit event is not approved';
  END IF;

  IF public.audit_evidence_outcomes_well_formed(v_catalog.allowed_outcomes::text[]) IS DISTINCT FROM TRUE
     OR public.audit_evidence_metadata_keys_well_formed(v_catalog.allowed_metadata_keys::text[]) IS DISTINCT FROM TRUE
     OR public.audit_evidence_metadata_keys_well_formed(v_catalog.required_metadata_keys::text[]) IS DISTINCT FROM TRUE
     OR NOT (v_catalog.required_metadata_keys::text[] COLLATE "C" <@ v_catalog.allowed_metadata_keys::text[] COLLATE "C") THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit catalog projection';
  END IF;

  IF v_catalog.actor_type COLLATE "C" <> 'human' COLLATE "C"
     OR v_catalog.system_invocation_mode COLLATE "C" <> 'forbidden' COLLATE "C"
     OR v_catalog.idempotency_mode COLLATE "C" <> 'required' COLLATE "C"
     OR v_catalog.system_producer_key IS NOT NULL OR v_catalog.system_producer_version IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'AUE01', MESSAGE = 'organization audit catalog entry is outside slice 1';
  END IF;

  IF (v_catalog.session_reference_mode = 'forbidden' AND p_actor_session_id IS NOT NULL)
     OR (v_catalog.session_reference_mode = 'required' AND p_actor_session_id IS NULL) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit session reference';
  END IF;
  IF (v_catalog.target_reference_mode = 'forbidden' AND (p_target_type IS NOT NULL OR p_target_id IS NOT NULL))
     OR (v_catalog.target_reference_mode = 'required' AND (p_target_type IS NULL OR p_target_id IS NULL))
     OR (v_catalog.target_reference_mode = 'optional' AND ((p_target_type IS NULL) <> (p_target_id IS NULL)))
     OR (p_target_type IS NOT NULL AND (char_length(p_target_type) > 120
       OR p_target_type COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
       OR p_target_type COLLATE "C" IS DISTINCT FROM v_catalog.target_type COLLATE "C")) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit target reference';
  END IF;
  IF (v_catalog.correlation_mode = 'forbidden' AND p_correlation_id IS NOT NULL)
     OR (v_catalog.correlation_mode = 'required' AND p_correlation_id IS NULL)
     OR (v_catalog.causation_mode = 'forbidden' AND p_causation_id IS NOT NULL)
     OR (v_catalog.causation_mode = 'required' AND p_causation_id IS NULL) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit trace reference';
  END IF;
  IF (p_outcome COLLATE "C" = ANY (v_catalog.allowed_outcomes COLLATE "C")) IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit outcome';
  END IF;
  IF jsonb_typeof(p_metadata) COLLATE "C" <> 'object' COLLATE "C"
     OR pg_column_size(p_metadata) > v_catalog.metadata_max_bytes THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit metadata';
  END IF;
  SELECT COALESCE(array_agg(k ORDER BY k COLLATE "C"), ARRAY[]::text[])
    INTO v_metadata_keys FROM jsonb_object_keys(p_metadata) AS keys(k);
  IF NOT (v_metadata_keys COLLATE "C" <@ v_catalog.allowed_metadata_keys::text[] COLLATE "C")
     OR NOT (v_catalog.required_metadata_keys::text[] COLLATE "C" <@ v_metadata_keys COLLATE "C")
     OR EXISTS (SELECT 1 FROM jsonb_each(p_metadata) AS entry(k, value)
                 WHERE jsonb_typeof(entry.value) COLLATE "C"
                       NOT IN ('string' COLLATE "C", 'number' COLLATE "C", 'boolean' COLLATE "C")) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit metadata';
  END IF;

  INSERT INTO public.organization_audit_events (
    id, organization_id, registration_id, producer_key, event_type, event_version, occurred_at,
    actor_type, actor_user_id, actor_session_id, system_producer_key, system_producer_version,
    system_invocation_id, correlation_id, causation_id, target_type, target_id, outcome,
    idempotency_key, metadata
  ) VALUES (
    p_event_id, p_organization_id, p_registration_id, p_producer_key, p_event_type, p_event_version,
    p_occurred_at, 'human', p_actor_user_id, p_actor_session_id, NULL, NULL, NULL,
    p_correlation_id, p_causation_id, p_target_type, p_target_id, p_outcome, p_stable_attempt_key, p_metadata
  ) ON CONFLICT ON CONSTRAINT organization_audit_events_attempt_identity_unique DO NOTHING
  RETURNING id, organization_audit_events.recorded_at INTO v_inserted_id, v_inserted_recorded_at;

  IF v_inserted_id IS NOT NULL THEN
    RETURN QUERY SELECT v_inserted_id, v_inserted_recorded_at, 'inserted_in_current_transaction'::varchar;
    RETURN;
  END IF;

  SELECT e.* INTO STRICT v_existing FROM public.organization_audit_events AS e
   WHERE e.organization_id = p_organization_id
     AND e.producer_key = p_producer_key COLLATE "C"
     AND e.idempotency_key = p_stable_attempt_key COLLATE "C";
  IF v_existing.event_type COLLATE "C" IS NOT DISTINCT FROM p_event_type COLLATE "C"
     AND v_existing.registration_id IS NOT DISTINCT FROM p_registration_id
     AND v_existing.event_version IS NOT DISTINCT FROM p_event_version
     AND v_existing.occurred_at IS NOT DISTINCT FROM p_occurred_at
     AND v_existing.actor_type COLLATE "C" = 'human' COLLATE "C"
     AND v_existing.actor_user_id IS NOT DISTINCT FROM p_actor_user_id
     AND v_existing.actor_session_id IS NOT DISTINCT FROM p_actor_session_id
     AND v_existing.system_producer_key IS NULL AND v_existing.system_producer_version IS NULL
     AND v_existing.system_invocation_id IS NULL
     AND v_existing.correlation_id IS NOT DISTINCT FROM p_correlation_id
     AND v_existing.causation_id IS NOT DISTINCT FROM p_causation_id
     AND v_existing.target_type COLLATE "C" IS NOT DISTINCT FROM p_target_type COLLATE "C"
     AND v_existing.target_id IS NOT DISTINCT FROM p_target_id
     AND v_existing.outcome COLLATE "C" IS NOT DISTINCT FROM p_outcome COLLATE "C"
     AND v_existing.metadata IS NOT DISTINCT FROM p_metadata THEN
    RETURN QUERY SELECT v_existing.id, v_existing.recorded_at,
                        'matched_existing_in_current_snapshot'::varchar;
    RETURN;
  END IF;
  RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'organization audit replay conflict',
    CONSTRAINT = 'organization_audit_events_attempt_identity_unique';
END;
$_$;


--
-- Name: audit_evidence_append_system_organization_event(uuid, uuid, uuid, character varying, character varying, character varying, character varying, smallint, timestamp with time zone, character varying, smallint, uuid, uuid, uuid, character varying, uuid, character varying, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_append_system_organization_event(p_event_id uuid, p_organization_id uuid, p_registration_id uuid, p_registration_failure_class character varying, p_producer_key character varying, p_stable_attempt_key character varying, p_event_type character varying, p_event_version smallint, p_occurred_at timestamp with time zone, p_system_producer_key character varying, p_system_producer_version smallint, p_system_invocation_id uuid, p_correlation_id uuid, p_causation_id uuid, p_target_type character varying, p_target_id uuid, p_outcome character varying, p_metadata jsonb) RETURNS TABLE(event_id uuid, recorded_at timestamp with time zone, disposition character varying)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_catalog public.organization_audit_event_catalog%ROWTYPE;
  v_existing public.organization_audit_events%ROWTYPE;
  v_inserted_id uuid;
  v_inserted_recorded_at timestamptz;
  v_metadata_keys text[];
BEGIN
  IF pg_catalog.current_setting('server_encoding') COLLATE "C" IS DISTINCT FROM 'UTF8' COLLATE "C"
     OR pg_catalog.current_setting('client_encoding') COLLATE "C" IS DISTINCT FROM 'UTF8' COLLATE "C" THEN
    RAISE EXCEPTION USING ERRCODE = 'AUE02', MESSAGE = 'organization audit encoding invariant failed';
  END IF;

  IF p_event_id IS NULL OR p_organization_id IS NULL OR p_registration_id IS NULL
     OR p_registration_failure_class IS NULL OR char_length(p_registration_failure_class) > 40
     OR p_registration_failure_class COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
     OR p_producer_key IS NULL OR char_length(p_producer_key) > 100
     OR p_producer_key COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
     OR p_stable_attempt_key IS NULL OR char_length(p_stable_attempt_key) > 255
     OR p_stable_attempt_key COLLATE "C" !~ '^[A-Za-z0-9][A-Za-z0-9._:/-]*$'
     OR p_event_type IS NULL OR char_length(p_event_type) > 160
     OR p_event_type COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
     OR p_event_version IS NULL OR p_event_version <= 0
     OR p_occurred_at IS NULL OR NOT isfinite(p_occurred_at)
     OR p_system_producer_key IS NULL OR char_length(p_system_producer_key) > 120
     OR p_system_producer_key COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
     OR p_system_producer_version IS NULL OR p_system_producer_version <= 0
     OR p_system_invocation_id IS NULL
     OR p_outcome IS NULL OR char_length(p_outcome) > 24
     OR p_outcome COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
     OR p_metadata IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid system organization audit append request';
  END IF;

  SELECT c.* INTO v_catalog FROM public.organization_audit_event_catalog AS c
   WHERE c.registration_id = p_registration_id
     AND c.failure_class = p_registration_failure_class COLLATE "C"
     AND c.producer_key = p_producer_key COLLATE "C"
     AND c.event_type = p_event_type COLLATE "C"
     AND c.event_version = p_event_version;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'AUE01', MESSAGE = 'organization audit event is not approved';
  END IF;

  IF public.audit_evidence_outcomes_well_formed(v_catalog.allowed_outcomes::text[]) IS DISTINCT FROM TRUE
     OR public.audit_evidence_metadata_keys_well_formed(v_catalog.allowed_metadata_keys::text[]) IS DISTINCT FROM TRUE
     OR public.audit_evidence_metadata_keys_well_formed(v_catalog.required_metadata_keys::text[]) IS DISTINCT FROM TRUE
     OR NOT (v_catalog.required_metadata_keys::text[] COLLATE "C" <@ v_catalog.allowed_metadata_keys::text[] COLLATE "C") THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit catalog projection';
  END IF;

  IF v_catalog.actor_type COLLATE "C" <> 'system' COLLATE "C"
     OR v_catalog.session_reference_mode COLLATE "C" <> 'forbidden' COLLATE "C"
     OR v_catalog.system_invocation_mode COLLATE "C" <> 'required' COLLATE "C"
     OR v_catalog.idempotency_mode COLLATE "C" <> 'required' COLLATE "C"
     OR v_catalog.system_producer_key COLLATE "C" IS DISTINCT FROM p_system_producer_key COLLATE "C"
     OR v_catalog.system_producer_version IS DISTINCT FROM p_system_producer_version THEN
    RAISE EXCEPTION USING ERRCODE = 'AUE01', MESSAGE = 'organization audit system producer is not approved';
  END IF;

  IF (v_catalog.target_reference_mode = 'forbidden' AND (p_target_type IS NOT NULL OR p_target_id IS NOT NULL))
     OR (v_catalog.target_reference_mode = 'required' AND (p_target_type IS NULL OR p_target_id IS NULL))
     OR (v_catalog.target_reference_mode = 'optional' AND ((p_target_type IS NULL) <> (p_target_id IS NULL)))
     OR (p_target_type IS NOT NULL AND (char_length(p_target_type) > 120
       OR p_target_type COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
       OR p_target_type COLLATE "C" IS DISTINCT FROM v_catalog.target_type COLLATE "C")) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit target reference';
  END IF;
  IF (v_catalog.correlation_mode = 'forbidden' AND p_correlation_id IS NOT NULL)
     OR (v_catalog.correlation_mode = 'required' AND p_correlation_id IS NULL)
     OR (v_catalog.causation_mode = 'forbidden' AND p_causation_id IS NOT NULL)
     OR (v_catalog.causation_mode = 'required' AND p_causation_id IS NULL) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit trace reference';
  END IF;
  IF (p_outcome COLLATE "C" = ANY (v_catalog.allowed_outcomes COLLATE "C")) IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit outcome';
  END IF;
  IF jsonb_typeof(p_metadata) COLLATE "C" <> 'object' COLLATE "C"
     OR pg_column_size(p_metadata) > v_catalog.metadata_max_bytes THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit metadata';
  END IF;
  SELECT COALESCE(array_agg(k ORDER BY k COLLATE "C"), ARRAY[]::text[])
    INTO v_metadata_keys FROM jsonb_object_keys(p_metadata) AS keys(k);
  IF NOT (v_metadata_keys COLLATE "C" <@ v_catalog.allowed_metadata_keys::text[] COLLATE "C")
     OR NOT (v_catalog.required_metadata_keys::text[] COLLATE "C" <@ v_metadata_keys COLLATE "C")
     OR EXISTS (SELECT 1 FROM jsonb_each(p_metadata) AS entry(k, value)
                 WHERE jsonb_typeof(entry.value) COLLATE "C"
                       NOT IN ('string' COLLATE "C", 'number' COLLATE "C", 'boolean' COLLATE "C")) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid organization audit metadata';
  END IF;

  INSERT INTO public.organization_audit_events (
    id, organization_id, registration_id, producer_key, event_type, event_version,
    occurred_at, actor_type, actor_user_id, actor_session_id, system_producer_key,
    system_producer_version, system_invocation_id, correlation_id, causation_id,
    target_type, target_id, outcome, idempotency_key, metadata
  ) VALUES (
    p_event_id, p_organization_id, p_registration_id, p_producer_key, p_event_type,
    p_event_version, p_occurred_at, 'system', NULL, NULL, p_system_producer_key,
    p_system_producer_version, p_system_invocation_id, p_correlation_id, p_causation_id,
    p_target_type, p_target_id, p_outcome, p_stable_attempt_key, p_metadata
  ) ON CONFLICT ON CONSTRAINT organization_audit_events_attempt_identity_unique DO NOTHING
  RETURNING id, organization_audit_events.recorded_at
    INTO v_inserted_id, v_inserted_recorded_at;

  IF v_inserted_id IS NOT NULL THEN
    RETURN QUERY SELECT v_inserted_id, v_inserted_recorded_at,
      'inserted_in_current_transaction'::varchar;
    RETURN;
  END IF;

  SELECT e.* INTO STRICT v_existing FROM public.organization_audit_events AS e
   WHERE e.organization_id = p_organization_id
     AND e.producer_key = p_producer_key COLLATE "C"
     AND e.idempotency_key = p_stable_attempt_key COLLATE "C";
  IF v_existing.event_type COLLATE "C" IS NOT DISTINCT FROM p_event_type COLLATE "C"
     AND v_existing.registration_id IS NOT DISTINCT FROM p_registration_id
     AND v_existing.event_version IS NOT DISTINCT FROM p_event_version
     AND v_existing.occurred_at IS NOT DISTINCT FROM p_occurred_at
     AND v_existing.actor_type COLLATE "C" = 'system' COLLATE "C"
     AND v_existing.actor_user_id IS NULL AND v_existing.actor_session_id IS NULL
     AND v_existing.system_producer_key COLLATE "C" IS NOT DISTINCT FROM p_system_producer_key COLLATE "C"
     AND v_existing.system_producer_version IS NOT DISTINCT FROM p_system_producer_version
     AND v_existing.system_invocation_id IS NOT DISTINCT FROM p_system_invocation_id
     AND v_existing.correlation_id IS NOT DISTINCT FROM p_correlation_id
     AND v_existing.causation_id IS NOT DISTINCT FROM p_causation_id
     AND v_existing.target_type COLLATE "C" IS NOT DISTINCT FROM p_target_type COLLATE "C"
     AND v_existing.target_id IS NOT DISTINCT FROM p_target_id
     AND v_existing.outcome COLLATE "C" IS NOT DISTINCT FROM p_outcome COLLATE "C"
     AND v_existing.metadata IS NOT DISTINCT FROM p_metadata THEN
    RETURN QUERY SELECT v_existing.id, v_existing.recorded_at,
      'matched_existing_in_current_snapshot'::varchar;
    RETURN;
  END IF;
  RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'organization audit replay conflict',
    CONSTRAINT = 'organization_audit_events_attempt_identity_unique';
END;
$_$;


--
-- Name: audit_evidence_bank_settlement_receipt_matches(uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, bigint, character varying, character varying, character varying, character varying, timestamp with time zone, bigint, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_bank_settlement_receipt_matches(p_event_id uuid, p_organization_id uuid, p_actor_id uuid, p_session_id uuid, p_correlation_id uuid, p_branch_id uuid, p_order_id uuid, p_payment_id uuid, p_payment_attempt_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_amount bigint, p_currency_code character varying, p_preparation_reference character varying, p_review_reference character varying, p_idempotency_key character varying, p_occurred_at timestamp with time zone, p_transaction_id bigint, p_reconciliation_case_id uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.organization_audit_events AS events
     WHERE events.id = p_event_id
       AND events.organization_id = p_organization_id
       AND events.producer_key = 'payments.pos_operations'
       AND events.event_type = 'payments.bank_settlement.confirmed'
       AND events.event_version = 1
       AND events.actor_type = 'human'
       AND events.actor_user_id = p_actor_id
       AND events.actor_session_id = p_session_id
       AND events.correlation_id = p_correlation_id
       AND events.causation_id IS NULL
       AND events.target_type = 'payments.payment_attempt'
       AND events.target_id = p_payment_attempt_id
       AND events.occurred_at = p_occurred_at
       AND events.outcome = 'succeeded'
       AND events.idempotency_key =
         'payments/bank_settlement_confirmed/' || p_payment_attempt_id || '/' ||
         encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex')
       AND events.metadata @> jsonb_build_object(
         'operation', 'bank_settlement_confirmed',
         'branch_reference', p_branch_id::text,
         'capability', p_capability,
         'authority_kind', p_authority_kind,
         'role_assignment_reference', p_role_assignment_reference::text,
         'employee_reference', COALESCE(p_employee_reference::text, 'none'),
         'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
         'authorization_reference', p_correlation_id::text,
         'order_reference', p_order_id::text,
         'payment_reference', p_payment_id::text,
         'payment_attempt_reference', p_payment_attempt_id::text,
         'method', 'bank_transfer',
         'amount', p_amount,
         'currency_code', p_currency_code,
         'preparation_dispatch_reference', p_preparation_reference,
         'payment_review_case_reference', p_review_reference,
         'reconciliation_case_reference', p_reconciliation_case_id::text
       )
       AND events.metadata->>'before_state_digest' = encode(
         sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex'
       )
       AND events.metadata->>'after_state_digest' = encode(
         sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex'
       )
       AND (events.metadata->>'after_state')::jsonb = jsonb_build_object(
         'status', 'succeeded',
         'requested_amount', p_amount,
         'confirmed_amount', p_amount,
         'currency_code', p_currency_code,
         'failure_code', NULL
       )
       AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296)
  );
$$;


--
-- Name: audit_evidence_catalog_receipt_matches(uuid, uuid, uuid, uuid, uuid, character varying, uuid, character varying, character varying, uuid, uuid, uuid, character varying, character varying, smallint, character varying, character varying, uuid, character varying, character varying, character varying, character varying, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_catalog_receipt_matches(p_event_id uuid, p_organization_id uuid, p_actor_id uuid, p_session_id uuid, p_correlation_id uuid, p_target_type character varying, p_target_id uuid, p_operation character varying, p_capability character varying, p_assurance_reference uuid, p_role_assignment_reference uuid, p_registration_id uuid, p_producer_key character varying, p_event_type character varying, p_event_version smallint, p_stable_attempt_key character varying, p_outcome character varying, p_mutation_attempt_id uuid, p_before_state_digest character varying, p_after_state_digest character varying, p_before_state character varying, p_after_state character varying, p_transaction_id bigint) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.organization_audit_events AS events
    WHERE events.id = p_event_id
      AND events.id = p_mutation_attempt_id
      AND events.organization_id = p_organization_id
      AND events.actor_user_id = p_actor_id
      AND events.actor_session_id = p_session_id
      AND events.correlation_id = p_correlation_id
      AND events.target_type = p_target_type
      AND events.target_id = p_target_id
      AND events.registration_id = p_registration_id
      AND events.producer_key = p_producer_key
      AND events.event_type = p_event_type
      AND events.event_version = p_event_version
      AND events.idempotency_key = p_stable_attempt_key
      AND events.outcome = p_outcome
      AND events.metadata->>'operation' = p_operation
      AND events.metadata->>'capability' = p_capability
      AND events.metadata->>'assurance_reference' = p_assurance_reference::text
      AND events.metadata->>'role_assignment_reference' = p_role_assignment_reference::text
      AND events.metadata->>'mutation_attempt_id' = p_mutation_attempt_id::text
      AND events.metadata->>'before_state' = p_before_state
      AND events.metadata->>'before_state_digest' = p_before_state_digest
      AND events.metadata->>'after_state' = p_after_state
      AND events.metadata->>'after_state_digest' = p_after_state_digest
      AND encode(sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex') =
        p_before_state_digest
      AND encode(sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex') =
        p_after_state_digest

  );
$$;


--
-- Name: audit_evidence_catalog_registration(character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_catalog_registration(p_target_type character varying) RETURNS TABLE(registration_id uuid, producer_key character varying, event_type character varying, event_version smallint)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT
    registrations.registration_id,
    registrations.producer_key,
    registrations.event_type,
    registrations.event_version
  FROM public.organization_audit_event_catalog AS registrations
  WHERE registrations.producer_key = 'catalog.commercial_administration'
    AND registrations.target_type = p_target_type
    AND registrations.event_version = 2
    AND 'succeeded' = ANY(registrations.allowed_outcomes);
$$;


--
-- Name: audit_evidence_find_catalog_append_receipt(uuid, uuid, character varying, uuid, character varying, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_find_catalog_append_receipt(p_organization_id uuid, p_actor_id uuid, p_target_type character varying, p_target_id uuid, p_operation character varying, p_stable_attempt_key character varying) RETURNS TABLE(event_id uuid, recorded_at timestamp with time zone, registration_id uuid, producer_key character varying, event_type character varying, event_version smallint, stable_attempt_key character varying)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT
    events.id,
    events.recorded_at,
    events.registration_id,
    events.producer_key,
    events.event_type,
    events.event_version,
    events.idempotency_key
  FROM public.organization_audit_events AS events
  JOIN public.organization_audit_event_catalog AS registrations
    ON registrations.registration_id = events.registration_id
  WHERE events.organization_id = p_organization_id
    AND events.actor_user_id = p_actor_id
    AND events.producer_key = 'catalog.commercial_administration'
    AND events.target_type = p_target_type
    AND events.target_id = p_target_id
    AND events.outcome = 'succeeded'
    AND events.idempotency_key = p_stable_attempt_key
    AND events.metadata->>'operation' = p_operation
    AND events.event_version = 2
    AND registrations.producer_key = events.producer_key
    AND registrations.event_type = events.event_type
    AND registrations.event_version = events.event_version
    AND registrations.target_type = events.target_type
    AND 'succeeded' = ANY(registrations.allowed_outcomes);
$$;


--
-- Name: audit_evidence_find_preparation_system_receipt(uuid, uuid, uuid, uuid, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_find_preparation_system_receipt(p_organization_id uuid, p_ticket_id uuid, p_dispatch_id uuid, p_outbox_event_id uuid, p_source_snapshot_fingerprint character varying) RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT events.id
    FROM public.organization_audit_events AS events
   WHERE public.audit_evidence_preparation_system_receipt_matches(
     events.id, p_organization_id, p_ticket_id, p_dispatch_id,
     p_outbox_event_id, p_source_snapshot_fingerprint, 0, false
   )
   ORDER BY events.recorded_at, events.id
   LIMIT 1;
$$;


--
-- Name: audit_evidence_metadata_keys_well_formed(text[]); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_metadata_keys_well_formed(p_values text[]) RETURNS boolean
    LANGUAGE sql IMMUTABLE PARALLEL SAFE
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
  SELECT p_values IS NOT NULL
     AND (
       (cardinality(p_values) = 0 AND array_ndims(p_values) IS NULL)
       OR (cardinality(p_values) > 0 AND array_ndims(p_values) = 1 AND array_lower(p_values, 1) = 1)
     )
     AND array_position(p_values, NULL) IS NULL
     AND NOT EXISTS (
       SELECT 1 FROM unnest(p_values) AS element(value)
        WHERE value COLLATE "C" !~ '^[a-z][a-z0-9_]*$'
     )
     AND NOT EXISTS (
       SELECT 1 FROM unnest(p_values) AS element(value)
        GROUP BY element.value COLLATE "C" HAVING count(*) > 1
     );
$_$;


--
-- Name: audit_evidence_order_transition_receipt_matches(uuid, uuid, uuid, uuid, uuid, uuid, uuid, character varying, character varying, character varying, uuid, uuid, uuid, character varying, jsonb, jsonb, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_order_transition_receipt_matches(p_event_id uuid, p_organization_id uuid, p_actor_id uuid, p_session_id uuid, p_correlation_id uuid, p_branch_id uuid, p_order_id uuid, p_operation character varying, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_idempotency_key character varying, p_before_state jsonb, p_after_state jsonb, p_transaction_id bigint) RETURNS TABLE(before_state_digest character varying, after_state_digest character varying)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT events.metadata->>'before_state_digest', events.metadata->>'after_state_digest'
      FROM public.organization_audit_events AS events
     WHERE events.id = p_event_id
       AND events.organization_id = p_organization_id
       AND events.actor_user_id = p_actor_id
       AND events.actor_session_id = p_session_id
       AND events.correlation_id = p_correlation_id
       AND events.target_type = 'orders.order'
       AND events.target_id = p_order_id
       AND events.producer_key = 'orders.pos_operations'
       AND events.event_version = 1
       AND events.event_type = CASE p_operation
         WHEN 'draft_create' THEN 'orders.order.created'
         WHEN 'item_add' THEN 'orders.order.item_added'
         WHEN 'item_update' THEN 'orders.order.item_quantity_changed'
         WHEN 'item_remove' THEN 'orders.order.item_removed'
         WHEN 'draft_reprice' THEN 'orders.order.draft_repriced'
         WHEN 'confirm' THEN 'orders.order.confirmed'
       END
       AND events.idempotency_key =
         'orders/' || p_operation || '/' || p_order_id || '/' ||
         encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex')
       AND events.outcome = 'succeeded'
       AND events.metadata->>'operation' = p_operation
       AND events.metadata->>'branch_reference' = p_branch_id::text
       AND events.metadata->>'capability' = p_capability
       AND events.metadata->>'authority_kind' = p_authority_kind
       AND events.metadata->>'role_assignment_reference' = p_role_assignment_reference::text
       AND events.metadata->>'employee_reference' = COALESCE(p_employee_reference::text, 'none')
       AND events.metadata->>'assurance_reference' = COALESCE(p_assurance_reference::text, 'none')
       AND events.metadata->>'authorization_reference' = p_correlation_id::text
       AND (events.metadata->>'before_state')::jsonb = p_before_state
       AND (events.metadata->>'after_state')::jsonb = p_after_state
       AND events.metadata->>'before_state_digest' = encode(
         sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex'
       )
       AND events.metadata->>'after_state_digest' = encode(
         sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex'
       )
       AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296);
$$;


--
-- Name: audit_evidence_outcomes_well_formed(text[]); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_outcomes_well_formed(p_values text[]) RETURNS boolean
    LANGUAGE sql IMMUTABLE PARALLEL SAFE
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
  SELECT p_values IS NOT NULL
     AND array_ndims(p_values) = 1
     AND array_lower(p_values, 1) = 1
     AND cardinality(p_values) > 0
     AND array_position(p_values, NULL) IS NULL
     AND NOT EXISTS (
       SELECT 1 FROM unnest(p_values) AS element(value)
        WHERE value COLLATE "C" !~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'
     )
     AND NOT EXISTS (
       SELECT 1 FROM unnest(p_values) AS element(value)
        GROUP BY element.value COLLATE "C" HAVING count(*) > 1
     );
$_$;


--
-- Name: audit_evidence_payment_settlement_receipt_matches(uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, character varying, character varying, character varying, character varying, character varying, uuid, uuid, uuid, bigint, character varying, character varying, character varying, character varying, character varying, character varying, timestamp with time zone, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_payment_settlement_receipt_matches(p_event_id uuid, p_organization_id uuid, p_actor_id uuid, p_session_id uuid, p_correlation_id uuid, p_branch_id uuid, p_order_id uuid, p_payment_id uuid, p_payment_attempt_id uuid, p_event_type character varying, p_operation character varying, p_outcome character varying, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_amount bigint, p_currency_code character varying, p_preparation_reference character varying, p_review_reference character varying, p_idempotency_key character varying, p_attempt_status character varying, p_failure_code character varying, p_occurred_at timestamp with time zone, p_transaction_id bigint) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT EXISTS (
    SELECT 1
      FROM public.organization_audit_events AS events
     WHERE events.id = p_event_id
       AND events.organization_id = p_organization_id
       AND events.producer_key = 'payments.pos_operations'
       AND events.event_type = p_event_type
       AND events.event_version = 1
       AND events.actor_type = 'human'
       AND events.actor_user_id = p_actor_id
       AND events.actor_session_id = p_session_id
       AND events.correlation_id = p_correlation_id
       AND events.causation_id IS NULL
       AND events.target_type = 'payments.payment_attempt'
       AND events.target_id = p_payment_attempt_id
       AND events.occurred_at = p_occurred_at
       AND events.outcome = p_outcome
       AND events.idempotency_key =
         'payments/' || p_operation || '/' || p_payment_attempt_id || '/' ||
         encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex')
       AND events.metadata @> jsonb_build_object(
         'operation', p_operation,
         'branch_reference', p_branch_id::text,
         'capability', p_capability,
         'authority_kind', p_authority_kind,
         'role_assignment_reference', p_role_assignment_reference::text,
         'employee_reference', COALESCE(p_employee_reference::text, 'none'),
         'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
         'authorization_reference', p_correlation_id::text,
         'order_reference', p_order_id::text,
         'payment_reference', p_payment_id::text,
         'payment_attempt_reference', p_payment_attempt_id::text,
         'method', 'cash',
         'amount', p_amount,
         'currency_code', p_currency_code,
         'preparation_dispatch_reference', p_preparation_reference,
         'payment_review_case_reference', p_review_reference
       )
       AND events.metadata->>'before_state_digest' = encode(
         sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex'
       )
       AND events.metadata->>'after_state_digest' = encode(
         sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex'
       )
       AND (events.metadata->>'after_state')::jsonb = jsonb_build_object(
         'status', p_attempt_status,
         'requested_amount', p_amount,
         'confirmed_amount', p_amount,
         'currency_code', p_currency_code,
         'failure_code', p_failure_code
       )
       AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296)
  );
$$;


--
-- Name: audit_evidence_preparation_human_receipt_matches(uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, character varying, character varying, character varying, uuid, uuid, uuid, character varying, jsonb, jsonb, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_preparation_human_receipt_matches(p_event_id uuid, p_organization_id uuid, p_actor_id uuid, p_session_id uuid, p_correlation_id uuid, p_branch_id uuid, p_ticket_id uuid, p_item_id uuid, p_operation character varying, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_idempotency_key character varying, p_before_state jsonb, p_after_state jsonb, p_transaction_id bigint) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.organization_audit_events AS events
     WHERE events.id = p_event_id
       AND events.organization_id = p_organization_id
       AND events.actor_type = 'human'
       AND events.actor_user_id = p_actor_id
       AND events.actor_session_id = p_session_id
       AND events.correlation_id = p_correlation_id
       AND events.producer_key = 'preparation.pos_operations'
       AND events.event_version = 1
       AND events.event_type = CASE p_operation
         WHEN 'item_start' THEN 'preparation.item.started'
         WHEN 'item_complete' THEN 'preparation.item.completed'
         WHEN 'ticket_complete' THEN 'preparation.ticket.completed'
       END
       AND events.target_type = CASE WHEN p_item_id IS NULL
         THEN 'preparation.ticket' ELSE 'preparation.item' END
       AND events.target_id = COALESCE(p_item_id, p_ticket_id)
       AND events.idempotency_key =
         'preparation/' || p_operation || '/' || p_ticket_id || '/' ||
         encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex')
       AND events.outcome = 'succeeded'
       AND events.metadata->>'operation' = p_operation
       AND events.metadata->>'branch_reference' = p_branch_id::text
       AND events.metadata->>'ticket_reference' = p_ticket_id::text
       AND events.metadata->>'item_reference' = COALESCE(p_item_id::text, 'none')
       AND events.metadata->>'capability' = p_capability
       AND events.metadata->>'authority_kind' = p_authority_kind
       AND events.metadata->>'role_assignment_reference' = p_role_assignment_reference::text
       AND events.metadata->>'employee_reference' = COALESCE(p_employee_reference::text, 'none')
       AND events.metadata->>'assurance_reference' = COALESCE(p_assurance_reference::text, 'none')
       AND events.metadata->>'authorization_reference' = p_correlation_id::text
       AND (events.metadata->>'before_state')::jsonb = p_before_state
       AND (events.metadata->>'after_state')::jsonb = p_after_state
       AND events.metadata->>'before_state_digest' = encode(
         sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex'
       )
       AND events.metadata->>'after_state_digest' = encode(
         sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex'
       )
       AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296)
  );
$$;


--
-- Name: audit_evidence_preparation_system_receipt_matches(uuid, uuid, uuid, uuid, uuid, character varying, bigint, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_preparation_system_receipt_matches(p_event_id uuid, p_organization_id uuid, p_ticket_id uuid, p_dispatch_id uuid, p_outbox_event_id uuid, p_source_snapshot_fingerprint character varying, p_transaction_id bigint, p_require_current_transaction boolean) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.organization_audit_events AS events
     WHERE events.id = p_event_id
       AND events.organization_id = p_organization_id
       AND events.actor_type = 'system'
       AND events.actor_user_id IS NULL
       AND events.actor_session_id IS NULL
       AND events.system_producer_key = 'preparation.dispatch_consumer'
       AND events.system_producer_version = 1
       AND events.system_invocation_id = p_outbox_event_id
       AND events.producer_key = 'preparation.dispatch_consumer'
       AND events.event_type = 'preparation.ticket.created'
       AND events.event_version = 1
       AND events.target_type = 'preparation.ticket'
       AND events.target_id = p_ticket_id
       AND events.correlation_id = p_dispatch_id
       AND events.causation_id = p_outbox_event_id
       AND events.outcome = 'succeeded'
       AND events.metadata->>'operation' = 'ticket_create'
       AND events.metadata->>'dispatch_reference' = p_dispatch_id::text
       AND events.metadata->>'outbox_event_reference' = p_outbox_event_id::text
       AND events.metadata->>'source_snapshot_fingerprint' = p_source_snapshot_fingerprint
       AND (
         NOT p_require_current_transaction
         OR events.xmin::text::bigint = mod(p_transaction_id, 4294967296)
       )
  );
$$;


--
-- Name: audit_evidence_reject_row_mutation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_evidence_reject_row_mutation() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  RAISE EXCEPTION 'Organization audit evidence is append-only' USING ERRCODE = '23514';
END;
$$;


--
-- Name: capture_order_audit_transition(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.capture_order_audit_transition() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner name;
  context_record public.order_commercial_transition_contexts%ROWTYPE;
  expected_operation varchar;
  old_state jsonb;
  new_state jsonb;
BEGIN
  SELECT roles.rolname INTO table_owner
    FROM pg_class AS tables
    JOIN pg_roles AS roles ON roles.oid = tables.relowner
   WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    expected_operation := 'draft_create';
    old_state := 'null'::jsonb;
    new_state := jsonb_build_object(
      'status', NEW.status, 'total_amount', NEW.total_amount,
      'currency_code', NEW.currency_code, 'order_version', NEW.lock_version,
      'item_count', 0
    );
  ELSIF NEW.status = 'confirmed' AND OLD.status = 'draft' THEN
    expected_operation := 'confirm';
    old_state := jsonb_build_object(
      'status', OLD.status, 'total_amount', OLD.total_amount,
      'currency_code', OLD.currency_code, 'order_version', OLD.lock_version,
      'item_count', (SELECT count(*) FROM public.order_items WHERE order_id = OLD.id)
    );
    new_state := jsonb_build_object(
      'status', NEW.status, 'total_amount', NEW.total_amount,
      'currency_code', NEW.currency_code, 'order_version', NEW.lock_version,
      'item_count', (SELECT count(*) FROM public.order_items WHERE order_id = NEW.id)
    );
  ELSE
    IF EXISTS (
      SELECT 1
        FROM public.order_commercial_transition_contexts AS contexts
       WHERE contexts.backend_pid = pg_backend_pid()
         AND contexts.transaction_id = txid_current()
         AND contexts.operation_type = 'draft_create'
         AND contexts.authorization_locked
         AND contexts.completed_at IS NULL
    ) THEN
      RAISE EXCEPTION 'Draft creation cannot resolve through an existing Order'
        USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  SELECT * INTO STRICT context_record
    FROM public.order_commercial_transition_contexts
   WHERE backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND operation_type = expected_operation
     AND order_id = NEW.id
     AND branch_id = NEW.branch_id
     AND (TG_OP <> 'INSERT' OR actor_id = NEW.created_by_actor_id)
     AND authorization_locked
     AND completed_at IS NULL;

  IF expected_operation = 'draft_create' AND (
    NEW.creation_idempotency_key <> context_record.idempotency_key
    OR NEW.creation_request_fingerprint <> context_record.request_fingerprint
    OR NEW.commercial_schema_version <> 2
    OR NEW.status <> 'draft'
    OR NEW.total_amount <> 0
    OR NEW.lock_version <> 0
  ) THEN
    RAISE EXCEPTION 'Draft creation does not match its authorized Audit context'
      USING ERRCODE = '42501';
  ELSIF expected_operation = 'confirm' AND (
    NEW.confirmation_idempotency_key <> context_record.idempotency_key
    OR NEW.confirmation_request_fingerprint <> context_record.request_fingerprint
  ) THEN
    RAISE EXCEPTION 'Order confirmation does not match its authorized Audit context'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.order_commercial_transition_contexts
     SET before_state = old_state, after_state = new_state
   WHERE id = context_record.id;
  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'One exact Order Audit transition context is required'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: capture_order_commercial_transition(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.capture_order_commercial_transition() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner name;
  context_record public.order_commercial_transition_contexts%ROWTYPE;
  sequence_number integer;
  old_state jsonb;
  new_state jsonb;
BEGIN
  SELECT roles.rolname INTO table_owner
    FROM pg_class AS tables
    JOIN pg_roles AS roles ON roles.oid = tables.relowner
   WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  IF ROW(
    OLD.variant_id, OLD.price_version_id, OLD.publication_decision_reference,
    OLD.quote_evidence_fingerprint, OLD.unit_price_amount, OLD.currency_code,
    OLD.quantity, OLD.line_total_amount, OLD.menu_revision,
    OLD.category_id, OLD.category_name_snapshot,
    OLD.product_id, OLD.product_name_snapshot,
    OLD.variant_name_snapshot, OLD.modifier_snapshot,
    OLD.quote_evaluated_at, OLD.quote_accepted_at
  ) IS NOT DISTINCT FROM ROW(
    NEW.variant_id, NEW.price_version_id, NEW.publication_decision_reference,
    NEW.quote_evidence_fingerprint, NEW.unit_price_amount, NEW.currency_code,
    NEW.quantity, NEW.line_total_amount, NEW.menu_revision,
    NEW.category_id, NEW.category_name_snapshot,
    NEW.product_id, NEW.product_name_snapshot,
    NEW.variant_name_snapshot, NEW.modifier_snapshot,
    NEW.quote_evaluated_at, NEW.quote_accepted_at
  ) THEN
    RETURN NEW;
  END IF;

  SELECT * INTO STRICT context_record
    FROM public.order_commercial_transition_contexts
   WHERE backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND authorization_locked
     AND completed_at IS NULL;
  IF context_record.order_id <> NEW.order_id OR context_record.branch_id <> (
    SELECT branch_id FROM public.orders WHERE id = NEW.order_id
  ) OR (context_record.order_item_id IS NOT NULL
    AND context_record.order_item_id <> NEW.id) THEN
    RAISE EXCEPTION 'Order commercial transition scope mismatch' USING ERRCODE = '42501';
  END IF;

  IF context_record.operation_type = 'item_update' AND (
    OLD.quantity = NEW.quantity
    OR ROW(
      OLD.variant_id, OLD.price_version_id, OLD.publication_decision_reference,
      OLD.quote_evidence_fingerprint, OLD.unit_price_amount, OLD.currency_code,
      OLD.menu_revision, OLD.category_id, OLD.product_id, OLD.modifier_snapshot,
      OLD.category_name_snapshot, OLD.product_name_snapshot,
      OLD.variant_name_snapshot, OLD.quote_evaluated_at, OLD.quote_accepted_at
    ) IS DISTINCT FROM ROW(
      NEW.variant_id, NEW.price_version_id, NEW.publication_decision_reference,
      NEW.quote_evidence_fingerprint, NEW.unit_price_amount, NEW.currency_code,
      NEW.menu_revision, NEW.category_id, NEW.product_id, NEW.modifier_snapshot,
      NEW.category_name_snapshot, NEW.product_name_snapshot,
      NEW.variant_name_snapshot, NEW.quote_evaluated_at, NEW.quote_accepted_at
    )
  ) THEN
    RAISE EXCEPTION 'Quantity operation cannot replace accepted Catalog terms'
      USING ERRCODE = '42501';
  ELSIF context_record.operation_type = 'draft_reprice' AND OLD.quantity <> NEW.quantity THEN
    RAISE EXCEPTION 'Repricing operation cannot change quantity' USING ERRCODE = '42501';
  END IF;

  IF NOT public.order_catalog_terms_are_eligible(
    context_record.organization_id, context_record.branch_id, NEW,
    true
  ) THEN
    RAISE EXCEPTION 'Order transition requires eligible published Catalog evidence'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(MAX(acceptance_sequence), 0) + 1 INTO sequence_number
    FROM public.order_repricing_acceptances
   WHERE order_item_id = NEW.id;

  old_state := jsonb_build_object(
    'item_id', OLD.id, 'variant_id', OLD.variant_id,
    'price_version_id', OLD.price_version_id,
    'publication_decision_reference', OLD.publication_decision_reference,
    'evidence_fingerprint', OLD.quote_evidence_fingerprint,
    'quantity', OLD.quantity, 'unit_price_amount', OLD.unit_price_amount,
    'line_total_amount', OLD.line_total_amount, 'currency_code', OLD.currency_code
  );
  new_state := jsonb_build_object(
    'item_id', NEW.id, 'variant_id', NEW.variant_id,
    'price_version_id', NEW.price_version_id,
    'publication_decision_reference', NEW.publication_decision_reference,
    'evidence_fingerprint', NEW.quote_evidence_fingerprint,
    'quantity', NEW.quantity, 'unit_price_amount', NEW.unit_price_amount,
    'line_total_amount', NEW.line_total_amount, 'currency_code', NEW.currency_code
  );

  INSERT INTO public.order_commercial_transition_attempts (
    id, context_id, branch_id, order_id, order_item_id, acceptance_sequence,
    item_created_at, before_variant_id, after_variant_id,
    before_price_version_id, after_price_version_id,
    before_evidence_fingerprint, after_evidence_fingerprint,
    before_unit_price_amount, after_unit_price_amount,
    before_publication_decision_reference, after_publication_decision_reference,
    before_currency_code, after_currency_code, before_quantity, after_quantity,
    before_line_total_amount, after_line_total_amount, before_state, after_state, captured_at
  ) VALUES (
    gen_random_uuid(), context_record.id, context_record.branch_id, NEW.order_id, NEW.id,
    sequence_number, NEW.created_at, OLD.variant_id, NEW.variant_id,
    OLD.price_version_id, NEW.price_version_id,
    OLD.quote_evidence_fingerprint, NEW.quote_evidence_fingerprint,
    OLD.unit_price_amount, NEW.unit_price_amount,
    OLD.publication_decision_reference, NEW.publication_decision_reference,
    OLD.currency_code, NEW.currency_code, OLD.quantity, NEW.quantity,
    OLD.line_total_amount, NEW.line_total_amount, old_state, new_state, statement_timestamp()
  );
  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'One exact Order commercial transition context is required'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: capture_order_item_removal(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.capture_order_item_removal() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner name;
  context_record public.order_commercial_transition_contexts%ROWTYPE;
BEGIN
  SELECT roles.rolname INTO table_owner
    FROM pg_class AS tables
    JOIN pg_roles AS roles ON roles.oid = tables.relowner
   WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN OLD;
  END IF;

  SELECT * INTO STRICT context_record
    FROM public.order_commercial_transition_contexts
   WHERE backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND operation_type = 'item_remove'
     AND order_id = OLD.order_id
     AND order_item_id = OLD.id
     AND authorization_locked
     AND completed_at IS NULL;
  UPDATE public.order_commercial_transition_contexts
     SET before_state = jsonb_build_object(
           'item_id', OLD.id, 'variant_id', OLD.variant_id,
           'price_version_id', OLD.price_version_id,
           'publication_decision_reference', OLD.publication_decision_reference,
           'evidence_fingerprint', OLD.quote_evidence_fingerprint,
           'quantity', OLD.quantity, 'unit_price_amount', OLD.unit_price_amount,
           'line_total_amount', OLD.line_total_amount, 'currency_code', OLD.currency_code
         ),
         after_state = 'null'::jsonb
   WHERE id = context_record.id;
  RETURN OLD;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'One exact Order Item removal context is required'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: capture_preparation_settlement_context(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.capture_preparation_settlement_context() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_order public.orders%ROWTYPE;
  v_transition public.payment_settlement_transition_contexts%ROWTYPE;
  v_owner name;
  v_organization_id uuid;
  v_attempt_id uuid;
BEGIN
  IF OLD.funding_status = 'fully_paid' OR NEW.funding_status <> 'fully_paid' THEN
    RETURN NEW;
  END IF;
  IF NEW.attempt_activity <> 'idle'
     OR NEW.successful_amount IS DISTINCT FROM NEW.target_amount
     OR NEW.fully_settled_at IS NULL THEN
    RAISE EXCEPTION 'Exact successful Payment settlement evidence is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_get_userbyid(relations.relowner) INTO STRICT v_owner
    FROM pg_class AS relations WHERE relations.oid = 'public.payments'::regclass;
  IF session_user = v_owner OR pg_has_role(session_user, v_owner, 'MEMBER') THEN
    SELECT * INTO STRICT v_order FROM public.orders AS orders
     WHERE orders.id = NEW.order_id FOR SHARE;
    IF v_order.status <> 'confirmed'
       OR v_order.payment_expires_at IS NULL
       OR NEW.fully_settled_at >= v_order.payment_expires_at THEN
      RETURN NEW;
    END IF;
    SELECT brands.organization_id INTO STRICT v_organization_id
      FROM public.branches AS branches
      JOIN public.brands AS brands ON brands.id = branches.brand_id
     WHERE branches.id = v_order.branch_id FOR SHARE OF branches, brands;
    SELECT attempts.id INTO STRICT v_attempt_id
      FROM public.payment_attempts AS attempts
     WHERE attempts.payment_id = NEW.id
       AND attempts.status = 'succeeded'
       AND attempts.requested_amount = NEW.target_amount
       AND attempts.confirmed_amount = NEW.target_amount
       AND attempts.currency_code = NEW.currency_code
       AND attempts.confirmed_at = NEW.fully_settled_at;
    INSERT INTO public.preparation_settlement_contexts (
      id, backend_pid, transaction_id, organization_id, branch_id, order_id,
      payment_id, payment_attempt_id, settled_at, opened_at
    ) VALUES (
      gen_random_uuid(), pg_backend_pid(), txid_current(), v_organization_id,
      v_order.branch_id, v_order.id, NEW.id, v_attempt_id,
      NEW.fully_settled_at, clock_timestamp()
    );
    RETURN NEW;
  END IF;

  SELECT * INTO STRICT v_transition
    FROM public.payment_settlement_transition_contexts AS contexts
   WHERE contexts.backend_pid = pg_backend_pid()
     AND contexts.transaction_id = txid_current()
     AND contexts.payment_id = NEW.id
     AND contexts.payment_attempt_id IN (
       SELECT attempts.id FROM public.payment_attempts AS attempts
        WHERE attempts.payment_id = NEW.id
          AND attempts.status = 'succeeded'
          AND attempts.confirmed_at = NEW.fully_settled_at
     )
     AND contexts.expected_attempt_status = 'succeeded'
     AND contexts.applied_at IS NOT NULL
     AND contexts.completed_at IS NULL
   FOR SHARE;
  SELECT * INTO STRICT v_order FROM public.orders AS orders
   WHERE orders.id = NEW.order_id FOR SHARE;
  IF v_order.status <> 'confirmed'
     OR v_order.payment_expires_at IS NULL
     OR NEW.fully_settled_at >= v_order.payment_expires_at THEN
    RETURN NEW;
  END IF;
  INSERT INTO public.preparation_settlement_contexts (
    id, backend_pid, transaction_id, organization_id, branch_id, order_id,
    payment_id, payment_attempt_id, payment_transition_context_id,
    settled_at, opened_at
  ) VALUES (
    gen_random_uuid(), pg_backend_pid(), txid_current(), v_transition.organization_id,
    v_transition.branch_id, v_order.id, NEW.id, v_transition.payment_attempt_id,
    v_transition.id, NEW.fully_settled_at, clock_timestamp()
  );
  RETURN NEW;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'Verified successful Payment transition is required for Preparation'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: catalog_append_runtime_audit(uuid, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_append_runtime_audit(p_context_id uuid, p_reason character varying) RETURNS TABLE(event_id uuid, recorded_at timestamp with time zone, disposition character varying, registration_id uuid, producer_key character varying, event_type character varying, event_version smallint, stable_attempt_key character varying)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
  pending_record public.catalog_runtime_pending_audits%ROWTYPE;
BEGIN
  IF p_reason IS NULL OR length(p_reason) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'Catalog Audit reason is invalid' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO STRICT context_record
  FROM public.catalog_runtime_mutation_contexts
  WHERE id = p_context_id
    AND backend_pid = pg_backend_pid()
    AND transaction_id = txid_current();
  SELECT pending.* INTO STRICT pending_record
  FROM public.catalog_runtime_pending_audits AS pending
  WHERE pending.context_id = context_record.id
    AND pending.transaction_id = context_record.transaction_id
    AND pending.row_count > 0
    AND pending.registration_id IS NOT NULL
    AND pending.stable_attempt_key IS NOT NULL
    AND pending.before_state_digest IS NOT NULL
    AND pending.after_state_digest IS NOT NULL
    AND NOT pending.audited
    AND pending.event_id IS NULL;
  IF NOT public.catalog_runtime_authorization_is_current(context_record.id) THEN
    RAISE EXCEPTION 'Catalog runtime authorization is stale' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    appended.event_id,
    appended.recorded_at,
    appended.disposition,
    pending_record.registration_id,
    pending_record.producer_key,
    pending_record.event_type,
    pending_record.event_version,
    pending_record.stable_attempt_key
  FROM public.audit_evidence_append_organization_event(
    context_record.id,
    context_record.organization_id,
    pending_record.registration_id,
    'security_critical'::varchar,
    pending_record.producer_key,
    pending_record.stable_attempt_key,
    pending_record.event_type,
    pending_record.event_version,
    context_record.opened_at,
    context_record.actor_id,
    context_record.session_id,
    context_record.correlation_id,
    NULL::uuid,
    pending_record.target_type,
    pending_record.target_id,
    pending_record.outcome,
    jsonb_build_object(
      'operation', pending_record.operation,
      'brand_reference', context_record.brand_id::text,
      'branch_reference', COALESCE(context_record.branch_id::text, 'none'),
      'capability', context_record.capability,
      'assurance_reference', context_record.assurance_reference::text,
      'role_assignment_reference', context_record.role_assignment_reference::text,
      'mutation_attempt_id', context_record.id::text,
      'before_state', pending_record.before_state::text,
      'before_state_digest', pending_record.before_state_digest,
      'after_state', pending_record.after_state::text,
      'after_state_digest', pending_record.after_state_digest,
      'reason', p_reason
    )
  ) AS appended;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'Catalog Audit append requires one exact pending mutation'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: catalog_capture_runtime_mutation_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_capture_runtime_mutation_evidence() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner varchar;
  context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
  pending_record public.catalog_runtime_pending_audits%ROWTYPE;
  registration_record record;
  row_target_type varchar;
  row_target_id uuid := (to_jsonb(NEW)->>'id')::uuid;
  old_state jsonb;
  new_state jsonb;
  row_entry jsonb;
  complete_rows jsonb;
  before_envelope jsonb;
  after_envelope jsonb;
  stable_key varchar;
BEGIN
  SELECT roles.rolname INTO table_owner
  FROM pg_class AS tables
  JOIN pg_roles AS roles ON roles.oid = tables.relowner
  WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  SELECT * INTO STRICT context_record
  FROM public.catalog_runtime_mutation_contexts
  WHERE backend_pid = pg_backend_pid() AND transaction_id = txid_current();
  SELECT * INTO STRICT pending_record
  FROM public.catalog_runtime_pending_audits
  WHERE context_id = context_record.id;

  row_target_type := CASE TG_TABLE_NAME
    WHEN 'categories' THEN 'catalog.category'
    WHEN 'products' THEN 'catalog.product'
    WHEN 'product_variants' THEN 'catalog.variant'
    WHEN 'catalog_modifier_groups' THEN 'catalog.modifier_group'
    WHEN 'catalog_modifier_options' THEN 'catalog.modifier_option'
    WHEN 'catalog_modifier_applications' THEN 'catalog.modifier_application'
    WHEN 'catalog_price_versions' THEN 'catalog.price_version'
    WHEN 'catalog_branch_assortments' THEN 'catalog.branch_assortment'
    WHEN 'catalog_branch_menus' THEN 'catalog.branch_menu'
    ELSE NULL
  END;
  IF row_target_type IS NULL THEN
    RAISE EXCEPTION 'Catalog mutation evidence table is unsupported' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(pending_record.row_evidence) AS entries(entry)
    WHERE entries.entry->>'table_name' = TG_TABLE_NAME
      AND entries.entry->>'target_id' = row_target_id::text
  ) THEN
    RAISE EXCEPTION 'Duplicate Catalog row mutation evidence is forbidden' USING ERRCODE = '42501';
  END IF;

  IF context_record.operation = 'assortment_upsert' THEN
    IF pending_record.row_count >= 2
      OR TG_TABLE_NAME NOT IN ('catalog_branch_assortments', 'catalog_branch_menus')
      OR (TG_TABLE_NAME = 'catalog_branch_assortments' AND row_target_id <> pending_record.target_id)
      OR (TG_TABLE_NAME = 'catalog_branch_menus' AND (to_jsonb(NEW)->>'branch_id')::uuid
        IS DISTINCT FROM context_record.branch_id) THEN
      RAISE EXCEPTION 'Invalid Assortment mutation row set' USING ERRCODE = '42501';
    END IF;
  ELSIF pending_record.row_count <> 0
    OR row_target_type <> pending_record.target_type
    OR row_target_id <> pending_record.target_id THEN
    RAISE EXCEPTION 'Catalog operation may mutate only its exact target row' USING ERRCODE = '42501';
  END IF;

  old_state := CASE WHEN TG_OP = 'INSERT' THEN 'null'::jsonb ELSE
    to_jsonb(OLD) - ARRAY['created_at', 'updated_at']::text[]
  END;
  new_state := to_jsonb(NEW) - ARRAY['created_at', 'updated_at']::text[];
  row_entry := jsonb_build_object(
    'table_name', TG_TABLE_NAME,
    'target_type', row_target_type,
    'target_id', row_target_id,
    'before_state', old_state,
    'after_state', new_state
  );
  complete_rows := pending_record.row_evidence || jsonb_build_array(row_entry);

  SELECT jsonb_agg(
    jsonb_build_object(
      'table_name', entry->>'table_name',
      'target_type', entry->>'target_type',
      'target_id', entry->>'target_id',
      'state', entry->'before_state'
    ) ORDER BY entry->>'table_name', entry->>'target_id'
  ) INTO before_envelope
  FROM jsonb_array_elements(complete_rows) AS rows(entry);
  SELECT jsonb_agg(
    jsonb_build_object(
      'table_name', entry->>'table_name',
      'target_type', entry->>'target_type',
      'target_id', entry->>'target_id',
      'state', entry->'after_state'
    ) ORDER BY entry->>'table_name', entry->>'target_id'
  ) INTO after_envelope
  FROM jsonb_array_elements(complete_rows) AS rows(entry);

  IF context_record.operation = 'price_create' THEN
    stable_key := 'catalog.price.create/' || pending_record.target_id || '/' ||
      (to_jsonb(NEW)->>'creation_request_id');
  ELSIF NOT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(complete_rows) AS evidence(entry)
    WHERE evidence.entry->'before_state' IS DISTINCT FROM evidence.entry->'after_state'
  ) THEN
    stable_key := 'catalog.' || context_record.operation || '/' || pending_record.target_id ||
      '/noop/' || context_record.id;
  ELSE
    SELECT 'catalog.' || context_record.operation || '/' || pending_record.target_id || '/' ||
      COALESCE(evidence.entry->'after_state'->>'lock_version', '0')
    INTO stable_key
    FROM jsonb_array_elements(complete_rows) AS evidence(entry)
    WHERE evidence.entry->>'target_id' = pending_record.target_id::text;
  END IF;

  SELECT * INTO STRICT registration_record
  FROM public.audit_evidence_catalog_registration(pending_record.target_type);

  UPDATE public.catalog_runtime_pending_audits
  SET transaction_id = context_record.transaction_id,
      registration_id = registration_record.registration_id,
      producer_key = registration_record.producer_key,
      event_type = registration_record.event_type,
      event_version = registration_record.event_version,
      outcome = 'succeeded',
      stable_attempt_key = stable_key,
      row_evidence = complete_rows,
      row_count = jsonb_array_length(complete_rows),
      before_state = before_envelope,
      before_state_digest = encode(sha256(convert_to(before_envelope::text, 'UTF8')), 'hex'),
      after_state = after_envelope,
      after_state_digest = encode(sha256(convert_to(after_envelope::text, 'UTF8')), 'hex')
  WHERE id = pending_record.id AND NOT audited AND event_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Catalog mutation evidence cannot be extended' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'Every Catalog row mutation requires one exact evidence envelope'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: catalog_complete_runtime_mutation(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_complete_runtime_mutation(p_context_id uuid, p_event_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
  pending_record public.catalog_runtime_pending_audits%ROWTYPE;
  assortment_rows integer;
  menu_rows integer;
BEGIN
  SELECT * INTO STRICT context_record
  FROM public.catalog_runtime_mutation_contexts
  WHERE id = p_context_id
    AND backend_pid = pg_backend_pid()
    AND transaction_id = txid_current();
  IF NOT public.catalog_runtime_authorization_is_current(context_record.id) THEN
    RAISE EXCEPTION 'Catalog runtime authorization is stale' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO pending_record
  FROM public.catalog_runtime_pending_audits
  WHERE context_id = p_context_id;
  IF NOT FOUND THEN
    IF context_record.operation = 'price_create' AND EXISTS (
      SELECT 1
      FROM public.catalog_price_versions AS prices
      JOIN LATERAL public.audit_evidence_find_catalog_append_receipt(
        context_record.organization_id,
        context_record.actor_id,
        'catalog.price_version',
        prices.id,
        'price_create',
        'catalog.price.create/' || prices.id || '/' || prices.creation_request_id
      ) AS receipts ON receipts.event_id = p_event_id
      WHERE prices.organization_id = context_record.organization_id
        AND prices.brand_id = context_record.brand_id
        AND prices.branch_id = context_record.branch_id
        AND prices.created_by_actor_id = context_record.actor_id
        AND prices.creation_request_id = context_record.replay_key
    ) THEN
      DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = p_context_id;
      RETURN;
    END IF;
    RAISE EXCEPTION 'Catalog completion requires mutation evidence or an exact actor-bound replay'
      USING ERRCODE = '42501';
  END IF;
  IF pending_record.audited OR pending_record.event_id IS DISTINCT FROM p_event_id THEN
    RAISE EXCEPTION 'Catalog mutation evidence is not bound to this Audit event'
      USING ERRCODE = '42501';
  END IF;

  SELECT
    count(*) FILTER (WHERE entry->>'table_name' = 'catalog_branch_assortments'),
    count(*) FILTER (WHERE entry->>'table_name' = 'catalog_branch_menus')
  INTO assortment_rows, menu_rows
  FROM jsonb_array_elements(pending_record.row_evidence) AS rows(entry);
  IF context_record.operation = 'assortment_upsert' THEN
    IF assortment_rows <> 1 OR menu_rows NOT IN (0, 1)
      OR pending_record.row_count <> assortment_rows + menu_rows
      OR (menu_rows = 0 AND NOT EXISTS (
        SELECT 1
        FROM public.catalog_branch_menus AS menus
        WHERE menus.organization_id = context_record.organization_id
          AND menus.brand_id = context_record.brand_id
          AND menus.branch_id = context_record.branch_id
          AND menus.publication_status = 'draft'
      )) THEN
      RAISE EXCEPTION 'Assortment audit envelope is incomplete or contains unexpected rows'
        USING ERRCODE = '42501';
    END IF;
  ELSIF pending_record.row_count <> 1 THEN
    RAISE EXCEPTION 'Catalog audit envelope must contain one exact row'
      USING ERRCODE = '42501';
  END IF;

  IF NOT public.audit_evidence_catalog_receipt_matches(
    p_event_id,
    context_record.organization_id,
    context_record.actor_id,
    context_record.session_id,
    context_record.correlation_id,
    pending_record.target_type,
    pending_record.target_id,
    pending_record.operation,
    context_record.capability,
    context_record.assurance_reference,
    context_record.role_assignment_reference,
    pending_record.registration_id,
    pending_record.producer_key,
    pending_record.event_type,
    pending_record.event_version,
    pending_record.stable_attempt_key,
    pending_record.outcome,
    context_record.id,
    pending_record.before_state_digest,
    pending_record.after_state_digest,
    pending_record.before_state::text,
    pending_record.after_state::text,
    pending_record.transaction_id
  ) THEN
    RAISE EXCEPTION 'Exact current-transaction Catalog audit evidence is required'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.catalog_runtime_pending_audits
  SET audited = true
  WHERE id = pending_record.id AND NOT audited AND event_id = p_event_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Catalog mutation evidence completion is one-time'
      USING ERRCODE = '42501';
  END IF;
END;
$$;


--
-- Name: catalog_enforce_category_initial_status(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_enforce_category_initial_status() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.lifecycle_status <> 'draft' THEN
    RAISE EXCEPTION 'Category must be created in Draft'
      USING ERRCODE = '23514', CONSTRAINT = 'categories_initial_lifecycle_draft';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: catalog_enforce_category_transition(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_enforce_category_transition() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.lifecycle_status IS NOT DISTINCT FROM OLD.lifecycle_status THEN
    RETURN NEW;
  END IF;

  IF NOT (
    (OLD.lifecycle_status = 'draft' AND NEW.lifecycle_status IN ('active', 'archived'))
    OR (OLD.lifecycle_status = 'active' AND NEW.lifecycle_status IN ('inactive', 'archived'))
    OR (OLD.lifecycle_status = 'inactive' AND NEW.lifecycle_status IN ('active', 'archived'))
    OR (OLD.lifecycle_status = 'archived' AND NEW.lifecycle_status = 'inactive')
  ) THEN
    RAISE EXCEPTION 'Category lifecycle transition is prohibited'
      USING ERRCODE = '23514', CONSTRAINT = 'categories_lifecycle_transition_allowed';
  END IF;

  RETURN NEW;
END;
$$;


--
-- Name: catalog_enforce_variant_initial_status(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_enforce_variant_initial_status() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.lifecycle_status <> 'draft' THEN
    RAISE EXCEPTION 'Variant must be created in Draft'
      USING ERRCODE = '23514', CONSTRAINT = 'product_variants_initial_lifecycle_draft';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: catalog_enforce_variant_transition(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_enforce_variant_transition() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.lifecycle_status IS NOT DISTINCT FROM OLD.lifecycle_status THEN
    RETURN NEW;
  END IF;

  IF NOT (
    (OLD.lifecycle_status = 'draft' AND NEW.lifecycle_status IN ('active', 'archived'))
    OR (OLD.lifecycle_status = 'active' AND NEW.lifecycle_status IN ('inactive', 'archived'))
    OR (OLD.lifecycle_status = 'inactive' AND NEW.lifecycle_status IN ('active', 'archived'))
    OR (OLD.lifecycle_status = 'archived' AND NEW.lifecycle_status = 'inactive')
  ) THEN
    RAISE EXCEPTION 'Variant lifecycle transition is prohibited'
      USING ERRCODE = '23514', CONSTRAINT = 'product_variants_lifecycle_transition_allowed';
  END IF;

  IF (NEW.lifecycle_status = 'archived' OR
      (OLD.lifecycle_status = 'archived' AND NEW.lifecycle_status = 'inactive'))
    AND (NEW.is_default IS DISTINCT FROM OLD.is_default
      OR NEW.customer_visible IS DISTINCT FROM OLD.customer_visible) THEN
    RAISE EXCEPTION 'Variant Archive or Restore must preserve flags'
      USING ERRCODE = '23514', CONSTRAINT = 'product_variants_lifecycle_transition_allowed';
  END IF;

  RETURN NEW;
END;
$$;


--
-- Name: catalog_guard_runtime_mutation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_guard_runtime_mutation() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner varchar;
  context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
  new_row jsonb := to_jsonb(NEW);
  old_row jsonb := CASE WHEN TG_OP = 'UPDATE' THEN to_jsonb(OLD) ELSE '{}'::jsonb END;
  changed_keys text[];
  allowed_keys text[];
  row_brand uuid;
  row_organization uuid;
  row_branch uuid;
  target_type varchar;
  primary_mutation boolean := true;
BEGIN
  SELECT roles.rolname INTO table_owner
  FROM pg_class AS tables
  JOIN pg_roles AS roles ON roles.oid = tables.relowner
  WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  SELECT * INTO STRICT context_record
  FROM public.catalog_runtime_mutation_contexts
  WHERE backend_pid = pg_backend_pid() AND transaction_id = txid_current();

  row_brand := (new_row->>'brand_id')::uuid;
  row_organization := CASE
    WHEN new_row ? 'organization_id' THEN (new_row->>'organization_id')::uuid
    ELSE (SELECT organization_id FROM public.brands WHERE id = row_brand)
  END;
  row_branch := CASE WHEN new_row ? 'branch_id' THEN (new_row->>'branch_id')::uuid ELSE NULL END;
  IF row_organization IS DISTINCT FROM context_record.organization_id
    OR row_brand IS DISTINCT FROM context_record.brand_id
    OR row_branch IS DISTINCT FROM context_record.branch_id THEN
    RAISE EXCEPTION 'Catalog runtime mutation scope mismatch' USING ERRCODE = '42501';
  END IF;
  IF context_record.target_id IS NOT NULL
    AND context_record.target_id IS DISTINCT FROM (new_row->>'id')::uuid
    AND NOT (
      context_record.operation = 'assortment_upsert'
      AND TG_TABLE_NAME = 'catalog_branch_menus'
    ) THEN
    RAISE EXCEPTION 'Catalog runtime mutation target mismatch' USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'UPDATE' THEN
    SELECT coalesce(array_agg(key), ARRAY[]::text[]) INTO changed_keys
    FROM jsonb_each(new_row)
    WHERE value IS DISTINCT FROM old_row->key;
  END IF;

  CASE context_record.operation
    WHEN 'category_create' THEN
      IF TG_TABLE_NAME <> 'categories' OR TG_OP <> 'INSERT' OR new_row->>'lifecycle_status' <> 'draft' THEN
        RAISE EXCEPTION 'Invalid Category create boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.category';
    WHEN 'category_update' THEN
      allowed_keys := ARRAY['name', 'position', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'categories' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Category update boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.category';
    WHEN 'category_transition' THEN
      allowed_keys := ARRAY['lifecycle_status', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'categories' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Category transition boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.category';
    WHEN 'product_create' THEN
      IF TG_TABLE_NAME <> 'products' OR TG_OP <> 'INSERT' OR new_row->>'lifecycle_status' <> 'draft' THEN
        RAISE EXCEPTION 'Invalid Product create boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.product';
    WHEN 'product_update' THEN
      allowed_keys := ARRAY['name', 'description', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'products' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Product update boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.product';
    WHEN 'variant_create' THEN
      IF TG_TABLE_NAME <> 'product_variants' OR TG_OP <> 'INSERT'
        OR new_row->>'lifecycle_status' <> 'draft' OR (new_row->>'is_default')::boolean THEN
        RAISE EXCEPTION 'Invalid Variant create boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.variant';
    WHEN 'variant_update' THEN
      allowed_keys := ARRAY['name', 'position', 'customer_visible', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'product_variants' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Variant update boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.variant';
    WHEN 'variant_transition' THEN
      allowed_keys := ARRAY['lifecycle_status', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'product_variants' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Variant transition boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.variant';
    WHEN 'modifier_group_create' THEN
      IF TG_TABLE_NAME <> 'catalog_modifier_groups' OR TG_OP <> 'INSERT'
        OR new_row->>'lifecycle_status' <> 'draft' THEN
        RAISE EXCEPTION 'Invalid Modifier Group create boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.modifier_group';
    WHEN 'modifier_group_update' THEN
      allowed_keys := ARRAY['name', 'minimum_selections', 'maximum_selections', 'position', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'catalog_modifier_groups' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Modifier Group update boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.modifier_group';
    WHEN 'modifier_group_transition' THEN
      allowed_keys := ARRAY['lifecycle_status', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'catalog_modifier_groups' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Modifier Group transition boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.modifier_group';
    WHEN 'modifier_option_create' THEN
      IF TG_TABLE_NAME <> 'catalog_modifier_options' OR TG_OP <> 'INSERT'
        OR new_row->>'lifecycle_status' <> 'draft' THEN
        RAISE EXCEPTION 'Invalid Modifier Option create boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.modifier_option';
    WHEN 'modifier_option_update' THEN
      allowed_keys := ARRAY['name', 'position', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'catalog_modifier_options' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Modifier Option update boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.modifier_option';
    WHEN 'modifier_option_transition' THEN
      allowed_keys := ARRAY['lifecycle_status', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'catalog_modifier_options' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Modifier Option transition boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.modifier_option';
    WHEN 'modifier_application_upsert' THEN
      allowed_keys := ARRAY['enabled', 'position', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'catalog_modifier_applications'
        OR (TG_OP = 'UPDATE' AND NOT changed_keys <@ allowed_keys) THEN
        RAISE EXCEPTION 'Invalid Modifier Application boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.modifier_application';
    WHEN 'price_create' THEN
      IF TG_TABLE_NAME <> 'catalog_price_versions' OR TG_OP <> 'INSERT'
        OR new_row->>'lifecycle_status' <> 'draft'
        OR new_row->>'submitted_at' IS NOT NULL
        OR new_row->>'published_at' IS NOT NULL
        OR new_row->>'publication_decision_reference' IS NOT NULL
  OR new_row->>'creation_request_id' IS DISTINCT FROM context_record.replay_key
  OR new_row->>'created_by_actor_id' IS DISTINCT FROM context_record.actor_id::text THEN
        RAISE EXCEPTION 'Invalid Price create boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.price_version';
    WHEN 'price_update' THEN
      allowed_keys := ARRAY['amount_minor', 'effective_from', 'effective_until', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'catalog_price_versions' OR TG_OP <> 'UPDATE'
        OR old_row->>'lifecycle_status' <> 'draft' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Price update boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.price_version';
    WHEN 'price_submit' THEN
      allowed_keys := ARRAY['lifecycle_status', 'submitted_at', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'catalog_price_versions' OR TG_OP <> 'UPDATE'
        OR old_row->>'lifecycle_status' <> 'draft' OR new_row->>'lifecycle_status' <> 'submitted'
        OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Price submit boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.price_version';
    WHEN 'price_cancel' THEN
      allowed_keys := ARRAY['lifecycle_status', 'cancelled_at', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'catalog_price_versions' OR TG_OP <> 'UPDATE'
        OR old_row->>'lifecycle_status' NOT IN ('draft', 'submitted')
        OR new_row->>'lifecycle_status' <> 'cancelled' OR NOT changed_keys <@ allowed_keys THEN
        RAISE EXCEPTION 'Invalid Price cancel boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.price_version';
    WHEN 'assortment_upsert' THEN
      IF TG_TABLE_NAME = 'catalog_branch_menus' THEN
        allowed_keys := ARRAY['publication_status', 'published_at', 'lock_version', 'updated_at'];
        IF TG_OP = 'UPDATE' AND NOT changed_keys <@ allowed_keys THEN
          RAISE EXCEPTION 'Invalid Branch Menu draft boundary' USING ERRCODE = '42501';
        END IF;
        IF new_row->>'publication_status' <> 'draft' THEN
          RAISE EXCEPTION 'Assortment may only draft its Branch Menu' USING ERRCODE = '42501';
        END IF;
        primary_mutation := false;
      ELSE
        allowed_keys := ARRAY['included', 'available', 'position', 'lock_version', 'updated_at'];
        IF TG_TABLE_NAME <> 'catalog_branch_assortments'
          OR (TG_OP = 'UPDATE' AND NOT changed_keys <@ allowed_keys) THEN
          RAISE EXCEPTION 'Invalid Branch Assortment boundary' USING ERRCODE = '42501';
        END IF;
        target_type := 'catalog.branch_assortment';
      END IF;
    WHEN 'availability_transition' THEN
    allowed_keys := ARRAY['available', 'lock_version', 'updated_at'];
    IF TG_TABLE_NAME <> 'catalog_branch_assortments' OR TG_OP <> 'UPDATE'
      OR NOT changed_keys <@ allowed_keys THEN
      RAISE EXCEPTION 'Invalid Branch availability boundary' USING ERRCODE = '42501';
    END IF;
    target_type := 'catalog.branch_assortment';
  WHEN 'menu_publish' THEN
      allowed_keys := ARRAY['publication_status', 'published_at', 'publication_revision', 'lock_version', 'updated_at'];
      IF TG_TABLE_NAME <> 'catalog_branch_menus'
        OR (TG_OP = 'UPDATE' AND NOT changed_keys <@ allowed_keys)
        OR new_row->>'publication_status' <> 'published' THEN
        RAISE EXCEPTION 'Invalid Branch Menu publish boundary' USING ERRCODE = '42501';
      END IF;
      target_type := 'catalog.branch_menu';
    ELSE
      RAISE EXCEPTION 'Catalog runtime operation is not approved' USING ERRCODE = '42501';
  END CASE;

  IF primary_mutation AND EXISTS (
    SELECT 1 FROM public.catalog_runtime_pending_audits
    WHERE context_id = context_record.id
  ) THEN
    RAISE EXCEPTION 'Duplicate Catalog primary row mutation is forbidden'
      USING ERRCODE = '42501';
  END IF;

  IF primary_mutation THEN
    INSERT INTO public.catalog_runtime_pending_audits (
      id, context_id, operation, target_type, target_id, audited
    ) VALUES (
      pg_catalog.gen_random_uuid(), context_record.id, context_record.operation,
      target_type, (new_row->>'id')::uuid, false
    );
  END IF;
  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'Catalog runtime mutation lacks one exact authorization context'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: catalog_lock_runtime_authorization(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_lock_runtime_authorization(p_context_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
BEGIN
  SELECT * INTO STRICT context_record
  FROM public.catalog_runtime_mutation_contexts
  WHERE id = p_context_id
    AND backend_pid = pg_backend_pid()
    AND transaction_id = txid_current()
    AND NOT authorization_locked;

  PERFORM 1
  FROM public.users AS users
  WHERE users.id = context_record.actor_id
    AND users.organization_id = context_record.organization_id
    AND users.status = 'active'
      AND (users.locked_at IS NULL
        OR users.locked_at <= statement_timestamp() - interval '15 minutes')
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Live locked User authority is required' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
  FROM public.authentication_sessions AS sessions
  WHERE sessions.id = context_record.session_id
    AND sessions.user_id = context_record.actor_id
    AND sessions.revoked_at IS NULL
    AND statement_timestamp() < sessions.idle_expires_at
    AND statement_timestamp() < sessions.absolute_expires_at
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Live locked Session authority is required' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
  FROM public.role_assignments AS roles
  WHERE roles.id = context_record.role_assignment_reference
    AND roles.user_id = context_record.actor_id
    AND roles.organization_id = context_record.organization_id
    AND (
    (context_record.operation = 'availability_transition' AND (
      (roles.role_code = 'owner' AND roles.brand_id IS NULL AND roles.branch_id IS NULL)
      OR (roles.role_code = 'branch_manager'
        AND roles.brand_id = context_record.brand_id
        AND roles.branch_id = context_record.branch_id)
    ))
    OR (context_record.operation <> 'availability_transition'
      AND roles.role_code = 'owner' AND roles.brand_id IS NULL AND roles.branch_id IS NULL)
  )
    AND roles.effective_from <= statement_timestamp()
    AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
    AND roles.terminated_at IS NULL
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Live locked Owner authority is required' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
  FROM public.session_mfa_assurances AS assurances
  WHERE assurances.id = context_record.assurance_reference
    AND assurances.session_id = context_record.session_id
    AND assurances.user_id = context_record.actor_id
    AND assurances.organization_id = context_record.organization_id
    AND (
    (context_record.operation = 'availability_transition'
      AND (assurances.branch_id IS NULL OR assurances.branch_id = context_record.branch_id))
    OR (context_record.operation <> 'availability_transition' AND assurances.branch_id IS NULL)
  )
    AND assurances.action_code = context_record.capability
    AND assurances.verified_at <= statement_timestamp()
    AND assurances.expires_at > statement_timestamp()
    AND assurances.invalidated_at IS NULL
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Live locked MFA authority is required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.catalog_runtime_mutation_contexts
  SET authorization_locked = true,
      authorization_checked_at = statement_timestamp()
  WHERE id = context_record.id;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'One exact Catalog authorization context is required'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: catalog_open_runtime_mutation(character varying, character varying, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_open_runtime_mutation(p_operation character varying, p_session_secret character varying, p_organization_id uuid, p_brand_id uuid, p_branch_id uuid, p_actor_id uuid, p_session_id uuid, p_correlation_id uuid, p_assurance_reference uuid, p_role_assignment_reference uuid, p_target_id uuid, p_replay_key character varying) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  context_id uuid := pg_catalog.gen_random_uuid();
  required_capability varchar;
  current_price_status varchar;
BEGIN
  required_capability := CASE p_operation
    WHEN 'category_create' THEN 'catalog.category.manage'
    WHEN 'category_update' THEN 'catalog.category.manage'
    WHEN 'category_transition' THEN 'catalog.category.manage'
    WHEN 'product_create' THEN 'catalog.product.manage'
    WHEN 'product_update' THEN 'catalog.product.manage'
    WHEN 'variant_create' THEN 'catalog.variant.manage'
    WHEN 'variant_update' THEN 'catalog.variant.manage'
    WHEN 'variant_transition' THEN 'catalog.variant.manage'
    WHEN 'modifier_group_create' THEN 'catalog.modifier.manage'
    WHEN 'modifier_group_update' THEN 'catalog.modifier.manage'
    WHEN 'modifier_group_transition' THEN 'catalog.modifier.manage'
    WHEN 'modifier_option_create' THEN 'catalog.modifier.manage'
    WHEN 'modifier_option_update' THEN 'catalog.modifier.manage'
    WHEN 'modifier_option_transition' THEN 'catalog.modifier.manage'
    WHEN 'modifier_application_upsert' THEN 'catalog.modifier.manage'
    WHEN 'price_create' THEN 'catalog.price.manage'
    WHEN 'price_update' THEN 'catalog.price.manage'
    WHEN 'price_submit' THEN 'catalog.price.manage'
    WHEN 'price_cancel' THEN 'catalog.price.manage'
    WHEN 'assortment_upsert' THEN 'catalog.branch_assortment.manage'
    WHEN 'availability_transition' THEN 'pos.catalog.availability.manage'
    WHEN 'menu_publish' THEN 'catalog.branch_menu.publish'
    ELSE NULL
  END;
  IF required_capability IS NULL THEN
    RAISE EXCEPTION 'Catalog runtime operation is not approved'
      USING ERRCODE = '42501';
  END IF;
  IF (p_operation = 'price_create') IS DISTINCT FROM (p_replay_key IS NOT NULL)
    OR (p_operation = 'price_create' AND (
      p_target_id IS NOT NULL
      OR length(p_replay_key) NOT BETWEEN 16 AND 200
      OR p_replay_key COLLATE "C" !~ '^[!-~]+$'
    )) THEN
    RAISE EXCEPTION 'Price creation requires one exact replay key'
      USING ERRCODE = '42501';
  END IF;

  IF p_operation = 'price_cancel' THEN
    SELECT lifecycle_status INTO current_price_status
    FROM public.catalog_price_versions
    WHERE id = p_target_id
      AND organization_id = p_organization_id
      AND brand_id = p_brand_id
      AND branch_id = p_branch_id;
    IF current_price_status = 'published' THEN
      RAISE EXCEPTION 'Published Price cancellation authority remains unresolved'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.authentication_sessions AS sessions
    JOIN public.users AS users ON users.id = sessions.user_id
    WHERE sessions.id = p_session_id
      AND sessions.user_id = p_actor_id
      AND sessions.secret_verifier_digest = encode(
        sha256(convert_to(p_session_secret, 'UTF8')),
        'hex'
      )
      AND sessions.revoked_at IS NULL
      AND statement_timestamp() < sessions.idle_expires_at
      AND statement_timestamp() < sessions.absolute_expires_at
      AND users.organization_id = p_organization_id
      AND users.status = 'active'
      AND (users.locked_at IS NULL
        OR users.locked_at <= statement_timestamp() - interval '15 minutes')
  ) THEN
    RAISE EXCEPTION 'Verified live Session is required for Catalog mutation'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.role_assignments
    WHERE id = p_role_assignment_reference
      AND user_id = p_actor_id
      AND organization_id = p_organization_id
      AND (
        (p_operation = 'availability_transition' AND (
          (role_code = 'owner' AND brand_id IS NULL AND branch_id IS NULL)
          OR (role_code = 'branch_manager' AND brand_id = p_brand_id AND branch_id = p_branch_id)
        ))
        OR (p_operation <> 'availability_transition'
          AND role_code = 'owner' AND brand_id IS NULL AND branch_id IS NULL)
      )
      AND effective_from <= statement_timestamp()
      AND (effective_until IS NULL OR effective_until > statement_timestamp())
      AND terminated_at IS NULL
  ) THEN
    RAISE EXCEPTION 'Effective Organization Owner role is required for Catalog mutation'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.session_mfa_assurances
    WHERE id = p_assurance_reference
      AND session_id = p_session_id
      AND user_id = p_actor_id
      AND organization_id = p_organization_id
      AND (
        (p_operation = 'availability_transition' AND (branch_id IS NULL OR branch_id = p_branch_id))
        OR (p_operation <> 'availability_transition' AND branch_id IS NULL)
      )
      AND action_code = required_capability
      AND verified_at <= statement_timestamp()
      AND expires_at > statement_timestamp()
      AND invalidated_at IS NULL
  ) THEN
    RAISE EXCEPTION 'Exact active MFA assurance is required for Catalog mutation'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.brands
    WHERE id = p_brand_id AND organization_id = p_organization_id
  ) OR (p_branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches
    WHERE id = p_branch_id AND brand_id = p_brand_id
  )) THEN
    RAISE EXCEPTION 'Catalog mutation scope is invalid'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.catalog_runtime_mutation_contexts (
    id, backend_pid, transaction_id, operation, capability,
    organization_id, brand_id, branch_id, actor_id, session_id,
    correlation_id, assurance_reference, role_assignment_reference,
    target_id, replay_key, opened_at
  ) VALUES (
    context_id, pg_backend_pid(), txid_current(), p_operation, required_capability,
    p_organization_id, p_brand_id, p_branch_id, p_actor_id, p_session_id,
    p_correlation_id, p_assurance_reference, p_role_assignment_reference,
    p_target_id, p_replay_key, statement_timestamp()
  );
  RETURN context_id;
END;
$_$;


--
-- Name: catalog_protect_price_version_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_protect_price_version_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.organization_id IS DISTINCT FROM OLD.organization_id
    OR NEW.brand_id IS DISTINCT FROM OLD.brand_id
    OR NEW.branch_id IS DISTINCT FROM OLD.branch_id
    OR NEW.variant_id IS DISTINCT FROM OLD.variant_id
    OR NEW.created_by_actor_id IS DISTINCT FROM OLD.created_by_actor_id
    OR NEW.creation_request_id IS DISTINCT FROM OLD.creation_request_id
    OR NEW.creation_request_fingerprint IS DISTINCT FROM OLD.creation_request_fingerprint
    OR NEW.creation_result IS DISTINCT FROM OLD.creation_result THEN
    RAISE EXCEPTION 'Price creation scope, actor, and replay evidence are immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_scope_immutable';
  END IF;

  IF OLD.lifecycle_status IN ('published', 'cancelled') AND (
    NEW.amount_minor IS DISTINCT FROM OLD.amount_minor
    OR NEW.currency_code IS DISTINCT FROM OLD.currency_code
    OR NEW.effective_from IS DISTINCT FROM OLD.effective_from
    OR NEW.effective_until IS DISTINCT FROM OLD.effective_until
    OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at
    OR NEW.published_at IS DISTINCT FROM OLD.published_at
    OR NEW.publication_decision_reference IS DISTINCT FROM OLD.publication_decision_reference
  ) THEN
    RAISE EXCEPTION 'Published Price history is immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_history_immutable';
  END IF;

  IF OLD.lifecycle_status = 'published' AND NEW.lifecycle_status NOT IN ('published', 'cancelled') THEN
    RAISE EXCEPTION 'Published Price can only remain published or be cancelled'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
  ELSIF OLD.lifecycle_status = 'cancelled' AND NEW.lifecycle_status <> 'cancelled' THEN
    RAISE EXCEPTION 'Cancelled Price is terminal'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
  ELSIF OLD.lifecycle_status = 'draft' AND NEW.lifecycle_status NOT IN ('draft', 'submitted', 'cancelled') THEN
    RAISE EXCEPTION 'Draft Price transition is invalid'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
  ELSIF OLD.lifecycle_status = 'submitted' AND NEW.lifecycle_status NOT IN ('submitted', 'draft', 'published', 'cancelled') THEN
    RAISE EXCEPTION 'Submitted Price transition is invalid'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: catalog_reject_category_scope_change(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_reject_category_scope_change() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.brand_id IS DISTINCT FROM OLD.brand_id THEN
    RAISE EXCEPTION 'Category Brand is immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'categories_scope_immutable';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: catalog_reject_commercial_purge(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_reject_commercial_purge() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION 'Catalog commercial history cannot be deleted'
    USING ERRCODE = '23514', CONSTRAINT = TG_TABLE_NAME || '_purge_forbidden';
END;
$$;


--
-- Name: catalog_reject_product_scope_change(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_reject_product_scope_change() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.brand_id IS DISTINCT FROM OLD.brand_id
    OR NEW.category_id IS DISTINCT FROM OLD.category_id THEN
    RAISE EXCEPTION 'Product Brand and Category are immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'products_scope_immutable';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: catalog_reject_purge(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_reject_purge() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  failure_identity text;
BEGIN
  failure_identity := CASE TG_TABLE_NAME
    WHEN 'categories' THEN 'categories_purge_forbidden'
    WHEN 'products' THEN 'products_purge_forbidden'
    WHEN 'product_variants' THEN 'product_variants_purge_forbidden'
  END;

  RAISE EXCEPTION 'Catalog Purge is prohibited'
    USING ERRCODE = '23514', CONSTRAINT = failure_identity;
END;
$$;


--
-- Name: catalog_reject_variant_scope_change(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_reject_variant_scope_change() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.brand_id IS DISTINCT FROM OLD.brand_id
    OR NEW.product_id IS DISTINCT FROM OLD.product_id THEN
    RAISE EXCEPTION 'Variant Brand and Product are immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'product_variants_scope_immutable';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: catalog_require_fresh_runtime_authorization(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_require_fresh_runtime_authorization() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner varchar;
  context_id uuid;
BEGIN
  SELECT roles.rolname INTO table_owner
  FROM pg_class AS tables
  JOIN pg_roles AS roles ON roles.oid = tables.relowner
  WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  SELECT id INTO STRICT context_id
  FROM public.catalog_runtime_mutation_contexts
  WHERE backend_pid = pg_backend_pid() AND transaction_id = txid_current();
  IF NOT public.catalog_runtime_authorization_is_current(context_id) THEN
    RAISE EXCEPTION 'Catalog runtime authorization is stale' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'One exact fresh Catalog authorization context is required'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: catalog_require_runtime_audit(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_require_runtime_audit() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
  current_record public.catalog_runtime_pending_audits%ROWTYPE;
BEGIN
  SELECT * INTO current_record
  FROM public.catalog_runtime_pending_audits
  WHERE id = NEW.id;
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;
  SELECT * INTO STRICT context_record
  FROM public.catalog_runtime_mutation_contexts
  WHERE id = current_record.context_id
    AND backend_pid = pg_backend_pid()
    AND transaction_id = txid_current();
  IF NOT public.catalog_runtime_authorization_is_current(context_record.id) THEN
    RAISE EXCEPTION 'Catalog authorization must remain current through commit'
      USING ERRCODE = '42501';
  END IF;
  IF NOT current_record.audited OR current_record.event_id IS NULL
    OR NOT public.audit_evidence_catalog_receipt_matches(
      current_record.event_id,
      context_record.organization_id,
      context_record.actor_id,
      context_record.session_id,
      context_record.correlation_id,
      current_record.target_type,
      current_record.target_id,
      current_record.operation,
      context_record.capability,
      context_record.assurance_reference,
      context_record.role_assignment_reference,
      current_record.registration_id,
      current_record.producer_key,
      current_record.event_type,
      current_record.event_version,
      current_record.stable_attempt_key,
      current_record.outcome,
      context_record.id,
      current_record.before_state_digest,
      current_record.after_state_digest,
      current_record.before_state::text,
      current_record.after_state::text,
      current_record.transaction_id
    ) THEN
    RAISE EXCEPTION 'Catalog mutation must commit with exact current-transaction audit evidence'
      USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.catalog_runtime_pending_audits WHERE id = current_record.id;
  DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = current_record.context_id;
  RETURN NULL;
END;
$$;


--
-- Name: catalog_runtime_authorization_is_current(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_runtime_authorization_is_current(p_context_id uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.catalog_runtime_mutation_contexts AS contexts
    JOIN public.authentication_sessions AS sessions
      ON sessions.id = contexts.session_id AND sessions.user_id = contexts.actor_id
    JOIN public.users AS users
      ON users.id = contexts.actor_id AND users.organization_id = contexts.organization_id
    JOIN public.role_assignments AS roles
      ON roles.id = contexts.role_assignment_reference
     AND roles.user_id = contexts.actor_id
     AND roles.organization_id = contexts.organization_id
    JOIN public.session_mfa_assurances AS assurances
      ON assurances.id = contexts.assurance_reference
     AND assurances.session_id = contexts.session_id
     AND assurances.user_id = contexts.actor_id
     AND assurances.organization_id = contexts.organization_id
    WHERE contexts.id = p_context_id
      AND contexts.backend_pid = pg_backend_pid()
      AND contexts.transaction_id = txid_current()
      AND contexts.authorization_locked
      AND sessions.revoked_at IS NULL
      AND statement_timestamp() < sessions.idle_expires_at
      AND statement_timestamp() < sessions.absolute_expires_at
      AND users.status = 'active'
      AND (users.locked_at IS NULL
        OR users.locked_at <= statement_timestamp() - interval '15 minutes')
      AND (
        (contexts.operation = 'availability_transition' AND (
          (roles.role_code = 'owner' AND roles.brand_id IS NULL AND roles.branch_id IS NULL)
          OR (roles.role_code = 'branch_manager'
            AND roles.brand_id = contexts.brand_id AND roles.branch_id = contexts.branch_id)
        ))
        OR (contexts.operation <> 'availability_transition'
          AND roles.role_code = 'owner' AND roles.brand_id IS NULL AND roles.branch_id IS NULL)
      )
      AND roles.effective_from <= statement_timestamp()
      AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
      AND roles.terminated_at IS NULL
      AND (
        (contexts.operation = 'availability_transition'
          AND (assurances.branch_id IS NULL OR assurances.branch_id = contexts.branch_id))
        OR (contexts.operation <> 'availability_transition' AND assurances.branch_id IS NULL)
      )
      AND assurances.action_code = contexts.capability
      AND assurances.verified_at <= statement_timestamp()
      AND assurances.expires_at > statement_timestamp()
      AND assurances.invalidated_at IS NULL
  );
$$;


--
-- Name: catalog_runtime_mutation_evidence(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_runtime_mutation_evidence(p_context_id uuid) RETURNS TABLE(attempt_id uuid, operation character varying, target_type character varying, target_id uuid, stable_attempt_key character varying, before_state character varying, before_state_digest character varying, after_state character varying, after_state_digest character varying)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NOT public.catalog_runtime_authorization_is_current(p_context_id) THEN
    RAISE EXCEPTION 'Catalog runtime authorization is stale' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  SELECT
    contexts.id,
    pending.operation,
    pending.target_type,
    pending.target_id,
    pending.stable_attempt_key,
    pending.before_state::text::varchar,
    pending.before_state_digest,
    pending.after_state::text::varchar,
    pending.after_state_digest
  FROM public.catalog_runtime_mutation_contexts AS contexts
  JOIN public.catalog_runtime_pending_audits AS pending ON pending.context_id = contexts.id
  WHERE contexts.id = p_context_id
    AND contexts.backend_pid = pg_backend_pid()
    AND contexts.transaction_id = txid_current()
    AND pending.transaction_id = contexts.transaction_id
    AND pending.registration_id IS NOT NULL
    AND pending.stable_attempt_key IS NOT NULL
    AND pending.before_state_digest IS NOT NULL
    AND pending.after_state_digest IS NOT NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Database-derived Catalog mutation evidence is required'
      USING ERRCODE = '42501';
  END IF;
END;
$$;


--
-- Name: catalog_validate_active_product_category(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_validate_active_product_category() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  affected_category_ids uuid[];
  affected_product_ids uuid[];
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF TG_TABLE_NAME = 'products' THEN
      IF NEW.category_id IS NOT DISTINCT FROM OLD.category_id
        AND NEW.brand_id IS NOT DISTINCT FROM OLD.brand_id
        AND NEW.lifecycle_status IS NOT DISTINCT FROM OLD.lifecycle_status THEN
        RETURN NEW;
      END IF;
    ELSIF TG_TABLE_NAME = 'categories' THEN
      IF NEW.lifecycle_status IS NOT DISTINCT FROM OLD.lifecycle_status THEN
        RETURN NEW;
      END IF;
    END IF;
  END IF;

  IF current_setting('transaction_isolation') <> 'read committed' THEN
    RAISE EXCEPTION 'Catalog final-state validation requires READ COMMITTED'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_integrity_requires_read_committed';
  END IF;

  IF TG_TABLE_NAME = 'products' THEN
    IF TG_OP = 'INSERT' THEN
      affected_category_ids := ARRAY[NEW.category_id];
      affected_product_ids := ARRAY[NEW.id];
    ELSE
      affected_category_ids := ARRAY[OLD.category_id, NEW.category_id];
      affected_product_ids := ARRAY[OLD.id, NEW.id];
    END IF;
  ELSIF TG_OP = 'INSERT' THEN
    affected_category_ids := ARRAY[NEW.id];
  ELSE
    affected_category_ids := ARRAY[OLD.id, NEW.id];
  END IF;

  SELECT array_agg(DISTINCT category_id ORDER BY category_id)
  INTO affected_category_ids
  FROM unnest(affected_category_ids) AS ids(category_id)
  WHERE category_id IS NOT NULL;

  PERFORM categories.id
  FROM public.categories AS categories
  WHERE categories.id = ANY(affected_category_ids)
  ORDER BY categories.id
  FOR UPDATE;

  IF TG_TABLE_NAME = 'products' THEN
    SELECT array_agg(DISTINCT product_id ORDER BY product_id)
    INTO affected_product_ids
    FROM unnest(affected_product_ids) AS ids(product_id)
    WHERE product_id IS NOT NULL;

    PERFORM products.id
    FROM public.products AS products
    WHERE products.id = ANY(affected_product_ids)
    ORDER BY products.id
    FOR UPDATE;
  ELSE
    PERFORM products.id
    FROM public.products AS products
    WHERE products.category_id = ANY(affected_category_ids)
    ORDER BY products.id
    FOR UPDATE;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.products AS products
    JOIN public.categories AS categories ON categories.id = products.category_id
    WHERE products.category_id = ANY(affected_category_ids)
      AND products.lifecycle_status = 'active'
      AND categories.lifecycle_status <> 'active'
  ) THEN
    RAISE EXCEPTION 'Active Product requires an Active Category'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_active_product_category_valid';
  END IF;

  RETURN NEW;
END;
$$;


--
-- Name: catalog_validate_active_product_default(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_validate_active_product_default() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  affected_product_ids uuid[];
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF TG_TABLE_NAME = 'products' THEN
      IF NEW.lifecycle_status IS NOT DISTINCT FROM OLD.lifecycle_status THEN
        RETURN NEW;
      END IF;
    ELSIF TG_TABLE_NAME = 'product_variants' THEN
      IF NEW.product_id IS NOT DISTINCT FROM OLD.product_id
        AND NEW.brand_id IS NOT DISTINCT FROM OLD.brand_id
        AND NEW.lifecycle_status IS NOT DISTINCT FROM OLD.lifecycle_status
        AND NEW.is_default IS NOT DISTINCT FROM OLD.is_default THEN
        RETURN NEW;
      END IF;
    END IF;
  END IF;

  IF current_setting('transaction_isolation') <> 'read committed' THEN
    RAISE EXCEPTION 'Catalog final-state validation requires READ COMMITTED'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_integrity_requires_read_committed';
  END IF;

  IF TG_TABLE_NAME = 'products' THEN
    IF TG_OP = 'INSERT' THEN
      affected_product_ids := ARRAY[NEW.id];
    ELSE
      affected_product_ids := ARRAY[OLD.id, NEW.id];
    END IF;
  ELSIF TG_OP = 'INSERT' THEN
    affected_product_ids := ARRAY[NEW.product_id];
  ELSIF TG_OP = 'DELETE' THEN
    affected_product_ids := ARRAY[OLD.product_id];
  ELSE
    affected_product_ids := ARRAY[OLD.product_id, NEW.product_id];
  END IF;

  SELECT array_agg(DISTINCT product_id ORDER BY product_id)
  INTO affected_product_ids
  FROM unnest(affected_product_ids) AS ids(product_id)
  WHERE product_id IS NOT NULL;

  PERFORM products.id
  FROM public.products AS products
  WHERE products.id = ANY(affected_product_ids)
  ORDER BY products.id
  FOR UPDATE;

  IF EXISTS (
    SELECT 1
    FROM public.products AS products
    WHERE products.id = ANY(affected_product_ids)
      AND products.lifecycle_status = 'active'
      AND (
        SELECT COUNT(*)
        FROM public.product_variants AS variants
        WHERE variants.product_id = products.id
          AND variants.is_default
          AND variants.lifecycle_status = 'active'
      ) <> 1
  ) THEN
    RAISE EXCEPTION 'Active Product requires exactly one Active Default Variant'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_active_product_default_valid';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: catalog_validate_price_creation_integrity(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_validate_price_creation_integrity() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  expected_fingerprint varchar;
  actual_keys text[];
  expected_keys constant text[] := ARRAY[
    'amount_minor', 'branch_id', 'brand_id', 'cancelled_at', 'created_by_actor_id',
    'creation_request_id', 'currency_code', 'effective_from', 'effective_until', 'id',
    'lifecycle_status', 'lock_version', 'organization_id',
    'publication_decision_reference', 'published_at', 'submitted_at', 'variant_id'
  ];
  canonical_effective_from varchar;
  canonical_effective_until varchar;
BEGIN
  IF NEW.created_by_actor_id IS NULL THEN
    RAISE EXCEPTION 'New Price creation requires an actor from trusted authorization context'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_creation_actor_required';
  END IF;

  canonical_effective_from := to_char(
    NEW.effective_from AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'
  );
  canonical_effective_until := CASE WHEN NEW.effective_until IS NULL THEN NULL ELSE
    to_char(NEW.effective_until AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"')
  END;
  expected_fingerprint := encode(
    sha256(convert_to(
      concat_ws(chr(31),
        NEW.amount_minor::text,
        NEW.branch_id::text,
        NEW.brand_id::text,
        NEW.created_by_actor_id::text,
        canonical_effective_from,
        COALESCE(canonical_effective_until, '<null>'),
        NEW.organization_id::text,
        NEW.variant_id::text
      ),
      'UTF8'
    )),
    'hex'
  );
  SELECT array_agg(key ORDER BY key) INTO actual_keys
  FROM jsonb_object_keys(NEW.creation_result) AS keys(key);

  IF NEW.creation_request_fingerprint IS DISTINCT FROM expected_fingerprint
    OR actual_keys IS DISTINCT FROM expected_keys
    OR jsonb_typeof(NEW.creation_result->'id') <> 'string'
    OR NEW.creation_result->>'id' IS DISTINCT FROM NEW.id::text
    OR jsonb_typeof(NEW.creation_result->'organization_id') <> 'string'
    OR NEW.creation_result->>'organization_id' IS DISTINCT FROM NEW.organization_id::text
    OR jsonb_typeof(NEW.creation_result->'brand_id') <> 'string'
    OR NEW.creation_result->>'brand_id' IS DISTINCT FROM NEW.brand_id::text
    OR jsonb_typeof(NEW.creation_result->'branch_id') <> 'string'
    OR NEW.creation_result->>'branch_id' IS DISTINCT FROM NEW.branch_id::text
    OR jsonb_typeof(NEW.creation_result->'variant_id') <> 'string'
    OR NEW.creation_result->>'variant_id' IS DISTINCT FROM NEW.variant_id::text
    OR jsonb_typeof(NEW.creation_result->'created_by_actor_id') <> 'string'
    OR NEW.creation_result->>'created_by_actor_id' IS DISTINCT FROM NEW.created_by_actor_id::text
    OR jsonb_typeof(NEW.creation_result->'creation_request_id') <> 'string'
    OR NEW.creation_result->>'creation_request_id' IS DISTINCT FROM NEW.creation_request_id
    OR jsonb_typeof(NEW.creation_result->'amount_minor') <> 'string'
    OR NEW.creation_result->>'amount_minor' IS DISTINCT FROM NEW.amount_minor::text
    OR jsonb_typeof(NEW.creation_result->'currency_code') <> 'string'
    OR NEW.creation_result->>'currency_code' IS DISTINCT FROM 'VND'
    OR jsonb_typeof(NEW.creation_result->'lifecycle_status') <> 'string'
    OR NEW.creation_result->>'lifecycle_status' IS DISTINCT FROM 'draft'
    OR jsonb_typeof(NEW.creation_result->'lock_version') <> 'number'
    OR NEW.creation_result->'lock_version' IS DISTINCT FROM '0'::jsonb
    OR jsonb_typeof(NEW.creation_result->'effective_from') <> 'string'
    OR NEW.creation_result->>'effective_from' IS DISTINCT FROM canonical_effective_from
    OR (NEW.effective_until IS NULL AND
      NEW.creation_result->'effective_until' IS DISTINCT FROM 'null'::jsonb)
    OR (NEW.effective_until IS NOT NULL AND (
      jsonb_typeof(NEW.creation_result->'effective_until') <> 'string'
      OR NEW.creation_result->>'effective_until' IS DISTINCT FROM canonical_effective_until
    ))
    OR NEW.creation_result->'submitted_at' IS DISTINCT FROM 'null'::jsonb
    OR NEW.creation_result->'published_at' IS DISTINCT FROM 'null'::jsonb
    OR NEW.creation_result->'cancelled_at' IS DISTINCT FROM 'null'::jsonb
    OR NEW.creation_result->'publication_decision_reference' IS DISTINCT FROM 'null'::jsonb THEN
    RAISE EXCEPTION 'Price creation replay evidence is inconsistent'
      USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_creation_integrity';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: catalog_validate_runtime_audit_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.catalog_validate_runtime_audit_insert() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner varchar;
  context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
  pending_record public.catalog_runtime_pending_audits%ROWTYPE;
BEGIN
  IF NEW.producer_key <> 'catalog.commercial_administration' OR NEW.event_version <> 2 THEN
    RETURN NEW;
  END IF;

  SELECT roles.rolname INTO table_owner
  FROM pg_class AS tables
  JOIN pg_roles AS roles ON roles.oid = tables.relowner
  WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  SELECT * INTO STRICT context_record
  FROM public.catalog_runtime_mutation_contexts
  WHERE id = NEW.id
    AND backend_pid = pg_backend_pid()
    AND transaction_id = txid_current();
  SELECT * INTO STRICT pending_record
  FROM public.catalog_runtime_pending_audits
  WHERE context_id = context_record.id
    AND transaction_id = context_record.transaction_id
    AND row_count > 0
    AND NOT audited
    AND event_id IS NULL;

  IF NOT public.catalog_runtime_authorization_is_current(context_record.id)
    OR NEW.organization_id IS DISTINCT FROM context_record.organization_id
    OR NEW.actor_user_id IS DISTINCT FROM context_record.actor_id
    OR NEW.actor_session_id IS DISTINCT FROM context_record.session_id
    OR NEW.correlation_id IS DISTINCT FROM context_record.correlation_id
    OR NEW.causation_id IS NOT NULL
    OR NEW.target_type IS DISTINCT FROM pending_record.target_type
    OR NEW.target_id IS DISTINCT FROM pending_record.target_id
    OR NEW.registration_id IS DISTINCT FROM pending_record.registration_id
    OR NEW.producer_key IS DISTINCT FROM pending_record.producer_key
    OR NEW.event_type IS DISTINCT FROM pending_record.event_type
    OR NEW.event_version IS DISTINCT FROM pending_record.event_version
    OR NEW.idempotency_key IS DISTINCT FROM pending_record.stable_attempt_key
    OR NEW.outcome IS DISTINCT FROM pending_record.outcome
    OR NEW.metadata->>'operation' IS DISTINCT FROM pending_record.operation
    OR NEW.metadata->>'brand_reference' IS DISTINCT FROM context_record.brand_id::text
    OR NEW.metadata->>'branch_reference' IS DISTINCT FROM
      COALESCE(context_record.branch_id::text, 'none')
    OR NEW.metadata->>'capability' IS DISTINCT FROM context_record.capability
    OR NEW.metadata->>'assurance_reference' IS DISTINCT FROM
      context_record.assurance_reference::text
    OR NEW.metadata->>'role_assignment_reference' IS DISTINCT FROM
      context_record.role_assignment_reference::text
    OR NEW.metadata->>'mutation_attempt_id' IS DISTINCT FROM context_record.id::text
    OR NEW.metadata->>'before_state' IS DISTINCT FROM pending_record.before_state::text
    OR NEW.metadata->>'before_state_digest' IS DISTINCT FROM pending_record.before_state_digest
    OR NEW.metadata->>'after_state' IS DISTINCT FROM pending_record.after_state::text
    OR NEW.metadata->>'after_state_digest' IS DISTINCT FROM pending_record.after_state_digest THEN
    RAISE EXCEPTION 'Catalog Audit event must match exact current-transaction mutation evidence'
      USING ERRCODE = '42501';
  END IF;
  UPDATE public.catalog_runtime_pending_audits
  SET event_id = NEW.id
  WHERE id = pending_record.id AND event_id IS NULL AND NOT audited;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Catalog Audit evidence can be bound to one event only'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'Catalog Audit event requires one exact current-transaction mutation context'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: claim_order_item_identity(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.claim_order_item_identity() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  owning_branch_id uuid;
BEGIN
  IF EXISTS (
    SELECT 1
      FROM public.order_item_ownerships AS ownerships
     WHERE ownerships.order_item_id = NEW.id
  ) THEN
    RAISE EXCEPTION 'order_item_identity_already_claimed'
      USING ERRCODE = '23505', CONSTRAINT = 'order_item_identity_already_claimed';
  END IF;

  SELECT orders.branch_id
    INTO owning_branch_id
    FROM public.orders AS orders
   WHERE orders.id = NEW.order_id
   FOR KEY SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'order_item_identity_requires_order'
      USING ERRCODE = '23503', CONSTRAINT = 'order_item_identity_requires_order';
  END IF;

  INSERT INTO public.order_item_ownerships (
    order_item_id, order_id, branch_id, established_at
  ) VALUES (
    NEW.id, NEW.order_id, owning_branch_id, transaction_timestamp()
  );
  RETURN NEW;
END;
$$;


--
-- Name: enforce_bank_observer_reviewer_separation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.enforce_bank_observer_reviewer_separation() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NEW.decision = 'approved' AND EXISTS (
    SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
     WHERE evidence.id = NEW.evidence_id
       AND evidence.source_type = 'bank_observation'
       AND evidence.recorded_by_actor_id = NEW.actor_id
  ) THEN
    RAISE EXCEPTION 'Bank observer and reconciliation reviewer must be different actors'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: enforce_cash_refund_custody(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.enforce_cash_refund_custody() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NEW.movement_type = 'cash_refund'
     AND NOT EXISTS (
       SELECT 1 FROM public.cash_sessions AS sessions
        WHERE sessions.id = NEW.cash_session_id
          AND sessions.status = 'open'
          AND sessions.custodian_actor_id = NEW.actor_id
     )
     AND NOT EXISTS (
       SELECT 1 FROM public.payment_refund_execution_attempts AS attempts
        WHERE attempts.id = NEW.source_id
          AND NEW.source_type = 'refund_execution'
          AND attempts.actor_id = NEW.actor_id
          AND attempts.authority_kind = 'owner'
     ) THEN
    RAISE EXCEPTION 'Cash Refund executor must be custodian or Owner recovery actor'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: enforce_order_item_contract(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.enforce_order_item_contract() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  contract_order_id uuid;
  order_status varchar;
  order_total bigint;
  order_currency varchar;
  schema_version smallint;
  item_count integer;
  unconfirmed_count integer;
  confirmed_count integer;
  item_total numeric;
  currency_count integer;
  item_currency varchar;
BEGIN
  IF TG_TABLE_NAME = 'orders' THEN
    contract_order_id := NEW.id;
  ELSIF TG_OP = 'DELETE' THEN
    contract_order_id := OLD.order_id;
  ELSE
    contract_order_id := NEW.order_id;
  END IF;

  SELECT status, total_amount, currency_code, commercial_schema_version
    INTO order_status, order_total, order_currency, schema_version
    FROM public.orders
   WHERE id = contract_order_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'order_item_contract requires an existing Order'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
  END IF;

  SELECT COUNT(*),
         COUNT(*) FILTER (WHERE confirmed_at IS NULL),
         COUNT(*) FILTER (WHERE confirmed_at IS NOT NULL),
         COALESCE(SUM(line_total_amount::numeric), 0),
         COUNT(DISTINCT currency_code),
         MIN(currency_code)
    INTO item_count, unconfirmed_count, confirmed_count, item_total,
         currency_count, item_currency
    FROM public.order_items
   WHERE order_id = contract_order_id;

  IF item_count > 0
     AND (item_total <> order_total::numeric
       OR currency_count <> 1
       OR item_currency IS DISTINCT FROM order_currency) THEN
    RAISE EXCEPTION 'order_item_contract requires exact server-derived Order total and currency'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
  END IF;

  IF schema_version = 2 AND item_count = 0 AND order_total <> 0 THEN
    RAISE EXCEPTION 'order_item_contract requires an empty POS 2D Order to have a zero total'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
  END IF;

  IF order_status = 'draft' AND confirmed_count > 0 THEN
    RAISE EXCEPTION 'order_item_contract forbids sold evidence on a Draft Order'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
  END IF;

  IF order_status NOT IN ('draft', 'cancelled') AND unconfirmed_count > 0 THEN
    RAISE EXCEPTION 'order_item_contract requires sold evidence after Draft'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
  END IF;

  IF order_status = 'cancelled' AND unconfirmed_count > 0 AND (
    confirmed_count > 0 OR NOT EXISTS (
      SELECT 1
        FROM public.order_cancellation_cases
       WHERE order_id = contract_order_id
         AND status IN ('executed', 'closed')
    )
  ) THEN
    RAISE EXCEPTION 'order_item_contract requires one executed cancellation case for unsold evidence'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
  END IF;

  IF schema_version = 2
     AND order_status IN ('confirmed', 'held', 'expired')
     AND item_count = 0 THEN
    RAISE EXCEPTION 'order_item_contract requires a nonempty POS 2D Order'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_contract';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: enforce_order_payment_contract(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.enforce_order_payment_contract() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  order_total bigint;
  order_currency varchar;
  order_status varchar;
  payment_target bigint;
  payment_currency varchar;
  payment_count integer;
  contract_order_id uuid;
BEGIN
  IF TG_TABLE_NAME = 'orders' THEN
    IF TG_OP = 'UPDATE'
       AND (NEW.total_amount IS DISTINCT FROM OLD.total_amount
         OR NEW.currency_code IS DISTINCT FROM OLD.currency_code)
       AND (OLD.status <> 'draft' OR NEW.status <> 'draft') THEN
      RAISE EXCEPTION 'payment_order_contract freezes Order amount and currency after Draft'
        USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
    END IF;
    contract_order_id := NEW.id;
  ELSIF TG_OP = 'DELETE' THEN
    contract_order_id := OLD.order_id;
  ELSIF TG_OP = 'UPDATE' AND NEW.order_id IS DISTINCT FROM OLD.order_id THEN
    RAISE EXCEPTION 'payment_order_contract forbids changing Payment commercial identity'
      USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
  ELSE
    contract_order_id := NEW.order_id;
  END IF;

  SELECT orders.total_amount, orders.currency_code, orders.status
    INTO order_total, order_currency, order_status
    FROM public.orders
   WHERE orders.id = contract_order_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'payment_order_contract requires an existing Order'
      USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
  END IF;

  SELECT COUNT(*), MIN(payments.target_amount), MIN(payments.currency_code)
    INTO payment_count, payment_target, payment_currency
    FROM public.payments
   WHERE payments.order_id = contract_order_id;

  IF order_status IN ('confirmed', 'held', 'expired') AND payment_count <> 1 THEN
    RAISE EXCEPTION 'payment_order_contract requires exactly one Payment after Draft'
      USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
  END IF;

  IF payment_count = 1
     AND (payment_target IS DISTINCT FROM order_total
       OR payment_currency IS DISTINCT FROM order_currency) THEN
    RAISE EXCEPTION 'payment_order_contract requires exact Order amount and currency'
      USING ERRCODE = '23514', CONSTRAINT = 'payment_order_contract';
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: enforce_payment_successful_total_from_attempt(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.enforce_payment_successful_total_from_attempt() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM assert_payment_successful_total_consistent(OLD.payment_id);
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE' AND OLD.payment_id IS DISTINCT FROM NEW.payment_id THEN
    PERFORM assert_payment_successful_total_consistent(OLD.payment_id);
  END IF;

  PERFORM assert_payment_successful_total_consistent(NEW.payment_id);
  RETURN NEW;
END;
$$;


--
-- Name: enforce_payment_successful_total_from_payment(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.enforce_payment_successful_total_from_payment() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  PERFORM assert_payment_successful_total_consistent(NEW.id);
  RETURN NEW;
END;
$$;


--
-- Name: enforce_refund_approver_executor_separation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.enforce_refund_approver_executor_separation() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.payment_refund_approvals AS approvals
     WHERE approvals.payment_refund_id = NEW.payment_refund_id
       AND approvals.actor_id = NEW.actor_id
  ) THEN
    RAISE EXCEPTION 'Refund approver and executor must be different actors'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: guard_cancelled_order_mutation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_cancelled_order_mutation() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE v_order_id uuid;
BEGIN
  IF TG_TABLE_NAME = 'orders' THEN
    v_order_id := OLD.id;
  ELSIF TG_OP = 'INSERT' THEN
    v_order_id := NEW.order_id;
  ELSE
    v_order_id := COALESCE(NEW.order_id, OLD.order_id);
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.order_cancellation_cases
     WHERE order_id = v_order_id AND status IN ('executed', 'closed')
  ) THEN
    RAISE EXCEPTION 'Operationally cancelled Order is immutable' USING ERRCODE = '42501';
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$$;


--
-- Name: guard_cancelled_payment_success(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_cancelled_payment_success() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.status = 'succeeded' AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM NEW.status)
    AND EXISTS (
      SELECT 1 FROM public.payments AS payments
      JOIN public.order_cancellation_cases AS cases ON cases.order_id = payments.order_id
      WHERE payments.id = NEW.payment_id AND cases.status IN ('executed', 'closed')
    ) THEN
    RAISE EXCEPTION 'Cancelled Order cannot receive a new successful Payment'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: guard_fenced_preparation_start(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_fenced_preparation_start() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF OLD.status = 'queued' AND NEW.status = 'in_progress' AND EXISTS (
    SELECT 1 FROM public.preparation_cancellation_fences WHERE order_id = NEW.order_id
  ) THEN
    RAISE EXCEPTION 'Cancelled Order Preparation is fenced' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: guard_preparation_runtime_transition(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_preparation_runtime_transition() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_owner name;
  v_context public.preparation_transition_contexts%ROWTYPE;
BEGIN
  SELECT roles.rolname INTO v_owner FROM pg_class AS tables
    JOIN pg_roles AS roles ON roles.oid = tables.relowner
   WHERE tables.oid = TG_RELID;
  IF session_user = v_owner OR pg_has_role(session_user, v_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME = 'outbox_events' AND TG_OP = 'UPDATE' AND EXISTS (
    SELECT 1 FROM public.preparation_delivery_contexts AS delivery
     WHERE delivery.backend_pid = pg_backend_pid()
       AND delivery.transaction_id = txid_current()
       AND delivery.outbox_event_id = NEW.id
       AND delivery.mutation_kind = 'retry_schedule'
       AND delivery.completed_at IS NULL
  ) THEN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.event_key IS DISTINCT FROM OLD.event_key
       OR NEW.event_type IS DISTINCT FROM OLD.event_type
       OR NEW.aggregate_type IS DISTINCT FROM OLD.aggregate_type
       OR NEW.aggregate_id IS DISTINCT FROM OLD.aggregate_id
       OR NEW.payload IS DISTINCT FROM OLD.payload
       OR NEW.status IS DISTINCT FROM OLD.status
       OR NEW.delivery_attempts IS DISTINCT FROM OLD.delivery_attempts
       OR NEW.occurred_at IS DISTINCT FROM OLD.occurred_at
       OR NEW.published_at IS DISTINCT FROM OLD.published_at
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
      RAISE EXCEPTION 'Preparation retry scheduling may change only availability'
        USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  SELECT * INTO STRICT v_context FROM public.preparation_transition_contexts
   WHERE backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND completed_at IS NULL;

  IF TG_TABLE_NAME = 'preparation_tickets' AND TG_OP = 'INSERT' THEN
    IF v_context.context_kind <> 'intake'
       OR NEW.preparation_dispatch_id IS DISTINCT FROM v_context.preparation_dispatch_id
       OR NEW.source_snapshot_fingerprint IS DISTINCT FROM v_context.source_snapshot_fingerprint
       OR NEW.status <> 'queued' THEN
      RAISE EXCEPTION 'Preparation Ticket insert is outside intake context' USING ERRCODE = '42501';
    END IF;
  ELSIF TG_TABLE_NAME = 'preparation_items' AND TG_OP = 'INSERT' THEN
    IF v_context.context_kind <> 'intake'
       OR NOT EXISTS (
         SELECT 1 FROM public.preparation_tickets AS tickets
          WHERE tickets.id = NEW.preparation_ticket_id
            AND tickets.preparation_dispatch_id = v_context.preparation_dispatch_id
       ) OR NEW.status <> 'queued' THEN
      RAISE EXCEPTION 'Preparation Item insert is outside intake context' USING ERRCODE = '42501';
    END IF;
  ELSIF TG_TABLE_NAME = 'preparation_dispatches' AND TG_OP = 'UPDATE' THEN
    IF v_context.context_kind <> 'intake'
       OR NEW.id IS DISTINCT FROM v_context.preparation_dispatch_id
       OR OLD.status <> 'pending' OR NEW.status <> 'dispatched' THEN
      RAISE EXCEPTION 'Preparation Dispatch update is outside intake context' USING ERRCODE = '42501';
    END IF;
  ELSIF TG_TABLE_NAME = 'outbox_events' AND TG_OP = 'UPDATE' THEN
    IF v_context.context_kind <> 'intake'
       OR NEW.id IS DISTINCT FROM v_context.outbox_event_id
       OR OLD.status <> 'pending' OR NEW.status <> 'published'
       OR NEW.aggregate_id IS DISTINCT FROM v_context.preparation_dispatch_id THEN
      RAISE EXCEPTION 'Preparation Outbox acknowledgement is outside intake context'
        USING ERRCODE = '42501';
    END IF;
  ELSIF TG_TABLE_NAME = 'preparation_tickets' AND TG_OP = 'UPDATE' THEN
    IF v_context.context_kind <> 'execution'
       OR NEW.id IS DISTINCT FROM v_context.preparation_ticket_id
       OR NEW.lock_version <> OLD.lock_version + 1
       OR (v_context.operation_type = 'item_start' AND NOT (
         OLD.status IN ('queued', 'in_progress') AND NEW.status = 'in_progress'
         AND NEW.completed_at IS NULL AND NEW.completed_by_actor_id IS NULL
       ))
       OR (v_context.operation_type = 'item_complete' AND NOT (
         OLD.status = 'in_progress' AND NEW.status = 'in_progress'
       ))
       OR (v_context.operation_type = 'ticket_complete' AND NOT (
         OLD.status = 'in_progress' AND NEW.status = 'completed'
         AND NEW.completed_by_actor_id = v_context.actor_id
       )) THEN
      RAISE EXCEPTION 'Preparation Ticket update is outside execution context'
        USING ERRCODE = '42501';
    END IF;
  ELSIF TG_TABLE_NAME = 'preparation_items' AND TG_OP = 'UPDATE' THEN
    IF v_context.context_kind <> 'execution'
       OR NEW.id IS DISTINCT FROM v_context.preparation_item_id
       OR (v_context.operation_type = 'item_start' AND NOT (
         OLD.status = 'queued' AND NEW.status = 'in_progress'
         AND NEW.started_by_actor_id = v_context.actor_id
       ))
       OR (v_context.operation_type = 'item_complete' AND NOT (
         OLD.status = 'in_progress' AND NEW.status = 'completed'
         AND NEW.completed_by_actor_id = v_context.actor_id
       ))
       OR v_context.operation_type = 'ticket_complete' THEN
      RAISE EXCEPTION 'Preparation Item update is outside execution context'
        USING ERRCODE = '42501';
    END IF;
  ELSIF TG_TABLE_NAME = 'preparation_execution_receipts' AND TG_OP = 'INSERT' THEN
    IF v_context.context_kind <> 'execution'
       OR NEW.preparation_ticket_id IS DISTINCT FROM v_context.preparation_ticket_id
       OR NEW.preparation_item_id IS DISTINCT FROM v_context.preparation_item_id
       OR NEW.operation_type IS DISTINCT FROM v_context.operation_type
       OR NEW.idempotency_key IS DISTINCT FROM v_context.idempotency_key
       OR NEW.request_fingerprint IS DISTINCT FROM v_context.request_fingerprint
       OR NEW.actor_id IS DISTINCT FROM v_context.actor_id THEN
      RAISE EXCEPTION 'Preparation receipt insert is outside execution context'
        USING ERRCODE = '42501';
    END IF;
  ELSE
    RAISE EXCEPTION 'Preparation runtime mutation is not approved' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact Preparation transition context is required' USING ERRCODE = '42501';
END;
$$;


--
-- Name: guard_preparation_settlement_handoff_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_preparation_settlement_handoff_insert() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_owner name;
  v_context public.preparation_settlement_contexts%ROWTYPE;
BEGIN
  SELECT roles.rolname INTO STRICT v_owner
    FROM pg_class AS relations
    JOIN pg_roles AS roles ON roles.oid = relations.relowner
   WHERE relations.oid = TG_RELID;
  IF session_user = v_owner OR pg_has_role(session_user, v_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME = 'outbox_events' THEN
    IF NEW.event_type <> 'preparation.dispatch_requested' THEN
      RETURN NEW;
    END IF;
  END IF;

  SELECT * INTO STRICT v_context
    FROM public.preparation_settlement_contexts AS contexts
   WHERE contexts.backend_pid = pg_backend_pid()
     AND contexts.transaction_id = txid_current()
     AND contexts.completed_at IS NULL;

  IF TG_TABLE_NAME = 'preparation_dispatches' THEN
    IF NEW.id IS DISTINCT FROM v_context.preparation_dispatch_id
       OR NEW.order_id IS DISTINCT FROM v_context.order_id
       OR NEW.payment_id IS DISTINCT FROM v_context.payment_id
       OR NEW.branch_id IS DISTINCT FROM v_context.branch_id
       OR NEW.status <> 'pending'
       OR NEW.idempotency_key IS DISTINCT FROM
          'payment-settlement:' || v_context.payment_id::text
       OR NEW.requested_at IS DISTINCT FROM v_context.settled_at THEN
      RAISE EXCEPTION 'Preparation Dispatch insert lacks exact settlement provenance'
        USING ERRCODE = '42501';
    END IF;
  ELSIF TG_TABLE_NAME = 'outbox_events' THEN
    IF NEW.id IS DISTINCT FROM v_context.outbox_event_id
       OR NEW.event_key IS DISTINCT FROM
          'preparation.dispatch_requested:' || v_context.preparation_dispatch_id::text
       OR NEW.aggregate_type <> 'PreparationDispatch'
       OR NEW.aggregate_id IS DISTINCT FROM v_context.preparation_dispatch_id
       OR NEW.payload IS DISTINCT FROM jsonb_build_object(
         'order_id', v_context.order_id::text,
         'payment_id', v_context.payment_id::text,
         'branch_id', v_context.branch_id::text
       )
       OR NEW.status <> 'pending'
       OR NEW.delivery_attempts <> 0
       OR NEW.occurred_at IS DISTINCT FROM v_context.settled_at
       OR NEW.available_at IS DISTINCT FROM v_context.settled_at THEN
      RAISE EXCEPTION 'Preparation Outbox insert lacks exact settlement provenance'
        USING ERRCODE = '42501';
    END IF;
  ELSE
    RAISE EXCEPTION 'Unsupported Preparation settlement relation' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact current-transaction settlement context is required'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: identity_authenticate_credentials(uuid, character varying, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_authenticate_credentials(p_organization_id uuid, p_username character varying, p_password character varying) RETURNS TABLE(user_id uuid, organization_id uuid, session_id uuid, session_secret character varying, csrf_token character varying, idle_expires_at timestamp with time zone, absolute_expires_at timestamp with time zone)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_user public.users%ROWTYPE;
  v_user_found boolean := false;
  v_password_digest varchar := '$2a$12$dq85BXQldA2vG8XYS2G.s.e2Dd6Fxu/uAQPZnCVOihRDkt4IV3cNm';
  v_password_valid boolean := false;
  v_now timestamptz := clock_timestamp();
  v_session_id uuid;
  v_session_secret varchar;
  v_csrf_token varchar;
  v_idle_expires_at timestamptz;
  v_absolute_expires_at timestamptz;
BEGIN
  IF p_organization_id IS NOT NULL
    AND p_username IS NOT NULL
    AND length(btrim(p_username)) BETWEEN 1 AND 100 THEN
    SELECT users.* INTO v_user
    FROM public.users AS users
    WHERE users.organization_id = p_organization_id
      AND lower(users.username) = lower(btrim(p_username))
    FOR UPDATE;
    IF FOUND THEN
      v_user_found := true;
      v_password_digest := v_user.encrypted_password;
    END IF;
  END IF;

  IF p_password IS NOT NULL AND length(p_password) BETWEEN 1 AND 128
    AND v_password_digest COLLATE "C" ~ '^\$2[aby]\$[0-9]{2}\$[./A-Za-z0-9]{53}$' THEN
    v_password_valid := public.crypt(p_password, v_password_digest) = v_password_digest;
  ELSE
    PERFORM public.crypt(COALESCE(p_password, ''),
      '$2a$12$dq85BXQldA2vG8XYS2G.s.e2Dd6Fxu/uAQPZnCVOihRDkt4IV3cNm');
  END IF;

  IF NOT v_user_found OR v_user.status <> 'active' THEN
    RETURN;
  END IF;
  IF v_user.locked_at IS NOT NULL
    AND v_user.locked_at > v_now - interval '15 minutes' THEN
    RETURN;
  END IF;

  IF NOT v_password_valid THEN
    UPDATE public.users
    SET failed_attempts = CASE
          WHEN locked_at IS NOT NULL AND locked_at <= v_now - interval '15 minutes' THEN 1
          ELSE failed_attempts + 1
        END,
        locked_at = CASE
          WHEN locked_at IS NOT NULL AND locked_at <= v_now - interval '15 minutes' THEN NULL
          WHEN failed_attempts + 1 >= 5 THEN COALESCE(locked_at, v_now)
          ELSE locked_at
        END,
        lock_version = lock_version + 1,
        updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
    WHERE id = v_user.id;
    RETURN;
  END IF;

  IF v_user.failed_attempts <> 0 OR v_user.locked_at IS NOT NULL THEN
    UPDATE public.users
    SET failed_attempts = 0,
        locked_at = NULL,
        lock_version = lock_version + 1,
        updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
    WHERE id = v_user.id;
  END IF;

  v_session_id := public.gen_random_uuid();
  v_session_secret := rtrim(translate(
    replace(encode(public.gen_random_bytes(32), 'base64'), chr(10), ''), '+/', '-_'
  ), '=');
  v_csrf_token := rtrim(translate(
    replace(encode(public.gen_random_bytes(32), 'base64'), chr(10), ''), '+/', '-_'
  ), '=');
  v_absolute_expires_at := v_now + interval '12 hours';
  v_idle_expires_at := v_now + interval '30 minutes';

  INSERT INTO public.authentication_sessions (
    id, user_id, secret_verifier_digest, csrf_verifier_digest,
    authenticated_at, last_seen_at, idle_expires_at, absolute_expires_at,
    lock_version, created_at, updated_at
  ) VALUES (
    v_session_id,
    v_user.id,
    encode(public.digest(convert_to(v_session_secret, 'UTF8'), 'sha256'), 'hex'),
    encode(public.digest(convert_to(v_csrf_token, 'UTF8'), 'sha256'), 'hex'),
    v_now, v_now, v_idle_expires_at, v_absolute_expires_at, 0, v_now, v_now
  );

  RETURN QUERY SELECT
    v_user.id,
    v_user.organization_id,
    v_session_id,
    v_session_secret,
    v_csrf_token,
    v_idle_expires_at,
    v_absolute_expires_at;
END;
$_$;


--
-- Name: identity_authenticate_session(uuid, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_authenticate_session(p_session_id uuid, p_session_secret character varying) RETURNS TABLE(user_id uuid, organization_id uuid, session_id uuid, idle_expires_at timestamp with time zone, absolute_expires_at timestamp with time zone)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_session_user_id uuid;
  v_session public.authentication_sessions%ROWTYPE;
  v_user public.users%ROWTYPE;
  v_now timestamptz := clock_timestamp();
  v_secret_digest varchar;
  v_idle_expires_at timestamptz;
BEGIN
  IF p_session_id IS NULL OR p_session_secret IS NULL OR length(p_session_secret) NOT BETWEEN 32 AND 128 THEN
    RETURN;
  END IF;
  v_secret_digest := encode(
    public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
  );

  SELECT sessions.user_id INTO v_session_user_id
  FROM public.authentication_sessions AS sessions
  WHERE sessions.id = p_session_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  SELECT users.* INTO v_user
  FROM public.users AS users
  WHERE users.id = v_session_user_id
  FOR SHARE;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  SELECT sessions.* INTO v_session
  FROM public.authentication_sessions AS sessions
  WHERE sessions.id = p_session_id AND sessions.user_id = v_user.id
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  IF v_session.secret_verifier_digest <> v_secret_digest
    OR v_session.revoked_at IS NOT NULL
    OR v_now >= v_session.idle_expires_at
    OR v_now >= v_session.absolute_expires_at
    OR v_user.status <> 'active'
    OR (v_user.locked_at IS NOT NULL AND v_user.locked_at > v_now - interval '15 minutes') THEN
    RETURN;
  END IF;

  v_idle_expires_at := LEAST(v_now + interval '30 minutes', v_session.absolute_expires_at);
  UPDATE public.authentication_sessions
  SET last_seen_at = v_now,
      idle_expires_at = v_idle_expires_at,
      lock_version = lock_version + 1,
      updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
  WHERE id = v_session.id;

  RETURN QUERY SELECT
    v_user.id,
    v_user.organization_id,
    v_session.id,
    v_idle_expires_at,
    v_session.absolute_expires_at;
END;
$$;


--
-- Name: identity_business_webauthn_authenticated_context(uuid, uuid, uuid, character varying, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_business_webauthn_authenticated_context(p_user_id uuid, p_session_id uuid, p_branch_id uuid, p_mode character varying, p_new_user_handle character varying DEFAULT NULL::character varying) RETURNS TABLE(user_id uuid, organization_id uuid, username character varying, role_code character varying, user_handle character varying, credential_ids jsonb)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_user public.users%ROWTYPE;
  v_session public.authentication_sessions%ROWTYPE;
  v_role_code varchar;
  v_user_handle varchar;
  v_now timestamptz := clock_timestamp();
  v_credential_ids jsonb;
  v_has_mfa boolean;
BEGIN
  IF p_mode NOT IN ('registration', 'session_mfa', 'action_step_up') THEN
    RETURN;
  END IF;

  SELECT users.* INTO v_user
    FROM public.users AS users
   WHERE users.id = p_user_id
     AND users.status = 'active';
  SELECT sessions.* INTO v_session
    FROM public.authentication_sessions AS sessions
   WHERE sessions.id = p_session_id
     AND sessions.user_id = p_user_id
     AND sessions.revoked_at IS NULL
     AND sessions.idle_expires_at > v_now
     AND sessions.absolute_expires_at > v_now;
  IF v_user.id IS NULL OR v_session.id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.branches AS branches
     WHERE branches.id = p_branch_id
       AND branches.organization_id = v_user.organization_id
       AND branches.platform_status = 'active'
  ) THEN
    RETURN;
  END IF;

  SELECT roles.role_code INTO v_role_code
    FROM public.role_assignments AS roles
   WHERE roles.user_id = v_user.id
     AND roles.organization_id = v_user.organization_id
     AND roles.terminated_at IS NULL
     AND roles.effective_from <= v_now
     AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
     AND ((roles.role_code = 'owner' AND roles.branch_id IS NULL)
       OR (roles.role_code IN ('branch_manager', 'staff') AND roles.branch_id = p_branch_id))
   ORDER BY CASE roles.role_code WHEN 'owner' THEN 0 WHEN 'branch_manager' THEN 1 ELSE 2 END
   LIMIT 1;
  IF v_role_code IS NULL THEN
    RETURN;
  END IF;

  SELECT COALESCE(jsonb_agg(credentials.credential_id ORDER BY credentials.id), '[]'::jsonb)
    INTO v_credential_ids
    FROM public.business_webauthn_credentials AS credentials
   WHERE credentials.user_id = v_user.id
     AND credentials.revoked_at IS NULL;
  SELECT EXISTS (
    SELECT 1 FROM public.session_mfa_assurances AS assurances
     WHERE assurances.user_id = v_user.id
       AND assurances.session_id = v_session.id
       AND assurances.organization_id = v_user.organization_id
       AND assurances.action_code = 'identity.session.mfa'
       AND assurances.branch_id IS NOT DISTINCT FROM
         CASE WHEN v_role_code = 'owner' THEN NULL::uuid ELSE p_branch_id END
       AND assurances.invalidated_at IS NULL
       AND assurances.verified_at <= v_now
       AND assurances.expires_at > v_now
  ) INTO v_has_mfa;

  IF p_mode = 'registration' THEN
    IF jsonb_array_length(v_credential_ids) > 0 AND NOT v_has_mfa THEN
      RETURN;
    END IF;
    IF jsonb_array_length(v_credential_ids) = 0
       AND v_session.authenticated_at < v_now - interval '10 minutes' THEN
      RETURN;
    END IF;
    IF p_new_user_handle IS NULL OR length(p_new_user_handle) NOT BETWEEN 16 AND 128 THEN
      RETURN;
    END IF;
    INSERT INTO public.business_webauthn_accounts (
      user_id, user_handle, created_at, updated_at
    ) VALUES (v_user.id, p_new_user_handle, v_now, v_now)
    ON CONFLICT ON CONSTRAINT business_webauthn_accounts_pkey DO NOTHING;
  ELSIF jsonb_array_length(v_credential_ids) = 0 THEN
    RETURN;
  ELSIF p_mode = 'action_step_up' AND NOT v_has_mfa THEN
    RETURN;
  END IF;

  SELECT accounts.user_handle INTO v_user_handle
    FROM public.business_webauthn_accounts AS accounts
   WHERE accounts.user_id = v_user.id;
  RETURN QUERY SELECT v_user.id, v_user.organization_id, v_user.username,
    v_role_code, v_user_handle, v_credential_ids;
END
$$;


--
-- Name: identity_business_webauthn_authentication_context(uuid, character varying, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_business_webauthn_authentication_context(p_organization_id uuid, p_username character varying, p_branch_id uuid) RETURNS TABLE(user_id uuid, organization_id uuid, username character varying, role_code character varying, credential_ids jsonb)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_user public.users%ROWTYPE;
  v_role_code varchar;
  v_now timestamptz := clock_timestamp();
  v_credential_ids jsonb;
BEGIN
  SELECT users.* INTO v_user
    FROM public.users AS users
   WHERE users.organization_id = p_organization_id
     AND lower(users.username) = lower(btrim(p_username))
     AND users.status = 'active'
   LIMIT 1;
  IF NOT FOUND OR NOT EXISTS (
    SELECT 1 FROM public.branches AS branches
     WHERE branches.id = p_branch_id
       AND branches.organization_id = v_user.organization_id
       AND branches.platform_status = 'active'
  ) THEN
    RETURN;
  END IF;

  SELECT roles.role_code INTO v_role_code
    FROM public.role_assignments AS roles
   WHERE roles.user_id = v_user.id
     AND roles.organization_id = v_user.organization_id
     AND roles.terminated_at IS NULL
     AND roles.effective_from <= v_now
     AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
     AND ((roles.role_code = 'owner' AND roles.branch_id IS NULL)
       OR (roles.role_code IN ('branch_manager', 'staff') AND roles.branch_id = p_branch_id))
   ORDER BY CASE roles.role_code WHEN 'owner' THEN 0 WHEN 'branch_manager' THEN 1 ELSE 2 END
   LIMIT 1;
  IF v_role_code IS NULL THEN
    RETURN;
  END IF;

  SELECT COALESCE(jsonb_agg(credentials.credential_id ORDER BY credentials.id), '[]'::jsonb)
    INTO v_credential_ids
    FROM public.business_webauthn_credentials AS credentials
   WHERE credentials.user_id = v_user.id
     AND credentials.revoked_at IS NULL;
  IF jsonb_array_length(v_credential_ids) = 0 THEN
    RETURN;
  END IF;

  RETURN QUERY SELECT v_user.id, v_user.organization_id, v_user.username,
    v_role_code, v_credential_ids;
END
$$;


--
-- Name: identity_business_webauthn_claim_ceremony(uuid, character varying, uuid, uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_business_webauthn_claim_ceremony(p_ceremony_id uuid, p_purpose character varying, p_user_id uuid DEFAULT NULL::uuid, p_session_id uuid DEFAULT NULL::uuid, p_branch_id uuid DEFAULT NULL::uuid) RETURNS TABLE(ceremony_id uuid, user_id uuid, session_id uuid, organization_id uuid, branch_id uuid, purpose character varying, action_code character varying, resource_type character varying, resource_reference character varying, approval_decision character varying, intent_digest character varying, challenge text)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_now timestamptz := clock_timestamp();
BEGIN
  RETURN QUERY
  UPDATE public.business_webauthn_ceremonies AS ceremonies
     SET consumed_at = v_now,
         verification_started_at = v_now,
         outcome = 'attempted',
         updated_at = v_now
   WHERE ceremonies.id = p_ceremony_id
     AND ceremonies.purpose = p_purpose
     AND (p_user_id IS NULL OR ceremonies.user_id = p_user_id)
     AND (p_session_id IS NULL OR ceremonies.session_id = p_session_id)
     AND (p_branch_id IS NULL OR ceremonies.branch_id = p_branch_id)
     AND ceremonies.consumed_at IS NULL
     AND ceremonies.expires_at > v_now
  RETURNING ceremonies.id, ceremonies.user_id, ceremonies.session_id,
    ceremonies.organization_id, ceremonies.branch_id, ceremonies.purpose,
    ceremonies.action_code, ceremonies.resource_type, ceremonies.resource_reference,
    ceremonies.approval_decision, ceremonies.intent_digest, ceremonies.challenge;
END
$$;


--
-- Name: identity_business_webauthn_complete(uuid, character varying, uuid, character varying, text, bigint, character varying, character varying, jsonb, boolean, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_business_webauthn_complete(p_ceremony_id uuid, p_operation character varying, p_credential_record_id uuid, p_external_credential_id character varying, p_public_key text, p_sign_count bigint, p_nickname character varying, p_authenticator_attachment character varying, p_transports jsonb, p_backup_eligible boolean, p_backed_up boolean) RETURNS TABLE(credential_record_id uuid, assurance_id uuid, user_id uuid, organization_id uuid, session_id uuid, session_secret character varying, csrf_token character varying, expires_at timestamp with time zone)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_ceremony public.business_webauthn_ceremonies%ROWTYPE;
  v_credential public.business_webauthn_credentials%ROWTYPE;
  v_session public.authentication_sessions%ROWTYPE;
  v_issued record;
  v_role_code varchar;
  v_branch_scope uuid;
  v_assurance_id uuid;
  v_session_id uuid;
  v_session_secret varchar;
  v_csrf_token varchar;
  v_expires_at timestamptz;
  v_now timestamptz := clock_timestamp();
BEGIN
  SELECT ceremonies.* INTO v_ceremony
    FROM public.business_webauthn_ceremonies AS ceremonies
   WHERE ceremonies.id = p_ceremony_id
     AND ceremonies.outcome = 'attempted'
     AND ceremonies.consumed_at IS NOT NULL
   FOR UPDATE;
  IF v_ceremony.id IS NULL OR p_operation <> v_ceremony.purpose
     OR p_sign_count < 0 THEN
    RETURN;
  END IF;

  IF p_operation = 'registration' THEN
    IF p_credential_record_id IS NULL OR p_external_credential_id IS NULL
       OR p_public_key IS NULL OR p_nickname IS NULL
       OR length(p_nickname) NOT BETWEEN 1 AND 120
       OR jsonb_typeof(p_transports) <> 'array'
       OR jsonb_array_length(p_transports) > 8 THEN
      RETURN;
    END IF;
    INSERT INTO public.business_webauthn_credentials (
      id, user_id, credential_id, public_key, sign_count, nickname,
      authenticator_attachment, transports, backup_eligible, backed_up,
      lock_version, created_at, updated_at
    ) VALUES (
      p_credential_record_id, v_ceremony.user_id, p_external_credential_id,
      p_public_key, p_sign_count, p_nickname, p_authenticator_attachment,
      p_transports, p_backup_eligible, p_backed_up, 0, v_now, v_now
    );
    SELECT credentials.* INTO v_credential
      FROM public.business_webauthn_credentials AS credentials
     WHERE credentials.id = p_credential_record_id;
  ELSE
    SELECT credentials.* INTO v_credential
      FROM public.business_webauthn_credentials AS credentials
     WHERE credentials.id = p_credential_record_id
       AND credentials.user_id = v_ceremony.user_id
       AND credentials.revoked_at IS NULL
     FOR UPDATE;
    IF v_credential.id IS NULL THEN
      RETURN;
    END IF;
    UPDATE public.business_webauthn_credentials AS credentials
       SET sign_count = p_sign_count,
           backed_up = p_backed_up,
           last_used_at = v_now,
           lock_version = credentials.lock_version + 1,
           updated_at = v_now
     WHERE credentials.id = v_credential.id;
  END IF;

  SELECT roles.role_code INTO v_role_code
    FROM public.role_assignments AS roles
   WHERE roles.user_id = v_ceremony.user_id
     AND roles.organization_id = v_ceremony.organization_id
     AND roles.terminated_at IS NULL
     AND roles.effective_from <= v_now
     AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
     AND ((roles.role_code = 'owner' AND roles.branch_id IS NULL)
       OR (roles.role_code IN ('branch_manager', 'staff')
         AND roles.branch_id = v_ceremony.branch_id))
   ORDER BY CASE roles.role_code WHEN 'owner' THEN 0 WHEN 'branch_manager' THEN 1 ELSE 2 END
   LIMIT 1;
  IF v_role_code IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'IBW01', MESSAGE = 'business role is no longer effective';
  END IF;
  v_branch_scope := CASE WHEN v_role_code = 'owner' THEN NULL::uuid ELSE v_ceremony.branch_id END;

  IF p_operation = 'authentication' THEN
    SELECT * INTO v_issued
      FROM public.identity_issue_webauthn_session(v_ceremony.user_id);
    IF v_issued.session_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'IBW02', MESSAGE = 'WebAuthn session issue failed';
    END IF;
    v_session_id := v_issued.session_id;
    v_session_secret := v_issued.session_secret;
    v_csrf_token := v_issued.csrf_token;
    v_expires_at := LEAST(v_now + interval '30 minutes', v_issued.absolute_expires_at);
  ELSE
    SELECT sessions.* INTO v_session
      FROM public.authentication_sessions AS sessions
     WHERE sessions.id = v_ceremony.session_id
       AND sessions.user_id = v_ceremony.user_id
       AND sessions.revoked_at IS NULL
       AND sessions.idle_expires_at > v_now
       AND sessions.absolute_expires_at > v_now
     FOR SHARE;
    IF v_session.id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'IBW03', MESSAGE = 'business session is no longer active';
    END IF;
    v_session_id := v_session.id;
    v_expires_at := LEAST(v_now + interval '30 minutes', v_session.absolute_expires_at);
  END IF;

  IF p_operation IN ('registration', 'authentication', 'session_mfa') THEN
    v_assurance_id := public.gen_random_uuid();
    INSERT INTO public.session_mfa_assurances (
      id, session_id, user_id, organization_id, branch_id, action_code,
      factor_class, verified_at, expires_at, created_at, updated_at
    ) VALUES (
      v_assurance_id, v_session_id, v_ceremony.user_id, v_ceremony.organization_id,
      v_branch_scope, 'identity.session.mfa', 'webauthn', v_now,
      v_expires_at, v_now, v_now
    );
  ELSIF p_operation = 'action_step_up' THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.session_mfa_assurances AS assurances
       WHERE assurances.user_id = v_ceremony.user_id
         AND assurances.session_id = v_session_id
         AND assurances.organization_id = v_ceremony.organization_id
         AND assurances.action_code = 'identity.session.mfa'
         AND assurances.branch_id IS NOT DISTINCT FROM v_branch_scope
         AND assurances.invalidated_at IS NULL
         AND assurances.verified_at <= v_now
         AND assurances.expires_at > v_now
    ) THEN
      RAISE EXCEPTION USING ERRCODE = 'IBW04', MESSAGE = 'Session MFA is no longer active';
    END IF;
    v_assurance_id := public.gen_random_uuid();
    v_expires_at := LEAST(v_now + interval '2 minutes', v_session.absolute_expires_at);
    INSERT INTO public.business_action_assurances (
      id, ceremony_id, credential_id, user_id, session_id, organization_id,
      branch_id, action_code, resource_type, resource_reference,
      approval_decision, intent_digest, verified_at, expires_at,
      created_at, updated_at
    ) VALUES (
      v_assurance_id, v_ceremony.id, v_credential.id, v_ceremony.user_id,
      v_session_id, v_ceremony.organization_id, v_ceremony.branch_id,
      v_ceremony.action_code, v_ceremony.resource_type,
      v_ceremony.resource_reference, v_ceremony.approval_decision,
      v_ceremony.intent_digest, v_now, v_expires_at, v_now, v_now
    );
  ELSE
    RAISE EXCEPTION USING ERRCODE = 'IBW05', MESSAGE = 'unsupported business WebAuthn completion';
  END IF;

  INSERT INTO public.business_authentication_events (
    id, user_id, session_id, organization_id, branch_id, action,
    target_type, target_reference, outcome, metadata, occurred_at, created_at
  ) VALUES (
    public.gen_random_uuid(), v_ceremony.user_id, v_session_id,
    v_ceremony.organization_id, v_ceremony.branch_id,
    CASE p_operation
      WHEN 'registration' THEN 'identity.business.webauthn.registered'
      WHEN 'authentication' THEN 'identity.business.webauthn.authentication_succeeded'
      WHEN 'session_mfa' THEN 'identity.business.session_mfa.succeeded'
      ELSE 'identity.business.action_step_up.succeeded'
    END,
    CASE WHEN p_operation = 'action_step_up' THEN 'business_action_assurance'
      WHEN p_operation = 'session_mfa' THEN 'session_mfa_assurance'
      WHEN p_operation = 'authentication' THEN 'authentication_session'
      ELSE 'business_webauthn_credential' END,
    CASE WHEN p_operation IN ('action_step_up', 'session_mfa') THEN v_assurance_id::text
      WHEN p_operation = 'authentication' THEN v_session_id::text ELSE v_credential.id::text END,
    'succeeded',
    jsonb_build_object(
      'credential_id', v_credential.id,
      'policy_version', 'business-webauthn-step-up-v1',
      'action_code', v_ceremony.action_code,
      'intent_digest', v_ceremony.intent_digest
    ),
    v_now, v_now
  );
  UPDATE public.business_webauthn_ceremonies AS ceremonies
     SET outcome = 'succeeded', updated_at = v_now
   WHERE ceremonies.id = v_ceremony.id;

  RETURN QUERY SELECT v_credential.id, v_assurance_id, v_ceremony.user_id,
    v_ceremony.organization_id, v_session_id, v_session_secret, v_csrf_token,
    v_expires_at;
END
$$;


--
-- Name: identity_business_webauthn_create_ceremony(uuid, uuid, uuid, character varying, character varying, character varying, character varying, character varying, character varying, text, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_business_webauthn_create_ceremony(p_user_id uuid, p_session_id uuid, p_branch_id uuid, p_purpose character varying, p_action_code character varying, p_resource_type character varying, p_resource_reference character varying, p_approval_decision character varying, p_intent_digest character varying, p_challenge text, p_expires_at timestamp with time zone) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_user public.users%ROWTYPE;
  v_session public.authentication_sessions%ROWTYPE;
  v_role_code varchar;
  v_id uuid := public.gen_random_uuid();
  v_now timestamptz := clock_timestamp();
  v_active_credentials integer;
  v_has_mfa boolean;
BEGIN
  IF p_purpose NOT IN ('registration', 'authentication', 'session_mfa', 'action_step_up')
     OR p_challenge IS NULL OR length(p_challenge) NOT BETWEEN 16 AND 4096
     OR p_expires_at <= v_now OR p_expires_at > v_now + interval '5 minutes' THEN
    RETURN NULL;
  END IF;
  IF (p_purpose = 'action_step_up') IS DISTINCT FROM
    (p_action_code IS NOT NULL AND p_resource_type IS NOT NULL
     AND p_resource_reference IS NOT NULL AND p_approval_decision IS NOT NULL
     AND p_intent_digest ~ '^[0-9a-f]{64}$') THEN
    RETURN NULL;
  END IF;

  SELECT users.* INTO v_user FROM public.users AS users
   WHERE users.id = p_user_id AND users.status = 'active';
  IF v_user.id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.branches AS branches
     WHERE branches.id = p_branch_id
       AND branches.organization_id = v_user.organization_id
       AND branches.platform_status = 'active'
  ) THEN
    RETURN NULL;
  END IF;
  SELECT roles.role_code INTO v_role_code
    FROM public.role_assignments AS roles
   WHERE roles.user_id = v_user.id
     AND roles.organization_id = v_user.organization_id
     AND roles.terminated_at IS NULL
     AND roles.effective_from <= v_now
     AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
     AND ((roles.role_code = 'owner' AND roles.branch_id IS NULL)
       OR (roles.role_code IN ('branch_manager', 'staff') AND roles.branch_id = p_branch_id))
   ORDER BY CASE roles.role_code WHEN 'owner' THEN 0 WHEN 'branch_manager' THEN 1 ELSE 2 END
   LIMIT 1;
  IF v_role_code IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT count(*) INTO v_active_credentials
    FROM public.business_webauthn_credentials AS credentials
   WHERE credentials.user_id = v_user.id AND credentials.revoked_at IS NULL;
  IF p_purpose = 'authentication' THEN
    IF p_session_id IS NOT NULL OR v_active_credentials = 0 THEN
      RETURN NULL;
    END IF;
  ELSE
    SELECT sessions.* INTO v_session
      FROM public.authentication_sessions AS sessions
     WHERE sessions.id = p_session_id
       AND sessions.user_id = v_user.id
       AND sessions.revoked_at IS NULL
       AND sessions.idle_expires_at > v_now
       AND sessions.absolute_expires_at > v_now;
    IF v_session.id IS NULL THEN
      RETURN NULL;
    END IF;
    SELECT EXISTS (
      SELECT 1 FROM public.session_mfa_assurances AS assurances
       WHERE assurances.user_id = v_user.id
         AND assurances.session_id = v_session.id
         AND assurances.organization_id = v_user.organization_id
         AND assurances.action_code = 'identity.session.mfa'
         AND assurances.branch_id IS NOT DISTINCT FROM
           CASE WHEN v_role_code = 'owner' THEN NULL::uuid ELSE p_branch_id END
         AND assurances.invalidated_at IS NULL
         AND assurances.verified_at <= v_now
         AND assurances.expires_at > v_now
    ) INTO v_has_mfa;
    IF p_purpose = 'registration' AND
       ((v_active_credentials > 0 AND NOT v_has_mfa)
        OR (v_active_credentials = 0 AND v_session.authenticated_at < v_now - interval '10 minutes')) THEN
      RETURN NULL;
    END IF;
    IF p_purpose IN ('session_mfa', 'action_step_up') AND v_active_credentials = 0 THEN
      RETURN NULL;
    END IF;
    IF p_purpose = 'action_step_up' AND NOT v_has_mfa THEN
      RETURN NULL;
    END IF;
  END IF;

  INSERT INTO public.business_webauthn_ceremonies (
    id, user_id, session_id, organization_id, branch_id, purpose, action_code,
    resource_type, resource_reference, approval_decision, intent_digest,
    challenge, expires_at, created_at, updated_at
  ) VALUES (
    v_id, v_user.id, p_session_id, v_user.organization_id, p_branch_id, p_purpose,
    p_action_code, p_resource_type, p_resource_reference, p_approval_decision,
    p_intent_digest, p_challenge, p_expires_at, v_now, v_now
  );
  RETURN v_id;
END
$_$;


--
-- Name: identity_business_webauthn_credential(uuid, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_business_webauthn_credential(p_ceremony_id uuid, p_credential_id character varying) RETURNS TABLE(credential_record_id uuid, external_credential_id character varying, public_key text, sign_count bigint)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT credentials.id, credentials.credential_id, credentials.public_key,
    credentials.sign_count
    FROM public.business_webauthn_ceremonies AS ceremonies
    JOIN public.business_webauthn_credentials AS credentials
      ON credentials.user_id = ceremonies.user_id
   WHERE ceremonies.id = p_ceremony_id
     AND ceremonies.outcome = 'attempted'
     AND credentials.credential_id = p_credential_id
     AND credentials.revoked_at IS NULL
   LIMIT 1
$$;


--
-- Name: identity_business_webauthn_mark_failed(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_business_webauthn_mark_failed(p_ceremony_id uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_changed integer;
BEGIN
  UPDATE public.business_webauthn_ceremonies AS ceremonies
     SET outcome = 'failed', updated_at = clock_timestamp()
   WHERE ceremonies.id = p_ceremony_id
     AND ceremonies.outcome = 'attempted';
  GET DIAGNOSTICS v_changed = ROW_COUNT;
  RETURN v_changed = 1;
END
$$;


--
-- Name: identity_consume_business_action_assurance(uuid, uuid, uuid, uuid, uuid, character varying, character varying, character varying, character varying, character varying, uuid, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_consume_business_action_assurance(p_assurance_id uuid, p_user_id uuid, p_session_id uuid, p_organization_id uuid, p_branch_id uuid, p_action_code character varying, p_resource_type character varying, p_resource_reference character varying, p_approval_decision character varying, p_intent_digest character varying, p_consumption_reference uuid, p_evaluated_at timestamp with time zone) RETURNS TABLE(assurance_id uuid, verified_at timestamp with time zone, expires_at timestamp with time zone)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_record public.business_action_assurances%ROWTYPE;
  v_changed_at timestamptz;
BEGIN
  SELECT assurances.* INTO v_record
    FROM public.business_action_assurances AS assurances
    JOIN public.authentication_sessions AS sessions
      ON sessions.id = assurances.session_id
     AND sessions.user_id = assurances.user_id
    JOIN public.business_webauthn_credentials AS credentials
      ON credentials.id = assurances.credential_id
   WHERE assurances.id = p_assurance_id
     AND assurances.user_id = p_user_id
     AND assurances.session_id = p_session_id
     AND assurances.organization_id = p_organization_id
     AND assurances.branch_id = p_branch_id
     AND assurances.action_code = p_action_code
     AND assurances.resource_type = p_resource_type
     AND assurances.resource_reference = p_resource_reference
     AND assurances.approval_decision = p_approval_decision
     AND assurances.intent_digest = p_intent_digest
     AND assurances.consumed_at IS NULL
     AND assurances.verified_at <= p_evaluated_at
     AND assurances.expires_at > p_evaluated_at
     AND sessions.revoked_at IS NULL
     AND sessions.idle_expires_at > p_evaluated_at
     AND sessions.absolute_expires_at > p_evaluated_at
     AND credentials.revoked_at IS NULL
   FOR UPDATE OF assurances;
  IF v_record.id IS NULL THEN
    RETURN;
  END IF;

  v_changed_at := GREATEST(p_evaluated_at, v_record.updated_at + interval '1 microsecond');
  UPDATE public.business_action_assurances AS assurances
     SET consumed_at = p_evaluated_at,
         consumption_reference = p_consumption_reference,
         updated_at = v_changed_at
   WHERE assurances.id = v_record.id;
  INSERT INTO public.business_authentication_events (
    id, user_id, session_id, organization_id, branch_id, action,
    target_type, target_reference, outcome, metadata, occurred_at, created_at
  ) VALUES (
    public.gen_random_uuid(), p_user_id, p_session_id, p_organization_id,
    p_branch_id, 'identity.business.action_assurance.consumed',
    'business_action_assurance', v_record.id::text, 'consumed',
    jsonb_build_object(
      'action_code', p_action_code,
      'resource_type', p_resource_type,
      'resource_reference', p_resource_reference,
      'approval_decision', p_approval_decision,
      'intent_digest', p_intent_digest,
      'consumption_reference', p_consumption_reference
    ),
    p_evaluated_at, v_changed_at
  );
  RETURN QUERY SELECT v_record.id, v_record.verified_at, v_record.expires_at;
END
$$;


--
-- Name: identity_issue_webauthn_session(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_issue_webauthn_session(p_user_id uuid) RETURNS TABLE(user_id uuid, organization_id uuid, session_id uuid, session_secret character varying, csrf_token character varying, idle_expires_at timestamp with time zone, absolute_expires_at timestamp with time zone)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_user public.users%ROWTYPE;
  v_now timestamptz := clock_timestamp();
  v_session_id uuid;
  v_session_secret varchar;
  v_csrf_token varchar;
  v_idle_expires_at timestamptz;
  v_absolute_expires_at timestamptz;
BEGIN
  SELECT users.* INTO v_user
  FROM public.users AS users
  WHERE users.id = p_user_id
  FOR SHARE;
  IF NOT FOUND OR v_user.status <> 'active'
    OR (v_user.locked_at IS NOT NULL AND v_user.locked_at > v_now - interval '15 minutes') THEN
    RETURN;
  END IF;

  v_session_id := public.gen_random_uuid();
  v_session_secret := rtrim(translate(
    replace(encode(public.gen_random_bytes(32), 'base64'), chr(10), ''), '+/', '-_'
  ), '=');
  v_csrf_token := rtrim(translate(
    replace(encode(public.gen_random_bytes(32), 'base64'), chr(10), ''), '+/', '-_'
  ), '=');
  v_absolute_expires_at := v_now + interval '12 hours';
  v_idle_expires_at := v_now + interval '30 minutes';

  INSERT INTO public.authentication_sessions (
    id, user_id, secret_verifier_digest, csrf_verifier_digest,
    authenticated_at, last_seen_at, idle_expires_at, absolute_expires_at,
    lock_version, created_at, updated_at
  ) VALUES (
    v_session_id, v_user.id,
    encode(public.digest(convert_to(v_session_secret, 'UTF8'), 'sha256'), 'hex'),
    encode(public.digest(convert_to(v_csrf_token, 'UTF8'), 'sha256'), 'hex'),
    v_now, v_now, v_idle_expires_at, v_absolute_expires_at, 0, v_now, v_now
  );

  RETURN QUERY SELECT v_user.id, v_user.organization_id, v_session_id,
    v_session_secret, v_csrf_token, v_idle_expires_at, v_absolute_expires_at;
END;
$$;


--
-- Name: identity_protect_business_authentication_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_protect_business_authentication_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP = 'DELETE' OR TG_OP = 'TRUNCATE' THEN
    RAISE EXCEPTION USING ERRCODE = 'IBA01', MESSAGE = 'business authentication history is immutable';
  END IF;
  IF TG_TABLE_NAME = 'business_action_assurances' AND TG_OP = 'UPDATE' THEN
    IF ROW(NEW.id, NEW.ceremony_id, NEW.credential_id, NEW.user_id, NEW.session_id,
           NEW.organization_id, NEW.branch_id, NEW.action_code, NEW.resource_type,
           NEW.resource_reference, NEW.approval_decision, NEW.intent_digest,
           NEW.verified_at, NEW.expires_at, NEW.created_at)
       IS DISTINCT FROM
       ROW(OLD.id, OLD.ceremony_id, OLD.credential_id, OLD.user_id, OLD.session_id,
           OLD.organization_id, OLD.branch_id, OLD.action_code, OLD.resource_type,
           OLD.resource_reference, OLD.approval_decision, OLD.intent_digest,
           OLD.verified_at, OLD.expires_at, OLD.created_at)
       OR OLD.consumed_at IS NOT NULL OR NEW.consumed_at IS NULL
       OR NEW.consumption_reference IS NULL OR NEW.updated_at <= OLD.updated_at THEN
      RAISE EXCEPTION USING ERRCODE = 'IBA02', MESSAGE = 'invalid business action assurance transition';
    END IF;
  ELSIF TG_TABLE_NAME = 'business_authentication_events' AND TG_OP = 'UPDATE' THEN
    RAISE EXCEPTION USING ERRCODE = 'IBA03', MESSAGE = 'business authentication event is immutable';
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: identity_protect_owner_step_up_assurance(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_protect_owner_step_up_assurance() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.command_intent_digest IS DISTINCT FROM OLD.command_intent_digest THEN
    RAISE EXCEPTION USING
      ERRCODE = 'IOA01',
      MESSAGE = 'Owner command intent is immutable';
  END IF;

  IF OLD.assurance_consumed_at IS NOT NULL THEN
    IF NEW.assurance_consumed_at IS DISTINCT FROM OLD.assurance_consumed_at
       OR NEW.assurance_consumption_reference
          IS DISTINCT FROM OLD.assurance_consumption_reference THEN
      RAISE EXCEPTION USING
        ERRCODE = 'IOA02',
        MESSAGE = 'consumed Owner assurance is immutable';
    END IF;
  ELSIF NEW.assurance_consumed_at IS NOT NULL THEN
    IF OLD.purpose <> 'step_up' OR OLD.outcome <> 'succeeded'
       OR OLD.command_intent_digest IS NULL
       OR NEW.assurance_consumption_reference IS NULL
       OR NEW.assurance_consumed_at < OLD.consumed_at
       OR NEW.updated_at <= OLD.updated_at THEN
      RAISE EXCEPTION USING
        ERRCODE = 'IOA03',
        MESSAGE = 'invalid Owner assurance consumption transition';
    END IF;
  END IF;

  RETURN NEW;
END
$$;


--
-- Name: identity_protect_role_assignment(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_protect_role_assignment() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION USING ERRCODE = 'IAR01', MESSAGE = 'role assignment history cannot be deleted';
  END IF;
  IF TG_OP = 'UPDATE' THEN
    IF ROW(NEW.id, NEW.user_id, NEW.organization_id, NEW.brand_id, NEW.branch_id,
           NEW.role_code, NEW.effective_from, NEW.effective_until,
           NEW.owner_approval_reference, NEW.approved_by_user_id,
           NEW.approved_by_owner_membership_id, NEW.created_at)
       IS DISTINCT FROM
       ROW(OLD.id, OLD.user_id, OLD.organization_id, OLD.brand_id, OLD.branch_id,
           OLD.role_code, OLD.effective_from, OLD.effective_until,
           OLD.owner_approval_reference, OLD.approved_by_user_id,
           OLD.approved_by_owner_membership_id, OLD.created_at)
       OR OLD.terminated_at IS NOT NULL
       OR NEW.terminated_at IS NULL
       OR NEW.termination_approval_reference IS NULL
       OR num_nonnulls(NEW.terminated_by_user_id,
                        NEW.terminated_by_owner_membership_id) <> 1
       OR NEW.lock_version <> OLD.lock_version + 1
       OR NEW.updated_at <= OLD.updated_at THEN
      RAISE EXCEPTION USING ERRCODE = 'IAR02', MESSAGE = 'invalid role assignment lifecycle transition';
    END IF;
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: identity_protect_session_mfa_assurance(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_protect_session_mfa_assurance() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP = 'INSERT' AND NEW.branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
      FROM public.branches
      JOIN public.brands ON brands.id = branches.brand_id
     WHERE branches.id = NEW.branch_id
       AND brands.organization_id = NEW.organization_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE = 'IMA03', MESSAGE = 'MFA assurance Branch scope mismatch';
  END IF;
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION USING ERRCODE = 'IMA01', MESSAGE = 'MFA assurance history cannot be deleted';
  END IF;
  IF TG_OP = 'UPDATE' THEN
    IF ROW(NEW.id, NEW.session_id, NEW.user_id, NEW.organization_id, NEW.branch_id,
           NEW.action_code, NEW.factor_class, NEW.verified_at, NEW.expires_at, NEW.created_at)
       IS DISTINCT FROM
       ROW(OLD.id, OLD.session_id, OLD.user_id, OLD.organization_id, OLD.branch_id,
           OLD.action_code, OLD.factor_class, OLD.verified_at, OLD.expires_at, OLD.created_at)
       OR OLD.invalidated_at IS NOT NULL
       OR NEW.invalidated_at IS NULL
       OR NEW.invalidation_reference IS NULL
       OR NEW.updated_at <= OLD.updated_at THEN
      RAISE EXCEPTION USING ERRCODE = 'IMA02', MESSAGE = 'invalid MFA assurance lifecycle transition';
    END IF;
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: identity_protect_user_employee_link(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_protect_user_employee_link() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION USING ERRCODE = 'IUL01', MESSAGE = 'user employee link history cannot be deleted';
  END IF;
  IF TG_OP = 'UPDATE' THEN
    IF ROW(NEW.id, NEW.user_id, NEW.employee_id, NEW.organization_id,
           NEW.effective_from, NEW.effective_until,
           NEW.owner_approval_reference, NEW.approved_by_user_id,
           NEW.approved_by_owner_membership_id, NEW.created_at)
       IS DISTINCT FROM
       ROW(OLD.id, OLD.user_id, OLD.employee_id, OLD.organization_id,
           OLD.effective_from, OLD.effective_until,
           OLD.owner_approval_reference, OLD.approved_by_user_id,
           OLD.approved_by_owner_membership_id, OLD.created_at)
       OR OLD.terminated_at IS NOT NULL
       OR NEW.terminated_at IS NULL
       OR NEW.termination_approval_reference IS NULL
       OR num_nonnulls(NEW.terminated_by_user_id,
                        NEW.terminated_by_owner_membership_id) <> 1
       OR NEW.lock_version <> OLD.lock_version + 1
       OR NEW.updated_at <= OLD.updated_at THEN
      RAISE EXCEPTION USING ERRCODE = 'IUL02', MESSAGE = 'invalid user employee link lifecycle transition';
    END IF;
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: identity_reject_history_truncate(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_reject_history_truncate() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION USING ERRCODE = 'IHT01', MESSAGE = 'Identity authorization history cannot be truncated';
END
$$;


--
-- Name: identity_revoke_all_authentication_sessions(uuid, character varying, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_revoke_all_authentication_sessions(p_session_id uuid, p_session_secret character varying, p_reason character varying) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_user_id uuid;
  v_user public.users%ROWTYPE;
  v_session public.authentication_sessions%ROWTYPE;
  v_now timestamptz := clock_timestamp();
  v_revoked integer;
  v_invalidation_reference uuid := public.gen_random_uuid();
BEGIN
  IF p_session_id IS NULL OR p_session_secret IS NULL
    OR length(p_session_secret) NOT BETWEEN 32 AND 128
    OR p_reason IS NULL OR length(p_reason) NOT BETWEEN 1 AND 100 THEN
    RETURN 0;
  END IF;
  SELECT sessions.user_id INTO v_user_id
  FROM public.authentication_sessions AS sessions
  WHERE sessions.id = p_session_id;
  IF NOT FOUND THEN
    RETURN 0;
  END IF;
  SELECT users.* INTO v_user
  FROM public.users AS users
  WHERE users.id = v_user_id
  FOR SHARE;
  IF NOT FOUND OR v_user.status <> 'active' THEN
    RETURN 0;
  END IF;
  SELECT sessions.* INTO v_session
  FROM public.authentication_sessions AS sessions
  WHERE sessions.id = p_session_id AND sessions.user_id = v_user.id
  FOR UPDATE;
  IF NOT FOUND
    OR v_session.revoked_at IS NOT NULL
    OR v_now >= v_session.idle_expires_at
    OR v_now >= v_session.absolute_expires_at
    OR v_session.secret_verifier_digest <> encode(
      public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
    ) THEN
    RETURN 0;
  END IF;

  UPDATE public.authentication_sessions
  SET revoked_at = v_now,
      revocation_reason = p_reason,
      lock_version = lock_version + 1,
      updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
  WHERE user_id = v_user.id AND revoked_at IS NULL;
  GET DIAGNOSTICS v_revoked = ROW_COUNT;

  UPDATE public.session_mfa_assurances
  SET invalidated_at = v_now,
      invalidation_reference = v_invalidation_reference,
      updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
  WHERE user_id = v_user.id
    AND organization_id = v_user.organization_id
    AND invalidated_at IS NULL;

  RETURN v_revoked;
END;
$$;


--
-- Name: identity_revoke_authentication_session(uuid, character varying, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_revoke_authentication_session(p_session_id uuid, p_session_secret character varying, p_reason character varying) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_updated integer;
  v_secret_digest varchar;
BEGIN
  IF p_session_id IS NULL OR p_session_secret IS NULL
    OR length(p_session_secret) NOT BETWEEN 32 AND 128
    OR p_reason IS NULL OR length(p_reason) NOT BETWEEN 1 AND 100 THEN
    RETURN false;
  END IF;
  v_secret_digest := encode(
    public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
  );
  UPDATE public.authentication_sessions
  SET revoked_at = v_now,
      revocation_reason = p_reason,
      lock_version = lock_version + 1,
      updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
  WHERE id = p_session_id
    AND secret_verifier_digest = v_secret_digest
    AND revoked_at IS NULL;
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated = 1 THEN
    RETURN true;
  END IF;
  RETURN EXISTS (
    SELECT 1 FROM public.authentication_sessions
    WHERE id = p_session_id
      AND secret_verifier_digest = v_secret_digest
      AND revoked_at IS NOT NULL
  );
END;
$$;


--
-- Name: identity_revoke_business_webauthn_for_recovery(uuid, uuid, uuid, uuid, uuid, character varying, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_revoke_business_webauthn_for_recovery(p_user_id uuid, p_brand_id uuid, p_owner_identity_id uuid, p_owner_session_id uuid, p_assurance_consumption_reference uuid, p_command_intent_digest character varying, p_event_time timestamp with time zone) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_user public.users%ROWTYPE;
  v_authority public.owner_webauthn_ceremonies%ROWTYPE;
  v_credential record;
  v_count integer := 0;
  v_event_time timestamptz;
BEGIN
  v_event_time := clock_timestamp();
  IF p_user_id IS NULL OR p_brand_id IS NULL OR p_owner_identity_id IS NULL
     OR p_owner_session_id IS NULL OR p_assurance_consumption_reference IS NULL
     OR p_event_time IS NULL
     OR p_command_intent_digest !~ '^[0-9a-f]{64}$'
     OR abs(extract(epoch FROM (v_event_time - p_event_time))) > 60 THEN
    RAISE EXCEPTION USING
      ERRCODE = '42501',
      MESSAGE = 'valid Owner recovery command authority is required';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended(p_assurance_consumption_reference::text, 0)
  );

  SELECT users.* INTO v_user
    FROM public.users AS users
    JOIN public.organizations AS organizations
      ON organizations.id = users.organization_id
     AND organizations.brand_id = p_brand_id
   WHERE users.id = p_user_id
     AND users.status = 'active'
   FOR SHARE OF users;

  SELECT ceremonies.* INTO v_authority
    FROM public.owner_webauthn_ceremonies AS ceremonies
    JOIN public.owner_authentication_sessions AS sessions
      ON sessions.id = ceremonies.session_id
     AND sessions.owner_identity_id = ceremonies.owner_identity_id
    JOIN public.owner_identities AS owners
      ON owners.id = ceremonies.owner_identity_id
    JOIN public.brand_owner_memberships AS memberships
      ON memberships.owner_identity_id = owners.id
     AND memberships.brand_id = p_brand_id
   WHERE ceremonies.owner_identity_id = p_owner_identity_id
     AND ceremonies.session_id = p_owner_session_id
     AND ceremonies.purpose = 'step_up'
     AND ceremonies.action_code = 'platform.owner.workforce.recovery.issue'
     AND ceremonies.target_id = p_user_id
     AND ceremonies.command_intent_digest = p_command_intent_digest
     AND ceremonies.outcome = 'succeeded'
     AND ceremonies.assurance_consumption_reference = p_assurance_consumption_reference
     AND ceremonies.assurance_consumed_at IS NOT NULL
     AND ceremonies.assurance_consumed_at <= v_event_time
     AND ceremonies.assurance_consumed_at > v_event_time - interval '5 minutes'
     AND sessions.revoked_at IS NULL
     AND sessions.idle_expires_at > v_event_time
     AND sessions.absolute_expires_at > v_event_time
     AND sessions.security_version = owners.security_version
     AND owners.status = 'active'
     AND memberships.status = 'active'
     AND memberships.effective_from <= v_event_time
     AND memberships.ended_at IS NULL
     AND NOT EXISTS (
       SELECT 1
         FROM public.business_authentication_events AS prior_events
        WHERE prior_events.action = 'identity.business.webauthn.recovery_authority.consumed'
          AND prior_events.metadata ->> 'assurance_consumption_reference' =
              p_assurance_consumption_reference::text
     )
   FOR SHARE OF ceremonies, sessions, owners, memberships;

  IF v_user.id IS NULL OR v_authority.id IS NULL THEN
    RAISE EXCEPTION USING
      ERRCODE = '42501',
      MESSAGE = 'valid Owner recovery command authority is required';
  END IF;

  INSERT INTO public.business_authentication_events (
    id, user_id, session_id, organization_id, action, target_type,
    target_reference, outcome, metadata, occurred_at, created_at
  ) VALUES (
    public.gen_random_uuid(), v_user.id, NULL, v_user.organization_id,
    'identity.business.webauthn.recovery_authority.consumed',
    'workforce_user', v_user.id::text, 'consumed',
    jsonb_build_object(
      'brand_id', p_brand_id,
      'owner_identity_id', p_owner_identity_id,
      'owner_session_id', p_owner_session_id,
      'command_intent_digest', p_command_intent_digest,
      'assurance_consumption_reference', p_assurance_consumption_reference
    ),
    v_event_time, v_event_time
  );

  UPDATE public.session_mfa_assurances AS assurances
     SET invalidated_at = v_event_time,
         invalidation_reference = p_assurance_consumption_reference,
         updated_at = GREATEST(v_event_time, assurances.updated_at + interval '1 microsecond')
   WHERE assurances.user_id = v_user.id
     AND assurances.invalidated_at IS NULL
     AND EXISTS (
       SELECT 1 FROM public.authentication_sessions AS sessions
        WHERE sessions.id = assurances.session_id
          AND sessions.user_id = v_user.id
          AND sessions.revoked_at IS NOT NULL
     );

  UPDATE public.business_webauthn_ceremonies AS ceremonies
     SET consumed_at = v_event_time,
         outcome = 'invalidated',
         updated_at = GREATEST(v_event_time, ceremonies.updated_at + interval '1 microsecond')
   WHERE ceremonies.user_id = v_user.id
     AND ceremonies.consumed_at IS NULL;

  FOR v_credential IN
    UPDATE public.business_webauthn_credentials AS credentials
       SET revoked_at = v_event_time,
           revocation_reason = 'workforce_recovery_issued',
           lock_version = credentials.lock_version + 1,
           updated_at = GREATEST(v_event_time, credentials.updated_at + interval '1 microsecond')
     WHERE credentials.user_id = v_user.id
       AND credentials.revoked_at IS NULL
    RETURNING credentials.id
  LOOP
    v_count := v_count + 1;
    INSERT INTO public.business_authentication_events (
      id, user_id, organization_id, action, target_type, target_reference,
      outcome, metadata, occurred_at, created_at
    ) VALUES (
      public.gen_random_uuid(), v_user.id, v_user.organization_id,
      'identity.business.webauthn.revoked_for_recovery',
      'business_webauthn_credential', v_credential.id::text, 'revoked',
      jsonb_build_object(
        'reason', 'workforce_recovery_issued',
        'invalidation_reference', p_assurance_consumption_reference
      ),
      v_event_time, v_event_time
    );
  END LOOP;
  RETURN v_count;
END
$_$;


--
-- Name: identity_revoke_sessions_after_user_security_change(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_revoke_sessions_after_user_security_change() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  reason text;
  revoked_time timestamptz;
BEGIN
  IF NEW.encrypted_password IS DISTINCT FROM OLD.encrypted_password THEN
    reason := 'credential_changed';
  ELSIF NEW.status IS DISTINCT FROM OLD.status AND NEW.status <> 'active' THEN
    reason := 'account_' || NEW.status;
  ELSE
    RETURN NEW;
  END IF;

  revoked_time := statement_timestamp();
  UPDATE public.authentication_sessions
     SET revoked_at = COALESCE(revoked_at, revoked_time),
         revocation_reason = COALESCE(revocation_reason, reason),
         updated_at = CASE WHEN revoked_at IS NULL THEN revoked_time ELSE updated_at END
   WHERE user_id = NEW.id
     AND revoked_at IS NULL;

  UPDATE public.session_mfa_assurances
     SET invalidated_at = COALESCE(invalidated_at, revoked_time),
         invalidation_reference = COALESCE(invalidation_reference, gen_random_uuid()),
         updated_at = CASE WHEN invalidated_at IS NULL THEN revoked_time ELSE updated_at END
   WHERE user_id = NEW.id
     AND invalidated_at IS NULL;
  RETURN NEW;
END
$$;


--
-- Name: identity_verify_session_csrf(uuid, uuid, character varying, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.identity_verify_session_csrf(p_session_id uuid, p_user_id uuid, p_session_secret character varying, p_csrf_token character varying) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_session_user_id uuid;
  v_session public.authentication_sessions%ROWTYPE;
  v_user public.users%ROWTYPE;
  v_now timestamptz := clock_timestamp();
BEGIN
  IF p_session_id IS NULL OR p_user_id IS NULL
    OR p_session_secret IS NULL OR length(p_session_secret) NOT BETWEEN 32 AND 128
    OR p_csrf_token IS NULL OR length(p_csrf_token) NOT BETWEEN 32 AND 128 THEN
    RETURN false;
  END IF;
  SELECT sessions.user_id INTO v_session_user_id
  FROM public.authentication_sessions AS sessions
  WHERE sessions.id = p_session_id;
  IF v_session_user_id IS DISTINCT FROM p_user_id THEN
    RETURN false;
  END IF;
  SELECT users.* INTO v_user
  FROM public.users AS users
  WHERE users.id = v_session_user_id
  FOR SHARE;
  IF NOT FOUND THEN
    RETURN false;
  END IF;
  SELECT sessions.* INTO v_session
  FROM public.authentication_sessions AS sessions
  WHERE sessions.id = p_session_id AND sessions.user_id = v_user.id
  FOR SHARE;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  RETURN v_session.secret_verifier_digest = encode(
      public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
    )
    AND v_session.csrf_verifier_digest = encode(
      public.digest(convert_to(p_csrf_token, 'UTF8'), 'sha256'), 'hex'
    )
    AND v_session.revoked_at IS NULL
    AND v_now < v_session.idle_expires_at
    AND v_now < v_session.absolute_expires_at
    AND v_user.status = 'active'
    AND (v_user.locked_at IS NULL OR v_user.locked_at <= v_now - interval '15 minutes');
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: order_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid NOT NULL,
    category_id uuid NOT NULL,
    category_name_snapshot character varying(200) NOT NULL,
    product_id uuid NOT NULL,
    product_name_snapshot character varying(200) NOT NULL,
    variant_id uuid NOT NULL,
    variant_name_snapshot character varying(150) NOT NULL,
    modifier_snapshot jsonb DEFAULT '[]'::jsonb NOT NULL,
    price_version_id uuid NOT NULL,
    publication_decision_reference uuid NOT NULL,
    unit_price_amount bigint NOT NULL,
    quantity integer NOT NULL,
    line_total_amount bigint NOT NULL,
    currency_code character varying(3) NOT NULL,
    menu_revision integer NOT NULL,
    quote_evaluated_at timestamp with time zone NOT NULL,
    quote_accepted_at timestamp with time zone NOT NULL,
    quote_evidence_fingerprint character varying(64) NOT NULL,
    note text,
    confirmed_at timestamp with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT order_items_amounts_exact CHECK (((unit_price_amount > 0) AND (line_total_amount > 0) AND ((line_total_amount)::numeric = ((unit_price_amount)::numeric * (quantity)::numeric)))),
    CONSTRAINT order_items_currency_vnd CHECK (((currency_code)::text = 'VND'::text)),
    CONSTRAINT order_items_evidence_timestamps_finite CHECK ((isfinite(quote_evaluated_at) AND isfinite(quote_accepted_at) AND ((confirmed_at IS NULL) OR isfinite(confirmed_at)))),
    CONSTRAINT order_items_menu_revision_nonnegative CHECK ((menu_revision >= 0)),
    CONSTRAINT order_items_modifier_snapshot_array CHECK ((jsonb_typeof(modifier_snapshot) = 'array'::text)),
    CONSTRAINT order_items_note_length CHECK (((note IS NULL) OR ((char_length(note) >= 1) AND (char_length(note) <= 500)))),
    CONSTRAINT order_items_quantity_valid CHECK (((quantity >= 1) AND (quantity <= 99))),
    CONSTRAINT order_items_quote_fingerprint_format CHECK (((quote_evidence_fingerprint)::text ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: order_catalog_terms_are_eligible(uuid, uuid, public.order_items, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.order_catalog_terms_are_eligible(p_organization_id uuid, p_branch_id uuid, p_item public.order_items, p_validate_fingerprint boolean) RETURNS boolean
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  expected_modifier_snapshot jsonb;
  serialized_modifier_snapshot text;
  semantic_evidence text;
BEGIN
  IF p_item.quote_evaluated_at > statement_timestamp()
    OR p_item.quote_accepted_at < p_item.quote_evaluated_at
    OR p_item.quote_accepted_at > statement_timestamp() THEN
    RETURN false;
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM public.catalog_price_versions AS prices
      JOIN public.product_variants AS variants
        ON variants.id = p_item.variant_id AND variants.lifecycle_status = 'active'
      JOIN public.products AS products
        ON products.id = p_item.product_id
       AND products.id = variants.product_id
       AND products.lifecycle_status = 'active'
      JOIN public.categories AS categories
        ON categories.id = p_item.category_id
       AND categories.id = products.category_id
       AND categories.lifecycle_status = 'active'
      JOIN public.branches AS branches ON branches.id = p_branch_id
      JOIN public.brands AS brands
        ON brands.id = branches.brand_id AND brands.organization_id = p_organization_id
      JOIN public.catalog_branch_assortments AS assortment
        ON assortment.organization_id = p_organization_id
       AND assortment.brand_id = brands.id
       AND assortment.branch_id = p_branch_id
       AND assortment.variant_id = variants.id
       AND assortment.included AND assortment.available
      JOIN public.catalog_branch_menus AS menu
        ON menu.organization_id = p_organization_id
       AND menu.brand_id = brands.id
       AND menu.branch_id = p_branch_id
       AND menu.publication_status = 'published'
     WHERE prices.id = p_item.price_version_id
       AND prices.organization_id = p_organization_id
       AND prices.brand_id = brands.id
       AND prices.branch_id = p_branch_id
       AND prices.variant_id = p_item.variant_id
       AND prices.lifecycle_status = 'published'
       AND prices.publication_decision_reference = p_item.publication_decision_reference
       AND prices.amount_minor = p_item.unit_price_amount
       AND prices.currency_code = p_item.currency_code
       AND prices.effective_from <= statement_timestamp()
       AND (prices.effective_until IS NULL OR prices.effective_until > statement_timestamp())
       AND categories.name = p_item.category_name_snapshot
       AND products.name = p_item.product_name_snapshot
       AND variants.name = p_item.variant_name_snapshot
       AND menu.publication_revision = p_item.menu_revision
       AND 1 = (
         SELECT count(*)
           FROM public.catalog_price_versions AS effective_prices
          WHERE effective_prices.organization_id = p_organization_id
            AND effective_prices.brand_id = brands.id
            AND effective_prices.branch_id = p_branch_id
            AND effective_prices.variant_id = p_item.variant_id
            AND effective_prices.lifecycle_status = 'published'
            AND effective_prices.effective_from <= statement_timestamp()
            AND (effective_prices.effective_until IS NULL
              OR effective_prices.effective_until > statement_timestamp())
       )
  ) THEN
    RETURN false;
  END IF;

  IF EXISTS (
    WITH applicable AS (
      SELECT DISTINCT ON (applications.modifier_group_id)
        applications.modifier_group_id, applications.position
      FROM public.catalog_modifier_applications AS applications
      JOIN public.branches AS branches ON branches.id = p_branch_id
      WHERE applications.brand_id = branches.brand_id
        AND applications.product_id = p_item.product_id
        AND applications.enabled
        AND (applications.variant_id IS NULL OR applications.variant_id = p_item.variant_id)
      ORDER BY applications.modifier_group_id,
        applications.position DESC, applications.id DESC
    )
    SELECT 1
    FROM applicable
    LEFT JOIN public.catalog_modifier_groups AS groups
      ON groups.id = applicable.modifier_group_id
     AND groups.lifecycle_status = 'active'
    WHERE groups.id IS NULL OR (
      SELECT count(*)
      FROM public.catalog_modifier_options AS options
      WHERE options.modifier_group_id = groups.id
        AND options.lifecycle_status = 'active'
    ) < groups.minimum_selections
  ) THEN
    RETURN false;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_item.modifier_snapshot) AS entries(value)
    WHERE jsonb_typeof(entries.value) <> 'object'
       OR (SELECT count(*) FROM jsonb_object_keys(entries.value)) <> 4
       OR NOT entries.value ?& ARRAY['group_id', 'group_name', 'option_id', 'option_name']
  ) THEN
    RETURN false;
  END IF;

  IF EXISTS (
    WITH applicable AS (
      SELECT DISTINCT ON (applications.modifier_group_id)
        applications.modifier_group_id, applications.position
      FROM public.catalog_modifier_applications AS applications
      JOIN public.branches AS branches ON branches.id = p_branch_id
      WHERE applications.brand_id = branches.brand_id
        AND applications.product_id = p_item.product_id
        AND applications.enabled
        AND (applications.variant_id IS NULL OR applications.variant_id = p_item.variant_id)
      ORDER BY applications.modifier_group_id,
        applications.position DESC, applications.id DESC
    ), entries AS (
      SELECT value, ordinality
      FROM jsonb_array_elements(p_item.modifier_snapshot) WITH ORDINALITY
    )
    SELECT 1
    FROM entries
    WHERE NOT EXISTS (
      SELECT 1
      FROM applicable
      JOIN public.catalog_modifier_groups AS groups
        ON groups.id = applicable.modifier_group_id
       AND groups.lifecycle_status = 'active'
      JOIN public.catalog_modifier_options AS options
        ON options.modifier_group_id = groups.id
       AND options.lifecycle_status = 'active'
      WHERE groups.id = (entries.value->>'group_id')::uuid
        AND groups.name = entries.value->>'group_name'
        AND options.id = (entries.value->>'option_id')::uuid
        AND options.name = entries.value->>'option_name'
    )
  ) THEN
    RETURN false;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_item.modifier_snapshot) AS entries(value)
    GROUP BY entries.value->>'group_id', entries.value->>'option_id'
    HAVING count(*) <> 1
  ) THEN
    RETURN false;
  END IF;

  IF EXISTS (
    WITH applicable AS (
      SELECT DISTINCT ON (applications.modifier_group_id)
        applications.modifier_group_id
      FROM public.catalog_modifier_applications AS applications
      JOIN public.branches AS branches ON branches.id = p_branch_id
      WHERE applications.brand_id = branches.brand_id
        AND applications.product_id = p_item.product_id
        AND applications.enabled
        AND (applications.variant_id IS NULL OR applications.variant_id = p_item.variant_id)
      ORDER BY applications.modifier_group_id,
        applications.position DESC, applications.id DESC
    )
    SELECT 1
    FROM applicable
    JOIN public.catalog_modifier_groups AS groups
      ON groups.id = applicable.modifier_group_id
    LEFT JOIN LATERAL (
      SELECT count(*) AS selection_count
      FROM jsonb_array_elements(p_item.modifier_snapshot) AS entries(value)
      WHERE entries.value->>'group_id' = groups.id::text
    ) AS selections ON true
    WHERE selections.selection_count NOT BETWEEN
      groups.minimum_selections AND groups.maximum_selections
  ) THEN
    RETURN false;
  END IF;

  WITH applicable AS (
    SELECT DISTINCT ON (applications.modifier_group_id)
      applications.modifier_group_id, applications.position
    FROM public.catalog_modifier_applications AS applications
    JOIN public.branches AS branches ON branches.id = p_branch_id
    WHERE applications.brand_id = branches.brand_id
      AND applications.product_id = p_item.product_id
      AND applications.enabled
      AND (applications.variant_id IS NULL OR applications.variant_id = p_item.variant_id)
    ORDER BY applications.modifier_group_id,
      applications.position DESC, applications.id DESC
  ), selected AS (
    SELECT groups.id AS group_id, groups.name AS group_name,
      applicable.position AS application_position,
      options.id AS option_id, options.name AS option_name,
      options.position AS option_position
    FROM jsonb_array_elements(p_item.modifier_snapshot) AS entries(value)
    JOIN applicable
      ON applicable.modifier_group_id = (entries.value->>'group_id')::uuid
    JOIN public.catalog_modifier_groups AS groups ON groups.id = applicable.modifier_group_id
    JOIN public.catalog_modifier_options AS options
      ON options.id = (entries.value->>'option_id')::uuid
     AND options.modifier_group_id = groups.id
  )
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'group_id', group_id, 'group_name', group_name,
        'option_id', option_id, 'option_name', option_name
      ) ORDER BY application_position, group_id, option_position, option_id
    ),
    '[]'::jsonb
  ) INTO expected_modifier_snapshot
  FROM selected;

  IF expected_modifier_snapshot <> p_item.modifier_snapshot THEN
    RETURN false;
  END IF;
  IF NOT p_validate_fingerprint THEN
    RETURN true;
  END IF;

  SELECT '[' || COALESCE(string_agg(
    '{"group_id":' || to_json(entries.value->>'group_id')::text ||
    ',"group_name":' || to_json(entries.value->>'group_name')::text ||
    ',"option_id":' || to_json(entries.value->>'option_id')::text ||
    ',"option_name":' || to_json(entries.value->>'option_name')::text || '}',
    ',' ORDER BY entries.ordinality
  ), '') || ']'
    INTO serialized_modifier_snapshot
    FROM jsonb_array_elements(p_item.modifier_snapshot) WITH ORDINALITY AS entries(value, ordinality);

  semantic_evidence :=
    '{"branch_id":' || to_json(p_branch_id::text)::text ||
    ',"category_id":' || to_json(p_item.category_id::text)::text ||
    ',"category_name":' || to_json(p_item.category_name_snapshot)::text ||
    ',"product_id":' || to_json(p_item.product_id::text)::text ||
    ',"product_name":' || to_json(p_item.product_name_snapshot)::text ||
    ',"variant_id":' || to_json(p_item.variant_id::text)::text ||
    ',"variant_name":' || to_json(p_item.variant_name_snapshot)::text ||
    ',"modifier_snapshot":' || serialized_modifier_snapshot ||
    ',"price_version_id":' || to_json(p_item.price_version_id::text)::text ||
    ',"publication_decision_reference":' ||
      to_json(p_item.publication_decision_reference::text)::text ||
    ',"unit_price_amount":' || p_item.unit_price_amount::text ||
    ',"currency_code":' || to_json(p_item.currency_code)::text ||
    ',"menu_revision":' || p_item.menu_revision::text || '}';

  RETURN p_item.quote_evidence_fingerprint = encode(
    sha256(convert_to(semantic_evidence, 'UTF8')), 'hex'
  );
EXCEPTION
  WHEN invalid_text_representation OR data_exception THEN
    RETURN false;
END;
$$;


--
-- Name: order_commercial_transition_evidence(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.order_commercial_transition_evidence(p_context_id uuid) RETURNS TABLE(transition_id uuid, branch_id uuid, order_id uuid, order_item_id uuid, operation_type character varying, idempotency_key character varying, acceptance_sequence integer, before_price_version_id uuid, after_price_version_id uuid, before_evidence_fingerprint character varying, after_evidence_fingerprint character varying, before_unit_price_amount bigint, after_unit_price_amount bigint, before_publication_decision_reference uuid, after_publication_decision_reference uuid, currency_code character varying, before_quantity integer, after_quantity integer, actor_id uuid, accepted_at timestamp with time zone, correlation_id uuid)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT attempts.id, attempts.branch_id, attempts.order_id, attempts.order_item_id,
    contexts.operation_type, contexts.idempotency_key, attempts.acceptance_sequence,
    attempts.before_price_version_id, attempts.after_price_version_id,
    attempts.before_evidence_fingerprint, attempts.after_evidence_fingerprint,
    attempts.before_unit_price_amount, attempts.after_unit_price_amount,
    attempts.before_publication_decision_reference,
    attempts.after_publication_decision_reference,
    attempts.after_currency_code, attempts.before_quantity, attempts.after_quantity,
    contexts.actor_id, attempts.captured_at, contexts.correlation_id
  FROM public.order_commercial_transition_contexts AS contexts
  JOIN public.order_commercial_transition_attempts AS attempts
    ON attempts.context_id = contexts.id
  WHERE contexts.id = p_context_id
    AND contexts.backend_pid = pg_backend_pid()
    AND contexts.transaction_id = txid_current()
    AND contexts.completed_at IS NULL
  ORDER BY attempts.item_created_at, attempts.order_item_id;
$$;


--
-- Name: order_complete_commercial_transition(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.order_complete_commercial_transition(p_context_id uuid, p_audit_event_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  context_record public.order_commercial_transition_contexts%ROWTYPE;
  receipt_record public.order_operation_receipts%ROWTYPE;
  expected_before jsonb;
  expected_after jsonb;
  audit_before_digest varchar;
  audit_after_digest varchar;
  audit_event_type varchar;
  expected_changed_item_ids jsonb;
BEGIN
  SELECT * INTO STRICT context_record
    FROM public.order_commercial_transition_contexts
   WHERE id = p_context_id
     AND backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND authorization_locked
     AND completed_at IS NULL;

  SELECT * INTO STRICT receipt_record
    FROM public.order_operation_receipts
   WHERE order_id = context_record.order_id
     AND branch_id = context_record.branch_id
     AND operation_type = context_record.operation_type
     AND idempotency_key = context_record.idempotency_key
     AND request_fingerprint = context_record.request_fingerprint
     AND actor_id = context_record.actor_id
     AND result_item_id IS NOT DISTINCT FROM CASE
       WHEN context_record.operation_type IN ('item_add', 'item_update', 'item_remove')
         THEN context_record.order_item_id
       ELSE NULL::uuid
     END
     AND result_order_version = CASE context_record.operation_type
       WHEN 'draft_create' THEN 0
       ELSE context_record.order_version_at_open + 1
     END
     AND result_order_version = (
       SELECT orders.lock_version FROM public.orders AS orders
        WHERE orders.id = context_record.order_id
     )
     AND xmin::text::bigint = mod(context_record.transaction_id, 4294967296)
   FOR SHARE;

  CASE context_record.operation_type
  WHEN 'item_update' THEN
    SELECT attempts.before_state, attempts.after_state
      INTO STRICT expected_before, expected_after
      FROM public.order_commercial_transition_attempts AS attempts
     WHERE attempts.context_id = context_record.id;
    audit_event_type := 'orders.order.item_quantity_changed';
  WHEN 'draft_reprice' THEN
    SELECT jsonb_agg(jsonb_build_object(
             'item_id', attempts.order_item_id,
             'price_version_id', attempts.before_price_version_id,
             'publication_decision_reference', attempts.before_publication_decision_reference,
             'evidence_fingerprint', attempts.before_evidence_fingerprint,
             'unit_price_amount', attempts.before_unit_price_amount,
             'currency_code', attempts.before_currency_code,
             'quantity', attempts.before_quantity,
             'sequence', attempts.acceptance_sequence
           ) ORDER BY attempts.item_created_at, attempts.order_item_id),
           jsonb_agg(jsonb_build_object(
             'item_id', attempts.order_item_id,
             'price_version_id', attempts.after_price_version_id,
             'publication_decision_reference', attempts.after_publication_decision_reference,
             'evidence_fingerprint', attempts.after_evidence_fingerprint,
             'unit_price_amount', attempts.after_unit_price_amount,
             'currency_code', attempts.after_currency_code,
             'quantity', attempts.after_quantity,
             'sequence', attempts.acceptance_sequence
           ) ORDER BY attempts.item_created_at, attempts.order_item_id)
      INTO expected_before, expected_after
      FROM public.order_commercial_transition_attempts AS attempts
     WHERE attempts.context_id = context_record.id;
    IF expected_before IS NULL OR expected_after IS NULL THEN
      RAISE EXCEPTION 'Order repricing has no database-captured change'
        USING ERRCODE = '42501';
    END IF;
    audit_event_type := 'orders.order.draft_repriced';
  WHEN 'draft_create' THEN
    expected_before := context_record.before_state;
    expected_after := context_record.after_state;
    audit_event_type := 'orders.order.created';
  WHEN 'item_add' THEN
    expected_before := context_record.before_state;
    expected_after := context_record.after_state;
    audit_event_type := 'orders.order.item_added';
  WHEN 'item_remove' THEN
    expected_before := context_record.before_state;
    expected_after := context_record.after_state;
    audit_event_type := 'orders.order.item_removed';
  WHEN 'confirm' THEN
    expected_before := context_record.before_state;
    expected_after := context_record.after_state;
    audit_event_type := 'orders.order.confirmed';
  ELSE
    RAISE EXCEPTION 'Order commercial transition operation is invalid'
      USING ERRCODE = '42501';
  END CASE;

  IF expected_before IS NULL OR expected_after IS NULL THEN
    RAISE EXCEPTION 'Order commercial transition has no database-captured change'
      USING ERRCODE = '42501';
  END IF;

  IF context_record.operation_type = 'draft_reprice' THEN
    SELECT jsonb_agg(attempts.order_item_id::text
             ORDER BY attempts.item_created_at, attempts.order_item_id)
      INTO expected_changed_item_ids
      FROM public.order_commercial_transition_attempts AS attempts
     WHERE attempts.context_id = context_record.id;
    IF receipt_record.result_metadata <> jsonb_build_object(
      'changed_item_ids', expected_changed_item_ids
    ) THEN
      RAISE EXCEPTION 'Order operation receipt result metadata is invalid'
        USING ERRCODE = '42501';
    END IF;
  ELSIF receipt_record.result_metadata <> '{}'::jsonb THEN
    RAISE EXCEPTION 'Order operation receipt result metadata is invalid'
      USING ERRCODE = '42501';
  END IF;

  IF context_record.operation_type IN ('draft_create', 'confirm') AND NOT EXISTS (
    SELECT 1
      FROM public.orders AS orders
     WHERE orders.id = context_record.order_id
       AND orders.branch_id = context_record.branch_id
       AND orders.xmin::text::bigint = mod(context_record.transaction_id, 4294967296)
       AND (
         context_record.operation_type <> 'draft_create'
         OR (
           orders.creation_idempotency_key = context_record.idempotency_key
           AND orders.creation_request_fingerprint = context_record.request_fingerprint
         )
       )
       AND (
         context_record.operation_type <> 'confirm'
         OR (
           orders.status = 'confirmed'
           AND orders.confirmation_idempotency_key = context_record.idempotency_key
           AND orders.confirmation_request_fingerprint = context_record.request_fingerprint
         )
       )
  ) THEN
    RAISE EXCEPTION 'Order transition result does not belong to the current transaction'
      USING ERRCODE = '42501';
  END IF;

  SELECT receipt.before_state_digest, receipt.after_state_digest
    INTO STRICT audit_before_digest, audit_after_digest
    FROM public.audit_evidence_order_transition_receipt_matches(
      p_audit_event_id, context_record.organization_id, context_record.actor_id,
      context_record.session_id, context_record.correlation_id, context_record.branch_id,
      context_record.order_id, context_record.operation_type, context_record.capability,
      context_record.authority_kind, context_record.role_assignment_reference,
      context_record.employee_reference, context_record.assurance_reference,
      context_record.idempotency_key, expected_before, expected_after,
      context_record.transaction_id
    ) AS receipt;

  IF context_record.operation_type IN ('item_update', 'draft_reprice') THEN
    INSERT INTO public.order_repricing_acceptances (
      id, transition_id, organization_id, branch_id, order_id, order_item_id,
      operation_type, idempotency_key, acceptance_sequence,
      before_price_version_id, after_price_version_id,
      before_evidence_fingerprint, after_evidence_fingerprint,
      before_unit_price_amount, after_unit_price_amount,
      before_publication_decision_reference, after_publication_decision_reference,
      currency_code, quantity, before_quantity, after_quantity, actor_id, accepted_at,
      correlation_id, operation_receipt_id, session_id, capability, authority_kind,
      role_assignment_reference, employee_reference, assurance_reference,
      request_fingerprint, before_state_digest, after_state_digest,
      audit_event_id, producer_key, event_type, event_version, created_at, updated_at
    )
    SELECT attempts.id, attempts.id, context_record.organization_id, attempts.branch_id,
      attempts.order_id, attempts.order_item_id, context_record.operation_type,
      context_record.idempotency_key, attempts.acceptance_sequence,
      attempts.before_price_version_id, attempts.after_price_version_id,
      attempts.before_evidence_fingerprint, attempts.after_evidence_fingerprint,
      attempts.before_unit_price_amount, attempts.after_unit_price_amount,
      attempts.before_publication_decision_reference,
      attempts.after_publication_decision_reference, attempts.after_currency_code,
      attempts.after_quantity, attempts.before_quantity, attempts.after_quantity,
      context_record.actor_id, statement_timestamp(), context_record.correlation_id,
      receipt_record.id, context_record.session_id, context_record.capability,
      context_record.authority_kind, context_record.role_assignment_reference,
      context_record.employee_reference, context_record.assurance_reference,
      context_record.request_fingerprint, audit_before_digest, audit_after_digest,
      p_audit_event_id, 'orders.pos_operations', audit_event_type, 1,
      statement_timestamp(), statement_timestamp()
    FROM public.order_commercial_transition_attempts AS attempts
    WHERE attempts.context_id = context_record.id;
  END IF;

  UPDATE public.order_commercial_transition_contexts
     SET audit_event_id = p_audit_event_id,
         completed_at = statement_timestamp()
   WHERE id = context_record.id;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'Exact Order transition receipt and evidence are required'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: order_open_commercial_transition(character varying, character varying, uuid, uuid, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, character varying, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.order_open_commercial_transition(p_operation_type character varying, p_session_secret character varying, p_organization_id uuid, p_branch_id uuid, p_order_id uuid, p_order_item_id uuid, p_actor_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_idempotency_key character varying, p_request_fingerprint character varying) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  context_id uuid := gen_random_uuid();
  role_record public.role_assignments%ROWTYPE;
  opening_order_version integer;
BEGIN
  IF p_operation_type NOT IN (
    'draft_create', 'item_add', 'item_update', 'item_remove', 'draft_reprice', 'confirm'
  )
    OR p_capability <> (CASE p_operation_type
      WHEN 'draft_create' THEN 'pos.orders.create'
      WHEN 'confirm' THEN 'pos.orders.confirm'
      ELSE 'pos.orders.update'
    END)
    OR p_authority_kind NOT IN ('owner', 'branch_manager', 'staff') THEN
    RAISE EXCEPTION 'Order commercial operation is not approved' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
    FROM public.authentication_sessions AS sessions
    JOIN public.users AS users ON users.id = sessions.user_id
   WHERE sessions.id = p_session_id
     AND sessions.user_id = p_actor_id
     AND sessions.secret_verifier_digest = encode(
       sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
     )
     AND sessions.revoked_at IS NULL
     AND statement_timestamp() < sessions.idle_expires_at
     AND statement_timestamp() < sessions.absolute_expires_at
     AND users.organization_id = p_organization_id
     AND users.status = 'active'
   FOR SHARE OF sessions, users;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Verified live Session is required for Order transition'
      USING ERRCODE = '42501';
  END IF;

  SELECT roles.* INTO STRICT role_record
    FROM public.role_assignments AS roles
   WHERE roles.id = p_role_assignment_reference
     AND roles.user_id = p_actor_id
     AND roles.organization_id = p_organization_id
     AND roles.role_code = p_authority_kind
     AND roles.effective_from <= statement_timestamp()
     AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
     AND (roles.terminated_at IS NULL OR roles.terminated_at > statement_timestamp())
   FOR SHARE;
  IF (p_authority_kind = 'owner' AND (role_record.brand_id IS NOT NULL OR role_record.branch_id IS NOT NULL))
    OR (p_authority_kind <> 'owner' AND role_record.branch_id IS DISTINCT FROM p_branch_id) THEN
    RAISE EXCEPTION 'Effective scoped Order role is required' USING ERRCODE = '42501';
  END IF;

  IF p_authority_kind IN ('owner', 'branch_manager') THEN
    PERFORM 1 FROM public.session_mfa_assurances AS assurances
     WHERE assurances.id = p_assurance_reference
       AND assurances.session_id = p_session_id
       AND assurances.user_id = p_actor_id
       AND assurances.organization_id = p_organization_id
       AND assurances.action_code IN ('identity.session.mfa', p_capability)
       AND assurances.branch_id IS NOT DISTINCT FROM
         CASE WHEN p_authority_kind = 'owner' THEN NULL ELSE p_branch_id END
       AND assurances.verified_at <= statement_timestamp()
       AND assurances.expires_at > statement_timestamp()
       AND assurances.invalidated_at IS NULL
     FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Exact active MFA assurance is required for Order transition'
        USING ERRCODE = '42501';
    END IF;
  ELSIF p_assurance_reference IS NOT NULL THEN
    RAISE EXCEPTION 'Staff Order transition must not invent MFA provenance'
      USING ERRCODE = '42501';
  END IF;

  IF p_authority_kind = 'owner' THEN
    IF p_employee_reference IS NOT NULL THEN
      RAISE EXCEPTION 'Owner Order transition must not invent Workforce provenance'
        USING ERRCODE = '42501';
    END IF;
  ELSE
    PERFORM 1
      FROM public.user_employee_links AS links
      JOIN public.employees AS employees
        ON employees.id = links.employee_id
       AND employees.organization_id = links.organization_id
     WHERE links.user_id = p_actor_id
       AND links.employee_id = p_employee_reference
       AND links.organization_id = p_organization_id
       AND links.effective_from <= statement_timestamp()
       AND (links.effective_until IS NULL OR links.effective_until > statement_timestamp())
       AND (links.terminated_at IS NULL OR links.terminated_at > statement_timestamp())
     FOR SHARE OF links, employees;
    IF NOT FOUND OR NOT EXISTS (
      SELECT 1 FROM public.employee_branch_assignments AS assignments
       WHERE assignments.employee_id = p_employee_reference
         AND assignments.organization_id = p_organization_id
         AND assignments.branch_id = p_branch_id
         AND assignments.effective_from <= statement_timestamp()
         AND (assignments.effective_until IS NULL OR assignments.effective_until > statement_timestamp())
         AND (assignments.terminated_at IS NULL OR assignments.terminated_at > statement_timestamp())
    ) THEN
      RAISE EXCEPTION 'Effective Workforce scope is required for Order transition'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  PERFORM 1
    FROM public.branches AS branches
    JOIN public.brands AS brands ON brands.id = branches.brand_id
   WHERE branches.id = p_branch_id
     AND brands.organization_id = p_organization_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order transition Branch scope is invalid' USING ERRCODE = '42501';
  END IF;

  IF p_operation_type = 'draft_create' THEN
    IF p_order_item_id IS NOT NULL OR EXISTS (
      SELECT 1 FROM public.orders WHERE id = p_order_id
    ) OR EXISTS (
      SELECT 1 FROM public.orders
       WHERE branch_id = p_branch_id
         AND creation_idempotency_key = p_idempotency_key
    ) THEN
      RAISE EXCEPTION 'Draft creation transition scope is invalid' USING ERRCODE = '42501';
    END IF;
  ELSE
    SELECT orders.lock_version INTO opening_order_version
      FROM public.orders AS orders
     WHERE orders.id = p_order_id
       AND orders.branch_id = p_branch_id
       AND orders.status = 'draft'
       AND orders.commercial_schema_version = 2
     FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Order transition scope is invalid' USING ERRCODE = '42501';
    END IF;

    IF p_operation_type IN ('item_update', 'item_remove') THEN
      IF p_order_item_id IS NULL THEN
        RAISE EXCEPTION 'Order transition Item identity is required' USING ERRCODE = '42501';
      END IF;
      PERFORM 1
        FROM public.order_items AS items
       WHERE items.id = p_order_item_id
         AND items.order_id = p_order_id
       FOR UPDATE;
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Order transition item scope is invalid' USING ERRCODE = '42501';
      END IF;
    ELSIF p_operation_type = 'item_add' THEN
      IF p_order_item_id IS NULL OR EXISTS (
        SELECT 1 FROM public.order_item_ownerships
         WHERE order_item_id = p_order_item_id
      ) THEN
        RAISE EXCEPTION 'Item-add transition identity is invalid' USING ERRCODE = '42501';
      END IF;
    ELSIF p_order_item_id IS NOT NULL THEN
      RAISE EXCEPTION 'Order-level transition must not name an Item' USING ERRCODE = '42501';
    END IF;
  END IF;

  INSERT INTO public.order_commercial_transition_contexts (
    id, backend_pid, transaction_id, operation_type, capability, authority_kind,
    organization_id, branch_id, order_id, order_item_id, actor_id, session_id,
    correlation_id, role_assignment_reference, employee_reference, assurance_reference,
    idempotency_key, request_fingerprint, authorized_at, opened_at, authorization_locked,
    order_version_at_open
  ) VALUES (
    context_id, pg_backend_pid(), txid_current(), p_operation_type, p_capability, p_authority_kind,
    p_organization_id, p_branch_id, p_order_id, p_order_item_id, p_actor_id, p_session_id,
    p_correlation_id, p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_idempotency_key, p_request_fingerprint, p_authorized_at, statement_timestamp(), true,
    opening_order_version
  );
  RETURN context_id;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'One exact Order authorization context is required'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: payment_append_refund_audit(character varying, uuid, uuid, uuid, uuid, uuid, bigint, character varying, character varying, uuid, character varying, character varying, character varying, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, character varying, character varying, character varying, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_append_refund_audit(p_operation character varying, p_organization_id uuid, p_branch_id uuid, p_order_id uuid, p_payment_id uuid, p_refund_id uuid, p_amount bigint, p_currency_code character varying, p_refund_method character varying, p_attempt_id uuid, p_evidence_digest character varying, p_external_reference_digest character varying, p_failure_code character varying, p_actor_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_idempotency_key character varying, p_before_state character varying, p_after_state character varying, p_occurred_at timestamp with time zone) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_event_id uuid := gen_random_uuid();
  v_registration_id uuid;
  v_event_type varchar;
BEGIN
  CASE p_operation
  WHEN 'refund_requested' THEN
    v_registration_id := 'c4000000-0000-4000-8000-000000000309'::uuid;
    v_event_type := 'payments.refund.requested';
  WHEN 'refund_approved' THEN
    v_registration_id := 'c4000000-0000-4000-8000-000000000310'::uuid;
    v_event_type := 'payments.refund.approved';
  WHEN 'execution_succeeded' THEN
    v_registration_id := 'c4000000-0000-4000-8000-000000000311'::uuid;
    v_event_type := 'payments.refund.execution_succeeded';
  WHEN 'execution_failed' THEN
    v_registration_id := 'c4000000-0000-4000-8000-000000000312'::uuid;
    v_event_type := 'payments.refund.execution_failed';
  WHEN 'execution_pending' THEN
    v_registration_id := 'c4000000-0000-4000-8000-000000000313'::uuid;
    v_event_type := 'payments.refund.execution_pending';
  ELSE
    RAISE EXCEPTION 'Refund audit operation is invalid' USING ERRCODE = '23514';
  END CASE;

  PERFORM * FROM public.audit_evidence_append_organization_event(
    v_event_id, p_organization_id, v_registration_id,
    'security_critical', 'payments.refunds',
    'payments/refunds/' || p_operation || '/' || p_refund_id::text || '/' ||
      encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex'),
    v_event_type, 1::smallint, p_occurred_at,
    p_actor_id, p_session_id, p_correlation_id, NULL::uuid,
    'payments.refund', p_refund_id, 'succeeded',
    jsonb_build_object(
      'operation', p_operation,
      'branch_reference', p_branch_id::text,
      'capability', p_capability,
      'authority_kind', p_authority_kind,
      'role_assignment_reference', p_role_assignment_reference::text,
      'employee_reference', COALESCE(p_employee_reference::text, 'none'),
      'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
      'authorization_reference', p_correlation_id::text,
      'order_reference', p_order_id::text,
      'payment_reference', p_payment_id::text,
      'refund_reference', p_refund_id::text,
      'amount', p_amount,
      'currency_code', p_currency_code,
      'refund_method', p_refund_method,
      'execution_attempt_reference', COALESCE(p_attempt_id::text, 'none'),
      'evidence_digest', COALESCE(p_evidence_digest, 'none'),
      'external_reference_digest', COALESCE(p_external_reference_digest, 'none'),
      'failure_code', COALESCE(p_failure_code, 'none'),
      'before_state', p_before_state,
      'before_state_digest', encode(sha256(convert_to(p_before_state, 'UTF8')), 'hex'),
      'after_state', p_after_state,
      'after_state_digest', encode(sha256(convert_to(p_after_state, 'UTF8')), 'hex')
    )
  );
  RETURN v_event_id;
END;
$$;


--
-- Name: payment_apply_settlement_transition(uuid, uuid, character varying, character varying, bigint, bigint, character varying, character varying, uuid, timestamp with time zone, character varying, character varying, bigint, bigint, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_apply_settlement_transition(p_context_id uuid, p_attempt_id uuid, p_method character varying, p_status character varying, p_requested_amount bigint, p_confirmed_amount bigint, p_currency_code character varying, p_idempotency_key character varying, p_actor_id uuid, p_confirmed_at timestamp with time zone, p_failure_code character varying, p_funding_status character varying, p_successful_amount bigint, p_refunded_amount bigint, p_fully_settled_at timestamp with time zone) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_context public.payment_settlement_transition_contexts%ROWTYPE;
  v_payment public.payments%ROWTYPE;
BEGIN
  SELECT * INTO STRICT v_context
    FROM public.payment_settlement_transition_contexts AS contexts
   WHERE contexts.id = p_context_id
     AND contexts.backend_pid = pg_backend_pid()
     AND contexts.transaction_id = txid_current()
     AND contexts.applied_at IS NULL
   FOR UPDATE;
  SELECT * INTO STRICT v_payment FROM public.payments AS payments
   WHERE payments.id = v_context.payment_id FOR UPDATE;

  IF p_attempt_id IS DISTINCT FROM v_context.payment_attempt_id
     OR p_method IS DISTINCT FROM v_context.payment_method
     OR p_status IS DISTINCT FROM v_context.expected_attempt_status
     OR p_requested_amount IS DISTINCT FROM v_context.requested_amount
     OR p_confirmed_amount IS DISTINCT FROM v_context.requested_amount
     OR p_currency_code IS DISTINCT FROM v_context.currency_code
     OR p_idempotency_key IS DISTINCT FROM v_context.idempotency_key
     OR p_actor_id IS DISTINCT FROM v_context.actor_id
     OR p_confirmed_at IS DISTINCT FROM v_context.decided_at
     OR (p_status = 'succeeded' AND (
       p_failure_code IS NOT NULL OR p_funding_status <> 'fully_paid'
       OR p_successful_amount IS DISTINCT FROM v_payment.target_amount
       OR p_fully_settled_at IS DISTINCT FROM v_context.decided_at
     ))
     OR (p_status = 'failed' AND (
       v_context.payment_method <> 'cash'
       OR p_failure_code <> 'amount_mismatch' OR p_funding_status <> 'unpaid'
       OR p_successful_amount <> 0 OR p_fully_settled_at IS NOT NULL
     ))
     OR p_refunded_amount <> 0 THEN
    RAISE EXCEPTION 'Payment settlement persistence does not match authorized decision'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.payment_attempts (
    id, payment_id, method, status, requested_amount, confirmed_amount,
    currency_code, idempotency_key, confirmed_by_actor_id, confirmed_at,
    failure_code, created_at, updated_at
  ) VALUES (
    p_attempt_id, v_context.payment_id, p_method, p_status, p_requested_amount,
    p_confirmed_amount, p_currency_code, p_idempotency_key, p_actor_id,
    p_confirmed_at, p_failure_code, v_context.decided_at, v_context.decided_at
  );
  UPDATE public.payment_settlement_transition_contexts
     SET applied_at = clock_timestamp(), updated_at = clock_timestamp()
   WHERE id = p_context_id;
  UPDATE public.payments
     SET funding_status = p_funding_status,
         attempt_activity = 'idle',
         successful_amount = p_successful_amount,
         refunded_amount = p_refunded_amount,
         fully_settled_at = p_fully_settled_at,
         lock_version = lock_version + 1,
         updated_at = v_context.decided_at
   WHERE id = v_context.payment_id;
  RETURN true;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact current settlement transition is required'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: payment_approve_reconciliation_case(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, uuid, character varying, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_approve_reconciliation_case(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_case_id uuid, p_order_id uuid, p_idempotency_key character varying, p_now timestamp with time zone) RETURNS TABLE(case_id uuid, evidence_id uuid, organization_id uuid, branch_id uuid, order_id uuid, payment_id uuid, source_type character varying, classification character varying, amount bigint, currency_code character varying, external_reference_digest character varying, evidence_digest character varying, recorded_by_actor_id uuid, observed_at timestamp with time zone, case_status character varying, opened_by_actor_id uuid, opened_at timestamp with time zone, resolved_at timestamp with time zone, replayed boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_case public.payment_reconciliation_cases%ROWTYPE;
  v_evidence public.payment_reconciliation_evidence%ROWTYPE;
  v_payment public.payments%ROWTYPE;
  v_existing public.payment_reconciliation_decisions%ROWTYPE;
  v_event_id uuid := gen_random_uuid();
  v_reason_digest varchar := encode(
    sha256(convert_to('exact-bank-evidence-approved', 'UTF8')), 'hex'
  );
  v_before_state varchar;
  v_after_state varchar;
BEGIN
  IF p_capability <> 'pos.payments.reconciliation.approve'
     OR NOT public.payment_financial_authority_is_current(
       p_session_secret, p_actor_id, p_organization_id, p_branch_id,
       p_session_id, p_correlation_id, p_capability, p_authority_kind,
       p_role_assignment_reference, p_employee_reference, p_assurance_reference,
       p_authorized_at
     ) THEN
    RAISE EXCEPTION 'Reconciliation approval authority is invalid'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO STRICT v_case FROM public.payment_reconciliation_cases AS cases
   WHERE cases.id = p_case_id
     AND cases.organization_id = p_organization_id
     AND cases.branch_id = p_branch_id
     AND cases.order_id = p_order_id
   FOR UPDATE;
  SELECT * INTO STRICT v_evidence FROM public.payment_reconciliation_evidence AS evidence
   WHERE evidence.id = v_case.evidence_id
     AND evidence.payment_id = v_case.payment_id
   FOR SHARE;
  SELECT * INTO STRICT v_payment FROM public.payments AS payments
   WHERE payments.id = v_case.payment_id
     AND payments.order_id = p_order_id
   FOR UPDATE;

  SELECT * INTO v_existing FROM public.payment_reconciliation_decisions AS decisions
   WHERE decisions.payment_reconciliation_case_id = p_case_id
     AND decisions.idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing.decision <> 'approved'
       OR v_existing.actor_id IS DISTINCT FROM p_actor_id THEN
      RAISE EXCEPTION 'Reconciliation decision idempotency conflict'
        USING ERRCODE = '23505';
    END IF;
    RETURN QUERY SELECT
      v_case.id, v_evidence.id, v_case.organization_id, v_case.branch_id,
      v_case.order_id, v_case.payment_id, v_evidence.source_type,
      v_case.classification, v_evidence.amount, v_evidence.currency_code,
      v_evidence.external_reference_digest, v_evidence.evidence_digest,
      v_evidence.recorded_by_actor_id, v_evidence.observed_at, v_case.status,
      v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, true;
    RETURN;
  END IF;

  IF v_case.status <> 'open'
     OR v_case.classification <> 'exact'
     OR v_evidence.source_type <> 'bank_observation'
     OR v_evidence.classification <> 'exact'
     OR v_evidence.amount <> v_payment.target_amount
     OR v_evidence.currency_code <> v_payment.currency_code
     OR v_payment.funding_status <> 'unpaid'
     OR v_payment.attempt_activity <> 'idle'
     OR v_payment.successful_amount <> 0
     OR (
       SELECT count(*) FROM public.payment_reconciliation_evidence AS evidence
        WHERE evidence.organization_id = p_organization_id
          AND evidence.external_reference_digest = v_evidence.external_reference_digest
          AND evidence.source_type = 'bank_observation'
     ) <> 1 THEN
    RAISE EXCEPTION 'Only exact unique bank evidence may settle a Payment'
      USING ERRCODE = '23514';
  END IF;

  v_before_state := jsonb_build_object(
    'classification', v_case.classification,
    'evidence_id', v_case.evidence_id::text,
    'status', 'open'
  )::text;
  INSERT INTO public.payment_reconciliation_decisions (
    id, payment_reconciliation_case_id, payment_id, evidence_id,
    decision_sequence, decision, reason_digest, idempotency_key,
    actor_id, session_id, correlation_id, role_assignment_reference,
    employee_reference, assurance_reference, capability, authority_kind,
    transaction_id, decided_at, created_at, updated_at
  ) VALUES (
    gen_random_uuid(), p_case_id, v_case.payment_id, v_evidence.id,
    COALESCE((
      SELECT max(decision_sequence) + 1
        FROM public.payment_reconciliation_decisions
       WHERE payment_reconciliation_case_id = p_case_id
    ), 1),
    'approved', v_reason_digest, p_idempotency_key, p_actor_id, p_session_id,
    p_correlation_id, p_role_assignment_reference, p_employee_reference,
    p_assurance_reference, p_capability, p_authority_kind, txid_current(),
    p_now, p_now, p_now
  );
  UPDATE public.payment_reconciliation_cases
     SET status = 'approved', resolved_at = p_now,
         lock_version = lock_version + 1, updated_at = p_now
   WHERE id = p_case_id
   RETURNING * INTO STRICT v_case;
  v_after_state := jsonb_build_object(
    'classification', v_case.classification,
    'evidence_id', v_case.evidence_id::text,
    'status', 'approved'
  )::text;

  PERFORM * FROM public.audit_evidence_append_organization_event(
    v_event_id, p_organization_id,
    'c4000000-0000-4000-8000-000000000305'::uuid,
    'security_critical', 'payments.reconciliation',
    'payments/reconciliation/case_approved/' || p_case_id::text || '/' ||
      encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex'),
    'payments.reconciliation.approved', 1::smallint, p_now,
    p_actor_id, p_session_id, p_correlation_id, NULL::uuid,
    'payments.reconciliation_case', p_case_id, 'succeeded',
    jsonb_build_object(
      'operation', 'case_approved',
      'branch_reference', p_branch_id::text,
      'capability', p_capability,
      'authority_kind', p_authority_kind,
      'role_assignment_reference', p_role_assignment_reference::text,
      'employee_reference', COALESCE(p_employee_reference::text, 'none'),
      'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
      'authorization_reference', p_correlation_id::text,
      'order_reference', p_order_id::text,
      'payment_reference', v_case.payment_id::text,
      'reconciliation_case_reference', p_case_id::text,
      'evidence_reference', v_evidence.id::text,
      'source_type', v_evidence.source_type,
      'classification', v_case.classification,
      'amount', v_evidence.amount,
      'currency_code', v_evidence.currency_code,
      'external_reference_digest', v_evidence.external_reference_digest,
      'reason_digest', v_reason_digest,
      'before_state', v_before_state,
      'before_state_digest', encode(sha256(convert_to(v_before_state, 'UTF8')), 'hex'),
      'after_state', v_after_state,
      'after_state_digest', encode(sha256(convert_to(v_after_state, 'UTF8')), 'hex')
    )
  );

  RETURN QUERY SELECT
    v_case.id, v_evidence.id, v_case.organization_id, v_case.branch_id,
    v_case.order_id, v_case.payment_id, v_evidence.source_type,
    v_case.classification, v_evidence.amount, v_evidence.currency_code,
    v_evidence.external_reference_digest, v_evidence.evidence_digest,
    v_evidence.recorded_by_actor_id, v_evidence.observed_at, v_case.status,
    v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, false;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact Reconciliation Case is required' USING ERRCODE = '42501';
END;
$$;


--
-- Name: payment_approve_refund(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, uuid, character varying, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_approve_refund(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_refund_id uuid, p_order_id uuid, p_idempotency_key character varying, p_now timestamp with time zone) RETURNS TABLE(refund_id uuid, organization_id uuid, branch_id uuid, order_id uuid, payment_id uuid, amount bigint, currency_code character varying, refund_method character varying, refund_status character varying, requested_by_actor_id uuid, requested_at timestamp with time zone, approved_at timestamp with time zone, succeeded_at timestamp with time zone, latest_failure_code character varying, replayed boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_refund public.payment_refunds%ROWTYPE;
  v_approval public.payment_refund_approvals%ROWTYPE;
  v_before_state varchar;
  v_after_state varchar;
BEGIN
  IF p_capability <> 'pos.payments.refund.approve'
     OR NOT public.payment_refund_authority_is_current(
       p_session_secret, p_actor_id, p_organization_id, p_branch_id,
       p_session_id, p_correlation_id, p_capability, p_authority_kind,
       p_role_assignment_reference, p_employee_reference, p_assurance_reference,
       p_authorized_at
     ) THEN
    RAISE EXCEPTION 'Refund approval authority is invalid' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO STRICT v_refund FROM public.payment_refunds AS refunds
   WHERE refunds.id = p_refund_id
     AND refunds.organization_id = p_organization_id
     AND refunds.branch_id = p_branch_id
     AND refunds.order_id = p_order_id
   FOR UPDATE;
  SELECT * INTO v_approval FROM public.payment_refund_approvals AS approvals
   WHERE approvals.payment_refund_id = p_refund_id;
  IF FOUND THEN
    IF v_approval.idempotency_key <> p_idempotency_key
       OR v_approval.actor_id <> p_actor_id THEN
      RAISE EXCEPTION 'Refund approval conflicts with existing evidence'
        USING ERRCODE = '23505';
    END IF;
    RETURN QUERY SELECT
      v_refund.id, v_refund.organization_id, v_refund.branch_id,
      v_refund.order_id, v_refund.payment_id, v_refund.amount,
      v_refund.currency_code, v_refund.refund_method, v_refund.status,
      v_refund.requested_by_actor_id, v_refund.requested_at,
      v_refund.approved_at, v_refund.succeeded_at,
      v_refund.latest_failure_code, true;
    RETURN;
  END IF;
  IF v_refund.status <> 'requested' THEN
    RAISE EXCEPTION 'Refund is not awaiting approval' USING ERRCODE = '23514';
  END IF;
  v_before_state := jsonb_build_object(
    'amount', v_refund.amount, 'currency_code', v_refund.currency_code,
    'latest_failure_code', NULL, 'refund_method', v_refund.refund_method,
    'status', v_refund.status
  )::text;
  INSERT INTO public.payment_refund_approvals (
    id, payment_refund_id, payment_id, actor_id, session_id, correlation_id,
    role_assignment_reference, employee_reference, assurance_reference,
    capability, authority_kind, idempotency_key, transaction_id,
    approved_at, created_at, updated_at
  ) VALUES (
    gen_random_uuid(), p_refund_id, v_refund.payment_id, p_actor_id,
    p_session_id, p_correlation_id, p_role_assignment_reference,
    p_employee_reference, p_assurance_reference, p_capability,
    p_authority_kind, p_idempotency_key, txid_current(), p_now, p_now, p_now
  );
  UPDATE public.payment_refunds
     SET status = 'approved', approved_at = p_now,
         lock_version = lock_version + 1, updated_at = p_now
   WHERE id = p_refund_id RETURNING * INTO STRICT v_refund;
  v_after_state := jsonb_build_object(
    'amount', v_refund.amount, 'currency_code', v_refund.currency_code,
    'latest_failure_code', NULL, 'refund_method', v_refund.refund_method,
    'status', v_refund.status
  )::text;
  PERFORM public.payment_append_refund_audit(
    'refund_approved', p_organization_id, p_branch_id, p_order_id,
    v_refund.payment_id, p_refund_id, v_refund.amount, v_refund.currency_code,
    v_refund.refund_method, NULL::uuid, NULL::varchar, NULL::varchar, NULL::varchar,
    p_actor_id, p_session_id, p_correlation_id, p_capability, p_authority_kind,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_idempotency_key, v_before_state, v_after_state, p_now
  );
  RETURN QUERY SELECT
    v_refund.id, v_refund.organization_id, v_refund.branch_id,
    v_refund.order_id, v_refund.payment_id, v_refund.amount,
    v_refund.currency_code, v_refund.refund_method, v_refund.status,
    v_refund.requested_by_actor_id, v_refund.requested_at,
    v_refund.approved_at, v_refund.succeeded_at,
    v_refund.latest_failure_code, false;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact Refund is required' USING ERRCODE = '42501';
END;
$$;


--
-- Name: payment_bind_reconciliation_beneficiary_context(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, integer, character varying, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_bind_reconciliation_beneficiary_context(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_evidence_id uuid, p_configuration_version integer, p_configuration_digest character varying, p_now timestamp with time zone) RETURNS TABLE(configuration_version integer, configuration_digest character varying, replayed boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_evidence public.payment_reconciliation_evidence%ROWTYPE;
  v_existing public.payment_reconciliation_beneficiary_contexts%ROWTYPE;
BEGIN
  IF p_capability <> 'pos.payments.bank.observe'
     OR NOT public.payment_financial_authority_is_current(
       p_session_secret, p_actor_id, p_organization_id, p_branch_id,
       p_session_id, p_correlation_id, p_capability, p_authority_kind,
       p_role_assignment_reference, p_employee_reference, p_assurance_reference,
       p_authorized_at
     ) THEN
    RAISE EXCEPTION 'Bank beneficiary context authority is invalid'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO STRICT v_evidence
    FROM public.payment_reconciliation_evidence AS evidence
   WHERE evidence.id = p_evidence_id
     AND evidence.organization_id = p_organization_id
     AND evidence.branch_id = p_branch_id
     AND evidence.recorded_by_actor_id = p_actor_id
     AND evidence.source_type = 'bank_observation'
   FOR SHARE;

  IF p_configuration_version <= 0
     OR p_configuration_digest !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Bank beneficiary context is invalid'
      USING ERRCODE = '23514';
  END IF;

  SELECT * INTO v_existing
    FROM public.payment_reconciliation_beneficiary_contexts AS contexts
   WHERE contexts.payment_reconciliation_evidence_id = p_evidence_id;
  IF FOUND THEN
    IF v_existing.organization_id <> p_organization_id
       OR v_existing.branch_id <> p_branch_id
       OR v_existing.recorded_by_actor_id <> p_actor_id
       OR v_existing.configuration_version <> p_configuration_version
       OR v_existing.configuration_digest <> p_configuration_digest THEN
      RAISE EXCEPTION 'Bank beneficiary context conflict'
        USING ERRCODE = '23505';
    END IF;
    RETURN QUERY SELECT v_existing.configuration_version,
      v_existing.configuration_digest, true;
    RETURN;
  END IF;

  INSERT INTO public.payment_reconciliation_beneficiary_contexts (
    payment_reconciliation_evidence_id, organization_id, branch_id,
    recorded_by_actor_id, configuration_version, configuration_digest, created_at
  ) VALUES (
    p_evidence_id, p_organization_id, p_branch_id, p_actor_id,
    p_configuration_version, p_configuration_digest, p_now
  );
  RETURN QUERY SELECT p_configuration_version, p_configuration_digest, false;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact bank observation is required'
    USING ERRCODE = '42501';
END;
$_$;


--
-- Name: payment_complete_settlement_transition(uuid, uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_complete_settlement_transition(p_context_id uuid, p_audit_event_id uuid, p_organization_audit_event_id uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_context public.payment_settlement_transition_contexts%ROWTYPE;
  v_audit public.audit_events%ROWTYPE;
  v_preparation_reference varchar;
  v_review_reference varchar;
  v_receipt_matches boolean;
BEGIN
  SELECT * INTO STRICT v_context
    FROM public.payment_settlement_transition_contexts AS contexts
   WHERE contexts.id = p_context_id
     AND contexts.backend_pid = pg_backend_pid()
     AND contexts.transaction_id = txid_current()
     AND contexts.applied_at IS NOT NULL
     AND contexts.completed_at IS NULL
   FOR UPDATE;
  SELECT * INTO STRICT v_audit FROM public.audit_events AS events
   WHERE events.id = p_audit_event_id;

  IF v_context.expected_attempt_status = 'failed' THEN
    v_preparation_reference := 'none';
    v_review_reference := 'none';
  ELSIF v_audit.event_type = 'payment.confirmed' THEN
    v_preparation_reference := v_audit.metadata->>'preparation_dispatch_id';
    v_review_reference := 'none';
  ELSIF v_audit.event_type = 'payment.late_success_recorded' THEN
    v_preparation_reference := 'none';
    v_review_reference := v_audit.metadata->>'review_case_id';
  ELSE
    RAISE EXCEPTION 'Exact Payment audit provenance is required' USING ERRCODE = '42501';
  END IF;

  IF v_audit.branch_id IS DISTINCT FROM v_context.branch_id
     OR v_audit.actor_type <> 'user'
     OR v_audit.actor_id IS DISTINCT FROM v_context.actor_id
     OR v_audit.subject_type <> 'PaymentAttempt'
     OR v_audit.subject_id IS DISTINCT FROM v_context.payment_attempt_id
     OR v_audit.request_id IS DISTINCT FROM v_context.correlation_id::text
     OR v_audit.occurred_at IS DISTINCT FROM v_context.decided_at
     OR v_audit.created_at IS DISTINCT FROM v_context.decided_at
     OR v_audit.idempotency_key IS DISTINCT FROM (
       CASE WHEN v_context.expected_attempt_status = 'failed'
         THEN 'payment.amount_mismatch:' || v_context.order_id::text || ':' || v_context.idempotency_key
         ELSE 'payment.confirmed:' || v_context.order_id::text || ':' || v_context.idempotency_key
       END
     )
     OR NOT (v_audit.metadata @> jsonb_build_object(
       'method', v_context.payment_method,
       'currency_code', v_context.currency_code
     ))
     OR (v_context.expected_attempt_status = 'failed' AND (
       v_context.payment_method <> 'cash'
       OR v_audit.event_type <> 'payment.amount_mismatch'
       OR NOT (v_audit.metadata @> jsonb_build_object(
         'received_amount', v_context.requested_amount
       ))
     ))
     OR (v_context.expected_attempt_status = 'succeeded' AND NOT (
       v_audit.metadata @> jsonb_build_object('amount', v_context.requested_amount)
       AND (
         v_audit.event_type = 'payment.confirmed'
         AND EXISTS (
           SELECT 1 FROM public.preparation_dispatches AS dispatches
            WHERE dispatches.id = (v_audit.metadata->>'preparation_dispatch_id')::uuid
              AND dispatches.order_id = v_context.order_id
              AND dispatches.payment_id = v_context.payment_id
         )
         OR v_audit.event_type = 'payment.late_success_recorded'
         AND EXISTS (
           SELECT 1 FROM public.payment_review_cases AS reviews
            WHERE reviews.id = (v_audit.metadata->>'review_case_id')::uuid
              AND reviews.order_id = v_context.order_id
              AND reviews.payment_id = v_context.payment_id
              AND reviews.payment_attempt_id = v_context.payment_attempt_id
         )
       )
     )) THEN
    RAISE EXCEPTION 'Exact Payment audit provenance is required' USING ERRCODE = '42501';
  END IF;

  IF v_context.payment_method = 'cash' THEN
    SELECT public.audit_evidence_payment_settlement_receipt_matches(
      p_organization_audit_event_id, v_context.organization_id, v_context.actor_id,
      v_context.session_id, v_context.correlation_id, v_context.branch_id,
      v_context.order_id, v_context.payment_id, v_context.payment_attempt_id,
      CASE WHEN v_context.expected_attempt_status = 'failed'
        THEN 'payments.settlement.amount_mismatch'
        WHEN v_audit.event_type = 'payment.late_success_recorded'
        THEN 'payments.settlement.late_success_recorded'
        ELSE 'payments.settlement.confirmed' END,
      CASE WHEN v_context.expected_attempt_status = 'failed'
        THEN 'settlement_amount_mismatch'
        WHEN v_audit.event_type = 'payment.late_success_recorded'
        THEN 'settlement_late_success_recorded'
        ELSE 'settlement_confirmed' END,
      CASE WHEN v_context.expected_attempt_status = 'failed' THEN 'rejected' ELSE 'succeeded' END,
      v_context.capability, v_context.authority_kind,
      v_context.role_assignment_reference, v_context.employee_reference,
      v_context.assurance_reference, v_context.requested_amount,
      v_context.currency_code, v_preparation_reference, v_review_reference,
      v_context.idempotency_key, v_context.expected_attempt_status,
      CASE WHEN v_context.expected_attempt_status = 'failed' THEN 'amount_mismatch' ELSE NULL END,
      v_context.decided_at, v_context.transaction_id
    ) INTO v_receipt_matches;
  ELSE
    SELECT public.audit_evidence_bank_settlement_receipt_matches(
      p_organization_audit_event_id, v_context.organization_id, v_context.actor_id,
      v_context.session_id, v_context.correlation_id, v_context.branch_id,
      v_context.order_id, v_context.payment_id, v_context.payment_attempt_id,
      v_context.capability, v_context.authority_kind,
      v_context.role_assignment_reference, v_context.employee_reference,
      v_context.assurance_reference, v_context.requested_amount,
      v_context.currency_code, v_preparation_reference, v_review_reference,
      v_context.idempotency_key, v_context.decided_at, v_context.transaction_id,
      v_context.reconciliation_case_id
    ) INTO v_receipt_matches;
  END IF;
  IF NOT COALESCE(v_receipt_matches, false) THEN
    RAISE EXCEPTION 'Exact canonical Payment audit provenance is required'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.payment_settlement_transition_contexts
     SET audit_event_id = p_audit_event_id,
         organization_audit_event_id = p_organization_audit_event_id,
         completed_at = clock_timestamp(), updated_at = clock_timestamp()
   WHERE id = p_context_id
     AND audit_event_id IS NULL
     AND organization_audit_event_id IS NULL;
  RETURN true;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'Applied settlement transition and exact financial Audits are required'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: payment_create_order_target(uuid, bigint, character varying, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_create_order_target(p_order_id uuid, p_amount bigint, p_currency_code character varying, p_now timestamp with time zone) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_payment_id uuid := gen_random_uuid();
BEGIN
  PERFORM 1 FROM public.order_commercial_transition_contexts AS contexts
   WHERE contexts.backend_pid = pg_backend_pid()
     AND contexts.transaction_id = txid_current()
     AND contexts.operation_type = 'confirm'
     AND contexts.order_id = p_order_id
     AND contexts.completed_at IS NULL
     AND contexts.authorization_locked;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Current Order confirmation authority is required'
      USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_payment FROM public.payments AS payments
   WHERE payments.order_id = p_order_id FOR UPDATE;
  IF FOUND THEN
    IF v_payment.target_amount IS DISTINCT FROM p_amount
       OR v_payment.currency_code IS DISTINCT FROM upper(p_currency_code)
       OR v_payment.funding_status <> 'unpaid'
       OR v_payment.attempt_activity <> 'idle'
       OR v_payment.successful_amount <> 0
       OR v_payment.refunded_amount <> 0
       OR EXISTS (SELECT 1 FROM public.payment_attempts WHERE payment_id = v_payment.id) THEN
      RAISE EXCEPTION 'Existing Payment is not an exact unused Order target'
        USING ERRCODE = '23514';
    END IF;
    RETURN v_payment.id;
  END IF;
  INSERT INTO public.payments (
    id, order_id, funding_status, attempt_activity, target_amount,
    successful_amount, refunded_amount, currency_code, lock_version,
    created_at, updated_at
  ) VALUES (
    v_payment_id, p_order_id, 'unpaid', 'idle', p_amount, 0, 0,
    upper(p_currency_code), 0, p_now, p_now
  );
  RETURN v_payment_id;
END;
$$;


--
-- Name: payment_decide_reconciliation_case(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, uuid, character varying, character varying, character varying, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_decide_reconciliation_case(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_case_id uuid, p_order_id uuid, p_decision character varying, p_reason_digest character varying, p_idempotency_key character varying, p_now timestamp with time zone) RETURNS TABLE(case_id uuid, evidence_id uuid, organization_id uuid, branch_id uuid, order_id uuid, payment_id uuid, source_type character varying, classification character varying, amount bigint, currency_code character varying, external_reference_digest character varying, evidence_digest character varying, recorded_by_actor_id uuid, observed_at timestamp with time zone, case_status character varying, opened_by_actor_id uuid, opened_at timestamp with time zone, resolved_at timestamp with time zone, replayed boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_case public.payment_reconciliation_cases%ROWTYPE;
  v_evidence public.payment_reconciliation_evidence%ROWTYPE;
  v_existing public.payment_reconciliation_decisions%ROWTYPE;
  v_event_id uuid := gen_random_uuid();
  v_registration_id uuid;
  v_event_type varchar;
  v_operation varchar;
  v_expected_status varchar;
  v_next_status varchar;
  v_before_state varchar;
  v_after_state varchar;
BEGIN
  IF p_capability <> 'pos.payments.reconciliation.approve'
     OR NOT public.payment_financial_authority_is_current(
       p_session_secret, p_actor_id, p_organization_id, p_branch_id,
       p_session_id, p_correlation_id, p_capability, p_authority_kind,
       p_role_assignment_reference, p_employee_reference, p_assurance_reference,
       p_authorized_at
     ) THEN
    RAISE EXCEPTION 'Reconciliation decision authority is invalid'
      USING ERRCODE = '42501';
  END IF;

  IF p_decision = 'rejected' THEN
    v_registration_id := 'c4000000-0000-4000-8000-000000000306'::uuid;
    v_event_type := 'payments.reconciliation.rejected';
    v_operation := 'case_rejected';
    v_expected_status := 'open';
    v_next_status := 'rejected';
    IF p_reason_digest NOT IN (
      encode(sha256(convert_to('evidence_unverified', 'UTF8')), 'hex'),
      encode(sha256(convert_to('amount_discrepancy', 'UTF8')), 'hex'),
      encode(sha256(convert_to('duplicate_or_conflicting_evidence', 'UTF8')), 'hex'),
      encode(sha256(convert_to('operator_review_completed', 'UTF8')), 'hex')
    ) THEN
      RAISE EXCEPTION 'Reconciliation rejection reason is invalid'
        USING ERRCODE = '23514';
    END IF;
  ELSIF p_decision = 'reopened' THEN
    v_registration_id := 'c4000000-0000-4000-8000-000000000307'::uuid;
    v_event_type := 'payments.reconciliation.reopened';
    v_operation := 'case_reopened';
    v_expected_status := 'rejected';
    v_next_status := 'open';
    IF p_reason_digest NOT IN (
      encode(sha256(convert_to('new_evidence_expected', 'UTF8')), 'hex'),
      encode(sha256(convert_to('review_correction', 'UTF8')), 'hex')
    ) THEN
      RAISE EXCEPTION 'Reconciliation reopening reason is invalid'
        USING ERRCODE = '23514';
    END IF;
  ELSE
    RAISE EXCEPTION 'Reconciliation decision is invalid' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO STRICT v_case FROM public.payment_reconciliation_cases AS cases
   WHERE cases.id = p_case_id
     AND cases.organization_id = p_organization_id
     AND cases.branch_id = p_branch_id
     AND cases.order_id = p_order_id
   FOR UPDATE;
  SELECT * INTO STRICT v_evidence FROM public.payment_reconciliation_evidence AS evidence
   WHERE evidence.id = v_case.evidence_id
     AND evidence.payment_id = v_case.payment_id
   FOR SHARE;

  SELECT * INTO v_existing FROM public.payment_reconciliation_decisions AS decisions
   WHERE decisions.payment_reconciliation_case_id = p_case_id
     AND decisions.idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing.decision <> p_decision
       OR v_existing.reason_digest <> p_reason_digest
       OR v_existing.actor_id IS DISTINCT FROM p_actor_id THEN
      RAISE EXCEPTION 'Reconciliation decision idempotency conflict'
        USING ERRCODE = '23505';
    END IF;
    RETURN QUERY SELECT
      v_case.id, v_evidence.id, v_case.organization_id, v_case.branch_id,
      v_case.order_id, v_case.payment_id, v_evidence.source_type,
      v_case.classification, v_evidence.amount, v_evidence.currency_code,
      v_evidence.external_reference_digest, v_evidence.evidence_digest,
      v_evidence.recorded_by_actor_id, v_evidence.observed_at, v_case.status,
      v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, true;
    RETURN;
  END IF;

  IF v_case.status <> v_expected_status THEN
    RAISE EXCEPTION 'Reconciliation Case transition is invalid'
      USING ERRCODE = '23514';
  END IF;

  v_before_state := jsonb_build_object(
    'classification', v_case.classification,
    'evidence_id', v_case.evidence_id::text,
    'status', v_case.status
  )::text;
  INSERT INTO public.payment_reconciliation_decisions (
    id, payment_reconciliation_case_id, payment_id, evidence_id,
    decision_sequence, decision, reason_digest, idempotency_key,
    actor_id, session_id, correlation_id, role_assignment_reference,
    employee_reference, assurance_reference, capability, authority_kind,
    transaction_id, decided_at, created_at, updated_at
  ) VALUES (
    gen_random_uuid(), p_case_id, v_case.payment_id, v_evidence.id,
    COALESCE((
      SELECT max(decision_sequence) + 1
        FROM public.payment_reconciliation_decisions
       WHERE payment_reconciliation_case_id = p_case_id
    ), 1),
    p_decision, p_reason_digest, p_idempotency_key, p_actor_id, p_session_id,
    p_correlation_id, p_role_assignment_reference, p_employee_reference,
    p_assurance_reference, p_capability, p_authority_kind, txid_current(),
    p_now, p_now, p_now
  );
  UPDATE public.payment_reconciliation_cases
     SET status = v_next_status,
         resolved_at = CASE WHEN v_next_status = 'rejected' THEN p_now ELSE NULL END,
         lock_version = lock_version + 1,
         updated_at = p_now
   WHERE id = p_case_id
   RETURNING * INTO STRICT v_case;
  v_after_state := jsonb_build_object(
    'classification', v_case.classification,
    'evidence_id', v_case.evidence_id::text,
    'status', v_case.status
  )::text;

  PERFORM * FROM public.audit_evidence_append_organization_event(
    v_event_id, p_organization_id, v_registration_id,
    'security_critical', 'payments.reconciliation',
    'payments/reconciliation/' || v_operation || '/' || p_case_id::text || '/' ||
      encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex'),
    v_event_type, 1::smallint, p_now,
    p_actor_id, p_session_id, p_correlation_id, NULL::uuid,
    'payments.reconciliation_case', p_case_id, 'succeeded',
    jsonb_build_object(
      'operation', v_operation,
      'branch_reference', p_branch_id::text,
      'capability', p_capability,
      'authority_kind', p_authority_kind,
      'role_assignment_reference', p_role_assignment_reference::text,
      'employee_reference', COALESCE(p_employee_reference::text, 'none'),
      'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
      'authorization_reference', p_correlation_id::text,
      'order_reference', p_order_id::text,
      'payment_reference', v_case.payment_id::text,
      'reconciliation_case_reference', p_case_id::text,
      'evidence_reference', v_evidence.id::text,
      'source_type', v_evidence.source_type,
      'classification', v_case.classification,
      'amount', v_evidence.amount,
      'currency_code', v_evidence.currency_code,
      'external_reference_digest', v_evidence.external_reference_digest,
      'reason_digest', p_reason_digest,
      'before_state', v_before_state,
      'before_state_digest', encode(sha256(convert_to(v_before_state, 'UTF8')), 'hex'),
      'after_state', v_after_state,
      'after_state_digest', encode(sha256(convert_to(v_after_state, 'UTF8')), 'hex')
    )
  );

  RETURN QUERY SELECT
    v_case.id, v_evidence.id, v_case.organization_id, v_case.branch_id,
    v_case.order_id, v_case.payment_id, v_evidence.source_type,
    v_case.classification, v_evidence.amount, v_evidence.currency_code,
    v_evidence.external_reference_digest, v_evidence.evidence_digest,
    v_evidence.recorded_by_actor_id, v_evidence.observed_at, v_case.status,
    v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, false;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact Reconciliation Case is required' USING ERRCODE = '42501';
END;
$$;


--
-- Name: payment_financial_authority_is_current(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_financial_authority_is_current(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_role public.role_assignments%ROWTYPE;
BEGIN
  IF p_correlation_id IS NULL
     OR p_capability NOT IN (
       'pos.payments.cash.confirm',
       'pos.payments.evidence.submit',
       'pos.payments.bank.observe',
       'pos.payments.reconciliation.approve'
     )
     OR p_authority_kind NOT IN ('owner', 'branch_manager', 'staff')
     OR p_authorized_at > v_now
     OR p_authorized_at < v_now - interval '5 minutes' THEN
    RETURN false;
  END IF;

  PERFORM 1
    FROM public.authentication_sessions AS sessions
    JOIN public.users AS users ON users.id = sessions.user_id
   WHERE sessions.id = p_session_id
     AND sessions.user_id = p_actor_id
     AND sessions.secret_verifier_digest = encode(
       sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
     )
     AND sessions.revoked_at IS NULL
     AND v_now < sessions.idle_expires_at
     AND v_now < sessions.absolute_expires_at
     AND users.organization_id = p_organization_id
     AND users.status = 'active'
   FOR SHARE OF sessions, users;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  SELECT roles.* INTO STRICT v_role
    FROM public.role_assignments AS roles
   WHERE roles.id = p_role_assignment_reference
     AND roles.user_id = p_actor_id
     AND roles.organization_id = p_organization_id
     AND roles.role_code = p_authority_kind
     AND roles.effective_from <= v_now
     AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
     AND (roles.terminated_at IS NULL OR roles.terminated_at > v_now)
   FOR SHARE;
  IF (p_authority_kind = 'owner' AND (v_role.brand_id IS NOT NULL OR v_role.branch_id IS NOT NULL))
    OR (p_authority_kind <> 'owner' AND v_role.branch_id IS DISTINCT FROM p_branch_id) THEN
    RETURN false;
  END IF;

  IF p_authority_kind = 'staff' THEN
    IF p_capability NOT IN (
         'pos.payments.cash.confirm', 'pos.payments.evidence.submit'
       )
       OR p_assurance_reference IS NOT NULL THEN
      RETURN false;
    END IF;
  ELSE
    PERFORM 1 FROM public.session_mfa_assurances AS assurances
     WHERE assurances.id = p_assurance_reference
       AND assurances.session_id = p_session_id
       AND assurances.user_id = p_actor_id
       AND assurances.organization_id = p_organization_id
       AND assurances.action_code IN ('identity.session.mfa', p_capability)
       AND assurances.branch_id IS NOT DISTINCT FROM
         CASE WHEN p_authority_kind = 'owner' THEN NULL ELSE p_branch_id END
       AND assurances.verified_at <= v_now
       AND assurances.expires_at > v_now
       AND assurances.invalidated_at IS NULL
     FOR SHARE;
    IF NOT FOUND THEN
      RETURN false;
    END IF;
  END IF;

  IF p_authority_kind = 'owner' THEN
    RETURN p_employee_reference IS NULL;
  END IF;
  PERFORM 1
    FROM public.user_employee_links AS links
    JOIN public.employees AS employees
      ON employees.id = links.employee_id
     AND employees.organization_id = links.organization_id
    JOIN public.employee_branch_assignments AS assignments
      ON assignments.employee_id = employees.id
     AND assignments.organization_id = employees.organization_id
   WHERE links.user_id = p_actor_id
     AND links.employee_id = p_employee_reference
     AND links.organization_id = p_organization_id
     AND links.effective_from <= v_now
     AND (links.effective_until IS NULL OR links.effective_until > v_now)
     AND (links.terminated_at IS NULL OR links.terminated_at > v_now)
     AND assignments.branch_id = p_branch_id
     AND assignments.effective_from <= v_now
     AND (assignments.effective_until IS NULL OR assignments.effective_until > v_now)
     AND (assignments.terminated_at IS NULL OR assignments.terminated_at > v_now)
   FOR SHARE OF links, employees, assignments;
  RETURN FOUND;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RETURN false;
END;
$$;


--
-- Name: payment_list_activity(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, timestamp with time zone, character varying, uuid, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_list_activity(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_order_id uuid, p_cursor_occurred_at timestamp with time zone, p_cursor_activity_type character varying, p_cursor_id uuid, p_limit integer) RETURNS TABLE(activity_id uuid, activity_type character varying, occurred_at timestamp with time zone, status character varying, method character varying, amount bigint, currency_code character varying, actor_id uuid, related_id uuid, failure_code character varying)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_payment_id uuid;
BEGIN
  IF NOT public.payment_review_authority_is_current(
    p_session_secret, p_actor_id, p_organization_id, p_branch_id,
    p_session_id, p_correlation_id, p_capability, p_authority_kind,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_authorized_at
  ) OR p_limit NOT BETWEEN 1 AND 101
    OR (p_cursor_occurred_at IS NULL) <> (p_cursor_activity_type IS NULL)
    OR (p_cursor_occurred_at IS NULL) <> (p_cursor_id IS NULL)
    OR (p_cursor_activity_type IS NOT NULL AND p_cursor_activity_type NOT IN (
      'payment_attempt', 'payment_reconciliation_decision',
      'payment_reconciliation_evidence', 'payment_refund_approval',
      'payment_refund_execution', 'payment_refund_requested'
    )) THEN
    RAISE EXCEPTION 'Current Payment review authority is required' USING ERRCODE = '42501';
  END IF;

  SELECT payments.id INTO v_payment_id
    FROM public.payments AS payments
    JOIN public.orders AS orders ON orders.id = payments.order_id
    JOIN public.branches AS branches ON branches.id = orders.branch_id
    JOIN public.brands AS brands ON brands.id = branches.brand_id
   WHERE orders.id = p_order_id
     AND branches.id = p_branch_id
     AND brands.organization_id = p_organization_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment activity scope is invalid' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT activity.activity_id, activity.activity_type, activity.occurred_at,
         activity.status, activity.method, activity.amount, activity.currency_code,
         activity.actor_id, activity.related_id, activity.failure_code
    FROM (
      SELECT attempts.id AS activity_id,
             'payment_attempt'::varchar AS activity_type,
             attempts.created_at AS occurred_at,
             attempts.status, attempts.method,
             COALESCE(attempts.confirmed_amount, attempts.requested_amount) AS amount,
             attempts.currency_code,
             attempts.confirmed_by_actor_id AS actor_id,
             NULL::uuid AS related_id,
             attempts.failure_code
        FROM public.payment_attempts AS attempts
       WHERE attempts.payment_id = v_payment_id
      UNION ALL
      SELECT evidence.id, 'payment_reconciliation_evidence'::varchar,
             evidence.created_at, evidence.classification, evidence.source_type,
             evidence.amount, evidence.currency_code, evidence.recorded_by_actor_id,
             cases.id, NULL::varchar
        FROM public.payment_reconciliation_evidence AS evidence
        JOIN public.payment_reconciliation_cases AS cases
          ON cases.evidence_id = evidence.id
       WHERE evidence.payment_id = v_payment_id
      UNION ALL
      SELECT decisions.id, 'payment_reconciliation_decision'::varchar,
             decisions.decided_at, decisions.decision, NULL::varchar,
             NULL::bigint, NULL::varchar, decisions.actor_id,
             decisions.payment_reconciliation_case_id, NULL::varchar
        FROM public.payment_reconciliation_decisions AS decisions
       WHERE decisions.payment_id = v_payment_id
      UNION ALL
      SELECT refunds.id, 'payment_refund_requested'::varchar,
             refunds.requested_at, 'requested'::varchar, refunds.refund_method,
             refunds.amount, refunds.currency_code, refunds.requested_by_actor_id,
             refunds.id, NULL::varchar
        FROM public.payment_refunds AS refunds
       WHERE refunds.payment_id = v_payment_id
      UNION ALL
      SELECT approvals.id, 'payment_refund_approval'::varchar,
             approvals.approved_at, 'approved'::varchar, refunds.refund_method,
             refunds.amount, refunds.currency_code, approvals.actor_id,
             refunds.id, NULL::varchar
        FROM public.payment_refund_approvals AS approvals
        JOIN public.payment_refunds AS refunds
          ON refunds.id = approvals.payment_refund_id
       WHERE approvals.payment_id = v_payment_id
      UNION ALL
      SELECT executions.id, 'payment_refund_execution'::varchar,
             executions.executed_at, executions.outcome, executions.refund_method,
             refunds.amount, refunds.currency_code, executions.actor_id,
             refunds.id, executions.failure_code
        FROM public.payment_refund_execution_attempts AS executions
        JOIN public.payment_refunds AS refunds
          ON refunds.id = executions.payment_refund_id
       WHERE executions.payment_id = v_payment_id
    ) AS activity
   WHERE p_cursor_occurred_at IS NULL
      OR activity.occurred_at < p_cursor_occurred_at
      OR (activity.occurred_at = p_cursor_occurred_at
          AND activity.activity_type > p_cursor_activity_type)
      OR (activity.occurred_at = p_cursor_occurred_at
          AND activity.activity_type = p_cursor_activity_type
          AND activity.activity_id > p_cursor_id)
   ORDER BY activity.occurred_at DESC, activity.activity_type, activity.activity_id
   LIMIT p_limit;
END;
$$;


--
-- Name: payment_open_settlement_transition(character varying, uuid, uuid, bigint, character varying, character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, uuid, timestamp with time zone, character varying, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_open_settlement_transition(p_session_secret character varying, p_order_id uuid, p_payment_id uuid, p_requested_amount bigint, p_currency_code character varying, p_idempotency_key character varying, p_attempt_id uuid, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_correlation_id uuid, p_authorized_at timestamp with time zone, p_method character varying, p_reconciliation_case_id uuid) RETURNS TABLE(context_id uuid, decided_at timestamp with time zone, replayed boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_context_id uuid := gen_random_uuid();
  v_now timestamptz := clock_timestamp();
  v_payment public.payments%ROWTYPE;
  v_existing public.payment_attempts%ROWTYPE;
BEGIN
  IF NOT public.payment_financial_authority_is_current(
    p_session_secret, p_actor_id, p_organization_id, p_branch_id,
    p_session_id, p_correlation_id, p_capability, p_authority_kind,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_authorized_at
  ) OR NOT (
    p_method = 'cash'
    AND p_capability = 'pos.payments.cash.confirm'
    AND p_reconciliation_case_id IS NULL
    OR p_method = 'bank_transfer'
    AND p_capability = 'pos.payments.reconciliation.approve'
    AND p_reconciliation_case_id IS NOT NULL
  ) OR p_idempotency_key IS NULL OR p_idempotency_key = ''
    OR p_requested_amount <= 0 THEN
    RAISE EXCEPTION 'Payment settlement operation is not approved' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
    FROM public.branches AS branches
    JOIN public.brands AS brands ON brands.id = branches.brand_id
    JOIN public.orders AS orders ON orders.branch_id = branches.id
   WHERE orders.id = p_order_id
     AND orders.status = 'confirmed'
     AND branches.id = p_branch_id
     AND brands.organization_id = p_organization_id
   FOR SHARE OF branches, brands, orders;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Settlement Order scope is invalid' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO STRICT v_payment FROM public.payments AS payments
   WHERE payments.id = p_payment_id AND payments.order_id = p_order_id
   FOR UPDATE;
  IF p_method = 'bank_transfer' AND NOT EXISTS (
    SELECT 1
      FROM public.payment_reconciliation_cases AS cases
      JOIN public.payment_reconciliation_evidence AS evidence
        ON evidence.id = cases.evidence_id AND evidence.payment_id = cases.payment_id
      JOIN public.payment_reconciliation_decisions AS decisions
        ON decisions.payment_reconciliation_case_id = cases.id
       AND decisions.payment_id = cases.payment_id
     WHERE cases.id = p_reconciliation_case_id
       AND cases.payment_id = p_payment_id
       AND cases.organization_id = p_organization_id
       AND cases.branch_id = p_branch_id
       AND cases.order_id = p_order_id
       AND cases.status = 'approved'
       AND cases.classification = 'exact'
       AND evidence.source_type = 'bank_observation'
       AND evidence.classification = 'exact'
       AND evidence.amount = p_requested_amount
       AND evidence.amount = v_payment.target_amount
       AND evidence.currency_code = upper(p_currency_code)
       AND evidence.currency_code = v_payment.currency_code
       AND decisions.decision = 'approved'
       AND decisions.actor_id = p_actor_id
       AND decisions.session_id = p_session_id
       AND decisions.correlation_id = p_correlation_id
       AND decisions.capability = p_capability
       AND decisions.transaction_id = txid_current()
  ) THEN
    RAISE EXCEPTION 'Current exact bank reconciliation approval is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_existing FROM public.payment_attempts AS attempts
   WHERE attempts.payment_id = p_payment_id
     AND attempts.idempotency_key = p_idempotency_key
   FOR SHARE;
  IF FOUND THEN
    IF v_existing.method <> p_method
       OR v_existing.requested_amount IS DISTINCT FROM p_requested_amount
       OR v_existing.currency_code IS DISTINCT FROM upper(p_currency_code) THEN
      RAISE EXCEPTION 'Settlement idempotency key conflicts with prior evidence'
        USING ERRCODE = '23505';
    END IF;
    RETURN QUERY SELECT NULL::uuid, v_existing.confirmed_at, true;
    RETURN;
  END IF;
  IF v_payment.funding_status <> 'unpaid'
     OR v_payment.attempt_activity <> 'idle'
     OR v_payment.successful_amount <> 0 THEN
    IF v_payment.funding_status <> 'unpaid' OR v_payment.successful_amount <> 0 THEN
      RAISE EXCEPTION 'Payment is already settled' USING ERRCODE = 'P0001';
    END IF;
    RAISE EXCEPTION 'Payment result is unresolved' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.payment_settlement_transition_contexts (
    id, backend_pid, transaction_id, organization_id, branch_id, order_id,
    payment_id, payment_attempt_id, actor_id, session_id, role_assignment_reference,
    employee_reference, assurance_reference, correlation_id, capability, authority_kind,
    requested_amount, currency_code, idempotency_key, expected_attempt_status,
    payment_method, reconciliation_case_id, authorized_at, decided_at,
    created_at, updated_at
  ) VALUES (
    v_context_id, pg_backend_pid(), txid_current(), p_organization_id, p_branch_id,
    p_order_id, p_payment_id, p_attempt_id, p_actor_id, p_session_id,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_correlation_id, p_capability, p_authority_kind, p_requested_amount,
    upper(p_currency_code), p_idempotency_key,
    CASE WHEN p_requested_amount = v_payment.target_amount
           AND upper(p_currency_code) = v_payment.currency_code
         THEN 'succeeded' ELSE 'failed' END,
    p_method, p_reconciliation_case_id, p_authorized_at, v_now, v_now, v_now
  );
  RETURN QUERY SELECT v_context_id, v_now, false;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact settlement authorization context is required'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: payment_reconciliation_reference_state(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_reconciliation_reference_state(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_payment_id uuid, p_external_reference_digest character varying) RETURNS TABLE(duplicate_reference boolean, conflicting_reference boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NOT public.payment_financial_authority_is_current(
    p_session_secret, p_actor_id, p_organization_id, p_branch_id,
    p_session_id, p_correlation_id, p_capability, p_authority_kind,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_authorized_at
  ) THEN
    RAISE EXCEPTION 'Current financial authority is required' USING ERRCODE = '42501';
  END IF;
  PERFORM 1
    FROM public.payments AS payments
    JOIN public.orders AS orders ON orders.id = payments.order_id
    JOIN public.branches AS branches ON branches.id = orders.branch_id
    JOIN public.brands AS brands ON brands.id = branches.brand_id
   WHERE payments.id = p_payment_id
     AND branches.id = p_branch_id
     AND brands.organization_id = p_organization_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment reconciliation scope is invalid' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY SELECT
    EXISTS (
      SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
       WHERE evidence.organization_id = p_organization_id
         AND evidence.external_reference_digest = p_external_reference_digest
         AND evidence.source_type = 'bank_observation'
         AND evidence.payment_id <> p_payment_id
    ),
    EXISTS (
      SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
       WHERE evidence.organization_id = p_organization_id
         AND evidence.external_reference_digest = p_external_reference_digest
         AND evidence.source_type = 'bank_observation'
         AND evidence.payment_id = p_payment_id
    );
END;
$$;


--
-- Name: payment_record_reconciliation_evidence(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, uuid, uuid, character varying, character varying, bigint, character varying, character varying, character varying, character varying, uuid, timestamp with time zone, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_record_reconciliation_evidence(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_evidence_id uuid, p_case_id uuid, p_payment_id uuid, p_source_type character varying, p_classification character varying, p_amount bigint, p_currency_code character varying, p_external_reference_digest character varying, p_evidence_digest character varying, p_idempotency_key character varying, p_order_id uuid, p_observed_at timestamp with time zone, p_now timestamp with time zone) RETURNS TABLE(case_id uuid, evidence_id uuid, organization_id uuid, branch_id uuid, order_id uuid, payment_id uuid, source_type character varying, classification character varying, amount bigint, currency_code character varying, external_reference_digest character varying, evidence_digest character varying, recorded_by_actor_id uuid, observed_at timestamp with time zone, case_status character varying, opened_by_actor_id uuid, opened_at timestamp with time zone, resolved_at timestamp with time zone, replayed boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_existing public.payment_reconciliation_evidence%ROWTYPE;
  v_case public.payment_reconciliation_cases%ROWTYPE;
  v_expected_classification varchar;
  v_event_id uuid := gen_random_uuid();
  v_before_state varchar := 'null';
  v_after_state varchar;
BEGIN
  IF NOT public.payment_financial_authority_is_current(
    p_session_secret, p_actor_id, p_organization_id, p_branch_id,
    p_session_id, p_correlation_id, p_capability, p_authority_kind,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_authorized_at
  ) OR (p_source_type = 'customer_claim' AND p_capability <> 'pos.payments.evidence.submit')
    OR (p_source_type = 'bank_observation' AND p_capability <> 'pos.payments.bank.observe')
    OR p_source_type NOT IN ('customer_claim', 'bank_observation') THEN
    RAISE EXCEPTION 'Payment evidence authority is invalid' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_existing FROM public.payment_reconciliation_evidence AS evidence
   WHERE evidence.organization_id = p_organization_id
     AND evidence.branch_id = p_branch_id
     AND evidence.idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing.order_id IS DISTINCT FROM p_order_id
       OR v_existing.payment_id IS DISTINCT FROM p_payment_id
       OR v_existing.source_type IS DISTINCT FROM p_source_type
       OR v_existing.amount IS DISTINCT FROM p_amount
       OR v_existing.currency_code IS DISTINCT FROM upper(p_currency_code)
       OR v_existing.external_reference_digest IS DISTINCT FROM p_external_reference_digest
       OR v_existing.evidence_digest IS DISTINCT FROM p_evidence_digest THEN
      RAISE EXCEPTION 'Payment evidence idempotency conflict' USING ERRCODE = '23505';
    END IF;
    SELECT * INTO STRICT v_case FROM public.payment_reconciliation_cases AS cases
     WHERE cases.evidence_id = v_existing.id;
    RETURN QUERY SELECT
      v_case.id, v_existing.id, v_existing.organization_id, v_existing.branch_id,
      v_existing.order_id, v_existing.payment_id, v_existing.source_type,
      v_existing.classification, v_existing.amount, v_existing.currency_code,
      v_existing.external_reference_digest, v_existing.evidence_digest,
      v_existing.recorded_by_actor_id, v_existing.observed_at, v_case.status,
      v_case.opened_by_actor_id, v_case.opened_at, v_case.resolved_at, true;
    RETURN;
  END IF;

  SELECT payments.* INTO STRICT v_payment
    FROM public.payments AS payments
    JOIN public.orders AS orders ON orders.id = payments.order_id
    JOIN public.branches AS branches ON branches.id = orders.branch_id
    JOIN public.brands AS brands ON brands.id = branches.brand_id
   WHERE payments.id = p_payment_id
     AND payments.order_id = p_order_id
     AND branches.id = p_branch_id
     AND brands.organization_id = p_organization_id
   FOR SHARE OF payments, orders, branches, brands;

  v_expected_classification := CASE
    WHEN p_source_type = 'customer_claim' THEN 'claim_only'
    WHEN EXISTS (
      SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
       WHERE evidence.organization_id = p_organization_id
         AND evidence.external_reference_digest = p_external_reference_digest
         AND evidence.source_type = 'bank_observation'
         AND evidence.payment_id = p_payment_id
    ) THEN 'conflict'
    WHEN EXISTS (
      SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
       WHERE evidence.organization_id = p_organization_id
         AND evidence.external_reference_digest = p_external_reference_digest
         AND evidence.source_type = 'bank_observation'
         AND evidence.payment_id <> p_payment_id
    ) THEN 'duplicate'
    WHEN upper(p_currency_code) <> v_payment.currency_code THEN 'conflict'
    WHEN p_amount < v_payment.target_amount THEN 'underpayment'
    WHEN p_amount > v_payment.target_amount THEN 'overpayment'
    ELSE 'exact'
  END;
  IF p_classification IS DISTINCT FROM v_expected_classification
     OR p_amount <= 0
     OR p_external_reference_digest !~ '^[0-9a-f]{64}$'
     OR p_evidence_digest !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Payment evidence classification is invalid' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.payment_reconciliation_evidence (
    id, organization_id, branch_id, order_id, payment_id, source_type,
    classification, amount, currency_code, external_reference_digest,
    evidence_digest, idempotency_key, recorded_by_actor_id, observed_at,
    created_at, updated_at
  ) VALUES (
    p_evidence_id, p_organization_id, p_branch_id, p_order_id, p_payment_id,
    p_source_type, v_expected_classification, p_amount, upper(p_currency_code),
    p_external_reference_digest, p_evidence_digest, p_idempotency_key,
    p_actor_id, p_observed_at, p_now, p_now
  );
  INSERT INTO public.payment_reconciliation_cases (
    id, organization_id, branch_id, order_id, payment_id, evidence_id,
    classification, status, opened_by_actor_id, opened_at, lock_version,
    created_at, updated_at
  ) VALUES (
    p_case_id, p_organization_id, p_branch_id, p_order_id, p_payment_id,
    p_evidence_id, v_expected_classification, 'open', p_actor_id, p_now, 0,
    p_now, p_now
  ) RETURNING * INTO STRICT v_case;

  v_after_state := jsonb_build_object(
    'classification', v_expected_classification,
    'evidence_id', p_evidence_id::text,
    'status', 'open'
  )::text;
  PERFORM * FROM public.audit_evidence_append_organization_event(
    v_event_id, p_organization_id,
    'c4000000-0000-4000-8000-000000000304'::uuid,
    'security_critical', 'payments.reconciliation',
    'payments/reconciliation/evidence_recorded/' || p_case_id::text || '/' ||
      encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex'),
    'payments.reconciliation.evidence_recorded', 1::smallint, p_now,
    p_actor_id, p_session_id, p_correlation_id, NULL::uuid,
    'payments.reconciliation_case', p_case_id, 'succeeded',
    jsonb_build_object(
      'operation', 'evidence_recorded',
      'branch_reference', p_branch_id::text,
      'capability', p_capability,
      'authority_kind', p_authority_kind,
      'role_assignment_reference', p_role_assignment_reference::text,
      'employee_reference', COALESCE(p_employee_reference::text, 'none'),
      'assurance_reference', COALESCE(p_assurance_reference::text, 'none'),
      'authorization_reference', p_correlation_id::text,
      'order_reference', p_order_id::text,
      'payment_reference', p_payment_id::text,
      'reconciliation_case_reference', p_case_id::text,
      'evidence_reference', p_evidence_id::text,
      'source_type', p_source_type,
      'classification', v_expected_classification,
      'amount', p_amount,
      'currency_code', upper(p_currency_code),
      'external_reference_digest', p_external_reference_digest,
      'reason_digest', 'none',
      'before_state', v_before_state,
      'before_state_digest', encode(sha256(convert_to(v_before_state, 'UTF8')), 'hex'),
      'after_state', v_after_state,
      'after_state_digest', encode(sha256(convert_to(v_after_state, 'UTF8')), 'hex')
    )
  );

  RETURN QUERY SELECT
    v_case.id, p_evidence_id, p_organization_id, p_branch_id, p_order_id,
    p_payment_id, p_source_type, v_expected_classification, p_amount,
    upper(p_currency_code)::varchar, p_external_reference_digest, p_evidence_digest,
    p_actor_id, p_observed_at, v_case.status, v_case.opened_by_actor_id,
    v_case.opened_at, v_case.resolved_at, false;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact Payment reconciliation scope is required'
    USING ERRCODE = '42501';
END;
$_$;


--
-- Name: payment_record_refund_execution(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, uuid, uuid, character varying, character varying, character varying, character varying, character varying, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_record_refund_execution(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_refund_id uuid, p_order_id uuid, p_attempt_id uuid, p_outcome character varying, p_evidence_digest character varying, p_external_reference_digest character varying, p_failure_code character varying, p_idempotency_key character varying, p_now timestamp with time zone) RETURNS TABLE(refund_id uuid, organization_id uuid, branch_id uuid, order_id uuid, payment_id uuid, amount bigint, currency_code character varying, refund_method character varying, refund_status character varying, requested_by_actor_id uuid, requested_at timestamp with time zone, approved_at timestamp with time zone, succeeded_at timestamp with time zone, latest_failure_code character varying, replayed boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_refund public.payment_refunds%ROWTYPE;
  v_payment public.payments%ROWTYPE;
  v_existing public.payment_refund_execution_attempts%ROWTYPE;
  v_next_status varchar;
  v_before_state varchar;
  v_after_state varchar;
BEGIN
  IF p_capability <> 'pos.payments.refund.execute'
     OR NOT public.payment_refund_authority_is_current(
       p_session_secret, p_actor_id, p_organization_id, p_branch_id,
       p_session_id, p_correlation_id, p_capability, p_authority_kind,
       p_role_assignment_reference, p_employee_reference, p_assurance_reference,
       p_authorized_at
     ) THEN
    RAISE EXCEPTION 'Refund execution authority is invalid' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO STRICT v_refund FROM public.payment_refunds AS refunds
   WHERE refunds.id = p_refund_id
     AND refunds.organization_id = p_organization_id
     AND refunds.branch_id = p_branch_id
     AND refunds.order_id = p_order_id
   FOR UPDATE;
  SELECT * INTO STRICT v_payment FROM public.payments AS payments
   WHERE payments.id = v_refund.payment_id
     AND payments.order_id = p_order_id
   FOR UPDATE;
  SELECT * INTO v_existing
    FROM public.payment_refund_execution_attempts AS attempts
   WHERE attempts.payment_refund_id = p_refund_id
     AND attempts.idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_existing.outcome <> p_outcome
       OR v_existing.evidence_digest IS DISTINCT FROM p_evidence_digest
       OR v_existing.external_reference_digest IS DISTINCT FROM p_external_reference_digest
       OR v_existing.failure_code IS DISTINCT FROM p_failure_code
       OR v_existing.actor_id <> p_actor_id THEN
      RAISE EXCEPTION 'Refund execution idempotency conflict' USING ERRCODE = '23505';
    END IF;
    RETURN QUERY SELECT
      v_refund.id, v_refund.organization_id, v_refund.branch_id,
      v_refund.order_id, v_refund.payment_id, v_refund.amount,
      v_refund.currency_code, v_refund.refund_method, v_refund.status,
      v_refund.requested_by_actor_id, v_refund.requested_at,
      v_refund.approved_at, v_refund.succeeded_at,
      v_refund.latest_failure_code, true;
    RETURN;
  END IF;
  IF v_refund.status NOT IN ('approved', 'execution_pending', 'failed') THEN
    RAISE EXCEPTION 'Refund cannot receive another execution result'
      USING ERRCODE = '23514';
  END IF;
  IF p_outcome = 'succeeded' AND v_refund.refund_method = 'cash_manual'
     AND p_evidence_digest ~ '^[0-9a-f]{64}$'
     AND p_external_reference_digest IS NULL AND p_failure_code IS NULL THEN
    v_next_status := 'succeeded';
  ELSIF p_outcome = 'succeeded' AND v_refund.refund_method = 'bank_transfer_manual'
     AND p_evidence_digest ~ '^[0-9a-f]{64}$'
     AND p_external_reference_digest ~ '^[0-9a-f]{64}$'
     AND p_failure_code IS NULL THEN
    v_next_status := 'succeeded';
  ELSIF p_outcome = 'pending' AND v_refund.refund_method = 'provider'
     AND p_evidence_digest IS NULL AND p_external_reference_digest IS NULL
     AND p_failure_code = 'provider_not_configured' THEN
    v_next_status := 'execution_pending';
  ELSIF p_outcome = 'pending'
     AND v_refund.refund_method IN ('cash_manual', 'bank_transfer_manual')
     AND p_evidence_digest IS NULL AND p_external_reference_digest IS NULL
     AND p_failure_code = 'manual_execution_pending' THEN
    IF v_refund.status NOT IN ('approved', 'failed') THEN
      RAISE EXCEPTION 'Refund cannot receive another execution result'
        USING ERRCODE = '23514';
    END IF;
    v_next_status := 'execution_pending';
  ELSIF p_outcome = 'failed'
     AND p_evidence_digest IS NULL AND p_external_reference_digest IS NULL
     AND p_failure_code IN (
       'manual_payout_interrupted', 'evidence_rejected', 'provider_unavailable'
     ) THEN
    v_next_status := 'failed';
  ELSE
    RAISE EXCEPTION 'Refund execution evidence is invalid' USING ERRCODE = '23514';
  END IF;
  v_before_state := jsonb_build_object(
    'amount', v_refund.amount, 'currency_code', v_refund.currency_code,
    'latest_failure_code', v_refund.latest_failure_code,
    'refund_method', v_refund.refund_method, 'status', v_refund.status
  )::text;
  INSERT INTO public.payment_refund_execution_attempts (
    id, payment_refund_id, payment_id, attempt_sequence, outcome,
    refund_method, evidence_digest, external_reference_digest, failure_code,
    idempotency_key, actor_id, session_id, correlation_id,
    role_assignment_reference, employee_reference, assurance_reference,
    capability, authority_kind, transaction_id, executed_at, created_at, updated_at
  ) VALUES (
    p_attempt_id, p_refund_id, v_refund.payment_id,
    COALESCE((SELECT max(attempt_sequence) + 1
      FROM public.payment_refund_execution_attempts
      WHERE payment_refund_id = p_refund_id), 1),
    p_outcome, v_refund.refund_method, p_evidence_digest,
    p_external_reference_digest, p_failure_code, p_idempotency_key,
    p_actor_id, p_session_id, p_correlation_id, p_role_assignment_reference,
    p_employee_reference, p_assurance_reference, p_capability,
    p_authority_kind, txid_current(), p_now, p_now, p_now
  );
  IF v_next_status = 'succeeded' THEN
    IF v_payment.funding_status NOT IN ('fully_paid', 'partially_refunded')
       OR v_payment.successful_amount <> v_payment.target_amount
       OR v_payment.refunded_amount + v_refund.amount > v_payment.successful_amount THEN
      RAISE EXCEPTION 'Refund amount exceeds the refundable balance'
        USING ERRCODE = '23514';
    END IF;
    UPDATE public.payments
       SET refunded_amount = refunded_amount + v_refund.amount,
           funding_status = CASE
             WHEN refunded_amount + v_refund.amount = successful_amount
               THEN 'fully_refunded'
             ELSE 'partially_refunded' END,
           lock_version = lock_version + 1,
           updated_at = p_now
     WHERE id = v_refund.payment_id;
  END IF;
  UPDATE public.payment_refunds
     SET status = v_next_status,
         succeeded_at = CASE WHEN v_next_status = 'succeeded' THEN p_now ELSE NULL END,
         latest_failure_code = p_failure_code,
         lock_version = lock_version + 1,
         updated_at = p_now
   WHERE id = p_refund_id RETURNING * INTO STRICT v_refund;
  v_after_state := jsonb_build_object(
    'amount', v_refund.amount, 'currency_code', v_refund.currency_code,
    'latest_failure_code', v_refund.latest_failure_code,
    'refund_method', v_refund.refund_method, 'status', v_refund.status
  )::text;
  PERFORM public.payment_append_refund_audit(
    'execution_' || p_outcome, p_organization_id, p_branch_id, p_order_id,
    v_refund.payment_id, p_refund_id, v_refund.amount, v_refund.currency_code,
    v_refund.refund_method, p_attempt_id, p_evidence_digest,
    p_external_reference_digest, p_failure_code, p_actor_id, p_session_id,
    p_correlation_id, p_capability, p_authority_kind,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_idempotency_key, v_before_state, v_after_state, p_now
  );
  RETURN QUERY SELECT
    v_refund.id, v_refund.organization_id, v_refund.branch_id,
    v_refund.order_id, v_refund.payment_id, v_refund.amount,
    v_refund.currency_code, v_refund.refund_method, v_refund.status,
    v_refund.requested_by_actor_id, v_refund.requested_at,
    v_refund.approved_at, v_refund.succeeded_at,
    v_refund.latest_failure_code, false;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact executable Refund is required' USING ERRCODE = '42501';
END;
$_$;


--
-- Name: payment_refund_authority_is_current(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_refund_authority_is_current(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_role public.role_assignments%ROWTYPE;
BEGIN
  IF p_correlation_id IS NULL
     OR p_capability NOT IN (
       'pos.payments.refund.request',
       'pos.payments.refund.approve',
       'pos.payments.refund.execute'
     )
     OR p_authority_kind NOT IN ('owner', 'branch_manager')
     OR p_authorized_at > v_now
     OR p_authorized_at < v_now - interval '5 minutes' THEN
    RETURN false;
  END IF;

  PERFORM 1
    FROM public.authentication_sessions AS sessions
    JOIN public.users AS users ON users.id = sessions.user_id
   WHERE sessions.id = p_session_id
     AND sessions.user_id = p_actor_id
     AND sessions.secret_verifier_digest = encode(
       sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
     )
     AND sessions.revoked_at IS NULL
     AND v_now < sessions.idle_expires_at
     AND v_now < sessions.absolute_expires_at
     AND users.organization_id = p_organization_id
     AND users.status = 'active'
   FOR SHARE OF sessions, users;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  SELECT roles.* INTO STRICT v_role
    FROM public.role_assignments AS roles
   WHERE roles.id = p_role_assignment_reference
     AND roles.user_id = p_actor_id
     AND roles.organization_id = p_organization_id
     AND roles.role_code = p_authority_kind
     AND roles.effective_from <= v_now
     AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
     AND (roles.terminated_at IS NULL OR roles.terminated_at > v_now)
   FOR SHARE;
  IF (p_authority_kind = 'owner' AND
        (v_role.brand_id IS NOT NULL OR v_role.branch_id IS NOT NULL))
     OR (p_authority_kind = 'branch_manager' AND
        v_role.branch_id IS DISTINCT FROM p_branch_id) THEN
    RETURN false;
  END IF;

  PERFORM 1 FROM public.session_mfa_assurances AS assurances
   WHERE assurances.id = p_assurance_reference
     AND assurances.session_id = p_session_id
     AND assurances.user_id = p_actor_id
     AND assurances.organization_id = p_organization_id
     AND assurances.action_code IN ('identity.session.mfa', p_capability)
     AND assurances.branch_id IS NOT DISTINCT FROM
       CASE WHEN p_authority_kind = 'owner' THEN NULL ELSE p_branch_id END
     AND assurances.verified_at <= v_now
     AND assurances.expires_at > v_now
     AND assurances.invalidated_at IS NULL
   FOR SHARE;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF p_authority_kind = 'owner' THEN
    RETURN p_employee_reference IS NULL;
  END IF;
  PERFORM 1
    FROM public.user_employee_links AS links
    JOIN public.employees AS employees
      ON employees.id = links.employee_id
     AND employees.organization_id = links.organization_id
    JOIN public.employee_branch_assignments AS assignments
      ON assignments.employee_id = employees.id
     AND assignments.organization_id = employees.organization_id
   WHERE links.user_id = p_actor_id
     AND links.employee_id = p_employee_reference
     AND links.organization_id = p_organization_id
     AND links.effective_from <= v_now
     AND (links.effective_until IS NULL OR links.effective_until > v_now)
     AND (links.terminated_at IS NULL OR links.terminated_at > v_now)
     AND assignments.branch_id = p_branch_id
     AND assignments.effective_from <= v_now
     AND (assignments.effective_until IS NULL OR assignments.effective_until > v_now)
     AND (assignments.terminated_at IS NULL OR assignments.terminated_at > v_now)
   FOR SHARE OF links, employees, assignments;
  RETURN FOUND;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RETURN false;
END;
$$;


--
-- Name: payment_refund_execution_context(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_refund_execution_context(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_refund_id uuid, p_order_id uuid) RETURNS TABLE(refund_id uuid, organization_id uuid, branch_id uuid, order_id uuid, payment_id uuid, amount bigint, currency_code character varying, refund_method character varying, refund_status character varying, requested_by_actor_id uuid, requested_at timestamp with time zone, approved_at timestamp with time zone, succeeded_at timestamp with time zone, latest_failure_code character varying)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_refund public.payment_refunds%ROWTYPE;
BEGIN
  IF p_capability <> 'pos.payments.refund.execute'
     OR NOT public.payment_refund_authority_is_current(
       p_session_secret, p_actor_id, p_organization_id, p_branch_id,
       p_session_id, p_correlation_id, p_capability, p_authority_kind,
       p_role_assignment_reference, p_employee_reference, p_assurance_reference,
       p_authorized_at
     ) THEN
    RAISE EXCEPTION 'Refund execution authority is invalid' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO STRICT v_refund FROM public.payment_refunds AS refunds
   WHERE refunds.id = p_refund_id
     AND refunds.organization_id = p_organization_id
     AND refunds.branch_id = p_branch_id
     AND refunds.order_id = p_order_id
     AND refunds.status IN ('approved', 'execution_pending', 'failed')
   FOR SHARE;
  RETURN QUERY SELECT
    v_refund.id, v_refund.organization_id, v_refund.branch_id,
    v_refund.order_id, v_refund.payment_id, v_refund.amount,
    v_refund.currency_code, v_refund.refund_method, v_refund.status,
    v_refund.requested_by_actor_id, v_refund.requested_at,
    v_refund.approved_at, v_refund.succeeded_at,
    v_refund.latest_failure_code;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One executable Refund is required' USING ERRCODE = '42501';
END;
$$;


--
-- Name: payment_request_refund(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, uuid, uuid, uuid, bigint, character varying, character varying, character varying, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_request_refund(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_refund_id uuid, p_order_id uuid, p_payment_id uuid, p_amount bigint, p_currency_code character varying, p_refund_method character varying, p_idempotency_key character varying, p_now timestamp with time zone) RETURNS TABLE(refund_id uuid, organization_id uuid, branch_id uuid, order_id uuid, payment_id uuid, amount bigint, currency_code character varying, refund_method character varying, refund_status character varying, requested_by_actor_id uuid, requested_at timestamp with time zone, approved_at timestamp with time zone, succeeded_at timestamp with time zone, latest_failure_code character varying, replayed boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_refund public.payment_refunds%ROWTYPE;
  v_settlement_method varchar;
  v_pending_amount bigint;
  v_after_state varchar;
BEGIN
  IF p_capability <> 'pos.payments.refund.request'
     OR NOT public.payment_refund_authority_is_current(
       p_session_secret, p_actor_id, p_organization_id, p_branch_id,
       p_session_id, p_correlation_id, p_capability, p_authority_kind,
       p_role_assignment_reference, p_employee_reference, p_assurance_reference,
       p_authorized_at
     ) OR p_amount <= 0 OR p_idempotency_key IS NULL OR p_idempotency_key = ''
     OR upper(p_currency_code) <> p_currency_code
     OR p_refund_method NOT IN ('cash_manual', 'bank_transfer_manual', 'provider') THEN
    RAISE EXCEPTION 'Refund request authority or input is invalid' USING ERRCODE = '42501';
  END IF;

  SELECT payments.* INTO STRICT v_payment
    FROM public.payments AS payments
    JOIN public.orders AS orders ON orders.id = payments.order_id
    JOIN public.branches AS branches ON branches.id = orders.branch_id
    JOIN public.brands AS brands ON brands.id = branches.brand_id
   WHERE payments.id = p_payment_id
     AND payments.order_id = p_order_id
     AND branches.id = p_branch_id
     AND brands.organization_id = p_organization_id
   FOR UPDATE OF payments;

  SELECT attempts.method INTO STRICT v_settlement_method
    FROM public.payment_attempts AS attempts
   WHERE attempts.payment_id = p_payment_id
     AND attempts.status = 'succeeded';
  IF v_payment.funding_status NOT IN ('fully_paid', 'partially_refunded')
     OR v_payment.attempt_activity <> 'idle'
     OR v_payment.successful_amount <> v_payment.target_amount
     OR v_payment.currency_code <> p_currency_code
     OR p_refund_method <> (CASE v_settlement_method
       WHEN 'cash' THEN 'cash_manual'
       WHEN 'bank_transfer' THEN 'bank_transfer_manual'
       ELSE 'provider' END) THEN
    RAISE EXCEPTION 'Payment is not refundable' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO v_refund FROM public.payment_refunds AS refunds
   WHERE refunds.organization_id = p_organization_id
     AND refunds.branch_id = p_branch_id
     AND refunds.request_idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_refund.payment_id <> p_payment_id
       OR v_refund.amount <> p_amount
       OR v_refund.currency_code <> p_currency_code
       OR v_refund.refund_method <> p_refund_method
       OR v_refund.requested_by_actor_id <> p_actor_id THEN
      RAISE EXCEPTION 'Refund request idempotency conflict' USING ERRCODE = '23505';
    END IF;
    RETURN QUERY SELECT
      v_refund.id, v_refund.organization_id, v_refund.branch_id,
      v_refund.order_id, v_refund.payment_id, v_refund.amount,
      v_refund.currency_code, v_refund.refund_method, v_refund.status,
      v_refund.requested_by_actor_id, v_refund.requested_at,
      v_refund.approved_at, v_refund.succeeded_at,
      v_refund.latest_failure_code, true;
    RETURN;
  END IF;

  SELECT COALESCE(sum(refunds.amount), 0) INTO v_pending_amount
    FROM public.payment_refunds AS refunds
   WHERE refunds.payment_id = p_payment_id
     AND refunds.status <> 'succeeded';
  IF v_payment.refunded_amount + v_pending_amount + p_amount >
       v_payment.successful_amount THEN
    RAISE EXCEPTION 'Refund amount exceeds the unreserved refundable balance'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.payment_refunds (
    id, organization_id, branch_id, order_id, payment_id, amount,
    currency_code, refund_method, status, request_idempotency_key,
    requested_by_actor_id, requested_at, created_at, updated_at
  ) VALUES (
    p_refund_id, p_organization_id, p_branch_id, p_order_id, p_payment_id,
    p_amount, p_currency_code, p_refund_method, 'requested',
    p_idempotency_key, p_actor_id, p_now, p_now, p_now
  ) RETURNING * INTO STRICT v_refund;
  v_after_state := jsonb_build_object(
    'amount', v_refund.amount,
    'currency_code', v_refund.currency_code,
    'latest_failure_code', NULL,
    'refund_method', v_refund.refund_method,
    'status', v_refund.status
  )::text;
  PERFORM public.payment_append_refund_audit(
    'refund_requested', p_organization_id, p_branch_id, p_order_id,
    p_payment_id, p_refund_id, p_amount, p_currency_code, p_refund_method,
    NULL::uuid, NULL::varchar, NULL::varchar, NULL::varchar,
    p_actor_id, p_session_id, p_correlation_id, p_capability, p_authority_kind,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_idempotency_key, 'null', v_after_state, p_now
  );
  RETURN QUERY SELECT
    v_refund.id, v_refund.organization_id, v_refund.branch_id,
    v_refund.order_id, v_refund.payment_id, v_refund.amount,
    v_refund.currency_code, v_refund.refund_method, v_refund.status,
    v_refund.requested_by_actor_id, v_refund.requested_at,
    v_refund.approved_at, v_refund.succeeded_at,
    v_refund.latest_failure_code, false;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact refundable Payment is required' USING ERRCODE = '42501';
END;
$$;


--
-- Name: payment_review_authority_is_current(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_review_authority_is_current(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_role public.role_assignments%ROWTYPE;
BEGIN
  IF p_correlation_id IS NULL
     OR p_capability <> 'pos.payments.review.read'
     OR p_authority_kind NOT IN ('owner', 'branch_manager')
     OR p_authorized_at > v_now
     OR p_authorized_at < v_now - interval '5 minutes' THEN
    RETURN false;
  END IF;

  PERFORM 1
    FROM public.authentication_sessions AS sessions
    JOIN public.users AS users ON users.id = sessions.user_id
   WHERE sessions.id = p_session_id
     AND sessions.user_id = p_actor_id
     AND sessions.secret_verifier_digest = encode(
       sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
     )
     AND sessions.revoked_at IS NULL
     AND v_now < sessions.idle_expires_at
     AND v_now < sessions.absolute_expires_at
     AND users.organization_id = p_organization_id
     AND users.status = 'active'
   FOR SHARE OF sessions, users;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  SELECT roles.* INTO STRICT v_role
    FROM public.role_assignments AS roles
   WHERE roles.id = p_role_assignment_reference
     AND roles.user_id = p_actor_id
     AND roles.organization_id = p_organization_id
     AND roles.role_code = p_authority_kind
     AND roles.effective_from <= v_now
     AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
     AND (roles.terminated_at IS NULL OR roles.terminated_at > v_now)
   FOR SHARE;
  IF (p_authority_kind = 'owner' AND
        (v_role.brand_id IS NOT NULL OR v_role.branch_id IS NOT NULL))
     OR (p_authority_kind = 'branch_manager' AND
        v_role.branch_id IS DISTINCT FROM p_branch_id) THEN
    RETURN false;
  END IF;

  PERFORM 1 FROM public.session_mfa_assurances AS assurances
   WHERE assurances.id = p_assurance_reference
     AND assurances.session_id = p_session_id
     AND assurances.user_id = p_actor_id
     AND assurances.organization_id = p_organization_id
     AND assurances.action_code IN ('identity.session.mfa', p_capability)
     AND assurances.branch_id IS NOT DISTINCT FROM
       CASE WHEN p_authority_kind = 'owner' THEN NULL ELSE p_branch_id END
     AND assurances.verified_at <= v_now
     AND assurances.expires_at > v_now
     AND assurances.invalidated_at IS NULL
   FOR SHARE;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF p_authority_kind = 'owner' THEN
    RETURN p_employee_reference IS NULL;
  END IF;
  PERFORM 1
    FROM public.user_employee_links AS links
    JOIN public.employees AS employees
      ON employees.id = links.employee_id
     AND employees.organization_id = links.organization_id
    JOIN public.employee_branch_assignments AS assignments
      ON assignments.employee_id = employees.id
     AND assignments.organization_id = employees.organization_id
   WHERE links.user_id = p_actor_id
     AND links.employee_id = p_employee_reference
     AND links.organization_id = p_organization_id
     AND links.effective_from <= v_now
     AND (links.effective_until IS NULL OR links.effective_until > v_now)
     AND (links.terminated_at IS NULL OR links.terminated_at > v_now)
     AND assignments.branch_id = p_branch_id
     AND assignments.effective_from <= v_now
     AND (assignments.effective_until IS NULL OR assignments.effective_until > v_now)
     AND (assignments.terminated_at IS NULL OR assignments.terminated_at > v_now)
   FOR SHARE OF links, employees, assignments;
  RETURN FOUND;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RETURN false;
END;
$$;


--
-- Name: payments_protect_bank_beneficiary_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payments_protect_bank_beneficiary_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP IN ('DELETE', 'TRUNCATE') THEN
    RAISE EXCEPTION USING ERRCODE = 'PBC01',
      MESSAGE = 'bank beneficiary configuration history is immutable';
  END IF;
  IF ROW(NEW.id, NEW.brand_id, NEW.organization_id, NEW.branch_id, NEW.version,
         NEW.bank_name, NEW.account_holder, NEW.account_number_ciphertext,
         NEW.account_number_digest, NEW.account_number_last4,
         NEW.qr_payload_ciphertext, NEW.qr_payload_digest, NEW.configuration_digest,
         NEW.effective_from, NEW.supersedes_configuration_id,
         NEW.configured_by_owner_membership_id, NEW.created_at)
     IS DISTINCT FROM
     ROW(OLD.id, OLD.brand_id, OLD.organization_id, OLD.branch_id, OLD.version,
         OLD.bank_name, OLD.account_holder, OLD.account_number_ciphertext,
         OLD.account_number_digest, OLD.account_number_last4,
         OLD.qr_payload_ciphertext, OLD.qr_payload_digest, OLD.configuration_digest,
         OLD.effective_from, OLD.supersedes_configuration_id,
         OLD.configured_by_owner_membership_id, OLD.created_at) THEN
    RAISE EXCEPTION USING ERRCODE = 'PBC02',
      MESSAGE = 'invalid bank beneficiary configuration transition: immutable fields changed';
  END IF;
  IF OLD.status <> 'active' OR NEW.status <> 'revoked' THEN
    RAISE EXCEPTION USING ERRCODE = 'PBC02',
      MESSAGE = 'invalid bank beneficiary configuration transition: status';
  END IF;
  IF OLD.revoked_at IS NOT NULL OR NEW.revoked_at IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'PBC02',
      MESSAGE = 'invalid bank beneficiary configuration transition: revocation time';
  END IF;
  IF OLD.revoked_by_owner_membership_id IS NOT NULL OR
     NEW.revoked_by_owner_membership_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'PBC02',
      MESSAGE = 'invalid bank beneficiary configuration transition: revoking owner';
  END IF;
  IF NEW.updated_at < OLD.updated_at THEN
    RAISE EXCEPTION USING ERRCODE = 'PBC02',
      MESSAGE = 'invalid bank beneficiary configuration transition: timestamp regression';
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: platform_protect_brand_owner_membership(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.platform_protect_brand_owner_membership() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  v_other_active integer;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Brand Owner Membership history cannot be deleted';
  END IF;

  IF to_jsonb(NEW) - ARRAY['status', 'effective_from', 'ended_at', 'end_reason',
    'suspension_proposal_id', 'suspended_at', 'transition_actor_type', 'transition_actor_id',
    'lock_version', 'updated_at']
    IS DISTINCT FROM
    to_jsonb(OLD) - ARRAY['status', 'effective_from', 'ended_at', 'end_reason',
    'suspension_proposal_id', 'suspended_at', 'transition_actor_type', 'transition_actor_id',
    'lock_version', 'updated_at'] THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Brand Owner Membership identity and history are immutable';
  END IF;

  IF OLD.status IN ('departed', 'revoked')
    OR (OLD.status = 'invited' AND NEW.status NOT IN ('active', 'revoked'))
    OR (OLD.status = 'active' AND NEW.status NOT IN ('suspended', 'departed', 'revoked'))
    OR (OLD.status = 'suspended' AND NEW.status NOT IN ('active', 'revoked')) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Invalid Brand Owner Membership lifecycle transition';
  END IF;

  IF OLD.status = 'active' AND NEW.status <> 'active' THEN
    PERFORM 1 FROM public.brands WHERE id = OLD.brand_id FOR UPDATE;
    SELECT COUNT(*) INTO v_other_active FROM public.brand_owner_memberships
    WHERE brand_id = OLD.brand_id AND id <> OLD.id AND status = 'active';
    IF v_other_active = 0 THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'A Brand must retain a final active Owner';
    END IF;
  END IF;

  IF NEW.lock_version <> OLD.lock_version + 1 OR NEW.updated_at <= OLD.updated_at THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Brand Owner Membership transition must advance version and time';
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: platform_protect_immutable_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.platform_protect_immutable_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION USING
    ERRCODE = 'P0001',
    MESSAGE = TG_TABLE_NAME || ' is append-only';
END
$$;


--
-- Name: platform_protect_owner_governance_policy(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.platform_protect_owner_governance_policy() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance policy history cannot be deleted';
  END IF;
  IF to_jsonb(NEW) - ARRAY['status', 'retired_at', 'updated_at']
    IS DISTINCT FROM to_jsonb(OLD) - ARRAY['status', 'retired_at', 'updated_at'] THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance policy rules are immutable';
  END IF;
  IF OLD.status = 'retired' OR (OLD.status = 'approved' AND NEW.status <> 'retired') THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Invalid Owner governance policy transition';
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: platform_protect_owner_governance_proposal(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.platform_protect_owner_governance_proposal() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance proposal history cannot be deleted';
  END IF;
  IF to_jsonb(NEW) - ARRAY['status', 'resolved_at', 'execution_due_at', 'review_expires_at',
    'executed_at', 'revalidation_result', 'notification_ids', 'cancellation_reason',
    'lock_version', 'updated_at']
    IS DISTINCT FROM
    to_jsonb(OLD) - ARRAY['status', 'resolved_at', 'execution_due_at', 'review_expires_at',
    'executed_at', 'revalidation_result', 'notification_ids', 'cancellation_reason',
    'lock_version', 'updated_at'] THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance proposal snapshot is immutable';
  END IF;
  IF NEW.status <> OLD.status AND NOT (
    (OLD.status = 'pending' AND NEW.status IN ('awaiting_root', 'scheduled', 'under_review',
      'executed', 'approved', 'rejected', 'expired', 'cancelled', 'superseded')) OR
    (OLD.status = 'awaiting_root' AND NEW.status IN ('scheduled', 'under_review', 'executed',
      'approved', 'rejected', 'expired', 'cancelled', 'superseded')) OR
    (OLD.status = 'scheduled' AND NEW.status IN ('executed', 'approved', 'expired',
      'cancelled', 'superseded')) OR
    (OLD.status = 'under_review' AND NEW.status IN ('executed', 'expired', 'rejected', 'superseded'))
  ) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Invalid Owner governance proposal transition';
  END IF;
  IF NEW.lock_version <> OLD.lock_version + 1 OR NEW.updated_at <= OLD.updated_at THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance proposal update must advance version and time';
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: platform_validate_brand_anchor(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.platform_validate_brand_anchor() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  v_brand_id uuid;
  v_organization_id uuid;
BEGIN
  IF TG_TABLE_NAME = 'brands' THEN
    v_brand_id := NEW.id;
    v_organization_id := NEW.organization_id;
  ELSE
    SELECT brands.id, brands.organization_id
    INTO v_brand_id, v_organization_id
    FROM public.brands
    WHERE brands.organization_id = NEW.id;
    IF NOT FOUND THEN
      RETURN NEW;
    END IF;
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.organizations
    WHERE organizations.id = v_organization_id
      AND organizations.brand_id = v_brand_id
  ) THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = 'Brand compatibility anchor must be an Organization belonging to that Brand';
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: platform_validate_owner_decision(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.platform_validate_owner_decision() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  v_target_identity uuid;
  v_decider_identity uuid;
  v_brand_id uuid;
  v_decider_brand uuid;
  v_decider_status text;
  v_proposal_status text;
  v_root_required boolean;
  v_eligible jsonb;
BEGIN
  SELECT target_owner_identity_id, brand_id, status,
    root_countersign_required, eligible_membership_ids
  INTO v_target_identity, v_brand_id, v_proposal_status,
    v_root_required, v_eligible
  FROM public.owner_membership_proposals
  WHERE id = NEW.proposal_id;

  IF NEW.decider_type = 'brand_owner' THEN
    IF NEW.decider_membership_id IS NULL
      OR NEW.assurance_level <> 'owner_session'
      OR v_proposal_status NOT IN ('pending', 'awaiting_root', 'under_review')
      OR NOT (v_eligible ? NEW.decider_membership_id::text) THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Owner decision lacks eligible proposal evidence';
    END IF;

    SELECT owner_identity_id, brand_id, status
    INTO v_decider_identity, v_decider_brand, v_decider_status
    FROM public.brand_owner_memberships
    WHERE id = NEW.decider_membership_id;

    IF v_decider_identity = v_target_identity
      OR v_decider_brand <> v_brand_id
      OR v_decider_status <> 'active'
      OR NEW.decider_id <> v_decider_identity THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Owner decision scope or self-approval is invalid';
    END IF;
  ELSIF NEW.decider_membership_id IS NOT NULL
    OR NEW.assurance_level <> 'root_step_up'
    OR NOT v_root_required
    OR v_proposal_status <> 'awaiting_root' THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Root countersign scope or assurance is invalid';
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: preparation_append_intake_audit(uuid, uuid, uuid, uuid, character varying, character varying, character varying, character varying, smallint, timestamp with time zone, character varying, smallint, uuid, uuid, uuid, character varying, uuid, character varying, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_append_intake_audit(p_context_id uuid, p_event_id uuid, p_organization_id uuid, p_registration_id uuid, p_registration_failure_class character varying, p_producer_key character varying, p_stable_attempt_key character varying, p_event_type character varying, p_event_version smallint, p_occurred_at timestamp with time zone, p_system_producer_key character varying, p_system_producer_version smallint, p_system_invocation_id uuid, p_correlation_id uuid, p_causation_id uuid, p_target_type character varying, p_target_id uuid, p_outcome character varying, p_metadata jsonb) RETURNS TABLE(event_id uuid, recorded_at timestamp with time zone, disposition character varying)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_context public.preparation_transition_contexts%ROWTYPE;
  v_ticket public.preparation_tickets%ROWTYPE;
  v_appended_event_id uuid;
  v_recorded_at timestamptz;
  v_disposition varchar;
BEGIN
  SELECT * INTO STRICT v_context FROM public.preparation_transition_contexts
   WHERE id = p_context_id
     AND backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND context_kind = 'intake'
     AND completed_at IS NULL;
  SELECT * INTO STRICT v_ticket FROM public.preparation_tickets
   WHERE preparation_dispatch_id = v_context.preparation_dispatch_id;
  IF p_organization_id IS DISTINCT FROM v_ticket.organization_id
     OR p_registration_id IS DISTINCT FROM 'c5000000-0000-4000-8000-000000000201'::uuid
     OR p_registration_failure_class IS DISTINCT FROM 'security_critical'
     OR p_producer_key IS DISTINCT FROM 'preparation.dispatch_consumer'
     OR p_stable_attempt_key IS DISTINCT FROM
        'preparation/ticket_created/' || v_context.preparation_dispatch_id::text
     OR p_event_type IS DISTINCT FROM 'preparation.ticket.created'
     OR p_event_version IS DISTINCT FROM 1
     OR p_system_producer_key IS DISTINCT FROM 'preparation.dispatch_consumer'
     OR p_system_producer_version IS DISTINCT FROM 1
     OR p_system_invocation_id IS DISTINCT FROM v_context.outbox_event_id
     OR p_correlation_id IS DISTINCT FROM v_context.preparation_dispatch_id
     OR p_causation_id IS DISTINCT FROM v_context.outbox_event_id
     OR p_target_type IS DISTINCT FROM 'preparation.ticket'
     OR p_target_id IS DISTINCT FROM v_ticket.id
     OR p_outcome IS DISTINCT FROM 'succeeded'
     OR p_metadata->>'operation' IS DISTINCT FROM 'ticket_create'
     OR p_metadata->>'branch_reference' IS DISTINCT FROM v_ticket.branch_id::text
     OR p_metadata->>'dispatch_reference' IS DISTINCT FROM
        v_context.preparation_dispatch_id::text
     OR p_metadata->>'outbox_event_reference' IS DISTINCT FROM
        v_context.outbox_event_id::text
     OR p_metadata->>'order_reference' IS DISTINCT FROM v_ticket.order_id::text
     OR p_metadata->>'source_snapshot_fingerprint' IS DISTINCT FROM
        v_context.source_snapshot_fingerprint THEN
    RAISE EXCEPTION 'Preparation intake Audit append is outside its transition context'
      USING ERRCODE = '42501';
  END IF;
  SELECT appended.event_id, appended.recorded_at, appended.disposition
    INTO STRICT v_appended_event_id, v_recorded_at, v_disposition
    FROM public.audit_evidence_append_system_organization_event(
      p_event_id, p_organization_id, p_registration_id,
      p_registration_failure_class, p_producer_key, p_stable_attempt_key,
      p_event_type, p_event_version, p_occurred_at, p_system_producer_key,
      p_system_producer_version, p_system_invocation_id, p_correlation_id,
      p_causation_id, p_target_type, p_target_id, p_outcome, p_metadata
    ) AS appended;
  IF v_appended_event_id IS DISTINCT FROM p_event_id
     OR v_disposition IS DISTINCT FROM 'inserted_in_current_transaction' THEN
    RAISE EXCEPTION 'Preparation intake Audit must be inserted in its transition transaction'
      USING ERRCODE = '42501';
  END IF;
  UPDATE public.preparation_transition_contexts
     SET audit_event_id = v_appended_event_id
   WHERE id = v_context.id AND audit_event_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Preparation intake Audit context is already bound'
      USING ERRCODE = '42501';
  END IF;
  RETURN QUERY SELECT v_appended_event_id, v_recorded_at, v_disposition;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact Preparation intake Audit context is required'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: preparation_bind_intake_snapshot(uuid, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_bind_intake_snapshot(p_context_id uuid, p_source_snapshot_fingerprint character varying) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
BEGIN
  UPDATE public.preparation_transition_contexts
     SET source_snapshot_fingerprint = p_source_snapshot_fingerprint
   WHERE id = p_context_id
     AND backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND context_kind = 'intake'
     AND source_snapshot_fingerprint IS NULL
     AND p_source_snapshot_fingerprint ~ '^[0-9a-f]{64}$';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Preparation intake snapshot context is invalid' USING ERRCODE = '42501';
  END IF;
  RETURN TRUE;
END;
$_$;


--
-- Name: preparation_claim_dispatch_delivery(uuid, uuid, uuid, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_claim_dispatch_delivery(p_outbox_event_id uuid, p_system_invocation_id uuid, p_lease_token uuid, p_lease_owner character varying) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_event public.outbox_events%ROWTYPE;
  v_latest public.preparation_dispatch_attempts%ROWTYPE;
  v_now timestamptz;
  v_number integer;
  v_attempt_id uuid := public.gen_random_uuid();
BEGIN
  IF p_system_invocation_id IS DISTINCT FROM p_outbox_event_id
     OR p_lease_token IS NULL
     OR p_lease_owner IS NULL
     OR char_length(btrim(p_lease_owner)) NOT BETWEEN 1 AND 200 THEN
    RAISE EXCEPTION 'preparation_dispatch_candidate_claim_invalid' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_event
    FROM public.outbox_events
   WHERE id = p_outbox_event_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'preparation_dispatch_candidate_event_missing' USING ERRCODE = '23514';
  END IF;
  v_now := clock_timestamp();
  IF v_event.event_type <> 'preparation.dispatch_requested'
     OR v_event.aggregate_type <> 'PreparationDispatch'
     OR v_event.status <> 'pending'
     OR v_event.available_at > v_now THEN
    RAISE EXCEPTION 'preparation_dispatch_candidate_event_inconsistent' USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.preparation_dispatch_quarantines
     WHERE outbox_event_id = v_event.id
  ) THEN
    RETURN NULL;
  END IF;

  PERFORM 1 FROM public.preparation_dispatches
   WHERE id = v_event.aggregate_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'preparation_dispatch_candidate_dispatch_missing' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO v_latest
    FROM public.preparation_dispatch_attempts
   WHERE outbox_event_id = v_event.id
   ORDER BY attempt_number DESC
   LIMIT 1
   FOR UPDATE;
  v_now := clock_timestamp();
  IF FOUND AND v_latest.status = 'started' THEN
    IF v_latest.lease_expires_at > v_now THEN
      RETURN NULL;
    END IF;
    UPDATE public.preparation_dispatch_attempts
       SET status = 'failed', completed_at = v_now,
           failure_classification = 'transient', error_code = 'worker_lease_expired',
           failure_reference = public.gen_random_uuid(), updated_at = v_now
     WHERE id = v_latest.id;
  END IF;
  IF FOUND AND v_latest.status = 'failed'
     AND v_latest.failure_classification <> 'transient' THEN
    RETURN NULL;
  END IF;
  IF FOUND AND v_latest.status = 'succeeded' THEN
    RETURN NULL;
  END IF;

  SELECT count(*)::integer + 1 INTO v_number
    FROM public.preparation_dispatch_attempts
   WHERE outbox_event_id = v_event.id;
  IF v_number > 8 THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.preparation_dispatch_attempts (
    id, preparation_dispatch_id, outbox_event_id, attempt_number, status,
    idempotency_key, actor_type, actor_id, system_invocation_id,
    lease_token, lease_owner, lease_expires_at, heartbeat_at,
    started_at, created_at, updated_at
  ) VALUES (
    v_attempt_id, v_event.aggregate_id, v_event.id, v_number, 'started',
    'delivery/' || v_event.id::text || '/' || v_number::text,
    'system', NULL, p_system_invocation_id,
    p_lease_token, btrim(p_lease_owner), v_now + interval '2 minutes', v_now,
    v_now, v_now, v_now
  );
  RETURN v_attempt_id;
END;
$$;


--
-- Name: preparation_complete_execution_transition(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_complete_execution_transition(p_context_id uuid, p_audit_event_id uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_context public.preparation_transition_contexts%ROWTYPE;
  v_receipt public.preparation_execution_receipts%ROWTYPE;
BEGIN
  SELECT * INTO STRICT v_context FROM public.preparation_transition_contexts
   WHERE id = p_context_id
     AND backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND context_kind = 'execution'
     AND completed_at IS NULL
   FOR UPDATE;
  SELECT * INTO STRICT v_receipt FROM public.preparation_execution_receipts
   WHERE preparation_ticket_id = v_context.preparation_ticket_id
     AND operation_type = v_context.operation_type
     AND idempotency_key = v_context.idempotency_key;
  IF v_receipt.preparation_item_id IS DISTINCT FROM v_context.preparation_item_id
     OR v_receipt.organization_id IS DISTINCT FROM v_context.organization_id
     OR v_receipt.branch_id IS DISTINCT FROM v_context.branch_id
     OR v_receipt.actor_id IS DISTINCT FROM v_context.actor_id
     OR v_receipt.request_fingerprint IS DISTINCT FROM v_context.request_fingerprint
     OR v_receipt.xmin::text::bigint <> mod(v_context.transaction_id, 4294967296)
     OR NOT EXISTS (
       SELECT 1 FROM public.preparation_tickets AS tickets
        WHERE tickets.id = v_context.preparation_ticket_id
          AND tickets.lock_version = v_receipt.result_ticket_version
          AND tickets.xmin::text::bigint = mod(v_context.transaction_id, 4294967296)
     )
     OR NOT public.audit_evidence_preparation_human_receipt_matches(
       p_audit_event_id, v_context.organization_id, v_context.actor_id,
       v_context.session_id, v_context.correlation_id, v_context.branch_id,
       v_context.preparation_ticket_id, v_context.preparation_item_id,
       v_context.operation_type, v_context.capability, v_context.authority_kind,
       v_context.role_assignment_reference, v_context.employee_reference,
       v_context.assurance_reference, v_context.idempotency_key,
       v_context.before_state, v_receipt.result_snapshot, v_context.transaction_id
     ) THEN
    RAISE EXCEPTION 'Exact Preparation execution receipt and Audit evidence are required'
      USING ERRCODE = '42501';
  END IF;
  UPDATE public.preparation_transition_contexts
     SET audit_event_id = p_audit_event_id, completed_at = statement_timestamp()
   WHERE id = v_context.id;
  RETURN TRUE;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'Exact Preparation execution evidence is required' USING ERRCODE = '42501';
END;
$$;


--
-- Name: preparation_complete_intake_transition(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_complete_intake_transition(p_context_id uuid, p_audit_event_id uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_context public.preparation_transition_contexts%ROWTYPE;
  v_ticket public.preparation_tickets%ROWTYPE;
  v_audit_id uuid;
BEGIN
  SELECT * INTO STRICT v_context FROM public.preparation_transition_contexts
   WHERE id = p_context_id
     AND backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND context_kind = 'intake'
     AND completed_at IS NULL
   FOR UPDATE;
  IF v_context.source_snapshot_fingerprint IS NULL THEN
    RAISE EXCEPTION 'Preparation intake snapshot fingerprint is required' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO STRICT v_ticket FROM public.preparation_tickets
   WHERE preparation_dispatch_id = v_context.preparation_dispatch_id;
  IF v_ticket.source_snapshot_fingerprint IS DISTINCT FROM v_context.source_snapshot_fingerprint
     OR NOT EXISTS (
       SELECT 1 FROM public.preparation_dispatches AS dispatches
        WHERE dispatches.id = v_context.preparation_dispatch_id
          AND dispatches.order_id = v_ticket.order_id
          AND dispatches.branch_id = v_ticket.branch_id
          AND dispatches.status = 'dispatched'
     )
     OR NOT EXISTS (
       SELECT 1 FROM public.outbox_events AS events
        WHERE events.id = v_context.outbox_event_id
          AND events.aggregate_id = v_context.preparation_dispatch_id
          AND events.status = 'published'
     )
     OR NOT EXISTS (
       SELECT 1 FROM public.preparation_dispatch_attempts AS attempts
        WHERE attempts.id = v_context.dispatch_attempt_id
          AND attempts.lease_token = v_context.lease_token
          AND attempts.status = 'succeeded'
     )
     OR (SELECT count(*) FROM public.preparation_items AS items
          WHERE items.preparation_ticket_id = v_ticket.id) <>
        (SELECT count(*) FROM public.order_items AS source
          WHERE source.order_id = v_ticket.order_id AND source.confirmed_at IS NOT NULL)
     OR EXISTS (
       SELECT 1 FROM public.order_items AS source
        WHERE source.order_id = v_ticket.order_id AND source.confirmed_at IS NOT NULL
          AND NOT EXISTS (
            SELECT 1 FROM public.preparation_items AS items
             WHERE items.preparation_ticket_id = v_ticket.id
               AND items.source_order_item_id = source.id
               AND items.order_id = source.order_id
               AND items.product_id = source.product_id
               AND items.product_name_snapshot = source.product_name_snapshot
               AND items.variant_id = source.variant_id
               AND items.variant_name_snapshot = source.variant_name_snapshot
               AND items.modifier_snapshot = source.modifier_snapshot
               AND items.source_confirmed_at IS NOT DISTINCT FROM source.confirmed_at
               AND items.source_price_version_id = source.price_version_id
               AND items.source_publication_decision_reference = source.publication_decision_reference
               AND items.source_quote_evidence_fingerprint = source.quote_evidence_fingerprint
               AND items.quantity = source.quantity
               AND items.note IS NOT DISTINCT FROM source.note
          )
     ) THEN
    RAISE EXCEPTION 'Exact Preparation intake result is required' USING ERRCODE = '42501';
  END IF;

  IF v_context.ticket_existed_at_open THEN
    IF p_audit_event_id IS NOT NULL THEN
      RAISE EXCEPTION 'Preparation intake replay must not append Audit evidence'
        USING ERRCODE = '42501';
    END IF;
    SELECT public.audit_evidence_find_preparation_system_receipt(
      v_ticket.organization_id, v_ticket.id, v_context.preparation_dispatch_id,
      v_context.outbox_event_id, v_context.source_snapshot_fingerprint
    ) INTO STRICT v_audit_id;
    IF v_audit_id IS NULL THEN
      RAISE EXCEPTION 'Canonical Preparation intake Audit evidence is missing'
        USING ERRCODE = '42501';
    END IF;
    IF NOT public.audit_evidence_preparation_system_receipt_matches(
      v_audit_id, v_ticket.organization_id, v_ticket.id,
      v_context.preparation_dispatch_id, v_context.outbox_event_id,
      v_context.source_snapshot_fingerprint, v_context.transaction_id, false
    ) THEN
      RAISE EXCEPTION 'Canonical Preparation intake Audit evidence is missing'
        USING ERRCODE = '42501';
    END IF;
  ELSIF p_audit_event_id IS NULL
    OR v_context.audit_event_id IS DISTINCT FROM p_audit_event_id
    OR NOT public.audit_evidence_preparation_system_receipt_matches(
    p_audit_event_id, v_ticket.organization_id, v_ticket.id,
    v_context.preparation_dispatch_id, v_context.outbox_event_id,
    v_context.source_snapshot_fingerprint, v_context.transaction_id, false
  ) THEN
    RAISE EXCEPTION 'Current-transaction Preparation intake Audit evidence is required'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.preparation_transition_contexts
     SET preparation_ticket_id = v_ticket.id,
         organization_id = v_ticket.organization_id,
         branch_id = v_ticket.branch_id,
         audit_event_id = COALESCE(p_audit_event_id, v_audit_id),
         completed_at = statement_timestamp()
   WHERE id = v_context.id;
  RETURN TRUE;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'Exact Preparation intake evidence is required' USING ERRCODE = '42501';
END;
$$;


--
-- Name: preparation_create_settlement_handoff(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_create_settlement_handoff(p_dispatch_id uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_context public.preparation_settlement_contexts%ROWTYPE;
  v_existing public.preparation_dispatches%ROWTYPE;
  v_outbox_event_id uuid;
BEGIN
  IF p_dispatch_id IS NULL THEN
    RAISE EXCEPTION 'Preparation Dispatch identity is required' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO STRICT v_context
    FROM public.preparation_settlement_contexts AS contexts
   WHERE contexts.backend_pid = pg_backend_pid()
     AND contexts.transaction_id = txid_current()
     AND contexts.completed_at IS NULL
   FOR UPDATE;

  SELECT * INTO v_existing
    FROM public.preparation_dispatches AS dispatches
   WHERE dispatches.order_id = v_context.order_id
   FOR UPDATE;
  IF FOUND THEN
    IF v_existing.payment_id IS DISTINCT FROM v_context.payment_id
       OR v_existing.branch_id IS DISTINCT FROM v_context.branch_id
       OR v_existing.idempotency_key IS DISTINCT FROM
          'payment-settlement:' || v_context.payment_id::text
       OR NOT EXISTS (
         SELECT 1 FROM public.outbox_events AS events
          WHERE events.event_type = 'preparation.dispatch_requested'
            AND events.aggregate_type = 'PreparationDispatch'
            AND events.aggregate_id = v_existing.id
            AND events.event_key = 'preparation.dispatch_requested:' || v_existing.id::text
            AND events.payload = jsonb_build_object(
              'order_id', v_context.order_id::text,
              'payment_id', v_context.payment_id::text,
              'branch_id', v_context.branch_id::text
            )
       ) THEN
      RAISE EXCEPTION 'Existing Preparation settlement handoff is inconsistent'
        USING ERRCODE = '23514';
    END IF;
    RETURN v_existing.id;
  END IF;

  v_outbox_event_id := public.gen_random_uuid();
  UPDATE public.preparation_settlement_contexts
     SET preparation_dispatch_id = p_dispatch_id,
         outbox_event_id = v_outbox_event_id
   WHERE id = v_context.id;

  INSERT INTO public.preparation_dispatches (
    id, order_id, payment_id, branch_id, status, idempotency_key,
    requested_at, lock_version, created_at, updated_at
  ) VALUES (
    p_dispatch_id, v_context.order_id, v_context.payment_id, v_context.branch_id,
    'pending', 'payment-settlement:' || v_context.payment_id::text,
    v_context.settled_at, 0, v_context.settled_at, v_context.settled_at
  );
  INSERT INTO public.outbox_events (
    id, event_key, event_type, aggregate_type, aggregate_id, payload,
    status, delivery_attempts, occurred_at, available_at, created_at, updated_at
  ) VALUES (
    v_outbox_event_id, 'preparation.dispatch_requested:' || p_dispatch_id::text,
    'preparation.dispatch_requested', 'PreparationDispatch', p_dispatch_id,
    jsonb_build_object(
      'order_id', v_context.order_id::text,
      'payment_id', v_context.payment_id::text,
      'branch_id', v_context.branch_id::text
    ),
    'pending', 0, v_context.settled_at, v_context.settled_at,
    v_context.settled_at, v_context.settled_at
  );
  UPDATE public.preparation_settlement_contexts
     SET completed_at = statement_timestamp()
   WHERE id = v_context.id;
  RETURN p_dispatch_id;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact current-transaction settlement context is required'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: preparation_dispatch_attempt_snapshot(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_dispatch_attempt_snapshot(p_attempt_id uuid, p_lease_token uuid) RETURNS TABLE(attempt_id uuid, preparation_dispatch_id uuid, outbox_event_id uuid, attempt_number integer, idempotency_key character varying, system_invocation_id uuid, attempt_status character varying, started_at timestamp with time zone, completed_at timestamp with time zone, failure_classification character varying, error_code character varying, failure_reference uuid, lease_expires_at timestamp without time zone, heartbeat_at timestamp without time zone)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  RETURN QUERY
  SELECT attempts.id,
         attempts.preparation_dispatch_id,
         attempts.outbox_event_id,
         attempts.attempt_number,
         attempts.idempotency_key,
         attempts.system_invocation_id,
         attempts.status,
         attempts.started_at,
         attempts.completed_at,
         attempts.failure_classification,
         attempts.error_code,
         attempts.failure_reference,
         attempts.lease_expires_at,
         attempts.heartbeat_at
    FROM public.preparation_dispatch_attempts AS attempts
   WHERE attempts.id = p_attempt_id
     AND attempts.status = 'started'
     AND attempts.lease_token = p_lease_token
     AND attempts.lease_expires_at > clock_timestamp();
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Preparation dispatch lease is inactive' USING ERRCODE = '42501';
  END IF;
END;
$$;


--
-- Name: preparation_fail_dispatch_delivery(uuid, uuid, character varying, character varying, uuid, character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_fail_dispatch_delivery(p_attempt_id uuid, p_lease_token uuid, p_classification character varying, p_error_code character varying, p_failure_reference uuid, p_source_snapshot_fingerprint character varying) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_context_id uuid;
  v_attempt public.preparation_dispatch_attempts%ROWTYPE;
  v_event public.outbox_events%ROWTYPE;
  v_dispatch public.preparation_dispatches%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_now timestamptz;
  v_retry_at timestamptz;
  v_error_code varchar := btrim(p_error_code);
  v_supported boolean := false;
  v_source_fingerprint varchar;
  v_facts jsonb;
  v_ticket_facts jsonb;
BEGIN
  SELECT * INTO STRICT v_attempt
    FROM public.preparation_dispatch_attempts
   WHERE id = p_attempt_id
   FOR UPDATE;
  SELECT * INTO STRICT v_event
    FROM public.outbox_events
   WHERE id = v_attempt.outbox_event_id
   FOR UPDATE;
  SELECT * INTO v_dispatch
    FROM public.preparation_dispatches
   WHERE id = v_attempt.preparation_dispatch_id
   FOR SHARE;
  IF FOUND THEN
    SELECT * INTO v_order
      FROM public.orders
     WHERE id = v_dispatch.order_id
     FOR SHARE;
  END IF;

  v_now := clock_timestamp();
  IF v_attempt.status <> 'started'
     OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
     OR v_attempt.lease_expires_at <= v_now
     OR v_attempt.attempt_number NOT BETWEEN 1 AND 8
     OR p_failure_reference IS NULL
     OR p_classification IS NULL
     OR p_error_code IS NULL
     OR (
       p_source_snapshot_fingerprint IS NOT NULL
       AND p_source_snapshot_fingerprint !~ '^[0-9a-f]{64}$'
     )
     OR char_length(v_error_code) NOT BETWEEN 1 AND 120 THEN
    RAISE EXCEPTION 'preparation_dispatch_lease_inactive' USING ERRCODE = '42501';
  END IF;

  IF p_classification = 'transient' AND v_error_code IN (
    'order_snapshot_unavailable', 'intake_dependency_unavailable',
    'transaction_integrity_failure'
  ) THEN
    v_supported := true;
  ELSIF p_classification = 'permanent' AND v_error_code = 'dispatch_missing' THEN
    v_supported := v_dispatch.id IS NULL;
  ELSIF p_classification = 'unsupported' AND v_error_code = 'order_snapshot_unsupported' THEN
    v_supported := v_order.id IS NOT NULL AND (
      v_order.commercial_schema_version <> 2 OR NOT EXISTS (
        SELECT 1 FROM public.order_items WHERE order_id = v_order.id
      )
    );
  ELSIF p_classification = 'evidence_integrity' THEN
    v_supported := CASE v_error_code
      WHEN 'attempt_identity_inconsistent' THEN
        v_attempt.outbox_event_id IS DISTINCT FROM v_attempt.system_invocation_id
        OR v_attempt.preparation_dispatch_id IS DISTINCT FROM v_event.aggregate_id
      WHEN 'outbox_event_inconsistent' THEN
        v_event.event_type <> 'preparation.dispatch_requested'
        OR v_event.aggregate_type <> 'PreparationDispatch'
        OR v_event.status NOT IN ('pending', 'published')
      WHEN 'outbox_payload_inconsistent' THEN
        v_dispatch.id IS NULL OR v_event.payload IS DISTINCT FROM jsonb_build_object(
          'order_id', v_dispatch.order_id::text,
          'payment_id', v_dispatch.payment_id::text,
          'branch_id', v_dispatch.branch_id::text
        )
      WHEN 'order_snapshot_missing' THEN v_order.id IS NULL
      WHEN 'order_snapshot_scope_inconsistent' THEN
        v_order.id IS NOT NULL AND v_order.branch_id IS DISTINCT FROM v_dispatch.branch_id
      WHEN 'order_snapshot_inconsistent' THEN
        v_order.id IS NOT NULL AND (
          v_order.status <> 'confirmed' OR v_order.confirmed_at IS NULL
          OR v_order.order_number IS NULL OR btrim(v_order.order_number) = ''
        )
      WHEN 'dispatch_not_pending' THEN
        v_dispatch.id IS NOT NULL AND v_dispatch.status <> 'pending'
      WHEN 'existing_ticket_inconsistent' THEN EXISTS (
        SELECT 1 FROM public.preparation_tickets AS tickets
         WHERE tickets.preparation_dispatch_id = v_dispatch.id
           AND (
             tickets.order_id IS DISTINCT FROM v_dispatch.order_id
             OR tickets.branch_id IS DISTINCT FROM v_dispatch.branch_id
             OR v_dispatch.status <> 'dispatched'
             OR tickets.source_snapshot_fingerprint IS DISTINCT FROM
               p_source_snapshot_fingerprint
             OR tickets.order_number_snapshot IS DISTINCT FROM v_order.order_number
             OR tickets.organization_id IS DISTINCT FROM (
               SELECT brands.organization_id
                 FROM public.branches AS branches
                 JOIN public.brands AS brands ON brands.id = branches.brand_id
                WHERE branches.id = v_dispatch.branch_id
             )
             OR (
               SELECT count(*) FROM public.preparation_items AS preparation_items
                WHERE preparation_items.preparation_ticket_id = tickets.id
             ) <> (
               SELECT count(*) FROM public.order_items AS source_items
                WHERE source_items.order_id = v_order.id
             )
             OR EXISTS (
               SELECT 1 FROM public.order_items AS source_items
               LEFT JOIN public.preparation_items AS preparation_items
                 ON preparation_items.preparation_ticket_id = tickets.id
                AND preparation_items.source_order_item_id = source_items.id
              WHERE source_items.order_id = v_order.id
                AND (
                  preparation_items.id IS NULL
                  OR preparation_items.product_id IS DISTINCT FROM source_items.product_id
                  OR preparation_items.product_name_snapshot IS DISTINCT FROM
                    source_items.product_name_snapshot
                  OR preparation_items.variant_id IS DISTINCT FROM source_items.variant_id
                  OR preparation_items.variant_name_snapshot IS DISTINCT FROM
                    source_items.variant_name_snapshot
                  OR preparation_items.modifier_snapshot IS DISTINCT FROM
                    source_items.modifier_snapshot
                  OR preparation_items.source_confirmed_at IS DISTINCT FROM
                    (source_items.confirmed_at AT TIME ZONE 'UTC')
                  OR preparation_items.quantity IS DISTINCT FROM source_items.quantity
                  OR preparation_items.note IS DISTINCT FROM source_items.note
                  OR preparation_items.source_price_version_id IS DISTINCT FROM
                    source_items.price_version_id
                  OR preparation_items.source_publication_decision_reference IS DISTINCT FROM
                    source_items.publication_decision_reference
                  OR preparation_items.source_quote_evidence_fingerprint IS DISTINCT FROM
                    source_items.quote_evidence_fingerprint
                )
             )
           )
      )
      ELSE false
    END;
  END IF;
  IF NOT v_supported THEN
    RAISE EXCEPTION 'Preparation failure lacks matching persisted evidence'
      USING ERRCODE = '42501';
  END IF;

  IF v_error_code IN (
    'order_snapshot_scope_inconsistent', 'dispatch_not_pending',
    'existing_ticket_inconsistent'
  ) AND p_source_snapshot_fingerprint IS NULL THEN
    RAISE EXCEPTION 'Available source fingerprint is required for terminal evidence'
      USING ERRCODE = '42501';
  END IF;
  v_source_fingerprint := p_source_snapshot_fingerprint;

  SELECT jsonb_build_object(
    'ticket_id', tickets.id,
    'ticket_order_id', tickets.order_id,
    'ticket_organization_id', tickets.organization_id,
    'ticket_branch_id', tickets.branch_id,
    'ticket_status', tickets.status,
    'ticket_source_snapshot_fingerprint', tickets.source_snapshot_fingerprint,
    'ticket_item_count', (
      SELECT count(*) FROM public.preparation_items AS items
       WHERE items.preparation_ticket_id = tickets.id
    )
  ) INTO v_ticket_facts
    FROM public.preparation_tickets AS tickets
   WHERE tickets.preparation_dispatch_id = v_dispatch.id
   ORDER BY tickets.created_at, tickets.id
   LIMIT 1;

  v_facts := jsonb_build_object(
    'event_id', v_event.id,
    'event_type', v_event.event_type,
    'aggregate_type', v_event.aggregate_type,
    'aggregate_id', v_event.aggregate_id,
    'event_status', v_event.status,
    'event_payload', v_event.payload,
    'payload_digest', encode(sha256(convert_to(v_event.payload::text, 'UTF8')), 'hex'),
    'dispatch_id', v_dispatch.id,
    'dispatch_status', v_dispatch.status,
    'dispatch_order_id', v_dispatch.order_id,
    'dispatch_payment_id', v_dispatch.payment_id,
    'dispatch_branch_id', v_dispatch.branch_id,
    'expected_event_payload', CASE WHEN v_dispatch.id IS NULL THEN NULL ELSE jsonb_build_object(
      'order_id', v_dispatch.order_id::text,
      'payment_id', v_dispatch.payment_id::text,
      'branch_id', v_dispatch.branch_id::text
    ) END,
    'order_id', v_order.id,
    'order_status', v_order.status,
    'order_branch_id', v_order.branch_id,
    'order_commercial_schema_version', v_order.commercial_schema_version,
    'order_item_count', CASE WHEN v_order.id IS NULL THEN NULL ELSE (
      SELECT count(*) FROM public.order_items AS items WHERE items.order_id = v_order.id
    ) END,
    'ticket', v_ticket_facts,
    'attempt_number', v_attempt.attempt_number
  );
  INSERT INTO public.preparation_dispatch_failure_evidence (
    id, outbox_event_id, preparation_dispatch_id, dispatch_attempt_id,
    system_invocation_id, classification, error_code, failure_reference,
    source_snapshot_fingerprint, producer, facts, decided_at, created_at
  ) VALUES (
    public.gen_random_uuid(), v_event.id, v_dispatch.id, v_attempt.id,
    v_attempt.system_invocation_id, p_classification, v_error_code,
    p_failure_reference, v_source_fingerprint, 'preparation.dispatch_consumer',
    v_facts, v_now, v_now
  );

  UPDATE public.preparation_dispatch_attempts
     SET status = 'failed', completed_at = v_now,
         failure_classification = p_classification, error_code = v_error_code,
         failure_reference = p_failure_reference, updated_at = v_now
   WHERE id = p_attempt_id;
  IF p_classification = 'transient' THEN
    v_retry_at := v_now + make_interval(secs => CASE v_attempt.attempt_number
      WHEN 1 THEN 5 WHEN 2 THEN 15 WHEN 3 THEN 45 WHEN 4 THEN 120
      WHEN 5 THEN 300 WHEN 6 THEN 600 WHEN 7 THEN 1200 ELSE 1800 END);
    v_context_id := public.gen_random_uuid();
    INSERT INTO public.preparation_delivery_contexts (
      id, backend_pid, transaction_id, outbox_event_id, mutation_kind, opened_at
    ) VALUES (
      v_context_id, pg_backend_pid(), txid_current(), v_event.id,
      'retry_schedule', statement_timestamp()
    );
    UPDATE public.outbox_events
       SET available_at = v_retry_at, updated_at = v_now
     WHERE id = v_event.id AND status = 'pending';
    UPDATE public.preparation_delivery_contexts
       SET completed_at = statement_timestamp()
     WHERE id = v_context_id;
  END IF;
  RETURN TRUE;
EXCEPTION WHEN no_data_found THEN
  RAISE EXCEPTION 'preparation_dispatch_lease_missing' USING ERRCODE = '42501';
END;
$_$;


--
-- Name: preparation_heartbeat_dispatch_delivery(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_heartbeat_dispatch_delivery(p_attempt_id uuid, p_lease_token uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_attempt public.preparation_dispatch_attempts%ROWTYPE;
  v_now timestamptz;
BEGIN
  SELECT * INTO STRICT v_attempt
    FROM public.preparation_dispatch_attempts
   WHERE id = p_attempt_id
   FOR UPDATE;
  v_now := clock_timestamp();
  IF v_attempt.status <> 'started'
     OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
     OR v_attempt.lease_expires_at <= v_now THEN
    RAISE EXCEPTION 'preparation_dispatch_lease_inactive' USING ERRCODE = '42501';
  END IF;
  UPDATE public.preparation_dispatch_attempts
     SET heartbeat_at = v_now, updated_at = v_now
   WHERE id = p_attempt_id;
  RETURN TRUE;
EXCEPTION WHEN no_data_found THEN
  RAISE EXCEPTION 'preparation_dispatch_lease_missing' USING ERRCODE = '42501';
END;
$$;


--
-- Name: preparation_list_dispatch_candidates(timestamp with time zone, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_list_dispatch_candidates(p_observed_at timestamp with time zone, p_limit integer) RETURNS TABLE(outbox_event_id uuid, event_type character varying, aggregate_type character varying, dispatch_id uuid, outbox_status character varying, available_at timestamp with time zone, attempt_count bigint, attempt_id uuid, preparation_dispatch_id uuid, attempt_outbox_event_id uuid, attempt_number integer, idempotency_key character varying, system_invocation_id uuid, attempt_status character varying, started_at timestamp with time zone, completed_at timestamp with time zone, failure_classification character varying, error_code character varying, failure_reference uuid, lease_expires_at timestamp without time zone, heartbeat_at timestamp without time zone, quarantined boolean)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
  SELECT events.id,
         events.event_type,
         events.aggregate_type,
         events.aggregate_id,
         events.status,
         events.available_at,
         (SELECT count(*) FROM public.preparation_dispatch_attempts AS counted
           WHERE counted.outbox_event_id = events.id),
         latest.id,
         latest.preparation_dispatch_id,
         latest.outbox_event_id,
         latest.attempt_number,
         latest.idempotency_key,
         latest.system_invocation_id,
         latest.status,
         latest.started_at,
         latest.completed_at,
         latest.failure_classification,
         latest.error_code,
         latest.failure_reference,
         latest.lease_expires_at,
         latest.heartbeat_at,
         quarantine.id IS NOT NULL
    FROM public.outbox_events AS events
    LEFT JOIN LATERAL (
      SELECT attempts.*
        FROM public.preparation_dispatch_attempts AS attempts
       WHERE attempts.outbox_event_id = events.id
       ORDER BY attempts.attempt_number DESC
       LIMIT 1
    ) AS latest ON TRUE
    LEFT JOIN public.preparation_dispatch_quarantines AS quarantine
      ON quarantine.outbox_event_id = events.id
   WHERE events.event_type = 'preparation.dispatch_requested'
     AND events.status = 'pending'
     AND events.available_at <= p_observed_at
   ORDER BY events.available_at, events.id
   LIMIT p_limit;
$$;


--
-- Name: preparation_lock_order_snapshot(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_lock_order_snapshot(p_order_id uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  PERFORM 1 FROM public.orders WHERE id = p_order_id FOR SHARE;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;
  PERFORM 1 FROM public.order_items
   WHERE order_id = p_order_id
   ORDER BY created_at, id
   FOR SHARE;
  RETURN TRUE;
END;
$$;


--
-- Name: preparation_open_execution_transition(character varying, character varying, uuid, uuid, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, character varying, character varying, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_open_execution_transition(p_operation_type character varying, p_session_secret character varying, p_organization_id uuid, p_branch_id uuid, p_ticket_id uuid, p_item_id uuid, p_actor_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_idempotency_key character varying, p_request_fingerprint character varying, p_before_state jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $_$
DECLARE
  v_context_id uuid := public.gen_random_uuid();
  v_role public.role_assignments%ROWTYPE;
BEGIN
  IF p_operation_type NOT IN ('item_start', 'item_complete', 'ticket_complete')
     OR p_capability <> 'pos.preparation.work.execute'
     OR p_authority_kind NOT IN ('owner', 'branch_manager', 'staff')
     OR (p_operation_type = 'ticket_complete') IS DISTINCT FROM (p_item_id IS NULL)
     OR p_request_fingerprint !~ '^[0-9a-f]{64}$'
     OR jsonb_typeof(p_before_state) <> 'object'
     OR char_length(p_idempotency_key) NOT BETWEEN 16 AND 200 THEN
    RAISE EXCEPTION 'Preparation execution operation is not approved' USING ERRCODE = '42501';
  END IF;

  PERFORM 1 FROM public.authentication_sessions AS sessions
    JOIN public.users AS users ON users.id = sessions.user_id
   WHERE sessions.id = p_session_id
     AND sessions.user_id = p_actor_id
     AND sessions.secret_verifier_digest = encode(
       sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
     )
     AND sessions.revoked_at IS NULL
     AND statement_timestamp() < sessions.idle_expires_at
     AND statement_timestamp() < sessions.absolute_expires_at
     AND users.organization_id = p_organization_id
     AND users.status = 'active'
   FOR SHARE OF sessions, users;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Verified live Session is required for Preparation execution'
      USING ERRCODE = '42501';
  END IF;

  SELECT roles.* INTO STRICT v_role FROM public.role_assignments AS roles
   WHERE roles.id = p_role_assignment_reference
     AND roles.user_id = p_actor_id
     AND roles.organization_id = p_organization_id
     AND roles.role_code = p_authority_kind
     AND roles.effective_from <= statement_timestamp()
     AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
     AND (roles.terminated_at IS NULL OR roles.terminated_at > statement_timestamp())
   FOR SHARE;
  IF (p_authority_kind = 'owner' AND (v_role.brand_id IS NOT NULL OR v_role.branch_id IS NOT NULL))
     OR (p_authority_kind <> 'owner' AND v_role.branch_id IS DISTINCT FROM p_branch_id) THEN
    RAISE EXCEPTION 'Effective scoped Preparation role is required' USING ERRCODE = '42501';
  END IF;

  IF p_authority_kind IN ('owner', 'branch_manager') THEN
    PERFORM 1 FROM public.session_mfa_assurances AS assurances
     WHERE assurances.id = p_assurance_reference
       AND assurances.session_id = p_session_id
       AND assurances.user_id = p_actor_id
       AND assurances.organization_id = p_organization_id
       AND assurances.action_code IN ('identity.session.mfa', p_capability)
       AND assurances.branch_id IS NOT DISTINCT FROM
         CASE WHEN p_authority_kind = 'owner' THEN NULL ELSE p_branch_id END
       AND assurances.verified_at <= statement_timestamp()
       AND assurances.expires_at > statement_timestamp()
       AND assurances.invalidated_at IS NULL
     FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Exact active MFA assurance is required for Preparation execution'
        USING ERRCODE = '42501';
    END IF;
  ELSIF p_assurance_reference IS NOT NULL THEN
    RAISE EXCEPTION 'Staff Preparation execution must not invent MFA provenance'
      USING ERRCODE = '42501';
  END IF;

  IF p_authority_kind = 'owner' THEN
    IF p_employee_reference IS NOT NULL THEN
      RAISE EXCEPTION 'Owner Preparation execution must not invent Workforce provenance'
        USING ERRCODE = '42501';
    END IF;
  ELSE
    PERFORM 1 FROM public.user_employee_links AS links
      JOIN public.employees AS employees
        ON employees.id = links.employee_id AND employees.organization_id = links.organization_id
     WHERE links.user_id = p_actor_id
       AND links.employee_id = p_employee_reference
       AND links.organization_id = p_organization_id
       AND links.effective_from <= statement_timestamp()
       AND (links.effective_until IS NULL OR links.effective_until > statement_timestamp())
       AND (links.terminated_at IS NULL OR links.terminated_at > statement_timestamp())
     FOR SHARE OF links, employees;
    IF NOT FOUND OR NOT EXISTS (
      SELECT 1 FROM public.employee_branch_assignments AS assignments
       WHERE assignments.employee_id = p_employee_reference
         AND assignments.organization_id = p_organization_id
         AND assignments.branch_id = p_branch_id
         AND assignments.effective_from <= statement_timestamp()
         AND (assignments.effective_until IS NULL OR assignments.effective_until > statement_timestamp())
         AND (assignments.terminated_at IS NULL OR assignments.terminated_at > statement_timestamp())
    ) THEN
      RAISE EXCEPTION 'Effective Workforce scope is required for Preparation execution'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  PERFORM 1 FROM public.preparation_tickets AS tickets
   WHERE tickets.id = p_ticket_id
     AND tickets.organization_id = p_organization_id
     AND tickets.branch_id = p_branch_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Preparation execution Ticket scope is invalid' USING ERRCODE = '42501';
  END IF;
  IF p_item_id IS NOT NULL THEN
    PERFORM 1 FROM public.preparation_items AS items
     WHERE items.id = p_item_id AND items.preparation_ticket_id = p_ticket_id
     FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Preparation execution Item scope is invalid' USING ERRCODE = '42501';
    END IF;
  END IF;

  INSERT INTO public.preparation_transition_contexts (
    id, backend_pid, transaction_id, context_kind, operation_type,
    organization_id, branch_id, preparation_ticket_id, preparation_item_id,
    actor_id, session_id, correlation_id, capability, authority_kind,
    role_assignment_reference, employee_reference, assurance_reference,
    idempotency_key, request_fingerprint, before_state, opened_at
  ) VALUES (
    v_context_id, pg_backend_pid(), txid_current(), 'execution', p_operation_type,
    p_organization_id, p_branch_id, p_ticket_id, p_item_id,
    p_actor_id, p_session_id, p_correlation_id, p_capability, p_authority_kind,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_idempotency_key, p_request_fingerprint, p_before_state, statement_timestamp()
  );
  RETURN v_context_id;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact Preparation execution authorization is required'
    USING ERRCODE = '42501';
END;
$_$;


--
-- Name: preparation_open_intake_transition(uuid, uuid, uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_open_intake_transition(p_outbox_event_id uuid, p_attempt_id uuid, p_lease_token uuid, p_system_invocation_id uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_context_id uuid := public.gen_random_uuid();
  v_event public.outbox_events%ROWTYPE;
  v_attempt public.preparation_dispatch_attempts%ROWTYPE;
  v_ticket_id uuid;
BEGIN
  SELECT * INTO STRICT v_event FROM public.outbox_events
   WHERE id = p_outbox_event_id FOR UPDATE;
  IF v_event.event_type <> 'preparation.dispatch_requested'
     OR v_event.aggregate_type <> 'PreparationDispatch'
     OR v_event.status NOT IN ('pending', 'published')
     OR p_system_invocation_id IS DISTINCT FROM p_outbox_event_id THEN
    RAISE EXCEPTION 'Preparation intake event is invalid' USING ERRCODE = '42501';
  END IF;
  PERFORM 1 FROM public.preparation_dispatches
   WHERE id = v_event.aggregate_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Preparation intake Dispatch is missing' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO STRICT v_attempt FROM public.preparation_dispatch_attempts
   WHERE id = p_attempt_id FOR UPDATE;
  IF v_attempt.outbox_event_id IS DISTINCT FROM v_event.id
     OR v_attempt.preparation_dispatch_id IS DISTINCT FROM v_event.aggregate_id
     OR v_attempt.system_invocation_id IS DISTINCT FROM p_system_invocation_id
     OR v_attempt.status <> 'started'
     OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
     OR v_attempt.lease_expires_at <= statement_timestamp() THEN
    RAISE EXCEPTION 'Active fenced Preparation intake lease is required' USING ERRCODE = '42501';
  END IF;
  SELECT id INTO v_ticket_id FROM public.preparation_tickets
   WHERE preparation_dispatch_id = v_event.aggregate_id;

  INSERT INTO public.preparation_transition_contexts (
    id, backend_pid, transaction_id, context_kind, operation_type,
    outbox_event_id, preparation_dispatch_id, dispatch_attempt_id, lease_token,
    preparation_ticket_id, ticket_existed_at_open, opened_at
  ) VALUES (
    v_context_id, pg_backend_pid(), txid_current(), 'intake', 'dispatch_accept',
    v_event.id, v_event.aggregate_id, v_attempt.id, p_lease_token,
    v_ticket_id, v_ticket_id IS NOT NULL, statement_timestamp()
  );
  RETURN v_context_id;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact Preparation intake context is required' USING ERRCODE = '42501';
END;
$$;


--
-- Name: preparation_quarantine_dispatch_event(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_quarantine_dispatch_event(p_outbox_event_id uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_event public.outbox_events%ROWTYPE;
  v_latest public.preparation_dispatch_attempts%ROWTYPE;
  v_attempt_count integer;
  v_admitted_count integer;
  v_quarantine_id uuid;
  v_reason_code varchar;
  v_failure_reference uuid;
  v_dispatch_id uuid;
BEGIN
  SELECT * INTO STRICT v_event
    FROM public.outbox_events
   WHERE id = p_outbox_event_id
   FOR UPDATE;
  IF v_event.event_type <> 'preparation.dispatch_requested'
     OR v_event.status <> 'pending' THEN
    RAISE EXCEPTION 'preparation_dispatch_quarantine_invalid' USING ERRCODE = '42501';
  END IF;
  SELECT id INTO v_quarantine_id
    FROM public.preparation_dispatch_quarantines
   WHERE outbox_event_id = p_outbox_event_id;
  IF FOUND THEN
    RETURN v_quarantine_id;
  END IF;

  SELECT id INTO v_dispatch_id
    FROM public.preparation_dispatches
   WHERE id = v_event.aggregate_id;
  IF v_event.aggregate_type <> 'PreparationDispatch' THEN
    v_reason_code := 'outbox_event_inconsistent';
    v_failure_reference := public.gen_random_uuid();
  ELSIF v_dispatch_id IS NULL THEN
    v_reason_code := 'dispatch_missing';
    v_failure_reference := public.gen_random_uuid();
  ELSE
    SELECT count(*)::integer INTO v_attempt_count
      FROM public.preparation_dispatch_attempts
     WHERE outbox_event_id = v_event.id;
    SELECT count(*)::integer INTO v_admitted_count
      FROM public.preparation_dispatch_attempts AS attempts
     WHERE attempts.outbox_event_id = v_event.id
       AND attempts.status = 'failed'
       AND (
         attempts.error_code = 'worker_lease_expired'
         OR EXISTS (
           SELECT 1 FROM public.preparation_dispatch_failure_evidence AS evidence
            WHERE evidence.dispatch_attempt_id = attempts.id
              AND evidence.outbox_event_id = attempts.outbox_event_id
              AND evidence.classification = attempts.failure_classification
              AND evidence.error_code = attempts.error_code
              AND evidence.failure_reference = attempts.failure_reference
         )
       );
    SELECT * INTO v_latest
      FROM public.preparation_dispatch_attempts
     WHERE outbox_event_id = v_event.id
     ORDER BY attempt_number DESC
     LIMIT 1
     FOR UPDATE;
    IF NOT FOUND OR v_latest.status <> 'failed' THEN
      RAISE EXCEPTION 'preparation_dispatch_quarantine_ineligible' USING ERRCODE = '42501';
    END IF;
    IF v_attempt_count >= 8 AND v_admitted_count = v_attempt_count THEN
      v_reason_code := 'retry_budget_exhausted';
    ELSIF v_latest.failure_classification IN (
      'unsupported', 'evidence_integrity', 'permanent'
    ) AND EXISTS (
      SELECT 1 FROM public.preparation_dispatch_failure_evidence AS evidence
       WHERE evidence.dispatch_attempt_id = v_latest.id
         AND evidence.outbox_event_id = v_event.id
         AND evidence.classification = v_latest.failure_classification
         AND evidence.error_code = v_latest.error_code
         AND evidence.failure_reference = v_latest.failure_reference
    ) THEN
      v_reason_code := v_latest.error_code;
    ELSE
      RAISE EXCEPTION 'preparation_dispatch_quarantine_ineligible' USING ERRCODE = '42501';
    END IF;
    v_failure_reference := v_latest.failure_reference;
  END IF;

  v_quarantine_id := public.gen_random_uuid();
  INSERT INTO public.preparation_dispatch_quarantines (
    id, outbox_event_id, preparation_dispatch_id, reason_code,
    failure_reference, system_invocation_id, payload_digest,
    quarantined_at, created_at
  ) VALUES (
    v_quarantine_id, v_event.id, v_dispatch_id, v_reason_code,
    v_failure_reference, v_event.id,
    encode(sha256(convert_to(v_event.payload::text, 'UTF8')), 'hex'),
    clock_timestamp(), clock_timestamp()
  );
  RETURN v_quarantine_id;
EXCEPTION WHEN no_data_found THEN
  RAISE EXCEPTION 'preparation_dispatch_quarantine_event_missing' USING ERRCODE = '42501';
END;
$$;


--
-- Name: preparation_succeed_dispatch_delivery(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.preparation_succeed_dispatch_delivery(p_attempt_id uuid, p_lease_token uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_attempt public.preparation_dispatch_attempts%ROWTYPE;
  v_now timestamptz;
  v_owner_bypass boolean;
BEGIN
  SELECT session_user = pg_get_userbyid(tables.relowner)
      OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
    INTO v_owner_bypass
    FROM pg_class AS tables
   WHERE tables.oid = 'public.preparation_dispatch_attempts'::regclass;
  SELECT * INTO STRICT v_attempt
    FROM public.preparation_dispatch_attempts
   WHERE id = p_attempt_id
   FOR UPDATE;
  v_now := clock_timestamp();
  IF v_attempt.status <> 'started'
     OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
     OR v_attempt.lease_expires_at <= v_now
     OR (NOT v_owner_bypass AND NOT EXISTS (
       SELECT 1 FROM public.preparation_transition_contexts AS contexts
        WHERE contexts.backend_pid = pg_backend_pid()
          AND contexts.transaction_id = txid_current()
          AND contexts.context_kind = 'intake'
          AND contexts.dispatch_attempt_id = p_attempt_id
          AND contexts.lease_token = p_lease_token
          AND contexts.completed_at IS NULL
     )) THEN
    RAISE EXCEPTION 'Preparation dispatch lease or transition context is inactive'
      USING ERRCODE = '42501';
  END IF;
  UPDATE public.preparation_dispatch_attempts
     SET status = 'succeeded', completed_at = v_now, updated_at = v_now
   WHERE id = p_attempt_id;
  RETURN TRUE;
EXCEPTION WHEN no_data_found THEN
  RAISE EXCEPTION 'Preparation dispatch lease is missing' USING ERRCODE = '42501';
END;
$$;


--
-- Name: prevent_audit_event_mutation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.prevent_audit_event_mutation() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION 'Audit events are append-only: % is forbidden', TG_OP
    USING ERRCODE = '23514';
END;
$$;


--
-- Name: protect_cash_immutable_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_cash_immutable_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION 'Cash financial history is immutable' USING ERRCODE = '42501';
END;
$$;


--
-- Name: protect_cash_record_deletion(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_cash_record_deletion() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION 'Cash custody history cannot be deleted' USING ERRCODE = '42501';
END;
$$;


--
-- Name: protect_confirmed_order_item_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_confirmed_order_item_evidence() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF OLD.confirmed_at IS NOT NULL THEN
    RAISE EXCEPTION 'order_item_sold_evidence_immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_sold_evidence_immutable';
  END IF;
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: protect_daily_closing_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_daily_closing_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  RAISE EXCEPTION 'Daily Closing history is immutable' USING ERRCODE = '23514';
END;
$$;


--
-- Name: protect_operational_recovery_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_operational_recovery_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION 'Operational recovery history cannot be deleted'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: protect_order_commercial_schema_version(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_order_commercial_schema_version() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner name;
  maintenance_session boolean;
BEGIN
  SELECT roles.rolname
    INTO table_owner
    FROM pg_catalog.pg_class AS tables
    JOIN pg_catalog.pg_roles AS roles ON roles.oid = tables.relowner
   WHERE tables.oid = TG_RELID;

  maintenance_session := session_user = table_owner
    OR pg_catalog.pg_has_role(session_user, table_owner, 'MEMBER');

  IF TG_OP = 'INSERT' AND NEW.commercial_schema_version <> 2 AND NOT maintenance_session THEN
    RAISE EXCEPTION 'order_current_commercial_schema_required'
      USING ERRCODE = '23514', CONSTRAINT = 'order_current_commercial_schema_required';
  END IF;

  IF TG_OP = 'UPDATE'
     AND NEW.commercial_schema_version IS DISTINCT FROM OLD.commercial_schema_version
     AND NOT maintenance_session THEN
    RAISE EXCEPTION 'order_commercial_schema_version_immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'order_commercial_schema_version_immutable';
  END IF;

  RETURN NEW;
END;
$$;


--
-- Name: protect_order_creation_identity(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_order_creation_identity() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner name;
BEGIN
  SELECT roles.rolname INTO table_owner
    FROM pg_class AS tables
    JOIN pg_roles AS roles ON roles.oid = tables.relowner
   WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  IF ROW(
    OLD.id, OLD.branch_id, OLD.created_by_actor_id,
    OLD.creation_idempotency_key, OLD.creation_request_fingerprint
  ) IS DISTINCT FROM ROW(
    NEW.id, NEW.branch_id, NEW.created_by_actor_id,
    NEW.creation_idempotency_key, NEW.creation_request_fingerprint
  ) THEN
    RAISE EXCEPTION 'Order creation identity is immutable' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: protect_order_item_ownership(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_order_item_ownership() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NEW.order_id IS DISTINCT FROM OLD.order_id THEN
    RAISE EXCEPTION 'order_item_order_immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_order_immutable';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: protect_order_operation_receipt(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_order_operation_receipt() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION 'order_operation_receipt_immutable'
    USING ERRCODE = '23514', CONSTRAINT = 'order_operation_receipt_immutable';
END;
$$;


--
-- Name: protect_order_repricing_acceptance(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_order_repricing_acceptance() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION 'order_repricing_acceptance_immutable'
    USING ERRCODE = '23514', CONSTRAINT = 'order_repricing_acceptance_immutable';
END;
$$;


--
-- Name: protect_payment_reconciliation_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_payment_reconciliation_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  RAISE EXCEPTION 'Payment reconciliation history is append-only' USING ERRCODE = '42501';
END;
$$;


--
-- Name: protect_payment_refund_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_payment_refund_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  RAISE EXCEPTION 'Payment refund history is append-only' USING ERRCODE = '42501';
END;
$$;


--
-- Name: protect_preparation_dispatch_attempt_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_preparation_dispatch_attempt_evidence() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP = 'DELETE' OR OLD.status <> 'started'
     OR NEW.id IS DISTINCT FROM OLD.id
     OR NEW.preparation_dispatch_id IS DISTINCT FROM OLD.preparation_dispatch_id
     OR NEW.attempt_number IS DISTINCT FROM OLD.attempt_number
     OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
     OR NEW.actor_type IS DISTINCT FROM OLD.actor_type
     OR NEW.actor_id IS DISTINCT FROM OLD.actor_id
     OR NEW.outbox_event_id IS DISTINCT FROM OLD.outbox_event_id
     OR NEW.system_invocation_id IS DISTINCT FROM OLD.system_invocation_id
     OR NEW.started_at IS DISTINCT FROM OLD.started_at
     OR NEW.created_at IS DISTINCT FROM OLD.created_at
     OR NEW.lease_token IS DISTINCT FROM OLD.lease_token
     OR NEW.lease_owner IS DISTINCT FROM OLD.lease_owner THEN
    RAISE EXCEPTION 'preparation_dispatch_attempt_immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_attempt_immutable';
  END IF;

  IF NEW.status = 'started' THEN
    IF NEW.completed_at IS DISTINCT FROM OLD.completed_at
       OR NEW.failure_classification IS DISTINCT FROM OLD.failure_classification
       OR NEW.error_code IS DISTINCT FROM OLD.error_code
       OR NEW.failure_reference IS DISTINCT FROM OLD.failure_reference
       OR NEW.lease_expires_at < OLD.lease_expires_at
       OR NEW.heartbeat_at < OLD.heartbeat_at THEN
      RAISE EXCEPTION 'preparation_dispatch_attempt_immutable'
        USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_attempt_immutable';
    END IF;
  ELSIF NEW.status NOT IN ('succeeded', 'failed')
     OR NEW.lease_expires_at IS DISTINCT FROM OLD.lease_expires_at
     OR NEW.heartbeat_at IS DISTINCT FROM OLD.heartbeat_at THEN
    RAISE EXCEPTION 'preparation_dispatch_attempt_immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_attempt_immutable';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: protect_preparation_dispatch_failure_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_preparation_dispatch_failure_evidence() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  RAISE EXCEPTION 'Preparation dispatch failure evidence is immutable'
    USING ERRCODE = '23514';
END;
$$;


--
-- Name: protect_preparation_dispatch_quarantine(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_preparation_dispatch_quarantine() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  RAISE EXCEPTION 'preparation_dispatch_quarantine_immutable'
    USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_quarantine_immutable';
END;
$$;


--
-- Name: protect_preparation_execution_receipt(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_preparation_execution_receipt() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION 'preparation_execution_receipt_immutable'
    USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_immutable';
END;
$$;


--
-- Name: protect_preparation_item_source_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_preparation_item_source_evidence() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'preparation_item_evidence_immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_item_evidence_immutable';
  END IF;
  IF NEW.preparation_ticket_id IS DISTINCT FROM OLD.preparation_ticket_id
     OR NEW.order_id IS DISTINCT FROM OLD.order_id
     OR NEW.source_order_item_id IS DISTINCT FROM OLD.source_order_item_id
     OR NEW.product_id IS DISTINCT FROM OLD.product_id
     OR NEW.product_name_snapshot IS DISTINCT FROM OLD.product_name_snapshot
     OR NEW.variant_id IS DISTINCT FROM OLD.variant_id
     OR NEW.variant_name_snapshot IS DISTINCT FROM OLD.variant_name_snapshot
     OR NEW.modifier_snapshot IS DISTINCT FROM OLD.modifier_snapshot
     OR NEW.source_confirmed_at IS DISTINCT FROM OLD.source_confirmed_at
     OR NEW.source_price_version_id IS DISTINCT FROM OLD.source_price_version_id
     OR NEW.source_publication_decision_reference IS DISTINCT FROM OLD.source_publication_decision_reference
     OR NEW.source_quote_evidence_fingerprint IS DISTINCT FROM OLD.source_quote_evidence_fingerprint
     OR NEW.quantity IS DISTINCT FROM OLD.quantity
     OR NEW.note IS DISTINCT FROM OLD.note
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'preparation_item_source_evidence_immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_item_source_evidence_immutable';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: protect_preparation_ticket_source_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_preparation_ticket_source_evidence() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'preparation_ticket_evidence_immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_ticket_evidence_immutable';
  END IF;
  IF NEW.preparation_dispatch_id IS DISTINCT FROM OLD.preparation_dispatch_id
     OR NEW.order_id IS DISTINCT FROM OLD.order_id
     OR NEW.organization_id IS DISTINCT FROM OLD.organization_id
     OR NEW.branch_id IS DISTINCT FROM OLD.branch_id
     OR NEW.order_number_snapshot IS DISTINCT FROM OLD.order_number_snapshot
     OR NEW.source_snapshot_fingerprint IS DISTINCT FROM OLD.source_snapshot_fingerprint
     OR NEW.accepted_at IS DISTINCT FROM OLD.accepted_at
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'preparation_ticket_source_evidence_immutable'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_ticket_source_evidence_immutable';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: protect_stage_b_financial_control_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_stage_b_financial_control_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  RAISE EXCEPTION 'Stage B financial control history is immutable'
    USING ERRCODE = '23514';
END;
$$;


--
-- Name: protect_stage_c_history(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_stage_c_history() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION 'Stage C historical evidence is append-only'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: protect_terminal_payment_attempt_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.protect_terminal_payment_attempt_evidence() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  IF OLD.status IN ('succeeded', 'failed', 'cancelled') AND (
    NEW.payment_id IS DISTINCT FROM OLD.payment_id OR
    NEW.status IS DISTINCT FROM OLD.status OR
    NEW.requested_amount IS DISTINCT FROM OLD.requested_amount OR
    NEW.confirmed_amount IS DISTINCT FROM OLD.confirmed_amount OR
    NEW.method IS DISTINCT FROM OLD.method OR
    NEW.currency_code IS DISTINCT FROM OLD.currency_code OR
    NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key OR
    NEW.confirmed_by_actor_id IS DISTINCT FROM OLD.confirmed_by_actor_id OR
    NEW.confirmed_at IS DISTINCT FROM OLD.confirmed_at OR
    NEW.failure_code IS DISTINCT FROM OLD.failure_code
  ) THEN
    RAISE EXCEPTION 'Terminal payment attempt evidence is immutable'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;


--
-- Name: reporting_daily_close_authority_is_current(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.reporting_daily_close_authority_is_current(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_role public.role_assignments%ROWTYPE;
BEGIN
  IF p_correlation_id IS NULL
     OR p_capability NOT IN (
       'pos.reporting.daily_close.read',
       'pos.reporting.daily_close.prepare',
       'pos.reporting.daily_close.finalize'
     )
     OR p_authority_kind NOT IN ('owner', 'branch_manager')
     OR (p_capability = 'pos.reporting.daily_close.finalize'
       AND p_authority_kind <> 'owner')
     OR p_authorized_at > v_now
     OR p_authorized_at < v_now - interval '5 minutes' THEN
    RETURN false;
  END IF;

  PERFORM 1
    FROM public.authentication_sessions AS sessions
    JOIN public.users AS users ON users.id = sessions.user_id
   WHERE sessions.id = p_session_id
     AND sessions.user_id = p_actor_id
     AND sessions.secret_verifier_digest = encode(
       sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
     )
     AND sessions.revoked_at IS NULL
     AND v_now < sessions.idle_expires_at
     AND v_now < sessions.absolute_expires_at
     AND users.organization_id = p_organization_id
     AND users.status = 'active'
   FOR SHARE OF sessions, users;
  IF NOT FOUND THEN RETURN false; END IF;

  SELECT roles.* INTO STRICT v_role
    FROM public.role_assignments AS roles
   WHERE roles.id = p_role_assignment_reference
     AND roles.user_id = p_actor_id
     AND roles.organization_id = p_organization_id
     AND roles.role_code = p_authority_kind
     AND roles.effective_from <= v_now
     AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
     AND (roles.terminated_at IS NULL OR roles.terminated_at > v_now)
   FOR SHARE;
  IF (p_authority_kind = 'owner'
        AND (v_role.brand_id IS NOT NULL OR v_role.branch_id IS NOT NULL))
     OR (p_authority_kind = 'branch_manager'
        AND v_role.branch_id IS DISTINCT FROM p_branch_id) THEN
    RETURN false;
  END IF;

  PERFORM 1 FROM public.session_mfa_assurances AS assurances
   WHERE assurances.id = p_assurance_reference
     AND assurances.session_id = p_session_id
     AND assurances.user_id = p_actor_id
     AND assurances.organization_id = p_organization_id
     AND assurances.action_code IN ('identity.session.mfa', p_capability)
     AND assurances.branch_id IS NOT DISTINCT FROM
       CASE WHEN p_authority_kind = 'owner' THEN NULL ELSE p_branch_id END
     AND assurances.verified_at <= v_now
     AND assurances.expires_at > v_now
     AND assurances.invalidated_at IS NULL
   FOR SHARE;
  IF NOT FOUND THEN RETURN false; END IF;

  IF p_authority_kind = 'owner' THEN
    RETURN p_employee_reference IS NULL;
  END IF;
  PERFORM 1
    FROM public.user_employee_links AS links
    JOIN public.employees AS employees
      ON employees.id = links.employee_id
     AND employees.organization_id = links.organization_id
    JOIN public.employee_branch_assignments AS assignments
      ON assignments.employee_id = employees.id
     AND assignments.organization_id = employees.organization_id
   WHERE links.user_id = p_actor_id
     AND links.employee_id = p_employee_reference
     AND links.organization_id = p_organization_id
     AND links.effective_from <= v_now
     AND (links.effective_until IS NULL OR links.effective_until > v_now)
     AND (links.terminated_at IS NULL OR links.terminated_at > v_now)
     AND assignments.branch_id = p_branch_id
     AND assignments.effective_from <= v_now
     AND (assignments.effective_until IS NULL OR assignments.effective_until > v_now)
     AND (assignments.terminated_at IS NULL OR assignments.terminated_at > v_now)
   FOR SHARE OF links, employees, assignments;
  RETURN FOUND;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RETURN false;
END;
$$;


--
-- Name: reporting_daily_close_projection(character varying, uuid, uuid, uuid, uuid, uuid, character varying, character varying, uuid, uuid, uuid, timestamp with time zone, integer, date, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.reporting_daily_close_projection(p_session_secret character varying, p_actor_id uuid, p_organization_id uuid, p_branch_id uuid, p_session_id uuid, p_correlation_id uuid, p_capability character varying, p_authority_kind character varying, p_role_assignment_reference uuid, p_employee_reference uuid, p_assurance_reference uuid, p_authorized_at timestamp with time zone, p_cutoff_minutes integer, p_operating_day date, p_source_cutoff timestamp with time zone) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  v_timezone varchar;
  v_start timestamptz;
  v_end timestamptz;
  v_range_end timestamptz;
  v_result jsonb;
BEGIN
  IF NOT public.reporting_daily_close_authority_is_current(
    p_session_secret, p_actor_id, p_organization_id, p_branch_id,
    p_session_id, p_correlation_id, p_capability, p_authority_kind,
    p_role_assignment_reference, p_employee_reference, p_assurance_reference,
    p_authorized_at
  ) THEN
    RAISE EXCEPTION 'Daily Closing authority is invalid' USING ERRCODE = '42501';
  END IF;

  SELECT branches.timezone_name INTO STRICT v_timezone
    FROM public.branches AS branches
   WHERE branches.id = p_branch_id
     AND branches.organization_id = p_organization_id
     AND branches.platform_status = 'active'
   FOR SHARE;
  IF p_cutoff_minutes NOT BETWEEN 0 AND 1439 THEN
    RAISE EXCEPTION 'Daily Closing cutoff configuration is invalid'
      USING ERRCODE = '22023';
  END IF;
  v_start := (p_operating_day::timestamp + make_interval(mins => p_cutoff_minutes))
    AT TIME ZONE v_timezone;
  v_end := ((p_operating_day + 1)::timestamp + make_interval(mins => p_cutoff_minutes))
    AT TIME ZONE v_timezone;
  IF p_source_cutoff < v_start OR p_source_cutoff > clock_timestamp() + interval '1 minute' THEN
    RAISE EXCEPTION 'Daily Closing source cutoff is invalid' USING ERRCODE = '22023';
  END IF;
  v_range_end := LEAST(p_source_cutoff, v_end);

  WITH
  successful_attempts AS (
    SELECT attempts.*
      FROM public.payment_attempts AS attempts
      JOIN public.payments AS payments ON payments.id = attempts.payment_id
      JOIN public.orders AS orders ON orders.id = payments.order_id
     WHERE orders.branch_id = p_branch_id
       AND attempts.status = 'succeeded'
       AND attempts.confirmed_at >= v_start AND attempts.confirmed_at < v_range_end
  ),
  successful_refunds AS (
    SELECT refunds.* FROM public.payment_refunds AS refunds
     WHERE refunds.organization_id = p_organization_id
       AND refunds.branch_id = p_branch_id
       AND refunds.status = 'succeeded'
       AND refunds.succeeded_at >= v_start AND refunds.succeeded_at < v_range_end
  ),
  day_sessions AS (
    SELECT sessions.* FROM public.cash_sessions AS sessions
     WHERE sessions.organization_id = p_organization_id
       AND sessions.branch_id = p_branch_id
       AND sessions.operating_day = p_operating_day
  ),
  final_day_session AS (
    SELECT sessions.* FROM day_sessions AS sessions
     ORDER BY sessions.sequence DESC, sessions.id DESC
     LIMIT 1
  ),
  day_movements AS (
    SELECT movements.* FROM public.cash_movements AS movements
     WHERE movements.organization_id = p_organization_id
       AND movements.branch_id = p_branch_id
       AND movements.occurred_at >= v_start AND movements.occurred_at < v_range_end
  ),
  day_cancellations AS (
    SELECT cases.* FROM public.order_cancellation_cases AS cases
     WHERE cases.organization_id = p_organization_id
       AND cases.branch_id = p_branch_id
       AND cases.requested_at >= v_start AND cases.requested_at < v_range_end
  ),
  day_remakes AS (
    SELECT remakes.* FROM public.preparation_remakes AS remakes
     WHERE remakes.organization_id = p_organization_id
       AND remakes.branch_id = p_branch_id
       AND remakes.requested_at >= v_start AND remakes.requested_at < v_range_end
  ),
  outstanding AS (
    SELECT
      (SELECT count(*) FROM public.cash_sessions AS sessions
        WHERE sessions.organization_id = p_organization_id
          AND sessions.branch_id = p_branch_id
          AND sessions.operating_day = p_operating_day
          AND sessions.status <> 'closed') AS cash_sessions,
      (SELECT count(*) FROM public.cash_discrepancies AS discrepancies
        JOIN public.cash_sessions AS sessions ON sessions.id = discrepancies.cash_session_id
        WHERE discrepancies.organization_id = p_organization_id
          AND discrepancies.branch_id = p_branch_id
          AND sessions.operating_day = p_operating_day
          AND discrepancies.status = 'open') AS cash_discrepancies,
      (SELECT count(*) FROM public.cash_handovers AS handovers
        JOIN public.cash_sessions AS sessions ON sessions.id = handovers.outgoing_cash_session_id
        WHERE handovers.organization_id = p_organization_id
          AND handovers.branch_id = p_branch_id
          AND sessions.operating_day = p_operating_day
          AND handovers.status = 'pending') AS cash_handovers,
      (SELECT count(*) FROM public.payment_attempts AS attempts
        JOIN public.payments AS payments ON payments.id = attempts.payment_id
        JOIN public.orders AS orders ON orders.id = payments.order_id
        WHERE orders.branch_id = p_branch_id
          AND attempts.created_at >= v_start AND attempts.created_at < v_end
          AND attempts.status IN ('initiated', 'pending', 'unknown')) AS payment_attempts,
      (SELECT count(*) FROM public.payment_reconciliation_cases AS cases
        WHERE cases.organization_id = p_organization_id
          AND cases.branch_id = p_branch_id AND cases.status = 'open'
          AND (
            cases.opened_at >= v_start AND cases.opened_at < v_end
            OR EXISTS (
              SELECT 1 FROM public.payment_attempts AS attempts
               WHERE attempts.payment_id = cases.payment_id
                 AND attempts.created_at >= v_start AND attempts.created_at < v_end
            )
          )) AS reconciliations,
      (SELECT count(*) FROM public.payment_refunds AS refunds
        WHERE refunds.organization_id = p_organization_id
          AND refunds.branch_id = p_branch_id
          AND refunds.requested_at >= v_start AND refunds.requested_at < v_end
          AND refunds.status <> 'succeeded') AS refunds,
      (SELECT count(*) FROM public.order_cancellation_cases AS cases
        WHERE cases.organization_id = p_organization_id
          AND cases.branch_id = p_branch_id
          AND cases.requested_at >= v_start AND cases.requested_at < v_end
          AND cases.status <> 'closed') AS cancellations,
      (SELECT count(*) FROM public.preparation_remakes AS remakes
        WHERE remakes.organization_id = p_organization_id
          AND remakes.branch_id = p_branch_id
          AND remakes.requested_at >= v_start AND remakes.requested_at < v_end
          AND remakes.status NOT IN ('completed', 'cancelled')) AS remakes
  ),
  totals AS (
    SELECT jsonb_build_object(
      'gross_settled_sales', COALESCE((SELECT sum(confirmed_amount) FROM successful_attempts), 0),
      'successful_refunds', COALESCE((SELECT sum(amount) FROM successful_refunds), 0),
      'net_settled_sales',
        COALESCE((SELECT sum(confirmed_amount) FROM successful_attempts), 0) -
        COALESCE((SELECT sum(amount) FROM successful_refunds), 0),
      'cash_receipts', COALESCE((SELECT sum(confirmed_amount) FROM successful_attempts WHERE method = 'cash'), 0),
      'verified_bank_receipts', COALESCE((SELECT sum(confirmed_amount) FROM successful_attempts WHERE method = 'bank_transfer'), 0),
      'cash_refund_payouts', COALESCE((SELECT sum(amount) FROM successful_refunds WHERE refund_method = 'cash_manual'), 0),
      'bank_refund_payouts', COALESCE((SELECT sum(amount) FROM successful_refunds WHERE refund_method = 'bank_transfer_manual'), 0),
      'cash_movement_receipts', COALESCE((SELECT sum(amount) FROM day_movements WHERE movement_type = 'customer_receipt'), 0),
      'cash_movement_refunds', COALESCE((SELECT sum(amount) FROM day_movements WHERE movement_type = 'cash_refund'), 0),
      'cash_top_ups', COALESCE((SELECT sum(amount) FROM day_movements WHERE movement_type = 'top_up'), 0),
      'drawer_closing_expected', COALESCE((SELECT closing_expected_amount FROM final_day_session WHERE status = 'closed'), 0),
      'drawer_closing_actual', COALESCE((SELECT closing_counted_amount FROM final_day_session WHERE status = 'closed'), 0),
      'drawer_variance', COALESCE((SELECT variance_amount FROM final_day_session WHERE status = 'closed'), 0),
      'unpaid_cancellations', (SELECT count(*) FROM day_cancellations WHERE refund_required_amount = 0),
      'paid_cancellations', (SELECT count(*) FROM day_cancellations WHERE refund_required_amount > 0),
      'remakes', (SELECT count(*) FROM day_remakes),
      'completed_remakes', (SELECT count(*) FROM day_remakes WHERE status = 'completed')
    ) AS value
  ),
  source_counts AS (
    SELECT jsonb_build_object(
      'successful_payment_attempts', (SELECT count(*) FROM successful_attempts),
      'successful_refunds', (SELECT count(*) FROM successful_refunds),
      'cash_sessions', (SELECT count(*) FROM day_sessions),
      'cash_movements', (SELECT count(*) FROM day_movements),
      'cancellation_cases', (SELECT count(*) FROM day_cancellations),
      'remakes', (SELECT count(*) FROM day_remakes)
    ) AS value
  ),
  source_references AS (
    SELECT jsonb_build_object(
      'successful_payment_attempt_ids', COALESCE((SELECT jsonb_agg(id::text ORDER BY id) FROM successful_attempts), '[]'::jsonb),
      'successful_refund_ids', COALESCE((SELECT jsonb_agg(id::text ORDER BY id) FROM successful_refunds), '[]'::jsonb),
      'cash_session_ids', COALESCE((SELECT jsonb_agg(id::text ORDER BY sequence, id) FROM day_sessions), '[]'::jsonb),
      'cash_movement_ids', COALESCE((SELECT jsonb_agg(id::text ORDER BY occurred_at, id) FROM day_movements), '[]'::jsonb),
      'cancellation_case_ids', COALESCE((SELECT jsonb_agg(id::text ORDER BY requested_at, id) FROM day_cancellations), '[]'::jsonb),
      'remake_ids', COALESCE((SELECT jsonb_agg(id::text ORDER BY requested_at, id) FROM day_remakes), '[]'::jsonb)
    ) AS value
  ),
  blockers AS (
    SELECT COALESCE(jsonb_agg(jsonb_build_object('code', code, 'count', count_value)
      ORDER BY code) FILTER (WHERE count_value > 0), '[]'::jsonb) AS value
    FROM outstanding, totals, LATERAL (VALUES
      ('cash_session_open', cash_sessions),
      ('cash_discrepancy_open', cash_discrepancies),
      ('cash_handover_open', cash_handovers),
      ('payment_outcome_unknown', payment_attempts),
      ('reconciliation_open', reconciliations),
      ('refund_outstanding', refunds),
      ('cancellation_open', cancellations),
      ('remake_open', remakes),
      ('cash_receipt_ledger_mismatch', CASE
        WHEN (totals.value->>'cash_receipts')::bigint <>
          (totals.value->>'cash_movement_receipts')::bigint THEN 1 ELSE 0 END),
      ('cash_refund_ledger_mismatch', CASE
        WHEN (totals.value->>'cash_refund_payouts')::bigint <>
          (totals.value->>'cash_movement_refunds')::bigint THEN 1 ELSE 0 END),
      ('operating_day_incomplete', CASE WHEN p_source_cutoff < v_end THEN 1 ELSE 0 END)
    ) AS values_table(code, count_value)
  ),
  source_revision AS (
    SELECT encode(sha256(convert_to(concat_ws('|',
      COALESCE((SELECT string_agg(id::text || ':' || status || ':' || confirmed_amount::text, ',' ORDER BY id) FROM successful_attempts), ''),
      COALESCE((SELECT string_agg(id::text || ':' || status || ':' || amount::text, ',' ORDER BY id) FROM successful_refunds), ''),
      COALESCE((SELECT string_agg(id::text || ':' || status || ':' || COALESCE(variance_amount::text, 'none'), ',' ORDER BY id) FROM day_sessions), ''),
      COALESCE((SELECT string_agg(id::text || ':' || movement_type || ':' || amount::text || ':' || direction::text, ',' ORDER BY id) FROM day_movements), ''),
      COALESCE((SELECT string_agg(id::text || ':' || status || ':' || refund_required_amount::text, ',' ORDER BY id) FROM day_cancellations), ''),
      COALESCE((SELECT string_agg(id::text || ':' || status, ',' ORDER BY id) FROM day_remakes), ''),
      (SELECT row_to_json(outstanding)::text FROM outstanding)
    ), 'UTF8')), 'hex') AS value
  )
  SELECT jsonb_build_object(
    'timezone_name', v_timezone,
    'cutoff_minutes', p_cutoff_minutes,
    'window_start', v_start,
    'window_end', v_end,
    'source_cutoff', p_source_cutoff,
    'source_references', source_references.value,
    'source_counts', source_counts.value,
    'totals', totals.value,
    'blockers', blockers.value,
    'source_revision_digest', source_revision.value
  ) INTO STRICT v_result
  FROM totals, source_references, source_counts, blockers, source_revision;

  RETURN v_result;
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'One exact Daily Closing Branch scope is required'
    USING ERRCODE = '42501';
END;
$$;


--
-- Name: require_order_commercial_transition_completion(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_order_commercial_transition_completion() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM public.order_commercial_transition_contexts AS contexts
      JOIN public.order_repricing_acceptances AS acceptances
        ON acceptances.transition_id = NEW.id
     WHERE contexts.id = NEW.context_id
       AND contexts.completed_at IS NOT NULL
       AND contexts.audit_event_id = acceptances.audit_event_id
  ) THEN
    RAISE EXCEPTION 'Order commercial transition requires receipt, acceptance, and Audit Evidence'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: require_order_transition_context_completion(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_order_transition_context_completion() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM public.order_commercial_transition_contexts AS contexts
      JOIN public.orders AS orders
        ON orders.id = contexts.order_id
       AND orders.branch_id = contexts.branch_id
     WHERE contexts.id = NEW.id
       AND contexts.completed_at IS NOT NULL
       AND contexts.audit_event_id IS NOT NULL
       AND orders.lock_version = CASE contexts.operation_type
         WHEN 'draft_create' THEN 0
         ELSE contexts.order_version_at_open + 1
       END
  ) THEN
    RAISE EXCEPTION 'Order commercial mutation requires matching receipt, version, and Audit Evidence'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: require_payment_settlement_transition_completion(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_payment_settlement_transition_completion() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.payment_settlement_transition_contexts AS contexts
     WHERE contexts.id = NEW.id
       AND contexts.applied_at IS NOT NULL
       AND contexts.completed_at IS NOT NULL
       AND contexts.audit_event_id IS NOT NULL
       AND contexts.organization_audit_event_id IS NOT NULL
  )
     OR NOT EXISTS (
       SELECT 1 FROM public.payment_attempts AS attempts
        WHERE attempts.id = NEW.payment_attempt_id
          AND attempts.payment_id = NEW.payment_id
          AND attempts.idempotency_key = NEW.idempotency_key
          AND attempts.status = NEW.expected_attempt_status
     ) THEN
    RAISE EXCEPTION 'Settlement transition must persist both Audits and complete atomically'
      USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END;
$$;


--
-- Name: require_preparation_delivery_context_completion(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_preparation_delivery_context_completion() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.preparation_delivery_contexts AS contexts
     WHERE contexts.id = NEW.id AND contexts.completed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Preparation delivery context must complete in its opening transaction'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_delivery_context_completion';
  END IF;
  RETURN NULL;
END;
$$;


--
-- Name: require_preparation_settlement_completion(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_preparation_settlement_completion() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM public.preparation_settlement_contexts AS contexts
      JOIN public.preparation_dispatches AS dispatches
        ON dispatches.id = contexts.preparation_dispatch_id
      JOIN public.outbox_events AS events
        ON events.id = contexts.outbox_event_id
     WHERE contexts.id = NEW.id
       AND contexts.completed_at IS NOT NULL
       AND dispatches.order_id = contexts.order_id
       AND dispatches.payment_id = contexts.payment_id
       AND dispatches.branch_id = contexts.branch_id
       AND events.aggregate_id = dispatches.id
       AND events.event_type = 'preparation.dispatch_requested'
  ) THEN
    RAISE EXCEPTION 'Settlement-created Preparation handoff must complete atomically'
      USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END;
$$;


--
-- Name: require_preparation_transition_completion(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_preparation_transition_completion() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.preparation_transition_contexts AS contexts
     WHERE contexts.id = NEW.id
       AND contexts.completed_at IS NOT NULL
       AND contexts.audit_event_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Preparation transition context must be completed in its opening transaction'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_transition_context_completion';
  END IF;
  RETURN NULL;
END;
$$;


--
-- Name: retire_order_item_identity(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.retire_order_item_identity() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  UPDATE public.order_item_ownerships
     SET retired_at = transaction_timestamp()
   WHERE order_item_id = OLD.id
     AND order_id = OLD.order_id
     AND retired_at IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'order_item_identity_ownership_missing'
      USING ERRCODE = '23514', CONSTRAINT = 'order_item_identity_ownership_missing';
  END IF;
  RETURN OLD;
END;
$$;


--
-- Name: validate_new_order_item_catalog_terms(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_new_order_item_catalog_terms() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner name;
  owning_organization_id uuid;
  owning_branch_id uuid;
  context_record public.order_commercial_transition_contexts%ROWTYPE;
BEGIN
  SELECT roles.rolname INTO table_owner
    FROM pg_class AS tables
    JOIN pg_roles AS roles ON roles.oid = tables.relowner
   WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  SELECT brands.organization_id, orders.branch_id
    INTO STRICT owning_organization_id, owning_branch_id
    FROM public.orders AS orders
    JOIN public.branches AS branches ON branches.id = orders.branch_id
    JOIN public.brands AS brands ON brands.id = branches.brand_id
   WHERE orders.id = NEW.order_id
     AND orders.status = 'draft'
     AND orders.commercial_schema_version = 2;

  IF NOT public.order_catalog_terms_are_eligible(
    owning_organization_id, owning_branch_id, NEW, true
  ) THEN
    RAISE EXCEPTION 'New Order Item requires exact eligible published Catalog evidence'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO STRICT context_record
    FROM public.order_commercial_transition_contexts
   WHERE backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND operation_type = 'item_add'
     AND order_id = NEW.order_id
     AND order_item_id = NEW.id
     AND branch_id = owning_branch_id
     AND organization_id = owning_organization_id
     AND authorization_locked
     AND completed_at IS NULL;
  UPDATE public.order_commercial_transition_contexts
     SET before_state = 'null'::jsonb,
         after_state = jsonb_build_object(
           'item_id', NEW.id, 'variant_id', NEW.variant_id,
           'price_version_id', NEW.price_version_id,
           'publication_decision_reference', NEW.publication_decision_reference,
           'evidence_fingerprint', NEW.quote_evidence_fingerprint,
           'quantity', NEW.quantity, 'unit_price_amount', NEW.unit_price_amount,
           'line_total_amount', NEW.line_total_amount, 'currency_code', NEW.currency_code
         )
   WHERE id = context_record.id;
  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'New Order Item scope is invalid' USING ERRCODE = '42501';
END;
$$;


--
-- Name: validate_order_operation_receipt_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_order_operation_receipt_insert() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner name;
  context_record public.order_commercial_transition_contexts%ROWTYPE;
  current_order_version integer;
BEGIN
  SELECT roles.rolname INTO table_owner
    FROM pg_class AS tables
    JOIN pg_roles AS roles ON roles.oid = tables.relowner
   WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  SELECT * INTO STRICT context_record
    FROM public.order_commercial_transition_contexts
   WHERE backend_pid = pg_backend_pid()
     AND transaction_id = txid_current()
     AND operation_type = NEW.operation_type
     AND operation_type IN (
       'draft_create', 'item_add', 'item_update', 'item_remove', 'draft_reprice', 'confirm'
     )
     AND order_id = NEW.order_id
     AND branch_id = NEW.branch_id
     AND idempotency_key = NEW.idempotency_key
     AND request_fingerprint = NEW.request_fingerprint
     AND actor_id = NEW.actor_id
     AND ((operation_type IN ('draft_create', 'draft_reprice', 'confirm')
         AND NEW.result_item_id IS NULL)
       OR (operation_type IN ('item_add', 'item_update', 'item_remove')
         AND order_item_id = NEW.result_item_id))
     AND authorization_locked
     AND completed_at IS NULL;
  SELECT lock_version INTO STRICT current_order_version
    FROM public.orders WHERE id = NEW.order_id;
  IF NEW.result_order_version <> current_order_version
    OR (context_record.operation_type = 'draft_create' AND current_order_version <> 0)
    OR (context_record.operation_type <> 'draft_create'
      AND current_order_version <> context_record.order_version_at_open + 1) THEN
    RAISE EXCEPTION 'Order operation receipt has a stale result version'
      USING ERRCODE = '42501';
  END IF;
  NEW.occurred_at := statement_timestamp();
  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'Exact current-transaction Order receipt context is required'
      USING ERRCODE = '42501';
END;
$$;


--
-- Name: validate_order_repricing_acceptance_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_order_repricing_acceptance_insert() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  table_owner name;
BEGIN
  SELECT roles.rolname INTO table_owner
    FROM pg_class AS tables
    JOIN pg_roles AS roles ON roles.oid = tables.relowner
   WHERE tables.oid = TG_RELID;
  IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
    RETURN NEW;
  END IF;

  PERFORM 1
    FROM public.order_commercial_transition_attempts AS attempts
    JOIN public.order_commercial_transition_contexts AS contexts
      ON contexts.id = attempts.context_id
    JOIN public.order_operation_receipts AS receipts
      ON receipts.id = NEW.operation_receipt_id
   WHERE attempts.id = NEW.transition_id
     AND attempts.id = NEW.id
     AND attempts.branch_id = NEW.branch_id
     AND attempts.order_id = NEW.order_id
     AND attempts.order_item_id = NEW.order_item_id
     AND attempts.acceptance_sequence = NEW.acceptance_sequence
     AND attempts.before_price_version_id = NEW.before_price_version_id
     AND attempts.after_price_version_id = NEW.after_price_version_id
     AND attempts.before_evidence_fingerprint = NEW.before_evidence_fingerprint
     AND attempts.after_evidence_fingerprint = NEW.after_evidence_fingerprint
     AND attempts.before_unit_price_amount = NEW.before_unit_price_amount
     AND attempts.after_unit_price_amount = NEW.after_unit_price_amount
     AND attempts.before_publication_decision_reference = NEW.before_publication_decision_reference
     AND attempts.after_publication_decision_reference = NEW.after_publication_decision_reference
     AND attempts.before_quantity = NEW.before_quantity
     AND attempts.after_quantity = NEW.after_quantity
     AND contexts.backend_pid = pg_backend_pid()
     AND contexts.transaction_id = txid_current()
     AND contexts.operation_type = NEW.operation_type
     AND contexts.organization_id = NEW.organization_id
     AND contexts.actor_id = NEW.actor_id
     AND contexts.session_id = NEW.session_id
     AND contexts.correlation_id = NEW.correlation_id
     AND contexts.role_assignment_reference = NEW.role_assignment_reference
     AND contexts.employee_reference IS NOT DISTINCT FROM NEW.employee_reference
     AND contexts.assurance_reference IS NOT DISTINCT FROM NEW.assurance_reference
     AND contexts.request_fingerprint = NEW.request_fingerprint
     AND contexts.audit_event_id IS NULL
     AND receipts.order_id = NEW.order_id
     AND receipts.operation_type = NEW.operation_type
     AND receipts.idempotency_key = NEW.idempotency_key
     AND receipts.actor_id = NEW.actor_id
     AND receipts.xmin::text::bigint = mod(contexts.transaction_id, 4294967296);
  IF NOT FOUND THEN
    RAISE EXCEPTION 'order_repricing_acceptance_transition_mismatch'
      USING ERRCODE = '23514',
        CONSTRAINT = 'order_repricing_acceptance_transition_mismatch';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: validate_preparation_execution_receipt_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_preparation_execution_receipt_insert() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  v_ticket public.preparation_tickets%ROWTYPE;
  v_item public.preparation_items%ROWTYPE;
  v_snapshot_item jsonb;
BEGIN
  SELECT * INTO STRICT v_ticket
    FROM public.preparation_tickets
   WHERE id = NEW.preparation_ticket_id;

  IF v_ticket.organization_id IS DISTINCT FROM NEW.organization_id
     OR v_ticket.branch_id IS DISTINCT FROM NEW.branch_id
     OR v_ticket.lock_version IS DISTINCT FROM NEW.result_ticket_version
     OR NEW.result_snapshot->>'id' IS DISTINCT FROM NEW.preparation_ticket_id::text
     OR NEW.result_snapshot->>'branch_id' IS DISTINCT FROM NEW.branch_id::text
     OR NEW.result_snapshot->>'order_id' IS DISTINCT FROM v_ticket.order_id::text
     OR NEW.result_snapshot->>'status' IS DISTINCT FROM v_ticket.status
     OR NEW.result_snapshot->>'lock_version' IS DISTINCT FROM NEW.result_ticket_version::text
     OR jsonb_typeof(NEW.result_snapshot->'items') IS DISTINCT FROM 'array'
     OR jsonb_array_length(NEW.result_snapshot->'items') IS DISTINCT FROM (
       SELECT count(*)::integer FROM public.preparation_items
        WHERE preparation_ticket_id = NEW.preparation_ticket_id
     ) THEN
    RAISE EXCEPTION 'preparation_execution_receipt_ticket_mismatch'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_ticket_match';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.users
     WHERE id = NEW.actor_id AND organization_id = NEW.organization_id
  ) THEN
    RAISE EXCEPTION 'preparation_execution_receipt_actor_scope_mismatch'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_actor_scope';
  END IF;

  IF NEW.operation_type IN ('item_start', 'item_complete') THEN
    SELECT * INTO STRICT v_item
      FROM public.preparation_items
     WHERE id = NEW.preparation_item_id
       AND preparation_ticket_id = NEW.preparation_ticket_id;
    SELECT value INTO STRICT v_snapshot_item
      FROM jsonb_array_elements(NEW.result_snapshot->'items')
     WHERE value->>'id' = NEW.preparation_item_id::text;
    IF v_snapshot_item->>'status' IS DISTINCT FROM v_item.status
       OR (NEW.operation_type = 'item_start' AND v_item.status <> 'in_progress')
       OR (NEW.operation_type = 'item_complete' AND v_item.status <> 'completed')
       OR v_ticket.status <> 'in_progress' THEN
      RAISE EXCEPTION 'preparation_execution_receipt_item_mismatch'
        USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_item_match';
    END IF;
  ELSIF v_ticket.status <> 'completed' THEN
    RAISE EXCEPTION 'preparation_execution_receipt_completion_mismatch'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_completion_match';
  END IF;

  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'preparation_execution_receipt_evidence_missing'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_execution_receipt_evidence_match';
END;
$$;


--
-- Name: validate_preparation_item_source_evidence(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_preparation_item_source_evidence() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM public.order_items
     WHERE order_items.id = NEW.source_order_item_id
       AND order_items.order_id = NEW.order_id
       AND order_items.product_id = NEW.product_id
       AND order_items.product_name_snapshot = NEW.product_name_snapshot
       AND order_items.variant_id = NEW.variant_id
       AND order_items.variant_name_snapshot = NEW.variant_name_snapshot
       AND order_items.modifier_snapshot = NEW.modifier_snapshot
       AND order_items.confirmed_at IS NOT NULL
       AND order_items.confirmed_at IS NOT DISTINCT FROM NEW.source_confirmed_at
       AND order_items.price_version_id = NEW.source_price_version_id
       AND order_items.publication_decision_reference = NEW.source_publication_decision_reference
       AND order_items.quote_evidence_fingerprint = NEW.source_quote_evidence_fingerprint
       AND order_items.quantity = NEW.quantity
       AND order_items.note IS NOT DISTINCT FROM NEW.note
  ) THEN
    RAISE EXCEPTION 'preparation_item_source_evidence_mismatch'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_item_source_evidence_exact';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: validate_preparation_ticket_organization(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_preparation_ticket_organization() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM public.preparation_dispatches
      JOIN public.branches
        ON branches.id = preparation_dispatches.branch_id
      JOIN public.brands ON brands.id = branches.brand_id
     WHERE preparation_dispatches.id = NEW.preparation_dispatch_id
       AND preparation_dispatches.order_id = NEW.order_id
       AND preparation_dispatches.branch_id = NEW.branch_id
       AND brands.organization_id = NEW.organization_id
  ) THEN
    RAISE EXCEPTION 'preparation_ticket_organization_scope_mismatch'
      USING ERRCODE = '23514', CONSTRAINT = 'preparation_ticket_organization_scope';
  END IF;
  RETURN NEW;
END;
$$;


--
-- Name: workforce_protect_employee_branch_assignment(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.workforce_protect_employee_branch_assignment() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  termination_changed boolean;
  supersession_changed boolean;
  incoming_count integer;
  predecessor_generation integer;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.terminated_at IS NOT NULL
       OR NEW.termination_approval_reference IS NOT NULL
       OR NEW.ended_by_actor_reference IS NOT NULL
       OR NEW.superseded_by_assignment_id IS NOT NULL
       OR NEW.superseded_at IS NOT NULL
       OR NEW.lock_version <> 0
       OR NEW.created_at <> NEW.updated_at THEN
      RAISE EXCEPTION USING ERRCODE = 'P2A04',
        MESSAGE = 'invalid initial employee branch assignment lifecycle';
    END IF;

    SELECT count(*), min(supersession_generation)
      INTO incoming_count, predecessor_generation
      FROM public.employee_branch_assignments
     WHERE superseded_by_assignment_id = NEW.id
       AND organization_id = NEW.organization_id
       AND employee_id = NEW.employee_id;

    IF incoming_count = 0 THEN
      IF NEW.supersession_generation <> 0 THEN
        RAISE EXCEPTION USING ERRCODE = 'P2A04',
          MESSAGE = 'root employee branch assignment generation must be zero';
      END IF;
    ELSIF incoming_count = 1 THEN
      IF predecessor_generation = 2147483647 THEN
        RAISE EXCEPTION USING ERRCODE = 'P2A02',
          MESSAGE = 'employee branch assignment generation overflow';
      END IF;
      IF NEW.supersession_generation <> predecessor_generation + 1 THEN
        RAISE EXCEPTION USING ERRCODE = 'P2A02',
          MESSAGE = 'invalid employee branch assignment successor generation';
      END IF;
    ELSE
      RAISE EXCEPTION USING ERRCODE = 'P2A03',
        MESSAGE = 'invalid employee branch assignment predecessor count';
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION USING ERRCODE = 'P2A04',
      MESSAGE = 'employee branch assignment history cannot be deleted';
  END IF;

  IF ROW(NEW.id, NEW.organization_id, NEW.brand_id, NEW.employee_id, NEW.branch_id,
         NEW.assignment_kind, NEW.effective_from, NEW.effective_until, NEW.reason,
         NEW.owner_approval_reference, NEW.approved_by_actor_reference,
         NEW.supersession_generation, NEW.created_at)
     IS DISTINCT FROM
     ROW(OLD.id, OLD.organization_id, OLD.brand_id, OLD.employee_id, OLD.branch_id,
         OLD.assignment_kind, OLD.effective_from, OLD.effective_until, OLD.reason,
         OLD.owner_approval_reference, OLD.approved_by_actor_reference,
         OLD.supersession_generation, OLD.created_at) THEN
    RAISE EXCEPTION USING ERRCODE = 'P2A04',
      MESSAGE = 'immutable employee branch assignment fact changed';
  END IF;

  termination_changed :=
    ROW(NEW.terminated_at, NEW.termination_approval_reference, NEW.ended_by_actor_reference)
    IS DISTINCT FROM
    ROW(OLD.terminated_at, OLD.termination_approval_reference, OLD.ended_by_actor_reference);
  supersession_changed := ROW(NEW.superseded_by_assignment_id, NEW.superseded_at)
    IS DISTINCT FROM ROW(OLD.superseded_by_assignment_id, OLD.superseded_at);

  IF termination_changed AND supersession_changed THEN
    RAISE EXCEPTION USING ERRCODE = 'P2A06',
      MESSAGE = 'termination and supersession cannot transition together';
  ELSIF termination_changed THEN
    IF OLD.terminated_at IS NOT NULL
       OR OLD.termination_approval_reference IS NOT NULL
       OR OLD.ended_by_actor_reference IS NOT NULL
       OR NEW.terminated_at IS NULL
       OR NEW.termination_approval_reference IS NULL
       OR NEW.ended_by_actor_reference IS NULL
       OR OLD.superseded_by_assignment_id IS NOT NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P2A05',
        MESSAGE = 'invalid employee branch assignment termination transition';
    END IF;
  ELSIF supersession_changed THEN
    IF OLD.superseded_by_assignment_id IS NOT NULL
       OR OLD.superseded_at IS NOT NULL
       OR NEW.superseded_by_assignment_id IS NULL
       OR NEW.superseded_at IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P2A01',
        MESSAGE = 'invalid employee branch assignment supersession transition';
    END IF;
  ELSE
    RAISE EXCEPTION USING ERRCODE = 'P2A04',
      MESSAGE = 'update changes no authorized lifecycle fact';
  END IF;

  IF NEW.lock_version <> OLD.lock_version + 1 OR NEW.updated_at <= OLD.updated_at THEN
    RAISE EXCEPTION USING ERRCODE = 'P2A04',
      MESSAGE = 'lifecycle update lacks exact lock/timestamp advance';
  END IF;
  IF supersession_changed AND NEW.superseded_at <> NEW.updated_at THEN
    RAISE EXCEPTION USING ERRCODE = 'P2A04',
      MESSAGE = 'supersession timestamp must equal update timestamp';
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: workforce_reject_history_truncate(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.workforce_reject_history_truncate() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
BEGIN
  RAISE EXCEPTION USING ERRCODE = 'P2A04',
    MESSAGE = 'Workforce history cannot be truncated';
END
$$;


--
-- Name: workforce_validate_assignment_supersession(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.workforce_validate_assignment_supersession() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog', 'public'
    AS $$
DECLARE
  subject public.employee_branch_assignments%ROWTYPE;
  successor_generation integer;
  incoming_count integer;
  predecessor_generation integer;
BEGIN
  SELECT * INTO subject
    FROM public.employee_branch_assignments
   WHERE id = NEW.id
   FOR KEY SHARE;
  IF NOT FOUND THEN RETURN NULL; END IF;

  IF subject.superseded_by_assignment_id IS NOT NULL THEN
    SELECT supersession_generation
      INTO successor_generation
      FROM public.employee_branch_assignments
     WHERE id = subject.superseded_by_assignment_id
       AND organization_id = subject.organization_id
       AND employee_id = subject.employee_id;

    IF FOUND THEN
      IF subject.supersession_generation = 2147483647 THEN
        RAISE EXCEPTION USING ERRCODE = 'P2A02',
          MESSAGE = 'employee branch assignment generation overflow';
      END IF;
      IF successor_generation <> subject.supersession_generation + 1 THEN
        RAISE EXCEPTION USING ERRCODE = 'P2A02',
          MESSAGE = 'invalid employee branch assignment successor generation';
      END IF;
    END IF;
  END IF;

  SELECT count(*), min(supersession_generation)
    INTO incoming_count, predecessor_generation
    FROM public.employee_branch_assignments
   WHERE superseded_by_assignment_id = subject.id
     AND organization_id = subject.organization_id
     AND employee_id = subject.employee_id;

  IF incoming_count > 1 THEN
    RAISE EXCEPTION USING ERRCODE = 'P2A03',
      MESSAGE = 'invalid employee branch assignment predecessor count';
  ELSIF incoming_count = 1 THEN
    IF predecessor_generation = 2147483647 THEN
      RAISE EXCEPTION USING ERRCODE = 'P2A02',
        MESSAGE = 'employee branch assignment generation overflow';
    END IF;
    IF subject.supersession_generation <> predecessor_generation + 1 THEN
      RAISE EXCEPTION USING ERRCODE = 'P2A02',
        MESSAGE = 'invalid employee branch assignment successor generation';
    END IF;
  ELSIF subject.supersession_generation <> 0 THEN
    RAISE EXCEPTION USING ERRCODE = 'P2A03',
      MESSAGE = 'non-root employee branch assignment has no predecessor';
  END IF;
  RETURN NULL;
END
$$;


--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);


--
-- Name: audit_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.audit_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    branch_id uuid NOT NULL,
    actor_type character varying NOT NULL,
    actor_id uuid,
    event_type character varying NOT NULL,
    subject_type character varying NOT NULL,
    subject_id uuid NOT NULL,
    idempotency_key character varying NOT NULL,
    request_id character varying,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT audit_events_actor_valid CHECK ((((actor_type)::text = ANY (ARRAY[('user'::character varying)::text, ('system'::character varying)::text])) AND ((((actor_type)::text = 'user'::text) AND (actor_id IS NOT NULL)) OR (((actor_type)::text = 'system'::text) AND (actor_id IS NULL)))))
);


--
-- Name: authentication_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.authentication_sessions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    secret_verifier_digest character varying(64) NOT NULL,
    csrf_verifier_digest character varying(64) NOT NULL,
    authenticated_at timestamp(6) with time zone NOT NULL,
    last_seen_at timestamp(6) with time zone NOT NULL,
    idle_expires_at timestamp(6) with time zone NOT NULL,
    absolute_expires_at timestamp(6) with time zone NOT NULL,
    revoked_at timestamp(6) with time zone,
    revocation_reason character varying(100),
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT authentication_sessions_csrf_digest_format CHECK (((csrf_verifier_digest)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT authentication_sessions_expiry_order CHECK ((idle_expires_at <= absolute_expires_at)),
    CONSTRAINT authentication_sessions_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT authentication_sessions_secret_digest_format CHECK (((secret_verifier_digest)::text ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: bank_transfer_beneficiary_configurations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bank_transfer_beneficiary_configurations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    organization_id uuid CONSTRAINT bank_transfer_beneficiary_configuratio_organization_id_not_null NOT NULL,
    branch_id uuid NOT NULL,
    version integer NOT NULL,
    bank_name character varying(160) NOT NULL,
    account_holder character varying(160) CONSTRAINT bank_transfer_beneficiary_configuration_account_holder_not_null NOT NULL,
    account_number_ciphertext text CONSTRAINT bank_transfer_beneficiary_co_account_number_ciphertext_not_null NOT NULL,
    account_number_digest character varying(64) CONSTRAINT bank_transfer_beneficiary_config_account_number_digest_not_null NOT NULL,
    account_number_last4 character varying(4) CONSTRAINT bank_transfer_beneficiary_configu_account_number_last4_not_null NOT NULL,
    qr_payload_ciphertext text,
    qr_payload_digest character varying(64),
    configuration_digest character varying(64) CONSTRAINT bank_transfer_beneficiary_configu_configuration_digest_not_null NOT NULL,
    status character varying(24) DEFAULT 'active'::character varying NOT NULL,
    effective_from timestamp(6) with time zone CONSTRAINT bank_transfer_beneficiary_configuration_effective_from_not_null NOT NULL,
    revoked_at timestamp(6) with time zone,
    supersedes_configuration_id uuid,
    configured_by_owner_membership_id uuid CONSTRAINT bank_transfer_beneficiary_c_configured_by_owner_member_not_null NOT NULL,
    revoked_by_owner_membership_id uuid,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT bank_beneficiaries_digest_format CHECK ((((account_number_digest)::text ~ '^[0-9a-f]{64}$'::text) AND ((configuration_digest)::text ~ '^[0-9a-f]{64}$'::text) AND ((qr_payload_digest IS NULL) OR ((qr_payload_digest)::text ~ '^[0-9a-f]{64}$'::text)))),
    CONSTRAINT bank_beneficiaries_mask_suffix_format CHECK (((account_number_last4)::text ~ '^[[:alnum:]]{1,4}$'::text)),
    CONSTRAINT bank_beneficiaries_qr_pair CHECK (((qr_payload_ciphertext IS NULL) = (qr_payload_digest IS NULL))),
    CONSTRAINT bank_beneficiaries_revocation_state CHECK (((((status)::text = 'active'::text) AND (revoked_at IS NULL) AND (revoked_by_owner_membership_id IS NULL)) OR (((status)::text = 'revoked'::text) AND (revoked_at IS NOT NULL) AND (revoked_by_owner_membership_id IS NOT NULL)))),
    CONSTRAINT bank_beneficiaries_status_allowed CHECK (((status)::text = ANY (ARRAY[('active'::character varying)::text, ('revoked'::character varying)::text]))),
    CONSTRAINT bank_beneficiaries_version_positive CHECK ((version > 0))
);


--
-- Name: branches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.branches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    name character varying(200) NOT NULL,
    timezone_name character varying(100) NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    organization_id uuid NOT NULL,
    platform_status character varying(24) DEFAULT 'active'::character varying NOT NULL,
    platform_metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    CONSTRAINT branches_name_nonblank CHECK ((length(translate((name)::text, (((((chr(32) || chr(9)) || chr(10)) || chr(13)) || chr(12)) || chr(11)), ''::text)) > 0)),
    CONSTRAINT branches_platform_status_allowed CHECK (((platform_status)::text = ANY (ARRAY[('active'::character varying)::text, ('suspended'::character varying)::text, ('closed'::character varying)::text]))),
    CONSTRAINT branches_timezone_name_nonblank CHECK ((length(translate((timezone_name)::text, (((((chr(32) || chr(9)) || chr(10)) || chr(13)) || chr(12)) || chr(11)), ''::text)) > 0))
);


--
-- Name: brand_owner_memberships; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.brand_owner_memberships (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    owner_identity_id uuid NOT NULL,
    owner_invitation_id uuid,
    predecessor_membership_id uuid,
    status character varying(24) DEFAULT 'invited'::character varying NOT NULL,
    generation integer DEFAULT 1 NOT NULL,
    effective_from timestamp(6) with time zone,
    ended_at timestamp(6) with time zone,
    end_reason character varying(160),
    governance_policy_version character varying(32) NOT NULL,
    transition_actor_type character varying(24) NOT NULL,
    transition_actor_id uuid NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    suspension_proposal_id uuid,
    suspended_at timestamp(6) with time zone,
    CONSTRAINT brand_owner_memberships_actor_type CHECK (((transition_actor_type)::text = ANY (ARRAY[('platform_root'::character varying)::text, ('brand_owner'::character varying)::text, ('system'::character varying)::text]))),
    CONSTRAINT brand_owner_memberships_end_after_start CHECK (((ended_at IS NULL) OR (effective_from IS NULL) OR (ended_at >= effective_from))),
    CONSTRAINT brand_owner_memberships_generation_positive CHECK ((generation > 0)),
    CONSTRAINT brand_owner_memberships_lifecycle_interval CHECK (((((status)::text = 'invited'::text) AND (effective_from IS NULL) AND (ended_at IS NULL)) OR (((status)::text = ANY (ARRAY[('active'::character varying)::text, ('suspended'::character varying)::text])) AND (effective_from IS NOT NULL) AND (ended_at IS NULL)) OR (((status)::text = 'departed'::text) AND (effective_from IS NOT NULL) AND (ended_at IS NOT NULL)) OR (((status)::text = 'revoked'::text) AND (ended_at IS NOT NULL) AND ((effective_from IS NOT NULL) OR ((owner_invitation_id IS NOT NULL) AND (effective_from IS NULL) AND ((end_reason)::text = 'Owner invitation expired without acceptance'::text)))))),
    CONSTRAINT brand_owner_memberships_status_allowed CHECK (((status)::text = ANY (ARRAY[('invited'::character varying)::text, ('active'::character varying)::text, ('suspended'::character varying)::text, ('departed'::character varying)::text, ('revoked'::character varying)::text]))),
    CONSTRAINT brand_owner_memberships_suspension_evidence CHECK ((((status)::text <> 'suspended'::text) OR (suspended_at IS NOT NULL)))
);


--
-- Name: brands; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.brands (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    name character varying(200) NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    slug character varying(100) NOT NULL,
    platform_status character varying(24) DEFAULT 'active'::character varying NOT NULL,
    platform_metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    CONSTRAINT brands_name_nonblank CHECK ((length(translate((name)::text, (((((chr(32) || chr(9)) || chr(10)) || chr(13)) || chr(12)) || chr(11)), ''::text)) > 0)),
    CONSTRAINT brands_platform_status_allowed CHECK (((platform_status)::text = ANY (ARRAY[('active'::character varying)::text, ('suspended'::character varying)::text, ('closed'::character varying)::text]))),
    CONSTRAINT brands_slug_format CHECK (((slug)::text ~ '^[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?$'::text))
);


--
-- Name: business_action_assurances; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.business_action_assurances (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ceremony_id uuid NOT NULL,
    credential_id uuid NOT NULL,
    user_id uuid NOT NULL,
    session_id uuid NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    action_code character varying(120) NOT NULL,
    resource_type character varying(80) NOT NULL,
    resource_reference character varying(160) NOT NULL,
    approval_decision character varying(80) NOT NULL,
    intent_digest character varying(64) NOT NULL,
    verified_at timestamp(6) with time zone NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    consumed_at timestamp(6) with time zone,
    consumption_reference uuid,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT business_action_assurances_consumption_order CHECK (((consumed_at IS NULL) OR (consumed_at >= verified_at))),
    CONSTRAINT business_action_assurances_consumption_pair CHECK (((consumed_at IS NULL) = (consumption_reference IS NULL))),
    CONSTRAINT business_action_assurances_digest_format CHECK (((intent_digest)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT business_action_assurances_positive_window CHECK ((expires_at > verified_at))
);


--
-- Name: business_authentication_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.business_authentication_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    session_id uuid,
    organization_id uuid NOT NULL,
    branch_id uuid,
    action character varying(120) NOT NULL,
    target_type character varying(80) NOT NULL,
    target_reference character varying(160) NOT NULL,
    outcome character varying(24) NOT NULL,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT business_authentication_events_outcome_allowed CHECK (((outcome)::text = ANY (ARRAY[('succeeded'::character varying)::text, ('failed'::character varying)::text, ('denied'::character varying)::text, ('consumed'::character varying)::text, ('revoked'::character varying)::text])))
);


--
-- Name: business_webauthn_accounts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.business_webauthn_accounts (
    user_id uuid NOT NULL,
    user_handle character varying(128) NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);


--
-- Name: business_webauthn_ceremonies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.business_webauthn_ceremonies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    session_id uuid,
    organization_id uuid NOT NULL,
    branch_id uuid,
    purpose character varying(32) NOT NULL,
    action_code character varying(120),
    resource_type character varying(80),
    resource_reference character varying(160),
    approval_decision character varying(80),
    intent_digest character varying(64),
    challenge text NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    verification_started_at timestamp(6) with time zone,
    consumed_at timestamp(6) with time zone,
    outcome character varying(24),
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT business_webauthn_ceremonies_action_binding CHECK ((((purpose)::text = 'action_step_up'::text) = ((action_code IS NOT NULL) AND (resource_type IS NOT NULL) AND (resource_reference IS NOT NULL) AND (approval_decision IS NOT NULL) AND (intent_digest IS NOT NULL)))),
    CONSTRAINT business_webauthn_ceremonies_consumption_order CHECK (((consumed_at IS NULL) OR (consumed_at >= created_at))),
    CONSTRAINT business_webauthn_ceremonies_digest_format CHECK (((intent_digest IS NULL) OR ((intent_digest)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT business_webauthn_ceremonies_purpose_allowed CHECK (((purpose)::text = ANY (ARRAY[('registration'::character varying)::text, ('authentication'::character varying)::text, ('session_mfa'::character varying)::text, ('action_step_up'::character varying)::text]))),
    CONSTRAINT business_webauthn_ceremonies_session_scope CHECK ((((purpose)::text = 'authentication'::text) = (session_id IS NULL)))
);


--
-- Name: business_webauthn_credentials; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.business_webauthn_credentials (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    credential_id character varying(1024) NOT NULL,
    public_key text NOT NULL,
    sign_count bigint DEFAULT 0 NOT NULL,
    nickname character varying(120) NOT NULL,
    authenticator_attachment character varying(32),
    transports jsonb DEFAULT '[]'::jsonb NOT NULL,
    backup_eligible boolean DEFAULT false NOT NULL,
    backed_up boolean DEFAULT false NOT NULL,
    last_used_at timestamp(6) with time zone,
    revoked_at timestamp(6) with time zone,
    revocation_reason character varying(160),
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT business_webauthn_credentials_revocation_pair CHECK (((revoked_at IS NULL) = (revocation_reason IS NULL))),
    CONSTRAINT business_webauthn_credentials_sign_count_nonnegative CHECK ((sign_count >= 0)),
    CONSTRAINT business_webauthn_credentials_transports_array CHECK (((jsonb_typeof(transports) = 'array'::text) AND (jsonb_array_length(transports) <= 8)))
);


--
-- Name: cash_counts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cash_counts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    cash_session_id uuid NOT NULL,
    count_type character varying(24) NOT NULL,
    expected_amount bigint NOT NULL,
    actual_amount bigint NOT NULL,
    variance_amount bigint NOT NULL,
    actor_id uuid NOT NULL,
    reason character varying(500),
    idempotency_key character varying(200) NOT NULL,
    counted_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT cash_counts_amounts_valid CHECK (((expected_amount >= 0) AND (actual_amount >= 0) AND (variance_amount = (actual_amount - expected_amount)))),
    CONSTRAINT cash_counts_type_allowed CHECK (((count_type)::text = ANY (ARRAY[('opening'::character varying)::text, ('closing'::character varying)::text, ('handover'::character varying)::text, ('forced_close'::character varying)::text]))),
    CONSTRAINT cash_counts_variance_reason_required CHECK (((variance_amount = 0) OR ((length(btrim((reason)::text)) >= 1) AND (length(btrim((reason)::text)) <= 500))))
);


--
-- Name: cash_discrepancies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cash_discrepancies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    cash_session_id uuid NOT NULL,
    cash_count_id uuid,
    kind character varying(32) NOT NULL,
    variance_amount bigint NOT NULL,
    reason character varying(500) NOT NULL,
    status character varying(16) DEFAULT 'open'::character varying NOT NULL,
    disposition character varying(64),
    disposition_reason character varying(500),
    disposed_by_actor_id uuid,
    disposition_idempotency_key character varying(200),
    opened_at timestamp(6) without time zone NOT NULL,
    disposed_at timestamp(6) without time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT cash_discrepancies_kind_variance_valid CHECK ((((kind)::text = ANY (ARRAY[('opening'::character varying)::text, ('closing'::character varying)::text, ('handover'::character varying)::text, ('forced_close'::character varying)::text])) AND (variance_amount <> 0))),
    CONSTRAINT cash_discrepancies_status_shape CHECK (((((status)::text = 'open'::text) AND (disposition IS NULL) AND (disposition_reason IS NULL) AND (disposed_by_actor_id IS NULL) AND (disposition_idempotency_key IS NULL) AND (disposed_at IS NULL)) OR (((status)::text = 'disposed'::text) AND ((disposition)::text = ANY (ARRAY[('count_confirmed'::character varying)::text, ('custody_exception'::character varying)::text, ('source_evidence_missing'::character varying)::text, ('linked_correction_required'::character varying)::text])) AND ((length(btrim((disposition_reason)::text)) >= 1) AND (length(btrim((disposition_reason)::text)) <= 500)) AND (disposed_by_actor_id IS NOT NULL) AND (disposition_idempotency_key IS NOT NULL) AND (disposed_at IS NOT NULL))))
);


--
-- Name: cash_drawers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cash_drawers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    code character varying(32) DEFAULT 'SHARED'::character varying NOT NULL,
    currency_code character varying(3) DEFAULT 'VND'::character varying NOT NULL,
    status character varying(16) DEFAULT 'active'::character varying NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT cash_drawers_active_only CHECK (((status)::text = 'active'::text)),
    CONSTRAINT cash_drawers_currency_vnd CHECK (((currency_code)::text = 'VND'::text)),
    CONSTRAINT cash_drawers_single_code CHECK (((code)::text = 'SHARED'::text))
);


--
-- Name: cash_handovers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cash_handovers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    outgoing_cash_session_id uuid NOT NULL,
    incoming_cash_session_id uuid,
    outgoing_actor_id uuid NOT NULL,
    incoming_actor_id uuid NOT NULL,
    expected_amount bigint NOT NULL,
    actual_amount bigint NOT NULL,
    variance_amount bigint NOT NULL,
    reason character varying(500),
    status character varying(16) DEFAULT 'pending'::character varying NOT NULL,
    request_idempotency_key character varying(200) NOT NULL,
    acceptance_idempotency_key character varying(200),
    requested_at timestamp(6) without time zone NOT NULL,
    accepted_at timestamp(6) without time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT cash_handovers_amounts_valid CHECK (((expected_amount >= 0) AND (actual_amount >= 0) AND (variance_amount = (actual_amount - expected_amount)))),
    CONSTRAINT cash_handovers_distinct_actors CHECK ((outgoing_actor_id <> incoming_actor_id)),
    CONSTRAINT cash_handovers_status_shape CHECK (((((status)::text = 'pending'::text) AND (incoming_cash_session_id IS NULL) AND (acceptance_idempotency_key IS NULL) AND (accepted_at IS NULL)) OR (((status)::text = 'accepted'::text) AND (incoming_cash_session_id IS NOT NULL) AND (acceptance_idempotency_key IS NOT NULL) AND (accepted_at IS NOT NULL)))),
    CONSTRAINT cash_handovers_variance_reason_required CHECK (((variance_amount = 0) OR ((length(btrim((reason)::text)) >= 1) AND (length(btrim((reason)::text)) <= 500))))
);


--
-- Name: cash_movement_authorizations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cash_movement_authorizations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    cash_session_id uuid NOT NULL,
    cash_discrepancy_id uuid,
    movement_type character varying(32) NOT NULL,
    direction smallint NOT NULL,
    amount bigint NOT NULL,
    source_classification character varying(64) NOT NULL,
    reason character varying(500) NOT NULL,
    approval_evidence_digest character varying(64) NOT NULL,
    execution_evidence_digest character varying(64),
    status character varying(16) DEFAULT 'approved'::character varying NOT NULL,
    approved_by_actor_id uuid NOT NULL,
    executed_by_actor_id uuid,
    approval_idempotency_key character varying(200) NOT NULL,
    execution_idempotency_key character varying(200),
    approved_at timestamp(6) without time zone NOT NULL,
    executed_at timestamp(6) without time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT cash_movement_authorizations_approval_evidence CHECK (((length(btrim((source_classification)::text)) >= 1) AND (length(btrim((source_classification)::text)) <= 64) AND ((length(btrim((reason)::text)) >= 1) AND (length(btrim((reason)::text)) <= 500)) AND ((approval_evidence_digest)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT cash_movement_authorizations_direction_link CHECK (((((movement_type)::text = 'top_up'::text) AND (direction = 1) AND (cash_discrepancy_id IS NULL)) OR (((movement_type)::text = 'correction'::text) AND (direction = ANY (ARRAY['-1'::integer, 1])) AND (cash_discrepancy_id IS NOT NULL)))),
    CONSTRAINT cash_movement_authorizations_execution_shape CHECK (((((status)::text = 'approved'::text) AND (executed_by_actor_id IS NULL) AND (execution_idempotency_key IS NULL) AND (execution_evidence_digest IS NULL) AND (executed_at IS NULL)) OR (((status)::text = 'executed'::text) AND (executed_by_actor_id IS NOT NULL) AND (executed_by_actor_id <> approved_by_actor_id) AND (execution_idempotency_key IS NOT NULL) AND ((execution_evidence_digest)::text ~ '^[0-9a-f]{64}$'::text) AND (executed_at IS NOT NULL)))),
    CONSTRAINT cash_movement_authorizations_kind_amount CHECK ((((movement_type)::text = ANY (ARRAY[('top_up'::character varying)::text, ('correction'::character varying)::text])) AND (amount > 0)))
);


--
-- Name: cash_movements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cash_movements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    cash_session_id uuid NOT NULL,
    movement_type character varying(32) NOT NULL,
    direction smallint NOT NULL,
    amount bigint NOT NULL,
    currency_code character varying(3) DEFAULT 'VND'::character varying NOT NULL,
    source_type character varying(64) NOT NULL,
    source_id uuid NOT NULL,
    actor_id uuid NOT NULL,
    evidence_digest character varying(64),
    occurred_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT cash_movements_digest_valid CHECK (((evidence_digest IS NULL) OR ((evidence_digest)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT cash_movements_direction_valid CHECK (((((movement_type)::text = ANY (ARRAY[('customer_receipt'::character varying)::text, ('top_up'::character varying)::text])) AND (direction = 1)) OR (((movement_type)::text = 'cash_refund'::text) AND (direction = '-1'::integer)) OR (((movement_type)::text = 'correction'::text) AND (direction = ANY (ARRAY['-1'::integer, 1]))))),
    CONSTRAINT cash_movements_money_valid CHECK (((amount > 0) AND ((currency_code)::text = 'VND'::text))),
    CONSTRAINT cash_movements_type_allowed CHECK (((movement_type)::text = ANY (ARRAY[('customer_receipt'::character varying)::text, ('cash_refund'::character varying)::text, ('top_up'::character varying)::text, ('correction'::character varying)::text])))
);


--
-- Name: cash_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cash_sessions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    cash_drawer_id uuid NOT NULL,
    previous_cash_session_id uuid,
    operating_day date NOT NULL,
    sequence integer NOT NULL,
    status character varying(32) NOT NULL,
    custodian_actor_id uuid NOT NULL,
    opening_expected_amount bigint NOT NULL,
    opening_counted_amount bigint NOT NULL,
    closing_expected_amount bigint,
    closing_counted_amount bigint,
    variance_amount bigint,
    count_reason character varying(500),
    discrepancy_disposition character varying(64),
    disposition_reason character varying(500),
    disposition_actor_id uuid,
    opened_at timestamp(6) without time zone NOT NULL,
    counted_at timestamp(6) without time zone,
    disposed_at timestamp(6) without time zone,
    closed_by_actor_id uuid,
    closed_at timestamp(6) without time zone,
    open_idempotency_key character varying(200) NOT NULL,
    close_idempotency_key character varying(200),
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    forced_close boolean DEFAULT false NOT NULL,
    forced_close_reason character varying(500),
    CONSTRAINT cash_sessions_close_shape CHECK (((((status)::text = 'closed'::text) AND (closed_by_actor_id IS NOT NULL) AND (closed_at IS NOT NULL) AND (closing_counted_amount IS NOT NULL) AND ((variance_amount = 0) OR (discrepancy_disposition IS NOT NULL) OR forced_close)) OR (((status)::text <> 'closed'::text) AND (closed_by_actor_id IS NULL) AND (closed_at IS NULL)))),
    CONSTRAINT cash_sessions_count_shape CHECK ((((closing_counted_amount IS NULL) AND (closing_expected_amount IS NULL) AND (variance_amount IS NULL) AND (counted_at IS NULL)) OR ((closing_counted_amount >= 0) AND (closing_expected_amount >= 0) AND (variance_amount = (closing_counted_amount - closing_expected_amount)) AND (counted_at IS NOT NULL)))),
    CONSTRAINT cash_sessions_disposition_shape CHECK ((((discrepancy_disposition IS NULL) AND (disposition_reason IS NULL) AND (disposition_actor_id IS NULL) AND (disposed_at IS NULL)) OR ((variance_amount <> 0) AND ((discrepancy_disposition)::text = ANY (ARRAY[('count_confirmed'::character varying)::text, ('custody_exception'::character varying)::text, ('source_evidence_missing'::character varying)::text, ('linked_correction_required'::character varying)::text])) AND ((length(btrim((disposition_reason)::text)) >= 1) AND (length(btrim((disposition_reason)::text)) <= 500)) AND (disposition_actor_id IS NOT NULL) AND (disposed_at IS NOT NULL)))),
    CONSTRAINT cash_sessions_forced_close_shape CHECK ((((NOT forced_close) AND (forced_close_reason IS NULL)) OR (forced_close AND ((status)::text = 'closed'::text) AND ((length(btrim((forced_close_reason)::text)) >= 1) AND (length(btrim((forced_close_reason)::text)) <= 500))))),
    CONSTRAINT cash_sessions_opening_valid CHECK (((sequence > 0) AND (opening_expected_amount >= 0) AND (opening_counted_amount >= 0))),
    CONSTRAINT cash_sessions_status_allowed CHECK (((status)::text = ANY (ARRAY[('open'::character varying)::text, ('counting'::character varying)::text, ('discrepancy_review'::character varying)::text, ('handover_pending'::character varying)::text, ('closed'::character varying)::text]))),
    CONSTRAINT cash_sessions_variance_reason_required CHECK (((variance_amount IS NULL) OR (variance_amount = 0) OR ((length(btrim((count_reason)::text)) >= 1) AND (length(btrim((count_reason)::text)) <= 500))))
);


--
-- Name: catalog_branch_assortments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_branch_assortments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    brand_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    variant_id uuid NOT NULL,
    included boolean DEFAULT false NOT NULL,
    available boolean DEFAULT false NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT catalog_branch_assortments_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT catalog_branch_assortments_position_nonnegative CHECK (("position" >= 0))
);


--
-- Name: catalog_branch_availability_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_branch_availability_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    catalog_branch_assortment_id uuid CONSTRAINT catalog_branch_availability_catalog_branch_assortment__not_null NOT NULL,
    catalog_variant_id uuid NOT NULL,
    previous_available boolean NOT NULL,
    available boolean NOT NULL,
    reason character varying(500),
    expected_restored_at timestamp(6) without time zone,
    actor_id uuid NOT NULL,
    idempotency_key character varying(200) NOT NULL,
    occurred_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT catalog_branch_availability_events_shape CHECK (((previous_available IS DISTINCT FROM available) AND (available OR ((reason IS NOT NULL) AND (length(btrim((reason)::text)) >= 1) AND (length(btrim((reason)::text)) <= 500))) AND ((available = false) OR (expected_restored_at IS NULL))))
);


--
-- Name: catalog_branch_menus; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_branch_menus (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    brand_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    publication_status character varying(16) DEFAULT 'draft'::character varying NOT NULL,
    published_at timestamp(6) with time zone,
    publication_revision integer DEFAULT 0 NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT catalog_branch_menus_publication_evidence_valid CHECK (((((publication_status)::text = 'draft'::text) AND (published_at IS NULL)) OR (((publication_status)::text = 'published'::text) AND (published_at IS NOT NULL)))),
    CONSTRAINT catalog_branch_menus_status_allowed CHECK (((publication_status)::text = ANY (ARRAY[('draft'::character varying)::text, ('published'::character varying)::text]))),
    CONSTRAINT catalog_branch_menus_versions_nonnegative CHECK (((publication_revision >= 0) AND (lock_version >= 0)))
);


--
-- Name: catalog_modifier_applications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_modifier_applications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    modifier_group_id uuid NOT NULL,
    product_id uuid NOT NULL,
    variant_id uuid,
    enabled boolean DEFAULT false NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT catalog_modifier_applications_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT catalog_modifier_applications_position_nonnegative CHECK (("position" >= 0))
);


--
-- Name: catalog_modifier_groups; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_modifier_groups (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    code character varying(64) NOT NULL,
    name character varying(150) NOT NULL,
    minimum_selections integer DEFAULT 0 NOT NULL,
    maximum_selections integer NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    lifecycle_status character varying(16) DEFAULT 'draft'::character varying NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT catalog_modifier_groups_cardinality_valid CHECK (((minimum_selections >= 0) AND (maximum_selections > 0) AND (maximum_selections >= minimum_selections))),
    CONSTRAINT catalog_modifier_groups_code_canonical CHECK (((code)::text ~ '^[A-Z0-9_-]+$'::text)),
    CONSTRAINT catalog_modifier_groups_lifecycle_allowed CHECK (((lifecycle_status)::text = ANY (ARRAY[('draft'::character varying)::text, ('active'::character varying)::text, ('inactive'::character varying)::text, ('archived'::character varying)::text]))),
    CONSTRAINT catalog_modifier_groups_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT catalog_modifier_groups_name_nonblank CHECK ((length(btrim((name)::text)) > 0)),
    CONSTRAINT catalog_modifier_groups_position_nonnegative CHECK (("position" >= 0))
);


--
-- Name: catalog_modifier_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_modifier_options (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    modifier_group_id uuid NOT NULL,
    code character varying(64) NOT NULL,
    name character varying(150) NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    lifecycle_status character varying(16) DEFAULT 'draft'::character varying NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT catalog_modifier_options_code_canonical CHECK (((code)::text ~ '^[A-Z0-9_-]+$'::text)),
    CONSTRAINT catalog_modifier_options_lifecycle_allowed CHECK (((lifecycle_status)::text = ANY (ARRAY[('draft'::character varying)::text, ('active'::character varying)::text, ('inactive'::character varying)::text, ('archived'::character varying)::text]))),
    CONSTRAINT catalog_modifier_options_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT catalog_modifier_options_name_nonblank CHECK ((length(btrim((name)::text)) > 0)),
    CONSTRAINT catalog_modifier_options_position_nonnegative CHECK (("position" >= 0))
);


--
-- Name: catalog_price_versions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_price_versions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    brand_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    variant_id uuid NOT NULL,
    creation_request_id character varying(200) NOT NULL,
    amount_minor bigint NOT NULL,
    currency_code character varying(3) DEFAULT 'VND'::character varying NOT NULL,
    lifecycle_status character varying(16) DEFAULT 'draft'::character varying NOT NULL,
    effective_from timestamp(6) with time zone NOT NULL,
    effective_until timestamp(6) with time zone,
    submitted_at timestamp(6) with time zone,
    published_at timestamp(6) with time zone,
    cancelled_at timestamp(6) with time zone,
    publication_decision_reference uuid,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    creation_request_fingerprint character varying(64) NOT NULL,
    creation_result jsonb NOT NULL,
    created_by_actor_id uuid,
    CONSTRAINT catalog_price_versions_amount_positive CHECK ((amount_minor > 0)),
    CONSTRAINT catalog_price_versions_creation_fingerprint_format CHECK (((creation_request_fingerprint)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT catalog_price_versions_creation_request_opaque CHECK (((length((creation_request_id)::text) >= 16) AND (length((creation_request_id)::text) <= 200) AND ((creation_request_id)::text ~ '^[!-~]+$'::text))),
    CONSTRAINT catalog_price_versions_creation_result_object CHECK ((jsonb_typeof(creation_result) = 'object'::text)),
    CONSTRAINT catalog_price_versions_currency_vnd CHECK (((currency_code)::text = 'VND'::text)),
    CONSTRAINT catalog_price_versions_interval_valid CHECK (((effective_until IS NULL) OR (effective_until > effective_from))),
    CONSTRAINT catalog_price_versions_lifecycle_allowed CHECK (((lifecycle_status)::text = ANY (ARRAY[('draft'::character varying)::text, ('submitted'::character varying)::text, ('published'::character varying)::text, ('cancelled'::character varying)::text]))),
    CONSTRAINT catalog_price_versions_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT catalog_price_versions_provenance_shape CHECK ((((created_by_actor_id IS NULL) AND (NOT (creation_result ? 'created_by_actor_id'::text))) OR ((created_by_actor_id IS NOT NULL) AND ((NOT (creation_result ? 'created_by_actor_id'::text)) OR ((jsonb_typeof((creation_result -> 'created_by_actor_id'::text)) = 'string'::text) AND ((creation_result ->> 'created_by_actor_id'::text) = (created_by_actor_id)::text)))))),
    CONSTRAINT catalog_price_versions_state_evidence_valid CHECK (((((lifecycle_status)::text = 'draft'::text) AND (submitted_at IS NULL) AND (published_at IS NULL) AND (cancelled_at IS NULL)) OR (((lifecycle_status)::text = 'submitted'::text) AND (submitted_at IS NOT NULL) AND (published_at IS NULL) AND (cancelled_at IS NULL)) OR (((lifecycle_status)::text = 'published'::text) AND (submitted_at IS NOT NULL) AND (published_at IS NOT NULL) AND (cancelled_at IS NULL) AND (publication_decision_reference IS NOT NULL)) OR (((lifecycle_status)::text = 'cancelled'::text) AND (cancelled_at IS NOT NULL))))
);


--
-- Name: COLUMN catalog_price_versions.created_by_actor_id; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.catalog_price_versions.created_by_actor_id IS 'Immutable creator identity. NULL means historical creator unverified; a non-NULL actor without an actor member in creation_result means historical actor verified; actor-bound creation_result identifies post-cutover creation.';


--
-- Name: catalog_runtime_mutation_contexts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_runtime_mutation_contexts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    backend_pid integer NOT NULL,
    transaction_id bigint NOT NULL,
    operation character varying(64) NOT NULL,
    capability character varying(120) NOT NULL,
    organization_id uuid NOT NULL,
    brand_id uuid NOT NULL,
    branch_id uuid,
    actor_id uuid NOT NULL,
    session_id uuid NOT NULL,
    correlation_id uuid NOT NULL,
    assurance_reference uuid NOT NULL,
    role_assignment_reference uuid CONSTRAINT catalog_runtime_mutation_con_role_assignment_reference_not_null NOT NULL,
    target_id uuid,
    opened_at timestamp(6) with time zone NOT NULL,
    authorization_locked boolean DEFAULT false NOT NULL,
    authorization_checked_at timestamp(6) with time zone,
    replay_key character varying(200),
    CONSTRAINT catalog_runtime_mutation_contexts_replay_key_exact CHECK (((((operation)::text = 'price_create'::text) AND (target_id IS NULL) AND (replay_key IS NOT NULL) AND ((length((replay_key)::text) >= 16) AND (length((replay_key)::text) <= 200)) AND (((replay_key)::text COLLATE "C") ~ '^[!-~]+$'::text)) OR (((operation)::text <> 'price_create'::text) AND (replay_key IS NULL))))
);


--
-- Name: catalog_runtime_pending_audits; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.catalog_runtime_pending_audits (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    context_id uuid NOT NULL,
    operation character varying(64) NOT NULL,
    target_type character varying(120) NOT NULL,
    target_id uuid NOT NULL,
    audited boolean DEFAULT false NOT NULL,
    event_id uuid,
    transaction_id bigint,
    registration_id uuid,
    producer_key character varying(100),
    event_type character varying(160),
    event_version smallint,
    outcome character varying(24),
    stable_attempt_key character varying(255),
    before_state jsonb,
    before_state_digest character varying(64),
    after_state jsonb,
    after_state_digest character varying(64),
    row_evidence jsonb DEFAULT '[]'::jsonb NOT NULL,
    row_count integer DEFAULT 0 NOT NULL,
    CONSTRAINT catalog_runtime_pending_audits_row_envelope_valid CHECK (((jsonb_typeof(row_evidence) = 'array'::text) AND (row_count = jsonb_array_length(row_evidence))))
);


--
-- Name: categories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.categories (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    code character varying(64) NOT NULL,
    name character varying(150) NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    lifecycle_status character varying(16) DEFAULT 'draft'::character varying NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT categories_code_canonical CHECK (((code)::text ~ '^[A-Z0-9_-]+$'::text)),
    CONSTRAINT categories_lifecycle_allowed CHECK (((lifecycle_status)::text = ANY (ARRAY[('draft'::character varying)::text, ('active'::character varying)::text, ('inactive'::character varying)::text, ('archived'::character varying)::text]))),
    CONSTRAINT categories_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT categories_name_nonblank CHECK ((length(translate((name)::text, (((((chr(32) || chr(9)) || chr(10)) || chr(13)) || chr(12)) || chr(11)), ''::text)) > 0)),
    CONSTRAINT categories_position_nonnegative CHECK (("position" >= 0))
);


--
-- Name: daily_closing_reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.daily_closing_reports (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    operating_day date NOT NULL,
    revision integer NOT NULL,
    report_kind character varying(16) NOT NULL,
    timezone_name character varying(100) NOT NULL,
    cutoff_minutes integer DEFAULT 0 NOT NULL,
    window_start timestamp(6) without time zone NOT NULL,
    window_end timestamp(6) without time zone NOT NULL,
    source_cutoff timestamp(6) without time zone NOT NULL,
    source_references jsonb DEFAULT '{}'::jsonb NOT NULL,
    source_counts jsonb DEFAULT '{}'::jsonb NOT NULL,
    totals jsonb DEFAULT '{}'::jsonb NOT NULL,
    blockers jsonb DEFAULT '[]'::jsonb NOT NULL,
    source_revision_digest character varying(64) NOT NULL,
    source_fingerprint character varying(64) NOT NULL,
    prepared_by_actor_id uuid NOT NULL,
    finalized_by_actor_id uuid,
    supersedes_report_id uuid,
    idempotency_key character varying(200) NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT daily_closing_reports_authority_shape CHECK (((((report_kind)::text = 'provisional'::text) AND (finalized_by_actor_id IS NULL) AND (supersedes_report_id IS NULL)) OR (((report_kind)::text = 'final'::text) AND (finalized_by_actor_id IS NOT NULL) AND (supersedes_report_id IS NULL) AND (blockers = '[]'::jsonb)) OR (((report_kind)::text = 'correction'::text) AND (finalized_by_actor_id IS NOT NULL) AND (supersedes_report_id IS NOT NULL) AND (blockers = '[]'::jsonb)))),
    CONSTRAINT daily_closing_reports_cutoff_valid CHECK (((cutoff_minutes >= 0) AND (cutoff_minutes <= 1439))),
    CONSTRAINT daily_closing_reports_digests_valid CHECK ((((source_revision_digest)::text ~ '^[0-9a-f]{64}$'::text) AND ((source_fingerprint)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT daily_closing_reports_payload_shape CHECK (((jsonb_typeof(source_references) = 'object'::text) AND (jsonb_typeof(source_counts) = 'object'::text) AND (jsonb_typeof(totals) = 'object'::text) AND (jsonb_typeof(blockers) = 'array'::text))),
    CONSTRAINT daily_closing_reports_revision_kind_valid CHECK (((revision > 0) AND ((report_kind)::text = ANY (ARRAY[('provisional'::character varying)::text, ('final'::character varying)::text, ('correction'::character varying)::text])))),
    CONSTRAINT daily_closing_reports_window_valid CHECK (((window_start < window_end) AND (source_cutoff >= window_start)))
);


--
-- Name: employee_branch_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.employee_branch_assignments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    brand_id uuid NOT NULL,
    employee_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    assignment_kind character varying(20) NOT NULL,
    effective_from timestamp(6) with time zone NOT NULL,
    effective_until timestamp(6) with time zone,
    terminated_at timestamp(6) with time zone,
    reason text NOT NULL,
    owner_approval_reference uuid NOT NULL,
    approved_by_actor_reference uuid CONSTRAINT employee_branch_assignments_approved_by_actor_referenc_not_null NOT NULL,
    termination_approval_reference uuid,
    ended_by_actor_reference uuid,
    supersession_generation integer DEFAULT 0 NOT NULL,
    superseded_by_assignment_id uuid,
    superseded_at timestamp(6) with time zone,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT employee_branch_assignments_approved_by_actor_reference_nonzero CHECK ((approved_by_actor_reference <> '00000000-0000-0000-0000-000000000000'::uuid)),
    CONSTRAINT employee_branch_assignments_effective_interval_valid CHECK (((effective_until IS NULL) OR (effective_until > effective_from))),
    CONSTRAINT employee_branch_assignments_ended_by_actor_reference_nonzero CHECK (((ended_by_actor_reference IS NULL) OR (ended_by_actor_reference <> '00000000-0000-0000-0000-000000000000'::uuid))),
    CONSTRAINT employee_branch_assignments_generation_nonnegative CHECK ((supersession_generation >= 0)),
    CONSTRAINT employee_branch_assignments_kind_check CHECK (((assignment_kind)::text = ANY (ARRAY[('primary'::character varying)::text, ('temporary'::character varying)::text]))),
    CONSTRAINT employee_branch_assignments_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT employee_branch_assignments_not_self_superseded CHECK (((superseded_by_assignment_id IS NULL) OR (superseded_by_assignment_id <> id))),
    CONSTRAINT employee_branch_assignments_owner_approval_reference_nonzero CHECK ((owner_approval_reference <> '00000000-0000-0000-0000-000000000000'::uuid)),
    CONSTRAINT employee_branch_assignments_reason_nonblank CHECK (((reason <> ''::text) AND (reason !~ '^[[:space:]]*$'::text))),
    CONSTRAINT employee_branch_assignments_supersession_pair CHECK (((superseded_by_assignment_id IS NULL) = (superseded_at IS NULL))),
    CONSTRAINT employee_branch_assignments_supersession_recorded_at_update CHECK (((superseded_at IS NULL) OR (superseded_at = updated_at))),
    CONSTRAINT employee_branch_assignments_temporary_duration_bounded CHECK ((((assignment_kind)::text <> 'temporary'::text) OR (effective_until <= (effective_from + '2160:00:00'::interval)))),
    CONSTRAINT employee_branch_assignments_temporary_end_required CHECK ((((assignment_kind)::text <> 'temporary'::text) OR (effective_until IS NOT NULL))),
    CONSTRAINT employee_branch_assignments_termination_after_start CHECK (((terminated_at IS NULL) OR (terminated_at >= effective_from))),
    CONSTRAINT employee_branch_assignments_termination_approval_ref_nonzero CHECK (((termination_approval_reference IS NULL) OR (termination_approval_reference <> '00000000-0000-0000-0000-000000000000'::uuid))),
    CONSTRAINT employee_branch_assignments_termination_before_schedule_end CHECK (((terminated_at IS NULL) OR (effective_until IS NULL) OR (terminated_at < effective_until))),
    CONSTRAINT employee_branch_assignments_termination_not_after_recording CHECK (((terminated_at IS NULL) OR (terminated_at <= updated_at))),
    CONSTRAINT employee_branch_assignments_termination_triplet CHECK ((((terminated_at IS NULL) = (termination_approval_reference IS NULL)) AND ((terminated_at IS NULL) = (ended_by_actor_reference IS NULL)))),
    CONSTRAINT employee_branch_assignments_updated_at_not_before_created_at CHECK ((updated_at >= created_at))
);


--
-- Name: employees; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.employees (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT employees_lock_version_nonnegative CHECK ((lock_version >= 0))
);


--
-- Name: operations_print_job_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.operations_print_job_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    operations_print_job_id uuid NOT NULL,
    event_type character varying(32) NOT NULL,
    actor_id uuid NOT NULL,
    idempotency_key character varying(200) NOT NULL,
    reason character varying(500),
    occurred_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT operations_print_job_events_shape CHECK ((((event_type)::text = ANY (ARRAY[('requested'::character varying)::text, ('submitted_to_browser'::character varying)::text, ('operator_confirmed'::character varying)::text, ('failed'::character varying)::text, ('unknown'::character varying)::text, ('fallback_used'::character varying)::text])) AND (((event_type)::text <> ALL (ARRAY[('failed'::character varying)::text, ('unknown'::character varying)::text, ('fallback_used'::character varying)::text])) OR ((reason IS NOT NULL) AND (length(btrim((reason)::text)) >= 1) AND (length(btrim((reason)::text)) <= 500)))))
);


--
-- Name: operations_print_jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.operations_print_jobs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    original_print_job_id uuid,
    source_kind character varying(32) NOT NULL,
    source_id uuid NOT NULL,
    source_number character varying(64) NOT NULL,
    intended_destination character varying(32) NOT NULL,
    document_snapshot jsonb NOT NULL,
    document_fingerprint character varying(64) NOT NULL,
    reprint_reason character varying(500),
    status character varying(32) NOT NULL,
    requested_by_actor_id uuid NOT NULL,
    request_idempotency_key character varying(200) NOT NULL,
    requested_at timestamp(6) without time zone NOT NULL,
    submitted_at timestamp(6) without time zone,
    completed_at timestamp(6) without time zone,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT operations_print_jobs_shape CHECK ((((source_kind)::text = ANY (ARRAY[('customer_receipt'::character varying)::text, ('preparation_ticket'::character varying)::text])) AND ((intended_destination)::text = ANY (ARRAY[('receipt_counter'::character varying)::text, ('preparation_bar'::character varying)::text])) AND ((document_fingerprint)::text ~ '^[0-9a-f]{64}$'::text) AND (jsonb_typeof(document_snapshot) = 'object'::text) AND (((original_print_job_id IS NULL) AND (reprint_reason IS NULL)) OR ((original_print_job_id IS NOT NULL) AND (reprint_reason IS NOT NULL) AND ((length(btrim((reprint_reason)::text)) >= 1) AND (length(btrim((reprint_reason)::text)) <= 500)))) AND ((status)::text = ANY (ARRAY[('requested'::character varying)::text, ('submitted_to_browser'::character varying)::text, ('operator_confirmed'::character varying)::text, ('failed'::character varying)::text, ('unknown'::character varying)::text, ('fallback_used'::character varying)::text]))))
);


--
-- Name: order_cancellation_cases; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_cancellation_cases (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    status character varying(32) NOT NULL,
    order_status_snapshot character varying(24) NOT NULL,
    payment_state_snapshot character varying(32) NOT NULL,
    preparation_state_snapshot character varying(32) NOT NULL,
    refund_required_amount bigint DEFAULT 0 NOT NULL,
    currency_code character varying(3) DEFAULT 'VND'::character varying NOT NULL,
    reason character varying(500) NOT NULL,
    requested_by_actor_id uuid NOT NULL,
    approved_by_actor_id uuid,
    executed_by_actor_id uuid,
    closed_by_actor_id uuid,
    request_idempotency_key character varying(200) NOT NULL,
    approval_idempotency_key character varying(200),
    closure_idempotency_key character varying(200),
    requested_at timestamp(6) without time zone NOT NULL,
    approved_at timestamp(6) without time zone,
    executed_at timestamp(6) without time zone,
    closed_at timestamp(6) without time zone,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT order_cancellation_cases_business_shape CHECK (((refund_required_amount >= 0) AND ((currency_code)::text = 'VND'::text) AND ((length(btrim((reason)::text)) >= 1) AND (length(btrim((reason)::text)) <= 500)))),
    CONSTRAINT order_cancellation_cases_lifecycle_shape CHECK (((((status)::text = 'awaiting_owner'::text) AND (approved_by_actor_id IS NULL) AND (approved_at IS NULL) AND (executed_by_actor_id IS NULL) AND (executed_at IS NULL) AND (closed_by_actor_id IS NULL) AND (closed_at IS NULL)) OR (((status)::text = 'executed'::text) AND (executed_by_actor_id IS NOT NULL) AND (executed_at IS NOT NULL) AND (closed_by_actor_id IS NULL) AND (closed_at IS NULL)) OR (((status)::text = 'closed'::text) AND (executed_by_actor_id IS NOT NULL) AND (executed_at IS NOT NULL) AND (closed_by_actor_id IS NOT NULL) AND (closed_at IS NOT NULL)))),
    CONSTRAINT order_cancellation_cases_snapshots_allowed CHECK ((((order_status_snapshot)::text = ANY (ARRAY[('draft'::character varying)::text, ('confirmed'::character varying)::text, ('held'::character varying)::text, ('expired'::character varying)::text, ('cancelled'::character varying)::text, ('closed'::character varying)::text])) AND ((payment_state_snapshot)::text = ANY (ARRAY[('unpaid'::character varying)::text, ('paid'::character varying)::text, ('unknown'::character varying)::text])) AND ((preparation_state_snapshot)::text = ANY (ARRAY[('none'::character varying)::text, ('queued'::character varying)::text, ('in_progress'::character varying)::text, ('completed'::character varying)::text])))),
    CONSTRAINT order_cancellation_cases_status_allowed CHECK (((status)::text = ANY (ARRAY[('awaiting_owner'::character varying)::text, ('executed'::character varying)::text, ('closed'::character varying)::text])))
);


--
-- Name: order_commercial_transition_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_commercial_transition_attempts (
    id uuid NOT NULL,
    context_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    order_item_id uuid NOT NULL,
    acceptance_sequence integer CONSTRAINT order_commercial_transition_attemp_acceptance_sequence_not_null NOT NULL,
    item_created_at timestamp with time zone NOT NULL,
    before_variant_id uuid NOT NULL,
    after_variant_id uuid NOT NULL,
    before_price_version_id uuid CONSTRAINT order_commercial_transition_at_before_price_version_id_not_null NOT NULL,
    after_price_version_id uuid CONSTRAINT order_commercial_transition_att_after_price_version_id_not_null NOT NULL,
    before_evidence_fingerprint character varying(64) CONSTRAINT order_commercial_transition_before_evidence_fingerprin_not_null NOT NULL,
    after_evidence_fingerprint character varying(64) CONSTRAINT order_commercial_transition_after_evidence_fingerprint_not_null NOT NULL,
    before_unit_price_amount bigint CONSTRAINT order_commercial_transition_a_before_unit_price_amount_not_null NOT NULL,
    after_unit_price_amount bigint CONSTRAINT order_commercial_transition_at_after_unit_price_amount_not_null NOT NULL,
    before_publication_decision_reference uuid CONSTRAINT order_commercial_transition_before_publication_decisio_not_null NOT NULL,
    after_publication_decision_reference uuid CONSTRAINT order_commercial_transition_after_publication_decision_not_null NOT NULL,
    before_currency_code character varying(3) CONSTRAINT order_commercial_transition_attem_before_currency_code_not_null NOT NULL,
    after_currency_code character varying(3) CONSTRAINT order_commercial_transition_attemp_after_currency_code_not_null NOT NULL,
    before_quantity integer NOT NULL,
    after_quantity integer NOT NULL,
    before_line_total_amount bigint CONSTRAINT order_commercial_transition_a_before_line_total_amount_not_null NOT NULL,
    after_line_total_amount bigint CONSTRAINT order_commercial_transition_at_after_line_total_amount_not_null NOT NULL,
    before_state jsonb NOT NULL,
    after_state jsonb NOT NULL,
    captured_at timestamp with time zone NOT NULL,
    CONSTRAINT order_commercial_transition_attempts_amounts_positive CHECK (((before_unit_price_amount > 0) AND (after_unit_price_amount > 0) AND (before_line_total_amount > 0) AND (after_line_total_amount > 0))),
    CONSTRAINT order_commercial_transition_attempts_captured_at_finite CHECK (isfinite(captured_at)),
    CONSTRAINT order_commercial_transition_attempts_fingerprints_valid CHECK ((((before_evidence_fingerprint)::text ~ '^[0-9a-f]{64}$'::text) AND ((after_evidence_fingerprint)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT order_commercial_transition_attempts_quantities_valid CHECK (((before_quantity >= 1) AND (before_quantity <= 99) AND ((after_quantity >= 1) AND (after_quantity <= 99)))),
    CONSTRAINT order_commercial_transition_attempts_sequence_positive CHECK ((acceptance_sequence > 0)),
    CONSTRAINT order_commercial_transition_attempts_states_object CHECK (((jsonb_typeof(before_state) = 'object'::text) AND (jsonb_typeof(after_state) = 'object'::text)))
);


--
-- Name: order_commercial_transition_contexts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_commercial_transition_contexts (
    id uuid NOT NULL,
    backend_pid integer NOT NULL,
    transaction_id bigint NOT NULL,
    operation_type character varying(40) NOT NULL,
    capability character varying(120) NOT NULL,
    authority_kind character varying(32) NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    order_item_id uuid,
    order_version_at_open integer,
    actor_id uuid NOT NULL,
    session_id uuid NOT NULL,
    correlation_id uuid NOT NULL,
    role_assignment_reference uuid CONSTRAINT order_commercial_transition__role_assignment_reference_not_null NOT NULL,
    employee_reference uuid,
    assurance_reference uuid,
    idempotency_key character varying(200) NOT NULL,
    request_fingerprint character varying(64) CONSTRAINT order_commercial_transition_contex_request_fingerprint_not_null NOT NULL,
    authorized_at timestamp with time zone NOT NULL,
    opened_at timestamp with time zone NOT NULL,
    authorization_locked boolean DEFAULT false CONSTRAINT order_commercial_transition_conte_authorization_locked_not_null NOT NULL,
    before_state jsonb,
    after_state jsonb,
    audit_event_id uuid,
    completed_at timestamp with time zone,
    CONSTRAINT order_commercial_transition_contexts_authority_valid CHECK (((authority_kind)::text = ANY (ARRAY[('owner'::character varying)::text, ('branch_manager'::character varying)::text, ('staff'::character varying)::text]))),
    CONSTRAINT order_commercial_transition_contexts_capability_valid CHECK (((capability)::text =
CASE operation_type
    WHEN 'draft_create'::text THEN 'pos.orders.create'::text
    WHEN 'confirm'::text THEN 'pos.orders.confirm'::text
    ELSE 'pos.orders.update'::text
END)),
    CONSTRAINT order_commercial_transition_contexts_completion_pair CHECK (((audit_event_id IS NULL) = (completed_at IS NULL))),
    CONSTRAINT order_commercial_transition_contexts_fingerprint_valid CHECK (((request_fingerprint)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT order_commercial_transition_contexts_key_valid CHECK (((length((idempotency_key)::text) >= 16) AND (length((idempotency_key)::text) <= 200) AND (((idempotency_key)::text COLLATE "C") ~ '^[!-~]+$'::text))),
    CONSTRAINT order_commercial_transition_contexts_open_version_valid CHECK (((((operation_type)::text = 'draft_create'::text) AND (order_version_at_open IS NULL)) OR (((operation_type)::text <> 'draft_create'::text) AND (order_version_at_open >= 0)))),
    CONSTRAINT order_commercial_transition_contexts_operation_valid CHECK (((operation_type)::text = ANY (ARRAY[('draft_create'::character varying)::text, ('item_add'::character varying)::text, ('item_update'::character varying)::text, ('item_remove'::character varying)::text, ('draft_reprice'::character varying)::text, ('confirm'::character varying)::text]))),
    CONSTRAINT order_commercial_transition_contexts_states_valid CHECK ((((before_state IS NULL) OR (jsonb_typeof(before_state) = ANY (ARRAY['object'::text, 'array'::text, 'null'::text]))) AND ((after_state IS NULL) OR (jsonb_typeof(after_state) = ANY (ARRAY['object'::text, 'array'::text, 'null'::text]))))),
    CONSTRAINT order_commercial_transition_contexts_times_finite CHECK ((isfinite(authorized_at) AND isfinite(opened_at) AND ((completed_at IS NULL) OR isfinite(completed_at))))
);


--
-- Name: order_item_ownerships; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_item_ownerships (
    order_item_id uuid NOT NULL,
    order_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    established_at timestamp with time zone NOT NULL,
    retired_at timestamp with time zone,
    CONSTRAINT order_item_ownerships_established_at_finite CHECK (isfinite(established_at)),
    CONSTRAINT order_item_ownerships_retired_at_valid CHECK (((retired_at IS NULL) OR (isfinite(retired_at) AND (retired_at >= established_at))))
);


--
-- Name: order_operation_receipts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_operation_receipts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    operation_type character varying(40) NOT NULL,
    idempotency_key character varying(200) NOT NULL,
    request_fingerprint character varying(64) NOT NULL,
    result_order_version integer NOT NULL,
    result_item_id uuid,
    actor_id uuid NOT NULL,
    occurred_at timestamp with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    result_metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    CONSTRAINT order_operation_receipts_fingerprint_format CHECK (((request_fingerprint)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT order_operation_receipts_metadata_object CHECK ((jsonb_typeof(result_metadata) = 'object'::text)),
    CONSTRAINT order_operation_receipts_occurred_at_finite CHECK (isfinite(occurred_at)),
    CONSTRAINT order_operation_receipts_type_valid CHECK (((operation_type)::text = ANY (ARRAY[('draft_create'::character varying)::text, ('item_add'::character varying)::text, ('item_update'::character varying)::text, ('item_remove'::character varying)::text, ('draft_reprice'::character varying)::text, ('confirm'::character varying)::text]))),
    CONSTRAINT order_operation_receipts_version_nonnegative CHECK ((result_order_version >= 0))
);


--
-- Name: order_operational_case_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_operational_case_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_cancellation_case_id uuid CONSTRAINT order_operational_case_even_order_cancellation_case_id_not_null NOT NULL,
    event_type character varying(64) NOT NULL,
    actor_id uuid NOT NULL,
    idempotency_key character varying(200) NOT NULL,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: order_repricing_acceptances; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_repricing_acceptances (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    order_item_id uuid NOT NULL,
    operation_type character varying(40) NOT NULL,
    idempotency_key character varying(200) NOT NULL,
    acceptance_sequence integer NOT NULL,
    before_price_version_id uuid NOT NULL,
    after_price_version_id uuid NOT NULL,
    before_evidence_fingerprint character varying(64) CONSTRAINT order_repricing_acceptances_before_evidence_fingerprin_not_null NOT NULL,
    after_evidence_fingerprint character varying(64) NOT NULL,
    before_unit_price_amount bigint NOT NULL,
    after_unit_price_amount bigint NOT NULL,
    before_publication_decision_reference uuid CONSTRAINT order_repricing_acceptances_before_publication_decisio_not_null NOT NULL,
    after_publication_decision_reference uuid CONSTRAINT order_repricing_acceptances_after_publication_decision_not_null NOT NULL,
    currency_code character varying(3) NOT NULL,
    quantity integer NOT NULL,
    actor_id uuid NOT NULL,
    accepted_at timestamp(6) with time zone NOT NULL,
    correlation_id uuid NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    transition_id uuid NOT NULL,
    organization_id uuid NOT NULL,
    before_quantity integer NOT NULL,
    after_quantity integer NOT NULL,
    operation_receipt_id uuid NOT NULL,
    session_id uuid NOT NULL,
    capability character varying(120) NOT NULL,
    authority_kind character varying(32) NOT NULL,
    role_assignment_reference uuid NOT NULL,
    employee_reference uuid,
    assurance_reference uuid,
    request_fingerprint character varying(64) NOT NULL,
    before_state_digest character varying(64) NOT NULL,
    after_state_digest character varying(64) NOT NULL,
    audit_event_id uuid NOT NULL,
    producer_key character varying(100) NOT NULL,
    event_type character varying(160) NOT NULL,
    event_version smallint NOT NULL,
    CONSTRAINT order_repricing_acceptances_accepted_at_finite CHECK (isfinite(accepted_at)),
    CONSTRAINT order_repricing_acceptances_amounts_positive CHECK (((before_unit_price_amount > 0) AND (after_unit_price_amount > 0))),
    CONSTRAINT order_repricing_acceptances_authority_valid CHECK ((((capability)::text = 'pos.orders.update'::text) AND ((authority_kind)::text = ANY (ARRAY[('owner'::character varying)::text, ('branch_manager'::character varying)::text, ('staff'::character varying)::text])))),
    CONSTRAINT order_repricing_acceptances_context_valid CHECK ((((currency_code)::text = 'VND'::text) AND ((before_quantity >= 1) AND (before_quantity <= 99)) AND ((after_quantity >= 1) AND (after_quantity <= 99)) AND (quantity = after_quantity))),
    CONSTRAINT order_repricing_acceptances_digests_valid CHECK ((((before_state_digest)::text ~ '^[0-9a-f]{64}$'::text) AND ((after_state_digest)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT order_repricing_acceptances_fingerprints_valid CHECK ((((before_evidence_fingerprint)::text ~ '^[0-9a-f]{64}$'::text) AND ((after_evidence_fingerprint)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT order_repricing_acceptances_operation_valid CHECK (((operation_type)::text = ANY (ARRAY[('item_update'::character varying)::text, ('draft_reprice'::character varying)::text]))),
    CONSTRAINT order_repricing_acceptances_producer_valid CHECK ((((producer_key)::text = 'orders.pos_operations'::text) AND (event_version = 1))),
    CONSTRAINT order_repricing_acceptances_sequence_positive CHECK ((acceptance_sequence > 0)),
    CONSTRAINT order_repricing_acceptances_transition_valid CHECK (((before_price_version_id IS DISTINCT FROM after_price_version_id) OR ((before_evidence_fingerprint)::text IS DISTINCT FROM (after_evidence_fingerprint)::text) OR (before_unit_price_amount IS DISTINCT FROM after_unit_price_amount) OR (before_publication_decision_reference IS DISTINCT FROM after_publication_decision_reference) OR (before_quantity IS DISTINCT FROM after_quantity)))
);


--
-- Name: order_table_reference_changes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_table_reference_changes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    previous_reference character varying(32),
    new_reference character varying(32),
    reason character varying(500),
    actor_id uuid NOT NULL,
    idempotency_key character varying(200) NOT NULL,
    occurred_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT order_table_reference_changes_shape CHECK ((((previous_reference)::text IS DISTINCT FROM (new_reference)::text) AND ((previous_reference IS NULL) OR ((length(btrim((previous_reference)::text)) >= 1) AND (length(btrim((previous_reference)::text)) <= 32))) AND ((new_reference IS NULL) OR ((length(btrim((new_reference)::text)) >= 1) AND (length(btrim((new_reference)::text)) <= 32))) AND (((previous_reference IS NULL) AND (reason IS NULL)) OR ((reason IS NOT NULL) AND (length(btrim((reason)::text)) >= 1) AND (length(btrim((reason)::text)) <= 500)))))
);


--
-- Name: orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.orders (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    branch_id uuid NOT NULL,
    created_by_actor_id uuid NOT NULL,
    order_number character varying NOT NULL,
    channel character varying NOT NULL,
    status character varying DEFAULT 'draft'::character varying NOT NULL,
    total_amount bigint NOT NULL,
    currency_code character varying(3) NOT NULL,
    creation_idempotency_key character varying NOT NULL,
    confirmation_idempotency_key character varying,
    confirmed_at timestamp(6) with time zone,
    payment_expires_at timestamp(6) with time zone,
    expired_at timestamp(6) with time zone,
    held_at timestamp(6) with time zone,
    hold_reason text,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    hold_idempotency_key character varying,
    creation_request_fingerprint character varying(64) NOT NULL,
    commercial_schema_version smallint DEFAULT 2 NOT NULL,
    confirmation_request_fingerprint character varying(64),
    table_reference character varying(32),
    CONSTRAINT orders_channel_allowed CHECK (((channel)::text = ANY (ARRAY[('dine_in'::character varying)::text, ('takeaway'::character varying)::text]))),
    CONSTRAINT orders_commercial_schema_version_valid CHECK ((commercial_schema_version = ANY (ARRAY[1, 2]))),
    CONSTRAINT orders_confirmation_request_fingerprint_format CHECK (((confirmation_request_fingerprint IS NULL) OR ((confirmation_request_fingerprint)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT orders_creation_request_fingerprint_format CHECK (((creation_request_fingerprint)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT orders_currency_code_format CHECK ((((currency_code)::text = upper((currency_code)::text)) AND (char_length((currency_code)::text) = 3))),
    CONSTRAINT orders_status_allowed CHECK (((status)::text = ANY (ARRAY[('draft'::character varying)::text, ('confirmed'::character varying)::text, ('held'::character varying)::text, ('expired'::character varying)::text, ('cancelled'::character varying)::text, ('closed'::character varying)::text]))),
    CONSTRAINT orders_table_reference_shape CHECK (((table_reference IS NULL) OR (((channel)::text = 'dine_in'::text) AND ((length(btrim((table_reference)::text)) >= 1) AND (length(btrim((table_reference)::text)) <= 32))))),
    CONSTRAINT orders_total_valid_for_lifecycle CHECK (((((status)::text = 'draft'::text) AND (total_amount >= 0)) OR (((status)::text <> 'draft'::text) AND (total_amount > 0))))
);


--
-- Name: organization_audit_event_catalog; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.organization_audit_event_catalog (
    registration_id uuid NOT NULL,
    producer_key character varying(100) NOT NULL COLLATE pg_catalog."C",
    event_type character varying(160) NOT NULL COLLATE pg_catalog."C",
    event_version smallint NOT NULL,
    actor_type character varying(16) NOT NULL COLLATE pg_catalog."C",
    system_producer_key character varying(120) COLLATE pg_catalog."C",
    system_producer_version smallint,
    session_reference_mode character varying(12) CONSTRAINT organization_audit_event_catalo_session_reference_mode_not_null NOT NULL COLLATE pg_catalog."C",
    target_reference_mode character varying(12) NOT NULL COLLATE pg_catalog."C",
    target_type character varying(120) COLLATE pg_catalog."C",
    correlation_mode character varying(12) NOT NULL COLLATE pg_catalog."C",
    causation_mode character varying(12) NOT NULL COLLATE pg_catalog."C",
    idempotency_mode character varying(12) NOT NULL COLLATE pg_catalog."C",
    system_invocation_mode character varying(12) CONSTRAINT organization_audit_event_catalo_system_invocation_mode_not_null NOT NULL COLLATE pg_catalog."C",
    allowed_outcomes character varying(24)[] NOT NULL COLLATE pg_catalog."C",
    allowed_metadata_keys character varying(120)[] DEFAULT '{}'::character varying[] NOT NULL COLLATE pg_catalog."C",
    required_metadata_keys character varying(120)[] DEFAULT '{}'::character varying[] CONSTRAINT organization_audit_event_catalo_required_metadata_keys_not_null NOT NULL COLLATE pg_catalog."C",
    metadata_max_bytes integer NOT NULL,
    failure_class character varying(40) NOT NULL COLLATE pg_catalog."C",
    owner_decision_reference character varying(200) CONSTRAINT organization_audit_event_cata_owner_decision_reference_not_null NOT NULL COLLATE pg_catalog."C",
    owner_decision_date date NOT NULL,
    CONSTRAINT organization_audit_event_catalog_actor_allowed CHECK (((actor_type)::text = ANY (ARRAY[('human'::character varying)::text, ('system'::character varying)::text]))),
    CONSTRAINT organization_audit_event_catalog_allowed_keys_well_formed CHECK (public.audit_evidence_metadata_keys_well_formed((allowed_metadata_keys)::text[])),
    CONSTRAINT organization_audit_event_catalog_machine_identifiers CHECK (((((producer_key)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text) AND (((event_type)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text) AND (((failure_class)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text) AND ((target_type IS NULL) OR (((target_type)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text)))),
    CONSTRAINT organization_audit_event_catalog_metadata_limit_positive CHECK ((metadata_max_bytes > 0)),
    CONSTRAINT organization_audit_event_catalog_modes_allowed CHECK ((((session_reference_mode)::text = ANY (ARRAY[('forbidden'::character varying)::text, ('optional'::character varying)::text, ('required'::character varying)::text])) AND ((target_reference_mode)::text = ANY (ARRAY[('forbidden'::character varying)::text, ('optional'::character varying)::text, ('required'::character varying)::text])) AND ((correlation_mode)::text = ANY (ARRAY[('forbidden'::character varying)::text, ('optional'::character varying)::text, ('required'::character varying)::text])) AND ((causation_mode)::text = ANY (ARRAY[('forbidden'::character varying)::text, ('optional'::character varying)::text, ('required'::character varying)::text])) AND ((idempotency_mode)::text = 'required'::text) AND ((system_invocation_mode)::text = ANY (ARRAY[('forbidden'::character varying)::text, ('required'::character varying)::text])))),
    CONSTRAINT organization_audit_event_catalog_outcomes_nonempty CHECK (public.audit_evidence_outcomes_well_formed((allowed_outcomes)::text[])),
    CONSTRAINT organization_audit_event_catalog_required_keys_allowed CHECK (((required_metadata_keys COLLATE "C") <@ (allowed_metadata_keys COLLATE "C"))),
    CONSTRAINT organization_audit_event_catalog_required_keys_well_formed CHECK (public.audit_evidence_metadata_keys_well_formed((required_metadata_keys)::text[])),
    CONSTRAINT organization_audit_event_catalog_system_shape CHECK (((((actor_type)::text = 'human'::text) AND (system_producer_key IS NULL) AND (system_producer_version IS NULL) AND ((system_invocation_mode)::text = 'forbidden'::text)) OR (((actor_type)::text = 'system'::text) AND (system_producer_key IS NOT NULL) AND (((system_producer_key)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text) AND (system_producer_version > 0) AND ((system_invocation_mode)::text = 'required'::text) AND ((session_reference_mode)::text = 'forbidden'::text)))),
    CONSTRAINT organization_audit_event_catalog_target_shape CHECK (((((target_reference_mode)::text = 'forbidden'::text) AND (target_type IS NULL)) OR (((target_reference_mode)::text = ANY (ARRAY[('optional'::character varying)::text, ('required'::character varying)::text])) AND (target_type IS NOT NULL)))),
    CONSTRAINT organization_audit_event_catalog_version_positive CHECK ((event_version > 0))
);


--
-- Name: organization_audit_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.organization_audit_events (
    id uuid NOT NULL,
    organization_id uuid NOT NULL,
    registration_id uuid NOT NULL,
    producer_key character varying(100) NOT NULL COLLATE pg_catalog."C",
    event_type character varying(160) NOT NULL COLLATE pg_catalog."C",
    event_version smallint NOT NULL,
    occurred_at timestamp with time zone NOT NULL,
    recorded_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    actor_type character varying(16) NOT NULL COLLATE pg_catalog."C",
    actor_user_id uuid,
    actor_session_id uuid,
    system_producer_key character varying(120) COLLATE pg_catalog."C",
    system_producer_version smallint,
    system_invocation_id uuid,
    correlation_id uuid,
    causation_id uuid,
    target_type character varying(120) COLLATE pg_catalog."C",
    target_id uuid,
    outcome character varying(24) NOT NULL COLLATE pg_catalog."C",
    idempotency_key character varying(255) NOT NULL COLLATE pg_catalog."C",
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    CONSTRAINT organization_audit_events_actor_shape CHECK (((((actor_type)::text = 'human'::text) AND (actor_user_id IS NOT NULL) AND (system_producer_key IS NULL) AND (system_producer_version IS NULL) AND (system_invocation_id IS NULL)) OR (((actor_type)::text = 'system'::text) AND (actor_user_id IS NULL) AND (actor_session_id IS NULL) AND (system_producer_key IS NOT NULL) AND (((system_producer_key)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text) AND (system_producer_version > 0) AND (system_invocation_id IS NOT NULL)))),
    CONSTRAINT organization_audit_events_idempotency_nonblank CHECK ((((idempotency_key)::text COLLATE "C") ~ '^[A-Za-z0-9][A-Za-z0-9._:/-]*$'::text)),
    CONSTRAINT organization_audit_events_machine_identifiers CHECK (((((producer_key)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text) AND (((event_type)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text) AND (((outcome)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text) AND ((target_type IS NULL) OR (((target_type)::text COLLATE "C") ~ '^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$'::text)))),
    CONSTRAINT organization_audit_events_metadata_object CHECK ((jsonb_typeof(metadata) = 'object'::text)),
    CONSTRAINT organization_audit_events_occurred_at_finite CHECK (isfinite(occurred_at)),
    CONSTRAINT organization_audit_events_recorded_at_finite CHECK (isfinite(recorded_at)),
    CONSTRAINT organization_audit_events_target_pair CHECK (((target_type IS NULL) = (target_id IS NULL))),
    CONSTRAINT organization_audit_events_version_positive CHECK ((event_version > 0))
);


--
-- Name: organizations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.organizations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name character varying(200) NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    brand_id uuid NOT NULL,
    platform_status character varying(24) DEFAULT 'active'::character varying NOT NULL,
    platform_metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    CONSTRAINT organizations_name_nonblank CHECK ((length(translate((name)::text, (((((chr(32) || chr(9)) || chr(10)) || chr(13)) || chr(12)) || chr(11)), ''::text)) > 0)),
    CONSTRAINT organizations_platform_status_allowed CHECK (((platform_status)::text = ANY (ARRAY[('active'::character varying)::text, ('suspended'::character varying)::text, ('closed'::character varying)::text])))
);


--
-- Name: outbox_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.outbox_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    event_key character varying NOT NULL,
    event_type character varying NOT NULL,
    aggregate_type character varying NOT NULL,
    aggregate_id uuid NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    delivery_attempts integer DEFAULT 0 NOT NULL,
    occurred_at timestamp(6) with time zone NOT NULL,
    available_at timestamp(6) with time zone NOT NULL,
    published_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT outbox_events_status_allowed CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('published'::character varying)::text])))
);


--
-- Name: owner_authentication_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.owner_authentication_sessions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    owner_identity_id uuid NOT NULL,
    authenticated_credential_id uuid CONSTRAINT owner_authentication_sessio_authenticated_credential_i_not_null NOT NULL,
    secret_verifier_digest character varying(64) NOT NULL,
    csrf_verifier_digest character varying(64) NOT NULL,
    authenticated_at timestamp(6) with time zone NOT NULL,
    last_seen_at timestamp(6) with time zone NOT NULL,
    idle_expires_at timestamp(6) with time zone NOT NULL,
    absolute_expires_at timestamp(6) with time zone NOT NULL,
    revoked_at timestamp(6) with time zone,
    revocation_reason character varying(160),
    security_version integer NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT owner_session_digest_format CHECK ((((secret_verifier_digest)::text ~ '^[0-9a-f]{64}$'::text) AND ((csrf_verifier_digest)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT owner_session_expiry_order CHECK ((idle_expires_at <= absolute_expires_at))
);


--
-- Name: owner_governance_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.owner_governance_policies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    version character varying(32) NOT NULL,
    status character varying(24) DEFAULT 'provisional'::character varying NOT NULL,
    addition_rule character varying(48) NOT NULL,
    removal_rule character varying(48) NOT NULL,
    root_countersign_removal boolean DEFAULT true NOT NULL,
    protect_final_active_owner boolean DEFAULT true NOT NULL,
    effective_from timestamp(6) with time zone NOT NULL,
    retired_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    rules jsonb DEFAULT '{}'::jsonb NOT NULL,
    CONSTRAINT owner_governance_policy_rules_object CHECK (((jsonb_typeof(rules) = 'object'::text) AND (rules <> '{}'::jsonb))),
    CONSTRAINT owner_governance_policy_status CHECK (((status)::text = ANY (ARRAY[('provisional'::character varying)::text, ('approved'::character varying)::text, ('retired'::character varying)::text])))
);


--
-- Name: owner_identities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.owner_identities (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    email character varying(254) NOT NULL,
    display_name character varying(120) NOT NULL,
    webauthn_user_handle character varying(255) NOT NULL,
    status character varying(24) DEFAULT 'invited'::character varying NOT NULL,
    activated_at timestamp(6) with time zone,
    suspended_at timestamp(6) with time zone,
    revoked_at timestamp(6) with time zone,
    security_version integer DEFAULT 1 NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT owner_identities_security_version_positive CHECK ((security_version > 0)),
    CONSTRAINT owner_identities_status_allowed CHECK (((status)::text = ANY (ARRAY[('invited'::character varying)::text, ('active'::character varying)::text, ('suspended'::character varying)::text, ('revoked'::character varying)::text])))
);


--
-- Name: owner_invitations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.owner_invitations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    owner_identity_id uuid NOT NULL,
    email character varying(254) NOT NULL,
    token_digest character varying(64) NOT NULL,
    status character varying(24) DEFAULT 'pending'::character varying NOT NULL,
    invited_by_type character varying(24) NOT NULL,
    invited_by_id uuid NOT NULL,
    membership_proposal_id uuid,
    expires_at timestamp(6) with time zone NOT NULL,
    accepted_at timestamp(6) with time zone,
    revoked_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    token_generation integer DEFAULT 1 NOT NULL,
    CONSTRAINT owner_invitations_actor_type CHECK (((invited_by_type)::text = ANY (ARRAY[('platform_root'::character varying)::text, ('brand_owner'::character varying)::text]))),
    CONSTRAINT owner_invitations_status_allowed CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('accepted'::character varying)::text, ('expired'::character varying)::text, ('revoked'::character varying)::text]))),
    CONSTRAINT owner_invitations_token_digest_format CHECK (((token_digest)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT owner_invitations_token_generation_positive CHECK ((token_generation > 0))
);


--
-- Name: owner_membership_decisions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.owner_membership_decisions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    proposal_id uuid NOT NULL,
    decider_type character varying(24) NOT NULL,
    decider_id uuid NOT NULL,
    decider_membership_id uuid,
    decision character varying(16) NOT NULL,
    reason text NOT NULL,
    decided_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    authentication_session_id uuid,
    assurance_level character varying(32) DEFAULT 'legacy_unrecorded'::character varying NOT NULL,
    CONSTRAINT owner_membership_decisions_actor_type CHECK (((decider_type)::text = ANY (ARRAY[('platform_root'::character varying)::text, ('brand_owner'::character varying)::text]))),
    CONSTRAINT owner_membership_decisions_assurance_allowed CHECK (((assurance_level)::text = ANY (ARRAY[('legacy_unrecorded'::character varying)::text, ('owner_session'::character varying)::text, ('root_step_up'::character varying)::text]))),
    CONSTRAINT owner_membership_decisions_decision CHECK (((decision)::text = ANY (ARRAY[('approve'::character varying)::text, ('reject'::character varying)::text]))),
    CONSTRAINT owner_membership_decisions_session_evidence CHECK ((((assurance_level)::text = 'legacy_unrecorded'::text) OR (authentication_session_id IS NOT NULL)))
);


--
-- Name: owner_membership_proposals; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.owner_membership_proposals (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    target_owner_identity_id uuid NOT NULL,
    target_membership_id uuid,
    action character varying(24) NOT NULL,
    status character varying(24) DEFAULT 'pending'::character varying NOT NULL,
    governance_policy_id uuid NOT NULL,
    eligible_membership_ids jsonb DEFAULT '[]'::jsonb NOT NULL,
    proposed_by_type character varying(24) NOT NULL,
    proposed_by_id uuid NOT NULL,
    reason text NOT NULL,
    root_countersign_required boolean DEFAULT false NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    resolved_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    policy_version character varying(32) NOT NULL,
    approval_threshold integer NOT NULL,
    decision_rule character varying(48) NOT NULL,
    notice_ends_at timestamp(6) with time zone,
    execution_due_at timestamp(6) with time zone,
    review_expires_at timestamp(6) with time zone,
    executed_at timestamp(6) with time zone,
    correlation_id uuid NOT NULL,
    revalidation_result jsonb DEFAULT '{}'::jsonb NOT NULL,
    notification_ids jsonb DEFAULT '[]'::jsonb NOT NULL,
    cancellation_reason text,
    lock_version integer DEFAULT 0 NOT NULL,
    CONSTRAINT owner_membership_proposals_action CHECK (((action)::text = ANY (ARRAY[('add'::character varying)::text, ('depart'::character varying)::text, ('suspend'::character varying)::text, ('emergency_suspend'::character varying)::text, ('remove'::character varying)::text, ('restore'::character varying)::text]))),
    CONSTRAINT owner_membership_proposals_actor_type CHECK (((proposed_by_type)::text = ANY (ARRAY[('platform_root'::character varying)::text, ('brand_owner'::character varying)::text]))),
    CONSTRAINT owner_membership_proposals_eligible_array CHECK ((jsonb_typeof(eligible_membership_ids) = 'array'::text)),
    CONSTRAINT owner_membership_proposals_evidence_shapes CHECK (((jsonb_typeof(revalidation_result) = 'object'::text) AND (jsonb_typeof(notification_ids) = 'array'::text))),
    CONSTRAINT owner_membership_proposals_execution_before_expiry CHECK (((execution_due_at IS NULL) OR (execution_due_at <= expires_at))),
    CONSTRAINT owner_membership_proposals_notice_before_expiry CHECK (((notice_ends_at IS NULL) OR (notice_ends_at <= expires_at))),
    CONSTRAINT owner_membership_proposals_status CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('awaiting_root'::character varying)::text, ('scheduled'::character varying)::text, ('under_review'::character varying)::text, ('executed'::character varying)::text, ('approved'::character varying)::text, ('rejected'::character varying)::text, ('expired'::character varying)::text, ('cancelled'::character varying)::text, ('superseded'::character varying)::text]))),
    CONSTRAINT owner_membership_proposals_threshold_valid CHECK (((approval_threshold >= 0) AND (approval_threshold <= jsonb_array_length(eligible_membership_ids))))
);


--
-- Name: owner_recovery_grants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.owner_recovery_grants (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    owner_identity_id uuid NOT NULL,
    membership_proposal_id uuid,
    authorized_by_root_id uuid NOT NULL,
    reason text NOT NULL,
    token_digest character varying(64) NOT NULL,
    status character varying(24) DEFAULT 'ready'::character varying NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    completed_at timestamp(6) with time zone,
    revoked_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT owner_recovery_grant_digest_format CHECK (((token_digest)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT owner_recovery_grant_status_allowed CHECK (((status)::text = ANY (ARRAY[('ready'::character varying)::text, ('completed'::character varying)::text, ('revoked'::character varying)::text, ('expired'::character varying)::text])))
);


--
-- Name: owner_webauthn_ceremonies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.owner_webauthn_ceremonies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    owner_identity_id uuid NOT NULL,
    owner_invitation_id uuid,
    session_id uuid,
    purpose character varying(32) NOT NULL,
    action_code character varying(120),
    challenge text NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    consumed_at timestamp(6) with time zone,
    outcome character varying(24),
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    target_id uuid,
    verification_started_at timestamp(6) with time zone,
    owner_recovery_grant_id uuid,
    command_intent_digest character varying(64),
    assurance_consumed_at timestamp(6) with time zone,
    assurance_consumption_reference uuid,
    CONSTRAINT owner_ceremony_assurance_consumption_pair CHECK (((assurance_consumed_at IS NULL) = (assurance_consumption_reference IS NULL))),
    CONSTRAINT owner_ceremony_assurance_consumption_scope CHECK (((assurance_consumed_at IS NULL) OR (((purpose)::text = 'step_up'::text) AND ((outcome)::text = 'succeeded'::text)))),
    CONSTRAINT owner_ceremony_command_digest_format CHECK (((command_intent_digest IS NULL) OR ((command_intent_digest)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT owner_ceremony_purpose_allowed CHECK (((purpose)::text = ANY (ARRAY[('invitation_registration'::character varying)::text, ('authentication'::character varying)::text, ('step_up'::character varying)::text, ('factor_registration'::character varying)::text, ('recovery_registration'::character varying)::text])))
);


--
-- Name: owner_webauthn_credentials; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.owner_webauthn_credentials (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    owner_identity_id uuid NOT NULL,
    credential_id character varying(1024) NOT NULL,
    public_key text NOT NULL,
    sign_count bigint DEFAULT 0 NOT NULL,
    nickname character varying(120) NOT NULL,
    authenticator_attachment character varying(32),
    transports jsonb DEFAULT '[]'::jsonb NOT NULL,
    backup_eligible boolean DEFAULT false NOT NULL,
    backed_up boolean DEFAULT false NOT NULL,
    last_used_at timestamp(6) with time zone,
    revoked_at timestamp(6) with time zone,
    revocation_reason character varying(160),
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    owner_recovery_grant_id uuid,
    CONSTRAINT owner_credential_sign_count_nonnegative CHECK ((sign_count >= 0))
);


--
-- Name: payment_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_attempts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    payment_id uuid NOT NULL,
    method character varying NOT NULL,
    status character varying NOT NULL,
    requested_amount bigint NOT NULL,
    confirmed_amount bigint,
    currency_code character varying(3) NOT NULL,
    idempotency_key character varying NOT NULL,
    confirmed_by_actor_id uuid,
    confirmed_at timestamp(6) with time zone,
    failure_code character varying,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT payment_attempts_amounts_positive CHECK (((requested_amount > 0) AND ((confirmed_amount IS NULL) OR (confirmed_amount > 0)))),
    CONSTRAINT payment_attempts_currency_code_format CHECK ((((currency_code)::text = upper((currency_code)::text)) AND (char_length((currency_code)::text) = 3))),
    CONSTRAINT payment_attempts_method_allowed CHECK (((method)::text = ANY (ARRAY[('cash'::character varying)::text, ('bank_transfer'::character varying)::text]))),
    CONSTRAINT payment_attempts_status_allowed CHECK (((status)::text = ANY (ARRAY[('initiated'::character varying)::text, ('pending'::character varying)::text, ('unknown'::character varying)::text, ('succeeded'::character varying)::text, ('failed'::character varying)::text, ('cancelled'::character varying)::text]))),
    CONSTRAINT payment_attempts_succeeded_evidence_complete CHECK ((((status)::text <> 'succeeded'::text) OR ((confirmed_by_actor_id IS NOT NULL) AND (confirmed_at IS NOT NULL) AND (confirmed_amount IS NOT NULL) AND (confirmed_amount = requested_amount) AND (failure_code IS NULL))))
);


--
-- Name: payment_reconciliation_beneficiary_contexts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_reconciliation_beneficiary_contexts (
    payment_reconciliation_evidence_id uuid CONSTRAINT payment_reconciliation_bene_payment_reconciliation_evi_not_null NOT NULL,
    organization_id uuid CONSTRAINT payment_reconciliation_beneficiary_con_organization_id_not_null NOT NULL,
    branch_id uuid NOT NULL,
    recorded_by_actor_id uuid CONSTRAINT payment_reconciliation_beneficiar_recorded_by_actor_id_not_null NOT NULL,
    configuration_version integer CONSTRAINT payment_reconciliation_beneficia_configuration_version_not_null NOT NULL,
    configuration_digest character varying(64) CONSTRAINT payment_reconciliation_beneficiar_configuration_digest_not_null NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT payment_beneficiary_context_digest_valid CHECK (((configuration_digest)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT payment_beneficiary_context_version_positive CHECK ((configuration_version > 0))
);


--
-- Name: payment_reconciliation_cases; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_reconciliation_cases (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    evidence_id uuid NOT NULL,
    classification character varying NOT NULL,
    status character varying DEFAULT 'open'::character varying NOT NULL,
    opened_by_actor_id uuid NOT NULL,
    opened_at timestamp(6) with time zone NOT NULL,
    resolved_at timestamp(6) with time zone,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT payment_reconciliation_cases_classification_allowed CHECK (((classification)::text = ANY (ARRAY[('claim_only'::character varying)::text, ('unmatched'::character varying)::text, ('underpayment'::character varying)::text, ('exact'::character varying)::text, ('overpayment'::character varying)::text, ('duplicate'::character varying)::text, ('conflict'::character varying)::text]))),
    CONSTRAINT payment_reconciliation_cases_resolution_shape CHECK (((((status)::text = 'open'::text) AND (resolved_at IS NULL)) OR (((status)::text = ANY (ARRAY[('approved'::character varying)::text, ('rejected'::character varying)::text])) AND (resolved_at IS NOT NULL)))),
    CONSTRAINT payment_reconciliation_cases_status_allowed CHECK (((status)::text = ANY (ARRAY[('open'::character varying)::text, ('approved'::character varying)::text, ('rejected'::character varying)::text])))
);


--
-- Name: payment_reconciliation_decisions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_reconciliation_decisions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    payment_reconciliation_case_id uuid CONSTRAINT payment_reconciliation_deci_payment_reconciliation_cas_not_null NOT NULL,
    payment_id uuid NOT NULL,
    evidence_id uuid NOT NULL,
    decision_sequence integer NOT NULL,
    decision character varying NOT NULL,
    reason_digest character varying(64) NOT NULL,
    idempotency_key character varying NOT NULL,
    actor_id uuid NOT NULL,
    session_id uuid NOT NULL,
    correlation_id uuid NOT NULL,
    role_assignment_reference uuid CONSTRAINT payment_reconciliation_decis_role_assignment_reference_not_null NOT NULL,
    employee_reference uuid,
    assurance_reference uuid,
    capability character varying NOT NULL,
    authority_kind character varying NOT NULL,
    transaction_id bigint NOT NULL,
    decided_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT payment_reconciliation_decisions_decision_allowed CHECK (((decision)::text = ANY (ARRAY[('approved'::character varying)::text, ('rejected'::character varying)::text, ('reopened'::character varying)::text]))),
    CONSTRAINT payment_reconciliation_decisions_reason_digest_valid CHECK (((reason_digest)::text ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: payment_reconciliation_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_reconciliation_evidence (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    source_type character varying NOT NULL,
    classification character varying NOT NULL,
    amount bigint NOT NULL,
    currency_code character varying(3) NOT NULL,
    external_reference_digest character varying(64) CONSTRAINT payment_reconciliation_evide_external_reference_digest_not_null NOT NULL,
    evidence_digest character varying(64) NOT NULL,
    idempotency_key character varying NOT NULL,
    recorded_by_actor_id uuid NOT NULL,
    observed_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT payment_reconciliation_evidence_classification_allowed CHECK (((classification)::text = ANY (ARRAY[('claim_only'::character varying)::text, ('unmatched'::character varying)::text, ('underpayment'::character varying)::text, ('exact'::character varying)::text, ('overpayment'::character varying)::text, ('duplicate'::character varying)::text, ('conflict'::character varying)::text]))),
    CONSTRAINT payment_reconciliation_evidence_digests_valid CHECK ((((external_reference_digest)::text ~ '^[0-9a-f]{64}$'::text) AND ((evidence_digest)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT payment_reconciliation_evidence_money_valid CHECK (((amount > 0) AND ((currency_code)::text = upper((currency_code)::text)) AND (char_length((currency_code)::text) = 3))),
    CONSTRAINT payment_reconciliation_evidence_source_allowed CHECK (((source_type)::text = ANY (ARRAY[('customer_claim'::character varying)::text, ('bank_observation'::character varying)::text])))
);


--
-- Name: payment_refund_approvals; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_refund_approvals (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    payment_refund_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    actor_id uuid NOT NULL,
    session_id uuid NOT NULL,
    correlation_id uuid NOT NULL,
    role_assignment_reference uuid NOT NULL,
    employee_reference uuid,
    assurance_reference uuid,
    capability character varying NOT NULL,
    authority_kind character varying NOT NULL,
    idempotency_key character varying NOT NULL,
    transaction_id bigint NOT NULL,
    approved_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT payment_refund_approvals_owner_authority CHECK (((authority_kind)::text = 'owner'::text))
);


--
-- Name: payment_refund_execution_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_refund_execution_attempts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    payment_refund_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    attempt_sequence integer NOT NULL,
    outcome character varying NOT NULL,
    refund_method character varying NOT NULL,
    evidence_digest character varying(64),
    external_reference_digest character varying(64),
    failure_code character varying,
    idempotency_key character varying NOT NULL,
    actor_id uuid NOT NULL,
    session_id uuid NOT NULL,
    correlation_id uuid NOT NULL,
    role_assignment_reference uuid CONSTRAINT payment_refund_execution_att_role_assignment_reference_not_null NOT NULL,
    employee_reference uuid,
    assurance_reference uuid,
    capability character varying NOT NULL,
    authority_kind character varying NOT NULL,
    transaction_id bigint NOT NULL,
    executed_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT payment_refund_execution_evidence_shape CHECK (((((outcome)::text = 'succeeded'::text) AND ((refund_method)::text = 'cash_manual'::text) AND ((evidence_digest)::text ~ '^[0-9a-f]{64}$'::text) AND (external_reference_digest IS NULL) AND (failure_code IS NULL)) OR (((outcome)::text = 'succeeded'::text) AND ((refund_method)::text = 'bank_transfer_manual'::text) AND ((evidence_digest)::text ~ '^[0-9a-f]{64}$'::text) AND ((external_reference_digest)::text ~ '^[0-9a-f]{64}$'::text) AND (failure_code IS NULL)) OR (((outcome)::text = 'pending'::text) AND ((refund_method)::text = 'provider'::text) AND (evidence_digest IS NULL) AND (external_reference_digest IS NULL) AND ((failure_code)::text = 'provider_not_configured'::text)) OR (((outcome)::text = 'pending'::text) AND ((refund_method)::text = ANY (ARRAY[('cash_manual'::character varying)::text, ('bank_transfer_manual'::character varying)::text])) AND (evidence_digest IS NULL) AND (external_reference_digest IS NULL) AND ((failure_code)::text = 'manual_execution_pending'::text)) OR (((outcome)::text = 'failed'::text) AND (evidence_digest IS NULL) AND (external_reference_digest IS NULL) AND ((failure_code)::text = ANY (ARRAY[('manual_payout_interrupted'::character varying)::text, ('evidence_rejected'::character varying)::text, ('provider_unavailable'::character varying)::text]))))),
    CONSTRAINT payment_refund_execution_method_allowed CHECK (((refund_method)::text = ANY (ARRAY[('cash_manual'::character varying)::text, ('bank_transfer_manual'::character varying)::text, ('provider'::character varying)::text]))),
    CONSTRAINT payment_refund_execution_outcome_allowed CHECK (((outcome)::text = ANY (ARRAY[('pending'::character varying)::text, ('failed'::character varying)::text, ('succeeded'::character varying)::text])))
);


--
-- Name: payment_refunds; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_refunds (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    amount bigint NOT NULL,
    currency_code character varying(3) NOT NULL,
    refund_method character varying NOT NULL,
    status character varying DEFAULT 'requested'::character varying NOT NULL,
    request_idempotency_key character varying NOT NULL,
    requested_by_actor_id uuid NOT NULL,
    requested_at timestamp(6) with time zone NOT NULL,
    approved_at timestamp(6) with time zone,
    succeeded_at timestamp(6) with time zone,
    latest_failure_code character varying,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT payment_refunds_method_allowed CHECK (((refund_method)::text = ANY (ARRAY[('cash_manual'::character varying)::text, ('bank_transfer_manual'::character varying)::text, ('provider'::character varying)::text]))),
    CONSTRAINT payment_refunds_money_valid CHECK (((amount > 0) AND ((currency_code)::text = upper((currency_code)::text)) AND (char_length((currency_code)::text) = 3))),
    CONSTRAINT payment_refunds_status_allowed CHECK (((status)::text = ANY (ARRAY[('requested'::character varying)::text, ('approved'::character varying)::text, ('execution_pending'::character varying)::text, ('failed'::character varying)::text, ('succeeded'::character varying)::text]))),
    CONSTRAINT payment_refunds_status_shape CHECK (((((status)::text = 'requested'::text) AND (approved_at IS NULL) AND (succeeded_at IS NULL)) OR (((status)::text = ANY (ARRAY[('approved'::character varying)::text, ('execution_pending'::character varying)::text, ('failed'::character varying)::text])) AND (approved_at IS NOT NULL) AND (succeeded_at IS NULL)) OR (((status)::text = 'succeeded'::text) AND (approved_at IS NOT NULL) AND (succeeded_at IS NOT NULL))))
);


--
-- Name: payment_review_cases; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_review_cases (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    payment_attempt_id uuid NOT NULL,
    kind character varying NOT NULL,
    status character varying DEFAULT 'open'::character varying NOT NULL,
    recorded_by_actor_id uuid NOT NULL,
    opened_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT payment_review_cases_kind_allowed CHECK (((kind)::text = 'late_success'::text)),
    CONSTRAINT payment_review_cases_status_allowed CHECK (((status)::text = ANY (ARRAY[('open'::character varying)::text, ('resolved'::character varying)::text])))
);


--
-- Name: payment_settlement_transition_contexts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_settlement_transition_contexts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    backend_pid integer NOT NULL,
    transaction_id bigint NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    payment_attempt_id uuid CONSTRAINT payment_settlement_transition_conte_payment_attempt_id_not_null NOT NULL,
    actor_id uuid NOT NULL,
    session_id uuid NOT NULL,
    correlation_id uuid NOT NULL,
    role_assignment_reference uuid CONSTRAINT payment_settlement_transitio_role_assignment_reference_not_null NOT NULL,
    employee_reference uuid,
    assurance_reference uuid,
    capability character varying NOT NULL,
    authority_kind character varying NOT NULL,
    requested_amount bigint CONSTRAINT payment_settlement_transition_context_requested_amount_not_null NOT NULL,
    currency_code character varying NOT NULL,
    idempotency_key character varying NOT NULL,
    expected_attempt_status character varying CONSTRAINT payment_settlement_transition__expected_attempt_status_not_null NOT NULL,
    producer character varying DEFAULT 'payments.confirm_settlement'::character varying NOT NULL,
    audit_event_id uuid,
    authorized_at timestamp(6) with time zone NOT NULL,
    decided_at timestamp(6) with time zone NOT NULL,
    applied_at timestamp(6) with time zone,
    completed_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    organization_audit_event_id uuid,
    payment_method character varying DEFAULT 'cash'::character varying NOT NULL,
    reconciliation_case_id uuid,
    CONSTRAINT payment_settlement_transition_authority_valid CHECK ((((authority_kind)::text = ANY (ARRAY[('owner'::character varying)::text, ('branch_manager'::character varying)::text, ('staff'::character varying)::text])) AND ((expected_attempt_status)::text = ANY (ARRAY[('succeeded'::character varying)::text, ('failed'::character varying)::text])) AND ((producer)::text = 'payments.confirm_settlement'::text) AND ((((payment_method)::text = 'cash'::text) AND ((capability)::text = 'pos.payments.cash.confirm'::text) AND (reconciliation_case_id IS NULL)) OR (((payment_method)::text = 'bank_transfer'::text) AND ((capability)::text = 'pos.payments.reconciliation.approve'::text) AND (reconciliation_case_id IS NOT NULL) AND ((expected_attempt_status)::text = 'succeeded'::text))))),
    CONSTRAINT payment_settlement_transition_backend_valid CHECK (((backend_pid > 0) AND (transaction_id > 0))),
    CONSTRAINT payment_settlement_transition_completion_shape CHECK (((completed_at IS NULL) OR (applied_at IS NOT NULL)))
);


--
-- Name: payments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid NOT NULL,
    funding_status character varying DEFAULT 'unpaid'::character varying NOT NULL,
    attempt_activity character varying DEFAULT 'idle'::character varying NOT NULL,
    target_amount bigint NOT NULL,
    successful_amount bigint DEFAULT 0 NOT NULL,
    refunded_amount bigint DEFAULT 0 NOT NULL,
    currency_code character varying(3) NOT NULL,
    fully_settled_at timestamp(6) with time zone,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT payments_amounts_valid CHECK (((target_amount > 0) AND (successful_amount >= 0) AND (refunded_amount >= 0) AND (successful_amount <= target_amount) AND (refunded_amount <= successful_amount))),
    CONSTRAINT payments_attempt_activity_allowed CHECK (((attempt_activity)::text = ANY (ARRAY[('idle'::character varying)::text, ('processing'::character varying)::text, ('reconciliation_required'::character varying)::text]))),
    CONSTRAINT payments_currency_code_format CHECK ((((currency_code)::text = upper((currency_code)::text)) AND (char_length((currency_code)::text) = 3))),
    CONSTRAINT payments_funding_status_allowed CHECK (((funding_status)::text = ANY (ARRAY[('unpaid'::character varying)::text, ('partially_paid'::character varying)::text, ('fully_paid'::character varying)::text, ('partially_refunded'::character varying)::text, ('fully_refunded'::character varying)::text]))),
    CONSTRAINT payments_refund_state_consistent CHECK (((((funding_status)::text = 'unpaid'::text) AND (successful_amount = 0) AND (refunded_amount = 0)) OR (((funding_status)::text = 'partially_paid'::text) AND (successful_amount > 0) AND (successful_amount < target_amount) AND (refunded_amount = 0)) OR (((funding_status)::text = 'fully_paid'::text) AND (successful_amount = target_amount) AND (refunded_amount = 0)) OR (((funding_status)::text = 'partially_refunded'::text) AND (successful_amount = target_amount) AND (refunded_amount > 0) AND (refunded_amount < successful_amount)) OR (((funding_status)::text = 'fully_refunded'::text) AND (successful_amount = target_amount) AND (refunded_amount = successful_amount)))),
    CONSTRAINT payments_valid_state_combination CHECK (((((funding_status)::text = ANY (ARRAY[('unpaid'::character varying)::text, ('partially_paid'::character varying)::text])) AND ((attempt_activity)::text = ANY (ARRAY[('idle'::character varying)::text, ('processing'::character varying)::text, ('reconciliation_required'::character varying)::text]))) OR (((funding_status)::text = ANY (ARRAY[('fully_paid'::character varying)::text, ('partially_refunded'::character varying)::text, ('fully_refunded'::character varying)::text])) AND ((attempt_activity)::text = 'idle'::text))))
);


--
-- Name: platform_administration_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_administration_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    actor_type character varying(24) NOT NULL,
    actor_id uuid,
    session_id uuid,
    action character varying(120) NOT NULL,
    target_type character varying(80),
    target_id uuid,
    outcome character varying(24) NOT NULL,
    correlation_id uuid NOT NULL,
    policy_version character varying(64),
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp(6) with time zone NOT NULL,
    recorded_at timestamp(6) with time zone DEFAULT statement_timestamp() NOT NULL,
    CONSTRAINT platform_administration_events_action_format CHECK (((action)::text ~ '^[a-z][a-z0-9_.:-]{2,119}$'::text)),
    CONSTRAINT platform_administration_events_actor_shape CHECK ((((actor_type)::text = ANY (ARRAY[('system'::character varying)::text, ('anonymous'::character varying)::text])) = (actor_id IS NULL))),
    CONSTRAINT platform_administration_events_actor_type CHECK (((actor_type)::text = ANY (ARRAY[('platform_root'::character varying)::text, ('brand_owner'::character varying)::text, ('workforce_user'::character varying)::text, ('system'::character varying)::text, ('anonymous'::character varying)::text]))),
    CONSTRAINT platform_administration_events_metadata_object CHECK ((jsonb_typeof(metadata) = 'object'::text)),
    CONSTRAINT platform_administration_events_outcome CHECK (((outcome)::text = ANY (ARRAY[('succeeded'::character varying)::text, ('denied'::character varying)::text, ('failed'::character varying)::text, ('requested'::character varying)::text, ('approved'::character varying)::text, ('revoked'::character varying)::text]))),
    CONSTRAINT platform_administration_events_target_pair CHECK (((target_type IS NULL) = (target_id IS NULL)))
);


--
-- Name: platform_notification_delivery_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_notification_delivery_attempts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    platform_notification_email_delivery_id uuid CONSTRAINT platform_notification_deliv_platform_notification_emai_not_null NOT NULL,
    attempt_number integer NOT NULL,
    lease_token uuid NOT NULL,
    outcome character varying(32) DEFAULT 'started'::character varying NOT NULL,
    provider_message_id character varying(160),
    error_code character varying(80),
    started_at timestamp(6) with time zone NOT NULL,
    completed_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_notification_attempt_number_bounded CHECK (((attempt_number >= 1) AND (attempt_number <= 10))),
    CONSTRAINT platform_notification_attempt_outcome_allowed CHECK (((outcome)::text = ANY (ARRAY[('started'::character varying)::text, ('submitted'::character varying)::text, ('retryable_failure'::character varying)::text, ('uncertain'::character varying)::text, ('permanent_failure'::character varying)::text, ('suppressed'::character varying)::text])))
);


--
-- Name: platform_notification_email_deliveries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_notification_email_deliveries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    platform_notification_id uuid CONSTRAINT platform_notification_email_d_platform_notification_id_not_null NOT NULL,
    provider character varying(32) NOT NULL,
    idempotency_key character varying(100) NOT NULL,
    recipient_address_digest character varying(64) CONSTRAINT platform_notification_email_d_recipient_address_digest_not_null NOT NULL,
    recipient_address_ciphertext text CONSTRAINT platform_notification_email_recipient_address_cipherte_not_null NOT NULL,
    payload_ciphertext text CONSTRAINT platform_notification_email_deliver_payload_ciphertext_not_null NOT NULL,
    status character varying(32) DEFAULT 'pending'::character varying NOT NULL,
    attempt_count integer DEFAULT 0 NOT NULL,
    available_at timestamp(6) with time zone NOT NULL,
    lease_token uuid,
    lease_expires_at timestamp(6) with time zone,
    provider_message_id character varying(160),
    last_error_code character varying(80),
    last_error_at timestamp(6) with time zone,
    submitted_at timestamp(6) with time zone,
    delivered_at timestamp(6) with time zone,
    terminal_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_notification_email_attempt_count_bounded CHECK (((attempt_count >= 0) AND (attempt_count <= 10))),
    CONSTRAINT platform_notification_email_lease_pair CHECK (((lease_token IS NULL) = (lease_expires_at IS NULL))),
    CONSTRAINT platform_notification_email_processing_lease CHECK ((((status)::text = 'processing'::text) = (lease_token IS NOT NULL))),
    CONSTRAINT platform_notification_email_recipient_digest_format CHECK (((recipient_address_digest)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT platform_notification_email_status_allowed CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('processing'::character varying)::text, ('retryable_failure'::character varying)::text, ('uncertain'::character varying)::text, ('submitted'::character varying)::text, ('delivered'::character varying)::text, ('delayed'::character varying)::text, ('bounced'::character varying)::text, ('complained'::character varying)::text, ('suppressed'::character varying)::text, ('permanent_failure'::character varying)::text, ('superseded'::character varying)::text])))
);


--
-- Name: platform_notification_provider_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_notification_provider_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    provider character varying(32) NOT NULL,
    provider_event_id character varying(200) CONSTRAINT platform_notification_provider_event_provider_event_id_not_null NOT NULL,
    provider_message_id character varying(160),
    event_type character varying(100) NOT NULL,
    payload_digest character varying(64) NOT NULL,
    outcome character varying(24) NOT NULL,
    occurred_at timestamp(6) with time zone NOT NULL,
    processed_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_notification_provider_event_outcome_allowed CHECK (((outcome)::text = ANY (ARRAY[('applied'::character varying)::text, ('ignored'::character varying)::text, ('orphaned'::character varying)::text]))),
    CONSTRAINT platform_notification_provider_payload_digest_format CHECK (((payload_digest)::text ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: platform_notification_suppressions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_notification_suppressions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    recipient_address_digest character varying(64) CONSTRAINT platform_notification_suppres_recipient_address_digest_not_null NOT NULL,
    reason character varying(32) NOT NULL,
    provider character varying(32) NOT NULL,
    provider_message_id character varying(160),
    active_at timestamp(6) with time zone NOT NULL,
    cleared_at timestamp(6) with time zone,
    clearance_reason character varying(500),
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_notification_suppression_digest_format CHECK (((recipient_address_digest)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT platform_notification_suppression_reason_allowed CHECK (((reason)::text = ANY (ARRAY[('bounce'::character varying)::text, ('complaint'::character varying)::text, ('manual'::character varying)::text])))
);


--
-- Name: platform_notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_notifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    recipient_kind character varying(32) NOT NULL,
    recipient_reference character varying(160) NOT NULL,
    source_event_key character varying(200) NOT NULL,
    event_type character varying(160) NOT NULL,
    category character varying(64) NOT NULL,
    severity character varying(16) NOT NULL,
    title character varying(200) NOT NULL,
    body text NOT NULL,
    action_path character varying(500),
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp(6) with time zone NOT NULL,
    read_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_notification_action_path_safe CHECK (((action_path IS NULL) OR (((action_path)::text ~~ '/%'::text) AND ((action_path)::text !~~ '%?%'::text)))),
    CONSTRAINT platform_notification_body_bounded CHECK (((char_length(body) >= 1) AND (char_length(body) <= 4000))),
    CONSTRAINT platform_notification_recipient_kind_allowed CHECK (((recipient_kind)::text = ANY (ARRAY[('platform_root'::character varying)::text, ('owner'::character varying)::text, ('workforce'::character varying)::text, ('workforce_invitee'::character varying)::text]))),
    CONSTRAINT platform_notification_severity_allowed CHECK (((severity)::text = ANY (ARRAY[('info'::character varying)::text, ('important'::character varying)::text, ('critical'::character varying)::text])))
);


--
-- Name: platform_root_authentication_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_root_authentication_sessions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    platform_root_identity_id uuid CONSTRAINT platform_root_authentication_platform_root_identity_id_not_null NOT NULL,
    secret_verifier_digest character varying(64) CONSTRAINT platform_root_authentication_se_secret_verifier_digest_not_null NOT NULL,
    csrf_verifier_digest character varying(64) CONSTRAINT platform_root_authentication_sess_csrf_verifier_digest_not_null NOT NULL,
    authenticated_credential_id uuid CONSTRAINT platform_root_authenticatio_authenticated_credential_i_not_null NOT NULL,
    authenticated_at timestamp(6) with time zone NOT NULL,
    last_seen_at timestamp(6) with time zone NOT NULL,
    idle_expires_at timestamp(6) with time zone NOT NULL,
    absolute_expires_at timestamp(6) with time zone CONSTRAINT platform_root_authentication_sessi_absolute_expires_at_not_null NOT NULL,
    revoked_at timestamp(6) with time zone,
    revocation_reason character varying(160),
    client_label character varying(120),
    security_version integer NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_root_session_digest_format CHECK ((((secret_verifier_digest)::text ~ '^[0-9a-f]{64}$'::text) AND ((csrf_verifier_digest)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT platform_root_session_expiry_order CHECK ((idle_expires_at <= absolute_expires_at))
);


--
-- Name: platform_root_identities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_root_identities (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    singleton_key integer DEFAULT 1 NOT NULL,
    email character varying(254) NOT NULL,
    display_name character varying(120) NOT NULL,
    webauthn_user_handle character varying(255) NOT NULL,
    status character varying(32) DEFAULT 'pending_bootstrap'::character varying NOT NULL,
    bootstrap_token_digest character varying(64),
    bootstrap_expires_at timestamp(6) with time zone,
    activated_at timestamp(6) with time zone,
    recovery_locked_at timestamp(6) with time zone,
    security_version integer DEFAULT 1 NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    bootstrap_token_purpose character varying(32),
    bootstrap_token_generation integer DEFAULT 0 NOT NULL,
    CONSTRAINT platform_root_bootstrap_digest CHECK (((bootstrap_token_digest IS NULL) OR ((bootstrap_token_digest)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT platform_root_bootstrap_generation_nonnegative CHECK ((bootstrap_token_generation >= 0)),
    CONSTRAINT platform_root_bootstrap_pair CHECK ((((bootstrap_token_digest IS NULL) = (bootstrap_expires_at IS NULL)) AND ((bootstrap_token_digest IS NULL) = (bootstrap_token_purpose IS NULL)))),
    CONSTRAINT platform_root_bootstrap_purpose_allowed CHECK (((bootstrap_token_purpose IS NULL) OR ((bootstrap_token_purpose)::text = ANY (ARRAY[('legacy_initial_bootstrap'::character varying)::text, ('initial_bootstrap'::character varying)::text, ('bootstrap_resume'::character varying)::text])))),
    CONSTRAINT platform_root_security_version_positive CHECK ((security_version > 0)),
    CONSTRAINT platform_root_singleton_key CHECK ((singleton_key = 1)),
    CONSTRAINT platform_root_status_allowed CHECK (((status)::text = ANY (ARRAY[('pending_bootstrap'::character varying)::text, ('active'::character varying)::text, ('recovery_locked'::character varying)::text, ('suspended'::character varying)::text])))
);


--
-- Name: platform_root_recovery_approvals; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_root_recovery_approvals (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    recovery_request_id uuid NOT NULL,
    custodian_label character varying(120) NOT NULL,
    decision character varying(16) NOT NULL,
    approval_reference_digest character varying(64) CONSTRAINT platform_root_recovery_appro_approval_reference_digest_not_null NOT NULL,
    decided_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_root_recovery_approval_decision CHECK (((decision)::text = ANY (ARRAY[('approve'::character varying)::text, ('deny'::character varying)::text]))),
    CONSTRAINT platform_root_recovery_approval_digest CHECK (((approval_reference_digest)::text ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: platform_root_recovery_materials; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_root_recovery_materials (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    platform_root_identity_id uuid CONSTRAINT platform_root_recovery_mater_platform_root_identity_id_not_null NOT NULL,
    code_digest character varying(64) NOT NULL,
    custodian_label character varying(120) NOT NULL,
    status character varying(24) DEFAULT 'active'::character varying NOT NULL,
    consumed_at timestamp(6) with time zone,
    revoked_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_root_recovery_digest_format CHECK (((code_digest)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT platform_root_recovery_material_status CHECK (((status)::text = ANY (ARRAY[('active'::character varying)::text, ('consumed'::character varying)::text, ('revoked'::character varying)::text])))
);


--
-- Name: platform_root_recovery_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_root_recovery_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    platform_root_identity_id uuid CONSTRAINT platform_root_recovery_reque_platform_root_identity_id_not_null NOT NULL,
    recovery_material_id uuid NOT NULL,
    status character varying(24) DEFAULT 'pending'::character varying NOT NULL,
    reason text NOT NULL,
    available_at timestamp(6) with time zone NOT NULL,
    completed_at timestamp(6) with time zone,
    cancelled_at timestamp(6) with time zone,
    enrollment_token_digest character varying(64),
    enrollment_token_expires_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_root_recovery_enrollment_pair CHECK (((enrollment_token_digest IS NULL) = (enrollment_token_expires_at IS NULL))),
    CONSTRAINT platform_root_recovery_request_status CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('approved'::character varying)::text, ('ready'::character varying)::text, ('completed'::character varying)::text, ('cancelled'::character varying)::text, ('denied'::character varying)::text])))
);


--
-- Name: platform_root_step_up_assurances; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_root_step_up_assurances (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    platform_root_identity_id uuid CONSTRAINT platform_root_step_up_assura_platform_root_identity_id_not_null NOT NULL,
    session_id uuid NOT NULL,
    credential_id uuid NOT NULL,
    action_code character varying(120) NOT NULL,
    target_id uuid,
    verified_at timestamp(6) with time zone NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    invalidated_at timestamp(6) with time zone,
    policy_version character varying(64) NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_root_assurance_positive_window CHECK ((expires_at > verified_at))
);


--
-- Name: platform_root_webauthn_ceremonies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_root_webauthn_ceremonies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    platform_root_identity_id uuid CONSTRAINT platform_root_webauthn_cerem_platform_root_identity_id_not_null NOT NULL,
    session_id uuid,
    purpose character varying(32) NOT NULL,
    action_code character varying(120),
    challenge text NOT NULL,
    policy_version character varying(64) NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    consumed_at timestamp(6) with time zone,
    outcome character varying(24),
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    target_id uuid,
    verification_started_at timestamp(6) with time zone,
    bootstrap_token_generation integer,
    CONSTRAINT platform_root_ceremony_bootstrap_generation_positive CHECK (((bootstrap_token_generation IS NULL) OR (bootstrap_token_generation > 0))),
    CONSTRAINT platform_root_ceremony_purpose_allowed CHECK (((purpose)::text = ANY (ARRAY[('bootstrap_registration'::character varying)::text, ('bootstrap_assertion'::character varying)::text, ('authentication'::character varying)::text, ('step_up'::character varying)::text, ('factor_registration'::character varying)::text, ('recovery_registration'::character varying)::text]))),
    CONSTRAINT platform_root_ceremony_session_scope CHECK ((((purpose)::text = ANY (ARRAY[('step_up'::character varying)::text, ('factor_registration'::character varying)::text])) = (session_id IS NOT NULL)))
);


--
-- Name: platform_root_webauthn_credentials; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_root_webauthn_credentials (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    platform_root_identity_id uuid CONSTRAINT platform_root_webauthn_crede_platform_root_identity_id_not_null NOT NULL,
    credential_id character varying(1024) NOT NULL,
    public_key text NOT NULL,
    sign_count bigint DEFAULT 0 NOT NULL,
    nickname character varying(120) NOT NULL,
    authenticator_attachment character varying(32),
    transports jsonb DEFAULT '[]'::jsonb NOT NULL,
    backup_eligible boolean DEFAULT false NOT NULL,
    backed_up boolean DEFAULT false NOT NULL,
    last_used_at timestamp(6) with time zone,
    revoked_at timestamp(6) with time zone,
    revocation_reason character varying(160),
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    recovery_request_id uuid,
    CONSTRAINT platform_root_credential_sign_count_nonnegative CHECK ((sign_count >= 0)),
    CONSTRAINT platform_root_credential_transports_array CHECK ((jsonb_typeof(transports) = 'array'::text))
);


--
-- Name: platform_support_access_grants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_support_access_grants (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    requested_by_root_id uuid NOT NULL,
    approved_by_membership_id uuid,
    status character varying(24) DEFAULT 'requested'::character varying NOT NULL,
    business_justification text NOT NULL,
    scope jsonb DEFAULT '{}'::jsonb NOT NULL,
    read_only boolean DEFAULT true NOT NULL,
    starts_at timestamp(6) with time zone NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    approved_at timestamp(6) with time zone,
    activated_at timestamp(6) with time zone,
    revoked_at timestamp(6) with time zone,
    revocation_reason character varying(160),
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT platform_support_access_positive_window CHECK ((expires_at > starts_at)),
    CONSTRAINT platform_support_access_scope_object CHECK ((jsonb_typeof(scope) = 'object'::text)),
    CONSTRAINT platform_support_access_status_allowed CHECK (((status)::text = ANY (ARRAY[('requested'::character varying)::text, ('approved'::character varying)::text, ('active'::character varying)::text, ('expired'::character varying)::text, ('revoked'::character varying)::text, ('denied'::character varying)::text])))
);


--
-- Name: preparation_cancellation_consequences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_cancellation_consequences (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    order_cancellation_case_id uuid CONSTRAINT preparation_cancellation_co_order_cancellation_case_id_not_null NOT NULL,
    preparation_ticket_id uuid CONSTRAINT preparation_cancellation_consequ_preparation_ticket_id_not_null NOT NULL,
    preparation_item_id uuid CONSTRAINT preparation_cancellation_consequen_preparation_item_id_not_null NOT NULL,
    consequence_type character varying(32) NOT NULL,
    source_status character varying(24) NOT NULL,
    recorded_by_actor_id uuid CONSTRAINT preparation_cancellation_conseque_recorded_by_actor_id_not_null NOT NULL,
    recorded_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT preparation_cancellation_consequences_allowed CHECK ((((consequence_type)::text = ANY (ARRAY[('queued_cancelled'::character varying)::text, ('waste'::character varying)::text, ('customer_exception'::character varying)::text])) AND ((source_status)::text = ANY (ARRAY[('queued'::character varying)::text, ('in_progress'::character varying)::text, ('completed'::character varying)::text]))))
);


--
-- Name: preparation_cancellation_fences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_cancellation_fences (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    order_cancellation_case_id uuid CONSTRAINT preparation_cancellation_fe_order_cancellation_case_id_not_null NOT NULL,
    fenced_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: preparation_delivery_contexts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_delivery_contexts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    backend_pid integer NOT NULL,
    transaction_id bigint NOT NULL,
    outbox_event_id uuid NOT NULL,
    mutation_kind character varying(32) NOT NULL,
    opened_at timestamp(6) without time zone NOT NULL,
    completed_at timestamp(6) without time zone,
    CONSTRAINT preparation_delivery_contexts_kind_allowed CHECK (((mutation_kind)::text = 'retry_schedule'::text))
);


--
-- Name: preparation_dispatch_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_dispatch_attempts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    preparation_dispatch_id uuid NOT NULL,
    attempt_number integer NOT NULL,
    status character varying NOT NULL,
    idempotency_key character varying NOT NULL,
    actor_id uuid,
    started_at timestamp(6) with time zone NOT NULL,
    completed_at timestamp(6) with time zone,
    error_code character varying,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    actor_type character varying(16) DEFAULT 'human'::character varying NOT NULL,
    outbox_event_id uuid,
    system_invocation_id uuid,
    failure_classification character varying(32),
    failure_reference uuid,
    lease_token uuid,
    lease_owner character varying(200),
    lease_expires_at timestamp(6) without time zone,
    heartbeat_at timestamp(6) without time zone,
    CONSTRAINT preparation_dispatch_attempts_actor_shape CHECK (((((actor_type)::text = 'human'::text) AND (actor_id IS NOT NULL) AND (system_invocation_id IS NULL) AND (outbox_event_id IS NULL)) OR (((actor_type)::text = 'system'::text) AND (actor_id IS NULL) AND (system_invocation_id IS NOT NULL) AND (outbox_event_id IS NOT NULL)))),
    CONSTRAINT preparation_dispatch_attempts_actor_type_allowed CHECK (((actor_type)::text = ANY (ARRAY[('human'::character varying)::text, ('system'::character varying)::text]))),
    CONSTRAINT preparation_dispatch_attempts_lease_shape CHECK (((((actor_type)::text = 'human'::text) AND (lease_token IS NULL) AND (lease_owner IS NULL) AND (lease_expires_at IS NULL) AND (heartbeat_at IS NULL)) OR (((actor_type)::text = 'system'::text) AND ((((status)::text = ANY (ARRAY[('succeeded'::character varying)::text, ('failed'::character varying)::text])) AND (lease_token IS NULL) AND (lease_owner IS NULL) AND (lease_expires_at IS NULL) AND (heartbeat_at IS NULL)) OR ((lease_token IS NOT NULL) AND ((char_length(btrim((lease_owner)::text)) >= 1) AND (char_length(btrim((lease_owner)::text)) <= 200)) AND (lease_expires_at IS NOT NULL) AND (heartbeat_at IS NOT NULL) AND (lease_expires_at > started_at) AND (heartbeat_at >= started_at)))))),
    CONSTRAINT preparation_dispatch_attempts_outcome_shape CHECK (((((status)::text = 'started'::text) AND (completed_at IS NULL) AND (error_code IS NULL) AND (failure_classification IS NULL) AND (failure_reference IS NULL)) OR (((status)::text = 'succeeded'::text) AND (completed_at IS NOT NULL) AND (error_code IS NULL) AND (failure_classification IS NULL) AND (failure_reference IS NULL)) OR (((status)::text = 'failed'::text) AND (completed_at IS NOT NULL) AND (error_code IS NOT NULL) AND ((failure_classification)::text = ANY (ARRAY[('transient'::character varying)::text, ('unsupported'::character varying)::text, ('evidence_integrity'::character varying)::text, ('permanent'::character varying)::text])) AND (failure_reference IS NOT NULL)))),
    CONSTRAINT preparation_dispatch_attempts_status_allowed CHECK (((status)::text = ANY (ARRAY[('started'::character varying)::text, ('succeeded'::character varying)::text, ('failed'::character varying)::text])))
);


--
-- Name: preparation_dispatch_failure_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_dispatch_failure_evidence (
    id uuid NOT NULL,
    outbox_event_id uuid NOT NULL,
    preparation_dispatch_id uuid,
    dispatch_attempt_id uuid CONSTRAINT preparation_dispatch_failure_evide_dispatch_attempt_id_not_null NOT NULL,
    system_invocation_id uuid CONSTRAINT preparation_dispatch_failure_evid_system_invocation_id_not_null NOT NULL,
    classification character varying(40) NOT NULL,
    error_code character varying(120) NOT NULL,
    failure_reference uuid CONSTRAINT preparation_dispatch_failure_evidenc_failure_reference_not_null NOT NULL,
    source_snapshot_fingerprint character varying(64),
    producer character varying(120) NOT NULL,
    facts jsonb NOT NULL,
    decided_at timestamp with time zone NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT preparation_failure_evidence_classification_allowed CHECK (((classification)::text = ANY (ARRAY[('transient'::character varying)::text, ('unsupported'::character varying)::text, ('permanent'::character varying)::text, ('evidence_integrity'::character varying)::text]))),
    CONSTRAINT preparation_failure_evidence_facts_object CHECK ((jsonb_typeof(facts) = 'object'::text)),
    CONSTRAINT preparation_failure_evidence_fingerprint_format CHECK (((source_snapshot_fingerprint IS NULL) OR ((source_snapshot_fingerprint)::text ~ '^[0-9a-f]{64}$'::text))),
    CONSTRAINT preparation_failure_evidence_producer_exact CHECK (((producer)::text = 'preparation.dispatch_consumer'::text))
);


--
-- Name: preparation_dispatch_quarantines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_dispatch_quarantines (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    outbox_event_id uuid NOT NULL,
    preparation_dispatch_id uuid,
    reason_code character varying(80) NOT NULL,
    failure_reference uuid NOT NULL,
    system_invocation_id uuid NOT NULL,
    payload_digest character varying(64) NOT NULL,
    quarantined_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT preparation_dispatch_quarantines_payload_digest_format CHECK (((payload_digest)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT preparation_dispatch_quarantines_reason_present CHECK (((char_length(btrim((reason_code)::text)) >= 1) AND (char_length(btrim((reason_code)::text)) <= 80)))
);


--
-- Name: preparation_dispatches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_dispatches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    idempotency_key character varying NOT NULL,
    requested_at timestamp(6) with time zone NOT NULL,
    dispatched_at timestamp(6) with time zone,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT preparation_dispatches_status_allowed CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('dispatched'::character varying)::text])))
);


--
-- Name: preparation_execution_receipts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_execution_receipts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    preparation_ticket_id uuid NOT NULL,
    preparation_item_id uuid,
    operation_type character varying(32) NOT NULL,
    idempotency_key character varying(200) NOT NULL,
    request_fingerprint character varying(64) NOT NULL,
    result_ticket_version integer NOT NULL,
    result_snapshot jsonb NOT NULL,
    actor_id uuid NOT NULL,
    occurred_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT preparation_execution_receipts_fingerprint_format CHECK (((request_fingerprint)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT preparation_execution_receipts_idempotency_format CHECK ((((idempotency_key)::text COLLATE "C") ~ '^[!-~]{16,200}$'::text)),
    CONSTRAINT preparation_execution_receipts_occurred_at_finite CHECK (isfinite(occurred_at)),
    CONSTRAINT preparation_execution_receipts_operation_allowed CHECK (((operation_type)::text = ANY (ARRAY[('item_start'::character varying)::text, ('item_complete'::character varying)::text, ('ticket_complete'::character varying)::text]))),
    CONSTRAINT preparation_execution_receipts_snapshot_object CHECK ((jsonb_typeof(result_snapshot) = 'object'::text)),
    CONSTRAINT preparation_execution_receipts_target_shape CHECK (((((operation_type)::text = ANY (ARRAY[('item_start'::character varying)::text, ('item_complete'::character varying)::text])) AND (preparation_item_id IS NOT NULL)) OR (((operation_type)::text = 'ticket_complete'::text) AND (preparation_item_id IS NULL)))),
    CONSTRAINT preparation_execution_receipts_version_positive CHECK ((result_ticket_version > 0))
);


--
-- Name: preparation_handoff_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_handoff_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    preparation_handoff_id uuid NOT NULL,
    event_type character varying(32) NOT NULL,
    actor_id uuid NOT NULL,
    idempotency_key character varying(200) NOT NULL,
    reason character varying(500),
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT preparation_handoff_events_shape CHECK ((((event_type)::text = ANY (ARRAY[('ready_confirmed'::character varying)::text, ('handed_over'::character varying)::text, ('issue_reported'::character varying)::text])) AND (((event_type)::text <> 'issue_reported'::text) OR ((reason IS NOT NULL) AND (length(btrim((reason)::text)) >= 1) AND (length(btrim((reason)::text)) <= 500)))))
);


--
-- Name: preparation_handoffs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_handoffs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    preparation_ticket_id uuid NOT NULL,
    status character varying(24) NOT NULL,
    ready_by_actor_id uuid NOT NULL,
    ready_at timestamp(6) without time zone NOT NULL,
    handed_over_by_actor_id uuid,
    handed_over_at timestamp(6) without time zone,
    linkage_basis character varying(32),
    confirmation_method character varying(32),
    ready_idempotency_key character varying(200) NOT NULL,
    handoff_idempotency_key character varying(200),
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT preparation_handoffs_lifecycle_shape CHECK (((((status)::text = 'ready'::text) AND (handed_over_by_actor_id IS NULL) AND (handed_over_at IS NULL) AND (linkage_basis IS NULL) AND (confirmation_method IS NULL) AND (handoff_idempotency_key IS NULL) AND (lock_version = 0)) OR (((status)::text = 'handed_over'::text) AND (handed_over_by_actor_id IS NOT NULL) AND (handed_over_at IS NOT NULL) AND (handoff_idempotency_key IS NOT NULL) AND (lock_version = 1) AND ((((linkage_basis)::text = 'order_reference'::text) AND ((confirmation_method)::text = 'verbal_order_match'::text)) OR (((linkage_basis)::text = 'table_reference'::text) AND ((confirmation_method)::text = 'table_presence'::text))))))
);


--
-- Name: preparation_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    preparation_ticket_id uuid NOT NULL,
    order_id uuid NOT NULL,
    source_order_item_id uuid NOT NULL,
    product_id uuid NOT NULL,
    product_name_snapshot character varying(200) NOT NULL,
    variant_id uuid NOT NULL,
    variant_name_snapshot character varying(150) NOT NULL,
    modifier_snapshot jsonb DEFAULT '[]'::jsonb NOT NULL,
    source_confirmed_at timestamp(6) without time zone NOT NULL,
    source_price_version_id uuid NOT NULL,
    source_publication_decision_reference uuid CONSTRAINT preparation_items_source_publication_decision_referenc_not_null NOT NULL,
    source_quote_evidence_fingerprint character varying(64) NOT NULL,
    quantity integer NOT NULL,
    note text,
    status character varying(20) DEFAULT 'queued'::character varying NOT NULL,
    started_by_actor_id uuid,
    started_at timestamp(6) without time zone,
    completed_by_actor_id uuid,
    completed_at timestamp(6) without time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT preparation_items_lifecycle_shape CHECK (((((status)::text = 'queued'::text) AND (started_by_actor_id IS NULL) AND (started_at IS NULL) AND (completed_by_actor_id IS NULL) AND (completed_at IS NULL)) OR (((status)::text = 'in_progress'::text) AND (started_by_actor_id IS NOT NULL) AND (started_at IS NOT NULL) AND (completed_by_actor_id IS NULL) AND (completed_at IS NULL)) OR (((status)::text = 'completed'::text) AND (started_by_actor_id IS NOT NULL) AND (started_at IS NOT NULL) AND (completed_by_actor_id IS NOT NULL) AND (completed_at IS NOT NULL)))),
    CONSTRAINT preparation_items_modifier_snapshot_array CHECK ((jsonb_typeof(modifier_snapshot) = 'array'::text)),
    CONSTRAINT preparation_items_note_length CHECK (((note IS NULL) OR ((char_length(note) >= 1) AND (char_length(note) <= 500)))),
    CONSTRAINT preparation_items_product_name_present CHECK (((char_length(btrim((product_name_snapshot)::text)) >= 1) AND (char_length(btrim((product_name_snapshot)::text)) <= 200))),
    CONSTRAINT preparation_items_quantity_valid CHECK (((quantity >= 1) AND (quantity <= 99))),
    CONSTRAINT preparation_items_source_quote_fingerprint_format CHECK (((source_quote_evidence_fingerprint)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT preparation_items_status_allowed CHECK (((status)::text = ANY (ARRAY[('queued'::character varying)::text, ('in_progress'::character varying)::text, ('completed'::character varying)::text]))),
    CONSTRAINT preparation_items_variant_name_present CHECK (((char_length(btrim((variant_name_snapshot)::text)) >= 1) AND (char_length(btrim((variant_name_snapshot)::text)) <= 150)))
);


--
-- Name: preparation_remakes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_remakes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    order_cancellation_case_id uuid NOT NULL,
    original_preparation_item_id uuid NOT NULL,
    status character varying(24) NOT NULL,
    reason character varying(500) NOT NULL,
    requested_by_actor_id uuid NOT NULL,
    approved_by_actor_id uuid,
    queued_by_actor_id uuid,
    request_idempotency_key character varying(200) NOT NULL,
    approval_idempotency_key character varying(200),
    queue_idempotency_key character varying(200),
    requested_at timestamp(6) without time zone NOT NULL,
    approved_at timestamp(6) without time zone,
    queued_at timestamp(6) without time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    completed_by_actor_id uuid,
    completion_idempotency_key character varying(200),
    completed_at timestamp(6) without time zone,
    CONSTRAINT preparation_remakes_business_shape CHECK ((((status)::text = ANY (ARRAY[('requested'::character varying)::text, ('approved'::character varying)::text, ('queued'::character varying)::text, ('completed'::character varying)::text, ('cancelled'::character varying)::text])) AND ((length(btrim((reason)::text)) >= 1) AND (length(btrim((reason)::text)) <= 500)))),
    CONSTRAINT preparation_remakes_lifecycle_shape CHECK (((((status)::text = 'requested'::text) AND (approved_by_actor_id IS NULL) AND (approved_at IS NULL) AND (queued_by_actor_id IS NULL) AND (queued_at IS NULL) AND (completed_by_actor_id IS NULL) AND (completion_idempotency_key IS NULL) AND (completed_at IS NULL)) OR (((status)::text = 'approved'::text) AND (approved_by_actor_id IS NOT NULL) AND (approved_at IS NOT NULL) AND (queued_by_actor_id IS NULL) AND (queued_at IS NULL) AND (completed_by_actor_id IS NULL) AND (completion_idempotency_key IS NULL) AND (completed_at IS NULL)) OR (((status)::text = ANY (ARRAY[('queued'::character varying)::text, ('cancelled'::character varying)::text])) AND (approved_by_actor_id IS NOT NULL) AND (approved_at IS NOT NULL) AND (queued_by_actor_id IS NOT NULL) AND (queued_at IS NOT NULL) AND (completed_by_actor_id IS NULL) AND (completion_idempotency_key IS NULL) AND (completed_at IS NULL)) OR (((status)::text = 'completed'::text) AND (approved_by_actor_id IS NOT NULL) AND (approved_at IS NOT NULL) AND (queued_by_actor_id IS NOT NULL) AND (queued_at IS NOT NULL) AND (completed_by_actor_id IS NOT NULL) AND (completion_idempotency_key IS NOT NULL) AND (completed_at IS NOT NULL))))
);


--
-- Name: preparation_settlement_contexts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_settlement_contexts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    backend_pid integer NOT NULL,
    transaction_id bigint NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    payment_id uuid NOT NULL,
    payment_attempt_id uuid NOT NULL,
    preparation_dispatch_id uuid,
    outbox_event_id uuid,
    settled_at timestamp(6) with time zone NOT NULL,
    opened_at timestamp(6) with time zone NOT NULL,
    completed_at timestamp(6) with time zone,
    payment_transition_context_id uuid,
    CONSTRAINT preparation_settlement_contexts_backend_valid CHECK (((backend_pid > 0) AND (transaction_id > 0))),
    CONSTRAINT preparation_settlement_contexts_completion_shape CHECK ((((preparation_dispatch_id IS NULL) = (outbox_event_id IS NULL)) AND ((completed_at IS NULL) OR (preparation_dispatch_id IS NOT NULL)))),
    CONSTRAINT preparation_settlement_contexts_times_finite CHECK ((isfinite(settled_at) AND isfinite(opened_at) AND ((completed_at IS NULL) OR isfinite(completed_at))))
);


--
-- Name: preparation_tickets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_tickets (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    preparation_dispatch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_number_snapshot character varying(64) NOT NULL,
    source_snapshot_fingerprint character varying(64) NOT NULL,
    status character varying(20) DEFAULT 'queued'::character varying NOT NULL,
    accepted_at timestamp(6) without time zone NOT NULL,
    started_at timestamp(6) without time zone,
    completed_by_actor_id uuid,
    completed_at timestamp(6) without time zone,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    service_channel character varying(16) NOT NULL,
    table_reference_snapshot character varying(32),
    CONSTRAINT preparation_tickets_lifecycle_shape CHECK (((((status)::text = 'queued'::text) AND (started_at IS NULL) AND (completed_by_actor_id IS NULL) AND (completed_at IS NULL)) OR (((status)::text = 'in_progress'::text) AND (started_at IS NOT NULL) AND (completed_by_actor_id IS NULL) AND (completed_at IS NULL)) OR (((status)::text = 'completed'::text) AND (started_at IS NOT NULL) AND (completed_by_actor_id IS NOT NULL) AND (completed_at IS NOT NULL)))),
    CONSTRAINT preparation_tickets_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT preparation_tickets_order_number_present CHECK (((char_length(btrim((order_number_snapshot)::text)) >= 1) AND (char_length(btrim((order_number_snapshot)::text)) <= 64))),
    CONSTRAINT preparation_tickets_service_location_shape CHECK ((((service_channel)::text = ANY (ARRAY[('dine_in'::character varying)::text, ('takeaway'::character varying)::text])) AND ((table_reference_snapshot IS NULL) OR (((service_channel)::text = 'dine_in'::text) AND ((length(btrim((table_reference_snapshot)::text)) >= 1) AND (length(btrim((table_reference_snapshot)::text)) <= 32)))))),
    CONSTRAINT preparation_tickets_source_fingerprint_format CHECK (((source_snapshot_fingerprint)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT preparation_tickets_status_allowed CHECK (((status)::text = ANY (ARRAY[('queued'::character varying)::text, ('in_progress'::character varying)::text, ('completed'::character varying)::text])))
);


--
-- Name: preparation_transition_contexts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.preparation_transition_contexts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    backend_pid integer NOT NULL,
    transaction_id bigint NOT NULL,
    context_kind character varying(16) NOT NULL,
    operation_type character varying(32) NOT NULL,
    organization_id uuid,
    branch_id uuid,
    outbox_event_id uuid,
    preparation_dispatch_id uuid,
    dispatch_attempt_id uuid,
    lease_token uuid,
    preparation_ticket_id uuid,
    preparation_item_id uuid,
    actor_id uuid,
    session_id uuid,
    correlation_id uuid,
    capability character varying(120),
    authority_kind character varying(32),
    role_assignment_reference uuid,
    employee_reference uuid,
    assurance_reference uuid,
    idempotency_key character varying(200),
    request_fingerprint character varying(64),
    before_state jsonb,
    source_snapshot_fingerprint character varying(64),
    ticket_existed_at_open boolean DEFAULT false NOT NULL,
    audit_event_id uuid,
    opened_at timestamp(6) without time zone NOT NULL,
    completed_at timestamp(6) without time zone,
    CONSTRAINT preparation_transition_contexts_kind_allowed CHECK (((context_kind)::text = ANY (ARRAY[('intake'::character varying)::text, ('execution'::character varying)::text]))),
    CONSTRAINT preparation_transition_contexts_shape CHECK (((((context_kind)::text = 'intake'::text) AND ((operation_type)::text = 'dispatch_accept'::text) AND (outbox_event_id IS NOT NULL) AND (preparation_dispatch_id IS NOT NULL) AND (dispatch_attempt_id IS NOT NULL) AND (lease_token IS NOT NULL) AND (actor_id IS NULL) AND (session_id IS NULL) AND (capability IS NULL) AND (idempotency_key IS NULL) AND (request_fingerprint IS NULL) AND (before_state IS NULL)) OR (((context_kind)::text = 'execution'::text) AND ((operation_type)::text = ANY (ARRAY[('item_start'::character varying)::text, ('item_complete'::character varying)::text, ('ticket_complete'::character varying)::text])) AND (organization_id IS NOT NULL) AND (branch_id IS NOT NULL) AND (preparation_ticket_id IS NOT NULL) AND (actor_id IS NOT NULL) AND (session_id IS NOT NULL) AND (correlation_id IS NOT NULL) AND ((capability)::text = 'pos.preparation.work.execute'::text) AND ((authority_kind)::text = ANY (ARRAY[('owner'::character varying)::text, ('branch_manager'::character varying)::text, ('staff'::character varying)::text])) AND (role_assignment_reference IS NOT NULL) AND (idempotency_key IS NOT NULL) AND ((request_fingerprint)::text ~ '^[0-9a-f]{64}$'::text) AND (jsonb_typeof(before_state) = 'object'::text) AND ((((operation_type)::text = 'ticket_complete'::text) AND (preparation_item_id IS NULL)) OR (((operation_type)::text = ANY (ARRAY[('item_start'::character varying)::text, ('item_complete'::character varying)::text])) AND (preparation_item_id IS NOT NULL)))))),
    CONSTRAINT preparation_transition_contexts_snapshot_fingerprint CHECK (((source_snapshot_fingerprint IS NULL) OR ((source_snapshot_fingerprint)::text ~ '^[0-9a-f]{64}$'::text)))
);


--
-- Name: product_variants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.product_variants (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    product_id uuid NOT NULL,
    code character varying(64) NOT NULL,
    name character varying(150) NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    lifecycle_status character varying(16) DEFAULT 'draft'::character varying NOT NULL,
    is_default boolean DEFAULT false NOT NULL,
    customer_visible boolean DEFAULT false NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT product_variants_code_canonical CHECK (((code)::text ~ '^[A-Z0-9_-]+$'::text)),
    CONSTRAINT product_variants_lifecycle_allowed CHECK (((lifecycle_status)::text = ANY (ARRAY[('draft'::character varying)::text, ('active'::character varying)::text, ('inactive'::character varying)::text, ('archived'::character varying)::text]))),
    CONSTRAINT product_variants_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT product_variants_name_nonblank CHECK ((length(translate((name)::text, (((((chr(32) || chr(9)) || chr(10)) || chr(13)) || chr(12)) || chr(11)), ''::text)) > 0)),
    CONSTRAINT product_variants_position_nonnegative CHECK (("position" >= 0))
);


--
-- Name: products; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.products (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    category_id uuid NOT NULL,
    code character varying(64) NOT NULL,
    name character varying(200) NOT NULL,
    description text,
    lifecycle_status character varying(16) NOT NULL,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT products_code_canonical CHECK (((code)::text ~ '^[A-Z0-9_-]+$'::text)),
    CONSTRAINT products_lifecycle_allowed CHECK (((lifecycle_status)::text = ANY (ARRAY[('draft'::character varying)::text, ('active'::character varying)::text, ('inactive'::character varying)::text, ('archived'::character varying)::text]))),
    CONSTRAINT products_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT products_name_nonblank CHECK ((length(translate((name)::text, (((((chr(32) || chr(9)) || chr(10)) || chr(13)) || chr(12)) || chr(11)), ''::text)) > 0))
);


--
-- Name: role_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.role_assignments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    organization_id uuid NOT NULL,
    brand_id uuid,
    branch_id uuid,
    role_code character varying(32) NOT NULL,
    effective_from timestamp(6) with time zone NOT NULL,
    effective_until timestamp(6) with time zone,
    owner_approval_reference uuid NOT NULL,
    approved_by_user_id uuid,
    terminated_at timestamp(6) with time zone,
    termination_approval_reference uuid,
    terminated_by_user_id uuid,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    approved_by_owner_membership_id uuid,
    terminated_by_owner_membership_id uuid,
    CONSTRAINT role_assignments_approval_reference_nonzero CHECK ((owner_approval_reference <> '00000000-0000-0000-0000-000000000000'::uuid)),
    CONSTRAINT role_assignments_effective_interval CHECK (((effective_until IS NULL) OR (effective_until > effective_from))),
    CONSTRAINT role_assignments_exactly_one_approver CHECK ((num_nonnulls(approved_by_user_id, approved_by_owner_membership_id) = 1)),
    CONSTRAINT role_assignments_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT role_assignments_no_self_approval CHECK (((approved_by_user_id IS NULL) OR (approved_by_user_id <> user_id))),
    CONSTRAINT role_assignments_role_code_allowed CHECK (((role_code)::text = ANY (ARRAY[('owner'::character varying)::text, ('branch_manager'::character varying)::text, ('staff'::character varying)::text]))),
    CONSTRAINT role_assignments_scope_matches_role CHECK (((((role_code)::text = 'owner'::text) AND (brand_id IS NULL) AND (branch_id IS NULL)) OR (((role_code)::text = ANY (ARRAY[('branch_manager'::character varying)::text, ('staff'::character varying)::text])) AND (brand_id IS NOT NULL) AND (branch_id IS NOT NULL)))),
    CONSTRAINT role_assignments_termination_actor_evidence CHECK ((((terminated_at IS NULL) = (termination_approval_reference IS NULL)) AND (((terminated_at IS NULL) AND (num_nonnulls(terminated_by_user_id, terminated_by_owner_membership_id) = 0)) OR ((terminated_at IS NOT NULL) AND (num_nonnulls(terminated_by_user_id, terminated_by_owner_membership_id) = 1))))),
    CONSTRAINT role_assignments_termination_after_start CHECK (((terminated_at IS NULL) OR (terminated_at >= effective_from))),
    CONSTRAINT role_assignments_termination_before_scheduled_end CHECK (((terminated_at IS NULL) OR (effective_until IS NULL) OR (terminated_at < effective_until))),
    CONSTRAINT role_assignments_termination_reference_nonzero CHECK (((termination_approval_reference IS NULL) OR (termination_approval_reference <> '00000000-0000-0000-0000-000000000000'::uuid)))
);


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: session_mfa_assurances; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.session_mfa_assurances (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    session_id uuid NOT NULL,
    user_id uuid NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid,
    action_code character varying(120) NOT NULL,
    factor_class character varying(32) NOT NULL,
    verified_at timestamp(6) with time zone NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    invalidated_at timestamp(6) with time zone,
    invalidation_reference uuid,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT session_mfa_assurances_action_code_format CHECK (((action_code)::text ~ '^[a-z][a-z0-9_.:-]{2,119}$'::text)),
    CONSTRAINT session_mfa_assurances_factor_class_allowed CHECK (((factor_class)::text = ANY (ARRAY[('totp'::character varying)::text, ('webauthn'::character varying)::text, ('hardware_key'::character varying)::text, ('recovery_dual_control'::character varying)::text, ('test'::character varying)::text]))),
    CONSTRAINT session_mfa_assurances_invalidation_after_verification CHECK (((invalidated_at IS NULL) OR (invalidated_at >= verified_at))),
    CONSTRAINT session_mfa_assurances_invalidation_pair CHECK (((invalidated_at IS NULL) = (invalidation_reference IS NULL))),
    CONSTRAINT session_mfa_assurances_positive_window CHECK ((expires_at > verified_at)),
    CONSTRAINT session_mfa_assurances_recorded_after_verification CHECK ((created_at >= verified_at))
);


--
-- Name: solid_queue_batch_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_batch_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    batch_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_batch_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_batch_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_batch_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_batch_executions_id_seq OWNED BY public.solid_queue_batch_executions.id;


--
-- Name: solid_queue_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_batches (
    id bigint NOT NULL,
    active_job_batch_id character varying,
    description character varying,
    on_finish text,
    on_success text,
    on_failure text,
    metadata text,
    total_jobs integer DEFAULT 0 NOT NULL,
    completed_jobs integer DEFAULT 0 NOT NULL,
    failed_jobs integer DEFAULT 0 NOT NULL,
    enqueued_at timestamp(6) with time zone,
    finished_at timestamp(6) with time zone,
    failed_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_batches_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_batches_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_batches_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_batches_id_seq OWNED BY public.solid_queue_batches.id;


--
-- Name: solid_queue_blocked_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_blocked_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    queue_name character varying NOT NULL,
    priority integer DEFAULT 0 NOT NULL,
    concurrency_key character varying NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_blocked_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_blocked_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_blocked_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_blocked_executions_id_seq OWNED BY public.solid_queue_blocked_executions.id;


--
-- Name: solid_queue_claimed_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_claimed_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    process_id bigint,
    created_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_claimed_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_claimed_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_claimed_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_claimed_executions_id_seq OWNED BY public.solid_queue_claimed_executions.id;


--
-- Name: solid_queue_failed_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_failed_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    error text,
    created_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_failed_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_failed_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_failed_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_failed_executions_id_seq OWNED BY public.solid_queue_failed_executions.id;


--
-- Name: solid_queue_jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_jobs (
    id bigint NOT NULL,
    queue_name character varying NOT NULL,
    class_name character varying NOT NULL,
    arguments text,
    priority integer DEFAULT 0 NOT NULL,
    active_job_id character varying,
    scheduled_at timestamp(6) with time zone,
    finished_at timestamp(6) with time zone,
    concurrency_key character varying,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    batch_id bigint
);


--
-- Name: solid_queue_jobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_jobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_jobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_jobs_id_seq OWNED BY public.solid_queue_jobs.id;


--
-- Name: solid_queue_pauses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_pauses (
    id bigint NOT NULL,
    queue_name character varying NOT NULL,
    created_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_pauses_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_pauses_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_pauses_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_pauses_id_seq OWNED BY public.solid_queue_pauses.id;


--
-- Name: solid_queue_processes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_processes (
    id bigint NOT NULL,
    kind character varying NOT NULL,
    last_heartbeat_at timestamp(6) with time zone NOT NULL,
    supervisor_id bigint,
    pid integer NOT NULL,
    hostname character varying,
    metadata text,
    created_at timestamp(6) with time zone NOT NULL,
    name character varying NOT NULL
);


--
-- Name: solid_queue_processes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_processes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_processes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_processes_id_seq OWNED BY public.solid_queue_processes.id;


--
-- Name: solid_queue_ready_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_ready_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    queue_name character varying NOT NULL,
    priority integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_ready_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_ready_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_ready_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_ready_executions_id_seq OWNED BY public.solid_queue_ready_executions.id;


--
-- Name: solid_queue_recurring_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_recurring_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    task_key character varying NOT NULL,
    run_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_recurring_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_recurring_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_recurring_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_recurring_executions_id_seq OWNED BY public.solid_queue_recurring_executions.id;


--
-- Name: solid_queue_recurring_tasks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_recurring_tasks (
    id bigint NOT NULL,
    key character varying NOT NULL,
    schedule character varying NOT NULL,
    command character varying(2048),
    class_name character varying,
    arguments text,
    queue_name character varying,
    priority integer DEFAULT 0,
    static boolean DEFAULT true NOT NULL,
    description text,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_recurring_tasks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_recurring_tasks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_recurring_tasks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_recurring_tasks_id_seq OWNED BY public.solid_queue_recurring_tasks.id;


--
-- Name: solid_queue_scheduled_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_scheduled_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    queue_name character varying NOT NULL,
    priority integer DEFAULT 0 NOT NULL,
    scheduled_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_scheduled_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_scheduled_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_scheduled_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_scheduled_executions_id_seq OWNED BY public.solid_queue_scheduled_executions.id;


--
-- Name: solid_queue_semaphores; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_semaphores (
    id bigint NOT NULL,
    key character varying NOT NULL,
    value integer DEFAULT 1 NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);


--
-- Name: solid_queue_semaphores_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_semaphores_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_semaphores_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_semaphores_id_seq OWNED BY public.solid_queue_semaphores.id;


--
-- Name: user_employee_links; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_employee_links (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    employee_id uuid NOT NULL,
    organization_id uuid NOT NULL,
    effective_from timestamp(6) with time zone NOT NULL,
    effective_until timestamp(6) with time zone,
    owner_approval_reference uuid NOT NULL,
    approved_by_user_id uuid,
    terminated_at timestamp(6) with time zone,
    termination_approval_reference uuid,
    terminated_by_user_id uuid,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    approved_by_owner_membership_id uuid,
    terminated_by_owner_membership_id uuid,
    CONSTRAINT user_employee_links_approval_reference_nonzero CHECK ((owner_approval_reference <> '00000000-0000-0000-0000-000000000000'::uuid)),
    CONSTRAINT user_employee_links_effective_interval CHECK (((effective_until IS NULL) OR (effective_until > effective_from))),
    CONSTRAINT user_employee_links_exactly_one_approver CHECK ((num_nonnulls(approved_by_user_id, approved_by_owner_membership_id) = 1)),
    CONSTRAINT user_employee_links_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT user_employee_links_no_self_approval CHECK (((approved_by_user_id IS NULL) OR (approved_by_user_id <> user_id))),
    CONSTRAINT user_employee_links_termination_actor_evidence CHECK ((((terminated_at IS NULL) = (termination_approval_reference IS NULL)) AND (((terminated_at IS NULL) AND (num_nonnulls(terminated_by_user_id, terminated_by_owner_membership_id) = 0)) OR ((terminated_at IS NOT NULL) AND (num_nonnulls(terminated_by_user_id, terminated_by_owner_membership_id) = 1))))),
    CONSTRAINT user_employee_links_termination_after_start CHECK (((terminated_at IS NULL) OR (terminated_at >= effective_from))),
    CONSTRAINT user_employee_links_termination_before_scheduled_end CHECK (((terminated_at IS NULL) OR (effective_until IS NULL) OR (terminated_at < effective_until))),
    CONSTRAINT user_employee_links_termination_reference_nonzero CHECK (((termination_approval_reference IS NULL) OR (termination_approval_reference <> '00000000-0000-0000-0000-000000000000'::uuid)))
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    organization_id uuid NOT NULL,
    username character varying(100) NOT NULL,
    email character varying(254),
    status character varying(24) DEFAULT 'invited'::character varying NOT NULL,
    encrypted_password character varying DEFAULT ''::character varying NOT NULL,
    reset_password_token character varying,
    reset_password_sent_at timestamp(6) with time zone,
    failed_attempts integer DEFAULT 0 NOT NULL,
    unlock_token character varying,
    locked_at timestamp(6) with time zone,
    lock_version integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT users_failed_attempts_nonnegative CHECK ((failed_attempts >= 0)),
    CONSTRAINT users_lock_version_nonnegative CHECK ((lock_version >= 0)),
    CONSTRAINT users_status_allowed CHECK (((status)::text = ANY (ARRAY[('invited'::character varying)::text, ('active'::character varying)::text, ('suspended'::character varying)::text, ('deactivated'::character varying)::text])))
);


--
-- Name: workforce_access_invitations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.workforce_access_invitations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    invited_by_membership_id uuid NOT NULL,
    role_code character varying(32) NOT NULL,
    email character varying(254) NOT NULL,
    username character varying(100) NOT NULL,
    token_digest character varying(64) NOT NULL,
    status character varying(24) DEFAULT 'pending'::character varying NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    accepted_at timestamp(6) with time zone,
    revoked_at timestamp(6) with time zone,
    created_user_id uuid,
    created_role_assignment_id uuid,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    issued_by_user_id uuid,
    invitation_delegation_id uuid,
    CONSTRAINT workforce_invitation_delegated_actor_pair CHECK (((issued_by_user_id IS NULL) = (invitation_delegation_id IS NULL))),
    CONSTRAINT workforce_invitations_role_allowed CHECK (((role_code)::text = ANY (ARRAY[('owner'::character varying)::text, ('branch_manager'::character varying)::text, ('staff'::character varying)::text]))),
    CONSTRAINT workforce_invitations_status_allowed CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('accepted'::character varying)::text, ('expired'::character varying)::text, ('revoked'::character varying)::text]))),
    CONSTRAINT workforce_invitations_token_digest_format CHECK (((token_digest)::text ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: workforce_invitation_delegations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.workforce_invitation_delegations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    brand_id uuid NOT NULL,
    organization_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    manager_user_id uuid NOT NULL,
    granted_by_membership_id uuid CONSTRAINT workforce_invitation_delegati_granted_by_membership_id_not_null NOT NULL,
    status character varying(24) DEFAULT 'active'::character varying NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    revoked_at timestamp(6) with time zone,
    revocation_reason character varying(160),
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT workforce_invitation_delegation_status CHECK (((status)::text = ANY (ARRAY[('active'::character varying)::text, ('revoked'::character varying)::text, ('expired'::character varying)::text])))
);


--
-- Name: solid_queue_batch_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batch_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_batch_executions_id_seq'::regclass);


--
-- Name: solid_queue_batches id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batches ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_batches_id_seq'::regclass);


--
-- Name: solid_queue_blocked_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_blocked_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_blocked_executions_id_seq'::regclass);


--
-- Name: solid_queue_claimed_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_claimed_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_claimed_executions_id_seq'::regclass);


--
-- Name: solid_queue_failed_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_failed_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_failed_executions_id_seq'::regclass);


--
-- Name: solid_queue_jobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_jobs ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_jobs_id_seq'::regclass);


--
-- Name: solid_queue_pauses id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_pauses ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_pauses_id_seq'::regclass);


--
-- Name: solid_queue_processes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_processes ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_processes_id_seq'::regclass);


--
-- Name: solid_queue_ready_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_ready_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_ready_executions_id_seq'::regclass);


--
-- Name: solid_queue_recurring_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_recurring_executions_id_seq'::regclass);


--
-- Name: solid_queue_recurring_tasks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_tasks ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_recurring_tasks_id_seq'::regclass);


--
-- Name: solid_queue_scheduled_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_scheduled_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_scheduled_executions_id_seq'::regclass);


--
-- Name: solid_queue_semaphores id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_semaphores ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_semaphores_id_seq'::regclass);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: audit_events audit_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events
    ADD CONSTRAINT audit_events_pkey PRIMARY KEY (id);


--
-- Name: authentication_sessions authentication_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.authentication_sessions
    ADD CONSTRAINT authentication_sessions_pkey PRIMARY KEY (id);


--
-- Name: bank_transfer_beneficiary_configurations bank_transfer_beneficiary_configurations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bank_transfer_beneficiary_configurations
    ADD CONSTRAINT bank_transfer_beneficiary_configurations_pkey PRIMARY KEY (id);


--
-- Name: branches branches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.branches
    ADD CONSTRAINT branches_pkey PRIMARY KEY (id);


--
-- Name: brand_owner_memberships brand_owner_memberships_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.brand_owner_memberships
    ADD CONSTRAINT brand_owner_memberships_pkey PRIMARY KEY (id);


--
-- Name: brands brands_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.brands
    ADD CONSTRAINT brands_pkey PRIMARY KEY (id);


--
-- Name: business_action_assurances business_action_assurances_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_action_assurances
    ADD CONSTRAINT business_action_assurances_pkey PRIMARY KEY (id);


--
-- Name: business_authentication_events business_authentication_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_authentication_events
    ADD CONSTRAINT business_authentication_events_pkey PRIMARY KEY (id);


--
-- Name: business_webauthn_accounts business_webauthn_accounts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_webauthn_accounts
    ADD CONSTRAINT business_webauthn_accounts_pkey PRIMARY KEY (user_id);


--
-- Name: business_webauthn_ceremonies business_webauthn_ceremonies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_webauthn_ceremonies
    ADD CONSTRAINT business_webauthn_ceremonies_pkey PRIMARY KEY (id);


--
-- Name: business_webauthn_credentials business_webauthn_credentials_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_webauthn_credentials
    ADD CONSTRAINT business_webauthn_credentials_pkey PRIMARY KEY (id);


--
-- Name: cash_counts cash_counts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_counts
    ADD CONSTRAINT cash_counts_pkey PRIMARY KEY (id);


--
-- Name: cash_discrepancies cash_discrepancies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discrepancies
    ADD CONSTRAINT cash_discrepancies_pkey PRIMARY KEY (id);


--
-- Name: cash_drawers cash_drawers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_drawers
    ADD CONSTRAINT cash_drawers_pkey PRIMARY KEY (id);


--
-- Name: cash_handovers cash_handovers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_handovers
    ADD CONSTRAINT cash_handovers_pkey PRIMARY KEY (id);


--
-- Name: cash_movement_authorizations cash_movement_authorizations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movement_authorizations
    ADD CONSTRAINT cash_movement_authorizations_pkey PRIMARY KEY (id);


--
-- Name: cash_movements cash_movements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT cash_movements_pkey PRIMARY KEY (id);


--
-- Name: cash_sessions cash_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_sessions
    ADD CONSTRAINT cash_sessions_pkey PRIMARY KEY (id);


--
-- Name: catalog_branch_assortments catalog_branch_assortments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_assortments
    ADD CONSTRAINT catalog_branch_assortments_pkey PRIMARY KEY (id);


--
-- Name: catalog_branch_availability_events catalog_branch_availability_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_availability_events
    ADD CONSTRAINT catalog_branch_availability_events_pkey PRIMARY KEY (id);


--
-- Name: catalog_branch_menus catalog_branch_menus_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_menus
    ADD CONSTRAINT catalog_branch_menus_pkey PRIMARY KEY (id);


--
-- Name: catalog_modifier_applications catalog_modifier_applications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_modifier_applications
    ADD CONSTRAINT catalog_modifier_applications_pkey PRIMARY KEY (id);


--
-- Name: catalog_modifier_groups catalog_modifier_groups_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_modifier_groups
    ADD CONSTRAINT catalog_modifier_groups_pkey PRIMARY KEY (id);


--
-- Name: catalog_modifier_options catalog_modifier_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_modifier_options
    ADD CONSTRAINT catalog_modifier_options_pkey PRIMARY KEY (id);


--
-- Name: catalog_price_versions catalog_price_versions_no_published_overlap; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_price_versions
    ADD CONSTRAINT catalog_price_versions_no_published_overlap EXCLUDE USING gist (branch_id WITH =, variant_id WITH =, tstzrange(effective_from, effective_until, '[)'::text) WITH &&) WHERE (((lifecycle_status)::text = 'published'::text)) DEFERRABLE;


--
-- Name: catalog_price_versions catalog_price_versions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_price_versions
    ADD CONSTRAINT catalog_price_versions_pkey PRIMARY KEY (id);


--
-- Name: catalog_runtime_mutation_contexts catalog_runtime_mutation_contexts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_runtime_mutation_contexts
    ADD CONSTRAINT catalog_runtime_mutation_contexts_pkey PRIMARY KEY (id);


--
-- Name: catalog_runtime_pending_audits catalog_runtime_pending_audits_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_runtime_pending_audits
    ADD CONSTRAINT catalog_runtime_pending_audits_pkey PRIMARY KEY (id);


--
-- Name: categories categories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_pkey PRIMARY KEY (id);


--
-- Name: daily_closing_reports daily_closing_reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_closing_reports
    ADD CONSTRAINT daily_closing_reports_pkey PRIMARY KEY (id);


--
-- Name: employee_branch_assignments employee_branch_assignments_no_overlapping_employee_branch; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_branch_assignments
    ADD CONSTRAINT employee_branch_assignments_no_overlapping_employee_branch EXCLUDE USING gist (organization_id WITH =, employee_id WITH =, branch_id WITH =, tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)'::text) WITH &&) WHERE ((superseded_by_assignment_id IS NULL)) DEFERRABLE INITIALLY DEFERRED;


--
-- Name: employee_branch_assignments employee_branch_assignments_no_overlapping_primary; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_branch_assignments
    ADD CONSTRAINT employee_branch_assignments_no_overlapping_primary EXCLUDE USING gist (organization_id WITH =, employee_id WITH =, tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)'::text) WITH &&) WHERE ((((assignment_kind)::text = 'primary'::text) AND (superseded_by_assignment_id IS NULL))) DEFERRABLE INITIALLY DEFERRED;


--
-- Name: employee_branch_assignments employee_branch_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_branch_assignments
    ADD CONSTRAINT employee_branch_assignments_pkey PRIMARY KEY (id);


--
-- Name: employees employees_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employees
    ADD CONSTRAINT employees_pkey PRIMARY KEY (id);


--
-- Name: operations_print_job_events operations_print_job_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_job_events
    ADD CONSTRAINT operations_print_job_events_pkey PRIMARY KEY (id);


--
-- Name: operations_print_jobs operations_print_jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_jobs
    ADD CONSTRAINT operations_print_jobs_pkey PRIMARY KEY (id);


--
-- Name: order_cancellation_cases order_cancellation_cases_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_cancellation_cases
    ADD CONSTRAINT order_cancellation_cases_pkey PRIMARY KEY (id);


--
-- Name: order_commercial_transition_attempts order_commercial_transition_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_commercial_transition_attempts
    ADD CONSTRAINT order_commercial_transition_attempts_pkey PRIMARY KEY (id);


--
-- Name: order_commercial_transition_contexts order_commercial_transition_contexts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_commercial_transition_contexts
    ADD CONSTRAINT order_commercial_transition_contexts_pkey PRIMARY KEY (id);


--
-- Name: order_item_ownerships order_item_ownerships_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_item_ownerships
    ADD CONSTRAINT order_item_ownerships_pkey PRIMARY KEY (order_item_id);


--
-- Name: order_items order_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT order_items_pkey PRIMARY KEY (id);


--
-- Name: order_operation_receipts order_operation_receipts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_operation_receipts
    ADD CONSTRAINT order_operation_receipts_pkey PRIMARY KEY (id);


--
-- Name: order_operational_case_events order_operational_case_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_operational_case_events
    ADD CONSTRAINT order_operational_case_events_pkey PRIMARY KEY (id);


--
-- Name: order_repricing_acceptances order_repricing_acceptances_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_repricing_acceptances
    ADD CONSTRAINT order_repricing_acceptances_pkey PRIMARY KEY (id);


--
-- Name: order_table_reference_changes order_table_reference_changes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_table_reference_changes
    ADD CONSTRAINT order_table_reference_changes_pkey PRIMARY KEY (id);


--
-- Name: orders orders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_pkey PRIMARY KEY (id);


--
-- Name: organization_audit_event_catalog organization_audit_event_catalog_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organization_audit_event_catalog
    ADD CONSTRAINT organization_audit_event_catalog_pkey PRIMARY KEY (producer_key, event_type, event_version);


--
-- Name: organization_audit_event_catalog organization_audit_event_catalog_registration_tuple_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organization_audit_event_catalog
    ADD CONSTRAINT organization_audit_event_catalog_registration_tuple_unique UNIQUE (registration_id, producer_key, event_type, event_version);


--
-- Name: organization_audit_event_catalog organization_audit_event_catalog_registration_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organization_audit_event_catalog
    ADD CONSTRAINT organization_audit_event_catalog_registration_unique UNIQUE (registration_id);


--
-- Name: organization_audit_events organization_audit_events_attempt_identity_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organization_audit_events
    ADD CONSTRAINT organization_audit_events_attempt_identity_unique UNIQUE (organization_id, producer_key, idempotency_key);


--
-- Name: organization_audit_events organization_audit_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organization_audit_events
    ADD CONSTRAINT organization_audit_events_pkey PRIMARY KEY (id);


--
-- Name: organizations organizations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT organizations_pkey PRIMARY KEY (id);


--
-- Name: outbox_events outbox_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.outbox_events
    ADD CONSTRAINT outbox_events_pkey PRIMARY KEY (id);


--
-- Name: owner_authentication_sessions owner_authentication_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_authentication_sessions
    ADD CONSTRAINT owner_authentication_sessions_pkey PRIMARY KEY (id);


--
-- Name: owner_governance_policies owner_governance_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_governance_policies
    ADD CONSTRAINT owner_governance_policies_pkey PRIMARY KEY (id);


--
-- Name: owner_identities owner_identities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_identities
    ADD CONSTRAINT owner_identities_pkey PRIMARY KEY (id);


--
-- Name: owner_invitations owner_invitations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_invitations
    ADD CONSTRAINT owner_invitations_pkey PRIMARY KEY (id);


--
-- Name: owner_membership_decisions owner_membership_decisions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_membership_decisions
    ADD CONSTRAINT owner_membership_decisions_pkey PRIMARY KEY (id);


--
-- Name: owner_membership_proposals owner_membership_proposals_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_membership_proposals
    ADD CONSTRAINT owner_membership_proposals_pkey PRIMARY KEY (id);


--
-- Name: owner_recovery_grants owner_recovery_grants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_recovery_grants
    ADD CONSTRAINT owner_recovery_grants_pkey PRIMARY KEY (id);


--
-- Name: owner_webauthn_ceremonies owner_webauthn_ceremonies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_webauthn_ceremonies
    ADD CONSTRAINT owner_webauthn_ceremonies_pkey PRIMARY KEY (id);


--
-- Name: owner_webauthn_credentials owner_webauthn_credentials_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_webauthn_credentials
    ADD CONSTRAINT owner_webauthn_credentials_pkey PRIMARY KEY (id);


--
-- Name: payment_attempts payment_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_attempts
    ADD CONSTRAINT payment_attempts_pkey PRIMARY KEY (id);


--
-- Name: payment_reconciliation_beneficiary_contexts payment_reconciliation_beneficiary_contexts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_beneficiary_contexts
    ADD CONSTRAINT payment_reconciliation_beneficiary_contexts_pkey PRIMARY KEY (payment_reconciliation_evidence_id);


--
-- Name: payment_reconciliation_cases payment_reconciliation_cases_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_cases
    ADD CONSTRAINT payment_reconciliation_cases_pkey PRIMARY KEY (id);


--
-- Name: payment_reconciliation_decisions payment_reconciliation_decisions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_decisions
    ADD CONSTRAINT payment_reconciliation_decisions_pkey PRIMARY KEY (id);


--
-- Name: payment_reconciliation_evidence payment_reconciliation_evidence_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_evidence
    ADD CONSTRAINT payment_reconciliation_evidence_pkey PRIMARY KEY (id);


--
-- Name: payment_refund_approvals payment_refund_approvals_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refund_approvals
    ADD CONSTRAINT payment_refund_approvals_pkey PRIMARY KEY (id);


--
-- Name: payment_refund_execution_attempts payment_refund_execution_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refund_execution_attempts
    ADD CONSTRAINT payment_refund_execution_attempts_pkey PRIMARY KEY (id);


--
-- Name: payment_refunds payment_refunds_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refunds
    ADD CONSTRAINT payment_refunds_pkey PRIMARY KEY (id);


--
-- Name: payment_review_cases payment_review_cases_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_review_cases
    ADD CONSTRAINT payment_review_cases_pkey PRIMARY KEY (id);


--
-- Name: payment_settlement_transition_contexts payment_settlement_transition_contexts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_settlement_transition_contexts
    ADD CONSTRAINT payment_settlement_transition_contexts_pkey PRIMARY KEY (id);


--
-- Name: payments payments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_pkey PRIMARY KEY (id);


--
-- Name: platform_administration_events platform_administration_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_administration_events
    ADD CONSTRAINT platform_administration_events_pkey PRIMARY KEY (id);


--
-- Name: platform_notification_delivery_attempts platform_notification_delivery_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_notification_delivery_attempts
    ADD CONSTRAINT platform_notification_delivery_attempts_pkey PRIMARY KEY (id);


--
-- Name: platform_notification_email_deliveries platform_notification_email_deliveries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_notification_email_deliveries
    ADD CONSTRAINT platform_notification_email_deliveries_pkey PRIMARY KEY (id);


--
-- Name: platform_notification_provider_events platform_notification_provider_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_notification_provider_events
    ADD CONSTRAINT platform_notification_provider_events_pkey PRIMARY KEY (id);


--
-- Name: platform_notification_suppressions platform_notification_suppressions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_notification_suppressions
    ADD CONSTRAINT platform_notification_suppressions_pkey PRIMARY KEY (id);


--
-- Name: platform_notifications platform_notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_notifications
    ADD CONSTRAINT platform_notifications_pkey PRIMARY KEY (id);


--
-- Name: platform_root_authentication_sessions platform_root_authentication_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_authentication_sessions
    ADD CONSTRAINT platform_root_authentication_sessions_pkey PRIMARY KEY (id);


--
-- Name: platform_root_identities platform_root_identities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_identities
    ADD CONSTRAINT platform_root_identities_pkey PRIMARY KEY (id);


--
-- Name: platform_root_recovery_approvals platform_root_recovery_approvals_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_recovery_approvals
    ADD CONSTRAINT platform_root_recovery_approvals_pkey PRIMARY KEY (id);


--
-- Name: platform_root_recovery_materials platform_root_recovery_materials_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_recovery_materials
    ADD CONSTRAINT platform_root_recovery_materials_pkey PRIMARY KEY (id);


--
-- Name: platform_root_recovery_requests platform_root_recovery_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_recovery_requests
    ADD CONSTRAINT platform_root_recovery_requests_pkey PRIMARY KEY (id);


--
-- Name: platform_root_step_up_assurances platform_root_step_up_assurances_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_step_up_assurances
    ADD CONSTRAINT platform_root_step_up_assurances_pkey PRIMARY KEY (id);


--
-- Name: platform_root_webauthn_ceremonies platform_root_webauthn_ceremonies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_webauthn_ceremonies
    ADD CONSTRAINT platform_root_webauthn_ceremonies_pkey PRIMARY KEY (id);


--
-- Name: platform_root_webauthn_credentials platform_root_webauthn_credentials_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_webauthn_credentials
    ADD CONSTRAINT platform_root_webauthn_credentials_pkey PRIMARY KEY (id);


--
-- Name: platform_support_access_grants platform_support_access_grants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_support_access_grants
    ADD CONSTRAINT platform_support_access_grants_pkey PRIMARY KEY (id);


--
-- Name: preparation_cancellation_consequences preparation_cancellation_consequences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_consequences
    ADD CONSTRAINT preparation_cancellation_consequences_pkey PRIMARY KEY (id);


--
-- Name: preparation_cancellation_fences preparation_cancellation_fences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_fences
    ADD CONSTRAINT preparation_cancellation_fences_pkey PRIMARY KEY (id);


--
-- Name: preparation_delivery_contexts preparation_delivery_contexts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_delivery_contexts
    ADD CONSTRAINT preparation_delivery_contexts_pkey PRIMARY KEY (id);


--
-- Name: preparation_dispatch_attempts preparation_dispatch_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_attempts
    ADD CONSTRAINT preparation_dispatch_attempts_pkey PRIMARY KEY (id);


--
-- Name: preparation_dispatch_failure_evidence preparation_dispatch_failure_evidence_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_failure_evidence
    ADD CONSTRAINT preparation_dispatch_failure_evidence_pkey PRIMARY KEY (id);


--
-- Name: preparation_dispatch_quarantines preparation_dispatch_quarantines_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_quarantines
    ADD CONSTRAINT preparation_dispatch_quarantines_pkey PRIMARY KEY (id);


--
-- Name: preparation_dispatches preparation_dispatches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatches
    ADD CONSTRAINT preparation_dispatches_pkey PRIMARY KEY (id);


--
-- Name: preparation_execution_receipts preparation_execution_receipts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_execution_receipts
    ADD CONSTRAINT preparation_execution_receipts_pkey PRIMARY KEY (id);


--
-- Name: preparation_dispatch_failure_evidence preparation_failure_evidence_attempt_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_failure_evidence
    ADD CONSTRAINT preparation_failure_evidence_attempt_unique UNIQUE (dispatch_attempt_id);


--
-- Name: preparation_dispatch_failure_evidence preparation_failure_evidence_reference_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_failure_evidence
    ADD CONSTRAINT preparation_failure_evidence_reference_unique UNIQUE (failure_reference);


--
-- Name: preparation_handoff_events preparation_handoff_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoff_events
    ADD CONSTRAINT preparation_handoff_events_pkey PRIMARY KEY (id);


--
-- Name: preparation_handoffs preparation_handoffs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoffs
    ADD CONSTRAINT preparation_handoffs_pkey PRIMARY KEY (id);


--
-- Name: preparation_items preparation_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_items
    ADD CONSTRAINT preparation_items_pkey PRIMARY KEY (id);


--
-- Name: preparation_remakes preparation_remakes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT preparation_remakes_pkey PRIMARY KEY (id);


--
-- Name: preparation_settlement_contexts preparation_settlement_contexts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_settlement_contexts
    ADD CONSTRAINT preparation_settlement_contexts_pkey PRIMARY KEY (id);


--
-- Name: preparation_tickets preparation_tickets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_tickets
    ADD CONSTRAINT preparation_tickets_pkey PRIMARY KEY (id);


--
-- Name: preparation_transition_contexts preparation_transition_contexts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_transition_contexts
    ADD CONSTRAINT preparation_transition_contexts_pkey PRIMARY KEY (id);


--
-- Name: product_variants product_variants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants
    ADD CONSTRAINT product_variants_pkey PRIMARY KEY (id);


--
-- Name: products products_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_pkey PRIMARY KEY (id);


--
-- Name: role_assignments role_assignments_no_overlapping_authority; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT role_assignments_no_overlapping_authority EXCLUDE USING gist (organization_id WITH =, user_id WITH =, COALESCE(branch_id, '00000000-0000-0000-0000-000000000000'::uuid) WITH =, tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)'::text) WITH &&) DEFERRABLE INITIALLY DEFERRED;


--
-- Name: role_assignments role_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT role_assignments_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: session_mfa_assurances session_mfa_assurances_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.session_mfa_assurances
    ADD CONSTRAINT session_mfa_assurances_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_batch_executions solid_queue_batch_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batch_executions
    ADD CONSTRAINT solid_queue_batch_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_batches solid_queue_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batches
    ADD CONSTRAINT solid_queue_batches_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_blocked_executions solid_queue_blocked_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_blocked_executions
    ADD CONSTRAINT solid_queue_blocked_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_claimed_executions solid_queue_claimed_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_claimed_executions
    ADD CONSTRAINT solid_queue_claimed_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_failed_executions solid_queue_failed_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_failed_executions
    ADD CONSTRAINT solid_queue_failed_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_jobs solid_queue_jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_jobs
    ADD CONSTRAINT solid_queue_jobs_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_pauses solid_queue_pauses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_pauses
    ADD CONSTRAINT solid_queue_pauses_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_processes solid_queue_processes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_processes
    ADD CONSTRAINT solid_queue_processes_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_ready_executions solid_queue_ready_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_ready_executions
    ADD CONSTRAINT solid_queue_ready_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_recurring_executions solid_queue_recurring_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_executions
    ADD CONSTRAINT solid_queue_recurring_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_recurring_tasks solid_queue_recurring_tasks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_tasks
    ADD CONSTRAINT solid_queue_recurring_tasks_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_scheduled_executions solid_queue_scheduled_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_scheduled_executions
    ADD CONSTRAINT solid_queue_scheduled_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_semaphores solid_queue_semaphores_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_semaphores
    ADD CONSTRAINT solid_queue_semaphores_pkey PRIMARY KEY (id);


--
-- Name: user_employee_links user_employee_links_no_overlapping_employee; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT user_employee_links_no_overlapping_employee EXCLUDE USING gist (organization_id WITH =, employee_id WITH =, tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)'::text) WITH &&) DEFERRABLE INITIALLY DEFERRED;


--
-- Name: user_employee_links user_employee_links_no_overlapping_user; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT user_employee_links_no_overlapping_user EXCLUDE USING gist (organization_id WITH =, user_id WITH =, tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)'::text) WITH &&) DEFERRABLE INITIALLY DEFERRED;


--
-- Name: user_employee_links user_employee_links_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT user_employee_links_pkey PRIMARY KEY (id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: workforce_access_invitations workforce_access_invitations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_access_invitations
    ADD CONSTRAINT workforce_access_invitations_pkey PRIMARY KEY (id);


--
-- Name: workforce_invitation_delegations workforce_invitation_delegations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_invitation_delegations
    ADD CONSTRAINT workforce_invitation_delegations_pkey PRIMARY KEY (id);


--
-- Name: idx_catalog_branch_assortments_effective; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_catalog_branch_assortments_effective ON public.catalog_branch_assortments USING btree (branch_id, included, available, "position", id);


--
-- Name: idx_catalog_modifier_options_group_status_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_catalog_modifier_options_group_status_position ON public.catalog_modifier_options USING btree (modifier_group_id, lifecycle_status, "position", id);


--
-- Name: idx_catalog_price_versions_resolution; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_catalog_price_versions_resolution ON public.catalog_price_versions USING btree (variant_id, branch_id, effective_from, id);


--
-- Name: idx_on_order_cancellation_case_id_7045c3bb34; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_order_cancellation_case_id_7045c3bb34 ON public.preparation_cancellation_consequences USING btree (order_cancellation_case_id);


--
-- Name: idx_on_order_cancellation_case_id_b2c3710b9a; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_order_cancellation_case_id_b2c3710b9a ON public.preparation_cancellation_fences USING btree (order_cancellation_case_id);


--
-- Name: idx_on_organization_id_f00f53a757; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_organization_id_f00f53a757 ON public.payment_reconciliation_beneficiary_contexts USING btree (organization_id);


--
-- Name: idx_on_preparation_item_id_e6e9dabd69; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_preparation_item_id_e6e9dabd69 ON public.preparation_cancellation_consequences USING btree (preparation_item_id);


--
-- Name: idx_on_preparation_ticket_id_87f786bec2; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_preparation_ticket_id_87f786bec2 ON public.preparation_cancellation_consequences USING btree (preparation_ticket_id);


--
-- Name: idx_on_subject_type_subject_id_occurred_at_92d4f006a6; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_subject_type_subject_id_occurred_at_92d4f006a6 ON public.audit_events USING btree (subject_type, subject_id, occurred_at);


--
-- Name: index_audit_events_on_branch_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_audit_events_on_branch_and_key ON public.audit_events USING btree (branch_id, idempotency_key);


--
-- Name: index_authentication_sessions_on_absolute_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_authentication_sessions_on_absolute_expires_at ON public.authentication_sessions USING btree (absolute_expires_at);


--
-- Name: index_authentication_sessions_on_idle_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_authentication_sessions_on_idle_expires_at ON public.authentication_sessions USING btree (idle_expires_at);


--
-- Name: index_authentication_sessions_on_user_and_revocation; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_authentication_sessions_on_user_and_revocation ON public.authentication_sessions USING btree (user_id, revoked_at);


--
-- Name: index_branches_on_brand_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_branches_on_brand_id ON public.branches USING btree (brand_id);


--
-- Name: index_brands_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_brands_on_organization_id ON public.brands USING btree (organization_id);


--
-- Name: index_cash_counts_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_counts_on_branch_id ON public.cash_counts USING btree (branch_id);


--
-- Name: index_cash_counts_on_cash_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_counts_on_cash_session_id ON public.cash_counts USING btree (cash_session_id);


--
-- Name: index_cash_counts_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_counts_on_organization_id ON public.cash_counts USING btree (organization_id);


--
-- Name: index_cash_discrepancies_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_discrepancies_on_branch_id ON public.cash_discrepancies USING btree (branch_id);


--
-- Name: index_cash_discrepancies_on_cash_count_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_discrepancies_on_cash_count_id ON public.cash_discrepancies USING btree (cash_count_id);


--
-- Name: index_cash_discrepancies_on_cash_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_discrepancies_on_cash_session_id ON public.cash_discrepancies USING btree (cash_session_id);


--
-- Name: index_cash_discrepancies_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_discrepancies_on_organization_id ON public.cash_discrepancies USING btree (organization_id);


--
-- Name: index_cash_drawers_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_drawers_on_branch_id ON public.cash_drawers USING btree (branch_id);


--
-- Name: index_cash_drawers_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_drawers_on_organization_id ON public.cash_drawers USING btree (organization_id);


--
-- Name: index_cash_handovers_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_handovers_on_branch_id ON public.cash_handovers USING btree (branch_id);


--
-- Name: index_cash_handovers_on_incoming_cash_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_handovers_on_incoming_cash_session_id ON public.cash_handovers USING btree (incoming_cash_session_id);


--
-- Name: index_cash_handovers_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_handovers_on_organization_id ON public.cash_handovers USING btree (organization_id);


--
-- Name: index_cash_handovers_on_outgoing_cash_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_handovers_on_outgoing_cash_session_id ON public.cash_handovers USING btree (outgoing_cash_session_id);


--
-- Name: index_cash_movement_authorizations_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_movement_authorizations_on_branch_id ON public.cash_movement_authorizations USING btree (branch_id);


--
-- Name: index_cash_movement_authorizations_on_cash_discrepancy_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_movement_authorizations_on_cash_discrepancy_id ON public.cash_movement_authorizations USING btree (cash_discrepancy_id);


--
-- Name: index_cash_movement_authorizations_on_cash_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_movement_authorizations_on_cash_session_id ON public.cash_movement_authorizations USING btree (cash_session_id);


--
-- Name: index_cash_movement_authorizations_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_movement_authorizations_on_organization_id ON public.cash_movement_authorizations USING btree (organization_id);


--
-- Name: index_cash_movements_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_movements_on_branch_id ON public.cash_movements USING btree (branch_id);


--
-- Name: index_cash_movements_on_cash_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_movements_on_cash_session_id ON public.cash_movements USING btree (cash_session_id);


--
-- Name: index_cash_movements_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_movements_on_organization_id ON public.cash_movements USING btree (organization_id);


--
-- Name: index_cash_sessions_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_sessions_on_branch_id ON public.cash_sessions USING btree (branch_id);


--
-- Name: index_cash_sessions_on_cash_drawer_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_sessions_on_cash_drawer_id ON public.cash_sessions USING btree (cash_drawer_id);


--
-- Name: index_cash_sessions_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_sessions_on_organization_id ON public.cash_sessions USING btree (organization_id);


--
-- Name: index_cash_sessions_on_previous_cash_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_cash_sessions_on_previous_cash_session_id ON public.cash_sessions USING btree (previous_cash_session_id);


--
-- Name: index_catalog_branch_availability_events_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_catalog_branch_availability_events_on_branch_id ON public.catalog_branch_availability_events USING btree (branch_id);


--
-- Name: index_catalog_branch_availability_events_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_catalog_branch_availability_events_on_organization_id ON public.catalog_branch_availability_events USING btree (organization_id);


--
-- Name: index_categories_on_brand_status_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_categories_on_brand_status_position ON public.categories USING btree (brand_id, lifecycle_status, "position", id);


--
-- Name: index_daily_closing_reports_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_daily_closing_reports_on_branch_id ON public.daily_closing_reports USING btree (branch_id);


--
-- Name: index_daily_closing_reports_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_daily_closing_reports_on_organization_id ON public.daily_closing_reports USING btree (organization_id);


--
-- Name: index_daily_closing_reports_on_supersedes_report_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_daily_closing_reports_on_supersedes_report_id ON public.daily_closing_reports USING btree (supersedes_report_id);


--
-- Name: index_dispatch_attempts_on_dispatch_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_dispatch_attempts_on_dispatch_and_key ON public.preparation_dispatch_attempts USING btree (preparation_dispatch_id, idempotency_key);


--
-- Name: index_dispatch_attempts_on_dispatch_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_dispatch_attempts_on_dispatch_and_number ON public.preparation_dispatch_attempts USING btree (preparation_dispatch_id, attempt_number);


--
-- Name: index_employees_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_employees_on_organization_id ON public.employees USING btree (organization_id);


--
-- Name: index_operations_print_job_events_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_operations_print_job_events_on_branch_id ON public.operations_print_job_events USING btree (branch_id);


--
-- Name: index_operations_print_job_events_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_operations_print_job_events_on_organization_id ON public.operations_print_job_events USING btree (organization_id);


--
-- Name: index_operations_print_jobs_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_operations_print_jobs_on_branch_id ON public.operations_print_jobs USING btree (branch_id);


--
-- Name: index_operations_print_jobs_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_operations_print_jobs_on_organization_id ON public.operations_print_jobs USING btree (organization_id);


--
-- Name: index_operations_print_jobs_on_original_print_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_operations_print_jobs_on_original_print_job_id ON public.operations_print_jobs USING btree (original_print_job_id);


--
-- Name: index_order_cancellation_cases_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_cancellation_cases_on_branch_id ON public.order_cancellation_cases USING btree (branch_id);


--
-- Name: index_order_cancellation_cases_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_cancellation_cases_on_order_id ON public.order_cancellation_cases USING btree (order_id);


--
-- Name: index_order_cancellation_cases_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_cancellation_cases_on_organization_id ON public.order_cancellation_cases USING btree (organization_id);


--
-- Name: index_order_items_on_order_sequence; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_items_on_order_sequence ON public.order_items USING btree (order_id, created_at, id);


--
-- Name: index_order_operation_receipts_on_semantic_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_order_operation_receipts_on_semantic_key ON public.order_operation_receipts USING btree (order_id, operation_type, idempotency_key);


--
-- Name: index_order_operational_case_events_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_operational_case_events_on_branch_id ON public.order_operational_case_events USING btree (branch_id);


--
-- Name: index_order_operational_case_events_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_operational_case_events_on_organization_id ON public.order_operational_case_events USING btree (organization_id);


--
-- Name: index_order_table_reference_changes_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_table_reference_changes_on_branch_id ON public.order_table_reference_changes USING btree (branch_id);


--
-- Name: index_order_table_reference_changes_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_table_reference_changes_on_order_id ON public.order_table_reference_changes USING btree (order_id);


--
-- Name: index_order_table_reference_changes_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_table_reference_changes_on_organization_id ON public.order_table_reference_changes USING btree (organization_id);


--
-- Name: index_orders_on_branch_and_creation_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_orders_on_branch_and_creation_key ON public.orders USING btree (branch_id, creation_idempotency_key);


--
-- Name: index_orders_on_branch_and_hold_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_orders_on_branch_and_hold_key ON public.orders USING btree (branch_id, hold_idempotency_key) WHERE (hold_idempotency_key IS NOT NULL);


--
-- Name: index_orders_on_branch_id_and_order_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_orders_on_branch_id_and_order_number ON public.orders USING btree (branch_id, order_number);


--
-- Name: index_orders_on_id_and_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_orders_on_id_and_branch_id ON public.orders USING btree (id, branch_id);


--
-- Name: index_orders_on_status_and_payment_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_orders_on_status_and_payment_expires_at ON public.orders USING btree (status, payment_expires_at);


--
-- Name: index_organization_audit_events_on_organization_recorded; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_organization_audit_events_on_organization_recorded ON public.organization_audit_events USING btree (organization_id, recorded_at DESC, id DESC);


--
-- Name: index_outbox_events_on_event_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_outbox_events_on_event_key ON public.outbox_events USING btree (event_key);


--
-- Name: index_outbox_events_on_status_and_available_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_outbox_events_on_status_and_available_at ON public.outbox_events USING btree (status, available_at);


--
-- Name: index_owner_webauthn_ceremonies_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_owner_webauthn_ceremonies_on_expires_at ON public.owner_webauthn_ceremonies USING btree (expires_at);


--
-- Name: index_payment_attempts_on_id_and_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payment_attempts_on_id_and_payment_id ON public.payment_attempts USING btree (id, payment_id);


--
-- Name: index_payment_attempts_on_payment_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payment_attempts_on_payment_and_key ON public.payment_attempts USING btree (payment_id, idempotency_key);


--
-- Name: index_payment_attempts_on_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_attempts_on_payment_id ON public.payment_attempts USING btree (payment_id);


--
-- Name: index_payment_attempts_on_payment_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_attempts_on_payment_id_and_status ON public.payment_attempts USING btree (payment_id, status);


--
-- Name: index_payment_reconciliation_beneficiary_contexts_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_reconciliation_beneficiary_contexts_on_branch_id ON public.payment_reconciliation_beneficiary_contexts USING btree (branch_id);


--
-- Name: index_payment_reconciliation_cases_on_evidence_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payment_reconciliation_cases_on_evidence_id ON public.payment_reconciliation_cases USING btree (evidence_id);


--
-- Name: index_payment_reconciliation_cases_on_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_reconciliation_cases_on_payment_id ON public.payment_reconciliation_cases USING btree (payment_id);


--
-- Name: index_payment_reconciliation_decisions_on_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_reconciliation_decisions_on_payment_id ON public.payment_reconciliation_decisions USING btree (payment_id);


--
-- Name: index_payment_reconciliation_evidence_on_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_reconciliation_evidence_on_payment_id ON public.payment_reconciliation_evidence USING btree (payment_id);


--
-- Name: index_payment_refund_approvals_on_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_refund_approvals_on_payment_id ON public.payment_refund_approvals USING btree (payment_id);


--
-- Name: index_payment_refund_approvals_on_payment_refund_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payment_refund_approvals_on_payment_refund_id ON public.payment_refund_approvals USING btree (payment_refund_id);


--
-- Name: index_payment_refund_execution_attempts_on_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_refund_execution_attempts_on_payment_id ON public.payment_refund_execution_attempts USING btree (payment_id);


--
-- Name: index_payment_refunds_on_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_refunds_on_payment_id ON public.payment_refunds USING btree (payment_id);


--
-- Name: index_payment_review_cases_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_review_cases_on_order_id ON public.payment_review_cases USING btree (order_id);


--
-- Name: index_payment_review_cases_on_payment_attempt_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payment_review_cases_on_payment_attempt_id ON public.payment_review_cases USING btree (payment_attempt_id);


--
-- Name: index_payment_review_cases_on_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_review_cases_on_payment_id ON public.payment_review_cases USING btree (payment_id);


--
-- Name: index_payment_review_cases_on_status_and_opened_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_review_cases_on_status_and_opened_at ON public.payment_review_cases USING btree (status, opened_at);


--
-- Name: index_payments_on_id_and_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payments_on_id_and_order_id ON public.payments USING btree (id, order_id);


--
-- Name: index_payments_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payments_on_order_id ON public.payments USING btree (order_id);


--
-- Name: index_platform_administration_events_on_correlation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_platform_administration_events_on_correlation_id ON public.platform_administration_events USING btree (correlation_id);


--
-- Name: index_platform_root_webauthn_ceremonies_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_platform_root_webauthn_ceremonies_on_expires_at ON public.platform_root_webauthn_ceremonies USING btree (expires_at);


--
-- Name: index_preparation_cancellation_consequences_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_cancellation_consequences_on_branch_id ON public.preparation_cancellation_consequences USING btree (branch_id);


--
-- Name: index_preparation_cancellation_consequences_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_cancellation_consequences_on_order_id ON public.preparation_cancellation_consequences USING btree (order_id);


--
-- Name: index_preparation_cancellation_consequences_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_cancellation_consequences_on_organization_id ON public.preparation_cancellation_consequences USING btree (organization_id);


--
-- Name: index_preparation_cancellation_fences_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_cancellation_fences_on_branch_id ON public.preparation_cancellation_fences USING btree (branch_id);


--
-- Name: index_preparation_cancellation_fences_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_cancellation_fences_on_order_id ON public.preparation_cancellation_fences USING btree (order_id);


--
-- Name: index_preparation_cancellation_fences_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_cancellation_fences_on_organization_id ON public.preparation_cancellation_fences USING btree (organization_id);


--
-- Name: index_preparation_delivery_contexts_on_backend_transaction; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_delivery_contexts_on_backend_transaction ON public.preparation_delivery_contexts USING btree (backend_pid, transaction_id);


--
-- Name: index_preparation_dispatch_attempts_on_lease_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_dispatch_attempts_on_lease_token ON public.preparation_dispatch_attempts USING btree (lease_token) WHERE (lease_token IS NOT NULL);


--
-- Name: index_preparation_dispatch_attempts_on_outbox_event; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_dispatch_attempts_on_outbox_event ON public.preparation_dispatch_attempts USING btree (outbox_event_id);


--
-- Name: index_preparation_dispatch_attempts_on_preparation_dispatch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_dispatch_attempts_on_preparation_dispatch_id ON public.preparation_dispatch_attempts USING btree (preparation_dispatch_id);


--
-- Name: index_preparation_dispatch_quarantines_on_outbox_event; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_dispatch_quarantines_on_outbox_event ON public.preparation_dispatch_quarantines USING btree (outbox_event_id);


--
-- Name: index_preparation_dispatch_quarantines_on_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_dispatch_quarantines_on_time ON public.preparation_dispatch_quarantines USING btree (quarantined_at, outbox_event_id);


--
-- Name: index_preparation_dispatches_on_branch_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_dispatches_on_branch_and_key ON public.preparation_dispatches USING btree (branch_id, idempotency_key);


--
-- Name: index_preparation_dispatches_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_dispatches_on_order_id ON public.preparation_dispatches USING btree (order_id);


--
-- Name: index_preparation_dispatches_on_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_dispatches_on_payment_id ON public.preparation_dispatches USING btree (payment_id);


--
-- Name: index_preparation_dispatches_on_status_and_requested_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_dispatches_on_status_and_requested_at ON public.preparation_dispatches USING btree (status, requested_at);


--
-- Name: index_preparation_execution_receipts_on_item; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_execution_receipts_on_item ON public.preparation_execution_receipts USING btree (preparation_item_id);


--
-- Name: index_preparation_execution_receipts_on_semantic_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_execution_receipts_on_semantic_key ON public.preparation_execution_receipts USING btree (preparation_ticket_id, operation_type, idempotency_key);


--
-- Name: index_preparation_failure_evidence_on_event; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_failure_evidence_on_event ON public.preparation_dispatch_failure_evidence USING btree (outbox_event_id, decided_at);


--
-- Name: index_preparation_handoff_events_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_handoff_events_on_branch_id ON public.preparation_handoff_events USING btree (branch_id);


--
-- Name: index_preparation_handoff_events_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_handoff_events_on_organization_id ON public.preparation_handoff_events USING btree (organization_id);


--
-- Name: index_preparation_handoffs_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_handoffs_on_branch_id ON public.preparation_handoffs USING btree (branch_id);


--
-- Name: index_preparation_handoffs_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_handoffs_on_order_id ON public.preparation_handoffs USING btree (order_id);


--
-- Name: index_preparation_handoffs_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_handoffs_on_organization_id ON public.preparation_handoffs USING btree (organization_id);


--
-- Name: index_preparation_handoffs_on_preparation_ticket_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_handoffs_on_preparation_ticket_id ON public.preparation_handoffs USING btree (preparation_ticket_id);


--
-- Name: index_preparation_items_on_source_order_item; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_items_on_source_order_item ON public.preparation_items USING btree (source_order_item_id);


--
-- Name: index_preparation_items_on_ticket_and_source_item; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_items_on_ticket_and_source_item ON public.preparation_items USING btree (preparation_ticket_id, source_order_item_id);


--
-- Name: index_preparation_items_on_ticket_queue; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_items_on_ticket_queue ON public.preparation_items USING btree (preparation_ticket_id, status, created_at, id);


--
-- Name: index_preparation_remakes_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_remakes_on_branch_id ON public.preparation_remakes USING btree (branch_id);


--
-- Name: index_preparation_remakes_on_order_cancellation_case_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_remakes_on_order_cancellation_case_id ON public.preparation_remakes USING btree (order_cancellation_case_id);


--
-- Name: index_preparation_remakes_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_remakes_on_order_id ON public.preparation_remakes USING btree (order_id);


--
-- Name: index_preparation_remakes_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_remakes_on_organization_id ON public.preparation_remakes USING btree (organization_id);


--
-- Name: index_preparation_remakes_on_original_preparation_item_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_remakes_on_original_preparation_item_id ON public.preparation_remakes USING btree (original_preparation_item_id);


--
-- Name: index_preparation_tickets_on_branch_created_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_tickets_on_branch_created_id ON public.preparation_tickets USING btree (branch_id, created_at, id);


--
-- Name: index_preparation_tickets_on_branch_queue; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_tickets_on_branch_queue ON public.preparation_tickets USING btree (branch_id, status, accepted_at, id);


--
-- Name: index_preparation_tickets_on_branch_status_created_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_preparation_tickets_on_branch_status_created_id ON public.preparation_tickets USING btree (branch_id, status, created_at, id);


--
-- Name: index_preparation_tickets_on_dispatch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_tickets_on_dispatch_id ON public.preparation_tickets USING btree (preparation_dispatch_id);


--
-- Name: index_preparation_tickets_on_identity_scope; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_tickets_on_identity_scope ON public.preparation_tickets USING btree (id, order_id);


--
-- Name: index_preparation_transition_contexts_on_backend_transaction; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_preparation_transition_contexts_on_backend_transaction ON public.preparation_transition_contexts USING btree (backend_pid, transaction_id);


--
-- Name: index_product_variants_on_product_status_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_product_variants_on_product_status_id ON public.product_variants USING btree (product_id, lifecycle_status, id);


--
-- Name: index_products_on_category_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_products_on_category_status ON public.products USING btree (category_id, lifecycle_status, id);


--
-- Name: index_session_mfa_assurances_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_session_mfa_assurances_on_expires_at ON public.session_mfa_assurances USING btree (expires_at);


--
-- Name: index_solid_queue_batch_executions_on_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_batch_executions_on_batch_id ON public.solid_queue_batch_executions USING btree (batch_id);


--
-- Name: index_solid_queue_batch_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_batch_executions_on_job_id ON public.solid_queue_batch_executions USING btree (job_id);


--
-- Name: index_solid_queue_batches_on_active_job_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_batches_on_active_job_batch_id ON public.solid_queue_batches USING btree (active_job_batch_id);


--
-- Name: index_solid_queue_batches_on_finished_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_batches_on_finished_at ON public.solid_queue_batches USING btree (finished_at);


--
-- Name: index_solid_queue_blocked_executions_for_maintenance; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_blocked_executions_for_maintenance ON public.solid_queue_blocked_executions USING btree (expires_at, concurrency_key);


--
-- Name: index_solid_queue_blocked_executions_for_release; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_blocked_executions_for_release ON public.solid_queue_blocked_executions USING btree (concurrency_key, priority, job_id);


--
-- Name: index_solid_queue_blocked_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_blocked_executions_on_job_id ON public.solid_queue_blocked_executions USING btree (job_id);


--
-- Name: index_solid_queue_claimed_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_claimed_executions_on_job_id ON public.solid_queue_claimed_executions USING btree (job_id);


--
-- Name: index_solid_queue_claimed_executions_on_process_id_and_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_claimed_executions_on_process_id_and_job_id ON public.solid_queue_claimed_executions USING btree (process_id, job_id);


--
-- Name: index_solid_queue_dispatch_all; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_dispatch_all ON public.solid_queue_scheduled_executions USING btree (scheduled_at, priority, job_id);


--
-- Name: index_solid_queue_failed_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_failed_executions_on_job_id ON public.solid_queue_failed_executions USING btree (job_id);


--
-- Name: index_solid_queue_jobs_for_alerting; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_for_alerting ON public.solid_queue_jobs USING btree (scheduled_at, finished_at);


--
-- Name: index_solid_queue_jobs_for_filtering; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_for_filtering ON public.solid_queue_jobs USING btree (queue_name, finished_at);


--
-- Name: index_solid_queue_jobs_on_active_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_on_active_job_id ON public.solid_queue_jobs USING btree (active_job_id);


--
-- Name: index_solid_queue_jobs_on_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_on_batch_id ON public.solid_queue_jobs USING btree (batch_id);


--
-- Name: index_solid_queue_jobs_on_class_name; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_on_class_name ON public.solid_queue_jobs USING btree (class_name);


--
-- Name: index_solid_queue_jobs_on_finished_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_on_finished_at ON public.solid_queue_jobs USING btree (finished_at);


--
-- Name: index_solid_queue_pauses_on_queue_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_pauses_on_queue_name ON public.solid_queue_pauses USING btree (queue_name);


--
-- Name: index_solid_queue_poll_all; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_poll_all ON public.solid_queue_ready_executions USING btree (priority, job_id);


--
-- Name: index_solid_queue_poll_by_queue; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_poll_by_queue ON public.solid_queue_ready_executions USING btree (queue_name, priority, job_id);


--
-- Name: index_solid_queue_processes_on_last_heartbeat_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_processes_on_last_heartbeat_at ON public.solid_queue_processes USING btree (last_heartbeat_at);


--
-- Name: index_solid_queue_processes_on_name_and_supervisor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_processes_on_name_and_supervisor_id ON public.solid_queue_processes USING btree (name, supervisor_id);


--
-- Name: index_solid_queue_processes_on_supervisor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_processes_on_supervisor_id ON public.solid_queue_processes USING btree (supervisor_id);


--
-- Name: index_solid_queue_ready_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_ready_executions_on_job_id ON public.solid_queue_ready_executions USING btree (job_id);


--
-- Name: index_solid_queue_recurring_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_recurring_executions_on_job_id ON public.solid_queue_recurring_executions USING btree (job_id);


--
-- Name: index_solid_queue_recurring_executions_on_task_key_and_run_at; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_recurring_executions_on_task_key_and_run_at ON public.solid_queue_recurring_executions USING btree (task_key, run_at);


--
-- Name: index_solid_queue_recurring_tasks_on_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_recurring_tasks_on_key ON public.solid_queue_recurring_tasks USING btree (key);


--
-- Name: index_solid_queue_recurring_tasks_on_static; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_recurring_tasks_on_static ON public.solid_queue_recurring_tasks USING btree (static);


--
-- Name: index_solid_queue_scheduled_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_scheduled_executions_on_job_id ON public.solid_queue_scheduled_executions USING btree (job_id);


--
-- Name: index_solid_queue_semaphores_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_semaphores_on_expires_at ON public.solid_queue_semaphores USING btree (expires_at);


--
-- Name: index_solid_queue_semaphores_on_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_semaphores_on_key ON public.solid_queue_semaphores USING btree (key);


--
-- Name: index_solid_queue_semaphores_on_key_and_value; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_semaphores_on_key_and_value ON public.solid_queue_semaphores USING btree (key, value);


--
-- Name: index_users_on_organization_and_normalized_username; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_organization_and_normalized_username ON public.users USING btree (organization_id, lower((username)::text));


--
-- Name: index_users_on_reset_password_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_reset_password_token ON public.users USING btree (reset_password_token);


--
-- Name: index_users_on_unlock_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_unlock_token ON public.users USING btree (unlock_token);


--
-- Name: ix_branches_organization; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_branches_organization ON public.branches USING btree (organization_id);


--
-- Name: ix_brand_owner_memberships_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_brand_owner_memberships_status ON public.brand_owner_memberships USING btree (brand_id, status);


--
-- Name: ix_business_action_assurances_lookup; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_business_action_assurances_lookup ON public.business_action_assurances USING btree (session_id, action_code, branch_id, expires_at);


--
-- Name: ix_business_authentication_events_timeline; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_business_authentication_events_timeline ON public.business_authentication_events USING btree (organization_id, occurred_at);


--
-- Name: ix_business_webauthn_ceremonies_lookup; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_business_webauthn_ceremonies_lookup ON public.business_webauthn_ceremonies USING btree (user_id, session_id, purpose, expires_at);


--
-- Name: ix_business_webauthn_credentials_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_business_webauthn_credentials_active ON public.business_webauthn_credentials USING btree (user_id, revoked_at);


--
-- Name: ix_cash_movements_session_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_cash_movements_session_time ON public.cash_movements USING btree (cash_session_id, occurred_at, id);


--
-- Name: ix_cash_sessions_branch_day_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_cash_sessions_branch_day_status ON public.cash_sessions USING btree (branch_id, operating_day, status);


--
-- Name: ix_catalog_branch_availability_events_variant; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_catalog_branch_availability_events_variant ON public.catalog_branch_availability_events USING btree (branch_id, catalog_variant_id, occurred_at);


--
-- Name: ix_daily_closing_reports_day_kind; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_daily_closing_reports_day_kind ON public.daily_closing_reports USING btree (branch_id, operating_day, report_kind);


--
-- Name: ix_employee_branch_assignments_branch_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_employee_branch_assignments_branch_time ON public.employee_branch_assignments USING btree (organization_id, branch_id, effective_from);


--
-- Name: ix_employee_branch_assignments_scope_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_employee_branch_assignments_scope_time ON public.employee_branch_assignments USING btree (organization_id, employee_id, branch_id, effective_from);


--
-- Name: ix_operations_print_jobs_source; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_operations_print_jobs_source ON public.operations_print_jobs USING btree (branch_id, source_kind, source_id, requested_at);


--
-- Name: ix_organizations_brand; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_organizations_brand ON public.organizations USING btree (brand_id);


--
-- Name: ix_owner_credentials_recovery_grant; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_owner_credentials_recovery_grant ON public.owner_webauthn_credentials USING btree (owner_recovery_grant_id);


--
-- Name: ix_owner_governance_review_due; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_owner_governance_review_due ON public.owner_membership_proposals USING btree (review_expires_at) WHERE ((status)::text = 'under_review'::text);


--
-- Name: ix_owner_governance_scheduled; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_owner_governance_scheduled ON public.owner_membership_proposals USING btree (execution_due_at) WHERE ((status)::text = 'scheduled'::text);


--
-- Name: ix_owner_invitations_membership; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_owner_invitations_membership ON public.owner_invitations USING btree (brand_id, owner_identity_id, status);


--
-- Name: ix_owner_membership_proposals_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_owner_membership_proposals_status ON public.owner_membership_proposals USING btree (brand_id, status);


--
-- Name: ix_owner_sessions_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_owner_sessions_active ON public.owner_authentication_sessions USING btree (owner_identity_id, revoked_at);


--
-- Name: ix_owner_step_up_command_assurance; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_owner_step_up_command_assurance ON public.owner_webauthn_ceremonies USING btree (session_id, action_code, target_id, command_intent_digest) WHERE (((purpose)::text = 'step_up'::text) AND ((outcome)::text = 'succeeded'::text) AND (assurance_consumed_at IS NULL));


--
-- Name: ix_payment_reconciliation_cases_queue; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_payment_reconciliation_cases_queue ON public.payment_reconciliation_cases USING btree (branch_id, status, opened_at);


--
-- Name: ix_payment_reconciliation_external_reference; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_payment_reconciliation_external_reference ON public.payment_reconciliation_evidence USING btree (organization_id, external_reference_digest);


--
-- Name: ix_payment_refunds_payment_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_payment_refunds_payment_status ON public.payment_refunds USING btree (payment_id, status, requested_at);


--
-- Name: ix_platform_administration_events_action; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_administration_events_action ON public.platform_administration_events USING btree (action, occurred_at);


--
-- Name: ix_platform_administration_events_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_administration_events_time ON public.platform_administration_events USING btree (occurred_at, id);


--
-- Name: ix_platform_notification_email_due; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_notification_email_due ON public.platform_notification_email_deliveries USING btree (status, available_at, id);


--
-- Name: ix_platform_notification_email_provider_message; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_notification_email_provider_message ON public.platform_notification_email_deliveries USING btree (provider_message_id) WHERE (provider_message_id IS NOT NULL);


--
-- Name: ix_platform_notification_provider_message_event; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_notification_provider_message_event ON public.platform_notification_provider_events USING btree (provider_message_id, occurred_at);


--
-- Name: ix_platform_notifications_inbox; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_notifications_inbox ON public.platform_notifications USING btree (recipient_kind, recipient_reference, occurred_at DESC, id DESC);


--
-- Name: ix_platform_notifications_unread; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_notifications_unread ON public.platform_notifications USING btree (recipient_kind, recipient_reference, occurred_at) WHERE (read_at IS NULL);


--
-- Name: ix_platform_root_assurance_lookup; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_root_assurance_lookup ON public.platform_root_step_up_assurances USING btree (session_id, action_code, target_id, expires_at);


--
-- Name: ix_platform_root_credentials_recovery_request; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_root_credentials_recovery_request ON public.platform_root_webauthn_credentials USING btree (recovery_request_id);


--
-- Name: ix_platform_root_sessions_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_root_sessions_active ON public.platform_root_authentication_sessions USING btree (platform_root_identity_id, revoked_at);


--
-- Name: ix_platform_support_access_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_platform_support_access_status ON public.platform_support_access_grants USING btree (brand_id, status, expires_at);


--
-- Name: ix_role_assignments_branch_effective; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_role_assignments_branch_effective ON public.role_assignments USING btree (organization_id, branch_id, effective_from);


--
-- Name: ix_role_assignments_user_effective; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_role_assignments_user_effective ON public.role_assignments USING btree (organization_id, user_id, effective_from);


--
-- Name: ix_session_mfa_assurances_lookup; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_session_mfa_assurances_lookup ON public.session_mfa_assurances USING btree (session_id, action_code, branch_id, verified_at);


--
-- Name: ix_user_employee_links_employee_effective; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_user_employee_links_employee_effective ON public.user_employee_links USING btree (organization_id, employee_id, effective_from);


--
-- Name: ix_user_employee_links_user_effective; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_user_employee_links_user_effective ON public.user_employee_links USING btree (organization_id, user_id, effective_from);


--
-- Name: ix_workforce_invitations_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_workforce_invitations_status ON public.workforce_access_invitations USING btree (organization_id, status);


--
-- Name: uq_authentication_sessions_id_user; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_authentication_sessions_id_user ON public.authentication_sessions USING btree (id, user_id);


--
-- Name: uq_bank_beneficiaries_active_branch; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_bank_beneficiaries_active_branch ON public.bank_transfer_beneficiary_configurations USING btree (branch_id) WHERE ((status)::text = 'active'::text);


--
-- Name: uq_bank_beneficiaries_branch_version; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_bank_beneficiaries_branch_version ON public.bank_transfer_beneficiary_configurations USING btree (branch_id, version);


--
-- Name: uq_bank_beneficiaries_configuration_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_bank_beneficiaries_configuration_digest ON public.bank_transfer_beneficiary_configurations USING btree (configuration_digest);


--
-- Name: uq_branches_id_brand; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_branches_id_brand ON public.branches USING btree (id, brand_id);


--
-- Name: INDEX uq_branches_id_brand; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON INDEX public.uq_branches_id_brand IS 'POS-2A-B2:20261128121000:MIGRATION_OWNED';


--
-- Name: uq_branches_id_organization_brand; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_branches_id_organization_brand ON public.branches USING btree (id, organization_id, brand_id);


--
-- Name: uq_brand_owner_current_membership; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_brand_owner_current_membership ON public.brand_owner_memberships USING btree (brand_id, owner_identity_id) WHERE ((status)::text = ANY (ARRAY[('invited'::character varying)::text, ('active'::character varying)::text, ('suspended'::character varying)::text]));


--
-- Name: uq_brand_owner_membership_generation; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_brand_owner_membership_generation ON public.brand_owner_memberships USING btree (brand_id, owner_identity_id, generation);


--
-- Name: uq_brands_id_organization; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_brands_id_organization ON public.brands USING btree (id, organization_id);


--
-- Name: INDEX uq_brands_id_organization; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON INDEX public.uq_brands_id_organization IS 'POS-2A-B2:20261128121000:MIGRATION_OWNED';


--
-- Name: uq_brands_normalized_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_brands_normalized_slug ON public.brands USING btree (lower((slug)::text));


--
-- Name: uq_business_action_assurances_ceremony; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_business_action_assurances_ceremony ON public.business_action_assurances USING btree (ceremony_id);


--
-- Name: uq_business_webauthn_accounts_handle; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_business_webauthn_accounts_handle ON public.business_webauthn_accounts USING btree (user_handle);


--
-- Name: uq_business_webauthn_credentials_external_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_business_webauthn_credentials_external_id ON public.business_webauthn_credentials USING btree (credential_id);


--
-- Name: uq_cash_counts_branch_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_counts_branch_request ON public.cash_counts USING btree (branch_id, count_type, idempotency_key);


--
-- Name: uq_cash_counts_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_counts_request ON public.cash_counts USING btree (cash_session_id, count_type, idempotency_key);


--
-- Name: uq_cash_discrepancies_branch_disposition; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_discrepancies_branch_disposition ON public.cash_discrepancies USING btree (branch_id, disposition_idempotency_key) WHERE (disposition_idempotency_key IS NOT NULL);


--
-- Name: uq_cash_discrepancies_disposition_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_discrepancies_disposition_request ON public.cash_discrepancies USING btree (cash_session_id, disposition_idempotency_key) WHERE (disposition_idempotency_key IS NOT NULL);


--
-- Name: uq_cash_discrepancies_one_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_discrepancies_one_open ON public.cash_discrepancies USING btree (cash_session_id) WHERE ((status)::text = 'open'::text);


--
-- Name: uq_cash_drawers_branch; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_drawers_branch ON public.cash_drawers USING btree (branch_id);


--
-- Name: uq_cash_drawers_id_branch; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_drawers_id_branch ON public.cash_drawers USING btree (id, branch_id);


--
-- Name: uq_cash_handovers_acceptance_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_handovers_acceptance_request ON public.cash_handovers USING btree (branch_id, acceptance_idempotency_key) WHERE (acceptance_idempotency_key IS NOT NULL);


--
-- Name: uq_cash_handovers_branch_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_handovers_branch_request ON public.cash_handovers USING btree (branch_id, request_idempotency_key);


--
-- Name: uq_cash_handovers_incoming_session; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_handovers_incoming_session ON public.cash_handovers USING btree (incoming_cash_session_id) WHERE (incoming_cash_session_id IS NOT NULL);


--
-- Name: uq_cash_handovers_one_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_handovers_one_pending ON public.cash_handovers USING btree (outgoing_cash_session_id) WHERE ((status)::text = 'pending'::text);


--
-- Name: uq_cash_handovers_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_handovers_request ON public.cash_handovers USING btree (outgoing_cash_session_id, request_idempotency_key);


--
-- Name: uq_cash_movement_authorizations_approval; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_movement_authorizations_approval ON public.cash_movement_authorizations USING btree (branch_id, approval_idempotency_key);


--
-- Name: uq_cash_movement_authorizations_branch_execution; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_movement_authorizations_branch_execution ON public.cash_movement_authorizations USING btree (branch_id, execution_idempotency_key) WHERE (execution_idempotency_key IS NOT NULL);


--
-- Name: uq_cash_movement_authorizations_execution; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_movement_authorizations_execution ON public.cash_movement_authorizations USING btree (id, execution_idempotency_key) WHERE (execution_idempotency_key IS NOT NULL);


--
-- Name: uq_cash_movements_source; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_movements_source ON public.cash_movements USING btree (source_type, source_id);


--
-- Name: uq_cash_sessions_close_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_sessions_close_request ON public.cash_sessions USING btree (branch_id, close_idempotency_key) WHERE (close_idempotency_key IS NOT NULL);


--
-- Name: uq_cash_sessions_drawer_day_sequence; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_sessions_drawer_day_sequence ON public.cash_sessions USING btree (cash_drawer_id, operating_day, sequence);


--
-- Name: uq_cash_sessions_one_active_per_drawer; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_sessions_one_active_per_drawer ON public.cash_sessions USING btree (cash_drawer_id) WHERE ((status)::text = ANY (ARRAY[('open'::character varying)::text, ('counting'::character varying)::text, ('discrepancy_review'::character varying)::text, ('handover_pending'::character varying)::text]));


--
-- Name: uq_cash_sessions_open_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_cash_sessions_open_request ON public.cash_sessions USING btree (branch_id, open_idempotency_key);


--
-- Name: uq_catalog_branch_assortments_branch_variant; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_branch_assortments_branch_variant ON public.catalog_branch_assortments USING btree (branch_id, variant_id);


--
-- Name: uq_catalog_branch_availability_event_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_branch_availability_event_request ON public.catalog_branch_availability_events USING btree (branch_id, idempotency_key);


--
-- Name: uq_catalog_branch_menus_branch; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_branch_menus_branch ON public.catalog_branch_menus USING btree (branch_id);


--
-- Name: uq_catalog_modifier_applications_scope; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_modifier_applications_scope ON public.catalog_modifier_applications USING btree (modifier_group_id, product_id, variant_id) NULLS NOT DISTINCT;


--
-- Name: uq_catalog_modifier_groups_brand_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_modifier_groups_brand_code ON public.catalog_modifier_groups USING btree (brand_id, code);


--
-- Name: uq_catalog_modifier_groups_id_brand; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_modifier_groups_id_brand ON public.catalog_modifier_groups USING btree (id, brand_id);


--
-- Name: uq_catalog_modifier_options_brand_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_modifier_options_brand_code ON public.catalog_modifier_options USING btree (brand_id, code);


--
-- Name: uq_catalog_price_versions_actor_creation_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_price_versions_actor_creation_request ON public.catalog_price_versions USING btree (organization_id, created_by_actor_id, creation_request_id);


--
-- Name: uq_catalog_runtime_mutation_transaction; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_runtime_mutation_transaction ON public.catalog_runtime_mutation_contexts USING btree (backend_pid, transaction_id);


--
-- Name: uq_catalog_runtime_pending_audit_context; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_runtime_pending_audit_context ON public.catalog_runtime_pending_audits USING btree (context_id);


--
-- Name: uq_catalog_runtime_pending_audit_event; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_catalog_runtime_pending_audit_event ON public.catalog_runtime_pending_audits USING btree (event_id) WHERE (event_id IS NOT NULL);


--
-- Name: uq_categories_brand_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_categories_brand_code ON public.categories USING btree (brand_id, code);


--
-- Name: uq_categories_id_brand; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_categories_id_brand ON public.categories USING btree (id, brand_id);


--
-- Name: uq_daily_closing_reports_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_daily_closing_reports_request ON public.daily_closing_reports USING btree (branch_id, idempotency_key);


--
-- Name: uq_daily_closing_reports_revision; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_daily_closing_reports_revision ON public.daily_closing_reports USING btree (branch_id, operating_day, revision);


--
-- Name: uq_employee_branch_assignments_id_organization_employee; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_employee_branch_assignments_id_organization_employee ON public.employee_branch_assignments USING btree (id, organization_id, employee_id);


--
-- Name: uq_employee_branch_assignments_owner_approval; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_employee_branch_assignments_owner_approval ON public.employee_branch_assignments USING btree (owner_approval_reference);


--
-- Name: uq_employee_branch_assignments_successor_target; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_employee_branch_assignments_successor_target ON public.employee_branch_assignments USING btree (superseded_by_assignment_id) WHERE (superseded_by_assignment_id IS NOT NULL);


--
-- Name: uq_employee_branch_assignments_termination_approval; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_employee_branch_assignments_termination_approval ON public.employee_branch_assignments USING btree (termination_approval_reference) WHERE (termination_approval_reference IS NOT NULL);


--
-- Name: uq_employees_id_organization; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_employees_id_organization ON public.employees USING btree (id, organization_id);


--
-- Name: INDEX uq_employees_id_organization; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON INDEX public.uq_employees_id_organization IS 'POS-2A-B2:20261128121000:MIGRATION_OWNED';


--
-- Name: uq_operations_print_job_events_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_operations_print_job_events_request ON public.operations_print_job_events USING btree (branch_id, event_type, idempotency_key);


--
-- Name: uq_operations_print_jobs_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_operations_print_jobs_request ON public.operations_print_jobs USING btree (branch_id, request_idempotency_key);


--
-- Name: uq_order_cancellation_cases_active; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_cancellation_cases_active ON public.order_cancellation_cases USING btree (order_id) WHERE ((status)::text = ANY (ARRAY[('awaiting_owner'::character varying)::text, ('executed'::character varying)::text]));


--
-- Name: uq_order_cancellation_cases_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_cancellation_cases_request ON public.order_cancellation_cases USING btree (branch_id, request_idempotency_key);


--
-- Name: uq_order_commercial_transition_context_item; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_commercial_transition_context_item ON public.order_commercial_transition_attempts USING btree (context_id, order_item_id);


--
-- Name: uq_order_commercial_transition_item_sequence; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_commercial_transition_item_sequence ON public.order_commercial_transition_attempts USING btree (order_item_id, acceptance_sequence);


--
-- Name: uq_order_commercial_transition_transaction; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_commercial_transition_transaction ON public.order_commercial_transition_contexts USING btree (backend_pid, transaction_id);


--
-- Name: uq_order_operational_case_events_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_operational_case_events_request ON public.order_operational_case_events USING btree (order_cancellation_case_id, event_type, idempotency_key);


--
-- Name: uq_order_repricing_acceptances_audit_transition; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_repricing_acceptances_audit_transition ON public.order_repricing_acceptances USING btree (audit_event_id, transition_id);


--
-- Name: uq_order_repricing_acceptances_item_sequence; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_repricing_acceptances_item_sequence ON public.order_repricing_acceptances USING btree (order_item_id, acceptance_sequence);


--
-- Name: uq_order_repricing_acceptances_operation_item; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_repricing_acceptances_operation_item ON public.order_repricing_acceptances USING btree (order_id, idempotency_key, order_item_id);


--
-- Name: uq_order_repricing_acceptances_transition; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_repricing_acceptances_transition ON public.order_repricing_acceptances USING btree (transition_id);


--
-- Name: uq_order_table_reference_change_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_order_table_reference_change_request ON public.order_table_reference_changes USING btree (branch_id, idempotency_key);


--
-- Name: uq_organizations_id_brand; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_organizations_id_brand ON public.organizations USING btree (id, brand_id);


--
-- Name: uq_owner_governance_active_target; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_governance_active_target ON public.owner_membership_proposals USING btree (brand_id, target_owner_identity_id) WHERE ((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('awaiting_root'::character varying)::text, ('scheduled'::character varying)::text, ('under_review'::character varying)::text]));


--
-- Name: uq_owner_governance_current_approved; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_governance_current_approved ON public.owner_governance_policies USING btree (status) WHERE ((status)::text = 'approved'::text);


--
-- Name: uq_owner_governance_policy_version; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_governance_policy_version ON public.owner_governance_policies USING btree (version);


--
-- Name: uq_owner_identities_normalized_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_identities_normalized_email ON public.owner_identities USING btree (lower((email)::text));


--
-- Name: uq_owner_identities_webauthn_handle; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_identities_webauthn_handle ON public.owner_identities USING btree (webauthn_user_handle);


--
-- Name: uq_owner_invitations_token_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_invitations_token_digest ON public.owner_invitations USING btree (token_digest);


--
-- Name: uq_owner_membership_decision_actor; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_membership_decision_actor ON public.owner_membership_decisions USING btree (proposal_id, decider_type, decider_id);


--
-- Name: uq_owner_membership_proposals_correlation; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_membership_proposals_correlation ON public.owner_membership_proposals USING btree (correlation_id);


--
-- Name: uq_owner_recovery_grant_proposal; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_recovery_grant_proposal ON public.owner_recovery_grants USING btree (membership_proposal_id);


--
-- Name: uq_owner_recovery_grant_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_recovery_grant_token ON public.owner_recovery_grants USING btree (token_digest);


--
-- Name: uq_owner_webauthn_credential; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_owner_webauthn_credential ON public.owner_webauthn_credentials USING btree (credential_id);


--
-- Name: uq_payment_reconciliation_case_payment; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_reconciliation_case_payment ON public.payment_reconciliation_cases USING btree (id, payment_id);


--
-- Name: uq_payment_reconciliation_decision_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_reconciliation_decision_request ON public.payment_reconciliation_decisions USING btree (payment_reconciliation_case_id, idempotency_key);


--
-- Name: uq_payment_reconciliation_decision_sequence; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_reconciliation_decision_sequence ON public.payment_reconciliation_decisions USING btree (payment_reconciliation_case_id, decision_sequence);


--
-- Name: uq_payment_reconciliation_evidence_payment; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_reconciliation_evidence_payment ON public.payment_reconciliation_evidence USING btree (id, payment_id);


--
-- Name: uq_payment_reconciliation_evidence_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_reconciliation_evidence_request ON public.payment_reconciliation_evidence USING btree (organization_id, branch_id, idempotency_key);


--
-- Name: uq_payment_refund_approval_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_refund_approval_request ON public.payment_refund_approvals USING btree (payment_refund_id, idempotency_key);


--
-- Name: uq_payment_refund_execution_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_refund_execution_request ON public.payment_refund_execution_attempts USING btree (payment_refund_id, idempotency_key);


--
-- Name: uq_payment_refund_execution_sequence; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_refund_execution_sequence ON public.payment_refund_execution_attempts USING btree (payment_refund_id, attempt_sequence);


--
-- Name: uq_payment_refund_payment; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_refund_payment ON public.payment_refunds USING btree (id, payment_id);


--
-- Name: uq_payment_refund_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_refund_request ON public.payment_refunds USING btree (organization_id, branch_id, request_idempotency_key);


--
-- Name: uq_payment_settlement_transition_attempt; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_settlement_transition_attempt ON public.payment_settlement_transition_contexts USING btree (payment_attempt_id);


--
-- Name: uq_payment_settlement_transition_current; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_payment_settlement_transition_current ON public.payment_settlement_transition_contexts USING btree (backend_pid, transaction_id, payment_id);


--
-- Name: uq_platform_notification_active_suppression; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_notification_active_suppression ON public.platform_notification_suppressions USING btree (recipient_address_digest) WHERE (cleared_at IS NULL);


--
-- Name: uq_platform_notification_delivery_attempt; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_notification_delivery_attempt ON public.platform_notification_delivery_attempts USING btree (platform_notification_email_delivery_id, attempt_number);


--
-- Name: uq_platform_notification_email_delivery; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_notification_email_delivery ON public.platform_notification_email_deliveries USING btree (platform_notification_id);


--
-- Name: uq_platform_notification_email_idempotency; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_notification_email_idempotency ON public.platform_notification_email_deliveries USING btree (idempotency_key);


--
-- Name: uq_platform_notification_provider_event; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_notification_provider_event ON public.platform_notification_provider_events USING btree (provider, provider_event_id);


--
-- Name: uq_platform_notifications_source_recipient; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_notifications_source_recipient ON public.platform_notifications USING btree (source_event_key, recipient_kind, recipient_reference);


--
-- Name: uq_platform_root_recovery_code_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_root_recovery_code_digest ON public.platform_root_recovery_materials USING btree (code_digest);


--
-- Name: uq_platform_root_recovery_custodian; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_root_recovery_custodian ON public.platform_root_recovery_approvals USING btree (recovery_request_id, custodian_label);


--
-- Name: uq_platform_root_recovery_request_identity; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_root_recovery_request_identity ON public.platform_root_recovery_requests USING btree (id, platform_root_identity_id);


--
-- Name: uq_platform_root_singleton; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_root_singleton ON public.platform_root_identities USING btree (singleton_key);


--
-- Name: uq_platform_root_webauthn_credential; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_root_webauthn_credential ON public.platform_root_webauthn_credentials USING btree (credential_id);


--
-- Name: uq_platform_root_webauthn_handle; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_platform_root_webauthn_handle ON public.platform_root_identities USING btree (webauthn_user_handle);


--
-- Name: uq_preparation_cancellation_consequences_item; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_cancellation_consequences_item ON public.preparation_cancellation_consequences USING btree (order_cancellation_case_id, preparation_item_id);


--
-- Name: uq_preparation_cancellation_fences_case; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_cancellation_fences_case ON public.preparation_cancellation_fences USING btree (order_cancellation_case_id);


--
-- Name: uq_preparation_cancellation_fences_order; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_cancellation_fences_order ON public.preparation_cancellation_fences USING btree (order_id);


--
-- Name: uq_preparation_handoff_events_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_handoff_events_request ON public.preparation_handoff_events USING btree (branch_id, event_type, idempotency_key);


--
-- Name: uq_preparation_handoffs_handoff_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_handoffs_handoff_request ON public.preparation_handoffs USING btree (branch_id, handoff_idempotency_key) WHERE (handoff_idempotency_key IS NOT NULL);


--
-- Name: uq_preparation_handoffs_ready_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_handoffs_ready_request ON public.preparation_handoffs USING btree (branch_id, ready_idempotency_key);


--
-- Name: uq_preparation_handoffs_ticket; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_handoffs_ticket ON public.preparation_handoffs USING btree (preparation_ticket_id);


--
-- Name: uq_preparation_remakes_active_item; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_remakes_active_item ON public.preparation_remakes USING btree (order_cancellation_case_id, original_preparation_item_id) WHERE ((status)::text = ANY (ARRAY[('requested'::character varying)::text, ('approved'::character varying)::text, ('queued'::character varying)::text]));


--
-- Name: uq_preparation_remakes_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_remakes_request ON public.preparation_remakes USING btree (branch_id, request_idempotency_key);


--
-- Name: uq_preparation_settlement_contexts_backend_transaction; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_settlement_contexts_backend_transaction ON public.preparation_settlement_contexts USING btree (backend_pid, transaction_id, payment_id);


--
-- Name: uq_preparation_settlement_contexts_payment; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_preparation_settlement_contexts_payment ON public.preparation_settlement_contexts USING btree (payment_id);


--
-- Name: uq_product_variants_brand_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_product_variants_brand_code ON public.product_variants USING btree (brand_id, code);


--
-- Name: uq_product_variants_id_brand; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_product_variants_id_brand ON public.product_variants USING btree (id, brand_id);


--
-- Name: uq_product_variants_id_product_brand; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_product_variants_id_product_brand ON public.product_variants USING btree (id, product_id, brand_id);


--
-- Name: uq_product_variants_one_default; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_product_variants_one_default ON public.product_variants USING btree (product_id) WHERE is_default;


--
-- Name: uq_products_brand_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_products_brand_code ON public.products USING btree (brand_id, code);


--
-- Name: uq_products_id_brand; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_products_id_brand ON public.products USING btree (id, brand_id);


--
-- Name: uq_role_assignments_owner_approval; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_role_assignments_owner_approval ON public.role_assignments USING btree (owner_approval_reference);


--
-- Name: uq_user_employee_links_owner_approval; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_user_employee_links_owner_approval ON public.user_employee_links USING btree (owner_approval_reference);


--
-- Name: uq_users_id_organization; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_users_id_organization ON public.users USING btree (id, organization_id);


--
-- Name: uq_workforce_active_manager_delegation; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_workforce_active_manager_delegation ON public.workforce_invitation_delegations USING btree (manager_user_id, branch_id) WHERE ((status)::text = 'active'::text);


--
-- Name: uq_workforce_invitations_token_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_workforce_invitations_token_digest ON public.workforce_access_invitations USING btree (token_digest);


--
-- Name: uq_workforce_owner_invitation_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_workforce_owner_invitation_pending ON public.workforce_access_invitations USING btree (brand_id, lower((email)::text)) WHERE (((role_code)::text = 'owner'::text) AND ((status)::text = 'pending'::text));


--
-- Name: audit_events audit_events_append_only; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_events_append_only BEFORE DELETE OR UPDATE ON public.audit_events FOR EACH ROW EXECUTE FUNCTION public.prevent_audit_event_mutation();


--
-- Name: audit_events audit_events_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_events_reject_truncate BEFORE TRUNCATE ON public.audit_events FOR EACH STATEMENT EXECUTE FUNCTION public.prevent_audit_event_mutation();


--
-- Name: bank_transfer_beneficiary_configurations bank_beneficiary_configurations_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER bank_beneficiary_configurations_protect_history BEFORE DELETE OR UPDATE ON public.bank_transfer_beneficiary_configurations FOR EACH ROW EXECUTE FUNCTION public.payments_protect_bank_beneficiary_history();


--
-- Name: bank_transfer_beneficiary_configurations bank_beneficiary_configurations_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER bank_beneficiary_configurations_reject_truncate BEFORE TRUNCATE ON public.bank_transfer_beneficiary_configurations FOR EACH STATEMENT EXECUTE FUNCTION public.payments_protect_bank_beneficiary_history();


--
-- Name: brand_owner_memberships brand_owner_memberships_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER brand_owner_memberships_protect_history BEFORE DELETE OR UPDATE ON public.brand_owner_memberships FOR EACH ROW EXECUTE FUNCTION public.platform_protect_brand_owner_membership();


--
-- Name: brand_owner_memberships brand_owner_memberships_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER brand_owner_memberships_reject_truncate BEFORE TRUNCATE ON public.brand_owner_memberships FOR EACH STATEMENT EXECUTE FUNCTION public.platform_protect_immutable_history();


--
-- Name: brands brands_validate_compatibility_anchor; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER brands_validate_compatibility_anchor AFTER INSERT OR UPDATE OF organization_id ON public.brands DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.platform_validate_brand_anchor();


--
-- Name: business_action_assurances business_action_assurances_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER business_action_assurances_protect_history BEFORE DELETE OR UPDATE ON public.business_action_assurances FOR EACH ROW EXECUTE FUNCTION public.identity_protect_business_authentication_history();


--
-- Name: business_action_assurances business_action_assurances_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER business_action_assurances_reject_truncate BEFORE TRUNCATE ON public.business_action_assurances FOR EACH STATEMENT EXECUTE FUNCTION public.identity_protect_business_authentication_history();


--
-- Name: business_authentication_events business_authentication_events_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER business_authentication_events_protect_history BEFORE DELETE OR UPDATE ON public.business_authentication_events FOR EACH ROW EXECUTE FUNCTION public.identity_protect_business_authentication_history();


--
-- Name: business_authentication_events business_authentication_events_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER business_authentication_events_reject_truncate BEFORE TRUNCATE ON public.business_authentication_events FOR EACH STATEMENT EXECUTE FUNCTION public.identity_protect_business_authentication_history();


--
-- Name: cash_counts cash_counts_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER cash_counts_immutable BEFORE DELETE OR UPDATE ON public.cash_counts FOR EACH ROW EXECUTE FUNCTION public.protect_cash_immutable_history();


--
-- Name: cash_discrepancies cash_discrepancies_reject_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER cash_discrepancies_reject_delete BEFORE DELETE ON public.cash_discrepancies FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();


--
-- Name: cash_drawers cash_drawers_reject_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER cash_drawers_reject_delete BEFORE DELETE ON public.cash_drawers FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();


--
-- Name: cash_handovers cash_handovers_reject_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER cash_handovers_reject_delete BEFORE DELETE ON public.cash_handovers FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();


--
-- Name: cash_movement_authorizations cash_movement_authorizations_reject_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER cash_movement_authorizations_reject_delete BEFORE DELETE ON public.cash_movement_authorizations FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();


--
-- Name: cash_movements cash_movements_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER cash_movements_immutable BEFORE DELETE OR UPDATE ON public.cash_movements FOR EACH ROW EXECUTE FUNCTION public.protect_cash_immutable_history();


--
-- Name: cash_movements cash_refund_custody_required; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER cash_refund_custody_required BEFORE INSERT ON public.cash_movements FOR EACH ROW EXECUTE FUNCTION public.enforce_cash_refund_custody();


--
-- Name: cash_sessions cash_sessions_reject_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER cash_sessions_reject_delete BEFORE DELETE ON public.cash_sessions FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();


--
-- Name: catalog_branch_assortments catalog_branch_assortments_purge_forbidden; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_branch_assortments_purge_forbidden BEFORE DELETE ON public.catalog_branch_assortments FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_commercial_purge();


--
-- Name: catalog_branch_availability_events catalog_branch_availability_events_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_branch_availability_events_immutable BEFORE DELETE OR UPDATE ON public.catalog_branch_availability_events FOR EACH ROW EXECUTE FUNCTION public.protect_stage_c_history();


--
-- Name: catalog_branch_menus catalog_branch_menus_purge_forbidden; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_branch_menus_purge_forbidden BEFORE DELETE ON public.catalog_branch_menus FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_commercial_purge();


--
-- Name: categories catalog_categories_product_final_state; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER catalog_categories_product_final_state AFTER INSERT OR UPDATE ON public.categories DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.catalog_validate_active_product_category();


--
-- Name: catalog_modifier_applications catalog_modifier_applications_purge_forbidden; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_modifier_applications_purge_forbidden BEFORE DELETE ON public.catalog_modifier_applications FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_commercial_purge();


--
-- Name: catalog_modifier_groups catalog_modifier_groups_purge_forbidden; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_modifier_groups_purge_forbidden BEFORE DELETE ON public.catalog_modifier_groups FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_commercial_purge();


--
-- Name: catalog_modifier_options catalog_modifier_options_purge_forbidden; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_modifier_options_purge_forbidden BEFORE DELETE ON public.catalog_modifier_options FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_commercial_purge();


--
-- Name: catalog_price_versions catalog_price_versions_creation_integrity; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_price_versions_creation_integrity BEFORE INSERT ON public.catalog_price_versions FOR EACH ROW EXECUTE FUNCTION public.catalog_validate_price_creation_integrity();


--
-- Name: catalog_price_versions catalog_price_versions_history_protected; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_price_versions_history_protected BEFORE UPDATE ON public.catalog_price_versions FOR EACH ROW EXECUTE FUNCTION public.catalog_protect_price_version_history();


--
-- Name: catalog_price_versions catalog_price_versions_purge_forbidden; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_price_versions_purge_forbidden BEFORE DELETE ON public.catalog_price_versions FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_commercial_purge();


--
-- Name: product_variants catalog_product_variants_default_final_state; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER catalog_product_variants_default_final_state AFTER INSERT OR DELETE OR UPDATE ON public.product_variants DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.catalog_validate_active_product_default();


--
-- Name: products catalog_products_category_final_state; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER catalog_products_category_final_state AFTER INSERT OR UPDATE ON public.products DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.catalog_validate_active_product_category();


--
-- Name: products catalog_products_default_final_state; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER catalog_products_default_final_state AFTER INSERT OR UPDATE ON public.products DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.catalog_validate_active_product_default();


--
-- Name: catalog_runtime_pending_audits catalog_runtime_audit_required; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER catalog_runtime_audit_required AFTER INSERT ON public.catalog_runtime_pending_audits DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.catalog_require_runtime_audit();


--
-- Name: catalog_branch_assortments catalog_runtime_authorization_freshness; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_authorization_freshness BEFORE INSERT OR UPDATE ON public.catalog_branch_assortments FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();


--
-- Name: catalog_branch_menus catalog_runtime_authorization_freshness; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_authorization_freshness BEFORE INSERT OR UPDATE ON public.catalog_branch_menus FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();


--
-- Name: catalog_modifier_applications catalog_runtime_authorization_freshness; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_authorization_freshness BEFORE INSERT OR UPDATE ON public.catalog_modifier_applications FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();


--
-- Name: catalog_modifier_groups catalog_runtime_authorization_freshness; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_authorization_freshness BEFORE INSERT OR UPDATE ON public.catalog_modifier_groups FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();


--
-- Name: catalog_modifier_options catalog_runtime_authorization_freshness; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_authorization_freshness BEFORE INSERT OR UPDATE ON public.catalog_modifier_options FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();


--
-- Name: catalog_price_versions catalog_runtime_authorization_freshness; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_authorization_freshness BEFORE INSERT OR UPDATE ON public.catalog_price_versions FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();


--
-- Name: categories catalog_runtime_authorization_freshness; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_authorization_freshness BEFORE INSERT OR UPDATE ON public.categories FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();


--
-- Name: product_variants catalog_runtime_authorization_freshness; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_authorization_freshness BEFORE INSERT OR UPDATE ON public.product_variants FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();


--
-- Name: products catalog_runtime_authorization_freshness; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_authorization_freshness BEFORE INSERT OR UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();


--
-- Name: catalog_branch_assortments catalog_runtime_mutation_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_evidence AFTER INSERT OR UPDATE ON public.catalog_branch_assortments FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();


--
-- Name: catalog_branch_menus catalog_runtime_mutation_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_evidence AFTER INSERT OR UPDATE ON public.catalog_branch_menus FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();


--
-- Name: catalog_modifier_applications catalog_runtime_mutation_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_evidence AFTER INSERT OR UPDATE ON public.catalog_modifier_applications FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();


--
-- Name: catalog_modifier_groups catalog_runtime_mutation_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_evidence AFTER INSERT OR UPDATE ON public.catalog_modifier_groups FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();


--
-- Name: catalog_modifier_options catalog_runtime_mutation_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_evidence AFTER INSERT OR UPDATE ON public.catalog_modifier_options FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();


--
-- Name: catalog_price_versions catalog_runtime_mutation_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_evidence AFTER INSERT OR UPDATE ON public.catalog_price_versions FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();


--
-- Name: categories catalog_runtime_mutation_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_evidence AFTER INSERT OR UPDATE ON public.categories FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();


--
-- Name: product_variants catalog_runtime_mutation_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_evidence AFTER INSERT OR UPDATE ON public.product_variants FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();


--
-- Name: products catalog_runtime_mutation_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_evidence AFTER INSERT OR UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();


--
-- Name: catalog_branch_assortments catalog_runtime_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_guard BEFORE INSERT OR UPDATE ON public.catalog_branch_assortments FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();


--
-- Name: catalog_branch_menus catalog_runtime_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_guard BEFORE INSERT OR UPDATE ON public.catalog_branch_menus FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();


--
-- Name: catalog_modifier_applications catalog_runtime_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_guard BEFORE INSERT OR UPDATE ON public.catalog_modifier_applications FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();


--
-- Name: catalog_modifier_groups catalog_runtime_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_guard BEFORE INSERT OR UPDATE ON public.catalog_modifier_groups FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();


--
-- Name: catalog_modifier_options catalog_runtime_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_guard BEFORE INSERT OR UPDATE ON public.catalog_modifier_options FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();


--
-- Name: catalog_price_versions catalog_runtime_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_guard BEFORE INSERT OR UPDATE ON public.catalog_price_versions FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();


--
-- Name: categories catalog_runtime_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_guard BEFORE INSERT OR UPDATE ON public.categories FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();


--
-- Name: product_variants catalog_runtime_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_guard BEFORE INSERT OR UPDATE ON public.product_variants FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();


--
-- Name: products catalog_runtime_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER catalog_runtime_mutation_guard BEFORE INSERT OR UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();


--
-- Name: categories categories_initial_lifecycle_draft; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER categories_initial_lifecycle_draft BEFORE INSERT ON public.categories FOR EACH ROW EXECUTE FUNCTION public.catalog_enforce_category_initial_status();


--
-- Name: categories categories_lifecycle_transition_allowed; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER categories_lifecycle_transition_allowed BEFORE UPDATE OF lifecycle_status ON public.categories FOR EACH ROW EXECUTE FUNCTION public.catalog_enforce_category_transition();


--
-- Name: categories categories_purge_forbidden; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER categories_purge_forbidden BEFORE DELETE ON public.categories FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_purge();


--
-- Name: categories categories_scope_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER categories_scope_immutable BEFORE UPDATE OF brand_id ON public.categories FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_category_scope_change();


--
-- Name: daily_closing_reports daily_closing_reports_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER daily_closing_reports_immutable BEFORE DELETE OR UPDATE ON public.daily_closing_reports FOR EACH ROW EXECUTE FUNCTION public.protect_daily_closing_history();


--
-- Name: employee_branch_assignments employee_branch_assignments_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER employee_branch_assignments_protect_history BEFORE INSERT OR DELETE OR UPDATE ON public.employee_branch_assignments FOR EACH ROW EXECUTE FUNCTION public.workforce_protect_employee_branch_assignment();


--
-- Name: employee_branch_assignments employee_branch_assignments_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER employee_branch_assignments_reject_truncate BEFORE TRUNCATE ON public.employee_branch_assignments FOR EACH STATEMENT EXECUTE FUNCTION public.workforce_reject_history_truncate();


--
-- Name: employee_branch_assignments employee_branch_assignments_supersession_consistent; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER employee_branch_assignments_supersession_consistent AFTER INSERT OR UPDATE ON public.employee_branch_assignments DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.workforce_validate_assignment_supersession();


--
-- Name: employees employees_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER employees_reject_truncate BEFORE TRUNCATE ON public.employees FOR EACH STATEMENT EXECUTE FUNCTION public.workforce_reject_history_truncate();


--
-- Name: operations_print_job_events operations_print_job_events_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER operations_print_job_events_immutable BEFORE DELETE OR UPDATE ON public.operations_print_job_events FOR EACH ROW EXECUTE FUNCTION public.protect_stage_c_history();


--
-- Name: order_cancellation_cases order_cancellation_cases_reject_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_cancellation_cases_reject_delete BEFORE DELETE ON public.order_cancellation_cases FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();


--
-- Name: order_commercial_transition_attempts order_commercial_transition_requires_completion; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER order_commercial_transition_requires_completion AFTER INSERT ON public.order_commercial_transition_attempts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_order_commercial_transition_completion();


--
-- Name: order_items order_items_cancelled_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_items_cancelled_mutation_guard BEFORE INSERT OR DELETE OR UPDATE ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.guard_cancelled_order_mutation();


--
-- Name: order_items order_items_capture_commercial_transition; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_items_capture_commercial_transition BEFORE UPDATE OF category_id, category_name_snapshot, product_id, product_name_snapshot, variant_id, variant_name_snapshot, modifier_snapshot, price_version_id, publication_decision_reference, unit_price_amount, quantity, line_total_amount, currency_code, menu_revision, quote_evaluated_at, quote_accepted_at, quote_evidence_fingerprint ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.capture_order_commercial_transition();


--
-- Name: order_items order_items_capture_removal; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_items_capture_removal BEFORE DELETE ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.capture_order_item_removal();


--
-- Name: order_items order_items_claim_permanent_identity; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_items_claim_permanent_identity BEFORE INSERT ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.claim_order_item_identity();


--
-- Name: order_items order_items_enforce_order_contract; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER order_items_enforce_order_contract AFTER INSERT OR DELETE OR UPDATE ON public.order_items DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.enforce_order_item_contract();


--
-- Name: order_items order_items_protect_sold_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_items_protect_sold_evidence BEFORE DELETE OR UPDATE ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.protect_confirmed_order_item_evidence();


--
-- Name: order_items order_items_reject_reparenting; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_items_reject_reparenting BEFORE UPDATE OF order_id ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.protect_order_item_ownership();


--
-- Name: order_items order_items_retire_permanent_identity; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_items_retire_permanent_identity AFTER DELETE ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.retire_order_item_identity();


--
-- Name: order_items order_items_validate_new_catalog_terms; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_items_validate_new_catalog_terms BEFORE INSERT ON public.order_items FOR EACH ROW EXECUTE FUNCTION public.validate_new_order_item_catalog_terms();


--
-- Name: order_operation_receipts order_operation_receipts_reject_mutation; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_operation_receipts_reject_mutation BEFORE DELETE OR UPDATE ON public.order_operation_receipts FOR EACH ROW EXECUTE FUNCTION public.protect_order_operation_receipt();


--
-- Name: order_operation_receipts order_operation_receipts_validate_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_operation_receipts_validate_insert BEFORE INSERT ON public.order_operation_receipts FOR EACH ROW EXECUTE FUNCTION public.validate_order_operation_receipt_insert();


--
-- Name: order_operational_case_events order_operational_case_events_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_operational_case_events_immutable BEFORE DELETE OR UPDATE ON public.order_operational_case_events FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();


--
-- Name: order_repricing_acceptances order_repricing_acceptances_reject_mutation; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_repricing_acceptances_reject_mutation BEFORE DELETE OR UPDATE ON public.order_repricing_acceptances FOR EACH ROW EXECUTE FUNCTION public.protect_order_repricing_acceptance();


--
-- Name: order_repricing_acceptances order_repricing_acceptances_validate_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_repricing_acceptances_validate_insert BEFORE INSERT ON public.order_repricing_acceptances FOR EACH ROW EXECUTE FUNCTION public.validate_order_repricing_acceptance_insert();


--
-- Name: order_table_reference_changes order_table_reference_changes_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER order_table_reference_changes_immutable BEFORE DELETE OR UPDATE ON public.order_table_reference_changes FOR EACH ROW EXECUTE FUNCTION public.protect_stage_c_history();


--
-- Name: order_commercial_transition_contexts order_transition_context_requires_completion; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER order_transition_context_requires_completion AFTER INSERT ON public.order_commercial_transition_contexts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_order_transition_context_completion();


--
-- Name: orders orders_cancelled_mutation_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER orders_cancelled_mutation_guard BEFORE DELETE OR UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.guard_cancelled_order_mutation();


--
-- Name: orders orders_capture_audit_transition_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER orders_capture_audit_transition_insert BEFORE INSERT ON public.orders FOR EACH ROW EXECUTE FUNCTION public.capture_order_audit_transition();


--
-- Name: orders orders_capture_audit_transition_update; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER orders_capture_audit_transition_update BEFORE UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION public.capture_order_audit_transition();


--
-- Name: orders orders_enforce_item_contract; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER orders_enforce_item_contract AFTER INSERT OR UPDATE ON public.orders DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.enforce_order_item_contract();


--
-- Name: orders orders_protect_commercial_schema_version; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER orders_protect_commercial_schema_version BEFORE INSERT OR UPDATE OF commercial_schema_version ON public.orders FOR EACH ROW EXECUTE FUNCTION public.protect_order_commercial_schema_version();


--
-- Name: orders orders_protect_creation_identity; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER orders_protect_creation_identity BEFORE UPDATE OF id, branch_id, created_by_actor_id, creation_idempotency_key, creation_request_fingerprint ON public.orders FOR EACH ROW EXECUTE FUNCTION public.protect_order_creation_identity();


--
-- Name: orders orders_protect_payment_contract; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER orders_protect_payment_contract AFTER INSERT OR UPDATE ON public.orders DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.enforce_order_payment_contract();


--
-- Name: organization_audit_event_catalog organization_audit_catalog_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER organization_audit_catalog_reject_truncate BEFORE TRUNCATE ON public.organization_audit_event_catalog FOR EACH STATEMENT EXECUTE FUNCTION public.audit_evidence_reject_row_mutation();


--
-- Name: organization_audit_event_catalog organization_audit_catalog_reject_update_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER organization_audit_catalog_reject_update_delete BEFORE DELETE OR UPDATE ON public.organization_audit_event_catalog FOR EACH ROW EXECUTE FUNCTION public.audit_evidence_reject_row_mutation();


--
-- Name: organization_audit_events organization_audit_events_catalog_runtime_exact; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER organization_audit_events_catalog_runtime_exact BEFORE INSERT ON public.organization_audit_events FOR EACH ROW EXECUTE FUNCTION public.catalog_validate_runtime_audit_insert();


--
-- Name: organization_audit_events organization_audit_events_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER organization_audit_events_reject_truncate BEFORE TRUNCATE ON public.organization_audit_events FOR EACH STATEMENT EXECUTE FUNCTION public.audit_evidence_reject_row_mutation();


--
-- Name: organization_audit_events organization_audit_events_reject_update_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER organization_audit_events_reject_update_delete BEFORE DELETE OR UPDATE ON public.organization_audit_events FOR EACH ROW EXECUTE FUNCTION public.audit_evidence_reject_row_mutation();


--
-- Name: organizations organizations_validate_compatibility_anchor; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER organizations_validate_compatibility_anchor AFTER INSERT OR UPDATE OF brand_id ON public.organizations DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.platform_validate_brand_anchor();


--
-- Name: owner_governance_policies owner_governance_policies_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER owner_governance_policies_protect_history BEFORE DELETE OR UPDATE ON public.owner_governance_policies FOR EACH ROW EXECUTE FUNCTION public.platform_protect_owner_governance_policy();


--
-- Name: owner_membership_decisions owner_membership_decisions_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER owner_membership_decisions_immutable BEFORE DELETE OR UPDATE ON public.owner_membership_decisions FOR EACH ROW EXECUTE FUNCTION public.platform_protect_immutable_history();


--
-- Name: owner_membership_decisions owner_membership_decisions_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER owner_membership_decisions_reject_truncate BEFORE TRUNCATE ON public.owner_membership_decisions FOR EACH STATEMENT EXECUTE FUNCTION public.platform_protect_immutable_history();


--
-- Name: owner_membership_decisions owner_membership_decisions_validate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER owner_membership_decisions_validate BEFORE INSERT ON public.owner_membership_decisions FOR EACH ROW EXECUTE FUNCTION public.platform_validate_owner_decision();


--
-- Name: owner_membership_proposals owner_membership_proposals_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER owner_membership_proposals_protect_history BEFORE DELETE OR UPDATE ON public.owner_membership_proposals FOR EACH ROW EXECUTE FUNCTION public.platform_protect_owner_governance_proposal();


--
-- Name: owner_membership_proposals owner_membership_proposals_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER owner_membership_proposals_reject_truncate BEFORE TRUNCATE ON public.owner_membership_proposals FOR EACH STATEMENT EXECUTE FUNCTION public.platform_protect_immutable_history();


--
-- Name: owner_webauthn_ceremonies owner_webauthn_ceremonies_protect_step_up_assurance; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER owner_webauthn_ceremonies_protect_step_up_assurance BEFORE UPDATE ON public.owner_webauthn_ceremonies FOR EACH ROW EXECUTE FUNCTION public.identity_protect_owner_step_up_assurance();


--
-- Name: payment_attempts payment_attempts_cancelled_success_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payment_attempts_cancelled_success_guard BEFORE INSERT OR UPDATE ON public.payment_attempts FOR EACH ROW EXECUTE FUNCTION public.guard_cancelled_payment_success();


--
-- Name: payment_attempts payment_attempts_successful_total_consistent; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER payment_attempts_successful_total_consistent AFTER INSERT OR DELETE OR UPDATE ON public.payment_attempts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.enforce_payment_successful_total_from_attempt();


--
-- Name: payment_attempts payment_attempts_terminal_evidence_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payment_attempts_terminal_evidence_immutable BEFORE UPDATE ON public.payment_attempts FOR EACH ROW EXECUTE FUNCTION public.protect_terminal_payment_attempt_evidence();


--
-- Name: payment_reconciliation_beneficiary_contexts payment_reconciliation_beneficiary_contexts_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payment_reconciliation_beneficiary_contexts_immutable BEFORE DELETE OR UPDATE ON public.payment_reconciliation_beneficiary_contexts FOR EACH ROW EXECUTE FUNCTION public.protect_stage_b_financial_control_history();


--
-- Name: payment_reconciliation_decisions payment_reconciliation_decisions_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payment_reconciliation_decisions_immutable BEFORE DELETE OR UPDATE ON public.payment_reconciliation_decisions FOR EACH ROW EXECUTE FUNCTION public.protect_payment_reconciliation_history();


--
-- Name: payment_reconciliation_evidence payment_reconciliation_evidence_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payment_reconciliation_evidence_immutable BEFORE DELETE OR UPDATE ON public.payment_reconciliation_evidence FOR EACH ROW EXECUTE FUNCTION public.protect_payment_reconciliation_history();


--
-- Name: payment_reconciliation_decisions payment_reconciliation_reviewer_separation; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payment_reconciliation_reviewer_separation BEFORE INSERT ON public.payment_reconciliation_decisions FOR EACH ROW EXECUTE FUNCTION public.enforce_bank_observer_reviewer_separation();


--
-- Name: payment_refund_approvals payment_refund_approvals_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payment_refund_approvals_immutable BEFORE DELETE OR UPDATE ON public.payment_refund_approvals FOR EACH ROW EXECUTE FUNCTION public.protect_payment_refund_history();


--
-- Name: payment_refund_execution_attempts payment_refund_execution_attempts_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payment_refund_execution_attempts_immutable BEFORE DELETE OR UPDATE ON public.payment_refund_execution_attempts FOR EACH ROW EXECUTE FUNCTION public.protect_payment_refund_history();


--
-- Name: payment_refund_execution_attempts payment_refund_executor_separation; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payment_refund_executor_separation BEFORE INSERT ON public.payment_refund_execution_attempts FOR EACH ROW EXECUTE FUNCTION public.enforce_refund_approver_executor_separation();


--
-- Name: payment_settlement_transition_contexts payment_settlement_transition_completion; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER payment_settlement_transition_completion AFTER INSERT OR UPDATE ON public.payment_settlement_transition_contexts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_payment_settlement_transition_completion();


--
-- Name: payments payments_capture_preparation_settlement; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER payments_capture_preparation_settlement AFTER UPDATE OF funding_status, attempt_activity, successful_amount, fully_settled_at ON public.payments FOR EACH ROW EXECUTE FUNCTION public.capture_preparation_settlement_context();


--
-- Name: payments payments_enforce_order_contract; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER payments_enforce_order_contract AFTER INSERT OR DELETE OR UPDATE ON public.payments DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.enforce_order_payment_contract();


--
-- Name: payments payments_successful_total_consistent; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER payments_successful_total_consistent AFTER INSERT OR UPDATE ON public.payments DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.enforce_payment_successful_total_from_payment();


--
-- Name: platform_administration_events platform_administration_events_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER platform_administration_events_immutable BEFORE DELETE OR UPDATE ON public.platform_administration_events FOR EACH ROW EXECUTE FUNCTION public.platform_protect_immutable_history();


--
-- Name: platform_administration_events platform_administration_events_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER platform_administration_events_reject_truncate BEFORE TRUNCATE ON public.platform_administration_events FOR EACH STATEMENT EXECUTE FUNCTION public.platform_protect_immutable_history();


--
-- Name: preparation_cancellation_consequences preparation_cancellation_consequences_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_cancellation_consequences_immutable BEFORE DELETE OR UPDATE ON public.preparation_cancellation_consequences FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();


--
-- Name: preparation_cancellation_fences preparation_cancellation_fences_reject_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_cancellation_fences_reject_delete BEFORE DELETE ON public.preparation_cancellation_fences FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();


--
-- Name: preparation_delivery_contexts preparation_delivery_contexts_require_completion; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER preparation_delivery_contexts_require_completion AFTER INSERT OR UPDATE ON public.preparation_delivery_contexts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_preparation_delivery_context_completion();


--
-- Name: preparation_dispatch_attempts preparation_dispatch_attempts_protect_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_dispatch_attempts_protect_evidence BEFORE DELETE OR UPDATE ON public.preparation_dispatch_attempts FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_dispatch_attempt_evidence();


--
-- Name: preparation_dispatch_failure_evidence preparation_dispatch_failure_evidence_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_dispatch_failure_evidence_immutable BEFORE DELETE OR UPDATE ON public.preparation_dispatch_failure_evidence FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_dispatch_failure_evidence();


--
-- Name: preparation_dispatch_quarantines preparation_dispatch_quarantines_reject_mutation; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_dispatch_quarantines_reject_mutation BEFORE DELETE OR UPDATE ON public.preparation_dispatch_quarantines FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_dispatch_quarantine();


--
-- Name: preparation_dispatches preparation_dispatches_runtime_transition_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_dispatches_runtime_transition_guard BEFORE UPDATE ON public.preparation_dispatches FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_runtime_transition();


--
-- Name: preparation_dispatches preparation_dispatches_settlement_insert_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_dispatches_settlement_insert_guard BEFORE INSERT ON public.preparation_dispatches FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_settlement_handoff_insert();


--
-- Name: preparation_execution_receipts preparation_execution_receipts_reject_mutation; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_execution_receipts_reject_mutation BEFORE DELETE OR UPDATE ON public.preparation_execution_receipts FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_execution_receipt();


--
-- Name: preparation_execution_receipts preparation_execution_receipts_runtime_transition_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_execution_receipts_runtime_transition_guard BEFORE INSERT ON public.preparation_execution_receipts FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_runtime_transition();


--
-- Name: preparation_execution_receipts preparation_execution_receipts_validate_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_execution_receipts_validate_insert BEFORE INSERT ON public.preparation_execution_receipts FOR EACH ROW EXECUTE FUNCTION public.validate_preparation_execution_receipt_insert();


--
-- Name: preparation_handoff_events preparation_handoff_events_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_handoff_events_immutable BEFORE DELETE OR UPDATE ON public.preparation_handoff_events FOR EACH ROW EXECUTE FUNCTION public.protect_stage_c_history();


--
-- Name: preparation_items preparation_items_cancellation_fence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_items_cancellation_fence BEFORE UPDATE ON public.preparation_items FOR EACH ROW EXECUTE FUNCTION public.guard_fenced_preparation_start();


--
-- Name: preparation_items preparation_items_protect_source_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_items_protect_source_evidence BEFORE DELETE OR UPDATE ON public.preparation_items FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_item_source_evidence();


--
-- Name: preparation_items preparation_items_runtime_transition_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_items_runtime_transition_guard BEFORE INSERT OR UPDATE ON public.preparation_items FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_runtime_transition();


--
-- Name: preparation_items preparation_items_validate_source_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_items_validate_source_evidence BEFORE INSERT OR UPDATE OF preparation_ticket_id, order_id, source_order_item_id, product_id, product_name_snapshot, variant_id, variant_name_snapshot, modifier_snapshot, source_confirmed_at, source_price_version_id, source_publication_decision_reference, source_quote_evidence_fingerprint, quantity, note ON public.preparation_items FOR EACH ROW EXECUTE FUNCTION public.validate_preparation_item_source_evidence();


--
-- Name: outbox_events preparation_outbox_runtime_transition_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_outbox_runtime_transition_guard BEFORE UPDATE ON public.outbox_events FOR EACH ROW WHEN (((old.event_type)::text = 'preparation.dispatch_requested'::text)) EXECUTE FUNCTION public.guard_preparation_runtime_transition();


--
-- Name: outbox_events preparation_outbox_settlement_insert_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_outbox_settlement_insert_guard BEFORE INSERT ON public.outbox_events FOR EACH ROW WHEN (((new.event_type)::text = 'preparation.dispatch_requested'::text)) EXECUTE FUNCTION public.guard_preparation_settlement_handoff_insert();


--
-- Name: preparation_remakes preparation_remakes_reject_delete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_remakes_reject_delete BEFORE DELETE ON public.preparation_remakes FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();


--
-- Name: preparation_settlement_contexts preparation_settlement_contexts_require_completion; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER preparation_settlement_contexts_require_completion AFTER INSERT OR UPDATE ON public.preparation_settlement_contexts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_preparation_settlement_completion();


--
-- Name: preparation_tickets preparation_tickets_protect_source_evidence; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_tickets_protect_source_evidence BEFORE DELETE OR UPDATE ON public.preparation_tickets FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_ticket_source_evidence();


--
-- Name: preparation_tickets preparation_tickets_runtime_transition_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_tickets_runtime_transition_guard BEFORE INSERT OR UPDATE ON public.preparation_tickets FOR EACH ROW EXECUTE FUNCTION public.guard_preparation_runtime_transition();


--
-- Name: preparation_tickets preparation_tickets_validate_organization; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER preparation_tickets_validate_organization BEFORE INSERT OR UPDATE OF preparation_dispatch_id, order_id, organization_id, branch_id ON public.preparation_tickets FOR EACH ROW EXECUTE FUNCTION public.validate_preparation_ticket_organization();


--
-- Name: preparation_transition_contexts preparation_transition_contexts_require_completion; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER preparation_transition_contexts_require_completion AFTER INSERT OR UPDATE ON public.preparation_transition_contexts DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.require_preparation_transition_completion();


--
-- Name: product_variants product_variants_initial_lifecycle_draft; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER product_variants_initial_lifecycle_draft BEFORE INSERT ON public.product_variants FOR EACH ROW EXECUTE FUNCTION public.catalog_enforce_variant_initial_status();


--
-- Name: product_variants product_variants_lifecycle_transition_allowed; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER product_variants_lifecycle_transition_allowed BEFORE UPDATE OF lifecycle_status ON public.product_variants FOR EACH ROW EXECUTE FUNCTION public.catalog_enforce_variant_transition();


--
-- Name: product_variants product_variants_purge_forbidden; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER product_variants_purge_forbidden BEFORE DELETE ON public.product_variants FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_purge();


--
-- Name: product_variants product_variants_scope_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER product_variants_scope_immutable BEFORE UPDATE OF brand_id, product_id ON public.product_variants FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_variant_scope_change();


--
-- Name: products products_purge_forbidden; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER products_purge_forbidden BEFORE DELETE ON public.products FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_purge();


--
-- Name: products products_scope_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER products_scope_immutable BEFORE UPDATE OF brand_id, category_id ON public.products FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_product_scope_change();


--
-- Name: role_assignments role_assignments_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER role_assignments_protect_history BEFORE DELETE OR UPDATE ON public.role_assignments FOR EACH ROW EXECUTE FUNCTION public.identity_protect_role_assignment();


--
-- Name: role_assignments role_assignments_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER role_assignments_reject_truncate BEFORE TRUNCATE ON public.role_assignments FOR EACH STATEMENT EXECUTE FUNCTION public.identity_reject_history_truncate();


--
-- Name: session_mfa_assurances session_mfa_assurances_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER session_mfa_assurances_protect_history BEFORE DELETE OR UPDATE ON public.session_mfa_assurances FOR EACH ROW EXECUTE FUNCTION public.identity_protect_session_mfa_assurance();


--
-- Name: session_mfa_assurances session_mfa_assurances_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER session_mfa_assurances_reject_truncate BEFORE TRUNCATE ON public.session_mfa_assurances FOR EACH STATEMENT EXECUTE FUNCTION public.identity_reject_history_truncate();


--
-- Name: session_mfa_assurances session_mfa_assurances_validate_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER session_mfa_assurances_validate_insert BEFORE INSERT ON public.session_mfa_assurances FOR EACH ROW EXECUTE FUNCTION public.identity_protect_session_mfa_assurance();


--
-- Name: user_employee_links user_employee_links_protect_history; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER user_employee_links_protect_history BEFORE DELETE OR UPDATE ON public.user_employee_links FOR EACH ROW EXECUTE FUNCTION public.identity_protect_user_employee_link();


--
-- Name: user_employee_links user_employee_links_reject_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER user_employee_links_reject_truncate BEFORE TRUNCATE ON public.user_employee_links FOR EACH STATEMENT EXECUTE FUNCTION public.identity_reject_history_truncate();


--
-- Name: users users_revoke_sessions_after_security_change; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER users_revoke_sessions_after_security_change AFTER UPDATE OF encrypted_password, status ON public.users FOR EACH ROW EXECUTE FUNCTION public.identity_revoke_sessions_after_user_security_change();


--
-- Name: bank_transfer_beneficiary_configurations fk_bank_beneficiaries_branch_scope; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bank_transfer_beneficiary_configurations
    ADD CONSTRAINT fk_bank_beneficiaries_branch_scope FOREIGN KEY (branch_id, organization_id, brand_id) REFERENCES public.branches(id, organization_id, brand_id) ON DELETE RESTRICT;


--
-- Name: bank_transfer_beneficiary_configurations fk_bank_beneficiaries_configuring_owner; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bank_transfer_beneficiary_configurations
    ADD CONSTRAINT fk_bank_beneficiaries_configuring_owner FOREIGN KEY (configured_by_owner_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: bank_transfer_beneficiary_configurations fk_bank_beneficiaries_organization_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bank_transfer_beneficiary_configurations
    ADD CONSTRAINT fk_bank_beneficiaries_organization_brand FOREIGN KEY (organization_id, brand_id) REFERENCES public.organizations(id, brand_id) ON DELETE RESTRICT;


--
-- Name: bank_transfer_beneficiary_configurations fk_bank_beneficiaries_revoking_owner; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bank_transfer_beneficiary_configurations
    ADD CONSTRAINT fk_bank_beneficiaries_revoking_owner FOREIGN KEY (revoked_by_owner_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: bank_transfer_beneficiary_configurations fk_bank_beneficiaries_supersedes; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bank_transfer_beneficiary_configurations
    ADD CONSTRAINT fk_bank_beneficiaries_supersedes FOREIGN KEY (supersedes_configuration_id) REFERENCES public.bank_transfer_beneficiary_configurations(id) ON DELETE RESTRICT;


--
-- Name: branches fk_branches_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.branches
    ADD CONSTRAINT fk_branches_brand FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: branches fk_branches_canonical_organization_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.branches
    ADD CONSTRAINT fk_branches_canonical_organization_brand FOREIGN KEY (organization_id, brand_id) REFERENCES public.organizations(id, brand_id) ON DELETE RESTRICT;


--
-- Name: brand_owner_memberships fk_brand_owner_memberships_predecessor; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.brand_owner_memberships
    ADD CONSTRAINT fk_brand_owner_memberships_predecessor FOREIGN KEY (predecessor_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: brand_owner_memberships fk_brand_owner_memberships_suspension_proposal; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.brand_owner_memberships
    ADD CONSTRAINT fk_brand_owner_memberships_suspension_proposal FOREIGN KEY (suspension_proposal_id) REFERENCES public.owner_membership_proposals(id) ON DELETE RESTRICT;


--
-- Name: brands fk_brands_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.brands
    ADD CONSTRAINT fk_brands_organization FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;


--
-- Name: cash_sessions fk_cash_sessions_drawer_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_sessions
    ADD CONSTRAINT fk_cash_sessions_drawer_branch FOREIGN KEY (cash_drawer_id, branch_id) REFERENCES public.cash_drawers(id, branch_id) ON DELETE RESTRICT;


--
-- Name: catalog_branch_assortments fk_catalog_branch_assortments_branch_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_assortments
    ADD CONSTRAINT fk_catalog_branch_assortments_branch_brand FOREIGN KEY (branch_id, brand_id) REFERENCES public.branches(id, brand_id) ON DELETE RESTRICT;


--
-- Name: catalog_branch_assortments fk_catalog_branch_assortments_brand_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_assortments
    ADD CONSTRAINT fk_catalog_branch_assortments_brand_organization FOREIGN KEY (brand_id, organization_id) REFERENCES public.brands(id, organization_id) ON DELETE RESTRICT;


--
-- Name: catalog_branch_assortments fk_catalog_branch_assortments_variant_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_assortments
    ADD CONSTRAINT fk_catalog_branch_assortments_variant_brand FOREIGN KEY (variant_id, brand_id) REFERENCES public.product_variants(id, brand_id) ON DELETE RESTRICT;


--
-- Name: catalog_branch_menus fk_catalog_branch_menus_branch_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_menus
    ADD CONSTRAINT fk_catalog_branch_menus_branch_brand FOREIGN KEY (branch_id, brand_id) REFERENCES public.branches(id, brand_id) ON DELETE RESTRICT;


--
-- Name: catalog_branch_menus fk_catalog_branch_menus_brand_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_menus
    ADD CONSTRAINT fk_catalog_branch_menus_brand_organization FOREIGN KEY (brand_id, organization_id) REFERENCES public.brands(id, organization_id) ON DELETE RESTRICT;


--
-- Name: catalog_modifier_applications fk_catalog_modifier_applications_group_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_modifier_applications
    ADD CONSTRAINT fk_catalog_modifier_applications_group_brand FOREIGN KEY (modifier_group_id, brand_id) REFERENCES public.catalog_modifier_groups(id, brand_id) ON DELETE RESTRICT;


--
-- Name: catalog_modifier_applications fk_catalog_modifier_applications_product_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_modifier_applications
    ADD CONSTRAINT fk_catalog_modifier_applications_product_brand FOREIGN KEY (product_id, brand_id) REFERENCES public.products(id, brand_id) ON DELETE RESTRICT;


--
-- Name: catalog_modifier_applications fk_catalog_modifier_applications_variant_product_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_modifier_applications
    ADD CONSTRAINT fk_catalog_modifier_applications_variant_product_brand FOREIGN KEY (variant_id, product_id, brand_id) REFERENCES public.product_variants(id, product_id, brand_id) ON DELETE RESTRICT;


--
-- Name: catalog_modifier_groups fk_catalog_modifier_groups_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_modifier_groups
    ADD CONSTRAINT fk_catalog_modifier_groups_brand FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: catalog_modifier_options fk_catalog_modifier_options_group_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_modifier_options
    ADD CONSTRAINT fk_catalog_modifier_options_group_brand FOREIGN KEY (modifier_group_id, brand_id) REFERENCES public.catalog_modifier_groups(id, brand_id) ON DELETE RESTRICT;


--
-- Name: catalog_price_versions fk_catalog_price_versions_actor_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_price_versions
    ADD CONSTRAINT fk_catalog_price_versions_actor_organization FOREIGN KEY (created_by_actor_id, organization_id) REFERENCES public.users(id, organization_id) ON DELETE RESTRICT;


--
-- Name: catalog_price_versions fk_catalog_price_versions_branch_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_price_versions
    ADD CONSTRAINT fk_catalog_price_versions_branch_brand FOREIGN KEY (branch_id, brand_id) REFERENCES public.branches(id, brand_id) ON DELETE RESTRICT;


--
-- Name: catalog_price_versions fk_catalog_price_versions_brand_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_price_versions
    ADD CONSTRAINT fk_catalog_price_versions_brand_organization FOREIGN KEY (brand_id, organization_id) REFERENCES public.brands(id, organization_id) ON DELETE RESTRICT;


--
-- Name: catalog_price_versions fk_catalog_price_versions_variant_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_price_versions
    ADD CONSTRAINT fk_catalog_price_versions_variant_brand FOREIGN KEY (variant_id, brand_id) REFERENCES public.product_variants(id, brand_id) ON DELETE RESTRICT;


--
-- Name: categories fk_categories_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT fk_categories_brand FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: preparation_dispatches fk_dispatches_order_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatches
    ADD CONSTRAINT fk_dispatches_order_branch FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id);


--
-- Name: preparation_dispatches fk_dispatches_payment_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatches
    ADD CONSTRAINT fk_dispatches_payment_order FOREIGN KEY (payment_id, order_id) REFERENCES public.payments(id, order_id);


--
-- Name: employee_branch_assignments fk_employee_branch_assignments_branch_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_branch_assignments
    ADD CONSTRAINT fk_employee_branch_assignments_branch_brand FOREIGN KEY (branch_id, brand_id) REFERENCES public.branches(id, brand_id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: employee_branch_assignments fk_employee_branch_assignments_canonical_organization_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_branch_assignments
    ADD CONSTRAINT fk_employee_branch_assignments_canonical_organization_brand FOREIGN KEY (organization_id, brand_id) REFERENCES public.organizations(id, brand_id) ON DELETE RESTRICT;


--
-- Name: employee_branch_assignments fk_employee_branch_assignments_employee_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_branch_assignments
    ADD CONSTRAINT fk_employee_branch_assignments_employee_organization FOREIGN KEY (employee_id, organization_id) REFERENCES public.employees(id, organization_id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: employee_branch_assignments fk_employee_branch_assignments_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_branch_assignments
    ADD CONSTRAINT fk_employee_branch_assignments_organization FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: employee_branch_assignments fk_employee_branch_assignments_successor; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_branch_assignments
    ADD CONSTRAINT fk_employee_branch_assignments_successor FOREIGN KEY (superseded_by_assignment_id, organization_id, employee_id) REFERENCES public.employee_branch_assignments(id, organization_id, employee_id) ON UPDATE RESTRICT ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;


--
-- Name: employees fk_employees_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employees
    ADD CONSTRAINT fk_employees_organization FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: order_commercial_transition_attempts fk_order_commercial_transition_attempts_context; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_commercial_transition_attempts
    ADD CONSTRAINT fk_order_commercial_transition_attempts_context FOREIGN KEY (context_id) REFERENCES public.order_commercial_transition_contexts(id) ON DELETE RESTRICT;


--
-- Name: order_commercial_transition_attempts fk_order_commercial_transition_attempts_order_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_commercial_transition_attempts
    ADD CONSTRAINT fk_order_commercial_transition_attempts_order_branch FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id) ON DELETE RESTRICT;


--
-- Name: order_commercial_transition_contexts fk_order_commercial_transition_contexts_order_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_commercial_transition_contexts
    ADD CONSTRAINT fk_order_commercial_transition_contexts_order_branch FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id) ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;


--
-- Name: order_item_ownerships fk_order_item_ownerships_order_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_item_ownerships
    ADD CONSTRAINT fk_order_item_ownerships_order_branch FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id) ON DELETE RESTRICT;


--
-- Name: order_operation_receipts fk_order_operation_receipts_order_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_operation_receipts
    ADD CONSTRAINT fk_order_operation_receipts_order_branch FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id) ON DELETE RESTRICT;


--
-- Name: order_repricing_acceptances fk_order_repricing_acceptances_order_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_repricing_acceptances
    ADD CONSTRAINT fk_order_repricing_acceptances_order_branch FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id) ON DELETE RESTRICT;


--
-- Name: order_repricing_acceptances fk_order_repricing_acceptances_receipt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_repricing_acceptances
    ADD CONSTRAINT fk_order_repricing_acceptances_receipt FOREIGN KEY (order_id, operation_type, idempotency_key) REFERENCES public.order_operation_receipts(order_id, operation_type, idempotency_key) ON DELETE RESTRICT;


--
-- Name: order_repricing_acceptances fk_order_repricing_acceptances_receipt_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_repricing_acceptances
    ADD CONSTRAINT fk_order_repricing_acceptances_receipt_id FOREIGN KEY (operation_receipt_id) REFERENCES public.order_operation_receipts(id) ON DELETE RESTRICT;


--
-- Name: orders fk_orders_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT fk_orders_branch FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: organizations fk_organizations_canonical_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT fk_organizations_canonical_brand FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;


--
-- Name: owner_webauthn_ceremonies fk_owner_ceremonies_session; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_webauthn_ceremonies
    ADD CONSTRAINT fk_owner_ceremonies_session FOREIGN KEY (session_id) REFERENCES public.owner_authentication_sessions(id) ON DELETE RESTRICT;


--
-- Name: owner_membership_proposals fk_owner_proposals_target_identity; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_membership_proposals
    ADD CONSTRAINT fk_owner_proposals_target_identity FOREIGN KEY (target_owner_identity_id) REFERENCES public.owner_identities(id) ON DELETE RESTRICT;


--
-- Name: owner_membership_proposals fk_owner_proposals_target_membership; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_membership_proposals
    ADD CONSTRAINT fk_owner_proposals_target_membership FOREIGN KEY (target_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: owner_authentication_sessions fk_owner_sessions_credential; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_authentication_sessions
    ADD CONSTRAINT fk_owner_sessions_credential FOREIGN KEY (authenticated_credential_id) REFERENCES public.owner_webauthn_credentials(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_beneficiary_contexts fk_payment_beneficiary_context_evidence; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_beneficiary_contexts
    ADD CONSTRAINT fk_payment_beneficiary_context_evidence FOREIGN KEY (payment_reconciliation_evidence_id) REFERENCES public.payment_reconciliation_evidence(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_cases fk_payment_reconciliation_case_evidence; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_cases
    ADD CONSTRAINT fk_payment_reconciliation_case_evidence FOREIGN KEY (evidence_id, payment_id) REFERENCES public.payment_reconciliation_evidence(id, payment_id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_decisions fk_payment_reconciliation_decision_case; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_decisions
    ADD CONSTRAINT fk_payment_reconciliation_decision_case FOREIGN KEY (payment_reconciliation_case_id, payment_id) REFERENCES public.payment_reconciliation_cases(id, payment_id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_decisions fk_payment_reconciliation_decision_evidence; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_decisions
    ADD CONSTRAINT fk_payment_reconciliation_decision_evidence FOREIGN KEY (evidence_id, payment_id) REFERENCES public.payment_reconciliation_evidence(id, payment_id) ON DELETE RESTRICT;


--
-- Name: payment_refund_approvals fk_payment_refund_approval_refund; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refund_approvals
    ADD CONSTRAINT fk_payment_refund_approval_refund FOREIGN KEY (payment_refund_id, payment_id) REFERENCES public.payment_refunds(id, payment_id) ON DELETE RESTRICT;


--
-- Name: payment_refund_execution_attempts fk_payment_refund_execution_refund; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refund_execution_attempts
    ADD CONSTRAINT fk_payment_refund_execution_refund FOREIGN KEY (payment_refund_id, payment_id) REFERENCES public.payment_refunds(id, payment_id) ON DELETE RESTRICT;


--
-- Name: payment_refunds fk_payment_refund_order_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refunds
    ADD CONSTRAINT fk_payment_refund_order_branch FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id) ON DELETE RESTRICT;


--
-- Name: payment_refunds fk_payment_refund_payment_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refunds
    ADD CONSTRAINT fk_payment_refund_payment_order FOREIGN KEY (payment_id, order_id) REFERENCES public.payments(id, order_id) ON DELETE RESTRICT;


--
-- Name: payment_settlement_transition_contexts fk_payment_transition_organization_audit; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_settlement_transition_contexts
    ADD CONSTRAINT fk_payment_transition_organization_audit FOREIGN KEY (organization_audit_event_id) REFERENCES public.organization_audit_events(id) ON DELETE RESTRICT;


--
-- Name: payment_settlement_transition_contexts fk_payment_transition_reconciliation_case; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_settlement_transition_contexts
    ADD CONSTRAINT fk_payment_transition_reconciliation_case FOREIGN KEY (reconciliation_case_id, payment_id) REFERENCES public.payment_reconciliation_cases(id, payment_id) ON DELETE RESTRICT;


--
-- Name: platform_root_step_up_assurances fk_platform_root_assurances_credential; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_step_up_assurances
    ADD CONSTRAINT fk_platform_root_assurances_credential FOREIGN KEY (credential_id) REFERENCES public.platform_root_webauthn_credentials(id) ON DELETE RESTRICT;


--
-- Name: platform_root_step_up_assurances fk_platform_root_assurances_session; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_step_up_assurances
    ADD CONSTRAINT fk_platform_root_assurances_session FOREIGN KEY (session_id) REFERENCES public.platform_root_authentication_sessions(id) ON DELETE RESTRICT;


--
-- Name: platform_root_webauthn_ceremonies fk_platform_root_ceremonies_session; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_webauthn_ceremonies
    ADD CONSTRAINT fk_platform_root_ceremonies_session FOREIGN KEY (session_id) REFERENCES public.platform_root_authentication_sessions(id) ON DELETE RESTRICT;


--
-- Name: platform_root_webauthn_credentials fk_platform_root_credentials_recovery_request; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_webauthn_credentials
    ADD CONSTRAINT fk_platform_root_credentials_recovery_request FOREIGN KEY (recovery_request_id, platform_root_identity_id) REFERENCES public.platform_root_recovery_requests(id, platform_root_identity_id) ON DELETE RESTRICT;


--
-- Name: platform_root_authentication_sessions fk_platform_root_sessions_credential; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_authentication_sessions
    ADD CONSTRAINT fk_platform_root_sessions_credential FOREIGN KEY (authenticated_credential_id) REFERENCES public.platform_root_webauthn_credentials(id) ON DELETE RESTRICT;


--
-- Name: preparation_items fk_preparation_items_ticket_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_items
    ADD CONSTRAINT fk_preparation_items_ticket_order FOREIGN KEY (preparation_ticket_id, order_id) REFERENCES public.preparation_tickets(id, order_id) ON DELETE RESTRICT;


--
-- Name: preparation_settlement_contexts fk_preparation_settlement_contexts_dispatch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_settlement_contexts
    ADD CONSTRAINT fk_preparation_settlement_contexts_dispatch FOREIGN KEY (preparation_dispatch_id) REFERENCES public.preparation_dispatches(id) ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;


--
-- Name: preparation_settlement_contexts fk_preparation_settlement_contexts_outbox; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_settlement_contexts
    ADD CONSTRAINT fk_preparation_settlement_contexts_outbox FOREIGN KEY (outbox_event_id) REFERENCES public.outbox_events(id) ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;


--
-- Name: preparation_settlement_contexts fk_preparation_settlement_payment_transition; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_settlement_contexts
    ADD CONSTRAINT fk_preparation_settlement_payment_transition FOREIGN KEY (payment_transition_context_id) REFERENCES public.payment_settlement_transition_contexts(id) ON DELETE RESTRICT;


--
-- Name: preparation_tickets fk_preparation_tickets_order_branch; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_tickets
    ADD CONSTRAINT fk_preparation_tickets_order_branch FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id) ON DELETE RESTRICT;


--
-- Name: product_variants fk_product_variants_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants
    ADD CONSTRAINT fk_product_variants_brand FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: product_variants fk_product_variants_product_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants
    ADD CONSTRAINT fk_product_variants_product_brand FOREIGN KEY (product_id, brand_id) REFERENCES public.products(id, brand_id) ON DELETE RESTRICT;


--
-- Name: products fk_products_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT fk_products_brand FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: products fk_products_category_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT fk_products_category_brand FOREIGN KEY (category_id, brand_id) REFERENCES public.categories(id, brand_id) ON DELETE RESTRICT;


--
-- Name: order_table_reference_changes fk_rails_003a35d9e4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_table_reference_changes
    ADD CONSTRAINT fk_rails_003a35d9e4 FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: preparation_dispatch_quarantines fk_rails_04b3a15bc4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_quarantines
    ADD CONSTRAINT fk_rails_04b3a15bc4 FOREIGN KEY (outbox_event_id) REFERENCES public.outbox_events(id) ON DELETE RESTRICT;


--
-- Name: platform_support_access_grants fk_rails_06ff78bacc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_support_access_grants
    ADD CONSTRAINT fk_rails_06ff78bacc FOREIGN KEY (approved_by_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: payment_settlement_transition_contexts fk_rails_086179fb1b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_settlement_transition_contexts
    ADD CONSTRAINT fk_rails_086179fb1b FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_consequences fk_rails_08da7c1061; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_consequences
    ADD CONSTRAINT fk_rails_08da7c1061 FOREIGN KEY (preparation_ticket_id) REFERENCES public.preparation_tickets(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoffs fk_rails_09036b289a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoffs
    ADD CONSTRAINT fk_rails_09036b289a FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: daily_closing_reports fk_rails_091d6c7c99; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_closing_reports
    ADD CONSTRAINT fk_rails_091d6c7c99 FOREIGN KEY (finalized_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_remakes fk_rails_09d5067989; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT fk_rails_09d5067989 FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: workforce_invitation_delegations fk_rails_09fbfc1d60; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_invitation_delegations
    ADD CONSTRAINT fk_rails_09fbfc1d60 FOREIGN KEY (granted_by_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoffs fk_rails_0af604c6e7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoffs
    ADD CONSTRAINT fk_rails_0af604c6e7 FOREIGN KEY (handed_over_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: cash_movements fk_rails_0c29c4f257; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT fk_rails_0c29c4f257 FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: order_operational_case_events fk_rails_0eb70f7431; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_operational_case_events
    ADD CONSTRAINT fk_rails_0eb70f7431 FOREIGN KEY (order_cancellation_case_id) REFERENCES public.order_cancellation_cases(id) ON DELETE RESTRICT;


--
-- Name: order_cancellation_cases fk_rails_0ecdc848de; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_cancellation_cases
    ADD CONSTRAINT fk_rails_0ecdc848de FOREIGN KEY (closed_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: cash_movement_authorizations fk_rails_0f52b296c1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movement_authorizations
    ADD CONSTRAINT fk_rails_0f52b296c1 FOREIGN KEY (cash_discrepancy_id) REFERENCES public.cash_discrepancies(id) ON DELETE RESTRICT;


--
-- Name: owner_membership_proposals fk_rails_1005ccc711; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_membership_proposals
    ADD CONSTRAINT fk_rails_1005ccc711 FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: order_cancellation_cases fk_rails_1051a576fa; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_cancellation_cases
    ADD CONSTRAINT fk_rails_1051a576fa FOREIGN KEY (approved_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: owner_invitations fk_rails_10b88d080b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_invitations
    ADD CONSTRAINT fk_rails_10b88d080b FOREIGN KEY (owner_identity_id) REFERENCES public.owner_identities(id) ON DELETE RESTRICT;


--
-- Name: platform_root_authentication_sessions fk_rails_1203a81eb2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_authentication_sessions
    ADD CONSTRAINT fk_rails_1203a81eb2 FOREIGN KEY (platform_root_identity_id) REFERENCES public.platform_root_identities(id) ON DELETE RESTRICT;


--
-- Name: owner_membership_decisions fk_rails_1330a76ddd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_membership_decisions
    ADD CONSTRAINT fk_rails_1330a76ddd FOREIGN KEY (proposal_id) REFERENCES public.owner_membership_proposals(id) ON DELETE RESTRICT;


--
-- Name: platform_root_recovery_requests fk_rails_168dc3954d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_recovery_requests
    ADD CONSTRAINT fk_rails_168dc3954d FOREIGN KEY (recovery_material_id) REFERENCES public.platform_root_recovery_materials(id) ON DELETE RESTRICT;


--
-- Name: session_mfa_assurances fk_rails_17b6a76973; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.session_mfa_assurances
    ADD CONSTRAINT fk_rails_17b6a76973 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: cash_sessions fk_rails_17fa784d42; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_sessions
    ADD CONSTRAINT fk_rails_17fa784d42 FOREIGN KEY (disposition_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: operations_print_job_events fk_rails_1adec3979c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_job_events
    ADD CONSTRAINT fk_rails_1adec3979c FOREIGN KEY (operations_print_job_id) REFERENCES public.operations_print_jobs(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_beneficiary_contexts fk_rails_1d019d3a56; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_beneficiary_contexts
    ADD CONSTRAINT fk_rails_1d019d3a56 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: preparation_tickets fk_rails_1d02628c9b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_tickets
    ADD CONSTRAINT fk_rails_1d02628c9b FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: cash_movement_authorizations fk_rails_1f4443fd5e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movement_authorizations
    ADD CONSTRAINT fk_rails_1f4443fd5e FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: daily_closing_reports fk_rails_208f9a2cc3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_closing_reports
    ADD CONSTRAINT fk_rails_208f9a2cc3 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: cash_sessions fk_rails_2093317d17; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_sessions
    ADD CONSTRAINT fk_rails_2093317d17 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_fences fk_rails_213265e17d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_fences
    ADD CONSTRAINT fk_rails_213265e17d FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: preparation_remakes fk_rails_227e0a5c57; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT fk_rails_227e0a5c57 FOREIGN KEY (requested_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoff_events fk_rails_232121ce74; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoff_events
    ADD CONSTRAINT fk_rails_232121ce74 FOREIGN KEY (preparation_handoff_id) REFERENCES public.preparation_handoffs(id) ON DELETE RESTRICT;


--
-- Name: preparation_transition_contexts fk_rails_243d117320; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_transition_contexts
    ADD CONSTRAINT fk_rails_243d117320 FOREIGN KEY (preparation_ticket_id) REFERENCES public.preparation_tickets(id) ON DELETE RESTRICT;


--
-- Name: preparation_execution_receipts fk_rails_245f0d0ce7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_execution_receipts
    ADD CONSTRAINT fk_rails_245f0d0ce7 FOREIGN KEY (preparation_item_id) REFERENCES public.preparation_items(id) ON DELETE RESTRICT;


--
-- Name: preparation_dispatch_attempts fk_rails_27bdb573b1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_attempts
    ADD CONSTRAINT fk_rails_27bdb573b1 FOREIGN KEY (preparation_dispatch_id) REFERENCES public.preparation_dispatches(id);


--
-- Name: payment_reconciliation_cases fk_rails_27d334099f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_cases
    ADD CONSTRAINT fk_rails_27d334099f FOREIGN KEY (payment_id) REFERENCES public.payments(id);


--
-- Name: preparation_transition_contexts fk_rails_295a7038f9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_transition_contexts
    ADD CONSTRAINT fk_rails_295a7038f9 FOREIGN KEY (dispatch_attempt_id) REFERENCES public.preparation_dispatch_attempts(id) ON DELETE RESTRICT;


--
-- Name: workforce_access_invitations fk_rails_2d5be1d0c7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_access_invitations
    ADD CONSTRAINT fk_rails_2d5be1d0c7 FOREIGN KEY (invitation_delegation_id) REFERENCES public.workforce_invitation_delegations(id) ON DELETE RESTRICT;


--
-- Name: preparation_remakes fk_rails_2e97e6b558; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT fk_rails_2e97e6b558 FOREIGN KEY (approved_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_consequences fk_rails_3017dcb5e1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_consequences
    ADD CONSTRAINT fk_rails_3017dcb5e1 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_consequences fk_rails_313be2e186; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_consequences
    ADD CONSTRAINT fk_rails_313be2e186 FOREIGN KEY (recorded_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: solid_queue_recurring_executions fk_rails_318a5533ed; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_executions
    ADD CONSTRAINT fk_rails_318a5533ed FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: order_cancellation_cases fk_rails_32e30e65fb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_cancellation_cases
    ADD CONSTRAINT fk_rails_32e30e65fb FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: payment_refunds fk_rails_32feb9d382; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refunds
    ADD CONSTRAINT fk_rails_32feb9d382 FOREIGN KEY (payment_id) REFERENCES public.payments(id);


--
-- Name: platform_root_step_up_assurances fk_rails_3334e09647; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_step_up_assurances
    ADD CONSTRAINT fk_rails_3334e09647 FOREIGN KEY (platform_root_identity_id) REFERENCES public.platform_root_identities(id) ON DELETE RESTRICT;


--
-- Name: preparation_remakes fk_rails_3351f21d37; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT fk_rails_3351f21d37 FOREIGN KEY (queued_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: payment_review_cases fk_rails_33755b5180; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_review_cases
    ADD CONSTRAINT fk_rails_33755b5180 FOREIGN KEY (payment_attempt_id) REFERENCES public.payment_attempts(id);


--
-- Name: catalog_branch_availability_events fk_rails_3439d5e303; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_availability_events
    ADD CONSTRAINT fk_rails_3439d5e303 FOREIGN KEY (catalog_branch_assortment_id) REFERENCES public.catalog_branch_assortments(id) ON DELETE RESTRICT;


--
-- Name: cash_sessions fk_rails_361c6ab211; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_sessions
    ADD CONSTRAINT fk_rails_361c6ab211 FOREIGN KEY (custodian_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_consequences fk_rails_37e23614f9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_consequences
    ADD CONSTRAINT fk_rails_37e23614f9 FOREIGN KEY (order_cancellation_case_id) REFERENCES public.order_cancellation_cases(id) ON DELETE RESTRICT;


--
-- Name: preparation_tickets fk_rails_38a07d780e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_tickets
    ADD CONSTRAINT fk_rails_38a07d780e FOREIGN KEY (completed_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: cash_discrepancies fk_rails_39afaf791d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discrepancies
    ADD CONSTRAINT fk_rails_39afaf791d FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: solid_queue_failed_executions fk_rails_39bbc7a631; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_failed_executions
    ADD CONSTRAINT fk_rails_39bbc7a631 FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: daily_closing_reports fk_rails_39e61971ca; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_closing_reports
    ADD CONSTRAINT fk_rails_39e61971ca FOREIGN KEY (prepared_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_cases fk_rails_3aa59ca28b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_cases
    ADD CONSTRAINT fk_rails_3aa59ca28b FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: preparation_settlement_contexts fk_rails_3b7fb5d2cf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_settlement_contexts
    ADD CONSTRAINT fk_rails_3b7fb5d2cf FOREIGN KEY (payment_attempt_id) REFERENCES public.payment_attempts(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_fences fk_rails_3b82a92d3b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_fences
    ADD CONSTRAINT fk_rails_3b82a92d3b FOREIGN KEY (order_cancellation_case_id) REFERENCES public.order_cancellation_cases(id) ON DELETE RESTRICT;


--
-- Name: preparation_settlement_contexts fk_rails_3ddfb298af; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_settlement_contexts
    ADD CONSTRAINT fk_rails_3ddfb298af FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: workforce_access_invitations fk_rails_3e3c5e1219; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_access_invitations
    ADD CONSTRAINT fk_rails_3e3c5e1219 FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_cases fk_rails_3e50ce3c3e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_cases
    ADD CONSTRAINT fk_rails_3e50ce3c3e FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: user_employee_links fk_rails_3fbc788a78; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT fk_rails_3fbc788a78 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: operations_print_jobs fk_rails_41dd71ee86; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_jobs
    ADD CONSTRAINT fk_rails_41dd71ee86 FOREIGN KEY (requested_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: business_webauthn_credentials fk_rails_4227828592; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_webauthn_credentials
    ADD CONSTRAINT fk_rails_4227828592 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: cash_handovers fk_rails_465dd84f75; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_handovers
    ADD CONSTRAINT fk_rails_465dd84f75 FOREIGN KEY (outgoing_cash_session_id) REFERENCES public.cash_sessions(id) ON DELETE RESTRICT;


--
-- Name: order_cancellation_cases fk_rails_46f46995f5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_cancellation_cases
    ADD CONSTRAINT fk_rails_46f46995f5 FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: business_webauthn_accounts fk_rails_478c589896; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_webauthn_accounts
    ADD CONSTRAINT fk_rails_478c589896 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_transition_contexts fk_rails_47c1511a9e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_transition_contexts
    ADD CONSTRAINT fk_rails_47c1511a9e FOREIGN KEY (preparation_dispatch_id) REFERENCES public.preparation_dispatches(id) ON DELETE RESTRICT;


--
-- Name: business_action_assurances fk_rails_48d718ed70; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_action_assurances
    ADD CONSTRAINT fk_rails_48d718ed70 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: operations_print_jobs fk_rails_49d0c8da29; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_jobs
    ADD CONSTRAINT fk_rails_49d0c8da29 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: platform_notification_email_deliveries fk_rails_4a4a8c2233; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_notification_email_deliveries
    ADD CONSTRAINT fk_rails_4a4a8c2233 FOREIGN KEY (platform_notification_id) REFERENCES public.platform_notifications(id) ON DELETE RESTRICT;


--
-- Name: solid_queue_blocked_executions fk_rails_4cd34e2228; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_blocked_executions
    ADD CONSTRAINT fk_rails_4cd34e2228 FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: payment_settlement_transition_contexts fk_rails_4d5e7a7d9f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_settlement_transition_contexts
    ADD CONSTRAINT fk_rails_4d5e7a7d9f FOREIGN KEY (audit_event_id) REFERENCES public.audit_events(id) ON DELETE RESTRICT;


--
-- Name: preparation_settlement_contexts fk_rails_4ed08a6f97; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_settlement_contexts
    ADD CONSTRAINT fk_rails_4ed08a6f97 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: cash_counts fk_rails_502e641448; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_counts
    ADD CONSTRAINT fk_rails_502e641448 FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: cash_handovers fk_rails_50421d0ef4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_handovers
    ADD CONSTRAINT fk_rails_50421d0ef4 FOREIGN KEY (incoming_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: order_table_reference_changes fk_rails_51acc7ee86; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_table_reference_changes
    ADD CONSTRAINT fk_rails_51acc7ee86 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: catalog_branch_availability_events fk_rails_529ac4c8b9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_availability_events
    ADD CONSTRAINT fk_rails_529ac4c8b9 FOREIGN KEY (catalog_variant_id) REFERENCES public.product_variants(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_decisions fk_rails_5352921c01; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_decisions
    ADD CONSTRAINT fk_rails_5352921c01 FOREIGN KEY (payment_id) REFERENCES public.payments(id);


--
-- Name: owner_authentication_sessions fk_rails_53db9fdbdd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_authentication_sessions
    ADD CONSTRAINT fk_rails_53db9fdbdd FOREIGN KEY (owner_identity_id) REFERENCES public.owner_identities(id) ON DELETE RESTRICT;


--
-- Name: payment_refund_execution_attempts fk_rails_5475a86f86; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refund_execution_attempts
    ADD CONSTRAINT fk_rails_5475a86f86 FOREIGN KEY (payment_id) REFERENCES public.payments(id);


--
-- Name: platform_root_webauthn_credentials fk_rails_55a5a788de; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_webauthn_credentials
    ADD CONSTRAINT fk_rails_55a5a788de FOREIGN KEY (platform_root_identity_id) REFERENCES public.platform_root_identities(id) ON DELETE RESTRICT;


--
-- Name: cash_handovers fk_rails_58da2025f1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_handovers
    ADD CONSTRAINT fk_rails_58da2025f1 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: payment_settlement_transition_contexts fk_rails_5fa3b7a7ea; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_settlement_transition_contexts
    ADD CONSTRAINT fk_rails_5fa3b7a7ea FOREIGN KEY (payment_id) REFERENCES public.payments(id) ON DELETE RESTRICT;


--
-- Name: platform_root_webauthn_ceremonies fk_rails_5fdce62b10; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_webauthn_ceremonies
    ADD CONSTRAINT fk_rails_5fdce62b10 FOREIGN KEY (platform_root_identity_id) REFERENCES public.platform_root_identities(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_consequences fk_rails_60dc56dced; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_consequences
    ADD CONSTRAINT fk_rails_60dc56dced FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: order_operational_case_events fk_rails_6102efefef; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_operational_case_events
    ADD CONSTRAINT fk_rails_6102efefef FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: cash_handovers fk_rails_61e6e20071; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_handovers
    ADD CONSTRAINT fk_rails_61e6e20071 FOREIGN KEY (outgoing_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_settlement_contexts fk_rails_6542e34cef; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_settlement_contexts
    ADD CONSTRAINT fk_rails_6542e34cef FOREIGN KEY (payment_id) REFERENCES public.payments(id) ON DELETE RESTRICT;


--
-- Name: payment_review_cases fk_rails_65694b8bc2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_review_cases
    ADD CONSTRAINT fk_rails_65694b8bc2 FOREIGN KEY (order_id) REFERENCES public.orders(id);


--
-- Name: workforce_access_invitations fk_rails_66402b5d14; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_access_invitations
    ADD CONSTRAINT fk_rails_66402b5d14 FOREIGN KEY (invited_by_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: operations_print_jobs fk_rails_66c3bee5a8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_jobs
    ADD CONSTRAINT fk_rails_66c3bee5a8 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_fences fk_rails_67bb40550f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_fences
    ADD CONSTRAINT fk_rails_67bb40550f FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: preparation_tickets fk_rails_6a3122d39f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_tickets
    ADD CONSTRAINT fk_rails_6a3122d39f FOREIGN KEY (preparation_dispatch_id) REFERENCES public.preparation_dispatches(id) ON DELETE RESTRICT;


--
-- Name: payments fk_rails_6af949464b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT fk_rails_6af949464b FOREIGN KEY (order_id) REFERENCES public.orders(id);


--
-- Name: cash_movement_authorizations fk_rails_6cff40fa24; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movement_authorizations
    ADD CONSTRAINT fk_rails_6cff40fa24 FOREIGN KEY (executed_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: workforce_access_invitations fk_rails_6dfce1c524; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_access_invitations
    ADD CONSTRAINT fk_rails_6dfce1c524 FOREIGN KEY (created_role_assignment_id) REFERENCES public.role_assignments(id) ON DELETE RESTRICT;


--
-- Name: preparation_dispatches fk_rails_6f77de6a4b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatches
    ADD CONSTRAINT fk_rails_6f77de6a4b FOREIGN KEY (payment_id) REFERENCES public.payments(id);


--
-- Name: catalog_branch_availability_events fk_rails_709d05796e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_availability_events
    ADD CONSTRAINT fk_rails_709d05796e FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: cash_movements fk_rails_710cb06806; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT fk_rails_710cb06806 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: order_operational_case_events fk_rails_72cdc3da91; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_operational_case_events
    ADD CONSTRAINT fk_rails_72cdc3da91 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: brand_owner_memberships fk_rails_73b5259eee; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.brand_owner_memberships
    ADD CONSTRAINT fk_rails_73b5259eee FOREIGN KEY (owner_invitation_id) REFERENCES public.owner_invitations(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoffs fk_rails_74ce774dc2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoffs
    ADD CONSTRAINT fk_rails_74ce774dc2 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: cash_drawers fk_rails_770e478c5e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_drawers
    ADD CONSTRAINT fk_rails_770e478c5e FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: business_action_assurances fk_rails_77271be327; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_action_assurances
    ADD CONSTRAINT fk_rails_77271be327 FOREIGN KEY (ceremony_id) REFERENCES public.business_webauthn_ceremonies(id) ON DELETE RESTRICT;


--
-- Name: cash_discrepancies fk_rails_7733c20253; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discrepancies
    ADD CONSTRAINT fk_rails_7733c20253 FOREIGN KEY (cash_count_id) REFERENCES public.cash_counts(id) ON DELETE RESTRICT;


--
-- Name: preparation_execution_receipts fk_rails_780c552a11; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_execution_receipts
    ADD CONSTRAINT fk_rails_780c552a11 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: payment_review_cases fk_rails_785a2135a3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_review_cases
    ADD CONSTRAINT fk_rails_785a2135a3 FOREIGN KEY (payment_id) REFERENCES public.payments(id);


--
-- Name: payment_refund_execution_attempts fk_rails_79de714977; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refund_execution_attempts
    ADD CONSTRAINT fk_rails_79de714977 FOREIGN KEY (payment_refund_id) REFERENCES public.payment_refunds(id) ON DELETE RESTRICT;


--
-- Name: cash_counts fk_rails_7b6bd572dd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_counts
    ADD CONSTRAINT fk_rails_7b6bd572dd FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: solid_queue_batch_executions fk_rails_7c5e073422; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batch_executions
    ADD CONSTRAINT fk_rails_7c5e073422 FOREIGN KEY (batch_id) REFERENCES public.solid_queue_batches(id) ON DELETE CASCADE;


--
-- Name: cash_sessions fk_rails_7c62b3a871; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_sessions
    ADD CONSTRAINT fk_rails_7c62b3a871 FOREIGN KEY (closed_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_items fk_rails_7cc68ff7be; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_items
    ADD CONSTRAINT fk_rails_7cc68ff7be FOREIGN KEY (source_order_item_id) REFERENCES public.order_items(id) ON DELETE RESTRICT;


--
-- Name: owner_invitations fk_rails_7ec9695a63; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_invitations
    ADD CONSTRAINT fk_rails_7ec9695a63 FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: operations_print_jobs fk_rails_7fa7d68496; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_jobs
    ADD CONSTRAINT fk_rails_7fa7d68496 FOREIGN KEY (original_print_job_id) REFERENCES public.operations_print_jobs(id) ON DELETE RESTRICT;


--
-- Name: solid_queue_ready_executions fk_rails_81fcbd66af; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_ready_executions
    ADD CONSTRAINT fk_rails_81fcbd66af FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: cash_handovers fk_rails_8487f8545c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_handovers
    ADD CONSTRAINT fk_rails_8487f8545c FOREIGN KEY (incoming_cash_session_id) REFERENCES public.cash_sessions(id) ON DELETE RESTRICT;


--
-- Name: owner_recovery_grants fk_rails_857b58135f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_recovery_grants
    ADD CONSTRAINT fk_rails_857b58135f FOREIGN KEY (authorized_by_root_id) REFERENCES public.platform_root_identities(id) ON DELETE RESTRICT;


--
-- Name: cash_discrepancies fk_rails_87923e7ed3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discrepancies
    ADD CONSTRAINT fk_rails_87923e7ed3 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: workforce_invitation_delegations fk_rails_89332f77da; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_invitation_delegations
    ADD CONSTRAINT fk_rails_89332f77da FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: preparation_execution_receipts fk_rails_8b1628a979; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_execution_receipts
    ADD CONSTRAINT fk_rails_8b1628a979 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: owner_webauthn_ceremonies fk_rails_8bf7f61f9e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_webauthn_ceremonies
    ADD CONSTRAINT fk_rails_8bf7f61f9e FOREIGN KEY (owner_recovery_grant_id) REFERENCES public.owner_recovery_grants(id) ON DELETE RESTRICT;


--
-- Name: workforce_access_invitations fk_rails_8ded2e3605; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_access_invitations
    ADD CONSTRAINT fk_rails_8ded2e3605 FOREIGN KEY (created_user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_consequences fk_rails_8dee633f46; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_consequences
    ADD CONSTRAINT fk_rails_8dee633f46 FOREIGN KEY (preparation_item_id) REFERENCES public.preparation_items(id) ON DELETE RESTRICT;


--
-- Name: payment_refund_approvals fk_rails_8df72f5a39; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refund_approvals
    ADD CONSTRAINT fk_rails_8df72f5a39 FOREIGN KEY (payment_refund_id) REFERENCES public.payment_refunds(id) ON DELETE RESTRICT;


--
-- Name: cash_counts fk_rails_8eee0c59b1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_counts
    ADD CONSTRAINT fk_rails_8eee0c59b1 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: preparation_tickets fk_rails_927fcbaed0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_tickets
    ADD CONSTRAINT fk_rails_927fcbaed0 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: brand_owner_memberships fk_rails_95fb9e90a1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.brand_owner_memberships
    ADD CONSTRAINT fk_rails_95fb9e90a1 FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: owner_recovery_grants fk_rails_962c6c6e9d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_recovery_grants
    ADD CONSTRAINT fk_rails_962c6c6e9d FOREIGN KEY (membership_proposal_id) REFERENCES public.owner_membership_proposals(id) ON DELETE RESTRICT;


--
-- Name: order_table_reference_changes fk_rails_97141eb33b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_table_reference_changes
    ADD CONSTRAINT fk_rails_97141eb33b FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoffs fk_rails_9bfe69c1cb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoffs
    ADD CONSTRAINT fk_rails_9bfe69c1cb FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: catalog_branch_availability_events fk_rails_9c0f10f8ac; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_availability_events
    ADD CONSTRAINT fk_rails_9c0f10f8ac FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: preparation_transition_contexts fk_rails_9c2449d9ed; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_transition_contexts
    ADD CONSTRAINT fk_rails_9c2449d9ed FOREIGN KEY (outbox_event_id) REFERENCES public.outbox_events(id) ON DELETE RESTRICT;


--
-- Name: solid_queue_claimed_executions fk_rails_9cfe4d4944; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_claimed_executions
    ADD CONSTRAINT fk_rails_9cfe4d4944 FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: preparation_execution_receipts fk_rails_9d4456b232; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_execution_receipts
    ADD CONSTRAINT fk_rails_9d4456b232 FOREIGN KEY (preparation_ticket_id) REFERENCES public.preparation_tickets(id) ON DELETE RESTRICT;


--
-- Name: owner_webauthn_ceremonies fk_rails_9d579a3a81; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_webauthn_ceremonies
    ADD CONSTRAINT fk_rails_9d579a3a81 FOREIGN KEY (owner_identity_id) REFERENCES public.owner_identities(id) ON DELETE RESTRICT;


--
-- Name: business_action_assurances fk_rails_9ef55a9ebe; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_action_assurances
    ADD CONSTRAINT fk_rails_9ef55a9ebe FOREIGN KEY (session_id) REFERENCES public.authentication_sessions(id) ON DELETE RESTRICT;


--
-- Name: cash_movements fk_rails_a075d2085d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT fk_rails_a075d2085d FOREIGN KEY (cash_session_id) REFERENCES public.cash_sessions(id) ON DELETE RESTRICT;


--
-- Name: business_webauthn_ceremonies fk_rails_a44d8069ea; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_webauthn_ceremonies
    ADD CONSTRAINT fk_rails_a44d8069ea FOREIGN KEY (session_id) REFERENCES public.authentication_sessions(id) ON DELETE RESTRICT;


--
-- Name: business_authentication_events fk_rails_a5617312ac; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_authentication_events
    ADD CONSTRAINT fk_rails_a5617312ac FOREIGN KEY (session_id) REFERENCES public.authentication_sessions(id) ON DELETE RESTRICT;


--
-- Name: cash_discrepancies fk_rails_a63d813ff6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discrepancies
    ADD CONSTRAINT fk_rails_a63d813ff6 FOREIGN KEY (disposed_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: business_webauthn_ceremonies fk_rails_aa64f2846d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_webauthn_ceremonies
    ADD CONSTRAINT fk_rails_aa64f2846d FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_remakes fk_rails_aa92cdbae4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT fk_rails_aa92cdbae4 FOREIGN KEY (original_preparation_item_id) REFERENCES public.preparation_items(id) ON DELETE RESTRICT;


--
-- Name: preparation_remakes fk_rails_abd23d42ab; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT fk_rails_abd23d42ab FOREIGN KEY (order_cancellation_case_id) REFERENCES public.order_cancellation_cases(id) ON DELETE RESTRICT;


--
-- Name: daily_closing_reports fk_rails_ad32553fbe; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_closing_reports
    ADD CONSTRAINT fk_rails_ad32553fbe FOREIGN KEY (supersedes_report_id) REFERENCES public.daily_closing_reports(id) ON DELETE RESTRICT;


--
-- Name: preparation_dispatch_attempts fk_rails_ad9ad25256; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_attempts
    ADD CONSTRAINT fk_rails_ad9ad25256 FOREIGN KEY (outbox_event_id) REFERENCES public.outbox_events(id) ON DELETE RESTRICT;


--
-- Name: business_action_assurances fk_rails_adf742fa77; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_action_assurances
    ADD CONSTRAINT fk_rails_adf742fa77 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: business_webauthn_ceremonies fk_rails_aec291374c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_webauthn_ceremonies
    ADD CONSTRAINT fk_rails_aec291374c FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: preparation_items fk_rails_b148350c9e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_items
    ADD CONSTRAINT fk_rails_b148350c9e FOREIGN KEY (completed_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: business_authentication_events fk_rails_b2395ac77d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_authentication_events
    ADD CONSTRAINT fk_rails_b2395ac77d FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: cash_movement_authorizations fk_rails_b37fabb482; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movement_authorizations
    ADD CONSTRAINT fk_rails_b37fabb482 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: platform_support_access_grants fk_rails_b4f084c850; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_support_access_grants
    ADD CONSTRAINT fk_rails_b4f084c850 FOREIGN KEY (requested_by_root_id) REFERENCES public.platform_root_identities(id) ON DELETE RESTRICT;


--
-- Name: business_action_assurances fk_rails_b5cd2dd9af; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_action_assurances
    ADD CONSTRAINT fk_rails_b5cd2dd9af FOREIGN KEY (credential_id) REFERENCES public.business_webauthn_credentials(id) ON DELETE RESTRICT;


--
-- Name: business_webauthn_ceremonies fk_rails_b5ee1a85b7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_webauthn_ceremonies
    ADD CONSTRAINT fk_rails_b5ee1a85b7 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_beneficiary_contexts fk_rails_b6d97cd8b4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_beneficiary_contexts
    ADD CONSTRAINT fk_rails_b6d97cd8b4 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: payment_attempts fk_rails_b75e38e353; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_attempts
    ADD CONSTRAINT fk_rails_b75e38e353 FOREIGN KEY (payment_id) REFERENCES public.payments(id);


--
-- Name: order_table_reference_changes fk_rails_b7ce809cf3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_table_reference_changes
    ADD CONSTRAINT fk_rails_b7ce809cf3 FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: owner_recovery_grants fk_rails_b8c39e3772; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_recovery_grants
    ADD CONSTRAINT fk_rails_b8c39e3772 FOREIGN KEY (owner_identity_id) REFERENCES public.owner_identities(id) ON DELETE RESTRICT;


--
-- Name: preparation_dispatch_quarantines fk_rails_b8f35bd8df; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_quarantines
    ADD CONSTRAINT fk_rails_b8f35bd8df FOREIGN KEY (preparation_dispatch_id) REFERENCES public.preparation_dispatches(id) ON DELETE RESTRICT;


--
-- Name: owner_invitations fk_rails_ba0b2cc25c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_invitations
    ADD CONSTRAINT fk_rails_ba0b2cc25c FOREIGN KEY (membership_proposal_id) REFERENCES public.owner_membership_proposals(id) ON DELETE RESTRICT;


--
-- Name: preparation_remakes fk_rails_bb0035a573; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT fk_rails_bb0035a573 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: solid_queue_batch_executions fk_rails_bc9f981155; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batch_executions
    ADD CONSTRAINT fk_rails_bc9f981155 FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: payment_refund_approvals fk_rails_bd5fa51541; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refund_approvals
    ADD CONSTRAINT fk_rails_bd5fa51541 FOREIGN KEY (payment_id) REFERENCES public.payments(id);


--
-- Name: preparation_cancellation_fences fk_rails_c018833922; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_fences
    ADD CONSTRAINT fk_rails_c018833922 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: authentication_sessions fk_rails_c1fb4ea59f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.authentication_sessions
    ADD CONSTRAINT fk_rails_c1fb4ea59f FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_evidence fk_rails_c219fb95de; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_evidence
    ADD CONSTRAINT fk_rails_c219fb95de FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: solid_queue_scheduled_executions fk_rails_c4316f352d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_scheduled_executions
    ADD CONSTRAINT fk_rails_c4316f352d FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: payment_reconciliation_evidence fk_rails_c512c71200; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_evidence
    ADD CONSTRAINT fk_rails_c512c71200 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: cash_counts fk_rails_c5a0932f31; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_counts
    ADD CONSTRAINT fk_rails_c5a0932f31 FOREIGN KEY (cash_session_id) REFERENCES public.cash_sessions(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_evidence fk_rails_c62a9cb2a6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_evidence
    ADD CONSTRAINT fk_rails_c62a9cb2a6 FOREIGN KEY (payment_id) REFERENCES public.payments(id);


--
-- Name: order_operational_case_events fk_rails_c633b4e19c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_operational_case_events
    ADD CONSTRAINT fk_rails_c633b4e19c FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_decisions fk_rails_c6b142402c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_decisions
    ADD CONSTRAINT fk_rails_c6b142402c FOREIGN KEY (payment_reconciliation_case_id) REFERENCES public.payment_reconciliation_cases(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoffs fk_rails_c7abcba86a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoffs
    ADD CONSTRAINT fk_rails_c7abcba86a FOREIGN KEY (ready_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: cash_sessions fk_rails_c94b826b9d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_sessions
    ADD CONSTRAINT fk_rails_c94b826b9d FOREIGN KEY (previous_cash_session_id) REFERENCES public.cash_sessions(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_evidence fk_rails_c983222a85; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_evidence
    ADD CONSTRAINT fk_rails_c983222a85 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: order_cancellation_cases fk_rails_c99dda685c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_cancellation_cases
    ADD CONSTRAINT fk_rails_c99dda685c FOREIGN KEY (requested_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_items fk_rails_ca8f7e9b06; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_items
    ADD CONSTRAINT fk_rails_ca8f7e9b06 FOREIGN KEY (started_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: platform_notification_delivery_attempts fk_rails_caa179bf23; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_notification_delivery_attempts
    ADD CONSTRAINT fk_rails_caa179bf23 FOREIGN KEY (platform_notification_email_delivery_id) REFERENCES public.platform_notification_email_deliveries(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoff_events fk_rails_cab5b98608; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoff_events
    ADD CONSTRAINT fk_rails_cab5b98608 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: payment_refunds fk_rails_cb3902310d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refunds
    ADD CONSTRAINT fk_rails_cb3902310d FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: operations_print_job_events fk_rails_cc0d6c22fb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_job_events
    ADD CONSTRAINT fk_rails_cc0d6c22fb FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: preparation_delivery_contexts fk_rails_ce652ed789; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_delivery_contexts
    ADD CONSTRAINT fk_rails_ce652ed789 FOREIGN KEY (outbox_event_id) REFERENCES public.outbox_events(id) ON DELETE RESTRICT;


--
-- Name: brand_owner_memberships fk_rails_d00867703a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.brand_owner_memberships
    ADD CONSTRAINT fk_rails_d00867703a FOREIGN KEY (owner_identity_id) REFERENCES public.owner_identities(id) ON DELETE RESTRICT;


--
-- Name: order_cancellation_cases fk_rails_d01c4b744a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_cancellation_cases
    ADD CONSTRAINT fk_rails_d01c4b744a FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: workforce_access_invitations fk_rails_d104cdb381; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_access_invitations
    ADD CONSTRAINT fk_rails_d104cdb381 FOREIGN KEY (issued_by_user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoffs fk_rails_d1564ab3ba; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoffs
    ADD CONSTRAINT fk_rails_d1564ab3ba FOREIGN KEY (preparation_ticket_id) REFERENCES public.preparation_tickets(id) ON DELETE RESTRICT;


--
-- Name: platform_root_recovery_materials fk_rails_d168fbbc16; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_recovery_materials
    ADD CONSTRAINT fk_rails_d168fbbc16 FOREIGN KEY (platform_root_identity_id) REFERENCES public.platform_root_identities(id) ON DELETE RESTRICT;


--
-- Name: cash_movement_authorizations fk_rails_d2cb1f3e80; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movement_authorizations
    ADD CONSTRAINT fk_rails_d2cb1f3e80 FOREIGN KEY (cash_session_id) REFERENCES public.cash_sessions(id) ON DELETE RESTRICT;


--
-- Name: order_cancellation_cases fk_rails_d34c5da6bb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_cancellation_cases
    ADD CONSTRAINT fk_rails_d34c5da6bb FOREIGN KEY (executed_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: cash_sessions fk_rails_d407cbbc4d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_sessions
    ADD CONSTRAINT fk_rails_d407cbbc4d FOREIGN KEY (cash_drawer_id) REFERENCES public.cash_drawers(id) ON DELETE RESTRICT;


--
-- Name: catalog_branch_availability_events fk_rails_d443d8be54; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.catalog_branch_availability_events
    ADD CONSTRAINT fk_rails_d443d8be54 FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: operations_print_job_events fk_rails_d4d2f2f38d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_job_events
    ADD CONSTRAINT fk_rails_d4d2f2f38d FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: role_assignments fk_rails_d5d049f535; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT fk_rails_d5d049f535 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoff_events fk_rails_d6117ca6fd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoff_events
    ADD CONSTRAINT fk_rails_d6117ca6fd FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: users fk_rails_d7b9ff90af; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT fk_rails_d7b9ff90af FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: business_authentication_events fk_rails_da3b990cb6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_authentication_events
    ADD CONSTRAINT fk_rails_da3b990cb6 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_cases fk_rails_da95a9c4f0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_cases
    ADD CONSTRAINT fk_rails_da95a9c4f0 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: owner_webauthn_credentials fk_rails_db2ae9ee23; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_webauthn_credentials
    ADD CONSTRAINT fk_rails_db2ae9ee23 FOREIGN KEY (owner_recovery_grant_id) REFERENCES public.owner_recovery_grants(id) ON DELETE RESTRICT;


--
-- Name: daily_closing_reports fk_rails_dc5baea5b1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_closing_reports
    ADD CONSTRAINT fk_rails_dc5baea5b1 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: payment_refunds fk_rails_dc9b845947; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_refunds
    ADD CONSTRAINT fk_rails_dc9b845947 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: preparation_settlement_contexts fk_rails_dcd21f3ada; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_settlement_contexts
    ADD CONSTRAINT fk_rails_dcd21f3ada FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: cash_handovers fk_rails_de6c511ff9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_handovers
    ADD CONSTRAINT fk_rails_de6c511ff9 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: business_authentication_events fk_rails_e0030a5e96; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_authentication_events
    ADD CONSTRAINT fk_rails_e0030a5e96 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_remakes fk_rails_e08a790d10; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT fk_rails_e08a790d10 FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: operations_print_job_events fk_rails_e1074b804a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.operations_print_job_events
    ADD CONSTRAINT fk_rails_e1074b804a FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: order_items fk_rails_e3cb28f071; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT fk_rails_e3cb28f071 FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE RESTRICT;


--
-- Name: cash_movements fk_rails_e594bee8ad; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movements
    ADD CONSTRAINT fk_rails_e594bee8ad FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: preparation_cancellation_consequences fk_rails_e8b8ced80e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_cancellation_consequences
    ADD CONSTRAINT fk_rails_e8b8ced80e FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: owner_membership_proposals fk_rails_e929c38e34; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_membership_proposals
    ADD CONSTRAINT fk_rails_e929c38e34 FOREIGN KEY (governance_policy_id) REFERENCES public.owner_governance_policies(id) ON DELETE RESTRICT;


--
-- Name: platform_root_recovery_approvals fk_rails_e999cb782b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_recovery_approvals
    ADD CONSTRAINT fk_rails_e999cb782b FOREIGN KEY (recovery_request_id) REFERENCES public.platform_root_recovery_requests(id) ON DELETE RESTRICT;


--
-- Name: cash_sessions fk_rails_ea2df8e183; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_sessions
    ADD CONSTRAINT fk_rails_ea2df8e183 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: preparation_handoff_events fk_rails_eaf970db56; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_handoff_events
    ADD CONSTRAINT fk_rails_eaf970db56 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: owner_webauthn_ceremonies fk_rails_ec8d536974; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_webauthn_ceremonies
    ADD CONSTRAINT fk_rails_ec8d536974 FOREIGN KEY (owner_invitation_id) REFERENCES public.owner_invitations(id) ON DELETE RESTRICT;


--
-- Name: cash_movement_authorizations fk_rails_f57e86d180; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_movement_authorizations
    ADD CONSTRAINT fk_rails_f57e86d180 FOREIGN KEY (approved_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: owner_webauthn_credentials fk_rails_f7726cfde1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_webauthn_credentials
    ADD CONSTRAINT fk_rails_f7726cfde1 FOREIGN KEY (owner_identity_id) REFERENCES public.owner_identities(id) ON DELETE RESTRICT;


--
-- Name: preparation_dispatches fk_rails_f784b3fb57; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatches
    ADD CONSTRAINT fk_rails_f784b3fb57 FOREIGN KEY (order_id) REFERENCES public.orders(id);


--
-- Name: platform_root_recovery_requests fk_rails_f8728e5c2b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_root_recovery_requests
    ADD CONSTRAINT fk_rails_f8728e5c2b FOREIGN KEY (platform_root_identity_id) REFERENCES public.platform_root_identities(id) ON DELETE RESTRICT;


--
-- Name: preparation_remakes fk_rails_f95bd80a67; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_remakes
    ADD CONSTRAINT fk_rails_f95bd80a67 FOREIGN KEY (completed_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: preparation_transition_contexts fk_rails_f9beddc07a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_transition_contexts
    ADD CONSTRAINT fk_rails_f9beddc07a FOREIGN KEY (preparation_item_id) REFERENCES public.preparation_items(id) ON DELETE RESTRICT;


--
-- Name: cash_discrepancies fk_rails_fa7c0af398; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discrepancies
    ADD CONSTRAINT fk_rails_fa7c0af398 FOREIGN KEY (cash_session_id) REFERENCES public.cash_sessions(id) ON DELETE RESTRICT;


--
-- Name: bank_transfer_beneficiary_configurations fk_rails_fa7e18c07e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bank_transfer_beneficiary_configurations
    ADD CONSTRAINT fk_rails_fa7e18c07e FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: preparation_execution_receipts fk_rails_fb5fa60e74; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_execution_receipts
    ADD CONSTRAINT fk_rails_fb5fa60e74 FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: platform_support_access_grants fk_rails_fc4ea3ccdc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_support_access_grants
    ADD CONSTRAINT fk_rails_fc4ea3ccdc FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT;


--
-- Name: business_action_assurances fk_rails_fcf29e5348; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.business_action_assurances
    ADD CONSTRAINT fk_rails_fcf29e5348 FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: owner_membership_decisions fk_rails_fd1b83d84d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.owner_membership_decisions
    ADD CONSTRAINT fk_rails_fd1b83d84d FOREIGN KEY (decider_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: cash_drawers fk_rails_ff173157fc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_drawers
    ADD CONSTRAINT fk_rails_ff173157fc FOREIGN KEY (branch_id) REFERENCES public.branches(id) ON DELETE RESTRICT;


--
-- Name: payment_reconciliation_beneficiary_contexts fk_rails_ff965fa04a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_reconciliation_beneficiary_contexts
    ADD CONSTRAINT fk_rails_ff965fa04a FOREIGN KEY (recorded_by_actor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: payment_review_cases fk_review_cases_attempt_payment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_review_cases
    ADD CONSTRAINT fk_review_cases_attempt_payment FOREIGN KEY (payment_attempt_id, payment_id) REFERENCES public.payment_attempts(id, payment_id);


--
-- Name: payment_review_cases fk_review_cases_payment_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_review_cases
    ADD CONSTRAINT fk_review_cases_payment_order FOREIGN KEY (payment_id, order_id) REFERENCES public.payments(id, order_id);


--
-- Name: role_assignments fk_role_assignments_approver_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT fk_role_assignments_approver_organization FOREIGN KEY (approved_by_user_id, organization_id) REFERENCES public.users(id, organization_id) ON DELETE RESTRICT;


--
-- Name: role_assignments fk_role_assignments_branch_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT fk_role_assignments_branch_brand FOREIGN KEY (branch_id, brand_id) REFERENCES public.branches(id, brand_id) ON DELETE RESTRICT;


--
-- Name: role_assignments fk_role_assignments_canonical_organization_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT fk_role_assignments_canonical_organization_brand FOREIGN KEY (organization_id, brand_id) REFERENCES public.organizations(id, brand_id) ON DELETE RESTRICT;


--
-- Name: role_assignments fk_role_assignments_owner_approver; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT fk_role_assignments_owner_approver FOREIGN KEY (approved_by_owner_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: role_assignments fk_role_assignments_owner_terminator; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT fk_role_assignments_owner_terminator FOREIGN KEY (terminated_by_owner_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: role_assignments fk_role_assignments_terminator_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT fk_role_assignments_terminator_organization FOREIGN KEY (terminated_by_user_id, organization_id) REFERENCES public.users(id, organization_id) ON DELETE RESTRICT;


--
-- Name: role_assignments fk_role_assignments_user_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_assignments
    ADD CONSTRAINT fk_role_assignments_user_organization FOREIGN KEY (user_id, organization_id) REFERENCES public.users(id, organization_id) ON DELETE RESTRICT;


--
-- Name: session_mfa_assurances fk_session_mfa_assurances_session_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.session_mfa_assurances
    ADD CONSTRAINT fk_session_mfa_assurances_session_user FOREIGN KEY (session_id, user_id) REFERENCES public.authentication_sessions(id, user_id) ON DELETE RESTRICT;


--
-- Name: session_mfa_assurances fk_session_mfa_assurances_user_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.session_mfa_assurances
    ADD CONSTRAINT fk_session_mfa_assurances_user_organization FOREIGN KEY (user_id, organization_id) REFERENCES public.users(id, organization_id) ON DELETE RESTRICT;


--
-- Name: user_employee_links fk_user_employee_links_approver_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT fk_user_employee_links_approver_organization FOREIGN KEY (approved_by_user_id, organization_id) REFERENCES public.users(id, organization_id) ON DELETE RESTRICT;


--
-- Name: user_employee_links fk_user_employee_links_employee_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT fk_user_employee_links_employee_organization FOREIGN KEY (employee_id, organization_id) REFERENCES public.employees(id, organization_id) ON DELETE RESTRICT;


--
-- Name: user_employee_links fk_user_employee_links_owner_approver; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT fk_user_employee_links_owner_approver FOREIGN KEY (approved_by_owner_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: user_employee_links fk_user_employee_links_owner_terminator; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT fk_user_employee_links_owner_terminator FOREIGN KEY (terminated_by_owner_membership_id) REFERENCES public.brand_owner_memberships(id) ON DELETE RESTRICT;


--
-- Name: user_employee_links fk_user_employee_links_terminator_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT fk_user_employee_links_terminator_organization FOREIGN KEY (terminated_by_user_id, organization_id) REFERENCES public.users(id, organization_id) ON DELETE RESTRICT;


--
-- Name: user_employee_links fk_user_employee_links_user_organization; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_employee_links
    ADD CONSTRAINT fk_user_employee_links_user_organization FOREIGN KEY (user_id, organization_id) REFERENCES public.users(id, organization_id) ON DELETE RESTRICT;


--
-- Name: workforce_invitation_delegations fk_workforce_delegations_branch_scope; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_invitation_delegations
    ADD CONSTRAINT fk_workforce_delegations_branch_scope FOREIGN KEY (branch_id, organization_id, brand_id) REFERENCES public.branches(id, organization_id, brand_id) ON DELETE RESTRICT;


--
-- Name: workforce_invitation_delegations fk_workforce_delegations_manager_scope; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_invitation_delegations
    ADD CONSTRAINT fk_workforce_delegations_manager_scope FOREIGN KEY (manager_user_id, organization_id) REFERENCES public.users(id, organization_id) ON DELETE RESTRICT;


--
-- Name: workforce_invitation_delegations fk_workforce_delegations_organization_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_invitation_delegations
    ADD CONSTRAINT fk_workforce_delegations_organization_brand FOREIGN KEY (organization_id, brand_id) REFERENCES public.organizations(id, brand_id) ON DELETE RESTRICT;


--
-- Name: workforce_access_invitations fk_workforce_invitations_branch_scope; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_access_invitations
    ADD CONSTRAINT fk_workforce_invitations_branch_scope FOREIGN KEY (branch_id, organization_id, brand_id) REFERENCES public.branches(id, organization_id, brand_id) ON DELETE RESTRICT;


--
-- Name: workforce_access_invitations fk_workforce_invitations_organization_brand; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workforce_access_invitations
    ADD CONSTRAINT fk_workforce_invitations_organization_brand FOREIGN KEY (organization_id, brand_id) REFERENCES public.organizations(id, brand_id) ON DELETE RESTRICT;


--
-- Name: organization_audit_events organization_audit_events_organization_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organization_audit_events
    ADD CONSTRAINT organization_audit_events_organization_fk FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE RESTRICT;


--
-- Name: organization_audit_events organization_audit_events_registration_catalog_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organization_audit_events
    ADD CONSTRAINT organization_audit_events_registration_catalog_fk FOREIGN KEY (registration_id, producer_key, event_type, event_version) REFERENCES public.organization_audit_event_catalog(registration_id, producer_key, event_type, event_version) ON DELETE RESTRICT;


--
-- Name: preparation_dispatch_failure_evidence preparation_failure_evidence_attempt_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_failure_evidence
    ADD CONSTRAINT preparation_failure_evidence_attempt_fk FOREIGN KEY (dispatch_attempt_id) REFERENCES public.preparation_dispatch_attempts(id) ON DELETE RESTRICT;


--
-- Name: preparation_dispatch_failure_evidence preparation_failure_evidence_dispatch_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_failure_evidence
    ADD CONSTRAINT preparation_failure_evidence_dispatch_fk FOREIGN KEY (preparation_dispatch_id) REFERENCES public.preparation_dispatches(id) ON DELETE RESTRICT;


--
-- Name: preparation_dispatch_failure_evidence preparation_failure_evidence_event_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.preparation_dispatch_failure_evidence
    ADD CONSTRAINT preparation_failure_evidence_event_fk FOREIGN KEY (outbox_event_id) REFERENCES public.outbox_events(id) ON DELETE RESTRICT;


--
-- AFTER FOUR security supplement: immutable audit registration and ACL
--

REVOKE ALL ON FUNCTION public.prevent_audit_event_mutation() FROM PUBLIC;

INSERT INTO public.organization_audit_event_catalog (
    registration_id, producer_key, event_type, event_version, actor_type,
    system_producer_key, system_producer_version, session_reference_mode,
    target_reference_mode, target_type, correlation_mode, causation_mode,
    idempotency_mode, system_invocation_mode, allowed_outcomes,
    allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
    failure_class, owner_decision_reference, owner_decision_date
) VALUES (
    'a4000000-0000-4000-8000-000000000001'::uuid,
    'workforce.employee_administration',
    'workforce.employee.created',
    1,
    'human',
    NULL,
    NULL,
    'required',
    'required',
    'workforce.employee',
    'required',
    'forbidden',
    'required',
    'forbidden',
    ARRAY['succeeded']::varchar[],
    ARRAY['assurance_reference', 'role_assignment_reference']::varchar[],
    ARRAY['assurance_reference', 'role_assignment_reference']::varchar[],
    1024,
    'security_critical',
    'SECURITY_PROGRAM_2026-12-01_WORKSTREAM_A_EMPLOYEE_CREATED',
    DATE '2026-12-01'
);

INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'a4000000-0000-4000-8000-000000000101'::uuid, 'catalog.commercial_administration', 'catalog.category.changed', 1,
  'human', NULL, NULL, 'required', 'required', 'catalog.category',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_FULL_AUTONOMOUS_IMPLEMENTATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'a4000000-0000-4000-8000-000000000102'::uuid, 'catalog.commercial_administration', 'catalog.product.changed', 1,
  'human', NULL, NULL, 'required', 'required', 'catalog.product',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_FULL_AUTONOMOUS_IMPLEMENTATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'a4000000-0000-4000-8000-000000000103'::uuid, 'catalog.commercial_administration', 'catalog.variant.changed', 1,
  'human', NULL, NULL, 'required', 'required', 'catalog.variant',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_FULL_AUTONOMOUS_IMPLEMENTATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'a4000000-0000-4000-8000-000000000104'::uuid, 'catalog.commercial_administration', 'catalog.modifier_group.changed', 1,
  'human', NULL, NULL, 'required', 'required', 'catalog.modifier_group',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_FULL_AUTONOMOUS_IMPLEMENTATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'a4000000-0000-4000-8000-000000000105'::uuid, 'catalog.commercial_administration', 'catalog.modifier_option.changed', 1,
  'human', NULL, NULL, 'required', 'required', 'catalog.modifier_option',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_FULL_AUTONOMOUS_IMPLEMENTATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'a4000000-0000-4000-8000-000000000106'::uuid, 'catalog.commercial_administration', 'catalog.modifier_application.changed', 1,
  'human', NULL, NULL, 'required', 'required', 'catalog.modifier_application',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_FULL_AUTONOMOUS_IMPLEMENTATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'a4000000-0000-4000-8000-000000000107'::uuid, 'catalog.commercial_administration', 'catalog.price_version.changed', 1,
  'human', NULL, NULL, 'required', 'required', 'catalog.price_version',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_FULL_AUTONOMOUS_IMPLEMENTATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'a4000000-0000-4000-8000-000000000108'::uuid, 'catalog.commercial_administration', 'catalog.branch_assortment.changed', 1,
  'human', NULL, NULL, 'required', 'required', 'catalog.branch_assortment',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_FULL_AUTONOMOUS_IMPLEMENTATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'a4000000-0000-4000-8000-000000000109'::uuid, 'catalog.commercial_administration', 'catalog.branch_menu.changed', 1,
  'human', NULL, NULL, 'required', 'required', 'catalog.branch_menu',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'before_state', 'after_state', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_FULL_AUTONOMOUS_IMPLEMENTATION_2026-12-03', DATE '2026-12-03'
);

INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'b4000000-0000-4000-8000-000000000101'::uuid, 'catalog.commercial_administration', 'catalog.category.changed', 2,
  'human', NULL, NULL, 'required', 'required', 'catalog.category',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'b4000000-0000-4000-8000-000000000102'::uuid, 'catalog.commercial_administration', 'catalog.product.changed', 2,
  'human', NULL, NULL, 'required', 'required', 'catalog.product',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'b4000000-0000-4000-8000-000000000103'::uuid, 'catalog.commercial_administration', 'catalog.variant.changed', 2,
  'human', NULL, NULL, 'required', 'required', 'catalog.variant',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'b4000000-0000-4000-8000-000000000104'::uuid, 'catalog.commercial_administration', 'catalog.modifier_group.changed', 2,
  'human', NULL, NULL, 'required', 'required', 'catalog.modifier_group',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'b4000000-0000-4000-8000-000000000105'::uuid, 'catalog.commercial_administration', 'catalog.modifier_option.changed', 2,
  'human', NULL, NULL, 'required', 'required', 'catalog.modifier_option',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'b4000000-0000-4000-8000-000000000106'::uuid, 'catalog.commercial_administration', 'catalog.modifier_application.changed', 2,
  'human', NULL, NULL, 'required', 'required', 'catalog.modifier_application',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'b4000000-0000-4000-8000-000000000107'::uuid, 'catalog.commercial_administration', 'catalog.price_version.changed', 2,
  'human', NULL, NULL, 'required', 'required', 'catalog.price_version',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'b4000000-0000-4000-8000-000000000108'::uuid, 'catalog.commercial_administration', 'catalog.branch_assortment.changed', 2,
  'human', NULL, NULL, 'required', 'required', 'catalog.branch_assortment',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03', DATE '2026-12-03'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'b4000000-0000-4000-8000-000000000109'::uuid, 'catalog.commercial_administration', 'catalog.branch_menu.changed', 2,
  'human', NULL, NULL, 'required', 'required', 'catalog.branch_menu',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  ARRAY['operation', 'brand_reference', 'branch_reference', 'capability', 'assurance_reference', 'role_assignment_reference', 'mutation_attempt_id', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reason']::varchar[],
  8192, 'security_critical', 'POS_2C_SECURITY_BOUNDARY_REMEDIATION_2026-12-03', DATE '2026-12-03'
);

INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000201'::uuid, 'orders.pos_operations', 'orders.order.created', 1,
  'human', NULL, NULL, 'required', 'required', 'orders.order',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2D_POST_MERGE_CORRECTIVE_2026-12-04', DATE '2026-12-04'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000202'::uuid, 'orders.pos_operations', 'orders.order.item_added', 1,
  'human', NULL, NULL, 'required', 'required', 'orders.order',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2D_POST_MERGE_CORRECTIVE_2026-12-04', DATE '2026-12-04'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000203'::uuid, 'orders.pos_operations', 'orders.order.item_quantity_changed', 1,
  'human', NULL, NULL, 'required', 'required', 'orders.order',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2D_POST_MERGE_CORRECTIVE_2026-12-04', DATE '2026-12-04'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000204'::uuid, 'orders.pos_operations', 'orders.order.item_removed', 1,
  'human', NULL, NULL, 'required', 'required', 'orders.order',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2D_POST_MERGE_CORRECTIVE_2026-12-04', DATE '2026-12-04'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000205'::uuid, 'orders.pos_operations', 'orders.order.draft_repriced', 1,
  'human', NULL, NULL, 'required', 'required', 'orders.order',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2D_POST_MERGE_CORRECTIVE_2026-12-04', DATE '2026-12-04'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000206'::uuid, 'orders.pos_operations', 'orders.order.confirmed', 1,
  'human', NULL, NULL, 'required', 'required', 'orders.order',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2D_POST_MERGE_CORRECTIVE_2026-12-04', DATE '2026-12-04'
);

INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000301'::uuid, 'payments.pos_operations', 'payments.settlement.confirmed', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.payment_attempt',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'payment_attempt_reference', 'method', 'amount', 'currency_code', 'preparation_dispatch_reference', 'payment_review_case_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'payment_attempt_reference', 'method', 'amount', 'currency_code', 'preparation_dispatch_reference', 'payment_review_case_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000302'::uuid, 'payments.pos_operations', 'payments.settlement.amount_mismatch', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.payment_attempt',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['rejected']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'payment_attempt_reference', 'method', 'amount', 'currency_code', 'preparation_dispatch_reference', 'payment_review_case_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'payment_attempt_reference', 'method', 'amount', 'currency_code', 'preparation_dispatch_reference', 'payment_review_case_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000303'::uuid, 'payments.pos_operations', 'payments.settlement.late_success_recorded', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.payment_attempt',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'payment_attempt_reference', 'method', 'amount', 'currency_code', 'preparation_dispatch_reference', 'payment_review_case_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'payment_attempt_reference', 'method', 'amount', 'currency_code', 'preparation_dispatch_reference', 'payment_review_case_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);

INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000304'::uuid, 'payments.reconciliation', 'payments.reconciliation.evidence_recorded', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.reconciliation_case',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'reconciliation_case_reference', 'evidence_reference', 'source_type', 'classification', 'amount', 'currency_code', 'external_reference_digest', 'reason_digest', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'reconciliation_case_reference', 'evidence_reference', 'source_type', 'classification', 'amount', 'currency_code', 'external_reference_digest', 'reason_digest', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000305'::uuid, 'payments.reconciliation', 'payments.reconciliation.approved', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.reconciliation_case',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'reconciliation_case_reference', 'evidence_reference', 'source_type', 'classification', 'amount', 'currency_code', 'external_reference_digest', 'reason_digest', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'reconciliation_case_reference', 'evidence_reference', 'source_type', 'classification', 'amount', 'currency_code', 'external_reference_digest', 'reason_digest', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000306'::uuid, 'payments.reconciliation', 'payments.reconciliation.rejected', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.reconciliation_case',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'reconciliation_case_reference', 'evidence_reference', 'source_type', 'classification', 'amount', 'currency_code', 'external_reference_digest', 'reason_digest', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'reconciliation_case_reference', 'evidence_reference', 'source_type', 'classification', 'amount', 'currency_code', 'external_reference_digest', 'reason_digest', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000307'::uuid, 'payments.reconciliation', 'payments.reconciliation.reopened', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.reconciliation_case',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'reconciliation_case_reference', 'evidence_reference', 'source_type', 'classification', 'amount', 'currency_code', 'external_reference_digest', 'reason_digest', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'reconciliation_case_reference', 'evidence_reference', 'source_type', 'classification', 'amount', 'currency_code', 'external_reference_digest', 'reason_digest', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);

INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000308'::uuid, 'payments.pos_operations', 'payments.bank_settlement.confirmed', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.payment_attempt',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'payment_attempt_reference', 'method', 'amount', 'currency_code', 'preparation_dispatch_reference', 'payment_review_case_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reconciliation_case_reference']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'payment_attempt_reference', 'method', 'amount', 'currency_code', 'preparation_dispatch_reference', 'payment_review_case_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest', 'reconciliation_case_reference']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);

INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000309'::uuid, 'payments.refunds', 'payments.refund.requested', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.refund',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000310'::uuid, 'payments.refunds', 'payments.refund.approved', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.refund',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000311'::uuid, 'payments.refunds', 'payments.refund.execution_succeeded', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.refund',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000312'::uuid, 'payments.refunds', 'payments.refund.execution_failed', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.refund',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c4000000-0000-4000-8000-000000000313'::uuid, 'payments.refunds', 'payments.refund.execution_pending', 1,
  'human', NULL, NULL, 'required', 'required', 'payments.refund',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'order_reference', 'payment_reference', 'refund_reference', 'amount', 'currency_code', 'refund_method', 'execution_attempt_reference', 'evidence_digest', 'external_reference_digest', 'failure_code', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2F_FULL_AUTONOMOUS_DELIVERY_2026-12-05', DATE '2026-12-05'
);

INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c5000000-0000-4000-8000-000000000201'::uuid,
  'preparation.dispatch_consumer', 'preparation.ticket.created', 1, 'system',
  'preparation.dispatch_consumer', 1, 'forbidden',
  'required', 'preparation.ticket', 'required', 'required',
  'required', 'required', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'dispatch_reference', 'outbox_event_reference', 'order_reference', 'source_snapshot_fingerprint', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'dispatch_reference', 'outbox_event_reference', 'order_reference', 'source_snapshot_fingerprint', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2E_PREPARATION_EXECUTION_2026-12-05', DATE '2026-12-05'
);

INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c5000000-0000-4000-8000-000000000202'::uuid, 'preparation.pos_operations', 'preparation.item.started',
  1, 'human', NULL, NULL, 'required', 'required', 'preparation.item',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'ticket_reference', 'item_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'idempotency_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'ticket_reference', 'item_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'idempotency_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2E_PREPARATION_EXECUTION_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c5000000-0000-4000-8000-000000000203'::uuid, 'preparation.pos_operations', 'preparation.item.completed',
  1, 'human', NULL, NULL, 'required', 'required', 'preparation.item',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'ticket_reference', 'item_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'idempotency_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'ticket_reference', 'item_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'idempotency_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2E_PREPARATION_EXECUTION_2026-12-05', DATE '2026-12-05'
);
INSERT INTO public.organization_audit_event_catalog (
  registration_id, producer_key, event_type, event_version, actor_type,
  system_producer_key, system_producer_version, session_reference_mode,
  target_reference_mode, target_type, correlation_mode, causation_mode,
  idempotency_mode, system_invocation_mode, allowed_outcomes,
  allowed_metadata_keys, required_metadata_keys, metadata_max_bytes,
  failure_class, owner_decision_reference, owner_decision_date
) VALUES (
  'c5000000-0000-4000-8000-000000000204'::uuid, 'preparation.pos_operations', 'preparation.ticket.completed',
  1, 'human', NULL, NULL, 'required', 'required', 'preparation.ticket',
  'required', 'forbidden', 'required', 'forbidden', ARRAY['succeeded']::varchar[],
  ARRAY['operation', 'branch_reference', 'ticket_reference', 'item_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'idempotency_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  ARRAY['operation', 'branch_reference', 'ticket_reference', 'item_reference', 'capability', 'authority_kind', 'role_assignment_reference', 'employee_reference', 'assurance_reference', 'authorization_reference', 'idempotency_reference', 'before_state', 'before_state_digest', 'after_state', 'after_state_digest']::varchar[],
  65536, 'security_critical', 'POS_2E_PREPARATION_EXECUTION_2026-12-05', DATE '2026-12-05'
);

INSERT INTO public.owner_governance_policies (
  id, version, status, addition_rule, removal_rule,
  root_countersign_removal, protect_final_active_owner,
  rules, effective_from, retired_at, created_at, updated_at
)
SELECT
  gen_random_uuid(), 'provisional-v1', 'retired',
  'unanimous_active_owners', 'unanimous_non_target_owners',
  TRUE, TRUE,
  '{"policy_version":"provisional-v1","addition_threshold":"unanimous_active_owners","removal_threshold":"unanimous_non_target_owners","root_countersign_removal":true,"protect_final_active_owner":true}'::jsonb,
  statement_timestamp(), statement_timestamp(), statement_timestamp(), statement_timestamp()
WHERE NOT EXISTS (
  SELECT 1 FROM public.owner_governance_policies
  WHERE version = 'provisional-v1'
);

INSERT INTO public.owner_governance_policies (
  id, version, status, addition_rule, removal_rule,
  root_countersign_removal, protect_final_active_owner,
  rules, effective_from, created_at, updated_at
)
SELECT
  gen_random_uuid(), 'qualified-majority-v2', 'approved',
  'two_thirds_active_owners', 'two_thirds_non_target_owners',
  TRUE, TRUE,
  '{"policy_version":"qualified-majority-v2","equal_owner_authority":true,"non_response":"abstention","proposal_expiry_hours":168,"actions":{"add":{"threshold":"ceil(2n/3)","notice_hours":48},"depart":{"threshold":"signed_self_request","notice_hours":72},"suspend":{"threshold":"floor(n/2)+1","notice_hours":24},"emergency_suspend":{"initial_threshold":"one_non_target_owner_plus_root","review_threshold":"floor(n/2)+1","review_hours":72},"remove":{"threshold":"ceil(2n/3)","root_countersign":true,"notice_hours":72},"restore":{"threshold":"floor(n/2)+1","root_countersign_if_root_suspended":true,"notice_hours":0}},"protect_final_active_owner":true,"root_is_owner":false}'::jsonb,
  statement_timestamp(), statement_timestamp(), statement_timestamp()
WHERE NOT EXISTS (
  SELECT 1 FROM public.owner_governance_policies
  WHERE version = 'qualified-majority-v2'
);

--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261213020000'),
('20261213015000'),
('20261213014000'),
('20261213013000'),
('20261213012000'),
('20261213011000'),
('20261213010000'),
('20261212014000'),
('20261212013000'),
('20261212012200'),
('20261212012100'),
('20261212012000'),
('20261212011100'),
('20261212011000'),
('20261212010000'),
('20261207003000'),
('20261207002000'),
('20261207001000'),
('20261206156000'),
('20261206155000'),
('20261206154000'),
('20261206153000'),
('20261206152000'),
('20261206151000'),
('20261206150000'),
('20261205116000'),
('20261205115000'),
('20261205114000'),
('20261205113000'),
('20261205112000'),
('20261205111000'),
('20261205110000'),
('20261205109000'),
('20261205108000'),
('20261205107000'),
('20261205106000'),
('20261205105000'),
('20261205104000'),
('20261205103000'),
('20261205102000'),
('20261205101000'),
('20261205100000'),
('20261204127000'),
('20261204126000'),
('20261204125000'),
('20261204124000'),
('20261204123000'),
('20261204122000'),
('20261204121000'),
('20261204120000'),
('20261204106000'),
('20261204105000'),
('20261204104000'),
('20261204103000'),
('20261204102000'),
('20261204101000'),
('20261204100000'),
('20261203111000'),
('20261203110100'),
('20261203110000'),
('20261203105000'),
('20261203104000'),
('20261203103000'),
('20261203102000'),
('20261203101000'),
('20261203100000'),
('20261202121000'),
('20261202120000'),
('20261201110000'),
('20261201100000'),
('20261201090000'),
('20261128121000'),
('20261128120000'),
('20261127100000'),
('20261126120000'),
('20261126090000'),
('20261115210000'),
('20261115200000'),
('20261114203000'),
('20261114202000'),
('20261114201000'),
('20261114200000'),
('20261114194000'),
('20261114193000'),
('20261114192000'),
('20261114044646');

