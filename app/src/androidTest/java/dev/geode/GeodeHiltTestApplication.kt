package dev.geode

import dagger.hilt.android.testing.CustomTestApplication

/**
 * Generates `GeodeHiltTestApplication_Application` extending [GeodeBaseApplication], so
 * instrumented tests support `@HiltAndroidTest` while preserving `context.geodeContainer`.
 */
@CustomTestApplication(GeodeBaseApplication::class)
interface GeodeHiltTestApplication
