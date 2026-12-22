@echo off
rem Hibari from the source checkout: builds the app the first time (Flutter SDK on PATH), then starts it.
rem The app starts the backend itself (.venv, made by uv sync). Rebuild after pulling UI changes:
rem   cd flutter ^&^& flutter build windows --release
rem Backend log: data\server.log
cd /d "%~dp0"
if not exist .venv\Scripts\pythonw.exe uv sync
set APP=flutter\build\windows\x64\runner\Release\hibari.exe
if not exist %APP% (
  pushd flutter
  call flutter build windows --release || (popd & pause & exit /b 1)
  popd
)
start "" %APP%
