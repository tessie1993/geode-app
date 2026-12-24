#pragma once
#include <memory>
#include <mutex>
#include <string>
#include <utility>

#include "util/Mailbox.hpp"
#include "viz/looks/LookSnapshot.hpp"

// How a look goes from the shell to the renderer. The shell owns what the user asked for and publishes it whole; the
// render thread takes the newest one once, at the start of a frame, and from there alone owns what it draws with. A
// frame never waits for a publisher and never sees half a look: the only thing the two share is a Mailbox.
//
// The saved texts are read here, on the publisher's thread, so a frame only copies the result; a text that is the
// same as the last one's is not read again, so a slider's steps read none.
// Pure: `Reader` is geode_viz_api.cpp's binding to the real parsers, and a slow one in core/tests/look_handover_test.cpp.
namespace geode::viz {

// Reader: types Matrix and Reactions, and
//   static Matrix matrix(const std::string& lfos, const std::string& adsrs);
//   static Reactions reactions(const char* text);  // null: no list
template <class Reader>
struct ReadLook {
    LookSnapshot look;
    std::shared_ptr<const typename Reader::Matrix> matrix;
    std::shared_ptr<const typename Reader::Reactions> reactions;
};

template <class Reader>
class LookHandover {
public:
    using Read = ReadLook<Reader>;

    // Any thread but the render thread's frame. Publishers wait for each other, so the last call is the last look.
    void publish(LookSnapshot next) {
        std::lock_guard<std::mutex> one(publishers_);
        auto read = std::make_unique<Read>();
        read->look = std::move(next);
        const LookSnapshot& l = read->look;
        read->matrix = last_.matrix && l.lfos == last_.look.lfos && l.adsrs == last_.look.adsrs
                           ? last_.matrix
                           : std::make_shared<const typename Reader::Matrix>(Reader::matrix(l.lfos, l.adsrs));
        read->reactions = last_.reactions && l.hasReactions == last_.look.hasReactions && l.reactions == last_.look.reactions
                              ? last_.reactions
                              : std::make_shared<const typename Reader::Reactions>(
                                    Reader::reactions(l.hasReactions ? l.reactions.c_str() : nullptr));
        last_ = *read;
        box_.put(std::move(read));
    }

    // Render thread: the newest look published since the last take, or null.
    std::unique_ptr<Read> take() { return box_.take(); }

private:
    std::mutex publishers_;  // never taken by take()
    Read last_;              // under publishers_
    util::Mailbox<Read> box_;
};

}  // namespace geode::viz
