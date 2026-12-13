"""Build a clean UE4SS install archive from an explicit file allowlist."""
import argparse
from pathlib import Path
import re
from zipfile import ZipFile, ZIP_DEFLATED

root = Path(__file__).resolve().parents[1]
mod = root / 'DynastyProductionManager'
version = re.search(r"VERSION\s*=\s*'([^']+)'", (mod / 'Scripts/ps_config.lua').read_text())[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--tag', default='v' + version)
args = parser.parse_args()
if not re.fullmatch(r'v\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?', args.tag) or args.tag != 'v' + version:
    parser.error('Tag must exactly match the version in ps_config.lua')
files = [mod / 'enabled.txt', mod / 'Saves/README.txt', *sorted((mod / 'Scripts').rglob('*.lua'))]
if not (mod / 'Scripts/main.lua').is_file():
    raise SystemExit('Missing mod entry point')
out = root / 'dist' / f'DynastyProductionManager-{args.tag}.zip'
out.parent.mkdir(exist_ok=True)
with ZipFile(out, 'w', compression=ZIP_DEFLATED, compresslevel=9) as archive:
    for path in files:
        if path.is_symlink() or not path.is_file():
            raise SystemExit(f'Unexpected file: {path}')
        archive.write(path, path.relative_to(root).as_posix())
    archive.write(root / 'LICENSE', 'DynastyProductionManager/LICENSE')
    archive.write(root / 'docs/INSTALLATION.md', 'DynastyProductionManager/INSTALLATION.md')
print(out)
