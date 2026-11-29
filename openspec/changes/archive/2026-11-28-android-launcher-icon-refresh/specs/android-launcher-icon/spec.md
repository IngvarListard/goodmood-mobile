# android-launcher-icon Specification

## Purpose

Обеспечить узнаваемое представление GoodMood в Android launcher без доступа к данным и без зависимости от сети.

## ADDED Requirements

### Requirement: Узнаваемый значок Android launcher

Android-приложение SHALL показывать в launcher утверждённый пользователем знак GoodMood. Adaptive foreground и background SHALL сохранять знак целым и узнаваемым при круговой и скруглённой прямоугольной масках. Запуск и отображение значка SHALL не требовать сети или новых разрешений.

#### Scenario: Круговая маска

- **WHEN** пользователь видит GoodMood в Android launcher с круговой маской
- **THEN** утверждённый знак виден целиком и узнаваем

#### Scenario: Прямоугольная маска

- **WHEN** пользователь видит GoodMood в Android launcher со скруглённой прямоугольной маской
- **THEN** утверждённый знак виден целиком и узнаваем

#### Scenario: Офлайн

- **WHEN** устройство не подключено к сети и пользователь открывает GoodMood через launcher
- **THEN** launcher показывает значок и запуск не требует подключения или новых разрешений

### Requirement: Совместимость launcher-вариантов

Приложение SHALL предоставлять legacy fallback для поддерживаемых старых версий Android и монохромный вариант для themed icons там, где Android и launcher поддерживают эту возможность.

#### Scenario: Старый Android

- **WHEN** приложение установлено на поддерживаемой старой версии Android без adaptive icons
- **THEN** launcher показывает узнаваемый legacy fallback

#### Scenario: Поддерживаемый themed launcher

- **WHEN** пользователь включает themed icons на поддерживающих их Android и launcher
- **THEN** launcher может отобразить предоставленный приложением монохромный знак

#### Scenario: Themed icons не поддерживаются

- **WHEN** Android или launcher не поддерживает themed icons
- **THEN** используется доступный обычный или legacy значок без требования поддержки themed icons
