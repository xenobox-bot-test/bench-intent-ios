import fcntl, hashlib, json, os, struct, subprocess, sys, pickle, time
mode, mount, dev, since, state = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), sys.argv[5]
UNIT, PIECE = 65536, 4096
raw = dev.replace('/dev/disk', '/dev/rdisk')
info = subprocess.run(['diskutil', 'info', dev], capture_output=True, text=True).stdout
base = next((int(l.split('(')[1].split()[0]) for l in info.splitlines() if 'Partition Offset' in l), 0)
fd = os.open(raw, os.O_RDONLY)
def read(at, size):
    lo = at // PIECE * PIECE
    hi = -(-(at + size) // PIECE) * PIECE
    out = b''
    while lo + len(out) < hi:
        got = os.pread(fd, min(8 << 20, hi - lo - len(out)), lo + len(out))
        if not got: break
        out += got
    return out[at - lo:at - lo + size]
head = read(1024, 512)
assert head[:2] in (b'H+', b'HX'), head[:4]
block = struct.unpack('>I', head[40:44])[0]
areas, short = {'header': [(0, PIECE)]}, []
for i, name in enumerate(['bitmap', 'extents', 'catalog', 'attributes', 'startup']):
    fork = head[112 + 80 * i:192 + 80 * i]
    size, clump, total = struct.unpack('>QII', fork[:16])
    runs = [struct.unpack('>II', fork[16 + 8 * k:24 + 8 * k]) for k in range(8)]
    if sum(n for s, n in runs) < total: short.append(name)
    areas[name] = [(s * block, n * block) for s, n in runs if n]
where = struct.unpack('>I', head[12:16])[0]
if where:
    note = read(where * block, 512)
    offset, size = struct.unpack('>QQ', note[36:52])
    areas['journal'] = [(offset, size)]
def snap():
    out = {}
    for name, runs in areas.items():
        marks = {}
        for start, size in runs:
            at = start
            while at < start + size:
                part = read(at, min(8 << 20, start + size - at))
                if not part: break
                for k in range(0, len(part), PIECE): marks[at + k] = hashlib.blake2b(part[k:k + PIECE], digest_size=8).digest()
                at += len(part)
        out[name] = marks
    return out
began = time.time()
subprocess.run(['sync'])
now = snap()
print('split', mode, 'block', block, 'partition', base, 'areas', json.dumps({k: round(sum(n for s, n in v) / 1e6, 1) for k, v in areas.items()}), 'short', short, 'ms', int((time.time() - began) * 1000))
if mode == 'before':
    pickle.dump(now, open(state, 'wb')); sys.exit()
old = pickle.load(open(state, 'rb'))
unit = lambda at: (base + at) // UNIT
units, line = {}, []
for name, marks in now.items():
    changed = [at for at, mark in marks.items() if old.get(name, {}).get(at) != mark]
    units[name] = {unit(at) for at in changed}
    line.append('%s 4k=%.1fMB 64k=%.1fMB' % (name, len(changed) * PIECE / 1e6, len(units[name]) * UNIT / 1e6))
print('split areas', ' ; '.join(line))
fileunits, bytes_, lost, runs_, count = set(), 0, 0, 0, 0
def pieces(path, size):
    global lost, runs_
    try: f = os.open(path, os.O_RDONLY)
    except OSError: lost += size; return
    at = 0
    while at < size:
        try: _, run, start = struct.unpack('=Iqq', fcntl.fcntl(f, 65, struct.pack('=Iqq', 0, size - at, at)))
        except OSError: lost += size - at; break
        if run <= 0: lost += size - at; break
        run = min(run, size - at); runs_ += 1
        fileunits.update(range(unit(start), unit(start + run - 1) + 1)); at += run
    os.close(f)
for folder, _, names in os.walk(mount):
    for name in names:
        path = os.path.join(folder, name)
        try: st = os.lstat(path)
        except OSError: continue
        if st.st_ctime <= since or not os.path.isfile(path) or os.path.islink(path): continue
        count += 1; bytes_ += st.st_blocks * 512
        if st.st_flags & 0x20:
            fork = path + '/..namedfork/rsrc'
            try: size = os.stat(fork).st_size
            except OSError: size = 0
            if size: pieces(fork, size)
        elif st.st_size: pieces(path, st.st_size)
special = set().union(*units.values())
mb = lambda s: '%.1fMB' % (len(s) * UNIT / 1e6)
print('split files', count, 'allocated %.1fMB' % (bytes_ / 1e6), 'units', mb(fileunits), 'runs', runs_, 'unmapped %.1fMB' % (lost / 1e6))
print('split special', mb(special), 'both', mb(special & fileunits), 'together', mb(special | fileunits), 'ms', int((time.time() - began) * 1000))
