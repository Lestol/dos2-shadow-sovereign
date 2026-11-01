#!/usr/bin/env node
// Собирает бандл агентов-пресетов DeepSeek Harness из ролей .dsh/agents/*.md.
// Роль = источник правды: правим .md, затем `node tools/dshagents.js` и переустанавливаем бандл.
//
//   node tools/dshagents.js [build]   собрать .dsh/bundle/ (по умолчанию)
//   node tools/dshagents.js check     проверить роли и свежесть бандла
//   node tools/dshagents.js sync      сверить имена и описания с .claude/agents
//   node tools/dshagents.js list      показать роли и набор инструментов
// Установка в DSH идёт не отсюда: агент вызывает plugin_manager install_bundle с target = .dsh/bundle.
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const ROLES_DIR = path.join(ROOT, '.dsh', 'agents');
const OUT_DIR = path.join(ROOT, '.dsh', 'bundle');
const SKILLS_DIR = path.join(ROOT, '.claude', 'skills').replace(/\\/g, '/');
const BUNDLE_NAME = '@local/dsh-ss-agents';

// Отображаемые имена в панели агентов.
const TITLES = {
  'ss-orchestrator': 'Оркестратор',
  'ss-scout': 'Разведчик',
  'ss-dev': 'Разработчик',
  'ss-qa': 'Проверяющий',
  'ss-lore': 'Сценарист',
  'ss-ideas': 'Идеи',
};

// Как имя инструмента из фронтматтера превращается в плагины пресета.
const TOOL_PLUGINS = {
  read: ['tool-fs'],
  write: ['tool-fs'],
  edit: ['tool-fs'],
  glob: ['tool-fs-search'],
  grep: ['tool-fs-search'],
  bash: ['tool-pwsh', 'tool-bash'],
  web: ['tool-web'],
  skill: ['skill-filesystem', 'tool-skill'],
  subagent: ['delegation'],
  todo: ['tool-todo'],
  jobs: ['tool-jobs'],
  present: ['tool-present'],
};

function pluginRow(id) {
  switch (id) {
    case 'tool-fs':
      return [
        '          - id: tool-fs',
        "            name: '@deepseek-ai/dsh-tool-fs'",
      ];
    case 'tool-fs-search':
      return [
        '          - id: tool-fs-search',
        "            name: '@deepseek-ai/dsh-tool-fs-search'",
        '            config:',
        '              sampleOverCapGlobResults: false',
      ];
    case 'tool-pwsh':
      return [
        '          - id: tool-pwsh',
        "            name: '@deepseek-ai/dsh-tool-pwsh'",
        "            disabled: !!js process.platform !== 'win32'",
      ];
    case 'tool-bash':
      return [
        '          - id: tool-bash',
        "            name: '@deepseek-ai/dsh-tool-bash'",
        "            disabled: !!js process.platform === 'win32'",
      ];
    case 'tool-web':
      return [
        '          - id: tool-web',
        "            name: '@deepseek-ai/dsh-tool-web'",
        '            config:',
        '              fetch: true',
        '              searchTimeoutMs: 60000',
      ];
    case 'skill-filesystem':
      return [
        '          - id: skill-filesystem',
        "            name: '@deepseek-ai/dsh-skill-filesystem'",
        '            config:',
        '              customSkillDirs:',
        `                - "${SKILLS_DIR}"`,
      ];
    case 'tool-skill':
      return [
        '          - id: tool-skill',
        "            name: '@deepseek-ai/dsh-tool-skill'",
      ];
    case 'tool-todo':
      return [
        '          - id: tool-todo',
        "            name: '@deepseek-ai/dsh-tool-todo'",
        '            config:',
        '              allowParallelInProgress: true',
      ];
    case 'tool-jobs':
      return [
        '          - id: tool-jobs',
        "            name: '@deepseek-ai/dsh-tool-jobs'",
      ];
    case 'tool-present':
      return [
        '          - id: present',
        "            name: '@deepseek-ai/dsh-tool-present'",
      ];
    case 'delegation':
      return [
        '          - id: delegation',
        '            name: cordis:group',
        '            group: true',
        '            isolate:',
        '              workflowEngine: true',
        '            config:',
        '              - id: tool-subagent-control',
        "                name: '@deepseek-ai/dsh-tool-subagent-control'",
        '              - id: tool-subagent-list-agents',
        "                name: '@deepseek-ai/dsh-tool-subagent-control/list-agents'",
        '              - id: tool-subagent',
        "                name: '@deepseek-ai/dsh-tool-subagent'",
        '                config:',
        '                  provider: spawn',
        '                  toolName: subagent',
        '                  modelSelectionSettings: true',
        '              - id: tool-subagent-fork',
        "                name: '@deepseek-ai/dsh-tool-subagent'",
        '                config:',
        '                  provider: fork',
        '                  toolName: subagent_fork',
      ];
    default:
      throw new Error(`неизвестный плагин ${id}`);
  }
}

function splitFrontmatter(text) {
  const m = /^---\r?\n([\s\S]*?)\r?\n---\r?\n?([\s\S]*)$/.exec(text);
  if (!m) throw new Error('нет YAML-фронтматтера (--- ... ---)');
  const meta = {};
  for (const line of m[1].split(/\r?\n/)) {
    const i = line.indexOf(':');
    if (i < 0) continue;
    meta[line.slice(0, i).trim()] = line.slice(i + 1).trim();
  }
  return { meta, body: m[2].trim() };
}

function readRoles() {
  if (!fs.existsSync(ROLES_DIR)) throw new Error(`нет папки ${ROLES_DIR}`);
  const roles = [];
  for (const file of fs.readdirSync(ROLES_DIR).filter((f) => f.endsWith('.md')).sort()) {
    const full = path.join(ROLES_DIR, file);
    const { meta, body } = splitFrontmatter(fs.readFileSync(full, 'utf8'));
    const name = meta.name || path.basename(file, '.md');
    if (!/^[a-z0-9-]+$/.test(name)) throw new Error(`${file}: имя роли только из a-z, 0-9 и дефиса`);
    for (const key of ['description', 'tools']) {
      if (!meta[key]) throw new Error(`${file}: во фронтматтере нет ${key}`);
    }
    const tools = meta.tools.split(',').map((t) => t.trim()).filter(Boolean);
    for (const tool of tools) {
      if (!TOOL_PLUGINS[tool]) throw new Error(`${file}: неизвестный инструмент ${tool}`);
    }
    if (!body) throw new Error(`${file}: пустое тело роли`);
    roles.push({
      name,
      description: meta.description,
      order: Number(meta.order || 100),
      tools,
      body,
      file: path.relative(ROOT, full).replace(/\\/g, '/'),
    });
  }
  roles.sort((a, b) => a.order - b.order || a.name.localeCompare(b.name));
  return roles;
}

function presetYaml(role) {
  const title = TITLES[role.name] || role.name;
  const shown = `${role.name} · ${title}`;
  const lines = [
    `    - id: preset-${role.name}`,
    "      name: '@deepseek-ai/dsh-agent-preset'",
    '      config:',
    `        id: ${role.name}`,
    `        name: ${JSON.stringify(shown)}`,
    `        description: ${JSON.stringify(role.description)}`,
    `        order: ${role.order}`,
    '        plugins:',
    '          - id: persona',
    "            name: '@deepseek-ai/dsh-persona'",
    '            config:',
    '              prefix: |',
  ];
  for (const line of role.body.split('\n')) {
    lines.push(line ? `                ${line}` : '');
  }
  lines.push(
    '          - id: agent-instructions',
    "            name: '@deepseek-ai/dsh-agent-instructions'",
    '            config:',
    '              maxBytes: 65536',
    '          - id: time-context',
    "            name: '@deepseek-ai/dsh-time-context'",
  );
  const plugins = [];
  for (const tool of role.tools) {
    for (const p of TOOL_PLUGINS[tool]) if (!plugins.includes(p)) plugins.push(p);
  }
  for (const p of plugins) lines.push(...pluginRow(p));
  return lines.join('\n');
}

function buildBundle(roles) {
  const patch = ['# Сгенерировано tools/dshagents.js из .dsh/agents/*.md, руками не править.', '- insert:', roles.map(presetYaml).join('\n')].join('\n') + '\n';
  if (patch.includes('\u2014')) throw new Error('в ролях есть длинное тире, замените на короткое');
  const pkg = {
    name: BUNDLE_NAME,
    version: '1.0.0',
    private: true,
    type: 'module',
    dsh: { bundle: { patch: './cordis.patch.yml' } },
  };
  fs.mkdirSync(OUT_DIR, { recursive: true });
  fs.writeFileSync(path.join(OUT_DIR, 'cordis.patch.yml'), patch, 'utf8');
  fs.writeFileSync(path.join(OUT_DIR, 'package.json'), JSON.stringify(pkg, null, 2) + '\n', 'utf8');
  console.log(`dsh-агенты: ${roles.length} пресетов -> ${path.relative(ROOT, OUT_DIR)}`);
  for (const r of roles) console.log(`  preset-${r.name.padEnd(18)} ${(TITLES[r.name] || '').padEnd(12)} ${r.tools.join(', ')}`);
}

function checkRoles(roles) {
  const problems = [];
  const seen = new Set();
  for (const r of roles) {
    if (seen.has(r.name)) problems.push(`роль ${r.name} объявлена дважды`);
    seen.add(r.name);
    if (!TITLES[r.name]) problems.push(`${r.name}: нет отображаемого имени в TITLES`);
    if (r.body.length < 200) problems.push(`${r.name}: тело роли слишком короткое (${r.body.length} символов)`);
  }
  const orders = roles.map((r) => r.order);
  if (new Set(orders).size !== orders.length) problems.push(`order повторяется: ${orders.join(', ')}`);
  const patchFile = path.join(OUT_DIR, 'cordis.patch.yml');
  const fresh = ['# Сгенерировано tools/dshagents.js из .dsh/agents/*.md, руками не править.', '- insert:', roles.map(presetYaml).join('\n')].join('\n') + '\n';
  if (!fs.existsSync(patchFile)) {
    problems.push('нет .dsh/bundle: выполните node tools/dshagents.js build');
  } else if (fs.readFileSync(patchFile, 'utf8') !== fresh) {
    problems.push('.dsh/bundle устарел относительно .dsh/agents: выполните build и переустановите бандл');
  }
  const pkgFile = path.join(OUT_DIR, 'package.json');
  if (fs.existsSync(pkgFile)) {
    const pkg = JSON.parse(fs.readFileSync(pkgFile, 'utf8'));
    if (pkg.name !== BUNDLE_NAME) problems.push(`package.json: имя ${pkg.name}, ожидалось ${BUNDLE_NAME}`);
  }
  if (problems.length) {
    for (const p of problems) console.error(`FAIL ${p}`);
    process.exitCode = 1;
    return;
  }
  console.log(`check ok: ${roles.length} ролей, бандл совпадает с источниками`);
}

function syncRoles(roles) {
  const claudeDir = path.join(ROOT, '.claude', 'agents');
  const problems = [];
  if (!fs.existsSync(claudeDir)) {
    console.log(`нет ${path.relative(ROOT, claudeDir)}, сверка пропущена`);
    return;
  }
  const claude = new Set(
    fs.readdirSync(claudeDir).filter((f) => f.endsWith('.md')).map((f) => path.basename(f, '.md')),
  );
  const dsh = new Set(roles.map((r) => r.name));
  for (const name of dsh) if (!claude.has(name)) problems.push(`роль ${name} есть в .dsh/agents, но не в .claude/agents`);
  for (const name of claude) if (!dsh.has(name)) problems.push(`роль ${name} есть в .claude/agents, но не в .dsh/agents`);
  for (const r of roles) {
    const file = path.join(claudeDir, `${r.name}.md`);
    if (!fs.existsSync(file)) continue;
    const { meta } = splitFrontmatter(fs.readFileSync(file, 'utf8'));
    for (const key of ['name', 'description', 'tools']) {
      if (!meta[key]) problems.push(`${r.name}: в .claude/agents нет поля ${key}`);
    }
  }
  if (problems.length) {
    for (const p of problems) console.log(`WARN ${p}`);
    return;
  }
  console.log(`sync ok: ${roles.length} ролей есть в обоих каталогах; тела и описания для DSH свои, это нормально`);
}

const command = process.argv[2] && !process.argv[2].startsWith('-') ? process.argv[2] : 'build';
const roles = readRoles();
switch (command) {
  case 'build':
    buildBundle(roles);
    console.log(`\nУстановить или обновить в DSH: plugin_manager install_bundle, target = ${OUT_DIR}`);
    break;
  case 'check':
    checkRoles(roles);
    break;
  case 'sync':
    syncRoles(roles);
    break;
  case 'list':
    for (const r of roles) console.log(`${r.name.padEnd(18)} ${String(r.order).padEnd(4)} ${r.tools.join(', ')}`);
    break;
  default:
    console.error(`неизвестная команда ${command}; доступны build, check, sync, list`);
    process.exitCode = 1;
}
