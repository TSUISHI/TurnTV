"""Build the Windows player plus its bundled decoder; does not change TurnTV."""
import argparse
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def run(*args):
    subprocess.run([str(a) for a in args], check=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--godot', default=os.environ.get('GODOT', 'godot'))
    parser.add_argument('--native-only', action='store_true')
    parser.add_argument('--output', type=Path, default=Path('dist/turnTVPlayer'))
    args = parser.parse_args()
    if sys.platform != 'win32':
        parser.error('Windows上で実行してください（デコーダーもWindows用にビルドします）。')
    repo = Path(__file__).resolve().parents[2]
    build = repo / 'build'
    build.mkdir(exist_ok=True)
    (build / '.gdignore').touch()
    cpp = build / 'godot-cpp'
    if not cpp.exists():
        run('git', 'clone', '--depth', '1', '--branch', '10.0.1-stable',
            'https://github.com/godotengine/godot-cpp.git', cpp)
    native = repo / 'player/native'
    run(sys.executable, '-m', 'SCons', '-C', native, 'target=template_release', 'arch=x86_64', '-j8')
    shutil.copy2(native / 'turntv.gdextension.in', native / 'bin/turntv.gdextension')
    if args.native_only:
        return
    version = (repo / 'player/VERSION').read_text(encoding='utf-8').strip()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    compiler = Path(os.environ['SystemRoot']) / 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
    run(compiler, '/nologo', '/target:winexe', '/optimize+', '/platform:x64',
        '/reference:System.Windows.Forms.dll', f'/out:{output / "Updater.exe"}',
        repo / 'player/tools/Updater.cs')
    with tempfile.TemporaryDirectory(prefix='turntvplayer-build-') as temporary:
        work = Path(temporary)
        run(sys.executable, '-m', 'PyInstaller', '--noconfirm', '--clean', '--onefile',
            '--name', 'turntv_decoder', '--collect-all', 'av', '--collect-all', 'numpy',
            '--distpath', output, '--workpath', work / 'decoder-build',
            '--specpath', work, repo / 'player/backend/decoder.py')
        project = work / 'project'
        project.mkdir()
        for name in ['main.gd', 'main.gd.uid', 'ui_language.gd', 'main.tscn', 'window_tracker.gd', 'crt_signal.gdshader',
                     'crt_signal.gdshader.uid', 'crt_display.gdshader', 'bezel.gdshader']:
            shutil.copy2(repo / name, project / name)
        shutil.copytree(repo / 'player', project / 'player',
                        ignore=shutil.ignore_patterns('__pycache__', 'tests', 'tools', 'backend', 'native'))
        for name in ['turntv.dll', 'turntv.gdextension']:
            target = project / 'player/native/bin' / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(native / 'bin' / name, target)
        # Load the extension at engine startup, before the initial editor scan.
        (project / '.godot').mkdir()
        (project / '.godot/extension_list.cfg').write_text(
            'res://player/native/bin/turntv.gdextension\n', encoding='utf-8')
        config = (repo / 'project.godot').read_text(encoding='utf-8')
        config = config.replace('config/name="turnTV"', 'config/name="turnTVPlayer"')
        config = re.sub(r'(?m)^config/version=.*$', f'config/version="{version}"', config)
        config = config.replace('window/size/always_on_top=true', 'window/size/always_on_top=false')
        # Keep the player's CRT icon independent of the desktop capture app.
        config = re.sub(r'(?m)^config/icon=.*$', 'config/icon="res://player/icon/turntvplayer_icon_256.png"', config)
        config = re.sub(r'(?m)^config/windows_native_icon=.*$', 'config/windows_native_icon="res://player/icon/turntvplayer.ico"', config)
        config = config.replace('run/main_scene="res://main.tscn"',
                                'run/main_scene="res://player/player.tscn"')
        (project / 'project.godot').write_text(config, encoding='utf-8')
        (project / 'export_presets.cfg').write_text('''[preset.0]
name="turnTVPlayer"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter="player/icon/*.ico"
exclude_filter=""
script_export_mode=2
[preset.0.options]
binary_format/embed_pck=true
binary_format/architecture="x86_64"
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
application/icon="res://player/icon/turntvplayer.ico"
application/product_name="turnTVPlayer"
application/file_description="420-line CRT video player"
application/file_version="0.1.0.0"
application/product_version="0.1.0.0"
'''.replace('0.1.0.0', version + '.0'), encoding='utf-8')
        run(args.godot, '--headless', '--import', '--path', project)
        run(args.godot, '--headless', '--path', project, '--export-release',
            'turnTVPlayer', output / 'turnTVPlayer.exe')
    if not (output / 'turnTVPlayer.exe').is_file():
        raise RuntimeError('Godot export did not produce turnTVPlayer.exe')
    shutil.copy2(repo / 'player/README.md', output / 'README.md')
    shutil.copy2(repo / 'LICENCE', output / 'TurnTV-LICENCE.txt')
    shutil.copy2(repo / 'player/THIRD_PARTY.md', output / 'THIRD_PARTY.md')
    # Keep decoder dependency notices that wheels ship, alongside the binary.
    import importlib.metadata
    notices = output / 'dependency-licenses'
    notices.mkdir(exist_ok=True)
    shutil.copy2(cpp / 'LICENSE.md', notices / 'godot-cpp.md')
    for package in ['av', 'numpy', 'pyinstaller']:
        dist = importlib.metadata.distribution(package)
        for entry in dist.files or []:
            if any(part.lower() in ('licenses', 'license', 'copying') or
                   part.lower().startswith(('license.', 'copying.')) for part in entry.parts):
                source = Path(dist.locate_file(entry))
                if source.is_file():
                    destination = notices / package / Path(*entry.parts)
                    destination.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(source, destination)
    print(f'Built {output / "turnTVPlayer.exe"}')
    print('Distribute the entire output directory including turntv.dll.')


if __name__ == '__main__':
    main()
