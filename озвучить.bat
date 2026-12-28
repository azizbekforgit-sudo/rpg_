@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
python tools\work_voices.py run
pause
