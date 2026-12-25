# Builds official webrtc-audio-processing v2.1 (WebRTC M131) static libraries
# for Windows x64 MSVC so LilygoBox's windows/aec3/CMakeLists.txt can link them.
#
# Usage (from repository root):
#   .\tool\build_aec3.ps1

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$wapRoot = Join-Path $repoRoot 'third_party\webrtc-audio-processing'
$wapBuild = Join-Path $wapRoot 'build'

if (-not (Test-Path (Join-Path $wapRoot 'meson.build'))) {
  Write-Host 'Initializing submodule third_party/webrtc-audio-processing...'
  git -C $repoRoot submodule update --init --recursive third_party/webrtc-audio-processing
  if ($LASTEXITCODE -ne 0) {
    throw "Failed to initialize submodule: exit $LASTEXITCODE"
  }
}

$meson = $null
$mesonCmd = Get-Command meson -ErrorAction SilentlyContinue
if ($mesonCmd) {
  $meson = $mesonCmd.Source
} elseif (Test-Path 'C:\Program Files\Meson\meson.exe') {
  $meson = 'C:\Program Files\Meson\meson.exe'
}
if (-not $meson) {
  throw 'Meson not found. Install it via: winget install --id mesonbuild.meson -e'
}

$vswhere = 'C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe'
if (-not (Test-Path $vswhere)) {
  throw 'vswhere.exe not found. Please install Visual Studio 2022 with C++ Desktop workload.'
}
$vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vsPath) {
  throw 'Visual Studio C++ build tools not found.'
}
$vcvars = Join-Path $vsPath 'VC\Auxiliary\Build\vcvars64.bat'
if (-not (Test-Path $vcvars)) {
  throw "vcvars64.bat not found at $vcvars"
}

if (-not (Test-Path (Join-Path $wapBuild 'build.ninja'))) {
  Write-Host 'Configuring webrtc-audio-processing v2.1 (Release, static, /MD, C++20)...'
  cmd /c "`"$vcvars`" >nul && `"$meson`" setup `"$wapBuild`" `"$wapRoot`" --buildtype=release --default-library=static -Db_vscrt=md -Dcpp_std=c++20"
  if ($LASTEXITCODE -ne 0) {
    throw "Meson setup failed: exit $LASTEXITCODE"
  }
}

Write-Host 'Compiling webrtc-audio-processing v2.1...'
cmd /c "`"$vcvars`" >nul && `"$meson`" compile -C `"$wapBuild`""
if ($LASTEXITCODE -ne 0) {
  throw "Meson compile failed: exit $LASTEXITCODE"
}

$targetLib = Join-Path $wapBuild 'webrtc\modules\audio_processing\libwebrtc-audio-processing-2.a'
if (-not (Test-Path $targetLib)) {
  throw "Expected library not produced: $targetLib"
}
Write-Host "Done! Built: $targetLib"
