@echo off
chcp 65001 >nul
title ÜBYS sunucusu (kapatmak için bu pencereyi kapatın)
cd /d "%~dp0server"

rem ÜBYS sunucusunu telefonların da bağlanabileceği şekilde başlatır.
rem  * Pencerede "Telefondan: http://192.168.x.x:8642" satırı yazar; bu adresi
rem    telefondaki uygulamada giriş ekranı > "Veri" düğmesi > Sunucu kısmına girin.
rem  * Telefon ve bilgisayar aynı Wi-Fi ağında olmalıdır.
rem  * İlk açılışta Windows Güvenlik Duvarı izin sorarsa "Özel ağlar" için
rem    izin verin (aksi halde telefon bağlanamaz).
rem  * Veriler PostgreSQL'de (C:\pgsql, "ubys" veritabanı). PostgreSQL
rem    çalışmıyorsa önce o başlatılır.
rem  * "UBYS_Sunucu.bat sifirla" ile çalıştırılırsa tablolar silinir ve
rem    database\schema.sql + database\seed.sql ile yeniden kurulur.

rem dart.exe doğrudan çağrılır: Flutter'ın dart.bat sarmalayıcısı klasör
rem yolundaki "İ" harfi yüzünden çalışmıyor.
set DART=C:\src\flutter\bin\cache\dart-sdk\bin\dart.exe
if not exist "%DART%" set DART=dart

rem PostgreSQL çalışmıyorsa başlatılır (kurulu değilse kurulur).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\veritabani_kur.ps1" -Baslat
if errorlevel 1 (
  echo.
  echo PostgreSQL hazırlanamadı. Yukarıdaki hata mesajını okuyun.
  pause
  exit /b 1
)

if /i "%~1"=="sifirla" (
  call "%DART%" run bin\sunucu.dart --sifirla
) else (
  call "%DART%" run bin\sunucu.dart
)
pause
