# CLAUDE.md – Shadow Sovereign (мод для Divinity: Original Sin 2 DE)

Постоянная инструкция для Claude. Текущее состояние работы – в `CLAUDE_HANDOFF.md`, история – в `CHANGELOG.md`,
подробный журнал находок и граблей – в `MODLOG.md`.

## Что это
Класс-призыватель «Повелитель Теней» (Shadow Sovereign). Повелитель пленит тени из трупов, тени встают в
войско и **сражаются сами**. Упор класса – ломание физической брони. Русский и английский (по языку игры).
Пользователь общается по-русски, фанат призывателей. Опубликован на Nexus (автор DaeronAira) и GitHub (приватный).
**Без отсылок к первоисточникам** (решение пользователя 2026-10-14, авторское право): в текстах мода, README, описаниях
и новых ID – только свои названия. Старое имя мода (ShadowMonarch, «Монарх Теней») осталось лишь во внутренних ID
SM_*/SM.Monarch() и в истории – новые не заводить.

## Архитектура
```
src/
  ClassPresets/ShadowSovereign.lsx        пресет класса (экран создания персонажа)
  Public/Stats/Generated/Data/*.txt     навыки (Skill_*.txt) – пишутся руками
                                        Status_CONSUME/Potion – ГЕНЕРИРУЕТ tools/genstatus.js
                                        Weapon/Armor/ItemProgression* – ГЕНЕРИРУЕТ tools/gengear.js
  Public/Stats/Generated/SkillSet.txt   стартовые навыки класса
  Lua/BootstrapServer.lua               Script Extender (сервер)
  Lua/Server/Shadows.lua                извлечение, войско, типы теней, привязка к Монарху
  Lua/Server/ShadowAI.lua               тактика теней в начале хода
  Lua/Server/Traders.lua                товары класса у торговцев (TradeGenerationEnded)
  Lua/Server/Debug.lua                  тест-мост (файлы в Osiris Data), только при ShadowSovereign_dev.txt
  i18n/en.json                          английские строки (ключ → текст)
tools/build.js     генерация → lint → tests → stage → .pak → копия в Documents\...\Mods
tests/run.js       быстрые регрессионные проверки (запускаются из build.js)
```
Книги навыков, root templates, таблицы торговцев, ключи локализации (.lsb) и XML переводов делает build.js.

## Команды
```
sh tools/intest.sh [тест ...]     тесты В ИГРЕ (src/Lua/Server/Tests.lua): BUILD=1 – пересобрать, CLOSE=1 – закрыть игру
node tools/build.js              собрать и установить мод
node tools/build.js --no-install собрать без копирования (когда игра запущена)
node tests/run.js                только тесты
```
Справочные распаковки игры (НЕ коммитить): `C:\Users\Daniil\DOS2-ref` (stats, root templates, материалы, доки SE).
Поиск по ним: `node tools/statquery.js <regex>`, `node tools/rtquery.js <regex>`, `node tools/matbank.js <file> <regex>`.

## Навыки проекта (`.claude/skills`) – пользоваться ими, а не делать по памяти
Лимит пользователя расходуется быстро: читать только нужное, искать через карту, не изобретать заново известное.
- **dos2-handoff** – «Принять» в начале сессии (HANDOFF + git, ДО ответа о состоянии проекта), «Сдать» после
  каждого шага и сразу при «лимит кончается». Пользователь прыгает между аккаунтами – следующий знает только репозиторий.
- **dos2-map** – где что лежит (`map.js <слово>` → файл:строка) вместо чтения файлов целиком.
- **dos2-gotchas** – грабли движка и инструментов; читать перед Lua/stats/скриптами.
- **dos2-test** – сборка, тесты в игре, разовый Lua, скриншот, английская игра, закрытие игры.
- **dos2-bugfix** – баг с Nexus/от пользователя → тест → исправление → ответ игроку.
- **dos2-release** – `sh tools/release.sh X.Y.Z` + тексты для Nexus.
- **dos2-assets** – иконки и арт (fal только с ценой и согласием; запускает пользователь).
- **dos2-new-skill** – чек-лист нового навыка (stats, ru/en, эффект, книга/ИИ, иконка – только если видна, тест).
- **dos2-lore** – канон, тексты lore.js, узлы диалогов build.js, ответ → флаг → Lua, книги, квесты.
- **dos2-nexus-shots** – кадры из игры (nx_* тесты, nexusshots3.sh) и галерея в панелях.
**Навыки учатся:** нашёл новую граблю – строка в dos2-gotchas (подробно в MODLOG); повторил одну и ту же цепочку
команд дважды – сделать скрипт в tools/ и вписать в нужный навык; пользователь поправил порядок работы – исправить
навык. Изменения навыков коммитить вместе с работой.

## Тесты в игре – ТОЛЬКО через Tests.lua + tools/intest.sh (решение пользователя 2026-10-14)
Ручные цепочки bash → cmd.sh → lua-строки ломались (кавычки, nil, sleep наугад, клики по экрану). Теперь:
- Сценарий пишется в `src/Lua/Server/Tests.lua` как обычный Lua (`T.Add("имя", function(t) ... end)`), выполняется
  корутиной в игре. Помощники: t:Level, t:Gear (вещь класса из таблицы яруса, опознанная), t:Equip (проверяет уровень и
  опознание), t:Spawn (запасная позиция), t:Dismiss, t:Fight (ход героя через Osi.EndTurn), t:Attack (ждёт удар),
  t:Until (ждать события, а не sleep), t:Check/t:Need (ok/FAIL с причиной; Need прерывает), t:Events, t:Shot.
- Запуск: `sh tools/intest.sh first_blade` (без имени – все тесты). Переиспользует запущенную игру; код выхода 1 при FAIL.
- Новая механика → сразу тест в Tests.lua. Старые *.sh-сценарии – только как справка.

## Правила
- **Релизы на Nexus – когда набралось 5 изменений** (одно изменение = одна задача целиком, не пункт CHANGELOG; счёт в HANDOFF; решение пользователя 2026-10-18),
  не раньше; критичный баг – спросить. Подробно – навык dos2-release.
- **Никаких длинных тире «—»** (решение пользователя 2026-10-17) – во всех текстах мода, описаниях Nexus, документах
  и ответах: только короткое «–» или дефис/минус. Тест tests/run.js падает на «—» в src/ и tools/.
- Новый навык: запись в `Skill_*.txt` с `DisplayNameRef`/`DescriptionRef` по-русски, иконкой из ванили, анимацией и
  эффектом (тест требует) → книгу добавить в `BOOK_LIST` в build.js → если Lua – константа имени.
- Мод двуязычный (ru/en): любой новый видимый текст сразу и по-английски – навыки/статусы в src/i18n/en.json,
  вещи/комплекты в gengear.js (EN_ITEMS/EN_SETS), тексты Lua – LUA_TEXT в build.js + SM.T(key). Сборка пишет
  «english: N strings untranslated» – должно быть 0.
- Новый статус или предмет – только через genstatus.js / gengear.js, не правьте сгенерированные файлы руками.
- Поля stats проверяются по `Modifiers.txt` игры – несуществующее поле тест не пропустит.
- Lua: русские строки не менять по регистру (байты UTF-8); GUID из Osiris – `SM.Guid()`.
- Переименование StatsId статуса = старые сейвы держат старый экземпляр → переналагать статус при загрузке.
- Тени: `NRD_Summon(..., IsTotem=0)` + `CharacterMakeNPC` + `SM.Bind` (без преступлений, фракция владельца, следование).
- Тестировать в профиле игры **SMTest**, не в Mistres (быстрые сохранения вытесняют реальные). В SMTest отключены
  подсказки обучения (мешали автотестам); если появятся снова – Параметры → Игра → Подсказки: «Нет».
- Игру держать запущенной только на время проверки: пока идёт сборка, анализ или правки – закрывать
  (замечание пользователя 2026-10-14). После теста всегда `tools/testenv.ps1 off`.
- Перед изменением сейвов/игры – бэкап (`backups\`). Игровые файлы, распаковки и декомпиляцию не коммитить.

## Divinity Engine 2 (официальный редактор) – разрешён
Решение пользователя (2026-10-14): **использовать DE2 всегда, когда это улучшает результат** – для всех сессий.
Установлен и настроен пользователем (путь к Data игры указан): `C:\Program Files (x86)\Steam\steamapps\common\
The Divinity Engine 2\DivinityEngine2.exe` (Steam appid 664400). До 2026-10-14 мод делался без него.
- Брать для: своих эффектов частиц (Effect Editor с предпросмотром), диалогов (Dialog Editor), root templates
  персонажей/предметов с предпросмотром модели и материала, размещения объектов на уровнях, проверки данных мода.
- Не брать для: Lua-логики, stats, баланса (текст + build.js быстрее), иконок/арта (редактор не рисует).
- GUI без CLI → управлять скриншотами/кликами (навык computer-use или game-automation, `tools/drive.ps1`).
- Ресурсы, сделанные в редакторе, встраивать в сборку явно (копия в `src/`, учёт в build.js), чтобы build.js и
  проект редактора не перезаписывали друг друга. Перед работой в редакторе – бэкап его папок проекта мода.
  Находки по работе с редактором – в MODLOG.
- **Порядок работы (проверен 2026-10-14):** нужно DLC игры «Divinity Engine 2 Data» (включено пользователем).
  1) `node tools/build.js` → `node tools/de2.js link` (рыхлая копия мода в Data игры + мета проекта).
  2) Запустить редактор → поиск «Shadow» → ShadowSovereign → Select → Enter Sandbox → Open → всплывающее
     Warning «Level changes…» → «Да» (`tools/popup.ps1 -Title Warning -Key Enter`; ещё раз, если появится снова).
  3) Редактор эффектов – значок «вспышка» в оранжевой группе панели. File→New, компоненты перетаскивать на Track,
     Ctrl+Shift+S → исходник .lsefx (XML!) в `DataEditorModsShadowSovereign_…AssetsEffects`. Build → Compile All
     (подтвердить) компилирует только эффекты проекта → .lsfx в `DataPublicShadowSovereign_……Effects_Banks`.
  4) Закрыть редактор → `node tools/de2.js unlink` (забирает .lsefx+.lsfx в `src/Effects/Editor`, удаляет рыхлые
     файлы; без unlink игра загрузит мод дважды) → `node tools/build.js` (fxforge кладёт эффекты из src/Effects/Editor
     в pak как есть и регистрирует в EffectBank) → проверка в игре `tools/fxshots.ps1 -Fx <имя>`.
  Окна: `tools/shot.ps1 … -Proc DivinityEngine2`, `tools/popup.ps1` (диалоги/меню: список, -Shot, -Key, -Click "x,y"),
  WinDrive `-Proc DivinityEngine2` (координаты – относительно ТЕКУЩЕГО активного окна процесса).

## Universal Modder (плагин Claude Code)
- Навыки плагина: mod-any-game, game-automation (управление окном игры), reverse-engineering, fal-assets и др.
- `um` CLI требует Python (не установлен) – используем свои скрипты: `tools/drive.ps1` (клики/клавиши через
  WinDrive.ps1 плагина), `tools/shot.ps1` (скриншот окна).
- fal – платно, только с ценой и согласием пользователя (навык dos2-assets).
- Тест-мост: создать `Documents\...\Osiris Data\ShadowSovereign_dev.txt`, писать команды в `ShadowSovereign_cmd.txt`,
  читать `ShadowSovereign_log.txt` (команды: learn, corpse, arise, army, dump, pos, fight, units, trader, reward, inv, lua).
- Игра для теста: окно 1600x900 (graphicSettings.lsx), после теста вернуть полноэкранный из бэкапа и удалить dev-файл.
