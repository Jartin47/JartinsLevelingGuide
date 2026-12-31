-- Caves that lie under ground you can walk on: the way in, the ways through them, and out again, for the arrow (Travel.lua).
-- "The location for Abominable Magics is accessed by a cellar and is underground. The location the guide points to is above ground"; "There's a
-- hole in the cave you have to jump down to get to the quest giver" (the owner, 2026-12-29). A map knows no heights, so a spot down there looks
-- like the ground above it. The steps done in such a cave are marked in the routes (under = true): the arrow leads to the way in, and once you
-- are inside along the cave's own ways. Whether you are inside: you came by the way in, or the client says "indoors" (IsIndoors: the cave's rooms
-- are marked so in the game's files) when the guide hasn't seen where you came from, after a login.
-- The ways are our own work: the shortest ones over the floors of the installed game (build 1.60.1), a step from the walls.
-- This one has a hole to jump down and a ledge, so its ways are in here. All other caves and mines that hold a place of the guide are further down:
-- their ways are in the arrow's own map.
local ADDON, ns = ...
local C = {}
ns.Caves = C
-- A cave has ways: x, y, x, y, ... on the zone's map; the first begins on the ground in front of the way in, open: so many of its yards lie
-- outside. links: { from way, its spot, to way, its spot, both = true: there and back, say = what the arrow says there }; a spot is x, y.
-- by: how one gets in; x, y: where. how: what else to know for what lies on a way.
C.list = {
  { name = "the caves under Sunnyglade", by = "down the cellar stairs", zone = "Riverglades", x = 49.9, y = 46.1, open = 18,
    { 49.90, 45.86, 49.90, 47.44, 49.80, 47.66, 49.34, 47.50, 49.00, 47.05, 48.76, 47.05, 48.68, 47.18, 48.40, 48.37, 48.40, 50.18, 48.29, 50.37, 47.56, 50.21,
      47.39, 49.92, 47.39, 49.47, 47.52, 49.28, 47.82, 49.28, 48.27, 48.89, 48.83, 49.08, 48.96, 49.28, 48.96, 49.82, 48.59, 50.43, 48.51, 50.79,
      48.14, 51.08, 46.38, 51.05, 46.02, 51.24, 45.07, 51.24, 44.92, 51.40, 44.68, 51.40 },
    { 47.56, 49.73, 47.58, 48.21, 47.69, 47.41, how = "Then jump down the hole in the cave's floor at 47.6, 49.7." }, -- the room under the hole
    { 47.37, 49.18, 47.26, 49.60, 47.28, 51.06 }, -- in the deepest hall, from under that room's ledge
    links = { { 1, 47.39, 49.70, 2, 47.56, 49.73, say = "Jump down the hole" }, { 2, 47.57, 49.12, 3, 47.37, 49.18, say = "Down the ledge" },
      { 3, 47.28, 51.06, 1, 47.28, 51.06, both = true } } },
}
local STAIRS = 5   -- so near to where the way in begins, or to its open part, you are on it (yards)
local OFF = 45     -- so far off its ways you may be and still be in there: the largest hall is about as wide
local SLACK = 25   -- so far in the client may still say "outdoors"
local JUMP = 40    -- where a cave winds over itself you are where you were a moment ago, give or take
local AHEAD = 12   -- the arrow points so far ahead on the way
local STEPS = 5    -- and so far on the stairs, which are narrow
local SAYS = 40    -- what a link says it says from so far on
local FOOT = 7     -- yards a second: nobody rides in there
local LONG = 10    -- not looked at for so many seconds: you may be anywhere

local function dist(a, b, c, d) return math.sqrt((a - c) ^ 2 + (b - d) ^ 2) end
-- The nearest spot of a way: yards off it, yards along it. from: { spot along it, yards from where you are to there, ... } (nil: you may be anywhere)
local function nearest(w, u, v, from, upto)
  local best, off, along = math.huge, nil, nil
  for i = 1, #w.u - 1 do
    if upto and w.s[i] >= upto then break end
    local du, dv, l = w.u[i + 1] - w.u[i], w.v[i + 1] - w.v[i], w.s[i + 1] - w.s[i]
    local t = math.max(0, math.min(upto and (upto - w.s[i]) / l or 1, 1, ((u - w.u[i]) * du + (v - w.v[i]) * dv) / (l * l)))
    local d, s, far = dist(w.u[i] + du * t, w.v[i] + dv * t, u, v), w.s[i] + t * l, from and math.huge or 0
    for k = 1, from and #from or 0, 2 do far = math.min(far, from[k + 1] + math.abs(s - from[k])) end
    local cost = d + math.max(0, far - JUMP)
    if cost < best - 0.01 then best, off, along = cost, d, s end
  end
  return best, off, along
end
local function spotAt(w, s)
  for i = 1, #w.u - 1 do
    if s <= w.s[i + 1] or i == #w.u - 1 then
      local t = math.max(0, math.min(1, (s - w.s[i]) / (w.s[i + 1] - w.s[i])))
      return w.u[i] + (w.u[i + 1] - w.u[i]) * t, w.v[i] + (w.v[i + 1] - w.v[i]) * t
    end
  end
end
-- a spot of the zone's map in yards from its continent's corner
local function yards(c, x, y)
  local cont, cx, cy = ns.Travel.map.toCont(c.zone, x, y)
  local size = cont and ns.TravelData.size[cont]
  if size then c.cont, c.w, c.h = cont, size[1], size[2]; return cx * size[1], cy * size[2] end
end
-- the ways and links in yards, once (false: the client hasn't said yet where the zone lies)
local function lay(c)
  if c.goes then return true end
  for _, w in ipairs(c) do
    w.u, w.v, w.s = {}, {}, {}
    for i = 1, #w, 2 do
      local u, v = yards(c, w[i], w[i + 1])
      if not u then return false end
      local k = #w.u + 1
      w.u[k], w.v[k], w.s[k] = u, v, k > 1 and w.s[k - 1] + dist(u, v, w.u[k - 1], w.v[k - 1]) or 0
    end
  end
  local goes = {}
  for _, l in ipairs(c.links or {}) do
    local u0, v0 = yards(c, l[2], l[3])
    local u1, v1 = yards(c, l[5], l[6])
    local _, _, a = nearest(c[l[1]], u0, v0)
    local _, _, b = nearest(c[l[4]], u1, v1)
    goes[#goes + 1] = { l[1], a, l[4], b, yd = dist(u0, v0, u1, v1), say = l.say }
    if l.both then goes[#goes + 1] = { l[4], b, l[1], a, yd = dist(u0, v0, u1, v1) } end
  end
  c.goes = goes
  return true
end
-- From a spot of a way to each way: { spot of that way, yards to there, link to take first (false: none), ... }, the shortest first links only
local function reach(c, way, on)
  local at = {}
  for i = 1, #c do at[i] = {} end
  at[way] = { on, 0, false }
  for _ = 1, #c.goes do -- (as many rounds as there are links: then every way round is known)
    for _, g in ipairs(c.goes) do
      local from, to, least, first = at[g[1]], at[g[3]], math.huge, nil
      for k = 1, #from, 3 do
        local yd = from[k + 1] + math.abs(g[2] - from[k]) + g.yd
        if yd < least then least, first = yd, from[k + 2] or g end
      end
      local known
      for k = 1, #to, 3 do if to[k] == g[4] then known = k end end
      if first and (not known or least < to[known + 1] - 0.01) then
        known = known or #to + 1
        to[known], to[known + 1], to[known + 2] = g[4], least, first
      end
    end
  end
  return at
end
-- the same without the links, for nearest()
local function plain(e) local t = {}; for k = 1, #e, 3 do t[#t + 1] = e[k]; t[#t + 1] = e[k + 1] end return t end
-- the way and the spot on it that lie nearest: yards off, way, yards along
local function find(c, u, v, at)
  local best, off, way, on = math.huge, nil, nil, nil
  for i, w in ipairs(c) do
    local cost, o, s = nearest(w, u, v, at and plain(at[i]))
    if cost < best - 0.01 then best, off, way, on = cost, o, i, s end
  end
  return off, way, on
end
local function indoors()
  if not IsIndoors then return nil end
  local v = IsIndoors()
  if ns.plain then v = ns.plain(v) end
  return v and true or false
end

-- The cave you are in, or in front of whose way in you stand, and whether you have gone down into it; or nil
local function look(c, u, v, inn)
  if c.is == "in" then
    local off, way, on = find(c, u, v, reach(c, c.on[1], c.on[2]))
    local front = way == 1 and on <= c.open
    local gone = off > (front and STAIRS or OFF)
    if inn == false and not front then gone = gone or way ~= 1 or on > c.open + SLACK or off > STAIRS end
    if not gone then
      c.on = { way, on }
      if on > c.open or way > 1 then c.down = true elseif on <= 3 then c.down = nil end
      return
    end
  elseif dist(u, v, c[1].u[1], c[1].v[1]) <= STAIRS then
    c.is, c.on, c.down = "in", { 1, 0 }, nil
    return
  elseif inn then
    -- the guide hasn't seen where you came from; or you dropped onto the stairs from their side
    local cost, off, on = nearest(c[1], u, v, nil, c.open + SLACK)
    if off > STAIRS and not c.is then
      local o, way, s = find(c, u, v)
      if o <= OFF then c.is, c.on, c.down = "in", { way, s }, true; return end
    elseif off <= STAIRS then c.is, c.on, c.down = "in", { 1, on }, on > c.open or nil; return end
  end
  c.is, c.on, c.down = "out", nil, nil
end
function C.at(here)
  if not (here and here.zone and here.cx) then return nil end
  for _, c in ipairs(C.list) do
    if c.zone == here.zone and lay(c) and here.cont == c.cont then
      local inn, now = indoors(), GetTime()
      if c.seen and now - c.seen > LONG then c.is, c.on, c.down, c.cx = nil, nil, nil, nil end
      c.seen = now
      if c.cx ~= here.cx or c.cy ~= here.cy or c.inn ~= inn then
        c.cx, c.cy, c.inn = here.cx, here.cy, inn
        look(c, here.cx * c.w, here.cy * c.h, inn)
      end
      if c.is == "in" then return c, c.down end
    end
  end
end

-- the cave of this list a spot marked as under ground lies in (under = true; a name is one of the other caves')
function C.of(p)
  if not (p and p.under == true and p.x) then return nil end
  for _, c in ipairs(C.list) do if c.zone == p.zone then return c end end
end
-- where a spot lies in it: yards off, way, yards along
local function where(c, p)
  if not lay(c) then return nil end
  local u, v = yards(c, p.x, p.y)
  if u then return find(c, u, v) end
end
-- what to know about the way to a spot down there, after the way in
function C.how(p)
  local c = C.of(p)
  local _, way = nil, nil
  if c then _, way = where(c, p) end
  return way and c[way].how or nil
end
-- from a spot of the cave to another: yards, and the link to take first (false: none)
local function trip(c, on, way, s)
  local e, least, first = reach(c, on[1], on[2])[way], math.huge, false
  for k = 1, #e, 3 do
    local yd = e[k + 1] + math.abs(s - e[k])
    if yd < least then least, first = yd, e[k + 2] end
  end
  return least, first
end
-- how many seconds it takes from where you are in there (or from the way in) to a spot down there
function C.deep(c, p, from)
  local off, way, s = where(c, p)
  if not off then return 0 end
  return (trip(c, from and c.on or { 1, 0 }, way, s) + off) / FOOT
end
-- The spot to walk to now, in a cave: { cont, cx, cy, left = yards from there on, say = what to do there }; nil: straight on.
-- target: a spot in it, or nil: out of it
local ahead = {}
function C.aim(c, here, target)
  if C.at(here) ~= c then return nil end
  local off, way, s = 0, 1, 0
  if target then off, way, s = where(c, target) end
  if not off then return nil end
  local at, on = c.on[1], c.on[2]
  local all, first = trip(c, c.on, way, s)
  local to = first and first[2] or s
  local lead = at == 1 and on < c.open and STEPS or AHEAD
  local gap = math.abs(to - on)
  local u, v
  if gap > lead then
    u, v = spotAt(c[at], to > on and on + lead or on - lead)
    ahead.left = all + off - lead
  elseif first then
    u, v = spotAt(c[first[3]], first[4])
    ahead.left = math.max(0, all + off - gap - first.yd)
  elseif target then return nil
  else u, v = spotAt(c[1], 0); ahead.left = 0 end
  ahead.cont, ahead.cx, ahead.cy, ahead.say = c.cont, u / c.w, v / c.h, first and gap <= SAYS and first.say or nil
  return ahead
end

-- ---------- the other caves and mines ----------
-- Their ways are in the arrow's map (WaysData.lua), a layer of its own under the land: Ways.lua leads in by a cave's mouth, through it, and out again.
-- What it has to be told is which of the two layers a step's place is in (C.mark) and in which you are (C.below). The facts are in CavesData.lua.
local REACH = 6    -- yards: that near to a place where the client's word changes between outdoors and indoors you are when it does,
local LATE = 2     -- or were so many seconds ago
local BESIDE = 25  -- yards outside of a cave's box that one of its places may be noted (some are known in whole percent only)
local GUESS = 24   -- nobody saw you go in (a login): indoors and so near to a cave's ways you are taken to be in it
local FAST = 25    -- yards a second: farther than that nobody runs, so you were carried off
local LETTER = { accept = "a", ["do"] = "d", turnin = "t" }
-- a place in yards from the corner of its continent's map: that map's number, east, south
local function onMap(p)
  local D, cont, cx, cy = ns.TravelData, p.cont, p.cx, p.cy
  if not cx then
    local own = D.own and D.own[p.zone]
    if own then cont, cx, cy = own, p.x / 100, p.y / 100 else cont, cx, cy = ns.Travel.map.toCont(p.zone, p.x, p.y) end
  end
  local d = cx and ns.WaysData and ns.WaysData[cont]
  if d then return cont, cx * d.w, cy * d.h end
end
local function inBox(c, u, v, more) local b = c.box; return u >= b[1] - more and u <= b[3] + more and v >= b[2] - more and v <= b[4] + more end

-- What the guide does in these caves: "d87" -> { cave, and if the quest's work is outside as well: its places in there, those outside }
local marks
local function markOf(st)
  if not marks then
    marks = {}
    for _, c in ipairs(ns.CavesData or {}) do
      for _, w in ipairs({ "a", "d", "t", "n" }) do
        for _, id in ipairs(c[w] or {}) do local both = c.also and c.also[w .. id] or {}; marks[w .. id] = { cave = c, down = both[1], up = both[2] } end
      end
    end
  end
  local w = LETTER[st.a]
  if not w then return st.npcId and marks["n" .. st.npcId] end
  for _, id in ipairs(type(st.id) == "table" and st.id or { st.id or tonumber(st.qk) }) do
    if marks[w .. id] then return marks[w .. id] end
  end
end
local function least(l, x, y)
  local best = math.huge
  for i = 1, #l, 2 do best = math.min(best, dist(l[i] * 1.5, l[i + 1], x * 1.5, y)) end
  return best
end
-- The name of the cave a step's place (N.place) lies in, or nil. A place noted on a neighboring zone's map: also where it is on the map of the cave's
-- own zone, for that is the one you are in there.
function C.mark(st, p)
  local m = st.hollow
  if m == nil then m = markOf(st) or false; st.hollow = m end
  if not (m and p and p.x and p.zone) then return nil end
  local c, cont, u, v = m.cave, onMap(p)
  if cont ~= c.map or not inBox(c, u, v, BESIDE) then return nil end
  local x, y = p.x, p.y
  if p.zone ~= c.zone then
    local r, d = ns.Travel.zoneRect(c.zone), ns.WaysData[cont]
    if not (r and r.cont == cont) then return nil end
    x, y = (u / d.w - r.l) / (r.r - r.l) * 100, (v / d.h - r.t) / (r.b - r.t) * 100
  end
  if m.up and least(m.up, x, y) < least(m.down, x, y) then return nil end
  return c.name, c.zone, x, y
end
local function caveOf(p) -- the cave of a marked place (three of them are just called "the cave")
  for _, o in ipairs(ns.CavesData or {}) do if o.name == p.under and o.zone == p.zone then return o end end
end
-- where the ways into the cave of a marked place are, in words
function C.ways(p)
  local c = caveOf(p)
  if not c then return nil end
  local at = {}
  for i = 1, math.min(#c.ways, 6), 2 do at[#at + 1] = (string.format("%.1f, %.1f", c.ways[i], c.ways[i + 1]):gsub("%.0", "")) end
  return (#at > 1 and "the ways in are at " or "the way in is at ") .. table.concat(at, " or ")
end
-- where the pin on the map belongs for a marked place: at the nearest way in, and at the place itself (nil) once you are in there
function C.entrance(p, here)
  local c = caveOf(p)
  if not c or C.below(here) == c then return nil end
  local best, x, y = math.huge, c.ways[1], c.ways[2]
  if here and here.zone == p.zone and here.x then
    for i = 1, #c.ways, 2 do
      local d = dist(c.ways[i] * 1.5, c.ways[i + 1], here.x * 1.5, here.y)
      if d < best then best, x, y = d, c.ways[i], c.ways[i + 1] end
    end
  end
  return { zone = p.zone, x = x, y = y, door = c }
end

-- Which of these caves are you in (false: in none, nil: the client doesn't say indoors from outdoors)? Its word alone doesn't tell, for a house above a
-- cave is indoors too, and a few halls deep in a cave count as outdoors. But it changes at a cave's mouth: who comes by one while it turns to "indoors" is in, and
-- out when it turns back there. Anywhere else a change means nothing. me: where you were when it was last looked at, and the way you came.
local me = { trail = {} }
local function passed(u, v) -- how near to a spot you have been in the last moments
  local best, a, b, t = dist(u, v, me.u, me.v), me.u, me.v, me.trail
  for i = #t - 2, 1, -3 do
    local c, d = t[i], t[i + 1]
    local l = (c - a) ^ 2 + (d - b) ^ 2
    local s = l > 0 and math.max(0, math.min(1, ((u - a) * (c - a) + (v - b) * (d - b)) / l)) or 0
    best, a, b = math.min(best, dist(u, v, a + (c - a) * s, b + (d - b) * s)), c, d
  end
  return best
end
local function border(list)
  local best, cave = REACH, nil
  for _, c in ipairs(ns.CavesData or {}) do
    local l = c[list]
    if l and c.map == me.cont and inBox(c, me.u, me.v, 60) then
      for i = 1, #l, 3 do
        local d = passed(l[i], l[i + 1]) - l[i + 2]
        if d <= best then best, cave = d, c end
      end
    end
  end
  return cave
end
function C.below(here)
  local inn = indoors()
  if inn == nil then return nil end
  if not (here and here.zone and (here.cx or here.x)) then return me.cave or false end
  local now = GetTime()
  if me.u and me.zone == here.zone and me.x == here.x and me.y == here.y and me.cx == here.cx and me.cy == here.cy and me.inn == inn and now - me.t <= LONG and now >= me.t then
    me.t = now
    return me.cave
  end
  local cont, u, v = onMap(here)
  if not cont then me.u, me.cave = nil, false; return false end
  local t, was = me.trail, me.inn
  local gone = me.u and me.cont == cont and dist(u, v, me.u, me.v) or nil
  local seen = gone and now >= me.t and now - me.t <= LONG and gone <= 60 + FAST * (now - me.t)
  if not seen then
    for i = #t, 1, -1 do t[i] = nil end
  elseif #t == 0 or me.t - t[#t] >= 0.2 then
    -- (three numbers a spot: where, when; what is older than LATE goes, but for the last of it)
    while #t > 3 and now - t[6] > LATE do for _ = 1, 3 do table.remove(t, 1) end end
    t[#t + 1], t[#t + 2], t[#t + 3] = me.u, me.v, me.t
  end
  me.zone, me.x, me.y, me.cx, me.cy, me.inn, me.t, me.cont, me.u, me.v = here.zone, here.x, here.y, here.cx, here.cy, inn, now, cont, u, v
  if not seen then
    me.cave, me.sure = false, false
    local off = inn and ns.Ways and ns.Ways.cave(cont, u, v)
    if off and off <= GUESS then
      local size = math.huge
      for _, c in ipairs(ns.CavesData or {}) do
        local b = c.box
        if c.map == cont and inBox(c, u, v, 0) and (b[3] - b[1]) * (b[4] - b[2]) < size then me.cave, size = c, (b[3] - b[1]) * (b[4] - b[2]) end
      end
    end
  elseif inn ~= was then
    local mouth = border("mouths")
    local hall = not mouth and border("halls")
    if mouth then me.cave, me.sure = inn and mouth or false, true
    elseif hall then me.cave, me.sure = hall, true
    elseif not (inn or me.sure) then me.cave = false end -- (it was a guess, and a house)
  end
  if me.cave and not inBox(me.cave, u, v, 10) then me.cave = false end
  return me.cave
end
