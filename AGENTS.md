# AGENTS.md

Guidance for coding agents working in the `metalinfo` repository.

## Project Overview

`metalinfo` is a small, zero-dependency macOS CLI utility written in C++20 and Objective-C++ (`-fobjc-arc`) that enumerates all Metal devices via `MTLCopyAllDevices()` and prints their properties, limits, features, GPU families, sample counts, texture alignments, and counters in aligned Unicode tables.

## Repository Layout

- `src/main.mm` — Program entry point (`main` inside `@autoreleasepool` calling `metalinfo::Main()`) and all Metal device queries and table builders (`Build*Table`, `DumpDeviceInfo`). Requires ARC (`static_assert(__has_feature(objc_arc))`).
- `src/table.h`, `src/table.cc` — Pure C++20 table/banner layout engine (`Table`, `Style`, `RenderBanner`, `DisplayWidth`) and value formatters (`FormatNumber`, `FormatBytes`, `FormatBytesCompact`, `FormatByteRate`, `FormatFrequency`).
- `src/CMakeLists.txt` — Defines the `metalinfo` executable, enables `-fobjc-arc` and `-Wno-deprecated-declarations`, links `-framework Foundation` and `-framework Metal`, and configures `GNUInstallDirs` installation.
- `CMakeLists.txt` — Top-level CMake (>= 3.22) setup; loads `third_party/cmake_toolbox`, sets C11/C++20 (`SetCAndCXXStandard(11 20)`), and enables `ccache` when available.
- `CMakePresets.json` — Ninja-based `debug`, `release`, and `release-universal` (`arm64;x86_64`, `CMAKE_OSX_DEPLOYMENT_TARGET=14.0`) presets with `CMAKE_EXPORT_COMPILE_COMMANDS=ON`.
- `justfile` — Convenience tasks (`sync`, `configure`, `build`, `run`, `clean`).
- `third_party/cmake_toolbox/` — Git submodule (`chinmaygarde/cmake_toolbox`). Do not modify files inside this directory directly.
- `.github/workflows/ci.yml` — macOS CI building `debug`, `release`, and `release-universal`, verifying universal architectures with `lipo`, and testing `cmake --install`.
- `.github/workflows/release.yml` — Triggered on `v*` tags; packages `metalinfo-<version>-macos-universal.tar.gz` (containing `bin/metalinfo`, `LICENSE`, `README.md`), publishes a GitHub Release, and updates `Formula/metalinfo.rb` in `chinmaygarde/homebrew-tap`.

## Build & Run Commands

Ensure the `cmake_toolbox` submodule is initialized before configuring (`just sync` or `git submodule update --init --recursive`).

```sh
# Debug build
cmake --preset debug
cmake --build --preset debug

# Release build
cmake --preset release
cmake --build --preset release

# Universal Release build (arm64 + x86_64, macOS 14.0+)
cmake --preset release-universal
cmake --build --preset release-universal

# Run
./build/debug/src/metalinfo

# Verify install target
cmake --install build/release-universal --prefix build/stage
```

Equivalent `just` commands: `just build [debug|release|release-universal]`, `just run [preset]`, `just clean [preset]`.

> **Sandbox note:** Running `./build/<preset>/src/metalinfo` inside a restricted macOS sandbox may print `No Metal devices found.` and exit with code `1` because Metal/IOKit device enumeration is blocked by the sandbox. This does not indicate a build or runtime bug in `metalinfo`.

## Coding Conventions

- **Formatting:** Follow `.clang-format` (`BasedOnStyle: Chromium`, `Standard: c++20`, `EmptyLineBeforeAccessModifier: Always`). Run `clang-format` on modified C++/Obj-C++ files if available.
- **Namespace & Naming:** Keep all project symbols in `namespace metalinfo`, with internal helpers in an anonymous `namespace {}`. Follow Chromium/Google style: `PascalCase` for types/functions/methods, `snake_case` for variables/parameters, trailing underscore (`member_`) for private fields, and `kPascalCase` for constants and `enum class` values.
- **Language Boundaries:** Keep `src/table.{h,cc}` pure C++20 with no Objective-C or Foundation/Metal headers. Keep Objective-C++/Metal code in `src/main.mm` (ARC is mandatory).
- **C++20 / STL:** `std::format` is used throughout; avoid adding third-party dependencies.

## Metal SDK & macOS Availability Guidelines

- The `release-universal` preset targets `macOS 14.0` (`CMAKE_OSX_DEPLOYMENT_TARGET=14.0`) and CI builds on `macos-latest`.
- Any Metal API or enum introduced after macOS 14.0 **must** be guarded with both:
  1. Compile-time SDK checks (`#if defined(MAC_OS_VERSION_X_Y) && __MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_VERSION_X_Y`) so older Xcode SDKs still compile.
  2. Runtime availability checks (`if (@available(macOS X.Y, *))`), plus `[device respondsToSelector:@selector(...)]` for newly added `MTLDevice` methods/properties when appropriate.
- `src/CMakeLists.txt` passes `-Wno-deprecated-declarations` intentionally so older `MTLGPUFamily` or device properties can still be queried cleanly.

## Table Rendering & Styling Guidelines

- Always style booleans and dimmed placeholders through `Style` (`style.Bool(...)`, `style.Dim(...)`) rather than emitting raw ANSI escape codes. `Style::Auto()` disables color automatically when stdout is not a TTY or `NO_COLOR` is set.
- `DisplayWidth()` strips CSI `...m` sequences and counts UTF-8 code points (assuming single-column glyphs); avoid wide/ambiguous East Asian characters or emojis in table cells that would break column alignment.
- In `DumpDeviceInfo()` (`src/main.mm`), all tables and the device banner share a unified `total_width` (minimum `72`), and 2-column key-value tables share a unified `kv_col0_width`. When adding a new table, include it in `total_width` (and in `kv_col0_width` / `kv_min_width` if it is a 2-column key-value table).

## Verification Checklist

There is currently no automated unit test suite. Before finishing changes:

1. Build `debug`, `release`, and `release-universal` presets with zero errors/warnings.
2. If build or packaging files changed, verify `lipo -archs build/release-universal/src/metalinfo` includes both `arm64` and `x86_64`, and verify `cmake --install` places an executable at `<prefix>/bin/metalinfo`.
3. When hardware access is available, run `metalinfo` both in a TTY and with `NO_COLOR=1` (or piped) to verify table alignment and formatting.
4. Keep `README.md` and `AGENTS.md` updated if CLI flags, presets, or major capabilities change.
