$ErrorActionPreference = 'Stop'

$toolsRoot = Join-Path $env:USERPROFILE 'devtools'
$sdkRoot = Join-Path $toolsRoot 'android-sdk'
$cmdZip = Join-Path $toolsRoot 'android_cmdline_tools.zip'
$ptZip = Join-Path $toolsRoot 'android_platform_tools.zip'

if (-not (Test-Path $cmdZip)) {
    throw "Missing $cmdZip"
}
if (-not (Test-Path $ptZip)) {
    throw "Missing $ptZip"
}

if (Test-Path $sdkRoot) {
    Remove-Item -Recurse -Force $sdkRoot
}

New-Item -ItemType Directory -Force -Path $sdkRoot | Out-Null

$cmdDest = Join-Path $sdkRoot 'cmdline-tools'
New-Item -ItemType Directory -Force -Path $cmdDest | Out-Null

Expand-Archive -Path $cmdZip -DestinationPath $cmdDest -Force
Move-Item -Path (Join-Path $cmdDest 'cmdline-tools') -Destination (Join-Path $cmdDest 'latest')
Expand-Archive -Path $ptZip -DestinationPath $sdkRoot -Force

[Environment]::SetEnvironmentVariable('ANDROID_SDK_ROOT', $sdkRoot, 'User')
[Environment]::SetEnvironmentVariable('ANDROID_HOME', $sdkRoot, 'User')

$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$entries = @(
    "$sdkRoot\platform-tools",
    "$sdkRoot\cmdline-tools\latest\bin"
)
foreach ($entry in $entries) {
    if ($userPath -notlike "*$entry*") {
        $userPath = "$userPath;$entry"
    }
}
[Environment]::SetEnvironmentVariable('Path', $userPath, 'User')

Write-Output "ANDROID_SDK_ROOT=$sdkRoot"
Write-Output "Installed cmdline-tools and platform-tools"
