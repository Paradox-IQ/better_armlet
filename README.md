# Armlet Pro (Umbrella Dota 2)

Armlet Pro для Umbrella (Dota 2): умный автопорог-дополнение к встроенному Armlet Abuse для Armlet of Mordiggian и Sabatons of Mordiggian, учёт периодического и бонусного урона, защита ручного порога, настраиваемый HUD и автообновление.

Armlet Pro for Umbrella Dota 2: smart HP threshold add-on for built-in Armlet Abuse supporting Armlet of Mordiggian and Sabatons of Mordiggian, periodic and bonus attack damage tracking, manual threshold protection, customizable HUD, and built-in auto-updater.

Latest Version: **v1.0.2** (`308363` bytes, SHA-256 `5C165BE20FD8`)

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

## What's New in v1.0.2 / Что нового в v1.0.2

### Русский
- Исправлено зависание состояния неизвестного HP после сброса, плашка больше не залипает с ложным предупреждением
- Добавлена автоматическая повторная синхронизация после изменения максимального HP, покупки предметов, повышения уровня и воскрешения
- Исправлено распознавание различных последовательностей шагов восстановления HP у Armlet
- Улучшена обработка долго выключенного Armlet или Sabatons и прерванных циклов восстановления
- Убраны лишние предупреждения HUD: подсказка об уточнении HP показывается только перед актуальным ударом, в отладку добавлена диагностика HP_SYNC
- Общая логика работает для всех героев, Armlet и Sabatons; формула автопорога, настройки меню и оформление сохранены

### English
- Fixed stuck reset HP unknown state so the status pill no longer hangs on a false warning
- Added automatic resynchronization after max HP changes, item purchases, level-ups, and respawns
- Fixed recognition of different Armlet HP recovery step sequences
- Improved handling of prolonged toggled-off Armlet or Sabatons and interrupted recovery cycles
- Removed false HUD warnings: the toggle HP notice now appears only before a relevant incoming hit, and HP_SYNC diagnostics were added to debug logs
- Unified logic applies across all heroes for both Armlet and Sabatons while preserving threshold math, menu settings, and styling
