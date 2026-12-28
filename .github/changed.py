import os, shutil, sys
mode, root, kept, block = sys.argv[1], os.path.realpath('.build'), '/tmp/kept', 65536
def files():
    for d, _, names in os.walk(root):
        for n in names:
            p = os.path.join(d, n)
            if os.path.isfile(p) and not os.path.islink(p): yield p, os.path.relpath(p, root)
if mode == 'before':
    open('/tmp/mark', 'w').close()
    for p, r in files():
        if os.path.getsize(p) > 4096:
            to = os.path.join(kept, r); os.makedirs(os.path.dirname(to), exist_ok=True); shutil.copyfile(p, to)
    sys.exit()
mark, total, written, same, rows = os.path.getmtime('/tmp/mark'), 0, 0, 0, []
for p, r in files():
    size = os.path.getsize(p); total += size
    if os.path.getmtime(p) < mark: continue
    equal, old = 0, os.path.join(kept, r)
    if os.path.exists(old):
        with open(p, 'rb') as a, open(old, 'rb') as b:
            while True:
                x = a.read(block)
                if not x: break
                equal += len(x) if x == b.read(block) else 0
    written += size; same += equal; rows.append((size, equal, r))
rows.sort(reverse=True)
import hashlib, zlib
held = set()
for d, _, names in os.walk(kept):
    for n in names:
        with open(os.path.join(d, n), 'rb') as f:
            while (x := f.read(4096)): held.add(hashlib.blake2b(x, digest_size=16).digest())
seen = new = packed = packed_new = 0
for s, e, r in rows:
    with open(os.path.join(root, r), 'rb') as f:
        while (big := f.read(block)):
            packed += min(len(big), len(zlib.compress(big, 1))); fresh = []
            for at in range(0, len(big), 4096):
                x = big[at:at + 4096]; h = hashlib.blake2b(x, digest_size=16).digest(); seen += len(x)
                if h not in held: held.add(h); new += len(x); fresh.append(x)
            fresh = b''.join(fresh); packed_new += min(len(fresh), len(zlib.compress(fresh, 1)))
mb = lambda n: round(n / 1e6, 1)
top = '%0A'.join(f'{mb(s)}MB same {mb(e)}MB {r}' for s, e, r in rows[:25])
kinds = {}
for s, e, r in rows:
    k = os.path.splitext(r)[1] or 'no ext'; n, a, b = kinds.get(k, (0, 0, 0)); kinds[k] = (n + 1, a + s, b + e)
kinds = '%0A'.join(f'{k} {n} files {mb(a)}MB same {mb(b)}MB' for k, (n, a, b) in sorted(kinds.items(), key=lambda i: -i[1][1])[:15])
print(f'::notice title=written::total {mb(total)}MB written {mb(written)}MB in {len(rows)} files, same blocks {mb(same)}MB, 4KB pieces never held before {mb(new)}MB of {mb(seen)}MB, packed {mb(packed)}MB, packed and never held {mb(packed_new)}MB, kept files {sum(len(n) for _,_,n in os.walk(kept))}')
print(f'::notice title=top::{top}')
print(f'::notice title=kinds::{kinds}')
