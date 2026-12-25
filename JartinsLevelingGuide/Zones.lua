-- Zones.lua: every zone by the number the game has for its map, and what the guide calls it.
-- Data: ForeverDB.net (https://foreverdb.net), under GPL-3.0 with its attribution term: see NOTICE.txt.
-- The number is what tells zones apart: the client's maps, the saved records and what copies of the guide share all
-- go by it. The names are the guide's own words for the numbers, one name for one number: with them the routes can be
-- read, and they are what the player sees. So a client in another language changes nothing, nor does a second map
-- that is called the same.
-- The numbers are the client's own (uiMapID), as the travel planner of ForeverDB.net has them.
local _, ns = ...
local Z = {}
ns.Zones = Z

Z.NAME = {
  [1411] = "Durotar", [1412] = "Mulgore", [1413] = "The Barrens", [1416] = "Alterac Mountains",
  [1417] = "Arathi Highlands", [1418] = "Badlands", [1419] = "Blasted Lands", [1420] = "Tirisfal Glades",
  [1421] = "Silverpine Forest", [1422] = "Western Plaguelands", [1423] = "Eastern Plaguelands",
  [1424] = "Hillsbrad Foothills", [1425] = "The Hinterlands", [1426] = "Dun Morogh", [1427] = "Searing Gorge",
  [1428] = "Burning Steppes", [1429] = "Elwynn Forest", [1430] = "Deadwind Pass", [1431] = "Duskwood",
  [1432] = "Loch Modan", [1433] = "Redridge Mountains", [1434] = "Stranglethorn Vale", [1435] = "Swamp of Sorrows",
  [1436] = "Westfall", [1437] = "Wetlands", [1438] = "Teldrassil", [1439] = "Darkshore", [1440] = "Ashenvale",
  [1441] = "Thousand Needles", [1442] = "Stonetalon Mountains", [1443] = "Desolace", [1444] = "Feralas",
  [1445] = "Dustwallow Marsh", [1446] = "Tanaris", [1447] = "Azshara", [1448] = "Felwood", [1449] = "Un'Goro Crater",
  [1450] = "Moonglade", [1451] = "Silithus", [1452] = "Winterspring", [1453] = "Stormwind City", [1454] = "Orgrimmar",
  [1455] = "Ironforge", [1456] = "Thunder Bluff", [1457] = "Darnassus", [1458] = "Undercity", [2482] = "Mount Hyjal",
  [2521] = "Zephras Isle", [2548] = "Riverglades", [2652] = "Shen'dralas",
}
Z.ID = {}
for id, name in pairs(Z.NAME) do Z.ID[name] = id end

local function mapInfo(id)
  if not (id and C_Map and C_Map.GetMapInfo) then return nil end
  local ok, info = pcall(C_Map.GetMapInfo, id)
  return ok and type(info) == "table" and info or nil
end
-- What this client calls the zones above, where that is something else: its name -> the number. Read once the client
-- has its maps (they can load late).
local theirs, readAt = {}, nil
local function byClientName(text)
  if not next(theirs) then
    local t = GetTime and GetTime() or 0
    if readAt and t >= readAt and t - readAt < 10 then return nil end
    readAt = t
    for id in pairs(Z.NAME) do
      local info = mapInfo(id)
      local name = info and ns.plain(info.name)
      if type(name) == "string" and name ~= "" then theirs[name] = id end
    end
  end
  return theirs[text]
end

-- a zone's number: from the number itself, the guide's name for it or the client's. Nil for what has none here.
function Z.id(v)
  if type(v) == "number" then return v end
  if type(v) ~= "string" or v == "" then return nil end
  return Z.ID[v] or byClientName(v)
end
-- what a zone is kept under in the saved data: its number, or its name where no number is known
function Z.key(v) return Z.id(v) or v end
-- the guide's name for a zone, from its number or from whatever the client calls it
function Z.name(v)
  if type(v) ~= "number" then
    local id = Z.id(v)
    return id and Z.NAME[id] or v
  end
  if Z.NAME[v] then return Z.NAME[v] end
  local info = mapInfo(v)
  local name = info and ns.plain(info.name)
  return type(name) == "string" and name ~= "" and name or "map " .. v
end
-- The name for one of the client's maps. Its number decides; the client's own name for it counts where the guide has
-- no such number, and where it is the guide's name for another one (a client that numbers its maps differently).
function Z.nameOf(id, name)
  local ours = Z.NAME[id]
  if ours and not Z.ID[name or ""] then return ours end
  return Z.name(name) -- (a second map called like a zone has that zone's name, and another number)
end
-- the number to ask the client's map functions with: nil if this client has no such map
function Z.map(name)
  local id = Z.ID[name]
  if not id then return nil end
  if C_Map and C_Map.GetMapInfo and not mapInfo(id) then return nil end
  return id
end
-- the zone you are in, as it is kept in the saved data
function Z.here() return Z.key(GetRealZoneText and ns.plain(GetRealZoneText()) or nil) end
-- how a zone is written in what copies of the guide send each other: "#1424", or its name where it has no number
function Z.code(v)
  local id = Z.id(v)
  return id and "#" .. id or v
end
function Z.read(s)
  local id = type(s) == "string" and s:match("^#(%d+)$")
  return id and tonumber(id) or Z.key(s)
end
