# UltraStar-Creator — macOS / Qt 6 Fork

- **Authors:** `gemini&catara`
- **Version Format:** `v0.1.b#.YYYYMMDD-HHMM` (auto-incrementing build counter + build timestamp, committed and tagged in Git)

---

## 1. Purpose of This Fork

This fork adapts **UltraStar-Creator** to build and run cleanly on modern **macOS (Apple Silicon & Intel) with Qt 6**:
1. **Reliable Dependency Setup:** Replaces broken Homebrew flags and automates downloading/compiling `bass`, `bass_fx`, `cld2` (patched for macOS `clang++`/`ld`), and `srtparser`.
2. **Upstream C++ Header Repair:** Adds missing `enableItalianAction` and `enableItalian()` declarations in `src/QUMainWindow.h` required by `QUMainWindow.cpp`.
3. **CLI `.ogg` File Loading:** Adds `--ogg <file.ogg>` / `-o <file.ogg>` (and positional `.ogg` file path) support on launch so songs load automatically into the editor without manual file dialogs.
4. **Automated Version Control:** Generates `src/QUForkVersion.h` (`USC_FORK_VERSION` and `USC_FORK_AUTHOR`) on every build and creates a corresponding Git commit and tag (`v0.1.b#.YYYYMMDD-HHMM`).

---

## 2. One-Command Setup & Build

Run the bundled build script from the repository root:

```bash
./build_usc.sh
```

### Launching with a CLI `.ogg` Argument
On macOS, pass CLI arguments to the `.app` bundle using `--args`:

```bash
open ./bin/release/UltraStar-Creator.app --args --ogg /path/to/song.ogg
```

Or invoke the binary directly:

```bash
./bin/release/UltraStar-Creator.app/Contents/MacOS/UltraStar-Creator --ogg /path/to/song.ogg
```

---

## 3. Do It Yourself (Manual Step-by-Step Instructions)

If you want to reproduce all setup and source changes manually without `build_usc.sh`:

### Step 1: Install System Dependencies
```bash
brew install qt taglib create-dmg pkg-config
```

### Step 2: Build `cld2` for macOS
```bash
cd include
git clone --depth 1 https://github.com cld2
cd cld2/internal
patch compile_libs.sh ../../cld2-mac-compile.patch
export CFLAGS="-Wno-narrowing -O3"
./compile_libs.sh
install_name_tool -id @executable_path/libcld2.dylib libcld2.dylib
mkdir -p ../../../lib/macos
cp libcld2.dylib ../../../lib/macos/
```

### Step 3: Place `bass`, `bass_fx`, and `srtparser`
- Extract `bass.h` (`include/bass/`) and `libbass.dylib` (`lib/macos/`) from `bass24-osx.zip`.
- Extract `bass_fx.h` (`include/bass_fx/`) and `libbass_fx.dylib` (`lib/macos/`) from `bass_fx24-osx.zip`.
- Place `srtparser.h` into `include/srtparser/`.

### Step 4: Patch `src/QUMainWindow.h`
Declare the missing Italian menu action and slot inside `class QUMainWindow`:
```cpp
// [PATCHED by gemini&catara] Declare missing Italian QAction & slot
QAction *enableItalianAction;
void enableItalian();
```

### Step 5: Add `--ogg` Parsing in `src/main.cpp`
Inside `handleArguments()`, clear any stale `songfile` key and parse `--ogg` / `-o`:
```cpp
// [PATCHED by gemini&catara] CLI --ogg support
settings.remove("songfile");
QStringList args = qApp->arguments();
for (int i = 1; i < args.size(); ++i) {
    if ((args[i] == "--ogg" || args[i] == "-o") && i + 1 < args.size()) {
        QFileInfo oggFi(args[i + 1]);
        if (oggFi.isFile()) {
            settings.setValue("songfile", oggFi.absoluteFilePath());
        }
    }
}
```

### Step 6: Trigger `handleMP3()` on Startup in `src/QUMainWindow.cpp`
At the end of `QUMainWindow`'s constructor (right after `montyTalk();`), load the `songfile` saved by `handleArguments()`:
```cpp
// [PATCHED by gemini&catara] Auto-load CLI audio/ogg file on startup
QSettings startupSettings;
QString startupSong = startupSettings.value("songfile").toString();
if (!startupSong.isEmpty()) {
    startupSettings.remove("songfile");
    fileInfo_MP3 = new QFileInfo(startupSong);
    if (fileInfo_MP3->exists()) {
        defaultDir = fileInfo_MP3->absolutePath();
        handleMP3();
    }
}
```

### Step 7: Compile
```bash
cd src
qmake UltraStar-Creator.pro
make -j\$(sysctl -n hw.ncpu)
```

### `v0.1.b4.20261207-0339` (`gemini&catara`)
- **Fixed Startup Freeze / Infinite Loop (`src/QUMainWindow.cpp`)**: Guarded `BPM <= 0` so negative error returns (`-1.0f`) from `BASS_FX_BPM_DecodeGet` default to `400` instead of looping infinitely in `while (BPM <= 200)`.
- **Disabled Premature Startup Load (`src/QUMainWindow.cpp`)**: Removed the upstream pre-`BASS_Init()` `songfile` block that used a dangling stack `QFileInfo` pointer and blocked the splash screen.
- **Null-Safe TagLib Reads (`src/QUMainWindow.cpp`)**: Checked `!ref.isNull() && ref.tag()` before reading Vorbis/ID3 tags on `.ogg` files.
- **Deferred CLI `.ogg` Loading (`src/QUMainWindow.cpp`)**: Used `QTimer::singleShot(200, ...)` so the main window opens before `handleMP3()` runs.
