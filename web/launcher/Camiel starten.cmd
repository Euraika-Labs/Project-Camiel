@echo off
rem Starts Camiel in the browser: a small local web server for this folder.
rem Browsers cannot load the game straight from index.html (file://).
title Camiel
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0camiel_server.ps1"
