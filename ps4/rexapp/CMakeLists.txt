# WWE All Stars Recomp on the PS4, on the PS4 SDK of iHaiDeeZ's Gears of War 2 / Vigilante 8 ports
# (rexglue-sdk-nx + MP3-PS4's platform layer + the V8 and GOW2 changes): the window, memory, audio, controller
# and GPU (the SDK's Xenos emulation on Vulkan, on the kit's RADV) come from that SDK. This is the app on top,
# built the way iHaiDeeZ/RB2-PS4 builds Dragon Ball Raging Blast 2.
#
# Configure (scripts/wwe-ps4-build-wsl.sh does it):
#   ps4_cmake -S ps4/rexapp -B <build> -G Ninja -DCMAKE_BUILD_TYPE=Release \
#     -DCMAKE_PROJECT_wweallstars_INCLUDE=$PS4_KIT/ps4-kit.cmake -DPS4_KIT_NETFS=OFF \
#     -DREXSDK_DIR=<the PS4 SDK> -DWWE_GENERATED=<generated/default for the PS4> -DREXGLUE_PLATFORM_PS4=ON \
#     -DREXGLUE_USE_VULKAN=ON [-DWWE_AUTO_STUBS=<stand-ins for hooks this build does not compile>]
cmake_minimum_required(VERSION 3.25)
project(wweallstars LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(NOT REXGLUE_PLATFORM_PS4)
    message(FATAL_ERROR "the PS4 build: -DREXGLUE_PLATFORM_PS4=ON, with ps4-kit's toolchain")
endif()
set(REXSDK_DIR "" CACHE PATH "The PS4 SDK source tree")
set(WWE_GENERATED "" CACHE PATH "The recompiled code (generated/default, with sources.cmake)")
set(WWE_AUTO_STUBS "" CACHE FILEPATH "Stand-ins for the game's own hook functions this build does not compile")
if(NOT EXISTS "${REXSDK_DIR}/include/rex/runtime.h")
    message(FATAL_ERROR "REXSDK_DIR is not the SDK: '${REXSDK_DIR}'")
endif()
if(NOT EXISTS "${WWE_GENERATED}/sources.cmake")
    message(FATAL_ERROR "no sources.cmake in WWE_GENERATED='${WWE_GENERATED}': run the code generation first")
endif()
add_subdirectory("${REXSDK_DIR}" rexglue-sdk)
include("${WWE_GENERATED}/sources.cmake")

add_library(wwe_guest OBJECT ${GENERATED_SOURCES})
target_link_libraries(wwe_guest PRIVATE rex::runtime)
rexglue_apply_target_settings(wwe_guest)
target_precompile_headers(wwe_guest PRIVATE "${WWE_GENERATED}/wweallstars_pch.h")
# No debug info, the guest's floating point unfused (the Jaguar has no FMA unit), no strict aliasing (guest memory is
# read through any type).
set(WWE_GUEST_OPT "-O2" CACHE STRING "Optimisation level of the recompiled game code (-O1 builds faster, -O2 runs faster)")
target_compile_options(wwe_guest PRIVATE ${WWE_GUEST_OPT} -g0 -ffp-contract=off -fno-strict-aliasing)

# The game's own fixes and cheats, the same files as the PC build (they read their settings from cvars.cpp).
get_filename_component(WWE_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
set(WWE_APP_SOURCES main.cpp stubs.cpp cvars.cpp "${WWE_ROOT}/src/cheats.cpp" "${WWE_ROOT}/src/game_bug_fixes.cpp"
    entrances.cpp "${WWE_ROOT}/src/faster_starts.cpp" "${WWE_ROOT}/src/unlock_everything.cpp")
if(WWE_AUTO_STUBS AND EXISTS "${WWE_AUTO_STUBS}")
    list(APPEND WWE_APP_SOURCES "${WWE_AUTO_STUBS}")
endif()
add_executable(wweallstars ${WWE_APP_SOURCES})
target_include_directories(wweallstars PRIVATE "${WWE_GENERATED}" "${CMAKE_CURRENT_SOURCE_DIR}/shim")
target_link_libraries(wweallstars PRIVATE wwe_guest rex::runtime)
target_compile_options(wweallstars PRIVATE -ffp-contract=off -fno-strict-aliasing)
set(WWE_VERSION "00.00" CACHE STRING "Version in the log")
target_compile_definitions(wweallstars PRIVATE WWE_PS4_VERSION="${WWE_VERSION}")

# The runtime, ReXApp and the PS4 entry point, with the Xenos GPU (Vulkan) linked whole; RADV and the kit's WSI; the eboot.
rexglue_configure_target(wweallstars GPU_PLUGINS xenos)
ps4_kit_link_mesa(wweallstars)
ps4_kit_app(wweallstars)
# The libc members the kit wraps have to be pulled in by name, or create-fself refuses the eboot.
target_link_options(wweallstars PRIVATE --undefined=getaddrinfo --undefined=malloc_usable_size --error-limit=0)
