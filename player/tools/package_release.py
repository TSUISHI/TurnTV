"""Package tested Windows binaries and derive all published hashes from bytes."""
import argparse
import hashlib
import os
import shutil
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
    if not (args.directory / 'Updater.exe').is_file():
        parser.error('Updater.exe is required in the Windows package')
    args.output.mkdir(parents=True, exist_ok=True)
    # Automatic updates replace only the player. The ZIP is the complete install.
    shutil.copyfile(args.directory / 'turnTVPlayer.exe', args.output / 'TurnTVPlayer.exe')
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

- 16:9モニターで4:3動画の上下を切らず、左右に黒帯を付けて中央に表示します。
- 起動時に新版を確認します。「はい」を選ぶと更新ファイルを検証して同じ場所にインストールし、再起動します。

### What's new

- The 16:9 monitor centers 4:3 video with black side bars and preserves the full picture.
- The player checks for updates at startup. Choose Yes to verify, install in place and restart.

### Download / ダウンロード

- ZIPをすべて展開し、同じフォルダーの turnTVPlayer.exe を起動してください。Pythonのインストールは不要です。
- Extract the entire ZIP and keep turnTVPlayer.exe, Updater.exe, turntv_decoder.exe and turntv.dll together. The standalone EXE is for updates only.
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
