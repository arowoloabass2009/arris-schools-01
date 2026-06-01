# Arris Schools — Database Migrations

## Supabase Project
- **URL:** https://sydohmeywmpzzagswhqk.supabase.co
- **Dashboard:** https://supabase.com/dashboard/project/sydohmeywmpzzagswhqk

---

## How to Run Migrations

1. Open your browser and go to:
   **https://supabase.com/dashboard/project/sydohmeywmpzzagswhqk/sql/new**

2. Run each file **in order** — copy the full content, paste into the SQL Editor, click **Run**:

| Order | File | What it does |
|-------|------|-------------|
| 1st | `001_initial_schema.sql` | Creates all tables, indexes, triggers, seed data |
| 2nd | `002_rls_policies.sql` | Enables RLS, creates all security policies, storage bucket |
| 3rd | `003_views_and_functions.sql` | Creates dashboard views and utility functions |

---

## Tables Created

| Table | Purpose | Indexes |
|-------|---------|---------|
| `profiles` | Parent/guardian accounts | email, role, name (trigram), created_at |
| `students` | Student records | parent_id, division, status, score, name (trigram), composite |
| `kyc_records` | KYC verification data | profile_id, status, submitted_at, id_number |
| `contact_messages` | Homepage contact form | email, status, created_at |
| `retention_metrics` | Monthly dashboard stats | year+month, division |

---

## RLS Policies Summary

| Table | Who can SELECT | Who can INSERT | Who can UPDATE | Who can DELETE |
|-------|---------------|----------------|----------------|----------------|
| `profiles` | Own row + Admin | Own row only | Own row + Admin | Admin only |
| `students` | Own children + Staff | Own children + Admin | Own children + Staff | Admin only |
| `kyc_records` | Own record + Admin | Own record only | Own record + Admin | Admin only |
| `contact_messages` | Admin only | Anyone (public) | Admin only | Admin only |
| `retention_metrics` | All authenticated | Admin only | Admin only | Admin only |

---

## Views Created

- **`student_summary`** — students joined with parent info and KYC status
- **`dashboard_kpis`** — single-row KPI totals for the dashboard cards
- **`kyc_overview`** — all KYC submissions with parent details (admin use)

## Functions Created

- **`is_admin()`** — returns true if current user has admin role
- **`is_staff()`** — returns true if current user is admin or teacher
- **`get_division_stats()`** — enrolment breakdown per division
- **`search_students(query)`** — fast trigram name search
- **`get_at_risk_students()`** — students with score < 70
- **`update_kyc_status(id, status, notes)`** — admin KYC approval/rejection

---

## Storage Bucket

- **Bucket:** `kyc-documents` (private, 5MB limit)
- **Path format:** `/{user_id}/{folder}/{timestamp}.{ext}`
- **Allowed types:** JPEG, PNG, WebP, PDF
