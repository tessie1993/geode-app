#include "viz/gl/StagedPrograms.hpp"

#include <utility>

#include "util/Log.hpp"
#include "util/Trace.hpp"
#include "viz/gl/Program.hpp"

namespace geode::viz {

namespace {
constexpr const char* kTag = "StagedPrograms";
}  // namespace

void StagedPrograms::setStaged(bool staged) {
    if (staged_ == staged) return;
    staged_ = staged;
    if (staged_) return;
    std::vector<Request> waiting;
    waiting.swap(requests_);
    stager_.clear();
    movedS_ = -1.0;
    for (const auto& request : waiting) buildInline(request);
}

void StagedPrograms::buildInline(const Request& request) const {
    const util::TraceSection section("geode.programCompile");
    if (request.make) {
        request.make();
        request.done(true);
        return;
    }
    std::string error;
    answer(request, program::build(request.vert, request.frag, cache_, &error), error);
}

StagedPrograms::Ticket StagedPrograms::request(std::string what, const std::string& vert, const std::string& frag, Sink sink) {
    return enlist({0, std::move(what), vert, frag, std::move(sink), {}, {}, {}});
}

StagedPrograms::Ticket StagedPrograms::requestSet(std::string what, std::function<void()> make, std::function<void()> drop,
                                                  std::function<void(bool)> done) {
    return enlist({0, std::move(what), {}, {}, {}, std::move(make), std::move(drop), std::move(done)});
}

StagedPrograms::Ticket StagedPrograms::enlist(Request request) {
    if (!staged_) {
        buildInline(request);
        return 0;
    }
    request.ticket = ++lastTicket_;
    requests_.push_back(std::move(request));
    return lastTicket_;
}

void StagedPrograms::cancel(Ticket ticket) {
    if (ticket == 0) return;
    std::erase_if(requests_, [ticket](const Request& request) { return request.ticket == ticket; });
    // step() runs only while something is asked for: what was compiling for this one would stay.
    if (requests_.empty()) {
        stager_.clear();
        movedS_ = -1.0;
    }
}

void StagedPrograms::answer(const Request& request, GLuint program, const std::string& error) const {
    if (program == 0) GEODE_LOGW(kTag, "%s did not build: %s", request.what.c_str(), error.c_str());
    if (request.sink) {
        request.sink(program, error);
    } else if (program != 0) {
        glDeleteProgram(program);
    }
}

bool StagedPrograms::attempt(const Request& request) {
    std::string error;
    GLuint program = 0;
    bool deferred = false;
    {
        const ProgramStager::Attempt attempt(stager_);
        if (request.make) {
            request.make();
        } else {
            program = program::build(request.vert, request.frag, cache_, &error);
        }
        deferred = attempt.deferred();
    }
    if (request.make) {
        if (deferred) {
            request.drop();
        } else {
            request.done(true);
        }
    } else if (deferred) {
        glDeleteProgram(program);  // the stager's empty stand-in
    } else {
        answer(request, program, error);
    }
    return !deferred;
}

void StagedPrograms::giveUp(const Request& request) const {
    constexpr const char* kReason = "the driver did not finish compiling it";
    if (!request.make) return answer(request, 0, kReason);
    GEODE_LOGW(kTag, "%s did not build: %s", request.what.c_str(), kReason);
    request.done(false);
}

void StagedPrograms::collect() {
    std::vector<Request> waiting;
    waiting.swap(requests_);
    for (auto& request : waiting) {
        if (!attempt(request)) requests_.push_back(std::move(request));
    }
    // Nothing asked for: what the stager still holds (a cancelled request's program, a failure) goes.
    if (requests_.empty()) stager_.clear();
}

void StagedPrograms::step(double nowS, double sliceS) {
    // Asked only while the stager is idle: each ask for a program it has not finished queues another copy.
    if (stager_.idle()) collect();
    if (stager_.idle()) {
        movedS_ = -1.0;
        return;
    }
    if (movedS_ < 0.0 || stager_.progress() != progress_) {
        movedS_ = nowS;
        progress_ = stager_.progress();
    }
    if (nowS - movedS_ > kStallSeconds) {
        std::vector<Request> waiting;
        waiting.swap(requests_);
        stager_.clear();
        movedS_ = -1.0;
        for (const auto& request : waiting) giveUp(request);
        return;
    }
    stager_.step(nowS, sliceS);
    if (stager_.idle()) {
        collect();
        movedS_ = -1.0;
    }
}

void StagedPrograms::release() {
    requests_.clear();
    stager_.clear();
    movedS_ = -1.0;
}

void StagedPrograms::forget() {
    requests_.clear();
    stager_.forget();
    movedS_ = -1.0;
}

}  // namespace geode::viz
