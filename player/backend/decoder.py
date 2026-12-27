"""turnTVPlayer decoder: timestamped RGB frames/fields and stereo PCM over loopback.

Default: separatefields preserves both source instants. Optional BWDIF emits one frame per field.
Godot presents each 560x210 field on its matching lines of a 560x420 raster.
"""
from __future__ import annotations

import argparse
from collections import deque
from fractions import Fraction
import json
import math
import socket
import struct
import sys
from pathlib import Path

WIDTH, HEIGHT, AUDIO_RATE = 560, 420, 48000

# These Amagi HLS feeds use extensionless video segments with the actual
# fMP4 filename in a query parameter. Keep normal HLS checks for other inputs.
NEWS_PLAYLISTS = frozenset({
    "https://cdn-apne1.tsv2.amagi.tv/linear/amg01287-rakutentvjapan-news1hlscmaf-rakutenjp/playlist.m3u8",
    "https://cdn-uw2-prod.tsv2.amagi.tv/linear/amg01287-rakutentvjapan-news4-cmaf-rakutenjp/playlist.m3u8",
    "https://cdn-uw2-prod.tsv2.amagi.tv/linear/amg01287-rakutentvjapan-news5-cmaf-rakutenjp/playlist.m3u8",
})


def send(sock, kind, data=b"", **metadata):
    header = json.dumps(dict(type=kind, bytes=len(data), **metadata),
                        ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    sock.sendall(struct.pack("<I", len(header)) + header)
    if len(data):
        sock.sendall(data)


def crop_rect(width, height, sar=Fraction(1), interlaced=False):
    """Centered monitor crop, accounting for non-square DVD/DV pixels."""
    # Keep rational DVD pixel ratios exact before rounding down to even rows.
    sar = sar or 1
    if not math.isfinite(sar) or sar <= 0:
        sar = 1
    sar = Fraction(sar)
    x, y = 4, 3
    cw = min(width, int(height * x / (y * sar)))
    ch = min(height, int(width * sar * y / x))
    # Chroma alignment; interlaced vertical cropping must preserve line parity.
    align = 4 if interlaced else 2
    cw = max(2, cw // 2 * 2)
    ch = max(align, ch // align * align)
    return cw, ch, ((width - cw) // 4) * 2, ((height - ch) // (2 * align)) * align


def graph_for(frame, filters):
    import av
    graph = av.filter.Graph()
    previous = graph.add_buffer(template=frame)
    for name, args in filters:
        node = graph.add(name, args)
        previous.link_to(node)
        previous = node
    previous.link_to(graph.add("buffersink"))
    graph.configure()
    return graph


def pull_all(graph):
    import av
    while True:
        try:
            yield graph.pull()
        except (av.error.BlockingIOError, av.error.EOFError):
            return


def plane_signature(frame, parity=None):
    """Compare original luma rows with separatefields output to read actual TFF/BFF.

    PyAV exposes interlaced_frame but not AV_FRAME_FLAG_TOP_FIELD_FIRST. Reading
    the separated luma rows avoids assuming a codec-wide field order, including
    streams whose field order changes. Equal fields use the codec fallback.
    """
    plane = frame.planes[0]
    raw = memoryview(plane)
    rows = min(8, frame.height // 2) if parity is not None else min(8, frame.height)
    return b"".join(raw[((2 * y + parity) if parity is not None else y) * plane.line_size:
                        ((2 * y + parity) if parity is not None else y) * plane.line_size + min(frame.width, 128)]
                    for y in range(rows))


class VideoConverter:
    def __init__(self, stream, mode="auto", deinterlace=False, portrait="auto", live=False, wide=False):
        self.wide = wide
        self.stream, self.mode = stream, mode
        self.deinterlace = deinterlace
        self.portrait = portrait
        self.live = live
        self.key = None
        self.portrait_aspect = 0.0
        self.separator = self.converter = None
        self.orders = deque()

    def convert(self, frame):
        interlaced = self.mode in ("tff", "bff") or (self.mode == "auto" and frame.interlaced_frame)
        sar = self.stream.sample_aspect_ratio or Fraction(1)
        rotation = getattr(frame, "rotation", 0)
        key = frame.width, frame.height, frame.format.name, interlaced, sar, rotation
        if key != self.key:
            if self.separator is not None:
                self.separator.push(None)
                yield from self._separated()
            self.key = key
            # Display matrices give counterclockwise degrees. Combine phone
            # orientation with the clockwise turn into the CRT's raster.
            aspect = frame.width * float(sar if sar > 0 else 1) / frame.height
            if abs(rotation) == 90:
                aspect = 1.0 / aspect
            # Local files keep the initial choice across format changes.
            # A live stream can switch sources while the channel stays open.
            if self.portrait == "auto" and not self.live:
                self.portrait = "always" if aspect < 1.0 else "crop"
            self.sideways = self.portrait == "always" and aspect >= 1.0
            self.portrait_aspect = aspect if self.portrait != "crop" and aspect < 1.0 else 0.0
            # Off honors phone metadata without turning the CRT raster.
            crt_turn = 0 if self.portrait == "off" else 90
            self.turn = (crt_turn - rotation) % 360 if self.portrait_aspect else 0
            if self.sideways:
                # Untagged sideways recordings already have a horizontal raster.
                self.portrait_aspect = 1.0 / aspect
                self.turn = -rotation % 360
            self.separator = self.converter = None
            self.orders.clear()
        if interlaced and self.deinterlace:
            if self.separator is None:
                self.separator = graph_for(frame, [
                    ("bwdif", f"mode=send_field:parity={self.mode}:deint=all")])
            self.separator.push(frame)
            yield from self._separated()
        elif interlaced:
            # FFmpeg separates before scaling/converting chroma; fields never mix.
            if self.separator is None:
                # separatefields requires even row counts in every plane.
                # Trim only at the bottom to preserve top/bottom line parity
                # (e.g. 554 lines of 4:2:0 have 277 chroma rows).
                height = frame.height
                while height > 0 and (height % 2 or frame.format.chroma_height(height) % 2):
                    height -= 1
                filters = []
                if 0 < height < frame.height:
                    filters.append(("crop", f"iw:{height}:0:0:exact=1"))
                if self.mode != "auto":
                    filters.append(("setfield", self.mode))
                self.separator = graph_for(frame, filters + [("separatefields", "")])
            fallback = 1 if int(self.stream.codec_context.field_order) in (3, 4) else 0
            forced = {"tff": 0, "bff": 1}.get(self.mode)
            self.orders.append(dict(top=plane_signature(frame, 0), bottom=plane_signature(frame, 1),
                                    first=forced, fallback=fallback, index=0))
            self.separator.push(frame)
            yield from self._separated()
        else:
            yield self._resize(frame, -1)

    def _separated(self):
        for field in pull_all(self.separator):
            if self.deinterlace:
                yield self._resize(field, -1, deinterlaced=True)
                continue
            record = self.orders[0]
            if record["first"] is None:
                signature = plane_signature(field)
                top, bottom = signature == record["top"], signature == record["bottom"]
                record["first"] = (0 if top else 1) if top != bottom else record["fallback"]
            parity = record["first"] ^ record["index"]
            record["index"] += 1
            if record["index"] == 2:
                self.orders.popleft()
            yield self._resize(field, parity)

    def _resize(self, frame, parity, deinterlaced=False):
        interlaced = parity >= 0
        if self.converter is None:
            filters = []
            w, h = WIDTH, HEIGHT // 2 if interlaced else HEIGHT
            if self.wide and not self.portrait_aspect:
                # The CRT stretches 560x420 to 16:9. Fit in display space, then
                # pad RGB so both fields have the same centered, black borders.
                sar = self.stream.sample_aspect_ratio or 1
                ratio = frame.width * (sar if sar > 0 else 1) * 9 / (frame.height * (2 if interlaced else 1) * 16)
                if ratio < 1:
                    w = max(2, 2 * round(WIDTH * ratio / 2))
                else:
                    h = max(2, 2 * round(h / ratio / 2))
            elif not self.portrait_aspect:
                full_height = frame.height * (2 if interlaced else 1)
                cw, ch, cx, cy = crop_rect(frame.width, full_height, self.stream.sample_aspect_ratio, interlaced)
                if interlaced:
                    ch, cy = ch // 2, cy // 2
                filters.append(("crop", f"{cw}:{ch}:{cx}:{cy}"))
            # Scale before transposing so even 4K input rotates only a small raster.
            if self.turn in (90, 270):
                w, h = h, w
            filters.extend([("scale", f"{w}:{h}:flags=bicubic"), ("format", "pix_fmts=rgb24")])
            if self.turn in (90, 270):
                filters.append(("transpose", "clock" if self.turn == 90 else "cclock"))
            elif self.turn == 180:
                filters.extend([("hflip", ""), ("vflip", "")])
            if self.wide and not self.portrait_aspect and (w != WIDTH or h != (HEIGHT // 2 if interlaced else HEIGHT)):
                filters.append(("pad", f"{WIDTH}:{HEIGHT // 2 if interlaced else HEIGHT}:(ow-iw)/2:(oh-ih)/2:black"))
            self.converter = graph_for(frame, filters)
        self.converter.push(frame)
        result = self.converter.pull()
        return result, parity, deinterlaced

    def flush(self):
        if self.separator is not None:
            self.separator.push(None)
            yield from self._separated()


def is_network(path):
    return str(path).lower().startswith(("http://", "https://"))


class NoVideoError(ValueError):
    pass


def input_options(path):
    if not is_network(path):
        return {}
    protocols = "http,https,tcp,tls,crypto"
    options = {"protocol_whitelist": protocols}
    if str(path) in NEWS_PLAYLISTS:
        # The CDN also returns malformed responses on reused connections.
        options.update(extension_picky="0", http_persistent="0")
    return dict(timeout=(15.0, 15.0), options=options)


def events(path, position=0.0, mode="auto", deinterlace=False, decode_threads=0, video_only=False,
           portrait="auto", wide=False):
    import av
    with av.open(str(path), **input_options(path)) as container:
        if not container.streams.video:
            raise NoVideoError("No video track found.")
        video = container.streams.video[0]
        if str(path) in NEWS_PLAYLISTS:
            # The first rendition is only 216p. Prefer the smallest one
            # that covers the player's 420-line raster after the 4:3 crop.
            video = min((s for s in container.streams.video if s.codec_context.height >= HEIGHT),
                        key=lambda s: s.codec_context.height, default=video)
        video.codec_context.thread_type = "AUTO"
        video.codec_context.thread_count = decode_threads or (4 if is_network(path) else 0)
        audio = None if video_only else next(iter(container.streams.audio), None)
        origin = float(container.start_time or 0) / av.time_base
        fps = float(video.average_rate or video.guessed_rate or 30)
        if not math.isfinite(fps) or fps <= 0:
            fps = 30.0
        duration = float(container.duration or 0) / av.time_base
        yield "info", b"", dict(duration=duration, fps=fps, audio=audio is not None,
                                width=WIDTH, height=HEIGHT, position=position,
                                field_order=int(video.codec_context.field_order),
                                video_codec=video.codec_context.name,
                                audio_codec=audio.codec_context.name if audio else None,
                                decode_threads=decode_threads)
        # Seek to a video keyframe with preroll, then discard by PTS. Avoid
        # byte-oriented near-start MPEG-PS seeks, which can split MP2 packets.
        if position > 2.0:
            container.seek(int((position + origin - 2.0) / video.time_base),
                           stream=video, backward=True, any_frame=False)
        converter = VideoConverter(video, mode, deinterlace, portrait, live=is_network(path), wide=wide)
        resampler = av.AudioResampler(format="flt", layout="stereo", rate=AUDIO_RATE) if audio else None
        fallback_time = origin + position
        streams = [video] + ([audio] if audio else [])

        def video_event(result, parity, deinterlaced):
            timestamp = float(result.pts * result.time_base) - origin
            if timestamp + 0.000001 < position:
                return None
            # Export RGB directly when FFmpeg has no row padding. For padded
            # strides NumPy packs the visible columns in a single native copy.
            plane = result.planes[0]
            if plane.line_size == WIDTH * 3:
                payload = memoryview(plane)[:WIDTH * 3 * result.height]
            else:
                import numpy as np
                payload = np.ndarray((result.height, WIDTH * 3), dtype=np.uint8,
                                     buffer=plane, strides=(plane.line_size, 1)).tobytes()
            return "video", payload, dict(pts=timestamp, parity=parity, deinterlaced=deinterlaced,
                                         width=WIDTH, height=result.height, portrait_aspect=converter.portrait_aspect,
                                         sideways=converter.sideways)

        audio_source_next = None
        audio_output_next = None

        def audio_events(frame, packet_time=None):
            nonlocal audio_source_next, audio_output_next
            input_start = origin + position
            if frame is not None:
                if frame.pts is None:
                    input_start = audio_source_next if audio_source_next is not None else packet_time
                    if input_start is None:
                        input_start = origin + position
                    # Keep the stream's established clock units. Switching a
                    # WMAv2 flush frame from milliseconds to samples confuses
                    # the resampler's fixed input time base and creates a gap.
                    frame.time_base = frame.time_base or Fraction(1, frame.sample_rate)
                    frame.pts = round(input_start / frame.time_base)
                input_start = float(frame.pts * frame.time_base)
                audio_source_next = input_start + frame.samples / frame.sample_rate
            for samples in resampler.resample(frame):
                if samples.pts is not None:
                    absolute_time = float(samples.pts * samples.time_base)
                else:
                    absolute_time = audio_output_next if audio_output_next is not None else input_start
                audio_output_next = absolute_time + samples.samples / AUDIO_RATE
                timestamp = absolute_time - origin
                trim = max(0, round((position - timestamp) * AUDIO_RATE))
                if trim >= samples.samples:
                    continue
                pcm = samples.to_ndarray().reshape(-1, 2)[trim:]
                yield "audio", pcm.astype("<f4", copy=False).tobytes(), dict(
                    pts=timestamp + trim / AUDIO_RATE, samples=len(pcm))

        decoded_streams = set()
        skipped_seek_packets = 0
        # Live HLS starts near the edge of a sliding playlist. Its container
        # start can precede the first received packet by minutes or hours.
        align_start = position == 0 and (is_network(path) or container.format.name == "hls")
        for packet in container.demux(streams):
            if align_start and packet.pts is not None:
                origin = float(packet.pts * packet.time_base)
                fallback_time = origin
                align_start = False
            try:
                decoded = packet.decode()
            except av.error.InvalidDataError:
                # MPEG program streams may seek into an incomplete audio packet.
                # Only recover before that stream's first successfully decoded
                # frame after a seek; ongoing corruption remains an error.
                if position > 0 and packet.stream.index not in decoded_streams and skipped_seek_packets < 256:
                    skipped_seek_packets += 1
                    continue
                raise
            for frame in decoded:
                decoded_streams.add(packet.stream.index)
                if isinstance(frame, av.VideoFrame):
                    if frame.pts is None:
                        frame.time_base = Fraction(1, 90000)
                        frame.pts = round(fallback_time * 90000)
                    if not frame.duration:
                        frame.duration = max(1, round(1 / fps / frame.time_base))
                    fallback_time = float(frame.pts * frame.time_base) + 1 / fps
                    for result, parity, deinterlaced in converter.convert(frame):
                        event = video_event(result, parity, deinterlaced)
                        if event:
                            yield event
                else:
                    yield from audio_events(frame, float(packet.pts * packet.time_base) if packet.pts is not None else None)
        for result, parity, deinterlaced in converter.flush():
            event = video_event(result, parity, deinterlaced)
            if event:
                yield event
        if resampler:
            yield from audio_events(None)
        yield "eof", b"", {}


def stream_movie(sock, args):
    import av
    try:
        for kind, payload, metadata in events(args.path, max(0, args.position), args.field_order,
                                              args.deinterlace, args.decode_threads, args.video_only, args.portrait, args.wide):
            send(sock, kind, payload, **metadata)
    except av.error.InvalidDataError:
        # Do not expose the full local path in the player's error dialog.
        send(sock, "error", reason="invalid_media",
             message=f"Invalid or unsupported media: {'IPTV' if is_network(args.path) else Path(args.path).name}")
    except NoVideoError as exc:
        send(sock, "error", reason="no_video", message=str(exc))
    except ConnectionError:
        raise
    except Exception as exc:
        detail = "IPTV stream unavailable" if is_network(args.path) else str(exc)
        send(sock, "error", message=f"{type(exc).__name__}: {detail}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--token", required=True)
    parser.add_argument("--position", type=float, default=0)
    parser.add_argument("--field-order", choices=("auto", "tff", "bff", "progressive"), default="auto")
    parser.add_argument("--deinterlace", action="store_true")
    parser.add_argument("--portrait", choices=("auto", "always", "off", "crop"), default="auto")
    parser.add_argument("--decode-threads", type=int, choices=range(65), default=0)
    parser.add_argument("--wide", action="store_true", help="Fit within 16:9 before encoding the fixed 560x420 raster")
    parser.add_argument("--video-only", action="store_true")
    # pathlib would turn https:// into https:/ and break signed URLs.
    parser.add_argument("path")
    args = parser.parse_args()
    with socket.create_connection(("127.0.0.1", args.port), timeout=10) as sock:
        sock.settimeout(None)
        sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        try:
            send(sock, "hello", token=args.token)
            stream_movie(sock, args)
        except ConnectionError:
            # Stop, seek and quit can disconnect even while sending an error.
            return


if __name__ == "__main__":
    main()
