# Metal Info

`metalinfo` is a lightweight macOS command-line utility that dumps detailed information about all Metal GPU devices on the host, inspired by `vulkaninfo`.

## Installation

### Homebrew

```sh
brew install chinmaygarde/tap/metalinfo
```

### Prebuilt Binary

Download the latest universal macOS tarball (`arm64` + `x86_64`, requires macOS 14.0 Sonoma or later) from [GitHub Releases](https://github.com/chinmaygarde/metalinfo/releases):

```sh
tar -xzf metalinfo-<version>-macos-universal.tar.gz
./bin/metalinfo
```

## Usage

Run `metalinfo` with no arguments:

```sh
metalinfo
```

Color styling and `✓`/`✗` indicators are enabled automatically when writing to a TTY, and disabled when piped or when `NO_COLOR` is set:

```sh
NO_COLOR=1 metalinfo
metalinfo > metalinfo.txt
```

`metalinfo` exits with status `0` on success, or `1` if no Metal devices are found.

## What It Reports

For each Metal device returned by `MTLCopyAllDevices()`, `metalinfo` renders aligned Unicode tables covering:

- **Device Overview** — name, registry ID, system default status, GPU architecture, physical location, unified memory, low-power/headless/removable flags, and peer group info.
- **Memory & Limits** — recommended max working set size, current allocated size, max buffer length, max threadgroup memory length, sparse tile sizes (default and 16/64/256 KiB pages), max threads per threadgroup, argument buffer sampler count, max transfer rate, VRS layer count, vertex amplification count, concurrent compilation settings, and (on macOS 26+) GPU timestamp frequency and Metal 4 counter heap entry size.
- **Feature Support** — read-write texture tier, argument buffers tier, pixel format & filtering capabilities, MSAA, BC compression, raster order groups, barycentric coordinates, programmable sample positions, placement sparse resources (macOS 26.4+), function pointers, dynamic libraries, and raytracing features.
- **GPU Family Support** — support matrix across `Apple`, `Common`, `Mac`, `Mac Catalyst`, and `Metal` (`Metal3` / `Metal4`) GPU families.
- **Texture Sample Counts & Default Positions** — supported MSAA sample counts (1–32) and their default `(x, y)` sample positions.
- **Texture Alignments & Sparse Tile Sizes** — linear alignment, buffer alignment, and 2D/3D sparse tile dimensions for common pixel formats.
- **Counter Sampling Points** — support at stage, draw, dispatch, tile dispatch, and blit boundaries.
- **Counter Sets** — available GPU counter sets and individual counters exposed by the device.

## Building from Source

### Prerequisites

- macOS with Xcode Command Line Tools (Clang with C++20 support)
- [CMake](https://cmake.org/) 3.22 or later
- [Ninja](https://ninja-build.org/)
- Optional: [just](https://github.com/casey/just) (command runner) and [ccache](https://ccache.dev/)

### Clone and Build

Clone with submodules (required for `third_party/cmake_toolbox`):

```sh
git clone --recursive https://github.com/chinmaygarde/metalinfo.git
cd metalinfo
```

Build with CMake presets:

```sh
cmake --preset release
cmake --build --preset release
```

Or using `just`:

```sh
just sync           # Initialize/update git submodules (if cloned without --recursive)
just run            # Build and run the debug preset
just build release  # Build the release preset
```

Available CMake presets:

| Preset | Description |
| --- | --- |
| `debug` | Debug build using Ninja (`build/debug`) |
| `release` | Release build using Ninja (`build/release`) |
| `release-universal` | Universal `arm64` + `x86_64` Release build targeting macOS 14.0 (`build/release-universal`) |

To install the built binary (e.g., to `/usr/local/bin`):

```sh
cmake --install build/release --prefix /usr/local
```

## License

MIT License. See [LICENSE](LICENSE) for details.
