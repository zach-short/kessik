"""Manage the per-login Kessik observer. No root access or model credentials."""
import argparse
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile

LABEL = 'com.kessik.performance'


def atomic(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
        output.write(data)
    os.replace(output.name, path)


def manage(action):
    os.umask(0o077)
    home = Path.home()
    folder = home / 'Library/LaunchAgents'
    plist = folder / (LABEL + '.plist')
    domain = f'gui/{os.getuid()}'
    service = domain + '/' + LABEL
    target = home / '.local/state/agent-outcomes'
    program = target / 'observe.py'
    config = dict(Label=LABEL, RunAtLoad=True, StartInterval=60, ProcessType='Background',
                  ProgramArguments=['/usr/bin/python3', '-IB', str(program), 'scan'])
    if plist.is_symlink() or (plist.exists() and plistlib.loads(plist.read_bytes()) != config):
        raise SystemExit('A different LaunchAgent already uses this name.')
    running = subprocess.run(['/bin/launchctl', 'print', service], stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL).returncode == 0
    if running and not plist.exists():
        raise SystemExit('An unknown service already uses this name.')
    if action == 'stop':
        if running:
            subprocess.run(['/bin/launchctl', 'bootout', service], check=True)
        plist.unlink(missing_ok=True)
        print('Collection stopped. Private results remain on this Mac.')
        return
    folder.mkdir(parents=True, exist_ok=True)
    target.mkdir(mode=0o700, parents=True, exist_ok=True)
    if target.is_symlink() or target.stat().st_uid != os.getuid() or target.stat().st_mode & 0o077:
        raise SystemExit('Expected a private directory.')
    atomic(program, Path(__file__).with_name('observe.py').read_bytes())
    subprocess.run(config['ProgramArguments'], check=True)
    if not running:
        atomic(plist, plistlib.dumps(config))
        subprocess.run(['/bin/launchctl', 'bootstrap', domain, str(plist)], check=True)
    print('Kessik checks local activity every minute while you are signed in.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('action', choices=('install', 'stop'))
    manage(parser.parse_args().action)
