import React, { useEffect, useMemo, useState } from 'react';
import {
  AlertCircle,
  ArrowLeft,
  Eye,
  EyeOff,
  Fingerprint,
  KeyRound,
  Loader2,
  LockKeyhole,
  Mail,
  ShieldCheck,
  Zap,
  UserRound,
} from 'lucide-react';
import type { ActiveUserSession, Collector } from '../types';
import { supabase } from '../lib/supabase';
import { checkLoginIdentifier, checkLoginSecret, describeLoginError } from '../lib/loginFeedback';
import {
  discoverLoginIdentifier,
  isPlatformPasskeyAvailable,
  loadSavedLoginAccounts,
  loginWithIdentifier,
  loginWithPasskey,
  registerPasskeyForCurrentAccount,
  saveLoginAccount,
  type LoginAccountRole,
  type SavedLoginAccount,
} from '../lib/authAccounts';

interface LoginViewProps {
  collectors: Collector[];
  onLoginSuccess: (session: ActiveUserSession, rememberOnDevice?: boolean) => void;
  forceSuperAdmin?: boolean;
}

type AddStep = 'accounts' | 'identifier' | 'secret' | 'biometric';

const isOffline = () => navigator.onLine === false;

const roleLabel = (role?: LoginAccountRole, collectorName?: string | null) => role === 'collector' ? `جابي${collectorName?.trim() ? ` — ${collectorName.trim()}` : ''}` : 'صاحب المولدة';

export const LoginView: React.FC<LoginViewProps> = ({ onLoginSuccess, forceSuperAdmin = false }) => {
  // SUPER_ADMIN_ROUTE_FAILSAFE_V1
  // Route detection is repeated here as a fail-safe so the dedicated admin portal
  // can never fall through to normal account discovery if a parent forgets the prop.
  const isSuperAdminPortal = forceSuperAdmin
    || (typeof window !== 'undefined' && (() => {
      const normalizedPath = window.location.pathname.replace(/\/+$/, '') || '/';
      return normalizedPath === '/super-admin'
        || normalizedPath.startsWith('/super-admin/')
        || window.location.hash.includes('super-admin');
    })());

  const [savedAccounts, setSavedAccounts] = useState<SavedLoginAccount[]>(() => loadSavedLoginAccounts());
  const [step, setStep] = useState<AddStep>('accounts');
  const [identifier, setIdentifier] = useState('');
  const [roleHint, setRoleHint] = useState<LoginAccountRole | undefined>();
  const [secret, setSecret] = useState('');
  const [showSecret, setShowSecret] = useState(false);
  const [selectedAccount, setSelectedAccount] = useState<SavedLoginAccount | null>(null);
  const [pendingAccount, setPendingAccount] = useState<SavedLoginAccount | null>(null);
  const [pendingSession, setPendingSession] = useState<ActiveUserSession | null>(null);
  const [passkeyAvailable, setPasskeyAvailable] = useState(false);
  const [rememberOnDevice, setRememberOnDevice] = useState(false);
  // Pause new passkey enrollment until the native and Safari paths are validated.
  const invitePasskeyEnrollment = false;
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [biometricBusy, setBiometricBusy] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const [superEmail, setSuperEmail] = useState('');
  const [superPassword, setSuperPassword] = useState('');
  const [showSuperPassword, setShowSuperPassword] = useState(false);

  useEffect(() => {
    void isPlatformPasskeyAvailable().then(setPasskeyAvailable);
  }, []);

  const refreshSaved = () => setSavedAccounts(loadSavedLoginAccounts());

  const resetAddFlow = () => {
    setIdentifier('');
    setRoleHint(undefined);
    setSecret('');
    setShowSecret(false);
    setSelectedAccount(null);
    setPendingAccount(null);
    setPendingSession(null);
    setErrorMessage(null);
    setStep('accounts');
  };

  const handleSuperAdminLogin = async (event: React.FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);
    setIsSubmitting(true);
    try {
      const { data, error } = await supabase.auth.signInWithPassword({
        email: superEmail.trim(),
        password: superPassword,
      });
      if (error) throw error;
      if (!data.user) throw new Error('invalid_credentials');

      const { data: profile, error: profileError } = await supabase
        .from('profiles')
        .select('role,generator_id,is_active')
        .eq('id', data.user.id)
        .single();
      if (profileError || !profile || !profile.is_active) throw new Error('account_inactive');
      if (profile.role !== 'super_admin' && profile.role !== 'super_admin_manager') {
        await supabase.auth.signOut();
        throw new Error('super_admin_only');
      }

      onLoginSuccess({
        role: profile.role,
        authUserId: data.user.id,
        email: data.user.email || superEmail.trim(),
        username: data.user.email || superEmail.trim(),
        generatorId: profile.generator_id,
        loginTime: new Date().toISOString(),
      });
    } catch (error) {
      const message = error instanceof Error ? error.message : '';
      setErrorMessage(message === 'super_admin_only'
        ? 'هذا الحساب ليس حساب سوبر أدمن.'
        : describeLoginError(error, 'admin', isOffline()));
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleDiscover = async (event: React.FormEvent) => {
    event.preventDefault();
    const { value, message } = checkLoginIdentifier(identifier);
    if (message) {
      setErrorMessage(message);
      return;
    }
    if (isOffline()) {
      setErrorMessage(describeLoginError(null, 'identifier', true));
      return;
    }

    setErrorMessage(null);
    setIsSubmitting(true);
    try {
      const result = await discoverLoginIdentifier(value);
      if (!result.found || !result.roleHint) {
        setErrorMessage('ما قدرنا نتحقق من الحساب. راجع رقم الهاتف أو البريد الإلكتروني.');
        return;
      }
      setIdentifier(value);
      setRoleHint(result.roleHint);
      setStep('secret');
    } catch (error) {
      setErrorMessage(describeLoginError(error, 'identifier', isOffline()));
    } finally {
      setIsSubmitting(false);
    }
  };

  const finishPasswordLogin = async (loginIdentifier: string, accountSecret: string, fromSavedCard = false) => {
    setErrorMessage(null);
    setIsSubmitting(true);
    try {
      const result = await loginWithIdentifier(loginIdentifier, accountSecret);
      const saved = saveLoginAccount(result.account, loginIdentifier, {
        passkeyEnabled: fromSavedCard ? Boolean(selectedAccount?.passkeyEnabled) : result.saved.passkeyEnabled,
      });
      refreshSaved();

      if (invitePasskeyEnrollment && passkeyAvailable && !saved.passkeyEnabled) {
        setPendingAccount(saved);
        setPendingSession(result.session);
        setStep('biometric');
        return;
      }

      onLoginSuccess(result.session, rememberOnDevice);
    } catch (error) {
      setErrorMessage(describeLoginError(error, 'secret', isOffline(), roleHint === 'collector'));
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleSecretSubmit = async (event: React.FormEvent) => {
    event.preventDefault();
    const accountSecret = secret.trim();
    const message = checkLoginSecret(accountSecret, roleHint === 'collector');
    if (message) {
      setErrorMessage(message);
      return;
    }
    if (isOffline()) {
      setErrorMessage(describeLoginError(null, 'secret', true));
      return;
    }
    const loginIdentifier = selectedAccount?.identifier || identifier.trim();
    if (!loginIdentifier) {
      setErrorMessage('تعذر تحديد الحساب. أضفه مرة ثانية.');
      return;
    }
    await finishPasswordLogin(loginIdentifier, accountSecret, Boolean(selectedAccount));
  };

  const handleSavedCard = async (account: SavedLoginAccount) => {
    setSelectedAccount(account);
    setIdentifier(account.identifier);
    setRoleHint(account.role);
    setSecret('');
    setErrorMessage(null);

    if (!account.passkeyEnabled || !passkeyAvailable) {
      setStep('secret');
      return;
    }

    setBiometricBusy(true);
    try {
      const result = await loginWithPasskey(account);
      refreshSaved();
      onLoginSuccess(result.session, rememberOnDevice);
    } catch (error) {
      setErrorMessage(describeLoginError(error, 'passkey', isOffline()));
      setStep('secret');
    } finally {
      setBiometricBusy(false);
    }
  };

  const enableBiometric = async () => {
    if (!pendingAccount || !pendingSession) return;
    setErrorMessage(null);
    setIsSubmitting(true);
    try {
      const updated = await registerPasskeyForCurrentAccount(pendingAccount);
      setPendingAccount(updated);
      refreshSaved();
      onLoginSuccess(pendingSession, rememberOnDevice);
    } catch (error) {
      setErrorMessage(describeLoginError(error, 'passkey', isOffline()));
    } finally {
      setIsSubmitting(false);
    }
  };

  const continueWithoutBiometric = () => {
    if (pendingSession) onLoginSuccess(pendingSession, rememberOnDevice);
  };

  const visibleAccounts = useMemo(
    () => savedAccounts.filter(account => account.role === 'generator_admin' || account.role === 'collector'),
    [savedAccounts],
  );

  const showIdentifier = step === 'identifier' || (step === 'accounts' && visibleAccounts.length === 0);
  const showSavedAccounts = step === 'accounts' && !showIdentifier;
  const onlyAccount = visibleAccounts.length === 1 ? visibleAccounts[0] : undefined;

  if (isSuperAdminPortal) {
    return (
      <div className="moldatk-responsive-screen moldatk-safe-screen min-h-screen bg-[#050b16] text-white flex items-center justify-center font-['Cairo',sans-serif]" dir="rtl">
        <div className="w-full max-w-md rounded-[32px] border border-blue-900/60 bg-[#0a1629] p-6 sm:p-8 shadow-2xl">
          <div className="text-center mb-7">
            <img src="/brand/moldatk-mark.svg" alt="مولدتك" className="w-20 h-20 mx-auto object-contain bg-white rounded-3xl p-2 shadow-lg" />
            <h1 className="text-2xl font-black mt-4">بوابة السوبر أدمن</h1>
            <p className="text-xs text-slate-400 mt-2">دخول الإدارة العليا فقط</p>
          </div>

          {errorMessage && (
            <div role="alert" className="mb-4 rounded-2xl border border-rose-500/30 bg-rose-500/10 px-4 py-3 text-xs font-bold text-rose-300 flex gap-2">
              <AlertCircle className="w-4 h-4 shrink-0" />
              <span>{errorMessage}</span>
            </div>
          )}

          <form onSubmit={handleSuperAdminLogin} className="space-y-4">
            <div className="relative">
              <Mail className="absolute right-4 top-3.5 w-5 h-5 text-slate-500" />
              <input
                type="email"
                required
                value={superEmail}
                onChange={event => setSuperEmail(event.target.value)}
                placeholder="البريد الإلكتروني"
                className="w-full rounded-2xl border border-slate-700 bg-[#101d31] py-3 pr-12 pl-4 outline-none focus:border-blue-500"
              />
            </div>
            <div className="relative">
              <KeyRound className="absolute right-4 top-3.5 w-5 h-5 text-slate-500" />
              <input
                type={showSuperPassword ? 'text' : 'password'}
                required
                value={superPassword}
                onChange={event => setSuperPassword(event.target.value)}
                placeholder="كلمة المرور"
                className="w-full rounded-2xl border border-slate-700 bg-[#101d31] py-3 pr-12 pl-12 outline-none focus:border-blue-500"
              />
              <button type="button" onClick={() => setShowSuperPassword(value => !value)} className="absolute left-4 top-3.5 text-slate-400">
                {showSuperPassword ? <EyeOff className="w-5 h-5" /> : <Eye className="w-5 h-5" />}
              </button>
            </div>
            <button disabled={isSubmitting} className="w-full rounded-2xl bg-blue-600 hover:bg-blue-500 py-3.5 font-black disabled:opacity-50">
              {isSubmitting ? 'جاري التحقق...' : 'تسجيل الدخول'}
            </button>
          </form>
        </div>
      </div>
    );
  }

  return (
    <div className="moldatk-responsive-screen moldatk-safe-screen min-h-screen overflow-x-hidden bg-[#0a111e] text-white font-['Cairo',sans-serif]" dir="rtl">
      <div className="pointer-events-none absolute inset-x-0 top-0 h-64 bg-[radial-gradient(ellipse_at_top,#152844,transparent_75%)]" aria-hidden="true" />
      <main className="relative mx-auto flex min-h-[100dvh] w-full max-w-[420px] flex-col px-6 pb-5 pt-7 sm:pt-10">
        <header className="border-b border-slate-700/70 pb-5 text-center">
          <img src="/brand/moldatk-mark.svg" alt="" className="mx-auto h-14 w-14 rounded-2xl bg-white object-contain p-1.5" />
          <div className="mt-2 text-3xl font-black tracking-tight">مولدتك</div>
          <p className="mt-1 text-sm text-slate-300">إدارة مولدتك بكل بساطة</p>
        </header>

        {showSavedAccounts && (
          <section className="pt-6" aria-labelledby="classic-saved-title">
            <h1 id="classic-saved-title" className="text-2xl font-black">{onlyAccount ? 'أهلاً بعودتك' : 'اختر حسابك'}</h1>
            <p className="mt-1 text-sm text-slate-300">تابع الدخول بحساب مولدتك.</p>
            <div className="mt-5 space-y-3">
              {visibleAccounts.map(account => {
                const content = (
                  <>
                    <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-[#213a61]">
                      {account.role === 'collector' ? <UserRound aria-hidden="true" className="h-6 w-6 text-blue-200" /> : <Zap aria-hidden="true" className="h-6 w-6 text-amber-300" />}
                    </span>
                    <span className="min-w-0 flex-1">
                      <span className="block break-words text-lg font-black">{account.generatorName}</span>
                      <span className="mt-1 block break-words text-sm text-slate-300">{roleLabel(account.role, account.collectorName)}</span>
                      {account.role === 'collector' && account.ownerName && <span className="mt-1 block break-words text-xs text-slate-300">تابع لـ {account.ownerName}</span>}
                    </span>
                  </>
                );
                const card = 'flex w-full items-center gap-3 rounded-2xl border border-[#37577e] bg-[#14243b] px-4 py-3 text-right';
                return onlyAccount ? <div key={account.id} className={card}>{content}</div> : (
                  <button key={account.id} type="button" className={card + ' hover:border-blue-400 disabled:opacity-60'} disabled={biometricBusy} onClick={() => void handleSavedCard(account)}>
                    {content}
                  </button>
                );
              })}
            </div>
            {onlyAccount && (
              <button type="button" onClick={() => void handleSavedCard(onlyAccount)} disabled={biometricBusy}
                className="mt-5 flex min-h-12 w-full items-center justify-center gap-2 rounded-xl bg-[#295fd4] px-3 py-3.5 text-lg font-black hover:bg-blue-600 disabled:opacity-60">
                {biometricBusy ? 'جاري التحقق…' : 'متابعة الدخول'}
              </button>
            )}
            {biometricBusy && <p role="status" className="mt-3 text-center text-sm text-slate-300">استخدم Face ID أو بصمة الجهاز للمتابعة.</p>}
            <button type="button" disabled={biometricBusy} onClick={() => {
              setStep('identifier');
              setSelectedAccount(null);
              setIdentifier('');
              setRoleHint(undefined);
              setSecret('');
              setErrorMessage(null);
            }} className="mt-3 min-h-11 w-full rounded-xl text-sm font-bold text-[#a7c7ff] hover:bg-blue-950/40 disabled:opacity-60">
              الدخول بحساب آخر
            </button>
          </section>
        )}

        {(showIdentifier || step === 'secret') && (
          <section className="pt-6">
            {(visibleAccounts.length > 0 || step === 'secret') && (
              <button type="button" onClick={resetAddFlow} disabled={isSubmitting} className="mb-2 inline-flex min-h-11 items-center gap-1 text-sm font-bold text-blue-300">
                <ArrowLeft aria-hidden="true" className="h-4 w-4 rotate-180" />
                <span>{visibleAccounts.length ? 'الحسابات' : 'رجوع'}</span>
              </button>
            )}
            <div>
              <div className="mb-5">
                <h1 className="text-2xl font-black">{showIdentifier ? 'تسجيل الدخول' : (selectedAccount?.generatorName || 'تأكيد الحساب')}</h1>
                <p className="mt-1 text-sm text-slate-300">{showIdentifier
                  ? 'ادخل رقمك أو بريدك حتى تتابع.'
                  : roleLabel(roleHint, selectedAccount?.collectorName) + ' • أدخل رمز الحساب للمتابعة'}</p>
              </div>

              {errorMessage && (
                <div role="alert" className="mb-4 rounded-2xl border border-rose-500/30 bg-rose-500/10 px-4 py-3 text-xs font-bold text-rose-300 flex gap-2">
                  <AlertCircle className="w-4 h-4 shrink-0" />
                  <span>{errorMessage}</span>
                </div>
              )}

              {showIdentifier ? (
                <form onSubmit={handleDiscover} className="space-y-4">
                  <label htmlFor="classic-login-identifier" className="block text-sm font-bold">رقم الهاتف أو البريد الإلكتروني</label>
                  <input
                    id="classic-login-identifier"
                    autoComplete="username"
                    autoCapitalize="none"
                    spellCheck={false}
                    type="text"
                    inputMode="email"
                    value={identifier}
                    onChange={event => setIdentifier(event.target.value)}
                    placeholder="اكتب رقم الهاتف أو البريد"
                    className="min-h-12 w-full rounded-xl border border-[#455c7a] bg-[#111e33] px-4 py-3.5 text-right text-base outline-none focus:ring-2 focus:ring-blue-400 placeholder:text-slate-400"
                  />
                  <button disabled={isSubmitting} className="w-full rounded-2xl bg-blue-600 hover:bg-blue-500 py-3.5 font-black disabled:opacity-50 flex items-center justify-center gap-2">
                    {isSubmitting && <Loader2 className="w-4 h-4 animate-spin" />}
                    <span>{isSubmitting ? 'جاري البحث...' : 'متابعة'}</span>
                  </button>
                </form>
              ) : (
                <form onSubmit={handleSecretSubmit} className="space-y-4">
                  <div className="relative">
                    <input
                      autoFocus
                      type={showSecret ? 'text' : 'password'}
                      inputMode={roleHint === 'collector' ? 'numeric' : 'text'}
                      value={secret}
                      onChange={event => setSecret(event.target.value)}
                      placeholder={roleHint === 'collector' ? 'رمز الجابي' : 'رمز الحساب أو كلمة المرور'}
                      className="w-full rounded-2xl border border-slate-700 bg-[#111f33] px-12 py-3.5 text-center outline-none focus:border-blue-500 placeholder:text-slate-500"
                    />
                    <button type="button" onClick={() => setShowSecret(value => !value)} className="absolute left-4 top-3.5 text-slate-400">
                      {showSecret ? <EyeOff className="w-5 h-5" /> : <Eye className="w-5 h-5" />}
                    </button>
                  </div>
                  {roleHint === 'generator_admin' && (
                    <label className="flex min-h-11 items-start gap-3 rounded-xl border border-slate-700 bg-[#14243b] px-3 py-2">
                      <input type="checkbox" checked={rememberOnDevice} onChange={event => setRememberOnDevice(event.target.checked)} className="mt-1 h-5 w-5 shrink-0 accent-blue-500" />
                      <span><span className="block text-sm font-bold">تذكّر دخولي على هذا الجهاز</span><span className="block text-xs text-slate-300">فعّله فقط إذا هذا الجهاز إلك.</span></span>
                    </label>
                  )}
                  <button disabled={isSubmitting} className="w-full rounded-2xl bg-blue-600 hover:bg-blue-500 py-3.5 font-black disabled:opacity-50 flex items-center justify-center gap-2">
                    {isSubmitting && <Loader2 className="w-4 h-4 animate-spin" />}
                    <span>{isSubmitting ? 'جاري التحقق...' : 'تسجيل الدخول'}</span>
                  </button>
                </form>
              )}
            </div>
          </section>
        )}

        {step === 'biometric' && pendingAccount && (
          <section className="mt-10 rounded-[30px] border border-blue-500/30 bg-[#0b1728] p-6 text-center shadow-2xl">
            <div className="w-20 h-20 rounded-full bg-blue-500/10 border border-blue-400/40 flex items-center justify-center mx-auto shadow-[0_0_35px_rgba(59,130,246,0.2)]">
              <Fingerprint className="w-12 h-12 text-blue-300" />
            </div>
            <h2 className="text-2xl font-black mt-5">تفعيل الدخول السريع؟</h2>
            <p className="text-sm text-slate-400 leading-7 mt-2">
              من المرة الجاية اضغط على بطاقة {pendingAccount.generatorName} فقط، والجهاز يتأكد بالبصمة أو Face ID.
            </p>

            {errorMessage && (
              <div role="alert" className="mt-4 rounded-2xl border border-rose-500/30 bg-rose-500/10 px-4 py-3 text-xs font-bold text-rose-300">
                {errorMessage}
              </div>
            )}

            <button
              type="button"
              onClick={() => void enableBiometric()}
              disabled={isSubmitting}
              className="w-full rounded-2xl bg-blue-600 hover:bg-blue-500 py-3.5 font-black mt-6 disabled:opacity-50 flex items-center justify-center gap-2"
            >
              {isSubmitting ? <Loader2 className="w-5 h-5 animate-spin" /> : <Fingerprint className="w-5 h-5" />}
              <span>{isSubmitting ? 'جاري التفعيل...' : 'تفعيل Face ID / البصمة'}</span>
            </button>
            <button type="button" onClick={continueWithoutBiometric} className="w-full py-3 mt-2 text-sm font-bold text-slate-400">
              لاحقاً
            </button>
          </section>
        )}
        <footer className="mt-auto pt-8 text-center text-xs text-slate-300">
          <nav aria-label="روابط الحساب والسياسات" className="flex flex-wrap items-center justify-center gap-x-2 border-t border-slate-700/70 pt-2">
            <a href="/privacy" className="inline-flex min-h-11 items-center px-1 hover:text-blue-300">الخصوصية</a>
            <a href="/terms" className="inline-flex min-h-11 items-center px-1 hover:text-blue-300">الشروط</a>
            <a href="/delete-account" className="inline-flex min-h-11 items-center px-1 hover:text-rose-300">حذف الحساب</a>
          </nav>
        </footer>
      </main>
    </div>
  );
};
