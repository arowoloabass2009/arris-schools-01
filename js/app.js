// ============================================================
// ARRIS SCHOOLS — Core App Logic (compiled from TypeScript)
// ============================================================
'use strict';

// ---------- Utilities ----------
const generateId = () => Math.random().toString(36).substring(2, 10).toUpperCase();
const formatDate = (date) =>
  date.toLocaleDateString('en-NG', { year: 'numeric', month: 'long', day: 'numeric' });
const debounce = (fn, delay) => {
  let t;
  return (...args) => { clearTimeout(t); t = setTimeout(() => fn(...args), delay); };
};

// ---------- Navbar ----------
class Navbar {
  constructor() {
    this.nav      = document.querySelector('.navbar');
    this.burger   = document.querySelector('.hamburger');
    this.navLinks = document.querySelector('.navbar-nav');
    this.navActs  = document.querySelector('.navbar-actions');
    if (this.nav) this._init();
  }
  _init() {
    window.addEventListener('scroll', () =>
      this.nav.classList.toggle('scrolled', window.scrollY > 20));
    this.burger?.addEventListener('click', () => {
      this.navLinks?.classList.toggle('open');
      this.navActs?.classList.toggle('open');
    });
    // Mark active link
    const cur = window.location.pathname.split('/').pop() || 'index.html';
    document.querySelectorAll('.nav-link').forEach(a => {
      if ((a.getAttribute('href') || '') === cur) a.classList.add('active');
    });
  }
}

// ---------- Form Validator ----------
class FormValidator {
  static validateEmail(v)    { return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v); }
  static validatePhone(v)    { return /^(\+234|0)[789][01]\d{8}$/.test(v.replace(/\s/g,'')); }
  static validatePassword(v) { return v.length >= 8; }
  static validateRequired(v) { return v.trim().length > 0; }

  static getPasswordStrength(pw) {
    let s = 0;
    if (pw.length >= 8)          s++;
    if (pw.length >= 12)         s++;
    if (/[A-Z]/.test(pw))        s++;
    if (/[0-9]/.test(pw))        s++;
    if (/[^A-Za-z0-9]/.test(pw)) s++;
    const lvl = [
      { label:'Very Weak', color:'#e74c3c' },
      { label:'Weak',      color:'#e67e22' },
      { label:'Fair',      color:'#f1c40f' },
      { label:'Good',      color:'#2ecc71' },
      { label:'Strong',    color:'#27ae60' },
    ];
    return { score: s, ...lvl[Math.min(s, 4)] };
  }

  static validate(form) {
    const errors = {};
    form.querySelectorAll('[data-validate]').forEach(inp => {
      const rules = (inp.dataset.validate || '').split('|');
      const lbl   = inp.dataset.label || inp.name || 'Field';
      rules.forEach(r => {
        if (r === 'required' && !this.validateRequired(inp.value))
          errors[inp.name] = `${lbl} is required`;
        if (r === 'email' && inp.value && !this.validateEmail(inp.value))
          errors[inp.name] = 'Enter a valid email address';
        if (r === 'phone' && inp.value && !this.validatePhone(inp.value))
          errors[inp.name] = 'Enter a valid Nigerian phone number';
        if (r === 'password' && inp.value && !this.validatePassword(inp.value))
          errors[inp.name] = 'Password must be at least 8 characters';
      });
    });
    return { isValid: Object.keys(errors).length === 0, errors };
  }

  static showErrors(form, errors) {
    form.querySelectorAll('.field-error').forEach(e => e.remove());
    form.querySelectorAll('.form-control').forEach(e => e.classList.remove('error'));
    Object.entries(errors).forEach(([name, msg]) => {
      const inp = form.querySelector(`[name="${name}"]`);
      if (!inp) return;
      inp.classList.add('error');
      const span = document.createElement('span');
      span.className = 'field-error';
      span.textContent = msg;
      inp.parentElement?.appendChild(span);
    });
  }
}

// ---------- Toast ----------
class Toast {
  constructor() {
    this.el = document.createElement('div');
    this.el.className = 'toast-container';
    document.body.appendChild(this.el);
  }
  show(msg, type = 'info', ms = 4000) {
    const icons = { success:'✓', error:'✕', info:'ℹ' };
    const t = document.createElement('div');
    t.className = `toast toast-${type}`;
    t.innerHTML = `<span class="toast-icon">${icons[type]}</span><span>${msg}</span>`;
    this.el.appendChild(t);
    setTimeout(() => { t.style.opacity='0'; t.style.transform='translateX(110%)';
      setTimeout(() => t.remove(), 320); }, ms);
  }
}

// ---------- Scroll Reveal ----------
class ScrollAnimator {
  constructor() {
    const obs = new IntersectionObserver(entries => {
      entries.forEach(e => { if (e.isIntersecting) {
        e.target.classList.add('visible'); obs.unobserve(e.target); }});
    }, { threshold: 0.12 });
    document.querySelectorAll('.reveal').forEach(el => obs.observe(el));
  }
}

// ---------- Counter ----------
const animateCounter = (el, target, dur = 1800) => {
  const t0 = performance.now();
  const tick = (now) => {
    const p = Math.min((now - t0) / dur, 1);
    el.textContent = Math.floor((1 - Math.pow(1 - p, 3)) * target).toLocaleString();
    if (p < 1) requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
};

// ---------- DOM Ready ----------
document.addEventListener('DOMContentLoaded', () => {
  new Navbar();
  new ScrollAnimator();

  // Inject styles
  const s = document.createElement('style');
  s.textContent = `
    .toast-container{position:fixed;bottom:24px;right:24px;z-index:9999;display:flex;flex-direction:column;gap:10px;}
    .toast{display:flex;align-items:center;gap:10px;padding:14px 20px;border-radius:10px;background:#fff;
      box-shadow:0 8px 32px rgba(0,0,0,.15);font-size:.9rem;font-weight:500;min-width:280px;
      transition:opacity .32s,transform .32s;}
    .toast-success{border-left:4px solid #27ae60;} .toast-error{border-left:4px solid #e74c3c;}
    .toast-info{border-left:4px solid #2a5298;}
    .toast-success .toast-icon{color:#27ae60;} .toast-error .toast-icon{color:#e74c3c;}
    .toast-info .toast-icon{color:#2a5298;} .toast-icon{font-size:1rem;font-weight:700;}
    .form-control.error{border-color:#e74c3c;}
    .field-error{display:block;color:#e74c3c;font-size:.8rem;margin-top:4px;}
    .reveal{opacity:0;transform:translateY(22px);transition:opacity .6s ease,transform .6s ease;}
    .reveal.visible{opacity:1;transform:none;}
    .password-strength-bar{height:4px;border-radius:2px;transition:width .3s,background .3s;}
    .password-strength-label{font-size:.78rem;margin-top:4px;font-weight:600;}
  `;
  document.head.appendChild(s);

  // Counter animation
  const obs2 = new IntersectionObserver(entries => {
    entries.forEach(e => {
      if (e.isIntersecting) {
        const el = e.target;
        animateCounter(el, parseInt(el.dataset.counter || '0', 10));
        obs2.unobserve(el);
      }
    });
  }, { threshold: 0.5 });
  document.querySelectorAll('[data-counter]').forEach(el => obs2.observe(el));

  // Password strength
  const pwEl  = document.querySelector('#password');
  const pwBar = document.querySelector('.password-strength-bar');
  const pwLbl = document.querySelector('.password-strength-label');
  if (pwEl && pwBar && pwLbl) {
    pwEl.addEventListener('input', () => {
      const { score, label, color } = FormValidator.getPasswordStrength(pwEl.value);
      pwBar.style.width      = `${(score / 5) * 100}%`;
      pwBar.style.background = color;
      pwLbl.textContent      = label;
      pwLbl.style.color      = color;
    });
  }

  // Expose globals — MUST include _toast
  window.Toast         = Toast;
  window.FormValidator = FormValidator;
  window.generateId    = generateId;
  window.formatDate    = formatDate;
  window.debounce      = debounce;
  window.animateCounter = animateCounter;
  window._toast        = new Toast();   // ← fixes all inline onclick handlers
});
