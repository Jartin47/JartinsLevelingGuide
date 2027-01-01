-- Collector.lua: quietly records real quest data as you play, so the guide fixes itself.
-- What it records (account-wide, in JLGDB.collected):
-- Everything is kept under the game's own numbers, for names are shared by too many: a quest by its id, an NPC by its
-- number (id; an object's with a minus before it), a zone by its map's, a dungeon by its instance's, an item by its
-- id. A name is kept beside the number to be shown, and stands in for it only where the client gave none.
--   quests[quest id] = { title, id, level, faction, giver = {name, id, zone, x, y}, source = "npc"|"item", turnin = {name, id, zone, x, y},
--                     objectives = { "text", ... }, areas = { [n] = { {zone, x, y}, ... } }, seen = count,
--                     from = { [peer id] = true }, rseen = count, rareas = { [n] = { [peer@zone] = {zone, x, y, n} } } }
--                     (the last three come from other players through Share.lua)
--                     taken = {zone, x, y}: where you stood when you picked up a quest nobody gave, as far as the client says: a thing
--                     without a name, or no quest window at all. Kept for the guide's author, the arrow doesn't go by it, and gone as
--                     soon as a giver is known. source = "item": an item began it.
--   Many quests share a title, so the id tells them apart; a quest is kept under its title only where the client
--   (or whoever shared it) gave no id, and moves to the id once that is known. C.migrate brings old records over: up
--   to 2.15.2 quests were kept by title, with later quests of that title under alt; up to 2.16.0 zones, NPCs and
--   dungeons by name.
--   flight[npc id] = { name, zone, x, y, faction }   (flight masters, from the taxi map)
--   inns[npc id]   = { name, zone, x, y, faction, town }   (innkeepers you talked to; faction: whose side's characters did, "Neutral"
--                     once both have; town: what the client calls the place, for this copy's own use (Hearth.lua), never sent)
--   Nobody but NPCs and objects: a player who shares a quest is not its giver (ns.somebody), and a name without a
--   number that the guide doesn't know is taken out at every login (C.nobody).
-- The guide uses this over its own estimates: real quest levels, real giver and turn-in spots, and the
-- places objectives actually progressed. Nothing to press.
local _, ns = ...
local C = {}
ns.Collector = C
local Z = ns.Zones

local MAX_AREA = 25

local function store()
  if not ns.db then return nil end
  ns.db.collected = ns.db.collected or { quests = {}, flight = {}, inns = {} }
  local c = ns.db.collected
  c.quests, c.flight, c.inns = c.quests or {}, c.flight or {}, c.inns or {}
  return c
end
local function here()
  local loc = ns.readLocation()
  if not loc or not loc.x then return nil end
  return { zone = Z.key(loc.zone), x = math.floor(loc.x * 10 + 0.5) / 10, y = math.floor(loc.y * 10 + 0.5) / 10 }
end
-- Who you are talking to: their name and their number. The first of these units that is there decides, so nobody else
-- is taken for the giver of a quest a player shares with you.
local function talkingTo(units)
  for _, u in ipairs(units or { "questnpc", "npc", "target" }) do
    if ns.plain((UnitName(u))) or (UnitExists and ns.plain((UnitExists(u)))) then return ns.somebody(u) end
  end
end
-- the record of that title (where several quests share it, the one seen most), its key, and how many share it
function C.byTitle(title)
  local c = store()
  if not c or not title then return nil end
  if c.quests[title] then return c.quests[title], title, 1 end
  local hit, key
  local many = 0
  for k, e in pairs(c.quests) do
    if e.title == title then
      many = many + 1
      local n, best = e.seen or 0, hit and hit.seen or 0
      if not hit or n > best or (n == best and tostring(k) < tostring(key)) then hit, key = e, k end
    end
  end
  return hit, key, many
end
-- The record of a quest: by its id, or by its title where no id is known. make: start one if there is none.
-- Also says whether the record learned its id just now.
function C.record(id, title, make)
  local c = store()
  if not c then return nil end
  id = id and id ~= 0 and id or nil
  local e, learned = id and c.quests[id], false
  if not e and title then
    local t = c.quests[title]
    if t and (not id or not t.id or t.id == id) then
      e = t
      if id then learned = not t.id; c.quests[title] = nil; c.quests[id] = e end
    elseif not id then
      local hit, _, many = C.byTitle(title)
      -- (nothing is written into one of several quests of that title on a guess: it gets a record of its own)
      if not make or (many or 0) < 2 then e = hit end
    end
  end
  if not e and make and (id or title) then e = {}; c.quests[id or title] = e end
  if e then e.id, e.title = e.id or id, e.title or title end
  return e, learned
end
function C.quest(q)
  local c = store()
  if type(q) == "string" then return (C.byTitle(q)) end
  return c and q and c.quests[q]
end
local function entry(title, id)
  if not title then return nil end
  local e = C.record(id, title, true)
  if e then e.faction = e.faction or UnitFactionGroup("player") end
  return e
end
-- old records: a name becomes its number wherever one is known (called once for every account)
local function zonesById(c)
  local function spot(p) if type(p) == "table" and p.zone then p.zone = Z.key(p.zone) end end
  for _, e in pairs(c.quests) do
    spot(e.giver); spot(e.turnin)
    if type(e.own) == "table" then spot(e.own.giver); spot(e.own.turnin) end
    for _, list in pairs(type(e.areas) == "table" and e.areas or {}) do for _, p in pairs(type(list) == "table" and list or {}) do spot(p) end end
    for _, slot in pairs(type(e.rareas) == "table" and e.rareas or {}) do
      local moved = {}
      for key, p in pairs(type(slot) == "table" and slot or {}) do
        spot(p)
        local pid = type(key) == "string" and key:match("^(%x+)@")
        if pid and type(p) == "table" then moved[#moved + 1] = { key, pid .. "@" .. tostring(p.zone), p } end
      end
      for _, m in ipairs(moved) do slot[m[1]] = nil end
      for _, m in ipairs(moved) do slot[m[2]] = m[3] end
    end
    -- what each copy said: "name|zone|x|y|seen"
    for _, said in pairs(type(e.said) == "table" and e.said or {}) do
      for pid, line in pairs(type(said) == "table" and said or {}) do
        if type(line) == "string" then
          said[pid] = line:gsub("^([^|]*)|([^|]*)|", function(name, zone) return name .. "|" .. tostring(Z.code(zone)) .. "|" end)
        end
      end
    end
  end
  for _, list in ipairs({ c.flight, c.inns }) do
    for name, p in pairs(list) do if type(name) == "string" and type(p) == "table" then p.name = p.name or name; spot(p) end end
  end
  for _, key in ipairs({ "zones", "rzones" }) do
    local new = {}
    for zone, v in pairs(type(c[key]) == "table" and c[key] or {}) do new[Z.key(zone)] = v end
    if c[key] then c[key] = new end
  end
  if type(c.loot) == "table" then
    local new = {}
    for dungeon, list in pairs(c.loot) do
      local d = ns.Data.DUNGEON_BY_NAME[dungeon]
      local key = d and d.id or dungeon
      if not new[key] then new[key] = list
      else for id, e in pairs(list) do new[key][id] = new[key][id] or e end end
    end
    c.loot = new
  end
end
function C.migrate()
  local c = store()
  if not c then return end
  if not c.byId then
    local titles = {}
    for k in pairs(c.quests) do if type(k) == "string" then titles[#titles + 1] = k end end
    for _, title in ipairs(titles) do
      local e = c.quests[title]
      c.quests[title] = nil
      if type(e) == "table" then
        local alt = e.alt
        e.alt, e.title = nil, title
        if not c.quests[e.id or title] then c.quests[e.id or title] = e end
        for id, a in pairs(type(alt) == "table" and alt or {}) do
          a.id, a.title, a.faction, a.seen = id, title, a.faction or e.faction, a.seen or 1
          if not c.quests[id] then c.quests[id] = a end
        end
      end
    end
    c.byId = 1
  end
  if c.byId < 2 then
    zonesById(c)
    c.byId = 2
  end
  if c.byId < 3 then
    -- Until 2.28.1 every line of the chat about a drop counted, each player's choice and roll among them, ten times and
    -- more for one item. What those counts are worth nobody can say any more: that the item dropped here stays, once.
    for _, list in pairs(type(c.loot) == "table" and c.loot or {}) do
      for _, e in pairs(type(list) == "table" and list or {}) do
        if (e.n or 0) > 1 then e.n = 1 end
        for pid in pairs(e.r or {}) do e.r[pid] = 1 end
      end
    end
    c.byId = 3
  end
end
-- Takes out every name that may be a player's: one that has no number and that the guide doesn't know. Until 2.28.1 a
-- player who shared a quest was written down as its giver. Their word goes whole, name and place. At every login, before
-- anything is sent or staged for the uploader; returns how many went. (The number 0 is none, as in tools/aggregate.py.)
function C.nobody()
  local c = store()
  if not c then return 0 end
  local gone = 0
  local function bad(name, id) return (not id or tonumber(id) == 0) and not ns.knownName(name) end
  local function clean(t)
    for _, part in ipairs({ "giver", "turnin" }) do
      local p = type(t) == "table" and t[part]
      if type(p) == "table" and bad(p.name, p.id) then t[part] = nil; gone = gone + 1 end
    end
  end
  for _, e in pairs(c.quests) do
    if type(e) == "table" then
      local had = { giver = e.giver, turnin = e.turnin }
      clean(e); clean(e.own)
      for part in pairs(had) do -- (what this copy saw itself stood behind another's word)
        if not e[part] and type(e.own) == "table" and e.own[part] then e[part], e.own[part] = e.own[part], nil end
      end
      if had.giver and not e.giver and e.source == "npc" then e.source = nil end
      -- what each copy said: "name|zone|x|y|seen|number"
      for _, said in pairs(type(e.said) == "table" and e.said or {}) do
        for pid, line in pairs(type(said) == "table" and said or {}) do
          if type(line) == "string" and bad(line:match("^([^|]*)"), line:match("^[^|]*|[^|]*|[^|]*|[^|]*|[^|]*|(%-?%d+)$")) then said[pid] = nil; gone = gone + 1 end
        end
      end
    end
  end
  for _, list in ipairs({ c.flight, c.inns }) do
    for key, p in pairs(list) do
      if (type(key) ~= "number" or key == 0) and bad(type(p) == "table" and p.name or key) then list[key] = nil; gone = gone + 1 end
    end
  end
  if gone > 0 then ns.db.uploadCode = nil end -- (it holds what stood there; the next save makes a new one)
  return gone
end
ns.on("CE_LOADED", function() C.migrate(); C.nobody() end)

-- objectives for a quest log entry, in both old and new API styles
local function objectivesFor(index, questID)
  local out = {}
  if C_QuestLog and C_QuestLog.GetQuestObjectives and questID then
    for i, o in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
      out[i] = { text = o.text, have = o.numFulfilled, need = o.numRequired, done = o.finished }
    end
  elseif GetNumQuestLeaderBoards and GetQuestLogLeaderBoard and index then
    for i = 1, GetNumQuestLeaderBoards(index) or 0 do
      local text, _, finished = GetQuestLogLeaderBoard(i, index)
      local have, need = tostring(text or ""):match("(%d+)%s*/%s*(%d+)")
      out[i] = { text = text, have = tonumber(have), need = tonumber(need), done = finished and true or false }
    end
  end
  return out
end
-- Who or what the quest window belongs to: their name and number. The third: somebody is there whom the guide doesn't write down, a player
-- above all. Nothing at all for a thing without a name and for a window nobody stands behind (your target doesn't either).
local function asking()
  for _, u in ipairs({ "questnpc", "npc" }) do
    local called, there = (UnitName(u)), UnitExists and (UnitExists(u))
    local hidden = issecretvalue and (issecretvalue(called) or issecretvalue(there)) or false
    called = ns.plain(called)
    if hidden or called or there then
      local name, id = ns.somebody(u)
      if name then return name, id end
      return nil, nil, hidden or called ~= nil and called ~= "" or UnitIsPlayer and ns.plain((UnitIsPlayer(u))) or false
    end
  end
end
-- The quest window that came last. Its first argument: the number of the item that began the quest, on a client that says so.
local offer
ns.on("QUEST_DETAIL", function(item)
  local title, id = ns.plain(GetTitleText and GetTitleText() or nil), GetQuestID and tonumber(ns.plain((GetQuestID()))) or nil
  local npc, npcId, shy = asking()
  offer = { title = title ~= "" and title or nil, id = id ~= 0 and id or nil, npc = npc, npcId = npcId, shy = shy, item = (tonumber(ns.plain(item)) or 0) > 0,
    where = here(), t = GetTime() }
end)
-- Somebody of your group began an escort and the game asks whether you come along: that quest was not picked up where you stand.
-- (The first argument is that player's name: it isn't looked at.)
local along
ns.on("QUEST_ACCEPT_CONFIRM", function(_, title) along = { title = ns.plain(title), t = GetTime() } end)

-- accepted: giver, level, id, objectives
local progress = {} -- quest id (or title) -> { [objective index] = have }
-- where your quests last went on, since you logged in, the newest last: { id (or title), zone, x, y } (Nav.lua, atWork)
C.last = {}
local WENT = 12
local function wentOn(id, spot)
  for i = #C.last, 1, -1 do if C.last[i].id == id then table.remove(C.last, i) end end
  if #C.last >= WENT then table.remove(C.last, 1) end
  C.last[#C.last + 1] = { id = id, zone = Z.name(spot.zone), x = spot.x, y = spot.y }
end
local function offered(had, id, title)
  if not had then return false end
  if id and had.id then return had.id == id end
  return title ~= nil and had.title == title
end
local FRESH = 300 -- seconds: so long a window, or a question to come along, counts for the quest you accept
-- had: the window that was open as the quest was accepted; spot: where you stood, t: when
local function recordAccept(title, id, level, index, had, spot, t)
  local e = entry(title, id)
  if not e then return end
  if level and level > 0 then e.level = level; ns.Nav.learnLevel(id or title, level) end
  local at -- where it was picked up, if nobody gave it
  if offered(had, id, title) then
    local fresh = t - had.t < FRESH
    if fresh and had.npc and had.where then
      e.source = "npc"
      e.giver = { name = had.npc, id = had.npcId, zone = had.where.zone, x = had.where.x, y = had.where.y, side = UnitFactionGroup("player") }
    elseif fresh and had.item and not had.npc then e.source, e.taken = "item", nil
    elseif fresh and not had.npc and not had.shy then at = had.where or spot end
    if offer == had then offer = nil end
  elseif along and t - along.t < FRESH and (along.title == nil or along.title == title) then along = nil
  elseif not (had and not had.id and not had.title and t - had.t < FRESH) then at = spot end -- (no window came for it, nor one that wouldn't say for which)
  if at then
    e.taken = { zone = at.zone, x = at.x, y = at.y }
    if e.source == "item" then e.source = nil end -- (until 2.28.4 whatever had no giver was called an item's)
  end
  C.giverKnown(e)
  local objs = objectivesFor(index, id)
  if #objs > 0 then
    e.objectives = {}
    for i, o in ipairs(objs) do e.objectives[i] = o.text end
    local p = {}
    for i, o in ipairs(objs) do p[i] = o.have or (o.done and 1 or 0) end
    progress[id or title] = p
  end
  e.seen = (e.seen or 0) + 1
end
-- A giver is known, by your own eyes or from another copy: the place where the quest was picked up from nobody has nothing to add.
function C.giverKnown(e)
  if e.giver or type(e.own) == "table" and e.own.giver then e.taken = nil; return true end
  return false
end
ns.on("QUEST_ACCEPTED", function(a, b)
  -- classic passes (logIndex, questID); newer clients pass (questID)
  local wantId = b or a
  local had, spot, t = offer, here(), GetTime() -- (now: in half a second the next window may be open)
  ns.after(0.5, function()
    local hit
    for _, q in ipairs(ns.readQuestLog()) do
      if q.id and q.id == wantId then hit = q; break end
      if not hit and offered(had, q.id, q.title) then hit = q end
    end
    if not hit then return end
    -- (a quest the game accepts for you can be in the log before its window comes)
    if not offered(had, hit.id, hit.title) and offered(offer, hit.id, hit.title) then had = offer end
    recordAccept(hit.title, hit.id, hit.level, hit.index, had, spot, t)
  end)
end)

-- objective progress: remember where it happened (that's where the mobs or items are)
-- log: Core's one reading of the quest log for this burst of events (CE_QUESTLOG)
local function scanProgress(log)
  local spot
  for _, q in ipairs(log) do
    local prev = progress[q.id or q.title]
    if not prev then
      local objs = objectivesFor(q.index, q.id)
      prev = {}
      for i, o in ipairs(objs) do prev[i] = o.have or (o.done and 1 or 0) end
      progress[q.id or q.title] = prev
      local e = entry(q.title, q.id)
      if e then
        if q.level and q.level > 0 then e.level = q.level; ns.Nav.learnLevel(q.id or q.title, q.level) end
        if not e.objectives and #objs > 0 then
          e.objectives = {}
          for i, o in ipairs(objs) do e.objectives[i] = o.text end
        end
      end
    elseif not prev.complete then
      -- a quest that was already complete last time can't progress: nothing to ask the client
      local objs = objectivesFor(q.index, q.id)
      for i, o in ipairs(objs) do
        local now = o.have or (o.done and 1 or 0)
        if now > (prev[i] or 0) then
          spot = spot or here()
          if spot then wentOn(q.id or q.title, spot) end
          local e = entry(q.title, q.id)
          if spot and e then
            e.areas = e.areas or {}
            e.areas[i] = e.areas[i] or {}
            local list = e.areas[i]
            if #list >= MAX_AREA then table.remove(list, 1) end
            list[#list + 1] = { zone = spot.zone, x = spot.x, y = spot.y }
            C.spotsChanged(e)
          end
        end
        prev[i] = now
      end
      if q.complete then prev.complete = true end
    end
  end
end
ns.on("CE_QUESTLOG", function(log)
  if type(log) ~= "table" then return end
  local ok, err = pcall(scanProgress, log)
  if not ok then ns.fail("collector", err) end
end)

-- turn-in NPC and spot
ns.on("QUEST_COMPLETE", function()
  local title = GetTitleText and GetTitleText()
  local id = GetQuestID and tonumber(ns.plain((GetQuestID()))) or nil
  local e = entry(title, id)
  local w = here()
  local npc, npcId = talkingTo()
  if e and w and npc then e.turnin = { name = npc, id = npcId, zone = w.zone, x = w.x, y = w.y, side = UnitFactionGroup("player") } end
end)

-- an NPC worth remembering: under their number; a record made before that was known moves to it
local function remember(list, rec, units)
  local name, id = talkingTo(units or { "npc", "target" })
  local w = here()
  if not (name and w) then return end
  rec.name, rec.zone, rec.x, rec.y = name, w.zone, w.x, w.y
  if id then list[name] = nil end
  list[id or name] = rec
end
-- flight masters
ns.on("TAXIMAP_OPENED", function()
  local c = store()
  if c then remember(c.flight, { faction = UnitFactionGroup("player") }) end
end)
-- Innkeepers: whoever offers to make an inn your home, as soon as you talk to them, and again when you take them up on it. What was noted
-- of them stays: which side's characters they talk to, and what the place is called.
local function innkeeper(units)
  local c = store()
  local name, id = talkingTo(units)
  if not (c and name) then return end
  local old = id and c.inns[id] or c.inns[name] or {}
  local mine, was = ns.plain((UnitFactionGroup("player"))), old.faction
  if mine ~= "Alliance" and mine ~= "Horde" then mine = nil end
  local town = ns.plain(GetSubZoneText and GetSubZoneText() or nil)
  if type(town) ~= "string" or town == "" then town = old.town end
  remember(c.inns, { faction = was and mine and was ~= mine and "Neutral" or mine or was, town = town }, units)
  ns.fire("CE_INN")
end
-- The line with the innkeeper's picture is the one: its words are in the player's language. Older clients say what kind a line is.
local function offersHome()
  local G = C_GossipInfo
  if G and G.GetOptions then
    local icon = GetFileIDFromPath and tonumber(ns.plain((GetFileIDFromPath("Interface\\GossipFrame\\BinderGossipIcon")))) or 0
    if icon <= 0 then icon = 132052 end
    for _, o in ipairs(ns.plain(G.GetOptions()) or {}) do
      if ns.plain(o.icon) == icon or ns.plain(o.type) == "binder" then return true end
    end
  elseif GetGossipOptions then
    local t = { GetGossipOptions() } -- words, kind, words, kind ...
    for i = 2, select("#", GetGossipOptions()), 2 do if ns.plain(t[i]) == "binder" then return true end end
  end
  return false
end
ns.on("GOSSIP_SHOW", function()
  if (ns.unitId("npc") or 0) > 0 and offersHome() then innkeeper({ "npc" }) end
end)
ns.on("CONFIRM_BINDER", function() innkeeper({ "npc", "target" }) end)

-- ---------- what the guide asks for ----------
-- What other copies of the guide say they saw leads you only where two of them agree, and never over what you saw
-- yourself (the owner, 2026-12-31: "only when two agree, and never over what you saw yourself"). One copy's word is kept,
-- handed on and sent to the guide's author, no more: until 2.28.1 a single message of a stranger could turn the arrow.
-- So far apart, in units of a zone's map, two words still mean the same place.
local SAME_SPOT, SAME_WORK = 2, 5
-- Ids that came from one player are one copy (Share.lua).
local function copyOf(pid)
  local S = ns.Share
  return S and S.copyOf and S.copyOf(pid) or tostring(pid)
end
-- the biggest group of words (from, zone, x, y, and who for a person) that mean the same; nil unless two copies are in it
local function agreed(words, far, same)
  table.sort(words, function(a, b) return a.from .. a.key < b.from .. b.key end) -- (the same answer every time)
  local best, most
  for _, a in ipairs(words) do
    local group, froms, n = {}, {}, 0
    for _, b in ipairs(words) do
      if a.zone == b.zone and math.abs(a.x - b.x) <= far and math.abs(a.y - b.y) <= far and (not same or same(a, b)) then
        group[#group + 1] = b
        if not froms[b.from] then froms[b.from] = true; n = n + 1 end
      end
    end
    if n >= 2 and (not most or n > most) then best, most = group, n; group.at = a end
  end
  return best
end
C.agreed = agreed -- (docks and zones too: Travel.lua)
local function samePerson(a, b)
  if a.id and b.id then return a.id == b.id end
  return a.name == b.name
end
-- who gives a quest or takes it back, as two copies saw it: e.said holds one line a copy, "name|zone|x|y|seen|number"
local function othersSaw(e, part)
  local words = {}
  for pid, line in pairs(type(e.said) == "table" and type(e.said[part]) == "table" and e.said[part] or {}) do
    local name, zone, x, y, _, id = (type(line) == "string" and line or ""):match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|?(.*)$")
    x, y = tonumber(x), tonumber(y)
    if x and y and name ~= "" then words[#words + 1] = { from = copyOf(pid), key = tostring(pid), name = name, id = tonumber(id), zone = Z.read(zone), x = x, y = y } end
  end
  local group = #words >= 2 and agreed(words, SAME_SPOT, samePerson)
  return group and group.at or nil
end
-- what this copy saw itself (a part another copy told of carries r; Share.lua keeps ours beside it in e.own)
local function sawMyself(e, part)
  local p = e[part]
  if p and not p.r then return p end
  return type(e.own) == "table" and e.own[part] or nil
end

-- The spot among these with the most others round it (within NEAR units of the zone's map), and of several the one in the middle of them.
-- Never the average: between two camps lies nothing, and that is where the arrow went until 2.28.1. (tools/aggregate.py has it too: _middle.)
-- was: the answer before this one. Of two camps about as large the next kill makes the other one the larger, and the arrow would change over each time:
-- so the camp stays until another has half again as many spots.
local NEAR, MORE = 5, 1.5
local function middle(spots, was)
  local best, most, least
  local near, offs, count = {}, {}, #spots
  for i = 1, count do near[i], offs[i] = spots[i].n, 0 end
  for i = 1, count do
    local a = spots[i]
    local x, y, n = a.x, a.y, a.n
    for j = i + 1, count do -- (each pair once)
      local b = spots[j]
      local dx, dy = x - b.x, y - b.y
      local d = dx * dx + dy * dy
      if d <= NEAR * NEAR then
        d = math.sqrt(d)
        near[i], offs[i] = near[i] + b.n, offs[i] + d * b.n
        near[j], offs[j] = near[j] + n, offs[j] + d * n
      end
    end
  end
  local top, there = 0, 0
  for i, a in ipairs(spots) do
    top = math.max(top, near[i])
    a.by = was and (a.x - was.x) ^ 2 + (a.y - was.y) ^ 2 <= NEAR * NEAR or nil
    if a.by then there = math.max(there, near[i]) end
  end
  local stay = there > 0 and there * MORE >= top
  for i, a in ipairs(spots) do if not stay or a.by then
    local n, off = near[i], offs[i]
    local better = not best or n > most
    if best and n == most then -- (the same answer whatever order they come in)
      better = off < least - 1e-6 or off <= least + 1e-6 and (a.x < best.x or a.x == best.x and a.y < best.y)
    end
    if better then best, most, least = a, n, off end
  end end
  return { x = best.x, y = best.y }
end
C.middle = middle
-- Where the recorded objective spots of a quest are, in the zone where most of them were. only: one objective's, by
-- its place in the quest log. q: the quest's id, its title, or its record. Your own come first: three of them are
-- enough. Beside fewer, what two other copies agree on counts with them, as long as it is not somewhere else than yours.
local function hotspot(e, only, was)
  local byZone = {}
  for i, list in pairs(e.areas or {}) do
    for _, p in ipairs((not only or i == only) and list or {}) do
      local z = byZone[p.zone] or { n = 0 }
      z.n = z.n + 1; z[#z + 1] = { x = p.x, y = p.y, n = 1 }
      byZone[p.zone] = z
    end
  end
  local bestZone, best
  local function most()
    for zone, z in pairs(byZone) do if not best or z.n > best.n then bestZone, best = zone, z end end
    local z = was and byZone[was.key]
    if z and z.n * MORE >= best.n then bestZone, best = was.key, z end -- (two zones about alike: the same)
  end
  most()
  if not best or best.n < 3 then
    -- spots other players shared (Share.lua): one spot per player, objective and zone. What somebody's code
    -- carried of a third copy's (via) is the word of who made the code.
    local mine = best and middle(best)
    if mine then mine.zone = bestZone end
    for i, slot in pairs(e.rareas or {}) do
      local words = {}
      for key, r in pairs((not only or i == only) and slot or {}) do
        if tonumber(r.x) and tonumber(r.y) and tonumber(r.n) then
          words[#words + 1] = { from = copyOf(r.via or tostring(key):match("^[^@]*")), key = tostring(key), zone = r.zone, x = r.x, y = r.y, n = r.n }
        end
      end
      for _, r in ipairs(#words >= 2 and agreed(words, SAME_WORK) or {}) do
        if not mine or mine.zone == r.zone and math.abs(mine.x - r.x) <= SAME_WORK and math.abs(mine.y - r.y) <= SAME_WORK then
          local z = byZone[r.zone] or { n = 0 }
          z.n = z.n + r.n; z[#z + 1] = { x = r.x, y = r.y, n = r.n }
          byZone[r.zone] = z
        end
      end
    end
    bestZone, best = nil, nil
    most()
  end
  if not best then return nil end
  local at = middle(best, was and was.key == bestZone and was or nil)
  return { zone = Z.name(bestZone), x = at.x, y = at.y, n = best.n, key = bestZone }
end
-- The guide asks two or three hundred times for one answer, and every spot is held against every other: so the result is kept with the quest's
-- record until a spot is added to it or another copy's word comes in (C.spotsChanged; without a record: for all of them). Don't change what it returns.
local kept = setmetatable({}, { __mode = "k" })
local before = setmetatable({}, { __mode = "k" }) -- record -> the last answers, until the next login
function C.spotsChanged(e)
  if e then kept[e] = nil else kept = setmetatable({}, { __mode = "k" }) end
end
function C.hotspot(q, only)
  local e = type(q) == "table" and q or C.quest(q)
  if not e or not (e.areas or e.rareas) then return nil end
  local k = kept[e]
  if not k or k.areas ~= e.areas or k.rareas ~= e.rareas then
    k = { areas = e.areas, rareas = e.rareas, of = {} }
    kept[e] = k
  end
  local at = k.of[only or 0]
  if at == nil then
    local was = before[e] or {}
    before[e] = was
    at = hotspot(e, only, was[only or 0]) or false
    k.of[only or 0], was[only or 0] = at, at or nil
  end
  return at or nil
end

-- What this copy alone saw of one part of a quest in that zone: the middle of its spots and how many (Tools.lua)
function C.mine(q, part, zone)
  local e, spots = C.quest(q), {}
  for _, p in ipairs(e and e.areas and e.areas[part] or {}) do if Z.name(p.zone) == zone then spots[#spots + 1] = { x = p.x, y = p.y, n = 1 } end end
  return #spots > 0 and middle(spots) or nil, #spots
end

-- Where a step really is, from collected data. Returns {npc, npcId, zone, x, y} or nil
-- A record is shared by your characters of both sides: whom one of the other side dealt with is no word against the step's own person (side: who
-- saw it; older records say only which side began the record).
local function theirs(e, p, st)
  local side = p.side or e.faction
  return side and side ~= UnitFactionGroup("player") and st.x and p.name ~= st.npc and not (p.id and p.id == st.npcId)
end
local function placeIn(e, a, st)
  if not e then return nil end
  local part = a == "accept" and "giver" or a == "turnin" and "turnin"
  local p = part and (sawMyself(e, part) or othersSaw(e, part))
  if p and not theirs(e, p, st) then return { npc = p.name, npcId = p.id, zone = Z.name(p.zone), x = p.x, y = p.y, real = true } end
  if a == "do" then
    local h = C.hotspot(e)
    if h and h.n >= 3 then return { zone = h.zone, x = h.x, y = h.y, real = true } end
  end
end
function C.placeFor(st)
  if not st or not st.q then return nil end
  if type(st.id) ~= "table" then return placeIn(C.quest(st.id or st.q), st.a, st) end
  -- A step that stands for several quests, one per race, trainer or side: the one in your log; failing that only
  -- what agrees with the step, for another character of yours may have had another of them.
  local mine = ns.Nav.entryOf(st, ns.Nav.log or {})
  if mine and mine.id then return placeIn(C.quest(mine.id), st.a, st) end
  for _, id in ipairs(st.id) do
    local p = placeIn(C.quest(id), st.a, st)
    if p and p.zone == st.zone and (not p.npc or p.npc == st.npc) then return p end
  end
end

-- ---------- dungeon loot (what drops where; the tracker warns you about upgrades while the gear suggestions are on) ----------
-- loot[the dungeon's number][itemID] = { link, n, r = { [peer id] = n } }. Items only, never who got them.
-- n is what you saw yourself, once for each time it dropped; r is what other players running the guide saw (Share.lua
-- sends ids and counts only, so the link is rebuilt here from the client's item cache).
-- The dungeon you are in: the guide's name for it, and what its drops are kept under (its number, or its name where
-- the client gives none).
local function dungeonName()
  local inInstance, kind = IsInInstance()
  if not inInstance or (kind ~= "party" and kind ~= "raid") then return nil end
  local name, id
  if GetInstanceInfo then
    local n, _, _, _, _, _, _, i = GetInstanceInfo()
    name, id = ns.plain(n), tonumber(ns.plain(i) or nil)
  end
  name = name or GetRealZoneText()
  local D = ns.Data
  local d = D.DUNGEON_BY_ID[id or 0] or D.DUNGEON_BY_NAME[name]
  return d and d.name or name, d and d.id or id or name
end
C.dungeonName = dungeonName
-- a full item link from the client's cache, or nil if the client hasn't seen the item yet
-- (never hand an uncached item to a tooltip: old clients can disconnect on it)
function C.itemLink(id)
  id = tonumber(id)
  if not id or id < 1 or id ~= math.floor(id) then return nil end
  local ok, name, link, quality = pcall(ns.getItemInfo, "item:" .. id)
  if not ok or not name then return nil end
  if type(link) == "string" and link:find("|Hitem:", 1, true) then return link end
  local hex = "ffffffff"
  if GetItemQualityColor and quality then
    local _, _, _, h = GetItemQualityColor(quality)
    h = type(h) == "string" and h:gsub("^|c", "") or nil
    if h and h:match("^%x%x%x%x%x%x%x%x$") then hex = h end
  end
  return "|c" .. hex .. "|Hitem:" .. id .. ":0:0:0|h[" .. name .. "]|h|r"
end
-- how often an item was seen dropping: by you, plus by every player who shared it
function C.lootSeen(e)
  local n = e and e.n or 0
  for _, v in pairs(e and e.r or {}) do n = n + v end
  return n
end
function C.recordLoot(link)
  local name, key = dungeonName()
  local c = store()
  if not name or not c or type(link) ~= "string" then return false end
  local id = tonumber(link:match("item:(%d+)"))
  if not id then return false end
  local _, _, quality = ns.getItemInfo(link)
  if quality and quality < 2 then return false end -- greens and better
  c.loot = c.loot or {}
  c.loot[key] = c.loot[key] or {}
  local e = c.loot[key][id] or { n = 0 }
  e.link = link:match("|H(item:[^|]+)|h") and link or e.link
  e.n = e.n + 1
  c.loot[key][id] = e
  ns.fire("CE_LOOT", name)
  return true
end
-- One drop is one count, though the chat names it again and again: who needs it, who rolled what, who won it and who
-- got it. An item the group rolls for counts when the roll starts. Any other counts by the line that somebody received
-- it, which the client's own words tell from the rest.
local ROLL_OPEN, SAME_DROP = 300, 180 -- seconds: a roll waits for its "receives loot"; two lines are about one drop (where the client has no such words)
local rolls, rolled, told = {}, {}, {} -- roll id -> when; item id -> when each roll for it began; item id -> when it last counted by a line
local got
local function received(msg)
  if not got then
    got = {}
    for _, key in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_MULTIPLE", "LOOT_ITEM" }) do
      local s = _G[key]
      if type(s) == "string" and s ~= "" then
        s = s:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\1", ".+"):gsub("\2", "%%d+")
        got[#got + 1] = "^" .. s
      end
    end
  end
  if #got == 0 then return nil end
  for _, p in ipairs(got) do if msg:find(p) then return true end end
  return false
end
local function openRolls(id)
  local list, now = rolled[id], GetTime()
  while list and list[1] and now - list[1] > ROLL_OPEN do table.remove(list, 1) end
  return list and #list > 0 and list or nil
end
ns.on("CHAT_MSG_LOOT", function(msg)
  msg = ns.plain(msg)
  local link = msg and (msg:match("|c%x+|Hitem:.-|h.-|h|r") or msg:match("|Hitem:.-|h.-|h"))
  local id = link and tonumber(link:match("item:(%d+)"))
  if not id then return end
  local yes, open = received(msg), openRolls(id)
  if yes == false then return end
  if open then
    if yes then table.remove(open, 1) end -- (counted when its roll began)
    return
  end
  if yes == nil then
    if told[id] and GetTime() - told[id] < SAME_DROP then return end
    told[id] = GetTime()
  end
  C.recordLoot(link)
end)
ns.on("START_LOOT_ROLL", function(rollID)
  if rollID and rolls[rollID] and GetTime() - rolls[rollID] < ROLL_OPEN then return end
  local link = GetLootRollItemLink and ns.plain((GetLootRollItemLink(rollID)))
  local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
  if not id then return end
  if rollID then rolls[rollID] = GetTime() end
  openRolls(id)
  rolled[id] = rolled[id] or {}
  table.insert(rolled[id], GetTime())
  C.recordLoot(link)
end)
