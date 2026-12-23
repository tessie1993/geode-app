package dev.geode.export

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import dev.geode.R
import dev.geode.appLaunchIntent
import dev.geode.util.bestEffort

/**
 * The notification a render leaves behind once it ends while the app is off the screen. [ExportService]'s own goes with
 * the service, so without this one a render finished in the background said nothing at all. It is on the service's
 * channel: whoever silenced rendering does not hear of its end either.
 */
internal object RenderEndNotice {
    /** A tap opens the app with one of these, read by `ui/StudioRequests`. An action, never an extra: anyone can start the launcher activity. */
    const val ACTION_MY_VIDEOS = "dev.geode.action.MY_VIDEOS"
    const val ACTION_STUDIO_RENDER = "dev.geode.action.STUDIO_RENDER"

    /** Says [title] and [text]; a tap opens [action]. False when the user does not let the app say it here. */
    fun post(
        context: Context,
        title: String,
        text: String,
        action: String,
    ): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(ExportService.channel(context))
        val silenced = manager.getNotificationChannel(ExportService.CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE
        if (silenced || !manager.areNotificationsEnabled()) return false
        val open = PendingIntent.getActivity(context, 0, context.appLaunchIntent().setAction(action), PendingIntent.FLAG_IMMUTABLE)
        val notice =
            Notification
                .Builder(context, ExportService.CHANNEL_ID)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setSmallIcon(R.drawable.ic_stat_capture)
                .setCategory(Notification.CATEGORY_STATUS)
                .setAutoCancel(true)
                .setContentIntent(open)
                .build()
        var posted = false
        bestEffort(TAG, "say the render ended") {
            manager.notify(NOTIFICATION_ID, notice)
            posted = true
        }
        return posted
    }

    private const val TAG = "RenderEndNotice"

    /** One notice: a newer render's end takes the place of the last. */
    private const val NOTIFICATION_ID = 4712
}
