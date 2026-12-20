include_guard(GLOBAL)

# Bridge between the project presets and vcpkg's toolchain.
#
# CMake accepts a single toolchain file, so presets point here and vcpkg.cmake
# becomes the main toolchain. The project toolchain selected by each preset is
# then loaded through VCPKG_CHAINLOAD_TOOLCHAIN_FILE (see CMakePresets.json and
# Generate-CMakeUserPresets.ps1).

include("${CMAKE_CURRENT_LIST_DIR}/ToolchainPaths.cmake")

if("${VCPKG_ROOT}" STREQUAL "" AND DEFINED ENV{VCPKG_ROOT})
    file(TO_CMAKE_PATH "$ENV{VCPKG_ROOT}" VCPKG_ROOT)
endif()

set(_tc_vcpkg_toolchain "${VCPKG_ROOT}/scripts/buildsystems/vcpkg.cmake")
if(NOT EXISTS "${_tc_vcpkg_toolchain}")
    message(FATAL_ERROR
        "vcpkg.cmake was not found under VCPKG_ROOT:\n"
        "  ${VCPKG_ROOT}\n"
        "Set VCPKG_ROOT in cmake/toolchains/ToolchainPaths.cmake or pass "
        "-DVCPKG_ROOT=...")
endif()

include("${_tc_vcpkg_toolchain}")
