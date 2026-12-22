@echo off
rem Development: the app in debug mode with hot reload (r / R in this window); it starts the backend.
rem To work on the backend with auto-reload instead, run it yourself and attach the app:
rem   uv run uvicorn backend.server.app:app --reload --port 8000
rem   cd flutter ^&^& flutter run -d windows --dart-entrypoint-args=--backend --dart-entrypoint-args=http://127.0.0.1:8000
cd /d "%~dp0"
if not exist .venv\Scripts\pythonw.exe uv sync
cd flutter
flutter run -d windows
