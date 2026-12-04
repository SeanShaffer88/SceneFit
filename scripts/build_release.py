"""Build a source-only Windows ZIP from committed Git bytes, never local user data."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]


def git(*args):
    return subprocess.check_output(['git', '-C', str(ROOT), *args])


def encoded(value):
    return (json.dumps(value, sort_keys=True, indent=2) + '\n').encode()


def build(ref, destination, tag=None, runtime=None):
    commit = git('rev-parse', '--verify', ref + '^{commit}').decode().strip()
    version = git('show', commit + ':VERSION').decode().strip()
    if not re.fullmatch(r'\d+\.\d+\.\d+', version):
        raise ValueError('VERSION must contain a stable semantic version')
    if tag is not None and tag != 'v' + version:
        raise ValueError('Tag must match VERSION: v' + version)
    paths = git('ls-tree', '-r', '-z', '--name-only', commit).decode().strip('\0').split('\0')
    payload = {}
    for path in paths:
        parts = PurePosixPath(path).parts
        if path.startswith('/') or '\\' in path or any(part in ('.', '..') for part in parts):
            raise ValueError('Unsafe Git path: ' + path)
        if (parts[0] in ('data', 'dist', '.godot', '__pycache__') or
                (parts[0] == 'verification' and path != 'verification/NOTES.md') or
                path.endswith(('.tmp', '.pyc'))):
            raise ValueError('Generated or local-only file is tracked: ' + path)
        if path.endswith('.glb') and path not in (
                'fixtures/unit-cube.glb', 'fixtures/huge-cube.glb', 'fixtures/missing-texture.glb'):
            raise ValueError('Unexpected model in source package: ' + path)
        payload[path] = git('show', commit + ':' + path)
    required = {'LICENSE', 'README.md', 'VERSION', 'project.godot', 'main.gd', 'asset_probe.gd', 'shortlist_store.gd',
                'main.tscn', 'scenefit.py', 'Launch SceneFit.cmd', 'SceneFit CLI.cmd',
                'fixtures/unit-cube.glb', 'fixtures/huge-cube.glb', 'fixtures/missing-texture.glb',
                'examples/empty-library/Catalog/files.csv', 'examples/empty-library/Catalog/packs.json',
                'docs/releases/v' + version + '.md'}
    if not required.issubset(payload):
        raise ValueError('Package is missing required files: ' + str(sorted(required - payload.keys())))
    if runtime is not None:
        runtime = runtime.resolve()
        notice = json.loads((runtime/'THIRD-PARTY.json').read_text())
        for key in ('python/python.exe','godot/Godot_v4.7.2-stable_win64.exe',*notice['notices']):
            if not (runtime/key).is_file(): raise ValueError('Runtime missing: '+key)
        for file in sorted(runtime.rglob('*')):
            if file.is_symlink(): raise ValueError('Runtime symlink refused')
            if file.is_file(): payload['runtime/'+file.relative_to(runtime).as_posix()] = file.read_bytes()
    metadata = {'schema_version': 1, 'version': version, 'tag': 'v' + version, 'commit': commit,
                'platform': 'Windows', 'architecture': 'x86_64' if runtime else 'source (no native binaries bundled)',
                'distribution': 'portable' if runtime else 'source',
                'requires': ['Windows x64'] if runtime else ['Python >=3.10', 'Godot 4 (tested with 4.7.2)'],
                'third_party_assets_included': False}
    payload['RELEASE.json'] = encoded(metadata)
    name = 'SceneFit-v' + version + ('-windows-x64-portable' if runtime else '-windows-source')
    destination.mkdir(parents=True, exist_ok=True)
    archive = destination / (name + '.zip')
    with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=9) as package:
        for path, content in sorted(payload.items()):
            info = zipfile.ZipInfo(name + '/' + path, date_time=(1980,1,1,0,0,0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            package.writestr(info, content, compresslevel=9)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    manifest = {**metadata, 'archive': archive.name, 'sha256': digest,
                'bytes': archive.stat().st_size,
                'files': [{'path': path, 'bytes': len(content), 'sha256': hashlib.sha256(content).hexdigest()}
                          for path, content in sorted(payload.items())]}
    (destination/'release-manifest.json').write_bytes(encoded(manifest))
    (destination/'SHA256SUMS.txt').write_text(digest + '  ' + archive.name + '\n', encoding='ascii')
    return manifest


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ref', default='HEAD')
    parser.add_argument('--tag')
    parser.add_argument('--output', type=Path, default=ROOT/'dist')
    parser.add_argument('--runtime', type=Path)
    args = parser.parse_args()
    print(json.dumps(build(args.ref, args.output.resolve(), args.tag, args.runtime), sort_keys=True, indent=2))
