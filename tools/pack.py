# SPDX-License-Identifier: GPL-3.0-only
"""Create and validate a local installation archive on Windows."""
from pathlib import Path
import zipfile, tempfile, subprocess, sys

src=Path(__file__).resolve().parent
theme=src.parent/('DeepSeek-WhaleCloseup' if '--closeup' in sys.argv else 'DeepSeek-WhaleMaid')
out=src.parent/'dist'
out.mkdir(exist_ok=True)
archive=out/(theme.name+'.zip')
files = sorted(p for p in theme.rglob('*') if p.is_file())
assert len(files)==50, 'Unexpected installation directory contents'
with zipfile.ZipFile(archive,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=8) as z:
    for p in files:
        z.write(p,p.relative_to(theme.parent).as_posix())
    for extra in ['LICENSE','ARTWORK.md','PointerEditor.png']:
        z.write(src.parent/extra,extra)
with tempfile.TemporaryDirectory(dir=out,prefix='解压 测试 ') as tmp:
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None
        z.extractall(tmp)
    release=Path(tmp)/theme.name
    for file in files:
        assert file.read_bytes()==(release/file.relative_to(theme)).read_bytes()
    subprocess.run([sys.executable,src/'verify.py',release],check=True)
    subprocess.run(['powershell.exe','-NoLogo','-NoProfile','-ExecutionPolicy','RemoteSigned','-File',release/'Theme.ps1','-Action','Check'],check=True)
print(f'{archive} | {len(files)} files | {archive.stat().st_size:,} bytes. Contents verified.')
