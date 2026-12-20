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

### Portrait video and CRT rotation

- Open a video file to detect its orientation. Portrait videos fit the window without cropping.
- Choose **Picture → Portrait mode** to override Auto. Use **Always portrait** for sideways recordings, **Off** for the original 4:3 crop or **180°** for an upside-down picture. Controls stay upright.
- Portrait processing defaults to clockwise. Auto remembers your preferred direction for each Windows account. **Off** stays in effect across files and restarts until you select **Auto**.

### 縦長動画とブラウン管回転

- 初期設定ではファイルを開くときに向きを自動判定し、縦長動画は上下を切らずに表示します。
- 「映像調整」→「ブラウン管回転」で「常に縦長」「無効」「180°」に変更できます。操作画面は回転しません。
- 初期設定は右回転です。変更した向きはWindowsユーザーごとに記憶します。「無効」はファイルを開き直しても再起動しても、「自動判定」を選ぶまで維持されます。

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
