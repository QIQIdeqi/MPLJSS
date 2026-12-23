@echo off
setlocal
cd /d "%~dp0AlchemyGodot" || exit /b 2
python -X utf8 tools\native_play.py --watch --open
if errorlevel 1 (
  pause
  exit /b 1
)
exit /b 0
