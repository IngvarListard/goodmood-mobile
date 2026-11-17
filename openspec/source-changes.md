# 49 архивных изменений → решения и целевые способности

Каждая строка — один каталог `openspec/changes/archive/<date>-<name>/` источника. Решение: **fold** (исход включается в требование), **adapt** (переносится смысл, не механика), **superseded** (заменён более поздним изменением источника), **excluded** (не переносится), **defer** (отложенный пакет). «Дельты» читаны полностью для 46 изменений; у №36, 43, 45 читаны только `design.md`/`tasks.md`, поэтому их формулировки не считаются доказанными — так и отмечено.

| # | Изменение | Что меняло (по аудиту) | Решение | Цель |
| --- | --- | --- | --- | --- |
| 1 | 2026-08-03-database-setup | SQLite-компонент, миграции при старте, `schema_migrations` | fold | `offline-entries` «Локальная SQLite и миграции» |
| 2 | 2026-08-03-setup-skeleton | HTTP-сервер, health-check, lifecycle | excluded (ops); adapt (lifecycle) | `roadmap.md` DoD |
| 3 | 2026-08-04-add-entries-api | POST/GET записей, валидация, 201/400 | fold ядро; excluded HTTP | `offline-entries` |
| 4 | 2026-08-04-add-entries-schema | таблица `entries`, `date` ≠ `created_at` | fold | `offline-entries` «Запись на выбранную дату» |
| 5 | 2026-08-04-add-entries-ui | список, добавление, пустое состояние | fold | `offline-entries` «История по дням» |
| 6 | 2026-08-11-navigation-interactions | навигация-ссылки, нижний бар, safe-area | adapt | `app-preferences` «Оболочка» |
| 7 | 2026-08-11-navigation-skeleton | layout, sidebar/bottom bar | adapt | `app-preferences` «Оболочка» |
| 8 | 2026-08-19-add-mobile-entry-form | обязательные 0–10, необязательные поля, NULL вместо 0 | fold | `offline-entries` «Ядро и необязательные значения» |
| 9 | 2026-08-21-add-medications | реестр, логи приёма, история доз, связи по дате | excluded (функция); fold (данные) | `data-portability` «Архив медикаментов» |
| 10 | 2026-08-22-add-mood-states-rose | радар, 6 меток, оверрайд, `state_period_id` | superseded (радар); defer (UI меток, периоды); fold (данные) | `state-periods`, `data-portability` |
| 11 | 2026-08-23-add-coping-channels | слоты уведомлений, soft mode, no-pressure | defer; принцип no-pressure → fold | `local-reminders`, `local-coping` |
| 12 | 2026-08-23-add-insights-artefact | советы себе, категории, мягкий `entry_id`, молчание | defer (UI); fold (архив) | `local-insights`, `data-portability` |
| 13 | 2026-08-24-add-ai-chat-and-periods | AI-чат, crisis-словарь, периоды состояния | defer + gate G18 | `ai-assistant`, `state-periods` |
| 14 | 2026-08-24-add-ai-correlations | `ai_findings`, корреляции, уверенность, фидбек | defer; fold (архив полей) | `ai-assistant`, `data-portability` |
| 15 | 2026-08-24-add-ai-episode-warning | предупреждение эпизода, порог 0.75, opt-in | defer + safety gate G18 | `ai-assistant` |
| 16 | 2026-08-29-add-readme-and-update-agents | README/AGENTS источника, env, обзор фич | excluded как требования | `source-inventory.md` |
| 17 | 2026-08-29-add-users-auth-i18n | users, вход, роли, scoping, RU/EN, плюрализация | excluded (auth); fold (i18n, владение) | `app-preferences`, `data-portability` |
| 18 | 2026-08-29-arch-update | слои db/routes/views/domains, направление зависимостей | adapt | `roadmap.md` DoD |
| 19 | 2026-08-29-fix-slot-compare-and-chat-silence | сбой чата: сообщение сохраняется, фолбэк не в БД | defer (поведение); не удалять историю (C5) | `ai-assistant` «Чат переживает сбой» |
| 20 | 2026-08-29-merge-entries-domain | слияние 6 доменов без смены поведения | fold | `offline-entries` |
| 21 | 2026-08-29-merge-platform-and-shell | слияние platform/shell | fold/adapt | `offline-entries`, `app-preferences` |
| 22 | 2026-08-29-merge-users-auth | слияние auth-доменов | excluded | `decisions.md` C3 |
| 23 | 2026-08-29-migrate-hiccup2-api | экранирование пользовательского текста | adapt | `offline-entries` «Текст как текст» |
| 24 | 2026-08-29-product-vision | «гипотезы» продукта, фазы, OQ | source-derived; defer | `roadmap.md`, gates |
| 25 | 2026-08-29-update-conventions | Clojure/htmx-конвенции для агентов | excluded | `../AGENTS.md` |
| 26 | 2026-09-01-design-polish | контраст, тап-таргет 44px, бейджи | adapt | `app-preferences` (gate G22) |
| 27 | 2026-09-04-redesign-check-in | шаблоны, слайдеры 0–10, аккордеон опций | fold (слайдеры, опции); defer (шаблоны, soft mode) | `offline-entries` |
| 28 | 2026-09-04-redesign-feed | группировка по дням, точка дня, меню записи | fold; defer (инсайты/баннеры) | `offline-entries`, `entry-trash` |
| 29 | 2026-09-04-redesign-insight-form | визуальный слой формы совета | defer (референс) | `local-insights` design |
| 30 | 2026-09-04-redesign-tokens | тёмная палитра, семантические цвета | adapt | `app-preferences` «Тема» |
| 31 | 2026-09-06-add-js-radar-chart | радар на Chart.js CDN | superseded + excluded | `history-analysis` (радар отменён) |
| 32 | 2026-09-06-add-mobile-page-shell | одна колонка, safe-area, `min-h-dvh` | adapt | `app-preferences` «Оболочка» |
| 33 | 2026-09-08-redesign-feed-assistant | чат в bottom-sheet, дисклеймер-строка | defer | `ai-assistant` |
| 34 | 2026-09-09-add-synology-deploy | NAS/контейнер, путь БД, приватность бэкапа | excluded (ops); fold (приватность) | `privacy-backup` |
| 35 | 2026-09-11-add-chat-sessions | сессии чата, «новый чат», раздельное хранение | defer; fold (`session_id` в архиве) | `ai-assistant`, `data-portability` |
| 36 | 2026-09-11-add-entries-crud | правка/удаление записи из ленты (только design/tasks) | fold (история, корзина) — доказательство ограничено | `offline-entries`, `entry-trash` |
| 37 | 2026-09-11-add-period-radar | агрегаты за день/неделю/30 дней, «свежесть» | source-only; superseded графиком | `history-analysis` (gate G21) |
| 38 | 2026-09-11-add-pwa-push | PWA, service worker, подписки, серверный шедулер | excluded (транспорт); fold (снимок настроек) | `local-reminders`, `data-portability` |
| 39 | 2026-09-11-add-theme-switcher | system/light/dark, сохранение, без вспышки | fold | `app-preferences` «Тема» |
| 40 | 2026-09-11-cut-overengineering-debt | удаление мёртвого кода, зависимости | adapt | `roadmap.md` DoD |
| 41 | 2026-09-11-fix-mobile-ux-pass | оптимистичная отправка чата, уверенность без заглушек, FAB, фокус-слайдер, 5 пунктов навигации | defer (AI); fold (фокус, literal-текст); набор навигации — gate | `ai-assistant`, `app-preferences` |
| 42 | 2026-09-12-add-entry-date-picker | выбор даты, будущее запрещено, предел 30 дней | fold (без предела) | `offline-entries` «Запись на выбранную дату» |
| 43 | 2026-09-18-sleep-duration-input | сон часы+минуты, шаг 15 (только tasks) | source-derived предложение; хранение lossless | `offline-entries` (gate G14) |
| 44 | 2026-09-24-add-aggression-axis | `aggression` nullable 0–10, обратная полярность | fold | `offline-entries` «Ядро и необязательные значения» |
| 45 | 2026-09-24-entry-actions-from-feed | правка/удаление из ленты (только design/tasks) | fold (история, корзина) — доказательство ограничено | `offline-entries`, `entry-trash` |
| 46 | 2026-09-24-feed-pagination | единица — день, первое окно 7 дней | fold (атомарность дня); excluded (размеры окон) | `offline-entries` «История по дням» |
| 47 | 2026-09-24-fix-horizontal-overflow | длинный текст не расширяет колонку, данные не усекаются | fold как требование, не багфикс-задача | `offline-entries` «Длинный текст» |
| 48 | 2026-09-24-fix-push-subscription | лишние ключи подписки игнорируются, идемпотентное включение | excluded (транспорт); урок C11 | `data-portability` (C6/C11) |
| 49 | 2026-09-24-replace-radar-with-time-chart | радар удалён, линейный график, средние по дню, составная линия | superseded (радар); defer (график); source-only (формула) | `history-analysis` (gate G21) |

## Как читать решения

- **Bugfix-исходы не создают отдельных задач.** «Длинный текст», «сон 7.2», «чат не молчит», «фолбэк не в БД» стали условиями приёмочных сценариев соответствующих способностей.
- **Superseded не значит «забыть».** Радар отменён владельцем источника; его данные и оси остаются в архиве, UI графиков отложен.
- **Excluded не значит «удалить данные».** Медикаменты, чат, уведомления, периоды и AI-находки входят в защищённый читаемый архив (D6, C12).
- **Defer не значит «не нужно».** Каждый отложенный пакет имеет proposal/design/tasks/spec, но все задачи не отмечены и требуют разрешения.
