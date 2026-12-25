-- Nav.lua: story quest navigator. Works out your current step from your quest log and
-- turn-ins, keeps whole story arcs together, and points you to the next place.
-- This runs on quest events, which come in bursts and in combat, so it is built to cost next to nothing:
-- everything a step needs is worked out once when its route loads (N.addRoute), finding your place is table
-- lookups, and the answer is kept until something that matters changes (N.latest).
local _, ns = ...
local N = {}
ns.Nav = N
ns.Routes = ns.Routes or {}
local routes = ns.Routes

-- A quest is told apart by its game id. Its title is only what the player reads: some 500 titles belong to several
-- quests. st.id is the id of a step's quest, or a list of ids where the game has one quest per race, trainer or
-- side for the same step: any of them is the step's, and all go by the first of the list.
-- st.qk is what the tables here are keyed by: that id, or the compared title for the few quests no source has an id of.
-- Titles are compared loosely: case, punctuation and three dots vs the ellipsis character don't matter.
-- Each title is worked out once and remembered.
local normCache = {}
local function norm(t)
  if not t then return "" end
  local k = normCache[t]
  if k then return k end
  k = t:lower():gsub("\226\128\166", ""):gsub("[^%w ]", ""):gsub("%s+", " ")
  k = k:gsub("^ ", ""):gsub(" $", "")
  normCache[t] = k
  return k
end
N.norm = norm
local canon, group = {}, {}         -- of a list: each id -> the one it goes by, and that one -> the list
local known = {}                    -- every quest id a step of a route speaks of
local titleOf, byTitle = {}, {}     -- st.qk -> its compared title, and a title -> the quests (st.qk) that have it
local function canonOf(id) return canon[id] or id end
N.canon = canonOf
-- the key of a quest given by its id or list of ids (nil: none known, so its title is the key)
local function register(ids, title)
  if type(ids) == "number" then known[ids] = true; ids = canonOf(ids)
  elseif type(ids) == "table" then
    local first
    for _, id in ipairs(ids) do first = first or canon[id] end
    first = first or ids[1]
    local g = group[first] or {}
    group[first] = g
    for _, id in ipairs(ids) do
      if known[id] and id ~= first and canon[id] ~= first then N.stale = true end -- (a route before this one knew it by itself)
      known[id] = true
      if canon[id] ~= first then canon[id] = first; g[#g + 1] = id end
    end
    ids = first
  end
  local t = title and norm(title) or nil
  local k = ids or t
  if t and k and titleOf[k] == nil then
    titleOf[k] = t
    byTitle[t] = byTitle[t] or {}
    if k ~= t then byTitle[t][#byTitle[t] + 1] = k end
  end
  return k
end
N.registerQuest = register
local function rangeOf(s)
  local a, b = tostring(s or ""):match("(%d+)%D+(%d+)")
  if a then return tonumber(a), tonumber(b) end
  local n = tonumber(s); return n, n
end

-- A step is named by what it is (its route, its arc's title, what it does and its quest or text), not by where it
-- stands: a mark made by hand (Done, Skip, a skipped chain) stays on its step when a route gains steps or arcs.
-- (Its quest goes by its id; up to 2.15.2 by its title, and N.migrateKeys moves the marks made then.)
local function textHash(t)
  local h = 5381
  for i = 1, #t do h = (h * 33 + t:byte(i)) % 16777213 end
  return string.format("%06x", h)
end
local function ident(st)
  if st.id then return "q" .. (type(st.id) == "table" and st.id[1] or st.id) end
  if st.q then return st.q end
  if st.haveId then return "have" .. st.haveId end
  if st.doneId then return "done" .. st.doneId end
  if st.text then return "~" .. textHash(st.text) end
  return tostring(st.npc or "") .. "@" .. tostring(st.zone or "") .. "@" .. tostring(st.x or "") .. "@" .. tostring(st.y or "")
end
local function numbered(seen, k)
  local n = (seen[k] or 0) + 1
  seen[k] = n
  return n == 1 and k or (k .. "#" .. n)
end

-- Route files call this. route = {id, faction, min, max, title, arcs = {{title, zone, story, steps={...}}}}
-- step = {a = "accept"|"do"|"turnin"|"go"|"note", q = quest title, npc, zone, x, y, text, lvl, opt, class, race, leadIn}
-- arc.home = race filter: that race starts here when several arcs fit its level
-- Worked out here, once: st.qk (the title as it is compared), st.firstSi (where its quest first appears in the arc),
-- st.nextQ (the next quest step, for a travel or note step), st.dq (its dungeon, if it's a dungeon quest),
-- arc.lo/arc.hi (the arc's level range) and route.steps (every step in order).
local arcByKey = {}       -- arc.key -> the arc (a chain you follow is kept by its key)
local questIn = {}        -- quest (st.qk) -> the arcs with a step of it, in route order
local function notedIn(k, arc)
  local l = questIn[k] or {}
  questIn[k] = l
  if l[#l] ~= arc then l[#l + 1] = arc end
end
N.dropItems = {} -- item id -> the accept step of the quest it starts (Drops.lua)
-- the dungeon a quest is done in, by its id (or its title, where no id is known)
local function dungeonWith(ids, title)
  local D = ns.Data
  local DQ = D and D.DUNGEON_QUEST
  if not DQ then return false end
  if type(ids) == "table" then
    for _, id in ipairs(ids) do if DQ[id] then return DQ[id] end end
    return false
  end
  if ids then return DQ[ids] or false end
  return title and D.normTitle and DQ[D.normTitle(title)] or false
end
-- the quest a step or chapter waits for (after, with their ids): its key
local function linkTo(ids, title)
  if not (ids or title) then return nil end
  return register(ids, title)
end
local function link(route)
  local n = 0
  local list = {}
  local arcSeen = {}
  -- lists of ids first, so every step of the route finds its quest under the one key
  for _, arc in ipairs(route.arcs) do
    for _, st in ipairs(arc.steps) do if type(st.id) == "table" then register(st.id, st.q) end end
  end
  -- the dungeon chapters say which quests are done in which dungeon: by id, for every route that has one of them
  if route.dungeonRoute and ns.Data then
    local D = ns.Data
    D.DUNGEON_QUEST = D.DUNGEON_QUEST or {}
    for _, arc in ipairs(route.arcs) do
      for _, st in ipairs(arc.steps) do
        if not st.lead and not st.out then
          for _, id in ipairs(type(st.id) == "table" and st.id or { st.id }) do D.DUNGEON_QUEST[id] = D.DUNGEON_QUEST[id] or arc.dungeon end
        end
      end
    end
  end
  -- what a quest waits for (after) stands on its accept step: the steps that follow wait with it
  local waitsFor = {}
  for _, arc in ipairs(route.arcs) do
    for _, st in ipairs(arc.steps) do
      if st.a == "accept" and st.after and st.q then
        local k = register(st.id, st.q)
        waitsFor[k] = waitsFor[k] or st
      end
    end
  end
  for ai, arc in ipairs(route.arcs) do
    arc.route = route
    arc.key = numbered(arcSeen, route.id .. "|" .. tostring(arc.title))
    local lo, hi = rangeOf(arc.lvl)
    arc.lo, arc.hi = lo or false, hi or false
    arc.afterk = linkTo(arc.afterId, arc.after)
    arcByKey[arc.key] = arc
    local first = {}
    local seen = {}
    for si, st in ipairs(arc.steps) do
      n = n + 1
      st.arc, st.index, st.si = arc, n, si
      st.key = numbered(seen, arc.key .. "|" .. tostring(st.a) .. "|" .. ident(st))
      if st.of then st.ofk = linkTo(st.ofId, st.of); notedIn(st.ofk, arc) end
      local w = st.q and not st.after and not st.leadIn and st.a ~= "accept" and waitsFor[register(st.id, st.q)]
      if w then st.after, st.afterId = w.after, w.afterId end
      if st.after then st.afterk = linkTo(st.afterId, st.after) end
      if st.with then st.withk = linkTo(st.withId, st.with) end
      -- a note that stands for a quest (a later part of a same-named chain): the chapter has that quest too
      if st.haveId or st.doneId then st.partk = register(st.doneId or st.haveId); notedIn(st.partk, arc) end
      if st.drop then st.dropk = st.dropId or norm(st.drop); N.dropItems[st.dropk] = st end
      if st.q then
        local k = register(st.id, st.q)
        st.qk = k
        if st.drop and not st.hunt then route.drops = route.drops or {}; route.drops[k] = st end
        notedIn(k, arc)
        first[k] = first[k] or si
        st.firstSi = first[k]
        if st.dq == nil then st.dq = dungeonWith(st.id, st.q) end -- (a step can say dq = false)
      end
      list[n] = st
    end
    local nextQ = false
    for si = #arc.steps, 1, -1 do
      local st = arc.steps[si]
      if st.q then nextQ = st else st.nextQ = nextQ end
    end
  end
  -- in a dungeon's chapter: st.worked marks a quest with something to do (its hand-in waits for that), st.errand one
  -- with nothing to do at all that leads on from the rest, a delivery
  if route.dungeonRoute then
    for _, arc in ipairs(route.arcs) do
      local doing = {}
      for _, st in ipairs(arc.steps) do if st.a == "do" and st.qk then doing[st.qk] = true end end
      for _, st in ipairs(arc.steps) do
        st.worked = st.qk and doing[st.qk] or nil
        st.errand = st.out and st.qk and not doing[st.qk] or nil
      end
    end
  end
  -- route.needed: quest -> the highest level of a quest that waits for it (after, on a step or an arc), or that waits
  -- for one which waits for it, and so on up the chain. A quest that has gone grey is still worth doing while it
  -- opens one that hasn't (N.levelGate).
  local needed, moved
  local function need(k, lvl)
    if k and lvl then
      needed = needed or {}
      if not needed[k] or lvl > needed[k] then needed[k] = lvl; moved = true end
    end
  end
  repeat
    moved = false
    for _, arc in ipairs(route.arcs) do
      local top
      for _, st in ipairs(arc.steps) do
        local lvl, up = st.lvl, needed and st.qk and needed[st.qk]
        if up and (not lvl or up > lvl) then lvl = up end
        if st.afterk and st.afterk ~= st.qk then need(st.afterk, lvl) end
        if lvl and (not top or lvl > top) then top = lvl end
      end
      if arc.afterk then need(arc.afterk, top or arc.hi or nil) end
    end
  until not moved
  route.needed = needed
  route.count = n
  route.steps = list
end
function N.addRoute(route)
  routes[#routes + 1] = route
  link(route)
end
-- Every route again, once all are in, if a list of ids was met after one of its quests had been keyed by itself.
function N.relink()
  if not N.stale then return false end
  N.stale = nil
  titleOf, byTitle, questIn, N.dropItems = {}, {}, {}, {}
  for _, r in ipairs(routes) do r.drops = nil; link(r) end
  N.stale = nil
  return true
end

-- Marks kept under other keys are moved once to the steps' own. 2.14.0 to 2.15.2 named a quest's step by its title.
-- Up to 2.17.0 the later parts of a same-named chain were notes, kept under their quest's number ("note|have560" for
-- taking it, "note|done560" for handing it in): the steps of that quest take their marks over. Up to 2.13.0 a key was
-- a position ("A30:8:13"); the chapters have changed too much since to say what stood there, so those go.
function N.migrateKeys(c)
  c = c or ns.char
  if not c or c.keys == 4 then return end
  local new = {} -- a key of old -> the keys it stands for now
  local function was(k, st)
    if k == st.key then return end
    new[k] = new[k] or {}
    new[k][#new[k] + 1] = st.key
  end
  for _, r in ipairs(routes) do
    for _, arc in ipairs(r.arcs) do
      local seen = {}
      for _, st in ipairs(arc.steps) do
        was(numbered(seen, arc.key .. "|" .. tostring(st.a) .. "|" .. (st.q or ident(st))), st)
        if type(st.id) == "number" then
          if st.a == "accept" then was(arc.key .. "|note|have" .. st.id, st) end
          was(arc.key .. "|note|done" .. st.id, st)
        end
      end
    end
  end
  for _, t in ipairs({ c.manualDone or {}, c.ui and c.ui.skipped or {}, c.reached or {} }) do
    local old = {}
    for k in pairs(t) do if new[k] or tostring(k):find("^[%w%-]+:%d+:%d+$") then old[#old + 1] = k end end
    for _, k in ipairs(old) do
      for _, to in ipairs(new[k] or {}) do t[to] = t[k] end
      t[k] = nil
    end
  end
  local marks = c.ui and c.ui.marks
  for i = 1, marks and #marks or 0 do marks[i] = new[marks[i]] and new[marks[i]][1] or marks[i] end
  c.keys = 4
end
ns.on("CE_LOADED", function()
  N.relink()
  N.migrateKeys()
  -- quest names learned from the log: by id, only those no route knows (up to 2.15.2 they were kept by title)
  local c = ns.char
  c.questNames = c.questNames or {}
  for title, id in pairs(c.questIds or {}) do if type(id) == "number" and not known[id] then c.questNames[id] = title end end
  c.questIds = nil
end)

-- ---------- quest status ----------
local logState, turnedIn, logLevel = {}, {}, {} -- by st.qk: "active" or "ready" in your log; handed in; its level
local logIds = {}    -- quest id -> "active" or "ready" for what is in your log
local turnedIds = {} -- quest id -> true: handed in since the guide was installed
-- A quest of yours whose id no route knows (a race's own version of one, say) is followed by its title all the
-- same: compared title -> "active", "ready" or "done".
local stray = {}
local function flagged(id)
  local set = ns.completedSet and ns.completedSet()
  if not set then return false end
  if set[id] then return true end
  for _, other in ipairs(group[id] or {}) do if set[other] then return true end end
  return false
end
-- by st.qk: "done", "ready" (complete in your log, or nothing left but to hand it in), "active" or "none"
local RANK = { none = 0, done = 1, active = 2, ready = 3 }
local function stateOf(k)
  if type(k) == "number" then
    if turnedIn[k] then return "done" end
    if logState[k] then return logState[k] end
    if flagged(k) then turnedIn[k] = true; return "done" end -- (also before the guide was installed)
    return stray[titleOf[k] or false] or "none"
  end
  -- no id to go by: the quests of that title
  local best = stray[k or false] or "none"
  for _, id in ipairs(byTitle[k or false] or {}) do
    local s = turnedIn[id] and "done" or logState[id] or (flagged(id) and "done") or "none"
    if RANK[s] > RANK[best] then best = s end
  end
  return best
end
local function idState(qid)
  if logIds[qid] then return logIds[qid] end
  return (turnedIds[qid] or flagged(qid)) and "done" or "none"
end
-- the key of a step's quest (a step that came through N.addRoute has it)
local function keyOf(st) return st.qk or (st.q or st.id) and register(st.id, st.q) or nil end
local function stepState(st) return stateOf(keyOf(st)) end
N.stepState = stepState
-- is q, a quest of your log, the step's own (a later part of a same-named chain by the note's id)?
function N.isQuestOf(st, q)
  if st.haveId or st.doneId then return q.id == st.haveId or q.id == st.doneId end
  local k = keyOf(st)
  if not k then return false end
  if q.id and known[q.id] then
    if type(k) == "number" then return canonOf(q.id) == k end
    return norm(q.title) == k
  end
  return norm(q.title) == (type(k) == "number" and titleOf[k] or k)
end
-- the step's quest in a reading of the log: the one whose id the routes know before one that only has its title
function N.entryOf(st, log)
  local hit
  if not st or not (st.q or st.haveId or st.doneId) then return nil end
  for _, q in ipairs(log) do
    if N.isQuestOf(st, q) then
      if q.id and known[q.id] then return q end
      hit = hit or q
    end
  end
  return hit
end
-- does a route speak of this quest?
function N.inGuide(id, title) return id and known[id] or title and byTitle[norm(title)] ~= nil or false end
-- is the quest behind you that this step's quest is offered after (st.after)
local function afterDone(st) return stateOf(st.afterk) == "done" end
-- log: a quest-log reading to use (ns.readQuestLog); read now if not given
function N.refreshQuests(log)
  logState, turnedIn, logLevel, stray = {}, {}, {}, {}
  logIds, turnedIds = {}, {}
  local c = ns.char
  log = log or ns.readQuestLog()
  N.log = log -- the reading the answer rests on, for whoever else needs the log (Assist.lua)
  for _, q in ipairs(log) do
    local s, k = (q.complete or q.handIn) and "ready" or "active", nil
    if q.id then logIds[q.id] = s end
    if q.id and known[q.id] then
      k = canonOf(q.id)
      logState[k] = s
    else
      k = norm(q.title)
      stray[k] = s
      if q.id and c then c.questNames[q.id] = q.title end
    end
    if q.level and q.level > 0 then logLevel[k] = q.level; N.learnLevel(q.id or q.title, q.level) end
  end
  local function done(id, title)
    if id then turnedIds[id] = true end
    if id and known[id] then turnedIn[canonOf(id)] = true
    elseif title then stray[norm(title)] = stray[norm(title)] or "done" end
  end
  for _, e in ipairs(c and c.questTurnIns or {}) do done(e.id, e.title) end
  -- ones no route knows the id of, learned from your log: does the game flag them complete?
  local isDone = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
  for id, title in pairs(c and c.questNames or {}) do
    if not logIds[id] and not turnedIds[id] and (flagged(id) or (isDone and isDone(id))) then done(id, title) end
  end
end
-- q: a quest's id, or a title (then the quests of that title count)
function N.questState(q) return stateOf(type(q) == "number" and canonOf(q) or norm(q)) end
-- The quest log holds 40 quests on Forever (the owner's word); a client that says more is believed.
function N.logRoom()
  local max = 40
  local ask = C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept
  local ok, v = pcall(ask or function() end)
  v = ok and ns.plain(v)
  if type(v) == "number" and v > max then max = v end
  return max - #(N.log or {}), max
end

-- ---------- race matching ----------
-- race filters are tables of race file tokens ({Dwarf = true}) or words matched against the race name, so
-- Forever's own races (the Skyborne) work whatever the client calls them internally: {match = "sky"}
function N.raceMatch(filter, id)
  if type(filter) == "string" then return filter == id.race end
  if filter[id.race or ""] then return true end
  if filter.match then
    local m = filter.match
    return ((id.race or ""):lower():find(m, 1, true) or (id.raceName or ""):lower():find(m, 1, true)) and true or false
  end
  return false
end

-- ---------- step state ----------
-- a step's own class, race and faction filters
local function stepFits(st, id)
  if st.class and st.class ~= id.class then return false end
  if st.race and not N.raceMatch(st.race, id) then return false end
  if st.faction and st.faction ~= id.faction then return false end
  return true
end
-- the class, race and faction filters of an arc alone (for listing chains); they apply to every step in it
function N.arcFits(arc, id)
  return (not arc.class or arc.class == id.class) and (not arc.race or N.raceMatch(arc.race, id)) and (not arc.faction or arc.faction == id.faction)
end
local function applies(st, id)
  if not stepFits(st, id) then return false end
  local arc = st.arc
  if arc and not N.arcFits(arc, id) then return false end
  if st.opt and ns.db and ns.db.settings.storyExtras == false then return false end
  return true
end
N.applies = applies

-- loc: where you are (ns.readLocation, or Travel's reading); read now if not given
local function stepDone(st, loc)
  local c = ns.char
  if c and c.manualDone[st.key] then return true end
  -- a step that stands for a quest the route can't follow by title (the later parts of a chain whose parts
  -- share one name): done once the game has flagged that quest complete
  local did = st.doneId
  if did then
    local set = ns.completedSet and ns.completedSet()
    if set and set[did] then return true end
  end
  -- ... and the step that stands for taking such a part: done once that quest is in your log, or behind you
  local hid = st.haveId
  if hid then
    if logIds[hid] then return true end
    local set = ns.completedSet and ns.completedSet()
    if set and set[hid] then return true end
  end
  local a = st.a
  if a == "accept" then
    return stepState(st) ~= "none"
  elseif a == "do" then
    local s = stepState(st); return s == "ready" or s == "done"
  elseif a == "turnin" then
    local s = stepState(st)
    -- a lead-in carried from another route (a starting zone): nothing to hand in if you never took it
    if st.leadIn and s == "none" then return true end
    return s == "done"
  elseif a == "go" then
    if c and c.reached and c.reached[st.key] then return true end
    loc = loc or ns.readLocation()
    if loc.unsettled then return false end -- zone and position don't agree yet (a teleport, a loading screen)
    local there
    if st.zone and loc.zone ~= st.zone then
      -- a place with no map of its own is read on the map around it: being there is enough
      if loc.realZone ~= st.zone then return false end
      there = true
    elseif st.x and loc.x then
      local dx, dy = loc.x - st.x, loc.y - st.y
      there = dx * dx + dy * dy < 9 -- within about 3% of the map
    else
      there = st.zone and true or false
    end
    -- remember arriving, so the step stays done once you walk on
    if there and c and st.key then c.reached = c.reached or {}; c.reached[st.key] = true end
    return there and true or false
  end
  return false
end

N.isStepDone = function(st) return stepDone(st) end

-- you know the spell a step or chain teaches (learns = "Bear Form" or a list of alternatives)
local function knows(spell)
  if not spell or not ns.knownSpells then return false end
  local set = ns.knownSpells()
  if type(spell) == "table" then
    for _, s in ipairs(spell) do if set[s] then return true end end
    return false
  end
  return set[spell] and true or false
end
N.knows = knows

-- Every step of a route, and whether it's done. A step also counts as done once any later step of the same
-- quest is done (you skipped ahead). Only steps your class, race and faction can see are looked at. Each step's
-- answer is also left on it as st.done, for the windows that list a route.
local function routeStates(route, id, loc)
  id = id or (ns.identity and ns.identity())
  loc = loc or ns.readLocation()
  local steps = route.steps
  if not steps then
    steps = {}
    for _, arc in ipairs(route.arcs) do for _, st in ipairs(arc.steps) do steps[#steps + 1] = st end end
  end
  -- a chain whose spell you already know is done up to the step that teaches it (learnedHere), or all of it
  -- once you're learnsAll or higher, or when no step of yours is marked
  local learnedTo
  for _, arc in ipairs(route.arcs) do
    if arc.learns and id and knows(arc.learns) then
      local upto = #arc.steps
      if not (arc.learnsAll and (id.level or 0) >= arc.learnsAll) then
        local last
        for si, st in ipairs(arc.steps) do if st.learnedHere and applies(st, id) then last = si end end
        upto = last or upto
      end
      learnedTo = learnedTo or {}
      learnedTo[arc] = upto
    end
  end
  local done = {}
  local laterDone = {}
  local arcMoved = {} -- a quest step later in the arc is done: you've been past its travel steps and its hints
  local arc, arcOK
  for i = #steps, 1, -1 do
    local st = steps[i]
    if st.arc ~= arc then arc = st.arc; arcOK = not id or not arc or N.arcFits(arc, id) end
    local d = false
    if arcOK and (not id or stepFits(st, id)) then
      d = stepDone(st, loc)
      if not d and ((learnedTo and learnedTo[arc] and st.si <= learnedTo[arc]) or (st.learns and knows(st.learns))) then d = true end
      local k = keyOf(st)
      if k and laterDone[k] then d = true end
      -- a part followed by its id: handing it in (or ticking that note) also settles the note for taking it
      local part = st.haveId or st.doneId
      if part and laterDone[part] then d = true end
      if (st.a == "go" or (st.a == "note" and not st.doneId and not st.haveId)) and arc and arcMoved[arc] then d = true end
      if d and k and not st.leadIn then laterDone[k] = true; if arc then arcMoved[arc] = true end end -- an untaken lead-in skips only itself
      if d and part then laterDone[part] = true end
    end
    st.done = d
    done[i] = d
  end
  return steps, done
end

-- a story route for this character (side routes, the class quests, run alongside and are never picked)
function N.routeFits(r, id)
  return not r.sideRoute and not r.dungeonRoute and (r.faction == id.faction or r.faction == "Both") and (not r.race or N.raceMatch(r.race, id))
end

function N.pickRoute(id, loc)
  if ns.char and ns.char.ui.route then
    for _, r in ipairs(routes) do if r.id == ns.char.ui.route then return r end end
  end
  local best
  loc = loc or ns.readLocation()
  local here, real = loc.zone or "", loc.realZone or ""
  for _, r in ipairs(routes) do
    if not r.sideRoute and r.zones and (r.zones[here] or r.zones[real]) and id.level >= r.min and id.level <= r.max + 1 then return r end
  end
  for _, r in ipairs(routes) do
    if N.routeFits(r, id) then
      if id.level >= r.min and id.level <= r.max + 1 then
        if not best or r.min > best.min then best = r end
      end
    end
  end
  if best then return best end
  -- nothing for this level yet: nearest route of your faction
  local nearest, gap
  for _, r in ipairs(routes) do
    if N.routeFits(r, id) then
      local g = id.level < r.min and r.min - id.level or id.level - r.max
      if not gap or g < gap then nearest, gap = r, g end
    end
  end
  return nearest
end

-- ---------- zone level ranges ----------
-- From the wowforeverinfo.com Forever zone guides (/guides/<zone>-<range>/). A zone the guides split by faction
-- has a table. Zones without a guide get a range worked out from the route's own arcs (N.zoneLevels).
N.ZONE_LEVELS = {
  ["Elwynn Forest"] = "1-10", ["Dun Morogh"] = "1-12", ["Teldrassil"] = "1-12", ["Durotar"] = "1-12",
  ["Mulgore"] = "1-12", ["Tirisfal Glades"] = "1-12", ["Zephras Isle"] = "1-13",
  ["Westfall"] = "10-20", ["Loch Modan"] = "10-20", ["Darkshore"] = "10-20", ["Silverpine Forest"] = "10-20",
  ["The Barrens"] = "10-20", ["Redridge Mountains"] = "15-25", ["Stonetalon Mountains"] = { Horde = "15-27" },
  ["Duskwood"] = "18-30", ["Ashenvale"] = "18-30", ["Wetlands"] = "20-30",
  ["Hillsbrad Foothills"] = { Alliance = "28-35", Horde = "20-30" }, ["Thousand Needles"] = { Horde = "25-35" },
  ["Alterac Mountains"] = "30-40", ["Arathi Highlands"] = "30-40", ["Desolace"] = "30-40", ["Stranglethorn Vale"] = "30-45",
  ["Riverglades"] = "35-45", ["Badlands"] = "35-45", ["Dustwallow Marsh"] = "35-45", ["Swamp of Sorrows"] = "35-45",
  ["Tanaris"] = "40-50", ["Feralas"] = "40-50", ["The Hinterlands"] = "40-50", ["Searing Gorge"] = "43-50",
  ["Azshara"] = "45-55", ["Blasted Lands"] = "45-55", ["Felwood"] = "48-55", ["Un'Goro Crater"] = "48-55",
  ["Burning Steppes"] = "50-58", ["Western Plaguelands"] = "51-58", ["Eastern Plaguelands"] = "53-60",
  ["Winterspring"] = "54-60", ["Silithus"] = "55-60", ["Shen'dralas"] = "40-45", ["Mount Hyjal"] = "56-60",
}
-- "1-12" for a zone: the guides' range, else the span of the route's arcs there
function N.zoneLevels(zone, faction, route)
  local z = zone and N.ZONE_LEVELS[zone]
  if type(z) == "table" then z = z[faction or ""] end
  if z then return z end
  if not (zone and route) then return nil end
  local lo, hi
  for _, arc in ipairs(route.arcs) do
    if arc.zone == zone and not arc.side then
      local a, b = rangeOf(arc.lvl)
      if a then lo = math.min(lo or a, a); hi = math.max(hi or b, b) end
    end
  end
  if not lo then return nil end
  return lo == hi and tostring(lo) or (lo .. "-" .. hi)
end
-- "Durotar (1-12)"
function N.zoneLabel(zone, faction, route)
  if not zone then return nil end
  local r = N.zoneLevels(zone, faction, route)
  return r and (zone .. " (" .. r .. ")") or zone
end

-- ---------- quest difficulty ----------
-- Standard quest colours: red 5+ above you, orange 3-4 above, yellow within 2, green below that, grey once outleveled.
function N.greyLevel(L)
  if L <= 5 then return 0 elseif L <= 39 then return L - 5 - math.floor(L / 10) end
  return L - 1 - math.floor(L / 5)
end
function N.difficulty(ql, L)
  if not ql then return "unknown" end
  local d = ql - L
  if d >= 5 then return "red" elseif d >= 3 then return "orange" elseif d >= -2 then return "yellow"
  elseif ql > N.greyLevel(L) then return "green" end
  return "grey"
end
N.COLOR = { red = "|cffff2020", orange = "|cffff8040", yellow = "|cffffff00", green = "|cff40c040", grey = "|cff808080", unknown = "|cffbbbbbb" }

-- Levels learned from your quest log and from quest-giver dialogs are kept for every character.
-- Returns true when the level was news.
-- q: the quest's id, or its title where the client names only that
function N.learnLevel(q, level)
  if not q or not level or level <= 0 or not ns.db then return false end
  ns.db.questLevels = ns.db.questLevels or {}
  local k = type(q) == "number" and q or norm(q)
  if ns.db.questLevels[k] == level then return false end
  ns.db.questLevels[k] = level
  return true
end
-- a quest's level as the routes have it, or as your log or a quest-giver said it before; nil if nobody did
function N.knownLevel(id, title)
  local k = id and known[id] and canonOf(id)
  for _, arc in ipairs(k and questIn[k] or {}) do
    for _, st in ipairs(arc.steps) do if st.qk == k and st.lvl then return st.lvl end end
  end
  local learned = ns.db and ns.db.questLevels
  return learned and ((id and learned[id]) or (title and learned[norm(title)])) or nil
end
local function arcRange(arc)
  if arc.lo == nil then
    local lo, hi = rangeOf(arc.lvl)
    arc.lo, arc.hi = lo or false, hi or false
  end
  return arc.lo or nil, arc.hi or nil
end
-- Quest level for a step: route data, your log, what we've learned, else an estimate from the arc's level range.
function N.questLevel(st)
  if st.lvl then return st.lvl, true end
  local arc = st.arc
  local qs = st -- the step whose quest gives the level
  if not st.q and arc then
    -- a travel or note step takes the level of the next quest in its arc
    qs = st.nextQ
    if qs == nil then
      qs = false
      for i = st.si or 1, #arc.steps do if arc.steps[i].q then qs = arc.steps[i]; break end end
    end
    if not qs then return (arcRange(arc)), false end
    if qs.lvl then return qs.lvl, true end
  end
  if not qs.q and not arc then return nil, false end
  local k = keyOf(qs)
  local t = titleOf[k]
  local lone = t and #(byTitle[t] or {}) <= 1 -- (a level learned under a title counts where one quest has it)
  local at = logLevel[k] or (t and logLevel[t])
  if at then return at, true end
  local learned = ns.db and ns.db.questLevels
  learned = learned and (learned[k] or (lone and learned[t]))
  if learned then return learned, true end
  if not arc then return nil, false end
  local lo, hi = arcRange(arc)
  if not lo then return nil, false end
  -- estimate by where the quest first appears in its arc
  local first, n = qs.firstSi, #arc.steps
  if not first then
    first = qs.si or 1
    for i, s2 in ipairs(arc.steps) do if s2.q and keyOf(s2) == k then first = i; break end end
  end
  return math.floor(lo + (hi - lo) * (first - 1) / math.max(1, n - 1) + 0.5), false
end
-- the dungeon a step's quest belongs to (Dungeons.lua), or nil
local function dungeonOf(st)
  if st.dq ~= nil then return st.dq or nil end
  return st.q and dungeonWith(st.id, st.q) or nil
end
function N.isDungeonQuest(st)
  if st.lead or st.out then return false end -- an open-world quest that leads to a dungeon's, or follows one
  if st.dungeon or (st.arc and st.arc.dungeon) then return true end
  return dungeonOf(st) ~= nil
end

-- What the level filter makes of a step: "ok", "later" (orange/red open-world quest), or "outleveled" (grey)
function N.levelGate(st, L)
  local ql, sure = N.questLevel(st)
  local diff = N.difficulty(ql, L)
  st.qlevel, st.qlevelSure, st.diff = ql, sure, diff
  st.holdAt = nil
  local s = st.q and stepState(st) or "none"
  -- st.min: the level a quest is first offered at (class quests come from trainers at set levels), or the level
  -- to wait for before a run (a low dungeon) or a trip; a quest you already hold is never held from its hand-in
  if st.min and L < st.min and st.a ~= "turnin" and (st.a ~= "accept" or s == "none") then st.holdAt = st.min; return "later" end
  if not ns.db or ns.db.settings.levelFilter == false then return "ok" end
  if st.a == "turnin" and (s == "ready" or s == "active") then return "ok" end -- always hand in what you hold
  if diff == "grey" then
    if s ~= "none" then return "ok" end
    -- a quest that opens one still worth doing is not left behind
    local needed = st.qk and st.arc and st.arc.route and st.arc.route.needed
    local opens = needed and needed[st.qk]
    if opens and N.difficulty(opens, L) ~= "grey" then return "ok" end
    -- class quests reward class spells, weapons and abilities: worth doing at any level
    if st.class or (st.arc and st.arc.class) then return "ok" end
    return "outleveled"
  end
  if diff == "orange" or diff == "red" then
    if not N.isDungeonQuest(st) then return "later" end
    -- dungeon quest: fine to pick up and hand in early, but don't send you into the dungeon until it's in range
    if st.a == "do" then
      local arcD = st.arc and type(st.arc.dungeon) == "string" and st.arc.dungeon
      local d = ns.Data.DUNGEON_BY_NAME[arcD or dungeonOf(st) or ""]
      -- a dungeon the table doesn't have: its run step carries the dungeon's lowest level as lvl
      local need = st.arc and st.arc.wing and st.arc.lo or d and d.min or st.lvl -- (a wing has its own range)
      if need and L < need - 2 then st.qlevel = need; return "later" end
    end
  end
  return "ok"
end

-- Current position in the route.
-- Story order is kept inside each arc. Between arcs: finish the arc you're in, otherwise start the
-- next arc whose first quest is green (or at worst yellow), so you're never sent into orange or red open-world quests.
local evaluateRoute
-- the zone you chose to work in (char.ui.zone), by name
function N.zoneWanted()
  local z = ns.char and ns.char.ui.zone
  return z and ns.Zones.name(z) or nil
end
-- The chain you follow (char.ui.focus), and a chapter with a quest it needs first: arc.key -> true. Your level
-- holds none of their steps back, and the story and the Side line are picked from the others.
local lifted = {}
local function compute(log)
  N.computes = (N.computes or 0) + 1 -- counted, so the tests can hold the line on how often this runs
  local id = ns.identity()
  N.refreshQuests(log)
  local loc = ns.readLocation()
  local route = N.pickRoute(id, loc)
  lifted = {}
  local focus = ns.char and ns.char.ui.focus
  if focus then lifted[focus] = true end
  if not route then return nil end
  -- your other story routes, the nearest in level first
  local function others()
    local list = {}
    for _, r in ipairs(routes) do
      if r ~= route and N.routeFits(r, id) then list[#list + 1] = r end
    end
    table.sort(list, function(a, b) return math.abs(a.min - id.level) < math.abs(b.min - id.level) end)
    return list
  end
  -- Your own choice of zone (the tracker's menu): its next step, from whichever of your routes has one open
  -- there. With nothing open there the story goes on, and the tracker says so (res.zoneIdle).
  local want = N.zoneWanted()
  -- The Side line can be lent by a route you came from. The route in force is the one with the highest start that
  -- fits (A30 from level 30), and only its own side arcs were looked at: a chain begun under the route before
  -- left the Side line the day the route changed. So, for five levels past that route's end: its side arc in the
  -- zone you are in takes the Side line when the route in force has none there, and one you had started takes it
  -- when the line would be empty.
  local function lend(r0)
    if r0.sideHere then return r0 end
    for _, r in ipairs(routes) do
      if r ~= r0.route and r ~= route and N.routeFits(r, id) and r.min < route.min
        and id.level >= r.min and id.level <= r.max + 5 then
        local alt = evaluateRoute(r, id, loc)
        local s = alt.sideHere or (not r0.side and alt.sideStarted) or nil
        if s then r0.side, r0.sideFrom = s, r; break end
      end
    end
    return r0
  end
  local res
  if want then
    res = evaluateRoute(route, id, loc, want)
    if res.zoned then res.zone = want; return N.addSide(lend(res), id, loc) end
    for _, r in ipairs(others()) do
      local alt = evaluateRoute(r, id, loc, want)
      if alt.zoned then alt.zone, alt.zoneFrom = want, route; return N.addSide(lend(alt), id, loc) end
    end
    res.zoneIdle = want
  else
    res = evaluateRoute(route, id, loc)
  end
  if res.step or (ns.char and ns.char.ui.route) then return N.addSide(lend(res), id, loc) end
  -- Gap filler: no green or yellow quests left here. Look through your other story routes before anything else,
  -- so a level gap is closed with quests (then dungeons), never by grinding mobs.
  for _, r in ipairs(others()) do
    local alt = evaluateRoute(r, id, loc)
    if alt.step then
      alt.borrowedFrom = route
      alt.nextHold = res.nextHold
      alt.zoneIdle = res.zoneIdle
      return N.addSide(lend(alt), id, loc)
    end
  end
  return N.addSide(lend(res), id, loc)
end
-- The answer is kept. N.current() works it out again now; N.latest() hands back the last answer and works it
-- out again only after something changed (CE_NAV, N.invalidate). The windows use N.latest().
local last, dirty, handed = nil, true, nil
function N.current()
  handed = nil
  last = compute(nil)
  dirty = false
  return last
end
function N.latest()
  if dirty then
    local log = handed
    handed = nil
    last = compute(log)
    dirty = false
  end
  return last
end
function N.invalidate() dirty = true end
ns.on("CE_NAV", function() dirty = true end) -- first in line: Nav loads before the windows

-- a route with arcs for this character: a story route, or a side route (class quests, dungeons) of either side or both
-- (far: also another race's starting zone. Its story isn't yours, its quests are open to the whole side.)
local function routeOpen(r, id, far)
  if far or r.sideRoute or r.dungeonRoute then return r.faction == id.faction or r.faction == "Both" end
  return N.routeFits(r, id)
end
-- how an arc stands now (its entry in the evaluation of its route), or nil if it isn't for this character
local function standing(arc, id, loc, far)
  if not arc or not routeOpen(arc.route, id, far) or not N.arcFits(arc, id) then return nil end
  for _, a in ipairs(evaluateRoute(arc.route, id, loc).arcs) do if a.arc == arc then return a end end
end
-- The open steps of an arc up to the last one of one of its quests (k, nil: all of it). With none, the quest that
-- has to be done first, and its title: the one the arc waits for, or the one its first waiting step does.
local function openUpTo(a, k)
  -- (a dungeon's quests stand side by side: only the one asked for counts, or what it waits for itself)
  if k and a.arc.route.dungeonRoute then
    local open, isOpen, need, title = {}, {}, nil, nil
    for _, st in ipairs(a.open) do isOpen[st] = true end
    for _, st in ipairs(a.arc.steps) do
      if st.qk == k then
        if isOpen[st] then open[#open + 1] = st
        elseif not need and st.gate == "wait" and not st.done and st.after then need, title = st.afterk, st.after end
      end
    end
    return open, need, title
  end
  local upto = #a.arc.steps
  if k then for si, st in ipairs(a.arc.steps) do if st.qk == k or st.ofk == k or st.partk == k then upto = si end end end
  if a.waits then return {}, a.arc.afterk, a.arc.after end
  local open = {}
  for _, st in ipairs(a.open) do if st.si <= upto then open[#open + 1] = st end end
  if #open > 0 then return open end
  for _, st in ipairs(a.arc.steps) do
    if st.si <= upto and st.gate == "wait" and not st.done then
      if st.takeIn then return open, st.qk, st.q end -- its quest is taken in another chapter
      if st.after or st.with then return open, st.afterk or st.withk, st.after or st.with end
    end
  end
  return open
end
-- The chain you chose to follow (the tracker's menu, char.ui.focus): any chain or chapter of any of your routes.
-- It takes the main line at once, below your level or above it (evaluateRoute lifts the level rule); the story's
-- own step waits in res.story. When the game wants another quest done first, the line leads there, through as
-- many chapters as that takes: res.focusFirst names that quest. Only when no chapter of yours has it does the
-- chain wait (res.focusWaiting, res.focusAfter).
local function follow(res, id, loc)
  local ui = ns.char and ns.char.ui
  local arc = ui and ui.focus and arcByKey[ui.focus]
  local a = arc and standing(arc, id, loc)
  if not a then return res end
  if a.done >= a.total then ui.focus = nil; return res end -- finished: the story has the line again
  res.focusDone, res.focusTotal = a.done, a.total
  local on, open, need, needTitle = a, openUpTo(a)
  local been = {}
  -- a dungeon's chapter: the nearest thing first, and what a quest of it waits for before the run itself
  if arc.route.dungeonRoute and ns.Runs then
    local runs
    open, runs = ns.Runs.order(a, id, loc)
    local st = open[1]
    if not st or ((st.a == "do" or st.inside) and not st.lead and not st.out and not ns.Runs.inside(arc)) then
      for _, w in ipairs(a.arc.steps) do
        if w.a == "accept" and w.gate == "wait" and w.afterk and not w.done and N.applies(w, id) and not (ns.char.ui.skipped or {})[w.key] then
          need, needTitle = w.afterk, w.after
          break
        end
      end
    end
  end
  -- the chapter a quest is done in, one of the same route before any other, with its open steps up to that quest;
  -- or, if that chapter needs something first as well, the one for that
  local function lead(k, title, depth)
    -- this route, then the others, then another race's starting zone, and a dungeon's chapter last: its quests' own
    -- chapters lead there better
    for pass = 1, 4 do
      for _, b in ipairs(questIn[k] or {}) do
        local mark = b.key .. "|" .. k
        local at = b.route == arc.route and 1 or b.route.dungeonRoute and 4 or routeOpen(b.route, id) and 2 or 3
        if not been[mark] and pass == at and routeOpen(b.route, id, true) and N.arcFits(b, id) then
          been[mark] = true
          local was = lifted[b.key]
          lifted[b.key] = true
          local bs = standing(b, id, loc, true)
          if bs then
            local steps, needs, needsTitle = openUpTo(bs, k)
            if #steps > 0 then return bs, steps, title end
            if needs and depth < 14 then
              local on2, steps2, title2 = lead(needs, needsTitle, depth + 1)
              if on2 then return on2, steps2, title2 end
            end
          end
          lifted[b.key] = was
        end
      end
    end
  end
  if #open == 0 or (arc.route.dungeonRoute and need) then
    local on2, steps2, title2
    if need then on2, steps2, title2 = lead(need, needTitle, 1) end
    if not on2 and #open > 0 then on2, steps2 = a, open -- nothing leads there: the run as it is
    elseif not on2 then
      res.focusWaiting, res.focusAfter = arc, needTitle
      res.focusDungeon = need and dungeonWith(group[need] or (type(need) == "number" and need) or nil, needTitle) or nil
      return res
    end
    on, open, res.focusFirst = on2, steps2, title2
  end
  res.story, res.storyUpcoming = res.step, res.upcoming
  if res.story and res.story.arc == on.arc then res.story = nil end -- the story is there already
  if res.side and res.side.arc == on.arc then res.side = nil end
  res.step, res.focus, res.upcoming = open[1], arc, {}
  for i = 2, #open do
    if #res.upcoming < 4 then res.upcoming[#res.upcoming + 1] = open[i] end
  end
  return res
end
-- ---------- what is finished gets handed in ----------
-- How long the way to a step's place takes, in seconds (nil: not known), and the place.
local function away(st, loc)
  local p = N.place(st)
  if not (p and p.x and loc and loc.x and ns.Roads and ns.Travel) then return nil, p end
  local place = ns.Travel.place
  local ok, secs = pcall(function()
    return ns.Roads.seconds(place({ zone = loc.zone, x = loc.x, y = loc.y }), place({ zone = p.zone, x = p.x, y = p.y }))
  end)
  return ok and secs or nil, p
end
-- The finished quests in your log that no line leads you to hand in, the nearest first: their chapter belongs to a
-- route you have left, or is a side chapter with nothing else to do. all: every finished quest, for a full log.
-- Each is { st = the hand-in, secs, near = in the zone you are in or within six minutes }.
local function finished(res, id, loc, all)
  local skipped, at, list = ns.char and ns.char.ui.skipped or {}, {}, {}
  for _, a in ipairs(res.arcs or {}) do at[a.arc] = a end
  for _, q in ipairs(N.log or {}) do
    local k = (q.complete or q.handIn) and q.id and known[q.id] and canonOf(q.id)
    local st, own
    for _, b in ipairs(k and questIn[k] or {}) do
      if routeOpen(b.route, id, true) and N.arcFits(b, id) then
        for _, s in ipairs(b.steps) do
          if s.a == "turnin" and s.qk == k and not s.inside and not skipped[s.key] and N.applies(s, id) then
            st = st or s
            -- a chapter still to come, or one with a line of its own, hands it in when its turn comes
            if b.route.dungeonRoute or b.route.sideRoute or (at[b] and (not b.side or at[b].open[1] ~= s)) then own = true end
          end
        end
      end
    end
    if st and (all or not own) then
      local secs, p = away(st, loc)
      local here = p and loc and p.zone ~= nil and (p.zone == loc.zone or p.zone == loc.realZone)
      list[#list + 1] = { st = st, secs = secs, near = here or (secs ~= nil and secs <= 360) }
    end
  end
  table.sort(list, function(a, b)
    if a.near ~= b.near then return a.near end
    local x, y = a.secs or 1e6, b.secs or 1e6
    if x ~= y then return x < y end
    return a.st.key < b.st.key
  end)
  return list
end
-- A quest you could abandon for room: one that has gone grey, the lowest first, but no class quest and none of the
-- chapters on your lines.
local function spare(res, id)
  local best
  local grey = N.greyLevel(id.level)
  for _, q in ipairs(N.log or {}) do
    local keep = not q.level or q.level <= 0 or q.level > grey
    for _, b in ipairs(q.id and known[q.id] and questIn[canonOf(q.id)] or {}) do
      if b.route.sideRoute or b == res.focus or (res.step and b == res.step.arc) or (res.side and b == res.side.arc) then keep = true end
    end
    if not keep and (not best or q.level < best.level) then best = q end
  end
  return best
end
-- A full log takes nothing more, so then what is finished comes first: the nearest hand-in, if it is within a quarter of
-- an hour, has the main line until there is room for a few quests again (res.fullFor is the step that waits for it).
-- With none, res.spare is a quest you could abandon. Short of that, a finished quest no line leads to takes the Side
-- line where its hand-in is near, and anywhere when that line would be empty.
local ROOM_AGAIN, FAR = 5, 900
local clearing = false
local function handIns(res, id, loc)
  local st, room = res.step, N.logRoom()
  if room >= ROOM_AGAIN then clearing = false end
  local stop = st and st.a == "accept" and room <= 0 and stateOf(st.qk) == "none"
  if stop or (clearing and st and not res.focus) then
    local f = finished(res, id, loc, true)[1]
    clearing = f ~= nil and (f.near or (f.secs ~= nil and f.secs <= FAR))
    if clearing and f.st ~= st then
      local up = { st }
      for _, s in ipairs(res.upcoming or {}) do if #up < 4 and s ~= f.st then up[#up + 1] = s end end
      res.fullFor, res.step, res.upcoming = st, f.st, up
    end
  end
  if res.side and res.step and res.side.qk and res.side.qk == res.step.qk then res.side = nil end
  local s = res.side
  if s and s.a == "accept" and room <= 0 and stateOf(s.qk) == "none" then s, stop = nil, true end -- it can't be taken now
  if stop and not res.fullFor then res.spare = spare(res, id) end
  if s and s.drop and ns.Drops and ns.Drops.has(s.dropk) then return end -- just looted: that first
  for _, f in ipairs(finished(res, id, loc)) do
    if (f.near or not s) and not (res.step and res.step.qk == f.st.qk) then
      res.side, res.sideFrom = f.st, f.st.arc.route ~= res.route and f.st.arc.route or nil
      break
    end
  end
end

-- res.side is the story route's own side arc; res.classSide the next step of your class quest chains (side
-- routes). The chain you follow, if any, goes over the story's step last.
function N.addSide(res, id, loc)
  for _, r in ipairs(routes) do
    if r.sideRoute and routeOpen(r, id) and not res.classSide then
      for _, a in ipairs(evaluateRoute(r, id, loc).arcs) do
        if a.ready and not lifted[a.arc.key] then res.classSide, res.sideRoute = a.open[1], r; break end
      end
    end
  end
  follow(res, id, loc)
  handIns(res, id, loc)
  if res.classSide and res.step and res.classSide.arc == res.step.arc then res.classSide = nil end
  -- the dungeon quests (Runs.lua), on a line of their own, or on the main line where one lies beside your way
  if ns.Runs and not (ns.db and ns.db.settings.dungeonLine == false) then
    for _, r in ipairs(routes) do
      if r.dungeonRoute and routeOpen(r, id) then
        ns.Runs.choose(res, evaluateRoute(r, id, loc).arcs, id, loc, lifted)
        ns.Runs.beside(res, loc)
      end
    end
  end
  return res
end

-- zone: your own choice of zone, if any. An arc there with an open step is picked before anything else, a side
-- arc of that zone included; res.zoned says the choice took. res.arcs: every arc of yours in route order, with
-- its open steps, how many steps it has and how many are behind you, and the level its next held step opens at.
evaluateRoute = function(route, id, loc, zone)
  local L = id.level
  local steps, done = routeStates(route, id, loc)
  local skipped = ns.char and ns.char.ui.skipped or {}
  local extras = not (ns.db and ns.db.settings.storyExtras == false)
  local room = N.logRoom()
  local noRoom -- quests a full log keeps you from taking where you stand (st.with)
  local drops -- accept steps that wait for an item to drop (Drops.lua)
  local doneCount, total, outleveled = 0, 0, 0
  local arcs, arcOrder = {}, {}
  local holdLevel
  local dead = {} -- quests that were outleveled before you did them
  local arc, arcOK
  local taking = {} -- by quest: the step that takes it, while it isn't taken (false: it is)
  for i = 1, #steps do
    local st = steps[i]
    if st.arc ~= arc then arc = st.arc; arcOK = not arc or N.arcFits(arc, id) end
    local mine = arcOK and arc ~= nil and lifted[arc.key] or false -- the chain you follow
    if arcOK and stepFits(st, id) and (extras or not st.opt or mine) then
      total = total + 1
      local a = arcs[st.arc]
      if not a then
        a = { arc = st.arc, open = {}, started = false, total = 0, done = 0 }
        arcs[st.arc] = a; arcOrder[#arcOrder + 1] = a
      end
      a.total = a.total + 1
      local gate = N.levelGate(st, L)
      -- The chain you follow isn't held for your level, nor left behind for it: you asked for it now. st.early is
      -- the level the guide would have waited for, st.late says it has gone grey, so the tracker can tell.
      st.early, st.late = nil, nil
      if mine and gate == "later" then gate, st.early = "ok", st.holdAt or ((st.qlevel or L) - 2)
      elseif mine and gate == "outleveled" then gate, st.late = "ok", true end
      -- A later part of a same-named chain (st.of) goes the way of the part before it: the game doesn't offer it
      -- once that one was left behind as grey.
      if mine then -- (nothing of a followed chain is left behind)
      elseif not done[i] and gate ~= "outleveled" then
        if st.ofk and dead[st.ofk] then gate = "outleveled" end
      elseif not done[i] and st.qk then
        dead[st.qk] = true
      end
      -- st.after: the quest this step's quest is offered after. Until that one is done the step waits, unless
      -- you hold its quest already; the arc goes on with what comes after it (a zone's errands don't depend on
      -- each other). A chain that waits as a whole carries after on its arc instead.
      if gate == "ok" and not done[i] and st.afterk and not afterDone(st)
        and (not st.qk or stepState(st) == "none") then
        gate = "wait"
      end
      -- st.with: a quest taken on the same visit as another one, if your log has room for it; otherwise it waits
      -- until that other quest is handed in and brings you back.
      if gate == "ok" and not done[i] and st.withk and stateOf(st.qk) == "none" then
        local s = stateOf(st.withk)
        if s == "active" or s == "ready" then
          local here = not (ns.Travel and ns.Travel.sameplace) or ns.Travel.sameplace(st, loc)
          if not here or room <= 0 then
            gate = "wait"
            if here and not skipped[st.key] then noRoom = noRoom or {}; noRoom[#noRoom + 1] = st end
          end
        end
      end
      -- arc.carried: hand-ins for quests taken elsewhere (dungeon quests). Each counts only while you hold it, and
      -- is asked for once the quest is complete.
      if arc and arc.carried and not done[i] and st.qk then
        local s = stateOf(st.qk)
        if s == "none" then total = total - 1; a.total = a.total - 1 end
        if s == "none" or (s == "active" and st.a == "turnin") then gate = "wait" end
      end
      -- the dungeon chapters (Runs.lua): their quests don't wait for one another. What is done inside waits until
      -- you hold the quest, a hand-in until it is complete; one with nothing to do for it only until you hold it.
      if route.dungeonRoute and not done[i] and st.qk and gate ~= "outleveled" and st.a ~= "accept" then
        local s = stepState(st)
        if s == "none" or (st.a == "turnin" and st.worked and s ~= "ready") then gate = "wait" end
      end
      -- A quest that starts from a drop waits, with all its steps, until the item is in your bags: nothing here
      -- asks you to farm for it. (The chain you follow does lead to the enemy.) The later parts of its chain wait
      -- with it: the notes of the same name (st.of) and, if the drop opens the rest of the arc, all that follows.
      st.fromDrop = nil
      local drop = route.drops and (route.drops[st.qk or false] or route.drops[st.ofk or false])
      if (drop or a.shut) and not mine and gate ~= "outleveled" and not done[i] and not skipped[st.key]
        and (not st.qk or stepState(st) == "none") and (a.shut or (not skipped[drop.key]
        and stateOf(drop.qk) == "none" and not (ns.Drops and ns.Drops.has(drop.dropk)))) then
        if st == drop then
          if gate == "ok" then drops = drops or {}; drops[#drops + 1] = st end
          if st.opens then a.shut = true end
        end
        gate, st.fromDrop = "wait", true
        total = total - 1; a.total = a.total - 1; a.dropwait = (a.dropwait or 0) + 1
      end
      -- What is asked for a quest you don't hold goes the way of the step that takes it: held and skipped with it, and
      -- waiting for it when another chapter takes it. (The dungeon chapters and the carried hand-ins: above.)
      local gone = skipped[st.key]
      st.takeIn = nil
      if st.qk and not route.dungeonRoute then
        local t = taking[st.qk]
        if st.a == "accept" then
          if done[i] then taking[st.qk] = false
          elseif t == nil or (t and t.gate ~= "ok") then taking[st.qk] = { st = st, gate = gone and "skipped" or gate } end
        elseif t and not done[i] and not gone and gate ~= "outleveled" and not (arc and arc.carried) and stepState(st) == "none" then
          local other = t.st.arc ~= st.arc
          if other and mine then gate, st.takeIn = "wait", t.st -- the chain you follow leads to that chapter first
          elseif t.gate == "skipped" then gone = true
          elseif t.gate ~= "ok" then gate, st.holdAt = t.gate, t.st.holdAt
          elseif other then gate = "wait" end
        end
      end
      st.gate = gate
      if done[i] or gone then
        doneCount = doneCount + 1; a.done = a.done + 1
        if done[i] and not st.leadIn then a.started = true end -- a skipped lead-in isn't a start
      elseif gate == "outleveled" then
        doneCount = doneCount + 1; outleveled = outleveled + 1; a.done = a.done + 1
      elseif gate == "later" then
        -- becomes yellow at quest level - 2 (or is offered at st.min)
        local need = st.holdAt or ((st.qlevel or L) - 2)
        if not holdLevel or need < holdLevel then holdLevel = need end
        -- (a side arc goes step by step, so it is the first held step that counts there)
        if not a.holdAt or (need < a.holdAt and not a.arc.side) then a.holdAt = need end
        if #a.open == 0 and not a.arc.carried and not drop and not route.dungeonRoute then a.held = true end -- a chain can't jump past a step that has to wait
      elseif gate == "wait" then
        a.waiting = (a.waiting or 0) + 1
      else
        a.open[#a.open + 1] = st
      end
    end
  end
  -- side arcs (long class chains spanning zones) run alongside the story and never block it. One can be
  -- followed when it has an open step that no waiting step comes before; a side arc with a home shows for that
  -- race, or once you've started it.
  local main, sides = {}, {}
  for _, a in ipairs(arcOrder) do
    -- an item in your bags that starts a quest: one click, so that comes first
    for n = 2, #a.open do
      local st = a.open[n]
      if st.drop and ns.Drops and ns.Drops.has(st.dropk) then table.remove(a.open, n); table.insert(a.open, 1, st); break end
    end
    -- carried quests don't wait for one another: one that is ready to hand in comes first
    if a.arc.carried then
      for n = 2, #a.open do
        local st = a.open[n]
        if st.a == "turnin" and stateOf(st.qk) == "ready" then table.remove(a.open, n); table.insert(a.open, 1, st); break end
      end
    end
    if lifted[a.arc.key] then
      -- the chain you follow is neither the story nor a side arc while you do (follow, above)
      a.waits = a.arc.afterk ~= nil and not a.started and stateOf(a.arc.afterk) ~= "done"
      a.can = #a.open > 0 and not a.waits
      a.ready, a.now = a.can, a.can
    elseif a.arc.side then
      -- arc.after: the story quest the arc's first quest is offered after. Until that one is done the arc waits,
      -- so the Side line never asks for a quest nobody offers yet.
      a.waits = a.arc.afterk ~= nil and not a.started and stateOf(a.arc.afterk) ~= "done"
      a.can = #a.open > 0 and not a.held and not a.waits
        and (not a.arc.home or a.started or N.raceMatch(a.arc.home, id)) or false
      a.ready = a.can -- (settled below, once the story's arc is known)
      sides[#sides + 1] = a
    else
      main[#main + 1] = a
    end
  end
  -- a.now: work there today. An arc you haven't started counts once its levels are in reach, so a travel note
  -- at the head of a zone ten levels up is not "a step open". The zone list and a chosen zone go by it.
  local function inReach(a) return a.started or not a.arc.lo or a.arc.lo <= L + 2 end
  for _, a in ipairs(main) do a.now = #a.open > 0 and inReach(a) end
  for _, a in ipairs(sides) do a.now = a.can and inReach(a) end
  -- choose the arc: in the zone you chose; else one you've started; else one in your race's home country
  -- (arc.home is a race filter, so a Night Elf starts the 10-20s in Darkshore, not Westfall); else the next
  -- green or yellow arc
  local pick, zoned
  local function fits(a) return #a.open > 0 and (a.open[1].diff == "green" or (a.open[1].qlevel or 0) <= L) end
  if zone then
    for _, a in ipairs(main) do if a.arc.zone == zone and a.started and #a.open > 0 then pick = a; break end end
    if not pick then
      for _, a in ipairs(main) do if a.arc.zone == zone and a.now then pick = a; break end end
    end
    if not pick then
      for _, a in ipairs(sides) do if a.arc.zone == zone and a.now then pick = a; break end end
    end
    zoned = pick ~= nil
  end
  if not pick then
    for _, a in ipairs(main) do if a.started and #a.open > 0 then pick = a; break end end
  end
  if not pick then
    for _, a in ipairs(main) do if a.arc.home and N.raceMatch(a.arc.home, id) and fits(a) then pick = a; break end end
  end
  if not pick then
    for _, a in ipairs(main) do
      if #a.open > 0 and (a.open[1].diff == "green" or (a.open[1].qlevel or 0) <= L) then pick = a; break end
    end
  end
  if not pick then for _, a in ipairs(main) do if #a.open > 0 then pick = a; break end end end
  -- Nothing of the story is open: a side arc takes the line before anything else is looked for, one you've
  -- started first. Quests fill a level gap, then dungeons.
  local sideFill
  if not pick then
    for _, a in ipairs(sides) do if a.started and a.now then pick = a; break end end
    if not pick then
      for _, a in ipairs(sides) do if a.now then pick = a; break end end
    end
    sideFill = pick ~= nil
  end
  -- The Side line. An arc marked near (a zone's extra quests) is offered where it is: once you've started it, in
  -- the zone you are in, or in the zone the story is in. near = "Ashenvale" names the zone such an arc starts in
  -- when that is not its own (a chain handed out in Astranaar that plays in Stonetalon): it is offered in both.
  -- The zone you are in comes first.
  local here, real = loc and loc.zone, loc and loc.realZone
  local function isIn(a, z)
    return z ~= nil and (a.arc.zone == z or a.arc.near == z)
  end
  local function offered(a)
    if not a.arc.near or a.started then return true end
    return isIn(a, here) or isIn(a, real) or (pick ~= nil and isIn(a, pick.arc.zone))
  end
  for _, a in ipairs(sides) do a.ready = a.can and offered(a) end
  local function sideIn(z)
    for _, a in ipairs(sides) do
      if a ~= pick and a.ready and (z == nil or isIn(a, z)) then return a.open[1] end
    end
  end
  local sideHere = (here and sideIn(here)) or (real and sideIn(real)) or nil
  -- A quest that only wants handing in (arc.carried) takes the line first where the trip is short (six minutes).
  local handIn
  for _, a in ipairs(sides) do
    if a ~= pick and a.ready and a.arc.carried then
      local secs = away(a.open[1], loc)
      if secs and secs <= 360 then handIn = a.open[1]; break end
    end
  end
  -- an item you have just looted starts a quest: that first of all
  local found
  for _, a in ipairs(sides) do
    if a ~= pick and a.can and a.open[1].drop and ns.Drops and ns.Drops.has(a.open[1].dropk) then found = a.open[1]; break end
  end
  local side = found or handIn or sideHere or (pick and sideIn(pick.arc.zone)) or sideIn(nil)
  local sideStarted
  for _, x in ipairs(sides) do
    if x ~= pick and x.ready and x.started then sideStarted = x.open[1]; break end
  end
  local cur, upcoming = nil, {}
  if pick then
    cur = pick.open[1]
    for i = 2, #pick.open do if #upcoming < 4 then upcoming[#upcoming + 1] = pick.open[i] end end
    for _, a in ipairs(main) do
      if a ~= pick then for _, st in ipairs(a.open) do if #upcoming < 4 then upcoming[#upcoming + 1] = st end end end
    end
  end
  return { route = route, step = cur, side = side, upcoming = upcoming, done = doneCount, total = total, id = id,
    outleveled = outleveled, holdLevel = (not cur) and holdLevel or nil, nextHold = holdLevel, arcs = arcOrder, zoned = zoned,
    sideFill = sideFill, sideHere = sideHere, sideStarted = sideStarted, noRoom = noRoom, drops = drops }
end

-- ---------- dungeons ----------
-- Dungeons that suit your level now, with the quests to pick up first. Dungeon quests may be orange or red.
function N.dungeons(id)
  id = id or ns.identity()
  local L = id.level
  local out = {}
  local D = ns.Data
  for _, r in ipairs(routes) do
    for _, arc in ipairs(r.dungeonRoute and r.arcs or {}) do
      local lo, hi = arc.lo or 1, arc.hi or 60
      local status = L <= hi and ((lo <= L and "now") or (lo - L <= 2 and "soon")) or nil
      if status and N.arcFits(arc, id) then
        local qs, own = {}, 0
        for _, st in ipairs(arc.steps) do
          if st.a == "accept" and not st.lead and not st.errand and N.applies(st, id) then
            local state = stepState(st)
            if state ~= "done" then
              -- a giver seen in game (by you or by another copy of the guide) beats what the route says
              local p = N.place(st)
              local where = st.inside and (st.npc and (st.npc .. ", inside") or "it starts inside") or p.zone
                and ((p.npc and (p.npc .. ", ") or "") .. (p.x and string.format("%s (%.1f, %.1f)", p.zone, p.x, p.y) or p.zone)) or ""
              if st.unsure and not p.real then where = where .. "; unconfirmed" end
              local after = state == "none" and st.after and N.questState(st.afterId or st.after) ~= "done" and st.after or nil
              qs[#qs + 1] = { title = st.q, id = st.id, where = where, state = state, inside = st.inside, after = after, step = st, xp = st.xp }
              if st.faction or st.class or arc.faction then own = own + 1 end
            end
          end
        end
        table.sort(qs, function(a, b) if a.title ~= b.title then return a.title < b.title end return a.step.si < b.step.si end)
        local door = arc.door
        -- quests for your own side or class come first, then quests for anyone, then a dungeon with nothing left for you
        out[#out + 1] = { name = arc.wing and arc.title or arc.dungeon, dungeon = arc.dungeon, arc = arc, min = lo, max = hi, zone = door and door.zone or arc.zone,
          where = door and string.format("%s (%.1f, %.1f)", door.zone, door.x, door.y) or arc.zone, status = status, quests = qs,
          diff = N.difficulty(lo, L), tier = own > 0 and 1 or (#qs > 0 and 2 or 3) }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.status ~= b.status then return a.status == "now" end
    if a.tier ~= b.tier then return a.tier < b.tier end
    if a.min ~= b.min then return a.min > b.min end -- among those in range, the higher one gives more XP
    return a.name < b.name
  end)
  return out
end

-- the quests done in a dungeon, for this character: their names, your class's first
function N.dungeonQuests(name, id)
  local mine, rest, seen = {}, {}, {}
  for _, r in ipairs(routes) do
    for _, arc in ipairs(r.dungeonRoute and r.arcs or {}) do
      if arc.dungeon == name and N.arcFits(arc, id) then
        for _, st in ipairs(arc.steps) do
          if st.a == "accept" and not st.lead and not st.errand and not seen[st.qk] and N.applies(st, id) then
            seen[st.qk] = true
            local t = st.class and mine or rest
            t[#t + 1] = st.q
          end
        end
      end
    end
  end
  for _, q in ipairs(rest) do mine[#mine + 1] = q end
  return mine
end

-- step -> done, with everything the route knows (later steps done, spells you know)
function N.stepStates(route)
  local steps, done = routeStates(route)
  local m = {}
  for i, st in ipairs(steps) do m[st] = done[i] end
  return m
end
-- not doing a chain at all: skip every step of it
function N.skipArc(arc)
  if not (arc and ns.char) then return end
  ns.char.ui.skipped = ns.char.ui.skipped or {}
  for _, st in ipairs(arc.steps) do ns.char.ui.skipped[st.key] = true end
  ns.fire("CE_NAV")
end

-- bringing a skipped chain back
function N.unskipArc(arc)
  local skipped = arc and ns.char and ns.char.ui.skipped
  if not skipped then return end
  for _, st in ipairs(arc.steps) do skipped[st.key] = nil end
  ns.fire("CE_NAV")
end
-- The tracker's menu. A zone of your own choice stays until you choose again (nil: the guide picks). It is kept by
-- its number.
function N.setZone(zone)
  if not ns.char then return end
  ns.char.ui.zone = zone and ns.Zones.key(zone) or nil
  ns.fire("CE_NAV")
end
-- A chain or chapter to follow before anything else (nil: the story has the line again). One you had skipped is
-- back with it.
function N.focusArc(arc)
  if not ns.char then return end
  ns.char.ui.focus = arc and arc.key or nil
  local skipped = arc and ns.char.ui.skipped
  if skipped then
    local all = true
    for _, st in ipairs(arc.steps) do if not skipped[st.key] then all = false; break end end
    if all then for _, st in ipairs(arc.steps) do skipped[st.key] = nil end end
  end
  ns.fire("CE_NAV")
end
-- The zones you could work in: every zone of your story routes with a step open now (open), and those whose
-- next step opens within three levels (at = that level). left = steps not behind you yet.
function N.zoneChoices()
  local id, loc = ns.identity(), ns.readLocation()
  local chosen = N.zoneWanted()
  local by, list = {}, {}
  for _, r in ipairs(routes) do
    if N.routeFits(r, id) then
      local res = evaluateRoute(r, id, loc)
      for _, a in ipairs(res.arcs) do
        local z = a.arc.zone
        if z then
          local e = by[z]
          if not e then
            e = { zone = z, label = N.zoneLabel(z, id.faction, r) or z, open = 0, left = 0, lo = a.arc.lo or 99, chosen = z == chosen }
            by[z] = e; list[#list + 1] = e
          end
          local open = a.now and #a.open or 0 -- (the rule the choice itself goes by)
          e.open = e.open + open
          e.left = e.left + (a.total - a.done)
          if open == 0 and a.holdAt and (not e.at or a.holdAt < e.at) then e.at = a.holdAt end
          if a.arc.lo and a.arc.lo < e.lo then e.lo = a.arc.lo end
        end
      end
    end
  end
  local out = {}
  for _, e in ipairs(list) do
    if e.open > 0 then e.at = nil end
    if e.open > 0 or e.chosen or (e.left > 0 and e.at and e.at <= id.level + 3) then out[#out + 1] = e end
  end
  table.sort(out, function(a, b)
    if (a.open > 0) ~= (b.open > 0) then return a.open > 0 end
    if a.lo ~= b.lo then return a.lo < b.lo end
    return a.zone < b.zone
  end)
  return out
end
-- The chains of your routes, in their order: what is left of each, how much of it has gone grey, its next step, or
-- the level it waits for; held: a quest of it is in your log. class: your class's chains (the side routes);
-- otherwise the chapters and side chapters of every story route of yours.
local function chains(kind)
  local id, loc = ns.identity(), ns.readLocation()
  local focus = ns.char and ns.char.ui.focus
  local skipped = ns.char and ns.char.ui.skipped or {}
  local out, order = {}, {}
  for _, r in ipairs(routes) do
    if routeOpen(r, id) and kind == (r.sideRoute and "class" or r.dungeonRoute and "dungeon" or "story") then order[#order + 1] = r end
  end
  if kind == "story" then table.sort(order, function(a, b) if a.min ~= b.min then return a.min < b.min end return a.id < b.id end) end
  for _, r in ipairs(order) do
    for _, a in ipairs(evaluateRoute(r, id, loc).arcs) do
      local skips, held, grey = false, false, 0
      for _, st in ipairs(a.arc.steps) do
        if skipped[st.key] then skips = true end
        if N.applies(st, id) and not st.done and not skipped[st.key] then
          if st.gate == "outleveled" then grey = grey + 1 end
          local s = st.qk and stateOf(st.qk)
          if s == "active" or s == "ready" then held = true end
        end
      end
      local dw = a.dropwait or 0 -- steps that wait for a drop are not in the chapter's count, but following it asks for them
      out[#out + 1] = { arc = a.arc, title = a.arc.title, zone = a.arc.zone, lvl = a.arc.lvl, left = a.total - a.done + dw, total = a.total + dw,
        drop = dw > 0 and dw == a.total - a.done + dw,
        grey = grey, held = held, next = a.ready and a.open[1] or nil, at = (not a.ready) and a.holdAt or nil, skipped = skips,
        focused = a.arc.key == focus }
    end
  end
  return out
end
function N.classChains() return chains("class") end
function N.chains() return chains("story") end
function N.dungeonChains() return chains("dungeon") end

-- a mark made by hand is remembered in order, so Undo takes back the last one made, whatever line it was on
local function noteMark(key)
  local ui = ns.char.ui
  ui.marks = ui.marks or {}
  ui.marks[#ui.marks + 1] = key
  while #ui.marks > 40 do table.remove(ui.marks, 1) end
end
function N.markDone(st)
  if st and ns.char then ns.char.manualDone[st.key] = true; noteMark(st.key); ns.fire("CE_NAV") end
end
function N.skip(st)
  if st and ns.char then
    ns.char.ui.skipped = ns.char.ui.skipped or {}
    ns.char.ui.skipped[st.key] = true
    noteMark(st.key)
    ns.fire("CE_NAV")
  end
end
function N.undo()
  -- un-mark the most recent manual mark or skip
  local c = ns.char
  if not c then return end
  local marks = c.ui.marks
  while marks and #marks > 0 do
    local k = table.remove(marks)
    if c.manualDone[k] or (c.ui.skipped and c.ui.skipped[k]) then
      c.manualDone[k] = nil
      if c.ui.skipped then c.ui.skipped[k] = nil end
      ns.fire("CE_NAV")
      return true
    end
  end
  -- marks older than the log: the last one in route order
  local cur = N.current()
  if not cur then return end
  local steps = routeStates(cur.route)
  for i = #steps, 1, -1 do
    local k = steps[i].key
    if c.manualDone[k] or (c.ui.skipped and c.ui.skipped[k]) then
      c.manualDone[k] = nil
      if c.ui.skipped then c.ui.skipped[k] = nil end
      ns.fire("CE_NAV")
      return true
    end
  end
end

-- Where a step is: collected in-game data first (real NPC spots), the route's data otherwise. Of a quest with
-- several parts, some of them finished: where the next one is done (Assist.lua).
function N.place(st)
  if not st then return nil end
  if st.drop and ns.Drops and ns.Drops.has(st.dropk) then return { use = st.drop } end -- it is in your bags
  local part = ns.Assist and ns.Assist.part(st)
  if part then return part end
  local c = ns.Collector and ns.Collector.placeFor(st)
  if c then return { npc = c.npc or st.npc, zone = c.zone, x = c.x, y = c.y, real = true } end
  return { npc = st.npc, zone = st.zone, x = st.x, y = st.y }
end

-- You've walked to a travel step: it's done now, not at the next quest event. Travel.lua calls this about once
-- a second with your position; it only looks at the steps on show.
local function arrivedAt(st, loc)
  return st and st.a == "go" and not st.done and stepDone(st, loc)
end
function N.arrive(loc)
  local res = last
  if dirty or not res or not loc then return false end
  if arrivedAt(res.step, loc) or arrivedAt(res.side, loc) or arrivedAt(res.classSide, loc) or arrivedAt(res.story, loc) then
    ns.fire("CE_NAV")
    return true
  end
  if ns.Runs and ns.Runs.moved(res, loc) then ns.fire("CE_NAV"); return true end
  return false
end

-- ---------- waypoints ----------
-- the client's map of a zone: the number the guide has for it, else the map called that in the client's own list
local mapIdCache = {}
local function mapIdFor(zone)
  if not zone or not C_Map then return nil end
  if mapIdCache[zone] ~= nil then return mapIdCache[zone] or nil end
  local found = ns.Zones.map(zone)
  if found then mapIdCache[zone] = found; return found end
  local function walk(parent, depth)
    if found or depth > 3 or not C_Map.GetMapChildrenInfo then return end
    for _, info in ipairs(C_Map.GetMapChildrenInfo(parent) or {}) do
      if info.name == zone then found = info.mapID; return end
      walk(info.mapID, depth + 1)
    end
  end
  for _, root in ipairs({ 946, 947, 1414, 1415 }) do walk(root, 0) end
  mapIdCache[zone] = found or false
  return found
end
N.mapIdFor = mapIdFor

local tomtomUid
function N.setWaypoint(step)
  local st = N.place(step)
  if not st or not st.x then return false end
  if ns.Travel and ns.Travel.stop then st = ns.Travel.stop(st) end -- the way in, for a place with one door
  local map = mapIdFor(st.zone)
  local title = (st.door and "The way into " .. st.door.name) or st.npc or step.q or step.text or "Jartin's Leveling Guide"
  if TomTom and TomTom.AddWaypoint and map then
    if tomtomUid and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, tomtomUid) end
    local ok, uid = pcall(TomTom.AddWaypoint, TomTom, map, st.x / 100, st.y / 100, { title = title, persistent = false, minimap = true, world = true })
    if ok then tomtomUid = uid; return true end
  end
  if map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
    local ok = pcall(function()
      C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, st.x / 100, st.y / 100))
      if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    end)
    if ok then return true end
  end
  return false
end

-- Direction and distance from you to a step (for the arrow). Returns angle (radians, relative to facing), yards.
-- Travel.lua replaces this with one that knows flight paths and boats.
function N.bearing(step)
  local st = N.place(step)
  if not st or not st.x or not C_Map or not C_Map.GetBestMapForUnit then return nil end
  local loc = ns.readLocation()
  if loc.zone ~= st.zone or not loc.x then return nil, nil, "Travel to " .. (st.zone or "?") end
  local map = loc.mapId
  local px, py, tx, ty = loc.x / 100, loc.y / 100, st.x / 100, st.y / 100
  local yards
  if C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local ok, a, b = pcall(function()
      local _, p1 = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(px, py))
      local _, p2 = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(tx, ty))
      return p1, p2
    end)
    if ok and a and b then
      local ax, ay = a:GetXY(); local bx, by = b:GetXY()
      yards = math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
    end
  end
  local facing = GetPlayerFacing and GetPlayerFacing()
  if not facing then return nil, yards end
  -- map y grows southward; angle 0 = north, counter-clockwise like GetPlayerFacing
  local angle = math.atan2(-(tx - px), -(ty - py))
  return angle - facing, yards
end

-- ---------- events ----------
-- learn quest levels when you talk to quest givers; the route is looked at again only if one of them was news
ns.on("GOSSIP_SHOW", function()
  local news = false
  if C_GossipInfo and C_GossipInfo.GetAvailableQuests then
    for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do if N.learnLevel(ns.plain(q.questID) or q.title, q.questLevel) then news = true end end
  elseif GetGossipAvailableQuests then
    local t = { GetGossipAvailableQuests() }
    local stride = 7
    if #t % 7 ~= 0 and #t % 6 == 0 then stride = 6 end
    for i = 1, #t, stride do
      if type(t[i]) == "string" and type(t[i + 1]) == "number" and N.learnLevel(t[i], t[i + 1]) then news = true end
    end
  end
  if news then ns.fire("CE_NAV") end
end)
ns.on("QUEST_GREETING", function()
  local news = false
  if GetNumAvailableQuests and GetAvailableTitle and GetAvailableLevel then
    for i = 1, GetNumAvailableQuests() do if N.learnLevel(GetAvailableTitle(i), GetAvailableLevel(i)) then news = true end end
  end
  if news then ns.fire("CE_NAV") end
end)

-- What can change your place in the route: taking or handing in a quest, a new zone, a new level.
for _, ev in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP" }) do
  ns.on(ev, function() ns.fire("CE_NAV") end)
end
-- The quest log changes many times a minute (every kill that counts), and nearly always it's only an objective's
-- count. Core reads the log once per burst (CE_QUESTLOG); the route is looked at again only when a quest
-- arrived, left, became complete or changed level.
local lastSig
local function signature(log)
  local h = #log
  for i = 1, #log do
    local q = log[i]
    local id = q.id
    if type(id) ~= "number" then
      id = 0
      local t = q.title or ""
      for j = 1, #t do id = (id * 31 + t:byte(j)) % 1000003 end
    end
    h = (h * 131 + id * 2 + ((q.complete or q.handIn) and 1 or 0)) % 2147483647
    h = (h * 131 + (tonumber(q.level) or 0)) % 2147483647
  end
  return h
end
ns.on("CE_QUESTLOG", function(log)
  if type(log) ~= "table" then return end
  local sig = signature(log)
  if sig == lastSig then return end
  lastSig = sig
  handed = log
  ns.fire("CE_NAV")
end)
