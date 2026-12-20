include_guard(GLOBAL)

# Import the x64 MSVC/Windows SDK metadata without requiring Developer
# PowerShell. The first configure captures VsDevCmd.bat output. CMake then
# propagates the captured values into every try_compile test project, so nested
# toolchain loads do not call VsDevCmd.bat again.
#
# CMAKE_TRY_COMPILE_PLATFORM_VARIABLES is specifically intended for custom
# variables used by toolchain files.

set(_tc_vs_platform_variables
    TC_VS_ENV_READY
    TC_VS_ROOT
    TC_VS_INCLUDE_ENV
    TC_VS_LIB_ENV
    TC_VS_LIBPATH_ENV
    TC_VS_VCTOOLS
    TC_VS_WINSDKDIR
    TC_VS_WINSDKVER
)

list(APPEND
    CMAKE_TRY_COMPILE_PLATFORM_VARIABLES
    ${_tc_vs_platform_variables}
)
list(REMOVE_DUPLICATES CMAKE_TRY_COMPILE_PLATFORM_VARIABLES)
set(
    CMAKE_TRY_COMPILE_PLATFORM_VARIABLES
    "${CMAKE_TRY_COMPILE_PLATFORM_VARIABLES}"
    CACHE STRING
    "Platform variables propagated to CMake try_compile projects"
    FORCE
)

if(TC_VS_ENV_READY)
    # This branch is used by try_compile child configurations and by later
    # reconfigures of an existing build tree.
    set(_vs_root "${TC_VS_ROOT}")
    set(_tc_include "${TC_VS_INCLUDE_ENV}")
    set(_tc_lib "${TC_VS_LIB_ENV}")
    set(_tc_libpath "${TC_VS_LIBPATH_ENV}")
    set(_tc_vctools "${TC_VS_VCTOOLS}")
    set(_tc_winsdk_dir "${TC_VS_WINSDKDIR}")
    set(_tc_winsdk_version "${TC_VS_WINSDKVER}")
    set(_tc_vs_metadata_reused TRUE)
else()
    set(_system_drive "$ENV{SystemDrive}")
    if("${_system_drive}" STREQUAL "")
        set(_system_drive "C:")
    endif()

    set(_vswhere
        "${_system_drive}/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe")
    if(NOT EXISTS "${_vswhere}")
        set(_vswhere
            "${_system_drive}/Program Files/Microsoft Visual Studio/Installer/vswhere.exe")
    endif()

    if(NOT EXISTS "${_vswhere}")
        message(FATAL_ERROR
            "vswhere.exe was not found. Install Visual Studio Build Tools "
            "with the 'Desktop development with C++' workload.")
    endif()

    execute_process(
        COMMAND "${_vswhere}"
            -latest
            -products *
            -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64
            -property installationPath
        OUTPUT_VARIABLE _vs_root
        ERROR_VARIABLE _vswhere_error
        OUTPUT_STRIP_TRAILING_WHITESPACE
        RESULT_VARIABLE _vswhere_result
        ENCODING UTF-8
    )

    if(NOT _vswhere_result EQUAL 0 OR "${_vs_root}" STREQUAL "")
        message(FATAL_ERROR
            "No Visual Studio installation containing the x64/x86 MSVC tools was found.\n"
            "vswhere exit code: ${_vswhere_result}\n"
            "vswhere error: ${_vswhere_error}")
    endif()

    file(TO_CMAKE_PATH "${_vs_root}" _vs_root)
    set(_vsdevcmd "${_vs_root}/Common7/Tools/VsDevCmd.bat")

    if(NOT EXISTS "${_vsdevcmd}")
        message(FATAL_ERROR "VsDevCmd.bat was not found at: ${_vsdevcmd}")
    endif()

    set(_capture_script
        "${CMAKE_CURRENT_LIST_DIR}/CaptureVisualStudioEnvironment.cmd")

    if(NOT EXISTS "${_capture_script}")
        message(FATAL_ERROR
            "Visual Studio environment capture helper was not found:\n"
            "  ${_capture_script}")
    endif()

    execute_process(
        COMMAND "${_capture_script}" "${_vsdevcmd}" "${_vswhere}"
        OUTPUT_VARIABLE _vs_environment
        ERROR_VARIABLE _vs_environment_error
        OUTPUT_STRIP_TRAILING_WHITESPACE
        RESULT_VARIABLE _vsdev_result
        ENCODING OEM
    )

    if(NOT _vsdev_result EQUAL 0)
        message(FATAL_ERROR
            "VsDevCmd.bat failed with exit code ${_vsdev_result}.\n"
            "Capture helper: ${_capture_script}\n"
            "VsDevCmd.bat: ${_vsdevcmd}\n"
            "vswhere.exe: ${_vswhere}\n"
            "Error output:\n${_vs_environment_error}")
    endif()

    function(_tc_extract_vs_value marker output)
        string(
            REGEX MATCH
            "(^|[\r\n])${marker}=([^\r\n]*)"
            _match
            "${_vs_environment}"
        )
        if(NOT _match)
            message(FATAL_ERROR
                "VsDevCmd.bat did not emit ${marker}.\n"
                "Captured output:\n${_vs_environment}")
        endif()
        set(${output} "${CMAKE_MATCH_2}" PARENT_SCOPE)
    endfunction()

    _tc_extract_vs_value("__TC_INCLUDE__" _tc_include)
    _tc_extract_vs_value("__TC_LIB__" _tc_lib)
    _tc_extract_vs_value("__TC_LIBPATH__" _tc_libpath)
    _tc_extract_vs_value("__TC_VCTOOLS__" _tc_vctools)
    _tc_extract_vs_value("__TC_WINSDKDIR__" _tc_winsdk_dir)
    _tc_extract_vs_value("__TC_WINSDKVER__" _tc_winsdk_version)

    # Cache exactly the metadata needed to reconstruct this toolchain. These
    # variables are propagated to try_compile by the list above.
    set(TC_VS_ENV_READY TRUE CACHE BOOL
        "Visual Studio toolchain metadata has been captured" FORCE)
    set(TC_VS_ROOT "${_vs_root}" CACHE PATH
        "Visual Studio installation root" FORCE)
    set(TC_VS_INCLUDE_ENV "${_tc_include}" CACHE STRING
        "Captured Visual Studio INCLUDE value" FORCE)
    set(TC_VS_LIB_ENV "${_tc_lib}" CACHE STRING
        "Captured Visual Studio LIB value" FORCE)
    set(TC_VS_LIBPATH_ENV "${_tc_libpath}" CACHE STRING
        "Captured Visual Studio LIBPATH value" FORCE)
    set(TC_VS_VCTOOLS "${_tc_vctools}" CACHE PATH
        "Captured VCToolsInstallDir" FORCE)
    set(TC_VS_WINSDKDIR "${_tc_winsdk_dir}" CACHE PATH
        "Captured WindowsSdkDir" FORCE)
    set(TC_VS_WINSDKVER "${_tc_winsdk_version}" CACHE STRING
        "Captured WindowsSDKVersion" FORCE)
endif()

if("${_tc_include}" STREQUAL "")
    message(FATAL_ERROR
        "The captured Visual Studio INCLUDE value is empty. "
        "Check the installed MSVC and Windows SDK components.")
endif()

if("${_tc_lib}" STREQUAL "")
    message(FATAL_ERROR
        "The captured Visual Studio LIB value is empty. "
        "Check the installed MSVC and Windows SDK components.")
endif()

# These process variables help configure-time checks. The actual Ninja rules do
# not depend on them; include and library paths are also persisted as flags.
set(ENV{INCLUDE} "${_tc_include}")
set(ENV{LIB} "${_tc_lib}")
set(ENV{LIBPATH} "${_tc_libpath}")
set(ENV{VCToolsInstallDir} "${_tc_vctools}")
set(ENV{WindowsSdkDir} "${_tc_winsdk_dir}")
set(ENV{WindowsSDKVersion} "${_tc_winsdk_version}")

function(_tc_make_include_flags input_value output_variable)
    set(_paths "${input_value}")
    set(_flags "")
    set(_valid_paths "")

    foreach(_path IN LISTS _paths)
        string(STRIP "${_path}" _path)
        if("${_path}" STREQUAL "")
            continue()
        endif()

        file(TO_CMAKE_PATH "${_path}" _normalized)
        list(APPEND _valid_paths "${_normalized}")
        string(APPEND _flags " /I\"${_normalized}\"")
    endforeach()

    list(REMOVE_DUPLICATES _valid_paths)
    string(STRIP "${_flags}" _flags)

    set(${output_variable} "${_flags}" PARENT_SCOPE)
    set(${output_variable}_PATHS "${_valid_paths}" PARENT_SCOPE)
endfunction()

function(_tc_make_libpath_flags output_variable)
    set(_paths ${ARGN})
    set(_flags "")
    set(_valid_paths "")

    foreach(_path IN LISTS _paths)
        string(STRIP "${_path}" _path)
        if("${_path}" STREQUAL "")
            continue()
        endif()

        file(TO_CMAKE_PATH "${_path}" _normalized)
        list(APPEND _valid_paths "${_normalized}")
    endforeach()

    list(REMOVE_DUPLICATES _valid_paths)

    foreach(_path IN LISTS _valid_paths)
        string(APPEND _flags " /LIBPATH:\"${_path}\"")
    endforeach()

    string(STRIP "${_flags}" _flags)
    set(${output_variable} "${_flags}" PARENT_SCOPE)
    set(${output_variable}_PATHS "${_valid_paths}" PARENT_SCOPE)
endfunction()

_tc_make_include_flags("${_tc_include}" _tc_msvc_include_flags)
_tc_make_libpath_flags(
    _tc_msvc_libpath_flags
    ${_tc_lib}
    ${_tc_libpath}
)

# Persist header paths in Ninja compile and resource-compiler rules.
string(STRIP
    "${CMAKE_C_FLAGS_INIT} ${_tc_msvc_include_flags}"
    CMAKE_C_FLAGS_INIT)
string(STRIP
    "${CMAKE_CXX_FLAGS_INIT} ${_tc_msvc_include_flags}"
    CMAKE_CXX_FLAGS_INIT)
string(STRIP
    "${CMAKE_RC_FLAGS_INIT} ${_tc_msvc_include_flags}"
    CMAKE_RC_FLAGS_INIT)

# Persist library paths in executable/shared/module link rules.
string(STRIP
    "${CMAKE_EXE_LINKER_FLAGS_INIT} ${_tc_msvc_libpath_flags}"
    CMAKE_EXE_LINKER_FLAGS_INIT)
string(STRIP
    "${CMAKE_SHARED_LINKER_FLAGS_INIT} ${_tc_msvc_libpath_flags}"
    CMAKE_SHARED_LINKER_FLAGS_INIT)
string(STRIP
    "${CMAKE_MODULE_LINKER_FLAGS_INIT} ${_tc_msvc_libpath_flags}"
    CMAKE_MODULE_LINKER_FLAGS_INIT)

set(_tc_windows_h "")
foreach(_include_dir IN LISTS _tc_msvc_include_flags_PATHS)
    if(EXISTS "${_include_dir}/Windows.h")
        set(_tc_windows_h "${_include_dir}/Windows.h")
        break()
    endif()
    if(EXISTS "${_include_dir}/windows.h")
        set(_tc_windows_h "${_include_dir}/windows.h")
        break()
    endif()
endforeach()

if("${_tc_windows_h}" STREQUAL "")
    string(JOIN "\n  " _include_report ${_tc_msvc_include_flags_PATHS})
    message(FATAL_ERROR
        "Windows.h was not found in any captured INCLUDE directory:\n"
        "  ${_include_report}\n"
        "Install a Windows 10/11 SDK through Visual Studio Installer.")
endif()

file(TO_CMAKE_PATH "${_tc_vctools}" _tc_vctools)
file(TO_CMAKE_PATH "${_tc_winsdk_dir}" _tc_winsdk_dir)
string(REGEX REPLACE "[/\\\\]+$" "" _tc_winsdk_version "${_tc_winsdk_version}")

set(TC_VS_CL
    "${_tc_vctools}/bin/Hostx64/x64/cl.exe"
    CACHE INTERNAL "MSVC compiler" FORCE)
set(TC_VS_LINK
    "${_tc_vctools}/bin/Hostx64/x64/link.exe"
    CACHE INTERNAL "MSVC linker" FORCE)
set(TC_VS_LIB
    "${_tc_vctools}/bin/Hostx64/x64/lib.exe"
    CACHE INTERNAL "MSVC librarian" FORCE)
set(TC_VS_RC
    "${_tc_winsdk_dir}/bin/${_tc_winsdk_version}/x64/rc.exe"
    CACHE INTERNAL "Windows resource compiler" FORCE)
set(TC_VS_MT
    "${_tc_winsdk_dir}/bin/${_tc_winsdk_version}/x64/mt.exe"
    CACHE INTERNAL "Windows manifest tool" FORCE)

foreach(_tool TC_VS_CL TC_VS_LINK TC_VS_LIB TC_VS_RC TC_VS_MT)
    if(NOT EXISTS "${${_tool}}")
        message(FATAL_ERROR "${_tool} was not found at: ${${_tool}}")
    endif()
endforeach()

list(LENGTH _tc_msvc_include_flags_PATHS _tc_include_count)
list(LENGTH _tc_msvc_libpath_flags_PATHS _tc_libpath_count)

get_property(_tc_in_try_compile GLOBAL PROPERTY IN_TRY_COMPILE)
if(NOT _tc_in_try_compile)
    if(_tc_vs_metadata_reused)
        set(_tc_metadata_action "Reused")
    else()
        set(_tc_metadata_action "Captured")
    endif()

    message(STATUS
        "${_tc_metadata_action} Visual Studio metadata from: ${_vs_root}")
    message(STATUS
        "MSVC/SDK include directories persisted: ${_tc_include_count}")
    message(STATUS
        "MSVC/SDK library directories persisted: ${_tc_libpath_count}")
    message(STATUS "Windows.h found at: ${_tc_windows_h}")
endif()
