# xmake / xrepo adapters

These files adapt the toolchains managed by `win-toolchain-kit` to xmake and
xrepo. They live here so the CMake/vcpkg and xmake/xrepo paths share one source
of truth for toolchain roots and quirks.

## Toolchain definitions

| Toolchain | xmake selection | Adapter |
|---|---|---|
| MSVC | `-p windows -a x64 --toolchain=msvc` | xmake built-in |
| clang-cl | `-p windows -a x64 --toolchain=clang-cl` (with VS Developer environment) | xmake built-in |
| WinLibs GCC UCRT | `-p mingw -a x86_64 --toolchain=mingw --mingw=$env{WINLIBS_UCRT_ROOT}` | xmake built-in |
| Official Clang + WinLibs UCRT | `--toolchain=clang-mingw-ucrt` | `toolchains/clang-mingw-ucrt.lua` |

`toolchains/clang-mingw-ucrt.lua` reads `LLVM_ROOT` and
`WINLIBS_UCRT_ROOT` from the environment. Include it in an xmake/xrepo project
or install script with:

```lua
includes("D:/path/to/win-toolchain-kit/xmake/toolchains/clang-mingw-ucrt.lua")
```

## Meson module override (MinGW `host_machine` fix)

xmake 3.1.3's bundled `package.tools.meson` generates `--cross-file` for MinGW
packages but only writes `[host_machine]` when `package:is_cross()` is true.
Windows-hosted MinGW builds therefore omitted `[host_machine]`, which breaks
packages that inspect the host/platform in Meson.

`toolchain-modules/mingw-meson/modules/package/tools/meson.lua` is a copy of
that module with the condition extended to `package:is_plat("mingw")`. xmake's
`add_toolchaindirs()` scans every child directory for a `modules/` folder, so
this can be injected without modifying the xmake installation:

```lua
-- xrepo config script, for example xrepo-config.lua
add_toolchaindirs("D:/path/to/win-toolchain-kit/xmake/toolchain-modules")
add_requires("zlib") -- or your package set
```

Run xrepo with the isolated profile/global directories you use for the build.
The override is version-neutral and can be removed once the upstream xmake
module writes `[host_machine]` for MinGW itself.
