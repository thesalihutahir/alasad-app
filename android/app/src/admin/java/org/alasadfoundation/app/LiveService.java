package org.alasadfoundation.app;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.os.Build;
import android.os.IBinder;
import android.os.PowerManager;

import androidx.annotation.Nullable;

/**
 * Runs while the Admin app is live, with a "You are live" notification, so the camera,
 * microphone and stream keep going when the phone is locked or another app is opened.
 */
public class LiveService extends Service {
    private static final String CHANNEL = "aef_admin_live";
    private static final int ID = 7302;
    private PowerManager.WakeLock wake;

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        final String text = intent == null ? null : intent.getStringExtra("text");
        final NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        Notification.Builder b;
        if (Build.VERSION.SDK_INT >= 26) {
            if (nm.getNotificationChannel(CHANNEL) == null) {
                final NotificationChannel c = new NotificationChannel(CHANNEL, "Live", NotificationManager.IMPORTANCE_LOW);
                c.setDescription("Shows while you are live");
                nm.createNotificationChannel(c);
            }
            b = new Notification.Builder(this, CHANNEL);
        } else {
            b = new Notification.Builder(this);
        }
        final Intent open = new Intent(this, AdminActivity.class).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT);
        b.setContentIntent(PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
        b.setSmallIcon(android.R.drawable.presence_video_online)
                .setContentTitle("You are live")
                .setContentText(text == null || text.isEmpty() ? "Tap to return to the live" : text)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setUsesChronometer(true)
                .setWhen(System.currentTimeMillis());
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                startForeground(ID, b.build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA | ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE);
            } else {
                startForeground(ID, b.build());
            }
        } catch (Throwable e) {
            stopSelf();
            return START_NOT_STICKY;
        }
        if (wake == null) {
            final PowerManager pm = (PowerManager) getSystemService(Context.POWER_SERVICE);
            wake = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "alasad:live");
            wake.setReferenceCounted(false);
            wake.acquire(8 * 60 * 60 * 1000L);
        }
        return START_NOT_STICKY;
    }

    @Override
    public void onDestroy() {
        if (wake != null && wake.isHeld()) wake.release();
        wake = null;
        super.onDestroy();
    }

    @Nullable
    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}
