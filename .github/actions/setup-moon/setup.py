#!/usr/bin/env python3
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
"""Download and verify the exact MoonBit archives before extraction."""
import hashlib
import os
from pathlib import Path
import platform
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'scripts'))
from toml_compat import loads as _loads
import urllib.request


def platform_key(system, machine):
    supported = {('Linux', 'x86_64'): 'linux_x86_64', ('Darwin', 'arm64'): 'darwin_aarch64'}
    try:
        return supported[(system, machine)]
    except KeyError:
        raise ValueError(f'unsupported platform: {system} {machine}') from None


def verify_archive(path, sha256, size):
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(block)
    if path.stat().st_size != size or digest.hexdigest() != sha256:
        raise ValueError(f'archive size or SHA-256 mismatch: {path.name}')


def main():
    root = Path(os.environ['GITHUB_WORKSPACE'])
    home = Path(os.environ['RUNNER_TEMP']) / 's2geo-moon'
    home.mkdir(parents=True, exist_ok=True)
    lib = home / 'lib'
    lib.mkdir(exist_ok=True)
    lock = _loads((root / 'toolchain.lock').read_text())['moonbit']
    for key, dest in ((platform_key(platform.system(), platform.machine()), home), ('core', lib)):
        item = lock['archives'][key]
        archive = home / (key + '.tar.gz')
        try:
            with urllib.request.urlopen(item['url']) as response, archive.open('wb') as out:
                while chunk := response.read(1024 * 1024):
                    out.write(chunk)
            verify_archive(archive, item['sha256'], item['bytes'])
            subprocess.run(['tar', '-xzf', str(archive), '-C', str(dest)], check=True)
        finally:
            archive.unlink(missing_ok=True)
    bin_dir = home / 'bin'
    for path in bin_dir.iterdir():
        if path.is_file():
            path.chmod(path.stat().st_mode | 0o111)
    tcc = bin_dir / 'internal/tcc'
    if tcc.exists():
        tcc.chmod(tcc.stat().st_mode | 0o111)
    (bin_dir / 'moonx').symlink_to('moon')
    env = dict(os.environ, MOON_HOME=str(home), PATH=str(bin_dir) + os.pathsep + os.environ['PATH'])
    subprocess.run([str(bin_dir / 'moon'), '-C', str(lib / 'core'), 'bundle', '--warn-list', '-a', '--all'], env=env, check=True)
    output = subprocess.check_output([str(bin_dir / 'moon'), 'version', '--all'], env=env, text=True)
    print(output, end='')
    for field in ('moon_version', 'moonc_version', 'moonrun_version'):
        if not any(line.startswith(lock[field] + ' ') or line == lock[field] for line in output.splitlines()):
            raise ValueError(f'{field} does not match lock')
    with open(os.environ['GITHUB_PATH'], 'a') as out:
        print(bin_dir, file=out)
    with open(os.environ['GITHUB_ENV'], 'a') as out:
        print(f'MOON_HOME={home}', file=out)


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        print(f'MoonBit setup failed: {exc}', file=sys.stderr)
        sys.exit(1)
