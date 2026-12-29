#pragma once
#include <GLES3/gl3.h>

#include "viz/flying/FlyPlan.hpp"
#include "viz/gl/Framebuffer.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/gl/StagedPrograms.hpp"

namespace geode::viz::flying {

// Draws the flying particles (FlyPlan) over the finished picture, into a target of its own. Off, it returns the picture
// and holds no target. Live, its two programs are asked for on the first frame that wants them and the picture shows
// without the particles until they are there; an export builds them on that frame.
class FlyPass {
public:
    struct Frame {
        GLuint picture = 0;
        int width = 1;
        int height = 1;
        float dt = 0.0f;      // the music's clock
        float wallDt = 0.0f;  // the idle window's
        GLuint quadVao = 0;   // the renderer's VAO with no attributes
    };

    FlyPass(const ProgramLoader& loader, StagedPrograms& programs) : loader_(loader), programs_(programs) {}
    ~FlyPass() { release(); }
    FlyPass(const FlyPass&) = delete;
    FlyPass& operator=(const FlyPass&) = delete;

    // The texture to show: f.picture itself when nothing was drawn.
    GLuint run(const Plan& plan, const Frame& f);
    // The same particles over a transition's outgoing picture; `picture` itself when run() drew nothing.
    GLuint over(GLuint picture);
    void releaseTargets();
    void release();

private:
    void ask();
    void draw(GLuint picture, Framebuffer& target);

    const ProgramLoader& loader_;
    StagedPrograms& programs_;
    StagedPrograms::Ticket ticket_ = 0;
    bool asked_ = false;
    UniformCache copy_{0};
    UniformCache fly_{0};
    Framebuffer target_{"flying"};
    Framebuffer outgoing_{"flyingOut"};
    bool outgoingAsked_ = false;
    bool drew_ = false;
    float idle_ = kIdleSeconds;
    Clock clock_;
    Plan plan_;
    Frame frame_;
};

}  // namespace geode::viz::flying
