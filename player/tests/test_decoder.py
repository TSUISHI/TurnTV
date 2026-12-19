"""Synthetic media regression tests. Run: python -m unittest discover -s player/tests -v"""
from fractions import Fraction
import importlib.util
from pathlib import Path
import shutil
import socket
import struct
import subprocess
import tempfile
from types import SimpleNamespace
import unittest

import av
import numpy as np

spec = importlib.util.spec_from_file_location('decoder', Path(__file__).parents[1] / 'backend/decoder.py')
decoder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(decoder)


class DecoderTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = tempfile.TemporaryDirectory(prefix='turntvplayer-fixtures-')
        cls.root = Path(cls.directory.name)
        # Three horizontal regions. The center 4:3 of 16:9 is exactly green.
        image = np.zeros((360, 640, 3), dtype=np.uint8)
        image[:, :80] = (255, 0, 0)
        image[:, 80:560] = (0, 255, 0)
        image[:, 560:] = (0, 0, 255)
        cls.progressive = cls.root / '日本語 動画.mkv'
        with av.open(str(cls.progressive), 'w') as container:
            stream = container.add_stream('ffv1', rate=25)
            stream.width, stream.height, stream.pix_fmt = 640, 360, 'bgr0'
            for i in range(25):
                frame = av.VideoFrame.from_ndarray(image, format='rgb24')
                frame.pts, frame.time_base = i, Fraction(1, 25)
                container.mux(stream.encode(frame))
            container.mux(stream.encode(None))
        if shutil.which('ffmpeg'):
            for order in ('top', 'bottom'):
                path = cls.root / f'{order}.mpg'
                subprocess.run(['ffmpeg', '-v', 'error', '-f', 'lavfi', '-i',
                    'testsrc2=size=640x360:rate=50:duration=1', '-f', 'lavfi', '-i',
                    'sine=frequency=440:sample_rate=48000:duration=1', '-vf',
                    f'tinterlace=mode=interleave_{order}', '-c:v', 'mpeg2video',
                    '-flags', '+ilme+ildct',
                    '-q:v', '2', '-c:a', 'mp2', '-shortest', '-y', str(path)], check=True)

    @classmethod
    def tearDownClass(cls):
        cls.directory.cleanup()

    def test_crop_geometry_and_anamorphic_pixels(self):
        self.assertEqual(decoder.crop_rect(1920, 1080), (1440, 1080, 240, 0))
        self.assertEqual(decoder.crop_rect(720, 480, Fraction(32, 27)), (540, 480, 90, 0))
        self.assertEqual(decoder.crop_rect(720, 480, Fraction(8, 9)), (720, 480, 0, 0))
        self.assertEqual(decoder.crop_rect(640, 480), (640, 480, 0, 0))

    def test_progressive_center_only(self):
        events = list(decoder.events(self.progressive))
        frames = [e for e in events if e[0] == 'video']
        self.assertEqual(len(frames), 25)
        self.assertEqual(events[-1][0], 'eof')
        for _, payload, header in frames:
            self.assertEqual((header['width'], header['height'], header['parity']), (560, 420, -1))
            rgb = np.frombuffer(payload, np.uint8).reshape(420, 560, 3)
            # No red/blue side stripes remain, including both outermost columns.
            self.assertGreater(rgb[:, :, 1].min(), 250)
            self.assertLess(rgb[:, :, (0, 2)].max(), 5)

    def test_timestamp_seek_progressive(self):
        frames = [e for e in decoder.events(self.progressive, .51) if e[0] == 'video']
        self.assertAlmostEqual(frames[0][2]['pts'], .52)
        self.assertTrue(all(e[2]['pts'] >= .51 for e in frames))

    @unittest.skipUnless(shutil.which('ffmpeg'), 'FFmpeg CLI required for interlaced fixtures')
    def test_real_tff_bff_fields_and_pcm(self):
        for order, first in [('top', 0), ('bottom', 1)]:
            with self.subTest(order=order):
                events = list(decoder.events(self.root / f'{order}.mpg'))
                fields = [e for e in events if e[0] == 'video']
                self.assertEqual(len(fields), 50)
                self.assertEqual([e[2]['parity'] for e in fields], [first, first ^ 1] * 25)
                self.assertTrue(all(e[2]['height'] == 210 for e in fields))
                times = np.array([e[2]['pts'] for e in fields])
                np.testing.assert_allclose(np.diff(times), .02, atol=1e-6)
                # Adjacent fields come from different source instants.
                self.assertNotEqual(fields[0][1], fields[1][1])
                audio = [e for e in events if e[0] == 'audio']
                self.assertGreater(len(audio), 0)
                for _, payload, metadata in audio:
                    self.assertEqual(len(payload), metadata['samples'] * 8)
                    self.assertTrue(np.isfinite(np.frombuffer(payload, '<f4')).all())

    @unittest.skipUnless(shutil.which('ffmpeg'), 'FFmpeg CLI required for interlaced fixtures')
    def test_seek_discards_preroll_fields_and_audio(self):
        for order in ['top', 'bottom']:
            events = list(decoder.events(self.root / f'{order}.mpg', .51))
            fields = [e for e in events if e[0] == 'video']
            self.assertGreater(len(fields), 0)
            self.assertGreaterEqual(fields[0][2]['pts'], .51)
            self.assertLess(fields[0][2]['pts'], .54)
            self.assertTrue(all(e[2]['pts'] >= .51 - 1 / 48000 for e in events if e[0] == 'audio'))

    @unittest.skipUnless(shutil.which('ffmpeg'), 'FFmpeg CLI required for interlaced fixtures')
    def test_bwdif_outputs_both_instants_and_flushes(self):
        for order, mode in [('top', 'tff'), ('bottom', 'bff')]:
            for selection in ['auto', mode]:
                events = decoder.events(self.root / f'{order}.mpg', mode=selection, deinterlace=True)
                frames = [h for k, data, h in events if k == 'video']
                self.assertEqual(len(frames), 50)
                self.assertTrue(all(h['height'] == 420 and h['parity'] == -1 and
                                    h['deinterlaced'] for h in frames))
                np.testing.assert_allclose(np.diff([h['pts'] for h in frames]), .02, atol=1e-6)

    def test_deinterlace_skips_progressive(self):
        frames = [h for k, _, h in decoder.events(self.progressive, deinterlace=True) if k == 'video']
        self.assertEqual(len(frames), 25)
        self.assertFalse(any(h['deinterlaced'] for h in frames))

    def test_invalid_input_does_not_disclose_directory(self):
        import json
        path = self.root / "broken.mp4"
        path.write_bytes(b"invalid data")
        args = SimpleNamespace(path=path, position=0, field_order="auto", deinterlace=False)
        left, right = socket.socketpair()
        with left, right:
            decoder.stream_movie(left, args)
            size = struct.unpack("<I", right.recv(4))[0]
            header = json.loads(right.recv(size))
            self.assertEqual(header["type"], "error")
            self.assertIn(path.name, header["message"])
            self.assertNotIn(str(self.root), header["message"])
            self.assertNotIn("InvalidDataError", header["message"])

    def test_length_prefixed_wire(self):
        left, right = socket.socketpair()
        try:
            decoder.send(left, 'video', b'abc', pts=.25, parity=0)
            size = struct.unpack('<I', right.recv(4))[0]
            import json
            header = json.loads(right.recv(size))
            self.assertEqual(header['bytes'], 3)
            self.assertEqual(right.recv(3), b'abc')
        finally:
            left.close()
            right.close()


if __name__ == '__main__':
    unittest.main()
