"""Where Hibari's files live.

``ROOT`` is the app folder (sources and mjbot_mortal; in a package also the
Flutter app in ui/). ``DATA`` holds the user's files (settings, logs, avatars,
drill results): ``ROOT/data`` by default, or ``$HIBARI_DATA``. The Flutter app
always passes ``HIBARI_DATA``; from the macOS app bundle it is
``~/Library/Application Support/Hibari/data``, because an app bundle must not be
written to.
"""
from __future__ import annotations

import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = Path(os.environ["HIBARI_DATA"]).expanduser() if os.environ.get("HIBARI_DATA") else ROOT / "data"
