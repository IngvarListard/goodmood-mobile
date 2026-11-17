# Источники: 21 область → мобильные спеки

Источник: `goodmood-web` (логическое имя); доступный путь `/home/igaar/Documents/projects/goodmood`, подтверждён пользователем. Базовая ревизия `c9d8e04d77cf63aa5ac05b45e5d9734a261d5802` — проверена предыдущим агентом при инвентаризации, не в этой сессии. Источник только для чтения. Инвентарь — это карта путей и решений, а не утверждения о коде: аудит читал тексты `openspec/specs/**` и delta-спеки архивных изменений; `design.md`/`tasks.md` читаны не для всех 49 изменений (см. `source-changes.md`).

## Пути источника

`openspec/specs/<domain>/spec.md` — базовые спеки; `openspec/changes/archive/<date>-<name>/specs/<capability>/spec.md` — дельты. Мобильные пути указаны относительно `openspec/`.

## Карта областей

| # | Область источника | Мобильная спека и требования | Будущий слой тестов |
| --- | --- | --- | --- |
| 1 | `entries` | `changes/offline-entries-history/specs/offline-entries`: «Запись на выбранную дату», «Ядро и необязательные значения», «Правка без потери данных»; `history-analysis`: «Средние по осям за период» (deferred) | unit (валидация, NULL), widget, integration (SQLite) |
| 2 | `entries-crud` | `offline-entries`: «История по дням», «Правка без потери данных»; `entry-trash`: «Корзина вместо немедленного удаления» | widget + integration (перезапуск) |
| 3 | `feed-timeline` | `offline-entries`: «История по дням», «Длинный текст не ломает вёрстку» | widget (RU/EN × темы), integration (догрузка дня) |
| 4 | `insights` | `changes/local-insights/specs/local-insights`: «Свой контекст и совет», «Тишина вместо придуманного совета»; архив — `data-portability`: «Читаемый архив с отношениями» | unit (сопоставление), widget, roundtrip |
| 5 | `medications` | Функция исключена: `roadmap.md`. Данные — `data-portability`: «Архив сохраняет исторические данные медикаментов» | roundtrip; отсутствие UI — widget |
| 6 | `coping-channels` | `local-coping`/`local-reminders` (deferred): «Ценность, а не укор», «Идемпотентная настройка»; снимки настроек — `data-portability` | unit (дедупликация), integration (разрешение ОС) |
| 7 | `insight-form-visual` | `local-insights` design-референс (не требование) | widget (форма совета) |
| 8 | `ai-assistant` | `changes/optional-ai-assistant/specs/ai-assistant` (deferred); архив чата — `data-portability` | roundtrip сессий; отсутствие сети — integration |
| 9 | `assistant-modal` | `ai-assistant`: «Согласие на функцию», «Чат переживает сбой» (deferred) | widget (модалка), unit (фолбэк) |
| 10 | `ui-shell` | `app-preferences`: «Оболочка и одна контентная колонка», «Тема»; `offline-entries`: «Длинный текст не ломает вёрстку» | widget (320/360dp), golden |
| 11 | `design-tokens` | `app-preferences`: «Тема и доступность» (48dp — предложение, gate G22) | widget (размер тапа, контраст) |
| 12 | `i18n` | `app-preferences`: «Полные RU/EN строки», «Смена языка не меняет данные» | unit (плюрализация), widget |
| 13 | `theme-switching` | `app-preferences`: «Тема» (system/light/dark — gate G12) | widget; integration (перезапуск) |
| 14 | `check-in-form-visual` | `offline-entries`: «Ядро и необязательные значения», «Очистка только выбранного поля» | widget (слайдеры, аккордеон), unit |
| 15 | `users-auth` | Функция исключена; владение как провенанс: `data-portability`: «Провенанс и связи», «Граница выбранного владельца» | roundtrip провенанса; отсутствие auth-полей |
| 16 | `platform` | `offline-entries`: «Локальная SQLite и миграции»; `privacy-backup`: «Без медицинских данных в логах» | migration-тесты (пустая/предыдущая схема) |
| 17 | `deployment` | `privacy-backup`: «Согласованный снимок», «Проверка перед заменой» | roundtrip, откат при сбое |
| 18 | `dev-env` | `verification.md` (тестовые уровни); запрет логов с данными — `privacy-backup` | конфигурация тестовой среды |
| 19 | `seed-data` | Не утверждено: демо-данные в реальном дневнике запрещены без отдельного решения | widget (пустое состояние) |
| 20 | `codebase-cleanup` | `roadmap.md`: definition of done; отсутствие мёртвых заглушек | analyze, review |
| 21 | `pwa` | Браузерный push исключён (`roadmap.md`); предпочтения уведомлений — `local-reminders` (deferred), архив — `data-portability` | отсутствие service worker; unit настроек |

## Утверждённое против source-derived

- **Утверждено пользователем:** D1–D12 в `decisions.md` (поля, дата, корзина, импорт/архив, бэкап, исключения).
- **Выведено из источника и не утверждено как новое требование:** лимит заметки 500, сон 0–24 с шагом 15 минут, 30-дневный лимит даты, шаблоны утро/день/вечер/событие, soft-mode, 6 меток состояния как UI, `activity`/`effect`, составная формула аналитики, crisis-словарь, 44px тап-таргет.
- **Противоречия источника:** 4 против 5 пунктов навигации; «фокус в ядре» против «фокус опционален»; метка пересчитывается ретроактивно против замороженного оверрайда; сброс `state_label` при правке осей против требования сохранности. Разрешение — `decisions.md` (C1–C3) и gates.

## Ограничения доказательств

- Прочитаны все базовые и все delta-тексты девяти bounded-батчей и три ранее прочитанных изменения; не все `design.md`/`tasks.md` (аудит их не требовал).
- Выводы относятся к спецификациям, а не к фактическому поведению legacy-кода: перед реализацией проверять код, миграции и реальные данные нельзя — только схему.
- Секреты, `.env`, БД, дампы, экспорты и учётные данные источника не читались и не должны читаться; `AGENTS.md` источника не копируется.
