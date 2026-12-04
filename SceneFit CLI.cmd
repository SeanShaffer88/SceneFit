@echo off
setlocal
set "SCENEFIT_PYTHON_EXEC=%SCENEFIT_PYTHON%"
if not defined SCENEFIT_PYTHON_EXEC if exist "%~dp0runtime\python\python.exe" set "SCENEFIT_PYTHON_EXEC=%~dp0runtime\python\python.exe"
if not defined SCENEFIT_PYTHON_EXEC if exist "C:\Python315\python.exe" set "SCENEFIT_PYTHON_EXEC=C:\Python315\python.exe"
if not defined SCENEFIT_PYTHON_EXEC set "SCENEFIT_PYTHON_EXEC=python.exe"
"%SCENEFIT_PYTHON_EXEC%" "%~dp0scenefit.py" %*
exit /b %errorlevel%
