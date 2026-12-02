package com.mwaldatk.app;

import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import androidx.core.app.NotificationCompat;
import androidx.core.app.NotificationManagerCompat;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

@CapacitorPlugin(name = "NotificationTray")
public class NotificationTrayPlugin extends Plugin {
    @PluginMethod
    public void show(PluginCall call) {
        Context context = getContext();
        NotificationManagerCompat manager = NotificationManagerCompat.from(context);
        NotificationManager nativeManager = context.getSystemService(NotificationManager.class);
        if (!manager.areNotificationsEnabled() ||
            (android.os.Build.VERSION.SDK_INT >= 26 &&
                nativeManager.getNotificationChannel("molidatk_general") == null)) {
            call.reject("Notification permission or channel unavailable");
            return;
        }
        String title = call.getString("title", "مولدتك");
        String body = call.getString("body", "");
        String id = call.getString("id", "");
        Intent launch = new Intent(context, MainActivity.class)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent open = PendingIntent.getActivity(context, 0, launch,
            PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        try {
            manager.notify(id.isEmpty() ? (int) System.currentTimeMillis() : id.hashCode(),
                new NotificationCompat.Builder(context, "molidatk_general")
                    .setSmallIcon(android.R.drawable.ic_dialog_info)
                    .setContentTitle(title)
                    .setContentText(body)
                    .setStyle(new NotificationCompat.BigTextStyle().bigText(body))
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .build());
            call.resolve();
        } catch (SecurityException error) {
            call.reject("Notification permission unavailable", error);
        }
    }
}
