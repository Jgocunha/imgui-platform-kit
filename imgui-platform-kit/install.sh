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

# Checked before asking for a password, so an unconfigured build tree fails straight away.
if [ ! -f "$BUILD_DIR/cmake_install.cmake" ]; then
    echo "ERROR: no configured build tree at $BUILD_DIR. Run ./$BUILD_SCRIPT first."
    pause
    exit 1
fi

# Only the install runs elevated, so the pause decision stays in this process: sudo
# resets the environment, CI included. cmake goes by its full path because sudo's
# secure_path may not include where it is installed.
if [ "$(id -u)" = "0" ]; then
    cmake --install "$BUILD_DIR"
else
    echo "Requesting administrative privileges..."
    sudo "$(command -v cmake)" --install "$BUILD_DIR"
fi
status=$?

pause
exit $status
