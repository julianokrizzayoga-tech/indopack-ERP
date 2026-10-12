@echo off
title Pembuat Kunci Rilis Keystore GudangKu
echo ========================================================
echo   MEMBUAT KUNCI RILIS (RELEASE KEYSTORE) GUDANGKU
echo ========================================================
echo.
cd /d "C:\Program Files\Android\Android Studio\jbr\bin"
keytool.exe -genkey -v -keystore "%USERPROFILE%\Desktop\gudangku-release.jks" -alias gudangku-key -keyalg RSA -keysize 2048 -validity 10000
echo.
echo ========================================================
echo Selesai! File 'gudangku-release.jks' telah disimpan di Desktop Anda!
echo ========================================================
pause
