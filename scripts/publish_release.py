"""Publish a verified tagged package. Existing tags/assets must match exactly."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import time


def gh(*args, missing_ok=False):
    run = subprocess.run(['gh', *args], capture_output=True, text=True, encoding='utf-8')
    if run.returncode:
        if missing_ok and 'HTTP 404' in run.stderr:
            return None
        raise RuntimeError(run.stderr or run.stdout)
    return run.stdout


def api(path, missing_ok=False):
    result = gh('api', path, missing_ok=missing_ok)
    return json.loads(result) if result is not None else None


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def release_by_tag(base, tag):
    # The releases/tags endpoint can return 404 for an unpublished draft.
    # Authenticated release listings include drafts visible to this publisher.
    pages = json.loads(gh('api', base + '/releases?per_page=100', '--paginate', '--slurp', '--header', 'Cache-Control: no-cache'))
    matches = [release for page in pages for release in page if release['tag_name'] == tag]
    if len(matches) > 1:
        raise ValueError('Multiple releases match the tag')
    return matches[0] if matches else None


def wait_for_created_draft(base, tag):
    # Retry reads only: never create a second draft after an uncertain response.
    for delay in (0, 1, 2, 4, 8, 16):
        if delay:
            time.sleep(delay)
        release = release_by_tag(base, tag)
        if release is not None:
            return release
    raise ValueError('Created draft not yet visible; rerun after checking remote state')


def publish(repository, tag, directory):
    if not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', repository):
        raise ValueError('Expected owner/repository')
    if not re.fullmatch(r'v\d+\.\d+\.\d+', tag):
        raise ValueError('Expected stable version tag, e.g. v0.1.0')
    manifest = json.loads((directory/'release-manifest.json').read_text())
    verified = json.loads((directory/'verification.json').read_text())
    if tag != manifest['tag'] or tag != 'v' + manifest['version']:
        raise ValueError('Tag/manifest mismatch')
    if not verified['ok'] or any(verified[k] != manifest[k] for k in ('commit','version')):
        raise ValueError('Verification belongs to a different artifact')
    packages = manifest['packages'] if manifest.get('schema_version') == 2 else [manifest]
    reports = verified['packages'] if manifest.get('schema_version') == 2 else [verified]
    if len(packages) != len(reports): raise ValueError('Package verification count mismatch')
    archives = []
    for package, report in zip(packages,reports):
        if not report['ok'] or any(report[k] != package[k] for k in ('commit','sha256','archive','version')):
            raise ValueError('Package verification mismatch')
        if any(package[k] != manifest[k] for k in ('commit','version','tag')):
            raise ValueError('Mixed release source revisions')
        archive = directory/package['archive']
        if archive.parent.resolve() != directory.resolve() or sha(archive) != package['sha256']:
            raise ValueError('Verified ZIP has changed')
        archives.append(archive)
    expected_sums = '\n'.join(p['sha256']+'  '+p['archive'] for p in packages)
    if (directory/'SHA256SUMS.txt').read_text().strip() != expected_sums:
        raise ValueError('Checksum file mismatch')
    base = 'repos/' + repository
    ref = api(base + '/git/ref/tags/' + tag)['object']
    for _ in range(5):
        if ref['type'] == 'commit': break
        if ref['type'] != 'tag': raise ValueError('Unsupported Git ref type')
        ref = api(base + '/git/tags/' + ref['sha'])['object']
    if ref['type'] != 'commit' or ref['sha'] != manifest['commit']:
        raise ValueError('Remote tag points at a different commit; refusing to retag')
    notes = Path(__file__).resolve().parents[1]/'docs/releases'/ (tag + '.md')
    expected = [*archives, directory/'SHA256SUMS.txt', directory/'release-manifest.json', directory/'verification.json']
    desired = {path.name: sha(path) for path in expected}

    def check_assets(release):
        actual = {asset['name'] for asset in release['assets']}
        if actual - desired.keys():
            raise ValueError('Existing release contains unexpected assets; refusing to overwrite')
        with tempfile.TemporaryDirectory(prefix='scenefit-download-') as temporary:
            for name in sorted(actual):
                gh('release','download',tag,'--repo',repository,'--pattern',name,'--dir',temporary)
                if sha(Path(temporary)/name) != desired[name]:
                    raise ValueError('Remote asset differs: ' + name + '; refusing to overwrite')
        return actual

    release = release_by_tag(base, tag)
    if release is None:
        gh('release','create',tag,'--repo',repository,'--verify-tag','--draft',
           '--title','SceneFit ' + tag,'--notes-file',str(notes))
        release = wait_for_created_draft(base, tag)
    actual = check_assets(release)
    if not release['draft'] and actual != set(desired):
        raise ValueError('Published release is incomplete; refusing implicit asset changes')
    for path in expected:
        if path.name not in actual:
            gh('release','upload',tag,str(path),'--repo',repository)
    release = release_by_tag(base, tag)
    if check_assets(release) != set(desired):
        raise ValueError('Release asset inventory is incomplete')
    if release['draft']:
        gh('release','edit',tag,'--repo',repository,'--draft=false','--latest')
    result = release_by_tag(base, tag)
    if result['draft'] or result['prerelease']:
        raise ValueError('Release did not reach the expected published state')
    return {'ok': True, 'url': result['html_url'], 'tag': tag, 'commit': manifest['commit'],
            'downloaded_asset_sha256': desired}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repository', required=True)
    parser.add_argument('--tag', required=True)
    parser.add_argument('--directory', type=Path, default=Path('dist'))
    args = parser.parse_args()
    print(json.dumps(publish(args.repository, args.tag, args.directory.resolve()), indent=2))
