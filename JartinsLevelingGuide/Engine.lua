-- Engine.lua: background evaluation. Runs on its own when your character changes,
-- in small time slices across frames (and pauses in combat), so the game never stutters.
local _, ns = ...
local E = {}
ns.Engine = E
ns.state = ns.state or {}
-- "Hide gear suggestions for all specs." (the owner, 2027-01-01): the stat weights behind them aren't measured yet, and some are far off. So
-- everything that judges an item by them asks here first, and the option is off for everybody: a setting of its own, whatever the older ones say.
function E.shown() return ns.db ~= nil and ns.db.settings.gearSuggestions == true end
local S, Sim, D = ns.Specs, ns.Sim, ns.Data

-- A job may use this much of each frame. A frame at 60 a second is 16.7 ms, so this is under a tenth of one
-- and can't be felt; when the game is already running slowly the job takes less still. Work that used to take
-- 4 ms of every frame now takes a little longer to finish, which nobody is waiting for.
local BUDGET_MS = 1.5
local BUDGET_SLOW_MS = 0.6
local SLOW_FRAME = 0.04   -- seconds: below 25 frames a second
local SIM_FIGHTS = 1200   -- fights per comparison (common random numbers keep comparisons tight)
local SIM_CHUNK = 10      -- fights between looks at the clock
local QUICK_FIGHTS = 400  -- a comparison that can't wait for a background run (a quest reward on screen)

-- ---------- scheduler ----------
local queue, current = {}, nil
local clock = debugprofilestop or function() return GetTime() * 1000 end
local sliceStart, budget = 0, BUDGET_MS
-- A job calls this wherever it can pause. Never from inside a pcall: a coroutine can't yield across one.
function E.yield()
  local co, isMain = coroutine.running()
  if co and not isMain and clock() - sliceStart > budget then coroutine.yield() end
end
-- the frame only runs while there is work: a hidden frame gets no OnUpdate, so an idle engine costs nothing
local runner = CreateFrame("Frame")
runner:Hide()
local function enqueue(key, fn)
  for _, j in ipairs(queue) do if j.key == key then return end end
  queue[#queue + 1] = { key = key, fn = fn }
  runner:Show()
end
runner:SetScript("OnUpdate", function(_, elapsed)
  if InCombatLockdown and InCombatLockdown() then return end
  if UnitAffectingCombat and UnitAffectingCombat("player") then return end
  if not current then
    local job = table.remove(queue, 1)
    if not job then runner:Hide(); return end
    current = { key = job.key, co = coroutine.create(job.fn) }
  end
  budget = (type(elapsed) == "number" and elapsed > SLOW_FRAME) and BUDGET_SLOW_MS or BUDGET_MS
  sliceStart = clock()
  local ok, err = coroutine.resume(current.co)
  if not ok then
    ns.fail("engine " .. current.key, err)
    current = nil
  elseif coroutine.status(current.co) == "dead" then
    current = nil
  end
  if not current and #queue == 0 then runner:Hide() end
end)
E.queueJob = enqueue -- other modules' background work (data sharing builds its replies here)
E.busy = function() return current ~= nil or #queue > 0 end

-- Simulation in small chunks, pausing between them (unless told not to). Returns the average DPS, the damage
-- by source, and each chunk's DPS: a short run can then be set against the same fights of a longer one.
local function simChunked(level, sheet, weapon, t, n, seed, noPause)
  local done, sum, k = 0, 0, 0
  local parts, each = {}, {}
  while done < n do
    k = k + 1
    local dps, p = Sim.run(level, sheet, weapon, t, SIM_CHUNK, seed * 1000 + k)
    sum = sum + dps
    each[k] = dps
    for key, v in pairs(p) do parts[key] = (parts[key] or 0) + v end
    done = done + SIM_CHUNK
    if not noPause then E.yield() end
  end
  for key in pairs(parts) do parts[key] = parts[key] / k end
  return sum / k, parts, each
end
E.simChunked = simChunked

-- ---------- context ----------
local function enhTalents(ranks)
  local t = {}
  for name, key in pairs(D.TALENT_KEY) do t[key] = ranks[name] or 0 end
  return t
end

local function weaponFromItem(item)
  if not item or not item.weapon then return nil end
  local w = { min = item.weapon.min, max = item.weapon.max, speed = item.weapon.speed }
  local known = item.id and D.WEAPON_BY_ID[item.id]
  if known then
    w.ssBonus, w.procPpm, w.procDirect, w.procDot, w.procPhysical = known.ssBonus, known.procPpm, known.procDirect, known.procDot, known.procPhysical
  end
  return w
end

-- breathe: E.yield when called from a job (the item tooltips are then read a few per frame)
function E.context(breathe)
  local id = ns.identity()
  -- the game's talent trees are read once and handed to everything that needs them
  local trees, configID, treeID = ns.talentTrees()
  local talents = ns.readTalents(trees, configID, treeID)
  -- spec for gear advice: your manual choice in Options, else your talent plan's future spec, else your points
  local plan = ns.Talents and ns.Talents.active(trees)
  local override = ns.char and ns.char.ui.spec or (plan and plan.spec)
  local specName, spec = S.detect(id.class, talents.tabs, override)
  local ctx = { id = id, level = id.level, talents = talents, trees = trees, specName = specName, spec = spec,
    planned = plan ~= nil and not (ns.char and ns.char.ui.spec) and plan.spec == specName }
  ctx.stats = ns.readStats()
  ctx.gear = ns.readEquipment(breathe)
  -- Your hit and expertise as they count for this spec: spells, shots and melee each have their own hit. What the
  -- tooltips of your gear add up to is the least you can have.
  local role, worn = spec and spec.role, { hit = 0, exp = 0 }
  for _, it in pairs(ctx.gear) do
    worn.hit, worn.exp = worn.hit + (it.stats and it.stats.hit or 0), worn.exp + (it.stats and it.stats.exp or 0)
  end
  local hit = role == "caster" and ctx.stats.spellHit or role == "ranged" and ctx.stats.rangedHit or ctx.stats.hit or 0
  ctx.have = { hit = math.max(hit, worn.hit), exp = math.max(ctx.stats.exp or 0, worn.exp) }
  local second = ctx.gear.SecondaryHand
  if second and second.weapon and spec and spec.weapon then ctx.have.hitPast = spec.weapon.offHit end
  ctx.bags = E.shown() and ns.readBagGear(breathe) or {} -- (read only to judge them)
  ctx.ranks = ns.talentRanks(talents)
  -- the simulator weighs gear with the talents you plan to have, not only the ones you have now
  ctx.simRanks = ctx.ranks
  if ctx.planned then
    ctx.simRanks = {}
    for k, v in pairs(ctx.ranks) do ctx.simRanks[k] = v end
    for k, v in pairs(plan.ranks) do if v > (ctx.simRanks[k] or 0) then ctx.simRanks[k] = v end end
  end
  ctx.useSim = spec and spec.sim and id.class == "SHAMAN" and id.level >= 20
    and ctx.gear.MainHand and ctx.gear.MainHand.equipLoc == "INVTYPE_2HWEAPON" and ctx.gear.MainHand.weapon ~= nil
  if ctx.useSim then
    ctx.t = enhTalents(ctx.simRanks)
    ctx.sheet = { ap = ctx.stats.ap, meleeCrit = ctx.stats.meleeCrit, spellCrit = ctx.stats.spellCrit,
      hit = ctx.have.hit, sp = ctx.stats.spNature or ctx.stats.sp or 0 }
    ctx.weapon = weaponFromItem(ctx.gear.MainHand)
  end
  -- two weapons at once: the client says so, or the spellbook does, or you are doing it
  local okD, dual = pcall(CanDualWield or function() end)
  local off = ctx.gear.SecondaryHand
  ctx.dualWield = (okD and ns.plain(dual)) == true or ns.knownSpells()["Dual Wield"] or (off ~= nil and off.weapon ~= nil)
  return ctx
end

-- ---------- weights ----------
-- For the simulated spec: measure DPS per point; otherwise use the spec table.
local function measureWeights(ctx)
  local base, _, each = simChunked(ctx.level, ctx.sheet, ctx.weapon, ctx.t, SIM_FIGHTS, 11)
  local deltas = { str = 20, agi = 20, int = 20, ap = 40, crit = 2, sp = 30 }
  local raw = {}
  for k, d in pairs(deltas) do
    local sheet = Sim.applyDelta(ctx.sheet, { [k] = d }, ctx.level, ctx.t)
    local dps = simChunked(ctx.level, sheet, ctx.weapon, ctx.t, SIM_FIGHTS, 11)
    raw[k] = (dps - base) / d
  end
  -- Hit helps the spells and the weapon up to one point and only the weapon from there to its cap, so it is measured
  -- in two parts, whatever you have: S.score works out which of it an item's hit falls in.
  local spells, melee = Sim.CFG.spellMiss - 1, Sim.CFG.meleeMiss
  local at = {}
  for _, h in ipairs({ 0, spells, melee }) do
    local sheet = Sim.applyDelta(ctx.sheet, { hit = h - ctx.sheet.hit }, ctx.level, ctx.t)
    at[h] = simChunked(ctx.level, sheet, ctx.weapon, ctx.t, SIM_FIGHTS, 11)
  end
  raw.hit = (at[melee] - at[spells]) / (melee - spells)
  raw.hitSpell = (at[spells] - at[0]) / spells - raw.hit
  local w2 = { min = ctx.weapon.min + 2 * ctx.weapon.speed, max = ctx.weapon.max + 2 * ctx.weapon.speed, speed = ctx.weapon.speed,
    ssBonus = ctx.weapon.ssBonus, procPpm = ctx.weapon.procPpm, procDirect = ctx.weapon.procDirect, procDot = ctx.weapon.procDot, procPhysical = ctx.weapon.procPhysical }
  raw.wdps = (simChunked(ctx.level, ctx.sheet, w2, ctx.t, SIM_FIGHTS, 11) - base) / 2
  raw.wdps = raw.wdps / S.weaponPart(ctx.spec, ctx.gear.MainHand, "MainHand") -- of a weapon of the usual speed
  local str = raw.str > 0 and raw.str or 0.2
  local w = { sta = 0.2 }
  for k, v in pairs(raw) do w[k] = math.max(0, v / str) end
  w.hitSpellCap = spells
  return w, base, raw.str, each
end

-- ---------- scoring ----------
-- Value of an item for this character, in "main stat points". hand: the slot it is for, where that matters (a
-- weapon in the off hand counts for less than the same one in the main hand). have: the hit and expertise you have
-- without it (`rest`), else it is on top of all you wear.
local function itemValue(ctx, item, hand, have)
  if not item or not item.stats then return 0 end
  local st = item.stats
  local plain = {}
  for k, v in pairs(st) do plain[k] = v end
  if ctx.spec and ctx.spec.sim then
    plain.sp = (plain.sp or 0) + (st.nature or 0)           -- Enhancement's spells are Nature
  elseif ctx.spec and ctx.spec.role == "caster" then
    -- school damage counts mostly for casters (they lean on one or two schools)
    local school = math.max(st.nature or 0, st.fire or 0, st.frost or 0, st.shadow or 0, st.arcane or 0, st.holy or 0)
    plain.sp = (plain.sp or 0) + school * 0.8
  end
  if item.weapon then
    local part = S.weaponPart(ctx.spec, item, hand) -- its speed, and what your spec makes of such a weapon
    if plain.wdps then plain.wdps = plain.wdps * part end
    if plain.rwdps then plain.rwdps = plain.rwdps * part end
  end
  return S.score(ctx.weights, plain, have or ctx.have)
end
E.itemValue = itemValue
-- Your hit and expertise without these pieces of what you wear, and with `on` in their place. A swap is scored from
-- there, the old item as well as the new one: hit that keeps you at the cap is worth as much as hit that gets you there.
local function rest(ctx, off, on)
  local have = { hit = ctx.have.hit, exp = ctx.have.exp, hitPast = ctx.have.hitPast }
  for _, k in ipairs({ "hit", "exp" }) do
    for _, it in pairs(off) do have[k] = have[k] - (it.stats and it.stats[k] or 0) end
    have[k] = math.max(0, have[k]) + (on and on.stats and on.stats[k] or 0)
  end
  return have
end

-- What putting the item on is worth, in main stat points, against what it replaces: gain, the item replaced, and
-- for a weapon what has to come out of your bags with it. Nil when you can't put it to use.
local HAND_ITEM = { INVTYPE_2HWEAPON = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true,
  INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local function fits(ctx, item, hand)
  local loc = item.equipLoc
  if hand == "MainHand" then return loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONMAINHAND" end
  if loc == "INVTYPE_SHIELD" or loc == "INVTYPE_HOLDABLE" then return true end
  return ctx.dualWield and (loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND") or false
end
-- is this bag item the very one asked about? Copies of an item share one link, only a bag item says where it lies
local function same(item, it)
  if item.bag then return item.bag == it.bag and item.slot == it.slot end
  return item.link ~= nil and item.link == it.link
end
-- is it what you wear already (its own tooltip), and not another copy in your bags?
local function worn(ctx, item)
  if item.bag or not item.link then return false end
  for _, it in ipairs(ctx.bags or {}) do if it.link == item.link then return false end end
  for _, slot in ipairs(ns.EQUIPLOC_SLOTS[item.equipLoc]) do
    if ctx.gear[slot] and ctx.gear[slot].link == item.link then return true end
  end
  return false
end
-- the best thing in your bags for a hand, to go with this item
local function partner(ctx, item, hand)
  local best, bestVal, skipped = nil, 0, false
  local have = rest(ctx, { ctx.gear.MainHand, ctx.gear.SecondaryHand }, item)
  for _, it in ipairs(ctx.bags or {}) do
    if not skipped and same(item, it) then
      skipped = true -- that is the item itself; a second copy may go with it
    elseif not it.unusable and not it.needsLevel and fits(ctx, it, hand) then
      local v = itemValue(ctx, it, hand, have)
      if v > bestVal then best, bestVal = it, v end
    end
  end
  return best
end
-- A two-hander fills both hands, so weapons are compared as whole set-ups: a one-hander takes the two-hander's
-- place together with the best off-hand item you have for it, and an off-hand item needs a one-hander beside it.
local function handGain(ctx, item)
  local main, off = ctx.gear.MainHand, ctx.gear.SecondaryHand
  local worn = { main, off }
  local function worth(m, o) return itemValue(ctx, m, "MainHand", rest(ctx, worn)) + itemValue(ctx, o, "SecondaryHand", rest(ctx, worn, m)) end
  local now = worth(main, off)
  if item.equipLoc == "INVTYPE_2HWEAPON" then return worth(item, nil) - now, main or off end
  local twoHander = main ~= nil and not fits(ctx, main, "MainHand")
  local gain, vs, with
  if fits(ctx, item, "MainHand") then
    if twoHander then with = partner(ctx, item, "SecondaryHand") end
    gain, vs = worth(item, twoHander and with or off) - now, main
  end
  if fits(ctx, item, "SecondaryHand") then
    local fromBags = (twoHander or not main) and partner(ctx, item, "MainHand") or nil
    local beside = fromBags or (not twoHander and main) or nil
    local g = beside and worth(beside, item) - now
    if g and (not gain or g > gain) then gain, vs, with = g, twoHander and main or off, fromBags end
  end
  return gain, vs, with
end
local function slotGain(ctx, item)
  if worn(ctx, item) then return 0, item end
  if HAND_ITEM[item.equipLoc] then return handGain(ctx, item) end
  local best, vs
  for _, slot in ipairs(ns.EQUIPLOC_SLOTS[item.equipLoc]) do
    local eq = ctx.gear[slot]
    local have = rest(ctx, { eq })
    local gain = itemValue(ctx, item, nil, have) - itemValue(ctx, eq, nil, have)
    if not best or gain > best then best, vs = gain, eq end
  end
  return best, vs
end

-- DPS change for a two-hander on the simulated spec. Returns gain, DPS, and whether it is the full run.
-- In a background job: the full run, in slices. Anywhere else (quick): fewer fights, set against the same
-- fights of your current weapon's run, so the random numbers match. Results are kept with the base they
-- were measured against (ctx.gains), so no item is simulated twice.
local function simWeaponGain(ctx, item, quick)
  local id = item.link or item.name
  local gains = ctx.gains
  local hit = gains and id and gains[id]
  if hit and (hit.precise or quick) then return hit.gain, hit.dps, hit.precise end
  local cur = ctx.gear.MainHand
  local w = weaponFromItem(item)
  if not w then return nil end
  local delta = {}
  for _, k in ipairs({ "str", "agi", "int", "ap", "crit", "hit", "sp" }) do
    delta[k] = ((item.stats and item.stats[k]) or 0) - ((cur and cur.stats and cur.stats[k]) or 0)
  end
  delta.sp = delta.sp + ((item.stats and item.stats.nature) or 0) - ((cur and cur.stats and cur.stats.nature) or 0)
  local sheet = Sim.applyDelta(ctx.sheet, delta, ctx.level, ctx.t)
  local co, isMain = coroutine.running()
  local gain, dps, precise
  if co and not isMain and not quick then
    dps = simChunked(ctx.level, sheet, w, ctx.t, SIM_FIGHTS, 11)
    gain, precise = dps - ctx.dps, true
  else
    local each
    dps, _, each = simChunked(ctx.level, sheet, w, ctx.t, QUICK_FIGHTS, 11, true)
    local sum, k = 0, #each
    for i = 1, k do sum = sum + (ctx.chunks and ctx.chunks[i] or ctx.dps) end
    gain = dps - sum / k
    dps, precise = ctx.dps + gain, false
  end
  if gains and id then gains[id] = { gain = gain, dps = dps, precise = precise } end
  return gain, dps, precise
end

-- Compare one item to what you wear. Returns {gain, pct, kind, vs, with}: vs is what it replaces, with is what has
-- to come out of your bags beside it (a shield for the one-hander that replaces your two-hander).
-- quick: never start a full simulation (the caller can't wait); a short one is used, or a kept result.
function E.compare(ctx, item, quick)
  if not item or not item.equipLoc or item.equipLoc == "" or item.unusable then return nil end
  if not ns.EQUIPLOC_SLOTS[item.equipLoc] then return nil end
  if ctx.useSim and item.equipLoc == "INVTYPE_2HWEAPON" and ctx.dps then
    local gain, _, precise = simWeaponGain(ctx, item, quick)
    if not gain then return nil end
    return { gain = gain, pct = gain / ctx.dps * 100, kind = "dps", vs = ctx.gear.MainHand and ctx.gear.MainHand.name, rough = not precise }
  end
  local gain, vs, with = slotGain(ctx, item)
  if not gain then return nil end
  local r = { gain = gain, kind = "points", vs = vs and vs.name, with = with and with.name }
  if ctx.useSim and ctx.dps then
    r.gain, r.pct, r.kind = gain * ctx.dpsPerMain, gain * ctx.dpsPerMain / ctx.dps * 100, "dps"
  else
    -- nothing you wear counts for your spec yet (a young caster in plain cloth): no share of it to name, and an upgrade all the same
    r.first = not (ctx.total and ctx.total > 0) and gain > 0 or nil
    r.pct = r.first and 100 or ctx.total and ctx.total > 0 and gain / ctx.total * 100 or 0
  end
  return r
end
-- which of two is the bigger upgrade
function E.better(a, b)
  if a.pct ~= b.pct then return a.pct > b.pct end
  return (a.gain or 0) > (b.gain or 0)
end
-- how much of one, in words
function E.share(r, form) return r.first and "upgrade" or string.format(form or "%+.1f%%", r.pct) end
-- A two-hander for the simulated spec by stat weights alone: no fights, so it is instant, and rough (it can't
-- see a weapon's proc). Tooltips show this until the real figure is in.
local function roughWeapon(ctx, item)
  local gain, vs = slotGain(ctx, item)
  gain = gain * (ctx.dpsPerMain or 0)
  return { gain = gain, pct = gain / ctx.dps * 100, kind = "dps", vs = vs and vs.name, rough = true }
end

-- ---------- the simulated spec's base ----------
-- What the fight simulator works out about your character: what each stat is worth, your DPS, and what each of
-- the guide's weapons would add. It follows from your level, your talents and what you wear, not from your bags.
-- So it is kept until one of those changes, and looting never runs the simulator. (Buffs come and go; the
-- sheet read when the base was measured is the one every comparison against it uses.)
local bases, baseCount = {}, 0
local function baseKey(ctx)
  local p = { tostring(ctx.level) }
  for _, slot in ipairs(ns.SLOTS) do
    local it = ctx.gear[slot]
    p[#p + 1] = it and (it.link or it.name) or "-"
  end
  local keys = {}
  for k in pairs(ctx.t) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do p[#p + 1] = k .. "=" .. tostring(ctx.t[k]) end
  return table.concat(p, "|")
end
local function guideTargets(ctx)
  local targets = {}
  for _, gw in ipairs(D.WEAPONS) do
    if gw.level <= ctx.level + 4 and gw.id ~= (ctx.gear.MainHand and ctx.gear.MainHand.id) then
      local item = { id = gw.id, name = gw.name, equipLoc = "INVTYPE_2HWEAPON", weapon = { min = gw.min, max = gw.max, speed = gw.speed },
        stats = { str = gw.str, agi = gw.agi, int = gw.int, ap = gw.ap, crit = gw.crit, hit = gw.hit, sp = gw.sp } }
      local gain = simWeaponGain(ctx, item)
      if gain and gain > 0 then
        targets[#targets + 1] = { id = gw.id, name = gw.name, level = gw.level, src = gw.src, gain = gain, pct = gain / ctx.dps * 100 }
      end
    end
  end
  table.sort(targets, function(x, y) return x.pct > y.pct end)
  return targets
end
-- fills ctx with the kept base for your gear and talents, measuring it first if there is none (in slices)
local function useBase(ctx)
  local key = baseKey(ctx)
  local base = bases[key]
  if not base then
    base = { sheet = ctx.sheet, have = ctx.have, weapon = ctx.weapon, t = ctx.t, gains = {} }
    base.weights, base.dps, base.dpsPerMain, base.chunks = measureWeights(ctx)
    ctx.weights, ctx.dps, ctx.dpsPerMain, ctx.chunks, ctx.gains = base.weights, base.dps, base.dpsPerMain, base.chunks, base.gains
    base.targets = guideTargets(ctx)
    if baseCount >= 4 then bases, baseCount = {}, 0 end
    bases[key] = base
    baseCount = baseCount + 1
    E.simRuns = (E.simRuns or 0) + 1
  end
  ctx.sheet, ctx.have, ctx.weapon, ctx.t = base.sheet, base.have, base.weapon, base.t
  ctx.weights, ctx.dps, ctx.dpsPerMain, ctx.chunks, ctx.gains = base.weights, base.dps, base.dpsPerMain, base.chunks, base.gains
  return base
end

-- your damage alone, for the character page: one run, kept until your gear or talents change
local dealt = {}
local function damage(ctx)
  local key = baseKey(ctx)
  if bases[key] then return bases[key].dps end
  if dealt.key ~= key then dealt.key, dealt.dps = key, (simChunked(ctx.level, ctx.sheet, ctx.weapon, ctx.t, SIM_FIGHTS, 11)) end
  return dealt.dps
end

-- ---------- full evaluation ----------
local function talentAdviceFor(ctx)
  local advice = {}
  local planned = ns.Talents and ns.Talents.plan and #ns.Talents.plan().order > 0
  if planned then
    for _, n in ipairs(ns.Talents.nextPicks(5, ctx.trees)) do advice[#advice + 1] = { name = n.name, have = n.have, want = n.want } end
  else
    -- no plan: the guide's build for your spec, as far as your level goes (TalentPaths.lua)
    local adv = ns.Talents and ns.Talents.pathAdvice and ns.Talents.pathAdvice(ctx.id.class, ctx.specName, ctx.level, ctx.ranks)
    for i = 1, math.min(5, adv and #adv or 0) do advice[#advice + 1] = adv[i] end
  end
  return advice, planned or false
end
local function publish(recs)
  E.generation = (E.generation or 0) + 1
  recs.gen = E.generation
  ns.state.recs = recs
  if ns.char then ns.char.recommendations = recs end
end
local function evaluate()
  local ctx = E.context(E.yield)
  ctx.tips = {}
  ns.state.specName = ctx.specName
  if ns.char then ns.char.spec = ctx.specName end
  if not E.shown() then
    -- the suggestions are hidden: your spec, your talents and your damage, and nothing about an item
    local dps = ctx.useSim and damage(ctx) or nil
    local advice, planned = talentAdviceFor(ctx)
    ns.state.ctx = nil
    publish({ updated = ns.now(), level = ctx.level, class = ctx.id.class, spec = ctx.specName, role = ctx.spec and ctx.spec.role,
      simulated = ctx.useSim or false, planned = ctx.planned or false, dps = dps, talentAdvice = advice, talentPlan = planned, unspent = ctx.talents.unspent })
    ns.fire("CE_RECS", ns.state.recs)
    return
  end
  local targets = {}
  if ctx.useSim then
    targets = useBase(ctx).targets
  else
    ctx.weights = ctx.spec and S.weightsAt(ctx.id.class, ctx.spec, ctx.level) or { str = 1, agi = 1, int = 1, sta = 0.5 }
  end
  -- overall gear value (for percentages)
  local total, have = 0, rest(ctx, ctx.gear)
  for slot, item in pairs(ctx.gear) do
    total = total + math.max(0, itemValue(ctx, item, slot, have))
    have.hit, have.exp = have.hit + (item.stats and item.stats.hit or 0), have.exp + (item.stats and item.stats.exp or 0)
  end
  ctx.total = total
  -- from here tooltips and reward picks use this context (the one before it served while this was measured)
  ns.state.ctx = ctx
  E.yield()

  -- bag upgrades
  local ups = {}
  for _, item in ipairs(ctx.bags) do
    local r = E.compare(ctx, item)
    if r and r.gain > 0.05 then
      ups[#ups + 1] = { name = item.name, link = item.link, gain = r.gain, pct = r.pct, first = r.first, kind = r.kind, vs = r.vs, with = r.with,
        needsLevel = item.needsLevel, bag = item.bag, slot = item.slot }
    end
    E.yield()
  end
  table.sort(ups, E.better)

  local talentAdvice, planned = talentAdviceFor(ctx)
  if not E.shown() then return end -- (turned off meanwhile)
  local recs = {
    updated = ns.now(), level = ctx.level, class = ctx.id.class, spec = ctx.specName, role = ctx.spec and ctx.spec.role,
    simulated = ctx.useSim or false, planned = ctx.planned or false, dps = ctx.dps, weights = ctx.weights, have = ctx.have, upgrades = ups, weaponTargets = targets,
    talentAdvice = talentAdvice, talentPlan = planned, unspent = ctx.talents.unspent,
  }
  publish(recs)

  -- tell the player about new upgrades once
  if ns.db and ns.db.settings.toasts then
    ns.char.announced = ns.char.announced or {}
    for _, u in ipairs(ups) do
      if u.pct >= 0.5 and not u.needsLevel and u.link and not ns.char.announced[u.link] then
        ns.char.announced[u.link] = true
        local amount = u.kind == "dps" and string.format("+%.1f DPS (%.1f%%)", u.gain, u.pct) or u.first and "nothing you wear helps your spec yet" or string.format("+%.1f%%", u.pct)
        ns.print(u.link .. " in your bags is an upgrade: " .. amount .. (u.vs and (" over " .. u.vs) or "") .. E.withText(u) .. ".")
      end
    end
  end
  ns.fire("CE_RECS", recs)
end

-- Ask for an evaluation. Requests that pile up (a bag event per looted item) become one: only the earliest
-- pending one runs, and it reads your character when it runs, so nothing is missed.
local reqToken, reqAt = 0, nil
function E.request(reason, delay)
  delay = delay or 3
  local at = (GetTime and GetTime() or 0) + delay
  if reqAt and reqAt <= at then return end
  reqAt = at
  reqToken = reqToken + 1
  local token = reqToken
  ns.after(delay, function()
    if token ~= reqToken then return end
    reqAt = nil
    enqueue("evaluate", evaluate)
  end)
end

-- the option: on or off, at once
function E.show(on)
  ns.db.settings.gearSuggestions = on and true or false
  ns.fire("CE_GEAR")
  E.request("gear suggestions", 0.1)
end

ns.on("CE_LOADED", function() E.request("login", 8) end)
-- CE_SPELLS is Core's "your spells really changed"; the client's own SPELLS_CHANGED fires far more often
for _, ev in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED", "CHARACTER_POINTS_CHANGED", "BAG_UPDATE_DELAYED",
  "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "CE_SPELLS" }) do
  ns.on(ev, function() if ev ~= "BAG_UPDATE_DELAYED" or E.shown() then E.request(ev, 4) end end) -- (your bags only matter to the suggestions)
end

-- ---------- tooltip estimates ----------
-- Instant: a line is worked out once per item and kept with the context it was worked out for. A two-hander for
-- the simulated spec needs a fight simulation, which a tooltip must not wait for: it shows the stat-weight
-- estimate (marked ~) at once, the simulation runs in the background, and CE_TIP says when the real line is in.
-- " with <name>": the other half of a weapon set-up, from your bags
function E.withText(r) return r.with and (" with " .. r.with) or "" end
-- What the figure leaves out, in a few words: effects that are no stat. The simulator fights with those of the
-- weapons it knows.
local function leftOut(ctx, item)
  local x = item.extra
  local known = ctx.useSim and item.id and D.WEAPON_BY_ID[item.id]
  if known and (known.procPpm or known.ssBonus) then x = nil end
  local t = {}
  if ctx.useSim and item.stats then -- (two stats the simulator has no numbers for yet)
    if (item.stats.haste or 0) > 0 then t[#t + 1] = "Haste" end
    if (item.stats.exp or 0) > 0 then t[#t + 1] = "Expertise" end
  end
  if x and x.hit then t[#t + 1] = "chance on hit" end
  if x and x.use then t[#t + 1] = "Use effect" end
  if x and x.equip then t[#t + 1] = "Equip effect" end
  if #t == 0 then return "" end
  local last = table.remove(t)
  return " |cffbbbbbb(without its " .. (#t > 0 and table.concat(t, ", ") .. " and " or "") .. last .. ")|r"
end
-- Within so many percent two items are about the same: the figure is an estimate and not as exact as that. The tooltip
-- says so, and calls neither of them better.
local CLOSE = 0.3
local function tipText(ctx, item, r)
  if not r then return nil end
  local all = r.kind == "dps" and ctx.dps or ctx.total or 0
  local close = all > 0 and math.abs(r.pct) < CLOSE
  local color = close and "|cffbbbbbb" or r.gain > 0.05 and "|cff40ff40" or r.gain < -0.05 and "|cffff6060" or "|cffbbbbbb"
  local text
  if r.kind == "dps" then
    text = string.format("%sJLG: %s%+.1f DPS (%+.1f%%)|r", color, r.rough and "~" or "", r.gain, r.pct)
  else
    text = string.format("%sJLG: %s for %s%s|r", color, E.share(r), ctx.specName or "your spec", ctx.planned and " (planned)" or "")
  end
  if close and math.abs(r.gain) > 0.05 then text = text .. "|cffbbbbbb, about the same|r" end
  if r.with then text = text .. "|cffbbbbbb" .. E.withText(r) .. "|r" end
  if item.needsLevel then text = text .. " |cffffd100(at level " .. item.needsLevel .. ")|r" end
  return text .. leftOut(ctx, item)
end
function E.tooltipLine(link)
  if not E.shown() then return nil end
  local ctx = ns.state.ctx
  if not ctx or not ctx.weights or not link then return nil end
  local tips = ctx.tips
  if not tips then tips = {}; ctx.tips = tips end
  local kept = tips[link]
  if kept ~= nil then return kept or nil end
  local item = ns.Items.describe(link)
  if item and ctx.useSim and ctx.dps and item.equipLoc == "INVTYPE_2HWEAPON" and item.weapon and not item.unusable
    and not (ctx.gains and ctx.gains[link] and ctx.gains[link].precise) then
    enqueue("tip:" .. link, function()
      if ns.state.ctx ~= ctx then return end
      simWeaponGain(ctx, item)
      ctx.tips[link] = nil
      ns.fire("CE_TIP", link)
    end)
    return tipText(ctx, item, roughWeapon(ctx, item))
  end
  local text = tipText(ctx, item, item and E.compare(ctx, item, true))
  tips[link] = text or false
  return text
end

-- ---------- dungeon watch list (the tracker shows it while you're inside) ----------
-- Upgrades for your spec (or your planned spec) among: the guide's own picks for this dungeon, and gear
-- seen dropping here (Collector). Plus the dungeon's quests, whose rewards are often the best of the run.
local ALIAS = { ["Krol'dok Stronghold"] = { "Krol'dok" }, ["Blackrock Spire"] = { "LBRS", "UBRS" }, ["Lower Blackrock Spire"] = { "LBRS" } }
local function fromHere(src, name)
  if not src or src == "" then return false end
  if src:find(name, 1, true) then return true end
  for _, a in ipairs(ALIAS[name] or {}) do if src:find(a, 1, true) then return true end end
  return false
end
local function buildWatch(name, key)
  local ctx = ns.state.ctx
  local w = { dungeon = name, items = {}, guide = {}, quests = {} }
  -- quests for this dungeon (your faction and class): these don't hang on what an item is worth
  local dg = D.DUNGEON_BY_NAME and D.DUNGEON_BY_NAME[name]
  if dg and ns.Nav and ns.Nav.dungeonQuests then w.quests = ns.Nav.dungeonQuests(dg.name, ctx and ctx.id or ns.identity()) end
  if not E.shown() then
    ns.state.watch = w
    ns.fire("CE_WATCH", w)
    return
  end
  if not ctx or not ctx.weights then return end
  -- gear seen dropping here
  local c = ns.db and ns.db.collected
  for id, e in pairs(c and c.loot and c.loot[key] or {}) do
    -- shared drops carry no link: rebuild it once the client has the item cached, skip it until then
    if not e.link and ns.Collector then e.link = ns.Collector.itemLink(id) end
    local item = e.link and ns.Items.describe(e.link)
    if item and item.name then
      -- no pcall here: a simulated comparison pauses between slices, and a coroutine can't yield across one
      local r = E.compare(ctx, item)
      if r and r.gain > 0.05 then
        w.items[#w.items + 1] = { name = item.name, link = e.link, pct = r.pct, first = r.first, gain = r.gain, kind = r.kind, vs = r.vs, with = r.with, seen = ns.Collector and ns.Collector.lootSeen(e) or e.n, needsLevel = item.needsLevel }
      end
    end
    E.yield()
  end
  table.sort(w.items, E.better)
  -- the guide's own picks (Enhancement Shaman data)
  if ctx.id.class == "SHAMAN" and ctx.specName == "Enhancement" then
    for _, gw in ipairs(D.WEAPONS or {}) do
      if fromHere(gw.src, name) and gw.id ~= (ctx.gear.MainHand and ctx.gear.MainHand.id) then w.guide[#w.guide + 1] = { id = gw.id, name = gw.name, level = gw.level, src = gw.src } end
    end
    for _, a in ipairs(D.ARMOR_TARGETS or {}) do
      if fromHere(a.src, name) then w.guide[#w.guide + 1] = { id = a.id, name = a.name, level = a.level, src = a.src, slot = a.slot } end
    end
  end
  ns.state.watch = w
  ns.fire("CE_WATCH", w)
end
function E.watch(delay)
  if not ns.Collector then return end
  local name, key = ns.Collector.dungeonName()
  if not name then return end
  ns.after(delay or 1, function() enqueue("watch", function() buildWatch(name, key) end) end)
end
ns.on("ZONE_CHANGED_NEW_AREA", function() E.watch(2) end)
ns.on("CE_RECS", function() E.watch(0.5) end)
ns.on("CE_LOOT", function() if E.shown() then E.watch(1) end end)
