# Локальный OpenSpec 2

## Установка

CLI закреплён как devDependency `@fission-ai/openspec: 2.0.0` в `../package.json`; точное дерево зависимостей — `../package-lock.json`. Это инструменты документации, не JavaScript-runtime Flutter-приложения. Требуется Node.js >=22.12.0; проверено на Node 26.13.1 / npm 11.20.0.

Из `goodmood-mobile/`:

```sh
npm ci --ignore-scripts --no-audit --no-fund
npm run openspec -- version
npm run spec:validate
npm run openspec -- list
npm run openspec -- status --change offline-entries-history
npm run openspec -- validate offline-entries-history --strict --no-interactive
```

`npm run` использует локальный бинарник. Ожидаемая версия: `OpenSpec 2.0.0 (project)`. Простая команда `openspec` из shell всё ещё может запускать глобальный CLI другой версии (на 2026-11-28 — 2.2.0): не используйте её для воспроизводимых проверок проекта. `node_modules/` не включается в Git.

## Pi и OpenCode skills

OpenSpec 2 создал шесть project-local skills в `.agents/skills/` (относительно корня мобильного проекта): `openspec-propose`, `openspec-explore`, `openspec-apply-change`, `openspec-update-change`, `openspec-sync-specs`, `openspec-archive-change`. В новой сессии из мобильного проекта инструменты агента могут обнаружить эти skills; в уже открытой workspace-сессии автоматическое обнаружение не проверялось. OpenCode 2.4.2 читает тот же каталог `.agents/skills` через compatibility discovery; для native discovery в проекте добавлен symlink `.opencode/skills -> ../.agents/skills`. Для сессии из корня `goodmood-workspace` добавлен symlink `goodmood-workspace/.opencode/skills -> goodmood-mobile/.agents/skills`. Копий skills нет; проверено через `/api/skill` и фактическую загрузку skill в OpenCode-агенте.

Старые `/opsx:*` заменены skills `/openspec-*`. В OpenCode skill загружается упоминанием `@openspec-propose` (или выбирается моделью по описанию). Из корня workspace также доступны слэш-команды `/openspec-propose`, `/openspec-explore`, `/openspec-apply-change`, `/openspec-update-change`, `/openspec-sync-specs`, `/openspec-archive-change` через `goodmood-workspace/.opencode/command/`; каждая загружает соответствующий skill. Наличие apply/sync/archive не разрешает реализацию, sync или архивирование непроверенного продукта: действуют [решения](decisions.md) и [статусы](README.md).

Инициализация выполнена локальным CLI с `init --tools pi,opencode --profile core --no-animation`. Маркер `.agents/skills/.openspec-target` содержит `opencode` и `pi`, поэтому `openspec update` поддерживает оба хоста. `HOME` и XDG-каталоги **только этого процесса** направлялись во временный каталог `/tmp`, чтобы не менять глобальный профиль пользователя. Существующий `openspec/config.yaml` и тексты skills не изменились (проверено SHA-256 до/после).

## Обновление

Сначала проверить официальный стабильный релиз и release notes, затем явно обновить exact devDependency и lockfile, перепроверить все изменения и ссылки. Не подменять фиксированную версию плавающим `latest` в manifest.

`update --dry-run` полезен для просмотра плана. **Не запускать `update --force` автоматически:** в этой среде предпросмотр предложил удаление старых OpenSpec prompts из глобального `~/.codex/prompts/`. Они не удалены, глобальная установка и конфигурация не изменялись. Последующие init/update тоже необходимо проверять на выход за границы проекта.

В 2.0 изменились расположение skills и команды агента; существующие proposal/design/tasks/delta-specs проходят строгую валидацию без структурной миграции. Это не доказывает смысловую полноту или реализацию.

Официальные источники: [релиз 2.0.0](https://github.com/Fission-AI/OpenSpec/releases/tag/v2.0.0), [upgrade guide](https://openspec.dev/docs/upgrade-to-2), [установка](https://openspec.dev/docs/installation). Официальная инструкция прежде всего описывает установку CLI на машину; локальная npm devDependency — выбранный для этого проекта воспроизводимый способ, фактически проверенный командами выше.

Запускайте **новую** сессию Pi из `goodmood-mobile/`: родительская сессия не ищет skills во вложенных каталогах. Не переносите и не дублируйте skills; текущую сессию с родительским cwd не менять. Project trust может потребоваться отдельно; автоматически его не менять. Остановленное ранее смысловое ревью остаётся незавершённым.
