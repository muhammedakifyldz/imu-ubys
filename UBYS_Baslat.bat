@echo off
chcp 65001 >nul
title İMÜ ÜBYS
cd /d "%~dp0"

rem İMÜ ÜBYS'yi bilgisayarda uygulama penceresinde açar.
rem  1) build\web yoksa (ilk çalıştırma) web sürümü derlenir.
rem  2) PostgreSQL veritabanı (C:\pgsql) çalışmıyorsa başlatılır; ÜBYS
rem     sunucusu (server\bin\sunucu.dart) açık değilse yalnızca bu
rem     bilgisayardan erişilebilir şekilde başlatılır. Tüm veriler
rem     PostgreSQL'deki "ubys" veritabanındadır.
rem     (Telefonlar da bağlanacaksa önce UBYS_Sunucu.bat'ı açın.)
rem  3) Microsoft Edge adres çubuğu olmayan "uygulama penceresi" açar.

rem dart.exe doğrudan çağrılır: Flutter'ın dart.bat sarmalayıcısı klasör
rem yolundaki "İ" harfi yüzünden çalışmıyor.
set DART=C:\src\flutter\bin\cache\dart-sdk\bin\dart.exe
if not exist "%DART%" set DART=dart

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

rem PostgreSQL çalışmıyorsa başlatılır (kurulu değilse kurulur).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\veritabani_kur.ps1" -Baslat
if errorlevel 1 (
  echo.
  echo PostgreSQL hazırlanamadı. Yukarıdaki hata mesajını okuyun.
  pause
  exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\sunucu_bekle.ps1" -Saniye 1 >nul 2>nul
if errorlevel 1 (
  echo ÜBYS sunucusu başlatılıyor...
  start "ÜBYS sunucusu - uygulamayı kapattıktan sonra bu pencereyi kapatın" /min /d "%~dp0server" "%DART%" run bin\sunucu.dart --yerel
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\sunucu_bekle.ps1" -Saniye 120
  if errorlevel 1 (
    echo.
    echo Sunucu başlatılamadı. Görev çubuğundaki "ÜBYS sunucusu" penceresindeki
    echo hata mesajına bakın.
    pause
    exit /b 1
  )
)
start "" msedge --app=http://127.0.0.1:8642/ --window-size=1280,820
