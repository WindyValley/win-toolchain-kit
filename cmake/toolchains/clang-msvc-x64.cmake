include("${CMAKE_CURRENT_LIST_DIR}/ToolchainCommon.cmake")
tc_configure_ninja()
tc_require_directory(LLVM_ROOT "official LLVM root")

include("${CMAKE_CURRENT_LIST_DIR}/ImportVisualStudioEnvironment.cmake")

set(_llvm_bin "${LLVM_ROOT}/bin")
tc_find_required_program(_clang_cl "${_llvm_bin}" clang-cl.exe)

set(CMAKE_C_COMPILER "${_clang_cl}" CACHE FILEPATH "Official Clang-CL C compiler" FORCE)
set(CMAKE_CXX_COMPILER "${_clang_cl}" CACHE FILEPATH "Official Clang-CL C++ compiler" FORCE)

# Keep Microsoft's linker and librarian by default. This is the most compatible
# Clang/MSVC ABI combination; clang-cl still comes from the official LLVM tree.
set(CMAKE_LINKER "${TC_VS_LINK}" CACHE FILEPATH "Microsoft linker" FORCE)
set(CMAKE_AR "${TC_VS_LIB}" CACHE FILEPATH "Microsoft librarian" FORCE)
set(CMAKE_RC_COMPILER "${TC_VS_RC}" CACHE FILEPATH "Windows resource compiler" FORCE)
set(CMAKE_MT "${TC_VS_MT}" CACHE FILEPATH "Windows manifest tool" FORCE)

