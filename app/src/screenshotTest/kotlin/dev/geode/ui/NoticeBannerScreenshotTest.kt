package dev.geode.ui

import android.content.res.Configuration
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview
import com.android.tools.screenshot.PreviewTest

@PreviewTest
@Preview(name = "compact_dark", widthDp = 400, heightDp = 500, uiMode = Configuration.UI_MODE_NIGHT_YES, showBackground = true)
@Preview(name = "compact_light", widthDp = 400, heightDp = 500, uiMode = Configuration.UI_MODE_NIGHT_NO, showBackground = true)
@Preview(name = "compact_font_1_5", widthDp = 400, heightDp = 500, fontScale = 1.5f, showBackground = true)
@Preview(name = "medium_610x500", widthDp = 610, heightDp = 500, showBackground = true)
@Preview(name = "expanded_900x1000", widthDp = 900, heightDp = 1000, showBackground = true)
@Composable
fun NoticeBannerScreenshotPreview() {
    MaterialTheme(colorScheme = darkColorScheme()) {
        NoticeBanner(
            message = "Playback capture paused",
            action = "Resume",
            actionDescription = "Resume playback capture",
            onAction = {},
            onDismiss = {},
        )
    }
}

@PreviewTest
@Preview(name = "light_no_action", widthDp = 400, heightDp = 400, showBackground = true)
@Composable
fun NoticeBannerLightNoActionPreview() {
    MaterialTheme(colorScheme = lightColorScheme()) {
        NoticeBanner(
            message = "Visuals are following the microphone",
            action = null,
            actionDescription = null,
            onAction = {},
            onDismiss = {},
        )
    }
}
