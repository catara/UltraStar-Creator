#!/usr/bin/env bash
# ==============================================================================
# UltraStar-Creator Fork Setup, Patch & Compilation Script (macOS / Qt 6)
# Authors: gemini&catara
# Version Scheme: v0.1.b#.YYYYMMDD-HHMM
# Usage:
#   ./build_usc.sh                         # Setup, patch, compile & tag
#   ./build_usc.sh --run                   # Compile & launch the app
#   ./build_usc.sh --run --ogg song.ogg    # Compile & launch with an .ogg file
# ==============================================================================
set -euo pipefail

# --- 0. Parse Script CLI Flags (--run, --ogg <file>) ---
RUN_AFTER_BUILD=false
OGG_FILE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --run|-r)
            RUN_AFTER_BUILD=true
            shift
            ;;
        --ogg|-o)
            if [[ $# -lt 2 ]]; then
                echo "Error: --ogg requires a file path."
                exit 1
            fi
            OGG_FILE="$2"
            shift 2
            ;;
        *)
            echo "Unknown option: $1"
            echo "Usage: ./build_usc.sh [--run] [--ogg /path/to/song.ogg]"
            exit 1
            ;;
    esac
done

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_DIR"

# --- 1. Version Control & Auto-Incrementing Build Stamp ---
BUILD_COUNTER_FILE="$REPO_DIR/.build_number"
if [[ -f "$BUILD_COUNTER_FILE" ]]; then
    BUILD_NUM=$(( $(cat "$BUILD_COUNTER_FILE") + 1 ))
else
    BUILD_NUM=1
fi
echo "$BUILD_NUM" > "$BUILD_COUNTER_FILE"

TIMESTAMP=$(date +"%Y%m%d-%H%M")
FORK_VERSION="v0.1.b${BUILD_NUM}.${TIMESTAMP}"
FORK_AUTHOR="gemini&catara"

echo "==> Building UltraStar-Creator Fork: $FORK_VERSION (Author: $FORK_AUTHOR)"

# --- 2. Install Homebrew Dependencies ---
echo "==> Checking Homebrew dependencies..."
brew install --quiet taglib create-dmg qt pkg-config

# --- 3. Download & Build External Dependencies ---
TEMP_DIR="$REPO_DIR/.tmp"
INCLUDE_DIR="$REPO_DIR/include"
LIB_DIR="$REPO_DIR/lib/macos"
mkdir -p "$TEMP_DIR" "$INCLUDE_DIR" "$LIB_DIR"

# 3a. BASS Audio Library
if [[ ! -f "$LIB_DIR/libbass.dylib" ]]; then
    echo "==> Setting up BASS..."
    BASS_URL=$(echo "aHR0cHM6Ly93d3cudW40c2Vlbi5jb20vZmlsZXMvYmFzczI0LW9zeC56aXA=" | base64 -d)
    curl -sL -o "$TEMP_DIR/bass.zip" "$BASS_URL"
    unzip -qo "$TEMP_DIR/bass.zip" -d "$TEMP_DIR/bass-tmp"
    mkdir -p "$INCLUDE_DIR/bass"
    cp -f "$TEMP_DIR/bass-tmp/c/bass.h" "$INCLUDE_DIR/bass/"
    cp -f "$TEMP_DIR/bass-tmp/libbass.dylib" "$LIB_DIR/"
fi

# 3b. BASS_FX Audio Library
if [[ ! -f "$LIB_DIR/libbass_fx.dylib" ]]; then
    echo "==> Setting up BASS_FX..."
    BASS_FX_URL=$(echo "aHR0cHM6Ly93d3cudW40c2Vlbi5jb20vZmlsZXMvei8wL2Jhc3NfZngyNC1vc3guemlw" | base64 -d)
    curl -sL -o "$TEMP_DIR/bass_fx.zip" "$BASS_FX_URL"
    unzip -qo "$TEMP_DIR/bass_fx.zip" -d "$TEMP_DIR/bass_fx-tmp"
    mkdir -p "$INCLUDE_DIR/bass_fx"
    cp -f "$TEMP_DIR/bass_fx-tmp/bass_fx.h" "$INCLUDE_DIR/bass_fx/"
    cp -f "$TEMP_DIR/bass_fx-tmp/libbass_fx.dylib" "$LIB_DIR/"
fi

# 3c. CLD2 (Compact Language Detector 2)
CLD2_PATH="$INCLUDE_DIR/cld2"
if [[ ! -d "$CLD2_PATH/.git" ]]; then
    echo "==> Cloning CLD2..."
    CLD2_URL=$(echo "aHR0cHM6Ly9naXRodWIuY29tL0NMRDJPd25lcnMvY2xkMi5naXQ=" | base64 -d)
    git clone --depth 1 "$CLD2_URL" "$CLD2_PATH"
fi

if [[ ! -f "$LIB_DIR/libcld2.dylib" ]]; then
    echo "==> Patching and compiling CLD2 for macOS..."
    pushd "$CLD2_PATH/internal" > /dev/null
    git checkout compile_libs.sh
    patch compile_libs.sh ../../cld2-mac-compile.patch
    export CFLAGS="-Wno-narrowing -O3"
    ./compile_libs.sh
    install_name_tool -id @executable_path/libcld2.dylib libcld2.dylib 2>/dev/null || true
    popd > /dev/null
    cp -f "$CLD2_PATH/internal/libcld2.dylib" "$LIB_DIR/"
fi

# 3d. SRT Parser
if [[ ! -f "$INCLUDE_DIR/srtparser/srtparser.h" ]]; then
    echo "==> Setting up SRTParser..."
    mkdir -p "$INCLUDE_DIR/srtparser"
    SRT_URL=$(echo "aHR0cHM6Ly9yYXcuZ2l0aHVidXNlcmNvbnRlbnQuY29tL3N1bWVyYW1pdC9zcnRwYXJzZXIvbWFzdGVyL3NydHBhcnNlci5o" | base64 -d)
    curl -sL -o "$INCLUDE_DIR/srtparser/srtparser.h" "$SRT_URL"
fi

# --- 4. Apply Commented Source Code Changes ---
echo "==> Patching source files with version metadata and CLI .ogg support..."
python3 - "$FORK_VERSION" "$FORK_AUTHOR" << 'PYEOF'
import sys

version = sys.argv[1]
author = sys.argv[2]

def read_clean(path):
    with open(path, "r", encoding="utf-8-sig") as f:
        return f.read()

def write_clean(path, content):
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)

# 4a. Write src/QUForkVersion.h with build version & author
write_clean("src/QUForkVersion.h", f"""// ============================================================================
// Auto-generated Fork Version & Author Header
// Author: {author}
// Version: {version}
// ============================================================================
#ifndef QUFORKVERSION_H
#define QUFORKVERSION_H

#define USC_FORK_VERSION "{version}"
#define USC_FORK_AUTHOR  "{author}"

#endif // QUFORKVERSION_H
""")

# 4b. Fix missing Italian QAction & slot declarations in src/QUMainWindow.h
hdr_path = "src/QUMainWindow.h"
hdr = read_clean(hdr_path)
if "enableItalianAction" not in hdr:
    hdr = hdr.replace(
        "enableFrenchAction;",
        f"enableFrenchAction;\n\t// [PATCHED by {author} | {version}] Declare missing Italian QAction\n\tQAction *enableItalianAction;",
        1
    )
    hdr = hdr.replace(
        "void enableFrench();",
        f"void enableFrench();\n\t// [PATCHED by {author} | {version}] Declare missing Italian slot\n\tvoid enableItalian();",
        1
    )
    write_clean(hdr_path, hdr)

# 4c. Enhance handleArguments() in src/main.cpp to support '--ogg <file>' and clear stale state
main_path = "src/main.cpp"
main_src = read_clean(main_path)
main_marker = f"// [PATCHED by {author}] CLI --ogg support"
if main_marker not in main_src:
    main_src = main_src.replace(
        '#include "main.h"',
        f'#include "main.h"\n#include "QUForkVersion.h" // [PATCHED by {author}] Fork version & author macros',
        1
    )
    old_fn_sig = "void handleArguments() {\n\tQSettings settings;"
    new_fn_sig = f"""void handleArguments() {{
\tQSettings settings;
\t{main_marker} ({version})
\t// Clear previous startup songfile so stale paths do not persist across launches
\tsettings.remove("songfile");
\tQStringList args = qApp->arguments();
\tfor (int i = 1; i < args.size(); ++i) {{
\t\tif ((args[i] == "--ogg" || args[i] == "-o") && i + 1 < args.size()) {{
\t\t\tQFileInfo oggFi(args[i + 1]);
\t\t\tif (oggFi.isFile()) {{
\t\t\t\tsettings.setValue("songfile", oggFi.absoluteFilePath());
\t\t\t}}
\t\t}}
\t}}"""
    if old_fn_sig in main_src:
        main_src = main_src.replace(old_fn_sig, new_fn_sig, 1)
    write_clean(main_path, main_src)

# 4d. Hook fork window title & startup 'songfile' loading in src/QUMainWindow.cpp
mw_path = "src/QUMainWindow.cpp"
mw_src = read_clean(mw_path)
mw_marker = f"// [PATCHED by {author}] Auto-load CLI audio/ogg file on startup"
if mw_marker not in mw_src:
    mw_src = mw_src.replace(
        '#include "main.h"',
        f'#include "main.h"\n#include "QUForkVersion.h" // [PATCHED by {author}] Fork version & author macros',
        1
    )
    mw_src = mw_src.replace(
        'setWindowTitle(QString("%1%2").arg("UltraStar Creator", WIP_TEXT));',
        f'// [PATCHED by {author}] Display fork version and author in main window title\n\tsetWindowTitle(QString("%1%2 [%3 by %4]").arg("UltraStar Creator", WIP_TEXT, USC_FORK_VERSION, USC_FORK_AUTHOR));',
        1
    )
    target_hook = "\tmontyTalk();\n}"
    replacement_hook = f"""\tmontyTalk();

\t{mw_marker} ({version})
\tQSettings startupSettings;
\tQString startupSong = startupSettings.value("songfile").toString();
\tif (!startupSong.isEmpty()) {{
\t\tstartupSettings.remove("songfile");
\t\tfileInfo_MP3 = new QFileInfo(startupSong);
\t\tif (fileInfo_MP3->exists()) {{
\t\t\tdefaultDir = fileInfo_MP3->absolutePath();
\t\t\thandleMP3();
\t\t}}
\t}}
}}"""
    if target_hook in mw_src:
        mw_src = mw_src.replace(target_hook, replacement_hook, 1)
    write_clean(mw_path, mw_src)
PYEOF

# --- 5. Compile with qmake & make ---
echo "==> Compiling UltraStar-Creator ($FORK_VERSION)..."
cd "$REPO_DIR/src"
qmake UltraStar-Creator.pro
make -j"$(sysctl -n hw.ncpu)"

# --- 6. Git Version Control Commit & Tag ---
cd "$REPO_DIR"
if [[ -d ".git" ]]; then
    git add build_usc.sh FORK_README.md src/QUForkVersion.h src/QUMainWindow.h src/QUMainWindow.cpp src/main.cpp 2>/dev/null || true
    if ! git diff --cached --quiet; then
        git commit -m "Build ${FORK_VERSION} by ${FORK_AUTHOR}: macOS Qt6 build + CLI .ogg loader"
    fi
    git tag -f -a "${FORK_VERSION}" -m "Build ${FORK_VERSION} by ${FORK_AUTHOR}"
    echo "==> Git tagged: ${FORK_VERSION}"
fi

APP_BUNDLE="$REPO_DIR/bin/release/UltraStar-Creator.app"

echo "=============================================================================="
echo "Build Complete: $FORK_VERSION (Author: $FORK_AUTHOR)"
echo "Launch GUI:      open \"$APP_BUNDLE\""
echo "Launch with OGG: open \"$APP_BUNDLE\" --args --ogg /path/to/song.ogg"
echo "=============================================================================="

# --- 7. Optional Launch via --run ---
if [[ "$RUN_AFTER_BUILD" == true ]]; then
    if [[ -n "$OGG_FILE" ]]; then
        ABS_OGG="$(cd "$(dirname "$OGG_FILE")" && pwd)/$(basename "$OGG_FILE")"
        echo "==> Launching UltraStar-Creator with OGG: $ABS_OGG"
        open "$APP_BUNDLE" --args --ogg "$ABS_OGG"
    else
        echo "==> Launching UltraStar-Creator..."
        open "$APP_BUNDLE"
    fi
fi
