-- Hearth.lua: the Hearthstone, a Shaman's Astral Recall and the teleports of mages and druids: where they lead, when they
-- are ready, when one is quicker than the road (Roads.lua), and at which inn your home would save you the most.
-- Data: ForeverDB.net (https://foreverdb.net), under GPL-3.0 with its attribution term: see NOTICE.txt.
--   Travel.lua asks H.over for the arrow: a way that begins with a cast, or nil where the road is as good. In a dungeon
--   it asks H.inside: the way out of there with a quest of the dungeon to hand in.
--   H.seconds says how long a trip takes with all of it. The order of a dungeon's hand-ins counts on it too (Runs.lua).
-- The guide only ever suggests a cast. Walk on without it, and the arrow shows the road again.
local _, ns = ...
local H = {}
ns.Hearth = H
local T, R, N, Z = ns.Travel, ns.Roads, ns.Nav, ns.Zones
local plain = ns.plain

local HUGE = math.huge
local CAST = 12        -- seconds: ten to cast, and a moment to arrive
local STONE = 240      -- the Hearthstone is ready once an hour, so it has to save four minutes (the owner, 2026-12-26)
local SPELL = 60       -- a spell is back in a quarter of an hour or costs a rune: a minute
local RECALL = 556     -- who has Astral Recall is brought home by that every quarter of an hour, so the stone needn't be saved up: a minute
                       -- as well ("On a shaman that rule doesn't need to apply", the owner, 2026-12-29)
local RUNE = 17031     -- Rune of Teleportation
local WALKED_ON = 150  -- yards from where a cast was offered: you go without it
local AT_HOME = 200    -- yards from an inn: a home noted there is that inn's
-- Where a cast leads: to your home, or to a city (beside its portal trainer) or Nighthaven. In the order they are weighed:
-- each has to beat the best so far by its own least, so a Shaman's recall goes before the stone.
local CASTS = {
  { spell = 18960, name = "Teleport: Moonglade", least = SPELL, to = { zone = "Moonglade", x = 56.2, y = 30.4, name = "Nighthaven" } },
  { spell = 3561, name = "Teleport: Stormwind", least = SPELL, rune = true, to = { zone = "Stormwind City", x = 50.3, y = 86.2, name = "Stormwind" } },
  { spell = 3562, name = "Teleport: Ironforge", least = SPELL, rune = true, to = { zone = "Ironforge", x = 25.7, y = 7.3, name = "Ironforge" } },
  { spell = 3565, name = "Teleport: Darnassus", least = SPELL, rune = true, to = { zone = "Darnassus", x = 40.3, y = 82.1, name = "Darnassus" } },
  { spell = 3567, name = "Teleport: Orgrimmar", least = SPELL, rune = true, to = { zone = "Orgrimmar", x = 38.6, y = 85.7, name = "Orgrimmar" } },
  { spell = 3563, name = "Teleport: Undercity", least = SPELL, rune = true, to = { zone = "Undercity", x = 84.1, y = 15.8, name = "Undercity" } },
  { spell = 3566, name = "Teleport: Thunder Bluff", least = SPELL, rune = true, to = { zone = "Thunder Bluff", x = 22.2, y = 16.9, name = "Thunder Bluff" } },
  { spell = 556, name = "Astral Recall", least = SPELL, cd = 900, home = true },
  { spell = 8690, name = "Hearthstone", item = 6948, least = STONE, cd = 3600, home = true },
}
-- Every innkeeper a player has seen on Forever: number, name, the zone's map, where, whose side (nil: both), the town.
local INNS = {
  { 295, "Innkeeper Farley", 1429, 43.8, 65.8, "A", "Goldshire" },
  { 1247, "Innkeeper Belm", 1426, 47.4, 52.4, "A", "Kharanos" },
  { 6736, "Innkeeper Keldamyr", 1438, 55.7, 59.8, "A", "Dolanaar" },
  { 6928, "Innkeeper Grosk", 1411, 51.6, 41.7, "H", "Razor Hill" },
  { 6747, "Innkeeper Kauth", 1412, 46.0, 64.1, "H", "Bloodhoof Village" },
  { 5688, "Innkeeper Renee", 1420, 61.7, 52.1, "H", "Brill" },
  { 255940, "Donaal Downbreeze", 2521, 62.2, 72.7, nil, "Valanaar" },
  { 254089, "Coriella Calmbreeze", 2521, 43.0, 43.2, nil, "Shen'dar Village" },
  { 6740, "Innkeeper Allison", 1453, 60.6, 75.1, "A", "Stormwind" },
  { 5111, "Innkeeper Firebrew", 1455, 18.7, 51.7, "A", "Ironforge" },
  { 6735, "Innkeeper Saelienne", 1457, 67.2, 15.7, "A", "Darnassus" },
  { 6929, "Innkeeper Gryshka", 1454, 54.1, 68.6, "H", "Orgrimmar" },
  { 6741, "Innkeeper Norman", 1458, 67.6, 38.4, "H", "Undercity" },
  { 6746, "Innkeeper Pala", 1456, 45.7, 64.2, "H", "Thunder Bluff" },
  { 8931, "Innkeeper Heather", 1436, 52.9, 53.6, "A", "Sentinel Hill" },
  { 6734, "Innkeeper Hearthstove", 1432, 35.5, 48.5, "A", "Thelsamar" },
  { 6737, "Innkeeper Shaussiy", 1439, 37.0, 44.2, "A", "Auberdine" },
  { 6739, "Innkeeper Bates", 1421, 43.2, 41.3, "H", "The Sepulcher" },
  { 3934, "Innkeeper Boorand Plainswind", 1413, 52.0, 29.9, "H", "Crossroads" },
  { 7714, "Innkeeper Byula", 1413, 45.6, 59.0, "H", "Camp Taurajo" },
  { 6791, "Innkeeper Wiley", 1413, 62.0, 39.4, nil, "Ratchet" },
  { 6727, "Innkeeper Brianna", 1433, 21.8, 44.8, "A", "Lakeshire" },
  { 6790, "Innkeeper Trelayne", 1431, 73.8, 44.4, "A", "Darkshire" },
  { 1464, "Innkeeper Helbrek", 1437, 10.7, 60.8, "A", "Menethil Harbor" },
  { 6738, "Innkeeper Kimlya", 1440, 37.0, 49.2, "A", "Astranaar" },
  { 12196, "Innkeeper Kaylisk", 1440, 73.9, 60.7, "H", "Splintertree Post" },
  { 7731, "Innkeeper Jayka", 1442, 47.5, 62.0, "H", "Sun Rock Retreat" },
  { 16458, "Innkeeper Faralia", 1442, 35.7, 5.8, "A", "Stonetalon Peak" },
  { 2352, "Innkeeper Anderson", 1424, 51.1, 58.9, "A", "Southshore" },
  { 2388, "Innkeeper Shay", 1424, 62.7, 19.0, "H", "Tarren Mill" },
  { 11116, "Innkeeper Abeqwa", 1441, 46.1, 51.5, "H", "Freewind Post" },
  { 9501, "Innkeeper Adegwa", 1417, 73.8, 32.5, "H", "Hammerfall" },
  { 11103, "Innkeeper Lyshaerya", 1443, 66.3, 6.7, "A", "Nijel's Point" },
  { 11106, "Innkeeper Sikewa", 1443, 24.1, 68.3, "H", "Shadowprey Village" },
  { 5814, "Innkeeper Thulbek", 1434, 31.5, 29.7, "H", "Grom'gol Base Camp" },
  { 6807, "Innkeeper Skindle", 1434, 27.1, 77.3, nil, "Booty Bay" },
  { 9356, "Innkeeper Shul'kar", 1418, 2.9, 45.9, "H", "Kargath" },
  { 6272, "Innkeeper Janene", 1445, 66.6, 45.3, "A", "Theramore" },
  { 6930, "Innkeeper Karakul", 1435, 45.1, 56.5, "H", "Stonard" },
  { 255894, "Innkeeper Zizplink", 2548, 78.8, 54.0, nil, "Powderfuse Port" },
  { 256675, "Innkeeper Toka", 2548, 58.0, 45.1, "H", "Rog'mar" },
  { 7733, "Innkeeper Fizzgrimble", 1446, 52.5, 27.9, nil, "Gadgetzan" },
  { 7736, "Innkeeper Shyria", 1444, 30.9, 43.4, "A", "Feathermoon Stronghold" },
  { 7737, "Innkeeper Greul", 1444, 74.9, 45.2, "H", "Camp Mojache" },
  -- ("There's an innkeeper at 42.31, 69.61 in Shen'dralas", "Yes, the innkeeper is Adarien", the owner, 2026-12-31: in the temple, by its
  -- western door. The owner plays the Alliance: theirs alone until a Horde character has talked to them)
  { 252691, "Adarien", 2652, 42.3, 69.6, "A", "the temple of Shen'dralas" },
  { 7744, "Innkeeper Thulfram", 1425, 13.6, 41.8, "A", "Aerie Peak" },
  { 14731, "Lard", 1425, 78.2, 81.3, "H", "Revantusk Village" },
  { 11118, "Innkeeper Vizzie", 1452, 61.3, 38.8, nil, "Everlook" },
  { 15174, "Calandrath", 1451, 51.9, 39.1, nil, "Cenarion Hold" },
}
-- What the game may call the spot instead of the town: the part of a city or the house the inn is in.
local ALSO = {
  ["trade district"] = 6740, ["commons"] = 5111, ["craftsmen's terrace"] = 6735, ["valley of strength"] = 6929,
  ["trade quarter"] = 6741, ["lion's pride inn"] = 295, ["thunderbrew distillery"] = 1247, ["gallows' end tavern"] = 5688,
  ["stoutlager inn"] = 6734, ["deepwater tavern"] = 1464, ["scarlet raven tavern"] = 6790, ["salty sailor tavern"] = 6807,
}
H.CASTS, H.INNS, H.CAST = CASTS, INNS, CAST

local function on() return not (ns.db and ns.db.settings.hearth == false) end
-- what this file has to say has changed: the tracker looks again in a moment, never in the middle of drawing itself
local telling = false
local function changed()
  if telling then return end
  telling = true
  ns.after(0.3, function() telling = false; ns.fire("CE_WAY") end)
end
H.changed = changed

-- ---------- what you have, and when it is ready ----------
local function ask(f, ...) -- the client's answer, plain, or nil
  if not f then return nil end
  local ok, a, b = pcall(f, ...)
  if ok then return a, b end
end
local function carried(item)
  local n = plain((ask(C_Item and C_Item.GetItemCount or GetItemCount, item)))
  return type(n) == "number" and n > 0
end
local function has(c)
  if c.item then return carried(c.item) end
  local book = ns.knownSpells()
  return book[ns.spellName(c.spell) or c.name] or book[c.name] or false
end
-- Seconds until a cast is ready again, nil where the client keeps that to itself and the guide doesn't know it either. What
-- was read last holds through a fight, when the client tells an addon nothing.
local readyAt = {} -- spell -> when, by the game's clock
local function wait(c)
  if not c.cd then return 0 end
  local from, long
  if c.item then from, long = ask(C_Container and C_Container.GetItemCooldown or GetItemCooldown, c.item)
  elseif C_Spell and C_Spell.GetSpellCooldown then
    local i = ask(C_Spell.GetSpellCooldown, c.spell)
    if type(i) == "table" then from, long = i.startTime, i.duration end
  else from, long = ask(GetSpellCooldown, c.spell) end
  from, long = plain(from), plain(long)
  local now = GetTime()
  if type(from) == "number" and type(long) == "number" then
    if from > now + 1 then from = from - 4294967.296 end -- (begun before the PC was last started: the clock went round)
    readyAt[c.spell] = (from <= 0 or long <= 2) and 0 or from + long -- (up to 2: the pause every spell makes after another)
  end
  local at = readyAt[c.spell]
  return at and math.max(0, at - now) or nil
end

-- ---------- your home ----------
local function side()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  return (f == "Alliance" and "A") or (f == "Horde" and "H") or nil
end
-- the inns open to you: { id, name, zone, x, y, town }. After the list's those this copy learned by itself (Collector.lua), by number: for the side
-- whose characters their innkeepers talked to. One from before 2.28.5 doesn't say for which, and waits until you talk to them again.
local inns, innsFor
local foundFor, found -- (H.home's)
function H.inns()
  local sd = side()
  if inns and innsFor == sd then return inns end
  inns, innsFor = {}, sd
  for _, e in ipairs(INNS) do
    if not e[6] or e[6] == sd then inns[#inns + 1] = { id = e[1], name = e[2], zone = Z.name(e[3]), x = e[4], y = e[5], town = e[7] } end
  end
  local listed, own = {}, {}
  for _, e in ipairs(INNS) do listed[e[1]] = true end
  for id, e in pairs(ns.db and ns.db.collected and ns.db.collected.inns or {}) do
    if type(id) == "number" and id > 0 and not listed[id] and type(e) == "table" and e.zone and e.x and e.y
      and (e.faction == "Neutral" or sd and e.faction == (sd == "A" and "Alliance" or "Horde")) then
      own[#own + 1] = { id = id, name = e.name, zone = Z.name(e.zone), x = e.x, y = e.y, town = e.town or Z.name(e.zone) }
    end
  end
  table.sort(own, function(a, b) return a.id < b.id end)
  for _, e in ipairs(own) do inns[#inns + 1] = e end
  return inns
end
ns.on("CE_INN", function() inns, foundFor = nil, nil end) -- (one was learned)
-- the game's word for a place and the list's: "Theramore Isle" and Theramore, "The Crossroads" and Crossroads
local function bare(s) return (s:lower():gsub("^the ", "")) end
local function same(a, b)
  if not a or not b then return false end
  a, b = bare(a), bare(b)
  return a == b or a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end
-- is that what the game calls this inn? 1: its town, 2: the part of the town, 3: its zone (a capital's inn)
local function called(name, inn)
  return (same(name, inn.town) and 1) or (ALSO[bare(name)] == inn.id and 2) or (same(name, inn.zone) and 3) or nil
end
local function bound() -- what the game calls your home
  local name = plain((ask(GetBindLocation)))
  return type(name) == "string" and name ~= "" and name or nil
end
-- Your home's spot: noted when you set it or arrived there, else the inn of the town it is named after, else where the guide's own
-- step sends you to set it (Farholde Keep: nobody's data lists an innkeeper there). Nil where none tells: then nothing is promised.
function H.home()
  local name = bound()
  if not name then return nil end
  local own = ns.char and ns.char.home
  if type(own) == "table" and own.name == name and own.x then
    return { zone = Z.name(own.zone), x = own.x, y = own.y, name = name }
  end
  if foundFor ~= name .. tostring(side()) then
    foundFor, found = name .. tostring(side()), nil
    for pass = 1, 3 do
      for _, e in ipairs(H.inns()) do
        if not found and called(name, e) == pass then found = { zone = e.zone, x = e.x, y = e.y, name = name } end
      end
    end
    for _, r in ipairs(found and {} or ns.Routes) do
      for _, arc in ipairs(r.arcs) do
        for _, st in ipairs(arc.steps) do
          if st.home and not found and same(name, st.home) then found = { zone = st.zone, x = st.x, y = st.y, name = name } end
        end
      end
    end
  end
  return found
end
-- Is your home at the inn a travel step asks for (st.home: its town)? nil: the client doesn't say where your home is.
function H.homeAt(st)
  local name = bound()
  if not name then return nil end
  local own = ns.char and ns.char.home
  if type(own) == "table" and own.name == name and own.x then -- (noted when you set it or arrived there: whatever the game calls the inn)
    local yd = R.yards(T.place({ zone = Z.name(own.zone), x = own.x, y = own.y }), T.place(st))
    if yd then return yd <= AT_HOME end
  end
  for _, inn in ipairs(H.inns()) do if inn.town == st.home and called(name, inn) then return true end end
  return same(name, st.home)
end
local function note(p)
  local name = bound()
  if not (name and p and p.x and ns.char) then return end
  ns.char.home = { name = name, zone = Z.key(p.zone), x = math.floor(p.x * 10 + 0.5) / 10, y = math.floor(p.y * 10 + 0.5) / 10 }
  changed()
end

-- ---------- which is quickest ----------
-- What you could cast: { c = its row, to = where it leads, wait = seconds until it is ready, least = seconds it has to save }.
-- later: for a guess at what is ahead, where a rune can still be bought.
function H.casts(later)
  local out, home, recall = {}, nil, false
  if not on() then return out end
  for _, c in ipairs(CASTS) do
    if has(c) and (later or not c.rune or carried(RUNE)) then
      if c.spell == RECALL then recall = true end -- (it stands before the stone)
      local to = c.to
      if c.home then
        if home == nil then home = H.home() or false end
        to = home or nil
      end
      local w = (to or later and c.home) and wait(c)
      if w then out[#out + 1] = { c = c, to = to and T.place(to), wait = w, least = recall and SPELL or c.least } end
    end
  end
  return out
end
-- One leg: its seconds the quickest way, and the cast that way begins with (nil: the road). road: its seconds by road; from: a
-- function, seconds to the leg's end from where a cast leads. kept: the cast on offer now stays until it saves only half.
-- line: both ends lie in one zone, and so long is the straight line between them. A cast that leads out of that zone has to save its minutes
-- against the line too, not only against the road: where the guide takes a way in the zone for much longer than it is, it must not send you out of
-- the zone for it (Kog'thug in Shen'dralas, whom it thought shut in with the pass to Mulgore until 2.28.5: a recall to Desolace, and 3,500 yards to
-- walk back). One that ends in the zone sends nobody away, nor does one that ends nearer to the goal than you stand (Ironforge, for the other side of
-- its gate): they are weighed against the road alone. And only where the road looks wrong, more than WRONG times as long as the line (since 2.28.7):
-- in the trips of all 56 a road in one zone takes up to two and a half times the line, one that hung on a wrong corner six times and more. Where the
-- road is sound the cast has to save its minutes against the road and nothing else.
local WRONG = 4
local function straight(from, to)
  local yd = from and to and from.zone and from.zone == to.zone and R.yards(from, to)
  return yd and { zone = from.zone, to = to, yd = yd, secs = yd / T.walkSpeed() } or nil
end
local function away(e, line)
  return not (e.to and (e.to.zone == line.zone or (R.yards(e.to, line.to) or HUGE) < line.yd))
end
local function choose(road, casts, from, kept, line)
  local best, by = road, nil
  if road < CAST + SPELL then return road end
  local wrong = line and road > WRONG * line.secs
  for _, e in ipairs(casts) do
    if e.wait <= 0 then
      local s = from(e)
      local against = wrong and away(e, line) and math.min(best, line.secs) or best
      if s and against - (s + CAST) >= e.least * (e.c == kept and 0.5 or 1) then best, by = s + CAST, e end
    end
  end
  return best, by
end
H.choose = choose
-- how long a trip takes with what is ready now
function H.seconds(from, to)
  local road = R.seconds(from, to)
  if not road then return nil end
  return choose(road, H.casts(), function(e) return R.seconds(e.to, to) end, nil, straight(from, to))
end

-- How long the way to a spot takes with that cast before it (nil: by road), and nothing but that: no deaths, no danger counted.
function H.alone(from, to, c)
  for _, e in ipairs(c and H.casts() or {}) do
    if e.c == c then
      local _, secs = R.seconds(e.to, to)
      return secs and CAST + secs
    end
  end
  local _, secs = R.seconds(from, to)
  return secs
end
-- By way of each of these spots, instead of straight on to dest: { there = seconds to the spot, by = the cast that way begins
-- with, extra = seconds more than straight on } each, or false where no way is known. A cast is used once: it isn't ready
-- again for the way on. pause: called between two searches.
function H.detours(here, spots, dest, pause)
  local casts, froms = H.casts(), { here }
  for i, e in ipairs(casts) do e.i = i; froms[i + 1] = e.to end
  local n = #froms
  for i, s in ipairs(spots) do froms[n + i] = s end
  local on, out = R.times(froms, dest, pause), {}
  if not on[1] then return nil end
  local function leg(road, ready, secs, from, to) return choose(road, ready, function(e) return secs[e.i + 1] or nil end, nil, straight(from, to)) end
  local direct = leg(on[1], casts, on, here, dest)
  froms = { unpack(froms, 1, n) }
  for i, s in ipairs(spots) do
    if pause then pause() end
    local to = on[n + i] and R.times(froms, s, pause)
    if to and to[1] then
      local there, by = leg(to[1], casts, to, here, s)
      local ready = {}
      for k, e in ipairs(casts) do ready[k] = { c = e.c, to = e.to, i = k, least = e.least, wait = e == by and (e.c.cd or 0) or math.max(0, e.wait - there) } end
      out[i] = { there = there, by = by and by.c, extra = math.max(0, there + leg(on[n + i], ready, on, s, dest) - direct) }
    else out[i] = false end
  end
  return out
end

-- ---------- the arrow's plan ----------
-- The casts on offer, the last few trips': { key = for which trip, c = its row, from = where you were, gone = you went on
-- without it }. A trip is known by where it ends.
local offers = {}
local function copy(p) return p and { zone = p.zone, x = p.x, y = p.y, cont = p.cont, cx = p.cx, cy = p.cy } or nil end
local function offerFor(key)
  for i, o in ipairs(offers) do if o.key == key then return o, i end end
end
local function drop(key)
  local _, i = offerFor(key)
  if i then table.remove(offers, i); changed() end
end
local function helpless() -- in the air, or dead: nothing can be cast, and the way you make then says nothing
  return (UnitOnTaxi and UnitOnTaxi("player")) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or false
end
-- The arrow has led you somewhere else in between, to a flight master or your trainer. That was no going on without it: what you have not
-- turned down is offered anew, from where you are then.
function H.anew()
  for i = #offers, 1, -1 do if not offers[i].gone then table.remove(offers, i) end end
end
-- way: the plan by road. The plan with a cast before it, which keeps the road's as plan.road; nil where that saves too little.
function H.over(way, here, dest)
  if not (way and way.eta and here and dest) or helpless() then return nil end
  dest = T.place({ zone = dest.zone, x = dest.x, y = dest.y })
  local key = string.format("%s:%.0f:%.0f", tostring(dest.zone), dest.x or 0, dest.y or 0)
  local offer = offerFor(key)
  local secs, by
  if on() then secs, by = choose(way.eta + (way.risk or 0), H.casts(), function(e) return R.seconds(e.to, dest) end, offer and offer.c, straight(here, dest)) end
  if not by then drop(key); return nil end
  local c, rest = by.c, R.plan(by.to, dest, true)
  if not offer or offer.c ~= c then
    if offer then drop(key) end
    offer = { key = key, c = c, from = copy(here) }
    table.insert(offers, 1, offer); offers[5] = nil
    changed()
  end
  secs = rest and rest.eta and CAST + rest.eta or secs % R.DREAD -- (the time alone)
  -- (a dangerous road that was taken because it is quicker: with the time the deaths on it cost)
  local saves = math.floor((way.eta + (way.saves and way.risk - R.SPARE or 0) - secs) / 60 + 0.5)
  -- a road that has to lead through a zone above your level, or past guards: that is why, and not the minutes
  local perils = not way.saves and not (rest and rest.risk) and R.perils(way)
  local where = c.home and (" (" .. by.to.name .. ")") or ""
  local legs = { { kind = "cast", secs = CAST, text = c.name .. where, at = by.to } }
  for _, l in ipairs(rest and rest.legs or {}) do legs[#legs + 1] = l end
  return { kind = "cast", cast = c, eta = secs, legs = legs, road = way, saves = saves, after = R.perils(rest), icon = ns.spellIcon(c.spell), offer = offer,
    text = (c.item and "Use your " or "Cast ") .. c.name .. where .. R.andThen(rest) .. ". " .. (perils and "The road " .. perils .. "." or "Saves " .. saves .. " min" .. (way.through and not R.perils(rest) and " and a dangerous road." or ".")),
    roadText = (way.text and way.text .. ". " or "") .. "(" .. c.name .. ": " .. (perils and "the safe way" or saves .. " min quicker") .. ".)" }
end
-- Are you on your way without the cast? Then the road's plan it is, for this trip.
function H.declined(plan, here)
  local o = plan.offer
  if not o then return false end
  if helpless() then return true end
  if not o.gone and here and not plan.within then
    local yd = R.yards(o.from, here)
    if (yd or (here.zone ~= o.from.zone and HUGE) or 0) > WALKED_ON then o.gone = true; changed() end
  end
  return o.gone or false
end
-- In a dungeon the client tells no position. With a quest of the dungeon to hand in, the way out can begin right where you
-- are: reckoned from the dungeon's door, so the walk back to it is saved on top.
function H.inside(step, dest)
  if not on() or not (step and step.a == "turnin" and N.stepState(step) == "ready") then return nil end
  local name = ns.Collector and ns.Collector.dungeonName()
  if not name then return nil end
  for _, r in ipairs(ns.Routes) do
    for _, arc in ipairs(r.dungeonRoute and r.arcs or {}) do
      if arc.dungeon == name and arc.door then
        local door = T.place({ zone = arc.door.zone, x = arc.door.x, y = arc.door.y })
        local plan = H.over(R.plan(door, T.place({ zone = dest.zone, x = dest.x, y = dest.y }), true), door, dest)
        if plan then plan.within = true end
        return plan
      end
    end
  end
end
-- the tracker's line about it
function H.note(plan, here)
  if not (plan and plan.offer) or H.declined(plan, here) then return nil end
  return plan.text .. (plan.after and " Careful: the way from there " .. plan.after .. "." or "") .. (plan.within and "" or " Rather not? Walk on, and the arrow shows the road.")
end

-- ---------- where to set your home ----------
-- At an inn of yours the guide asks itself: with your home here instead of where it is, how much less would the next trips take?
-- Tried out from level 1 to 60 with all 56 races and classes, their trips to a trainer among the rest (2026-12-26): the stone and the
-- spells save 7.6 hours of travel with the settings below, 7.4 with half as many trips looked at, and 7.6 with twice as many or if it
-- knew beforehand where the way will lead. With a home that stays in the capital, at your trainer's, they save 6.6.
local AHEAD = 30      -- how many trips it looks ahead
local WORK = 240      -- seconds between two trips: what a step takes
local MORE = 240      -- seconds this inn has to save more than your home does
local AT_INN = 200    -- yards from the innkeeper,
local LED = 300       -- and once the arrow leads to them, so many until it gives up
local FIRST = 60      -- yards: what is this close to you comes before the inn
local AGAIN = 600     -- seconds until it asks again at the same inn
local nearInn, tip    -- the inn you are at; { inn, saves, had = did it know your home? }
local lead            -- the inn the arrow leads to
local asked = {}      -- inn's number -> { t = when, step = for which step, home, tip = the answer }
local binding         -- you have just set a new home, and where it is hasn't been read yet
-- The places the guide leads to next: the step in hand, the rest of its chapter, the other chapters in its zone, then the
-- rest of the route in its order. A step right beside the one before it is no trip.
-- (Where you go next is cur.behind, the step a flight master's stop has been put before, Flights.lua, or cur.step. After it comes the story in
-- hand, N.inHand, with a trainer or a hand-in by the way in front of it: what is counted ahead is counted from there.)
-- each: for who wants only the steps in their order: called with each of them until it says true; no spot is looked up then, which is what costs time.
-- pause: called before each step, for who looks far ahead in the background (Engine.lua gives the frame back there).
local function ahead(cur, most, each, pause)
  local out, seen, L = {}, {}, cur.id and cur.id.level or UnitLevel("player")
  local skipped = ns.char and ns.char.ui.skipped or {}
  local function add(st)
    if #out >= most or seen[st] then return end
    seen[st] = true
    if each then if each(st) then most = 0 end return end
    local p = N.place(st)
    if not (p and p.zone and p.x) then return end
    p = T.place({ zone = p.zone, x = p.x, y = p.y })
    local yd = out[1] and R.yards(out[#out], p)
    if R.known(p) and (not yd or yd > 60) then out[#out + 1] = p end
  end
  local function chapter(a)
    for _, st in ipairs(a.arc.steps) do
      if #out >= most then return end
      if pause then pause() end
      if not st.done and not skipped[st.key] and N.applies(st, cur.id) and (st.gate == "ok" or st.gate == "wait"
        or (st.gate == "later" and (st.holdAt or (st.qlevel or L) - 2) <= L + 2)) then add(st) end
    end
  end
  local next, first = cur.behind or cur.step, N.inHand(cur)
  local mine = first.arc
  local zone = mine and mine.zone
  if not each then add(next) end
  add(first)
  local function turn(a) -- when a chapter's turn comes: 1, 2 or 3
    if a.arc == mine then return 1 end
    if a.arc.side or not (a.started or not a.arc.lo or a.arc.lo <= L + 2) then return nil end
    return a.arc.zone == zone and 2 or 3
  end
  for pass = 1, 3 do
    for _, a in ipairs(cur.arcs or {}) do if turn(a) == pass then chapter(a) end end
  end
  return out
end
H.ahead = ahead
-- What `spots` places would each save on the trips, if your home were there. A trip: { road = seconds, [spot's place] = seconds, near = straight }.
local function saved(trips, casts, at, home)
  local waits, sum = {}, 0
  for _, e in ipairs(casts) do waits[e.c] = e.wait end
  for _, t in ipairs(trips) do
    local list = {}
    for i, e in ipairs(casts) do if not e.c.home or at then list[#list + 1] = { c = e.c, to = e.c.home and home or not e.c.home and e.to or nil, at = e.c.home and at or 100 + i, wait = waits[e.c], least = e.least } end end
    local secs, by = choose(t.road, list, function(e) return t[e.at] or nil end, nil, t.near)
    sum = sum + t.road - secs
    if by and by.c.cd then waits[by.c] = by.c.cd end
    for c, w in pairs(waits) do waits[c] = w - secs - WORK end
  end
  return sum
end
-- pause: called between two searches (Engine.lua gives the frame back there)
function H.weigh(inn, pause)
  local casts, homely = H.casts(true), false
  for _, e in ipairs(casts) do if e.c.home then homely = true end end
  if not homely then return nil end -- no stone in your bags, no recall
  local cur = N.latest()
  if not (cur and cur.step) then return nil end
  local home, stops = H.home(), ahead(cur, AHEAD + 1)
  local spots = { T.place({ zone = inn.zone, x = inn.x, y = inn.y }), home and T.place(home) or nil }
  local trips = {}
  for i = 2, #stops do
    local froms, slot = { T.place(stops[i - 1]) }, { "road" }
    for k = 1, 2 do if spots[k] then froms[#froms + 1] = spots[k]; slot[#slot + 1] = k end end
    for k, e in ipairs(casts) do if not e.c.home and e.to then froms[#froms + 1] = e.to; slot[#slot + 1] = 100 + k end end
    local secs, t = R.times(froms, T.place(stops[i]), pause or function() end, true), {}
    for k, s in ipairs(secs) do t[slot[k]] = s end
    t.near = straight(stops[i - 1], stops[i])
    if t.road then trips[#trips + 1] = t end
    if pause then pause() end
  end
  return saved(trips, casts, 1, spots[1]) - saved(trips, casts, home and 2 or nil, spots[2]), home ~= nil, #trips
end
-- (the tracker's line and the arrow's target, but not in the middle of an answer)
local function turned()
  changed()
  ns.after(0.3, function() ns.fire("CE_NAV") end)
end
local function look(inn)
  local cur = N.latest()
  local st = cur and (cur.behind or cur.step)
  if not st then return end
  local e, now, home = asked[inn.id], GetTime(), bound()
  if e and e.home == home and (e.step == st.key or now - e.t < AGAIN) and now >= e.t then
    if tip ~= e.tip then tip = e.tip; turned() end
    return
  end
  e = { t = now, step = st.key, home = home }
  asked[inn.id] = e
  ns.Engine.queueJob("home", function()
    local more, had = H.weigh(inn, ns.Engine.yield)
    e.tip = more and more >= MORE and { inn = inn, saves = math.floor(more / 60 + 0.5), had = had } or nil
    if asked[inn.id] == e and nearInn == inn.id and tip ~= e.tip then tip = e.tip; turned() end -- (not once you have set another home meanwhile)
  end)
end
-- Skipped: that inn stays out for as long as your home is where it is now.
local function keyOf(inn) return "home:" .. inn.id .. ":" .. (bound() or "?") end
local function off(inn)
  local k, c = keyOf(inn), ns.char
  return c.manualDone[k] or (c.ui.skipped or {})[k] or false
end
-- The inn you should set your home at, while you are at it: { inn, saves, had }.
function H.tip() return tip and not off(tip.inn) and tip or nil end
function H.tipText()
  if not H.tip() then return nil end
  return "Set your home at the inn here (" .. tip.inn.name .. "): " .. (tip.had and "that saves you about " or "your Hearthstone then saves you about ")
    .. tip.saves .. " minutes on the way ahead."
end
-- The answer of Nav.lua, with the innkeeper before its next step: "the arrow also needs to tell players to set their hearthstones in different
-- locations, not just the guide steps" (the owner, 2026-12-30). What is right beside you comes first, and so does what is nearer than the inn,
-- until the arrow has turned to it. (While you are dead Nav.lua keeps the target it had.)
local step
function H.put(res, loc)
  local st, t = res.step, H.tip()
  local many = GetNumGroupMembers and tonumber(plain(GetNumGroupMembers())) or 0
  if not (st and t and on() and loc and loc.x) or loc.unsettled or IsInInstance and IsInInstance() or UnitOnTaxi and UnitOnTaxi("player")
    or st.home == (t.inn.town or t.inn.zone) or many > 1 and ns.Runs and ns.Runs.off(res) then lead = nil; return end -- (the guide's own step for it, or your group is on the way)
  local inn, p, here = t.inn, N.place(st) or {}, T.place({ zone = loc.zone, x = loc.x, y = loc.y })
  local yd = p.zone == loc.zone and p.x and R.yards(here, T.place({ zone = p.zone, x = p.x, y = p.y }))
  if yd and (yd <= FIRST or lead ~= inn.id and yd < (R.yards(here, T.place(inn)) or HUGE)) then lead = nil; return end
  lead = inn.id
  local k = keyOf(inn)
  if not step or step.key ~= k then
    local arc = { key = "home", title = "A new home for your Hearthstone", zone = inn.zone, steps = {}, route = { id = "home", title = "A new home for your Hearthstone", arcs = {} } }
    step = { a = "go", key = k, npc = inn.name, npcId = inn.id, zone = inn.zone, x = inn.x, y = inn.y, home = inn.town or inn.zone, arc = arc, si = 1,
      text = "Talk to the innkeeper and make this inn your home." }
    arc.steps[1] = step
  end
  local up = { st }
  for _, x in ipairs(res.upcoming or {}) do up[#up + 1] = x end
  res.behind, res.homing, res.step, res.upcoming = st, t, step, up
end

-- ---------- what the game tells ----------
local cast -- { t, p }: when and where you cast something that leads home
function H.tick(p)
  -- arrived at your home: its spot is known from now on
  if cast then
    local yd = cast.p and R.yards(cast.p, p)
    if GetTime() - cast.t > 90 then cast = nil
    elseif (yd or (cast.p and cast.p.zone ~= p.zone and HUGE) or 0) > 100 then
      local own = ns.char and ns.char.home
      if not (type(own) == "table" and own.name == bound()) then note(p) end
      cast = nil
    end
  end
  local near
  if on() and R.known(p) then
    for _, inn in ipairs(H.inns()) do
      if inn.zone == p.zone then
        local yd = R.yards(T.place(inn), p)
        if yd and yd <= (lead == inn.id and LED or AT_INN) then near = inn end
      end
    end
  end
  local name = bound()
  -- (it is your home already: by its name, or by the spot noted when you set it, whatever the game calls that place; and until the spot of a new
  -- home has been read nothing is said, or the inn you have just chosen would be offered again)
  if near and (binding or name and called(name, near)) then near = nil end
  local own = near and ns.char and ns.char.home
  if type(own) == "table" and own.x and own.name == name then
    local yd = R.yards(T.place({ zone = Z.name(own.zone), x = own.x, y = own.y }), T.place(near))
    if yd and yd <= AT_HOME then near = nil end
  end
  nearInn = near and near.id or nil
  if tip and tip.inn.id ~= nearInn then tip = nil; turned() end
  if near then look(near) end
end
ns.on("HEARTHSTONE_BOUND", function()
  asked, binding = {}, true
  if tip then tip = nil; turned() end
  ns.after(0.5, function() binding = nil; T.map.forget(); note(T.map.read()) end)
end)
ns.onUnit("UNIT_SPELLCAST_SUCCEEDED", "player", function(_, b, c)
  local id = plain(c or b)
  for _, e in ipairs(CASTS) do
    if e.spell == id then
      if e.cd then readyAt[id] = GetTime() + e.cd end -- (until the client says)
      if e.home then cast = { t = GetTime(), p = copy(T.map.read()) } end
      offers = {}; T.forgetRoute(); changed()
    end
  end
end)
