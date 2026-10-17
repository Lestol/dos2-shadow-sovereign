// For tools/release.sh: set VERSION in build.js and turn CHANGELOG "[Unreleased]" into "[X.Y.Z] — today".
const fs = require('fs');
const path = require('path');
const v = process.argv[2];
if (!/^\d+\.\d+\.\d+$/.test(v)) throw new Error('version must be X.Y.Z');
const root = path.resolve(__dirname, '..');
const b = path.join(root, 'tools', 'build.js');
const src = fs.readFileSync(b, 'utf8');
if (!/const VERSION = '[\d.]+';/.test(src)) throw new Error('VERSION line not found in build.js');
fs.writeFileSync(b, src.replace(/const VERSION = '[\d.]+';/, `const VERSION = '${v}';`));
const c = path.join(root, 'CHANGELOG.md');
const today = new Date().toISOString().slice(0, 10);
fs.writeFileSync(c, fs.readFileSync(c, 'utf8').replace(/^## \[Unreleased\].*$/m, `## [${v}] — ${today}`));
console.log(`version ${v}, changelog dated ${today}`);
