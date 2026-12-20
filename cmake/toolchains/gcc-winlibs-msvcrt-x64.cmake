include("${CMAKE_CURRENT_LIST_DIR}/ToolchainCommon.cmake")
tc_configure_ninja()
tc_require_directory(WINLIBS_RUST_ROOT "WinLibs MSVCRT/POSIX root")

set(bin "${WINLIBS_RUST_ROOT}/bin")
tc_find_required_program(gcc "${bin}" x86_64-w64-mingw32-gcc.exe gcc.exe)
tc_find_required_program(gxx "${bin}" x86_64-w64-mingw32-g++.exe g++.exe)
tc_find_required_program(ar "${bin}" x86_64-w64-mingw32-gcc-ar.exe gcc-ar.exe ar.exe)
tc_find_required_program(ranlib "${bin}" x86_64-w64-mingw32-gcc-ranlib.exe gcc-ranlib.exe ranlib.exe)
tc_find_required_program(windres "${bin}" x86_64-w64-mingw32-windres.exe windres.exe)

set(CMAKE_C_COMPILER "${gcc}" CACHE FILEPATH "" FORCE)
set(CMAKE_CXX_COMPILER "${gxx}" CACHE FILEPATH "" FORCE)
set(CMAKE_AR "${ar}" CACHE FILEPATH "" FORCE)
set(CMAKE_RANLIB "${ranlib}" CACHE FILEPATH "" FORCE)
set(CMAKE_RC_COMPILER "${windres}" CACHE FILEPATH "" FORCE)

tc_configure_mingw_root("${WINLIBS_RUST_ROOT}")
