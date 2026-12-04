"""SceneFit local catalog and deterministic JSON CLI. Python standard library only."""
from __future__ import annotations
import argparse
import csv
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
DEFAULT_CATALOG = ROOT.parent / 'GodotAssets'
DATA = Path(os.environ.get('SCENEFIT_DATA_DIR', ROOT / 'data')).resolve()
CATALOG = DATA / 'catalog.json'
SHORTLIST = DATA / 'shortlist.json'


def encode(value):
    return json.dumps(value, ensure_ascii=True, sort_keys=True, indent=2, allow_nan=False) + '\n'


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(path.suffix + '.tmp')
    temp.write_text(encode(value), encoding='utf-8')
    temp.replace(path)


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def shortlist_key(asset):
    return str(Path(asset['path']).resolve()).replace('\\','/').casefold()


def validate_shortlist(data):
    if not isinstance(data, dict) or type(data.get('schema_version')) not in (int, float) or data['schema_version'] != 1 or not isinstance(data.get('items'), list):
        raise ValueError('Expected shortlist schema_version 1 and an items array; original file preserved.')
    ids = set()
    for item in data['items']:
        if not isinstance(item, dict) or not isinstance(item.get('asset'), dict):
            raise ValueError('Each shortlist item must contain an asset; original file preserved.')
        if any(not isinstance(item['asset'].get(k), str) or not item['asset'][k] for k in ('id','path','name','pack')):
            raise ValueError('Shortlist asset id/path/name/pack must be nonempty strings; original file preserved.')
        if not isinstance(item.get('note', ''), str) or shortlist_key(item['asset']) in ids:
            raise ValueError('Invalid note or duplicate shortlist path; original file preserved.')
        ids.add(shortlist_key(item['asset']))
    return data


def read_shortlist():
    return validate_shortlist(read(SHORTLIST)) if SHORTLIST.exists() else {'schema_version': 1, 'items': []}


def save_shortlist(data):
    validate_shortlist(data)
    read_shortlist()  # Refuse to replace an existing malformed or unreadable file.
    if SHORTLIST.exists():
        backup = SHORTLIST.with_suffix('.json.bak')
        temp = backup.with_suffix('.bak.tmp')
        temp.write_bytes(SHORTLIST.read_bytes())
        temp.replace(backup)
    save(SHORTLIST, data)


def contained(root, relative):
    p = (root / relative).resolve()
    if not p.is_relative_to(root.resolve()):
        raise ValueError('Catalog path escapes its library root: ' + relative)
    return p


def refresh(library):
    library = library.resolve()
    packs = read(library / 'Catalog/packs.json')
    by_pack = {p['pack']: p for p in packs}
    entries = []
    with (library / 'Catalog/files.csv').open(encoding='utf-8-sig', newline='') as stream:
        for row in csv.DictReader(stream):
            if row['format'].lower() != 'glb':
                continue
            absolute = contained(library, row['path'])
            pack = by_pack.get(row['pack'], {})
            entries.append({
                'id': row['path'], 'name': absolute.stem, 'path': str(absolute),
                'pack': row['pack'], 'category': row['category'],
                'bytes': int(row.get('bytes') or 0),
                'recorded_license': pack.get('license') or row.get('pack_license_hint') or 'unknown',
                'recorded_source': pack.get('source') or 'unknown',
                'evidence': pack.get('evidence', []), 'available': absolute.is_file(),
            })
    result = {'schema_version': 1, 'library_root': str(library),
              'notice': 'Recorded metadata only; not legal clearance.',
              'assets': sorted(entries, key=lambda e: e['id'])}
    save(CATALOG, result)
    return result


def catalog():
    if CATALOG.exists():
        return read(CATALOG)
    if (DEFAULT_CATALOG / 'Catalog/packs.json').exists():
        return refresh(DEFAULT_CATALOG)
    result = {'schema_version': 1, 'library_root': '', 'notice': 'Choose a library in SceneFit or use the test fixtures.', 'assets': []}
    save(CATALOG, result)
    return result


def resolve_asset(value):
    path = Path(value).resolve()
    local_file = path.suffix.lower() == '.glb' and path.is_file()
    index = read(CATALOG) if CATALOG.exists() else ({'assets': []} if local_file else catalog())
    matches = [e for e in index['assets'] if value in (e['id'], e['path'])]
    if matches:
        return matches[0]
    if path.suffix.lower() != '.glb' or not path.is_file():
        raise ValueError('Use a catalog asset id or an existing .glb path: ' + value)
    return {'id': str(path), 'name': path.stem, 'path': str(path), 'pack': 'local fixture',
            'recorded_license': 'unknown', 'recorded_source': 'unknown', 'evidence': []}


def godot():
    candidates = [os.environ.get('SCENEFIT_GODOT'),
                  str(ROOT/'runtime/godot/Godot_v4.7.2-stable_win64.exe'),
                  str(Path(os.environ.get('LOCALAPPDATA', '')) / 'Programs/Godot/Godot_v4.7.2-stable_win64.exe'),
                  shutil.which('godot.exe'), shutil.which('godot4.exe')]
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return candidate
    raise ValueError('Godot executable not found. Set SCENEFIT_GODOT to the Godot 4 executable.')


def inspect(asset):
    completed = subprocess.run([godot(), '--headless', '--path', str(ROOT), '--', '--inspect', asset['path']],
                               capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=90)
    lines = [line[len('SCENEFIT_JSON:'):] for line in completed.stdout.splitlines()
             if line.startswith('SCENEFIT_JSON:')]
    if completed.returncode or not lines:
        raise ValueError('Godot inspection failed: ' + (completed.stderr + completed.stdout)[-4000:])
    report = json.loads(lines[-1])
    report['asset'] = asset
    if not report.get('ok'):
        raise ValueError(report.get('error', 'Cannot import GLB'))
    return report


def fixture(path, scale=1.0, missing=False):
    # Original plain cube: position + index buffers, no third-party assets.
    vertices = [(-.5,0,-.5),(.5,0,-.5),(.5,1,-.5),(-.5,1,-.5),
                (-.5,0,.5),(.5,0,.5),(.5,1,.5),(-.5,1,.5)]
    indices = [0,2,1,0,3,2,4,5,6,4,6,7,0,1,5,0,5,4,3,7,6,3,6,2,0,4,7,0,7,3,1,2,6,1,6,5]
    buffer = b''.join(struct.pack('<3f', *v) for v in vertices) + struct.pack('<36H', *indices)
    doc = {'asset': {'version': '2.0', 'generator': 'SceneFit original fixture'},
           'scene': 0, 'scenes': [{'nodes': [0]}],
           'nodes': [{'mesh': 0, 'scale': [scale]*3}],
           'meshes': [{'primitives': [{'attributes': {'POSITION': 0}, 'indices': 1, 'material': 0}]}],
           'materials': [{'doubleSided': True, 'pbrMetallicRoughness': {'baseColorFactor': [.2,.6,.8,1], 'metallicFactor': 0, 'roughnessFactor': .7}}],
           'buffers': [{'byteLength': len(buffer)}],
           'bufferViews': [{'buffer': 0,'byteOffset': 0,'byteLength': 96}, {'buffer': 0,'byteOffset': 96,'byteLength': 72}],
           'accessors': [{'bufferView': 0,'componentType': 5126,'count': 8,'type': 'VEC3','min': [-.5,0,-.5],'max': [.5,1,.5]},
                         {'bufferView': 1,'componentType': 5123,'count': 36,'type': 'SCALAR'}]}
    if missing:
        doc['images'] = [{'uri': 'deliberately-missing.png'}]
        doc['textures'] = [{'source': 0}]
        doc['materials'][0]['pbrMetallicRoughness']['baseColorTexture'] = {'index': 0}
    chunk = json.dumps(doc, separators=(',', ':')).encode()
    chunk += b' ' * (-len(chunk) % 4)
    buffer += b'\0' * (-len(buffer) % 4)
    payload = struct.pack('<II', len(chunk), 0x4E4F534A) + chunk + struct.pack('<II', len(buffer), 0x004E4942) + buffer
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(struct.pack('<III', 0x46546C67, 2, len(payload)+12) + payload)


def verify():
    fixture(ROOT/'fixtures/unit-cube.glb')
    fixture(ROOT/'fixtures/huge-cube.glb', 100)
    fixture(ROOT/'fixtures/missing-texture.glb', missing=True)
    good = inspect(resolve_asset(str(ROOT/'fixtures/unit-cube.glb')))
    huge = inspect(resolve_asset(str(ROOT/'fixtures/huge-cube.glb')))
    missing = inspect(resolve_asset(str(ROOT/'fixtures/missing-texture.glb')))
    known = next(e for e in catalog()['assets'] if e['name'] == 'box-small' and e['pack'] == 'kenney-factory-kit')
    real = inspect(known)
    assert good['bounds']['size'] == [1,1,1], good
    assert huge['bounds']['size'] == [100,100,100], huge
    assert 'scale_outside_slot_range' in huge['warnings'], huge
    assert any('missing_texture' in w for w in missing['warnings']), missing
    assert real['mesh_instances'] > 0 and real['ok'], real
    # Exercise the same main scene and selection/shortlist UI callbacks, without a desktop window.
    run = subprocess.run([godot(), '--headless', '--path', str(ROOT), '--', '--verify-ui'],
                         capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=90)
    assert run.returncode == 0 and 'SCENEFIT_UI_OK' in run.stdout, run.stdout + run.stderr
    result = {'ok': True, 'checks': ['unit bounds', '100x scale warning', 'missing texture warning',
              'catalog GLB import', 'main scene filter/swap/fit/shortlist callbacks'],
              'known_good': real, 'unit_fixture': good, 'huge_fixture': huge, 'missing_texture_fixture': missing,
              'ui_log': run.stdout.strip(), 'ui_stderr': run.stderr.strip()}
    save(ROOT/'verification/results.json', result)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    p = sub.add_parser('catalog'); p.add_argument('--library', type=Path, default=DEFAULT_CATALOG)
    p = sub.add_parser('list'); p.add_argument('--query', default=''); p.add_argument('--limit', type=int, default=40)
    p = sub.add_parser('inspect'); p.add_argument('asset')
    p = sub.add_parser('compare'); p.add_argument('assets', nargs='+')
    p = sub.add_parser('shortlist'); p.add_argument('action', choices=['list','add','remove']); p.add_argument('asset', nargs='?'); p.add_argument('--note', default='')
    sub.add_parser('fixtures'); sub.add_parser('verify')
    p = sub.add_parser('launch')
    launch_mode = p.add_mutually_exclusive_group()
    launch_mode.add_argument('--verify', action='store_true')
    launch_mode.add_argument('--smoke', action='store_true')
    launch_mode.add_argument('--visual-check', action='store_true')
    sub.add_parser('doctor')
    args = parser.parse_args()
    if args.command == 'catalog':
        result = refresh(args.library)
    elif args.command == 'list':
        matches = [e for e in catalog()['assets'] if args.query.casefold() in encode(e).casefold()]
        result = {'total': len(matches), 'assets': matches[:max(0,args.limit)]}
    elif args.command == 'inspect':
        result = inspect(resolve_asset(args.asset))
    elif args.command == 'compare':
        reports = [inspect(resolve_asset(a)) for a in args.assets]
        baseline = max(reports[0]['bounds']['size'])
        for r in reports:
            r['largest_dimension_ratio_to_first'] = round(max(r['bounds']['size'])/baseline,6) if baseline else None
        result = {'reports': reports, 'unit_assumption': 'One Godot unit interpreted as one meter; verify source units.'}
    elif args.command == 'shortlist':
        result = read_shortlist()
        if args.action != 'list':
            if not args.asset:
                raise ValueError('shortlist add/remove requires an asset')
            asset = resolve_asset(args.asset)
            result['items'] = [x for x in result['items'] if shortlist_key(x['asset']) != shortlist_key(asset)]
            if args.action == 'add':
                result['items'].append({'asset': asset, 'note': args.note})
            result['items'].sort(key=lambda x: x['asset']['id'])
            save_shortlist(result)
    elif args.command == 'fixtures':
        for name, scale, missing in [('unit-cube',1,False),('huge-cube',100,False),('missing-texture',1,True)]:
            fixture(ROOT/f'fixtures/{name}.glb',scale,missing)
        result = {'fixtures': ['fixtures/unit-cube.glb','fixtures/huge-cube.glb','fixtures/missing-texture.glb']}
    elif args.command == 'launch' and (args.smoke or args.visual_check):
        command = [godot(), '--path', str(ROOT)]
        command += ['--rendering-driver','opengl3'] if args.visual_check else ['--headless']
        command += ['--','--verify-visual' if args.visual_check else '--verify-fixtures']
        checked = subprocess.run(command,env={**os.environ,'SCENEFIT_PYTHON':sys.executable},capture_output=True,text=True,encoding='utf-8',errors='replace',timeout=90)
        marker = 'SCENEFIT_VISUAL_OK' if args.visual_check else 'SCENEFIT_UI_OK'
        if checked.returncode or marker not in checked.stdout:
            raise ValueError('Startup check failed: '+checked.stdout+checked.stderr)
        result = {'ok':True,'ui_log':checked.stdout.strip(),'renderer_log':checked.stderr.strip()}
    elif args.command == 'verify' or (args.command == 'launch' and args.verify):
        result = verify()
    elif args.command == 'doctor':
        executable = godot()
        probe = subprocess.run([executable, '--headless', '--version'], capture_output=True, text=True, timeout=30, check=True)
        result = {'ok': True, 'python': sys.executable, 'python_version': sys.version.split()[0], 'godot': executable, 'godot_version': probe.stdout.strip(), 'data_directory': str(DATA)}
    else:
        if not CATALOG.exists():
            catalog()
        # User-invoked interactive launch only; test paths always use --headless.
        subprocess.Popen([godot(), '--path', str(ROOT)], cwd=ROOT, env={**os.environ, 'SCENEFIT_PYTHON': sys.executable})
        result = {'launched': True, 'project': str(ROOT)}
    sys.stdout.write(encode(result))


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, KeyError, AssertionError, subprocess.TimeoutExpired, subprocess.CalledProcessError) as error:
        sys.stdout.write(encode({'ok': False, 'error': str(error)}))
        sys.exit(1)
