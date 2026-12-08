# The Rust port of the engine

The engine in `core/` is C++20. This is the incremental port of it to Rust, one unit at a time,
with the C++ kept until the Rust unit is proven. The reason is memory safety: the engine parses
untrusted files and network requests, and a Rust parser makes an out-of-bounds read a test
failure instead of a crash on a user's phone.

The port follows the discipline of the `rust-anything` tool, which this project's tooling uses for
its other ports (it does not support C++):

- one unit at a time: a whole module, never a half-switched one;
- the original's behaviour is recorded and compared before anything is deleted;
- bugs are ported as they are, unless they are memory-safety defects;
- a test or a recording is never weakened to get a pass;
- no `unsafe` except minimal FFI glue, each with a `// SAFETY:` comment;
- clippy with warnings as errors; no `unwrap`/`expect`/panic on a path where the original
  returns an error;
- a panic never crosses the FFI boundary (`catch_unwind` at every `extern "C"` entry).

## Layout

```
rust/
  Cargo.toml            the workspace and the release profile (each setting justified below)
  Cargo.lock            committed: the same dependencies on every machine
  rust-toolchain.toml   the pinned Rust (1.100.1)
  GeodeRust.cmake       the Android build's integration (root CMakeLists.txt includes it)
  geode-engine/
    Cargo.toml          crate-type = ["staticlib", "rlib"]
    include/geode_engine.h   the C ABI, hand-written; held to the exports by tools/rust-header-gate.sh
    src/lib.rs          the crate root
    src/ffi.rs          the extern "C" functions (pointer checks, catch_unwind, ownership)
    src/playlist.rs     the first ported module: core/library/Playlist.cpp
```

`tools/rust/int-precision-late-rs` is deliberately not a member of this workspace: it is a
standalone developer tool with its own lock file, it is not part of the engine, and adding it
would make every engine build resolve its dependencies. It keeps building as before with
`cargo build` in its own directory.

## Building

Host (the same target the host tests link):

```sh
cd rust
cargo build --release --target x86_64-pc-windows-gnu   # Windows, MinGW g++ (the host tests' compiler)
cargo build --release                                  # Linux/macOS, the host target
cargo test --target x86_64-pc-windows-gnu               # or no --target on Linux
cargo clippy --all-targets -- -D warnings
cargo fmt --all --check
```

Android (Gradle does this through CMake; by hand it is just cargo):

```sh
rustup target add aarch64-linux-android x86_64-linux-android
cd rust
cargo build --release --target aarch64-linux-android   # the staticlib libgeode.so links
cargo build --release --target x86_64-linux-android
```

The Gradle/CI side needs, beyond the JDK/SDK/NDK it already sets up:

- rustup (preinstalled on GitHub's Ubuntu runners), and the two Android targets above
  (`.github/actions/android-build-setup/action.yml` adds them);
- a cache of `~/.cargo/registry`, `~/.cargo/git` and `rust/target` (the same action and
  `build-lint.yml` restore and save it under `rust-<os>-<run id>`);
- nothing else: `rust/rust-toolchain.toml` pins the compiler, and the build is a plain
  `cargo build` inside a CMake custom command (no Corrosion, no cargo-ndk).

## The release profile (rust/Cargo.toml), justified

Measured on the arm64 probe shared library of the playlist port (see "Size" below), same code,
one setting changed at a time:

| setting | value | size of the linked .so | why |
| --- | --- | --- | --- |
| opt-level | 3 | 5,775,848 B | 2 is 2,328 B smaller and slightly slower; `s` is 79,984 B **larger** (it blocks the inlining/dedup that shrinks std's panic path); hot parser loops matter more than 2 KB |
| lto | "fat" | 5,775,848 B | off is 400 B larger here (std is prebuilt either way), and fat LTO costs only build time; with more modules it drops more |
| codegen-units | 1 | 5,775,848 B | 16 is 23,952 B larger and slower; one unit costs build time only |
| panic | "unwind" | 5,775,848 B | "abort" saves just 7,656 B (the cost is the panic message's backtrace symbolizer, not the unwinder), and unwind lets every `extern "C"` entry contain a bug with `catch_unwind` instead of killing the app |
| strip | "debuginfo" | - | no debug sections in the shipped staticlib |

The fixed cost of Rust std is the table's real story: linking *any* std-using Rust code into a
shared library brings ~5.7 MB (mostly `std::backtrace_rs`'s gimli/addr2line symbolizer and the
panic formatting it serves). It is paid once for the engine, not per module. A future `no_std`
profile (alloc + a custom allocator and panic handler) would cut most of it, at the cost of no
`catch_unwind`: a panic would then abort the app. That trade was not taken now.

## Size and speed of the first module

- arm64 library size: the probe .so without the Rust reader is 6,344 B; with it, 5,775,848 B -
  the ~5.7 MB std cost above plus the module's own ~18 KB of text (16 `geode_engine` symbols,
  `llvm-nm --print-size`). The staticlib itself is 17.6 MB on x86_64-pc-windows-gnu
  (unstripped, all of std; the linker keeps what is used).
- Speed: on the differential corpus (100,000 generated files + the module's cases), C++ parse
  against Rust parse through the ABI, three runs each:
  - Rust release profile (opt-level 3, what ships): 1.02x, 1.08x, 1.03x (median 1.03x; the shim
    variant 0.99x-1.04x) - the same speed within this machine's noise;
  - Rust at opt-level 2, the same level as the C++ `-O2`: 1.10x, 1.13x, 1.11x (median 1.10x) -
    about a tenth slower, honestly, at matched settings.
  The C++ side of the measurement is -O2.

## The port rules for a new module

1. **Choose the unit.** Untrusted-input parsers first (files, network), then leaves with few
   dependencies and good host tests, then 300-1500 lines you can finish. Record why with a
   candidate table (the first was in the port's hand-off message).
2. **Keep the C++ interface.** `Playlist.hpp` stays the interface the engine uses. Its
   implementation becomes a shim over the Rust `extern "C"` functions
   (`core/library/PlaylistRust.cpp`), or the callers call the C functions directly when cleaner.
3. **One switch.** `GEODE_ENGINE_RUST` (CMake, default ON) / one manifest variable
   (`PLAYLIST_RUST`) picks Rust or C; the differential test builds the C++ original beside the
   Rust library. Both are buildable until the C++ is deleted.
4. **Prove equivalence, all three ways:**
   - every existing host test for the module passes against the Rust implementation,
     unmodified (`playlist_test`, switched; `playlist_cpp_test` keeps the C++);
   - a differential test (`playlist_diff_test`) feeds the module's own vectors plus at least
     100,000 generated and mutated inputs (deterministic seed) to both and compares every field
     and the wire text byte for byte. A difference is a port bug unless the C++ is undefined or
     defective: then stop, report the input and both outputs, keep the original behaviour
     unless it is a memory-safety defect;
   - Rust unit tests, `cargo clippy -- -D warnings` and `cargo fmt --check`, plus a deterministic
     mutation fuzz loop as a test where cargo-fuzz is not available.
5. **Switch, then delete.** `GEODE_ENGINE_RUST=ON` and the manifest variable become the default
   for the module in the same change that proves it. Only a later change deletes the C++ (and the
   reference macro with it).

Sanitizers: the ASan group builds `playlist_rust_asan` with the Rust library. The C++ shim is
instrumented; the Rust staticlib is not, so ASan only sees its allocations through the allocator
interceptors (a heap overflow at the boundary is still caught, one inside Rust is not). There is
no TSan entry: the reader is single-threaded and TSan cannot instrument Rust code.
