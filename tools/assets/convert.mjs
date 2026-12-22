// Turns a web-compressed GLB (meshopt, quantized, KTX2) into one Godot can read.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dequantize } from '@gltf-transform/functions';
import { MeshoptDecoder } from 'meshoptimizer';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [input, output] = process.argv.slice(2);
await MeshoptDecoder.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS)
  .registerDependencies({ 'meshopt.decoder': MeshoptDecoder });
const doc = await io.read(input);
await doc.transform(dequantize());

const dir = mkdtempSync(join(tmpdir(), 'ktx-'));
let n = 0;
for (const texture of doc.getRoot().listTextures()) {
  if (texture.getMimeType() !== 'image/ktx2') continue;
  const src = join(dir, `${n}.ktx2`), dst = join(dir, `${n++}.png`);
  writeFileSync(src, texture.getImage());
  execFileSync('ktx', ['extract', '--transcode', 'rgba8', src, dst]);
  texture.setImage(readFileSync(dst)).setMimeType('image/png').setURI('');
}
for (const ext of doc.getRoot().listExtensionsUsed()) {
  if (['EXT_meshopt_compression', 'KHR_texture_basisu', 'KHR_mesh_quantization'].includes(ext.extensionName)) ext.dispose();
}
await io.write(output, doc);
console.log('converted', output, 'textures', n);
