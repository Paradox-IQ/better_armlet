# Armlet Pro (Umbrella Dota 2)

Armlet Pro для Umbrella (Dota 2): умный автопорог-дополнение к встроенному Armlet Abuse для Armlet of Mordiggian и Sabatons of Mordiggian, учёт периодического и бонусного урона, защита ручного порога, настраиваемый HUD и автообновление.

Armlet Pro for Umbrella Dota 2: smart HP threshold add-on for built-in Armlet Abuse supporting Armlet of Mordiggian and Sabatons of Mordiggian, periodic and bonus attack damage tracking, manual threshold protection, customizable HUD, and built-in auto-updater.

Latest Version: **v1.2.1** (`358485` bytes, SHA-256 `FD3B789D4536`)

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

## What's New in v1.2.1 / Что нового в v1.2.1

### Русский
- Исправлено автообновление на Windows: после проверки резервной копии скрипт теперь корректно заменяет текущий файл с запасной записью и откатом при ошибке
- Проверка скачанного файла больше не срывается, если функция load недоступна в песочнице клиента
- Улучшен поиск пути к файлу скрипта при установке обновления, включая пути с кириллицей и обновление единственной переименованной копии
- Боевая логика, расчёт автопорога, настройки меню и HUD сохранены без изменений

### English
- Fixed auto-updater on Windows: after verifying the backup copy, the script now replaces the active file properly with direct-write fallback and rollback on error
- Downloaded script verification no longer fails when load is unavailable in the client sandbox
- Improved target script path resolution during updates, including non-ASCII Windows paths and updating a single renamed copy
- Combat logic, auto-threshold calculations, menu settings, and HUD remain unchanged
