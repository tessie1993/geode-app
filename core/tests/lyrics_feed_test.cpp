// Host-side checks for the lyric lines' way from the shell's worker to the render (core/output/LyricsFeed): every line
// the picture shows is drawn once, a few ahead at most, and nobody waits after the end. Also run under
// ThreadSanitizer. Built and run by CI ("Native host tests"); no device.
#include <atomic>
#include <chrono>
#include <cstdio>
#include <numeric>
#include <thread>
#include <vector>

#include "output/LyricsFeed.hpp"

using geode::output::LyricsFeed;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

std::vector<long long> times(int count) {
    std::vector<long long> out(static_cast<size_t>(count));
    std::iota(out.begin(), out.end(), 0);
    return out;
}

LyricsFeed::Tile tileOf(int line) { return {line, 1, 1, std::vector<uint8_t>(4, static_cast<uint8_t>(line))}; }

// The shell's worker: draws what it is asked for until there is no more.
std::thread worker(LyricsFeed& feed, std::vector<int>* drawn) {
    return std::thread([&feed, drawn] {
        for (int line = feed.next(); line >= 0; line = feed.next()) {
            drawn->push_back(line);
            feed.put(tileOf(line));
        }
    });
}

void everyLineOnce() {
    LyricsFeed feed(times(200), 0);
    std::vector<int> drawn;
    std::thread shell = worker(feed, &drawn);
    bool right = true;
    for (int line = 0; line < 200; ++line) {
        LyricsFeed::Tile tile;
        right = right && feed.take(line, &tile) && tile.line == line && tile.rgba == tileOf(line).rgba;
    }
    feed.close();
    shell.join();
    check(right, "every line arrives, its own pixels with it");
    check(drawn == [] { std::vector<int> all(200); std::iota(all.begin(), all.end(), 0); return all; }(), "each drawn once, in order");
}

void bounded() {
    LyricsFeed feed(times(50), 7);
    for (size_t i = 0; i < LyricsFeed::kAhead; ++i) {
        const int line = feed.next();
        check(line == 7 + static_cast<int>(i), "the first line asked for is the video's first");
        feed.put(tileOf(line));
    }
    std::atomic<int> asked{-2};
    std::thread shell([&] { asked = feed.next(); });
    std::this_thread::sleep_for(std::chrono::milliseconds(30));
    check(asked == -2, "with the lines ahead drawn the worker waits");
    LyricsFeed::Tile tile;
    check(feed.take(7, &tile), "the first line is there");
    shell.join();
    check(asked == 9, "a line taken makes room for the next");
    check(!feed.take(7, &tile), "a line is taken once");
}

void skipped() {
    LyricsFeed feed(times(50), 0);
    feed.put(tileOf(feed.next()));
    const int late = feed.next();
    check(late == 1, "line 1 is being drawn");
    std::vector<int> drawn;
    std::atomic<bool> got{false};
    LyricsFeed::Tile tile;
    std::thread render([&] { got = feed.take(20, &tile); });
    while (feed.next() != 20) std::this_thread::yield();
    feed.put(tileOf(late));  // the line nobody waits for any more
    feed.put(tileOf(20));
    render.join();
    check(got && tile.line == 20, "a jump goes straight to its line");
    check(!feed.take(50, &tile) && !feed.take(-1, &tile), "there is no line past the last");
}

void rewound() {
    LyricsFeed feed(times(20), 3);
    std::vector<int> drawn;
    std::thread shell = worker(feed, &drawn);
    feed.rewind();
    LyricsFeed::Tile tile;
    bool right = true;
    for (int line = 3; line < 9; ++line) right = right && feed.take(line, &tile) && tile.line == line;
    feed.rewind();
    for (int line = 3; line < 20; ++line) right = right && feed.take(line, &tile) && tile.line == line;
    feed.close();
    shell.join();
    check(right, "a render that starts over gets its lines again");
}

void ended() {
    LyricsFeed feed(times(20), 0);
    LyricsFeed::Tile tile;
    std::atomic<bool> got{true};
    std::thread render([&] { got = feed.take(0, &tile); });
    std::this_thread::sleep_for(std::chrono::milliseconds(10));
    feed.close();
    render.join();
    check(!got, "a cancel lets the render go");
    check(feed.next() == -1, "and the worker");
    feed.put(tileOf(0));
    check(!feed.take(0, &tile), "nothing is kept after the end");

    LyricsFeed early(times(3), -1);
    check(early.next() == 0, "a video that starts before the first line needs the first");
    std::vector<int> drawn;
    std::thread shell = worker(early, &drawn);
    early.close();
    shell.join();
    check(early.next() == -1, "a worker waiting for room is let go");
}

}  // namespace

int main() {
    everyLineOnce();
    bounded();
    skipped();
    rewound();
    ended();
    if (failures == 0) std::printf("lyrics_feed_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
