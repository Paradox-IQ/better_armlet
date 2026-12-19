# Better Armlet (`armlet_pro.lua`) - Full Feature Guide

[Русский](FEATURES.md) | English | [README](README.md) | [Changelog](CHANGELOG.md)

---

## Credits

Big thanks to **expmyhead (по гофру)** for sharing the original `armlet_threshold.lua` script publicly. `Better Armlet` started as a personal upgrade built on top of that base idea, and I decided to release it for free.

---

## What Changed vs. Leaked `armlet_threshold.lua`

In plain words, the original script gave a basic threat estimate and nudged `HP Threshold`. `Better Armlet` adds Sabatons support, tracks actual incoming damage much more carefully, protects manual slider edits, and adds a clean customizable HUD plus auto-updates.

| Feature | Original `armlet_threshold.lua` | `Better Armlet` |
| --- | --- | --- |
| Sabatons of Mordiggian | Not supported | Shared calculation for both Armlet and Sabatons with smooth upgrade handling |
| Periodic damage (poisons, burns, DoTs) | Ignored | Estimates active enemy recurring effects inside the forecast window with warning badge |
| Attack bonus damage (orbs, passives, procs) | Ignored | Factors in matching attack modifiers and optional client predictor |
| In-flight hero and tower shots | Some tower shots could be dropped | Tracks released projectiles toward you even when creeps are nearby |
| Defenses and immunities | Snapshot taken at launch | Re-evaluates mitigation and immunity states at impact ETA |
| Armlet toggle recovery | Fixed simple formula | Tracks MaxHP recovery phase and warns about tight reset windows |
| Reaction to sudden damage | Waited for regular scan | Immediate recheck on projectile launch and sudden HP drops |
| Manual threshold safety | Could overwrite manual edits | Single slider owner: manual changes take priority until toggled off/on |
| Threshold limits | Always 200-500 HP | `Auto 350-500 HP`, `Custom limits`, `Full 200-500 HP`, plus `Keep my threshold as minimum` |
| Conflict with separate `armlet.lua` fix | Not detected | Warns when the separate fix that can switch off native Armlet Abuse is enabled |
| Status pill HUD | Single basic pill | Mini HUD, 4 layouts, 5 themes + custom colors, accent effects, damage bar, timeline, menu preview |
| Death diagnostics | Basic log only | Writes a compact last-2-seconds combat history to `debug.log` on death |
| Updates | Manual file replacement | Built-in 4-mirror auto-updater with What's New card and duplicate guard |

---

## Quick Start

1. Download [`armlet_pro.lua`](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/armlet_pro.lua) into your Umbrella `scripts` folder (remove the old `Armlet Pro.lua` if you had an earlier copy).
2. Open `Miscellaneous -> In Game -> Armlet Abuse`.
3. Make sure Umbrella's built-in **Armlet Abuse** is turned **ON**. `Better Armlet` adjusts `HP Threshold` only; the native module performs the actual toggles.
4. If you have the separate `armlet.lua` fix installed (`Включить фикс для абуза армлета`), turn it **OFF**, because it can force-disable native Armlet Abuse.
5. Open the **`Armlet Pro`** sub-tab (fallback path if Armlet Abuse is not found: `Scripts -> Scripts -> Armlet Pro -> Settings`).

---

## Main Settings

### Left column: `Armlet Pro`
- **Auto threshold** - master switch. Inside its **Calculation** gear:
  - **Lower after** (`0.5-10.0 s`, default `3.0 s`) - delay before lowering the threshold after threat drops. Raises happen immediately.
  - **Debug log** - records decisions and experimental shadow estimates in `debug.log` without affecting the slider.
  - **Last 2 s before death** - logs a compact combat summary on death (works independently of verbose logging).
  - **Keep my threshold as minimum** - preserves your original Umbrella slider value as a floor.
  - **Remember recent peaks** - holds the highest estimate seen during the lowering window.
  - **Use HP Threshold for Sabatons** - allows updating `HP Threshold` for `Sabatons of Mordiggian` (when off, shows your current threshold and a suggestion; native Abuse support for Sabatons depends on your client build, so test it in Demo Hero first).
- **Threshold margin** (`0-300 HP`, default `60 HP`) - extra HP buffer added to estimated damage.
- **Enemy search radius** (`600-2000`, default `1200`) - hero/illusion search radius (incoming projectiles are tracked separately).
- **Periodic damage** - includes active enemy burns, poisons, and recurring effects.
- **Bonus damage on attacks** - includes matching attack modifiers and passives.
- **Threshold range** - `Auto 350-500 HP`, `Custom limits` (configured in the gear in 10 HP steps), or `Full 200-500 HP`.

### Left column: `Auto Update`
- **Mode**: `Ask me` (default, shows a What's New card with `Update` / `Later` / `Skip`), `Auto` (installs silently in the main menu), or `Off` (manual only).
- **Check / Update** - checks GitHub for a newer release.
- **What's New** - opens the scrollable changelog card anytime.
- **Reload Scripts** - appears when an update is downloaded and ready.

### Right column: `Status pill`
- **Status pill** - draggable on-screen pill showing your current threshold. Inside its **Appearance** gear: Mini HUD, Size (`65-180%`), Classic rating (%), Incoming damage, Show damage sources, Compact view, Background blur, and Threat timeline.
- **HUD preview in menu** - renders a preview while the menu is open without changing the slider.
- **Layout** - `Horizontal`, `Vertical`, `Grid 2 columns`, or `Grid 3 columns`, with padding, dividers, lock position, hover expand, item/Abuse state, lowering countdown, and max sources in the gear.
- **Theme** - `Umbrella`, `Aurora`, `Ember`, `Glacier`, or `Custom` (two accents, background color, opacity, corner radius).
- **Accent effect** - `Static`, `Flowing gradient`, `Soft pulse`, `Spectrum`, plus cycle duration.
- **Damage bar** - projected damage relative to your confirmed HP threshold.
- **Threshold headroom** - confirmed threshold minus projected incoming damage in HP.
- **Threshold change notice** - shows the direction of confirmed changes without hiding warnings.

---

## Capturing a Debug Log

1. Keep **Last 2 s before death** enabled (and turn on **Debug log** inside the **Calculation** gear if reproducing a threshold bug).
2. Reproduce the issue in a match or Demo Hero.
3. Close Dota 2 and copy `debug.log` from your Umbrella folder **before launching Dota 2 again** (it is overwritten on the next launch).
4. Share the log and a short clip or hero/item note in the script thread.

---

## Note

If you adjust `HP Threshold` manually while the script is active, `Better Armlet` hands control back to you instead of overriding your value. Toggle **Auto threshold** off and back on to resume automatic adjustments.
