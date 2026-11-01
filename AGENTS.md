# AGENTS.md – Shadow Sovereign (мод для Divinity: Original Sin 2 DE)

Правила проекта для AI-агентов. Источник правды по продукту и архитектуре – CLAUDE.md, состояние работ – CLAUDE_HANDOFF.md.
Работа в DeepSeek Harness (DSH) описана в docs/DSH.md.

## Команда агентов
В DSH роли ss-* установлены как пресеты плагина `@local/dsh-ss-agents` (панель агентов), их тела лежат в `.dsh/agents/`.
ss-orchestrator – главный, ss-scout – разведка, ss-dev – код, ss-lore – тексты, ss-qa – проверка, ss-ideas – идеи.
Менять роль только в `.dsh/agents/*.md`, затем `node tools/dshagents.js build` и `node tools/dshagents.js install`.

## Обязательные правила
- Навыки `.claude/skills` (dos2-*) – главный источник правил, читать перед работой по теме.
- Автономность: задачу доводить до конца, тесты в игре N/N, кадры смотреть глазами.
- Без длинных тире, только короткое «–»; новые тексты сразу ru и en; сгенерированные файлы руками не править.
- Коммит и push – только после проверки ss-qa и зелёных тестов.
