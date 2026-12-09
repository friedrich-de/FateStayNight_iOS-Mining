# The app's native library, libfate.so: the layer between the app, the engine and the mining
# kit (app/Sources/Native/fate_engine.mm, as the Apple app has it), the mining kit (kit/src)
# with its Android host (kit/android), SQLite, and the JNI glue in this folder.
#
# The engine is a library of its own, libShioriKrkr.so, built beside the app into
# engine/Vendor/android/<abi> (KiriKit, with its own copy of the C++ library). Only the C
# interface of shiorikrkr.h crosses between the two.
cmake_minimum_required(VERSION 3.22.1)
project(fate LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

get_filename_component(REPO "${CMAKE_CURRENT_SOURCE_DIR}/../../../../.." ABSOLUTE)
set(KIT "${REPO}/kit")
set(NATIVE "${REPO}/app/Sources/Native")
set(ENGINE_LIBRARY "${REPO}/engine/Vendor/android/${ANDROID_ABI}/libShioriKrkr.so")
set(ENGINE_INCLUDE "${REPO}/engine/Vendor/KiriKit/Sources/CKiriKit/include")
if(NOT EXISTS "${ENGINE_LIBRARY}" OR NOT EXISTS "${ENGINE_INCLUDE}/shiorikrkr.h")
    message(FATAL_ERROR "The engine for ${ANDROID_ABI} is not built: ${ENGINE_LIBRARY} and "
        "${ENGINE_INCLUDE}/shiorikrkr.h are needed (engine/build.sh).")
endif()

# The engine, as the package carries it beside this library (AGP packages an imported library
# a target links).
add_library(shiorikrkr SHARED IMPORTED)
set_target_properties(shiorikrkr PROPERTIES
    IMPORTED_LOCATION "${ENGINE_LIBRARY}"
    INTERFACE_INCLUDE_DIRECTORIES "${ENGINE_INCLUDE}")

file(GLOB_RECURSE KIT_CPP CONFIGURE_DEPENDS "${KIT}/src/*.cpp")

# The layer is written once for both apps. It is Objective-C++ by its name only: here it is
# compiled as C++, and its few lines for Apple's system have their own version.
set(LAYER "${NATIVE}/fate_engine.mm")
set_source_files_properties("${LAYER}" PROPERTIES LANGUAGE CXX COMPILE_OPTIONS "-x;c++")

# The dictionaries of the mining kit (kit/src/dict) are SQLite files. Android has no SQLite
# for native code, so the app carries its own: the amalgamation as sqlite.org publishes it,
# fetched once for each build folder and checked against its hash. A copy in
# kit/third_party/sqlite (sqlite3.c and sqlite3.h) is taken instead when there is one.
set(SQLITE_VERSION 3540100)
set(SQLITE_SHA3 92281c86e2957f9b9305890f9ac04204caa7b677cc868dc326d942689df28e30)
set(SQLITE_DIR "${KIT}/third_party/sqlite")
if(NOT EXISTS "${SQLITE_DIR}/sqlite3.c")
    set(SQLITE_DIR "${CMAKE_CURRENT_BINARY_DIR}/sqlite-amalgamation-${SQLITE_VERSION}")
    if(NOT EXISTS "${SQLITE_DIR}/sqlite3.c")
        set(SQLITE_ZIP "${CMAKE_CURRENT_BINARY_DIR}/sqlite-amalgamation-${SQLITE_VERSION}.zip")
        file(DOWNLOAD "https://www.sqlite.org/2026/sqlite-amalgamation-${SQLITE_VERSION}.zip" "${SQLITE_ZIP}"
            EXPECTED_HASH SHA3_256=${SQLITE_SHA3} TLS_VERIFY ON STATUS SQLITE_FETCHED)
        list(GET SQLITE_FETCHED 0 SQLITE_FETCH_CODE)
        if(NOT SQLITE_FETCH_CODE EQUAL 0)
            message(FATAL_ERROR "SQLite could not be fetched from sqlite.org (${SQLITE_FETCHED}). "
                "Put sqlite3.c and sqlite3.h of version ${SQLITE_VERSION} into kit/third_party/sqlite to build without it.")
        endif()
        file(ARCHIVE_EXTRACT INPUT "${SQLITE_ZIP}" DESTINATION "${CMAKE_CURRENT_BINARY_DIR}")
    endif()
endif()
# One connection is used by one thread at a time, which SQLite's default guards; what the
# kit does not use is left out.
set_source_files_properties("${SQLITE_DIR}/sqlite3.c" PROPERTIES COMPILE_OPTIONS "-w" COMPILE_DEFINITIONS
    "SQLITE_DQS=0;SQLITE_DEFAULT_MEMSTATUS=0;SQLITE_OMIT_LOAD_EXTENSION;SQLITE_OMIT_DEPRECATED;SQLITE_OMIT_SHARED_CACHE;SQLITE_USE_ALLOCA;SQLITE_TEMP_STORE=2")

add_library(fate SHARED
    "${LAYER}"
    ${KIT_CPP}
    "${KIT}/android/android_kit_host.cpp"
    "${SQLITE_DIR}/sqlite3.c"
    jni_bridge.cpp
    jni_main.cpp)

target_include_directories(fate PRIVATE
    "${NATIVE}"
    "${KIT}/src"
    "${KIT}/third_party"
    "${SQLITE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}")

target_compile_options(fate PRIVATE
    -O2 -fvisibility=hidden -Wall -Wextra -Wno-unused-parameter -Wno-missing-field-initializers)

# zlib, for the zip files dictionaries come in, is Android's own.
target_link_libraries(fate PRIVATE shiorikrkr android log m z)
