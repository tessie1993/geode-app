package dev.geode.ui

import android.app.Activity
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.geodeContainer
import dev.geode.ui.theme.GeodeSpacing
import kotlinx.coroutines.launch

/**
 * Same title, artist and length, listed side by side so the spare copy can be played to check and
 * then deleted. [groups] come ready from [LibraryViewModel.duplicates], found off the main thread
 * once per library change over the whole library, not the search.
 */
@Composable
internal fun DuplicatesTab(
    groups: List<DuplicateGroup>,
    playerViewModel: PlayerViewModel,
    onDeleted: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val deleter =
        rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { result ->
            if (result.resultCode == Activity.RESULT_OK) onDeleted()
        }
    LazyColumn(Modifier.fillMaxSize()) {
        if (groups.isEmpty()) {
            item { Text(stringResource(R.string.duplicates_none), Modifier.padding(ScreenMargin)) }
        }
        groups.forEach { group ->
            item(key = group.key) {
                Text(
                    stringResource(R.string.duplicates_group, group.title, group.artist, group.tracks.size),
                    style = MaterialTheme.typography.titleSmall,
                    modifier = Modifier.padding(horizontal = ScreenMargin, vertical = GeodeSpacing.S),
                )
            }
            items(group.tracks.size, key = { group.tracks[it].uri }) { index ->
                val track = group.tracks[index]
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clickable { playerViewModel.playTrack(track.uri) }
                        .padding(end = GeodeSpacing.S, bottom = ROW_GAP)
                        .heightIn(min = LIBRARY_ROW),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    TrackArtwork(track.uri, Modifier.size(LIBRARY_ROW), corner = 0.dp, decodeSize = LIBRARY_ROW)
                    RowNames(
                        track.folder.ifBlank { track.uri },
                        listOf(track.fileName.ifBlank { track.title }, track.album, LibraryBrowse.formatDuration(track.durationMs))
                            .filter { it.isNotBlank() }
                            .joinToString(" · "),
                    )
                    TextButton(onClick = {
                        scope.launch {
                            val sender = context.geodeContainer.mediaStore.deleteRequest(listOf(Uri.parse(track.uri)))
                            deleter.launch(IntentSenderRequest.Builder(sender).build())
                        }
                    }) { Text(stringResource(R.string.action_delete)) }
                }
            }
        }
        if (groups.isEmpty()) return@LazyColumn
        item {
            Text(
                pluralStringResource(R.plurals.duplicates_summary, groups.size, groups.size),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(ScreenMargin),
            )
        }
    }
}
