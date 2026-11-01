#!/usr/bin/env node
// Зеркало навыков проекта для обычной сессии DSH: .claude/skills -> .dsh/skills.
//
// DSH берёт навыки проекта только из .dsh/skills (и .agents/skills); правила проекта
// лежат в .claude/skills, и их видели лишь пресеты ss-* через customSkillDirs.
// Зеркало закрывает разрыв: правим только .claude/skills, затем build.
//
//   node tools/dshskills.js [build]  пересобрать зеркало
//   node tools/dshskills.js check    проверить, что зеркало совпадает с источниками
//   node tools/dshskills.js list     показать навыки
//
// .dsh/skills – сгенерированный каталог, руками не править (как .dsh/bundle).
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const SRC = path.join(ROOT, '.claude', 'skills');
const DST = path.join(ROOT, '.dsh', 'skills');

// Дерево файлов навыков: относительный путь -> содержимое.
function snapshot(dir) {
  const files = new Map();
  if (!fs.existsSync(dir)) return files;
  const walk = (rel) => {
    for (const entry of fs.readdirSync(path.join(dir, rel), { withFileTypes: true })) {
      const next = rel ? `${rel}/${entry.name}` : entry.name;
      if (entry.isDirectory()) walk(next);
      else if (entry.isFile()) files.set(next, fs.readFileSync(path.join(dir, next)));
    }
  };
  walk('');
  return files;
}

function skills(files) {
  const names = new Set();
  for (const file of files.keys()) {
    const [name, ...rest] = file.split('/');
    if (rest[0] === 'SKILL.md') names.add(name);
  }
  return [...names].sort();
}

function differences(source, mirror) {
  const problems = [];
  for (const [file, body] of source) {
    if (!mirror.has(file)) problems.push(`нет файла ${file}`);
    else if (!mirror.get(file).equals(body)) problems.push(`разошёлся ${file}`);
  }
  for (const file of mirror.keys()) {
    if (!source.has(file)) problems.push(`лишний файл ${file} (нет в .claude/skills)`);
  }
  return problems;
}

function build(source) {
  fs.rmSync(DST, { recursive: true, force: true });
  for (const [file, body] of source) {
    const target = path.join(DST, file);
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.writeFileSync(target, body);
  }
  console.log(`навыки: ${skills(source).length} -> ${path.relative(ROOT, DST)} (${source.size} файлов)`);
}

function check(source) {
  const mirror = snapshot(DST);
  const problems = differences(source, mirror);
  if (problems.length) {
    for (const problem of problems.slice(0, 15)) console.error(`FAIL ${problem}`);
    if (problems.length > 15) console.error(`... ещё ${problems.length - 15}`);
    console.error('зеркало устарело: node tools/dshskills.js build');
    process.exitCode = 1;
    return;
  }
  console.log(`check ok: ${skills(source).length} навыков, .dsh/skills совпадает с .claude/skills`);
}

const command = process.argv[2] && !process.argv[2].startsWith('-') ? process.argv[2] : 'build';
const source = snapshot(SRC);
switch (command) {
  case 'build':
    build(source);
    break;
  case 'check':
    check(source);
    break;
  case 'list':
    for (const name of skills(source)) console.log(name);
    break;
  default:
    console.error(`неизвестная команда ${command}; доступны build, check, list`);
    process.exitCode = 1;
}
