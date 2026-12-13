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

if(NOT EXISTS "${SNOW_SHOT_OCR_ASSET_MANIFEST}")
    message(FATAL_ERROR "Lite requires the trusted OCR manifest: ${SNOW_SHOT_OCR_ASSET_MANIFEST}")
endif()
