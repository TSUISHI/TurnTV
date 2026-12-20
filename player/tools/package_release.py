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

### CRT rotation and sideways playback

- Under **Picture → CRT rotation**, select **90° clockwise** or **90° counterclockwise** to rotate the current video. Auto remembers the last direction you chose. The initial direction is clockwise.
- **Show portrait videos sideways** defaults to **Auto**. Portrait videos stay upright unless you select a 90° rotation. Choose **On** to keep them sideways or **Off** to keep them upright.
- **180°** leaves the picture upside down. The controls stay upright. Setting **CRT rotation** to **Off** disables rotation until you select **Auto**, even after a restart.

### ブラウン管回転と横倒し表示

- 「映像調整」→「ブラウン管回転」で「右90°」「左90°」を選べます。初期の向きは右回転で、最後に選んだ方向をユーザーごとに記憶します。
- 「縦長を横に倒す」の初期設定は「自動」です。通常は正立し、右90°・左90°を指定したときだけ横倒しになります。「有効」で横倒し、「無効」で正立に固定できます。
- 「180°」では映像だけが上下逆になります。「ブラウン管回転」を「無効」にすると、再起動しても「自動判定」を選ぶまで無効のままです。

### Download / ダウンロード

- ZIPをすべて展開し、同じフォルダーの turnTVPlayer.exe を起動してください。Pythonのインストールは不要です。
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
