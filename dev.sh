#!/bin/sh
# Development (Linux / macOS): backend with auto-reload on :8000, and the app in debug mode attached
# to it (hot reload: r / R). Ctrl+C stops both.
cd "$(dirname "$0")" || exit 1
uv run uvicorn backend.server.app:app --reload --port 8000 &
BACKEND=$!
trap 'kill $BACKEND 2>/dev/null' EXIT INT TERM
[ "$(uname)" = Darwin ] && DEVICE=macos || DEVICE=linux
cd flutter && flutter run -d "$DEVICE" --dart-entrypoint-args=--backend --dart-entrypoint-args=http://127.0.0.1:8000
