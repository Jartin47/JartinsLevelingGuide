-- Sim.lua: short fights of an Enhancement Shaman with a two-hander, simulated: what a stat or a weapon is worth.
-- Nobody hits you in them: in a group the tank takes the blows, and alone Lightning Shield hardly pays (tools/sim).
local _, ns = ...
local Sim = {}
ns.Sim = Sim

local floor, min, max = math.floor, math.min, math.max

-- The ranks as the game's own tables have them (build 1.60.1.71542): the level, the least and the most, what every
-- level above adds and up to which, and for spells what a point of spell damage adds.
local LB = { {1,15,17,0.1,6,0.429}, {8,28,32,0.1,13,0.571}, {14,48,56,0.3,19,0.714}, {20,68,78,0.5,25,0.714}, {26,102,116,0.7,31,0.714},
  {32,139,157,1,37,0.714}, {38,183,205,1,43,0.714}, {44,226,254,1.5,49,0.714}, {50,278,312,1.6,55,0.714}, {56,334,372,2.1,61,0.714} }
local ES = { {4,19,21,0.5,9,0.386}, {8,35,37,0.7,13,0.386}, {14,65,69,0.9,19,0.386}, {24,126,134,1.1,29,0.386}, {36,235,249,1.3,41,0.386},
  {48,372,394,1.6,53,0.386}, {60,517,545,3.4,65,0.386} }
local WF = { {30,46,46,7.2,38}, {40,119,119,12.8,48}, {50,249,249,8.3,58}, {60,333,333,12.5,68} } -- attack power of its two blows

-- the rank you have at a level: its least, its most, and what spell damage adds
local function rankAt(t, level)
  local r
  for i = 1, #t do if t[i][1] <= level then r = t[i] end end
  if not r then return nil end
  local more = r[4] * (min(level, r[5]) - r[1])
  return { r[2] + more, r[3] + more, r[6] }
end
Sim.rankAt = rankAt

Sim.CFG = {
  flurryPerRank = 6, ewWfPct = { [0] = 0, 13, 27, 40 },
  mwPpm = { [0] = 0, 6, 7, 8, 9, 10 }, mwPct = 15, ssDebuffPct = 20, ssCooldown = 8, ssSpeed = 3.3, shockCooldown = 6,
  wfChance = 20, wfIcd = 1.5, frontal = true, meleeMiss = 5, dodge = 5, parry = 5,
  glanceChance = 10, glanceMult = 0.95, spellMiss = 4, mobArmorPerLevel = 50,
  duration = 15, useShocks = true,
  mdPct = { [0] = 0, 33, 66, 100 }, mqPct = { [0] = 0, 15, 30 },
}

-- Park-Miller RNG: exact in doubles, seedable (math.randomseed is not available in WoW)
function Sim.newRng(seed)
  local s = (seed or 12345) % 2147483647
  if s <= 0 then s = s + 2147483646 end
  return function()
    s = (16807 * s) % 2147483647
    return s / 2147483647
  end
end

function Sim.agiPerCrit(level) return 6 + level * 0.2333 end
function Sim.intPerCrit(level) return 59.5 * level / 60 end

-- Apply item stat changes to a character sheet (sheet already includes talents and current gear)
function Sim.applyDelta(sheet, d, level, t)
  local cfg = Sim.CFG
  local s = {}
  for k, v in pairs(sheet) do s[k] = v end
  if not d then return s end
  local str, agi, int = d.str or 0, d.agi or 0, d.int or 0
  s.ap = s.ap + 2 * str + (d.ap or 0) + int * (cfg.mdPct[t.md or 0] or 0) / 100
  s.meleeCrit = s.meleeCrit + agi / Sim.agiPerCrit(level) + (d.crit or 0)
  s.spellCrit = s.spellCrit + int / Sim.intPerCrit(level) + (d.crit or 0)
  s.hit = s.hit + (d.hit or 0)
  s.sp = s.sp + (d.sp or 0) + int * (cfg.mqPct[t.mq or 0] or 0) / 100
  return s
end

-- One fight of `dur` seconds. ctx = {level, sheet, w, t, cfg}
local function fight(ctx, rnd, dmg, dur)
  local level, sheet, w, t, cfg = ctx.level, ctx.sheet, ctx.w, ctx.t, ctx.cfg
  local armor = cfg.mobArmorPerLevel * level
  local physMult = 1 - armor / (armor + 400 + 85 * level)
  local lb, es, wfr = rankAt(LB, level), rankAt(ES, level), rankAt(WF, level)
  local wfAP = wfr and wfr[1] * (1 + (cfg.ewWfPct[t.ew or 0] or 0) / 100) or 0
  local ssMult = 1 + (w.ssBonus or 0) / 100
  local hasSS = (t.ss or 0) > 0
  local mwChance = (cfg.mwPpm[t.mw or 0] or 0) * w.speed / 60
  local flurryHaste = (t.flurry or 0) * cfg.flurryPerRank / 100
  local shockCd = cfg.shockCooldown - 0.2 * (t.reverb or 0)
  local concMult = 1 + 0.01 * (t.conc or 0)
  local edevCrit = 3 * (t.edev or 0)
  local ap, hitBonus = sheet.ap, sheet.hit or 0
  local avoidMiss = max(0, cfg.meleeMiss - hitBonus)
  local spellMiss = max(1, cfg.spellMiss - hitBonus)
  local procChance = w.procPpm and w.procPpm * w.speed / 60 or 0

  local now, nextSwing, gcd, ssReady, shockReady, wfReady = 0, 0, 0, 0, 0, 0
  local mw, flurry, ssUntil, edevUntil = 0, 0, -1, -1
  local procUntil, procNext = -1, 99

  local function critChance() return sheet.meleeCrit + (now < edevUntil and edevCrit or 0) end
  local function weaponHit(extraAP, speed) return w.min + (w.max - w.min) * rnd() + (ap + extraAP) / 14 * (speed or w.speed) end
  local function roll(yellow)
    local r = rnd() * 100
    r = r - avoidMiss; if r < 0 then return "miss" end
    r = r - cfg.dodge; if r < 0 then return "dodge" end
    if cfg.frontal then r = r - cfg.parry; if r < 0 then return "parry" end end
    if not yellow then r = r - cfg.glanceChance; if r < 0 then return "glance" end end
    r = r - critChance(); if r < 0 then return "crit" end
    return "hit"
  end
  local function onAvoid(res)
    if (res == "dodge" or res == "parry") and (t.iss or 0) >= 2 then ssReady = now end
  end
  local function spell(r, mult)
    if rnd() * 100 < spellMiss then return 0 end
    local d = (r[1] + (r[2] - r[1]) * rnd() + (sheet.sp or 0) * r[3]) * mult
    if now < ssUntil then d = d * (1 + cfg.ssDebuffPct / 100); ssUntil = -1 end -- (Stormstrike helps one spell, the next)
    if rnd() * 100 < sheet.spellCrit then d = d * 1.5; if (t.edev or 0) > 0 then edevUntil = now + 10 end end
    return d
  end
  local onLanded
  onLanded = function(res, canWF)
    if res == "crit" then flurry = 3 end
    if mwChance > 0 and rnd() < mwChance then mw = min(5, mw + 1) end
    if procChance > 0 and rnd() < procChance then
      if w.procDirect then dmg.proc = dmg.proc + w.procDirect * (w.procPhysical and physMult or 1) end
      if w.procDot then procUntil = now + w.procDot[3]; if procNext > now + w.procDot[2] then procNext = now + w.procDot[2] end end
    end
    if canWF and wfAP > 0 and now >= wfReady and rnd() * 100 < cfg.wfChance then
      wfReady = now + cfg.wfIcd
      for _ = 1, 2 do
        local r2 = roll(false)
        if r2 == "miss" or r2 == "dodge" or r2 == "parry" then onAvoid(r2)
        else
          local d = weaponHit(wfAP) * physMult
          if r2 == "crit" then d = d * 2 elseif r2 == "glance" then d = d * cfg.glanceMult end
          dmg.wf = dmg.wf + d
          onLanded(r2, false)
        end
      end
    end
  end

  local guard = 0
  while guard < 4000 do
    guard = guard + 1
    local nxt = min(nextSwing, gcd, procNext)
    if nxt >= dur then break end
    now = nxt
    if now == procNext then
      if now <= procUntil then dmg.proc = dmg.proc + w.procDot[1] * (w.procPhysical and physMult or 1) end
      procNext = (now <= procUntil) and (now + w.procDot[2]) or 99
    elseif now == nextSwing then
      local haste = 1
      if flurry > 0 then haste = haste * (1 + flurryHaste); flurry = flurry - 1 end
      nextSwing = now + w.speed / haste
      local res = roll(false)
      if res == "miss" or res == "dodge" or res == "parry" then onAvoid(res)
      else
        local d = weaponHit(0) * physMult
        if res == "crit" then d = d * 2 elseif res == "glance" then d = d * cfg.glanceMult end
        dmg.white = dmg.white + d
        onLanded(res, true)
      end
    else -- gcd
      local acted = true
      if mw >= 5 and lb then
        dmg.lb = dmg.lb + spell(lb, concMult * (1 + mw * cfg.mwPct / 100)); mw = 0
      elseif hasSS and now >= ssReady then
        ssReady = now + cfg.ssCooldown
        local res = roll(true)
        if res == "miss" or res == "dodge" or res == "parry" then onAvoid(res)
        else
          local d = weaponHit(0, cfg.ssSpeed) * physMult * ssMult -- (the game counts every two-hander's speed as 3.3 here)
          if res == "crit" then d = d * 2 end
          dmg.ss = dmg.ss + d
          ssUntil = now + 12
          onLanded(res, true)
        end
      elseif cfg.useShocks and es and now >= shockReady then
        dmg.es = dmg.es + spell(es, concMult); shockReady = now + shockCd
      else acted = false end
      if acted then gcd = now + 1.5
      else
        local wake = now + 0.1
        if nextSwing > now and nextSwing < wake then wake = nextSwing end
        gcd = wake
      end
    end
  end
end

-- Run n fights. Returns dps, parts (dps by source). Pass a fresh rng with the same seed to compare fairly.
-- The fights last from half of cfg.duration to one and a half, spread evenly and the same in every run: with one length
-- for all a weapon would be judged by whether one more of its swings just fits in.
function Sim.run(level, sheet, weapon, talents, n, seed)
  local cfg = Sim.CFG
  local ctx = { level = level, sheet = sheet, w = weapon, t = talents, cfg = cfg }
  local rnd = Sim.newRng(seed or 777)
  local dmg = { white = 0, wf = 0, ss = 0, lb = 0, es = 0, proc = 0 }
  for i = 1, n do fight(ctx, rnd, dmg, cfg.duration * (0.5 + (i - 0.5) / n)) end
  local total, parts = 0, {}
  for k, v in pairs(dmg) do parts[k] = v / (n * cfg.duration); total = total + v end
  return total / (n * cfg.duration), parts
end
