#!/bin/bash

# Installs the build tree that build.sh (Linux) or build_macos.sh (macOS) produced,
# to the prefix it was configured with (/usr/local by default).

# Paths come from the script's own location, so it can be run from any folder.
PROJECT_ROOT="$(cd "$(dirname "$0")" && pwd)"

case "$(uname -s)" in
    Darwin) BUILD_DIR="$PROJECT_ROOT/build/macos-release"; BUILD_SCRIPT="build_macos.sh" ;;
    *)      BUILD_DIR="$PROJECT_ROOT/build/linux-release"; BUILD_SCRIPT="build.sh" ;;
esac

# Waits for a key before exiting, so a double-clicked script's output stays readable.
# Skipped without a terminal and under CI, so automated runs never block on it.
pause() {
    if [ -t 0 ] && [ -z "$CI" ]; then
        read -p "Press any key to continue... " -n1 -s
        echo
    fi
}

# Checked before asking for a password, so a missing build fails straight away.
if [ ! -f "$BUILD_DIR/cmake_install.cmake" ]; then
    echo "ERROR: no build found at $BUILD_DIR. Run ./$BUILD_SCRIPT first."
    pause
    exit 1
fi

if [ "$(id -u)" != "0" ]; then
    echo "Requesting administrative privileges..."
    exec sudo "$0" "$@"
fi

cmake --install "$BUILD_DIR"
status=$?

pause
exit $status
