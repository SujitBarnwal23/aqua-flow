$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot

Write-Host "Starting logic_service on http://0.0.0.0:8001"
Start-Process powershell -ArgumentList @(
  '-NoExit',
  '-Command',
  "Set-Location '$root/logic_service'; & '$root/.venv/Scripts/python.exe' -m uvicorn app.main:app --host 0.0.0.0 --port 8001"
)

Write-Host "Starting api_gateway on http://0.0.0.0:8080"
Start-Process powershell -ArgumentList @(
  '-NoExit',
  '-Command',
  "Set-Location '$root/api_gateway'; npm install; npm run dev"
)

Write-Host "Both services launched in new terminals."
Write-Host "Use your PC LAN IP with port 8080 from Android (example: http://192.168.1.25:8080/healthz)."
