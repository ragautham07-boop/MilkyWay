@echo off
cd /d "%~dp0"
if not exist web call flutter create --project-name milkyway --platforms=android,web . || goto fail
if exist test\widget_test.dart del test\widget_test.dart
call flutter pub get || goto fail
call flutter run -d chrome
pause
exit /b 0

:fail
echo Setup failed. Send a screenshot of this window to Claude.
pause
exit /b 1
