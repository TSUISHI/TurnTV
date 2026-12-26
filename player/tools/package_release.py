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

### 更新内容

- 「映像調整」→「モニター」で **4:3（標準）** と **16:9（地デジ）** を切り替えられます。16:9の動画は16:9を選ぶと左右まで表示できます。RF処理の内部解像度はどちらも560×420です。
- 映像上でマウスホイールを回すと、10～800%の範囲で拡大・縮小できます。画面比率と倍率は次回起動時にも引き継ぎます。
- 上先行（TFF）または下先行（BFF）に設定すると、一部の動画で読み取りエラーが出る問題を修正しました。

### What's new

- Select **4:3** or **16:9** under **Picture → Monitor**. The 16:9 setting shows the full width of widescreen videos while retaining the 560×420 RF signal raster.
- Scroll over the picture to zoom from 10% to 800%. The player remembers both the monitor setting and zoom level.
- Fixed a playback error for certain video dimensions when forcing top or bottom field first.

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
