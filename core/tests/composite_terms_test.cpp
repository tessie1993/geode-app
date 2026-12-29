// Host-side checks for core/viz/passes/CompositeTerms.hpp: the per-frame terms and stage flags composite_frag.glsl
// applies. Built and run by CI from the repository root.
//
// What is pinned: neutral params run no stage; each stage turns on just past the threshold the shader used to test
// per pixel and not at it; a texture's gate (grade::gateFor) leaves the stages its scene already applied off; a
// camera at rest runs only the mirror fold, a camera away from it runs the projection too; the rotation's cos and
// sin, the sway, and the frame's derived values; the screen effects' flags and rows, and the shader's names for them.
// What it cannot show: the pixels.
#include <cmath>
#include <cstdio>
#include <fstream>
#include <functional>
#include <sstream>
#include <string>

#include "viz/passes/CompositeDescriptor.hpp"

namespace composite = geode::viz::composite;
namespace grade = geode::viz::grade;
using geode::viz::TwistShape;
using geode::viz::twistShape;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

bool near(float a, float b, float eps = 1e-5f) { return std::fabs(a - b) <= eps; }

const grade::Gate kAll{true, true, true};
const grade::Gate kNone{false, false, false};
const grade::Gate kGeoOnly{true, false, false};

int flagsOf(const std::function<void(composite::Look&)>& set, const grade::Gate& gate = kAll, bool camera = false) {
    composite::Look look;
    set(look);
    return composite::textureTerms(look, gate, camera).flags;
}

int frameOf(const std::function<void(composite::Look&)>& set) {
    composite::Look look;
    set(look);
    return composite::frameTerms(look).frameFlags;
}

void neutral() {
    check(flagsOf([](composite::Look&) {}) == 0, "neutral params, every gate on: no stage");
    check(flagsOf([](composite::Look&) {}, kNone) == 0, "neutral params, no gate: no stage");
    check(frameOf([](composite::Look&) {}) == 0, "neutral params: no lens stage");
    const composite::TextureTerms t = composite::textureTerms(composite::Look{}, kAll, false);
    check(t.rotCos == 1.0f && t.rotSin == 0.0f, "no rotation: cos 1, sin 0");
}

void thresholds() {
    struct Case {
        const char* what;
        int flag;
        std::function<void(composite::Look&, bool)> set;
    };
    const Case cases[] = {
        {"rotation", composite::kRotate, [](composite::Look& l, bool on) { l.rotation = on ? 0.00011f : 0.0001f; }},
        {"zoom", composite::kZoom, [](composite::Look& l, bool on) { l.zoom = on ? 1.00011f : 1.00005f; }},
        {"mirror", composite::kMirror, [](composite::Look& l, bool on) { l.mirror = on; }},
        {"twist", composite::kTwist, [](composite::Look& l, bool on) { l.twist = on ? 0.0011f : 0.001f; }},
        {"warp", composite::kWarp, [](composite::Look& l, bool on) { l.warp = on ? 0.0011f : 0.001f; }},
        {"ripple", composite::kRipple, [](composite::Look& l, bool on) { l.ripple = on ? 0.0011f : 0.001f; }},
        {"births", composite::kBirths, [](composite::Look& l, bool on) { l.life = on ? 0.01f : 0.0f; }},
        {"drift", composite::kDrift, [](composite::Look& l, bool on) { l.driftX = on ? 0.0011f : 0.001f; }},
        {"tile", composite::kTile, [](composite::Look& l, bool on) { l.tile = on ? 1.02f : 1.01f; }},
        {"posterize", composite::kPosterize, [](composite::Look& l, bool on) { l.posterize = on ? 0.0011f : 0.001f; }},
        {"hue", composite::kHue, [](composite::Look& l, bool on) { l.hue = on ? 0.00011f : 0.0001f; }},
        {"saturation", composite::kSaturation, [](composite::Look& l, bool on) { l.saturation = on ? 1.00011f : 1.00005f; }},
        {"contrast", composite::kContrast, [](composite::Look& l, bool on) { l.contrast = on ? 1.00011f : 1.00005f; }},
        {"gamma", composite::kGamma, [](composite::Look& l, bool on) { l.gamma = on ? 1.00011f : 1.00005f; }},
        {"temperature", composite::kTemperature, [](composite::Look& l, bool on) { l.temperature = on ? 0.001f : 0.0f; }},
        {"solarize", composite::kSolarize, [](composite::Look& l, bool on) { l.solarize = on; }},
        {"brightness", composite::kBrightness, [](composite::Look& l, bool on) { l.brightness = on ? 1.001f : 1.0f; }},
        {"invert", composite::kInvert, [](composite::Look& l, bool on) { l.invert = on; }},
    };
    for (const Case& c : cases) {
        char what[96];
        const int on = flagsOf([&](composite::Look& l) { c.set(l, true); });
        std::snprintf(what, sizeof what, "%s: on just past its threshold", c.what);
        check((on & c.flag) != 0, what);
        const int off = flagsOf([&](composite::Look& l) { c.set(l, false); });
        std::snprintf(what, sizeof what, "%s: off at its threshold", c.what);
        check((off & c.flag) == 0, what);
        const int gated = flagsOf([&](composite::Look& l) { c.set(l, true); }, kNone);
        std::snprintf(what, sizeof what, "%s: off when the scene applied it", c.what);
        check((gated & c.flag) == 0, what);
    }
}

void gates() {
    const auto all = [](composite::Look& l) {
        l.zoom = 2.0f;
        l.rotation = 1.0f;
        l.saturation = 2.0f;
        l.hue = 0.5f;
        l.mirror = true;
        l.invert = true;
        l.warp = 1.0f;
        l.solarize = true;
        l.brightness = 2.0f;
    };
    const int geo = flagsOf(all, kGeoOnly);
    check((geo & composite::kWarp) != 0 && (geo & composite::kSolarize) != 0, "geometry gate: warp and solarize run");
    check((geo & (composite::kZoom | composite::kSaturation | composite::kHue | composite::kBrightness | composite::kMirror | composite::kInvert)) == 0,
          "geometry gate: grade, zoom, brightness, mirror and invert stay off");
    const int mirrorInvert = flagsOf(all, grade::Gate{false, true, false});
    check(mirrorInvert == (composite::kMirror | composite::kInvert), "mirror gate: only mirror and invert");
    const int grading = flagsOf(all, grade::Gate{false, false, true});
    check((grading & composite::kRotate) != 0 && (grading & composite::kZoom) != 0 && (grading & composite::kBrightness) != 0,
          "grade gate: rotation, zoom and brightness run");
    check((grading & composite::kWarp) == 0, "grade gate: warp stays off");
}

void camera() {
    check(flagsOf([](composite::Look&) {}, kNone, true) == composite::kCameraFold, "a camera at rest: only the fold");
    check(flagsOf([](composite::Look&) {}, kNone, false) == 0, "a scene that drew the camera: no camera stage");
    const auto moved = [](composite::Look& l) { l.camFlat[0] = 0.1f; };
    check(flagsOf(moved, kNone, true) == (composite::kCamera | composite::kCameraFold), "a panned camera: projection and fold");
    check(flagsOf([](composite::Look& l) { l.camFlat[2] = 1.5f; }, kNone, true) == (composite::kCamera | composite::kCameraFold),
          "a dollied camera runs the projection");
    check(flagsOf([](composite::Look& l) { l.camFlat[3] = 0.2f; }, kNone, true) == (composite::kCamera | composite::kCameraFold),
          "a rolled camera runs the projection");
    check(flagsOf([](composite::Look& l) { l.camTilt[1] = 0.2f; }, kNone, true) == (composite::kCamera | composite::kCameraFold),
          "a pitched camera runs the projection");
    check(flagsOf(moved, kNone, false) == 0, "a moved camera the scene drew itself: no camera stage");
}

void rotation() {
    composite::Look l;
    l.rotation = 0.5f;
    composite::TextureTerms t = composite::textureTerms(l, kAll, false);
    check(near(t.rotCos, std::cos(0.5f)) && near(t.rotSin, std::sin(0.5f)), "rotation: cos and sin of the angle");
    l.sway = 1.0f;
    l.time = 2.0f;
    const float angle = 0.5f + composite::swayAngle(1.0f, 2.0f);
    t = composite::textureTerms(l, kAll, false);
    check(near(t.rotCos, std::cos(angle)) && near(t.rotSin, std::sin(angle)), "sway joins the rotation by the plasma view's law");
    t = composite::textureTerms(l, kGeoOnly, false);
    check((t.flags & composite::kRotate) != 0 && near(t.rotCos, std::cos(composite::swayAngle(1.0f, 2.0f))),
          "geometry gate: the sway alone, not the rotation");
    t = composite::textureTerms(l, grade::Gate{false, false, true}, false);
    check(near(t.rotCos, std::cos(0.5f)), "grade gate: the rotation alone, not the sway");
}

void frame() {
    check((frameOf([](composite::Look& l) { l.flowStrength = 0.002f; }) & composite::kFlow) != 0, "flow past 0.001");
    check(frameOf([](composite::Look& l) { l.flowStrength = 0.001f; }) == 0, "flow at 0.001 is off");
    check((frameOf([](composite::Look& l) { l.fisheye = -0.5f; }) & composite::kFisheye) != 0, "a negative fisheye runs");
    check((frameOf([](composite::Look& l) { l.chroma = 0.5f; }) & composite::kChroma) != 0, "chroma");
    check((frameOf([](composite::Look& l) { l.scanlines = 0.5f; }) & composite::kScanlines) != 0, "scanlines");
    check((frameOf([](composite::Look& l) { l.grain = 0.5f; }) & composite::kGrain) != 0, "grain");
    check((frameOf([](composite::Look& l) { l.vignette = 0.5f; }) & composite::kVignette) != 0, "vignette");

    composite::Look l;
    l.twist = 0.5f;
    l.twistBend = 0.5f;
    l.warp = 0.5f;
    l.ripple = 0.5f;
    l.driftX = 10.0f;
    l.driftY = -10.0f;
    l.time = 10.0f;
    l.posterize = 1.0f;
    l.gamma = 2.0f;
    l.temperature = 1.0f;
    l.zoom = 4.0f;
    l.hue = 0.25f;
    l.chroma = 1.0f;
    l.fisheye = 1.0f;
    l.scanlines = 1.0f;
    l.grain = 1.0f;
    l.camFlat = {0.0f, 0.0f, 0.0f, 0.5f};
    l.camTilt = {0.3f, 0.4f};
    const composite::FrameTerms t = composite::frameTerms(l);
    check(t.geo[0] == 0.0f && near(t.geo[1], 1.0f) && near(t.geo[2], 0.25f) && near(t.geo[3], 0.075f), "geometry terms");
    check(near(t.geo2[0], 1.0f) && near(t.geo2[1], -1.0f) && near(t.geo2[3], 1.5f), "drift and twist exponent");
    check(near(t.shade[0], 3.0f) && near(t.shade[1], 0.5f) && near(t.shade[2], 0.12f) && near(t.shade[3], 0.25f), "shading terms");
    check(near(t.hueCS[0], std::cos(0.25f * 6.2831f)) && near(t.hueCS[1], std::sin(0.25f * 6.2831f)), "hue's cos and sin");
    check(near(t.lens[1], 0.6f) && near(t.lens[2], 0.03f) && near(t.lens[3], 0.35f) && near(t.lens2[0], 0.25f), "lens terms");
    check(near(t.lens2[2], 12.0f) && near(t.lens2[3], 30.0f), "the clock's multiples");
    check(near(t.camTiltCS[0], std::cos(0.3f)) && near(t.camTiltCS[3], std::sin(0.4f)), "camera tilt's cos and sin");
    check(near(t.camRoll[0], std::cos(0.5f)) && near(t.camRoll[1], std::sin(0.5f)) && near(t.camRoll[2], 20.0f),
          "camera roll's cos and sin, and the dolly's reciprocal floored at 0.05");
    // composite_frag.glsl mirrors the bits by value: the retired Kaleidoscope's bit 5 stays a gap.
    check(composite::kMirror == 1 << 4 && composite::kTwist == 1 << 6, "the stages either side of the retired Kaleidoscope keep their bits");
}

// The screen effect (Edge glow): a frame stage, on just past 0.001 and off at it, whatever the gates
// (no style shader draws them); their rows are what the shader reads.
void screenEffects() {
    check((frameOf([](composite::Look& l) { l.edgeGlow = 0.0011f; }) & composite::kEdgeGlow) != 0, "edge glow past 0.001");
    check(frameOf([](composite::Look& l) { l.edgeGlow = 0.001f; }) == 0, "edge glow at 0.001 is off");
    check(frameOf([](composite::Look& l) { l.edgeHue = 0.5f; }) == 0, "a detail alone runs no stage");
    check(flagsOf([](composite::Look& l) { l.edgeGlow = 1.0f; }) == 0, "no texture flag: they are the frame's");
    check(composite::kEdgeGlow > composite::kVignette, "appended after the lens flags");

    composite::Look l;
    l.edgeGlow = 0.5f;
    l.edgeHue = 0.25f;
    l.ratio = 0.45f;
    const composite::FrameTerms t = composite::frameTerms(l);
    // The taps sit a fixed share of the picture's height out, whatever the render scale: kEdgeReach of the height up
    // and down, the same distance across (kEdgeReach / ratio of the width).
    const auto& edge = t.screen[composite::kScreenEdge];
    check(near(edge[1], composite::kEdgeReach) && near(edge[0], composite::kEdgeReach / 0.45f) && near(edge[2], 0.5f),
          "edge: taps a share of the height out, round, its strength");
    check(composite::kEdgeReach > 0.0f && composite::kEdgeReach < 0.005f, "edge: a fine line");
    const auto& hue = t.screen[composite::kScreenEdgeHue];
    check(near(hue[0], std::cos(0.25f * grade::kTau)) && near(hue[1], std::sin(0.25f * grade::kTau)), "edge hue: cos and sin of the turn");

    l.edgeGlow = 3.0f;
    l.ratio = 0.0f;
    const composite::FrameTerms clamped = composite::frameTerms(l);
    check(clamped.screen[composite::kScreenEdge][2] == 1.0f, "the amount held to 0..1");
    check(std::isfinite(clamped.screen[composite::kScreenEdge][0]), "an unknown ratio still gives finite rows");
}

// Glow and the finishing controls: frame stages too.
void finishing() {
    check((frameOf([](composite::Look& l) { l.bloom = 0.0011f; }) == composite::kGlowLift), "glow with no blurred picture lifts in place");
    check((frameOf([](composite::Look& l) { l.bloom = 0.5f; l.glowReady = true; }) == composite::kGlow), "glow adds the blurred picture");
    check(frameOf([](composite::Look& l) { l.bloom = 0.001f; l.glowReady = true; }) == 0, "glow at 0.001 is off");
    check(frameOf([](composite::Look& l) { l.sharpen = 0.5f; }) == composite::kSharpen, "sharpen");
    check(frameOf([](composite::Look& l) { l.exposure = -0.5f; }) == composite::kTone, "exposure down runs the tone stage");
    check(frameOf([](composite::Look& l) { l.filmic = 0.5f; }) == composite::kTone, "filmic runs the tone stage");
    composite::Look l;
    l.exposure = -1.0f;
    l.filmic = 2.0f;
    l.ratio = 0.5f;
    const composite::FrameTerms t = composite::frameTerms(l);
    check(near(t.screen[composite::kScreenTone][0], 0.5f) && near(t.screen[composite::kScreenTone][1], 1.0f),
          "exposure is a gain in stops, filmic held to 0..1");
    check(near(t.screen[composite::kScreenSharp][0], composite::kSharpenReach / 0.5f), "sharpen's taps are square");
    composite::Source s;
    s.fx.sharpen = 1.0f;
    s.extraEffects = false;
    check(composite::describe(s).frame.frameFlags == 0, "extra effects off: no sharpen");
}

// The rows for a few looks, as text: core/tests/screen_terms.txt holds them, and glslcheck's own copy of screenTerms
// (tools/glslcheck/check.mjs) is held to that file, so the two cannot drift.
std::string screenTermsText() {
    struct Case {
        float edgeGlow, edgeHue, ratio, exposure, filmic, sharpen;
    };
    const Case cases[] = {{0.0f, 0.0f, 0.45f, 0.0f, 0.0f, 0.0f},
                          {0.5f, 0.25f, 0.45f, 0.5f, 0.5f, 0.5f},
                          {1.0f, 0.5f, 0.5625f, -1.0f, 1.0f, 1.0f},
                          {0.3f, 0.9f, 1.7778f, -0.25f, 0.0f, 0.3f}};
    std::string out = "screen|3\n";
    char line[512];
    for (const Case& c : cases) {
        composite::Look l;
        l.edgeGlow = c.edgeGlow;
        l.edgeHue = c.edgeHue;
        l.ratio = c.ratio;
        l.exposure = c.exposure;
        l.filmic = c.filmic;
        l.sharpen = c.sharpen;
        const composite::FrameTerms t = composite::frameTerms(l);
        std::snprintf(line, sizeof line, "in|%g|%g|%g|%g|%g|%g|flags|%d\n", c.edgeGlow, c.edgeHue, c.ratio, c.exposure, c.filmic, c.sharpen, t.frameFlags);
        out += line;
        for (const auto& row : t.screen) {
            std::snprintf(line, sizeof line, "row|%.6g|%.6g|%.6g|%.6g\n", row[0], row[1], row[2], row[3]);
            out += line;
        }
    }
    return out;
}

void theFixtureHoldsTheRows(const std::string& path) {
    std::ifstream in(path);
    std::stringstream text;
    text << in.rdbuf();
    check(in.good() || !text.str().empty(), "core/tests/screen_terms.txt is readable");
    check(text.str() == screenTermsText(), "screenTerms differs from core/tests/screen_terms.txt: after a deliberate change run "
                                           "composite_terms_test --write core/tests/screen_terms.txt");
}

// composite_frag.glsl names the flags and rows the terms are built for.
void theShaderAgrees() {
    std::ifstream in("app/src/main/assets/shaders/composite_frag.glsl");
    check(in.good(), "composite_frag.glsl not found: run from the repository root");
    std::stringstream text;
    text << in.rdbuf();
    const std::string glsl = text.str();
    const auto has = [&](const std::string& line) { return glsl.find(line) != std::string::npos; };
    check(has("const int kEdgeGlow = " + std::to_string(composite::kEdgeGlow) + ";"), "the shader's kEdgeGlow");
    check(has("const int kSharpen = " + std::to_string(composite::kSharpen) + ";") &&
              has("const int kTone = " + std::to_string(composite::kTone) + ";") &&
              has("const int kGlow = " + std::to_string(composite::kGlow) + ";") &&
              has("const int kGlowLift = " + std::to_string(composite::kGlowLift) + ";"),
          "the shader's finishing flags");
    check(has("uniform vec4 uPostScreen[" + std::to_string(composite::kScreenRows) + "];"), "the shader's uPostScreen rows");
    // A frame with no stage takes one fetch and leaves; geometry left out returns the uv. Both hold only while the
    // fold is the flag they ignore and the geometry mask names every stage geo() runs.
    check(has("const int kCameraFold = " + std::to_string(composite::kCameraFold) + ";") &&
              has("if ((fx & ~kCameraFold) == 0 && uFxFrame == 0) return texture(tex, uv).rgb;"),
          "a frame with no stage leaves postFx at once");
    const size_t g = glsl.find("vec2 geo(");
    const std::string geo = g == std::string::npos ? "" : glsl.substr(g, glsl.find("\n}\n", g) - g);
    const size_t m = glsl.find("const int kGeometry = ");
    const std::string mask = m == std::string::npos ? "" : glsl.substr(m, glsl.find(';', m) - m) + " ";
    check(geo.find("if ((fx & kGeometry) == 0) return uv;") != std::string::npos, "no geometry leaves geo at once");
    int stages = 0;
    for (size_t at = geo.find("on(fx, k"); at != std::string::npos; at = geo.find("on(fx, k", at + 1)) {
        const size_t name = at + 7;
        const std::string stage = geo.substr(name, geo.find(')', name) - name);
        // The fold alone is the identity, and the twist's bend runs only inside the twist.
        if (stage == "kCameraFold" || stage == "kTwistBend") continue;
        ++stages;
        check(mask.find(" " + stage + " ") != std::string::npos, "kGeometry names every stage geo() runs");
    }
    check(stages == 10, "geo()'s ten stages were read");
    check(has("if (on(uFxFrame, kEdgeGlow))"), "the stage behind its flag");
    check(glsl.find("alftone") == std::string::npos, "the retired print dots are gone from the shader");
    const size_t e = glsl.find("vec3 edgeGlow(");
    const std::string edge = e == std::string::npos ? "" : glsl.substr(e, glsl.find("\n}\n", e) - e);
    check(edge.find("hi / max(") == std::string::npos && edge.find("max(max(tl, tr), max(bl, br))") == std::string::npos,
          "edge glow: the brightest tap's own colour, never lifted to full value or mixed per channel");
}

void descriptor() {
    composite::Source s;
    composite::Descriptor d = composite::describe(s);
    check(d.a.flags == 0 && d.b.flags == 0 && d.l.flags == 0 && d.frame.frameFlags == 0, "a neutral frame describes no stage");
    check(d.tile == 1.0f && d.saturation == 1.0f && d.contrast == 1.0f && d.brightness == 1.0f, "and neutral grade values");

    s.cameraA = true;
    s.gateB = grade::Gate{true, true, true};
    s.fx.zoom = 2.0f;
    s.fx.brightness = 0.5f;
    s.fx.intensity = 2.0f;
    s.rotation = 0.5f;
    s.flowStrength = 0.5f;
    s.twistSeed = 7u;
    s.time = 3.0f;
    d = composite::describe(s);
    check(d.a.flags == composite::kCameraFold, "texture A: only the fold, its scene applied the rest");
    check((d.b.flags & (composite::kZoom | composite::kRotate)) == (composite::kZoom | composite::kRotate) && d.l.flags == 0,
          "texture B (graded) runs the zoom and rotation, the layer none");
    check(near(d.brightness, 1.0f), "brightness is the param times the intensity");
    check((d.frame.frameFlags & composite::kFlow) != 0 && near(d.frame.lens[0], 0.5f * 0.015f), "the flow strength reaches the lens terms");
    const TwistShape t = twistShape(7u, 3.0f);
    check(near(d.twistCentreX, t.x * 0.5f) && near(d.twistCentreY, t.y * 0.5f), "the twist centre is half the shaders' units");

    // The screen effects reach every texture through the frame's flags; Edge glow only with the extra effects on.
    composite::Source fx;
    fx.fx.edgeGlow = 0.6f;
    fx.fx.edgeHue = 0.5f;
    // The print dots are retired: a look still holding them draws nothing.
    fx.fx.halftone = 1.0f;
    fx.ratio = 2.0f;
    d = composite::describe(fx);
    check(d.frame.frameFlags == composite::kEdgeGlow, "Edge glow runs, and nothing for the retired dots");
    check(d.a.flags == 0 && d.b.flags == 0 && d.l.flags == 0, "and no texture stage, whatever the gates");
    check(near(d.frame.screen[composite::kScreenEdge][0], composite::kEdgeReach / 2.0f) && near(d.frame.screen[composite::kScreenEdge][2], 0.6f) &&
              near(d.frame.screen[composite::kScreenEdgeHue][0], -1.0f),
          "the params and the ratio reach the rows");
    fx.extraEffects = false;
    d = composite::describe(fx);
    check(d.frame.frameFlags == 0, "extra effects off: no edge glow (four fetches)");
}
}  // namespace

int main(int argc, char** argv) {
    if (argc == 3 && std::string(argv[1]) == "--write") {
        std::ofstream(argv[2], std::ios::binary) << screenTermsText();
        return 0;
    }
    neutral();
    thresholds();
    finishing();
    gates();
    camera();
    rotation();
    frame();
    screenEffects();
    theShaderAgrees();
    theFixtureHoldsTheRows(argc > 1 ? argv[1] : "core/tests/screen_terms.txt");
    descriptor();
    if (failures != 0) {
        std::printf("composite_terms_test: %d failed\n", failures);
        return 1;
    }
    std::printf("composite_terms_test: all passed\n");
    return 0;
}
