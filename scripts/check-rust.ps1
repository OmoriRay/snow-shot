[CmdletBinding()]
param(
    [switch]$Fix,
    [string[]]$Workspace = @(),
    [string[]]$Package = @()
)

$ErrorActionPreference = "Stop"
$workspaceRoot = Split-Path -Parent $PSScriptRoot

$rustWorkspaces = @(
    (Join-Path $workspaceRoot "snow-crates"),
    (Join-Path $workspaceRoot "snow_draw_engine_qt"),
    (Join-Path $workspaceRoot "snow_rust_ffi")
)

if ($Workspace.Count -gt 0) {
    $rustWorkspaces = @($Workspace | ForEach-Object { (Resolve-Path (Join-Path $workspaceRoot $_)).Path })
}
foreach ($rustWorkspace in $rustWorkspaces) {
    Push-Location $rustWorkspace
    try {
        $selection = @('--workspace')
        $format = @('--all')
        if ($Package.Count -gt 0) {
            $selection = @($Package | ForEach-Object { '-p'; $_ })
            $format = $selection
        }
        $formatOptions = if ($Fix) { @() } else { @('--', '--check') }
        & cargo fmt @format @formatOptions
        if ($LASTEXITCODE -ne 0) { throw "rustfmt failed in $rustWorkspace" }
        & cargo check @selection --all-targets --all-features
        if ($LASTEXITCODE -ne 0) { throw "cargo check failed in $rustWorkspace" }
        & cargo clippy @selection --all-targets --all-features -- -D warnings
        if ($LASTEXITCODE -ne 0) { throw "Clippy failed in $rustWorkspace" }
    } finally { Pop-Location }
}
