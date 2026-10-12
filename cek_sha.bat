@echo off
title Cek SHA-1 dan SHA-256 GudangKu
echo ========================================================
echo        CEK KODE SHA-1 & SHA-256 UNTUK FIREBASE
echo ========================================================
echo.
cd /d "C:\Program Files\Android\Android Studio\jbr\bin"
keytool.exe -list -v -keystore "%USERPROFILE%\Desktop\gudangku-release.jks" -alias gudangku-key
echo.
echo ========================================================
echo Salin kode SHA-1 dan SHA-256 di atas ke Firebase Console!
echo ========================================================
pause
