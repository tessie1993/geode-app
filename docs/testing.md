# BeatRealms 3D — Testing Strategy

BeatRealms 3D uses a layered testing stack covering native C++ DSP/rendering, JVM unit tests,
Robolectric Compose UI tests, AGP 9.5 Compose Preview screenshot tests, and Hilt-powered
instrumented end-to-end tests. The backend (`backend/functions`) has its own Vitest suite.

## 1. Test Layers & Frameworks

| Layer | Location | Frameworks |
|---|---|---|
| **Native C++ host tests** | `core/tests/` | Host g++ test suite + ThreadSanitizer (`tools/host-tests.sh`; the tests and their groups `main`, `tsan`, `asan`, `golden`, `bench` are declared in `core/tests/host-tests.txt`) |
| **JVM unit & logic tests** | `app/src/test/java/dev/geode/` (debug-only: `app/src/testDebug/java/dev/geode/`) | JUnit 4, `kotlinx-coroutines-test`, fakes (no mocking framework needed) |
| **Local Compose UI & Robolectric tests** | `app/src/test/java/dev/geode/ui/` | Robolectric 4.18.1 (API 36, `robolectric.properties`; also used by tests under `data/`, `playback/`, `cast/`, and others), `compose-ui-test-junit4`, `StateRestorationTester`, `DeviceConfigurationOverride` |
| **Code coverage** | `app/build/reports/jacoco/` | JaCoCo (`jacocoDebugUnitTestReport`) |
| **Local Compose screenshot tests** | `app/src/screenshotTest/kotlin/` | AGP 9.5+ Test Suites (`screenshotTest`, `0.0.1-alpha16`, LayoutLib); one test file, `NoticeBannerScreenshotTest.kt` |
| **Instrumented & E2E tests** | `app/src/androidTest/java/dev/geode/` | Hilt (`GeodeHiltTestRunner` + `GeodeHiltTestApplication`), AndroidX Test Orchestrator (`clearPackageData`), Compose Test + `enableAccessibilityChecks()`, Espresso, UI Automator; the Dropshots plugin (0.6.0) is applied, but no test uses it yet |

## 2. Commands

### Native host tests
```bash
bash tools/host-tests.sh main
bash tools/host-tests.sh tsan golden
bash tools/host-tests.sh --only NAME   # one test, any group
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
Reference images live in `app/src/screenshotTestDefaultDebug/reference/`; none are committed, and no CI workflow runs these tasks.
HTML diff reports live in `app/build/reports/tests/testScreenshotTestDefaultDebugTestSuite/index.html`.

### Instrumented, Accessibility, UI Automator & Dropshots tests (device / emulator)
```bash
# Compile without running (also runs in CI Build and lint):
./gradlew :app:compileDebugAndroidTestSources :app:checkDebugAndroidTestDuplicateClasses :app:processDebugAndroidTestManifest

# Run on a connected device or emulator:
./gradlew :app:connectedDebugAndroidTest

# Record / verify Dropshots device screenshots (system UI / edge-to-edge); no test takes one yet:
./gradlew :app:recordDebugAndroidTestScreenshots
./gradlew :app:connectedDebugAndroidTest
```
In CI the journey tests run only in the `Device check` workflow (`.github/workflows/device-check.yml`,
through `tools/connected-tests.sh`): by hand, or on a pull request that changes the check itself.
`store-assets.yml` runs the store capture classes, by hand only.

### Static analysis, formatting & release checks
```bash
./gradlew :app:detekt :app:lintDebug ktlintCheck
./gradlew :app:assembleSideload
bash tools/store-check.sh
bash tools/jni-parity-gate.sh
python3 tools/check_shaders.py <glslc>
```
`Build and lint` also runs `tools/check-manifest.sh`, `tools/r8-check.sh`, `tools/native-packaging-gate.sh`,
`tools/native-network-gate.sh`, `tools/network-gate.sh`, and `:app:analyzeReleaseR8Config`. No workflow runs
`tools/store-check.sh` or `tools/no-bpm-bias-gate.sh`.

### Backend (Cloud Functions)
```bash
cd backend/functions && npm ci && npm test
```
No workflow runs it.
