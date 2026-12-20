import type { ActiveUserSession } from '../types';

export const REMEMBER_MERCHANT_KEY = 'moldatk_remember_merchant_v1';
export const OFFLINE_SESSION_WINDOW_MS = 24 * 60 * 60 * 1000;

export type RememberedMerchant = {
  userId: string;
  generatorId: string;
  lastVerifiedAt: number;
};
type StorageView = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>;
type CachedAccess = {
  generatorId?: string;
  serverAccessActive?: boolean;
  accountStatus?: string;
  subscriptionStatus?: string;
  endsAt?: string;
};
type Candidate = { session: ActiveUserSession; marker: RememberedMerchant };

export function writeRememberMerchant(storage: StorageView, session: ActiveUserSession, enabled: boolean) {
  storage.removeItem(REMEMBER_MERCHANT_KEY);
  if (!enabled || session.role !== 'generator_admin' || !session.authUserId || !session.generatorId) return;
  storage.setItem(REMEMBER_MERCHANT_KEY, JSON.stringify({
    userId: session.authUserId,
    generatorId: session.generatorId,
    lastVerifiedAt: 0,
  }));
}

export function readRememberedMerchant(storage: StorageView): Candidate | null {
  try {
    const marker = JSON.parse(storage.getItem(REMEMBER_MERCHANT_KEY) || 'null') as RememberedMerchant | null;
    const session = JSON.parse(storage.getItem('moldatk_session') || 'null') as ActiveUserSession | null;
    if (session?.role !== 'generator_admin' || !session.authUserId || !session.generatorId ||
        marker?.userId !== session.authUserId || marker.generatorId !== session.generatorId ||
        !Number.isFinite(marker.lastVerifiedAt) || marker.lastVerifiedAt < 0) return null;
    return { marker, session };
  } catch {
    return null;
  }
}

export function canResumeMerchantOffline(candidate: Candidate, access: CachedAccess | null, now = Date.now()): boolean {
  const age = now - candidate.marker.lastVerifiedAt;
  const expiry = Date.parse(access?.endsAt || '');
  return candidate.marker.lastVerifiedAt > 0 &&
    age >= 0 && age < OFFLINE_SESSION_WINDOW_MS &&
    access?.generatorId === candidate.marker.generatorId &&
    access.accountStatus === 'active' &&
    access.subscriptionStatus === 'active' &&
    access.serverAccessActive === true &&
    Number.isFinite(expiry) && expiry > now;
}

export function touchRememberedMerchant(storage: StorageView, session: ActiveUserSession, now = Date.now()) {
  const candidate = readRememberedMerchant(storage);
  if (session.role !== 'generator_admin' || !candidate || candidate.marker.userId !== session.authUserId ||
      candidate.marker.generatorId !== session.generatorId) return;
  storage.setItem(REMEMBER_MERCHANT_KEY, JSON.stringify({ ...candidate.marker, lastVerifiedAt: now }));
}

export function isConfirmedSessionLoss(error: unknown): boolean {
  if (!error || typeof error !== 'object') return false;
  const e = error as { name?: string; code?: string };
  return e.name === 'AuthSessionMissingError' || [
    'session_not_found',
    'session_expired',
    'refresh_token_not_found',
    'refresh_token_already_used',
    'user_not_found',
    'user_banned',
  ].includes(e.code || '');
}
