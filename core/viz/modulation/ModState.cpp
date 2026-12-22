#include "viz/modulation/ModState.hpp"

#include <utility>

#include "viz/panel/CustomizeMap.hpp"
#include "viz/modulation/ModDocument.hpp"
#include "viz/modulation/ModMatrixDocument.hpp"
#include "viz/modulation/ReactionText.hpp"

namespace geode::viz::modstate {

void ModState::load(std::string lfos, std::string adsrs, std::optional<std::string> reactions, std::uint32_t mask) {
    matrix_ = lfos.empty() && adsrs.empty() ? std::string() : modmatrix::writeMatrix(modmatrix::readDocument(lfos, adsrs));
    reactions_ = std::move(reactions);
    user_ = reactions_ && !reactiontext::autoMarked(*reactions_);
    if (user_ && !hand::owns(mask)) {
        ModDocument doc;
        doc.readReactions(*reactions_, mask);
        std::string kept = doc.reactionsText();
        reactions_ = kept.empty() ? std::nullopt : std::optional<std::string>(std::move(kept));
        user_ = false;
    }
}

void ModState::editMatrix(int op, int index, int field, float value) {
    if (op < 0 || op >= modmatrix::kEdits) return;
    modmatrix::Document doc = modmatrix::readMatrix(matrix_);
    modmatrix::edit(doc, static_cast<modmatrix::Edit>(op), index, field, value);
    matrix_ = modmatrix::writeMatrix(doc);
}

void ModState::setShape(int lfo, const float* points, int count) {
    modmatrix::Document doc = modmatrix::readMatrix(matrix_);
    modmatrix::setShape(doc, lfo, points, count);
    matrix_ = modmatrix::writeMatrix(doc);
}

void ModState::loadMatrix(std::string_view matrix) {
    matrix_ = matrix.empty() ? std::string() : modmatrix::writeMatrix(modmatrix::readDocument(matrix, {}));
}

void ModState::editReactions(const StyleDna& dna, int op, int a, int b, float value) {
    ModDocument doc;
    if (reactions_) doc.readReactions(*reactions_, user_ ? hand::kAll : 0u);
    doc.editReactions(dna, op, a, b, value);
    std::string routes = doc.reactionsText();
    if (routes.empty()) {
        reactions_.reset();
        user_ = false;
        return;
    }
    user_ = doc.hand.user;
    reactions_ = std::move(routes);
}

void ModState::loadKeep(std::string_view document) { keep_ = customize::keepNormalize(document); }

void ModState::toggleKeep(std::string_view key) { keep_ = customize::keepToggle(keep_, key); }

Shared& shared() {
    static Shared s;
    return s;
}

}  // namespace geode::viz::modstate
