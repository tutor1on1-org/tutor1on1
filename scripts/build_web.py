"""Build and check the immutable Chrome client and package only static files."""
import datetime
import gzip
import json
import os
from pathlib import Path
import re
import subprocess
import tarfile
from urllib.request import Request, urlopen

commit = os.environ['GITHUB_SHA']
if not re.fullmatch('[0-9a-f]{40}', commit):
    raise ValueError('Invalid commit')
version = re.search(r'^version: (\d+\.\d+\.\d+)$', Path('pubspec.yaml').read_text(), re.M)[1]
release = f'v{version}-{commit[:12]}'
base = f'/agent/releases/{release}/'
web = Path('build/web')
subprocess.run([
    'flutter', 'build', 'web', '--release', '--no-pub', '--base-href', base,
    '--pwa-strategy=none', '--no-web-resources-cdn', '--dart-define=APP_LABEL=agent_tutor',
    f'--dart-define=APP_VERSION={version}', f'--dart-define=RELEASE_TAG=v{version}',
], check=True)
worker = web / 'flutter_service_worker.js'
if worker.exists():
    if worker.stat().st_size:
        raise ValueError('Unexpected service worker')
    worker.unlink()

core = [web / name for name in (
    'index.html', 'disable_flutter_service_worker.js', 'flutter_bootstrap.js',
    'main.dart.js', 'manifest.json', 'canvaskit/chromium/canvaskit.js',
    'canvaskit/chromium/canvaskit.wasm',
)]
budget = 6 * 1024 * 1024
size = sum(len(gzip.compress(f.read_bytes(), compresslevel=6)) for f in core)
if size > budget:
    raise ValueError(f'Chrome core exceeds budget at {size} bytes')
manifest = {
    'commit': commit, 'appVersion': version, 'appLabel': 'agent_tutor', 'protocol': 3,
    'releaseId': release, 'releaseTag': f'v{version}', 'entryBaseHref': '/agent/',
    'baseHref': base, 'builtAtUtc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'chromeCoreGzipBudgetBytes': budget, 'chromeCoreGzipBytes': size,
    'chromeCoreRawBytes': sum(f.stat().st_size for f in core),
}
(web / 'release.json').write_text(json.dumps(manifest) + '\n')
subprocess.run(['node', 'scripts/smoke_course_tree.cjs', '--build-root', str(web.resolve()),
                '--expected-release', release], check=True)

api = 'https://api.tutor1on1.org'
with urlopen(api + '/health', timeout=15) as resp:
    health = json.load(resp)
    if health.get('status') != 'ok' or health.get('protocol') != 3:
        raise ValueError('Incompatible API')
origin = 'https://www.tutor1on1.org'
options = Request(api + '/api/learning/courses', method='OPTIONS', headers={
    'Origin': origin, 'Access-Control-Request-Method': 'GET',
    'Access-Control-Request-Headers': 'Authorization,X-Tutor-Protocol',
})
with urlopen(options, timeout=15) as resp:
    allowed = resp.headers.get('Access-Control-Allow-Headers', '').lower()
    if (resp.headers.get('Access-Control-Allow-Origin') != origin or
            not all(h in allowed for h in ('authorization', 'x-tutor-protocol'))):
        raise ValueError('Incompatible CORS policy')

with tarfile.open('build/static.tar.gz', 'w:gz') as archive:
    for root, prefix in [(web, 'app'), (Path('website'), 'site')]:
        for f in sorted(root.rglob('*')):
            if f.is_symlink():
                raise ValueError('Links cannot be published')
            if f.is_file() and not f.name.startswith('.'):
                archive.add(f, arcname=f'{prefix}/{f.relative_to(root)}', recursive=False)
print('Packaged', release)
