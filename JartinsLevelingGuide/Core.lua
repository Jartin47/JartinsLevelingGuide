-- Core.lua: saved data, event bus, item reading, character snapshot export
local ADDON, ns = ...
ns.VERSION = "2.28.7"
-- Where a player can paste a /jlg export code for the guide's author: the author's form, written short enough to
-- type from the export window. The uploader posts to the same form.
ns.CONTRIBUTE_AT = "forms.gle/oQCDgwnpdmfdC45J9"
-- Where the uploader is: a small program for Windows that sends the code by itself. A program is no part of an
-- addon, so it has a repository of its own and players get it there.
ns.UPLOADER_AT = "github.com/Jartin47/JartinsLevelingGuide-Uploader"
-- The guide is free software under the GNU GPL, version 3 (LICENSE.txt and NOTICE.txt in its folder). ForeverDB's
-- licence asks for this credit, with the link, where the guide lists its credits: Options shows it (About).
ns.LICENSE = "GNU General Public License, version 3"
ns.CREDIT = "Data from ForeverDB.net (https://foreverdb.net)"
local MAX_LOG = 300

-- ---------- event bus ----------
local frame = CreateFrame("Frame")
ns.frame = frame
local listeners = {}
-- Events this client doesn't have are skipped quietly (Forever's client lacks some newer ones).
ns.missingEvents = {}
function ns.on(event, fn)
  if not listeners[event] then
    listeners[event] = {}
    if not event:find("^CE_") then
      -- ask first where the client can say, so a missing event never raises an error at all
      local valid = true
      if C_EventUtils and C_EventUtils.IsEventValid then
        local okV, v = pcall(C_EventUtils.IsEventValid, event)
        if okV and v == false then valid = false end
      end
      local ok = valid and pcall(frame.RegisterEvent, frame, event)
      if not ok then ns.missingEvents[event] = true end
    end
  end
  table.insert(listeners[event], fn)
end
-- An error in the addon: kept as the last one (cleared at each login) and in a short log that carries the
-- version and the time, so an old error is never mistaken for a new one.
function ns.fail(where, err)
  local c = ns.char
  if not c then return end
  local msg = tostring(where) .. ": " .. tostring(err)
  c.lastError = msg
  c.errors = c.errors or {}
  local log = c.errors
  local last = log[#log]
  if last and last.msg == msg and last.v == ns.VERSION then
    last.n, last.t = (last.n or 1) + 1, time()
  else
    log[#log + 1] = { msg = msg, v = ns.VERSION, t = time(), n = 1 }
    while #log > 20 do table.remove(log, 1) end
  end
end
function ns.fire(event, ...)
  local list = listeners[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then ns.fail(event, err) end
  end
end
frame:SetScript("OnEvent", function(_, event, ...) ns.fire(event, ...) end)
-- A unit event for one unit only. Registered plainly, UNIT_SPELLCAST_* and the like arrive for every unit
-- near you; this asks the client for yours alone, on a frame of its own. fn gets the event's own arguments.
function ns.onUnit(event, unit, fn)
  local valid = true
  if C_EventUtils and C_EventUtils.IsEventValid then
    local okV, v = pcall(C_EventUtils.IsEventValid, event)
    if okV and v == false then valid = false end
  end
  if not valid then ns.missingEvents[event] = true; return end
  local f = CreateFrame("Frame")
  local ok = f.RegisterUnitEvent and pcall(f.RegisterUnitEvent, f, event, unit)
  if ok then
    f:SetScript("OnEvent", function(_, ev, u, ...)
      if ev ~= event or u ~= unit then return end
      local ok2, err = pcall(fn, u, ...)
      if not ok2 then ns.fail(event, err) end
    end)
  else
    ns.on(event, function(u, ...) if u == unit then fn(u, ...) end end)
  end
end

function ns.print(msg) print("|cff4cc3ffJLG|r " .. msg) end
local function now() return time() end
ns.now = now
function ns.push(list, entry)
  list[#list + 1] = entry
  while #list > MAX_LOG do table.remove(list, 1) end
end
function ns.after(sec, fn) if C_Timer and C_Timer.After then C_Timer.After(sec, fn) else fn() end end

local getItemStats = (C_Item and C_Item.GetItemStats) or GetItemStats
local getItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
ns.getItemInfo = getItemInfo
function ns.itemId(link) return link and tonumber(link:match("item:(%d+)")) end

-- ---------- item reading (hidden tooltip) ----------
local Items = {}
ns.Items = Items
local tip = CreateFrame("GameTooltip", "JLGTip", nil, "GameTooltipTemplate")
tip:SetOwner(WorldFrame, "ANCHOR_NONE")

local function isRed(fs)
  if not fs or not fs.GetTextColor then return false end
  local r, g, b = fs:GetTextColor()
  return r and r > 0.9 and g < 0.25 and b < 0.25
end

-- returns lines (left | right), red flags
function Items.scan(setter, a, b)
  tip:ClearLines()
  tip:SetOwner(WorldFrame, "ANCHOR_NONE")
  local ok = pcall(setter, tip, a, b)
  local lines, red = {}, {}
  if not ok then return lines, red end
  for i = 2, tip:NumLines() do
    local left, right = _G["JLGTipTextLeft" .. i], _G["JLGTipTextRight" .. i]
    local l = left and left:GetText()
    local r = right and right.IsShown and right:IsShown() and right:GetText()
    if l and l ~= "" then
      lines[#lines + 1] = r and (l .. " | " .. r) or l
      if isRed(left) or (r and isRed(right)) then red[#red + 1] = lines[#lines] end
    end
  end
  return lines, red
end

local PCT = "([%d%.]+)%%"
local PATTERNS = {
  { "^%+(%d+) Strength", "str" }, { "^%+(%d+) Agility", "agi" }, { "^%+(%d+) Stamina", "sta" },
  { "^%+(%d+) Intellect", "int" }, { "^%+(%d+) Spirit", "spi" },
  { "^(%d+) Armor", "armor" },
  { "critical strike by " .. PCT, "crit" }, { "critical strike chance by " .. PCT, "crit" },
  { "chance to hit by " .. PCT, "hit" }, { "[Hh]it [Cc]hance by " .. PCT, "hit" },
  { "[Hh]aste by " .. PCT, "haste" }, { "attack and casting speed by " .. PCT, "haste" },
  { "[Ee]xpertise by " .. PCT, "exp" }, { "[Dd]odged or [Pp]arried by " .. PCT, "exp" },
  { "ranged attack power by (%d+)", "rap" }, { "%+(%d+) [Rr]anged [Aa]ttack [Pp]ower", "rap" },
  { "^Equip: %+(%d+) Attack Power", "ap" }, { "Increases attack power by (%d+)", "ap" }, { "^%+(%d+) Attack Power", "ap" },
  { "damage and healing done by magical spells and effects by up to (%d+)", "sp", "heal" },
  { "[Ii]ncreases healing done by up to (%d+)", "heal" }, { "and damage done by up to (%d+) for all magical spells", "sp" },
  { "Nature spells and effects by up to (%d+)", "nature" }, { "Fire spells and effects by up to (%d+)", "fire" },
  { "Frost spells and effects by up to (%d+)", "frost" }, { "Shadow spells and effects by up to (%d+)", "shadow" },
  { "Arcane spells and effects by up to (%d+)", "arcane" }, { "Holy spells and effects by up to (%d+)", "holy" },
  { "(%d+) [Mm]ana per 5 sec", "mp5" }, { "[Ss]pell [Pp]iercing by (%d+)", "pierce" }, { "spells pierce (%d+) [Mm]agical", "pierce" },
  { "[Dd]efense by (%d+)", "def" }, { "Increased Defense %+(%d+)", "def" },
}

-- An effect that comes and goes is no stat: a Use, a chance on hit, a buff for some seconds, a bonus against one
-- kind of enemy ("Use: Increases attack power by 260 for 20 sec", "Equip: +12 Attack Power against Undead").
local function passing(line)
  return line:find("^Use:") or line:find("^Chance on hit:") or line:find(" for [%d%.]+ sec") or line:find("%d%% chance")
    or line:find(" against ", 1, true)
end

-- Returns the stats, and what they leave out: { hit = a chance on hit, use = a Use, equip = an Equip line that
-- is none of the stats above }, nil when there is nothing like that.
function Items.parseStats(lines)
  local s, extra = {}, nil
  for _, line in ipairs(lines) do
    if not line:find("^%(%d%) Set") and not line:find("^Set:") then
      local read = false
      for _, p in ipairs(passing(line) and {} or PATTERNS) do
        local v = line:match(p[1])
        if v then
          v = tonumber(v)
          read = true
          s[p[2]] = (s[p[2]] or 0) + v
          if p[3] then s[p[3]] = (s[p[3]] or 0) + v end
        end
      end
      local kind = line:find("^Chance on hit:") and "hit" or line:find("^Use:") and "use" or (line:find("^Equip:") and not read) and "equip"
      if kind then extra = extra or {}; extra[kind] = true end
    end
  end
  return s, extra
end

function Items.parseWeapon(lines)
  local w = {}
  for _, line in ipairs(lines) do
    local lo, hi = line:match("(%d+)%s*%-%s*(%d+)%s+%a*%s*Damage")
    if lo and not w.min then w.min, w.max = tonumber(lo), tonumber(hi) end
    local sp = line:match("Speed%s+(%d+%.%d+)")
    if sp then w.speed = tonumber(sp) end
    local dps = line:match("%(([%d%.]+) damage per second%)")
    if dps then w.dps = tonumber(dps) end
  end
  if w.min and w.speed then
    w.dps = w.dps or ((w.min + w.max) / 2 / w.speed)
    return w
  end
  return nil
end

-- Full description of an item. setter/a/b: tooltip source (SetInventoryItem, SetBagItem, SetHyperlink)
-- Reading a tooltip is the dearest thing the addon does, so each link is read once and remembered: a link
-- names the item, its enchant and its random suffix, and the stats behind it don't change. What can change is
-- what you may use (a level, a weapon skill), so the memory is dropped then (Items.forget). The table handed
-- back is shared: copy it before changing it.
local described, describedN = {}, 0
local canEquip = {} -- links the client called equippable
function Items.forget() described, describedN, canEquip = {}, 0, {} end
function Items.known(link) return described[link] ~= nil end
function Items.describe(link, setter, a, b)
  if not link then return nil end
  local hit = described[link]
  if hit then return hit end
  local name, _, quality, ilvl, reqLevel, itemType, subType, _, equipLoc, _, _, _, kind = getItemInfo(link)
  local lines, red
  if setter then lines, red = Items.scan(setter, a, b) else lines, red = Items.scan(tip.SetHyperlink, link) end
  local item = { id = ns.itemId(link), link = link, name = name, quality = quality, ilvl = ilvl, reqLevel = reqLevel,
    type = itemType, subType = subType, equipLoc = equipLoc, tooltip = lines }
  item.stats, item.extra = Items.parseStats(lines) -- extra: effects the stats leave out
  item.weapon = Items.parseWeapon(lines)
  if item.weapon then
    item.weaponKind = kind -- the game's number for swords, daggers and so on
    if equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT" or equipLoc == "INVTYPE_THROWN" then
      item.stats.rwdps = item.weapon.dps
    else
      item.stats.wdps = item.weapon.dps
    end
  end
  -- usable now? red lines other than the level requirement mean the class can't use it
  item.unusable, item.needsLevel = false, nil
  for _, l in ipairs(red or {}) do
    local lvl = l:match("Requires Level (%d+)")
    if lvl then item.needsLevel = tonumber(lvl) else item.unusable = true end
  end
  if getItemStats then
    local ok, raw = pcall(getItemStats, link)
    if ok and raw then item.rawStats = {}; for k, v in pairs(raw) do item.rawStats[k] = v end end
  end
  -- keep it only when the client had the item loaded (a name and tooltip lines); otherwise ask again next time
  if name and #lines > 0 then
    if describedN >= 800 then described, describedN = {}, 0 end
    described[link] = item
    describedN = describedN + 1
  end
  return item
end

-- ---------- slots ----------
ns.SLOTS = { "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands",
  "Finger0", "Finger1", "Trinket0", "Trinket1", "Back", "MainHand", "SecondaryHand", "Ranged", "Tabard" }
ns.EQUIPLOC_SLOTS = {
  INVTYPE_HEAD = { "Head" }, INVTYPE_NECK = { "Neck" }, INVTYPE_SHOULDER = { "Shoulder" },
  INVTYPE_CHEST = { "Chest" }, INVTYPE_ROBE = { "Chest" }, INVTYPE_WAIST = { "Waist" }, INVTYPE_LEGS = { "Legs" },
  INVTYPE_FEET = { "Feet" }, INVTYPE_WRIST = { "Wrist" }, INVTYPE_HAND = { "Hands" },
  INVTYPE_FINGER = { "Finger0", "Finger1" }, INVTYPE_TRINKET = { "Trinket0", "Trinket1" }, INVTYPE_CLOAK = { "Back" },
  INVTYPE_2HWEAPON = { "MainHand" }, INVTYPE_WEAPON = { "MainHand", "SecondaryHand" }, INVTYPE_WEAPONMAINHAND = { "MainHand" },
  INVTYPE_WEAPONOFFHAND = { "SecondaryHand" }, INVTYPE_SHIELD = { "SecondaryHand" }, INVTYPE_HOLDABLE = { "SecondaryHand" },
  INVTYPE_RANGED = { "Ranged" }, INVTYPE_RANGEDRIGHT = { "Ranged" }, INVTYPE_THROWN = { "Ranged" }, INVTYPE_RELIC = { "Ranged" },
}
local slotIds = {}
function ns.slotId(slotName)
  local id = slotIds[slotName]
  if id == nil then
    id = GetInventorySlotInfo(slotName .. "Slot") or false
    slotIds[slotName] = id
  end
  return id or nil
end

-- breathe: called after each item that had to be read from its tooltip, so a background job can pause there
-- (Engine.yield). Never pass it from inside a pcall: a coroutine can't yield across one.
function ns.readEquipment(breathe)
  local gear = {}
  for _, slotName in ipairs(ns.SLOTS) do
    local id = ns.slotId(slotName)
    local link = id and GetInventoryItemLink("player", id)
    if link then
      local fresh = breathe and described[link] == nil
      gear[slotName] = Items.describe(link, tip.SetInventoryItem, "player", id)
      if fresh then breathe() end
    end
  end
  return gear
end

local function bagSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) end
  return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
local function bagLink(bag, slot)
  if C_Container and C_Container.GetContainerItemLink then return C_Container.GetContainerItemLink(bag, slot) end
  return GetContainerItemLink and GetContainerItemLink(bag, slot)
end
ns.bagSlots, ns.bagLink = bagSlots, bagLink
function ns.readBagGear(breathe)
  local out = {}
  local isEquippable = (C_Item and C_Item.IsEquippableItem) or IsEquippableItem
  for bag = 0, 4 do
    for slot = 1, bagSlots(bag) do
      local link = bagLink(bag, slot)
      if link and (canEquip[link] or (isEquippable and isEquippable(link))) then
        canEquip[link] = true
        local fresh = breathe and described[link] == nil
        local item = Items.describe(link, tip.SetBagItem, bag, slot)
        if item then
          -- a copy: the description is shared by every copy of the item, the bag and slot are this one's
          local own = {}
          for k, v in pairs(item) do own[k] = v end
          own.bag, own.slot = bag, slot
          out[#out + 1] = own
        end
        if fresh then breathe() end
      end
    end
  end
  return out
end
ns.tip = tip

-- ---------- character sheet ----------
function ns.readStats()
  local s = { level = UnitLevel("player") }
  s.xp, s.xpMax, s.rested = UnitXP("player"), UnitXPMax("player"), GetXPExhaustion()
  local names = { "str", "agi", "sta", "int", "spi" }
  for i = 1, 5 do local base, eff = UnitStat("player", i); s[names[i]] = eff; s[names[i] .. "Base"] = base end
  local base, pos, neg = UnitAttackPower("player"); s.ap = (base or 0) + (pos or 0) + (neg or 0)
  if UnitRangedAttackPower then local b2, p2, n2 = UnitRangedAttackPower("player"); s.rap = (b2 or 0) + (p2 or 0) + (n2 or 0) end
  s.mhMin, s.mhMax = UnitDamage("player"); s.mhSpeed = UnitAttackSpeed("player")
  s.meleeCrit = GetCritChance and GetCritChance() or 0
  s.rangedCrit = GetRangedCritChance and GetRangedCritChance() or nil
  s.spellCrit = GetSpellCritChance and GetSpellCritChance(4) or 0
  -- Hit: the modifiers hold what talents and effects give. What items give is a rating on this client, and the game's
  -- character window adds the two (so does GearDelta, an addon made for Forever).
  local function number(fn, arg)
    local ok, v = pcall(fn or error, arg)
    return ok and tonumber(ns.plain(v)) or nil
  end
  local flat = number(GetHitModifier) or 0
  s.hitRating = number(GetCombatRatingBonus, CR_HIT_MELEE or 6) or 0
  s.hit = flat + s.hitRating
  s.rangedHit = (number(GetRangedHitModifier) or flat) + (number(GetCombatRatingBonus, CR_HIT_RANGED or 7) or 0)
  s.spellHit = (number(GetSpellHitModifier) or flat) + (number(GetCombatRatingBonus, CR_HIT_SPELL or 8) or 0)
  s.exp = GetExpertise and select(1, GetExpertise()) or 0
  s.haste = GetHaste and GetHaste() or 0
  local best = 0
  if GetSpellBonusDamage then for school = 2, 7 do best = math.max(best, GetSpellBonusDamage(school) or 0) end end
  s.sp = best
  s.spNature = GetSpellBonusDamage and GetSpellBonusDamage(4) or 0
  s.heal = GetSpellBonusHealing and GetSpellBonusHealing() or 0
  s.dodge, s.parry = GetDodgeChance and GetDodgeChance() or nil, GetParryChance and GetParryChance() or nil
  s.armor = select(2, UnitArmor("player"))
  s.health, s.mana = UnitHealthMax("player"), UnitPowerMax("player", 0)
  s.money = GetMoney()
  return s
end

-- ---------- talents ----------
-- Two kinds of client. The classic talent API (GetTalentTabInfo / GetTalentInfo), and Forever's: its client uses
-- the modern trait system (C_Traits / C_ClassTalents), one tree per class with the three classic trees as groups
-- inside it. Both are read into one shape:
--   trees[t] = { name, points, talents = { [i] = { index, name, icon, spellID, entryID, tier, col, rank, max, prereq, nodeID } } }
-- Forever's client can hand addons "secret" values; those count as missing.
local function plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end
ns.plain = plain
-- Who or what a unit is, by the number the game has for it: an NPC's own, an object's (a poster, a chest) with a
-- minus before it. Nil for a player or a pet, and where the client keeps it to itself.
function ns.unitId(unit)
  local guid = UnitGUID and plain(UnitGUID(unit))
  if type(guid) ~= "string" then return nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
  id = tonumber(id)
  if not id or id == 0 then return nil end
  if kind == "Creature" or kind == "Vehicle" then return id end
  if kind == "GameObject" then return -id end
  return nil
end
-- The names the guide itself has for people and things: its steps, the lists of NPCs and of flight masters.
local people
function ns.knownName(name)
  if type(name) ~= "string" then return false end
  if not people then
    people = {}
    for n in pairs(ns.NpcIds or {}) do people[n] = true end
    for _, f in pairs(ns.FlightNames or {}) do people[f[1]] = true end
    for _, r in ipairs(ns.Routes or {}) do
      for _, arc in ipairs(r.arcs) do for _, st in ipairs(arc.steps) do if st.npc then people[st.npc] = true end end end
    end
  end
  return people[name] == true
end
-- Whom the guide may write down: the name and the number of an NPC or an object, never a player and never somebody's
-- pet. (A player who shares a quest stands where its giver would.) Where the client gives no number the guide has to
-- know the name; in doubt it is nobody.
function ns.somebody(unit)
  local name = plain((UnitName(unit)))
  if type(name) ~= "string" or name == "" then return nil end
  if UnitIsPlayer and plain((UnitIsPlayer(unit))) then return nil end
  local id = ns.unitId(unit)
  if id then return name, id end
  if UnitPlayerControlled and plain((UnitPlayerControlled(unit))) then return nil end
  if ns.knownName(name) then return name end
end

local function classicTrees()
  if not (GetNumTalentTabs and GetTalentTabInfo and GetNumTalents and GetTalentInfo) then return nil end
  local count = GetNumTalentTabs() or 0
  if count == 0 then return nil end
  local trees = {}
  for t = 1, count do
    local a, b, c, d, e = GetTalentTabInfo(t)
    local name, points
    if type(c) == "number" then name, points = a, c else name, points = b, e end -- 1.x: name, icon, points; newer: id, name, desc, icon, points
    local tree = { name = name, points = points or 0, talents = {} }
    for i = 1, (GetNumTalents(t) or 0) do
      local tname, icon, tier, col, rank, maxRank = GetTalentInfo(t, i)
      if tname then
        local tal = { index = i, name = tname, icon = icon, tier = tier or 1, col = col or 1, rank = rank or 0, max = maxRank or 1 }
        if GetTalentPrereqs then
          local p = { GetTalentPrereqs(t, i) }
          if p[1] and p[2] then tal.prereq = { tier = p[1], col = p[2] } end
        end
        tree.talents[i] = tal
      end
    end
    trees[t] = tree
  end
  return trees
end

-- the active trait config and its tree, or nil
local function traitConfig()
  if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo
    and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo and C_Traits.GetEntryInfo and C_Traits.GetDefinitionInfo) then return nil end
  local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
  configID = ok and plain(configID) or nil
  if not configID then return nil end
  local ok2, info = pcall(C_Traits.GetConfigInfo, configID)
  local treeID = ok2 and type(info) == "table" and type(info.treeIDs) == "table" and plain(info.treeIDs[1]) or nil
  if not treeID then return nil end
  return configID, treeID
end
local function spellNameOf(id)
  if not id then return nil end
  local n
  if C_Spell and C_Spell.GetSpellName then n = C_Spell.GetSpellName(id) elseif GetSpellInfo then n = (GetSpellInfo(id)) end
  n = plain(n)
  if type(n) == "string" and n ~= "" then return n end
  return nil
end
ns.spellName = spellNameOf
local function spellIconOf(id)
  if not id then return nil end
  local t
  if C_Spell and C_Spell.GetSpellTexture then t = C_Spell.GetSpellTexture(id) elseif GetSpellTexture then t = GetSpellTexture(id) end
  return plain(t)
end
ns.spellIcon = spellIconOf
-- the most common step between neighbouring positions (Forever's positions sit on a grid, give or take a little)
local function gridStep(values)
  table.sort(values)
  local counts, best, bestN = {}, nil, 0
  for i = 2, #values do
    local gap = math.floor((values[i] - values[i - 1]) / 50 + 0.5) * 50
    if gap > 150 then
      counts[gap] = (counts[gap] or 0) + 1
      if counts[gap] > bestN or (counts[gap] == bestN and gap < best) then best, bestN = gap, counts[gap] end
    end
  end
  return best or 600
end
local function median(list)
  local t = {}
  for i, v in ipairs(list) do t[i] = v end
  table.sort(t)
  return t[math.floor((#t + 1) / 2)] or 0
end
-- the tree's layout: groups, names, rows, columns and prerequisites. Built once per tree; ranks are read each time.
local function buildShape(configID, treeID)
  local okN, nodeIDs = pcall(C_Traits.GetTreeNodes, treeID)
  if not okN or type(nodeIDs) ~= "table" then return nil end
  local nodes, byID, missing = {}, {}, 0
  for _, nid in ipairs(nodeIDs) do
    nid = plain(nid)
    local ok, node = false, nil
    if nid then ok, node = pcall(C_Traits.GetNodeInfo, configID, nid) end
    if ok and type(node) == "table" and plain(node.isVisible) ~= false and type(node.entryIDs) == "table" and plain(node.entryIDs[1]) then
      local eid = plain(node.entryIDs[1])
      local okE, entry = pcall(C_Traits.GetEntryInfo, configID, eid)
      entry = okE and type(entry) == "table" and entry or nil
      local defID = entry and plain(entry.definitionID)
      local def
      if defID then
        local okD, d = pcall(C_Traits.GetDefinitionInfo, defID)
        def = okD and type(d) == "table" and d or nil
      end
      local spellID = def and plain(def.spellID)
      local name = def and plain(def.overrideName)
      if type(name) ~= "string" or name == "" then name = spellNameOf(spellID) end
      if not name then
        missing = missing + 1
        if spellID and C_Spell and C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, spellID) end
      end
      local n = { nodeID = nid, x = tonumber(plain(node.posX)) or 0, y = tonumber(plain(node.posY)) or 0,
        max = tonumber(plain(node.maxRanks)) or (entry and tonumber(plain(entry.maxRanks))) or 1,
        name = name or ("Talent " .. tostring(eid)), spellID = spellID, entryID = eid,
        icon = (def and plain(def.overrideIcon)) or spellIconOf(spellID), groupIDs = {}, edges = {} }
      if type(node.groupIDs) == "table" then for _, g in ipairs(node.groupIDs) do n.groupIDs[#n.groupIDs + 1] = plain(g) end end
      if type(node.visibleEdges) == "table" then
        for _, e in ipairs(node.visibleEdges) do
          local target = type(e) == "table" and plain(e.targetNode)
          if target then n.edges[#n.edges + 1] = target end
        end
      end
      nodes[#nodes + 1] = n
      byID[nid] = n
    end
  end
  if #nodes == 0 then return nil end
  -- groups: the client names them where it can; else three trees side by side, split by position
  local groups, byGroup = {}, {}
  if C_Traits.GetGroupDisplayInfoByTreeID then
    local ok, disp = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
    if ok and type(disp) == "table" then
      for i, d in ipairs(disp) do
        local nm = type(d) == "table" and plain(d.displayName)
        groups[i] = { name = type(nm) == "string" and nm ~= "" and nm or nil, list = {} }
        local gid = type(d) == "table" and plain(d.groupID)
        if gid then byGroup[gid] = i end
      end
    end
  end
  local assigned = 0
  for _, n in ipairs(nodes) do
    for _, g in ipairs(n.groupIDs) do if byGroup[g] then n.g = byGroup[g]; assigned = assigned + 1; break end end
  end
  if assigned == 0 then
    groups = { { list = {} }, { list = {} }, { list = {} } }
    local minX, maxX = math.huge, -math.huge
    for _, n in ipairs(nodes) do minX, maxX = math.min(minX, n.x), math.max(maxX, n.x) end
    local width = math.max(1, (maxX - minX) / 3)
    for _, n in ipairs(nodes) do n.g = math.min(3, math.floor((n.x - minX) / width) + 1) end
  else
    -- a node outside every group joins the group whose middle is nearest
    local xs = {}
    for _, n in ipairs(nodes) do if n.g then xs[n.g] = xs[n.g] or {}; table.insert(xs[n.g], n.x) end end
    local mid = {}
    for g, list in pairs(xs) do mid[g] = median(list) end
    for _, n in ipairs(nodes) do
      if not n.g then
        local best, bd = 1, math.huge
        for g, m in pairs(mid) do if math.abs(n.x - m) < bd then best, bd = g, math.abs(n.x - m) end end
        n.g = best
      end
    end
  end
  for _, n in ipairs(nodes) do
    groups[n.g] = groups[n.g] or { list = {} }
    table.insert(groups[n.g].list, n)
  end
  -- rows and columns on the grid; a node placed far from its tree goes in the first free cell
  local allX, allY = {}, {}
  for _, n in ipairs(nodes) do allX[#allX + 1] = n.x; allY[#allY + 1] = n.y end
  local stepX, stepY = gridStep(allX), gridStep(allY)
  local midY = median(allY)
  local minY = math.huge
  for _, n in ipairs(nodes) do if math.abs(n.y - midY) <= 6 * stepY then minY = math.min(minY, n.y) end end
  for _, g in ipairs(groups) do
    local xs = {}
    for _, n in ipairs(g.list) do xs[#xs + 1] = n.x end
    local midX = median(xs)
    local minX = math.huge
    for _, n in ipairs(g.list) do
      n.off = math.abs(n.x - midX) > 3 * stepX or math.abs(n.y - midY) > 6 * stepY
      if not n.off then minX = math.min(minX, n.x) end
    end
    local used, names = {}, {}
    for _, n in ipairs(g.list) do
      if not n.off then
        n.tier = math.floor((n.y - minY) / stepY + 0.5) + 1
        n.col = math.floor((n.x - minX) / stepX + 0.5) + 1
        used[n.tier .. ":" .. n.col] = true
        names[n.name] = true
      end
    end
    for i = #g.list, 1, -1 do
      local n = g.list[i]
      if n.off and names[n.name] then table.remove(g.list, i) -- a stray copy of a talent the tree already has
      elseif n.off then
        for cell = 0, 99 do
          local r, c = math.floor(cell / 4) + 1, cell % 4 + 1
          if not used[r .. ":" .. c] then n.tier, n.col = r, c; used[r .. ":" .. c] = true; break end
        end
      end
    end
    table.sort(g.list, function(a, b) if a.tier ~= b.tier then return a.tier < b.tier end return a.col < b.col end)
  end
  -- edges point from a talent to the one that needs it
  for _, n in ipairs(nodes) do
    for _, target in ipairs(n.edges) do
      local tn = byID[target]
      -- (never upwards: such an arrow only joins two talents, and taken for one that is needed it made each wait for the other)
      if tn and tn.g == n.g and not tn.prereq and n.tier and (not tn.tier or n.tier <= tn.tier) then tn.prereq = { tier = n.tier, col = n.col } end
    end
  end
  return { treeID = treeID, groups = groups, missing = missing, n = #nodes }
end
local shape, shapeT, shapeTries = nil, -100, 0
local function traitTrees()
  local configID, treeID = traitConfig()
  if not configID then return nil end
  local now = GetTime and GetTime() or 0
  -- names can be missing until the client has loaded the spells; try again a few times, then keep what there is
  if not shape or shape.treeID ~= treeID or (shape.missing > 0 and shapeTries < 6 and now - shapeT > 5) then
    shapeT, shapeTries = now, (shape and shape.treeID == treeID) and shapeTries + 1 or 0
    local ok, s = pcall(buildShape, configID, treeID)
    if ok and s then shape = s elseif not ok then ns.fail("talents", s) end
  end
  if not shape or shape.treeID ~= treeID then return nil end
  local _, class = UnitClass("player")
  local spec = ns.Specs and ns.Specs.CLASSES and ns.Specs.CLASSES[class]
  local trees = {}
  for t, g in ipairs(shape.groups) do
    local tree = { name = g.name or (spec and spec.trees and spec.trees[t]) or ("Tree " .. t), points = 0, talents = {} }
    for i, n in ipairs(g.list) do
      local ok, node = pcall(C_Traits.GetNodeInfo, configID, n.nodeID)
      local rank = 0
      if ok and type(node) == "table" then rank = tonumber(plain(node.ranksPurchased)) or tonumber(plain(node.currentRank)) or 0 end
      tree.talents[i] = { index = i, name = n.name, icon = n.icon, spellID = n.spellID, entryID = n.entryID, tier = n.tier or 1, col = n.col or 1,
        rank = rank, max = n.max, prereq = n.prereq, nodeID = n.nodeID }
      tree.points = tree.points + rank
    end
    trees[t] = tree
  end
  return trees, configID, treeID
end
-- the game's talent trees with your ranks, whichever kind of client this is (empty if it has none)
function ns.talentTrees()
  local trees = classicTrees()
  if trees then ns.talentAPI = "classic"; return trees end
  local configID, treeID
  trees, configID, treeID = traitTrees()
  if trees then ns.talentAPI = "traits"; return trees, configID, treeID end
  ns.talentAPI = nil
  return {}
end
-- What a talent does at a rank, in the game's own words. The second answer is true when the text is for that very
-- rank; the last way out, the spell's description, knows only one. Nil while the client is still loading the
-- spell's text: it is asked for, and SPELL_TEXT_UPDATE or SPELL_DATA_LOAD_RESULT says when it is there.
local function words(v)
  v = plain(v)
  if type(v) ~= "string" or not v:find("%S") then return nil end
  return (v:gsub("^%s+", ""):gsub("%s+$", ""))
end
local function heard(how) if ns.db and ns.db.api then ns.db.api.talentText = how end end
function ns.talentEffect(tal, rank)
  if tal.entryID and C_Traits and C_Traits.GetTraitDescription then
    local ok, text = pcall(C_Traits.GetTraitDescription, tal.entryID, rank)
    text = ok and words(text)
    if text then heard("trait"); return text, true end
  end
  if tal.entryID and C_TooltipInfo and C_TooltipInfo.GetTraitEntry then
    local ok, data = pcall(C_TooltipInfo.GetTraitEntry, tal.entryID, rank)
    local lines = ok and type(data) == "table" and plain(data.lines)
    local out = {}
    for i = 2, type(lines) == "table" and #lines or 0 do
      local text = words(lines[i].leftText)
      if text and text:find("^Next [Rr]ank") then break end
      if text and not text:find("^Rank %d") then out[#out + 1] = text end
    end
    if #out > 0 then heard("tooltip"); return table.concat(out, "\n"), true end
  end
  local get = C_Spell and C_Spell.GetSpellDescription or GetSpellDescription
  if tal.spellID and get then
    local ok, text = pcall(get, tal.spellID)
    text = ok and words(text)
    if text then heard("spell"); return text, false end
    if C_Spell and C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, tal.spellID) end
  end
end
function ns.unspentTalentPoints(configID, treeID)
  if GetUnspentTalentPoints then local ok, n = pcall(GetUnspentTalentPoints); if ok and tonumber(plain(n)) then return tonumber(plain(n)) end end
  if UnitCharacterPoints then local n = plain((UnitCharacterPoints("player"))); if tonumber(n) then return tonumber(n) end end
  if configID and treeID and C_Traits and C_Traits.GetTreeCurrencyInfo then
    local ok, list = pcall(C_Traits.GetTreeCurrencyInfo, configID, treeID, false)
    local c = ok and type(list) == "table" and list[1]
    if type(c) == "table" and tonumber(plain(c.quantity)) then return tonumber(plain(c.quantity)) end
  end
  return 0
end
-- trees, configID, treeID: what ns.talentTrees() gave, if the caller has just read them
function ns.readTalents(trees, configID, treeID)
  if not trees then trees, configID, treeID = ns.talentTrees() end
  local tabs, total, count = {}, 0, 0
  for t, tree in ipairs(trees) do
    local tab = { name = tree.name, points = tree.points or 0, talents = {} }
    for _, tal in pairs(tree.talents) do
      tab.talents[#tab.talents + 1] = { name = tal.name, rank = tal.rank, max = tal.max, tier = tal.tier, col = tal.col }
      count = count + 1
    end
    total = total + tab.points
    tabs[t] = tab
  end
  if ns.db and ns.db.api then
    ns.db.api.talents = ns.talentAPI or false
    ns.db.api.talentsRead = count -- talents found in the trees (not points)
  end
  return { tabs = tabs, unspent = ns.unspentTalentPoints(configID, treeID), spent = total }
end

function ns.talentRanks(talents)
  local r = {}
  for _, tab in ipairs(talents.tabs) do for _, t in pairs(tab.talents) do r[t.name] = t.rank end end
  return r
end

-- Is there nothing left to do for a quest the game doesn't call complete? So it is for one that only asks for a
-- talk: it lists no objectives, and this client never calls it complete (Hints of a New Plague? and The Thandol Span
-- in the owner's log, 2026-12-15). Blizzard's own quest tracker goes by the same rule: complete, unless the quest
-- starts an event (an escort, which the game calls complete once it is over) or wants more money than you have.
local function nothingLeft(info)
  local id, Q = info.questID, C_QuestLog
  if not id or not Q.GetQuestObjectives or ns.plain(info.startEvent) then return false end
  local ok, list = pcall(Q.GetQuestObjectives, id)
  if not ok or type(list) ~= "table" then return false end
  if Q.IsFailed then -- (its time ran out)
    local fine, failed = pcall(Q.IsFailed, id)
    if fine and ns.plain(failed) then return false end
  end
  local listed = 0
  for _, o in ipairs(list) do
    local text = ns.plain(o.text)
    if type(text) == "string" and text ~= "" then
      listed = listed + 1
      if not ns.plain(o.finished) then return false end
    end
  end
  if listed == 0 and HaveQuestData and not HaveQuestData(id) then return false end -- (the game hasn't loaded it yet)
  if Q.GetRequiredMoney and GetMoney then
    local fine, cost = pcall(Q.GetRequiredMoney, id)
    cost = fine and tonumber(ns.plain(cost)) or 0
    if cost > 0 and cost > (tonumber(ns.plain((GetMoney()))) or 0) then return false end
  end
  -- what the client says about such a quest, for tools/aggregate.py to print: errand, one that lists nothing; allDone,
  -- one whose objectives are all done though it isn't called complete
  if ns.db and ns.db.api then
    local said, ready = true, nil
    if Q.ReadyForTurnIn then said, ready = pcall(Q.ReadyForTurnIn, id) end
    ns.db.api[listed == 0 and "errand" or "allDone"] = { id = id, listed = listed, entries = #list,
      ready = said and tostring(ns.plain(ready)) or "error", event = tostring(ns.plain(info.startEvent)) }
  end
  return true
end
-- Your quest log: { id, title, level, complete, handIn, index } per quest; handIn: the game doesn't call it complete,
-- but all that is left is to hand it in. Quests the client hides (its own bookkeeping) are left out; a quest without a
-- level of its own takes its difficulty level.
function ns.readQuestLog()
  local log = {}
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
      local q = C_QuestLog.GetInfo(i)
      if q and not q.isHeader and not q.isHidden and q.title then
        local level = q.level
        if (not level or level <= 0) and q.difficultyLevel and q.difficultyLevel > 0 then level = q.difficultyLevel end
        -- as you log out the client says 1 for every quest (the owner's save of 2026-12-15): what is known of it holds
        if (level or 0) <= 1 and ns.Nav then level = ns.Nav.knownLevel(q.questID, q.title) or level end
        local complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(q.questID) or false
        log[#log + 1] = { id = q.questID, title = q.title, level = level, index = i, complete = complete,
          handIn = not complete and nothingLeft(q) or nil }
      end
    end
  elseif GetNumQuestLogEntries then
    for i = 1, GetNumQuestLogEntries() do
      local title, level, _, isHeader, _, isComplete, _, questID = GetQuestLogTitle(i)
      if title and not isHeader then
        log[#log + 1] = { id = questID, title = title, level = level, index = i, complete = (isComplete == 1 or isComplete == true) }
      end
    end
  end
  return log
end

function ns.readCompletedIds()
  local set, ids = {}, {}
  if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
    for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do set[id] = true end
  elseif GetQuestsCompleted then
    local t = GetQuestsCompleted() or {}
    for id in pairs(t) do set[id] = true end
  end
  for id in pairs(set) do ids[#ids + 1] = id end
  table.sort(ids)
  return ids, set
end
-- The quests the game has flagged complete, as a set. Read once (at login, and with each snapshot) and added
-- to as you hand quests in; the route uses it to recognise quests finished before the guide was installed.
local doneSet
function ns.completedSet()
  if not doneSet then
    local ok, _, set = pcall(ns.readCompletedIds)
    doneSet = ok and type(set) == "table" and set or {}
  end
  return doneSet
end
function ns.forgetCompleted() doneSet = nil end

-- Spells in your spellbook, by name: a class quest that teaches a spell counts as done once you know it.
-- 1.x clients have GetSpellName(index, "spell"), newer ones GetSpellBookItemName. If neither works the set is empty
-- and nothing is assumed. Second, the same by their numbers, each rank its own, where the client tells them.
local spellCache, spellNumbers, spellDirty = nil, nil, true
function ns.knownSpells()
  if spellCache and not spellDirty then return spellCache, spellNumbers end
  local set, ids, n, sig = {}, {}, 0, 0
  local function add(name, id)
    name, id = plain(name), plain(id)
    if type(id) == "number" then ids[id] = true end
    if type(name) == "string" and name ~= "" and not set[name] then
      set[name] = true; n = n + 1
      local h = #name
      for i = 1, #name, 3 do h = (h * 31 + name:byte(i)) % 1000003 end
      sig = (sig + h) % 2147483647 -- the same whatever order the spells come in
    end
  end
  local SB = C_SpellBook
  if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo then
    -- the modern spellbook (Forever): skill lines, each a run of items; spells not learned yet are "future" items
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    local SPELL = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
    local okL, lines = pcall(SB.GetNumSpellBookSkillLines)
    for line = 1, (okL and tonumber(plain(lines)) or 0) do
      local okI, info = pcall(SB.GetSpellBookSkillLineInfo, line)
      local offset = okI and type(info) == "table" and tonumber(plain(info.itemIndexOffset))
      local num = okI and type(info) == "table" and tonumber(plain(info.numSpellBookItems))
      if offset and num then
        for i = offset + 1, offset + num do
          local ok, item = pcall(SB.GetSpellBookItemInfo, i, bank)
          if ok and type(item) == "table" and plain(item.itemType) == SPELL then add(item.name, plain(item.spellID) or item.actionID) end
        end
      end
    end
  else
    local nameAt = GetSpellBookItemName or GetSpellName
    if nameAt and GetNumSpellTabs and GetSpellTabInfo then
      for tab = 1, GetNumSpellTabs() or 0 do
        local _, _, offset, num = GetSpellTabInfo(tab)
        for i = (offset or 0) + 1, (offset or 0) + (num or 0) do
          -- Cata-era clients list spells you haven't learned yet as FUTURESPELL
          local kind = GetSpellBookItemInfo and GetSpellBookItemInfo(i, BOOKTYPE_SPELL or "spell")
          if kind ~= "FUTURESPELL" then
            local ok, name = pcall(nameAt, i, BOOKTYPE_SPELL or "spell")
            if ok then add(name) end
          end
        end
      end
    end
  end
  spellCache, spellNumbers, spellDirty = set, ids, false
  local full = n * 2147483647 + sig
  if ns.spellSig and ns.spellSig ~= full then ns.spellsChanged = true end
  ns.spellSig = full
  if ns.db and ns.db.api then ns.db.api.spellsRead = n end
  return set, ids
end
-- The client announces spell changes far more often than your spells change (zoning, mounting, a new rank
-- of nothing you use). The spellbook is read again a moment later, and the rest of the addon hears of it
-- (CE_SPELLS, CE_NAV) only when the set of names is different.
local spellCheck = false
for _, e in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "PLAYER_LEVEL_UP" }) do
  ns.on(e, function()
    spellDirty = true
    if spellCheck then return end
    spellCheck = true
    ns.after(0.5, function()
      spellCheck = false
      ns.knownSpells()
      if ns.spellsChanged then
        ns.spellsChanged = nil
        Items.forget() -- a new weapon skill changes which items you can use
        ns.fire("CE_SPELLS")
        ns.fire("CE_NAV")
      end
    end)
  end)
end

-- Skills. The 1.x client lists every skill line; the modern one (Forever) only has the professions, and
-- GetProfessions leaves a hole for each one you don't have (Forever keeps First Aid in the third place).
local function professionList(ok, ...)
  local out = {}
  if not ok then return out end
  for i = 1, select("#", ...) do
    local index = ns.plain((select(i, ...)))
    if index then
      local ok2, name, _, rank, maxRank, _, _, _, mod = pcall(GetProfessionInfo, index)
      name = ok2 and ns.plain(name)
      if type(name) == "string" then
        out[#out + 1] = { name = name, rank = ns.plain(rank), mod = ns.plain(mod), max = ns.plain(maxRank) }
      end
    end
  end
  return out
end
local function readSkills()
  local out = {}
  if GetNumSkillLines and GetSkillLineInfo then
    local ok, n = pcall(GetNumSkillLines)
    for i = 1, ok and tonumber(ns.plain(n)) or 0 do
      local ok2, name, isHeader, _, rank, _, mod, maxRank = pcall(GetSkillLineInfo, i)
      name = ok2 and ns.plain(name)
      if type(name) == "string" and not isHeader then
        out[#out + 1] = { name = name, rank = ns.plain(rank), mod = ns.plain(mod), max = ns.plain(maxRank) }
      end
    end
  end
  if #out == 0 and GetProfessions and GetProfessionInfo then out = professionList(pcall(GetProfessions)) end
  return out
end
ns.readSkills = readSkills

-- Reputation: C_Reputation on the modern client (a table per faction), the old globals otherwise.
local function readReputation()
  local out = {}
  local R = C_Reputation
  local counter = (R and R.GetNumFactions) or GetNumFactions
  if not counter then return out end
  local ok, n = pcall(counter)
  for i = 1, ok and tonumber(ns.plain(n)) or 0 do
    local name, standingID, value, lo, hi, header
    if R and R.GetFactionDataByIndex then
      local ok2, d = pcall(R.GetFactionDataByIndex, i)
      if ok2 and type(d) == "table" then
        name, standingID, value = ns.plain(d.name), ns.plain(d.reaction), ns.plain(d.currentStanding)
        lo, hi = ns.plain(d.currentReactionThreshold), ns.plain(d.nextReactionThreshold)
        header = ns.plain(d.isHeader) and not ns.plain(d.isHeaderWithRep)
      end
    elseif GetFactionInfo then
      local ok2, a, _, c, d, e, f, _, _, isHeader, _, hasRep = pcall(GetFactionInfo, i)
      if ok2 then name, standingID, lo, hi, value, header = a, c, d, e, f, isHeader and not hasRep end
    end
    if type(name) == "string" and not header then
      out[#out + 1] = { name = name, standing = _G["FACTION_STANDING_LABEL" .. (tonumber(standingID) or 0)], value = value, min = lo, max = hi }
    end
  end
  return out
end
ns.readReputation = readReputation

-- Where you are: { zone, zoneId, subzone, mapId, x, y, instance }. x and y are 0-100 on the map of the zone named.
-- zoneId is the zone's number, which is what tells it from others; zone is the guide's name for that (Zones.lua).
-- The zone's name and the map the client calls best don't always agree, and coordinates read on one map
-- must never be filed under another zone's name:
--   a cave or building with a small map of its own  -> the position on the zone map around it
--   no zone map at all (open sea)                   -> no position (noZoneMap)
--   ... but a place called after a dungeon (the yard or the caves in front of its door)
--                                                   -> the position on the map of the zone the door is in, realZone the name you see
--   the name is another zone's (a border), or this is a second map called the same (its number says so)
--                                                   -> the position on that zone's own map
--   ... and you aren't on that map (mid-teleport)   -> no position until they agree (unsettled)
--   the name has no map (drawn on the map around)   -> zone is the map's name, realZone the name you see
local function mapInfoOf(map)
  if not (map and C_Map.GetMapInfo) then return nil end
  local ok, info = pcall(C_Map.GetMapInfo, map)
  return ok and type(info) == "table" and info or nil
end
local function positionOn(map)
  if not (map and C_Map.GetPlayerMapPosition) then return nil end
  local ok, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
  if not ok or not pos then return nil end
  local x, y = plain(pos.x), plain(pos.y)
  if type(x) ~= "number" or type(y) ~= "number" then return nil end
  return x, y
end
-- the map of a zone by its name, or nil (Travel.lua answers from the zones it has placed)
function ns.zoneMapId(name)
  return ns.Nav and ns.Nav.mapIdFor and ns.Nav.mapIdFor(name) or nil
end
-- The zone a dungeon's door is in, for a place outside that is called after it. (Blackrock Mountain has several doors, all of them in there.)
local function doorZone(text)
  local by = ns.Data and ns.Data.DUNGEON_BY_NAME
  local d = by and by[text == "Blackrock Mountain" and "Blackrock Depths" or text]
  return d and d.zone
end
local function inFront(text, cont)
  local zone = doorZone(text)
  local own = zone and ns.zoneMapId(zone)
  if not own then return nil end
  local x, y = positionOn(own)
  if not x then -- (the client keeps to its own map: from there by the way the zones lie)
    local rc = ns.Travel and ns.Travel.zoneRect and ns.Travel.zoneRect(zone)
    local cx, cy = positionOn(rc and rc.cont == cont and cont or nil)
    if cx then x, y = (cx - rc.l) / (rc.r - rc.l), (cy - rc.t) / (rc.b - rc.t) end
  end
  if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return zone, own, x, y end
end
function ns.readLocation()
  local Z = ns.Zones
  local zoneText = Z.name(GetRealZoneText())
  local loc = { zone = zoneText, subzone = GetSubZoneText() }
  local inInstance, kind = IsInInstance()
  loc.instance = inInstance and kind or nil
  if C_Map and C_Map.GetBestMapForUnit then
    local map = C_Map.GetBestMapForUnit("player")
    map = plain(map)
    local info = mapInfoOf(map)
    local guard = 0
    while info and info.mapType == 5 and (tonumber(info.parentMapID) or 0) > 0 and guard < 3 do
      local up = mapInfoOf(info.parentMapID)
      if not up then break end
      map, info, guard = info.parentMapID, up, guard + 1
    end
    loc.mapId = map
    local mtype = info and tonumber(info.mapType)
    if mtype and mtype < 3 then
      local zone, own, x, y
      if not loc.instance then zone, own, x, y = inFront(zoneText, map) end
      if zone then
        loc.realZone, loc.zone, loc.mapId = zoneText, zone, own
        loc.x, loc.y = math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10
      else loc.noZoneMap = true end
    else
      local x, y = positionOn(map)
      local name = info and Z.nameOf(map, info.name)
      local num = Z.ID[name or ""]
      if x and mtype == 3 and not loc.instance and type(name) == "string" and name ~= ""
        and type(zoneText) == "string" and zoneText ~= "" and (name ~= zoneText or num and num ~= map and Z.map(name)) then
        local own = ns.zoneMapId(zoneText)
        if own and own ~= map then
          local x2, y2 = positionOn(own)
          if x2 and x2 >= 0 and x2 <= 1 and y2 >= 0 and y2 <= 1 then
            x, y, loc.mapId = x2, y2, own
          else
            x, y, loc.unsettled = nil, nil, true
          end
        elseif not own then
          loc.realZone, loc.zone = zoneText, name
        end
      end
      if x then loc.x, loc.y = math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10 end
    end
  end
  -- 1.x map API (Forever's client saved no C_Map position): read the zone map, but never while the
  -- world map is open, since that would move the map under the player's eyes; reuse the last reading then
  if not loc.x and GetPlayerMapPosition and not (C_Map and C_Map.GetBestMapForUnit and loc.mapId) then
    local mapOpen = WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown()
    if mapOpen then
      local last = ns.lastLoc
      if last and last.zone == loc.zone then loc.x, loc.y, loc.cont = last.x, last.y, last.cont end
    else
      if SetMapToCurrentZone then pcall(SetMapToCurrentZone) end
      local ok, x, y = pcall(GetPlayerMapPosition, "player")
      if ok and type(x) == "number" and type(y) == "number" and (x > 0 or y > 0) then
        loc.x, loc.y = math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10
      end
      if GetCurrentMapContinent then loc.cont = GetCurrentMapContinent() end
      if loc.x then ns.lastLoc = { zone = loc.zone, x = loc.x, y = loc.y, cont = loc.cont } end
    end
  end
  loc.zoneId = Z.id(loc.zone)
  return loc
end

-- ---------- player identity ----------
-- A new table at every call. Nobody may change a field of one they were given: Nav.lua (takes) keeps its answers by the table itself and would go on
-- giving those of before.
function ns.identity()
  local _, classFile = UnitClass("player")
  local _, raceFile = UnitRace("player")
  local faction = UnitFactionGroup("player")
  return { class = classFile, race = raceFile, faction = faction, level = UnitLevel("player"),
    className = (UnitClass("player")), raceName = (UnitRace("player")), hard = ns.hardcore() }
end

-- Is this a Hardcore character, whom a death ends? true, false, or nil where the client gives no answer. "Never suggest this to a hardcore
-- character" (the owner, 2026-12-31, about a quest that wants you to die): such a step (dies = true in the routes) is there only after a clear no
-- (Nav.lua, stepFits). It is part of who you are (ns.identity), kept with the character, asked again every few seconds (fresh: now), and who was
-- one once stays one. A no holds only as long as the client gives it: where it says nothing, a no kept from before is none.
-- When the answer changes, the guide looks at your steps again: once, and after this (it may be asked in the middle of such a look).
local said, asked
local function askHard()
  local G, c, rule = C_GameRules, ns.char, Enum and Enum.GameRule and Enum.GameRule.HardcoreRuleset
  local function ask(f, ...)
    local ok, v = pcall(f or error, ...)
    v = ok and ns.plain(v)
    if type(v) == "boolean" and ok then return v end
  end
  if c and c.hardcore then return true end
  local a, b = nil, nil
  if G then a = ask(G.IsHardcoreActive); if rule ~= nil then b = ask(G.IsGameRuleActive, rule) end end
  local v = a or b
  if v == nil then v = a end -- (one of the two said no, the other nothing)
  if c and v ~= nil then c.hardcore = v end
  return v
end
function ns.hardcore(fresh)
  local t, was, first = GetTime(), said, not asked
  if asked and t - asked < 5 and t >= asked and not fresh then return said end
  asked, said = t, askHard()
  if not first and said ~= was then ns.after(0, function() ns.fire("CE_NAV") end) end
  return said
end

-- ---------- full snapshot (the export file) ----------
function ns.snapshot(reason)
  local c = ns.char
  if not c then return end
  local ok, err = pcall(function()
    c.updated, c.updatedReason, c.addonVersion = now(), reason, ns.VERSION
    c.build = select(4, GetBuildInfo())
    c.name, c.realm = UnitName("player"), GetRealmName()
    c.identity = ns.identity()
    -- On a real logout (not a /reload) the client already answers with empty gear, quests, skills and XP.
    -- Then keep what the last good snapshot saw instead of saving the blanks.
    local logout = reason == "logout"
    local function keep(old, new)
      if logout and type(old) == "table" and next(old) and (type(new) ~= "table" or not next(new)) then return old end
      return new
    end
    local st = ns.readStats()
    if not (logout and (st.health or 0) <= 0 and c.stats and (c.stats.health or 0) > 0) then c.stats = st end
    c.gear = keep(c.gear, ns.readEquipment())
    c.bagGear = keep(c.bagGear, ns.readBagGear())
    local tal = ns.readTalents()
    if not (logout and #tal.tabs == 0 and c.talents and c.talents.tabs and #c.talents.tabs > 0) then c.talents = tal end
    -- (as you log out the client says of every quest that nothing is left to do for it: what the guide read last holds)
    local held = logout and ns.Nav and ns.Nav.log
    c.questLog = held and next(held) and held or ns.readQuestLog()
    local ids, set = ns.readCompletedIds()
    c.completedQuestIds = keep(c.completedQuestIds, ids)
    if type(set) == "table" and next(set) then doneSet = set end
    c.skills = keep(c.skills, readSkills())
    c.reputation = keep(c.reputation, readReputation())
    local loc = ns.readLocation()
    if not (logout and loc and not loc.x and c.location and c.location.x and c.location.zone == loc.zone) then c.location = loc end
    local xp = ns.xpSummary()
    if not (logout and (xp.max or 0) <= 0 and c.xp and (c.xp.max or 0) > 0) then c.xp = xp end
    c.spec = ns.state and ns.state.specName or nil
  end)
  if not ok then ns.fail("snapshot", err) end
  ns.fire("CE_SNAPSHOT", reason) -- the gear and the talents are read: Measure.lua takes its sheet from them
end

-- A snapshot is for the save file, which the game writes only at logout or /reload, so it is never urgent.
-- It is taken in play because a real logout already reads blank gear and quests: what gets saved then is the
-- last snapshot. So it waits (about 20 seconds after the change, and a minute after the last one), and runs
-- as a background job: the item tooltips it needs are read a few per frame, and never in combat.
local snapPending, snapReason, snapAt = false, nil, nil
function ns.snapSoon(reason, wait)
  snapReason = reason
  if snapPending then return end
  snapPending = true
  local t = GetTime and GetTime() or 0
  local delay = wait or 20
  if snapAt and t - snapAt < 60 then delay = math.max(delay, 60 - (t - snapAt)) end
  ns.after(delay, function()
    snapPending = false
    snapAt = GetTime and GetTime() or 0
    local why = snapReason
    local E = ns.Engine
    if E and E.queueJob then
      E.queueJob("snapshot", function()
        ns.readEquipment(E.yield); E.yield()
        ns.readBagGear(E.yield); E.yield()
        ns.snapshot(why)
      end)
    else
      ns.snapshot(why)
    end
  end)
end

-- ---------- experience ----------
function ns.readXP()
  return { level = UnitLevel("player"), cur = UnitXP("player") or 0, max = UnitXPMax("player") or 1,
    rested = (GetXPExhaustion and GetXPExhaustion()) or 0 }
end
local lastXP
local session = { start = 0, gain = 0, quest = 0 }
ns.xpSession = session
local function xpTick()
  local x = ns.readXP()
  if lastXP then
    local d
    if x.level == lastXP.level then d = x.cur - lastXP.cur
    elseif x.level == lastXP.level + 1 then d = (lastXP.max - lastXP.cur) + x.cur end
    if d and d > 0 then
      session.gain = session.gain + d
      session.since = (session.since or 0) + d -- all that came in since the last hand-in: the kills on the way too
    end
  end
  lastXP = x
end
-- Summary for the tracker and the export: XP to level, rested, XP per hour, and roughly how many quests to level
function ns.xpSummary()
  local x = ns.readXP()
  local out = { level = x.level, cur = x.cur, max = x.max, toLevel = math.max(0, x.max - x.cur),
    pct = x.max > 0 and x.cur / x.max * 100 or 0, restedPct = x.max > 0 and math.min(150, x.rested / x.max * 100) or 0 }
  local elapsed = now() - (session.start or now())
  if elapsed >= 300 and session.gain > 0 then out.perHour = math.floor(session.gain / elapsed * 3600) end
  -- What a quest brings, from your last ten hand-ins within two levels of now: its reward and what you gained on
  -- the way to it, the kills it asked for included (`span`: all that came in between the hand-in before and this
  -- one). A span counts for four rewards at most, so a dungeon run between two hand-ins does not pass for a quest.
  -- A hand-in logged before 2.19.6 has no span and counts its reward alone; with only those the line promised
  -- more quests than it takes (the owner's question of 2026-12-20).
  local sum, n = 0, 0
  local log = ns.char and ns.char.questTurnIns or {}
  for i = #log, 1, -1 do
    local e = log[i]
    if n >= 10 then break end
    if e.xp and e.xp > 0 and e.level and math.abs(e.level - x.level) <= 2 then
      sum = sum + math.max(e.xp, math.min(e.span or 0, e.xp * 4)); n = n + 1
    end
  end
  if n >= 3 then
    out.avgQuestXP = math.floor(sum / n)
    out.questsToLevel = math.ceil(out.toLevel / out.avgQuestXP)
  end
  if out.perHour and out.perHour > 0 then out.minutesToLevel = math.ceil(out.toLevel / out.perHour * 60) end
  return out
end

-- ---------- load + logs ----------
local pendingTitle
ns.on("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  JLGDB = JLGDB or {}
  local db = JLGDB
  db.characters = db.characters or {}
  db.settings = db.settings or {}
  -- defaults; automation is off until you turn it on
  local defaults = { tooltips = true, toasts = true, levelFilter = true, storyExtras = true, arrow = true, arrowLocked = false,
    arrowScale = 1, minimap = true, minimapAngle = 210, autoAccept = false, autoTurnIn = false, autoGuideOnly = true,
    autoReward = false, combatLog = false, highlightReward = true, gearSuggestions = false, marks = true, targetPanel = true, itemPanel = true, questFocus = true, questWatch = false,
    dungeonLine = true, dungeonBeside = true, hearth = true, training = true, flightPaths = true, waypoints = true, shopping = true, riding = true }
  for k, v in pairs(defaults) do if db.settings[k] == nil then db.settings[k] = v end end
  ns.db = db
  ns.charKey = (GetRealmName() or "?") .. "-" .. (UnitName("player") or "?")
  db.characters[ns.charKey] = db.characters[ns.charKey] or {}
  local c = db.characters[ns.charKey]
  ns.char = c
  c.levelLog, c.questTurnIns, c.instanceRuns, c.lootLog = c.levelLog or {}, c.questTurnIns or {}, c.instanceRuns or {}, c.lootLog or {}
  c.questNames = c.questNames or {} -- quest id -> title, learned from the log for quests no route knows (Nav.lua)
  c.manualDone = c.manualDone or {} -- route steps you ticked by hand
  c.ui = c.ui or {}
  c.lastError = nil -- this session's only; c.errors keeps the history
  session.start, session.gain, session.since = now(), 0, 0
  lastXP = nil
  ns.fire("CE_LOADED")
end)

ns.on("PLAYER_ENTERING_WORLD", function()
  ns.forgetCompleted()
  ns.snapSoon("login", 5)
  ns.fire("ZONE_CHANGED_NEW_AREA")
end)
-- experience moves the XP line and nothing else (CE_XP); your place in the route depends on your level
ns.on("PLAYER_XP_UPDATE", function() xpTick(); ns.fire("CE_XP") end)
ns.on("PLAYER_ENTERING_WORLD", function() xpTick() end)
ns.on("PLAYER_LEVEL_UP", function(level)
  ns.push(ns.char.levelLog, { level = level, t = now(), zone = ns.Zones.here() })
  Items.forget() -- "Requires Level" lines change with your level
  ns.snapSoon("level up")
end)
-- The quest log changes in bursts: several events for every kill that counts. It is read once per burst, a
-- moment later, and that one reading is handed to whoever wants it (CE_QUESTLOG): the route, the collector.
local logPending = false
ns.on("QUEST_LOG_UPDATE", function()
  if logPending then return end
  logPending = true
  ns.after(0.3, function()
    logPending = false
    ns.fire("CE_QUESTLOG", ns.readQuestLog())
  end)
end)
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED", "UPDATE_FACTION", "QUEST_ACCEPTED" }) do
  ns.on(e, function() ns.snapSoon(e) end)
end
ns.on("QUEST_COMPLETE", function() pendingTitle = GetTitleText and GetTitleText() or nil end)
ns.on("QUEST_TURNED_IN", function(questID, xp, money)
  local title = pendingTitle
  if not title and C_QuestLog and C_QuestLog.GetTitleForQuestID then title = C_QuestLog.GetTitleForQuestID(questID) end
  -- span: what came in since the hand-in before (kills, and this reward or the last one: the game may tell of
  -- the experience before or after this event, and over several hand-ins it comes to the same)
  ns.push(ns.char.questTurnIns, { id = questID, title = title, xp = xp, money = money, level = UnitLevel("player"), t = now(), zone = ns.Zones.here(),
    span = (session.since or 0) > 0 and session.since or nil })
  session.since = 0
  if doneSet and questID then doneSet[questID] = true end
  pendingTitle = nil
  ns.snapSoon("quest turned in")
end)
ns.on("ZONE_CHANGED_NEW_AREA", function()
  local inInstance, kind = IsInInstance()
  if inInstance and (kind == "party" or kind == "raid") then
    local name, id = ns.Collector.dungeonName()
    local runs = ns.char.instanceRuns
    local last = runs[#runs]
    if not last or (last.id or last.name) ~= (id or name) or (now() - (last.t or 0)) > 1800 then
      ns.push(runs, { name = name, id = id, kind = kind, level = UnitLevel("player"), t = now(), group = GetNumGroupMembers and GetNumGroupMembers() or nil })
    end
  end
end)
ns.on("CHAT_MSG_LOOT", function(msg)
  local link = msg and msg:match("|Hitem:.-|h.-|h")
  if link and msg:find("^You receive") then
    local _, _, quality = getItemInfo(ns.itemId(link) or link)
    if quality and quality >= 2 then
      ns.push(ns.char.lootLog, { id = ns.itemId(link), link = link, level = UnitLevel("player"), t = now(), zone = ns.Zones.here() })
    end
  end
end)
ns.on("PLAYER_LOGOUT", function() ns.snapshot("logout") end)
