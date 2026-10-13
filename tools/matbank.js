// List material resources (Name -> ID) from a converted material bank: node matbank.js <file.lsx> [regex]
const fs = require('fs');
const xml = fs.readFileSync(process.argv[2], 'utf8');
const re = new RegExp(process.argv[3] || '.', 'i');
for (const chunk of xml.split('<node id="Resource">').slice(1)) {
  const attr = (id) => (chunk.match(new RegExp(`<attribute id="${id}" type="\\d+" value="([^"]*)"`)) || [])[1] || '';
  const name = attr('Name');
  if (re.test(name)) console.log(`${name}  ${attr('ID')}`);
}
