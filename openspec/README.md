# GoodMood: продукт и план через OpenSpec

Это единственный актуальный источник требований и плана мобильного проекта. `../AGENTS.md` задаёт правила работы, `../SETUP.md` — окружение; корневые документы workspace — указатели, а не параллельный план.

## Как читать

1. [Решения и открытые gates](decisions.md): что утвердил пользователь, какие выводы аудита нельзя отменять и что ещё нельзя решать молча.
2. [План всего проекта](roadmap.md): фазы, зависимости, отложенные и исключённые возможности, definition of done.
3. [Источники и данные](source-inventory.md): 21 базовая область источника → мобильные спеки, требования и будущие тесты.
4. [49 архивных изменений](source-changes.md): по строке на каталог, с решением fold/adapt/superseded/excluded/defer и границами доказательств.
5. [MVP — offline-entries-history](changes/offline-entries-history/proposal.md): дневник и сохранность данных, пять delta-specs, дизайн, будущие проверки.
6. Дополнительные пакеты и их границы: [local-insights](changes/local-insights/proposal.md), [history-analysis-periods](changes/history-analysis-periods/proposal.md), [local-coping-notifications](changes/local-coping-notifications/proposal.md), [optional-ai-assistant](changes/optional-ai-assistant/proposal.md), [optional-encrypted-cloud-backup](changes/optional-encrypted-cloud-backup/proposal.md), [ios-release-validation](changes/ios-release-validation/proposal.md). Разрешения на отдельные этапы — в [решениях](decisions.md).
7. [Проверенный статус](verification.md): что реально запускалось, а что взято из прежних отчётов.
8. [Локальный OpenSpec 2 и Pi skills](tooling.md): установка, команды, безопасное обновление без изменения глобального профиля.

## Семантика статусов

- **Approved scope** — пользователь выбрал границу продукта письменно в сессии. Это не разрешение начинать кодирование.
- **Source-derived** — факт о старом web-продукте; он ограничивает перенос, но не является мобильным требованием.
- **Proposed / blocked** — спецификация описывает будущее; перечисленные gates (см. `decisions.md`) ещё требуют решения.
- **Deferred** — возможность в плане, но вне MVP и не разрешена к реализации.
- **Excluded** — функциональность не переносится; её личные исторические данные при этом не выбрасываются.
- **Implemented / verified** — только после кода, тестов, проверки на устройстве и review. Таких продуктовых возможностей сейчас нет: существует только проверенный Flutter-шаблон.

`changes/*/specs/` содержит планируемые требования (delta-формат `## ADDED Requirements`). Каталог `specs/` намеренно пуст: нельзя объявлять шаблон реализованным дневником и нельзя создавать «текущие» спеки без реализации. `isComplete`, зелёная валидация и наличие proposal/design/tasks доказывают только корректность документов.

Все `SHALL` в deferred changes условны: они задают критерии будущего изменения, если пользователь его разрешит. Они не расширяют MVP. Требования MVP тоже не означают разрешение на код: продуктовая реализация не авторизована (см. `decisions.md`, D11).

Старый web-проект неизменяем и не предписывает Flutter HTTP, htmx, CSS, серверную авторизацию, NAS или браузерный push. Переносить нужно поведение и данные, а не механику.
