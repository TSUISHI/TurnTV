"""Short A/V fixtures requiring no external ffmpeg executable."""
from fractions import Fraction
from pathlib import Path

import av
import numpy as np


def create_startup_fixture(path, kind='mp4', frames=90):
    path = Path(path)
    video_codec, audio_codec = ('libx264', 'aac') if kind == 'mp4' else ('wmv2', 'wmav2')
    with av.open(str(path), 'w') as container:
        video = container.add_stream(video_codec, rate=30)
        video.codec_context.width = 640
        video.codec_context.height = 360
        video.codec_context.pix_fmt = 'yuv420p'
        if kind == 'mp4':
            video.codec_context.max_b_frames = 3
            video.options = {'preset': 'fast'}
        audio = container.add_stream(audio_codec, rate=48000)
        audio.codec_context.layout = 'stereo'
        audio.codec_context.bit_rate = 128000
        base = np.arange(640, dtype=np.uint16)[None, :]
        for index in range(frames):
            rgb = np.zeros((360, 640, 3), dtype=np.uint8)
            rgb[:, :, 0] = (base + index * 11) % 256
            rgb[:, :, 1] = ((base // 2) + index * 7) % 256
            rgb[:, :, 2] = 100
            frame = av.VideoFrame.from_ndarray(rgb, format='rgb24')
            frame.pts, frame.time_base = index, Fraction(1, 30)
            container.mux(video.encode(frame))
            times = (np.arange(1600) + index * 1600) / 48000
            signal = (.1 * np.sin(times * 440 * 2 * np.pi)).astype(np.float32)
            pcm = av.AudioFrame.from_ndarray(np.stack([signal, signal]), format='fltp', layout='stereo')
            pcm.sample_rate = 48000
            pcm.pts, pcm.time_base = index * 1600, Fraction(1, 48000)
            container.mux(audio.encode(pcm))
        container.mux(video.encode(None))
        container.mux(audio.encode(None))
    return path
