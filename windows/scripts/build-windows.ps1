<#
.SYNOPSIS
    Builds and tests the CrossDesk Windows companion application (CrossDesk.exe).

.DESCRIPTION
    Runs unit tests in CrossDesk.Core.Tests, publishes CrossDesk.Windows as CrossDesk.exe,
    and ensures StereoCheck.wav is bundled alongside the output binary when available.

.EXAMPLE
    .\windows\scripts\build-windows.ps1
    .\windows\scripts\build-windows.ps1 -Configuration Release -Runtime win-x64
#>

[CmdletBinding()]
param(
    [ValidateSet("Debug", "Release")]
    [string]$Configuration = "Release",

    [string]$Runtime = "win-x64",

    [switch]$SelfContained,

    [switch]$SkipTests,

    [string]$OutputDir = ""
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$windowsDir = Split-Path -Parent $scriptDir
$repoRoot = Split-Path -Parent $windowsDir
$solutionPath = Join-Path $windowsDir "CrossDesk.sln"
$appProjectPath = Join-Path $windowsDir "src\CrossDesk.Windows\CrossDesk.Windows.csproj"

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $OutputDir = Join-Path $windowsDir "dist\$Runtime"
}

if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    throw "The .NET 8 SDK ('dotnet') was not found on PATH. Install .NET 8 SDK and try again."
}

Write-Host "==> CrossDesk Windows Build ($Configuration / $Runtime)" -ForegroundColor Cyan

if (-not $SkipTests) {
    Write-Host "==> Running CrossDesk.Core unit tests..." -ForegroundColor Cyan
    & dotnet test $solutionPath -c $Configuration --nologo
    if ($LASTEXITCODE -ne 0) {
        throw "dotnet test failed with exit code $LASTEXITCODE."
    }
}

Write-Host "==> Publishing CrossDesk.Windows -> $OutputDir" -ForegroundColor Cyan
$selfContainedArg = if ($SelfContained) { "true" } else { "false" }
& dotnet publish $appProjectPath `
    -c $Configuration `
    -r $Runtime `
    --self-contained $selfContainedArg `
    -o $OutputDir `
    --nologo
if ($LASTEXITCODE -ne 0) {
    throw "dotnet publish failed with exit code $LASTEXITCODE."
}

# Bundle StereoCheck.wav if already generated or generate via Python tool if available
$wavOut = Join-Path $OutputDir "StereoCheck.wav"
$repoWav = Join-Path $windowsDir "StereoCheck.wav"
$generator = Join-Path $repoRoot "tools\generate-stereo-check.py"

if (Test-Path $repoWav) {
    Copy-Item -Path $repoWav -Destination $wavOut -Force
    Write-Host "==> Copied StereoCheck.wav into publish directory." -ForegroundColor Green
} elseif (Test-Path $generator) {
    $pythonCmd = Get-Command python3 -ErrorAction SilentlyContinue
    if (-not $pythonCmd) {
        $pythonCmd = Get-Command python -ErrorAction SilentlyContinue
    }
    if ($pythonCmd) {
        Write-Host "==> Generating StereoCheck.wav via tools/generate-stereo-check.py..." -ForegroundColor Cyan
        & $pythonCmd.Source $generator --out $wavOut
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Failed to generate StereoCheck.wav (exit code $LASTEXITCODE); continuing without test tone."
        }
    }
}

$exePath = Join-Path $OutputDir "CrossDesk.exe"
if (-not (Test-Path $exePath)) {
    throw "Expected output binary not found at $exePath."
}

Write-Host ""
Write-Host "Build succeeded!" -ForegroundColor Green
Write-Host "  Executable : $exePath"
Write-Host "  Next step  : Run .\windows\scripts\pair-windows.ps1 to create and exchange mutual-TLS certificates."
