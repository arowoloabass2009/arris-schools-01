-- ============================================================
-- ARRIS SCHOOLS — Migration 003: Views & Utility Functions
-- Run AFTER 002_rls_policies.sql
-- ============================================================

-- ============================================================
-- VIEW: student_summary
-- Pre-joined view used by the retention dashboard
-- ============================================================
CREATE OR REPLACE VIEW public.student_summary AS
SELECT
  s.id,
  s.first_name,
  s.last_name,
  s.first_name || ' ' || s.last_name          AS full_name,
  s.date_of_birth,
  s.gender,
  s.division,
  s.grade,
  s.enrollment_date,
  s.status,
  s.retention_score,
  s.created_at,
  -- Parent info
  p.id                                         AS parent_id,
  p.first_name || ' ' || p.last_name          AS parent_name,
  p.email                                      AS parent_email,
  p.phone                                      AS parent_phone,
  -- KYC status
  k.status                                     AS kyc_status,
  k.submitted_at                               AS kyc_submitted_at,
  -- Computed risk flag
  CASE
    WHEN s.retention_score < 60 THEN 'high'
    WHEN s.retention_score < 75 THEN 'medium'
    ELSE 'low'
  END                                          AS risk_level
FROM public.students s
LEFT JOIN public.profiles  p ON p.id = s.parent_id
LEFT JOIN public.kyc_records k ON k.profile_id = s.parent_id;

-- ============================================================
-- VIEW: dashboard_kpis
-- Single-row view for the 4 KPI cards on the dashboard
-- ============================================================
CREATE OR REPLACE VIEW public.dashboard_kpis AS
SELECT
  COUNT(*)                                                    AS total_students,
  COUNT(*) FILTER (WHERE status = 'active')                  AS active_students,
  COUNT(*) FILTER (WHERE status = 'inactive')                AS inactive_students,
  COUNT(*) FILTER (WHERE status = 'pending')                 AS pending_students,
  COUNT(*) FILTER (WHERE retention_score < 70)               AS at_risk_students,
  ROUND(AVG(retention_score), 1)                             AS avg_retention_score,
  ROUND(
    COUNT(*) FILTER (WHERE status = 'active') * 100.0
    / NULLIF(COUNT(*), 0), 1
  )                                                          AS retention_rate_pct,
  COUNT(*) FILTER (WHERE division = 'preparatory')           AS preparatory_count,
  COUNT(*) FILTER (WHERE division = 'junior')                AS junior_count,
  COUNT(*) FILTER (WHERE division = 'secondary')             AS secondary_count
FROM public.students;

-- ============================================================
-- VIEW: kyc_overview
-- Admin view of all KYC submissions with profile info
-- ============================================================
CREATE OR REPLACE VIEW public.kyc_overview AS
SELECT
  k.id,
  k.profile_id,
  p.first_name || ' ' || p.last_name  AS parent_name,
  p.email                              AS parent_email,
  k.first_name || ' ' || k.last_name  AS kyc_name,
  k.nationality,
  k.state_of_origin,
  k.id_type,
  k.id_number,
  k.child_full_name,
  k.status,
  k.submitted_at,
  k.reviewed_at,
  k.reviewer_notes,
  k.created_at,
  k.updated_at
FROM public.kyc_records k
JOIN public.profiles p ON p.id = k.profile_id;

-- ============================================================
-- FUNCTION: get_division_stats()
-- Returns enrolment counts and avg retention per division
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_division_stats()
RETURNS TABLE (
  division        TEXT,
  total           BIGINT,
  active          BIGINT,
  at_risk         BIGINT,
  avg_score       NUMERIC,
  retention_rate  NUMERIC
)
LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT
    division,
    COUNT(*)                                                AS total,
    COUNT(*) FILTER (WHERE status = 'active')              AS active,
    COUNT(*) FILTER (WHERE retention_score < 70)           AS at_risk,
    ROUND(AVG(retention_score), 1)                         AS avg_score,
    ROUND(
      COUNT(*) FILTER (WHERE status = 'active') * 100.0
      / NULLIF(COUNT(*), 0), 1
    )                                                      AS retention_rate
  FROM public.students
  GROUP BY division
  ORDER BY division;
$$;

-- ============================================================
-- FUNCTION: search_students(query TEXT)
-- Fast full-text student search using trigram index
-- ============================================================
CREATE OR REPLACE FUNCTION public.search_students(query TEXT)
RETURNS SETOF public.students
LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT *
  FROM public.students
  WHERE
    (first_name || ' ' || last_name) ILIKE '%' || query || '%'
  ORDER BY
    similarity(first_name || ' ' || last_name, query) DESC,
    created_at DESC
  LIMIT 50;
$$;

-- ============================================================
-- FUNCTION: get_at_risk_students()
-- Returns students with retention_score < 70
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_at_risk_students()
RETURNS SETOF public.student_summary
LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT * FROM public.student_summary
  WHERE retention_score < 70
  ORDER BY retention_score ASC;
$$;

-- ============================================================
-- FUNCTION: update_kyc_status(record_id UUID, new_status TEXT, notes TEXT)
-- Admin-only function to approve/reject KYC
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_kyc_status(
  record_id  UUID,
  new_status TEXT,
  notes      TEXT DEFAULT NULL
)
RETURNS public.kyc_records
LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  result public.kyc_records;
BEGIN
  -- Only admins can call this
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Permission denied: admin role required';
  END IF;

  IF new_status NOT IN ('pending','under_review','verified','rejected') THEN
    RAISE EXCEPTION 'Invalid status: %', new_status;
  END IF;

  UPDATE public.kyc_records
  SET
    status          = new_status,
    reviewer_notes  = COALESCE(notes, reviewer_notes),
    reviewed_at     = CASE WHEN new_status IN ('verified','rejected')
                           THEN NOW() ELSE reviewed_at END,
    updated_at      = NOW()
  WHERE id = record_id
  RETURNING * INTO result;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'KYC record not found: %', record_id;
  END IF;

  RETURN result;
END;
$$;

-- ============================================================
-- GRANT execute on helper functions to authenticated users
-- ============================================================
GRANT EXECUTE ON FUNCTION public.is_admin()            TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_staff()            TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_division_stats()  TO authenticated;
GRANT EXECUTE ON FUNCTION public.search_students(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_at_risk_students() TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_kyc_status(UUID, TEXT, TEXT) TO authenticated;

-- Grant SELECT on views to authenticated users
GRANT SELECT ON public.student_summary  TO authenticated;
GRANT SELECT ON public.dashboard_kpis   TO authenticated;
GRANT SELECT ON public.kyc_overview     TO authenticated;
