#pragma once
#include <memory>
#include <string>
#include <utility>
#include <variant>
#include <vector>

#include "sound/OutputPolicy.hpp"
#include "sound/network/Registry.hpp"

// An analysis network before it runs: what a file says, and the checked, sorted form of it. docs/analysis-network.md.
//
//   text --(soundfile/NetworkFile)--> Document --compile--> Program --(Network)--> channels, one step per analysis hop
//
// A Document is plain data, so this module needs no JSON: whoever has the text hands over the Document. All of this
// allocates and belongs off the analysis thread, or before its first hop.
namespace geode::sound::net {

// What one network may hold. A file past any of these is refused with a message.
//
// One for each of the frame's outputs and a few more, though most operators give several.
inline constexpr int kMaxNodes = 128;
static_assert(policy::kOutputRows <= kMaxNodes);
// Every output of the frame under its own name, and half as many again.
inline constexpr int kMaxPublished = 192;
static_assert(policy::kOutputRows * 3 / 2 <= kMaxPublished);
// Values given out in a hop. A reader on another thread keeps seconds of them: 2.5 s of 2048 is under 2 MB. It holds the
// frame and a whole 2048-point spectrum.
inline constexpr int kMaxPublishedValues = 2048;
static_assert(GEODE_SOUND_FRAME_FLOATS + 1025 <= kMaxPublishedValues);
// On one wire: the longest window of audio.
inline constexpr int kMaxWidth = kMaxWindow;
// On all wires together, 1 MB: the longest windows of all four audio signals and seven transforms of them. It also
// bounds the work of a hop, so a file cannot ask for a hundred of the largest transforms.
inline constexpr int kMaxChannels = 256 * 1024;
inline constexpr size_t kMaxIdBytes = 32;
inline constexpr size_t kMaxNameBytes = 80;

// What went wrong, and at which node ("" for the file as a whole).
struct Error {
    std::string node;
    std::string message;
    std::string text() const { return node.empty() ? message : "node \"" + node + "\": " + message; }
};

struct Document {
    struct Setting {
        std::string key;
        std::variant<double, bool, std::string> value;
    };
    struct Node {
        std::string id;
        std::string type;
        std::vector<std::string> in;  // "node", its first output, or "node.output"
        std::vector<Setting> settings;
    };
    struct Publish {
        std::string name;
        std::string from;  // as a node's input
    };
    struct Fill {
        std::string field;    // of GeodeSoundFrame
        std::string channel;  // a published name
    };
    std::string name;
    std::vector<Node> nodes;
    std::vector<Publish> publish;
    std::vector<Fill> frame;
};

struct Program {
    struct Wire {
        int op = 0;
        int output = 0;
    };
    struct Op {
        const OperatorType* type = nullptr;
        std::string id;
        std::vector<float> settings;  // every one, in the type's order
        std::vector<Wire> in;         // each from an earlier op
    };
    struct Published {
        std::string name;
        Wire from;
    };
    struct Fill {
        const policy::Row* field = nullptr;
        int channel = 0;  // in published
    };
    std::string name;
    std::vector<Op> ops;  // those something reads, every op after the ones it reads
    std::vector<Published> published;
    std::vector<Fill> frame;
};

// Checks everything that needs no sample rate and sorts the nodes. An operator nothing published depends on is checked like
// the rest and then left out. The widths are Network::configure's to check, as they may depend on the rate.
std::shared_ptr<const Program> compile(const Document& document, Error& error, Registry registry = operators());

}  // namespace geode::sound::net
