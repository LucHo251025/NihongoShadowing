from pathlib import Path


STATIC_DIR = Path(__file__).resolve().parent / 'static'
UPLOAD_DIR = STATIC_DIR / 'uploads'
# Older versions saved uploads relative to the working directory at repo root.
LEGACY_UPLOAD_DIR = STATIC_DIR.parent.parent / 'static' / 'uploads'

UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
