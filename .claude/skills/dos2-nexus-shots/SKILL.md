---
name: dos2-nexus-shots
description: Кадры из игры для страницы Nexus мода Shadow Sovereign и сборка картинок галереи в фирменном стиле (Cinzel, наклонные панели с золотыми разделителями, знак DaeronAira). Использовать на «сделай картинки для Nexus», «покажи X в галерее», «пересними кадр». Бесплатно (без fal).
---

# Кадры и галерея Nexus

## 1. Снять (английская игра, полный размер)
- Сценарий – тест `nx_*` в `src/Lua/Server/Tests.lua` (образцы `nx_void`, `nx_kael`): поставить сцену (NxArmy –
  тени из трупов, NxBattle – бой), `t:Shot("имя")` для позы, `cur.castShots = { prefix = "..", [guid] = true }` –
  снимок **в момент применения навыка** этими существами.
- Запуск: `sh tools/nexusshots3.sh` (язык → English, `SHOT_SCALE=1 SHOT_ZOOM=900`, потом язык назад и игра закрыта).
  Только часть: `NX_TESTS=nx_kael SHOT_ZOOM=1500 sh tools/nexusshots3.sh`. Кадры – `shots/test_nx*.png` (1600×900).
- Зум камеры intest.sh делает колёсиком перед каждым снимком и уводит курсор на миникарту – иначе висит подсказка.
- Огромные существа (червь-бурильщик) закрывают кадр – не брать в сцену.

## 2. Выбрать
`powershell -File tools/montage.ps1 -Out shots/m.png -Cols 4 -Width 400 <png...>` → смотреть лист, лучшие открыть
целиком. Выбранные **скопировать** в `shots/nx3_<имя>.png` (test_* перезапишется следующим прогоном).

## 3. Собрать – `tools/nexusgallery.ps1` (файл с UTF-8 BOM; править через Edit, не через heredoc – бьются `\n` в путях)
- Стиль страниц 05–10: `Panels $g @(@('shots/x.png', @(x, y, w, h)), ...)` + `Shade-Top; Vignette; Shade-Bottom`,
  `Title`, `Text`, `Icon <ключ> x y size`, `Sigil`, `Save`.
- Обрезка кадра 1600×900: **y от 112 до 702** (ниже строки имени, выше плашки «…'s turn»), x – вокруг героя кадра,
  миникарта справа сверху (x > 1360) не должна попадать. 3 панели – `430×590`, 2 панели – `560×590`.
  Пользователь хочет **панели с разделителями** (как в старых), а не один цельный кадр.
- `powershell -File tools/nexusgallery.ps1` и `-NoText` → `downloads/nexus/gallery/*.jpg` и `gallery_notext/`.

## 4. Описание мода (About): баннеры, картинки разделов, гифки
Все файлы – `downloads/nexus/description/` (не коммитить), имена – как плейсхолдеры в `nexus/description_media.bbcode`.
- **Кадры:** тесты `nx_kinds nx_battle nx_muster nx_sets nx_merchant nx_unique` (конец Tests.lua, кадры `test_nxd_*`):
  `NX_PRE= NX_TESTS="nx_kinds nx_sets" sh tools/nexusshots3.sh` (английская игра, язык назад, игра закрыта). Сцена –
  чистый песок в RC_Main (NxReady ставит героя в `T.NxSpot`, по умолчанию 476,-26: в точке сейва кровь, гнездо, дерево).
  Камера сейва повёрнута (~80°): «к камере» у NxFaceCamera – прикидка, кадр всё равно смотреть.
  Имя героя в сейве русское и не меняется из Lua – в диалогах и окне торговли его обрезать кропом.
  Бой – отдельным прогоном с малым зумом (`SHOT_ZOOM=250`), иначе на кадрах одни враги крупно.
  Выбранные кадры – копией в `shots/nxd_*.png` (test_* перезапишутся следующим прогоном – копировать сразу).
- **Сборка:** `powershell -File tools/nexusbanners.ps1 [-Only b_army,p_kinds]` – баннеры 1200×150 (`Banner имя заголовок
  кадр кроп`: затемнённый кадр или фиолетовый фон, Cinzel, золотые линии и ромбы, знак DaeronAira мелко) и картинки
  1200×600 (`Picture` + `Panels` – наклонные панели с золотыми швами, `HSeam` – шов между рядами, `Caption`).
- **Гифки:** `sh tools/nexusgif.sh` – английская игра, тесты `nx_gif_bind nx_gif_ult nx_gif_aura` (`NX_GIFS=` – свой
  список, `BUILD=1` – сначала собрать), язык назад, игра закрыта, потом gif. `t:Rec(имя, сек, зум)` в тесте → строка
  REC → intest.sh зумит камеру, уводит курсор с окна (tools/gamerect.ps1 – клиентская область на экране) и пишет
  ffmpeg gdigrab 15 к/с (легче для видеокарты, см. dos2-gotchas DEVICE_HUNG) в `shots/rec_<имя>.mp4` фоном; тест продолжает через ~4–5,5 с – действовать сразу после Rec.
  ffmpeg – `FFMPEG` (по умолчанию `C:\Users\Daniil\ffmpeg\bin\ffmpeg.exe`, в репозиторий не класть).
  `sh tools/nexusgif.sh gif` – только перегнать (таблица GIFS в скрипте: начало, длина, кроп `w:h:x:y` кадра 1600×900 –
  те же правила обрезки, что у панелей), palettegen/paletteuse, 800 px 15 к/с; больше 5 МБ – сам уже/реже.
  `sh tools/nexusgif.sh frames` – 3 кадра каждой гифки в `shots/gifcheck_*.png`: смотреть глазами, брак – переснять.
  Куски подбирать по листу `sh tools/recsheet.sh <запись> [шаг]` (кадр раз в шаг секунд с временем). Удачную
  запись сохранить копией `shots/rec_<имя>_v2.mp4` и указать её в GIFS – следующий прогон перезапишет rec_<имя>.
  `t:Orbit(dx, шаги)` – медленный поворот камеры во время записи (аура).
- **Текст:** `node tools/nexusdesc.js` – `nexus/description_media.bbcode` + `nexus/media_urls.json` (имя → URL, заполняет
  пользователь после загрузки в Images мода) → `nexus/description_media_filled.bbcode`; нет URL – предупреждение, строка
  с [img] выкидывается.

## 5. Отдать
Показать картинки пользователю (SendUserFile), дать порядок в галерее и подписи Title/Description (английский,
без длинных тире). Загружает он сам – напомнить: под своим аккаунтом DaeronAira.
