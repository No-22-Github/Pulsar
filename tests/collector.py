"""Exercise headless takeover, duplicate prevention and return to the UI."""
import fcntl
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time

with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp) / 'board.toml'
    shutil.copy(Path(__file__).resolve().parents[1] / 'config/default.toml', path)
    args = [sys.argv[1], '--collect', '--config', str(path)]
    with open(str(path) + '.ui', 'a') as marker:
        fcntl.flock(marker, fcntl.LOCK_SH)
        proc = subprocess.Popen(args)
        db = Path(str(path) + '.sqlite')
        try:
            time.sleep(2.2)
            assert not db.exists() and proc.poll() is None
            assert subprocess.run(args, timeout=5).returncode == 2
            fcntl.flock(marker, fcntl.LOCK_UN)
            time.sleep(4)
            assert db.exists()
            with sqlite3.connect(db) as conn:
                count = lambda: conn.execute('select count(*) from samples').fetchone()[0]
                assert count() > 0
                fcntl.flock(marker, fcntl.LOCK_SH)
                time.sleep(2.4)
                before = count()
                time.sleep(4)
                assert proc.poll() is None and before == count()
        finally:
            proc.terminate()
            proc.wait(timeout=5)
