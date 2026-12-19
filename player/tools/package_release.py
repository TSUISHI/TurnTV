"""Package tested Windows binaries and derive all published hashes from bytes."""
import argparse
import hashlib
import os
from pathlib import Path
import zipfile


def sha256(path):
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(block)
    return digest.hexdigest().upper()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('directory', type=Path)
    parser.add_argument('--output', type=Path, default=Path('dist/release'))
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    files = sorted(p for p in args.directory.rglob('*') if p.is_file() and p.name != 'SHA256SUMS.txt')
    (args.directory / 'SHA256SUMS.txt').write_text(''.join(
        f'{sha256(p)}  {p.relative_to(args.directory).as_posix()}\n' for p in files), encoding='utf-8')
    archive = args.output / 'turnTVPlayer-Windows-x64.zip'
    with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as output:
        for path in sorted(p for p in args.directory.rglob('*') if p.is_file()):
            output.write(path, path.relative_to(args.directory).as_posix())
    digest = sha256(archive)
    (args.output / (archive.name + '.sha256')).write_text(f'{digest}  {archive.name}\n', encoding='utf-8')
    version = (Path(__file__).resolve().parents[1] / 'VERSION').read_text(encoding='utf-8').strip()
    notes = f'''## TurnTVPlayer v{version} — Windows x64

- New original CRT TV icon in the taskbar, title bar and turnTVPlayer.exe. The Godot logo no longer appears at startup.
- The on-screen Prev Ch. and Next Ch. buttons now skip unavailable stations like Left and Right, stopping after one pass.
- Failed playlist entries are marked ✕. Retry to clear the mark or remove marked entries together.
- Left and Right skip unavailable stations in the selected direction and stop after one pass.
- Open Windows shortcuts in the file picker to browse their destination folders.
- Fixed video playback for the NTV NEWS, FNN Prime Online and MBS News feeds listed by Free-TV.
- Press F9 to open the playlist. Play an HTTP(S) stream or import a UTF-8 M3U/M3U8 channel list from a file or URL.
- Left and Right change stations during IPTV playback and seek in local videos. Page Up and Page Down include local files.
- Station names, order and the last selection are saved locally. URLs are stored in plain text.

タスクバーと実行ファイルのアイコンをオリジナルのブラウン管テレビに変更し、起動時のGodotロゴを表示しないようにしました。
画面上の「前の局」「次の局」ボタンも、左右キーと同じく受信できない局を飛ばして選局します。
映像が出なかった項目には✕が付きます。再生できると印が消えます。「✕を一括削除」で印のある項目だけを一覧から外せます。
左右キーでの選局時は受信できない局を同じ方向に飛ばし、一周しても受信できなければ停止します。

F9でプレイリストを開きます。IPTV視聴中は左右キーで選局でき、局名が左上に短く表示されます。局名・並び順・最後の選択は自動保存されます。

- Extract the entire ZIP and keep turnTVPlayer.exe, turntv_decoder.exe and turntv.dll together. Python installation is not required.
- Binary checksums are inside SHA256SUMS.txt; the downloadable .sha256 verifies the ZIP itself.

Source: `{os.environ.get('GITHUB_SHA', 'local build')}`

### SHA-256: {archive.name}

```text
{digest}
```

[使い方 / Guide](https://github.com/TSUISHI/TurnTV/blob/player-v{version}/player/README.md)
'''
    (args.output / 'release-notes.md').write_text(notes, encoding='utf-8')
    print(f'SHA256 {archive.name}: {digest}')
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as stream:
            stream.write(notes)


if __name__ == '__main__':
    main()
