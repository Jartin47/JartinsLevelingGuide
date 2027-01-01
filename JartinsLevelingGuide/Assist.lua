-- Assist.lua: finding what the step in hand wants.
--   The step's quest: its objectives are shown in the tracker, and the quest is the focused one in the game's own
--   quest tracker (A.track).
--   The step's NPC and enemies (A.targets): a mark is drawn over each one that comes near (A.consider), and one
--   key targets them (the button JLGTargetButton, bound in the game's Key Bindings).
-- An addon may neither target nor place a raid mark for you: the game takes those only from a key press or a
-- click. So the key runs a macro on a secure button, and the marks are the guide's own pictures on the name
-- plates. What this client did with it is kept in JLGDB.api (mark, marks, target, watch, refused).
local ADDON, ns = ...
local A = {}
ns.Assist = A
local N = ns.Nav

local function S() return ns.db.settings end
local function api()
  ns.db.api = ns.db.api or {}
  return ns.db.api
end
local function log() return N.log or ns.readQuestLog() end

BINDING_HEADER_JLG = "Jartin's Leveling Guide"
A.BINDING = "CLICK JLGTargetButton:LeftButton"
_G["BINDING_NAME_" .. A.BINDING] = "Target the guide's NPC or enemy"

-- ---------- the quest of a step ----------
-- the quest-log entry a step is about
local function entryFor(st, list) return N.entryOf(st, list) end
-- its objectives, in both API styles: { text, kind = "monster" | "item" | ..., done, have, need }
local function objectives(q)
  local out = {}
  if C_QuestLog and C_QuestLog.GetQuestObjectives and q.id then
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, q.id)
    for _, o in ipairs(ok and type(list) == "table" and list or {}) do
      local text = ns.plain(o.text)
      if type(text) == "string" and text ~= "" then
        out[#out + 1] = { text = text, kind = ns.plain(o.type), done = ns.plain(o.finished) and true or false,
          have = ns.plain(o.numFulfilled), need = ns.plain(o.numRequired) }
      end
    end
  elseif GetNumQuestLeaderBoards and GetQuestLogLeaderBoard and q.index then
    for i = 1, GetNumQuestLeaderBoards(q.index) or 0 do
      local text, kind, finished = GetQuestLogLeaderBoard(i, q.index)
      text = ns.plain(text)
      if type(text) == "string" and text ~= "" then
        local have, need = text:match("(%d+)%s*/%s*(%d+)")
        out[#out + 1] = { text = text, kind = kind, done = finished and true or false, have = tonumber(have), need = tonumber(need) }
      end
    end
  end
  return out
end
A.parts = objectives
-- The objectives of the step's quest, if it is in your log: what the tracker lists under the step. An accept
-- step has none yet.
function A.objectives(st)
  if not st or st.a == "accept" then return nil end
  local q = entryFor(st, log())
  if not q then return nil end
  return objectives(q), q
end
-- "Turtle Meat: 3/10" or "3/10 Turtle Meat": what an objective counts, without the numbers
local function counted(o)
  local t = o.text:gsub("%s*:?%s*%d+%s*/%s*%d+%s*", " ")
  t = t:gsub("^%s+", ""):gsub("%s+$", "")
  return t
end
-- ---------- the part that is left ----------
-- A quest with several parts is done in several places, and a route step has one. Once a part is finished, the
-- step's place is that of the first part that isn't. It comes from what was recorded for that part
-- (Collector.lua), what the route says about it (st.parts: the objective's name -> { npc, zone, x, y }), or
-- ForeverDB (QuestSpots.lua). Nil: the step's own place will do, or is all there is.
-- A note about handing in a later part of a same-named chain (doneId) has the hand-in's place: while that quest
-- is still to be done, its parts come first.
local function worded(o) return N.norm(counted(o):gsub("%s+slain$", ""):gsub("%s+killed$", "")) end
-- The game's own words for a part are not always the ones the guide knows it by: "Check First Cage" in the log is the First Witherbark Cage ("The guide knows
-- where the cages are, but the arrow only points to one of 3 locations", the owner, 2026-12-31). So a part whose name isn't among the guide's is told by the
-- words that set it apart: what every line of the quest says is left out of the lines, what every name says out of the names, and the two belong together
-- when all that is left of one is in the other, and neither fits any other. names, parts: lists; the answer: the number in names -> the number in parts.
local FILL = { the = true, a = true, an = true, of = true, to = true, at = true, ["in"] = true, on = true, ["and"] = true }
local function apartBy(list) -- what sets each of them apart: { word = true }
  local sets, times = {}, {}
  for i, name in ipairs(list) do
    sets[i] = {}
    for w in name:gmatch("%S+") do if not FILL[w] and not sets[i][w] then sets[i][w] = true; times[w] = (times[w] or 0) + 1 end end
  end
  if #list > 1 then for _, set in ipairs(sets) do for w in pairs(times) do if times[w] == #list then set[w] = nil end end end end
  return sets
end
local function within(a, b) if not next(a) then return false end for w in pairs(a) do if not b[w] then return false end end return true end
local matched = {} -- the last answer for each two lists
local function match(names, parts)
  local key = table.concat(names, "|") .. "#" .. table.concat(parts, "|")
  if matched[key] then return matched[key] end
  local out, taken = {}, {}
  for i, name in ipairs(names) do for k, part in ipairs(parts) do if name ~= "" and part == name and not taken[k] and not out[i] then out[i], taken[k] = k, true end end end
  local a, b = apartBy(names), apartBy(parts)
  for same = 1, 0, -1 do -- first the very same words (Firegut Ogre beside Firegut Ogre Mage), then one's among the other's
    local fits, of = {}, {}
    for i in ipairs(names) do for k in ipairs(parts) do if not out[i] and not taken[k] then
      local x, y = within(a[i], b[k]), within(b[k], a[i])
      if x and y or same == 0 and (x or y) then fits[i] = fits[i] and 0 or k; of[k] = (of[k] or 0) + 1 end
    end end end
    for i, k in pairs(fits) do if k > 0 and of[k] == 1 then out[i], taken[k] = k, true end end
  end
  -- as many lines as parts, and all but one of each known: the last two belong together (Night Web Spider beside Young Night Web Spider)
  if #names == #parts then
    local i, k, left, had = 0, 0, 0, {}
    for j in ipairs(names) do if out[j] then had[out[j]] = true else i, left = j, left + 1 end end
    for j in ipairs(parts) do if not had[j] then k = j end end
    if left == 1 and #names > 1 then out[i] = k end
  end
  matched[key] = out
  return out
end
-- which of a list of parts' names objective i of the quest is (nil: none of them)
local function which(objs, i, parts)
  local names = {}
  for k, o in ipairs(objs) do names[k] = worded(o) end
  return match(names, parts)[i] -- (of two parts with one name the first line has the first)
end
local function routePart(st, objs, i)
  if not st.parts then return nil end
  local names, keys = {}, {}
  for k in pairs(st.parts) do keys[#keys + 1] = k end
  table.sort(keys)
  for k, name in ipairs(keys) do names[k] = N.norm(name) end
  local k = which(objs, i, names)
  local p = k and st.parts[keys[k]]
  return p and { npc = p.npc, zone = p.zone or st.zone, x = p.x, y = p.y } or nil
end
local function partSpot(st, q, i, objs)
  local o, n = objs[i], #objs
  local C = ns.Collector
  local h = C and C.hotspot(q.id or q.title, i)
  if h and h.n >= 3 then return { zone = h.zone, x = h.x, y = h.y, real = true } end
  local said = routePart(st, objs, i)
  if said then return said end
  local id = q.id or st.qk
  local row = ns.QuestSpots and type(id) == "number" and (ns.QuestSpots[id] or ns.QuestSpots[N.canon(id)])
  if row then
    -- by its name; a part the page has no name for, by its place in the list and how many it wants; and so are all of them where the log
    -- has other words for every one
    local k, placed, names, spotsOf, inTurn = 0, nil, {}, {}, true
    for need, part, spots in row:gmatch("(%d+) ?([^=;]*)=([^;]*)") do
      k = k + 1
      names[k], spotsOf[k] = part, spots
      if tonumber(need) ~= (objs[k] and (objs[k].need or 1)) then inTurn = false end
      if k == i and part == "" and tonumber(need) == o.need then placed = spots end
    end
    local at = which(objs, i, names)
    if not at and k == n and inTurn then
      local any = false
      for j in ipairs(objs) do any = any or which(objs, j, names) ~= nil end
      if not any then placed = spotsOf[i] end
    end
    local hit = at and spotsOf[at] or (k == n and placed) or ""
    local first
    for z, x, y in hit:gmatch("(%d+),([%d.]+),([%d.]+)") do
      local p = { zone = ns.QuestZones[tonumber(z)], x = tonumber(x), y = tonumber(y) }
      if p.zone == st.zone then return p end
      first = first or p
    end
    if first then return first end
  end
  if h then return { zone = h.zone, x = h.x, y = h.y, real = true } end
end
-- Parts that lie in several zones (Storm, Earth, and Fire: four zones on two continents) are done in the order that
-- is quickest from where you are, through all of them and on to the hand-in; Roads.lua has the times. The choice is
-- made again when a part is finished, when you come into another zone, a level up or learn a flight path, and then
-- only changes if that saves more than a minute. A part in the zone you stand in is done while you are there,
-- unless coming back for it saves more than three; one you have begun there is finished first. Returns the zone to do next, or nil where
-- the times can't be told.
local SWITCH, HERE = 60, 180
local function started(e) return (tonumber(e.o.have) or 0) > 0 end
local picks = {} -- the quest's id -> { key, zone }
local function handIn(st)
  local side = UnitFactionGroup and UnitFactionGroup("player")
  for _, s in ipairs(st.arc and st.arc.steps or {}) do
    if s.a == "turnin" and s.qk == (st.qk or st.ofk) and s.zone and s.x and (not s.faction or s.faction == side) then return s end
  end
end
local function held() return UnitOnTaxi and UnitOnTaxi("player") or N.down() end -- (in the air, and dead, it stays the part it was)
local function nextZone(st, q, open)
  local at, zones, mask = {}, {}, {}
  for _, e in ipairs(open) do
    mask[#mask + 1] = e.i
    if e.p and e.p.zone and not at[e.p.zone] then at[e.p.zone] = e.p; zones[#zones + 1] = e.p.zone end
  end
  local Tr, Ro = ns.Travel, ns.Roads
  if not (Tr and Ro and Tr.place) then return nil end
  local prev = picks[q.id or q.title]
  if prev and not at[prev.zone] then prev = nil end
  if prev and held() then return prev.zone end
  local here = Tr.map.quick()
  if not here then return prev and prev.zone end
  local key = table.concat({ table.concat(mask, ","), here.zone or "?", Tr.version or 0, UnitLevel("player") }, "|")
  if prev and prev.key == key then return prev.zone end
  for _, e in ipairs(open) do
    if e.p and e.p.zone == here.zone and (not prev or prev.zone == here.zone) and started(e) then
      picks[q.id or q.title] = { key = key, zone = here.zone }
      return here.zone
    end
  end
  -- how long from each to each, you being 0 and the hand-in the last
  local home = handIn(st)
  local spots = { [0] = Tr.place({ zone = here.zone, x = here.x, y = here.y, cont = here.cont, cx = here.cx, cy = here.cy }) }
  for k, z in ipairs(zones) do spots[k] = Tr.place({ zone = z, x = at[z].x, y = at[z].y }) end
  local last = #zones
  if home then last = last + 1; spots[last] = Tr.place({ zone = home.zone, x = home.x, y = home.y }) end
  local secs = {}
  for a = 0, #zones do
    secs[a] = {}
    for b = 1, last do
      if a ~= b then
        secs[a][b] = Ro.seconds(spots[a], spots[b])
        if not secs[a][b] then return prev and prev.zone end
      end
    end
  end
  local best, first, used = math.huge, nil, {}
  local function go(a, n, total, lead)
    if total >= best then return end
    if n == #zones then
      if last > n then total = total + secs[a][last] end
      if total < best then best, first = total, lead end
      return
    end
    for b = 1, #zones do
      if not used[b] then
        used[b] = true
        local less = n > 0 and 0 or (zones[b] == here.zone and HERE) or (prev and prev.zone == zones[b] and SWITCH) or 0
        go(b, n + 1, total + secs[a][b] - less, lead or b)
        used[b] = false
      end
    end
  end
  if #zones <= 6 then go(0, 0, 0, nil)
  else -- too many orders to try them all: the nearest
    for b = 1, #zones do if secs[0][b] < best then best, first = secs[0][b], b end end
  end
  picks[q.id or q.title] = { key = key, zone = zones[first] }
  return zones[first]
end
-- Of the parts in one zone the nearest comes first, and after it the nearest to where you stand then ("pointing to the closest one every time", the
-- owner, 2026-12-31, about the three Witherbark Cages; and three days before, about Kurzen's Mystery: "The guide is routing me to the second and
-- third troll legends when the path takes the player right past the first troll legend"). Until 2.28.1 it was the order with the shortest walk
-- through all of them to the hand-in, which could begin with a farther one. Straight lines, in yards. It is worked out again once you have strayed (STRAY
-- yards), and then another part has to be nearer by more than CLEARLY. Parts BESIDE one another are one place. A part you have begun is finished
-- first while you are within ROUND yards of its place: among the murlocs, three heads of eight in the bag, a few steps to the west
-- turned the arrow to the manure of the same quest (2026-12-29).
local BESIDE, STRAY, CLEARLY, ROUND = 60, 40, 60, 250
local walks = {} -- the quest's id -> { key, x, y (where you stood), i (the part) }
local function yards(p)
  local size = ns.TravelData and ns.TravelData.size and ns.TravelData.size[p.cont or 0]
  if size and p.cx then return p.cx * size[1], p.cy * size[2] end
end
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
-- the part to do next of those in this zone, or nil where there is nothing to choose
local function nextPart(st, q, open, zone)
  local Tr, spots, mask, cont = ns.Travel, {}, {}, nil
  if not (Tr and Tr.place and zone) then return nil end
  for _, e in ipairs(open) do
    if e.p and e.p.zone == zone and e.p.x then
      local p = Tr.place({ zone = zone, x = e.p.x, y = e.p.y })
      local x, y = yards(p)
      if not x then return nil end
      cont = p.cont
      local s, with = { x = x, y = y, e = e, begun = started(e) }, false
      for _, o in ipairs(spots) do if apart(o, s) <= BESIDE then with = true; o.begun = o.begun or s.begun end end
      if not with then spots[#spots + 1] = s; mask[#mask + 1] = e.i end
    end
  end
  if #spots < 2 then return nil end
  local prev = walks[q.id or q.title]
  local old
  for k, s in ipairs(spots) do if prev and s.e.i == prev.i then old = k end end
  if old and held() then return spots[old].e end
  local here, me = Tr.map.quick(), nil
  if here then
    local p = Tr.place({ zone = here.zone, x = here.x, y = here.y, cont = here.cont, cx = here.cx, cy = here.cy })
    local x, y = yards(p)
    if x and p.cont == cont then me = { x = x, y = y } end
  end
  local key = zone .. "|" .. table.concat(mask, ",") .. (me and "" or "|far")
  if old and prev.key == key and (not me or apart(me, prev) <= STRAY) then return spots[old].e end
  local on -- the part you are at: of those you have begun the one the arrow led to, or else the nearest
  for k, s in ipairs(me and spots or {}) do
    if s.begun and apart(me, s) <= ROUND and not (on and (on == old or k ~= old and apart(me, spots[on]) <= apart(me, s))) then on = k end
  end
  local from, first = me, on
  if not from and st.x then -- (you are on the other continent: the one the step's own place is nearest to)
    local x, y = yards(Tr.place({ zone = st.zone, x = st.x, y = st.y }))
    from = x and { x = x, y = y } or nil
  end
  local best = math.huge
  for k, s in ipairs(on and {} or spots) do
    local d = from and apart(from, s) - (k == old and CLEARLY or 0) or k
    if d < best then best, first = d, k end
  end
  walks[q.id or q.title] = { key = key, x = me and me.x or 0, y = me and me.y or 0, i = spots[first].e.i }
  -- (you went another way, so the arrow turns: the tracker's line goes with it)
  if old and old ~= first and prev.key == key and ns.after then
    local cur = N.latest and N.latest()
    if cur and cur.step and cur.step.qk == st.qk then ns.after(0, function() ns.fire("CE_PROGRESS") end) end
  end
  return spots[first].e
end
-- the step's own spot is where one of the parts is done: nothing but the first of them
local OWN = 150
local function ownPart(st, open)
  local Tr = ns.Travel
  local x, y = yards(Tr.place({ zone = st.zone, x = st.x, y = st.y }))
  if not x then return false end
  for _, e in ipairs(open) do
    if e.p and e.p.zone == st.zone and e.p.x then
      local a, b = yards(Tr.place({ zone = e.p.zone, x = e.p.x, y = e.p.y }))
      if a and math.sqrt((a - x) ^ 2 + (b - y) ^ 2) <= OWN then return true end
    end
  end
  return false
end
-- Also says which objective that is, for parts in several zones the zone of each one left ({ [i] = zone }), and whether the arrow leads to
-- one of several places in this zone.
function A.part(st)
  if not st or not (st.a == "do" and st.q or st.doneId) then return nil end
  local q = entryFor(st, log())
  if not q or q.complete then return nil end
  local objs = objectives(q)
  if #objs < 2 and not st.doneId then return nil end
  -- the thing the other parts are done with, wherever they are ("the player (and the guide) need to collect the Mana Sieve first, so the arrow should
  -- point there first", the owner, 2026-12-31, about Powering the Pylons)
  for i, o in ipairs(st.first and objs or {}) do
    local firsts = {}; for name in st.first:gmatch("[^;]+") do firsts[#firsts + 1] = N.norm(name) end
    if which(objs, i, firsts) then
      local p = not o.done and partSpot(st, q, i, objs)
      if p then return p, i, nil, true end
    end
  end
  -- until a part is finished the step's own spot is where to begin (if it has one, and it is no part's own)
  local begun, open = st.doneId or not st.x, {}
  for i, o in ipairs(objs) do
    if o.done then begun = true else open[#open + 1] = { i = i, o = o, p = partSpot(st, q, i, objs) } end
  end
  local zones, one, several = {}, nil, false
  for _, e in ipairs(open) do
    local z = e.p and e.p.zone
    zones[e.i] = z
    if z and one and one ~= z then several = true end
    one = one or z
  end
  local zone = several and nextZone(st, q, open) or nil
  if zone or not several then
    local e = (begun or (zone or one) ~= st.zone or ownPart(st, open)) and nextPart(st, q, open, zone or one) or nil
    if e then return e.p, e.i, several and zones or nil, true end
  end
  if not several then zones = nil end
  for _, e in ipairs(open) do
    if not zone or zones[e.i] == zone then
      if not begun and (not zone or zone == st.zone) then return routePart(st, objs, e.i), e.i, zones end -- (unless the route names this very part)
      if e.p then return e.p, e.i, zones end
    end
  end
end

-- ---------- where the game itself marks a quest ----------
-- For some quests nobody has written down where they are done (an escort, a fight, the newest ones). The client draws every quest of your log on
-- the map of its zone and says where (C_QuestLog.GetQuestsOnMap), so the arrow has that. Read once for each reading of the log; a quest it has no
-- mark for yet is asked about again after AGAIN seconds (the marks of a quest just taken come a little later).
local AGAIN = 10
local marks, marksOf = {}, nil -- quest id -> the place, or { at = when it had none }
function A.marked(st)
  local get = C_QuestLog and C_QuestLog.GetQuestsOnMap
  local list = log()
  local q = get and entryFor(st, list)
  if not (q and q.id) or (st.a == "do") == (q.complete and true or false) then return nil end
  if marksOf ~= list then marks, marksOf = {}, list end
  local was, now = marks[q.id], GetTime and GetTime() or 0
  if was and (was.x or now - was.at < AGAIN) then return was.x and was or nil end
  marks[q.id] = { at = now }
  local loc = ns.readLocation and ns.readLocation() or {}
  local asked = {}
  for _, zone in ipairs({ st.zone or st.arc and st.arc.zone or loc.zone, loc.zone }) do
    local map = zone and not asked[zone] and ns.zoneMapId(zone)
    asked[zone or 0] = true
    local ok, on = nil, nil
    if map then ok, on = pcall(get, map) end
    for _, p in ipairs(ok and type(on) == "table" and on or {}) do
      if type(p) == "table" and ns.plain(p.questID) == q.id then
        local x, y = ns.plain(p.x), ns.plain(p.y)
        if type(x) == "number" and type(y) == "number" and x > 0 and x < 1 and y > 0 and y < 1 then
          marks[q.id] = { npc = st.npc, zone = zone, x = x * 100, y = y * 100, marked = true }
          return marks[q.id]
        end
      end
    end
  end
end

-- Somebody to talk to, to walk with or to bring something to: "Speak with Hilda the Breaker", "Escort Miran to the excavation site", "Buy Soothing Spices from
-- Micha Yance". The game counts some of these like a kill. Whom such a sentence names is found among the names the guide knows (NpcIds.lua), the longest
-- first; not one that only says where from ("past Kolkar Centaur Village"). Answers: is it such a sentence, and the names in it.
local TALK = {}
for how, list in pairs({ to = "speak talk listen ask deliver bring return report give show meet greet warn inform consult buy spoken",
  along = "escort protect guard follow accompany help free rescue", at = "find question convince challenge" }) do
  for w in list:gmatch("%a+") do TALK[w] = how end
end
local SAID = { speak = true, talk = true, ask = true, buy = true, escort = true } -- (of these alone the guide's own words are read: they say much besides)
local FROM = { from = true, past = true, dun = true, of = true }
local told = {} -- sentence -> { which kind of such a sentence (to, along, at) or false, names }
local function people(text, ours)
  local key = (ours and "+" or "") .. text
  local t = told[key]
  if t then return t[1], t[2] end
  local words, such, names, had = {}, false, {}, {}
  for w in text:gmatch("%S+") do words[#words + 1] = w end
  local buy = false
  for i, w in ipairs(words) do
    local plain = w:lower():gsub("[^%a]", "")
    if (ours and SAID or TALK)[plain] and not (i > 1 and w:match("^%u")) then such = such or TALK[plain] end -- (a verb, not a word of somebody's name)
    if plain == "buy" then buy = true end
  end
  local i = 1
  while such and i <= #words do
    local step = 1
    if words[i]:match('^[%("]*%u') then
      for j = math.min(#words, i + 5), i, -1 do
        local name = table.concat(words, " ", i, j)
        for _, n in ipairs({ name, (name:gsub("^%(+", ""):gsub("[%.,:;%)%?!]+$", "")) }) do
          if (ns.NpcIds or {})[n] then
            local before = i > 1 and words[i - 1]:lower() or ""
            if not (FROM[before] and not buy) and not had[n] then had[n] = true; names[#names + 1] = n end
            step = j - i + 1
            break
          end
        end
        if step > 1 or had[(words[i]:gsub("[%.,:;%)%?!]+$", ""))] then break end
      end
    end
    i = i + step
  end
  told[key] = { such, names }
  return such, names
end
A.people = people
-- "Kobold Vermin slain: 3/10": the name of what to kill. What the game only counts like a kill says it in other words ("Peons Awoken", "Skunks
-- repelled"): no name, and nothing to kill.
local function mobName(o)
  if o.kind ~= "monster" or o.done then return nil end
  local t, n = counted(o):gsub("%s+slain$", "")
  if n == 0 then t, n = t:gsub("%s+killed$", "") end
  if n == 0 or t == "" then return nil end
  return t
end
local quester -- name -> the quests they have to do with
local function questers()
  if not quester then
    quester = {}
    for _, r in ipairs(ns.Routes or {}) do for _, arc in ipairs(r.arcs) do for _, st in ipairs(arc.steps) do
      if st.npc and not st.drop then
        local t = quester[st.npc] or {}
        quester[st.npc] = t
        for _, id in ipairs(type(st.id) == "table" and st.id or { st.id }) do t[id] = true end
      end
    end end end
  end
  return quester
end
A.questers = questers
-- Done to somebody who is no enemy: "Sentinel Shaya healed", "Captive freed". (The few who are freed by killing them stand in QuestLook.)
local GOOD = {}
for w in ("healed cured treated tended bandaged fed soothed calmed comforted revived resurrected awoken awakened woken rescued saved freed released escorted protected "
  .. "helped aided assisted met greeted found recruited enlisted informed warned tamed blessed"):gmatch("%a+") do GOOD[w] = true end
local function gentle(text) return GOOD[(text:match("(%a+)%s*$") or ""):lower()] or false end
-- Whom such a line means. First what is written down by hand (QuestLook, in QuestMobs.lua): the owner, 2026-12-31: "the quest Screecher Spirits needs
-- to target Rogue Vale Screechers, not Screecher Spirits". Failing that, for a line counted like a kill, a name the guide knows that stands in it
-- ("Wind Hollow freed"); who gives or takes quests, or has something good done to them, is a friend. Answers a list of { name, friend = nobody to kill }, empty for a thing or a place; nil: the line speaks for itself.
local inLine = {} -- line -> the names in it
local function named(text)
  local l = inLine[text]
  if l then return l end
  local words, i = {}, 1
  l = {}
  for w in text:gmatch("%S+") do words[#words + 1] = w end
  while i <= #words do
    local step = 1
    if words[i]:match("^%u") then
      for j = math.min(#words, i + 5), i, -1 do
        local name = table.concat(words, " ", i, j)
        if (ns.NpcIds or {})[name] then l[#l + 1] = { name = name, friend = questers()[name] ~= nil or gentle(text) }; step = j - i + 1; break end
      end
    end
    i = i + step
  end
  inLine[text] = l
  return l
end
local function meant(q, o)
  if o.done then return nil end
  local key = N.norm(counted(o))
  for row in ((ns.QuestLook or {})[q.id or 0] or ""):gmatch("[^|]+") do
    local words, who = row:match("^(.-)=(.*)$")
    if words == "" and o.kind ~= "item" or words ~= "" and key:find(words, 1, true) then
      local out = {}
      for name in who:gmatch("[^;]+") do out[#out + 1] = { name = name:gsub("^%+", ""), friend = name:sub(1, 1) == "+" } end
      return out
    end
  end
  if o.kind == "monster" and not mobName(o) and not people(counted(o)) then
    for row in ((ns.QuestMobs or {})[q.id or 0] or ""):gmatch("[^|]+") do if row:match("^%d+ (.-)=") == key then return nil end end -- (its page names them)
    local l = named(counted(o))
    return #l > 0 and l or nil
  end
end
A.meant = meant
-- An objective that asks for an item names the item, not who carries it: that comes from ForeverDB's quest pages
-- (QuestMobs.lua, by the quest's number). Which of the quest's items it is, its name tells, or what this client calls
-- the item of that number; where the quest has only the one item, nothing has to (only). Empty for an item nobody is
-- listed for. A quest's page also names who gives it or takes it back, and who hands out its item: whoever the guide's routes send you to (to
-- take a quest, to hand one in, to buy, to rest) is nobody to kill. The second answer: who of them to go to for it, which is none of them where the quest's own people are among the names
-- (the page only says who it belongs to), but always somebody the line itself names ("Tazzik confronted").
local function carriers(q, o, name, only)
  local names, rows, hit = {}, {}, nil
  if o.done then return names, {} end
  local key = N.norm(name or counted(o))
  for row in ((ns.QuestMobs or {})[q.id or 0] or ""):gmatch("[^|]+") do
    local item, word, who = row:match("^(%d+) (.-)=(.*)$")
    if who then
      rows[#rows + 1] = who
      local called = item ~= "0" and ns.getItemInfo and ns.plain((ns.getItemInfo(tonumber(item)))) or nil
      if not hit and key ~= "" and (word == key or (type(called) == "string" and N.norm(called) == key)) then hit = who end
    end
  end
  if not hit and only and #rows == 1 then hit = rows[1] end
  local folks, own = {}, false
  for who in (hit or ""):gmatch("[^;]+") do
    local theirs = questers()[who] or who:find("^Innkeeper ") and {}
    if theirs then folks[#folks + 1] = who; own = own or theirs[q.id or 0] else names[#names + 1] = who end
  end
  local go = {}
  for _, who in ipairs(folks) do if key:find(N.norm(who), 1, true) or #names == 0 and not own then go[#go + 1] = who end end
  return names, go
end

-- ---------- who the step wants ----------
-- name -> { name, kind = "npc" | "kill", one = a single target, here = false: only wanted in another zone }; the same by the NPC's number (NpcIds.lua); and the
-- names in order
local wanted, wantedId, wantList = {}, {}, {}
local here, about = true, nil -- (what is being gathered is wanted in the zone you are in; the quest it is for)
local own, quiet = nil, nil -- (it is the arrow's own; nothing is said when they come in sight)
local called = {} -- name -> what this client calls that NPC, once one was in sight
local function want(name, kind, one, id, at)
  if type(name) ~= "string" then return end
  name = name:gsub("^%s+", ""):gsub("%s*%([^()]*%)%s*$", ""):gsub("%s+$", "") -- ("Thor (gryphon master)" is Thor)
  if name == "" then return end
  local w = wanted[name]
  if not w then
    w = { name = name, kind = kind, one = one, here = here, about = about, own = own, quiet = quiet }
    wanted[name] = w
    wantList[#wantList + 1] = name
  end
  w.here = w.here or here
  w.quiet = w.quiet and quiet
  w.at = w.at or at and at.x and at or nil
  local ids = (ns.NpcIds or {})[name]
  for _, i in ipairs(type(ids) == "table" and ids or { ids }) do wantedId[i] = wantedId[i] or w end
  if id then wantedId[id] = wantedId[id] or w end
end
-- Is this unit one of them? Its number says so, whatever the client calls it. One of a wanted name whose number the
-- guide has never heard of counts too: Forever has NPCs no list has yet.
local function unitWanted(unit)
  local id, name = ns.unitId(unit), ns.plain(UnitName(unit))
  if type(name) ~= "string" or name == "" then name = nil end
  local w = id and wantedId[id] or name and wanted[name] or nil
  if w and name and name ~= w.name then called[w.name] = name end
  return w, name
end
-- the creatures whose death counts for what a quest of your log still wants, by name (Nav.lua: which quests are one job)
function A.prey(q)
  local out, objs, items = {}, q and not q.complete and objectives(q) or {}, 0
  for _, o in ipairs(objs) do if o.kind == "item" then items = items + 1 end end
  for _, o in ipairs(objs) do
    local name, look = mobName(o), meant(q, o)
    if name and not look then out[N.norm(name)] = true end
    for _, w in ipairs(look or {}) do if not w.friend then out[N.norm(w.name)] = true end end
    if look then -- (that is all of them)
    elseif o.kind == "item" or o.text:find("slain") or not (people(counted(o)) or gentle(counted(o))) then
      for _, who in ipairs(carriers(q, o, name, items == 1 and o.kind == "item")) do out[N.norm(who)] = true end
    end
  end
  for _, who in ipairs(ns.Tools and ns.Tools.prey(q) or {}) do out[N.norm(who)] = true end -- (who has the key or the lure)
  return out
end
-- the people the quest's open lines name, and those its step's own words do ("Buy Soothing Spices from Micha Yance"). A line that names nobody the guide knows
-- may mean who gives the quest or takes it back, by a part of the name: "Escort Galen out of the Fallow Sanctuary" is Galen Goodward's.
local function plainly(w) return (w:lower():gsub("[^%w]", "")) end
local function folk(st, q, objs)
  local p, open, met = N.place(st), 0, {}
  local function put(names) for _, who in ipairs(names) do if not met[who] then want(who, "npc", true, nil, p) end end end
  for _, o in ipairs(objs) do
    if o.done then
      local such, names = people(counted(o))
      if such then for _, who in ipairs(names) do met[who] = true end end -- (that is done: the guide's own words may still name them)
    end
  end
  for _, o in ipairs(objs) do
    if not o.done then
      open = open + 1
      local such, names = people(counted(o))
      if meant(q, o) then such = nil end
      if such and o.kind ~= "item" and not o.text:find("slain") then
        put(names)
        if #names == 0 and such == "along" then
          local line = {}
          for w in counted(o):gmatch("%S+") do line[plainly(w)] = true end
          for _, s in ipairs(st.arc and st.arc.steps or {}) do
            if s.npc and s.qk == st.qk and s.a ~= "do" then
              for w in s.npc:gmatch("%S+") do if #plainly(w) > 3 and line[plainly(w)] then put({ s.npc }); break end end
            end
          end
        end
      end
    end
  end
  if open > 0 or #objs == 0 then
    for sentence in (tostring(st.text or "") .. " "):gmatch("(.-[%.!%?;] )") do
      local such, names = people((sentence:gsub("%s+$", "")), true)
      if such then put(names) end
    end
  end
end
-- Is it somebody? Not a poster, a barrel or a grave (Nav.lua), nor a place ("Camp Taurajo"), nor only what somebody is ("your Hunter trainer").
local function somebody(st, p)
  if p.npcId then return true end
  if N.thing(st) or p.npc:find("^%l+ .*[Tt]rainer$") or p.npc:find("%sflight master$") then return false end
  return st.a ~= "go" or st.path or st.home or (ns.NpcIds or {})[p.npc] ~= nil
end
local function gather(st, list)
  if not st then return end
  -- the step's own NPC is someone to talk to (on a "do" step too: a vendor to buy from); the enemies come from
  -- the quest's objectives
  local p = N.place(st)
  if p and p.npc and somebody(st, p) then want(p.npc, "npc", true, p.npcId, p) end
  if p and p.npc and st.a == "accept" and p.npc:find("^%l+ .*[Tt]rainer$") then -- ("your Hunter trainer": whichever of them is where you are)
    for _, e in ipairs(ns.Training and ns.Training.here() or {}) do want(e.name, "npc", true, e.id, e) end
    local _, names = people("Ask " .. tostring(st.text or ""), true)
    for _, who in ipairs(names) do want(who, "npc", true) end
  end
  if st.a == "accept" and st.drop and not p.use then
    for who in tostring(st.hunt ~= "object" and st.from or ""):gmatch("[^;]+") do want(who, "kill", st.hunt and not st.from:find(";", 1, true)) end
  end
  if st.a == "do" or st.doneId then
    local q = entryFor(st, list)
    if q and not q.complete then
      for _, w in ipairs(ns.Tools and ns.Tools.who(st) or {}) do want(w.name, w.kill and "kill" or "npc", true) end -- (who has the key or the lure: first)
      local objs, items = objectives(q), 0
      for _, o in ipairs(objs) do if o.kind == "item" then items = items + 1 end end
      for _, o in ipairs(objs) do
        local name, look = mobName(o), meant(q, o)
        if name and not look then want(name, "kill", o.need == 1) end
        for _, w in ipairs(look or {}) do
          local was = quiet
          quiet = quiet or o.need ~= 1 or #look > 1 -- (a herd: no line across the screen for each)
          want(w.name, w.friend and "npc" or "kill", o.need == 1 and #look == 1)
          quiet = was
        end
        local names, go = {}, {}
        if not look then names, go = carriers(q, o, name, items == 1 and o.kind == "item") end
        local such, named = nil, {}
        if look then such = "look"
        elseif o.kind ~= "item" and not o.text:find("slain") then such, named = people(counted(o)) end
        if not such or such == "at" and #named == 0 then
          for _, who in ipairs(names) do want(who, o.kind ~= "item" and gentle(counted(o)) and "npc" or "kill", o.need == 1 and #names == 1) end
          for _, who in ipairs(go) do want(who, "npc", true) end
        elseif such == "to" and #named == 0 then -- ("Speak with the Innkeeper": who that is, the quest's page says)
          for _, list in ipairs({ names, go }) do for _, who in ipairs(list) do want(who, "npc", true) end end
        end
      end
      folk(st, q, objs)
    end
  end
end
-- The step's quest as orders: { text, count = "3/10", now = the part the arrow leads to, zone }, what is finished left out. The second answer
-- says that the game's own words for a part don't tell what to do ("Peons Awoken").
function A.orders(st)
  local objs, q = A.objectives(st)
  if not objs then return nil, true end
  local out, items, plain = {}, 0, #objs == 0
  local _, now, zones, one = A.part(st)
  -- a key or a tool that is used somewhere else (Tools.lua): that comes first, and the line of the log that only says the same again is left out
  local Tl, tool, got = ns.Tools, nil, nil
  if Tl then tool, got = Tl.order(st) end
  if tool then out[1] = { text = tool, count = got, now = true }; now, zones, one, plain = nil, nil, nil, false end
  for _, o in ipairs(objs) do if o.kind == "item" then items = items + 1 end end
  for i, o in ipairs(objs) do
    if not o.done and not (tool and Tl.covers(st, q, o, #objs)) then
      local look = meant(q, o)
      local name, need, t = not look and mobName(o) or nil, tonumber(o.need), nil
      local who, go = {}, {}
      if not look and o.kind == "item" then who, go = carriers(q, o, nil, items == 1) end
      if name then t = "Kill " .. name
      elseif #who > 0 then
        t = "Loot " .. counted(o) .. " from " .. (#who == 1 and who[1] or #who == 2 and (who[1] .. " or " .. who[2]) or (who[1] .. ", " .. who[2] .. (#who == 3 and (" or " .. who[3]) or " and others")))
      elseif #go > 0 then t = "Get " .. counted(o) .. " from " .. go[1]
      else
        t = counted(o); plain = not tool
        local said, names = N.norm(t .. " " .. tostring(st.text or "")), {}
        for _, w in ipairs(look or {}) do if not said:find(N.norm(w.name), 1, true) then names[#names + 1] = w.name end end
        if #names > 0 and #names == #look then t = t .. " (" .. table.concat(names, ", ", 1, math.min(3, #names)) .. (#names > 3 and " and others" or "") .. ")" end
      end
      if t == "" then t = o.text end
      out[#out + 1] = { text = t, count = need and need > 1 and ((tonumber(o.have) or 0) .. "/" .. need) or nil,
        now = (zones or one) and i == now or nil, zone = zones and zones[i] or nil }
    end
  end
  return out, plain
end
-- the names for the step in hand and the gold lines, the step's own first
function A.targets()
  wanted, wantedId, wantList = {}, {}, {}
  local cur = N.latest()
  if cur then
    local list = log()
    local inside = IsInInstance and IsInInstance() and true or false
    local function take(st, in_) if st then here, about = in_ and inside or N.isHere(st), st.q; gather(st, list) end end
    local fm = ns.Flights and ns.Flights.master(ns.Travel.master(cur.step)) -- whom the arrow leads to for a flight or his path
    if fm then
      local loc = ns.readLocation()
      here, about = not loc or loc.zone == fm.zone or loc.realZone == fm.zone, "Flight master"
      own = true; want(fm.name, "npc", true, fm.id); own = nil
    end
    own = true; take(cur.step, true); own = nil
    for _, st in ipairs(cur.together or {}) do take(st, true) end
    take(cur.classSide); take(cur.dungeonSide, true); take(cur.side)
    quiet = true -- (who else is to be talked to around here: a button and a star, but no line across the screen for each)
    for _, st in ipairs(cur.folk or {}) do take(st) end
    here, about, quiet = true, nil, nil
  end
  local home = ns.Hearth and ns.Hearth.tip() -- the innkeeper to set your home with
  if home then want(home.inn.name, "npc", true, home.inn.id, home.inn) end
  local trainer = ns.Training and ns.Training.tip() -- your trainer, right by your way
  if trainer then want(trainer.name, "npc", true, trainer.id, trainer) end
  return wantList
end
function A.wants(name) return wanted[name] end
-- the same as a list: { name, kind, one, here, shown = what this client calls them }
function A.list()
  local out = {}
  for i, name in ipairs(wantList) do out[i] = wanted[name]; out[i].shown = called[name] or name end
  return out
end

-- A line across the screen, in the game's own place for them. The game lets one fade after a few seconds; the guide's stay twice as long
-- ("The splash/flash notifications need to last twice as long", the owner, 2026-12-29): when the line is about to fade its time begins anew, and once
-- more when it would have been gone; one that others have pushed out comes back. kind: of these only the newest is held ("New target" is no news
-- once there is a newer one).
local LINES, lines, newest = 7201000, 0, {} -- the guide's own numbers for its lines in the game's frame
local function say(msg, kind)
  A.said = msg
  local f = UIErrorsFrame
  if not (f and f.AddMessage) then ns.print(msg); return end
  lines = lines + 1
  local n, id = lines, LINES + lines % 20
  if kind then newest[kind] = n end
  local function put() f:AddMessage(msg, 1, 0.82, 0, 1, id) end
  local function secs(what, or1)
    local ok, v = pcall(function() return tonumber(ns.plain(f[what](f))) end)
    return ok and v and v > 0 and v or or1
  end
  local function hold()
    if kind and newest[kind] ~= n then return end
    local ok, there = pcall(function()
      if f:HasMessageByID(id) then f:ResetMessageFadeByID(id); return true end
    end)
    if not (ok and there) then put() end
  end
  put()
  local stay, fade = secs("GetTimeVisible", 5), secs("GetFadeDuration", 1)
  ns.after(math.max(0.1, stay - 0.2), hold)
  ns.after(stay + fade, hold)
end
A.say = say
-- A longer message in the same colour, right below that place, with room for two lines and time to read them. It goes to the chat as well.
local SHOWN = 20 -- seconds
local banner
function A.tell(msg)
  if not banner then
    banner = CreateFrame("Frame", "JLGNotice", UIParent)
    banner:SetSize(600, 60)
    if UIErrorsFrame and UIErrorsFrame.AddMessage then banner:SetPoint("TOP", UIErrorsFrame, "BOTTOM", 0, -4) -- (some interfaces move that)
    else banner:SetPoint("TOP", UIParent, "TOP", 0, -180) end
    banner:SetFrameStrata("HIGH")
    banner.text = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    banner.text:SetPoint("TOP", banner, "TOP", 0, 0)
    banner.text:SetWidth(600)
    if banner.text.SetTextColor then banner.text:SetTextColor(1, 0.82, 0) end
    banner:SetScript("OnUpdate", function(self, passed)
      self.left = self.left - (passed or 0)
      if self.left <= 0 then self:Hide() elseif self.left < 1 then self:SetAlpha(self.left) end
    end)
    A.banner = banner
  end
  banner.left = SHOWN
  banner.text:SetText(msg)
  banner:SetAlpha(1); banner:Show()
  ns.print(msg)
  A.said = msg
end

-- ---------- marks ----------
-- A star over someone to talk to; a cross, a square and the others, all but the skull, over the step's enemies. They are the
-- guide's own pictures, drawn on the name plates the game shows, and only you see them. The game's own raid marks
-- are out of an addon's reach here: the client forbids SetRaidTarget to addons, and answers the call with a
-- warning on the player's screen (2.14.3 and before made it). The targeting key's macro still places a real one.
-- A unit that carries a raid mark already gets no picture over it.
local NPC_MARK = 1
local KILL_MARKS = { 7, 6, 5, 4, 3, 2 } -- (all but the skull: the owner, 2026-12-30)
local ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local onPlate = {}           -- name plate -> its picture: { frame, tex, mark, guid }
local markOf, marksKept = {}, 0 -- guid -> the mark it was given: an enemy that comes back in sight keeps it
local lastSeen = {}          -- name -> when it was last announced
local function guidOf(unit) return UnitGUID and ns.plain(UnitGUID(unit)) or nil end
-- the plate a unit shows on your screen, if it has one an addon may draw on
local function plateOf(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
  local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  if not ok or type(plate) ~= "table" then return nil end
  if plate.IsForbidden and plate:IsForbidden() then return nil end
  return plate
end
local function wipePlate(plate)
  local p = onPlate[plate]
  if p and p.mark then p.mark, p.guid = nil, nil; p.frame:Hide() end
end
local function draw(plate, mark, guid)
  local p = onPlate[plate]
  if not p then
    local f = CreateFrame("Frame", nil, plate)
    f:SetSize(28, 28)
    f:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    if f.SetFrameLevel and plate.GetFrameLevel then f:SetFrameLevel((plate:GetFrameLevel() or 0) + 20) end
    p = { frame = f, tex = f:CreateTexture(nil, "OVERLAY") }
    p.tex:SetAllPoints()
    onPlate[plate] = p
  end
  if p.mark ~= mark then p.tex:SetTexture(ICON .. mark) end
  p.mark, p.guid = mark, guid
  p.frame:Show()
end
-- the mark of an enemy: the one it had, else the first no other enemy in sight has, else the cross once more
local function killMark(guid)
  local taken = {}
  for plate, p in pairs(onPlate) do
    if p.mark and p.guid ~= guid and (not plate.IsShown or plate:IsShown()) then taken[p.mark] = true end
  end
  local m = markOf[guid]
  if m and not taken[m] then return m end
  m = KILL_MARKS[1]
  for _, k in ipairs(KILL_MARKS) do if not taken[k] then m = k; break end end
  if marksKept > 200 then markOf, marksKept = {}, 0 end
  if not markOf[guid] then marksKept = marksKept + 1 end
  markOf[guid] = m
  return m
end
-- the mark the guide shows over a unit now (nil: none)
function A.markOn(unit)
  local plate = plateOf(unit)
  local p = plate and onPlate[plate]
  return p and p.mark or nil
end
function A.consider(unit)
  if not UnitExists or not ns.plain(UnitExists(unit)) then return end
  local plate = plateOf(unit)
  local w, name = unitWanted(unit)
  -- (what the client hides in a fight or an instance counts as not known)
  if w and UnitIsPlayer and ns.plain(UnitIsPlayer(unit)) then w = nil end
  if w and w.kind == "kill" and UnitIsDead and ns.plain(UnitIsDead(unit)) then w = nil end
  if not w or S().marks == false then
    if plate then wipePlate(plate) end
    return
  end
  if ns.Actions then ns.Actions.seen(w.name, unit) end -- (their picture, for the button that targets them)
  -- say it once: someone to talk to, or the one enemy the step is after
  local now = GetTime()
  if (w.kind == "npc" or w.one) and not w.quiet and not N.down() and (not lastSeen[w.name] or now - lastSeen[w.name] > 120) then -- (nobody talks to a ghost)
    lastSeen[w.name] = now
    say((name or w.name) .. " is here.")
  end
  local a = api()
  if not plate then
    a.mark = a.mark or "no plate" -- seen under the mouse or as a target, with name plates turned off
    return
  end
  local has = GetRaidTargetIndex and GetRaidTargetIndex(unit)
  if not (issecretvalue and issecretvalue(has)) and has ~= nil then wipePlate(plate); return end
  local guid = guidOf(unit) or unit
  local p = onPlate[plate]
  if p and p.mark and p.guid == guid then return end
  wipePlate(plate)
  draw(plate, w.kind == "npc" and NPC_MARK or killMark(guid), guid)
  a.mark, a.marks = "drawn", (a.marks or 0) + 1
end
-- the units the game shows you now: after the step changed, or someone's raid mark did
function A.scan()
  if not next(wanted) then
    for plate in pairs(onPlate) do wipePlate(plate) end
    return
  end
  for i = 1, 40 do A.consider("nameplate" .. i) end
  A.consider("target"); A.consider("mouseover")
end
-- A call the client forbids an addon. None should come up: the last one is kept for the guide's author.
local function refused(addon, func)
  if addon == ADDON then api().refused = ns.VERSION .. " " .. tostring(func) end
end
ns.on("ADDON_ACTION_BLOCKED", refused)
ns.on("ADDON_ACTION_FORBIDDEN", refused)
ns.on("NAME_PLATE_UNIT_ADDED", function(unit) if type(unit) == "string" then A.consider(unit) end end)
ns.on("NAME_PLATE_UNIT_REMOVED", function(unit)
  local plate = type(unit) == "string" and plateOf(unit)
  if plate then wipePlate(plate) end
end)
ns.on("RAID_TARGET_UPDATE", function() A.scan() end)
ns.on("UPDATE_MOUSEOVER_UNIT", function() A.consider("mouseover") end)
ns.on("PLAYER_TARGET_CHANGED", function() A.consider("target") end)

-- ---------- the targeting key ----------
-- Its macro targets each wanted name in turn (the last one found stays your target, so the step's own first name
-- is written last), and then puts a real raid mark on it, which a macro may do and the guide's own code may not.
-- Your target is cleared first, so that a name that isn't near leaves nothing to mark; the old mark comes off,
-- since a mark set twice comes off again; then a cross for what you can attack and a star for anyone else, in a
-- group as well (the owner, 2026-12-30). In a fight it only targets.
local MACRO_MAX = 255
function A.macroText()
  local lines, tail = {}, {}
  local tm = _G.SLASH_TARGET_MARKER1
  if S().marks ~= false and tm then
    lines[1] = "/cleartarget [nocombat]"
    tail[1] = "/stopmacro [combat]"
    tail[2] = tm .. " [exists] 0"
    tail[3] = tm .. " [harm,nodead] 7; [exists,nodead] 1"
  end
  local room = MACRO_MAX
  for _, t in ipairs(lines) do room = room - #t - 1 end
  for _, t in ipairs(tail) do room = room - #t - 1 end
  local names = {}
  for _, name in ipairs(wantList) do
    local line = "/targetexact " .. (called[name] or name)
    if #line + 1 > room then break end
    room = room - #line - 1
    names[#names + 1] = line
  end
  for i = #names, 1, -1 do lines[#lines + 1] = names[i] end
  for _, t in ipairs(tail) do lines[#lines + 1] = t end
  return table.concat(lines, "\n"), #names
end
local function button()
  if A.button ~= nil then return A.button end
  -- (a secure button is made and set up out of a fight: after a /reload in one, it waits for the fight's end)
  if InCombatLockdown and InCombatLockdown() then A.pending = true; return nil end
  local ok, b = pcall(CreateFrame, "Button", "JLGTargetButton", UIParent, "SecureActionButtonTemplate")
  if not ok or not b then
    A.button = false
    api().target = "no secure button"
    return false
  end
  b:RegisterForClicks("AnyUp", "AnyDown") -- (the template acts on the one the game's key-down setting asks for)
  b:SetAttribute("type", "macro")
  b:SetScript("PostClick", function() A.clicked() end)
  A.button = b
  return b
end
-- the macro follows the step; a secure button cannot be changed in a fight, so then it waits for the fight's end
function A.apply()
  local b = button()
  if not b then return end
  if InCombatLockdown and InCombatLockdown() then A.pending = true; return end
  A.pending = nil
  local text, n = A.macroText()
  if text ~= A.macro then
    A.macro, A.macroNames = text, n
    b:SetAttribute("macrotext", text)
  end
end
-- the key was pressed: say what came of it
function A.clicked()
  local now = GetTime()
  if A.clickAt and now - A.clickAt < 0.4 then return end
  A.clickAt = now
  api().target = api().target == "found" and "found" or "pressed"
  ns.after(0.1, function()
    if UnitExists and ns.plain(UnitExists("target")) and unitWanted("target") then
      api().target = "found"
      A.consider("target")
    elseif #wantList == 0 then
      say("This step has nobody to target.")
    else
      say(wantList[1] .. (#wantList > 1 and " and the step's other targets are" or " is") .. " not close enough to target.")
    end
  end)
end
-- the key the player gave it, if any
function A.key()
  if not GetBindingKey then return nil end
  local ok, key = pcall(GetBindingKey, A.BINDING)
  return ok and key or nil
end
function A.keyHelp()
  local key = A.key()
  if key then
    ns.print("the targeting key is " .. tostring(key) .. ": it targets the NPC or enemy of the guide's step and marks it.")
  else
    ns.print("no targeting key is set. Give it one in the game's Key Bindings, under Jartin's Leveling Guide, or put /click JLGTargetButton in a macro (if that does nothing: /click JLGTargetButton LeftButton 1). It targets the NPC or enemy of the guide's step and marks it.")
  end
end

-- ---------- the game's quest tracker ----------
-- Focusing a quest that is tracked already is the game's own business: it answers SUPER_TRACKING_CHANGED later,
-- as its own code. Adding a quest is not: the client sends QUEST_WATCH_LIST_CHANGED inside the call, so the
-- objective tracker's next updates run as this addon's, and on this client that has stopped trackers updating
-- in fights (OpenMap's notes on the same call). So adding is a setting, off until the player turns it on. Both
-- wait for the end of a fight. A quest the guide added is taken off again when the guide moves on
-- (char.ui.guideWatch); one the player tracked is left alone.
local function watched(q)
  if C_QuestLog and C_QuestLog.GetQuestWatchType then
    local ok, t = pcall(C_QuestLog.GetQuestWatchType, q.id)
    if ok then return ns.plain(t) ~= nil end
  end
  if IsQuestWatched and q.index then
    local ok, w = pcall(IsQuestWatched, q.index)
    if ok then return w and true or false end
  end
  return nil -- the client doesn't say
end
local function addWatch(q)
  if C_QuestLog and C_QuestLog.AddQuestWatch then return (pcall(C_QuestLog.AddQuestWatch, q.id)) end
  if AddQuestWatch and q.index then
    local ok = pcall(AddQuestWatch, q.index)
    if ok and QuestWatch_Update then pcall(QuestWatch_Update) end
    return ok
  end
  return false
end
local function removeWatch(id)
  if C_QuestLog and C_QuestLog.RemoveQuestWatch then return (pcall(C_QuestLog.RemoveQuestWatch, id)) end
  if RemoveQuestWatch then
    for _, q in ipairs(log()) do
      if q.id == id and q.index then
        local ok = pcall(RemoveQuestWatch, q.index)
        if ok and QuestWatch_Update then pcall(QuestWatch_Update) end
        return ok
      end
    end
  end
  return false
end
function A.track(cur)
  local ui = ns.char.ui
  local st = cur and cur.step
  local q = st and st.a ~= "accept" and entryFor(st, log()) or nil
  local id = q and q.id or nil
  if id == A.tracking and (ui.guideWatch == nil or ui.guideWatch == id) then return end
  if InCombatLockdown and InCombatLockdown() then A.later = true; return end
  local a = api()
  if ui.guideWatch and ui.guideWatch ~= id then
    removeWatch(ui.guideWatch)
    ui.guideWatch = nil
  end
  A.tracking, A.watchIs = id, nil
  if not id then return end
  local is = watched(q)
  if is == false and S().questWatch == true and addWatch(q) then
    ui.guideWatch = id
    is = true
    a.watchAdded = (a.watchAdded or 0) + 1
  end
  A.watchIs = is
  -- how often the guide's quest was in the game's tracker already: says whether adding is needed at all
  if is == true then a.watchTracked = (a.watchTracked or 0) + 1
  elseif is == false then a.watchUntracked = (a.watchUntracked or 0) + 1 end
  a.watch = (is == nil and "unknown") or (is and "tracked") or "untracked"
  if is and S().questFocus ~= false and C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
    a.focus = pcall(C_SuperTrack.SetSuperTrackedQuestID, id) and "ok" or "error"
  end
end

-- ---------- wiring ----------
-- Nearly every change of the quest log is only a count, and the route is not worked out again for that (Nav.lua).
-- What shows the counts has to follow: the lines in the tracker, the names to mark, and the arrow when a part is
-- finished (CE_PROGRESS, fired when an objective of a step on show has changed).
local counts
function A.progress()
  local cur = ns.char and N.latest()
  if not cur then return end
  local t = {}
  local function put(st) for _, o in ipairs(A.objectives(st) or {}) do t[#t + 1] = o.text .. (o.done and "+" or "-") end end
  for _, field in ipairs({ "step", "classSide", "dungeonSide", "side" }) do put(cur[field]) end
  for _, st in ipairs(cur.together or {}) do put(st) end -- (what is done along with it has a box of its own)
  t = table.concat(t, "\n")
  if t == counts then return end
  counts = t
  ns.fire("CE_PROGRESS")
end
ns.on("CE_QUESTLOG", function() ns.after(0.2, A.progress) end) -- (after the refresh a new or finished quest causes)

-- with every refresh of the windows (UI.refresh): the names again, and the macro and a look around if they changed
function A.refresh()
  if not ns.char then return end
  local cur = N.latest()
  local sig = table.concat(A.targets(), "\n")
  if sig ~= A.sig then
    A.sig = sig
    A.apply()
    A.scan()
  end
  A.track(cur)
end
ns.on("PLAYER_REGEN_ENABLED", function()
  if A.pending then A.apply() end
  if A.later then
    A.later = nil
    A.scan()
    A.track(N.latest())
  end
end)
-- you tracked the guide's quest yourself, or took it off: look again (a moment later, outside the game's own turn)
ns.on("QUEST_WATCH_LIST_CHANGED", function()
  ns.after(0.3, function()
    local cur = N.latest()
    local st = cur and cur.step
    local q = st and st.a ~= "accept" and entryFor(st, log()) or nil
    if q and q.id == A.tracking and watched(q) ~= A.watchIs then
      A.tracking = nil
      A.track(cur)
    end
  end)
end)
ns.on("CE_LOADED", function()
  -- what versions up to 2.14.3 noted about raid marks says nothing about the pictures
  local a = api()
  if a.mark ~= "drawn" then a.mark, a.markV, a.marks = nil, nil, nil end
  button()
  ns.after(3, A.refresh)
end)
