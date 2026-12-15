@echo off
chcp 65001 >nul
title IMU UBYS - PostgreSQL kurulumu
rem PostgreSQL'i kurar/baslatir, ubys veritabanini olusturur, tablolari ve
rem ornek verileri yukler. "UBYS_Veritabani_Kur.bat sifirla" verileri sifirlar.
set "ARG="
if /I "%~1"=="sifirla" set "ARG=-Sifirla"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\veritabani_kur.ps1" %ARG%
if errorlevel 1 (
  echo.
  echo Kurulum tamamlanamadi. Yukaridaki hata mesajini okuyun.
) else (
  echo.
  echo Simdi UBYS_Baslat.bat ile uygulamayi acabilirsiniz.
)
pause
