-- NodeIcons: settings window (/ni) styled after UsefulPlatesAndTooltips (/upt).
-- Native Blizzard ButtonFrameTemplate chrome, black inset cards, gold caps section
-- headers with subtle hairlines, inline LookRows controls, a dusky live-preview
-- world scene with interactive mock nodes and a scripted SIMULATE sequence.
-- Built from plain frames (no secure templates, no UISpecialFrames, no StaticPopup)
-- so it never taints Gamepad UI or blocks combat actions.
-- Copyright (c) 2026 Ironship. GPL-3.0-or-later, see LICENSE.

local ADDON, ns = ...

local WHITE = "Interface\\Buttons\\WHITE8X8"
local ROUNDED_TEX = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Rounded"

local WINDOW_WIDTH = 820
local WINDOW_HEIGHT = 556
local HEADER_HEIGHT = 28
local SWITCH_HEIGHT = 50
local PREVIEW_WIDTH = 292
local MARGIN = 10
local SIDE = 12
local ROW_HEIGHT = 26
local SCROLL_BAR_WIDTH = 16
local DISABLED_ALPHA = 0.35

local COLOR = {
  edge    = { 0.35, 0.35, 0.35, 1 },
  text    = { 1, 1, 1, 1 },
  muted   = { 0.63, 0.63, 0.63, 1 },
  heading = { 1, 0.82, 0, 1 },
  track   = { 0.08, 0.08, 0.08, 1 },
  divider = { 1, 0.82, 0, 0.18 },
}

local LAYOUT = { label = 196, control = 224 }

------------------------------------------------------------------------
-- Shared /upt-style primitives
------------------------------------------------------------------------

local function ApplyBackdrop(frame, alpha, thick)
  if type(frame) ~= "table" or type(frame.SetBackdrop) ~= "function" then return end
  frame:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 16,
    edgeSize = thick and 16 or 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  frame:SetBackdropColor(0, 0, 0, alpha or 1)
  frame:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
end

local function SkinButton(button)
  if type(button) ~= "table" then return button end
  if type(button.SetNormalFontObject) == "function" then button:SetNormalFontObject("GameFontNormal") end
  if type(button.SetHighlightFontObject) == "function" then button:SetHighlightFontObject("GameFontHighlight") end
  if type(button.SetDisabledFontObject) == "function" then button:SetDisabledFontObject("GameFontDisable") end
  return button
end

local function MakeButton(parent, text, width, onClick)
  local ok, button = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
  if not ok or type(button) ~= "table" then
    button = CreateFrame("Button", nil, parent)
  end
  button:SetSize(width or 100, 22)
  if type(button.SetText) == "function" then button:SetText(text) end
  button:SetScript("OnClick", onClick)
  return SkinButton(button)
end

local function FitButton(parent, text, minWidth, onClick)
  local button = MakeButton(parent, text, minWidth or 80, onClick)
  local fs = type(button.GetFontString) == "function" and button:GetFontString() or nil
  local w = fs and type(fs.GetStringWidth) == "function" and fs:GetStringWidth() or 0
  if type(w) == "number" then
    button:SetWidth(math.max(minWidth or 80, math.ceil(w) + 22))
  end
  return button
end

local function SkinCheck(box)
  if type(box) ~= "table" then return box end
  box:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
  box:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
  box:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
  box:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  return box
end

local function SkinSlider(slider, thickness, vertical)
  if type(slider) ~= "table" then return slider end
  local track = slider.skinTrack
  if type(track) ~= "table" then
    track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(ROUNDED_TEX)
    slider.skinTrack = track
  end
  local sz = thickness or 6
  track:ClearAllPoints()
  if vertical then
    track:SetPoint("TOP", 0, 0)
    track:SetPoint("BOTTOM", 0, 0)
    track:SetWidth(sz)
  else
    track:SetPoint("LEFT", 0, 0)
    track:SetPoint("RIGHT", 0, 0)
    track:SetHeight(sz)
  end
  local c = COLOR.track
  track:SetVertexColor(c[1], c[2], c[3], c[4])
  local thumb = type(slider.GetThumbTexture) == "function" and slider:GetThumbTexture() or nil
  if type(thumb) == "table" and type(thumb.SetVertexColor) == "function" then
    pcall(thumb.SetVertexColor, thumb, 1, 1, 1, 1)
  end
  return slider
end

local function ApplyGradient(texture, bottom, top)
  texture:SetTexture(WHITE)
  if type(CreateColor) == "function" and type(texture.SetGradient) == "function" then
    local ok = pcall(texture.SetGradient, texture, "VERTICAL",
      CreateColor(bottom[1], bottom[2], bottom[3], bottom[4]),
      CreateColor(top[1], top[2], top[3], top[4]))
    if ok then return end
  end
  texture:SetVertexColor(bottom[1], bottom[2], bottom[3], (bottom[4] + top[4]) / 2)
end

-- Out-of-combat Escape close handler without UISpecialFrames (prevents Gamepad UI taint).
local function CloseOnEscape(frame, onEscape)
  if type(frame) ~= "table" or type(frame.EnableKeyboard) ~= "function" then return end
  local function inCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
  end
  local function syncKeys()
    if inCombat() then
      pcall(frame.EnableKeyboard, frame, false)
    elseif frame:IsShown() then
      pcall(frame.EnableKeyboard, frame, true)
      if type(frame.SetPropagateKeyboardInput) == "function" then
        pcall(frame.SetPropagateKeyboardInput, frame, true)
      end
    end
  end
  frame:HookScript("OnShow", syncKeys)
  frame:HookScript("OnHide", function()
    if not inCombat() then pcall(frame.EnableKeyboard, frame, false) end
  end)
  frame:HookScript("OnKeyDown", function(self, key)
    if inCombat() then return end
    if key == "ESCAPE" then
      if type(GetCurrentKeyBoardFocus) == "function" and GetCurrentKeyBoardFocus() then
        if type(self.SetPropagateKeyboardInput) == "function" then
          pcall(self.SetPropagateKeyboardInput, self, true)
        end
        return
      end
      if type(self.SetPropagateKeyboardInput) == "function" then
        pcall(self.SetPropagateKeyboardInput, self, false)
      end
      if type(onEscape) == "function" then onEscape(self) else self:Hide() end
    elseif type(self.SetPropagateKeyboardInput) == "function" then
      pcall(self.SetPropagateKeyboardInput, self, true)
    end
  end)
  local watcher = CreateFrame("Frame", nil, frame)
  pcall(watcher.RegisterEvent, watcher, "PLAYER_REGEN_DISABLED")
  pcall(watcher.RegisterEvent, watcher, "PLAYER_REGEN_ENABLED")
  watcher:SetScript("OnEvent", syncKeys)
  syncKeys()
end

local function CardHeader(pane, text, side)
  local title = pane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", pane, "TOPLEFT", side or SIDE, -12)
  title:SetText(text)
  local rule = pane:CreateTexture(nil, "ARTWORK")
  local d = COLOR.divider
  rule:SetColorTexture(d[1], d[2], d[3], d[4])
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", pane, "TOPLEFT", 8, -34)
  rule:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -8, -34)
  return title, rule
end

local function CardHint(pane, text, side)
  local pad = side or SIDE
  local hint = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", pad, 12)
  hint:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -pad, 12)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)
  hint:SetText(text)
  local rule = pane:CreateTexture(nil, "ARTWORK")
  local d = COLOR.divider
  rule:SetColorTexture(d[1], d[2], d[3], d[4])
  rule:SetHeight(1)
  rule:SetPoint("BOTTOMLEFT", hint, "TOPLEFT", 0, 8)
  rule:SetPoint("RIGHT", pane, "RIGHT", -pad, 0)
  return hint, rule
end

local function SectionHeader(parent, text)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(20)
  row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  row.label:SetPoint("LEFT", 0, 0)
  row.label:SetText(text)
  local h = COLOR.heading
  row.label:SetTextColor(h[1], h[2], h[3])
  local rule = row:CreateTexture(nil, "ARTWORK")
  local d = COLOR.divider
  rule:SetColorTexture(d[1], d[2], d[3], d[4])
  rule:SetHeight(1)
  rule:SetPoint("LEFT", row.label, "RIGHT", 8, 0)
  rule:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  return row
end

local function ScrollColumn(parent)
  local holder = CreateFrame("Frame", nil, parent)
  local scroll = CreateFrame("ScrollFrame", nil, holder)
  scroll:SetPoint("TOPLEFT", 0, 0)
  scroll:SetPoint("BOTTOMRIGHT", -SCROLL_BAR_WIDTH + 2, 0)
  scroll:EnableMouseWheel(true)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(1, 1)
  scroll:SetScrollChild(content)

  local bar = CreateFrame("Slider", nil, holder)
  bar:SetOrientation("VERTICAL")
  bar:SetWidth(12)
  bar:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
  bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(1)
  if type(bar.SetThumbTexture) == "function" then
    bar:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Vertical")
  end
  SkinSlider(bar, 6, true)

  local function offset()
    local v = type(scroll.GetVerticalScroll) == "function" and scroll:GetVerticalScroll() or 0
    return type(v) == "number" and v or 0
  end
  local function maxScroll()
    return math.max(0, (content:GetHeight() or 0) - (scroll:GetHeight() or 0))
  end
  local function sync()
    local max = maxScroll()
    bar._sync = true
    bar:SetMinMaxValues(0, math.max(max, 0.001))
    bar:SetShown(max > 0)
    if offset() > max and type(scroll.SetVerticalScroll) == "function" then
      scroll:SetVerticalScroll(max)
    end
    bar:SetValue(max - math.min(offset(), max))
    bar._sync = false
  end
  local function fitWidth()
    local w = type(scroll.GetWidth) == "function" and scroll:GetWidth() or 0
    if type(w) == "number" and w > 0 then content:SetWidth(w) end
  end
  scroll:SetScript("OnMouseWheel", function(_, delta)
    if type(scroll.SetVerticalScroll) == "function" then
      scroll:SetVerticalScroll(math.min(math.max(offset() - (delta or 0) * 24, 0), maxScroll()))
    end
    sync()
  end)
  scroll:SetScript("OnSizeChanged", function(_, width)
    if type(width) == "number" and width > 0 then content:SetWidth(width) else fitWidth() end
    sync()
  end)
  holder:SetScript("OnShow", function()
    fitWidth()
    sync()
  end)
  bar:SetScript("OnValueChanged", function(_, value)
    if bar._sync or type(value) ~= "number" then return end
    local max = maxScroll()
    if type(scroll.SetVerticalScroll) == "function" then
      scroll:SetVerticalScroll(math.min(math.max(max - value, 0), max))
    end
  end)
  holder.scroll, holder.content, holder.bar = scroll, content, bar
  function holder:Fit(height)
    fitWidth()
    content:SetHeight(math.max(1, height))
    sync()
  end
  return holder
end

-- Dusky world backdrop matching UsefulPlatesAndTooltips Core/Preview.lua Scene().
local function CreateWorldScene(parent, width, height)
  local okTpl, scene = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
  if not okTpl or type(scene) ~= "table" then scene = CreateFrame("Frame", nil, parent) end
  scene:SetSize(width, height)
  if type(scene.SetClipsChildren) == "function" then scene:SetClipsChildren(true) end
  if type(scene.SetBackdrop) == "function" then
    scene:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
    scene:SetBackdropBorderColor(0, 0, 0, 1)
  end
  local ground = scene:CreateTexture(nil, "BACKGROUND", nil, -8)
  ground:SetPoint("TOPLEFT", 1, -1)
  ground:SetPoint("BOTTOMRIGHT", -1, 1)
  ground:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
  ground:SetTexCoord(0, 0.26, 0, 0.18)
  ground:SetVertexColor(0.75, 0.8, 0.75)

  local sky = scene:CreateTexture(nil, "BACKGROUND", nil, -7)
  sky:SetAllPoints(ground)
  ApplyGradient(sky, { 0.055, 0.08, 0.04, 0.25 }, { 0.07, 0.1, 0.15, 0.6 })

  local topShade = scene:CreateTexture(nil, "BACKGROUND", nil, -6)
  topShade:SetPoint("TOPLEFT", ground, "TOPLEFT")
  topShade:SetPoint("TOPRIGHT", ground, "TOPRIGHT")
  topShade:SetHeight(26)
  ApplyGradient(topShade, { 0, 0, 0, 0 }, { 0, 0, 0, 0.6 })

  local bottomShade = scene:CreateTexture(nil, "BACKGROUND", nil, -6)
  bottomShade:SetPoint("BOTTOMLEFT", ground, "BOTTOMLEFT")
  bottomShade:SetPoint("BOTTOMRIGHT", ground, "BOTTOMRIGHT")
  bottomShade:SetHeight(30)
  ApplyGradient(bottomShade, { 0, 0, 0, 0.65 }, { 0, 0, 0, 0 })

  return scene
end

------------------------------------------------------------------------
-- Taint-free confirm modal (no StaticPopup_Show)
------------------------------------------------------------------------

local confirmDialog
local function ShowConfirm(title, message, acceptLabel, onAccept)
  if not confirmDialog then
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetFrameLevel(100)
    local shade = catcher:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.45)
    catcher:Hide()

    local okTpl, box = pcall(CreateFrame, "Frame", "NodeIconsConfirm", catcher,
      BackdropTemplateMixin and "BackdropTemplate" or nil)
    if not okTpl or type(box) ~= "table" then box = CreateFrame("Frame", "NodeIconsConfirm", catcher) end
    box:SetSize(360, 134)
    box:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    box:SetFrameLevel(105)
    box:EnableMouse(true)
    box:SetClampedToScreen(true)
    ApplyBackdrop(box, 0.98, true)

    local heading = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", 16, -14)
    heading:SetPoint("RIGHT", -16, 0)
    heading:SetJustifyH("LEFT")
    heading:SetTextColor(COLOR.heading[1], COLOR.heading[2], COLOR.heading[3])

    local rule = box:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 12, -34)
    rule:SetPoint("TOPRIGHT", -12, -34)

    local body = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", 16, -44)
    body:SetWidth(328)
    body:SetJustifyH("LEFT")
    body:SetWordWrap(true)

    local function dismiss()
      box.pendingAccept = nil
      box:Hide()
      catcher:Hide()
    end
    catcher:SetScript("OnClick", dismiss)

    local cancelBtn = FitButton(box, CANCEL or "Cancel", 90, dismiss)
    cancelBtn:SetPoint("BOTTOMRIGHT", -14, 14)

    local acceptBtn = FitButton(box, OKAY or "Reset", 96, function()
      local fn = box.pendingAccept
      dismiss()
      if type(fn) == "function" then fn() end
    end)
    acceptBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -8, 0)

    CloseOnEscape(box, dismiss)
    confirmDialog = {
      catcher = catcher, box = box, heading = heading, body = body,
      acceptBtn = acceptBtn, dismiss = dismiss,
    }
  end
  local dlg = confirmDialog
  dlg.heading:SetText(title or "NodeIcons")
  dlg.body:SetText(message or "")
  dlg.acceptBtn:SetText(acceptLabel or "Reset")
  dlg.box.pendingAccept = onAccept
  dlg.catcher:Show()
  dlg.box:Show()
  return dlg.box
end

------------------------------------------------------------------------
-- LookRows-style settings row builders
------------------------------------------------------------------------

local function MakeRow(parent, labelText, opts)
  opts = opts or {}
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(LAYOUT.label + LAYOUT.control + 40, ROW_HEIGHT)
  row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.label:SetPoint("LEFT", 6, 0)
  row.label:SetWidth(LAYOUT.label - 8)
  row.label:SetJustifyH("LEFT")
  row.label:SetText(labelText)
  row.enabledIf = opts.enabledIf

  if opts.tooltip then
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(labelText, 1, 0.82, 0)
      GameTooltip:AddLine(opts.tooltip, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
  end

  function row:ApplyEnabled(widget)
    local enabled = true
    if type(self.enabledIf) == "function" then
      local ok, res = pcall(self.enabledIf)
      enabled = not ok or (res and true or false)
    end
    self:SetAlpha(enabled and 1 or DISABLED_ALPHA)
    if widget then
      widget:EnableMouse(enabled)
      if type(widget.EnableMouseWheel) == "function" then widget:EnableMouseWheel(enabled) end
    end
  end
  return row
end

local function CheckRow(parent, labelText, get, set, opts)
  opts = opts or {}
  local row = MakeRow(parent, labelText, opts)
  local box = CreateFrame("CheckButton", nil, row)
  box:SetSize(24, 24)
  box:SetPoint("LEFT", row, "LEFT", LAYOUT.label, 0)
  SkinCheck(box)
  box:SetScript("OnClick", function(self)
    set(self:GetChecked() and true or false)
  end)
  function row:Refresh()
    box:SetChecked(get() and true or false)
    self:ApplyEnabled(box)
  end
  row.widget = box
  row:Refresh()
  return row
end

local function SliderRow(parent, labelText, minVal, maxVal, step, get, set, opts)
  opts = opts or {}
  local row = MakeRow(parent, labelText, opts)
  local slider = CreateFrame("Slider", nil, row)
  slider:SetOrientation("HORIZONTAL")
  slider:SetSize(LAYOUT.control - 52, 18)
  slider:SetPoint("LEFT", row, "LEFT", LAYOUT.label + 2, 0)
  slider:SetMinMaxValues(minVal, maxVal)
  slider:SetValueStep(step)
  if type(slider.SetObeyStepOnDrag) == "function" then slider:SetObeyStepOnDrag(true) end
  if type(slider.SetThumbTexture) == "function" then
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local thumb = slider:GetThumbTexture()
    if thumb and type(thumb.SetSize) == "function" then thumb:SetSize(18, 24) end
  end
  SkinSlider(slider, 6, false)

  local valueText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  valueText:SetPoint("LEFT", slider, "RIGHT", 8, 0)
  local suffix = opts.suffix or ""
  local function formatVal(v)
    if type(opts.format) == "function" then return opts.format(v) end
    return string.format("%d", math.floor(v + 0.5)) .. suffix
  end

  local updating = false
  slider:SetScript("OnValueChanged", function(_, value)
    if type(value) ~= "number" then return end
    local snapped = math.floor(value / step + 0.5) * step
    snapped = math.max(minVal, math.min(maxVal, snapped))
    valueText:SetText(formatVal(snapped))
    if updating then return end
    set(snapped)
  end)
  slider:SetScript("OnMouseWheel", function(self, delta)
    self:SetValue((self:GetValue() or minVal) + (delta or 0) * step)
  end)

  function row:Refresh()
    updating = true
    local v = tonumber(get()) or minVal
    slider:SetValue(v)
    valueText:SetText(formatVal(v))
    updating = false
    self:ApplyEnabled(slider)
  end
  row.widget = slider
  row.valueText = valueText
  row:Refresh()
  return row
end

local function ButtonRow(parent, labelText, buttonText, onClick, opts)
  opts = opts or {}
  local row = MakeRow(parent, labelText, opts)
  local btn = MakeButton(row, buttonText, 124, onClick)
  btn:SetPoint("LEFT", row, "LEFT", LAYOUT.label, 0)
  function row:Refresh()
    self:ApplyEnabled(btn)
  end
  row.widget = btn
  row:Refresh()
  return row
end

------------------------------------------------------------------------
-- Saved window position
------------------------------------------------------------------------

local VALID_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true,
  LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function ApplyWindowPoint(win)
  win:ClearAllPoints()
  local p = ns.db and ns.db.window
  if type(p) == "table" and VALID_POINTS[p.point]
      and type(p.x) == "number" and type(p.y) == "number"
      and p.x == p.x and p.y == p.y
      and p.x ~= math.huge and p.x ~= -math.huge
      and p.y ~= math.huge and p.y ~= -math.huge then
    local rel = VALID_POINTS[p.relativePoint] and p.relativePoint or p.point
    win:SetPoint(p.point, UIParent, rel, p.x, p.y)
  else
    win:SetPoint("CENTER")
  end
end

local function RememberWindowPoint(win)
  if type(win.GetPoint) ~= "function" or not ns.db then return end
  local point, _, relativePoint, x, y = win:GetPoint(1)
  if VALID_POINTS[point] and type(x) == "number" and type(y) == "number" then
    ns.db.window = {
      point = point,
      relativePoint = VALID_POINTS[relativePoint] and relativePoint or point,
      x = x,
      y = y,
    }
  end
end

------------------------------------------------------------------------
-- Settings window + interactive Live Preview
------------------------------------------------------------------------

local window
local controls = {}
local previewNodes = {}
local previewState = "ready" -- "far" | "ready" | "locked"
local stateButtons = {}
local simTicker = nil
local simButton = nil
local masterSwitch, statusLine

local function StatusText()
  if not ns.Available() then
    return "Soft-target interact is not available on this client."
  end
  if not (ns.db and ns.db.enabled) then
    return "Switched off. Your original game CVars are restored."
  end
  return "Running. Walk up to a herb, vein, skinnable corpse, chest or fishing bobber."
end

local SAMPLE_PRICES = {
  herb = 4500,     -- 45s
  ore  = 12000,    -- 1g 20s
  skin = 6200,     -- 62s
}

local function BuildPreviewDetails(kind, sampleName, locked)
  local opts = {
    skipTooltip = true,
    isPickLock = (kind == "treasure" and locked),
    level = kind == "skin" and 10 or nil,
  }
  local d = ns.GetNodeDetails and ns.GetNodeDetails(kind, nil, sampleName, opts) or {}
  if kind == "bobber" and not d.need then
    d.skillName = ns.GetSkillLabel and ns.GetSkillLabel("fish") or "Fishing"
    d.need = 205
    d.colorHex = locked and "ff4040" or "40bf40"
  elseif locked and d.need then
    d.colorHex = "ff4040"
  end
  if not d.priceText and SAMPLE_PRICES[kind] and ns.FormatMoney then
    d.price = SAMPLE_PRICES[kind]
    d.priceText = ns.FormatMoney(SAMPLE_PRICES[kind])
  end
  return d
end

local function RefreshPreview()
  if not window then return end
  local db = ns.db
  local scale = math.max(0.4, math.min(1.45, (tonumber(db.size) or 100) / 100 * 0.85))
  local yOff = math.max(-22, math.min(22, (tonumber(db.height) or 0) * 0.25))
  local bright = (tonumber(db.brightness) or 100) / 100
  local stateAlpha = (ns.STATE_ALPHA and ns.STATE_ALPHA[previewState]) or 1
  local locked = previewState == "locked"

  for _, item in ipairs(previewNodes) do
    local enabled = db.enabled and ns.IsKindEnabled(item.kind)
    item.holder:ClearAllPoints()
    item.holder:SetPoint("CENTER", item.slot, "CENTER", 0, 14 + yOff)
    item.widget:SetBaseSize(34 * scale)
    ns.ApplyActionIcon(item.widget.texture, item.kind, locked or not enabled)
    item.holder:SetAlpha(enabled and (stateAlpha * bright) or 0.22)

    local details = BuildPreviewDetails(item.kind, item.sample, locked)
    local infoText = ns.BuildOverlayText and ns.BuildOverlayText(
      item.sample, details, db.showLabel, db.showSkill, db.showValue
    ) or ""
    item.label:SetText(infoText)
    item.label:SetShown(infoText ~= "")
    item.label:SetAlpha(enabled and 1 or 0.35)
    item.caption:SetTextColor(enabled and 0.72 or 0.42, enabled and 0.72 or 0.42, enabled and 0.72 or 0.42)

    if window:IsShown() and enabled and db.animate then
      if not item.widget.bob:IsPlaying() then item.widget.bob:Play() end
    else
      item.widget.bob:Stop()
    end
  end

  for key, btn in pairs(stateButtons) do
    local active = key == previewState
    local fs = type(btn.GetFontString) == "function" and btn:GetFontString() or nil
    if fs and type(fs.SetTextColor) == "function" then
      if active then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(1, 0.82, 0) end
    end
  end
end

local function PopAllPreview()
  if not (ns.db and ns.db.popOnReady) then return end
  for _, item in ipairs(previewNodes) do
    if ns.db.enabled and ns.IsKindEnabled(item.kind) then
      item.widget.pop:Stop()
      item.widget.pop:Play()
    end
  end
end

local function StopSimulation()
  if simTicker then
    if type(simTicker.Cancel) == "function" then simTicker:Cancel() end
    simTicker = nil
  end
  if simButton then simButton:SetText("Simulate") end
end

local function StartSimulation()
  StopSimulation()
  if type(C_Timer) ~= "table" or type(C_Timer.NewTicker) ~= "function" then
    previewState = "ready"
    RefreshPreview()
    PopAllPreview()
    return
  end
  local elapsed = 0
  previewState = "far"
  RefreshPreview()
  local popped = false
  local lockedShown = false
  if simButton then simButton:SetText("Stop") end
  simTicker = C_Timer.NewTicker(0.1, function()
    elapsed = elapsed + 0.1
    if elapsed >= 1.1 and not popped then
      popped = true
      previewState = "ready"
      RefreshPreview()
      PopAllPreview()
    elseif elapsed >= 3.0 and not lockedShown then
      lockedShown = true
      previewState = "locked"
      RefreshPreview()
    elseif elapsed >= 4.4 then
      StopSimulation()
      previewState = "ready"
      RefreshPreview()
    end
  end)
end

function ns.RefreshUI()
  if not window then return end
  if masterSwitch then masterSwitch:SetChecked(ns.db.enabled and true or false) end
  if statusLine then statusLine:SetText(StatusText()) end
  for _, ctrl in ipairs(controls) do
    if type(ctrl.Refresh) == "function" then ctrl:Refresh() end
  end
  RefreshPreview()
end

local function BuildPreviewPane(pane)
  ApplyBackdrop(pane, 1)
  CardHeader(pane, "Live preview", SIDE)

  local cardW = PREVIEW_WIDTH - 2 * SIDE
  local scene = CreateWorldScene(pane, cardW, 226)
  scene:SetPoint("TOP", pane, "TOP", 0, -44)

  previewNodes = {}
  local topCount = math.min(3, #ns.KINDS)
  local bottomCount = math.max(0, #ns.KINDS - topCount)
  local cellH = 104
  for i, info in ipairs(ns.KINDS) do
    local isTop = i <= topCount
    local row = isTop and 0 or 1
    local rowCount = isTop and topCount or bottomCount
    local col = isTop and (i - 1) or (i - topCount - 1)
    local cellW = cardW / math.max(1, rowCount)
    local slot = CreateFrame("Button", nil, scene)
    slot:SetSize(cellW - 8, cellH - 6)
    slot:SetPoint("TOPLEFT", scene, "TOPLEFT", 4 + col * cellW, -8 - row * cellH)

    local plinth = slot:CreateTexture(nil, "BACKGROUND", nil, 1)
    plinth:SetSize(44, 10)
    plinth:SetPoint("CENTER", slot, "CENTER", 0, -14)
    plinth:SetColorTexture(0, 0, 0, 0.35)

    local holder = CreateFrame("Frame", nil, slot)
    holder:SetSize(40, 40)
    holder:SetPoint("CENTER", slot, "CENTER", 0, 8)
    local widget = ns.CreateIconWidget(holder, 36)

    local nodeLabel = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nodeLabel:SetPoint("TOP", slot, "CENTER", 0, -8)
    nodeLabel:SetText(info.sample)
    nodeLabel:SetShadowOffset(1, -1)
    nodeLabel:SetShadowColor(0, 0, 0, 1)

    local caption = slot:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    caption:SetPoint("BOTTOM", slot, "BOTTOM", 0, 2)
    caption:SetText(info.shortLabel or info.label)

    slot:SetScript("OnClick", function()
      if ns.db.enabled and ns.IsKindEnabled(info.key) then
        widget.pop:Stop()
        widget.pop:Play()
      end
    end)
    slot:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(info.label, 1, 0.82, 0)
      GameTooltip:AddLine("Click to test the in-reach pop animation.", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)

    previewNodes[#previewNodes + 1] = {
      kind = info.key,
      sample = info.sample,
      slot = slot,
      holder = holder,
      widget = widget,
      label = nodeLabel,
      caption = caption,
    }
  end

  -- TRY IT header + state selector buttons
  local tryHead = SectionHeader(pane, "TRY IT")
  tryHead:SetPoint("TOPLEFT", scene, "BOTTOMLEFT", 0, -10)
  tryHead:SetPoint("RIGHT", pane, "RIGHT", -SIDE, 0)

  local states = {
    { key = "far",    label = "Far" },
    { key = "ready",  label = "In reach" },
    { key = "locked", label = "Locked" },
  }
  local btnW = math.floor((cardW - 8) / 3)
  stateButtons = {}
  for i, st in ipairs(states) do
    local b = MakeButton(pane, st.label, btnW, function()
      StopSimulation()
      local prev = previewState
      previewState = st.key
      RefreshPreview()
      if st.key == "ready" and prev ~= "ready" then
        PopAllPreview()
      end
    end)
    b:SetPoint("TOPLEFT", tryHead, "BOTTOMLEFT", (i - 1) * (btnW + 4), -6)
    stateButtons[st.key] = b
  end

  -- SIMULATE block matching Core/LookRows.lua
  local sim = CreateFrame("Frame", nil, pane)
  sim:SetPoint("TOPLEFT", tryHead, "BOTTOMLEFT", 0, -38)
  sim:SetPoint("RIGHT", pane, "RIGHT", -SIDE, 0)
  sim:SetHeight(24)

  local simHead = sim:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  simHead:SetPoint("LEFT", sim, "LEFT", 0, 0)
  simHead:SetText("SIMULATE")
  simHead:SetTextColor(COLOR.heading[1], COLOR.heading[2], COLOR.heading[3])

  simButton = MakeButton(sim, "Simulate", 96, function()
    if simTicker then StopSimulation() else StartSimulation() end
  end)
  simButton:SetHeight(20)
  simButton:SetPoint("RIGHT", sim, "RIGHT", 0, 0)
  simButton:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Simulate walk-up", 1, 0.82, 0)
    GameTooltip:AddLine("Plays the full sequence in the preview: dimmed out of reach, pops when you can gather it, then desaturated when locked.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  simButton:HookScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)

  local simRule = sim:CreateTexture(nil, "ARTWORK")
  simRule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
  simRule:SetHeight(1)
  simRule:SetPoint("LEFT", simHead, "RIGHT", 8, 0)
  simRule:SetPoint("RIGHT", simButton, "LEFT", -8, 0)

  CardHint(pane, "Icons use WoW's native cursor art with automatic fallback. Click any mock node to test its pop, or change sliders on the right to see updates live.", SIDE)
end

local function BuildSettingsPane(area)
  ApplyBackdrop(area, 1)
  CardHeader(area, "Settings", SIDE)

  local column = ScrollColumn(area)
  column:SetPoint("TOPLEFT", area, "TOPLEFT", 6, -40)
  column:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -6, 40)
  local content = column.content

  controls = {}
  local function enabledCheck() return ns.db and ns.db.enabled end
  local function place(row, y, height)
    controls[#controls + 1] = row
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -y)
    row:SetPoint("RIGHT", content, "RIGHT", -6, 0)
    return y + (height or ROW_HEIGHT)
  end
  local function section(y, title)
    if y > 0 then y = y + 8 end
    return place(SectionHeader(content, title), y, 26)
  end

  local y = section(0, "NODES")
  for _, info in ipairs(ns.KINDS) do
    local k = info.key
    y = place(CheckRow(content, info.label,
      function() return ns.IsKindEnabled(k) end,
      function(v) ns.SetKind(k, v) end,
      { tooltip = "Show an action icon when approaching " .. info.label:lower() .. ".", enabledIf = enabledCheck }), y)
  end

  y = section(y, "APPEARANCE")
  y = place(SliderRow(content, "Icon size", 50, 200, 10,
    function() return ns.db.size end,
    function(v) ns.Set("size", v) end,
    { suffix = "%", tooltip = "Scales the action icon over the node.", enabledIf = enabledCheck }), y, 32)
  y = place(SliderRow(content, "Height offset", -80, 60, 5,
    function() return ns.db.height end,
    function(v) ns.Set("height", v) end,
    { format = function(v) return (v > 0 and "+" or "") .. string.format("%d", math.floor(v + 0.5)) end,
      tooltip = "Moves the icon down toward the ground (negative) or higher above the node (positive).",
      enabledIf = enabledCheck }), y, 32)
  y = place(SliderRow(content, "Brightness", 20, 100, 5,
    function() return ns.db.brightness end,
    function(v) ns.Set("brightness", v) end,
    { suffix = "%", tooltip = "Overall opacity of the icon (out-of-reach and locked states scale relative to this).",
      enabledIf = enabledCheck }), y, 32)
  y = place(SliderRow(content, "Detection range", 5, 15, 1,
    function() return ns.db.range end,
    function(v) ns.Set("range", v) end,
    { suffix = " yd", tooltip = "How far away WoW soft-targets the node (up to 15 yards).",
      enabledIf = enabledCheck }), y, 32)
  y = place(CheckRow(content, "Show node name",
    function() return ns.db.showLabel end,
    function(v) ns.Set("showLabel", v) end,
    { tooltip = "Displays the object's name below the action icon.", enabledIf = enabledCheck }), y)
  y = place(CheckRow(content, "Show required skill",
    function() return ns.db.showSkill end,
    function(v) ns.Set("showSkill", v) end,
    { tooltip = "Displays the required Herbalism/Mining/Skinning skill, Lockpicking skill for locked chests, or Fishing skill for your current zone, colored by your skill level.", enabledIf = enabledCheck }), y)
  y = place(CheckRow(content, "Show auction value",
    function() return ns.db.showValue end,
    function(v) ns.Set("showValue", v) end,
    { tooltip = "Displays the item's Auction House market value (reads automatically from Goldwright, AuctionMaster, Auctionator, TSM, RECrystallize, Oribos Exchange, Auctioneer or GetAuctionBuyout).", enabledIf = enabledCheck }), y)
  y = place(CheckRow(content, "Hide Blizzard icon",
    function() return ns.db.hideBlizzardIcon end,
    function(v) ns.Set("hideBlizzardIcon", v) end,
    { tooltip = "Hides the game's default soft-target icon while NodeIcons is visible so icons never overlap.",
      enabledIf = enabledCheck }), y)

  y = section(y, "ANIMATION")
  y = place(CheckRow(content, "Breathing pulse",
    function() return ns.db.animate end,
    function(v) ns.Set("animate", v) end,
    { tooltip = "Gentle breathing motion on the icon while a node is targeted.", enabledIf = enabledCheck }), y)
  y = place(CheckRow(content, "Pop when in reach",
    function() return ns.db.popOnReady end,
    function(v) ns.Set("popOnReady", v) end,
    { tooltip = "Quick scale-pop the moment you move close enough to gather the node.", enabledIf = enabledCheck }), y)

  y = section(y, "FILTERS")
  y = place(CheckRow(content, "Only my professions",
    function() return ns.db.onlyTrained end,
    function(v) ns.Set("onlyTrained", v) end,
    { tooltip = "Only show herb, ore and skinning icons if this character has Herbalism, Mining or Skinning.", enabledIf = enabledCheck }), y)
  y = place(CheckRow(content, "Hide in combat",
    function() return ns.db.hideInCombat end,
    function(v) ns.Set("hideInCombat", v) end,
    { tooltip = "Hides node icons while you are in combat.", enabledIf = enabledCheck }), y)
  y = place(CheckRow(content, "Hide in instances",
    function() return ns.db.hideInInstances end,
    function(v) ns.Set("hideInInstances", v) end,
    { tooltip = "Hides node icons inside dungeons, raids, battlegrounds and arenas.", enabledIf = enabledCheck }), y)

  y = section(y, "DIAGNOSTICS")
  local previewIdx = 1
  y = place(ButtonRow(content, "Preview on screen", "Show in center", function()
    local kind = ns.PREVIEW_ORDER[previewIdx] or "herb"
    previewIdx = (previewIdx % #ns.PREVIEW_ORDER) + 1
    if type(ns.StartPreview) == "function" then ns.StartPreview(kind) end
  end, { tooltip = "Displays the real overlay in the center of your screen (out of reach -> in reach -> locked). Each click cycles to the next node type.",
         enabledIf = enabledCheck }), y, 28)
  y = place(ButtonRow(content, "Status & CVars", "Print to chat", function()
    if type(ns.PrintDebug) == "function" then ns.PrintDebug() end
  end, { tooltip = "Prints active target status, nameplate anchoring info and managed SoftTarget CVars to chat (same as /ni status)." }), y, 28)

  column:Fit(y + 12)

  local resetBtn = FitButton(area, "Reset defaults", 120, function()
    ShowConfirm("NodeIcons", "Reset all NodeIcons settings to their defaults?", "Reset defaults", function()
      ns.ResetDefaults()
    end)
  end)
  resetBtn:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -10, 10)
end

local function CreateSettingsWindow()
  local okTpl, f = pcall(CreateFrame, "Frame", "NodeIconsSettings", UIParent, "ButtonFrameTemplate")
  local nativeChrome = okTpl and type(f) == "table"
  if not nativeChrome then
    local okBg, fb = pcall(CreateFrame, "Frame", "NodeIconsSettings", UIParent, "BackdropTemplate")
    f = (okBg and type(fb) == "table") and fb or CreateFrame("Frame", "NodeIconsSettings", UIParent)
    ApplyBackdrop(f, 0.97, true)
  else
    if type(ButtonFrameTemplate_HidePortrait) == "function" then ButtonFrameTemplate_HidePortrait(f) end
    if type(f.Inset) == "table" then f.Inset:Hide() end
  end
  window = f
  f:Hide()
  f:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    if type(self.StopMovingOrSizing) == "function" then self:StopMovingOrSizing() end
    RememberWindowPoint(self)
  end)
  ApplyWindowPoint(f)
  CloseOnEscape(f)

  if nativeChrome and (type(f.SetTitle) == "function" or type(f.TitleText) == "table") then
    if type(f.SetTitle) == "function" then f:SetTitle("NodeIcons") else f.TitleText:SetText("NodeIcons") end
    if type(f.CloseButton) == "table" then
      f.CloseButton:SetScript("OnClick", function() f:Hide() end)
    end
  else
    local heading = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 16, -12)
    heading:SetText("NodeIcons")
    heading:SetTextColor(COLOR.heading[1], COLOR.heading[2], COLOR.heading[3])
    if type(f.CloseButton) ~= "table" then
      local okClose, close = pcall(CreateFrame, "Button", nil, f, "UIPanelCloseButton")
      if okClose and type(close) == "table" then
        close:SetPoint("TOPRIGHT", -6, -6)
        close:SetScript("OnClick", function() f:Hide() end)
        f.CloseButton = close
      end
    end
  end

  -- Top switch strip (exact /upt module header pattern)
  local topY = HEADER_HEIGHT
  masterSwitch = CreateFrame("CheckButton", nil, f)
  masterSwitch:SetSize(24, 24)
  masterSwitch:SetPoint("TOPLEFT", MARGIN + 10, -(topY + 6))
  SkinCheck(masterSwitch)
  masterSwitch.label = masterSwitch:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  masterSwitch.label:SetPoint("LEFT", masterSwitch, "RIGHT", 4, 0)
  masterSwitch.label:SetText("Enable NodeIcons")
  masterSwitch:SetScript("OnClick", function(self)
    ns.Set("enabled", self:GetChecked() and true or false)
  end)

  statusLine = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  statusLine:SetPoint("TOPLEFT", MARGIN + 38, -(topY + 29))
  statusLine:SetPoint("TOPRIGHT", -140, -(topY + 29))
  statusLine:SetJustifyH("LEFT")

  local versionText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  versionText:SetPoint("TOPRIGHT", -MARGIN - 10, -(topY + 12))
  versionText:SetText("v" .. tostring(ns.VERSION or "0.1.0"))

  local switchRule = f:CreateTexture(nil, "ARTWORK")
  switchRule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
  switchRule:SetHeight(1)
  switchRule:SetPoint("TOPLEFT", MARGIN, -(topY + SWITCH_HEIGHT - 2))
  switchRule:SetPoint("TOPRIGHT", -MARGIN, -(topY + SWITCH_HEIGHT - 2))

  -- Summary strip above the two inset cards
  local summaryY = topY + SWITCH_HEIGHT + 4
  local summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  summary:SetPoint("TOPLEFT", MARGIN + 4, -summaryY)
  summary:SetPoint("TOPRIGHT", -MARGIN - 4, -summaryY)
  summary:SetJustifyH("LEFT")
  summary:SetText("Shows a crisp native WoW action icon over nearby herbs, ore veins, skinnable corpses, treasure chests and your fishing bobber.")

  local cardsTop = summaryY + 24
  local okPane, pane = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okPane or type(pane) ~= "table" then pane = CreateFrame("Frame", nil, f) end
  pane:SetPoint("TOPLEFT", MARGIN, -cardsTop)
  pane:SetPoint("BOTTOMLEFT", MARGIN, MARGIN)
  pane:SetWidth(PREVIEW_WIDTH)
  BuildPreviewPane(pane)

  local okArea, area = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okArea or type(area) ~= "table" then area = CreateFrame("Frame", nil, f) end
  area:SetPoint("TOPLEFT", pane, "TOPRIGHT", MARGIN, 0)
  area:SetPoint("BOTTOMRIGHT", -MARGIN, MARGIN)
  BuildSettingsPane(area)

  f:HookScript("OnShow", function()
    ns.RefreshUI()
  end)
  f:HookScript("OnHide", function()
    StopSimulation()
    for _, item in ipairs(previewNodes) do item.widget.bob:Stop() end
    if confirmDialog and confirmDialog.dismiss then confirmDialog.dismiss() end
  end)

  ns.settingsWindow = f
  ns.previewNodes = previewNodes
  ns.RefreshUI()
  return f
end

function ns.ToggleUI()
  if not window then CreateSettingsWindow() end
  if window:IsShown() then
    window:Hide()
  else
    window:Show()
  end
end

-- Register Options > AddOns launcher (taint-free: addSearchTags = false, deferred open).
function ns.RegisterOptionsLauncher()
  local function openDeferred()
    local function show()
      if not (window and window:IsShown()) then ns.ToggleUI() end
    end
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
      C_Timer.After(0, show)
    else
      show()
    end
  end
  if type(Settings) == "table"
      and type(Settings.RegisterVerticalLayoutCategory) == "function"
      and type(Settings.RegisterInitializer) == "function"
      and type(Settings.RegisterAddOnCategory) == "function"
      and type(CreateSettingsButtonInitializer) == "function" then
    local cat = Settings.RegisterVerticalLayoutCategory("NodeIcons")
    local init = CreateSettingsButtonInitializer("NodeIcons", "Open settings", openDeferred,
      "Open the NodeIcons settings window. You can also type /ni.", false)
    Settings.RegisterInitializer(cat, init)
    Settings.RegisterAddOnCategory(cat)
    return true
  end
  return false
end
