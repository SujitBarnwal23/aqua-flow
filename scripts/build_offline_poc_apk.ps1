param(
    [switch]$Debug
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$appRoot = Join-Path $repoRoot 'mobile_poc_app'

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter is not installed or not available on PATH. Install Flutter SDK and Android SDK first.'
}

Set-Location $appRoot

if (-not (Test-Path (Join-Path $appRoot 'android'))) {
    Write-Host 'Android project files not found. Generating platform scaffolding...'
    flutter create --platforms=android .
}

flutter pub get

if ($Debug) {
    flutter build apk --debug
    Write-Host 'Debug APK: mobile_poc_app\build\app\outputs\flutter-apk\app-debug.apk'
} else {
    flutter build apk --release
    Write-Host 'Release APK: mobile_poc_app\build\app\outputs\flutter-apk\app-release.apk'
}
