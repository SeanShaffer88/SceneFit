"""Fetch private, checksum-pinned Windows x64 runtimes; installs nothing globally."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import urllib.request
import zipfile

COMPONENTS = {
    'python.zip': ('https://www.python.org/ftp/python/3.15.2/python-3.15.2-embed-amd64.zip',
                   'd012f3aa29cf07436dae8aea1fec0fd195c2612a0b059b1f915ae0afb9ad1f62'),
    'godot.zip': ('https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip',
                  '731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953'),
    'Godot-LICENSE.txt': ('https://raw.githubusercontent.com/godotengine/godot/4.7.2-stable/LICENSE.txt',
                          'b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80'),
    'Godot-COPYRIGHT.txt': ('https://raw.githubusercontent.com/godotengine/godot/4.7.2-stable/COPYRIGHT.txt',
                            'cb1980c88089573bcacd7221d777c689bb8bbd778799f24c27fca0fe5f774d6d')}


def fetch(output, cache):
    cache.mkdir(parents=True, exist_ok=True)
    output.mkdir(parents=True, exist_ok=True)
    for name, (url, digest) in COMPONENTS.items():
        target = cache/name
        if not target.exists():
            with urllib.request.urlopen(url, timeout=120) as response:
                target.write_bytes(response.read())
        if hashlib.sha256(target.read_bytes()).hexdigest() != digest:
            raise ValueError('Runtime checksum mismatch: ' + name)
    python = output/'python'
    python.mkdir(exist_ok=True)
    with zipfile.ZipFile(cache/'python.zip') as archive:
        for name in archive.namelist():
            if PurePosixPath(name).is_absolute() or '..' in PurePosixPath(name).parts or ':' in name:
                raise ValueError('Unsafe runtime ZIP entry')
        archive.extractall(python)
    # Keep import lookup within this portable application, without enabling site packages.
    (python/'python315._pth').write_text('python315.zip\n.\n../..\n',encoding='utf-8')
    godot = output/'godot'
    godot.mkdir(exist_ok=True)
    with zipfile.ZipFile(cache/'godot.zip') as archive:
        name = 'Godot_v4.7.2-stable_win64.exe'
        (godot/name).write_bytes(archive.read(name))
    for name in ('Godot-LICENSE.txt','Godot-COPYRIGHT.txt'):
        (godot/name).write_bytes((cache/name).read_bytes())
    notice = {'architecture':'x86_64', 'python':'3.15.2', 'godot':'4.7.2',
              'components': {name:{'source':url,'sha256':digest} for name,(url,digest) in COMPONENTS.items()},
              'notices':['python/LICENSE.txt','godot/Godot-LICENSE.txt','godot/Godot-COPYRIGHT.txt']}
    (output/'THIRD-PARTY.json').write_text(json.dumps(notice,indent=2)+'\n',encoding='utf-8')
    return notice


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--cache',type=Path,required=True)
    args = parser.parse_args()
    print(json.dumps(fetch(args.output.resolve(),args.cache.resolve()),indent=2))
