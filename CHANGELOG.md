# Better Armlet - Changelog / История обновлений

Русский | English - [README](README.md) | [Гайд (RU)](FEATURES.md) | [Feature Guide (EN)](FEATURES_EN.md) | [Direct Download](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/armlet_pro.lua)

## v1.0.0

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
