# Better Armlet - Changelog / История обновлений

Русский | English - [README](README.md) | [Гайд (RU)](FEATURES.md) | [Feature Guide (EN)](FEATURES_EN.md) | [Direct Download](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/better_armlet.lua)

## v2.0.1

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

## v2.0.0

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

## v1.2.5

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

## v1.2.4

### Русский
- Кнопки Что нового, Проверить / Обновить, ручное скачивание и ручная перезагрузка теперь работают прямо в демо-режиме и в матче без ошибки про главное меню
- Автоматические всплывающие окна и автоперезагрузка по-прежнему ждут выхода в лобби, а перед ручной перезагрузкой ползунок порога корректно освобождается
- Боевая логика, расчёт автопорога, настройки меню и HUD не изменялись

### English
- What's New, Check / Update, manual download, and manual reload now work directly in demo mode and in-game without the main-menu deferral message
- Automatic update popups and auto-reload still wait for the lobby, and manual reload cleanly releases the threshold slider first
- Combat logic, auto-threshold math, menu settings, and HUD remain unchanged

## v1.2.3

### Русский
- Контрольный релиз поверх v1.2.2 для проверки живого автообновления в клиенте
- Включает все исправления автоапдейтера из v1.2.2 (схема Better Invoker, сведение дубликатов, замена файла на Windows)
- Боевая логика, расчёт автопорога, настройки меню и HUD не изменялись

### English
- Verification release over v1.2.2 to confirm live in-client auto-updating
- Includes all v1.2.2 auto-updater fixes (Better Invoker pipeline, duplicate consolidation, Windows file replacement)
- Combat logic, auto-threshold math, menu settings, and HUD remain unchanged

## v1.2.2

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

## v1.2.1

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

## v1.2.0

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

## v1.1.0

### Русский
- Переработан адаптивный автопорог: убран искусственный минимум 350 HP, теперь используется полный диапазон 200-500 HP с возвратом к 200 HP без угроз
- Алгоритм прогнозирует потерю HP с учетом текущего и максимального здоровья, регенерации, пинга, FPS, сопротивлений, барьеров и восстановления HP предметом
- Учитываются количество угроз, скорость атак, летящие снаряды, периодический и дополнительный урон, а также порядок одновременных попаданий
- Общая логика работает для всех героев, Armlet и Sabatons; ручные границы, ручной минимум и сохраненные настройки меню сохранены
- Прежняя формула по сумме урона доступна в режиме Базовый; в отладочный лог добавлено событие BUDGET для разбора решений

### English
- Reworked adaptive auto-threshold: removed the artificial 350 HP floor so Auto uses the full 200-500 HP range and returns to 200 HP when clear
- Forecasts HP loss using current and max HP, regeneration, latency, FPS, resistances, barriers, and active item HP recovery
- Accounts for threat count, attack speed, incoming projectiles, periodic and bonus attack damage, and the sequence of simultaneous hits
- Unified logic applies across all heroes for both Armlet and Sabatons while preserving custom limits, manual floors, and saved menu settings
- The previous damage-sum formula remains available in Basic mode; added BUDGET debug log entries for decision diagnostics

## v1.0.2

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

## v1.0.1

### Русский
- Автопорог учитывает несколько близких попаданий и диапазон урона при неизвестном времени тика
- При угрозе смерти плашка показывает дефицит HP и время до удара. В лобби доступен пример
- В журнал добавлены разбор угрозы перед смертью и сравнение решений
- Настройки сохраняются. Обновлятор больше не удаляет копии и не меняет скрипт во время матча

### English
- Auto threshold checks successive hits and bounds damage when tick timing is unknown
- The HUD prioritizes HP deficit and time to impact. A lobby preview is available
- Added risk summaries and a debug comparison of threshold decisions
- Saved choices are preserved. Updates leave other files intact and wait for the lobby

## v1.0.0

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
