@echo off
rem Adds iOS to the project and pushes the SOURCE CODE to the app-source branch.
setlocal
cd /d "%~dp0"
set "REPO=https://github.com/ragautham07-boop/MilkWay.git"
set "OUT=%TEMP%\milkway_src_%RANDOM%"

echo This uploads your SOURCE CODE to %REPO% (branch app-source).
echo If the repository is public, anyone can read it. Close this window to cancel.
pause

call flutter create --platforms=ios --project-name milkyway . || goto fail
if exist test\widget_test.dart del test\widget_test.dart
call dart pub global run flutterfire_cli:flutterfire configure --project=milkyway-fa8f0 --platforms=android,ios,web || goto fail

git ls-remote "%REPO%" >nul || goto fail
git clone --depth 1 --branch app-source "%REPO%" "%OUT%"
if errorlevel 1 (
  git init "%OUT%" || goto fail
  git -C "%OUT%" remote add origin "%REPO%" || goto fail
  git -C "%OUT%" checkout -b app-source || goto fail
)
git -C "%OUT%" rm -rf -q . >nul 2>&1
rem Test-account script and local build files are left out.
robocopy . "%OUT%" /E /NFL /NDL /NJH /NJS /XD .git build .dart_tool .idea .gradle ephemeral Pods /XF *.ps1 *.bak *.iml local.properties .flutter-plugins .flutter-plugins-dependencies
if errorlevel 8 goto fail
git -C "%OUT%" add -A || goto fail
git -C "%OUT%" commit -m "Milkyway source with iOS" || goto fail
git -C "%OUT%" push origin app-source || goto fail

echo.
echo Done. Open the Actions tab on GitHub to watch the iOS build.
pause
exit /b 0

:fail
echo.
echo Stopped. Send a screenshot of this window to Claude.
pause
exit /b 1
