param(
    [ValidateRange(1024, 65535)]
    [int]$Port = 8081,
    [ValidateSet('chrome', 'edge', 'web-server')]
    [string]$Device = 'chrome',
    [string]$FlutterSdk
)

$ErrorActionPreference = 'Stop'

if ($FlutterSdk) {
    $flutterCommand = Join-Path $FlutterSdk 'bin/flutter.bat'
} else {
    $localFlutter = Join-Path $PSScriptRoot '../.flutter-sdk-3.50/flutter/bin/flutter.bat'
    $installedFlutter = Get-Command flutter -ErrorAction SilentlyContinue
    if ($installedFlutter) {
        $flutterCommand = $installedFlutter.Source
    } elseif (Test-Path -LiteralPath $localFlutter) {
        $flutterCommand = (Resolve-Path -LiteralPath $localFlutter).Path
    } else {
        throw 'Flutter SDK not found. Install Flutter or pass -FlutterSdk.'
    }
}

if (-not (Test-Path -LiteralPath $flutterCommand)) {
    throw "Flutter SDK not found: $flutterCommand"
}
$versionOutput = & $flutterCommand --version --machine
if ($LASTEXITCODE -ne 0) { throw 'Cannot read Flutter SDK version.' }
$sdkVersion = ($versionOutput -join "`n") | ConvertFrom-Json
$dartVersion = [version]([regex]::Match($sdkVersion.dartSdkVersion, '^\d+\.\d+\.\d+').Value)
if ($dartVersion -lt [version]'3.12.0') {
    throw "This dependency lockfile needs Dart 3.12+. Selected Flutter $($sdkVersion.frameworkVersion) has Dart $dartVersion. Pass -FlutterSdk with a compatible SDK directory."
}

Write-Host "Using Flutter $($sdkVersion.frameworkVersion), Dart $($sdkVersion.dartSdkVersion)"
Push-Location (Join-Path $PSScriptRoot 'flutter_application_1')
try {
    & $flutterCommand run -d $Device --web-hostname localhost --web-port $Port
    if ($LASTEXITCODE -ne 0) { throw "Flutter exited with code $LASTEXITCODE." }
} finally {
    Pop-Location
}
