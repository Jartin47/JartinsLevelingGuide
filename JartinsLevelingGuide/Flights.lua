-- Flights.lua: the flight paths you don't have yet. "The next thing we need to add is telling the player when to pickup flight points.
-- Directing them to undiscovered flight points when knowing that flight point would save time" (the owner, 2026-12-28). The arrow leads
-- to a flight master before the next step when his path makes the next trips shorter by more than the way round by him takes, and no
-- later trip passes him more cheaply, or when he stands right beside your way. While your next step is in the zone you are in, none takes
-- you out of it, whatever it saves: that one gets its turn when you leave the zone anyway.
-- (Measured on the way from 1 to 60, all 56 races and classes: 1.9 of 78.7 hours of travel saved, by about 29 stops, 14 of them beside
-- the way. With every path within 45 seconds of the way it was 1.3; every path there is, known from the start, would save 3.8.)
--   Fl.find: looks at your next trips (Hearth.lua, H.ahead) with each path you could get and without it. Fl.tick: about once a second,
--   with your place (Travel.lua): a look in the background whenever your step, your zone or your paths have changed. When your next step
--   changes while the arrow leads to one, he is looked at again: he stays if he is right for that step too, or another takes his place.
--   Fl.put: the way there goes before the next step (Nav.lua), until you have the path, skip it, or go on past it.
-- Only along safe ways, and never in a zone above your level.
local _, ns = ...
local Fl = {}
ns.Flights = Fl
local N, T, R, H = ns.Nav, ns.Travel, ns.Roads, ns.Hearth
local HUGE = math.huge

local AHEAD = 30     -- how many places it looks ahead, as for your home
-- One in the zone you are in is looked at further: "It was a short detour to go get it and it never recommended I go get it" (the owner,
-- 2026-12-31, among the screechers of Feralas). Thirty errands in and round Tanaris stood before the chapters of Feathermoon.
local PLACES = 150   -- so many places (at 45 the whole list has about 70, and 18 of the trips between them are worth a flight)
local SOON = 5       -- and it waits for a later trip that passes him more cheaply only when that is one of the next so many, or leads right past him:
                     -- to fetch him by a way round (BESIDE) levels from now is no reason to leave him out when he is near
local BY = 15        -- seconds: no further off your way than this, he is worth it whatever his path saves
local BESIDE = 45    -- seconds: "right by your way"; and no further than this to one whose path you may have already (blind)
local FAR = 480      -- seconds: further off than this he isn't looked at
local LEAST = 120    -- seconds the next trips have to get shorter by, beyond what the way round by him takes
local LONG = 150     -- seconds: no flight makes a shorter trip quicker
local NEAR = 2400    -- yards from your way: only these are looked at
local TOWN = 150     -- yards: whoever stops this close to a flight master has his path from then on
local MOST = 6       -- how many are looked at in full
local TIMES = 1      -- what a path saves on the trips looked at counts so many times: it goes on saving after them
local PAST = 90      -- seconds the way there has grown by again: you went on without it
local THERE = 40     -- yards from him,
local STOOD = 60     -- and this many seconds without his path: he has none for you
local PAUSE = 10     -- seconds between two looks
local YOUNG = 15     -- below this level the guide has been with you from the start, or missed next to nothing: a flight path or two

local go             -- where it leads now: { id, name, zone, x, y, extra, saves, by, st = the step it was chosen for, least = the shortest his way was, at = there since }
local left = {}      -- those you went on past (until the next login)
local key, want, at  -- what the last look was for, what is needed for it, when it was

local function on() return ns.char and not (ns.db and ns.db.settings.flightPaths == false) end
local function known() return ns.char.taxiKnown or {} end
local function level() return tonumber(ns.plain(UnitLevel("player"))) or 1 end
-- (your level where the client tells it, else nil: just after the login it may not yet, and nobody is young for that)
local function young()
  local l = tonumber(ns.plain(UnitLevel("player")))
  return l and l >= 1 and l < YOUNG and l or nil
end
local function spotOf(st)
  local p = st and N.place(st)
  p = p and p.zone and p.x and T.place({ zone = p.zone, x = p.x, y = p.y })
  return R.known(p) and p or nil
end
local function leadsOut(zone, here, first) -- out of the zone you are in, where your next step is as well
  return here and first and here.zone and here.zone == first.zone and zone ~= here.zone or false
end
local function off(id) -- skipped in the menu, or passed by
  local c, k = ns.char, "flight:" .. id
  return left[id] or c.manualDone[k] or (c.ui.skipped or {})[k] or false
end
-- Does the guide know which paths you have on that continent? The game tells them only at a flight master, all of that continent at once
-- (Travel.lua notes it in char.taxiMaps: true; a number there is the level at which the guide met you, Fl.tick). Two that are known tell of such a look as well. Where it doesn't know, it leads only to one
-- right by your way: that shows it the others.
local function told(cont)
  if young() or (ns.char.taxiMaps or {})[cont] then return true end
  local n, have = 0, known()
  for _, h in ipairs(R.masters()) do if h.cont == cont and have[h.id] then n = n + 1 end end
  return n >= 2
end
Fl.told = told
-- Is a path you don't have by its list surely new to you? Not where the guide met you after level 1 and has seen no flight map there since: what you had
-- by then it doesn't know.
local function sure(cont)
  local seen = (ns.char.taxiMaps or {})[cont]
  return not (type(seen) == "number" and seen > 1)
end
local function with(paths, ...)
  local out = {}
  for id in pairs(paths) do out[id] = true end
  for _, id in ipairs({ ... }) do out[id] = true end
  return out
end

-- The flight master to go to before the next step, or nil. here: your place. cur: the guide's answer. pause: called between two searches.
-- { h = his place, there = seconds to him, extra = how much longer the way to the next step gets by him, saves = how much shorter the
-- trips after it get, to = which of them: { zone = where that one goes, secs = what it saves } each, the last first, by = he is right by your
-- way, blind = you may have his path already }
function Fl.find(here, cur, pause)
  local first = cur and spotOf(cur.behind or cur.step)
  if not first or not R.known(here) then return nil end
  -- (in the middle of the next step's work only one right by your way: what is begun is finished first)
  local st = cur.behind or cur.step
  local most = here.zone == first.zone and N.begun(st) and BY or FAR
  pause = pause or function() end
  local L, have, list = level(), known(), {}
  -- (with your Hearthstone or a spell first, as the arrow shows it, there is no way there to stop on: only what is near you)
  local plan = T.route(cur.behind or cur.step, here)
  local cast = plan and plan.kind == "cast" and not H.declined(plan, here) and plan.eta
  pause()
  local way = cast and {} or R.stops(R.plan(here, first, true))
  way[#way + 1] = here
  if not cast then way[#way + 1] = first end
  pause()
  for _, h in ipairs(R.masters()) do
    if not have[h.id] and not off(h.id) and not R.tooHigh(h.zone, L) and not leadsOut(h.zone, here, first) then
      for _, p in ipairs(way) do if (R.yards(p, h) or HUGE) < NEAR then list[#list + 1] = { h = h, blind = not told(h.cont) }; break end end
    end
  end
  if #list == 0 then return nil end
  -- the way to each, and what the trip to the next step takes with a stop there
  local from = R.from(here, have, pause)
  local straight = cast or from(first)
  if not straight then return nil end
  for i = #list, 1, -1 do
    local e = list[i]
    e.there = from(e.h)
    if not e.there or e.there > straight + FAR then table.remove(list, i) end
  end
  table.sort(list, function(a, b) if a.there ~= b.there then return a.there < b.there end return a.h.id < b.h.id end)
  for i = #list, MOST + 1, -1 do list[i] = nil end
  for i = #list, 1, -1 do
    local e = list[i]
    local on = cast or R.from(e.h, with(have, e.h.id), pause)(first)
    e.extra = on and e.there + on - straight
    if not on or e.extra > math.min(most, e.blind and BESIDE or FAR) then table.remove(list, i) end
  end
  if #list == 0 then return nil end
  -- the trips after it, with the paths you will have by then: those where you stop
  local mine, near = {}, false
  for _, e in ipairs(list) do mine[e.h.id], e.near = true, e.h.zone == here.zone; near = near or e.near end
  local stops, later = H.ahead(cur, near and PLACES or AHEAD + 1, nil, pause), with(have)
  for _, h in ipairs(R.masters()) do
    pause()
    if not later[h.id] and not mine[h.id] and not off(h.id) then
      for i = 1, math.min(#stops, AHEAD + 1) do if (R.yards(stops[i], h) or HUGE) < TOWN then later[h.id] = true; break end end
    end
  end
  local trips, close = {}, 0 -- (close: how many of them count for one in another zone)
  for i = 2, #stops do
    pause()
    local a, b = stops[i - 1], stops[i]
    local yd = R.yards(a, b)
    local t = { a = a, b = b, secs = yd and yd * 1.28 / T.walkSpeed() or HUGE }
    if t.secs > LONG then t.long, t.secs = true, R.from(a, later, pause)(b) end
    if t.secs then trips[#trips + 1] = t end
    if i <= AHEAD + 1 then close = #trips end
  end
  local best
  for _, e in ipairs(list) do
    local all = with(later, e.h.id)
    local out, into, walk = R.from(e.h, all, pause), R.to(e.h, all, pause), R.to(e.h, later, pause)
    -- what is saved once you have it, trip by trip; and what fetching it on one of them would take
    local sum, rest, to = 0, {}, {}
    for i = e.near and #trips or close, 1, -1 do
      pause()
      local t = trips[i]
      local on = out(t.b)
      local a = on and walk(t.a)
      local more = a and a + on - t.secs or HUGE
      -- (below nothing when one flies on from him at once: with something left to do in this zone, he is fetched then, not by a way there and back)
      rest[i] = { saves = sum, extra = here.zone == first.zone and more or math.max(0, more) }
      if t.long and on then
        local b = into(t.a)
        if b and b + on < t.secs then sum = sum + t.secs - b - on; to[#to + 1] = { zone = t.b.zone, secs = t.secs - b - on } end
      end
    end
    -- (flying on from him at once can make this very trip shorter: extra is below nothing then)
    e.saves = e.blind and 0 or sum + math.max(0, -e.extra)
    local gain = TIMES * sum - e.extra
    local now = gain >= LEAST
    local n = 0
    for i, r in ipairs(now and rest or {}) do
      if trips[i].long then n = n + 1 end
      if (not e.near or n <= SOON or r.extra <= BESIDE) and TIMES * r.saves - r.extra > gain then now = false; break end
    end
    e.by, e.to = e.extra <= BESIDE, not e.blind and to or nil
    if (now or e.blind or e.extra <= BY) and not best then best = e end -- (the nearest of those that are worth it; the others get their turn)
  end
  return best
end

-- ---------- the way there ----------
local step
local function behind(cur) -- the guide's own next step
  cur = cur or N.latest()
  local st = cur and (cur.behind or cur.step)
  return st and st.key
end
function Fl.start(e)
  local h = e.h
  -- (his spot on the zone's own map)
  local _, l, t = T.map.toCont(h.zone, 0, 0)
  local _, r, b = T.map.toCont(h.zone, 100, 100)
  if not (l and r and r ~= l and b ~= t) then return false end
  go = { id = h.id, name = h.name, st = behind(), blind = e.blind, zone = h.zone, x = (h.cx - l) / (r - l) * 100, y = (h.cy - t) / (b - t) * 100, extra = e.extra, saves = e.saves, by = e.by, to = e.to }
  step = nil
  ns.fire("CE_NAV")
  return true
end
local function over() go, step = nil, nil; H.anew() end
local function drop() if go then over(); ns.fire("CE_NAV") end end
function Fl.going() return go end
local function minutes(s) return math.max(1, math.floor(s / 60 + 0.5)) end
-- The answer of Nav.lua, with the flight master before its next step.
function Fl.put(res, loc)
  if not go or not res.step or not on() or (IsInInstance and IsInInstance()) then return end
  if known()[go.id] or off(go.id) or res.step.path and res.step.pathId == go.id then over(); return end -- (or the next step asks for that very path)
  -- (something has come up in the zone you are in since: that first. In the air a zone you only fly over is none)
  if leadsOut(go.zone, loc, N.place(res.step)) and not (UnitOnTaxi and UnitOnTaxi("player")) then over(); return end
  if not step then
    local arc = { key = "flight", title = "New flight path", zone = go.zone, steps = {}, route = { id = "flight", title = "New flight path", arcs = {} } }
    step = { a = "fly", key = "flight:" .. go.id, master = go.id, zone = go.zone, x = go.x, y = go.y, arc = arc, si = 1, town = go.name,
      text = "Talk to the flight master: " .. (go.blind and "the guide hasn't seen your flight map on this continent yet."
        or go.name .. (sure((R.hub(go.id) or {}).cont) and " is a new flight path for you." or " may be a new flight path for you.")) }
    arc.steps[1] = step
  end
  local up = { res.step }
  for _, st in ipairs(res.upcoming or {}) do up[#up + 1] = st end
  res.behind, res.flight, res.step, res.upcoming = res.step, go, step, up
end
-- Who the flight master of a path is: { name, id = the number of the NPC, zone }. "Active targets needs to include the flight master" (the owner,
-- 2026-12-31). First whom you talked to there yourself (Collector.lua), by their number: a record without one comes after the list (FlightNames.lua),
-- as does whom another copy of the guide met.
local THIS = 80 -- yards: no further from where the flight path is than this
local function fits(name) return type(name) == "string" and #name > 1 and #name <= 40 and not name:find("[%c%[%];/|]") end -- (it goes into a macro)
function Fl.master(id)
  local h = R.hub(id)
  if not h then return nil end
  local own, others, od, sd = nil, nil, THIS, THIS
  for key, f in pairs(ns.db and ns.db.collected and ns.db.collected.flight or {}) do
    local name = type(f) == "table" and (f.name or key)
    if fits(name) and f.x and ns.Zones.name(f.zone) == h.zone and (h.side == "B" or not f.faction or f.faction:sub(1, 1) == h.side) then
      local d = R.yards(T.place({ zone = h.zone, x = f.x, y = f.y }), h)
      local e = { name = name, id = tonumber(key), zone = h.zone }
      if d and f.shared and d < sd then others, sd = e, d elseif d and not f.shared and d < od then own, od = e, d end
    end
  end
  local l = ns.FlightNames and ns.FlightNames[id]
  return own and own.id and own or l and { name = l[1], id = l[2], zone = h.zone } or own or others
end
-- where the trips go that it makes shorter: the two zones where it saves the most, in the order you come there
local function zonesOf(to)
  local all, l = {}, {}
  for i = #(to or {}), 1, -1 do
    local z = to[i].zone
    if z and not all[z] then all[z] = { zone = z, secs = 0, at = #l }; l[#l + 1] = all[z] end
    if z then all[z].secs = all[z].secs + to[i].secs end
  end
  table.sort(l, function(a, b) if a.secs ~= b.secs then return a.secs > b.secs end return a.at < b.at end)
  local a, b = l[1], l[2]
  if b and b.at < a.at then a, b = b, a end
  return a and a.zone .. (b and " and " .. b.zone or "")
end
-- what the tracker says about it
function Fl.note()
  if not go then return nil end
  local many, zones = minutes(go.saves), zonesOf(go.to)
  local n = many .. (many == 1 and " minute" or " minutes")
  local saves = go.saves >= 60 and (zones and "So you can fly on your next trips to " .. zones .. ": that saves you about " .. n or "It saves you about " .. n .. " on the way ahead") or nil
  local costs = go.by and "it is right by your way" or ("it takes about " .. minutes(go.extra) .. " more now")
  return (saves and (saves .. ", and " .. costs) or (costs:gsub("^%l", string.upper))) .. ". Right-click, Skip this step, to leave it out."
end

-- ---------- about once a second ----------
function Fl.fresh() left, key, at = {}, nil, nil end -- (a new session)
local function look(p, cur)
  local st = cur.behind or cur.step
  local k = st.key .. "|" .. tostring(p.zone) .. "|" .. (T.version or 0)
  if k == key or not go and at and GetTime() - at < PAUSE and GetTime() >= at then return end
  key, at = k, GetTime()
  want = { p = p, cur = cur, st = st, k = k }
  -- (a look that is still waiting in line takes the newest, one that is at work is done for nothing)
  ns.Engine.queueJob("flights", function()
    local w = want
    want = nil
    local e = w and Fl.find(w.p, w.cur, ns.Engine.yield)
    if not w or key ~= w.k or behind() ~= w.st.key then key = nil; return end
    if not e then drop()
    elseif go and go.id == e.h.id then go.st, go.extra, go.saves, go.by, go.to, go.least = w.st.key, e.extra, e.saves, e.by, e.to, nil
    else Fl.start(e) end
  end)
end
function Fl.tick(p)
  local c, l = ns.char, young()
  if c and l and not c.taxiMet then
    -- (all your paths on both continents from now on, under the maps' numbers. Until 2.28.1 both said true from the first look on, as if you had opened
    -- both flight maps: that is put right once. The level the guide met you at is then the one before the first you have gained with it)
    local m, first = c.taxiMaps, (c.levelLog or {})[1]
    if not m then c.taxiMaps = { [1414] = l, [1415] = l }
    elseif m[1414] == true and m[1415] == true then
      l = first and tonumber(first.level) and math.max(1, math.min(l, first.level - 1)) or l
      c.taxiMaps = { [1414] = l, [1415] = l }
    end
    c.taxiMet = true
  end
  if InCombatLockdown and InCombatLockdown() or IsInInstance and IsInInstance() then return end
  local cur = N.latest()
  if not on() then drop(); return end
  if not (cur and cur.step and R.known(p)) then return end
  if not go or go.st ~= behind(cur) then look(p, cur) end
  if not go then return end
  if known()[go.id] or off(go.id) then drop(); return end
  if cur.step ~= step then return end
  -- you went on past him, or he had nothing for you
  local way, now = T.route(step, p), GetTime()
  local eta, yd = way and way.eta, R.yards(p, T.place({ zone = go.zone, x = go.x, y = go.y }))
  if eta then go.least = math.min(go.least or HUGE, eta) end
  go.at = yd and yd <= THERE and (go.at or now) or nil
  if eta and eta > go.least + PAST or go.at and now - go.at > STOOD then left[go.id] = true; drop() end
end
ns.on("PLAYER_LOGIN", Fl.fresh)
