#pragma once
#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <memory>
#include <type_traits>

#include "sound/SoundDetail.hpp"

namespace geode::sound {

// The last hops' SoundDetail, by the index each hop is published under (hop/AnalysisThread::Heard::index): one thread
// writes, any number read, seqlocked as the published hops are. No lock and no allocation past construction. A hop
// nobody asked the detail of has no entry, and reads false.
class DetailRing {
public:
    explicit DetailRing(int hops) : capacity_(static_cast<uint64_t>(hops)), slots_(std::make_unique<Slot[]>(capacity_)) {}

    void write(uint64_t index, const SoundDetail& detail) {
        std::array<uint32_t, kWords> words;
        std::memcpy(words.data(), &detail, sizeof detail);
        Slot& slot = slots_[index % capacity_];
        const uint32_t seq = slot.seq.load(std::memory_order_relaxed);
        slot.seq.store(seq + 1, std::memory_order_relaxed);
        // Release on every store after the odd seq, so a reader that loads any of them sees the seq moved on.
        slot.index.store(index, std::memory_order_release);
        for (size_t i = 0; i < kWords; ++i) slot.words[i].store(words[i], std::memory_order_release);
        slot.seq.store(seq + 2, std::memory_order_release);
    }

    bool read(uint64_t index, SoundDetail& out) const {
        const Slot& slot = slots_[index % capacity_];
        std::array<uint32_t, kWords> words;
        for (int attempt = 0; attempt < kTries; ++attempt) {
            const uint32_t before = slot.seq.load(std::memory_order_acquire);
            if ((before & 1u) != 0) continue;
            if (before == 0 || slot.index.load(std::memory_order_acquire) != index) return false;
            for (size_t i = 0; i < kWords; ++i) words[i] = slot.words[i].load(std::memory_order_acquire);
            if (slot.seq.load(std::memory_order_relaxed) != before) continue;
            std::memcpy(static_cast<void*>(&out), words.data(), sizeof out);
            return true;
        }
        return false;
    }

private:
    static constexpr int kTries = 64;
    static_assert(std::is_trivially_copyable_v<SoundDetail> && sizeof(SoundDetail) % sizeof(uint32_t) == 0);
    static constexpr size_t kWords = sizeof(SoundDetail) / sizeof(uint32_t);
    struct Slot {
        std::atomic<uint32_t> seq{0};
        std::atomic<uint64_t> index{0};
        std::array<std::atomic<uint32_t>, kWords> words{};
    };

    const uint64_t capacity_;
    std::unique_ptr<Slot[]> slots_;
};

}  // namespace geode::sound
