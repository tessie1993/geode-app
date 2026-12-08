# The Rust engine library (rust/geode-engine) for the native build.
#
# Included by the root CMakeLists.txt when GEODE_ENGINE_RUST is ON (the default). It builds the
# crate once per configured ABI with plain `cargo build` - no extra CMake package, nothing to
# download - and exposes the resulting staticlib as the imported target `geode_engine_rust`,
# which libgeode links.
#
# Why not Corrosion or cargo-ndk: Corrosion (MIT) is a whole CMake package for importing Cargo
# projects and their dependencies; this is one crate with no C dependencies, so a custom command
# is smaller than the integration it would replace. cargo-ndk is a cargo subcommand that also
# wraps Gradle's ABI layout; the Gradle build already drives CMake per ABI, so it would be a
# second wrapper around the same `cargo build`.
#
# The Rust staticlib is made for the ABI's Rust target; it needs no NDK linker (a staticlib is
# archived, not linked), and libgeode.so's final link - clang++ from the NDK - resolves Rust std
# against the same libc/libunwind/liblog as the C++ (see the INTERFACE libraries below).

if(NOT DEFINED GEODE_RUST_DIR)
    set(GEODE_RUST_DIR ${CMAKE_CURRENT_LIST_DIR})
endif()

find_program(CARGO_EXECUTABLE cargo REQUIRED)
if(NOT EXISTS ${GEODE_RUST_DIR}/Cargo.lock)
    message(FATAL_ERROR "rust/Cargo.lock is missing: run `cargo generate-lockfile` in ${GEODE_RUST_DIR} and commit it")
endif()

if(ANDROID)
    if(ANDROID_ABI STREQUAL "arm64-v8a")
        set(GEODE_RUST_TARGET aarch64-linux-android)
    elseif(ANDROID_ABI STREQUAL "x86_64")
        set(GEODE_RUST_TARGET x86_64-linux-android)
    else()
        # armeabi-v7a, x86 and riscv64 are not part of this project's ABIs (app/build.gradle.kts).
        message(FATAL_ERROR "geode-engine: no Rust target for Android ABI '${ANDROID_ABI}'")
    endif()
else()
    # A host CMake build (not the product build): rustc's own host target.
    execute_process(COMMAND ${CARGO_EXECUTABLE} -vV OUTPUT_VARIABLE _cargo_vv)
    string(REGEX MATCH "host: ([A-Za-z0-9_-]+)" _host_match "${_cargo_vv}")
    if(NOT _host_match)
        message(FATAL_ERROR "geode-engine: cannot read cargo's host target")
    endif()
    set(GEODE_RUST_TARGET ${CMAKE_MATCH_1})
endif()

set(GEODE_RUST_TARGET_DIR ${GEODE_RUST_DIR}/target)
# rustc names a staticlib lib<name>.a on every target (on Windows too: it is an archive, not a .lib).
set(GEODE_RUST_LIB ${GEODE_RUST_TARGET_DIR}/${GEODE_RUST_TARGET}/release/libgeode_engine.a)
set(GEODE_RUST_MANIFEST ${GEODE_RUST_DIR}/geode-engine/Cargo.toml)

file(GLOB_RECURSE GEODE_RUST_SOURCES CONFIGURE_DEPENDS ${GEODE_RUST_DIR}/geode-engine/src/*.rs)
set(GEODE_RUST_INPUTS ${GEODE_RUST_SOURCES} ${GEODE_RUST_MANIFEST} ${GEODE_RUST_DIR}/Cargo.toml
    ${GEODE_RUST_DIR}/Cargo.lock ${GEODE_RUST_DIR}/rust-toolchain.toml)

add_custom_command(
    OUTPUT ${GEODE_RUST_LIB}
    COMMAND ${CARGO_EXECUTABLE} build --release --target ${GEODE_RUST_TARGET} --manifest-path ${GEODE_RUST_MANIFEST}
    # The Gradle build runs one CMake per ABI at once: one target directory, cargo's own lock around it.
    WORKING_DIRECTORY ${GEODE_RUST_DIR}
    DEPENDS ${GEODE_RUST_INPUTS}
    COMMENT "cargo build --release --target ${GEODE_RUST_TARGET} (geode-engine)"
    VERBATIM)

add_custom_target(geode_engine_rust_build DEPENDS ${GEODE_RUST_LIB})

add_library(geode_engine_rust STATIC IMPORTED GLOBAL)
set_target_properties(geode_engine_rust PROPERTIES IMPORTED_LOCATION ${GEODE_RUST_LIB})
# The header of the Rust exports, and the C ABI's includes.
set_target_properties(geode_engine_rust PROPERTIES
    INTERFACE_INCLUDE_DIRECTORIES ${GEODE_RUST_DIR}/geode-engine/include)
if(ANDROID)
    # What rustc reports as a staticlib's native libraries for the Android targets:
    # `cargo rustc --release --target <t> -p geode-engine -- --print native-static-libs`
    # (-ldl -llog -lunwind -ldl -lm -lc): the NDK's libc, libunwind, liblog and libdl.
    set_target_properties(geode_engine_rust PROPERTIES INTERFACE_LINK_LIBRARIES "unwind;log;dl")
endif()
