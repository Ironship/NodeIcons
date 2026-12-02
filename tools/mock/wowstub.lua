-- Minimal WoW client mock for NodeIcons automated testing under Lua 5.1.
-- Supports both modern (SetScaleFrom/To, C_Texture, C_CVar, Settings) and legacy API modes.

Mock = {
  frames = {},
  events = {},
  lines = {},
  timers = {},
  tickers = {},
  cvars = {
    SoftTargetInteract = "1",
    SoftTargetInteractRange = "10",
    SoftTargetInteractArc = "0",
    SoftTargetInteractOnlyInRange = "1",
    SoftTargetInteractRangeIsHard = "1",
    SoftTargetNameplateInteract = "0",
    SoftTargetIconInteract = "0",
    SoftTargetIconGameObject = "0",
    SoftTargetLowPriorityIcons = "0",
    nameplateGameObjectMaxDistance = "30",
  },
  atlases = {
    Cursor_GatherHerbs_64 = { width = 64, height = 64 },
    Cursor_Mine_64 = { width = 64, height = 64 },
    Cursor_Skin_64 = { width = 64, height = 64 },
    Cursor_FishingCursor_64 = { width = 64, height = 64 },
    Cursor_LootAll_64 = { width = 64, height = 64 },
  },
  fileIDs = {
    ["Interface\\Cursor\\GatherHerbs"] = 136401,
    ["Interface\\Cursor\\UnableGatherHerbs"] = 136402,
    ["Interface\\Cursor\\Mine"] = 136403,
    ["Interface\\Cursor\\UnableMine"] = 136404,
    ["Interface\\Cursor\\FishingCursor"] = 136405,
    ["Interface\\Cursor\\UnableFishingCursor"] = 136406,
    ["Interface\\Cursor\\LootAll"] = 136407,
    ["Interface\\Cursor\\UnableLootAll"] = 136408,
    ["Interface\\Cursor\\Skin"] = 136409,
    ["Interface\\Cursor\\UnableSkin"] = 136410,
  },
  knownSpells = {},
  loadedAddons = {},
  skills = {
    [182] = { name = "Herbalism", rank = 75, modifier = 0 },
    [186] = { name = "Mining", rank = 120, modifier = 0 },
    [356] = { name = "Fishing", rank = 150, modifier = 20 },
    [393] = { name = "Skinning", rank = 100, modifier = 0 },
  },
  mapID = 1434, -- Stranglethorn Vale (Fishing 130 / 225)
  zoneName = "Stranglethorn Vale",
  subZone = "",
  auctionPrices = {
    [2447] = 4500,   -- Peacebloom: 45s
    [2770] = 12050,  -- Copper Ore: 1g 20s
    [13463] = 28500, -- Dreamfoil: 2g 85s
  },
  secret = {},
  inCombat = false,
  inInstance = false,
  channel = nil,
  soft = {
    exists = false,
    isGameObject = false,
    isDead = false,
    isPlayer = false,
    level = nil,
    guid = nil,
    name = nil,
    inRange = nil,
    cursorTexture = nil,
    cursorAtlas = nil,
    tooltipLines = nil,
  },
  target = {
    exists = false,
    isGameObject = false,
    isDead = false,
    isPlayer = false,
    level = nil,
    guid = nil,
    name = nil,
    inRange = nil,
    interactDistance = nil,
    cursorTexture = nil,
    cursorAtlas = nil,
    tooltipLines = nil,
  },
  plates = {},
  unitEquals = {},
  legacyScale = false,
  settingsCategories = {},
  tooltip = { shown = false, title = nil, lines = {} },
}

SlashCmdList = {}
UISpecialFrames = {}
BackdropTemplateMixin = {}
OKAY = "Okay"
CANCEL = "Cancel"

function issecretvalue(v)
  return v ~= nil and Mock.secret[v] == true
end

DEFAULT_CHAT_FRAME = {
  AddMessage = function(_, msg)
    Mock.lines[#Mock.lines + 1] = tostring(msg)
  end,
}

GameTooltip = {
  SetOwner = function(self, owner) self.owner = owner; self.lines = {}; self.title = nil end,
  SetText = function(self, text) self.title = text end,
  AddLine = function(self, text) self.lines[#self.lines + 1] = text end,
  Show = function(self) self.shown = true end,
  Hide = function(self) self.shown = false end,
}

function CreateColor(r, g, b, a)
  return { r = r, g = g, b = b, a = a }
end

C_CVar = {
  GetCVar = function(name) return Mock.cvars[name] end,
  SetCVar = function(name, value)
    Mock.cvars[name] = tostring(value)
    Mock.fire("CVAR_UPDATE", name, tostring(value))
  end,
}
GetCVar = C_CVar.GetCVar
SetCVar = C_CVar.SetCVar

C_Texture = {
  GetAtlasInfo = function(atlas) return Mock.atlases[atlas] end,
}

function GetFileIDFromPath(path)
  return Mock.fileIDs[path]
end

C_SpellBook = {
  IsSpellKnown = function(id) return Mock.knownSpells[id] == true end,
}

LOCKED = "Locked"
UNIT_SKINNABLE_LEATHER = "Skinnable"

local function mockUnit(u)
  if u == "softinteract" then return Mock.soft end
  if u == "target" then return Mock.target end
  return nil
end

C_TooltipInfo = {
  GetUnit = function(unit)
    local m = mockUnit(unit)
    if m and m.tooltipLines then
      return { lines = m.tooltipLines }
    end
    return nil
  end,
}

C_Spell = {
  GetSpellName = function(id)
    if id == 2366 then return "Herbalism" end
    if id == 2575 then return "Mining" end
    if id == 7620 then return "Fishing" end
    if id == 8613 then return "Skinning" end
    if id == 1804 then return "Lockpicking" end
    return nil
  end,
}

C_SkillInfo = {
  GetSkillLineInfoByID = function(id)
    return Mock.skills[id]
  end,
}

C_Map = {
  GetBestMapForUnit = function(unit)
    if unit == "player" then return Mock.mapID end
    return nil
  end,
  GetMapInfo = function(id)
    if id == Mock.mapID then return { mapID = id, name = Mock.zoneName } end
    return nil
  end,
}

function GetZoneText() return Mock.zoneName end
function GetRealZoneText() return Mock.zoneName end
function GetSubZoneText() return Mock.subZone end

Auctionator = {
  API = {
    v1 = {
      GetAuctionPriceByItemID = function(_, itemID)
        return Mock.auctionPrices[itemID]
      end,
    },
  },
}

C_AddOns = {
  IsAddOnLoaded = function(name) return Mock.loadedAddons[name] == true end,
}

C_NamePlate = {
  GetNamePlateForUnit = function(unit) return Mock.plates[unit] end,
}

C_Timer = {
  After = function(delay, fn)
    Mock.timers[#Mock.timers + 1] = { delay = delay, fn = fn, cancelled = false }
  end,
  NewTicker = function(interval, fn)
    local t = { interval = interval, fn = fn, cancelled = false }
    function t:Cancel() self.cancelled = true end
    Mock.tickers[#Mock.tickers + 1] = t
    return t
  end,
}

Settings = {
  RegisterVerticalLayoutCategory = function(name)
    local cat = { name = name, initializers = {} }
    return cat
  end,
  RegisterInitializer = function(cat, init)
    cat.initializers[#cat.initializers + 1] = init
  end,
  RegisterAddOnCategory = function(cat)
    Mock.settingsCategories[#Mock.settingsCategories + 1] = cat
  end,
}

function CreateSettingsButtonInitializer(name, buttonText, onClick, tooltip, addSearchTags)
  return {
    name = name,
    buttonText = buttonText,
    onClick = onClick,
    tooltip = tooltip,
    addSearchTags = addSearchTags,
  }
end

function InCombatLockdown() return Mock.inCombat end
function UnitAffectingCombat() return Mock.inCombat end
function IsInInstance() return Mock.inInstance end
function UnitExists(u) local m = mockUnit(u); return (m and m.exists) == true end
function UnitIsGameObject(u) local m = mockUnit(u); return (m and m.isGameObject) == true end
function UnitIsDead(u) local m = mockUnit(u); return (m and m.isDead) == true end
function UnitIsPlayer(u) local m = mockUnit(u); return (m and m.isPlayer) == true end
function UnitLevel(u) local m = mockUnit(u); if m then return m.level end return nil end
function UnitGUID(u) local m = mockUnit(u); if m then return m.guid end return nil end
function UnitName(u) local m = mockUnit(u); if m then return m.name end return nil end
function UnitIsInInteractRange(u) local m = mockUnit(u); if m then return m.inRange end return nil end
function CheckInteractDistance(u) local m = mockUnit(u); if m then return m.interactDistance end return nil end
function UnitIsUnit(a, b)
  return (a == b) or (Mock.unitEquals[a] == b) or (Mock.unitEquals[b] == a)
end
function UnitChannelInfo(unit)
  if unit == "player" and Mock.channel then
    return Mock.channel.name, nil, nil, nil, nil, nil, nil, Mock.channel.spellID
  end
  return nil
end

function SetUnitCursorTexture(tex, unit)
  local m = mockUnit(unit)
  if not m then return false end
  if m.cursorTexture == nil and m.cursorAtlas == nil then
    tex._texture = nil
    tex._atlas = nil
    return false
  end
  tex._texture = m.cursorTexture
  tex._atlas = m.cursorAtlas
  return true
end

local function makeAnim(group, kind)
  local a = { _group = group, _kind = kind, _order = 1, _duration = 0, _smoothing = "NONE" }
  if not Mock.legacyScale then
    function a:SetScaleFrom(x, y) self._fromX, self._fromY = x, y end
    function a:SetScaleTo(x, y) self._toX, self._toY = x, y end
  else
    function a:SetScale(x, y) self._scaleX, self._scaleY = x, y end
  end
  function a:SetDuration(d) self._duration = d end
  function a:SetOrder(o) self._order = o end
  function a:SetSmoothing(s) self._smoothing = s end
  return a
end

local function makeAnimGroup(region)
  local g = { _region = region, _anims = {}, _playing = false, _playCount = 0, _stopCount = 0, _looping = "NONE" }
  function g:CreateAnimation(kind)
    local a = makeAnim(self, kind)
    self._anims[#self._anims + 1] = a
    return a
  end
  function g:SetLooping(mode) self._looping = mode end
  function g:Play() self._playing = true; self._playCount = self._playCount + 1 end
  function g:Stop() self._playing = false; self._stopCount = self._stopCount + 1 end
  function g:IsPlaying() return self._playing end
  return g
end

local function makeRegionBase(parent)
  local r = {
    _parent = parent,
    _shown = true,
    _alpha = 1,
    _scale = 1,
    _points = {},
    _width = 0,
    _height = 0,
    _scripts = {},
    _animGroups = {},
  }
  function r:GetParent() return self._parent end
  function r:Show()
    local was = self._shown
    self._shown = true
    if not was and self._scripts.OnShow then self._scripts.OnShow(self) end
  end
  function r:Hide()
    local was = self._shown
    self._shown = false
    if was and self._scripts.OnHide then self._scripts.OnHide(self) end
  end
  function r:SetShown(v) if v then self:Show() else self:Hide() end end
  function r:IsShown() return self._shown end
  function r:IsVisible() return self._shown end
  function r:SetAlpha(a) self._alpha = a end
  function r:GetAlpha() return self._alpha end
  function r:SetScale(s) self._scale = s end
  function r:GetScale() return self._scale end
  function r:SetSize(w, h) self._width, self._height = w, h end
  function r:SetWidth(w) self._width = w end
  function r:SetHeight(h) self._height = h end
  function r:GetWidth() return self._width end
  function r:GetHeight() return self._height end
  function r:ClearAllPoints() self._points = {} end
  function r:SetPoint(...) self._points[#self._points + 1] = { ... } end
  function r:GetPoint(i)
    local p = self._points[i or 1]
    if not p then return nil end
    return p[1], p[2], p[3], p[4], p[5]
  end
  function r:SetAllPoints(target) self._allPoints = target or self._parent end
  function r:CreateAnimationGroup()
    local g = makeAnimGroup(self)
    self._animGroups[#self._animGroups + 1] = g
    return g
  end
  function r:SetScript(name, fn) self._scripts[name] = fn end
  function r:HookScript(name, fn)
    local prev = self._scripts[name]
    if prev then
      self._scripts[name] = function(...) prev(...); fn(...) end
    else
      self._scripts[name] = fn
    end
  end
  return r
end

local function makeTexture(parent)
  local t = makeRegionBase(parent)
  t._desaturated = false
  t._vertexColor = { 1, 1, 1, 1 }
  function t:SetTexture(path) self._texture = path; self._atlas = nil end
  function t:GetTexture() return self._texture end
  function t:SetAtlas(atlas, useSize) self._atlas = atlas; self._atlasUseSize = useSize; self._texture = nil end
  function t:GetAtlas() return self._atlas end
  function t:SetColorTexture(r, g, b, a) self._colorTexture = { r, g, b, a } end
  function t:SetBlendMode(m) self._blendMode = m end
  function t:SetTexCoord(l, r2, t2, b) self._texCoord = { l, r2, t2, b } end
  function t:SetVertexColor(r, g, b, a) self._vertexColor = { r, g, b, a or 1 } end
  function t:SetDesaturated(v) self._desaturated = v and true or false end
  function t:SetSnapToPixelGrid(v) self._snapToPixelGrid = v end
  function t:SetTexelSnappingBias(v) self._texelSnappingBias = v end
  function t:SetGradient(orient, lo, hi) self._gradient = { orient, lo, hi } end
  return t
end

local function makeFontString(parent)
  local fs = makeRegionBase(parent)
  fs._text = ""
  function fs:SetText(txt) self._text = tostring(txt or "") end
  function fs:GetText() return self._text end
  function fs:SetTextColor(r, g, b, a) self._textColor = { r, g, b, a or 1 } end
  function fs:SetJustifyH(j) self._justifyH = j end
  function fs:SetWordWrap(w) self._wordWrap = w end
  function fs:SetShadowOffset(x, y) self._shadowOffset = { x, y } end
  function fs:SetShadowColor(r, g, b, a) self._shadowColor = { r, g, b, a } end
  function fs:GetStringWidth() return #self._text * 7 end
  function fs:GetStringHeight() return 14 end
  return fs
end

function CreateFrame(frameType, name, parent, template)
  local f = makeRegionBase(parent)
  f._type = frameType
  f._name = name
  f._template = template
  f._events = {}
  f._checked = false
  f._value = 0
  f._min = 0
  f._max = 1
  f._scroll = 0
  f._mouse = false
  f._keyboard = false
  f._propagate = true
  f._forbidden = false
  f._level = 1

  function f:IsObjectType(t) return t == self._type end
  function f:IsForbidden() return self._forbidden end
  function f:SetFrameStrata(s) self._strata = s end
  function f:SetFrameLevel(l) self._level = l end
  function f:GetFrameLevel() return self._level end
  function f:SetToplevel(v) self._toplevel = v end
  function f:SetClampedToScreen(v) self._clamped = v end
  function f:EnableMouse(v) self._mouse = v and true or false end
  function f:EnableMouseWheel(v) self._wheel = v and true or false end
  function f:EnableKeyboard(v) self._keyboard = v and true or false end
  function f:SetPropagateKeyboardInput(v) self._propagate = v and true or false end
  function f:SetMovable(v) self._movable = v end
  function f:RegisterForDrag(...) self._drag = { ... } end
  function f:StartMoving() end
  function f:StopMovingOrSizing() end
  function f:SetBackdrop(b) self._backdrop = b end
  function f:SetBackdropColor(r, g, b, a) self._bgColor = { r, g, b, a } end
  function f:SetBackdropBorderColor(r, g, b, a) self._borderColor = { r, g, b, a } end
  function f:CreateTexture() return makeTexture(self) end
  function f:CreateFontString() return makeFontString(self) end
  function f:RegisterEvent(ev)
    self._events[ev] = true
    Mock.events[ev] = Mock.events[ev] or {}
    Mock.events[ev][#Mock.events[ev] + 1] = self
  end
  function f:UnregisterEvent(ev)
    self._events[ev] = nil
  end
  function f:UnregisterAllEvents()
    self._events = {}
  end

  if frameType == "Button" or frameType == "CheckButton" then
    f._fs = makeFontString(f)
    function f:SetText(txt) self._fs:SetText(txt) end
    function f:GetText() return self._fs:GetText() end
    function f:GetFontString() return self._fs end
    function f:SetNormalFontObject() end
    function f:SetHighlightFontObject() end
    function f:SetDisabledFontObject() end
    function f:SetNormalTexture(t) self._normalTex = t end
    function f:SetPushedTexture(t) self._pushedTex = t end
    function f:SetHighlightTexture(t) self._highlightTex = t end
    function f:SetCheckedTexture(t) self._checkedTex = t end
    function f:SetChecked(v) self._checked = v and true or false end
    function f:GetChecked() return self._checked end
  elseif frameType == "Slider" then
    f._thumb = makeTexture(f)
    function f:SetOrientation(o) self._orientation = o end
    function f:SetMinMaxValues(lo, hi) self._min, self._max = lo, hi end
    function f:SetValueStep(st) self._step = st end
    function f:SetObeyStepOnDrag(v) self._obeyStep = v end
    function f:SetThumbTexture(t) self._thumb._texture = t end
    function f:GetThumbTexture() return self._thumb end
    function f:SetValue(v)
      self._value = v
      if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end
    end
    function f:GetValue() return self._value end
  elseif frameType == "ScrollFrame" then
    function f:SetScrollChild(c) self._child = c end
    function f:SetVerticalScroll(v) self._scroll = v end
    function f:GetVerticalScroll() return self._scroll end
  end

  if template == "ButtonFrameTemplate" then
    f.TitleText = makeFontString(f)
    function f:SetTitle(t) self.TitleText:SetText(t) end
    f.CloseButton = CreateFrame("Button", nil, f)
    f.Inset = CreateFrame("Frame", nil, f)
  end

  if name then _G[name] = f end
  Mock.frames[#Mock.frames + 1] = f
  return f
end

function ButtonFrameTemplate_HidePortrait(f)
  f._portraitHidden = true
end

UIParent = CreateFrame("Frame", "UIParent")
UIParent:SetSize(1920, 1080)

function Mock.fire(event, ...)
  local list = Mock.events[event]
  if not list then return end
  for _, f in ipairs(list) do
    if f._events[event] and f._scripts.OnEvent then
      f._scripts.OnEvent(f, event, ...)
    end
  end
end

function Mock.flushTimers(maxDelay)
  local pending = Mock.timers
  Mock.timers = {}
  for _, t in ipairs(pending) do
    if not t.cancelled and (maxDelay == nil or t.delay <= maxDelay) then
      t.fn()
    elseif not t.cancelled then
      Mock.timers[#Mock.timers + 1] = t
    end
  end
end

function Mock.makePlate(unitToken, iconVisible)
  local icon = makeTexture(nil)
  icon._shown = (iconVisible ~= false)
  local plate = CreateFrame("Frame", nil, UIParent)
  plate.namePlateUnitToken = unitToken
  plate.UnitFrame = { SoftTargetFrame = { Icon = icon } }
  return plate, icon
end

function Mock.load(addonDir)
  Mock.ns = {}
  local tocPath = addonDir .. "/NodeIcons.toc"
  local fh = assert(io.open(tocPath, "r"))
  local files = {}
  for line in fh:lines() do
    line = line:match("^%s*(.-)%s*$")
    if line ~= "" and not line:match("^#") then
      files[#files + 1] = line
    end
  end
  fh:close()
  for _, rel in ipairs(files) do
    local chunk, err = loadfile(addonDir .. "/" .. rel)
    assert(chunk, err)
    chunk("NodeIcons", Mock.ns)
  end
  Mock.fire("ADDON_LOADED", "NodeIcons")
  Mock.fire("VARIABLES_LOADED")
  Mock.fire("PLAYER_ENTERING_WORLD")
end
