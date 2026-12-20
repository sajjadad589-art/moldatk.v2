type LoginPhase = 'identifier' | 'secret' | 'passkey' | 'admin';
type RegistrationStage = 'options' | 'device' | 'verify';

const OFFLINE = 'ماكو اتصال بالإنترنت. شغّل النت وجرّب مرة ثانية.';
const NETWORK = 'ما قدرنا نتصل بخدمة الدخول. تأكد من الإنترنت وجرّب مرة ثانية.';
const SERVICE = 'خدمة الدخول ما استجابت هسه. جرّب بعد شوي.';

function readError(error: unknown) {
  return (error && typeof error === 'object' ? error : {}) as {
    name?: string;
    code?: string;
    message?: string;
    status?: number;
    context?: Response;
    registrationStage?: RegistrationStage;
  };
}

export function passkeyRegistrationError(error: unknown, registrationStage: RegistrationStage) {
  const e = readError(error);
  return { name: e.name, code: e.code, message: e.message, status: e.status ?? e.context?.status, registrationStage };
}

const allowedCodes = new Set([
  'invalid_credentials', 'invalid_grant', 'unauthorized', 'account_inactive', 'collector_not_active',
  'generator_inactive', 'use_super_admin_portal', 'passkey_not_supported',
  'passkey_not_registered', 'challenge_expired', 'passkey_verification_failed',
  'over_request_rate_limit', 'over_email_send_rate_limit',
]);

export async function unwrapLoginFunctionError(error: unknown): Promise<unknown> {
  const details = readError(error);
  const response = details.context;
  if (details.name !== 'FunctionsHttpError' || !response || typeof response.clone !== 'function') return error;
  // Treat server content as data and expose only the explicitly supported error codes.
  const status = response.status;
  if (status >= 500 || status === 408 || status === 429) return { status };
  try {
    const body: unknown = await response.clone().json();
    const code = typeof body === 'object' && body !== null && 'error' in body ? body.error : undefined;
    if (typeof code === 'string' && allowedCodes.has(code)) return { status, code };
  } catch { /* Some gateways send an empty/non-JSON body. */ }
  return { status };
}

export function checkLoginIdentifier(input: string): { value: string; message?: string } {
  const text = input.trim();
  if (!text) return { value: '', message: 'أدخل رقم الهاتف أو البريد الإلكتروني.' };
  if (text.includes('@')) {
    if (text.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(text)) {
      return { value: '', message: 'صيغة البريد الإلكتروني مو صحيحة. تأكد من العنوان.' };
    }
    return { value: text };
  }
  const digits = text.replace(/[٠-٩۰-۹]/g, ch => String(ch.charCodeAt(0) & 0xf));
  if (!/^\+?[\d().\s-]+$/.test(digits)) {
    return { value: '', message: 'اسم الحساب ما ينقبل هنا. استخدم رقم الهاتف أو البريد الإلكتروني.' };
  }
  const normalized = digits.replace(/\D/g,'');
  return normalized.length >= 10 && normalized.length <= 15
    ? { value: normalized }
    : { value: '', message: 'رقم الهاتف مو كامل أو صيغته مو صحيحة. تأكد من الأرقام.' };
}

export function checkLoginSecret(secret: string, collector: boolean): string | undefined {
  if (!secret) return collector ? 'أدخل رمز الجابي.' : 'أدخل رمز الحساب أو كلمة المرور.';
  if (secret.length < 4 || secret.length > 256) {
    return collector ? 'رمز الجابي مو كامل أو صيغته مو صحيحة.' : 'رمز الحساب أو كلمة المرور مو كاملة أو صيغتها مو صحيحة.';
  }
}

export function describeLoginError(error: unknown, phase: LoginPhase, offline = false, collector = false): string {
  const e = readError(error);
  const raw = e.code || e.message || (typeof error === 'string' ? error : '');
  const status = e.status ?? e.context?.status;
  if (status === 429 || raw === 'over_request_rate_limit' || raw === 'over_email_send_rate_limit') return 'محاولات هواي خلال وقت قصير. انتظر شوي وبعدين جرّب مرة ثانية.';
  if (raw === 'login_response_invalid') return SERVICE;
  if ((typeof status === 'number' && status >= 500) || e.name === 'FunctionsRelayError') return SERVICE;

  if (e.name === 'FunctionsFetchError' || e.name === 'AuthRetryableFetchError' || e.name === 'TimeoutError'
      || status === 408 || (e.name === 'TypeError' && /fetch|network|load failed/i.test(raw))) {
    return offline ? OFFLINE : NETWORK;
  }
  if (raw === 'invalid_credentials' || raw === 'invalid_grant' || (status === 401 && phase === 'secret')) {
    if (phase === 'identifier') return 'ما قدرنا نتحقق من الحساب. راجع رقم الهاتف أو البريد الإلكتروني.';
    if (phase === 'secret') return collector ? 'ما قدرنا نتحقق من رمز الجابي. تأكد من الرمز والحساب.' : 'ما قدرنا نتحقق من الرمز أو كلمة المرور. تأكد منها ومن الحساب.';
    return 'بيانات الدخول ما تم التحقق منها. تأكد من البريد وكلمة المرور.';
  }
  if (raw === 'account_inactive' || raw === 'collector_not_active') return 'هذا الحساب موقوف حالياً.';
  if (raw === 'generator_inactive') return 'حساب المولدة موقوف حالياً.';
  if (raw === 'use_super_admin_portal') return 'حساب السوبر أدمن يدخل من بوابة الإدارة الخاصة.';
  if (phase === 'passkey') {
    if (offline) return OFFLINE;
    if (raw === 'unauthorized' || status === 401 && raw !== 'passkey_verification_failed') return 'جلسة الدخول ما تأكدت. ادخل برمز الحساب أولاً وبعدين جرّب تفعيل الدخول السريع.';
    if (raw === 'passkey_not_supported') return 'الجهاز أو المتصفح ما يدعم الدخول السريع.';
    if (raw === 'passkey_not_registered') return 'الدخول السريع بعده مو مفعّل لهذا الحساب على هذا الجهاز.';
    if (raw === 'challenge_expired') return 'انتهى وقت تسجيل الدخول السريع. اضغط تفعيل من جديد.';
    if (raw === 'passkey_cancelled' || e.name === 'NotAllowedError') return 'التحقق من الجهاز انلغى أو انتهى وقته. تقدر تعيد المحاولة أو تستخدم رمز الحساب.';
    if (e.name === 'InvalidStateError') return 'الجهاز رفض تسجيل مفتاح دخول جديد. جرّب رمز الحساب.';
    if (e.name === 'SecurityError') return 'المتصفح رفض التحقق من الجهاز. افتح رابط مولدتك الرسمي وجرّب.';
    if (e.registrationStage === 'options') return 'ما قدرنا نبدأ تسجيل الدخول السريع. جرّب مرة ثانية أو اضغط لاحقاً.';
    if (e.registrationStage === 'device') return 'الجهاز ما أكمل حفظ مفتاح الدخول. جرّب مرة ثانية أو اضغط لاحقاً.';
    if (e.registrationStage === 'verify') return 'الجهاز خلص خطوة الحفظ، بس مولدتك ما أكد التفعيل. اضغط لاحقاً وكمل بالرمز.';
    return 'تعذّر إكمال التحقق من الجهاز. جرّب مرة ثانية أو استخدم رمز الحساب.';
  }
  if (offline) return OFFLINE;
  return 'تعذّر إكمال تسجيل الدخول. جرّب مرة ثانية.';
}
