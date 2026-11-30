@echo off
:: Installs build\x64-release and build\x64-debug to the prefix build.bat configured
:: (C:\Program Files\imgui-platform-kit by default). Pass "release" or "debug" to install
:: only that one; with no argument it installs both.
::
:: Wrapped as a subroutine so every exit /b returns here: the script's exit code is then
:: always the install's, and a double-clicked window pauses before closing so an error
:: stays readable. The pause is skipped when CI is set, and after handing the install to
:: an elevated window, which pauses itself.
set "INSTALL_SELF=%~f0"
set "INSTALL_NO_PAUSE="
call :main %*
set "EXITCODE=%ERRORLEVEL%"
if not defined CI if not defined INSTALL_NO_PAUSE (
    echo.
    pause
)
exit /b %EXITCODE%

:main
setlocal EnableDelayedExpansion
set "PROJECT_ROOT=%~dp0"
set "PROJECT_ROOT=%PROJECT_ROOT:~0,-1%"

set "CONFIG=%~1"
if not defined CONFIG set "CONFIG=all"
if /i not "%CONFIG%"=="all" if /i not "%CONFIG%"=="release" if /i not "%CONFIG%"=="debug" (
    echo ERROR: unknown install configuration "%CONFIG%" ^(expected "release", "debug", or no argument for both^).
    exit /b 1
)
set "TREES="
if /i not "%CONFIG%"=="debug" set "TREES=!TREES! Release:x64-release"
if /i not "%CONFIG%"=="release" set "TREES=!TREES! Debug:x64-debug"

:: Check the builds exist before asking for administrator rights.
for %%T in (%TREES%) do for /f "tokens=1,2 delims=:" %%C in ("%%T") do (
    if not exist "%PROJECT_ROOT%\build\%%D\CMakeCache.txt" (
        echo ERROR: build\%%D has not been built. Run build.bat %~1 first.
        exit /b 1
    )
)

:: Administrator rights are only needed when an install folder cannot be written, as with
:: the default under Program Files; a prefix (or DESTDIR) of your own installs directly.
fltmc >nul 2>&1
if not errorlevel 1 goto :install
for %%T in (%TREES%) do for /f "tokens=1,2 delims=:" %%C in ("%%T") do (
    call :check_writable "%PROJECT_ROOT%\build\%%D"
    if errorlevel 1 goto :elevate
)

:install
for %%T in (%TREES%) do for /f "tokens=1,2 delims=:" %%C in ("%%T") do (
    call :install_tree %%C "%PROJECT_ROOT%\build\%%D"
    if errorlevel 1 exit /b 1
)
exit /b 0

:: Succeeds when this process can write where the tree installs: DESTDIR when it is set,
:: else the tree's CMAKE_INSTALL_PREFIX, created first if missing.
:check_writable
set "TREE=%~1"
set "TARGET="
for /f "usebackq tokens=1,* delims==" %%A in (`findstr /b /c:"CMAKE_INSTALL_PREFIX:" "!TREE!\CMakeCache.txt"`) do set "TARGET=%%B"
if defined DESTDIR set "TARGET=!DESTDIR!"
if not defined TARGET exit /b 1
set "TARGET=!TARGET:/=\!"
if not exist "!TARGET!\" mkdir "!TARGET!" >nul 2>&1
set "PROBE=!TARGET!\.install-write-test-%RANDOM%"
(type nul >"!PROBE!") >nul 2>&1 || exit /b 1
del "!PROBE!" >nul 2>&1
exit /b 0

:: Installs one tree with the cmake that configured it, which is not necessarily the one
:: on PATH: build.bat runs inside a Visual Studio environment whose cmake comes first.
:install_tree
set "TREE_CONFIG=%~1"
set "TREE=%~2"
set "TREE_CMAKE="
set "TREE_PREFIX="
for /f "usebackq tokens=1,* delims==" %%A in (`findstr /b /c:"CMAKE_COMMAND:" "!TREE!\CMakeCache.txt"`) do set "TREE_CMAKE=%%B"
for /f "usebackq tokens=1,* delims==" %%A in (`findstr /b /c:"CMAKE_INSTALL_PREFIX:" "!TREE!\CMakeCache.txt"`) do set "TREE_PREFIX=%%B"
if not defined TREE_CMAKE set "TREE_CMAKE=cmake"
if not exist "!TREE_CMAKE!" set "TREE_CMAKE=cmake"
echo Installing !TREE! ^(!TREE_CONFIG!^) to !TREE_PREFIX!...
"!TREE_CMAKE!" --install "!TREE!" --config !TREE_CONFIG!
if errorlevel 1 (
    echo ERROR: installing !TREE! failed.
    exit /b 1
)
exit /b 0

:: Runs this script again in an elevated window and waits for it, so the exit code is the
:: install's. Under CI there is nobody to answer the UAC prompt, so it stops instead.
:elevate
if defined CI (
    echo ERROR: installing needs administrator rights.
    exit /b 1
)
echo Requesting administrative privileges...
set "INSTALL_ARGS=%*"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$q = [char]34; $cmdArgs = '/c ' + $q + $q + $env:INSTALL_SELF + $q + ' ' + $env:INSTALL_ARGS + $q; try { $p = Start-Process -FilePath $env:ComSpec -ArgumentList $cmdArgs -Verb RunAs -Wait -PassThru } catch { Write-Host 'ERROR: administrative privileges were not granted.'; exit 1 }; exit $p.ExitCode"
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" echo ERROR: the elevated install exited with code %RC%.
endlocal & set "INSTALL_NO_PAUSE=1" & exit /b %RC%
