// Exports Mochi's meshes from the web app's own three.js code into Mochi/Resources/mochi.bin,
// so the iOS app draws exactly the same geometry, baked shading and morph targets.
//
// Run: node tools/export-mochi.mjs [path/to/OA-Tutor]
// The OA-Tutor repo is only read. esbuild and three come from its node_modules.
import { execFileSync } from 'node:child_process';
import { existsSync, mkdtempSync, readdirSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const tutor = resolve(process.argv[2] ?? join(here, '../../OA-Tutor'));
const pnpm = join(tutor, 'node_modules/.pnpm');
const esbuildDir = readdirSync(pnpm).filter((d) => d.startsWith('@esbuild+darwin-')).sort().pop();
const esbuild = join(pnpm, esbuildDir, 'node_modules/@esbuild', esbuildDir.replace('@esbuild+', '').split('@')[0], 'bin/esbuild');
if (!existsSync(esbuild)) throw new Error('esbuild not found in ' + pnpm);

const work = mkdtempSync(join(tmpdir(), 'mochi-export-'));
const entry = join(work, 'entry.ts');
writeFileSync(entry, `export { buildSpark, SPEC, STEM_Y, BODY_TOP, COLORS } from ${JSON.stringify(join(tutor, 'src/components/teacher/sparkParts.ts'))};\n`);
const out = join(work, 'bundle.mjs');
execFileSync(esbuild, [entry, '--bundle', '--format=esm', '--platform=node', `--outfile=${out}`, '--log-level=warning']);
const { buildSpark, SPEC } = await import(pathToFileURL(out).href);

const parts = buildSpark();
const chunks = [];
let offset = 0;
const push = (typed) => {
  const buf = Buffer.from(typed.buffer, typed.byteOffset, typed.byteLength);
  const at = offset;
  chunks.push(buf);
  offset += buf.byteLength;
  const pad = (4 - (offset % 4)) % 4;
  if (pad) { chunks.push(Buffer.alloc(pad)); offset += pad; }
  return at;
};
const f32 = (attr) => push(new Float32Array(attr.array));

function geometry(g) {
  const pos = g.getAttribute('position');
  const nor = g.getAttribute('normal');
  const col = g.getAttribute('color');
  const idx = g.getIndex();
  const index = idx ? new Uint32Array(idx.array) : Uint32Array.from({ length: pos.count }, (_, i) => i);
  return {
    vertexCount: pos.count,
    indexCount: index.length,
    position: f32(pos),
    normal: f32(nor),
    color: col ? f32(col) : null,
    index: push(index),
    morphs: (g.morphAttributes.position ?? []).map((p, i) => ({ position: f32(p), normal: f32(g.morphAttributes.normal[i]) })),
  };
}

const nodes = [];
parts.root.traverse((o) => {
  if (!o.name && o !== parts.flair) return;
  const name = o === parts.flair ? 'Flair' : o.name;
  nodes.push({
    name,
    parent: o.parent && o !== parts.root ? (o.parent === parts.flair ? 'Flair' : o.parent.name) : null,
    position: o.position.toArray(),
    quaternion: o.quaternion.toArray(),
    scale: o.scale.toArray(),
    visible: o.visible,
    geometry: o.isMesh ? geometry(o.geometry) : null,
  });
});
const heart = geometry(parts.heart);

const header = Buffer.from(JSON.stringify({ version: 1, spec: SPEC, nodes, heart }));
const headerLen = Buffer.alloc(4);
headerLen.writeUInt32LE(header.byteLength);
const pad = Buffer.alloc((4 - ((4 + header.byteLength) % 4)) % 4, 0x20);
const file = Buffer.concat([headerLen, header, pad, ...chunks]);
const dest = join(here, '../Mochi/Resources/mochi.bin');
writeFileSync(dest, file);
console.log(`wrote ${dest}: ${nodes.length} nodes, ${(file.byteLength / 1024).toFixed(0)} KB`);
