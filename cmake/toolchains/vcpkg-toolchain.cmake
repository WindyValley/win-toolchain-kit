include_guard(GLOBAL)

# Make the shared CMake modules beside this toolchain directory (for example
# MinGWRuntimeDependencies.cmake) visible to the consuming project.
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_LIST_DIR}/..")

# Bridge between the project presets and vcpkg's toolchain.
#
# CMake accepts a single toolchain file, so presets point here and vcpkg.cmake
# becomes the main toolchain. The project toolchain selected by each preset is
# then loaded through VCPKG_CHAINLOAD_TOOLCHAIN_FILE (see CMakePresets.json and
# Generate-CMakeUserPresets.ps1).

include("${CMAKE_CURRENT_LIST_DIR}/ToolchainPaths.cmake")

# vcpkg builds ports in a clean environment. Export the resolved machine-path
# variables so the overlay triplets can pass them through to port builds
# (VCPKG_ENV_PASSTHROUGH_UNTRACKED).
foreach(_tc_path_var IN ITEMS
        LLVM_ROOT
        WINLIBS_UCRT_ROOT
        WINLIBS_RUST_ROOT
        NINJA_EXE)
    if(DEFINED ${_tc_path_var} AND NOT "${${_tc_path_var}}" STREQUAL "")
        set(ENV{${_tc_path_var}} "${${_tc_path_var}}")
    endif()
endforeach()

list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES
    LLVM_ROOT
    WINLIBS_UCRT_ROOT
    WINLIBS_RUST_ROOT
    NINJA_EXE
    VCPKG_ROOT)

if("${VCPKG_ROOT}" STREQUAL "" AND DEFINED ENV{VCPKG_ROOT})
    file(TO_CMAKE_PATH "$ENV{VCPKG_ROOT}" VCPKG_ROOT)
endif()

if("${VCPKG_ROOT}" STREQUAL "")
    message(FATAL_ERROR
        "VCPKG_ROOT is empty. Set VCPKG_ROOT in the CMake cache "
        "(-DVCPKG_ROOT=... or CMakeUserPresets.json) or in the environment.")
endif()

set(_tc_vcpkg_toolchain "${VCPKG_ROOT}/scripts/buildsystems/vcpkg.cmake")
if(NOT EXISTS "${_tc_vcpkg_toolchain}")
    message(FATAL_ERROR
        "vcpkg.cmake was not found under VCPKG_ROOT:\n"
        "  ${VCPKG_ROOT}\n"
        "Set VCPKG_ROOT in the CMake cache (-DVCPKG_ROOT=...) or in the "
        "environment.")
endif()

include("${_tc_vcpkg_toolchain}")
