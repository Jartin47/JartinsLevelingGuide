-- Specs.lua: per-spec leveling stat weights for every class (WoW Forever 1.60.1)
-- Weights are DPS/healing/survival value per point (per 1% for crit, hit, haste, expertise),
-- scaled so the spec's main stat = 1.00. Built from Forever stat priority guides
-- (Icy Veins, Method, ConquestCapped, Timesaver, Dec 2026), tuned for solo leveling
-- against same-level mobs: melee hit cap 5%, spell hit cap 4%, a little Stamina/Spirit for sustain.
-- The damage specs' tables are what a point is worth at level 60; S.weightsAt gives them for your level.
-- Enhancement Shaman uses the full fight simulator instead (Sim.lua).
local _, ns = ...
local S = {}
ns.Specs = S

-- caps while leveling (same-level mobs)
S.CAPS = { meleeHit = 5, spellHit = 4, expertise = 6.5 }

local function W(t) return t end

-- ---------- level ----------
-- 1% crit (hit, haste, expertise) is worth 1% of what you do, and at a low level that is little: a point of
-- Strength adds about as much at 20 as at 60, while 1% crit adds a quarter. These are the parts of the tables that
-- count at level 10, 20, 30, 40, 50 and 60 (a straight line between). Estimates: the mean of ForeverDB.net's
-- published stat weights per level for its 20 damage specs, and this guide's own Sim.lua for the Shaman (crit 3.2,
-- 4.9, 9.9, 15.9, 16.5 points of Strength at 20-60). Level 10 is drawn on from there. Healers and tanks have none.
local WEAPON_CURVE = { 0.15, 0.25, 0.4, 0.6, 0.8, 1 }
S.LEVEL_CURVE = { melee = WEAPON_CURVE, ranged = WEAPON_CURVE, caster = { 0.07, 0.12, 0.25, 0.4, 0.6, 1 } }
-- Agility for 1% crit at the same levels (the client's own table, as ForeverDB.net reads it), for the classes to
-- which Agility is crit and little else. Low levels need fewer points for 1%, so Agility loses less than crit does.
S.AGI_PER_CRIT = {
  WARRIOR = { 5.2, 7.8, 10.4, 13.2, 16.4, 20.0 },
  PALADIN = { 5.8, 8.1, 10.7, 13.5, 16.5, 19.8 },
  SHAMAN = { 7.3, 9.4, 11.5, 13.9, 16.7, 19.7 },
}
local function along(points, level)
  local x = math.max(1, math.min(6, (level or 60) / 10))
  local i = math.min(5, math.floor(x))
  return points[i] + (points[i + 1] - points[i]) * (x - i)
end
-- a spec's weights at your level (a table of your own: change it as you like)
function S.weightsAt(class, spec, level)
  local w = {}
  for k, v in pairs(spec.w) do w[k] = v end
  local curve = S.LEVEL_CURVE[spec.role]
  if not curve then return w end
  local part = along(curve, level)
  for _, k in ipairs({ "crit", "hit", "exp", "haste" }) do if w[k] then w[k] = w[k] * part end end
  local perCrit = S.AGI_PER_CRIT[class]
  if perCrit and w.agi and spec.main ~= "agi" then w.agi = w.agi * part * perCrit[6] / along(perCrit, level) end
  return w
end

-- ---------- weapons ----------
-- Two weapons with the same damage per second are not worth the same. Attacks that hit with the weapon (Mortal
-- Strike, Sinister Strike, Aimed Shot) and effects that come so many times a minute (Windfury, Seal of Command)
-- gain from a slow one; poisons, which come with each hit, from a fast one. A spec's `weapon` says by how much:
--   k, ref       the weapon's part of an item counts 1 + k * (speed - ref) times, in the hand the spec fights with
--                (a hunter's ranged weapon)
--   one          a one-hander, for a spec whose talents and attacks want a two-hander
--   dagger       a dagger, for a spec some of whose attacks need one or hit harder with one
--   off          an off-hand weapon's damage against the same damage in the main hand, and offK, offRef: its speed
--   offHit       what hit past the cap still counts with two weapons: their plain swings miss more often (Classic's
--                rule, which ForeverDB's simulator goes by), so there is more to gain. HIT_PAST for everyone else
-- All of them are estimates, measured on 2026-12-16 in ForeverDB.net's simulator (foreverdb.net/sim: its own builds
-- and gear at level 20-60, a mob of your level, fights of 15 and 30 seconds) by changing the weapon's speed and
-- keeping its damage per second. The Shaman's 0.2 is from this guide's Sim.lua; ForeverDB's came to the same.
-- There a rogue always stands behind the enemy, where Backstab works. Alone you mostly face it, so Assassination's
-- dagger counts half of what it gained there. Subtlety's is whole: Hemorrhage and Ghostly Strike hit harder with a
-- dagger from any side (145% and 210%, 125% and 180% of weapon damage in the client's data).
-- Cat and bear form have none: in ForeverDB's simulator claws don't use the weapon's damage at all.
local ONE_HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true }
local OFF_SHARE = 0.5   -- an off-hand weapon hits for half
local DAGGER = 15       -- the game's number for that kind of weapon
function S.weaponPart(spec, item, hand)
  local c, speed = spec and spec.weapon or nil, item and item.weapon and item.weapon.speed
  if hand == "SecondaryHand" then
    local share = c and c.off or OFF_SHARE
    if c and c.offK and speed then share = share * math.max(0.3, 1 + c.offK * (speed - c.offRef)) end
    return share
  end
  if not c or not speed then return 1 end
  local part = math.max(0.3, 1 + c.k * (speed - c.ref))
  if c.one and ONE_HAND[item.equipLoc or ""] then part = part * c.one end
  if c.dagger and (item.weaponKind == DAGGER or item.subType == "Daggers") then part = part * c.dagger end
  return part
end

-- tree index -> spec; role decides the panel wording
S.CLASSES = {
  WARRIOR = {
    trees = { "Arms", "Fury", "Protection" },
    leveling = "Arms",
    specs = {
      Arms = { role = "melee", main = "str", weapon = { k = 0.15, ref = 3.4, one = 0.85 }, w = W{ wdps = 7.5, str = 1, agi = 0.55, ap = 0.5, crit = 13, hit = 13, exp = 10, haste = 8, sta = 0.25 } },
      -- for the specs that fight with two weapons wdps is the main hand's (ForeverDB's simulator: Fury 3.6-4.9,
      -- rogues 5.8-7.0); the off hand counts its share of it
      Fury = { role = "melee", main = "str", weapon = { k = 0.03, ref = 2.6, off = 0.5, offK = -0.1, offRef = 2.4, offHit = 0.95 }, w = W{ wdps = 4.5, str = 1, agi = 0.6, ap = 0.5, crit = 15, hit = 15, exp = 10, haste = 9, sta = 0.25 } },
      Protection = { role = "tank", main = "sta", w = W{ sta = 1, agi = 0.8, str = 0.7, armor = 0.05, def = 1.2, hit = 8, exp = 8, crit = 5, wdps = 2 } },
    },
  },
  PALADIN = {
    trees = { "Holy", "Protection", "Retribution" },
    leveling = "Retribution",
    specs = {
      Holy = { role = "healer", main = "heal", w = W{ heal = 1, int = 0.6, spi = 0.45, mp5 = 1.6, crit = 8, haste = 8, sp = 0.3, sta = 0.2 } },
      Protection = { role = "tank", main = "sta", w = W{ sta = 1, str = 0.6, agi = 0.6, sp = 0.6, def = 1.0, armor = 0.05, hit = 8, exp = 8, int = 0.2 } },
      Retribution = { role = "melee", main = "str", weapon = { k = 0.2, ref = 3.4, one = 0.85 }, w = W{ wdps = 7.5, str = 1, sp = 0.55, agi = 0.6, int = 0.35, ap = 0.5, crit = 12, hit = 13, exp = 10, haste = 9, sta = 0.25 } },
    },
  },
  HUNTER = {
    trees = { "Beast Mastery", "Marksmanship", "Survival" },
    leveling = "Beast Mastery",
    specs = {
      -- rwdps: in ForeverDB's simulator a point of a gun's damage per second is worth 5.0 to 5.9 Agility at every
      -- level from 20 to 60 (8 and 9 stood here, and a better gun looked bigger than any other slot)
      ["Beast Mastery"] = { role = "ranged", main = "agi", weapon = { k = 0.1, ref = 2.8 }, w = W{ rwdps = 5.8, agi = 1, ap = 0.45, rap = 0.45, int = 0.3, crit = 13, hit = 12, haste = 8, sta = 0.35, spi = 0.1 } },
      Marksmanship = { role = "ranged", main = "agi", weapon = { k = 0.2, ref = 2.8 }, w = W{ rwdps = 5.6, agi = 1, ap = 0.45, rap = 0.45, int = 0.4, crit = 14, hit = 13, haste = 8, sta = 0.25, spi = 0.2 } },
      Survival = { role = "ranged", main = "agi", weapon = { k = 0.15, ref = 2.8 }, w = W{ rwdps = 5.4, agi = 1, ap = 0.45, rap = 0.45, int = 0.35, crit = 14, hit = 13, haste = 8, sta = 0.25 } },
    },
  },
  ROGUE = {
    trees = { "Assassination", "Combat", "Subtlety" },
    leveling = "Combat",
    specs = {
      Assassination = { role = "melee", main = "agi", weapon = { k = 0.05, ref = 2.4, dagger = 1.2, off = 0.25, offK = -0.5, offRef = 2.0, offHit = 0.35 }, w = W{ wdps = 6.5, agi = 1, str = 0.5, ap = 0.5, crit = 15, hit = 16, exp = 12, haste = 9, sta = 0.25 } },
      Combat = { role = "melee", main = "agi", weapon = { k = 0.2, ref = 2.4, off = 0.3, offK = -0.2, offRef = 2.0, offHit = 0.45 }, w = W{ wdps = 6.5, agi = 1, str = 0.5, ap = 0.5, crit = 13, hit = 15, exp = 12, haste = 10, sta = 0.25 } },
      Subtlety = { role = "melee", main = "agi", weapon = { k = 0.2, ref = 2.4, dagger = 1.5, off = 0.2, offK = -0.3, offRef = 2.0, offHit = 0.3 }, w = W{ wdps = 6.5, agi = 1, str = 0.5, ap = 0.5, crit = 14, hit = 14, exp = 11, haste = 9, sta = 0.3 } },
    },
  },
  PRIEST = {
    trees = { "Discipline", "Holy", "Shadow" },
    leveling = "Shadow",
    specs = {
      Discipline = { role = "healer", main = "heal", w = W{ heal = 1, int = 0.6, spi = 0.55, mp5 = 1.5, crit = 8, haste = 7, sp = 0.3, sta = 0.2 } },
      Holy = { role = "healer", main = "heal", w = W{ heal = 1, spi = 0.65, int = 0.55, mp5 = 1.6, crit = 7, haste = 7, sta = 0.2 } },
      Shadow = { role = "caster", main = "sp", w = W{ sp = 1, hit = 12, crit = 7, haste = 9, int = 0.35, spi = 0.4, mp5 = 0.6, sta = 0.25, pierce = 4 } },
    },
  },
  SHAMAN = {
    trees = { "Elemental", "Enhancement", "Restoration" },
    leveling = "Enhancement",
    specs = {
      Elemental = { role = "caster", main = "sp", w = W{ sp = 1, hit = 13, crit = 10, haste = 11, int = 0.45, mp5 = 0.7, spi = 0.25, sta = 0.2, pierce = 4 } },
      -- Enhancement weights are replaced live by the simulator; these are the fallback (sim, level 60; Intellect and spell damage as the
      -- class simulator, tools/sim, has them from 20 to 60)
      Enhancement = { role = "melee", main = "str", sim = true, weapon = { k = 0.2, ref = 3.4 }, w = W{ wdps = 7, str = 1, int = 0.85, sp = 0.85, agi = 0.48, ap = 0.5, crit = 16.5, hit = 19.7, sta = 0.2 } },
      Restoration = { role = "healer", main = "heal", w = W{ heal = 1, crit = 9, haste = 8, int = 0.55, spi = 0.45, mp5 = 1.5, sta = 0.2 } },
    },
  },
  MAGE = {
    trees = { "Arcane", "Fire", "Frost" },
    leveling = "Frost",
    specs = {
      Arcane = { role = "caster", main = "sp", w = W{ sp = 1, hit = 12, crit = 9, haste = 11, int = 0.55, spi = 0.35, mp5 = 0.7, sta = 0.15, pierce = 4 } },
      Fire = { role = "caster", main = "sp", w = W{ sp = 1, hit = 13, crit = 13, haste = 10, int = 0.4, spi = 0.25, mp5 = 0.6, sta = 0.15, pierce = 4 } },
      Frost = { role = "caster", main = "sp", w = W{ sp = 1, hit = 12, crit = 10, haste = 10, int = 0.4, spi = 0.25, mp5 = 0.6, sta = 0.2, pierce = 4 } },
    },
  },
  WARLOCK = {
    trees = { "Affliction", "Demonology", "Destruction" },
    leveling = "Affliction",
    specs = {
      Affliction = { role = "caster", main = "sp", w = W{ sp = 1, hit = 13, crit = 8, haste = 6, int = 0.3, sta = 0.3, spi = 0.2, pierce = 4 } },
      Demonology = { role = "caster", main = "sp", w = W{ sp = 1, hit = 12, crit = 7, haste = 7, int = 0.35, sta = 0.4, spi = 0.2 } },
      Destruction = { role = "caster", main = "sp", w = W{ sp = 1, hit = 13, crit = 11, haste = 10, int = 0.35, sta = 0.2, spi = 0.15, pierce = 4 } },
    },
  },
  DRUID = {
    trees = { "Balance", "Feral Combat", "Restoration" },
    leveling = "Feral Combat",
    specs = {
      Balance = { role = "caster", main = "sp", w = W{ sp = 1, hit = 13, crit = 10, haste = 9, int = 0.45, spi = 0.3, mp5 = 0.6, sta = 0.2 } },
      ["Feral Combat"] = { role = "melee", main = "agi", w = W{ wdps = 5, agi = 1, str = 0.9, ap = 0.45, crit = 13, hit = 12, exp = 10, haste = 8, sta = 0.3, int = 0.1 } },
      ["Feral (Bear)"] = { role = "tank", main = "sta", w = W{ sta = 1, agi = 0.9, armor = 0.06, def = 1.0, str = 0.4, hit = 7, exp = 7, wdps = 2 } },
      Restoration = { role = "healer", main = "heal", w = W{ heal = 1, int = 0.6, spi = 0.6, mp5 = 1.5, crit = 6, haste = 7, sta = 0.2 } },
    },
  },
}

-- Which spec is the player? (most points; Druid Feral can be switched to bear in settings)
function S.detect(classFile, talentTabs, override)
  local c = S.CLASSES[classFile]
  if not c then return nil end
  if override and c.specs[override] then return override, c.specs[override] end
  local best, bestPts = c.leveling, 0
  for i, tab in ipairs(talentTabs or {}) do
    -- the tree by its name where the client gives one we know, else by its place
    local tree = c.trees[i]
    for _, nm in ipairs(c.trees) do if tab.name == nm then tree = nm end end
    if (tab.points or 0) > bestPts and tree then best, bestPts = tree, tab.points end
  end
  return best, c.specs[best]
end

-- Hit and expertise count in full up to their cap and little past it (against a mob above your level), so what an
-- item's are worth depends on the rest of what you have.
local HIT_PAST, EXP_PAST = 0.15, 0.3
local function capped(x, cap, past) return math.min(x, cap) + math.max(0, x - cap) * past end

-- Score a stat table with weights. have: your hit and expertise (in %) without these stats, so for something you
-- wear your sheet less its own, and hitPast where hit past the cap counts for more. Without `have` there is no cap.
-- hitSpell, in the simulator's weights: what hit does for the spells besides, up to hitSpellCap.
function S.score(weights, stats, have)
  if not stats then return 0 end
  local total = 0
  for k, v in pairs(stats) do
    local w = weights[k]
    if w and v ~= 0 then
      if k == "hit" and have then
        local cap = (weights.sp and not weights.wdps and not weights.rwdps) and S.CAPS.spellHit or S.CAPS.meleeHit
        local from, past = have.hit or 0, have.hitPast or HIT_PAST
        total = total + w * (capped(from + v, cap, past) - capped(from, cap, past))
        if weights.hitSpell then total = total + weights.hitSpell * (capped(from + v, weights.hitSpellCap, 0) - capped(from, weights.hitSpellCap, 0)) end
      elseif k == "exp" and have then
        local from = have.exp or 0
        total = total + w * (capped(from + v, S.CAPS.expertise, EXP_PAST) - capped(from, S.CAPS.expertise, EXP_PAST))
      else
        total = total + v * w
      end
    end
  end
  return total
end
