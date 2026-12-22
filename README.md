# Armlet Pro (Umbrella Dota 2)

Armlet Pro для Umbrella (Dota 2): умный автопорог-дополнение к встроенному Armlet Abuse для Armlet of Mordiggian и Sabatons of Mordiggian, учёт периодического и бонусного урона, защита ручного порога, настраиваемый HUD и автообновление.

Armlet Pro for Umbrella Dota 2: smart HP threshold add-on for built-in Armlet Abuse supporting Armlet of Mordiggian and Sabatons of Mordiggian, periodic and bonus attack damage tracking, manual threshold protection, customizable HUD, and built-in auto-updater.

Latest Version: **v1.2.0** (`355530` bytes, SHA-256 `7988BF74BE00`)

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

## What's New in v1.2.0 / Что нового в v1.2.0

### Русский
- Armlet Pro рассчитывает порог HP для Armlet и Sabatons. Предмет переключает штатный Armlet Abuse, его нужно включить на вкладке Основной
- Автопорог сравнивает несколько моментов сброса и может отложить опасное повышение порога на один тик
- Прогноз учитывает время полёта снарядов от разных источников, одновременные попадания и стабильную регенерацию при периодическом уроне. Изменение силы тика больше не сбивает его расписание
- Мини-плашка показывает статус Abuse и сжимается после предупреждений. В журнале видны причины неполного прогноза и изменения HP перед смертью
- Остались Авто и Свои границы. Старый режим Базовый переходит в Авто с сохранением настроек

### English
- Armlet Pro calculates the HP threshold for Armlet and Sabatons. Enable native Armlet Abuse under Main to toggle the item
- Auto threshold compares several reset timings and can delay a risky threshold increase by one tick
- Forecasts account for flight timing by source, overlapping hits and stable regen during damage over time. Changes in damage can preserve a confirmed tick schedule
- The mini HUD shows Abuse status and shrinks after alerts. Logs explain incomplete forecasts and HP changes before death
- The two range options are Auto and Custom limits. Older Basic profiles switch to Auto and keep their settings
