@echo off
chcp 65001 >nul
title İMÜ ÜBYS - Android emülatörü
cd /d "%~dp0"
rem Android emülatörünü açar, uygulamayı (APK) kurar ve başlatır.
rem  * Sunucu ayrı pencerede açılır (UBYS_Sunucu.bat). Emülatörün içinden
rem    bilgisayarın adresi 10.0.2.2'dir; uygulama oraya kendiliğinden bağlanır.
rem  * Sanal telefon: "ubys_test" (Android 15), klasörü C:\Android\avd
rem    (varsayılan klasörün yolundaki "İ" harfi emülatörde sorun çıkarıyor).
rem  * Görüntü kartı kullanılır (-gpu host); yazılımla çizim bu bilgisayarda
rem    uygulama açılırken emülatörü çökertiyordu.

set ANDROID_SDK_ROOT=C:\Android\Sdk
set ANDROID_AVD_HOME=C:\Android\avd
set ADB=%ANDROID_SDK_ROOT%\platform-tools\adb.exe
set APK=%~dp0build\app\outputs\flutter-apk\IMU_UBYS.apk

if not exist "%APK%" (
  echo APK bulunamadı. Önce UBYS_Android_APK.bat dosyasını çalıştırın.
  pause
  exit /b 1
)

echo Sunucu ayrı pencerede açılıyor...
start "ÜBYS sunucusu" cmd /c ""%~dp0UBYS_Sunucu.bat""

echo Emülatör açılıyor (ilk açılış 1-2 dakika sürebilir)...
start "" "%ANDROID_SDK_ROOT%\emulator\emulator.exe" -avd ubys_test -gpu host -no-audio -no-snapshot-save

"%ADB%" wait-for-device
:bekle
for /f "delims=" %%b in ('"%ADB%" shell getprop sys.boot_completed 2^>nul') do set BOOT=%%b
if not "%BOOT%"=="1" (
  ping -n 4 127.0.0.1 >nul
  goto bekle
)

echo Uygulama kuruluyor...
"%ADB%" install -r "%APK%"
if errorlevel 1 (
  echo Kurulum başarısız oldu.
  pause
  exit /b 1
)
"%ADB%" shell am start -n edu.imu.imu_obs/.MainActivity >nul
echo.
echo Hazır. Emülatörde "Öğrenci", "Akademisyen" ya da "Sekreter" düğmesine dokunun.
echo Bu pencereyi kapatabilirsiniz (emülatör ve sunucu açık kalır).
pause
