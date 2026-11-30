@echo off
:: Builds build\x64-release and build\x64-debug. Pass "release" or "debug" to build only
:: that one; with no argument it builds both.
::
:: Wrapped as a subroutine so every exit /b returns here: the script's exit code is then
:: always the build's, and a double-clicked window pauses before closing so an error stays
:: readable. The pause is skipped when CI is set (GitHub Actions sets it on every run).
call :main %*
set "EXITCODE=%ERRORLEVEL%"
if not defined CI (
    echo.
    pause
)
exit /b %EXITCODE%

:main
setlocal EnableDelayedExpansion
:: Paths come from the script's own location, so it works from any directory.
set "PROJECT_ROOT=%~dp0"
set "PROJECT_ROOT=%PROJECT_ROOT:~0,-1%"

if not defined VCPKG_ROOT (
    echo ERROR: The environment variable VCPKG_ROOT is not set.
    echo Download and install VCPKG from https://github.com/microsoft/vcpkg#quick-start-windows.
    echo Create an environment variable VCPKG_ROOT that points to the installation directory.
    exit /b 1
)

set "CONFIG=%~1"
if not defined CONFIG set "CONFIG=all"
if /i not "%CONFIG%"=="all" if /i not "%CONFIG%"=="release" if /i not "%CONFIG%"=="debug" (
    echo ERROR: unknown build configuration "%CONFIG%" ^(expected "release", "debug", or no argument for both^).
    exit /b 1
)
set "TREES="
if /i not "%CONFIG%"=="debug" set TREES=!TREES! "%PROJECT_ROOT%\build\x64-release"
if /i not "%CONFIG%"=="release" set TREES=!TREES! "%PROJECT_ROOT%\build\x64-debug"

:: Pick the Visual Studio, load its x64 tools and point vcpkg at the same install, so the
:: project and its vcpkg ports are compiled by one toolset. See vs-env.bat for how it is
:: chosen: VS_INSTALL_PATH, VS_VERSION, a developer prompt, an existing tree, or the newest.
:: It runs before the generator reset below, which deletes the cache it reads a tree's
:: install from.
call "%PROJECT_ROOT%\vs-env.bat" %TREES%
if errorlevel 1 exit /b 1

:: Trees configured by the earlier Visual Studio generator are reconfigured for Ninja.
:: Only CMake's own files go; vcpkg_installed stays, so the dependencies are not rebuilt
:: unless the compiler changed.
for %%T in (%TREES%) do call :reset_if_other_generator "%%~T"

:: Install into the 64-bit Program Files. CMake picks the default prefix before it knows
:: the target is 64-bit, so with Ninja it would otherwise be "Program Files (x86)".
:: IMGUI_PLATFORM_KIT_INSTALL_PREFIX overrides it.
if not defined IMGUI_PLATFORM_KIT_INSTALL_PREFIX (
    if defined ProgramW6432 (
        set "IMGUI_PLATFORM_KIT_INSTALL_PREFIX=!ProgramW6432!\imgui-platform-kit"
    ) else (
        set "IMGUI_PLATFORM_KIT_INSTALL_PREFIX=!ProgramFiles!\imgui-platform-kit"
    )
)

if /i not "%CONFIG%"=="debug" (
    call :build_tree Release "%PROJECT_ROOT%\build\x64-release"
    if errorlevel 1 exit /b 1
)
if /i not "%CONFIG%"=="release" (
    call :build_tree Debug "%PROJECT_ROOT%\build\x64-debug"
    if errorlevel 1 exit /b 1
)
exit /b 0

:: Ninja Multi-Config keeps the Visual Studio generator's layout (build\x64-release\Release\
:: and so on) and its --config flag; CMAKE_CONFIGURATION_TYPES limits each tree to the
:: one configuration it is for. CMAKE_BUILD_TYPE is still passed because CMakeLists.txt
:: reads it to choose lib\release or lib\debug for the install.
:build_tree
set "BUILD_CONFIG=%~1"
set "TREE=%~2"
cmake -G "Ninja Multi-Config" -S "%PROJECT_ROOT%" -B "!TREE!" ^
    -DCMAKE_TOOLCHAIN_FILE="!VCPKG_ROOT!/scripts/buildsystems/vcpkg.cmake" ^
    -DCMAKE_INSTALL_PREFIX="!IMGUI_PLATFORM_KIT_INSTALL_PREFIX!" ^
    -DCMAKE_CONFIGURATION_TYPES=!BUILD_CONFIG! ^
    -DCMAKE_BUILD_TYPE=!BUILD_CONFIG!
if errorlevel 1 (
    echo ERROR: CMake !BUILD_CONFIG! configure failed.
    exit /b 1
)
cmake --build "!TREE!" --config !BUILD_CONFIG! --parallel
if errorlevel 1 (
    echo ERROR: the !BUILD_CONFIG! build failed.
    exit /b 1
)
exit /b 0

:reset_if_other_generator
set "TREE=%~1"
if not exist "!TREE!\CMakeCache.txt" goto :eof
set "TREE_GENERATOR="
for /f "usebackq tokens=1,* delims==" %%A in (`findstr /b /c:"CMAKE_GENERATOR:" "!TREE!\CMakeCache.txt"`) do set "TREE_GENERATOR=%%B"
if "!TREE_GENERATOR!"=="Ninja Multi-Config" goto :eof
echo !TREE! was configured with the "!TREE_GENERATOR!" generator; reconfiguring it for Ninja Multi-Config.
del /q "!TREE!\CMakeCache.txt"
if exist "!TREE!\CMakeFiles" rmdir /s /q "!TREE!\CMakeFiles"
goto :eof
