"""Exercise the distributed decoder and start the exported player headlessly."""
import argparse
from fractions import Fraction
import json
import os
from pathlib import Path
import secrets
import socket
import struct
import subprocess
import sys
import tempfile
import time

import av
import numpy as np


def exact(connection, count):
    data = bytearray()
    while len(data) < count:
        chunk = connection.recv(count - len(data))
        if not chunk:
            raise RuntimeError('Decoder closed its connection before EOF')
        data.extend(chunk)
    return data


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('directory', type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='turntvplayer-check-') as temporary:
        root = Path(temporary)
        clip = root / 'test video.mkv'
        with av.open(str(clip), 'w') as container:
            video = container.add_stream('ffv1', rate=25)
            video.codec_context.width = 640
            video.codec_context.height = 360
            video.codec_context.pix_fmt = 'bgr0'
            for index in range(10):
                image = np.zeros((360, 640, 3), dtype=np.uint8)
                image[:, :, index % 3] = 200
                frame = av.VideoFrame.from_ndarray(image, format='rgb24')
                frame.pts, frame.time_base = index, Fraction(1, 25)
                container.mux(video.encode(frame))
            container.mux(video.encode(None))
        token = secrets.token_hex(16)
        with socket.socket() as server:
            server.bind(('127.0.0.1', 0))
            server.listen(1)
            server.settimeout(60)
            decoder = args.directory.resolve() / 'turntv_decoder.exe'
            process = subprocess.Popen([str(decoder), '--port', str(server.getsockname()[1]),
                                        '--token', token, str(clip)])
            try:
                connection, _ = server.accept()
                frames = 0
                with connection:
                    connection.settimeout(60)
                    while True:
                        header_size = struct.unpack('<I', exact(connection, 4))[0]
                        header = json.loads(exact(connection, header_size))
                        body = exact(connection, header['bytes'])
                        if header['type'] == 'hello':
                            assert header['token'] == token
                        elif header['type'] == 'video':
                            assert (header['width'], header['height'], header['parity']) == (560, 420, -1)
                            assert len(body) == 560 * 420 * 3
                            frames += 1
                        elif header['type'] == 'error':
                            raise RuntimeError(header['message'])
                        elif header['type'] == 'eof':
                            break
                assert frames == 10, frames
                assert process.wait(timeout=10) == 0
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait()
        # Never forward a synthetic test movie to a user's running player.
        test_profile = root / 'profile'
        test_profile.mkdir()
        env = dict(os.environ, APPDATA=str(test_profile))
        log = root / 'player.log'
        result = subprocess.run([str(args.directory.resolve() / 'turnTVPlayer.exe'),
            '--headless', '--max-fps', '60', '--quit-after', '300', '--log-file', str(log),
            '--', str(clip)], capture_output=True, text=True, errors='replace', env=env, timeout=90)
        text = result.stdout + result.stderr + (log.read_text(encoding='utf-8') if log.exists() else '')
        if result.returncode != 0 or 'SCRIPT ERROR' in text or 'ERROR:' in text or 'TurnTVReceiver unavailable' in text:
            raise RuntimeError(text)
        # Real H.264/AAC, forced high frame-thread latency, through the native
        # receiver and audio-master frontend. Also retain the WMV control case.
        sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tests'))
        from startup_media import create_startup_fixture
        for kind, threads in [('mp4', 16), ('mp4', 32), ('wmv', 16)]:
            movie = root / f'threaded-{threads}.{kind}'
            create_startup_fixture(movie, kind)
            case_log = root / f'{kind}-{threads}.log'
            profile = root / f'profile-{kind}-{threads}'
            profile.mkdir()
            case_env = dict(os.environ, APPDATA=str(profile),
                            TURNTVPLAYER_DECODE_THREADS=str(threads), TURNTVPLAYER_TRACE='1')
            case = subprocess.run([str(args.directory.resolve() / 'turnTVPlayer.exe'),
                '--headless', '--max-fps', '60', '--quit-after', '600', '--log-file', str(case_log),
                '--', str(movie)], capture_output=True, text=True, errors='replace', env=case_env, timeout=90)
            case_text = case.stdout + case.stderr + (case_log.read_text(encoding='utf-8') if case_log.exists() else '')
            if (case.returncode != 0 or 'SCRIPT ERROR' in case_text or 'ERROR:' in case_text
                    or 'TurnTVReceiver unavailable' in case_text
                    or 'TURNTVPLAYER_FIRST_VIDEO' not in case_text or 'TURNTVPLAYER_EOF' not in case_text):
                raise RuntimeError(f'{kind}/{threads} playback failed: {case_text}')
            print(f'PASS: packaged {kind}, {threads} decoder threads, first video and EOF')
        # The packaged decoder may release the clip just after Godot exits.
        deadline = time.monotonic() + 5
        while True:
            try:
                clip.unlink()
                break
            except PermissionError as exc:
                if getattr(exc, 'winerror', None) != 32 or time.monotonic() >= deadline:
                    raise
                time.sleep(0.1)
        print('PASS: bundled Windows decoder (10 frames) and exported player startup')


if __name__ == '__main__':
    main()
