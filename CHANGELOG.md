# Changelog

## 0.1.6

- The soft-target nameplate (`SoftTargetNameplateInteract`) is now only switched on while the current target is something NodeIcons draws on (a herb/ore/chest node, your fishing bobber, or a skinnable corpse). Facing a quest giver or other NPC no longer puts a health bar nameplate over its head, so its quest icon is no longer duplicated either. Your own setting is restored in between.
- Reduced combat CPU overhead: filtered `UNIT_DYNAMIC_FLAGS` updates to active target units, skipped soft-target node classification during combat, and avoided redundant `SetScript("OnUpdate", ...)` calls.

## 0.1.5

- Added Auction House value display for **Skinning** corpses (`ns.SkinningItemForLevel` maps creature level — or tooltip Skinning requirement for boss/unknown levels — to the expected leather tier from Ruined Leather Scraps through Exotic Leather), plus preview sample pricing in `/ni` and `/ni preview skin`.
- Added public `GoldwrightAPI.GetPrice` support and `READY` / `PRICES_CHANGED` callbacks (alongside existing `Goldwright.ItemData` fallback with pre-login guard), and filled in item IDs for WoW Forever ore/herb nodes.

## 0.1.4

- Print a one-time chat note when another soft-target addon (GatherLabels, Lueur, QuestGlint) is loaded, so overlapping soft-target CVar management is visible instead of only appearing in `/ni status`.
- README: document skinning in the intro and fix typos.

## 0.1.3

- Added **Skinning** icon support for skinnable corpses (both soft-targeted `softinteract` and hard-targeted `target` dead creatures with a nameplate), using WoW's native skinning cursor art (`Cursor_Skin_*` → `Interface\Cursor\Skin` → `INV_Misc_Pelt_Wolf_01`).
- Displays color-coded required **Skinning** skill (from live `C_TooltipInfo.GetUnit` when present, or computed from mob level for Classic/Forever/TBC/Wrath), automatically updates on `LOOT_CLOSED` / `UNIT_DYNAMIC_FLAGS` / `PLAYER_TARGET_CHANGED`, and hides cleanly once skinned.
- Added **Skinnable corpses** toggle, `Only my professions` Skinning check, `/ni preview skin`, and a Skinning tile in the `/ni` Live Preview.

## 0.1.2

- Added **Lockpicking** skill display for locked treasure chests and footlockers (read from live `C_TooltipInfo.GetUnit("softinteract")` when available, with built-in Classic/Forever/TBC fallback table; color-coded against your Lockpicking skill or shown in red when too low / untrained). Unlocked chests stay clean with no Lockpicking line.

## 0.1.1

- Added automatic Auction House price support for **Goldwright** (`Goldwright.ItemData` + `Goldwright.House().side`, using `mv` / `min` / `avg7` / `avg30`).
- Added detected Auction House providers (`AH: ...`) to `/ni status` output.

## 0.1.0

- Initial standalone release of **NodeIcons**.
- Displays native WoW action icons over nearby herbs, ore veins, treasure chests and your fishing bobber using 3-tier resolution (cursor atlases, legacy cursor files, and cropped profession/chest fallbacks).
- Displays color-coded required profession skill (Herbalism/Mining by node ID or name across Classic, Forever, TBC, Wrath, Cataclysm and MoP, plus Fishing dynamically resolved from your current zone/subzone).
- Displays Auction House value with inline gold/silver/copper coin icons automatically from AuctionMaster (with live scan updates), Auctionator, TradeSkillMaster (TSM), RECrystallize, Oribos Exchange, Auctioneer, or `GetAuctionBuyout`.
- Smooth, strictly bounded idle breathing and in-reach scale-pop animations with sub-pixel crispness (`SetSnapToPixelGrid(false)`).
- Full Keyboard+Mouse and Gamepad SoftTarget CVar management with automatic backup and clean restore on disable or logout.
- Nameplate addon compatibility (`activeUnits` fallback + visible `SoftTargetFrame.Icon` check) and `NodeIconsHost` isolation against restricted-region frame scanners.
- `/ni` settings window styled after UsefulPlatesAndTooltips (`/upt`) with a dusky Live Preview world scene, interactive mock nodes, `TRY IT` state toggles, and scripted `SIMULATE` walk-up sequence.
