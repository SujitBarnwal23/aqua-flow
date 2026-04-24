$ErrorActionPreference = 'Stop'

$toolsRoot = Join-Path $env:USERPROFILE 'devtools'
$flutterZip = Join-Path $toolsRoot 'flutter_stable_windows.zip'
$flutterRoot = Join-Path $toolsRoot 'flutter_sdk'
$flutterHome = Join-Path $flutterRoot 'flutter'

if (-not (Test-Path $flutterZip)) {
    throw "Missing $flutterZip"
}

if (Test-Path $flutterRoot) {
    Remove-Item -Recurse -Force $flutterRoot
}

New-Item -ItemType Directory -Force -Path $flutterRoot | Out-Null
Expand-Archive -Path $flutterZip -DestinationPath $flutterRoot -Force

if (-not (Test-Path (Join-Path $flutterHome 'bin\flutter.bat'))) {
    throw 'Flutter extraction failed: flutter.bat not found.'
}

[Environment]::SetEnvironmentVariable('FLUTTER_HOME', $flutterHome, 'User')
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$flutterBin = Join-Path $flutterHome 'bin'
if ($userPath -notlike "*$flutterBin*") {
    [Environment]::SetEnvironmentVariable('Path', "$userPath;$flutterBin", 'User')
}

Write-Output "FLUTTER_HOME=$flutterHome"
& (Join-Path $flutterHome 'bin\flutter.bat') --version
