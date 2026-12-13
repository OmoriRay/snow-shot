cmake_minimum_required(VERSION 3.30)

project(snow_shot VERSION ${SNOW_SHOT_VERSION_NUMERIC} LANGUAGES CXX)

add_compile_definitions(SNOW_SHOT_CONFIGURED_STORE_BUILD=${_SNOW_SHOT_CONFIGURED_STORE_BUILD}
    "SNOW_SHOT_PRIVACY_POLICY_URL=\"${SNOW_SHOT_PRIVACY_POLICY_URL}\"")

set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../cmake")
include(RustStaticLibrary)
snow_configure_windows_architecture()
snow_detect_rust_target(SNOW_SHOT_RUST_TARGET)

if(WIN32)
    if(SNOW_WINDOWS_ARCHITECTURE STREQUAL "arm64")
        set(_snow_ocr_manifest_default
            "${CMAKE_CURRENT_SOURCE_DIR}/packaging/snow-shot-ocr-asset-manifest-arm64.json")
    else()
        set(_snow_ocr_manifest_default
            "${CMAKE_CURRENT_SOURCE_DIR}/packaging/snow-shot-ocr-asset-manifest.json")
    endif()
    set(SNOW_SHOT_OCR_ASSET_MANIFEST "${_snow_ocr_manifest_default}" CACHE FILEPATH
        "Verified OCR asset manifest for the selected Windows architecture.")
    set(_snow_ocr_artifacts_directory "${CMAKE_CURRENT_SOURCE_DIR}/../artifacts")
    if(SNOW_WINDOWS_ARCHITECTURE STREQUAL "arm64")
        string(APPEND _snow_ocr_artifacts_directory "/windows-arm64")
    endif()
    if(EXISTS "${SNOW_SHOT_OCR_ASSET_MANIFEST}")
        file(READ "${SNOW_SHOT_OCR_ASSET_MANIFEST}" _snow_ocr_manifest)
        string(JSON _snow_ocr_manifest_platform GET "${_snow_ocr_manifest}" runtime platform)
        if(NOT _snow_ocr_manifest_platform STREQUAL SNOW_WINDOWS_PLATFORM)
            message(FATAL_ERROR
                "OCR asset manifest platform ${_snow_ocr_manifest_platform} disagrees with ${SNOW_WINDOWS_PLATFORM}")
        endif()
    else()
        message(WARNING
            "Verified ${SNOW_WINDOWS_PLATFORM} OCR assets are not prepared. Build the release OCR runtime, "
            "generate its audited asset manifest, then configure SNOW_SHOT_OCR_ASSET_MANIFEST to stage managed OCR assets.")
    endif()
endif()

set(CMAKE_AUTOUIC OFF)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_INSTALL_DEFAULT_COMPONENT_NAME SnowShot)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_OBJCXX_STANDARD 20)
set(CMAKE_OBJCXX_STANDARD_REQUIRED ON)
set(CMAKE_OBJCXX_EXTENSIONS OFF)

if(WIN32)
    add_compile_definitions(NOMINMAX)
endif()

if(APPLE)
    set(SNOW_SELECTED_FILES_SOURCES ${CMAKE_CURRENT_SOURCE_DIR}/src/platform/macos/selectedfiles.mm)
    set(SNOW_SELECTED_FILES_LIBRARIES "-framework AppKit" "-framework ApplicationServices")
else()
    set(SNOW_SELECTED_FILES_SOURCES ${CMAKE_CURRENT_SOURCE_DIR}/src/platform/windows/selectedfiles.cpp)
endif()

set(SNOW_PINNED_PLATFORM_SOURCES)
if(NOT APPLE)
    list(APPEND SNOW_PINNED_PLATFORM_SOURCES
        ${CMAKE_CURRENT_SOURCE_DIR}/src/presentation/pinned/pinnedwindowplatform.cpp)
endif()
if(WIN32)
    list(APPEND SNOW_PINNED_PLATFORM_SOURCES
        ${CMAKE_CURRENT_SOURCE_DIR}/src/platform/windows/pinnedwindowevents.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/src/platform/windows/pinnedwindownative.cpp)
endif()

set(SNOW_PINNED_STACKING_SOURCES
    ${CMAKE_CURRENT_SOURCE_DIR}/src/presentation/pinned/pinnedwindowstackingcoordinator.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/presentation/pinned/pinnedwindowstackingplatform.cpp)
if(APPLE)
    list(APPEND SNOW_PINNED_STACKING_SOURCES
        ${CMAKE_CURRENT_SOURCE_DIR}/src/platform/macos/pinnedwindowstackingplatform.mm)
endif()

option(SNOW_SHOT_ENABLE_STRICT_COMPILE "Enable strict compiler warnings and treat warnings as errors." ON)
option(SNOW_SHOT_BUILD_TESTS "Build Snow Shot test executables." OFF)
option(SNOW_SHOT_BUILD_BENCHMARKS "Build opt-in native Snow Shot benchmarks." OFF)
option(SNOW_SHOT_SCROLLING_PERF_DETAIL "Compile detailed scrolling C++ and Rust timings." OFF)
option(SNOW_SHOT_RELEASE_STATIC "Prefer static Snow Shot release linkage." OFF)
option(SNOW_SHOT_QT_STATIC "Link Snow Shot against a static Qt build." OFF)
set(SNOW_SHOT_WEBSITE_URL "https://snowshot.top" CACHE STRING "Public Snow Shot website URL.")
set(SNOW_SHOT_PROJECT_URL "https://github.com/mg-chao/snow-shot" CACHE STRING
    "Public Snow Shot source repository URL.")
set(SNOW_SHOT_QQ_GROUP_4_URL "https://qm.qq.com/q/GfZvSHi6E" CACHE STRING
    "QQ group 4 join URL.")
unset(SNOW_SHOT_CAMERA_SHUTTER_AUDIO_SOURCE CACHE)
set(
    SNOW_SHOT_CAMERA_SHUTTER_AUDIO_SOURCE
    "${CMAKE_CURRENT_SOURCE_DIR}/resources/audios/camera_shutter.mp3"
)
option(
    SNOW_SHOT_ENABLE_AGGRESSIVE_RELEASE_OPTIMIZATION
    "Enable aggressive compiler and linker optimizations for Release."
    ON
)

include("${CMAKE_CURRENT_SOURCE_DIR}/../cmake/ProjectWarnings.cmake")
if(SNOW_SHOT_ENABLE_STRICT_COMPILE)
    snow_enable_strict_warnings()
endif()
snow_enable_clang_tidy()

include(SnowShotLite)
link_libraries(snow_shot_edition_lite)

include("${CMAKE_CURRENT_SOURCE_DIR}/../cmake/SnowQt.cmake")
snow_find_qt(COMPONENTS Widgets LinguistTools Svg Network)

add_library(snow_shot_runtime_activity STATIC
    include/snow_shot/runtime/runtimeactivitytracker.h
    src/runtime/runtimeactivitytracker.cpp)
target_include_directories(snow_shot_runtime_activity PUBLIC include)
set_target_properties(snow_shot_runtime_activity PROPERTIES AUTOMOC OFF)

add_library(snow_shot_distribution STATIC
    include/snow_shot/app/distribution.h
    src/app/distribution.cpp)
target_include_directories(snow_shot_distribution PUBLIC include)
target_link_libraries(snow_shot_distribution PUBLIC Qt6::Core)
# Every Snow Shot target follows the same channel policy. Keep native SDK headers out of
# the shared policy header so their macros cannot change unrelated callers' C++ tokens.
link_libraries(snow_shot_distribution snow_shot_runtime_activity)

add_library(snow_shot_canvas_status_readout STATIC
    include/snow_shot/presentation/canvasstatusreadout.h
    src/presentation/components/canvasstatusreadout.cpp)
target_include_directories(snow_shot_canvas_status_readout PUBLIC include)
target_link_libraries(snow_shot_canvas_status_readout PUBLIC Qt6::Widgets)

if(APPLE)
    add_library(snow_shot_macos_clipboard STATIC src/platform/macos/imageclipboard.mm)
    target_link_libraries(snow_shot_macos_clipboard PUBLIC Qt6::Gui
        PRIVATE "-framework AppKit" "-framework CoreGraphics" "-framework ImageIO")
    add_library(snow_shot_macos_cursor STATIC
        src/platform/macos/windowcursorcoordinator.cpp
        src/platform/macos/windowcursorcoordinator.mm)
    target_link_libraries(snow_shot_macos_cursor PUBLIC Qt6::Widgets PRIVATE "-framework AppKit")

    # Window adapters own their shared cursor dependency. Link this target instead
    # of compiling adapter sources in each executable.
    add_library(snow_shot_macos_window_platform STATIC
        src/platform/macos/screenshotnative.mm
        src/platform/macos/pinnedwindowplatform.mm
        src/presentation/pinned/pinnedwindowplatform.cpp)
    target_include_directories(snow_shot_macos_window_platform PRIVATE include)
    target_link_libraries(snow_shot_macos_window_platform PUBLIC Qt6::Widgets
        PRIVATE Qt6::GuiPrivate adqt::native_window snow_shot_macos_cursor "-framework AppKit" "-framework ApplicationServices"
        "-framework QuartzCore" "-framework IOSurface")
endif()

function(snow_shot_link_macos_window_platform target)
    if(APPLE)
        target_link_libraries(${target} PRIVATE snow_shot_macos_window_platform)
    endif()
endfunction()
include(SnowTestCliGuard)
include(SnowQtOffscreenTest)

set(_snow_shot_static_qt_plugins
    # The full-color application icon embeds SVG images. QtSvg renders the
    # outer document, but QImageReader needs this plugin for those images.
    Qt6::QSvgPlugin
    # The --update-probe startup path switches QT_QPA_PLATFORM to "offscreen"
    # before constructing QApplication. Static Qt registers platform plugins
    # at link time, so the release binary must import it here or the packaged
    # startup probe blocks forever on the missing-plugin dialog.
    Qt6::QOffscreenIntegrationPlugin
)
if(WIN32)
    list(APPEND _snow_shot_static_qt_plugins
        Qt6::QWindowsIntegrationPlugin
        Qt6::QSchannelBackendPlugin)
elseif(APPLE)
    list(APPEND _snow_shot_static_qt_plugins
        Qt6::QCocoaIntegrationPlugin
        Qt6::QMacStylePlugin
        Qt6::QSecureTransportBackendPlugin)
endif()

if(SNOW_SHOT_QT_STATIC)
    if(NOT QT_FEATURE_static)
        message(FATAL_ERROR
            "SNOW_SHOT_QT_STATIC requires a static Qt ${SNOW_QT_VERSION} kit. "
            "Set SNOW_QT_STATIC_DIR or Qt6_DIR to its lib/cmake/Qt6 directory.")
    endif()
    foreach(_snow_shot_static_qt_plugin IN LISTS _snow_shot_static_qt_plugins)
        if(NOT TARGET ${_snow_shot_static_qt_plugin})
            message(FATAL_ERROR
                "The static Qt kit does not provide ${_snow_shot_static_qt_plugin}.")
        endif()
    endforeach()
    unset(_snow_shot_static_qt_plugin)

    if(SNOW_SHOT_RELEASE_STATIC)
        get_target_property(_snow_shot_qt_core_private_features
            Qt6::Core QT_ENABLED_PRIVATE_FEATURES)
        get_target_property(_snow_shot_qt_gui_private_features
            Qt6::Gui QT_ENABLED_PRIVATE_FEATURES)
        if(NOT "system_zlib" IN_LIST _snow_shot_qt_core_private_features OR
           NOT "system_png" IN_LIST _snow_shot_qt_gui_private_features)
            message(FATAL_ERROR
                "The production static build requires Qt to use the same system "
                "zlib and libpng packages as Snow Image. Rebuild Qt with "
                "the platform build-static-qt script; bundled Qt codecs cannot be linked "
                "safely into the unified executable.")
        endif()
        unset(_snow_shot_qt_core_private_features)
        unset(_snow_shot_qt_gui_private_features)
    endif()
endif()

if(NOT DEFINED SNOW_SHOT_API_BASE_URL OR SNOW_SHOT_API_BASE_URL STREQUAL "")
    if(CMAKE_CONFIGURATION_TYPES)
        set(SNOW_SHOT_API_BASE_URL "https://snowshot.top" CACHE STRING
            "Snow Shot API base URL." FORCE)
    elseif(CMAKE_BUILD_TYPE STREQUAL "Debug")
        set(SNOW_SHOT_API_BASE_URL "https://test.snowshot.top" CACHE STRING
            "Snow Shot API base URL." FORCE)
    else()
        set(SNOW_SHOT_API_BASE_URL "https://snowshot.top" CACHE STRING
            "Snow Shot API base URL." FORCE)
    endif()
endif()
snow_find_qt_private(Gui)
set(SNOW_SHOT_DRAW_ENGINE_QT_DIR
    "${SNOW_DRAW_ENGINE_SOURCE_DIR}"
    CACHE PATH
    "Path to the snow_draw_engine_qt project."
)
set(SNOW_SHOT_CAPTURE_CRATES_DIR
    "${SNOW_CAPTURE_CRATES_DIR}"
    CACHE PATH
    "Path to the snow-crates workspace."
)

set(SNOW_DRAW_ENGINE_QT_BUILD_DEMO OFF CACHE BOOL "Build Snow Draw Engine Qt demo." FORCE)
if(NOT SNOW_SHOT_BUILD_TESTS)
    # Keep the production configuration free of test targets from the nested
    # draw engine project, including values left in an existing build cache.
    set(
        SNOW_DRAW_ENGINE_QT_BUILD_TESTS
        OFF
        CACHE BOOL
        "Build Snow Draw Engine Qt test executables."
        FORCE
    )
    set(
        SNOW_DRAW_ENGINE_QT_BUILD_BENCHMARKS
        OFF
        CACHE BOOL
        "Build opt-in Snow Draw Engine Qt benchmarks."
        FORCE
    )
endif()
if(NOT TARGET snow_draw_engine_qt_canvas)
    add_subdirectory("${SNOW_SHOT_DRAW_ENGINE_QT_DIR}" "${CMAKE_CURRENT_BINARY_DIR}/snow_draw_engine_qt")
endif()

if(NOT TARGET snow_capture_c)
    set(_snow_scrolling_perf_features)
    if(SNOW_SHOT_SCROLLING_PERF_DETAIL)
        list(APPEND _snow_scrolling_perf_features snow-stitch-images-c/perf-instrumentation)
    endif()
    snow_add_rust_static_libraries(snow_shot_rust_ffi
        MANIFEST_DIR "${SNOW_SHOT_CAPTURE_CRATES_DIR}"
        NO_DEFAULT_FEATURES
        FEATURES ${_snow_scrolling_perf_features}
        TARGETS
            snow_capture_c
            snow_ui_selector_c
            snow_stitch_images_c
        PACKAGES
            snow-capture-c
            snow-ui-selector-c
            snow-stitch-images-c
        OUTPUT_NAMES
            snow_capture_c
            snow_ui_selector_c
            snow_stitch_images_c
        STRIP_MSVC_DIRECTIVES
    )
endif()

# Selector framework requirements travel with the Rust static library on both Apple targets.
if(APPLE)
    target_link_libraries(snow_ui_selector_c INTERFACE
        "-framework ApplicationServices" "-framework CoreFoundation" "-framework CoreGraphics")
endif()

if(NOT TARGET snow_visual_region_detector_c)
    snow_add_rust_static_library(snow_visual_region_detector_c PACKAGE snow-visual-region-detector-c MANIFEST_DIR "${SNOW_SHOT_CAPTURE_CRATES_DIR}" OUTPUT_NAME snow_visual_region_detector_c)
endif()

include("${CMAKE_CURRENT_SOURCE_DIR}/../cmake/SnowSelectedText.cmake")

add_library(snow_shot_crosshair_cursor STATIC
    src/presentation/core/crosshaircursor.cpp
    include/snow_shot/presentation/crosshaircursor.h)
target_include_directories(snow_shot_crosshair_cursor PUBLIC
    "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_crosshair_cursor PUBLIC Qt6::Widgets
    PRIVATE snow_draw_engine_qt_canvas)
if(WIN32)
    target_include_directories(snow_shot_crosshair_cursor PRIVATE
        "${SNOW_SHOT_CAPTURE_CRATES_DIR}/crates/snow-capture-c/include")
    target_link_libraries(snow_shot_crosshair_cursor PRIVATE snow_capture_c user32 gdi32)
endif()

# OpenCV's contrib wechat_qrcode module backs in-process QR recognition and
# objdetect's cv::barcode detector covers EAN/UPC 1-D symbologies; text
# recognition lives in the standalone OCR process. Pin the config package to
# the manifest-installed copy: the Rust OpenCV crates export a user-level
# OpenCV_DIR that would otherwise shadow it.
set(OpenCV_DIR "${VCPKG_INSTALLED_DIR}/${VCPKG_TARGET_TRIPLET}/share/opencv4" CACHE PATH
    "OpenCV package configuration directory" FORCE)
find_package(OpenCV CONFIG REQUIRED COMPONENTS wechat_qrcode objdetect)
include("${CMAKE_CURRENT_SOURCE_DIR}/../cmake/FetchSnowShotQrModels.cmake")
snow_shot_fetch_qr_models(SNOW_SHOT_QR_MODELS_DIR)
find_package(minizip-ng CONFIG REQUIRED)
include(SnowOcrToolchain)

set(SNOW_SHOT_SNOW_IMAGE_DIR
    "${SNOW_IMAGE_SOURCE_DIR}"
    CACHE PATH
    "Path to the snow_image project used by Snow Shot."
)
if(NOT TARGET snow_image::snow_image)
    set(SNOW_IMAGE_BUILD_TESTS OFF CACHE BOOL "Build snow_image tests." FORCE)
    set(SNOW_IMAGE_BUILD_SHARED OFF CACHE BOOL "Build the shared snow_image library." FORCE)
    set(SNOW_IMAGE_BUILD_STATIC ON CACHE BOOL "Build the static snow_image library." FORCE)
    set(SNOW_IMAGE_CODEC_PNG ON CACHE BOOL "Enable the libpng codec." FORCE)
    set(SNOW_IMAGE_CODEC_JPEG ON CACHE BOOL "Enable the libjpeg-turbo codec." FORCE)
    set(SNOW_IMAGE_CODEC_GIF ON CACHE BOOL "Enable the giflib codec." FORCE)
    set(SNOW_IMAGE_CODEC_HEIF ON CACHE BOOL "Enable HEIF and AVIF codecs." FORCE)
    set(SNOW_IMAGE_CODEC_JXL ON CACHE BOOL "Enable JPEG XL codecs." FORCE)
    set(SNOW_IMAGE_CODEC_WEBP ON CACHE BOOL "Enable WebP codecs." FORCE)
    set(SNOW_IMAGE_CODEC_TIFF ON CACHE BOOL "Enable TIFF codecs." FORCE)
    add_subdirectory("${SNOW_SHOT_SNOW_IMAGE_DIR}" "${CMAKE_CURRENT_BINARY_DIR}/snow_image")
endif()
if(NOT TARGET snow_image::snow_image_static)
    message(FATAL_ERROR
        "Snow Shot requires the snow_image static target for its isolated image codec backend.")
endif()
if(TARGET snow_image_static)
    set_property(TARGET snow_image_static PROPERTY POSITION_INDEPENDENT_CODE ON)
endif()

set(SNOW_SHOT_IMAGE_CODEC_BACKEND_SOURCES
    src/image/snowimagecodecbridge.h
    src/image/snowimagecodecbackend.cpp
    src/image/snowimageanimationbackend.cpp
)
if(SNOW_SHOT_RELEASE_STATIC AND SNOW_SHOT_QT_STATIC)
    set(SNOW_SHOT_IMAGE_CODEC_BACKEND_STATIC ON CACHE INTERNAL
        "Link the Snow Shot image codec backend statically." FORCE)
    set(_SNOW_SHOT_IMAGE_CODEC_BACKEND_TYPE STATIC)
else()
    set(SNOW_SHOT_IMAGE_CODEC_BACKEND_STATIC OFF CACHE INTERNAL
        "Link the Snow Shot image codec backend statically." FORCE)
    set(_SNOW_SHOT_IMAGE_CODEC_BACKEND_TYPE SHARED)
endif()
add_library(snow_shot_image_codec_backend ${_SNOW_SHOT_IMAGE_CODEC_BACKEND_TYPE}
    ${SNOW_SHOT_IMAGE_CODEC_BACKEND_SOURCES}
)
unset(_SNOW_SHOT_IMAGE_CODEC_BACKEND_TYPE)
target_include_directories(snow_shot_image_codec_backend PUBLIC
    "${CMAKE_CURRENT_SOURCE_DIR}/src/image"
)
target_link_libraries(snow_shot_image_codec_backend PRIVATE
    $<BUILD_INTERFACE:snow_pixel_buffer>
    snow_image::snow_image_static
)
if(NOT SNOW_SHOT_IMAGE_CODEC_BACKEND_STATIC)
    # This backend is a DLL in the Debug/performance workspace builds and
    # cannot borrow codec symbols from the Qt executable. Keep its suppressed
    # static-library dependencies local to the DLL.
    if(NOT SNOW_IMAGE_LINK_PNG_DEPENDENCIES)
        find_package(PNG REQUIRED)
        target_link_libraries(snow_shot_image_codec_backend PRIVATE PNG::PNG)
    endif()
    # Snow Image selects its JPEG headers and library together, including Qt's
    # bundled libjpeg when requested. Its static target propagates those link
    # dependencies; adding vcpkg libjpeg here would override the matching ABI.
endif()
if(SNOW_SHOT_IMAGE_CODEC_BACKEND_STATIC)
    target_compile_definitions(snow_shot_image_codec_backend PUBLIC
        SNOW_SHOT_IMAGE_CODEC_BACKEND_STATIC=1
    )
else()
    target_compile_definitions(snow_shot_image_codec_backend PRIVATE
        SNOW_SHOT_IMAGE_CODEC_BACKEND_BUILD=1
    )
endif()
target_compile_features(snow_shot_image_codec_backend PUBLIC cxx_std_20)
set_target_properties(snow_shot_image_codec_backend PROPERTIES
    AUTOMOC OFF
    AUTORCC OFF
    AUTOUIC OFF
    CXX_VISIBILITY_PRESET hidden
    VISIBILITY_INLINES_HIDDEN YES
)

set(SNOW_SHOT_IMAGE_CODEC_SOURCES
    src/image/snowimageqtcodec.h
    src/image/snowimageqtcodec.cpp
    src/image/snowimageanimationqt.cpp
    src/image/snowimageqtsrgbrowreader.h
    src/image/screenshotimageencoding.cpp
)
add_library(snow_shot_image_codec STATIC ${SNOW_SHOT_IMAGE_CODEC_SOURCES})
snow_enable_unity_build(snow_shot_image_codec)
target_include_directories(snow_shot_image_codec PUBLIC
    "${CMAKE_CURRENT_SOURCE_DIR}/include"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/image"
    "${SNOW_SHOT_SNOW_IMAGE_DIR}/include"
)
target_link_libraries(snow_shot_image_codec PUBLIC
    snow_shot_image_codec_backend
    snow_canvas_image
    Qt6::Core
    Qt6::Gui
)
target_compile_features(snow_shot_image_codec PUBLIC cxx_std_20)
add_library(snow_shot_animation_playback STATIC
    include/snow_shot/presentation/screenshotanimationplayback.h
    src/presentation/services/screenshotanimationplayback.cpp
    src/presentation/services/screenshotpresentationframescheduler.cpp)
target_include_directories(snow_shot_animation_playback PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_animation_playback PUBLIC
    Qt6::Widgets snow_shot_image_codec snow_canvas_image)
target_compile_features(snow_shot_animation_playback PUBLIC cxx_std_20)
if(APPLE)
    target_link_libraries(snow_shot_macos_clipboard PRIVATE snow_shot_image_codec)
endif()

if(WIN32 AND NOT SNOW_SHOT_IMAGE_CODEC_BACKEND_STATIC)
    set(_SNOW_SHOT_IMAGE_RUNTIME_STAGING_SCRIPT
        "${CMAKE_CURRENT_SOURCE_DIR}/../cmake/StageRuntimeDependencies.cmake"
    )
    if(DEFINED VCPKG_INSTALLED_DIR AND DEFINED VCPKG_TARGET_TRIPLET)
        set(_SNOW_SHOT_IMAGE_RUNTIME_SEARCH_DIRECTORY
            "$<IF:$<CONFIG:Debug>,${VCPKG_INSTALLED_DIR}/${VCPKG_TARGET_TRIPLET}/debug/bin,${VCPKG_INSTALLED_DIR}/${VCPKG_TARGET_TRIPLET}/bin>"
        )
    else()
        set(_SNOW_SHOT_IMAGE_RUNTIME_SEARCH_DIRECTORY
            "$<TARGET_FILE_DIR:snow_shot_image_codec_backend>"
        )
    endif()

    function(_snow_shot_stage_image_runtime target)
        add_custom_command(TARGET ${target} POST_BUILD
            COMMAND "${CMAKE_COMMAND}"
                "-DSNOW_RUNTIME_ROOT_LIBRARY=$<TARGET_FILE:snow_shot_image_codec_backend>"
                "-DSNOW_RUNTIME_DESTINATION=$<TARGET_FILE_DIR:${target}>"
                "-DSNOW_RUNTIME_SEARCH_DIRECTORY=${_SNOW_SHOT_IMAGE_RUNTIME_SEARCH_DIRECTORY}"
                -P "${_SNOW_SHOT_IMAGE_RUNTIME_STAGING_SCRIPT}"
            COMMENT "Staging Snow Image runtime dependencies for ${target}"
            VERBATIM
        )
    endfunction()

    function(_snow_shot_target_uses_image_codec target output visited_targets)
        if("${target}" IN_LIST visited_targets)
            set(${output} FALSE PARENT_SCOPE)
            return()
        endif()
        list(APPEND visited_targets "${target}")

        get_target_property(_snow_shot_link_libraries "${target}" LINK_LIBRARIES)
        if(NOT _snow_shot_link_libraries)
            set(${output} FALSE PARENT_SCOPE)
            return()
        endif()

        foreach(_snow_shot_link_library IN LISTS _snow_shot_link_libraries)
            if(_snow_shot_link_library MATCHES "snow_shot_image_codec")
                set(${output} TRUE PARENT_SCOPE)
                return()
            endif()
            if(TARGET "${_snow_shot_link_library}")
                get_target_property(_snow_shot_link_target_imported
                    "${_snow_shot_link_library}" IMPORTED)
                if(NOT _snow_shot_link_target_imported)
                    _snow_shot_target_uses_image_codec(
                        "${_snow_shot_link_library}"
                        _snow_shot_transitively_uses_image_codec
                        "${visited_targets}"
                    )
                    if(_snow_shot_transitively_uses_image_codec)
                        set(${output} TRUE PARENT_SCOPE)
                        return()
                    endif()
                endif()
            endif()
        endforeach()

        set(${output} FALSE PARENT_SCOPE)
    endfunction()
endif()

set(
    SNOW_SHOT_ADQT_DIR
    "${SNOW_ANT_DESIGN_SOURCE_DIR}"
    CACHE PATH
    "Path to the ant_design_qt source tree for standalone builds."
)

if(NOT EXISTS "${SNOW_SHOT_ADQT_DIR}/packages/ant_design_qt")
    message(
        FATAL_ERROR
        "Unable to locate ant_design_qt. Set SNOW_SHOT_ADQT_DIR to an external source tree for a standalone build."
    )
endif()

find_package(Python3 REQUIRED COMPONENTS Interpreter)

set(SNOW_SHOT_ICON_MANIFEST
    "${CMAKE_CURRENT_SOURCE_DIR}/resources/icons.manifest.json"
)
set(SNOW_SHOT_ICON_MANIFEST_BUILDER
    "${CMAKE_CURRENT_SOURCE_DIR}/tools/build_icon_manifest.py"
)
set(SNOW_SHOT_ICON_PACK_GENERATOR
    "${SNOW_SHOT_ADQT_DIR}/tools/generate_icon_pack.py"
)
set(SNOW_SHOT_ICON_HEADER
    "${CMAKE_CURRENT_SOURCE_DIR}/include/snow_shot/presentation/components/icons/snowshoticons.h"
)
set(SNOW_SHOT_ICON_SOURCE
    "${CMAKE_CURRENT_SOURCE_DIR}/src/presentation/components/icons/snowshoticons.cpp"
)
file(GLOB SNOW_SHOT_ICON_ASSETS CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/src/presentation/components/icons/resources/*.svg"
)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${SNOW_SHOT_ICON_MANIFEST}"
    "${SNOW_SHOT_ICON_MANIFEST_BUILDER}"
    "${SNOW_SHOT_ICON_PACK_GENERATOR}"
    ${SNOW_SHOT_ICON_ASSETS}
)

execute_process(
    COMMAND "${Python3_EXECUTABLE}" "${SNOW_SHOT_ICON_MANIFEST_BUILDER}" --check
    RESULT_VARIABLE _snow_shot_icon_manifest_is_stale
    OUTPUT_QUIET
    ERROR_QUIET
)
if(_snow_shot_icon_manifest_is_stale)
    execute_process(
        COMMAND "${Python3_EXECUTABLE}" "${SNOW_SHOT_ICON_MANIFEST_BUILDER}"
        COMMAND_ERROR_IS_FATAL ANY
    )
endif()

execute_process(
    COMMAND
        "${Python3_EXECUTABLE}" "${SNOW_SHOT_ICON_PACK_GENERATOR}"
        "${SNOW_SHOT_ICON_MANIFEST}"
        --header "${SNOW_SHOT_ICON_HEADER}"
        --source "${SNOW_SHOT_ICON_SOURCE}"
        --check
    RESULT_VARIABLE _snow_shot_icon_pack_is_stale
    OUTPUT_QUIET
    ERROR_QUIET
)
if(_snow_shot_icon_pack_is_stale)
    execute_process(
        COMMAND
            "${Python3_EXECUTABLE}" "${SNOW_SHOT_ICON_PACK_GENERATOR}"
            "${SNOW_SHOT_ICON_MANIFEST}"
            --header "${SNOW_SHOT_ICON_HEADER}"
            --source "${SNOW_SHOT_ICON_SOURCE}"
        COMMAND_ERROR_IS_FATAL ANY
    )
endif()

set(ADQT_ICON_CORE_DIR "${SNOW_SHOT_ADQT_DIR}/packages/adqt_icon_core")
set(ANT_DESIGN_ICONS_QT_DIR "${SNOW_SHOT_ADQT_DIR}/packages/ant_design_icons_qt")
set(ANT_DESIGN_QT_DIR "${SNOW_SHOT_ADQT_DIR}/packages/ant_design_qt")

if(NOT TARGET adqt::widgets)
    add_subdirectory("${SNOW_SHOT_ADQT_DIR}" "${CMAKE_CURRENT_BINARY_DIR}/ant_design_qt")
endif()

set(SNOW_SHOT_STORAGE_SOURCES
    include/snow_shot/storage/preparedpngimage.h
    include/snow_shot/storage/applicationstorage.h
    include/snow_shot/storage/appstorageusage.h
    include/snow_shot/storage/capturehistoryrepository.h
    include/snow_shot/storage/capturehistorytypes.h
    include/snow_shot/storage/configurationarchive.h
    include/snow_shot/storage/cloudsyncconfiguration.h
    include/snow_shot/storage/configurationstore.h
    include/snow_shot/storage/configurationschema.h
    include/snow_shot/storage/exportfilename.h
    include/snow_shot/storage/timevariables.h
    include/snow_shot/storage/persistedselectioncodec.h
    include/snow_shot/storage/persistedwindowgeometry.h
    include/snow_shot/storage/pinnedwindowrepository.h
    include/snow_shot/storage/pinnedwindowtypes.h
    include/snow_shot/storage/settingsadapters.h
    include/snow_shot/storage/storagelogging.h
    include/snow_shot/storage/storageresult.h
    include/snow_shot/storage/storageusagetracker.h
    src/storage/applicationstorage.cpp
    src/storage/storagedirectorychange.cpp
    src/storage/capturehistorypolicy_p.h
    src/storage/capturehistoryrepository.cpp
    src/storage/configurationarchive.cpp
    src/storage/cloudsyncconfiguration.cpp
    src/storage/configurationstore.cpp
    src/storage/configurationschema.cpp
    src/storage/exporttasks.cpp
    src/storage/exportfilename.cpp
    src/storage/timevariables.cpp
    src/storage/screenshotexportvariables.cpp
    src/storage/persistedselectioncodec.cpp
    src/storage/persistedwindowgeometry.cpp
    src/storage/pinnedwindowrepository.cpp
    src/storage/preparedpngimage.cpp
    src/storage/mouseoperations.cpp
    src/storage/settingsadapters.cpp
    include/snow_shot/storage/radialmenusettings.h
    src/storage/radialmenusettings.cpp
    src/storage/storagedirectoryutils_p.h
    src/storage/storagelogging.cpp
    src/storage/storageusagetracker.cpp
)

# Native sharing/printing and all export hosts share one scheduler and memory-admission budget.
add_library(snow_shot_export_scheduling STATIC src/presentation/services/screenshotexportcoordinator.cpp)
target_include_directories(snow_shot_export_scheduling PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_export_scheduling PUBLIC Qt6::Gui snow_shot_image_codec)

add_library(snow_shot_memory_optimization STATIC
    src/runtime/memoryoptimizationcontroller.cpp)
target_link_libraries(snow_shot_memory_optimization PUBLIC snow_shot_runtime_activity Qt6::Core)
if(APPLE)
    target_sources(snow_shot_memory_optimization PRIVATE src/platform/macos/memoryoptimization.mm)
    target_link_libraries(snow_shot_memory_optimization PRIVATE Qt6::Gui "-framework AppKit")
else()
    target_sources(snow_shot_memory_optimization PRIVATE src/platform/windows/memoryoptimization.cpp)
endif()
if(WIN32)
    target_link_libraries(snow_shot_memory_optimization PRIVATE psapi user32)
endif()

add_library(snow_shot_shortcuts STATIC
    include/snow_shot/shortcuts/shortcutbinding.h
    include/snow_shot/shortcuts/shortcutdisplayservice.h
    src/shortcuts/shortcutbinding.cpp
    src/shortcuts/shortcutdisplayservice.cpp
)
target_include_directories(snow_shot_shortcuts PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_shortcuts PUBLIC Qt6::Core Qt6::Gui)
if(APPLE)
    find_library(SNOW_SHOT_CARBON_FRAMEWORK NAMES Carbon REQUIRED)
    find_library(SNOW_SHOT_CORE_FOUNDATION_FRAMEWORK NAMES CoreFoundation REQUIRED)
    target_link_libraries(snow_shot_shortcuts PRIVATE
        "${SNOW_SHOT_CARBON_FRAMEWORK}"
        "${SNOW_SHOT_CORE_FOUNDATION_FRAMEWORK}"
    )
endif()

add_library(snow_shot_clipboard_files STATIC
    include/snow_shot/storage/clipboardfilecache.h
    src/storage/clipboardfilecache.cpp)
target_include_directories(snow_shot_clipboard_files PUBLIC include)
target_link_libraries(snow_shot_clipboard_files PUBLIC Qt6::Core)

add_library(snow_shot_storage STATIC ${SNOW_SHOT_STORAGE_SOURCES})
snow_enable_unity_build(snow_shot_storage)
# Repository implementations have independent anonymous-namespace helpers.
set_source_files_properties(
    src/storage/capturehistoryrepository.cpp
    src/storage/pinnedwindowrepository.cpp
    src/storage/configurationschema.cpp
    PROPERTIES SKIP_UNITY_BUILD_INCLUSION ON)
target_include_directories(snow_shot_storage PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_storage PRIVATE snow_draw_engine_c)
target_link_libraries(snow_shot_storage PUBLIC
    snow_shot_runtime_activity
    snow_shot_image_codec
    snow_shot_shortcuts
    MINIZIP::minizip-ng
    Qt6::Core
    Qt6::Gui
)

add_library(snow_shot_translation STATIC
    include/snow_shot/translation/freetranslation.h
    include/snow_shot/translation/translationservice.h
    include/snow_shot/translation/translationlanguages.h
    include/snow_shot/translation/translationlanguagecatalog.h
    include/snow_shot/translation/translationlanguagedetector.h
    src/app/translationlanguagedetector.cpp
    src/app/translationservice.cpp
    include/snow_shot/presentation/selectedtexttranslationcontroller.h
    src/presentation/services/selectedtexttranslationcontroller.cpp
    include/snow_shot/network/snowshotapiclient.h
    src/network/boundednetworkresponse.h
    src/network/freetranslationprotocol.h
    src/network/snowshotapiclient.cpp
    include/snow_shot/presentation/translationlanguages.h
    src/presentation/services/translationlanguages.cpp
    include/snow_shot/presentation/translationpagecontroller.h
    src/presentation/services/translationpagecontroller.cpp
)
snow_enable_unity_build(snow_shot_translation)
target_include_directories(snow_shot_translation PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_translation PUBLIC snow_shot_storage Qt6::Network
    PRIVATE snow_selected_text_c snow_language_detection_c)
target_compile_definitions(snow_shot_translation PRIVATE
    SNOW_SHOT_API_BASE_URL=\"${SNOW_SHOT_API_BASE_URL}\"
    SNOW_SHOT_FREE_TRANSLATION_API_BASE_URL=\"${SNOW_SHOT_FREE_TRANSLATION_API_BASE_URL}\"
)

add_library(snow_shot_window_shortcuts STATIC
    include/snow_shot/presentation/mousereleaseactioncontroller.h
    src/presentation/services/mousereleaseactioncontroller.cpp
    include/snow_shot/presentation/windowshortcutmanager.h
    src/presentation/services/windowshortcutmanager.cpp
)
target_include_directories(snow_shot_window_shortcuts PUBLIC
    "${CMAKE_CURRENT_SOURCE_DIR}/include"
)
target_link_libraries(snow_shot_window_shortcuts PUBLIC Qt6::Widgets PRIVATE Qt6::GuiPrivate)
target_link_libraries(snow_shot_window_shortcuts PUBLIC snow_shot_shortcuts)
if(APPLE)
    target_sources(snow_shot_window_shortcuts PRIVATE src/platform/macos/windowshortcutinput.mm)
    target_link_libraries(snow_shot_window_shortcuts PRIVATE "-framework AppKit" "-framework CoreGraphics")
endif()

include("${CMAKE_CURRENT_SOURCE_DIR}/../cmake/SnowShotTranslations.cmake")

set(SNOW_SHOT_SETTINGS_CATALOG_SOURCES
    include/snow_shot/presentation/settings/settingscatalog.h
    include/snow_shot/presentation/settings/settingsregistry.h
    src/presentation/components/icons/snowshoticons.cpp
    src/presentation/settings/settingscatalog.cpp
    src/presentation/settings/settingsregistry.cpp
)
# Widget targets also compile these icons. Keep their definitions separate from
# the catalog so pulling the catalog from its archive does not pull duplicate icons.
set_source_files_properties(src/presentation/components/icons/snowshoticons.cpp
    PROPERTIES SKIP_UNITY_BUILD_INCLUSION ON)
add_library(snow_shot_settings_catalog STATIC ${SNOW_SHOT_SETTINGS_CATALOG_SOURCES})
snow_enable_unity_build(snow_shot_settings_catalog)
target_include_directories(snow_shot_settings_catalog PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_settings_catalog PUBLIC
    ant_design_icons_qt
    snow_shot_storage
    Qt6::Widgets
)

set(SNOW_SHOT_SETTINGS_SEARCH_SOURCES
    include/snow_shot/presentation/components/applicationsearchwidget.h
    include/snow_shot/presentation/languagemanager.h
    include/snow_shot/presentation/settings/settingssearchindex.h
    src/presentation/components/applicationsearchwidget.cpp
    src/presentation/services/languagemanager.cpp
    src/presentation/settings/settingssearchindex.cpp
)
add_library(snow_shot_settings_search STATIC ${SNOW_SHOT_SETTINGS_SEARCH_SOURCES})
snow_enable_unity_build(snow_shot_settings_search)
target_include_directories(snow_shot_settings_search PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_settings_search PUBLIC
    ant_design_icons_qt
    ant_design_qt
    snow_shot_settings_catalog
    snow_shot_storage
    Qt6::Widgets
)

add_library(snow_shot_main_window_skin STATIC
    include/snow_shot/presentation/mainwindowskincontroller.h
    include/snow_shot/presentation/mainwindowskinwidget.h
    src/presentation/services/mainwindowskincontroller.cpp
    src/presentation/components/mainwindowskinwidget.cpp)
target_include_directories(snow_shot_main_window_skin PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_main_window_skin PUBLIC Qt6::Widgets
    PRIVATE snow_shot_storage snow_shot_image_codec snow_draw_engine_qt_canvas)

set(SNOW_RADIAL_MENU_RENDER_SOURCES
    src/presentation/radialmenu/radialmenucaption.h
    src/presentation/radialmenu/radialmenulayout.h
    src/presentation/radialmenu/radialmenutools.h
    src/presentation/radialmenu/radialmenurenderer.h
    src/presentation/radialmenu/radialmenurenderer.cpp)

set(SNOW_SHOT_SETTINGS_SOURCES
    include/snow_shot/presentation/websiteurl.h
    src/presentation/services/websiteurl.cpp
    src/presentation/services/pinnedtextstylecapture.cpp
    include/snow_shot/presentation/selectedtexttranslationcoordinator.h
    src/presentation/services/selectedtexttranslationcoordinator.cpp
    include/snow_shot/presentation/components/standalonetranslationwindow.h
    src/presentation/components/standalonetranslationwindow.cpp
    include/snow_shot/presentation/windowgeometrymemory.h
    src/presentation/windowgeometrymemory.cpp
    include/snow_shot/presentation/components/translationpagewidget.h
    include/snow_shot/presentation/components/translationserviceoptions.h
    src/presentation/components/translationpagewidget.cpp
    include/snow_shot/presentation/components/aboutpagewidget.h
    include/snow_shot/platform/windows/autostartregistration.h
    include/snow_shot/platform/windows/focusedfullscreenwindow.h
    include/snow_shot/platform/windows/printscreenshortcutrecorder.h
    include/snow_shot/shortcuts/shortcutrecorder.h
    include/snow_shot/presentation/components/pathinput.h
    include/snow_shot/presentation/components/formfields.h
    include/snow_shot/presentation/translatabletext.h
    include/snow_shot/presentation/settings/settingsformfield.h
    include/snow_shot/presentation/components/globalmouserow.h
    include/snow_shot/presentation/components/toolbareditorsettingswidget.h
    include/snow_shot/presentation/components/infotooltipicon.h
    include/snow_shot/presentation/components/pagecontainerwidget.h
    include/snow_shot/presentation/components/sectionheaderwidget.h
    include/snow_shot/presentation/components/confirmationskipbutton.h
    include/snow_shot/presentation/components/modalwindow.h
    include/snow_shot/presentation/components/windowconfirmation.h
    include/snow_shot/presentation/components/overlaycontrolbutton.h
    include/snow_shot/presentation/components/overlayslider.h
    include/snow_shot/presentation/components/canvasactiontoolbar.h
    include/snow_shot/presentation/styles/sequencenumberbadgestyle.h
    include/snow_shot/presentation/components/imagedropsurface.h
    include/snow_shot/presentation/components/screenshothistorypagewidget.h
    include/snow_shot/presentation/components/emptystateicon.h
    include/snow_shot/presentation/components/texttranslationsettingswidget.h
    include/snow_shot/presentation/components/customaimodelssettingswidget.h
    include/snow_shot/presentation/components/settingscustomwidget.h
    include/snow_shot/presentation/components/settingspagewidget.h
    include/snow_shot/presentation/shortcutdisplaytext.h
    include/snow_shot/presentation/components/actionrow.h
    include/snow_shot/presentation/components/shortcutkeyrow.h
    include/snow_shot/presentation/components/shortcutconfigurationbutton.h
    include/snow_shot/presentation/components/storagestatussettingswidget.h
    include/snow_shot/presentation/screenshottoolbarlayoutmodel.h
    include/snow_shot/presentation/settings/settingsbackend.h
    include/snow_shot/presentation/settings/settingsruntimesession.h
    include/snow_shot/presentation/settings/applicationpriority.h
    include/snow_shot/presentation/styles/thememanager.h
    src/presentation/components/aboutpagewidget.cpp
    src/presentation/components/infotooltipicon.cpp
    src/presentation/components/globalmouserow.cpp
    src/presentation/components/mouseoperationrow.cpp
    include/snow_shot/presentation/components/mouseoperationrow.h
    src/presentation/components/pathinput.cpp
    src/presentation/components/formfields.cpp
    src/presentation/settings/settingsformfield.cpp
    src/presentation/components/pagecontainerwidget.cpp
    src/presentation/components/sectionheaderwidget.cpp
    src/presentation/components/screenshothistorypagewidget.cpp
    include/snow_shot/presentation/components/historyentrycard.h
    src/presentation/components/historyentrycard.cpp
    include/snow_shot/presentation/components/historyentrydragframe.h
    src/presentation/components/historyentrydragframe.cpp
    include/snow_shot/presentation/components/historyentrygrid.h
    src/presentation/components/historyentrygrid.cpp
    include/snow_shot/presentation/components/historyentrylayout.h
    src/presentation/components/historyentrylayout.cpp
    include/snow_shot/presentation/components/historyentryviewport.h
    src/presentation/components/historyentryviewport.cpp
    include/snow_shot/presentation/components/historyselectionbar.h
    include/snow_shot/presentation/components/historypagecommon.h
    src/presentation/components/historypagecommon.cpp
    include/snow_shot/presentation/components/pinnedwindowmanagementpagewidget.h
    src/presentation/components/pinnedwindowmanagementpagewidget.cpp
    src/presentation/services/screenshotclipboardcontent.cpp
    src/presentation/services/pinnedcolorswatch.cpp
    src/presentation/services/imageimportsourcereader_p.h
    src/presentation/services/imageimportsourcereader_p.cpp
    src/presentation/services/screenshotclipboarddibdecoder_avx2.cpp
    src/presentation/components/texttranslationsettingswidget.cpp
    src/presentation/components/customaimodelssettingswidget.cpp
    src/presentation/components/settingscustomwidget.cpp
    src/presentation/components/toollayouteditor_p.h
    src/presentation/components/toollayouteditor.cpp
    include/snow_shot/presentation/floatingtoolbardescriptors.h
    ${SNOW_RADIAL_MENU_RENDER_SOURCES}
    src/presentation/radialmenu/radialmenueditor.h
    src/presentation/radialmenu/radialmenueditor.cpp
    src/presentation/components/settingspagewidget.cpp
    src/presentation/components/actionrow.cpp
    src/presentation/components/shortcutkeyrow.cpp
    src/presentation/components/shortcutconfigurationbutton.cpp
    src/presentation/components/storagestatussettingswidget.cpp
    src/presentation/settings/settingsbackend.cpp
    src/presentation/settings/settingsruntimesession.cpp
    src/presentation/settings/applicationpriority.cpp
    src/presentation/styles/buttonborder.cpp
    src/presentation/styles/mainwindowcomponenttoken.cpp
    src/presentation/styles/themecolorscheme.cpp
    src/presentation/styles/thememanager.cpp
    src/presentation/services/shortcutrecorder.cpp
)
if(WIN32)
    list(APPEND SNOW_SHOT_SETTINGS_SOURCES
        include/snow_shot/platform/windows/processpowerqos.h
        src/platform/windows/processpowerqos.cpp
        src/platform/windows/printscreenshortcutrecorder.cpp)
endif()
set(SNOW_SHOT_GLOBAL_SHORTCUT_SOURCES
    include/snow_shot/platform/gamewindowclassification.h
    src/platform/gamewindowclassification.cpp
    include/snow_shot/platform/focusedfullscreenwindow.h
    include/snow_shot/presentation/globalshortcutmanager.h
    include/snow_shot/presentation/globalshortcuttypes.h
    src/presentation/services/globalshortcutbackend_p.h
    src/presentation/services/globalshortcutbackend.cpp
    src/presentation/services/globalshortcutmanager.cpp
    src/platform/focusedfullscreenwindow.cpp
)
if(WIN32)
    list(APPEND SNOW_SHOT_GLOBAL_SHORTCUT_SOURCES
        include/snow_shot/platform/windows/windowalwaysontop.h
        src/platform/windows/windowalwaysontop.cpp
        src/platform/windows/globalshortcutbackend.cpp
        src/platform/windows/focusedfullscreenwindow.cpp)
elseif(APPLE)
    enable_language(OBJCXX)
    list(APPEND SNOW_SHOT_GLOBAL_SHORTCUT_SOURCES
        src/platform/macos/globalshortcutbackend.cpp
        src/platform/macos/focusedfullscreenwindow.mm)
endif()
list(APPEND SNOW_SHOT_SETTINGS_SOURCES ${SNOW_SHOT_GLOBAL_SHORTCUT_SOURCES})
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/src/presentation/components/screenshothistorypagewidget.cpp"
     _snow_shot_history_source)
string(FIND "${_snow_shot_history_source}" "QThreadPool::globalInstance()"
       _snow_shot_history_global_pool_call)
if(NOT _snow_shot_history_global_pool_call EQUAL -1)
    message(FATAL_ERROR
        "Screenshot History must use its dedicated executor, not QThreadPool::globalInstance().")
endif()
unset(_snow_shot_history_source)
unset(_snow_shot_history_global_pool_call)
add_library(snow_shot_file_manager STATIC
    include/snow_shot/platform/filemanager.h
    src/platform/filemanagerbackend_p.h
    src/platform/filemanager.cpp)
target_include_directories(snow_shot_file_manager PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_file_manager PUBLIC Qt6::Gui)
if(WIN32)
    target_sources(snow_shot_file_manager PRIVATE
        src/platform/windows/filemanagerbackend.cpp
        src/platform/windows/filemanagerbackend_p.h)
    target_link_libraries(snow_shot_file_manager PRIVATE shell32 shlwapi ole32 uuid)
elseif(APPLE)
    target_sources(snow_shot_file_manager PRIVATE src/platform/macos/filemanagerbackend.mm)
    target_link_libraries(snow_shot_file_manager PRIVATE "-framework AppKit")
endif()
if(SNOW_SHOT_BUILD_TESTS)
    add_executable(snow-shot-file-manager-tests tests/file_manager_tests.cpp)
    target_link_libraries(snow-shot-file-manager-tests PRIVATE snow_shot_file_manager)
    target_include_directories(snow-shot-file-manager-tests PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src")
    if(WIN32)
        target_sources(snow-shot-file-manager-tests PRIVATE tests/file_manager_windows_tests.cpp)
        target_link_libraries(snow-shot-file-manager-tests PRIVATE shell32 shlwapi advapi32 ole32 uuid)
    endif()
    add_test(NAME snow-shot-file-manager-tests COMMAND snow-shot-file-manager-tests)
    set_tests_properties(snow-shot-file-manager-tests PROPERTIES LABELS unit
        ENVIRONMENT_MODIFICATION "PATH=path_list_prepend:$<TARGET_FILE_DIR:Qt6::Core>")
endif()

add_library(snow_shot_login_item STATIC
    include/snow_shot/platform/macos/loginitemservice.h
    src/platform/macos/loginitemservice.cpp)
target_include_directories(snow_shot_login_item PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_login_item PUBLIC Qt6::Core)
if(APPLE)
    target_sources(snow_shot_login_item PRIVATE src/platform/macos/loginitembackend.mm)
    target_link_libraries(snow_shot_login_item PRIVATE snow_shot_storage
        "-framework AppKit" "-framework Carbon" "-framework ServiceManagement")
endif()
if(SNOW_SHOT_BUILD_TESTS)
    add_executable(snow-shot-login-item-tests tests/login_item_tests.cpp)
    target_link_libraries(snow-shot-login-item-tests PRIVATE snow_shot_login_item)
    add_test(NAME snow-shot-login-item-tests COMMAND snow-shot-login-item-tests)
    set_tests_properties(snow-shot-login-item-tests PROPERTIES LABELS unit)
endif()
add_library(snow_shot_system_notification_controller STATIC
    include/snow_shot/presentation/systemnotificationcontroller.h
    src/presentation/services/systemnotificationcontroller.cpp)
target_include_directories(snow_shot_system_notification_controller PUBLIC
    "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_system_notification_controller PUBLIC Qt6::Core)
if(SNOW_SHOT_BUILD_TESTS)
    add_executable(snow-shot-system-notification-controller-tests
        tests/system_notification_controller_tests.cpp)
    target_link_libraries(snow-shot-system-notification-controller-tests PRIVATE
        snow_shot_system_notification_controller)
    add_test(NAME snow-shot-system-notification-controller-tests
        COMMAND snow-shot-system-notification-controller-tests)
    set_tests_properties(snow-shot-system-notification-controller-tests PROPERTIES
        LABELS "unit" TIMEOUT 30
        ENVIRONMENT_MODIFICATION "PATH=path_list_prepend:$<TARGET_FILE_DIR:Qt6::Core>")
endif()
if(APPLE)
    add_library(snow_shot_system_notifications STATIC
        src/platform/macos/systemnotificationservice.h
        src/platform/macos/systemnotificationservice.mm)
    target_include_directories(snow_shot_system_notifications PUBLIC
        "${CMAKE_CURRENT_SOURCE_DIR}/src/platform/macos"
        "${CMAKE_CURRENT_SOURCE_DIR}/include")
    target_link_libraries(snow_shot_system_notifications PUBLIC Qt6::Core
        PRIVATE "-framework Foundation" "-framework UserNotifications")
    if(SNOW_SHOT_BUILD_TESTS)
        add_executable(snow-shot-macos-system-notification-tests
            tests/macos_system_notification_tests.mm)
        target_link_libraries(snow-shot-macos-system-notification-tests PRIVATE
            snow_shot_system_notifications "-framework UserNotifications")
        add_test(NAME snow-shot-macos-system-notification-tests
            COMMAND snow-shot-macos-system-notification-tests)
        set_tests_properties(snow-shot-macos-system-notification-tests PROPERTIES
            LABELS "unit;macos" TIMEOUT 30)
    endif()
endif()
add_library(snow_shot_administrator STATIC
    src/platform/windows/autostartregistration.cpp
    src/platform/windows/shellcontextmenuregistration.cpp
    src/platform/windows/administratorlaunch.cpp)
target_include_directories(snow_shot_administrator PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_administrator PUBLIC Qt6::Core Qt6::Network)
if(WIN32)
    target_link_libraries(snow_shot_administrator PRIVATE taskschd ole32 oleaut32 advapi32 shell32 uuid comsuppw windowsapp)
endif()
if(SNOW_SHOT_BUILD_TESTS)
    if(WIN32)
        add_executable(snow-shot-store-platform-tests
            tests/store_platform_tests.cpp
            src/storage/storagedirectorychange.cpp
            src/platform/windows/autostartregistration.cpp
            src/platform/windows/shellcontextmenuregistration.cpp
            src/platform/windows/administratorlaunch.cpp)
        target_include_directories(snow-shot-store-platform-tests PRIVATE include)
        target_compile_definitions(snow-shot-store-platform-tests PRIVATE SNOW_SHOT_STORE_BUILD=1)
        target_link_libraries(snow-shot-store-platform-tests PRIVATE snow_shot_shortcuts
            Qt6::Core Qt6::Network taskschd ole32 oleaut32 advapi32 shell32 uuid comsuppw windowsapp)
        add_test(NAME snow-shot-store-platform-tests COMMAND snow-shot-store-platform-tests)
        set_tests_properties(snow-shot-store-platform-tests PROPERTIES LABELS "unit;windows" TIMEOUT 30)
    endif()
    add_executable(snow-shot-shell-image-launch-tests tests/shell_image_launch_tests.cpp)
    target_include_directories(snow-shot-shell-image-launch-tests PRIVATE include)
    target_link_libraries(snow-shot-shell-image-launch-tests PRIVATE Qt6::Core)
    add_test(NAME snow-shot-shell-image-launch-tests COMMAND snow-shot-shell-image-launch-tests)
    set_tests_properties(snow-shot-shell-image-launch-tests PROPERTIES LABELS "unit" TIMEOUT 30
        ENVIRONMENT_MODIFICATION "PATH=path_list_prepend:$<TARGET_FILE_DIR:Qt6::Core>")
    add_executable(snow-shot-shell-launch-coordinator-tests
        tests/shell_launch_coordinator_tests.cpp src/app/shelllaunchcoordinator.cpp)
    target_include_directories(snow-shot-shell-launch-coordinator-tests PRIVATE include)
    target_link_libraries(snow-shot-shell-launch-coordinator-tests PRIVATE Qt6::Core)
    add_test(NAME snow-shot-shell-launch-coordinator-tests
        COMMAND snow-shot-shell-launch-coordinator-tests)
    set_tests_properties(snow-shot-shell-launch-coordinator-tests PROPERTIES LABELS "unit" TIMEOUT 30
        ENVIRONMENT_MODIFICATION "PATH=path_list_prepend:$<TARGET_FILE_DIR:Qt6::Core>")

    add_executable(snow-shot-administrator-launch-tests tests/administrator_launch_tests.cpp)
    target_link_libraries(snow-shot-administrator-launch-tests PRIVATE snow_shot_administrator)
    add_test(NAME snow-shot-administrator-launch-tests COMMAND snow-shot-administrator-launch-tests)
    set_tests_properties(snow-shot-administrator-launch-tests PROPERTIES LABELS "unit;windows" TIMEOUT 30)

    add_executable(snow-shot-startup-registration-report-tests
        tests/startup_registration_report_tests.cpp)
    target_link_libraries(snow-shot-startup-registration-report-tests PRIVATE Qt6::Widgets)
    snow_shot_import_offscreen_platform(snow-shot-startup-registration-report-tests)
    snow_shot_offscreen_qpa_environment(_SNOW_SHOT_STARTUP_REPORT_QPA_ENVIRONMENT)
    add_test(NAME snow-shot-startup-registration-report-tests
        COMMAND snow-shot-startup-registration-report-tests)
    set_tests_properties(snow-shot-startup-registration-report-tests PROPERTIES
        LABELS unit TIMEOUT 30 ENVIRONMENT "${_SNOW_SHOT_STARTUP_REPORT_QPA_ENVIRONMENT}")

    add_executable(snow-shot-application-restart-tests
        tests/application_restart_tests.cpp
        src/app/applicationrestart.cpp)
    target_include_directories(snow-shot-application-restart-tests PRIVATE
        "${CMAKE_CURRENT_SOURCE_DIR}/include")
    target_link_libraries(snow-shot-application-restart-tests PRIVATE Qt6::Core Qt6::Network)
    add_test(NAME snow-shot-application-restart-tests COMMAND snow-shot-application-restart-tests)
    set_tests_properties(snow-shot-application-restart-tests PROPERTIES LABELS "unit" TIMEOUT 60
        ENVIRONMENT_MODIFICATION "PATH=path_list_prepend:$<TARGET_FILE_DIR:Qt6::Core>")
endif()
add_library(snow_shot_permissions STATIC
    include/snow_shot/presentation/apppermissionservice.h
    src/presentation/services/apppermissionservice.cpp)
target_include_directories(snow_shot_permissions PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_permissions PUBLIC Qt6::Widgets snow_shot_shortcuts
    PRIVATE snow_shot_logging)
if(APPLE)
    target_sources(snow_shot_permissions PRIVATE src/platform/macos/apppermissionbackend.mm)
    target_link_libraries(snow_shot_permissions PRIVATE
        "-framework AppKit"
        "-framework ApplicationServices"
        "-framework AVFoundation")
endif()
find_package(Qt6 REQUIRED COMPONENTS Concurrent)
add_library(snow_shot_cloud_upload STATIC
    include/snow_shot/presentation/screenshotclouduploadservice.h
    src/presentation/services/screenshotclouduploadservice.cpp
    src/presentation/services/screenshotexporttasks.cpp)
target_include_directories(snow_shot_cloud_upload PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_cloud_upload PUBLIC snow_shot_storage Qt6::Network Qt6::Concurrent)

add_library(snow_shot_settings STATIC ${SNOW_SHOT_SETTINGS_SOURCES}
    include/snow_shot/presentation/permissionguidecontroller.h
    include/snow_shot/presentation/components/permissionguidewidget.h
    src/presentation/services/permissionguidecontroller.cpp
    src/presentation/components/permissionguidewidget.cpp)
if(APPLE)
    target_sources(snow_shot_settings PRIVATE src/platform/macos/permissionguideplatform.mm)
endif()
target_sources(snow_shot_settings PRIVATE
    include/snow_shot/presentation/components/clouduploadsettingswidget.h
    src/presentation/components/clouduploadsettingswidget.cpp)
target_link_libraries(snow_shot_settings PUBLIC snow_shot_permissions snow_shot_login_item)
qt_add_resources(snow_shot_settings "snow_shot_about_assets"
    PREFIX "/snow_shot/about"
    BASE "resources/about"
    FILES resources/about/illustration.svg
)
target_compile_definitions(snow_shot_settings PRIVATE
    SNOW_SHOT_WEBSITE_URL="${SNOW_SHOT_WEBSITE_URL}"
    SNOW_SHOT_PROJECT_URL="${SNOW_SHOT_PROJECT_URL}"
    SNOW_SHOT_QQ_GROUP_4_URL="${SNOW_SHOT_QQ_GROUP_4_URL}"
)
target_link_libraries(snow_shot_settings PRIVATE snow_shot_image_codec Qt6::Svg Qt6::Network snow_shot_administrator)
add_library(snow_shot_global_mouse STATIC
    include/snow_shot/presentation/globalmousemanager.h
    include/snow_shot/presentation/globalmousegesture.h
    include/snow_shot/presentation/globalmousetypes.h
    src/presentation/services/globalmousemanager.cpp
    src/presentation/services/globalmousegesture.cpp
    src/platform/globalmousebackend.cpp
)
target_include_directories(snow_shot_global_mouse PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_global_mouse PUBLIC snow_shot_storage Qt6::Gui)
if(WIN32)
    target_sources(snow_shot_global_mouse PRIVATE
        src/platform/windows/globalmousebackend.cpp
        src/platform/windows/globalmousebackend_p.h)
    target_link_libraries(snow_shot_global_mouse PRIVATE dwmapi user32)
endif()
if(APPLE)
    enable_language(OBJCXX)
    target_sources(snow_shot_global_mouse PRIVATE
        src/platform/macos/globalmousebackend.mm
        src/platform/macos/globalmouseinput.cpp
        src/platform/macos/globalmousebackend_p.h)
    find_library(SNOW_SHOT_APPKIT_FRAMEWORK NAMES AppKit REQUIRED)
    find_library(SNOW_SHOT_APPLICATION_SERVICES_FRAMEWORK NAMES ApplicationServices REQUIRED)
    find_library(SNOW_SHOT_CORE_FOUNDATION_FRAMEWORK NAMES CoreFoundation REQUIRED)
    find_library(SNOW_SHOT_CORE_GRAPHICS_FRAMEWORK NAMES CoreGraphics REQUIRED)
    target_link_libraries(snow_shot_global_mouse PRIVATE
        "${SNOW_SHOT_CARBON_FRAMEWORK}"
        "${SNOW_SHOT_APPKIT_FRAMEWORK}"
        "${SNOW_SHOT_APPLICATION_SERVICES_FRAMEWORK}"
        "${SNOW_SHOT_CORE_FOUNDATION_FRAMEWORK}"
        "${SNOW_SHOT_CORE_GRAPHICS_FRAMEWORK}")
    target_link_libraries(snow_shot_settings PRIVATE
        "${SNOW_SHOT_CARBON_FRAMEWORK}"
        "${SNOW_SHOT_APPKIT_FRAMEWORK}"
        "${SNOW_SHOT_CORE_GRAPHICS_FRAMEWORK}")
endif()
target_link_libraries(snow_shot_settings PRIVATE snow_shot_global_mouse)
snow_enable_unity_build(snow_shot_settings)
set_source_files_properties(
    src/presentation/styles/thememanager.cpp
    src/presentation/components/shortcutkeyrow.cpp
    src/platform/macos/globalshortcutbackend.cpp
    PROPERTIES SKIP_UNITY_BUILD_INCLUSION ON)
target_include_directories(snow_shot_settings
    PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include"
    PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src/network")
target_link_libraries(snow_shot_settings PUBLIC
    snow_shot_file_manager
    snow_shot_main_window_skin
    snow_shot_window_shortcuts
    snow_shot_translation
    ant_design_icons_qt
    ant_design_qt
    snow_shot_settings_search
    snow_shot_storage
    Qt6::Widgets
)
if(WIN32)
    target_link_libraries(snow_shot_settings PUBLIC advapi32 bcrypt dwmapi ntdll user32)
endif()

set(PROJECT_HEADERS
    include/snow_shot/app/applicationactiongate.h
    include/snow_shot/app/applicationinputguard.h
    include/snow_shot/app/deferredstartup.h
    include/snow_shot/presentation/screenshotencodingsettings.h
    include/snow_shot/presentation/directcapturecontroller.h
    include/snow_shot/presentation/directcaptureworkflow.h
    include/snow_shot/presentation/directcapturehistory.h
    include/snow_shot/app/applicationcontroller.h
    include/snow_shot/app/applicationrestart.h
    include/snow_shot/app/singleinstancecoordinator.h
    include/snow_shot/platform/windows/autostartregistration.h
    include/snow_shot/platform/windows/focusedfullscreenwindow.h
    include/snow_shot/platform/windows/monitorgeometry.h
    include/snow_shot/platform/windows/windowchrome.h
    include/snow_shot/platform/windowcaptureexclusion.h
    include/snow_shot/platform/physicalcursor.h
    include/snow_shot/presentation/components/aspectratiolockbutton.h
    include/snow_shot/presentation/components/contentcardwidget.h
    include/snow_shot/presentation/components/maincontentheaderwidget.h
    include/snow_shot/presentation/components/icons/snowshoticons.h
    include/snow_shot/presentation/components/settingspageutils.h
    include/snow_shot/presentation/components/sidebarwidget.h
    include/snow_shot/presentation/components/titlebarwidget.h
    include/snow_shot/presentation/mainwindow.h
    include/snow_shot/presentation/screenshotcapturecoordinator.h
    include/snow_shot/presentation/screenshotcapturedisplaymodelreconciler.h
    include/snow_shot/presentation/screenshotcaptureruntimeadapter.h
    include/snow_shot/presentation/screenshotcapturestate.h
    include/snow_shot/presentation/screenshotcaptureworkflow.h
    include/snow_shot/presentation/screenshotstartupcontext.h
    include/snow_shot/presentation/screenshotcanvascolorsampler.h
    include/snow_shot/presentation/screenshotcanvascolorsamplerwindow.h
    include/snow_shot/presentation/screenshotcaptureworkflowports.h
    include/snow_shot/presentation/screenshotcanvasrenderer.h
    include/snow_shot/presentation/screenshotclipboardcontent.h
    include/snow_shot/presentation/screenshotclipboardservice.h
    include/snow_shot/presentation/screenshotresultcompositor.h
    include/snow_shot/presentation/screenshotselectionshadowrenderer.h
    include/snow_shot/presentation/screenshotshadowprofile.h
    include/snow_shot/presentation/screenshotcolorpickercontroller.h
    include/snow_shot/presentation/screenshotcolorpickerwindow.h
    include/snow_shot/presentation/screenshotcontroller.h
    include/snow_shot/presentation/screenshotdialogowner.h
    include/snow_shot/presentation/screenshotshortcutexitconfirmation.h
    include/snow_shot/presentation/windowgroupswitchercontroller.h
    include/snow_shot/presentation/windowgroupswitcherpopup.h
    include/snow_shot/presentation/pinnedwindowgroupmanager.h
    include/snow_shot/presentation/globalshortcuttypes.h
    include/snow_shot/presentation/screenshotdefaultstyles.h
    include/snow_shot/presentation/canvasdrawingpreferences.h
    include/snow_shot/presentation/screenshotcanvastoolstyles.h
    include/snow_shot/presentation/screenshotdisplayconfigurationobserver.h
    include/snow_shot/presentation/screenshotdisplaysession.h
    include/snow_shot/presentation/screenshotexportservice.h
    include/snow_shot/presentation/screenshotexportartifact.h
    include/snow_shot/presentation/screenshotexportcoordinator.h
    include/snow_shot/presentation/screenshotimagefileservice.h
    include/snow_shot/presentation/screenshotimagerowsource.h
    include/snow_shot/presentation/screenshotfloatingtoolpalettewindow.h
    include/snow_shot/presentation/historypinplacement.h
    include/snow_shot/presentation/screenshotselectionpin.h
    include/snow_shot/presentation/screenshotgeometry.h
    include/snow_shot/presentation/screenshotguidelinerendering.h
    include/snow_shot/presentation/screenshothistoryservice.h
    include/snow_shot/presentation/screenshothistorytypes.h
    include/snow_shot/presentation/screenshotintelligentselectionmodel.h
    include/snow_shot/presentation/screenshotinteractionstate.h
    include/snow_shot/presentation/screenshotocrcontroller.h
    include/snow_shot/presentation/screenshotocrrecognitionservice.h
    include/snow_shot/presentation/screenshotocrassets.h
    include/snow_shot/presentation/screenshotrecognitionresults.h
    include/snow_shot/presentation/screenshotqrrecognitionservice.h
    include/snow_shot/presentation/screenshotmessageservice.h
    include/snow_shot/presentation/screenshotocrpresentation.h
    include/snow_shot/ocrtextoptions.h
    include/snow_shot/presentation/screenshotocrtexteditingsession.h
    include/snow_shot/presentation/screenshotocrvisuals.h
    include/snow_shot/presentation/screenshotocrtextlayer.h
    include/snow_shot/presentation/screenshotrecognitionwindow.h
    include/snow_shot/presentation/screenshotrecognitionmode.h
    include/snow_shot/presentation/screenshotrecognitionsessioncontroller.h
    include/snow_shot/presentation/screenshotpinnededitcontroller.h
    include/snow_shot/presentation/screenshotpinnedwindow.h
    include/snow_shot/presentation/screenshotpresentationservices.h
    include/snow_shot/presentation/screenshotshortcuthints.h
    include/snow_shot/presentation/screenshotsmartselectiontransition.h
    include/snow_shot/presentation/screenshotselectioneditworkflow.h
    include/snow_shot/presentation/screenshotselectioneditworkflowports.h
    include/snow_shot/presentation/screenshotselectionexportuiservices.h
    include/snow_shot/presentation/screenshotselectiongeometry.h
    include/snow_shot/presentation/screenshotselectionlimits.h
    include/snow_shot/image/screenshotregiongeometry.h
    include/snow_shot/image/screenshotregionpoints.h
    include/snow_shot/presentation/screenshotregionpreferences.h
    include/snow_shot/presentation/screenshotregiontypecontrol.h
    include/snow_shot/presentation/screenshotselectionmodel.h
    include/snow_shot/presentation/screenshotselectionexportworkflowports.h
    include/snow_shot/presentation/screenshotselectionparams.h
    include/snow_shot/presentation/screenshotselectionresizemodalcontent.h
    include/snow_shot/presentation/screenshotselectionresizeworkflow.h
    include/snow_shot/presentation/screenshotsaveasfiledialog.h
    include/snow_shot/presentation/screenshotselectionsettingsstore.h
    include/snow_shot/presentation/screenshotsourceimagecomposer.h
    include/snow_shot/presentation/screenshotselectiontoolbarwidget.h
    include/snow_shot/presentation/screenshotscrollingcapturecontroller.h
    include/snow_shot/presentation/screenshotscrollingsnapshot.h
    include/snow_shot/presentation/screenshotscrollingtypes.h
    include/snow_shot/presentation/screenshotscrollingthumbnailwidget.h
    include/snow_shot/presentation/screenshotoverlaycanvaspresenter.h
    include/snow_shot/presentation/screenshotoverlaycoordinator.h
    include/snow_shot/presentation/screenshotoverlayeventsink.h
    include/snow_shot/presentation/screenshotoverlayinteractionadapter.h
    include/snow_shot/presentation/screenshotoverlayinputhandler.h
    include/snow_shot/presentation/screenshotoverlayshortcutcontroller.h
    include/snow_shot/presentation/screenshotoverlaypool.h
    include/snow_shot/presentation/screenshotoverlayuihost.h
    include/snow_shot/presentation/screenshotoverlaywindow.h
    include/snow_shot/presentation/screenshotselectorcoordinator.h
    src/presentation/selector/screenshotselectorpolicy.h
    src/presentation/selector/screenshotselectordisplaygeometry.h
    include/snow_shot/presentation/screenshotselectorworkflow.h
    include/snow_shot/presentation/screenshotselectorworkflowports.h
    include/snow_shot/presentation/screenshottoolbarcommands.h
    include/snow_shot/presentation/screenshottoolbarpresenter.h
    include/snow_shot/presentation/screenshottoolbarpresentationstatefactory.h
    include/snow_shot/presentation/screenshottoolcommandworkflow.h
    include/snow_shot/presentation/screenshottoolcommandworkflowports.h
    include/snow_shot/presentation/screenshottoolbarmainpanel.h
    include/snow_shot/presentation/screenshottoolpalette.h
    include/snow_shot/presentation/screenshottoolpalettehost.h
    include/snow_shot/presentation/screenshottoolbarwindow.h
    include/snow_shot/presentation/screenshottypes.h
    include/snow_shot/presentation/screenshotuipreferences.h
    include/snow_shot/presentation/screenshotselectiondisplayunit.h
    include/snow_shot/presentation/styles/mainwindowcomponenttoken.h
    include/snow_shot/presentation/styles/buttonborder.h
    include/snow_shot/presentation/styles/themecolorscheme.h
    include/snow_shot/presentation/floatingtoolbarcontroller.h
    include/snow_shot/presentation/systemtraycontroller.h
)

add_library(snow_shot_airdrop STATIC src/presentation/services/screenshotairdropservice.cpp)
target_include_directories(snow_shot_airdrop PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_airdrop PUBLIC Qt6::Widgets PRIVATE snow_shot_logging)
if(APPLE)
    target_sources(snow_shot_airdrop PRIVATE src/platform/macos/nativeairdrop.mm)
    target_compile_options(snow_shot_airdrop PRIVATE $<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>)
    target_link_libraries(snow_shot_airdrop PRIVATE "-framework AppKit")
else()
    target_sources(snow_shot_airdrop PRIVATE src/presentation/services/nativeairdropunsupported.cpp)
endif()

add_library(snow_shot_print STATIC src/presentation/services/screenshotprintservice.cpp)
target_include_directories(snow_shot_print PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(snow_shot_print PUBLIC Qt6::Widgets PRIVATE snow_shot_logging)
if(WIN32)
    target_sources(snow_shot_print PRIVATE src/platform/windows/nativeprint.cpp
        src/platform/windows/nativeprintdocument.cpp)
    target_link_libraries(snow_shot_print PRIVATE Qt6::Concurrent shell32 uuid ole32 runtimeobject windowsapp
        d2d1 d3d11 dxgi windowscodecs)
elseif(APPLE)
    target_sources(snow_shot_print PRIVATE src/platform/macos/nativeprint.mm
        src/platform/macos/nativeprintimage.mm)
    target_compile_options(snow_shot_print PRIVATE $<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>)
    target_link_libraries(snow_shot_print PRIVATE "-framework AppKit")
else()
    target_sources(snow_shot_print PRIVATE src/presentation/services/nativeprintunsupported.cpp)
endif()

add_library(snow_shot_export_naming STATIC)
target_include_directories(snow_shot_export_naming PUBLIC include)
target_link_libraries(snow_shot_export_naming PUBLIC Qt6::Gui)
if(APPLE)
    target_sources(snow_shot_export_naming PRIVATE src/platform/macos/screenshotwindownames.mm)
    target_link_libraries(snow_shot_export_naming PRIVATE "-framework AppKit" "-framework CoreGraphics")
else()
    target_sources(snow_shot_export_naming PRIVATE src/platform/windows/screenshotwindownames.cpp)
    if(WIN32)
        target_link_libraries(snow_shot_export_naming PRIVATE dwmapi version)
    endif()
endif()

set(SNOW_RADIAL_MENU_SOURCES
    src/presentation/radialmenu/radialmenucontroller.h
    src/presentation/radialmenu/radialmenucontroller.cpp
    src/presentation/radialmenu/radialmenupopup.h
    src/presentation/radialmenu/radialmenupopup.cpp)

set(PROJECT_CXX_SOURCES
    ${SNOW_RADIAL_MENU_SOURCES}
    ${SNOW_SELECTED_FILES_SOURCES}
    src/presentation/services/screenshotfilepinbatch.cpp
    src/presentation/capture/directcapturecontroller.cpp
    src/presentation/capture/directcapturenative.cpp
    src/presentation/capture/directcaptureworkflow.cpp
    src/presentation/capture/directcapturehistory.cpp
    src/presentation/capture/camerashuttersound.cpp
    src/app/applicationcontroller.cpp
    src/app/shelllaunchcoordinator.cpp
    src/app/applicationrestart.cpp
    src/app/main.cpp
    src/app/singleinstancecoordinator.cpp
    src/platform/physicalcursor.cpp
    src/platform/windows/windowchrome.cpp
    src/platform/windows/windowcursorrefresh.h
    src/platform/windows/scrollinput.cpp
    src/presentation/components/contentcardwidget.cpp
    src/presentation/components/maincontentheaderwidget.cpp
    src/presentation/components/sidebarwidget.cpp
    src/presentation/components/titlebarwidget.cpp
    src/presentation/mainwindow.cpp
    src/presentation/capture/screenshotcapturecoordinator.cpp
    src/presentation/capture/screenshotcapturedisplaymodelreconciler.cpp
    src/presentation/capture/screenshotcaptureruntimeadapter.cpp
    src/presentation/capture/screenshotcaptureworker.cpp
    src/presentation/capture/screenshotcapturepolicy.cpp
    src/presentation/capture/screenshotcaptureperfinstrumentation.cpp
    src/presentation/capture/screenshotcaptureworkflow.cpp
    src/presentation/capture/screenshotglobalmousedrag.cpp
    src/presentation/capture/adaptivescrollingcapturecadence.h
    src/presentation/capture/windowcaptureexclusion.h
    src/presentation/capture/windowinputtransparency.h
    src/presentation/capture/latestframemailbox.h
    src/presentation/capture/screenshotscrollingcapturecontroller.cpp
    src/presentation/capture/screenshotscrollingpipeline.cpp
    src/presentation/capture/screenshotscrollingnativesource.cpp
    src/presentation/capture/screenshotscrollingthumbnailwidget.cpp
    src/presentation/capture/scrollinghoverpreview.h
    src/presentation/services/screenshotcanvascolorsampler.cpp
    src/presentation/services/screenshotcanvascolorsamplerwindow.cpp
    src/presentation/services/screenshotcolorpickercontroller.cpp
    src/presentation/services/screenshotclipboardservice.cpp
    src/presentation/services/screenshotcolorpickerwindow.cpp
    src/presentation/services/screenshotcontroller.cpp
    src/presentation/services/screenshotshortcutexitconfirmation.cpp
    include/snow_shot/presentation/screenshotexportcoordinator.h
    src/presentation/services/screenshotmessageservice.cpp
    src/presentation/services/screenshothistoryservice.cpp
    src/presentation/services/screenshotbatchfileexport.cpp
    src/presentation/services/screenshotdisplayconfigurationobserver.cpp
    src/presentation/services/screenshotexportservice.cpp
    src/presentation/services/screenshotmanualsave.cpp
    src/presentation/services/screenshotexportartifact.cpp
    src/presentation/services/screenshotexportpinnedsource.cpp
    src/presentation/ocr/screenshotrecognitionimage.cpp
    src/presentation/services/screenshotexportscrollingsource.cpp
    src/presentation/services/screenshotimagefileservice.cpp
    src/presentation/services/screenshotdocumentexport.cpp
    src/presentation/ocr/screenshotrecognizeddocument.cpp
    src/presentation/services/screenshotrecognitionfileexport.cpp
        src/presentation/services/screenshotpdfexport.cpp
    src/presentation/tools/screenshotfloatingtoolpalettenative.cpp
    src/presentation/tools/screenshotfloatingtoolpalettewindow.cpp
    src/presentation/core/screenshotcanvastoolstyles.cpp
    src/presentation/core/screenshotstylebinding.cpp
    src/presentation/core/screenshotintelligentselectionmodel.cpp
    src/presentation/core/screenshotinteractionstate.cpp
    src/presentation/core/screenshotsmartselectiontransition.cpp
    src/presentation/ocr/screenshotocrcontroller.cpp
    src/presentation/ocr/screenshotrecognitionsessioncontroller.cpp
    src/presentation/ocr/screenshotocrlayout.cpp
    src/presentation/ocr/screenshotrecognitionwindow.cpp
    src/presentation/ocr/screenshotocrtexttransform.cpp
    src/presentation/ocr/screenshotocrrecognitionservice.cpp
    src/presentation/ocr/screenshotocrlinegeometry.cpp
    src/presentation/ocr/screenshotocrassets.cpp
    src/presentation/ocr/screenshotqrcontroller.cpp
    include/snow_shot/presentation/screenshotqrcontroller.h
    src/presentation/ocr/screenshotqrrecognitionservice.cpp
    src/presentation/ocr/screenshotocrpresentation.cpp
    src/presentation/ocr/screenshotocrvisuals.cpp
    src/presentation/ocr/screenshotocrtexteditingsession.cpp
    src/presentation/pinned/screenshotpinnednativegeometrycontroller.cpp
    src/presentation/pinned/screenshotpinnednativegeometrycontroller.h
    src/presentation/pinned/screenshotpinnedclickthroughgeometry.cpp
    src/presentation/pinned/screenshotpinnedclickthroughgeometry.h
    src/presentation/pinned/screenshotpinnedcrop.cpp
    src/presentation/pinned/screenshotpinnedinteraction.cpp
    include/snow_shot/presentation/pinnedwindowselectioncontroller.h
    src/presentation/pinned/pinnedwindowselectioncontroller.cpp
    src/presentation/pinned/pinnedwindowselectioninteraction.cpp
    src/presentation/pinned/pinnedwindowselectiongeometry.cpp
    src/presentation/pinned/screenshotpinneddragexport.cpp
    ${SNOW_PINNED_PLATFORM_SOURCES}
    src/presentation/pinned/screenshotpinnededitcontroller.cpp
    src/presentation/pinned/screenshotpinnedresizegeometry.cpp
    src/presentation/pinned/screenshotpinnedrestoregeometry.cpp
    src/presentation/pinned/screenshotpinnedhidetotopcontroller.cpp
    src/presentation/pinned/screenshotpinnedlive.cpp
    src/presentation/pinned/screenshotpinnedwindow.cpp
    src/presentation/pinned/screenshotpinnedbatchsave.cpp
    src/presentation/pinned/screenshotpintoperfinstrumentation.cpp
    src/presentation/services/screenshotpresentationservices.cpp
    src/presentation/services/screenshotpresentationframescheduler.cpp
    src/presentation/services/windowgroupswitchercontroller.cpp
    src/presentation/components/windowgroupswitcherpopup.cpp
    src/presentation/services/pinnedwindowgroupmanager.cpp
    ${SNOW_PINNED_STACKING_SOURCES}
    src/presentation/services/screenshotsourceimagecomposer.cpp
    src/presentation/services/systemtraycontroller.cpp
    src/presentation/selection/screenshotselectioneditworkflow.cpp
    src/presentation/selection/screenshotselectionexportuiservices.cpp
    src/presentation/selection/screenshotselectiongeometry.cpp
    src/presentation/selection/screenshotselectionmodel.cpp
    src/presentation/selection/screenshotselectionparams.cpp
    src/presentation/selection/screenshotselectionresizemodalcontent.cpp
    src/presentation/selection/screenshotselectionresizeworkflow.cpp
    src/presentation/services/imageexporteditor.cpp
    src/presentation/services/screenshotsaveasfiledialog.cpp
    src/presentation/services/screenshotsavefooter.h
    src/presentation/services/screenshotsavefooter.cpp
    src/presentation/services/screenshotsaveresult.h
    src/presentation/services/screenshotsaveresult.cpp
    src/presentation/services/screenshotsaveexportpipeline.cpp
    include/snow_shot/presentation/screenshotsavepreviewcanvas.h
    src/presentation/services/screenshotsavepreviewcanvas.cpp
    src/presentation/selection/screenshotselectionsettingsstore.cpp
    src/presentation/selection/screenshotselectiontoolbarwidget.cpp
    src/presentation/selection/screenshotselectiontoolbarwidgets.cpp
    src/presentation/overlay/screenshotoverlaycanvaspresenter.cpp
    src/presentation/overlay/screenshotoverlaycanvaswidget.cpp
    src/presentation/overlay/screenshotoverlaycanvaswidget.h
    src/presentation/ocr/screenshotocrtextlayout.cpp
    src/presentation/overlay/screenshotcanvasrenderer.cpp
    src/presentation/overlay/screenshotoverlaycoordinator.cpp
    src/presentation/overlay/screenshotoverlayinteractionadapter.cpp
    src/presentation/overlay/screenshotoverlayinputhandler.cpp
    src/presentation/overlay/screenshotoverlayshortcutcontroller.cpp
    src/presentation/overlay/screenshotoverlaypool.cpp
    src/presentation/overlay/screenshotoverlayuihost.cpp
    src/presentation/overlay/screenshotoverlayframepresenter.cpp
    src/presentation/overlay/screenshotoverlayframepresenter.h
    src/presentation/overlay/screenshotoverlaywindow.cpp
    src/presentation/selector/screenshotselectorserviceclient.cpp
    src/presentation/selector/screenshotselectorcoordinator.cpp
    src/presentation/selector/screenshotselectorworkflow.cpp
    src/presentation/toolbar/screenshottoolbarpresenter.cpp
    src/presentation/toolbar/screenshottoolbarpresentationstatefactory.cpp
    src/presentation/tools/screenshotautofiltercontroller.cpp
    include/snow_shot/presentation/screenshotautofiltercontroller.h
    src/presentation/tools/screenshottoolcommandworkflow.cpp
    src/presentation/tools/screenshottoolbarmainpanel.cpp
    src/presentation/tools/screenshottoolpalettebuttons.cpp
    src/presentation/tools/screenshottoolpalettestylecontrols.cpp
    src/presentation/tools/screenshottoolpalettestylecomponents.cpp
    src/presentation/tools/screenshottoolpalettestylemodel.cpp
    src/presentation/tools/screenshottoolpalettestylepresets.cpp
    src/presentation/tools/screenshottoolpalette.cpp
    src/presentation/tools/screenshottoolpalettehost.cpp
    src/presentation/toolbar/floatingtoolbarcontroller.cpp
    src/presentation/toolbar/screenshottoolbarwindow.cpp
)
if(APPLE)
    list(APPEND PROJECT_CXX_SOURCES
        src/platform/macos/displaywakeobserver.mm
        src/platform/macos/screenshotsessionfocus.mm
        src/platform/macos/applicationactivation.mm
        src/platform/macos/systemtraymenu.mm
        src/platform/macos/windowcaptureexclusion.mm)
    list(APPEND PROJECT_HEADERS include/snow_shot/platform/macos/applicationactivation.h)
endif()

include(SnowSimd)
snow_configure_avx2_sources(src/presentation/services/screenshotclipboarddibdecoder_avx2.cpp)

set(PROJECT_RCC_SOURCES)

set(PROJECT_SOURCES
    ${PROJECT_CXX_SOURCES}
    ${PROJECT_HEADERS}
    ${PROJECT_RCC_SOURCES}
    ${TS_FILES}
)

snow_shot_add_lite()
