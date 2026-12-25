-- Runs.lua: dungeon quests beside the story. Routes/Dungeon_Quests.lua has a chapter for every dungeon with all its
-- quests; this picks the one thing about them worth doing now, for the tracker's gold Dungeon line (res.dungeonSide):
--   in the dungeon: what is left to do in there;
--   outside: a quest to hand in or to pick up close by; then the dungeon of your level with the most of your quests:
--   its quests within a quarter of an hour, and when those are in your log, the run itself; then what is far away.
-- A pickup or a hand-in right beside your way takes the main line for as long as it takes (the story waits on the
-- Story line), unless you follow a chain of your choice. Dungeon quests pay best of all, so none is walked past.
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

-- is this step's quest one of the dungeon's own, done in there or at its door (not a lead-in, nor a delivery after it)?
local function within(st) return not st.lead and not st.errand end
-- yards between you and a step in the zone you are in, or nil
function R.yards(st, loc)
  local p = N.place(st)
  if not (p and p.x and loc and loc.x and p.zone) or (p.zone ~= loc.zone and p.zone ~= loc.realZone) then return nil end
  local w, h
  if ns.Travel and ns.Travel.zoneSize then w, h = ns.Travel.zoneSize(p.zone) end
  if not w then w, h = 4500, 3000 end
  local dx, dy = (p.x - loc.x) / 100 * w, (p.y - loc.y) / 100 * h
  return math.sqrt(dx * dx + dy * dy)
end
-- seconds to a step: the planner's word (Roads.lua), or the walk if it is in your zone
local function trip(st, loc)
  local yd = R.yards(st, loc)
  if yd and yd < 900 then return yd / PACE end
  local p = N.place(st)
  if not (p and p.x and loc and loc.x) then return 3600 end
  local secs
  if ns.Roads and ns.Travel and ns.Travel.place then
    local ok, s = pcall(function()
      return ns.Roads.seconds(ns.Travel.place({ zone = loc.zone, x = loc.x, y = loc.y }), ns.Travel.place({ zone = p.zone, x = p.x, y = p.y }))
    end)
    if ok then secs = s end
  end
  return secs or (yd and yd / PACE) or 2400
end
R.trip = trip

-- how a chapter stands: its quests you hold, those on offer outside, what is to hand in, what is left to do inside
local function look(a, id)
  local e = { a = a, arc = a.arc, held = 0, live = false, picks = {}, hands = {}, runs = {}, inside = {}, leads = {} }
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
    else e.runs[#e.runs + 1] = st end
    if within(st) and st.qk and not counted[st.qk] and (s == "active" or s == "ready") then 
      counted[st.qk] = true; e.held = e.held + 1
      if st.diff ~= "grey" then e.live = true end
    end
  end
  e.goal = e.runs[1] or e.goal -- what takes you in: something to do there, or someone in there to hand in to
  return e
end
R.look = look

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
-- The open steps of one chapter in the order to do them: what is inside while you are in there; else what there is
-- to hand in close by, the quests to collect, then the run, then the rest. first: only the first one is needed.
function R.order(a, id, loc)
  local e = look(a, id)
  local out, put = {}, {}
  local function add(list)
    for _, st in ipairs(list) do if not put[st] then put[st] = true; out[#out + 1] = st end end
  end
  if R.inside(a.arc) then
    for _, st in ipairs(e.inside) do if st.a == "turnin" then add({ st }) end end
    add(e.inside); add(e.runs)
  end
  local function byTrip(list)
    local l = {}
    for _, st in ipairs(list) do l[#l + 1] = { st = st, s = trip(st, loc) } end
    table.sort(l, function(x, y) if x.s ~= y.s then return x.s < y.s end return x.st.si < y.st.si end)
    local o = {}
    for i, x in ipairs(l) do o[i] = x.st end
    return o, l[1] and l[1].s
  end
  local hands, near = byTrip(e.hands)
  if near and near <= NEAR then add({ hands[1] }) end
  add((byTrip(e.picks))); add((byTrip(e.leads)))
  add(e.runs)
  for _, st in ipairs(e.inside) do if st.a == "turnin" then add({ st }) end end -- a part of the run
  add(hands); add(e.inside)
  return out, e
end

-- The Dungeon line. arcs: the chapters as the route engine left them; res: the answer so far (its lines are not
-- repeated here). Fills res.dungeonSide (the step), dungeonWhy ("in", "hand", "pick", "lead" or "run"),
-- dungeonHeld (quests of that chapter in your log) and dungeonNear (steps in your zone that may come beside your way).
function R.choose(res, arcs, id, loc, lifted)
  local L = id.level
  local shown = {}
  for _, k in ipairs({ "step", "side", "classSide" }) do local st = res[k]; if st and st.qk then shown[st.qk] = true end end
  local list, near = {}, {}
  for _, a in ipairs(arcs) do
    if #a.open > 0 and not (lifted and lifted[a.arc.key]) then
      local lo, hi = a.arc.lo or 1, a.arc.hi or 60
      if lo <= L + AHEAD then
        local e = look(a, id)
        if L > hi + PAST then e.picks, e.leads = {}, {} end
        e.reach = L >= lo - 2 and (L <= hi + 2 or e.live) -- (quests you hold keep a low dungeon worth the trip until they are grey)
        e.soon = L < lo
        list[#list + 1] = e
      end
    end
  end
  local function say(st, why, e)
    res.dungeonSide, res.dungeonWhy, res.dungeonHeld = st, why, e.held
  end
  -- in there: what can be handed in or taken on the spot, then what is left to do
  for _, e in ipairs(list) do
    if R.inside(e.arc) and (#e.inside > 0 or #e.runs > 0) then
      local st
      for _, s in ipairs(e.inside) do if s.a == "turnin" then st = s; break end end
      say(st or e.inside[1] or e.runs[1], "in", e)
      return
    end
  end
  local best, secs, why, of
  local function try(steps, w, e, most)
    local open = {}
    for _, st in ipairs(steps) do
      if not shown[st.qk or false] then
        open[#open + 1] = st
        if w ~= "lead" and R.yards(st, loc) then near[#near + 1] = st end
      end
    end
    local st, s = nearest(open, loc, most)
    if st and (not secs or s < secs) then best, secs, why, of = st, s, w, e end
  end
  -- close by
  for _, e in ipairs(list) do try(e.hands, "hand", e, NEAR * 2) end
  for _, e in ipairs(list) do try(e.picks, "pick", e, NEAR) end
  -- the dungeon to collect for: in range, with the most quests of yours
  if not best then
    local pick, score
    for _, e in ipairs(list) do
      if e.reach then
        local n = e.held * 2 + #e.picks + (e.soon and 0 or 1)
        if (e.held > 0 or #e.picks > 0 or #e.leads > 0) and (not score or n > score) then pick, score = e, n end
      end
    end
    if pick then
      try(pick.picks, "pick", pick, REACH)
      if not best then try(pick.leads, "lead", pick, REACH) end
      if not best and pick.held > 0 and pick.goal and not shown[pick.goal.qk or false] then best, why, of = pick.goal, "run", pick end
    end
  end
  -- far away: hand in what you carry, then the quests of the dungeons in range
  if not best then for _, e in ipairs(list) do try(e.hands, "hand", e) end end
  if not best then for _, e in ipairs(list) do if e.reach then try(e.picks, "pick", e) end end end
  if best then say(best, why, of) end
  res.dungeonNear = #near > 0 and near or nil
end

-- A pickup or hand-in right beside your way takes the main line until it is done or you have walked on. Not while
-- you follow a chain of your choice. The quest you already stand at the line with keeps it a little longer.
local held -- the key of the step that has the main line
function R.beside(res, loc)
  if res.focus or (ns.db and ns.db.settings.dungeonBeside == false) then held = nil; return end
  local st, why = res.dungeonSide, res.dungeonWhy
  if why == "pick" and ns.Nav.logRoom() <= 0 then held = nil; return end -- a full log takes nothing more
  if not st then held = nil; return end
  if why ~= "in" then
    if why ~= "hand" and why ~= "pick" then held = nil; return end
    local yd = R.yards(st, loc)
    if not yd or yd > (held == st.key and AWAY or BESIDE) then held = nil; return end
  end
  held = st.key
  res.story, res.storyUpcoming = res.step, res.upcoming
  res.step, res.beside, res.dungeonSide = st, st.arc, nil
  res.upcoming = {}
  if res.side and res.side.qk == st.qk then res.side = nil end
end
-- Called about once a second with your place (N.arrive): has a step come beside your way, or one been left behind?
function R.moved(res, loc)
  if not res or res.focus or not loc then return false end
  if res.beside and res.dungeonWhy ~= "in" then
    local yd = R.yards(res.step, loc)
    return not yd or yd > AWAY
  end
  if ns.db and ns.db.settings.dungeonBeside == false then return false end
  for _, st in ipairs(res.dungeonNear or {}) do
    local yd = R.yards(st, loc)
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
    local door = arc.door
    return string.format("%d quest%s in your log: find a group and go in%s", n, n == 1 and "" or "s",
      door and string.format(" (%s, %.0f, %.0f)", door.zone, door.x, door.y) or "")
  end
end
