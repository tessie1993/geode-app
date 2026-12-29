import com.android.build.api.artifact.SingleArtifact
import org.gradle.testing.jacoco.tasks.JacocoReport
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.KeyFactory
import java.security.spec.X509EncodedKeySpec
import java.util.Base64
import java.util.Properties
import java.util.zip.ZipFile

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    id("geode.kotlin-common")
    alias(libs.plugins.ksp)
    alias(libs.plugins.hilt)
    alias(libs.plugins.dropshots)
    jacoco
}

// Robolectric's android-all jar, resolved by Gradle (with its retries and cache) rather than
// downloaded by Robolectric at test time, which makes one attempt and fails every class if it misses.
val robolectricJars: Configuration by configurations.creating { isTransitive = false }

class RobolectricJarDir(
    @get:InputFiles @get:PathSensitive(PathSensitivity.NAME_ONLY) val jars: FileCollection,
) : CommandLineArgumentProvider {
    override fun asArguments() = listOf("-Drobolectric.dependency.dir=${jars.singleFile.parentFile}")
}

val keystoreProps =
    Properties().apply {
        val f = rootProject.file("keystore.properties")
        if (f.exists()) f.inputStream().use { load(it) }
    }

fun releaseSecret(
    propKey: String,
    envKey: String,
): String? = keystoreProps.getProperty(propKey) ?: System.getenv(envKey)

val releaseStorePath = releaseSecret("storeFile", "GEODE_KEYSTORE")
val releaseStorePassword = releaseSecret("storePassword", "GEODE_KEYSTORE_PASSWORD")
val releaseKeyAlias = releaseSecret("keyAlias", "GEODE_KEY_ALIAS")
val releaseKeyPassword = releaseSecret("keyPassword", "GEODE_KEY_PASSWORD")
val hasReleaseSigning =
    releaseStorePath != null &&
        releaseStorePassword != null &&
        releaseKeyAlias != null &&
        releaseKeyPassword != null

val playLicenseKey =
    ((findProperty("muzviz.playLicenseKey") as String?) ?: System.getenv("PLAY_LICENSE_KEY").orEmpty()).trim()

// The deployed verifyPurchase function (backend/README.md). Empty, the default, means the app has no
// purchase verification request in it to make.
val verifyUrl = ((findProperty("muzviz.verifyUrl") as String?) ?: System.getenv("VERIFY_URL").orEmpty()).trim()
if (verifyUrl.isNotEmpty() && !Regex("https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~/-]*)?").matches(verifyUrl)) {
    throw GradleException("muzviz.verifyUrl / VERIFY_URL must be a plain https:// URL, not '$verifyUrl'.")
}

// Optional sign-in (dev.geode.account, backend/README.md "Sign-in"): Firebase's client identifiers and the
// deployed account function. Public values, not secrets. All empty, the default, builds an app without sign-in.
val accountSettings =
    mapOf(
        "FIREBASE_API_KEY" to "muzviz.firebaseApiKey",
        "FIREBASE_APP_ID" to "muzviz.firebaseAppId",
        "FIREBASE_PROJECT_ID" to "muzviz.firebaseProjectId",
        "GOOGLE_WEB_CLIENT_ID" to "muzviz.googleWebClientId",
        "ACCOUNT_URL" to "muzviz.accountUrl",
    ).mapValues { (env, property) -> ((findProperty(property) as String?) ?: System.getenv(env).orEmpty()).trim() }
if (accountSettings.values.any { it.isNotEmpty() }) {
    val missing = accountSettings.filterValues { it.isEmpty() }.keys
    if (missing.isNotEmpty()) throw GradleException("Sign-in needs all of its settings; missing: ${missing.joinToString()}.")
    val malformed = accountSettings.filterValues { !Regex("[A-Za-z0-9._:/~-]+").matches(it) }.keys
    if (malformed.isNotEmpty()) throw GradleException("Not a usable value: ${malformed.joinToString()}.")
    if (!Regex("https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~/-]*)?").matches(accountSettings.getValue("ACCOUNT_URL"))) {
        throw GradleException("muzviz.accountUrl / ACCOUNT_URL must be a plain https:// URL.")
    }
}

// Where privacy-policy-draft.md is hosted; About shows a link to it when set.
val privacyUrl = ((findProperty("muzviz.privacyUrl") as String?) ?: System.getenv("PRIVACY_POLICY_URL").orEmpty()).trim()
if (privacyUrl.isNotEmpty() && !Regex("https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~/-]*)?").matches(privacyUrl)) {
    throw GradleException("muzviz.privacyUrl / PRIVACY_POLICY_URL must be a plain https:// URL, not '$privacyUrl'.")
}

android {
    namespace = "dev.geode"
    // 37.1 is the floor the Compose 1.13 AARs declare; targetSdk stays where it is.
    compileSdk {
        version = release(37) { minorApiLevel = 1 }
    }
    // r28 is the first NDK that aligns shared objects to 16 KB pages by default.
    ndkVersion = "28.0.13004108"

    defaultConfig {
        applicationId = "com.beatrealms3d.app"
        minSdk = 33
        targetSdk = 36
        // Set once in gradle.properties and the root build.gradle.kts (release versioning).
        versionCode = rootProject.extra["geodeVersionCode"] as Int
        versionName = rootProject.extra["geodeVersionName"] as String
        ndk {
            abiFilters += listOf("arm64-v8a", "x86_64")
        }
        externalNativeBuild {
            cmake {
                // Keys the native style quarantine (core/viz/gl/StyleQuarantine): an update retries what crashed.
                arguments += listOf("-DANDROID_STL=c++_shared", "-DGEODE_APP_BUILD=$versionName+$versionCode")
            }
        }

        testInstrumentationRunner = "dev.geode.GeodeHiltTestRunner"
        // Orchestrator runs every test in its own instrumentation and wipes the app's data
        // between them, so a journey that writes prefs or the PlayerSession singleton can't
        // leak state into the next one. Tests that need a past first run seed it themselves.
        testInstrumentationRunnerArguments["clearPackageData"] = "true"

        // The public half of the Play licence key (Play Console > Monetization setup > Licensing),
        // used to check purchase signatures on the device. Public, not a secret; with it empty
        // every real purchase is refused (only fake billing passes). Supplied as the muzviz.playLicenseKey property or PLAY_LICENSE_KEY env variable.
        buildConfigField("String", "PLAY_LICENSE_KEY", "\"$playLicenseKey\"")
        buildConfigField("String", "VERIFY_URL", "\"$verifyUrl\"")
        buildConfigField("String", "PRIVACY_POLICY_URL", "\"$privacyUrl\"")
        accountSettings.forEach { (name, value) -> buildConfigField("String", name, "\"$value\"") }
    }

    signingConfigs {
        // One committed debug key, so every CI debug APK installs over the previous one
        // (a fresh runner would otherwise mint its own key and the update would fail with
        // INSTALL_FAILED_UPDATE_INCOMPATIBLE). Debug only and not secret; release never uses it.
        getByName("debug") {
            storeFile = file("debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStorePath!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
                enableV1Signing = false
                enableV2Signing = true
                enableV3Signing = true
                enableV4Signing = false
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            if (hasReleaseSigning) signingConfig = signingConfigs.getByName("release")
            buildConfigField("boolean", "USE_FAKE_BILLING", "false")
            // The symbol table for libgeode.so goes into the bundle, so Play
            // Console symbolicates native crashes and ANRs instead of warning that it cannot.
            ndk { debugSymbolLevel = "SYMBOL_TABLE" }
        }
        debug {
            isMinifyEnabled = false
            // A debug build installs ALONGSIDE a release one instead of replacing it.
            // Safe to suffix because nothing hardcodes the id: the only thing keyed on
            // it is the FileProvider authority, declared as ${applicationId}.presets,
            // which follows the suffix on its own. The geode:// deep link is scheme
            // based rather than id based, so both builds register it and Android shows
            // a chooser when both are installed - the cost of having both at once.
            applicationIdSuffix = ".debug"
            // A numbered pre-release keeps its release name (1.8.1.N) exactly.
            versionNameSuffix = if (rootProject.extra["geodeReleaseNumber"] == null) "-debug" else null
            isDebuggable = true
            // Play does not know the .debug application id, so debug builds bill against
            // FakeBillingRepository unless -Pmuzviz.fakeBilling=false asks for the real client.
            val fakeBilling = (findProperty("muzviz.fakeBilling") as String?)?.toBoolean() ?: true
            buildConfigField("boolean", "USE_FAKE_BILLING", fakeBilling.toString())
        }
        // The APK ship-apk.yml hands out (#1214): release in everything that decides speed (R8,
        // resource shrinking, not debuggable, so ART compiles it and installs the baseline
        // profile), but signed with the committed debug key, never the Play upload key. It keeps
        // the debug build's application id, so it installs beside a Play copy and over the debug
        // pre-releases shipped before it, keeping their data. Play does not know that id, so
        // it bills against FakeBillingRepository like the debug build.
        create("sideload") {
            initWith(getByName("release"))
            applicationIdSuffix = ".debug"
            signingConfig = signingConfigs.getByName("debug")
            buildConfigField("boolean", "USE_FAKE_BILLING", "true")
        }
    }

    // Builds libgeode.so from the root CMakeLists.txt; liboboe.so comes prebuilt
    // from the Oboe AAR (Prefab), and libgeode.so links it.
    externalNativeBuild {
        cmake {
            path = file("../CMakeLists.txt")
            version = "3.22.1"
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = false
            // Firebase brings AndroidX DataStore, whose only native library serves its multi-process
            // mode. Firebase common opens its store in the single-process mode, which never loads it.
            excludes += "**/libdatastore_shared_counter.so"
        }
        // minSdk 28+ makes AGP store dex uncompressed, which took the debug APK from
        // ~40 MB (1.8.1.137, minSdk 26) to ~98 MB. Compress it again, as before.
        dex {
            useLegacyPackaging = true
        }
    }

    bundle {
        language {
            enableSplit = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    lint {
        checkReleaseBuilds = true
        abortOnError = true
        fatal += "HardcodedText"
    }

    testOptions {
        execution = "ANDROIDX_TEST_ORCHESTRATOR"
        unitTests {
            // Give unit tests the real resource table rather than a stub, so a test
            // may read a string or an xml the code under test reaches for.
            isIncludeAndroidResources = true
            // An android.* call that nothing has mocked returns a zero/null default
            // instead of throwing "not mocked". Without this, touching an Android
            // type in passing forces an otherwise pure test onto a device.
            isReturnDefaultValues = true
            // Robolectric's API 36 environment reaches into JDK internals (FileDescriptor,
            // ApplicationSharedMemory); JDK 17+ refuses that unless the package is opened.
            all {
                it.jvmArgs(
                    "--add-opens=java.base/jdk.internal.access=ALL-UNNAMED",
                    "--add-opens=java.base/java.io=ALL-UNNAMED",
                    "--add-opens=java.base/java.lang=ALL-UNNAMED",
                    "--add-opens=java.base/java.util=ALL-UNNAMED",
                )
                it.jvmArgumentProviders.add(RobolectricJarDir(robolectricJars))
            }
        }
        screenshotTests.create("screenshotTest") {
            engineVersion = "0.0.1-alpha16"
            targetVariants.add("debug")

            dependencies {
                implementation(libs.compose.ui.tooling)
                implementation(libs.screenshot.validation.api)
            }
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
        // Oboe, games-activity and games-frame-pacing ship as Prefab AARs: the root CMakeLists.txt
        // finds them with find_package.
        prefab = true
    }
}

val checkNativePageAlignment =
    tasks.register("checkNativePageAlignment") {
        description = "Fails if a packaged .so is not 16 KB page aligned."
        val outputs = layout.buildDirectory.dir("outputs")
        doLast {
            val archives =
                outputs
                    .get()
                    .asFile
                    .walkTopDown()
                    .filter { it.isFile && (it.extension == "apk" || it.extension == "aab") }
                    .toList()
            if (archives.isEmpty()) return@doLast
            val bad = mutableListOf<String>()
            for (archive in archives) {
                ZipFile(archive).use { zip ->
                    zip
                        .entries()
                        .asSequence()
                        .filter { it.name.endsWith(".so") }
                        .forEach { entry ->
                            val bytes = zip.getInputStream(entry).use { it.readBytes() }
                            val align = minLoadAlignment(bytes)
                            if (align < 16384) bad += "${archive.name}!${entry.name} has PT_LOAD alignment $align"
                        }
                }
            }
            if (bad.isNotEmpty()) {
                throw GradleException(
                    "16 KB page-size check failed — every packaged .so is built by the root CMakeLists.txt " +
                        "with GEODE_PAGE_FLAGS, except liboboe.so, which the Oboe AAR ships prebuilt " +
                        "(16 KB aligned from 1.9.3 on):\n" +
                        bad.joinToString("\n"),
                )
            }
        }
    }

fun minLoadAlignment(bytes: ByteArray): Long {
    if (bytes.size < 0x40 || bytes[0] != 0x7F.toByte() || bytes[4].toInt() != 2) return 0
    val buf = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
    val phoff = buf.getLong(0x20)
    val phentsize = buf.getShort(0x36).toInt()
    val phnum = buf.getShort(0x38).toInt()
    var min = Long.MAX_VALUE
    for (i in 0 until phnum) {
        val at = (phoff + i.toLong() * phentsize).toInt()
        if (at < 0 || at + 0x38 > bytes.size) return 0
        if (buf.getInt(at) == 1) min = minOf(min, buf.getLong(at + 0x30))
    }
    return if (min == Long.MAX_VALUE) 0 else min
}

// A release build signed with the upload key is one that can reach Play, and there an empty or
// unparsable licence key refuses every real purchase (PurchaseVerifier). Unsigned release builds
// (a local R8 check) and the debug and sideload types, which bill against the fake, are left alone.
val checkPlayLicenseKey =
    tasks.register("checkPlayLicenseKey") {
        description = "Fails a signed release build whose Play licence key is missing or not an RSA public key."
        val key = playLicenseKey
        val signed = hasReleaseSigning
        onlyIf("the release build is signed with the upload key") { signed }
        doLast {
            val how =
                "Pass -Pmuzviz.playLicenseKey=<key> or set PLAY_LICENSE_KEY to the Base64 public key from " +
                    "Play Console > Monetization setup > Licensing."
            if (key.isEmpty()) {
                throw GradleException("No Play licence key: this signed release build would refuse every purchase. $how")
            }
            val parses =
                runCatching {
                    val spec = X509EncodedKeySpec(Base64.getMimeDecoder().decode(key))
                    KeyFactory.getInstance("RSA").generatePublic(spec)
                }.isSuccess
            if (!parses) {
                throw GradleException(
                    "The Play licence key is not a Base64 X.509 RSA public key: " +
                        "this signed release build would refuse every purchase. $how",
                )
            }
        }
    }

// Fake billing grants Pro without Play, so the build type Play gets must never ask for it. BillingBuild
// refuses it at run time as well; this stops the build before such an artifact exists.
androidComponents {
    // Fake billing, its debug panel and the tester code go into debug and sideload only; src/release
    // binds Play alone. Added per variant: one directory cannot belong to two source sets.
    onVariants { variant ->
        if (variant.buildType != "release") {
            variant.sources.kotlin?.addStaticSourceDirectory("src/fakeBilling/java")
            variant.sources.res?.addStaticSourceDirectory("src/fakeBilling/res")
        }
    }
    onVariants { variant ->
        if (variant.buildType != "debug") {
            val name = variant.name.replaceFirstChar(Char::uppercase)
            val strip =
                tasks.register<StripShaderComments>("strip${name}ShaderComments") {
                    description = "Takes the comments out of the packaged shaders."
                }
            variant.artifacts
                .use(strip)
                .wiredWithDirectories(StripShaderComments::merged, StripShaderComments::stripped)
                .toTransform(SingleArtifact.ASSETS)
        }
    }
    onVariants(selector().withBuildType("release")) { variant ->
        val fields = variant.buildConfigFields
        val check =
            tasks.register("checkReleaseBillsAgainstPlay") {
                description = "Fails a release build whose BuildConfig asks for fake billing."
                doLast {
                    val flag =
                        fields
                            ?.get()
                            ?.get("USE_FAKE_BILLING")
                            ?.value
                            ?.toString()
                    if (flag != "false") throw GradleException("The release build type must set USE_FAKE_BILLING to false, not '$flag'.")
                }
            }
        tasks.matching { it.name == "preReleaseBuild" }.configureEach { dependsOn(check) }
    }
}

val releaseOutputTasks = setOf("assembleRelease", "bundleRelease", "packageRelease", "packageReleaseBundle", "signReleaseBundle")
tasks.matching { it.name in releaseOutputTasks }.configureEach { dependsOn(checkPlayLicenseKey) }
// Ordering only, so the check fails before the native build and R8 rather than after them;
// lintRelease and the release unit tests still run without a key.
tasks.matching { it.name == "preReleaseBuild" }.configureEach { mustRunAfter(checkPlayLicenseKey) }

listOf("assembleRelease", "bundleRelease", "assembleSideload").forEach { name ->
    tasks.matching { it.name == name }.configureEach { finalizedBy(checkNativePageAlignment) }
}

dependencies {
    implementation(libs.core.splashscreen)
    // GameActivity's AppCompat host and static Prefab bridge; CMake links the bridge into libgeode.so.
    implementation(libs.appcompat)
    implementation(libs.games.activity)
    implementation(libs.media3.exoplayer)
    implementation(libs.media3.common)
    implementation(libs.media3.session)
    implementation(libs.media3.ui.compose)
    implementation(libs.media3.cast)
    implementation(libs.media3.muxer)
    // The native playback output (core/audio/output): liboboe.so, linked by libgeode.so through Prefab.
    implementation(libs.oboe)
    // Android Frame Pacing (Swappy): the live stage's swap (core/stage/android/SwappyHost), linked statically into
    // libgeode.so through Prefab (games-frame-pacing::swappy_static), so no extra .so is packaged.
    implementation(libs.games.frame.pacing)
    implementation(libs.documentfile)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)
    implementation(libs.compose.ui.tooling.preview)
    debugImplementation(libs.compose.ui.tooling)
    // Composable-level slices in a Perfetto trace of the debug APK (enabled on demand, off by default).
    debugImplementation(libs.compose.runtime.tracing)
    implementation(libs.compose.material3.adaptive)
    implementation(libs.hilt.android)
    implementation(libs.hilt.lifecycle.viewmodel.compose)
    implementation(libs.navigation3.runtime)
    implementation(libs.navigation3.ui)
    implementation(libs.reorderable)
    ksp(libs.hilt.compiler)
    ksp(libs.kotlin.metadata.jvm)
    implementation(libs.compose.material.icons.extended)
    implementation(libs.activity.compose)
    implementation(libs.glance.appwidget)
    constraints {
        // Glance's WorkManager 2.7.1 brings Room 2.2.5, whose R8 rule lets full mode strip WorkDatabase_Impl.<init>().
        implementation(libs.work.runtime)
    }
    implementation(libs.lifecycle.viewmodel.compose)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.billing)
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.auth)
    implementation(libs.credentials)
    implementation(libs.credentials.play.services.auth)
    implementation(libs.googleid)
    implementation(libs.profileinstaller)
    implementation(libs.metrics.performance)
    implementation(libs.tracing)

    testImplementation(libs.junit)
    testImplementation(libs.robolectric)
    robolectricJars(libs.robolectric.android.all)
    testImplementation(libs.androidx.test.core)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.org.json)
    testImplementation(platform(libs.compose.bom))
    testImplementation(libs.compose.ui.test.junit4)
    testImplementation(libs.compose.ui.test.junit4.accessibility)
    testImplementation(libs.hilt.android.testing)
    kspTest(libs.hilt.compiler)
    kspTest(libs.kotlin.metadata.jvm)

    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.core)
    androidTestImplementation(libs.androidx.test.rules)
    androidTestImplementation(libs.androidx.test.ext.truth)
    androidTestImplementation(libs.androidx.test.espresso.core)
    androidTestImplementation(libs.androidx.test.uiautomator)
    androidTestImplementation(libs.androidx.test.services.storage)
    androidTestUtil(libs.androidx.test.orchestrator)
    androidTestUtil(libs.androidx.test.services)
    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test.junit4)
    androidTestImplementation(libs.compose.ui.test.junit4.accessibility)
    androidTestImplementation(libs.hilt.android.testing)
    kspAndroidTest(libs.hilt.compiler)
    kspAndroidTest(libs.kotlin.metadata.jvm)
    // The empty ComponentActivity createComposeRule() launches; debug only, never shipped.
    debugImplementation(libs.compose.ui.test.manifest)
}

tasks.register<JacocoReport>("jacocoDebugUnitTestReport") {
    group = "verification"
    description = "Generates XML and HTML JaCoCo coverage reports for debug unit tests."
    dependsOn("testDebugUnitTest")
    reports {
        xml.required.set(true)
        html.required.set(true)
    }
    val excludes =
        listOf(
            "**/R.class",
            "**/R$*.class",
            "**/BuildConfig.*",
            "**/Manifest*.*",
            "**/*Test*.*",
            "**/*_HiltModules*.*",
            "**/*_Factory*.*",
            "**/*_MembersInjector*.*",
            "**/Hilt_*.*",
            "**/dagger/hilt/internal/**",
        )
    classDirectories.setFrom(
        files(
            fileTree(layout.buildDirectory.dir("intermediates/built_in_kotlinc/debug/compileDebugKotlin/classes")) {
                exclude(excludes)
            },
            fileTree(layout.buildDirectory.dir("tmp/kotlin-classes/debug")) {
                exclude(excludes)
            },
        ),
    )
    sourceDirectories.setFrom(files("src/main/java"))
    executionData.setFrom(
        fileTree(layout.buildDirectory) {
            include("jacoco/testDebugUnitTest.exec", "outputs/unit_test_code_coverage/debugUnitTest/testDebugUnitTest.exec")
        },
    )
}
