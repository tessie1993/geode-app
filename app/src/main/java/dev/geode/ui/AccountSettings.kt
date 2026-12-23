package dev.geode.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccountCircle
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.ui.theme.GeodeRadius
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.floatingGlass

private enum class AccountDialog { ACCOUNT, DELETE }

/** Keeps the purchase link running wherever the user is in the app; draws nothing. */
@Composable
internal fun AccountHost() {
    geodeViewModel<AccountViewModel>()
}

/** The account at the top of Settings: sign in, or who is signed in. Draws nothing in a build without sign-in. */
@Composable
internal fun AccountSettingsRow() {
    val viewModel: AccountViewModel = geodeViewModel()
    if (!viewModel.available) return
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val user = state.user
    // Firebase can also sign a user out by itself; a dialog left open then must not greet the next one.
    var dialog by rememberSaveable(user?.uid) { mutableStateOf<AccountDialog?>(null) }
    val notice = state.notice
    val summary =
        when {
            state.busy -> stringResource(R.string.account_working)
            notice != null -> stringResource(notice.textRes)
            user != null -> user.label
            else -> stringResource(R.string.account_sign_in_summary)
        }
    SettingsRow(
        title = stringResource(if (user != null) R.string.account_title else R.string.account_sign_in),
        summary = summary,
        icon = Icons.Filled.AccountCircle,
        enabled = !state.busy,
        modifier = Modifier.floatingGlass(shape = RoundedCornerShape(GeodeRadius.Large), elevation = 2.dp),
        contentPadding = PaddingValues(horizontal = GeodeSpacing.L, vertical = GeodeSpacing.M),
        onClick = { if (user != null) dialog = AccountDialog.ACCOUNT else viewModel.signIn() },
    )
    if (user == null) return
    val close = { dialog = null }
    when (dialog) {
        AccountDialog.ACCOUNT ->
            AlertDialog(
                onDismissRequest = close,
                title = { Text(stringResource(R.string.account_title)) },
                text = { Text(stringResource(R.string.account_body, user.label)) },
                confirmButton = {
                    TextButton(
                        onClick = {
                            close()
                            viewModel.signOut()
                        },
                    ) { Text(stringResource(R.string.account_sign_out)) }
                },
                dismissButton = {
                    TextButton(onClick = { dialog = AccountDialog.DELETE }) {
                        Text(stringResource(R.string.account_delete), color = MaterialTheme.colorScheme.error)
                    }
                },
            )
        AccountDialog.DELETE ->
            AlertDialog(
                onDismissRequest = close,
                title = { Text(stringResource(R.string.account_delete_title)) },
                text = { Text(stringResource(R.string.account_delete_body)) },
                confirmButton = {
                    TextButton(
                        onClick = {
                            close()
                            viewModel.deleteAccount()
                        },
                    ) { Text(stringResource(R.string.account_delete), color = MaterialTheme.colorScheme.error) }
                },
                dismissButton = { TextButton(onClick = close) { Text(stringResource(R.string.action_cancel)) } },
            )
        null -> Unit
    }
}

@get:StringRes
private val AccountNotice.textRes: Int
    get() =
        when (this) {
            AccountNotice.NO_GOOGLE_ACCOUNT -> R.string.account_no_google_account
            AccountNotice.NO_NETWORK -> R.string.account_no_network
            AccountNotice.SIGN_IN_FAILED -> R.string.account_sign_in_failed
            AccountNotice.DELETED -> R.string.account_deleted
            AccountNotice.DELETE_FAILED -> R.string.account_delete_failed
        }
