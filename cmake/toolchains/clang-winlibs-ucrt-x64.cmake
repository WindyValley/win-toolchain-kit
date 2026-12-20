include("${CMAKE_CURRENT_LIST_DIR}/ToolchainCommon.cmake")

tc_configure_ninja()
tc_require_directory(LLVM_ROOT "official LLVM root")
tc_require_directory(WINLIBS_UCRT_ROOT "WinLibs UCRT root")

set(llvm_bin "${LLVM_ROOT}/bin")
set(mingw_bin "${WINLIBS_UCRT_ROOT}/bin")

tc_find_required_program(clang "${llvm_bin}" clang.exe)
tc_find_required_program(clangxx "${llvm_bin}" clang++.exe)
tc_find_required_program(ar "${mingw_bin}"
    x86_64-w64-mingw32-gcc-ar.exe gcc-ar.exe ar.exe)
tc_find_required_program(ranlib "${mingw_bin}"
    x86_64-w64-mingw32-gcc-ranlib.exe gcc-ranlib.exe ranlib.exe)
tc_find_required_program(windres "${mingw_bin}"
    x86_64-w64-mingw32-windres.exe windres.exe)

tc_find_required_program(objdump "${mingw_bin}"
    x86_64-w64-mingw32-objdump.exe objdump.exe)
set(CMAKE_OBJDUMP "${objdump}" CACHE FILEPATH "" FORCE)
set(
    MINGW_RUNTIME_OBJDUMP
    "${objdump}"
    CACHE FILEPATH
    "objdump used to scan MinGW PE runtime dependencies"
    FORCE
)
set(
    MINGW_RUNTIME_SEARCH_DIRS
    "${mingw_bin}"
    CACHE STRING
    "Directories containing the active MinGW runtime DLLs"
    FORCE
)

set(CMAKE_C_COMPILER "${clang}" CACHE FILEPATH "" FORCE)
set(CMAKE_CXX_COMPILER "${clangxx}" CACHE FILEPATH "" FORCE)

set(
    CMAKE_C_COMPILER_TARGET
    x86_64-w64-windows-gnu
    CACHE STRING
    ""
    FORCE
)
set(
    CMAKE_CXX_COMPILER_TARGET
    x86_64-w64-windows-gnu
    CACHE STRING
    ""
    FORCE
)

# The official Clang MinGW driver can discover the GCC runtime layout beneath
# this sysroot. Do not set CMAKE_<LANG>_COMPILER_EXTERNAL_TOOLCHAIN here:
# CMake translates it to --gcc-toolchain=..., which this MinGW driver does not
# use and reports as an unused argument.
set(
    CMAKE_SYSROOT
    "${WINLIBS_UCRT_ROOT}"
    CACHE PATH
    ""
    FORCE
)

# Toolchain files may be evaluated more than once during compiler detection.
# Append each flag block only when it is not already present.
function(_tc_append_flags_once variable fragment)
    set(_current "${${variable}}")
    string(FIND "${_current}" "${fragment}" _position)

    if(_position EQUAL -1)
        string(STRIP "${_current} ${fragment}" _current)
    endif()

    set(${variable} "${_current}" PARENT_SCOPE)
endfunction()

# -B is useful during compilation/linking for locating GNU binutils.
# The C++ frontend must use the WinLibs libstdc++ headers and library.
set(_clang_mingw_c_flags
    "-B\"${mingw_bin}\"")
set(_clang_mingw_cxx_flags
    "-B\"${mingw_bin}\" -stdlib=libstdc++")

_tc_append_flags_once(
    CMAKE_C_FLAGS_INIT
    "${_clang_mingw_c_flags}"
)
_tc_append_flags_once(
    CMAKE_CXX_FLAGS_INIT
    "${_clang_mingw_cxx_flags}"
)

# These options affect only the link driver.
set(_clang_mingw_link_flags
    "-B\"${mingw_bin}\" --rtlib=libgcc -fuse-ld=ld")

_tc_append_flags_once(
    CMAKE_EXE_LINKER_FLAGS_INIT
    "${_clang_mingw_link_flags}"
)
_tc_append_flags_once(
    CMAKE_SHARED_LINKER_FLAGS_INIT
    "${_clang_mingw_link_flags}"
)
_tc_append_flags_once(
    CMAKE_MODULE_LINKER_FLAGS_INIT
    "${_clang_mingw_link_flags}"
)

# Projects using std::thread, std::mutex or the pthread API should still use:
#
#   set(THREADS_PREFER_PTHREAD_FLAG TRUE)
#   find_package(Threads REQUIRED)
#   target_link_libraries(target PRIVATE Threads::Threads)
#
# With Clang's MinGW driver, -pthread is what requests -lpthread/libwinpthread.
set(
    THREADS_PREFER_PTHREAD_FLAG
    TRUE
    CACHE BOOL
    "Prefer Clang/GCC's -pthread flag for MinGW POSIX threading"
)

set(CMAKE_AR "${ar}" CACHE FILEPATH "" FORCE)
set(CMAKE_RANLIB "${ranlib}" CACHE FILEPATH "" FORCE)
set(CMAKE_RC_COMPILER "${windres}" CACHE FILEPATH "" FORCE)

tc_configure_mingw_root("${WINLIBS_UCRT_ROOT}")
