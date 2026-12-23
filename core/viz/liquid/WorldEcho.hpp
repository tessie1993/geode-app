#pragma once

#include <algorithm>
#include <cmath>
#include <string_view>

#include "sound/DriveGain.hpp"
#include "sound/SoundFrame.h"
#include "viz/liquid/FeedbackMotion.hpp"
#include "viz/modulation/VisualSafety.hpp"
#include "viz/passes/EndlessZoom.hpp"

namespace geode::viz::liquid::echo {

// A world's own echo: with Trails on, these shader styles feed their last frame back through a motion of their
// own that the music pushes, so the light of the world streams, coils and boils around it. The bass zooms the
// stream, the mids turn it, the treble boils it, a build winds it up bar by bar and a drop throws it (`drop`:
// below 0 it reverses). The shader's half is liquid_frag's glow echo (uEchoKeep, uEchoHue): the brighter of the
// world and its echo shows, so the world itself stays crisp. A style not in the table keeps the plain Trails.
//
// Nothing here is remembered between frames: the same sound frame and time give the same motion.

struct WorldEcho {
    const char* id;
    float hold;       // seconds for the echo's light to halve, at the default Trail length and a full soak()
    float hue;        // radians a second the echo's colours turn
    float zoom;       // octaves a second: above 0 streams outward, below 0 falls inward
    float zoomExp;    // above 1 the rim streams faster than the middle, below 1 the middle does
    float rot;        // radians a second
    float warp;       // how far the echo bends
    float warpScale;  // the size of the bends: larger is broader
    float warpSpeed;
    float bass;       // octaves a second per unit of bassAtt over its mean
    float mid;        // radians a second per unit of midAtt over its mean
    float treble;     // warp per unit of trebleAtt over its mean
    float drop;       // what a drop multiplies the zoom and the turn by
    float wander;     // how far the centre drifts from the middle, 0..0.3
};

inline constexpr WorldEcho kWorldEchoes[] = {
    // id                  hold  hue   zoom  zExp  rot    warp scale speed bass  mid   treb  drop  wander
    {"terra_canyon",       0.60f, 0.6f, 0.50f, 1.4f, 0.12f, 0.7f, 1.6f, 1.0f, 0.8f, 0.4f, 0.8f, -1.0f, 0.10f},
    {"terra_dunes",        0.70f, 0.4f, 0.15f, 1.2f, 0.00f, 1.3f, 2.6f, 0.6f, 0.3f, 0.2f, 1.0f, 2.0f, 0.06f},
    {"terra_glacier",      0.90f, 0.3f, 0.25f, 0.7f, -0.05f, 0.4f, 0.8f, 0.4f, 0.6f, 0.2f, 1.6f, -1.5f, 0.05f},
    {"terra_isles",        0.50f, 0.5f, -0.25f, 1.3f, 0.10f, 0.8f, 2.0f, 0.7f, -0.5f, 0.3f, 0.6f, -2.0f, 0.12f},
    {"terra_mesa",         0.55f, 0.9f, 0.40f, 1.0f, 0.00f, 0.3f, 1.0f, 0.8f, 1.0f, 0.6f, 0.5f, 1.8f, 0.00f},
    {"terra_moon",         1.10f, 0.4f, 0.20f, 1.8f, 0.18f, 0.3f, 2.4f, 0.4f, 0.5f, 0.3f, 0.5f, -1.8f, 0.04f},
    {"terra_night",        0.65f, 0.5f, 0.10f, 1.0f, 0.04f, 1.0f, 3.0f, 0.5f, 0.3f, 0.2f, 1.2f, 2.5f, 0.08f},
    {"terra_ridge",        0.70f, 0.8f, 0.45f, 1.6f, -0.15f, 0.9f, 1.4f, 0.9f, 0.7f, 0.5f, 0.8f, -1.0f, 0.10f},
    {"terra_terraces",     0.45f, 0.7f, 0.60f, 1.2f, 0.10f, 0.2f, 1.0f, 0.8f, 1.1f, 0.3f, 0.6f, 1.6f, 0.06f},
    {"terra_topo",         0.80f, 0.6f, 0.30f, 0.6f, 0.08f, 1.2f, 1.2f, 0.9f, 0.6f, 0.4f, 1.2f, 1.8f, 0.10f},
    {"terra_volcano",      0.70f, 0.5f, 0.35f, 1.4f, 0.00f, 1.2f, 1.6f, 1.2f, 1.0f, 0.2f, 1.0f, 2.0f, 0.05f},
    {"terra_wire",         0.50f, 1.0f, 0.70f, 1.5f, 0.20f, 0.2f, 1.0f, 0.6f, 0.9f, 0.6f, 0.4f, -1.0f, 0.12f},
    {"nebula_cluster",     0.70f, 0.8f, 0.50f, 1.4f, 0.12f, 0.8f, 1.6f, 1.0f, 0.8f, 0.4f, 0.8f, -1.0f, 0.12f},
    {"nebula_dust",        0.70f, 0.4f, 0.15f, 0.8f, 0.10f, 1.6f, 2.2f, 0.6f, 0.4f, 0.3f, 1.4f, -2.0f, 0.10f},
    {"nebula_flight",      0.60f, 0.6f, 0.95f, 1.6f, 0.08f, 0.4f, 1.6f, 0.8f, 0.9f, 0.5f, 0.5f, 1.4f, 0.10f},
    {"nebula_horizon",     0.90f, 0.5f, -0.45f, 0.6f, 0.45f, 0.3f, 1.4f, 0.6f, -0.6f, 0.4f, 0.6f, -1.4f, 0.03f},
    {"nebula_nova",        0.80f, 0.7f, 0.55f, 0.7f, 0.00f, 0.6f, 1.2f, 1.0f, 1.2f, 0.4f, 0.8f, 1.8f, 0.00f},
    {"nebula_pillars",     0.50f, 0.4f, 0.12f, 1.0f, -0.06f, 0.7f, 2.0f, 0.7f, 0.5f, 0.2f, 1.2f, 2.0f, 0.08f},
    {"nebula_pulsar",      0.60f, 0.9f, 0.40f, 1.0f, 0.55f, 0.2f, 1.0f, 0.8f, 0.7f, 0.7f, 0.6f, -1.2f, 0.00f},
    {"nebula_ring",        0.90f, 0.6f, -0.20f, 1.4f, 0.35f, 0.3f, 2.0f, 0.5f, -0.4f, 0.5f, 0.5f, -1.6f, 0.05f},
    {"nebula_spiral",      0.45f, 0.7f, 0.25f, 0.7f, 0.50f, 0.4f, 1.6f, 0.7f, 0.5f, 0.6f, 0.7f, -1.3f, 0.04f},
    {"nebula_storm",       0.50f, 0.6f, 0.20f, 1.0f, -0.20f, 1.8f, 1.2f, 1.6f, 0.7f, 0.8f, 1.6f, 1.6f, 0.15f},
    {"nebula_veil",        0.60f, 0.5f, 0.08f, 1.0f, 0.03f, 1.5f, 3.0f, 0.6f, 0.4f, 0.2f, 1.2f, 3.0f, 0.06f},
    {"nebula_web",         0.50f, 0.9f, 0.45f, 1.8f, -0.12f, 0.5f, 0.9f, 0.8f, 0.7f, 0.5f, 1.0f, -1.2f, 0.10f},
    {"hollow_bone",        0.80f, 0.4f, 0.35f, 1.2f, 0.08f, 0.9f, 1.8f, 0.6f, 0.7f, 0.3f, 0.7f, -1.2f, 0.08f},
    {"hollow_cave",        0.60f, 0.6f, 0.60f, 1.7f, 0.00f, 0.5f, 1.4f, 0.8f, 0.9f, 0.4f, 0.8f, 1.5f, 0.08f},
    {"hollow_coral",       0.55f, 0.8f, 0.15f, 1.0f, 0.06f, 1.1f, 1.4f, 1.0f, 0.5f, 0.3f, 1.2f, 2.2f, 0.10f},
    {"hollow_hive",        0.55f, 0.7f, 0.55f, 1.0f, 0.26f, 0.1f, 1.0f, 0.6f, 0.9f, 0.5f, 0.5f, -1.0f, 0.00f},
    {"hollow_neuron",      0.70f, 0.8f, 0.30f, 0.6f, 0.10f, 0.8f, 0.7f, 1.4f, 0.6f, 0.4f, 1.8f, 1.8f, 0.12f},
    {"hollow_ribs",        0.40f, 1.2f, 0.50f, 1.4f, 0.12f, 0.6f, 1.6f, 1.0f, 0.8f, 0.4f, 0.8f, -1.0f, 0.10f},
    {"hollow_roots",       0.45f, 0.5f, 0.20f, 1.3f, -0.10f, 0.8f, 1.0f, 0.8f, 0.5f, 0.4f, 1.0f, -2.0f, 0.08f},
    {"hollow_shell",       0.50f, 0.6f, -0.30f, 0.7f, -0.40f, 0.3f, 1.8f, 0.6f, -0.5f, 0.6f, 0.6f, -1.3f, 0.04f},
    {"hollow_sinew",       0.70f, 0.6f, 0.15f, 1.0f, 0.30f, 1.0f, 1.6f, 1.0f, 0.5f, 0.9f, 0.7f, -1.4f, 0.06f},
    {"hollow_throat",      0.50f, 0.8f, 0.85f, 1.8f, 0.20f, 0.5f, 1.4f, 1.0f, 1.0f, 0.5f, 0.8f, -0.8f, 0.08f},
    {"neon_chrome_sea",    0.80f, 0.5f, 0.10f, 1.0f, 0.00f, 1.8f, 2.4f, 0.8f, 0.5f, 0.2f, 1.2f, 2.5f, 0.06f},
    {"neon_city",          0.55f, 0.7f, 0.75f, 1.6f, 0.00f, 0.1f, 1.0f, 0.6f, 0.9f, 0.5f, 0.4f, 1.5f, 0.06f},
    {"outrun_drive",       0.55f, 0.6f, 0.90f, 1.8f, 0.00f, 0.2f, 1.6f, 0.6f, 1.0f, 0.4f, 0.5f, 1.4f, 0.05f},
    {"fold_lace",           0.40f, 0.4f, 0.35f, 0.7f, -0.10f, 0.3f, 1.4f, 0.6f, 0.8f, 0.4f, 0.5f, 1.5f, 0.03f},
    {"fold_nerve",          0.38f, 0.4f, 0.35f, 0.7f, -0.10f, 0.3f, 1.4f, 0.6f, 0.8f, 0.4f, 0.5f, 1.4f, 0.03f},
    {"fold_onion",          0.36f, 0.35f, 0.35f, 0.6f, -0.10f, 0.3f, 1.3f, 0.6f, 0.8f, 0.4f, 0.5f, 1.3f, 0.03f},
    {"fold_quartz",         0.34f, 0.3f, 0.30f, 0.6f, -0.08f, 0.3f, 1.2f, 0.6f, 0.8f, 0.4f, 0.5f, 1.3f, 0.03f},
    {"fold_scaffold",       0.45f, 0.8f, 0.60f, 0.7f, 0.20f, 0.2f, 1.4f, 0.8f, 0.8f, 0.5f, 1.1f, 1.8f, 0.06f},
    {"fold_spire",          0.60f, 0.8f, 0.50f, 1.4f, 0.00f, 0.2f, 1.4f, 1.0f, 0.8f, 0.3f, 0.6f, 1.5f, 0.10f},
    {"fold_strata",         0.42f, 0.5f, 0.45f, 1.4f, 0.10f, 0.25f, 1.2f, 0.7f, 0.8f, 0.4f, 0.5f, -1.0f, 0.03f},
    {"fold_thorn",          0.50f, 0.7f, 0.50f, 0.7f, 0.30f, 0.2f, 1.8f, 0.8f, 0.8f, 0.5f, 0.8f, 1.8f, 0.10f},
    {"fold_twin",           0.38f, 0.4f, 0.32f, 1.3f, 0.08f, 0.3f, 1.3f, 0.6f, 0.8f, 0.4f, 0.6f, 1.4f, 0.05f},
    {"fold_vault",          0.65f, 0.7f, 0.40f, 1.7f, 0.30f, 0.4f, 1.0f, 0.8f, 0.8f, 0.4f, 0.6f, -1.2f, 0.06f},
    {"glass_orb",           0.45f, 0.5f, 0.40f, 1.0f, 0.30f, 0.5f, 2.2f, 0.8f, 0.8f, 0.4f, 0.6f, -1.0f, 0.06f},
    {"glass_pool",          0.60f, 0.8f, 0.40f, 1.0f, 0.10f, 0.9f, 1.8f, 1.0f, 0.8f, 0.4f, 0.8f, 1.8f, 0.03f},
    {"glass_prism",         0.50f, 0.4f, 0.30f, 1.0f, -0.10f, 0.9f, 1.4f, 0.6f, 0.8f, 0.4f, 1.1f, -1.0f, 0.06f},
    {"glass_lens",          0.55f, 0.4f, 0.30f, 1.7f, 0.20f, 0.7f, 1.8f, 0.6f, 0.8f, 0.5f, 1.1f, -1.2f, 0.06f},
    {"glass_drops",         0.65f, 0.7f, 0.50f, 1.7f, 0.10f, 0.5f, 2.2f, 1.0f, 0.8f, 0.4f, 0.6f, -1.0f, 0.03f},
    {"glass_bubbles",       0.50f, 0.7f, 0.30f, 0.7f, 0.00f, 0.9f, 1.0f, 0.6f, 0.8f, 0.3f, 1.1f, -1.0f, 0.10f},
    {"glass_marble",        0.45f, 0.6f, -0.25f, 0.7f, -0.20f, 0.5f, 2.2f, 0.6f, -0.5f, 0.5f, 0.8f, 1.5f, 0.10f},
    {"glass_caustic",       0.55f, 0.7f, 0.20f, 0.7f, 0.10f, 0.7f, 2.2f, 0.8f, 0.8f, 0.4f, 0.6f, -1.0f, 0.03f},
    {"glass_cubes",         0.55f, 0.6f, 0.50f, 1.0f, 0.20f, 0.5f, 1.4f, 1.0f, 0.8f, 0.4f, 0.6f, -1.2f, 0.10f},
    {"glass_gem",           0.55f, 0.4f, 0.60f, 1.4f, 0.20f, 0.7f, 1.4f, 0.8f, 0.8f, 0.3f, 1.1f, 1.5f, 0.10f},
    {"glass_ice",           0.50f, 0.8f, 0.30f, 1.0f, 0.10f, 0.9f, 1.4f, 0.6f, 0.8f, 0.5f, 0.8f, 1.5f, 0.10f},
    {"glass_knot",          0.45f, 0.4f, 0.40f, 1.7f, 0.00f, 0.5f, 1.8f, 0.8f, 0.8f, 0.5f, 0.8f, 1.5f, 0.03f},
    {"flame_veil",          0.50f, 0.4f, 0.30f, 1.7f, -0.10f, 1.2f, 1.4f, 0.8f, 0.8f, 0.5f, 1.1f, -1.2f, 0.06f},
    {"flame_spiral",        0.55f, 0.4f, 0.60f, 0.7f, 0.10f, 1.4f, 1.4f, 0.8f, 0.8f, 0.3f, 0.8f, 1.5f, 0.03f},
    {"flame_orb",           0.60f, 0.7f, 0.50f, 0.7f, 0.30f, 1.0f, 1.4f, 0.6f, 0.8f, 0.3f, 0.6f, 1.8f, 0.10f},
    {"flame_star",          0.36f, 0.5f, 0.40f, 1.0f, 0.12f, 0.25f, 1.3f, 0.6f, 0.8f, 0.3f, 0.4f, 1.4f, 0.00f},
    {"flame_lotus",         0.45f, 0.8f, 0.60f, 1.0f, 0.10f, 1.0f, 1.4f, 0.6f, 0.8f, 0.4f, 0.6f, 1.5f, 0.10f},
    {"flame_helix",         0.36f, 0.5f, 0.35f, 1.2f, 0.10f, 0.35f, 1.4f, 0.6f, 0.8f, 0.3f, 0.5f, 1.5f, 0.03f},
    {"flame_knot",          0.36f, 0.4f, 0.40f, 1.0f, 0.10f, 0.25f, 1.2f, 0.6f, 0.8f, 0.3f, 0.4f, 1.4f, 0.00f},
    {"flame_web",           0.50f, 0.5f, 0.50f, 0.7f, 0.20f, 1.0f, 1.8f, 1.0f, 0.8f, 0.5f, 1.1f, 1.8f, 0.03f},
    {"flame_aurora",        0.40f, 0.3f, 0.30f, 1.0f, 0.00f, 0.35f, 1.4f, 0.6f, 0.8f, 0.3f, 0.5f, 1.5f, 0.02f},
    {"flame_nova",          0.60f, 0.6f, -0.25f, 1.0f, 0.30f, 1.2f, 2.2f, 1.0f, -0.5f, 0.5f, 0.8f, -1.0f, 0.10f},
    {"foam_fall",           0.65f, 0.6f, -0.25f, 1.0f, 0.10f, 0.7f, 2.2f, 0.6f, -0.5f, 0.4f, 0.8f, 1.5f, 0.03f},
    {"foam_neon",           0.50f, 0.7f, 0.20f, 1.0f, 0.30f, 0.9f, 1.0f, 0.6f, 0.8f, 0.5f, 1.1f, 1.5f, 0.03f},
    {"foam_soap",           0.55f, 0.5f, 0.50f, 1.0f, 0.30f, 0.7f, 2.2f, 0.8f, 0.8f, 0.3f, 1.1f, -1.0f, 0.03f},
    {"foam_chrome",         0.60f, 0.8f, 0.50f, 1.4f, 0.10f, 0.7f, 1.8f, 0.8f, 0.8f, 0.3f, 1.1f, 1.5f, 0.03f},
    {"foam_ember",          0.55f, 0.8f, 0.50f, 1.7f, 0.30f, 0.7f, 2.2f, 0.8f, 0.8f, 0.5f, 1.1f, 1.5f, 0.10f},
    {"foam_ice",            0.45f, 0.4f, 0.30f, 0.7f, -0.20f, 0.9f, 1.8f, 0.6f, 0.8f, 0.3f, 0.8f, -1.0f, 0.06f},
    {"foam_orb",            0.55f, 0.7f, 0.30f, 1.7f, 0.30f, 0.9f, 1.0f, 0.8f, 0.8f, 0.3f, 1.1f, -1.0f, 0.06f},
    {"foam_kaleido",        0.45f, 0.6f, 0.20f, 0.7f, 0.00f, 0.7f, 1.4f, 0.6f, 0.8f, 0.4f, 0.6f, 1.8f, 0.03f},
    {"foam_ink",            0.55f, 0.8f, 0.50f, 1.4f, 0.20f, 0.7f, 1.0f, 1.0f, 0.8f, 0.5f, 0.6f, -1.2f, 0.03f},
    {"foam_coral",          0.55f, 0.4f, 0.30f, 1.0f, 0.00f, 1.1f, 1.8f, 1.0f, 0.8f, 0.3f, 0.8f, 1.8f, 0.10f},
    {"foam_ghost",          0.50f, 0.6f, 0.40f, 0.7f, 0.00f, 0.7f, 1.0f, 0.6f, 0.8f, 0.5f, 1.1f, -1.0f, 0.10f},
    {"foam_show",           0.60f, 0.5f, 0.50f, 0.7f, 0.30f, 1.1f, 2.2f, 1.0f, 0.8f, 0.4f, 1.1f, 1.8f, 0.10f},
    {"bulb_classic",         0.45f, 0.5f, 0.30f, 1.2f, 0.18f, 0.4f, 1.8f, 0.6f, 0.7f, 0.4f, 0.6f, -1.2f, 0.04f},
    {"bulb_julia",           0.55f, 0.5f, 0.22f, 1.3f, 0.25f, 0.8f, 1.6f, 0.6f, 0.8f, 0.5f, 0.9f, -1.3f, 0.04f},
    {"bulb_slice",           0.35f, 0.4f, 0.28f, 0.8f, 0.08f, 0.2f, 2.0f, 0.6f, 0.7f, 0.3f, 0.5f, 1.5f, 0.03f},
    {"bulb_lotus",           0.45f, 0.5f, 0.30f, 1.2f, 0.12f, 0.5f, 1.6f, 0.6f, 0.7f, 0.4f, 0.8f, 1.6f, 0.04f},
    {"bulb_ink", 0.38f, 0.5f, 0.26f, 1.4f, 0.12f, 0.28f, 1.2f, 0.6f, 0.8f, 0.3f, 0.6f, -1.0f, 0.03f},
    {"bulb_glow",           0.38f, 0.5f, 0.30f, 1.2f, 0.12f, 0.3f, 1.4f, 0.6f, 0.8f, 0.4f, 0.5f, 1.4f, 0.03f},
    {"bulb_cavern",         0.40f, 0.5f, 0.45f, 1.3f, 0.12f, 0.3f, 1.8f, 0.6f, 0.8f, 0.4f, 0.5f, -1.2f, 0.05f},
    {"bulb_shell",          0.42f, 0.4f, 0.45f, 1.0f, 0.18f, 0.25f, 1.8f, 0.6f, 0.9f, 0.4f, 0.5f, 1.5f, 0.02f},
    {"bulb_prism",           0.45f, 0.5f, -0.25f, 1.4f, 0.10f, 0.40f, 1.8f, 0.8f, -0.5f, 0.5f, 0.6f, -1.0f, 0.03f},
    {"bulb_contour",         0.35f, 0.6f, 0.30f, 1.4f, 0.16f, 0.30f, 2.2f, 0.8f, 0.8f, 0.3f, 0.6f, -1.0f, 0.03f},
    {"bulb_chrome",          0.45f, 0.4f, 0.30f, 1.4f, 0.12f, 0.20f, 1.4f, 0.6f, 0.8f, 0.3f, 0.6f, -1.0f, 0.03f},
    {"bulb_hybrid",          0.32f, 0.5f, 0.30f, 1.0f, 0.08f, 0.25f, 1.4f, 0.6f, 0.7f, 0.3f, 0.5f, -1.0f, 0.04f},
    {"chrys_bloom",         0.38f, 0.6f, 0.3f, 1.4f, -0.2f, 0.6f, 1.8f, 1.0f, 0.8f, 0.4f, 0.6f, -1.2f, 0.05f},
    {"chrys_phyllo",        0.30f, 0.5f, -0.25f, 0.7f, 0.25f, 0.2f, 2.2f, 1.0f, -0.5f, 0.5f, 0.6f, -1.0f, 0.05f},
    {"chrys_dahlia",        0.36f, 0.6f, 0.45f, 1.0f, -0.2f, 0.2f, 1.0f, 0.8f, 0.8f, 0.4f, 0.5f, 1.6f, 0.05f},
    {"chrys_lotus",         0.30f, 0.8f, 0.4f, 0.7f, 0.1f, 0.2f, 1.8f, 1.0f, 0.8f, 0.5f, 0.6f, -1.2f, 0.05f},
    {"chrys_meadow",         0.50f, 0.6f, 0.50f, 1.0f, 0.15f, 0.2f, 1.4f, 1.0f, 0.8f, 0.4f, 0.6f, 1.6f, 0.03f},
    {"chrys_corolla",        0.45f, 0.7f, 0.45f, 1.1f, 0.12f, 0.6f, 1.4f, 1.0f, 0.8f, 0.3f, 0.6f, 1.6f, 0.05f},
    {"chrys_glass",          0.40f, 0.5f, 0.45f, 1.2f, -0.18f, 0.2f, 1.8f, 1.0f, 0.8f, 0.3f, 0.6f, -1.4f, 0.04f},
    {"chrys_ink",            0.45f, 0.8f, 0.45f, 1.0f, -0.20f, 0.6f, 1.4f, 0.8f, 0.8f, 0.5f, 0.8f, 1.5f, 0.05f},
    {"chrys_neon",           0.40f, 0.4f, 0.30f, 1.4f, 0.10f, 0.35f, 1.4f, 0.6f, 0.8f, 0.3f, 0.6f, 1.5f, 0.03f},
    {"chrys_fall",           0.36f, 0.4f, 0.30f, 1.0f, 0.05f, 0.40f, 1.4f, 0.8f, 0.8f, 0.5f, 0.6f, -1.0f, 0.05f},
    {"chrys_kaleido",        0.34f, 0.6f, 0.35f, 1.0f, 0.06f, 0.30f, 1.4f, 0.6f, 0.7f, 0.3f, 0.6f, 1.5f, 0.03f},
    {"chrys_tunnel",         0.36f, 0.5f, 0.45f, 1.2f, 0.12f, 0.25f, 1.6f, 0.7f, 0.7f, 0.4f, 0.6f, -1.0f, 0.04f},
    {"arbor_grove",          0.45f, 0.4f, 0.50f, 0.7f, 0.30f, 0.7f, 1.4f, 0.8f, 0.8f, 0.3f, 1.1f, 1.5f, 0.03f},
    {"arbor_willow",         0.45f, 0.5f, 0.30f, 1.0f, 0.00f, 0.9f, 1.4f, 0.8f, 0.8f, 0.5f, 1.1f, 1.5f, 0.06f},
    {"arbor_coral",          0.50f, 0.4f, 0.40f, 1.0f, 0.00f, 0.2f, 1.0f, 0.8f, 0.8f, 0.4f, 0.8f, -1.0f, 0.06f},
    {"arbor_frost",          0.50f, 0.4f, -0.25f, 1.4f, 0.20f, 0.45f, 1.4f, 0.8f, -0.5f, 0.5f, 0.6f, -1.2f, 0.06f},
    {"arbor_bolt",          0.50f, 0.5f, 0.50f, 0.8f, 0.10f, 0.5f, 1.6f, 0.8f, 0.9f, 0.3f, 0.6f, -1.4f, 0.04f},
    {"arbor_roots",         0.45f, 0.4f, 0.45f, 0.8f, -0.15f, 0.4f, 1.8f, 0.7f, 0.8f, 0.4f, 0.8f, -1.2f, 0.06f},
    {"arbor_rosette",       0.42f, 0.4f, 0.40f, 1.2f, 0.20f, 0.6f, 2.0f, 0.6f, 0.8f, 0.3f, 0.6f, -1.2f, 0.03f},
    {"arbor_spire",         0.48f, 0.45f, 0.45f, 0.8f, 0.10f, 0.5f, 1.4f, 0.6f, 0.9f, 0.3f, 0.7f, -1.4f, 0.03f},
    {"arbor_synapse",       0.26f, 0.4f, 0.45f, 1.0f, 0.05f, 0.15f, 1.6f, 0.8f, 0.9f, 0.3f, 0.4f, 1.8f, 0.00f},
    {"arbor_bonsai",        0.40f, 0.4f, 0.20f, 1.2f, 0.12f, 0.45f, 2.0f, 0.8f, 0.7f, 0.5f, 0.6f, 1.8f, 0.05f},
    {"arbor_canopy",        0.30f, 0.3f, 0.40f, 1.0f, 0.04f, 0.30f, 2.2f, 0.8f, 0.8f, 0.3f, 0.5f, 1.6f, 0.02f},
    {"arbor_sakura",        0.32f, 0.3f, 0.35f, 1.2f, 0.10f, 0.45f, 2.0f, 0.8f, 0.8f, 0.4f, 0.5f, 1.6f, 0.03f},
    {"opal_bubbles",         0.32f, 0.5f, 0.30f, 1.4f, 0.05f, 0.4f, 1.0f, 0.6f, 0.8f, 0.4f, 0.7f, 1.6f, 0.08f},
    {"opal_nautilus",        0.40f, 0.6f, 0.30f, 1.0f, 0.22f, 0.4f, 1.0f, 0.8f, 0.8f, 0.4f, 0.8f, -1.2f, 0.05f},
    {"opal_melt",            0.38f, 0.7f, 0.42f, 1.2f, 0.12f, 0.6f, 1.6f, 0.8f, 0.9f, 0.4f, 0.8f, 1.6f, 0.05f},
    {"opal_domes",           0.42f, 0.6f, 0.45f, 1.5f, 0.08f, 0.3f, 1.4f, 0.7f, 0.9f, 0.4f, 0.5f, 1.5f, 0.05f},
    {"opal_pearls",          0.36f, 0.6f, 0.35f, 1.0f, 0.18f, 0.4f, 1.6f, 0.7f, 0.8f, 0.5f, 0.6f, 1.5f, 0.05f},
    {"opal_lava",            0.26f, 0.3f, 0.40f, 1.1f, 0.06f, 0.5f, 1.8f, 0.6f, 0.9f, 0.3f, 0.6f, 1.4f, 0.03f},
    {"opal_ribbon",          0.28f, 0.3f, 0.35f, 1.3f, 0.10f, 0.4f, 1.6f, 0.6f, 0.8f, 0.4f, 0.6f, -1.2f, 0.03f},
    {"opal_cells",           0.24f, 0.3f, -0.35f, 1.0f, 0.10f, 0.5f, 1.8f, 0.6f, -0.7f, 0.3f, 0.6f, -1.4f, 0.03f},
    {"opal_rings",           0.24f, 0.3f, 0.45f, 1.0f, 0.12f, 0.3f, 1.4f, 0.6f, 0.8f, 0.4f, 0.5f, -1.2f, 0.05f},
    {"opal_drop",            0.24f, 0.3f, 0.30f, 1.2f, -0.08f, 0.5f, 2.0f, 0.6f, 0.7f, 0.3f, 0.6f, 1.6f, 0.02f},
    {"lucid_bulge",        0.40f, 0.7f, 0.40f, 1.3f, 0.14f, 0.4f, 1.6f, 0.8f, 0.8f, 0.5f, 0.6f, -1.3f, 0.04f},
    {"lucid_disc",         0.45f, 0.6f, 0.45f, 1.1f, -0.16f, 0.2f, 1.6f, 0.6f, 0.8f, 0.5f, 0.4f, 1.5f, 0.03f},
    {"lucid_hive",         0.42f, 0.8f, 0.55f, 1.4f, 0.10f, 0.2f, 1.4f, 0.6f, 0.8f, 0.4f, 0.5f, 1.4f, 0.04f},
    {"lucid_ink",          0.44f, 0.5f, 0.50f, 1.2f, 0.14f, 0.35f, 1.2f, 0.7f, 0.8f, 0.5f, 0.4f, 1.4f, 0.04f},
    {"lucid_lattice",      0.42f, 0.7f, 0.55f, 1.4f, 0.10f, 0.25f, 1.4f, 0.7f, 0.8f, 0.4f, 0.5f, 1.4f, 0.03f},
    {"lucid_mandala",      0.45f, 0.6f, 0.45f, 0.9f, 0.18f, 0.15f, 1.2f, 0.6f, 0.7f, 0.5f, 0.4f, 1.5f, 0.02f},
    {"lucid_mirror",       0.38f, 0.7f, 0.50f, 1.2f, 0.15f, 0.20f, 1.4f, 0.7f, 0.8f, 0.5f, 0.5f, -1.2f, 0.03f},
    {"lucid_petal",        0.40f, 0.7f, 0.50f, 1.2f, -0.16f, 0.25f, 1.4f, 0.7f, 0.8f, 0.5f, 0.5f, -1.3f, 0.03f},
    {"lucid_spiral",        0.42f, 0.7f, 0.40f, 1.1f, -0.14f, 0.25f, 1.6f, 0.7f, 0.8f, 0.4f, 0.6f, -1.2f, 0.03f},
    {"lucid_tunnel",        0.42f, 0.6f, 0.45f, 1.3f, 0.16f, 0.35f, 1.6f, 0.8f, 0.8f, 0.5f, 0.6f, 1.6f, 0.04f},
    {"lucid_vortex", 0.40f, 0.6f, 0.35f, 1.2f, 0.18f, 0.55f, 1.4f, 0.8f, 0.8f, 0.6f, 0.5f, 1.8f, 0.05f},
    {"lucid_weave", 0.38f, 0.6f, 0.45f, 1.2f, 0.12f, 0.25f, 1.6f, 0.8f, 0.8f, 0.5f, 0.6f, 1.5f, 0.04f},
    {"truchet_arcs",         0.38f, 0.4f, 0.35f, 1.3f, 0.10f, 0.2f, 1.6f, 0.6f, 0.7f, 0.4f, 0.4f, -1.2f, 0.03f},
    {"truchet_flow",         0.36f, 0.4f, 0.30f, 1.3f, -0.10f, 0.2f, 1.6f, 0.6f, 0.7f, 0.4f, 0.4f, -1.2f, 0.03f},
    {"truchet_hex",          0.40f, 0.4f, 0.30f, 1.4f, 0.12f, 0.2f, 1.6f, 0.6f, 0.7f, 0.4f, 0.4f, 1.5f, 0.03f},
    {"truchet_knot",         0.40f, 0.5f, -0.25f, 1.2f, -0.14f, 0.3f, 1.6f, 0.6f, -0.5f, 0.4f, 0.5f, -1.4f, 0.04f},
    {"truchet_maze",         0.34f, 0.7f, 0.45f, 1.3f, 0.06f, 0.3f, 1.4f, 0.7f, 0.8f, 0.4f, 0.6f, 1.6f, 0.05f},
    {"truchet_neon",         0.28f, 0.5f, 0.60f, 1.2f, 0.12f, 0.2f, 1.6f, 0.6f, 0.6f, 0.5f, 0.5f, 1.4f, 0.03f},
    {"truchet_quad",         0.26f, 0.6f, 0.40f, 1.4f, -0.14f, 0.3f, 1.3f, 0.6f, 0.8f, 0.4f, 0.5f, -1.4f, 0.04f},
    {"truchet_relief",       0.34f, 0.6f, 0.50f, 1.3f, 0.10f, 0.2f, 1.5f, 0.6f, 0.7f, 0.5f, 0.5f, 1.8f, 0.03f},
    {"truchet_tri",        0.33f, 0.7f, 0.30f, 1.0f, 0.06f, 0.4f, 1.4f, 0.7f, 0.6f, 0.4f, 0.7f, 1.6f, 0.05f},
    {"truchet_tubes",      0.30f, 0.5f, 0.35f, 1.0f, -0.10f, 0.3f, 1.4f, 0.7f, 0.6f, 0.4f, 0.7f, 1.6f, 0.05f},
    {"truchet_tunnel",     0.30f, 0.6f, 0.30f, 1.0f, 0.10f, 0.35f, 1.4f, 0.7f, 0.6f, 0.4f, 0.7f, 1.6f, 0.05f},
    {"truchet_weave",      0.30f, 0.7f, -0.20f, 1.0f, -0.08f, 0.35f, 1.4f, 0.7f, -0.4f, 0.4f, 0.7f, 1.6f, 0.05f},
    {"prism_arcade",       0.38f, 0.4f, 0.35f, 1.4f, 0.10f, 0.3f, 1.8f, 0.6f, 0.8f, 0.4f, 0.6f, 1.4f, 0.04f},
    {"prism_braid",         0.30f, 0.4f, 0.45f, 1.5f, -0.12f, 0.25f, 1.8f, 0.6f, 0.8f, 0.4f, 0.6f, 1.5f, 0.05f},
    {"prism_crown",         0.42f, 0.5f, 0.40f, 1.2f, 0.12f, 0.30f, 1.8f, 0.6f, 0.8f, 0.4f, 0.6f, 1.6f, 0.03f},
    {"prism_facet",         0.30f, 0.5f, 0.40f, 1.2f, 0.12f, 0.30f, 1.8f, 0.6f, 0.8f, 0.4f, 0.6f, 1.6f, 0.03f},
    {"prism_fan",           0.40f, 0.8f, -0.24f, 1.3f, 0.10f, 0.25f, 1.6f, 0.7f, -0.6f, 0.4f, 0.5f, -1.2f, 0.03f},
    {"prism_jewel",         0.42f, 0.9f, 0.36f, 1.3f, -0.12f, 0.30f, 1.6f, 0.7f, 0.8f, 0.4f, 0.5f, -1.2f, 0.03f},
    {"prism_mercury",       0.32f, 0.4f, 0.28f, 1.3f, 0.06f, 0.25f, 1.4f, 0.6f, 0.6f, 0.3f, 0.5f, 1.2f, 0.03f},
    {"prism_nest",          0.05f, 0.5f, 0.10f, 1.2f, -0.04f, 0.08f, 1.8f, 0.6f, 0.4f, 0.2f, 0.2f, -1.0f, 0.02f},
    {"prism_portal",       0.34f, 0.6f, 0.55f, 1.5f, 0.16f, 0.15f, 1.6f, 0.7f, 0.8f, 0.4f, 0.4f, 1.6f, 0.03f},
    {"prism_rain",         0.45f, 0.5f, -0.30f, 1.2f, 0.06f, 0.25f, 2.0f, 0.7f, -0.6f, 0.3f, 0.5f, -1.4f, 0.03f},
    {"prism_rosette",      0.36f, 0.5f, 0.45f, 1.0f, -0.14f, 0.12f, 1.4f, 0.6f, 0.9f, 0.5f, 0.4f, 1.5f, 0.02f},
    {"dive_accordion",     0.34f, 0.4f, 0.50f, 1.5f, 0.10f, 0.25f, 1.8f, 0.7f, 0.9f, 0.4f, 0.5f, 1.5f, 0.05f},
    {"dive_cycle",         0.36f, 0.5f, 0.45f, 1.4f, 0.10f, 0.30f, 1.8f, 0.7f, 0.8f, 0.4f, 0.6f, 1.6f, 0.05f},
    {"dive_gyro",          0.30f, 0.4f, 0.55f, 1.2f, 0.18f, 0.15f, 1.6f, 0.7f, 0.8f, 0.5f, 0.4f, -0.8f, 0.03f},
    {"dive_helix",         0.32f, 0.6f, -0.30f, 1.4f, 0.10f, 0.3f, 1.8f, 0.8f, -0.5f, 0.4f, 0.5f, -1.4f, 0.05f},
    {"dive_jewel",         0.26f, 0.4f, 0.45f, 1.7f, -0.05f, 0.15f, 2.4f, 0.6f, 0.8f, 0.3f, 0.3f, 1.6f, 0.03f},
    {"dive_lattice",       0.28f, 0.6f, 0.70f, 1.0f, 0.04f, 0.10f, 2.6f, 0.5f, 1.0f, 0.5f, 0.2f, -1.3f, 0.08f},
    {"dive_mandala",       0.34f, 0.8f, 0.45f, 1.0f, -0.16f, 0.12f, 2.0f, 0.7f, 0.7f, 0.6f, 0.4f, -1.5f, 0.0f},
    {"dive_mushroom",      0.42f, 0.5f, 0.45f, 1.5f, 0.05f, 0.5f, 1.8f, 0.7f, 0.8f, 0.3f, 0.7f, 1.8f, 0.08f},
    {"dive_neon",          0.40f, 0.5f, -0.36f, 1.5f, -0.05f, 0.35f, 1.9f, 0.8f, -0.6f, 0.4f, 0.6f, 1.6f, 0.06f},
    {"dive_orbit",         0.40f, 0.6f, 0.50f, 1.5f, 0.06f, 0.3f, 1.8f, 0.8f, 0.9f, 0.4f, 0.6f, 1.5f, 0.06f},
    {"dive_serpent",       0.38f, 0.5f, 0.55f, 1.5f, -0.05f, 0.4f, 1.8f, 0.9f, 0.9f, 0.4f, 0.6f, 1.6f, 0.06f},
    {"dive_show",          0.32f, 0.5f, 0.45f, 1.4f, 0.12f, 0.25f, 1.8f, 0.7f, 0.8f, 0.4f, 0.5f, 1.5f, 0.05f},
    {"fluor_whorl",        0.32f, 0.5f, 0.30f, 1.3f, 0.06f, 0.35f, 1.8f, 0.7f, 0.9f, 0.3f, 0.6f, 1.6f, 0.05f},
    {"fluor_lattice",      0.36f, 0.6f, 0.45f, 1.1f, 0.14f, 0.10f, 1.6f, 0.6f, 0.8f, 0.5f, 0.4f, 1.6f, 0.03f},
    {"fluor_coffer", 0.30f, 0.5f, 0.30f, 1.2f, 0.10f, 0.20f, 1.6f, 0.6f, 0.8f, 0.4f, 0.6f, 1.5f, 0.04f},
    {"fluor_column", 0.34f, 0.5f, 0.30f, 1.2f, 0.05f, 0.30f, 1.7f, 0.7f, 0.9f, 0.4f, 0.6f, 1.6f, 0.05f},
    {"fluor_orb", 0.24f, 0.7f, 0.40f, 1.3f, 0.14f, 0.15f, 1.6f, 0.7f, 0.8f, 0.5f, 0.4f, -1.2f, 0.04f},
    {"fluor_coil",         0.30f, 0.45f, 0.45f, 1.4f, 0.14f, 0.3f, 1.4f, 0.6f, 0.8f, 0.4f, 0.4f, 1.3f, 0.04f},
    {"fluor_weave", 0.24f, 0.7f, 0.35f, 1.0f, -0.10f, 0.12f, 1.6f, 0.8f, 0.6f, 0.3f, 0.5f, 1.2f, 0.02f},
    {"fluor_scales",        0.36f, 0.4f, 0.35f, 1.1f, 0.12f, 0.3f, 1.6f, 0.6f, 0.8f, 0.3f, 0.5f, 1.5f, 0.03f},
    {"fluor_filigree", 0.32f, 0.5f, 0.35f, 1.3f, 0.10f, 0.25f, 1.8f, 0.7f, 0.7f, 0.4f, 0.5f, -1.2f, 0.04f},
    {"fluor_honeycomb", 0.32f, 0.5f, 0.35f, 1.2f, 0.08f, 0.15f, 1.6f, 0.6f, 0.8f, 0.4f, 0.6f, 1.6f, 0.04f},
    {"loom_braid",          0.24f, 0.5f, 0.38f, 1.3f, 0.12f, 0.20f, 1.6f, 0.7f, 0.8f, 0.4f, 0.4f, 1.1f, 0.04f},
    {"loom_net",            0.24f, 0.4f, 0.22f, 1.2f, 0.06f, 0.30f, 2.0f, 0.6f, 0.6f, 0.3f, 0.4f, 1.8f, 0.05f},
    {"loom_cloth",          0.26f, 0.4f, 0.30f, 1.5f, 0.05f, 0.35f, 2.2f, 0.6f, 0.7f, 0.3f, 0.4f, 1.6f, 0.06f},
    {"loom_cocoon",         0.22f, 0.4f, 0.28f, 1.3f, 0.08f, 0.10f, 1.6f, 0.5f, 0.6f, 0.3f, 0.3f, 1.4f, 0.04f},
    {"loom_spokes", 0.20f, 0.8f, -0.45f, 1.3f, 0.22f, 0.25f, 1.6f, 0.7f, -0.8f, 0.5f, 0.5f, -1.4f, 0.05f},
    {"loom_rope", 0.30f, 0.6f, 0.40f, 1.4f, 0.30f, 0.30f, 1.8f, 0.7f, 0.9f, 0.5f, 0.6f, 1.6f, 0.05f},
    {"loom_curtain", 0.28f, 0.5f, 0.35f, 1.2f, 0.06f, 0.45f, 2.0f, 0.6f, 0.8f, 0.3f, 0.6f, 1.6f, 0.04f},
    {"loom_basket",        0.28f, 0.35f, 0.30f, 1.2f, 0.12f, 0.2f, 1.6f, 0.6f, 0.7f, 0.4f, 0.4f, -1.0f, 0.04f},
    {"loom_sail",          0.32f, 0.3f, 0.35f, 1.3f, 0.06f, 0.5f, 2.2f, 0.8f, 0.7f, 0.3f, 0.5f, 1.4f, 0.05f},
    {"loom_spool",         0.24f, 0.32f, 0.40f, 1.2f, -0.10f, 0.35f, 1.8f, 0.7f, 0.6f, 0.4f, 0.5f, 1.2f, 0.05f},
    {"shard_splinter", 0.34f, 0.5f, 0.42f, 1.3f, 0.10f, 0.2f, 1.6f, 0.7f, 0.8f, 0.4f, 0.5f, 1.5f, 0.04f},
    {"shard_burst", 0.40f, 0.5f, 0.55f, 1.2f, 0.16f, 0.12f, 1.3f, 0.6f, 0.9f, 0.4f, 0.5f, 1.7f, 0.03f},
    {"shard_panes", 0.30f, 0.6f, 0.30f, 1.2f, 0.08f, 0.10f, 1.5f, 0.6f, 0.7f, 0.5f, 0.6f, 1.6f, 0.03f},
    {"shard_spires", 0.36f, 0.5f, 0.50f, 1.3f, 0.05f, 0.25f, 1.7f, 0.8f, 0.9f, 0.5f, 0.3f, 1.6f, 0.05f},
    {"shard_wall",         0.27f, 0.6f, 0.35f, 1.4f, 0.06f, 0.20f, 1.4f, 0.6f, 0.9f, 0.3f, 0.5f, 1.6f, 0.05f},
    {"shard_stair", 0.34f, 0.35f, 0.25f, 1.2f, 0.10f, 0.12f, 1.4f, 0.6f, 0.7f, 0.5f, 0.4f, -1.4f, 0.04f},
    {"shard_needles", 0.36f, 0.8f, 0.30f, 1.5f, 0.12f, 0.10f, 2.0f, 0.6f, 0.8f, 0.4f, 0.6f, 1.6f, 0.04f},
    {"shard_tunnel",       0.30f, 0.6f, 0.45f, 1.5f, 0.14f, 0.15f, 1.6f, 0.7f, 0.8f, 0.5f, 0.4f, -1.2f, 0.03f},
    {"shard_rods",         0.30f, 0.5f, 0.35f, 1.3f, -0.10f, 0.20f, 1.8f, 0.7f, 0.9f, 0.4f, 0.4f, 1.6f, 0.04f},
    {"shard_ring",         0.28f, 0.6f, 0.40f, 1.4f, 0.20f, 0.10f, 1.6f, 0.7f, 0.7f, 0.6f, 0.3f, 1.5f, 0.02f},
    {"petal_rose",         0.34f, 0.5f, 0.45f, 1.3f, 0.10f, 0.35f, 1.8f, 0.7f, 0.8f, 0.4f, 0.5f, -1.2f, 0.04f},
    {"petal_gates",        0.32f, 0.5f, 0.55f, 1.5f, 0.12f, 0.20f, 2.0f, 0.6f, 0.9f, 0.4f, 0.4f, 1.6f, 0.03f},
    {"petal_bells", 0.36f, 0.5f, 0.50f, 1.3f, 0.08f, 0.30f, 1.8f, 0.7f, 0.8f, 0.4f, 0.5f, 1.4f, 0.03f},
    {"petal_drift", 0.32f, 0.5f, 0.45f, 1.4f, 0.12f, 0.25f, 1.9f, 0.6f, 0.9f, 0.4f, 0.4f, 1.1f, 0.03f},
    {"petal_buds",          0.40f, 0.4f, 0.35f, 1.2f, 0.14f, 0.5f, 1.8f, 0.7f, 0.8f, 0.3f, 0.6f, 1.5f, 0.03f},
    {"petal_garland",       0.42f, 0.3f, 0.30f, 1.0f, 0.10f, 0.4f, 1.6f, 0.6f, 0.8f, 0.3f, 0.5f, 1.4f, 0.03f},
    {"petal_scales",        0.38f, 0.3f, 0.45f, 1.2f, 0.08f, 0.4f, 1.6f, 0.6f, 0.8f, 0.3f, 0.5f, 1.6f, 0.02f},
    {"petal_fern",         0.32f, 0.5f, 0.35f, 1.3f, 0.14f, 0.35f, 1.8f, 0.7f, 0.7f, 0.4f, 0.6f, -1.2f, 0.05f},
    {"petal_seed", 0.32f, 0.5f, 0.35f, 1.3f, 0.12f, 0.25f, 1.8f, 0.7f, 0.7f, 0.4f, 0.5f, -1.2f, 0.04f},
    {"petal_stair", 0.30f, 0.7f, 0.35f, 1.2f, 0.18f, 0.18f, 1.2f, 0.6f, 0.7f, 0.5f, 0.5f, 1.4f, 0.05f},
    {"bead_vortex", 0.38f, 0.73f, 0.40f, 1.36f, -0.14f, 0.15f, 1.79f, 0.60f, 0.89f, 0.45f, 0.50f, 1.60f, 0.05f},
    {"black_hole", 0.31f, 0.72f, 0.40f, 1.45f, 0.03f, 0.14f, 1.76f, 0.60f, 0.81f, 0.45f, 0.60f, -1.40f, 0.05f},
    {"blacklight_bloom", 0.36f, 0.74f, 0.35f, 1.49f, -0.03f, 0.19f, 1.45f, 0.60f, 0.81f, 0.45f, 0.61f, 1.40f, 0.05f},
    {"chroma_orb", 0.29f, 0.42f, 0.30f, 1.40f, 0.15f, 0.21f, 2.03f, 0.60f, 0.66f, 0.42f, 0.69f, -1.40f, 0.05f},
    {"chrome_nebula", 0.40f, 0.41f, 0.35f, 1.05f, -0.01f, 0.18f, 1.32f, 0.60f, 0.75f, 0.44f, 0.46f, -1.40f, 0.05f},
    {"crystal_canyon", 0.36f, 0.52f, 0.30f, 1.13f, -0.08f, 0.23f, 2.03f, 0.60f, 0.86f, 0.40f, 0.46f, 1.60f, 0.05f},
    {"curl_bloom", 0.28f, 0.53f, -0.25f, 1.27f, -0.03f, 0.21f, 1.49f, 0.60f, 0.80f, 0.40f, 0.46f, -1.40f, 0.05f},
    {"fractal_dive", 0.37f, 0.56f, 0.40f, 1.05f, 0.17f, 0.28f, 1.87f, 0.60f, 0.87f, 0.39f, 0.65f, 1.60f, 0.05f},
    {"fractal_temple", 0.34f, 0.59f, 0.40f, 1.46f, -0.09f, 0.24f, 1.65f, 0.60f, 0.82f, 0.49f, 0.41f, -1.40f, 0.05f},
    {"fractal_tunnel", 0.29f, 0.64f, 0.35f, 1.01f, 0.02f, 0.18f, 1.72f, 0.60f, 0.89f, 0.49f, 0.53f, 1.40f, 0.05f},
    {"glow_vortex", 0.31f, 0.59f, 0.40f, 1.20f, 0.09f, 0.21f, 1.83f, 0.60f, 0.74f, 0.37f, 0.45f, -1.40f, 0.05f},
    {"gyroid_cavern", 0.33f, 0.64f, 0.35f, 1.29f, 0.17f, 0.25f, 1.36f, 0.60f, 0.85f, 0.41f, 0.59f, 1.60f, 0.05f},
    {"hex_hive", 0.30f, 0.64f, -0.25f, 0.97f, 0.09f, 0.19f, 2.14f, 0.60f, 0.86f, 0.31f, 0.46f, 1.40f, 0.05f},
    {"hexgrid", 0.35f, 0.57f, -0.25f, 1.20f, 0.00f, 0.14f, 1.56f, 0.60f, 0.64f, 0.43f, 0.58f, 1.60f, 0.05f},
    {"jelly_abyss", 0.28f, 0.67f, 0.20f, 0.93f, 0.01f, 0.25f, 1.27f, 0.60f, 0.61f, 0.41f, 0.58f, 1.60f, 0.05f},
    {"julia", 0.30f, 0.65f, 0.35f, 1.44f, 0.14f, 0.20f, 1.89f, 0.60f, 0.84f, 0.33f, 0.68f, 1.40f, 0.05f},
    {"kaleido", 0.34f, 0.58f, -0.25f, 1.07f, 0.09f, 0.13f, 2.00f, 0.60f, 0.89f, 0.36f, 0.68f, 1.60f, 0.05f},
    {"kifs", 0.34f, 0.51f, 0.35f, 1.48f, -0.01f, 0.29f, 1.23f, 0.60f, 0.63f, 0.46f, 0.59f, -1.40f, 0.05f},
    {"lava", 0.37f, 0.70f, 0.35f, 1.12f, -0.13f, 0.30f, 1.97f, 0.60f, 0.88f, 0.44f, 0.50f, 1.60f, 0.05f},
    {"mandala_dome", 0.30f, 0.67f, 0.40f, 1.23f, 0.00f, 0.21f, 1.28f, 0.60f, 0.62f, 0.40f, 0.41f, -1.40f, 0.05f},
    {"mandel", 0.36f, 0.47f, 0.30f, 1.20f, 0.13f, 0.26f, 2.15f, 0.60f, 0.81f, 0.44f, 0.44f, -1.40f, 0.05f},
    {"mandelbox_cathedral", 0.30f, 0.53f, 0.30f, 1.24f, -0.15f, 0.26f, 1.59f, 0.60f, 0.83f, 0.47f, 0.56f, 1.60f, 0.05f},
    {"menger_core", 0.33f, 0.80f, -0.25f, 1.41f, -0.11f, 0.16f, 1.74f, 0.60f, 0.82f, 0.35f, 0.46f, 1.60f, 0.05f},
    {"merkaba_grid", 0.30f, 0.65f, 0.40f, 0.94f, -0.15f, 0.20f, 1.26f, 0.60f, 0.80f, 0.41f, 0.60f, -1.40f, 0.05f},
    {"metaballs", 0.28f, 0.62f, 0.40f, 1.04f, 0.04f, 0.29f, 1.49f, 0.60f, 0.74f, 0.44f, 0.66f, 1.60f, 0.05f},
    {"morphogen", 0.39f, 0.58f, 0.20f, 1.32f, -0.09f, 0.24f, 1.23f, 0.60f, 0.85f, 0.50f, 0.53f, -1.40f, 0.05f},
    {"nebula", 0.31f, 0.58f, 0.30f, 1.39f, 0.07f, 0.22f, 1.84f, 0.60f, 0.68f, 0.30f, 0.56f, -1.40f, 0.05f},
    {"nectar_flow", 0.37f, 0.80f, 0.35f, 1.37f, -0.12f, 0.23f, 1.23f, 0.60f, 0.71f, 0.32f, 0.68f, 1.60f, 0.05f},
    {"neon_tiles", 0.32f, 0.68f, 0.35f, 1.16f, 0.12f, 0.13f, 1.34f, 0.60f, 0.60f, 0.31f, 0.40f, 1.40f, 0.05f},
    {"noneuclid", 0.29f, 0.64f, 0.35f, 1.04f, -0.11f, 0.22f, 1.44f, 0.60f, 0.80f, 0.50f, 0.53f, -1.40f, 0.05f},
    {"orb_lattice", 0.36f, 0.59f, 0.35f, 1.05f, -0.05f, 0.13f, 1.96f, 0.60f, 0.63f, 0.34f, 0.43f, 1.60f, 0.05f},
    {"particle_tunnel", 0.34f, 0.45f, -0.25f, 1.14f, 0.01f, 0.28f, 1.97f, 0.60f, 0.76f, 0.46f, 0.46f, -1.40f, 0.05f},
    {"ribbon_storm", 0.39f, 0.46f, 0.40f, 1.42f, 0.13f, 0.18f, 1.45f, 0.60f, 0.64f, 0.37f, 0.66f, 1.40f, 0.05f},
    {"rod_tunnel", 0.31f, 0.71f, 0.30f, 0.95f, 0.06f, 0.26f, 2.13f, 0.60f, 0.63f, 0.38f, 0.44f, 1.60f, 0.05f},
    {"solar", 0.34f, 0.78f, -0.25f, 1.21f, 0.17f, 0.29f, 2.08f, 0.60f, 0.70f, 0.44f, 0.52f, 1.40f, 0.05f},
    {"spiral", 0.36f, 0.72f, 0.20f, 1.06f, -0.14f, 0.23f, 1.81f, 0.60f, 0.90f, 0.46f, 0.55f, -1.40f, 0.05f},
    {"spiral_eye", 0.37f, 0.79f, 0.20f, 1.49f, 0.07f, 0.14f, 1.55f, 0.60f, 0.65f, 0.45f, 0.68f, 1.60f, 0.05f},
    {"supershape", 0.40f, 0.49f, 0.30f, 1.42f, 0.09f, 0.20f, 1.31f, 0.60f, 0.78f, 0.39f, 0.64f, -1.40f, 0.05f},
    {"vanishing", 0.32f, 0.46f, 0.35f, 1.28f, 0.15f, 0.17f, 1.20f, 0.60f, 0.86f, 0.31f, 0.70f, 1.40f, 0.05f},
    {"voronoi", 0.32f, 0.40f, 0.20f, 1.13f, 0.06f, 0.14f, 2.04f, 0.60f, 0.71f, 0.47f, 0.44f, -1.40f, 0.05f},
};

/** The style's echo, or null for one with none of its own. */
inline const WorldEcho* find(std::string_view id) {
    for (const WorldEcho& e : kWorldEchoes) {
        if (id == e.id) return &e;
    }
    return nullptr;
}

/** A build speeds the stream by this much a bar, over its first kWindBars bars. */
inline constexpr float kWindPerBar = 0.25f;
inline constexpr float kWindBars = 4.0f;

/** How hard the song's part drives the echo's own motion: winding up through a build, thrown by the drop. */
inline float sectionPush(const WorldEcho& e, const GeodeSoundFrame& s) {
    const int state = static_cast<int>(std::lround(motion::detail::finiteOr(s.sectionState, 0.0f)));
    const float bars = std::max(motion::detail::finiteOr(s.sectionBars, 0.0f), 0.0f);
    if (state == GEODE_SECTION_BUILD) return 1.0f + kWindPerBar * std::min(bars, kWindBars);
    if (state == GEODE_SECTION_DROP) return e.drop;
    return 1.0f;
}

/**
 * How long the echo lingers in this part of the song, a share of the world's own hold: short in a verse, so the
 * world reads clearly, longer with each bar of a build and longest in the drop, where the world melts into it.
 */
inline float soak(const GeodeSoundFrame& s) {
    const int state = static_cast<int>(std::lround(motion::detail::finiteOr(s.sectionState, 0.0f)));
    const float bars = std::max(motion::detail::finiteOr(s.sectionBars, 0.0f), 0.0f);
    if (state == GEODE_SECTION_BUILD) return 0.5f + 0.125f * std::min(bars, kWindBars);
    if (state == GEODE_SECTION_DROP) return 1.1f;
    if (state == GEODE_SECTION_BREAKDOWN) return 0.8f;
    return 0.5f;
}

/**
 * The echo's motion per second at `time`, with the user's own Trail zoom and warp on top. Held to the silence
 * rule by sound::motionRate, scaled down whole under reduced motion.
 */
inline motion::Motion motionFor(const WorldEcho& e, const motion::TrailAsk& ask, const GeodeSoundFrame& s, float time,
                                bool reducedMotion) {
    const float calm = reducedMotion ? safety::kReducedMotionScale : 1.0f;
    const float rate = sound::motionRate(s);
    const float reach = sound::driveGain(s);
    const float push = sectionPush(e, s);
    auto swing = [](float att) { return std::clamp(motion::detail::finiteOr(att, 1.0f) - 1.0f, -1.0f, motion::kMaxSwing); };
    const motion::Motion user = motion::trailBase(ask);
    const float t = std::isfinite(time) ? time : 0.0f;

    motion::Motion m;
    const float zoom = (e.zoom * push + e.bass * swing(s.bassAtt) * reach) * calm + std::log2(user.zoom);
    m.zoom = std::exp2(std::clamp(zoom, -motion::kMaxZoomOutOctaves, motion::kMaxZoomInOctaves) * rate);
    m.zoomExp = e.zoomExp;
    m.rot = (e.rot * push + e.mid * swing(s.midAtt) * reach) * calm * rate;
    m.warp = std::max((e.warp * std::fabs(push) + e.treble * swing(s.trebleAtt) * reach) * calm + user.warp, 0.0f) * rate;
    m.warpScale = e.warpScale;
    m.warpSpeed = e.warpSpeed;
    m.cx = 0.5f + e.wander * std::sin(t * 0.37f);
    m.cy = 0.5f + e.wander * std::cos(t * 0.29f);
    return motion::sanitize(m);
}

/** The share of the echo's light kept over `dt`: Trail length stretches the world's own hold, 1x at its default. */
inline float keepFor(const WorldEcho& e, float trailLength, const GeodeSoundFrame& s, float dt) {
    namespace fb = endless::feedback;
    const float length = std::isfinite(trailLength) ? std::clamp(trailLength, 0.0f, 1.0f) : 0.5f;
    const float stretch = std::pow(fb::kLongTrail / fb::kShortTrail, length - 0.5f);
    return std::exp2(-fb::clampedDt(dt) / (e.hold * soak(s) * stretch));
}

/** The echo's hue turn over `dt`, radians, held to the silence rule. */
inline float hueFor(const WorldEcho& e, const GeodeSoundFrame& s, float dt) {
    return e.hue * sound::motionRate(s) * endless::feedback::clampedDt(dt);
}

}  // namespace geode::viz::liquid::echo
