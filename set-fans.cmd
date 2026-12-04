@echo off
rem Applies the defaults: color D735E0, brightness 5/10.
rem You can pass your own parameters, for example:
rem   set-fans.cmd -Color FF0000 -Brightness 1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0set-fans.ps1" %*
