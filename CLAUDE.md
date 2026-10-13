# CLAUDE.md — Shadow Monarch (мод для Divinity: Original Sin 2 DE)

Постоянная инструкция для Claude. Текущее состояние работы — в `CLAUDE_HANDOFF.md`, история — в `CHANGELOG.md`,
подробный журнал находок и граблей — в `MODLOG.md`.

## Что это
Класс-призыватель «Монарх Теней» по мотивам Solo Leveling. Монарх извлекает тени из трупов, тени встают в
войско и **сражаются сами**. Упор класса — ломание физической брони. Всё на русском (английский — в планах).
Пользователь общается по-русски, фанат призывателей; публикация пока только на GitHub.

## Архитектура
```
src/
  ClassPresets/ShadowMonarch.lsx        пресет класса (экран создания персонажа)
  Public/Stats/Generated/Data/*.txt     навыки (Skill_*.txt) — пишутся руками
                                        Status_CONSUME/Potion — ГЕНЕРИРУЕТ tools/genstatus.js
                                        Weapon/Armor/ItemProgression* — ГЕНЕРИРУЕТ tools/gengear.js
  Public/Stats/Generated/SkillSet.txt   стартовые навыки класса
  Lua/BootstrapServer.lua               Script Extender (сервер)
  Lua/Server/Shadows.lua                извлечение, войско, типы теней, привязка к Монарху
  Lua/Server/ShadowAI.lua               тактика теней в начале хода
  Lua/Server/Traders.lua                товары класса у торговцев (TradeGenerationEnded)
  Lua/Server/Debug.lua                  тест-мост (файлы в Osiris Data), только при ShadowMonarch_dev.txt
  i18n/en.json                          английские строки (ключ → текст), пока пусто
tools/build.js     генерация → lint → tests → stage → .pak → копия в Documents\...\Mods
tests/run.js       быстрые регрессионные проверки (запускаются из build.js)
```
Книги навыков, root templates, таблицы торговцев, ключи локализации (.lsb) и XML переводов делает build.js.

## Команды
```
node tools/build.js              собрать и установить мод
node tools/build.js --no-install собрать без копирования (когда игра запущена)
node tests/run.js                только тесты
```
Справочные распаковки игры (НЕ коммитить): `C:\Users\Daniil\DOS2-ref` (stats, root templates, материалы, доки SE).
Поиск по ним: `node tools/statquery.js <regex>`, `node tools/rtquery.js <regex>`, `node tools/matbank.js <file> <regex>`.

## Правила
- Новый навык: запись в `Skill_*.txt` с `DisplayNameRef`/`DescriptionRef` по-русски, иконкой из ванили, анимацией и
  эффектом (тест требует) → книгу добавить в `BOOK_LIST` в build.js → если Lua — константа имени.
- Новый статус или предмет — только через genstatus.js / gengear.js, не правьте сгенерированные файлы руками.
- Поля stats проверяются по `Modifiers.txt` игры — несуществующее поле тест не пропустит.
- Lua: русские строки не менять по регистру (байты UTF-8); GUID из Osiris — `SM.Guid()`.
- Переименование StatsId статуса = старые сейвы держат старый экземпляр → переналагать статус при загрузке.
- Тени: `NRD_Summon(..., IsTotem=0)` + `CharacterMakeNPC` + `SM.Bind` (без преступлений, фракция владельца, следование).
- Тестировать в профиле игры **SMTest**, не в Mistres (быстрые сохранения вытесняют реальные).
- Перед изменением сейвов/игры — бэкап (`backups\`). Игровые файлы, распаковки и декомпиляцию не коммитить.

## Universal Modder (плагин Claude Code)
- Навыки плагина: mod-any-game, game-automation (управление окном игры), reverse-engineering, fal-assets и др.
- `um` CLI требует Python (не установлен) — используем свои скрипты: `tools/drive.ps1` (клики/клавиши через
  WinDrive.ps1 плагина), `tools/shot.ps1` (скриншот окна).
- fal (генерация арта/звука) подключён, но **без кредитов** — по решению пользователя работаем без fal.
- Тест-мост: создать `Documents\...\Osiris Data\ShadowMonarch_dev.txt`, писать команды в `ShadowMonarch_cmd.txt`,
  читать `ShadowMonarch_log.txt` (команды: learn, corpse, arise, army, dump, pos, fight, units, trader, reward, inv, lua).
- Игра для теста: окно 1600x900 (graphicSettings.lsx), после теста вернуть полноэкранный из бэкапа и удалить dev-файл.
