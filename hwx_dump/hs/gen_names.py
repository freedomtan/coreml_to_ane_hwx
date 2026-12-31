#!/usr/bin/env python3
"""Regenerate HwxNames.hs from ../hwx_register_names.h (run from hwx_dump/hs)."""
import re, pathlib
here = pathlib.Path(__file__).resolve().parent
src = re.sub(r'//[^\n]*', '', (here.parent / 'hwx_register_names.h').read_text())
pat = re.compile(r'static\s+const\s+char\s*\*\s*(\w+)\s*\[[^\]]*\]\s*=\s*\{(.*?)\};', re.S)
out = ['{-# LANGUAGE OverloadedStrings #-}', '',
       '-- | Register-name tables, mechanically derived from hwx_register_names.h.',
       '-- Regenerate with gen_names.py rather than hand-editing.',
       'module HwxNames where', '', 'import Data.Text (Text)', '']
for m in pat.finditer(src):
    names = re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(2))
    hs = 'hwx_' + m.group(1)
    out += ['-- | %d entries' % len(names), '%s :: [Text]' % hs, '%s =' % hs]
    cur, lines = '  [ ', []
    for i, n in enumerate(names):
        tok = '"%s"' % n + (', ' if i < len(names) - 1 else '')
        if len(cur) + len(tok) > 96 and cur.strip() != '[':
            lines.append(cur.rstrip()); cur = '    '
        cur += tok
    lines.append(cur.rstrip() + ' ]')
    out += lines + ['']
(here / 'HwxNames.hs').write_text('\n'.join(out))
