// Google's mirror of Maven Central comes before it, here and in build-logic. Central answers 429 to busy
// shared addresses such as GitHub's runners, and Gradle then fails instead of asking the next repository.
// Central stays for what the mirror does not have yet.
pluginManagement {
    includeBuild("build-logic")

    repositories {
        google()
        maven("https://maven-central.storage-download.googleapis.com/maven2") { name = "Google mirror of Maven Central" }
        mavenCentral()
        gradlePluginPortal()
    }
}
// Resolves Java toolchains from a public index so a machine that lacks the JDK this build asks
// for downloads it instead of failing. Both the daemon JVM criteria in
// gradle/gradle-daemon-jvm.properties and the compile toolchain in geode.kotlin-common depend on
// this being here: updateDaemonJvm refuses to write its per-platform download URLs without it.
plugins {
    id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0"
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        maven("https://maven-central.storage-download.googleapis.com/maven2") { name = "Google mirror of Maven Central" }
        mavenCentral()
    }
}
rootProject.name = "geode"
include(":app")

