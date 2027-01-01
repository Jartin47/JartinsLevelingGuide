-- Runs.lua: dungeon quests beside the story. Routes/Dungeon_Quests.lua has a chapter for every dungeon with all its
-- quests; this picks the one thing about them worth doing now, for the tracker's gold Dungeon line (res.dungeonSide):
--   in the dungeon: what is left to do in there;
--   outside: a quest to hand in or to pick up close by; then the dungeon of your level with the most of your quests:
--   its quests within a quarter of an hour; then the run, of a dungeon with nothing left to pick up or to unlock outside;
--   then what is far away.
-- A pickup or a hand-in right beside your way takes the main line for as long as it takes (the story waits on the
-- Story line), unless you follow a chain of your choice. Dungeon quests pay best of all, so none is walked past.
-- When a dungeon is ready the guide asks whether you want to do it now (Ask.lua has the window). A Yes makes you follow it:
-- what its chains need and its pickups, the run, then every hand-in, in the order that takes the least time in all.
local _, ns = ...
local N = ns.Nav
local R = {}
ns.Runs = R

local AHEAD = 5        -- quests are picked up on your way for dungeons up to this many levels above you
local PAST = 5         -- and for those whose own range ended up to this many levels ago
local NEAR = 180       -- seconds: "close by"
local REACH = 900      -- seconds: what is worth a trip for the dungeon you are collecting for
local BESIDE, AWAY = 250, 450 -- yards: closer than the first a step takes the main line, and keeps it up to the second
local PACE = 7 / 1.28  -- yards a second on foot, the way winding as walks do
local STOP = 100       -- yards: hand-ins this close to one another are one stop
local PASSING = 150    -- yards: so near you, a quest that only leads to one of the dungeon's is taken along
local ROW = 3          -- questions: after so many No's in a row the other dungeons wait for the next login too
local ENOUGH = 5       -- places free in the quest log: a full log takes no pickup before that (ROOM_AGAIN in Nav.lua), and with a
                       -- crowd of dungeon quests in it these are the story's: no line offers another before you run one or drop some
local MOST = 7         -- stops: up to so many every order is tried, with more the nearest is next
R.LOOKS = 60000        -- and so many looks at most in one search: none of 20,000 made-up lists took more
local WORTH = 600      -- seconds: what another order than the nearest next has to save while you collect a dungeon's quests

-- is this step's quest one of the dungeon's own, done in there or at its door (not a lead-in, nor a delivery after it)?
local function within(st) return not st.lead and not st.errand end
local function skipped(st) return ns.char.ui.skipped and ns.char.ui.skipped[st.key] end
-- a quest of the dungeon's own, as its pickup stands for it
local function own(st, id) return st.a == "accept" and within(st) and not skipped(st) and N.applies(st, id) end
-- is it a part of the run? (to find someone or something in there, or the work itself, also what is done in front of the door)
local function ofRun(st) return st.inside or (st.a == "do" and not st.lead and not st.out) or false end
-- is it done in there?
local function indoors(st) return ofRun(st) and (st.inside or not st.front or st.both) or false end
-- the item that starts it is in your bags: one click, wherever you are
local function inBags(st) return st.a == "accept" and st.drop and ns.Drops and ns.Drops.has(st.dropk) or false end
-- a quest of this dungeon you don't have yet, and that starts in there
function R.startsIn(arc, k)
  if N.questState(k) ~= "none" then return false end
  for _, st in ipairs(arc.steps) do if st.a == "accept" and st.qk == k and st.inside and not inBags(st) then return true end end
  return false
end
local function several(st) local m = N.runIn(st.qk); return next(m, next(m)) ~= nil end
-- A quest with work in several dungeons (names on a list, for three wings of the Monastery): has this one had its run for it
-- (char.ui.been) while another hasn't? Then it is the other's now.
local function behind(st, id)
  local been = ns.char.ui.been and ns.char.ui.been[st.qk]
  if not (been and been[st.arc.key]) then return false end
  for arc in pairs(N.runIn(st.qk)) do if not been[arc.key] and N.arcFits(arc, id) then return true end end
  return false
end

-- ---------- how far it is ----------
-- yards between two places of one zone, or nil
local function between(from, to)
  if not (to and to.x and from and from.x and to.zone) or (to.zone ~= from.zone and to.zone ~= from.realZone) then return nil end
  local w, h
  if ns.Travel and ns.Travel.zoneSize then w, h = ns.Travel.zoneSize(to.zone) end
  if not w then w, h = 4500, 3000 end
  local dx, dy = (to.x - from.x) / 100 * w, (to.y - from.y) / 100 * h
  return math.sqrt(dx * dx + dy * dy)
end
R.between = between
-- yards between you and a step in the zone you are in, or nil
function R.yards(st, loc) return between(loc, N.place(st)) end
-- Seconds from one place ({ zone, x, y }) to another by road: a walk within the zone, else the planner's word (Roads.lua).
-- Every order below goes by it; that of the hand-ins also counts on what you can cast (R.shortest). By the safe way: nobody takes a
-- dangerous road for a pickup by the way, and the quick one would cost another search for each answer.
function R.leg(from, to)
  if not (from and from.x and to and to.x) then return 3600 end
  local yd = between(from, to)
  if yd and yd < 900 then return yd / PACE end
  local secs
  if ns.Roads and ns.Travel and ns.Travel.place then
    local ok, s = pcall(function()
      return ns.Roads.seconds(ns.Travel.place({ zone = from.zone, x = from.x, y = from.y }), ns.Travel.place({ zone = to.zone, x = to.x, y = to.y }), true)
    end)
    if ok then secs = s end
  end
  return secs or (yd and yd / PACE) or 2400
end
-- seconds to a step
local function trip(st, loc) return R.leg(loc, N.place(st)) end
R.trip = trip

-- The order of these stops with the least time in all, from where you are, but for one rule: what is left in the zone you
-- are in comes first, so nobody leaves a zone only to come back to it. The Hearthstone, Astral Recall and teleports
-- (Hearth.lua) are tried on every leg, each once, when they are ready by then and save there what the arrow asks of them. to: where
-- you go after the last stop (a dungeon's door); the way there counts too. A leg costs the planner a few milliseconds, so each is
-- kept until your flight paths, your speed or your level change.
local legs, legsFor = {}, nil
local function leg(from, to)
  local T = ns.Travel
  local now = T and (tostring(T.version) .. "|" .. tostring(T.walkSpeed and T.walkSpeed()) .. "|" .. tostring(UnitLevel("player"))) or ""
  if legsFor ~= now then legs, legsFor = {}, now end
  local function at(p) return p.x and string.format("%s:%.1f:%.1f", tostring(p.zone), p.x, p.y) or tostring(p.zone) end
  local k = at(from) .. ">" .. at(to)
  if not legs[k] then legs[k] = R.leg(from, to) end
  return legs[k]
end
local function same(s, here) return s.zone == here.zone or here.realZone ~= nil and s.zone == here.realZone end
-- the nearest next, and the seconds of that way in all; far: the way on from a stop to the door counts for it, so what lies there is last
local function nearestNext(from, stops, to, far)
  local path, used, secs, here = {}, {}, 0, from
  for k = 1, #stops do
    local more, best, least = false, nil, nil
    for i, s in ipairs(stops) do if not used[i] and same(s, here) then more = true; break end end
    for i, s in ipairs(stops) do
      if not used[i] and (not more or same(s, here)) then
        local d = leg(here, s) - (far and leg(s, to) or 0)
        if not best or d < least then best, least = i, d end
      end
    end
    local s = stops[best]
    secs, used[best], path[k], here = secs + leg(here, s), true, s, s
  end
  return path, secs + (to and leg(here, to) or 0)
end
function R.shortest(from, stops, to)
  local n, path, used = #stops, {}, {}
  if n > MOST then return nearestNext(from, stops, to, to ~= nil) end
  local function stay(here) -- is there more to do in that zone?
    for i, s in ipairs(stops) do if not used[i] and same(s, here) then return true end end
    return false
  end
  local d = {} -- (every leg first: the search itself only adds up)
  for i = 0, n do
    d[i] = {}
    for j = 1, n do if i ~= j then d[i][j] = leg(stops[i] or from, stops[j]) end end
  end
  local casts, H = {}, ns.Hearth
  for c, e in ipairs(H and n > 0 and H.casts() or {}) do
    casts[c] = { wait = e.wait, least = e.least, to = to and H.CAST + leg(e.to, to) }
    for j = 1, n do casts[c][j] = H.CAST + leg(e.to, stops[j]) end
  end
  -- (With seven stops and a Mage's four spells that were up to 180,000 looks, a third of a second and more. So a way is given up as soon as it
  -- can't be the best any more: what is left takes at least the shortest way there is to each stop left. The order found is the same one, and
  -- after LOOKS it is the best one so far.)
  local least, last = {}, nil
  for j = 1, n do
    for i = 0, n do if i ~= j and (not least[j] or d[i][j] < least[j]) then least[j] = d[i][j] end end
    for _, c in ipairs(casts) do least[j] = math.min(least[j], c[j]) end
    if to then last = math.min(last or math.huge, leg(stops[j], to)) end
  end
  for _, c in ipairs(to and casts or {}) do last = math.min(last or c.to, c.to) end
  -- (one good way to begin with: the nearest stop next, with a cast where one is quicker)
  local best, order, looks = 0, {}, 0
  do
    local i, gone = 0, {}
    for k = 1, n do
      local more, at, s, by = stay(stops[i] or from), nil, nil, nil
      for j = 1, n do
        if not used[j] and (not more or same(stops[j], stops[i] or from)) then
          if not s or d[i][j] < s then at, s, by = j, d[i][j], nil end
          for _, c in ipairs(casts) do
            if not gone[c] and c.wait <= best and d[i][j] - c[j] >= c.least and c[j] < s then at, s, by = j, c[j], c end
          end
        end
      end
      best, used[at], order[k], i = best + s, true, stops[at], at
      if by then gone[by] = true end
    end
    if to and i > 0 then best = best + leg(stops[i], to) end
    for j = 1, n do used[j] = nil end
  end
  local bar = best + 0.001 -- (so that of ways as long as this one the search takes the first it comes to, as ever)
  local function walk(i, secs, k)
    looks = looks + 1
    if looks > R.LOOKS then return end
    local rest = k <= n and last or 0
    for j = 1, n do if not used[j] then rest = rest + least[j] end end
    if secs + rest >= bar then return end
    if k > n then
      if to and i > 0 then
        local on = leg(stops[i], to)
        local quick = on
        for _, c in ipairs(casts) do if not c.gone and c.wait <= secs and on - c.to >= c.least and c.to < quick then quick = c.to end end
        secs = secs + quick
      end
      if secs < bar then best, bar, order = secs, secs, { unpack(path) } end
      return
    end
    local here = stops[i] or from
    local more = stay(here)
    for j = 1, n do
      if not used[j] and (not more or same(stops[j], here)) then
        used[j], path[k] = true, stops[j]
        for _, c in ipairs(casts) do
          if not c.gone and c.wait <= secs and d[i][j] - c[j] >= c.least then
            c.gone = true; walk(j, secs + c[j], k + 1); c.gone = nil
          end
        end
        walk(j, secs + d[i][j], k + 1)
        used[j] = nil
      end
    end
  end
  walk(0, 0, 1)
  return order, best
end

-- ---------- in front of its door ----------
-- Some of a dungeon's quests are done outside it, in the yard or the caves before its portal, by the group that goes in. st.front: true, where the
-- step's own place is there, or { x, y } on the same map, where the step's own place is the way in. st.both: in the dungeon, but what is
-- missing after the run can be finished out here too. "The guide wanted me to leave when we were still completing A Host of Evil" (the owner,
-- 2026-12-28): once the group was out of Razorfen Downs the run was over, and the arrow went for the hand-ins while that quest's last creatures
-- stood around them. So this work goes with the run: before you go in, and first of all when you come out, as long as you are there with your
-- group. What you leave undone the guide asks about at the next login, like what is left inside.
-- char.ui.at: the dungeon you are at: { d = its name, was = how much was done in there as you went in, been = more of it is by now, many = you
-- had a group in there, alone = since when it is gone, off = since when you have left (back at the door within OFF, all is as it was) }
local THERE, LEFT = 100, 600 -- yards from the door: closer you have come to it, farther you have left (the farthest of those places is 500 off)
local ALONE, OFF = 4, 1800   -- seconds: (between two loading screens the game may tell of nobody for a moment)
local function members()
  local n = tonumber(ns.plain(GetNumGroupMembers and GetNumGroupMembers())) or 0
  return n > 0 and n or 1
end
local function ghost() return UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") end
-- Yards to a place by the way the zones lie, not by their names: a yard can lie on two zones' maps, as that of Razorfen Downs does (the Barrens
-- and Thousand Needles). nil: you are at no place it can say.
local function toPlace(to)
  local T, Rd = ns.Travel, ns.Roads
  local p = T and Rd and T.map.read()
  local q = p and p.cx and T.place({ zone = to.zone, x = to.x, y = to.y })
  return q and q.cx and (Rd.yards(p, q) or math.huge) or nil
end
-- a dungeon's chapters, one for each of its wings
local wings = {}
local function chapters(d)
  if not wings[d] then
    wings[d] = {}
    for _, r in ipairs(ns.Routes) do
      for _, arc in ipairs(r.dungeonRoute and r.arcs or {}) do if arc.dungeon == d then table.insert(wings[d], arc) end end
    end
  end
  return wings[d]
end
-- yards to its nearest door
local function toDoor(d)
  local best
  for _, arc in ipairs(chapters(d)) do
    local yd = arc.door and toPlace(arc.door)
    if yd and (not best or yd < best) then best = yd end
  end
  return best
end
-- the nearest of its doors itself (d: its number, or its name), to a place or to you (Travel.lua: a ghost whose corpse lies in there)
function R.door(d, p)
  local T, known, best, door = ns.Travel, ns.Data.DUNGEON_BY_ID[d], nil, nil
  if p then p = T.place({ zone = p.zone, x = p.x, y = p.y }) end
  for _, arc in ipairs(chapters(known and known.name or d)) do
    local at = arc.door
    local yd = at and (p and ns.Roads.yards(p, T.place({ zone = at.zone, x = at.x, y = at.y })) or not p and toPlace(at) or math.huge)
    if yd and (not best or yd < best) then best, door = yd, at end
  end
  return door
end
-- how much of a chapter is done in there: a quest's work a hundred, a finished objective of one that isn't done counts too
local function doneIn(arc)
  local n = 0
  for _, st in ipairs(arc.steps) do
    if indoors(st) then
      if st.done then n = n + 100
      elseif st.a == "do" and st.gate == "ok" and ns.Assist then
        for _, o in ipairs(ns.Assist.objectives(st) or {}) do if o.done then n = n + 1 end end
      end
    end
  end
  return n
end
-- Looked at with every answer (R.order, R.choose).
local function whereabouts()
  local ui = ns.char.ui
  local d, at = ns.Collector and ns.Collector.dungeonName and ns.Collector.dungeonName() or nil, ui.at
  if d then
    if not (at and at.d == d) then at = { d = d }; ui.at = at end
    at.many, at.alone, at.off = at.many or members() > 1 or nil, nil, nil
    if not at.been then
      local n = 0
      for _, arc in ipairs(chapters(d)) do n = n + doneIn(arc) end
      at.was = at.was or n
      at.been = n > at.was or nil
    end
  elseif at and not ghost() then -- (dead you are on your way back)
    local yd, now = toDoor(at.d), GetTime()
    if not at.been then at.was = nil end -- (you have only looked in)
    if not at.many or members() > 1 then at.alone = nil
    elseif not at.alone or at.alone > now then at.alone = now; ns.after(ALONE + 0.5, function() ns.fire("CE_NAV") end)
    elseif now - at.alone >= ALONE then ui.at = nil end
    if yd and yd <= THERE then at.off = nil
    elseif at.off and (at.off > now or now - at.off > OFF) then ui.at = nil
    elseif yd and yd > LEFT then at.off = at.off or now end
  end
end
-- are you at this chapter's dungeon? been: and something was done in there
local function at(arc, been)
  local a = ns.char.ui.at
  return a ~= nil and a.d == arc.dungeon and not a.off and (a.been or not been) or false
end
-- Is the run behind you? Something was finished in there, or you said No to another one (run.ran: a visit can end with nothing but counts).
local function over(arc)
  local run = ns.char.ui.run
  return at(arc, true) or run ~= nil and run.arc == arc.key and run.ran or false
end
-- Is this step done out here now? Once you have come to the door; what is done in there as well: when you come out, unless you said Yes to
-- another run.
local function outHere(st)
  if not (st.front and at(st.arc)) or R.inside(st.arc) then return false end
  local run = ns.char.ui.run
  return not st.both or over(st.arc) and not (run and run.again and run.arc == st.arc.key)
end
-- For N.place: its spot then, and the way in until then.
function R.spot(st)
  local f = st.front
  if type(f) ~= "table" then return nil end
  if outHere(st) then return { zone = st.zone, x = f[1], y = f[2] } end
  return { zone = st.zone, x = st.x, y = st.y }
end
-- For the tracker: where that is.
function R.frontText(cur)
  local st = cur and cur.step
  if not (st and outHere(st)) then return nil end
  return (st.both and "What is missing can be found out here too" or over(st.arc) and "Still to do out here" or "This one is done out here") .. ", in front of " .. R.name(st.arc) .. "."
end

-- ---------- how a dungeon stands ----------
-- its quests you hold, those on offer outside, what is to hand in, what is left to do inside
local function look(a, id)
  local e = { a = a, arc = a.arc, held = 0, live = false, picks = {}, hands = {}, front = {}, runs = {}, inside = {}, leads = {} }
  local counted = {}
  for _, st in ipairs(a.open) do
    local s = st.qk and N.stepState(st) or "none"
    if st.lead then
      e.leads[#e.leads + 1] = st
    elseif st.a == "accept" then
      if st.inside then e.inside[#e.inside + 1] = st else e.picks[#e.picks + 1] = st end
    elseif st.a == "turnin" then
      if st.inside then e.inside[#e.inside + 1] = st; e.goal = e.goal or st else e.hands[#e.hands + 1] = st end
    elseif st.out then e.leads[#e.leads + 1] = st
    elseif behind(st, id) then counted[st.qk] = true
    elseif indoors(st) then e.runs[#e.runs + 1] = st
    else e.front[#e.front + 1] = st end
    if within(st) and st.qk and not counted[st.qk] and (s == "active" or s == "ready") then
      counted[st.qk] = true; e.held = e.held + 1
      if st.diff ~= "grey" then e.live = true end
    end
  end
  e.goal = e.runs[1] or e.goal or e.front[1] -- what takes you in: something to do there, or someone in there to hand in to; or in front of it
  return e
end
R.look = look
-- A quest that starts from a drop in there which you don't have. After a run nobody is led back in for one: "Any other drop quest only waits until
-- the item is in your bags" (the owner, 2026-12-15). Until 2.26.0 a dungeon followed from the menu led in again and again for them.
local function unfound(st) return st.a == "accept" and st.drop and not inBags(st) or false end
-- The level from which the game offers the next of its quests, where you follow it from the menu before that (st.shy, Nav.lua); nil: none waits for one
local function later(a, id)
  local at, any -- (of those that only want the level; else of any)
  for _, st in ipairs(a.arc.steps) do
    if st.shy and st.gate == "later" and not skipped(st) and N.applies(st, id) then
      any = math.min(any or st.least, st.least)
      if not st.afterk or N.questState(st.afterk) == "done" then at = math.min(at or st.least, st.least) end
    end
  end
  return at or any
end
-- all that is left of the run's work
local function work(e)
  if not e.front[1] then return e.runs end
  local l = {}
  for _, st in ipairs(e.front) do l[#l + 1] = st end
  for _, st in ipairs(e.runs) do l[#l + 1] = st end
  return l
end
-- what of it can be done out here now: you are at the door, and after the run also what is done in there as well
local function outside(e, ran)
  local l = {}
  if at(e.arc) then
    for _, st in ipairs(e.front) do l[#l + 1] = st end
    for _, st in ipairs(ran and e.runs or {}) do if st.both then l[#l + 1] = st end end
  end
  return l
end
-- What is left to pick up or to unlock outside: every quest of the dungeon you could have at your level, orange and red ones
-- too, and don't: { st = its pickup, steps = what can be done for it now }. Not the ones that start inside or from a drop,
-- want a higher level, have gone grey, open only after a run in there (N.toTake), or have a later step you skipped (N.cut).
-- The one that gives you the key to the dungeon's door (st.unlocks) also has to be handed in.
-- Nor those that only a run of another dungeon opens: they count once that is behind you. "The guide just asked if I want to do dungeon quests
-- that I have completed" (the owner, 2026-12-29): one such quest alone was enough to ask, as The God Hakkar of the Sunken Temple, which comes
-- after two tablets out of Zul'Farrak. far: these as well, for who follows the dungeon from the menu.
local function left(a, id, far)
  local got = far and "leftFar" or "left"
  if not a[got] then
    local out, met = {}, {}
    a[got] = out
    for _, st in ipairs(a.arc.steps) do
      local can = st.gate == "ok" or st.gate == "wait" or (st.gate == "later" and not st.holdAt) -- (later by its colour alone)
      if can and own(st, id) and not st.done and (not st.inside and not st.drop or inBags(st)) and not N.cut(st.qk, "none", id, a.arc) then
        local steps = N.toTake(st, id, a.arc, met, not far)
        if steps then out[#out + 1] = { st = st, steps = steps } end
      elseif st.unlocks and st.a == "turnin" and st.gate == "ok" and not st.done and not skipped(st) and N.applies(st, id) then
        out[#out + 1] = { st = st, steps = { st } }
      end
    end
  end
  return a[got]
end
R.left = left
-- Are you still too low for one of its quests, wherever it starts, or for one the game wants done before it? Then neither the guide's
-- question nor "go in" comes yet: "The guide is asking me if I want to complete dungeon chain quests that I'm not eligible for because
-- my level isn't high enough" (the owner, 2026-12-27; of Krol'dok Stronghold at 38 and of Uldaman at 39, whose last quests open at 40).
-- It waits three levels into the dungeon's range at most, or its first quests would be grey by then (one of Razorfen Downs' has a
-- chain that takes level 44), and never for what wants level 60: the leveling is over by then.
local WAIT, TOP = 3, 60
-- does only a run of another dungeon open this quest, at whatever level?
function R.beyond(st, id, arc)
  local top = setmetatable({ level = TOP }, { __index = id })
  return not N.toTake(st, top, arc, {}, true) and N.toTake(st, top, arc, {}) ~= nil
end
local function young(a, id)
  if a.young == nil then
    a.young = false
    local most = math.min(TOP - 1, (a.arc.lo or 1) + WAIT)
    local later = setmetatable({ level = most }, { __index = id })
    for _, st in ipairs(id.level < most and a.arc.steps or {}) do
      if own(st, id) and not st.done and N.stepState(st) == "none" and not N.cut(st.qk, "none", id, a.arc) then
        local min = math.max(st.min or 0, st.wall and st.holdAt or 0)
        if min > id.level then a.young = min <= most
        elseif not N.toTake(st, id, a.arc, {}, true) then a.young = N.toTake(st, later, a.arc, {}, true) ~= nil end
        if a.young then break end
      end
    end
  end
  return a.young
end
R.young = young
-- Its quests that start in there and could be taken now: a reason to go back once you have done others of it.
-- Many of them open a level or two after the dungeon first asks, the Seal of Ascension's for one.
local function starts(a, id)
  local out, begun = {}, false
  for _, st in ipairs(a.arc.steps) do if own(st, id) and N.stepState(st) == "done" then begun = true; break end end
  if not begun or N.logRoom() <= 0 then return out end
  for _, st in ipairs(a.open) do
    if st.inside and own(st, id) and not N.cut(st.qk, "none", id, a.arc) then out[#out + 1] = st end
  end
  return out
end

local function nearest(list, loc, most)
  local best, secs
  for i, st in ipairs(list) do
    if i > 14 then break end
    local s = trip(st, loc)
    if (not most or s <= most) and (not secs or s < secs) then best, secs = st, s end
  end
  return best, secs
end
-- are you inside this chapter's dungeon? (a wing counts as its dungeon)
function R.inside(arc)
  local here = ns.Collector and ns.Collector.dungeonName and ns.Collector.dungeonName()
  return here ~= nil and here == arc.dungeon
end

-- ---------- a dungeon you follow ----------
-- How far it is (char.ui.run: arc, and yes if you said Yes to the guide's question). base: how much was done in there before you
-- went in, a quest's single objectives counted too. Out again with more of it done, the run is over (ran) and the hand-ins
-- are due; old: the quests that had something open then ("in": something in there), left: those you could have had outside. Out
-- with nothing done, or as a ghost, you are still on your way in.
local function progress(a, e, inside, id)
  local ui, n = ns.char.ui, doneIn(a.arc)
  local run = ui.run
  if not run or run.arc ~= a.arc.key then run = { arc = a.arc.key }; ui.run = run end
  run.base = run.base or n
  if inside then run.inside = true
  elseif not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
    if run.inside and n > run.base or run.no then -- (no: asked, you don't want to go in again now)
      run.ran, run.old, run.left, run.base, run.told, run.again, run.no = true, {}, {}, n, nil, nil, nil
      run.once = true -- (you have been through a run of it since you follow it)
      for _, st in ipairs(a.open) do if st.qk then run.old[st.qk] = ofRun(st) and "in" or run.old[st.qk] or true end end
      for _, q in ipairs(left(a, id)) do run.left[q.st.qk] = true end
      ui.been = ui.been or {}
      for k in pairs(ui.been) do if N.questState(k) ~= "active" then ui.been[k] = nil end end
      for _, st in ipairs(e.runs) do
        if several(st) then ui.been[st.qk] = ui.been[st.qk] or {}; ui.been[st.qk][a.arc.key] = true end
      end
    end
    if not run.ran then run.base = n end
    run.inside = nil
  end
  return run
end
ns.on("PLAYER_UNGHOST", function() ns.fire("CE_NAV") end)
-- What you finished in the dungeon's other wings on the same visit, and hand in out here.
local function others(a, id)
  local out, met = {}, {}
  for _, b in ipairs(a.arc.route.arcs) do
    if b ~= a.arc and b.dungeon == a.arc.dungeon and N.arcFits(b, id) then
      for _, st in ipairs(b.steps) do
        if st.a == "turnin" and not st.inside and st.gate == "ok" and not met[st.qk] and N.stepState(st) == "ready" and not skipped(st) and N.applies(st, id) then
          met[st.qk] = true; out[#out + 1] = st
        end
      end
    end
  end
  return out
end
R.others = others
-- What is due after the run: every hand-in outside (also of a quest another chapter has, where one of this dungeon's waits for
-- it, and those of its other wings), and what one of them opened: its pickup, and what is to do for it out here.
local function due(a, id)
  local old, out = (ns.char.ui.run or {}).old, {}
  for _, q in ipairs(left(a, id)) do
    for _, st in ipairs(q.steps) do if st.a == "turnin" and not st.inside and st.arc ~= a.arc then out[#out + 1] = st end end
  end
  for _, st in ipairs(a.open) do
    local new = old and not old[st.qk or false]
    if inBags(st) then table.insert(out, 1, st)
    elseif not st.inside and (st.a == "turnin" or new and st.a == "accept" and not st.drop or st.a == "do" and (st.out and not st.lead or new and st.lead)) then
      out[#out + 1] = st
    end
  end
  local met = {}
  for _, st in ipairs(out) do met[st.qk or st] = true end
  for _, st in ipairs(others(a, id)) do if not met[st.qk] then out[#out + 1] = st end end
  return out
end
-- What is left to do in there, once others of its quests are done: "Only Shady Saltseers is left for The Drowned City"; nil while none is.
local function names(l, most)
  local t = {}
  for i = 1, math.min(#l, most) do t[i] = l[i] end
  if #l > most then t[most + 1] = (#l - most) .. " more" end
  local last = table.remove(t)
  return (t[1] and table.concat(t, ", ") .. " and " or "") .. last
end
local function rest(arc, runs, id)
  if #runs == 0 then return nil end
  local begun
  for _, st in ipairs(arc.steps) do
    if st.a == "do" and ofRun(st) and N.applies(st, id) and not skipped(st) then
      local s = N.stepState(st)
      if s == "done" or s == "ready" then begun = true; break end
    end
  end
  if not begun then return nil end
  local l = {}
  for i, st in ipairs(runs) do l[i] = st.q end
  return (#l == 1 and "Only " or "") .. names(l, 3) .. (#l == 1 and " is" or " are") .. " left for " .. R.name(arc), #l
end
-- An order is kept as long as the steps are the same ones: neither are its legs worked out again as you walk, nor does the arrow
-- turn on the way. which: the list; settled: do we know where you are?
local plans = {}
local function kept(which, steps, settled, sort)
  local sig = {}
  for i, st in ipairs(steps) do sig[i] = st.key end
  sig = table.concat(sig, "\n")
  local p = plans[which]
  if not (p and p.sig == sig) then p = { sig = sig, steps = sort(steps) }; plans[which] = settled and p or nil end
  return p.steps
end
-- The hand-ins in the order with the least time in all, those at one place together: worked out when you come out of the
-- dungeon, and again after each hand-in.
-- before: what there is to collect ahead of the run, through to the dungeon's door. There the nearest is next, since nobody knows
-- what a chain asks for after that, and mostly it is close by; but not when another order saves WORTH: Razorfen Downs has one of
-- its quests in Stormwind and one near its door, and nobody crosses the world twice for them. (The best order each time cost the
-- 56 characters of the tests half an hour more to level 60.)
local function tour(steps, loc, arc, inside, before)
  local settled = loc and loc.x and not loc.unsettled
  return kept(before and "before" or inside and "in" or "out", steps, inside or settled, function()
    local stops, out = {}, {}
    for _, st in ipairs(steps) do
      local p, at = N.place(st) or {}, nil
      if p.use then out[#out + 1] = st -- (what lies in your bags is at no place: that first)
      else
        for _, s in ipairs(stops) do
          local yd = between(s, p)
          if yd and yd <= STOP then at = s; break end
        end
        if not at then at = { zone = p.zone, x = p.x, y = p.y }; stops[#stops + 1] = at end
        at[#at + 1] = st
      end
    end
    local here, order = not inside and (settled or before) and loc or arc.door, nil
    if before then
      local best, secs = R.shortest(here, stops, arc.door)
      local near, long = nearestNext(here, stops, arc.door)
      order = long - secs >= WORTH and best or near
    else order = R.shortest(here, stops) end
    for _, s in ipairs(order) do
      while s[1] do -- (at one stop the nearest next)
        local at, yards = 1, nil
        for i, st in ipairs(s) do
          local yd = between(here, N.place(st)) or 0
          if not yards or yd < yards then at, yards = i, yd end
        end
        here = N.place(s[at])
        out[#out + 1] = table.remove(s, at)
      end
    end
    return out
  end)
end
-- what is done out here but right at the dungeon's door goes with the run
local function atDoor(st, arc)
  if not st.out or st.lead or not arc.door then return false end
  local yd = between(arc.door, N.place(st))
  return yd ~= nil and yd <= STOP
end
-- You follow this chapter now (nil: none; asked: by your Yes), and no longer that one, which isn't asked about again today.
-- A dungeon that a key you follow leads into gives way to the key's quests again when it is done (run.back; Nav.lua).
function R.follow(arc, asked, was)
  local ui = ns.char.ui
  local run = ui.run
  if was and was ~= arc and was.route.dungeonRoute then R.hush(was) end
  ui.run = arc and asked and { arc = arc.key, yes = true } or nil
  local key = was and was ~= arc and was.route.keyRoute and was.key or run and run.back and run.back.key
  if key and was and was.route.keyRoute and asked and arc.route.dungeonRoute then
    ui.run.back = { key = key, yes = run and run.yes and run.arc == key or nil }
  elseif key and ns.Keys then ns.Keys.hush(key) end
  plans = {}
end
-- The open steps of a dungeon you follow in the order to do them: what is inside while you are in there; else what there is
-- to hand in close by, the quests to collect, then the run, and after it the hand-ins (due, tour). asked: you said Yes to
-- it, so of the lead-ins only what a quest of the dungeon waits for, and an empty list says that it is over, or that a full
-- log takes nothing more (run.waits): then the story has the line until there is room for what is left to pick up, or for
-- ENOUGH of it, so that the arrow doesn't come and go with every hand-in. idle: the story would only take the room itself.
-- Also returned: step -> the quest of the dungeon it leads to, where it isn't that quest's own.
function R.order(a, id, loc, asked, idle)
  whereabouts()
  local e = look(a, id)
  local out, put, leads = {}, {}, {}
  local full = false -- (a full log: on with what is in it)
  local function add(list)
    for _, st in ipairs(list) do
      if not put[st] and not (full and asked and st.a == "accept") then put[st] = true; out[#out + 1] = st end
    end
  end
  local function byTrip(list) -- (the zone you are in first)
    local l = {}
    for i, st in ipairs(list) do
      local z = N.place(st).zone
      l[i] = { st = st, s = trip(st, loc), i = i, off = loc and z ~= loc.zone and z ~= loc.realZone or false }
    end
    table.sort(l, function(x, y) if x.off ~= y.off then return y.off end if x.s ~= y.s then return x.s < y.s end return x.i < y.i end)
    local o = {}
    for i, x in ipairs(l) do o[i] = x.st end
    return o, l[1] and l[1].s
  end
  local inside = R.inside(a.arc)
  local run = progress(a, e, inside, id)
  local room, waited = N.logRoom(), run.waits
  full = room <= 0 or waited and not idle and room < math.min(#left(a, id), ENOUGH) or false
  run.waits = nil
  -- (for R.off: is there nothing more to pick up out here, and a quest in your log for in there?)
  run.all, run.goal, run.rest = #left(a, id) == 0, e.goal ~= nil, rest(a.arc, work(e), id)
  run.later = not asked and later(a, id) or nil
  -- once more, with your group still there: straight back in, and every hand-in after it
  if run.again and not inside and not run.ran and e.runs[1] then
    add(e.runs); run.led = true
    return out, leads
  end
  -- what its chains want: from the dungeon you are in (another wing, or another one on the way), out here, from other dungeons,
  -- and from another wing of this one, which goes with the run
  local here, todo, away, wing = {}, {}, {}, {}
  if asked then
    for _, q in ipairs(left(a, id)) do
      for _, st in ipairs(q.steps) do
        local list = todo
        if ofRun(st) and st.arc.route.dungeonRoute and not inBags(st) then
          list = R.inside(st.arc) and here or st.arc.dungeon == a.arc.dungeon and wing or away
        end
        list[#list + 1] = st
        if st.arc ~= a.arc then N.levelGate(st, id.level) end -- (its colour, for the tracker)
        if st ~= q.st then leads[st] = leads[st] or q.st.q end
      end
    end
  end
  add(here)
  if inside then
    for _, st in ipairs(e.inside) do if st.a == "turnin" then add({ st }) end end
    if not full then add(e.inside) end
    add(e.runs)
    if full then add((byTrip(outside(e)))) end
    add(e.inside)
  end
  if run.ran and not inside then
    add((byTrip(outside(e, true)))) -- (what can still be done right here)
    add(tour(due(a, id), loc, a.arc))
    if asked then return out, leads end
    if #out == 0 then run.ran = nil end -- (followed from the menu: on to what is left)
  end
  if asked and inside and #out == 0 then add((byTrip(outside(e)))); add(tour(due(a, id), loc, a.arc, true)) end -- (all done in there)
  if not (asked and inside and #out > 0) then -- (nothing in there: you stand in another wing of it, or have only looked in)
    -- a quest that only leads to one of these comes first where you pass its giver, or who takes it: once you have the other one it is gone
    -- ("if you pick up Scarab Shells first, you can't pick up Tran'rek": the owner, 2026-12-30). Nobody goes far for one.
    local close = {}
    for _, st in ipairs(e.leads) do
      local yd = st.lead and st.a ~= "do" and loc and loc.x and not loc.unsettled and R.yards(st, loc)
      if yd and yd <= PASSING then close[#close + 1] = st end
    end
    add((byTrip(close)))
    local hands, near = byTrip(e.hands)
    if near and near <= (asked and STOP / PACE or NEAR) then add({ hands[1] }) end -- (after a Yes only where you stand: the rest comes after the run)
    if asked then
      local door = {}
      for _, st in ipairs(e.front) do door[#door + 1] = st end
      for _, st in ipairs(e.leads) do
        if st.out and not st.lead then
          local list = atDoor(st, a.arc) and door or todo
          list[#list + 1] = st
        end
      end
      for _, st in ipairs(todo) do if inBags(st) then add({ st }) end end
      local settled = loc and loc.x and not loc.unsettled
      add(tour(todo, loc, a.arc, nil, true))
      for which, list in ipairs({ away, door, wing }) do add(kept(which, list, settled, byTrip)) end
    else add(tour(e.picks, loc, a.arc, nil, true)); add((byTrip(e.leads))); add((byTrip(e.front))) end
    add(e.runs)
    for _, st in ipairs(e.inside) do if st.a == "turnin" then add({ st }) end end -- a part of the run
    if asked and not e.goal then add(starts(a, id)) end
    if not asked then
      add(hands)
      for _, st in ipairs(e.inside) do if not (run.once and unfound(st)) then add({ st }) end end
    end
  end
  if asked and #out == 0 then add(tour(due(a, id), loc, a.arc)) end
  if asked and #out == 0 and full and #left(a, id) > 0 then run.waits = true end
  if asked and out[1] then run.led = true end
  return out, leads
end
-- Followed from the menu, and the next thing would be the run: what can be done out here for the quests of it you could have and don't, the nearest
-- first, and which quest each leads to. "I need to complete Scraps of Knowledge first. How do I get the guide to focus on that questline to unlock
-- the other dungeon quests?" (the owner, 2026-12-29) What a craftsman makes, or what hardly ever drops, holds nobody up (st.nowhere, st.rare): its
-- quest waits in your log, and what comes after it waits for it. held: you have something to do in there; then what only a run of another dungeon
-- opens waits as well. (With nothing else left the way leads to that, by that dungeon.)
function R.chain(a, id, loc, held)
  local todo, met, leads, out = {}, {}, {}, {}
  for _, q in ipairs(left(a, id, not held)) do
    for _, st in ipairs(q.steps) do
      if not met[st] and not (st.a == "do" and (st.nowhere or st.rare)) and not (ofRun(st) and st.arc.route.dungeonRoute and not inBags(st)) then
        met[st] = true; todo[#todo + 1] = st
        if st.arc ~= a.arc then N.levelGate(st, id.level) end -- (its colour, for the tracker)
        if st ~= q.st then leads[st] = q.st.q end
      end
    end
  end
  for i, st in ipairs(tour(todo, loc, a.arc, nil, true)) do out[i] = st end
  return out, leads
end

-- ---------- off to the dungeon ----------
-- "There needs to be a notification telling the player when they have all the dungeon quests and the guide is now taking the player to the
-- dungeon and they need to start finding a group for the dungeon they're about to complete" (the owner, 2026-12-28).
local GROUP = 5
local MORE = { ["Upper Blackrock Spire"] = true } -- (more than five go in there: no count)
local were -- how many you were at the last look
-- The dungeon the arrow leads into, by its chapter, and the step in there or in front of it; nil while you are in it, or there is still
-- something to do elsewhere, or you are out again. (A flight master or your trainer on the way there doesn't change where you are going.)
function R.off(cur)
  local st = cur and cur.focus and (cur.behind or cur.step)
  if not st or cur.training then return nil end
  local own = st.arc.route.dungeonRoute and (ofRun(st) or atDoor(st, st.arc)) and st.arc
  local arc = st.cave or own or nil
  if not arc or R.inside(arc) or outHere(st) and over(arc) then return nil end
  return arc, st
end
-- in words: what the quests say, and the group. line: for the tracker, where it stands until you are in there
function R.offText(cur, line)
  local arc, st = R.off(cur)
  if not arc then return nil end
  local run, name, n = ns.char.ui.run or {}, R.name(arc), members()
  local what = "The next part is done in " .. name
  if st.cave then what = "This part is done in " .. name
  elseif run.arc == arc.key and run.again then what = "Another run of " .. name .. " for " .. st.q
  elseif run.arc == arc.key and run.all then
    what = run.rest or run.goal and "You have all the quests for " .. name .. (run.later and " the game offers you now" or "") or "The quests left for " .. name .. " start inside"
    if run.later then what = what .. " (more at level " .. run.later .. ")" end
  end
  local who = n == 1 and "start looking for a group" or (n >= GROUP or MORE[name]) and "your group can go in"
    or string.format("your group needs %d more", GROUP - n)
  return what .. (line and ": " or ". Heading there now: ") .. who .. "."
end
-- The message for the moment the arrow turns there; nil: nothing new to say. "I got this message in the chat 5 times" (the owner, 2026-12-29): each
-- is said once a run, however often the arrow turns there and whatever is still to pick up: off to it, and when you have all its quests.
-- (char.ui.run.told: { [what was said] = true })
local spare = {} -- (you follow a chapter that keeps no run)
function R.call(cur)
  local arc, st = R.off(cur)
  if not arc or UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return nil end
  local run = ns.char.ui.run or spare
  local key = arc.key .. (st.cave and "|" .. tostring(st.qk) or run.arc == arc.key and run.all and "|all" or "")
  if type(run.told) ~= "table" then run.told = {} end
  if run.told[key] then return nil end
  run.told[key] = true
  return R.offText(cur)
end
-- ---------- elite quests ----------
-- "The guide just recommended 2 elite quests. Suggest finding a group for elite quests" (the owner, 2026-12-29). While you are alone and the arrow
-- leads to who gives an elite quest or to its work: a message when it turns there, once for each of the two, and a line in the tracker. The other
-- elite quests of your log that are done in the same zone are named with it, so that one group does them all. A grey one goes well enough alone,
-- and one with nothing to do for it but talk needs nobody.
local AGAIN = 300 -- seconds between the message at its giver and the one at its work
local toldOf = {} -- quest -> { a = the step it came with, at = when }
local function elite(st, id)
  if not (st and st.qk) or st.a == "turnin" or st.arc.route.dungeonRoute or st.cave or N.kind(st) ~= "Elite" then return false end
  local level = st.qlevel or st.lvl
  return not level or level > N.greyLevel(id.level)
end
-- the names of the quests to look for a group for, the one in hand first, and the step in hand
function R.elite(cur)
  local st = cur and cur.step
  if not st or members() > 1 then return nil end
  local id = cur.id or ns.identity()
  if not elite(st, id) then return nil end
  local work = st.a == "do" and st or N.workOf(st.qk, id)
  if not work then return nil end
  local function zone(s) return N.place(s).zone or s.arc.zone end
  local list, where = { st.q }, zone(work)
  for _, q in ipairs(N.log or {}) do
    local o = q.id and N.workOf(N.canon(q.id), id)
    if o and o.qk ~= st.qk and zone(o) == where and elite(o, id) then list[#list + 1] = o.q end
  end
  return list, st
end
-- in words. line: for the tracker, as long as the arrow leads there and you are alone
function R.eliteText(cur, line)
  local list, st = R.elite(cur)
  if not list then return nil end
  local what = st.a == "do" and "look for a group first" or "start looking for a group"
  if not line then return names(list, 3) .. (#list == 1 and " is an elite quest: " or " are elite quests: ") .. what .. "." end
  table.remove(list, 1)
  return "Elite quest: " .. what .. "." .. (list[1] and " It can help you with " .. names(list, 3) .. " as well." or "")
    .. (st.a == "do" and " Right-click, Skip this step, to go on without it." or "")
end
-- the message, or nil: nothing new to say
function R.eliteCall(cur)
  local list, st = R.elite(cur)
  if not list or UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return nil end
  local was, now = toldOf[st.qk], GetTime and GetTime() or 0
  if was and (was.a == st.a or st.a == "accept" or now - was.at < AGAIN) then return nil end
  toldOf[st.qk] = { a = st.a, at = now }
  return R.eliteText(cur)
end
ns.on("GROUP_ROSTER_UPDATE", function() -- (the tracker counts with you)
  local n = members()
  if n == were then return end
  were = n
  local cur = N.latest()
  if R.off(cur) or cur and elite(cur.step, cur.id or ns.identity()) then ns.fire("CE_PROGRESS") end
end)

-- ---------- one run isn't always enough ----------
-- "How should we handle when 1 dungeon run isn't enough to complete all the dungeon quests? I didn't get enough Artifacts to complete Shady
-- Saltseers during the Drowned City" (the owner, 2026-12-28). In there, once all but some counting is done: a message, before you leave.
-- Out again with your group still together: the question whether you go in once more. And what you are asked at the next login names
-- what is left (rest). Whether you follow the dungeon or not; a wing counts for itself.
-- char.ui.visit: { d = the dungeon you are in, was = { [quest's key] = how far it was as you went in }, said = the message has come,
-- many = you had a group in there, late = out again on your own, and looked at once more a moment later }
-- How far a quest's work is, what of it isn't done, in the game's own words, and is all of that something to count?
local function sofar(st)
  local n, miss, many = 0, {}, true
  for _, o in ipairs(ns.Assist and ns.Assist.objectives(st) or {}) do
    local have, need = tonumber(o.have), tonumber(o.need) or 1
    n = n + (o.done and need or have or 0)
    if not o.done then miss[#miss + 1] = o.text; many = many and need > 1 end
  end
  return n, miss, many and #miss > 0
end
-- " (Voodoo-Infused Artifact: 7/10)"
function R.short(st)
  local _, miss = sofar(st)
  local l = {}
  for i = 1, math.min(3, #miss) do l[i] = miss[i] end
  return l[1] and " (" .. table.concat(l, ", ") .. (#miss > 3 and ", ..." or "") .. ")" or ""
end
local function unfinished(l)
  local t = {}
  for i, st in ipairs(l) do t[i] = st.q .. R.short(st) end
  return names(t, 3) .. (#l == 1 and " isn't" or " aren't") .. " finished yet"
end
-- How the dungeon's chapters stand since you went in, each with something of it done in there: { arc, open = the steps of what isn't
-- finished, last = nothing but counting is, and another quest of it is finished }. was: nil, and it is only noted how far all is.
-- Also returned: how far all is now, and the keys of the chapters that got any further.
-- here: you are out again, and what can be finished in front of the door is no reason to go back in.
local function visit(d, id, was, here)
  local now, best, any = {}, nil, {}
  for _, r in ipairs(ns.Routes) do
    for _, arc in ipairs(r.dungeonRoute and r.arcs or {}) do
      if arc.dungeon == d and N.arcFits(arc, id) then
        local on, over, count, open, met = false, false, true, {}, {}
        for _, st in ipairs(arc.steps) do
          if st.a == "do" and indoors(st) and not met[st.qk] and N.applies(st, id) then
            local s = N.stepState(st)
            if s == "active" or s == "ready" then
              met[st.qk] = true
              local n, _, many = sofar(st)
              local more = was and n > (was[st.qk] or 0)
              now[st.qk], on = n, on or more
              if s == "ready" then over = over or more or was and was[st.qk] == nil
              -- (work in several dungeons: this one may have had its part; grey: nothing to go back for)
              elseif not skipped(st) and st.diff ~= "grey" and not several(st) and not (here and st.both) then
                open[#open + 1] = st; count = count and many and more
              end
            elseif s == "done" and was and was[st.qk] then on, over = true, true end -- (handed in in there)
          end
        end
        any[arc.key] = on or over or nil
        if (on or over) and open[1] and (not best or arc.key == ns.char.ui.focus) then best = { arc = arc, open = open, last = over and count } end
      end
    end
  end
  return best, now, any
end
-- Are you still at the door? By the way there, where the map has both: Blackrock Mountain lies on two zones' maps, and Booty Bay is in the
-- same zone as The Drowned City.
local AT = 1500 -- yards
local function near(door)
  if not door then return true end
  local T, loc = ns.Travel, ns.readLocation()
  local p, q = T and T.map.read(), T and T.place({ zone = door.zone, x = door.x, y = door.y })
  if p and p.cx and q and q.cx then local yd = ns.Roads.yards(p, q); return yd ~= nil and yd <= AT end
  return loc.zone == door.zone or loc.realZone == door.zone
end
-- You are out of there, and your group is gone: the run is over, and what is finished gets handed in, also after a Yes to another run.
-- any: the chapters something was done for in there; with nothing done for yours you are still on your way in. (Followed from the menu it is
-- yours until you leave it.)
local function apart(any)
  local run = ns.char.ui.run
  if not run or run.ran or run.no or not (run.again or any and run.yes and any[run.arc]) then return end
  run.no = true
  N.hand = N.hand + 1
  ns.after(0.1, function() ns.fire("CE_NAV") end)
end
-- Called with every look at the guide's answer (Ask.lua). Returns the question to ask now, or false while you are in a dungeon.
function R.watch(cur)
  local ui = ns.char and ns.char.ui
  if not ui or ns.db and ns.db.settings.dungeonLine == false then return nil end
  local d = ns.Collector and ns.Collector.dungeonName and ns.Collector.dungeonName() or nil
  local v = ui.visit
  if not d and not v or #(N.log or {}) == 0 then return nil end
  local id = ns.identity()
  if d and not (v and v.d == d) then
    local _, now = visit(d, id)
    ui.visit = { d = d, was = now, many = members() > 1 or nil }
    return false
  end
  if not d and ghost() then return nil end -- (on your way back in, perhaps)
  local best, _, any = visit(v.d, id, v.was, not d)
  if d then
    v.many = v.many or members() > 1 or nil
    if best and best.last and not v.said and not (InCombatLockdown and InCombatLockdown()) then
      v.said = true
      ns.Assist.tell("Before you leave " .. R.name(best.arc) .. ": " .. unfinished(best.open) .. ".")
    end
    return false
  end
  -- alone, or somewhere else by now, a second run is a matter for another day: the next login asks. (Between two loading screens the game
  -- may tell of nobody for a moment.)
  if members() < 2 then
    if not v.late then v.late = true; ns.after(4, ns.Ask.look); return nil end
    ui.visit = nil
    apart(v.many and any)
    return nil
  end
  ui.visit = nil
  if not best or not near(best.arc.door) then return nil end
  local other = cur and (cur.focus or not cur.focusFrom and cur.focusWaiting) -- (a chain of your own choice stays yours; a key's comes back by itself)
  if other and other ~= best.arc and not other.route.keyRoute then return nil end
  return best
end
ns.on("PLAYER_REGEN_ENABLED", function() if ns.char and ns.char.ui.visit and ns.Ask then ns.after(1, ns.Ask.look) end end)
-- The question in words, and what stands below it.
function R.againText(v)
  return unfinished(v.open) .. ". Do you want to run " .. R.name(v.arc) .. " again now?",
    "First your group's leader has to reset the dungeon, with everyone outside (a right-click on their own portrait). No: hand in what is finished and go on. The guide asks again at your next login."
end
function R.again(v, yes)
  local ui = ns.char.ui
  local run = ui.run
  local mine = ui.focus == v.arc.key and run
  if yes then
    if not mine then N.focusArc(v.arc, true, true); run = ui.run end
    if run then run.ran, run.no, run.again, run.told = nil, nil, true, { [v.arc.key] = true, [v.arc.key .. "|all"] = true } end
    plans = {}
  elseif mine and run.yes and not run.ran then run.no = true end -- (nothing of it is finished: it is over all the same)
  N.hand = N.hand + 1
  ns.fire("CE_NAV")
end
-- Your group is gone while the guide asks, or after a Yes and before you were in there again: that run is off.
local function alone()
  if not ns.char or members() > 1 or IsInInstance and IsInInstance() then return end
  if ns.Ask then ns.Ask.drop("again") end
  apart()
  local here = ns.char.ui.at
  if here and here.many then ns.char.ui.at = nil; ns.fire("CE_NAV") end -- (nobody finishes what is done in front of the door alone)
end
ns.on("GROUP_ROSTER_UPDATE", function() ns.after(5, alone) end)
ns.on("PLAYER_LOGIN", function() ns.after(20, alone) end)

-- ---------- the guide's question ----------
-- Chapters it isn't asked for again before the next login: "all" after a No to "You have all the quests" (or no answer, or
-- when you stopped following it), "some" after one to "You are ready to complete": there the last quest picked up asks again.
local silent = {}
-- One question follows another, up to ROW No's: then all that are ready now are quiet until the next login. Then those you
-- haven't been asked about come first, or longest ago (char.ui.refused: the login of a dungeon's last No, by ui.logins).
local noes = 0
ns.on("PLAYER_LOGIN", function()
  silent, noes = {}, 0
  local ui = ns.char and ns.char.ui
  if ui then ui.logins = (ui.logins or 0) + 1 end
end)
function R.hush(arc) silent[arc.key] = "all" end
-- "I think the guide should not ask the player if they want to complete dungeon quests right after picking up a solo quest" (the owner,
-- 2026-12-28, who had just taken the first quest of a new zone). Who takes a quest has begun something. So the question waits until a quest
-- has been handed in and none was taken in the PAUSE seconds after that, with nobody's window open; or for the next login. A quest that is
-- done in a dungeon puts nothing off: it may be the last one that was missing. A question that is on the screen already stays there.
local PAUSE = 8
local begun, turn = false, 0
local function through(n)
  if n ~= turn then return end
  for _, w in ipairs({ "QuestFrame", "GossipFrame" }) do
    local f = _G[w]
    if f and f.IsShown and f:IsShown() then return ns.after(2, function() through(n) end) end
  end
  begun = false
  ns.fire("CE_NAV")
end
ns.on("QUEST_ACCEPTED", function(a, b) -- (the quest's number comes last: some clients name its place in the log first)
  turn, begun = turn + 1, next(N.runIn(N.canon(b or a))) == nil
end)
ns.on("QUEST_TURNED_IN", function()
  turn, begun = turn + 1, true
  local n = turn
  ns.after(PAUSE, function() through(n) end)
end)
ns.on("PLAYER_LOGIN", function() begun = false end)
-- Have you just taken a quest that has nothing to do with a dungeon? (key: the question that may be on the screen, Ask.lua)
function R.begun(key) return begun and not (key and ns.Ask and ns.Ask.shows(key)) end
function R.name(arc) return arc.wing and arc.title or arc.dungeon end
-- The dungeon to ask about, { arc, all }: in your range from two levels below it until all that is left of it has gone grey;
-- of several the lowest (see ROW). all: nothing is left to pick up or to unlock outside, and a quest you hold is done in there, or one
-- starts in there.
-- only: the one a key you follow leads into; again: also after a No today.
local function question(arcs, id, only, again)
  local best
  local refused, enough = ns.char.ui.refused or {}, noes >= ROW and not only
  local room = N.logRoom() > 0 -- (a full log takes nothing more: then only with something to do in there)
  for _, a in ipairs(arcs) do
    local arc, was = a.arc, not again and silent[a.arc.key] or nil
    local lo, hi, turn = arc.lo or 1, arc.hi or 60, refused[arc.key] or 0
    local first = not best or turn < best.turn or turn == best.turn and (lo < best.lo or lo == best.lo and hi < best.hi)
    if (not only or arc == only) and was ~= "all" and id.level >= lo - 2 and first and not (arc.door and N.wall(arc.door)) and (only or not young(a, id)) then
      local live = false
      for _, st in ipairs(arc.steps) do if own(st, id) and st.diff ~= "grey" and N.stepState(st) ~= "done" then live = true; break end end
      local some, goal = live and #left(a, id) > 0, live and (look(a, id).goal or starts(a, id)[1])
      if some and not was and (room or goal) or not some and goal then
        if enough then silent[arc.key] = some and "some" or "all" else best = { arc = arc, all = not some, lo = lo, hi = hi, turn = turn, a = a, only = only } end
      end
    end
  end
  if not best and not only then noes = 0 end
  return best
end
-- Which quests it asks about: those you don't have yet, by name and level, for a single one also what comes before it; how many you hold, and
-- how many are done. (Without that nobody knows which ones the question means.)
local NAMES = 4 -- so many by name, of more only how many
local function which(a, id)
  local met, held, done, l, open = {}, 0, 0, {}, left(a, id)
  for _, q in ipairs(open) do
    if not met[q.st.qk] then
      local level = N.questLevel(q.st)
      met[q.st.qk] = true
      l[#l + 1] = q.st.q .. (q.st.a == "turnin" and " (to hand in)" or level and " (" .. level .. ")" or "")
    end
  end
  if #l == 0 then return nil end
  for _, st in ipairs(a.arc.steps) do
    local s = own(st, id) and not met[st.qk] and N.stepState(st) or "none"
    if s ~= "none" then met[st.qk] = true; if s == "done" then done = done + 1 else held = held + 1 end end
  end
  local text = (held + done > 0 and "Still open: " or "Its quests: ") .. names(l, #l == NAMES + 1 and #l or NAMES) .. "."
  local first = #l == 1 and open[1].steps[1]
  if first and first.q and first.qk ~= open[1].st.qk then
    local zone = (N.place(first) or {}).zone
    text = text .. " First comes " .. first.q .. (zone and " (" .. zone .. ")" or "") .. "."
  end
  return text .. (held > 0 and " In your log: " .. held .. "." or "") .. (done > 0 and " Already done: " .. done .. "." or "")
end
-- The question in words, and what stands below it in small letters. With no quest of the dungeon in your log it says that the rest starts in there. Where only the parts of
-- a key are left to find, none of them sure to drop, it says how many.
function R.words(q)
  local name = R.name(q.arc)
  local text = "You are ready to complete " .. name .. ". Would you like to complete the dungeon chain quests now?"
  if q.all then
    text = "You have all the quests for " .. name .. ". Do you want to complete it now?"
    local id = ns.identity()
    local e = look(q.a, id)
    local runs, new = work(e), not e.goal and starts(q.a, id) or {}
    local more, n = rest(q.arc, runs, id)
    if more then text = more .. (n == 1 and not several(runs[1]) and R.short(runs[1]) or "") .. ". Do you want to complete " .. (n == 1 and "it" or "them") .. " now?" end
    if #new == 1 then text = "A quest for " .. name .. " starts inside: " .. new[1].q .. ". Do you want to complete it now?"
    elseif new[1] then text = "The quests left for " .. name .. " start inside. Do you want to complete it now?" end
    local of, n, m = ns.Keys and #runs == 1 and ns.Keys.partOf(runs[1].qk), 0, 0
    for _, o in ipairs(of and ns.Assist and ns.Assist.objectives(runs[1]) or {}) do m = m + 1; if not o.done then n = n + 1 end end
    if m > 1 and n > 0 then text = string.format("You still need %d of the %d parts of the %s from %s. Do you want to go in now?", n, m, of, name) end
  end
  local door, names = ns.Keys and ns.Keys.door(q.arc, q.all) or nil, not q.all and which(q.a, ns.identity()) or nil
  return text, names and door and names .. "\n" .. door or names or door
end
-- your answer (yes; false: No; nil: the window was closed)
function R.answer(q, yes)
  local ui = ns.char.ui
  ui.refused = ui.refused or {}
  if yes then ui.refused[q.arc.key], noes = nil, 0; N.focusArc(q.arc, true, true); return end
  silent[q.arc.key], ui.refused[q.arc.key], noes = q.all and "all" or "some", ui.logins or 1, noes + 1
  local run = ui.run
  if q.only and run and run.yes then N.focusArc(nil); return end -- (a key's quests go no further without it)
  ns.fire("CE_NAV")
end
-- What you said Yes to is over. It asks again at once only for what is new since the run: a quest that a hand-in opened, or one
-- whose work out here is done and that is handed in in there. The answer: is there any? (Never after a Yes that led nowhere.)
local missed -- what to say when a dungeon you followed from the menu ends without a drop that starts a quest
-- from: the level its next quest, or one it wants first, comes at
function R.over(a, id, from)
  local run, e, new = ns.char.ui.run or {}, look(a, id), false
  local l = {}
  for _, st in ipairs(not run.yes and run.once and e.inside or {}) do if unfound(st) then l[#l + 1] = st.q end end
  -- (what the game offers later: when that is. The guide asks about it by itself then)
  local at = not run.yes and later(a, id) or nil
  if from and not run.yes then at = math.min(at or from, from) end
  if l[1] then
    missed = R.name(a.arc) .. " is done for now, but you didn't find what starts " .. names(l, 3) .. ". To go back for " .. (l[2] and "them" or "it") .. ", follow the dungeon again."
      .. (at and " The game offers the next of its quests at level " .. at .. "." or "")
  elseif at then missed = R.name(a.arc) .. " waits for level " .. at .. ", when the game offers the next of its quests: the story goes on meanwhile." end
  for _, l in ipairs({ e.front, e.runs, e.inside }) do
    for _, st in ipairs(l) do if st.a ~= "accept" and (run.old or {})[st.qk] ~= "in" then new = true end end
  end
  for _, q in ipairs(left(a, id)) do if not (run.left or {})[q.st.qk] then new = true end end
  new = new and run.led or false
  if not new then R.hush(a.arc) end
  return new
end

-- that message, once (Ask.lua says it)
function R.missed()
  local msg = missed
  missed = nil
  return msg
end

-- The Dungeon line. arcs: the chapters as the route engine left them; res: the answer so far (its lines are not
-- repeated here). Fills res.dungeonSide (the step), dungeonWhy ("in", "front", "hand", "pick", "lead", "run" or "chain": a step of
-- another chapter, on the way to dungeonLeads, a quest of dungeonFor), dungeonHeld (quests of that chapter in your log) and
-- dungeonNear (steps in your zone that may come beside your way). ask: may the guide ask about one (res.dungeonAsk; only, again:
-- see question)?
function R.choose(res, arcs, id, loc, lifted, ask, only, again)
  whereabouts()
  local L = id.level
  local shown = {}
  for _, k in ipairs({ "step", "side", "classSide" }) do local st = res[k]; if st and st.qk then shown[st.qk] = true end end
  local list, near, by = {}, {}, {}
  for _, a in ipairs(arcs) do
    if #a.open > 0 and not (lifted and lifted[a.arc.key]) then
      local lo, hi = a.arc.lo or 1, a.arc.hi or 60
      if lo <= L + AHEAD then
        local e = look(a, id)
        if L > hi + PAST then e.picks, e.leads = {}, {} end
        e.reach = L >= lo - 2 and (L <= hi + 2 or e.live) and not (a.arc.door and N.wall(a.arc.door)) -- (quests you hold keep a low dungeon worth the trip until they are grey)
        e.n = e.held * 2 + #e.picks + (L < lo and 0 or 1)
        list[#list + 1] = e
        e.i = #list
        if e.reach and (e.held > 0 or #e.picks > 0 or #e.leads > 0) then by[#by + 1] = e end
      end
    end
  end
  local function say(st, why, e)
    res.dungeonSide, res.dungeonWhy, res.dungeonHeld = st, why, e.held
  end
  -- in there: what can be handed in or taken on the spot, then what is left to do
  for _, e in ipairs(list) do
    if R.inside(e.arc) and (#e.inside > 0 or #e.runs > 0) then
      local st = N.logRoom() <= 0 and (e.runs[1] or e.front[1]) or nil
      for _, s in ipairs(e.inside) do if s.a == "turnin" then st = s; break end end
      say(st or e.inside[1] or e.runs[1], "in", e)
      return
    end
  end
  -- out again, and your group with you: what can still be done in front of the door
  for _, e in ipairs(list) do
    local st = at(e.arc, true) and nearest(outside(e, true), loc)
    if st then say(st, "front", e); return end
  end
  if ask then res.dungeonAsk = question(arcs, id, only, again) end
  local kept = N.logRoom() < ENOUGH and N.crowd(id)
  local best, secs, why, of
  local function try(steps, w, e, most)
    local open = {}
    for _, st in ipairs(steps) do
      if not shown[st.qk or false] and not (kept and st.a == "accept") then
        open[#open + 1] = st
        if w ~= "lead" and w ~= "chain" and R.yards(st, loc) then near[#near + 1] = st end
      end
    end
    local st, s = nearest(open, loc, most)
    if st and (not secs or s < secs) then best, secs, why, of = st, s, w, e end
  end
  -- close by
  for _, e in ipairs(list) do try(e.hands, "hand", e, NEAR * 2) end
  for _, e in ipairs(list) do try(e.picks, "pick", e, NEAR) end
  -- the dungeon to collect for: in range, with the most quests of yours
  if not best and #by > 0 then
    table.sort(by, function(x, y) if x.n ~= y.n then return x.n > y.n end return x.i < y.i end)
    try(by[1].picks, "pick", by[1], REACH)
    if not best then try(by[1].leads, "lead", by[1], REACH) end
    -- the run: no "go in" while a quest of the dungeon can still be picked up or unlocked outside (the owner's word)
    for _, e in ipairs(by) do
      if not best and e.held > 0 and e.goal and not shown[e.goal.qk or false] and #left(e.a, id) == 0 and not young(e.a, id) then best, why, of = e.goal, "run", e end
    end
  end
  -- far away: hand in what you carry, then the quests of the dungeons in range, then what unlocks one (nothing orange or red)
  if not best then for _, e in ipairs(list) do try(e.hands, "hand", e) end end
  if not best then for _, e in ipairs(by) do try(e.picks, "pick", e) end end
  for _, e in ipairs(by) do
    if not best then
      local steps, leads = {}, {}
      for _, q in ipairs(left(e.a, id)) do
        for _, st in ipairs(q.steps) do
          if N.levelGate(st, L) == "ok" then steps[#steps + 1] = st; leads[st] = leads[st] or q.st.q end
        end
      end
      try(steps, "chain", e)
      if best then res.dungeonFor, res.dungeonLeads = e.arc, leads[best] end
    end
  end
  if best then say(best, why, of) end
  res.dungeonNear = #near > 0 and near or nil
end

-- A pickup or hand-in right beside your way takes the main line until it is done or you have walked on. Not while
-- you follow a chain of your choice. The quest you already stand at the line with keeps it a little longer.
-- res.besideStep is that step, whatever is put before it afterwards: a flight master, a shop, a hand-in at hand.
local held -- the key of the step that has the main line
function R.beside(res, loc)
  if res.focus or (ns.db and ns.db.settings.dungeonBeside == false) then held = nil; return end
  local st, why = res.dungeonSide, res.dungeonWhy
  if why == "pick" and ns.Nav.logRoom() <= 0 then held = nil; return end -- a full log takes nothing more
  if not st then held = nil; return end
  if why ~= "in" and why ~= "front" then
    if why ~= "hand" and why ~= "pick" then held = nil; return end
    local yd = R.yards(st, loc)
    if not yd or yd > (held == st.key and AWAY or BESIDE) then held = nil; return end
  end
  held = st.key
  res.story, res.storyUpcoming = res.step, res.upcoming
  res.step, res.beside, res.besideStep, res.dungeonSide = st, st.arc, st, nil
  res.upcoming = {}
  if res.side and res.side.qk == st.qk then res.side = nil end
end
-- Called about once a second with your place (N.arrive): has a step come beside your way, or one been left behind? A yes has the whole answer
-- worked out anew, so it is only said where the new answer can be another one: R.beside takes no pickup with a full log.
function R.moved(res, loc)
  if not res or not loc then return false end
  -- (what is done in front of a dungeon: have you come to its door, or left it?)
  local st, here = res.step, ns.char.ui.at
  if here and here.off then
    if (toDoor(here.d) or LEFT) <= THERE then return true end
  elseif st and st.front and not R.inside(st.arc) then
    local yd, mine = toDoor(st.arc.dungeon), here and here.d == st.arc.dungeon
    if yd and mine and yd > LEFT then return true end
    if yd and not mine and (yd <= THERE or yd <= LEFT and (toPlace(N.place(st)) or LEFT) <= THERE) then
      ns.char.ui.at = { d = st.arc.dungeon }
      return true
    end
  end
  if res.focus or res.training then return false end
  if res.beside and res.dungeonWhy ~= "in" and res.dungeonWhy ~= "front" then
    local yd = R.yards(res.besideStep or res.step, loc)
    return not yd or yd > AWAY
  end
  if ns.db and ns.db.settings.dungeonBeside == false then return false end
  local room = N.logRoom() > 0
  for _, st in ipairs(res.dungeonNear or {}) do
    local yd = (room or st.a ~= "accept") and R.yards(st, loc)
    if yd and yd <= BESIDE and not res.beside then return true end
  end
  return false
end

-- the Dungeon line in words
function R.line(res)
  local st = res and res.dungeonSide
  if not st then return nil end
  local arc, n = st.arc, res.dungeonHeld or 0
  if res.dungeonWhy == "run" then
    local door, key = arc.door, ns.Keys and ns.Keys.door(arc, true)
    return string.format("%d quest%s in your log: find a group and go %s%s", n, n == 1 and "" or "s", indoors(st) and "in" or "to the door",
      door and string.format(" (%s, %.0f, %.0f)", door.zone, door.x, door.y) or "") .. (key and (". " .. key) or "")
  end
end
