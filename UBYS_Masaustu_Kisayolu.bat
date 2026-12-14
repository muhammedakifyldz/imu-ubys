@echo off
chcp 65001 >nul
cd /d "%~dp0"
rem Masaüstüne uygulama simgeli "İMÜ ÜBYS" kısayolu ekler.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\masaustu_kisayolu.ps1"
pause
