"""Exercise playlist persistence, tuning and HLS playback using only loopback."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from threading import Thread


def main():
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        subprocess.run(['ffmpeg', '-v', 'error', '-f', 'lavfi', '-i',
                        'testsrc2=size=320x240:rate=25', '-f', 'lavfi', '-i', 'sine=frequency=440',
                        '-t', '8', '-c:v', 'libx264', '-preset', 'ultrafast', '-g', '25',
                        '-c:a', 'aac', '-f', 'hls', '-hls_list_size', '0', '-hls_time', '1',
                        'station.m3u8'], cwd=root, check=True)
        handler = partial(SimpleHTTPRequestHandler, directory=tmp)
        with ThreadingHTTPServer(('127.0.0.1', 0), handler) as server:
            base = f'http://127.0.0.1:{server.server_port}'
            # A separate live manifest has no ENDLIST and starts at the live edge.
            live = (root / 'station.m3u8').read_text().replace('#EXT-X-ENDLIST', '')
            (root / 'live.m3u8').write_text(live)
            (root / 'channels.m3u').write_text(
                '#EXTM3U\n#EXTINF:-1 group-title="A,B",テスト 1\nstation.m3u8?key=a&b=2\n'
                '#EXTINF:-1 tvg-name="Channel 2",\n/live.m3u8?second\n'
                '#EXTINF:-1,duplicate\n/live.m3u8?second\nfile:///bad\n', encoding='utf-8-sig')
            Thread(target=server.serve_forever, daemon=True).start()
            try:
                env = dict(os.environ, APPDATA=tmp, XDG_DATA_HOME=tmp,
                           TURNTVPLAYER_PYTHON=sys.executable, TEST_IPTV=base)
                for phase in ['tune', 'restore']:
                    proc = subprocess.run([sys.argv[1], '--headless', '--path', '.', '--max-fps', '60',
                                           '--script', 'player/tests/iptv_smoke.gd', '--', phase],
                                          env=env, timeout=45, capture_output=True)
                    log = (proc.stdout + proc.stderr).decode('utf8', errors='replace')
                    print(log)
                    if proc.returncode or 'ERROR:' in log or 'PASS: ' + phase not in log:
                        raise RuntimeError(phase)
                if len(sys.argv) > 2:
                    local = root / 'テレビ.m3u'
                    local.write_text(f'#EXTM3U\n#EXTINF:-1,Test TV\n{base}/live.m3u8\n', encoding='utf8')
                    log_file = root / 'export.log'
                    env.update(TURNTVPLAYER_TRACE='1')
                    subprocess.run([sys.argv[2], '--headless', '--max-fps', '60', '--quit-after', '600',
                                    '--log-file', str(log_file), '--', str(local)],
                                   env=env, check=True, timeout=40)
                    log = log_file.read_text(encoding='utf8')
                    if 'TURNTVPLAYER_FIRST_VIDEO' not in log or 'ERROR:' in log:
                        raise RuntimeError(log)
                    print('PASS: exported player and local M3U')
            finally:
                server.shutdown()


if __name__ == '__main__':
    main()
