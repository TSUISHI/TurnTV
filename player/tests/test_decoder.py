"""Synthetic media regression tests. Run: python -m unittest discover -s player/tests -v"""
from fractions import Fraction
import contextlib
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


class NewsPlaylistTests(unittest.TestCase):
    def test_extensionless_segments_only_on_known_feeds(self):
        for url in decoder.NEWS_PLAYLISTS:
            options = decoder.input_options(url)["options"]
            self.assertEqual(options["extension_picky"], "0")
            self.assertEqual(options["http_persistent"], "0")
            self.assertNotIn("file", options["protocol_whitelist"].split(","))
            for other in [url.replace("https:", "http:"), url + ".other",
                          "https://example.org/?url=" + url]:
                self.assertNotIn("extension_picky", decoder.input_options(other)["options"])
        self.assertEqual(decoder.input_options(Path("local.m3u8")), {})


class PortraitTests(unittest.TestCase):
    def test_off_keeps_original_axes_and_full_portrait(self):
        # A clockwise turn would put the red left edge at the top.
        image = np.zeros((640, 360, 3), dtype=np.uint8)
        image[:, :80] = (255, 0, 0)
        image[:80, :] = (0, 0, 255)
        frame = av.VideoFrame.from_ndarray(image, format="rgb24")
        frame.pts, frame.time_base = 0, Fraction(1, 25)
        converter = decoder.VideoConverter(SimpleNamespace(sample_aspect_ratio=1), portrait="off")
        result, _, _ = next(converter.convert(frame))
        raster = result.to_ndarray(format="rgb24")
        self.assertEqual(converter.turn, 0)
        self.assertEqual(converter.portrait_aspect, 9 / 16)
        self.assertGreater(raster[210, 10, 0], 220)
        self.assertGreater(raster[10, 280, 2], 220)

    def test_full_portrait_raster_and_phone_rotation(self):
        image = np.zeros((640, 360, 3), dtype=np.uint8)
        image[:80, :] = (255, 0, 0)
        image[-80:, :] = (0, 0, 255)
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / 'portrait.mp4'
            for rotation in (0, 90, -90):
                with self.subTest(rotation=rotation):
                    pixels = np.rot90(image, -rotation // 90).copy()
                    with av.open(str(path), 'w') as output:
                        stream = output.add_stream('mpeg4', rate=25)
                        stream.codec_context.height, stream.codec_context.width = pixels.shape[:2]
                        if rotation:
                            stream.set_display_rotation(rotation)
                        output.mux(stream.encode(av.VideoFrame.from_ndarray(pixels, format='rgb24')))
                        output.mux(stream.encode(None))
                    video = decoder.events(path, portrait="off")
                    with contextlib.closing(video):
                        payload, header = next((p, h) for k, p, h in video if k == "video")
                        self.assertEqual(header["portrait_aspect"], 9 / 16)
                        raster = np.frombuffer(payload, dtype=np.uint8).reshape(420, 560, 3)
                        self.assertGreater(raster[10, 280, 0], 220)
                        self.assertGreater(raster[-10, 280, 2], 220)
                    for kind, payload, header in decoder.events(path):
                        if kind == 'video':
                            self.assertEqual(header['portrait_aspect'], 9 / 16)
                            raster = np.frombuffer(payload, dtype=np.uint8).reshape(420, 560, 3)
                            self.assertGreater(raster[210, 10, 2], 220)
                            self.assertGreater(raster[210, -10, 0], 220)
                            break
                    else:
                        self.fail("No portrait frame decoded")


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

    def test_wide_preserves_edges_in_fixed_signal_raster(self):
        for width, sar, border in [(640, 1, 70), (720, Fraction(8, 9), 70), (720, Fraction(32, 27), 0)]:
            stream = SimpleNamespace(sample_aspect_ratio=sar, codec_context=SimpleNamespace(field_order=1))
            for mode in ("auto", "tff"):
                frame = av.VideoFrame.from_ndarray(np.full((480, width, 3), 255, np.uint8), format="rgb24")
                frame.pts, frame.time_base = 0, Fraction(1, 30)
                converter = decoder.VideoConverter(stream, mode, wide=True)
                results = list(converter.convert(frame)) + list(converter.flush())
                self.assertEqual(len(results), 1 if mode == "auto" else 2)
                for result, _, _ in results:
                    pixels = result.to_ndarray()
                    expected = np.zeros_like(pixels)
                    expected[:, border:560-border] = 255
                    np.testing.assert_array_equal(pixels, expected)
        for mode, height in (("auto", 420), ("tff", 210)):
            frames = [e for e in decoder.events(self.progressive, mode=mode, wide=True) if e[0] == "video"]
            self.assertEqual(len(frames), 25 if mode == "auto" else 50)
            for _, payload, header in frames:
                self.assertEqual((header["width"], header["height"]), (560, height))
                rgb = np.frombuffer(payload, np.uint8).reshape(height, 560, 3)
                for channel, x in enumerate((0, 280, 559)):
                    self.assertGreater(rgb[:, x, channel].min(), 250)

    def test_forced_field_order_with_odd_chroma_height(self):
        stream = SimpleNamespace(sample_aspect_ratio=1, codec_context=SimpleNamespace(field_order=1))
        image = np.zeros((554, 750, 3), dtype=np.uint8)
        image[::2] = 255
        for mode, first in (("tff", 0), ("bff", 1)):
            with self.subTest(mode=mode):
                frame = av.VideoFrame.from_ndarray(image, format="rgb24").reformat(format="yuv420p")
                frame.pts, frame.time_base = 0, Fraction(1, 60)
                converter = decoder.VideoConverter(stream, mode)
                fields = list(converter.convert(frame)) + list(converter.flush())
                self.assertEqual([p for _, p, _ in fields], [first, first ^ 1])
                for field, parity, _ in fields:
                    self.assertEqual((field.width, field.height), (560, 210))
                    self.assertAlmostEqual(field.to_ndarray().mean(), 255 * (1 - parity), delta=5)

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
        args = SimpleNamespace(path=path, position=0, field_order="auto", deinterlace=False,
                               decode_threads=0, video_only=False, portrait="auto", wide=False)
        left, right = socket.socketpair()
        with left, right:
            decoder.stream_movie(left, args)
            size = struct.unpack("<I", right.recv(4))[0]
            header = json.loads(right.recv(size))
            self.assertEqual(header["type"], "error")
            self.assertEqual(header["reason"], "invalid_media")
            self.assertIn(path.name, header["message"])
            self.assertNotIn(str(self.root), header["message"])
            self.assertNotIn("InvalidDataError", header["message"])

    def test_h264_frame_threading_and_video_only_preview(self):
        from startup_media import create_startup_fixture
        clip = create_startup_fixture(self.root / 'threaded.mp4')
        for threads in [16, 32]:
            with self.subTest(threads=threads):
                samples_before_video = 0
                generator = decoder.events(clip, decode_threads=threads)
                for kind, _, header in generator:
                    if kind == 'audio':
                        samples_before_video += header['samples']
                    if kind == 'video':
                        break
                generator.close()
                # The real codec, not a mocked queue: formerly playback would
                # stop consuming here with its 24000-sample PCM cap reached.
                self.assertGreaterEqual(samples_before_video, 24000)
                preview = list(decoder.events(clip, .8, decode_threads=threads, video_only=True))
                self.assertFalse(any(k == 'audio' for k, _, _ in preview))
                frames = [h for k, _, h in preview if k == 'video']
                self.assertGreater(len(frames), 0)
                self.assertGreaterEqual(frames[0]['pts'], .8)
                self.assertLess(frames[0]['pts'], .85)

    def test_wmv_pcm_timestamps_survive_seek(self):
        from startup_media import create_startup_fixture
        clip = create_startup_fixture(self.root / 'timestamp.wmv', 'wmv')
        events = list(decoder.events(clip, .8))
        chunks = [h for k, _, h in events if k == 'audio']
        self.assertGreater(len(chunks), 0)
        self.assertTrue(all(h['pts'] >= .8 - 1 / 48000 for h in chunks))
        self.assertTrue(all(0 <= b['pts'] - a['pts'] < .1 for a, b in zip(chunks, chunks[1:])))
        self.assertLess(chunks[-1]['pts'], 3.2)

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
