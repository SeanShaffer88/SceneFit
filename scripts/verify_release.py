"""Validate a release ZIP, then smoke-test its extracted CLI and UI headlessly."""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import subprocess
import sys
import tempfile
import zipfile


def verify(directory, report_path):
    manifest = json.loads((directory/'release-manifest.json').read_text())
    archive = directory / manifest['archive']
    if archive.parent.resolve() != directory.resolve():
        raise ValueError('Archive must be in the artifact directory')
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    if digest != manifest['sha256']:
        raise ValueError('ZIP checksum mismatch')
    if (directory/'SHA256SUMS.txt').read_text().strip() != digest + '  ' + archive.name:
        raise ValueError('SHA256SUMS does not match the ZIP')
    prefix = archive.stem + '/'
    inventory = {prefix + entry['path']: entry for entry in manifest['files']}
    workspace = Path(tempfile.mkdtemp(prefix='scenefit-release-'))
    with zipfile.ZipFile(archive) as package:
        if len(package.namelist()) != len(inventory) or set(package.namelist()) != set(inventory):
            raise ValueError('ZIP inventory mismatch')
        for name, entry in inventory.items():
            path = PurePosixPath(name)
            if path.is_absolute() or '..' in path.parts or '\\' in name or ':' in name:
                raise ValueError('Unsafe ZIP entry')
            data = package.read(name)
            if len(data) != entry['bytes'] or hashlib.sha256(data).hexdigest() != entry['sha256']:
                raise ValueError('File checksum mismatch: ' + name)
        package.extractall(workspace)
    project = workspace/archive.stem
    metadata = json.loads((project/'RELEASE.json').read_text())
    if any(metadata[key] != manifest[key] for key in metadata):
        raise ValueError('Embedded release identity mismatch')
    portable_python = project/'runtime/python/python.exe'
    portable_godot = project/'runtime/godot/Godot_v4.7.2-stable_win64.exe'
    environment = {**os.environ, 'SCENEFIT_PYTHON': str(portable_python) if portable_python.exists() else sys.executable,
                   'SCENEFIT_DATA_DIR': str(project/'data')}
    if portable_godot.exists(): environment['SCENEFIT_GODOT'] = str(portable_godot)

    def cli(command, expected=0):
        run = subprocess.run(['powershell.exe', '-NoProfile', '-Command',
                              "& '.\\SceneFit CLI.cmd' " + command], cwd=project, env=environment,
                             capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=90)
        if run.returncode != expected or run.stderr:
            raise ValueError('CLI failed: ' + run.stdout + run.stderr)
        return json.loads(run.stdout)

    if cli("catalog --library '.\\examples\\empty-library'")['assets']:
        raise ValueError('Example catalog must be empty')
    compared = cli('compare fixtures/unit-cube.glb fixtures/huge-cube.glb')
    if compared['reports'][0]['bounds']['size'] != [1,1,1] or compared['reports'][1]['largest_dimension_ratio_to_first'] != 100:
        raise ValueError('Fixture bounds or ratio changed')
    if compared != cli('compare fixtures/unit-cube.glb fixtures/huge-cube.glb'):
        raise ValueError('CLI reports are not repeatable')
    if 'scale_outside_slot_range' not in compared['reports'][1]['warnings']:
        raise ValueError('Expected scale warning missing')
    missing = cli('inspect fixtures/missing-texture.glb')
    if not any('missing_texture' in warning for warning in missing['warnings']):
        raise ValueError('Expected missing-image warning missing')
    cli("shortlist add fixtures/unit-cube.glb --note 'Release check'")
    if not any(item['note'] == 'Release check' for item in cli('shortlist list')['items']):
        raise ValueError('Shortlist did not persist')
    cli('shortlist remove fixtures/unit-cube.glb')
    if cli('shortlist list')['items']:
        raise ValueError('Shortlist removal failed')
    if cli('inspect fixtures/nonexistent.glb', expected=1).get('ok') is not False:
        raise ValueError('Missing asset should fail')
    doctor = cli('doctor')
    godot = doctor['godot']
    if manifest.get('distribution') == 'portable':
        if Path(doctor['python']).resolve() != portable_python.resolve() or Path(godot).resolve() != portable_godot.resolve():
            raise ValueError('Portable package used an external runtime')
    run = subprocess.run([godot, '--headless', '--path', str(project), '--', '--verify-fixtures'],
                         cwd=project, env=environment, capture_output=True, text=True,
                         encoding='utf-8', errors='replace', timeout=90)
    if run.returncode or run.stderr or 'SCENEFIT_UI_OK' not in run.stdout:
        raise ValueError('Packaged UI check failed: ' + run.stdout + run.stderr)
    store = subprocess.run([godot, '--headless', '--path', str(project), '--script', 'tests/test_shortlist.gd'],
                          cwd=project, env=environment, capture_output=True, text=True, timeout=90)
    if store.returncode or store.stderr or 'SCENEFIT_STORE_OK' not in store.stdout:
        raise ValueError('Packaged shortlist protection failed: ' + store.stdout + store.stderr)
    result = {'ok': True, 'version': manifest['version'], 'commit': manifest['commit'],
              'archive': manifest['archive'], 'sha256': digest,
              'checks': ['ZIP inventory and per-file hashes', 'embedded release metadata',
                         'empty catalog via Windows CLI wrapper', '1m and 100x bounds', 'repeatable JSON',
                         'scale and missing-texture warnings', 'CLI shortlist persistence',
                         'missing asset error', 'packaged UI filter/swap/baseline/fit/shortlist callbacks',
                         'malformed shortlist bytes and backup preserved'],
              'ui_stdout': run.stdout.strip(), 'python': doctor['python_version'],
              'distribution': manifest.get('distribution','source'),
              'limits': ['Headless artifact checks; manual interaction requires separate visual verification.',
                         'External asset library is not bundled.']}
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(result, sort_keys=True, indent=2)+'\n', encoding='utf-8')
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--directory', type=Path, default=Path('dist'))
    parser.add_argument('--report', type=Path, default=Path('dist/verification.json'))
    args = parser.parse_args()
    print(json.dumps(verify(args.directory.resolve(), args.report.resolve()), indent=2))
