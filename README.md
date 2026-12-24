# Armlet Pro (Umbrella Dota 2)

Armlet Pro для Umbrella (Dota 2): умный автопорог-дополнение к встроенному Armlet Abuse для Armlet of Mordiggian и Sabatons of Mordiggian, учёт периодического и бонусного урона, защита ручного порога, настраиваемый HUD и автообновление.

Armlet Pro for Umbrella Dota 2: smart HP threshold add-on for built-in Armlet Abuse supporting Armlet of Mordiggian and Sabatons of Mordiggian, periodic and bonus attack damage tracking, manual threshold protection, customizable HUD, and built-in auto-updater.

Latest Version: **v1.2.4** (`366983` bytes, SHA-256 `CBB8E200438B`)

## Download / Скачать

- **Direct Download (Latest):** [`armlet_pro.lua`](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/armlet_pro.lua)
- **Changelog / История обновлений:** [`CHANGELOG.md` (RU + EN)](CHANGELOG.md)
- **Feature Guide / Описание функций:** [English (`FEATURES_EN.md`)](FEATURES_EN.md) | [Русский (`FEATURES.md`)](FEATURES.md)
- **Raw Mirror Fallback:** [`armlet_pro.lua` (raw)](https://raw.githubusercontent.com/Paradox-IQ/better_armlet/main/armlet_pro.lua)

---

## Quick Start / Быстрый старт

- **Menu / Меню:** `Miscellaneous -> In Game -> Armlet Abuse -> Armlet Pro`
- **RU:** Включите **Абуз Армлета** на вкладке **Основной** и **Авто-порог** на вкладке **Armlet Pro**. Для сапога включите **Применять порог для Sabatons**.
- **EN:** Enable **Armlet Abuse** under **Main** and **Auto threshold** under **Armlet Pro**. For Sabatons, enable **Use HP Threshold for Sabatons**.

## Credits / Благодарность

- **RU:** Спасибо **expmyhead (по гофру)** за выложенный скрипт, взятый за основу для `Armlet Pro`.
- **EN:** Thanks to **expmyhead (по гофру)** for sharing the base script that `Armlet Pro` builds upon.

---

## What's New in v1.2.4 / Что нового в v1.2.4

### Русский
- Кнопки Что нового, Проверить / Обновить, ручное скачивание и ручная перезагрузка теперь работают прямо в демо-режиме и в матче без ошибки про главное меню
- Автоматические всплывающие окна и автоперезагрузка по-прежнему ждут выхода в лобби, а перед ручной перезагрузкой ползунок порога корректно освобождается
- Боевая логика, расчёт автопорога, настройки меню и HUD не изменялись

### English
- What's New, Check / Update, manual download, and manual reload now work directly in demo mode and in-game without the main-menu deferral message
- Automatic update popups and auto-reload still wait for the lobby, and manual reload cleanly releases the threshold slider first
- Combat logic, auto-threshold math, menu settings, and HUD remain unchanged
