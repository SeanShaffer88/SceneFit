@echo off
setlocal
cd /d "%~dp0"
call "%~dp0SceneFit CLI.cmd" launch %*
if errorlevel 1 if "%~1"=="" pause
