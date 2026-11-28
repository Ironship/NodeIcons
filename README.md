# NodeIcons

Standalone World of Warcraft addon that displays a clean native WoW action icon over nearby gathering and world nodes instead of particle glows:

- **Herbs** — herbalism gather cursor icon
- **Ore veins** — mining pickaxe cursor icon
- **Treasure chests** — loot / lockpick cursor icon
- **Fishing bobber** — fishing hook cursor icon

Works on **WoW: Forever**, **Classic Era**, **TBC Anniversary**, **Wrath**, **Cataclysm**, **Mists**, and **Retail** (any client supporting Soft-Target Interact).

## Features

- **3-tier native icon resolution** (cached per kind): native WoW cursor atlases (`Cursor_GatherHerbs_*`, `Cursor_Mine_*`, `Cursor_FishingCursor_*`, `Cursor_LootAll_*`) → legacy cursor file paths → cropped profession/chest icon fallbacks.
- **Smooth, snap-free animations**: gentle breathing pulse on the outer icon frame and a crisp scale-pop (`1.0 → 1.25 → 1.0`) on the inner icon texture when entering gather reach, with sub-pixel snapping disabled.
- **Clear visual states**: dimmed when out of reach, full brightness + pop when ready to gather, desaturated when locked/unable or when your skill is too low.
- **Required skill level (Herbs, Ore, Locked Chests & zone-based Fishing)**: shows Herbalism/Mining skill requirements color-coded by your character's effective skill, **Lockpicking** skill on locked chests and footlockers (read directly from the live tooltip or built-in table; hidden on unlocked chests), and automatically resolves Fishing skill requirements from your current zone/subzone (`C_Map.GetBestMapForUnit`, including subzone overrides like Bay of Storms and Skettis).
- **Auction House value**: displays live market value with inline gold/silver/copper coin icons automatically from Goldwright, AuctionMaster, Auctionator, TradeSkillMaster (TSM), RECrystallize, Oribos Exchange, Auctioneer, or `GetAuctionBuyout`.
- **Keyboard + Mouse, Gamepad & Nameplate addon compatible**: manages Soft-Target CVars cleanly (backing up originals and restoring them on disable or logout), supports nameplate addons via active-unit fallback, and optionally hides Blizzard's default soft-target icon to prevent overlap.
- **Live Preview settings window (`/ni`)**: styled after [UsefulPlatesAndTooltips](https://github.com/Ironship/UsefulPlatesAndTooltips) with interactive mock nodes, `Far` / `In reach` / `Locked` state toggles, and a scripted `Simulate` walk-up sequence. Taint-free in Gamepad UI mode.

## Slash Commands

- `/ni` or `/nodeicons` — toggle the settings window
- `/ni on` / `/ni off` — enable or disable NodeIcons
- `/ni preview [herb|ore|treasure|fish|bobber]` — preview the real overlay in the center of your screen
- `/ni status` — print target classification, nameplate anchoring, and CVar diagnostics
- `/ni reset` — reset all settings to defaults

## Install

Extract the release ZIP into `Interface/AddOns` (the folder must be named `NodeIcons`), then launch or restart WoW.

## Development

- `python tools/make_ui_textures.py` — generates `Media/Rounded.tga`
- `python tools/test_addon.py` — runs the addon on the Lua 5.1 mock client (`pip install lupa`)
- `python tools/package.py --check | --zip dist | --install <AddOns\NodeIcons>`
- `tools/mock/settings-mock.html` — interactive browser mockup of the `/ni` settings window and in-world icon states

License: GPL-3.0 (see `LICENSE`).
