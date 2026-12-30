param(
    [string]$IsccPath,
    [string]$FlutterPath = 'flutter',
    [ValidateSet('alpha', 'beta', 'stable')]
    [string]$ReleaseChannel = 'stable',
    [string]$ReleaseVersion,
    [switch]$SkipFlutterBuild,
    [switch]$SkipAec3
)

$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Push-Location $projectRoot
try {
    if (-not $IsccPath) {
        $compiler = Get-Command ISCC.exe -ErrorAction SilentlyContinue
        if ($compiler) { $IsccPath = $compiler.Source }
        else {
            $candidates = @(
                "$env:ProgramFiles\Inno Setup 7\ISCC.exe",
                "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe"
            )
            $IsccPath = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        }
    }
    if (-not $IsccPath -or -not (Test-Path -LiteralPath $IsccPath)) {
        throw 'Install Inno Setup 7 or pass -IsccPath with the path to ISCC.exe.'
    }
    $versionLine = Get-Content -LiteralPath 'pubspec.yaml' | Where-Object { $_ -match '^version:\s*' } | Select-Object -First 1
    $baseVersion = ($versionLine -replace '^version:\s*', '').Trim() -replace '\+.*$', ''
    if ($baseVersion -notmatch '^\d+\.\d+\.\d+$') { throw 'Expected a numeric major.minor.patch version in pubspec.yaml.' }
    $appVersion = $ReleaseVersion
    if (-not $appVersion) {
        $appVersion = if ($ReleaseChannel -eq 'stable') { $baseVersion } else { "$baseVersion-$ReleaseChannel.1" }
    }
    $versionMatch = [regex]::Match($appVersion, '^\d+\.\d+\.\d+(?:-(alpha|beta)\.\d+)?$')
    if (-not $versionMatch.Success) { throw 'ReleaseVersion must follow major.minor.patch[-alpha.N|-beta.N].' }
    $versionChannel = if ($versionMatch.Groups[1].Success) { $versionMatch.Groups[1].Value } else { 'stable' }
    if ($versionChannel -ne $ReleaseChannel) { throw 'ReleaseVersion suffix must match ReleaseChannel.' }
    $aec3StaticLib = Join-Path $projectRoot 'third_party\webrtc-audio-processing\build\webrtc\modules\audio_processing\libwebrtc-audio-processing-2.a'
    if (-not $SkipFlutterBuild -and -not $SkipAec3 -and -not (Test-Path -LiteralPath $aec3StaticLib)) {
        Write-Host 'Prebuilt webrtc-audio-processing v2.1 not found; running tool\build_aec3.ps1...'
        & (Join-Path $projectRoot 'tool\build_aec3.ps1')
        if ($LASTEXITCODE -ne 0) { throw 'AEC3 static library build failed.' }
    }
    $releaseDir = Join-Path $projectRoot 'build\windows\x64\runner\Release'
    if (-not $SkipFlutterBuild) {
        # Clear stale asset and release outputs (e.g. debug kernel_blob.bin) while keeping C++ build caches.
        foreach ($staleDir in @((Join-Path $projectRoot 'build\flutter_assets'), $releaseDir)) {
            if (Test-Path -LiteralPath $staleDir) {
                Remove-Item -LiteralPath $staleDir -Recurse -Force
            }
        }
        & $FlutterPath build windows --release `
            "--dart-define=LILYGOBOX_RELEASE_CHANNEL=$ReleaseChannel" `
            "--dart-define=LILYGOBOX_RELEASE_VERSION=$appVersion"
        if ($LASTEXITCODE -ne 0) { throw 'Flutter release build failed.' }
    }
    $required = @('lilygobox-windows-x64.exe', 'flutter_windows.dll', 'data\icudtl.dat', 'data\flutter_assets')
    if (-not $SkipAec3) {
        $required += 'lilygo_aec3.dll'
    }
    foreach ($item in $required) {
        if (-not (Test-Path -LiteralPath (Join-Path $releaseDir $item))) {
            throw "Release output is incomplete: $item"
        }
    }
    $licenseText = Get-Content -LiteralPath 'LICENSE' -Raw
    $licenseParagraphs = [regex]::Split($licenseText.Trim(), '\r?\n\s*\r?\n')
    $rtfParagraphs = foreach ($paragraph in $licenseParagraphs) {
        $text = ($paragraph.Trim() -replace '\s+', ' ')
        $escapedText = $text.Replace('\', '\\').Replace('{', '\{').Replace('}', '\}')
        if ($text -eq 'GNU AFFERO GENERAL PUBLIC LICENSE Version 3, 19 November 2007') {
            '\pard\qc\sb0\sa180\b GNU AFFERO GENERAL PUBLIC LICENSE\b0\line Version 3, 19 November 2007\par'
        } elseif ($text -in @('Preamble', 'TERMS AND CONDITIONS', 'END OF TERMS AND CONDITIONS', 'How to Apply These Terms to Your New Programs')) {
            "\pard\qc\sb180\sa180\b $escapedText\b0\par"
        } else {
            "\pard\ql\sb0\sa140 $escapedText\par"
        }
    }
    $installerDir = Join-Path $projectRoot 'build\installer'
    New-Item -ItemType Directory -Path $installerDir -Force | Out-Null
    $licenseRtf = '{\rtf1\ansi\deff0{\fonttbl{\f0 Segoe UI;}}\f0\fs20 ' + ($rtfParagraphs -join "`r`n") + '}'
    Set-Content -LiteralPath (Join-Path $installerDir 'LICENSE.rtf') -Value $licenseRtf -Encoding ascii
    & $IsccPath "/DAppVersion=$appVersion" "/DReleaseDir=$releaseDir" (Join-Path $PSScriptRoot 'lilygobox.iss')
    if ($LASTEXITCODE -ne 0) { throw 'Inno Setup compilation failed.' }
} finally {
    Pop-Location
}
