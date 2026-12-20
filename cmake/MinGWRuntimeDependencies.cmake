include_guard(GLOBAL)

#[[
Deploy the actual non-system runtime DLL dependencies of a MinGW target.

Usage:

  include(cmake/MinGWRuntimeDependencies.cmake)

  mingw_copy_runtime_dependencies(
      my_executable
      SEARCH_DIRECTORIES
          "${SOME_THIRD_PARTY_DLL_DIRECTORY}"
  )

Implementation note:

On Windows, CMake's Ninja generators append TARGET POST_BUILD commands to the
link command. If the post-build program itself has a quoted path such as
"C:/Program Files/CMake/bin/cmake.exe", nested cmd.exe /C quoting can produce an
invalid command line.

This module therefore creates a separate, configuration-specific custom build
edge that depends on the linked target. It is semantically post-link, but it is
not concatenated into the linker command.

The deployment target is included in ALL, so normal commands such as:

  cmake --build --preset clang-mingw-ucrt-release

run it automatically. When building one named target explicitly, use the
generated target shown during configuration:
  <target>-runtime-dependencies
]]
function(mingw_copy_runtime_dependencies target)
    if(NOT TARGET "${target}")
        message(FATAL_ERROR
            "mingw_copy_runtime_dependencies: target does not exist: ${target}")
    endif()

    # The same project-level call may be used by all presets.
    if(NOT WIN32 OR NOT MINGW)
        return()
    endif()

    get_target_property(_already_configured
        "${target}"
        MINGW_RUNTIME_DEPENDENCIES_CONFIGURED
    )
    if(_already_configured)
        return()
    endif()

    set(options ALLOW_UNRESOLVED)
    set(one_value_args)
    set(multi_value_args SEARCH_DIRECTORIES)
    cmake_parse_arguments(
        MCRD
        "${options}"
        "${one_value_args}"
        "${multi_value_args}"
        ${ARGN}
    )

    if(MCRD_UNPARSED_ARGUMENTS)
        message(FATAL_ERROR
            "mingw_copy_runtime_dependencies: unknown arguments: "
            "${MCRD_UNPARSED_ARGUMENTS}")
    endif()

    get_target_property(_target_type "${target}" TYPE)

    if(_target_type STREQUAL "EXECUTABLE")
        set(_root_kind "EXECUTABLE")
    elseif(_target_type STREQUAL "SHARED_LIBRARY")
        set(_root_kind "LIBRARY")
    elseif(_target_type STREQUAL "MODULE_LIBRARY")
        set(_root_kind "MODULE")
    else()
        message(FATAL_ERROR
            "mingw_copy_runtime_dependencies only supports EXECUTABLE, "
            "SHARED_LIBRARY, and MODULE_LIBRARY targets. "
            "${target} is ${_target_type}.")
    endif()

    set(_search_directories "")

    # A toolchain-provided runtime directory is authoritative. For official
    # Clang + WinLibs this deliberately excludes LLVM/bin, because the produced
    # program uses WinLibs' libstdc++, libgcc and thread runtime.
    if(DEFINED MINGW_RUNTIME_SEARCH_DIRS AND
       NOT "${MINGW_RUNTIME_SEARCH_DIRS}" STREQUAL "")
        list(APPEND
            _search_directories
            ${MINGW_RUNTIME_SEARCH_DIRS}
        )
    elseif(DEFINED CMAKE_SYSROOT AND
           NOT "${CMAKE_SYSROOT}" STREQUAL "" AND
           IS_DIRECTORY "${CMAKE_SYSROOT}/bin")
        list(APPEND
            _search_directories
            "${CMAKE_SYSROOT}/bin"
        )
    elseif(DEFINED CMAKE_CXX_COMPILER AND
           NOT "${CMAKE_CXX_COMPILER}" STREQUAL "")
        cmake_path(
            GET CMAKE_CXX_COMPILER
            PARENT_PATH
            _compiler_directory
        )
        if(IS_DIRECTORY "${_compiler_directory}")
            list(APPEND
                _search_directories
                "${_compiler_directory}"
            )
        endif()
    endif()

    list(APPEND
        _search_directories
        ${MCRD_SEARCH_DIRECTORIES}
    )

    set(_normalized_directories "")
    foreach(_directory IN LISTS _search_directories)
        if("${_directory}" STREQUAL "")
            continue()
        endif()

        cmake_path(
            ABSOLUTE_PATH _directory
            NORMALIZE
            OUTPUT_VARIABLE _absolute_directory
        )

        if(NOT IS_DIRECTORY "${_absolute_directory}")
            message(FATAL_ERROR
                "Runtime dependency search directory does not exist:\n"
                "  ${_absolute_directory}")
        endif()

        list(APPEND
            _normalized_directories
            "${_absolute_directory}"
        )
    endforeach()

    list(REMOVE_DUPLICATES _normalized_directories)

    if(NOT _normalized_directories)
        message(FATAL_ERROR
            "No MinGW runtime dependency search directory is available. "
            "Set MINGW_RUNTIME_SEARCH_DIRS in the toolchain or pass "
            "SEARCH_DIRECTORIES to mingw_copy_runtime_dependencies().")
    endif()

    set(_copy_script
        "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/CopyRuntimeDependencies.cmake")

    if(NOT EXISTS "${_copy_script}")
        message(FATAL_ERROR
            "Runtime dependency copy script was not found:\n"
            "  ${_copy_script}")
    endif()

    set(_objdump "")

    if(DEFINED MINGW_RUNTIME_OBJDUMP AND
       EXISTS "${MINGW_RUNTIME_OBJDUMP}")
        set(_objdump "${MINGW_RUNTIME_OBJDUMP}")
    elseif(DEFINED CMAKE_OBJDUMP AND
           EXISTS "${CMAKE_OBJDUMP}")
        set(_objdump "${CMAKE_OBJDUMP}")
    endif()

    if("${_objdump}" STREQUAL "")
        foreach(_directory IN LISTS _normalized_directories)
            foreach(_name
                x86_64-w64-mingw32-objdump.exe
                objdump.exe
                llvm-objdump.exe
            )
                if(EXISTS "${_directory}/${_name}")
                    set(_objdump "${_directory}/${_name}")
                    break()
                endif()
            endforeach()

            if(NOT "${_objdump}" STREQUAL "")
                break()
            endif()
        endforeach()
    endif()

    if("${_objdump}" STREQUAL "")
        message(FATAL_ERROR
            "No objdump executable was found for runtime dependency scanning. "
            "Set MINGW_RUNTIME_OBJDUMP/CMAKE_OBJDUMP or place objdump.exe in a "
            "runtime search directory.")
    endif()

    if(MCRD_ALLOW_UNRESOLVED)
        set(_fail_on_unresolved OFF)
    else()
        set(_fail_on_unresolved ON)
    endif()

    # Create a target-safe identifier for auxiliary target/file names.
    string(MAKE_C_IDENTIFIER "${target}" _safe_target_name)
    set(_deploy_target
        "${_safe_target_name}-runtime-dependencies")
    set(_metadata_directory
        "${CMAKE_CURRENT_BINARY_DIR}/CMakeFiles/${_safe_target_name}-runtime")

    # Avoid passing a semicolon list or pipe-delimited value through cmd.exe.
    # A generated text file is both easier to inspect and immune to shell
    # metacharacter parsing.
    string(REPLACE
        ";"
        "\n"
        _search_directories_text
        "${_normalized_directories}"
    )

    set(_search_directories_file
        "${_metadata_directory}/$<CONFIG>/search-directories.txt")
    set(_stamp_file
        "${_metadata_directory}/$<CONFIG>/runtime-dependencies.stamp")

    file(GENERATE
        OUTPUT "${_search_directories_file}"
        CONTENT "${_search_directories_text}\n"
    )

    # This is intentionally the OUTPUT signature rather than TARGET POST_BUILD.
    # Ninja now emits a separate command edge instead of nesting this invocation
    # inside the linker rule's outer cmd.exe /C command.
    add_custom_command(
        OUTPUT "${_stamp_file}"
        COMMAND
            "${CMAKE_COMMAND}"
            "-DROOT_FILE=$<TARGET_FILE:${target}>"
            "-DROOT_KIND=${_root_kind}"
            "-DDESTINATION_DIRECTORY=$<TARGET_FILE_DIR:${target}>"
            "-DSEARCH_DIRECTORIES_FILE=${_search_directories_file}"
            "-DOBJDUMP_EXECUTABLE=${_objdump}"
            "-DFAIL_ON_UNRESOLVED=${_fail_on_unresolved}"
            "-P"
            "${_copy_script}"
        COMMAND
            "${CMAKE_COMMAND}"
            -E
            touch
            "${_stamp_file}"
        DEPENDS
            "${target}"
            "${_copy_script}"
            "${_search_directories_file}"
        COMMENT
            "Copying MinGW runtime dependencies for ${target}"
        VERBATIM
    )

    add_custom_target(
        "${_deploy_target}"
        ALL
        DEPENDS "${_stamp_file}"
    )

    set_property(
        TARGET "${target}"
        PROPERTY MINGW_RUNTIME_DEPENDENCIES_CONFIGURED TRUE
    )
    set_property(
        TARGET "${target}"
        PROPERTY MINGW_RUNTIME_DEPLOY_TARGET "${_deploy_target}"
    )

    message(STATUS
        "MinGW runtime deployment target for ${target}: ${_deploy_target}")
endfunction()
