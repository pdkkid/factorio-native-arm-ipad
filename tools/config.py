"""Machine-local settings; only the example belongs in version control."""
import json
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONFIG_PATH = ROOT / '.local-config.json'
SETTINGS = json.loads(CONFIG_PATH.read_text()) if CONFIG_PATH.exists() else {}
DEFAULT_APP = Path(os.environ.get('FACTORIO_APP') or SETTINGS.get('factorio_app') or
                   Path.home() / 'Library/Application Support/Steam/steamapps/common/Factorio/factorio.app').expanduser()
CMAKE = os.environ.get('FACTORIO_CMAKE') or SETTINGS.get('cmake') or 'cmake'
DEFAULT_BUNDLE_ID = 'local.factorio.loaderprobe'
# 2.1.25 build 88022 (macOS Steam). It embeds SDL 3.4.18, which tools/prepare_sdl.py rebuilds for iOS.
# The SDL2-based 2.0.77 build needs the upstream repository instead.
SUPPORTED_SHA256 = {'ce17e29ca6a6431f0af0e9275058e3215219379e08e1f089de04c9ebe098a63a'}

def validate_source(app):
    import hashlib
    binary = app / 'Contents/MacOS/factorio'
    if not binary.is_file():
        raise ValueError(f'Factorio executable not found: {binary}. Run tools/setup.py --app /path/to/factorio.app')
    digest = hashlib.sha256(binary.read_bytes()).hexdigest()
    if digest not in SUPPORTED_SHA256:
        raise ValueError(f'Unsupported Factorio executable SHA-256: {digest}\n'
                         f'Supported: {sorted(SUPPORTED_SHA256)} (2.1.25 build 88022, macOS Steam universal binary).\n'
                         'Do not bypass this check: the patches are specific to this executable.')
    for relative in ('Contents/Info.plist', 'Contents/data/base/info.json', 'Contents/data/core/info.json'):
        if not (app / relative).is_file():
            raise ValueError(f'Incomplete Factorio app: missing {relative}')
    return digest
