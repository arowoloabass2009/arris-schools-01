// ============================================================
// ARRIS SCHOOLS — Supabase Client & All Database Services
// Loaded via CDN: https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2
// ============================================================
'use strict';

const SUPABASE_URL  = 'https://sydohmeywmpzzagswhqk.supabase.co';
const SUPABASE_KEY  = 'sb_publishable_KrRgGAWRK8brDt0uUGOSzQ_xxPj4_Bq';

// Create client once
const _sb = window.supabase.createClient(SUPABASE_URL, SUPABASE_KEY, {
  auth: { persistSession: true, autoRefreshToken: true, storageKey: 'arris_auth' }
});

// ============================================================
// AUTH SERVICE
// ============================================================
const SupabaseAuth = {

  async signUp({ firstName, lastName, email, password, phone,
                 relationship, referral, childFirst, childLast,
                 childDob, childGender, division, prevSchool }) {
    // 1. Create auth user
    const { data, error } = await _sb.auth.signUp({
      email, password,
      options: { data: { first_name: firstName, last_name: lastName, role: 'parent' } }
    });
    if (error) throw error;
    const uid = data.user?.id;
    if (!uid) throw new Error('Signup failed — no user ID returned.');

    // 2. Upsert profile (DB trigger may have already created it)
    const { error: pErr } = await _sb.from('profiles').upsert({
      id: uid, first_name: firstName, last_name: lastName,
      email, phone, relationship, referral: referral || null, role: 'parent'
    }, { onConflict: 'id' });
    if (pErr) console.warn('Profile upsert:', pErr.message);

    // 3. Insert student
    const { error: sErr } = await _sb.from('students').insert({
      parent_id: uid, first_name: childFirst, last_name: childLast,
      date_of_birth: childDob, gender: childGender, division,
      previous_school: prevSchool || null, status: 'pending'
    });
    if (sErr) console.warn('Student insert:', sErr.message);

    return data;
  },

  async signIn(email, password) {
    const { data, error } = await _sb.auth.signInWithPassword({ email, password });
    if (error) throw error;
    return data;
  },

  async signOut() {
    await _sb.auth.signOut();
    window.location.href = 'login.html';
  },

  async getSession() {
    const { data: { session } } = await _sb.auth.getSession();
    return session;
  },

  async getUser() {
    const { data: { user } } = await _sb.auth.getUser();
    return user;
  },

  async getProfile() {
    const user = await this.getUser();
    if (!user) return null;
    const { data } = await _sb.from('profiles').select('*').eq('id', user.id).single();
    return data;
  },

  async isLoggedIn() {
    const s = await this.getSession();
    return !!s;
  },

  async requireAuth() {
    const ok = await this.isLoggedIn();
    if (!ok) { window.location.href = 'login.html'; }
  }
};

// ============================================================
// STUDENTS SERVICE
// ============================================================
const StudentsService = {

  async getAll({ division = null, search = null, page = 1, perPage = 10 } = {}) {
    let q = _sb.from('students')
      .select('*', { count: 'exact' })
      .order('created_at', { ascending: false });

    if (division) q = q.eq('division', division.toLowerCase());
    if (search)   q = q.or(`first_name.ilike.%${search}%,last_name.ilike.%${search}%`);

    const from = (page - 1) * perPage;
    q = q.range(from, from + perPage - 1);

    const { data, error, count } = await q;
    if (error) throw error;
    return { data: data || [], count: count || 0 };
  },

  async getStats() {
    const { data, error } = await _sb.from('students')
      .select('status, division, retention_score');
    if (error) throw error;
    const rows = data || [];
    const total   = rows.length;
    const active  = rows.filter(s => s.status === 'active').length;
    const atRisk  = rows.filter(s => (s.retention_score || 0) < 70).length;
    const avgScore = total > 0
      ? Math.round(rows.reduce((sum, s) => sum + (s.retention_score || 0), 0) / total) : 0;
    const retentionRate = total > 0 ? Math.round((active / total) * 100) : 0;
    const byDivision = {
      preparatory: rows.filter(s => s.division === 'preparatory').length,
      junior:      rows.filter(s => s.division === 'junior').length,
      secondary:   rows.filter(s => s.division === 'secondary').length
    };
    return { total, active, atRisk, avgScore, retentionRate, byDivision };
  },

  async getMonthlyMetrics() {
    const { data, error } = await _sb.from('retention_metrics')
      .select('*').eq('division', 'all')
      .order('year').order('month');
    if (error) throw error;
    return data || [];
  }
};

// ============================================================
// KYC SERVICE
// ============================================================
const KYCService = {

  async getMine() {
    const user = await SupabaseAuth.getUser();
    if (!user) return null;
    const { data } = await _sb.from('kyc_records')
      .select('*').eq('profile_id', user.id).maybeSingle();
    return data;
  },

  async save(payload) {
    const user = await SupabaseAuth.getUser();
    if (!user) throw new Error('Not authenticated');
    const { error } = await _sb.from('kyc_records').upsert(
      { profile_id: user.id, ...payload, updated_at: new Date().toISOString() },
      { onConflict: 'profile_id' }
    );
    if (error) throw error;
  },

  async submit(payload) {
    const user = await SupabaseAuth.getUser();
    if (!user) throw new Error('Not authenticated');
    const { error } = await _sb.from('kyc_records').upsert(
      { profile_id: user.id, ...payload,
        status: 'under_review', submitted_at: new Date().toISOString() },
      { onConflict: 'profile_id' }
    );
    if (error) throw error;
  },

  async uploadFile(file, folder) {
    const user = await SupabaseAuth.getUser();
    if (!user) throw new Error('Not authenticated');
    const ext  = file.name.split('.').pop();
    const path = `${user.id}/${folder}/${Date.now()}.${ext}`;
    const { error } = await _sb.storage
      .from('kyc-documents').upload(path, file, { upsert: true });
    if (error) throw error;
    const { data } = await _sb.storage
      .from('kyc-documents').createSignedUrl(path, 604800); // 7 days
    return data?.signedUrl || path;
  }
};

// ============================================================
// CONTACT SERVICE
// ============================================================
const ContactService = {
  async send({ firstName, lastName, email, subject, message }) {
    const { error } = await _sb.from('contact_messages').insert(
      { first_name: firstName, last_name: lastName, email, subject, message }
    );
    if (error) throw error;
  }
};

// Expose globally
window.SupabaseAuth    = SupabaseAuth;
window.StudentsService = StudentsService;
window.KYCService      = KYCService;
window.ContactService  = ContactService;
window._sb             = _sb;
