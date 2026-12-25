-- Sim.lua: 15-second fight simulator (Lua port of the Enhancement Shaman Damage Simulator)
local _, ns = ...
local Sim = {}
ns.Sim = Sim

local floor, min, max = math.floor, math.min, math.max

-- Spell rank tables (Classic base values; Windfury AP from Forever data)
local LB = { {1,15,17}, {8,28,33}, {14,48,57}, {20,88,100}, {26,131,149}, {32,179,202}, {38,235,264}, {44,291,326}, {50,357,400}, {56,428,477} }
local ES = { {4,19,22}, {8,35,38}, {14,65,69}, {24,126,134}, {36,235,249}, {48,372,394}, {60,517,545} }
local LS = { {8,13}, {16,29}, {24,51}, {32,80}, {40,114}, {48,154}, {56,198} }
local WF = { {30,103}, {40,221}, {50,315}, {60,333} }

local function rankAt(t, level)
  local r
  for i = 1, #t do if t[i][1] <= level then r = t[i] end end
  return r
end
Sim.rankAt = rankAt

Sim.CFG = {
  flurryPerRank = 5, ewWfPct = { [0] = 0, 13, 27, 40 }, ilsPct = { [0] = 0, 5, 10, 15 },
  mwPpm = { [0] = 0, 6, 7, 8, 9, 10 }, ssDebuffPct = 20, ssCooldown = 8, shockCooldown = 6,
  wfChance = 20, wfIcd = 1.5, frontal = true, meleeMiss = 5, dodge = 5, parry = 5,
  glanceChance = 10, glanceMult = 0.95, spellMiss = 4, mobArmorPerLevel = 50,
  mobSwing = 2.0, mobHitChance = 85, duration = 15, useShocks = true, useShield = true,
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

-- One fight. ctx = {level, sheet, w, t, cfg}
local function fight(ctx, rnd, dmg)
  local level, sheet, w, t, cfg = ctx.level, ctx.sheet, ctx.w, ctx.t, ctx.cfg
  local armor = cfg.mobArmorPerLevel * level
  local physMult = 1 - armor / (armor + 400 + 85 * level)
  local lb, es, ls = rankAt(LB, level), rankAt(ES, level), rankAt(LS, level)
  local wfr = level >= 30 and rankAt(WF, level) or nil
  local wfAP = wfr and wfr[2] * (1 + (cfg.ewWfPct[t.ew or 0] or 0) / 100) or 0
  local ssMult = 1 + (w.ssBonus or 0) / 100
  local hasSS = (t.ss or 0) > 0
  local mwChance = (cfg.mwPpm[t.mw or 0] or 0) * w.speed / 60
  local flurryHaste = (t.flurry or 0) * cfg.flurryPerRank / 100
  local shockCd = cfg.shockCooldown - 0.2 * (t.reverb or 0)
  local concMult = 1 + 0.01 * (t.conc or 0)
  local lsMult = 1 + (cfg.ilsPct[t.ils or 0] or 0) / 100
  local edevCrit = 3 * (t.edev or 0)
  local dur = cfg.duration
  local ap, hitBonus = sheet.ap, sheet.hit or 0
  local avoidMiss = max(0, cfg.meleeMiss - hitBonus)
  local spellMiss = max(1, cfg.spellMiss - hitBonus)
  local procChance = w.procPpm and w.procPpm * w.speed / 60 or 0

  local now, nextSwing, gcd, ssReady, shockReady, wfReady = 0, 0, 0, 0, 0, 0
  local mw, flurry, ssUntil, edevUntil = 0, 0, -1, -1
  local lsCharges = (ls and cfg.useShield) and 3 or 0
  local nextMob = cfg.mobSwing * rnd()
  local procUntil, procNext = -1, 99

  local function natureMult() return now < ssUntil and (1 + cfg.ssDebuffPct / 100) or 1 end
  local function critChance() return sheet.meleeCrit + (now < edevUntil and edevCrit or 0) end
  local function weaponHit(extraAP) return w.min + (w.max - w.min) * rnd() + (ap + extraAP) / 14 * w.speed end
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
  local function spell(lo, hi, coeff, mult)
    if rnd() * 100 < spellMiss then return 0 end
    local d = (lo + (hi - lo) * rnd() + (sheet.sp or 0) * coeff) * mult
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
    local nxt = min(nextSwing, gcd, nextMob, procNext)
    if nxt >= dur then break end
    now = nxt
    if now == procNext then
      if now <= procUntil then dmg.proc = dmg.proc + w.procDot[1] * (w.procPhysical and physMult or 1) end
      procNext = (now <= procUntil) and (now + w.procDot[2]) or 99
    elseif now == nextMob then
      if lsCharges > 0 and rnd() * 100 < cfg.mobHitChance then
        lsCharges = lsCharges - 1
        dmg.ls = dmg.ls + spell(ls[2], ls[2], 0.267, lsMult * natureMult())
      end
      nextMob = now + cfg.mobSwing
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
        dmg.lb = dmg.lb + spell(lb[2], lb[3], 0.857, concMult * natureMult()); mw = 0
      elseif hasSS and now >= ssReady then
        ssReady = now + cfg.ssCooldown
        local res = roll(true)
        if res == "miss" or res == "dodge" or res == "parry" then onAvoid(res)
        else
          local d = weaponHit(0) * physMult * ssMult
          if res == "crit" then d = d * 2 end
          dmg.ss = dmg.ss + d
          ssUntil = now + 12
          onLanded(res, true)
        end
      elseif cfg.useShocks and es and now >= shockReady then
        dmg.es = dmg.es + spell(es[2], es[3], 0.386, concMult * natureMult()); shockReady = now + shockCd
      elseif cfg.useShield and ls and lsCharges == 0 then
        lsCharges = 3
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
function Sim.run(level, sheet, weapon, talents, n, seed)
  local cfg = Sim.CFG
  local ctx = { level = level, sheet = sheet, w = weapon, t = talents, cfg = cfg }
  local rnd = Sim.newRng(seed or 777)
  local dmg = { white = 0, wf = 0, ss = 0, lb = 0, es = 0, ls = 0, proc = 0 }
  for _ = 1, n do fight(ctx, rnd, dmg) end
  local total, parts = 0, {}
  for k, v in pairs(dmg) do parts[k] = v / (n * cfg.duration); total = total + v end
  return total / (n * cfg.duration), parts
end
