# Better Armlet 2.0 (Umbrella Dota 2)

Better Armlet 2.0 - крупное обновление Armlet Pro 1.2.5 для Umbrella (Dota 2): собственный контроллер абуза и доработанный автопорог для Armlet of Mordiggian и Berserker's Sabatons. Выбирает момент переключения, разделяет первое включение и повторный сброс, замеряет фактическую прибавку максимума HP и работает с одной настраиваемой плашкой.

Better Armlet 2.0 is a major upgrade to Armlet Pro 1.2.5 for Umbrella Dota 2: a standalone toggle controller with an upgraded auto threshold for Armlet of Mordiggian and Berserker's Sabatons. It evaluates reset timing, separates first activation from subsequent resets, measures first max-HP gain timing, and ships with one customizable HUD pill.

Latest Version: **v2.0.1** (`589780` bytes, SHA-256 `21E67345D055`)

## Download / Скачать

- **Better Armlet 2.0 (Latest):** [`better_armlet.lua`](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/better_armlet.lua)
- **Better Armlet v2.0.1 (Pinned):** [`better_armlet.lua` (v2.0.1)](https://github.com/Paradox-IQ/better_armlet/releases/download/v2.0.1/better_armlet.lua)
- **Raw Mirror Fallback:** [`better_armlet.lua` (raw)](https://raw.githubusercontent.com/Paradox-IQ/better_armlet/main/better_armlet.lua)
- **Feature Guide / Полное описание:** [Русский (`FEATURES.md`)](FEATURES.md) | [English (`FEATURES_EN.md`)](FEATURES_EN.md)
- **Changelog / История обновлений:** [`CHANGELOG.md` (RU + EN)](CHANGELOG.md)
- **Legacy Armlet Pro v1.2.5:** [`armlet_pro.lua` (v1.2.5)](https://github.com/Paradox-IQ/better_armlet/releases/download/v1.2.5/armlet_pro.lua)

---

## Upgrading from Armlet Pro 1.x / Переход с Armlet Pro 1.x

- **RU:** У старого `armlet_pro.lua` (1.x) нет прямого автообновления на `better_armlet.lua`. Один раз установите `better_armlet.lua` вручную, дальше начиная с `v2.0.1` скрипт обновляется сам прямо в игре (4 зеркала, `version_v2.txt` и `changelog_v2.txt`). Перед запуском выключите старый **Armlet Pro** (уберите файл из `scripts`), сторонний фикс `armlet.lua` и штатный переключатель **Включить** в `Miscellaneous -> In Game -> Armlet Abuse -> Main`. В `main/version.txt` оставлена версия `1.2.5`, чтобы старый автообновлятор не предлагал несовместимую загрузку.
- **EN:** Legacy `armlet_pro.lua` (1.x) cannot auto-update directly to `better_armlet.lua`. Install `better_armlet.lua` manually once; starting with `v2.0.1`, it auto-updates directly in-game (4 mirrors via `version_v2.txt` and `changelog_v2.txt`). Before running it, disable old **Armlet Pro** (remove the file from `scripts`), any standalone `armlet.lua` fix, and the built-in **Enable** switch under `Miscellaneous -> In Game -> Armlet Abuse -> Main`. `main/version.txt` stays at `1.2.5` so legacy auto-updaters never offer an incompatible download.

## Quick Start / Быстрый старт

- **Menu / Меню:** `Scripts -> Scripts -> Better Armlet -> Settings -> Survival`
- **RU:** Оставьте режим **Авто**, запас **60 HP**, радиус **1200**, задержку снижения **3 с**. Включены Sabatons, две команды за тик, периодический и дополнительный урон. Отладка и мгновенное лечение по умолчанию выключены. Переключатель **Abuse On / Off** доступен прямо в левом нижнем углу иконки предмета.
- **EN:** Start with **Auto**, **60 HP** margin, **1200** radius, and **3 s** lower delay. Sabatons, paired OFF+ON commands, periodic damage, and bonus attack damage are enabled by default. Debug log and instant healing are off by default. An **Abuse On / Off** button appears at the bottom left of the item icon.

## Comparison Notes / О сравнении

- **RU:** На **20 992** офлайн-сценариях режим **Авто** в `v2.0.1` показал **6 907** выживаний против **6 456** у модели оригинального Umbrella с порогом `250 HP` (разница `+451`). На дополнительной проверке смешанных атак (`7 168` сценариев): **1 413** против **1 369**. При одновременных попаданиях по активным `Sabatons` сохраняется отставание (`453` против `457`), а исход чувствителен к доставке `OnEntityHurt`. Это офлайн-симуляции: они не гарантируют бессмертие или превосходство в реальных матчах.
- **EN:** Across **20 992** offline scenarios, `v2.0.1` **Auto** survived **6 907** times vs **6 456** for the native Umbrella `250 HP` model (`+451`). On an extra `7 168` mixed-attack scenarios: **1 413** vs **1 369**. On active `Sabatons` with simultaneous hits, a gap remains (`453` vs `457`), and outcomes are sensitive to `OnEntityHurt` delivery. These are offline simulations and do not guarantee survival or superiority in live matches.

## Credits / Благодарность

- **RU:** Спасибо **expmyhead (по гофру)** за выложенный скрипт, с которого начался `Armlet Pro` и выросла часть прогноза, восстановления и плашки `Better Armlet`.
- **EN:** Thanks to **expmyhead (по гофру)** for sharing the base script that started `Armlet Pro` and informed parts of `Better Armlet`.

---

## What's New in v2.0.1 / Что нового в v2.0.1

### Русский
- Улучшен адаптивный автопорог и повторное переключение предмета (Armlet и Berserker's Sabatons для всех героев). В режиме Свои границы добавлен отдельный диапазон первого включения (200-1200 HP) и переключатель Показать базу в Авто.
- Улучшена обработка одновременных атак нескольких противников.
- Уточнено прогнозирование ближних и дальних атак, замахов и летящих снарядов.
- Снижено количество преждевременных и ненужных переключений.
- Улучшена работа при неполных данных о входящем уроне и резком изменении скорости атак противника.
- Добавлена попытка безопасного возврата предмета после контроля при подтверждённом OFF и отдельное предупреждение о конфликте со старым фиксом armlet.lua.
- Расширена диагностика (mix_rev=2, поля reason, exchange, pair_hp, события BA_CONTROL_RETURN и BA_CONTROL_UNCERTAIN) и сохранена совместимость настроек.
- Добавлено встроенное автообновление через 4 зеркала с режимами Спрашивать, Авто и Выкл.
- Ручные кнопки Что нового, Проверить / Обновить, скачивание и перезагрузка работают прямо в демо-режиме и в матче. Во время активного сброса перезагрузка ждёт его завершения.
- Безопасная замена файла с проверенной резервной копией, откатом запасного пути, защитой от дубликатов (удаляются только идентичные копии) и общим стеком карточек. Обновления 2.x отделены через version_v2.txt и changelog_v2.txt.

### English
- Improved adaptive auto threshold and repeated toggling for Armlet and Berserker's Sabatons across all heroes. Added optional separate first-activation limits (200-1200 HP) in Custom mode and Show base values in Auto.
- Improved handling of simultaneous attacks from multiple enemies.
- Refined forecasting for melee and ranged attacks, windups, and incoming projectiles.
- Reduced premature and unnecessary toggles.
- Improved handling of incomplete incoming-damage events and sudden enemy attack-speed changes.
- Added safe post-control return attempts on confirmed OFF and a dedicated conflict notice for the legacy armlet.lua fix.
- Expanded diagnostics (mix_rev=2, reason, exchange, pair_hp, BA_CONTROL_RETURN and BA_CONTROL_UNCERTAIN) while preserving settings compatibility.
- Added a built-in 4-mirror auto-updater with Ask me, Auto, and Off modes.
- Manual What's New, Check / Update, download, and reload buttons work in demo mode and in matches. Manual reload waits for any active toggle reset to finish.
- Added backup-verified file replacement, fallback path rollback, duplicate guard (byte-identical copies only), reload failure recovery, and shared update card stacking. Isolated 2.x updates via version_v2.txt and changelog_v2.txt.
