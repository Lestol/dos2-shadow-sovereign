# MODLOG — Shadow Monarch (DOS2 DE)

Класс «Монарх Теней» по мотивам Solo Leveling: навыки, извлечение теней из убитых врагов и их призыв, предметы класса у торговцев каждого акта.

## Окружение (2026-10-13)
- Игра: Divinity: Original Sin 2 Definitive Edition, Steam appid 435150, buildid 9530355.
  - Установка: `C:\Program Files (x86)\Steam\steamapps\common\Divinity Original Sin 2\DefEd`
  - exe: `DefEd\bin\EoCApp.exe`
  - Папка модов: `%USERPROFILE%\Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\Mods`
  - Профили/сохранения: `...\Definitive Edition\PlayerProfiles` (есть профиль «Сан Джин ву»)
- Уже стоят моды Odinblade (Odin Core, Shadowstep/Umbra, Spectre, переработки школ). Наш мод не должен им мешать.
- Script Extender: updater v5 (`dxgi.dll`) положен в `DefEd\bin` — сам качает актуальную версию при запуске.
- LSLib v1.20.4 (`tools\lslib\Packed\Tools\Divine.exe`), нужен .NET 8 (поставлен 8.0.31).
- Python нет; сборка — Node 24 (`tools\build.js`).
- Справочные распаковки игры — ВНЕ репо: `C:\Users\Daniil\DOS2-ref` (не коммитить).

## Бэкап
- `backups\20261013-0314\` — PlayerProfiles + Mods + graphicSettings.lsx.
- Восстановление: закрыть игру, скопировать папки обратно в `Documents\Larian Studios\Divinity Original Sin 2 Definitive Edition\`.
- Откат Script Extender: удалить `DefEd\bin\dxgi.dll`.

## Маршрут
Данные (stats txt + lsx) + Script Extender Lua. Без Divinity Engine 2.
- Навыки/статусы/предметы — Stats txt.
- Класс — `Mods/<mod>/CharacterCreation/ClassPresets/*.lsx` (как у Odinblade).
- Книги навыков — свои RootTemplates (копия структуры ванильной книги, ActionType 13 SkillBook).
- Тексты: в stats пишем `DisplayNameRef`/`DescriptionRef` по-русски; build.js генерирует ключи
  `Public/<mod>/Localization/Stats/*.lsb` (регион TranslatedStringKeys) + `Mods/<mod>/Localization/<Lang>/*.xml`.
- Уникальные предметы — ItemProgressionVisuals (`rootgroup` = ванильный шаблон для вида) + ItemProgressionNames (`|Текст|`).
- Торговцы — Lua: на `TradeGenerationEnded(trader)` смотрим регион (FJ_FortJoy_Main / RC_Main / CoS_Main / ARX_Main)
  и ассортимент торговца; даём `CharacterGiveReward(trader, "ST_SM_<Act>_Books|Gear", 1)`.
- Тени — Lua: `CharacterUsedSkillOnTarget` для `Target_SM_Arise` → запись шаблона трупа в PersistentVars,
  `Osi.NRD_Summon(owner, templateGuid, x,y,z, lifetime, level, 0, 1)`.
- Теневой обмен — чисто stats: `SwapPlaces` + TargetConditions `MySummon`.

## Факты движка
- Treasure table Lua-формат (из исходников SE LuaSerializers.cpp): {Name, MinLevel, MaxLevel, SubTables={{TotalCount, StartLevel, EndLevel,
  Categories={{Frequency, TreasureTable|TreasureCategory, Common..Unique}}, DropCounts={{Chance, Amount}}}}}.
- Категория предмета в treasure = `I_<имя stats-записи>`.
- Osiris: `CharacterUsedSkillOnTarget(char, target, skill, type, element)`, `GetTemplate(obj) -> "Name_GUID"`,
  `TradeGenerationEnded(trader)`, `CharacterGiveReward(player, treasure, identified)`.
- `NRD_Summon(owner, template, x, y, z, lifetime, level, isTotem, mapToAiGrid) -> summon` — семантика lifetime не задокументирована, проверить в игре.

## Грабли
1. `meta.lsx` → `PublishVersion` < 3.6 ⇒ игра красит мод красным: «Несовместимая модификация… Classic Edition». Ставить 909321303 (3.6.51.9303).
2. Скриншоты: PrintWindow на DX11 окне даёт чёрный кадр; `tools\shot.ps1` откатывается на CopyFromScreen (окно должно быть видно).
3. Клик по чекбоксу мода не срабатывает, если мод «несовместим» — сначала смотреть подсказку.
4. ТЕСТОВЫЕ СОХРАНЕНИЯ ВЫТЕСНЯЮТ СТАРЫЕ: игра держит ограниченное число QuickSave_N/AutoSave_N и сдвигает их.
   За сессию сдвинулось 18 слотов пользователя. Восстановлено из бэкапа; тестовые — в `backups\after-test-saves`.
   В следующий раз тестировать в ОТДЕЛЬНОМ профиле игры.
5. Окружение после теста возвращено: graphicSettings.lsx (полный экран 1920x1080), удалены ShadowMonarch_dev.txt и
   ScriptExtenderSettings.json/OsirisExtenderSettings.json. Мод остался включён в профиле Mistres.

## Управление игрой (1600x900, окно)
- Главное меню: «Модификации» (1190,576).
- Окно модов: чекбокс строки 12 ≈ (970,532) после прокрутки вниз; «Отмена» (800,758), «Подтвердить» (800,682).

## Тестовый мост (Lua, src/Lua/Server/Debug.lua)
- Включается файлом `Documents\...\Osiris Data\ShadowMonarch_dev.txt` (проверяется на GameStarted).
- Команды пишем в `Osiris Data\ShadowMonarch_cmd.txt` (по строке), результат — в `ShadowMonarch_log.txt`.
- Команды: `corpse [template] [lvl]`, `learn`, `reward <ST_...>`, `level N`, `arise`, `army`, `dump`, `inv`.

## Проверено в игре
- [x] Мод включается в меню модов (после фикса PublishVersion).
- [x] Класс в редакторе: «Монарх Теней», качества/умения/навыки, русские подсказки навыков (lsb-ключи работают).
- [x] Lua грузится (SE v60), стартовые навыки на панели.
- [x] Извлечение (через мост `arise`): NRD_Summon создаёт настоящий призыв — портрет у героя, ванильная «Связь душ».
  `ch.Summon` при этом false (поле не показатель). LifeTime тикает в СЕКУНДАХ и вне боя (9999→9900 за ~100 с) → таймер подкачки раз в минуту.
- [x] `CharacterGiveReward(player, "ST_SM_Books_Act3")` → все 9 книг; `ST_SM_Gear_Act1` → кинжал+кольцо (уникальные, статы верные).
  `ST_SM_Gear_Act4` на 1-м уровне пусто — ожидаемо (Act part 18).
- [x] PersistentVars (ростер теней) переживает сохранение/загрузку.
- [x] Каст «Извлечения тени» через UI (клавиша 1 → клик по трупу): прицел 2 ОД/8 м, труп — валидная цель, тень встаёт.
- [x] Навыки через `CharacterUseSkill` (тот же путь, что каст): Теневой обмен (SwapPlaces+MySummon — координаты поменялись),
  Владения Монарха (статус и на герое, и на тени), Скрытность (INVISIBLE), Власть Правителя (8 урона + KNOCKED_DOWN),
  Жажда убийства (FEAR — блокируется маг. бронёй, без неё срабатывает), Расчленение (волк 51→41 + BLEEDING), Теневой рывок (41→35).
- Находки: позиция нового персонажа применяется на СЛЕДУЮЩЕМ кадре (GetPosition сразу = 0,0,0; убивать с задержкой).
  NRD_Summon может поставить призыв в начало карты → телепортируем сами. MaxSummons у героя = 1 → игра убирает старую тень
  при новой → статус SM_MONARCH (Potion MaxSummons +7). Яд лечит нежить: «Клык Касаки» по скелету — +HP (это норма DOS2).
- `load()` в SE выполняется в глобальном окружении, не в окружении мода (SM там nil) — в dev-командах использовать глобалы.
- [x] Лимит призывов: со статусом SM_MONARCH 2 тени живут одновременно (Stats.MaxSummons всё равно читается как 1 — это базовое значение).
- [x] «Теневое войско»: после гибели теней призвало 3 (2 + Призыв 1) из ростера, все рядом с героем. Подкачка LifeTime работает.
- [x] Шанс извлечения: волк 4 ур. при герое 1 ур. → 40%, бросок 64 → неудача 1/3.
- [x] Торговец (тестовый NPC с ванильной книгой и кинжалом): получает 5 книг 1-го акта, повтор не дублирует.
- [!] Снаряжение с `Unique "1"` генерируется через treasure ОДИН раз за партию (даже после уничтожения) → торговцам не годится.
  Убрали Unique, в таблицах ставим колонку Legendary (`1,0,0,0,0,1,0,0`).
- [x] После снятия Unique: торговец получает книги + кинжал/кольцо 1-го акта, повторное пополнение заменяет, не копит.
  На 18 ур. генерируются все 8 предметов (уровень 18). Имена без палочек.
- [~] Редкость снаряжения — «Обычный», колонка Legendary в treasure игнорируется для этих предметов. Сила предметов не страдает.
  Если захочется оранжевых — пробовать клонирование предмета через SE (NRD_ItemClone* с ItemType) после генерации.
- [ ] НЕ проверено на живом ванильном торговце (событие TradeGenerationEnded) — логика проверена на тестовом NPC.
- [ ] НЕ проверено: тени при переходе между актами/картами; поведение с модами Odinblade на призыв.
- [ ] Книги показывали stats-id вместо имени: у ванильных книг в шаблоне НЕТ DisplayName → добавляем атрибут сами.
- [ ] Имена в ItemProgressionNames: `|текст|` показывается с палочками → писать без них.

## Решение по направлению (2026-10-13)
Класс переделываем в чистого призывателя (без уклона в Ловкость, Память/Телосложение/Призывание +2),
затем переработать оружие, снаряжение и навыки под призывателя.

## Дорожная карта (утверждена 2026-10-13)
Цели пользователя: упор на урон по ФИЗИЧЕСКОЙ броне; гораздо больше навыков; иконки/обложка книги/визуал в стиле класса;
у каждого типа тени — свои навыки и вид (человек → теневой человек, отродье Пустоты → теневое отродье…);
больше снаряжения Монарха; тени дерутся САМИ (без ручного управления); в итоге — GitHub + Nexus.

| Этап | Что | fal |
|---|---|---|
| 0 | Исследование: автономные тени (союзные NPC под ИИ вместо призывов?) + тёмный материал-оверлей на тенях | нет |
| 1 | Призыватель: шаблон (Память/Телосложение/Призывание+2), дерево ~25 навыков (Повелитель / Сокрушитель брони / Владыка тьмы), типы теней по тегам расы с ролями и навыками | нет |
| 2 | Снаряжение Монарха: полный комплект + бонусы сета на тени | нет |
| 3 | ОТЛОЖЕН (решение 2026-10-14: без fal). Пока иконки — ванильные; позже, возможно, свои через fal | — |
| 4 | Визуал навыков из ванильных эффектов (свои частицы — только через редактор DE2) | нет |
| 5 | Английский перевод, баланс, видео, GitHub, Nexus («Shadow Monarch», «по мотивам») | нет |

Модели теней = оверлей-материал на модели врага, не новые 3D-модели (их сотни, не встроить в скелеты).

## Этап 0 — результаты
- Тестовый профиль игры: **SMTest** (сейв QuickSave_13 скопирован из backups\after-test-saves). Mistres не трогаем.
  После копирования сейва в новый профиль игру надо ПЕРЕЗАПУСТИТЬ, иначе «Продолжить/Загрузить» неактивны.
- Облики (статусы SM_LOOK_N, скриншоты shots\look1..6):
  1 Void, 2 VoidWoken — не видно ничего; 3 Ghost — светящийся бирюзовый призрак (ярко);
  4 DjinnGhost — серебристые полосы; 5 Necrofire (Replacement) — чёрно-оранжевая обугленная «тень», лучше всего похоже на тень;
  6 Chameleon — полупрозрачный оранжевый силуэт. Кандидаты: 5 (основной), 3/6 для элиты.
- Автономность (журнал ходов ObjectTurnStarted/Ended, тест 2026-10-14):
  - Обычный NRD_Summon (IsTotem=0): ход ЖДЁТ игрока (ручное управление). ❌
  - NRD_Summon с IsTotem=1: Totem=true, ход проходит сам (ИИ, ~3.5 с), бьёт соседа, но НЕ ХОДИТ (тотемы стационарны). ½
  - **NRD_Summon с IsTotem=1, затем `Ext.GetCharacter(g).Totem = false`** (поле записываемое): ИИ остаётся,
    персонаж двигается (CharacterMoveToPosition работает), в бою сам прошёл ~7 м и убил врага, пока герой пропускал ходы. ✅
    → ЭТО и есть механизм «армия дерётся сама». Портрет призыва у героя сохраняется (owner=true).
  - Союзный NPC во фракции героя (CharacterCreateAtPosition + SetFaction) — не проверен до конца (бой не стартовал из-за геометрии трюма); не нужен.
- Грабли теста: в трюме корабля враги за перилами не могут дойти и подвешивают ход; подсказки обучения («Понятно!») блокируют конец хода —
  в тестовом профиле их надо закрыть. Для боёв лучше Форт Радость (открытая местность).
- ⚠ Уточнение (этап 1): тотем у владельца может быть ТОЛЬКО ОДИН — новый NRD_Summon(IsTotem=1) убирает прежний.
  Флаг Totem=true, поставленный после призыва, ИИ НЕ включает (ход ждёт игрока).
  **Рабочий способ: NRD_Summon(IsTotem=0) + Osi.CharacterMakeNPC(summon)** — призыв остаётся призывом Монарха
  (owner=true, портрет), но ходит ИИ: в тесте тень сама прошла ~3 м и убила врага за 2.5 с. Ограничение — MaxSummons (SM_MONARCH +7).
- ИТОГ ЭТАПА 0 (исходный, до уточнения): тени = NRD_Summon(...IsTotem=1) + снять флаг Totem; облик = статус с Material (Necrofire по умолчанию).
  Осталось проверить: переходы между картами/актами и что тени не мешают диалогам.

## Журнал
- 2026-10-13: разведка, установка инструментов, бэкап. Следующий шаг — вертикальный срез: класс + «Извлечение тени» + «Теневое войско» + 1 книга у торговца.
- 2026-10-13: собран первый вариант целиком (9 навыков, 2 статуса, 9 книг, 8 предметов, 8 таблиц торговцев, Lua).
  `node tools/build.js` → `build/ShadowMonarch.pak` → копия в Documents\...\Mods. 38 КБ.
  - StatParser из LSLib 1.20 падает на DOS2-перечислениях (FormatException в LoadEnumerations) — валидировать в игре.
  - SE-логи: `DefEd\bin\ScriptExtenderSettings.json` (+ OsirisExtenderSettings.json на случай старого имени), LogDirectory = `logs\`.
    Свой лог мода: `Documents\...\Osiris Data\ShadowMonarch_log.txt` (Ext.SaveFile).
  - НЕ ПРОВЕРЕНО в игре: отображение имён (ключи lsb), NRD_Summon lifetime/лимит призывов, MySummon у теней,
    CharacterGiveReward на торговца, GetInventoryItems, уникальные предметы через ItemProgression*.

- 2026-10-13: ЭТАП 0 начат. Собрано, но не проверено в игре: тестовые статусы SM_LOOK_1..6 (Void, VoidWoken, Ghost, DjinnGhost, Necrofire, Chameleon), dev-команды look N / totem / ally / enemy / units. Находка: статус может давать навыки (Skills) и WeaponOverride — так делать типы теней. СЛЕДУЮЩИЙ ШАГ: профиль SMTest в меню игры, туда сейв из backups\after-test-saves, затем look 1..6 и totem/ally/enemy. ВНИМАНИЕ: Osiris Data\ShadowMonarch_dev.txt ещё лежит (мост включён) — удалить, если не тестируем.
