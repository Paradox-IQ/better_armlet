# Armlet Pro (Umbrella Dota 2)

Armlet Pro для Umbrella (Dota 2): умный автопорог-дополнение к встроенному Armlet Abuse для Armlet of Mordiggian и Sabatons of Mordiggian, учёт периодического и бонусного урона, защита ручного порога, настраиваемый HUD и автообновление.

Armlet Pro for Umbrella Dota 2: smart HP threshold add-on for built-in Armlet Abuse supporting Armlet of Mordiggian and Sabatons of Mordiggian, periodic and bonus attack damage tracking, manual threshold protection, customizable HUD, and built-in auto-updater.

Latest Version: **v1.1.0** (`315818` bytes, SHA-256 `7D0728C0802D`)

## Download / Скачать

- **Direct Download (Latest):** [`armlet_pro.lua`](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/armlet_pro.lua)
- **Changelog / История обновлений:** [`CHANGELOG.md` (RU + EN)](CHANGELOG.md)
- **Feature Guide / Описание функций:** [English (`FEATURES_EN.md`)](FEATURES_EN.md) | [Русский (`FEATURES.md`)](FEATURES.md)
- **Raw Mirror Fallback:** [`armlet_pro.lua` (raw)](https://raw.githubusercontent.com/Paradox-IQ/better_armlet/main/armlet_pro.lua)

---

## Quick Start / Быстрый старт

- **Menu / Меню:** `Miscellaneous -> In Game -> Armlet Abuse -> Armlet Pro`
- **RU:** Это дополнение-автопорог к встроенному **Armlet Abuse** в Umbrella. Встроенный модуль обязательно держите включённым.
- **EN:** This is an auto-threshold add-on for Umbrella's built-in **Armlet Abuse**. Keep the native module enabled.

## Credits / Благодарность

- **RU:** Спасибо **expmyhead (по гофру)** за выложенный скрипт, взятый за основу для `Armlet Pro`.
- **EN:** Thanks to **expmyhead (по гофру)** for sharing the base script that `Armlet Pro` builds upon.

---

## What's New in v1.1.0 / Что нового в v1.1.0

### Русский
- Переработан адаптивный автопорог: убран искусственный минимум 350 HP, теперь используется полный диапазон 200-500 HP с возвратом к 200 HP без угроз
- Алгоритм прогнозирует потерю HP с учетом текущего и максимального здоровья, регенерации, пинга, FPS, сопротивлений, барьеров и восстановления HP предметом
- Учитываются количество угроз, скорость атак, летящие снаряды, периодический и дополнительный урон, а также порядок одновременных попаданий
- Общая логика работает для всех героев, Armlet и Sabatons; ручные границы, ручной минимум и сохраненные настройки меню сохранены
- Прежняя формула по сумме урона доступна в режиме Базовый; в отладочный лог добавлено событие BUDGET для разбора решений

### English
- Reworked adaptive auto-threshold: removed the artificial 350 HP floor so Auto uses the full 200-500 HP range and returns to 200 HP when clear
- Forecasts HP loss using current and max HP, regeneration, latency, FPS, resistances, barriers, and active item HP recovery
- Accounts for threat count, attack speed, incoming projectiles, periodic and bonus attack damage, and the sequence of simultaneous hits
- Unified logic applies across all heroes for both Armlet and Sabatons while preserving custom limits, manual floors, and saved menu settings
- The previous damage-sum formula remains available in Basic mode; added BUDGET debug log entries for decision diagnostics
