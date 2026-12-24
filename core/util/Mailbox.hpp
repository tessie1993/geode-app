#pragma once
#include <atomic>
#include <memory>
#include <utility>

// The newest of a value, handed from any thread to one taker without a lock: put() swaps a whole new value in and
// frees one nobody took, take() swaps it out. Neither side can make the other wait, whatever the scheduler does to
// it halfway, so what the UI hands the render thread goes through one of these. Values put between two takes merge
// into the last. Host-tested (core/tests/look_handover_test.cpp).
namespace geode::util {

template <class T>
class Mailbox {
public:
    Mailbox() = default;
    Mailbox(const Mailbox&) = delete;
    Mailbox& operator=(const Mailbox&) = delete;
    ~Mailbox() { delete slot_.load(std::memory_order_acquire); }

    // Any thread.
    void put(std::unique_ptr<T> next) { delete slot_.exchange(next.release(), std::memory_order_acq_rel); }
    void put(T next) { put(std::make_unique<T>(std::move(next))); }

    // The taker's thread: the newest value put since the last take, or null.
    std::unique_ptr<T> take() {
        if (slot_.load(std::memory_order_relaxed) == nullptr) return nullptr;
        return std::unique_ptr<T>(slot_.exchange(nullptr, std::memory_order_acq_rel));
    }

private:
    std::atomic<T*> slot_{nullptr};
};

}  // namespace geode::util
