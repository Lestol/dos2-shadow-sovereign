---
name: dos2-test
description: Проверка мода Shadow Sovereign – сборка с тестами, тесты в игре (Tests.lua + intest.sh), разовый Lua в запущенной игре, скриншот окна, английская версия, закрытие игры. Использовать для любой проверки изменений мода, воспроизведения бага и снимков из игры.
---

# Проверка мода

Репо: `/c/Users/Daniil/Desktop/DOS2_ShadowMonarch`. Пользователь не любит долгие ожидания: не перезапускать игру без
пересборки, не ставить sleep наугад, закрывать игру сразу после проверки.

## 1. Сборка (быстро, без игры)
```bash
node tools/build.js 2>&1 | tail -5        # генерация → lint → tests/run.js → pak → установка в Mods
```
Пока игра запущена, pak заблокирован: `BUILD=1` у intest.sh сам закроет игру и соберёт. Сборка должна писать
`all checks passed`; строка `english: N strings untranslated` печатается, только если N > 0 – её нет = всё переведено.

## 2. Тест в игре – основной путь
```bash
sh tools/intest.sh <тест> [тест...]        # без имени – все; переиспользует запущенную игру
BUILD=1 sh tools/intest.sh <тест>           # закрыть игру, собрать, запустить, прогнать
CLOSE=1 sh tools/intest.sh <тест>           # закрыть игру и вернуть настройки после
Бои и места сюжета – тест на настоящей карте, пример `tools/act2test.sh` (BUILD=1, CLOSE=1 как у intest.sh).
sh tools/reloadtest.sh <A> <B>              # тест через загрузку: A → F5 → F8 → B → F5 (keep_reload_a keep_reload_b)
sh tools/regress.sh                         # ПОЛНАЯ проверка: 20 тестов в правильном порядке, свежая игра, сводка FAIL
                                            # и ошибок Lua из лога. Перед каждым коммитом готовой фичи и перед релизом.
```
Код выхода 0/1/2 (ок / провал / игра не поднялась). Список тестов: `node .claude/skills/dos2-map/map.js --list tests`.
Новый баг → сначала тест в `src/Lua/Server/Tests.lua`, который его ловит (T.Add, помощники t:Level/t:Gear/t:Equip/
t:Spawn/t:Fight/t:Attack/t:Until/t:Check/t:Need/t:Shot/t:AtEnd (вернуть настройки сейва в конце теста, даже после Need) – смотреть их через dos2-map), потом исправление.

## 3. Разовый Lua (разведка, не проверка)
```bash
sh tools/gamestart.sh                                   # ~100 с; если игра уже идёт – мгновенно
sh tools/cmd.sh "lua local h=Osi.CharacterGetHostCharacter() return tostring(Osi.CharacterGetLevel(h))" 3
```
Длинный Lua – в файл-скрипт `tools/*.sh` (как setshots.sh), а не в одну огромную строку bash: кавычки и `rm`-похожие
слова ломают команду или блокируются проверкой безопасности. Лог мода:
`$USERPROFILE/Documents/Larian Studios/Divinity Original Sin 2 Definitive Edition/Osiris Data/ShadowSovereign_log.txt`
(перезаписывается при загрузке сейва – искать по времени, не по номеру строки).

## 4. Скриншот и управление
```bash
powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 shots/x.png [-Scale 0.5]   # только окно игры
powershell -NoProfile -ExecutionPolicy Bypass -File tools/drive.ps1 focus "click 800 450" "key 0x1B"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/montage.ps1 -Out shots/m.png -Cols 4 -Width 400 <png...>
powershell -NoProfile -ExecutionPolicy Bypass -File tools/camrot.ps1 -Dx 600   # повернуть камеру (средняя кнопка, ~90°)
```
Кадры мест (торговцы и др.) – пошагово `sh tools/merchantshots.sh start|go|visit|rot|zoom|hover|shot|map|stop`:
английский интерфейс, туман войны снят (`Osi.ShroudRender(0)`), карта отдалена колесом. Каждый кадр смотреть:
загородило – повернуть камеру; торговец должен смотреть в камеру (CharacterLookAt на героя со стороны камеры, потом
герой в сторону); навести курсор – табличка с именем сверху. Готовые кадры для ответов игрокам – `downloads/nexus/merchants/`.
Свёрнутое окно shot.ps1 разворачивает сам; кадр не вышел – код не 0, старый файл удалён, intest пишет `FAIL shot <имя>`.
Никогда не снимать весь экран (CopyFromScreen захватывал окна пользователя). Esc при закрытом окне открывает меню паузы.
Камера не приближается колесом, пока открыт диалог.

## 5. Английская версия игры
**Всегда оба языка (решение пользователя 2026-10-23):** любой новый или изменённый видимый текст (подсказки, статусы,
реплики, диалоги, журнал, окна) проверяется кадром в русской И в английской игре; «0 untranslated» в сборке – не проверка.
Язык – `…/Divinity Original Sin 2/DefEd/Data/Localization/language.lsx` (Value Russian/English). Перед сменой – копия в
`backups/`, после – вернуть Russian. Готовый пример: начало `tools/nexusshots.sh`. Подсказки статусов (наведение на значок у портрета) – `SLOTS=172 sh tools/tipshots.sh <ru|en> СТАТУС...` → `shots/tip_<язык>_<СТАТУС>_172.png`.

## 6. Закрыть (всегда после проверки)
```bash
taskkill //IM EoCApp.exe //F >/dev/null 2>&1; powershell -NoProfile -ExecutionPolicy Bypass -File tools/testenv.ps1 off >/dev/null
```
Профиль игры – SMTest (не Mistres). Все скрипты (intest, regress, act2test, demofights) грузят ПОСЛЕДНИЙ сейв профиля
(«Продолжить»); с 2026-10-23 это чистый QuickSave на Берегу Жнеца, герой в 25 м к западу от гнезда (RC_Main).
Сейв засорился (бой при загрузке, существа гнезда, сильное войско) – `BUILD=1 CLOSE=1 sh tools/cleansave.sh`: бэкап
сейвов в backups/, тест clean_save (удаляет остатки, герой 13 ур., войско до 6 обычных теней, гнездо «готово»), F5, F8, clean_check,
старые сейвы остаются (Steam Cloud возвращает вынесенные), чистый – новейший. act2test.sh и demofights.sh сами зовут
cleansave.sh в конце (их F5 и автосейвы переходов иначе стали бы последними). Остатки тестов удаляются сами (Tests.lua
SweepMade в конце теста, строка «test leftovers deleted: N»).
