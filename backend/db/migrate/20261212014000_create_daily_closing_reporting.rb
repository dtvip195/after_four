class CreateDailyClosingReporting < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"

    create_reports!
    create_history_guard!
    create_authority_function!
    create_projection_function!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Finalized Daily Closing and management-report history must be retained"
  end

  private

  def create_reports!
    create_table :daily_closing_reports, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }
      table.date :operating_day, null: false
      table.integer :revision, null: false
      table.string :report_kind, null: false, limit: 16
      table.string :timezone_name, null: false, limit: 100
      table.integer :cutoff_minutes, null: false, default: 0
      table.timestamp :window_start, null: false, precision: 6
      table.timestamp :window_end, null: false, precision: 6
      table.timestamp :source_cutoff, null: false, precision: 6
      table.jsonb :source_references, null: false, default: {}
      table.jsonb :source_counts, null: false, default: {}
      table.jsonb :totals, null: false, default: {}
      table.jsonb :blockers, null: false, default: []
      table.string :source_revision_digest, null: false, limit: 64
      table.string :source_fingerprint, null: false, limit: 64
      table.uuid :prepared_by_actor_id, null: false
      table.uuid :finalized_by_actor_id
      table.references :supersedes_report, type: :uuid,
        foreign_key: { to_table: :daily_closing_reports, on_delete: :restrict }
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :daily_closing_reports, [ :branch_id, :operating_day, :revision ],
      unique: true, name: "uq_daily_closing_reports_revision"
    add_index :daily_closing_reports, [ :branch_id, :idempotency_key ],
      unique: true, name: "uq_daily_closing_reports_request"
    add_index :daily_closing_reports, [ :branch_id, :operating_day, :report_kind ],
      name: "ix_daily_closing_reports_day_kind"
    add_foreign_key :daily_closing_reports, :users,
      column: :prepared_by_actor_id, on_delete: :restrict
    add_foreign_key :daily_closing_reports, :users,
      column: :finalized_by_actor_id, on_delete: :restrict
    add_check_constraint :daily_closing_reports,
      "revision > 0 AND report_kind IN ('provisional', 'final', 'correction')",
      name: "daily_closing_reports_revision_kind_valid"
    add_check_constraint :daily_closing_reports,
      "window_start < window_end AND source_cutoff >= window_start",
      name: "daily_closing_reports_window_valid"
    add_check_constraint :daily_closing_reports,
      "jsonb_typeof(source_references) = 'object' " \
        "AND jsonb_typeof(source_counts) = 'object' AND jsonb_typeof(totals) = 'object' " \
        "AND jsonb_typeof(blockers) = 'array'",
      name: "daily_closing_reports_payload_shape"
    add_check_constraint :daily_closing_reports,
      "cutoff_minutes BETWEEN 0 AND 1439",
      name: "daily_closing_reports_cutoff_valid"
    add_check_constraint :daily_closing_reports,
      "source_revision_digest ~ '^[0-9a-f]{64}$' " \
        "AND source_fingerprint ~ '^[0-9a-f]{64}$'",
      name: "daily_closing_reports_digests_valid"
    add_check_constraint :daily_closing_reports, <<~SQL.squish,
      (report_kind = 'provisional' AND finalized_by_actor_id IS NULL
        AND supersedes_report_id IS NULL)
      OR (report_kind = 'final' AND finalized_by_actor_id IS NOT NULL
        AND supersedes_report_id IS NULL AND blockers = '[]'::jsonb)
      OR (report_kind = 'correction' AND finalized_by_actor_id IS NOT NULL
        AND supersedes_report_id IS NOT NULL AND blockers = '[]'::jsonb)
    SQL
      name: "daily_closing_reports_authority_shape"
    execute "REVOKE ALL ON TABLE public.daily_closing_reports FROM PUBLIC"
  end

  def create_history_guard!
    execute <<~SQL
      CREATE FUNCTION public.protect_daily_closing_history()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Daily Closing history is immutable' USING ERRCODE = '23514';
      END;
      $function$;

      CREATE TRIGGER daily_closing_reports_immutable
        BEFORE UPDATE OR DELETE ON public.daily_closing_reports
        FOR EACH ROW EXECUTE FUNCTION public.protect_daily_closing_history();
    SQL
  end

  def create_authority_function!
    execute <<~SQL
      CREATE FUNCTION public.reporting_daily_close_authority_is_current(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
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
           AND assurances.action_code = p_capability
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
      $function$;
      REVOKE ALL ON FUNCTION public.reporting_daily_close_authority_is_current(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_projection_function!
    execute <<~SQL
      CREATE FUNCTION public.reporting_daily_close_projection(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_cutoff_minutes integer, p_operating_day date, p_source_cutoff timestamptz
      ) RETURNS jsonb
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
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
      $function$;
      REVOKE ALL ON FUNCTION public.reporting_daily_close_projection(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, integer, date, timestamptz
      ) FROM PUBLIC;
    SQL
  end
end
