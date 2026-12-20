# Optional: build vcpkg ports themselves with official clang-cl. The default
# msvc / clang-msvc presets use the built-in x64-windows triplet (ports are
# compiled with MSVC cl.exe, which is ABI-compatible with clang-cl consumers).
# Select this triplet instead when ports must also be built by clang-cl.
set(VCPKG_TARGET_ARCHITECTURE x64)
set(VCPKG_CRT_LINKAGE dynamic)
set(VCPKG_LIBRARY_LINKAGE dynamic)
# vcpkg builds ports in a clean environment; keep PATH so its compiler probes
# can find ninja and other host tools.
set(VCPKG_ENV_PASSTHROUGH_UNTRACKED PATH LLVM_ROOT WINLIBS_UCRT_ROOT WINLIBS_RUST_ROOT NINJA_EXE)

set(VCPKG_CHAINLOAD_TOOLCHAIN_FILE
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/clang-msvc-x64.cmake")

set(VCPKG_HASH_ADDITIONAL_FILES
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/clang-msvc-x64.cmake"
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/ToolchainCommon.cmake"
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/ToolchainPaths.cmake"
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/ImportVisualStudioEnvironment.cmake"
    "${CMAKE_CURRENT_LIST_DIR}/../cmake/toolchains/CaptureVisualStudioEnvironment.cmd"
    "${CMAKE_CURRENT_LIST_FILE}"
)
