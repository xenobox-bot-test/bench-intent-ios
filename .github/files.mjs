import fs from 'node:fs';
import path from 'node:path';
const [,, mount, since, label] = process.argv, from = BigInt(since) * 1000000n, sums = new Map(), kinds = new Map();
let files = 0, dirs = 0, dirsNew = 0, all = 0, news = 0, newBytes = 0, links = 0;
const add = (map, key, bytes) => { const v = map.get(key) ?? [0, 0]; v[0] += 1; v[1] += bytes; map.set(key, v); };
const pending = [mount];
while (pending.length) {
  const dir = pending.pop(); dirs += 1;
  try { if (fs.lstatSync(dir, { bigint: true }).ctimeNs > from) dirsNew += 1; } catch {}
  let entries; try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { continue; }
  for (const e of entries) {
    const at = path.join(dir, e.name);
    if (e.isDirectory()) { pending.push(at); continue; }
    let st; try { st = fs.lstatSync(at, { bigint: true }); } catch { continue; }
    files += 1; const bytes = Number(st.blocks) * 512; all += bytes;
    if (st.ctimeNs <= from) continue;
    news += 1; newBytes += bytes; if (st.nlink > 1n) links += 1;
    add(sums, path.relative(mount, dir).split('/').slice(0, 5).join('/'), bytes); add(kinds, e.name.startsWith('.') ? e.name.slice(0, 24) : path.extname(e.name) || '(none)', bytes);
  }
}
const mb = (n) => (n / 1e6).toFixed(1), top = (map) => [...map].sort((a, b) => b[1][1] - a[1][1]).slice(0, 12).map(([k, [n, b]]) => k + '=' + n + '/' + mb(b)).join(' ; ');
console.log('files', label, 'all', files, mb(all) + 'MB', 'dirs', dirs, 'newdirs', dirsNew, 'new', news, mb(newBytes) + 'MB', 'linked', links);
console.log('files', label, 'folders', top(sums));
console.log('files', label, 'kinds', top(kinds));
