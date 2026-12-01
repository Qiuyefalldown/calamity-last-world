import fs from 'node:fs';
import zlib from 'node:zlib';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// Fetch only Android entries from the official multi-platform ZIP using HTTPS ranges.
// Every response must be partial; never fall back to downloading the entire 1.28GB archive.
const root = path.dirname(fileURLToPath(import.meta.url));
const url = 'https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz';
const size = 1281349702;
async function range(start, end) {
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      const response = await fetch(url, { headers: { Range: `bytes=${start}-${end}` }, signal: AbortSignal.timeout(60000) });
      if (response.status !== 206) { await response.body?.cancel(); throw Error(`Expected HTTP 206, got ${response.status}`); }
      if (response.headers.get('content-range') !== `bytes ${start}-${end}/${size}`) { await response.body?.cancel(); throw Error('Unexpected Content-Range'); }
      const bytes = Buffer.from(await response.arrayBuffer());
      if (bytes.length !== end - start + 1) throw Error('Truncated range response');
      return bytes;
    } catch (error) { if (attempt === 2) throw error; }
  }
}
const tailStart = size - 65536;
const tail = await range(tailStart, size - 1);
let eocd = -1;
for (let i = tail.length - 22; i >= 0; i--) if (tail.readUInt32LE(i) === 0x06054b50) { eocd = i; break; }
if (eocd < 0) throw Error('ZIP directory missing');
const directorySize = tail.readUInt32LE(eocd + 12);
const directoryStart = tail.readUInt32LE(eocd + 16);
const directory = directoryStart >= tailStart ? tail.subarray(directoryStart - tailStart, directoryStart - tailStart + directorySize) : await range(directoryStart, directoryStart + directorySize - 1);
const entries = [];
for (let offset = 0; offset + 46 <= directory.length;) {
  if (directory.readUInt32LE(offset) !== 0x02014b50) throw Error('Invalid ZIP directory');
  const nameLength = directory.readUInt16LE(offset + 28);
  const extraLength = directory.readUInt16LE(offset + 30);
  const commentLength = directory.readUInt16LE(offset + 32);
  const name = directory.toString('utf8', offset + 46, offset + 46 + nameLength);
  if (/\/(android_debug\.apk|android_release\.apk|version\.txt)$/.test(name)) entries.push({ name, method: directory.readUInt16LE(offset + 10), crc: directory.readUInt32LE(offset + 16), compressed: directory.readUInt32LE(offset + 20), unpacked: directory.readUInt32LE(offset + 24), local: directory.readUInt32LE(offset + 42) });
  offset += 46 + nameLength + extraLength + commentLength;
}
if (entries.filter(entry => entry.name.endsWith('.apk')).length !== 2) throw Error('Required Android templates absent');
fs.mkdirSync(path.join(root, 'templates'), { recursive: true });
for (const entry of entries) {
  const destination = path.join(root, 'templates', path.basename(entry.name));
  if (fs.existsSync(destination) && zlib.crc32(fs.readFileSync(destination)) === entry.crc) { console.log(`Verified existing ${entry.name}`); continue; }
  const header = await range(entry.local, entry.local + 29);
  if (header.readUInt32LE(0) !== 0x04034b50) throw Error('Invalid local ZIP header');
  const start = entry.local + 30 + header.readUInt16LE(26) + header.readUInt16LE(28);
  console.log(`Downloading ${entry.name} (${Math.round(entry.compressed / 1048576)} MB)`);
  const partialPath = destination + '.compressed.part';
  let received = fs.existsSync(partialPath) ? fs.statSync(partialPath).size : 0;
  if (received > entry.compressed) throw Error('Invalid partial download');
  while (received < entry.compressed) {
    const length = Math.min(4 * 1048576, entry.compressed - received);
    const chunk = await range(start + received, start + received + length - 1);
    fs.appendFileSync(partialPath, chunk);
    received += chunk.length;
    console.log(`${path.basename(entry.name)} ${Math.round(received / entry.compressed * 100)}%`);
  }
  const compressed = fs.readFileSync(partialPath);
  const unpacked = entry.method === 8 ? zlib.inflateRawSync(compressed) : compressed;
  if (unpacked.length !== entry.unpacked || zlib.crc32(unpacked) !== entry.crc) throw Error('ZIP integrity verification failed');
  fs.writeFileSync(destination, unpacked);
  console.log(`Verified ${path.basename(destination)}`);
}
