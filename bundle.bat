@echo off
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -Filter '*.lua' | Where-Object Name -ne 'json.lua' | ForEach-Object { [Environment]::NewLine + '==================== ' + $_.Name + ' ====================' + [Environment]::NewLine; Get-Content $_.FullName -Raw -Encoding utf8 } | Out-File -FilePath 'project_code.txt' -Encoding utf8"
echo Done! Updated project_code.txt
pause