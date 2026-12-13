"""Offline Lite manifest and CMake contract tests. No native packages or builds required."""
import json
from pathlib import Path
import subprocess
import tomllib
import unittest


ROOT = Path(__file__).resolve().parents[1]


class LiteBuild(unittest.TestCase):
    def test_native_dependencies(self):
        manifest = json.loads((ROOT / 'vcpkg.json').read_text(encoding='utf-8'))
        self.assertEqual(set(manifest['features']), {'snow-shot-lite'})
        self.assertEqual(manifest['dependencies'], [])
        ports = manifest['features']['snow-shot-lite']['dependencies']
        by_name = {p if isinstance(p, str) else p['name']: p for p in ports}
        self.assertEqual(set(by_name),
                         {'libpng', 'libjpeg-turbo', 'libwebp', 'lcms', 'opencv4', 'minizip-ng'})
        self.assertFalse(by_name['opencv4']['default-features'])
        self.assertEqual(by_name['opencv4']['features'], ['contrib', 'dnn', 'fs', 'intrinsics'])

    def test_presets(self):
        presets = json.loads((ROOT / 'CMakePresets.json').read_text(encoding='utf-8'))
        configs = {item['name']: item for item in presets['configurePresets']}
        builds = {item['name']: item for item in presets['buildPresets']}
        for configuration in ('Debug', 'Release'):
            name = 'snow-shot-lite-msvc-' + configuration.lower()
            build = builds['build-' + name]
            self.assertEqual(build['configurePreset'], name)
            self.assertEqual(build['configuration'], configuration)
            self.assertEqual(build['targets'], ['snow_shot_lite'])
            config = configs[name]
            cache = {}
            while config:
                cache = {**config['cacheVariables'], **cache}
                config = configs.get(config.get('inherits'))
            self.assertEqual(cache['VCPKG_MANIFEST_FEATURES'], 'snow-shot-lite')
            overlays = cache['VCPKG_OVERLAY_PORTS'].replace('${sourceDir}', str(ROOT)).split(';')
            self.assertEqual({Path(p).name for p in overlays}, {'minizip-ng', 'opencv4', 'zlib'})
            for port in overlays:
                self.assertTrue((Path(port) / 'portfile.cmake').is_file(), port)
            self.assertEqual(cache['SNOW_IMAGE_PROFILE'], 'lite')
            self.assertEqual(cache['SNOW_APPS_BUILD_SNOW_SHOT_LITE'], 'ON')
            self.assertEqual(cache['SNOW_SHOT_USE_PREBUILT_OCR_RUNTIME'], 'ON')
            for option in ('SNOW_APPS_BUILD_SNOW_SHOT', 'SNOW_APPS_BUILD_SNOW_SHOT_MINI',
                           'SNOW_SHOT_ENABLE_MCP', 'SNOW_APPS_BUILD_BENCHMARKS',
                           'SNOW_APPS_BUILD_DRAW_ENGINE_DEMO'):
                self.assertEqual(cache[option], 'OFF', option)
            self.assertTrue(cache['SNOW_APPS_API_BASE_URL'])
            self.assertTrue(cache['SNOW_APPS_FREE_TRANSLATION_API_BASE_URL'])

    def test_ffi_manifest(self):
        metadata = json.loads(subprocess.check_output([
            'cargo', 'metadata', '--manifest-path', 'snow_rust_ffi/Cargo.toml', '--offline',
            '--locked', '--format-version', '1', '--no-deps', '--no-default-features',
            '--features', 'selected-text,language-detection'], cwd=ROOT))
        self.assertEqual(Path(metadata['workspace_root']), ROOT / 'snow_rust_ffi')
        package, = metadata['packages']
        features = package['features']
        self.assertEqual(features['default'], [])
        self.assertEqual(set(features), {'default', 'perf-instrumentation',
                                         'selected-text', 'language-detection'})
        self.assertEqual(features['selected-text'], ['dep:snow-selected-text-c'])
        self.assertEqual(features['language-detection'], ['dep:snow-language-detection-c'])
        for dep in package['dependencies']:
            self.assertTrue((Path(dep['path']) / 'Cargo.toml').is_file(), dep['name'])
        self.assertEqual({d['name'] for d in package['dependencies'] if d['optional']},
                         {'snow-selected-text-c', 'snow-language-detection-c'})

    def test_workspace(self):
        metadata = json.loads(subprocess.check_output([
            'cargo', 'metadata', '--manifest-path', 'snow-crates/Cargo.toml', '--offline',
            '--locked', '--format-version', '1', '--no-deps'], cwd=ROOT))
        workspace = {p['name'] for p in metadata['packages']}
        for directory in ('snow-crates', 'snow_rust_ffi'):
            with (ROOT / directory / 'Cargo.lock').open('rb') as lock:
                packages = tomllib.load(lock)['package']
            local = {p['name'] for p in packages if 'source' not in p}
            if directory == 'snow-crates':
                self.assertEqual(local, workspace)
            else:
                self.assertEqual({name for name in local if not name.startswith('snow-draw-engine')},
                                 workspace | {'snow-shot-rust-ffi'})
        for package in metadata['packages']:
            for dep in package['dependencies']:
                if 'path' in dep:
                    self.assertTrue((Path(dep['path']) / 'Cargo.toml').is_file(), dep['name'])

    def test_transitive_links(self):
        fixture = ROOT / 'build/test-snow-shot-lite'
        fixture.mkdir(parents=True, exist_ok=True)
        (fixture / 'CMakeLists.txt').write_text("""
cmake_minimum_required(VERSION 4.2)
project(LiteContract LANGUAGES NONE)
list(APPEND CMAKE_MODULE_PATH "${ROOT}/cmake")
set(SNOW_APPS_BUILD_SNOW_SHOT_LITE ON)
set(SNOW_SHOT_USE_PREBUILT_OCR_RUNTIME ON)
set(SNOW_SHOT_OCR_ASSET_MANIFEST "${ROOT}/snow_shot/packaging/snow-shot-ocr-asset-manifest.json")
include(SnowOcrToolchain)
include(SnowShotLite)
add_library(snow_shot_lite INTERFACE)
add_library(shared INTERFACE)
add_library(test::shared ALIAS shared)
target_link_libraries(snow_shot_lite INTERFACE snow_shot_edition_lite "$<LINK_ONLY:test::shared>")
target_link_libraries(shared INTERFACE "$<$<CONFIG:Release>:${LINK}>")
snow_shot_assert_lite_build_contract(snow_shot_lite)
""", encoding='utf-8')
        for link in ('opencv_wechat_qrcode', 'PkgConfig::SNOW_SHOT_FFMPEG',
                     'crashpad::crashpad', 'snow_recording_c', 'snow-shot-updater-binary',
                     'snow_shot_mcp', 'snow_shot_microtex', 'snow_shot_cloud_settings_sync',
                     'snow_shot_collage_core', 'snow_shot_image_split', 'snow_ocr_process'):
            with self.subTest(link=link):
                result = subprocess.run(
                    ['cmake', '-S', str(fixture), '-B', str(fixture / 'out'),
                     f'-DROOT={ROOT.as_posix()}', f'-DLINK={link}'],
                    capture_output=True, encoding='utf-8', errors='replace')
                if link == 'opencv_wechat_qrcode':
                    self.assertEqual(result.returncode, 0, result.stderr)
                else:
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn(f'Forbidden Lite dependency {link}', result.stderr)


if __name__ == '__main__':
    unittest.main()
