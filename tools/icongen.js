// Paid: generates the painted icon variants of tools/iconprompts.js with fal flux/dev (768², 2 per prompt, ~$0.03 a
// prompt) into downloads/icons/<key>_1.jpg, <key>_2.jpg. Keys whose both files exist are skipped, so a rerun never pays
// twice. Needs FAL_KEY in the environment.   node tools/icongen.js [key ...]  (no keys: everything but items)
const fs = require('fs');
const path = require('path');
const { ALL } = require('./iconprompts.js');

const OUT = path.resolve(__dirname, '..', 'downloads', 'icons');
const LOG = path.join(OUT, 'requests.log');
const PARALLEL = 4;

async function one(key) {
  const files = [1, 2].map((i) => path.join(OUT, `${key}_${i}.jpg`));
  if (files.every((f) => fs.existsSync(f))) return 'skip';
  const res = await fetch('https://fal.run/fal-ai/flux/dev', {
    method: 'POST',
    headers: { Authorization: 'Key ' + process.env.FAL_KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({ prompt: ALL[key].prompt, image_size: { width: 768, height: 768 }, num_images: 2,
      num_inference_steps: 28, guidance_scale: 3.5, enable_safety_checker: true }),
  });
  if (!res.ok) throw new Error(`${key}: HTTP ${res.status} ${(await res.text()).slice(0, 200)}`);
  const j = await res.json();
  fs.appendFileSync(LOG, `${new Date().toISOString()} ${key} seed=${j.seed} ${res.headers.get('x-fal-request-id') || ''}\n`);
  for (let i = 0; i < 2; i++) {
    const img = await fetch(j.images[i].url);
    fs.writeFileSync(files[i], Buffer.from(await img.arrayBuffer()));
  }
  return 'ok';
}

(async () => {
  if (!process.env.FAL_KEY) throw new Error('FAL_KEY not set');
  fs.mkdirSync(OUT, { recursive: true });
  // Items wait for their own 3D models (user, 2026-10-15): everything but items unless keys are given.
  // Keys are matched without case: a pasted command lost its capital letters once (2026-10-18).
  const byLower = Object.fromEntries(Object.keys(ALL).map((k) => [k.toLowerCase(), k]));
  const keys = process.argv.length > 2 ? process.argv.slice(2).map((k) => byLower[k.toLowerCase()] || k) : Object.keys(ALL).filter((k) => ALL[k].kind !== 'item');
  for (const k of keys) if (!ALL[k]) throw new Error('unknown key ' + k);
  const queue = [...keys];
  let made = 0, failed = 0;
  await Promise.all(Array.from({ length: PARALLEL }, async () => {
    while (queue.length) {
      const k = queue.shift();
      try { if ((await one(k)) === 'ok') { made++; console.log('ok', k); } }
      catch (e) { failed++; console.log('FAIL', e.message); }
    }
  }));
  console.log(`done: ${made} generated (~$${(made * 0.03).toFixed(2)}), ${failed} failed`);
})();
