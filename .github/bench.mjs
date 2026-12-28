import { packBuildFiles } from './pack-build-files.mjs';
import fs from 'node:fs';
const [folder, sinceMs, label] = process.argv.slice(2);
const mount = fs.realpathSync(process.env.HOME + '/.xenoci-disk');
const started = Date.now();
const done = await packBuildFiles({ mount, folders: [fs.realpathSync(folder)], sinceMs: Number(sinceMs), limitMs: 120000 }).catch((e) => ({ error: String(e.stack).slice(0, 300) }));
console.log(label, JSON.stringify(done), 'ms', Date.now() - started);
