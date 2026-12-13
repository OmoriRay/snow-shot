include(SnowShotLiteBuildContract)

# The whole application subdirectory uses this edition, including shared storage
# and translation sources. Full and Mini are built in other build trees.
add_library(snow_shot_edition_lite INTERFACE)
target_compile_definitions(snow_shot_edition_lite INTERFACE
    SNOW_SHOT_EDITION_LITE=1
    SNOW_SHOT_EDITION_MINI=0
    SNOW_SHOT_ENABLE_QR_RECOGNITION=1
    SNOW_SHOT_ENABLE_TEXT_TRANSLATION=1
    SNOW_SHOT_ENABLE_API_CONFIGURATION=1
    SNOW_SHOT_ENABLE_RECORDING=0
    SNOW_SHOT_ENABLE_HISTORY=0
    SNOW_SHOT_ENABLE_UPDATER=0
    SNOW_SHOT_ENABLE_CRASHPAD=0
    SNOW_SHOT_ENABLE_ACCOUNT=0
    SNOW_SHOT_ENABLE_MCP=0
    SNOW_SHOT_ENABLE_TABLE_RECOGNITION=0
    SNOW_SHOT_ENABLE_LATEX_RECOGNITION=0
    SNOW_SHOT_ENABLE_DOCUMENT_RECOGNITION=0
    SNOW_SHOT_ENABLE_IMAGE_CONVERSION=0
    SNOW_SHOT_ENABLE_EXTENDED_FEATURES=0)

function(snow_shot_add_lite)
    add_library(snow_shot_logging STATIC
        include/snow_shot/diagnostics/diagnostics.h
        src/diagnostics/diagnostics.cpp
        src/diagnostics/windowsevents.cpp
        src/diagnostics/windowssession.cpp)
    target_include_directories(snow_shot_logging PUBLIC include)
    target_link_libraries(snow_shot_logging PUBLIC Qt6::Core PRIVATE MINIZIP::minizip-ng wevtapi)
    # Qt message context embeds absolute __FILE__ paths in MSVC builds.
    target_compile_definitions(snow_shot_logging PUBLIC "$<$<NOT:$<CONFIG:Release>>:QT_MESSAGELOGCONTEXT>")

    target_link_libraries(snow_shot_airdrop PRIVATE snow_shot_image_codec)
    target_link_libraries(snow_shot_print PRIVATE snow_shot_image_codec)
    target_compile_definitions(snow_shot_print PRIVATE "$<$<CONFIG:Release>:WINRT_NO_SOURCE_LOCATION>")

    list(FILTER PROJECT_SOURCES EXCLUDE REGEX
        "/(recording|mcp|globalcanvas|imageediting)/|/(historybatchexport|imageediting|screenrecording|imagecompressionwindow|globalcanvascontroller|screenshottable)[^/]*[.]")
    set(SNOW_SHOT_PRODUCT_NAME "Snow Shot Lite")
    set(SNOW_SHOT_EXECUTABLE_NAME snow_shot_lite)
    configure_file(resources/windows-app-resource.rc.in
        "${CMAKE_CURRENT_BINARY_DIR}/generated/windows-lite-app-resource.rc" @ONLY)

    # The OpenCV overlay always builds with /MT. Keep its allocations and
    # protobuf runtime separate from the shared Qt kit's /MD runtime.
    add_library(snow_shot_qr_backend SHARED src/presentation/ocr/qrdecoder.cpp)
    set_target_properties(snow_shot_qr_backend PROPERTIES
        AUTOMOC OFF AUTOUIC OFF AUTORCC OFF
        MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
    target_link_libraries(snow_shot_qr_backend PRIVATE opencv_wechat_qrcode opencv_objdetect)

    qt_add_executable(snow_shot_lite MANUAL_FINALIZATION
        "${CMAKE_CURRENT_BINARY_DIR}/generated/windows-lite-app-resource.rc"
        "${SNOW_SHOT_ICON_SOURCE}"
        ${PROJECT_SOURCES}
        src/platform/windows/captureexclusioncomposition.cpp
        src/presentation/components/screenshottranslationsettingsdialog.cpp
        src/presentation/services/screenshotpinnedimagerecord.cpp
        src/presentation/services/screenshotpinnedrecognition.cpp
        src/presentation/pinned/screenshotpinnedaccessibility.cpp
        src/presentation/pinned/screenshotpinnedtextannotation.cpp
        src/presentation/pinned/screenshotquicktextannotationtoolbar.cpp
        include/snow_shot/presentation/screenshotquicktextannotationtoolbar.h
        src/platform/windows/displayrecoverywindow.cpp
        src/presentation/services/screenshotclipboardcontent.cpp
        src/presentation/services/screenshotclipboarddibdecoder_avx2.cpp
        src/presentation/services/pinnedcolorswatch.cpp
        src/platform/windows/monitorgeometry.cpp
        src/presentation/services/historypinplacement.cpp
        src/presentation/services/screenshotselectionpin.cpp
        src/presentation/core/screenshotgeometry.cpp
        src/presentation/overlay/screenshotselectionshadowrenderer.cpp
        src/presentation/services/screenshotclipboardplacement.cpp
        src/presentation/services/screenshotclipboardappearance.cpp
        include/snow_shot/presentation/screenshotoriginalimagepreviewwindow.h
        src/presentation/ocr/screenshotoriginalimagepreviewwindow.cpp
        src/presentation/overlay/screenshotimagerendering.cpp
        src/presentation/pinned/screenshotpinneddecorationrenderer.cpp
        include/snow_shot/presentation/livewindowsource.h
        src/presentation/pinned/livewindowsource.cpp
        src/platform/windows/livewindownative.cpp
        src/platform/windows/livewindowinputrouting.h
        src/platform/windows/livewindowpresentation.cpp
        src/presentation/pinned/screenshottextannotation.cpp
        src/presentation/pinned/screenshottextannotationrenderer.cpp
        src/presentation/ocr/screenshottextannotationgeometry.cpp
    )
    set_target_properties(snow_shot_lite PROPERTIES WIN32_EXECUTABLE TRUE)
    target_include_directories(snow_shot_lite PRIVATE include src src/image
        "${SNOW_SHOT_CAPTURE_CRATES_DIR}/crates/snow-capture-c/include"
        "${SNOW_SHOT_CAPTURE_CRATES_DIR}/crates/snow-ui-selector-c/include"
        "${SNOW_SHOT_CAPTURE_CRATES_DIR}/crates/snow-visual-region-detector-c/include"
        "${SNOW_SHOT_CAPTURE_CRATES_DIR}/crates/snow-stitch-images-c/include")
    target_compile_definitions(snow_shot_lite PRIVATE
        SNOW_DIAGNOSTICS_VERSION="${SNOW_SHOT_VERSION}"
        SNOW_DIAGNOSTICS_REVISION="${SNOW_DIAGNOSTICS_REVISION}"
        SNOW_DIAGNOSTICS_BUILD="$<CONFIG>"
        SNOW_SHOT_API_BASE_URL="${SNOW_SHOT_API_BASE_URL}"
        SNOW_SHOT_FREE_TRANSLATION_API_BASE_URL="${SNOW_SHOT_FREE_TRANSLATION_API_BASE_URL}")
    target_link_libraries(snow_shot_lite PRIVATE
        snow_shot_settings snow_shot_system_notification_controller snow_shot_global_mouse
        snow_shot_export_naming snow_shot_export_scheduling snow_shot_animation_playback
        snow_shot_memory_optimization snow_shot_logging snow_shot_print snow_shot_airdrop
        snow_shot_cloud_upload snow_shot_clipboard_files Qt6::Concurrent uxtheme
        snow_shot_translation snow_shot_storage snow_shot_image_codec
        snow_shot_crosshair_cursor snow_shot_canvas_status_readout
        snow_draw_engine_qt_canvas snow_capture_c snow_ui_selector_c
        snow_visual_region_detector_c snow_stitch_images_c
        adqt_icon_core ant_design_icons_qt ant_design_qt
        snow_shot_qr_backend MINIZIP::minizip-ng
        Qt6::Widgets Qt6::GuiPrivate Qt6::Svg Qt6::Network
        advapi32 bcrypt comctl32 d3d11 dwmapi dxgi dxguid gdi32 ole32 oleacc oleaut32
        psapi runtimeobject shell32 user32 userenv uuid winmm windowsapp ws2_32 wtsapi32)
    qt_add_resources(snow_shot_lite "snow_shot_app_assets"
    PREFIX "/snow-shot/app-icons"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/resources"
    FILES
        "${CMAKE_CURRENT_SOURCE_DIR}/resources/snow-shot-tray-default.png"
        "${CMAKE_CURRENT_SOURCE_DIR}/resources/snow-shot-tray-light.png"
        "${CMAKE_CURRENT_SOURCE_DIR}/resources/snow-shot-tray-dark.png"
        "${CMAKE_CURRENT_SOURCE_DIR}/resources/snow-shot-tray-snow-default.png"
        "${CMAKE_CURRENT_SOURCE_DIR}/resources/snow-shot-tray-snow-light.png"
        "${CMAKE_CURRENT_SOURCE_DIR}/resources/snow-shot-tray-snow-dark.png"
)
    snow_shot_add_translations(snow_shot_lite)
    add_custom_command(TARGET snow_shot_lite POST_BUILD
        COMMAND "${CMAKE_COMMAND}" -E make_directory "$<TARGET_FILE_DIR:snow_shot_lite>/audios"
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different
            "${SNOW_SHOT_CAMERA_SHUTTER_AUDIO_SOURCE}"
            "$<TARGET_FILE_DIR:snow_shot_lite>/audios/camera_shutter.mp3"
        VERBATIM)
    snow_shot_stage_qr_models(snow_shot_lite)
    snow_shot_stage_ocr_assets(snow_shot_lite)
    if(NOT SNOW_SHOT_IMAGE_CODEC_BACKEND_STATIC)
        _snow_shot_stage_image_runtime(snow_shot_lite)
    endif()
    qt_finalize_executable(snow_shot_lite)
    add_executable(snow_shot_lite_settings_tests EXCLUDE_FROM_ALL
        tests/lite_settings_tests.cpp
        src/platform/windows/monitorgeometry.cpp
        src/presentation/core/screenshotgeometry.cpp
        src/presentation/core/screenshotintelligentselectionmodel.cpp
        src/presentation/core/screenshotinteractionstate.cpp
        src/presentation/overlay/screenshotoverlayinputhandler.cpp
        src/presentation/overlay/screenshotoverlayshortcutcontroller.cpp
        src/presentation/selection/screenshotselectiongeometry.cpp
        src/presentation/selection/screenshotselectionmodel.cpp
        src/presentation/selection/screenshotselectionparams.cpp)
    target_link_libraries(snow_shot_lite_settings_tests PRIVATE
        snow_draw_engine_qt_canvas snow_shot_image_codec snow_shot_window_shortcuts ant_design_qt
        snow_shot_settings_search snow_shot_storage snow_shot_logging Qt6::Widgets ws2_32 ntdll)
    cmake_language(DEFER CALL snow_shot_assert_lite_build_contract snow_shot_lite)
endfunction()
