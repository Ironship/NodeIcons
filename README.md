Small addon that shows a native action icon over herbs, ore veins, skinnable corpses, treasure chests and your fishing bobber instead of glow or sparks. I just like the look. Also shows the expected value of gathered nodes based on auction house prices and the required gathering skill.

- No minimap changes
- No map changes

This way it is compatible with any gathering addon you like.

*   **Herbs** — herbalism gather cursor icon
*   **Ore veins** — mining pickaxe cursor icon
*   **Skinnable corpses** — skinning knife cursor icon
*   **Treasure chests** — loot / lockpick cursor icon
*   **Fishing bobber** — fishing hook cursor icon

![alt text](https://i.imgur.com/UNzE0nV.png)

# Features

*   auction house values
*   required skill level
*   gamepad mode support

![alt text](https://i.imgur.com/Eq50JEc.png)

![alt text](https://i.imgur.com/RSMkJfK.png)

# WARNING: THIS ADDON DOES NOT SHOW NODES FROM FAR AWAY. ITS COMPLETELY VANILLA REPLACEMENT OF ICONS. I USE IT MAINLY BECAUSE I HAVE BAD SIGHT AND DEFAULT SPARKLES or OTHER ADDONS WERE NOT HELPFUL FOR ME.

# Simple settings

## Type /ni or /nodeicons

![alt text](https://i.imgur.com/PWZurEi.png)

## Slash Commands

- `/ni` or `/nodeicons` — toggle the settings window
- `/ni on` / `/ni off` — enable or disable NodeIcons
- `/ni preview [herb|ore|skin|treasure|fish|bobber]` — preview the real overlay in the center of your screen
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
