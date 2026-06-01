// ============================================================
// ARRIS SCHOOLS — TypeScript Application Logic
// ============================================================

// ---------- Types ----------
interface Student {
  id: string;
  firstName: string;
  lastName: string;
  email: string;
  phone: string;
  division: 'preparatory' | 'junior' | 'secondary';
  grade: string;
  enrollmentDate: string;
  status: 'active' | 'inactive' | 'pending';
  retentionScore: number;
}

interface User {
  id: string;
  name: string;
  email: string;
  role: 'admin' | 'teacher' | 'parent';
  avatar?: string;
}

interface KYCDocument {
  type: string;
  status: 'pending' | 'verified' | 'rejected';
  uploadedAt?: string;
}

interface FormValidation {
  isValid: boolean;
  errors: Record<string, string>;
}

// ---------- Utility Functions ----------
const generateId = (): string =>
  Math.random().toString(36).substring(2, 10).toUpperCase();

const formatDate = (date: Date): string =>
  date.toLocaleDateString('en-NG', { year: 'numeric', month: 'long', day: 'numeric' });

const debounce = <T extends (...args: unknown[]) => void>(fn: T, delay: number): T => {
  let timer: ReturnType<typeof setTimeout>;
  return ((...args: unknown[]) => {
    clearTimeout(timer);
    timer = setTimeout(() => fn(...args), delay);
  }) as T;
};

// ---------- Navbar ----------
class Navbar {
  private nav: HTMLElement;
  private hamburger: HTMLButtonElement | null;
  private navLinks: HTMLElement | null;
  private navActions: HTMLElement | null;

  constructor() {
    this.nav = document.querySelector('.navbar') as HTMLElement;
    this.hamburger = document.querySelector('.hamburger');
    this.navLinks = document.querySelector('.navbar-nav');
    this.navActions = document.querySelector('.navbar-actions');
    this.init();
  }

  private init(): void {
    window.addEventListener('scroll', this.handleScroll.bind(this));
    this.hamburger?.addEventListener('click', this.toggleMenu.bind(this));
    this.setActiveLink();
  }

  private handleScroll(): void {
    if (window.scrollY > 20) {
      this.nav.classList.add('scrolled');
    } else {
      this.nav.classList.remove('scrolled');
    }
  }

  private toggleMenu(): void {
    this.navLinks?.classList.toggle('open');
    this.navActions?.classList.toggle('open');
  }

  private setActiveLink(): void {
    const current = window.location.pathname.split('/').pop() || 'index.html';
    document.querySelectorAll('.nav-link').forEach(link => {
      const href = (link as HTMLAnchorElement).getAttribute('href') || '';
      if (href === current || (current === '' && href === 'index.html')) {
        link.classList.add('active');
      }
    });
  }
}

// ---------- Form Validator ----------
class FormValidator {
  static validateEmail(email: string): boolean {
    return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
  }

  static validatePhone(phone: string): boolean {
    return /^(\+234|0)[789][01]\d{8}$/.test(phone.replace(/\s/g, ''));
  }

  static validatePassword(password: string): boolean {
    return password.length >= 8;
  }

  static validateRequired(value: string): boolean {
    return value.trim().length > 0;
  }

  static getPasswordStrength(password: string): { score: number; label: string; color: string } {
    let score = 0;
    if (password.length >= 8)  score++;
    if (password.length >= 12) score++;
    if (/[A-Z]/.test(password)) score++;
    if (/[0-9]/.test(password)) score++;
    if (/[^A-Za-z0-9]/.test(password)) score++;

    const levels = [
      { label: 'Very Weak', color: '#e74c3c' },
      { label: 'Weak',      color: '#e67e22' },
      { label: 'Fair',      color: '#f1c40f' },
      { label: 'Good',      color: '#2ecc71' },
      { label: 'Strong',    color: '#27ae60' },
    ];
    return { score, ...levels[Math.min(score, 4)] };
  }

  static validate(form: HTMLFormElement): FormValidation {
    const errors: Record<string, string> = {};
    const inputs = form.querySelectorAll<HTMLInputElement>('[data-validate]');

    inputs.forEach(input => {
      const rules = (input.dataset.validate || '').split('|');
      const label = input.dataset.label || input.name || 'Field';

      rules.forEach(rule => {
        if (rule === 'required' && !this.validateRequired(input.value)) {
          errors[input.name] = `${label} is required`;
        }
        if (rule === 'email' && input.value && !this.validateEmail(input.value)) {
          errors[input.name] = 'Enter a valid email address';
        }
        if (rule === 'phone' && input.value && !this.validatePhone(input.value)) {
          errors[input.name] = 'Enter a valid Nigerian phone number';
        }
        if (rule === 'password' && input.value && !this.validatePassword(input.value)) {
          errors[input.name] = 'Password must be at least 8 characters';
        }
      });
    });

    return { isValid: Object.keys(errors).length === 0, errors };
  }

  static showErrors(form: HTMLFormElement, errors: Record<string, string>): void {
    // Clear previous errors
    form.querySelectorAll('.field-error').forEach(el => el.remove());
    form.querySelectorAll('.form-control').forEach(el => el.classList.remove('error'));

    Object.entries(errors).forEach(([name, message]) => {
      const input = form.querySelector<HTMLInputElement>(`[name="${name}"]`);
      if (input) {
        input.classList.add('error');
        const err = document.createElement('span');
        err.className = 'field-error';
        err.textContent = message;
        input.parentElement?.appendChild(err);
      }
    });
  }
}

// ---------- Toast Notifications ----------
class Toast {
  private container: HTMLElement;

  constructor() {
    this.container = document.createElement('div');
    this.container.className = 'toast-container';
    document.body.appendChild(this.container);
  }

  show(message: string, type: 'success' | 'error' | 'info' = 'info', duration = 4000): void {
    const icons = { success: '✓', error: '✕', info: 'ℹ' };
    const toast = document.createElement('div');
    toast.className = `toast toast-${type} animate-fadeInUp`;
    toast.innerHTML = `<span class="toast-icon">${icons[type]}</span><span>${message}</span>`;
    this.container.appendChild(toast);

    setTimeout(() => {
      toast.style.opacity = '0';
      toast.style.transform = 'translateX(100%)';
      setTimeout(() => toast.remove(), 300);
    }, duration);
  }
}

// ---------- Local Storage Auth ----------
class AuthService {
  private static USERS_KEY = 'arris_users';
  private static SESSION_KEY = 'arris_session';

  static getUsers(): User[] {
    return JSON.parse(localStorage.getItem(this.USERS_KEY) || '[]');
  }

  static saveUser(user: User & { password: string }): void {
    const users = this.getUsers() as (User & { password: string })[];
    users.push(user);
    localStorage.setItem(this.USERS_KEY, JSON.stringify(users));
  }

  static login(email: string, password: string): User | null {
    const users = JSON.parse(localStorage.getItem(this.USERS_KEY) || '[]') as (User & { password: string })[];
    const user = users.find(u => u.email === email && u.password === password);
    if (user) {
      const { password: _, ...session } = user;
      localStorage.setItem(this.SESSION_KEY, JSON.stringify(session));
      return session;
    }
    return null;
  }

  static logout(): void {
    localStorage.removeItem(this.SESSION_KEY);
    window.location.href = 'login.html';
  }

  static getSession(): User | null {
    return JSON.parse(localStorage.getItem(this.SESSION_KEY) || 'null');
  }

  static isLoggedIn(): boolean {
    return !!this.getSession();
  }
}

// ---------- Scroll Animations ----------
class ScrollAnimator {
  private observer: IntersectionObserver;

  constructor() {
    this.observer = new IntersectionObserver(
      (entries) => {
        entries.forEach(entry => {
          if (entry.isIntersecting) {
            entry.target.classList.add('visible');
            this.observer.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.15 }
    );
    this.init();
  }

  private init(): void {
    document.querySelectorAll('.reveal').forEach(el => this.observer.observe(el));
  }
}

// ---------- Counter Animation ----------
const animateCounter = (el: HTMLElement, target: number, duration = 2000): void => {
  const start = performance.now();
  const update = (time: number) => {
    const progress = Math.min((time - start) / duration, 1);
    const eased = 1 - Math.pow(1 - progress, 3);
    el.textContent = Math.floor(eased * target).toLocaleString();
    if (progress < 1) requestAnimationFrame(update);
  };
  requestAnimationFrame(update);
};

// ---------- Init on DOM Ready ----------
document.addEventListener('DOMContentLoaded', () => {
  new Navbar();
  new ScrollAnimator();

  // Add toast styles dynamically
  const style = document.createElement('style');
  style.textContent = `
    .toast-container {
      position: fixed; bottom: 24px; right: 24px;
      z-index: 9999; display: flex; flex-direction: column; gap: 10px;
    }
    .toast {
      display: flex; align-items: center; gap: 10px;
      padding: 14px 20px; border-radius: 10px;
      background: #fff; box-shadow: 0 8px 32px rgba(0,0,0,.15);
      font-size: .9rem; font-weight: 500; min-width: 280px;
      transition: opacity .3s, transform .3s;
    }
    .toast-success { border-left: 4px solid #27ae60; }
    .toast-error   { border-left: 4px solid #e74c3c; }
    .toast-info    { border-left: 4px solid #2a5298; }
    .toast-icon    { font-size: 1rem; font-weight: 700; }
    .toast-success .toast-icon { color: #27ae60; }
    .toast-error   .toast-icon { color: #e74c3c; }
    .toast-info    .toast-icon { color: #2a5298; }
    .form-control.error { border-color: #e74c3c; }
    .field-error { display: block; color: #e74c3c; font-size: .8rem; margin-top: 4px; }
    .reveal { opacity: 0; transform: translateY(24px); transition: opacity .6s ease, transform .6s ease; }
    .reveal.visible { opacity: 1; transform: none; }
    .password-strength { margin-top: 8px; }
    .password-strength-bar { height: 4px; border-radius: 2px; transition: width .3s, background .3s; }
    .password-strength-label { font-size: .78rem; margin-top: 4px; font-weight: 600; }
  `;
  document.head.appendChild(style);

  // Counter animation on scroll
  const counters = document.querySelectorAll<HTMLElement>('[data-counter]');
  if (counters.length) {
    const counterObserver = new IntersectionObserver(entries => {
      entries.forEach(entry => {
        if (entry.isIntersecting) {
          const el = entry.target as HTMLElement;
          const target = parseInt(el.dataset.counter || '0', 10);
          animateCounter(el, target);
          counterObserver.unobserve(el);
        }
      });
    }, { threshold: 0.5 });
    counters.forEach(el => counterObserver.observe(el));
  }

  // Password strength meter
  const passwordInput = document.querySelector<HTMLInputElement>('#password');
  const strengthBar   = document.querySelector<HTMLElement>('.password-strength-bar');
  const strengthLabel = document.querySelector<HTMLElement>('.password-strength-label');

  if (passwordInput && strengthBar && strengthLabel) {
    passwordInput.addEventListener('input', () => {
      const { score, label, color } = FormValidator.getPasswordStrength(passwordInput.value);
      const width = `${(score / 5) * 100}%`;
      strengthBar.style.width = width;
      strengthBar.style.background = color;
      strengthLabel.textContent = label;
      strengthLabel.style.color = color;
    });
  }

  // Expose globals for inline handlers
  (window as unknown as Record<string, unknown>).Toast = Toast;
  (window as unknown as Record<string, unknown>).AuthService = AuthService;
  (window as unknown as Record<string, unknown>).FormValidator = FormValidator;
  (window as unknown as Record<string, unknown>).generateId = generateId;
  (window as unknown as Record<string, unknown>).formatDate = formatDate;
});
