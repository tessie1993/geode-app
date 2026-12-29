# BeatRealms 3D — Testing Strategy

BeatRealms 3D uses a layered testing stack covering native C++ DSP/rendering, JVM unit tests,
Robolectric Compose UI tests, AGP 9.5 Compose Preview screenshot tests, and Hilt-powered
instrumented end-to-end tests.

## 1. Test Layers & Frameworks

| Layer | Location | Frameworks |
|---|---|---|
| **Native C++ host tests** | `core/tests/` | Host g++ test suite + ThreadSanitizer (`tools/host-tests.sh`) |
| **JVM unit & logic tests** | `app/src/test/java/dev/geode/` | JUnit 4, `kotlinx-coroutines-test`, fakes (no mocking framework needed) |
| **Local Compose UI & Robolectric tests** | `app/src/test/java/dev/geode/ui/` | Robolectric 4.18 (API 36), `compose-ui-test-junit4`, `StateRestorationTester`, `DeviceConfigurationOverride` |
| **Code coverage** | `app/build/reports/jacoco/` | JaCoCo (`jacocoDebugUnitTestReport`) |
| **Local Compose screenshot tests** | `app/src/screenshotTest/kotlin/` | AGP 9.5+ Test Suites (`screenshotTest`, `0.0.1-alpha16`, LayoutLib) |
| **Instrumented & E2E tests** | `app/src/androidTest/java/dev/geode/` | Hilt (`GeodeHiltTestRunner` + `GeodeHiltTestApplication`), AndroidX Test Orchestrator (`clearPackageData`), Compose Test + `enableAccessibilityChecks()`, Espresso, UI Automator, Dropshots |

## 2. Commands

### Native host tests
```bash
bash tools/host-tests.sh main
bash tools/host-tests.sh tsan golden
```

### Local JVM & Robolectric UI unit tests
```bash
./gradlew :app:testDebugUnitTest
```

### JaCoCo coverage report (XML + HTML)
```bash
./gradlew :app:jacocoDebugUnitTestReport
# HTML report: app/build/reports/jacoco/jacocoDebugUnitTestReport/html/index.html
# XML report:  app/build/reports/jacoco/jacocoDebugUnitTestReport/jacocoDebugUnitTestReport.xml
```

### Compose Preview screenshot tests (AGP 9.5 Test Suites)
```bash
# Generate / update golden reference images:
./gradlew :app:updateScreenshotTestDefaultDebugTestSuite

# Verify screenshots against references:
./gradlew :app:testScreenshotTestDefaultDebugTestSuite
```
Reference images live in `app/src/screenshotTestDefaultDebug/reference/`.
HTML diff reports live in `app/build/reports/tests/testScreenshotTestDefaultDebugTestSuite/index.html`.

### Instrumented, Accessibility, UI Automator & Dropshots tests (device / emulator)
```bash
# Compile without running (also runs in CI Build and lint):
./gradlew :app:compileDebugAndroidTestSources :app:checkDebugAndroidTestDuplicateClasses :app:processDebugAndroidTestManifest

# Run on a connected device or emulator:
./gradlew :app:connectedDebugAndroidTest

# Record / verify Dropshots device screenshots (system UI / edge-to-edge):
./gradlew :app:recordScreenshots
./gradlew :app:connectedDebugAndroidTest
```

### Flash check (finished pictures, by hand)
```bash
python3 tools/flash_check/flash_check.py --styles plasma,kifs
python3 tools/flash_check/flash_check.py recording.mp4
```
Measures videos for strong flashing with EA IRIS; the same runs from Actions › Flash check. IRIS certifies nothing, and a
pass is not a promise that a visual is safe: `tools/flash_check/README.md` says what it misses.

### Static analysis, formatting & release checks
```bash
./gradlew :app:detekt :app:lintDebug ktlintCheck
./gradlew :app:assembleSideload
bash tools/store-check.sh
```
