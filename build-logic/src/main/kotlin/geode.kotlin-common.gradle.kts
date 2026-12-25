plugins {
    id("org.jlleitschuh.gradle.ktlint")
    id("io.gitlab.arturbosch.detekt")
}

ktlint {
    android.set(true)
}

// Detekt lives here rather than in app/build.gradle.kts so that it actually covers the code.
// It was applied to :app alone, which meant the whole engine - every scene, the GL capability
// tier, the analysis graph, roughly all of the code that is hard to get right - was outside
// static analysis entirely, while the gate still reported green. Each module carries its own
// baseline of what was already there on the day it was brought under the tool; the point is
// that nothing NEW can regress, which is the same bargain config/detekt/detekt.yml strikes
// with its thresholds.
extensions.configure<io.gitlab.arturbosch.detekt.extensions.DetektExtension> {
    config.setFrom(rootProject.file("config/detekt/detekt.yml"))
    baseline = file("detekt-baseline.xml")
    buildUponDefaultConfig = true
}

// Which JDK compiles, as opposed to what that JDK emits. Left unset it silently follows
// JAVA_HOME, so a developer on Android Studio's JBR and CI on temurin were running different
// compilers against the same source - the drift that hid a broken detekt gate locally for as
// long as CI stayed green. 21 rather than the newest available: it is LTS, and the ceiling here
// is set by the least tolerant tool in the build, not by the newest JDK released.
extensions.configure<JavaPluginExtension> {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(21))
    }
}

// What the compiler emits, which is a separate decision from the toolchain above and the only
// one of the two that reaches a device. Moving this is gated on what D8/R8 will dex at
// minSdk 33, so it stays at 17 until that is measured on its own.
tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

// Detekt defaults --jvm-target to the JDK running Gradle, and the Kotlin compiler it embeds
// accepts no more than 22. On a JDK 25 daemon - Android Studio's bundled JBR is one - every
// detekt task dies with "Invalid value (25) passed to --jvm-target" before it analyses a line,
// so the gate fails for a reason that has nothing to do with the code. CI pins Temurin 17 and
// never saw it. Pinning here makes the gate independent of whichever JDK a developer happens to
// launch Gradle with, at the same 17 the rest of this file targets.
tasks.withType<io.gitlab.arturbosch.detekt.Detekt>().configureEach {
    jvmTarget = "17"
}

tasks.withType<io.gitlab.arturbosch.detekt.DetektCreateBaselineTask>().configureEach {
    jvmTarget = "17"
}

// JVM unit tests cannot load libgeode, so the test params (TestParams) read the checked-in copy
// of the native params schema table instead. core/tests/params_schema_test proves that copy equal to
// what C++ emits.
tasks.withType<Test>().configureEach {
    // Read by path below, so named as inputs too: a changed table runs the tests again instead of answering from the cache.
    inputs
        .files(
            listOf("customize", "params_schema", "macro_editor", "mod_catalog_music", "panel_words")
                .map { rootProject.file("core/tests/$it.txt") },
        ).withPropertyName("geodeNativeTables")
        .withPathSensitivity(PathSensitivity.NONE)
    // The same for Customize's map (core/viz/CustomizeMap), which core/tests/customize_test proves equal.
    systemProperty("geode.customize", rootProject.file("core/tests/customize.txt").absolutePath)
    systemProperty("geode.paramsSchema", rootProject.file("core/tests/params_schema.txt").absolutePath)
    // The knob editor's read of a sample bank (core/viz/MacroBank's editorText), proven by core/tests/macro_bank_test.
    systemProperty("geode.macroEditor", rootProject.file("core/tests/macro_editor.txt").absolutePath)
    // The "On a moment" picker's rows of the modulation catalog, proven by core/tests/mod_document_test.
    systemProperty("geode.modCatalog", rootProject.file("core/tests/mod_catalog_music.txt").absolutePath)
    // The ids of the Customize panel's words (core/viz/panel/PanelText), proven by core/tests/customize_rows_test.
    systemProperty("geode.panelWords", rootProject.file("core/tests/panel_words.txt").absolutePath)
}
