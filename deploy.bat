@echo off
rem Publishes the web build to the gh-pages branch. The source code is NOT uploaded.
setlocal
cd /d "%~dp0"
set "REPO=https://github.com/ragautham07-boop/MilkWay.git"
set "OUT=%TEMP%\milkway_pages_%RANDOM%"

echo This will REPLACE the website on the gh-pages branch of %REPO%
echo Close this window to cancel.
pause

call flutter build web --release --base-href /MilkWay/ || goto fail
git ls-remote "%REPO%" >nul || goto fail
git clone --depth 1 --branch gh-pages "%REPO%" "%OUT%"
if errorlevel 1 (
  git init "%OUT%" || goto fail
  git -C "%OUT%" remote add origin "%REPO%" || goto fail
  git -C "%OUT%" checkout -b gh-pages || goto fail
)
git -C "%OUT%" rm -rf -q . >nul 2>&1
xcopy /e /i /y /q build\web "%OUT%" || goto fail
type nul > "%OUT%\.nojekyll"
git -C "%OUT%" add -A || goto fail
git -C "%OUT%" commit -m "Deploy Milkyway web app" || goto fail
git -C "%OUT%" push origin gh-pages || goto fail

echo.
echo Done. Now check Settings - Pages on GitHub.
pause
exit /b 0

:fail
echo.
echo Deploy stopped. Send a screenshot of this window to Claude.
pause
exit /b 1
