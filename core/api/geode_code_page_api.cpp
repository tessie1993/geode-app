// C ABI over the charset of an unlabelled text file (library/CodePage). See geode_api.h.
#include <string_view>

#include "api/geode_api.h"
#include "library/CodePage.hpp"

const char* geode_text_code_page(const char* bytes, int len) {
    return geode::library::codePageOf(bytes && len > 0 ? std::string_view(bytes, static_cast<size_t>(len))
                                                       : std::string_view());
}
