# Editable feature catalogs are merged only in the build tree.
set(QT_I18N_SOURCE_LANGUAGE en_US)
include("${CMAKE_CURRENT_LIST_DIR}/SnowShotTranslationRelease.cmake")
set(_snow_shot_catalog_dir "${CMAKE_CURRENT_SOURCE_DIR}/i18n")
set(_snow_shot_catalog_tool "${CMAKE_CURRENT_SOURCE_DIR}/scripts/translation_catalogs.py")
set(_snow_shot_merged_dir "${CMAKE_CURRENT_BINARY_DIR}/i18n/merged")
set(_snow_shot_update_dir "${CMAKE_CURRENT_BINARY_DIR}/i18n/update")
file(GLOB_RECURSE TS_FILES CONFIGURE_DEPENDS "${_snow_shot_catalog_dir}/*.ts")
list(SORT TS_FILES)
set(_snow_shot_merged_ts)
set(_snow_shot_update_ts)
foreach(_locale IN ITEMS en_US zh_CN zh_TW ru)
    list(APPEND _snow_shot_merged_ts "${_snow_shot_merged_dir}/snow_shot_${_locale}.ts")
    list(APPEND _snow_shot_update_ts "${_snow_shot_update_dir}/snow_shot_${_locale}.ts")
endforeach()

# Qt reads the TS language during configuration when merging its own catalogs.
# Seed real catalogs rather than allowing Qt to create empty generated inputs.
execute_process(
    COMMAND "${Python3_EXECUTABLE}" "${_snow_shot_catalog_tool}" merge
        --catalog-dir "${_snow_shot_catalog_dir}" --output-dir "${_snow_shot_merged_dir}"
    COMMAND_ERROR_IS_FATAL ANY
)
add_custom_command(
    OUTPUT ${_snow_shot_merged_ts}
    COMMAND "${Python3_EXECUTABLE}" "${_snow_shot_catalog_tool}" merge
        --catalog-dir "${_snow_shot_catalog_dir}" --output-dir "${_snow_shot_merged_dir}"
    DEPENDS ${TS_FILES} "${_snow_shot_catalog_dir}/modules.json" "${_snow_shot_catalog_tool}"
    COMMENT "Merging Snow Shot feature translation catalogs"
    VERBATIM
)
snow_shot_release_translation_catalogs(snow_shot_release_translations
    "${_snow_shot_merged_dir}" "${CMAKE_CURRENT_BINARY_DIR}" _snow_shot_qm_files)

function(snow_shot_add_translations target)
    qt_add_resources(${target} "${target}_translations"
        PREFIX "/i18n"
        BASE "${CMAKE_CURRENT_BINARY_DIR}"
        FILES ${_snow_shot_qm_files}
    )
    add_dependencies(${target} snow_shot_release_translations)

    # Test targets consume the complete catalogs but must never extract their
    # partial source lists back into application translations.
    if(NOT target STREQUAL "snow_shot_lite")
        return()
    endif()

    add_custom_target(snow_shot_prepare_translation_update
        COMMAND "${Python3_EXECUTABLE}" "${_snow_shot_catalog_tool}" merge
            --catalog-dir "${_snow_shot_catalog_dir}" --output-dir "${_snow_shot_update_dir}"
        VERBATIM
    )
    # Extract from all remaining application sources, including platform-specific files.
    file(GLOB_RECURSE _app_sources "src/*.cpp" "src/*.h" "src/*.mm" "include/*.h")
    add_library(snow_shot_catalog_sources OBJECT EXCLUDE_FROM_ALL ${_app_sources})
    set_target_properties(snow_shot_catalog_sources PROPERTIES
        AUTOMOC OFF AUTOUIC OFF AUTORCC OFF)
    target_include_directories(snow_shot_catalog_sources PRIVATE include src)
    set(_translation_targets snow_draw_engine_qt_canvas snow_shot_catalog_sources)
    qt_add_lupdate(
        SOURCE_TARGETS ${_translation_targets}
        TS_FILES ${_snow_shot_update_ts}
        LUPDATE_TARGET snow_shot_update_translations
        OPTIONS -no-obsolete -locations none
    )
    add_dependencies(snow_shot_update_translations snow_shot_prepare_translation_update)
    add_custom_command(TARGET snow_shot_update_translations POST_BUILD
        COMMAND "${Python3_EXECUTABLE}" "${_snow_shot_catalog_tool}" split
            --catalog-dir "${_snow_shot_catalog_dir}" --input-dir "${_snow_shot_update_dir}"
        COMMENT "Updating Snow Shot feature translation catalogs"
        VERBATIM
    )
endfunction()
