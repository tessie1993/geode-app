package dev.geode.ui.pro

import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import dev.geode.R
import dev.geode.billing.FakeBillingRepository
import dev.geode.billing.FakePurchaseOutcome
import dev.geode.pro.BillingRepository
import dev.geode.ui.geodeViewModel
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.stateIn
import javax.inject.Inject

/** The fake billing controls. Until [unlocked] (the tester code was entered) only the code field shows. */
data class DebugBillingUiState(
    val owned: Boolean,
    val nextOutcome: FakePurchaseOutcome,
    val hasPending: Boolean,
    val unlocked: Boolean = true,
)

/** Drives [FakeBillingRepository] from the paywall; null state when the build bills against Play. */
@HiltViewModel
class BillingDebugViewModel
    @Inject
    constructor(
        billing: BillingRepository,
    ) : ViewModel() {
        private val fake = billing as? FakeBillingRepository

        val state: StateFlow<DebugBillingUiState?> =
            (
                fake?.let { f ->
                    combine(f.isProStream(), f.nextOutcome, f.hasPending, f.testerUnlocked) { owned, next, pending, unlocked ->
                        DebugBillingUiState(owned, next, pending, unlocked)
                    }
                } ?: flowOf(null)
            ).stateIn(viewModelScope, SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS), null)

        /** False when [code] is not the tester code. */
        fun enterTesterCode(code: String): Boolean = fake?.unlockWithCode(code) ?: false

        fun setOwned(owned: Boolean) {
            fake?.setOwned(owned)
        }

        fun setOutcome(outcome: FakePurchaseOutcome) {
            fake?.nextOutcome?.value = outcome
        }

        fun completePending() {
            fake?.completePending()
        }

        private companion object {
            const val STOP_TIMEOUT_MS = 5_000L
        }
    }

@Composable
internal fun BillingDebugPanel() {
    val viewModel: BillingDebugViewModel = geodeViewModel()
    val debug by viewModel.state.collectAsStateWithLifecycle()
    debug?.let {
        Spacer(Modifier.height(24.dp))
        DebugPanel(it, viewModel)
    }
}

private val MIN_TOUCH = 48.dp

@Composable
private fun DebugPanel(
    debug: DebugBillingUiState,
    actions: BillingDebugViewModel,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .border(1.dp, ProColors.error.copy(alpha = 0.6f), RoundedCornerShape(16.dp))
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(stringResource(R.string.pro_debug_title), style = MaterialTheme.typography.titleSmall, color = ProColors.error)
        if (!debug.unlocked) {
            TesterCodeField(actions::enterTesterCode)
            return@Column
        }
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = MIN_TOUCH)
                .toggleable(value = debug.owned, role = Role.Switch, onValueChange = actions::setOwned),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(stringResource(R.string.pro_debug_owned), Modifier.weight(1f), color = Color.White)
            Switch(checked = debug.owned, onCheckedChange = null)
        }
        Text(stringResource(R.string.pro_debug_next), style = MaterialTheme.typography.labelMedium, color = ProColors.muted)
        Row(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        ) {
            FakePurchaseOutcome.entries.forEach { outcome ->
                FilterChip(
                    selected = debug.nextOutcome == outcome,
                    onClick = { actions.setOutcome(outcome) },
                    label = { Text(outcome.name.lowercase().replace('_', ' '), style = MaterialTheme.typography.labelSmall) },
                )
            }
        }
        if (debug.hasPending) {
            OutlinedButton(onClick = actions::completePending) { Text(stringResource(R.string.pro_debug_complete_pending)) }
        }
    }
}

/** A debug or sideload build's tester code: the only way to Pro there before the debug controls open. */
@Composable
private fun TesterCodeField(onSubmit: (String) -> Boolean) {
    var code by remember { mutableStateOf("") }
    var wrong by remember { mutableStateOf(false) }
    val submit = { wrong = !onSubmit(code) }
    OutlinedTextField(
        value = code,
        onValueChange = {
            code = it
            wrong = false
        },
        label = { Text(stringResource(R.string.pro_debug_code_label)) },
        isError = wrong,
        supportingText = if (wrong) ({ Text(stringResource(R.string.pro_debug_code_wrong)) }) else null,
        singleLine = true,
        visualTransformation = PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { submit() }),
        modifier = Modifier.fillMaxWidth(),
    )
    OutlinedButton(onClick = { submit() }, enabled = code.isNotBlank()) { Text(stringResource(R.string.pro_debug_code_unlock)) }
}
