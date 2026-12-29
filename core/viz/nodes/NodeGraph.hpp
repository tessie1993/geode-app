#pragma once
#include <array>
#include <cstdint>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "viz/nodes/NodeTypes.hpp"

// A sound graph: small nodes that turn what the sound engine hears into moves of named controls, in the manner of a
// channel network (source or band -> envelope -> trigger -> lag -> maths -> curve -> out). docs/sound-nodes.md has the
// file format and what every setting means.
//
//   text --parse--> Document --compile--> Program --(NodeRunner)--> values, one step per analysis hop
//
// A Document is the file as written (an editor changes it and write()s it back); a Program is the checked, sorted, flat
// form that runs, and never changes. All of this allocates and belongs off the render thread; running a Program does not.
namespace geode::viz::nodes {

// What one graph may hold. A file past any of these is refused with a message.
inline constexpr size_t kMaxTextBytes = 64 * 1024;
inline constexpr int kMaxNodes = 64;
inline constexpr int kMaxOuts = 16;
inline constexpr int kMaxPoints = 16;    // on one curve
inline constexpr int kMaxHistories = 16;  // envelopes and filters, which remember the last second
inline constexpr size_t kMaxIdBytes = 32;
inline constexpr size_t kMaxNameBytes = 80;
inline constexpr const char* kFormatName = "geode-sound-nodes";
inline constexpr int kFormatVersion = 1;

// What went wrong, and at which node ("" for the file as a whole).
struct Error {
    std::string node;
    std::string message;
    std::string text() const { return node.empty() ? message : "node \"" + node + "\": " + message; }
};

struct Document {
    struct Setting {
        int place = 0;        // in the kind's settings
        double number = 0.0;  // a Choice's place, a Flag's 0 or 1
        std::string word;     // Sound and Target
        std::vector<std::pair<double, double>> points;
    };
    struct Node {
        std::string id;
        NodeType type = NodeType::Constant;
        std::vector<std::string> in;
        std::vector<Setting> settings;              // those the file gives, in the kind's order
        std::optional<std::array<double, 2>> pos;  // where an editor drew it; nothing that runs reads it
    };
    std::string name;
    std::vector<Node> nodes;
};

// Reads the text: its shape, words, numbers and ranges. Null and `error` filled in when anything is wrong.
std::optional<Document> parse(const std::string& text, Error& error);
// The document as text, one node a line; parse() reads it back to the same document.
std::string write(const Document& document);

// What an Out's target is, as the owner of the names knows it (viz/nodes/ParamTargets for the scene params).
struct Target {
    int slot = -1;
    float scale = 1.0f;     // how far one unit of the Out moves it
    bool light = false;     // changes the picture's light: the Out rises and falls no faster than the flash floors
    bool circular = false;  // wraps, as a hue does
};
using TargetLookup = std::optional<Target> (*)(std::string_view name);

struct Program {
    struct Op {
        NodeType type = NodeType::Constant;
        uint8_t inputs = 0;
        std::array<uint8_t, kMaxInputs> in{};  // each an earlier op
        std::array<float, kMaxSettings> set{};
        // Source: the float of GeodeSoundFrame it reads. Curve, Envelope and Filter: their place in curves or among the
        // histories.
        int at = 0;
        // Lag with overshoot: the oscillator (natural frequency, damping) up, then down. overshoot says it is one.
        std::array<float, 4> swing{};
        bool overshoot = false;
    };
    struct Curve {
        int count = 0;
        std::array<float, kMaxPoints> x{};
        std::array<float, kMaxPoints> y{};
    };
    struct Out {
        int op = 0;
        std::string name;
        Target target;
        float amount = 0.0f;
        bool multiply = false;
    };
    std::string name;
    std::vector<Op> ops;           // every op after the ones it reads
    std::vector<std::string> ids;  // each op's node id
    std::vector<Curve> curves;
    std::vector<Out> outs;  // in the file's order
    int histories = 0;
};

// Checks the links, sorts the nodes and looks up the names. A null `targets` takes any target name (slot -1).
std::shared_ptr<const Program> compile(const Document& document, TargetLookup targets, Error& error);

// parse() then compile().
struct Loaded {
    std::shared_ptr<const Program> program;  // null when it failed
    Error error;
};
Loaded load(const std::string& text, TargetLookup targets = nullptr);

}  // namespace geode::viz::nodes
