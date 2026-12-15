#!/usr/bin/env python3
"""Turns Localization/translations/<lang>.txt into <lang>.lproj files that build.sh copies into the app.

keys.txt          N|English text           (the key the code looks up)
translations/xx   N|Translated text        (same numbers, same placeholders)
"""
import re, os, sys, glob, shutil
here = os.path.dirname(os.path.abspath(__file__))
out_root = os.path.join(here, 'lproj')

def read_pairs(path):
    pairs = {}
    for n, line in enumerate(open(path, encoding='utf-8').read().split('\n'), 1):
        if not line.strip(): continue
        m = re.match(r'^(\d+)\|(.*)$', line)
        if not m: sys.exit(f'{path}:{n}: bad line: {line[:60]}')
        pairs[int(m.group(1))] = m.group(2)
    return pairs

def holes(s):
    # %@  %lld  %.1f  %1$@  ->  comparable list
    return sorted(re.sub(r'%\d+\$', '%', h) for h in re.findall(r'%(?:\d+\$)?(?:\.\d)?(?:@|lld|f)', s))

def esc(s):
    return s.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')

keys = read_pairs(os.path.join(here, 'keys.txt'))
services_key = max(keys)
shutil.rmtree(out_root, ignore_errors=True)
bad = 0
codes = ['en']
os.makedirs(os.path.join(out_root, 'en.lproj'))
open(os.path.join(out_root, 'en.lproj', 'Localizable.strings'), 'w').write('/* English is the text in the code. */\n')
for path in sorted(glob.glob(os.path.join(here, 'translations', '*.txt'))):
    code = os.path.basename(path)[:-4]
    tr = read_pairs(path)
    lines, missing = [], []
    for n, en in keys.items():
        t = tr.get(n, '').strip()
        if not t: missing.append(n); continue
        if holes(t) != holes(en):
            print(f'{code}: #{n} placeholders differ: {t!r} vs {en!r}'); bad += 1; continue
        lines.append(f'"{esc(en)}" = "{esc(t)}";')
    extra = [n for n in tr if n not in keys]
    if extra: print(f'{code}: unknown numbers {extra}'); bad += 1
    if missing: print(f'{code}: {len(missing)} missing (English is used): {missing[:12]}')
    d = os.path.join(out_root, f'{code}.lproj'); os.makedirs(d)
    open(os.path.join(d, 'Localizable.strings'), 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
    if services_key in tr and tr[services_key].strip():
        open(os.path.join(d, 'ServicesMenu.strings'), 'w', encoding='utf-8').write(
            f'"{esc(keys[services_key])}" = "{esc(tr[services_key].strip())}";\n')
    codes.append(code)
open(os.path.join(here, 'languages.txt'), 'w').write('\n'.join(codes) + '\n')
print(f'{len(codes)} languages written to {out_root}')
sys.exit(1 if bad else 0)
