$ErrorActionPreference = 'Continue'

Write-Host "Checking Flutter / Android tools..." -ForegroundColor Cyan

Write-Host "\n[flutter --version]"
flutter --version

Write-Host "\n[adb version]"
adb version

Write-Host "\n[flutter doctor -v]"
flutter doctor -v

Write-Host "\nDone. Resolve any red errors before running mobile_runner."
