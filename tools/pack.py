# SPDX-License-Identifier: GPL-3.0-only
"""Build installable ZIPs from the public catalog. Never apply a cursor scheme."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
OUT = ROOT / 'dist'
THEMES = json.loads((ROOT / 'themes.json').read_text(encoding='utf-8'))
GALLERIES = sorted({t['gallery'] for t in THEMES.values() if 'gallery' in t})
LAUNCHERS = ['01-安装动态版.cmd', '02-安装静态版.cmd', '03-恢复原指针.cmd',
             '04-调整指针大小.cmd', '05-单项调整.cmd']


def files_for(name):
    info = THEMES[name]
    directory = ROOT / name
    roles = json.loads((ROOT / 'profiles' / (info['profile'] + '.json')).read_text(encoding='utf-8'))
    files = [directory / item for item in LAUNCHERS + [
        'Theme.ps1', 'SizePicker.cs', 'PointerEditor.cs', 'README.txt',
        'Preview.html', 'Preview.png', 'Motion.gif']]
    if 'gallery' in info:
        files.append(directory / 'LICENSE')
    for role in roles:
        stem = role['id']
        files.extend([directory / 'Cursors' / (stem + '.cur'), directory / 'HD' / (stem + '.png')])
        if len(role['rates']) > 1:
            files.append(directory / 'Motion' / (stem + '.ani'))
    actual = {p for p in directory.rglob('*') if p.is_file()}
    if set(files) != actual:
        raise ValueError(f'Unexpected or missing files in {name}: {actual ^ set(files)}')
    return files


def pack(name):
    gallery = name in GALLERIES
    files = [ROOT / 'LICENSE', ROOT / 'ARTWORK.md']
    if gallery:
        files.extend([ROOT / (name + '.png'), ROOT / (name + '.html')])
        for folder, info in THEMES.items():
            if info.get('gallery') == name:
                files.extend(files_for(folder))
    else:
        files.extend(files_for(name))
        if 'gallery' not in THEMES[name]:
            files.append(ROOT / 'PointerEditor.png')
    prefix = name + '/' if gallery else ''
    archive = OUT / (name + '.zip')
    with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for p in files:
            z.write(p, prefix + p.relative_to(ROOT).as_posix())
    with tempfile.TemporaryDirectory(dir=OUT, prefix='解压 测试 ') as tmp:
        with zipfile.ZipFile(archive) as z:
            assert len(z.namelist()) == len(set(z.namelist())) == len(files)
            z.extractall(tmp)
        for p in files:
            assert p.read_bytes() == (Path(tmp) / prefix / p.relative_to(ROOT)).read_bytes(), p
        if not gallery:
            folder = Path(tmp) / name
            subprocess.run([sys.executable, TOOLS / 'verify.py', folder], check=True)
            subprocess.run(['powershell.exe', '-NoLogo', '-NoProfile', '-STA', '-ExecutionPolicy',
                            'RemoteSigned', '-File', folder / 'Theme.ps1', '-Action', 'Check'], check=True)
    print(f'{archive.name} | {len(files)} files | {archive.stat().st_size:,} bytes', flush=True)
    return archive


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument('--theme', choices=THEMES)
    group.add_argument('--closeup', action='store_true', help='Pack DeepSeek-WhaleCloseup')
    group.add_argument('--all', action='store_true', help='Pack all themes, galleries and checksums')
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    if args.all:
        archives = [pack(name) for name in [*THEMES, *GALLERIES]]
        lines = [hashlib.sha256(p.read_bytes()).hexdigest() + '  ' + p.name for p in archives]
        (OUT / 'SHA256SUMS.txt').write_text('\n'.join(lines) + '\n', encoding='ascii')
    else:
        pack(args.theme or ('DeepSeek-WhaleCloseup' if args.closeup else 'DeepSeek-WhaleMaid'))


if __name__ == '__main__':
    main()
