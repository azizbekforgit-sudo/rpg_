@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
set PY=python
python --version >nul 2>nul || set PY=py -3
if not exist tools\team18\launch.py %PY% -c "import zipfile;zipfile.ZipFile('doma.zip').extractall('.')"
%PY% tools\team18\launch.py
pause
