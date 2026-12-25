// Host-side checks for the charset of an unlabelled text file (core/library/CodePage): lyrics and playlists written on
// a PC in its own code page, the byte order marks and a damaged UTF-8 file. Built and run by CI ("Native host tests").
#include <cstdio>
#include <string>
#include <string_view>

#include "api/geode_api.h"

namespace {

int failures = 0;

void reads(std::string_view expected, const char* what, const std::string& text) {
    const char* got = geode_text_code_page(text.data(), static_cast<int>(text.size()));
    if (got != expected) {
        std::printf("FAIL: %s: %s, not %.*s\n", what, got, static_cast<int>(expected.size()), expected.data());
        ++failures;
    }
}

void aPcsOwnCodePage() {
    reads("windows-31j", "Japanese lyrics",
          "[00:01.00]\x96\xe9\x8b\xf3\x82\xc9\x90\xaf\x82\xaa\x8c\xf5\x82\xe9\n"
          "[00:05.00]\x8cN\x82\xcc\x90\xba\x82\xaa\x95\xb7\x82\xb1\x82\xa6\x82\xe9\n"
          "[00:09.50]\x82\xc7\x82\xb1\x82\xdc\x82\xc5\x82\xe0\x95\xe0\x82\xa2\x82\xc4\x82\xa2\x82\xad");
    reads("windows-31j", "a Japanese playlist",
          "#EXTM3U\n"
          "#EXTINF:200,\x89" "F\x91\xbd\x93" "c\x83q\x83J\x83\x8b - \x8d\xf7\x97\xac\x82\xb5\n"
          "\x89\xb9\x8ay\\\x89" "F\x91\xbd\x93" "c\x83q\x83J\x83\x8b\\\x8d\xf7\x97\xac\x82\xb5.mp3\n");
    reads("GB18030", "Chinese lyrics",
          "[00:01.00]\xce\xd2\xd4\xda\xd5\xe2\xc0\xef\xb5\xc8\xc4\xe3\n"
          "[00:05.00]\xd2\xb9\xbf\xd5\xd6\xd0\xd7\xee\xc1\xc1\xb5\xc4\xd0\xc7\n"
          "[00:09.50]\xbd\xf1\xcc\xec\xb5\xc4\xb7\xe7\xba\xdc\xb4\xf3");
    reads("GB18030", "a Chinese playlist",
          "#EXTM3U\n"
          "#EXTINF:269,\xd6\xdc\xbd\xdc\xc2\xd7 - \xc7\xe7\xcc\xec\n"
          "\xd2\xf4\xc0\xd6\\\xd6\xdc\xbd\xdc\xc2\xd7\\\xc7\xe7\xcc\xec.mp3\n");
    reads("Big5", "Taiwanese lyrics",
          "[00:01.00]\xa7\xda\xa6" "b\xb3o\xb8\xcc\xb5\xa5\xa7" "A\n"
          "[00:05.00]\xa9]\xaa\xc5\xa4\xa4\xb3\xcc\xabG\xaa\xba\xacP\n"
          "[00:09.50]\xa4\xb5\xa4\xd1\xaa\xba\xad\xb7\xab\xdc\xa4j");
    reads("windows-949", "Korean lyrics",
          "[00:01.00]\xbb\xe7\xb6\xfb\xc7\xd8 \xb1\xd7\xb4\xeb\xb8\xb8\xc0\xbb\n"
          "[00:05.00]\xb9\xe3\xc7\xcf\xb4\xc3\xc0\xc7 \xba\xb0");
    reads("windows-1251", "Russian lyrics",
          "[00:01.00]\xdf \xef\xee\xec\xed\xfe \xf7\xf3\xe4\xed\xee\xe5 \xec\xe3\xed\xee\xe2\xe5\xed\xfc\xe5\n"
          "[00:05.00]\xcf\xe5\xf0\xe5\xe4\xee \xec\xed\xee\xe9 \xff\xe2\xe8\xeb\xe0\xf1\xfc \xf2\xfb");
    reads("windows-1251", "a Ukrainian line", "\xca\xe8\xbf\xe2 \xec\xee\xba \xec\xb3\xf1\xf2\xee");
    reads("windows-1251", "a Russian playlist",
          "#EXTM3U\n"
          "#EXTINF:200,\xca\xe8\xed\xee - \xc3\xf0\xf3\xef\xef\xe0 \xea\xf0\xee\xe2\xe8\n"
          "\xcc\xf3\xe7\xfb\xea\xe0\\\xca\xe8\xed\xee\\\xc3\xf0\xf3\xef\xef\xe0 \xea\xf0\xee\xe2\xe8.mp3\n");
    reads("windows-1252", "a few accents in a playlist",
          "#EXTM3U\n"
          "#EXTINF:200,Beyonc\xe9 - D\xe9j\xe0 Vu\n"
          "Music\\Beyonc\xe9\\D\xe9j\xe0 Vu.mp3\n");
    reads("windows-1252", "curly quotes",
          "[00:01.00]Don\x92t stop, I\x92m on my way\n"
          "[00:05.00]\x93Hey\x94 \x96 she said");
    reads("windows-1252", "French lyrics",
          "[00:01.00]L\xe0-bas, o\xf9 le ciel dort\n"
          "[00:05.00]Une for\xeat cr\xe9\xe9" "e d\x92\xe9t\xe9s pass\xe9s");
    reads("windows-31j", "names in kanji alone",
          "#EXTM3U\n"
          "\x95\xc4\x92\xc3\x8c\xba\x8e" "t - \x8a\xb4\x93" "d.mp3\n");
    reads("windows-1252", "accents side by side, in a Portuguese name",
          "#EXTM3U\n"
          "Chico Buarque - Constru\xe7\xe3o.mp3\n");
    reads("windows-1252", "Portuguese lyrics",
          "[00:01.00]Meu cora\xe7\xe3o n\xe3o sabe esperar\n"
          "[00:05.00]a can\xe7\xe3o traz recorda\xe7\xf5" "es\n");
    reads("windows-1252", "German, small and capital", "Gr\xfc\xdf" "e\nGR\xdc\xdf" "E\nS\xfc\xdf" "e Stra\xdf" "en\n");
    reads("windows-949", "one syllable after a capital", "#EXTM3U\nMC\xb8\xf9 - \xbc\xad\xc4\xbf\xbd\xba.mp3\n");
}

void unicode() {
    reads("UTF-8", "nothing at all", "");
    reads("UTF-8", "plain ASCII", "[00:01.00]Hello\n");
    const std::string line = "[00:01.00]\xe5\xa4\x9c\xe7\xa9\xba\xe3\x81\xab\xe6\x98\x9f\xe3\x81\x8c\xe5\x85\x89\xe3\x82\x8b\n";
    reads("UTF-8", "UTF-8", line);
    reads("UTF-8", "UTF-8 with a byte order mark", "\xef\xbb\xbf" + line);
    reads("UTF-8", "UTF-8 cut off inside a letter", line + line.substr(0, 11));
    reads("GB18030", "Chinese in the shape of UTF-8's three bytes, two of them too long",
          "\xe0\x9f\xbf\xe0\x9f\xbf \xc4\xe3\xba\xc3\xca\xc0\xbd\xe7");
    reads("UTF-16LE", "UTF-16, low byte first", std::string("\xff\xfeL\0\xe0\0", 6));
    reads("UTF-16BE", "UTF-16, high byte first", std::string("\xfe\xff\0L\0\xe0", 6));
}

void everyByteAlone() {
    for (int b = 0x80; b < 0x100; ++b) reads("windows-1252", "one letter past ASCII", std::string("a") + static_cast<char>(b));
    if (geode_text_code_page(nullptr, 3) != std::string_view("UTF-8")) {
        std::printf("FAIL: no bytes\n");
        ++failures;
    }
}

}  // namespace

int main() {
    aPcsOwnCodePage();
    unicode();
    everyByteAlone();
    if (failures == 0) std::printf("code_page_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
