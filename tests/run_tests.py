"""Run the offline regression suite with a standalone Lua 5.4 interpreter."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--lua', default=None, help='Path to a Lua 5.4 executable')
args = parser.parse_args()
lua = args.lua or shutil.which('lua5.4') or shutil.which('lua')
if not lua:
    parser.error('Lua 5.4 not found; supply --lua PATH')
root = Path(__file__).resolve().parents[1]
version = subprocess.check_output([lua, '-e', 'io.write(_VERSION)'], text=True)
if version.strip() != 'Lua 5.4':
    parser.error('Expected Lua 5.4, found ' + version)
with tempfile.TemporaryDirectory(prefix='dynasty-production-manager-test-') as scratch:
    saves = Path(scratch) / 'Saves'
    saves.mkdir()
    (saves / 'README.txt').write_text('Temporary test data', encoding='utf-8')
    env = os.environ.copy()
    env['PS_TEST_ROOT'] = scratch
    # Each test has a fresh interpreter, like a newly loaded mod.
    for test in sorted((root / 'tests').glob('*.lua')):
        print('Running ' + test.name, flush=True)
        subprocess.run([lua, '-e', "package.path='Scripts/?.lua;'..package.path", str(test)],
                       cwd=root / 'DynastyProductionManager', env=env, check=True)
print('All offline tests passed.')
