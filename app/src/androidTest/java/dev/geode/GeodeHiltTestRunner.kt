package dev.geode

import android.app.Application
import android.content.Context
import androidx.test.runner.AndroidJUnitRunner

/** Custom instrumentation runner that boots [GeodeHiltTestApplication_Application]. */
class GeodeHiltTestRunner : AndroidJUnitRunner() {
    override fun newApplication(
        cl: ClassLoader?,
        className: String?,
        context: Context?,
    ): Application = super.newApplication(cl, GeodeHiltTestApplication_Application::class.java.name, context)
}
