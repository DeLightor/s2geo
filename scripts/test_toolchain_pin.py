#!/usr/bin/env python3
# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
"""Fail-closed tests for the locked toolchain and CI configuration."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from toml_compat import loads as _loads
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.github/actions/setup-moon'))
import setup


class ToolchainPinTest(unittest.TestCase):
    def test_lock_complete(self):
        raw = (ROOT / 'toolchain.lock').read_text()
        self.assertNotIn('latest', raw.lower())
        lock = _loads(raw)
        self.assertEqual(lock['moonbit']['compiler_tag'], '1.0.0-rc2+ca74ebe6d')
        for version in ('moon_version', 'moonc_version', 'moonrun_version'):
            self.assertTrue(lock['moonbit'][version])
        for item in (lock['moonbit']['archives']['darwin_aarch64'], lock['moonbit']['archives']['linux_x86_64'], lock['moonbit']['archives']['core'], lock['go']['archives']['darwin_arm64'], lock['go']['archives']['linux_amd64']):
            self.assertRegex(item['sha256'], r'^[0-9a-f]{64}$')
            self.assertTrue(item['url'].startswith('https://'))
            self.assertGreater(item['bytes'], 0)

    def test_checksum_rejects_tampering(self):
        with tempfile.TemporaryDirectory(dir=os.environ.get('TMPDIR')) as directory:
            path = Path(directory) / 'archive'
            path.write_bytes(b'original')
            setup.verify_archive(path, hashlib.sha256(b'original').hexdigest(), len(b'original'))
            with self.assertRaises(ValueError):
                setup.verify_archive(path, '0' * 64, len(b'original'))
            path.write_bytes(b'tampered')
            with self.assertRaises(ValueError):
                setup.verify_archive(path, hashlib.sha256(b'original').hexdigest(), len(b'original'))

    def test_unknown_platform_fails(self):
        with self.assertRaises(ValueError):
            setup.platform_key('Windows', 'AMD64')

    def test_secret_scan_on_clean_ci_without_git_identity(self):
        with tempfile.TemporaryDirectory(dir=os.environ.get('TMPDIR')) as directory:
            root = Path(directory)
            (root / 'scripts').mkdir()
            shutil.copy(ROOT / 'scripts/secret-scan.sh', root / 'scripts/secret-scan.sh')
            env = dict(os.environ, GIT_CONFIG_GLOBAL='/dev/null', GIT_CONFIG_NOSYSTEM='1')
            subprocess.run(['git', 'init', '-q', str(root)], env=env, check=True)
            subprocess.run(['git', 'add', 'scripts/secret-scan.sh'], cwd=root, env=env, check=True)
            ci = subprocess.run(['bash', 'scripts/secret-scan.sh', '--working-tree'], cwd=root, env=env, capture_output=True, text=True)
            self.assertEqual(ci.returncode, 0, ci.stdout + ci.stderr)
            pre_push = subprocess.run(['bash', 'scripts/secret-scan.sh', '--pre-push'], cwd=root, env=env, capture_output=True, text=True)
            self.assertNotEqual(pre_push.returncode, 0)

    def test_workflow_yaml_and_no_scaffold(self):
        path = ROOT / '.github/workflows/ci.yml'
        subprocess.run(['ruby', '-e', "require 'yaml'; YAML.parse_file(ARGV.fetch(0))", str(path)], check=True)
        workflow = path.read_text().lower()
        for forbidden in ('setup-moonbit', 'setup-moonup', 'm0', 'moon bench --target native'):
            self.assertNotIn(forbidden, workflow)
        # GitHub's requested runner labels are distinct from toolchain versions.
        self.assertNotIn('latest', workflow.replace('ubuntu-latest', '').replace('macos-latest', ''))


if __name__ == '__main__':
    unittest.main()
