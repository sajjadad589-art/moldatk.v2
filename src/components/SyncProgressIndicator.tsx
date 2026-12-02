import React, { useEffect, useState } from 'react';
import { createPortal } from 'react-dom';

type SyncDetail = {
  active?: boolean;
  progress?: number;
  message?: string;
  pending?: boolean;
};

type StatusState = {
  online: boolean;
  syncing: boolean;
  progress: number;
  pending: boolean;
  lastSync?: number;
};

export const SyncProgressIndicator: React.FC = () => {
  const [state, setState] = useState<StatusState>(() => ({
    online: typeof navigator !== 'undefined' ? navigator.onLine : false,
    syncing: false,
    progress: 0,
    pending: false,
  }));
  const [detailsOpen, setDetailsOpen] = useState(false);
  const [portalTarget, setPortalTarget] = useState<HTMLElement | null>(null);

  useEffect(() => {
    const refresh = () => setPortalTarget(document.getElementById('moldatk-sync-status-slot'));
    refresh();
    const observer = new MutationObserver(refresh);
    observer.observe(document.body, { childList: true, subtree: true });
    return () => observer.disconnect();
  }, []);

  useEffect(() => {
    const markOnline = () => setState(current => ({ ...current, online: true }));
    const markOffline = () => setState(current => ({ ...current, online: false, syncing: false, progress: 0 }));
    const onSync = (event: Event) => {
      const detail = (event as CustomEvent<SyncDetail>).detail || {};
      const online = navigator.onLine;
      const progress = Math.max(0, Math.min(100, Number(detail.progress || 0)));
      const syncing = Boolean(detail.active);
      const pending = Boolean(detail.pending);
      setState(current => ({ online, syncing, progress, pending,
        lastSync: online && !syncing && !pending && progress === 100 ? Date.now() : current.lastSync }));
    };
    window.addEventListener('online', markOnline);
    window.addEventListener('offline', markOffline);
    window.addEventListener('moldatk-sync-progress', onSync);
    const refresh = window.setInterval(() => setState(current => ({ ...current })), 30000);
    return () => {
      window.removeEventListener('online', markOnline);
      window.removeEventListener('offline', markOffline);
      window.removeEventListener('moldatk-sync-progress', onSync);
      window.clearInterval(refresh);
    };
  }, []);

  const connected = state.online && !state.pending && !state.syncing && Boolean(state.lastSync && Date.now() - state.lastSync < 120000);
  const label = !state.online ? 'غير متصل' : state.syncing ? 'جاري المزامنة' : state.pending ? 'بانتظار المزامنة' : connected ? 'متصل' : 'لم يتحقق الاتصال';
  const tone = connected ? 'text-emerald-300 border-emerald-500/50' : !state.online ? 'text-rose-300 border-rose-500/50' : 'text-amber-200 border-amber-500/50';
  const dot = connected ? 'bg-emerald-400' : !state.online ? 'bg-rose-400' : 'bg-amber-400';
  const badge = (
    <div className="relative" dir="rtl">
      <button type="button" className={`flex gap-1 items-center rounded-full px-2 py-1 border text-[10px] font-bold whitespace-nowrap ${tone}`}
        aria-expanded={detailsOpen} onClick={() => setDetailsOpen(value => !value)} aria-live="polite">
        <span className={`w-1.5 h-1.5 rounded-full ${dot}`} />{label}
      </button>
      {detailsOpen && <div className="absolute top-full right-0 mt-2 min-w-48 z-50 rounded-xl bg-slate-900 border border-slate-600 text-slate-100 p-3 text-xs shadow-xl space-y-2">
        <p>الشبكة: {state.online ? 'متاحة' : 'غير متاحة'}</p>
        <p>آخر مزامنة ناجحة: {state.lastSync ? new Date(state.lastSync).toLocaleTimeString('ar-IQ') : 'غير مؤكدة'}</p>
        <p>العمليات المعلقة: {state.pending ? 'توجد عمليات معلقة' : state.lastSync ? 'لا توجد بحسب آخر تحديث' : 'غير معروف'}</p>
      </div>}
    </div>
  );
  if (portalTarget) return createPortal(badge, portalTarget);
  return null;
};
