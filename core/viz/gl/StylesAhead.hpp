#pragma once
#include <mutex>
#include <set>
#include <string>
#include <utility>
#include <vector>

namespace geode::viz {

// The styles the user is likely to open next, nearest first, as the shell names them each time the style on screen
// changes (the ones a swipe either way lands on). A live renderer goes through them one at a time once it is calm and has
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
    // The nearest one the caller has not `seen`, added to it; "" for none.
    std::string next(std::set<std::string>& seen) const {
        const std::lock_guard<std::mutex> lock(mutex_);
        for (const std::string& id : ids_) {
            if (seen.insert(id).second) return id;
        }
        return {};
    }

private:
    mutable std::mutex mutex_;
    std::vector<std::string> ids_;
};

}  // namespace geode::viz
