# AGENTS.md – Shadow Sovereign (мод для Divinity: Original Sin 2 DE)

Правила проекта для AI-агентов. Источник правды по продукту и архитектуре – CLAUDE.md, состояние работ – CLAUDE_HANDOFF.md.
Работа в DeepSeek Harness (DSH) описана в docs/DSH.md, устройство разработки и её защита – в docs/ARCHITECTURE.md.

## Команда агентов
В DSH роли ss-* установлены как пресеты плагина `@local/dsh-ss-agents` (панель агентов), их тела лежат в `.dsh/agents/`.
ss-orchestrator – главный, ss-scout – разведка, ss-dev – код, ss-lore – тексты, ss-qa – проверка, ss-ideas – идеи.
Менять роль только в `.dsh/agents/*.md`, затем `node tools/dshagents.js build` и переустановить бандл в DSH
(`plugin_manager install_bundle`, target = `.dsh/bundle`); `node tools/dshagents.js check` ловит отставший бандл.

## Обязательные правила
- Навыки `.claude/skills` (dos2-*) – главный источник правил, читать перед работой по теме. Обычная сессия DSH видит
  их через сгенерированное зеркало `.dsh/skills`: править только `.claude/skills`, затем `node tools/dshskills.js build`.
- Автономность: задачу доводить до конца, тесты в игре N/N, кадры смотреть глазами.
- Стенд один: `sh tools/intest.sh` сам берёт замок `work/stand.lock`; второй прогон выходит с кодом 5 (осознанно – `STAND_FORCE=1`).
- Без длинных тире, только короткое «–»; новые тексты сразу ru и en; сгенерированные файлы руками не править.
- Коммит и push – только после проверки ss-qa и зелёных тестов; `node tests/run.js` проверяет и свежесть `.dsh`.
