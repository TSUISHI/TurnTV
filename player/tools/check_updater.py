"""Check the actual ZIP's updater with an isolated player and a restart probe."""
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import zipfile


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def main(archive):
    with tempfile.TemporaryDirectory(prefix='player update ') as folder:
        root = Path(folder)
        with zipfile.ZipFile(archive) as package:
            package.extractall(root)
        helper = root / 'Updater.exe'
        player = root / 'TurnTVPlayer.exe'
        staged = root / 'TurnTVPlayer_new.exe'
        backup = root / 'TurnTVPlayer_old.exe'
        original = digest(player)
        probe = root / 'probe.cs'
        probe.write_text('''class Probe {
            static void Main(string[] args) {
                System.IO.File.WriteAllText("started.txt", string.Join(" ", args));
            }
        }''', encoding='ascii')
        compiler = Path(os.environ['SystemRoot']) / 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
        subprocess.run([compiler, '/nologo', '/target:winexe', '/out:' + str(staged), probe], check=True)
        expected = digest(staged)
        env = dict(os.environ, APPDATA=str(root / 'profile'))
        with subprocess.Popen([player, '--headless', '--max-fps', '30', '--quit-after', '150'],
                              cwd=root, env=env) as app:
            marker = root / f'TurnTVPlayer_new.exe.{app.pid}.ready'
            bad = subprocess.run([helper, str(app.pid), '0' * 64], timeout=10)
            assert bad.returncode == 2 and not marker.exists() and not backup.exists()
            with subprocess.Popen([helper, str(app.pid), expected]) as updater:
                deadline = time.monotonic() + 8
                while not marker.exists() and time.monotonic() < deadline and updater.poll() is None:
                    time.sleep(0.05)
                assert marker.exists() and app.poll() is None
                marker.unlink()
                assert not backup.exists() and digest(player) == original
                assert app.wait(timeout=15) == 0
                result = updater.wait(timeout=10)
                assert result == 0, (result, marker.exists(), backup.exists(), staged.exists())
        started = root / 'started.txt'
        for _ in range(100):
            if started.exists() and started.read_text() == '-- --resume-update':
                break
            time.sleep(0.05)
        else:
            raise RuntimeError('Restart probe did not receive resume flag')
        assert digest(backup) == original and digest(player) == expected and not staged.exists()
        print('PASS: ZIP updater, hash rejection, exit wait, backup, replacement and restart')


if __name__ == '__main__':
    main(sys.argv[1])
