# Changelog

## 0.1.0

- Initial standalone release of **NodeIcons** (extracted from GatherLabels PR #13 + KBM/nameplate anchoring fixes).
- Displays native WoW action icons over nearby herbs, ore veins, treasure chests and your fishing bobber using 3-tier resolution (cursor atlases, legacy cursor files, and cropped profession/chest fallbacks).
- Separate animation regions for smooth idle breathing (`iconFrame`) and in-reach scale-pop (`actionIcon`) with sub-pixel crispness (`SetSnapToPixelGrid(false)`).
- Full Keyboard+Mouse and Gamepad SoftTarget CVar management with automatic backup and clean restore on disable or logout.
- Nameplate addon compatibility (`activeUnits` fallback + visible `SoftTargetFrame.Icon` check).
- `/ni` settings window styled after UsefulPlatesAndTooltips (`/upt`) with a dusky Live Preview world scene, interactive mock nodes, `TRY IT` state toggles, and scripted `SIMULATE` walk-up sequence.
