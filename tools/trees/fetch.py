"""Download one Poly Haven model (main file plus its textures) into its own folder.
usage: fetch.py <meta.json> <format> <resolution> <dest dir>"""
import json, sys, os, subprocess
meta, fmt, res, dest = sys.argv[1:5]
j = json.load(open(meta))
v = j[fmt][res]
main = v.get(fmt) or next(iter(v.values()))
jobs = [] if len(sys.argv) > 5 and sys.argv[5] == 'textures-only' else [(os.path.basename(main['url']), main['url'], main['size'])]
for rel, info in main.get('include', {}).items():
    jobs.append((rel, info['url'], info['size']))
total = 0
for rel, url, size in jobs:
    rel = os.path.normpath(rel)
    if rel.startswith('..') or os.path.isabs(rel):
        print('skip odd path', rel); continue
    out = os.path.join(dest, rel)
    os.makedirs(os.path.dirname(out) or dest, exist_ok=True)
    if os.path.exists(out) and os.path.getsize(out) == size:
        total += size; continue
    r = subprocess.run(['curl', '-sS', '--fail', '--retry', '3', '--max-time', '900', '-o', out, url])
    ok = r.returncode == 0 and os.path.getsize(out) == size
    print('%s %8.1f MB %s' % ('ok ' if ok else 'BAD', size / 1e6, rel))
    total += size
print('total %.1f MB in %s' % (total / 1e6, dest))
