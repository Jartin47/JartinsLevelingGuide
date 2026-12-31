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

local AHEAD = 30     -- how many trips it looks ahead, as for your home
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
local YOUNG = 15     -- below this level the guide has been with you from the start, or missed next to nothing

local go             -- where it leads now: { id, name, zone, x, y, extra, saves, by, st = the step it was chosen for, least = the shortest his way was, at = there since }
local left = {}      -- those you went on past (until the next login)
local key, want, at  -- what the last look was for, what is needed for it, when it was

local function on() return ns.char and not (ns.db and ns.db.settings.flightPaths == false) end
local function known() return ns.char.taxiKnown or {} end
local function level() return tonumber(ns.plain(UnitLevel("player"))) or 1 end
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
-- (Travel.lua notes it in char.taxiMaps). Two that are known tell of such a look as well. Where it doesn't know, it leads only to one
-- right by your way: that shows it the others.
local function told(cont)
  if level() < YOUNG or (ns.char.taxiMaps or {})[cont] then return true end
  local n, have = 0, known()
  for _, h in ipairs(R.masters()) do if h.cont == cont and have[h.id] then n = n + 1 end end
  return n >= 2
end
Fl.told = told
local function with(paths, ...)
  local out = {}
  for id in pairs(paths) do out[id] = true end
  for _, id in ipairs({ ... }) do out[id] = true end
  return out
end

-- The flight master to go to before the next step, or nil. here: your place. cur: the guide's answer. pause: called between two searches.
-- { h = his place, there = seconds to him, extra = how much longer the way to the next step gets by him, saves = how much shorter the
-- trips after it get, by = he is right by your way, blind = you may have his path already }
function Fl.find(here, cur, pause)
  local first = cur and spotOf(cur.behind or cur.step)
  if not first or not R.known(here) then return nil end
  pause = pause or function() end
  local L, have, list = level(), known(), {}
  -- (with your Hearthstone or a spell first, as the arrow shows it, there is no way there to stop on: only what is near you)
  local plan = T.route(cur.behind or cur.step, here)
  local cast = plan and plan.kind == "cast" and not H.declined(plan, here) and plan.eta
  local way = cast and {} or R.stops(R.plan(here, first, true))
  way[#way + 1] = here
  if not cast then way[#way + 1] = first end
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
    if not on or e.extra > (e.blind and BESIDE or FAR) then table.remove(list, i) end
  end
  if #list == 0 then return nil end
  -- the trips after it, with the paths you will have by then: those where you stop
  local stops, later, mine = H.ahead(cur, AHEAD + 1), with(have), {}
  for _, e in ipairs(list) do mine[e.h.id] = true end
  for _, h in ipairs(R.masters()) do
    if not later[h.id] and not mine[h.id] and not off(h.id) then
      for _, p in ipairs(stops) do if (R.yards(p, h) or HUGE) < TOWN then later[h.id] = true; break end end
    end
  end
  local trips = {}
  for i = 2, #stops do
    local a, b = stops[i - 1], stops[i]
    local yd = R.yards(a, b)
    local t = { a = a, b = b, secs = yd and yd * 1.28 / T.walkSpeed() or HUGE }
    if t.secs > LONG then t.long, t.secs = true, R.from(a, later, pause)(b) end
    if t.secs then trips[#trips + 1] = t end
  end
  local best
  for _, e in ipairs(list) do
    local all = with(later, e.h.id)
    local out, into, walk = R.from(e.h, all, pause), R.to(e.h, all, pause), R.to(e.h, later, pause)
    -- what is saved once you have it, trip by trip; and what fetching it on one of them would take
    local sum, rest = 0, {}
    for i = #trips, 1, -1 do
      local t = trips[i]
      local on = out(t.b)
      local a = on and walk(t.a)
      rest[i] = { saves = sum, extra = a and math.max(0, a + on - t.secs) or HUGE }
      if t.long and on then
        local b = into(t.a)
        if b and b + on < t.secs then sum = sum + t.secs - b - on end
      end
    end
    -- (flying on from him at once can make this very trip shorter: extra is below nothing then)
    e.saves = e.blind and 0 or sum + math.max(0, -e.extra)
    local gain = TIMES * sum - e.extra
    local now = gain >= LEAST
    for _, r in ipairs(now and rest or {}) do if TIMES * r.saves - r.extra > gain then now = false; break end end
    e.by = e.extra <= BESIDE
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
  go = { id = h.id, name = h.name, st = behind(), blind = e.blind, zone = h.zone, x = (h.cx - l) / (r - l) * 100, y = (h.cy - t) / (b - t) * 100, extra = e.extra, saves = e.saves, by = e.by }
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
    step = { a = "fly", key = "flight:" .. go.id, zone = go.zone, x = go.x, y = go.y, arc = arc, si = 1, town = go.name,
      text = "Talk to the flight master: " .. (go.blind and "the guide hasn't seen your flight map on this continent yet." or go.name .. " is a new flight path for you.") }
    arc.steps[1] = step
  end
  local up = { res.step }
  for _, st in ipairs(res.upcoming or {}) do up[#up + 1] = st end
  res.behind, res.flight, res.step, res.upcoming = res.step, go, step, up
end
-- what the tracker says about it
function Fl.note()
  if not go then return nil end
  local saves = go.saves >= 60 and ("It saves you about " .. minutes(go.saves) .. " minutes on the way ahead") or nil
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
    elseif go and go.id == e.h.id then go.st, go.extra, go.saves, go.by, go.least = w.st.key, e.extra, e.saves, e.by, nil
    else Fl.start(e) end
  end)
end
function Fl.tick(p)
  if ns.char and not ns.char.taxiMaps and level() < YOUNG then -- (all your paths on both continents from now on, under the maps' numbers)
    ns.char.taxiMaps = { [1414] = true, [1415] = true }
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
