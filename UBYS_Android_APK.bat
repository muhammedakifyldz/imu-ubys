@echo off
chcp 65001 >nul
title İMÜ ÜBYS - Android APK
cd /d "%~dp0"
rem Telefona kurulabilen APK dosyasını üretir.
rem
rem Neden kopya klasör? Flutter'ın Android derleyicisi (AOT snapshotter)
rem klasör yolundaki "İ" gibi Türkçe harfleri okuyamıyor. Bu yüzden proje,
rem Türkçe karakter içermeyen C:\Android\derleme\imu_ubys klasörüne kopyalanıp
rem orada derlenir; çıkan APK buraya (build\app\outputs\flutter-apk) geri alınır.
rem Android SDK: C:\Android\Sdk   Gradle önbelleği: C:\Android\gradle

set GRADLE_USER_HOME=C:\Android\gradle
set BUILD_DIR=C:\Android\derleme\imu_ubys
set OUT_DIR=%~dp0build\app\outputs\flutter-apk
set FLUTTER=flutter
where flutter >nul 2>nul || set FLUTTER=C:\src\flutter\bin\flutter.bat

echo Proje derleme klasörüne kopyalanıyor...
robocopy "%~dp0." "%BUILD_DIR%" /MIR /XD build .dart_tool .idea "%~dp0server" "%~dp0android\.gradle" "%~dp0windows\flutter\ephemeral" /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 (
  echo Kopyalama başarısız oldu.
  pause
  exit /b 1
)

echo Android APK derleniyor (birkaç dakika sürebilir)...
pushd "%BUILD_DIR%"
call %FLUTTER% build apk --release
set RESULT=%errorlevel%
popd
if not "%RESULT%"=="0" (
  echo.
  echo APK oluşturulamadı. Yukarıdaki hata mesajına bakın.
  pause
  exit /b 1
)

if not exist "%OUT_DIR%" mkdir "%OUT_DIR%"
copy /y "%BUILD_DIR%\build\app\outputs\flutter-apk\app-release.apk" "%OUT_DIR%\IMU_UBYS.apk" >nul
echo.
echo Hazır: build\app\outputs\flutter-apk\IMU_UBYS.apk
explorer "%OUT_DIR%"
pause
