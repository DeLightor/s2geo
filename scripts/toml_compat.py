# Copyright 2026 The s2geo Authors. Licensed under the Apache License, Version 2.0.
"""Minimal stdlib-only TOML loader for the lock files (Python 3.8+).

Covers exactly the subset used by toolchain.lock / tools/upstream.lock:
comments, [table] / [a.b.c] headers, [[array of tables]], basic strings,
integers. When tomllib (3.11+) is present it is used directly.
"""
import re

try:  # Python >= 3.11
    from tomllib import loads as loads  # noqa: F401
except ImportError:  # pragma: no cover - Python 3.8-3.10
    _HEADER = re.compile(r'^\[\[?([A-Za-z0-9_.\-]+)\]\]?$')
    _KV = re.compile(r'^([A-Za-z0-9_\-]+)\s*=\s*(.+)$')

    def _value(raw):
        raw = raw.strip()
        if len(raw) >= 2 and raw[0] == '"' and raw[-1] == '"':
            body, out, i = raw[1:-1], [], 0
            while i < len(body):
                ch = body[i]
                if ch == '\\' and i + 1 < len(body):
                    out.append({'n': '\n', 't': '\t', '"': '"', '\\': '\\'}.get(body[i + 1], body[i + 1]))
                    i += 2
                    continue
                out.append(ch)
                i += 1
            return ''.join(out)
        if re.match(r'^[+-]?\d+$', raw):
            return int(raw)
        raise ValueError('unsupported TOML value: %r' % raw)

    def loads(text):
        root, current = {}, {}
        current = root
        for lineno, line in enumerate(text.splitlines(), 1):
            stripped = line.strip()
            if not stripped or stripped.startswith('#'):
                continue
            if stripped.startswith('[[') and stripped.endswith(']]'):
                parts = stripped[2:-2].strip().split('.')
                node = root
                for part in parts[:-1]:
                    node = node.setdefault(part, {})
                    if isinstance(node, list):
                        node = node[-1]
                table = {}
                node.setdefault(parts[-1], []).append(table)
                current = table
                continue
            if stripped.startswith('[') and stripped.endswith(']'):
                node = root
                for part in stripped[1:-1].strip().split('.'):
                    node = node.setdefault(part, {})
                    if isinstance(node, list):
                        node = node[-1]
                current = node
                continue
            match = _KV.match(stripped)
            if not match:
                raise ValueError('unparsable TOML line %d: %r' % (lineno, line))
            current[match.group(1)] = _value(match.group(2))
        return root
