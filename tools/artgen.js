// Paid: painted art for the Nexus page (Odinblade-like: a painted scene, the title is laid over it by
// tools/nexusart.ps1). Cover variants on flux-pro 1.1 ultra ($0.06 each), section banners on flux/dev 1536x512
// (~$0.02 each, 2 variants). Files: downloads/art/<key>[_n].jpg; existing files are skipped, so a rerun never pays
// twice. Needs FAL_KEY.   node tools/artgen.js [key ...]
// Runs on load – never require() it to "check" it (that started a paid run once, 2026-10-15); use node --check.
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
// Repaint a flaw (bad hands) inside a crop made by tools/artfix.ps1 prep; artfix.ps1 paste puts it back. ~$0.03 per
// 768² crop on flux-pro fill. Output: downloads/art/fix/<key>_1.jpg, _2.jpg.
const FIX = path.join(OUT, 'fix');
const dataUri = (f) => 'data:image/png;base64,' + fs.readFileSync(path.join(FIX, f)).toString('base64');
const FILL = (key, p) => ({ endpoint: 'fal-ai/flux-pro/v1/fill', n: 2, dir: FIX, calls: 2,
  input: () => ({ image_url: dataUri(key + '_crop.png'), mask_url: dataUri(key + '_mask.png'),
    prompt: p + ', dark fantasy digital painting, painterly, matching the surrounding image', num_images: 1, output_format: 'jpeg', safety_tolerance: '2' }) });

const ART = {
  hand_cover: FILL('hand_cover', 'an armored black spiked gauntlet, open hand with the palm facing up, exactly five fingers: four fingers and one thumb, anatomically correct, cradling a small crackling violet lightning orb above the palm'),
  hand_merchant: FILL('hand_merchant', 'a hand in a dark purple sleeve holding a glowing violet lantern by its top ring, fingers wrapped around the ring, anatomically correct hand'),
  lineup: { endpoint: 'fal-ai/flux-pro/v1.1-ultra', n: 2,
    input: { prompt: 'eight different shadow warriors standing side by side in a row on a dark hill, full bodies fully inside the frame with space on both sides: a human swordsman, an elf archer holding a bow, a stout dwarf behind a tower shield, a lizard warlock in robes, a skeleton necromancer with a staff, a tentacled void creature, a large wolf standing on four legs, a knight holding a lance; all made of black starry smoke with glowing violet eyes; their hands are hidden in sleeves or gripping weapons, no raised hands, no open palms' + STYLE,
      aspect_ratio: '21:9', num_images: 2, output_format: 'jpeg', enable_safety_checker: true } },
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
  const dir = a.dir || OUT;
  const files = a.n === 1 ? [path.join(dir, key + '.jpg')] : [1, 2].map((i) => path.join(dir, `${key}_${i}.jpg`));
  if (files.every((f) => fs.existsSync(f))) return 'skip';
  // Endpoints that return one image per call (fill) are called once per missing file.
  const calls = a.calls ? files.map((f, i) => [i]).filter(([i]) => !fs.existsSync(files[i])) : [files.map((f, i) => i)];
  for (const idx of calls) {
    const input = typeof a.input === 'function' ? a.input() : a.input;
    const res = await fetch('https://fal.run/' + a.endpoint, {
      method: 'POST', headers: { Authorization: 'Key ' + process.env.FAL_KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify(input),
    });
    if (!res.ok) throw new Error(`${key}: HTTP ${res.status} ${(await res.text()).slice(0, 200)}`);
    const j = await res.json();
    fs.appendFileSync(path.join(OUT, 'requests.log'), `${new Date().toISOString()} ${key} ${a.endpoint} seed=${j.seed}\n`);
    for (let k = 0; k < idx.length; k++) fs.writeFileSync(files[idx[k]], Buffer.from(await (await fetch(j.images[k].url)).arrayBuffer()));
  }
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
