// Host-side checks for a recorded take's limits (core/output/RecordPlan) and their C ABI: the maximum
// lengths Settings › Export › Record offers and snapping a stored value onto them. Built and run by CI
// (.github/workflows/native-host-tests.yml, "Native export planning tests"); no device.
#include <cstdint>
#include <cstdio>

#include "api/geode_api.h"
#include "output/RecordPlan.hpp"

using namespace geode::output;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

void lengths() {
    using namespace record;
    check(kMaxLengthSec[0] == kNoLimitSec, "no limit is the first choice, the default");
    for (int i = 2; i < kMaxLengthCount; ++i) check(kMaxLengthSec[i] > kMaxLengthSec[i - 1], "lengths rise");
    check(maxLengthAt(-1) == kNoLimitSec && maxLengthAt(kMaxLengthCount) == kNoLimitSec, "outside the list is no limit");
    check(geode_record_max_length_count() == kMaxLengthCount, "ABI count");
    for (int i = 0; i < kMaxLengthCount; ++i) {
        check(geode_record_max_length_at(i) == kMaxLengthSec[i], "ABI lengths");
        check(snapMaxLength(kMaxLengthSec[i]) == kMaxLengthSec[i], "an offered length snaps to itself");
    }
    check(snapMaxLength(0) == kNoLimitSec && snapMaxLength(-5) == kNoLimitSec, "zero or less is no limit");
    check(snapMaxLength(1) == 15, "a positive length is never rounded down to no limit");
    check(snapMaxLength(50) == 60 && snapMaxLength(40) == 30, "the nearest offered length");
    check(snapMaxLength(45) == 30, "a tie goes to the shorter");
    check(snapMaxLength(1'000'000) == 1800, "past the longest is the longest");
    check(geode_record_snap_max_length(170) == 180, "ABI snap");
}

}  // namespace

int main() {
    lengths();
    if (failures) {
        std::printf("%d failure(s)\n", failures);
        return 1;
    }
    std::printf("record_plan_test: all passed\n");
    return 0;
}
