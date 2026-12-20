# Machine-local paths are never stored in this file.
#
# Provide each value as a CMake cache variable (-DVAR=... or a cacheVariables
# entry in CMakeUserPresets.json) or as an environment variable with the same
# name. Forward slashes are recommended on Windows.
#
# Example values:
#   LLVM_ROOT          D:/Dev/Toolchains/LLVM
#   WINLIBS_UCRT_ROOT  D:/Dev/Toolchains/winlibs-ucrt/mingw64
#   WINLIBS_RUST_ROOT  D:/Dev/Toolchains/winlibs-msvcrt/mingw64
#   VCPKG_ROOT         D:/Dev/vcpkg
#   NINJA_EXE          C:/Users/<user>/scoop/apps/ninja/current/ninja.exe
#                      (optional; leave unset when ninja.exe is on PATH)

macro(_tc_machine_path variable type description)
    if(NOT DEFINED ${variable} OR "${${variable}}" STREQUAL "")
        if(DEFINED ENV{${variable}} AND NOT "$ENV{${variable}}" STREQUAL "")
            file(TO_CMAKE_PATH "$ENV{${variable}}" ${variable})
        endif()
    endif()
    set(${variable} "${${variable}}" CACHE ${type} "${description}")
endmacro()

_tc_machine_path(LLVM_ROOT PATH "Root of the official LLVM Windows installation")
_tc_machine_path(WINLIBS_UCRT_ROOT PATH "Root of the WinLibs x86_64 UCRT installation")
_tc_machine_path(WINLIBS_RUST_ROOT PATH "Root of the WinLibs x86_64 MSVCRT/POSIX installation")
_tc_machine_path(VCPKG_ROOT PATH "Root of the vcpkg installation")
_tc_machine_path(NINJA_EXE FILEPATH "Optional absolute path to ninja.exe")
