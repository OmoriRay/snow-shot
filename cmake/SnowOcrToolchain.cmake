include_guard(GLOBAL)

function(snow_shot_stage_ocr_assets target)
    # Packaged installers ship the verified OCR payload (or, for the online
    # variant, its trusted manifest) next to the executable. Development
    # builds must stage the same payload explicitly, otherwise the managed
    # asset pipeline finds no manifest and rejects every OCR request with
    # "Text recognition components could not be prepared".
    if(WIN32 AND EXISTS "${SNOW_SHOT_OCR_ASSET_MANIFEST}")
        add_custom_command(TARGET ${target} POST_BUILD
            COMMAND "${CMAKE_COMMAND}"
                -D "SNOW_OCR_ASSET_MANIFEST=${SNOW_SHOT_OCR_ASSET_MANIFEST}"
                -D "SNOW_OCR_PLATFORM=${SNOW_WINDOWS_PLATFORM}"
                -D "SNOW_OCR_ARTIFACTS_DIR=${_snow_ocr_artifacts_directory}"
                -D "SNOW_OCR_DESTINATION=$<TARGET_FILE_DIR:${target}>/assets/ocr"
                -P "${CMAKE_CURRENT_SOURCE_DIR}/../cmake/StageSnowShotOcrAssets.cmake"
            COMMENT "Staging verified OCR assets for ${target}"
            VERBATIM
        )
    endif()
endfunction()

if(SNOW_SHOT_USE_PREBUILT_OCR_RUNTIME)
    if(NOT EXISTS "${SNOW_SHOT_OCR_ASSET_MANIFEST}")
        message(FATAL_ERROR "Lite requires the trusted OCR manifest: ${SNOW_SHOT_OCR_ASSET_MANIFEST}")
    endif()
    return()
endif()

set(_snow_ocr_toolchain_file
    "${CMAKE_CURRENT_LIST_DIR}/../snow-crates/crates/simd-paddle-ocr-rs/rust-toolchain.toml")
if(NOT EXISTS "${_snow_ocr_toolchain_file}")
    message(FATAL_ERROR "Initialize the OCR submodule with git submodule update --init --recursive")
endif()
file(STRINGS "${_snow_ocr_toolchain_file}" _snow_ocr_channel REGEX "^channel = ")
string(REGEX MATCH "nightly-[0-9]+-[0-9]+-[0-9]+" SNOW_SHOT_OCR_TOOLCHAIN "${_snow_ocr_channel}")
if(NOT SNOW_SHOT_OCR_TOOLCHAIN)
    message(FATAL_ERROR "The OCR submodule must pin a dated nightly Rust toolchain")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${_snow_ocr_toolchain_file}")

set(SNOW_SHOT_OCR_PROCESS_FEATURES)
set(SNOW_SHOT_OCR_PROCESS_ENVIRONMENT)
if(SNOW_APPS_BUILD_BENCHMARKS)
    list(APPEND SNOW_SHOT_OCR_PROCESS_FEATURES sizing-validation)
endif()
if(WIN32 OR (APPLE AND CMAKE_OSX_ARCHITECTURES STREQUAL "arm64"))
    list(APPEND SNOW_SHOT_OCR_PROCESS_FEATURES gpu)
endif()

if(WIN32 OR APPLE)
    list(APPEND SNOW_SHOT_OCR_PROCESS_FEATURES crash-diagnostics)
    list(APPEND SNOW_SHOT_OCR_PROCESS_ENVIRONMENT
        "SNOW_CRASHPAD_LINK_FILE=${CMAKE_CURRENT_BINARY_DIR}/generated/snow-ocr-crash-$<CONFIG>.rsp"
        "CARGO_PROFILE_RELEASE_DEBUG=2" "CARGO_PROFILE_RELEASE_FAST_DEBUG=2")
endif()
if(APPLE)
    list(APPEND SNOW_SHOT_OCR_PROCESS_ENVIRONMENT
        "CARGO_PROFILE_RELEASE_SPLIT_DEBUGINFO=packed"
        "CARGO_PROFILE_RELEASE_FAST_SPLIT_DEBUGINFO=packed")
endif()
snow_add_rust_executable(snow_ocr_process
    PACKAGE snow-ocr-process
    MANIFEST_DIR "${SNOW_SHOT_CAPTURE_CRATES_DIR}"
    OUTPUT_NAME snow-ocr-process
    PERFORMANCE_PROFILE
    REPRODUCIBLE
    TOOLCHAIN "${SNOW_SHOT_OCR_TOOLCHAIN}"
    FEATURES ${SNOW_SHOT_OCR_PROCESS_FEATURES}
    ENVIRONMENT ${SNOW_SHOT_OCR_PROCESS_ENVIRONMENT}
)

if(WIN32 OR APPLE)
    add_dependencies(snow_ocr_process_build snow_ocr_diagnostics_bridge)
endif()
