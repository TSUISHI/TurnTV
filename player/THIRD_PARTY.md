# Dependencies and notices

turnTVPlayer shares TurnTV's code, CRT shaders and a bezel ported from the author's game in development under
this repository's `LICENCE`. The decoder uses PyAV (BSD-3-Clause), NumPy (BSD and
bundled notices), FFmpeg libraries shipped in the installed PyAV wheel, and a
PyInstaller bootloader (GPL with its distribution exception).

The Windows build copies license files supplied by installed dependency wheels
to `dependency-licenses/`. FFmpeg's enabled codecs and license depend on the PyAV
wheel/build. Consult its bundled notices, [PyAV](https://github.com/PyAV-Org/PyAV),
and [FFmpeg's legal page](https://ffmpeg.org/legal.html) before distributing a
modified decoder. Decoder and player source are in this repository. No media is
included in the distribution; regression tests generate synthetic media locally.

The Windows image receiver links godot-cpp 10.0.1 (MIT).
Its license is included as `dependency-licenses/godot-cpp.md`.
