-- NodeIcons: native action icon overlay on soft-target interact world nodes.
-- Copyright (c) 2026 Ironship. GPL-3.0-or-later, see LICENSE.

local _, ns = ...

local SOFT = "softinteract"
local BOBBER_OBJECT_ID = 35591
local STATE_ALPHA = { far = 0.38, ready = 1.0, locked = 0.60 }
ns.STATE_ALPHA = STATE_ALPHA

local Read, Secret = ns.Read, ns.Secret

------------------------------------------------------------------------
-- 3-tier native icon resolution (cursor atlas -> cursor file -> fallback)
------------------------------------------------------------------------

local FISH_ICON = {
  atlases = {
    "Cursor_FishingCursor_64", "Cursor_FishingCursor_128",
    "Cursor_Fishing_64", "Cursor_Fishing_128",
    "Cursor_FishingCursor_32", "Cursor_Fishing_32",
  },
  cursors = { "Interface\\Cursor\\FishingCursor", "Interface\\Cursor\\Fishing" },
  fallback = "Interface\\Icons\\Trade_Fishing",
}

local ACTION_ICONS = {
  herb = {
    atlases = { "Cursor_GatherHerbs_64", "Cursor_GatherHerbs_128", "Cursor_GatherHerbs_32" },
    cursors = { "Interface\\Cursor\\GatherHerbs" },
    fallback = "Interface\\Icons\\Trade_Herbalism",
  },
  ore = {
    atlases = { "Cursor_Mine_64", "Cursor_Mine_128", "Cursor_Mine_32" },
    cursors = { "Interface\\Cursor\\Mine" },
    fallback = "Interface\\Icons\\Trade_Mining",
  },
  skin = {
    atlases = {
      "Cursor_Skin_64", "Cursor_Skin_128",
      "Cursor_Skinning_64", "Cursor_Skinning_128",
      "Cursor_Skin_32", "Cursor_Skinning_32",
    },
    cursors = { "Interface\\Cursor\\Skin", "Interface\\Cursor\\Skinning" },
    fallback = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
  },
  fish = FISH_ICON,
  bobber = FISH_ICON,
  treasure = {
    atlases = {
      "Cursor_LootAll_64", "Cursor_LootAll_128",
      "Cursor_Pickup_64", "Cursor_Interact_64", "Cursor_LootAll_32",
    },
    cursors = {
      "Interface\\Cursor\\LootAll",
      "Interface\\Cursor\\Pickup",
      "Interface\\Cursor\\Interact",
    },
    fallback = "Interface\\Icons\\INV_Box_02",
  },
}
ns.ACTION_ICONS = ACTION_ICONS

local resolvedCache = {}

function ns.ClearIconCache()
  for k in pairs(resolvedCache) do resolvedCache[k] = nil end
end

function ns.ResolveActionIcon(kind)
  kind = ACTION_ICONS[kind] and kind or "herb"
  if resolvedCache[kind] then return resolvedCache[kind] end
  local def = ACTION_ICONS[kind]
  if type(C_Texture) == "table" and type(C_Texture.GetAtlasInfo) == "function" then
    for _, atlas in ipairs(def.atlases) do
      local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
      if ok and info then
        resolvedCache[kind] = { atlas = atlas }
        return resolvedCache[kind]
      end
    end
  end
  if type(GetFileIDFromPath) == "function" then
    for _, path in ipairs(def.cursors) do
      local id = Read(GetFileIDFromPath, path) or Read(GetFileIDFromPath, path .. ".blp")
      if type(id) == "number" and id > 0 then
        resolvedCache[kind] = { file = id, crop = false }
        return resolvedCache[kind]
      end
    end
  end
  resolvedCache[kind] = { file = def.fallback, crop = true }
  return resolvedCache[kind]
end

function ns.ApplyActionIcon(tex, kind, locked)
  kind = ACTION_ICONS[kind] and kind or "herb"
  locked = locked and true or false
  if tex._niKind ~= kind then
    tex._niKind = kind
    local res = ns.ResolveActionIcon(kind)
    if res.atlas and type(tex.SetAtlas) == "function" then
      tex:SetAtlas(res.atlas, false)
    else
      tex:SetTexCoord(0, 1, 0, 1)
      tex:SetTexture(res.file, "CLAMP", "CLAMP", "TRILINEAR")
      if res.crop then
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      end
    end
  end
  if tex._niLocked ~= locked then
    tex._niLocked = locked
    if type(tex.SetDesaturated) == "function" then
      tex:SetDesaturated(locked)
    end
    if locked then
      tex:SetVertexColor(0.65, 0.65, 0.65)
    else
      tex:SetVertexColor(1, 1, 1)
    end
  end
end

------------------------------------------------------------------------
-- Bounded OnUpdate icon animation (breathing pulse + in-reach pop)
------------------------------------------------------------------------

-- Drives both breathing (0.94..1.06) and reach-pop (1.0 -> 1.25 -> 1.0) directly
-- via Texture:SetSize on a centered texture. Avoids WoW Scale AnimationGroups on
-- Frames, which can compound/explode into giant or microscopic sizes in-game.
function ns.CreateIconWidget(parent, size)
  local basePx = math.max(12, math.min(128, tonumber(size) or 40))
  local iconFrame = CreateFrame("Frame", nil, parent)
  iconFrame:SetSize(basePx, basePx)
  iconFrame:SetPoint("CENTER", parent, "CENTER", 0, 0)

  local actionIcon = iconFrame:CreateTexture(nil, "ARTWORK", nil, 4)
  actionIcon:SetBlendMode("BLEND")
  actionIcon:SetPoint("CENTER", iconFrame, "CENTER", 0, 0)
  actionIcon:SetSize(basePx, basePx)
  if type(actionIcon.SetSnapToPixelGrid) == "function" then
    actionIcon:SetSnapToPixelGrid(false)
    actionIcon:SetTexelSnappingBias(0)
  end

  local bobActive = false
  local bobPhase = 0
  local popActive = false
  local popElapsed = 0

  local function ApplySize()
    local bobScale = bobActive and (1 + 0.06 * math.sin(bobPhase)) or 1
    local popScale = 1
    if popActive then
      if popElapsed < 0.14 then
        local p = popElapsed / 0.14
        popScale = 1 + 0.25 * (1 - (1 - p) * (1 - p))
      elseif popElapsed < 0.36 then
        local p = (popElapsed - 0.14) / 0.22
        local smooth = p * p * (3 - 2 * p)
        popScale = 1 + 0.25 * (1 - smooth)
      else
        popActive = false
        popElapsed = 0
        popScale = 1
      end
    end
    local total = math.max(0.85, math.min(1.35, bobScale * popScale))
    local px = basePx * total
    actionIcon:SetSize(px, px)
  end

  local driverActive = false

  local function OnUpdate(_, elapsed)
    local dt = math.min(0.1, math.max(0, tonumber(elapsed) or 0))
    if bobActive then
      bobPhase = (bobPhase + dt * (math.pi / 1.1)) % (math.pi * 2)
    end
    if popActive then
      popElapsed = popElapsed + dt
    end
    ApplySize()
    if not bobActive and not popActive then
      driverActive = false
      iconFrame:SetScript("OnUpdate", nil)
    end
  end

  local function SyncDriver()
    if bobActive or popActive then
      if not driverActive then
        driverActive = true
        iconFrame:SetScript("OnUpdate", OnUpdate)
      end
    else
      if driverActive then
        driverActive = false
        iconFrame:SetScript("OnUpdate", nil)
      end
      ApplySize()
    end
  end

  iconFrame:SetScript("OnHide", function()
    bobActive = false
    popActive = false
    bobPhase = 0
    popElapsed = 0
    SyncDriver()
  end)

  local bob = { _playCount = 0 }
  function bob:Play()
    if not bobActive then
      bobActive = true
      bobPhase = 0
      self._playCount = self._playCount + 1
      ApplySize()
      SyncDriver()
    end
  end
  function bob:Stop()
    bobActive = false
    bobPhase = 0
    SyncDriver()
  end
  function bob:IsPlaying()
    return bobActive
  end

  local pop = { _playCount = 0 }
  function pop:Play()
    popActive = true
    popElapsed = 0
    self._playCount = self._playCount + 1
    ApplySize()
    SyncDriver()
  end
  function pop:Stop()
    popActive = false
    popElapsed = 0
    SyncDriver()
  end
  function pop:IsPlaying()
    return popActive
  end

  local w = {
    frame = iconFrame,
    texture = actionIcon,
    bob = bob,
    pop = pop,
    step = OnUpdate,
  }
  function w:SetBaseSize(px)
    basePx = math.max(12, math.min(128, tonumber(px) or 40))
    iconFrame:SetSize(basePx, basePx)
    ApplySize()
  end
  function w:GetBaseSize()
    return basePx
  end
  return w
end

------------------------------------------------------------------------
-- World overlay frame
------------------------------------------------------------------------

-- Keep the nameplate-anchored overlay inside a plain host frame so addons that
-- iterate UIParent:GetChildren() and call :GetPoint() (e.g. TrainerSpells) never
-- hit a restricted-region measurement error on our nameplate-anchored frame.
local host = CreateFrame("Frame", "NodeIconsHost", UIParent)
host:SetAllPoints(UIParent)
host:SetFrameStrata("BACKGROUND")
host:EnableMouse(false)

local root = CreateFrame("Frame", "NodeIconsFrame", host)
root:SetSize(64, 64)
root:SetFrameStrata("BACKGROUND")
root:EnableMouse(false)
root:Hide()

local art = CreateFrame("Frame", nil, root)
art:SetSize(64, 64)
art:SetPoint("CENTER")

local widget = ns.CreateIconWidget(art, 40)

root.label = root:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
root.label:SetPoint("TOP", root, "CENTER", 0, -28)
root.label:SetShadowOffset(1, -1)
root.label:SetShadowColor(0, 0, 0, 1)
root.label:Hide()

ns.overlay = {
  host = host,
  root = root,
  art = art,
  widget = widget,
  iconFrame = widget.frame,
  actionIcon = widget.texture,
  iconBob = widget.bob,
  iconPop = widget.pop,
  label = root.label,
}

local function StopMotion()
  widget.bob:Stop()
  widget.pop:Stop()
end

local function StartMotion()
  StopMotion()
  if ns.db and ns.db.animate then
    widget.bob:Play()
  end
end

local function PlayPop()
  if not ns.db or not ns.db.popOnReady then return end
  widget.pop:Stop()
  widget.pop:Play()
end

local target = {
  kind = nil,
  name = nil,
  guid = nil,
  objID = nil,
  unit = nil,
  isCreature = false,
  details = nil,
  state = nil,
  plate = nil,
}
ns.target = target

local function UpdateOverlayLabel()
  local db = ns.db
  if not db then return end
  local text = ns.BuildOverlayText and ns.BuildOverlayText(
    target.name,
    target.details,
    db.showLabel,
    db.showSkill,
    db.showValue
  ) or (db.showLabel and target.name or "")
  root.label:SetText(text)
  root.label:SetShown(text ~= "")
end

local function ApplyLook()
  local db = ns.db
  local scale = math.max(0.3, (tonumber(db.size) or 100) / 100)
  widget:SetBaseSize(40 * scale)
  root.label:ClearAllPoints()
  root.label:SetPoint("TOP", root, "CENTER", 0, -10 - 18 * scale)
  UpdateOverlayLabel()
end

root:SetScript("OnHide", StopMotion)

------------------------------------------------------------------------
-- Blizzard soft-target nameplate & icon anchoring (KBM + nameplate-addon safe)
------------------------------------------------------------------------

local dimmedIcon
local function RestoreGameIcon()
  if dimmedIcon then
    pcall(dimmedIcon.SetAlpha, dimmedIcon, 1)
  end
  dimmedIcon = nil
end

local function ReadGameIcon(plate)
  return plate.UnitFrame.SoftTargetFrame.Icon
end

local function GameIcon(plate)
  local ok, icon = pcall(ReadGameIcon, plate)
  if ok and type(icon) == "table" and type(icon.SetAlpha) == "function" then
    return icon
  end
  return nil
end

local activeUnits = {}

local function CheckPlate(plate)
  if type(plate) ~= "table" or Secret(plate) then return nil end
  if type(plate.IsForbidden) == "function" then
    local ok, forbidden = pcall(plate.IsForbidden, plate)
    if not ok or forbidden then return nil end
  end
  return plate
end

local function PlateForUnit(unit)
  unit = unit or SOFT
  if type(C_NamePlate) ~= "table" or type(C_NamePlate.GetNamePlateForUnit) ~= "function" then
    return nil
  end
  local plate = CheckPlate(Read(C_NamePlate.GetNamePlateForUnit, unit))
  if plate then return plate end
  if type(UnitIsUnit) == "function" then
    for active in pairs(activeUnits) do
      if Read(UnitIsUnit, active, unit) == true then
        plate = CheckPlate(Read(C_NamePlate.GetNamePlateForUnit, active))
        if plate then return plate end
      end
    end
  end
  return nil
end

local function SoftPlate()
  return PlateForUnit(target.unit or SOFT)
end

-- The soft-target nameplate CVar is only wanted while the current target
-- is something we draw on (a game-object node, bobber, or skinnable
-- corpse); see DesiredCVars in Core.lua.
function ns.NeedsSoftPlate()
  return target.kind ~= nil
end

local function SyncCVars()
  if ns.ApplyCVars then ns.ApplyCVars() end
end

------------------------------------------------------------------------
-- Soft-target node classification (cursor atlas/path/FileID + bobber + skinning)
------------------------------------------------------------------------

local probe = root:CreateTexture(nil, "BACKGROUND")
probe:Hide()

local CURSOR_KEYWORDS = {
  { "gather",   "herb" },
  { "herb",     "herb" },
  { "mine",     "ore" },
  { "mining",   "ore" },
  { "skin",     "skin" },
  { "fishing",  "bobber" },
  { "lootall",  "treasure" },
  { "picklock", "treasure" },
}

local CURSOR_FILE_PATHS = {
  { "Interface\\Cursor\\GatherHerbs",         "herb",     false, false },
  { "Interface\\Cursor\\UnableGatherHerbs",   "herb",     true,  false },
  { "Interface\\Cursor\\Mine",                "ore",      false, false },
  { "Interface\\Cursor\\UnableMine",          "ore",      true,  false },
  { "Interface\\Cursor\\Skin",                "skin",     false, false },
  { "Interface\\Cursor\\UnableSkin",          "skin",     true,  false },
  { "Interface\\Cursor\\Skinning",            "skin",     false, false },
  { "Interface\\Cursor\\UnableSkinning",      "skin",     true,  false },
  { "Interface\\Cursor\\FishingCursor",       "bobber",   false, false },
  { "Interface\\Cursor\\UnableFishingCursor", "bobber",   true,  false },
  { "Interface\\Cursor\\Fishing",             "bobber",   false, false },
  { "Interface\\Cursor\\UnableFishing",       "bobber",   true,  false },
  { "Interface\\Cursor\\LootAll",             "treasure", false, false },
  { "Interface\\Cursor\\UnableLootAll",       "treasure", true,  false },
  { "Interface\\Cursor\\PickLock",            "treasure", false, true  },
  { "Interface\\Cursor\\UnablePickLock",      "treasure", true,  true  },
}

local cursorFileIDs
local function LookupCursorFileID(val)
  if type(val) ~= "number" then return nil, false, false end
  if not cursorFileIDs then
    cursorFileIDs = {}
    if type(GetFileIDFromPath) == "function" then
      for _, entry in ipairs(CURSOR_FILE_PATHS) do
        local id = Read(GetFileIDFromPath, entry[1]) or Read(GetFileIDFromPath, entry[1] .. ".blp")
        if type(id) == "number" and id > 0 then
          cursorFileIDs[id] = entry
        end
      end
    end
  end
  local match = cursorFileIDs[val]
  if match then return match[2], match[3], match[4] end
  return nil, false, false
end

local function MatchCursorText(text, kind, unable, isPickLock)
  if type(text) == "number" then
    local fKind, fUnable, fPick = LookupCursorFileID(text)
    if fUnable then unable = true end
    if fPick then isPickLock = true end
    if not kind and fKind then kind = fKind end
    return kind, unable, isPickLock
  end
  if type(text) ~= "string" or Secret(text) then return kind, unable, isPickLock end
  local lower = text:lower()
  if lower:find("unable", 1, true) then unable = true end
  if lower:find("picklock", 1, true) then isPickLock = true end
  if not kind then
    for _, rule in ipairs(CURSOR_KEYWORDS) do
      if lower:find(rule[1], 1, true) then
        return rule[2], unable, isPickLock
      end
    end
  end
  return kind, unable, isPickLock
end

local function ReadCursor(unit)
  unit = unit or SOFT
  if type(SetUnitCursorTexture) ~= "function" then return nil, false, false end
  local ok, set = pcall(SetUnitCursorTexture, probe, unit, nil, true)
  if not ok or set ~= true then return nil, false, false end
  local kind, unable, isPickLock = MatchCursorText(Read(probe.GetTexture, probe), nil, false, false)
  if type(probe.GetAtlas) == "function" then
    kind, unable, isPickLock = MatchCursorText(Read(probe.GetAtlas, probe), kind, unable, isPickLock)
  end
  return kind, unable, isPickLock
end

local FISHING_SPELLS = {
  [7620] = true, [7731] = true, [7732] = true, [18248] = true,
  [33095] = true, [51294] = true, [88868] = true, [131474] = true,
}

local function IsFishing()
  if type(UnitChannelInfo) ~= "function" then return false end
  local ok, name, _, _, _, _, _, _, spellID = pcall(UnitChannelInfo, "player")
  if not ok or Secret(name) then return false end
  if not Secret(spellID) and FISHING_SPELLS[spellID] then return true end
  local fishName = (type(GetSpellInfo) == "function" and Read(GetSpellInfo, 7620))
    or (type(C_Spell) == "table" and Read(C_Spell.GetSpellName, 7620))
  return name ~= nil and name == fishName
end

ns.statusReason = "no soft-target node"

local previewActive = false
local previewToken = 0
local inCombat = false

local function IsDeadCreature(unit, guid)
  if type(guid) == "string" and guid:find("^GameObject") then return false end
  if Read(UnitIsGameObject, unit) == true then return false end
  if Read(UnitIsPlayer, unit) == true then return false end
  if Read(UnitExists, unit) ~= true then return false end
  if Read(UnitIsDead, unit) ~= true then return false end
  return true
end

local function TryClassifyCreature(unit, guid)
  if Secret(guid) or type(guid) ~= "string" then
    guid = Read(UnitGUID, unit)
  end
  if not IsDeadCreature(unit, guid) then return false end
  local rawName = Read(UnitName, unit)
  local cursorKind = ReadCursor(unit)
  local kind = nil
  if cursorKind == "skin" or cursorKind == "herb" or cursorKind == "ore" then
    kind = cursorKind
  elseif cursorKind == nil and ns.ReadTooltipSkinInfo and ns.ReadTooltipSkinInfo(unit) == true then
    kind = "skin"
  end
  if not kind then
    if unit == SOFT then
      ns.statusReason = "dead creature " .. tostring(rawName or "?") .. " (not skinnable)"
    end
    return false
  end
  if not ns.IsKindEnabled(kind) then
    ns.statusReason = tostring(rawName or kind) .. " (" .. kind .. " disabled)"
    return true
  end
  if ns.db and ns.db.onlyTrained and ns.IsTrained(kind) == false then
    ns.statusReason = tostring(rawName or kind) .. " (profession not trained)"
    return true
  end

  target.guid = guid
  target.unit = unit
  target.isCreature = true
  target.name = type(rawName) == "string" and rawName or nil
  target.objID = nil
  target.kind = kind
  target.details = ns.GetNodeDetails and ns.GetNodeDetails(kind, nil, target.name, {
    unit = unit,
    level = Read(UnitLevel, unit),
  }) or nil
  ns.statusReason = "active: " .. tostring(rawName or kind) .. " [" .. kind .. (unit == "target" and ", target" or "") .. "]"
  return true
end

local function Classify(guid)
  target.kind, target.name, target.objID, target.details = nil, nil, nil, nil
  target.unit, target.isCreature = nil, false
  if Secret(guid) or type(guid) ~= "string" then
    guid = Read(UnitGUID, SOFT)
  end
  target.guid = guid

  local hasSoft = guid ~= nil or Read(UnitExists, SOFT) == true or Read(UnitIsGameObject, SOFT) == true
  local softIsGameObject = (type(guid) == "string" and guid:find("^GameObject") ~= nil)
    or (guid == nil and hasSoft and Read(UnitIsGameObject, SOFT) == true)
    or (guid == nil and hasSoft and Read(UnitIsDead, SOFT) ~= true)

  if hasSoft and softIsGameObject then
    local rawName = Read(UnitName, SOFT)
    local objID = type(guid) == "string" and tonumber(guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)")) or nil
    local cursorKind, _, isPickLock = ReadCursor(SOFT)
    local kind = nil
    if objID == BOBBER_OBJECT_ID then
      kind = "bobber"
    else
      local entry = ns.LookupNodeEntry and ns.LookupNodeEntry(objID, rawName) or nil
      if entry and entry.kind then
        kind = entry.kind
      elseif cursorKind == "bobber" or (not cursorKind and not objID and IsFishing()) then
        kind = "bobber"
      else
        kind = cursorKind
      end
    end

    target.name = type(rawName) == "string" and rawName or nil
    target.objID = objID
    if not kind then
      ns.statusReason = "object " .. tostring(rawName or "?") .. " (not herb/ore/chest/bobber)"
    elseif not ns.IsKindEnabled(kind) then
      ns.statusReason = tostring(rawName or kind) .. " (" .. kind .. " disabled)"
      return
    elseif ns.db and ns.db.onlyTrained and ns.IsTrained(kind) == false then
      ns.statusReason = tostring(rawName or kind) .. " (profession not trained)"
      return
    else
      target.unit = SOFT
      target.kind = kind
      target.details = ns.GetNodeDetails and ns.GetNodeDetails(kind, objID, target.name, { isPickLock = isPickLock }) or nil
      ns.statusReason = "active: " .. tostring(rawName or kind) .. " [" .. kind .. "]"
      return
    end
  elseif hasSoft then
    ns.statusReason = "soft-target is not a GameObject or skinnable corpse"
    if TryClassifyCreature(SOFT, guid) then
      return
    end
  else
    ns.statusReason = "no soft-target object"
  end

  -- Fallback: hard target is a dead skinnable creature
  TryClassifyCreature("target", nil)
end

local function ReadState()
  local unit = target.unit or SOFT
  if target.details and target.details.tooLow then return "locked" end
  local _, unable = ReadCursor(unit)
  local inRange = type(UnitIsInInteractRange) == "function" and Read(UnitIsInInteractRange, unit)
  if inRange == nil and unit == "target" and type(CheckInteractDistance) == "function" then
    inRange = Read(CheckInteractDistance, unit, 3)
  end
  if inRange == false then return "far" end
  if unable then
    return inRange == true and "locked" or "far"
  end
  return "ready"
end

local function IsAllowed()
  local db = ns.db
  if not db or not db.enabled then return false end
  if db.hideInCombat and inCombat then return false end
  if db.hideInInstances and type(IsInInstance) == "function" and Read(IsInInstance) == true then
    return false
  end
  return true
end

local function HideOverlay()
  if not root:IsShown() and not dimmedIcon and not target.plate and not target.state then
    return
  end
  RestoreGameIcon()
  target.plate, target.state = nil, nil
  root._niAlpha = nil
  root:ClearAllPoints()
  root:Hide()
end

local function ShowOverlay(plate, state)
  local db = ns.db
  local fresh = not root:IsShown()
  if target.plate ~= plate or fresh then
    RestoreGameIcon()
    target.plate = plate
    local icon = GameIcon(plate)
    local iconVis = icon and type(icon.IsVisible) == "function" and Read(icon.IsVisible, icon) == true
    root:ClearAllPoints()
    local ok = pcall(root.SetPoint, root, "CENTER", (iconVis and icon) or plate, "CENTER", 0, tonumber(db.height) or 0)
    if not ok then
      HideOverlay()
      return
    end
    if icon and db.hideBlizzardIcon then
      pcall(icon.SetAlpha, icon, 0)
      dimmedIcon = icon
    end
  end

  ns.ApplyActionIcon(widget.texture, target.kind, state == "locked")
  local alpha = (STATE_ALPHA[state] or 1) * (tonumber(db.brightness) or 100) / 100
  if root._niAlpha ~= alpha then
    root:SetAlpha(alpha)
    root._niAlpha = alpha
  end

  if fresh then
    ApplyLook()
    root:Show()
    StartMotion()
  end
  if state == "ready" and target.state ~= "ready" then
    PlayPop()
  end
  target.state = state
end

local ticker = CreateFrame("Frame")
local acc = 0
local ticking = false
local needsReclassify = false
local Refresh, NewTarget

local function OnTick(_, elapsed)
  acc = acc + (elapsed or 0)
  if acc < 0.16 then return end
  acc = 0
  Refresh()
end

local function SetTicking(on)
  if on then
    if not ticking then
      ticking = true
      acc = 0
      ticker:SetScript("OnUpdate", OnTick)
    end
  elseif ticking then
    ticking = false
    acc = 0
    ticker:SetScript("OnUpdate", nil)
  end
end

Refresh = function()
  if previewActive then return end
  if not IsAllowed() then
    HideOverlay()
    SetTicking(false)
    return
  end
  if needsReclassify then
    needsReclassify = false
    NewTarget(nil)
    return
  end
  if not target.kind then
    HideOverlay()
    SetTicking(false)
    return
  end
  if target.isCreature then
    local unit = target.unit or SOFT
    if not IsDeadCreature(unit, Read(UnitGUID, unit)) then
      target.kind, target.isCreature = nil, false
      HideOverlay()
      SyncCVars()
      SetTicking(false)
      return
    end
    local cursorKind = ReadCursor(unit)
    local stillValid = (cursorKind == target.kind)
      or (cursorKind == nil and target.kind == "skin"
        and ns.ReadTooltipSkinInfo and ns.ReadTooltipSkinInfo(unit) == true)
    if not stillValid then
      target.kind, target.isCreature = nil, false
      HideOverlay()
      SyncCVars()
      SetTicking(false)
      return
    end
  end
  SetTicking(true)
  local plate = SoftPlate()
  if not plate then
    HideOverlay()
    return
  end
  ShowOverlay(plate, ReadState())
end

NewTarget = function(guid)
  if previewActive then return end
  if not IsAllowed() then
    local hadKind = target.kind ~= nil
    target.kind, target.name, target.objID, target.details = nil, nil, nil, nil
    target.guid, target.unit, target.isCreature = nil, nil, false
    needsReclassify = true
    HideOverlay()
    SetTicking(false)
    if hadKind then SyncCVars() end
    return
  end
  needsReclassify = false
  HideOverlay()
  Classify(guid)
  SyncCVars()
  Refresh()
end

------------------------------------------------------------------------
-- Settings notifications, on-screen preview & debug output
------------------------------------------------------------------------

function ns.OnIconSettingsChanged(key)
  if not ns.db then return end
  if previewActive then
    if root:IsShown() then
      ApplyLook()
      StartMotion()
      local state = target.state or "ready"
      local alpha = (STATE_ALPHA[state] or 1) * (tonumber(ns.db.brightness) or 100) / 100
      root:SetAlpha(alpha)
      root._niAlpha = alpha
    end
    return
  end
  if key == "enabled" or key == "kinds" or key == "onlyTrained" or key == "reset" then
    NewTarget(nil)
    return
  end
  if root:IsShown() then
    local plate = target.plate
    target.plate = nil
    RestoreGameIcon()
    root:Hide()
    if plate and target.kind then
      ShowOverlay(plate, ReadState())
    end
  end
  Refresh()
end

function ns.StartPreview(kind)
  if not ns.db then return end
  previewToken = previewToken + 1
  local token = previewToken
  HideOverlay()
  previewActive = true
  kind = ns.ACTION_ICONS[kind] and kind or "herb"
  target.kind = kind
  target.name = ns.PREVIEW_SAMPLES[kind] or "Node"
  target.objID = nil
  target.details = ns.GetNodeDetails and ns.GetNodeDetails(kind, nil, target.name, {
    skipTooltip = true,
    level = kind == "skin" and 10 or nil,
  }) or nil
  if target.details and not target.details.priceText and (kind == "herb" or kind == "ore" or kind == "fish" or kind == "skin") and ns.FormatMoney then
    local samplePrice = kind == "ore" and 12000 or (kind == "fish" and 8500 or (kind == "skin" and 6200 or 4500))
    target.details.price = samplePrice
    target.details.priceText = ns.FormatMoney(samplePrice)
  end
  target.state = nil
  root:ClearAllPoints()
  root:SetPoint("CENTER", UIParent, "CENTER", 0, 80)

  local function Step(state)
    if token ~= previewToken then return end
    local db = ns.db
    target.state = state
    if target.details then
      target.details.tooLow = (state == "locked")
      if state == "locked" then target.details.colorHex = "ff4040" end
    end
    ns.ApplyActionIcon(widget.texture, kind, state == "locked")
    local alpha = (STATE_ALPHA[state] or 1) * (tonumber(db.brightness) or 100) / 100
    root:SetAlpha(alpha)
    root._niAlpha = alpha
    UpdateOverlayLabel()
    if not root:IsShown() then
      ApplyLook()
      root:Show()
      StartMotion()
    end
    if state == "ready" then PlayPop() end
  end

  Step("far")
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    C_Timer.After(1.2, function() Step("ready") end)
    C_Timer.After(3.6, function() Step("locked") end)
    C_Timer.After(5.0, function()
      if token ~= previewToken then return end
      previewActive = false
      HideOverlay()
      NewTarget(nil)
    end)
  end
end

function ns.StopPreview()
  if not previewActive then return end
  previewToken = previewToken + 1
  previewActive = false
  HideOverlay()
  NewTarget(nil)
end

function ns.PrintDebug()
  local cv = {}
  for _, name in ipairs(ns.MANAGED_CVARS) do
    local short = name:gsub("^SoftTarget", ""):gsub("^nameplate", "")
    cv[#cv + 1] = short .. "=" .. tostring(ns.GetCVar(name))
  end
  local plate = SoftPlate()
  local icon = plate and GameIcon(plate)
  local iconVis = icon and type(icon.IsVisible) == "function" and Read(icon.IsVisible, icon) == true
  local plateInfo = plate and ("plate=yes iconVis=" .. (iconVis and "yes" or "no")) or "plate=no"
  local others = ns.DetectOtherAddons()
  local otherStr = #others > 0 and (", other soft-target addons: " .. table.concat(others, ", ")) or ""
  ns.Print((ns.db.enabled and "on" or "off")
    .. (ns.Available() and "" or ", SoftTarget unavailable")
    .. (inCombat and ", in combat" or "")
    .. otherStr
    .. ". " .. tostring(ns.statusReason)
    .. (target.state and (" (" .. target.state .. ")") or "")
    .. " [" .. plateInfo .. "]")
  local icons = {}
  for _, k in ipairs({ "herb", "ore", "skin", "treasure", "bobber" }) do
    local res = ns.ResolveActionIcon(k)
    icons[#icons + 1] = k .. "=" .. tostring(res.atlas or res.file)
  end
  local ah = ns.DetectAuctionProviders and ns.DetectAuctionProviders() or {}
  local ahStr = #ah > 0 and table.concat(ah, ", ") or "none"
  ns.Print("Icons: " .. table.concat(icons, " ") .. " | AH: " .. ahStr)
  ns.Print("CVars: " .. table.concat(cv, " "))
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

local function ReadPlateUnitToken(plate)
  return plate.namePlateUnitToken
end

local function RegisterUnitOrAll(frame, event, ...)
  if type(frame.RegisterUnitEvent) == "function" then
    local ok = pcall(frame.RegisterUnitEvent, frame, event, ...)
    if ok then return end
  end
  pcall(frame.RegisterEvent, frame, event)
end

local events = CreateFrame("Frame")
events:RegisterEvent("VARIABLES_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("LOOT_CLOSED")
RegisterUnitOrAll(events, "UNIT_DYNAMIC_FLAGS", SOFT, "target")
RegisterUnitOrAll(events, "UNIT_FLAGS", SOFT, "target")
events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("CVAR_UPDATE")
events:RegisterEvent("SKILL_LINES_CHANGED")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("ZONE_CHANGED")
events:RegisterEvent("ZONE_CHANGED_INDOORS")

local auctionMasterHooked = false
local goldwrightHooked = false
local function HookPriceProviders()
  if not auctionMasterHooked and type(AuctionMaster) == "table" and type(AuctionMaster.API) == "table"
      and type(AuctionMaster.API.AddDataChangeListener) == "function" then
    auctionMasterHooked = true
    pcall(AuctionMaster.API.AddDataChangeListener, function()
      if target.guid then NewTarget(nil) end
      if type(ns.RefreshUI) == "function" then ns.RefreshUI() end
    end)
  end
  if not goldwrightHooked and type(GoldwrightAPI) == "table"
      and type(GoldwrightAPI.RegisterCallback) == "function" then
    goldwrightHooked = true
    local function onPriceUpdate()
      if target.guid then NewTarget(nil) end
      if type(ns.RefreshUI) == "function" then ns.RefreshUI() end
    end
    pcall(GoldwrightAPI.RegisterCallback, "READY", onPriceUpdate)
    pcall(GoldwrightAPI.RegisterCallback, "PRICES_CHANGED", onPriceUpdate)
  end
end

local cvarReapplyQueued = false
local lootRecheckQueued = false
events:SetScript("OnEvent", function(_, event, a, b)
  if not ns.db then return end
  if event == "PLAYER_SOFT_INTERACT_CHANGED" then
    NewTarget(b)
  elseif event == "PLAYER_TARGET_CHANGED" then
    if target.unit == "target" or not target.kind then
      NewTarget(nil)
    end
  elseif event == "UNIT_DYNAMIC_FLAGS" or event == "UNIT_FLAGS" then
    if (a == SOFT or a == "target") and (target.isCreature or not target.kind) then
      NewTarget(nil)
    end
  elseif event == "LOOT_CLOSED" then
    if target.isCreature or not target.kind then
      NewTarget(nil)
      if not target.kind and not lootRecheckQueued
          and type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        lootRecheckQueued = true
        C_Timer.After(0.2, function()
          lootRecheckQueued = false
          if not previewActive and (target.isCreature or not target.kind) then
            NewTarget(nil)
          end
        end)
      end
    end
  elseif event == "NAME_PLATE_UNIT_ADDED" then
    if type(a) == "string" and not Secret(a) then activeUnits[a] = true end
    if not IsAllowed() then return end
    if target.kind and not root:IsShown() then
      Refresh()
    elseif not target.kind and type(UnitIsUnit) == "function"
        and (Read(UnitIsUnit, a, SOFT) == true or Read(UnitIsUnit, a, "target") == true) then
      NewTarget(nil)
    end
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    if type(a) == "string" and not Secret(a) then activeUnits[a] = nil end
    if target.plate and not previewActive then
      local ok, token = pcall(ReadPlateUnitToken, target.plate)
      if not ok or token == a then
        HideOverlay()
        Refresh()
      end
    end
  elseif event == "PLAYER_REGEN_DISABLED" then
    inCombat = true
    Refresh()
  elseif event == "PLAYER_REGEN_ENABLED" then
    inCombat = false
    if ns.pendingCVarApply then
      ns.ApplyCVars()
    end
    Refresh()
  elseif event == "SKILL_LINES_CHANGED" or event == "ZONE_CHANGED_NEW_AREA"
      or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
    if target.guid then NewTarget(nil) end
    if type(ns.RefreshUI) == "function" then ns.RefreshUI() end
  elseif event == "CVAR_UPDATE" then
    if type(a) == "string" and ns.MANAGED_CVARS_LOWER[a:lower()] and ns.db.enabled then
      if not cvarReapplyQueued then
        cvarReapplyQueued = true
        if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
          C_Timer.After(0, function()
            cvarReapplyQueued = false
            ns.ApplyCVars()
          end)
        else
          cvarReapplyQueued = false
          ns.ApplyCVars()
        end
      end
    end
  elseif event == "VARIABLES_LOADED" then
    ns.ApplyCVars()
  elseif event == "PLAYER_ENTERING_WORLD" then
    inCombat = (type(UnitAffectingCombat) == "function" and Read(UnitAffectingCombat, "player")) == true
    HookPriceProviders()
    ns.ApplyCVars()
    NewTarget(nil)
  elseif event == "PLAYER_LOGOUT" then
    RestoreGameIcon()
    ns.RestoreCVars()
  end
end)
ns.eventsFrame = events

local function WarnOtherSoftTargetAddons()
  if not (ns.db and ns.db.enabled) then return end
  local others = ns.DetectOtherAddons()
  if #others == 0 or ns.db.warnedOtherAddons == true then return end
  ns.db.warnedOtherAddons = true
  ns.Print("Note: " .. table.concat(others, ", ") .. " also manages soft-target options; if soft targeting or icons misbehave, disable one of them.")
end

function ns.OnAddonLoaded()
  ns.ApplyCVars()
  WarnOtherSoftTargetAddons()
  HookPriceProviders()
  if type(ns.RegisterOptionsLauncher) == "function" then
    ns.RegisterOptionsLauncher()
  end
end
