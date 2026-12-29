#include "output/RecordPlan.hpp"

#include <cstdlib>

namespace geode::output::record {

int maxLengthAt(int index) { return index >= 0 && index < kMaxLengthCount ? kMaxLengthSec[index] : kNoLimitSec; }

int snapMaxLength(int requestedSec) {
    if (requestedSec <= 0) return kNoLimitSec;
    int best = kMaxLengthSec[1];
    for (int i = 2; i < kMaxLengthCount; ++i) {
        if (std::abs(kMaxLengthSec[i] - requestedSec) < std::abs(best - requestedSec)) best = kMaxLengthSec[i];
    }
    return best;
}

}  // namespace geode::output::record
