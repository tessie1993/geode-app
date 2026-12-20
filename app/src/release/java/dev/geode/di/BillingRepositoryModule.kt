package dev.geode.di

import android.content.Context
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import dev.geode.billing.EntitlementStore
import dev.geode.billing.ForegroundActivityTracker
import dev.geode.billing.HttpServerVerifier
import dev.geode.billing.PlayBillingRepository
import dev.geode.billing.PurchaseVerifier
import dev.geode.billing.WallClock
import dev.geode.pro.BillingRepository
import javax.inject.Singleton

/** The Play build: Play billing only; no fake billing is compiled into it. */
@Module
@InstallIn(SingletonComponent::class)
object BillingRepositoryModule {
    @Provides
    @Singleton
    fun provideBillingRepository(
        @ApplicationContext context: Context,
        activities: ForegroundActivityTracker,
        store: EntitlementStore,
    ): BillingRepository {
        val server = HttpServerVerifier.forBuild()
        return PlayBillingRepository(context, activities, store, PurchaseVerifier.forThisBuild(), WallClock.SYSTEM, server)
    }
}
