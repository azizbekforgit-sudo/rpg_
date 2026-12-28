@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
set PY=python
python --version >nul 2>nul || set PY=py -3
%PY% tools\korzinka\launch.py
pause
