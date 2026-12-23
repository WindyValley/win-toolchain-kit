# win-toolchain-kit

Shared Windows toolchain layout for **CMake + Ninja Multi-Config + vcpkg** and
**xmake / xrepo**, covering MSVC, clang-cl, WinLibs GCC (UCRT/MSVCRT) and
official Clang targeting MinGW-w64 UCRT.

The kit keeps machine-local paths and generator environments out of project
files. Consuming projects reference this checkout instead of copying `cmake/`,
`triplets/` or xmake adapters into their own repositories.

## Layout

```text
cmake/
  toolchains/           vcpkg wrapper and compiler toolchain files
  MinGWRuntimeDependencies.cmake
  CopyRuntimeDependencies.cmake
triplets/               vcpkg overlay triplets for MinGW / clang-cl ports
xmake/
  README.md             xmake / xrepo usage
  toolchains/           xmake toolchain definitions (clang-mingw-ucrt)
  toolchain-modules/    xmake module overrides (MinGW Meson host_machine fix)
Generate-CMakeUserPresets.ps1
Build.ps1               interactive / CLI configure+build helper
CMakePresets.json       baseline presets for this probe project
```

## CMake + vcpkg

`CMakeUserPresets.json` is machine-local and ignored by `.gitignore`; only
portable baseline presets belong in the tracked `CMakePresets.json`.

### Using the kit from another project

Set `TOOLCHAIN_KIT_ROOT` to this checkout and keep machine-specific presets in
`CMakeUserPresets.json` (ignored, never committed). `CMakePresets.json` in a
consuming project should only contain portable baseline presets
(`ninja-multi-base`, `msvc`, `clang-msvc`) that do not depend on this checkout.
Presets that reference the kit's toolchain wrapper, overlay triplets or local
toolchain roots belong in `CMakeUserPresets.json`.

Examples of the kit-provided settings used by a consumer's user preset:

- `toolchainFile`: `$env{TOOLCHAIN_KIT_ROOT}/cmake/toolchains/vcpkg-toolchain.cmake`
  (and the chainload toolchain in the same directory)
- `VCPKG_OVERLAY_TRIPLETS`: `$env{TOOLCHAIN_KIT_ROOT}/triplets`
- `MinGWRuntimeDependencies.cmake` is appended to `CMAKE_MODULE_PATH` by the
  vcpkg wrapper; consuming projects may simply call
  `include(MinGWRuntimeDependencies OPTIONAL)` for MinGW runtime DLL deployment
  without naming this checkout.

### Machine-local MSVC / clang-cl presets

`Generate-CMakeUserPresets.ps1` temporarily loads Visual Studio's developer
environment, restores the caller environment, and writes `CMakeUserPresets.json`
with `msvc-local` and `clang-msvc-local` configure/build/test presets. The
presets carry `PATH`, `INCLUDE`, `LIB`, `LIBPATH` and the vcpkg wrapper path
themselves, so a preloaded Developer prompt is not required. Local preset names
avoid colliding with the portable `msvc` / `clang-msvc` baselines in
`CMakePresets.json`.

```powershell
pwsh -File D:\path\to\win-toolchain-kit\Generate-CMakeUserPresets.ps1 `
    -ProjectRoot D:\path\to\project -Force
```

For non-default LLVM/vcpkg locations:

```powershell
pwsh -File D:\path\to\win-toolchain-kit\Generate-CMakeUserPresets.ps1 `
    -ProjectRoot D:\path\to\project `
    -LlvmRoot D:\Dev\Toolchains\LLVM `
    -VcpkgRoot D:\Dev\vcpkg `
    -Force
```

### Interactive build script

`Build.ps1` guides you through the machine-local paths required by the chosen
toolchain and then configures and builds through the project's presets. Every
value can also be passed directly as a command-line parameter, which skips the
corresponding prompt (combine with `-NonInteractive` for CI):

```powershell
# Interactive: choose preset and enter missing paths when prompted
pwsh -File .\Build.ps1

# Non-interactive: specify everything on the command line
pwsh -File .\Build.ps1 -Preset gcc-ucrt `
    -WinlibsUcrtRoot D:\Dev\Toolchains\winlibs-ucrt\mingw64 `
    -VcpkgRoot D:\Dev\vcpkg `
    -Configuration Release -NonInteractive
```

Parameters: `-Preset` (`msvc`, `clang-msvc`, `gcc-ucrt`, `clang-mingw-ucrt`,
`gcc-msvcrt-rust`), `-Configuration`, `-ProjectRoot`, `-LlvmRoot`,
`-WinlibsUcrtRoot`, `-WinlibsRustRoot`, `-VcpkgRoot`, `-NinjaExe`, `-Fresh`,
`-ConfigureOnly`, `-NonInteractive`, `-Jobs`. Unspecified paths fall back to
`LLVM_ROOT`, `WINLIBS_UCRT_ROOT`, `WINLIBS_RUST_ROOT`, `VCPKG_ROOT` and
`NINJA_EXE`. For MSVC/clang-cl the script regenerates the machine-local
`msvc-local` / `clang-msvc-local` presets before configuring.

### Machine roots

No machine-local paths are stored in the repository. `ToolchainPaths.cmake`
reads each value from a CMake cache variable (`-D...` or a `cacheVariables`
entry in `CMakeUserPresets.json`) or an environment variable with the same
name.

| Variable | Meaning | Example |
|---|---|---|
| `LLVM_ROOT` | Official LLVM installation | `D:/Dev/Toolchains/LLVM` |
| `WINLIBS_UCRT_ROOT` | WinLibs UCRT MinGW root | `D:/Dev/Toolchains/winlibs-ucrt/mingw64` |
| `WINLIBS_RUST_ROOT` | WinLibs MSVCRT MinGW root | `D:/Dev/Toolchains/winlibs-msvcrt/mingw64` |
| `VCPKG_ROOT` | vcpkg checkout (contains `scripts/buildsystems/vcpkg.cmake`) | `D:/Dev/vcpkg` |
| `NINJA_EXE` | Optional absolute `ninja.exe` path | `C:/Users/<user>/scoop/apps/ninja/current/ninja.exe` |

A bootstrapped vcpkg is required; the first configure runs `vcpkg install` in
manifest mode and populates `<build dir>/vcpkg_installed`.

### Configure / build (this probe project)

```powershell
cmake --preset msvc
cmake --preset clang-msvc
cmake --preset gcc-ucrt
cmake --preset clang-mingw-ucrt
cmake --preset gcc-msvcrt-rust

cmake --build --preset msvc-debug
cmake --build --preset clang-msvc-debug
cmake --build --preset gcc-ucrt-debug
cmake --build --preset clang-mingw-ucrt-debug
```

For projects using the generator script, use `msvc-local` / `clang-msvc-local`
and their `-debug` / `-release` build presets.

## vcpkg integration

CMake accepts a single `CMAKE_TOOLCHAIN_FILE`, so presets point at
`cmake/toolchains/vcpkg-toolchain.cmake`, which includes vcpkg's
`scripts/buildsystems/vcpkg.cmake` and fails clearly when `VCPKG_ROOT` is
wrong. The wrapper also appends `cmake/` to `CMAKE_MODULE_PATH` and exports the
toolchain-root variables to vcpkg port builds.

vcpkg builds dependency packages in a clean environment and does not inherit
the consumer preset's toolchain file or environment. The overlay triplets in
`triplets/` chainload the same toolchain files:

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
  `x64-mingw-dynamic` / `x64-mingw-static` triplets do not distinguish UCRT
  from MSVCRT and expect `x86_64-w64-mingw32-*` tools on `PATH`; using them for
  both WinLibs builds would mix binaries in one installed tree.
- Each overlay triplet sets `VCPKG_ENV_PASSTHROUGH_UNTRACKED PATH` so vcpkg's
  clean port-build environment can still find host tools such as ninja. The
  bridge toolchain exports `LLVM_ROOT`, `WINLIBS_UCRT_ROOT`, `WINLIBS_RUST_ROOT`
  and `NINJA_EXE`, and the triplets pass them through, so port builds resolve
  the same roots whether they came from the environment, `-D...`, or
  `CMakeUserPresets.json`.
- To build ports themselves with clang-cl instead of MSVC, configure with
  `-DVCPKG_TARGET_TRIPLET=x64-windows-clang` and
  `-DVCPKG_OVERLAY_TRIPLETS=<kit>/triplets` (plus the existing `msvc` /
  `clang-msvc` preset settings). Use a separate build directory to keep both
  variants side by side.
- `vcpkg_installed` lives under each preset's build directory, so toolchains
  never share installed packages. Binary caching follows vcpkg's own settings
  (`VCPKG_DEFAULT_BINARY_CACHE` or the default).
- vcpkg applocal deployment copies dependency DLLs next to the executable; the
  MinGW runtime deployment target copies the compiler runtime DLLs as well.
- MinGW community triplets are not covered by vcpkg CI upstream, so ports other
  than the ones pinned in `vcpkg.json` may not build with every toolchain.
- If vcpkg wants to download its own CMake or another host tool and that is
  undesirable offline, set `VCPKG_FORCE_SYSTEM_BINARIES=1` to use tools already
  on `PATH`.

## xmake / xrepo

The `xmake/` directory contains adapters for the same toolchains:

- `xmake/toolchains/clang-mingw-ucrt.lua` — official Clang + WinLibs UCRT
  standalone toolchain, reading `LLVM_ROOT` and `WINLIBS_UCRT_ROOT`.
- `xmake/toolchain-modules/mingw-meson/modules/package/tools/meson.lua` —
  xmake 3.1.3 `package.tools.meson` override that writes `[host_machine]` for
  MinGW packages (xmake emits a cross file for MinGW but previously skipped
  host/target machine metadata on Windows hosts).

Usage is documented in [`xmake/README.md`](xmake/README.md):

```lua
-- xrepo config script
add_toolchaindirs("D:/path/to/win-toolchain-kit/xmake/toolchain-modules")
includes("D:/path/to/win-toolchain-kit/xmake/toolchains/clang-mingw-ucrt.lua")
add_requires("zlib") -- or your package set
```

For GCC UCRT use xmake's built-in MinGW toolchain:

```powershell
xrepo install -y --build -p mingw -a x86_64 --toolchain=mingw `
    --mingw=$env:WINLIBS_UCRT_ROOT <config.lua>
```

## Clang + WinLibs POSIX thread linkage

For CMake targets that use `std::thread`, `std::mutex`, or pthread APIs, declare
the dependency explicitly so Clang's MinGW driver passes `-pthread`:

```cmake
set(THREADS_PREFER_PTHREAD_FLAG TRUE)
find_package(Threads REQUIRED)
target_link_libraries(my_target PRIVATE Threads::Threads)
```

The Clang-MinGW toolchain files also keep `-B` and `-stdlib=libstdc++` in
language flags, move `--rtlib=libgcc` and `-fuse-ld=ld` to linker-only flags,
and avoid `CMAKE_<LANG>_COMPILER_EXTERNAL_TOOLCHAIN` because this driver
reports `--gcc-toolchain=...` as unused.
