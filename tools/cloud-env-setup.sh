#!/usr/bin/env bash
# Idempotent, non-interactive cloud environment setup for geode-app.
#
# Installs the Android SDK/NDK/CMake/emulator/Play extras, Android CLI,
# pinned agent skills, standalone Kotlin compiler (2.5.0), DirectX Shader
# Compiler (dxc), C/C++/LLVM compilers & linkers, shader/audio/perf tools,
# bundletool, Perfetto trace_processor, Python math/audio/Play API libraries,
# and Google Maven AARs/APKs/POMs.
#
# Safe to re-run: every step checks before downloading or installing.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

SUDO=""
if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
fi

SDK_DIR="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/opt/android-sdk}}"
NDK_DEFAULT_VER="28.0.13004108"
KOTLIN_VER="2.5.0"
ANDROID_SKILLS_SHA="7f7b21730a605d112ca9f79b6e40105ce7b670ee"
CHRISBANES_SKILLS_SHA="f1132f9b04edd4eb985703f8fd757aa3acbda0ed"

step() { printf '\n==> %s\n' "$1"; }

add_bashrc_line() {
    local line="$1"
    touch "$HOME/.bashrc"
    grep -qxF "$line" "$HOME/.bashrc" || echo "$line" >> "$HOME/.bashrc"
}

# ---- 1. Shell environment & local.properties -------------------------------
step "Configuring ~/.bashrc and local.properties"
sed -i '/case \$- in/,/esac/d' "$HOME/.bashrc" 2>/dev/null || true

add_bashrc_line "export ANDROID_HOME=\"$SDK_DIR\""
add_bashrc_line "export ANDROID_SDK_ROOT=\"$SDK_DIR\""
add_bashrc_line "export ANDROID_NDK_HOME=\"$SDK_DIR/ndk/$NDK_DEFAULT_VER\""
add_bashrc_line 'export KOTLIN_HOME="$HOME/.local/share/kotlinc"'
add_bashrc_line 'export PATH="$HOME/.local/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$ANDROID_HOME/build-tools/36.0.0:$ANDROID_NDK_HOME/shader-tools/linux-x86_64:$PATH"'

if [ -d /opt/ms-playwright ]; then
    CHROMIUM_BIN="$(find /opt/ms-playwright -maxdepth 4 -type f -name chrome -executable 2>/dev/null | head -n 1 || true)"
    if [ -z "$CHROMIUM_BIN" ]; then
        CHROMIUM_BIN="$(find /opt/ms-playwright -maxdepth 4 -type f -name headless_shell -executable 2>/dev/null | head -n 1 || true)"
    fi
    if [ -n "$CHROMIUM_BIN" ]; then
        add_bashrc_line "export MUSICVIZ_CHROMIUM=\"$CHROMIUM_BIN\""
    fi
fi

mkdir -p "$HOME/.local/bin" "$HOME/.local/share"
export ANDROID_HOME="$SDK_DIR"
export ANDROID_SDK_ROOT="$SDK_DIR"
export ANDROID_NDK_HOME="$SDK_DIR/ndk/$NDK_DEFAULT_VER"
export PATH="$HOME/.local/bin:$SDK_DIR/cmdline-tools/latest/bin:$SDK_DIR/platform-tools:$SDK_DIR/emulator:$SDK_DIR/build-tools/36.0.0:$SDK_DIR/ndk/$NDK_DEFAULT_VER/shader-tools/linux-x86_64:$PATH"

LOCAL_PROPS="$REPO_ROOT/local.properties"
if [ ! -f "$LOCAL_PROPS" ]; then
    printf 'sdk.dir=%s\n' "$SDK_DIR" > "$LOCAL_PROPS"
elif ! grep -q '^sdk.dir=' "$LOCAL_PROPS"; then
    printf 'sdk.dir=%s\n' "$SDK_DIR" >> "$LOCAL_PROPS"
fi

# ---- 2. Native git submodules ----------------------------------------------
step "Ensuring native git submodules are initialized"
if git submodule status --recursive | grep -qE '^[-+]'; then
    git submodule update --init --recursive
else
    echo "All submodules already initialized"
fi

# ---- 3. Android SDK, NDK, CMake, Emulator & Play extras --------------------
step "Ensuring Android SDK, NDK, CMake, emulator, and extras"
SDKMANAGER="$SDK_DIR/cmdline-tools/latest/bin/sdkmanager"
if [ ! -x "$SDKMANAGER" ]; then
    echo "Bootstrapping Android cmdline-tools into $SDK_DIR"
    TMP_ZIP="$(mktemp -t android-cmdline-tools-XXXXXX.zip)"
    curl -fsSL -o "$TMP_ZIP" "https://dl.google.com/android/repository/commandlinetools-linux-16111833_latest.zip"
    mkdir -p "$SDK_DIR/cmdline-tools"
    unzip -q -o "$TMP_ZIP" -d "$SDK_DIR/cmdline-tools"
    rm -f "$TMP_ZIP"
    if [ -d "$SDK_DIR/cmdline-tools/cmdline-tools" ]; then
        rm -rf "$SDK_DIR/cmdline-tools/latest"
        mv "$SDK_DIR/cmdline-tools/cmdline-tools" "$SDK_DIR/cmdline-tools/latest"
    fi
fi

# Format: sdk_package_id|relative_check_path
SDK_ITEMS=(
    "platform-tools|platform-tools"
    "platforms;android-33|platforms/android-33"
    "platforms;android-36|platforms/android-36"
    "platforms;android-37.0|platforms/android-37.0"
    "platforms;android-37.1|platforms/android-37.1"
    "platforms;android-37.2|platforms/android-37.2"
    "build-tools;36.0.0|build-tools/36.0.0"
    "build-tools;36.1.0|build-tools/36.1.0"
    "build-tools;37.0.0|build-tools/37.0.0"
    "ndk;28.0.13004108|ndk/28.0.13004108"
    "ndk;29.0.14206865|ndk/29.0.14206865"
    "cmake;3.22.1|cmake/3.22.1"
    "cmake;3.31.6|cmake/3.31.6"
    "cmake;4.4.5|cmake/4.4.5"
    "sources;android-36|sources/android-36"
    "sources;android-37.1|sources/android-37.1"
    "emulator|emulator"
    "system-images;android-36;google_apis;x86_64|system-images/android-36/google_apis/x86_64"
    "system-images;android-37.1;google_apis_playstore_ps16k;x86_64|system-images/android-37.1/google_apis_playstore_ps16k/x86_64"
    "extras;google;google_play_services|extras/google/google_play_services"
    "extras;google;market_licensing|extras/google/market_licensing"
    "extras;google;market_apk_expansion|extras/google/market_apk_expansion"
    "extras;google;auto|extras/google/auto"
    "extras;google;m2repository|extras/google/m2repository"
    "extras;android;m2repository|extras/android/m2repository"
)

NEED_SDK=()
if [ -f "$SDK_DIR/cmdline-tools/latest/source.properties" ]; then
    CMDLINE_REV="$(sed -n 's/^Pkg\.Revision=\([0-9]*\).*/\1/p' "$SDK_DIR/cmdline-tools/latest/source.properties" | head -n 1 || true)"
    if [ "${CMDLINE_REV:-0}" -lt 24 ]; then
        NEED_SDK+=("cmdline-tools;latest")
    fi
fi
for entry in "${SDK_ITEMS[@]}"; do
    IFS='|' read -r pkg rel <<< "$entry"
    [ -d "$SDK_DIR/$rel" ] || NEED_SDK+=("$pkg")
done

if [ "${#NEED_SDK[@]}" -gt 0 ]; then
    yes | "$SDKMANAGER" --sdk_root="$SDK_DIR" --licenses >/dev/null 2>&1 || true
    if ! "$SDKMANAGER" --sdk_root="$SDK_DIR" --channel=3 "${NEED_SDK[@]}" < /dev/null; then
        echo "warning: batch sdkmanager install failed; retrying individually"
        for pkg in "${NEED_SDK[@]}"; do
            "$SDKMANAGER" --sdk_root="$SDK_DIR" --channel=3 "$pkg" < /dev/null || echo "warning: failed to install $pkg"
        done
    fi
    if [ -d "$SDK_DIR/cmdline-tools/latest-2" ]; then
        rm -rf "$SDK_DIR/cmdline-tools/latest-prev"
        mv "$SDK_DIR/cmdline-tools/latest" "$SDK_DIR/cmdline-tools/latest-prev"
        mv "$SDK_DIR/cmdline-tools/latest-2" "$SDK_DIR/cmdline-tools/latest"
        rm -rf "$SDK_DIR/cmdline-tools/latest-prev"
    fi
else
    echo "All Android SDK/NDK/CMake/emulator/extras packages already installed"
fi

# ---- 4. Google Android CLI -------------------------------------------------
step "Ensuring Android CLI"
if [ ! -x "$HOME/.local/bin/android" ] && ! command -v android >/dev/null 2>&1; then
    curl -fsSL https://dl.google.com/android/cli/latest/linux_x86_64/install.sh | bash
else
    echo "Android CLI already installed"
fi

# ---- 5. Pinned agent skills ------------------------------------------------
step "Ensuring pinned skill sets in .claude/skills"
if [ ! -d "$REPO_ROOT/.claude/skills" ] || [ -z "$(find "$REPO_ROOT/.claude/skills" -maxdepth 2 -name SKILL.md 2>/dev/null | head -n 1)" ]; then
    mkdir -p "$REPO_ROOT/.claude/skills" "$REPO_ROOT/.git/info"
    fetch_skills() {
        local repo="$1" sha="$2" tmp
        tmp="$(mktemp -d)"
        if git -C "$tmp" init -q && git -C "$tmp" fetch -q --depth 1 "https://github.com/$repo" "$sha" &&
            git -C "$tmp" checkout -q FETCH_HEAD; then
            find "$tmp" -name SKILL.md -not -path '*/.git/*' | while read -r skill_md; do
                local dir name
                dir="$(dirname "$skill_md")"
                name="$(basename "$dir")"
                if [ -e ".claude/skills/$name" ] && ! grep -qx "/.claude/skills/$name/" .git/info/exclude 2>/dev/null; then
                    echo "warning: $repo skill $name clashes with a tracked skill; skipped"
                    continue
                fi
                rm -rf ".claude/skills/$name"
                cp -r "$dir" ".claude/skills/$name"
                grep -qx "/.claude/skills/$name/" .git/info/exclude 2>/dev/null ||
                    echo "/.claude/skills/$name/" >> .git/info/exclude
            done
        else
            echo "warning: could not fetch $repo@$sha"
        fi
        rm -rf "$tmp"
    }
    fetch_skills android/skills "$ANDROID_SKILLS_SHA"
    fetch_skills chrisbanes/skills "$CHRISBANES_SKILLS_SHA"
else
    echo "Pinned skill sets already present ($(find "$REPO_ROOT/.claude/skills" -maxdepth 2 -name SKILL.md | wc -l) skills)"
fi

# ---- 6. System compilers, linkers, shader, graphics, audio & perf tools ----
step "Ensuring apt compilers, linkers, shader, graphics, audio, and perf packages"
if command -v apt-get >/dev/null 2>&1; then
    APT_PKGS=(
        gcc-14 g++-14 clang clangd clang-format clang-tidy lld mold llvm-18 lldb gdb valgrind
        ccache ninja-build pkg-config binutils strace patchelf
        glslc glslang-tools spirv-tools spirv-cross libgles-dev libegl-dev libgl-dev
        libgl1-mesa-dri mesa-utils libgbm-dev libdrm-dev libosmesa6-dev libglm-dev
        libeigen3-dev libvulkan-dev vulkan-tools
        ffmpeg sox libsox-fmt-all libsndfile1-dev libfftw3-dev libsamplerate0-dev
        libebur128-dev libkissfft-dev libasound2-dev
    )
    MISSING_APT=()
    for pkg in "${APT_PKGS[@]}"; do
        dpkg -s "$pkg" >/dev/null 2>&1 || MISSING_APT+=("$pkg")
    done
    if [ "${#MISSING_APT[@]}" -gt 0 ]; then
        DEBIAN_FRONTEND=noninteractive $SUDO apt-get update -q
        INSTALLABLE=()
        for pkg in "${MISSING_APT[@]}"; do
            if apt-cache show "$pkg" >/dev/null 2>&1; then
                INSTALLABLE+=("$pkg")
            else
                echo "warning: apt package unavailable: $pkg"
            fi
        done
        if [ "${#INSTALLABLE[@]}" -gt 0 ]; then
            DEBIAN_FRONTEND=noninteractive $SUDO apt-get install -y \
                -o Dpkg::Options::="--force-confdef" \
                -o Dpkg::Options::="--force-confold" \
                "${INSTALLABLE[@]}"
        fi
    else
        echo "All apt packages already installed"
    fi
fi

# ---- 7. Standalone Kotlin compiler (2.5.0) ---------------------------------
step "Ensuring standalone Kotlin compiler ($KOTLIN_VER)"
if [ ! -x "$HOME/.local/share/kotlinc/bin/kotlinc" ]; then
    TMP_KT="$(mktemp -d)"
    curl -fsSL -o "$TMP_KT/kotlin-compiler-$KOTLIN_VER.zip" \
        "https://github.com/JetBrains/kotlin/releases/download/v$KOTLIN_VER/kotlin-compiler-$KOTLIN_VER.zip"
    curl -fsSL -o "$TMP_KT/kotlin-compiler-$KOTLIN_VER.zip.sha256" \
        "https://github.com/JetBrains/kotlin/releases/download/v$KOTLIN_VER/kotlin-compiler-$KOTLIN_VER.zip.sha256"
    EXPECTED_SHA="$(awk '{print $1}' "$TMP_KT/kotlin-compiler-$KOTLIN_VER.zip.sha256")"
    echo "$EXPECTED_SHA  $TMP_KT/kotlin-compiler-$KOTLIN_VER.zip" | sha256sum -c -
    rm -rf "$HOME/.local/share/kotlinc"
    unzip -q "$TMP_KT/kotlin-compiler-$KOTLIN_VER.zip" -d "$HOME/.local/share"
    rm -rf "$TMP_KT"
fi
for bin in kotlinc kotlin kapt kotlinc-jvm; do
    if [ -x "$HOME/.local/share/kotlinc/bin/$bin" ]; then
        ln -sfn "$HOME/.local/share/kotlinc/bin/$bin" "$HOME/.local/bin/$bin"
    fi
done
echo "kotlinc ready"

# ---- 8. DirectX Shader Compiler (dxc) --------------------------------------
step "Ensuring DirectX Shader Compiler (dxc)"
if [ ! -x "$HOME/.local/bin/dxc" ]; then
    DXC_URL="$(curl -fsSL https://api.github.com/repos/microsoft/DirectXShaderCompiler/releases/latest \
        | jq -r '[.assets[] | select(.name | test("^linux_dxc_.*x86_x64\\.tar\\.gz$")) | .browser_download_url][0]')"
    if [ -n "$DXC_URL" ] && [ "$DXC_URL" != "null" ]; then
        TMP_DXC="$(mktemp -d)"
        curl -fsSL -o "$TMP_DXC/dxc.tar.gz" "$DXC_URL"
        mkdir -p "$HOME/.local/share/dxc"
        rm -rf "$HOME/.local/share/dxc"/*
        tar -xzf "$TMP_DXC/dxc.tar.gz" -C "$HOME/.local/share/dxc"
        rm -rf "$TMP_DXC"
        DXC_BIN="$(find "$HOME/.local/share/dxc" -type f -name dxc -executable | head -n 1)"
        DXC_LIB="$(find "$HOME/.local/share/dxc" -type f -name 'libdxcompiler.so*' -exec dirname {} \; | head -n 1)"
        cat > "$HOME/.local/bin/dxc" <<WRAP
#!/usr/bin/env bash
export LD_LIBRARY_PATH="${DXC_LIB}:\${LD_LIBRARY_PATH:-}"
exec "${DXC_BIN}" "\$@"
WRAP
        chmod +x "$HOME/.local/bin/dxc"
    else
        echo "warning: could not resolve dxc release URL"
    fi
else
    echo "dxc already installed"
fi

# ---- 9. Google bundletool & Perfetto trace_processor -----------------------
step "Ensuring bundletool and Perfetto trace_processor"
if [ ! -x "$HOME/.local/bin/bundletool" ] || [ ! -f "$HOME/.local/share/bundletool/bundletool-all.jar" ]; then
    mkdir -p "$HOME/.local/share/bundletool"
    BT_URL="$(curl -fsSL https://api.github.com/repos/google/bundletool/releases/latest \
        | jq -r '[.assets[] | select(.name | test("^bundletool-all-.*\\.jar$")) | .browser_download_url][0]')"
    if [ -n "$BT_URL" ] && [ "$BT_URL" != "null" ]; then
        curl -fsSL -o "$HOME/.local/share/bundletool/bundletool-all.jar" "$BT_URL"
        cat > "$HOME/.local/bin/bundletool" <<'WRAP'
#!/usr/bin/env bash
exec java -jar "$HOME/.local/share/bundletool/bundletool-all.jar" "$@"
WRAP
        chmod +x "$HOME/.local/bin/bundletool"
    fi
else
    echo "bundletool already installed"
fi

if [ ! -x "$HOME/.local/bin/trace_processor" ]; then
    if curl -fsSL -o "$HOME/.local/bin/trace_processor" https://get.perfetto.dev/trace_processor; then
        chmod +x "$HOME/.local/bin/trace_processor"
    else
        echo "warning: could not download Perfetto trace_processor"
    fi
else
    echo "trace_processor already installed"
fi

# ---- 10. Python Play API, Perfetto, shader math & audio/MIR libraries ------
step "Ensuring Python libraries"
if ! python3 -c '
import importlib
mods = [
    "googleapiclient", "google.auth", "perfetto",
    "numpy", "scipy", "matplotlib", "skimage", "imageio",
    "glm", "colour", "moderngl", "trimesh",
    "fontTools", "pathops", "uharfbuzz",
    "librosa", "soundfile", "pyloudnorm", "mutagen", "pydub",
]
for m in mods:
    importlib.import_module(m)
' >/dev/null 2>&1; then
    pip3 install --upgrade \
        google-api-python-client google-auth google-auth-oauthlib google-auth-httplib2 perfetto \
        numpy scipy matplotlib scikit-image imageio pyglm colour-science moderngl trimesh fonttools skia-pathops uharfbuzz \
        librosa soundfile pyloudnorm mutagen pydub
else
    echo "All 20 Python packages already importable"
fi

# ---- 11. Google Maven Play, AGDK, Audio, Perf & Testing artifacts ----------
step "Ensuring Google Maven artifacts in ~/.m2/repository"
GMAVEN="https://dl.google.com/dl/android/maven2"
M2="$HOME/.m2/repository"
GMAVEN_ITEMS=(
    "com.android.billingclient:billing:9.2.1:aar"
    "com.google.android.play:app-update-ktx:2.1.0:aar"
    "com.google.android.play:review-ktx:2.0.2:aar"
    "com.google.android.play:asset-delivery-ktx:2.3.0:aar"
    "com.google.android.play:feature-delivery-ktx:2.1.0:aar"
    "com.google.android.play:integrity:1.4.0:aar"
    "com.google.oboe:oboe:1.11.2:aar"
    "androidx.games:games-activity:4.4.2:aar"
    "androidx.games:games-frame-pacing:2.1.3:aar"
    "androidx.metrics:metrics-performance:1.0.0:aar"
    "androidx.tracing:tracing:2.0.5:aar"
    "androidx.profileinstaller:profileinstaller:1.4.1:aar"
    "androidx.benchmark:benchmark-macro-junit4:1.3.4:aar"
    "androidx.benchmark:benchmark-junit4:1.3.4:aar"
    "androidx.test:core-ktx:1.7.0:aar"
    "androidx.test:runner:1.7.0:aar"
    "androidx.test:rules:1.7.0:aar"
    "androidx.test.ext:junit:1.3.0:aar"
    "androidx.test.espresso:espresso-core:3.7.0:aar"
    "androidx.test.uiautomator:uiautomator:2.4.1:aar"
    "androidx.test:orchestrator:1.6.1:apk"
)
FETCHED_M2=0
for item in "${GMAVEN_ITEMS[@]}"; do
    IFS=':' read -r group artifact version ext <<< "$item"
    gpath="${group//./\/}"
    dir="$M2/$gpath/$artifact/$version"
    mkdir -p "$dir"
    if [ ! -f "$dir/$artifact-$version.pom" ]; then
        curl -fsSL -o "$dir/$artifact-$version.pom" "$GMAVEN/$gpath/$artifact/$version/$artifact-$version.pom" || rm -f "$dir/$artifact-$version.pom"
        FETCHED_M2=$((FETCHED_M2 + 1))
    fi
    if [ ! -f "$dir/$artifact-$version.$ext" ]; then
        curl -fsSL -o "$dir/$artifact-$version.$ext" "$GMAVEN/$gpath/$artifact/$version/$artifact-$version.$ext" || rm -f "$dir/$artifact-$version.$ext"
        FETCHED_M2=$((FETCHED_M2 + 1))
    fi
done
if [ "$FETCHED_M2" -eq 0 ]; then
    echo "All Google Maven artifacts already cached"
else
    echo "Downloaded $FETCHED_M2 Google Maven file(s)"
fi

echo ""
echo "cloud-env-setup: done"
