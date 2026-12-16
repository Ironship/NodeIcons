-- NodeIcons: node skill requirements, zone-based fishing skill table,
-- player skill readers, auction price providers and coin formatting.
-- Copyright (c) 2026 Ironship. GPL-3.0-or-later, see LICENSE.

local _, ns = ...

local Read, Secret = ns.Read, ns.Secret

------------------------------------------------------------------------
-- Coin formatting (inline WoW MoneyFrame textures)
------------------------------------------------------------------------

local GOLD_ICON   = "|TInterface\\MoneyFrame\\UI-GoldIcon:11:11:1:0|t"
local SILVER_ICON = "|TInterface\\MoneyFrame\\UI-SilverIcon:11:11:1:0|t"
local COPPER_ICON = "|TInterface\\MoneyFrame\\UI-CopperIcon:11:11:1:0|t"

function ns.FormatMoney(copper)
  if type(copper) ~= "number" or copper <= 0 or copper ~= copper then return nil end
  copper = math.floor(copper + 0.5)
  local g = math.floor(copper / 10000)
  local s = math.floor(copper / 100) % 100
  local c = copper % 100
  if g > 0 then
    if s > 0 then
      return string.format("|cffffffff%d|r%s |cffffffff%d|r%s", g, GOLD_ICON, s, SILVER_ICON)
    end
    return string.format("|cffffffff%d|r%s", g, GOLD_ICON)
  elseif s > 0 then
    if c > 0 then
      return string.format("|cffffffff%d|r%s |cffffffff%d|r%s", s, SILVER_ICON, c, COPPER_ICON)
    end
    return string.format("|cffffffff%d|r%s", s, SILVER_ICON)
  end
  return string.format("|cffffffff%d|r%s", c, COPPER_ICON)
end

------------------------------------------------------------------------
-- Auction value providers (Auctionator, TSM, RECrystallize, Auctioneer, OE, GetAuctionBuyout)
------------------------------------------------------------------------

local function PositiveNumber(v)
  if type(v) == "number" and not Secret(v) and v > 0 and v == v and v ~= math.huge then
    return math.floor(v + 0.5)
  end
  return nil
end

function ns.GetAuctionPrice(itemID)
  if type(itemID) ~= "number" or itemID <= 0 then return nil end

  -- 1. Goldwright (public GoldwrightAPI v1+ or internal Goldwright.ItemData)
  if type(GoldwrightAPI) == "table" and type(GoldwrightAPI.GetPrice) == "function" then
    local p = PositiveNumber(Read(GoldwrightAPI.GetPrice, itemID, "market"))
      or PositiveNumber(Read(GoldwrightAPI.GetPrice, itemID, "min"))
      or PositiveNumber(Read(GoldwrightAPI.GetPrice, itemID, "normal"))
    if p then return p, "Goldwright" end
  end
  if type(Goldwright) == "table" and type(Goldwright.ItemData) == "function" then
    local ready = true
    if type(Goldwright.LoadPack) == "function" and Goldwright.pack == nil then
      local scans = type(Goldwright.HouseScans) == "function" and Read(Goldwright.HouseScans) or nil
      ready = type(scans) == "table" and next(scans) ~= nil
    end
    local data = ready and Read(Goldwright.ItemData, itemID) or nil
    if type(data) == "table" then
      local house = type(Goldwright.House) == "function" and Read(Goldwright.House) or Goldwright.house
      local side = (type(house) == "table" and type(house.side) == "string" and house.side)
        or (type(UnitFactionGroup) == "function" and (Read(UnitFactionGroup, "player") == "Horde" and "H" or "A"))
        or "A"
      local row = data[side] or data.A or data.H or data.N
      if type(row) == "table" then
        local p = PositiveNumber(row.mv)
          or PositiveNumber(row.min)
          or PositiveNumber(row.avg7)
          or PositiveNumber(row.avg30)
        if p then return p, "Goldwright" end
      end
    end
  end

  -- 2. AuctionMaster API
  if type(AuctionMaster) == "table" and type(AuctionMaster.API) == "table" then
    local api = AuctionMaster.API
    if type(api.GetMarketPrice) == "function" then
      local p = PositiveNumber(Read(api.GetMarketPrice, itemID))
      if p then return p, "AuctionMaster" end
    end
    if type(api.GetLowestPrice) == "function" then
      local p = PositiveNumber(Read(api.GetLowestPrice, itemID))
      if p then return p, "AuctionMaster" end
    end
  end

  -- 3. Auctionator v1 API
  if type(Auctionator) == "table" and type(Auctionator.API) == "table"
      and type(Auctionator.API.v1) == "table"
      and type(Auctionator.API.v1.GetAuctionPriceByItemID) == "function" then
    local p = PositiveNumber(Read(Auctionator.API.v1.GetAuctionPriceByItemID, "NodeIcons", itemID))
    if p then return p, "Auctionator" end
  end

  -- 2. TradeSkillMaster (TSM)
  if type(TSM_API) == "table" and type(TSM_API.GetCustomPriceValue) == "function" then
    local itemStr = "i:" .. tostring(itemID)
    for _, src in ipairs({ "DBMarket", "DBMinBuyout", "DBRecent" }) do
      local p = PositiveNumber(Read(TSM_API.GetCustomPriceValue, src, itemStr))
      if p then return p, "TSM" end
    end
  end

  -- 3. RECrystallize
  if type(RECrystallize_PriceCheckItemID) == "function" then
    local p = PositiveNumber(Read(RECrystallize_PriceCheckItemID, itemID))
    if p then return p, "RECrystallize" end
  end

  -- 4. Oribos Exchange / Undermine Exchange
  if type(OEMarketInfo) == "function" then
    local info = Read(OEMarketInfo, itemID)
    if type(info) == "table" then
      local p = PositiveNumber(info.market) or PositiveNumber(info.region)
      if p then return p, "OribosExchange" end
    end
  end

  -- 5. Auctioneer (AucAdvanced)
  if type(AucAdvanced) == "table" and type(AucAdvanced.API) == "table"
      and type(AucAdvanced.API.GetMarketValue) == "function" then
    local getLink = (type(C_Item) == "table" and C_Item.GetItemInfo) or GetItemInfo
    local link = type(getLink) == "function" and select(2, pcall(getLink, itemID)) or nil
    if type(link) == "string" and not Secret(link) then
      local p = PositiveNumber(Read(AucAdvanced.API.GetMarketValue, link))
      if p then return p, "Auctioneer" end
    end
  end

  -- 6. Standard GetAuctionBuyout shim (AuctionLite, BootyBayGazette, etc.)
  if type(GetAuctionBuyout) == "function" then
    local p = PositiveNumber(Read(GetAuctionBuyout, itemID))
    if p then return p, "GetAuctionBuyout" end
  end

  return nil, nil
end

function ns.DetectAuctionProviders()
  local list = {}
  if (type(GoldwrightAPI) == "table" and type(GoldwrightAPI.GetPrice) == "function")
      or (type(Goldwright) == "table" and type(Goldwright.ItemData) == "function") then
    list[#list + 1] = "Goldwright"
  end
  if type(AuctionMaster) == "table" and type(AuctionMaster.API) == "table" then list[#list + 1] = "AuctionMaster" end
  if type(Auctionator) == "table" and type(Auctionator.API) == "table" and type(Auctionator.API.v1) == "table" then
    list[#list + 1] = "Auctionator"
  end
  if type(TSM_API) == "table" and type(TSM_API.GetCustomPriceValue) == "function" then list[#list + 1] = "TSM" end
  if type(RECrystallize_PriceCheckItemID) == "function" then list[#list + 1] = "RECrystallize" end
  if type(OEMarketInfo) == "function" then list[#list + 1] = "OribosExchange" end
  if type(AucAdvanced) == "table" and type(AucAdvanced.API) == "table" then list[#list + 1] = "Auctioneer" end
  if type(GetAuctionBuyout) == "function" then list[#list + 1] = "GetAuctionBuyout" end
  return list
end

function ns.HasAuctionProvider()
  return #ns.DetectAuctionProviders() > 0
end

------------------------------------------------------------------------
-- Player profession skill rank reader (Forever, Classic, TBC..Retail)
------------------------------------------------------------------------

local SKILL_LINE_ID = {
  herb        = 182, -- Herbalism
  ore         = 186, -- Mining
  skin        = 393, -- Skinning
  fish        = 356, -- Fishing
  bobber      = 356, -- Fishing
  lockpicking = 633, -- Lockpicking
}

local SKILL_LABEL = {
  herb        = "Herbalism",
  ore         = "Mining",
  skin        = "Skinning",
  fish        = "Fishing",
  bobber      = "Fishing",
  lockpicking = "Lockpicking",
}

local SKILL_FALLBACK_SPELL = {
  herb        = 2366,
  ore         = 2575,
  skin        = 8613,
  fish        = 7620,
  bobber      = 7620,
  lockpicking = 1804,
}

local function LocalizedSkillName(kind)
  local spellID = SKILL_FALLBACK_SPELL[kind]
  if not spellID then return SKILL_LABEL[kind] end
  local name = (type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" and Read(C_Spell.GetSpellName, spellID))
    or (type(GetSpellInfo) == "function" and Read(GetSpellInfo, spellID))
  if type(name) == "string" and name ~= "" then return name end
  return SKILL_LABEL[kind]
end
ns.GetSkillLabel = LocalizedSkillName

-- Returns player's effective skill rank (base + profession/pole/lure modifier), or nil if unknown.
function ns.GetPlayerSkillRank(kind)
  local targetID = SKILL_LINE_ID[kind]
  if not targetID then return nil end

  -- 1. WoW: Forever / modern Classic C_SkillInfo (works even when headers are collapsed)
  if type(C_SkillInfo) == "table" then
    if type(C_SkillInfo.GetSkillLineInfoByID) == "function" then
      local info = Read(C_SkillInfo.GetSkillLineInfoByID, targetID)
      if type(info) == "table" and type(info.rank) == "number" then
        return info.rank + (tonumber(info.modifier) or 0)
      end
    end
    if type(C_SkillInfo.GetNumSkillLines) == "function" and type(C_SkillInfo.GetSkillLineInfo) == "function" then
      local wantName = LocalizedSkillName(kind)
      local wantLower = wantName and wantName:lower() or nil
      local englishLower = SKILL_LABEL[kind] and SKILL_LABEL[kind]:lower() or nil
      local count = Read(C_SkillInfo.GetNumSkillLines) or 0
      for i = 1, count do
        local info = Read(C_SkillInfo.GetSkillLineInfo, i)
        if type(info) == "table" and not info.isHeader then
          local idMatch = info.skillLineID == targetID
          local nm = type(info.name) == "string" and not Secret(info.name) and info.name:lower() or nil
          if idMatch or (nm and (nm == wantLower or nm == englishLower)) then
            return (tonumber(info.rank) or 0) + (tonumber(info.modifier) or 0)
          end
        end
      end
    end
  end

  -- 2. Retail / Cataclysm / MoP GetProfessions + GetProfessionInfo
  if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
    local ok, p1, p2, arch, fish, cook = pcall(GetProfessions)
    if ok then
      for _, idx in ipairs({ p1, p2, fish, arch, cook }) do
        if type(idx) == "number" then
          local okI, _, _, skillLevel, _, _, _, skillLine, skillMod = pcall(GetProfessionInfo, idx)
          if okI and not Secret(skillLine) and skillLine == targetID and type(skillLevel) == "number" then
            return skillLevel + (tonumber(skillMod) or 0)
          end
        end
      end
    end
  end

  -- 3. Classic Era / TBC / Wrath global GetNumSkillLines + GetSkillLineInfo
  if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
    local wantName = LocalizedSkillName(kind)
    local wantLower = wantName and wantName:lower() or nil
    local englishLower = SKILL_LABEL[kind] and SKILL_LABEL[kind]:lower() or nil
    local count = Read(GetNumSkillLines) or 0
    for i = 1, count do
      local ok, name, isHeader, _, rank, _, modifier = pcall(GetSkillLineInfo, i)
      if ok and not isHeader and type(name) == "string" and not Secret(name) then
        local nm = name:lower()
        if nm == wantLower or nm == englishLower then
          return (tonumber(rank) or 0) + (tonumber(modifier) or 0)
        end
      end
    end
  end

  return nil
end

------------------------------------------------------------------------
-- Node database: GameObject IDs & names -> { kind, item, levels = { min, yellow, green, grey } }
------------------------------------------------------------------------

local NODE_BY_ID = {}
local NODE_BY_NAME = {}

local function NormalizeName(name)
  if type(name) ~= "string" then return nil end
  local s = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
  s = s:gsub("^ooze[%s%-]+covered%s+", "")
  s = s:gsub("^rich%s+", "rich ")
  s = s:gsub("^small%s+", "small ")
  s = s:gsub("%s+", " ")
  return s
end

local function AddNode(kind, names, ids, itemID, levels, alwaysLocked)
  local entry = {
    kind = kind,
    item = itemID,
    levels = levels,
    minSkill = levels and levels[1] or nil,
    alwaysLocked = alwaysLocked and true or false,
  }
  if type(ids) == "table" then
    for _, id in ipairs(ids) do
      NODE_BY_ID[id] = entry
    end
  end
  if type(names) == "string" then
    NODE_BY_NAME[NormalizeName(names)] = entry
  elseif type(names) == "table" then
    for _, n in ipairs(names) do
      NODE_BY_NAME[NormalizeName(n)] = entry
    end
  end
end

-- Classic & WoW: Forever Herbs
AddNode("herb", { "Peacebloom", "Wilted Peacebloom" }, { 1618, 3724, 656160 }, 2447, { 1, 25, 50, 100 })
AddNode("herb", { "Silverleaf", "Stunted Silverleaf" }, { 1617, 3725, 656161 }, 765, { 1, 25, 50, 100 })
AddNode("herb", "Earthroot", { 1619, 3726 }, 2449, { 15, 40, 65, 115 })
AddNode("herb", "Mageroyal", { 1620, 3727 }, 785, { 50, 75, 100, 150 })
AddNode("herb", "Briarthorn", { 1621, 3729 }, 2450, { 70, 95, 120, 170 })
AddNode("herb", "Stranglekelp", { 2045 }, 3820, { 85, 110, 135, 185 })
AddNode("herb", "Bruiseweed", { 1622, 3730 }, 2453, { 100, 125, 150, 200 })
AddNode("herb", "Wild Steelbloom", { 1623 }, 3355, { 115, 140, 165, 215 })
AddNode("herb", "Grave Moss", { 1628 }, 3369, { 120, 145, 170, 220 })
AddNode("herb", "Kingsblood", { 1624 }, 3356, { 125, 150, 175, 225 })
AddNode("herb", "Liferoot", { 2041 }, 3357, { 150, 175, 200, 250 })
AddNode("herb", "Fadeleaf", { 2042 }, 3818, { 160, 185, 210, 260 })
AddNode("herb", "Goldthorn", { 2046 }, 3821, { 170, 195, 220, 270 })
AddNode("herb", "Khadgar's Whisker", { 2043 }, 3358, { 185, 210, 235, 285 })
AddNode("herb", "Wintersbite", { 2044 }, 3819, { 195, 220, 245, 295 })
AddNode("herb", "Firebloom", { 2866 }, 4625, { 205, 230, 255, 305 })
AddNode("herb", "Purple Lotus", { 142140, 180165 }, 8831, { 210, 235, 260, 310 })
AddNode("herb", "Arthas' Tears", { 142141, 176642 }, 8836, { 220, 245, 270, 320 })
AddNode("herb", "Sungrass", { 142142, 176636, 180164 }, 8838, { 230, 255, 280, 330 })
AddNode("herb", "Blindweed", { 142143, 183046 }, 8839, { 235, 260, 285, 335 })
AddNode("herb", "Ghost Mushroom", { 142144 }, 8845, { 245, 270, 295, 345 })
AddNode("herb", "Gromsblood", { 142145, 176637 }, 8846, { 250, 275, 300, 350 })
AddNode("herb", "Golden Sansam", { 176583, 176638, 180167 }, 13464, { 260, 285, 310, 360 })
AddNode("herb", "Dreamfoil", { 176584, 176639, 180168 }, 13463, { 270, 295, 320, 370 })
AddNode("herb", "Mountain Silversage", { 176586, 176640, 180166 }, 13465, { 280, 305, 330, 380 })
AddNode("herb", { "Plaguebloom", "Sorrowmoss" }, { 176587, 176641 }, 13466, { 285, 310, 335, 385 })
AddNode("herb", "Icecap", { 176588 }, 13467, { 290, 315, 340, 390 })
AddNode("herb", "Black Lotus", { 176589 }, 13468, { 300, 325, 350, 400 })
AddNode("herb", "Bloodthistle", { 181166 }, 22710, { 1, 25, 50, 100 })
-- WoW: Forever herbs
AddNode("herb", "Nightmare Moss", { 439557 }, nil, { 125 })
AddNode("herb", "Dreamroot", { 439627 }, nil, { 205 })
AddNode("herb", "Moonroot", { 439810 }, nil, { 250 })
AddNode("herb", "Star Lotus", { 439762 }, nil, { 250 })
AddNode("herb", "Hyjal Silphium", { 654624 }, nil, { 1 })
AddNode("herb", "Tomb Weed", { 694732 }, nil, { 1 })
AddNode("herb", "Demonsage", { 566786 }, 248821, { 300 })

-- TBC Herbs
AddNode("herb", "Felweed", { 181270 }, 22785, { 300, 325, 350, 400 })
AddNode("herb", "Dreaming Glory", { 181271 }, 22786, { 315, 340, 365, 415 })
AddNode("herb", "Ragveil", { 181275 }, 22787, { 325, 350, 375, 425 })
AddNode("herb", "Terocone", { 181277 }, 22789, { 325, 350, 375, 425 })
AddNode("herb", "Flame Cap", { 181276 }, 22788, { 335, 360, 385, 435 })
AddNode("herb", "Ancient Lichen", { 181278 }, 22790, { 340, 365, 390, 440 })
AddNode("herb", "Netherbloom", { 181279 }, 22791, { 350, 375, 400, 450 })
AddNode("herb", "Nightmare Vine", { 181280 }, 22792, { 365, 390, 415, 465 })
AddNode("herb", "Mana Thistle", { 181281 }, 22793, { 375, 400, 425, 475 })

-- Wrath Herbs
AddNode("herb", "Goldclover", { 189973 }, 36901, { 350, 375, 400, 450 })
AddNode("herb", "Firethorn", { 191303 }, 39970, { 360, 385, 410, 460 })
AddNode("herb", "Tiger Lily", { 190169 }, 36904, { 375, 400, 425, 475 })
AddNode("herb", "Talandra's Rose", { 190170 }, 36907, { 385, 410, 435, 485 })
AddNode("herb", "Adder's Tongue", { 191019 }, 36903, { 400, 425, 450, 500 })
AddNode("herb", "Lichbloom", { 190171 }, 36905, { 425, 450, 475, 525 })
AddNode("herb", "Icethorn", { 190172 }, 36906, { 435, 460, 485, 535 })
AddNode("herb", "Frost Lotus", { 190176 }, 36908, { 450, 475, 500, 550 })

-- Cataclysm & MoP Herbs
AddNode("herb", "Cinderbloom", { 202747 }, 52983, { 425, 450, 475, 525 })
AddNode("herb", "Stormvine", { 202748 }, 52984, { 425, 450, 475, 525 })
AddNode("herb", "Azshara's Veil", { 202749 }, 52985, { 425, 450, 475, 525 })
AddNode("herb", "Heartblossom", { 202750 }, 52986, { 475, 500, 525, 575 })
AddNode("herb", "Twilight Jasmine", { 202751 }, 52987, { 500, 525, 550, 600 })
AddNode("herb", "Whiptail", { 202752 }, 52988, { 500, 525, 550, 600 })
AddNode("herb", "Green Tea Leaf", { 209349 }, 72234, { 500, 525, 550, 600 })
AddNode("herb", "Rain Poppy", { 209353 }, 72237, { 525, 550, 575, 625 })
AddNode("herb", "Silkweed", { 209350 }, 72235, { 545, 570, 595, 645 })
AddNode("herb", "Snow Lily", { 209351 }, 79010, { 575, 600, 625, 675 })
AddNode("herb", "Fool's Cap", { 209354 }, 79011, { 600, 625, 650, 700 })
AddNode("herb", "Golden Lotus", { 209358 }, 72238, { 550, 575, 600, 650 })

-- Classic & WoW: Forever Ores
AddNode("ore", { "Copper Vein", "Weak Copper Vein", "Poor Copper Vein" },
  { 1731, 2055, 3763, 103713, 103714, 562111 }, 2770, { 1, 25, 50, 100 })
AddNode("ore", "Tin Vein", { 1732, 3764, 2054, 103711, 103709 }, 2771, { 65, 90, 115, 165 })
AddNode("ore", "Silver Vein", { 1733, 105569, 73940 }, 2775, { 75, 100, 125, 175 })
AddNode("ore", "Iron Deposit", { 1735, 103710, 103712, 73939 }, 2772, { 125, 150, 175, 225 })
AddNode("ore", "Gold Vein", { 1734, 150080, 181109, 73941 }, 2776, { 155, 180, 205, 255 })
AddNode("ore", "Mithril Deposit", { 2040, 150079, 176645, 123310 }, 3858, { 175, 200, 225, 275 })
AddNode("ore", "Truesilver Deposit", { 2047, 150081, 181108, 123309 }, 7911, { 230, 255, 280, 330 })
AddNode("ore", "Dark Iron Deposit", { 165658 }, 11370, { 230, 255, 280, 330 })
AddNode("ore", { "Small Thorium Vein", "Thorium Vein" }, { 324, 150082, 176643, 123848 }, 10620, { 245, 270, 295, 345 })
AddNode("ore", "Rich Thorium Vein", { 175404, 176644, 177388 }, 10620, { 275, 290, 300, 350 })
AddNode("ore", "Hakkari Thorium Vein", { 180215 }, 10620, { 275 })
AddNode("ore", "Incendicite Mineral Vein", { 1610, 1667 }, 3340, { 65 })
AddNode("ore", "Lesser Bloodstone Deposit", { 2653 }, 4278, { 75 })
AddNode("ore", "Indurium Mineral Vein", { 19903 }, 5833, { 150 })
AddNode("ore", { "Small Obsidian Chunk", "Large Obsidian Chunk" }, { 181068, 181069 }, 22202, { 305 })
-- WoW: Forever ores
AddNode("ore", "Cold Iron Deposit", { 439558 }, 2772, { 125 })
AddNode("ore", "Fool's Gold Vein", { 439628 }, 2776, { 175 })
AddNode("ore", "Starsilver Vein", { 439778 }, 7911, { 245 })
AddNode("ore", "Greater Moonstone Formation", { 439815 }, 2775, { 245 })
AddNode("ore", "Heavy Thorium Vein", { 566779 }, 10620, { 300 })
AddNode("ore", { "Chunk of Amber", "Large Chunk of Amber" }, { 656332, 656333 }, 2770, { 1 })

-- TBC Ores
AddNode("ore", "Fel Iron Deposit", { 181555 }, 23424, { 300, 325, 350, 400 })
AddNode("ore", "Adamantite Deposit", { 181556 }, 23425, { 325, 350, 375, 425 })
AddNode("ore", "Rich Adamantite Deposit", { 181569, 181570 }, 23425, { 350, 375, 400, 450 })
AddNode("ore", "Khorium Vein", { 181557 }, 23426, { 375, 400, 425, 475 })
AddNode("ore", "Nethercite Deposit", { 185877 }, 32464, { 350, 375, 400, 450 })

-- Wrath Ores
AddNode("ore", "Cobalt Deposit", { 189978 }, 36909, { 350, 375, 400, 450 })
AddNode("ore", "Rich Cobalt Deposit", { 189979 }, 36909, { 375, 400, 425, 475 })
AddNode("ore", "Saronite Deposit", { 189980 }, 36912, { 400, 425, 450, 500 })
AddNode("ore", "Rich Saronite Deposit", { 189981 }, 36912, { 425, 450, 475, 525 })
AddNode("ore", "Titanium Vein", { 191133 }, 36910, { 450, 475, 500, 550 })

-- Cataclysm & MoP Ores
AddNode("ore", "Obsidium Deposit", { 202736 }, 53038, { 425, 450, 475, 525 })
AddNode("ore", "Rich Obsidium Deposit", { 202739 }, 53038, { 450, 475, 500, 550 })
AddNode("ore", "Elementium Vein", { 202738 }, 52185, { 475, 500, 525, 575 })
AddNode("ore", "Rich Elementium Vein", { 202741 }, 52185, { 500, 525, 550, 600 })
AddNode("ore", { "Pyrite Deposit", "Rich Pyrite Deposit" }, { 202737, 202740 }, 52183, { 525, 550, 575, 625 })
AddNode("ore", "Ghost Iron Deposit", { 209311 }, 72092, { 500, 525, 550, 600 })
AddNode("ore", "Rich Ghost Iron Deposit", { 209328 }, 72092, { 550, 575, 600, 650 })
AddNode("ore", "Kyparite Deposit", { 209312 }, 72093, { 550, 575, 600, 650 })
AddNode("ore", "Rich Kyparite Deposit", { 209329 }, 72093, { 575, 600, 625, 675 })
AddNode("ore", { "Trillium Vein", "Rich Trillium Vein" }, { 209313, 209330 }, 72094, { 600, 625, 650, 700 })

-- Notable Fishing Pools (itemID for Auction Value)
AddNode("fish", "Oily Blackmouth School", { 180750, 180900, 180682, 180664, 180582 }, 6358, nil)
AddNode("fish", "Firefin Snapper School", { 180683, 180752, 180902, 180657 }, 6359, nil)
AddNode("fish", "Stonescale Eel Swarm", { 180712 }, 13422, nil)
AddNode("fish", "Sagefish School", { 180656, 180663 }, 21071, nil)
AddNode("fish", "Greater Sagefish School", { 180684 }, 21153, nil)
AddNode("fish", "School of Deviate Fish", { 180658 }, 6522, nil)

-- Locked chests & Rogue lockpicking footlockers
-- alwaysLocked = true for footlockers/practice boxes; false for world chests that may spawn unlocked
AddNode("treasure", "Practice Lockbox", { 178244, 178245, 178246 }, nil, { 1, 50, 75, 100 }, true)
AddNode("treasure", "Buccaneer's Strongbox", { 123330, 123331, 123332, 123333 }, nil, { 1, 50, 75, 100 }, true)
AddNode("treasure", "Alliance Strongbox", { 3714, 105570 }, nil, { 1, 50, 75, 100 }, true)
AddNode("treasure", "Battered Footlocker", { 179486, 179488, 179490 }, nil, { 70, 110, 135, 170 }, true)
AddNode("treasure", "Waterlogged Footlocker", { 179487, 179489, 179491 }, nil, { 70, 110, 135, 170 }, true)
AddNode("treasure", "Dented Footlocker", { 179492, 179494, 179496 }, nil, { 110, 150, 175, 210 }, true)
AddNode("treasure", "Mossy Footlocker", { 179493, 179497 }, nil, { 175, 215, 240, 275 }, true)
AddNode("treasure", "Scarlet Footlocker", { 179498 }, nil, { 175, 215, 240, 275 }, true)
AddNode("treasure", "Wicker Chest", { 184740 }, nil, { 300, 325, 350, 375 }, true)
AddNode("treasure", "Dented Footlocker (Outland)", { 184793 }, nil, { 300, 325, 350, 375 }, true)
AddNode("treasure", { "Battered Chest", "Large Battered Chest" }, { 2843, 2849, 75293, 106318, 106319 }, nil, { 25, 65, 90, 125 }, false)
AddNode("treasure", { "Solid Chest", "Large Solid Chest" },
  { 2850, 2852, 2855, 2857, 4149, 74448, 75298, 75299, 75300, 153451, 153453, 153454, 153461, 153462, 153463, 153464 },
  nil, { 100, 140, 165, 200 }, false)
AddNode("treasure", "Large Iron Bound Chest", { 74447, 75295, 75296, 75297, 153465 }, nil, { 175, 215, 240, 275 }, false)
AddNode("treasure", "Large Mithril Bound Chest", { 131978, 153468, 153469 }, nil, { 225, 265, 290, 325 }, false)
AddNode("treasure", "Dented Chest", { 626718, 626752 }, nil, { 100 }, false)
AddNode("treasure", "Fel Iron Chest", { 181798, 181800, 181802, 181804 }, nil, { 300, 325, 350, 375 }, false)
AddNode("treasure", "Adamantite Bound Chest", { 181806 }, nil, { 325, 350, 375, 400 }, false)

------------------------------------------------------------------------
-- Zone-based Fishing required skill (UiMapID + localized/English fallback)
-- { min, noMiss } where min = minimum skill to catch, noMiss = 0% get-away
------------------------------------------------------------------------

local FISHING_BY_MAP = {
  -- Starter zones & capital cities (1 / 75)
  [1411] = { 1, 75 },   -- Durotar
  [1412] = { 1, 75 },   -- Mulgore
  [1420] = { 1, 75 },   -- Tirisfal Glades
  [1426] = { 1, 75 },   -- Dun Morogh
  [1429] = { 1, 75 },   -- Elwynn Forest
  [1438] = { 1, 75 },   -- Teldrassil
  [1453] = { 1, 75 },   -- Stormwind City
  [1454] = { 1, 75 },   -- Orgrimmar
  [1455] = { 1, 75 },   -- Ironforge
  [1456] = { 1, 75 },   -- Thunder Bluff
  [1457] = { 1, 75 },   -- Darnassus
  [1458] = { 1, 75 },   -- Undercity
  [1941] = { 1, 75 },   -- Eversong Woods
  [1943] = { 1, 75 },   -- Azuremyst Isle
  [1947] = { 1, 75 },   -- The Exodar
  [1954] = { 1, 75 },   -- Silvermoon City
  -- Retail map IDs for starter zones & cities
  [1]    = { 1, 75 },   -- Durotar
  [7]    = { 1, 75 },   -- Mulgore
  [18]   = { 1, 75 },   -- Tirisfal Glades
  [27]   = { 1, 75 },   -- Dun Morogh
  [37]   = { 1, 75 },   -- Elwynn Forest
  [57]   = { 1, 75 },   -- Teldrassil
  [84]   = { 1, 75 },   -- Stormwind City
  [85]   = { 1, 75 },   -- Orgrimmar
  [87]   = { 1, 75 },   -- Ironforge
  [88]   = { 1, 75 },   -- Thunder Bluff
  [89]   = { 1, 75 },   -- Darnassus
  [90]   = { 1, 75 },   -- Undercity

  -- Level 10-25 zones (55 / 150)
  [1413] = { 55, 150 }, -- The Barrens
  [1421] = { 55, 150 }, -- Silverpine Forest
  [1424] = { 55, 150 }, -- Hillsbrad Foothills
  [1431] = { 55, 150 }, -- Duskwood
  [1432] = { 55, 150 }, -- Loch Modan
  [1433] = { 55, 150 }, -- Redridge Mountains
  [1436] = { 55, 150 }, -- Westfall
  [1437] = { 55, 150 }, -- Wetlands
  [1439] = { 55, 150 }, -- Darkshore
  [1440] = { 55, 150 }, -- Ashenvale
  [1442] = { 55, 150 }, -- Stonetalon Mountains
  [1942] = { 55, 150 }, -- Ghostlands
  [1950] = { 55, 150 }, -- Bloodmyst Isle
  -- Retail equivalents
  [10]   = { 55, 150 }, -- Northern Barrens
  [21]   = { 55, 150 }, -- Silverpine Forest
  [25]   = { 55, 150 }, -- Hillsbrad Foothills
  [47]   = { 55, 150 }, -- Duskwood
  [48]   = { 55, 150 }, -- Loch Modan
  [49]   = { 55, 150 }, -- Redridge Mountains
  [52]   = { 55, 150 }, -- Westfall
  [56]   = { 55, 150 }, -- Wetlands
  [62]   = { 55, 150 }, -- Darkshore
  [63]   = { 55, 150 }, -- Ashenvale
  [65]   = { 55, 150 }, -- Stonetalon Mountains

  -- Level 25-40 zones (130 / 225)
  [1416] = { 130, 225 }, -- Alterac Mountains
  [1417] = { 130, 225 }, -- Arathi Highlands
  [1418] = { 130, 225 }, -- Badlands
  [1434] = { 130, 225 }, -- Stranglethorn Vale
  [1435] = { 130, 225 }, -- Swamp of Sorrows
  [1441] = { 130, 225 }, -- Thousand Needles
  [1443] = { 130, 225 }, -- Desolace
  [1445] = { 130, 225 }, -- Dustwallow Marsh
  -- Retail equivalents
  [14]   = { 130, 225 }, -- Arathi Highlands
  [15]   = { 130, 225 }, -- Badlands
  [50]   = { 130, 225 }, -- Northern Stranglethorn
  [210]  = { 130, 225 }, -- The Cape of Stranglethorn
  [51]   = { 130, 225 }, -- Swamp of Sorrows
  [64]   = { 130, 225 }, -- Thousand Needles
  [66]   = { 130, 225 }, -- Desolace
  [70]   = { 130, 225 }, -- Dustwallow Marsh

  -- Level 40-55 zones (205 / 300)
  [1419] = { 205, 300 }, -- Blasted Lands
  [1422] = { 205, 300 }, -- Western Plaguelands
  [1425] = { 205, 300 }, -- The Hinterlands
  [1427] = { 205, 300 }, -- Searing Gorge
  [1428] = { 205, 300 }, -- Burning Steppes
  [1444] = { 205, 300 }, -- Feralas
  [1446] = { 205, 300 }, -- Tanaris
  [1447] = { 205, 300 }, -- Azshara
  [1448] = { 205, 300 }, -- Felwood
  [1449] = { 205, 300 }, -- Un'Goro Crater
  [1450] = { 205, 300 }, -- Moonglade
  -- Retail equivalents
  [17]   = { 205, 300 }, -- Blasted Lands
  [22]   = { 205, 300 }, -- Western Plaguelands
  [26]   = { 205, 300 }, -- The Hinterlands
  [32]   = { 205, 300 }, -- Searing Gorge
  [36]   = { 205, 300 }, -- Burning Steppes
  [69]   = { 205, 300 }, -- Feralas
  [71]   = { 205, 300 }, -- Tanaris
  [76]   = { 205, 300 }, -- Azshara
  [77]   = { 205, 300 }, -- Felwood
  [78]   = { 205, 300 }, -- Un'Goro Crater
  [80]   = { 205, 300 }, -- Moonglade

  -- Level 55-60 Classic end-game (330 / 425)
  [1423] = { 330, 425 }, -- Eastern Plaguelands
  [1430] = { 330, 425 }, -- Deadwind Pass
  [1451] = { 330, 425 }, -- Silithus
  [1452] = { 330, 425 }, -- Winterspring
  -- Retail equivalents
  [23]   = { 330, 425 }, -- Eastern Plaguelands
  [42]   = { 330, 425 }, -- Deadwind Pass
  [81]   = { 330, 425 }, -- Silithus
  [83]   = { 330, 425 }, -- Winterspring

  -- Outland (TBC)
  [1944] = { 280, 375 }, -- Hellfire Peninsula
  [1946] = { 305, 400 }, -- Zangarmarsh
  [1948] = { 280, 375 }, -- Shadowmoon Valley
  [1949] = { 355, 450 }, -- Blade's Edge Mountains
  [1951] = { 380, 475 }, -- Nagrand
  [1952] = { 355, 450 }, -- Terokkar Forest
  [1953] = { 380, 475 }, -- Netherstorm
  [1955] = { 280, 375 }, -- Shattrath City
  [1957] = { 355, 450 }, -- Isle of Quel'Danas
  [100]  = { 280, 375 }, -- Hellfire Peninsula (Retail)
  [102]  = { 305, 400 }, -- Zangarmarsh (Retail)
  [104]  = { 280, 375 }, -- Shadowmoon Valley (Retail)
  [105]  = { 355, 450 }, -- Blade's Edge Mountains (Retail)
  [107]  = { 380, 475 }, -- Nagrand (Retail)
  [108]  = { 355, 450 }, -- Terokkar Forest (Retail)
  [109]  = { 380, 475 }, -- Netherstorm (Retail)
  [111]  = { 280, 375 }, -- Shattrath City (Retail)
  [122]  = { 355, 450 }, -- Isle of Quel'Danas (Retail)

  -- Northrend (Wrath)
  [114]  = { 380, 475 }, -- Borean Tundra
  [115]  = { 380, 475 }, -- Dragonblight
  [116]  = { 380, 475 }, -- Grizzly Hills
  [117]  = { 380, 475 }, -- Howling Fjord
  [118]  = { 455, 550 }, -- Icecrown
  [119]  = { 430, 525 }, -- Sholazar Basin
  [120]  = { 455, 550 }, -- The Storm Peaks
  [121]  = { 380, 475 }, -- Zul'Drak
  [123]  = { 430, 525 }, -- Wintergrasp
  [125]  = { 430, 525 }, -- Dalaran
  [127]  = { 405, 500 }, -- Crystalsong Forest

  -- Cataclysm
  [198]  = { 425, 520 }, -- Mount Hyjal
  [201]  = { 425, 520 }, -- Kelp'thar Forest
  [203]  = { 425, 520 }, -- Vashj'ir
  [204]  = { 425, 520 }, -- Abyssal Depths
  [205]  = { 425, 520 }, -- Shimmering Expanse
  [207]  = { 450, 545 }, -- Deepholm
  [241]  = { 500, 595 }, -- Twilight Highlands
  [244]  = { 500, 595 }, -- Tol Barad
  [245]  = { 500, 595 }, -- Tol Barad Peninsula
  [249]  = { 475, 570 }, -- Uldum

  -- Mists of Pandaria
  [371]  = { 500, 595 }, -- The Jade Forest
  [376]  = { 525, 620 }, -- Valley of the Four Winds
  [379]  = { 550, 645 }, -- Kun-Lai Summit
  [388]  = { 575, 670 }, -- Townlong Steppes
  [390]  = { 600, 695 }, -- Vale of Eternal Blossoms
  [418]  = { 525, 620 }, -- Krasarang Wilds
  [422]  = { 600, 695 }, -- Dread Wastes
  [554]  = { 525, 620 }, -- Timeless Isle
}
ns.FISHING_BY_MAP = FISHING_BY_MAP

-- Subzones whose fishing requirement overrides their parent zone (English names)
local FISHING_BY_SUBZONE = {
  ["bay of storms"]      = { 330, 425 }, -- Azshara coast
  ["jaguero isle"]       = { 205, 300 }, -- Stranglethorn south
  ["lake jademir"]       = { 330, 425 }, -- Feralas
  ["skettis"]            = { 405, 500 }, -- Terokkar highlands
  ["blackwind lake"]     = { 405, 500 }, -- Terokkar highlands
  ["lake ere'noru"]      = { 405, 500 }, -- Terokkar highlands
  ["lake jorune"]        = { 405, 500 }, -- Terokkar highlands
}

local FISHING_BY_ZONE_NAME = {
  ["elwynn forest"] = { 1, 75 }, ["dun morogh"] = { 1, 75 }, ["teldrassil"] = { 1, 75 },
  ["durotar"] = { 1, 75 }, ["mulgore"] = { 1, 75 }, ["tirisfal glades"] = { 1, 75 },
  ["stormwind city"] = { 1, 75 }, ["orgrimmar"] = { 1, 75 }, ["ironforge"] = { 1, 75 },
  ["thunder bluff"] = { 1, 75 }, ["darnassus"] = { 1, 75 }, ["undercity"] = { 1, 75 },
  ["westfall"] = { 55, 150 }, ["loch modan"] = { 55, 150 }, ["darkshore"] = { 55, 150 },
  ["the barrens"] = { 55, 150 }, ["silverpine forest"] = { 55, 150 }, ["redridge mountains"] = { 55, 150 },
  ["duskwood"] = { 55, 150 }, ["wetlands"] = { 55, 150 }, ["ashenvale"] = { 55, 150 },
  ["hillsbrad foothills"] = { 55, 150 }, ["stonetalon mountains"] = { 55, 150 },
  ["stranglethorn vale"] = { 130, 225 }, ["arathi highlands"] = { 130, 225 },
  ["desolace"] = { 130, 225 }, ["dustwallow marsh"] = { 130, 225 }, ["swamp of sorrows"] = { 130, 225 },
  ["thousand needles"] = { 130, 225 }, ["alterac mountains"] = { 130, 225 }, ["badlands"] = { 130, 225 },
  ["tanaris"] = { 205, 300 }, ["feralas"] = { 205, 300 }, ["the hinterlands"] = { 205, 300 },
  ["azshara"] = { 205, 300 }, ["felwood"] = { 205, 300 }, ["un'goro crater"] = { 205, 300 },
  ["western plaguelands"] = { 205, 300 }, ["blasted lands"] = { 205, 300 },
  ["burning steppes"] = { 205, 300 }, ["searing gorge"] = { 205, 300 }, ["moonglade"] = { 205, 300 },
  ["eastern plaguelands"] = { 330, 425 }, ["winterspring"] = { 330, 425 },
  ["silithus"] = { 330, 425 }, ["deadwind pass"] = { 330, 425 },
}

function ns.GetZoneFishingRequirement()
  local sub = type(GetSubZoneText) == "function" and Read(GetSubZoneText) or nil
  if type(sub) == "string" and sub ~= "" then
    local subEntry = FISHING_BY_SUBZONE[sub:lower()]
    if subEntry then return subEntry[1], subEntry[2], sub end
  end

  local zoneName = (type(GetRealZoneText) == "function" and Read(GetRealZoneText))
    or (type(GetZoneText) == "function" and Read(GetZoneText))
    or nil

  if type(C_Map) == "table" and type(C_Map.GetBestMapForUnit) == "function" then
    local mapID = Read(C_Map.GetBestMapForUnit, "player")
    if type(mapID) == "number" then
      local mapEntry = FISHING_BY_MAP[mapID]
      if mapEntry then
        local info = type(C_Map.GetMapInfo) == "function" and Read(C_Map.GetMapInfo, mapID) or nil
        local label = (type(info) == "table" and type(info.name) == "string" and info.name) or zoneName
        return mapEntry[1], mapEntry[2], label
      end
    end
  end

  if type(zoneName) == "string" and zoneName ~= "" then
    local byName = FISHING_BY_ZONE_NAME[zoneName:lower()]
    if byName then return byName[1], byName[2], zoneName end
  end

  return nil, nil, zoneName
end

------------------------------------------------------------------------
-- Unified node metadata resolver: skill requirement, difficulty color & AH value
------------------------------------------------------------------------

local DIFF_HEX = {
  red    = "ff4040",
  orange = "ff8040",
  yellow = "ffff00",
  green  = "40bf40",
  grey   = "9d9d9d",
  gold   = "ffd100",
}

local function DifficultyHex(have, levels, noMiss)
  if type(have) ~= "number" then return DIFF_HEX.gold end
  local minSkill = levels and levels[1] or nil
  if not minSkill then return DIFF_HEX.gold end
  if have < minSkill then return DIFF_HEX.red end
  if noMiss then
    if have >= noMiss then return DIFF_HEX.green end
    if have >= minSkill + math.floor((noMiss - minSkill) * 0.5) then return DIFF_HEX.yellow end
    return DIFF_HEX.orange
  end
  if levels[4] and have >= levels[4] then return DIFF_HEX.grey end
  if levels[3] and have >= levels[3] then return DIFF_HEX.green end
  if levels[2] and have >= levels[2] then return DIFF_HEX.yellow end
  return DIFF_HEX.orange
end

-- Dynamic itemID fallback by node name (handles future Retail/Forever herbs sharing item name)
local function LookupItemIDByName(name)
  if type(name) ~= "string" or name == "" then return nil end
  local getInstant = (type(C_Item) == "table" and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if type(getInstant) == "function" then
    local id = Read(getInstant, name)
    if type(id) == "number" and id > 0 then return id end
  end
  local getInfo = (type(C_Item) == "table" and C_Item.GetItemInfo) or GetItemInfo
  if type(getInfo) == "function" then
    local ok, _, link = pcall(getInfo, name)
    if ok and type(link) == "string" and not Secret(link) then
      local id = tonumber(link:match("item:(%d+)"))
      if id and id > 0 then return id end
    end
  end
  return nil
end

function ns.LookupNodeEntry(objID, rawName)
  if type(objID) == "number" and NODE_BY_ID[objID] then
    return NODE_BY_ID[objID]
  end
  local norm = NormalizeName(rawName)
  if norm and NODE_BY_NAME[norm] then
    return NODE_BY_NAME[norm]
  end
  return nil
end

-- Reads Lockpicking requirement directly from WoW's softinteract tooltip when available
-- (handles any locked chest across all expansions and locales with exact server values).
local function ReadTooltipLockInfo()
  if type(C_TooltipInfo) ~= "table" or type(C_TooltipInfo.GetUnit) ~= "function" then
    return false, nil
  end
  local data = Read(C_TooltipInfo.GetUnit, "softinteract")
  if type(data) ~= "table" or type(data.lines) ~= "table" then
    return false, nil
  end
  local lockedWord = type(LOCKED) == "string" and LOCKED:lower() or "locked"
  local lockSkillName = LocalizedSkillName("lockpicking")
  local lockSkillLower = lockSkillName and lockSkillName:lower() or "lockpicking"
  local isLocked, reqSkill = false, nil
  for _, line in ipairs(data.lines) do
    local txt = type(line) == "table" and line.leftText or nil
    if type(txt) == "string" and not Secret(txt) then
      local low = txt:lower()
      if low == lockedWord or low:find(lockedWord, 1, true) then
        isLocked = true
      end
      if low:find(lockSkillLower, 1, true) or low:find("lockpicking", 1, true) then
        local num = tonumber(txt:match("(%d+)"))
        if num and num > 0 then
          reqSkill = num
          isLocked = true
        end
      end
    end
  end
  return isLocked, reqSkill
end

-- Reads Skinning status and optional explicit skill requirement from a unit's tooltip.
function ns.ReadTooltipSkinInfo(unit)
  unit = unit or "softinteract"
  if type(C_TooltipInfo) ~= "table" or type(C_TooltipInfo.GetUnit) ~= "function" then
    return false, nil
  end
  local data = Read(C_TooltipInfo.GetUnit, unit)
  if type(data) ~= "table" or type(data.lines) ~= "table" then
    return false, nil
  end
  local skinWord = type(UNIT_SKINNABLE_LEATHER) == "string" and UNIT_SKINNABLE_LEATHER:lower() or "skinnable"
  local skinSkillName = LocalizedSkillName("skin")
  local skinSkillLower = skinSkillName and skinSkillName:lower() or "skinning"
  local isSkinnable, reqSkill = false, nil
  for i = 2, #data.lines do
    local line = data.lines[i]
    local txt = type(line) == "table" and line.leftText or nil
    if type(txt) == "string" and not Secret(txt) then
      local low = txt:lower()
      if low == skinWord or low:find(skinWord, 1, true) then
        isSkinnable = true
      end
      if low:find(skinSkillLower, 1, true) or low:find("skinning", 1, true) then
        local num = tonumber(txt:match("(%d+)"))
        if num and num > 0 then
          reqSkill = num
          isSkinnable = true
        end
      end
    end
  end
  return isSkinnable, reqSkill
end

-- Classic / Forever / TBC / Wrath Skinning skill requirement by creature level.
local function SkinningSkillForLevel(level)
  if type(level) ~= "number" or level < 1 or level > 80 then return nil end
  if level <= 10 then return 1 end
  if level <= 20 then return (level - 10) * 10 end
  return level * 5
end
ns.SkinningSkillForLevel = SkinningSkillForLevel

-- Expected primary leather itemID from skinning a creature of the given level
-- (or required skinning skill when creature level is unknown / boss -1).
local function SkinningItemForLevel(level, reqSkill)
  if type(level) == "number" and level >= 1 then
    if level <= 6  then return 2934 end   -- Ruined Leather Scraps
    if level <= 18 then return 2318 end   -- Light Leather
    if level <= 28 then return 2319 end   -- Medium Leather
    if level <= 38 then return 4234 end   -- Heavy Leather
    if level <= 48 then return 4304 end   -- Thick Leather
    if level <= 60 then return 8170 end   -- Rugged Leather
    if level <= 70 then return 21887 end  -- Knothide Leather
    if level <= 80 then return 33568 end  -- Borean Leather
    if level <= 85 then return 52976 end  -- Savage Leather
    if level <= 90 then return 72120 end  -- Exotic Leather
    return nil
  end
  if type(reqSkill) == "number" and reqSkill >= 1 then
    if reqSkill >= 475 then return 72120 end  -- Exotic Leather
    if reqSkill >= 425 then return 52976 end  -- Savage Leather
    if reqSkill >= 355 then return 33568 end  -- Borean Leather
    if reqSkill >= 305 then return 21887 end  -- Knothide Leather
    if reqSkill >= 245 then return 8170 end   -- Rugged Leather
    if reqSkill >= 195 then return 4304 end   -- Thick Leather
    if reqSkill >= 145 then return 4234 end   -- Heavy Leather
    if reqSkill >= 90  then return 2319 end   -- Medium Leather
    return 2318                               -- Light Leather
  end
  return nil
end
ns.SkinningItemForLevel = SkinningItemForLevel

-- Returns a structured info table for a targeted node:
--   {
--     skillName = "Herbalism" | "Mining" | "Fishing" | "Lockpicking" | nil,
--     need      = number | nil,
--     noMiss    = number | nil, -- fishing 0% get-away threshold
--     have      = number | nil,
--     tooLow    = boolean,
--     locked    = boolean,      -- true for locked chests
--     colorHex  = "ff4040" | ...,
--     itemID    = number | nil,
--     price     = number | nil, -- copper from AH addon
--     priceText = string | nil, -- formatted with coin icons
--     zoneName  = string | nil, -- for fishing
--   }
function ns.GetNodeDetails(kind, objID, rawName, opts)
  opts = opts or {}
  local entry = ns.LookupNodeEntry(objID, rawName)
  local out = {
    skillName = nil,
    need = nil,
    noMiss = nil,
    have = nil,
    tooLow = false,
    locked = false,
    colorHex = DIFF_HEX.gold,
    itemID = entry and entry.item or nil,
    price = nil,
    priceText = nil,
    zoneName = nil,
  }

  if kind == "fish" or kind == "bobber" then
    local minFish, noMiss, zoneName = ns.GetZoneFishingRequirement()
    out.skillName = LocalizedSkillName("fish")
    out.need = minFish
    out.noMiss = noMiss
    out.zoneName = zoneName
    out.have = ns.GetPlayerSkillRank("fish")
    if minFish then
      out.tooLow = (type(out.have) == "number" and out.have < minFish) or false
      out.colorHex = DifficultyHex(out.have, { minFish }, noMiss)
    end
  elseif kind == "herb" or kind == "ore" then
    out.skillName = LocalizedSkillName(kind)
    out.have = ns.GetPlayerSkillRank(kind)
    if entry and entry.levels then
      out.need = entry.levels[1]
      out.tooLow = (type(out.have) == "number" and out.need and out.have < out.need) or false
      out.colorHex = DifficultyHex(out.have, entry.levels, nil)
    end
  elseif kind == "skin" then
    out.skillName = LocalizedSkillName("skin")
    out.have = ns.GetPlayerSkillRank("skin")
    local tipReq = nil
    if not opts.skipTooltip then
      local _, req = ns.ReadTooltipSkinInfo(opts.unit or "softinteract")
      tipReq = req
    end
    local need = tipReq or SkinningSkillForLevel(opts.level)
    out.itemID = SkinningItemForLevel(opts.level, need)
    if need then
      out.need = need
      local levels = { need, need + 25, need + 50, need + 100 }
      if type(out.have) == "number" then
        out.tooLow = out.have < need
        out.colorHex = DifficultyHex(out.have, levels, nil)
      elseif type(ns.IsTrained) == "function" and ns.IsTrained("skin") == false then
        out.tooLow = true
        out.colorHex = DIFF_HEX.red
      else
        out.colorHex = DifficultyHex(nil, levels, nil)
      end
    end
  elseif kind == "treasure" then
    local tipLocked, tipReq = false, nil
    if not opts.skipTooltip then
      tipLocked, tipReq = ReadTooltipLockInfo()
    end
    local isLocked = (opts.isPickLock == true) or tipLocked or (entry and entry.alwaysLocked == true) or false
    if isLocked then
      out.locked = true
      out.skillName = LocalizedSkillName("lockpicking")
      out.have = ns.GetPlayerSkillRank("lockpicking")
      local levels = entry and entry.levels or nil
      if tipReq then
        out.need = tipReq
        if not levels or levels[1] ~= tipReq then
          levels = { tipReq, tipReq + 40, tipReq + 65, tipReq + 100 }
        end
      elseif levels then
        out.need = levels[1]
      end
      if out.need then
        if type(out.have) == "number" then
          out.tooLow = out.have < out.need
          out.colorHex = DifficultyHex(out.have, levels, nil)
        else
          -- Character has no Lockpicking skill (non-Rogue)
          out.tooLow = true
          out.colorHex = DIFF_HEX.red
        end
      else
        out.tooLow = type(out.have) ~= "number"
        out.colorHex = out.tooLow and DIFF_HEX.red or DIFF_HEX.gold
      end
    end
  end

  if not out.itemID and (kind == "herb" or kind == "ore") and type(rawName) == "string" then
    out.itemID = LookupItemIDByName(rawName)
  end

  if out.itemID then
    local price = ns.GetAuctionPrice(out.itemID)
    if price then
      out.price = price
      out.priceText = ns.FormatMoney(price)
    end
  end

  return out
end

-- Formats the multiline text shown beneath the action icon based on user toggles.
function ns.BuildOverlayText(name, details, showLabel, showSkill, showValue)
  local lines = {}
  if showLabel and type(name) == "string" and name ~= "" then
    if details and details.colorHex and (details.need or details.locked) then
      lines[#lines + 1] = "|cff" .. details.colorHex .. name .. "|r"
    else
      lines[#lines + 1] = name
    end
  end
  if showSkill and details then
    if details.need and details.skillName then
      local hex = details.colorHex or DIFF_HEX.gold
      lines[#lines + 1] = "|cff" .. hex .. details.skillName .. " " .. tostring(details.need) .. "|r"
    elseif details.locked then
      local hex = details.colorHex or DIFF_HEX.red
      local lockedWord = type(LOCKED) == "string" and LOCKED or "Locked"
      lines[#lines + 1] = "|cff" .. hex .. lockedWord .. "|r"
    end
  end
  if showValue and details and details.priceText then
    lines[#lines + 1] = details.priceText
  end
  return table.concat(lines, "\n")
end
