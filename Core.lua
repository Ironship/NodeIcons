-- NodeIcons: core state, defaults, CVar management, profession checks and slash commands.
-- Copyright (c) 2026 Ironship. GPL-3.0-or-later, see LICENSE.

local ADDON, ns = ...
ns.ADDON = ADDON
ns.VERSION = "0.1.5"

------------------------------------------------------------------------
-- Safe WoW API wrappers (Retail 12.x / Forever secret-value safe)
------------------------------------------------------------------------

local function Secret(v)
  return type(issecretvalue) == "function" and issecretvalue(v) == true
end
ns.Secret = Secret

local function Read(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, v = pcall(fn, ...)
  if ok and not Secret(v) then return v end
  return nil
end
ns.Read = Read

function ns.Print(msg)
  local frame = DEFAULT_CHAT_FRAME
  if frame and type(frame.AddMessage) == "function" then
    frame:AddMessage("|cff66ccffNodeIcons|r: " .. tostring(msg))
  end
end

------------------------------------------------------------------------
-- Defaults and node kinds
------------------------------------------------------------------------

ns.KINDS = {
  { key = "herb",     label = "Herbs",             shortLabel = "Herbs",    sample = "Peacebloom" },
  { key = "ore",      label = "Ore veins",         shortLabel = "Ore",      sample = "Copper Vein" },
  { key = "skin",     label = "Skinnable corpses", shortLabel = "Skinning", sample = "Timber Wolf" },
  { key = "treasure", label = "Treasure chests",   shortLabel = "Chests",   sample = "Battered Chest" },
  { key = "bobber",   label = "Fishing bobber",    shortLabel = "Bobber",   sample = "Fishing Bobber" },
}

ns.KIND_BY_KEY = {}
for _, k in ipairs(ns.KINDS) do
  ns.KIND_BY_KEY[k.key] = k
end

ns.PREVIEW_ORDER = { "herb", "ore", "skin", "treasure", "fish", "bobber" }
ns.PREVIEW_SAMPLES = {
  herb     = "Peacebloom",
  ore      = "Copper Vein",
  skin     = "Timber Wolf",
  treasure = "Battered Chest",
  fish     = "Oily Blackmouth School",
  bobber   = "Fishing Bobber",
}

local DEFAULTS = {
  enabled = true,
  kinds = {
    herb = true,
    ore = true,
    skin = true,
    treasure = true,
    bobber = true,
  },
  size = 100,              -- 50..200 (%)
  height = 5,              -- -80..60 (px vertical offset)
  brightness = 100,        -- 20..100 (%)
  range = 15,              -- 5..15 (yd)
  animate = true,          -- gentle breathing pulse on icon
  popOnReady = true,       -- quick scale-pop when entering reach
  showLabel = true,        -- show node name underneath the icon
  showSkill = true,        -- show required profession skill (zone-based for fishing)
  showValue = true,        -- show auction house value (Auctionator / TSM / etc.)
  hideBlizzardIcon = true, -- hide Blizzard's default SoftTargetFrame icon while active
  onlyTrained = true,      -- hide herb/ore icons when character lacks the profession
  hideInCombat = true,     -- hide icons while in combat
  hideInInstances = true,  -- hide icons inside dungeons/raids/arenas/BGs
}
ns.DEFAULTS = DEFAULTS

local function CopyTable(src)
  if type(src) ~= "table" then return src end
  local out = {}
  for k, v in pairs(src) do
    out[k] = CopyTable(v)
  end
  return out
end

local function FillDefaults(db)
  for k, v in pairs(DEFAULTS) do
    if db[k] == nil then
      db[k] = CopyTable(v)
    elseif type(v) == "table" and type(db[k]) == "table" then
      for sk, sv in pairs(v) do
        if db[k][sk] == nil then db[k][sk] = sv end
      end
    elseif type(v) == "table" then
      db[k] = CopyTable(v)
    end
  end
end

-- Seed an in-memory db immediately so early readers always see valid defaults.
ns.db = CopyTable(DEFAULTS)

function ns.InitDB()
  if type(NodeIconsDB) ~= "table" then NodeIconsDB = {} end
  FillDefaults(NodeIconsDB)
  ns.db = NodeIconsDB
  return ns.db
end

------------------------------------------------------------------------
-- Soft-target CVar management (saved & cleanly restored on off / logout)
------------------------------------------------------------------------

local MANAGED_CVARS = {
  "SoftTargetInteract",
  "SoftTargetInteractRange",
  "SoftTargetInteractArc",
  "SoftTargetInteractOnlyInRange",
  "SoftTargetInteractRangeIsHard",
  "SoftTargetNameplateInteract",
  "SoftTargetIconInteract",
  "SoftTargetIconGameObject",
  "SoftTargetLowPriorityIcons",
  "nameplateGameObjectMaxDistance",
}
ns.MANAGED_CVARS = MANAGED_CVARS

local MANAGED_LOWER = {}
for _, name in ipairs(MANAGED_CVARS) do
  MANAGED_LOWER[name:lower()] = name
end
ns.MANAGED_CVARS_LOWER = MANAGED_LOWER

local function GetCV(name)
  local getter = (type(C_CVar) == "table" and C_CVar.GetCVar) or GetCVar
  if type(getter) ~= "function" then return nil end
  local ok, v = pcall(getter, name)
  if ok and v ~= nil and not Secret(v) then return tostring(v) end
  return nil
end
ns.GetCVar = GetCV

local function SetCV(name, value)
  local setter = (type(C_CVar) == "table" and C_CVar.SetCVar) or SetCVar
  if type(setter) == "function" then pcall(setter, name, tostring(value)) end
end
ns.SetCVar = SetCV

function ns.Available()
  return GetCV("SoftTargetInteract") ~= nil
end

local OTHER_SOFT_ADDONS = { "GatherLabels", "Lueur", "LueurStill", "QuestGlint" }
function ns.DetectOtherAddons()
  local isLoaded = (type(C_AddOns) == "table" and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if type(isLoaded) ~= "function" then return {} end
  local found = {}
  for _, name in ipairs(OTHER_SOFT_ADDONS) do
    local ok, loaded = pcall(isLoaded, name)
    if ok and loaded == true then found[#found + 1] = name end
  end
  return found
end

local wantedCVars = {}
local function DesiredCVars()
  for k in pairs(wantedCVars) do wantedCVars[k] = nil end
  local db = ns.db
  if not db or not db.enabled then return wantedCVars end
  local range = math.max(5, math.min(15, math.floor((tonumber(db.range) or 15) + 0.5)))
  -- 3 = active for both Gamepad and Keyboard+Mouse
  wantedCVars.SoftTargetInteract = "3"
  wantedCVars.SoftTargetInteractRange = tostring(range)
  wantedCVars.SoftTargetInteractArc = "2"           -- 360 deg around player
  wantedCVars.SoftTargetInteractOnlyInRange = "0"   -- pick slightly before reach (dimmed icon)
  wantedCVars.SoftTargetInteractRangeIsHard = "0"
  -- Attach a soft-target nameplate only while the target is something we
  -- draw on (set by Classify in NodeIcons.lua); always on would put a
  -- health bar over every NPC you face.
  if ns.NeedsSoftPlate and ns.NeedsSoftPlate() then
    wantedCVars.SoftTargetNameplateInteract = "1"
  end
  wantedCVars.SoftTargetIconInteract = "1"          -- required in KBM mode
  wantedCVars.SoftTargetIconGameObject = "1"        -- required for world objects
  wantedCVars.SoftTargetLowPriorityIcons = "1"      -- keep objects active in KBM mode
  -- Judge by the backed-up original, not the current value: once bumped to
  -- 60 the current value alone would drop the want and restore the small
  -- distance again on the next apply.
  local savedFar = db.savedCVars and tonumber(db.savedCVars.nameplateGameObjectMaxDistance)
  local far = savedFar or tonumber(GetCV("nameplateGameObjectMaxDistance") or "")
  if far and far < 60 then
    wantedCVars.nameplateGameObjectMaxDistance = "60"
  end
  return wantedCVars
end

ns.pendingCVarApply = false

function ns.ApplyCVars()
  local db = ns.db
  if not db then return end
  if type(InCombatLockdown) == "function" and InCombatLockdown() == true then
    ns.pendingCVarApply = true
    return
  end
  ns.pendingCVarApply = false
  if type(db.savedCVars) ~= "table" then db.savedCVars = {} end
  local saved, want = db.savedCVars, DesiredCVars()
  for _, name in ipairs(MANAGED_CVARS) do
    local current = GetCV(name)
    if current ~= nil then
      if want[name] ~= nil then
        if current ~= want[name] then
          if saved[name] == nil then saved[name] = current end
          SetCV(name, want[name])
        end
      elseif saved[name] ~= nil then
        SetCV(name, saved[name])
        saved[name] = nil
      end
    end
  end
end

function ns.RestoreCVars()
  local saved = ns.db and ns.db.savedCVars
  if type(saved) ~= "table" then return end
  for name, value in pairs(saved) do
    SetCV(name, value)
  end
  for k in pairs(saved) do saved[k] = nil end
end

------------------------------------------------------------------------
-- Profession check (for "Only my professions")
------------------------------------------------------------------------

local FINDER_SPELLS = {
  herb = { 2383, 8387 },
  ore  = { 2580, 8388 },
  skin = { 8613, 8617, 8618, 10768, 32678, 50305, 74522, 102216 },
}

-- Returns true if trained, false if confirmed untrained, nil if unknown.
function ns.IsTrained(kind)
  local spells = FINDER_SPELLS[kind]
  if not spells then return true end
  local isKnown = (type(C_SpellBook) == "table" and C_SpellBook.IsSpellKnown) or IsPlayerSpell
  local answered = false
  if type(isKnown) == "function" then
    for _, id in ipairs(spells) do
      local known = Read(isKnown, id)
      if known == true then return true end
      if known == false then answered = true end
    end
  end
  if type(ns.GetPlayerSkillRank) == "function" then
    local rank = ns.GetPlayerSkillRank(kind)
    if type(rank) == "number" then
      if rank > 0 then return true end
      answered = true
    end
  end
  if answered then return false end
  return nil
end

------------------------------------------------------------------------
-- Settings mutation API
------------------------------------------------------------------------

function ns.NotifyChanged(key)
  if key == "enabled" or key == "range" or key == "reset" then
    ns.ApplyCVars()
  end
  if type(ns.OnIconSettingsChanged) == "function" then
    ns.OnIconSettingsChanged(key)
  end
  if type(ns.RefreshUI) == "function" then
    ns.RefreshUI()
  end
end

function ns.Set(key, value)
  if not ns.db then return end
  if ns.db[key] == value then return end
  ns.db[key] = value
  ns.NotifyChanged(key)
end

function ns.SetKind(kind, enabled)
  if not ns.db then return end
  if type(ns.db.kinds) ~= "table" then ns.db.kinds = CopyTable(DEFAULTS.kinds) end
  enabled = enabled and true or false
  if ns.db.kinds[kind] == enabled then return end
  ns.db.kinds[kind] = enabled
  ns.NotifyChanged("kinds")
end

function ns.IsKindEnabled(kind)
  local kinds = ns.db and ns.db.kinds
  if type(kinds) ~= "table" then return true end
  return kinds[kind] ~= false
end

function ns.ResetDefaults()
  if not ns.db then return end
  for k, v in pairs(DEFAULTS) do
    ns.db[k] = CopyTable(v)
  end
  ns.NotifyChanged("reset")
end

------------------------------------------------------------------------
-- Addon compartment & slash commands (/ni, /nodeicons)
------------------------------------------------------------------------

function NodeIcons_OnAddonCompartmentClick()
  if type(ns.ToggleUI) == "function" then
    ns.ToggleUI()
  end
end

local function HandleSlash(input)
  local cmd, arg = tostring(input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = cmd:lower()
  arg = arg:lower()
  if cmd == "" or cmd == "config" or cmd == "settings" or cmd == "options" then
    if type(ns.ToggleUI) == "function" then ns.ToggleUI() end
  elseif cmd == "on" then
    ns.Set("enabled", true)
    ns.Print("enabled.")
  elseif cmd == "off" then
    ns.Set("enabled", false)
    ns.Print("disabled.")
  elseif cmd == "preview" or cmd == "test" then
    local kind = ns.PREVIEW_SAMPLES[arg] and arg or "herb"
    if type(ns.StartPreview) == "function" then
      ns.StartPreview(kind)
      ns.Print("previewing " .. kind .. " (out of reach -> in reach -> locked).")
    end
  elseif cmd == "status" or cmd == "debug" then
    if type(ns.PrintDebug) == "function" then ns.PrintDebug() end
  elseif cmd == "reset" then
    ns.ResetDefaults()
    ns.Print("settings reset to defaults.")
  else
    ns.Print("/ni - settings; /ni on|off; /ni preview [herb|ore|skin|treasure|fish|bobber]; /ni status; /ni reset")
  end
end
ns.HandleSlash = HandleSlash

SLASH_NODEICONS1 = "/nodeicons"
SLASH_NODEICONS2 = "/ni"
if type(SlashCmdList) == "table" then
  SlashCmdList.NODEICONS = HandleSlash
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
  if name ~= ADDON then return end
  self:UnregisterEvent("ADDON_LOADED")
  ns.InitDB()
  if type(ns.OnAddonLoaded) == "function" then
    ns.OnAddonLoaded()
  end
end)
