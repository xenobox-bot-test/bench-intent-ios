import { execFile } from 'node:child_process';
import fs from 'node:fs/promises';
import path from 'node:path';
import { promisify } from 'node:util';

const exec = promisify(execFile);
const PACK_DIR = '.xenoci-pack';
const PACKERS = 8;
const BATCH_BYTES = 32 * 1024 * 1024;
const BATCH_FILES = 64;
const LSTATS_AT_ONCE = 16;
const STAT_BLOCK_BYTES = 512;
const SMALLEST_FILE_BYTES = 4096;
const COMPARE_CHUNK_BYTES = 1024 * 1024;
export const WORTH_PACKING_BYTES = 64 * 1024 * 1024;
export const PACK_LIMIT_MS = 30_000;

const ditto = (from, to, timeout) => exec('/usr/bin/ditto', ['--hfsCompression', from, to], { timeout, killSignal: 'SIGKILL' });
const bytesOnDisk = (st) => Number(st.blocks) * STAT_BLOCK_BYTES;
const sameFile = (a, b) => a.isFile() && b.isFile() && a.size === b.size && a.mtimeNs === b.mtimeNs && a.mode === b.mode && a.uid === b.uid;

async function filesWrittenSince(root, sinceNs) {
  const files = [], pending = [root];
  while (pending.length) {
    const folder = pending.pop();
    const entries = await fs.readdir(folder, { withFileTypes: true }).catch(() => []);
    pending.push(...entries.filter((entry) => entry.isDirectory()).map((entry) => path.join(folder, entry.name)));
    const names = entries.filter((entry) => entry.isFile()).map((entry) => path.join(folder, entry.name));
    for (let at = 0; at < names.length; at += LSTATS_AT_ONCE) {
      const batch = names.slice(at, at + LSTATS_AT_ONCE);
      const stats = await Promise.all(batch.map((file) => fs.lstat(file, { bigint: true }).catch(() => null)));
      for (const [i, st] of stats.entries()) {
        if (!st?.isFile() || st.nlink !== 1n || st.ctimeNs <= sinceNs || st.size <= SMALLEST_FILE_BYTES) continue;
        const isPacked = bytesOnDisk(st) < Number(st.size);
        if (!isPacked) files.push({ file: batch[i], st });
      }
    }
  }
  return files;
}

function inBatches(files) {
  const batches = [];
  let bytes = 0;
  for (const one of [...files].sort((a, b) => Number(b.st.size - a.st.size))) {
    const size = Number(one.st.size), batch = batches.at(-1);
    const fits = batch && batch.length < BATCH_FILES && bytes + size <= BATCH_BYTES;
    if (fits) { batch.push(one); bytes += size; } else { batches.push([one]); bytes = size; }
  }
  return batches;
}

async function holdsTheSame(a, b) {
  const [left, right] = await Promise.all([fs.open(a), fs.open(b).catch(() => null)]);
  try {
    if (!right) return false;
    const mine = Buffer.allocUnsafe(COMPARE_CHUNK_BYTES), theirs = Buffer.allocUnsafe(COMPARE_CHUNK_BYTES);
    for (let at = 0; ;) {
      const { bytesRead } = await left.read(mine, 0, mine.length, at);
      let got = 0;
      while (got < bytesRead) {
        const more = await right.read(theirs, got, bytesRead - got, at + got);
        if (more.bytesRead === 0) return false;
        got += more.bytesRead;
      }
      if (bytesRead === 0) return (await right.read(theirs, 0, 1, at)).bytesRead === 0;
      if (mine.compare(theirs, 0, bytesRead, 0, bytesRead) !== 0) return false;
      at += bytesRead;
    }
  } finally {
    await Promise.all([left.close(), right?.close()]);
  }
}

async function packBatch({ files, from, to, compress, timeLeft }) {
  if (!(await fs.mkdir(from, { recursive: true }).then(() => true, () => false))) return { packed: 0, savedBytes: 0 };
  await Promise.all(files.map(({ file }, i) => fs.link(file, path.join(from, String(i))).catch(() => {})));
  await compress(from, to, timeLeft()).catch(() => {});
  let packed = 0, savedBytes = 0;
  for (const [i, { file, st }] of files.entries()) {
    if (timeLeft() <= 1) break;
    const made = path.join(to, String(i));
    const [now, copy] = await Promise.all([file, made].map((one) => fs.lstat(one, { bigint: true }).catch(() => null)));
    if (!now || !copy || now.ino !== st.ino || !sameFile(now, st) || !sameFile(copy, st)) continue;
    const saves = bytesOnDisk(st) - bytesOnDisk(copy);
    if (saves <= 0 || !(await holdsTheSame(file, made).catch(() => false))) continue;
    const replaced = await fs.rename(made, file).then(() => true, () => false);
    if (replaced) { packed += 1; savedBytes += saves; }
  }
  return { packed, savedBytes };
}

export async function packBuildFiles({ mount, folders, sinceMs, compress = ditto, statfs = fs.statfs, now = Date.now, worthBytes = WORTH_PACKING_BYTES, limitMs = PACK_LIMIT_MS }) {
  const deadline = now() + limitMs, timeLeft = () => Math.max(1, deadline - now());
  const work = path.join(mount, PACK_DIR);
  await fs.rm(work, { recursive: true, force: true });
  const files = (await Promise.all(folders.map((folder) => filesWrittenSince(folder, BigInt(Math.floor(sinceMs)) * 1_000_000n)))).flat();
  const writtenBytes = files.reduce((sum, { st }) => sum + bytesOnDisk(st), 0);
  if (writtenBytes < worthBytes) return null;
  const room = await statfs(mount);
  if (Number(room.bavail) * Number(room.bsize) < writtenBytes) return null;
  try {
    const batches = inBatches(files).entries();
    let packed = 0, savedBytes = 0;
    await Promise.all(Array.from({ length: PACKERS }, async () => {
      for (const [i, batch] of batches) {
        if (timeLeft() <= 1) return;
        const done = await packBatch({ files: batch, from: path.join(work, `from-${i}`), to: path.join(work, `to-${i}`), compress, timeLeft });
        packed += done.packed;
        savedBytes += done.savedBytes;
      }
    }));
    return { files: files.length, packed, writtenBytes, savedBytes };
  } finally {
    await fs.rm(work, { recursive: true, force: true });
  }
}