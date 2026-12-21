"""Exit together with the app that started us.

The Flutter app starts the backend as a child process and stops it when its window
closes. If the app dies without doing that (a crash, killed from the task manager),
the backend would keep running with nobody to talk to; with ``HIBARI_PARENT_PID`` set
it watches that process and exits as soon as it is gone.
"""
from __future__ import annotations

import os
import sys
import threading
import time


def _wait_windows(pid: int) -> None:
    import ctypes

    SYNCHRONIZE = 0x00100000
    INFINITE = 0xFFFFFFFF
    kernel32 = ctypes.windll.kernel32
    handle = kernel32.OpenProcess(SYNCHRONIZE, False, pid)
    if not handle:  # already gone (or not ours to watch)
        return
    kernel32.WaitForSingleObject(handle, INFINITE)
    kernel32.CloseHandle(handle)


def _wait_posix(pid: int) -> None:
    while True:
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return
        except PermissionError:  # exists, owned by someone else
            pass
        time.sleep(1.0)


def watch(pid: int) -> None:
    """Start a daemon thread that ends this process when process ``pid`` ends."""

    def run() -> None:
        (_wait_windows if sys.platform == "win32" else _wait_posix)(pid)
        os._exit(0)

    threading.Thread(target=run, name="parent-watch", daemon=True).start()


def watch_from_env() -> None:
    pid = os.environ.get("HIBARI_PARENT_PID", "")
    if pid.isdigit():
        watch(int(pid))
