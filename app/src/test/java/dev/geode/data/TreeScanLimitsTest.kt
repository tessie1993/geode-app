package dev.geode.data

import dev.geode.engine.bridge.LibraryNative
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** #1576: a folder scan takes a bounded listing from the documents provider, and says when it stopped short. */
class TreeScanLimitsTest {
    /** A provider's tree: ids ending in '/' are folders; [children] may be endless. */
    private class Tree(
        val children: (String) -> Sequence<String>,
    ) {
        val asked = mutableListOf<Int>()
        var rowsRead = 0

        fun list(
            id: String,
            max: Int,
        ): TreeListing {
            asked += max
            val rows = children(id).take(max + 1).toList()
            rowsRead += rows.size
            return TreeListing(rows.take(max).map { TreeEntry(it, it, null, it.endsWith("/")) }, rows.size > max)
        }
    }

    private fun actions(
        entries: List<TreeEntry>,
        depth: Int,
    ): IntArray = IntArray(entries.size) { if (entries[it].isDirectory) LibraryNative.WALK_DESCEND else LibraryNative.WALK_KEEP_AUDIO }

    private fun scan(
        tree: Tree,
        limits: TreeScanLimits,
        isActive: () -> Boolean = { true },
        list: (String, Int) -> TreeListing = tree::list,
    ): Pair<List<String>, Boolean> {
        val kept = mutableListOf<String>()
        val partial = walkTreeBounded("root/", limits, isActive, list, ::actions) { kept += it.documentId }
        return kept to partial
    }

    private val roomy = TreeScanLimits(perDirectory = 100, visited = 1_000, kept = 1_000)

    @Test
    fun aTreeWithinTheLimitsIsScannedWhole() {
        val tree =
            Tree {
                when (it) {
                    "root/" -> sequenceOf("a.mp3", "sub/", "b.mp3")
                    "sub/" -> sequenceOf("c.mp3")
                    else -> emptySequence()
                }
            }
        assertEquals(listOf("a.mp3", "c.mp3", "b.mp3") to false, scan(tree, roomy))
    }

    @Test
    fun anEndlessFolderIsReadOnlyToThePerDirectoryLimit() {
        val tree = Tree { generateSequence(0) { it + 1 }.map { "t$it.mp3" } }
        val (kept, partial) = scan(tree, roomy.copy(perDirectory = 10))
        assertEquals(10, kept.size)
        assertTrue(partial)
        assertEquals(listOf(10), tree.asked)
        assertEquals(11, tree.rowsRead)
    }

    @Test
    fun endlessNestingStopsAtTheVisitedLimit() {
        val tree = Tree { sequenceOf("${it}x/", "${it}y/", "${it}t.mp3") }
        val (kept, partial) = scan(tree, roomy.copy(visited = 20))
        assertTrue(partial)
        assertTrue(tree.rowsRead <= 20 + tree.asked.size)
        assertTrue(kept.size <= 20)
    }

    @Test
    fun theKeptLimitEndsTheWalk() {
        val tree =
            Tree {
                if (it == "root/") (0 until 50).asSequence().map { n -> "d$n/" } else (0 until 5).asSequence().map { n -> "$it$n.mp3" }
            }
        val (kept, partial) = scan(tree, roomy.copy(kept = 12))
        assertEquals(12, kept.size)
        assertTrue(partial)
        // The root and the three folders it took to fill up; the other 47 were never listed.
        assertEquals(4, tree.asked.size)
    }

    @Test
    fun exactlyTheKeptLimitIsNotPartial() {
        val tree = Tree { if (it == "root/") sequenceOf("a.mp3", "b.mp3") else emptySequence() }
        assertEquals(listOf("a.mp3", "b.mp3") to false, scan(tree, roomy.copy(kept = 2)))
    }

    @Test
    fun aListerThatIgnoresTheLimitIsStillHeldToIt() {
        val tree = Tree { emptySequence() }
        val all = (0 until 500).map { TreeEntry("t$it.mp3", "t$it.mp3", "audio/mpeg", false) }
        val (kept, partial) = scan(tree, roomy.copy(perDirectory = 7)) { _, _ -> TreeListing(all, truncated = false) }
        assertEquals(7, kept.size)
        assertTrue(partial)
    }

    @Test
    fun aCancelledScanStopsBetweenEntries() {
        val tree = Tree { if (it == "root/") (0 until 50).asSequence().map { n -> "t$n.mp3" } else emptySequence() }
        var left = 3
        val (kept, partial) = scan(tree, roomy, isActive = { left-- > 0 })
        assertEquals(3, kept.size)
        assertFalse(partial)
    }
}
