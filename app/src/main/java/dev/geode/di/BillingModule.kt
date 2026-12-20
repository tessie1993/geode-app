package dev.geode.di

import android.content.Context
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import dev.geode.billing.EntitlementStore
import dev.geode.billing.PrefsEntitlementStore
import dev.geode.billing.PrefsPromptStore
import dev.geode.billing.PrefsShareBonusRepository
import dev.geode.billing.PrefsTrialStore
import dev.geode.billing.StoredTrialRepository
import dev.geode.billing.WallClock
import dev.geode.pro.PaywallNavigator
import dev.geode.pro.PaywallPrompts
import dev.geode.pro.ShareBonusRepository
import dev.geode.pro.TrialRepository
import javax.inject.Singleton

/**
 * Billing wiring shared by every build. The BillingRepository itself comes from BillingRepositoryModule:
 * src/release binds Play only, src/fakeBilling (debug and sideload) may bind the fake.
 */
@Module
@InstallIn(SingletonComponent::class)
object BillingModule {
    @Provides
    @Singleton
    fun provideEntitlementStore(
        @ApplicationContext context: Context,
    ): EntitlementStore = PrefsEntitlementStore.of(context)

    @Provides
    @Singleton
    fun providePaywallPrompts(
        @ApplicationContext context: Context,
        navigator: PaywallNavigator,
    ): PaywallPrompts = PaywallPrompts(PrefsPromptStore(PrefsEntitlementStore.open(context)), navigator, System::currentTimeMillis)

    @Provides
    @Singleton
    fun provideShareBonusRepository(
        @ApplicationContext context: Context,
    ): ShareBonusRepository = PrefsShareBonusRepository(PrefsEntitlementStore.open(context))

    @Provides
    @Singleton
    fun provideTrialRepository(
        @ApplicationContext context: Context,
    ): TrialRepository = StoredTrialRepository(PrefsTrialStore(PrefsEntitlementStore.open(context)), WallClock.SYSTEM)
}
