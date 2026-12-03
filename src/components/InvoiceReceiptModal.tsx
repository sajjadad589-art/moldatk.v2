import React, { useEffect, useRef, useState } from 'react';
import { X, Printer, Share2 } from 'lucide-react';
import { Subscriber, GeneratorSpecs, SubscriptionTierPricing, SubscriberInvoice, InvoiceTemplateSettings } from '../types';
import { formatCurrency, formatNumberArabic } from '../utils/formatters';
import { hasSunmiReceiptPrinter, isNativeAndroid, printSunmiReceipt } from '../utils/sunmiPrinter';
import { printReceiptUsingSystem } from '../utils/receiptSystemPrint';
import { ensureSubscriberPortalLink, makeSubscriberPortalQr, recordSubscriberReceiptPayment } from '../lib/subscriberPortal';
import { normalizeInvoiceTemplate } from '../lib/invoiceTemplate';

interface InvoiceReceiptModalProps {
  isOpen: boolean;
  onClose: () => void;
  subscriber: Subscriber | null;
  generatorSpecs: GeneratorSpecs;
  generatorId?: string | null;
  pricingTiers: SubscriptionTierPricing[];
  invoiceTemplate: InvoiceTemplateSettings;
  onMarkAsPaid: (subId: string) => void;
  autoPrint?: boolean;
  invoice?: SubscriberInvoice | null;
}

const clean = (value?: string | null) => (value || '').trim();

export const InvoiceReceiptModal: React.FC<InvoiceReceiptModalProps> = ({
  isOpen,
  onClose,
  subscriber,
  generatorSpecs,
  generatorId,
  pricingTiers,
  invoiceTemplate,
  autoPrint = false,
  invoice = null,
}) => {
  const lastAutoPrintedReceiptRef = useRef('');
  const lastRecordedReceiptRef = useRef('');
  const receiptElement = useRef<HTMLDivElement>(null);
  const printInFlight = useRef(false);
  const [printing, setPrinting] = useState(false);
  const [printError, setPrintError] = useState('');
  const [printAnimationKey, setPrintAnimationKey] = useState(0);
  const [qr, setQr] = useState<{ key: string; url: string; qrDataUrl: string }>();
  const template = normalizeInvoiceTemplate(invoiceTemplate);
  const customQrUrl = template.portalQrUrl;
  const subscriberId = subscriber?.id;
  const qrKey = template.showQr && isOpen
    ? customQrUrl || (generatorId && subscriberId ? JSON.stringify([generatorId, subscriberId]) : '')
    : '';
  const receiptQr = qrKey && qr?.key === qrKey ? qr : undefined;
  const portalUrl = receiptQr?.url ?? '';
  const portalQrDataUrl = receiptQr?.qrDataUrl ?? '';

  const currentTierType = invoice ? invoice.tier : subscriber?.tier;
  const currentTier = pricingTiers.find(p => p.type === currentTierType || p.id === currentTierType);
  const isCancelled = invoice?.status === 'cancelled';
  const isPaid = invoice ? invoice.status === 'paid' : subscriber?.paymentStatus === 'paid';
  const isPartial = invoice ? invoice.status === 'partial' : subscriber?.paymentStatus === 'partial';
  const isFree = invoice ? invoice.status === 'free' : (subscriber?.paymentStatus === 'free' || subscriber?.tier === 'free');

  const amperes = invoice?.amperes ?? subscriber?.amperes ?? 0;
  const pricePerAmp = invoice?.pricePerAmpere ?? currentTier?.pricePerAmpere ?? 0;
  const totalAmount = invoice?.totalAmount ?? subscriber?.amountDue ?? 0;
  const paidAmount = invoice?.paidAmount ?? subscriber?.amountPaid ?? (isPaid ? totalAmount : 0);
  const remainingAmount = invoice?.remainingAmount ?? Math.max(0, totalAmount - paidAmount);
  const paymentAmount = isFree ? 0 : (paidAmount > 0 ? paidAmount : totalAmount);
  const paymentMonth = clean(invoice?.monthNameAr);
  const receiptNumber = clean(invoice?.receiptNumber);
  const issueDate = clean(invoice?.paymentDate || invoice?.issueDate || subscriber?.lastPaymentDate) || new Date().toISOString().split('T')[0];
  const previousDebtBefore = Math.max(0, Number(invoice?.previousDebtBefore || 0));
  const currentCharge = Math.max(0, Number(invoice?.currentCharge ?? invoice?.totalAmount ?? 0));
  const totalBeforePayment = Math.max(0, Number(invoice?.totalBeforePayment ?? (previousDebtBefore + currentCharge)));
  const appliedToPreviousDebt = Math.max(0, Number(invoice?.appliedToPreviousDebt || 0));
  const appliedToCurrentMonth = Math.max(0, Number(invoice?.appliedToCurrentMonth || 0));
  const totalOutstandingAfter = Math.max(0, Number(invoice?.totalOutstandingAfter ?? remainingAmount));
  const generatorName = clean(template.headerTitle) || clean(generatorSpecs.generatorName) || 'المولدة';
  const lineName = clean(subscriber?.lineName || subscriber?.line);
  const phone = clean(subscriber?.phone);

  const finalized = Boolean(invoice && !isFree && (isPaid || isPartial) && Number(invoice.paidAmount || 0) > 0);
  const statusText = isCancelled ? 'ملغي' : isFree ? 'مجاني' : isPaid ? 'مسدد' : isPartial ? 'تسديد جزئي' : 'غير مسدد';

  // WORKMODE_RECEIPT_SIMPLE_DATE_MONTH_REPAIR
  const formatReceiptDate = (value?: string) => {
    const d = value ? new Date(value) : new Date();
    const safeDate = Number.isNaN(d.getTime()) ? new Date() : d;
    const datePart = new Intl.DateTimeFormat('ar-IQ-u-nu-latn', { day: 'numeric', month: 'numeric', year: 'numeric' }).format(safeDate);
    const timePart = new Intl.DateTimeFormat('ar-IQ-u-nu-latn', { hour: '2-digit', minute: '2-digit', hour12: true }).format(safeDate).replace('AM', 'ص').replace('PM', 'م');
    return datePart + '    ' + timePart;
  };
  const formatReceiptMonth = (raw?: string) => {
    const text = clean(raw);
    if (!text) return '';
    const iso = text.match(/(20\d{2})[-\/](\d{1,2})/);
    if (iso) return String(Number(iso[2])) + '-' + iso[1];
    const named = text.match(/شهر\s*(\d{1,2}).*?(20\d{2})/);
    if (named) return String(Number(named[1])) + '-' + named[2];
    return text;
  };
  const displayIssueDate = formatReceiptDate(issueDate);
  const displayPaymentMonth = formatReceiptMonth(paymentMonth || invoice?.monthId);

  // MOLDATK_SUBSCRIBER_PORTAL_QR_V1
  useEffect(() => {
    if (!qrKey) return;
    let cancelled = false;
    const link = customQrUrl
      ? makeSubscriberPortalQr(customQrUrl).then(qrDataUrl => ({ url: customQrUrl, qrDataUrl }))
      : generatorId && subscriberId ? ensureSubscriberPortalLink(generatorId, subscriberId) : undefined;
    if (!link) return;
    void link
      .then(link => {
        if (cancelled) return;
        setQr({ key: qrKey, url: link.url, qrDataUrl: link.qrDataUrl });
      })
      .catch(error => {
        if (!cancelled) console.warn('تعذر تجهيز رابط حساب المشترك للوصول:', error);
      });

    return () => { cancelled = true; };
  }, [qrKey, customQrUrl, generatorId, subscriberId]);

  // MOLDATK_PORTAL_RECEIPT_LEDGER_V1
  // Persist the finalized receipt itself, not only the subscriber/invoice summary.
  // This makes the public QR page able to show exact prior receipt numbers and amounts.
  useEffect(() => {
    if (!isOpen || !finalized || !generatorId || !subscriber?.id || !receiptNumber) return;
    const ledgerKey = `${generatorId}:${subscriber.id}:${receiptNumber}`;
    if (lastRecordedReceiptRef.current === ledgerKey) return;
    lastRecordedReceiptRef.current = ledgerKey;

    void recordSubscriberReceiptPayment({
      generatorId,
      subscriberId: subscriber.id,
      receiptNumber,
      amount: paymentAmount,
      receivedAt: invoice?.paymentDate || invoice?.issueDate || subscriber.lastPaymentDate || new Date().toISOString(),
      collectorName: invoice?.collectorName,
      snapshot: {
        monthId: invoice?.monthId,
        monthNameAr: invoice?.monthNameAr,
        issueDate: invoice?.issueDate,
        paymentDate: invoice?.paymentDate,
        amperes,
        totalAmount: invoice?.totalAmount,
        paidAmount: paymentAmount,
        remainingAmount: invoice?.remainingAmount,
        status: invoice?.status,
        receiptNumber,
        collectorName: invoice?.collectorName,
        previousDebtBefore,
        currentCharge,
        totalBeforePayment,
        appliedToPreviousDebt,
        appliedToCurrentMonth,
        totalOutstandingAfter,
        paymentAllocations: invoice?.paymentAllocations,
        notes: invoice?.notes,
      },
    }).catch(error => {
      lastRecordedReceiptRef.current = '';
      console.warn('تعذر حفظ سجل وصل المشترك للبوابة:', error);
    });
  }, [
    isOpen,
    finalized,
    generatorId,
    subscriber?.id,
    subscriber?.lastPaymentDate,
    receiptNumber,
    paymentAmount,
    invoice?.paymentDate,
    invoice?.issueDate,
    invoice?.collectorName,
    invoice?.monthId,
    invoice?.monthNameAr,
    invoice?.totalAmount,
    invoice?.remainingAmount,
    invoice?.status,
    invoice?.notes,
    invoice?.paymentAllocations,
    amperes,
    previousDebtBefore,
    currentCharge,
    totalBeforePayment,
    appliedToPreviousDebt,
    appliedToCurrentMonth,
    totalOutstandingAfter,
  ]);

  // AUTO_CLOSE_RECEIPT_AFTER_PRINT_V1
  // Payment flows open the receipt with autoPrint=true. Once printing succeeds,
  // close only that receipt preview automatically; manual receipt viewing stays unchanged.
  const closeAfterAutomaticPrint = () => {
    if (!autoPrint) return;
    window.setTimeout(() => onClose(), 220);
  };

  const handlePrint = async (mode: 'system' | 'sunmi' | 'auto') => {
    if (!finalized || printInFlight.current) return;
    printInFlight.current = true;
    setPrinting(true);
    setPrintError('');

    const openSystemPrint = async () => {
      if (!receiptElement.current) throw new Error('Receipt unavailable');
      await printReceiptUsingSystem(receiptElement.current, template.paperSize);
    };

    try {
      if (mode === 'system' || !isNativeAndroid() || (mode === 'auto' && !await hasSunmiReceiptPrinter())) {
        await openSystemPrint();
        return;
      }

      let printPortalUrl = portalUrl;
      let printPortalQrDataUrl = portalQrDataUrl;
      if (qrKey && !printPortalQrDataUrl) {
        try {
          if (customQrUrl) {
            printPortalUrl = customQrUrl;
            printPortalQrDataUrl = await makeSubscriberPortalQr(customQrUrl);
          } else if (generatorId && subscriberId) {
            const link = await ensureSubscriberPortalLink(generatorId, subscriberId);
            printPortalUrl = link.url;
            printPortalQrDataUrl = link.qrDataUrl;
          }
          setQr({ key: qrKey, url: printPortalUrl, qrDataUrl: printPortalQrDataUrl });
        } catch (error) {
          console.warn('رابط المشترك غير متاح للطباعة حالياً', error);
        }
      }

      setPrintAnimationKey(key => key + 1);
      try {
        const submitted = await printSunmiReceipt({
          header: generatorName,
          systemTitle: template.systemBrandText,
          subTitle: template.subTitle,
          location: template.locationAddress,
          ownerPhone: template.ownerPhone,
          receiptNumber,
          subscriberName: subscriber?.fullName || '',
          subscriberCode: '',
          phone,
          lineName,
          amperes: amperes > 0 ? `${formatNumberArabic(amperes)} أمبير` : '',
          pricePerAmp: pricePerAmp > 0 ? formatCurrency(pricePerAmp) : '',
          month: displayPaymentMonth,
          status: statusText,
          collector: invoice?.collectorName || '',
          totalAmount: isFree ? 'مجاني' : formatCurrency(paymentAmount),
          paidAmount: isFree ? 'مجاني' : formatCurrency(paymentAmount),
          remainingAmount: totalOutstandingAfter > 0 ? formatCurrency(totalOutstandingAfter) : '',
          previousDebt: previousDebtBefore > 0 ? formatCurrency(previousDebtBefore) : '',
          currentCharge: formatCurrency(currentCharge),
          totalBeforePayment: formatCurrency(totalBeforePayment),
          appliedToPreviousDebt: appliedToPreviousDebt > 0 ? formatCurrency(appliedToPreviousDebt) : '',
          appliedToCurrentMonth: appliedToCurrentMonth > 0 ? formatCurrency(appliedToCurrentMonth) : '',
          totalOutstandingAfter: totalOutstandingAfter > 0 ? formatCurrency(totalOutstandingAfter) : '0 د.ع',
          note: template.footerNotes,
          issueDate: displayIssueDate,
          printTime: new Date().toLocaleTimeString('ar-IQ-u-nu-latn', { hour: '2-digit', minute: '2-digit' }),
          portalUrl: printPortalUrl,
          qrDataUrl: template.showQr ? printPortalQrDataUrl : '',
          showLogo: template.showLogo,
          showSystemBrand: template.showSystemBrand,
          showGeneratorName: template.showGeneratorName,
          showSubTitle: template.showSubTitle,
          showDate: template.showDate,
          showReceiptNumber: template.showReceiptNumber,
          showSubscriberName: template.showSubscriberName,
          showPhone: template.showPhone,
          showOwnerPhone: template.showOwnerPhone,
          showLocationAddress: template.showLocationAddress,
          showLineName: template.showLineName,
          showAmperes: template.showAmperes,
          showPricePerAmp: template.showPricePerAmp,
          showPaymentMonth: template.showPaymentMonth,
          showPaymentStatus: template.showPaymentStatus,
          showCollectorName: template.showCollectorName,
          showPreviousDebt: template.showPreviousDebt,
          showCurrentCharge: template.showCurrentCharge,
          showTotalBeforePayment: template.showTotalBeforePayment,
          showAppliedToPreviousDebt: template.showAppliedToPreviousDebt,
          showAppliedToCurrentMonth: template.showAppliedToCurrentMonth,
          showRemainingAfterPayment: template.showRemainingAfterPayment,
          showReceivedAmount: template.showReceivedAmount,
          showThankYou: template.showThankYou,
          showQr: template.showQr,
          showFooterNotes: template.showFooterNotes,
          showFooterSystemText: template.showFooterSystemText,
          dateLabel: template.dateLabel,
          receiptNumberLabel: template.receiptNumberLabel,
          subscriberNameLabel: template.subscriberNameLabel,
          phoneLabel: template.phoneLabel,
          ownerPhoneLabel: template.ownerPhoneLabel,
          locationAddressLabel: template.locationAddressLabel,
          lineNameLabel: template.lineNameLabel,
          amperesLabel: template.amperesLabel,
          pricePerAmpLabel: template.pricePerAmpLabel,
          paymentMonthLabel: template.paymentMonthLabel,
          paymentStatusLabel: template.paymentStatusLabel,
          collectorNameLabel: template.collectorNameLabel,
          previousDebtLabel: template.previousDebtLabel,
          currentChargeLabel: template.currentChargeLabel,
          totalBeforePaymentLabel: template.totalBeforePaymentLabel,
          appliedToPreviousDebtLabel: template.appliedToPreviousDebtLabel,
          appliedToCurrentMonthLabel: template.appliedToCurrentMonthLabel,
          remainingAfterPaymentLabel: template.remainingAfterPaymentLabel,
          receivedAmountLabel: template.receivedAmountLabel,
          thankYouText: template.thankYouText,
          qrCaption: template.qrCaption,
          footerSystemText: template.footerSystemText,
        });
        if (submitted) {
          closeAfterAutomaticPrint();
          return;
        }
      } catch (error) {
        console.warn('تعذر إرسال الوصل إلى SUNMI', error);
      }

      setPrintError('تعذّر تأكيد الطباعة على SUNMI. تحقّق من الطابعة قبل إعادة الطباعة.');
    } catch (error) {
      console.error('تعذر فتح طباعة الوصل', error);
      setPrintError('تعذّر فتح الطباعة. تحقّق من خدمة الطباعة على جهازك.');
    } finally {
      printInFlight.current = false;
      setPrinting(false);
    }
  };

  useEffect(() => {
    const receiptKey = invoice?.id || invoice?.receiptNumber || '';
    if (!isNativeAndroid() || !isOpen || !subscriber || !autoPrint || !finalized || !receiptKey) return;
    if (lastAutoPrintedReceiptRef.current === receiptKey) return;
    const timer = window.setTimeout(() => {
      lastAutoPrintedReceiptRef.current = receiptKey;
      void handlePrint('auto');
    }, 220);
    return () => window.clearTimeout(timer);
  }, [isOpen, subscriber, invoice, autoPrint, finalized]);

  if (!isOpen || !subscriber) return null;

  const handleWhatsAppShare = () => {
    if (!finalized || isFree) return;
    const rows = [
      `*${generatorName}*`,
      `اسم المشترك: ${subscriber.fullName}`,
      displayPaymentMonth ? `شهر التسديد: ${displayPaymentMonth}` : '',
      pricePerAmp > 0 ? `سعر الأمبير الشهري: ${formatCurrency(pricePerAmp)}` : '',
      previousDebtBefore > 0 ? `دين سابق: ${formatCurrency(previousDebtBefore)}` : '',
      `استحقاق الشهر الحالي: ${formatCurrency(currentCharge)}`,
      `الإجمالي قبل التسديد: ${formatCurrency(totalBeforePayment)}`,
      `المبلغ المستلم: ${formatCurrency(paymentAmount)}`,
      appliedToCurrentMonth > 0 ? `تسديد الشهر الحالي: ${formatCurrency(appliedToCurrentMonth)}` : '',
      `المتبقي بعد التسديد: ${formatCurrency(totalOutstandingAfter)}` ,
      `التاريخ: ${displayIssueDate}`,
      `الحالة: ${statusText}`,
      portalUrl ? `متابعة الحساب: ${portalUrl}` : '',
      '',
      '*مولدتك*',
    ].filter(Boolean).join('\n');
    const phoneNum = phone ? phone.replace(/^0/, '') : '';
    const url = phoneNum
      ? `https://api.whatsapp.com/send?phone=964${phoneNum}&text=${encodeURIComponent(rows)}`
      : `https://api.whatsapp.com/send?text=${encodeURIComponent(rows)}`;
    window.open(url, '_blank');
  };

  const Row = ({ label, value, strong = false }: { label: string; value?: React.ReactNode; strong?: boolean }) => {
    if (value === undefined || value === null || value === '') return null;
    return <div className="receipt-row flex justify-between gap-3 py-1.5 border-b border-dotted border-black font-black text-black"><span className="receipt-label text-black font-black">{label}</span><span className={`receipt-value text-left text-black font-black ${strong ? 'text-sm' : ''}`}>{value}</span></div>;
  };

  return (
    <div className="moldatk-modal-viewport fixed inset-0 z-[170] flex items-start sm:items-center justify-center p-2 sm:p-4 bg-slate-950/75 backdrop-blur-sm overflow-y-auto font-['Cairo']" dir="rtl">
      <div className="moldatk-modal-surface relative w-full max-w-sm bg-white dark:bg-[#0f172a] rounded-2xl shadow-2xl border border-slate-200 dark:border-slate-800 overflow-hidden flex flex-col my-auto max-h-[calc(100dvh-env(safe-area-inset-top,0px)-env(safe-area-inset-bottom,0px)-1rem)]">
        <div className="receipt-hide-print sticky top-0 z-30 flex flex-col sm:flex-row sm:items-center justify-between gap-2 px-3 sm:px-4 py-2.5 sm:py-3 border-b border-slate-100 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/95">
          <span className="w-full sm:w-auto min-w-0 text-[11px] sm:text-xs leading-5 font-black text-slate-800 dark:text-slate-200 text-center sm:text-right">معاينة إيصال التسديد — {template.paperSize === 'thermal_80' ? '80 مم' : template.paperSize === 'a5' ? 'A5' : template.paperSize === 'a4' ? 'A4' : '58 مم'}</span>
          <div className="flex items-center justify-center sm:justify-end gap-2 w-full sm:w-auto shrink-0">
            <button type="button" onClick={handleWhatsAppShare} disabled={!finalized} className="p-2 rounded-lg bg-emerald-500/10 text-emerald-600 disabled:opacity-40 disabled:cursor-not-allowed" aria-label="مشاركة الوصل"><Share2 className="w-4 h-4" /></button>
            <button type="button" onClick={() => void handlePrint('system')} disabled={!finalized || printing} className="px-3 py-2 rounded-lg bg-[#0B1F3B] text-white disabled:bg-slate-300 disabled:text-black text-xs font-black flex items-center gap-1.5"><Printer className="w-4 h-4" />طباعة من الجهاز</button>
            {isNativeAndroid() && <button type="button" onClick={() => void handlePrint('sunmi')} disabled={!finalized || printing} className="px-2.5 py-2 rounded-lg border border-slate-300 text-xs font-black disabled:opacity-50">طباعة SUNMI</button>}
            <button type="button" onClick={onClose} className="p-2 rounded-lg text-black hover:bg-slate-100 dark:hover:bg-slate-800" aria-label="إغلاق"><X className="w-4 h-4" /></button>
          </div>
        </div>

        <div className="flex-1 min-h-0 p-3 sm:p-5 bg-slate-100 dark:bg-[#080d1a] overflow-y-auto overscroll-contain flex items-start justify-center">
          <div
            key={printAnimationKey}
            ref={receiptElement}
            id="thermal-receipt-printable"
            className={`bg-white text-black font-black rounded-xl px-3 pt-7 pb-5 shadow-lg border-2 border-black w-[260px] text-xs ${printAnimationKey > 0 ? 'receipt-screen-printing' : ''}`}
          >
            {/* MOLDATK_RECEIPT_TEMPLATE_V2 */}
            {(template.showLogo || template.showSystemBrand) && (
              <div className="receipt-system-brand text-center pb-2">
                {template.showLogo && <img src="/brand/moldatk-mark.svg" alt="مولدتك" className="receipt-logo mx-auto w-12 h-12 object-contain" />}
                {template.showSystemBrand && <div className="receipt-system-name text-xl font-black leading-none mt-1">{template.systemBrandText}</div>}
              </div>
            )}
            {template.showGeneratorName && (
              <div className="receipt-generator text-center text-base font-black border-2 border-slate-950 rounded-lg px-2 py-2">{generatorName}</div>
            )}
            {template.showSubTitle && clean(template.subTitle) && (
              <div className="text-center text-[10px] font-black mt-1">{template.subTitle}</div>
            )}
            {template.showDate && <Row label={template.dateLabel} value={displayIssueDate} strong />}
            {template.showReceiptNumber && receiptNumber && <Row label={template.receiptNumberLabel} value={<span dir="ltr">{receiptNumber}</span>} />}
            {template.showOwnerPhone && clean(template.ownerPhone) && <Row label={template.ownerPhoneLabel} value={<span dir="ltr">{template.ownerPhone}</span>} />}
            {template.showLocationAddress && clean(template.locationAddress) && <Row label={template.locationAddressLabel} value={template.locationAddress} />}

            <div className="receipt-divider border-t border-dashed border-slate-500 my-2" />
            {template.showSubscriberName && (
              <div className="py-1">
                <div className="text-[10px] font-black text-black">{template.subscriberNameLabel}</div>
                <div className="receipt-name text-lg font-black text-black leading-tight mt-0.5 tracking-tight">{subscriber.fullName}</div>
              </div>
            )}
            {template.showPhone && phone && <Row label={template.phoneLabel} value={<span dir="ltr">{phone}</span>} />}
            {template.showLineName && lineName && <Row label={template.lineNameLabel} value={lineName} />}
            {template.showAmperes && amperes > 0 && <Row label={template.amperesLabel} value={`${formatNumberArabic(amperes)} أمبير`} />}
            {template.showPricePerAmp && pricePerAmp > 0 && <Row label={template.pricePerAmpLabel} value={formatCurrency(pricePerAmp)} strong />}
            {template.showPaymentMonth && displayPaymentMonth && <Row label={template.paymentMonthLabel} value={displayPaymentMonth} strong />}
            {template.showPaymentStatus && <Row label={template.paymentStatusLabel} value={statusText} />}
            {template.showCollectorName && clean(invoice?.collectorName) && <Row label={template.collectorNameLabel} value={invoice?.collectorName} />}

            <div className="receipt-divider border-t border-dashed border-slate-500 my-2" />
            {template.showPreviousDebt && previousDebtBefore > 0 && <Row label={template.previousDebtLabel} value={formatCurrency(previousDebtBefore)} strong />}
            {template.showCurrentCharge && <Row label={template.currentChargeLabel} value={formatCurrency(currentCharge)} strong />}
            {template.showTotalBeforePayment && <Row label={template.totalBeforePaymentLabel} value={formatCurrency(totalBeforePayment)} strong />}

            <div className="receipt-divider border-t border-dashed border-slate-500 my-2" />
            {template.showAppliedToPreviousDebt && appliedToPreviousDebt > 0 && <Row label={template.appliedToPreviousDebtLabel} value={formatCurrency(appliedToPreviousDebt)} />}
            {template.showAppliedToCurrentMonth && appliedToCurrentMonth > 0 && <Row label={template.appliedToCurrentMonthLabel} value={formatCurrency(appliedToCurrentMonth)} />}
            {template.showRemainingAfterPayment && <Row label={template.remainingAfterPaymentLabel} value={formatCurrency(totalOutstandingAfter)} strong />}

            {template.showReceivedAmount && (
              <>
                <div className="receipt-divider border-t border-dashed border-slate-500 my-2" />
                <div className="receipt-total text-center border-2 border-slate-950 rounded-lg py-2 px-1">
                  <div className="text-[10px] font-black mb-0.5">{template.receivedAmountLabel}</div>
                  <div className="receipt-amount text-xl font-black tracking-tight leading-tight">{formatCurrency(paymentAmount)}</div>
                </div>
              </>
            )}

            {template.showThankYou && clean(template.thankYouText) && (
              <div className="text-center text-[10px] font-black py-3">{template.thankYouText}</div>
            )}
            {template.showFooterNotes && clean(template.footerNotes) && (
              <div className="text-center text-[9px] font-black py-2 whitespace-pre-wrap">{template.footerNotes}</div>
            )}
            {template.showQr && portalQrDataUrl && portalUrl && (
              <>
                <div className="receipt-divider border-t border-dashed border-slate-500 mb-2" />
                <div className="text-center text-[9px] font-black">{template.qrCaption}</div>
                <img src={portalQrDataUrl} alt="QR حساب المشترك" className="receipt-qr w-28 h-28 object-contain mx-auto my-2" />
              </>
            )}
            {template.showFooterSystemText && clean(template.footerSystemText) && (
              <>
                <div className="receipt-divider border-t border-dashed border-slate-500 mb-2" />
                <div className="text-center text-[8px] font-black text-black mt-1">{template.footerSystemText}</div>
              </>
            )}
          </div>
        </div>

        <div className="receipt-hide-print shrink-0 px-4 py-3 pb-[max(0.75rem,env(safe-area-inset-bottom,0px))] border-t border-slate-100 dark:border-slate-800 bg-slate-50 dark:bg-slate-900/80 text-center">
          <span className={`text-xs font-black ${finalized ? 'text-emerald-600' : 'text-amber-600'}`}>{finalized ? 'اختَر طابعة الجهاز أو الحفظ كملف PDF إذا كان متاحاً.' : 'أكمل التسديد أولاً حتى تتفعل الطباعة'}</span>
          {printError && <p role="alert" className="text-xs mt-1 text-rose-700">{printError}</p>}
        </div>
      </div>
    </div>
  );
};
