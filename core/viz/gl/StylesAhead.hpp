#pragma once
#include <mutex>
#include <string>
#include <utility>
#include <vector>

namespace geode::viz {

// The styles the user is likely to open next, nearest first, as the shell names them each time the style on screen
// changes (the ones a swipe either way lands on). A live renderer takes them one at a time once it is calm and has
// their programs compiled into the binary cache, so opening one loads instead of compiling. Any thread.
class StylesAhead {
public:
    static StylesAhead& process() {
        static StylesAhead instance;
        return instance;
    }
    void set(std::vector<std::string> ids) {
        const std::lock_guard<std::mutex> lock(mutex_);
        ids_ = std::move(ids);
    }
    // The nearest one left, "" for none. Each is given once.
    std::string take() {
        const std::lock_guard<std::mutex> lock(mutex_);
        if (ids_.empty()) return {};
        std::string id = std::move(ids_.front());
        ids_.erase(ids_.begin());
        return id;
    }

private:
    std::mutex mutex_;
    std::vector<std::string> ids_;
};

}  // namespace geode::viz
