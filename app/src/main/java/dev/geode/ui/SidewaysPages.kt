package dev.geode.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerDefaults
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.unit.Velocity
import dev.geode.ui.theme.LocalReducedMotion
import dev.geode.ui.theme.LocalTelevision

/**
 * A screen's pages side by side: a swipe goes to the next one, and so does picking its name ([UnderlineTabs] over it).
 * [selected] is the page asked for. [onSettled] is told of a page the finger brought in once it has come to rest, never
 * half way, so what follows the open page changes once.
 *
 * A slider, a knob or a strip of chips on a page keeps its own sideways drag, to its very end: only a drag that starts
 * on nothing of the kind turns the page. A TV's remote picks pages by name, and without animations they change at once.
 */
@Composable
internal fun SidewaysPages(
    count: Int,
    selected: Int,
    onSettled: (Int) -> Unit,
    modifier: Modifier = Modifier,
    page: @Composable (Int) -> Unit,
) {
    val pager = rememberPagerState(initialPage = selected) { count }
    val still = LocalReducedMotion.current
    val wanted by rememberUpdatedState(selected)
    val settled by rememberUpdatedState(onSettled)
    LaunchedEffect(pager, selected) {
        if (pager.currentPage == selected && !pager.isScrollInProgress) return@LaunchedEffect
        if (still) pager.scrollToPage(selected) else pager.animateScrollToPage(selected)
    }
    LaunchedEffect(pager) {
        // Null while the pages move; at rest, the page that is there, whoever moved them.
        snapshotFlow { if (pager.isScrollInProgress) null else pager.currentPage }
            .collect { if (it != null && it != wanted) settled(it) }
    }
    HorizontalPager(
        state = pager,
        modifier = modifier,
        flingBehavior = PagerDefaults.flingBehavior(pager, snapPositionalThreshold = TURNS_AT),
        userScrollEnabled = !LocalTelevision.current,
        key = { it },
    ) { Box(Modifier.nestedScroll(KeepsItsOwnDrag)) { page(it) } }
}

/** How far across the screen a slow drag brings the next page; a quick one needs less. Compose's own is half of it. */
private const val TURNS_AT = 0.2f

/** What a strip did not use of a sideways drag ends here, so reaching its last chip never turns the page. */
private val KeepsItsOwnDrag =
    object : NestedScrollConnection {
        override fun onPostScroll(
            consumed: Offset,
            available: Offset,
            source: NestedScrollSource,
        ): Offset = Offset(available.x, 0f)

        override suspend fun onPostFling(
            consumed: Velocity,
            available: Velocity,
        ): Velocity = Velocity(available.x, 0f)
    }
