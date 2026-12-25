-- Roads.lua: the quickest way from where you are to anywhere, over the ways in TravelData.lua: walks measured over
-- the terrain, the flight paths you know, boats, zeppelins, the tram and Darnassus' portal.
--   Travel.lua asks R.plan for the arrow, and falls back on its own straight lines where this has no answer (a zone
--   the client can't place, or no data).
--   Assist.lua asks R.seconds to put the parts of a quest in the quickest order.
-- The search runs backwards, from the destination to every place there is, once for each destination. Where you
-- stand only decides which place to start with, so walking about costs next to nothing.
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
local STAY = 10         -- seconds another way must save before the arrow changes its mind

-- A walk that is much longer than its straight line goes round something, and an arrow along the line points at a
-- cliff. So the part that goes round counts a little more than it is, and a way by places along the road wins.
local function road(yd, straight) return yd + math.max(0, yd - straight * IN_ZONE) * ROUND end

-- ---------- the ways, for your side ----------
local net, netSide, netData
local function side()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  return (f == "Alliance" and "A") or (f == "Horde" and "H") or nil
end
local function load()
  local D, sd = ns.TravelData, side()
  if type(D) ~= "table" or not sd then return nil end
  if net and netSide == sd and netData == D then return net end
  local n = { hubs = {}, walk = {}, into = {}, rides = {}, byZone = {}, byCont = {}, part = {}, size = D.size, own = D.own or {} }
  local hubs = n.hubs
  for row in D.hubs:gmatch("([^;]+);") do
    local kind, s, cont, x, y, z, rest = row:match("^(%a)|(%a)|(%d+)|([%-%d.]+)|([%-%d.]+)|(%d+)|(.*)$")
    local i = #hubs + 1
    local name, node, id = (rest or ""):match("^([^|]*)|([^|]*)|(%d+)$")
    hubs[i] = { kind = kind, side = s, cont = tonumber(cont), cx = tonumber(x) / 100, cy = tonumber(y) / 100,
      zone = D.zones[tonumber(z)], name = name or rest, node = node, id = tonumber(id), i = i }
    n.walk[i], n.into[i] = {}, {}
  end
  n.count = #hubs
  for _, list in ipairs({ D.walkB, sd == "A" and D.walkA or D.walkH }) do
    for a, to in list:gmatch("(%d+):([^;]*);") do
      a = tonumber(a)
      for b, yd in to:gmatch("(%d+)=(%d+)") do
        b, yd = tonumber(b), tonumber(yd)
        local wa, wb = n.walk[a], n.walk[b]
        if hubs[a].cont == hubs[b].cont then
          local s, p, q = D.size[hubs[a].cont], hubs[a], hubs[b]
          local dx, dy = (p.cx - q.cx) * s[1], (p.cy - q.cy) * s[2]
          yd = road(yd, math.sqrt(dx * dx + dy * dy))
        end
        wa[#wa + 1], wb[#wb + 1] = b, a
        wa[#wa + 1], wb[#wb + 1] = yd, yd
      end
    end
  end
  local function ours(i) return hubs[i].side == sd or hubs[i].side == "B" end
  for a, to in D.fly:gmatch("(%d+):([^;]*);") do
    a = tonumber(a)
    for b, secs in to:gmatch("(%d+)=(%d+)") do
      b = tonumber(b)
      if ours(a) and ours(b) then local l = n.into[b]; l[#l + 1] = a; l[#l + 1] = tonumber(secs) end
    end
  end
  for _, row in ipairs(D.rides) do
    local a, b, secs, kind, s, from, to = row:match("^(%d+)>(%d+)=(%d+)|(%a+)|(%a)|([^|]*)|(.*)$")
    a, b = tonumber(a), tonumber(b)
    if s == sd or s == "B" then
      n.rides[b] = n.rides[b] or {}
      table.insert(n.rides[b], { a = a, b = b, secs = tonumber(secs), kind = kind, from = from, to = to })
    end
  end
  -- the places you can start a walk from, by zone and by continent, and which of them hang together on foot (the
  -- top of Teldrassil and its harbor don't)
  for i, h in ipairs(hubs) do
    if #n.walk[i] > 0 then
      if h.zone then n.byZone[h.zone] = n.byZone[h.zone] or {}; table.insert(n.byZone[h.zone], i) end
      n.byCont[h.cont] = n.byCont[h.cont] or {}; table.insert(n.byCont[h.cont], i)
    end
  end
  for i = 1, n.count do
    if not n.part[i] then
      local todo = { i }
      n.part[i] = i
      while #todo > 0 do
        local w = n.walk[table.remove(todo)]
        for k = 1, #w, 2 do if not n.part[w[k]] then n.part[w[k]] = i; todo[#todo + 1] = w[k] end end
      end
    end
  end
  net, netSide, netData = n, sd, D
  return n
end
R.load = load

-- ---------- places ----------
-- a spot on its continent: from the client's own zone rectangles (Travel.lua), or a zone that is its own continent
local function spot(n, p)
  if not p then return nil end
  if p.cx and n.size[p.cont] then return { zone = p.zone, cont = p.cont, cx = p.cx, cy = p.cy } end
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
-- The places a spot is joined to on foot, and how many yards away each is: those of its own zone, and the ones next
-- door that a measured walk joins to them. For those the walk is taken to be as winding from here as it was from the
-- nearest place here, and no walk is shorter than the measured ones allow.
local function links(n, p)
  local out, own = {}, n.byZone[p.zone or ""]
  local near, nd
  for _, i in ipairs(own or {}) do
    local d = line(n, p, n.hubs[i])
    if d and (not nd or d < nd) then near, nd = i, d end
  end
  if not near then
    -- a zone with no place in the list: the nearest few of the continent, and a doubtful road there
    local l = {}
    for _, i in ipairs(n.byCont[p.cont] or {}) do l[#l + 1] = { i, line(n, p, n.hubs[i]) } end
    table.sort(l, function(a, b) return a[2] < b[2] end)
    for k = 1, math.min(5, #l) do out[l[k][1]] = l[k][2] * 2 end
    return out, l[1] and l[1][1], l[1] and l[1][2]
  end
  local low, from, bend = {}, {}, {} -- the shortest it can be; how far off the place is that says how winding; that
  for _, i in ipairs(own) do
    local d = n.part[i] == n.part[near] and line(n, p, n.hubs[i])
    if d then
      out[i] = d * IN_ZONE
      local w = n.walk[i]
      for k = 1, #w, 2 do
        local b, yd = w[k], w[k + 1]
        if yd - d * IN_ZONE > (low[b] or 0) then low[b] = yd - d * IN_ZONE end
        if n.hubs[b].zone ~= p.zone and d < (from[b] or HUGE) then
          local ab = line(n, n.hubs[i], n.hubs[b])
          if ab and ab > 50 then from[b], bend[b] = d, yd / ab end
        end
      end
    end
  end
  for i, yd in pairs(out) do if (low[i] or 0) > yd then out[i] = low[i] end end
  for b, r in pairs(bend) do
    if r <= WALL then
      local d = line(n, p, n.hubs[b])
      out[b] = road(math.max(d * math.max(IN_ZONE, r), low[b] or 0), d)
    end
  end
  return out, near, nd
end
-- straight from one spot to another on foot, in yards; nil where that can't be told or a mountain is in the way
local function direct(n, p, q, pn, pd, qn, qd)
  local d = line(n, p, q)
  if not d then return nil end
  if pn and qn and n.part[pn] ~= n.part[qn] then return nil end
  if p.zone == q.zone then return d * IN_ZONE end
  if d < 250 then return d * 1.5 end
  if not (pn and qn) then return nil end
  local w = n.walk[pn]
  for k = 1, #w, 2 do
    if w[k] == qn then
      local ab = line(n, n.hubs[pn], n.hubs[qn])
      if not ab or ab <= 50 or w[k + 1] / ab > WALL then return nil end
      return road(math.max(d * math.max(IN_ZONE, w[k + 1] / ab), w[k + 1] - (pd + qd) * IN_ZONE), d)
    end
  end
  return nil
end

-- ---------- the search, back from a destination ----------
local hk, hv, hn = {}, {}, 0 -- a heap: the cheapest first
local function push(k, v)
  hn = hn + 1
  local i = hn
  while i > 1 do
    local p = math.floor(i / 2)
    if hk[p] <= k then break end
    hk[i], hv[i] = hk[p], hv[p]
    i = p
  end
  hk[i], hv[i] = k, v
end
local function pop()
  local k, v, lk, lv = hk[1], hv[1], hk[hn], hv[hn]
  hk[hn], hv[hn] = nil, nil
  hn = hn - 1
  if hn > 0 then
    local i = 1
    while true do
      local c = i * 2
      if c > hn then break end
      if c < hn and hk[c + 1] < hk[c] then c = c + 1 end
      if hk[c] >= lk then break end
      hk[i], hv[i] = hk[c], hv[c]
      i = c
    end
    hk[i], hv[i] = lk, lv
  end
  return k, v
end
-- cost[i]: seconds from place i to the destination on the ground; i + count: the same in the air above it. way[i] is
-- how the next bit goes ("walk", "board", "fly", "land", "end", or the ride's own table) and nxt[i] where to.
local fields, fieldCount = {}, 0
local function field(n, dest, ws)
  local at = spot(n, dest)
  local key = table.concat({ netSide, dest.zone or "?", at and string.format("%d:%.4f:%.4f", at.cont, at.cx, at.cy) or "-", ws, T.version or 0 }, "|")
  local f = fields[key]
  if f ~= nil then return f or nil end
  if fieldCount >= 12 then fields, fieldCount = {}, 0 end
  fieldCount = fieldCount + 1
  fields[key] = false
  local known, N = ns.char and ns.char.taxiKnown or {}, n.count
  local cost, nxt, way = {}, {}, {}
  local function relax(u, c, v, how)
    if c < (cost[u] or HUGE) then cost[u], nxt[u], way[u] = c, v, how; push(c, u) end
  end
  f = { cost = cost, nxt = nxt, way = way, at = at }
  hn = 0
  if at then
    local to, near, nd = links(n, at)
    f.near, f.nd = near, nd
    for i, yd in pairs(to) do relax(i, yd / ws, 0, "end") end
  else
    -- only its zone is known: any place there will do
    for _, i in ipairs(n.byZone[dest.zone or ""] or {}) do relax(i, 0, 0, "end") end
  end
  if hn == 0 then return nil end
  while hn > 0 do
    local c, v = pop()
    if c <= cost[v] then
      if v <= N then
        local w = n.walk[v]
        for k = 1, #w, 2 do relax(w[k], c + w[k + 1] / ws, v, "walk") end
        for _, r in ipairs(n.rides[v] or {}) do relax(r.a, c + r.secs, v, r) end
        if n.hubs[v].id and known[n.hubs[v].id] and #n.into[v] > 0 then relax(v + N, c, v, "land") end
      else
        local l = n.into[v - N]
        for k = 1, #l, 2 do
          if known[n.hubs[l[k]].id] then relax(l[k] + N, c + l[k + 1], v, "fly") end
        end
        relax(v - N, c + BOARD, v, "board")
      end
    end
  end
  fields[key] = f
  return f
end

-- the cheapest start from a spot: seconds in all, the place to make for first (nil: straight there), yards to it
local function start(n, f, here, ws, keep)
  local to, near, nd = links(n, here)
  local best, first, yd = HUGE, nil, nil
  if f.at then
    local d = direct(n, here, f.at, near, nd, f.near, f.nd)
    if d then best = d / ws; yd = d end
  end
  local lead = keep == 0 and STAY or 0
  for i, y in pairs(to) do
    local c = f.cost[i] and y / ws + f.cost[i]
    if c then
      local more = i == keep and STAY or 0
      if c - more < best - lead or (c - more == best - lead and first and i < first) then best, first, yd, lead = c, i, y, more end
    end
  end
  return best < HUGE and best or nil, first, yd
end
-- how long the way from one spot to another takes, in seconds, or nil
function R.seconds(from, to)
  local n = load()
  local p = n and spot(n, from)
  if not p then return nil end
  local ws = T.walkSpeed()
  local f = field(n, to, ws)
  return f and (start(n, f, p, ws)) or nil
end

-- ---------- the plan for the arrow ----------
-- the legs from a place to the destination: { kind = "walk" | "fly" | a ride's kind, from, to = places (0: the
-- destination), secs, ride }
local function legsFrom(n, f, i, legs)
  local guard = 0
  while i ~= 0 and guard < 80 do
    guard = guard + 1
    local how, to = f.way[i], f.nxt[i]
    if how == "board" then
      local a = to
      while f.way[a] == "fly" do a = f.nxt[a] end
      to = a - n.count
      legs[#legs + 1] = { kind = "fly", from = i, to = to, secs = f.cost[i] - f.cost[to] }
    elseif type(how) == "table" then
      legs[#legs + 1] = { kind = how.kind, from = i, to = to, secs = how.secs, ride = how }
    else
      legs[#legs + 1] = { kind = "walk", from = i, to = to, secs = f.cost[i] - (to ~= 0 and f.cost[to] or 0) }
    end
    i = to
  end
  return legs
end
local TAKE = { boat = "Wait for", zeppelin = "Wait for", skycutter = "Wait for", tram = "Take", portal = "Take" }
local function toward(n, leg) return leg.ride and leg.ride.to or n.hubs[leg.to].name end
-- a place ForeverDB lists only by its spot: "Wetlands (49, 42)"
local function called(h)
  local zone, spot_ = h.name:match("^(.-) %((%d+, %d+)%)$")
  return zone and (spot_ .. " in " .. zone) or h.name
end
local last = {} -- the place the last plan began with, kept unless another way saves more than a few seconds
function R.plan(here, dest)
  local n = load()
  local p = n and spot(n, here)
  if not p then return nil end
  local ws = T.walkSpeed()
  local f = field(n, dest, ws)
  if not f then return nil end
  local eta, first, yd = start(n, f, p, ws, last.f == f and last.first or nil)
  if not eta then return nil end
  last.f, last.first = f, first or 0
  local far = dest.zone ~= p.zone and ("On foot to " .. (dest.zone or "?")) or nil
  if not first then return { kind = "walk", target = dest, eta = eta, text = far, legs = { { kind = "walk", to = 0, secs = eta } } } end
  local legs = legsFrom(n, f, first, { { kind = "walk", to = first, secs = yd / ws } })
  -- walks in a row are one walk: to the first ride or flight, or to the destination
  local k = 1
  while legs[k] and legs[k].kind == "walk" do k = k + 1 end
  local act = legs[k]
  local goal = act and n.hubs[act.from] or f.at
  local plan = { eta = eta, legs = legs, kind = "walk" }
  -- A goal in another zone is gone to by the places on the way, which is how the arrow gets round a mountain.
  local by
  if not (goal and goal.zone == p.zone) then
    for j = 1, k - 1 do
      local h = n.hubs[legs[j].to]
      if h and goal and (h == goal or (line(n, h, goal) or HUGE) < 60) then break end
      if h and (line(n, p, h) or 0) > 60 then by = h; break end
    end
  end
  local function target(h) return { zone = h.zone or p.zone, cont = h.cont, cx = h.cx, cy = h.cy, name = h.node or h.name } end
  plan.target = by and target(by) or (act and target(goal)) or dest
  if act then
    local d = line(n, p, goal)
    local there = d and d < CLOSE
    if act.kind == "fly" then
      plan.kind = "fly"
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
    if by then plan.text = "By way of " .. called(by) .. ". " .. plan.text end
  else
    plan.text = by and (far or "On foot") .. " by way of " .. called(by) or far
  end
  return plan
end
-- the plan's legs in words, for the arrow's tooltip: { text, minutes }
function R.lines(plan)
  local n, out = load(), {}
  if not n or not plan or not plan.legs then return out end
  local walk = 0
  local function say(text, secs) out[#out + 1] = { text, math.max(1, math.floor(secs / 60 + 0.5)) } end
  for i, l in ipairs(plan.legs) do
    if l.kind == "walk" then
      walk = walk + l.secs
      local nx = plan.legs[i + 1]
      if not nx or nx.kind ~= "walk" then
        if walk >= 30 then
          local h = l.to ~= 0 and n.hubs[l.to]
          say(h and ("On foot to " .. (nx and nx.ride and (nx.kind == "tram" or nx.kind == "portal") and "the " .. nx.kind .. " in " or nx and nx.ride and "the dock at " or "the flight master at ") .. (nx and nx.ride and nx.ride.from or h.name)) or "On foot to the spot", walk)
        end
        walk = 0
      end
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
-- the flight master you are standing at (within 60 yards), by the number of the flight path
function R.flightAt(here)
  local n = load()
  local p = n and spot(n, here)
  if not p then return nil end
  local best, bd
  for _, h in ipairs(n.hubs) do
    if h.node and h.cont == p.cont and (h.side == netSide or h.side == "B") then
      local d = line(n, p, h)
      if d < 60 and (not bd or d < bd) then best, bd = h.id, d end
    end
  end
  return best
end
-- A long way on foot while the guide knows none of your flight paths here: what to do about it, for the tracker.
function R.advice(plan, here)
  if not plan or not plan.legs then return nil end
  local walk = 0
  for _, l in ipairs(plan.legs) do if l.kind == "walk" then walk = walk + l.secs end end
  if walk >= 240 and R.flightsKnown(here) == false then
    return "If you have flight paths on this continent, open a flight master's map once: the guide reads them there."
  end
end
