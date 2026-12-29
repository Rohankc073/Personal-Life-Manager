cmake_minimum_required(VERSION 3.18.1)
project(akshar_stt C CXX)

set(PLM_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../../../../..")
set(AKSHAR_SRC_DIR "${PLM_ROOT}/native/akshar_stt")

# Map Android ABI names to Cactus release folder names.
if (ANDROID_ABI STREQUAL "arm64-v8a")
    set(CACTUS_TARGET "android-arm64")
elseif (ANDROID_ABI STREQUAL "armeabi-v7a")
    set(CACTUS_TARGET "android-armv7")
elseif (ANDROID_ABI STREQUAL "riscv64")
    set(CACTUS_TARGET "android-riscv64")
else()
    set(CACTUS_TARGET "android-${ANDROID_ABI}")
endif()

set(LIBCACTUS_PATH "${PLM_ROOT}/third_party/cactus/${CACTUS_TARGET}/libcactus.a")

add_library(akshar_stt SHARED
    "${AKSHAR_SRC_DIR}/akshar_stt.c"
)

target_include_directories(akshar_stt PRIVATE "${AKSHAR_SRC_DIR}")

if (EXISTS "${LIBCACTUS_PATH}")
    message(STATUS "Linking AksharSTT with ${LIBCACTUS_PATH}")
    add_library(cactus STATIC IMPORTED)
    set_target_properties(cactus PROPERTIES IMPORTED_LOCATION "${LIBCACTUS_PATH}")

    target_compile_definitions(akshar_stt PRIVATE AKSHAR_HAS_CACTUS=1)
    # Link with the C++ driver and static libc++ because libcactus.a is C++.
    set_target_properties(akshar_stt PROPERTIES LINKER_LANGUAGE CXX)
    # Keep libcactus symbols private to libakshar_stt.so so they cannot collide
    # with llama.cpp, whisper.cpp, sherpa_onnx, or SQLCipher.
    target_link_options(akshar_stt PRIVATE
        "-Wl,--exclude-libs,ALL"
        "-Wl,-z,max-page-size=16384"
    )
    target_link_libraries(akshar_stt
        cactus
        m
        dl
        log
    )
else()
    message(WARNING "libcactus.a not found at ${LIBCACTUS_PATH}; building stub libakshar_stt.so for ${ANDROID_ABI}")
    target_link_options(akshar_stt PRIVATE "-Wl,-z,max-page-size=16384")
endif()
