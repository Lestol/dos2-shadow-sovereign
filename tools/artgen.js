// Paid: painted art for the Nexus page (Odinblade-like: a painted scene, the title is laid over it by
// tools/nexusart.ps1). Cover variants on flux-pro 1.1 ultra ($0.06 each), section banners on flux/dev 1536x512
// (~$0.02 each, 2 variants). Files: downloads/art/<key>[_n].jpg; existing files are skipped, so a rerun never pays
// twice. Needs FAL_KEY.   node tools/artgen.js [key ...]
// Runs on load — never require() it to "check" it (that started a paid run once, 2026-10-15); use node --check.
const fs = require('fs');
const path = require('path');

const OUT = path.resolve(__dirname, '..', 'downloads', 'art');
const STYLE = ', epic dark fantasy digital painting, rich painterly brushwork, cinematic lighting, in the style of ' +
  'Divinity Original Sin 2 key art, deep black, royal violet and pale lilac palette with touches of gold, no text, no letters, no watermark';
const COVER = (p) => ({ endpoint: 'fal-ai/flux-pro/v1.1-ultra', n: 1,
  input: { prompt: p + ', the lower third darker and calm for a title' + STYLE, aspect_ratio: '16:9', num_images: 1, output_format: 'jpeg', enable_safety_checker: true } });
const BANNER = (p) => ({ endpoint: 'fal-ai/flux/dev', n: 2,
  input: { prompt: 'wide panoramic banner painting, ' + p + ', a calm darker horizontal band in the middle for a title' + STYLE,
    image_size: { width: 1536, height: 512 }, num_images: 2, num_inference_steps: 28, guidance_scale: 3.5, enable_safety_checker: true } });

const ART = {
  cover_a: COVER('a hooded sorcerer king in black obsidian armour with a jagged crown, violet light blazing in his raised hand, behind him an army of ghostly shadow warriors made of starry black smoke rising from a battlefield, dramatic low angle'),
  cover_b: COVER('a lone summoner standing among fallen enemies on a stormy beach at dusk, the shadows of the dead tearing free from the corpses as black silhouettes with glowing violet eyes and kneeling before him'),
  cover_c: COVER('close portrait of a pale shadow lord with glowing violet eyes, half of his cloak dissolving into black smoke and violet sparks, rows of shadow soldiers with spears standing behind him in the dark'),
  cover_d: COVER('a dark lord on a ruined throne on a hill, a huge army of shadow knights, archers and wolves made of black starry smoke spreading below him under a violet eclipse'),
  banner_army: BANNER('ranks of shadow soldiers made of black starry smoke marching out of a swirling violet portal across a ruined battlefield'),
  banner_shadows: BANNER('a line of different shadow creatures side by side: a sword warrior, an archer, a shield guardian, a lizard warlock, a necromancer, a tentacled void spawn, a wolf and a lance knight, all made of black starry smoke with violet eyes'),
  banner_skills: BANNER('a sorcerer casting swirling violet shadow magic that shatters a knight\'s steel armour into flying shards, a black sun eclipse in the sky'),
  banner_merchants: BANNER('a hooded shadow merchant with a glowing violet lantern beside a cart of old spellbooks, swords and shields in a dark alley of a fantasy port town at night'),
  banner_sets: BANNER('four suits of fantasy armour on stands in a dark armoury: a worn dark leather robe, crimson knight plate armour, glossy chitin insect armour, black obsidian royal armour with glowing violet runes'),
};

async function one(key) {
  const a = ART[key];
  const files = a.n === 1 ? [path.join(OUT, key + '.jpg')] : [1, 2].map((i) => path.join(OUT, `${key}_${i}.jpg`));
  if (files.every((f) => fs.existsSync(f))) return 'skip';
  const res = await fetch('https://fal.run/' + a.endpoint, {
    method: 'POST', headers: { Authorization: 'Key ' + process.env.FAL_KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify(a.input),
  });
  if (!res.ok) throw new Error(`${key}: HTTP ${res.status} ${(await res.text()).slice(0, 200)}`);
  const j = await res.json();
  fs.appendFileSync(path.join(OUT, 'requests.log'), `${new Date().toISOString()} ${key} ${a.endpoint} seed=${j.seed}\n`);
  for (let i = 0; i < files.length; i++) fs.writeFileSync(files[i], Buffer.from(await (await fetch(j.images[i].url)).arrayBuffer()));
  return 'ok';
}

(async () => {
  if (!process.env.FAL_KEY) throw new Error('FAL_KEY not set');
  fs.mkdirSync(OUT, { recursive: true });
  const keys = process.argv.length > 2 ? process.argv.slice(2) : Object.keys(ART);
  for (const k of keys) if (!ART[k]) throw new Error('unknown key ' + k);
  let made = 0, failed = 0;
  await Promise.all(keys.map(async (k) => {
    try { if ((await one(k)) === 'ok') { made++; console.log('ok', k); } } catch (e) { failed++; console.log('FAIL', e.message); }
  }));
  console.log(`done: ${made} generated, ${failed} failed`);
})();
