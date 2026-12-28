import fs from 'node:fs'; import path from 'node:path'; import zlib from 'node:zlib';
const mark = fs.statSync('/tmp/mark').mtimeMs, chunk = 65536, parts = [];
const walk = (dir) => { for (const e of fs.readdirSync(dir, {withFileTypes: true})) { const p = path.join(dir, e.name); if (e.isDirectory()) walk(p); else if (e.isFile() && fs.statSync(p).mtimeMs >= mark) { const b = fs.readFileSync(p); for (let i = 0; i < b.length; i += chunk) parts.push(b.subarray(i, i + chunk)); } } };
walk(fs.realpathSync('.build'));
const bytes = parts.reduce((n, b) => n + b.length, 0), mb = (n) => (n / 1e6).toFixed(1), out = [`node ${process.version} chunks ${parts.length} bytes ${mb(bytes)}MB`];
const c = zlib.constants;
for (const [name, pack, open] of [
  ['zstd 1', (b) => zlib.zstdCompressSync(b, {params: {[c.ZSTD_c_compressionLevel]: 1}}), zlib.zstdDecompressSync],
  ['zstd 3', (b) => zlib.zstdCompressSync(b, {params: {[c.ZSTD_c_compressionLevel]: 3}}), zlib.zstdDecompressSync],
  ['deflate 1', (b) => zlib.deflateRawSync(b, {level: 1}), zlib.inflateRawSync]]) {
  if (!pack || !open) continue;
  let at = performance.now(); const packed = parts.map(pack); const packing = performance.now() - at;
  at = performance.now(); packed.forEach((b) => open(b)); const opening = performance.now() - at;
  const kept = packed.reduce((n, b, i) => n + Math.min(Math.ceil(b.length / 4096) * 4096, parts[i].length), 0);
  out.push(`${name}: ${mb(kept)}MB in 4KB blocks, pack ${Math.round(packing)}ms ${Math.round(bytes / 1000 / packing)}MB/s, open ${Math.round(opening)}ms ${Math.round(bytes / 1000 / opening)}MB/s, one core`);
}
console.log('::notice title=pack::' + out.join('%0A'));
