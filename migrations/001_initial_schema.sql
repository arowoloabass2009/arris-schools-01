-- ============================================================
-- ARRIS SCHOOLS — Migration 001: Full Schema + Indexes
-- HOW TO RUN:
--   1. Go to https://supabase.com/dashboard/project/sydohmeywmpzzagswhqk
--   2. Click "SQL Editor" in the left sidebar
--   3. Paste this entire file and click "Run"
-- ============================================================

-- Enable extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";   -- enables fast ILIKE / full-text search

-- ============================================================
-- TABLE: profiles  (parent/guardian accounts)
-- ============================================================
CREATE TABLE IF NOT EXISTS public.profiles (
  id            UUID        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  first_name    TEXT        NOT NULL DEFAULT '',
  last_name     TEXT        NOT NULL DEFAULT '',
  email         TEXT        NOT NULL,
  phone         TEXT,
  relationship  TEXT        CHECK (relationship IN ('Father','Mother','Guardian','Other')),
  role          TEXT        NOT NULL DEFAULT 'parent'
                            CHECK (role IN ('admin','teacher','parent')),
  referral      TEXT,
  avatar_url    TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(email)
);

-- Indexes: profiles
CREATE INDEX IF NOT EXISTS idx_profiles_email
  ON public.profiles (email);

CREATE INDEX IF NOT EXISTS idx_profiles_role
  ON public.profiles (role);

CREATE INDEX IF NOT EXISTS idx_profiles_created_at
  ON public.profiles (created_at DESC);

-- Full-text search on name
CREATE INDEX IF NOT EXISTS idx_profiles_name_trgm
  ON public.profiles USING gin (
    (first_name || ' ' || last_name) gin_trgm_ops
  );

-- ============================================================
-- TABLE: students
-- ============================================================
CREATE TABLE IF NOT EXISTS public.students (
  id              UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  parent_id       UUID        REFERENCES public.profiles(id) ON DELETE SET NULL,
  first_name      TEXT        NOT NULL,
  last_name       TEXT        NOT NULL,
  date_of_birth   DATE,
  gender          TEXT        CHECK (gender IN ('male','female')),
  division        TEXT        NOT NULL
                              CHECK (division IN ('preparatory','junior','secondary')),
  grade           TEXT,
  previous_school TEXT,
  enrollment_date DATE        NOT NULL DEFAULT CURRENT_DATE,
  status          TEXT        NOT NULL DEFAULT 'pending'
                              CHECK (status IN ('active','inactive','pending')),
  retention_score INTEGER     NOT NULL DEFAULT 75
                              CHECK (retention_score BETWEEN 0 AND 100),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes: students
CREATE INDEX IF NOT EXISTS idx_students_parent_id
  ON public.students (parent_id);

CREATE INDEX IF NOT EXISTS idx_students_division
  ON public.students (division);

CREATE INDEX IF NOT EXISTS idx_students_status
  ON public.students (status);

CREATE INDEX IF NOT EXISTS idx_students_retention_score
  ON public.students (retention_score);

CREATE INDEX IF NOT EXISTS idx_students_enrollment_date
  ON public.students (enrollment_date DESC);

CREATE INDEX IF NOT EXISTS idx_students_created_at
  ON public.students (created_at DESC);

-- Composite: dashboard filter (division + status)
CREATE INDEX IF NOT EXISTS idx_students_division_status
  ON public.students (division, status);

-- Composite: at-risk query (status active + low score)
CREATE INDEX IF NOT EXISTS idx_students_status_score
  ON public.students (status, retention_score);

-- Full-text search on student name
CREATE INDEX IF NOT EXISTS idx_students_name_trgm
  ON public.students USING gin (
    (first_name || ' ' || last_name) gin_trgm_ops
  );

-- ============================================================
-- TABLE: kyc_records
-- ============================================================
CREATE TABLE IF NOT EXISTS public.kyc_records (
  id                  UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  profile_id          UUID        NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  -- Section 1: Personal Info
  first_name          TEXT,
  middle_name         TEXT,
  last_name           TEXT,
  date_of_birth       DATE,
  nationality         TEXT,
  state_of_origin     TEXT,
  residential_address TEXT,
  -- Section 2: Identity Document
  id_type             TEXT        CHECK (id_type IN ('nin','passport','drivers','voters')),
  id_number           TEXT,
  id_front_url        TEXT,
  id_back_url         TEXT,
  -- Section 3: Child Documents
  child_full_name     TEXT,
  child_dob           DATE,
  child_gender        TEXT,
  birth_cert_url      TEXT,
  immun_card_url      TEXT,
  -- Section 4: Proof of Address
  address_doc_type    TEXT,
  address_doc_date    DATE,
  address_doc_url     TEXT,
  -- Status tracking
  status              TEXT        NOT NULL DEFAULT 'pending'
                                  CHECK (status IN ('pending','under_review','verified','rejected')),
  submitted_at        TIMESTAMPTZ,
  reviewed_at         TIMESTAMPTZ,
  reviewer_notes      TEXT,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(profile_id)
);

-- Indexes: kyc_records
CREATE INDEX IF NOT EXISTS idx_kyc_profile_id
  ON public.kyc_records (profile_id);

CREATE INDEX IF NOT EXISTS idx_kyc_status
  ON public.kyc_records (status);

CREATE INDEX IF NOT EXISTS idx_kyc_submitted_at
  ON public.kyc_records (submitted_at DESC NULLS LAST);

CREATE INDEX IF NOT EXISTS idx_kyc_id_number
  ON public.kyc_records (id_number)
  WHERE id_number IS NOT NULL;

-- ============================================================
-- TABLE: contact_messages
-- ============================================================
CREATE TABLE IF NOT EXISTS public.contact_messages (
  id          UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  first_name  TEXT        NOT NULL,
  last_name   TEXT        NOT NULL,
  email       TEXT        NOT NULL,
  subject     TEXT        NOT NULL,
  message     TEXT        NOT NULL,
  status      TEXT        NOT NULL DEFAULT 'unread'
                          CHECK (status IN ('unread','read','replied')),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes: contact_messages
CREATE INDEX IF NOT EXISTS idx_contact_email
  ON public.contact_messages (email);

CREATE INDEX IF NOT EXISTS idx_contact_status
  ON public.contact_messages (status);

CREATE INDEX IF NOT EXISTS idx_contact_created_at
  ON public.contact_messages (created_at DESC);

-- ============================================================
-- TABLE: retention_metrics  (monthly stats per division)
-- ============================================================
CREATE TABLE IF NOT EXISTS public.retention_metrics (
  id              UUID        PRIMARY KEY DEFAULT uuid_generate_v4(),
  month           TEXT        NOT NULL,
  year            INTEGER     NOT NULL CHECK (year BETWEEN 2000 AND 2100),
  division        TEXT        NOT NULL DEFAULT 'all',
  total_students  INTEGER     NOT NULL DEFAULT 0 CHECK (total_students >= 0),
  active_students INTEGER     NOT NULL DEFAULT 0 CHECK (active_students >= 0),
  retention_rate  NUMERIC(5,2) NOT NULL DEFAULT 0
                               CHECK (retention_rate BETWEEN 0 AND 100),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(month, year, division)
);

-- Indexes: retention_metrics
CREATE INDEX IF NOT EXISTS idx_metrics_year_month
  ON public.retention_metrics (year DESC, month);

CREATE INDEX IF NOT EXISTS idx_metrics_division
  ON public.retention_metrics (division);

-- ============================================================
-- SEED: retention_metrics
-- ============================================================
INSERT INTO public.retention_metrics
  (month, year, division, total_students, active_students, retention_rate)
VALUES
  ('Sep', 2025, 'all', 2300, 1794, 78.00),
  ('Oct', 2025, 'all', 2320, 1902, 82.00),
  ('Nov', 2025, 'all', 2350, 1998, 85.00),
  ('Dec', 2025, 'all', 2360, 1888, 80.00),
  ('Jan', 2026, 'all', 2380, 2094, 88.00),
  ('Feb', 2026, 'all', 2400, 2184, 91.00),
  ('Mar', 2026, 'all', 2418, 2273, 94.00),
  -- Per-division breakdown (March 2026)
  ('Mar', 2026, 'preparatory', 640,  620,  96.88),
  ('Mar', 2026, 'junior',      978,  930,  95.09),
  ('Mar', 2026, 'secondary',   800,  723,  90.38)
ON CONFLICT (month, year, division) DO NOTHING;

-- ============================================================
-- SEED: sample students (20 demo records)
-- ============================================================
INSERT INTO public.students
  (first_name, last_name, date_of_birth, gender, division,
   grade, enrollment_date, status, retention_score)
VALUES
  ('Chidi',     'Okonkwo',   '2008-03-15','male',  'secondary',  'SS2',      '2022-01-10','active',  92),
  ('Amaka',     'Eze',       '2011-07-22','female','junior',     'JSS3',     '2021-09-06','active',  88),
  ('Tunde',     'Adeyemi',   '2021-04-01','male',  'preparatory','Nursery 2','2024-09-09','active',  95),
  ('Ngozi',     'Obi',       '2009-11-30','female','secondary',  'SS1',      '2023-01-09','active',  61),
  ('Emeka',     'Nwosu',     '2013-06-18','male',  'junior',     'JSS1',     '2023-09-04','active',  74),
  ('Fatima',    'Bello',     '2007-02-14','female','secondary',  'SS3',      '2020-09-07','active',  97),
  ('Kelechi',   'Ibe',       '2018-09-05','male',  'preparatory','Primary 3','2022-09-05','pending', 55),
  ('Sade',      'Williams',  '2012-12-20','female','junior',     'JSS2',     '2024-01-08','active',  83),
  ('Uche',      'Okafor',    '2008-08-11','male',  'secondary',  'SS2',      '2021-09-06','active',  79),
  ('Blessing',  'Nwachukwu', '2011-05-03','female','junior',     'JSS3',     '2020-09-07','active',  91),
  ('Damilola',  'Afolabi',   '2022-01-25','female','preparatory','Nursery 1','2024-09-09','active',  98),
  ('Chisom',    'Agu',       '2009-10-17','male',  'secondary',  'SS1',      '2023-01-09','active',  65),
  ('Yusuf',     'Musa',      '2012-03-08','male',  'junior',     'JSS2',     '2022-09-05','active',  72),
  ('Adaeze',    'Obi',       '2007-07-19','female','secondary',  'SS3',      '2019-09-02','active',  96),
  ('Oluwaseun', 'Alade',     '2017-11-12','male',  'preparatory','Primary 1','2023-09-04','active',  87),
  ('Chiamaka',  'Nze',       '2013-04-27','female','junior',     'JSS1',     '2025-01-06','pending', 58),
  ('Babatunde', 'Osei',      '2008-06-30','male',  'secondary',  'SS2',      '2021-09-06','active',  84),
  ('Ifeoma',    'Chukwu',    '2011-02-09','female','junior',     'JSS3',     '2020-09-07','active',  93),
  ('Musa',      'Aliyu',     '2016-08-14','male',  'preparatory','Primary 2','2022-09-05','active',  76),
  ('Nneka',     'Okonkwo',   '2009-12-01','female','secondary',  'SS1',      '2024-01-08','inactive',62)
ON CONFLICT DO NOTHING;

-- ============================================================
-- FUNCTION: auto-update updated_at on any row change
-- ============================================================
CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_updated_at ON public.profiles;
CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

DROP TRIGGER IF EXISTS trg_students_updated_at ON public.students;
CREATE TRIGGER trg_students_updated_at
  BEFORE UPDATE ON public.students
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

DROP TRIGGER IF EXISTS trg_kyc_updated_at ON public.kyc_records;
CREATE TRIGGER trg_kyc_updated_at
  BEFORE UPDATE ON public.kyc_records
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- ============================================================
-- FUNCTION: auto-create profile row when auth user signs up
-- ============================================================
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public AS $$
BEGIN
  INSERT INTO public.profiles (id, first_name, last_name, email, role)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'first_name', ''),
    COALESCE(NEW.raw_user_meta_data->>'last_name',  ''),
    NEW.email,
    COALESCE(NEW.raw_user_meta_data->>'role', 'parent')
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ============================================================
-- FUNCTION: compute retention score automatically
-- Called whenever a student row is inserted or updated
-- ============================================================
CREATE OR REPLACE FUNCTION public.compute_retention_score()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  score INTEGER := 75; -- base score
BEGIN
  -- Active students get a bonus
  IF NEW.status = 'active'   THEN score := score + 15; END IF;
  IF NEW.status = 'inactive' THEN score := score - 20; END IF;
  IF NEW.status = 'pending'  THEN score := score - 10; END IF;

  -- Long-enrolled students get a loyalty bonus
  IF NEW.enrollment_date IS NOT NULL THEN
    score := score + LEAST(10, EXTRACT(YEAR FROM AGE(NEW.enrollment_date))::INTEGER);
  END IF;

  -- Clamp between 0 and 100
  NEW.retention_score := GREATEST(0, LEAST(100, score));
  RETURN NEW;
END;
$$;

-- Only auto-compute if retention_score was not explicitly set
DROP TRIGGER IF EXISTS trg_auto_retention_score ON public.students;
CREATE TRIGGER trg_auto_retention_score
  BEFORE INSERT ON public.students
  FOR EACH ROW
  WHEN (NEW.retention_score = 75)   -- only when using the default
  EXECUTE FUNCTION public.compute_retention_score();
