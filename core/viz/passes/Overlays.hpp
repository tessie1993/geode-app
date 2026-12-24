#pragma once
#include <GLES3/gl3.h>

#include <optional>

#include "api/geode_api.h"
#include "viz/params/Params.hpp"
#include "viz/styles/shared/FlowField.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/gl/StagedPrograms.hpp"

namespace geode::viz {

// The flow field shared by every scene: Liquid mode rides it and Smear bends the picture by it. Its 14 programs
// and grids are built on its first use, not with the surface, so a surface that never pours or smears never
// builds them. Live, the frame that first uses it only asks for them (StagedPrograms): the picture shows without
// the flow for the few frames they take, never held up by them. An export has them on that frame.
class Overlays {
public:
    Overlays(const ProgramLoader& loader, StagedPrograms& programs) : loader_(loader), programs_(programs) {}
    ~Overlays() { release(); }
    Overlays(const Overlays&) = delete;
    Overlays& operator=(const Overlays&) = delete;

    // The field if it was built, else null; never asks for it.
    fluid::FlowField* flow() { return flow_ && !building_ ? &*flow_ : nullptr; }
    // The field, asked for (at the last size) if this surface has not yet. Null until it is built, and before recreate().
    fluid::FlowField* useFlow();

    // GL thread.
    // A new context: the old field is let go, and the next useFlow() asks for one on this context.
    void recreate();
    void resize(int width, int height);
    void release();
    void stepFlow(const GeodeSoundFrame& features, float dt, const SceneParams& p, bool live);

private:
    const ProgramLoader& loader_;
    StagedPrograms& programs_;
    std::optional<fluid::FlowField> flow_;
    StagedPrograms::Ticket ticket_ = 0;
    bool building_ = false;  // asked for and not whole yet
    bool wanted_ = false;  // a context is current for the field (recreate() ran, release() did not)
    int width_ = 0;
    int height_ = 0;
};

}  // namespace geode::viz
