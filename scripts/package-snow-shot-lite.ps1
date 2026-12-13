# Run with -SkipBuild -SkipDownload to package an existing Release tree entirely offline.
[CmdletBinding()]
param(
    [string]$BuildDir = 'build/snow-shot-lite-msvc-release',
    [string]$OutputDir = 'dist/snow-shot-lite-portable',
    [switch]$SkipBuild,
    [switch]$SkipDownload
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'snow-build-environment.ps1')
$preset = 'snow-shot-lite-msvc-release'
$target = Get-SnowWindowsTarget -Preset $preset
$qt = Join-Path $SnowRepoRoot ".tools/qt/$SnowQtVersion/msvc2022_64"
$cache = Join-Path $SnowRepoRoot 'artifacts'
$utf8 = [Text.UTF8Encoding]::new($false)

function Resolve-PackagePath([string]$Path) {
    if (-not [IO.Path]::IsPathRooted($Path)) { $Path = Join-Path $SnowRepoRoot $Path }
    return [IO.Path]::GetFullPath($Path).TrimEnd('\')
}

function Assert-Asset($Path, $File) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing asset: $Path" }
    if ((Get-Item -LiteralPath $Path).Length -ne $File.size -or
        (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $File.sha256) {
        throw "Size or SHA-256 mismatch: $Path"
    }
    if ($File -is [hashtable] -and
        (Get-FileHash -LiteralPath $Path -Algorithm SHA512).Hash -ne $File.sha512) {
        throw "SHA-512 mismatch: $Path"
    }
}

function Get-PinnedAsset($Directory, $File) {
    $path = Join-Path $Directory $File.name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        if ($SkipDownload) { throw "Missing offline asset: $path" }
        [IO.Directory]::CreateDirectory($Directory) | Out-Null
        $partial = "$path.$([guid]::NewGuid()).partial"
        try {
            Write-Host "Downloading $($File.name)"
            $headers = @{}
            if ($File.url -like 'https://www.modelscope.cn/*') {
                $headers.Referer = 'https://www.modelscope.cn/'
            }
            Invoke-WebRequest -UseBasicParsing -Uri $File.url -Headers $headers -OutFile $partial -TimeoutSec 600
            Assert-Asset $partial $File
            [IO.File]::Move($partial, $path)
        } finally {
            [IO.File]::Delete($partial)
        }
    }
    Assert-Asset $path $File
    return $path
}

# CMake pins SHA-512. Also pin the SHA-256 digests of those same four payloads.
$qrSource = Get-Content -LiteralPath (Join-Path $SnowRepoRoot 'cmake/FetchSnowShotQrModels.cmake') -Raw
if ($qrSource -notmatch 'set\(_base_url "(https://[^"]+)"\)') { throw 'Missing QR base URL.' }
$qrUrl = $Matches[1]
$qrFiles = @(
    @{ name='detect.caffemodel'; size=965430; sha256='cc49b8c9babaf45f3037610fe499df38c8819ebda29e90ca9f2e33270f6ef809' }
    @{ name='detect.prototxt'; size=42656; sha256='e8acfc395caf443a47f15686a9b9207b36cb8f7e6ceb8fbaf6466665e68a9466' }
    @{ name='sr.caffemodel'; size=23929; sha256='e5d36889d8e6ef2f1c1f515f807cec03979320ac81792cd8fb927c31fd658ae3' }
    @{ name='sr.prototxt'; size=5984; sha256='8ae41acba97e8b4a8e741ee350481e49b8e01d787193f470a4c95ee1c02d5b61' }
)
foreach ($file in $qrFiles) {
    if ($qrSource -notmatch ('"' + [regex]::Escape($file.name) + '\|([a-f0-9]{128})"')) {
        throw "Missing QR pin for $($file.name)"
    }
    $file.sha512 = $Matches[1]
    $file.url = "$qrUrl/$($file.name)"
}

$manifestPath = Join-Path $SnowRepoRoot 'snow_shot/packaging/snow-shot-ocr-asset-manifest.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$runtime = $manifest.runtime
$small = @($manifest.models | Where-Object type -CEQ 'small')
$paragraph = $manifest.paragraph_model
if ($manifest.schema -ne 2 -or $manifest.default_model -cne 'small' -or
    $runtime.platform -cne 'windows-x64' -or $runtime.files.Count -ne 2 -or
    $runtime.files.name -cnotcontains "snow-ocr-process-$($runtime.version)-windows-x64.exe" -or
    $runtime.files.name -cnotcontains 'runtime-manifest.json' -or
    $small.Count -ne 1 -or $small[0].id -cnotlike 'ppocrv6-small-*' -or
    $small[0].files.Count -ne 3 -or $paragraph.id -cnotlike 'line2para-*' -or
    $paragraph.files.Count -ne 1) { throw 'Invalid Lite OCR asset manifest.' }
$small = $small[0]
foreach ($name in $small.detector, $small.recognizer, $small.dictionary) {
    if ($small.files.name -cnotcontains $name) { throw "Missing Small model pin: $name" }
}

$BuildDir = Resolve-PackagePath $BuildDir
$OutputDir = Resolve-PackagePath $OutputDir
$release = Join-Path $BuildDir 'snow_shot/Release'
$shutter = 'audios/camera_shutter.mp3'
$licenses = @('LICENSE.md', 'snow_shot/COPYRIGHT', 'snow_shot/THIRD_PARTY_NOTICES.md')
$qrCache = Join-Path $cache 'qr-models-wechat'
$env:Qt6_DIR = Join-Path $qt 'lib/cmake/Qt6'
if (-not $SkipBuild) {
    # Configure and POST_BUILD fetch assets themselves. Require cache hits before either runs offline.
    if ($SkipDownload) {
        foreach ($file in $qrFiles) { $null = Get-PinnedAsset $qrCache $file }
        $null = Get-PinnedAsset $cache $runtime.archive
        foreach ($model in $small, $paragraph) {
            foreach ($file in $model.files) {
                $null = Get-PinnedAsset (Join-Path $cache "ocr-models-$($model.id)") $file
            }
        }
        $env:CARGO_NET_OFFLINE = 'true'
    }
    $null = Set-SnowBuildEnvironment -Preset $preset
    $configure = @(Get-SnowConfigureArguments -Preset $preset -BuildDirectory $BuildDir)
    if ($SkipDownload) { $configure += '-DVCPKG_MANIFEST_INSTALL=OFF' }
    & cmake @configure "-DQt6_DIR=$env:Qt6_DIR"
    if ($LASTEXITCODE) { throw 'Lite Release configuration failed.' }
    & cmake --build $BuildDir --config Release --target snow_shot_lite --parallel
    if ($LASTEXITCODE) { throw 'Lite Release build failed.' }
} else {
    $null = Add-SnowMsvcToolsToPath -Architecture x64
    $null = Set-SnowQtEnvironment -Preset $preset -Qt6Dir $env:Qt6_DIR
}

function Install-LiteBinaries {
    $exe = Join-Path $stage 'snow_shot_lite.exe'
    Copy-Item -LiteralPath (Join-Path $release 'snow_shot_lite.exe') -Destination $exe
    $backends = @(Get-ChildItem -LiteralPath $release -File -Filter 'snow_shot_*backend.dll')
    if (-not ($backends | Where-Object Name -EQ 'snow_shot_qr_backend.dll')) {
        throw "Missing snow_shot_qr_backend.dll in $release"
    }
    $roots = @($exe)
    foreach ($backend in $backends) {
        Copy-Item -LiteralPath $backend.FullName -Destination $stage
        $roots += Join-Path $stage $backend.Name
    }
    # snow_shot_add_translations embeds the application catalogs under :/i18n.
    & (Join-Path $qt 'bin/windeployqt.exe') --release --no-translations --no-opengl-sw `
        --no-system-d3d-compiler --no-compiler-runtime @roots
    if ($LASTEXITCODE) { throw 'windeployqt failed.' }

    # Follow PE imports, including plugins and dynamically loaded backends. Never search PATH.
    $bin = Join-Path $target.InstalledRoot "$($target.Triplet)/bin"
    $crt = Get-ChildItem "$env:VCINSTALLDIR/Redist/MSVC/*/x64/Microsoft.VC*.CRT" -Directory |
        Sort-Object { [version]$_.Parent.Parent.Name } -Descending | Select-Object -First 1
    $pending = [Collections.Generic.Queue[string]]::new()
    Get-ChildItem -LiteralPath $stage -Recurse -File | Where-Object Extension -In '.exe','.dll' |
        ForEach-Object { $pending.Enqueue($_.FullName) }
    while ($pending.Count) {
        $binary = $pending.Dequeue()
        if ((Get-SnowPeMachine $binary) -ne $target.PeMachine) { throw "Expected x64: $binary" }
        $imports = & dumpbin.exe /nologo /dependents $binary
        if ($LASTEXITCODE) { throw "Cannot inspect imports: $binary" }
        foreach ($line in $imports) {
            if ($line -notmatch '^\s+([\w.+-]+\.dll)\s*$') { continue }
            $name = $Matches[1]
            $dest = Join-Path $stage $name
            if (Test-Path -LiteralPath $dest -PathType Leaf) { continue }
            if ($name -match '^(api-ms-|ext-ms-)') { continue }
            $source = Join-Path $bin $name
            if ($name -match '^(msvcp|vcruntime|concrt|vccorlib)\d') {
                $source = Join-Path $crt.FullName $name
            } elseif (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
                if ($name -notmatch '^(Qt6|snow_shot_|ucrtbased|libpng|libwebp|libsharpyuv|jpeg|turbojpeg|lcms|zlib|minizip|opencv)' -and
                    (Test-Path -LiteralPath (Join-Path ([Environment]::SystemDirectory) $name))) {
                    continue
                }
                throw "Unresolved dependency $name in $binary"
            }
            Copy-Item -LiteralPath $source -Destination $dest
            $pending.Enqueue($dest)
        }
    }
    [IO.File]::WriteAllText((Join-Path $stage '__lite_data_directory'), 'portable', $utf8)
}

function Install-LiteAssets {
    [IO.Directory]::CreateDirectory((Join-Path $stage 'audios')) | Out-Null
    Copy-Item -LiteralPath (Join-Path $release $shutter) -Destination (Join-Path $stage $shutter)
    $licenseDir = Join-Path $stage 'licenses'
    [IO.Directory]::CreateDirectory($licenseDir) | Out-Null
    foreach ($license in $licenses) {
        Copy-Item -LiteralPath (Join-Path $SnowRepoRoot $license) -Destination $licenseDir
    }
    [IO.Directory]::CreateDirectory($qr) | Out-Null
    foreach ($file in $qrFiles) {
        $source = Join-Path $release "assets/qrcode/$($file.name)"
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            $source = Get-PinnedAsset $qrCache $file
        }
        Copy-Item -LiteralPath $source -Destination $qr
    }
    foreach ($component in $components) {
        $dest = Join-Path $ocr $component.path
        [IO.Directory]::CreateDirectory($dest) | Out-Null
        $built = Join-Path $release "assets/ocr/$($component.path)"
        $missing = @($component.files | Where-Object {
            -not (Test-Path -LiteralPath (Join-Path $built $_.name) -PathType Leaf)
        })
        if ($component.id -eq $runtime.version -and $missing.Count) {
            $archive = Get-PinnedAsset $cache $runtime.archive
            Expand-Archive -LiteralPath $archive -DestinationPath $dest
        }
        foreach ($file in $component.files) {
            $source = Join-Path $built $file.name
            if (Test-Path -LiteralPath $source -PathType Leaf) {
                Copy-Item -LiteralPath $source -Destination $dest -Force
            } elseif ($component.id -ne $runtime.version) {
                $source = Get-PinnedAsset (Join-Path $cache "ocr-models-$($component.id)") $file
                Copy-Item -LiteralPath $source -Destination $dest
            }
            Assert-Asset (Join-Path $dest $file.name) $file
        }
        $marker = @{schema=1; component=$component.id} | ConvertTo-Json -Compress
        [IO.File]::WriteAllText((Join-Path $dest '.complete.json'), $marker, $utf8)
    }
    Copy-Item -LiteralPath $manifestPath -Destination (Join-Path $ocr 'asset-manifest.json')
}

function Assert-LitePackage {
    foreach ($name in 'snow_shot_lite.exe','snow_shot_qr_backend.dll','Qt6Core.dll','platforms/qwindows.dll') {
        if (-not (Test-Path -LiteralPath (Join-Path $stage $name) -PathType Leaf)) {
            throw "Missing required package file: $name"
        }
    }
    if ([IO.File]::ReadAllText((Join-Path $stage '__lite_data_directory')) -cne 'portable') {
        throw 'Invalid portable marker.'
    }
    if ((Get-FileHash -LiteralPath (Join-Path $stage $shutter)).Hash -ne
        (Get-FileHash -LiteralPath (Join-Path $SnowRepoRoot "snow_shot/resources/$shutter")).Hash) {
        throw 'Camera shutter audio mismatch.'
    }
    foreach ($license in $licenses) {
        $copy = Join-Path $stage "licenses/$([IO.Path]::GetFileName($license))"
        if ((Get-FileHash -LiteralPath $copy).Hash -ne
            (Get-FileHash -LiteralPath (Join-Path $SnowRepoRoot $license)).Hash) {
            throw "License mismatch: $license"
        }
    }
    foreach ($file in $qrFiles) { Assert-Asset (Join-Path $qr $file.name) $file }
    if ((Get-FileHash -LiteralPath (Join-Path $ocr 'asset-manifest.json')).Hash -ne
        (Get-FileHash -LiteralPath $manifestPath).Hash) { throw 'OCR manifest mismatch.' }
    foreach ($component in $components) {
        $dir = Join-Path $ocr $component.path
        $marker = Get-Content -LiteralPath (Join-Path $dir '.complete.json') -Raw | ConvertFrom-Json
        if ($marker.schema -ne 1 -or $marker.component -cne $component.id) {
            throw "Invalid completion marker in $dir"
        }
        foreach ($file in $component.files) { Assert-Asset (Join-Path $dir $file.name) $file }
    }
    $files = Get-ChildItem -LiteralPath $stage -Force -Recurse -File
    foreach ($file in $files) {
        # Release TLS plugins and Snow Shot backends legitimately end in "backend.dll".
        if ($file.Name -match '^snow-shot-(mini-)?(updater|mcp)|crashpad|avcodec|avformat|avutil|swscale|swresample|ffmpeg|^av\w*\.dll$' -or
            ($file.Name -like '*d.dll' -and $file.Name -notmatch '(backend|^qdirect2d)\.dll$')) {
            throw "Forbidden Lite file: $($file.FullName)"
        }
    }
    $total = ($files | Measure-Object Length -Sum).Sum
    $ocrBytes = (Get-ChildItem -LiteralPath $ocr -Recurse -Force -File | Measure-Object Length -Sum).Sum
    $qrBytes = (Get-ChildItem -LiteralPath $qr -Recurse -Force -File | Measure-Object Length -Sum).Sum
    $sizes = [ordered]@{
        'App+Qt+DLLs' = $total - $ocrBytes - $qrBytes
        'OCR assets' = $ocrBytes
        'QR models' = $qrBytes
        'Total' = $total
    }
    $sizes.GetEnumerator() | Format-Table @{Label='Component'; Expression={$_.Key}},
        @{Label='MB'; Expression={$_.Value / 1MB}; FormatString='N2'}
}

if (Test-Path -LiteralPath $OutputDir) {
    if (-not (Test-Path -LiteralPath $OutputDir -PathType Container) -or
        (Get-ChildItem -LiteralPath $OutputDir -Force)) {
        throw "Choose an empty output directory: $OutputDir"
    }
}
$stage = "$OutputDir.stage-$([guid]::NewGuid())"
$ocr = Join-Path $stage 'assets/ocr'
$qr = Join-Path $stage 'assets/qrcode'
$components = @(
    @{id=$runtime.version; path="runtimes/$($runtime.version)/$($runtime.platform)"; files=$runtime.files}
    @{id=$small.id; path="models/$($small.id)"; files=$small.files}
    @{id=$paragraph.id; path="models/$($paragraph.id)"; files=$paragraph.files}
)
[IO.Directory]::CreateDirectory($stage) | Out-Null
try {
    Install-LiteBinaries
    Install-LiteAssets
    Assert-LitePackage
    if ([IO.Directory]::Exists($OutputDir)) { [IO.Directory]::Delete($OutputDir) }
    [IO.Directory]::Move($stage, $OutputDir)
    Write-Host "Portable package: $OutputDir"
} finally {
    if ([IO.Directory]::Exists($stage)) { [IO.Directory]::Delete($stage, $true) }
}
