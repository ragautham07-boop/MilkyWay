@echo off
cd /d "%~dp0"
call firebase deploy --only firestore:rules --project milkyway-fa8f0 --config firebase.rules.json
pause
