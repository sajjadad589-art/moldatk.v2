import React, { useEffect, useState } from 'react';
import { supabase } from '../../lib/supabase';
import { safeAdUrl } from '../../lib/advertising';
type Slide = { id: string; title: string | null; image_url: string; link_url: string | null; updated_at: string };
let shownThisRun = false;
export function EntryAdvertisement() {
  const [slide, setSlide] = useState<Slide | null>(null);
  const [imageReady, setImageReady] = useState(false);
  useEffect(() => {
    if (shownThisRun || !navigator.onLine) return;
    let cancelled = false;
    const fetchAd = async () => {
      try {
        const now = new Date().toISOString();
        const { data, error } = await supabase.from('app_ad_slides')
          .select('id,title,image_url,link_url,updated_at').eq('is_active', true).eq('slot_key','app_entry')
          .or(`starts_at.is.null,starts_at.lte.${now}`)
          .or(`ends_at.is.null,ends_at.gt.${now}`)
          .order('sort_order', { ascending: true }).limit(1).maybeSingle();
        if (cancelled || shownThisRun || error || !data || !safeAdUrl(data.image_url)) return;
        setSlide(data as Slide);
      } catch { /* Advertisement must never interrupt entry or billing. */ }
    };
    void fetchAd();
    return () => { cancelled = true; };
  }, []);
  const dismiss = () => { shownThisRun = true; setSlide(null); };
  useEffect(() => {
    if (!slide) return;
    const escape = (event: KeyboardEvent) => { if (event.key === 'Escape') dismiss(); };
    window.addEventListener('keydown', escape);
    return () => window.removeEventListener('keydown', escape);
  }, [slide]);
  useEffect(() => {
    if (!imageReady || !slide) return;
    const timer = window.setTimeout(() => setSlide(null), 4000);
    return () => window.clearTimeout(timer);
  }, [imageReady, slide]);
  if (!slide) return null;
  const link = safeAdUrl(slide.link_url);
  return <div className="fixed inset-x-3 top-20 z-50 mx-auto max-w-md rounded-2xl border border-slate-600 bg-slate-950 text-white shadow-2xl p-3" dir="rtl" role="region" aria-label="إعلان الدخول">
    <div className="flex items-center justify-between mb-2"><span className="text-xs text-slate-300">إعلان</span><button type="button" className="rounded-lg px-3 py-2 bg-slate-800 text-sm" onClick={dismiss}>إغلاق ×</button></div>
    <img src={slide.image_url} alt={slide.title || 'إعلان'} className="w-full max-h-[42vh] object-contain rounded-xl" onLoad={() => { shownThisRun = true; setImageReady(true); }} onError={dismiss} />
    {link && <a href={link} target="_blank" rel="noopener noreferrer" className="block text-center rounded-xl bg-blue-700 mt-2 p-3" onClick={dismiss}>مشاهدة العرض</a>}
  </div>;
}
