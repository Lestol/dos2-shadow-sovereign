// Query vanilla root templates: node rtquery.js <regex on Name|Stats|Icon> [maxResults]
// Prints MapKey, Name, Stats, Icon, VisualTemplate for matching GameObjects.
const fs = require('fs');
const file = process.env.RT_FILE || 'C:/Users/Daniil/DOS2-ref/RT/shared_merged.lsx';
const re = new RegExp(process.argv[2], 'i');
const max = +(process.argv[3] || 30);
const xml = fs.readFileSync(file, 'utf8');
const parts = xml.split('<node id="GameObjects">');
let n = 0;
for (let i = 1; i < parts.length && n < max; i++) {
  const p = parts[i];
  const attr = (id) => {
    const m = p.match(new RegExp(`<attribute id="${id}" type="\\d+"(?: handle="[^"]*")? value="([^"]*)"`));
    return m ? m[1] : '';
  };
  const row = { MapKey: attr('MapKey'), Name: attr('Name'), Type: attr('Type'), Stats: attr('Stats'), Icon: attr('Icon'), Visual: attr('VisualTemplate') };
  if (re.test(row.Name) || re.test(row.Stats) || re.test(row.Icon)) {
    console.log(JSON.stringify(row));
    n++;
  }
}
