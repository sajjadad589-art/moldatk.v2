export type AdSlot = 'settings_top' | 'app_entry';
export function safeAdUrl(input?: string | null): string | null {
  const value = input?.trim();
  if (!value || /[\s\\]/.test(value)) return null;
  try {
    const url = new URL(value.includes('://') ? value : 'https://' + value);
    if (!['https:', 'http:'].includes(url.protocol) || !url.hostname || url.username || url.password) return null;
    return url.href;
  } catch { return null; }
}
