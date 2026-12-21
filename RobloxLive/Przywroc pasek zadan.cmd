@echo off
rem Przywraca systemowy pasek zadan Windows, gdyby Roblox Live go schowal i nie oddal.
rem Restores the Windows taskbar if Roblox Live hid it and did not bring it back.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0restore-taskbar.ps1"
