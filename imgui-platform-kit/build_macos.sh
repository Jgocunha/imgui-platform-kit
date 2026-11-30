#!/bin/bash

# Paths come from the script's own location, so it can be run from any folder.
PROJECT_ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$PROJECT_ROOT/build/macos-release"

# Waits for a key before exiting, so a double-clicked script's output stays readable.
# Skipped without a terminal and under CI, so automated runs never block on it.
pause() {
    if [ -t 0 ] && [ -z "$CI" ]; then
        read -p "Press any key to continue... " -n1 -s
        echo
    fi
}

echo "VCPKG_ROOT is set to: '$VCPKG_ROOT'"

if [ -z "$VCPKG_ROOT" ]; then
    echo "ERROR: The environment variable VCPKG_ROOT is not set."
    echo "Download and install vcpkg from https://github.com/microsoft/vcpkg"
    echo "Set VCPKG_ROOT to point to your vcpkg installation directory."
    pause
    exit 1
fi

# Detect architecture for vcpkg triplet
ARCH=$(uname -m)
if [ "$ARCH" = "arm64" ]; then
    VCPKG_TRIPLET="arm64-osx"
else
    VCPKG_TRIPLET="x64-osx"
fi

echo "Using vcpkg triplet: $VCPKG_TRIPLET"

# Dependencies are declared in vcpkg.json and installed by CMake on the first configure.

cmake -S "$PROJECT_ROOT" -B "$BUILD_DIR" \
    -DCMAKE_TOOLCHAIN_FILE="$VCPKG_ROOT/scripts/buildsystems/vcpkg.cmake" \
    -DVCPKG_TARGET_TRIPLET="$VCPKG_TRIPLET" \
    -DCMAKE_BUILD_TYPE=Release &&
cmake --build "$BUILD_DIR" --config Release --parallel "$(sysctl -n hw.logicalcpu)"
status=$?

pause
exit $status
