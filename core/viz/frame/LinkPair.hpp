#pragma once
#include <cstddef>
#include <cstdint>
#include <functional>
#include <string>
#include <string_view>
#include <utility>

namespace geode::viz::frame::link::pair {

// Show on a computer's typed path (owner: "Qr with link as pc does not have scanner"). The QR holds the whole
// link, token and all, for a device that scans. A computer instead types a short link with no token in it
// (LinkShare's pairUrl, the page at "/") and then the code the phone's sheet shows; only a right code is answered
// with the token's path, so no stream byte reaches a browser that has not shown the code.
//
// The code: kCodeChars symbols of Crockford's base32 (no I, L, O or U; typed case-free, O read as 0, I and L
// as 1, dashes and spaces ignored), kCodeBytes random bytes from the OS, shown as two groups of three. It is
// single-session: a right code is spent at once and a new one shown. A code lives kCodeLifeMs, then a new one
// replaces it. Guessing is held back by the peer and over all peers. A peer (its IPv4 address, 0 = unknown) has
// kTriesPerPeer wrong tries, then is locked out alone for kLockMs, twice as long each time up to
// kPeerLockMaxMs, until a right try or kPeerForgetMs of quiet. Over all peers: kTriesPerCode wrong tries spend
// a code; a try within kGapMs of the last wrong one is not compared at all; kSpentBeforeLock codes spent within
// kSpentWindowMs lock every try out for kLockMs. One peer's tries never reach that last count, so one device
// cannot lock the others out; a refused try changes nothing. The compare takes the same time whatever was
// typed. Pure; core/tests/link_pair_test.cpp.
//
// What it does not do: the typed code, like the rest of the page, crosses plain http (LinkShare's note), so it
// keeps out whoever has only the short link, not someone reading the Wi-Fi's traffic.

inline constexpr int kCodeChars = 6;
inline constexpr int kCodeBytes = 4;   // 30 bits used, 5 per symbol
inline constexpr int64_t kCodeLifeMs = 5 * 60'000;
inline constexpr int kTriesPerCode = 5;
inline constexpr int64_t kGapMs = 1'000;
inline constexpr int kSpentBeforeLock = 3;
inline constexpr int64_t kLockMs = 60'000;
inline constexpr int64_t kSpentWindowMs = 2 * kLockMs;
inline constexpr int kTriesPerPeer = 5;
inline constexpr int64_t kPeerLockMaxMs = 16 * kLockMs;
inline constexpr int64_t kPeerForgetMs = 2 * kPeerLockMaxMs;
// Peers remembered at once; past them the rest share one count.
inline constexpr int kPeerSlots = 32;
// The longest body a POST on "/pair" may carry: the code typed with room for spaces and dashes.
inline constexpr int64_t kBodyMax = 64;

// HTTP statuses of a try: the token's path follows a 200.
enum Result : int { kPaired = 200, kWrong = 403, kClosed = 404, kThrottled = 429 };

// kCodeChars symbols from kCodeBytes bytes (5 bits each, the low 30 bits, high first).
std::string codeFrom(const uint8_t* bytes);

// The code as the sheet shows it: "ABC-DEF".
std::string display(std::string_view code);

// What was typed, read into kCodeChars symbols; false when it is not exactly kCodeChars of them.
bool normalize(std::string_view typed, char* out);

// typed matches code, in the same time whatever typed holds (its length and where it differs included).
bool codeMatches(std::string_view typed, std::string_view code);

// Fills n bytes from a secure source; false when it cannot.
using Random = std::function<bool(uint8_t*, size_t)>;

class Pairing {
   public:
    explicit Pairing(Random random) : random_(std::move(random)) {}

    // Opens with a new code (a no-op while open); closes and forgets the code.
    void open(int64_t nowMs);
    void close();
    bool isOpen() const { return open_; }

    // The code to show now ("" while closed), a new one once the last has lived kCodeLifeMs.
    std::string code(int64_t nowMs);

    // One typed try from peer: a Result.
    int attempt(uint32_t peer, std::string_view typed, int64_t nowMs);

   private:
    struct Peer {
        uint32_t address = 0;
        int wrong = 0;
        int locks = 0;
        int64_t lastMs = 0;
        int64_t lockedUntilMs = 0;
    };

    void issue(int64_t nowMs);
    Peer& peerFor(uint32_t address, int64_t nowMs);

    Random random_;
    bool open_ = false;
    std::string code_;
    int64_t issuedMs_ = 0;
    int wrong_ = 0;
    int spent_ = 0;
    int64_t spentMs_[kSpentBeforeLock] = {};
    Peer peers_[kPeerSlots + 1];   // the last is the shared one
    bool failed_ = false;
    int64_t lastWrongMs_ = 0;
    int64_t lockedUntilMs_ = 0;
};

}  // namespace geode::viz::frame::link::pair
