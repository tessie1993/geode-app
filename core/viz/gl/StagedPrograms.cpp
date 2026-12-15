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
    for (const auto& request : waiting) {
        std::string error;
        answer(request, program::build(request.vert, request.frag, cache_, &error), error);
    }
}

StagedPrograms::Ticket StagedPrograms::request(std::string what, const std::string& vert, const std::string& frag, Sink sink) {
    Request request{0, std::move(what), vert, frag, std::move(sink)};
    if (!staged_) {
        const util::TraceSection section("geode.programCompile");
        std::string error;
        answer(request, program::build(vert, frag, cache_, &error), error);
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

void StagedPrograms::collect() {
    std::vector<Request> waiting;
    waiting.swap(requests_);
    for (auto& request : waiting) {
        std::string error;
        GLuint program = 0;
        bool deferred = false;
        {
            const ProgramStager::Attempt attempt(stager_);
            program = program::build(request.vert, request.frag, cache_, &error);
            deferred = attempt.deferred();
        }
        if (deferred) {
            glDeleteProgram(program);  // the stager's empty stand-in
            requests_.push_back(std::move(request));
            continue;
        }
        answer(request, program, error);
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
        for (const auto& request : waiting) answer(request, 0, "the driver did not finish compiling it");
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
