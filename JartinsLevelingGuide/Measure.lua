-- Measure.lua: what the game shows of your character and of your fights, as plain numbers.
--
-- The combat simulators (tools/sim, outside the addon) work out the guide's talent builds. Their numbers come from
-- the game's own data tables; what the tables do not hold (how much crit a point of Agility gives, how often a
-- creature of a higher level is missed, what an effect really does to the swing) has to be measured in the game.
-- This file does the measuring, and the player has nothing to do for it:
--   sheets  the character sheet, at most twice a level and never in combat: every stat as the game gives it, what
--           the gear adds in sum, the talent ranks, the auras that were up, and the numbers in the spells' texts as
--           they were shown under that sheet (a tooltip changes with the character, so it is only kept with it),
--           with each spell's cost, cast time and range
--   known   the spells in the spellbook, with the level they were first seen at
--   speed   the weapon's speed as shown against the weapon's own, with the auras that were up
--   out     your attacks on creatures by level difference: plain swings (s), what came in the same moment as
--           another attack (x: an extra attack), what came within 0.3 s of one (y: a late extra attack, or two
--           attacks that fell together), instant strikes by spell (a), other schools (m). How often each outcome,
--           how much, and what the sheet promised
--   cast    how a harmful spell from afar came out, by level difference and spell: the one thing that happened to
--           the target while the spell could land (NONE: nothing did, MIXED: several things did). A spell that
--           never does damage shows NONE every time: the reader leaves such spells out
--   dmg     what a spell did, by spell and your level: the first few amounts as they came (a heal on yourself too)
--   inc     attacks on you by level difference (p; c when more than one enemy was on you); hurt: a creature's plain
--           hits by its level, with your armor
--   arm     your plain hits by both levels ("35:36"), against what the sheet promised (that is its armor)
--   mobs    creatures by number and level: health, kind, attack speed
--   xp      experience for a kill alone, by your level and the creature's, where the plain reward is told: a rested share only where the
--           client's own line names it. kills: how long a fight with one kill took
--   kx      every kill's experience as the client told it, alone and in a group of up to five: what it depends on (both levels, the creature's
--           kind, the others' levels and whether they were near and alive, the dungeon's or the map's number, rested, the campfire's marks, a
--           meal) and the line's numbers: e the rested share, g the group's bonus, p a penalty, t what no string of the client's explains, d how
--           much of your rested experience was gone a moment later. 0: it died in a dungeon with your group and nobody got anything
--   gaps    how long it was from one fight to the next
--   casts   swings around a spell with a cast time (does the swing timer wait, go on, or start again)
--   trace   the last fights as they went, event by event: the rules above are checked against it
-- No names (yours or a creature's), no items, no dates, and of a place only its number, with a kill's experience. It is kept in JLGDB.measure, by class, on this PC
-- only: it is no part of the export code, and Share.lua knows nothing of it. Before any of it is shared between
-- players the consent text has to name it. Setting `measure` (on); /jlg measure [off|on|clear].
--
-- What an addon sees of a fight on this client: the combat log is closed. UNIT_COMBAT (unit, action, descriptor,
-- amount, school) tells what happened to a unit, not who or what did it. So a fight is counted only while you are
-- alone (no group) and the creature is yours (not tapped by another, and you on its threat list), your weapon
-- attacks only without a pet, and a creature's blows only while it is the one enemy on you. Any value may be
-- secret: then it is left out. What the rules cannot tell apart yet: a bleed's ticks look like swings, a
-- channelled spell's ticks like several things at once. The trace shows them as they were.
local ADDON, ns = ...
local M = { RULES = 1, TIPS = 140, SPEEDS = 80, CASTS = 60, SAMPLES = 12, SPELLS = 80, MOBS = 800, PAIRS = 900, KILLS = 700, KINDS = 12,
  TRACES = 60, TRACE_LEN = 1600 }
ns.Measure = M
-- Spells a class may have though no talent and no trainer of today's game gives them: is one known?
-- (Nature's Guidance would explain a Shaman's 1% hit that no item and no talent gives.)
M.PROBE = { SHAMAN = { 16180, 16196, 16198, 20608 } }

local plain = ns.plain
local floor, min, max, abs = math.floor, math.min, math.max, math.abs

-- ---------- reading the client ----------
local function num(v)
  v = plain(v)
  if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then return v end
  return nil
end
-- A call the client may lack or refuse. Up to seven answers, each plain or nil.
local function ask(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c, d, e, f, g = pcall(fn, ...)
  if not ok then return nil end
  return plain(a), plain(b), plain(c), plain(d), plain(e), plain(f), plain(g)
end
local function index(t, k) return t[k] end
local function field(t, k)
  if type(t) ~= "table" then return nil end
  local ok, v = pcall(index, t, k)
  if ok then return plain(v) end
  return nil
end
local function r3(v)
  if type(v) ~= "number" then return false end
  return floor(v * 1000 + 0.5) / 1000
end
-- n answers as a list, false where the client gave none
local function list(n, ...)
  local out = {}
  for i = 1, n do out[i] = r3(num((select(i, ...)))) end
  return out
end
local function count(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end
local function ms(sec) return floor(sec * 1000 + 0.5) end
local function pct(share) return share and floor(share * 100 + 0.5) or "" end

-- ---------- state ----------
local db                     -- JLGDB.measure[CLASS]
local class, race, myLevel
local dual = false           -- a weapon in each hand: which one struck is not told
local tg = { ok = false, why = "-" } -- the creature you have as target
local old = {}               -- the one before (an experience line may come after you looked away)
local fight                  -- from PLAYER_REGEN_DISABLED until a moment after PLAYER_REGEN_ENABLED
local lastEnd                -- when the fight before ended
local PRE = {}               -- what happened in the seconds before a fight (the cast that begins it)
local seen = {}              -- your auras at the last look
local group = { n = 0 }      -- your weapon attacks of one moment, not yet counted: what they were shows a moment later
local prevT, prevKind        -- the moment before that, and what its first attack was
local lastSwingT             -- the last plain swing
local strike = {}            -- the last instant strike you cast: t, id, used
local shot = {}              -- the last harmful spell from afar, while it can land: t, id, wait, n, key, amt, diff
local loose = {}             -- the last thing of another school that no spell was known for
local mend = {}              -- the last spell that is no attack (a heal may follow)
local looseHeal = {}
local castRec                -- a spell with a cast time that began between two swings
local pullT                  -- when the last spell from afar with a cast time began
local speedPending = false
local foe = { t = -10, n = 0 }
local own = { t = -10, ok = true }
local threatSeen = false
local commit, settle, note, countTarget, countPlayer -- (below)

local function wanted()
  return db ~= nil and ns.db ~= nil and ns.db.settings ~= nil and ns.db.settings.measure ~= false
end
local function api()
  local d = ns.db
  if not d then return {} end
  d.api = d.api or {}
  if type(d.api.measure) ~= "table" then d.api.measure = {} end
  return d.api.measure
end
local function bump(k, n)
  local a = api()
  a[k] = (tonumber(a[k]) or 0) + (n or 1)
end
local function solo()
  if ask(IsInGroup) then return false end
  return (num((ask(GetNumGroupMembers))) or 0) == 0
end
local function clamp(d) return max(-9, min(9, d)) end
local function level()
  local l = num((ask(UnitLevel, "player")))
  if l and l > 0 then myLevel = l end
end

-- ---------- auras ----------
-- The helpful auras on you: number -> how often it is applied. Nil where the client keeps them to itself.
local function readAuras()
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and ask(C_Secrets.ShouldAurasBeSecret) == true then return nil end
  local map = {}
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i = 1, 40 do
      local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
      if not ok then return nil end
      if a == nil then break end
      a = plain(a)
      local id = num(field(a, "spellId"))
      if not id then return nil end
      local n = num(field(a, "applications")) or 0
      if n < 1 then n = num(field(a, "charges")) or 0 end
      map[id] = n >= 1 and n or 1
    end
  elseif UnitBuff then
    for i = 1, 40 do
      local ok, name, _, cnt, _, _, _, _, _, _, id = pcall(UnitBuff, "player", i)
      if not ok then return nil end
      if name == nil then break end
      id = num(id)
      if not id then return nil end
      cnt = num(cnt) or 0
      map[id] = cnt >= 1 and cnt or 1
    end
  else
    return nil
  end
  return map
end
-- Their numbers in order, as one word; "?" where they are not told.
local function auras()
  local map = readAuras()
  if not map then return "?" end
  local ids = {}
  for id in pairs(map) do ids[#ids + 1] = id end
  table.sort(ids)
  return table.concat(ids, " ", 1, min(#ids, 16))
end
local function auraCount(au)
  if type(au) ~= "string" or au == "?" then return 99 end
  local n = 0
  for _ in au:gmatch("%d+") do n = n + 1 end
  return n
end

-- ---------- the sheet ----------
local RATINGS = { { "CR_HIT_MELEE", 6 }, { "CR_HIT_RANGED", 7 }, { "CR_HIT_SPELL", 8 }, { "CR_CRIT_MELEE", 9 },
  { "CR_CRIT_RANGED", 10 }, { "CR_CRIT_SPELL", 11 }, { "CR_HASTE_MELEE", 18 }, { "CR_HASTE_RANGED", 19 },
  { "CR_HASTE_SPELL", 20 }, { "CR_EXPERTISE", 24 }, { "CR_DEFENSE_SKILL", 2 }, { "CR_DODGE", 3 }, { "CR_PARRY", 4 },
  { "CR_BLOCK", 5 } }
local function rating(i)
  local r = RATINGS[i]
  return num((ask(GetCombatRatingBonus, _G[r[1]] or r[2])))
end
-- your chance to hit as the game counts it now (what items give is a rating on this client)
local function meleeHit() return (num((ask(GetHitModifier))) or 0) + (rating(1) or 0) end
local function spellHit() return (num((ask(GetSpellHitModifier))) or num((ask(GetHitModifier))) or 0) + (rating(3) or 0) end

-- What the gear adds in sum, from the snapshot the guide has just taken (Core.lua). No item is named.
local RAW = { ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_HEALTH_REGENERATION_SHORT = "hp5",
  ITEM_MOD_CRIT_RATING_SHORT = "crit", ITEM_MOD_HIT_RATING_SHORT = "hit", ITEM_MOD_HASTE_RATING_SHORT = "haste",
  ITEM_MOD_EXPERTISE_RATING_SHORT = "exp", ITEM_MOD_DODGE_RATING_SHORT = "dodge", ITEM_MOD_PARRY_RATING_SHORT = "parry",
  ITEM_MOD_BLOCK_RATING_SHORT = "block" }
local function gearSums()
  local gear, slots = {}, 0
  local g = ns.char and ns.char.gear
  if type(g) ~= "table" then return gear, 0 end
  for _, it in pairs(g) do
    if type(it) == "table" then
      slots = slots + 1
      local raw = type(it.rawStats) == "table" and it.rawStats or {}
      local stats = type(it.stats) == "table" and it.stats or {}
      -- armor is the item's own number: the guide's reading of the tooltip leaves out what it takes for a bonus
      local armor = type(raw.RESISTANCE0_NAME) == "number" and raw.RESISTANCE0_NAME or nil
      for k, v in pairs(stats) do
        if type(v) == "number" and k ~= "wdps" and k ~= "rwdps" and not (k == "armor" and armor) then gear[k] = (gear[k] or 0) + v end
      end
      if armor then gear.armor = (gear.armor or 0) + armor end
      for k, name in pairs(RAW) do
        if type(raw[k]) == "number" and not stats[name] then gear[name] = (gear[name] or 0) + raw[k] end
      end
    end
  end
  for k, v in pairs(gear) do gear[k] = r3(v) end
  return gear, slots
end
local function weaponIn(slot)
  local it = ns.char and ns.char.gear and ns.char.gear[slot]
  if type(it) ~= "table" then return nil end
  if it.equipLoc == "INVTYPE_SHIELD" then return nil, true end
  local w = it.weapon
  if type(w) ~= "table" or type(w.speed) ~= "number" then return nil end
  return { speed = w.speed, min = w.min, max = w.max, dps = r3(w.dps), kind = type(it.subType) == "string" and it.subType or nil,
    hands = it.equipLoc == "INVTYPE_2HWEAPON" and 2 or 1 }
end
-- The main-hand weapon's own speed, if the snapshot's weapon is the one in your hand.
local function weaponSpeed()
  local it = ns.char and ns.char.gear and ns.char.gear.MainHand
  if type(it) ~= "table" or type(it.weapon) ~= "table" or type(it.weapon.speed) ~= "number" then return nil end
  local id = num((ask(GetInventoryItemID, "player", 16)))
  if id and it.id and id ~= it.id then return nil end
  return it.weapon.speed
end

-- The numbers in a text, in order, as one word: "174 198 2.5". Never the text itself.
local function numbers(text)
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", " ")
  local out = {}
  for token in text:gmatch("%d[%d,%.]*") do
    token = token:gsub(",", ""):gsub("%.+$", "")
    if #out < 16 then out[#out + 1] = token end
  end
  return table.concat(out, " ")
end
M.numbers = numbers

-- Talent ranks by the talent's spell (its name where the client gives no number), and the numbers of their texts.
local function talents()
  local ranks, tips = {}, {}
  local ok, trees = pcall(ns.talentTrees)
  if not ok or type(trees) ~= "table" then return ranks, nil end
  for _, tree in ipairs(trees) do
    for _, tal in pairs(type(tree.talents) == "table" and tree.talents or {}) do
      local rank = tonumber(tal.rank) or 0
      local key = tal.spellID or tal.name
      if rank > 0 and key then
        ranks[key] = rank
        local okT, text = pcall(ns.talentEffect, tal, rank)
        if okT and type(text) == "string" and text:find("%d") then tips[key] = numbers(text) end
      end
    end
  end
  return ranks, next(tips) and tips or nil
end

-- The spells in the spellbook by number (not the ones still to learn).
local function bookSpells()
  local ids = {}
  local SB = C_SpellBook
  if not (SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo) then return ids end
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  local SPELL = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
  for line = 1, num((ask(SB.GetNumSpellBookSkillLines))) or 0 do
    local info = ask(SB.GetSpellBookSkillLineInfo, line)
    local offset, n = num(field(info, "itemIndexOffset")), num(field(info, "numSpellBookItems"))
    if offset and n then
      for i = offset + 1, offset + n do
        local item = ask(SB.GetSpellBookItemInfo, i, bank)
        if field(item, "itemType") == SPELL then
          local id = num(field(item, "spellID")) or num(field(item, "actionID"))
          if id and #ids < 400 then ids[#ids + 1] = id end
        end
      end
    end
  end
  return ids
end

-- What a spell is, as the client has it for you now: cast time, range, name.
local function spellFacts(id)
  local info = C_Spell and C_Spell.GetSpellInfo and ask(C_Spell.GetSpellInfo, id)
  if type(info) == "table" then
    return num(field(info, "castTime")), num(field(info, "maxRange")), field(info, "name")
  elseif GetSpellInfo then
    local name, _, _, castTime, _, range = ask(GetSpellInfo, id)
    return num(castTime), num(range), name
  end
end
-- "cost|cast time|range|cooldown|global cooldown", empty where the client says nothing; nil if it says nothing at all
local function spellMeta(id)
  local castTime, range = spellFacts(id)
  local cost
  local costs = (C_Spell and C_Spell.GetSpellPowerCost and ask(C_Spell.GetSpellPowerCost, id)) or ask(GetSpellPowerCost, id)
  if type(costs) == "table" then cost = num(field(field(costs, 1), "cost")) end
  local cd, gcd = ask(GetSpellBaseCooldown, id)
  cd, gcd = num(cd), num(gcd)
  if not (cost or castTime or range or cd) then return nil end
  return (cost or "") .. "|" .. (castTime or "") .. "|" .. (range or "") .. "|" .. (cd or "") .. "|" .. (gcd or "")
end

-- The numbers in the spells' texts as the client shows them now, and what each spell costs. The third answer: how
-- many texts were not there yet (the client loads them when asked; the next look fills them in).
local function spellTips(ids)
  local get = (C_Spell and C_Spell.GetSpellDescription) or GetSpellDescription
  local tips, meta, n, empty = {}, {}, 0, 0
  for _, id in ipairs(ids) do
    if n >= M.TIPS then break end
    n = n + 1
    meta[id] = spellMeta(id)
    if type(get) == "function" then
      local text = ask(get, id)
      if type(text) == "string" and text:find("%d") then
        tips[id] = numbers(text)
      elseif type(text) ~= "string" or text == "" then
        empty = empty + 1
        if C_Spell and C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, id) end
      end
    end
  end
  local a = api()
  a.tips, a.tipsEmpty = type(get) == "function" and count(tips) or "none", empty
  return next(tips) and tips or nil, next(meta) and meta or nil, empty > 0 and empty or nil
end

function M.readSheet()
  local s = { lv = myLevel, race = race }
  s.form = num((ask(GetShapeshiftForm))) or 0
  local st = {}
  for i = 1, 5 do
    local a, b, c, d = ask(UnitStat, "player", i)
    st[#st + 1] = r3(num(a)); st[#st + 1] = r3(num(b)); st[#st + 1] = r3(num(c)); st[#st + 1] = r3(num(d))
  end
  s.st = st
  s.ap = list(3, ask(UnitAttackPower, "player"))
  s.rap = list(3, ask(UnitRangedAttackPower, "player"))
  s.ar = list(5, ask(UnitArmor, "player"))
  local res = {}
  for i = 2, 6 do
    local _, total = ask(UnitResistance, "player", i)
    res[#res + 1] = r3(num(total))
  end
  s.res = res
  s.hp = num((ask(UnitHealthMax, "player"))) or false
  s.pt = num((ask(UnitPowerType, "player"))) or 0
  s.mp = num((ask(UnitPowerMax, "player", 0))) or false
  s.crit = r3(num((ask(GetCritChance))))
  s.rcrit = r3(num((ask(GetRangedCritChance))))
  local sc, sp = {}, {}
  for school = 2, 7 do
    sc[#sc + 1] = r3(num((ask(GetSpellCritChance, school))))
    sp[#sp + 1] = r3(num((ask(GetSpellBonusDamage, school))))
  end
  s.scrit, s.sp = sc, sp
  s.heal = r3(num((ask(GetSpellBonusHealing))))
  -- the part of the crit chance the game puts down to Agility and to Intellect
  s.cagi = r3(num((ask(GetCritChanceFromAgility, "player"))))
  s.cint = r3(num((ask(GetSpellCritChanceFromIntellect, "player"))))
  s.dodge = r3(num((ask(GetDodgeChance))))
  s.parry = r3(num((ask(GetParryChance))))
  s.block = r3(num((ask(GetBlockChance))))
  s.bval = r3(num((ask(GetShieldBlock))))
  s.hit = r3(num((ask(GetHitModifier))))
  s.rhit = r3(num((ask(GetRangedHitModifier))))
  s.shit = r3(num((ask(GetSpellHitModifier))))
  s.cr = {}
  for i, r in ipairs(RATINGS) do
    local v = rating(i)
    if v and v ~= 0 then s.cr[r[2]] = r3(v) end
  end
  s.def = list(2, ask(UnitDefense, "player"))
  s.as = list(2, ask(UnitAttackSpeed, "player"))
  s.dmg = list(7, ask(UnitDamage, "player"))
  s.rd = list(6, ask(UnitRangedDamage, "player"))
  s.regen = list(2, ask(GetManaRegen))
  s.pregen = list(2, ask(GetPowerRegen))
  s.exp = list(2, ask(GetExpertise))
  s.haste = r3(num((ask(GetHaste))))
  s.mhaste = r3(num((ask(GetMeleeHaste))))
  s.shaste = r3(num((ask(UnitSpellHaste, "player"))))
  -- single answers, where the client has the question: the game's own word on a rule
  local x = {}
  local function put(k, v)
    v = num(v)
    if v then x[k] = r3(v) end
  end
  put("apstr", (ask(GetAttackPowerForStat, 1, st[2] or 0))) -- attack power from Strength, from Agility
  put("apagi", (ask(GetAttackPowerForStat, 2, st[6] or 0)))
  put("hpsta", (ask(UnitHPPerStamina, "player")))
  put("mrspi", (ask(GetUnitManaRegenRateFromSpirit, "player")))
  put("hrspi", (ask(GetUnitHealthRegenRateFromSpirit, "player")))
  put("xpmax", (ask(UnitXPMax, "player")))                   -- the experience this level takes
  put("pen", (ask(GetSpellPenetration)))
  put("ilvl", (ask(GetAverageItemLevel)))
  local reduce = (C_PaperDollInfo and C_PaperDollInfo.GetArmorEffectiveness) or PaperDollFrame_GetArmorReduction
  if s.ar[2] and myLevel then
    put("ared", (ask(reduce, s.ar[2], myLevel)))             -- what your armor takes off a blow at your level, and 3 up
    put("ared3", (ask(reduce, s.ar[2], myLevel + 3)))
  end
  s.x = x
  s.gear, s.slots = gearSums()
  local shield
  s.wpn = weaponIn("MainHand") or false
  s.oh, shield = weaponIn("SecondaryHand")
  s.oh, s.shield = s.oh or false, shield or false
  s.rng = weaponIn("Ranged") or false
  s.tal, s.ttips = talents()
  s.au = auras()
  return s
end

-- Two sheets are the same when nothing a rule could be read from has moved.
local function sig(s)
  local t = { s.form or 0, s.hp or 0, s.mp or 0, s.au or "", s.crit or 0, s.dodge or 0, s.heal or 0 }
  for i = 2, 20, 4 do t[#t + 1] = s.st[i] or 0 end
  t[#t + 1] = s.ap[1] or 0; t[#t + 1] = s.ap[2] or 0; t[#t + 1] = s.ar[2] or 0; t[#t + 1] = s.as[1] or 0
  for i = 1, 6 do t[#t + 1] = s.sp[i] or 0 end
  local n = 0
  for k, v in pairs(s.tal or {}) do n = n + v * (type(k) == "number" and (k % 9973) or #k) end
  t[#t + 1] = n
  return table.concat(t, "|")
end
-- The spells' texts and costs of a sheet. A level's later sheet keeps only what differs from its first.
local LEAN = { "tips", "sm", "ttips" }
local function fillTips(s, ids, first)
  s.tips, s.sm, s.tipsLeft = spellTips(ids)
  if not first or first == s then return end
  for _, k in ipairs(LEAN) do
    local mine, theirs = s[k], first[k]
    if type(mine) == "table" and type(theirs) == "table" then
      for id, v in pairs(mine) do
        if theirs[id] == v then mine[id] = nil end
      end
      if next(mine) == nil then s[k] = nil end
    end
  end
end

local function speedNow()
  speedPending = false
  if not wanted() then return end
  local speed = weaponSpeed()
  local shown = num((ask(UnitAttackSpeed, "player")))
  if not (speed and shown and speed > 0 and shown > 0) then return end
  local key = (myLevel or 0) .. "|" .. (num((ask(GetShapeshiftForm))) or 0) .. "|" .. floor(speed / shown * 1000 + 0.5) .. "|" .. auras()
  local t = db.speed
  if t[key] then t[key] = t[key] + 1
  elseif count(t) < M.SPEEDS then t[key] = 1 end
  bump("speed")
end
-- The speed is read a moment after it changed, when the aura that changed it is in the list.
local function speedSoon()
  if not wanted() then return end
  local shown = num((ask(UnitAttackSpeed, "player")))
  if shown and fight then note(GetTime(), "a" .. ms(shown)) end
  if speedPending then return end
  speedPending = true
  ns.after(0.3, speedNow)
end

function M.sheet()
  if not wanted() then return end
  if ask(InCombatLockdown) or ask(UnitAffectingCombat, "player") then return end
  if ask(UnitIsDeadOrGhost, "player") then return end
  level()
  if not myLevel then return end
  commit(); settle()
  local s = M.readSheet()
  if not s.st[2] or (s.hp or 0) <= 0 then return end -- a client that tells nothing (the blanks of a logout)
  local _, off = ask(UnitAttackSpeed, "player")
  dual = type(off) == "number" and off > 0
  local ids = bookSpells()
  for _, id in ipairs(ids) do
    if db.known[id] == nil then db.known[id] = myLevel end
  end
  for _, id in ipairs(M.PROBE[class] or {}) do
    if db.known[id] == nil and (ask(IsPlayerSpell, id) or ask(IsSpellKnown, id)) then db.known[id] = myLevel end
  end
  local slot = db.sheets[myLevel]
  if not slot then slot = {}; db.sheets[myLevel] = slot end
  local now = sig(s)
  local same = (slot.last and sig(slot.last) == now and slot.last) or (slot.first and sig(slot.first) == now and slot.first) or nil
  if same then
    if same.tipsLeft then fillTips(same, ids, slot.first) end
  elseif not slot.first then
    fillTips(s, ids)
    slot.first = s
    bump("sheets")
  elseif not slot.last or auraCount(s.au) <= auraCount(slot.last.au) then
    -- the level's latest; one with more auras up than the one kept tells less, so it is passed over
    fillTips(s, ids, slot.first)
    slot.last = s
    bump("sheets")
  end
  api().auras = s.au == "?" and "hidden" or "read"
  speedNow()
end

-- ---------- counting ----------
local function bucket(t, key)
  local b = t[key]
  if not b then b = { n = 0, k = {} }; t[key] = b end
  return b
end
-- One more outcome in a bucket: { times, sum, least, most, times with a promise, their sum, the promise's sum,
-- times an amount was told }.
local function tally(b, key, amt, want)
  b.n = b.n + 1
  local k = b.k[key]
  if not k then
    if count(b.k) >= M.KINDS then return end
    k = { 0, 0, false, false, 0, 0, 0, 0 }
    b.k[key] = k
  end
  k[1] = k[1] + 1
  if amt and amt > 0 then
    k[8] = k[8] + 1 -- (an amount the client keeps to itself counts as a time, not as a size)
    k[2] = k[2] + amt
    if not k[3] or amt < k[3] then k[3] = amt end
    if not k[4] or amt > k[4] then k[4] = amt end
    if want then k[5], k[6], k[7] = k[5] + 1, k[6] + amt, r3(k[7] + want) end
  end
end
-- The outcome as one word: "WOUND", "WOUND/CRITICAL", "MISS". Only what looks like the game's own words.
local KEYS = {}
local function keyOf(action, how)
  if type(action) ~= "string" or #action > 20 or not action:find("^[%u_]+$") then return nil end
  if type(how) ~= "string" or #how > 20 or not how:find("^[%u_]+$") then how = "" end
  local t = KEYS[action]
  if not t then t = {}; KEYS[action] = t end
  local k = t[how]
  if not k then k = how ~= "" and (action .. "/" .. how) or action; t[how] = k end
  return k, how
end
-- The same in the trace: "W", "Wc", "M".
local ABBR = { WOUND = "W", MISS = "M", DODGE = "D", PARRY = "Y", BLOCK = "B", RESIST = "R", IMMUNE = "I", DEFLECT = "F",
  ABSORB = "A", REFLECT = "L", EVADE = "V", HEAL = "H", ENERGIZE = "E", CRITICAL = "c", GLANCING = "g", CRUSHING = "u" }
local function short(action, how)
  local a = ABBR[action] or action:lower()
  if how == "" then return a end
  return a .. (ABBR[how] or ("." .. how:lower()))
end
local NOT_A_HIT = { HEAL = true, ENERGIZE = true }
local WEAPON_ONLY = { DODGE = true, PARRY = true, BLOCK = true, DEFLECT = true }

-- What is known of a spell: does it strike from where you stand ("melee") or from afar ("far"), has it a cast
-- time, is it no attack at all (heal).
local SPELLS = {}
local function spellKind(id)
  local k = SPELLS[id]
  if k then return k end
  local castTime, range, name = spellFacts(id)
  local harm
  if C_Spell and C_Spell.IsSpellHarmful then
    harm = ask(C_Spell.IsSpellHarmful, id)
  elseif IsHarmfulSpell and type(name) == "string" then
    harm = ask(IsHarmfulSpell, name)
  end
  k = { kind = false, instant = (castTime or 0) <= 0, heal = harm == false }
  if range and harm ~= false then k.kind = range <= 5 and "melee" or "far" end
  SPELLS[id] = k
  return k
end

-- ---------- fights, and the last of them as they went ----------
local function targetCode()
  if not tg.ok then return ">" .. tg.why end
  return ">" .. tg.lvl .. (tg.elite and "e" or "n")
end
-- One more thing in the trace: "<ms since the fight began><what>". Before a fight it waits a few seconds, in
-- case a fight begins with it (hit: something that happened to the target or to you; the game may tell of the
-- first blow before it tells that the fight is on, so such a thing waits with all it said).
note = function(t, code, hit)
  local f = fight
  if not f then
    while PRE[1] and (t - PRE[1][1] > 4 or #PRE >= 12) do table.remove(PRE, 1) end
    PRE[#PRE + 1] = { t, code, hit }
    return
  end
  if hit then f.events = f.events + 1 end
  if not f.solo or f.full then return end
  f.len = f.len + #code + 6
  if f.len > M.TRACE_LEN then f.full = true; f.tr[#f.tr + 1] = "+"; return end
  f.tr[#f.tr + 1] = ms(t - f.t0) .. code
end
local function gap(sec)
  local g = db.gaps[myLevel]
  if not g then g = { 0, 0, 0, 0, 0, 0, 0 }; db.gaps[myLevel] = g end
  -- under 5, 10, 20, 40, 90 seconds, longer; and the seconds of all but the longer ones
  local i = sec < 5 and 1 or sec < 10 and 2 or sec < 20 and 3 or sec < 40 and 4 or sec < 90 and 5 or 6
  g[i] = g[i] + 1
  if i < 6 then g[7] = r3(g[7] + sec) end
end
-- Auras that came, changed or went since the last look: "u16257*3", "d16257".
local function auraNote(t)
  local f = fight
  if not (f and f.solo) or f.full then return end
  local now = readAuras()
  if not now then return end
  for id, n in pairs(now) do
    if seen[id] ~= n then note(t, "u" .. id .. (n > 1 and ("*" .. n) or "")) end
  end
  for id in pairs(seen) do
    if now[id] == nil then note(t, "d" .. id) end
  end
  seen = now
end
local function share(unit, power)
  local have, most
  if power then have, most = num((ask(UnitPower, unit, 0))), num((ask(UnitPowerMax, unit, 0)))
  else have, most = num((ask(UnitHealth, unit))), num((ask(UnitHealthMax, unit))) end
  if have and most and most > 0 then return have / most end
  return nil
end

local function fightClose(t)
  local f = fight
  if not f then return end
  commit(); settle()
  fight = nil
  lastEnd = f.ending or t
  if not (f.solo and db and wanted()) then return end
  local hp, mp = f.hp1, f.mp1
  if f.ending == nil then hp, mp = share("player"), share("player", true) end
  if f.kills == 1 and f.pair and f.t1 then
    -- a fight with one kill: { fights, seconds, fights with both readings, health lost, mana spent } (shares of the whole)
    local k = db.kills[f.pair]
    if not k and count(db.kills) < M.PAIRS then k = { 0, 0, 0, 0, 0 }; db.kills[f.pair] = k end
    if k then
      k[1], k[2] = k[1] + 1, r3(k[2] + max(0, f.t1 - f.tk))
      if f.hp and hp then
        k[3], k[4] = k[3] + 1, r3(k[4] + (f.hp - hp))
        if f.mp and mp then k[5] = r3(k[5] + (f.mp - mp)) end
      end
    end
  end
  if f.events > 0 then
    f.tr[#f.tr + 1] = ms(lastEnd - f.t0) .. "e" .. pct(hp) .. "/" .. pct(mp)
    local ring = db.trace
    ring[#ring + 1] = f.head .. " " .. table.concat(f.tr, " ")
    while #ring > M.TRACES do table.remove(ring, 1) end
    bump("traces")
  end
end
local function fightOpen(t)
  local t0 = t
  for i = 1, #PRE do
    if t - PRE[i][1] <= 4 then t0 = min(t0, PRE[i][1]); break end
  end
  local f = { t0 = t0, tk = t, last = t, kills = 0, events = 0, solo = solo() and myLevel ~= nil, hp = share("player"),
    mp = share("player", true), tr = {}, len = 0 }
  if pullT and t - pullT < 4 then f.tk = pullT end -- a fight begun with a spell begins with its cast
  fight = f
  if f.solo then
    if lastEnd and f.tk > lastEnd then gap(f.tk - lastEnd) end
    local speed, off = ask(UnitAttackSpeed, "player")
    dual = type(off) == "number" and off > 0
    -- your level | the weapon's speed as shown | a weapon in each hand | a pet | health and mana in hundredths
    f.head = myLevel .. "|" .. (type(speed) == "number" and ms(speed) or 0) .. "|" .. (dual and 1 or 0) .. "|" ..
      (ask(UnitExists, "pet") and 1 or 0) .. "|" .. pct(f.hp) .. "|" .. pct(f.mp)
    note(t0, targetCode())
    seen = {}
    auraNote(t0)
  end
  local pre = PRE
  PRE = {}
  if shot.id then shot.fought = true end
  if f.solo then
    for i = 1, #pre do
      local p = pre[i]
      if t - p[1] <= 4 then note(p[1], p[2], p[3]) end
    end
    for i = 1, #pre do
      local p = pre[i]
      if p[4] and t - p[1] <= 1.5 then
        if p[4] == "T" then countTarget(f, p[1], p[5], p[6], p[7], p[8]) else countPlayer(f, p[1], p[5], p[6], p[7], p[8]) end
      end
    end
  end
  return f
end
local function fightBegin()
  if not wanted() then return end
  local t = GetTime()
  if fight then fightClose(fight.ending or t) end -- the next fight follows at once
  fightOpen(t)
end
local function fightEnding()
  local f = fight
  if not f or f.ending then return end
  -- the kill's last words (its experience) may come a moment later, so the fight is closed in a second
  f.ending, f.hp1, f.mp1 = GetTime(), share("player"), share("player", true)
  ns.after(1, function() if fight == f then fightClose(f.ending) end end)
end
-- The fight this moment belongs to, if one is on.
local function during(t)
  local f = fight
  if not f then return nil end
  if f.ending and t - f.ending > 1 then fightClose(f.ending); return nil end
  if not f.ending and t - f.last > 60 and not ask(UnitAffectingCombat, "player") then fightClose(f.last); return nil end
  f.last = t
  return f
end

-- ---------- your weapon ----------
-- A plain swing happened at ts: the cast it stands beside, if any.
local function swingAt(ts)
  local c = castRec
  if c then
    if not c.t1 or ts < c.t1 then
      if ts > c.t0 then c.during = c.during + 1 end
    else
      local after = ts - c.t1
      if after <= c.speed * 2.5 then
        local ring = db.casts
        -- since the swing before | the cast | swings during it | until the next swing | the weapon's speed, in ms
        ring[#ring + 1] = ms(c.since) .. "|" .. ms(c.t1 - c.t0) .. "|" .. c.during .. "|" .. ms(after) .. "|" .. ms(c.speed)
        while #ring > M.CASTS do table.remove(ring, 1) end
        bump("casts")
      end
      castRec = nil
    end
  end
  lastSwingT = ts
end
-- What the sheet promises for a weapon attack: the middle of its damage range (a hunter's is the ranged one).
local function wantNow()
  if dual then return nil end
  local lo, hi
  if class == "HUNTER" then
    local _, a, b = ask(UnitRangedDamage, "player")
    lo, hi = a, b
  else
    lo, hi = ask(UnitDamage, "player")
  end
  if type(lo) == "number" and type(hi) == "number" and hi > 0 then return (lo + hi) / 2 end
  return nil
end
-- The weapon attacks of one moment are counted. The first of them is an instant strike if you cast one at that
-- moment, a plain swing if nothing came just before it, and else something nobody can name (y). What came with
-- it in the same moment is an extra attack (x). nextT: when the next weapon attack came, if that is why.
commit = function(nextT)
  local n = group.n
  if n == 0 then return end
  group.n = 0
  if not db then return end
  local t = group.t
  local first, id
  if strike.id and not strike.used and abs(t - strike.t) <= 0.12
    and not (nextT and abs(nextT - strike.t) < abs(t - strike.t)) then
    first, id, strike.used = "a", strike.id, true
  elseif prevT and t - prevT <= 0.3 then
    first = "y"
    if prevKind ~= "s" or dual then
      -- a swing, or something that came with the strike before it: no swing is timed from here
      lastSwingT = nil
      if castRec and castRec.t1 then castRec = nil end
    end
  else
    first = "s"
  end
  for i = 1, n do
    local e = group[i]
    local kind = i == 1 and first or "x"
    local o = db.out[e.diff]
    if not o then o = {}; db.out[e.diff] = o end
    local b
    if kind == "a" then
      o.a = o.a or {}
      b = bucket(o.a, (o.a[id] or count(o.a) < 40) and id or 0)
    else
      b = bucket(o, kind)
    end
    tally(b, e.key, e.amt, e.want)
    -- your chance to hit and to crit at each of them, in sum: what the outcomes are measured against
    if e.hit and e.crit then
      local c = b.c
      if not c then c = { 0, 0, 0 }; b.c = c end
      c[1], c[2], c[3] = c[1] + 1, r3(c[2] + e.hit), r3(c[3] + e.crit)
    end
    if kind == "s" then
      swingAt(t)
      if e.key == "WOUND" and e.want and e.amt and e.amt > 0 and not e.elite then
        local pair = myLevel .. ":" .. e.lvl -- (armor takes off by the attacker's level, so both levels)
        local a = db.arm[pair]
        if not a then a = { 0, 0, 0 }; db.arm[pair] = a end
        a[1], a[2], a[3] = a[1] + 1, a[2] + e.amt, r3(a[3] + e.want)
      end
    end
  end
  prevT, prevKind = t, first
end
local function hold(t, key, amt, diff)
  local n = group.n + 1
  local e = group[n]
  if not e then e = {}; group[n] = e end
  group.n, group.t = n, t
  e.key, e.amt, e.diff, e.lvl, e.elite = key, amt, diff, tg.lvl, tg.elite
  e.want, e.hit, e.crit = wantNow(), meleeHit(), num((ask(GetCritChance)))
end

-- ---------- your spells ----------
-- What a spell did, by spell and your level: how often, and the first few amounts as they came (v plain, c
-- critical), o another outcome, z nothing at all, q several things at once.
local function sample(id, kind, amt)
  if not myLevel then return end
  local d = db.dmg[id]
  if not d then
    if count(db.dmg) >= M.SPELLS then return end
    d = {}; db.dmg[id] = d
  end
  local e = d[myLevel]
  if not e then e = { n = 0 }; d[myLevel] = e end
  e.n = e.n + 1
  if (kind == "v" or kind == "c") and amt and amt > 0 then
    local nk, sk = kind .. "n", kind .. "s"
    e[nk] = (e[nk] or 0) + 1
    e[sk] = (e[sk] or 0) + amt
    if e[nk] <= M.SAMPLES then e[kind] = (e[kind] and (e[kind] .. " ") or "") .. floor(amt + 0.5) end
  else
    if kind == "v" or kind == "c" then kind = "o" end
    e[kind] = (e[kind] or 0) + 1
  end
end
local KIND = { WOUND = "v", ["WOUND/CRITICAL"] = "c", NONE = "z", MIXED = "q" }
local function credit(id, diff, key, amt)
  local by = db.cast[diff]
  if not by then by = {}; db.cast[diff] = by end
  local c = bucket(by, (by[id] or count(by) < 40) and id or 0)
  tally(c, key, amt)
  local cc = c.c
  if not cc then cc = { 0, 0 }; c.c = cc end
  cc[1], cc[2] = cc[1] + 1, r3(cc[2] + spellHit()) -- your chance to hit with a spell at each of them, in sum
  sample(id, KIND[key] or "o", amt)
end
-- The spell that was on its way is counted: by the one thing that happened to the target while it could land.
-- Cut short with nothing seen (another spell cast, another target), it tells nothing.
settle = function()
  local id = shot.id
  if not id then return end
  shot.id = nil
  if not db or not shot.fought then return end -- cast at something no fight came of
  if shot.n == 1 then credit(id, shot.diff, shot.key, shot.amt)
  elseif shot.n > 1 then credit(id, shot.diff, "MIXED")
  elseif GetTime() - shot.t >= shot.wait then credit(id, shot.diff, "NONE") end
end

-- ---------- whose fight ----------
local PLATE, PLATE_TARGET = {}, {}
for i = 1, 40 do PLATE[i] = "nameplate" .. i; PLATE_TARGET[i] = "nameplate" .. i .. "target" end
-- How many creatures are on you (of those whose name plates are shown).
local function foes(t)
  if t - foe.t < 0.5 then return foe.n end
  local n = 0
  for i = 1, 40 do
    local u = PLATE[i]
    if ask(UnitExists, u) and ask(UnitAffectingCombat, u) and ask(UnitIsUnit, PLATE_TARGET[i], "player") then n = n + 1 end
  end
  foe.t, foe.n = t, n
  return n
end
-- Is the target's fight yours: not another's kill, and you on its threat list (once the client has shown it
-- tells). The list may come a moment after the first blow, so in a fight's first two seconds it is not asked;
-- an answer the client keeps to itself is no answer.
local function mine(t, f)
  if t - own.t < 0.3 then return own.ok end
  own.t, own.ok = t, true
  if ask(UnitIsTapDenied, "target") == true then
    own.ok = false
    bump("denied")
  elseif UnitThreatSituation then
    local ok, s = pcall(UnitThreatSituation, "player", "target")
    if not ok or (issecretvalue and issecretvalue(s)) then
      if ok then api().threat = api().threat or "secret" end
    elseif s ~= nil then
      if not threatSeen then threatSeen = true; api().threat = "works" end
    elseif threatSeen and t - f.t0 > 2 then
      own.ok = false
      bump("nothreat")
    end
  end
  return own.ok
end

-- ---------- what happens to the target, and to you ----------
local function onTarget(_, action, how, amount, school)
  if not wanted() or not myLevel then return end
  action = plain(action)
  local key
  key, how = keyOf(action, plain(how))
  if not key then bump("odd"); return end
  if not solo() then return end
  local t = GetTime()
  local amt = num(amount)
  school = num(school)
  if amt == nil and issecretvalue and issecretvalue(amount) then bump("secret") end
  local f = during(t)
  note(t, "T" .. short(action, how) .. ":" .. (amt and floor(amt + 0.5) or "?") .. ":" .. (school or ""), true)
  if f then
    countTarget(f, t, action, key, amt, school)
  else
    local p = PRE[#PRE]
    p[4], p[5], p[6], p[7], p[8] = "T", action, key, amt, school
  end
end
countTarget = function(f, t, action, key, amt, school)
  if not f.solo or NOT_A_HIT[action] or not tg.ok then return end
  if not mine(t, f) then
    shot.id = nil -- somebody else's creature: a spell on its way tells nothing either
    return
  end
  bump("target")
  local diff = clamp(tg.lvl - myLevel)
  local open = shot.id ~= nil and t - shot.t <= shot.wait
  local weapon = school == 1 or ((school == nil or school == 0) and (WEAPON_ONLY[action] or (action == "MISS" and not open)))
  if weapon then
    if ask(UnitExists, "pet") then return end -- its bite or yours: nobody says
    if group.n > 0 and t - group.t > 0.001 then commit(t) end
    if group.n < 8 then hold(t, key, amt, diff) end
    return
  end
  local o = db.out[diff]
  if not o then o = {}; db.out[diff] = o end
  o.m = o.m or {}
  tally(bucket(o.m, school or 0), key, amt)
  if open then
    shot.n = shot.n + 1
    if shot.n == 1 then shot.key, shot.amt = key, amt end
  else
    settle()
    loose.t, loose.key, loose.amt = t, key, amt
  end
end

local function onPlayer(_, action, how, amount, school)
  if not wanted() or not myLevel then return end
  action = plain(action)
  local key
  key, how = keyOf(action, plain(how))
  if not key then bump("odd"); return end
  if not solo() then return end
  local t = GetTime()
  local amt = num(amount)
  school = num(school)
  local f = during(t)
  if f or not NOT_A_HIT[action] then
    note(t, "P" .. short(action, how) .. ":" .. (amt and floor(amt + 0.5) or "?") .. ":" .. (school or ""), true)
  end
  if action == "HEAL" then
    -- a heal on yourself, right after a spell that is no attack: what that spell heals for
    if amt and amt > 0 then
      local kind = how == "CRITICAL" and "c" or "v"
      if mend.id and t - mend.t <= 0.5 then
        local id = mend.id
        mend.id = nil
        sample(id, kind, amt)
      else
        looseHeal.t, looseHeal.kind, looseHeal.amt = t, kind, amt
      end
    end
    return
  end
  if f then
    countPlayer(f, t, action, key, amt, school)
  elseif not NOT_A_HIT[action] then
    local p = PRE[#PRE]
    p[4], p[5], p[6], p[7], p[8] = "P", action, key, amt, school
  end
end
countPlayer = function(f, t, action, key, amt, school)
  if not f.solo or NOT_A_HIT[action] or not tg.ok then return end
  bump("player")
  local diff = clamp(tg.lvl - myLevel)
  local i = db.inc[diff]
  if not i then i = {}; db.inc[diff] = i end
  local n = foes(t)
  if n ~= f.foes then
    if n > 1 or f.crowd then note(t, "k" .. n) end
    f.foes, f.crowd = n, f.crowd or n > 1
  end
  if school == 1 or ((school == nil or school == 0) and action ~= "RESIST") then
    if n > 1 or ask(UnitIsUnit, "targettarget", "player") == false then
      tally(bucket(i, "c"), key, amt) -- more than one on you, or not the one you look at: whose blow it was is not told
      return
    end
    tally(bucket(i, "p"), key, amt)
    if key == "WOUND" and amt and amt > 0 then
      -- a creature's plain hits by its level: { times, sum, least, most, times with your armor, its sum }
      local hk = tg.lvl .. (tg.elite and "e" or "")
      local h = db.hurt[hk]
      if not h then h = { 0, 0, false, false, 0, 0 }; db.hurt[hk] = h end
      h[1], h[2] = h[1] + 1, h[2] + amt
      if not h[3] or amt < h[3] then h[3] = amt end
      if not h[4] or amt > h[4] then h[4] = amt end
      local _, armor = ask(UnitArmor, "player")
      if type(armor) == "number" then h[5], h[6] = h[5] + 1, h[6] + armor end
    end
  else
    i.m = i.m or {}
    tally(bucket(i.m, school or 0), key, amt)
  end
end

-- ---------- casts ----------
local AUTO = { [6603] = true } -- Auto Attack
local function castStart(_, b, c, d, e)
  if not wanted() then return end
  local t = GetTime()
  commit()
  castRec = nil
  local id = num(c) or num(e)
  if not id then return end
  note(t, "s" .. id)
  if spellKind(id).kind == "far" then pullT = t end
  local speed = num((ask(UnitAttackSpeed, "player")))
  if not dual and speed and speed > 0 and lastSwingT and t - lastSwingT <= speed * 1.2 then
    castRec = { id = id, t0 = t, since = t - lastSwingT, during = 0, speed = speed }
  end
end
local function castDone(_, b, c, d, e)
  if not wanted() then return end
  local id = num(c) or num(e)
  if not id then return end
  local t = GetTime()
  note(t, "c" .. id)
  local k = spellKind(id)
  if AUTO[id] then
    -- the game's own attack, told as a spell where it is told at all: the swing it brings is a swing
  elseif k.kind == "melee" and k.instant then
    strike.t, strike.id, strike.used = t, id, false
  elseif k.kind == "far" then
    settle()
    if tg.ok and myLevel then
      shot.id, shot.t, shot.wait, shot.n, shot.diff = id, t, k.instant and 0.5 or 1.6, 0, clamp(tg.lvl - myLevel)
      shot.fought = fight ~= nil
      if loose.t and t - loose.t <= 0.05 then
        -- an instant spell whose hit the game told of a moment before the cast itself
        shot.n, shot.key, shot.amt = 1, loose.key, loose.amt
      end
    end
    loose.t = nil
  elseif k.heal then
    if looseHeal.t and t - looseHeal.t <= 0.05 then
      looseHeal.t = nil
      sample(id, looseHeal.kind, looseHeal.amt)
    else
      mend.t, mend.id = t, id
    end
  end
  if castRec and castRec.id == id and not castRec.t1 then
    if t - castRec.t0 >= 0.4 then castRec.t1 = t else castRec = nil end
  end
end
local function castBroken(_, b, c, d, e)
  if not wanted() then return end
  local id = num(c) or num(e)
  if id then note(GetTime(), "f" .. id) end
  if castRec and not castRec.t1 and (id == nil or id == castRec.id) then castRec = nil end
end
local function channel(code, c, e)
  if not wanted() then return end
  local id = num(c) or num(e)
  if id then note(GetTime(), code .. id) end
end

-- ---------- the target, kills ----------
local function retarget()
  commit(); settle()
  if tg.ok then old.name, old.lvl, old.elite, old.kind, old.life = tg.name, tg.lvl, tg.elite, tg.kind, tg.life end
  tg.ok, tg.why, tg.name, tg.died, tg.life = false, "-", nil, nil, nil
  loose.t, own.t = nil, -10
  if not wanted() then return end
  if ask(UnitExists, "target") then
    if ask(UnitIsPlayer, "target") or ask(UnitPlayerControlled, "target") then
      tg.why = "p"
    elseif UnitCanAttack and not ask(UnitCanAttack, "player", "target") then
      tg.why = "-"
    else
      local lvl = num((ask(UnitLevel, "target")))
      if not lvl or lvl < 1 then
        tg.why = "?" -- a skull: its level is not told
      else
        local kind = ask(UnitClassification, "target")
        tg.ok, tg.lvl = true, lvl
        tg.elite = kind == "elite" or kind == "rareelite" or kind == "worldboss"
        tg.kind = kind == "worldboss" and "b" or tg.elite and "e" or kind == "rare" and "r" or ""
        tg.life = {} -- (what is known of this one's death)
        tg.name = ask(UnitName, "target") -- in memory only: whose death an experience line tells of
        local id = ns.unitId("target")
        local hp = num((ask(UnitHealthMax, "target")))
        if id and hp and hp > 0 then
          local key = id .. ":" .. lvl
          if not db.mobs[key] and count(db.mobs) < M.MOBS then
            -- health | kind | attack speed | kind of power | its most
            db.mobs[key] = hp .. "|" .. (type(kind) == "string" and kind:sub(1, 12) or "?") .. "|" ..
              (r3(num((ask(UnitAttackSpeed, "target")))) or 0) .. "|" .. (num((ask(UnitPowerType, "target"))) or -1) .. "|" ..
              (num((ask(UnitPowerMax, "target"))) or 0)
          end
        end
      end
    end
  end
  if fight then note(GetTime(), targetCode()) end
end

-- ---------- experience for a kill ----------
-- The client's own lines for it, in its own language (its global strings): what you gain, and in brackets what of it is a bonus or was taken off, for
-- being rested (or tired), for the group, for a raid. Which words stand for what is never guessed: a bracket no string of the client's explains is
-- kept as its numbers alone.
local KINDS = { "EXHAUSTION1", "EXHAUSTION2", "EXHAUSTION3", "EXHAUSTION4", "EXHAUSTION5", "FIRSTPERSON" }
local lines
-- a string of the client's as a pattern, and which capture holds which of its arguments ("%2$d" as well)
local function pattern(s, open)
  local at, n = {}, 0
  if open then s = s:gsub("%.$", "") end
  s = s:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%(%d?)%%?%$?([sd])", function(i, kind)
    n = n + 1
    i = tonumber(i) or n
    at[i] = n
    return kind == "d" and "(%d[%d%.,]*)" or i == 1 and "(.+)" or "(.-)"
  end)
  return "^" .. s .. (open and "(.*)$" or "$"), at, n
end
local function build()
  lines = {}
  local function add(text, rested, more, open)
    local pat, at, n = pattern(text, open)
    if at[1] and at[2] then lines[#lines + 1] = { pat = pat, at = at, rested = rested, more = more, tail = open and n + 1 } end
  end
  for _, k in ipairs(KINDS) do
    for _, end_ in ipairs({ "_GROUP", "_RAID", "" }) do
      local s = _G["COMBATLOG_XPGAIN_" .. k .. end_]
      if type(s) == "string" and not (k == "FIRSTPERSON" and end_ == "") then add(s, k ~= "FIRSTPERSON", end_ == "_GROUP" and "g" or end_ == "_RAID" and "p" or nil) end
    end
  end
  -- (the plain one last: it fits every line, and what comes after it is the bracket nobody explained)
  add(type(COMBATLOG_XPGAIN_FIRSTPERSON) == "string" and COMBATLOG_XPGAIN_FIRSTPERSON or "%s dies, you gain %d experience.", nil, nil, true)
end
local function digits(v) return v and tonumber((v:gsub("%D", ""))) or nil end
-- a line -> whose death, what you gained, of it the rested share (e; less than nothing: a penalty), the group's bonus (g), the raid's penalty (p),
-- and the numbers of a bracket no string explained (tail)
local function readLine(text)
  if not lines then build() end
  for _, l in ipairs(lines) do
    local a = { text:match(l.pat) }
    local gain = a[1] and digits(a[l.at[2]])
    if gain then
      local r = { name = a[l.at[1]], gain = gain }
      if l.rested then
        local e = a[l.at[3] or 0]
        r.e = digits(e)
        if r.e and e:find("%-") then r.e = -r.e end
      end
      if l.more then r[l.more] = digits(a[l.at[l.rested and 5 or 3] or 0]) end
      local tail = l.tail and {} or nil
      for v in (tail and a[l.tail] or ""):gmatch("[%+%-]?%d[%d%.,]*%%?") do if #tail < 4 then tail[#tail + 1] = v end end
      r.tail = tail and tail[1] and table.concat(tail, " ") or nil
      return r
    end
  end
end
-- your rested experience still to come, and whether you were rested for this kill
local pool, due = nil, {} -- (what was left of it before; the kills whose share isn't read yet)
local function restPool() return num((ask(GetXPExhaustion))) or 0 end
local function isRested() return (pool or 0) > 0 or num((ask(GetRestState))) == 1 or restPool() > 0 end
-- How many are you, and the others' levels, the highest first: d dead, f too far to be seen, v in sight but out of range, ? not told. Nil in a raid.
local function party()
  local n = num((ask(GetNumGroupMembers))) or 0
  if ask(IsInRaid) or n > 5 then return nil end
  if n < 2 then return 1, "" end
  local t = {}
  for i = 1, n - 1 do
    local u = "party" .. i
    local near, seen = ask(UnitInRange, u), ask(UnitIsVisible, u)
    t[i] = string.format("%02d", num((ask(UnitLevel, u))) or 0) .. (ask(UnitIsDeadOrGhost, u) and "d" or "") .. (seen == nil and "?" or not seen and "f" or near and "" or "v")
  end
  table.sort(t, function(x, y) return x > y end)
  return n, table.concat(t, ",")
end
-- where: i and the number of the dungeon, or m and that of the map
local function place()
  if ask(IsInInstance) then
    local ok, id = pcall(function() return (select(8, GetInstanceInfo())) end)
    return "i" .. (ok and num(id) or 0)
  end
  return "m" .. (num((ask(C_Map and C_Map.GetBestMapForUnit, "player"))) or 0)
end
-- What a kill's experience depends on, as one word: both levels with the creature's kind, who is in the group, where, and what adds to it: r rested,
-- c the campfire's marks, m a meal that says so, w Well Fed.
local CAMPFIRE, MEAL, FED = 429959, 1243969, 1249519
local function killKey(who, n, others)
  local au = readAuras()
  return myLevel .. ":" .. who.lvl .. (who.kind or "") .. "|" .. n .. (others ~= "" and ":" .. others or "") .. "|" .. place() .. "|" .. (isRested() and "r" or "") ..
    (au and "c" .. (au[CAMPFIRE] or 0) .. (au[MEAL] and "m" or "") .. (au[FED] and "w" or "") or "?")
end
local function keepKill(key, v)
  local e = db.kx[key]
  if not e and count(db.kx) < M.KILLS then e = {}; db.kx[key] = e end
  if not e then return end
  if e[v] then e[v] = e[v] + 1 elseif count(e) < 6 then e[v] = 1 end
  bump("kx")
end
-- The rested share as the client keeps it: how much of it is gone a moment after the kill. Of several kills in that moment it isn't told whose.
local function killsDone()
  if not due[1] or not db then due = {}; return end
  local now = restPool()
  local gone = pool and pool - now or 0
  for _, k in ipairs(due) do keepKill(k.key, k.v .. (gone > 0 and (due[2] and "d?" or "d" .. gone) or "")) end
  pool, due = now, {}
end
local function xpLine(text)
  if not wanted() or not myLevel then return end
  text = plain(text)
  if type(text) ~= "string" then return end
  local r = readLine(text)
  if not r then return end
  local t = GetTime()
  local who = (tg.ok and tg.name == r.name and tg) or (old.name == r.name and old) or nil
  if who and who.life then who.life.paid = true end
  local n, others = party()
  if not n then bump("xpRaid"); return end
  if not who then bump("xpOther"); return end
  local rested = isRested()
  due[#due + 1] = { key = killKey(who, n, others), v = r.gain .. (r.e and (r.e < 0 and "e" or "e+") .. r.e or "") .. (r.g and "g+" .. r.g or "") .. (r.p and "p-" .. r.p or "") ..
    (r.tail and "t" .. r.tail or "") }
  if not due[2] then ns.after(0.6, killsDone) end
  if n > 1 or r.p or r.g or (r.e or 0) < 0 then return end
  -- alone: the plain reward, where the line names the rested share or there is none to name
  local plainly = r.e and r.gain - r.e or not rested and not r.tail and r.gain or nil
  local pair = myLevel .. ":" .. who.lvl .. (who.elite and "e" or "")
  if plainly and plainly > 0 then
    local e = db.xp[pair]
    if not e and count(db.xp) < M.PAIRS then e = {}; db.xp[pair] = e end
    if e then
      if e[plainly] then e[plainly] = e[plainly] + 1 elseif count(e) < 6 then e[plainly] = 1 end
      bump("xp")
    end
  end
  local f = during(t)
  if f and f.solo then
    f.kills, f.pair, f.t1 = f.kills + 1, f.pair or pair, t
    note(t, "x" .. (plainly or r.gain))
  end
end
-- In a dungeon with your group a creature may die and nobody gets anything (one too low for one of you): that is noted as 0.
local crew = false -- in a dungeon, two to five of you
local function crewNow()
  local n = num((ask(GetNumGroupMembers))) or 0
  crew = n > 1 and n < 6 and not ask(IsInRaid) and ask(IsInInstance) == true
end
local function targetDied()
  if not crew or not tg.ok or tg.died or not wanted() or not ask(UnitIsDead, "target") then return end
  tg.died = true
  if ask(UnitIsTapDenied, "target") then return end
  local who = tg.life
  local n, others = party()
  local key = n and killKey(tg, n, others)
  if key then ns.after(2, function() if db and not who.paid then keepKill(key, "0") end end) end
end

-- ---------- setting up ----------
local KEPT = { "sheets", "known", "speed", "mobs", "xp", "kx", "kills", "gaps" }
local RULED = { "out", "inc", "hurt", "arm", "cast", "dmg", "casts", "trace" } -- what rests on this file's rules for a fight
local function init()
  local d = ns.db
  if not d or not d.settings then return end
  if d.settings.measure == nil then d.settings.measure = true end
  local _, c = ask(UnitClass, "player")
  local _, r = ask(UnitRace, "player")
  if type(c) ~= "string" then return end
  class, race = c, type(r) == "string" and r or "?"
  if type(d.measure) ~= "table" then d.measure = { v = 1 } end
  local m = d.measure[class]
  if type(m) ~= "table" then m = {}; d.measure[class] = m end
  -- (up to 2.28.1 rested kills stood among the others in xp, twice as much: they are kept apart, as they were)
  if m.xr ~= 2 then
    if type(m.xp) == "table" and next(m.xp) ~= nil then m.xpOld = m.xp end
    m.xp, m.xr = nil, 2
  end
  for _, k in ipairs(KEPT) do
    if type(m[k]) ~= "table" then m[k] = {} end
  end
  for _, k in ipairs(RULED) do
    -- counted under other rules: begun again
    if type(m[k]) ~= "table" or m.r ~= M.RULES then m[k] = {} end
  end
  m.r = M.RULES
  db = m
  level()
  local a = api()
  a.v = ns.VERSION
  threatSeen = a.threat == "works"
end
M.init = init
ns.on("CE_LOADED", init)
ns.on("CE_SNAPSHOT", function(reason) if reason ~= "logout" then M.sheet() end end)
ns.on("PLAYER_LOGIN", function() level(); retarget() end)
ns.on("PLAYER_LEVEL_UP", function(l)
  l = num(l)
  if l and l > 0 then myLevel = l end
end)
ns.on("PLAYER_TARGET_CHANGED", retarget)
ns.on("PLAYER_REGEN_DISABLED", fightBegin)
ns.on("PLAYER_REGEN_DISABLED", function() if not due[1] then pool = restPool() end end)
ns.on("PLAYER_REGEN_ENABLED", fightEnding)
ns.on("CHAT_MSG_COMBAT_XP_GAIN", xpLine)
ns.on("GROUP_ROSTER_UPDATE", crewNow)
ns.on("PLAYER_ENTERING_WORLD", crewNow)
ns.onUnit("UNIT_HEALTH", "target", targetDied)
ns.on("PLAYER_LOGOUT", function()
  killsDone()
  if fight then fightClose(fight.ending or GetTime()) end
  commit(); settle()
end)
ns.onUnit("UNIT_COMBAT", "target", onTarget)
ns.onUnit("UNIT_COMBAT", "player", onPlayer)
ns.onUnit("UNIT_SPELLCAST_START", "player", castStart)
ns.onUnit("UNIT_SPELLCAST_SUCCEEDED", "player", castDone)
ns.onUnit("UNIT_SPELLCAST_INTERRUPTED", "player", castBroken)
ns.onUnit("UNIT_SPELLCAST_FAILED", "player", castBroken)
ns.onUnit("UNIT_SPELLCAST_CHANNEL_START", "player", function(_, b, c, d, e) channel("h", c, e) end)
ns.onUnit("UNIT_SPELLCAST_CHANNEL_STOP", "player", function(_, b, c, d, e) channel("j", c, e) end)
ns.onUnit("UNIT_ATTACK_SPEED", "player", speedSoon)
ns.onUnit("UNIT_AURA", "player", function() if fight and wanted() then auraNote(GetTime()) end end)

-- ---------- /jlg measure ----------
-- What waits to be counted is counted (the tests ask for it; in play the next attack does it).
function M.flush() commit(); settle() end
function M.totals()
  local sheets, mine, theirs = 0, 0, 0
  if not db then return 0, 0, 0, 0 end
  for _, slot in pairs(db.sheets) do sheets = sheets + (slot.first and 1 or 0) + (slot.last and 1 or 0) end
  for _, o in pairs(db.out) do
    mine = mine + (o.s and o.s.n or 0) + (o.x and o.x.n or 0) + (o.y and o.y.n or 0)
    for _, b in pairs(o.a or {}) do mine = mine + b.n end
    for _, b in pairs(o.m or {}) do mine = mine + b.n end
  end
  for _, i in pairs(db.inc) do
    theirs = theirs + (i.p and i.p.n or 0) + (i.c and i.c.n or 0)
    for _, b in pairs(i.m or {}) do theirs = theirs + b.n end
  end
  return sheets, mine, theirs, #db.trace
end
function M.status()
  local sheets, mine, theirs, fights = M.totals()
  return string.format("combat records %s: %d character sheet%s, %d of your attacks and %d attacks on you counted, the last %d fight%s as they went. They are numbers only, stay on this PC and are shared with nobody.",
    wanted() and "on" or "off", sheets, sheets == 1 and "" or "s", mine, theirs, fights, fights == 1 and "" or "s")
end
function M.slash(arg)
  if not ns.db then return end
  if arg == "off" then ns.db.settings.measure = false
  elseif arg == "on" then ns.db.settings.measure = true
  elseif arg == "clear" and class and type(ns.db.measure) == "table" then
    group.n, shot.id, fight = 0, nil, nil
    ns.db.measure[class] = nil
    init()
  end
  ns.print(M.status() .. " /jlg measure off stops the counting, /jlg measure clear empties it.")
end
