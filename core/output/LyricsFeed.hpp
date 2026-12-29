#pragma once

// A video's lyric lines on their way from the shell, which can draw text, to the render thread, which cannot wait
// for it: each line drawn once, a few lines ahead of the picture, never the whole song at a time (a 4K line is
// megabytes). The shell's worker asks next() for the line to draw and put()s it; the render take()s each line when
// the picture first shows it. Host-tested in core/tests/lyrics_feed_test.cpp.

#include <condition_variable>
#include <cstddef>
#include <cstdint>
#include <deque>
#include <mutex>
#include <utility>
#include <vector>

namespace geode::output {

class LyricsFeed {
public:
    // One line drawn: premultiplied RGBA8, top row first. No size: a line with nothing to see.
    struct Tile {
        int line = -1;
        int width = 0;
        int height = 0;
        std::vector<uint8_t> rgba;
    };
    // The lines drawn and not yet shown, at most.
    static constexpr size_t kAhead = 2;

    // `timesMs` are the song's lines' times, ascending; `first` is the first line the video needs.
    LyricsFeed(std::vector<long long> timesMs, int first) : times_(std::move(timesMs)), first_(first < 0 ? 0 : first), next_(first_) {}

    const std::vector<long long>& times() const { return times_; }

    // The shell's worker. The line to draw now, waiting until there is room for one; -1 once the feed is closed. The
    // same line is named until it is put. A line the render no longer waits for is dropped by put.
    int next() {
        std::unique_lock<std::mutex> lock(lock_);
        changed_.wait(lock, [this] { return closed_ || (next_ < count() && ready_.size() < kAhead); });
        return closed_ ? -1 : next_;
    }
    void put(Tile tile) {
        {
            std::lock_guard<std::mutex> lock(lock_);
            if (closed_ || tile.line != next_) return;
            ready_.push_back(std::move(tile));
            ++next_;
        }
        changed_.notify_all();
    }

    // The render thread, for lines in rising order: `line`'s tile, waiting for the shell to draw it; the lines before
    // it are let go. False when there is none to come: closed, or a line already taken.
    bool take(int line, Tile* out) {
        std::unique_lock<std::mutex> lock(lock_);
        if (line < 0 || line >= count()) return false;
        while (!closed_) {
            while (!ready_.empty() && ready_.front().line < line) ready_.pop_front();
            if (!ready_.empty()) {
                if (ready_.front().line != line) return false;
                *out = std::move(ready_.front());
                ready_.pop_front();
                changed_.notify_all();
                return true;
            }
            if (next_ > line) return false;
            next_ = line;
            changed_.notify_all();
            changed_.wait(lock);
        }
        return false;
    }

    // The render starts over from its first frame (output/VideoExport tries another codec).
    void rewind() {
        {
            std::lock_guard<std::mutex> lock(lock_);
            if (next_ - static_cast<int>(ready_.size()) == first_) return;  // nothing was taken yet
            ready_.clear();
            next_ = first_;
        }
        changed_.notify_all();
    }

    // The render ended or was cancelled: nobody waits any more. Any thread.
    void close() {
        {
            std::lock_guard<std::mutex> lock(lock_);
            closed_ = true;
            ready_.clear();
        }
        changed_.notify_all();
    }

private:
    int count() const { return static_cast<int>(times_.size()); }

    const std::vector<long long> times_;
    const int first_;
    std::mutex lock_;
    std::condition_variable changed_;
    std::deque<Tile> ready_;
    int next_;  // the line after the last one ready
    bool closed_ = false;
};

}  // namespace geode::output
