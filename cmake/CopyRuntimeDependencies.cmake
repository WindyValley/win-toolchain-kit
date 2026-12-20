cmake_minimum_required(VERSION 3.25)

# CMake 4.3 introduced CMP0207. Its NEW behavior normalizes resolved Windows
# paths to forward slashes before applying GET_RUNTIME_DEPENDENCIES filters.
# The exclusion expressions below already support normalized paths.
#
# Guard the policy check so this script remains valid with CMake 3.25–3.31,
# where CMP0207 does not exist.
if(POLICY CMP0207)
    cmake_policy(SET CMP0207 NEW)
endif()

foreach(_required
    ROOT_FILE
    ROOT_KIND
    DESTINATION_DIRECTORY
    SEARCH_DIRECTORIES_FILE
    OBJDUMP_EXECUTABLE
)
    if(NOT DEFINED ${_required} OR "${${_required}}" STREQUAL "")
        message(FATAL_ERROR
            "CopyRuntimeDependencies.cmake: missing ${_required}")
    endif()
endforeach()

if(NOT EXISTS "${ROOT_FILE}")
    message(FATAL_ERROR
        "Runtime dependency root does not exist:\n"
        "  ${ROOT_FILE}")
endif()

if(NOT EXISTS "${SEARCH_DIRECTORIES_FILE}")
    message(FATAL_ERROR
        "Runtime dependency search-directory file does not exist:\n"
        "  ${SEARCH_DIRECTORIES_FILE}")
endif()

if(NOT EXISTS "${OBJDUMP_EXECUTABLE}")
    message(FATAL_ERROR
        "objdump executable does not exist:\n"
        "  ${OBJDUMP_EXECUTABLE}")
endif()

if(NOT DEFINED FAIL_ON_UNRESOLVED)
    set(FAIL_ON_UNRESOLVED ON)
endif()

file(
    STRINGS
    "${SEARCH_DIRECTORIES_FILE}"
    _search_directories
    ENCODING UTF-8
)

set(_existing_search_directories "")
foreach(_directory IN LISTS _search_directories)
    string(STRIP "${_directory}" _directory)

    if("${_directory}" STREQUAL "")
        continue()
    endif()

    if(IS_DIRECTORY "${_directory}")
        list(APPEND
            _existing_search_directories
            "${_directory}"
        )
    else()
        message(FATAL_ERROR
            "Runtime dependency search directory does not exist:\n"
            "  ${_directory}")
    endif()
endforeach()
list(REMOVE_DUPLICATES _existing_search_directories)

file(MAKE_DIRECTORY "${DESTINATION_DIRECTORY}")

# Script mode does not inherit compiler information from the configured
# project, so explicitly select PE/COFF and the chosen objdump.
set(CMAKE_GET_RUNTIME_DEPENDENCIES_PLATFORM "windows+pe")
set(CMAKE_GET_RUNTIME_DEPENDENCIES_TOOL "objdump")
set(
    CMAKE_GET_RUNTIME_DEPENDENCIES_COMMAND
    "${OBJDUMP_EXECUTABLE}"
)

set(_dependency_arguments
    RESOLVED_DEPENDENCIES_VAR _resolved_dependencies
    UNRESOLVED_DEPENDENCIES_VAR _unresolved_dependencies
    CONFLICTING_DEPENDENCIES_PREFIX _dependency_conflicts
    DIRECTORIES ${_existing_search_directories}

    # Do not deploy Windows system DLLs.
    POST_EXCLUDE_REGEXES
        "^[A-Za-z]:[/\\\\][Ww][Ii][Nn][Dd][Oo][Ww][Ss]([/\\\\]|$)"
)

if(ROOT_KIND STREQUAL "EXECUTABLE")
    list(APPEND
        _dependency_arguments
        EXECUTABLES "${ROOT_FILE}"
    )
elseif(ROOT_KIND STREQUAL "LIBRARY")
    list(APPEND
        _dependency_arguments
        LIBRARIES "${ROOT_FILE}"
    )
elseif(ROOT_KIND STREQUAL "MODULE")
    list(APPEND
        _dependency_arguments
        MODULES "${ROOT_FILE}"
    )
else()
    message(FATAL_ERROR
        "Unknown ROOT_KIND: ${ROOT_KIND}")
endif()

file(GET_RUNTIME_DEPENDENCIES
    ${_dependency_arguments}
)

if(_dependency_conflicts_FILENAMES)
    set(_conflict_report "")

    foreach(_filename IN LISTS _dependency_conflicts_FILENAMES)
        string(APPEND
            _conflict_report
            "\n  ${_filename}:"
        )

        foreach(_candidate
            IN LISTS _dependency_conflicts_${_filename})
            string(APPEND
                _conflict_report
                "\n    ${_candidate}"
            )
        endforeach()
    endforeach()

    message(FATAL_ERROR
        "Conflicting runtime dependencies were found. This often means that "
        "UCRT and MSVCRT WinLibs directories were both supplied:"
        "${_conflict_report}")
endif()

set(_real_unresolved "")
foreach(_dependency IN LISTS _unresolved_dependencies)
    string(TOLOWER "${_dependency}" _dependency_lower)

    if(_dependency_lower MATCHES
       "^(api-ms-win-|ext-ms-win-)")
        continue()
    endif()

    list(APPEND
        _real_unresolved
        "${_dependency}"
    )
endforeach()

if(_real_unresolved)
    string(JOIN "\n  " _unresolved_report ${_real_unresolved})
    string(JOIN "\n  " _search_report ${_existing_search_directories})

    if(FAIL_ON_UNRESOLVED)
        message(FATAL_ERROR
            "Unresolved non-system runtime dependencies for:\n"
            "  ${ROOT_FILE}\n"
            "Unresolved:\n"
            "  ${_unresolved_report}\n"
            "Search directories:\n"
            "  ${_search_report}")
    else()
        message(WARNING
            "Unresolved non-system runtime dependencies:\n"
            "  ${_unresolved_report}")
    endif()
endif()

set(_copied_names "")

foreach(_dependency IN LISTS _resolved_dependencies)
    if(NOT EXISTS "${_dependency}")
        continue()
    endif()

    get_filename_component(
        _filename
        "${_dependency}"
        NAME
    )

    set(_destination
        "${DESTINATION_DIRECTORY}/${_filename}")

    cmake_path(
        NORMAL_PATH _dependency
        OUTPUT_VARIABLE _normalized_source
    )
    cmake_path(
        NORMAL_PATH _destination
        OUTPUT_VARIABLE _normalized_destination
    )

    string(TOLOWER "${_normalized_source}" _source_lower)
    string(TOLOWER "${_normalized_destination}" _destination_lower)

    if(_source_lower STREQUAL _destination_lower)
        continue()
    endif()

    execute_process(
        COMMAND
            "${CMAKE_COMMAND}"
            -E
            copy_if_different
            "${_dependency}"
            "${_destination}"
        RESULT_VARIABLE _copy_result
        ERROR_VARIABLE _copy_error
    )

    if(NOT _copy_result EQUAL 0)
        message(FATAL_ERROR
            "Failed to copy runtime dependency:\n"
            "  from: ${_dependency}\n"
            "  to:   ${_destination}\n"
            "Error: ${_copy_error}")
    endif()

    list(APPEND _copied_names "${_filename}")
endforeach()

list(REMOVE_DUPLICATES _copied_names)
list(SORT _copied_names)

if(_copied_names)
    string(JOIN ", " _copied_report ${_copied_names})
    message(STATUS
        "Copied runtime dependencies: ${_copied_report}")
else()
    message(STATUS
        "No external runtime dependencies needed copying for: ${ROOT_FILE}")
endif()
