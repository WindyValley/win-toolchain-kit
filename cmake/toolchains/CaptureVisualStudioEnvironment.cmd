@echo off
setlocal DisableDelayedExpansion

if "%~1"=="" (
    echo CaptureVisualStudioEnvironment.cmd: missing VsDevCmd.bat path 1>&2
    exit /b 2
)

if not exist "%~1" (
    echo CaptureVisualStudioEnvironment.cmd: file not found: "%~1" 1>&2
    exit /b 3
)

rem Visual Studio 18's VsDevCmd.bat may invoke vswhere.exe by name. Make its
rem directory available without permanently modifying the caller's PATH.
if not "%~2"=="" (
    if exist "%~2" (
        set "PATH=%~dp2;%PATH%"
    )
)

call "%~1" -no_logo -arch=amd64 -host_arch=amd64 >nul
set "_tc_result=%ERRORLEVEL%"

if not "%_tc_result%"=="0" (
    echo CaptureVisualStudioEnvironment.cmd: VsDevCmd.bat failed with exit code %_tc_result% 1>&2
    exit /b %_tc_result%
)

rem Do not print PATH. It can be very long, is unnecessary once absolute tool
rem paths are known, and repeated expansion can exceed cmd.exe's line limits.
set "__TC_INCLUDE__=%INCLUDE%"
set "__TC_LIB__=%LIB%"
set "__TC_LIBPATH__=%LIBPATH%"
set "__TC_VCTOOLS__=%VCToolsInstallDir%"
set "__TC_WINSDKDIR__=%WindowsSdkDir%"
set "__TC_WINSDKVER__=%WindowsSDKVersion%"

set __TC_INCLUDE__
set __TC_LIB__
set __TC_LIBPATH__
set __TC_VCTOOLS__
set __TC_WINSDKDIR__
set __TC_WINSDKVER__

exit /b 0
