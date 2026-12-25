#include "sound/Dictionary.hpp"

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <map>
#include <numbers>
#include <numeric>

namespace geode::sound {
namespace {

constexpr float kSilent = 1e-4f;          // a row whose loudest channel is below this holds its last answer
constexpr int kPast = 48;                 // rows a delay keeps, at least kPastStep apart
constexpr float kPastStep = 0.008f;
constexpr int kMoments = 32;               // moments in a trail
constexpr int kRates = 18;                // speeds a wobble is measured at
constexpr float kPi = std::numbers::pi_v<float>;

float keep(float dt, float tau) {
    return tau > 0.0f ? std::exp(-dt / tau) : 0.0f;
}
float placeOf(int i, int n) {
    return n > 1 ? static_cast<float>(i) / static_cast<float>(n - 1) : 0.0f;
}
float erb(float hz) {
    return 21.4f * std::log10(1.0f + 0.00437f * hz);
}
int pastRows(float seconds) {
    return std::min(kPast, static_cast<int>(std::ceil(seconds / kPastStep))) + 2;
}

}  // namespace

// ---- the operations --------------------------------------------------------------------------------------------

enum class Dictionary::Op : std::uint8_t {
    kInput, kRange, kNumber, kPick, kScale,
    // sums
    kAdd, kSub, kMul, kDiv, kMin, kMax, kAbs, kNeg, kSqrt, kPow, kSteps, kOver, kMap,
    // over time, channel by channel
    kSmooth, kDelay, kRise, kFall, kFresh, kTop, kFloor, kOwn, kVary, kHold, kSlew, kSpring,
    // the past as a row, or a row spread over the past
    kTrail, kTrailTop, kRipple,
    // events
    kHit, kGate, kSince, kEvery, kPace, kEven, kThen, kBoth, kWithout,
    // across frequency, a row in and a row out
    kBlur, kContrast, kShare, kBands, kFold, kComb, kStage,
    // across frequency, a row in and one number out
    kMean, kRank, kLoudest, kWhere, kCentre, kSpan, kSkew, kTail, kTilt, kFlat, kCrest, kEntropy, kReach, kPeaks, kSecond,
    kApart, kJag, kRough, kFocus, kTurn, kPairs, kMatch, kRoot, kLike,
    // two rows, or one row against its past
    kRatio, kUsual, kDiffer, kSlide, kTogether, kLeads, kLock, kMod,
};

namespace {
enum class Shape : std::uint8_t { kSame, kOne, kEight, kTwelve, kTwo, kTrail };
}

struct Dictionary::OpInfo {
    std::string_view name;
    Op op;
    int wires;      // rows it reads
    int numbers;    // settings after them, at most
    std::array<float, 3> usual;
    Shape gives;
    bool table = false;  // its last argument names a tones or sound entry
};

struct Dictionary::Compiler {
    static constexpr OpInfo kOps[] = {
        {"min", Op::kMin, 2, 0, {}, Shape::kSame},
        {"max", Op::kMax, 2, 0, {}, Shape::kSame},
        {"abs", Op::kAbs, 1, 0, {}, Shape::kSame},
        {"sqrt", Op::kSqrt, 1, 0, {}, Shape::kSame},
        {"pow", Op::kPow, 1, 1, {2.0f}, Shape::kSame},
        {"steps", Op::kSteps, 1, 1, {4.0f}, Shape::kSame},                  // a staircase of so many
        {"over", Op::kOver, 1, 2, {0.5f, 0.1f}, Shape::kSame},              // line, soft
        {"map", Op::kMap, 1, 2, {0.0f, 1.0f}, Shape::kSame},                // from, to: stretched to 0..1
        {"smooth", Op::kSmooth, 1, 2, {0.1f, -1.0f}, Shape::kSame},         // seconds up, down (the same if left out)
        {"delay", Op::kDelay, 1, 1, {0.1f}, Shape::kSame},                  // seconds
        {"rise", Op::kRise, 1, 1, {0.1f}, Shape::kSame},                    // above its own last seconds
        {"fall", Op::kFall, 1, 1, {0.1f}, Shape::kSame},                    // below its own last seconds
        {"fresh", Op::kFresh, 1, 2, {1.0f, 0.9f}, Shape::kSame},            // seconds, amount
        {"top", Op::kTop, 1, 1, {1.0f}, Shape::kSame},                      // its highest, let go over seconds
        {"floor", Op::kFloor, 1, 1, {1.0f}, Shape::kSame},                  // its lowest, let go over seconds
        {"own", Op::kOwn, 1, 2, {8.0f, 0.08f}, Shape::kSame},               // between its own floor and top; least span
        {"vary", Op::kVary, 1, 1, {1.0f}, Shape::kSame},                    // how much it moves around its mean
        {"hold", Op::kHold, 2, 0, {}, Shape::kSame},                        // stands still between events
        {"slew", Op::kSlew, 1, 2, {1.0f, -1.0f}, Shape::kSame},             // follows, at most this much a second up, down
        {"spring", Op::kSpring, 1, 2, {2.0f, 0.3f}, Shape::kSame},          // rings: swings a second, damping. An event kicks it
        {"trail", Op::kTrail, 1, 1, {4.0f}, Shape::kTrail},                 // its last seconds as a row, now is last
        {"trailtop", Op::kTrailTop, 1, 1, {4.0f}, Shape::kTrail},           // the same, keeping the tops: for events
        {"ripple", Op::kRipple, 1, 1, {0.5f}, Shape::kSame},                // lowest channel now, highest seconds ago
        {"hit", Op::kHit, 1, 3, {0.1f, 0.08f, 1.0f}, Shape::kSame},         // line, least gap in seconds, 0: never moves the line
        {"gate", Op::kGate, 1, 3, {0.2f, 0.1f, 0.05f}, Shape::kSame},       // 1 from this line until under that, least time
        {"since", Op::kSince, 1, 1, {1.0f}, Shape::kSame},                  // 0 at an event, towards 1 over seconds
        {"every", Op::kEvery, 1, 1, {2.0f}, Shape::kSame},                  // lets through one in so many
        {"pace", Op::kPace, 1, 1, {2.0f}, Shape::kSame},                    // events a second, over seconds
        {"even", Op::kEven, 1, 0, {}, Shape::kSame},                        // 1: the same gap every time
        {"then", Op::kThen, 2, 1, {0.3f}, Shape::kOne},                     // the second, within seconds of the first
        {"both", Op::kBoth, 2, 1, {0.05f}, Shape::kOne},                    // two events, seconds apart at most
        {"without", Op::kWithout, 2, 1, {0.05f}, Shape::kOne},              // the first, none of the second just before
        {"blur", Op::kBlur, 1, 1, {1.0f}, Shape::kSame},                    // channels to each side
        {"contrast", Op::kContrast, 1, 2, {1.0f, 4.0f}, Shape::kSame},      // amount, channels to each side
        {"share", Op::kShare, 1, 0, {}, Shape::kSame},                      // the row's sum is 1
        {"bands", Op::kBands, 1, 0, {}, Shape::kEight},
        {"fold", Op::kFold, 1, 1, {3.0f}, Shape::kTwelve},                  // channels in a semitone
        {"comb", Op::kComb, 1, 1, {3.0f}, Shape::kSame, true},              // channels in a semitone, tones
        {"stage", Op::kStage, 2, 0, {}, Shape::kTrail},                     // a row of levels put at a row of places, left to right
        {"mean", Op::kMean, 1, 0, {}, Shape::kOne},
        {"rank", Op::kRank, 1, 1, {0.5f}, Shape::kOne},                     // the level this share of the channels stays under
        {"loudest", Op::kLoudest, 1, 0, {}, Shape::kOne},
        {"where", Op::kWhere, 1, 0, {}, Shape::kOne},                       // the loudest channel's place
        {"centre", Op::kCentre, 1, 0, {}, Shape::kOne},
        {"span", Op::kSpan, 1, 0, {}, Shape::kOne},
        {"skew", Op::kSkew, 1, 0, {}, Shape::kOne},
        {"tail", Op::kTail, 1, 0, {}, Shape::kOne},                         // peaked with long tails (kurtosis)
        {"tilt", Op::kTilt, 1, 0, {}, Shape::kOne},                         // slope from low to high, over the mean
        {"flat", Op::kFlat, 1, 0, {}, Shape::kOne},                         // geometric over arithmetic mean
        {"crest", Op::kCrest, 1, 0, {}, Shape::kOne},                       // loudest over mean
        {"entropy", Op::kEntropy, 1, 0, {}, Shape::kOne},
        {"reach", Op::kReach, 1, 1, {0.85f}, Shape::kOne},                  // the place below which this share lies
        {"peaks", Op::kPeaks, 1, 1, {0.05f}, Shape::kOne},                  // how many stand this far above both sides
        {"second", Op::kSecond, 1, 0, {}, Shape::kOne},                     // the second peak over the first
        {"apart", Op::kApart, 1, 0, {}, Shape::kOne},                       // distance between the two highest peaks
        {"jag", Op::kJag, 1, 0, {}, Shape::kOne},                           // channel to channel steps, over the mean
        {"rough", Op::kRough, 2, 0, {}, Shape::kOne},                       // how harsh a few lines sound: places, strengths
        {"focus", Op::kFocus, 1, 1, {5.0f}, Shape::kOne},                   // waves around the circle: how strong
        {"turn", Op::kTurn, 1, 1, {5.0f}, Shape::kOne},                     // waves around the circle: where, 0..1
        {"pairs", Op::kPairs, 1, 1, {1.0f}, Shape::kOne, true},             // channels in a semitone, tones
        {"match", Op::kMatch, 1, 0, {}, Shape::kOne, true},                 // the best of 12 roots: how well
        {"root", Op::kRoot, 1, 0, {}, Shape::kOne, true},                   // the best of 12 roots: which
        {"like", Op::kLike, 1, 1, {2.0f}, Shape::kOne, true},               // channels it may move, sound
        {"ratio", Op::kRatio, 2, 0, {}, Shape::kSame},                      // a / (a + b): .5 is even
        {"usual", Op::kUsual, 1, 2, {6.0f, 12.0f}, Shape::kSame},           // against its own mean over seconds up, down: .5 is as ever
        {"differ", Op::kDiffer, 2, 0, {}, Shape::kOne},                     // another shape, however loud
        {"slide", Op::kSlide, 1, 1, {0.1f}, Shape::kOne},                   // which way the row moved in seconds
        {"together", Op::kTogether, 2, 1, {1.0f}, Shape::kOne},             // 1 up and down together, -1 opposed
        {"leads", Op::kLeads, 2, 2, {1.0f, 0.08f}, Shape::kOne},            // over seconds; looks this far; 1: a is first
        {"lock", Op::kLock, 1, 1, {1.0f}, Shape::kOne},                     // 1: the channels move as one
        {"wobble", Op::kMod, 1, 2, {1.0f, 12.0f}, Shape::kTwo},             // how strongly it swings, lo..hi a second
        {"speed", Op::kMod, 1, 2, {1.0f, 12.0f}, Shape::kTwo},              // how fast it swings, 0 at lo, 1 at hi
    };

    Dictionary& d;
    std::span<const Input> inputs;
    std::string_view s{};  // what is left of the formula
    std::string why;
    std::map<std::vector<float>, int> seen{};  // equal steps are computed once
    std::map<std::string, int, std::less<>> ids{};

    bool fail(std::string text) {
        if (why.empty()) why = std::move(text);
        return false;
    }
    void space() {
        while (!s.empty() && s.front() == ' ') s.remove_prefix(1);
    }
    bool eat(char c) {
        space();
        if (s.empty() || s.front() != c) return false;
        s.remove_prefix(1);
        return true;
    }
    bool need(char c) { return eat(c) || fail(std::string("expected '") + c + "' before '" + std::string(s.substr(0, 12)) + "'"); }
    static bool letter(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'; }
    static bool digit(char c) { return c >= '0' && c <= '9'; }
    std::string_view word() {
        space();
        std::size_t k = 0;
        while (k < s.size() && (letter(s[k]) || (k > 0 && digit(s[k])))) ++k;
        const auto w = s.substr(0, k);
        s.remove_prefix(k);
        return w;
    }
    // Digits, one point, digits. Not strtod: "40..160" is two numbers.
    bool number(float& x) {
        space();
        const bool minus = !s.empty() && s.front() == '-';
        if (minus) s.remove_prefix(1);
        double whole = 0.0, part = 0.0, unit = 1.0;
        std::size_t k = 0;
        while (k < s.size() && digit(s[k])) whole = whole * 10.0 + (s[k++] - '0');
        const std::size_t before = k;
        if (k + 1 < s.size() && s[k] == '.' && digit(s[k + 1]))
            for (++k; k < s.size() && digit(s[k]); ++k) part += (s[k] - '0') * (unit *= 0.1);
        if (k == 0 || (before == 0 && part == 0.0 && k < 2)) return fail("expected a number before '" + std::string(s.substr(0, 12)) + "'");
        s.remove_prefix(k);
        x = static_cast<float>(minus ? -(whole + part) : whole + part);
        return true;
    }

    int put(Node node) {
        if (node.n > kMaxChannels) return fail("too many channels"), -1;
        std::vector<float> key{static_cast<float>(node.op), static_cast<float>(node.n), static_cast<float>(node.table),
                               static_cast<float>(node.weights)};
        for (int i : node.in) key.push_back(static_cast<float>(i));
        for (float p : node.p) key.push_back(p);
        const auto [at, isNew] = seen.try_emplace(std::move(key), static_cast<int>(d.nodes_.size()));
        if (!isNew) return at->second;
        node.out = static_cast<int>(d.values_.size());
        node.memorySize = memoryFor(node);
        node.memory = static_cast<int>(d.memory_.size());
        d.values_.resize(d.values_.size() + static_cast<std::size_t>(node.n));
        d.memory_.resize(d.memory_.size() + static_cast<std::size_t>(node.memorySize));
        node.cost = std::max(node.n, node.in[0] >= 0 ? d.nodes_[static_cast<std::size_t>(node.in[0])].n : 1);
        d.nodes_.push_back(node);
        return at->second;
    }
    int width(int node) const { return node < 0 ? 0 : d.nodes_[static_cast<std::size_t>(node)].n; }
    int memoryFor(const Node& node) const {
        const int n = node.in[0] >= 0 ? width(node.in[0]) : node.n;
        switch (node.op) {
            case Op::kDelay: return 3 + 2 * n + pastRows(node.p[0]) * n;
            case Op::kSmooth: case Op::kRise: case Op::kFall: case Op::kFresh: case Op::kTop: case Op::kFloor:
            case Op::kHold: case Op::kSince: case Op::kEvery: case Op::kPace: case Op::kSlew: return n;
            case Op::kGate: case Op::kSpring: case Op::kScale: return 2 * n;
            case Op::kTrail: case Op::kTrailTop: return 3 + kMoments + 1;
            case Op::kRipple: return 3 + 2 * n + pastRows(node.p[0]) * n;
            case Op::kOwn: case Op::kVary: return 2 * n;
            case Op::kHit: return 5 * n;
            case Op::kEven: return 4 * n;
            case Op::kTogether: return 5;
            case Op::kLeads: return 9;
            case Op::kLock: return 2 * n + 2;
            case Op::kMod: return 1 + 2 * kRates + 2;
            case Op::kThen: case Op::kWithout: return 2;
            case Op::kBoth: return 4;
            case Op::kWhere: case Op::kCentre: case Op::kSpan: case Op::kSkew: case Op::kTail: case Op::kTilt:
            case Op::kFlat: case Op::kCrest: case Op::kEntropy: case Op::kReach: case Op::kSecond: case Op::kApart:
            case Op::kJag: case Op::kFocus: case Op::kTurn: case Op::kPairs: case Op::kMatch: case Op::kRoot:
            case Op::kLike: return 1;
            default: return 0;
        }
    }

    int constant(float x) { return put({.op = Op::kNumber, .p = {x}}); }
    int two(Op op, int a, int b) {
        if (a < 0 || b < 0) return -1;
        int na = width(a), nb = width(b);
        if (na != nb && na != 1 && nb != 1) return fail("two rows of " + std::to_string(na) + " and " + std::to_string(nb) + " channels"), -1;
        const Node &x = d.nodes_[static_cast<std::size_t>(a)], &y = d.nodes_[static_cast<std::size_t>(b)];
        const bool event = op == Op::kMul ? x.event || y.event : op == Op::kMax || op == Op::kMin ? x.event && y.event : op == Op::kDiv && x.event;
        const Node& wide = na >= nb ? x : y;
        return put({.op = op, .n = std::max(na, nb), .weights = wide.weights, .in = {a, b, -1}, .event = event, .axis = wide.axis});
    }

    int sum() {
        int a = product();
        for (;;) {
            if (eat('+')) a = two(Op::kAdd, a, product());
            else if (eat('-')) a = two(Op::kSub, a, product());
            else return a;
            if (a < 0) return a;
        }
    }
    int product() {
        int a = part();
        for (;;) {
            if (eat('*')) a = two(Op::kMul, a, part());
            else if (eat('/')) a = two(Op::kDiv, a, part());
            else return a;
            if (a < 0) return a;
        }
    }
    int part() {
        space();
        if (s.empty()) return fail("the formula stops too early"), -1;
        int a = -1;
        if (eat('(')) {
            a = sum();
            if (a < 0 || !need(')')) return -1;
        } else if (s.front() == '-') {
            s.remove_prefix(1);
            const int x = part();
            return x < 0 ? -1 : put({.op = Op::kNeg, .n = width(x), .weights = d.nodes_[static_cast<std::size_t>(x)].weights, .in = {x, -1, -1}, .axis = d.nodes_[static_cast<std::size_t>(x)].axis});
        } else if (digit(s.front()) || s.front() == '.') {
            float x = 0.0f;
            return number(x) ? constant(x) : -1;
        } else {
            const auto w = word();
            if (w.empty()) return fail("can't read '" + std::string(s.substr(0, 12)) + "'"), -1;
            a = eat('(') ? call(w) : name(w);
        }
        while (a >= 0 && eat('[')) a = range(a);
        return a;
    }
    int name(std::string_view w) {
        for (std::size_t i = 0; i < inputs.size(); ++i)
            if (inputs[i].name == w)
                return put({.op = Op::kInput, .n = inputs[i].channels, .p = {static_cast<float>(i)}, .axis = inputs[i].scale});
        const auto at = ids.find(w);
        if (at == ids.end()) return fail("nothing above is called '" + std::string(w) + "'"), -1;
        const int node = d.slots_[static_cast<std::size_t>(at->second)].scaled;
        return node >= 0 ? node : (fail("'" + std::string(w) + "' is not a formula"), -1);
    }
    // The channels inside a range, each with how much of it is inside: a cosine edge one channel wide.
    int range(int a) {
        float lo = 0.0f, hi = 0.0f;
        space();
        if (!s.empty() && letter(s.front())) {
            const auto w = word();
            const auto at = ids.find(w);
            const int r = at == ids.end() ? -1 : d.slots_[static_cast<std::size_t>(at->second)].range;
            if (r < 0) return fail("no range is called '" + std::string(w) + "'"), -1;
            lo = d.ranges_[static_cast<std::size_t>(r)][0];
            hi = d.ranges_[static_cast<std::size_t>(r)][1];
        } else if (!number(lo) || !need('.') || !need('.') || !number(hi)) {
            return -1;
        }
        if (!need(']')) return -1;
        // The scale comes from the input it was made of; the row must still be as wide.
        int root = a;
        while (d.nodes_[static_cast<std::size_t>(root)].op != Op::kInput) {
            root = d.nodes_[static_cast<std::size_t>(root)].in[0];
            if (root < 0 || width(root) != width(a)) return fail("a range needs a whole row"), -1;
        }
        const Input& input = inputs[static_cast<std::size_t>(d.nodes_[static_cast<std::size_t>(root)].p[0])];
        if (input.scale == Scale::kNone || input.scale == Scale::kCircle) return fail(std::string(input.name) + " has no frequencies"), -1;
        const auto at = [&](float hz) {
            const auto f = [&](float h) { return input.scale == Scale::kErb ? erb(h) : std::log2(std::max(h, 1.0f)); };
            return (f(hz) - f(input.loHz)) / (f(input.hiHz) - f(input.loHz)) * static_cast<float>(input.channels - 1);
        };
        const float from = at(lo), to = at(hi);
        std::vector<float> inside(static_cast<std::size_t>(input.channels));
        int first = input.channels, last = -1;
        for (int i = 0; i < input.channels; ++i) {
            const float in = std::clamp(std::min(static_cast<float>(i) - from, to - static_cast<float>(i)) + 0.75f, 0.0f, 1.0f);
            inside[static_cast<std::size_t>(i)] = 0.5f - 0.5f * std::cos(kPi * in);
            if (in > 0.0f) first = std::min(first, i), last = i;
        }
        if (last < first) return fail("the range is outside the row"), -1;
        const int size = last - first + 1;
        int weights = -1;
        for (std::size_t w = 0; w + static_cast<std::size_t>(size) <= d.weights_.size() && weights < 0; ++w)
            if (std::equal(inside.begin() + first, inside.begin() + last + 1, d.weights_.begin() + static_cast<std::ptrdiff_t>(w))) weights = static_cast<int>(w);
        if (weights < 0) {
            weights = static_cast<int>(d.weights_.size());
            d.weights_.insert(d.weights_.end(), inside.begin() + first, inside.begin() + last + 1);
        }
        return put({.op = Op::kRange, .n = size, .weights = weights, .in = {a, -1, -1}, .p = {static_cast<float>(first)}, .axis = input.scale});
    }
    int call(std::string_view w) {
        const OpInfo* info = nullptr;
        for (const auto& o : kOps)
            if (o.name == w) info = &o;
        if (!info) return fail("no operation is called '" + std::string(w) + "'"), -1;
        Node node{.op = info->op};
        for (int i = 0; i < info->wires; ++i) {
            if (i > 0 && !need(',')) return -1;
            if ((node.in[static_cast<std::size_t>(i)] = sum()) < 0) return -1;
        }
        int given = 0;
        for (int i = 0; i < 3; ++i) node.p[static_cast<std::size_t>(i)] = info->usual[static_cast<std::size_t>(i)];
        bool named = false;
        while (eat(',')) {
            space();
            if (info->table && !s.empty() && letter(s.front())) {
                const auto t = word();
                const auto at = ids.find(t);
                if (at == ids.end() || d.slots_[static_cast<std::size_t>(at->second)].table < 0)
                    return fail("no tones or sound is called '" + std::string(t) + "'"), -1;
                const Slot& slot = d.slots_[static_cast<std::size_t>(at->second)];
                node.table = slot.table;
                node.tableSize = slot.tableSize;
                named = true;
                break;
            }
            if (given == info->numbers) return fail(std::string(w) + " takes fewer numbers"), -1;
            if (!number(node.p[static_cast<std::size_t>(given++)])) return -1;
        }
        if (!need(')')) return -1;
        if (info->table && !named) return fail(std::string(w) + " needs the name of a tones or sound entry last"), -1;
        return build(*info, node);
    }
    // Whether these rows mean anything to this operation.
    bool fits(const OpInfo& info, int a, int b) {
        const Node& x = d.nodes_[static_cast<std::size_t>(a)];
        const std::string name(info.name);
        switch (info.op) {
            case Op::kSince: case Op::kEvery: case Op::kPace: case Op::kEven: case Op::kThen: case Op::kBoth: case Op::kWithout:
                if (!x.event || (b >= 0 && !d.nodes_[static_cast<std::size_t>(b)].event)) return fail(name + " needs events, such as hit(...)");
                break;
            case Op::kSmooth: case Op::kDelay: case Op::kRise: case Op::kFall: case Op::kFresh: case Op::kOwn: case Op::kVary: case Op::kSlew:
            case Op::kUsual: case Op::kTrail: case Op::kGate: case Op::kHit: case Op::kMod: case Op::kTogether: case Op::kLeads: case Op::kFloor: case Op::kRipple:
                if (x.event) return fail(name + " loses an event, which lasts one step: use top(event, seconds) or trailtop");
                break;
            case Op::kBlur: case Op::kContrast:
                if (x.axis == Scale::kNone) return fail(name + " needs channels that are neighbours");
                break;
            case Op::kWhere: case Op::kCentre: case Op::kSpan: case Op::kSkew: case Op::kTail: case Op::kTilt: case Op::kReach: case Op::kPeaks:
            case Op::kSecond: case Op::kApart: case Op::kSlide: case Op::kBands: case Op::kComb: case Op::kFold: case Op::kLike:
                if (x.axis == Scale::kNone) return fail(name + " needs a row of neighbours");
                break;
            default: break;
        }
        return true;
    }
    int build(const OpInfo& info, Node node) {
        const int a = node.in[0], b = node.in[1], n = width(a);
        const auto one = [&](std::string_view what, int wire) {
            return width(wire) == 1 || fail(std::string(info.name) + " needs one number as its " + std::string(what) + ", not a row");
        };
        if (!fits(info, a, b)) return -1;
        const Node from = d.nodes_[static_cast<std::size_t>(a)];
        node.axis = info.gives == Shape::kSame ? from.axis : info.gives == Shape::kTwelve ? Scale::kCircle : info.gives == Shape::kEight || info.gives == Shape::kTrail ? Scale::kErb : Scale::kNone;
        node.event = from.event && info.op != Op::kTop && info.op != Op::kSpring && info.op != Op::kHold && info.gives != Shape::kTrail && info.op != Op::kSince && info.op != Op::kPace && info.op != Op::kEven;
        node.event = node.event || info.op == Op::kHit;
        switch (info.op) {
            case Op::kMin: case Op::kMax: case Op::kRatio: return two(info.op, a, b);
            case Op::kSmooth: if (node.p[1] < 0.0f) node.p[1] = node.p[0]; break;
            case Op::kHold: if (!one("event", b)) return -1; break;
            case Op::kSlew: if (node.p[1] < 0.0f) node.p[1] = node.p[0]; break;
            case Op::kTrail: case Op::kTrailTop: if (!one("input", a)) return -1; break;
            case Op::kThen: case Op::kBoth: case Op::kWithout: case Op::kTogether: case Op::kLeads:
                if (!one("first", a) || !one("second", b)) return -1;
                break;
            case Op::kMod: if (!one("input", a)) return -1; break;
            case Op::kDiffer: case Op::kStage: case Op::kRough: if (n != width(b)) return fail(std::string(info.name) + " needs two rows of the same width"), -1; break;
            case Op::kUsual:  // short for a ratio: it never runs as a step of its own
                return two(Op::kRatio, a, put({.op = Op::kSmooth, .n = n, .weights = from.weights, .in = {a, -1, -1}, .p = {node.p[0], node.p[1]}, .axis = from.axis}));
            case Op::kSlide: node.in[1] = put({.op = Op::kDelay, .n = n, .weights = d.nodes_[static_cast<std::size_t>(a)].weights, .in = {a, -1, -1}, .p = {node.p[0]}}); break;
            case Op::kFocus: case Op::kTurn: case Op::kMatch: case Op::kRoot:
                if (n != 12) return fail(std::string(info.name) + " needs the 12 notes"), -1;
                break;
            case Op::kLike: if (n != node.tableSize) return fail("the sound has " + std::to_string(node.tableSize) + " levels, the row " + std::to_string(n)), -1; break;
            case Op::kBands: if (n % 8 != 0) return fail("bands needs a whole row"), -1; break;
            default: break;
        }
        switch (info.gives) {
            case Shape::kSame: node.n = n; node.weights = d.nodes_[static_cast<std::size_t>(a)].weights; break;
            case Shape::kOne: node.n = 1; break;
            case Shape::kTwo: node.n = 2; break;
            case Shape::kEight: node.n = 8; break;
            case Shape::kTwelve: node.n = 12; break;
            case Shape::kTrail: node.n = kMoments; break;
        }
        const int made = put(node);
        if (info.op != Op::kMod || made < 0) return made;
        return put({.op = Op::kPick, .in = {made, -1, -1}, .p = {info.name == "speed" ? 1.0f : 0.0f}});
    }

    bool tones(Slot& slot) {
        slot.table = static_cast<int>(d.tables_.size());
        do {
            float at = 0.0f, level = 1.0f;
            if (!number(at) || (eat(':') && !number(level))) return false;
            d.tables_.push_back(at);
            d.tables_.push_back(level);
            space();
        } while (!s.empty());
        slot.tableSize = (static_cast<int>(d.tables_.size()) - slot.table) / 2;
        return true;
    }
    bool sound(Slot& slot) {
        slot.table = static_cast<int>(d.tables_.size());
        for (space(); !s.empty(); space()) {
            float level = 0.0f;
            if (!number(level)) return false;
            d.tables_.push_back(level);
        }
        slot.tableSize = static_cast<int>(d.tables_.size()) - slot.table;
        return slot.tableSize > 0 || fail("a sound needs its levels");
    }

    bool line(std::string_view text) {
        std::array<std::string_view, 8> cell{};
        for (std::size_t i = 0; i < cell.size() && !text.empty(); ++i) {
            const auto end = std::min(text.find('\t'), text.size());
            cell[i] = text.substr(0, end);
            text.remove_prefix(std::min(end + 1, text.size()));
        }
        const auto [id, kind, formula, gives, lo, hi, move, says] = cell;
        s = id;
        if (word() != id || id.empty()) return fail("an id has letters, digits and _ only: '" + std::string(id) + "'");
        const auto isOp = [&](const OpInfo& o) { return o.name == id; };
        const auto isInput = [&](const Input& i) { return i.name == id; };
        if (ids.contains(id) || std::ranges::any_of(kOps, isOp) || std::ranges::any_of(inputs, isInput))
            return fail("'" + std::string(id) + "' is taken");
        Entry e{.id = std::string(id), .move = std::string(move), .says = std::string(says)};
        Slot slot;
        s = lo;
        if (!lo.empty() && !number(e.lo)) return false;
        s = hi;
        if (!hi.empty() && !number(e.hi)) return false;
        s = formula;
        if (kind == "range") {
            e.kind = Kind::kRange;
            std::array<float, 2> r{};
            if (!number(r[0]) || !need('.') || !need('.') || !number(r[1])) return false;
            if (r[1] <= r[0]) return fail("a range goes from low to high");
            slot.range = static_cast<int>(d.ranges_.size());
            d.ranges_.push_back(r);
        } else if (kind == "tones") {
            e.kind = Kind::kTones;
            if (!tones(slot)) return false;
        } else if (kind == "sound") {
            e.kind = Kind::kSound;
            if (!sound(slot)) return false;
        } else if (kind == "maths") {
            if (gives == "level") e.gives = Gives::kLevel;
            else if (gives == "place") e.gives = Gives::kPlace;
            else if (gives == "signed") e.gives = Gives::kSigned;
            else if (gives == "hit") e.gives = Gives::kHit;
            else if (gives == "fixed") e.gives = Gives::kFixed;
            else return fail("gives is level, place, signed, hit or fixed, not '" + std::string(gives) + "'");
            if (e.hi <= e.lo) return fail("hi must be above lo");
            slot.raw = sum();
            space();
            if (slot.raw < 0) return false;
            if (!s.empty()) return fail("can't read '" + std::string(s.substr(0, 12)) + "'");
            if (width(slot.raw) != 1) return fail("the formula gives a row, not one number");
            const bool event = d.nodes_[static_cast<std::size_t>(slot.raw)].event;
            if (event != (e.gives == Gives::kHit)) return fail(event ? "the formula gives events: write hit" : "the formula gives no events: hit(...) makes them");
            slot.scaled = put({.op = Op::kScale, .in = {slot.raw, -1, -1}, .p = {e.lo, e.hi, static_cast<float>(e.gives)}, .event = event});
            needs(e, slot.scaled);
        } else {
            return fail("a kind is range, tones, sound or maths, not '" + std::string(kind) + "'");
        }
        ids.emplace(e.id, static_cast<int>(d.entries_.size()));
        d.entries_.push_back(std::move(e));
        d.slots_.push_back(slot);
        return true;
    }
    void needs(Entry& e, int node) {
        std::vector<int> todo{node};
        std::vector<bool> been(d.nodes_.size());
        while (!todo.empty()) {
            const int k = todo.back();
            todo.pop_back();
            if (k < 0 || been[static_cast<std::size_t>(k)]) continue;
            been[static_cast<std::size_t>(k)] = true;
            const Node& x = d.nodes_[static_cast<std::size_t>(k)];
            e.cost += x.cost;
            if (x.op == Op::kInput) e.inputs |= 1u << static_cast<unsigned>(x.p[0]);
            todo.insert(todo.end(), x.in.begin(), x.in.end());
        }
    }
};

// ---- loading and choosing ----------------------------------------------------------------------------------------

Dictionary::Error Dictionary::load(std::string_view text, std::span<const Input> inputs) {
    *this = Dictionary();
    if (inputs.size() > kMaxInputs) return {1, "too many inputs"};
    Compiler c{*this, inputs, {}, {}};
    for (int at = 1; !text.empty(); ++at) {
        const auto end = std::min(text.find('\n'), text.size());
        auto line = text.substr(0, end);
        text.remove_prefix(std::min(end + 1, text.size()));
        if (!line.empty() && line.back() == '\r') line.remove_suffix(1);
        if (line.empty() || line.front() == '#') continue;
        if (!c.line(line)) {
            *this = Dictionary();
            return {at, c.why};
        }
    }
    order_.reserve(nodes_.size());
    return {};
}

int Dictionary::find(std::string_view id) const {
    for (std::size_t i = 0; i < entries_.size(); ++i)
        if (entries_[i].id == id) return static_cast<int>(i);
    return -1;
}

void Dictionary::select(std::span<const int> slots) {
    // A step only reads steps above it, so one pass upwards finds everything the chosen entries need.
    order_.clear();
    for (Node& x : nodes_) {
        x.fresh = x.fresh || !x.on;
        x.on = false;
    }
    for (int s : slots)
        if (s >= 0 && s < size() && slots_[static_cast<std::size_t>(s)].scaled >= 0)
            nodes_[static_cast<std::size_t>(slots_[static_cast<std::size_t>(s)].scaled)].on = true;
    for (std::size_t k = nodes_.size(); k-- > 0;)
        if (nodes_[k].on)
            for (int i : nodes_[k].in)
                if (i >= 0) nodes_[static_cast<std::size_t>(i)].on = true;
    for (std::size_t k = 0; k < nodes_.size(); ++k)
        if (nodes_[k].on) order_.push_back(static_cast<int>(k));
}

void Dictionary::reset() {
    for (Node& x : nodes_) x.fresh = true;
}

float Dictionary::read(int slot, bool scaled) const {
    if (slot < 0 || slot >= size()) return 0.0f;
    const Slot& s = slots_[static_cast<std::size_t>(slot)];
    const int k = scaled ? s.scaled : s.raw;
    if (k < 0 || !nodes_[static_cast<std::size_t>(k)].on) return 0.0f;
    return values_[static_cast<std::size_t>(nodes_[static_cast<std::size_t>(k)].out)];
}

void Dictionary::step(std::span<const float* const> rows, float dt) {
    rows_ = rows;
    dt = std::clamp(dt, 1e-4f, 0.25f);
    for (int k : order_) {
        Node& x = nodes_[static_cast<std::size_t>(k)];
        run(x, dt);
        x.fresh = false;
    }
    rows_ = {};
}

// ---- the maths of each operation ---------------------------------------------------------------------------------

namespace {

// Around a row's mean place: how loud, where, how wide, how lopsided, how peaked.
struct Moments {
    float sum = 0.0f, mean = 0.0f, var = 0.0f, third = 0.0f, fourth = 0.0f;
};
template <class Level>
Moments moments(int n, Level level) {
    Moments m;
    for (int i = 0; i < n; ++i) {
        const float x = std::max(level(i), 0.0f);
        m.sum += x;
        m.mean += x * placeOf(i, n);
    }
    m.mean /= std::max(m.sum, 1e-9f);
    for (int i = 0; i < n; ++i) {
        const float x = std::max(level(i), 0.0f), d = placeOf(i, n) - m.mean;
        m.var += x * d * d;
        m.third += x * d * d * d;
        m.fourth += x * d * d * d * d;
    }
    m.var /= std::max(m.sum, 1e-9f);
    m.third /= std::max(m.sum, 1e-9f);
    m.fourth /= std::max(m.sum, 1e-9f);
    return m;
}

struct Peak {
    int at = -1;
    float level = 0.0f;
};
// The two highest peaks at least `apart` channels from each other.
template <class Level>
std::array<Peak, 2> twoPeaks(int n, int apart, Level level) {
    std::array<Peak, 2> p;
    const auto isPeak = [&](int i) {
        return (i == 0 || level(i) > level(i - 1)) && (i == n - 1 || level(i) >= level(i + 1));
    };
    for (int i = 0; i < n; ++i)
        if (isPeak(i) && level(i) > p[0].level) p[0] = {i, level(i)};
    for (int i = 0; i < n; ++i)
        if (isPeak(i) && std::abs(i - p[0].at) >= apart && level(i) > p[1].level) p[1] = {i, level(i)};
    return p;
}

}  // namespace

void Dictionary::run(Node& node, float dt) {
    const int n = node.n;
    float* const y = values_.data() + node.out;
    float* const m = memory_.data() + node.memory;
    const auto wire = [&](int i) -> const Node* {
        const int k = node.in[static_cast<std::size_t>(i)];
        return k < 0 ? nullptr : &nodes_[static_cast<std::size_t>(k)];
    };
    const Node *na = wire(0), *nb = wire(1);
    const float* const a = na ? values_.data() + na->out : nullptr;
    const float* const b = nb ? values_.data() + nb->out : nullptr;
    const int len = na ? na->n : 0;
    // One number against a row: it stands still while the row runs.
    const int ia = na && na->n > 1 ? 1 : 0, ib = nb && nb->n > 1 ? 1 : 0;
    const auto& p = node.p;
    const float* const w = na && na->weights >= 0 ? weights_.data() + na->weights : nullptr;
    const auto in = [&](int i) { return w ? w[i] : 1.0f; };       // how much of the channel is inside the range
    const auto level = [&](int i) { return w ? w[i] * a[i] : a[i]; };
    const float* const table = node.table >= 0 ? tables_.data() + node.table : nullptr;
    const auto each = [&](auto f) {
        for (int i = 0; i < n; ++i) y[i] = f(i);
    };
    // For what has no answer in silence: the last one stays.
    const auto unlessSilent = [&](float still, auto f) {
        if (node.fresh) m[0] = still;
        float top = 0.0f;
        for (int i = 0; i < len; ++i) top = std::max(top, level(i));
        if (top > kSilent) m[0] = f();
        y[0] = m[0];
    };

    switch (node.op) {
        case Op::kInput: {
            const auto i = static_cast<std::size_t>(p[0]);
            const float* const row = i < rows_.size() ? rows_[i] : nullptr;
            if (row) std::copy(row, row + n, y);
            else std::fill(y, y + n, 0.0f);
            break;
        }
        case Op::kRange: std::copy_n(a + static_cast<int>(p[0]), n, y); break;
        case Op::kNumber: y[0] = p[0]; break;
        case Op::kPick: y[0] = a[static_cast<int>(p[0])]; break;
        // The song's own 5 % and 95 %, each pushed up a little when the value is above it and down when it is below, in
        // the proportion that makes it rest at its share.
        case Op::kScale: {
            const float lo = p[0], hi = p[1], x = a[0], range = hi - lo, move = kFitSpeed * range * std::min(dt, 0.05f);
            const auto gives = static_cast<Gives>(static_cast<int>(p[2]));
            float &low = m[0], &high = m[1];
            if (node.fresh) low = lo, high = hi;
            if (gives == Gives::kSigned) {
                const float mid = 0.5f * (lo + hi), far = std::fabs(x - mid);
                if (node.fresh) high = 0.5f * range;
                high = std::clamp(high + move * (far > high ? 0.95f : -0.05f), 0.5f * kLeastSpan * range, 2.0f * range);
                y[0] = std::clamp((x - mid) / high, -1.0f, 1.0f);
                break;
            }
            if (gives == Gives::kHit) {
                y[0] = 0.0f;
                if (x <= 0.0f) break;
                high = std::clamp(high + 0.1f * range * (x > high ? 0.9f : -0.1f), kLeastSpan * hi, 4.0f * hi);
                y[0] = std::clamp(x / high, 0.05f, 1.0f);
                break;
            }
            if (gives != Gives::kFixed) {
                low += move * (x > low ? 0.05f : -0.95f);
                high += move * (x > high ? 0.95f : -0.05f);
                const float missing = kLeastSpan * range - (high - low);
                if (missing > 0.0f) low -= 0.5f * missing, high += 0.5f * missing;
            }
            y[0] = std::clamp((x - low) / (high - low), 0.0f, 1.0f);
            break;
        }

        case Op::kUsual: break;
        case Op::kAdd: each([&](int i) { return a[i * ia] + b[i * ib]; }); break;
        case Op::kSub: each([&](int i) { return a[i * ia] - b[i * ib]; }); break;
        case Op::kMul: each([&](int i) { return a[i * ia] * b[i * ib]; }); break;
        case Op::kDiv: each([&](int i) { return std::fabs(b[i * ib]) > 1e-6f ? a[i * ia] / b[i * ib] : 0.0f; }); break;
        case Op::kMin: each([&](int i) { return std::min(a[i * ia], b[i * ib]); }); break;
        case Op::kMax: each([&](int i) { return std::max(a[i * ia], b[i * ib]); }); break;
        case Op::kRatio:
            each([&](int i) {
                const float u = std::max(a[i * ia], 0.0f), v = std::max(b[i * ib], 0.0f);
                return (u + 0.01f) / (u + v + 0.02f);
            });
            break;
        case Op::kAbs: each([&](int i) { return std::fabs(a[i]); }); break;
        case Op::kNeg: each([&](int i) { return -a[i]; }); break;
        case Op::kSqrt: each([&](int i) { return std::sqrt(std::max(a[i], 0.0f)); }); break;
        case Op::kPow: each([&](int i) { return std::pow(std::max(a[i], 0.0f), p[0]); }); break;
        case Op::kSteps: each([&](int i) { return std::floor(std::clamp(a[i], 0.0f, 0.9999f) * p[0]) / std::max(p[0] - 1.0f, 1.0f); }); break;
        case Op::kOver:
            each([&](int i) {
                const float t = std::clamp((a[i] - p[0]) / std::max(p[1], 1e-6f) + 0.5f, 0.0f, 1.0f);
                return t * t * (3.0f - 2.0f * t);
            });
            break;
        case Op::kMap: each([&](int i) { return std::clamp((a[i] - p[0]) / (p[1] - p[0]), 0.0f, 1.0f); }); break;

        case Op::kSmooth: {
            const float up = keep(dt, p[0]), down = keep(dt, p[1]);
            if (node.fresh) std::copy(a, a + n, m);
            each([&](int i) { return m[i] = a[i] + (m[i] - a[i]) * (a[i] > m[i] ? up : down); });
            break;
        }
        case Op::kRise: case Op::kFall: case Op::kFresh: {
            const float k = keep(dt, p[0]);
            if (node.fresh) std::copy(a, a + n, m);
            each([&](int i) {
                m[i] = a[i] + (m[i] - a[i]) * k;
                if (node.op == Op::kRise) return std::max(a[i] - m[i], 0.0f);
                if (node.op == Op::kFall) return std::max(m[i] - a[i], 0.0f);
                return std::max(a[i] - p[1] * m[i], 0.0f) / std::max(1.05f - p[1] * m[i], 0.05f);
            });
            break;
        }
        case Op::kTop: case Op::kFloor: {
            const float k = keep(dt, p[0]), side = node.op == Op::kTop ? 1.0f : -1.0f;
            if (node.fresh) std::copy(a, a + n, m);
            each([&](int i) { return m[i] = side * (a[i] - m[i]) > 0.0f ? a[i] : a[i] + (m[i] - a[i]) * k; });
            break;
        }
        case Op::kOwn: {
            const float k = keep(dt, p[0]);
            if (node.fresh) std::copy(a, a + n, m), std::copy(a, a + n, m + n);
            each([&](int i) {
                float &top = m[i], &low = m[n + i];
                top = std::max(a[i], a[i] + (top - a[i]) * k);
                low = std::min(a[i], a[i] + (low - a[i]) * k);
                return std::clamp((a[i] - low) / std::max(top - low, p[1]), 0.0f, 1.0f);
            });
            break;
        }
        case Op::kVary: {
            const float k = keep(dt, p[0]);
            if (node.fresh) std::copy(a, a + n, m), std::fill(m + n, m + 2 * n, 0.0f);
            each([&](int i) {
                const float d = a[i] - m[i];
                m[i] += (1.0f - k) * d;
                m[n + i] = k * (m[n + i] + (1.0f - k) * d * d);
                return std::sqrt(m[n + i]);
            });
            break;
        }
        case Op::kSlew:
            if (node.fresh) std::copy(a, a + n, m);
            each([&](int i) { return m[i] += std::clamp(a[i] - m[i], -p[1] * dt, p[0] * dt); });
            break;
        // A weight on a spring, solved exactly for the step, so it can't blow up at any dt.
        case Op::kSpring: {
            const float w0 = 2.0f * kPi * p[0], damp = std::clamp(p[1], 0.01f, 0.99f), away = damp * w0;
            const float q = w0 * std::sqrt(1.0f - damp * damp), d = std::exp(-away * dt), c = std::cos(q * dt), s = std::sin(q * dt);
            if (node.fresh) std::copy(a, a + n, m), std::fill(m + n, m + 2 * n, 0.0f);
            each([&](int i) {
                float &at = m[i], &v = m[n + i];
                const float goal = na->event ? 0.0f : a[i];
                if (na->event && a[i] > 0.0f) v += 1.5f * w0 * a[i];
                const float e = at - goal;
                at = goal + d * (e * c + (v + away * e) / q * s);
                v = d * (v * c - (away * v + w0 * w0 * e) / q * s);
                return at;
            });
            break;
        }
        // m: time in this cell, cells filled, the running cell's sum of time, then the cells, newest first.
        case Op::kTrail: case Op::kTrailTop: {
            const float gap = p[0] / kMoments;
            float* const cell = m + 3;
            if (node.fresh) m[0] = 0.0f, std::fill(cell, cell + kMoments + 1, node.op == Op::kTrail ? a[0] : 0.0f);
            m[0] += dt;
            while (m[0] >= gap) {
                m[0] -= gap;
                std::copy_backward(cell, cell + kMoments, cell + kMoments + 1);
                cell[0] = a[0];
            }
            cell[0] = node.op == Op::kTrail ? cell[0] + (a[0] - cell[0]) * std::min(dt / std::max(m[0], dt), 1.0f) : std::max(cell[0], a[0]);
            const float f = m[0] / gap;
            each([&](int i) { return cell[kMoments - i] + (cell[kMoments - 1 - i] - cell[kMoments - i]) * f; });
            break;
        }
        case Op::kHold:
            if (node.fresh || b[0] > 0.0f) std::copy(a, a + n, m);
            std::copy(m, m + n, y);
            break;
        // Rows of the past on an even grid of their own, so the memory and the answer don't depend on dt.
        case Op::kDelay: case Op::kRipple: {
            const int rows = pastRows(p[0]);
            const float gap = std::max(p[0] / kPast, kPastStep);
            float &sinceRow = m[0], &cursor = m[1], *before = m + 3, *past = m + 3 + 2 * n;
            if (node.fresh) {
                sinceRow = 0.0f;
                cursor = 0.0f;
                std::copy(a, a + n, before);
                for (int r = 0; r < rows; ++r) std::copy(a, a + n, past + r * n);
            }
            sinceRow += dt;
            while (sinceRow >= gap) {
                sinceRow -= gap;
                cursor = static_cast<float>((static_cast<int>(cursor) + 1) % rows);
                float* const row = past + static_cast<int>(cursor) * n;
                const float back = std::min(sinceRow / dt, 1.0f);
                for (int i = 0; i < n; ++i) row[i] = a[i] + (before[i] - a[i]) * back;
            }
            const int at = static_cast<int>(cursor);
            each([&](int i) {
                const float wait = node.op == Op::kRipple ? p[0] * placeOf(i, n) : p[0];
                if (wait <= sinceRow) return a[i] + (past[at * n + i] - a[i]) * wait / std::max(sinceRow, 1e-6f);
                const float d = std::min((wait - sinceRow) / gap, static_cast<float>(rows - 2));
                const int k = static_cast<int>(d);
                const float r0 = past[(at - k + rows) % rows * n + i], r1 = past[(at - k - 1 + rows) % rows * n + i];
                return r0 + (r1 - r0) * (d - static_cast<float>(k));
            });
            std::copy(a, a + n, before);
            break;
        }

        // Fires on the top of a push over the line, at most 30 ms after it crossed, with that top as its strength.
        // The push counts from the lowest point since the last one, so the sinking tail of a hit never fires again.
        // The line follows the song: half of what its hits usually reach, and lower again while none come.
        case Op::kHit:
            each([&](int i) {
                float &climb = m[5 * i], &peak = m[5 * i + 1], &age = m[5 * i + 2], &valley = m[5 * i + 3], &usual = m[5 * i + 4];
                if (node.fresh) climb = -1.0f, age = 60.0f, valley = a[i], usual = 2.0f * p[0];
                age += dt;
                valley = std::min(valley, a[i]);
                usual = 0.8f * p[0] + (usual - 0.8f * p[0]) * keep(dt, 12.0f);
                const float line = p[2] > 0.0f ? std::clamp(0.5f * usual, 0.4f * p[0], 3.0f * p[0]) : p[0];
                if (climb < 0.0f && a[i] > line && a[i] - valley > 0.5f * line && age >= p[1]) climb = 0.0f, peak = 0.0f;
                if (climb < 0.0f) return 0.0f;
                climb += dt;
                const bool over = a[i] < peak || climb >= 0.03f;
                peak = std::max(peak, a[i]);
                if (!over) return 0.0f;
                climb = -1.0f;
                age = 0.0f;
                valley = a[i];
                usual += 0.15f * (peak - usual);
                return peak;
            });
            break;
        case Op::kGate:
            each([&](int i) {
                float &on = m[2 * i], &age = m[2 * i + 1];
                if (node.fresh) on = 0.0f, age = 60.0f;
                age += dt;
                const bool want = on > 0.0f ? a[i] >= p[1] || age < p[2] : a[i] > p[0];
                if (want != (on > 0.0f)) on = want ? 1.0f : 0.0f, age = 0.0f;
                return on;
            });
            break;
        case Op::kSince:
            each([&](int i) {
                m[i] = node.fresh ? 60.0f : a[i] > 0.0f ? 0.0f : m[i] + dt;
                return 1.0f - std::exp(-m[i] / p[0]);
            });
            break;
        case Op::kEvery:
            each([&](int i) {
                if (node.fresh) m[i] = 0.0f;
                if (a[i] <= 0.0f) return 0.0f;
                const bool pass = m[i] == 0.0f;
                m[i] = m[i] + 1.0f >= p[0] ? 0.0f : m[i] + 1.0f;
                return pass ? a[i] : 0.0f;
            });
            break;
        case Op::kPace:
            each([&](int i) {
                if (node.fresh) m[i] = 0.0f;
                m[i] = m[i] * keep(dt, p[0]) + (a[i] > 0.0f ? 1.0f / p[0] : 0.0f);
                return m[i];
            });
            break;
        case Op::kEven:
            each([&](int i) {
                float &age = m[4 * i], &gap = m[4 * i + 1], &off = m[4 * i + 2], &last = m[4 * i + 3];
                if (node.fresh) age = 0.0f, gap = 0.0f, off = 1.0f, last = 0.0f;
                age += dt;
                if (a[i] > 0.0f) {
                    if (gap == 0.0f) gap = age;
                    off += 0.25f * (std::min(std::fabs(age - gap) / gap, 1.0f) - off);
                    gap += 0.3f * (age - gap);
                    age = 0.0f;
                    last = 1.0f - off;
                }
                return last;
            });
            break;
        case Op::kThen:
            if (node.fresh) m[0] = 60.0f, m[1] = 0.0f;
            m[0] += dt;
            y[0] = b[0] > 0.0f && m[0] <= p[0] ? std::sqrt(b[0] * m[1]) : 0.0f;
            if (y[0] > 0.0f) m[0] = 60.0f;
            if (a[0] > 0.0f) m[0] = 0.0f, m[1] = a[0];
            break;
        case Op::kBoth:
            if (node.fresh) m[0] = m[1] = 60.0f, m[2] = m[3] = 0.0f;
            m[0] += dt, m[1] += dt;
            if (a[0] > 0.0f) m[0] = 0.0f, m[2] = a[0];
            if (b[0] > 0.0f) m[1] = 0.0f, m[3] = b[0];
            y[0] = (a[0] > 0.0f || b[0] > 0.0f) && std::max(m[0], m[1]) <= p[0] ? std::sqrt(m[2] * m[3]) : 0.0f;
            if (y[0] > 0.0f) m[0] = m[1] = 60.0f;
            break;
        case Op::kWithout:
            if (node.fresh) m[0] = 60.0f;
            m[0] = b[0] > 0.0f ? 0.0f : m[0] + dt;
            y[0] = m[0] > p[0] ? a[0] : 0.0f;
            break;

        case Op::kBlur: case Op::kContrast: {
            const float wide = std::max(node.op == Op::kBlur ? p[0] : p[1], 1e-3f);
            const int reach = std::min(static_cast<int>(wide), n - 1);
            const bool round = node.axis == Scale::kCircle;
            each([&](int i) {
                float sum = a[i], all = 1.0f;
                for (int k = 1; k <= reach; ++k) {
                    const float u = static_cast<float>(k) / (wide + 1.0f), g = (1.0f - u * u) * (1.0f - u * u);
                    if (i - k >= 0 || round) sum += g * a[(i - k + n) % n], all += g;
                    if (i + k < n || round) sum += g * a[(i + k) % n], all += g;
                }
                const float near = sum / all;
                return node.op == Op::kBlur ? near : std::max(a[i] + p[0] * (a[i] - near), 0.0f);
            });
            break;
        }
        case Op::kShare: {
            float sum = 1e-6f;
            for (int i = 0; i < n; ++i) sum += level(i);
            each([&](int i) { return a[i] / sum; });
            break;
        }
        // Eight soft bumps that each reach halfway into the next.
        case Op::kBands: {
            const float per = static_cast<float>(len) / 8.0f;
            each([&](int i) {
                float sum = 0.0f, all = 0.0f;
                for (int k = 0; k < len; ++k) {
                    const float d = std::fabs((static_cast<float>(k) + 0.5f) / per - static_cast<float>(i) - 0.5f);
                    if (d >= 1.0f) continue;
                    const float g = 0.5f + 0.5f * std::cos(kPi * d);
                    sum += g * a[k];
                    all += g;
                }
                return sum / all;
            });
            break;
        }
        case Op::kFold: {
            std::fill(y, y + 12, 0.0f);
            const int per = static_cast<int>(p[0]);
            for (int i = 0; i < len; ++i) y[(i + per / 2) / per % 12] += level(i);
            float top = 1e-6f;
            for (int i = 0; i < 12; ++i) top = std::max(top, y[i]);
            for (int i = 0; i < 12; ++i) y[i] /= top;
            break;
        }
        case Op::kComb: {
            float all = 1e-6f;
            for (int k = 0; k < node.tableSize; ++k) all += table[2 * k + 1];
            each([&](int i) {
                float sum = 0.0f;
                for (int k = 0; k < node.tableSize; ++k) {
                    const int at = i + static_cast<int>(std::lround(table[2 * k] * p[0]));
                    if (at >= 0 && at < len) sum += table[2 * k + 1] * a[at];
                }
                return sum / all;
            });
            break;
        }

        case Op::kStage:
            std::fill(y, y + n, 0.0f);
            for (int i = 0; i < len; ++i) {
                const float at = std::clamp(b[i], 0.0f, 1.0f) * static_cast<float>(n - 1);
                const int k = std::min(static_cast<int>(at), n - 2);
                const float f = at - static_cast<float>(k);
                y[k] += level(i) * (1.0f - f);
                y[k + 1] += level(i) * f;
            }
            break;

        case Op::kRank: {
            std::array<float, kMaxChannels> x;
            std::copy(a, a + len, x.begin());
            const float at = std::clamp(p[0], 0.0f, 1.0f) * static_cast<float>(len - 1);
            const int k = std::min(static_cast<int>(at), std::max(len - 2, 0));
            std::nth_element(x.begin(), x.begin() + k, x.begin() + len);
            const float next = len > 1 ? *std::min_element(x.begin() + k + 1, x.begin() + len) : x[0];
            y[0] = x[static_cast<std::size_t>(k)] + (next - x[static_cast<std::size_t>(k)]) * (at - static_cast<float>(k));
            break;
        }
        case Op::kMean: {
            float sum = 0.0f, all = 1e-9f;
            for (int i = 0; i < len; ++i) sum += level(i), all += in(i);
            y[0] = sum / all;
            break;
        }
        case Op::kLoudest: {
            y[0] = level(0);
            for (int i = 1; i < len; ++i) y[0] = std::max(y[0], level(i));
            break;
        }
        case Op::kWhere:
            unlessSilent(0.5f, [&] {
                int k = 0;
                for (int i = 1; i < len; ++i)
                    if (level(i) > level(k)) k = i;
                float off = 0.0f;
                if (k > 0 && k < len - 1) {
                    const float l = level(k - 1), c = level(k), r = level(k + 1), bend = l - 2.0f * c + r;
                    if (bend < -1e-9f) off = 0.5f * (l - r) / bend;
                }
                return (static_cast<float>(k) + off) / static_cast<float>(std::max(len - 1, 1));
            });
            break;
        case Op::kCentre: unlessSilent(0.5f, [&] { return moments(len, level).mean; }); break;
        case Op::kSpan: unlessSilent(0.0f, [&] { return std::sqrt(moments(len, level).var); }); break;
        case Op::kSkew:
            unlessSilent(0.0f, [&] {
                const Moments q = moments(len, level);
                return q.third / std::pow(std::max(q.var, 1e-5f), 1.5f);
            });
            break;
        case Op::kTail:
            unlessSilent(3.0f, [&] {
                const Moments q = moments(len, level);
                return q.fourth / std::max(q.var * q.var, 1e-9f);
            });
            break;
        case Op::kTilt:
            unlessSilent(0.0f, [&] {
                float all = 0.0f, x = 0.0f, u = 0.0f, xu = 0.0f, uu = 0.0f;
                for (int i = 0; i < len; ++i) {
                    const float g = in(i), t = placeOf(i, len);
                    all += g, x += g * a[i], u += g * t, xu += g * t * a[i], uu += g * t * t;
                }
                return (xu - x * u / all) / std::max(uu - u * u / all, 1e-9f) / std::max(x / all, 1e-6f);
            });
            break;
        case Op::kFlat:
            unlessSilent(0.0f, [&] {
                float all = 1e-9f, sum = 0.0f, logs = 0.0f;
                for (int i = 0; i < len; ++i) {
                    const float x = std::max(a[i], 0.0f) + 1e-3f;
                    all += in(i), sum += in(i) * x, logs += in(i) * std::log(x);
                }
                return std::exp(logs / all) / (sum / all);
            });
            break;
        case Op::kCrest:
            unlessSilent(1.0f, [&] {
                float all = 1e-9f, sum = 1e-9f, top = 0.0f;
                for (int i = 0; i < len; ++i) all += in(i), sum += level(i), top = std::max(top, level(i));
                return top * all / sum;
            });
            break;
        case Op::kEntropy:
            unlessSilent(0.0f, [&] {
                float sum = 1e-9f, e = 0.0f;
                for (int i = 0; i < len; ++i) sum += std::max(level(i), 0.0f);
                for (int i = 0; i < len; ++i) {
                    const float q = std::max(level(i), 0.0f) / sum;
                    if (q > 1e-9f) e -= q * std::log(q);
                }
                return len > 1 ? e / std::log(static_cast<float>(len)) : 0.0f;
            });
            break;
        case Op::kReach:
            unlessSilent(0.5f, [&] {
                float sum = 0.0f, so = 0.0f;
                for (int i = 0; i < len; ++i) sum += std::max(level(i), 0.0f);
                const float want = p[0] * sum;
                for (int i = 0; i < len; ++i) {
                    const float x = std::max(level(i), 0.0f);
                    if (so + x >= want && x > 0.0f) return (static_cast<float>(i) + (want - so) / x) / static_cast<float>(len);
                    so += x;
                }
                return 1.0f;
            });
            break;
        case Op::kPeaks: {
            // Each peak counts by how far it stands above the valleys on both sides, so none pops in or out.
            float count = 0.0f;
            for (int i = 0; i < len; ++i) {
                const float x = level(i);
                if ((i > 0 && level(i - 1) >= x) || (i < len - 1 && level(i + 1) > x)) continue;
                float left = x, right = x;
                for (int k = i - 1; k >= 0 && level(k) <= x; --k) left = std::min(left, level(k));
                for (int k = i + 1; k < len && level(k) <= x; ++k) right = std::min(right, level(k));
                if (i == 0) left = 0.0f;
                if (i == len - 1) right = 0.0f;
                count += std::clamp((x - std::max(left, right)) / p[0], 0.0f, 1.0f);
            }
            y[0] = count;
            break;
        }
        case Op::kSecond:
            unlessSilent(0.0f, [&] {
                const auto q = twoPeaks(len, 3, level);
                return q[1].level / std::max(q[0].level, 1e-6f);
            });
            break;
        case Op::kApart:
            unlessSilent(0.0f, [&] {
                const auto q = twoPeaks(len, 3, level);
                return q[1].at < 0 ? m[0] : static_cast<float>(std::abs(q[0].at - q[1].at)) / static_cast<float>(std::max(len - 1, 1));
            });
            break;
        case Op::kJag:
            unlessSilent(0.0f, [&] {
                float sum = 1e-6f, steps = 0.0f;
                for (int i = 0; i < len; ++i) sum += level(i);
                for (int i = 1; i < len; ++i) steps += std::min(in(i), in(i - 1)) * std::fabs(a[i] - a[i - 1]);
                return steps / sum;
            });
            break;
        // The notes on a circle, wound around it p[0] times: 1 a cluster, 2 tritones, 3 major thirds, 4 minor thirds,
        // 5 fifths, 6 whole tones.
        case Op::kFocus: case Op::kTurn:
            unlessSilent(0.0f, [&] {
                float re = 0.0f, im = 0.0f, sum = 1e-6f;
                for (int i = 0; i < 12; ++i) {
                    const float t = 2.0f * kPi * p[0] * static_cast<float>(i) / 12.0f;
                    re += a[i] * std::cos(t), im += a[i] * std::sin(t), sum += a[i];
                }
                if (node.op == Op::kFocus) return std::hypot(re, im) / sum;
                const float t = std::atan2(im, re) / (2.0f * kPi);
                return t < 0.0f ? t + 1.0f : t;
            });
            break;
        // Five overtones on every line. Two partials beat worst about a quarter of the ear's band apart: Plomp and Levelt's
        // curve as Sethares fits it. The places lie on the scale of A.
        case Op::kRough: {
            constexpr int kParts = 5, kLines = 8;
            std::array<float, kLines * kParts> f, g;
            int parts = 0;
            float sum = 0.0f, all = 1e-4f;
            for (int i = 0; i < std::min(len, kLines); ++i) {
                if (b[i] < 0.02f) continue;
                const float hz = (std::pow(10.0f, (erb(40.0f) + a[i] * (erb(16000.0f) - erb(40.0f))) / 21.4f) - 1.0f) / 0.00437f;
                float strength = b[i];
                for (int h = 1; h <= kParts; ++h, strength *= 0.75f, ++parts) {
                    f[static_cast<std::size_t>(parts)] = hz * static_cast<float>(h);
                    g[static_cast<std::size_t>(parts)] = strength;
                }
            }
            for (std::size_t i = 0; i < static_cast<std::size_t>(parts); ++i) {
                all += g[i] * g[i];
                for (std::size_t k = i + 1; k < static_cast<std::size_t>(parts); ++k) {
                    const float d = 0.24f / (0.0207f * std::min(f[i], f[k]) + 18.96f) * std::fabs(f[i] - f[k]);
                    if (d < 1.6f) sum += std::min(g[i], g[k]) * (std::exp(-3.51f * d) - std::exp(-5.75f * d));
                }
            }
            y[0] = sum / std::sqrt(all);
            break;
        }
        case Op::kPairs:
            unlessSilent(0.0f, [&] {
                float sum = 0.0f, all = 1e-9f;
                for (int i = 0; i < len; ++i) all += level(i) * level(i);
                for (int k = 0; k < node.tableSize; ++k) {
                    const int step = static_cast<int>(std::lround(table[2 * k] * p[0]));
                    float both = 0.0f;
                    for (int i = 0; i < len; ++i) {
                        const int at = len == 12 ? (i + step) % 12 : i + step;
                        if (at < len) both += level(i) * level(at);
                    }
                    sum += table[2 * k + 1] * both;
                }
                return sum / all;
            });
            break;
        case Op::kMatch: case Op::kRoot:
            unlessSilent(0.0f, [&] {
                float xx = 1e-9f, tt = 1e-9f, best = -1.0f;
                int root = 0;
                for (int i = 0; i < 12; ++i) xx += a[i] * a[i];
                for (int k = 0; k < node.tableSize; ++k) tt += table[2 * k + 1] * table[2 * k + 1];
                for (int r = 0; r < 12; ++r) {
                    float xt = 0.0f;
                    for (int k = 0; k < node.tableSize; ++k) xt += table[2 * k + 1] * a[(r + static_cast<int>(table[2 * k]) + 144) % 12];
                    if (xt > best) best = xt, root = r;
                }
                return node.op == Op::kRoot ? static_cast<float>(root) / 12.0f : best / std::sqrt(xx * tt);
            });
            break;
        case Op::kLike: {
            float xx = 1e-9f, tt = 1e-9f, best = 0.0f;
            for (int i = 0; i < len; ++i) xx += a[i] * a[i], tt += table[i] * table[i];
            const int far = static_cast<int>(p[0]);
            for (int k = -far; k <= far; ++k) {
                float xt = 0.0f;
                for (int i = std::max(0, k); i < std::min(len, len + k); ++i) xt += a[i] * table[i - k];
                best = std::max(best, xt);
            }
            y[0] = xx > kSilent ? best / std::sqrt(xx * tt) : 0.0f;
            break;
        }

        case Op::kDiffer: {
            float ab = 0.0f, aa = 1e-9f, bb = 1e-9f;
            for (int i = 0; i < len; ++i) ab += in(i) * a[i] * b[i], aa += in(i) * a[i] * a[i], bb += in(i) * b[i] * b[i];
            y[0] = aa > kSilent && bb > kSilent ? std::max(1.0f - ab / std::sqrt(aa * bb), 0.0f) : 0.0f;
            break;
        }
        // The shift that best turns the past row into this one (least squares on the slope between channels).
        case Op::kSlide: {
            float up = 0.0f, all = 0.0f;
            for (int i = 1; i < len - 1; ++i) {
                const float slope = 0.25f * (a[i + 1] - a[i - 1] + b[i + 1] - b[i - 1]);
                up -= in(i) * slope * (a[i] - b[i]);
                all += in(i) * slope * slope;
            }
            y[0] = std::clamp(up / (all + 1e-3f), -4.0f, 4.0f) / static_cast<float>(std::max(len - 1, 1));
            break;
        }
        case Op::kTogether: {
            const float k = 1.0f - keep(dt, p[0]);
            if (node.fresh) m[0] = a[0], m[1] = b[0], m[2] = m[3] = m[4] = 0.0f;
            const float u = a[0] - m[0], v = b[0] - m[1];
            m[0] += k * u, m[1] += k * v;
            m[2] += k * (u * u - m[2]), m[3] += k * (v * v - m[3]), m[4] += k * (u * v - m[4]);
            y[0] = m[4] / (std::sqrt(m[2] * m[3]) + 2e-4f);
            break;
        }
        // Each against the other as it was a moment ago: whichever the other one repeats came first.
        case Op::kLeads: {
            const float k = 1.0f - keep(dt, p[0]), q = 1.0f - keep(dt, p[1]);
            if (node.fresh) m[0] = m[2] = a[0], m[1] = m[3] = b[0], std::fill(m + 4, m + 9, 0.0f);
            const float u = a[0] - m[0], v = b[0] - m[1], us = m[2] - m[0], vs = m[3] - m[1];
            m[0] += k * u, m[1] += k * v, m[2] += q * (a[0] - m[2]), m[3] += q * (b[0] - m[3]);
            m[4] += k * (u * u - m[4]), m[5] += k * (v * v - m[5]);
            m[6] += k * (us * v - m[6]), m[7] += k * (u * vs - m[7]);
            y[0] = std::clamp(2.0f * (m[6] - m[7]) / (std::sqrt(m[4] * m[5]) + 2e-4f), -1.0f, 1.0f);
            break;
        }
        case Op::kLock: {
            const float k = 1.0f - keep(dt, p[0]);
            float mean = 0.0f, all = 1e-9f, own = 0.0f;
            for (int i = 0; i < len; ++i) mean += level(i), all += in(i);
            mean /= all;
            if (node.fresh) std::copy(a, a + len, m), std::fill(m + len, m + 2 * len, 0.0f), m[2 * len] = mean, m[2 * len + 1] = 0.0f;
            for (int i = 0; i < len; ++i) {
                const float u = a[i] - m[i];
                m[i] += k * u;
                m[len + i] += k * (u * u - m[len + i]);
                own += in(i) * std::sqrt(m[len + i]);
            }
            own /= all;
            const float u = mean - m[2 * len];
            m[2 * len] += k * u;
            m[2 * len + 1] += k * (u * u - m[2 * len + 1]);
            y[0] = own > 1e-3f ? std::clamp(std::sqrt(m[2 * len + 1]) / own, 0.0f, 1.0f) : 0.0f;
            break;
        }
        // One resonator per speed, each ringing for one of its own swings.
        case Op::kMod: {
            const float ratio = std::log(p[1] / p[0]) / static_cast<float>(kRates - 1);
            if (node.fresh) m[0] = a[0], std::fill(m + 1, m + 1 + 2 * kRates + 2, 0.0f);
            m[0] = a[0] + (m[0] - a[0]) * keep(dt, 0.6f / p[0]);
            float top = 0.0f, sum = 1e-12f, at = 0.0f;
            for (int k = 0; k < kRates; ++k) {
                const float hz = p[0] * std::exp(ratio * static_cast<float>(k)), tau = 1.0f / hz;
                const float d = std::exp(-dt / tau), c = std::cos(2.0f * kPi * hz * dt), s = std::sin(2.0f * kPi * hz * dt);
                float &re = m[1 + 2 * k], &im = m[2 + 2 * k];
                const float r = d * (re * c - im * s) + (1.0f - d) * (a[0] - m[0]);
                im = d * (re * s + im * c);
                re = r;
                const float e = re * re + im * im;
                top = std::max(top, e);
                sum += e * e;
                at += e * e * placeOf(k, kRates);
            }
            y[0] = 2.0f * std::sqrt(top);
            if (top > 1e-6f) m[1 + 2 * kRates] = at / sum;
            y[1] = m[1 + 2 * kRates];
            break;
        }
    }
}

}  // namespace geode::sound
