"""Build the Lightroom Classic release from verified official ExifTool archives."""
import hashlib
from pathlib import Path
import shutil
import sys
import tarfile
import tempfile
import zipfile

root = Path(__file__).resolve().parent
archives = Path(sys.argv[1])
mac = archives / 'Image-ExifTool-13.66.tar.gz'
win = archives / 'exiftool-13.66_64.zip'
for path, expected in (
    (mac, 'be9c8de50a16c122b19737d3793db9c4b8846aaaa6443f75ad358e3b405e3acc'),
    (win, 'b9c8cefa6884698f645bca9f676596c9f06840b25261f43f32dd2b823856788c'),
):
    if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
        raise SystemExit(f'Checksum mismatch for {path.name}')

with tempfile.TemporaryDirectory() as tmp:
    stage = Path(tmp) / 'package'
    plugin = stage / 'FujiSettings.lrplugin'
    tools = plugin / 'tools'
    (tools / 'mac').mkdir(parents=True)
    shutil.copy(root / 'Install.txt', stage)
    shutil.copy(root / 'Settings.md', plugin / 'README.md')
    for name in ('Info', 'ApplyFujiSettings', 'CameraSettings', 'FujiCore', 'FujiMap'):
        shutil.copy(root / (name + '.lua'), plugin)
    for name in ('NOTICE.txt', 'Artistic.txt'):
        shutil.copy(root / name, tools)
    with tarfile.open(mac) as src:
        src.extractall(tmp, filter='data')
    source = Path(tmp) / 'Image-ExifTool-13.66'
    for name in ('exiftool', 'README'):
        shutil.copy(source / name, tools / 'mac')
    shutil.copytree(source / 'lib', tools / 'mac' / 'lib')
    with zipfile.ZipFile(win) as src:
        src.extractall(tmp)
    (Path(tmp) / win.stem).rename(tools / 'win')
    (tools / 'win' / 'exiftool(-k).exe').rename(tools / 'win' / 'exiftool.exe')
    print(shutil.make_archive(str(root / 'FujiSettings-0.4-beta'), 'zip', stage))
