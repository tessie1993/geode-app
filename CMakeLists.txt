cmake_minimum_required(VERSION 3.22.1)
project(geode C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(GEODE_PAGE_FLAGS "-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384")
set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} ${GEODE_PAGE_FLAGS}")
set(CMAKE_MODULE_LINKER_FLAGS "${CMAKE_MODULE_LINKER_FLAGS} ${GEODE_PAGE_FLAGS}")

set(GEODE_COMPILE_OPTIONS
    -std=c++20
    -fvisibility=hidden
    -Wall
    -Wextra
    # A value-returning function that falls off its end is undefined; a call to an NDK API newer than
    # minSdk crashes on the phones below it. Neither may reach an APK as a warning.
    -Werror=return-type
    -Werror=unguarded-availability
    $<$<CONFIG:Release>:-O2>
    $<$<CONFIG:Release>:-flto>)
set(GEODE_LINK_OPTIONS
    -Wl,-z,max-page-size=16384
    -Wl,-z,common-page-size=16384
    $<$<CONFIG:Release>:-flto>)

# libgeode and the static libraries under it build as Release, with no shared libraries of their own.
set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
set(BUILD_SHARED_LIBS OFF)

set(BUILD_TESTING OFF CACHE BOOL "" FORCE)
set(BUILD_BINDINGS OFF CACHE BOOL "" FORCE)
set(BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(WITH_ZLIB OFF CACHE BOOL "" FORCE)
set(VISIBILITY_HIDDEN ON CACHE BOOL "" FORCE)
add_subdirectory(third_party/taglib)

# Oboe, the playback output's stream (core/audio/output/OboeOutput): the Prefab package of the
# com.google.oboe:oboe AAR (app/build.gradle.kts, buildFeatures.prefab). It offers one target,
# oboe::oboe, a prebuilt shared liboboe.so (16 KB aligned, built against c++_shared like this
# project), which the Android Gradle plugin packages beside libgeode.so.
find_package(oboe REQUIRED CONFIG)

# GameActivity's Java/native host bridge (app/build.gradle.kts, buildFeatures.prefab). The static module links
# into libgeode.so; geode_game_activity.cpp supplies only its direct creation callback, with no second loop.
find_package(game-activity REQUIRED CONFIG)

# Android Frame Pacing (Swappy), the live stage's swap (core/stage/android/SwappyHost): the Prefab package of the
# androidx.games:games-frame-pacing AAR. Its static module, games-frame-pacing::swappy_static (built against
# c++_shared like this project), links into libgeode.so and so takes its 16 KB page alignment
# (developer.android.com/games/sdk/frame-pacing/opengl/update-build-settings: static over shared).
find_package(games-frame-pacing REQUIRED CONFIG)

# Show on a computer over WebRTC (core/cast/WebRtcLink, owner 2026-11-12): libdatachannel v0.25.0 (MPL-2.0) with
# its own submodules (libjuice for ICE, libsrtp, usrsctp, plog), and Mbed TLS v3.6.8 (Apache-2.0) for DTLS, all
# static inside libgeode, so they get its 16 KB page alignment. Unmodified submodules under third_party/; the one
# setting changed is Mbed TLS's use_srtp extension, turned on by core/cast/mbedtls_user_config.h (it also leaves out
# Mbed TLS's own socket helpers, which nothing uses). No ICE server is ever configured (WebRtcLink), so nothing in
# here talks to the internet. Not WebSocket, not the examples, not the tests; libSRTP's built-in AES-CM and
# HMAC-SHA1, the one profile libdatachannel negotiates with Mbed TLS (SRTP_AES128_CM_HMAC_SHA1_80).
set(ENABLE_PROGRAMS OFF CACHE BOOL "" FORCE)
set(ENABLE_TESTING OFF CACHE BOOL "" FORCE)
set(GEN_FILES OFF CACHE BOOL "" FORCE)
set(MBEDTLS_FATAL_WARNINGS OFF CACHE BOOL "" FORCE)
set(USE_STATIC_MBEDTLS_LIBRARY ON CACHE BOOL "" FORCE)
set(USE_SHARED_MBEDTLS_LIBRARY OFF CACHE BOOL "" FORCE)
set(MBEDTLS_USER_CONFIG_FILE "${CMAKE_CURRENT_SOURCE_DIR}/core/cast/mbedtls_user_config.h" CACHE FILEPATH "" FORCE)
add_subdirectory(third_party/mbedtls EXCLUDE_FROM_ALL)
# libdatachannel asks for MbedTLS::MbedTLS only when no such target exists; an imported one (it appears in
# libdatachannel's export set by name only) over the three static libraries above.
add_library(MbedTLS::MbedTLS INTERFACE IMPORTED)
set_property(TARGET MbedTLS::MbedTLS PROPERTY INTERFACE_LINK_LIBRARIES mbedtls mbedx509 mbedcrypto)
set(USE_MBEDTLS ON CACHE BOOL "" FORCE)
set(USE_GNUTLS OFF CACHE BOOL "" FORCE)
set(USE_NICE OFF CACHE BOOL "" FORCE)
set(ENABLE_MBEDTLS OFF CACHE BOOL "" FORCE)
set(ENABLE_OPENSSL OFF CACHE BOOL "" FORCE)
set(NO_WEBSOCKET ON CACHE BOOL "" FORCE)
set(NO_MEDIA OFF CACHE BOOL "" FORCE)
set(NO_EXAMPLES ON CACHE BOOL "" FORCE)
set(NO_TESTS ON CACHE BOOL "" FORCE)
set(NO_SERVER ON CACHE BOOL "" FORCE)
set(PREFER_SYSTEM_LIB OFF CACHE BOOL "" FORCE)
# libSRTP's own warnings-as-errors (on by default in its newer CMake) would fail on a newer NDK's warnings.
set(ENABLE_WARNINGS_AS_ERRORS OFF CACHE BOOL "" FORCE)
set(BUILD_WITH_WARNINGS OFF CACHE BOOL "" FORCE)
set(LIBSRTP_TEST_APPS OFF CACHE BOOL "" FORCE)
add_subdirectory(third_party/libdatachannel EXCLUDE_FROM_ALL)

# Built for size, where the NDK's Release is -O3: they read tags, set up a cast and pack a few hundred packets a second.
# What every packet's bytes go through, mbedcrypto and srtp2, stays as it is.
foreach(GEODE_SMALL tag datachannel-static usrsctp juice-static mbedtls mbedx509)
    target_compile_options(${GEODE_SMALL} PRIVATE $<$<CONFIG:Release>:-Os>)
endforeach()

add_subdirectory(core)

add_library(geode SHARED
    app/src/main/cpp/geode_game_activity.cpp
    app/src/main/cpp/geode_jni.cpp
    app/src/main/cpp/geode_viz_jni.cpp
    app/src/main/cpp/geode_customize_jni.cpp
    app/src/main/cpp/geode_tags_jni.cpp
    app/src/main/cpp/geode_library_jni.cpp
    app/src/main/cpp/geode_backup_jni.cpp
    app/src/main/cpp/geode_studio_jni.cpp
    app/src/main/cpp/geode_export_jni.cpp
    app/src/main/cpp/geode_loop_job_jni.cpp
    app/src/main/cpp/geode_video_export_jni.cpp
    app/src/main/cpp/geode_loop_mux_jni.cpp
    app/src/main/cpp/geode_sound_jni.cpp
    app/src/main/cpp/geode_playout_jni.cpp
    app/src/main/cpp/geode_ingest_jni.cpp
    app/src/main/cpp/geode_audio_out_jni.cpp
    app/src/main/cpp/geode_webrtc_jni.cpp
    app/src/main/cpp/geode_modulation_jni.cpp
    app/src/main/cpp/geode_responder_jni.cpp
    app/src/main/cpp/geode_panel_jni.cpp
    app/src/main/cpp/geode_auto_jni.cpp
    app/src/main/cpp/geode_cast_jni.cpp
    app/src/main/cpp/geode_stage_jni.cpp
    app/src/main/cpp/geode_render_plan_jni.cpp
    app/src/main/cpp/geode_export_audio_jni.cpp
    app/src/main/cpp/geode_song_map_jni.cpp
    app/src/main/cpp/geode_palette_jni.cpp
    app/src/main/cpp/geode_looks_jni.cpp
    app/src/main/cpp/geode_shell_jni.cpp)
target_compile_options(geode PRIVATE ${GEODE_COMPILE_OPTIONS})
# Retain GameActivity's JNI bridge from the static archive. The separate glue object defines its own
# GameActivity_onCreate and must stay unextracted; geode_game_activity.cpp supplies the direct callback.
target_link_options(geode PRIVATE ${GEODE_LINK_OPTIONS} "-Wl,-u,Java_com_google_androidgamesdk_GameActivity_initializeNativeCode")
# Only what Java looks up leaves the library: every other name the core and the static libraries export is dropped, and
# with the names the code only they kept.
set(GEODE_EXPORTS "${CMAKE_CURRENT_SOURCE_DIR}/app/src/main/cpp/exports.map")
target_link_options(geode PRIVATE "-Wl,--version-script=${GEODE_EXPORTS}")
# Packed relocations (Android 11 and up read them) take 4 KB where the plain table took 460, and functions that came out
# the same are kept once, unless something compares their addresses.
target_link_options(geode PRIVATE -Wl,--pack-dyn-relocs=relr -Wl,--icf=safe)
set_target_properties(geode PROPERTIES LINK_DEPENDS "${GEODE_EXPORTS}")
target_link_libraries(geode PRIVATE geode_core game-activity::game-activity_static log android)
