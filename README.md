# Better Armlet 2.0 (Umbrella Dota 2)

Better Armlet 2.0 - крупное обновление Armlet Pro 1.2.5 для Umbrella (Dota 2): собственный контроллер абуза и доработанный автопорог для Armlet of Mordiggian и Berserker's Sabatons. Выбирает момент переключения, разделяет первое включение и повторный сброс, замеряет фактическую прибавку максимума HP и работает с одной настраиваемой плашкой.

Better Armlet 2.0 is a major upgrade to Armlet Pro 1.2.5 for Umbrella Dota 2: a standalone toggle controller with an upgraded auto threshold for Armlet of Mordiggian and Berserker's Sabatons. It evaluates reset timing, separates first activation from subsequent resets, measures first max-HP gain timing, and ships with one customizable HUD pill.

Latest Version: **v2.0.0** (`415299` bytes, SHA-256 `F3FBA2E61BFC`)

## Download / Скачать

- **Better Armlet 2.0 (Latest):** [`better_armlet.lua`](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/better_armlet.lua)
- **Better Armlet v2.0.0 (Pinned):** [`better_armlet.lua` (v2.0.0)](https://github.com/Paradox-IQ/better_armlet/releases/download/v2.0.0/better_armlet.lua)
- **Raw Mirror Fallback:** [`better_armlet.lua` (raw)](https://raw.githubusercontent.com/Paradox-IQ/better_armlet/main/better_armlet.lua)
- **Feature Guide / Полное описание:** [Русский (`FEATURES.md`)](FEATURES.md) | [English (`FEATURES_EN.md`)](FEATURES_EN.md)
- **Changelog / История обновлений:** [`CHANGELOG.md` (RU + EN)](CHANGELOG.md)
- **Legacy Armlet Pro v1.2.5:** [`armlet_pro.lua` (v1.2.5)](https://github.com/Paradox-IQ/better_armlet/releases/download/v1.2.5/armlet_pro.lua)

---

## Upgrading from Armlet Pro 1.x / Переход с Armlet Pro 1.x

- **RU:** У старого `armlet_pro.lua` (1.x) нет прямого автообновления на `better_armlet.lua`. Один раз установите `better_armlet.lua` вручную. Перед запуском выключите старый **Armlet Pro** (уберите файл из `scripts`), сторонний фикс `armlet.lua` и штатный переключатель **Включить** в `Miscellaneous -> In Game -> Armlet Abuse -> Main`. В `main/version.txt` оставлена версия `1.2.5`, чтобы старый автообновлятор не предлагал несовместимую загрузку. В самой `2.0` сетевого автообновления пока нет.
- **EN:** Legacy `armlet_pro.lua` (1.x) cannot auto-update directly to `better_armlet.lua`. Install `better_armlet.lua` manually once. Before running it, disable old **Armlet Pro** (remove the file from `scripts`), any standalone `armlet.lua` fix, and the built-in **Enable** switch under `Miscellaneous -> In Game -> Armlet Abuse -> Main`. `main/version.txt` stays at `1.2.5` so legacy auto-updaters never offer an incompatible download. `v2.0.0` does not have a built-in auto-updater yet.

## Quick Start / Быстрый старт

- **Menu / Меню:** `Scripts -> Scripts -> Better Armlet -> Settings -> Survival`
- **RU:** Оставьте режим **Авто**, запас **60 HP**, радиус **1200**, задержку снижения **3 с**. Включены Sabatons, две команды за тик, периодический и дополнительный урон. Отладка и мгновенное лечение по умолчанию выключены. Переключатель **Abuse On / Off** доступен прямо в левом нижнем углу иконки предмета.
- **EN:** Start with **Auto**, **60 HP** margin, **1200** radius, and **3 s** lower delay. Sabatons, paired OFF+ON commands, periodic damage, and bonus attack damage are enabled by default. Debug log and instant healing are off by default. An **Abuse On / Off** button appears at the bottom left of the item icon.

## Comparison Notes / О сравнении

- **RU:** На 12 коротких записях (6 Armlet, 6 Sabatons) в офлайн-модели первого сброса при одинаковом пороге `350 HP` герой с Better Armlet выжил в **194 из 288** серий против **177 из 288** в архивном прогоне штатной функции (Armlet: 96 против 90 из 144, Sabatons: 98 против 87 из 144). По скорости возврата HP в живом клиенте преимущество не зафиксировано. Выживание в каждом бою не гарантируется.
- **EN:** Across 12 short captures (6 Armlet, 6 Sabatons) in an offline first-reset model at `350 HP`, Better Armlet survived **194 of 288** series vs **177 of 288** in the archived native reference run (Armlet: 96 vs 90 of 144, Sabatons: 98 vs 87 of 144). No live return-speed advantage has been established, and survival is not guaranteed.

## Credits / Благодарность

- **RU:** Спасибо **expmyhead (по гофру)** за выложенный скрипт, с которого начался `Armlet Pro` и выросла часть прогноза, восстановления и плашки `Better Armlet`.
- **EN:** Thanks to **expmyhead (по гофру)** for sharing the base script that started `Armlet Pro` and informed parts of `Better Armlet`.

---

## What's New in v2.0.0 / Что нового в v2.0.0

### Русский
- Armlet Pro стал Better Armlet. Собственный контроллер объединяет автопорог и переключение Armlet и Sabatons. Перед запуском отключите старый скрипт и штатный "Абуз Армлета".
- Разделены первое включение и повторный сброс. В "Авто" сильный подтверждённый удар может вызвать первое включение выше 500 HP. Для повторного сброса сохранён базовый диапазон 200-500 HP.
- Добавлено сравнение немедленного сброса, ожидания и сохранения эффекта с учётом времени попаданий, периодического урона и поэтапного возврата HP.
- Добавлены замер задержки до первой прибавки максимума HP, проверка возврата эффекта и диагностика ситуаций, когда подходящий момент упущен.
- Управление объединено в одном меню. Добавлены кнопка Abuse On / Off на иконке предмета и отдельная горячая клавиша.
- Перед выпуском v2.0.0 исправлены краевые ошибки: запрещён третий корректирующий Toggle при неподтверждённой второй отправке в паре, добавлен допуск float32 для тика, добавлены проверки владельца во всех колбэках, убрано мерцание статуса preview для выключенных Sabatons и добавлен резервный шрифт Segoe UI.

### English
- Armlet Pro is now Better Armlet. A single controller selects the HP threshold and toggles Armlet or Sabatons. Disable the old script and the built-in Armlet Abuse feature before use.
- First activation and subsequent resets are evaluated separately. In Auto mode, a confirmed heavy hit can trigger the first activation above 500 HP. The standard reset range remains 200-500 HP.
- The controller compares resetting immediately, waiting, and keeping the effect active. It accounts for incoming hits, periodic damage, and the gradual return of HP.
- Added first max-HP gain timing, activation checks, and diagnostics for missed reset windows.
- Unified controls in one menu, with an Abuse On / Off button on the item icon and an optional hotkey.
- Pre-release v2.0.0 fixes: blocked a third repair toggle after an uncertain second send, added float32 tick tolerance on repair, added ownership guards to remaining callbacks, fixed preview/stale flicker for disabled Sabatons, and added Segoe UI font fallback.
