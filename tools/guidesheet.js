// Player guide for the web pages: the four guide books of the mod (src/Lore/guide.js GUIDES, ru/en) cut into sections,
// plus "First steps" (the facts of the Nexus description, nexus/description_media.bbcode) and links to the other pages.
// node tools/guidesheet.js [out.json|out.html]   (default: stdout; .html = page from tools/guidesheet.html).
const fs = require('fs');
const path = require('path');
const { GUIDES } = require('../src/Lore/guide.js');

// which page of the site goes with each book
const SEE = {
  guide_army: [['bestiary.html', 'Bestiary: kinds of shadows and ranks', 'Бестиарий: виды теней и ранги']],
  guide_orders: [['bestiary.html', 'Bestiary: what each kind does in battle', 'Бестиарий: что делает в бою каждый вид']],
  guide_skills: [['skills.html', 'All skills: costs, cooldowns, book levels', 'Все навыки: стоимость, перезарядка, уровни книг']],
  guide_gear: [['items.html', 'Items and sets: every piece and bonus', 'Предметы и комплекты: каждая вещь и бонус']],
};
// "First steps": the five steps of the Nexus description (nexus/description_media.bbcode, "Getting started")
const FIRST = [
  ['Новая игра → в разделе «Класс» выберите шаблон «Повелитель Теней». Вы начинаете с «Пленения тени», «Теневого войска» и «Сокрушающей длани». Добавили мод в начатую игру? Купите «Пленение тени» у теневого торговца.',
    'New game → in the Class section pick the Shadow Sovereign preset. You start with Bind Shadow, Shadow Army and Crushing Hand. Added the mod to a game in progress? Buy Bind Shadow from a Shadow Merchant.'],
  ['Выиграйте бой и бросьте «Пленение тени» на труп – его тень навсегда встаёт в ваше войско.',
    'Win a fight, then cast Bind Shadow on a corpse – its shadow joins your army for good.'],
  ['«Теневое войско» зовёт тени на поле. Сколько их придёт, зависит от Призывания.',
    'Cast Shadow Army to call your shadows to the field. How many come depends on your Summoning.'],
  ['Откройте «Смотр войска» (бесплатно, вне боя): сколько теней зовёт «Теневое войско», любимцы в авангард, выбор Устава.',
    'Open Muster the Army (free, out of combat): set how many shadows Shadow Army calls, put favourites in the vanguard, pick the Code.'],
  ['Прочтите 4 книги-наставления в инвентаре – каждый Повелитель получает их один раз. Новые книги и снаряжение ждут у теневых торговцев в хабах актов.',
    'Read the 4 guide books in your inventory – every Sovereign gets them once. More books and gear wait at the Shadow Merchants in the act hubs.'],
];

const errs = [];
// a book text -> { intro, sections: [{ title, note, paras: [html], list: [html] }] }; only <b>/<i> stay as tags
const clean = (s) => s.replace(/<(?!\/?[bi]>)[^>]*>/g, '').trim();
const sentences = (s) => s.split(/(?<=[.!?…])\s+(?=[«“"A-ZА-ЯЁ0-9])/).map((x) => x.trim()).filter(Boolean);
function cut(id, text, l) {
  const parts = text.split('<br><br>');
  const intro = clean(parts.shift().replace(/<\/?i>/g, ''));
  const sections = parts.map((p, i) => {
    const m = p.match(/^<b>([^<]+)<\/b>([^<]*)<br>([\s\S]+)$/);
    if (!m) { errs.push(`${id}/${l}: section ${i + 1} is not "<b>HEADER</b><br>text": ${p.slice(0, 60)}`); return null; }
    const body = clean(m[3]);
    const sec = { title: m[1].trim(), note: m[2].trim(), paras: [], list: [] };
    const bonus = body.split(/\s(?=[235]\s?(?:–|:)\s)/);  // set bonuses: "2 – ... 3 – ... 5 – ..." / "2: ... 3: ..."
    if (/^[235]\s?(?:–|:)\s/.test(body) && bonus.length >= 3) sec.list = bonus.map((b) => b.replace(/^(\d)\s?(?:–|:)\s/, '<b>$1</b> – '));
    else {
      const s = sentences(body);
      if (s.length >= 4 && /^[«“]/.test(s[0])) sec.list = s;  // a list of commands: every sentence names one
      else if (s.length >= 4) { sec.paras = [s[0]]; sec.list = s.slice(1); } else sec.paras = [body];
    }
    return sec;
  }).filter(Boolean);
  return { intro, sections };
}
const books = GUIDES.map((g) => {
  const ru = cut(g.id, g.text[0], 'ru'), en = cut(g.id, g.text[1], 'en');
  if (ru.sections.length !== en.sections.length) errs.push(`${g.id}: ${ru.sections.length} ru sections, ${en.sections.length} en`);
  if (!SEE[g.id]) errs.push(`${g.id}: no link in SEE`);
  return { id: g.id, title: { ru: g.title[0], en: g.title[1] }, ru, en,
    see: (SEE[g.id] || []).map(([href, en2, ru2]) => ({ href, en: en2, ru: ru2 })) };
});
const out = { first: FIRST.map(([ru, en]) => ({ ru, en })), books };

// checks: 4 books, sections in both languages, no em dash, no tags but <b>/<i>, no he/his/him about the Sovereign
const EM_DASH = String.fromCharCode(0x2014);
if (books.length !== 4) errs.push(`${books.length} books, expected 4`);
if (out.first.length !== 5) errs.push(`${out.first.length} first steps, expected 5`);
const texts = [];
for (const f of out.first) texts.push(['first', f.ru, f.en]);
for (const b of books) {
  texts.push([b.id, b.title.ru, b.title.en], [b.id + ' intro', b.ru.intro, b.en.intro]);
  b.ru.sections.forEach((s, i) => {
    const e = b.en.sections[i] || { title: '', paras: [], list: [] };
    texts.push([`${b.id} #${i + 1}`, [s.title, ...s.paras, ...s.list].join(' '), [e.title, ...e.paras, ...e.list].join(' ')]);
    if (!s.paras.length && !s.list.length) errs.push(`${b.id} #${i + 1}: empty ru section`);
  });
  for (const s of b.see) texts.push([b.id + ' link', s.ru, s.en]);
}
for (const [id, ru, en] of texts) {
  for (const [l, t] of [['ru', ru], ['en', en]]) {
    if (!t) { errs.push(`${id}: no ${l} text`); continue; }
    if (t.includes(EM_DASH)) errs.push(`${id}: em dash (${l})`);
    if (/<(?!\/?[bi]>)/.test(t)) errs.push(`${id}: tag left (${l}): ${t.slice(0, 80)}`);
  }
  if (/\b(he|his|him)\b/i.test(en || '')) errs.push(`${id}: he/his/him in en: ${en}`);
}
const json = JSON.stringify(out, null, 1);
const outFile = process.argv[2];
if (outFile && /\.html$/i.test(outFile)) {
  const tpl = fs.readFileSync(path.join(__dirname, 'guidesheet.html'), 'utf8');
  if (!tpl.includes('__DATA__')) errs.push('guidesheet.html: no __DATA__');
  fs.writeFileSync(outFile, tpl.replace('__DATA__', () => JSON.stringify(out).replace(/<\//g, '<\\/')), 'utf8');
} else if (outFile) fs.writeFileSync(outFile, json, 'utf8'); else process.stdout.write(json + '\n');
console.error(`books: ${books.length}, sections: ${books.reduce((n, b) => n + b.ru.sections.length, 0)}, first steps: ${out.first.length}, texts checked: ${texts.length}`);
if (errs.length) { console.error(errs.join('\n')); process.exit(1); }
