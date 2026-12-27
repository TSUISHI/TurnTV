# TurnTV & TurnTVPlayer

English | [日本語](README_ja.md)

**TurnTVPlayer** plays local videos and IPTV streams with the look of a CRT television. Drop in a recording, double-click the picture for borderless playback, and adjust the scanlines, color bleed and reflections on the bezel while you watch.

**TurnTV** applies the same NTSC and CRT effects to a live region of your Windows desktop. You can use it to preview pixel art as you draw.

## Download for Windows x64

| App | Use it to | Download |
|---|---|---|
| **TurnTVPlayer** | Watch IPTV and play local videos | [Download TurnTVPlayer v1.3.2 (ZIP)](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.2/turnTVPlayer-Windows-x64.zip) |
| **TurnTV** | View a live area of your desktop | [Download TurnTV v1.0.5 (EXE)](https://github.com/TSUISHI/TurnTV/releases/download/v1.0.5/TurnTV_v1.0.5.exe) |

[TurnTVPlayer release notes and SHA-256](https://github.com/TSUISHI/TurnTV/releases/tag/player-v1.3.2) · [TurnTV release notes](https://github.com/TSUISHI/TurnTV/releases/tag/v1.0.5)

**TurnTVPlayer v1.3.2 ZIP — SHA-256**

```text
51E900AA16D95C0D238296DB4675F0AC17DD119CB633D8E449778EC1FB2EF02D
```

**Previous TurnTVPlayer versions (Windows x64 ZIP)**  [v1.3.1](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.1/turnTVPlayer-Windows-x64.zip) · [v1.3.0](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.0/turnTVPlayer-Windows-x64.zip) · [v1.2.7](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.7/turnTVPlayer-Windows-x64.zip) · [v1.2.6](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.6/turnTVPlayer-Windows-x64.zip) · [v1.2.5](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.5/turnTVPlayer-Windows-x64.zip) · [v1.2.4](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.4/turnTVPlayer-Windows-x64.zip) · [v1.2.3](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.3/turnTVPlayer-Windows-x64.zip) · [v1.2.2](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.2/turnTVPlayer-Windows-x64.zip) · [v0.1.2](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.2/turnTVPlayer-Windows-x64.zip) · [v0.1.1](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.1/turnTVPlayer-Windows-x64.zip) · [v0.1.0](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.0/turnTVPlayer-Windows-x64.zip)

**Previous TurnTV releases (Windows x64 EXE)**  [v1.0.4](https://github.com/TSUISHI/TurnTV/releases/download/v1.0.4/TurnTV_v1.0.4.exe) · [v1.0.3](https://github.com/TSUISHI/TurnTV/releases/download/v1.0.3/TurnTV_v1.0.3.exe) · [v1.0.2](https://github.com/TSUISHI/TurnTV/releases/download/v1.0.2/TurnTV_v1.0.2.exe)

## TurnTVPlayer

Starting with v1.2.2, TurnTVPlayer uses Japanese on systems with Japanese as the display language and English on all other systems. Channel names and file names stay as provided.

![TurnTVPlayer playing a 4:3 video with CRT scanlines and a reflective bezel](docs/images/turnTVPlayersample.png)

### Play a video on Windows

1. [Download the TurnTVPlayer ZIP](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.2/turnTVPlayer-Windows-x64.zip).
2. Extract the entire archive. Keep `turnTVPlayer.exe`, `Updater.exe`, `turntv_decoder.exe` and `turntv.dll` together. The packaged player includes its decoder, so you can run it without installing Python.
3. Start `turnTVPlayer.exe` and drop a video onto the window, or press **Ctrl+O**. Opening another video through Windows sends it to the running player.

The player uses the first video and audio tracks. Supported formats include MP4, MKV, AVI, MOV, WebM and MPEG, depending on the codecs available in the bundled FFmpeg libraries.

**Open → drive list → Network** lists computers and shared folders. Double-click an entry or enter a path such as `\\server\share` while discovery is running.

### Watch IPTV

Press **F9** or click **Playlist / IPTV** to open the playlist. In full screen, move the mouse and click **Playlist**.

| What you have | How to play it |
|---|---|
| A single HTTP or HTTPS stream, including HLS | Paste the URL and click **Play URL**. |
| A channel list URL | Paste the URL, click **Fetch M3U**, then double-click a station. |
| A UTF-8 M3U or M3U8 file | Drop it onto the player or open it with **Ctrl+O**. |

Press **← / →** or click **Prev Ch. / Next Ch.** to change stations. The channel name appears briefly in the upper left. Both skip local files and stations marked **✕**. If a station fails to start, the player continues in the same direction and stops after one full pass if none play.

Press **F9** to retry a station marked **✕**. The mark clears when the picture appears. **Remove ✕ items** removes all marked entries from the playlist and leaves the original files on disk.

You can rename and reorder stations in the playlist. The player saves your list and last selection automatically. Press Play after restarting to open that selection. URLs, including any credentials they contain, are stored locally in plain text. Take care when sharing the playlist file.

#### Six channels tested in Japan on December 20, 2026

[Download the sample playlist (M3U)](https://raw.githubusercontent.com/TSUISHI/TurnTV/main/docs/playlists/TurnTVPlayer-Japan-2026-12-20.m3u) · [View the channel list](docs/playlists/TurnTVPlayer-Japan-2026-12-20.m3u)

Drop the M3U file onto TurnTVPlayer and use **← / →** to switch between Weathernews LiVE, NHK WORLD JAPAN, Shop Channel, NTV NEWS, FNN Prime Online and MBS News. The last three news channels require **v1.2.3 or later**.

The stream URLs come from [Free-TV’s Japan list](https://github.com/Free-TV/IPTV/blob/master/lists/japan.md). Availability may change over time and varies by region.

Drag the picture or bezel with the left mouse button to move both together. Press **0** to center the picture and restore 100% zoom.

### Portrait video and CRT rotation

Under **Picture → CRT rotation**, choose **Auto** to detect orientation when opening a file. **Off** shows the full portrait video upright with horizontal scanlines. It stays off until you select Auto. **90° clockwise**, **90° counterclockwise** and **180°** override the current file. Controls always stay upright.

- **Show portrait videos sideways** defaults to **Auto**. In Auto, portrait videos stay upright until you explicitly select a 90° rotation. **On** keeps them sideways and **Off** keeps them upright. This setting does not affect landscape videos or override CRT rotation set to Off or 180°.
- Choosing either 90° direction also saves your preferred direction for Auto under your Windows account. The default is clockwise.
- For a sideways recording stored as landscape video, use either 90° direction to turn it upright. **180°** displays the centered picture upside down.

### What happens to the picture?

- **Landscape video.** Select **Picture → Monitor** to crop to 4:3 or fit the full picture in 16:9. The 16:9 setting centers 4:3 video with black side bars. Both modes use the same 560 × 420 RF raster. Scroll over the picture to zoom from 10% to 800%. The player accounts for non-square pixels in DVD and DV footage.
- **Interlaced motion.** For interlaced recordings, the player separates the fields before scaling. A 29.97 fps recording displays 59.94 fields per second, alternating between two sets of 210 lines. The previous field stays visible at 72% brightness by default. Adjust it from 0% to 100% under **Previous Field Level**.
- **Progressive playback.** Progressive video uses all 420 lines. For interlaced material, enable **Deinterlace** to reconstruct a full picture for each field with FFmpeg's BWDIF filter. You can override automatic field order with TFF or BFF.

To see every field separately, your display and GPU must keep up with the field rate. The player reports skipped fields in the status area.

### Playback controls

The seek intervals below apply to local files. On IPTV, Left and Right change stations even with Ctrl or Shift held down.

| Input | Action |
|---|---|
| F9 | Open the playlist |
| Page Up / Page Down | Previous or next playlist entry, including local files |
| Click the picture or press Space | Play or pause |
| Double-click the picture | Toggle borderless full screen |
| Move the mouse over the picture | Show playback controls. Click or drag the seek bar for local files |
| Right-click | Open or close picture settings (Picture) |
| ↑ / ↓ | Raise or lower volume by 3% |
| M | Mute or unmute |
| ← / → | Seek backward or forward 15 seconds |
| Ctrl + ← / → | Seek 60 seconds |
| Shift + ← / → | Seek 180 seconds |
| Ctrl + Shift + ← / → | Seek 600 seconds |
| F11 | Toggle full screen with the main controls visible |
| Esc | Leave full screen or close picture settings |

In full screen, move the mouse to reveal playback, 15-second skip, mute, volume and exit controls. The bar and pointer hide together after about 0.3 seconds of inactivity. Both stay visible while you use the bar, and the pointer stays visible while picture settings are open. The command name appears in the upper left for about 0.25 seconds.

### Save your favorite picture

Right-click to try **CRT Studio**, **Famicom RF** or **Lightweight**. Adjust the signal, phosphor mask, glow and bezel reflections, then click **Save Preset** at the bottom of the panel. Select **User** at the right end of the preset row to restore your saved settings. Trying other presets leaves your favorite intact.

The player remembers the last field order, window position and size when you exit. See the [player guide in Japanese](player/README.md) for more settings, build instructions and tests.

### Run TurnTVPlayer from source

With Godot 4.6 or later and Python 3.11 or later on your PATH, run these commands from the repository root. The Windows x64 native extension receives video and prepares images on a worker thread.

```powershell
python -m pip install -r player/backend/requirements.txt
godot --path . player/player.tscn
```

To rebuild the native extension, install Git and Visual Studio C++ build tools, then run `python -m pip install scons` and `python player/tools/build_windows.py --native-only`.

## TurnTV

### Preview a desktop region

Download [TurnTV v1.0.5 for Windows x64](https://github.com/TSUISHI/TurnTV/releases/tag/v1.0.5) and run `TurnTV_v1.0.5.exe`. This standalone executable is the desktop capture app. To run it from source, use `godot --path .`.

With multiple monitors, press **Left / Right** while selecting an area to switch monitors. You can also right-click the TV and choose **Select Capture Monitor**. After you drag to confirm, the TV returns to its original monitor. Press Esc to cancel reselection.

Right-click and enable **Reflective Bezel** to frame the picture at its original aspect ratio. **Reflection Opacity** defaults to 0.34. Set it to 0 to keep the frame and remove reflections.

When the desktop dims, drag a rectangle around the area you want to watch. The selected region updates live in a separate CRT window.

TurnTV uses Japanese when the Windows display language is Japanese and English otherwise.

If the region lies inside an application window, such as an icon in another app, it follows that window when you move it. To capture a fixed screen position, turn off **App Settings → Follow Window**. TurnTV ignores the desktop wallpaper and the taskbar. TurnTV v1.0.3 and later track windows directly without starting PowerShell. On first use, it extracts the bundled tracking DLL to your user profile.

| Input | Action |
|---|---|
| Left click | Select a new capture region |
| Left drag | Move the captured region |
| Middle-button drag | Move the window |
| Drag the window edge | Resize the window |
| Mouse wheel | Adjust zoom |
| Right click | Open or close the settings panel |
| Top-right X or Esc | Save settings and exit |

The reflective bezel is off by default in TurnTV. Enable it under **App Settings → Reflective Bezel**. The [English specification](SPEC_TurnTV.md) and [Japanese specification](SPEC_Turn_ja.md) describe desktop capture in detail.

<details>
<summary>Verify TurnTV_v1.0.5.exe with PowerShell</summary>

```powershell
Get-FileHash TurnTV_v1.0.5.exe -Algorithm SHA256
```

The SHA-256 hash below applies only to the desktop capture executable.

```text
4C1DC89A37CE0B22DBCD5739A7DE558F8DAD864FF95E5C089377CE3F2AA98DC8
```

</details>

## CRT effects and performance

Both apps use Godot 4.6 with the GL Compatibility renderer. The first shader simulates the NTSC composite signal. The second draws the CRT image at the window's display resolution. The bezel shader reflects the processed image along the four edges, blurring and fading it toward the outer rim.

If playback slows down at high resolutions, try **Lightweight**. For finer control, reduce halation, RGB convergence and horizontal sharpness, then try a smaller window. In TurnTV, increasing the capture interval can also reduce CPU usage.

The two-stage pipeline and bezel were ported from the author's game in development. [ShaderGlass](https://github.com/mausimus/ShaderGlass) inspired the presets and optical effects. [famicom-rf-hackrf-decoder](https://github.com/GOROman/famicom-rf-hackrf-decoder) informed the simulation of sync instability, tuning error, color burst variation and RF noise. The shaders were implemented for this project in Godot.
