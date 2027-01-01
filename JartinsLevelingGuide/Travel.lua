-- Travel.lua: the fastest way to the guide's next spot, for the arrow.
-- Data: ForeverDB.net (https://foreverdb.net), under GPL-3.0 with its attribution term: see NOTICE.txt.
--   same continent:      walk straight there, or walk to your closest known flight path and fly to the known
--                        flight path nearest the destination, whichever is quicker
--   another continent:   the quickest boat, zeppelin or skycutter (never mage portals), then the same as above
-- Everything it needs is learned while you play (nothing to press):
--   zone placement on its continent map  (JLGDB.collected.zones)   from your position on both maps
--   flight paths and where they are      (JLGDB.collected.taxi, per-character known list in ns.char.taxiKnown)
--     both under the flight path's number, the client's nodeID: Booty Bay has one for each side, with one name
--   real dock spots                      (JLGDB.collected.docks)   from boat and zeppelin rides
-- Other players running the guide can share theirs (Share.lua): collected.rzones and collected.rdocks hold one
-- entry per peer, and flight path spots arrive marked shared. Your own observations always come first.
-- Dock coordinates are only written here when a Forever source gives them; the rest are learned.
local _, ns = ...
local T = {}
ns.Travel = T
local N = ns.Nav
local Z = ns.Zones

local ASPECT = 1.5        -- map frames are 1.5 times wider than tall (same scale both ways)
local CONT_H = 24000      -- rough continent map height in yards; only used to weigh minutes, never shown as fact
local FLY_SPEED = 30      -- yards per second on a flight path (rough)
local FLY_DETOUR = 1.25   -- flight paths aren't straight lines
local FLY_OVERHEAD = 40   -- seconds to talk to the flight master, take off and land
local RIDE = 180          -- seconds waiting for and riding a boat or zeppelin
local NEAR = 30           -- yards: you're there

-- ---------- transports between landmasses (no mage portals) ----------
-- Sources: wowforeverinfo.com guides (wetlands-20-30, darkshore-10-20, dustwallow-marsh-35-45, the-barrens-10-20,
-- stranglethorn-vale-30-45, zephras-isle-1-13, where-is-it, leveling-alliance), foreverdb.net/travel, and
-- wow-pro.com's Forever Riverglades guide. x/y: where each ship stops, from the client's data on ForeverDB's travel
-- page (2026-12-15). town: matched against flight path names where a zone can't be placed yet.
-- Saved dock spots are kept by a key with the entry's number in it: add new ones at the end.
local TRANSPORTS = {
  -- (by way of Southshore: no ship sails there straight any more; secs: the wait and the ride, as TravelData.lua has them)
  { kind = "boat", faction = "Alliance", secs = 530, a = { zone = "Wetlands", town = "Menethil", x = 4.5, y = 56.7 }, b = { zone = "Darkshore", town = "Auberdine", x = 32.3, y = 44.1 } },
  { kind = "boat", faction = "Alliance", a = { zone = "Wetlands", town = "Menethil", x = 4.7, y = 63.8 }, b = { zone = "Dustwallow Marsh", town = "Theramore", x = 71.7, y = 56.7 } },
  { kind = "boat", faction = "Alliance", secs = 335, a = { zone = "Hillsbrad Foothills", town = "Southshore", x = 50.7, y = 70.4 }, b = { zone = "Darkshore", town = "Auberdine", x = 32.3, y = 44.1 } },
  { kind = "boat", faction = "Alliance", a = { zone = "Stormwind City", town = "Stormwind", x = 21.8, y = 56.9 }, b = { zone = "Darkshore", town = "Auberdine", x = 30.5, y = 40.9 } },
  { kind = "boat", faction = "Alliance", a = { zone = "Teldrassil", town = "Rut'theran", x = 54.8, y = 97.2 }, b = { zone = "Darkshore", town = "Auberdine", x = 33.3, y = 39.8 } },
  { kind = "boat", faction = "Both", a = { zone = "Stranglethorn Vale", town = "Booty Bay", x = 25.7, y = 73.1 }, b = { zone = "The Barrens", town = "Ratchet", x = 63.8, y = 38.8 } },
  { kind = "ship", faction = "Both", a = { zone = "Tanaris", town = "Steamwheedle", x = 68.6, y = 23.0 }, b = { zone = "Riverglades", town = "Powderfuse", x = 80.6, y = 54.6 } },
  { kind = "zeppelin", faction = "Horde", a = { zone = "Durotar", town = "Orgrimmar", x = 50.7, y = 12.9, npc = "Snurk Bucksquick" },
    b = { zone = "Stranglethorn Vale", town = "Grom'gol", x = 31.2, y = 30.4 } },
  { kind = "zeppelin", faction = "Horde", a = { zone = "Durotar", town = "Orgrimmar", x = 50.8, y = 13.5, npc = "Frezza" },
    b = { zone = "Tirisfal Glades", town = "Undercity", x = 60.7, y = 58.9, npc = "Zapetta" } },
  -- the far ends: where the NPC who greets arriving Skyborne stands (foreverdb.net), close to the landing; a ride
  -- teaches the real spot
  { kind = "skycutter", faction = "Alliance", a = { zone = "Zephras Isle", town = "Valanaar", x = 65.8, y = 83.4 },
    b = { zone = "Alterac Mountains", town = "Dalaran", x = 12.4, y = 56.3, npc = "Denaaris Stargale", approx = true } },
  { kind = "skycutter", faction = "Horde", a = { zone = "Zephras Isle", town = "Valanaar" },
    b = { zone = "Mulgore", town = "Thunder Bluff", x = 33.4, y = 22.5, npc = "Alaana Stormwalker", approx = true } },
  -- the ship to Auberdine by way of Southshore starts at Menethil
  { kind = "boat", faction = "Alliance", secs = 380, a = { zone = "Wetlands", town = "Menethil", x = 4.5, y = 56.7 }, b = { zone = "Hillsbrad Foothills", town = "Southshore", x = 50.7, y = 70.4 } },
  { kind = "tram", faction = "Alliance", a = { zone = "Ironforge", town = "Ironforge", x = 78.0, y = 51.4 }, b = { zone = "Stormwind City", town = "Stormwind", x = 69.6, y = 30.3 } },
}
T.TRANSPORTS = TRANSPORTS
-- what a dock is kept under: its zone's number, its town, and the number of the zone its ship goes to
local oldDockKey = {} -- (up to 2.16.0 the zone's name and the dock's place in this list)
for i, tr in ipairs(TRANSPORTS) do
  tr.a.tr, tr.b.tr, tr.a.other, tr.b.other = tr, tr, tr.b, tr.a
  for side, e in pairs({ a = tr.a, b = tr.b }) do
    e.key = table.concat({ Z.key(e.zone), e.town, Z.key(e.other.zone) }, ":")
    oldDockKey[e.zone .. ":" .. e.town .. ":" .. i .. side] = e.key
  end
end
-- islands: you can't walk off them (Teldrassil and Darnassus share one)
local ISLAND = { Teldrassil = "teldrassil", Darnassus = "teldrassil", ["Zephras Isle"] = "zephras" }
local function walkable(z1, z2) return ISLAND[z1 or ""] == ISLAND[z2 or ""] end

-- ---------- storage ----------
local function store()
  if not ns.db then return nil end
  ns.db.collected = ns.db.collected or {}
  local c = ns.db.collected
  c.zones = c.zones or {}
  c.taxi = c.taxi or {}
  c.taxi.nodes, c.taxi.fit = c.taxi.nodes or {}, c.taxi.fit or {}
  c.docks = c.docks or {}
  return c
end
local function known()
  if not ns.char then return {} end
  ns.char.taxiKnown = ns.char.taxiKnown or {}
  return ns.char.taxiKnown
end
-- what a flight path is kept under: the client's number for it, or its name where there is none to be had
local function nodeKey(id, name)
  id = tonumber(id)
  return id and id > 0 and id or ns.Roads and ns.Roads.flightId(name) or name
end
T.nodeKey = nodeKey
-- Records made up to 2.16.0 went by the flight path's name and the dock's place in a list. (The flight paths wait
-- for login: which of two with one name is yours depends on your side.)
function T.migrate()
  local c = store()
  if not c or not ns.char then return end
  for _, list in ipairs({ c.docks, c.rdocks or {} }) do
    local old = {}
    for key in pairs(list) do if oldDockKey[key] then old[#old + 1] = key end end
    for _, key in ipairs(old) do
      list[oldDockKey[key]] = list[oldDockKey[key]] or list[key]
      list[key] = nil
    end
  end
  for _, d in pairs(c.docks) do if type(d) == "table" then d.zone = Z.key(d.zone) end end
  local function move(list, value)
    local old = {}
    for key in pairs(list) do if type(key) == "string" then old[#old + 1] = key end end
    for _, name in ipairs(old) do
      local key, v = nodeKey(nil, name), list[name]
      if type(v) == "table" then v.name, v.zone = v.name or name, v.zone and Z.key(v.zone) or nil end
      if key ~= name then list[key] = list[key] or v; list[name] = nil end
    end
  end
  move(known()); move(c.taxi.nodes)
  for _, fit in pairs(c.taxi.fit) do if type(fit) == "table" and type(fit.seen) == "table" then move(fit.seen) end end
  T.version = (T.version or 0) + 1
end
ns.on("PLAYER_LOGIN", function() T.migrate() end)

-- ---------- linear fits (cont = o + s * local), one per axis ----------
local function addSample(acc, z, c)
  acc.n = (acc.n or 0) + 1
  acc.sz, acc.sc = (acc.sz or 0) + z, (acc.sc or 0) + c
  acc.szz, acc.szc = (acc.szz or 0) + z * z, (acc.szc or 0) + z * c
end
local function solve(acc, minSpread)
  if not acc or (acc.n or 0) < 2 then return nil end
  local n = acc.n
  local den = n * acc.szz - acc.sz * acc.sz
  if den / (n * n) < minSpread * minSpread then return nil end
  local s = (n * acc.szc - acc.sz * acc.sc) / den
  return (acc.sc - s * acc.sz) / n, s
end
local function fitXY(f, lx, ly, spread)
  if not f then return nil end
  local ox, sx = solve(f.x, spread)
  local oy, sy = solve(f.y, spread)
  if not ox or not oy then return nil end
  return ox + sx * lx, oy + sy * ly
end

-- this install's own solved placement for a zone: cont, ox, sx, oy, sy, samples (Share.lua sends it)
function T.localFit(zone)
  local c = store()
  local z = c and c.zones[Z.key(zone)]
  if not z or not z.cont then return nil end
  local ox, sx = solve(z.x, 3)
  local oy, sy = solve(z.y, 3)
  if not ox or not oy then return nil end
  return z.cont, ox, sx, oy, sy, math.min(z.x.n or 0, z.y.n or 0)
end
-- what several copies say of one place, as Collector.lua's words: only where two of them agree does it count
local function copies(slot, word)
  local words = {}
  for pid, r in pairs(slot) do
    local w = word(r)
    w.from, w.key, w.r = ns.Share and ns.Share.copyOf(pid) or tostring(pid), tostring(pid), r
    words[#words + 1] = w
  end
  return #words >= 2 and ns.Collector.agreed(words, 5, function(a, b)
    local p, q = a.r, b.r
    return not p.sx or math.abs(p.sx - q.sx) <= 0.1 * p.sx and math.abs(p.sy - q.sy) <= 0.1 * p.sy
  end) or nil
end
-- placements other players shared: what most of them say, two at least, and of that the average weighted by samples. (How far apart two may lie:
-- 5 thousandths of the continent, the twentieth part of a zone or so, measured at the zone's middle.)
local function fitOf(zone)
  local c = store()
  local slot = c and c.rzones and c.rzones[Z.key(zone)]
  local group = slot and copies(slot, function(r) return { zone = r.cont, x = (r.ox + 50 * r.sx) * 1000, y = (r.oy + 50 * r.sy) * 1000 } end)
  if not group then return nil end
  local W, ox, sx, oy, sy = 0, 0, 0, 0, 0
  for _, w in ipairs(group) do
    local r = w.r
    W = W + r.n
    ox, sx, oy, sy = ox + r.ox * r.n, sx + r.sx * r.n, oy + r.oy * r.n, sy + r.sy * r.n
  end
  if W <= 0 then return nil end
  return { group.at.zone, ox / W, sx / W, oy / W, sy / W }
end
local fits, fitsV = {}, nil -- (kept until the flight data or another copy's word changes: T.version)
local function sharedFit(zone)
  if not zone then return nil end
  if fitsV ~= T.version then fits, fitsV = {}, T.version end
  local f = fits[zone]
  if f == nil then f = fitOf(zone) or false; fits[zone] = f end
  if f then return f[1], f[2], f[3], f[4], f[5] end
end
T.sharedFit = sharedFit

-- ---------- where you are, on the zone map and the continent map ----------
local M = {}
T.map = M
local last, lastT, lastDirect, lastDirectT = nil, -1, nil, -100
local quickBaseT = -100 -- M.quick's last full reading
local function mapOpen() return WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown() end
-- every zone's rectangle on its continent map, straight from the client (C_Map), where it has it:
-- the guide's name for it (Zones.lua: the map's number decides) -> { cont = continent map id, l, r, t, b } in continent
-- coords (0-1). Without it, zones are learned by walking.
local rects, rectsT = nil, -100
local function contMapOf(id)
  local info, guard = C_Map.GetMapInfo(id), 0
  while info and info.mapType ~= 2 and info.parentMapID and info.parentMapID > 0 and guard < 6 do
    info = C_Map.GetMapInfo(info.parentMapID); guard = guard + 1
  end
  return info and info.mapType == 2 and (info.mapID or nil) or nil
end
local function buildRects()
  local t = {}
  local n = 0
  local function add(info)
    if not (info and info.name and info.mapID and info.mapType == 3) then return end
    local name = ns.Zones.nameOf(info.mapID, info.name)
    if t[name] and (t[name].id == info.mapID or ns.Zones.ID[name] ~= info.mapID) then return end
    local cont = contMapOf(info.mapID)
    if not cont then return end
    local ok, l, r, top, b = pcall(C_Map.GetMapRectOnMap, info.mapID, cont)
    if ok and type(l) == "number" and type(r) == "number" and type(top) == "number" and type(b) == "number" and r > l and b > top then
      if not t[name] then n = n + 1 end
      t[name] = { cont = cont, l = l, r = r, t = top, b = b, id = info.mapID }
    end
  end
  -- roots: the top of the map tree you're on, Azeroth, and the classic continents
  local roots, seen = {}, {}
  local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local guard = 0
  while here and guard < 8 do
    local info = C_Map.GetMapInfo(here)
    if not info or not info.parentMapID or info.parentMapID == 0 then break end
    here = info.parentMapID; guard = guard + 1
  end
  for _, id in ipairs({ here or 947, 947, 946, 1414, 1415 }) do if not seen[id] then seen[id] = true; roots[#roots + 1] = id end end
  for _, root in ipairs(roots) do
    local ok, kids = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
    if ok and type(kids) == "table" then for _, info in ipairs(kids) do add(info) end end
  end
  if ns.db and ns.db.api then ns.db.api.mapRects = n end
  return t, n
end
local function zoneRect(zone)
  if not zone or not (C_Map and C_Map.GetMapRectOnMap and C_Map.GetMapChildrenInfo and C_Map.GetMapInfo) then return nil end
  local now = GetTime()
  -- built once; tried again now and then while the client returns nothing (map data can load late)
  if not rects or (not next(rects) and now - rectsT > 10) then
    rectsT = now
    local ok, t = pcall(buildRects)
    rects = ok and t or {}
  end
  return rects[zone]
end
T.zoneRect = zoneRect
-- a zone's width and height in yards, where the client can place it
function T.zoneSize(zone)
  local rc = zoneRect(zone)
  local size = rc and ns.TravelData and ns.TravelData.size and ns.TravelData.size[rc.cont]
  if size then return (rc.r - rc.l) * size[1], (rc.b - rc.t) * size[2] end
end
-- Is this one of the maps zones are placed on? The flight map is a map of its own on this client: it shows the
-- Eastern Kingdoms as number 1463 while the zones lie on 1415, and a spot on one means nothing on the other.
local rectConts, rectContsOf
local function zoneMap(cont)
  zoneRect("") -- builds the rectangles, if the client has them
  if not rects or not next(rects) then return true end -- zones placed by walking: there is one numbering only
  if rectContsOf ~= rects then
    rectConts, rectContsOf = {}, rects
    for _, r in pairs(rects) do rectConts[r.cont] = true end
  end
  return cont ~= nil and rectConts[cont] or false
end
-- a zone's own map, by name (Core.lua asks when the zone you're in and the map the client picks disagree)
function ns.zoneMapId(name)
  local rc = zoneRect(name)
  if rc and rc.id then return rc.id end
  return N.mapIdFor and N.mapIdFor(name) or nil
end
-- continent position read straight from the client (expensive on 1.x: flips the map; done every few seconds)
local function readContinent()
  if C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo and C_Map.GetPlayerMapPosition then
    local m = C_Map.GetBestMapForUnit("player")
    local info = m and C_Map.GetMapInfo(m)
    local guard = 0
    while info and info.mapType ~= 2 and info.parentMapID and info.parentMapID > 0 and guard < 6 do
      m = info.parentMapID; info = C_Map.GetMapInfo(m); guard = guard + 1
    end
    if info and info.mapType == 2 then
      local p = C_Map.GetPlayerMapPosition(m, "player")
      if p and p.x then return m, p.x, p.y end
    end
    return nil
  end
  if not (SetMapZoom and GetCurrentMapContinent and GetPlayerMapPosition and SetMapToCurrentZone) or mapOpen() then return nil end
  pcall(SetMapToCurrentZone)
  local cont = GetCurrentMapContinent()
  if not cont or cont < 1 then return nil end
  local ok = pcall(SetMapZoom, cont)
  local cx, cy
  if ok then cx, cy = GetPlayerMapPosition("player") end
  pcall(SetMapToCurrentZone)
  if type(cx) == "number" and (cx > 0 or cy > 0) then return cont, cx, cy end
  return nil
end
function M.toCont(zone, x, y)
  local c = store()
  if not c or not x then return nil end
  local rc = zoneRect(zone)
  if rc then return rc.cont, rc.l + (rc.r - rc.l) * x / 100, rc.t + (rc.b - rc.t) * y / 100 end
  local z = c.zones[Z.key(zone)]
  if z then
    local cx, cy = fitXY(z, x, y, 3)
    if cx then return z.cont, cx, cy end
  end
  local cont, ox, sx, oy, sy = sharedFit(zone)
  if cont then return cont, ox + sx * x, oy + sy * y end
  return nil
end
local lastSampleT, lastSample = -100, nil
-- returns { zone, x, y, cont, cx, cy } (cont fields may be nil) or nil
function M.read()
  local now = GetTime()
  -- "no position" is kept for the quarter second as well: in a dungeon that is every reading
  if now - lastT < 0.25 and now >= lastT then return last end
  local loc = ns.readLocation()
  if not loc or not loc.x or loc.instance or not loc.zone or loc.zone == "" then last, lastT = nil, now; return nil end
  local p = { zone = loc.zone, x = loc.x, y = loc.y, cont = loc.cont, mapId = loc.mapId, realZone = loc.realZone }
  local cont, cx, cy = M.toCont(p.zone, p.x, p.y)
  if cont then p.cont, p.cx, p.cy = cont, cx, cy end
  -- A direct continent reading now and then teaches the zone's placement, and covers zones not learned yet.
  -- Not needed, and so not done, where the client itself says where the zone is (its rectangle).
  if not zoneRect(p.zone) and (now - lastDirectT >= 3 or (not cont and now - lastDirectT >= 1)) then
    lastDirectT = now
    local dc, dx, dy = readContinent()
    if dc then
      lastDirect = { cont = dc, cx = dx, cy = dy, zone = p.zone, t = now }
      if not lastSample or lastSample.zone ~= p.zone or math.abs(lastSample.x - p.x) + math.abs(lastSample.y - p.y) > 1 then
        local c = store()
        if c then
          local key = Z.key(p.zone)
          local z = c.zones[key] or { cont = dc, x = {}, y = {} }
          if z.cont ~= dc then z = { cont = dc, x = {}, y = {} } end
          c.zones[key] = z
          addSample(z.x, p.x, dx); addSample(z.y, p.y, dy)
          lastSample = { zone = p.zone, x = p.x, y = p.y }
        end
      end
    end
  end
  if not p.cx and lastDirect and lastDirect.zone == p.zone and now - lastDirect.t < 4 then
    p.cont, p.cx, p.cy = lastDirect.cont, lastDirect.cx, lastDirect.cy
  end
  last, lastT = p, now
  return p
end
function M.contOf(zone)
  local rc = zoneRect(zone)
  if rc then return rc.cont end
  local c = store()
  local z = c and c.zones[Z.key(zone)]
  if z then return z.cont end
  local shared = sharedFit(zone)
  if shared then return shared end
  if GetMapContinents and GetMapZones then
    local conts = { GetMapContinents() }
    for i = 1, #conts do
      for _, z in ipairs({ GetMapZones(i) }) do if z == zone then return i end end
    end
  end
  return nil
end
function M.forget() last, lastT, lastDirectT, quickBaseT = nil, -1, -100, -100 end

-- a quick position for the arrow, many times a second: a full reading (zone, its place on the continent) once a
-- second or when the zone changes, and in between only the zone map position, which costs one call
local quick, quickBase, quickMap = {}, nil, nil
for _, e in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_ENTERING_WORLD" }) do
  ns.on(e, function() quickBaseT = -100 end)
end
local function setQuickCont(x, y)
  local rc = zoneRect(quick.zone)
  if rc then
    quick.cont, quick.cx, quick.cy = rc.cont, rc.l + (rc.r - rc.l) * x / 100, rc.t + (rc.b - rc.t) * y / 100
  else
    local c, cx, cy = M.toCont(quick.zone, x, y)
    if c then quick.cont, quick.cx, quick.cy = c, cx, cy end
  end
end
local function moving()
  if not GetUnitSpeed then return true end
  local s = GetUnitSpeed("player")
  if issecretvalue and issecretvalue(s) then return true end
  return type(s) ~= "number" or s > 0
end
function M.quick()
  -- a client without C_Map positions has no cheap reading: the full one (cached a quarter second) it is
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return M.read() end
  local now = GetTime()
  local full = now - quickBaseT >= 1 or now < quickBaseT
  if full then
    quickBaseT = now
    quickBase = M.read()
    -- the map the reading was taken on (inside a cave that is the zone's map, not the cave's own)
    quickMap = quickBase and quickBase.mapId or nil
    if not quickBase then return nil end
    quick.zone, quick.x, quick.y, quick.realZone = quickBase.zone, quickBase.x, quickBase.y, quickBase.realZone
    quick.cont, quick.cx, quick.cy = quickBase.cont, quickBase.cx, quickBase.cy
  end
  if not quickBase then return nil end
  -- standing still: the last reading holds (the full one above still comes once a second, so a boat or a lift
  -- that moves you is followed too). The full one rounds to a tenth of the zone's map, several yards: beside it always the exact spot,
  -- or the arrow would twitch once a second.
  if quickMap and (full or moving()) then
    local pos = C_Map.GetPlayerMapPosition(quickMap, "player")
    local px, py = pos and pos.x, pos and pos.y
    if issecretvalue and (issecretvalue(px) or issecretvalue(py)) then px, py = nil, nil end
    if type(px) == "number" and type(py) == "number" and (px > 0 or py > 0) then
      local x, y = px * 100, py * 100
      if x ~= quick.x or y ~= quick.y then quick.x, quick.y = x, y; setQuickCont(x, y) end
    end
  end
  return quick
end

-- facing: GetPlayerFacing where the client has it, else the minimap's player arrow model
local arrowModel
function M.facing()
  if GetPlayerFacing then
    local ok, f = pcall(GetPlayerFacing)
    if ok and f then return f end
  end
  if not arrowModel and Minimap and Minimap.GetChildren then
    for _, ch in ipairs({ Minimap:GetChildren() }) do
      if ch and ch.IsObjectType and ch:IsObjectType("Model") and not (ch.GetName and ch:GetName()) then arrowModel = ch; break end
    end
  end
  if arrowModel and arrowModel.GetFacing then return arrowModel:GetFacing() end
  return nil
end

-- ---------- geometry ----------
-- a continent map's real size in yards, from the client (C_Map.GetWorldPosFromMapPos), worked out once per continent.
-- World x runs north and world y west, so the map's width is the change in world y.
local scales = {}
local function contScale(cont)
  local s = scales[cont]
  if s ~= nil then return s or nil end
  scales[cont] = false
  if not (cont and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
  local ok, w, h = pcall(function()
    local _, p0 = C_Map.GetWorldPosFromMapPos(cont, CreateVector2D(0, 0))
    local _, p1 = C_Map.GetWorldPosFromMapPos(cont, CreateVector2D(1, 1))
    if not (p0 and p1 and p0.GetXY and p1.GetXY) then return nil end
    local x0, y0 = p0:GetXY()
    local x1, y1 = p1:GetXY()
    return math.abs(y1 - y0), math.abs(x1 - x0)
  end)
  if ok and type(w) == "number" and type(h) == "number" and w > 100 and h > 100 then scales[cont] = { w = w, h = h } end
  return scales[cont] or nil
end
T.contScale = contScale
local function yards(a, b)
  if not (a and b and a.cx and b.cx) or a.cont ~= b.cont then return nil end
  local sc = contScale(a.cont)
  local dx, dy
  if sc then dx, dy = (b.cx - a.cx) * sc.w, (b.cy - a.cy) * sc.h
  else dx, dy = (b.cx - a.cx) * ASPECT * CONT_H, (b.cy - a.cy) * CONT_H end
  return math.sqrt(dx * dx + dy * dy)
end
T.yards = yards
-- angle from a to b: radians counter-clockwise from north, like GetPlayerFacing
local function heading(a, b)
  if a.cx and b.cx and a.cont == b.cont then
    local sc = contScale(a.cont)
    if sc then return math.atan2(-(b.cx - a.cx) * sc.w, -(b.cy - a.cy) * sc.h) end
  end
  if a.zone == b.zone and a.x and b.x then
    return math.atan2(-(b.x - a.x) * ASPECT, -(b.y - a.y))
  end
  if a.cx and b.cx and a.cont == b.cont then
    return math.atan2(-(b.cx - a.cx) * ASPECT, -(b.cy - a.cy))
  end
  return nil
end
T.heading = heading
-- fill in continent coordinates for a spot given in zone coordinates
local function place(p)
  if not p then return nil end
  if p.zone and p.x and not p.cx then
    local cont, cx, cy = M.toCont(p.zone, p.x, p.y)
    if cont then p.cont, p.cx, p.cy = cont, cx, cy end
  end
  p.cont = p.cont or (p.zone and M.contOf(p.zone))
  return p
end
T.place = place

-- ---------- flight paths ----------
local function short(name) return (tostring(name or "?"):match("^([^,]+)")) end
local function nodeZone(name)
  local z = tostring(name or ""):match(",%s*(.+)$")
  return z
end
local function sameZoneName(a, b)
  if not a or not b then return false end
  a, b = a:lower(), b:lower()
  return a == b or a:find(b, 1, true) == 1 or b:find(a, 1, true) == 1
end
-- every flight path on each continent's map, straight from the client (C_TaxiMap), known to you or not.
-- It says where the towns are, so the dock by a town's flight path can be found before you've ridden its boat.
-- Flying still needs the flight path known (char.taxiKnown). Never shared: it comes from the client.
local mapNodes, mapNodesT = nil, -100
local function buildMapNodes()
  local out, seen, n = {}, {}, 0
  zoneRect("") -- the continents come from the zone rectangles
  local conts = {}
  for _, r in pairs(rects or {}) do conts[r.cont] = true end
  local fac = UnitFactionGroup and UnitFactionGroup("player")
  local FF = Enum and Enum.FlightPathFaction
  local enemy = FF and ((fac == "Alliance" and FF.Horde) or (fac == "Horde" and FF.Alliance)) or nil
  for cont in pairs(conts) do
    local ok, list = pcall(C_TaxiMap.GetTaxiNodesForMap, cont)
    if ok and type(list) == "table" then
      for _, nd in ipairs(list) do
        local pos = nd.position
        local x, y = pos and pos.x, pos and pos.y
        local key = type(nd.name) == "string" and nodeKey(nd.nodeID, nd.name)
        if key and type(x) == "number" and type(y) == "number" and x > 0 and x < 1 and y > 0 and y < 1
          and not seen[key] and (enemy == nil or nd.faction ~= enemy) and not nd.name:find("^zzOLD") then -- (zzOLD: retired)
          seen[key] = true; n = n + 1
          out[#out + 1] = { key = key, name = nd.name, zone = nodeZone(nd.name), cont = cont, cx = x, cy = y }
        end
      end
    end
  end
  if ns.db and ns.db.api then ns.db.api.mapTaxi = n end
  return out
end
local function mapTaxiNodes()
  if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap and C_Map and C_Map.GetMapRectOnMap) then return {} end
  local now = GetTime()
  if not mapNodes or (#mapNodes == 0 and now - mapNodesT > 10) then
    mapNodesT = now
    local ok, t = pcall(buildMapNodes)
    mapNodes = ok and t or {}
  end
  return mapNodes
end
-- every flight path with a known spot: { key, name, zone, x, y, cont, cx, cy }
-- Built when the flight data changes (T.version), not on every use: don't change the list it returns.
T.version = T.version or 0
local nodeList, nodeListV, nodeListMap, nodeListFrom
function T.nodes()
  local c = store()
  if not c then return {} end
  local fromMap = mapTaxiNodes()
  if nodeList and nodeListV == T.version and nodeListMap == fromMap and nodeListFrom == c.taxi.nodes then return nodeList end
  local out = {}
  local have, client = {}, {}
  for _, m in ipairs(fromMap) do client[m.key] = m end
  for key, n in pairs(c.taxi.nodes) do
    local name = tostring(n.name or key)
    -- Versions before 2.14.5 wrote the flight map's own spots over these, on a map no zone lies on. Such a spot is
    -- dropped, and worked out again from where you stood, if you were there.
    if n.cont and not zoneMap(n.cont) then
      n.cont, n.cx, n.cy = nil, nil, nil
      if n.zone and n.x then n.cont, n.cx, n.cy = M.toCont(Z.name(n.zone), n.x, n.y) end
    end
    -- where you stood, else where the client's own map has it, else the fit from the flight map
    local p = { key = key, name = name, zone = n.zone and Z.name(n.zone) or nodeZone(name), x = n.x, y = n.y, cont = n.cont, cx = n.cx, cy = n.cy }
    local m = client[key]
    if n.shared then p.zone, p.x, p.y, p.cx, p.cy = m and m.zone or p.zone, nil, nil, nil, nil end -- (another copy's word comes last, below)
    if m and (n.shared or not (n.zone and n.x and n.cx)) then p.cont, p.cx, p.cy = m.cont, m.cx, m.cy end
    if not p.cx and n.tx and n.cont then
      p.cx, p.cy = fitXY(c.taxi.fit[n.cont], n.tx, n.ty, 0.02)
    end
    if not p.cx and n.shared and n.cx then p.zone, p.x, p.y, p.cont, p.cx, p.cy = n.zone and Z.name(n.zone) or p.zone, n.x, n.y, n.cont, n.cx, n.cy end
    if p.cx and not name:find("^zzOLD") then out[#out + 1] = p; have[key] = true end
  end
  for _, m in ipairs(fromMap) do
    if not have[m.key] then out[#out + 1] = { key = m.key, name = m.name, zone = m.zone, cont = m.cont, cx = m.cx, cy = m.cy, fromMap = true } end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  nodeList, nodeListV, nodeListMap, nodeListFrom = out, T.version, fromMap, c.taxi.nodes
  return out
end
local function recordNode(key, name, here, tx, ty, cont)
  local c = store()
  if not c or not key then return end
  local n = c.taxi.nodes[key] or {}
  c.taxi.nodes[key] = n
  n.name = name or n.name
  if tx then n.tx, n.ty = tx, ty end
  if n.cont and not zoneMap(n.cont) then n.cont, n.cx, n.cy = nil, nil, nil end
  n.cont = n.cont or cont
  if here and here.cx then
    n.zone, n.x, n.y, n.cont, n.cx, n.cy = Z.key(here.zone), here.x, here.y, here.cont, here.cx, here.cy
    n.shared = nil -- seen it ourselves now
    if n.tx then
      c.taxi.fit[n.cont] = c.taxi.fit[n.cont] or { x = {}, y = {} }
      local f = c.taxi.fit[n.cont]
      f.seen = f.seen or {}
      if not f.seen[key] then -- one sample per flight path, so standing at one doesn't skew the fit
        f.seen[key] = true
        addSample(f.x, n.tx, n.cx); addSample(f.y, n.ty, n.cy)
      end
    end
  end
end
-- "New flight path discovered!": the flight master you stand at is one you know now, with no need to open the map
local function onDiscovered(_, a, b)
  local text = ns.plain(type(b) == "string" and b or a)
  if type(text) ~= "string" or not ERR_NEWTAXIPATH or text ~= ERR_NEWTAXIPATH then return end
  local id = ns.Roads and ns.Roads.flightAt(M.read())
  if not id then return end
  if not known()[id] then
    known()[id] = true
    T.version = T.version + 1
    ns.fire("CE_PROGRESS")
  end
end
ns.on("UI_INFO_MESSAGE", onDiscovered)
-- the flight map is open: learn every flight path you know, and where this one is
local function plainV(v) if issecretvalue and issecretvalue(v) then return nil end return v end
-- is this map the continent the zones lie on? (then flight map positions are continent coordinates, no fitting
-- needed; a flight map with a number of its own is fitted like any other picture)
local function isContinent(mapID)
  if not (mapID and C_Map and C_Map.GetMapInfo) then return false end
  local ok, info = pcall(C_Map.GetMapInfo, mapID)
  return ok and type(info) == "table" and info.mapType == 2 and zoneMap(mapID) or false
end
function T.readTaxiMap()
  M.forget()
  local here = M.read()
  local kn = known()
  local cont = here and here.cont
  local count, seen, via = 0, 0, nil
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and GetTaxiMapID then
    local okM, mapID = pcall(GetTaxiMapID)
    mapID = okM and plainV(mapID) or nil
    local okN, list = false, nil
    if mapID then okN, list = pcall(C_TaxiMap.GetAllTaxiNodes, mapID) end
    if okN and type(list) == "table" and #list > 0 then
      via = "C_TaxiMap"
      local direct = isContinent(mapID)
      local CURRENT = Enum and Enum.FlightPathState and Enum.FlightPathState.Current or 0
      local REACHABLE = Enum and Enum.FlightPathState and Enum.FlightPathState.Reachable or 1
      for _, nd in ipairs(list) do
        local name, st = plainV(nd.name), plainV(nd.state)
        local pos = nd.position
        local tx, ty = pos and plainV(pos.x), pos and plainV(pos.y)
        if type(name) == "string" then
          local key = nodeKey(plainV(nd.nodeID), name)
          seen = seen + 1
          if st == CURRENT or st == REACHABLE then kn[key] = true; count = count + 1 end
          recordNode(key, name, st == CURRENT and here or nil, tx, ty, direct and mapID or cont)
          -- the flight map is the continent map: its positions are where the flight paths are
          local n = store().taxi.nodes[key]
          if direct and type(tx) == "number" and type(ty) == "number" and tx > 0 and ty > 0 and not (st == CURRENT and here and here.cx) then
            n.cont, n.cx, n.cy = mapID, tx, ty
          end
        end
      end
    end
  end
  if not via and NumTaxiNodes and TaxiNodeName and TaxiNodeGetType then
    via = "TaxiNodeName"
    for i = 1, (NumTaxiNodes() or 0) do
      local name, kind = TaxiNodeName(i), TaxiNodeGetType(i)
      local tx, ty
      if TaxiNodePosition then tx, ty = TaxiNodePosition(i) end
      if type(name) == "string" then
        seen = seen + 1
        local key = nodeKey(nil, name)
        if kind == "CURRENT" or kind == "REACHABLE" then kn[key] = true; count = count + 1 end
        recordNode(key, name, kind == "CURRENT" and here or nil, tx, ty, cont)
      end
    end
  end
  if count > 0 then
    -- the one you are talking to is yours, whatever the client calls it; and of this continent the guide knows all of them now
    local at = ns.Roads and ns.Roads.flightAt(here)
    if at then kn[at] = true end
    if cont and ns.char then ns.char.taxiMaps = ns.char.taxiMaps or {}; ns.char.taxiMaps[cont] = true end
  end
  T.version = (T.version or 0) + 1
  if ns.db and ns.db.api then ns.db.api.taxiRead = { via = via or false, known = count, shown = seen } end
  return count, seen
end
-- remember where a flight lands, which teaches the map where that flight path is
local flyingTo, wasOnTaxi = nil, false -- flyingTo: { key, name }
local function taxiAt(i)
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and GetTaxiMapID then
    local okM, mapID = pcall(GetTaxiMapID)
    mapID = okM and plainV(mapID) or nil
    local okN, list = false, nil
    if mapID then okN, list = pcall(C_TaxiMap.GetAllTaxiNodes, mapID) end
    if okN and type(list) == "table" then
      for _, nd in ipairs(list) do
        local name = plainV(nd.name)
        if plainV(nd.slotIndex) == i and type(name) == "string" then return { key = nodeKey(plainV(nd.nodeID), name), name = name } end
      end
    end
  end
  if TaxiNodeName then
    local ok, name = pcall(TaxiNodeName, i)
    if ok and type(name) == "string" then return { key = nodeKey(nil, name), name = name } end
  end
  return nil
end
-- The flight you take: where it goes, and, when it is the one the arrow led to, how long the way takes from now on.
local rc, led = {}, {} -- (T.route's last plan, and the one the arrow follows)
local function takesOff(i)
  flyingTo, T.flight = taxiAt(i) or flyingTo, nil
  local ok, fl = pcall(function()
    local plan = led.plan and led.plan.road or led.plan
    local fl = plan and plan.flight
    return fl and flyingTo and ns.Roads.flightId(flyingTo.name) == fl.id and fl or nil
  end)
  if ok and fl then T.flight = { ends = GetTime() + fl.secs, rest = fl.rest } end
end
T.takesOff = takesOff
local function hookTakeTaxi()
  if T.hooked or not TakeTaxiNode then return end
  T.hooked = true
  if hooksecurefunc then
    -- runs after the game's own function and leaves it untouched
    local ok = pcall(hooksecurefunc, "TakeTaxiNode", takesOff)
    if ok then return end
  end
  local orig = TakeTaxiNode
  TakeTaxiNode = function(i, ...)
    takesOff(i)
    return orig(i, ...)
  end
end

-- ---------- docks (learned from rides) ----------
-- A ride teaches where its dock is, by the spot you stood at before it and after it; but many wait at the inn, or stop first in the middle of the town. So
-- where the guide knows the dock, a spot more than DOCKED yards from it is none (up to 2.28.1 the average drifted off the pier).
local DOCKED = 100
local function docked(e, p)
  if not e.x or e.approx then return true end
  local yd = yards(place({ zone = e.zone, x = e.x, y = e.y }), p)
  return not yd or yd <= DOCKED
end
local function endpointPos(e)
  local c = store()
  local d = c and c.docks[e.key]
  if d and d.x then
    local p = place({ zone = Z.name(d.zone), x = d.x, y = d.y })
    if p.cx and docked(e, p) then p.learned = true; return p end
  end
  -- spots other players learned on their rides, two that agree at least, weighted by how many rides each saw
  local rd = c and c.rdocks and c.rdocks[e.key]
  local group = rd and copies(rd, function(r) return { zone = e.key, x = r.x, y = r.y } end)
  if group then
    local W, x, y = 0, 0, 0
    for _, w in ipairs(group) do W, x, y = W + w.r.n, x + w.r.x * w.r.n, y + w.r.y * w.r.n end
    if W > 0 then
      local p = place({ zone = e.zone, x = x / W, y = y / W })
      if p.cx and docked(e, p) then p.learned, p.shared = true, true; return p end
    end
  end
  if e.x then
    local p = place({ zone = e.zone, x = e.x, y = e.y })
    if p.cx then p.approx = e.approx; return p end
  end
  -- not learned and no source spot: the town's flight path is close to its dock
  for _, n in ipairs(T.nodes()) do
    if short(n.name):lower():find(e.town:lower(), 1, true) then
      return { zone = n.zone or e.zone, x = n.x, y = n.y, cont = n.cont, cx = n.cx, cy = n.cy, approx = true }
    end
  end
  return nil
end
local still = nil      -- { p, since }  where you've stood (or a docked boat has) for a while
local lastStill = nil  -- the last spot you stayed at 10+ seconds
local crossing = nil   -- { from, t } after the continent changed under you
local teleportT = -1000
local function noteTeleport() teleportT = GetTime() end
local function learnDock(fromP, toP)
  local c = store()
  if not c then return end
  for _, tr in ipairs(TRANSPORTS) do
    for _, pair in ipairs({ { tr.a, tr.b }, { tr.b, tr.a } }) do
      local e1, e2 = pair[1], pair[2]
      if e1.zone == fromP.zone and e2.zone == toP.zone then
        for _, side in ipairs({ { e1, fromP }, { e2, toP } }) do
          local e, p = side[1], side[2]
          local d = c.docks[e.key]
          if not d or not docked(e, place({ zone = e.zone, x = d.x, y = d.y })) then d = { zone = Z.key(e.zone), n = 0, x = 0, y = 0 } end
          if docked(e, place({ zone = e.zone, x = p.x, y = p.y })) then
            d.x = (d.x * d.n + p.x) / (d.n + 1); d.y = (d.y * d.n + p.y) / (d.n + 1); d.n = d.n + 1
            c.docks[e.key] = d
          end
        end
        T.version = (T.version or 0) + 1
        return true
      end
    end
  end
  return false
end
T.learnDock = learnDock
T.endpointPos = endpointPos
-- Dock spots for the planner, kept until the data behind them changes (T.version). Where the client can't place
-- zones itself they are still being learned as you walk, so there the answer is looked up again now and then.
local docksAt, docksV, docksT, docksFrom = {}, nil, -100, nil
local function dockPos(e)
  local now = GetTime()
  local c = store()
  local from = c and c.docks
  if docksV ~= T.version or docksFrom ~= from or ((not rects or not next(rects)) and (now - docksT > 10 or now < docksT)) then
    docksAt, docksV, docksT, docksFrom = {}, T.version, now, from
  end
  local p = docksAt[e.key]
  if p == nil then
    p = endpointPos(e) or false
    docksAt[e.key] = p
  end
  return p or nil
end
-- called about once a second
function T.tick()
  local now = GetTime()
  local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
  if wasOnTaxi and not onTaxi and flyingTo then
    M.forget()
    local p = M.read()
    if p then recordNode(flyingTo.key, flyingTo.name, p); T.version = (T.version or 0) + 1 end
    flyingTo, T.flight = nil, nil
  end
  wasOnTaxi = onTaxi and true or false
  if onTaxi and ns.Training then ns.Training.leave() end
  if onTaxi or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
    still = nil
    if not onTaxi and N.down() and ns.char and not ns.char.ui.fell then N.fell(T.ghost()) end -- (the client told nobody that you fell)
    return
  end
  local p = M.read()
  if not p then return end
  if ns.Caves then ns.Caves.below(M.quick()) end -- (into a cave or out of it: it has to be seen even while no arrow asks)
  -- walked onto the spot a travel step names: the guide moves on now, not at the next quest event
  if N.arrive then N.arrive(p) end
  if ns.Hearth then ns.Hearth.tick(p) end
  if ns.Training then ns.Training.tick(p) end
  if ns.Flights then ns.Flights.tick(p) end
  local held = N.held()
  local master = T.master(held and held.step)
  if master ~= T.ledTo then T.ledTo = master; if ns.Hearth then ns.Hearth.changed() end end -- (a flight master more or less to click on)
  -- stood still? (a boat waits at its dock, so riders count as standing there)
  if still and still.p.zone == p.zone and math.abs(still.p.x - p.x) < 0.6 and math.abs(still.p.y - p.y) < 0.6 then
    if now - still.since >= 10 then lastStill = { p = still.p, t = now } end
  else
    still = { p = p, since = now }
  end
  local cont = p.cont or M.contOf(p.zone)
  -- crossed to another landmass without a hearthstone, portal or death: a boat ride
  if T.lastCont and cont and cont ~= T.lastCont and now - teleportT > 60 and lastStill and now - lastStill.t < 600 then
    crossing = { from = lastStill.p, t = now }
  end
  if cont then T.lastCont = cont end
  -- the ride ends where you first stand still for a few seconds after crossing
  if crossing and still and still.since > crossing.t and now - still.since >= 5 then
    learnDock(crossing.from, still.p)
    crossing = nil
  elseif crossing and now - crossing.t > 300 then
    crossing = nil
  end
end

-- ---------- routing ----------
-- yards a second on the ground: a mount from 40 for who can ride (Riding.lua; where the client doesn't tell, everybody), else a Shaman's Ghost
-- Wolf and a Druid's Travel Form
local function walkSpeed()
  local L = UnitLevel and UnitLevel("player") or 1
  if L >= 40 and not (ns.Riding and ns.Riding.can() == false) then return 11.2 end
  local _, class = nil, nil
  if UnitClass then _, class = UnitClass("player") end
  if (class == "SHAMAN" and L >= 20) or (class == "DRUID" and L >= 30) then return 9.8 end
  return 7
end
T.walkSpeed = walkSpeed
-- Your spirit, on the way back to your corpse. It runs a quarter faster than you on foot, a Night Elf's three quarters (the game's tables, build
-- 1.60.1); the client's own number for it comes first.
local function ghost()
  local v
  if UnitIsGhost then v = UnitIsGhost("player")
  else v = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") and not (UnitIsDead and UnitIsDead("player")) end
  return ns.plain(v) and true or false
end
T.ghost = ghost
function T.pace()
  if not ghost() then return walkSpeed() end
  local ok, _, run = pcall(GetUnitSpeed or error, "player")
  run = ok and tonumber(ns.plain(run)) or nil
  if run and run > 7 and run < 30 then return run end
  local _, race = nil, nil
  if UnitRace then _, race = UnitRace("player") end
  return race == "NightElf" and 12.25 or 8.75
end
-- A walk is longer than the straight line: by a quarter or so inside a zone, by half between two (the middle of
-- 800 walks ForeverDB measured over the terrain: 1.28 and 1.50).
local function walked(p, q)
  local d = yards(p, q)
  return d and d * ((p.zone and p.zone == q.zone) and 1.28 or 1.5)
end
-- the closest flight path you know that you can walk to from p (same landmass), and how far it is
local function nearestKnown(p, nodes, kn)
  if not p.cx then return nil end
  local best, bd
  for i = 1, #nodes do
    local n = nodes[i]
    if kn[n.key] and n.cont == p.cont and walkable(p.zone, n.zone) then
      local d = walked(p, n)
      if d and (not bd or d < bd) then best, bd = n, d end
    end
  end
  return best, bd
end
-- quickest way between two spots on one landmass: walk, or fly between known flight paths (A by u, B by v).
-- Returns seconds, "walk" or "fly", and the two flight paths. Makes no tables: the planner asks it for every
-- pair of spots.
local function legTime(u, v, ws, A, dA, B, dB)
  if not (u.cx and v.cx) or u.cont ~= v.cont then return nil end
  local t, kind
  if walkable(u.zone, v.zone) then t, kind = walked(u, v) / ws, "walk" end
  if A and B and A ~= B then
    local ft = dA / ws + yards(A, B) * FLY_DETOUR / FLY_SPEED + FLY_OVERHEAD + dB / ws
    if not t or ft < t * 0.9 then return ft, "fly", A, B end
  end
  return t, kind
end
local function leg(u, v, nodes)
  local kn, ws = known(), walkSpeed()
  local A, dA = nearestKnown(u, nodes, kn)
  local B, dB = nearestKnown(v, nodes, kn)
  local t, kind, from, to = legTime(u, v, ws, A, dA, B, dB)
  if not t then return nil end
  return { t = t, kind = kind, from = from, to = to }
end
T.leg = leg
local function faction() return UnitFactionGroup and UnitFactionGroup("player") end
-- plan: { target = spot to point at, text = what to do, kind, approx }
function T.plan(dest)
  local here = M.read()
  if not here then return nil end
  dest = place({ zone = dest.zone, x = dest.x, y = dest.y, npc = dest.npc, under = type(dest.under) == "string" and dest.under or nil }) -- (in a cave: Caves.lua)
  if not dest.zone then return nil end
  -- over the roads, flights and ships there really are (Roads.lua); the rest of this is for where that can't tell
  local way = ns.Roads and ns.Roads.plan(here, dest)
  if way then return way end
  -- same zone: straight there
  if dest.zone == here.zone and dest.x and walkable(here.zone, dest.zone) then
    local nodes = T.nodes()
    local l = dest.cx and here.cx and leg(here, dest, nodes)
    if not l or l.kind == "walk" then return { target = dest, kind = "walk" } end
  end
  local hc = here.cont or M.contOf(here.zone)
  local dc = dest.cont
  here.cont = hc
  local nodes = T.nodes()
  -- the graph: you, the destination, and every usable dock
  local pts = { here, dest }
  local fac = faction()
  for _, tr in ipairs(TRANSPORTS) do tr.a.idx, tr.b.idx = nil, nil end
  for _, tr in ipairs(TRANSPORTS) do
    if tr.faction == "Both" or tr.faction == fac then
      local pa, pb = dockPos(tr.a), dockPos(tr.b)
      if pa then pa.endpoint = tr.a; tr.a.idx = #pts + 1; pts[#pts + 1] = pa end
      if pb then pb.endpoint = tr.b; tr.b.idx = #pts + 1; pts[#pts + 1] = pb end
    end
  end
  local n = #pts
  local dist, prev, how, done = {}, {}, {}, {}
  for i = 1, n do dist[i] = math.huge end
  dist[1] = 0
  -- each spot's nearest known flight path is found once, not once for every pair it is part of
  local kn, ws = known(), walkSpeed()
  local nearN, nearD, nearDone = {}, {}, {}
  local function edge(i, j)
    local a, b = pts[i], pts[j]
    if j == 2 and not b.cx then
      -- destination spot unknown (zone not learned yet): any dock in its zone gets you there
      if a.cont and a.cont == b.cont and a.zone == b.zone then return 0, "walk" end
      return nil
    end
    if not nearDone[i] then nearDone[i] = true; nearN[i], nearD[i] = nearestKnown(a, nodes, kn) end
    if not nearDone[j] then nearDone[j] = true; nearN[j], nearD[j] = nearestKnown(b, nodes, kn) end
    return legTime(a, b, ws, nearN[i], nearD[i], nearN[j], nearD[j])
  end
  for _ = 1, n do
    local u, best = nil, math.huge
    for i = 1, n do if not done[i] and dist[i] < best then u, best = i, dist[i] end end
    if not u or u == 2 then break end
    done[u] = true
    for v = 1, n do
      if not done[v] and v ~= u then
        local t, kind, from, to = edge(u, v)
        if t and dist[u] + t < dist[v] then
          dist[v], prev[v], how[v] = dist[u] + t, u, { t = t, kind = kind, from = from, to = to }
        end
      end
    end
    local e = pts[u].endpoint
    local other = e and e.other.idx
    local ride = e and e.tr.secs or RIDE
    if other and not done[other] and dist[u] + ride < dist[other] then
      dist[other], prev[other], how[other] = dist[u] + ride, u, { kind = "ride", tr = e.tr, from = e, to = e.other }
    end
  end
  if dist[2] == math.huge then
    -- no route: other landmass with no known dock, or a zone not learned yet
    if dest.cx and here.cx and dest.cont == here.cont then return { target = dest, kind = "walk" } end
    return { kind = "none", text = "Travel to " .. dest.zone }
  end
  -- walk the path back to its first step
  local path = { 2 }
  while prev[path[1]] do table.insert(path, 1, prev[path[1]]) end
  local firstTo, l = path[2], how[path[2]]
  local plan = { eta = dist[2] }
  -- what comes after the first ride or flight, so you can see the whole way
  local function after(k)
    for i = k, #path do
      local h = how[path[i]]
      if h.kind == "ride" then return ", then the " .. h.tr.kind .. " to " .. h.to.town end
      if h.kind == "fly" then return ", then fly to " .. short(h.to.name) end
    end
    return ""
  end
  if l.kind == "fly" then
    plan.kind, plan.target = "fly", l.from
    local d = yards(here, l.from)
    if d and d < NEAR then plan.text = "Take the flight to " .. short(l.to.name) .. after(3)
    else plan.text = "Flight path at " .. short(l.from.name) .. ", fly to " .. short(l.to.name) .. after(3) end
  elseif l.kind == "ride" then
    -- you're at a dock: the ride is the first step
    plan.kind, plan.target = "ride", pts[path[1]]
    plan.text = "Take the " .. l.tr.kind .. " to " .. l.to.town .. after(3)
  else
    plan.kind, plan.target = "walk", pts[firstTo]
    local e = pts[firstTo].endpoint
    local ride = how[path[3] or 0]
    if e and ride and ride.kind == "ride" then
      local d = yards(here, pts[firstTo])
      plan.kind = "dock"
      plan.text = ((d and d < NEAR) and ("Wait for the " .. ride.tr.kind .. " to " .. ride.to.town)
        or ("The " .. ride.tr.kind .. " at " .. e.town .. " to " .. ride.to.town)) .. after(4)
      plan.approx = pts[firstTo].approx
    end
  end
  return plan
end

-- ---------- places with one way in ----------
-- Some places are walled in, and the straight line to whoever stands inside ends at the wall. The arrow leads to
-- the way in first and on from there, and out the same way. x, y: the way in; the lists: the place itself, circles on
-- its zone's map (x, y, how many map units from there). Dalaran: the way in is the owner's (2026-12-15). The first circle
-- holds everyone ForeverDB has inside the city, the second the terrace round the citadel with the skycutters' dock and the
-- portal to Stormwind (missing up to 2.22.0: who stood beside the portal was led out by the city's gate). They leave
-- out the archmage's image and the sewer gate on the lake shore and the summoners and elementals outside the walls.
local DOORS = {
  { name = "the City of Dalaran", zone = "Alterac Mountains", x = 20.2, y = 79, { 16.5, 66, 7.9 }, { 14.2, 56.6, 3.7 } },
}
T.DOORS = DOORS
-- in map units across: a zone's map is three wide and two high, so a unit down is two thirds of one across
local function across(x1, y1, x2, y2)
  local dx, dy = x1 - x2, (y1 - y2) * 2 / 3
  return math.sqrt(dx * dx + dy * dy)
end
-- how deep behind its walls a spot lies, in map units (outside: less than nothing)
local function depth(d, x, y)
  local deep = -math.huge
  for _, c in ipairs(d) do deep = math.max(deep, c[3] - across(x, y, c[1], c[2])) end
  return deep
end
-- the walled place, or the cave (Caves.lua), a spot lies in, or nil
function T.doorTo(p)
  if not p or not p.x then return nil end
  if p.under then return ns.Caves and ns.Caves.of(p) end
  for _, d in ipairs(DOORS) do
    if p.zone == d.zone and depth(d, p.x, p.y) >= 0 then return d end
  end
end
-- Are you inside? By where you stand, or because you came through the door and haven't gone far since.
local function inside(d, here)
  if d.links then return ns.Caves.at(here) == d end
  if not here or here.zone ~= d.zone or not here.x then d.passed = nil; return false end
  if across(here.x, here.y, d.x, d.y) <= 1.5 then d.passed = true end
  local deep = depth(d, here.x, here.y)
  if deep < -4 then d.passed = nil end
  return d.passed or deep >= 0
end
-- The place whose door you have to go out by first, on the way to somewhere outside. Its walls end a little before the door: you are out
-- once you have been there, and stay it unless you go far back in (so the arrow doesn't swing between the door and what comes next).
local function wayOut(here)
  for _, d in ipairs(DOORS) do
    local deep = here and here.x and here.zone == d.zone and depth(d, here.x, here.y) or nil
    if not deep or deep < -4 then d.out = nil
    elseif across(here.x, here.y, d.x, d.y) <= 0.8 then d.out = "gone"
    elseif deep >= (d.out == "gone" and 3 or 0) then d.out = "to" end
    if d.out == "to" then return d end
  end
end
-- where to go first for a spot: the way in, when it lies behind one and you are outside; else the spot
function T.stop(p, here)
  local d = T.doorTo(p)
  if not d or inside(d, here or M.read()) then return p end
  local w = d.links and d[1] -- (a cave: where its way in begins)
  return { zone = d.zone, x = w and w[1] or d.x, y = w and w[2] or d.y, door = d }
end
-- are you in the place a step is in: the same walled place, or else the same zone
function T.sameplace(p, loc)
  loc = loc or M.read()
  if not p or not loc or not p.zone or loc.zone ~= p.zone then return false end
  local d = T.doorTo(p)
  return not d or inside(d, loc)
end

-- ---------- the arrow's question: which way, how far, what to do ----------
-- "When dead the arrow should route the player to their corpse" (the owner, 2026-12-29): a ghost's arrow leads there on foot, whatever the step
-- is, and back to the step once you are alive again. Where it lies: where you fell (ui.fell, Nav.lua), or where the game's own maps mark it, when
-- nobody saw you fall or the mark stays somewhere else (it is asked for until both say the same: it isn't always there at once, and may still be
-- the last death's). Who fell in a dungeon comes back to life by going in: there it is the door, the nearest to the mark, or else to you.
-- Elsewhere in an instance (a battleground) no ghost runs back.
local corpse, asked, sure, apart, ofDeath = nil, -10, false, 0, nil
local function marked(map) -- the game's mark on one of its maps, in percent
  local f = C_DeathInfo and C_DeathInfo.GetCorpseMapPosition
  if not (f and map) then return nil end
  local ok, p = pcall(f, map)
  if not ok or type(p) ~= "table" then return nil end
  local x, y
  if p.GetXY then x, y = p:GetXY() else x, y = p.x, p.y end
  x, y = tonumber(ns.plain(x)), tonumber(ns.plain(y))
  if x and y and x > 0 and y > 0 and x < 1 and y < 1 then return x * 100, y * 100 end
end
local function markedIn(zone) -- ... in percent of a zone: on its own map, or (where the corpse lies outside of it) by the continent's
  local x, y = marked(ns.zoneMapId(zone))
  local rc = not x and T.zoneRect(zone)
  if rc then
    x, y = marked(rc.cont)
    if x then x, y = (x / 100 - rc.l) / (rc.r - rc.l) * 100, (y / 100 - rc.t) / (rc.b - rc.t) * 100 end
  end
  return x and { zone = zone, x = x, y = y } or nil
end
function T.soul() return ghost() and not (IsInInstance and IsInInstance()) end
function T.corpse(here)
  if not T.soul() then return nil end
  local now, fell = GetTime(), ns.char and ns.char.ui.fell or false
  if fell ~= ofDeath then corpse, asked, sure, apart, ofDeath = nil, -10, false, 0, fell end -- (another death)
  if sure or now - asked < 2 and now >= asked then return corpse end
  asked, fell = now, fell or {}
  local zone = not fell.inst and fell.zone and ns.Zones.name(fell.zone) or nil
  local mark = zone and markedIn(zone) or here and here.zone and markedIn(here.zone) or nil
  local door = fell.inst and ns.Runs and ns.Runs.door(fell.inst, mark)
  local new = mark
  if door then new, sure = { zone = door.zone, x = door.x, y = door.y }, mark ~= nil
  elseif zone and fell.x then
    local was = { zone = zone, x = fell.x, y = fell.y, under = fell.under }
    local yd = mark and yards(place(was), place(mark))
    if not mark or yd and yd <= 30 then new, sure = was, mark ~= nil
    else
      apart = apart + 1
      if apart <= 3 then new = was end
    end
  end
  if new and not (corpse and corpse.zone == new.zone and corpse.x == new.x and corpse.y == new.y) then new.corpse = true; corpse = new end
  return corpse
end
-- ---------- the nearest of a quest's places ----------
-- A quest with one part that is done here and there in a zone (WorkSpots.lua: where players did it): a step has one spot, and once you are among
-- the places the arrow takes the nearest. (Beside a sleeping peon it led 282 yards back to another one: the owner, 2026-12-30.) From farther
-- away the step's own spot holds, and in a cave the cave's. One place holds until another is clearly nearer, so the arrow never jumps to and fro.
local AMONG, LEAVE, NEARER, CLEAR = 150, 300, 20, 0.7 -- yards to be among them, and to have left them; a new one is so many yards nearer, and at most so far
local spotsOf, amid = {}, nil -- quest and zone -> its places; amid: { step, zone, place }
local function workSpots(st, zone)
  local rows = ns.WorkSpots
  local row = rows and (rows[st.qk or 0] or rows[st.id or 0])
  if not row then return nil end
  local key = tostring(st.qk or st.id) .. "|" .. zone
  local l = spotsOf[key]
  if l == nil then
    l = false
    for z, list in row:gmatch("(%d+):([^;]+)") do
      if ns.WorkZones[tonumber(z)] == zone then
        l = {}
        for x, y in list:gmatch("([%d.]+),([%d.]+)") do l[#l + 1] = { zone = zone, x = tonumber(x), y = tonumber(y) } end
      end
    end
    spotsOf[key] = l
  end
  return l or nil
end
function T.forgetAmong() amid = nil end
function T.among(st, p, here)
  if not (p and st.a == "do" and p.x and not p.under and not p.tool and here and here.x and here.zone == p.zone) then return p end
  local l = workSpots(st, p.zone)
  if not l then return p end
  if amid and (amid.st ~= st or amid.zone ~= p.zone) then amid = nil end
  local me = place({ zone = here.zone, x = here.x, y = here.y })
  local function far(s) return yards(me, place(s)) or ns.Roads and ns.Roads.yards(here, s) or math.huge end
  local best, least = nil, far(p)
  for _, s in ipairs(l) do local yd = far(s); if yd < least then best, least = s, yd end end
  if amid then
    local now = amid.at and far(amid.at) or far(p)
    if now > LEAVE and least > LEAVE then amid = nil; return p end
    if not (least < now - NEARER and least < now * CLEAR) then best = amid.at end
  elseif least > AMONG then return p end
  amid = { st = st, zone = p.zone, at = best }
  if not best then return p end
  local out = {}
  for k, v in pairs(p) do out[k] = v end
  out.x, out.y, out.real = best.x, best.y, nil
  return out
end
-- The plan for a step is kept while nothing it depends on changes: the same step, the same flight and dock data
-- (T.version), the same zone, and you within a few yards of where it was made. So standing still never plans
-- again, running plans at most every couple of seconds, and it is looked at afresh every half minute anyway. Each step has its own (the last PLANS
-- asked for): the search for a flight master on the way, the trainer's and a tooltip ask for other steps than the arrow's in between.
local REPLAN_MOVE = 0.3   -- zone map units: a few yards
local REPLAN_EVERY = 2    -- seconds
local REPLAN_ANYWAY = 30
local PLANS = 6
local plans = {} -- the newest first
local function planOf(step)
  for i = 1, #plans do
    if plans[i].step == step then
      if i > 1 then table.insert(plans, 1, table.remove(plans, i)) end
      return plans[1]
    end
  end
end
-- Which way the arrow takes is settled by the planner, who measures walks by the straight line (Roads.lua); on the way itself (Ways.lua) they come
-- out longer or shorter. So that the arrow doesn't turn back and forth between two ways, each looking better from where the other one leads: the one
-- you are on holds until another saves STAY seconds against what is really left of it, and one you have left counts what it was known to take.
-- Every change of mind on the way to one spot makes the next one twice as dear. After a ride, a portal or a graveyard it is all looked at afresh,
-- and when nobody has asked for the way to that spot for MINDED seconds.
local STAY, MINDED = 10, 300
-- for each spot (the newest first): road = the plan it is, t = when it was asked for, stay, and took: by the end of a walk
-- { secs = the whole way's from there, cont, cx, cy = where, t = when }
local minds = {}
local function mindOf(spot)
  local now, m = GetTime(), nil
  for i = #minds, 1, -1 do
    local o = minds[i]
    if o.spot == spot or now - o.t > MINDED or now < o.t then
      table.remove(minds, i)
      if o.spot == spot and now >= o.t and now - o.t <= MINDED then m = o end
    end
  end
  m = m or { spot = spot, took = {}, stay = STAY }
  table.insert(minds, 1, m)
  minds[PLANS + 1] = nil
  m.t = now
  return m
end
local function endOf(plan)
  local g = plan and plan.kind ~= "cast" and (plan.walk and plan.walk.to or plan.target)
  if not (g and (g.cx or g.x)) then return nil end
  return g.cx and string.format("%s:%.5f:%.5f", g.cont, g.cx, g.cy) or string.format("%s:%.2f:%.2f", g.zone or "?", g.x, g.y)
end
local function holds(m, new, here)
  local old, took = m.road, m.took
  local a, b = endOf(old), endOf(new)
  local had, other = a and took[a], b and took[b]
  if not (had and b and a ~= b and here and here.cx and had.cont == here.cont) then return false end
  if old.saves and not new.saves then return false end -- (a dangerous way that isn't worth it any more)
  -- (as far as you have come since it was measured, it may have become shorter)
  local function now(t)
    local yd = yards({ cont = t.cont, cx = t.cx, cy = t.cy }, here)
    return t.secs - (yd or 0) / walkSpeed()
  end
  local secs = new.eta or 0
  if other and other.cont == here.cont then secs = math.max(secs, now(other)) end
  return secs + m.stay > now(had)
end
-- faster than anybody runs: carried off since that was measured
local function carried(had, here)
  if not (had and here and here.cx) then return false end
  return had.cont ~= here.cont or (yards({ cont = had.cont, cx = had.cx, cy = had.cy }, here) or 0) > 60 + 25 * math.max(1, GetTime() - had.t)
end
function T.forgetRoute()
  for i = #plans, 1, -1 do plans[i].step, plans[i] = nil, nil end
end
ns.on("CE_NAV", T.forgetRoute) -- the step, or what the collector knows about its spot, may have changed
ns.on("CE_PROGRESS", T.forgetRoute) -- a part of the step's quest may be done, and the next one is elsewhere
-- Is it somebody you go to: a giver, a taker, a trainer, an innkeeper, a flight master? (Not a place, a mailbox, a board or a crate.)
local function person(step, p)
  if step.corpse or step.box or step.a == "go" and not (step.path or step.home) then return nil end
  return step.a == "fly" or p.npc ~= nil and (p.npcId ~= nil or not N.thing(step)) or nil
end
function T.route(step, here)
  local now = GetTime()
  local hz, hx, hy = nil, nil, nil
  if here then hz, hx, hy = here.zone, here.x, here.y end
  local cave, below = nil, nil
  if ns.Caves then cave, below = ns.Caves.at(here) end
  rc = planOf(step)
  if not rc then
    rc = { step = step }
    table.insert(plans, 1, rc)
    plans[PLANS + 1] = nil
  end
  if rc.t and rc.version == T.version and rc.zone == hz and rc.under == cave and rc.below == below then
    local age = now - rc.t
    if age >= 0 and age < REPLAN_ANYWAY then
      if age < REPLAN_EVERY then return rc.plan, rc.msg end
      if hx == rc.x and hy == rc.y then return rc.plan, rc.msg end
      if hx and rc.x and math.abs(hx - rc.x) + math.abs(hy - rc.y) < REPLAN_MOVE then return rc.plan, rc.msg end
    end
  end
  local whole = step.corpse and step or N.place(step)
  if not step.corpse and not cave then whole = T.among(step, whole, here) end
  local p = whole and T.stop(whole, here)
  rc.who = whole and person(step, whole)
  rc.step, rc.version, rc.zone, rc.x, rc.y, rc.t, rc.under, rc.below, rc.cave, rc.deep, rc.took = step, T.version, hz, hx, hy, now, cave, below, nil, nil, nil
  rc.plan, rc.msg = nil, p and (p.zone and ("Travel to " .. p.zone) or p.use and ("Use the " .. p.use)) or nil
  if not p or not p.zone then return nil, rc.msg end
  if cave and T.doorTo(p) == cave then -- (you are in the cave it lies in: by the cave's own way)
    rc.cave, rc.plan = cave, { kind = "walk", legs = {}, target = place(p), rest = 0, eta = ns.Caves.deep(cave, p, true) }
    return rc.plan, rc.msg
  end
  local ok, plan
  if step.corpse then -- (nothing carries a ghost: on foot, and no creature sees it)
    local to = place({ zone = p.zone, x = p.x, y = p.y, under = p.under })
    local yd = here and (yards(here, to) or ns.Roads and ns.Roads.yards(here, to)) or 0
    ok, plan = true, { kind = "walk", legs = {}, target = to, rest = 0, eta = yd * 1.28 / T.pace() }
  else ok, plan = pcall(T.plan, p) end
  if not ok then ns.fail("travel", plan); plan = nil end
  -- (the same step, to the same spot, knowing the same flight paths: the way you are on)
  local for_ = p.zone .. ":" .. tostring(p.x or p.cx) .. ":" .. tostring(p.y or p.cy) .. ":" .. T.version
  local m = mindOf(for_)
  local on, to = endOf(m.road), endOf(plan)
  if on and carried(m.took[on], here) then m.took, m.stay, m.road, on = {}, STAY, nil, nil end
  if on and to and on ~= to then
    if holds(m, plan, here) then plan = m.road else m.stay = m.stay * 2 end
  end
  m.road, rc.took = plan, m.took
  if plan and p.door and p.door.links then -- (a cave's own ways come afterwards: Caves.lua)
    plan.text, rc.deep = plan.text or ("The way into " .. p.door.name), ns.Caves.deep(p.door, whole)
  elseif plan and p.door then
    plan.text = plan.text or ("The way into " .. p.door.name)
    if plan.kind == "walk" and plan.rest == 0 or plan.walk and plan.walk.rest == 0 then plan.walk = { to = place(whole), rest = 0, text = plan.text } end -- (and on through its streets)
  elseif plan and plan.target then
    -- a dock or a portal inside a walled place, and you are outside: in by its door; standing inside, with somewhere outside to go: out by it
    local into = T.doorTo(plan.target)
    if below then rc.cave = cave end
    local door = below and cave or into and not inside(into, here) and into or not into and wayOut(here) or nil
    if door then
      plan = { kind = "walk", eta = plan.eta, legs = plan.legs, target = place({ zone = door.zone, x = door.x, y = door.y }),
        rest = plan.eta, text = not below and plan.text or ("The way " .. (into and not below and "into " or "out of ") .. door.name), risk = plan.risk, through = plan.through, guards = plan.guards, flight = plan.flight,
        walk = plan.walk or { to = plan.target, rest = plan.rest or 0, text = plan.text },
        saves = plan.saves, spares = plan.spares, deaths = plan.deaths, to = plan.to, pass = plan.pass }
    end
  end
  -- your Hearthstone, a recall or a teleport first, where that is quicker (Hearth.lua)
  if ns.Hearth and not step.corpse then
    local ok2, cast = pcall(function()
      if here then return ns.Hearth.over(plan, here, p) end
      return not plan and ns.Hearth.inside(step, p) or nil
    end)
    if ok2 then plan = cast or plan else ns.fail("hearth", cast) end
  end
  rc.plan = plan
  T.plans = (T.plans or 0) + 1
  return plan, rc.msg
end
-- the number of the flight path whose flight master the arrow leads to for this step: to fly with him, or to get his path (Assist.lua)
function T.master(step)
  if not step or N.down() or UnitOnTaxi and UnitOnTaxi("player") then return nil end
  local known = planOf(step)
  local plan = known and known.plan or nil
  if plan and plan.kind == "cast" then plan = ns.Hearth.declined(plan, M.quick()) and plan.road or nil end -- (your Hearthstone first: nobody to talk to)
  if plan and plan.flight then return plan.flight.from end
  if known and known.plan and not plan then return nil end
  if step.a == "fly" then return step.master end
  if step.path and ns.Roads then ns.Roads.pathAt(step); return step.pathId end
  return nil
end
-- On a ship that has left its dock the arrow must not point back to it, as it did until the loading screen. The client doesn't say that you are on one, but
-- it shows: near the dock your way leads to, you are carried off faster than you run (by the client's own number for that), twice in a row. Walking along
-- the pier and away again, waiting, missing the ship and swimming are none of that. Then the arrow's line says where you are, without a direction (nobody
-- knows how long it takes). It ends at the loading screen, in the water, dead, on a flight, and where you are carried no more: at once at a dock, elsewhere
-- after a while (on deck you may walk against the way it goes).
local LOOKED, FASTER, TOOFAST, ANY = 1.2, 2, 60, 17 -- seconds between two looks (a position is read anew once a second); yards a second above your own; no ship goes that fast; what counts as yours where the client doesn't tell
local ATDOCK, DOCKS, CALM = 80, 100, 8               -- yards from the dock: that ship may be yours; from any dock: it has landed; looks without being carried
local sea = {} -- spot, t = the last look; own = the fastest you have run since; kind, to = the ship of the dock you are at; sure = looks you were carried; on = its line; calm
local function ownSpeed()
  local ok, v = pcall(GetUnitSpeed or error, "player")
  v = ok and tonumber(ns.plain(v)) or ANY
  return v < ANY and v or ANY
end
local function ashore() sea = {} end
function T.aboard(here)
  if not (here and ns.Roads) then return sea.on end
  if N.down() or IsSwimming and ns.plain(IsSwimming()) then ashore(); return nil end
  local now, v = GetTime(), ownSpeed()
  if v > (sea.own or 0) then sea.own = v end
  local secs = sea.t and now - sea.t
  if secs and secs >= 0 and secs < LOOKED then return sea.on end
  local went = secs and secs > 0 and secs < 5 and ns.Roads.yards(sea.spot, here)
  local own = sea.own
  sea.spot, sea.t, sea.own = { zone = here.zone, x = here.x, y = here.y, cont = here.cont, cx = here.cx, cy = here.cy }, now, v
  if not sea.on then
    local plan = led.plan and led.plan.kind == "cast" and led.plan.road or led.plan
    local dock, kind, to = ns.Roads.ship(plan)
    if dock and (ns.Roads.yards(here, dock) or ATDOCK) < ATDOCK then sea.kind, sea.to, sea.near = kind, to, now
    elseif sea.near and now - sea.near > 20 then sea.kind, sea.near = nil, nil end
  end
  if not (went and sea.kind) or went > TOOFAST * secs then sea.sure = 0; return sea.on end
  if went > (own + FASTER) * secs then
    sea.sure, sea.calm = (sea.sure or 0) + 1, 0
    if sea.sure >= 2 and not sea.on then sea.on = "On the " .. sea.kind .. (sea.to and " to " .. sea.to or "") end
  else
    sea.sure, sea.calm = 0, (sea.calm or 0) + 1
    if sea.on and (sea.calm >= CALM or sea.calm >= 2 and ns.Roads.atDock(here, DOCKS)) then ashore() end
  end
  return sea.on
end
ns.on("PLAYER_ENTERING_WORLD", ashore)
-- the arrow's aim: heading (radians from north, like GetPlayerFacing, not yet turned by your facing), yards,
-- and a line of advice; where the way begins with a cast, only that line and the spell's picture (or true). Cheap enough for many times a second: the plan is kept, the position is M.quick, and the
-- sums are only done again when you have moved. The fifth: how many seconds the whole way takes from here, flights, boats and their waits included.
-- On foot it goes by a spot on the way there (Ways.lua), and the yards are the ones to walk. The sixth: does somebody stand at the end of these
-- yards, whom your step is about or who flies you on (for the arrow's golden border)?
local aimPlan, aimGoal, aimWX, aimWY, aimX, aimY, aimZone, aimH, aimYd, aimSecs, aimWho
local function nextCorner(here, target, pass, only)
  if not ns.Ways then return nil end
  local ok, way, known = pcall(ns.Ways.aim, here, target, pass, only)
  if ok then return way, known end
  ns.Ways.failed(way) -- (on this trip the arrow points straight from now on)
end
-- The walking map needn't have every way out of a corner that is shut off from its zone (Roads.lua: R.corner), and then its way begins beyond the rock and goes
-- round by other zones. Is this such a way, longer than the walk that was planned by as much as a zone is wide?
-- (Dalaran is such a corner as well: out by its gate and round its wall is up to 700 yards more than planned, and right.)
local ZONEROUND = 2000
local function wayRound(here, plan, goal, rest, way)
  local R = ns.Roads
  if not (R and plan.eta and (R.corner(here) or R.corner(goal))) then return false end
  local yd = yards(here, place(way)) or R.yards(here, way)
  return yd ~= nil and yd + way.left > math.max(0, plan.eta - (rest or 0)) * T.pace() + ZONEROUND
end
function T.aim(step)
  if UnitOnTaxi and UnitOnTaxi("player") then
    ashore()
    return nil, nil, "In flight", nil, T.flight and math.max(0, T.flight.ends - GetTime()) + T.flight.rest or nil
  end
  local here = M.quick()
  if T.soul() then step = T.corpse(here) end
  if not step then return nil end
  -- (the guide knows only the area it is done in, and you are in there: the words stay, as in flight: Areas.lua)
  local hush = ns.Areas and ns.Areas.hush(step, here)
  if hush then return nil, nil, hush end
  local plan, msg = T.route(step, here)
  led = rc
  local ship = T.aboard(here)
  if ship then return nil, nil, ship end
  local text = plan and plan.text
  if plan and plan.kind == "cast" then
    if not ns.Hearth.declined(plan, here) then return nil, nil, text, plan.icon or true, plan.eta end
    plan, text = plan.road, plan.roadText
  end
  if not plan or not here then return nil, nil, msg end
  if not plan.target then return nil, nil, text end
  -- the whole walk's way, where it is known (while it is looked for the arrow points at the first place on it), else to that place
  local way, known, goal, rest = nil, nil, plan.target, plan.rest
  local cave = rc.cave
  if cave then -- (its own way, to a spot in it or out; the map knows only the ground above)
    way, known = ns.Caves.aim(cave, here, goal.under and goal or nil), true
  elseif plan.walk then
    way, known = nextCorner(here, plan.walk.to, plan.pass)
    if known == true then goal, rest, text = plan.walk.to, plan.walk.rest, plan.walk.text end
  end
  if known ~= true then
    way, known = nextCorner(here, goal, plan.pass, known == "looking")
  end
  if way and not cave and wayRound(here, plan, goal, rest, way) then -- (straight to the pass then; from the other side by the map's way up to it)
    way, known, goal, rest, text = nil, nil, plan.target, plan.rest, plan.text
    if not ns.Roads.corner(here) then
      way = nextCorner(here, goal, plan.pass)
      if way and wayRound(here, plan, goal, rest, way) then way = nil end
    end
  end
  if way and way.lift then text = "Take the lift" elseif way and way.say then text = way.say elseif way and not text then
    -- (into a cave or out of it: Caves.lua)
    local down = not cave and ns.Caves and ns.Caves.below(here)
    local name = type(goal.under) == "string" and goal.under or nil
    if name and not down then text = "The way into " .. name elseif down and not name then text = "The way out of " .. down.name
    elseif way.round then text = "The way goes round" end
  end
  if aimPlan == plan and aimGoal == goal and aimWX == (way and way.cx) and aimWY == (way and way.cy) and aimX == here.x and aimY == here.y and aimZone == here.zone then
    if not aimH then return nil, nil, text end
    return aimH, aimYd, text, nil, aimSecs, aimWho
  end
  aimWho = nil
  if not plan.walk or goal == plan.walk.to then -- (else they end at a place on the way)
    if (rest or 0) == 0 then aimWho = rc.who elseif plan.kind == "fly" then aimWho = true end
  end
  local spot = way or goal
  local h = heading(here, spot)
  local yd = h and (yards(here, place(spot)) or ns.Roads and ns.Roads.yards(here, spot)) or nil -- (the Skyborne's isle)
  if yd and way then yd = yd + way.left end
  aimPlan, aimGoal, aimWX, aimWY, aimX, aimY, aimZone, aimH, aimYd = plan, goal, way and way.cx, way and way.cy, here.x, here.y, here.zone, h, yd
  aimSecs = yd and rest and yd / T.pace() + rest + (rc.deep or 0) or nil
  if aimSecs and known == true and here.cx and rc.took then
    local key = endOf(plan)
    local t = key and (rc.took[key] or {})
    if t then rc.took[key], t.secs, t.cont, t.cx, t.cy, t.t = t, aimSecs, here.cont, here.cx, here.cy, GetTime() end
  end
  if not h then return nil, nil, text end
  return h, yd, text, nil, aimSecs, aimWho
end
-- replaces Nav's straight-line bearing: angle (relative to facing), yards, and a line of advice
function N.bearing(step)
  local h, yd, msg = T.aim(step)
  if not h then return nil, yd, msg end
  local facing = M.facing()
  if not facing then return nil, yd, msg end
  return h - facing, yd, msg
end

-- ---------- events ----------
-- talking to a flight master opens the flight map: learn every flight path this character knows, and where this one is
local function readTaxiSafely()
  local ok, known, seen = pcall(T.readTaxiMap)
  if not ok then
    ns.fail("taxi", known)
    return 0, 0
  end
  return known or 0, seen or 0
end
local function onTaxiOpen()
  local t = GetTime()
  if T.lastTaxiOpen and t - T.lastTaxiOpen < 1 then return end
  T.lastTaxiOpen = t
  hookTakeTaxi()
  local _, seen = readTaxiSafely()
  -- the map's data can arrive a moment after it opens
  if seen == 0 and ns.after then ns.after(0.5, readTaxiSafely) end
end
ns.on("TAXIMAP_OPENED", onTaxiOpen)
local TAXI_INTERACTION = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.TaxiNode or 6
ns.on("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind) if kind == TAXI_INTERACTION then onTaxiOpen() end end)
local function hookFrame(f)
  if not f or f.jlgHooked then return end
  f.jlgHooked = true
  if f.HookScript then f:HookScript("OnShow", onTaxiOpen)
  else
    local old = f:GetScript("OnShow")
    f:SetScript("OnShow", function(...) if old then old(...) end onTaxiOpen() end)
  end
end
ns.on("CE_LOADED", function()
  hookFrame(TaxiFrame)
  hookFrame(FlightMapFrame) -- if the flight map was loaded before this addon
  hookTakeTaxi()
  -- what this client's map API offers, saved so the guide's author can see it (account-wide, no personal data)
  if ns.db then
    -- (the table is kept from one session to the next: other parts of the guide note what they learn in it)
    local api = type(ns.db.api) == "table" and ns.db.api or {}
    ns.db.api = api
    for k, v in pairs({
      C_Map = C_Map and C_Map.GetBestMapForUnit and true or false, GetPlayerMapPosition = GetPlayerMapPosition and true or false,
      SetMapZoom = SetMapZoom and true or false, GetPlayerFacing = GetPlayerFacing and true or false,
      TaxiNodePosition = TaxiNodePosition and true or false, C_TaxiMap = C_TaxiMap and true or false,
      UnitOnTaxi = UnitOnTaxi and true or false, build = select(4, GetBuildInfo()),
      spellbook = (C_SpellBook and C_SpellBook.GetSpellBookItemInfo and "C_SpellBook")
        or (GetSpellBookItemName and "GetSpellBookItemName") or (GetSpellName and "GetSpellName") or false,
    }) do api[k] = v end
    api.version = ns.VERSION
    if ns.knownSpells then ns.knownSpells() end -- records spellsRead, how many spells the reader found
  end
end)
ns.on("ADDON_LOADED", function(name) if name == "Blizzard_FlightMap" then hookFrame(FlightMapFrame) end end)
-- A hearthstone, a portal, a recall or a summons moves you across the sea without a boat: a dock is never learned
-- from one. Your own casts only: asked plainly, the client sends every cast of every unit near you.
local function castNote(spell)
  local name = tostring(spell or "")
  if type(spell) == "number" then name = tostring(ns.spellName and ns.spellName(spell) or "") end
  if name:find("Hearth") or name:find("Teleport") or name:find("Portal") or name:find("Recall") then noteTeleport() end
end
-- newer clients: (unit, castGUID, spellID) or (unit, spellName)
ns.onUnit("UNIT_SPELLCAST_SUCCEEDED", "player", function(_, b, c) castNote(c or b) end)
ns.on("SPELLCAST_START", function(spell) castNote(spell) end) -- 1.x
ns.on("CONFIRM_SUMMON", noteTeleport)
ns.on("PLAYER_DEAD", noteTeleport)
ns.on("PLAYER_ENTERING_WORLD", function() M.forget() end)
local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(_, dt)
  acc = acc + (dt or 0)
  if acc < 1 then return end
  acc = 0
  local ok, err = pcall(T.tick)
  if not ok then ns.fail("travel tick", err) end
end)
