-- Collector.lua: quietly records real quest data as you play, so the guide fixes itself.
-- What it records (account-wide, in JLGDB.collected):
-- Everything is kept under the game's own numbers, for names are shared by too many: a quest by its id, an NPC by its
-- number (id; an object's with a minus before it), a zone by its map's, a dungeon by its instance's, an item by its
-- id. A name is kept beside the number to be shown, and stands in for it only where the client gave none.
--   quests[quest id] = { title, id, level, faction, giver = {name, id, zone, x, y}, source = "npc"|"item", turnin = {name, id, zone, x, y},
--                     objectives = { "text", ... }, areas = { [n] = { {zone, x, y}, ... } }, seen = count,
--                     from = { [peer id] = true }, rseen = count, rareas = { [n] = { [peer@zone] = {zone, x, y, n} } } }
--                     (the last three come from other players through Share.lua)
--   Many quests share a title, so the id tells them apart; a quest is kept under its title only where the client
--   (or whoever shared it) gave no id, and moves to the id once that is known. C.migrate brings old records over: up
--   to 2.15.2 quests were kept by title, with later quests of that title under alt; up to 2.16.0 zones, NPCs and
--   dungeons by name.
--   flight[npc id] = { name, zone, x, y, faction }   (flight masters, from the taxi map)
--   inns[npc id]   = { name, zone, x, y }            (innkeepers you set your hearth with)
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
-- who you are talking to: their name and their number
local function talkingTo()
  for _, u in ipairs({ "questnpc", "npc", "target" }) do
    local name = ns.plain((UnitName(u)))
    if name then return name, ns.unitId(u) end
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
end
ns.on("CE_LOADED", function() C.migrate() end)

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
-- quest offered by an NPC (or an item)
local offer
ns.on("QUEST_DETAIL", function()
  local title = GetTitleText and GetTitleText()
  if not title then return end
  local npc, npcId = talkingTo()
  local fromItem = not UnitExists or not (UnitExists("questnpc") or UnitExists("npc"))
  offer = { title = title, id = GetQuestID and tonumber(ns.plain((GetQuestID()))) or nil, npc = (not fromItem) and npc or nil, npcId = npcId,
    where = here(), item = fromItem, t = GetTime() }
end)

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
local function offered(id, title)
  if not offer then return false end
  if id and offer.id and offer.id ~= 0 then return offer.id == id end
  return offer.title == title
end
local function recordAccept(title, id, level, index)
  local e = entry(title, id)
  if not e then return end
  if level and level > 0 then e.level = level; ns.Nav.learnLevel(id or title, level) end
  if offered(id, title) and (GetTime() - offer.t) < 300 then
    if offer.item then e.source = "item"
    elseif offer.npc and offer.where then
      e.source = "npc"
      e.giver = { name = offer.npc, id = offer.npcId, zone = offer.where.zone, x = offer.where.x, y = offer.where.y }
    end
  end
  local objs = objectivesFor(index, id)
  if #objs > 0 then
    e.objectives = {}
    for i, o in ipairs(objs) do e.objectives[i] = o.text end
    local p = {}
    for i, o in ipairs(objs) do p[i] = o.have or (o.done and 1 or 0) end
    progress[id or title] = p
  end
  e.seen = (e.seen or 0) + 1
  offer = nil
end
ns.on("QUEST_ACCEPTED", function(a, b)
  -- classic passes (logIndex, questID); newer clients pass (questID)
  local wantId = b or a
  ns.after(0.5, function()
    local hit
    for _, q in ipairs(ns.readQuestLog()) do
      if q.id and q.id == wantId then hit = q; break end
      if not hit and offered(q.id, q.title) then hit = q end
    end
    if hit then recordAccept(hit.title, hit.id, hit.level, hit.index) end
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
  if e and w and npc then e.turnin = { name = npc, id = npcId, zone = w.zone, x = w.x, y = w.y } end
end)

-- an NPC worth remembering: under their number; a record made before that was known moves to it
local function remember(list, rec)
  local name, id
  for _, u in ipairs({ "npc", "target" }) do
    name = ns.plain((UnitName(u)))
    if name then id = ns.unitId(u); break end
  end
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
-- innkeepers: the hearth confirmation names the inn's location; record the innkeeper you're talking to
ns.on("CONFIRM_BINDER", function()
  local c = store()
  if c then remember(c.inns, {}) end
end)

-- ---------- what the guide asks for ----------
-- Centre of recorded objective spots for a quest, in the zone where most of them were. only: one objective's, by
-- its place in the quest log. q: the quest's id, its title, or its record.
function C.hotspot(q, only)
  local e = type(q) == "table" and q or C.quest(q)
  if not e or not (e.areas or e.rareas) then return nil end
  local byZone = {}
  for i, list in pairs(e.areas or {}) do
    for _, p in ipairs((not only or i == only) and list or {}) do
      local z = byZone[p.zone] or { n = 0, x = 0, y = 0 }
      z.n, z.x, z.y = z.n + 1, z.x + p.x, z.y + p.y
      byZone[p.zone] = z
    end
  end
  -- spots other players shared (Share.lua): one weighted average per player, objective and zone
  for i, slot in pairs(e.rareas or {}) do
    for _, r in pairs((not only or i == only) and slot or {}) do
      local z = byZone[r.zone] or { n = 0, x = 0, y = 0 }
      z.n, z.x, z.y = z.n + r.n, z.x + r.x * r.n, z.y + r.y * r.n
      byZone[r.zone] = z
    end
  end
  local bestZone, best
  for zone, z in pairs(byZone) do if not best or z.n > best.n then bestZone, best = zone, z end end
  if not best then return nil end
  return { zone = Z.name(bestZone), x = best.x / best.n, y = best.y / best.n, n = best.n }
end

-- Where a step really is, from collected data. Returns {npc, npcId, zone, x, y} or nil
local function placeIn(e, a)
  if not e then return nil end
  local p = a == "accept" and e.giver or a == "turnin" and e.turnin
  if p then return { npc = p.name, npcId = p.id, zone = Z.name(p.zone), x = p.x, y = p.y, real = true } end
  if a == "do" then
    local h = C.hotspot(e)
    if h and h.n >= 3 then return { zone = h.zone, x = h.x, y = h.y, real = true } end
  end
end
function C.placeFor(st)
  if not st or not st.q then return nil end
  if type(st.id) ~= "table" then return placeIn(C.quest(st.id or st.q), st.a) end
  -- A step that stands for several quests, one per race, trainer or side: the one in your log; failing that only
  -- what agrees with the step, for another character of yours may have had another of them.
  local mine = ns.Nav.entryOf(st, ns.Nav.log or {})
  if mine and mine.id then return placeIn(C.quest(mine.id), st.a) end
  for _, id in ipairs(st.id) do
    local p = placeIn(C.quest(id), st.a)
    if p and p.zone == st.zone and (not p.npc or p.npc == st.npc) then return p end
  end
end

-- ---------- dungeon loot (what drops where; the tracker warns you about upgrades) ----------
-- loot[the dungeon's number][itemID] = { link, n, r = { [peer id] = n } }. Items only, never who got them.
-- n is what you saw yourself; r is what other players running the guide saw (Share.lua sends ids and counts only,
-- so the link is rebuilt here from the client's item cache).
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
  if not name or not c or type(link) ~= "string" then return end
  local id = tonumber(link:match("item:(%d+)"))
  if not id then return end
  local _, _, quality = ns.getItemInfo(link)
  if quality and quality < 2 then return end -- greens and better
  c.loot = c.loot or {}
  c.loot[key] = c.loot[key] or {}
  local e = c.loot[key][id] or { n = 0 }
  e.link = link:match("|H(item:[^|]+)|h") and link or e.link
  e.n = e.n + 1
  c.loot[key][id] = e
  ns.fire("CE_LOOT", name)
end
ns.on("CHAT_MSG_LOOT", function(msg)
  local link = msg and msg:match("|c%x+|Hitem:.-|h.-|h|r") or (msg and msg:match("|Hitem:.-|h.-|h"))
  if link then C.recordLoot(link) end
end)
ns.on("START_LOOT_ROLL", function(rollID)
  if GetLootRollItemLink then C.recordLoot(GetLootRollItemLink(rollID)) end
end)
