// Prepares a generated weapon model (GLB from fal/Trellis) for DOS2 and converts it to GR2 with LSLib.
//   node tools/meshforge.js <in.glb> <name> <outDir> [--grip y] [--axis +Y|-Y|+Z|-Z|+X|-X] [--length metres]
// - moves the grip point (along the model's Y) to the origin, points the blade along --axis, scales to --length;
// - computes smooth normals (Trellis gives none);
// - writes <outDir>/<name>.glb (mesh "<name>", skinned to one bone "Dummy_<name>" like vanilla weapons) and
//   <outDir>/<name>.GR2, and <outDir>/<name>_basecolor.png (the model's texture).
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const DIVINE = path.resolve(__dirname, 'lslib', 'Packed', 'Tools', 'Divine.exe');
const args = process.argv.slice(2);
const [inFile, name, outDir] = args;
const opt = (k, d) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : d; };
const GRIP = +opt('--grip', '0.33');      // model Y of the middle of the grip
const AXIS = opt('--axis', '+Y');         // where the blade points in the game model
const LENGTH = +opt('--length', '0');     // total length after scaling (0 = keep)
const SKIN = args.includes('--skin');

function readGlb(file) {
  const b = fs.readFileSync(file);
  const jl = b.readUInt32LE(12);
  const json = JSON.parse(b.slice(20, 20 + jl).toString());
  const binStart = 20 + jl + 8;
  return { json, bin: b.slice(binStart, binStart + b.readUInt32LE(20 + jl)) };
}

const { json, bin } = readGlb(inFile);
const prim = json.meshes[0].primitives[0];
const acc = (i) => json.accessors[i];
const view = (a) => { const bv = json.bufferViews[a.bufferView]; return (bv.byteOffset || 0) + (a.byteOffset || 0); };
const pa = acc(prim.attributes.POSITION), ua = acc(prim.attributes.TEXCOORD_0), ia = acc(prim.indices);
const n = pa.count;
let pos = new Float32Array(n * 3);
for (let i = 0; i < n * 3; i++) pos[i] = bin.readFloatLE(view(pa) + i * 4);
const uv = new Float32Array(n * 2);
for (let i = 0; i < n * 2; i++) uv[i] = bin.readFloatLE(view(ua) + i * 4);
const icount = ia.count;
const idx = new Uint32Array(icount);
const isize = ia.componentType === 5125 ? 4 : 2;
for (let i = 0; i < icount; i++) idx[i] = isize === 4 ? bin.readUInt32LE(view(ia) + i * 4) : bin.readUInt16LE(view(ia) + i * 2);

// Grip to the origin; the source blade points to -Y (tip at -0.5, pommel at +0.5).
let minY = Infinity, maxY = -Infinity;
for (let i = 0; i < n; i++) { minY = Math.min(minY, pos[i * 3 + 1]); maxY = Math.max(maxY, pos[i * 3 + 1]); }
const scale = LENGTH > 0 ? LENGTH / (maxY - minY) : 1;
// Map source (x, y, z) with the blade along -Y to the requested axis.
const map = {
  '+Y': (x, y, z) => [x, -y, -z], '-Y': (x, y, z) => [x, y, z],
  '+Z': (x, y, z) => [x, z, -y], '-Z': (x, y, z) => [x, -z, y],
  '+X': (x, y, z) => [-y, x, z], '-X': (x, y, z) => [y, -x, z],
}[AXIS];
for (let i = 0; i < n; i++) {
  const p = map(pos[i * 3] * scale, (pos[i * 3 + 1] - GRIP) * scale, pos[i * 3 + 2] * scale);
  pos[i * 3] = p[0]; pos[i * 3 + 1] = p[1]; pos[i * 3 + 2] = p[2];
}
// Mirroring maps flip the winding; keep faces outward.
const det = (() => { const a = map(1, 0, 0), b = map(0, 1, 0), c = map(0, 0, 1);
  return a[0] * (b[1] * c[2] - b[2] * c[1]) - a[1] * (b[0] * c[2] - b[2] * c[0]) + a[2] * (b[0] * c[1] - b[1] * c[0]); })();
if (det < 0) for (let t = 0; t < icount; t += 3) { const k = idx[t + 1]; idx[t + 1] = idx[t + 2]; idx[t + 2] = k; }

// Smooth normals.
const nor = new Float32Array(n * 3);
for (let t = 0; t < icount; t += 3) {
  const [a, b, c] = [idx[t], idx[t + 1], idx[t + 2]];
  const ux = pos[b * 3] - pos[a * 3], uy = pos[b * 3 + 1] - pos[a * 3 + 1], uz = pos[b * 3 + 2] - pos[a * 3 + 2];
  const vx = pos[c * 3] - pos[a * 3], vy = pos[c * 3 + 1] - pos[a * 3 + 1], vz = pos[c * 3 + 2] - pos[a * 3 + 2];
  const nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
  for (const v of [a, b, c]) { nor[v * 3] += nx; nor[v * 3 + 1] += ny; nor[v * 3 + 2] += nz; }
}
for (let i = 0; i < n; i++) {
  const l = Math.hypot(nor[i * 3], nor[i * 3 + 1], nor[i * 3 + 2]) || 1;
  nor[i * 3] /= l; nor[i * 3 + 1] /= l; nor[i * 3 + 2] /= l;
}

// Texture out as PNG.
fs.mkdirSync(outDir, { recursive: true });
const img = json.images[0];
const ibv = json.bufferViews[img.bufferView];
fs.writeFileSync(path.join(outDir, name + '_basecolor.png'), bin.slice(ibv.byteOffset || 0, (ibv.byteOffset || 0) + ibv.byteLength));

// New GLB: positions, normals, uv, joints/weights (all on joint 0), indices; skin with one joint "Dummy_<name>".
const parts = [];
let off = 0;
const views = [], accessors = [];
const push = (buf, target) => {
  const pad = (4 - (buf.length % 4)) % 4;
  views.push({ buffer: 0, byteOffset: off, byteLength: buf.length, ...(target ? { target } : {}) });
  parts.push(buf, Buffer.alloc(pad)); off += buf.length + pad;
  return views.length - 1;
};
const f32 = (arr) => Buffer.from(new Float32Array(arr).buffer);
const mm = (arr, k) => { const mn = Array(k).fill(Infinity), mx = Array(k).fill(-Infinity);
  for (let i = 0; i < arr.length; i++) { mn[i % k] = Math.min(mn[i % k], arr[i]); mx[i % k] = Math.max(mx[i % k], arr[i]); } return [mn, mx]; };
const [pmin, pmax] = mm(pos, 3);
accessors.push({ bufferView: push(f32(pos), 34962), componentType: 5126, count: n, type: 'VEC3', min: pmin, max: pmax });
accessors.push({ bufferView: push(f32(nor), 34962), componentType: 5126, count: n, type: 'VEC3' });
accessors.push({ bufferView: push(f32(uv), 34962), componentType: 5126, count: n, type: 'VEC2' });
accessors.push({ bufferView: push(Buffer.alloc(n * 4), 34962), componentType: 5121, count: n, type: 'VEC4' });  // joints 0
const w = new Float32Array(n * 4); for (let i = 0; i < n; i++) w[i * 4] = 1;
accessors.push({ bufferView: push(Buffer.from(w.buffer), 34962), componentType: 5126, count: n, type: 'VEC4' });
accessors.push({ bufferView: push(Buffer.from(idx.buffer), 34963), componentType: 5125, count: icount, type: 'SCALAR' });
accessors.push({ bufferView: push(f32([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])), componentType: 5126, count: 1, type: 'MAT4' });
const binOut = Buffer.concat(parts);
const gltf = {
  asset: { version: '2.0', generator: 'ShadowSovereign meshforge' },
  scene: 0, scenes: [{ nodes: SKIN ? [0, 1] : [0] }],
  nodes: SKIN ? [{ name: 'Dummy_' + name, translation: [0, 0, 0], rotation: [0, 0, 0, 1], scale: [1, 1, 1], extras: {} }, { name, mesh: 0, skin: 0 }] : [{ name: 'Dummy_' + name, children: [1] }, { name, mesh: 0 }],
  ...(SKIN ? { skins: [{ joints: [0], inverseBindMatrices: 6, skeleton: 0 }] } : {}),
  meshes: [{ name, primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2, JOINTS_0: 3, WEIGHTS_0: 4 }, indices: 5 }] }],
  buffers: [{ byteLength: binOut.length }], bufferViews: views, accessors,
};
let js = Buffer.from(JSON.stringify(gltf)); js = Buffer.concat([js, Buffer.alloc((4 - (js.length % 4)) % 4, 0x20)]);
const header = Buffer.alloc(12); header.writeUInt32LE(0x46546c67, 0); header.writeUInt32LE(2, 4);
header.writeUInt32LE(12 + 8 + js.length + 8 + binOut.length, 8);
const ch = (len, type) => { const c = Buffer.alloc(8); c.writeUInt32LE(len, 0); c.writeUInt32LE(type, 4); return c; };
const glbOut = path.join(outDir, name + '.glb');
fs.writeFileSync(glbOut, Buffer.concat([header, ch(js.length, 0x4e4f534a), js, ch(binOut.length, 0x004e4942), binOut]));
const gr2 = path.join(outDir, name + '.GR2');
try {
  const out = execFileSync(DIVINE, ['-g', 'dos2de', '-a', 'convert-model', '-s', path.resolve(glbOut), '-d', path.resolve(gr2)], { stdio: 'pipe' }).toString();
  console.log(out.split('\n').filter((l) => /error|fatal|warn/i.test(l)).join('\n') || 'gr2 ok');
} catch (e) { console.log('convert failed:', (e.stdout || '').toString().split('\n').slice(0, 5).join('\n')); }
console.log(`${name}: ${n} verts, ${icount / 3} tris, scale ${scale.toFixed(3)}, blade ${AXIS}, bounds`, pmin.map((v) => +v.toFixed(3)), pmax.map((v) => +v.toFixed(3)));

// glTF import in this LSLib needs its own metadata extension; COLLADA (the community route) works without it.
// Rigid mesh, no skin: LSLib generates the dummy skeleton itself.
{
  const fl = (a) => Array.from(a, (v) => +v.toFixed(6)).join(' ');
  const p = [];
  for (let t = 0; t < icount; t++) p.push(idx[t], idx[t], idx[t]);
  const dae = `<?xml version="1.0" encoding="utf-8"?>
<COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1">
  <asset><unit name="meter" meter="1"/><up_axis>Y_UP</up_axis></asset>
  <library_geometries>
    <geometry id="${name}-mesh" name="${name}">
      <mesh>
        <source id="${name}-pos"><float_array id="${name}-pos-a" count="${n * 3}">${fl(pos)}</float_array>
          <technique_common><accessor source="#${name}-pos-a" count="${n}" stride="3"><param name="X" type="float"/><param name="Y" type="float"/><param name="Z" type="float"/></accessor></technique_common></source>
        <source id="${name}-nor"><float_array id="${name}-nor-a" count="${n * 3}">${fl(nor)}</float_array>
          <technique_common><accessor source="#${name}-nor-a" count="${n}" stride="3"><param name="X" type="float"/><param name="Y" type="float"/><param name="Z" type="float"/></accessor></technique_common></source>
        <source id="${name}-uv"><float_array id="${name}-uv-a" count="${n * 2}">${fl(Array.from(uv, (v, i) => (i % 2 ? 1 - v : v)))}</float_array>
          <technique_common><accessor source="#${name}-uv-a" count="${n}" stride="2"><param name="S" type="float"/><param name="T" type="float"/></accessor></technique_common></source>
        <vertices id="${name}-vtx"><input semantic="POSITION" source="#${name}-pos"/></vertices>
        <triangles count="${icount / 3}">
          <input semantic="VERTEX" source="#${name}-vtx" offset="0"/>
          <input semantic="NORMAL" source="#${name}-nor" offset="1"/>
          <input semantic="TEXCOORD" source="#${name}-uv" offset="2" set="0"/>
          <p>${p.join(' ')}</p>
        </triangles>
      </mesh>
    </geometry>
  </library_geometries>
  <library_controllers>
    <controller id="${name}-skin" name="${name}">
      <skin source="#${name}-mesh">
        <bind_shape_matrix>1 0 0 0 0 1 0 0 0 0 1 0 0 0 0 1</bind_shape_matrix>
        <source id="${name}-joints"><Name_array id="${name}-joints-a" count="1">Dummy_${name}</Name_array><technique_common><accessor source="#${name}-joints-a" count="1" stride="1"><param name="JOINT" type="name"/></accessor></technique_common></source>
        <source id="${name}-ibm"><float_array id="${name}-ibm-a" count="16">1 0 0 0 0 1 0 0 0 0 1 0 0 0 0 1</float_array><technique_common><accessor source="#${name}-ibm-a" count="1" stride="16"><param name="TRANSFORM" type="float4x4"/></accessor></technique_common></source>
        <source id="${name}-w"><float_array id="${name}-w-a" count="1">1</float_array><technique_common><accessor source="#${name}-w-a" count="1" stride="1"><param name="WEIGHT" type="float"/></accessor></technique_common></source>
        <joints><input semantic="JOINT" source="#${name}-joints"/><input semantic="INV_BIND_MATRIX" source="#${name}-ibm"/></joints>
        <vertex_weights count="${n}"><input semantic="JOINT" source="#${name}-joints" offset="0"/><input semantic="WEIGHT" source="#${name}-w" offset="1"/><vcount>${Array(n).fill(1).join(" ")}</vcount><v>${Array(n).fill("0 0").join(" ")}</v></vertex_weights>
      </skin>
    </controller>
  </library_controllers>
  <library_visual_scenes>
    <visual_scene id="Scene" name="Scene">
      <node id="Dummy_${name}" name="Dummy_${name}" sid="Dummy_${name}" type="JOINT"/>
      <node id="${name}" name="${name}" type="NODE"><instance_controller url="#${name}-skin"><skeleton>#Dummy_${name}</skeleton></instance_controller></node>
    </visual_scene>
  </library_visual_scenes>
  <scene><instance_visual_scene url="#Scene"/></scene>
</COLLADA>
`;
  const daeFile = path.join(outDir, name + '.dae');
  fs.writeFileSync(daeFile, dae);
  try {
    // DOS2 has no QTangent vertex format (BG3 only): plain normals + tangents, or the mesh is invisible in game.
    const out = execFileSync(DIVINE, ['-g', 'dos2de', '-a', 'convert-model', '-s', path.resolve(daeFile), '-d', path.resolve(gr2), '-e', 'disable-qtangents'], { stdio: 'pipe' }).toString();
    console.log('dae -> gr2:', out.split('\n').filter((l) => /error|fatal|warn|dummy/i.test(l)).join(' | ') || 'ok');
  } catch (e) { console.log('dae convert failed:', (e.stdout || '').toString().split('\n').slice(0, 4).join('\n')); }
}
