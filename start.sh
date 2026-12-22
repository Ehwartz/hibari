#!/bin/sh
# Hibari from the source checkout (Linux / macOS): builds the app the first time (Flutter SDK on
# PATH), then starts it. The app starts the backend itself (.venv, made by uv sync). Rebuild after
# pulling UI changes: (cd flutter && flutter build linux --release)   (macos on a Mac)
# Backend log: data/server.log
cd "$(dirname "$0")" || exit 1
if [ ! -x .venv/bin/python ]; then
  if ! command -v uv >/dev/null 2>&1; then
    echo "需要先安装 uv：curl -LsSf https://astral.sh/uv/install.sh | sh" >&2
    exit 1
  fi
  uv sync || exit 1
fi
if [ "$(uname)" = Darwin ]; then
  APP=flutter/build/macos/Build/Products/Release/Hibari.app
  [ -d "$APP" ] || (cd flutter && flutter build macos --release) || exit 1
  exec "$APP/Contents/MacOS/Hibari"
fi
APP=flutter/build/linux/x64/release/bundle/hibari
[ -x "$APP" ] || (cd flutter && flutter build linux --release) || exit 1
exec "$APP"
