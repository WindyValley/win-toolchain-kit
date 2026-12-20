# CMake 3.31 + Ninja Multi-Config toolchain layout

This package keeps **Ninja Multi-Config** for every compiler.

## Design

- `CMakePresets.json` is project-owned and may be committed.
- `CMakeUserPresets.json` is machine-local and must not be committed.
- MSVC and clang-cl presets do **not** use a toolchain file. (`cmake/toolchains/msvc-x64.cmake` and `clang-msvc-x64.cmake` are optional toolchain-file variants and are not referenced by any preset.)
- A PowerShell 7 script temporarily loads Visual Studio's developer environment
  and writes that environment into `CMakeUserPresets.json`.
- WinLibs GCC and Clang-MinGW continue to use normal CMake toolchain files.

This lets configure, build, test, VS Code CMake Tools, and Ninja use the same
MSVC environment without a preloaded terminal.

## Install

Copy beside the top-level `CMakeLists.txt`:

```text
CMakePresets.json
Generate-CMakeUserPresets.ps1
cmake/MinGWRuntimeDependencies.cmake
cmake/CopyRuntimeDependencies.cmake
cmake/toolchains/
```

`cmake/MinGWRuntimeDependencies.cmake` is included by the top-level
`CMakeLists.txt`; it loads `cmake/CopyRuntimeDependencies.cmake` from the same
directory, so both files must be copied together with the toolchain folder.

Edit:

```text
cmake/toolchains/ToolchainPaths.cmake
```

Then generate the local presets:

```powershell
pwsh -File .\Generate-CMakeUserPresets.ps1 -Force
```

For a non-default LLVM location:

```powershell
pwsh -File .\Generate-CMakeUserPresets.ps1 `
    -LlvmRoot D:\Dev\Toolchains\LLVM `
    -Force
```

Add this to `.gitignore`:

```gitignore
/CMakeUserPresets.json
/out/
```

## Configure

```powershell
cmake --preset msvc
cmake --preset clang-msvc
cmake --preset gcc-ucrt
cmake --preset clang-mingw-ucrt
cmake --preset gcc-msvcrt-rust
```

## Build

```powershell
cmake --build --preset msvc-debug
cmake --build --preset clang-msvc-debug
cmake --build --preset gcc-ucrt-debug
cmake --build --preset clang-mingw-ucrt-debug
```

## Why this is different from the previous toolchain

The old MSVC toolchain tried to call `VsDevCmd.bat`, convert `INCLUDE` to `/I`,
convert `LIB` to `/LIBPATH`, and propagate metadata through `try_compile`.

The new setup lets CMake's built-in ClangCL/MSVC platform modules work normally.
The preset merely supplies the environment that command-line generators require.


## Clang + WinLibs POSIX thread linkage

WinLibs GCC's POSIX build knows its own driver specs and can automatically
supply its pthread runtime in cases where official Clang does not.

For CMake targets that use `std::thread`, `std::mutex`, or pthread APIs, declare
the dependency explicitly:

```cmake
set(THREADS_PREFER_PTHREAD_FLAG TRUE)
find_package(Threads REQUIRED)
target_link_libraries(my_target PRIVATE Threads::Threads)
```

For Clang's MinGW driver, the resulting `-pthread` option causes the driver to
link `-lpthread`, which resolves to WinLibs' pthread import/static library.

The revised Clang-MinGW toolchain also:

- removes `CMAKE_<LANG>_COMPILER_EXTERNAL_TOOLCHAIN`;
- keeps `-B` and `-stdlib=libstdc++` in language flags;
- moves `--rtlib=libgcc` and `-fuse-ld=ld` to linker-only flags.
