# CMake 3.31 + Ninja Multi-Config toolchain layout

This package keeps **Ninja Multi-Config** for every compiler.

## Design

- `CMakePresets.json` is project-owned and may be committed.
- `CMakeUserPresets.json` is machine-local and must not be committed.
- Dependencies come from **vcpkg manifest mode** (`vcpkg.json`), consumed through
  one CMake toolchain file: `cmake/toolchains/vcpkg-toolchain.cmake`.
- MSVC and clang-cl presets do not use a compiler toolchain file; their compiler
  and Visual Studio environment come from `CMakeUserPresets.json`. They only
  pass through the vcpkg toolchain wrapper.
- WinLibs GCC and Clang-MinGW keep their normal CMake toolchain files, loaded
  through `VCPKG_CHAINLOAD_TOOLCHAIN_FILE`.
- A PowerShell 7 script temporarily loads Visual Studio's developer environment
  and writes that environment into `CMakeUserPresets.json`.

This lets configure, build, test, VS Code CMake Tools, and Ninja use the same
MSVC environment without a preloaded terminal.

## Install

Copy beside the top-level `CMakeLists.txt`:

```text
CMakePresets.json
Generate-CMakeUserPresets.ps1
vcpkg.json
triplets/
cmake/MinGWRuntimeDependencies.cmake
cmake/CopyRuntimeDependencies.cmake
cmake/toolchains/
```

`cmake/MinGWRuntimeDependencies.cmake` is included by the top-level
`CMakeLists.txt`; it loads `cmake/CopyRuntimeDependencies.cmake` from the same
directory, so both files must be copied together with the toolchain folder.

Machine-local paths are **not** stored in the repository. `ToolchainPaths.cmake`
reads each value from a CMake cache variable (`-D...` or a `cacheVariables`
entry in `CMakeUserPresets.json`) or from an environment variable with the same
name:

| Variable | Meaning | Example on this machine |
|---|---|---|
| `LLVM_ROOT` | Official LLVM installation | `D:/Dev/Toolchains/LLVM` |
| `WINLIBS_UCRT_ROOT` | WinLibs UCRT MinGW root | `D:/Dev/Toolchains/winlibs-ucrt/mingw64` |
| `WINLIBS_RUST_ROOT` | WinLibs MSVCRT MinGW root | `D:/Dev/Toolchains/winlibs-msvcrt/mingw64` |
| `VCPKG_ROOT` | vcpkg checkout (contains `scripts/buildsystems/vcpkg.cmake`) | `D:/Dev/vcpkg` |
| `NINJA_EXE` | Optional absolute ninja.exe path (omit when it is on `PATH`) | `C:/Users/<user>/scoop/apps/ninja/current/ninja.exe` |

For a shell session (PowerShell example; the paths above are examples, adjust
for your machine):

```powershell
$env:LLVM_ROOT         = 'D:/Dev/Toolchains/LLVM'
$env:WINLIBS_UCRT_ROOT = 'D:/Dev/Toolchains/winlibs-ucrt/mingw64'
$env:WINLIBS_RUST_ROOT = 'D:/Dev/Toolchains/winlibs-msvcrt/mingw64'
$env:VCPKG_ROOT        = 'D:/Dev/vcpkg'
$env:NINJA_EXE         = 'C:/Users/YOURNAME/scoop/apps/ninja/current/ninja.exe'
```

Alternatively pass them as `-DLLVM_ROOT=...` on the configure command line or
add them to `cacheVariables` in `CMakeUserPresets.json`. A bootstrapped vcpkg
is required; the first configure runs `vcpkg install` in manifest mode and
populates `<build dir>/vcpkg_installed`.

Then generate the local presets (the script writes `LLVM_ROOT`, and
`VCPKG_ROOT` when `-VcpkgRoot` is given, into the generated MSVC/clang-cl
presets):

```powershell
pwsh -File .\Generate-CMakeUserPresets.ps1 -Force
```

For non-default LLVM/vcpkg locations:

```powershell
pwsh -File .\Generate-CMakeUserPresets.ps1 `
    -LlvmRoot D:\Dev\Toolchains\LLVM `
    -VcpkgRoot D:\Dev\vcpkg `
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

## vcpkg integration

CMake accepts a single `CMAKE_TOOLCHAIN_FILE`, so every preset points at
`cmake/toolchains/vcpkg-toolchain.cmake`, which includes vcpkg's
`scripts/buildsystems/vcpkg.cmake` and aborts with a clear message when
`VCPKG_ROOT` is wrong.

vcpkg builds dependency packages in its own clean environment and does **not**
inherit the consumer preset's toolchain file or environment. The overlay
triplets in `triplets/` therefore chainload the same toolchain files:

| Preset | vcpkg target triplet | Compiler used for ports |
|---|---|---|
| `msvc` | `x64-windows` (built-in) | MSVC (same toolchain vcpkg detects) |
| `clang-msvc` | `x64-windows` (built-in) | MSVC — ABI-compatible with clang-cl + MS STL |
| `clang-msvc` with clang-cl ports | `x64-windows-clang` (overlay) | clang-cl |
| `gcc-ucrt` | `x64-mingw-ucrt` (overlay) | WinLibs GCC UCRT |
| `clang-mingw-ucrt` | `x64-mingw-clang-ucrt` (overlay) | Official Clang + WinLibs |
| `gcc-msvcrt-rust` | `x64-mingw-msvcrt` (overlay) | WinLibs GCC MSVCRT |

Notes:

- MinGW flavors get separate triplet names. vcpkg's built-in
  `x64-mingw-dynamic` / `x64-mingw-static` triplets do not distinguish
  UCRT from MSVCRT and expect `x86_64-w64-mingw32-*` tools on `PATH`; using
  them for both WinLibs builds would mix binaries in one installed tree.
- Each overlay triplet sets `VCPKG_ENV_PASSTHROUGH_UNTRACKED PATH` so vcpkg's
  clean port-build environment can still find host tools such as ninja.
  The bridge toolchain also exports `LLVM_ROOT`, `WINLIBS_UCRT_ROOT`,
  `WINLIBS_RUST_ROOT` and `NINJA_EXE`, and the triplets pass them through, so
  port builds resolve the same toolchain roots whether they came from the
  environment, `-D...`, or `CMakeUserPresets.json`.
- To build ports themselves with clang-cl instead of MSVC, configure with
  `-DVCPKG_TARGET_TRIPLET=x64-windows-clang` and
  `-DVCPKG_OVERLAY_TRIPLETS=${sourceDir}/triplets` (in addition to the existing
  `msvc`/`clang-msvc` preset settings). Use a separate build directory, e.g.
  `-B out/build/clang-msvc-clangports`, to keep both variants side by side.
- `vcpkg_installed` lives under each preset's build directory, so the five
  toolchains never share installed packages. Binary caching is controlled by
  vcpkg's own settings (`VCPKG_DEFAULT_BINARY_CACHE` or the default).
- vcpkg's applocal deployment copies dependency DLLs (for example `fmt.dll`,
  `libz.dll`, `libpng*.dll`) next to `toolchain-probe.exe`; the project's MinGW
  runtime deployment target copies the compiler runtime DLLs alongside them.
- MinGW community triplets are not covered by vcpkg CI upstream, so ports other
  than the ones pinned in `vcpkg.json` may not build with every toolchain.
- If vcpkg wants to download its own CMake (or another host tool) and that is
  undesirable offline, set `VCPKG_FORCE_SYSTEM_BINARIES=1` to use tools already
  on `PATH`.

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
