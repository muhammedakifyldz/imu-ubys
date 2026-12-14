@echo off
chcp 65001 >nul
cd /d "%~dp0.."
rem Web (masaüstü uygulama penceresi) sürümünü yeniden derler.
rem Tüm dosyalar (CanvasKit dahil) uygulamanın içine alınır: internet gerekmez.
set FLUTTER=flutter
where flutter >nul 2>nul || set FLUTTER=C:\src\flutter\bin\flutter.bat
echo Web uygulaması derleniyor...
call %FLUTTER% build web --release --no-web-resources-cdn --no-wasm-dry-run
if /i "%~1"=="nopause" exit /b %errorlevel%
pause
