"""Combine independently verified source and portable packages for publication."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil


def assemble(source, portable, output):
    packages = []
    reports = []
    for folder in (source, portable):
        package = json.loads((folder/'release-manifest.json').read_text())
        report = json.loads((folder/'verification.json').read_text())
        if not report['ok'] or any(report[k] != package[k] for k in ('version','commit','sha256','archive')):
            raise ValueError('Verification does not match the package')
        archive = folder/package['archive']
        if archive.parent.resolve() != folder.resolve() or hashlib.sha256(archive.read_bytes()).hexdigest() != package['sha256']:
            raise ValueError('Package changed after verification')
        packages.append(package)
        reports.append(report)
    if any(packages[0][k] != packages[1][k] for k in ('version','commit','tag')):
        raise ValueError('Source and portable packages must share the exact version and commit')
    if {p['distribution'] for p in packages} != {'source','portable'}:
        raise ValueError('Expected one source and one portable package')
    output.mkdir(parents=True,exist_ok=True)
    for package, folder in zip(packages,(source,portable)):
        shutil.copyfile(folder/package['archive'],output/package['archive'])
    manifest = {k:packages[0][k] for k in ('version','commit','tag')}
    manifest.update(schema_version=2,packages=packages)
    checks = {'ok':True,'version':manifest['version'],'commit':manifest['commit'],'packages':reports}
    for name,data in [('release-manifest.json',manifest),('verification.json',checks)]:
        (output/name).write_text(json.dumps(data,sort_keys=True,indent=2)+'\n',encoding='utf-8')
    (output/'SHA256SUMS.txt').write_text(''.join(p['sha256']+'  '+p['archive']+'\n' for p in packages),encoding='ascii')
    return {'ok':True,'commit':manifest['commit'],'archives':[p['archive'] for p in packages]}


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source',type=Path,default=Path('dist/source'))
    p.add_argument('--portable',type=Path,default=Path('dist/portable'))
    p.add_argument('--output',type=Path,default=Path('dist/release'))
    a=p.parse_args()
    print(json.dumps(assemble(a.source.resolve(),a.portable.resolve(),a.output.resolve()),indent=2))
