"""Runs NodeIcons against the Lua 5.1 mock client (tools/mock/wowstub.lua).

    python tools/test_addon.py
"""
import os
import struct
import sys

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOCK = os.path.join(ROOT, "tools", "mock", "wowstub.lua")

COUNT = 0
FAILS = []


def check(label, got, want):
    global COUNT
    COUNT += 1
    if got != want:
        FAILS.append((label, got, want))


def u(v):
    return v.decode("utf-8") if isinstance(v, bytes) else v


def new_runtime(before=""):
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(open(MOCK, encoding="utf-8").read())
    if before:
        lua.execute(before)
    lua.execute("Mock.load(%r)" % ROOT.replace("\\", "/"))
    return lua


def main():
    # 1. Media & TOC sanity -------------------------------------------------------
    tga_path = os.path.join(ROOT, "Media", "Rounded.tga")
    check("Media/Rounded.tga exists", os.path.exists(tga_path), True)
    if os.path.exists(tga_path):
        data = open(tga_path, "rb").read()
        _, _, itype, _, _, _, _, _, w, h, bpp, desc = struct.unpack("<BBBHHBHHHHBB", data[:18])
        check("Rounded.tga 16x16 32-bit RGBA", (itype, w, h, bpp, desc & 0x0F, len(data)),
              (2, 16, 16, 32, 8, 18 + 16 * 16 * 4))

    # 2. Modern runtime: CVars, icon resolution, animations, states, anchoring ----
    lua = new_runtime()
    g = lua.globals()
    ns = g.Mock.ns
    db = ns.db
    ov = ns.overlay

    # KBM + Gamepad CVars applied and originals backed up
    check("SoftTargetInteract set to 3 (Gamepad+KBM)", u(g.Mock.cvars.SoftTargetInteract), "3")
    check("SoftTargetIconInteract set to 1 (KBM)", u(g.Mock.cvars.SoftTargetIconInteract), "1")
    check("SoftTargetLowPriorityIcons set to 1 (KBM)", u(g.Mock.cvars.SoftTargetLowPriorityIcons), "1")
    check("SoftTargetIconGameObject set to 1", u(g.Mock.cvars.SoftTargetIconGameObject), "1")
    check("SoftTargetNameplateInteract set to 1", u(g.Mock.cvars.SoftTargetNameplateInteract), "1")
    check("nameplateGameObjectMaxDistance bumped to 60", u(g.Mock.cvars.nameplateGameObjectMaxDistance), "60")
    check("original SoftTargetInteract backed up", u(db.savedCVars.SoftTargetInteract), "1")
    check("original SoftTargetIconInteract backed up", u(db.savedCVars.SoftTargetIconInteract), "0")

    # Separate animation regions & sub-pixel crispness (PR #13 fix)
    check("iconBob runs on iconFrame", lua.eval("Mock.ns.overlay.iconBob._region == Mock.ns.overlay.iconFrame"), True)
    check("iconPop runs on actionIcon", lua.eval("Mock.ns.overlay.iconPop._region == Mock.ns.overlay.actionIcon"), True)
    check("iconBob and iconPop on distinct regions", lua.eval("Mock.ns.overlay.iconBob._region ~= Mock.ns.overlay.iconPop._region"), True)
    check("SetSnapToPixelGrid disabled", ov.actionIcon._snapToPixelGrid, False)
    check("SetTexelSnappingBias zero", ov.actionIcon._texelSnappingBias, 0)
    check("iconPop order1 modern scale 1 -> 1.25", (ov.iconPop._anims[1]._fromX, ov.iconPop._anims[1]._toX), (1, 1.25))
    check("iconPop order2 modern scale 1.25 -> 1", (ov.iconPop._anims[2]._fromX, ov.iconPop._anims[2]._toX), (1.25, 1))

    # 3-tier icon resolution: Tier 1 (atlas)
    herbRes = ns.ResolveActionIcon("herb")
    check("tier 1 resolves herb cursor atlas", u(herbRes.atlas), "Cursor_GatherHerbs_64")
    oreRes = ns.ResolveActionIcon("ore")
    check("tier 1 resolves ore cursor atlas", u(oreRes.atlas), "Cursor_Mine_64")
    bobberRes = ns.ResolveActionIcon("bobber")
    check("tier 1 resolves fishing cursor atlas", u(bobberRes.atlas), "Cursor_FishingCursor_64")
    chestRes = ns.ResolveActionIcon("treasure")
    check("tier 1 resolves treasure cursor atlas", u(chestRes.atlas), "Cursor_LootAll_64")

    # Approaching a herb: far -> ready (pop!) -> locked (desaturated)
    lua.execute("""
        local plate, icon = Mock.makePlate("nameplate1", true)
        Mock.plates.softinteract = plate
        Mock._testPlate, Mock._testIcon = plate, icon
        Mock.soft.exists = true
        Mock.soft.isGameObject = true
        Mock.soft.guid = "GameObject-0-1-0-1-1618-00001"
        Mock.soft.name = "Peacebloom"
        Mock.soft.cursorAtlas = "Cursor_GatherHerbs_64"
        Mock.soft.inRange = false
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("herb overlay shown when far", ov.root._shown, True)
    check("herb icon atlas applied", u(ov.actionIcon._atlas), "Cursor_GatherHerbs_64")
    check("far state dimmed alpha", round(ov.root._alpha, 4), round(0.38 * 0.90, 4))
    check("blizzard icon hidden while NodeIcons shown", g.Mock._testIcon._alpha, 0)
    check("iconBob playing while animate=true", ov.iconBob._playing, True)
    check("no pop yet while far", ov.iconPop._playCount, 0)
    check("anchored to visible Blizzard icon", lua.eval("Mock.ns.overlay.root._points[1][2] == Mock._testIcon"), True)

    # Walk into interact range -> ready + pop!
    lua.execute("""
        Mock.soft.inRange = true
        ns_tick = Mock.frames
        Mock.ns.OnIconSettingsChanged("brightness")
    """)
    check("ready state full brightness alpha", round(ov.root._alpha, 4), 0.9)
    check("entering ready triggers iconPop", ov.iconPop._playCount >= 1, True)
    check("ready icon not desaturated", ov.actionIcon._desaturated, False)

    # Locked / skill too low (Unable cursor while in reach)
    lua.execute("""
        Mock.soft.cursorAtlas = "Cursor_UnableGatherHerbs_64"
        Mock.ns.OnIconSettingsChanged("height")
    """)
    check("locked state alpha", round(ov.root._alpha, 4), round(0.60 * 0.90, 4))
    check("locked icon desaturated", ov.actionIcon._desaturated, True)
    check("locked vertex color muted", list(ov.actionIcon._vertexColor.values())[:3], [0.65, 0.65, 0.65])

    # Nameplate addon fallback: GetNamePlateForUnit("softinteract") returns nil,
    # activeUnits + UnitIsUnit finds nameplate2, and hidden Blizzard icon falls back to plate!
    lua.execute("""
        Mock.plates.softinteract = nil
        local p2, i2 = Mock.makePlate("nameplate2", false)
        Mock.plates.nameplate2 = p2
        Mock._p2, Mock._i2 = p2, i2
        Mock.unitEquals.nameplate2 = "softinteract"
        Mock.soft.guid = "GameObject-0-1-0-1-1731-00002"
        Mock.soft.name = "Copper Vein"
        Mock.soft.cursorAtlas = nil
        Mock.soft.cursorTexture = 136403  -- numeric FileDataID for Interface\\Cursor\\Mine
        Mock.soft.inRange = true
        Mock.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("numeric FileDataID classifies ore", u(ns.target.kind), "ore")
    check("activeUnits fallback locates nameplate2", ov.root._shown, True)
    check("hidden Blizzard icon falls back to anchoring to plate", lua.eval("Mock.ns.overlay.root._points[1][2] == Mock._p2"), True)
    check("previous Blizzard icon alpha restored to 1", g.Mock._testIcon._alpha, 1)

    # Bobber detection by object ID 35591
    lua.execute("""
        Mock.soft.guid = "GameObject-0-1-0-1-35591-00003"
        Mock.soft.name = "Fishing Bobber"
        Mock.soft.cursorAtlas = nil
        Mock.soft.cursorTexture = nil
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("bobber detected via object ID 35591", u(ns.target.kind), "bobber")
    check("bobber uses fishing icon", u(ov.actionIcon._atlas), "Cursor_FishingCursor_64")

    # Secret GUID safety (must not error)
    lua.execute("""
        local sec = "secret_guid_token"
        Mock.secret[sec] = true
        Mock.soft.guid = sec
        Mock.soft.exists = false
        Mock.soft.isGameObject = false
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, sec)
    """)
    check("secret guid safely hides overlay", ov.root._shown, False)

    # Disabling NodeIcons restores original CVars cleanly
    lua.execute('SlashCmdList.NODEICONS("off")')
    check("/ni off disables addon", db.enabled, False)
    check("SoftTargetInteract restored on off", u(g.Mock.cvars.SoftTargetInteract), "1")
    check("SoftTargetIconInteract restored on off", u(g.Mock.cvars.SoftTargetIconInteract), "0")

    # Re-enabling in combat defers CVar writes until PLAYER_REGEN_ENABLED
    lua.execute("""
        Mock.inCombat = true
        SlashCmdList.NODEICONS("on")
    """)
    check("CVars deferred in combat", u(g.Mock.cvars.SoftTargetInteract), "1")
    check("pendingCVarApply set in combat", ns.pendingCVarApply, True)
    lua.execute("""
        Mock.inCombat = false
        Mock.fire("PLAYER_REGEN_ENABLED")
    """)
    check("CVars applied after combat ends", u(g.Mock.cvars.SoftTargetInteract), "3")

    # 3. Settings UI (/upt style, taint-free, Live Preview + Simulate) ------------
    check("Settings launcher registered without searchTags taint",
          (len(g.Mock.settingsCategories), g.Mock.settingsCategories[1].initializers[1].addSearchTags),
          (1, False))
    lua.execute('SlashCmdList.NODEICONS("")')
    win = g.NodeIconsSettings
    check("/ni creates and shows settings window", win is not None and win._shown, True)
    check("window NOT added to UISpecialFrames (no gamepad taint)", len(g.UISpecialFrames), 0)
    check("4 live preview mock nodes built", len(ns.previewNodes), 4)
    check("preview nodes use native resolved icons", u(ns.previewNodes[1].widget.texture._atlas), "Cursor_GatherHerbs_64")

    # Escape closes window cleanly out of combat
    lua.execute('NodeIconsSettings._scripts.OnKeyDown(NodeIconsSettings, "ESCAPE")')
    check("Escape closes settings window", win._shown, False)

    # Preview on screen cycles far -> ready -> locked -> restore
    lua.execute('SlashCmdList.NODEICONS("preview ore")')
    check("preview starts in far state", u(ns.target.state), "far")
    lua.execute("Mock.flushTimers(1.5)")
    check("preview transitions to ready", u(ns.target.state), "ready")
    lua.execute("Mock.flushTimers(4.0)")
    check("preview transitions to locked", u(ns.target.state), "locked")
    lua.execute("Mock.flushTimers(6.0)")
    check("preview cleans up after 5s", ov.root._shown, False)

    # Logout restores all CVars
    lua.execute('Mock.fire("PLAYER_LOGOUT")')
    check("logout restores SoftTargetInteract", u(g.Mock.cvars.SoftTargetInteract), "1")
    check("logout clears savedCVars backup", len(db.savedCVars), 0)

    # 4. Legacy client runtime (SetScale, no C_Texture, tier 2 + tier 3 fallbacks) -
    lua_legacy = new_runtime(r"""
        Mock.legacyScale = true
        C_Texture = nil
        Mock.fileIDs["Interface\\Cursor\\LootAll"] = nil
        Mock.fileIDs["Interface\\Cursor\\Pickup"] = nil
        Mock.fileIDs["Interface\\Cursor\\Interact"] = nil
    """)
    gl = lua_legacy.globals()
    nsl = gl.Mock.ns
    ovl = nsl.overlay
    check("legacy scale order1 uses 1.25", ovl.iconPop._anims[1]._scaleX, 1.25)
    check("legacy scale order2 uses 1/1.25", round(ovl.iconPop._anims[2]._scaleX, 5), round(1 / 1.25, 5))
    check("tier 2 resolves herb legacy cursor FileID", nsl.ResolveActionIcon("herb").file, 136401)
    check("tier 3 falls back to cropped chest icon", (u(nsl.ResolveActionIcon("treasure").file), nsl.ResolveActionIcon("treasure").crop),
          ("Interface\\Icons\\INV_Box_02", True))

    # 5. SavedVariables migration from partial older DB ---------------------------
    lua_saved = new_runtime("NodeIconsDB = { size = 140, kinds = { ore = false } }")
    db2 = lua_saved.globals().Mock.ns.db
    check("saved size preserved", db2.size, 140)
    check("saved kind toggle preserved", db2.kinds.ore, False)
    check("missing kind defaults filled", (db2.kinds.herb, db2.kinds.treasure, db2.kinds.bobber), (True, True, True))
    check("missing scalar defaults filled", (db2.brightness, db2.range, db2.animate), (90, 15, True))

    print("%d checks, %d failed" % (COUNT, len(FAILS)))
    for label, got, want in FAILS:
        print("FAIL %s\n   got  %r\n   want %r" % (label, got, want))
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
