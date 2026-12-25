package dev.geode.ui

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.ui.theme.StoneIcon
import dev.geode.ui.theme.StoneIconArt

/**
 * The ♛ that marks Pro on a page or a row, one drawing so Pro reads the same everywhere. A real crown
 * ([StoneIcon.CROWN]); the Material Icons `WorkspacePremium` it replaced is a rosette, which device QA read as a
 * ribbon badge.
 */
@Composable
internal fun ProCrown(modifier: Modifier = Modifier) {
    StoneIconArt(
        StoneIcon.CROWN,
        contentDescription = stringResource(R.string.customize_a11y_pro),
        modifier = modifier.padding(horizontal = 4.dp).size(18.dp),
        tint = accentTextColor(),
    )
}
