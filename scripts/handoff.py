"""Hand-over for 设置 → 更新 → 重启 with a downloaded package (started by the app, then it quits).

    python -m scripts.handoff <app pid>

Waits for the app (and with it the backend) to exit, then starts ``scripts/updater.py`` from a copy of
the Python interpreter and its standard library (``DATA/update/runner``): the updater replaces
``runtime/`` too, so nothing it replaces may be in use. The updater waits for this process to exit,
installs the staged package and starts Hibari again. The runner copy is removed by the next start.
Output: ``DATA/update/handoff.log`` and ``updater.log``.
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

from backend import update

IS_WIN = sys.platform == "win32"
LOG = update.UPDATE / "handoff.log"


def log(msg: str) -> None:
    update.UPDATE.mkdir(parents=True, exist_ok=True)
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(f"{time.strftime('%Y-%m-%d %H:%M:%S')} {msg}\n")


def wait_exit(pid: int, timeout: float = 60) -> None:
    if IS_WIN:
        import ctypes

        SYNCHRONIZE = 0x00100000
        h = ctypes.windll.kernel32.OpenProcess(SYNCHRONIZE, False, pid)
        if h:
            ctypes.windll.kernel32.WaitForSingleObject(h, int(timeout * 1000))
            ctypes.windll.kernel32.CloseHandle(h)
        return
    end = time.time() + timeout
    while time.time() < end:
        try:
            os.kill(pid, 0)
        except OSError:
            return
        time.sleep(0.3)


def main() -> None:
    app_pid = int(sys.argv[1])
    log(f"waiting for the app ({app_pid})")
    wait_exit(app_pid)
    runner = update.UPDATE / "runner"
    shutil.rmtree(runner, ignore_errors=True)
    skip = shutil.ignore_patterns("site-packages", "__pycache__", "test", "tests", "idlelib", "tkinter", "turtledemo")
    shutil.copytree(Path(sys.base_prefix), runner, ignore=skip, symlinks=True)
    py = runner / ("pythonw.exe" if IS_WIN else f"bin/python{sys.version_info.major}.{sys.version_info.minor}")
    script = update.UPDATE / "updater.py"
    shutil.copy2(Path(__file__).with_name("updater.py"), script)
    old, new = update.app_root_for_update()
    cmd = [str(py), "-I", str(script), str(os.getpid()), str(old), str(new), str(update.UPDATE / "updater.log"), "--",
           *update.relaunch_command()]
    log(f"handing over to the updater: {cmd}")
    detached = (
        {"creationflags": subprocess.DETACHED_PROCESS | subprocess.CREATE_NEW_PROCESS_GROUP}
        if IS_WIN
        else {"start_new_session": True}
    )
    subprocess.Popen(cmd, cwd=update.UPDATE, close_fds=True, **detached)


if __name__ == "__main__":
    try:
        main()
    except Exception as ex:  # noqa: BLE001 - nobody to show it to: the app has quit
        log(f"failed: {ex!r}")
        raise
