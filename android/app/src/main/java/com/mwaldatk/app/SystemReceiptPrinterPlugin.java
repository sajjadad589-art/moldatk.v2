package com.mwaldatk.app;

import android.content.Context;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.os.ParcelFileDescriptor;
import android.print.PageRange;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintManager;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

@CapacitorPlugin(name = "SystemReceiptPrinter")
public class SystemReceiptPrinterPlugin extends Plugin {
    @PluginMethod
    public void open(PluginCall call) {
        String html = call.getString("html");
        int width = call.getInt("widthMils", 0);
        int height = call.getInt("heightMils", 0);
        if (html == null || html.length() > 260000 || width < 2000 || width > 10000
                || height < 1000 || height > 40000) {
            call.reject("Invalid receipt document");
            return;
        }
        getActivity().runOnUiThread(() -> openPrintDialog(call, html, width, height));
    }

    private void openPrintDialog(PluginCall call, String html, int width, int height) {
        PrintManager manager = (PrintManager) getActivity().getSystemService(Context.PRINT_SERVICE);
        if (manager == null) {
            call.reject("Android print service unavailable");
            return;
        }
        WebView document = new WebView(getActivity());
        document.getSettings().setJavaScriptEnabled(false);
        document.getSettings().setAllowFileAccess(false);
        document.getSettings().setAllowContentAccess(false);
        document.getSettings().setBlockNetworkLoads(true);
        document.setWebViewClient(new WebViewClient() {
            private boolean opened;

            @Override
            public void onPageFinished(WebView view, String url) {
                if (opened) return;
                opened = true;
                try {
                    PrintDocumentAdapter delegate = document.createPrintDocumentAdapter("Moldatk receipt");
                    PrintAttributes attributes = new PrintAttributes.Builder()
                            .setMediaSize(new PrintAttributes.MediaSize("moldatk_receipt", "Moldatk receipt", width, height))
                            .setMinMargins(PrintAttributes.Margins.NO_MARGINS)
                            .setColorMode(PrintAttributes.COLOR_MODE_MONOCHROME)
                            .build();
                    manager.print("Moldatk receipt", new PrintDocumentAdapter() {
                        @Override public void onStart() { delegate.onStart(); }

                        @Override
                        public void onLayout(PrintAttributes oldAttributes, PrintAttributes newAttributes,
                                CancellationSignal signal, LayoutResultCallback callback, Bundle extras) {
                            delegate.onLayout(oldAttributes, newAttributes, signal, callback, extras);
                        }

                        @Override
                        public void onWrite(PageRange[] pages, ParcelFileDescriptor destination,
                                CancellationSignal signal, WriteResultCallback callback) {
                            delegate.onWrite(pages, destination, signal, callback);
                        }

                        @Override
                        public void onFinish() {
                            try { delegate.onFinish(); }
                            finally { document.destroy(); }
                        }
                    }, attributes);
                    call.resolve();
                } catch (Exception error) {
                    document.destroy();
                    call.reject("Could not open Android printing", error);
                }
            }
        });
        document.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null);
    }
}
