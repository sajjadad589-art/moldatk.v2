package com.mwaldatk.app;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.BitmapFactory;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.pdf.PdfDocument;
import android.os.Handler;
import android.os.Looper;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.os.ParcelFileDescriptor;
import android.print.PageRange;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintDocumentInfo;
import android.print.PrintManager;
import android.print.pdf.PrintedPdfDocument;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.util.Base64;

import com.sunmi.peripheral.printer.InnerPrinterCallback;
import com.sunmi.peripheral.printer.InnerPrinterException;
import com.sunmi.peripheral.printer.InnerPrinterManager;
import com.sunmi.peripheral.printer.SunmiPrinterService;

import java.util.ArrayList;
import java.io.ByteArrayOutputStream;
import java.util.List;
import java.util.concurrent.atomic.AtomicBoolean;

import android.content.Context;
import android.app.Activity;
import android.os.Build;
import org.json.JSONObject;
import org.json.JSONArray;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

// Native Flutter adapter. Submission to the printer service is NOT proof
// that the paper was printed. No automatic print retries.
public final class FlutterSunmiBridge implements MethodChannel.MethodCallHandler {
    private final Context context;
    private final Activity activity;
    private final AtomicBoolean diagnosticInFlight = new AtomicBoolean(false);
    private final Handler main = new Handler(Looper.getMainLooper());
    private volatile SunmiPrinterService printerService;
    private volatile boolean binding = false;
    private volatile boolean closed = false;

    public FlutterSunmiBridge(Activity activity) {
        this.activity = activity;
        this.context = activity.getApplicationContext();
    }

    private final InnerPrinterCallback callback = new InnerPrinterCallback() {
        @Override
        protected void onConnected(SunmiPrinterService service) {
            if (!closed) printerService = service;
            binding = false;
        }
        @Override
        protected void onDisconnected() {
            printerService = null;
            binding = false;
        }
    };

    private void bindPrinter() {
        if (closed || binding || printerService != null) return;
        binding = true;
        try {
            if (!InnerPrinterManager.getInstance().bindService(context, callback)) binding = false;
        } catch (Exception ignored) {
            binding = false;
        }
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        if (closed) { result.error("closed", "Printer bridge closed", null); return; }
        if ("isAvailable".equals(call.method)) {
            if (Build.VERSION.SDK_INT >= 23) bindPrinter();
            result.success(Build.VERSION.SDK_INT >= 23 && printerService != null);
            return;
        }
        if ("printDiagnostic".equals(call.method)) {
            printDiagnostic(result);
            return;
        }
        if ("printSampleReceipt".equals(call.method)) {
            printSampleReceipt(result, false);
            return;
        }
        if ("printSampleLumpReceipt".equals(call.method)) {
            printSampleReceipt(result, true);
            return;
        }
        if ("printStagingReceipt".equals(call.method)) {
            printStagingReceipt(call, result);
            return;
        }
        if ("printDemoReceipt".equals(call.method) || "openDemoPrintDialog".equals(call.method)
                || "createDemoReceiptPdf".equals(call.method)) {
            printDemoReceipt(call, result);
            return;
        }
        // Print is deliberately disabled until an authenticated verified
        // receipt flow and real SUNMI hardware acceptance test are complete.
        if ("printReceipt".equals(call.method)) {
            result.error("disabled", "Receipt printing is not enabled", null);
            return;
        }
        result.notImplemented();
    }

    private void printDiagnostic(MethodChannel.Result result) {
        // Debug installation only. The native side constructs the entire
        // diagnostic payload; no arbitrary receipt or financial data accepted.
        if (!"com.mwaldatk.app.dev".equals(context.getPackageName())) {
            result.error("disabled", "Diagnostic requires debug installation", null);
            return;
        }
        final SunmiPrinterService service = printerService;
        if (service == null || closed || Build.VERSION.SDK_INT < 23) {
            bindPrinter();
            result.success("unavailable");
            return;
        }
        if (!diagnosticInFlight.compareAndSet(false, true)) {
            result.success("busy");
            return;
        }
        new Thread(() -> {
            Bitmap bitmap = null;
            boolean attempted = false;
            String outcome;
            try {
                bitmap = buildDiagnosticBitmap();
                if (closed || printerService != service) {
                    outcome = "unavailable";
                } else {
                    attempted = true;
                    service.printerInit(null);
                    service.setAlignment(1, null);
                    service.printBitmap(bitmap, null);
                    service.lineWrap(1, null);
                    // Binder accepted the calls; paper output is not confirmed.
                    outcome = "submitted";
                }
            } catch (Exception e) {
                outcome = attempted ? "unknown" : "unavailable";
            } finally {
                if (bitmap != null) bitmap.recycle();
                diagnosticInFlight.set(false);
            }
            final String status = outcome;
            main.post(() -> result.success(status));
        }, "moldatk-sunmi-diagnostic").start();
    }

    private Bitmap buildDiagnosticBitmap() {
        Bitmap bitmap = Bitmap.createBitmap(384, 210, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(bitmap);
        canvas.drawColor(Color.WHITE);
        StaticLayout heading = buildLayout(new DrawLine("مولدتك — اختبار الطابعة", 24f, true, Layout.Alignment.ALIGN_CENTER, 6));
        StaticLayout note = buildLayout(new DrawLine("اختبار تقني فقط\nليس إيصال تسديد", 21f, true, Layout.Alignment.ALIGN_CENTER, 4));
        canvas.save();
        canvas.translate(PADDING, 24);
        heading.draw(canvas);
        canvas.translate(0, heading.getHeight() + 18);
        note.draw(canvas);
        canvas.restore();
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        paint.setColor(Color.BLACK);
        paint.setStrokeWidth(3);
        canvas.drawLine(16, 182, 368, 182, paint);
        return bitmap;
    }

    private void printStagingReceipt(MethodCall call, MethodChannel.Result result) {
        if (!"com.mwaldatk.app.dev".equals(context.getPackageName())) {
            result.error("disabled", "Staging receipt requires debug installation", null);
            return;
        }
        final JSONObject ticket = new JSONObject();
        try {
            String[] required = {"header", "receiptNumber", "subscriberName", "subscriberCode",
                    "amperes", "pricePerAmp", "month", "status", "collector", "issueDate",
                    "totalAmount", "paidAmount", "previousDebt", "currentCharge",
                    "totalBeforePayment", "appliedToPreviousDebt", "appliedToCurrentMonth",
                    "totalOutstandingAfter", "remainingAmount"};
            for (String key : required) {
                Object raw = call.argument(key);
                if (!(raw instanceof String) || ((String) raw).trim().isEmpty() || ((String) raw).length() > 240) {
                    throw new IllegalArgumentException("Invalid field");
                }
                ticket.put(key, raw);
            }
            if (!ticket.getString("receiptNumber").matches("REC-[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}")) {
                throw new IllegalArgumentException("Invalid receipt ID");
            }
            for (String key : new String[]{"phone", "lineName"}) {
                Object raw = call.argument(key);
                if (raw instanceof String && ((String) raw).length() <= 200) ticket.put(key, raw);
            }
            ticket.put("systemTitle", "مولدتك — اختبار فقط");
            ticket.put("note", "نسخة اختبار — ليست وصلاً مالياً معتمداً");
            ticket.put("showQr", false);
            ticket.put("showThankYou", false);
            ticket.put("showAppliedToPreviousDebt", true);
        } catch (Exception e) {
            result.error("invalid", "Invalid staging receipt", null);
            return;
        }
        submitReceipt(ticket, result);
    }

    // Fixed synthetic data, no caller-supplied fields, server or customer data.
    private void printSampleReceipt(MethodChannel.Result result, boolean lump) {
        if (!"com.mwaldatk.app.dev".equals(context.getPackageName())) {
            result.error("disabled", "Sample receipt requires debug installation", null);
            return;
        }
        final JSONObject ticket = new JSONObject();
        try {
            ticket.put("header", "مولدة تجريبية — بيانات وهمية");
            ticket.put("systemTitle", "مولدتك — اختبار فقط");
            ticket.put("receiptNumber", "TEST-NOT-A-PAYMENT");
            ticket.put("subscriberName", "مشترك افتراضي لاختبار النص العربي الطويل");
            ticket.put("subscriberCode", "TEST-001");
            ticket.put("phone", "");
            ticket.put("lineName", "كابينة تجريبية");
            ticket.put("amperes", "5");
            ticket.put("pricePerAmp", "8000 د.ع");
            ticket.put("month", "شهر تجريبي");
            ticket.put("status", "اختبار فقط");
            ticket.put("collector", "اسم افتراضي");
            ticket.put("issueDate", "2026-01-01 12:00");
            ticket.put("totalAmount", "40000 د.ع");
            ticket.put("paidAmount", "45000 د.ع");
            ticket.put("previousDebt", "30000 د.ع");
            ticket.put("currentCharge", "40000 د.ع");
            ticket.put("totalBeforePayment", "70000 د.ع");
            ticket.put("appliedToPreviousDebt", "30000 د.ع");
            ticket.put("appliedToCurrentMonth", "15000 د.ع");
            ticket.put("totalOutstandingAfter", "25000 د.ع");
            ticket.put("remainingAmount", "25000 د.ع");
            if (lump) {
                ticket.put("receiptNumber", "TEST-LUMP-NOT-A-PAYMENT");
                ticket.put("status", "تسديد مقطوع — اختبار فقط");
                ticket.put("waivedAmount", "25000 د.ع");
                ticket.put("totalOutstandingAfter", "0 د.ع");
                ticket.put("remainingAmount", "0 د.ع");
            }
            ticket.put("note", "بيانات وهمية للاختبار — ليس وصلاً مالياً");
            ticket.put("showQr", false);
            ticket.put("showThankYou", false);
            ticket.put("showAppliedToPreviousDebt", true);
        } catch (Exception e) {
            result.error("invalid", "Sample receipt unavailable", null);
            return;
        }
        submitReceipt(ticket, result);
    }

    private void printDemoReceipt(MethodCall call, MethodChannel.Result result) {
        if (!"com.mwaldatk.app.dev".equals(context.getPackageName())) {
            result.error("disabled", "Demo receipt requires preview installation", null);
            return;
        }
        final JSONObject ticket = new JSONObject();
        try {
            for (String key : new String[]{"headers", "rows", "footers"}) {
                Object raw = call.argument(key);
                if (!(raw instanceof List)) throw new IllegalArgumentException("Invalid receipt section");
                List<?> list = (List<?>) raw;
                int maximum = key.equals("rows") ? 60 : 3;
                if (list.size() > maximum) throw new IllegalArgumentException("Receipt section is too long");
                JSONArray section = new JSONArray();
                for (Object item : list) {
                    if (key.equals("rows")) {
                        if (!(item instanceof List) || ((List<?>) item).size() != 2) {
                            throw new IllegalArgumentException("Invalid receipt row");
                        }
                        List<?> pair = (List<?>) item;
                        section.put(new JSONArray().put(receiptText(pair.get(0), 160))
                                .put(receiptText(pair.get(1), 240)));
                    } else {
                        section.put(receiptText(item, 160));
                    }
                }
                ticket.put(key.equals("rows") ? "demoRows" : key, section);
            }
            ticket.put("showLogo", Boolean.TRUE.equals(call.argument("showLogo")));
            for (String key : new String[]{"qrCaption", "footerSystemText", "qrDataUrl"}) {
                Object raw = call.argument(key);
                if (raw != null) ticket.put(key, receiptText(raw, key.equals("qrDataUrl") ? 60000 : 160));
            }
        } catch (Exception e) {
            result.error("invalid", "Invalid demo receipt", null);
            return;
        }
        switch (call.method) {
            case "openDemoPrintDialog": openSystemPrint(ticket, result); break;
            case "createDemoReceiptPdf": exportReceiptPdf(ticket, result); break;
            default: submitReceipt(ticket, result);
        }
    }

    private void exportReceiptPdf(JSONObject ticket, MethodChannel.Result result) {
        new Thread(() -> {
            Bitmap receipt = null;
            PdfDocument document = null;
            try (ByteArrayOutputStream bytes = new ByteArrayOutputStream()) {
                receipt = buildReceiptBitmap(ticket);
                int width = 165; // 58 mm in PDF points, rounded up.
                int height = (int) Math.ceil((double) receipt.getHeight() * width / receipt.getWidth());
                document = new PdfDocument();
                PdfDocument.Page page = document.startPage(new PdfDocument.PageInfo.Builder(width, height, 0).create());
                page.getCanvas().drawBitmap(receipt, null, new Rect(0, 0, width, height), null);
                document.finishPage(page);
                document.writeTo(bytes);
                byte[] pdf = bytes.toByteArray();
                main.post(() -> result.success(pdf));
            } catch (Exception error) {
                main.post(() -> result.error("pdf", "Could not generate receipt PDF", null));
            } finally {
                if (document != null) document.close();
                if (receipt != null) receipt.recycle();
            }
        }, "moldatk-receipt-pdf").start();
    }

    private void openSystemPrint(JSONObject ticket, MethodChannel.Result result) {
        PrintManager printer = (PrintManager) activity.getSystemService(Context.PRINT_SERVICE);
        if (printer == null) {
            result.success("unavailable");
            return;
        }
        new Thread(() -> {
            try {
                Bitmap receipt = buildReceiptBitmap(ticket);
                main.post(() -> {
                    try {
                        if (closed || activity.isFinishing() || activity.isDestroyed()) {
                            receipt.recycle();
                            result.success("unavailable");
                            return;
                        }
                        int widthMils = 2283; // 58 mm roll.
                        int heightMils = Math.max(1575, (int) Math.ceil(
                                (double) receipt.getHeight() * widthMils / receipt.getWidth()));
                        PrintAttributes attributes = new PrintAttributes.Builder()
                                .setMediaSize(new PrintAttributes.MediaSize("moldatk_roll", "58 mm", widthMils, heightMils))
                                .setMinMargins(PrintAttributes.Margins.NO_MARGINS)
                                .setColorMode(PrintAttributes.COLOR_MODE_MONOCHROME)
                                .build();
                        printer.print("Moldatk receipt", new DemoReceiptDocument(receipt), attributes);
                        result.success("submitted");
                    } catch (Exception error) {
                        receipt.recycle();
                        result.success("unavailable");
                    }
                });
            } catch (Exception error) {
                main.post(() -> result.success("unavailable"));
            }
        }, "moldatk-android-receipt").start();
    }

    private final class DemoReceiptDocument extends PrintDocumentAdapter {
        private static final float MAX_RECEIPT_WIDTH_POINTS = 226.8f; // 80 mm.
        private final Bitmap receipt;
        private PrintAttributes attributes;
        private int sourceRowsPerPage;
        private int pageCount;

        DemoReceiptDocument(Bitmap receipt) { this.receipt = receipt; }

        @Override
        public void onLayout(PrintAttributes oldAttributes, PrintAttributes newAttributes,
                CancellationSignal cancellation, LayoutResultCallback callback, Bundle extras) {
            if (cancellation.isCanceled()) {
                callback.onLayoutCancelled();
                return;
            }
            PrintedPdfDocument document = null;
            try {
                document = new PrintedPdfDocument(activity, newAttributes);
                Rect content = document.getPageContentRect();
                if (content.width() <= 0 || content.height() <= 0) {
                    callback.onLayoutFailed("Invalid print margins");
                    return;
                }
                float scale = Math.min(MAX_RECEIPT_WIDTH_POINTS, content.width()) / receipt.getWidth();
                sourceRowsPerPage = Math.max(1, (int) (content.height() / scale));
                pageCount = (receipt.getHeight() + sourceRowsPerPage - 1) / sourceRowsPerPage;
                attributes = newAttributes;
                PrintDocumentInfo info = new PrintDocumentInfo.Builder("Moldatk-receipt.pdf")
                        .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                        .setPageCount(pageCount)
                        .build();
                callback.onLayoutFinished(info, !newAttributes.equals(oldAttributes));
            } catch (Exception error) {
                callback.onLayoutFailed("Could not lay out receipt");
            } finally {
                if (document != null) document.close();
            }
        }

        @Override
        public void onWrite(PageRange[] pages, ParcelFileDescriptor destination,
                CancellationSignal cancellation, WriteResultCallback callback) {
            List<PageRange> written = new ArrayList<>();
            PrintedPdfDocument document = null;
            try (ParcelFileDescriptor.AutoCloseOutputStream stream =
                    new ParcelFileDescriptor.AutoCloseOutputStream(destination)) {
                document = new PrintedPdfDocument(activity, attributes);
                Rect content = document.getPageContentRect();
                float width = Math.min(MAX_RECEIPT_WIDTH_POINTS, content.width());
                float scale = width / receipt.getWidth();
                float left = (content.width() - width) / 2;
                for (int index = 0; index < pageCount; index++) {
                    if (cancellation.isCanceled()) {
                        callback.onWriteCancelled();
                        return;
                    }
                    boolean selected = false;
                    for (PageRange range : pages) {
                        if (range.getStart() <= index && index <= range.getEnd()) selected = true;
                    }
                    if (!selected) continue;
                    int top = index * sourceRowsPerPage;
                    int bottom = Math.min(top + sourceRowsPerPage, receipt.getHeight());
                    android.graphics.pdf.PdfDocument.Page page = document.startPage(index);
                    page.getCanvas().drawBitmap(receipt, new Rect(0, top, receipt.getWidth(), bottom),
                            new RectF(left, 0, left + width, (bottom - top) * scale), null);
                    document.finishPage(page);
                    written.add(new PageRange(index, index));
                }
                document.writeTo(stream);
            } catch (Exception error) {
                callback.onWriteFailed("Could not prepare receipt PDF");
                return;
            } finally {
                if (document != null) document.close();
            }
            callback.onWriteFinished(written.toArray(new PageRange[0]));
        }

        @Override
        public void onFinish() { receipt.recycle(); }
    }

    private String receiptText(Object value, int maximum) {
        if (!(value instanceof String) || ((String) value).length() > maximum) {
            throw new IllegalArgumentException("Invalid receipt text");
        }
        return ((String) value).trim();
    }

    private void submitReceipt(JSONObject ticket, MethodChannel.Result result) {
        final SunmiPrinterService service = printerService;
        if (service == null || closed || Build.VERSION.SDK_INT < 23) {
            bindPrinter();
            result.success("unavailable");
            return;
        }
        if (!diagnosticInFlight.compareAndSet(false, true)) {
            result.success("busy");
            return;
        }
        new Thread(() -> {
            Bitmap bitmap = null;
            boolean attempted = false;
            String outcome;
            try {
                bitmap = buildReceiptBitmap(ticket);
                if (closed || printerService != service) {
                    outcome = "unavailable";
                } else {
                    attempted = true;
                    service.printerInit(null);
                    service.setAlignment(1, null);
                    service.printBitmap(bitmap, null);
                    service.lineWrap(1, null);
                    outcome = "submitted";
                }
            } catch (Exception e) {
                outcome = attempted ? "unknown" : "unavailable";
            } finally {
                if (bitmap != null) bitmap.recycle();
                diagnosticInFlight.set(false);
            }
            final String status = outcome;
            main.post(() -> result.success(status));
        }, "moldatk-sunmi-staging-receipt").start();
    }

    public void close() {
        closed = true;
        try { InnerPrinterManager.getInstance().unBindService(context, callback); }
        catch (Exception ignored) {}
        printerService = null;
    }

    private String val(JSONObject obj, String key, String fallback) {
        String v = obj.optString(key, fallback);
        return (v == null || v.trim().isEmpty()) ? fallback : v.trim();
    }

    private String raw(JSONObject obj, String key) {
        String v = obj.optString(key, "");
        return v == null ? "" : v.trim();
    }

    private boolean flag(JSONObject obj, String key, boolean fallback) {
        return obj.has(key) ? obj.optBoolean(key, fallback) : fallback;
    }

    private static final int PAPER_WIDTH_PX = 384;
    private static final int PADDING = 16;
    private static final int CONTENT_WIDTH = PAPER_WIDTH_PX - (PADDING * 2);
    private static final int RECEIPT_LOGO_SIZE = 64;
    private static final int RECEIPT_LOGO_GAP = 8;
    private static final int RECEIPT_QR_SIZE = 168;
    private static final int RECEIPT_QR_GAP = 8;


    private Bitmap buildReceiptBitmap(JSONObject r) {
        List<DrawLine> lines = new ArrayList<>();

        final boolean showLogo = flag(r, "showLogo", true);
        final boolean showSystemBrand = flag(r, "showSystemBrand", true);
        final boolean showGeneratorName = flag(r, "showGeneratorName", true);
        final boolean showSubTitle = flag(r, "showSubTitle", false);
        final boolean showDate = flag(r, "showDate", true);
        final boolean showReceiptNumber = flag(r, "showReceiptNumber", true);
        final boolean showSubscriberName = flag(r, "showSubscriberName", true);
        final boolean showPhone = flag(r, "showPhone", true);
        final boolean showOwnerPhone = flag(r, "showOwnerPhone", false);
        final boolean showLocationAddress = flag(r, "showLocationAddress", false);
        final boolean showLineName = flag(r, "showLineName", true);
        final boolean showAmperes = flag(r, "showAmperes", true);
        final boolean showPricePerAmp = flag(r, "showPricePerAmp", true);
        final boolean showPaymentMonth = flag(r, "showPaymentMonth", true);
        final boolean showPaymentStatus = flag(r, "showPaymentStatus", true);
        final boolean showCollectorName = flag(r, "showCollectorName", true);
        final boolean showPreviousDebt = flag(r, "showPreviousDebt", true);
        final boolean showCurrentCharge = flag(r, "showCurrentCharge", true);
        final boolean showTotalBeforePayment = flag(r, "showTotalBeforePayment", true);
        final boolean showAppliedToPreviousDebt = flag(r, "showAppliedToPreviousDebt", false);
        final boolean showAppliedToCurrentMonth = flag(r, "showAppliedToCurrentMonth", true);
        final boolean showRemainingAfterPayment = flag(r, "showRemainingAfterPayment", true);
        final boolean showReceivedAmount = flag(r, "showReceivedAmount", true);
        final boolean showThankYou = flag(r, "showThankYou", true);
        final boolean showQr = flag(r, "showQr", true);
        final boolean showFooterNotes = flag(r, "showFooterNotes", true);
        final boolean showFooterSystemText = flag(r, "showFooterSystemText", true);

        String systemTitle = val(r, "systemTitle", "مولدتك");
        String generatorName = val(r, "header", "المولدة");
        if (showSystemBrand && !systemTitle.isEmpty()) {
            lines.add(new DrawLine(systemTitle, 31f, true, Layout.Alignment.ALIGN_CENTER, 5));
        }
        if (showGeneratorName && !generatorName.isEmpty()) {
            lines.add(new DrawLine(generatorName, 24f, true, Layout.Alignment.ALIGN_CENTER, 8, true));
        }

        String subTitle = raw(r, "subTitle");
        if (showSubTitle && !subTitle.isEmpty()) {
            lines.add(new DrawLine(subTitle, 18f, true, Layout.Alignment.ALIGN_CENTER, 7));
        }

        String issueDate = raw(r, "issueDate");
        if (showDate && !issueDate.isEmpty()) addField(lines, val(r, "dateLabel", "التاريخ"), issueDate, true);

        String receiptNumber = raw(r, "receiptNumber");
        if (showReceiptNumber && !receiptNumber.isEmpty()) addField(lines, val(r, "receiptNumberLabel", "رقم الوصل"), receiptNumber, false);

        String ownerPhone = raw(r, "ownerPhone");
        if (showOwnerPhone && !ownerPhone.isEmpty()) addField(lines, val(r, "ownerPhoneLabel", "هاتف الإدارة"), ownerPhone, false);

        String location = raw(r, "location");
        if (showLocationAddress && !location.isEmpty()) addField(lines, val(r, "locationAddressLabel", "العنوان"), location, false);

        if (!lines.isEmpty()) lines.add(separatorLine());

        String subscriberName = raw(r, "subscriberName");
        if (showSubscriberName && !subscriberName.isEmpty()) {
            lines.add(new DrawLine(val(r, "subscriberNameLabel", "اسم المشترك"), 18f, true, Layout.Alignment.ALIGN_NORMAL, 1));
            lines.add(new DrawLine(subscriberName, 31f, true, Layout.Alignment.ALIGN_NORMAL, 9));
        }

        String subscriberCode = raw(r, "subscriberCode");
        if (!subscriberCode.isEmpty()) {
            addField(lines, "رمز المشترك", subscriberCode, false);
        }

        String phone = raw(r, "phone");
        if (showPhone && !phone.isEmpty()) addField(lines, val(r, "phoneLabel", "رقم الهاتف"), phone, false);

        String lineName = raw(r, "lineName");
        if (showLineName && !lineName.isEmpty()) addField(lines, val(r, "lineNameLabel", "الكابينة"), lineName, false);

        String amperes = raw(r, "amperes");
        if (showAmperes && !amperes.isEmpty()) addField(lines, val(r, "amperesLabel", "عدد الأمبيرات"), amperes, false);

        String pricePerAmp = raw(r, "pricePerAmp");
        if (showPricePerAmp && !pricePerAmp.isEmpty()) addField(lines, val(r, "pricePerAmpLabel", "سعر الأمبير الشهري"), pricePerAmp, true);

        String month = raw(r, "month");
        if (showPaymentMonth && !month.isEmpty()) addField(lines, val(r, "paymentMonthLabel", "شهر التسديد"), month, true);

        String status = raw(r, "status");
        if (showPaymentStatus && !status.isEmpty()) addField(lines, val(r, "paymentStatusLabel", "حالة التسديد"), status, false);

        String collector = raw(r, "collector");
        if (showCollectorName && !collector.isEmpty()) addField(lines, val(r, "collectorNameLabel", "المحاسب"), collector, false);

        lines.add(separatorLine());

        String previousDebt = raw(r, "previousDebt");
        if (showPreviousDebt && !previousDebt.isEmpty()) addField(lines, val(r, "previousDebtLabel", "الدين السابق"), previousDebt, true);

        String currentCharge = raw(r, "currentCharge");
        if (showCurrentCharge && !currentCharge.isEmpty()) addField(lines, val(r, "currentChargeLabel", "استحقاق الشهر الحالي"), currentCharge, true);

        String totalBeforePayment = raw(r, "totalBeforePayment");
        if (showTotalBeforePayment && !totalBeforePayment.isEmpty()) addField(lines, val(r, "totalBeforePaymentLabel", "الإجمالي قبل التسديد"), totalBeforePayment, true);

        lines.add(separatorLine());

        String appliedToPreviousDebt = raw(r, "appliedToPreviousDebt");
        if (showAppliedToPreviousDebt && !appliedToPreviousDebt.isEmpty()) {
            addField(lines, val(r, "appliedToPreviousDebtLabel", "تسديد الدين السابق"), appliedToPreviousDebt, false);
        }

        String appliedToCurrentMonth = raw(r, "appliedToCurrentMonth");
        if (showAppliedToCurrentMonth && !appliedToCurrentMonth.isEmpty()) {
            addField(lines, val(r, "appliedToCurrentMonthLabel", "تسديد الشهر الحالي"), appliedToCurrentMonth, false);
        }

        String waivedAmount = raw(r, "waivedAmount");
        if (!waivedAmount.isEmpty()) {
            addField(lines, "فرق التسوية المعفى", waivedAmount, true);
        }

        String remainingAmount = raw(r, "totalOutstandingAfter");
        if (remainingAmount.isEmpty()) remainingAmount = raw(r, "remainingAmount");
        if (showRemainingAfterPayment && !remainingAmount.isEmpty()) {
            addField(lines, val(r, "remainingAfterPaymentLabel", "المتبقي بعد التسديد"), remainingAmount, true);
        }

        String paidAmount = raw(r, "paidAmount");
        String totalAmount = raw(r, "totalAmount");
        String finalAmount = !paidAmount.isEmpty() ? paidAmount : totalAmount;
        if (showReceivedAmount && !finalAmount.isEmpty()) {
            lines.add(separatorLine());
            lines.add(new DrawLine(val(r, "receivedAmountLabel", "المبلغ المستلم") + "\n" + finalAmount, 25f, true, Layout.Alignment.ALIGN_CENTER, 8, true));
        }

        String thankYouText = val(r, "thankYouText", "شكراً لتسديدكم");
        if (showThankYou && !thankYouText.isEmpty()) {
            lines.add(new DrawLine(thankYouText, 19f, true, Layout.Alignment.ALIGN_CENTER, 8));
        }

        String note = raw(r, "note");
        if (showFooterNotes && !note.isEmpty()) {
            lines.add(new DrawLine(note, 17f, true, Layout.Alignment.ALIGN_CENTER, 8));
        }

        JSONArray demoRows = r.optJSONArray("demoRows");
        if (demoRows != null) {
            lines.clear();
            lines.add(new DrawLine("إيصال تجريبي — غير صالح للتحصيل الفعلي",
                    22f, true, Layout.Alignment.ALIGN_CENTER, 8, true));
            JSONArray headers = r.optJSONArray("headers");
            for (int i = 0; i < headers.length(); i++) {
                lines.add(new DrawLine(headers.optString(i), 24f, true, Layout.Alignment.ALIGN_CENTER, 7));
            }
            for (int i = 0; i < demoRows.length(); i++) {
                JSONArray row = demoRows.optJSONArray(i);
                addField(lines, row.optString(0), row.optString(1), true);
            }
            JSONArray footers = r.optJSONArray("footers");
            for (int i = 0; i < footers.length(); i++) {
                lines.add(new DrawLine(footers.optString(i), 17f, true, Layout.Alignment.ALIGN_CENTER, 8));
            }
        }

        // MOLDATK_NATIVE_SUBSCRIBER_QR_V2
        Bitmap subscriberQr = showQr ? decodeQrDataUrl(raw(r, "qrDataUrl")) : null;
        StaticLayout qrTitle = null;
        if (subscriberQr != null) {
            qrTitle = buildLayout(new DrawLine(val(r, "qrCaption", "امسح الرمز لمتابعة حسابك"), 18f, true, Layout.Alignment.ALIGN_CENTER, 5));
        }

        StaticLayout footerLayout = null;
        String footerSystemText = raw(r, "footerSystemText");
        if (showFooterSystemText && !footerSystemText.isEmpty()) {
            footerLayout = buildLayout(new DrawLine(footerSystemText, 16f, true, Layout.Alignment.ALIGN_CENTER, 2));
        }

        int logoHeight = showLogo ? RECEIPT_LOGO_SIZE + RECEIPT_LOGO_GAP : 0;
        int qrExtraHeight = subscriberQr != null
                ? ((qrTitle != null ? qrTitle.getHeight() + 5 : 0) + RECEIPT_QR_SIZE + RECEIPT_QR_GAP)
                : 0;
        int footerExtraHeight = footerLayout != null ? footerLayout.getHeight() + 10 : 0;

        int totalHeight = PADDING * 2 + 18 + logoHeight + qrExtraHeight + footerExtraHeight;
        List<StaticLayout> layouts = new ArrayList<>();
        for (DrawLine dl : lines) {
            StaticLayout sl = buildLayout(dl);
            layouts.add(sl);
            int boxExtra = dl.boxed ? 18 : 0;
            totalHeight += sl.getHeight() + dl.marginBottom + boxExtra;
        }

        Bitmap bitmap = Bitmap.createBitmap(PAPER_WIDTH_PX, Math.max(totalHeight, 1), Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(bitmap);
        canvas.drawColor(Color.WHITE);

        Paint outerBorder = new Paint(Paint.ANTI_ALIAS_FLAG);
        outerBorder.setColor(Color.BLACK);
        outerBorder.setStyle(Paint.Style.STROKE);
        outerBorder.setStrokeWidth(3f);
        RectF outerRect = new RectF(5f, 5f, PAPER_WIDTH_PX - 5f, totalHeight - 5f);
        canvas.drawRoundRect(outerRect, 12f, 12f, outerBorder);

        float y = PADDING + 18;
        if (showLogo) {
            try {
                Drawable logo = context.getDrawable(R.drawable.ic_moldatk_launcher);
                if (logo != null) {
                    int logoLeft = (PAPER_WIDTH_PX - RECEIPT_LOGO_SIZE) / 2;
                    logo.setBounds(logoLeft, (int) y, logoLeft + RECEIPT_LOGO_SIZE, (int) y + RECEIPT_LOGO_SIZE);
                    logo.draw(canvas);
                    y += RECEIPT_LOGO_SIZE + RECEIPT_LOGO_GAP;
                }
            } catch (Exception ignored) {}
        }

        for (int i = 0; i < lines.size(); i++) {
            DrawLine dl = lines.get(i);
            StaticLayout sl = layouts.get(i);

            if (dl.boxed) {
                Paint border = new Paint(Paint.ANTI_ALIAS_FLAG);
                border.setColor(Color.BLACK);
                border.setStyle(Paint.Style.STROKE);
                border.setStrokeWidth(3f);
                RectF rect = new RectF(PADDING, y, PAPER_WIDTH_PX - PADDING, y + sl.getHeight() + 16);
                canvas.drawRoundRect(rect, 11f, 11f, border);
                canvas.save();
                canvas.translate(PADDING, y + 8);
                sl.draw(canvas);
                canvas.restore();
                y += sl.getHeight() + 16 + dl.marginBottom;
            } else {
                canvas.save();
                canvas.translate(PADDING, y);
                sl.draw(canvas);
                canvas.restore();
                y += sl.getHeight() + dl.marginBottom;
            }
        }

        if (subscriberQr != null) {
            if (qrTitle != null) {
                canvas.save();
                canvas.translate(PADDING, y);
                qrTitle.draw(canvas);
                canvas.restore();
                y += qrTitle.getHeight() + 4;
            }
            Bitmap scaledQr = Bitmap.createScaledBitmap(subscriberQr, RECEIPT_QR_SIZE, RECEIPT_QR_SIZE, false);
            float qrLeft = (PAPER_WIDTH_PX - RECEIPT_QR_SIZE) / 2f;
            canvas.drawBitmap(scaledQr, qrLeft, y, null);
            y += RECEIPT_QR_SIZE + RECEIPT_QR_GAP;
        }

        if (footerLayout != null) {
            canvas.save();
            canvas.translate(PADDING, y);
            footerLayout.draw(canvas);
            canvas.restore();
        }

        return bitmap;
    }

    private Bitmap decodeQrDataUrl(String dataUrl) {
        if (dataUrl == null || dataUrl.trim().isEmpty()) return null;
        try {
            String rawValue = dataUrl.trim();
            int comma = rawValue.indexOf(',');
            String encoded = comma >= 0 ? rawValue.substring(comma + 1) : rawValue;
            byte[] bytes = Base64.decode(encoded, Base64.DEFAULT);
            return BitmapFactory.decodeByteArray(bytes, 0, bytes.length);
        } catch (Exception ignored) {
            return null;
        }
    }
    private void addField(List<DrawLine> lines, String label, String value, boolean strong) {
        if (value == null || value.trim().isEmpty()) return;
        lines.add(new DrawLine(label + ":  " + value, strong ? 23f : 21f, true, Layout.Alignment.ALIGN_NORMAL, 6));
    }

    private DrawLine separatorLine() {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < 32; i++) sb.append('-');
        return new DrawLine(sb.toString(), 17f, true, Layout.Alignment.ALIGN_CENTER, 6);
    }

    private StaticLayout buildLayout(DrawLine dl) {
        TextPaint paint = new TextPaint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG);
        paint.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));
        paint.setFakeBoldText(true);
        paint.setTextSize(dl.textSizePx);
        paint.setColor(Color.BLACK);

        StaticLayout.Builder builder = StaticLayout.Builder
                .obtain(dl.text, 0, dl.text.length(), paint, CONTENT_WIDTH)
                .setAlignment(dl.alignment)
                .setTextDirection(android.text.TextDirectionHeuristics.RTL)
                .setLineSpacing(0f, 1.0f)
                .setIncludePad(false);
        return builder.build();
    }

    private static final class DrawLine {
        final String text;
        final float textSizePx;
        final boolean bold;
        final Layout.Alignment alignment;
        final int marginBottom;
        final boolean boxed;

        DrawLine(String text, float textSizePx, boolean bold, Layout.Alignment alignment, int marginBottom) {
            this(text, textSizePx, bold, alignment, marginBottom, false);
        }

        DrawLine(String text, float textSizePx, boolean bold, Layout.Alignment alignment, int marginBottom, boolean boxed) {
            this.text = text;
            this.textSizePx = textSizePx;
            this.bold = true;
            this.alignment = alignment;
            this.marginBottom = marginBottom;
            this.boxed = boxed;
        }
    }


}
