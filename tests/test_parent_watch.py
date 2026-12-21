"""backend.server.parent: the backend exits when the app that started it is gone."""
import subprocess
import sys
import time


def test_exits_when_parent_ends():
    parent = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(1)"])
    child = subprocess.Popen(
        [sys.executable, "-c", f"from backend.server import parent; parent.watch({parent.pid}); import time; time.sleep(30)"]
    )
    try:
        parent.wait(timeout=10)
        assert child.wait(timeout=10) == 0  # well before its 30 s sleep is over
    finally:
        child.kill()


def test_no_pid_no_watch(monkeypatch):
    from backend.server import parent

    monkeypatch.delenv("HIBARI_PARENT_PID", raising=False)
    parent.watch_from_env()  # nothing to watch: must simply return
    time.sleep(0.1)
