#pragma once
#include <string_view>

namespace geode::library {

// The charset a text file nobody labelled (.lrc, .m3u) was written in, as a java.nio.charset name: its byte order
// mark, else UTF-8 when it reads as that, else the Windows code page its letters fit, since many of these files were
// written on a PC in its own. "windows-1252" (Western European) when nothing tells.
const char* codePageOf(std::string_view bytes);

}  // namespace geode::library
