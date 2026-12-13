include_guard(GLOBAL)

# Check all configurations, including LINK_ONLY, TARGET_OBJECTS and conditional
# branches. Inspect bare library names too, even if CMake has no such target.
function(snow_shot_assert_lite_build_contract root)
    set(_pending ${root})
    set(_visited)
    string(CONCAT _forbidden
        "ffmpeg|avcodec|avfilter|avformat|avutil|swresample|swscale|crashpad|crash_bridge|"
        "diagnostics|recording|webcam|updater|updates|mcp|microtex|latex_renderer|"
        "cloud_settings_sync|collage|image_split|snow_ocr_process|snow_shot_full_rust_ffi_bundle")
    while(_pending)
        list(POP_FRONT _pending _target)
        if(_target IN_LIST _visited)
            continue()
        endif()
        list(APPEND _visited "${_target}")
        if(_target STREQUAL "snow_shot_rust_ffi_bundle")
            get_target_property(_no_defaults ${_target} SNOW_RUST_NO_DEFAULT_FEATURES)
            get_target_property(_features ${_target} SNOW_RUST_FEATURES)
            if(NOT _no_defaults OR NOT "selected-text" IN_LIST _features OR
               NOT "language-detection" IN_LIST _features OR
               _features MATCHES "recording|webcam|diagnostics|default")
                message(FATAL_ERROR "Unexpected Lite Rust bundle features: ${_features}")
            endif()
        endif()
        foreach(_property IN ITEMS ALIASED_TARGET LINK_LIBRARIES INTERFACE_LINK_LIBRARIES
                INTERFACE_LINK_LIBRARIES_DIRECT MANUALLY_ADDED_DEPENDENCIES SOURCES INTERFACE_SOURCES)
            get_target_property(_items "${_target}" "${_property}")
            if(NOT _items)
                continue()
            endif()
            if(_property MATCHES "SOURCES$")
                string(REGEX MATCHALL "\\$<TARGET_OBJECTS:[^>]+>" _items "${_items}")
            endif()
            # A single colon separates generator arguments. Preserve :: in aliases.
            string(REGEX MATCHALL "[A-Za-z0-9_.+-]+(::[A-Za-z0-9_.+-]+)*" _names "${_items}")
            foreach(_name IN LISTS _names)
                string(TOLOWER "${_name}" _lower)
                if(_lower MATCHES "(^|[-_:.])(lib)?(${_forbidden})($|[-_:.])")
                    message(FATAL_ERROR "Forbidden Lite dependency ${_name} via ${_target} (${_property})")
                endif()
                if(TARGET "${_name}")
                    list(APPEND _pending "${_name}")
                endif()
            endforeach()
        endforeach()
    endwhile()
endfunction()
