---
name: dos2-assets
description: Арт мода Shadow Sovereign – иконки навыков/статусов/книг (fal + iconcut + атлас), картинки страницы Nexus (галерея, обложка в стиле DaeronAira), исправление рисунков. Использовать, когда нужна новая иконка, картинка для Nexus или правка арта. Платные шаги – только с ценой и согласием пользователя.
---

# Арт

## Деньги (fal) – строго
Платные скрипты запускаются при загрузке. Проверять только `node --check`. Сначала назвать цену и что получится,
запускает **пользователь** (автоматический режим блокирует трату). Ключ FAL_KEY – в переменных Windows пользователя.
Цены: flux/dev ~$0.015 за 768², flux-pro ultra $0.06 за кадр, flux-pro fill $0.05/МП (чинить кусок 768² ≈ $0.03).
Пользователь умеет перерисовывать арт в ChatGPT (`nexus/gpt_prompts.md`) – бесплатная альтернатива, предложить.

## Иконки
- Промпт → `tools/iconprompts.js` (стиль крупного плана уже там) → `node tools/icongen.js <ключ>` (платно, пользователь)
  → `node tools/iconcut.js` (бесплатно: 64 px, маска ванильной иконки, листы `downloads/icons/sheet_*.png`)
  → выбор варианта в `src/Icons/choice.json` → `node tools/build.js` (атлас SMA_<ключ>).
- Навыки по имени записи, статусы через `statusKey` в iconprompts, книги – иконка навыка на обложке автоматически.
- Иконки вещей отложены до своих 3D-моделей (решение пользователя).

## Nexus
- Галерея: `powershell -File tools/nexusgallery.ps1` → `downloads/nexus/gallery/*.jpg` (шрифт Cinzel, панели, знак).
  Файл .ps1 – с UTF-8 BOM. Кадры из игры – `tools/nexusshots.sh`, `nexusshots2.sh`, `setshots.sh` (английский язык).
- Описание – `nexus/description_en.bbcode`, поля – `nexus/page_en.md`, как публиковать – `nexus/PUBLISH_GUIDE.md`.

## Проверка арта ИИ перед показом
Крупно (2–3x) каждую кисть/пальцы, лица, любые надписи и логотипы. Брак чинить кусочно: `tools/artfix.ps1 prep`
(вырезка + маска) → fill (artgen.js, ключи hand_*) → `artfix.ps1 paste`.
