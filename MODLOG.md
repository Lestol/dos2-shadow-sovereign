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

## Журнал
- 2026-10-13: разведка, установка инструментов, бэкап. Следующий шаг — вертикальный срез: класс + «Извлечение тени» + «Теневое войско» + 1 книга у торговца.
