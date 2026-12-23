-- Official LLVM clang targeting MinGW-w64 UCRT, using the WinLibs UCRT root
-- for headers, libstdc++, binutils and import libraries.
--
-- Required environment variables (no machine-local paths are hard-coded):
--   LLVM_ROOT         official LLVM installation root
--   WINLIBS_UCRT_ROOT WinLibs x86_64 UCRT MinGW root (contains bin/, x86_64-w64-mingw32/)
--
-- Example:
--   includes("D:/path/to/win-toolchain-kit/xmake/toolchains/clang-mingw-ucrt.lua")
--   add_requires("zlib")
toolchain("clang-mingw-ucrt")
    set_kind("standalone")
    set_homepage("https://clang.llvm.org/")
    set_description("Official Clang + WinLibs UCRT x64 (GNU target)")
    set_runtimes("stdc++_static", "stdc++_shared", "c++_static", "c++_shared")

    on_load(function (toolchain)
        local llvm_root = os.getenv("LLVM_ROOT")
        local mingw_root = os.getenv("WINLIBS_UCRT_ROOT")
        if not llvm_root or llvm_root == "" then
            raise("LLVM_ROOT is not set (example: D:/Dev/Toolchains/LLVM)")
        end
        if not mingw_root or mingw_root == "" then
            raise("WINLIBS_UCRT_ROOT is not set (example: D:/Dev/Toolchains/winlibs-ucrt/mingw64)")
        end

        local llvm_bin = path.join(llvm_root, "bin")
        local mingw_bin = path.join(mingw_root, "bin")
        local target = "--target=x86_64-w64-windows-gnu"
        local sysroot = "--sysroot=" .. mingw_root
        local binflag = "-B" .. mingw_bin

        toolchain:add("toolset", "cc", path.join(llvm_bin, "clang.exe"))
        toolchain:add("toolset", "cxx", path.join(llvm_bin, "clang++.exe"), path.join(llvm_bin, "clang.exe"))
        toolchain:add("toolset", "ld", path.join(llvm_bin, "clang++.exe"), path.join(llvm_bin, "clang.exe"))
        toolchain:add("toolset", "sh", path.join(llvm_bin, "clang++.exe"), path.join(llvm_bin, "clang.exe"))
        toolchain:add("toolset", "as", path.join(llvm_bin, "clang.exe"))
        toolchain:add("toolset", "ar", path.join(mingw_bin, "x86_64-w64-mingw32-gcc-ar.exe"))
        toolchain:add("toolset", "ranlib", path.join(mingw_bin, "x86_64-w64-mingw32-gcc-ranlib.exe"))
        toolchain:add("toolset", "strip", path.join(mingw_bin, "strip.exe"))
        toolchain:add("toolset", "objcopy", path.join(mingw_bin, "objcopy.exe"))
        toolchain:add("toolset", "objdump", path.join(mingw_bin, "objdump.exe"))
        toolchain:add("toolset", "nm", path.join(mingw_bin, "nm.exe"))
        toolchain:add("toolset", "mrc", path.join(mingw_bin, "windres.exe"))
        toolchain:add("toolset", "dlltool", path.join(mingw_bin, "dlltool.exe"))

        toolchain:add("runenvs", "PATH", mingw_bin .. ";" .. llvm_bin)

        toolchain:add("cxflags", target, binflag, sysroot)
        toolchain:add("cxxflags", "-stdlib=libstdc++")
        toolchain:add("asflags", target, binflag, sysroot)
        toolchain:add("ldflags", target, binflag, sysroot, "--rtlib=libgcc", "-fuse-ld=ld")
        toolchain:add("shflags", target, binflag, sysroot, "--rtlib=libgcc", "-fuse-ld=ld")
    end)
