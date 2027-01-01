-- Ways.lua: the arrow's waypoints. "It has good routing, including waypoints that bring you through city gates or keep you from jumping
-- off cliffs" (the owner on another guide, 2026-12-28; ours are our own). The arrow leads round mountains, walls, water and cliffs
-- instead of pointing through them: along the way on foot, and straight wherever nothing is in between. It keeps you in the middle of the road
-- where one leads there ("keeping the player in the center of the path and having enough waypoints the arrow moves smoothly", the owner the
-- same day), and off the roads it goes round creatures that are dangerous for you, when the way round is short. In a zone whose highest level is
-- below yours it takes the shortest way, road or not: "players higher level than the zone they are running through can go straight to their
-- objective. They still have to go through chokepoints or path through cities correctly, but they don't have to follow the road to avoid
-- monsters, if it is faster." (the owner, 2026-12-29) The Badlands have no roads: "you can just route around the mountains here" (the owner the
-- same day), so there the open ground is what a road is elsewhere. So it is wherever nothing hostile stands beside the way: "The arrow is too strict
-- everywhere there aren't hostile enemies ... you can just walk straight past." (the owner on the campfire in the Valley of Trials, 2026-12-30)
-- And in the cities, where it keeps to the streets, it goes straight across a hall: "The hallways are generally wide and it points backwards quite
-- often" (the owner on Ironforge, the same day).
-- WaysData.lua holds a map of where one can walk: points, and the ways between them. Travel.lua and Roads.lua go on deciding where to go
-- next (a pass, a flight master, a dock, the step's spot); this file only says how to get there on foot.
--   W.aim(here, target): the spot to walk to now, a little ahead of you on the way { cont, cx, cy, left = yards from there on, lift = take the
--   lift there, round = the way is a good deal longer than the straight line }, or nil: straight ahead.
--   The second answer: true once the way is known (nil, true: the rest of it is straight ahead), "looking" while it is worked out.
--   pass: zones above your level that the way may lead through all the same (Roads.lua has weighed it: plan.pass).
--   The search goes from the target outwards, so it is made once for a target and serves every place you may stand in. Of the way found only
--   the corners are kept: from each the farthest point that can be seen, which is one the map vouches for the ground up to.
-- Where the map is empty or silent the arrow points straight, as it did without any of this.
-- A map knows no heights, so the caves and mines are a layer of their own under the land: a town more in the map's list of zones, whose ways are its
-- streets (w.caves). It meets the land only at the caves' mouths. Caves.lua knows which of the two you are in, and a target in one is marked (under).
local _, ns = ...
local W = {}
ns.Ways = W
local T, R = ns.Travel, ns.Roads
local floor, sqrt, min, max, abs, HUGE = math.floor, math.sqrt, math.min, math.max, math.abs, math.huge
local atan2, PI = math.atan2, math.pi
local byte = string.byte

local CELL = 128          -- yards: the map's points are found by squares of this size
-- What a yard counts: 1 on open ground as on a road; on steep ground as much more as the way up there is longer than the map has it; swimming (so many
-- yards a second) as many times more as it takes longer than walking there, or riding (T.walkSpeed); far out at sea, where one tires, so much more still.
local GROUND, STEEP, SWIM, TIRED = 1, 1.2, 4.72, 1.2
-- A yard through water counts at least WADE, on foot too, and where creatures attack you at least HUNTED, and what they make of it on top: one can't get
-- away from them there. So the way goes round by land, if that isn't much longer.
local WADE, HUNTED = 2.4, 5.5
local function swim(w, kind, more) return (more > 1 and max(w.cost[kind], HUNTED) or w.cost[kind]) * more end
-- Beside creatures that attack you it counts more (price), on a road less so: up to that many times less than on the ground beside it. And so much more
-- a yard counts beside a narrow road, a street or a cave's way, where one keeps to the middle of it and walls are near.
local ROAD, BESIDE = 1.35, 1.35
local function onRoad(more) return max(GROUND, (1 + more) / 2 / ROAD) end
-- From point to point a way over open ground is a tenth longer than what is left of it once its corners are cut, one by the road only a twentieth: the
-- search counts a road's yards so much more.
local LINE = 1.06
-- What a yard of the map's way from a to b counts there. kind: 1 steep, 2 through water, 3 far out in it, 0 else; more: what the creatures beside it make of it
local function worth(w, a, b, kind, more)
  if w.road[a] and w.road[b] then return onRoad(more) * (w.street[a] and w.street[b] and 1 or LINE) end
  if kind == 0 and w.bare[w.Z[a]] then return onRoad(more) end
  return kind > 1 and swim(w, kind, more) or w.cost[kind] * more
end
-- Yards a way counts more that only leads down: a short one is a cliff, and nobody is to jump off it unless the way round is longer still; a long one
-- is a slope, and so is what goes on down from there (where people are known to go down, the stretch is long or there are several in a row).
local CLIFF, SLOPE, ONDOWN = 240, 36, 18
local function dropped(yd, goesOn) return goesOn and ONDOWN or max(SLOPE, CLIFF - 3 * yd) end
local LIFT = 215          -- yards a lift counts: about 25 seconds with the wait
-- A ghost (soul) on the way back to its corpse: nobody sees it, and it walks on the water.
local SOUL = { [0] = GROUND, STEEP, GROUND, GROUND }
local soul, level = false, nil -- what the ways were last worked out for
local GUARDS, ABOVE = 10, 4 -- so many times as much a yard counts beside the other side's guards, and in a zone above your level
local AIR, UNSEEN = 1.8, 30 -- what a yard counts where the map has no way: from you to its nearest point, and from the last one to the goal; and so much more where another point sees you
local LOOK = 400          -- yards: a corner is at most this far from the one before
local STEP = 4            -- yards between two looks at the ground along a line
local WIDE = 9            -- yards to each side that a road's point vouches for (a narrow road's: NARROW)
local AT = 6              -- yards from a corner: you are there
local PAST = 5            -- yards beside a point of stairs in the open: who is beyond it has passed it, as wide as those are
local STRAY = 40          -- yards you have moved away from the way or its next corner: it is looked for again from where you are;
local ASTRAY = 15         -- in a city, where a wall may be in between
local SIGHT = 60          -- yards of the way one looks ahead for the stretch one is on by now, in a city's halls
local SIDE = 1.5          -- yards to each side that have to be free where the way leads straight across a hall
-- The arrow points at a spot that slides along the way ahead of you, so it turns little by little and not at the corners: this many seconds of
-- running ahead (at least so many yards), nearer at a sharp corner, so that you never cut it by more than CUT yards.
local AHEAD, LEAST, CUT = 2.2, 10, 3
local DOOR = 1.5          -- the same in a city, where the corner is a door post, and where stairs or a mouth begin
local MOST = 12000        -- so many points looked at without getting there: no way that can be found from so far off
local AGAIN, FARTHER, FARTHEST = 150, 1500, 24000 -- such a search goes on by FARTHER points each time you have come AGAIN yards nearer, up to so many (the other
                          -- answers hold AGAIN yards as well: from somewhere else there may be a way)
local BUDGET = 2          -- milliseconds a time (up to 2.28.1 it said 1.5, but a long line was one piece of work: half of the slices took over 2, some 6 to 14)
local RISES = 1456         -- Thunder Bluff: it stands on rises, and the land round their feet counts to the city as well
local IDLE, ABOUT, MOVED = 40, 15, 20 -- so many yards walked without getting nearer to the goal and still about the same spot: the way is looked for again; more than MOVED between two looks is no walking
local EMPTY = 45          -- yards from every point of the map: nothing is known about the ground there, and in a city about the walls (the arrow points straight then)
-- In a city whose streets the map has, you are on the street nearest to you, or on another floor's right above or below it (so much farther at most),
-- if one is so near: elsewhere beside any of the city's points. A street's point vouches for so many yards to each side.
local FLOORS, HOUSE, NARROW = 1.5, 25, 3.5
-- Two points hang together when a way between them is no longer than so many times their distance and so many yards.
local ROUND, MORE = 1.3, 12

-- ---------- the map ----------
local WORTH = {}
do
  local abc = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
  for i = 1, 64 do WORTH[byte(abc, i)] = i - 1 end
end
local worlds = {}
function W.forget() worlds = {} end
-- What a yard counts more beside creatures that attack your side (lv: their level, 0: there are none): nothing while they are grey to you, a
-- third more for your equals, and the more the higher they are above you, so the way goes round them where that is short. easy: in a zone below your
-- level only those count that are stronger than you all the same (elites count five levels more).
local function price(lv, elite, pack, level, easy)
  if lv == 0 then return 1 end
  local over = lv - level + (elite and 5 or 0)
  if over <= (easy and 0 or ns.Nav.greyLevel(level) - level) then return 1 end
  local p = over <= 2 and 1.35 or min(6, 1.35 + 0.4 * (over - 2))
  return pack and p * 1.25 or p
end
-- The points and ways of a continent, as far as they are unpacked. By a point's number (its square x 1024 + its own): U, V yards east and
-- south from the map's corner, Z its zone (town[Z]: a city whose streets are in), tight = in a city, a house or a cave (the ground is free only right
-- along a way there), free = where its square's string says how far the ground is free round it, hall = the same of a city's street for who is
-- known to be on its level, road = one of a road's or a street's, street = one of a street's or of a narrow road's, bridge = one of a road's on a
-- bridge or a dock (or the next one on either side), mouth = one of a way from a cave's mouth over the land, edge = one with another level right beside
-- it, stair = the same where the floor is broad enough to pass beside it (1: stairs in the open, 2: one in a cave or before its mouth: beyond), wet = in the water,
-- load = what the creatures and guards beside it make a yard count more, reach = its longest way.
-- into[b] = { a, cost, a, cost, ... }: from where one gets to b, and back; drop[b] the same for ways one can't go back; lift[b]. A cost
-- under 0: the other point's square wasn't open yet when it was read, and this is only the kind of the way. fac: what each of a square's
-- kinds of creatures makes a yard count more, mild: the same in the zones below your level (easy[Z]; for a ghost all of them are). bare[Z]: a
-- zone without roads, whose open ground counts as much as a road does elsewhere.
local function world(cont)
  local w = worlds[cont]
  if w == nil then
    local data = ns.WaysData and ns.WaysData[cont]
    w = data and { data = data, side = data.side or ns.WaysData.side, town = {}, place = {}, n = 0, open = {}, U = {}, V = {}, Z = {}, tight = {}, free = {}, road = {}, street = {}, bridge = {}, mouth = {}, stair = {}, edge = {}, hall = {}, wet = {}, load = {}, into = {}, drop = {},
      lift = {}, reach = {}, cells = {}, near = {}, fac = {}, mild = {}, easy = {}, bare = {}, falls = {}, isle = {}, horde = UnitFactionGroup("player") == "Horde", level = soul and 1000 or UnitLevel("player") or 1, soul = soul, cost = soul and SOUL or { [0] = GROUND, STEEP } } or false
    if w and not soul then w.cost[2] = max(WADE, T.walkSpeed() / SWIM); w.cost[3] = w.cost[2] + TIRED end
    for i, zone in ipairs(w and data.zones or {}) do
      if zone == 0 then w.caves, w.town[i], w.place.caves = i, true, i
      else
        w.easy[i] = R.easy(ns.Zones.name(zone), w.level) or nil
        for _, id in ipairs(data.bare or {}) do if zone == id then w.bare[i] = true end end
      end
    end
    for _, id in ipairs(w and data.towns or {}) do
      for i, zone in ipairs(data.zones) do if zone == id then w.town[i], w.place[ns.Zones.name(id)], w.rises = true, i, id == RISES and i or w.rises end end
    end
    worlds[cont] = w
  end
  return w or nil
end
local function open(w, key)
  w.open[key] = true
  local s = w.data[key]
  if not s then return end
  local U, V, Z, into, drop, lift, reach, cells, road, free = w.U, w.V, w.Z, w.into, w.drop, w.lift, w.reach, w.cells, w.road, w.free
  local function two(at) local a, b = byte(s, at, at + 1); return WORTH[a] * 64 + WORTH[b] end
  local n, groups, kinds, base = two(1), WORTH[byte(s, 3)], WORTH[byte(s, 4)], key * 1024
  local u0, v0, unit = key % 128 * w.side, floor(key / 128) * w.side, w.side / 1024
  w.n = w.n + n
  local at = 5 + groups * 4
  local fac, mild, easy = { [0] = 1 }, { [0] = 1 }, w.easy
  for i = 1, kinds do
    local a, b, c = byte(s, at, at + 2)
    a, b, c = WORTH[a], WORTH[b], WORTH[c]
    at = at + 3
    local lv, elite, pack
    if w.horde then lv, elite, pack = b % 16 * 4 + floor(c / 16), c % 16 >= 8, c % 8 >= 4
    else lv, elite, pack = a, b >= 32, b % 32 >= 16 end
    fac[i], mild[i] = price(lv, elite, pack, w.level), price(lv, elite, pack, w.level, true)
    if floor(c % 4 / (w.horde and 1 or 2)) % 2 == 1 and not w.soul then fac[i], mild[i] = GUARDS, GUARDS end
  end
  w.fac[key], w.mild[key] = fac, mild
  local zone, left, group, held, tight, what = 0, 0, 0, {}, nil, 0
  for i = 0, n - 1 do
    if left == 0 then
      zone, what, left, group = WORTH[byte(s, 5 + group * 4)], WORTH[byte(s, 6 + group * 4)], two(7 + group * 4), group + 1
      tight = zone >= 32 or nil
      zone = zone % 32
    end
    left = left - 1
    local a, b, c, d = byte(s, at, at + 3)
    at = at + 4
    local z = ((WORTH[a] * 64 + WORTH[b]) * 64 + WORTH[c]) * 64 + WORTH[d]
    local id, u, v = base + i, u0 + floor(z / 16384) * unit, v0 + floor(z / 16) % 1024 * unit
    U[id], V[id], Z[id], held[i], reach[id], w.tight[id] = u, v, zone, z % 16, 0, tight
    if what == 0 then free[id] = at; at = at + 6
    elseif what ~= 3 then
      road[id], w.street[id], w.mouth[id], w.edge[id] = true, what == 2 or what > 6 or tight, tight and not w.town[zone] or nil, tight and (what == 2 or what > 8) or nil
      w.bridge[id], w.stair[id] = what == 8 or nil, what == 9 and 1 or what == 10 and 2 or nil
      if what > 3 and what < 9 then free[id], w.hall[id] = at, tight and (what == 5 and at + 6 or at); at = at + (what == 5 and 12 or 6) end
    end
    into[id] = into[id] or {}
    local cell = floor(v / CELL) * 1024 + floor(u / CELL)
    local list = cells[cell]
    if list then list[#list + 1] = id else cells[cell] = { id } end
  end
  local function add(t, b, a, cost) local l = t[b]; if not l then l = {}; t[b] = l end; l[#l + 1] = a; l[#l + 1] = cost end
  local soaked, sum, many = {}, {}, {}
  for i = 0, n - 1 do
    local me = base + i
    for _ = 1, held[i] do
      local a, b, c, d = byte(s, at, at + 3)
      at = at + 4
      local z = ((WORTH[a] * 64 + WORTH[b]) * 64 + WORTH[c]) * 64 + WORTH[d]
      local kind, side, beast = floor(z / 64) % 16, floor(z / 1024) % 16, z % 64
      local other = (key + side % 3 - 1 + (floor(side / 3) - 1) * 128) * 1024 + floor(z / 16384)
      local way = floor(kind / 4) -- 0 both ways, 1 only from me to the other, 2 only back, 3 a lift
      kind = kind % 4
      local here = side == 4
      if way == 3 then
        if fac[beast] ~= GUARDS then -- (the other side's guards beside one of two lifts: by the other one)
          add(lift, me, other, LIFT)
          if here then add(lift, other, me, LIFT) end
        end
      else
        local cost, yd, more = -1 - kind - 4 * beast, 40, (easy[Z[me]] and mild or fac)[beast]
        if here then
          local du, dv = U[me] - U[other], V[me] - V[other]
          yd = sqrt(du * du + dv * dv)
          cost = yd * worth(w, me, other, kind, more)
        end
        if (kind < 2 or yd < 60) and not road[me] and not (here and road[other]) then
          if yd > reach[me] then reach[me] = yd end
          if here and yd > reach[other] then reach[other] = yd end
        end
        soaked[me], sum[me], many[me] = (soaked[me] or 0) + (kind > 1 and 1 or -1), (sum[me] or 0) + more, (many[me] or 0) + 1
        if here then soaked[other], sum[other], many[other] = (soaked[other] or 0) + (kind > 1 and 1 or -1), (sum[other] or 0) + more, (many[other] or 0) + 1 end
        -- (a way into the next square is written in both, and each keeps what leads to its own point)
        if way == 0 then
          add(into, me, other, cost)
          if here then add(into, other, me, cost) end
        elseif way == 2 then add(drop, me, other, cost); w.falls[other] = true
        else
          if here then add(drop, other, me, cost) end
          w.falls[me] = true
        end
      end
    end
  end
  for id, k in pairs(soaked) do
    if k > 0 then w.wet[id] = true end
    if sum[id] > many[id] then w.load[id] = sum[id] / many[id] end
  end
end
-- the squares round a spot, unpacked (pause: called before each, where that is work of its own spread over many frames)
local function around(w, u, v, r, pause)
  for y = max(0, floor((v - r) / w.side)), floor((v + r) / w.side) do
    for x = max(0, floor((u - r) / w.side)), floor((u + r) / w.side) do
      local key = y * 128 + x
      if pause and not w.open[key] then pause() end
      if not w.open[key] then open(w, key) end -- (the arrow may have asked for it meanwhile)
    end
  end
end
-- the points within r yards of a spot: { point, yards, ... }, and how far the nearest is
local function points(w, u, v, r, pause)
  around(w, u, v, r, pause)
  local out, best = {}, HUGE
  local U, V, cells = w.U, w.V, w.cells
  for y = floor((v - r) / CELL), floor((v + r) / CELL) do
    for x = floor((u - r) / CELL), floor((u + r) / CELL) do
      local list = cells[y * 1024 + x]
      for i = 1, list and #list or 0 do
        local id = list[i]
        local du, dv = U[id] - u, V[id] - v
        local d = sqrt(du * du + dv * dv)
        if d <= r then
          out[#out + 1] = id
          out[#out + 1] = d
          if d < best then best = d end
        end
      end
    end
  end
  return out, best
end
-- what a yard of open ground counts at a point: more in the water, beside creatures and guards, in a zone above your level (bad)
local function open_(w, id) return w.street[id] and BESIDE or GROUND end
local function weight(w, bad, id)
  local more = w.load[id] or 1
  local f = w.wet[id] and swim(w, 2, more) or open_(w, id) * (w.bare[w.Z[id]] and onRoad(more) or more)
  return bad and bad[w.Z[id]] and f * ABOVE or f
end

-- ---------- the way ----------
-- a queue: the least first
local function push(q, id, f)
  local n, ids, fs = q.n + 1, q.ids, q.fs
  q.n = n
  while n > 1 do
    local p = floor(n / 2)
    if fs[p] <= f then break end
    ids[n], fs[n] = ids[p], fs[p]
    n = p
  end
  ids[n], fs[n] = id, f
end
local function pop(q)
  local n, ids, fs = q.n, q.ids, q.fs
  local id, li, lf = ids[1], ids[n], fs[n]
  ids[n], fs[n] = nil, nil
  n = n - 1
  q.n = n
  if n > 0 then
    local i = 1
    while true do
      local c = i * 2
      if c > n then break end
      if c < n and fs[c + 1] < fs[c] then c = c + 1 end
      if fs[c] >= lf then break end
      ids[i], fs[i] = ids[c], fs[c]
      i = c
    end
    ids[i], fs[i] = li, lf
  end
  return id
end
-- Is there a short way between two points that lie side by side, or is something between them? (Ways that only lead down don't count.)
local function joined(w, a, b)
  if a == b then return true end
  local pair = a < b and a * 8388608 + b or b * 8388608 + a
  local known = w.near[pair]
  if known ~= nil then return known end
  local U, V, into = w.U, w.V, w.into
  local bu, bv = U[b], V[b]
  local du, dv = U[a] - bu, V[a] - bv
  local most = sqrt(du * du + dv * dv) * ROUND + MORE
  local g, q, seen, ok = { [a] = 0 }, { n = 0, ids = {}, fs = {} }, 0, false
  push(q, a, 0)
  while q.n > 0 and seen < 60 do
    local x = pop(q)
    seen = seen + 1
    if x == b then ok = true; break end
    local key = floor(x / 1024)
    if not w.open[key] then open(w, key) end
    local l, xu, xv = into[x], U[x], V[x]
    for i = 1, #l, 2 do
      local y = l[i]
      if not U[y] then open(w, floor(y / 1024)) end
      local eu, ev = xu - U[y], xv - V[y]
      local d = g[x] + sqrt(eu * eu + ev * ev)
      if d <= most and (not g[y] or d < g[y]) then
        local hu, hv = U[y] - bu, V[y] - bv
        local h = d + sqrt(hu * hu + hv * hv)
        if h <= most then g[y] = d; push(q, y, h) end
      end
    end
  end
  w.near[pair] = ok
  return ok
end
-- The same along a line over the ground: it never goes in at a cave's mouth or out of it (that way is kept point by point), so it doesn't lead over a
-- mountain because a mine leads through below. And it comes to a bridge and leaves it only from one point to the next: not over its side.
local function meet(w, a, b)
  local caves, Z, bridge = w.caves, w.Z, w.bridge
  if caves and (Z[a] == caves) ~= (Z[b] == caves) then return false end
  if bridge[a] == bridge[b] then return joined(w, a, b) end
  for _, l in ipairs({ w.into[a], w.into[b] }) do
    for i = 1, #l, 2 do if l[i] == a or l[i] == b then return true end end
  end
  return false
end
-- Is the ground free from a point to the spot (du, dv) from it? It was measured on the game's own floors, in twelve directions; between two of them
-- it is free up to the line from the end of one to the end of the other (so a wall you stand beside is never seen through). at: where the square's
-- string says how far.
local SIN, COS = {}, {}
for q = 0, 12 do SIN[q], COS[q] = math.sin(q * PI / 6), math.cos(q * PI / 6) end
local function sides(w, id) return w.data[floor(id / 1024)], w.hall[id] and ns.WaysData.hall or ns.WaysData.free end
local function reaches(s, free, at, q)
  local a = WORTH[byte(s, at + floor(q / 2))]
  return free[q % 2 == 0 and floor(a / 8) or a % 8]
end
local function clearing(w, id, at, du, dv)
  local q, s, free = floor(atan2(dv, du) / PI * 6) % 12, sides(w, id)
  return 2 * (du * SIN[q + 1] - dv * COS[q + 1]) / reaches(s, free, at, q) + 2 * (dv * COS[q] - du * SIN[q]) / reaches(s, free, at, (q + 1) % 12) <= 1
end
-- Does a point vouch for the ground at a spot (du, dv) from it? From it the ground is free up to there; a road's for the road besides, a street's or a
-- narrow road's right beside it. Where nobody measured it (in the water) no farther than a little more than half its longest way; in a house or a
-- cave only right beside it, and along its ways.
local function vouches(w, id, du, dv)
  local d, at, street = du * du + dv * dv, w.free[id], w.street[id]
  if at then
    if clearing(w, id, at, du, dv) then return true end
    if not w.road[id] then return false end
  end
  if not (w.tight[id] or street) then
    local r = w.road[id] and WIDE or max(14, min(70, w.reach[id] * 0.62))
    return d <= r * r
  end
  if d <= (street and NARROW * NARROW or 196) then return true end
  if street and d > 400 then return false end
  local U, V, road, l = w.U, w.V, w.road, w.into[id]
  for k = 1, #l, 2 do
    local y = l[k]
    if not U[y] then open(w, floor(y / 1024)) end
    local eu, ev = U[y] - U[id], V[y] - V[id]
    local part = (du * eu + dv * ev) / (eu * eu + ev * ev + 0.01)
    if part >= 0 and part <= 1 then
      local fu, fv = du - eu * part, dv - ev * part
      if fu * fu + fv * fv <= (street and (road[y] and NARROW * NARROW or 0) or 100) then return true end
    end
  end
  return false
end
-- In a city, whose halls are wider than the line in their middle: does a street's point see a spot? sure: it isn't known on which level the spot is, so
-- only as far as there is but one.
local function sees(w, id, u, v, sure)
  local at = id and w.hall[id]
  return at and clearing(w, id, sure and w.free[id] or at, u - w.U[id], v - w.V[id]) or false
end
-- And does it see the whole line between two spots of its level? Between two of the twelve directions the ground is free up to a straight line, so the
-- line lies in it if its ends do and the spots where it crosses a direction.
local function across(w, id, u0, v0, u1, v1)
  if not (sees(w, id, u0, v0) and sees(w, id, u1, v1)) then return false end
  local s, free = sides(w, id)
  local at, du, dv, eu, ev = w.hall[id], u0 - w.U[id], v0 - w.V[id], u1 - w.U[id], v1 - w.V[id]
  for q = 0, 11 do
    local a, b = du * SIN[q] - dv * COS[q], eu * SIN[q] - ev * COS[q]
    if a * b < 0 then
      local t = a / (a - b)
      local d = (du + (eu - du) * t) * COS[q] + (dv + (ev - dv) * t) * SIN[q]
      if d > 0 and d > reaches(s, free, at, q) then return false end
    end
  end
  return true
end
-- the same with SIDE yards to each side of the line, but for its ends (a door, or the wall one stands beside)
local function hallway(w, id, u0, v0, u1, v1)
  if not across(w, id, u0, v0, u1, v1) then return false end
  local du, dv = u1 - u0, v1 - v0
  local d = sqrt(du * du + dv * dv)
  if d < 4 * SIDE then return true end
  local eu, ev, t = -dv / d * SIDE, du / d * SIDE, 2 * SIDE / d
  local au, av, bu, bv = u0 + du * t, v0 + dv * t, u1 - du * t, v1 - dv * t
  return across(w, id, au + eu, av + ev, bu + eu, bv + ev) and across(w, id, au - eu, av - ev, bu - eu, bv - ev)
end
-- The points that vouch for the ground at a spot and are not much farther than the nearest. Into out, the nearest first; how many. The land's and
-- the caves' under it each for themselves, so that neither hides the other (the land's come first); low: only the caves' (true) or the land's (false).
-- pause: called before a square is unpacked (nothing is under way here by then).
local off = {}
local function under(w, u, v, out, low, pause)
  around(w, u, v, 70, pause)
  local U, V, Z, cells, caves = w.U, w.V, w.Z, w.cells, w.caves
  local n, bd, cd = 0, HUGE, HUGE
  for y = floor((v - 70) / CELL), floor((v + 70) / CELL) do
    for x = floor((u - 70) / CELL), floor((u + 70) / CELL) do
      local list = cells[y * 1024 + x]
      for i = 1, list and #list or 0 do
        local id = list[i]
        local du, dv = u - U[id], v - V[id]
        local d = du * du + dv * dv
        if d < 4900 and (low == nil or low == (Z[id] == caves)) and vouches(w, id, du, dv) then
          n = n + 1
          out[n], off[n] = id, d
          local first
          if Z[id] == caves then
            if d < cd then cd, first = d, bd == HUGE end
          elseif d < bd then bd, first = d, true end
          if first and n > 1 then out[n], off[n] = out[1], off[1]; out[1], off[1] = id, d end
        end
      end
    end
  end
  if n < 2 then return n end
  local lim, k = (sqrt(bd) * 1.5 + 12) ^ 2, 1
  for i = 2, n do if off[i] <= lim or Z[out[i]] == caves then k = k + 1; out[k] = out[i] end end
  return k
end
-- The points beside two spots a few yards apart: does one of them vouch for both, or two for the spot halfway? (Each may see its own, and a wall
-- that ends farther off stands between them.)
local function carried(w, cur, have, nxt, on, u0, v0, u1, v1)
  local U, V = w.U, w.V
  for b = 1, have do local id = cur[b]; if vouches(w, id, u1 - U[id], v1 - V[id]) then return true end end
  for a = 1, on do local id = nxt[a]; if vouches(w, id, u0 - U[id], v0 - V[id]) then return true end end
  local mu, mv, one = (u0 + u1) / 2, (v0 + v1) / 2, false
  for b = 1, have do local id = cur[b]; if vouches(w, id, mu - U[id], mv - V[id]) then one = true; break end end
  for a = 1, one and on or 0 do local id = nxt[a]; if vouches(w, id, mu - U[id], mv - V[id]) then return true end end
  return false
end
-- Is the ground clear along a line, and what does it cost? nil: something is in between, or the map doesn't know. Followed from point to point: on
-- it goes by the points that hang together with those before, so what lies beside a cliff doesn't lead over it. p and q are the points beside its
-- two ends (without p it begins with those under its start, low: in a cave or not). blind0, blind1: that near to either end the map need not vouch for
-- the ground (you stand in a house, the goal is one). pause: a long line is work of its own (every LOOKS steps it is called, and before a square is unpacked).
-- It may stop in the middle of a line then, and the arrow looks along others meanwhile: so a search has tables of its own for the points (sets; work).
local mine = { {}, {}, {}, {} }
local sets, LOOKS = mine, 4
local function clear(w, bad, u0, v0, u1, v1, p, q, blind0, blind1, low, pause)
  local du, dv = u1 - u0, v1 - v0
  local d = sqrt(du * du + dv * dv)
  local n = max(1, floor(d / STEP))
  local s, cost = d / n, 0
  local cur, nxt, all = sets[1], sets[2], sets[3]
  local have = 0
  if p then cur[1], have = p, 1 elseif blind0 == 0 then have = under(w, u0, v0, cur, low, pause) end
  local pu, pv = blind0 == 0 and u0 or nil, v0 -- the spot before, if the map knows it
  for k = 1, n - 1 do
    local at = k / n
    local u, v = u0 + du * at, v0 + dv * at
    local only
    if have == 0 then only = low end
    if pause and k % LOOKS == 0 then pause() end
    local many = under(w, u, v, all, only, pause)
    if many > 0 then
      local on = 0
      for a = 1, many do
        local id, ok = all[a], have == 0
        for b = 1, have do if ok then break end; ok = meet(w, cur[b], id) end
        if ok then on = on + 1; nxt[on] = id end
      end
      if on == 0 or have > 0 and pu and not carried(w, cur, have, nxt, on, pu, pv, u, v) then return nil end
      cost = cost + s * weight(w, bad, nxt[1])
      cur, nxt, have, pu, pv = nxt, cur, on, u, v
    elseif d * at > blind0 and d * (1 - at) > blind1 then return nil
    else cost, pu = cost + s, nil end
  end
  if q and have > 0 then
    local ok = false
    for b = 1, have do if meet(w, cur[b], q) then ok = true; break end end
    nxt[1] = q
    if not ok or pu and blind1 == 0 and not carried(w, cur, have, nxt, 1, pu, pv, u1, v1) then return nil end
  end
  return cost + s
end
-- Which points count as beside a spot: the nearest, and those not much farther. Who stands at the foot of a cliff may have a point on top of
-- it nearer than the next one below; which side a place is on the map doesn't say. The side that is quicker to get to is tried first. (Of 212
-- places with two sides the nearest point was on the right one for 142, and who gets it wrong stands before it and sees it, while the long way
-- round to a wrong side would be walked for nothing.) wide: no way leads there, the points hang in the air: those round them too. from: the
-- point you were beside a moment ago; what hangs together with it goes first. z: the city the spot is in, by its place in the map's list of zones
-- (0: none, nil: it isn't known): what lies outside of it isn't beside it, however near, and nothing in it is beside a spot outside. The caves count
-- as one: nothing in them is ever beside a spot on the land. Second value: how far the nearest is (only: nothing but that is worked out).
local function beside(w, u, v, most, wide, from, z, pause, only)
  if z and z > 0 and not wide then
    -- the street you are on, by the points at both ends of the stretch
    local l, found, best = points(w, u, v, HOUSE + 12, pause), {}, HUGE
    local U, V, Z, into = w.U, w.V, w.Z, w.into
    for i = 1, #l, 2 do
      local a = l[i]
      local ways = into[a]
      for k = 1, Z[a] == z and #ways or 0, 2 do
        local b = ways[k]
        if not U[b] then open(w, floor(b / 1024)) end
        if a < b and Z[b] == z then
          local du, dv, eu, ev = U[b] - U[a], V[b] - V[a], u - U[a], v - V[a]
          local len = du * du + dv * dv
          local part = len > 0 and max(0, min(1, (eu * du + ev * dv) / len)) or 0
          local d = sqrt((eu - du * part) ^ 2 + (ev - dv * part) ^ 2)
          best = min(best, d)
          found[#found + 1], found[#found + 2], found[#found + 3] = d, a, b
        end
      end
    end
    if only and best <= HOUSE then return nil, best end
    if best <= HOUSE then
      local out, own, seen = {}, {}, {}
      -- (in a hall the nearest street may lead back first: those that see you count too, if they are sure to lie on your level)
      for i = 1, #l, 2 do
        local id = l[i]
        if Z[id] == z and w.hall[id] and sees(w, id, u, v, not (from and joined(w, from, id))) then
          seen[id] = true
          own[#own + 1] = id; own[#own + 1] = l[i + 1]; out[#out + 1] = id; out[#out + 1] = l[i + 1]
        end
      end
      for i = 1, #found, 3 do
        for k = i + 1, found[i] <= best + FLOORS and i + 2 or 0 do
          local id = found[k]
          if not seen[id] then
            seen[id] = true
            local d = sqrt((U[id] - u) ^ 2 + (V[id] - v) ^ 2)
            out[#out + 1] = id; out[#out + 1] = d * AIR * BESIDE
            if from and joined(w, from, id) then own[#own + 1] = id; own[#own + 1] = d * AIR * BESIDE end
          end
        end
      end
      return from and #own > 0 and own or out, best
    end
  end
  local l, best = points(w, u, v, most, pause)
  local low = w.caves ~= nil and z == w.caves
  if w.caves and not low then
    local land = {}
    best = HUGE
    for i = 1, #l, 2 do if w.Z[l[i]] ~= w.caves then land[#land + 1] = l[i]; land[#land + 1] = l[i + 1]; best = min(best, l[i + 1]) end end
    l = land
  end
  if z and next(w.town) then
    local own, near = {}, HUGE
    for i = 1, #l, 2 do
      local at = w.Z[l[i]]
      if z > 0 and at == z or z == 0 and not w.town[at] then own[#own + 1] = l[i]; own[#own + 1] = l[i + 1]; near = min(near, l[i + 1]) end
    end
    if #own > 0 then l, best = own, near end
  end
  if only then return nil, best end
  local lim, seen = min(most, wide and best * 2 + 60 or best * 1.5 + 25), HUGE
  local out, own, U, V = {}, {}, w.U, w.V
  -- (what the ground up to it costs, where the map vouches for it)
  local costs = {}
  for i = 1, wide and 0 or #l, 2 do
    local id, d = l[i], l[i + 1]
    if d < 70 and vouches(w, id, u - U[id], v - V[id]) then costs[id] = d * open_(w, id); seen = min(seen, d) end
  end
  if seen < HUGE then
    lim = max(lim, min(most, seen * 1.5 + 25))
    for i = 1, #l, 2 do
      local id = l[i]
      if l[i + 1] <= lim and not costs[id] then
        if pause then pause() end -- (in a city that can be hundreds of lines)
        costs[id] = clear(w, nil, u, v, U[id], V[id], nil, id, 0, 0, low, pause)
      end
    end
  end
  for i = 1, #l, 2 do
    local id, d = l[i], l[i + 1]
    if d <= lim then
      d = costs[id] or (d * AIR + (seen < HUGE and UNSEEN or 0)) * (low and BESIDE or GROUND)
      out[#out + 1] = id; out[#out + 1] = d
      if from and joined(w, from, id) then own[#own + 1] = id; own[#own + 1] = d end
    end
  end
  return #own > 0 and own or out, best
end
-- Is a way of that city (or cave) near a spot, and how far off is it?
local function away(w, u, v, z, pause) return select(2, beside(w, u, v, EMPTY, nil, nil, z, pause, true)) end
-- The map has points no way leads away from: a court in Dalaran, a terrace. So few of them hang together (the number of one of them, or false).
local function isle(w, id, pause)
  local known = w.isle[id]
  if known ~= nil then return known end
  local seen, todo, n, name = { [id] = true }, { id }, 1, id
  while #todo > 0 do
    local x = table.remove(todo)
    local key = floor(x / 1024)
    if pause and not w.open[key] then pause() end
    if not w.open[key] then open(w, key) end
    if n > 60 or w.falls[x] or w.lift[x] then name = false; break end
    local l = w.into[x]
    for i = 1, #l, 2 do
      local y = l[i]
      if not seen[y] then seen[y] = true; n = n + 1; todo[#todo + 1] = y end
    end
  end
  for x in pairs(seen) do w.isle[x] = name end
  return name
end
-- where to begin: the points beside you, but none from which no way leads to where the goal's are
local begin
function begin(w, u, v, wide, from, u1, v1, z0, z1, pause)
  local near, off = beside(w, u, v, 120, wide, from, z0, pause)
  local goals
  local out = {}
  for i = 1, #near, 2 do
    local name = isle(w, near[i], pause)
    if name and not goals then
      goals = {}
      local ends = beside(w, u1, v1, 200, nil, nil, z1, pause)
      for k = 1, #ends, 2 do goals[isle(w, ends[k], pause) or 0] = true end
    end
    if not name or goals[name] then out[#out + 1] = near[i]; out[#out + 1] = near[i + 1] end
  end
  if #out > 0 or #near == 0 or wide then return out, off end
  return begin(w, u, v, true, nil, u1, v1, z0, z1, pause)
end
-- all ways to a goal, looked for from there outwards, first towards (tu, tv): f.g[point] what the way costs from it, f.nxt the next point (0: the
-- goal), f.up: that next one is reached by a lift, f.down: by a way that only leads down; f.off: how far the map is from the goal, f.blind: that near to
-- it the map need not vouch for the ground (it stands in a house); f.ends: the points beside it, the cheapest first
local function field(w, u, v, tu, tv, bad, wide, z, pause)
  local f = { w = w, u = u, v = v, tu = tu, tv = tv, bad = bad, g = {}, nxt = {}, up = {}, down = {}, done = {}, n = 0, ids = {}, fs = {}, seen = 0, ends = {} }
  local ends, best = beside(w, u, v, 200, wide, nil, z, pause)
  for i = 1, #ends, 2 do
    local id, d = ends[i], ends[i + 1]
    f.g[id], f.nxt[id] = d, 0
    local du, dv = w.U[id] - tu, w.V[id] - tv
    push(f, id, d + sqrt(du * du + dv * dv))
    f.ends[#f.ends + 1] = id
  end
  table.sort(f.ends, function(a, b) if f.g[a] ~= f.g[b] then return f.g[a] < f.g[b] end return a < b end)
  f.off, f.blind = best, min(60, best + 4) -- (no farther: what hides it from the nearest point may be the wall of a town)
  return f
end
-- The search goes on for somebody who is at (tu, tv) by now: first towards there. (What is done stays: the cheapest way from there doesn't depend on that.)
local function turn(f, tu, tv, pause)
  local U, V, ids, n, had, q = f.w.U, f.w.V, f.ids, f.n, {}, { ids = {}, fs = {}, n = 0 }
  for i = 1, n do
    local id = ids[i]
    if not (f.done[id] or had[id]) then
      push(q, id, f.g[id] + sqrt((U[id] - tu) ^ 2 + (V[id] - tv) ^ 2))
      had[id] = true -- (it may have been in there several times)
    end
    if pause and i % 64 == 0 then pause() end
  end
  f.tu, f.tv, f.ids, f.fs, f.n = tu, tv, q.ids, q.fs, q.n -- (all at once: the job may be given up at any pause)
end
-- Go on until the cheapest of these points to begin from is known: those beside (u0, v0). pause: called now and then.
local function widen(f, near, u0, v0, pause)
  local w, g, nxt, up, down, done, bad = f.w, f.g, f.nxt, f.up, f.down, f.done, f.bad
  local U, V, tu, tv = w.U, w.V, f.tu, f.tv
  local best, air, left, easy = HUGE, {}, 0, w.easy
  local most = 150 + sqrt((u0 - tu) ^ 2 + (v0 - tv) ^ 2) -- (you may have come some way from where the search was made for)
  for i = 1, #near, 2 do
    local id = near[i]
    air[id] = near[i + 1]
    if done[id] then best = min(best, g[id] + air[id]) else left = left + 1 end
  end
  local heavy = {}
  local function relax(x, l, lift, drop)
    local gx, goesOn = g[x], down[x]
    for i = 1, #l, 2 do
      local y, c = l[i], l[i + 1]
      if not done[y] then
        if not U[y] and pause then pause() end
        if not U[y] then open(w, floor(y / 1024)) end
        if c < 0 then -- (its square is open now: what it costs)
          local du, dv = U[x] - U[y], V[x] - V[y]
          c = -c - 1
          local kind, more = c % 4, (easy[w.Z[x]] and w.mild or w.fac)[floor(x / 1024)][floor(c / 4)]
          c = sqrt(du * du + dv * dv) * worth(w, x, y, kind, more)
          l[i + 1] = c
        end
        local by = heavy[y]
        if by == nil then by = bad and bad[w.Z[y]] and ABOVE or 1; heavy[y] = by end
        local d = gx + c * by
        if drop then local du, dv = U[x] - U[y], V[x] - V[y]; d = d + dropped(sqrt(du * du + dv * dv), goesOn) end
        local old = g[y]
        if not old or d < old then
          g[y], nxt[y], up[y], down[y] = d, x, lift, drop
          local du, dv = U[y] - tu, V[y] - tv
          push(f, y, d + sqrt(du * du + dv * dv))
        end
      end
    end
  end
  local k = 0
  while f.n > 0 and left > 0 and f.seen < (f.most or MOST) and f.fs[1] < best + most do -- (what is still open can't be cheaper then)
    local x = pop(f)
    if not done[x] then
      done[x] = true
      f.seen = f.seen + 1
      if air[x] then left = left - 1; best = min(best, g[x] + air[x]) end
      local key = floor(x / 1024)
      if pause and not w.open[key] then pause() end
      if not w.open[key] then open(w, key) end
      relax(x, w.into[x])
      if w.drop[x] then relax(x, w.drop[x], nil, true) end
      if w.lift[x] then relax(x, w.lift[x], true) end
      k = k + 1
      if pause and k % 16 == 0 then pause() end
    end
  end
  return best < HUGE
end

-- ---------- its corners ----------
-- The corners from a spot on, by the point the way begins with: c.u, c.v, c.id (nil at the goal, which is the last, and where no point of the
-- map is), c.g what is left of the way there, c.cost what the stretch up to it costs, c.lift[k]: a lift goes from there to the next, c.on[k]:
-- the stretch up to it is a road's (1) or in a city whose streets the map has (2), c.edge[k]: another level lies right beside it, c.i[k]: which of the
-- way's points (c.path) it is. A road is kept point by point, in the middle, and so are the streets, but for where they go round by a hall's corner
-- and one can go straight across. On open ground the way goes straight to whichever point of it makes the rest cheapest, or a little farther where
-- that is as good: so it meets a road at a slant and leaves it at one. In a zone below your level, and where nothing beside it attacks you, a road is
-- open ground too: its bends are cut.
-- blind0: that far from where it begins the map need not vouch for the ground (all of it counts where it is known).
local function corners(f, u, v, from, off, blind0, pause)
  local w, nxt, up, g, bad = f.w, f.nxt, f.up, f.g, f.bad
  local U, V, road, town, Z, easy = w.U, w.V, w.road, w.town, w.Z, w.easy
  local path, x = {}, from
  while x and x ~= 0 do path[#path + 1] = x; x = nxt[x] end
  local n, c = #path, { u = { [0] = u }, v = { [0] = v }, id = {}, g = {}, cost = {}, lift = {}, i = {}, on = {}, edge = {}, stair = {} }
  -- (is the ground known where you stand, and at the goal?)
  local cu, cv, p, i, blind, low = u, v, from, 0, blind0, Z[from] == w.caves
  if under(w, u, v, sets[4], low) > 0 then p, blind, blind0 = low and from or nil, 0, 0 end -- (in a cave another floor may lie right above this one)
  if under(w, f.u, f.v, sets[4], Z[path[n]] == w.caves) > 0 then f.blind = 0 end
  -- A cave's mouth may lie on a ledge or a platform, over the ground beside it: the way from there to the land is kept point by point, like a street,
  -- and nothing on it or behind it is seen from before it, nor anything outside from within. gate: the last place up to the k-th point where the way
  -- goes by one.
  local mouth, gate = w.mouth, {}
  for k = 1, n do
    local a, b = path[k - 1], path[k]
    gate[k] = a and (mouth[a] and (mouth[b] or town[Z[b]]) or mouth[b] and town[Z[a]]) and k or gate[k - 1] or 0
  end
  local function shut(k) return gate[k] > i and (low or mouth[path[k]] or town[Z[path[k]]]) end
  -- the stretch from the k-th point to the next: a road to keep to, as something beside it attacks you, or it is narrow?
  local load, street = w.load, w.street
  local function kept(k)
    local a, b = path[k], path[k + 1]
    return b ~= nil and road[a] and road[b] and (street[a] and street[b] or not easy[Z[a]] and (load[a] or load[b]) ~= nil)
  end
  local rest = off + g[from] -- what the way costs from here on
  local onto, exit, ride = 0, nil, -1 -- the last point of the way on a road; where the road you are on ends; the last point a lift goes from (nothing is seen past one)
  for k = 1, n do
    if kept(k) then onto = k + 1 end
    if up[path[k]] then ride = k end
  end
  local function look(k, most) -- straight from here to the k-th point: what it costs, or nil; and whether it is too far off
    local id = path[k]
    local du, dv = U[id] - cu, V[id] - cv
    if du * du + dv * dv > most * most then return nil, true end
    if pause then pause() end
    return clear(w, bad, cu, cv, U[id], V[id], p, id, blind, 0, low, pause)
  end
  -- In a city: from here straight across a hall to the point of the way (n + 1: the goal) where that saves most. The goal's level isn't known.
  local function straight()
    if low or gate[i + 1] > i or not town[Z[path[i + 1]]] or i > 0 and not town[Z[path[i]]] then return nil end
    local run, best, to, au, av = 0, i == 0 and 1 or 3, nil, cu, cv
    for k = i + 1, min(n + 1, i + 14) do
      local id = path[k]
      if id and (gate[k] > i or not town[Z[id]]) or k > i + 1 and up[path[k - 1]] then break end
      local bu, bv = id and U[id] or f.u, id and V[id] or f.v
      run = run + sqrt((bu - au) ^ 2 + (bv - av) ^ 2)
      if run > 90 then break end
      local d = sqrt((bu - cu) ^ 2 + (bv - cv) ^ 2)
      if run - 1.12 * d > best then
        if pause then pause() end
        for q = max(1, i), min(n, k) do
          if hallway(w, path[q], cu, cv, bu, bv) and (id or sees(w, path[q], bu, bv, true)) then best, to = run - 1.12 * d, k; break end
        end
      end
      au, av = bu, bv
    end
    return to
  end
  -- Straight on to the goal from here: what it costs, if that is no more than most, else nil. The way ends with the point beside the goal that was the
  -- quickest to get to from point to point; if that one isn't in sight along the line, another one beside the goal may be.
  local function home(most, far)
    local gu, gv = f.u - cu, f.v - cv
    local d = sqrt(gu * gu + gv * gv)
    if i <= ride or shut(n) or d > far then return nil end
    local all = clear(w, bad, cu, cv, f.u, f.v, p, path[n], blind, f.blind, low, pause)
    if all then return all <= most and all or nil end
    if low or gate[n] > i or d > (i == 0 and far or 250) or d > 0.9 * rest then return nil end
    for k = 1, min(4, #f.ends) do
      local id = f.ends[k]
      if id ~= path[n] and nxt[id] == 0 and not (mouth[id] or town[Z[id]]) then
        if pause then pause() end
        all = clear(w, bad, cu, cv, f.u, f.v, p, id, blind, f.blind, nil, pause)
        if all and all <= most then
          for q = n, i + 2, -1 do path[q] = nil end
          path[i + 1], n = id, i + 1
          return all
        end
      end
    end
  end
  local last -- what the last stretch, to the goal, costs
  while i < n do
    local rides = i > 0 and up[path[i]]
    local far, along, paid = i + 1, false, nil
    local over = not rides and straight()
    if over then
      local d = over > n and sqrt((f.u - cu) ^ 2 + (f.v - cv) ^ 2) or sqrt((U[path[over]] - cu) ^ 2 + (V[path[over]] - cv) ^ 2)
      if over > n then last = d; break end
      far, along, paid = over, i > 0 and 2, d
    elseif i == 0 and n > 1 and not low and town[Z[from]] and town[Z[path[2]]] and not up[from] and gate[2] == 0 then
      -- You stand beside a street: the way begins there, and not at one end of the stretch, which may lie behind you.
      local au, av, bu, bv = U[from], V[from], U[path[2]], V[path[2]]
      local du, dv = bu - au, bv - av
      local part = ((u - au) * du + (v - av) * dv) / (du * du + dv * dv + 0.01)
      local pu, pv = au + du * part, av + dv * part
      local d = sqrt((u - pu) ^ 2 + (v - pv) ^ 2)
      if part > 0 and part < 1 and d <= HOUSE then
        c.u[1], c.v[1], c.id[1], c.g[1], c.cost[1], c.i[1] = pu, pv, from, g[path[2]] + (1 - part) * sqrt(du * du + dv * dv), d * AIR * BESIDE, 1
        p, i, blind, cu, cv, rest, far = from, 1, 0, pu, pv, c.g[1], nil
      end
    elseif i > 0 and not rides and (gate[i + 1] > i or town[Z[path[i]]] and town[Z[path[i + 1]]]) then along = 2
    elseif i > 0 and not rides and kept(i) then
      along = 1
      if not exit or exit <= i then
        exit = i + 1
        while exit < n and kept(exit) and not (up[path[exit]] or mouth[path[exit + 1]]) do exit = exit + 1 end
      end
      if g[path[i]] - g[path[exit]] < 150 and not up[path[exit]] then -- (near its end the way may leave it sooner, at a slant)
        local best = rest - 3
        for k = exit + 1, min(n, exit + 4) do
          if shut(k) then break end
          local all, over = look(k, 250)
          if over or up[path[k - 1]] then break end
          if all and all + g[path[k]] <= best then best, far, along, paid = all + g[path[k]], k, false, all end
        end
        last = along and exit + 4 >= n and home(best, 250) or nil
        if last then break end
      end
    elseif not rides then
      last = home(onto > i and rest + 3 or rest * 1.05 + 14, 1200)
      if last then break end
      -- the points of the way that can be seen from here
      local best, seen, miss, k = rest, {}, 0, i + 2
      while k <= n and miss < 3 and not up[path[k - 1]] do
        if not shut(k) then
          local all, over = look(k, LOOK)
          if over then break end
          if all then
            miss = 0
            seen[#seen + 1] = k; seen[#seen + 1] = all
            best = min(best, all + g[path[k]])
          else miss = miss + 1 end
        end
        k = k + 1
      end
      for m = 1, #seen, 2 do
        local k, all = seen[m], seen[m + 1]
        local id = path[k]
        if all + g[id] <= (kept(k - 1) and best or best + 4 + 0.03 * all) then far, paid = k, all end
      end
    end
    if far then
      local id = path[far]
      local k = #c.u + 1
      c.u[k], c.v[k], c.id[k], c.g[k], c.cost[k], c.lift[k], c.i[k], c.on[k], c.edge[k] = U[id], V[id], id, g[id], paid or rest - g[id], up[id], far, along or nil, w.edge[id]
      p, i, blind, cu, cv, rest = id, far, 0, U[id], V[id], g[id]
    end
  end
  local k = #c.u + 1
  c.u[k], c.v[k], c.g[k], c.i[k], c.cost[k] = f.u, f.v, 0, n, last or rest
  for q = 1, k - 1 do -- (the corners of stairs in the open, and the map's own right beside one; of a cave's the marked ones alone, before its mouth too)
    local broad = w.stair[c.id[q] or 0]
    if broad then
      c.stair[q] = true
      for j = broad == 2 and k or max(1, q - 4), min(k - 1, q + 4) do
        local z = Z[c.id[j] or 0]
        if z ~= w.caves and not town[z or 0] and (c.u[j] - c.u[q]) ^ 2 + (c.v[j] - c.v[q]) ^ 2 < 225 then c.stair[j] = true end
      end
    end
  end
  -- A corner on open ground is turned as early as can be: from the first of three spots on the stretch before it where the next corner is in sight.
  for k = 1, #c.u - 1 do
    if not (c.on[k] or c.on[k + 1] or c.lift[k] or c.lift[k - 1] or k + 1 < #c.u and c.lift[k + 1]) then
      local au, av, bu, bv, goal = c.u[k - 1], c.v[k - 1], c.u[k], c.v[k], k + 1 == #c.u
      for part = 0.25, 0.75, 0.25 do
        local xu, xv = au + (bu - au) * part, av + (bv - av) * part
        if pause then pause() end
        local all = clear(w, bad, xu, xv, c.u[k + 1], c.v[k + 1], c.id[k], goal and path[n] or c.id[k + 1], k == 1 and blind0 or 0, goal and f.blind or 0, nil, pause)
        if all and all <= c.cost[k] * (1 - part) + c.cost[k + 1] + 1 then
          c.u[k], c.v[k], c.id[k], c.cost[k], c.cost[k + 1] = xu, xv, nil, c.cost[k] * part, all
          break
        end
      end
    end
  end
  k = #c.u
  c.left, c.rest = { [k] = 0 }, { [k] = 0 } -- from each corner on: the yards, and what they cost
  for m = k - 1, 1, -1 do
    local du, dv = c.u[m + 1] - c.u[m], c.v[m + 1] - c.v[m]
    c.left[m], c.rest[m] = c.left[m + 1] + sqrt(du * du + dv * dv), c.rest[m + 1] + c.cost[m + 1]
  end
  c.path = path
  return c
end
-- The way from a spot to a goal: the search and its corners, or nil and why. f: a search made before for the same goal. at: the point beside you.
-- z0, z1: the cities the two are in (beside). One that got nowhere near you ("far") comes back as the third value, to go on with from where you are by
-- then (f.far): begun anew it would look at the same points again. After FARTHEST points it is begun anew all the same.
local function find(w, u0, v0, u1, v1, bad, f, at, pause, z0, z1)
  if f and f.far then
    if f.seen >= FARTHEST then f = nil else f.most = f.seen + FARTHER; turn(f, u0, v0, pause) end -- (it went the wrong way for long: one from the start may do)
  end
  if w.rises and z0 and z1 and z0 ~= w.rises and z1 ~= w.rises then -- (who has nothing to do in Thunder Bluff isn't led up a lift and down another)
    local all = { [w.rises] = true }
    for i in pairs(bad or all) do all[i] = true end
    bad = all
  end
  for try = f and 0 or 1, 3 do
    local near, gap = begin(w, u0, v0, try == 3, at, u1, v1, z0, z1, pause)
    if #near == 0 then return nil, "off" end
    if try > 0 then f = field(w, u1, v1, u0, v0, bad, try > 1, z1, pause) end
    if f.off > 200 then return nil, "off" end
    if widen(f, near, u0, v0, pause) then
      local from, off, best = nil, 0, HUGE
      for i = 1, #near, 2 do
        local id, d = near[i], near[i + 1]
        if f.done[id] and f.g[id] + d < best then from, off, best = id, d, f.g[id] + d end
      end
      return f, corners(f, u0, v0, from, off, min(EMPTY, gap + 4), pause)
    end
    if (try > 0 or f.far) and f.seen >= (f.most or MOST) then f.far = true; return nil, "far", f end
  end
  return nil, "none"
end
-- the whole way at once, in yards on a continent's map (tests): its corners, the yards along them, the search. zone0, zone1: the zones of the two
function W.find(cont, u0, v0, u1, v1, bad, zone0, zone1)
  local w = world(cont)
  if not w then return nil, "no map" end
  local f, c = find(w, u0, v0, u1, v1, bad, nil, nil, nil, zone0 and (w.place[zone0] or 0), zone1 and (w.place[zone1] or 0))
  if not f then return nil, c end
  local du, dv = c.u[1] - u0, c.v[1] - v0
  return c, sqrt(du * du + dv * dv) + c.left[1], f
end

-- ---------- the arrow ----------
local function clock() return debugprofilestop and debugprofilestop() or GetTime() * 1000 end
local trips = {} -- the last few goals: the way to each, as far as it is known
local asked = {} -- the last question: standing still, the answer is the same (until a search is done: W.made)
local function on() return not (W.off or ns.db and ns.db.settings.waypoints == false) end
-- The zones to keep out of: above your level, and neither the one you are in nor the one you go to, nor one the way has to lead through. And the
-- caves, unless you are in one or go to one (deep): a mine with two mouths is no short cut.
local function above(w, here, target, pass, deep)
  local bad
  if w.soul then return nil end
  if w.caves and not deep then bad = { [w.caves] = true } end
  for i, id in ipairs(w.data.zones) do
    local name = id ~= 0 and ns.Zones.name(id) or nil
    if name and name ~= here.zone and name ~= target.zone and R.tooHigh(name) and not (pass and pass:find(name, 1, true)) then bad = bad or {}; bad[i] = true end
  end
  return bad
end
-- The city you are in, by its place in the map's list of zones (0: none). The Undercity lies right below the ruins of Lordaeron, which count to the
-- land round them; should the client call the zone there Undercity as well, the name of the place says which of the two it is. down: the cave you are
-- in (false: in none; nil: the client doesn't tell, then it goes by the way you followed, by).
local RUINS, ruins = 153, nil -- the client's number for that place, and its name
local function cityOf(w, here, down, by)
  if w.caves and (down or down == nil and by) then return w.caves end
  local z = w.place[here.zone or ""] or 0
  if z > 0 and w.data.zones[z] == 1458 and GetSubZoneText and C_Map and C_Map.GetAreaInfo then
    if ruins == nil then ruins = ns.plain(C_Map.GetAreaInfo(RUINS)) or false end
    if ruins and ns.plain(GetSubZoneText()) == ruins then return 0 end
  end
  return z
end
local function yards(u, v, c, k)
  local du, dv = c.u[k] - u, c.v[k] - v
  return sqrt(du * du + dv * dv)
end
-- work out the way of a trip a little further; done: t.c (its corners) or t.none
local function work(t)
  local w, stop = t.w, clock() + BUDGET
  t.pause = t.pause or function() if clock() > t.stop then coroutine.yield() end end
  t.stop = stop
  t.job = t.job or coroutine.create(function()
    local old = not t.anew and t.f or nil
    t.anew = nil
    -- (a city's map has streets everywhere but in its houses: no way near you or the goal, so nothing is known there)
    if not t.c and (t.goes > 0 and away(w, t.u, t.v, t.goes, t.pause) > EMPTY or t.z > 0 and away(w, t.u0, t.v0, t.z, t.pause) > EMPTY) then t.none = "city" return end
    local f, c, far = find(w, t.u0, t.v0, t.u, t.v, t.bad, old, not t.carried and t.at or nil, t.pause, t.z, t.goes)
    t.f = f or far or t.f
    t.fresh, t.none = f and c, not f and c or nil
  end)
  t.sets = t.sets or { {}, {}, {}, {} }
  sets = t.sets
  local ok, err = coroutine.resume(t.job)
  sets = mine
  if not ok then t.job = nil; error(err, 0) end
  if coroutine.status(t.job) ~= "dead" then return end
  t.job = nil
  W.made = (W.made or 0) + 1
  if t.fresh then t.c, t.k, t.at, t.fresh, t.looked, t.su, t.bk = t.fresh, 1, t.fresh.path[1], nil, -1, nil, nil end
end
-- Something in here went wrong, with that trip (nil: before there was one): the arrow points straight on it from now on, instead of failing twenty times a
-- second. Only where it goes wrong again and again (WRONG times) all the waypoints are off until the next login, and the player is told so, once.
local WRONG, wrong, doing = 3, 0, nil
function W.failed(err)
  ns.fail("ways", err)
  local t = doing
  if t then t.job, t.c, t.f, t.again, t.none = nil, nil, nil, nil, "wrong" end
  asked.t, wrong = nil, wrong + 1
  if wrong < WRONG or W.off then return end
  W.off = true
  ns.print("The arrow's waypoints have failed " .. WRONG .. " times, so they are off until your next login or /reload. The arrow points straight until then.")
end
-- a little in every frame until it is done (the arrow itself asks twenty times a second): the trip followed now, or the first of two (the way to the
-- walk's end, and the one to the next place on it)
local worker = CreateFrame("Frame")
worker:Hide()
worker:SetScript("OnUpdate", function(self)
  local t
  for i = 1, #trips do if not t and trips[i].job and trips[i].seen == trips[1].seen then t = trips[i] end end
  if not t or W.off then self:Hide() return end
  doing, t.byFrame = t, true
  local ok, err = pcall(work, t)
  if not ok then W.failed(err) end
end)
-- The point of the map you are beside: on the way itself the nearer end of the stretch you walk, else one that hangs together with the last one
-- (the nearest may lie on top of the cliff you stand under).
local function at(t, u, v, k)
  local w, path, U, V = t.w, t.c.path, t.w.U, t.w.V
  for i = k > 1 and t.c.i[k - 1] or 1, t.c.i[k] - 1 do
    local a, b = path[i], path[i + 1]
    local du, dv = U[b] - U[a], V[b] - V[a]
    local len = du * du + dv * dv
    local part = len > 0 and max(0, min(1, ((u - U[a]) * du + (v - V[a]) * dv) / len)) or 0
    local eu, ev = u - U[a] - du * part, v - V[a] - dv * part
    if eu * eu + ev * ev <= 225 then return part < 0.5 and a or b end
  end
  local goal = k == #t.c.u and path[#path] -- (at the goal: the point the way to it ended with)
  if goal and (U[goal] - u) ^ 2 + (V[goal] - v) ^ 2 <= 225 then return goal end
  local near, last = sets[4], t.at
  local many = under(w, u, v, near, t.z == w.caves)
  for i = 1, many do if joined(w, last, near[i]) then return near[i] end end
  local du, dv = U[last] - u, V[last] - v
  if many > 0 and du * du + dv * dv > 10000 then return near[1], true end -- (you did get over whatever is in between)
  return last
end
-- The stretch up to a corner, as you walk it: how much of it lies behind you (1: you are past it), how far beside it you are, and where on it that
-- is. The one you are on begins where you stood when the way was last looked at (t.bu, t.bv).
local function stretch(t, u, v, k)
  local c = t.c
  local au, av = c.u[k - 1], c.v[k - 1]
  if k == t.bk then au, av = t.bu, t.bv end
  local du, dv = c.u[k] - au, c.v[k] - av
  local len = du * du + dv * dv
  local part = len > 0 and ((u - au) * du + (v - av) * dv) / len or 1
  local s = max(0, min(1, part))
  local pu, pv = au + du * s, av + dv * s
  return part, sqrt((u - pu) ^ 2 + (v - pv) ^ 2), pu, pv
end
-- The spot to walk to, far yards along the way from (pu, pv) on, which lies on the stretch to corner k; nearer where going straight to it would cut
-- a corner by more than cut yards (door: one at an end of a narrow stretch), but for a hall's, where one can go straight to it. And what is left of the
-- way from there, and which corner its stretch leads to.
local function through(w, c, a, b, u0, v0, u1, v1) -- (does one of the way's points from the a-th to the b-th see all of a line?)
  for i = max(1, a or 1), min(#c.path, b or a) do if across(w, c.path[i], u0, v0, u1, v1) then return true end end
  return false
end
local function ahead(c, u, v, k, pu, pv, far, cut, door, w)
  local n, m, on = #c.u, k, c.on
  local function cuts(au, av)
    local du, dv = au - u, av - v
    local all = du * du + dv * dv
    for q = k, m - 1 do
      local eu, ev = c.u[q] - u, c.v[q] - v
      local street = on[q] == 2 or on[q + 1] == 2
      local along, most = eu * du + ev * dv, (street and door or cut) * sqrt(all)
      -- (one where the way turns back over itself lies behind you, or beyond the spot: else the arrow would turn before it, and back again, for ever)
      if (abs(eu * dv - ev * du) > most or along < -most or along > all + most) and not (street and through(w, c, c.i[q - 1], c.i[q + 1] or c.i[q], u, v, au, av)) then return true end
    end
  end
  while true do
    local du, dv = c.u[m] - pu, c.v[m] - pv
    local d = sqrt(du * du + dv * dv)
    local s, ends = d > far and far / d or 1, m == n or c.lift[m] or c.edge[m]
    if m > k and cuts(pu + du * s, pv + dv * s) then
      local lo, hi = 0, s
      for _ = 1, 6 do
        local x = (lo + hi) / 2
        if cuts(pu + du * x, pv + dv * x) then hi = x else lo = x end
      end
      s, ends = lo, true
    end
    if s < 1 or ends then return pu + du * s, pv + dv * s, d * (1 - s) + c.left[m], m end
    far, pu, pv, m = far - d, c.u[m], c.v[m], m + 1
  end
end
-- Can one go straight from here to a spot on the stretch to corner k, as far as its points see?
local function reach(t, u, v, k, pu, pv)
  local w, c = t.w, t.c
  local du, dv = pu - u, pv - v
  local d = sqrt(du * du + dv * dv)
  local most = d > NARROW and 1 - NARROW / d or 0 -- (right beside its line it is free)
  return through(w, c, c.i[k - 1], c.i[k], u, v, u + du * most, v + dv * most)
end
-- In a hall one walks beside the line, and a street's corners lie close together: which of the next stretches are you on by now? The nearest to you of
-- those that begin within SIGHT yards of way, if it is nearer than the one you were on and one can go straight to it. (In a city, on your way to the
-- first street, you come to one of its later stretches: go on from there.)
local function onward(t, u, v, k, off, pu, pv)
  local c, to = t.c, nil
  local new = k == 1 and not c.on[1] and t.z > 0 and t.z ~= t.w.caves
  local run = yards(pu, pv, c, k)
  for j = k + 1, #c.u do
    if run > SIGHT or c.lift[j] or c.lift[j - 1] or not (c.on[j] == 2 or c.on[j - 1] == 2) then break end
    local _, off2, qu, qv = stretch(t, u, v, j)
    if off2 <= off + 0.01 and (new and off2 <= NARROW or reach(t, u, v, j, qu, qv)) then off, to = off2, j end
    run = run + yards(c.u[j - 1], c.v[j - 1], c, j)
  end
  return to
end
-- Beside the way on open ground: can one go straight from here to the next corner but one, or to the next, and what does that cost? The spot it was looked
-- from (nil: a long line is looked along a little at a time, like a search, and this one isn't done yet), the corner (false: to neither), the cost.
local function straightOn(t, u, v, k)
  local c, w, e = t.c, t.w, t.eye
  if e and (e.c ~= c or e.k ~= k or (e.u - u) ^ 2 + (e.v - v) ^ 2 > 25) then e = nil end
  if not e then
    e = { c = c, k = k, u = u, v = v, sets = { {}, {}, {}, {} } }
    local function pause() if clock() > e.stop then coroutine.yield() end end
    e.job = coroutine.create(function()
      local n, on = #c.u, c.on
      for q = min(n, k + 1), k, -1 do
        if q == k or not (on[q] or c.lift[k]) then
          local all = clear(w, t.bad, u, v, c.u[q], c.v[q], t.at, q == n and c.path[#c.path] or c.id[q], t.z > 0 and 12 or EMPTY, q == n and t.f.blind or 0, nil, pause)
          if all and (q == k or all <= yards(u, v, c, k) * open_(w, t.at) + c.cost[q]) then return q, all end
        end
      end
      return false
    end)
  end
  e.stop, sets, t.eye = clock() + BUDGET, e.sets, nil
  local ok, q, all = coroutine.resume(e.job)
  sets = mine
  if not ok then error(q, 0) end
  if coroutine.status(e.job) ~= "dead" then t.eye = e; return nil end
  return e, q, all
end
-- Stairs in the open are wide, and so is many a cave's ramp, and nobody walks exactly in their middle: a corner of them is behind you
-- once you are past it, up to PAST yards beside it, or nearer to what comes right after it (on the inside of a turn) than to the stretch you were on. Not where the way leads back beside itself: the next
-- flight there is another one, whoever is on this one. Where they go straight on there is nothing to turn at, and the arrow doesn't swing to the side for
-- it. And a way that begins in the middle of a flight, with the point of the map behind you, begins where you stand. (A cave's never farther than PAST from
-- the corner, wherever the client says you are: so far to either side it was walked; those before its mouth twice as far.)
local function beyond(t, u, v, k, part, off, d)
  if part >= 1 and d <= PAST then return true end
  local c, run = t.c, 0
  local most = (t.z == t.w.caves or t.w.Z[c.id[k] or 0] == t.w.caves) and PAST or 2 * PAST
  local au, av = c.u[k] - c.u[k - 1], c.v[k] - c.v[k - 1]
  local all = au * au + av * av
  for j = k + 1, min(k + 3, #c.u) do -- (the map has points of its own right beside a corner now and then)
    local part2, off2 = stretch(t, u, v, j)
    local bu, bv = c.u[j] - c.u[j - 1], c.v[j] - c.v[j - 1]
    local len = sqrt(all * (bu * bu + bv * bv))
    local turn = len > 0 and (au * bu + av * bv) / len or 1 -- (the cosine: 1 straight on, -1 right back)
    if j == k + 1 and turn > 0.98 and d <= most and off <= PAST and all > PAST * PAST then return true end
    if part2 > 0 and (d <= most and off2 < off - 0.5 or k < 3 and part2 < 1 and off2 <= 2 and c.stair[j - 1] and c.stair[j])
      and (k == 1 or all < PAST * PAST or turn > -0.5) then return true end
    run = run + yards(c.u[j - 1], c.v[j - 1], c, j)
    if run > PAST then break end
  end
  return false
end
-- where to go now, or nil: straight to the goal
local function follow(t, u, v)
  local c, w = t.c, t.w
  local n, k, on = #c.u, t.k, c.on
  local deep = t.z == w.caves -- (nobody rides in there, and ramps wind up and down right beside each other)
  local part, off, pu, pv = stretch(t, u, v, k)
  local by = (on[k] == 2 or on[k + 1] == 2) and onward(t, u, v, k, off, pu, pv)
  if by then k = by; part, off, pu, pv = stretch(t, u, v, k) end
  -- which stretch are you on? On to the next one at a corner, past it, or nearer to what comes after it
  while k < n do
    local d = yards(u, v, c, k)
    local go
    if c.lift[k] or c.lift[k - 1] then go = d <= AT
    elseif c.edge[k] then -- (stairs, a narrow ramp, a ledge: a step beside it another level begins, so on only once you were at it, or are on the next stretch)
      local part2, off2 = stretch(t, u, v, k + 1)
      go = d <= 1.5 or off2 <= 1 and part2 > 0 and off2 < off
      if not go then
        if t.byc ~= c or t.byk ~= k or d < t.byd then t.byc, t.byk, t.byd = c, k, d else go = t.byd <= 2 and d > t.byd + 0.3 end
      end
    else
      go = d <= 1.5 or part >= 1 and d <= (on[k] == 1 and STRAY or 10)
      if not go and k == 1 and not (on[1] or on[2] or c.lift[2]) then
        go = select(2, stretch(t, u, v, 2)) <= 2 -- (it begins with a few steps back: you stand on what comes after them)
      end
      if not go and d <= (on[k] == 1 and on[k + 1] and STRAY or AT) then
        local _, off2 = stretch(t, u, v, k + 1)
        go = off2 < off - 0.5
      end
      if deep and not go then -- (you were at it, and go away from it again: turned, however sharp it is)
        if t.byc ~= c or t.byk ~= k or d < t.byd then t.byc, t.byk, t.byd = c, k, d else go = t.byd <= 3 and d > t.byd + 0.3 end
      end
    end
    if not go and (c.stair[k] or c.stair[k + 1] and not c.edge[k]) then go = beyond(t, u, v, k, part, off, d) end
    if not go then break end
    k = k + 1
    part, off, pu, pv = stretch(t, u, v, k)
  end
  if k ~= t.k then t.k, t.bk = k, nil end
  local hall = w.hall[c.id[k] or 0] or w.hall[c.id[k + 1] or 0]
  local far, cut, stray = max(LEAST, AHEAD * (deep and 7 or T.walkSpeed())), on[k] == 2 and DOOR or CUT, hall and ASTRAY or STRAY
  -- Beside the way (you went round something, or a fight took you there): on open ground straight on from here, if the ground is clear; on a road,
  -- or where something is in between, back to it; and where that isn't clear either, or you are far off, the way is looked for again.
  local now, ride = GetTime(), c.lift[k - 1] or c.lift[k] and yards(u, v, c, k) < 15
  if off > 6 and not ride and (t.eye or abs(now - t.looked) >= 0.5 and (u ~= t.su or v ~= t.sv)) then
    t.looked, t.su, t.sv = now, u, v
    t.at, t.carried = at(t, u, v, k)
    local plain = open_(w, t.at)
    local rest = off * plain + yards(pu, pv, c, k) + c.rest[k] -- what the way still costs from here
    local from, q, all = u, nil, nil
    if not (on[k] or hall) then from, q, all = straightOn(t, u, v, k) end
    if q then
      if q ~= k then t.k, k = q, q end
      t.bk, t.bu, t.bv = k, from.u, from.v
      part, off, pu, pv = stretch(t, u, v, k)
      rest = all + c.rest[k]
    end
    -- you took a way of your own, or were carried off: is there a much shorter one from here by now?
    local g = from and t.f.done[t.at] and t.f.g[t.at]
    if g and g + plain * sqrt((w.U[t.at] - u) ^ 2 + (w.V[t.at] - v) ^ 2) + 25 < 0.85 * rest then t.u0, t.v0, t.again = u, v, true end
    if off > ASTRAY and stray == ASTRAY and reach(t, u, v, k, pu, pv) then stray = STRAY end
    if from and (off > stray or off > 12 and abs(now - (t.sought or 0)) >= 3) then
      local au, av = ahead(c, u, v, k, pu, pv, max(far, 1.5 * off), cut, DOOR, w)
      if off > stray or not clear(w, t.bad, u, v, au, av, t.at, nil, EMPTY, 20) then -- (the old one holds until the new one is known)
        t.u0, t.v0, t.sought, t.again = u, v, now, true
      end
    end
  end
  t.wait = off > 6 and not ride and (t.eye ~= nil or u ~= t.su or v ~= t.sv)
  if k == n then return nil end
  if c.edge[k] or c.edge[k - 1] then far = max(4, far / (1 + 2 * off)) end -- (soon back to the line, which may be no wider than a stair)
  local au, av, left, m = ahead(c, u, v, k, pu, pv, max(far, (on[k] and 1.5 or 4) * off), max(cut, off), max(DOOR, off), w)
  -- (the spot is right at your feet: a corner so sharp that it is as good as turned)
  while m > k and (au - u) ^ 2 + (av - v) ^ 2 < (deep and 1.5 or 9) do
    k = m
    t.k, t.bk = k, nil
    if k == n then return nil end
    part, off, pu, pv = stretch(t, u, v, k)
    au, av, left, m = ahead(c, u, v, k, pu, pv, max(far, 1.5 * off), max(cut, off), max(DOOR, off), w)
  end
  -- walking to and fro, and no nearer to the goal? The way is looked for again from here (somewhere else by now: not before five times as many yards,
  -- since whoever goes round a wall comes nearer after it)
  local rest = left + sqrt((au - u) ^ 2 + (av - v) ^ 2)
  if t.bestOf ~= c or rest < t.best - 1 then t.bestOf, t.best, t.went, t.idle, t.mu, t.mv = c, rest, 0, 0, u, v
  else
    t.went = t.went + min(MOVED, sqrt((u - t.lu) ^ 2 + (v - t.lv) ^ 2))
    if t.went > IDLE then
      t.went, t.idle = 0, t.idle + 1
      if t.idle == 5 or (u - t.mu) ^ 2 + (v - t.mv) ^ 2 < ABOUT * ABOUT then t.bestOf, t.at, t.carried = nil, at(t, u, v, k); t.u0, t.v0, t.again = u, v, true end
      t.mu, t.mv = u, v
    end
  end
  t.lu, t.lv = u, v
  local way, s = t.way, w.data
  if not way then way = { cont = t.cont }; t.way = way end
  way.cx, way.cy, way.left = au / s.w, av / s.h, left
  if t.own then way.zone, way.x, way.y = t.own, way.cx * 100, way.cy * 100 end
  local all, line = yards(u, v, c, k) + c.left[k], sqrt((t.u - u) ^ 2 + (t.v - v) ^ 2)
  way.round = all > (way.round and 1.35 * line + 40 or 1.5 * line + 60) or nil
  -- a lift: from 60 yards before it until you leave its spot (its top is right above its foot, and the client doesn't say how high you are)
  way.lift = c.lift[k] and yards(u, v, c, k) < 60 or k > 1 and c.lift[k - 1] and yards(u, v, c, k - 1) < 15 or k > 2 and c.lift[k - 2] and yards(u, v, c, k - 2) < 15 or nil
  return way
end
-- does the way somebody follows have them in a cave? By the last corner they passed (one that is no point of the map lies on open ground)
local function deepOn(t, u, v)
  local w, c = t.w, t.c
  local id = c and t.k > 1 and (c.id[t.k - 1] or 0) or t.at
  return w.caves ~= nil and id ~= nil and w.Z[id] == w.caves and (not c or select(2, stretch(t, u, v, t.k)) < 60)
end
-- Are you up on Thunder Bluff's rises (z: their place in the map's list of zones), or on the land round their feet? The last corner you passed of the way
-- you followed until now, t, tells; away from it you are up there where a street runs near you.
local function upOn(w, t, u, v, z)
  local c = t and t.w == w and t.c
  if c and select(2, stretch(t, u, v, t.k)) < 60 then
    local id = t.k > 1 and (c.id[t.k - 1] or 0) or t.at
    if id then return w.Z[id] == z end
  elseif t and t.w == w and t.job then return t.z == z end
  return away(w, u, v, z) <= EMPTY
end
-- The next corner on the way from here to there, or nil: straight ahead (nothing is in between, the map doesn't know, or the way isn't worked out yet).
--   known: only a way that has been worked out before.
function W.aim(here, target, pass, known)
  doing = nil
  if not (on() and here and target) then return nil end
  local L = UnitLevel("player")
  if T.soul() ~= soul or L ~= level then soul, level = T.soul(), L; W.forget(); trips = {}; asked.t = nil end -- (you died, are alive again, or gained a level: the ways count otherwise)
  local t, down = asked.t, nil
  if ns.Caves then down = ns.Caves.below(here) end
  if t and target == asked.target and here.x == asked.x and here.y == asked.y and here.cx == asked.cx and here.cy == asked.cy and here.zone == asked.zone
    and down == asked.down and t == trips[1] and t.pass == pass and W.made == asked.made and not (t.job or t.again or t.wait) then t.seen = GetTime(); return asked.way, asked.known end
  asked.t = nil
  local cont, cx, cy = R.onMap(here)
  local cont2, tx, ty = R.onMap(T.place(target))
  local w = cont and cont == cont2 and world(cont)
  if not w then return nil end
  local u, v, gu, gv = cx * w.data.w, cy * w.data.h, tx * w.data.w, ty * w.data.h
  t = nil
  local last, deep = trips[1], type(target.under) == "string" and w.caves or nil -- (the trip followed until now; is the goal in a cave?)
  local z = cityOf(w, here, down, down == nil and last and last.w == w and deepOn(last, u, v))
  if z > 0 and z == w.rises and not upOn(w, last, u, v, z) then z = 0 end
  for i = 1, #trips do
    local o = trips[i]
    if o.w == w and abs(o.u - gu) + abs(o.v - gv) <= 3 and (o.goes == w.caves) == (deep ~= nil) then
      t = o
      if i > 1 then table.remove(trips, i); table.insert(trips, 1, t) end
      break
    end
  end
  if t and t.none and abs(t.u0 - u) + abs(t.v0 - v) > AGAIN then -- (from somewhere else there may be one)
    if t.none == "far" then t.u0, t.v0, t.again = u, v, true else t = nil end
  end
  if not t then
    if known then return nil end
    -- (enough unpacked for a while; but not while the way to the walk's end is still asked for beside this one: it would be looked for from the start)
    local both = false
    for i = 1, #trips do if trips[i].w == w and trips[i].seen == GetTime() then both = true end end
    if w.n > 5000 and not both then W.forget(); trips = {}; w = world(cont) end
    t = { w = w, cont = cont, u = gu, v = gv, u0 = u, v0 = v, k = 1, pass = pass, from = here.zone, bad = above(w, here, target, pass, deep or z == w.caves),
      own = cont == cont2 and not here.cx and here.zone or nil }
    table.insert(trips, 1, t)
    trips[4] = nil
    t.goes = deep or w.place[target.zone or ""] or 0
  end
  doing = t
  if t.from ~= here.zone or t.pass ~= pass or z == w.caves and t.bad and t.bad[z] then
    -- Another zone, a cave, or the walk has to lead through others now: is one to be kept out of no more? Then the way is looked for again. (What has
    -- become one behind you changes nothing: at a border the way stays the same on both sides of it.)
    local bad = t.bad and above(w, here, target, pass, deep or z == w.caves)
    t.from, t.pass = here.zone, pass
    for i in pairs(t.bad or {}) do
      if not (bad and bad[i]) then t.bad, t.anew, t.job, t.none, t.again, t.u0, t.v0 = bad, true, nil, nil, true, u, v; break end
    end
  end
  t.z = z
  if t ~= last and z == w.caves then
    -- another goal, in a cave: its floors may lie over each other, and which one you are on the last way knows
    if last and last.w == w and last.c and last.at and abs(GetTime() - last.seen) < 2 then
      local by, far = at(last, u, v, last.k)
      if not far and w.Z[by] == z then t.at, t.carried = by, nil end
    end
    if t.c then t.u0, t.v0, t.again = u, v, true end
  end
  t.seen = GetTime()
  if (not t.none or t.none == "far") and (t.job or t.again or not (t.c or t.none)) then -- ("far": that holds until the search has come to you)
    t.again = nil
    if not (t.job and t.byFrame) then work(t) end -- (a frame that works on it already does no second slice for the arrow's question)
    t.byFrame = nil
    if t.job then worker:Show() end
  end
  asked.t, asked.target, asked.x, asked.y, asked.cx, asked.cy, asked.zone, asked.made, asked.down = t, target, here.x, here.y, here.cx, here.cy, here.zone, W.made, down
  asked.way = not t.none and t.c and follow(t, u, v) or nil
  asked.known = not t.none and (t.c and true or t.job and "looking") or nil
  return asked.way, asked.known
end
W.trips = function() return trips end
-- how many yards a spot (in yards on a continent's map) is from the nearest way of a cave; nil: none is near
function W.cave(cont, u, v)
  local w = world(cont)
  if not (w and w.caves) then return nil end
  -- (only where a cave's way is near at all: else away() gives how far the land's own ways are, and whoever logged in in a house there was taken to be in the cave)
  local l, near = points(w, u, v, EMPTY), false
  for i = 1, #l, 2 do near = near or w.Z[l[i]] == w.caves and l[i + 1] <= EMPTY end
  local best = near and away(w, u, v, w.caves)
  return best and best <= EMPTY and best or nil
end
W._ = { world = world, open = open, around = around, points = points, joined = joined, under = under, clear = clear, beside = beside, follow = follow, sees = sees }
ns.on("PLAYER_ENTERING_WORLD", function() W.forget(); trips = {} end)
