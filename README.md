# Snow Shot Lite

Snow Shot Lite is a minimalist Windows x64 fork of [Snow Shot](https://github.com/mg-chao/snow-shot) by mg-chao. It starts quietly in the system tray and keeps capture, annotation, and text tools close at hand.

## Included

- Capture a region, window, monitor, or polygon. Right-click to confirm a selection.
- Annotate screenshots, pick colors, pin images on screen, and capture scrolling content.
- Recognize text offline with bundled OCR models. Optionally run OCR as soon as you confirm a selection.
- Read QR codes, translate text, and adjust capture behavior in a smaller settings panel.

## Removed

Lite omits screen and audio recording, FFmpeg, screenshot history, MCP, the updater, Crashpad, accounts, and cloud sync. It also omits collage, image splitting, the global canvas, LaTeX and table recognition, and document conversion.

## Build on Windows

This repository distributes no prebuilt binaries. Start with a recursive checkout of the `lite` branch, Visual Studio 2026 with x64 C++ tools and the Windows SDK, CMake 4.2+, Rust 1.97.1, and Qt 6.12.0 for MSVC x64.

Run from the repository root in PowerShell with network access for dependencies and model downloads.

```powershell
.\scripts\bootstrap.ps1 -Lite
.\scripts\build.ps1 -Preset snow-shot-lite-msvc-release -Target snow_shot_lite
.\scripts\package-snow-shot-lite.ps1 -SkipBuild
```

Run `snow_shot_lite.exe` from `dist/snow-shot-lite-portable/`. Keep the bundled files alongside it.

## License

Snow Shot Lite is licensed under **GPL-3.0-or-later**. Upstream Snow Shot copyright © 2025–2026 mg-chao. See [component licenses](LICENSE.md), [copyright](snow_shot/COPYRIGHT), and [third-party notices](snow_shot/THIRD_PARTY_NOTICES.md).
