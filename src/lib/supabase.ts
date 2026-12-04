import { createClient } from '@supabase/supabase-js';

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL as string;
const supabasePublishableKey = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string;

if (!supabaseUrl || !supabasePublishableKey) {
  throw new Error('Supabase environment variables are missing.');
}

// Build the isolated PWA with `vite build --mode maram-pilot`. Keep the
// deployed production PWA on its existing origin and database.
if (import.meta.env.MODE === 'maram-pilot') {
  const expected = 'https://moldatk-stage-api.codunia.com';
  const publishable = /^sb_publishable_[A-Za-z0-9_-]+$/.test(supabasePublishableKey);
  const legacyAnon = (() => {
    if (!/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(supabasePublishableKey)) return false;
    try {
      const payload = supabasePublishableKey.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
      return JSON.parse(atob(payload)).role === 'anon';
    } catch {
      return false;
    }
  })();
  if (![expected, expected + '/'].includes(supabaseUrl) || !(publishable || legacyAnon)) {
    throw new Error('Maram pilot requires the isolated Maram URL and its public client key.');
  }
}

const safeSupabaseFetch: typeof fetch = async (input, init) => {
  const response = await fetch(input as any, init as any);
  try {
    const url = typeof input === 'string' ? input : String((input as Request)?.url || '');
    if ((response.status === 401 || response.status === 403) && (url.includes('/auth/v1/user') || url.includes('/settings'))) {
      localStorage.removeItem('moldatk_session');
      window.dispatchEvent(new CustomEvent('moldatk-auth-expired'));
    }
  } catch (e) {}
  return response;
};

export const supabase = createClient(supabaseUrl, supabasePublishableKey, {
  global: { fetch: safeSupabaseFetch },
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: true,
  },
});
