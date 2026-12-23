# Armlet Pro (Umbrella Dota 2)

Armlet Pro для Umbrella (Dota 2): умный автопорог-дополнение к встроенному Armlet Abuse для Armlet of Mordiggian и Sabatons of Mordiggian, учёт периодического и бонусного урона, защита ручного порога, настраиваемый HUD и автообновление.

Armlet Pro for Umbrella Dota 2: smart HP threshold add-on for built-in Armlet Abuse supporting Armlet of Mordiggian and Sabatons of Mordiggian, periodic and bonus attack damage tracking, manual threshold protection, customizable HUD, and built-in auto-updater.

Latest Version: **v1.2.2** (`365056` bytes, SHA-256 `20D04CDBA71A`)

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

## What's New in v1.2.2 / Что нового в v1.2.2

### Русский
- Автообновление переведено на проверенную схему из Better Invoker: автоматическое сведение дубликатов, запасной путь записи scripts/armlet_pro.lua и надёжная замена файла на Windows
- Исправлены отказы при наличии второй копии в папке scripts и при нестандартном возврате flush/close
- На карточке при сбое теперь выводится короткий код причины для быстрой диагностики
- Боевая логика, расчёт автопорога, настройки меню и HUD не изменялись

### English
- Switched auto-updater to the proven Better Invoker pipeline: automatic duplicate consolidation, relative scripts/armlet_pro.lua fallback, and reliable Windows file replacement
- Fixed update failures when duplicate copies exist in scripts or when flush/close returns nil
- Update card now displays a short reason code on error for faster diagnostics
- Combat logic, auto-threshold math, menu settings, and HUD remain unchanged
