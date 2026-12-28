import fs from 'node:fs';
import { createHash } from 'node:crypto';
const [,, device, label, ...earlier] = process.argv;
const STEP = 4 << 20, SMALL = 4096, UNIT = 65536, started = Date.now(), LIMIT_MS = 90000;
const fd = fs.openSync(device, 'r'), buf = Buffer.alloc(STEP), zero = Buffer.alloc(STEP), prints = [];
let at = 0, stopped = false;
for (;;) {
  const got = fs.readSync(fd, buf, 0, STEP, at);
  if (!got) break;
  if (buf.compare(zero, 0, got, 0, got) !== 0) for (let o = 0; o < got; o += SMALL) {
    if (buf.compare(zero, 0, SMALL, o, o + SMALL) !== 0) prints.push([(at + o) / SMALL, createHash('md5').update(buf.subarray(o, o + SMALL)).digest('base64').slice(0, 11)]);
  }
  at += got;
  if (Date.now() - started > LIMIT_MS) { stopped = true; break; }
}
fs.writeFileSync('/tmp/print-' + label, prints.map((p) => p.join(' ')).join('\n'));
const mb = (n) => Math.round(n / 1e6);
console.log('raw', label, 'read', mb(at) + 'MB', 'stopped', stopped, 'holding', mb(prints.length * SMALL) + 'MB', (Date.now() - started) + 'ms');
for (const other of earlier) {
  const old = new Map(fs.readFileSync('/tmp/print-' + other, 'utf8').split('\n').map((l) => { const [k, v] = l.split(' '); return [Number(k), v]; }));
  const units = new Map(); let changed = 0;
  for (const [k, v] of prints) if (old.get(k) !== v) { changed += 1; const u = Math.floor(k * SMALL / UNIT); units.set(u, (units.get(u) ?? 0) + 1); }
  const full = [...units.values()].filter((n) => n === UNIT / SMALL).length;
  console.log('raw', label, 'against', other, 'changed4k', mb(changed * SMALL) + 'MB', 'units64k', mb(units.size * UNIT) + 'MB', 'fullUnits', full, 'partUnits', units.size - full);
}
