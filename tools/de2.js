// Connect the mod to The Divinity Engine 2 as a project, and disconnect it again.
//   node tools/de2.js link     after `node tools/build.js`: loose copy of build/stage into the game's Data + project meta
//   node tools/de2.js unlink   take editor-made effects into src/Effects/Editor, then remove every loose file we put in Data
// While linked the GAME would load the mod twice (loose files + pak): always unlink before playing.
// Editor needs the free DLC "Divinity Engine 2 Data" of the game (else the sandbox crashes on any project).
const fs = require('fs');
const path = require('path');

const DATA = 'C:/Program Files (x86)/Steam/steamapps/common/Divinity Original Sin 2/DefEd/Data';
const ROOT = path.resolve(__dirname, '..');
const NAME = 'ShadowSovereign';
const UUID = '320052ae-10fa-432a-8ac5-c8fd97c20fe8';
const FOLDER = `${NAME}_${UUID}`;
// Project meta is its own small format (sample: Patch8.pak Projects/ArmorSets/meta.lsx); the folder is the bare mod name.
const PROJECT_UUID = 'cc298331-1629-4cd5-bbc7-22cccc57b693';
const EDITOR_FX = path.join(DATA, 'Editor', 'Mods', FOLDER, 'Assets', 'Effects');
const BUILT_FX = path.join(DATA, 'Public', FOLDER, 'Assets', 'Effects', 'Effects_Banks');
const SRC_FX = path.join(ROOT, 'src', 'Effects', 'Editor');

const LINKED = [
  path.join(DATA, 'Mods', FOLDER),
  path.join(DATA, 'Public', FOLDER),
  path.join(DATA, 'Projects', NAME),
  path.join(DATA, 'Editor', 'Mods', FOLDER),
];

function link() {
  const stage = path.join(ROOT, 'build', 'stage');
  if (!fs.existsSync(path.join(stage, 'Mods', FOLDER))) throw new Error('run node tools/build.js first');
  fs.cpSync(path.join(stage, 'Mods', FOLDER), LINKED[0], { recursive: true });
  fs.cpSync(path.join(stage, 'Public', FOLDER), LINKED[1], { recursive: true });
  fs.mkdirSync(LINKED[2], { recursive: true });
  fs.writeFileSync(path.join(LINKED[2], 'meta.lsx'), `<?xml version="1.0" encoding="UTF-8" ?>
<save>
    <header version="2" />
    <version major="3" minor="6" revision="3" build="0" />
    <region id="MetaData">
        <node id="root">
            <attribute id="Module" value="${UUID}" type="23" />
            <attribute id="Name" value="${NAME}" type="23" />
            <attribute id="Type" value="Add-on" type="23" />
            <attribute id="UUID" value="${PROJECT_UUID}" type="23" />
        </node>
    </region>
</save>
`);
  // Editable sources of our editor effects back where the Effect Editor looks for them.
  if (fs.existsSync(SRC_FX)) {
    fs.mkdirSync(EDITOR_FX, { recursive: true });
    for (const n of fs.readdirSync(SRC_FX).filter((n) => n.endsWith('.lsefx'))) fs.copyFileSync(path.join(SRC_FX, n), path.join(EDITOR_FX, n));
  }
  console.log('linked: open project "ShadowSovereign" in The Divinity Engine 2');
}

function unlink() {
  // Keep what was made in the Effect Editor: source (.lsefx) and its compiled .lsfx (Build menu in the editor).
  if (fs.existsSync(EDITOR_FX)) {
    fs.mkdirSync(SRC_FX, { recursive: true });
    for (const n of fs.readdirSync(EDITOR_FX).filter((n) => n.endsWith('.lsefx'))) {
      fs.copyFileSync(path.join(EDITOR_FX, n), path.join(SRC_FX, n));
      const built = path.join(BUILT_FX, n.replace(/\.lsefx$/, '.lsfx'));
      if (fs.existsSync(built)) fs.copyFileSync(built, path.join(SRC_FX, path.basename(built)));
      else console.log('not compiled yet (Build > Compile in the editor):', n);
      console.log('kept', n);
    }
  }
  for (const p of LINKED) if (fs.existsSync(p)) { fs.rmSync(p, { recursive: true, force: true }); console.log('removed', p); }
}

const cmd = process.argv[2];
if (cmd === 'link') link();
else if (cmd === 'unlink') unlink();
else console.log('usage: node tools/de2.js link|unlink');
