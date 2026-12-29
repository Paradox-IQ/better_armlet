# Armlet Pro (Umbrella Dota 2)

Armlet Pro для Umbrella (Dota 2): умный автопорог-дополнение к встроенному Armlet Abuse для Armlet of Mordiggian и Sabatons of Mordiggian, учёт периодического и бонусного урона, защита ручного порога, настраиваемый HUD и автообновление.

Armlet Pro for Umbrella Dota 2: smart HP threshold add-on for built-in Armlet Abuse supporting Armlet of Mordiggian and Sabatons of Mordiggian, periodic and bonus attack damage tracking, manual threshold protection, customizable HUD, and built-in auto-updater.

Latest Version: **v1.2.5** (`384117` bytes, SHA-256 `280209692B73`)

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

## What's New in v1.2.5 / Что нового в v1.2.5

### Русский
- Исправлен учёт периодического урона от предметов (Radiance, Spirit Vessel, Urn of Shadows, Witch Blade, Orb of Venom, Cloak of Flames) и добавлена поддержка Parasma, Blood Grenade и Essence Distiller
- Исправлена потеря бонусного урона второго усиленного снаряда одного атакующего и задержка реакции на второй снаряд в том же игровом тике
- Барьеры без известного срока действия больше не откладывают повышение порога, а в подсказке при наведении на плашку уточняется запас щита
- Устранено ложное переключение автопорога в ручной режим при задержке возврата ползунка (продажа/пересборка, смена формы, быстрое переключение и ручная перезагрузка)
- Улучшена компактная плашка (совет порога для Sabatons, видимость статуса Abuse выкл, мгновенное обновление при смене стаков или неполных данных), диагностика смертей и защита файлов при автообновлении

### English
- Fixed periodic damage estimates for items (Radiance, Spirit Vessel, Urn of Shadows, Witch Blade, Orb of Venom, Cloak of Flames) and added Parasma, Blood Grenade, and Essence Distiller
- Fixed dropped bonus damage on a second enhanced projectile from the same attacker and eliminated the one-frame delay for a second projectile arriving in the same game tick
- Barriers with unknown expiry no longer defer a threshold increase, and hovered HUD details clarify when an incoming hit alert excludes active shield capacity
- Fixed false switches to manual mode on delayed slider return after selling/rebuying the item, swapping forms, toggling rapidly, or reloading scripts mid-match
- Improved the mini HUD (Sabatons suggested threshold, Abuse off visibility, immediate refresh on stack or confidence changes), death diagnostics, and safer auto-updater file handling
