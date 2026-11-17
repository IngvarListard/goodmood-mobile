# Происхождение визуальной концепции

- Файл: [references/goodmood-concept-v1.png](references/goodmood-concept-v1.png).
- Сгенерировано 2026-11-15 встроенным инструментом `image_gen`, без исходных изображений, с непрозрачным фоном. Точный ID модели инструмент не сообщил.
- 2026-11-16 пользователь принял направление как приемлемую основу; приоритет — удобство и приемлемый внешний вид. Это не утверждение каждого пикселя картинки.
- Вся информация в примере вымышлена. Изображение — образец для обсуждения, не готовый компонент приложения.

## Что сохраняем

Тёплый светлый фон, зелёное основное действие, спокойная типографика, три основные шкалы, свёрнутые дополнительные поля, история по дням с несколькими записями за день.

## Что уточняем при реализации

Точные токены и контраст, тёмную тему, альтернативный точный ввод шкал, начальное незаполненное состояние, поведение с клавиатурой и крупным текстом. Курсив заметок и плотные подписи всех делений не обязательны. Рабочие правила — в [DESIGN.md](../DESIGN.md).

## Исходный промпт

Ниже сохранён фактически отправленный текст. Он фиксирует замысел, но не гарантирует идентичный результат повторной генерации. Он не заменяет спецификацию: в нём нет всех правил валидации, сохранности и доступности.

```text
Use case: ui-mockup. Generate a polished high fidelity visual design exploration for GoodMood, an offline private mood journal Android Flutter Material 3 app, Russian UI. Deliver a landscape presentation with TWO large flat mobile app screens side by side, fully readable, no perspective, no hands, no physical phone bodies. Small understated heading above: "GoodMood" and subtitle "Личный дневник состояния". Editorial product design quality with warm ivory background, ink charcoal typography, muted forest green primary, subtle pale apricot and sage surfaces, restrained warm orange accents. Spacious but practical, sophisticated adult calm style, crisp real Russian typography with hierarchy. Avoid glossy gradients, excessive cards, gamification, streaks, charts, AI, accounts. Left screen: new entry. Top back arrow and "Новая запись", date chip "Сегодня, 15 ноября". Main title "Как ты сейчас?" small supportive text "Можно начать с трёх показателей". Three well-spaced accessible labeled scale controls, each separate thin track with 11 tick marks 0 through 10 and obvious thumb, large numeric current value: "Настроение" 6, "Энергия" 4, "Тревога" 3. Different subtle hues only to distinguish axes, no moral judgement of values. Exact small endpoint captions "0" and "10". Under scales a disclosure row "Дополнительные поля" with plus and short caption "Фокус, агрессия, сон". Then a small note input labeled "Заметка" with placeholder "Что хочется запомнить?" Large bottom forest green button "Сохранить запись". Right screen: history. Small brand GoodMood, heading "Дневник", subtle secondary text "Твои записи — в твоём ритме". Prominent small add button with plus "Новая запись". Day group "Сегодня, 15 ноября". Two lightweight entries on same day, times "18:40" and "09:15". First displays labeled compact values "Настроение 6", "Энергия 4", "Тревога 3" and note "После прогулки стало спокойнее." Second "Настроение 4", "Энергия 3", "Тревога 5" and note "Медленное утро. Дал себе время." Next group "Вчера, 14 ноября" and one entry with time "20:10", labeled values 5, 5, 4 and note "Тихий вечер дома." No invented aggregate scores. Minimal bottom navigation two items "Дневник" active and "Настройки". Design must feel feasible with standard Flutter widgets, ample tap areas, strong text contrast. Both screens same coherent system, 390x844 logical screen proportions. The overall image should focus on the interface with almost no external decoration. Synthetic sample content only.
```
