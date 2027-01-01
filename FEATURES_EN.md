# Better Armlet 2.0 (`better_armlet.lua`) - Full Feature Guide

[Русский](FEATURES.md) | English | [README](README.md) | [Changelog](CHANGELOG.md)

---

## About & Credits

**Better Armlet 2.0** is a major upgrade to `Armlet Pro 1.2.5`. It is now a standalone controller for **Armlet of Mordiggian** and **Berserker's Sabatons**: it estimates incoming threats, calculates thresholds, selects the reset moment, and toggles the item directly. The built-in Umbrella `Armlet Abuse` module is no longer required and must be turned off.

Big thanks to **expmyhead (по гофру)** for sharing the original base script that started `Armlet Pro` and grew into parts of the forecast, recovery tracking, and HUD. If you hit bugs or unexpected behavior, share feedback in the thread with a log excerpt.

---

## Upgrading from Armlet Pro 1.x to Better Armlet 2.0

The `1.x` line (`armlet_pro.lua`) adjusted the native `HP Threshold` slider, whereas `2.0` (`better_armlet.lua`) toggles the item directly. The old `1.2.5` auto-updater cannot migrate automatically to `better_armlet.lua`, so **switch to `2.0` manually once**. Starting with **`v2.0.1`**, `Better Armlet` includes a built-in 4-mirror auto-updater (`version_v2.txt` and `changelog_v2.txt`), completely isolated from `1.x`: subsequent `2.x` releases update directly in-game.

1. Outside a match, disable old **Armlet Pro** (move `armlet_pro.lua` out of `scripts`), any standalone `armlet.lua` fix, and any other item toggler.
2. In Umbrella, open `Miscellaneous -> In Game -> Armlet Abuse -> Main` and **turn OFF** the **Enable** switch (a hotkey alone is not enough).
3. Download [`better_armlet.lua`](https://github.com/Paradox-IQ/better_armlet/releases/latest/download/better_armlet.lua) and place one copy inside Umbrella's `scripts` folder.
4. Open `Scripts -> Scripts -> Better Armlet -> Settings -> Survival`.
5. Pill coordinates can carry over from previous data if no new position is saved yet. Other options start at `2.0` defaults.

If you prefer the legacy threshold-only add-on for built-in `Armlet Abuse`, keep using [`Armlet Pro v1.2.5`](https://github.com/Paradox-IQ/better_armlet/releases/download/v1.2.5/armlet_pro.lua). `version.txt` on `main` stays at `1.2.5` so legacy auto-updaters never prompt to download an incompatible file.

---

## What Changed vs. Armlet Pro 1.2.5

| Feature | `Armlet Pro 1.2.5` | `Better Armlet 2.0` |
| --- | --- | --- |
| Item toggling | Adjusted the native `HP Threshold` slider only | Standalone controller: chooses timing and sends item toggle commands directly |
| Cold activation vs. reset | Single `200-500 HP` threshold | Separate evaluation: in `Auto`, a confirmed heavy hit can trigger first activation above `500 HP`; resets stay in `200-500 HP` |
| Reset timing | Deferred slider raises | Compares holding, resetting now, and stepping forward, plus a `0.5 s` look-ahead (up to `1.5 s` total) |
| Return handling | Handled by built-in module | Sends OFF and ON back-to-back in one update by default (or sequentially), verifies max-HP recovery, performs up to one repair toggle on confirmed OFF stall, and calibrates latency after 5 samples |
| Controls | Nested under native `Armlet Abuse` | Unified menu `Scripts -> Better Armlet`, clickable `Abuse On / Off` badge on the item icon, and optional toggle hotkey |
| Instant healing | Not included | Optional `Faerie Fire`, `Magic Stick`, or `Magic Wand` use against predicted lethal hits (off by default) |
| Auto-updater | Built-in 4-mirror updater (`version.txt`) | Built-in 4-mirror updater (`version_v2.txt`, Ask / Auto / Off modes, in-match manual check, verified backup, duplicate guard) |

---

## Main Settings

### Left column: `Survival`
- **Abuse and auto threshold** - master switch (on by default). Inside its **Calculation** gear:
  - **Lower after** (`0.5-10.0 s`, default `3.0 s`) - wait time before lowering the base threshold. Increases happen immediately.
  - **Debug log** (off by default) - detailed logs for plans, orders, state transitions, and local `db` summaries.
  - **Last 2 s before death** (on by default) - writes the last 2 seconds of combat on death and brief toggle lifecycle lines to `debug.log`.
  - **Remember recent peaks** (on by default) - keeps peaks while lowering; in `Auto`, two verified hits can trigger an earlier reset when the next contact time is unknown.
  - **Use Sabatons** (on by default) - applies the same logic after upgrading to `Berserker's Sabatons`. When off, sends no commands for Sabatons.
  - **Send OFF and ON together** (on by default) - sends both toggles during a reset inside one update. First activation stays a single command. Falls back to sequential toggling when healing is planned, timing data is missing, or a pair fails.
- **Instant healing** (off by default) - spends `Faerie Fire`, `Magic Stick`, or `Magic Wand` only when the forecast confirms it prevents a predicted death.
- **Base HP reserve** (`0-300 HP`, default `60 HP`) - added before rounding up to `10 HP`. In `Auto`, a small delay allowance may be added during real attacks (zero stays zero); Custom mode uses your exact value.
- **Base search radius** (`600-2000`, default `1200`) - hero and illusion search radius (`Auto` may widen it on slow connections; incoming projectiles are tracked separately).
- **Periodic damage** (on by default) - estimates active enemy burns, poisons, and recurring effects.
- **Bonus damage on attacks** (on by default) - includes matching attack modifiers when client data is available.
- **Mode** - `Auto` (default; normal reset range `200-500 HP`, cold activation can trigger above `500 HP`, reserve, search radius, and lower delay adapt live; the `Auto · adapts in game` row shows effective values and **Show base values in Auto** sits inside the Mode gear) or `Custom limits` (sliders bound reset limits in `10 HP` steps; enabling **Separate first activation** unlocks a `200-1200 HP` cold-start range).
- **Toggle abuse** (unbound by default) - optional separate hotkey (ignored in menus, chat, and popups; waits for return if pressed mid-reset).
- **Auto Update** (left-column group below `Survival`):
  - **Mode**: `Ask me` (shows a card with notes and choices in the lobby), `Auto` (silent install and reload in the lobby), or `Off` (manual check only; differing copies are never deleted).
  - **Check / Update**, **What's New**, manual download, and **Reload Scripts** work directly in demo mode and in matches. If a toggle reset is in flight, manual reload waits for it to finish.
  - Before replacing the script, a `.backup` copy is written and read-verified; if backup or rename fails, the active file stays untouched and the verified copy remains in `.tmp`. Differing copies stay on disk.

### Right column: `Status pill`
- **Status pill** (on by default) - draggable overlay showing the active threshold (`Start` before activation, `Threshold` after activation), estimated damage, and warnings. Inside its **Appearance** gear: Mini HUD, Size (`65-180%`, default `90%`), Classic rating (%, off by default), Incoming damage, Show damage sources, Compact view, Background blur, and Threat timeline.
- **Abuse On / Off on item** (on by default) - clickable label at the bottom left of the item icon. Disable it on custom HUD layouts and use the menu or hotkey instead.
- **HUD preview in menu** (off by default) - previews the pill while the menu is open without a live item.
- **Layout**, **Theme**, **Accent effect**, **Damage bar**, **Threshold minus damage**, **Threshold change notice** - 4 layouts, 5 themes (including custom colors), and subtle accent motion.

---

## Benchmarks & Honest Limits

- **First-reset timing (offline model):** evaluated across 12 short captures (6 per item), 6 warning depths, and 4 latency settings (288 modeled series per threshold). At `350 HP`, Better Armlet survived **194 of 288** series compared with **177 of 288** in the archived native reference run (Armlet: `96` vs `90` of `144`; Sabatons: `98` vs `87` of `144`). Across all 31 fixed thresholds from `200` to `500 HP` (`10 HP` step), the difference ranged from `+13` to `+37` series. No fresh run of the native function was performed for this release.
- **`Auto` vs. fixed limits:** on the same dataset, `Auto` scored `195/288` while the best fixed Better Armlet setting scored `196/288`. Do not assume `Auto` beats every manual limit in every match.
- **Return speed:** in an earlier live comparison on regular Armlet, median time to the first max-HP gain matched (`167 ms`). Both implementations issue two commands back-to-back. No live return-speed advantage has been established.
- **Offline benchmark (`v2.0.1`):** across `20 992` offline scenarios, `Auto` survived **6 907** times vs **6 456** for the native Umbrella `250 HP` model (`+451`). On an extra `7 168` mixed-attack scenarios: **1 413** vs **1 369**. On active `Sabatons` with simultaneous hits, a small gap remains (`453` vs `457`), and outcomes are sensitive to `OnEntityHurt` event delivery. These are offline simulations and do not guarantee survival or superiority in live matches.
- **Offline verification of `v2.0.1`:** `1 934` integration tests forward and reverse, `13` auto-updater tests, solver equivalence checks, trajectory matrix tests, and game-data roster tests (128 heroes x 2 items). These are synthetic API tests, not manual live tests of all 128 heroes. Survival is not guaranteed.
- **Not included:** automatic defensive spell shields, canceling your own attacks, and replaying older orders.

---

## Capturing a Debug Log

1. Turn on **Debug log** and **Last 2 s before death** inside the **Calculation** gear.
2. Reproduce the issue in a match or Demo Hero.
3. Before restarting Dota 2, save `[Better Armlet 2.0.1]` lines around the event (`event=LOADED` with `mix_rev=2`, `BA_PLAN`, `BA_SEND`, `BA_PAIR`, `BA_ACK`, `BA_GAIN`, `BA_FULL`, `BA_RETURN`, `BA_REPAIR`, `BA_CONTROL_RETURN`, `BA_WINDOW`, `BA_DEATH`..`BA_END_HISTORY`).
4. Strip personal data and unrelated lines before posting the report.

---

## Changelog

### 2.0.1
- Improved adaptive auto threshold and repeated toggling for regular `Armlet` and `Berserker's Sabatons` across all heroes; added optional **Separate first activation** limits (`200-1200 HP`) in Custom mode and **Show base values in Auto**.
- Improved handling of simultaneous attacks from multiple enemies, and refined forecasting for melee and ranged attacks, windups, and incoming projectiles.
- Reduced premature and unnecessary toggles, and improved behavior under incomplete incoming-damage events and sudden enemy attack-speed changes.
- Added safe post-control return attempts on confirmed OFF and a dedicated conflict notice for the legacy `armlet.lua` fix.
- Expanded diagnostics (`mix_rev=2`, `reason`, `exchange`, `pair_hp`, `BA_CONTROL_RETURN`/`BA_CONTROL_UNCERTAIN`) while preserving settings compatibility.
- Added a built-in 4-mirror auto-updater (`GitHub Raw` and 3 `jsDelivr` mirrors) with **Ask me**, **Auto**, and **Off** modes.
- Manual **What's New**, **Check / Update**, download, and **Reload Scripts** work directly in demo mode and in matches; manual reload waits for an active reset to finish.
- Safe file replacement with a read-verified `.backup`, fallback path rollback, duplicate guard (only byte-identical copies are removed), reload failure recovery, and shared update card stacking. `2.x` updates are isolated via `version_v2.txt` and `changelog_v2.txt`.

### 2.0.0
- Armlet Pro is now Better Armlet. A single controller selects the HP threshold and toggles Armlet or Sabatons. Disable the old script and the built-in Armlet Abuse feature before use.
- First activation and subsequent resets are evaluated separately. In Auto mode, a confirmed heavy hit can trigger the first activation above 500 HP. The standard reset range remains 200-500 HP.
- The controller compares resetting immediately, waiting, and keeping the effect active. It accounts for incoming hits, periodic damage, and the gradual return of HP.
- Added first max-HP gain timing, activation checks, and diagnostics for missed reset windows.
- Unified controls in one menu, with an Abuse On / Off button on the item icon and an optional hotkey.
- Pre-release v2.0.0 audit fixes: blocked a third repair toggle after an uncertain second send, added float32 tick-interval tolerance on repair, added ownership guards to remaining callbacks, stopped `preview`/`stale` flicker when upgrading to Sabatons with Sabatons disabled, and added `Segoe UI` font fallback.

### Legacy Armlet Pro Branch (1.2.5 - 1.0.1)

#### 1.2.5
- Fixed periodic damage estimates for items (Radiance, Spirit Vessel, Urn of Shadows, Witch Blade, Orb of Venom, Cloak of Flames) and added Parasma, Blood Grenade, and Essence Distiller.
- Fixed dropped bonus damage on a second enhanced projectile from the same attacker and eliminated the one-frame delay for a second projectile in the same game tick.
- Barriers with unknown expiry no longer defer a threshold increase, and hovered HUD details clarify when an incoming hit alert excludes active shield capacity.
- Fixed false switches to manual mode on delayed slider return after selling/rebuying, swapping forms, toggling rapidly, or reloading mid-match.
- Improved the mini HUD, death diagnostics, and auto-updater file safety.

#### 1.2.4
- Manual **What's New**, **Check / Update**, downloads, and reloads worked in demo mode and matches while automatic popups waited for the lobby.

#### 1.2.3
- Verification release over `v1.2.2` confirming live in-client auto-updating.

#### 1.2.2
- Switched auto-updater to duplicate consolidation, relative `scripts/armlet_pro.lua` fallback, and Windows-safe replacement.

#### 1.2.1
- Fixed Windows file replacement, removed hard failure when `load` is unavailable, improved non-ASCII path handling.

#### 1.2.0
- Added reset timing comparisons, per-source projectile flight adjustments, and stable regen credit during periodic damage.

#### 1.1.0
- Removed the artificial 350 HP floor in Auto mode (`200-500 HP`).

#### 1.0.2
- Fixed stuck unknown reset HP state and added `HP_SYNC`.

#### 1.0.1
- Added multi-hit tick sums, untimed periodic ranges, and `DEATH_RISK` summaries.

---

## Notes

- If native `Armlet Abuse` or a standalone `armlet.lua` fix is enabled, `Better Armlet` blocks its own commands and displays a dedicated menu warning. Turn both off before playing.
- If the client does not expose slot bounds, the `Abuse On / Off` badge falls back to standard bottom-center inventory layout. Disable it under **Status pill** on custom HUDs.
- Forecasts depend on client data and cannot guarantee survival against overlapping hits, heavy periodic damage, or hidden attacks.
