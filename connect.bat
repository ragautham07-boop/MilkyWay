@echo off
cd /d "%~dp0"
set "PATH=%PATH%;%LOCALAPPDATA%\Pub\Cache\bin"
call npm install -g firebase-tools || goto fail
call firebase login || goto fail
call dart pub global activate flutterfire_cli || goto fail
call flutterfire configure --platforms=android,web || goto fail
call flutter pub add firebase_core firebase_auth cloud_firestore || goto fail
echo Done. Go back to Claude and type check.
pause
exit /b 0

:fail
echo Something failed. Send a screenshot of this window to Claude.
pause
exit /b 1
