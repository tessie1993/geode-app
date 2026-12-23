package dev.geode.di

import android.content.Context
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import dev.geode.BuildConfig
import dev.geode.account.AccountConfig
import dev.geode.account.AccountRepository
import dev.geode.account.AccountServer
import dev.geode.account.FirebaseAccountRepository
import dev.geode.account.NoAccountRepository
import dev.geode.billing.EntitlementStore
import dev.geode.billing.ForegroundActivityTracker
import javax.inject.Singleton

@Module
@InstallIn(SingletonComponent::class)
object AccountModule {
    @Provides
    @Singleton
    fun provideAccountRepository(
        @ApplicationContext context: Context,
        activities: ForegroundActivityTracker,
        entitlements: EntitlementStore,
    ): AccountRepository {
        val config = AccountConfig.forBuild() ?: return NoAccountRepository
        val server = AccountServer.over(config.accountUrl, BuildConfig.APPLICATION_ID)
        return FirebaseAccountRepository(context, config, activities, entitlements, server)
    }
}
