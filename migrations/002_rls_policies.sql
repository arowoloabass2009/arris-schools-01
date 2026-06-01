-- ============================================================
-- ARRIS SCHOOLS — Migration 002: Row Level Security Policies
-- Run AFTER 001_initial_schema.sql
-- ============================================================

-- ============================================================
-- ENABLE RLS on all tables
-- ============================================================
ALTER TABLE public.profiles          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.students          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kyc_records       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contact_messages  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.retention_metrics ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- DROP all existing policies (safe re-run)
-- ============================================================
DO $$ DECLARE r RECORD;
BEGIN
  FOR r IN
    SELECT policyname, tablename
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN (
        'profiles','students','kyc_records',
        'contact_messages','retention_metrics'
      )
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I',
                   r.policyname, r.tablename);
  END LOOP;
END $$;

-- ============================================================
-- HELPER: is the current user an admin?
-- ============================================================
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND role = 'admin'
  );
$$;

-- ============================================================
-- HELPER: is the current user a teacher or admin?
-- ============================================================
CREATE OR REPLACE FUNCTION public.is_staff()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND role IN ('admin','teacher')
  );
$$;

-- ============================================================
-- TABLE: profiles
-- ============================================================

-- SELECT: users see only their own profile; admins see all
CREATE POLICY "profiles_select_own"
  ON public.profiles FOR SELECT
  USING (auth.uid() = id OR public.is_admin());

-- INSERT: only the trigger (SECURITY DEFINER) inserts profiles
--         but allow direct insert for the owner (upsert on signup)
CREATE POLICY "profiles_insert_own"
  ON public.profiles FOR INSERT
  WITH CHECK (auth.uid() = id);

-- UPDATE: users update only their own profile; admins update any
CREATE POLICY "profiles_update_own"
  ON public.profiles FOR UPDATE
  USING (auth.uid() = id OR public.is_admin())
  WITH CHECK (auth.uid() = id OR public.is_admin());

-- DELETE: only admins can delete profiles
CREATE POLICY "profiles_delete_admin"
  ON public.profiles FOR DELETE
  USING (public.is_admin());

-- ============================================================
-- TABLE: students
-- ============================================================

-- SELECT: parents see their own children; staff see all
CREATE POLICY "students_select_own"
  ON public.students FOR SELECT
  USING (
    parent_id = auth.uid()
    OR parent_id IS NULL        -- demo seed data (no parent)
    OR public.is_staff()
  );

-- INSERT: parents insert their own children; admins insert any
CREATE POLICY "students_insert_own"
  ON public.students FOR INSERT
  WITH CHECK (
    parent_id = auth.uid()
    OR parent_id IS NULL
    OR public.is_admin()
  );

-- UPDATE: parents update their own children; staff update any
CREATE POLICY "students_update_own"
  ON public.students FOR UPDATE
  USING (parent_id = auth.uid() OR public.is_staff())
  WITH CHECK (parent_id = auth.uid() OR public.is_staff());

-- DELETE: only admins can delete student records
CREATE POLICY "students_delete_admin"
  ON public.students FOR DELETE
  USING (public.is_admin());

-- ============================================================
-- TABLE: kyc_records
-- ============================================================

-- SELECT: users see only their own KYC; admins see all
CREATE POLICY "kyc_select_own"
  ON public.kyc_records FOR SELECT
  USING (profile_id = auth.uid() OR public.is_admin());

-- INSERT: users insert only their own KYC record
CREATE POLICY "kyc_insert_own"
  ON public.kyc_records FOR INSERT
  WITH CHECK (profile_id = auth.uid());

-- UPDATE: users update their own KYC; admins update any
--         (admins need to update status, reviewer_notes etc.)
CREATE POLICY "kyc_update_own"
  ON public.kyc_records FOR UPDATE
  USING (profile_id = auth.uid() OR public.is_admin())
  WITH CHECK (profile_id = auth.uid() OR public.is_admin());

-- DELETE: only admins can delete KYC records
CREATE POLICY "kyc_delete_admin"
  ON public.kyc_records FOR DELETE
  USING (public.is_admin());

-- ============================================================
-- TABLE: contact_messages
-- ============================================================

-- INSERT: anyone (including unauthenticated) can submit a message
CREATE POLICY "contact_insert_public"
  ON public.contact_messages FOR INSERT
  WITH CHECK (true);

-- SELECT: only admins can read messages
CREATE POLICY "contact_select_admin"
  ON public.contact_messages FOR SELECT
  USING (public.is_admin());

-- UPDATE: only admins can update message status (mark read/replied)
CREATE POLICY "contact_update_admin"
  ON public.contact_messages FOR UPDATE
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

-- DELETE: only admins can delete messages
CREATE POLICY "contact_delete_admin"
  ON public.contact_messages FOR DELETE
  USING (public.is_admin());

-- ============================================================
-- TABLE: retention_metrics
-- ============================================================

-- SELECT: all authenticated users can read metrics (dashboard)
CREATE POLICY "metrics_select_authenticated"
  ON public.retention_metrics FOR SELECT
  USING (auth.role() = 'authenticated');

-- INSERT: only admins can add metric records
CREATE POLICY "metrics_insert_admin"
  ON public.retention_metrics FOR INSERT
  WITH CHECK (public.is_admin());

-- UPDATE: only admins can update metrics
CREATE POLICY "metrics_update_admin"
  ON public.retention_metrics FOR UPDATE
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

-- DELETE: only admins can delete metrics
CREATE POLICY "metrics_delete_admin"
  ON public.retention_metrics FOR DELETE
  USING (public.is_admin());

-- ============================================================
-- STORAGE BUCKET: kyc-documents
-- ============================================================
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'kyc-documents',
  'kyc-documents',
  false,
  5242880,
  ARRAY['image/jpeg','image/png','image/webp','application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
  file_size_limit    = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Drop existing storage policies
DROP POLICY IF EXISTS "kyc_storage_insert"       ON storage.objects;
DROP POLICY IF EXISTS "kyc_storage_select_own"   ON storage.objects;
DROP POLICY IF EXISTS "kyc_storage_select_admin" ON storage.objects;
DROP POLICY IF EXISTS "kyc_storage_update_own"   ON storage.objects;
DROP POLICY IF EXISTS "kyc_storage_delete_own"   ON storage.objects;

-- INSERT: users upload only to their own folder  (/{user_id}/...)
CREATE POLICY "kyc_storage_insert"
  ON storage.objects FOR INSERT
  WITH CHECK (
    bucket_id = 'kyc-documents'
    AND auth.uid()::text = (storage.foldername(name))[1]
  );

-- SELECT: users read their own files; admins read all
CREATE POLICY "kyc_storage_select_own"
  ON storage.objects FOR SELECT
  USING (
    bucket_id = 'kyc-documents'
    AND (
      auth.uid()::text = (storage.foldername(name))[1]
      OR public.is_admin()
    )
  );

-- UPDATE: users can replace their own files
CREATE POLICY "kyc_storage_update_own"
  ON storage.objects FOR UPDATE
  USING (
    bucket_id = 'kyc-documents'
    AND auth.uid()::text = (storage.foldername(name))[1]
  );

-- DELETE: users delete their own files; admins delete any
CREATE POLICY "kyc_storage_delete_own"
  ON storage.objects FOR DELETE
  USING (
    bucket_id = 'kyc-documents'
    AND (
      auth.uid()::text = (storage.foldername(name))[1]
      OR public.is_admin()
    )
  );
