@echo off
rem Lance purge-assistance.ps1, a garder dans le meme dossier. Windows demande un administrateur.
if not exist "%~dp0purge-assistance.ps1" (
  echo.
  echo   Il manque purge-assistance.ps1 : mettez les deux fichiers dans le meme dossier.
  echo   Dans un zip, faites d'abord un clic droit, puis "Extraire tout".
  echo.
  pause
  exit /b 1
)
fltmc >nul 2>&1
if errorlevel 1 (
  set "MOI=%~f0"
  powershell.exe -NoProfile -Command "Start-Process -FilePath $env:MOI -Verb RunAs"
  exit /b
)
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0purge-assistance.ps1"
pause
