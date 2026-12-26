"""Publish only the configured service's last 24 messages to a volatile directory."""
from collections import deque
from pathlib import Path
import json
import os
import re
import subprocess
import sys
import threading
import time

unit, = sys.argv[1:]
if not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.@-]{0,120}\.service", unit):
    raise SystemExit("Invalid service")
directory = Path(os.environ["RUNTIME_DIRECTORY"])
lines = deque(maxlen=24)
changed = threading.Event()
lock = threading.Lock()


def follow():
    args = ["/usr/bin/journalctl", "--boot", "--quiet", "--no-pager",
            "--follow", "--lines=24", "--output=json", "--output-fields=MESSAGE",
            "--unit=" + unit]
    with subprocess.Popen(args, stdout=subprocess.PIPE) as proc:
        for raw in proc.stdout:
            try:
                row = json.loads(raw)
                stamp = time.localtime(int(row["__REALTIME_TIMESTAMP"]) / 1_000_000)
                message = row.get("MESSAGE")
                if isinstance(message, list):
                    message = bytes(message).decode("utf8", "replace")
                if not isinstance(message, str):
                    message = "[large or binary entry]"
                message = " ".join(message.split())
            except (KeyError, ValueError, TypeError, OverflowError, OSError):
                continue
            with lock:
                lines.append(time.strftime("%H:%M:%S ", stamp) + message[:300])
            changed.set()


reader = threading.Thread(target=follow, daemon=True)
reader.start()
while reader.is_alive():
    changed.clear()
    with lock:
        body = "\n".join(lines)
    temp = directory / "pending"
    temp.write_text(body, encoding="utf8")
    temp.replace(directory / "tail")
    while reader.is_alive() and not changed.wait(5):
        pass
    time.sleep(0.5)
raise SystemExit("Journal reader stopped")
