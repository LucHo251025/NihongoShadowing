"""Import the approved Colab download into the local curriculum's draft bank."""

import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import shutil
import tempfile
import time
from zipfile import BadZipFile, ZipFile

from sqlalchemy.orm import Session

from ..database import engine
from .import_generated_questions import import_result


EXPORTS = Path(__file__).resolve().parents[3] / 'dataTraining/exports'
RELEASES = ('n5-beginner-v3', 'n4-n3-n2')
DOWNLOAD = re.compile(r'jlpt-generated-drafts(?: \(\d+\))?\.zip')
MAX_RELEASE_BYTES = 300_000_000


def import_bundle(db, bundle, exports=EXPORTS):
    with ZipFile(bundle) as archive, tempfile.TemporaryDirectory(dir=exports) as temporary:
        expected = {f'{release}-generated-drafts.zip': release for release in RELEASES}
        names = archive.namelist()
        if not names or len(names) != len(set(names)) or not set(names) <= expected.keys():
            raise ValueError('The download does not contain a recognized JLPT draft bundle')
        paths = {}
        for name in names:
            if archive.getinfo(name).file_size > MAX_RELEASE_BYTES:
                raise ValueError(f'Unexpectedly large release: {name}')
            release = expected[name]
            path = Path(temporary) / name
            with archive.open(name) as source, path.open('wb') as target:
                shutil.copyfileobj(source, target)
            manifest = exports / f'{release}-training.zip'
            import_result(db, path, manifest, dry_run=True)
            paths[release] = (path, manifest)
        results = {
            release: import_result(db, path, manifest)
            for release, (path, manifest) in paths.items()
        }
    destination = exports / f'jlpt-generated-drafts-{datetime.now():%Y%m%d-%H%M%S}.zip'
    if bundle.resolve() != destination.resolve():
        with bundle.open('rb') as source, destination.open('xb') as target:
            shutil.copyfileobj(source, target)
    return {
        'observed_at': datetime.now(timezone.utc).isoformat(),
        'archive': str(destination),
        'releases': results,
        'missing_releases': [name for name in RELEASES if name not in results],
        'published': 0,
    }


def wait_download(folder, since, minutes):
    deadline = time.monotonic() + minutes * 60
    while time.monotonic() < deadline:
        matches = sorted(
            (path for path in folder.glob('jlpt-generated-drafts*.zip')
             if DOWNLOAD.fullmatch(path.name) and path.stat().st_mtime >= since),
            key=lambda path: path.stat().st_mtime,
            reverse=True,
        )
        for path in matches:
            try:
                with ZipFile(path) as archive:
                    archive.infolist()
                return path
            except (BadZipFile, PermissionError):
                continue
        time.sleep(30)
    raise TimeoutError('No completed JLPT draft download was found during the wait window')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument('--bundle', type=Path)
    source.add_argument('--wait-download', type=Path)
    parser.add_argument('--since', type=float, default=0, help='Ignore earlier downloads')
    parser.add_argument('--wait-minutes', type=int, default=240)
    parser.add_argument('--receipt', type=Path)
    args = parser.parse_args()
    if engine.url.get_backend_name() != 'mysql' or engine.url.host not in {'localhost', '127.0.0.1', '::1'}:
        raise ValueError('This command is configured only for the local MySQL curriculum')
    if engine.url.database != 'nihongo_demo':
        raise ValueError('Expected the local nihongo_demo curriculum')
    bundle = args.bundle
    if args.wait_download:
        print(f'Waiting for the approved JLPT bundle in {args.wait_download}', flush=True)
        bundle = wait_download(args.wait_download, args.since, args.wait_minutes)
    with Session(engine) as session:
        result = import_bundle(session, bundle)
    content = json.dumps(result, ensure_ascii=False, indent=2) + '\n'
    if args.receipt:
        args.receipt.write_text(content, encoding='utf-8')
    print(content, flush=True)
