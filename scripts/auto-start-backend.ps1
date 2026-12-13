$ErrorActionPreference = 'SilentlyContinue'

$port5000 = Get-NetTCPConnection -State Listen -LocalPort 5000
if (-not $port5000) {
    Start-Process -FilePath "node" -ArgumentList "index.js" -WorkingDirectory "C:\mindtwin\backend" -WindowStyle Hidden
}

$port8000 = Get-NetTCPConnection -State Listen -LocalPort 8000
if (-not $port8000) {
    Start-Process -FilePath "C:\mindtwin\.venv\Scripts\uvicorn.exe" -ArgumentList "main:app --host 127.0.0.1 --port 8000" -WorkingDirectory "C:\mindtwin\ml_service" -WindowStyle Hidden
}
