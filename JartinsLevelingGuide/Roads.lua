-- Roads.lua: the quickest way from where you are to anywhere, over the ways in TravelData.lua: walks measured over
-- the terrain, the flight paths you know, boats, zeppelins, the tram and Darnassus' portal.
--   Travel.lua asks R.plan for the arrow, and falls back on its own straight lines where this has no answer (a zone
--   the client can't place, or no data).
--   Assist.lua asks R.seconds to put the parts of a quest in the quickest order.
--   Hearth.lua sets a plan from your inn against the one from where you stand.
-- The arrow's search runs backwards, from the destination to every place there is, once for each destination. Where you
-- stand only decides which place to start with, so walking about costs next to nothing. The other one runs forwards, from
-- one spot to every place there is: "which of these twenty quests is the nearest?" is one search, not twenty (R.seconds).
-- Nobody is led through a zone above their level while there is another way (the owner, 2026-12-27: "don't take the player
-- through zones that they're not high enough to enter"). Every walk lies inside one zone, and zones meet at their passes, so
-- each piece of a way tells its zone. A yard in a zone above your level counts for many (RISK), and so does one past guards of
-- the other side; how long a way takes is added up beside that, in plain seconds. Where there is no other way it is the way all
-- the same, and the tracker says so (R.advice).
-- "Sometimes a dangerous run is necessary" (the owner, 2026-12-28, of the road from Westfall through Stranglethorn Vale to the ship in
-- Booty Bay, at about level 20 and for the Wailing Caverns). So there are two ways, the safe one and the quick one, which may lead
-- through any zone. The quick one is judged by "the number of expected deaths and how long a death adds to the run" (the owner, the
-- same day). TravelData.lua has how far each walk lies in reach of creatures who attack you, and their level; how many deaths that
-- comes to at your level is an estimate (deadly). It is taken if it still saves a few minutes with the time the deaths cost (SPARE),
-- and with two of them to be expected at most ("Deaths are also frustrating"; with more only where no such way saves enough and the
-- safe one has no fewer: quick); the safe way's own deaths count against it as well. The tracker says all this before you go, and its menu
-- has the safe way (R.takeSafe). Guards of the other side are never worth it.
local _, ns = ...
local R = {}
ns.Roads = R
local T = ns.Travel

local HUGE = math.huge
local IN_ZONE = 1.28    -- a walk inside a zone against the straight line (the middle of ForeverDB's measured walks)
local WALL = 3          -- a measured walk more than this much longer than the straight line goes round a mountain
local ROUND = 0.1       -- how much more the part of a walk counts that goes round something
local BOARD = 20        -- seconds to talk to the flight master, and to get going again after landing
local CLOSE = 30        -- yards: you're there
local ABOUT = 1.5       -- a measured walk up to this much longer than the straight line goes round nothing much
local STAY = 10         -- seconds another way must save before the arrow changes its mind; twice as many every time it has done so on the way to the same goal
local ABOVE = 2         -- a zone is above your level when it begins more than this over it: the guide's first quests there come then
local RISK = 25         -- what a yard counts in a zone above your level, and past guards of the other side
local NEAR = 3          -- ... in one that begins a level or two above yours: gone round, unless that is three times as far
local THERE = 3         -- ... in the zone you are in or go to, if that begins above your level: out by the near side, in by the near side
local DREAD = 36000     -- what a way that has to lead through one counts on top where ways are compared: ten hours, more than any way takes
local RUN = 7           -- yards a second, on foot
local DEADLY = 1250     -- yards in reach of creatures ten levels above you that come to one death: set by two roads the owner spoke of
local MOST = 2          -- the quick way has no more deaths than this to be expected, if there is one like that (quick)
local SPARE = 180       -- ... and saves so many seconds, the deaths counted; where ways are compared it counts so much on top
local KEPT = 60         -- ... and once you are on it, as long as it saves this (that one way: R.plan)
local TOLL = 140        -- the seconds a death takes on the safe way: the middle of the zones' (for the quick one each zone's own, n.death)
local IRK = { 120, 900 } -- looking for the quick way a death counts so many seconds more than it takes; the second time round, if that way has too many
local BAD = 1000        -- in the place of deaths: past guards, or through a zone above your level where there is no way round
local LOT = 8           -- seconds: ways this close to each other are looked at in one lot (queue)
local SAFE = 1000       -- a walk's mark is the number of its zone: this much more where nobody attacks you, minus it past guards
R.DREAD, R.SPARE = DREAD, SPARE -- (seconds % R.DREAD: the time alone)

-- A walk that is much longer than its straight line goes round something, and an arrow along the line points at a
-- cliff. So the part that goes round counts a little more than it is, and a way by places along the road wins.
local function road(yd, straight) return yd + math.max(0, yd - straight * IN_ZONE) * ROUND end

-- ---------- zones above your level ----------
local begins, ends = {}, {} -- zone -> its lowest and its highest level, the lower and the higher one where the two sides' differ (0: a city, or not known)
local function lowest(zone)
  if not begins[zone] then
    local z, l, h = ns.Nav and ns.Nav.ZONE_LEVELS[zone], HUGE, 0
    for _, r in pairs(type(z) == "table" and z or { z }) do
      local a, b = r:match("^(%d+)%-?(%d*)")
      a = tonumber(a)
      if a then l, h = math.min(l, a), math.max(h, tonumber(b) or a) end
    end
    begins[zone], ends[zone] = l < HUGE and l or 0, h
  end
  return begins[zone], ends[zone]
end
local function levelNow() return tonumber(UnitLevel and UnitLevel("player")) or 60 end
function R.tooHigh(zone, level) return zone ~= nil and lowest(zone) > (level or levelNow()) + ABOVE end
function R.lowest(zone) return lowest(zone) - ABOVE end -- (from this level on it isn't)
-- Are you above the highest level of a zone? (A city has none.)
function R.easy(zone, level)
  if zone == nil then return false end
  local _, h = lowest(zone)
  return h > 0 and (level or levelNow()) > h
end

-- ---------- the ways, for your side ----------
local net, netSide, netData, netOwn
local NIGHTHAVEN = { [62] = true, [63] = true } -- the druids' own flight masters: they fly every druid home, asked for no path
local TOWERS = { [84] = true, [85] = true, [86] = true, [87] = true }
local function side()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  return (f == "Alliance" and "A") or (f == "Horde" and "H") or nil
end
-- What a yard counts at your level, by the mark of the walk.
-- How many deaths to expect on a walk at that level, for somebody on foot, by the creatures on it ("31/62&44/10": along 620 yards some of
-- level 31, along 100 of level 44): none from those up to two levels above you, one for so many yards (DEADLY) at ten levels above, two
-- at twenty, where they see you from farther off and it takes them fewer blows.
local function deadly(level)
  return setmetatable({}, { __index = function(dead, foes)
    local sum = 0
    for lv, tens in foes:gmatch("(%d+)/(%d+)") do
      local over = math.min(tonumber(lv) - level, 25)
      if over > ABOVE then sum = sum + tonumber(tens) * 10 / DEADLY * (over < 10 and (over - ABOVE) / (10 - ABOVE) or over / 10) end
    end
    dead[foes] = sum
    return sum
  end })
end
-- (the faster you are, the less time you are in reach, and the fewer of them catch you)
local function swift(ws) return math.min(1, (RUN / ws) ^ 2) end
local function heed(n)
  local level = levelNow()
  if n.level == level then return n end
  local much, high = {}, {}
  for zone, z in pairs(n.no) do
    local over = lowest(zone) - level
    high[z] = over > 0
    much[z], much[-z], much[z + SAFE] = over > ABOVE and RISK or over > 0 and NEAR or 1, RISK, 1
  end
  n.level, n.high, n.much, n.trips, n.dead, n.wild = level, high, much, {}, deadly(level), {}
  return n
end
-- the number of a zone if it begins above your level, else 0
local function above(n, zone)
  local z = n.no[zone or ""]
  return z and n.high[z] and z or 0
end
-- The same for a trip from one zone to another: these two can't be helped.
local function trip(n, from, to)
  local a, b = above(n, from), above(n, to)
  if a + b == 0 then return n.much end
  local key = a * SAFE + b
  local much = n.trips[key]
  if not much then
    much = {}
    for mark, m in pairs(n.much) do much[mark] = m end
    for _, z in ipairs({ a, b }) do if z > 0 then much[z] = a == b and 1 or THERE end end
    n.trips[key] = much
  end
  return much
end
local function within(n, much, zone) return much[n.no[zone or ""] or 0] or 1 end
-- The deaths to expect for a yard somewhere in a zone above your level (0 in any other), for the stretch to the first place on the way,
-- which nobody measured: as on the zone's measured walks.
local function wild(n, zone)
  local z = n.no[zone or ""]
  if not z or not R.tooHigh(zone, n.level) then return 0 end
  if not n.wild[z] then
    local dead, yards = 0, 1
    for i = 1, n.count do
      local w = n.walk[i]
      for k = 1, #w, 4 do if w[k + 2] == z then yards = yards + w[k + 1]; dead = dead + n.dead[w[k + 3]] end end
    end
    n.wild[z] = dead / yards
  end
  return n.wild[z]
end
-- the deaths for a yard of that stretch at your speed, and what they count (on the safe way nothing, as the others there)
local function stretch(n, zone, ws, irk)
  local off = wild(n, zone) * swift(ws)
  return off, irk and off * ((n.death[n.no[zone or ""] or 0] or TOLL) + irk) or 0
end
-- The transporter in Booty Bay takes a Horde character to Gnomeregan who carries the Goblin Transponder, Scooty's thanks for "Gnomer-gooooone!".
local pad
local function transponder()
  if pad == nil then
    local ok, n = pcall(C_Item and C_Item.GetItemCount or GetItemCount or error, 9173)
    pad = ok and (tonumber(ns.plain(n)) or 0) > 0
  end
  return pad
end
ns.on("BAG_UPDATE_DELAYED", function()
  local had = pad
  pad = nil
  if had ~= nil and transponder() ~= had then T.version = T.version + 1 end
end)
local behind -- (below)
local function load()
  local D, sd = ns.TravelData, side()
  if type(D) ~= "table" or not sd then return nil end
  local druid = UnitClass ~= nil and select(2, UnitClass("player")) == "DRUID"
  local sky = sd == "A" and UnitRace ~= nil and ns.Nav.raceMatch({ match = "sky" }, { race = select(2, UnitRace("player")), raceName = (UnitRace("player")) })
  local own = (druid and "D" or "") .. (sky and "S" or "") .. (sd == "H" and transponder() and "T" or "") -- the ways that aren't everybody's
  if net and netSide == sd and netData == D and netOwn == own then return heed(net) end
  local n = { hubs = {}, walk = {}, inside = {}, no = {}, into = {}, out = {}, rides = {}, from = {}, byZone = {}, byCont = {}, part = {}, size = D.size, own = D.own or {} }
  local hubs = n.hubs
  n.bold, n.death = {}, {} -- for the quick way, by a walk's mark: what a yard counts there, and the seconds of a death
  for z, zone in ipairs(D.zones) do n.no[zone], n.bold[z], n.bold[-z], n.bold[z + SAFE] = z, 1, RISK, 1 end
  for z, secs in (sd == "A" and D.deathA or D.deathH or ""):gmatch("(%d+)=(%d+)") do n.death[tonumber(z)], n.death[-tonumber(z)] = tonumber(secs), tonumber(secs) end
  n.shut = {} -- places closed off from the rest of their zone: by its name { [place] = { far, near } } (TravelData.lua)
  for z, rows in ((sd == "A" and D.shutA or D.shutH) or ""):gmatch("#(%d+)#([^#]*)") do
    local l = {}
    for i, far, near in rows:gmatch("(%d+)=(%d+)/(%d+)") do l[tonumber(i)] = { tonumber(far), tonumber(near) } end
    n.shut[D.zones[tonumber(z)]] = l
  end
  for row in D.hubs:gmatch("([^;]+);") do
    local kind, s, cont, x, y, z, rest = row:match("^(%a)|(%a)|(%d+)|([%-%d.]+)|([%-%d.]+)|(%d+)|(.*)$")
    local i = #hubs + 1
    local name, node, id = (rest or ""):match("^([^|]*)|([^|]*)|(%d+)$")
    hubs[i] = { kind = kind, side = s, cont = tonumber(cont), cx = tonumber(x) / 100, cy = tonumber(y) / 100,
      zone = D.zones[tonumber(z)], name = name or rest, node = node, id = tonumber(id), i = i }
    if kind == "p" then hubs[i].zone2, hubs[i].name = D.zones[tonumber(rest)], nil end -- a pass: it lies in both zones
    n.walk[i], n.into[i], n.out[i] = {}, {}, {}
  end
  n.count = #hubs
  for _, list in ipairs({ D.walkB, sd == "A" and D.walkA or D.walkH }) do
    for z, rows in list:gmatch("#(%d+)#([^#]*)") do
      z = tonumber(z)
      for a, to in rows:gmatch("(%d+):([^;]*);") do
        a = tonumber(a)
        for b, yd, how, foes in to:gmatch("(%d+)=(%d+)([!+]?)@?([%d/&]*)") do
          b, yd = tonumber(b), tonumber(yd)
          local wa, wb, mark = n.walk[a], n.walk[b], how == "!" and -z or how == "+" and z + SAFE or z
          if hubs[a].cont == hubs[b].cont then
            local s, p, q = D.size[hubs[a].cont], hubs[a], hubs[b]
            local dx, dy = (p.cx - q.cx) * s[1], (p.cy - q.cy) * s[2]
            yd = road(yd, math.sqrt(dx * dx + dy * dy))
          end
          wa[#wa + 1], wb[#wb + 1] = b, a
          wa[#wa + 1], wb[#wb + 1] = yd, yd
          wa[#wa + 1], wb[#wb + 1] = mark, mark
          wa[#wa + 1], wb[#wb + 1] = foes, foes
        end
      end
    end
  end
  local function ours(i) return hubs[i].side == sd or hubs[i].side == "B" end
  for a, to in D.fly:gmatch("(%d+):([^;]*);") do
    a = tonumber(a)
    for b, secs in to:gmatch("(%d+)=(%d+)") do
      b = tonumber(b)
      if ours(a) and ours(b) then
        local l, o = n.into[b], n.out[a]
        l[#l + 1] = a; l[#l + 1] = tonumber(secs)
        o[#o + 1] = b; o[#o + 1] = tonumber(secs)
        if druid and NIGHTHAVEN[hubs[a].id] then
          n.rides[b] = n.rides[b] or {}
          table.insert(n.rides[b], { a = a, b = b, secs = BOARD + tonumber(secs), kind = "flight", from = hubs[a].name, to = hubs[b].name })
        end
      end
    end
  end
  for _, row in ipairs(D.rides) do
    local a, b, secs, kind, s, from, to = row:match("^(%d+)>(%d+)=(%d+)|(%a+)|(%a)|([^|]*)|(.*)$")
    a, b = tonumber(a), tonumber(b)
    if s == sd or s == "B" or own:find(s, 1, true) then
      n.rides[b] = n.rides[b] or {}
      table.insert(n.rides[b], { a = a, b = b, secs = tonumber(secs), kind = kind, from = from, to = to })
    end
  end
  for _, list in pairs(n.rides) do
    for _, r in ipairs(list) do n.from[r.a] = n.from[r.a] or {}; table.insert(n.from[r.a], r) end
  end
  -- the places you can start a walk from, by zone and by continent, and which of them hang together on foot (the
  -- top of Teldrassil and its harbor don't)
  for i, h in ipairs(hubs) do
    if #n.walk[i] > 0 then
      for _, zone in ipairs({ h.zone or "", h.zone2 }) do n.byZone[zone] = n.byZone[zone] or {}; table.insert(n.byZone[zone], i) end
      n.byCont[h.cont] = n.byCont[h.cont] or {}; table.insert(n.byCont[h.cont], i)
    end
  end
  for i = 1, n.count do
    if not n.part[i] then
      local todo = { i }
      n.part[i] = i
      while #todo > 0 do
        local w = n.walk[table.remove(todo)]
        for k = 1, #w, 4 do if not n.part[w[k]] then n.part[w[k]] = i; todo[#todo + 1] = w[k] end end
      end
    end
  end
  n.walls = {} -- the walled places, as behind() looks at them
  for _, d in ipairs(T.DOORS or {}) do
    local r = T.zoneRect(d.zone)
    local s = r and D.size[r.cont]
    if s then
      local function on(x, y) return { cont = r.cont, cx = r.l + x / 100 * (r.r - r.l), cy = r.t + y / 100 * (r.b - r.t) } end
      local w = on(d.x, d.y)
      w.zone = d.zone
      for k, c in ipairs(d) do w[k] = on(c[1], c[2]); w[k].yards = c[3] / 100 * (r.r - r.l) * s[1] end
      n.walls[#n.walls + 1] = w
    end
  end
  for _, h in ipairs(hubs) do h.wall = behind(n, h) end
  net, netSide, netData, netOwn = n, sd, D, own
  return heed(n)
end
R.load = load

-- ---------- places ----------
-- a spot on its continent: from the client's own zone rectangles (Travel.lua), or a zone that is its own continent
local function spot(n, p)
  if not p then return nil end
  if p.cx and n.size[p.cont] then
    local s = { zone = p.zone, cont = p.cont, cx = p.cx, cy = p.cy }
    s.wall = behind(n, s)
    return s
  end
  local own = n.own[p.zone or ""]
  if own and p.x then return { zone = p.zone, cont = own, cx = p.x / 100, cy = p.y / 100 } end
  return nil
end
local function line(n, a, b)
  if a.cont ~= b.cont then return nil end
  local s = n.size[a.cont]
  local dx, dy = (a.cx - b.cx) * s[1], (a.cy - b.cy) * s[2]
  return math.sqrt(dx * dx + dy * dy)
end
-- the walled place a spot lies in (Travel.lua, DOORS), or nil: { zone, cont, cx, cy = its gate, and the circles that are it }
function behind(n, p)
  for _, w in ipairs(n.walls) do
    if p.zone == w.zone and p.cont == w.cont then
      for _, c in ipairs(w) do if line(n, p, c) <= c.yards then return w end end
    end
  end
end
-- the line one would walk: into a walled place and out of it by the gate (Dalaran's dock is 90 yards from the shore of the lake, behind the wall)
local function foot(n, a, b)
  local w = a.wall ~= b.wall and (a.wall or b.wall)
  if not w or a.cont ~= b.cont then return line(n, a, b) end
  return line(n, a, w) + line(n, w, b)
end
-- Does the guide find ways from there? And the yards between two places as the crow flies, or nil. (Both hold for a zone that is
-- its own continent too; Travel.lua's measure needs a place on a continent's map.)
function R.known(p)
  local n = load()
  return n ~= nil and spot(n, p) ~= nil
end
function R.yards(a, b)
  local n = load()
  a, b = n and spot(n, a), n and spot(n, b)
  return a and b and line(n, a, b) or nil
end
-- a place on its continent: the map's number and the part of its width and height (Ways.lua)
function R.onMap(p)
  local n = load()
  local q = n and spot(n, p)
  if q then return q.cont, q.cx, q.cy end
end
-- What was worked out lately is kept: the newest few and the few before them. So what is asked for again and again stays,
-- however much else is asked in between.
local function store(most)
  local new, old, n = {}, {}, 0
  local function put(k, v)
    if new[k] == nil then
      if n >= most then new, old, n = {}, new, 0 end
      n = n + 1
    end
    new[k] = v
    return v
  end
  local function get(k)
    local v = new[k]
    if v == nil then
      v = old[k]
      if v ~= nil then put(k, v) end
    end
    return v
  end
  return get, put
end
local function spotKey(p) return p and string.format("%s:%d:%.9f:%.9f", p.zone or "?", p.cont, p.cx, p.cy) or "-" end
-- How far the places of a zone are from each other on foot, by the walks that lie in it: worked out when a spot there first asks.
local function apart(n, zone)
  local D = n.inside[zone]
  if D then return D end
  local own, z = n.byZone[zone], n.no[zone]
  D = {}
  for _, i in ipairs(own) do D[i] = { [i] = 0 } end
  for _, i in ipairs(own) do
    local w, to = n.walk[i], D[i]
    for k = 1, #w, 4 do
      if D[w[k]] and math.abs(w[k + 2]) % SAFE == z and w[k + 1] < (to[w[k]] or HUGE) then to[w[k]] = w[k + 1] end
    end
  end
  for _, m in ipairs(own) do
    for _, i in ipairs(own) do
      local to, first = D[i], D[i][m]
      if first and i ~= m then
        for j, yd in pairs(D[m]) do if first + yd < (to[j] or HUGE) then to[j] = first + yd end end
      end
    end
  end
  n.inside[zone] = D
  return D
end
-- The places a spot is joined to on foot, and how many yards away each is: those of its own zone, the passes out of it among
-- them. The straight line is the first guess, and what was measured from the places around the spot corrects it: from the
-- nearest one, and from those one gets to from there without going round much (the others are behind a mountain).
-- A place that is closed off from its zone (n.shut) is joined only to spots near it, and a spot right beside one to nothing else:
-- Ravenholdt is reached from Hillsbrad and not from the rest of the Alterac Mountains. What ForeverDB's net has as a pass from Mulgore into Shen'dralas is a
-- cliff: joined to nothing (0/0), or it looks like the shortest way there (up to 2.22.0 for the whole zone, up to 2.28.5 for Kog'thug the Brave).
local NONE = {}
local function joined(n, p)
  local out, far, own, shut = {}, {}, n.byZone[p.zone or ""], n.shut[p.zone or ""] or NONE
  local near, nd, corner
  for _, i in ipairs(own or {}) do
    local d, s = foot(n, p, n.hubs[i]), shut[i]
    if d and s and d > s[1] then d = nil end
    far[i] = d
    if d and (not nd or d < nd) then near, nd = i, d end
    if d and s and d <= s[2] and (not corner or d < far[corner]) then corner = i end
  end
  if corner then near, nd = corner, far[corner] end
  if not near then
    -- a zone with no place in the list: the nearest few of the continent, and a doubtful road there
    local l = {}
    for _, i in ipairs(n.byCont[p.cont] or {}) do l[#l + 1] = { i, line(n, p, n.hubs[i]) } end
    table.sort(l, function(a, b) return a[2] < b[2] end)
    for k = 1, math.min(5, #l) do out[l[k][1]] = l[k][2] * 2 end
    return out, l[1] and l[1][1], l[1] and l[1][2]
  end
  local D, by = apart(n, p.zone), {}
  for _, i in ipairs(own) do
    local yd = far[i] and D[near][i]
    if yd and (i == near or yd <= foot(n, n.hubs[near], n.hubs[i]) * ABOUT) then by[#by + 1] = i end
  end
  for _, i in ipairs(own) do
    if far[i] and n.part[i] == n.part[near] and (not corner or D[corner][i]) then
      local least, most = far[i] * IN_ZONE, HUGE
      for _, j in ipairs(by) do
        local yd = i ~= j and D[j][i]
        if yd then least, most = math.max(least, yd - far[j] * IN_ZONE), math.min(most, yd + far[j] * IN_ZONE) end
      end
      out[i] = math.min(least, most)
    end
  end
  return out, near, nd
end
local linksOf, linksAre = store(60)
local linksFor -- (the network they were read from: it is another for the other side)
local function links(n, p)
  if linksFor ~= n then linksFor, linksOf, linksAre = n, store(60) end
  local k = spotKey(p)
  local l = linksOf(k)
  if not l then
    local out, near, nd = joined(n, p)
    l = linksAre(k, { out, near, nd })
  end
  return l[1], l[2], l[3]
end
-- is a spot shut in with a place that is closed off from the rest of its zone (its nearest one), and another spot there not?
local function shutIn(n, p, pn, q, qn)
  local l = pn and n.shut[p.zone or ""]
  local s = l and l[pn]
  if not s or pn == qn or line(n, p, n.hubs[pn]) > s[2] then return false end
  return (line(n, q, n.hubs[pn]) or HUGE) > s[1] and not (qn and apart(n, p.zone)[pn][qn])
end
-- is a spot in such a corner, shut off from the rest of its zone?
function R.corner(p)
  local n = R.load()
  local l = n and p and n.shut[p.zone or ""]
  if not l then return false end
  if not (p.cx and p.cont) then
    local cont, cx, cy = R.onMap(p)
    if not cont then return false end
    p = { zone = p.zone, cont = cont, cx = cx, cy = cy }
  end
  for i, s in pairs(l) do
    if s[2] > 0 and (line(n, p, n.hubs[i]) or HUGE) <= s[2] then return true end
  end
  return false
end
-- straight from one spot to another on foot, in yards; nil where that can't be told, a mountain is in the way, or a border
-- (that is crossed at a pass)
local function direct(n, p, q, pn, qn)
  local d = foot(n, p, q)
  if not d or pn and qn and n.part[pn] ~= n.part[qn] then return nil end
  if p.zone == q.zone then return not (shutIn(n, p, pn, q, qn) or shutIn(n, q, qn, p, pn)) and d * IN_ZONE or nil end
  return d < 250 and d * 1.5 or nil
end

-- ---------- the search, back from a destination ----------
-- What is still to be looked at, the cheapest first, in lots as wide as is said: to put every place in its own order costs more than
-- to look at a few of them twice. A search looks again at a place it has found a better way to, so its answer is exact all the same.
-- (One of its own for each search: one in the background pauses while the arrow's runs.)
local function queue(wide)
  local lots, nums, count, lot = {}, {}, 0, nil -- lots[b] = { n = , cost, place, cost, place... }; nums: the numbers of the lots, a heap
  local floor = math.floor
  local function push(c, u)
    local b = floor(c / wide)
    local l = lots[b]
    if not l then
      l = { n = 0 }
      lots[b] = l
      count = count + 1
      local i = count
      while i > 1 do
        local p = floor(i / 2)
        if nums[p] <= b then break end
        nums[i] = nums[p]
        i = p
      end
      nums[i] = b
    end
    local k = l.n
    l[k + 1], l[k + 2], l.n = c, u, k + 2
  end
  local function pop()
    if not lot or lot.n == 0 then
      -- the next lot: nothing comes into one that is behind (a way only gets longer)
      if lot then
        lots[nums[1]] = nil
        local last = nums[count]
        nums[count] = nil
        count = count - 1
        local i = 1
        while count > 0 do
          local c = i * 2
          if c < count and nums[c + 1] < nums[c] then c = c + 1 end
          if c > count or nums[c] >= last then nums[i] = last; break end
          nums[i] = nums[c]
          i = c
        end
      end
      lot = count > 0 and lots[nums[1]] or nil
      if not lot then return nil end
    end
    local k = lot.n
    lot.n = k - 2
    return lot[k - 1], lot[k]
  end
  return push, pop
end
-- cost[i]: what the way from place i to the destination counts, on the ground; i + count: the same in the air above it.
-- secs[i]: how many seconds that way takes. risk[i]: the deaths to expect on it, with BAD on top where it has to lead through danger.
-- way[i] is how the next bit goes (a walk's mark, "board", "fly", "land", "end", or the ride's own table), nxt[i] where to.
-- from: the zone you start in, which only matters if it is above your level. bold: the quick way (1 or 2: IRK), which counts the deaths;
-- else the safe one, which goes round every zone above your level that it can go round, whatever the deaths on it are.
-- pause: called now and then by a search in the background, whose answer isn't kept (it would push the arrow's out).
-- paths: the flight paths it goes by, instead of those you have (Flights.lua); that isn't kept either.
local fieldOf, fieldIs = store(12)
local function keyOf(n, p, zone, ws, other, bold) return table.concat({ netSide, netOwn, n.level, zone or "?", spotKey(p), ws, T.version or 0, bold and "bold" .. bold or above(n, other) }, "|") end
local function field(n, dest, ws, from, pause, bold, paths)
  local at = spot(n, dest)
  local key = keyOf(n, at, dest.zone, ws, from, bold)
  local f = nil
  if not paths then f = fieldOf(key) end
  if f ~= nil then return f or nil end
  local keep = not (pause or paths)
  if keep then fieldIs(key, false) end
  local known, N = paths or ns.char and ns.char.taxiKnown or {}, n.count
  local push, pop = queue(LOT)
  local much, dead, death, fast, irk = bold and n.bold or trip(n, from, dest.zone), n.dead, n.death, swift(ws), IRK[bold]
  local cost, secs, nxt, way, risk = {}, {}, {}, {}, {}
  local function relax(u, c, s, v, how, r)
    if c < (cost[u] or HUGE) then cost[u], secs[u], nxt[u], way[u], risk[u] = c, s, v, how, r; push(c, u) end
  end
  f = { cost = cost, secs = secs, nxt = nxt, way = way, risk = risk, much = much, at = at, irk = irk }
  if at then
    local to, near = links(n, at)
    local m = within(n, much, at.zone)
    f.near = near
    for i, yd in pairs(to) do relax(i, yd / ws * m, yd / ws, 0, "end", 0) end
  else
    -- only its zone is known: any place there will do
    for _, i in ipairs(n.byZone[dest.zone or ""] or {}) do relax(i, 0, 0, 0, "end", 0) end
  end
  if not next(cost) then return nil end
  local looks = 0
  while true do
    local c, v = pop()
    if not c then break end
    looks = looks + 1
    if pause and looks % 24 == 0 then pause() end
    if c <= cost[v] then
      local s, r = secs[v], risk[v]
      if v <= N then
        local w = n.walk[v]
        for k = 1, #w, 4 do
          local u, t, mark = w[k], w[k + 1] / ws, w[k + 2]
          local m = much[mark]
          local all, x = c + t * m, m == RISK and BAD or 0
          if irk then
            local d = dead[w[k + 3]] * fast
            if d > 0 then all, x = all + d * ((death[mark] or 0) + irk), x + d end
          end
          if all < (cost[u] or HUGE) then relax(u, all, s + t, v, mark, r + (irk and x or x + dead[w[k + 3]] * fast)) end
        end
        for _, e in ipairs(n.rides[v] or {}) do relax(e.a, c + e.secs, s + e.secs, v, e, r) end
        if n.hubs[v].id and known[n.hubs[v].id] and #n.into[v] > 0 then relax(v + N, c, s, v, "land", r) end
      else
        local l = n.into[v - N]
        for k = 1, #l, 2 do
          if known[n.hubs[l[k]].id] then relax(l[k] + N, c + l[k + 1], s + l[k + 1], v, "fly", r) end
        end
        relax(v - N, c + BOARD, s + BOARD, v, "board", r)
      end
    end
  end
  if keep then fieldIs(key, f) end
  return f
end
-- The same forwards: cost[i] is what the way from a spot (p) to place i counts and secs[i] how long it takes, on the ground;
-- i + count in the air. to: the zone you go to, which only matters if it is above your level.
local reachOf, reachIs = store(12)
local function reach(n, p, ws, to, bold, pause, paths)
  local key = not paths and keyOf(n, p, p.zone, ws, to, bold)
  local f = key and reachOf(key)
  if f then return f end
  local known, N, looks = paths or ns.char and ns.char.taxiKnown or {}, n.count, 0
  local push, pop = queue(LOT)
  local cost, secs, risk, hubs, much = {}, {}, {}, n.hubs, bold and n.bold or trip(n, p.zone, to)
  local dead, death, fast, irk = n.dead, n.death, swift(ws), IRK[bold]
  local function relax(u, c, s, r)
    if c < (cost[u] or HUGE) then cost[u], secs[u], risk[u] = c, s, r; push(c, u) end
  end
  local ways, near = links(n, p)
  local first, off, price = within(n, much, p.zone), stretch(n, p.zone, ws, irk)
  for i, yd in pairs(ways) do relax(i, yd / ws * first + yd * price, yd / ws, yd * off) end
  while true do
    local c, v = pop()
    if not c then break end
    looks = looks + 1
    if pause and looks % 24 == 0 then pause() end
    if c <= cost[v] then
      local s, r = secs[v], risk[v]
      if v <= N then
        local w = n.walk[v]
        for k = 1, #w, 4 do
          local u, t, mark = w[k], w[k + 1] / ws, w[k + 2]
          local m = much[mark]
          local all, x = c + t * m, m == RISK and BAD or 0
          if irk then
            local d = dead[w[k + 3]] * fast
            if d > 0 then all, x = all + d * ((death[mark] or 0) + irk), x + d end
          end
          if all < (cost[u] or HUGE) then relax(u, all, s + t, r + (irk and x or x + dead[w[k + 3]] * fast)) end
        end
        for _, e in ipairs(n.from[v] or {}) do relax(e.b, c + e.secs, s + e.secs, r) end
        if #n.out[v] > 0 and hubs[v].id and known[hubs[v].id] then relax(v + N, c + BOARD, s + BOARD, r) end
      else
        local l = n.out[v - N]
        for k = 1, #l, 2 do if known[hubs[l[k]].id] then relax(l[k] + N, c + l[k + 1], s + l[k + 1], r) end end
        relax(v - N, c, s, r)
      end
    end
  end
  f = { cost = cost, secs = secs, risk = risk, much = much, near = near }
  if key then reachIs(key, f) end
  return f
end

-- ---------- which zones are open to you ----------
-- From which level on can one get to a place, starting from any of these zones, without walking through a zone above that level on
-- the way? Kept for each zone (of) and each place (need); by: the zone that stands in the way.
local opensOf, opensFor = {}, nil
local function opens(n, from)
  local now = table.concat({ netSide, netOwn, T.version or 0 }, "|")
  if opensFor ~= now then opensOf, opensFor = {}, now end
  local key = table.concat(from, "|")
  local o = opensOf[key]
  if not o then
    local known, start, need, by, walked = ns.char and ns.char.taxiKnown or {}, {}, {}, {}, {} -- walked: by a mark, from which level on
    local push, pop = queue(1)
    local function relax(i, level, zone)
      if level < (need[i] or HUGE) then need[i], by[i] = level, zone; push(level, i) end
    end
    for _, zone in ipairs(from) do
      start[n.no[zone] or 0] = true
      for _, i in ipairs(n.byZone[zone] or {}) do relax(i, 0) end
    end
    while true do
      local level, v = pop()
      if not level then break end
      if level <= need[v] then
        local w = n.walk[v]
        for k = 1, #w, 4 do
          local u, mark = w[k], w[k + 2]
          local l = walked[mark]
          if not l then
            local z = math.abs(mark) % SAFE
            l = (start[z] or mark > SAFE) and 0 or lowest(netData.zones[z]) - ABOVE
            walked[mark] = l
          end
          if l > level then
            if l < (need[u] or HUGE) then relax(u, l, netData.zones[math.abs(mark) % SAFE]) end
          elseif level < (need[u] or HUGE) then relax(u, level, by[v]) end
        end
        for _, e in ipairs(n.from[v] or {}) do relax(e.b, level, by[v]) end
        if n.hubs[v].id and known[n.hubs[v].id] then
          local l = n.out[v]
          for k = 1, #l, 2 do if known[n.hubs[l[k]].id] then relax(l[k], level, by[v]) end end
        end
      end
    end
    o = { need = need, of = {}, by = {} }
    for i, level in pairs(need) do
      for _, zone in ipairs({ n.hubs[i].zone or "", n.hubs[i].zone2 }) do
        if level < (o.of[zone] or HUGE) then o.of[zone], o.by[zone] = level, by[i] end
      end
    end
    opensOf[key] = o
  end
  return o
end
-- The level a zone opens at, and the zone in the way. The two at the ends don't count: what you do there is the quest's matter. 0: at
-- any level, or no way there is known, so for all the guide can tell.
function R.opens(from, to)
  local n = load()
  local o = n and opens(n, from)
  return o and o.of[to or ""] or 0, o and o.by[to or ""]
end
-- Does a spot lie deeper inside its zone than so many yards: on foot from the nearest pass, dock or flight master there that one can
-- get to at that level?
function R.deep(from, p, level, yards)
  local n = load()
  local at = n and spot(n, p)
  if not at then return false end
  local need, near = opens(n, from).need, false
  for _, i in ipairs(n.byZone[at.zone or ""] or {}) do
    -- (no way is shorter than the straight line, so most spots are told at once)
    if (need[i] or HUGE) <= level and (foot(n, at, n.hubs[i]) or HUGE) * IN_ZONE <= yards then near = true; break end
  end
  if not near then return true end
  local best
  for i, yd in pairs((joined(n, at))) do
    if (need[i] or HUGE) <= level and yd < (best or HUGE) then best = yd end
  end
  return best ~= nil and best > yards
end
-- does the guide know places in that zone?
function R.has(zone)
  local n = load()
  return n ~= nil and n.byZone[zone or ""] ~= nil
end

-- the best start from a spot: seconds in all, the place to make for first (nil: straight there), yards to it, the deaths to expect on the
-- way (or BAD), and what it counts. keep: the place the way has begun with so far, stay: the seconds another one must save against it
local function start(n, f, here, ws, keep, stay)
  local to, near = links(n, here)
  local m, off, price = within(n, f.much, here.zone), stretch(n, here.zone, ws, f.irk)
  local best, secs, first, yd, risk = HUGE, nil, nil, nil, 0
  if f.at then
    local d = direct(n, here, f.at, near, f.near)
    if d then best, secs, yd, risk = d / ws * math.max(m, within(n, f.much, f.at.zone)) + d * price, d / ws, d, d * off end
  end
  local lead = keep == 0 and stay or 0
  for i, y in pairs(to) do
    local c = f.cost[i] and y / ws * m + y * price + f.cost[i]
    if c then
      local more = i == keep and stay or 0
      if c - more < best - lead or (c - more == best - lead and first and i < first) then best, secs, first, yd, lead, risk = c, y / ws + f.secs[i], i, y, more, f.risk[i] + y * off end
    end
  end
  return secs, first, yd, risk, best
end
-- To the hundredth of a second, so that two ways as long as each other are: added up in another order they differ far behind
-- the point, and what goes by them would change places from one look to the next.
local function exactly(secs) return secs < HUGE and math.floor(secs * 100 + 0.5) / 100 or nil end
-- ---------- the safe way or the quick one ----------
-- the zones you take the safe way to: your choice in the tracker's menu, until you are there
local function shy(zone, over)
  local list, key = ns.char and ns.char.ui and ns.char.ui.safeTo, ns.Zones.key(zone or "")
  if list and list[key] and over then list[key] = nil end
  return list and list[key] or false
end
-- Is there a quick way to ask for at all? secs, risk: the safe one's (with no safe one it is the way there is that is taken).
local function daring(secs, risk, spare)
  return secs >= spare and risk < BAD and not (ns.db and ns.db.settings.dangerousRoads == false)
end
-- The quick way if it is worth it, or nil. ask(bold): its seconds, the deaths to expect, what it counts, and whatever else goes with it.
-- secs, risk: the safe one's. The answer: its seconds with those the deaths on it take, then what ask gave. One with
-- no more deaths than MOST comes first, whichever search finds it. (Who stands in the middle of a zone above their level, or goes into one,
-- may have to expect more either way: only where no such way saves enough, and then the one with the fewest, no more than on the safe one; the quicker of two with as many.)
local function quick(ask, secs, risk, spare)
  secs = secs + risk * TOLL
  local more -- (a way with more than MOST, for want of a better one: more[3] is its deaths)
  for bold = 1, #IRK do
    local a = { ask(bold) }
    local all = a[1] and a[3] - a[2] * IRK[bold]
    if not all or all + spare > secs then break end
    if a[2] <= MOST then return all, unpack(a, 1, 7) end
    if a[2] <= risk and (not more or a[2] < more[3]) then more = { all, unpack(a, 1, 7) } end
  end
  if more then return unpack(more, 1, 8) end
end
-- from a spot to another, the one way or the other: its seconds, the deaths to expect on it (or BAD), and what it counts. f: the
-- search from there (reach)
local function arrive(n, f, p, at, zone, ws, bold)
  local best, secs, risk = HUGE, nil, 0
  local function look(c, t, r) if c < best then best, secs, risk = c, t, r end end
  if not at then -- only its zone is known: any place there will do
    for _, i in ipairs(n.byZone[zone or ""] or {}) do if f.cost[i] then look(f.cost[i], f.secs[i], f.risk[i]) end end
    return secs, risk, best
  end
  local ends, near = links(n, at)
  if not next(ends) then return nil end
  local m = within(n, f.much, zone)
  local d = direct(n, p, at, f.near, near)
  if d then
    local off, price = stretch(n, p.zone, ws, IRK[bold])
    look(d / ws * math.max(m, within(n, f.much, p.zone)) + d * price, d / ws, d * off)
  end
  for i, yd in pairs(ends) do if f.cost[i] then look(f.cost[i] + yd / ws * m, f.secs[i] + yd / ws, f.risk[i]) end end
  return secs, risk, best
end
local function across(n, p, at, zone, ws, bold) return arrive(n, reach(n, p, ws, zone, bold), p, at, zone, ws, bold) end
-- What the way from one spot to another counts, in seconds, or nil; and the time alone. They differ where there is danger on it. One
-- that has to lead through a zone above your level, or past guards, counts DREAD on top, so whatever is chosen by it, another quest or a
-- cast, comes first. The quick way counts the time the deaths on it take, and what it has to save (SPARE). safely: the safe way's alone, for
-- what the guide puts in order at every answer (the quick one is a search of its own).
function R.seconds(from, to, safely)
  local n = load()
  local p = n and spot(n, from)
  if not p then return nil end
  local ws, zone, at = T.walkSpeed(), to and to.zone, spot(n, to)
  local secs, risk = across(n, p, at, zone, ws)
  if not secs then return nil end
  if not safely and daring(secs, risk, SPARE) and not shy(zone) then
    local all, alone = quick(function(bold) return across(n, p, at, zone, ws, bold) end, secs, risk, SPARE)
    if all then return exactly(all + SPARE), exactly(alone) end
  end
  return exactly(secs + (risk >= BAD and DREAD or 0)), exactly(secs)
end
-- What R.seconds says, from several spots to one, for work in the background: a list, with false where there is no way. plain: the time
-- alone. safely: as above.
function R.times(froms, to, pause, plain, safely)
  local n, out, fields = load(), {}, {}
  local ws = T.walkSpeed()
  local function from(p, bold) -- (the search is the same for every zone that isn't above your level)
    local z = bold and -bold or above(n, p.zone)
    if fields[z] == nil then fields[z] = field(n, to, ws, p.zone, pause, bold) or false end
    if not fields[z] then return nil end
    local secs, _, _, risk, cost = start(n, fields[z], p, ws)
    return secs, risk, cost
  end
  for i, from_ in ipairs(froms) do
    local p = n and spot(n, from_)
    local secs, risk
    if p then secs, risk = from(p) end
    out[i] = secs and secs + (risk >= BAD and not plain and DREAD or 0) or false
    if secs and not safely and daring(secs, risk, SPARE) and not shy(to.zone) then
      local all, alone = quick(function(bold) return from(p, bold) end, secs, risk, SPARE)
      if all then out[i] = plain and alone or all + SPARE end
    end
  end
  return out
end

-- For work in the background, with other flight paths than you have (paths; Flights.lua): a function that says how many seconds the safe way
-- takes from a spot to wherever it is asked about, the deaths on it counted. nil: no way, or only one through danger. R.to: to a spot, from
-- wherever it is asked about.
local function sound(secs, risk) return secs and risk < BAD and secs + risk * TOLL or nil end
function R.from(from, paths, pause)
  local n, ws = load(), T.walkSpeed()
  local p = n and spot(n, from)
  if not p then return function() end end
  local fs = {}
  return function(to)
    local at = spot(n, to)
    if not at then return nil end
    local z = above(n, to.zone) -- (the search is the same for every zone that isn't above your level)
    fs[z] = fs[z] or reach(n, p, ws, to.zone, nil, pause or function() end, paths)
    return sound(arrive(n, fs[z], p, at, to.zone, ws))
  end
end
function R.to(to, paths, pause)
  local n, ws = load(), T.walkSpeed()
  if not (n and spot(n, to)) then return function() end end
  local fs = {}
  return function(from)
    local p = spot(n, from)
    if not p then return nil end
    local z = above(n, p.zone)
    if fs[z] == nil then fs[z] = field(n, to, ws, p.zone, pause or function() end, nil, paths) or false end
    if not fs[z] then return nil end
    local secs, _, _, risk = start(n, fs[z], p, ws)
    return sound(secs, risk)
  end
end
-- one of the places by the number of its flight path
function R.hub(id)
  local n = id and load()
  if n and not n.byPath then
    n.byPath = {}
    for _, h in ipairs(n.hubs) do if h.node and h.id then n.byPath[h.id] = h end end
  end
  return n and n.byPath[id] or nil
end
-- The flight masters of your side whose path is there for everybody: places with id, name, zone, cont, cx, cy. Not the druids' own, and
-- not the towers of the Eastern Plaguelands (their flights are for whoever holds them).
function R.masters()
  local n, out = load(), {}
  for _, h in ipairs(n and n.hubs or {}) do
    if h.node and h.id and (h.side == netSide or h.side == "B") and not NIGHTHAVEN[h.id] and not TOWERS[h.id] then out[#out + 1] = h end
  end
  return out
end

-- ---------- the plan for the arrow ----------
-- the legs from a place to the destination: { kind = "walk" | "fly" | a ride's kind, from, to = places (0: the
-- destination), secs, ride, mark = a walk's }
local function legsFrom(n, f, i, legs)
  local guard = 0
  while i ~= 0 and guard < 80 do
    guard = guard + 1
    local how, to = f.way[i], f.nxt[i]
    if how == "board" then
      local a = to
      while f.way[a] == "fly" do a = f.nxt[a] end
      to = a - n.count
      legs[#legs + 1] = { kind = "fly", from = i, to = to, secs = f.secs[i] - f.secs[to] }
    elseif type(how) == "table" then
      legs[#legs + 1] = { kind = how.kind, from = i, to = to, secs = how.secs, ride = how }
    else
      legs[#legs + 1] = { kind = "walk", from = i, to = to, secs = f.secs[i] - (to ~= 0 and f.secs[to] or 0), mark = type(how) == "number" and how or nil }
    end
    i = to
  end
  return legs
end
local TAKE = { boat = "Wait for", zeppelin = "Wait for", skycutter = "Wait for", tram = "Take", portal = "Take", transporter = "Take", flight = "Take" }
local function toward(n, leg) return leg.ride and leg.ride.to or n.hubs[leg.to].name end
local function zoneOf(mark) return mark and netData.zones[math.abs(mark) % SAFE] end
-- a pass by the zone it leads to from here, a place ForeverDB lists only by its spot: "Wetlands (49, 42)"
local function called(h, zone)
  if h.zone2 then
    if zone ~= h.zone and zone ~= h.zone2 then return "the border between " .. h.zone .. " and " .. h.zone2 end
    return "the border to " .. (zone == h.zone and h.zone2 or h.zone)
  end
  local zone, spot_ = h.name:match("^(.-) %((%d+, %d+)%)$")
  return zone and (spot_ .. " in " .. zone) or h.name
end
-- The arrow's last way: to = the goal, first = the place it began with (0: straight there), how = nil for the safe way, 1 or 2 for a quick one,
-- on = the places on it, stay = the seconds another way must save, at = where you were and when, by = the place on the way it pointed at.
-- Up to 2.22.0 the arrow could swing to and fro without end, in three ways. Near a pass it pointed on to what comes next, a few steps on back to
-- the pass: now a place counts as passed once you are PASSED yards from it, and stays it while you go on (past[place] = how near you have come to
-- what comes next). It is one to go to again only when you are more than LOST yards from it and have turned back by BACK yards. Where the road
-- goes in and out of a zone it pointed at the goal in the one and back to the pass in the other: now a place it has led to twice (led) counts as
-- passed. And of two ways about as long as each other each can look the better one from where the other leads, round a mountain: now every change
-- of mind doubles stay. All of it is forgotten when you go somewhere else or were put somewhere else (a graveyard, a portal: faster than JUMP
-- yards a second), and when nobody has asked for the way there for MINDED seconds. The last few goals each have their own (the newest first): the search for
-- a flight master, the trainer's and a tooltip ask for the way to others in between.
local PASSED, LOST, BACK, JUMP, MINDED, GOALS = 60, 600, 200, 25, 300, 6
local last, lasts = {}, {}
-- plan.risk: what its danger counts where ways are compared (as in R.seconds). plan.saves: it is the quick way, and saves so many seconds
-- against the safe one, the deaths on both counted. plan.spares: it is the safe way by your choice, and the quick one would save so many.
-- plan.deaths: how many to expect, on the quick way and where there is no way round (plan.expect: on any). plan.to: the zone that choice is
-- for (R.takeSafe). plan.rest: the seconds from the arrow's target on. plan.flight: the flight it leads to, { from, id, secs, rest = the seconds after it }.
-- plan.walk: where the arrow's target is only a place on the way, the end of the whole walk { to, rest, text }, for Ways.lua, which knows the way
-- there. plan.pass: the zones above your level the walk leads through all the same.
function R.plan(here, dest, aside) -- (aside: from somewhere you aren't yet)
  local n = load()
  local p = n and spot(n, here)
  if not p then return nil end
  local ws = T.walkSpeed()
  local f = field(n, dest, ws, p.zone)
  if not f then return nil end
  local going = not aside and spotKey(f.at) .. (dest.zone or "") or nil
  if going then
    local now = GetTime()
    last = nil
    for i = 1, #lasts do if lasts[i].to == going then last = table.remove(lasts, i); break end end
    if not last or now < last.at.t or now - last.at.t > MINDED or (line(n, last.at, p) or HUGE) > PASSED + JUMP * math.max(1, now - last.at.t) then last = { to = going, stay = STAY, on = {}, past = {}, led = {} } end
    last.at = { cont = p.cont, cx = p.cx, cy = p.cy, t = now }
    table.insert(lasts, 1, last)
    lasts[GOALS + 1] = nil
  end
  local function kept(how) if going and last.how == how then return last.first, last.stay end end
  local eta, first, yd, risk = start(n, f, p, ws, kept())
  if not eta then return nil end
  local saves, spares, count, how
  local own = shy(dest.zone)
  local was = going and last.how -- (the quick way you are on)
  if daring(eta, risk, was and KEPT or SPARE) then
    local function ask(bold)
      local g = field(n, dest, ws, p.zone, nil, bold)
      if not g then return nil end
      local secs, a, y, r, c = start(n, g, p, ws, kept(bold))
      return secs, r, c, a, y, g, bold
    end
    -- Only the way you are on may save as little as KEPT. Up to 2.28.1 that went for every quick one as soon as you were on any, so one that had been
    -- refused a moment before could take its place at the second look. It holds while it has no more than MOST deaths; with more, until one with
    -- no more than MOST saves as much above SPARE as KEPT lies below it (else that one would take over a few steps on).
    local mine = was and { ask(was) }
    local count1 = mine and mine[1] and mine[3] - mine[2] * IRK[was]
    if not count1 or count1 + KEPT > eta + risk * TOLL or mine[2] > MOST and mine[2] > risk then mine = nil end
    local all, eta2, deaths, _, first2, yd2, q, b
    if not (mine and mine[2] <= MOST) then all, eta2, deaths, _, first2, yd2, q, b = quick(ask, eta, risk, mine and 2 * SPARE - KEPT or SPARE) end
    if mine and not (all and deaths <= MOST) then all, eta2, deaths, _, first2, yd2, q, b = count1, unpack(mine, 1, 7) end
    local less = all and eta + risk * TOLL - all
    if all and own then spares = less
    elseif all then saves, count, how, f, eta, first, yd, risk = less, all - eta2 + SPARE, b, q, eta2, first2, yd2, deaths end
  end
  if own and not spares and not aside and p.zone == dest.zone then shy(dest.zone, true) end -- (you are there)
  local before = going and last.first
  if before and (first or 0) ~= before and first and not last.on[first] then last.stay = last.stay * 2 end
  if going then last.first, last.how, last.on = first or 0, how, {} end
  local far = dest.zone ~= p.zone and ("On foot to " .. (dest.zone or "?")) or nil
  if going and not first then last.by = nil end
  if not first then return { kind = "walk", target = dest, eta = eta, text = far, spares = spares, to = dest.zone, rest = 0, legs = { { kind = "walk", to = 0, secs = eta } } } end
  local legs = legsFrom(n, f, first, { { kind = "walk", to = first, secs = yd / ws } })
  for _, l in ipairs(going and legs or {}) do last.on[l.to] = true end
  -- walks in a row are one walk: to the first ride or flight, or to the destination
  local k = 1
  while legs[k] and legs[k].kind == "walk" do k = k + 1 end
  local act = legs[k]
  local goal = act and n.hubs[act.from] or f.at
  local plan = { eta = eta, legs = legs, kind = "walk", risk = saves and count or risk >= BAD and DREAD or nil,
    saves = saves, spares = spares, deaths = risk % BAD, expect = risk % BAD, to = dest.zone }
  if not (saves or risk >= BAD or plan.deaths >= 0.3 and R.tooHigh(p.zone, n.level)) then plan.deaths = nil end
  -- A goal in another zone is gone to by the places on the way, which is how the arrow gets round a mountain.
  local by
  if not (goal and goal.zone == p.zone) then
    for j = 1, k - 1 do
      local h = n.hubs[legs[j].to]
      if h and goal and (h == goal or (line(n, h, goal) or HUGE) < 60) then break end
      local d = h and line(n, p, h) or 0
      local past = d <= PASSED
      if going and h then
        local nx = n.hubs[legs[j + 1] and legs[j + 1].to or 0] or goal
        local on, was = nx and line(n, p, nx) or 0, last.past[h]
        if was and d > LOST and on > was + BACK then past, last.past[h], last.led[h] = false, nil, nil
        elseif past or was or last.by ~= h and (last.led[h] or 0) > 1 then past, last.past[h] = true, math.min(was or on, on) end
      end
      if not past then by, plan.rest = h, f.secs[legs[j].to]; break end
    end
  end
  plan.rest = plan.rest or act and f.secs[act.from] or 0
  if going then
    if by and by ~= last.by then last.led[by] = (last.led[by] or 0) + 1 end
    last.by = by
  end
  local function target(h)
    local zone, x, y = h.zone2 == p.zone and h.zone2 or h.zone or p.zone, nil, nil
    -- (in its zone's coordinates too: the Skyborne's isle lies on no continent, and walls are told by them)
    local rc = T.zoneRect(zone)
    if n.own[zone] == h.cont then x, y = h.cx * 100, h.cy * 100
    elseif rc and rc.cont == h.cont then x, y = (h.cx - rc.l) / (rc.r - rc.l) * 100, (h.cy - rc.t) / (rc.b - rc.t) * 100 end
    return { zone = zone, x = x, y = y, cont = h.cont, cx = h.cx, cy = h.cy, name = h.node or h.name or called(h, p.zone) }
  end
  -- what it leads through: a zone above your level (not the one you are in or go to), guards of the other side
  for _, l in ipairs((saves or risk >= BAD) and legs or {}) do
    if l.mark and l.mark < 0 then plan.guards = true
    elseif l.mark and l.mark < SAFE then
      local zone = zoneOf(l.mark)
      if zone ~= p.zone and zone ~= dest.zone and R.tooHigh(zone, n.level) then plan.through = plan.through or zone end
    end
  end
  for j = 1, k - 1 do
    local zone = zoneOf(legs[j].mark)
    if zone and R.tooHigh(zone, n.level) and not (plan.pass or ""):find(zone, 1, true) then plan.pass = (plan.pass or "") .. zone .. ";" end
  end
  -- in words: a place by its name, a pass by the zone the way leads into next, unless that is where you go
  local via
  if by and not by.zone2 then via = called(by, p.zone)
  elseif by then
    for j = 1, k - 1 do
      local zone = zoneOf(legs[j].mark)
      if zone and zone ~= p.zone then via = zone ~= (goal and goal.zone or dest.zone) and zone or nil; break end
    end
  end
  plan.target = by and target(by) or (act and target(goal)) or dest
  if act then
    local d = line(n, p, goal)
    local there = d and d < CLOSE
    if act.kind == "fly" then
      plan.kind = "fly"
      plan.flight = { from = n.hubs[act.from].id, id = n.hubs[act.to].id, secs = act.secs, rest = f.secs[act.to] }
      plan.text = there and ("Take the flight to " .. toward(n, act)) or ("Flight path at " .. goal.name .. ", fly to " .. toward(n, act))
    else
      plan.kind = "dock"
      plan.text = there and (TAKE[act.kind] .. " the " .. act.kind .. " to " .. act.ride.to) or ("The " .. act.kind .. " at " .. act.ride.from .. " to " .. act.ride.to)
    end
    for j = k + 1, #legs do
      if legs[j].kind ~= "walk" then
        plan.text = plan.text .. (legs[j].kind == "fly" and ", then fly to " or (", then the " .. legs[j].kind .. " to ")) .. toward(n, legs[j])
        break
      end
    end
    if by then plan.walk = { to = target(goal), rest = f.secs[act.from] or 0, text = plan.text } end
    if via then plan.text = "By way of " .. via .. ". " .. plan.text end
  else
    if by then plan.walk = { to = dest, rest = 0, text = far } end
    plan.text = via and (far or "On foot") .. " by way of " .. via or far
  end
  -- (a zone on the way is worth a word either way, a place the arrow passes anyhow isn't)
  if plan.walk and via and by.zone2 then plan.walk.text = plan.text end
  return plan
end
-- the places on a plan's way: where each leg ends, but for the last
function R.stops(plan)
  local n, out = load(), {}
  for _, l in ipairs(n and plan and plan.legs or {}) do
    local h = l.at or (l.to and n.hubs[l.to])
    if h and h.cx then out[#out + 1] = h end
  end
  return out
end
-- The ship a plan waits for first: its dock, what it is, and where it goes (nil: another one leaves from beside it, and nobody knows which of the two
-- you are on: Orgrimmar's tower, Brill's, Grom'gol). nil: something else comes first, or nothing.
local SHIPS, BESIDE = { boat = true, zeppelin = true, skycutter = true }, 60
local function docks(n)
  if not n.docks then
    n.docks = {}
    for _, list in pairs(n.rides) do for _, e in ipairs(list) do if SHIPS[e.kind] then n.docks[e.a], n.docks[e.b] = n.hubs[e.a], n.hubs[e.b] end end end
  end
  return n.docks
end
function R.ship(plan)
  local n = load()
  for _, l in ipairs(n and plan and plan.legs or {}) do
    if l.kind ~= "walk" then
      local dock = SHIPS[l.kind] and l.ride and n.hubs[l.from]
      if not dock then return nil end
      for _, h in pairs(docks(n)) do if h ~= dock and (line(n, h, dock) or HUGE) < BESIDE then return dock, l.kind, nil end end
      return dock, l.kind, l.ride.to
    end
  end
end
-- are you within so many yards of a ship's dock?
function R.atDock(here, yards)
  local n = load()
  local p = n and spot(n, here)
  for _, h in pairs(p and docks(n) or {}) do if (line(n, p, h) or HUGE) <= yards then return true end end
  return false
end
-- the first ride or flight of a plan, for a way that begins with something else: ", then fly to Menethil Harbor"
function R.andThen(plan)
  local n = load()
  for _, l in ipairs(n and plan and plan.legs or {}) do
    if l.kind == "fly" then return ", then fly to " .. toward(n, l) end
    if l.kind ~= "walk" then return ", then the " .. l.kind .. " to " .. l.ride.to end
  end
  return ""
end
-- the plan's legs in words, for the arrow's tooltip: { text, minutes }. first: how long it is to the arrow's target, where the arrow knows better
function R.lines(plan, first)
  local n, out = load(), {}
  if not n or not plan or not plan.legs then return out end
  local walk = first and plan.rest and first + plan.rest - plan.eta or 0
  local function say(text, secs) out[#out + 1] = { text, math.max(1, math.floor(secs / 60 + 0.5)) } end
  for i, l in ipairs(plan.legs) do
    if l.kind == "walk" then
      walk = walk + l.secs
      local nx = plan.legs[i + 1]
      if not nx or nx.kind ~= "walk" then
        if walk >= 30 then
          local h = l.to ~= 0 and n.hubs[l.to]
          say(h and ("On foot to " .. (nx and nx.ride and (nx.kind == "tram" or nx.kind == "portal" or nx.kind == "transporter") and "the " .. nx.kind .. " in " or nx and nx.ride and "the dock at " or "the flight master at ") .. (nx and nx.ride and nx.ride.from or h.name)) or "On foot to the spot", walk)
        end
        walk = 0
      end
    elseif l.kind == "cast" then say(l.text, l.secs)
    elseif l.kind == "fly" then say("Fly to " .. toward(n, l), l.secs)
    else say((l.kind:gsub("^%l", string.upper)) .. " to " .. l.ride.to, l.secs) end
  end
  return out
end
-- Does the guide know any of your flight paths on the continent you're on? (The game tells them only at a flight
-- master.) nil where it can't tell.
function R.flightsKnown(here)
  local n = load()
  local p = n and spot(n, here)
  if not p then return nil end
  local known, any = ns.char and ns.char.taxiKnown or {}, false
  for _, h in ipairs(n.hubs) do
    if h.node and h.cont == p.cont and (h.side == netSide or h.side == "B") then
      any = true
      if known[h.id] then return true end
    end
  end
  if any then return false end
  return nil
end
-- the number of the flight path called that on the flight map, your side's where both have one
function R.flightId(name)
  local n = type(name) == "string" and load()
  local other
  for _, h in ipairs(n and n.hubs or {}) do
    if h.node == name then
      if h.side == netSide or h.side == "B" then return h.id end
      other = other or h.id
    end
  end
  return other
end
-- the flight master you are standing at (within 60 yards, or as many as you say), by the number of the flight path
function R.flightAt(here, yards)
  local n = load()
  local p = n and spot(n, here)
  if not p then return nil end
  local best, bd
  for _, h in ipairs(n.hubs) do
    if h.node and h.cont == p.cont and (h.side == netSide or h.side == "B") then
      local d = line(n, p, h)
      if d < (yards or 60) and (not bd or d < bd) then best, bd = h.id, d end
    end
  end
  return best
end
-- Do you have the path of the flight master a travel step leads to (st.path)? nil: none for your side stands there, as far as the guide knows.
function R.pathAt(st)
  local n = load()
  if n and (not st.pathId or st.pathFor ~= netSide) then st.pathId, st.pathFor = R.flightAt(T.place(st), 150), netSide end
  if not (n and st.pathId) then return nil end
  return (ns.char and ns.char.taxiKnown or {})[st.pathId] and true or false
end
-- Your choice in the tracker's menu: the safe way to a zone, until you are there, or the quick one again.
function R.takeSafe(zone, yes)
  local ui = ns.char.ui
  ui.safeTo = ui.safeTo or {}
  ui.safeTo[ns.Zones.key(zone or "")] = yes or nil
  T.version = (T.version or 0) + 1 -- (what was reckoned the other way is out of date)
end
-- What a plan leads through, in words that go on from "the way": a zone above your level, guards of the other side. nil: nothing.
function R.perils(plan)
  local say = {}
  if plan and plan.through then
    say[1] = "leads through " .. (ns.Nav and ns.Nav.zoneLabel(plan.through) or plan.through) .. ", which is above your level"
  end
  if plan and plan.guards then say[#say + 1] = "passes " .. (netSide == "A" and "Horde" or "Alliance") .. " guards" end
  return say[1] and table.concat(say, ", and ") or nil
end
-- the deaths to expect, in words: a number would say more than the guide knows
local function toll(deaths)
  return deaths < 0.3 and "You will most likely get through alive" or deaths < 0.75 and "You may die once on it" or deaths < 1.35 and "Expect to die about once on it"
    or deaths <= 2.35 and "Expect to die once or twice on it" or "Expect to die about " .. math.floor(deaths + 0.5) .. " times on it"
end
function R.minutes(secs) return math.max(1, math.floor(secs / 60 + 0.5)) end
-- What to say beside a plan, for the tracker: that; and a long way on foot while the guide knows none of your flight paths here,
-- with what to do about it.
function R.advice(plan, here)
  if not plan or not plan.legs then return nil end
  local walk, perils = 0, R.perils(plan)
  local say = { perils and "Careful: the way " .. perils .. "." or nil }
  local function minutes(s) return R.minutes(s) .. (R.minutes(s) == 1 and " minute" or " minutes") end
  if plan.saves and (say[1] or plan.deaths >= 0.3) then
    -- (once you are in it, the zone you are in is no news to the plan)
    if not say[1] then say[1] = here and R.tooHigh(here.zone) and "Careful: this zone is above your level." or "Careful: this way is dangerous." end
    say[#say + 1] = toll(plan.deaths) .. "; with that counted it still saves about " .. minutes(plan.saves) .. " over the safe way (right-click to take that one). Stay on the road."
  elseif perils and plan.deaths and not plan.guards then say[#say + 1] = toll(plan.deaths) .. ". The guide knows no safe way there."
  elseif plan.deaths and not plan.risk and here and R.tooHigh(here.zone) then -- (on the way through the zone you are in)
    say[1] = "Careful: this zone is above your level."
    say[2] = toll(plan.deaths) .. ". Stay on the road."
  elseif plan.spares then
    say[#say + 1] = "You take the safe way. The dangerous one would save about " .. minutes(plan.spares) .. ", the deaths on it counted (right-click to take it)."
  end
  for _, l in ipairs(plan.legs) do if l.kind == "walk" then walk = walk + l.secs end end
  if (walk >= 240 or say[1]) and R.flightsKnown(here) == false then
    say[#say + 1] = "If you have flight paths on this continent, open a flight master's map once: the guide reads them there."
  end
  return say[1] and table.concat(say, " ") or nil
end
