// Host-side checks for core/viz/frame/LinkPair and the typed path of LinkShare and LinkPage: a computer with no
// scanner opens the short link and types the code the phone shows. Built and run by CI ("Native host tests" in
// .github/workflows/native-host-tests.yml).
//
// What is pinned: the code (Crockford base32 from the OS's random bytes, typed case-free with separators, the
// compare's full loop); one code per session, spent by a right try; its lifetime; a peer's own gap after a wrong
// try and its own lock-out, which no number of other addresses can add to (#1545); a closed pairing; the routes off the token (the page, its script, the style,
// POST /pair; nothing of the stream, the token's routes unchanged); their heads; the page's files; the short link
// and the token's path; and the C ABI on the OS's random.
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <set>
#include <string>
#include <string_view>

#include "api/geode_api.h"
#include "viz/frame/LinkPage.hpp"
#include "viz/frame/LinkPair.hpp"
#include "viz/frame/LinkShare.hpp"

namespace share = geode::viz::frame::link;
namespace pairing = geode::viz::frame::link::pair;
using share::Resource;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

bool has(const std::string& s, const char* part) { return s.find(part) != std::string::npos; }

const std::string kToken = "0123456789abcdef0123456789abcdef";

// A stand-in for the OS's random: a counter, so every code is known in advance and differs from the last.
constexpr uint32_t kLaptop = 0xC0A80128u, kOther = 0xC0A80129u, kThird = 0xC0A8012Au;

struct Counter {
    uint8_t next = 1;
    bool fail = false;
    bool operator()(uint8_t* out, size_t n) {
        if (fail) return false;
        for (size_t i = 0; i < n; ++i) out[i] = next++;
        return true;
    }
};

void testCode() {
    const uint8_t zeros[4] = {0, 0, 0, 0};
    const uint8_t ones[4] = {0xFF, 0xFF, 0xFF, 0xFF};
    const uint8_t mixed[4] = {0x02, 0x21, 0x90, 0xA6};
    check(pairing::codeFrom(zeros) == "000000", "all-zero bytes");
    check(pairing::codeFrom(ones) == "ZZZZZZ", "all-one bytes");
    check(pairing::codeFrom(mixed) == "123456", "5 bits a symbol, high bits first");
    check(pairing::display("ABC234") == "ABC-234", "shown as two groups of three");
    for (int b = 0; b < 256; ++b) {
        const uint8_t bytes[4] = {static_cast<uint8_t>(b), static_cast<uint8_t>(b * 7), static_cast<uint8_t>(b * 13),
                                  static_cast<uint8_t>(b * 29)};
        const std::string c = pairing::codeFrom(bytes);
        bool clean = c.size() == static_cast<size_t>(pairing::kCodeChars);
        for (char ch : c) clean = clean && ch != 'I' && ch != 'L' && ch != 'O' && ch != 'U';
        check(clean, "six symbols, never I, L, O or U");
        check(pairing::codeMatches(c, c) && pairing::codeMatches(pairing::display(c), c), "a code matches itself, dash or not");
    }

    char out[pairing::kCodeChars];
    check(pairing::normalize("abc-234", out) && std::memcmp(out, "ABC234", 6) == 0, "typed lowercase");
    check(pairing::normalize(" A B C 2 3 4 ", out), "spaces skipped");
    check(pairing::normalize("oOiIlL", out) && std::memcmp(out, "001111", 6) == 0, "O read as 0, I and L as 1");
    check(!pairing::normalize("ABC23", out) && !pairing::normalize("ABC2345", out) && !pairing::normalize("", out),
          "exactly six symbols");
    check(!pairing::normalize("ABC-23U", out) && !pairing::normalize("ABC_234", out) && !pairing::normalize("ABC\n234", out),
          "anything else refuses the whole");
    check(!pairing::normalize("ABC234\xC3\xA9", out), "non-ASCII refuses it");

    check(!pairing::codeMatches("ABC235", "ABC234") && !pairing::codeMatches("BBC234", "ABC234"), "first or last differs");
    check(!pairing::codeMatches("", "ABC234") && !pairing::codeMatches("ABC", "ABC234"), "short never matches");
    check(!pairing::codeMatches("", "") && !pairing::codeMatches("ABC234", ""), "no code never matches");
    check(!pairing::codeMatches("ABC234ABC234", "ABC234"), "a repeat never matches");
}

void testSession() {
    Counter random;
    pairing::Pairing p([&random](uint8_t* out, size_t n) { return random(out, n); });
    check(!p.isOpen() && p.code(0).empty(), "closed: no code");
    check(p.attempt(kLaptop, "000000", 0) == pairing::kClosed, "closed: 404");
    p.open(1'000);
    const std::string first = p.code(1'000);
    check(p.isOpen() && first.size() == static_cast<size_t>(pairing::kCodeChars), "open: a code");
    p.open(2'000);
    check(p.code(2'000) == first, "opening again keeps the code");

    check(p.attempt(kLaptop, pairing::display(first), 3'000) == pairing::kPaired, "the right code pairs");
    const std::string second = p.code(3'000);
    check(!second.empty() && second != first, "a right code is spent at once: a new one shows");
    check(p.attempt(kLaptop, first, 5'000) == pairing::kWrong, "the spent code no longer pairs");

    // Lifetime: the code moves on, and the sheet's new one pairs.
    pairing::Pairing q([&random](uint8_t* out, size_t n) { return random(out, n); });
    q.open(0);
    const std::string early = q.code(0);
    check(q.code(pairing::kCodeLifeMs - 1) == early, "a code lives its lifetime");
    const std::string later = q.code(pairing::kCodeLifeMs);
    check(later != early, "then a new one replaces it");
    check(q.attempt(kLaptop, early, pairing::kCodeLifeMs + 10) == pairing::kWrong, "the old one is wrong");
    check(q.attempt(kLaptop, later, pairing::kCodeLifeMs + 10 + pairing::kGapMs) == pairing::kPaired, "the new one pairs");

    // A try at an expired code, with no read of the code between: a new one, the try not counted.
    pairing::Pairing r([&random](uint8_t* out, size_t n) { return random(out, n); });
    r.open(0);
    const std::string stale = r.code(0);
    check(r.attempt(kLaptop, stale, pairing::kCodeLifeMs) == pairing::kWrong, "an expired code is wrong");
    check(r.code(pairing::kCodeLifeMs) != stale, "and replaced");

    p.close();
    check(!p.isOpen() && p.code(10'000).empty() && p.attempt(kLaptop, second, 10'000) == pairing::kClosed, "closed again: nothing pairs");
}

void testLimits() {
    Counter random;
    pairing::Pairing p([&random](uint8_t* out, size_t n) { return random(out, n); });
    p.open(0);
    const std::string code = p.code(0);
    int64_t t = 10'000;
    check(p.attempt(kLaptop, "ZZZZZZ", t) == pairing::kWrong, "a wrong try: 403");
    check(p.attempt(kLaptop, code, t + pairing::kGapMs - 1) == pairing::kThrottled, "even the right code waits out the gap");
    check(p.code(t) == code, "a throttled try is not compared or counted");
    check(p.attempt(kOther, "ZZZZZZ", t + pairing::kGapMs - 1) == pairing::kWrong, "the gap is the peer's own: another's try is compared");
    t += pairing::kGapMs;
    for (int i = 1; i < pairing::kTriesPerPeer; ++i, t += pairing::kGapMs) check(p.attempt(kLaptop, "ZZZZZZ", t) == pairing::kWrong, "wrong");
    check(p.code(t) == code, "wrong tries never spend the code the sheet shows");
    check(p.attempt(kLaptop, code, t) == pairing::kThrottled, "they lock out the peer that made them");
    check(p.attempt(kThird, code, t) == pairing::kPaired, "and nobody else");

    // Guessing at the fastest pace allowed, from one address, a few, or every address of a /24: each address
    // gets its own tries and its own doubling lock, and no more.
    for (uint32_t addresses : {1u, 3u, 254u}) {
        pairing::Pairing g([&random](uint8_t* out, size_t n) { return random(out, n); });
        g.open(0);
        int minute = 0, hour = 0;
        uint32_t turn = 0;
        for (int64_t ms = 0; ms < 3'600'000; ms += 50) {
            if (g.attempt(0xC0A80101u + turn++ % addresses, "ZZZZZZ", ms) != pairing::kWrong) continue;
            ++hour;
            if (ms < 60'000) ++minute;
        }
        const int peers = static_cast<int>(addresses);
        check(minute <= peers * pairing::kTriesPerPeer, "in a minute at most each address's tries before its lock");
        check(hour <= peers * pairing::kTriesPerPeer * 8, "over an hour a handful of compares an address");
    }

    // No secure random: closed, never a guessable code.
    Counter broken;
    broken.fail = true;
    pairing::Pairing b([&broken](uint8_t* out, size_t n) { return broken(out, n); });
    b.open(0);
    check(!b.isOpen() && b.code(0).empty() && b.attempt(kLaptop, "000000", 0) == pairing::kClosed, "no random: closed");
    pairing::Pairing none(nullptr);
    none.open(0);
    check(!none.isOpen(), "no source at all: closed");
}

// One device on the Wi-Fi guessing as fast as it can never keeps another from pairing.
void testOnePeerCannotLockOthers() {
    Counter random;
    pairing::Pairing p([&random](uint8_t* out, size_t n) { return random(out, n); });
    p.open(0);
    int64_t t = 1'000;
    for (int i = 0; i < pairing::kTriesPerPeer; ++i, t += pairing::kGapMs) check(p.attempt(kOther, "ZZZZZZ", t) == pairing::kWrong, "its tries");
    const int64_t lockedAt = t - pairing::kGapMs;
    check(p.attempt(kOther, p.code(t), t) == pairing::kThrottled, "then it is locked out, even with the right code");
    check(p.attempt(kOther, "ZZZZZZ", lockedAt + pairing::kLockMs - 1) == pairing::kThrottled, "for its whole lock");
    check(p.attempt(kLaptop, p.code(t), t) == pairing::kPaired, "another peer pairs at once");
    check(p.attempt(kOther, "ZZZZZZ", lockedAt + pairing::kLockMs) == pairing::kWrong, "its lock ends");

    // A whole hour of it, a try every 100 ms: the other peer's code pairs whenever it is typed, at worst
    // a gap later, and the attacker's own lock grows.
    pairing::Pairing h([&random](uint8_t* out, size_t n) { return random(out, n); });
    h.open(0);
    int compared = 0, paired = 0, late = 0, codes = 0;
    std::string shown = h.code(0);
    for (int64_t ms = 0; ms < 3'600'000; ms += 100) {
        if (h.attempt(kOther, "ZZZZZZ", ms) == pairing::kWrong) ++compared;
        const std::string code = h.code(ms);
        if (code != shown) ++codes;
        shown = code;
        if (ms % 20'000 != 10'000) continue;
        int status = h.attempt(kLaptop, code, ms + 50);
        if (status == pairing::kThrottled) {
            ++late;
            status = h.attempt(kLaptop, h.code(ms + 50), ms + 50 + pairing::kGapMs);
        }
        if (status == pairing::kPaired) ++paired;
        shown = h.code(ms + 50 + pairing::kGapMs);
    }
    check(paired == 180 && late == 0, "every one of the other peer's tries pairs, at once");
    check(compared <= pairing::kTriesPerPeer * 8, "the attacker's lock doubles: a handful of compares in the hour");
    check(codes <= 12, "and the shown code changes with its lifetime alone");

    // More peers than are remembered share one count: the table cannot be flooded into forgetting a lock.
    pairing::Pairing f([&random](uint8_t* out, size_t n) { return random(out, n); });
    f.open(0);
    int wrongs = 0;
    const uint32_t flood = 4 * static_cast<uint32_t>(pairing::kPeerSlots);
    for (t = 0; t < 2 * pairing::kTriesPerPeer * pairing::kGapMs; t += pairing::kGapMs)
        for (uint32_t a = 1; a <= flood; ++a)
            if (f.attempt(0x0A000000u + a, "ZZZZZZ", t) == pairing::kWrong) ++wrongs;
    check(wrongs == pairing::kTriesPerPeer * (pairing::kPeerSlots + 1),
          "many addresses: the remembered ones their own tries, the rest one peer's tries between them");
    check(f.attempt(0x0A000001u, f.code(t), t) == pairing::kThrottled && f.attempt(0x0A000000u + flood, f.code(t), t) == pairing::kThrottled,
          "and the flood made it forget no lock");

    // An unknown peer (0) is counted as one.
    pairing::Pairing z([&random](uint8_t* out, size_t n) { return random(out, n); });
    z.open(0);
    t = 0;
    for (int i = 0; i < pairing::kTriesPerPeer; ++i, t += pairing::kGapMs) z.attempt(0, "ZZZZZZ", t);
    check(z.attempt(0, z.code(t), t) == pairing::kThrottled && z.attempt(kThird, z.code(t), t) == pairing::kPaired,
          "unknown peers lock out together, a known one still pairs");
}

// Several devices on the Wi-Fi guessing together (#1545). A try is let in by its address alone, so the counts
// their tries feed are their own: three addresses once spent three codes between them and locked every try out,
// and five wrong tries from anywhere replaced the code a person was still typing.
void testManyPeersCannotLockOthers() {
    Counter random;
    for (uint32_t attackers : {2u, 3u, 16u, 250u}) {
        pairing::Pairing p([&random](uint8_t* out, size_t n) { return random(out, n); });
        p.open(0);
        std::string shown = p.code(0);
        int paired = 0, refused = 0, compared = 0;
        bool held = true;
        // Four minutes (inside one code's life) of every attacker trying ten times a second; every 10 s the
        // laptop types what the sheet shows.
        for (int64_t ms = 0; ms < 240'000; ms += 100) {
            for (uint32_t a = 0; a < attackers; ++a) {
                const int status = p.attempt(0xC0A80201u + a, "ZZZZZZ", ms);
                if (status == pairing::kWrong) ++compared;
                if (status != pairing::kWrong && status != pairing::kThrottled) held = false;
            }
            if (ms % 10'000 != 5'000) continue;
            if (p.code(ms) != shown) held = false;
            if (p.attempt(kLaptop, shown, ms) == pairing::kPaired) {
                ++paired;
            } else {
                ++refused;
            }
            shown = p.code(ms);   // a right try spends the code: the next one to type
        }
        check(held, "wrong tries from many addresses never replace the shown code");
        check(paired == 24 && refused == 0, "the code on the sheet pairs every time, whatever the others try");
        check(compared <= static_cast<int>(attackers) * pairing::kTriesPerPeer * 3, "each attacker is locked out on its own count");
    }

    // The same through the C ABI's process-wide pairing, as POST /pair reaches it from LiveServer.
    geode_link_pair_open(1, 0);
    char shown[16] = {};
    char path[GEODE_LINK_TOKEN_CHARS + 3] = {};
    check(geode_link_pair_code(0, shown, sizeof shown) > 0, "the C ABI's code");
    int64_t t = 0;
    for (int round = 0; round < 3 * pairing::kTriesPerPeer; ++round, t += pairing::kGapMs)
        for (uint32_t a = 0; a < 8; ++a) geode_link_pair_try(0xC0A80101u + a, "ZZZ-ZZZ", t, kToken.c_str(), path, sizeof path);
    char now[16] = {};
    geode_link_pair_code(t, now, sizeof now);
    check(std::strcmp(now, shown) == 0, "C ABI: eight addresses' wrong tries leave the code as shown");
    check(geode_link_pair_try(0xC0A80101u, shown, t, kToken.c_str(), path, sizeof path) == pairing::kThrottled,
          "C ABI: each of them is locked out");
    check(geode_link_pair_try(kLaptop, shown, t, kToken.c_str(), path, sizeof path) == pairing::kPaired &&
              path == "/" + kToken + "/",
          "C ABI: a ninth address pairs at once");
    geode_link_pair_open(0, 0);
}

share::Route get(const std::string& target, const char* method = "GET") { return share::route(method, target, kToken); }

void testRoutes() {
    check(get("/").status == 200 && get("/").resource == Resource::PairPage, "the typed page at /");
    check(get("/?x=1").resource == Resource::PairPage && get("/#k").resource == Resource::PairPage, "a query or fragment ignored");
    check(get("/?" + kToken + "/").resource == Resource::PairPage, "a token in a query is not a path");
    check(get("/pair.js").status == 200 && get("/pair.js").resource == Resource::PairScript, "its script");
    check(get("/player.css").status == 200 && get("/player.css").resource == Resource::Style, "the shared style");
    check(get("/", "HEAD").status == 200 && get("/pair.js", "HEAD").status == 200, "HEAD reads");
    check(get("/pair", "POST").status == 200 && get("/pair", "POST").resource == Resource::Pair, "POST the code");
    check(get("/pair").status == 405 && get("/pair", "OPTIONS").status == 405 && get("/pair", "post").status == 405,
          "the code by POST alone");
    check(get("/", "POST").status == 405 && get("/pair.js", "OPTIONS").status == 405, "the page takes no POST or preflight");
    const char* offToken[] = {"/index.html", "/player.js", "/index.m3u8", "/live.m3u8", "/init.mp4", "/seg1.m4s",
                              "/stream.mp4", "/rtc", "/pair/", "/pair.js/", "/PAIR", "/pair.html", "/pairs", "//"};
    for (const char* t : offToken) check(get(t).status == 404 && get(t, "POST").status == 404, "nothing of the stream off the token");
    check(share::route("GET", "/", "").status == 404 && share::route("POST", "/pair", "ABC").status == 404,
          "no valid token: nothing at all");

    const std::string t = "/" + kToken;
    check(get(t + "/").resource == Resource::Page && get(t + "/stream.mp4").resource == Resource::Stream &&
              get(t + "/rtc", "POST").status == 200,
          "the token's routes are as before");
    check(get(t + "/pair", "POST").status == 404 && get(t + "/pair.js").status == 404, "the typed path is not under the token");
}

void testHeads() {
    const std::string page = share::responseHead(200, Resource::PairPage, 100, kToken);
    check(has(page, "Content-Type: text/html; charset=utf-8\r\n") && has(page, "Content-Security-Policy: default-src 'none';") &&
              has(page, "X-Frame-Options: DENY\r\n"),
          "the typed page: html under the page's CSP, not framed");
    check(!has(page, "Access-Control") && !has(page, kToken.c_str()), "no CORS, no token");
    check(has(share::responseHead(200, Resource::PairScript, 1, kToken), "Content-Type: text/javascript; charset=utf-8\r\n"),
          "script type");
    const std::string paired = share::responseHead(200, Resource::Pair, 34, kToken);
    check(has(paired, "Content-Type: text/plain; charset=utf-8\r\n") && has(paired, "Content-Length: 34\r\n") &&
              has(paired, "Cache-Control: no-store\r\n") && has(paired, "Referrer-Policy: no-referrer\r\n") &&
              !has(paired, "Access-Control"),
          "a right code: plain text, never cached, no CORS");
    const std::string wrong = share::responseHead(403, Resource::Pair, 0, kToken);
    check(wrong.rfind("HTTP/1.1 403 Forbidden\r\n", 0) == 0 && has(wrong, "Content-Length: 0\r\n") && !has(wrong, "\r\nContent-Type:"),
          "a wrong code: 403, no body");
    const std::string slow = share::responseHead(429, Resource::Pair, 0, kToken);
    check(slow.rfind("HTTP/1.1 429 Too Many Requests\r\n", 0) == 0 && has(slow, "Retry-After: 2\r\n"), "too soon: 429");
    check(has(share::responseHead(405, Resource::Pair, 0, kToken), "Allow: POST\r\n"), "405 on /pair: POST");
    check(has(share::responseHead(405, Resource::PairPage, 0, kToken), "Allow: GET, HEAD\r\n"), "405 on the page: GET, HEAD");

    char head[1024];
    check(geode_link_response_head(200, GEODE_LINK_PAIR, 3, kToken.c_str(), head, sizeof head) > 0 &&
              std::string(head) == share::responseHead(200, Resource::Pair, 3, kToken),
          "abi: the head");
    int resource = -1;
    int64_t sequence = 0;
    check(geode_link_route("POST", "/pair", kToken.c_str(), &resource, &sequence) == 200 && resource == GEODE_LINK_PAIR,
          "abi: the route");
}

void testPage() {
    const std::string html(share::kPairHtml), js(share::kPairJs);
    check(has(html, "<script src=\"pair.js\" defer></script>") && has(html, "<link rel=\"stylesheet\" href=\"player.css\">"),
          "the page loads its own two files");
    check(html.find("<script>") == std::string::npos && !has(html, "<style") && !has(html, "style=") && !has(html, " on"),
          "no inline script, style or handler");
    for (const std::string* s : {&html, &js}) {
        check(!has(*s, "http://") && !has(*s, "https://") && !has(*s, "//cdn") && !has(*s, "url("), "nothing off the phone");
        check(!has(*s, "eval(") && !has(*s, "innerHTML") && !has(*s, "document.write") && !has(*s, "new Function"),
              "no eval or HTML injection");
        check(!has(*s, "m3u8") && !has(*s, "stream.mp4") && !has(*s, "rtc"), "nothing of the stream");
    }
    check(has(js, "fetch('pair'") && has(js, "method: 'POST'") && has(js, "credentials: 'omit'") && has(js, "cache: 'no-store'"),
          "the code is POSTed, nothing cached or sent besides");
    check(has(js, "/^\\/[0-9a-f]{32}\\/$/") && has(js, "location.replace(path)"), "only a token's path is opened");
    check(has(std::string(share::kPageCss), "#code") && has(std::string(share::kPageCss), "#go"), "the style has the form");

    size_t size = 0;
    check(geode_link_asset(GEODE_LINK_PAIR_PAGE, &size) && size == html.size(), "abi: the page");
    check(geode_link_asset(GEODE_LINK_PAIR_SCRIPT, &size) && size == js.size(), "abi: the script");
    check(geode_link_asset(GEODE_LINK_PAIR, &size) == nullptr, "abi: the POST has no asset");
}

void testUrls() {
    const uint32_t addr = 192u << 24 | 168u << 16 | 1u << 8 | 100u;
    check(share::pairUrl(addr, 41234) == "http://3232235876:41234/", "the short link: the host as one number, no token");
    check(share::pairUrl(0, 41234).empty() && share::pairUrl(addr, 0).empty() && share::pairUrl(addr, 65536).empty(),
          "nothing for no address or a bad port");
    check(share::pairUrl(addr, 41234).size() < share::shareUrl(addr, 41234, kToken).size(), "shorter than the QR's link");
    check(share::pairedPath(kToken) == "/" + kToken + "/", "a right code's answer: the token's path");
    check(share::pairedPath("ABC").empty() && share::pairedPath("").empty(), "never for a malformed token");
    char out[64];
    check(geode_link_pair_url(addr, 41234, out, sizeof out) == 24 && std::string(out) == "http://3232235876:41234/", "abi: the link");
}

void testAbi() {
    char code[32];
    char path[64];
    geode_link_pair_open(0, 0);
    check(geode_link_pair_code(0, code, sizeof code) == 0 && code[0] == '\0', "abi: closed, no code");
    check(geode_link_pair_try(kLaptop, "000000", 0, kToken.c_str(), path, sizeof path) == 404, "abi: closed, 404");
    geode_link_pair_open(1, 1'000);
    check(geode_link_pair_code(1'000, code, sizeof code) == 7 && code[3] == '-', "abi: a code from the OS's random, shown ABC-DEF");
    const std::string first = code;
    check(geode_link_pair_code(1'000, nullptr, 0) == 7, "abi: size query");
    check(geode_link_pair_try(kLaptop, first.c_str(), 2'000, kToken.c_str(), path, 10) == 404, "abi: no room for the path, no try");
    check(geode_link_pair_try(kLaptop, first.c_str(), 2'000, "ABC", path, sizeof path) == 404, "abi: a malformed token, no try");
    check(geode_link_pair_try(kLaptop, first.c_str(), 2'000, kToken.c_str(), path, sizeof path) == 200 && std::string(path) == "/" + kToken + "/",
          "abi: the shown code pairs and gets the token's path");
    geode_link_pair_code(2'000, code, sizeof code);
    check(first != code, "abi: then a new code");
    check(geode_link_pair_try(kLaptop, first.c_str(), 3'000, kToken.c_str(), path, sizeof path) == 403 && path[0] == '\0',
          "abi: the spent code is wrong, no path");
    check(geode_link_pair_try(kLaptop, nullptr, 3'500, kToken.c_str(), path, sizeof path) == 429, "abi: too soon after a wrong try");
    std::set<std::string> seen;
    for (int i = 0; i < 64; ++i) {
        geode_link_pair_open(0, 0);
        geode_link_pair_open(1, 0);
        geode_link_pair_code(0, code, sizeof code);
        seen.insert(code);
    }
    check(seen.size() >= 60, "abi: each session a fresh code");
    geode_link_pair_open(0, 0);
    check(geode_link_pair_code(0, code, sizeof code) == 0, "abi: closed again");
}

}  // namespace

int main() {
    testCode();
    testSession();
    testLimits();
    testOnePeerCannotLockOthers();
    testManyPeersCannotLockOthers();
    testRoutes();
    testHeads();
    testPage();
    testUrls();
    testAbi();
    if (failures) {
        std::printf("%d failure(s)\n", failures);
        return 1;
    }
    std::printf("link_pair_test: all passed\n");
    return 0;
}
