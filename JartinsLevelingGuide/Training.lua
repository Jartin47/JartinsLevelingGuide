-- Training.lua: new skills at your class trainer. Close to a flight master the guide asks whether you want to go and train, when
-- what you could learn saves more time than the way costs (the owner, 2026-12-26: "Asks when you are close to a flight master",
-- "The fastest trainer, including teleports"). A trainer right by your way gets a line in the tracker instead.
-- What a skill is worth comes from the guide's class simulators (TrainingData.lua): how much longer a level takes, at your own level, for
-- who never learned it, is one rank behind with it, or two and more. Until 2.22.0 the guide added up what every missing rank had been worth
-- at the level it came at: for an Enhancement Shaman of 40 Frost Shock still counted the 12% it saves at 20, though by then it saves
-- nothing (the owner, 2026-12-28: "I think this time savings calculation is wrong. I have all the spells that do significant damage").
--   Tr.missing: what you could learn now. Tr.tick: about once a second, with your place (Travel.lua). Tr.put: once you said
--   yes, the way to the trainer goes before the next step (Nav.lua).
local _, ns = ...
local Tr = {}
ns.Training = Tr
local N, T, R, H, Z = ns.Nav, ns.Travel, ns.Roads, ns.Hearth, ns.Zones
local plain = ns.plain

local FROM = 10       -- the level it starts to ask at: before that a trainer is never far
local LEAST = 300     -- seconds the skills have to save over the next two levels,
local OVER = 60       -- and this much more than the detour takes
local PASSING = 120   -- seconds: a trainer no further off your way than this is on your way
local BY_WAY = 700    -- yards from a stop of your way: only these trainers are looked at for that
local NEAR, LEFT = 100, 150 -- yards from a flight master: here it asks, and there the question goes away unanswered
local GOOD = 0.01     -- a skill it asks about again after a No: a hundredth of the time of the next two levels

local function on() return ns.char and not (ns.db and ns.db.settings.training == false) end
local function level() return tonumber(plain(UnitLevel("player"))) or 1 end

-- ---------- your class ----------
local mine -- { skills = { { name, ranks = { { name, rank, level, id, skill, at = its place there } } } }, trainers, specs, hours, loss }
local function class()
  local id, D = ns.identity(), ns.TrainingData
  if mine and mine.class == id.class and mine.race == id.race and mine.faction == id.faction then return mine end
  if not (id.class and D and D.trainers[id.class]) then return nil end
  mine = { class = id.class, race = id.race, faction = id.faction, skills = {}, trainers = {}, specs = D.specs[id.class], hours = D.hours[id.class], loss = {} }
  for name, ranks in D.skills[id.class]:gmatch("([^=;]+)=([^;]+)") do
    local list, rank = {}, 0
    local skill = { name = name, ranks = list }
    for tok in ranks:gmatch("%S+") do
      local jump, rest = tok:match("^(%d+)/(.+)$")
      rank = tonumber(jump) or rank + 1
      local lv, sid = (rest or tok):match("^(%d+):(%d+)$")
      list[#list + 1] = { name = name, rank = rank, level = tonumber(lv), id = tonumber(sid), skill = skill, at = #list + 1 }
    end
    mine.skills[#mine.skills + 1] = skill
  end
  local side, sky = (id.faction or ""):sub(1, 1), N.raceMatch({ match = "sky" }, id)
  mine.portals = {} -- (a Mage's teleports and portals: the portal trainers have them)
  for s, lv, sid, name in (id.class == "MAGE" and D.portals or ""):gmatch("(%a)|(%d+)|(%d+)|([^;]+);") do
    if s == side then mine.portals[#mine.portals + 1] = { name = name, rank = 1, level = tonumber(lv), id = tonumber(sid) } end
  end
  for row in D.trainers[id.class]:gmatch("[^;]+") do
    local s, name, npc, map, x, y, top = row:match("^(%a)|([^|]+)|(%d+)|(%d+)|([%d%.]+)|([%d%.]+)|?(%d*)$")
    if s == "B" or s == side then
      map = tonumber(map)
      -- (Zephras Isle: its trainers are for its own people, and for whoever is there)
      mine.trainers[#mine.trainers + 1] = { name = name, id = tonumber(npc), zone = Z.name(map), x = tonumber(x), y = tonumber(y),
        top = tonumber(top), away = map == 2521 and not sky }
    end
  end
  return mine
end
local function spec(m)
  local name = ns.state and ns.state.specName
  for k, s in ipairs(m.specs) do if s == name then return k end end
  local c = ns.Specs and ns.Specs.CLASSES[m.class]
  for k, s in ipairs(m.specs) do if c and s == c.leveling then return k end end
  return 1
end
-- seconds a level takes, from the simulators: known for every second level from 10 on
local function levelTime(m, k, L)
  if L >= 60 then return 0 end
  local h, i = m.hours[k], (math.max(10, L) - 10) / 2 + 1
  return (h[math.floor(i)] + h[math.ceil(i)]) / 2 * 36
end
-- How much longer a level takes with rank n of a skill (its place in the list; 0: none of them), in thousandths.
local function lost(m, k, s, n, L)
  if not m.loss[k] then
    local t = {}
    for name, list in ns.TrainingData.loss[m.class][k]:gmatch("([^=;]+)=([^;]+)") do
      t[name] = {}
      for lv, v in list:gmatch("(%d+):(%S+)") do
        local row = {}
        for x in v:gmatch("%d+") do row[#row + 1] = tonumber(x) end
        t[name][tonumber(lv)] = row
      end
    end
    m.loss[k] = t
  end
  local even = math.max(10, math.min(60, L - L % 2))
  local row, top = (m.loss[k][s.name] or {})[even], 0
  if not row then return 0 end
  for i, r in ipairs(s.ranks) do if r.level <= even then top = i end end
  if n >= top then return 0 end
  if n == 0 and s.ranks[1].rank == 1 then return row[1] or 0 end -- never learned (a first rank from a quest you have)
  return row[top - n == 1 and 2 or 3] or 0
end
-- Seconds the next two levels take less with rank `to` of a skill than with rank n. (Every skill by itself: a shock that is missing is
-- made up for by the other two. So the sum over several is on the careful side. All 28 specs held back everything since a level at once:
-- 1.8% against a sum of 1.9% after two levels, 4.0 against 3.5 after four, 8.1 against 6.0 after eight, 13.0 against 8.2 after fourteen.)
local function saved(m, k, s, n, to, L)
  local t = 0
  for l = L, L + 1 do t = t + math.max(0, lost(m, k, s, n, l) - lost(m, k, s, to, l)) / 1000 * levelTime(m, k, l) end
  return t
end

-- ---------- what you could learn ----------
local function says(f, id) -- the client's word on one spell
  if not f then return false end
  local ok, yes = pcall(f, id)
  return ok and plain(yes) == true
end
local function knows(ids, id)
  return ids[id] or says(IsPlayerSpell, id) or says(IsSpellKnown, id) or says(C_SpellBook and C_SpellBook.IsSpellKnown, id)
end
Tr.knows = knows
local function nameOf(r) return ns.spellName(r.id) or r.name end
local version, got = 0, nil -- version: goes up with every price and refusal learned
-- The skills a trainer could teach you at your level, the most valuable first, the ranks of each in their order; nil where the client
-- doesn't tell what you know. A higher rank you know counts for the ones below it: the book may only show the highest. from: the rank you
-- have of each (its place in the list), gain: the seconds it saves over the next two levels, all its ranks learned.
function Tr.missing()
  local m, L = class(), level()
  local book, ids = ns.knownSpells()
  if not m or not next(book) then return nil end
  local k = spec(m)
  if got and got.m == m and got.L == L and got.book == book and got.k == k and got.v == version then return got end
  got = { m = m, L = L, book = book, k = k, v = version, portal = {}, from = {}, gain = {} }
  local never, key, last = ns.char and ns.char.untaught or {}, {}, {}
  for _, s in ipairs(m.skills) do
    local top = 0
    for i = #s.ranks, 1, -1 do if knows(ids or {}, s.ranks[i].id) then top = i; break end end
    if top == 0 then
      local named, first = book[nameOf(s.ranks[1])] or book[s.name], s.ranks[1].rank == 1
      -- in the book under a number the guide doesn't have: taken as known. A skill whose first rank comes from a quest: only
      -- once you have that.
      if (named and first) or (not named and not first) then top = #s.ranks end
    end
    for i = top + 1, #s.ranks do
      local r = s.ranks[i]
      if r.level > L or never[r.id] then break end
      got[#got + 1] = r; key[#key + 1] = r.id
      got.from[s], last[s] = top, r
    end
    if last[s] then got.gain[s] = saved(m, k, s, top, last[s].at, L) end
  end
  table.sort(got, function(a, b)
    local s, t = a.skill, b.skill
    if s == t then return a.at < b.at end
    if got.gain[s] ~= got.gain[t] then return got.gain[s] > got.gain[t] end
    if last[s].level ~= last[t].level then return last[s].level > last[t].level end
    return last[s].id < last[t].id
  end)
  for _, r in ipairs(m.portals) do if r.level <= L and not knows(ids or {}, r.id) and not book[nameOf(r)] then got.portal[#got.portal + 1] = r end end
  got.key = L .. ":" .. k .. ":" .. table.concat(key, ",")
  return got
end
-- Those you can pay for, as far as the prices are known (a trainer's window tells them): the list, with saves = seconds over the
-- next two levels, cost, and open = how many prices the guide hasn't seen yet
local function payable(list)
  local m, k = list.m, list.k
  local money = tonumber(plain(GetMoney and GetMoney())) or math.huge
  local prices, out, to = ns.db and ns.db.trainCost or {}, { cost = 0, open = 0, money = money, saves = 0 }, {}
  for _, r in ipairs(list) do
    local c, s = prices[r.id], r.skill
    if to[s] ~= false and (not c or out.cost + c <= money) then
      out[#out + 1] = r
      out.cost, out.open = out.cost + (c or 0), out.open + (c and 0 or 1)
      to[s] = r.at
    else -- (without this rank nobody teaches you the next)
      if to[s] then out.saves = out.saves + saved(m, k, s, list.from[s], to[s], list.L) end
      to[s] = false
    end
  end
  for _, r in ipairs(out) do
    local s = r.skill
    if to[s] == r.at then out.saves = out.saves + saved(m, k, s, list.from[s], r.at, list.L) end
  end
  return out
end
-- "Ghost Wolf, Frost Shock, Lightning Bolt (Rank 4) and 3 more": each skill once, with its highest rank
local function names(list, most)
  local top, order, out = {}, {}, {}
  for _, r in ipairs(list) do
    if not top[r.name] then order[#order + 1] = r.name end
    if not top[r.name] or r.rank > top[r.name].rank then top[r.name] = r end
  end
  for i, name in ipairs(order) do
    local r = top[name]
    if i <= most then out[i] = nameOf(r) .. (r.rank > 1 and (" (" .. (RANK or "Rank") .. " " .. r.rank .. ")") or "") end
  end
  if #order > most then return table.concat(out, ", ") .. " and " .. (#order - most) .. " more" end
  if #out < 2 then return out[1] or "" end
  return table.concat(out, ", ", 1, #out - 1) .. " and " .. out[#out]
end
local function coins(c)
  local g, s = math.floor(c / 10000), math.floor(c % 10000 / 100)
  local t = {}
  if g > 0 then t[1] = g .. "g" end
  if s > 0 then t[#t + 1] = s .. "s" end
  if c % 100 > 0 and g == 0 then t[#t + 1] = c % 100 .. "c" end
  return #t > 0 and table.concat(t, " ") or "nothing"
end

-- ---------- the way there ----------
local function fits(e, here, L)
  if (e.top and L > e.top + 1) or (e.away and here.zone ~= e.zone) then return nil end
  if not R.known(e.at) then e.at = T.place({ zone = e.zone, x = e.x, y = e.y }) end
  return R.known(e.at) and e.at or nil
end
local function target(st) -- where the way leads after the trainer
  local p = N.place(st)
  p = p and p.zone and p.x and T.place({ zone = p.zone, x = p.x, y = p.y })
  return R.known(p) and p or nil
end
-- The trainer with the shortest detour: { trainer, there, by, extra } (H.detours); nil where no way is known. near: spots he
-- has to stand close to.
local function best(here, dest, near, pause)
  local m, L, list, spots = class(), level(), {}, {}
  for _, e in ipairs(m and m.trainers or {}) do
    local at, close = fits(e, here, L), not near
    for _, s in ipairs(at and near or {}) do
      if (R.yards(s, at) or math.huge) <= BY_WAY then close = true; break end
    end
    if at and close then list[#list + 1] = e; spots[#spots + 1] = at end
  end
  if #list == 0 then return nil end
  local top
  for i, d in ipairs(H.detours(here, spots, dest or here, pause) or {}) do
    if d and (not top or d.extra < top.extra) then top = d; top.trainer = list[i] end
  end
  return top
end

-- ---------- on your way ----------
local passing -- the trainer right by your way: { trainer, extra }
local pass = { t = 0 } -- the last look: for what, from where, when
local function setPassing(e)
  if (e and e.trainer) ~= (passing and passing.trainer) then H.changed() end
  passing = e
end
local function byTheWay(p, list, st)
  local yd = pass.at and R.yards(pass.at, p)
  local key = st.key .. "|" .. list.key
  if key == pass.key and GetTime() - pass.t < ((yd and yd < 300) and 120 or 20) then return end
  pass = { key = key, at = p, t = GetTime() }
  local dest = target(st)
  local near = R.stops(T.route(st, p))
  near[#near + 1] = p; near[#near + 1] = dest
  ns.Engine.queueJob("trainer by the way", function()
    local e = best(p, dest, near, ns.Engine.yield)
    if pass.key == key then setPassing(e and e.extra <= PASSING and e or nil) end
  end)
end
function Tr.tip() return passing and passing.trainer end
-- your trainers in the zone you are in
function Tr.here()
  local m, loc, out = class(), ns.readLocation(), {}
  for _, e in ipairs(m and loc and m.trainers or {}) do if e.zone == loc.zone or e.zone == loc.realZone then out[#out + 1] = e end end
  return out
end
function Tr.tipText()
  local list = passing and Tr.missing()
  list = list and payable(list)
  if not list or #list == 0 then return nil end
  local C, e = ns.UI.COLORS, passing.trainer
  return C.GOLD .. "Your trainer is on your way:|r " .. C.GREY .. e.name .. ", " .. e.zone .. ". New for you: " .. names(list, 3) .. "."
end

-- ---------- the question ----------
local refused        -- after a No: the skills you could learn then, by number (gone at the next login)
local waiting, looked -- the flight master the question on the window was asked at; what the last look at one was for
local function refuse(list)
  refused = {}
  for _, r in ipairs(list) do refused[r.id] = true end
end
local function again(list) -- after a No: is there a new skill worth asking about?
  if not refused then return true end
  local least = GOOD * (levelTime(list.m, list.k, list.L) + levelTime(list.m, list.k, list.L + 1))
  for _, r in ipairs(list) do if not refused[r.id] and list.gain[r.skill] >= least and least > 0 then return true end end
  return false
end
function Tr.fresh() refused, looked = nil, nil end -- (a new session)
local function minutes(s) return math.max(1, math.floor(s / 60 + 0.5)) end
function Tr.start(e)
  waiting = nil
  setPassing(nil)
  N.hand = N.hand + 1
  ns.char.training = { id = e.id, t = ns.now() }
  N.mine()
end
local function ask(node, e, list, can)
  local C = ns.UI.COLORS
  local price = can.open == 0 and ("They cost " .. coins(can.cost) .. ". You have " .. coins(can.money) .. ".")
    or can.cost > 0 and (can.open .. " of the prices are not known yet, the others come to " .. coins(can.cost) .. ".")
    or "What they cost, the guide sees at your first visit."
  waiting = node
  ns.Ask.put({ key = "training", rank = 3,
    text = "New skills are waiting at your trainer: " .. C.GOLD .. names(can, 4) .. "|r. They save you about " .. minutes(can.saves)
      .. " minutes over the next two levels.\n\nThe quickest is " .. C.GOLD .. e.trainer.name .. "|r, " .. e.trainer.zone .. ": " .. minutes(ns.Hearth.alone(ns.Travel.map.quick(), e.trainer.at, e.by) or e.there % R.DREAD)
      .. " min away" .. (e.by and (" with " .. e.by.name) or "") .. ", and " .. minutes(e.extra) .. " min more on your way in all. Go and train first?\n\n"
      .. C.GREY .. price .. "|r",
    buttons = { { YES or "Yes", function() Tr.start(e.trainer) end }, { NO or "No", function() waiting = nil; refuse(list) end } },
    closed = function() waiting = nil; refuse(list) end })
end
local function leave() -- you moved on without an answer
  looked = nil
  if waiting then waiting = nil; ns.Ask.drop("training") end
end
Tr.leave = leave
local function flightMaster(p, list, st)
  local node = R.flightAt(p, waiting and LEFT or NEAR)
  if not node or (waiting and waiting ~= node) then leave() end
  if not node then return end
  if waiting or list.L < FROM or not (ns.char.taxiKnown or {})[node] or not again(list) then return end
  local can = payable(list)
  local key = node .. "|" .. st.key .. "|" .. list.key
  if can.saves < LEAST or key == looked then return end
  looked = key
  ns.Engine.queueJob("training", function()
    local e = best(p, target(st), nil, ns.Engine.yield)
    if not e or e.extra <= PASSING or can.saves < e.extra + OVER or looked ~= key or waiting then return end
    ask(node, e, list, can)
  end)
end
-- the menu: to the trainer now, whatever it costs
function Tr.go()
  local here, cur = T.map.read(), N.latest()
  if not here then return end
  ns.Engine.queueJob("training", function()
    local e = best(here, cur and cur.step and target(cur.step), nil, ns.Engine.yield)
    if e then ns.Ask.drop("training"); Tr.start(e.trainer) else ns.print("The guide knows no way to a trainer of yours from here.") end
  end)
end
-- how many skills are waiting, for the menu
function Tr.count()
  local list = on() and Tr.missing()
  return list and #list or 0
end

-- ---------- the way to the trainer, once you said yes ----------
local step
local function learned() -- nothing left to learn, or you have been there
  ns.char.training = nil
  H.anew()
  step = nil
end
-- The answer of Nav.lua, with the trainer before its next step.
function Tr.put(res)
  local go = ns.char and ns.char.training
  if not go or not on() or (IsInInstance and IsInInstance()) then return end
  local m, e = class(), nil
  for _, x in ipairs(m and m.trainers or {}) do if x.id == go.id then e = x end end
  local key, list, c = "training:" .. tostring(go.t), Tr.missing(), ns.char
  if not e or (list and #list == 0) then learned(); return end
  if c.manualDone[key] or (c.ui.skipped and c.ui.skipped[key]) then return end -- (Undo in the menu brings it back)
  if not step or step.key ~= key then
    local arc = { key = "training", title = "New skills", zone = e.zone, steps = {}, route = { id = "training", title = "New skills", arcs = {} } }
    step = { a = "train", key = key, npc = e.name, npcId = e.id, zone = e.zone, x = e.x, y = e.y, arc = arc, si = 1 }
    arc.steps[1] = step
  end
  local what = list and payable(list)
  if not what or #what == 0 then what = list end
  step.text = "Train with " .. e.name .. (what and (": " .. names(what, 4)) or "") .. "."
  for _, r in ipairs(list and list.portal or {}) do -- (a Mage's teleport to that city: its portal trainer stands close by)
    if e.zone:find(r.name:match(": (.+)$"), 1, true) then step.text = step.text .. " The portal trainer there has " .. nameOf(r) .. "." end
  end
  if res.beside then res.dungeonSide, res.beside, res.besideStep = res.step, nil, nil -- (the dungeon quest by your way: back on its own line)
  else res.story, res.storyUpcoming = res.step, res.upcoming end
  res.step, res.training, res.upcoming = step, go, {}
end

-- ---------- about once a second ----------
function Tr.tick(p)
  if InCombatLockdown and InCombatLockdown() then return end
  local list = on() and R.known(p) and Tr.missing()
  local cur = list and #list > 0 and N.latest()
  if not (cur and cur.step) or cur.training then
    leave(); pass.key = nil
    if passing then setPassing(nil) end
    return
  end
  byTheWay(p, list, cur.step)
  flightMaster(p, list, cur.step)
end

-- ---------- the trainer's window ----------
-- It tells what each skill costs, and what this trainer doesn't have for you after all.
local KIND = { available = true, unavailable = true, used = true, header = true }
local window -- { npc, [name] = { { rank, level, kind, cost } } }: the last thing it showed
local function number(f, i)
  if not f then return nil end
  local ok, v = pcall(f, i)
  return ok and tonumber(plain(v)) or nil
end
local function offered(r)
  for _, o in ipairs(window[nameOf(r)] or window[r.name] or {}) do
    if o.rank == r.rank or (not o.rank and (o.level == r.level or not o.level)) then return o end
  end
end
local function read()
  local n = number(GetNumTrainerServices) or 0
  if n < 1 or not GetTrainerServiceInfo then return end
  window = { npc = ns.unitId("npc") or window and window.npc }
  for i = 1, math.min(n, 600) do
    -- name, then the rank in words (older clients), what it is to you, and more
    local a = { pcall(GetTrainerServiceInfo, i) }
    local name, kind, rank = plain(a[2]), nil, nil
    for j = 3, 6 do
      local v = plain(a[j])
      if type(v) == "string" then
        if KIND[v] then kind = v elseif #v < 24 then rank = rank or tonumber(v:match("(%d+)%D*$")) end
      end
    end
    if a[1] and type(name) == "string" and kind ~= "header" then
      window[name] = window[name] or {}
      table.insert(window[name], { rank = rank, level = number(GetTrainerServiceLevelReq, i), kind = kind, cost = number(GetTrainerServiceCost, i) })
    end
  end
  local m = class()
  if not (m and ns.db) then return end
  for _, e in ipairs(m.trainers) do if e.id == window.npc then window.mine, window.full = true, not e.top end end
  ns.db.trainCost = ns.db.trainCost or {}
  for _, s in ipairs(m.skills) do
    for _, r in ipairs(s.ranks) do
      local o = offered(r)
      if o then
        window.mine = true
        if o.kind == "available" and ns.char and (ns.char.untaught or {})[r.id] then ns.char.untaught[r.id] = nil; version = version + 1 end
        if o.cost and o.kind ~= "used" and ns.db.trainCost[r.id] ~= o.cost then ns.db.trainCost[r.id] = o.cost; version = version + 1 end
      end
    end
  end
  if ns.db.api then ns.db.api.trainerRead = n end
end
local function closed()
  if not (window and window.mine and ns.char) then window = nil; return end
  -- A skill this trainer doesn't have for you (one that needs a talent, say) is not offered again. Of several ranks only the
  -- lowest: the others wait for it.
  local list, low = Tr.missing() or {}, {}
  for _, r in ipairs(list) do if not low[r.name] or r.rank < low[r.name].rank then low[r.name] = r end end
  for _, r in pairs(window.full and low or {}) do
    local o = offered(r)
    if not o or o.kind == "unavailable" then
      ns.char.untaught = ns.char.untaught or {}
      ns.char.untaught[r.id] = true
      version = version + 1
    end
  end
  window = nil
  leave()
  refuse(Tr.missing() or {}) -- (what you left there, you left on purpose)
  setPassing(nil)
  if ns.char.training then learned(); ns.fire("CE_NAV") end
end
local TRAINER = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Trainer or 7
local function shown() window = nil; read(); ns.after(0.5, read) end -- (what it shows can come a moment later)
ns.on("TRAINER_SHOW", shown)
ns.on("TRAINER_UPDATE", read)
ns.on("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind) if kind == TRAINER then shown() end end)
-- (a moment later: the book has the last skill by then)
ns.on("TRAINER_CLOSED", function() ns.after(1, closed) end)
ns.on("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind) if kind == TRAINER then ns.after(1, closed) end end)
