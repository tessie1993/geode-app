#pragma once
#include <GLES3/gl3.h>

#include <cstdint>
#include <functional>
#include <string>
#include <vector>

#include "viz/gl/ProgramBinaryCache.hpp"
#include "viz/gl/ProgramStager.hpp"

namespace geode::viz {

// Programs whose owner can draw without them for a few frames (a pass that is an extra, Morph World's
// specialized fragment): asked for here, they are compiled by this class's own ProgramStager in budgeted steps
// (step(), the renderer's once a frame in its FrameBuilds turn) and handed to the owner's sink on the step that
// finishes them, never compiled by the frame that asks. An export builds inline (setStaged(false)): the sink
// runs inside request(), so its frames are the same however long the driver takes.
//
// An owner that needs several programs at once and builds them in its own create() (a fluid solver's fourteen) asks for
// the set (requestSet) and gets them whole, over as many frames as they take.
//
// GL thread only. A sink is called at most once, from request(), step() or setStaged(false). An owner that goes
// away first cancels its ticket; release() and forget() drop every request unanswered.
class StagedPrograms {
public:
    // 0: nothing is waiting (the request was answered inline).
    using Ticket = uint32_t;
    // `program` is the receiver's to delete; 0 with the reason in `error` when it did not build.
    using Sink = std::function<void(GLuint program, const std::string& error)>;
    // A driver that finishes nothing for this long is not waited on: what is asked for is answered as failed.
    static constexpr double kStallSeconds = 30.0;

    explicit StagedPrograms(ProgramBinaryCache* cache) : cache_(cache), stager_(cache) {}
    StagedPrograms(const StagedPrograms&) = delete;
    StagedPrograms& operator=(const StagedPrograms&) = delete;

    // Live (true, the default) or an export (false). Going to false builds what is still asked for, at once.
    void setStaged(bool staged);
    // The new context's GL_KHR_parallel_shader_compile, after release() or forget().
    void onContext(bool parallelCompile) { stager_.onContext(parallelCompile); }
    // `what` names the program in the log when it does not build.
    Ticket request(std::string what, const std::string& vert, const std::string& frag, Sink sink);
    // Programs their owner builds together. `make` is the owner's own build, every program::build in it answered by the
    // stager: it runs first to learn what the set needs, then again once all of it is compiled. `drop` undoes a make()
    // that still held stand-ins. `done(true)` follows the make() that was whole (a program the driver refused is the
    // owner's to notice in it); `done(false)` says the driver finished nothing for kStallSeconds. An export runs make()
    // and done(true) inside this call. None of the three may ask for or cancel a request.
    Ticket requestSet(std::string what, std::function<void()> make, std::function<void()> drop, std::function<void(bool)> done);
    // The request's sink (or a set's done) is not called; a ticket already answered or dropped is ignored.
    void cancel(Ticket ticket);
    // Once per frame while pending(), within `sliceS` (what the frame's BuildClock has left; one blocking
    // compile at most, BuildBudget).
    void step(double nowS, double sliceS);
    bool pending() const { return !requests_.empty(); }
    // GL thread with the context that made them: deletes what the stager holds.
    void release();
    // The context is gone: the same without GL calls.
    void forget();

private:
    struct Request {
        Ticket ticket = 0;
        std::string what;
        std::string vert;
        std::string frag;
        Sink sink;
        // A set (requestSet): the three above are unused.
        std::function<void()> make;
        std::function<void()> drop;
        std::function<void(bool)> done;
    };
    // The request built at once, on this thread (an export).
    void buildInline(const Request& request) const;
    // One try through the stager; false when it handed out a stand-in and the request still waits.
    bool attempt(const Request& request);
    // What a driver that finishes nothing leaves the owner with.
    void giveUp(const Request& request) const;
    Ticket enlist(Request request);
    // Answers every request whose program the stager has finished; queues the others.
    void collect();
    void answer(const Request& request, GLuint program, const std::string& error) const;

    ProgramBinaryCache* cache_;
    ProgramStager stager_;
    bool staged_ = true;
    Ticket lastTicket_ = 0;
    std::vector<Request> requests_;
    // The stager's progress count and when it last moved (kStallSeconds); below 0 while it is idle.
    int progress_ = 0;
    double movedS_ = -1.0;
};

}  // namespace geode::viz
