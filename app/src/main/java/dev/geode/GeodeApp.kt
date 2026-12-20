package dev.geode

import dagger.hilt.android.HiltAndroidApp
import dev.geode.billing.ForegroundActivityTracker
import javax.inject.Inject

@HiltAndroidApp
class GeodeApp : GeodeBaseApplication() {
    @Inject lateinit var activityTracker: ForegroundActivityTracker

    override fun onCreate() {
        super.onCreate()
        // A weak reference to the resumed activity, for Play's purchase sheet; costs nothing.
        registerActivityLifecycleCallbacks(activityTracker)
    }
}
