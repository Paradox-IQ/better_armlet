# Better Armlet (Umbrella Dota 2)

Better Armlet для Umbrella (Dota 2): умный автопорог для Armlet of Mordiggian и Sabatons of Mordiggian, учёт периодического и бонусного урона, защита ручного порога, настраиваемый HUD и автообновление.

Better Armlet for Umbrella Dota 2: smart HP threshold automation for Armlet of Mordiggian and Sabatons of Mordiggian, periodic and bonus attack damage tracking, manual threshold protection, customizable HUD, and built-in auto-updater.

Latest Version: **v1.0.0** (`279888` bytes, SHA-256 `717368469DE7`)

## Download / Скачать

- **Direct Download (Latest):** [`armlet_pro.lua`](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/armlet_pro.lua)
- **Changelog / История обновлений:** [`CHANGELOG.md` (RU + EN)](CHANGELOG.md)
- **Feature Guide / Описание функций:** [English (`FEATURES_EN.md`)](FEATURES_EN.md) | [Русский (`FEATURES.md`)](FEATURES.md)
- **Raw Mirror Fallback:** [`armlet_pro.lua` (raw)](https://raw.githubusercontent.com/Paradox-IQ/better_armlet/main/armlet_pro.lua)

---

## Quick Start / Быстрый старт

- **Menu / Меню:** `Miscellaneous -> In Game -> Armlet Abuse -> Armlet Pro`
- **RU:** Обязательно включите встроенный **Armlet Abuse** в Umbrella. Если стоит отдельный фикс `armlet.lua`, выключите его.
- **EN:** Keep Umbrella's built-in **Armlet Abuse** enabled. Turn off any separate `armlet.lua` fix if installed.

## Credits / Благодарность

- **RU:** Спасибо **expmyhead (по гофру)** за публикацию исходного `armlet_threshold.lua`. На базе этого скрипта собран `Better Armlet`.
- **EN:** Thanks to **expmyhead (по гофру)** for sharing the original `armlet_threshold.lua` script that served as the base for `Better Armlet`.

---

## What's New in v1.0.0 / Что нового в v1.0.0

### Русский
- Первый релиз Better Armlet на базе открытого armlet_threshold.lua (спасибо expmyhead за публикацию основы)
- Добавлена поддержка сапог Sabatons of Mordiggian с общим расчётом порога и плавным переходом при сборке
- Улучшен расчёт автопорога: учёт периодического урона, бонусов с атак, уже выпущенных снарядов башен и героев, защиты к моменту попадания и фазы восстановления здоровья
- Надёжная защита ручного порога и обнаружение конфликта со сторонним фиксом armlet.lua
- Новый настраиваемый HUD: мини-плашка, 4 компоновки, 5 тем, полоса урона, таймлайн и запись последних 2 секунд до смерти в лог
- Встроено автообновление через 4 зеркала и защита от дубликатов файлов

### English
- Initial Better Armlet release based on the open armlet_threshold.lua script (thanks to expmyhead for sharing the base)
- Added Sabatons of Mordiggian support with shared threshold calculation and smooth upgrade transition
- Improved auto-threshold math: periodic damage, attack bonus damage, incoming tower and hero projectiles, defenses at impact time, and HP recovery phases
- Reliable manual threshold protection and conflict detection for the separate armlet.lua fix
- New customizable HUD: mini pill, 4 layouts, 5 themes, damage bar, hit timeline, and last 2 seconds before death log dump
- Built-in 4-mirror auto-updater and duplicate script guard
