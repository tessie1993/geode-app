package dev.geode.di

import android.content.Context
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import dev.geode.billing.BillingBuild
import dev.geode.billing.EntitlementStore
import dev.geode.billing.FakeBillingRepository
import dev.geode.billing.ForegroundActivityTracker
import dev.geode.billing.HttpServerVerifier
import dev.geode.billing.PlayBillingRepository
import dev.geode.billing.PurchaseVerifier
import dev.geode.billing.WallClock
import dev.geode.pro.BillingRepository
import javax.inject.Singleton

/**
 * Debug and sideload builds: [FakeBillingRepository], locked until a tester enters the tester code on the
 * paywall, unless [BillingBuild.usesFake] is off (`-Pmuzviz.fakeBilling=false` in a debug build).
 */
@Module
@InstallIn(SingletonComponent::class)
object BillingRepositoryModule {
    /** Simulated Play latency, so the paywall's loading states are visible. */
    private const val FAKE_LATENCY_MS = 900L

    @Provides
    @Singleton
    fun provideBillingRepository(
        @ApplicationContext context: Context,
        activities: ForegroundActivityTracker,
        store: EntitlementStore,
    ): BillingRepository =
        if (BillingBuild.usesFake) {
            FakeBillingRepository(store, WallClock.SYSTEM, FAKE_LATENCY_MS, requiresTesterCode = true)
        } else {
            val server = HttpServerVerifier.forBuild()
            PlayBillingRepository(context, activities, store, PurchaseVerifier.forThisBuild(), WallClock.SYSTEM, server)
        }
}
