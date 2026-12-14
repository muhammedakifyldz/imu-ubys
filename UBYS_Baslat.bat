@echo off
chcp 65001 >nul
title İMÜ ÜBYS
cd /d "%~dp0"

rem İMÜ ÜBYS'yi bilgisayarda uygulama penceresinde açar.
rem  1) build\web yoksa (ilk çalıştırma) web sürümü derlenir.
rem  2) build\web klasörü yalnızca bu bilgisayardan erişilen yerel bir
rem     sunucuyla yayınlanır (http://127.0.0.1:8642).
rem  3) Microsoft Edge adres çubuğu olmayan "uygulama penceresi" açar.

if /i "%~1"=="derle" call "%~dp0tools\web_derle.bat" nopause
if not exist "build\web\index.html" (
  echo İlk çalıştırma: uygulama hazırlanıyor, 1-3 dakika sürebilir...
  call "%~dp0tools\web_derle.bat" nopause
)
if not exist "build\web\index.html" (
  echo.
  echo Uygulama derlenemedi. Flutter kurulu mu? ^(C:\src\flutter^)
  pause
  exit /b 1
)

where python >nul 2>nul
if errorlevel 1 (
  echo Python bulunamadı. https://www.python.org adresinden kurup tekrar deneyin.
  pause
  exit /b 1
)

start "ÜBYS sunucusu - uygulamayı kapattıktan sonra bu pencereyi kapatın" /min python -m http.server 8642 --bind 127.0.0.1 --directory "build\web"
timeout /t 2 /nobreak >nul
start "" msedge --app=http://127.0.0.1:8642/ --window-size=1280,820
