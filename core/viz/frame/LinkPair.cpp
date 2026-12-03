#include "viz/frame/LinkPair.hpp"

namespace geode::viz::frame::link::pair {

namespace {

constexpr char kAlphabet[] = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";

// A typed character as a code symbol, 0 for a separator to skip, -1 for anything else.
int symbol(char c) {
    if (c == '-' || c == ' ') return 0;
    if (c >= 'a' && c <= 'z') c = static_cast<char>(c - 32);
    if (c == 'O') c = '0';
    if (c == 'I' || c == 'L') c = '1';
    for (const char* a = kAlphabet; *a; ++a)
        if (*a == c) return c;
    return -1;
}

}  // namespace

std::string codeFrom(const uint8_t* bytes) {
    uint64_t bits = 0;
    for (int i = 0; i < kCodeBytes; ++i) bits = (bits << 8) | bytes[i];
    std::string code(kCodeChars, '0');
    for (int i = 0; i < kCodeChars; ++i) code[i] = kAlphabet[(bits >> (5 * (kCodeChars - 1 - i))) & 31u];
    return code;
}

std::string display(std::string_view code) {
    if (code.size() != static_cast<size_t>(kCodeChars)) return std::string(code);
    std::string out(code.substr(0, kCodeChars / 2));
    out += '-';
    out += code.substr(kCodeChars / 2);
    return out;
}

bool normalize(std::string_view typed, char* out) {
    int n = 0;
    for (char c : typed) {
        const int s = symbol(c);
        if (s < 0) return false;
        if (s == 0) continue;
        if (n == kCodeChars) return false;
        out[n++] = static_cast<char>(s);
    }
    return n == kCodeChars;
}

bool codeMatches(std::string_view typed, std::string_view code) {
    char got[kCodeChars] = {};
    const bool read = normalize(typed, got);
    unsigned diff = code.size() == static_cast<size_t>(kCodeChars) ? 0u : 1u;
    for (int i = 0; i < kCodeChars; ++i) {
        const unsigned want = i < static_cast<int>(code.size()) ? static_cast<unsigned char>(code[i]) : 0u;
        diff |= static_cast<unsigned char>(got[i]) ^ want;
    }
    return read && diff == 0;
}

void Pairing::issue(int64_t nowMs) {
    uint8_t bytes[kCodeBytes];
    if (!random_ || !random_(bytes, sizeof bytes)) {
        close();
        return;
    }
    code_ = codeFrom(bytes);
    issuedMs_ = nowMs;
    wrong_ = 0;
}

void Pairing::open(int64_t nowMs) {
    if (open_) return;
    open_ = true;
    issue(nowMs);
}

void Pairing::close() {
    open_ = false;
    code_.assign(code_.size(), '\0');
    code_.clear();
    wrong_ = 0;
    spent_ = 0;
    failed_ = false;
    lastWrongMs_ = 0;
    lockedUntilMs_ = 0;
    for (Peer& peer : peers_) peer = Peer();
}

Pairing::Peer& Pairing::peerFor(uint32_t address, int64_t nowMs) {
    Peer& shared = peers_[kPeerSlots];
    if (address == 0) return shared;
    Peer* free = nullptr;
    for (int i = 0; i < kPeerSlots; ++i) {
        Peer& peer = peers_[i];
        if (peer.address == address) return peer;
        const bool idle = peer.address == 0 || (nowMs >= peer.lockedUntilMs && nowMs - peer.lastMs >= kPeerForgetMs);
        if (idle && !free) free = &peer;
    }
    if (!free) return shared;
    *free = Peer();
    free->address = address;
    return *free;
}

std::string Pairing::code(int64_t nowMs) {
    if (!open_) return {};
    if (nowMs - issuedMs_ >= kCodeLifeMs) issue(nowMs);
    return open_ ? code_ : std::string();
}

int Pairing::attempt(uint32_t address, std::string_view typed, int64_t nowMs) {
    if (!open_) return kClosed;
    if (nowMs < lockedUntilMs_) return kThrottled;
    Peer& peer = peerFor(address, nowMs);
    if (nowMs < peer.lockedUntilMs) return kThrottled;
    if (failed_ && nowMs - lastWrongMs_ < kGapMs) return kThrottled;
    failed_ = true;
    lastWrongMs_ = nowMs;
    peer.lastMs = nowMs;
    if (nowMs - issuedMs_ >= kCodeLifeMs) {
        // The code on the sheet has already moved on: a new one, and this try is not counted against it.
        issue(nowMs);
        return open_ ? kWrong : kClosed;
    }
    if (codeMatches(typed, code_)) {
        failed_ = false;
        spent_ = 0;
        peer = Peer();
        issue(nowMs);
        return kPaired;
    }
    if (++peer.wrong >= kTriesPerPeer) {
        peer.wrong = 0;
        int64_t lock = kLockMs;
        for (int i = 0; i < peer.locks && lock < kPeerLockMaxMs; ++i) lock *= 2;
        ++peer.locks;
        peer.lockedUntilMs = nowMs + (lock < kPeerLockMaxMs ? lock : kPeerLockMaxMs);
    }
    if (++wrong_ >= kTriesPerCode) {
        issue(nowMs);
        // Spent codes count toward the lock only while kSpentBeforeLock of them fall inside the window.
        for (int i = kSpentBeforeLock - 1; i > 0; --i) spentMs_[i] = spentMs_[i - 1];
        spentMs_[0] = nowMs;
        if (++spent_ >= kSpentBeforeLock && nowMs - spentMs_[kSpentBeforeLock - 1] < kSpentWindowMs) {
            spent_ = 0;
            lockedUntilMs_ = nowMs + kLockMs;
        }
    }
    return open_ ? kWrong : kClosed;
}

}  // namespace geode::viz::frame::link::pair
