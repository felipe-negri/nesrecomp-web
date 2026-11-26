cmake_minimum_required(VERSION 3.20)
project(NESRecompCycleGame C)
set(NESRECOMP_ROM "" CACHE FILEPATH "Existing game ROM (required)")
set(NESRECOMP_GAME_CONFIG "" CACHE FILEPATH "Existing game.toml (optional)")
set(NESRECOMP_CYCLE_SEEDS "" CACHE FILEPATH "Cycle seed file override (optional)")
set(NESRECOMP_CYCLE_CAPTURES "" CACHE FILEPATH "Cycle RAM capture file override (optional)")
set(NESRECOMP_HOST_COMPILER "" CACHE FILEPATH "Prebuilt host NESRecomp (optional)")
set(NESRECOMP_FDS_BIOS "" CACHE FILEPATH "FDS BIOS (optional; default game.toml [fds] bios)")
set(NESRECOMP_BOXART "" CACHE FILEPATH "Launcher box art, 24-bit .tga (optional)")
option(NESRECOMP_HEADLESS "Build without SDL window/audio support" OFF)
# NESRECOMP_RECOMP_UI=<recomp-ui checkout> adds the launcher and in-game menu;
# NESRECOMP_DEV_UI=ON the developer surface (runner/cyc/cyc.cmake).
include("${CMAKE_CURRENT_LIST_DIR}/../project.cmake")
set(options "")
if(NESRECOMP_HEADLESS)
    list(APPEND options HEADLESS)
endif()
if(NESRECOMP_BOXART)
    list(APPEND options BOXART "${NESRECOMP_BOXART}")
endif()
nesrecomp_add_cycle_game(nes_game ROM "${NESRECOMP_ROM}"
    GAME_CONFIG "${NESRECOMP_GAME_CONFIG}" SEED_FILE "${NESRECOMP_CYCLE_SEEDS}"
    CAPTURE_FILE "${NESRECOMP_CYCLE_CAPTURES}"
    RECOMPILER "${NESRECOMP_HOST_COMPILER}" BIOS "${NESRECOMP_FDS_BIOS}" ${options})
if(EMSCRIPTEN)
    # Web build (runner/web): one page, the ROM preloaded as /game.nes, saves in IndexedDB.
    # Only the frame wait sleeps; nothing called through a pointer may suspend.
    set(web "${CMAKE_CURRENT_LIST_DIR}/../../web")
    set_target_properties(nes_game PROPERTIES SUFFIX ".html")
    target_link_options(nes_game PRIVATE -sASYNCIFY -sASYNCIFY_IGNORE_INDIRECT -sALLOW_MEMORY_GROWTH
        -sINITIAL_MEMORY=64MB -sSTACK_SIZE=1MB -sEXIT_RUNTIME=0 -lidbfs.js -sFORCE_FILESYSTEM
        "--pre-js=${web}/pre.js" "--shell-file=${web}/shell.html"
        "--preload-file=${NESRECOMP_ROM}@/game.nes" "SHELL:-sENVIRONMENT=web")
    set_property(TARGET nes_game APPEND PROPERTY LINK_DEPENDS "${web}/pre.js;${web}/shell.html")
endif()
