@echo off
rem Uruchamia Roblox Live bez okna konsoli.
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "CH=%SystemRoot%\System32\conhost.exe"
if not exist "%CH%" goto plain
start "" "%CH%" --headless "%PS%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0RobloxLive.ps1" -Bg
goto :eof
:plain
start "" "%PS%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0RobloxLive.ps1"
