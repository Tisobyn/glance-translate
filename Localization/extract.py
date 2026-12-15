#!/usr/bin/env python3
"""Lists the English texts the app shows, in the order they appear in the code."""
import re, glob, sys
STR = r'"((?:[^"\\\n]|\\.)*)"'
pats = [
    r'\bLf?\(' + STR,
    r'\b(?:Text|Button|Label|Toggle|Section|Link|TextField|SecureField|Picker)\(' + STR,
    r'\.help\(' + STR,
    r'\b(?:title|subtitle|detail|tagline|text|help|prompt): ' + STR,
    r'prompt: Text\(' + STR,
]
skip = re.compile(r'^(|\s*|\d+|%|[A-Z]\d+|[•·→←↑↓⌫⇥↩]|\{.*\}|[\$]|FREE|FREE \+ \$|Ollama|LM Studio|Gemini|Claude|OpenAI|__custom__)$')
seen = {}
for f in sorted(glob.glob('Sources/GlanceTranslate/*.swift')):
    src = open(f).read()
    for pat in pats:
        for m in re.finditer(pat, src):
            k = m.group(1)
            line = src.count('\n', 0, m.start()) + 1
            # keep only keys the code really looks up
            k = k.replace('\\"', '"').replace('\\n','\n')
            if re.search(r'\\\(', k):
                k = re.sub(r'\\\([^)]*\)', '%@', k)
            if skip.match(k): continue
            if 'systemName' in src[m.start()-30:m.start()]: continue
            seen.setdefault(k, (f.split('/')[-1], line))
for k,(f,l) in seen.items():
    print(f'{f}:{l}\t{k}')
