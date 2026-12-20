# Edit these machine-local paths or pass them through the CMake cache.
# Forward slashes are recommended on Windows.

set(LLVM_ROOT
    "D:/Dev/Toolchains/LLVM"
    CACHE PATH
    "Root of the official LLVM Windows installation")

set(WINLIBS_UCRT_ROOT
    "D:/Dev/Toolchains/winlibs-ucrt/mingw64"
    CACHE PATH
    "Root of the WinLibs x86_64 UCRT installation")

set(WINLIBS_RUST_ROOT
    "D:/Dev/Toolchains/winlibs-msvcrt/mingw64"
    CACHE PATH
    "Root of the WinLibs x86_64 MSVCRT/POSIX installation")

# Root of the vcpkg installation (contains scripts/buildsystems/vcpkg.cmake).
set(VCPKG_ROOT
    "D:/Dev/vcpkg"
    CACHE PATH
    "Root of the vcpkg installation")

# Leave empty when ninja.exe is already in permanent PATH.
set(NINJA_EXE
    "C:/Users/Windy/scoop/apps/ninja/current/ninja.exe"
    CACHE FILEPATH
    "Optional absolute path to ninja.exe")
