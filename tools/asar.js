#!/usr/bin/env node
// Чтение содержимого app.asar: установленный DSH лежит в одном архиве, и обычные
// shell/glob/rg внутрь него не заходят (read-инструмент заходит, но нужно знать путь).
// Скрипт разбирает заголовок архива и отдаёт список, файл или распаковку.
// Архив только читается, менять его нельзя.
//
//   node tools/asar.js list [путь]              что лежит в папке (по умолчанию корень)
//   node tools/asar.js read <путь>              вывести файл в stdout
//   node tools/asar.js find <подстрока> [путь]  найти файлы по подстроке пути
//   node tools/asar.js extract <путь> <куда>    выписать файл или папку на диск
//
// Архив по умолчанию: переменная DSH_ASAR или путь установки DSH на этой машине.
'use strict';

const fs = require('fs');
const path = require('path');

const DEFAULT_ARCHIVE = 'C:\\Users\\Daniil\\AppData\\Local\\Programs\\DeepSeek Harness\\resources\\app.asar';
const ARCHIVE = process.env.DSH_ASAR || DEFAULT_ARCHIVE;

// Заголовок asar – pickle: 4 байта (всегда 4), 4 байта общего размера, 4 байта размера
// блока, 4 байта длины JSON, затем сам JSON. Файлы лежат по смещению от конца заголовка.
function readArchive(archive) {
  const fd = fs.openSync(archive, 'r');
  try {
    const head = Buffer.alloc(16);
    fs.readSync(fd, head, 0, 16, 0);
    const length = head.readUInt32LE(12);
    if (length <= 0 || length > 256 * 1024 * 1024) throw new Error(`не asar: длина заголовка ${length}`);
    const raw = Buffer.alloc(length);
    fs.readSync(fd, raw, 0, length, 16);
    const header = JSON.parse(raw.toString('utf8'));
    return { header, base: 16 + length };
  } finally {
    fs.closeSync(fd);
  }
}

function normalize(relPath) {
  return String(relPath || '/').replace(/\\/g, '/').split('/').filter(Boolean);
}

function entryAt(header, parts) {
  let node = header;
  for (const part of parts) {
    if (!node || !node.files) return undefined;
    node = node.files[part];
  }
  return node;
}

function isFile(node) {
  return Boolean(node) && typeof node.offset === 'string' && typeof node.size === 'number';
}

function readFileEntry(archive, base, node) {
  const fd = fs.openSync(archive, 'r');
  try {
    const buffer = Buffer.alloc(node.size);
    fs.readSync(fd, buffer, 0, node.size, base + Number(node.offset));
    return buffer;
  } finally {
    fs.closeSync(fd);
  }
}

function listDir(header, parts) {
  const node = entryAt(header, parts);
  if (!node) throw new Error(`нет пути ${parts.join('/') || '/'}`);
  if (!node.files) throw new Error(`это файл, а не папка: ${parts.join('/')}`);
  return Object.keys(node.files)
    .sort((a, b) => a.localeCompare(b))
    .map((name) => ({ name, dir: Boolean(node.files[name].files), size: node.files[name].size || 0 }));
}

function walk(header, parts = [], out = []) {
  const node = entryAt(header, parts);
  if (!node || !node.files) {
    if (node) out.push({ path: parts.join('/'), size: node.size || 0 });
    return out;
  }
  for (const name of Object.keys(node.files).sort((a, b) => a.localeCompare(b))) {
    walk(header, parts.concat(name), out);
  }
  return out;
}

function extract(header, base, archive, parts, dest) {
  const node = entryAt(header, parts);
  if (!node) throw new Error(`нет пути ${parts.join('/')}`);
  if (isFile(node)) {
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.writeFileSync(dest, readFileEntry(archive, base, node));
    console.log(`выписан ${parts.join('/')} -> ${dest}`);
    return;
  }
  for (const file of walk(header, parts)) {
    const target = path.join(dest, file.path.slice(parts.length).replace(/^[/\\]/, ''));
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.writeFileSync(target, readFileEntry(archive, base, entryAt(header, file.path.split('/'))));
  }
  console.log(`выписана папка ${parts.join('/')} -> ${dest}`);
}

function main() {
  const command = process.argv[2] || 'list';
  const archive = ARCHIVE;
  if (!fs.existsSync(archive)) throw new Error(`нет архива ${archive}`);
  const { header, base } = readArchive(archive);
  switch (command) {
    case 'list': {
      for (const item of listDir(header, normalize(process.argv[3]))) {
        console.log(`${item.dir ? 'd' : '-'} ${String(item.size).padStart(9)} ${item.name}${item.dir ? '/' : ''}`);
      }
      break;
    }
    case 'read': {
      if (!process.argv[3]) throw new Error('укажите путь внутри архива');
      const parts = normalize(process.argv[3]);
      const node = entryAt(header, parts);
      if (!isFile(node)) throw new Error(`нет файла ${parts.join('/')}`);
      process.stdout.write(readFileEntry(archive, base, node));
      break;
    }
    case 'find': {
      const needle = String(process.argv[3] || '').toLowerCase();
      if (!needle) throw new Error('укажите подстроку пути');
      const found = walk(header, normalize(process.argv[4])).filter((file) => file.path.toLowerCase().includes(needle));
      for (const file of found.slice(0, 300)) console.log(`${String(file.size).padStart(9)} ${file.path}`);
      if (found.length > 300) console.log(`... ещё ${found.length - 300}`);
      break;
    }
    case 'extract': {
      if (!process.argv[3] || !process.argv[4]) throw new Error('укажите путь в архиве и куда выписать');
      extract(header, base, archive, normalize(process.argv[3]), path.resolve(process.argv[4]));
      break;
    }
    default:
      throw new Error(`неизвестная команда ${command}; доступны list, read, find, extract`);
  }
}

try {
  main();
} catch (error) {
  console.error(`asar: ${error instanceof Error ? error.message : error}`);
  process.exitCode = 1;
}
