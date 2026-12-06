# Windows: sunucuyu baslatir (yalniz 127.0.0.1, KVKK). Tarayici: http://127.0.0.1:8000
Set-Location (Split-Path -Parent $PSScriptRoot)
$port = if ($env:PORT) { $env:PORT } else { 8000 }
.\.venv\Scripts\python.exe -m uvicorn backend.app.main:app --host 127.0.0.1 --port $port
