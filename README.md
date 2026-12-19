# Armlet Pro (Umbrella Dota 2)

Armlet Pro для Umbrella (Dota 2): умный автопорог-дополнение к встроенному Armlet Abuse для Armlet of Mordiggian и Sabatons of Mordiggian, учёт периодического и бонусного урона, защита ручного порога, настраиваемый HUD и автообновление.

Armlet Pro for Umbrella Dota 2: smart HP threshold add-on for built-in Armlet Abuse supporting Armlet of Mordiggian and Sabatons of Mordiggian, periodic and bonus attack damage tracking, manual threshold protection, customizable HUD, and built-in auto-updater.

Latest Version: **v1.0.0** (`279929` bytes, SHA-256 `D371C40B0B47`)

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

## What's New in v1.0.0 / Что нового в v1.0.0

### Русский
- Первый релиз Armlet Pro: умный автопорог-дополнение к встроенному Armlet Abuse (спасибо expmyhead за выложенный скрипт, взятый за основу)
- Добавлена поддержка сапог Sabatons of Mordiggian с общим расчётом порога и плавным переходом при сборке
- Улучшен расчёт автопорога: учёт периодического урона, бонусов с атак, уже выпущенных снарядов башен и героев, защиты к моменту попадания и фазы восстановления здоровья
- Надёжная защита ручного порога и гибкие границы (350-500 HP по умолчанию)
- Новый настраиваемый HUD: мини-плашка, 4 компоновки, 5 тем, полоса урона, таймлайн и запись последних 2 секунд до смерти в лог
- Встроено автообновление через 4 зеркала и защита от дубликатов файлов

### English
- Initial Armlet Pro release: smart auto-threshold add-on for built-in Armlet Abuse (thanks to expmyhead for sharing the base script)
- Added Sabatons of Mordiggian support with shared threshold calculation and smooth upgrade transition
- Improved auto-threshold math: periodic damage, attack bonus damage, incoming tower and hero projectiles, defenses at impact time, and HP recovery phases
- Reliable manual threshold protection and flexible bounds (350-500 HP by default)
- New customizable HUD: mini pill, 4 layouts, 5 themes, damage bar, hit timeline, and last 2 seconds before death log dump
- Built-in 4-mirror auto-updater and duplicate script guard
