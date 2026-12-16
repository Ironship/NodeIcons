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
    check("SoftTargetNameplateInteract untouched at login (no node target)", u(g.Mock.cvars.SoftTargetNameplateInteract), "0")
    check("nameplateGameObjectMaxDistance bumped to 60", u(g.Mock.cvars.nameplateGameObjectMaxDistance), "60")
    check("original SoftTargetInteract backed up", u(db.savedCVars.SoftTargetInteract), "1")
    check("original SoftTargetIconInteract backed up", u(db.savedCVars.SoftTargetIconInteract), "0")

    # Restricted-region safety: NodeIconsFrame sits inside NodeIconsHost (not a direct UIParent child)
    check("overlay host is direct child of UIParent", lua.eval("Mock.ns.overlay.host:GetParent() == UIParent"), True)
    check("overlay root parented to host, not UIParent", lua.eval("Mock.ns.overlay.root:GetParent() == Mock.ns.overlay.host"), True)

    # Bounded OnUpdate animation (never compounds or explodes) & sub-pixel crispness
    check("SetSnapToPixelGrid disabled", ov.actionIcon._snapToPixelGrid, False)
    check("SetTexelSnappingBias zero", ov.actionIcon._texelSnappingBias, 0)
    lua.execute("""
        local w = Mock.ns.overlay.widget
        w:SetBaseSize(40)
        w.bob:Play()
        w.pop:Play()
        Mock._minPx, Mock._maxPx = 9999, 0
        for _ = 1, 200 do
            w.step(w.frame, 0.05)
            local px = w.texture:GetWidth()
            if px < Mock._minPx then Mock._minPx = px end
            if px > Mock._maxPx then Mock._maxPx = px end
        end
        w.bob:Stop()
        w.pop:Stop()
        w.bob._playCount = 0
        w.pop._playCount = 0
        Mock._restPx = w.texture:GetWidth()
    """)
    check("animation stays strictly bounded (>= 34px)", g.Mock._minPx >= 34.0, True)
    check("animation never explodes (<= 54px)", g.Mock._maxPx <= 54.0, True)
    check("stopping animation restores exact base size 40px", g.Mock._restPx, 40)

    # 3-tier icon resolution: Tier 1 (atlas)
    herbRes = ns.ResolveActionIcon("herb")
    check("tier 1 resolves herb cursor atlas", u(herbRes.atlas), "Cursor_GatherHerbs_64")
    oreRes = ns.ResolveActionIcon("ore")
    check("tier 1 resolves ore cursor atlas", u(oreRes.atlas), "Cursor_Mine_64")
    skinRes = ns.ResolveActionIcon("skin")
    check("tier 1 resolves skin cursor atlas", u(skinRes.atlas), "Cursor_Skin_64")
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
    check("far state dimmed alpha", round(ov.root._alpha, 4), 0.38)
    check("blizzard icon hidden while NodeIcons shown", g.Mock._testIcon._alpha, 0)
    check("iconBob playing while animate=true", lua.eval("Mock.ns.overlay.iconBob:IsPlaying()"), True)
    check("no pop yet while far", ov.iconPop._playCount, 0)
    check("anchored to visible Blizzard icon", lua.eval("Mock.ns.overlay.root._points[1][2] == Mock._testIcon"), True)
    check("SoftTargetNameplateInteract set to 1 for node target", u(g.Mock.cvars.SoftTargetNameplateInteract), "1")

    # Walk into interact range -> ready + pop!
    lua.execute("""
        Mock.soft.inRange = true
        ns_tick = Mock.frames
        Mock.ns.OnIconSettingsChanged("brightness")
    """)
    check("ready state full brightness alpha", round(ov.root._alpha, 4), 1.0)
    check("entering ready triggers iconPop", ov.iconPop._playCount >= 1, True)
    check("ready icon not desaturated", ov.actionIcon._desaturated, False)

    # Locked / skill too low (Unable cursor while in reach)
    lua.execute("""
        Mock.soft.cursorAtlas = "Cursor_UnableGatherHerbs_64"
        Mock.ns.OnIconSettingsChanged("height")
    """)
    check("locked state alpha", round(ov.root._alpha, 4), 0.6)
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
    check("hiding overlay clears restricted anchor points", lua.eval("#Mock.ns.overlay.root._points"), 0)
    check("SoftTargetNameplateInteract restored with no node target", u(g.Mock.cvars.SoftTargetNameplateInteract), "0")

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
    check("5 live preview mock nodes built", len(ns.previewNodes), 5)
    check("preview nodes use native resolved icons", u(ns.previewNodes[1].widget.texture._atlas), "Cursor_GatherHerbs_64")
    check("skin preview node uses native skin cursor atlas", u(ns.previewNodes[3].widget.texture._atlas), "Cursor_Skin_64")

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

    # 4. Legacy client runtime (no C_Texture, tier 2 + tier 3 fallbacks) ---------
    lua_legacy = new_runtime(r"""
        C_Texture = nil
        Mock.fileIDs["Interface\\Cursor\\LootAll"] = nil
        Mock.fileIDs["Interface\\Cursor\\Pickup"] = nil
        Mock.fileIDs["Interface\\Cursor\\Interact"] = nil
    """)
    gl = lua_legacy.globals()
    nsl = gl.Mock.ns
    check("tier 2 resolves herb legacy cursor FileID", nsl.ResolveActionIcon("herb").file, 136401)
    check("tier 3 falls back to cropped chest icon", (u(nsl.ResolveActionIcon("treasure").file), nsl.ResolveActionIcon("treasure").crop),
          ("Interface\\Icons\\INV_Box_02", True))

    # 5. Skill levels, zone-based fishing skill & auction house values ------------
    lua_val = new_runtime()
    gv = lua_val.globals()
    nsv = gv.Mock.ns
    ovv = nsv.overlay

    # Money formatting with inline WoW coin textures
    check("FormatMoney gold + silver", "UI-GoldIcon" in u(nsv.FormatMoney(12500)) and "UI-SilverIcon" in u(nsv.FormatMoney(12500)), True)
    check("FormatMoney silver + copper", "UI-SilverIcon" in u(nsv.FormatMoney(4520)) and "UI-CopperIcon" in u(nsv.FormatMoney(4520)), True)
    check("FormatMoney copper only", "UI-CopperIcon" in u(nsv.FormatMoney(85)) and "UI-SilverIcon" not in u(nsv.FormatMoney(85)), True)
    check("FormatMoney ignores zero/nil", (nsv.FormatMoney(0), nsv.FormatMoney(None)), (None, None))

    # Herb with sufficient skill (Peacebloom: min 1, have 75 -> green, AH 45s)
    lua_val.execute("""
        local p, i = Mock.makePlate("nameplate1", true)
        Mock.plates.softinteract = p
        Mock.soft.exists = true
        Mock.soft.isGameObject = true
        Mock.soft.guid = "GameObject-0-1-0-1-1618-00010"
        Mock.soft.name = "Peacebloom"
        Mock.soft.cursorAtlas = "Cursor_GatherHerbs_64"
        Mock.soft.inRange = true
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("Peacebloom skill req is 1", nsv.target.details.need, 1)
    check("Peacebloom skill color green at 75", u(nsv.target.details.colorHex), "40bf40")
    check("Peacebloom AH price from Auctionator", nsv.target.details.price, 4500)
    lbl = u(ovv.label._text)
    check("overlay label shows Herbalism 1", "Herbalism 1" in lbl, True)
    check("overlay label shows 45s coin icon", "45" in lbl and "UI-SilverIcon" in lbl, True)
    check("overlay label shown when showSkill/showValue on", ovv.label._shown, True)

    # Herb with too-low skill (Dreamfoil: min 270, have 75 -> red + forced locked!)
    lua_val.execute("""
        Mock.soft.guid = "GameObject-0-1-0-1-176584-00011"
        Mock.soft.name = "Dreamfoil"
        Mock.soft.cursorAtlas = "Cursor_GatherHerbs_64"
        Mock.soft.inRange = true
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("Dreamfoil skill req is 270", nsv.target.details.need, 270)
    check("Dreamfoil marked tooLow", nsv.target.details.tooLow, True)
    check("Dreamfoil colored red", u(nsv.target.details.colorHex), "ff4040")
    check("tooLow forces locked state & desaturated icon", (u(nsv.target.state), ovv.actionIcon._desaturated), ("locked", True))
    check("Dreamfoil AH price 2g 85s", nsv.target.details.price, 28500)

    # Zone-based Fishing skill (Stranglethorn Vale 1434 -> 130, player has 150+20=170 -> ready!)
    lua_val.execute("""
        Mock.soft.guid = "GameObject-0-1-0-1-35591-00012"
        Mock.soft.name = "Fishing Bobber"
        Mock.soft.cursorAtlas = nil
        Mock.soft.cursorTexture = nil
        Mock.soft.inRange = true
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("Stranglethorn fishing req is 130", nsv.target.details.need, 130)
    check("player effective fishing skill includes modifier (150+20=170)", nsv.target.details.have, 170)
    check("bobber not tooLow at 170 in STV", nsv.target.details.tooLow, False)
    check("bobber label shows Fishing 130", "Fishing 130" in u(ovv.label._text), True)

    # Moving to Azshara (1447 -> 205) then subzone Bay of Storms (330) updates live via ZONE_CHANGED!
    lua_val.execute("""
        Mock.mapID = 1447
        Mock.zoneName = "Azshara"
        Mock.subZone = ""
        Mock.fire("ZONE_CHANGED_NEW_AREA")
    """)
    check("Azshara fishing req updates to 205", nsv.target.details.need, 205)
    check("170 < 205 marks fishing tooLow & red", (nsv.target.details.tooLow, u(nsv.target.details.colorHex)), (True, "ff4040"))
    lua_val.execute("""
        Mock.subZone = "Bay of Storms"
        Mock.fire("ZONE_CHANGED")
    """)
    check("Bay of Storms subzone overrides Azshara to 330", nsv.target.details.need, 330)
    check("bobber label updated to Fishing 330", "Fishing 330" in u(ovv.label._text), True)

    # Locked vs unlocked chests (Lockpicking skill)
    lua_val.execute("""
        Mock.soft.guid = "GameObject-0-1-0-1-2843-00020"
        Mock.soft.name = "Battered Chest"
        Mock.soft.cursorAtlas = "Cursor_LootAll_64"
        Mock.soft.tooltipLines = nil
        Mock.soft.inRange = true
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("unlocked chest has no lockpicking skill", nsv.target.details.need, None)
    check("unlocked chest is not marked locked", nsv.target.details.locked, False)

    # Same chest when locked (PickLock cursor, non-Rogue without skill 633 -> red + tooLow)
    lua_val.execute("""
        Mock.soft.cursorAtlas = "Cursor_UnablePickLock_64"
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("locked Battered Chest shows Lockpicking 25", (u(nsv.target.details.skillName), nsv.target.details.need), ("Lockpicking", 25))
    check("non-Rogue on locked chest gets red + locked", (nsv.target.details.tooLow, u(nsv.target.details.colorHex)), (True, "ff4040"))
    check("locked chest label includes Lockpicking 25", "Lockpicking 25" in u(ovv.label._text), True)

    # Rogue with Lockpicking 200 on a chest whose tooltip reports Requires Lockpicking (175) -> orange/yellow, ready!
    lua_val.execute("""
        Mock.skills[633] = { name = "Lockpicking", rank = 200, modifier = 0 }
        Mock.soft.guid = "GameObject-0-1-0-1-999999-00021"
        Mock.soft.name = "Mysterious Strongbox"
        Mock.soft.cursorAtlas = "Cursor_PickLock_64"
        Mock.soft.tooltipLines = {
            { leftText = "Mysterious Strongbox" },
            { leftText = "Locked" },
            { leftText = "Requires Lockpicking (175)" },
        }
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("live tooltip reads exact Lockpicking 175", nsv.target.details.need, 175)
    check("Rogue 200 >= 175 is not tooLow", nsv.target.details.tooLow, False)
    check("Rogue 200 on 175 chest is orange", u(nsv.target.details.colorHex), "ff8040")
    check("live tooltip chest label shows Lockpicking 175", "Lockpicking 175" in u(ovv.label._text), True)

    # Always-locked footlocker (Mossy Footlocker 179493 -> 175) with Rogue 150 -> tooLow + red!
    lua_val.execute("""
        Mock.skills[633] = { name = "Lockpicking", rank = 150, modifier = 0 }
        Mock.soft.guid = "GameObject-0-1-0-1-179493-00022"
        Mock.soft.name = "Mossy Footlocker"
        Mock.soft.cursorAtlas = "Cursor_LootAll_64"
        Mock.soft.tooltipLines = nil
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("Mossy Footlocker always requires Lockpicking 175", nsv.target.details.need, 175)
    check("Rogue 150 < 175 marked tooLow + red", (nsv.target.details.tooLow, u(nsv.target.details.colorHex)), (True, "ff4040"))

    # Goldwright market data pack & live scan support
    lua_gw = new_runtime("""
        Auctionator = nil
        Goldwright = {
            House = function() return { side = "A" } end,
            ItemData = function(id)
                if id == 2450 then
                    return { A = { mv = 1450, min = 1200, avg7 = 1500 }, H = { mv = 900 } }
                elseif id == 2447 then
                    return { A = { avg7 = 620 } }
                end
            end,
        }
    """)
    nsgw = lua_gw.globals().Mock.ns
    p_gw1, prov_gw1 = nsgw.GetAuctionPrice(2450)
    p_gw2, prov_gw2 = nsgw.GetAuctionPrice(2447)
    check("Goldwright returns Alliance mv for Briarthorn (2450)", (p_gw1, u(prov_gw1)), (1450, "Goldwright"))
    check("Goldwright falls back to avg7 when unlisted (2447)", (p_gw2, u(prov_gw2)), (620, "Goldwright"))

    # AuctionMaster API support (market price + lowest price fallback + live listener)
    lua_am = new_runtime("""
        Auctionator = nil
        Mock._amListeners = {}
        AuctionMaster = {
            API = {
                GetMarketPrice = function(id) return id == 2447 and 5200 or nil end,
                GetLowestPrice = function(id) return id == 2770 and 8800 or nil end,
                AddDataChangeListener = function(fn) Mock._amListeners[#Mock._amListeners + 1] = fn end,
            }
        }
    """)
    nsam = lua_am.globals().Mock.ns
    p_am1, prov_am1 = nsam.GetAuctionPrice(2447)
    p_am2, prov_am2 = nsam.GetAuctionPrice(2770)
    check("AuctionMaster GetMarketPrice returns copper price", (p_am1, u(prov_am1)), (5200, "AuctionMaster"))
    check("AuctionMaster GetLowestPrice fallback returns copper price", (p_am2, u(prov_am2)), (8800, "AuctionMaster"))
    check("AuctionMaster live data-change listener registered", len(lua_am.globals().Mock._amListeners), 1)

    # TSM price fallback when Auctionator is absent
    lua_tsm = new_runtime("""
        Auctionator = nil
        TSM_API = {
            GetCustomPriceValue = function(src, itemStr)
                if src == "DBMarket" and itemStr == "i:2770" then return 9900 end
            end
        }
    """)
    nst = lua_tsm.globals().Mock.ns
    p_tsm, prov_tsm = nst.GetAuctionPrice(2770)
    check("TSM fallback returns copper price", (p_tsm, u(prov_tsm)), (9900, "TSM"))

    # Retail GetProfessions fallback when C_SkillInfo is absent
    lua_prof = new_runtime("""
        C_SkillInfo = nil
        function GetProfessions() return 1, 2, nil, 4, nil end
        function GetProfessionInfo(idx)
            if idx == 1 then return "Herbalism", 0, 225, 300, 0, 0, 182, 5 end
            if idx == 4 then return "Fishing", 0, 300, 300, 0, 0, 356, 25 end
        end
    """)
    nsp = lua_prof.globals().Mock.ns
    check("Retail GetProfessions Herbalism rank + mod", nsp.GetPlayerSkillRank("herb"), 230)
    check("Retail GetProfessions Fishing rank + mod", nsp.GetPlayerSkillRank("fish"), 325)

    # 6. Skinning: soft-target corpse, loot transition, hard target & skill reqs --
    lua_skin = new_runtime()
    gs = lua_skin.globals()
    nss = gs.Mock.ns
    ovs = nss.overlay

    # Skill level formula benchmarks
    check("Skinning level 5 -> 1", nss.SkinningSkillForLevel(5), 1)
    check("Skinning level 15 -> 50", nss.SkinningSkillForLevel(15), 50)
    check("Skinning level 20 -> 100", nss.SkinningSkillForLevel(20), 100)
    check("Skinning level 40 -> 200", nss.SkinningSkillForLevel(40), 200)
    check("Skinning level 60 -> 300", nss.SkinningSkillForLevel(60), 300)
    check("Skinning boss level -1 -> nil", nss.SkinningSkillForLevel(-1), None)

    # Living beast is NOT skinnable
    lua_skin.execute("""
        local p, i = Mock.makePlate("nameplate1", true)
        Mock.plates.softinteract = p
        Mock.soft.exists = true
        Mock.soft.isGameObject = false
        Mock.soft.isDead = false
        Mock.soft.level = 10
        Mock.soft.guid = "Creature-0-1-0-1-299-00001"
        Mock.soft.name = "Timber Wolf"
        Mock.soft.cursorAtlas = "Cursor_Skin_64"
        Mock.soft.inRange = true
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("living creature is not shown as skinnable", ovs.root._shown, False)
    check("SoftTargetNameplateInteract stays 0 for living unit target", u(gs.Mock.cvars.SoftTargetNameplateInteract), "0")

    # Dead unlooted beast with LootAll cursor is NOT misclassified as treasure or skin
    lua_skin.execute("""
        Mock.soft.isDead = true
        Mock.soft.cursorAtlas = "Cursor_LootAll_64"
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("unlooted dead creature is not classified as treasure", nss.target.kind, None)
    check("unlooted dead creature hides overlay", ovs.root._shown, False)

    # Looting corpse transitions it to skinnable via LOOT_CLOSED
    lua_skin.execute("""
        Mock.soft.cursorAtlas = "Cursor_Skin_64"
        Mock.fire("LOOT_CLOSED")
    """)
    check("LOOT_CLOSED detects newly skinnable soft-target", u(nss.target.kind), "skin")
    check("skin overlay shown over soft-target corpse", ovs.root._shown, True)
    check("skin cursor atlas applied", u(ovs.actionIcon._atlas), "Cursor_Skin_64")
    check("level 10 mob requires Skinning 1", nss.target.details.need, 1)
    check("Skinning 100 on level 10 mob is ready (not locked)", u(nss.target.state), "ready")
    check("skin overlay label shows Skinning 1", "Skinning 1" in u(ovs.label._text), True)
    check("SoftTargetNameplateInteract set to 1 for skinnable corpse", u(gs.Mock.cvars.SoftTargetNameplateInteract), "1")

    # High-level dead beast (level 40 -> needs 200, player has 100 -> red + locked!)
    lua_skin.execute("""
        Mock.soft.guid = "Creature-0-1-0-1-731-00002"
        Mock.soft.name = "King Bangalash"
        Mock.soft.level = 40
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("level 40 mob requires Skinning 200", nss.target.details.need, 200)
    check("Skinning 100 < 200 marks tooLow + red + locked",
          (nss.target.details.tooLow, u(nss.target.details.colorHex), u(nss.target.state)),
          (True, "ff4040", "locked"))

    # Hard target ("target") dead skinnable mob when softinteract is empty (detected via tooltip fallback!)
    lua_skin.execute("""
        Mock.soft.exists = false
        Mock.soft.isDead = false
        Mock.soft.guid = nil
        Mock.soft.name = nil
        Mock.soft.cursorAtlas = nil
        Mock.plates.softinteract = nil
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, nil)

        local tp, ti = Mock.makePlate("nameplate5", true)
        Mock.plates.target = tp
        Mock.target.exists = true
        Mock.target.isGameObject = false
        Mock.target.isDead = true
        Mock.target.level = 15
        Mock.target.guid = "Creature-0-1-0-1-300-00003"
        Mock.target.name = "Young Wolf"
        Mock.target.cursorAtlas = nil
        Mock.target.cursorTexture = nil
        Mock.target.inRange = nil
        Mock.target.interactDistance = true
        Mock.target.tooltipLines = {
            { leftText = "Young Wolf" },
            { leftText = "Level 15 Beast" },
            { leftText = "Skinnable" },
        }
        Mock.fire("PLAYER_TARGET_CHANGED")
    """)
    check("hard target skinnable corpse detected via tooltip", (u(nss.target.kind), u(nss.target.unit)), ("skin", "target"))
    check("hard target skin overlay shown on target nameplate", ovs.root._shown, True)
    check("hard target level 15 needs Skinning 50", nss.target.details.need, 50)
    check("hard target Skinning 100 >= 50 is green & ready",
          (u(nss.target.details.colorHex), u(nss.target.state)), ("40bf40", "ready"))

    # Once skinned, tooltip/cursor clear -> UNIT_DYNAMIC_FLAGS hides overlay immediately
    lua_skin.execute("""
        Mock.target.tooltipLines = {
            { leftText = "Young Wolf" },
            { leftText = "Level 15 Beast" },
        }
        Mock.fire("UNIT_DYNAMIC_FLAGS", "target")
    """)
    check("skinned corpse hides overlay on UNIT_DYNAMIC_FLAGS", ovs.root._shown, False)

    # Skinning AH value lookup by creature level & boss skill fallback + GoldwrightAPI
    check("Skinning item level 4 -> Ruined Leather Scraps (2934)", nss.SkinningItemForLevel(4), 2934)
    check("Skinning item level 10 -> Light Leather (2318)", nss.SkinningItemForLevel(10), 2318)
    check("Skinning item level 22 -> Medium Leather (2319)", nss.SkinningItemForLevel(22), 2319)
    check("Skinning item level 35 -> Heavy Leather (4234)", nss.SkinningItemForLevel(35), 4234)
    check("Skinning item level 45 -> Thick Leather (4304)", nss.SkinningItemForLevel(45), 4304)
    check("Skinning item level 58 -> Rugged Leather (8170)", nss.SkinningItemForLevel(58), 8170)
    check("Skinning item boss level -1 with reqSkill 300 -> Rugged Leather (8170)", nss.SkinningItemForLevel(-1, 300), 8170)

    lua_skin_val = new_runtime("""
        GoldwrightAPI = {
            version = 3,
            GetPrice = function(id, kind)
                if id == 2318 and kind == "market" then return 1250 end
                if id == 4304 and kind == "normal" then return 6500 end
                return nil
            end,
        }
    """)
    gsv = lua_skin_val.globals()
    nssv, ovsv = gsv.Mock.ns, gsv.Mock.ns.overlay
    lua_skin_val.execute("""
        Mock.skills[393] = { rank = 250, modifier = 0, name = "Skinning" }
        Mock.knownSpells[8613] = true
        local sp, si = Mock.makePlate("nameplate6", true)
        Mock.plates.softinteract = sp
        Mock.soft.exists = true
        Mock.soft.isGameObject = false
        Mock.soft.isDead = true
        Mock.soft.level = 12
        Mock.soft.guid = "Creature-0-1-0-1-299-00009"
        Mock.soft.name = "Crag Boar"
        Mock.soft.cursorAtlas = "Cursor_Skin_64"
        Mock.soft.inRange = true
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("skinning soft-target resolves Light Leather itemID", nssv.target.details.itemID, 2318)
    check("skinning soft-target gets GoldwrightAPI market price", nssv.target.details.price, 1250)
    check("skinning overlay label includes formatted AH value", "UI-SilverIcon" in u(ovsv.label._text), True)

    lua_skin_val.execute("""
        Mock.soft.level = 42
        Mock.soft.guid = "Creature-0-1-0-1-731-00010"
        Mock.soft.name = "Stranglethorn Tiger"
        Mock.fire("PLAYER_SOFT_INTERACT_CHANGED", nil, Mock.soft.guid)
    """)
    check("level 42 skinning corpse resolves Thick Leather via normal price",
          (nssv.target.details.itemID, nssv.target.details.price), (4304, 6500))

    # Legacy skin cursor FileID & fallback
    lua_skin_legacy = new_runtime(r"""
        C_Texture = nil
        Mock.fileIDs["Interface\\Cursor\\Skin"] = 136409
    """)
    check("tier 2 resolves skin legacy cursor FileID", lua_skin_legacy.globals().Mock.ns.ResolveActionIcon("skin").file, 136409)
    lua_skin_fb = new_runtime(r"""
        C_Texture = nil
        Mock.fileIDs["Interface\\Cursor\\Skin"] = nil
        Mock.fileIDs["Interface\\Cursor\\Skinning"] = nil
    """)
    fb_res = lua_skin_fb.globals().Mock.ns.ResolveActionIcon("skin")
    check("tier 3 falls back to cropped skinning pelt icon",
          (u(fb_res.file), fb_res.crop), ("Interface\\Icons\\INV_Misc_Pelt_Wolf_01", True))

    # 7. SavedVariables migration from partial older DB ---------------------------
    lua_saved = new_runtime("NodeIconsDB = { size = 140, kinds = { ore = false } }")
    db2 = lua_saved.globals().Mock.ns.db
    check("saved size preserved", db2.size, 140)
    check("saved kind toggle preserved", db2.kinds.ore, False)
    check("missing kind defaults filled", (db2.kinds.herb, db2.kinds.skin, db2.kinds.treasure, db2.kinds.bobber), (True, True, True, True))
    check("missing scalar defaults filled",
          (db2.height, db2.brightness, db2.range, db2.animate, db2.showLabel, db2.showSkill, db2.showValue, db2.onlyTrained, db2.hideInInstances),
          (5, 100, 15, True, True, True, True, True, True))

    print("%d checks, %d failed" % (COUNT, len(FAILS)))
    for label, got, want in FAILS:
        print("FAIL %s\n   got  %r\n   want %r" % (label, got, want))
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
