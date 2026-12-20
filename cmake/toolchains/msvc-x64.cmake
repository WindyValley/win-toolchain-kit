include("${CMAKE_CURRENT_LIST_DIR}/ToolchainCommon.cmake")
tc_configure_ninja()

include("${CMAKE_CURRENT_LIST_DIR}/ImportVisualStudioEnvironment.cmake")

set(CMAKE_C_COMPILER "${TC_VS_CL}" CACHE FILEPATH "MSVC C compiler" FORCE)
set(CMAKE_CXX_COMPILER "${TC_VS_CL}" CACHE FILEPATH "MSVC C++ compiler" FORCE)
set(CMAKE_LINKER "${TC_VS_LINK}" CACHE FILEPATH "MSVC linker" FORCE)
set(CMAKE_AR "${TC_VS_LIB}" CACHE FILEPATH "MSVC librarian" FORCE)
set(CMAKE_RC_COMPILER "${TC_VS_RC}" CACHE FILEPATH "Windows resource compiler" FORCE)
set(CMAKE_MT "${TC_VS_MT}" CACHE FILEPATH "Windows manifest tool" FORCE)

