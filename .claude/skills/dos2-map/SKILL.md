---
name: dos2-map
description: Карта кода мода Shadow Sovereign одной командой — где Lua-функция, слушатель Osiris, тест, запись stats, статус/вещь в генераторах, английская строка, инструмент в tools/, раздел MODLOG (файл:строка). Использовать ПЕРЕД чтением кода, когда нужно найти, где что сделано («где ИИ теней», «где статус X», «чем снимать скриншот»), вместо чтения файлов целиком.
---

# Карта кода

```bash
cd /c/Users/Daniil/Desktop/DOS2_ShadowMonarch && node .claude/skills/dos2-map/map.js <слово> [слово...]
node .claude/skills/dos2-map/map.js --list tools|tests|listeners|lua|stats|gen|en|modlog
```
Вывод: `вид  файл:строка  имя  подсказка`. Виды: `lua` функция, `listener` событие Osiris/Ext, `test` тест в игре
(с командой запуска), `use` упоминание статуса/навыка в Lua, `stats` запись в txt, `gen` ключ в генераторе
(genstatus/gengear/build/iconprompts), `en` английская строка, `tool` скрипт с его описанием, `modlog` раздел журнала.

Дальше читать **только найденный кусок**: `sed -n '120,170p' файл` (Read с offset/limit), не весь файл.

## Где что (чтобы не искать)
- Тени: извлечение, войско, типы, привязка — `src/Lua/Server/Shadows.lua`; тактика в бою — `ShadowAI.lua`.
- Комплекты, аура, облик, раскол от ударов теней — `SetBonuses.lua`. Торговцы — `Merchants.lua`, `Traders.lua`.
- «Смотр войска» — `ArmyMenu.lua`. Подсказки навыков без цели — `SkillHints.lua`. Общие помощники, SM.T, SM.Guid — `Common.lua`.
- Тесты в игре — `Tests.lua` (T.Add). Тест-мост (команды learn/corpse/arise/army/lua…) — `Debug.lua`.
- Навыки — руками в `src/Public/Stats/Generated/Data/Skill_*.txt`. Статусы — `tools/genstatus.js`.
  Вещи и комплекты — `tools/gengear.js`. Книги, пресет, торговцы, диалоги, LUA_TEXT, сборка — `tools/build.js`.
- Английские тексты — `src/i18n/en.json` (навыки/статусы), EN_ITEMS/EN_SETS в gengear.js, LUA_TEXT в build.js.
- Иконки — `tools/iconforge.js` (атлас), свои — `src/Icons` + `tools/iconcut.js`.
