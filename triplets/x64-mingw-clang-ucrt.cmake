# Official Clang + WinLibs UCRT (x64). A separate triplet from the GCC UCRT
# one keeps the ABI hash, binary cache and installed tree apart.
set(VCPKG_TARGET_ARCHITECTURE x64)
set(VCPKG_CRT_LINKAGE dynamic)
set(VCPKG_LIBRARY_LINKAGE dynamic)

set(VCPKG_CMAKE_SYSTEM_NAME MinGW)
set(VCPKG_ENV_PASSTHROUGH_UNTRACKED PATH LLVM_ROOT WINLIBS_UCRT_ROOT WINLIBS_RUST_ROOT NINJA_EXE)

set(VCPKG_CHAINLOAD_TOOLCHAIN_FILE
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/clang-winlibs-ucrt-x64.cmake")

set(VCPKG_HASH_ADDITIONAL_FILES
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/clang-winlibs-ucrt-x64.cmake"
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/ToolchainCommon.cmake"
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/ToolchainPaths.cmake"
    "${CMAKE_CURRENT_LIST_FILE}"
)
