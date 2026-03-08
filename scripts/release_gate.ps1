$ErrorActionPreference = 'Stop'

Write-Host "[Gate] Running logic_service tests"
Set-Location "$PSScriptRoot\..\logic_service"
& "..\.venv\Scripts\python.exe" -m pytest

Write-Host "[Gate] Running api_gateway lint + tests"
Set-Location "$PSScriptRoot\..\api_gateway"
npm run lint
npm test

Write-Host "[Gate] Running mobile_client tests"
Set-Location "$PSScriptRoot\..\mobile_client"
& "..\tools\dart-sdk-local\dart-sdk\bin\dart.exe" test

Write-Host "[Gate] Completed"
