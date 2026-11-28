# This project uses CMake (with CMake Presets) and Git sub-modules.
# This justfile is in place to make common tasks easier.

default: run

# Configure the project for the given CMake preset (debug or release)
configure preset="debug":
    cmake --preset {{preset}}

# Build the project for the given CMake preset
build preset="debug":
    @if [ ! -f build/{{preset}}/build.ninja ]; then cmake --preset {{preset}}; fi
    cmake --build --preset {{preset}}

# Build and run metalinfo for the given CMake preset
run preset="debug": (build preset)
    ./build/{{preset}}/src/metalinfo

# Remove build output (all presets by default, or a specific preset)
clean preset="":
    rm -rf {{ if preset == "" { "build" } else { "build/" + preset } }}

# Initialize and update git submodules
sync:
    git submodule update --init --recursive -j 8
