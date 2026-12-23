package dev.geode.audio

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.annotation.VisibleForTesting
import dev.geode.RingLog
import dev.geode.appLaunchIntent
import dev.geode.startedInForeground
import dev.geode.util.bestEffort
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

class PlaybackCaptureService : Service() {
    private var projection: MediaProjection? = null
    private var projectionCallback: MediaProjection.Callback? = null

    // One callback per projection: a new projection stops the one before it, and that onStop is posted to the main
    // looper, so it can run after the new one is in place; a shared callback would end the new capture with it.
    private fun stopsWith(mp: MediaProjection) =
        object : MediaProjection.Callback() {
            override fun onStop() {
                if (projection !== mp) return
                MediaProjectionHolder.endedBySystem(stopReason())
                stopSelf()
            }
        }

    // Only the system calls onStop, and it says no more than that: a locked or dark screen is the lock's doing.
    private fun stopReason(): CaptureEnd {
        val locked =
            getSystemService(KeyguardManager::class.java)?.isKeyguardLocked == true ||
                getSystemService(PowerManager::class.java)?.isInteractive == false
        return if (locked) CaptureEnd.SCREEN_LOCKED else CaptureEnd.SYSTEM
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int,
    ): Int {
        // Stop requests come from the notification's own action button, so the service is
        // already in the foreground; posting a fresh notification first only to tear the
        // service down immediately after is wasted binder IO on the main thread.
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (startsInFlight > 0) startsInFlight--
        val inForeground =
            startedInForeground(TAG, ::startForegroundNotification) {
                MediaProjectionHolder.noteStartFailure()
                stopSelf()
            }
        if (!inForeground) return START_NOT_STICKY
        // Stopped while this start was on its way: the promise to Android is kept now, so the stop is safe.
        if (stopOnceStarted && startsInFlight == 0) {
            stopOnceStarted = false
            stopSelf()
            return START_NOT_STICKY
        }
        val resultCode = intent?.getIntExtra(EXTRA_RESULT_CODE, 0) ?: 0
        val data = intent?.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
        if (resultCode == 0 || data == null) {
            MediaProjectionHolder.noteStartFailure()
            stopSelf()
            return START_NOT_STICKY
        }
        val manager = getSystemService(MediaProjectionManager::class.java)
        val mp =
            runCatching { manager.getMediaProjection(resultCode, data) }.getOrNull()
        if (mp == null) {
            MediaProjectionHolder.noteStartFailure()
            stopSelf()
            return START_NOT_STICKY
        }
        adopt(mp)
        return START_NOT_STICKY
    }

    internal fun adopt(mp: MediaProjection) {
        release()
        val callback = stopsWith(mp)
        mp.registerCallback(callback, Handler(Looper.getMainLooper()))
        projection = mp
        projectionCallback = callback
        MediaProjectionHolder.publish(mp)
    }

    private fun release() {
        val old = projection ?: return
        projectionCallback?.let { cb -> bestEffort(TAG, "old.unregisterCallback()") { old.unregisterCallback(cb) } }
        bestEffort(TAG, "old.stop()") { old.stop() }
        projection = null
        projectionCallback = null
    }

    override fun onDestroy() {
        MediaProjectionHolder.publish(null)
        release()
        super.onDestroy()
    }

    private fun startForegroundNotification() {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                getString(dev.geode.R.string.capture_channel_name),
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = getString(dev.geode.R.string.capture_channel_description)
                setShowBadge(false)
            },
        )
        val open =
            android.app.PendingIntent.getActivity(
                this,
                0,
                appLaunchIntent(),
                android.app.PendingIntent.FLAG_IMMUTABLE,
            )
        val stop =
            android.app.PendingIntent.getService(
                this,
                1,
                Intent(this, PlaybackCaptureService::class.java).setAction(ACTION_STOP),
                android.app.PendingIntent.FLAG_IMMUTABLE,
            )
        val notification =
            Notification
                .Builder(this, CHANNEL_ID)
                .setContentTitle(getString(dev.geode.R.string.capture_notification_title))
                .setContentText(getString(dev.geode.R.string.capture_notification_text))
                .setSmallIcon(dev.geode.R.drawable.ic_stat_capture)
                .setOngoing(true)
                .setContentIntent(open)
                .addAction(
                    Notification.Action
                        .Builder(null, getString(dev.geode.R.string.capture_notification_stop), stop)
                        .build(),
                ).build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    companion object {
        private const val CHANNEL_ID = "geode-capture"
        private const val NOTIFICATION_ID = 42
        internal const val ACTION_STOP = "dev.geode.STOP_CAPTURE"
        private const val EXTRA_RESULT_CODE = "resultCode"
        private const val EXTRA_RESULT_DATA = "resultData"

        // Main thread only: starts Android has accepted and not yet delivered, and whether a stop is waiting for them.
        private var startsInFlight = 0
        private var stopOnceStarted = false

        /** True when the service was started; false when Android refused (the refusal is logged). */
        fun start(
            context: Context,
            resultCode: Int,
            data: Intent,
        ): Boolean {
            val intent =
                Intent(context, PlaybackCaptureService::class.java)
                    .putExtra(EXTRA_RESULT_CODE, resultCode)
                    .putExtra(EXTRA_RESULT_DATA, data)
            return runCatching { context.startForegroundService(intent) }
                .onSuccess {
                    startsInFlight++
                    stopOnceStarted = false
                }.onFailure { RingLog.note(TAG, "start refused: $it") }
                .isSuccess
        }

        /**
         * Stops the capture. Android kills an app that stops a service which still owes startForeground, so a stop
         * that overtakes a start waits for it ([onStartCommand]).
         */
        fun stop(context: Context) {
            if (startsInFlight > 0) {
                stopOnceStarted = true
                return
            }
            context.stopService(Intent(context, PlaybackCaptureService::class.java))
        }
    }
}

object MediaProjectionHolder {
    private val _projection = MutableStateFlow<MediaProjection?>(null)

    val projection: StateFlow<MediaProjection?> = _projection

    /**
     * Why the last projection went, read when [projection] turns null: set only when Android ended it, so null
     * there means the app or its notification stopped it. A new projection forgets it.
     */
    var endedBy: CaptureEnd? = null
        private set

    private val _startFailures = MutableStateFlow(0)

    val startFailures: StateFlow<Int> = _startFailures

    fun publish(projection: MediaProjection?) {
        if (projection != null) endedBy = null
        _projection.value = projection
    }

    /** The reason goes first: the collector may read it as soon as the null lands. */
    fun endedBySystem(reason: CaptureEnd) {
        endedBy = reason
        _projection.value = null
    }

    fun noteStartFailure() {
        _startFailures.value += 1
    }

    @VisibleForTesting
    internal fun reset() {
        endedBy = null
        _projection.value = null
    }
}

private const val TAG = "PlaybackCaptureService"
