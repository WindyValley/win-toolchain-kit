include_guard(GLOBAL)
include("${CMAKE_CURRENT_LIST_DIR}/ToolchainPaths.cmake")

function(tc_require_directory variable description)
    if(NOT DEFINED ${variable} OR "${${variable}}" STREQUAL "")
        message(FATAL_ERROR "${variable} is empty (${description}).")
    endif()
    if(NOT IS_DIRECTORY "${${variable}}")
        message(FATAL_ERROR
            "${variable} does not point to an existing directory:\n"
            "  ${${variable}}")
    endif()
endfunction()

function(tc_find_required_program output directory)
    foreach(name IN LISTS ARGN)
        if(EXISTS "${directory}/${name}")
            set(${output} "${directory}/${name}" PARENT_SCOPE)
            return()
        endif()
    endforeach()
    string(JOIN ", " names ${ARGN})
    message(FATAL_ERROR
        "No required program was found in:\n"
        "  ${directory}\n"
        "Tried: ${names}")
endfunction()

function(tc_configure_ninja)
    if(NOT "${NINJA_EXE}" STREQUAL "")
        if(NOT EXISTS "${NINJA_EXE}")
            message(FATAL_ERROR "NINJA_EXE does not exist: ${NINJA_EXE}")
        endif()
        set(CMAKE_MAKE_PROGRAM "${NINJA_EXE}" CACHE FILEPATH "" FORCE)
    endif()
endfunction()

function(tc_configure_mingw_root root)
    set(CMAKE_SYSTEM_NAME Windows CACHE STRING "" FORCE)
    set(CMAKE_SYSTEM_PROCESSOR x86_64 CACHE STRING "" FORCE)
    set(CMAKE_FIND_ROOT_PATH "${root}" CACHE STRING "" FORCE)
    set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER CACHE STRING "" FORCE)
    set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY CACHE STRING "" FORCE)
    set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY CACHE STRING "" FORCE)
    set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY CACHE STRING "" FORCE)
endfunction()
