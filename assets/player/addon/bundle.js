/* Rewind v1 browser input. Stored ZIP only; never executes or extracts archive paths. */
import {createImageResources} from './image-resources.js';
import {verifyRecording} from './metadata.js';
const limit = 128 * 1024 * 1024;
const utf8 = new TextDecoder("utf-8", {fatal: true});

async function bounded(stream) {
  const reader = stream.getReader(), chunks = [];
  let length = 0;
  try {
    for (;;) {
      const {done, value} = await reader.read();
      if (done) break;
      length += value.byteLength;
      if (length > limit) throw new Error("Recording exceeds the 128 MiB browser input limit.");
      chunks.push(value);
    }
  } catch (error) {
    await reader.cancel().catch(() => {});
    throw error;
  } finally { reader.releaseLock(); }
  const bytes = new Uint8Array(length);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength; }
  return bytes;
}

const crcTable = new Uint32Array(256);
for (let index = 0; index < 256; index++) {
  let value = index;
  for (let bit = 0; bit < 8; bit++) value = (value >>> 1) ^ (0xedb88320 & -(value & 1));
  crcTable[index] = value >>> 0;
}
function crc32(bytes) {
  let crc = -1;
  for (const value of bytes) crc = (crc >>> 8) ^ crcTable[(crc ^ value) & 255];
  return (crc ^ -1) >>> 0;
}

// Inspect complete frame headers and block boundaries BEFORE fzstd can allocate
// its history buffer. The web profile accepts dictionary-free frames, <=8 MiB
// history, <=256 concatenated frames, and <=128 MiB aggregate decoded content.
export function inspectZstandard(bytes) {
  if (bytes.length > limit) throw new Error('Zstandard input exceeds 128 MiB.');
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength), frames = [];
  let offset = 0, frameCount = 0;
  function require(count) {
    if (count < 0 || offset > bytes.length - count) throw new Error('Truncated Zstandard frame.');
  }
  while (offset < bytes.length) {
    if (++frameCount > 256) throw new Error('Too many Zstandard frames.');
    const start = offset;
    require(4);
    const magic = view.getUint32(offset, true); offset += 4;
    if ((magic & 0xfffffff0) >>> 0 === 0x184d2a50) {
      require(4); const length = view.getUint32(offset, true); offset += 4;
      require(length); offset += length;
      continue;
    }
    if (magic !== 0xfd2fb528) throw new Error('Invalid Zstandard frame magic.');
    if (frames.length >= 256) throw new Error('Too many Zstandard frames.');
    require(1);
    const descriptor = bytes[offset++], single = !!(descriptor & 32), sizeFlag = descriptor >>> 6;
    if (descriptor & 8) throw new Error('Reserved Zstandard frame flag.');
    let window = 0;
    if (!single) {
      require(1); const wd = bytes[offset++], base = 2 ** (10 + (wd >>> 3));
      window = base + base / 8 * (wd & 7);
    }
    const dictionaryBytes = [0,1,2,4][descriptor & 3];
    require(dictionaryBytes);
    for (let index = 0; index < dictionaryBytes; index++)
      if (bytes[offset + index]) throw new Error('Zstandard dictionaries are unsupported.');
    offset += dictionaryBytes;
    const sizeBytes = sizeFlag ? 2 ** sizeFlag : single ? 1 : 0;
    require(sizeBytes);
    let declared = sizeBytes ? 0n : null;
    for (let index = 0; index < sizeBytes; index++) declared |= BigInt(bytes[offset + index]) << BigInt(8 * index);
    if (sizeBytes === 2) declared += 256n;
    offset += sizeBytes;
    if (declared !== null && declared > BigInt(limit)) throw new Error('Zstandard output exceeds 128 MiB.');
    if (single) window = Number(declared);
    if (window > 8 * 1024 * 1024) throw new Error('Zstandard history exceeds the 8 MiB browser limit.');
    let last = false;
    while (!last) {
      require(3);
      const block = bytes[offset] | bytes[offset+1] << 8 | bytes[offset+2] << 16;
      offset += 3; last = !!(block & 1);
      const type = (block >>> 1) & 3, length = block >>> 3;
      if (type === 3 || length > Math.min(131072, window)) throw new Error('Invalid Zstandard block size/type.');
      const packed = type === 1 ? 1 : length;
      require(packed); offset += packed;
    }
    if (descriptor & 4) { require(4); offset += 4; }
    frames.push({start, end:offset, declared:declared === null ? null : Number(declared)});
  }
  if (!frames.length) throw new Error('Zstandard input has no data frame.');
  return frames;
}

export async function decodeZstandard(bytes, signal, maxDecodedBytes = limit) {
  if (!Number.isInteger(maxDecodedBytes) || maxDecodedBytes < 1 || maxDecodedBytes > limit) throw new Error('Invalid decoded-byte budget.');
  const frames = inspectZstandard(bytes);
  const {Decompress} = await import('./vendor/fzstd-0.1.1.js');
  let output = new Uint8Array(Math.min(maxDecodedBytes, Math.max(65536, frames[0].declared ?? 1048576))), length = 0;
  for (const frame of frames) {
    signal?.throwIfAborted();
    const initial = length;
    const decoder = new Decompress(chunk => {
      if (chunk.length > maxDecodedBytes - length) throw new Error('Zstandard output exceeds the decoded-byte budget.');
      if (length + chunk.length > output.length) {
        const grown = new Uint8Array(Math.min(maxDecodedBytes, Math.max(length + chunk.length, output.length * 2)));
        grown.set(output.subarray(0, length)); output = grown;
      }
      output.set(chunk, length); length += chunk.length;
    });
    for (let offset = frame.start; offset < frame.end; offset += 65536) {
      signal?.throwIfAborted();
      const end = Math.min(offset + 65536, frame.end);
      decoder.push(bytes.subarray(offset, end), end === frame.end);
      if ((offset - frame.start) % 1048576 === 0) await new Promise(resolve => setTimeout(resolve, 0));
    }
    if (frame.declared !== null && frame.declared !== length - initial) throw new Error('Zstandard content size mismatch.');
  }
  return output.subarray(0, length);
}

export function parseBundle(bytes, {imageCache} = {}) {
  if (bytes.length > limit) throw new Error("Recording exceeds the 128 MiB browser input limit.");
  if (bytes.length < 16 || utf8.decode(bytes.subarray(0, 8)) !== "REWIND1\n") throw new Error("Unsupported Rewind recording version.");
  const rawLength = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength).getBigInt64(8, true);
  if (rawLength <= 0n || rawLength > BigInt(bytes.length - 16)) throw new Error("Invalid Rewind raw recording length.");
  const start = 16 + Number(rawLength), zip = bytes.subarray(start);
  const raw = bytes.subarray(16, start), newline = raw.indexOf(10);
  if (newline < 0 || newline > 1048576) throw new Error('Invalid embedded asciicast header.');
  const header = JSON.parse(utf8.decode(raw.subarray(0, newline)));
  if (![2,3].includes(header.version)) throw new Error('Unsupported embedded asciicast version.');
  const view = new DataView(zip.buffer, zip.byteOffset, zip.byteLength);
  function range(offset, length) {
    if (!Number.isSafeInteger(offset) || offset < 0 || length < 0 || offset > zip.length - length) throw new Error("Truncated Rewind asset archive.");
  }
  function u16(offset) { range(offset, 2); return view.getUint16(offset, true); }
  function u32(offset) { range(offset, 4); return view.getUint32(offset, true); }
  let end = zip.length - 22;
  const minimum = Math.max(0, end - 65535);
  while (end >= minimum && (u32(end) !== 0x06054b50 || end + 22 + u16(end + 20) !== zip.length)) end--;
  if (end < minimum) throw new Error("Rewind asset archive has no valid directory.");
  const count = u16(end + 10), directory = u32(end + 16), size = u32(end + 12);
  if (u16(end + 4) || u16(end + 6) || u16(end + 8) !== count || count > 4096 || directory + size !== end) throw new Error("Unsupported Rewind asset directory.");
  const entries = new Map(), spans = [];
  let cursor = directory;
  for (let index = 0; index < count; index++) {
    range(cursor, 46);
    if (u32(cursor) !== 0x02014b50) throw new Error("Invalid Rewind asset directory entry.");
    const flags = u16(cursor + 8), method = u16(cursor + 10), crc = u32(cursor + 16);
    const packed = u32(cursor + 20), length = u32(cursor + 24), names = u16(cursor + 28);
    const extra = u16(cursor + 30), comment = u16(cursor + 32), local = u32(cursor + 42);
    range(cursor + 46, names + extra + comment);
    const nameBytes = zip.subarray(cursor + 46, cursor + 46 + names), name = utf8.decode(nameBytes);
    if (flags & ~0x808 || method !== 0 || packed !== length || u16(cursor + 34) || entries.has(name) ||
        !/^(rewind\.json|timeline\.json|presentation\.cast|assets\/[a-f0-9]{64}\.png)$/.test(name)) throw new Error("Unsupported or duplicate Rewind asset: " + name);
    range(local, 30);
    if (local >= directory || u32(local) !== 0x04034b50 || u16(local + 6) !== flags || u16(local + 8) !== method) throw new Error("Invalid Rewind local asset header.");
    const localName = u16(local + 26), localExtra = u16(local + 28), dataOffset = local + 30 + localName + localExtra;
    range(local + 30, localName + localExtra);
    if (utf8.decode(zip.subarray(local + 30, local + 30 + localName)) !== name || dataOffset + length > directory) throw new Error("Invalid Rewind asset bounds.");
    const data = zip.subarray(dataOffset, dataOffset + length);
    if (crc32(data) !== crc) throw new Error("Corrupt Rewind asset: " + name);
    spans.push([local, dataOffset + length]);
    entries.set(name, data);
    cursor += 46 + names + extra + comment;
  }
  if (cursor !== end) throw new Error("Invalid Rewind directory length.");
  spans.sort((a, b) => a[0] - b[0]);
  for (let index = 1; index < spans.length; index++) if (spans[index][0] < spans[index - 1][1]) throw new Error("Overlapping Rewind assets.");
  function json(name) {
    if (!entries.has(name)) throw new Error("Missing Rewind asset: " + name);
    return JSON.parse(utf8.decode(entries.get(name)));
  }
  const manifest = json("rewind.json");
  if (manifest.format !== "rewind" || manifest.version !== 1 || manifest.timeline !== "timeline.json" || manifest.raw !== "embedded-asciicast") throw new Error("Unsupported Rewind manifest.");
  const recording = json("timeline.json"), urls = [], assetUrls = new Set();
  let imageResources;
  if (recording.format !== 'rewind-enhanced' || recording.version !== 2 || !Array.isArray(recording.frames) || !recording.frames.length)
    throw new Error('Unsupported bundled timeline.');
  function dispose() { imageResources?.dispose(); for (const url of urls) URL.revokeObjectURL(url); urls.length = 0; assetUrls.clear(); }
  try {
    for (const asset of Object.values(recording.assets ?? {})) {
      if (!entries.has(asset.url) || !asset.url.startsWith("assets/")) throw new Error("Missing or external Rewind image asset.");
      const png = entries.get(asset.url);
      if (png.length < 24 || ![137,80,78,71,13,10,26,10].every((value,index) => png[index] === value)) throw new Error('Invalid bundled PNG header.');
      const header = new DataView(png.buffer, png.byteOffset, png.byteLength);
      const width = header.getUint32(16), height = header.getUint32(20);
      if (!width || !height || width > 32768 || height > 32768 || width * height > 33554432 || width !== asset.width || height !== asset.height) throw new Error('Invalid or oversized bundled PNG geometry.');
    }
    if (imageCache !== undefined) imageResources = createImageResources(recording.assets ?? {}, entries, imageCache);
    else {
      const shared = new Map();
      for (const asset of Object.values(recording.assets ?? {})) {
        const name = asset.url;
        if (!shared.has(name)) {
          const url = URL.createObjectURL(new Blob([entries.get(name)], {type: "image/png"}));
          urls.push(url); assetUrls.add(url); shared.set(name, url);
        }
        asset.url = shared.get(name);
      }
    }
    const rawUrl = URL.createObjectURL(new Blob([bytes.subarray(16, start)], {type: "application/x-asciicast"}));
    urls.push(rawUrl);
    let presentationUrl;
    if (recording.presentationCast !== undefined) {
      if (recording.presentationCast !== 'presentation.cast' || !entries.has('presentation.cast')) throw new Error('Missing or invalid presentation cast.');
      presentationUrl = URL.createObjectURL(new Blob([entries.get('presentation.cast')], {type:'application/x-asciicast'}));
      urls.push(presentationUrl);
    }
    return {recording, rawUrl, presentationUrl, assetUrls:imageResources?.assetUrls ?? assetUrls, imageResources, dispose};
  } catch (error) { dispose(); throw error; }
}

export async function loadBundle(source, {signal, maxDecodedBytes = limit, imageCache,expectedSha256} = {}) {
  const response = await fetch(source, {signal,cache:'no-cache'});
  if (!response.ok) throw new Error("Could not load recording: HTTP " + response.status);
  let bytes = await bounded(response.body);
  await verifyRecording(bytes,expectedSha256);
  if (bytes.length >= 4) {
    const magic = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength).getUint32(0, true);
    if (magic === 0xfd2fb528 || (magic & 0xfffffff0) >>> 0 === 0x184d2a50) bytes = await decodeZstandard(bytes, signal, maxDecodedBytes);
  }
  signal?.throwIfAborted();
  return parseBundle(bytes, {imageCache});
}
