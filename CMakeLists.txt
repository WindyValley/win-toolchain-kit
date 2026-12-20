cmake_minimum_required(VERSION 3.25)

project(
    ToolchainProbe
    VERSION 1.0
    LANGUAGES CXX
)

set(THREADS_PREFER_PTHREAD_FLAG TRUE)
find_package(Threads REQUIRED)

find_package(ZLIB REQUIRED)
find_package(PNG REQUIRED)
find_package(fmt CONFIG REQUIRED)

add_executable(
    toolchain-probe
    toolchain_probe.cpp
)

target_compile_features(
    toolchain-probe
    PRIVATE
    cxx_std_20
)

target_link_libraries(
    toolchain-probe
    PRIVATE
    Threads::Threads
    ZLIB::ZLIB
    PNG::PNG
    fmt::fmt
)

include(cmake/MinGWRuntimeDependencies.cmake)

# This call is inert for MSVC and clang-cl presets. For GCC/Clang MinGW, it
# scans the built PE file and copies the runtime DLLs beside the executable.
mingw_copy_runtime_dependencies(
    toolchain-probe
)

if(MSVC)
    target_compile_options(
        toolchain-probe
        PRIVATE
        /W4
        /utf-8
    )
else()
    target_compile_options(
        toolchain-probe
        PRIVATE
        -Wall
        -Wextra
        -Wpedantic
    )
endif()
