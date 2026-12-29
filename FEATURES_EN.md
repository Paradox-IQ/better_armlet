# Armlet Pro (`armlet_pro.lua`) - Full Feature Guide

[Русский](FEATURES.md) | English | [README](README.md) | [Changelog](CHANGELOG.md)

---

## About & Credits

Armlet Pro calculates the HP threshold for Armlet and Sabatons. The built-in Armlet Abuse module in Umbrella toggles the item.

Big thanks to **expmyhead (по гофру)** for sharing the original script publicly, which I used as a base and expanded for personal use. If you run into bugs or odd behavior, share feedback in the thread and I will fix it.

---

## What Changed vs. Base Script

| Feature | Base script | `Armlet Pro` |
| --- | --- | --- |
| Sabatons of Mordiggian | Not supported | Shared calculation for both Armlet and Sabatons with smooth upgrade handling |
| Periodic damage (poisons, burns, DoTs) | Ignored | Estimates active enemy recurring effects inside the forecast window with warning badge |
| Attack bonus damage (orbs, passives, procs) | Ignored | Factors in matching attack modifiers and optional client predictor |
| In-flight hero and tower shots | Some tower shots could be dropped | Tracks released projectiles toward you even when creeps are nearby |
| Defenses and immunities | Snapshot taken at launch | Re-evaluates mitigation and immunity states at impact ETA |
| Armlet toggle recovery | Fixed simple formula | Tracks MaxHP recovery phase and warns about tight reset windows |
| Reaction to sudden damage | Waited for regular scan | Immediate recheck on projectile launch and sudden HP drops |
| Manual threshold safety | Could overwrite manual edits | Single slider owner: manual changes take priority until toggled off/on |
| Threshold limits | Always 200-500 HP | `Auto 200-500 HP` or `Custom limits`, plus `Keep my threshold as minimum` |
| Status pill HUD | Single basic pill | Mini HUD, 4 layouts, 5 themes + custom colors, accent effects, damage bar, timeline, menu preview |
| Death diagnostics | Basic log only | Writes a compact last-2-seconds combat history to `debug.log` on death |
| Updates | Manual file replacement | Built-in 4-mirror auto-updater with What's New card and duplicate guard |

---

## Quick Start

1. Download [`armlet_pro.lua`](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/armlet_pro.lua) into your Umbrella `scripts` folder (keep old copies such as `Armlet Pro.lua` outside `scripts`).
2. Open `Miscellaneous -> In Game -> Armlet Abuse`.
3. Enable **Armlet Abuse** under **Main**, then **Auto threshold** under **Armlet Pro**. For Sabatons, enable **Use HP Threshold for Sabatons**.
4. If the **Armlet Pro** tab is missing, check `Scripts -> Scripts -> Armlet Pro -> Settings`. Threshold updates require access to the native slider.

---

## Main Settings

### Left column: `Armlet Pro`
- **Auto threshold** - master switch. Inside its **Calculation** gear:
  - **Lower after** (`0.5-10.0 s`, default `3.0 s`) - delay before lowering the threshold after threat drops. Raises happen immediately.
  - **Debug log** - records decisions and alternative forecasts in `debug.log` without affecting the slider.
  - **Last 2 s before death** - logs a compact combat summary on death (works independently of verbose logging).
  - **Keep my threshold as minimum** - preserves your original Umbrella slider value as a floor.
  - **Remember recent peaks** - holds the highest estimate seen during the lowering window.
  - **Use HP Threshold for Sabatons** - allows updating `HP Threshold` for `Sabatons of Mordiggian` (when off, shows your current threshold and a suggestion; native Abuse support for Sabatons depends on your client build, so test it in Demo Hero first).
- **Threshold margin** (`0-300 HP`, default `60 HP`) - extra HP buffer added to estimated damage.
- **Enemy search radius** (`600-2000`, default `1200`) - hero/illusion search radius (incoming projectiles are tracked separately).
- **Periodic damage** - includes active enemy burns, poisons, and recurring effects.
- **Bonus damage on attacks** - includes matching attack modifiers and passives.
- **Threshold range**. Leave `Auto 200-500 HP` selected for automatic limits. To set your own minimum and maximum, choose `Custom limits` and use the gear menu in 10 HP steps. Both options use the same adaptive forecast.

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
3. Before restarting the game, save only the relevant Armlet Pro lines. Include the block from `DEATH` through `DEATH_END` with `DEATH_RISK` and nearby `DEATH_LATE` entries. The closest `PROFILE`, `ACK`, `CONTACT`, `RECOVERY`, `BUDGET` and `GUARD_COMPARE` lines help explain the outcome.
4. Remove personal data and unrelated entries before sharing the excerpt and a short description of the hero, item and timing.

## Changes in 1.2.5

- Fixed periodic damage estimates for items (Radiance, Spirit Vessel, Urn of Shadows, Witch Blade, Orb of Venom, Cloak of Flames) and added Parasma, Blood Grenade, and Essence Distiller.
- Fixed dropped bonus damage on a second enhanced projectile from the same attacker and eliminated the one-frame delay for a second projectile arriving in the same game tick.
- Barriers with unknown expiry no longer defer a threshold increase, and hovered HUD details clarify when an incoming hit alert excludes active shield capacity.
- Fixed false switches to manual mode on delayed slider return after selling/rebuying the item, swapping forms, toggling rapidly, or reloading scripts mid-match.
- Improved the mini HUD (Sabatons suggested threshold, Abuse off visibility, immediate refresh on stack or confidence changes), death diagnostics, and safer auto-updater file handling.

## Changes in 1.2.4

- **What's New**, **Check / Update**, manual download, and manual reload now work directly in demo mode and in-game without the main-menu deferral message.
- Automatic update popups and auto-reload still wait for the lobby, and manual reload cleanly releases the threshold slider first.
- Combat logic, auto-threshold math, menu settings, and HUD remain unchanged.

## Changes in 1.2.3

- Verification release over `v1.2.2` to confirm live in-client auto-updating (includes all `v1.2.2` auto-updater fixes).
- Combat logic, auto-threshold math, menu settings, and HUD remain unchanged.

## Changes in 1.2.2

- Switched auto-updater to the proven `Better Invoker` pipeline: automatic duplicate consolidation, relative `scripts/armlet_pro.lua` fallback, and reliable Windows file replacement.
- Fixed update failures when duplicate copies exist in `scripts` or when `flush`/`close` returns `nil`.
- Update card now shows a short reason code on failure for faster diagnostics.
- Combat logic, auto-threshold math, menu settings, and HUD remain unchanged.

## Changes in 1.2.1

- Fixed auto-updater on Windows: after verifying the backup copy, the script now replaces the active file properly with direct-write fallback and rollback from backup on error.
- Downloaded script verification no longer fails when `load` is unavailable in the client sandbox.
- Improved target script path resolution during updates, including non-ASCII Windows paths and updating a single renamed copy.
- Combat logic, auto-threshold calculations, menu settings, and HUD remain unchanged.

## Changes in 1.2.0

### Forecast, history and HUD

- Timing corrections are tracked by source and attack or spell. They require four unambiguous contacts, use up to 12 samples, and expire after inactivity.
- Recovery estimates prefer three visible cycles and can use four validated inferred cycles. The planner tests early and late impacts as well as ticks coinciding with the nearest and strongest projectiles.
- Death review reconciles net HP changes between frames and rejects large unexplained jumps. Results cover recorded damage and one reset.
- The mini HUD shows Abuse status, the HP threshold and a short status. It keeps at most 12 extra pixels when text shrinks. Hover for details. Thresholds and new danger update immediately. During periodic damage the warning stays visible for up to 0.8 seconds after the danger passes, without stale numbers.
- If the HUD reads **Abuse off**, enable **Armlet Abuse** under **Main**. Auto threshold pauses while native Abuse is off. The PANEL log entry shows Abuse status, item and threshold.
- During periodic damage, three consistent health pulses allow credit for up to three upcoming gains. Hits, isolated heals and changes to max HP do not count as passive regen. Uncertain timing disables the credit. Future regen is excluded after a simulated reset.
- For effects with a known period, two consecutive hits from the same source at the expected interval establish tick timing even if stacks change. Duplicate hits from one effect, missed ticks and source changes require confirmation again. PLAN records reason, effect and synced. An incomplete reset forecast cannot defer a threshold increase.

### Choosing a reset time

The planner compares holding with resetting now, on the next tick and after the first impact group. It also checks later ticks and a delayed response. Barriers are consumed once per branch and recovery cannot undo an earlier lethal hit. The same logic applies across heroes with separate gain profiles for Armlet and Berserker's Sabatons.

The script can defer a raise across current HP for one tick and reassess when a reset is lethal at both modeled delays. This requires at least two committed impacts, survival while holding even with potential attacks, stable item state and complete data. Custom limits are preserved. The built-in Abuse module retains control of the item and its enable switch.

Uncertain damage ticks are tested at early and late times and aligned with an incoming projectile. Recent frame and latency samples inform timing sensitivity. After three visible cycles per item, the planner uses the 90th percentile of excess time to the first gain. Inferred recoveries remain separate.

Debug logs include PLAN forecasts, EPISODE outcomes, GATE crossings by threshold or health, and GATE_RESULT observations. Death history includes DEATH_REVIEW for a possible alternative, a slider limit, failure across tested single-reset timings, or insufficient evidence. These observations cannot prove which action triggered a recovery.

### Threshold limits

- The menu now has two options. Profiles saved with the old `Basic` mode switch to `Auto`. Your saved minimum and maximum remain available under `Custom limits`.
- The optional manual floor applies to both modes. If enabled, your original Umbrella value can limit how far the threshold drops even in `Auto`.

## Changes in 1.1.0

- **Auto** uses 200-500 HP. The threshold rises immediately. Once threats subside, the hold timer and recent peaks govern decreases. The idle target is 200 HP unless a higher floor is configured.
- **Custom limits** use the same forecast within your range. The optional manual floor applies to both modes.
- Frame time, latency, tick interval and toggle time affect the forecast window. Attacks, projectiles and known periodic damage arriving on the same tick are grouped. An enemy outside attack and spell reach adds no flat penalty.
- Auto estimates peak HP loss through the sequence of impacts. It checks observed health changes, space below maximum HP and a recovery already in progress on Armlet or Sabatons. Later healing cannot erase earlier damage. Typed barriers are applied before shared capacity, which can only be spent once.
- Recovery and shields can offset only the reserve above damage. Lethal risk or unreliable data suppresses the discount. For a 300 damage hit with 60 reserve and 50 matching shield, the target may drop from 360 to 310 HP. Lowering still respects the hold timer.
- Debug event `BUDGET` shows impact groups, damage, HP drain, regeneration, item recovery, estimated absorption and target. Zero processed groups indicates a fallback. Forecast accuracy depends on client data and survival is not guaranteed.

## Changes in 1.0.2

- Both Armlet and Sabatons can stay off indefinitely. If maximum HP changes while the item is on, toggle estimates resume after about 0.7 seconds of stable maximum HP or a confirmed recovery. Further changes restart the timer.
- The HUD shows "Rechecking toggle HP" only when this estimate matters for an incoming hit. Incoming damage estimates continue. A purchase or a level increase alone does not count as item recovery.
- Armlet recovery allows the 500 HP gain to be distributed differently across six steps. Sabatons use a separate 600 HP total. With debug logging enabled, look for `HP_SYNC` for maximum HP checks and `RECOVERY` for confirmed cycles.

## Changes in 1.0.1

- The threshold checks successive committed hits by tick. At 87 HP, hits for 20 and 120 show a 53 HP deficit at the second hit. The percentage compares damage with the threshold and disappears during danger.
- Regular effects with uncertain timing show a range. Its upper bound limits lowering. Brick barrier damage is tracked separately. Actual absorption depends on the shield at impact.
- `DEATH_RISK` summarizes the last danger window. The `observation` field reports the threshold limit, an unconfirmed slider change or a recovery signal. These observations cannot establish which commands Armlet Abuse issued.
- Saved menu choices take priority. Updates wait for the lobby. Keep one selected copy in `scripts`. If the client cannot replace the file safely, it keeps the original. Back it up and close the client before manually installing the verified `armlet_pro.lua.tmp` as `armlet_pro.lua`.

---

## Notes

- If you adjust `HP Threshold` manually while the script is active, `Armlet Pro` hands control back to you instead of overriding your value. Toggle **Auto threshold** off and back on to resume automatic adjustments.
- If you happen to have a separate third-party `armlet.lua` fix installed (`Включить фикс для абуза армлета`), turn it **OFF**: it can force-disable native Armlet Abuse and break toggling. `Armlet Pro` will warn you in its tooltip if that fix is active.
