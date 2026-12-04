"""Integration checks through public CLI entry points; no desktop interaction."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import scenefit as sf

root = Path(__file__).resolve().parent


def cli(*args, expected=0):
    proc = subprocess.run([sys.executable,str(root/'scenefit.py'),*map(str,args)],
                          capture_output=True,text=True,encoding='utf-8',timeout=120)
    assert proc.returncode == expected, proc.stdout + proc.stderr
    assert not proc.stderr, proc.stderr
    return json.loads(proc.stdout)


library_files = [sf.DEFAULT_CATALOG/'Catalog/files.csv',sf.DEFAULT_CATALOG/'Catalog/packs.json',
    sf.DEFAULT_CATALOG/'3D/Architecture and props/kenney-factory-kit/Models/GLB format/box-small.glb']
before = {str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in library_files}
shortlist_before = sf.SHORTLIST.read_bytes() if sf.SHORTLIST.exists() else None
backup_path = sf.SHORTLIST.with_suffix('.json.bak')
backup_before = backup_path.read_bytes() if backup_path.exists() else None
try:
    command = "& '" + str(root/'Launch SceneFit.cmd').replace("'","''") + "' --verify"
    proc = subprocess.run(['powershell.exe','-NoProfile','-Command',command],cwd=root.parent,
                          capture_output=True,text=True,encoding='utf-8',timeout=120)
    assert proc.returncode == 0, proc.stdout+proc.stderr
    result = json.loads(proc.stdout)
    assert result['ok'], result
    matches = cli('list','--query','box-small')
    assert any(e['name']=='box-small' for e in matches['assets'])
    count = len(sf.catalog()['assets'])
    assert count > 0
    first = cli('compare',root/'fixtures/unit-cube.glb',root/'fixtures/huge-cube.glb')
    second = cli('compare',root/'fixtures/unit-cube.glb',root/'fixtures/huge-cube.glb')
    assert first == second
    assert first['reports'][1]['largest_dimension_ratio_to_first'] == 100
    assert first['reports'][0]['asset']['recorded_source']=='unknown'
    assert first['reports'][0]['asset']['recorded_license']=='unknown'
    assert not cli('inspect',root/'fixtures/not-present.glb',expected=1)['ok']
    invalid = root/'verification/invalid.glb'
    invalid.write_bytes(b'Not a GLB')
    assert not cli('inspect',invalid,expected=1)['ok']
    cli('shortlist','add',root/'fixtures/unit-cube.glb','--note','CLI persistence check')
    items = cli('shortlist','list')['items']
    assert any(e['note']=='CLI persistence check' for e in items)
    cli('shortlist','remove',root/'fixtures/unit-cube.glb')
    assert not any(e['asset']['id']==str(root/'fixtures/unit-cube.glb') for e in cli('shortlist','list')['items'])
    after = {str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in library_files}
    assert before == after
    sf.save(root/'verification/cli.json',{'ok':True,'catalog_glbs':count,
        'checks':['Windows launcher from parent directory','JSON list','repeatable compare','100x ratio',
                  'unknown metadata','missing path error','malformed GLB error','shortlist add/list/remove',
                  'catalog and source model SHA256 unchanged'], 'library_sha256':after})
    print('SCENEFIT_CLI_OK')
finally:
    if shortlist_before is None:
        sf.SHORTLIST.unlink(missing_ok=True)
    else:
        sf.SHORTLIST.write_bytes(shortlist_before)
    if backup_before is None:
        backup_path.unlink(missing_ok=True)
    else:
        backup_path.write_bytes(backup_before)
