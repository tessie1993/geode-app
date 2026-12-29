#include "api/geode_modulation_api.h"

#include <string>
#include <string_view>

#include "api/geode_text_out.hpp"
#include "viz/modulation/ModCatalog.hpp"
#include "viz/modulation/ModDocument.hpp"
#include "viz/modulation/ModMatrixDocument.hpp"
#include "viz/modulation/ModTargets.hpp"
#include "viz/modulation/ReactionText.hpp"

// The handle-free half of the modulation ABI: the calls that need no style traits. The ones that deal a
// style's own routes sit beside the renderer (geode_viz_api.cpp), the wave roll beside the other rolls
// (geode_params_api.cpp).

using geode::api::textOut;
using geode::viz::ModDocument;

namespace {

namespace viz = geode::viz;

namespace mm = geode::viz::modmatrix;

static_assert(mm::kLfos == GEODE_MATRIX_LFOS && mm::kEnvs == GEODE_MATRIX_ENVS && mm::kRows == GEODE_MATRIX_ROWS);
static_assert(mm::kMaxPoints == GEODE_MATRIX_SHAPE_POINTS);
static_assert(mm::kLfoParams == GEODE_MATRIX_LFO_VALUES && static_cast<int>(mm::LfoParam::Shape) == GEODE_MATRIX_LFO_SHAPE);
static_assert(mm::kEnvParams == GEODE_MATRIX_ENV_VALUES && static_cast<int>(mm::EnvParam::Track) == GEODE_MATRIX_ENV_TRACK);
static_assert(mm::kRowValues == GEODE_MATRIX_ROW_VALUES && static_cast<int>(mm::RowParam::AuxInvert) == GEODE_MATRIX_ROW_AUX_INVERT);
static_assert(static_cast<int>(mm::Edit::RouteSet) == GEODE_MATRIX_EDIT_ROUTE_SET);
static_assert(static_cast<int>(mm::Edit::Clear) == GEODE_MATRIX_EDIT_CLEAR);
static_assert(2 * mm::kLfos + mm::kEnvs == GEODE_MATRIX_LIVE_VALUES);
static_assert(viz::kRouteValues == GEODE_MOD_ROUTE_VALUES);
static_assert(static_cast<int>(viz::RouteField::ReleaseSeconds) == GEODE_MOD_ROUTE_RELEASE_SECONDS);
static_assert(static_cast<int>(viz::ReactionEdit::RouteSet) == GEODE_MOD_EDIT_ROUTE_SET);
static_assert(static_cast<int>(viz::ReactionEdit::RouteRemove) == GEODE_MOD_EDIT_ROUTE_REMOVE);
static_assert(static_cast<int>(viz::ReactionEdit::Clear) == GEODE_MOD_EDIT_CLEAR);
static_assert(viz::modtargets::kPickerReaction == GEODE_MOD_PICKER_REACTION);

std::string_view view(const char* s) { return s ? std::string_view(s) : std::string_view(); }

std::string text(const char* s) { return s ? std::string(s) : std::string(); }

// The editors read one value block per LFO, envelope and row of the same text after every edit, so the last
// text read is kept parsed (per thread).
const mm::Document& matrixOf(const char* matrix) {
    thread_local std::string last;
    thread_local mm::Document doc = mm::readDocument({}, {});
    if (view(matrix) != last) {
        doc = mm::readDocument(view(matrix), {});
        last = text(matrix);
    }
    return doc;
}

}  // namespace

extern "C" {

const char* geode_mod_catalog_text(void) try {
    return viz::modcatalog::text().c_str();
} catch (...) {
    return nullptr;
}

int geode_mod_matrix_read(const char* lfos, const char* adsrs, char* out, int capacity) try {
    return textOut(mm::writeMatrix(mm::readDocument(view(lfos), view(adsrs))), out, capacity);
} catch (...) {
    return textOut(std::string(), out, capacity);
}

int geode_mod_reactions_read(const char* reactions, char* out, int capacity) try {
    ModDocument doc;
    doc.readReactions(view(reactions), GEODE_HAND_ALL);
    return textOut(doc.reactionsText(), out, capacity);
} catch (...) {
    return textOut(std::string(), out, capacity);
}

int geode_mod_hand_load(const char* reactions, int has_mask, int saved_mask) try {
    if (!reactions) return 0;
    ModDocument doc;
    doc.readReactions(view(reactions), GEODE_HAND_ALL);
    // A list that marks itself as holding no routes of the user's (it holds Event Responder rows) is Auto, with no mask.
    if (!doc.hand.user) {
        return geode::viz::reactiontext::isList(view(reactions)) && geode::viz::reactiontext::autoMarked(view(reactions)) ? 0 : -1;
    }
    const bool owns = !has_mask || geode::viz::hand::owns(static_cast<unsigned>(saved_mask));
    return owns ? static_cast<int>(GEODE_HAND_ALL) : 0;
} catch (...) {
    return 0;
}

int geode_mod_matrix_lfo_values(const char* matrix, int lfo, float* out, int capacity) try {
    return mm::lfoValues(matrixOf(matrix), lfo, out, capacity);
} catch (...) {
    return 0;
}

int geode_mod_matrix_shape_values(const char* matrix, int lfo, float* out, int capacity) try {
    return mm::shapeValues(matrixOf(matrix), lfo, out, capacity);
} catch (...) {
    return 0;
}

int geode_mod_matrix_env_values(const char* matrix, int env, float* out, int capacity) try {
    return mm::envValues(matrixOf(matrix), env, out, capacity);
} catch (...) {
    return 0;
}

int geode_mod_matrix_row_count(const char* matrix) try {
    return matrixOf(matrix).rowCount();
} catch (...) {
    return 0;
}

int geode_mod_matrix_row_values(const char* matrix, int row, const char* style_id, float* out, int capacity) try {
    return mm::rowValues(matrixOf(matrix), row, text(style_id), out, capacity);
} catch (...) {
    return 0;
}

int geode_mod_matrix_dests(const char* style_id, int* out, int capacity) try {
    return mm::destsOffered(text(style_id), out, capacity);
} catch (...) {
    return 0;
}

int geode_mod_matrix_edit(const char* matrix, int op, int index, int field, float value, char* out, int capacity) try {
    mm::Document doc = matrixOf(matrix);
    if (op >= 0 && op < mm::kEdits) mm::edit(doc, static_cast<mm::Edit>(op), index, field, value);
    return textOut(mm::writeMatrix(doc), out, capacity);
} catch (...) {
    return textOut(std::string(), out, capacity);
}

int geode_mod_matrix_set_shape(const char* matrix, int lfo, const float* points, int count, char* out, int capacity) try {
    mm::Document doc = matrixOf(matrix);
    mm::setShape(doc, lfo, points, count);
    return textOut(mm::writeMatrix(doc), out, capacity);
} catch (...) {
    return textOut(std::string(), out, capacity);
}

int geode_mod_matrix_live(float* out, int capacity) try {
    if (!out || capacity <= 0) return 0;
    const mm::Live live = mm::live();
    int n = 0;
    const auto put = [&](const auto& values) {
        for (const float v : values) {
            if (n < capacity) out[n++] = v;
        }
    };
    put(live.lfoPhase);
    put(live.lfoValue);
    put(live.envValue);
    return n;
} catch (...) {
    return 0;
}

int geode_mod_targets_offered(const char* style_id, int picker, int* out, int capacity) try {
    return ModDocument::targetsOffered(text(style_id), picker, out, capacity);
} catch (...) {
    return 0;
}

}  // extern "C"
