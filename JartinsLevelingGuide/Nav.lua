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
local runIn = {}          -- quest -> the dungeon chapters it is done in: "do", or "hand" where whoever takes it is in there
local leadIns = {}        -- quest -> it only leads to another one, which the game offers without it too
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
-- what QuestLinks.lua says about a quest: the groups of quests before it (g.kind and their ids), the level the game offers it from (l.min), and
-- the quests that take it away (l.off)
local linkOf = {}
local function links(qid)
  local l = linkOf[qid]
  if not l then
    l = {}
    for kind, ids in ((ns.QuestLinks or {})[qid] or ""):gmatch("(%a)([%d/]+)") do
      if kind == "m" then l.min = tonumber(ids)
      else
        local g = { kind = kind }
        for q in ids:gmatch("%d+") do g[#g + 1] = tonumber(q) end
        if kind == "x" then l.off = g else l[#l + 1] = g end
      end
    end
    linkOf[qid] = l
  end
  return l
end
local waitOn = {} -- quest -> the steps and chapters, of every route, that wait for it
local function link(route)
  local n = 0
  local list = {}
  local arcSeen = {}
  local notedIn = route.keyRoute and function() end or notedIn -- (Keys.lua: its steps are those of other chapters)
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
    arc.key = numbered(arcSeen, route.id .. "|" .. tostring(arc.was or arc.title)) -- (arc.was: its name before a change)
    local lo, hi = rangeOf(arc.lvl)
    arc.lo, arc.hi = lo or false, hi or false
    arc.afterk = linkTo(arc.afterId, arc.after)
    arcByKey[arc.key] = arc
    local first = {}
    local seen = {}
    for si, st in ipairs(arc.steps) do
      n = n + 1
      st.arc, st.index, st.si = arc, n, si
      if st.path or st.home then arc.gets = true end
      st.key = numbered(seen, arc.key .. "|" .. tostring(st.a) .. "|" .. ident(st))
      if st.of then st.ofk = linkTo(st.ofId, st.of); notedIn(st.ofk, arc) end
      local w = st.q and not st.after and not st.leadIn and st.a ~= "accept" and waitsFor[register(st.id, st.q)]
      if w then st.after, st.afterId = w.after, w.afterId end
      if st.after then st.afterk = linkTo(st.afterId, st.after) end
      if st.with then st.withk = linkTo(st.withId, st.with) end
      -- a note that stands for a quest (a later part of a same-named chain): the chapter has that quest too
      if st.haveId or st.doneId then st.partk = register(st.doneId or st.haveId); notedIn(st.partk, arc) end
      if st.drop then st.dropk = st.dropId or norm(st.drop); if not route.keyRoute then N.dropItems[st.dropk] = st end end
      if st.q then
        local k = register(st.id, st.q)
        st.qk = k
        if st.leadIn then leadIns[k] = true end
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
        st.errand = st.out and st.qk and not doing[st.qk] and not st.unlocks or nil -- (unlocks: it gives you the key to the door)
        local how = st.qk and (st.a == "turnin" and st.inside and "hand" or st.a == "do" and not st.lead and not st.out and "do")
        if how then runIn[st.qk] = runIn[st.qk] or {}; runIn[st.qk][arc] = how end
      end
    end
  end
  -- route.needed: quest -> the highest level of a quest that waits for it (after, on a step or an arc, or a sure link of ForeverDB's), or that
  -- waits for one which waits for it, and so on up the chain. A quest that has gone grey is still worth doing while it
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
        if st.a == "accept" and st.id then
          for _, qid in ipairs(type(st.id) == "table" and st.id or { st.id }) do
            for _, g in ipairs(links(qid)) do if g.kind == "h" then for _, q in ipairs(g) do if canonOf(q) ~= st.qk then need(canonOf(q), lvl) end end end end
          end
        end
        if lvl and (not top or lvl > top) then top = lvl end
      end
      if arc.afterk then need(arc.afterk, top or arc.hi or nil) end
    end
  until not moved
  route.needed = needed
  -- and who waits for a quest in any route, for N.opensHere
  for _, arc in ipairs(route.keyRoute and {} or route.arcs) do
    if arc.afterk then local w = waitOn[arc.afterk] or {}; waitOn[arc.afterk] = w; w[#w + 1] = arc end
    for _, st in ipairs(arc.steps) do
      if st.afterk and st.afterk ~= st.qk then local w = waitOn[st.afterk] or {}; waitOn[st.afterk] = w; w[#w + 1] = st end
      if st.a == "accept" and st.id then
        for _, qid in ipairs(type(st.id) == "table" and st.id or { st.id }) do
          for _, g in ipairs(links(qid)) do if g.kind == "h" then for _, q in ipairs(g) do
            local k = canonOf(q)
            if k ~= st.qk then local w = waitOn[k] or {}; waitOn[k] = w; if w[#w] ~= st then w[#w + 1] = st end end
          end end end
        end
      end
    end
  end
  route.count = n
  route.steps, route.yours = list, nil
end
function N.addRoute(route)
  routes[#routes + 1] = route
  link(route)
end
-- Every route again, once all are in, if a list of ids was met after one of its quests had been keyed by itself.
function N.relink()
  if not N.stale then return false end
  N.stale = nil
  titleOf, byTitle, questIn, runIn, N.dropItems = {}, {}, {}, {}, {}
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
-- While an answer is worked out (compute) nothing in the game changes, and the same is asked many times over: how a quest
-- stands, and how a route does (for the story, the Side line and a chain you follow). So each is worked out once and kept
-- until the answer is there. state: by quest; route: by route (reading, below).
local memory
-- "if you pick up Scarab Shells first, you can't pick up Tran'rek" (the owner, 2026-12-30): the game offers a quest that only leads to another
-- until you have that one, and of some quests only one. Then it is behind you, as if it were done; back again if you give the other one up.
local function off(id)
  local by = links(id).off
  if by then for _, q in ipairs(by) do if logIds[q] or turnedIds[q] or flagged(q) then return true end end end
  return false
end
-- by st.qk: "done" (or no longer offered), "ready" (complete in your log, or nothing left but to hand it in), "active" or "none"
local RANK = { none = 0, done = 1, active = 2, ready = 3 }
local function readState(k)
  if type(k) == "number" then
    if turnedIn[k] then return "done" end
    if logState[k] then return logState[k] end
    if flagged(k) then turnedIn[k] = true; return "done" end -- (also before the guide was installed)
    return stray[titleOf[k] or false] or off(k) and "done" or "none"
  end
  -- no id to go by: the quests of that title
  local best = stray[k or false] or "none"
  for _, id in ipairs(byTitle[k or false] or {}) do
    local s = turnedIn[id] and "done" or logState[id] or (flagged(id) or off(id)) and "done" or "none"
    if RANK[s] > RANK[best] then best = s end
  end
  return best
end
local function stateOf(k)
  if not memory then return readState(k) end
  local s = memory.state[k or false]
  if not s then s = readState(k); memory.state[k or false] = s end
  return s
end
local function idState(qid)
  if logIds[qid] then return logIds[qid] end
  return (turnedIds[qid] or flagged(qid)) and "done" or "none"
end
-- the key of a step's quest (a step that came through N.addRoute has it)
local function keyOf(st) return st.qk or (st.q or st.id) and register(st.id, st.q) or nil end
local function stepState(st) -- stateOf(keyOf(st)), written out: no line of an answer is read more often
  local k = st.qk or keyOf(st)
  return memory and memory.state[k or false] or stateOf(k)
end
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
-- Does a route speak of this quest? By its id wherever the client tells one: some 500 titles belong to several quests. Beside an id the title
-- counts only for the few quests no source has the id of (their key is the title itself).
function N.inGuide(id, title)
  local t = title and norm(title)
  if id then return known[id] or t and titleOf[t] ~= nil or false end
  return t and byTitle[t] ~= nil or false
end
-- the id of the n-th quest on offer in a giver's greeting window, where the client tells it
function N.offeredId(n)
  if not GetAvailableQuestInfo then return nil end
  local ok, _, _, _, _, id = pcall(GetAvailableQuestInfo, n)
  id = ok and tonumber(ns.plain(id)) or nil
  return id and id > 0 and id or nil
end
-- is the quest behind you that this step's quest is offered after (st.after)
local function afterDone(st) return stateOf(st.afterk) == "done" end
-- how a quest named by such a link stands (one step may stand for several quests of one name: any of them will do)
local function linkState(q)
  local s = idState(q)
  return s == "none" and canonOf(q) ~= q and stateOf(canonOf(q)) or s
end
-- the level from which the game offers a step's quest (of a step for several quests: the first of them it offers)
local function least(st) -- (kept with the step: st.least)
  local low
  for _, q in ipairs(type(st.id) == "table" and st.id or { st.id }) do local m = links(q).min or 1; low = math.min(low or m, m) end
  st.least = low or 1
  return st.least
end
local taken, takenFor = {}, nil -- quest id -> does a chapter of yours take it? (kept while you are the same character: takes, below)
local takes      -- (below)
-- Would the game offer a step's quest yet? QuestLinks.lua has the quests ForeverDB names before it. Asked where a step is taken before its turn: in
-- its turn the file's own order and its links (st.after) decide, so a hint that is wrong there costs nothing but the grouping. A missing quest
-- counts where a chapter of yours takes it, or where ForeverDB is sure of it (h). What is sure keeps a step from the line altogether (lacking).
local function onOffer(st, id)
  local function missing(qid)
    for _, g in ipairs(links(qid)) do
      local ok, mine = false, false
      for _, q in ipairs(g) do
        local s = linkState(q)
        if s == "done" or (g.kind == "a" and s ~= "none") then ok = true; break end
        if takes(q, id) then mine = true end
      end
      if not ok and (mine or g.kind == "h") then return true end
    end
    return false
  end
  if type(st.id) ~= "table" then return not st.id or not missing(st.id) end
  for _, q in ipairs(st.id) do if not missing(q) then return true end end
  return false
end
-- The quest the game surely wants first before it offers this step's, as st.qk; nil: it is on offer, by what is known. Sure is what has to be done
-- or in your log (h, a), and one of several (o) where a chapter of yours takes one of them; the rest (n, t) may only show the way to it.
-- (shut: quests that aren't on offer themselves; whatever comes after one of them by any link isn't either. past: quests the guide counts as done
-- without the game saying so: you know the spell they teach). Then "never" when nothing of yours leads to one of them: no chapter takes it, or you
-- skipped it, or it is a story extra and those are switched off (which leaves the link as sure as it was).
local function lacksOf(qid, id, shut, past)
  local first, never
  for _, g in ipairs(links(qid)) do
    local kind = g.kind
    local ok, sure = false, kind == "h" or kind == "a"
    if sure or shut or kind == "o" then
      for i = 1, #g do
        local q = g[i]
        local s, k = linkState(q), canonOf(q)
        if s == "done" or kind == "a" and s ~= "none" or past and past[k] then ok = true; break end
        sure = sure or shut and shut[k] or kind == "o" and takes(q, id, true)
      end
      if sure and not ok then
        local way
        for i = 1, #g do
          local k = canonOf(g[i])
          if takes(g[i], id) and not (shut and shut[k] == "never") then way = k; break end
        end
        first, never = first or way or canonOf(g[1]), never or not way
      end
    end
  end
  return first, never
end
local function lacking(st, id, shut, past)
  if shut and next(shut) == nil then shut = nil end
  if type(st.id) ~= "table" then if st.id then return lacksOf(st.id, id, shut, past) end return nil end
  local k, never = nil, true
  for _, qid in ipairs(st.id) do
    local lacks, no = lacksOf(qid, id, shut, past)
    if not lacks then return nil end
    k, never = k or lacks, never and no
  end
  return k, never
end
-- ... and its title
local function wantsFirst(st, id, shut)
  local k, title = lacking(st, id, shut), nil
  for _, b in ipairs(k and questIn[k] or {}) do for _, s in ipairs(b.steps) do if s.qk == k and s.q then title = title or s.q end end end
  return k, title
end
-- Is a step's spot on a zone's map? (The game counts the far end of some maps as the next zone.)
local function onMap(st, zone)
  local M = ns.Travel and ns.Travel.map
  if not (M and st.x and st.zone) then return false end
  local c, l, t = M.toCont(zone, 0, 0)
  local c1, r, b = M.toCont(zone, 100, 100)
  local c2, x, y = M.toCont(st.zone, st.x, st.y)
  return (c and c == c1 and c == c2 and x >= l and x <= r and y >= t and y <= b) and true or false
end
-- log: a quest-log reading to use (ns.readQuestLog); read now if not given
function N.refreshQuests(log)
  logState, turnedIn, logLevel, stray = {}, {}, {}, {}
  logIds, turnedIds = {}, {}
  memory = nil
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
  if st.class and st.class ~= id.class or st.notClass and st.notClass == id.class then return false end
  if st.race and not N.raceMatch(st.race, id) then return false end
  if st.faction and st.faction ~= id.faction then return false end
  if st.dies and id.hard ~= false then return false end -- (a quest that wants you to die, and what follows it: Core.lua)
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
  -- only a word that sends you to another quest (st.word, its id): behind you once you have that one
  if st.word and stepState(st) == "none" and stateOf(canonOf(st.word)) ~= "none" then return true end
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
    -- What there is to get there, a flight path (st.path) or your home (st.home, the town), you have or you don't: "Why didn't it wait for me
    -- to set my hearthstone to Riverglades before moving on?" (the owner, 2026-12-28). Being near counts only where the client doesn't tell,
    -- and so does the mark the guide made for that until 2.22.0 (true; "got": you had it once, and your home may move on).
    local mark, got = c and c.reached and c.reached[st.key], nil
    if mark ~= "got" then
      if st.path then got = ns.Roads and ns.Roads.pathAt(st) elseif st.home then got = ns.Hearth and ns.Hearth.homeAt(st) end
    end
    if got then
      if c and st.key then c.reached = c.reached or {}; c.reached[st.key] = "got" end
      return true
    elseif got == false then return false
    elseif mark then return true end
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

-- The steps of a route that your class, race and faction can see, in order: listed once.
local function yours(route, id)
  local for_ = route.yours and route.yoursFor
  if for_ and for_[1] == id.class and for_[2] == id.race and for_[3] == id.faction and for_[4] == id.raceName and for_[5] == id.hard then return route.yours end
  local l = {}
  for _, arc in ipairs(route.arcs) do
    local fits = N.arcFits(arc, id)
    for _, st in ipairs(arc.steps) do
      if fits and stepFits(st, id) then l[#l + 1] = st else st.done = false end
    end
  end
  route.yours, route.yoursFor = l, { id.class, id.race, id.faction, id.raceName, id.hard }
  return l
end
-- Every step of a route that is for you, and whether it's done. A step also counts as done once any later step of the same
-- quest is done (you skipped ahead). Each step's answer is also left on it as st.done, for the windows that list a route.
local function routeStates(route, id, loc)
  id = id or ns.identity()
  loc = loc or ns.readLocation()
  local steps = yours(route, id)
  -- a chain whose spell you already know is done up to the step that teaches it (learnedHere), or all of it
  -- once you're learnsAll or higher, or when no step of yours is marked
  local learnedTo
  for _, arc in ipairs(route.arcs) do
    if arc.learns and knows(arc.learns) then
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
  -- A travel step or a hint is behind you once the quest step after it is done (the next one that is neither skipped nor
  -- grey), or a later one in the same zone. One that was done early in another zone says nothing about it.
  local beyond, nextDone = {}, false
  local past, nextPast = {}, false -- the same by the quests handed in: what there is to get somewhere waits though you took the next quest first
  local skipped = ns.char and ns.char.ui.skipped or {}
  local arc
  for i = #steps, 1, -1 do
    local st = steps[i]
    if st.arc ~= arc then
      arc = st.arc; beyond, nextDone = {}, false
      if arc and arc.gets then past, nextPast = {}, false end
      if route.dungeonRoute then laterDone = {} end -- (a quest with work in several dungeons stands in each of their chapters)
    end
    local d = stepDone(st, loc)
    if not d and ((learnedTo and learnedTo[arc] and st.si <= learnedTo[arc]) or (st.learns and knows(st.learns))) then d = true end
    local k = keyOf(st)
    if k and laterDone[k] then d = true end
    -- a part followed by its id: handing it in (or ticking that note) also settles the note for taking it
    local part = st.haveId or st.doneId
    if part and laterDone[part] then d = true end
    local z = st.zone or arc and arc.zone or ""
    if st.path or st.home then if nextPast or past[z] then d = true end
    elseif (st.a == "go" or (st.a == "note" and not st.doneId and not st.haveId)) and (nextDone or beyond[z]) then d = true end
    if k and not st.leadIn then -- an untaken lead-in skips only itself
      if d then
        laterDone[k] = true; beyond[z], nextDone = true, true
        if arc.gets then nextPast = stateOf(k) == "done"; past[z] = past[z] or nextPast end
      elseif nextDone and not skipped[st.key] and N.levelGate(st, id.level) ~= "outleveled" then nextDone, nextPast = false, false end
    end
    if d and part then laterDone[part] = true end
    st.done = d
    done[i] = d
  end
  return steps, done
end

-- a story route for this character (side routes, the class quests, run alongside and are never picked)
function N.routeFits(r, id)
  return not r.sideRoute and not r.dungeonRoute and not r.keyRoute and (r.faction == id.faction or r.faction == "Both") and (not r.race or N.raceMatch(r.race, id))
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
  ["Deadwind Pass"] = "55-60",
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
local colours, coloursFor = {}, nil -- quest level -> its colour at that level of yours
function N.difficulty(ql, L)
  if not ql then return "unknown" end
  if coloursFor ~= L then colours, coloursFor = {}, L end
  local c = colours[ql]
  if not c then
    local d = ql - L
    c = d >= 5 and "red" or d >= 3 and "orange" or d >= -2 and "yellow" or ql > N.greyLevel(L) and "green" or "grey"
    colours[ql] = c
  end
  return c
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
-- Quest level for a step: your log (what the game itself says goes before the guide's list: the owner, 2026-12-31), the route's data, what
-- we've learned, else an estimate from the arc's level range.
function N.questLevel(st)
  if st.qk and logLevel[st.qk] then return logLevel[st.qk], true end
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
    if qs.lvl then return qs.qk and logLevel[qs.qk] or qs.lvl, true end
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

function N.opensAt(st) -- the level from which the guide asks for a quest (what the game offers, and yellow; a dungeon's may be orange or red)
  return math.max(st.min or 1, st.least or least(st), N.isDungeonQuest(st) and 1 or (N.questLevel(st) or 1) - 2)
end
-- A grey quest that nothing still worth doing waits for, and no class quest: those reward class spells, weapons and abilities, worth doing at
-- any level.
local function needless(st, L)
  local opens = st.qk and N.opensHere(st.qk)
  return not (opens and N.difficulty(opens, L) ~= "grey" or st.class or st.arc and st.arc.class)
end
function N.leftGrey(st, L) -- does the guide leave it out as grey, as long as you haven't taken it?
  return not (ns.db and ns.db.settings.levelFilter == false) and N.difficulty(N.questLevel(st), L) == "grey" and needless(st, L)
end
function N.inColour(st, L) -- green or yellow to you (or grey), or a dungeon's quest
  local c = N.difficulty(N.questLevel(st), L)
  return c ~= "orange" and c ~= "red" or N.isDungeonQuest(st)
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
  -- (the game's own level for a pickup, whatever the settings say: until 2.22.1 a character with nothing left to do at level 9 was sent off
  -- to pick up The Drowned City's quests, which nobody offers before 30)
  if s == "none" and st.a == "accept" and L < (st.least or least(st)) then st.holdAt = st.least; return "later" end
  if not ns.db or ns.db.settings.levelFilter == false then return "ok" end
  if st.a == "turnin" and (s == "ready" or s == "active") then -- always hand in what you hold
    -- (but not before its own work: what is held back for its colour holds its hand-in. A dungeon's quest waits for the run: Runs.lua)
    for _, w in ipairs(s == "active" and st.arc and not N.isDungeonQuest(st) and st.arc.steps or {}) do
      if w.a == "do" and w.qk == st.qk and applies(w, ns.identity()) and N.levelGate(w, L) == "later" then st.holdAt = w.holdAt; return "later" end
    end
    return "ok"
  end
  if diff == "grey" then return s == "none" and needless(st, L) and "outleveled" or "ok" end
  if diff == "orange" or diff == "red" then
    if not N.isDungeonQuest(st) then return "later" end
    -- (the story and the side chapters go for them two levels before their chapter begins, no sooner)
    local arc, r = st.arc, st.arc and st.arc.route
    if st.a == "accept" and s == "none" and arc and L < (arc.lo or 1) - 2 and not (r.dungeonRoute or r.sideRoute or r.keyRoute) then
      st.holdAt = arc.lo - 2
      return "later"
    end
    -- dungeon quest: fine to pick up and hand in early, but don't send you into the dungeon until it's in range
    if st.a == "do" then
      local arcD = st.arc and type(st.arc.dungeon) == "string" and st.arc.dungeon
      local d = ns.Data.DUNGEON_BY_NAME[arcD or dungeonOf(st) or ""]
      -- a dungeon the table doesn't have: its run step carries the dungeon's lowest level as lvl
      -- (a chapter of Dungeon_Quests.lua has its dungeon's range, or its wing's)
      local need = st.arc and st.arc.route and st.arc.route.dungeonRoute and st.arc.lo or d and d.min or st.lvl
      if need and L < need - 2 then st.qlevel = need; return "later" end
    end
  end
  return "ok"
end

-- Current position in the route.
-- Story order is kept inside each arc. Between arcs: finish the arc you're in, otherwise start the
-- next arc whose first quest is green (or at worst yellow), so you're never sent into orange or red open-world quests.
local evaluateRoute
local given, givenUp -- the quests you skipped a later step of (N.cut)
-- the zone you chose to work in (char.ui.zone), by name
function N.zoneWanted()
  local z = ns.char and ns.char.ui.zone
  return z and ns.Zones.name(z) or nil
end
-- The chain you follow (char.ui.focus), and a chapter with a quest it needs first: arc.key -> true. Your level
-- holds none of their steps back, and the story and the Side line are picked from the others. "asked": a dungeon you said
-- Yes to (char.ui.run, Runs.lua): only the quests you can have now, so what the game doesn't offer yet still waits, and
-- what has gone grey or comes from a drop is still left out.
local lifted = {}
local function lift(arc, how) -- how: true, "asked" or nil
  if lifted[arc.key] == how then return end
  lifted[arc.key] = how
  if memory then memory.route[arc.route] = nil end -- (its route stands differently now)
end
-- What is inside a dungeon waits for the dungeon. Your Yes to its question leads in there, or your own choice from the menu (Runs.lua),
-- never the story or a side chapter by itself: until 2.22.1 a No to Krol'dok Stronghold was followed by the story's own chapter in there.
-- They take a dungeon's quests and hand in what is complete; the chain you follow does lead there. The dungeon's name for the work of such
-- a quest, for its hand-in until it is complete, and for one that is handed in in there; nil for any other step.
local function indoors(st, id)
  local where = st.a ~= "accept" and st.qk and runIn[st.qk]
  if not where then return nil end
  local r, name = st.arc.route, nil
  if r.dungeonRoute or r.sideRoute or r.keyRoute or lifted[st.arc.key] then return nil end
  for arc, how in pairs(where) do
    if (st.a == "do" or how == "hand" or stepState(st) ~= "ready") and N.arcFits(arc, id) then
      local n = arc.wing and arc.title or arc.dungeon
      if not name or n < name then name = n end
    end
  end
  return name
end
-- ---------- what lies behind a zone above your level ----------
-- "When routing, don't take the player through zones that they're not high enough to enter" (the owner, 2026-12-27). The arrow goes round
-- such a zone where it can (Roads.lua). A step with no other way to it waits until you are high enough for the way, as an orange quest
-- waits until it is yellow; so does one deep inside a zone above your level, a dungeon's red quest for one. N.wall(st): from which
-- level on it is open (at), and the zone in the way (by); nil if it is now. The way begins where you stand, or where a spell or the
-- Hearthstone takes you that is ready. A zone you chose is open, and so is all of it when nothing else is left to do anywhere
-- (walls, in compute): then the tracker warns (R.advice). With the level filter off (Options) nothing is held at all.
local DEEP = 1000 -- yards from the nearest way in, and from you
local walls, outdoors = true, nil -- outdoors: the zone you were last in on your own feet
local depths, depthsFor = {}, nil -- does a step lie deep inside its zone, by the ways that are open at your level
function N.wall(st)
  local R, w = ns.Roads, memory and memory.wall
  if not (walls and memory and memory.loc and R) or ns.db.settings.levelFilter == false then return nil end
  local zone = st.zone or st.arc and st.arc.zone
  if not zone or w and w.open[zone] then return nil end
  if not w then
    local loc, id, H = memory.loc, memory.id, ns.Hearth
    local here = R.has(loc.zone) and loc.zone or R.has(loc.realZone) and loc.realZone
    if here and not loc.instance and not (UnitOnTaxi and UnitOnTaxi("player")) then outdoors = here end
    w = { level = id.level, from = { outdoors }, zones = {}, open = {}, want = N.zoneWanted() }
    if outdoors then
      if id.class == "DRUID" then w.from[2] = "Moonglade" end
      for _, e in ipairs(H and H.casts() or {}) do if e.wait <= 0 then w.from[#w.from + 1] = e.to.zone end end
    end
    memory.wall = w
    local now = table.concat({ id.level, id.faction or "", id.race or "", id.class or "", ns.Travel.version or 0, table.concat(w.from, "|") }, "|")
    if depthsFor ~= now then depths, depthsFor = {}, now end
  end
  if not w.from[1] or zone == w.want then return nil end
  local e = w.zones[zone]
  if e == nil then
    local at, by = R.opens(w.from, zone)
    e = { at = at, by = by, high = R.tooHigh(zone, w.level) }
    w.zones[zone] = e
    w.open[zone] = at <= w.level and not e.high or nil
  end
  local at, by = e.at, e.by
  if at <= w.level and e.high and st.x then
    local place, loc = ns.Travel.place, memory.loc
    local deep = depths[st]
    if deep == nil then
      deep = R.deep(w.from, place({ zone = zone, x = st.x, y = st.y }), w.level, DEEP)
      depths[st] = deep
    end
    if deep and not (loc.zone == zone and loc.x
      and (R.yards(place({ zone = zone, x = loc.x, y = loc.y }), place({ zone = zone, x = st.x, y = st.y })) or 0) <= DEEP) then
      at, by = R.lowest(zone), zone
    end
  end
  if at <= w.level then return nil end
  memory.walled = true
  return at, by
end
local logSeen = false -- the game has told of the quest log (at login it is empty for a moment)
N.hand = 0 -- how many things you have done with the guide by hand (a skip, an undo, a choice in the menu)
local byHand = 0 -- (as many as the answer in force knows of)
-- a step by its key (the few that are asked for are kept)
local keyed = {}
local function byKey(k)
  if k and keyed[k] == nil then
    keyed[k] = false
    for _, r in ipairs(routes) do if k:sub(1, #r.id + 1) == r.id .. "|" then for _, arc in ipairs(r.arcs) do if k:sub(1, #arc.key) == arc.key then
      for _, st in ipairs(arc.steps) do if st.key == k then keyed[k] = st end end
    end end end end
  end
  return k and keyed[k] or nil
end
-- can it be done as things stand?
local function possible(st)
  if not st or st.done or ns.char.ui.skipped and ns.char.ui.skipped[st.key] then return false end
  if st.a == "go" or not st.qk then return true end
  local s = stepState(st)
  if s ~= "none" and indoors(st, ns.identity()) then return false end
  -- (a quest you skipped a later step of, and that is out of your log again, isn't offered a second time)
  if st.a == "accept" then return s == "none" and not (givenUp()[st.qk] and N.cut(st.qk, "none", ns.identity(), st.arc)) end
  return (st.a == "do" and s == "active") or (st.a == "turnin" and s == "ready")
end
-- is it the next part of the quest (chain) the story was at? (q: that quest)
local function follows(st, q)
  if not q or not st.qk then return false end
  if st.qk == q then return true end
  if st.a ~= "accept" then return false end
  if st.afterk == q or st.arc.afterk == q then return true end
  for _, id in ipairs(type(st.id) == "table" and st.id or { st.id }) do
    for _, g in ipairs(links(id)) do for _, x in ipairs(g) do if canonOf(x) == q then return true end end end
  end
  return false
end
-- Did the target turn to something else than the next step? (to: another chapter, back, or past what can be done now)
function N.jumped(from, to, res)
  -- (a dungeon's quests have no order to leave: there it is a jump only while the last step could still be done)
  if res.focus and res.focus.route.dungeonRoute and not possible(from) then return false end
  if follows(to, from.qk) and to.arc ~= from.arc then return false end
  if to.arc ~= from.arc or to.si < from.si then return true end
  for _, a in ipairs(res.arcs or {}) do
    if a.arc == to.arc then
      for _, st in ipairs(a.open) do if st.si > from.si and st.si < to.si and possible(st) then return true end end
    end
  end
  return false
end
-- Is a step's quest done in a dungeon? (what leads to such a quest, or follows it, is not)
local function ofDungeon(st) return st.qk ~= nil and (next(runIn[st.qk] or {}) ~= nil or st.id and dungeonWith(st.id) and true) or false end
-- What the game's quest log writes behind a step's quest: "Dungeon", "Elite" (for a group), "Raid", or nil. "Also, the popup should tell the
-- player if the quest is an (Elite) or (Dungeon)" (the owner, 2026-12-28). The client says it of a quest you hold, and of another once it has
-- loaded that: the guide asks for it once (wanted), and puts its question again when the answer comes. Until then it is QuestLinks.lua's word (e).
local TAG = { [1] = "Elite", [62] = "Raid", [81] = "Dungeon", [88] = "Raid", [89] = "Raid" }
local wanted = {}
function N.kind(st)
  if not (st and st.qk and st.id) then return nil end
  if ofDungeon(st) then return "Dungeon" end
  local Q, state = C_QuestLog or {}, stateOf(st.qk)
  local sure, group = state == "active" or state == "ready", false
  for _, id in ipairs(type(st.id) == "table" and st.id or { st.id }) do
    local ok, tag = pcall(Q.GetQuestTagInfo or error, id)
    if ok then
      local kind = type(tag) == "table" and (TAG[ns.plain(tag.tagID) or 0] or ns.plain(tag.isElite) and "Elite")
      if kind then return kind end
      if type(tag) == "table" or wanted[id] == "here" then sure = true
      elseif not sure and not wanted[id] and Q.RequestLoadQuestByID then wanted[id] = "asked"; pcall(Q.RequestLoadQuestByID, id) end
    else sure = false end
    group = group or (" " .. ((ns.QuestLinks or {})[id] or "") .. " "):find(" e ", 1, true) ~= nil
  end
  return not sure and group and "Elite" or nil
end
-- Is it a thing, a board, a crate or a grave, where a step's quest is taken or handed in, and no person? (QuestLinks.lua's b and f)
function N.thing(st)
  local mark = st.a == "accept" and " b " or st.a == "turnin" and " f "
  for _, id in ipairs(mark and st.id and (type(st.id) == "table" and st.id or { st.id }) or {}) do
    if (" " .. ((ns.QuestLinks or {})[id] or "") .. " "):find(mark, 1, true) then return true end
  end
  return false
end
ns.on("QUEST_DATA_LOAD_RESULT", function(id)
  if wanted[id] == "asked" then wanted[id] = "here"; ns.fire("CE_PROGRESS"); if ns.Ask then ns.Ask.look() end end
end)
-- Not right after you have taken a quest that has nothing to do with a dungeon: no question that leads to a dungeon's (Runs.lua, R.begun)
local function tooSoon(st) return ofDungeon(st) and ns.Runs ~= nil and ns.Runs.begun("target") end
-- The zone a step lies in: its own or its chapter's. A quest without any place is in none (the crier who calls to the Plaguelands stands in your
-- capital, whichever that is).
local function zoneOf(st) return st.zone or (st.x or not st.qk) and st.arc.zone or nil end
-- a step no more than two minutes' walk from you, as the crow flies
local function beside(st, loc)
  local T, R, p = ns.Travel, ns.Roads, st and N.place(st)
  local a = T and R and loc.x and T.place({ zone = loc.zone, x = loc.x, y = loc.y })
  local b = a and p and p.x and T.place({ zone = p.zone, x = p.x, y = p.y })
  local yd = b and a.cx and b.cx and R.yards(a, b)
  return yd ~= nil and yd ~= false and yd <= 800
end
-- done in the zone you are in, or close by across its border (who and what gets a button: Actions.lua)
function N.isHere(st)
  local loc, p = ns.readLocation(), N.place(st)
  if not (loc and p and p.zone) then return true end
  return p.zone == loc.zone or p.zone == loc.realZone or beside(st, loc)
end
-- Dead or a ghost (a Hunter who only plays dead is neither)
local function down()
  if not (UnitIsDeadOrGhost and ns.plain(UnitIsDeadOrGhost("player"))) then return false end
  return not (UnitIsFeignDeath and ns.plain(UnitIsFeignDeath("player")))
end
N.down = down
-- "The guide changed targets while the player is dead. It needs to never do that" (the owner, 2026-12-29: a ghost stands at a graveyard, and other
-- work was nearer from there). So ui.fell keeps where you fell, as ns.readLocation says it, and what you were at: key = the step, at = its place,
-- under = you were down in a cave, inst = the dungeon you were in. It lasts until you are alive again, over a /reload as well.
local function whereFell(f)
  local Z, loc = ns.Zones, {}
  for k, v in pairs(f) do loc[k] = v end
  loc.zone, loc.realZone = Z.name(f.zone), f.realZone and Z.name(f.realZone) or nil
  return loc
end
local function answer(log)
  given = nil
  local id = ns.identity()
  N.refreshQuests(log)
  if log or #N.log > 0 then logSeen = true end
  local fell = down() and ns.char and ns.char.ui.fell
  local loc = fell and fell.zone and whereFell(fell) or ns.readLocation()
  memory = { state = {}, route = {}, id = id, loc = loc }
  local route = N.pickRoute(id, loc)
  lifted = {}
  local focus = ns.char and ns.char.ui.focus
  if focus then local run = ns.char.ui.run; lifted[focus] = run and run.yes and run.arc == focus and "asked" or true end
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
  -- Is it worth reading a route for what it still has in a zone? (Or for an item in your bags that starts a quest of its.)
  local function somethingIn(r, zone)
    if not r.zonesIn then
      r.zonesIn, r.dropsIn = {}, {}
      for _, arc in ipairs(r.arcs) do
        for _, st in ipairs(arc.steps) do
          r.zonesIn[st.zone or arc.zone or ""] = true
          if st.drop then r.dropsIn[#r.dropsIn + 1] = st.dropk end
        end
      end
    end
    if r.zonesIn[zone or ""] then return true end
    for _, k in ipairs(r.dropsIn) do if ns.Drops and ns.Drops.has(k) then return true end end
    return false
  end
  -- What the story pointed at last is kept with the character (ui.now, by the step's key): evaluateRoute stays with it.
  -- Only the story's own step is kept, so a chain you follow, a full log or a dungeon quest beside your way comes and goes
  -- without moving it. With none kept yet it is the zone you chose, or the one you stand in.
  local ui = ns.char and ns.char.ui
  local now = ui and ui.now
  if now and now.chosen ~= ui.route then now = nil end -- (another story route chosen in Options: at once, as ever)
  now = now or { zone = want or loc.realZone or loc.zone }
  local inside = want and (loc.zone == want or loc.realZone == want) and not (UnitOnTaxi and UnitOnTaxi("player")) -- (in the zone you chose)
  -- The guide asks before it leaves a storyline that still has something you could do (the owner, 2026-12-25: "There needs
  -- to be a confirmation window before the guide changes the active route"; Ask.lua has the window, N.answer the answer).
  -- Until then, and after a No (ui.now.stay), the storyline you are on goes on; ui.now.other is where the guide would go.
  -- ui.changes: your answer for always, "yes" or "no". It never asks about your own choices, about the next part of the
  -- same chain, or on the way back from a route that only filled a gap (ui.now.lent).
  local function keep(res)
    local st = res.step
    if ui and st and logSeen and not res.brief then
      local stay, ask, other
      -- (a question that has waited behind something quick, such as a quest taken along, isn't put right after that one: on with the old storyline)
      local now = now
      local before = now.ask and res.stays == 1 and st.arc.key == now.arc and tooSoon(st) and byKey(now.ask.old)
      if before then now = { key = before.key, q = before.qk, arc = before.arc.key, zone = zoneOf(before), route = before.arc.route.id } end
      if st.arc.key == now.arc then
        stay, other = now.stay, now.other
        if res.stays == 1 then ask = now.ask end
      elseif now.key and byHand == N.hand and not (now.lent and st.arc.route == route) and not follows(st, now.q) then
        local always, left = ui.changes, nil
        if always ~= "yes" or now.stay then
          for _, r in ipairs(routes) do
            if r.id == now.route and N.routeFits(r, id) then
              left = evaluateRoute(r, id, loc, nil, { key = now.key, arc = now.arc, zone = now.zone, only = true })
            end
          end
        end
        if left then
          local old = left.step
          if now.stay or always == "no" then stay, other = now.stay, st.key
          elseif not tooSoon(st) then ask = { to = st.key, old = old.key } end
          -- Until you answer, the storyline you are on goes on, unless that leads away from the zone you are in and the
          -- other has something right there: nobody is sent out of a zone unasked.
          local z = zoneOf(st)
          if not (ask and z and (z == now.zone or inside and z == want) and zoneOf(old) ~= z) then
            left.finishing, left.nextHold, left.holdBy, left.zoneIdle = left.route ~= route and route or nil, res.nextHold, res.holdBy, res.zoneIdle
            res, st = left, old
          end
        end
      end
      if ui.ahead and st.arc.key ~= now.arc then for _, s in ipairs(st.arc.steps) do if s.qk then ui.ahead[s.qk] = nil end end end -- (its turn has come)
      ui.now = { key = st.key, q = st.qk, arc = st.arc.key, zone = st.zone or st.arc.zone, route = st.arc.route.id,
        chosen = ui.route,
        lent = res.borrowedFrom and true or st.arc.key == now.arc and now.lent or nil, stay = stay, ask = ask, other = other }
      byHand = N.hand
    end
    local out = N.addSide(lend(res), id, loc)
    if out.focusFull == "new" then return answer(log) end -- (once more, now that the story is to make room)
    if ui and ui.now then
      local ask, o = ui.now.ask, byKey(ui.now.other)
      if ask then
        local to, old = byKey(ask.to), byKey(ask.old)
        if not (possible(to) and possible(old)) then ui.now.ask = nil
        elseif not (out.leavingWork or out.leavingOffer) then out.ask = { to = to, old = old, here = ui.now.key == ask.to } end -- (what is done right here comes first)
      end
      if o and possible(o) then out.other = o end
    end
    return out
  end
  local res = evaluateRoute(route, id, loc, want, now)
  -- the step itself, if need be in the route it came from
  if res.stays ~= 1 and now.route and now.route ~= route.id then
    for _, r in ipairs(others()) do
      if r.id == now.route then
        local alt = evaluateRoute(r, id, loc, want, now)
        if alt.stays == 1 then alt.finishing, alt.nextHold, alt.holdBy, res = route, res.nextHold, res.holdBy, alt end
      end
    end
  end
  -- In the zone you chose? (there) Or, while you are out of it, what that zone's chapters have where you are? (fine)
  local function there(x) return x.zoned and x.step and zoneOf(x.step) == want end
  local function fine(x) return x.zoned and (there(x) or not inside and (x.stays or 9) < 5) end
  local function chosen(x)
    if x.zoned then x.zone = want; if x.route ~= route then x.zoneFrom, x.finishing = route, nil end else x.zoneIdle = want end
    return keep(x)
  end
  -- (a step kept that leads out of the zone you chose gives way to what has opened in there since)
  if res.stays == 1 and not (want and res.zoned and not fine(res)) then
    if want then return chosen(res) end
    return keep(res)
  end
  if want then
    -- What you began there under the route you came from is brought to an end first, as without a choice (below).
    local all, best, stay, had = { route }, fine(res) and (res.stays or 6) or 9, nil, {}
    for _, r in ipairs(others()) do
      if somethingIn(r, want) then
        all[#all + 1] = r
        if best > 2 and (r.id == now.route or r.min < route.min) then
          local alt = evaluateRoute(r, id, loc, want, now)
          local n = fine(alt) and alt.stays
          had[r] = alt
          if n and n < best and n <= (r.min < route.min and id.level <= r.max + 5 and 4.5 or 3) then best, stay = n, alt end
        end
      end
    end
    if best < 9 then return chosen(stay or res) end
    -- A chapter of the zone can lead out of it: the pirates of the Riverglades go on in Booty Bay and Tanaris. All that your routes still have
    -- in the zone comes before that: their chapters, then (after what lies just over the border, where you are) the side chapters you haven't
    -- begun.
    for pass = 1, 2 do
      if pass == 2 and res.zoned and beside(res.step, loc) then break end
      for _, r in ipairs(all) do
        local alt = evaluateRoute(r, id, loc, want, { key = "", arc = now.arc, zone = want, sides = pass == 2 })
        if there(alt) then return chosen(alt) end
      end
    end
    -- nothing is left in there: the way out, the shortest first
    best = res.zoned and (res.stays or 6) or 9
    for i = 2, #all do
      local alt = had[all[i]] or evaluateRoute(all[i], id, loc, want, now)
      local n = alt.zoned and (alt.stays or 6)
      if n and n < best then best, stay = n, alt end
    end
    if best < 9 then return chosen(stay or res) end
    res = evaluateRoute(route, id, loc, nil, now)
    res.zoneIdle = want
  end
  if ui and ui.route then return keep(res) end
  -- A route you came from (up to five levels past its end), and one that filled a gap: what you began there, and what it
  -- still has in the zone, is brought to an end before the route in force takes over (res.finishing).
  local best, stay = res.step and (res.stays or 6) or 9, nil
  if best > 1 then
    for _, r in ipairs(others()) do
      local before = r.min < route.min
      if r.id == now.route or before and somethingIn(r, now.zone) then
        local alt = evaluateRoute(r, id, loc, nil, now)
        local n = alt.stays
        if n and n < best and n <= (before and id.level <= r.max + 5 and 4.5 or 3) then best, stay = n, alt end
      end
    end
    if stay then
      stay.finishing, stay.nextHold, stay.holdBy, stay.zoneIdle = route, res.nextHold, res.holdBy, res.zoneIdle
      return keep(stay)
    end
  end
  if res.step then return keep(res) end
  -- Gap filler: no green or yellow quests left here. Look through your other story routes before anything else,
  -- so a level gap is closed with quests (then dungeons), never by grinding mobs.
  local low, by = res.nextHold, res.holdBy
  for _, r in ipairs(others()) do
    local alt = evaluateRoute(r, id, loc)
    if alt.step then
      alt.borrowedFrom = route
      alt.nextHold, alt.holdBy = res.nextHold, res.holdBy
      alt.zoneIdle = res.zoneIdle
      return keep(alt)
    end
    if alt.nextHold and (not low or alt.nextHold < low) then low, by = alt.nextHold, alt.holdBy end
  end
  -- (nothing is left anywhere: the first level at which one of your routes goes on, also when this one is done)
  res.holdLevel, res.nextHold, res.holdBy = low, low, by
  return keep(res)
end
local function compute(log)
  N.computes = (N.computes or 0) + 1 -- counted, so the tests can hold the line on how often this runs
  walls = true
  local ui = ns.char and ns.char.ui or {}
  local focus, run, ride = ui.focus, ui.run, ui.ride
  local res = answer(log)
  if res and not res.step and memory.walled then -- nothing else to do anywhere: through such a zone, then
    walls = false
    ui.focus, ui.run, ui.ride = focus, run, ride -- (what you follow was only over because of them)
    res = answer(log)
    walls = true
  end
  return res
end
-- The answer is kept. N.current() works it out again now; N.latest() hands back the last answer and works it
-- out again only after something changed (CE_NAV, N.invalidate). The windows use N.latest().
-- While you are dead it stays as it is, whatever changes, and only what you do with the guide yourself (byYou) counts at once.
local last, dirty, handed, byYou = nil, true, nil, false
local function saved(p) -- a place as it is kept with that: its zone by the number, and no tables
  if not p then return nil end
  local out = {}
  for k, v in pairs(p) do if type(v) ~= "table" then out[k] = v end end
  out.zone, out.cont, out.cx, out.cy = p.zone and ns.Zones.key(p.zone), nil, nil, nil
  return out
end
local function work(log)
  local res, ui = compute(log), ns.char and ns.char.ui
  local fell = ui and res and down() and ui.fell
  if fell then
    if byYou then
      fell.key, fell.at = res.step and res.step.key or nil, nil
      fell.at = saved(N.place(res.step))
    else -- (after a /reload as a ghost: the step you had as you fell)
      local st = byKey(fell.key)
      if st and res.step ~= st then
        res.step, res.upcoming, res.ask, res.flight, res.behind, res.training, res.beside, res.shopping, res.homing = st, { res.step }, nil, nil, nil, nil, nil, nil, nil
        res.leaving, res.leavingBeside, res.leavingOffer, res.leavingWork, res.leavingOn, res.leavingFar = nil, nil, nil, nil, nil, nil
        res.besideStep, res.own = nil, nil
      end
    end
    res.fallen = true
  end
  memory, dirty, byYou = nil, false, false
  return res
end
local function kept()
  if byYou or not last or not down() then return false end
  local fell = ns.char and ns.char.ui.fell
  return last.fallen or not (fell and fell.key) or last.step and last.step.key == fell.key or false
end
function N.current()
  handed = nil
  if not kept() then last = work(nil) end
  return last
end
function N.latest()
  if dirty and not kept() then
    local log = handed
    handed = nil
    last = work(log)
  end
  return last
end
function N.invalidate() memory, dirty = nil, true end
-- the answer the windows show now, without working anything out (for what only follows the bags: a changed route refreshes it anyway)
function N.held() return last end
-- the player's own doing (the menu, a click): it is answered at once, dead or alive
local function mine() byYou = true; ns.fire("CE_NAV") end
N.mine = mine
local notNow = {} -- the quests whose work you put off, though it is near or on your way (atWork, below), until the next login
local declined, onward -- the zone you are in, where you said No to what else there is to do (leaving, below); onward: to anything more
-- The answer to the guide's question: "yes", "no", or none (nil: it stays, and asks again at the next login). always: from
-- now on without asking. Going there later is N.answer("yes") too (the tracker's menu).
function N.answer(how, always)
  local ui = ns.char and ns.char.ui
  local now = ui and ui.now
  if always then ui.changes = how end
  if last and last.ask and last.ask.along and ui and ui.along then -- (more to do where you handed something in: leaving, below)
    if how == "no" then declined = ui.along.zone else ui.along.yes = true end
    mine()
    return
  end
  local ask = now and now.ask
  if not (ask or (now and now.other)) then return end
  local to, old = ask and ask.to or now.other, ask and ask.old
  local function go(k)
    local st = byKey(k)
    if st then ui.now = { key = st.key, q = st.qk, arc = st.arc.key, zone = st.zone or st.arc.zone, route = st.arc.route.id, chosen = ui.route } end
  end
  if how == "yes" then go(to)
  elseif how == "no" then go(old or now.key); ui.now.stay, ui.now.other = true, to
  elseif now.key == to then now.ask = nil -- (no answer, and the other is right where you are: on with it)
  else now.stay, now.other, now.ask = "login", to, nil; end
  mine()
end
-- (the tracker's menu) What else there is to do where you are waits: on with the story, or with the step that was next.
function N.leave()
  if last and (last.leavingWork or last.leavingOffer) then notNow[last.step.qk], N.hand = true, N.hand + 1; mine(); return end
  local c = ns.char and ns.char.ui.along
  if c then declined, onward, ns.char.ui.along, N.hand = c.zone, true, nil, N.hand + 1; mine() end
end
ns.on("PLAYER_LOGIN", function() -- no answer the last time: once more
  local now = ns.char and ns.char.ui.now
  if now and now.stay == "login" then now.ask, now.stay, now.other = { to = now.other, old = now.key }, nil, nil end
end)
ns.on("CE_NAV", function() dirty = true end) -- first in line: Nav loads before the windows

-- a route with arcs for this character: a story route, or a side route (class quests, dungeons) of either side or both
-- (far: also another race's starting zone. Its story isn't yours, its quests are open to the whole side.)
local function routeOpen(r, id, far)
  if far or r.sideRoute or r.dungeonRoute or r.keyRoute then return r.faction == id.faction or r.faction == "Both" end
  return N.routeFits(r, id)
end
-- The highest level of a quest that waits for this one, or that waits for one which waits for it: in any route you can take. (Until 2.28.1 only
-- in the quest's own route: The Defias Brotherhood went grey at 25 and the Deadmines' quest behind it with it.)
local opensAt, opensFor = {}, nil
function N.opensHere(k)
  if not waitOn[k] then return nil end
  local id, f = ns.identity(), opensFor
  if not f or f[1] ~= id.class or f[2] ~= id.race or f[3] ~= id.faction or f[4] ~= #routes or f[5] ~= id.hard then
    opensAt, opensFor = {}, { id.class, id.race, id.faction, #routes, id.hard }
  end
  local v = opensAt[k]
  if v ~= nil then return v or nil end
  opensAt[k] = false -- (a ring ends here)
  local top = 0
  local function of(st) -- the step's own level, or what its quest opens in turn
    if not stepFits(st, id) then return 0 end
    return math.max(st.lvl or 0, st.qk and st.qk ~= k and N.opensHere(st.qk) or 0)
  end
  for _, x in ipairs(waitOn[k]) do
    local arc = x.steps and x or x.arc
    if routeOpen(arc.route, id) and N.arcFits(arc, id) then
      if x.steps then -- a whole chapter waits
        local most = 0
        for _, st in ipairs(x.steps) do most = math.max(most, of(st)) end
        top = math.max(top, most > 0 and most or x.hi or 0)
      else top = math.max(top, of(x)) end
    end
  end
  opensAt[k] = top > 0 and top or false
  return top > 0 and top or nil
end
takes = function(q, id, any) -- (any: a story extra counts, whether you want those or not)
  local for_, extras = takenFor, not (ns.db and ns.db.settings.storyExtras == false)
  if not for_ or for_.id ~= id or for_[5] ~= extras or for_[6] ~= #routes then -- (the same table: nobody has changed)
    if not for_ or for_[1] ~= id.class or for_[2] ~= id.race or for_[3] ~= id.faction or for_[4] ~= id.raceName or for_[5] ~= extras or for_[6] ~= #routes or for_[7] ~= id.hard then
      taken, for_ = {}, { id.class, id.race, id.faction, id.raceName, extras, #routes, id.hard }
      takenFor = for_
    end
    for_.id = id
  end
  local yes = taken[q]
  if yes == nil then
    yes = false -- ("extra": only as a story extra, and those are off)
    local k = canonOf(q)
    for _, arc in ipairs(questIn[k] or {}) do
      if yes ~= true and routeOpen(arc.route, id) and N.arcFits(arc, id) then
        for _, st in ipairs(arc.steps) do
          if st.a == "accept" and st.qk == k and not st.word and stepFits(st, id) then yes = applies(st, id) or yes or "extra"; if yes == true then break end end
        end
      end
    end
    taken[q] = yes
  end
  if yes == "extra" then return any == true end
  return yes
end
-- Does the guide want this quest taken, now or later? (Automation.lua, auto accept. Until 2.28.1 it took whatever a route names.) A chapter of
-- yours has to take it, and it isn't one you skipped, ticked off or let go, nor one you skipped a later step of, nor one that has gone grey and
-- opens nothing worth doing (the guide's own rule, N.leftGrey; the chain you follow has none). Of orange and red ones only a dungeon's ("green and
-- yellow, plus dungeon quests": the owner, 2026-12-31): the others it wants once they are yellow. What is in your log already is taken. Skipped for one dungeon a quest may still be wanted for another, or for the story; skipped in the story it isn't.
-- By a title alone every quest of that title counts: skipped one of them, none of them is taken.
function N.wanted(quest, title)
  if not (ns.char and N.inGuide(quest, title)) then return false end
  local t, keys = title and norm(title), {}
  if quest then keys[1] = known[quest] and canonOf(quest) or t
  else
    if titleOf[t] then keys[1] = t end
    for _, k in ipairs(byTitle[t]) do keys[#keys + 1] = k end
  end
  local id, skipped, extras, yes = ns.identity(), ns.char.ui.skipped or {}, not (ns.db and ns.db.settings.storyExtras == false), false
  for _, k in ipairs(keys) do
    local s = stateOf(k)
    if s == "active" or s == "ready" then return true end
    for _, b in ipairs(s == "none" and questIn[k] or {}) do
      local follows = lifted[b.key]
      if (routeOpen(b.route, id) or follows) and N.arcFits(b, id) then
        for _, st in ipairs(b.steps) do
          if st.a == "accept" and st.qk == k and stepFits(st, id) and (extras or not st.opt or follows) then
            local let = skipped[st.key] or ns.char.manualDone[st.key] or N.cut(k, "none", id, b)
            if let and not (b.route.dungeonRoute and quest) then return false end
            local past = let or st.word and stateOf(canonOf(st.word)) ~= "none" -- (it only sends you to one you have)
            if not past and (st.learns and knows(st.learns) or b.learns and knows(b.learns)) then routeStates(b.route, id); past = st.done end -- (you know what it teaches)
            if not past and (follows == true or not N.leftGrey(st, id.level)) and N.inColour(st, id.level) then yes = true end
          end
        end
      end
    end
  end
  return yes
end
-- ---------- what a locked quest needs ----------
-- The step of a quest that is next (its pickup, its work, its hand-in), from the chapter that has it for you: the dungeon's
-- own (arc), your story's, another dungeon's, another race's; nil if there is none, or you skipped it (then also true).
-- (A key's chapter is in no list, questIn: as arc it counts all the same.)
function N.runIn(k) return runIn[k] or {} end
function N.chaptersOf(k) return questIn[k] or {} end
local ACTS = { none = { "accept" }, active = { "do", "turnin" }, ready = { "turnin" } }
local function stepOf(k, state, id, arc)
  for pass = 1, 4 do
    for _, b in ipairs(pass == 1 and { arc } or questIn[k] or {}) do
      local at = b == arc and 1 or b.route.dungeonRoute and 3 or routeOpen(b.route, id) and 2 or 4
      if at == pass and routeOpen(b.route, id, true) and N.arcFits(b, id) then
        for _, act in ipairs(ACTS[state]) do
          for _, st in ipairs(b.steps) do
            if st.a == act and st.qk == k and applies(st, id) then
              if (ns.char.ui.skipped or {})[st.key] then return nil, true end
              return st
            end
          end
        end
      end
    end
  end
end
-- Did you skip what comes later in it (state: how far it is)? Then going on with it, or taking it once more, leads nowhere.
-- (givenUp: the quests with such a mark, for one reading of the route.)
local LATER = { none = { "active", "ready" }, active = { "ready" }, ready = {} }
function N.cut(k, state, id, arc)
  if not next(ns.char.ui.skipped or {}) then return false end
  for _, s in ipairs(LATER[state]) do if select(2, stepOf(k, s, id, arc)) then return true end end
  return false
end
givenUp = function()
  if not given then
    given = {}
    for key in pairs(ns.char and ns.char.ui.skipped or {}) do
      local act, q = key:match("|(%a+)|q(%d+)")
      if q and act ~= "accept" then given[canonOf(tonumber(q))] = true end
    end
  end
  return given
end
-- Could you take it, once the quests before it are done? (What starts inside another dungeon is a part of the way through that.)
local function forYou(st, id, arc)
  if not st or id.level < math.max(st.min or 0, st.least or least(st)) or (st.drop and not (ns.Drops and ns.Drops.has(st.dropk))) then return false end
  if not st.drop and (N.wall(st) or 0) > id.level then return false end
  return not st.inside or st.arc ~= arc and id.level >= (st.arc.lo or 1) - 2
end
-- What can be done now to have a quest behind you: its own next step, or those of the quests the game wants done before it.
-- {} if it is done, nil if it can't go on: a quest of the chain wants a higher level, starts from a drop or inside a dungeon,
-- was skipped, is in none of your chapters, or is done in the dungeon itself (arc), so that only a run opens what follows.
-- Its colour doesn't count, and it may lead through another dungeon in your range (alone: not even that, as only a run of that one opens
-- it; another wing of the same dungeon is no other). met: what this look has been at.
local toTake
local function toFinish(k, id, arc, met, alone)
  if met[k] ~= nil then return met[k] or nil end
  met[k] = false -- (a chain that runs in a circle goes nowhere)
  local s, way = stateOf(k), nil
  if s == "done" then met[k] = {}; return met[k] end
  local open = true
  for b, how in pairs(runIn[k] or {}) do
    if (s ~= "ready" or how == "hand") and (b == arc or N.arcFits(b, id) and (alone and b.dungeon ~= arc.dungeon or id.level < (b.lo or 1) - 2)) then open = false end
  end
  local st = open and not N.cut(k, s, id, arc) and stepOf(k, s, id, arc)
  if st and s ~= "none" then way = (N.wall(st) or 0) <= id.level and { st } or nil
  elseif st and forYou(st, id, arc) then way = toTake(st, id, arc, met, alone) end
  met[k] = way or false
  return way
end
-- The same for being offered a quest (st: its accept step): { st } once the game does.
toTake = function(st, id, arc, met, alone)
  if met[st] ~= nil then return met[st] or nil end
  met[st] = false
  local out, has = {}, {}
  -- one of these quests has to be behind you (held: in your log is enough)
  local function want(list, held)
    for _, q in ipairs(list) do
      local s = stateOf(canonOf(q))
      if s == "done" or (held and s ~= "none") then return true end
    end
    for _, q in ipairs(list) do
      local way
      if held then
        local t = stepOf(canonOf(q), "none", id, arc)
        way = forYou(t, id, arc) and toTake(t, id, arc, met, alone)
      else way = toFinish(canonOf(q), id, arc, met, alone) end
      if way then
        for _, x in ipairs(way) do if not has[x] then has[x] = true; out[#out + 1] = x end end
        return true
      end
    end
    return false
  end
  local b, story = st.arc, not st.arc.route.dungeonRoute
  if st.afterk and not want({ st.afterk }) then return nil end
  if story and b.afterk and stateOf(b.afterk) ~= "done" then -- (the chapter's first quest waits for it)
    local first
    for _, x in ipairs(b.steps) do if x.a == "accept" and applies(x, id) then first = x; break end end
    if first == st and not want({ b.afterk }) then return nil end
  end
  -- ForeverDB's links: the sure ones (h, a) for every quest. The others only in a story chapter, for a quest the file takes
  -- before this one: its order says what the marks leave out. A hint (t) that leads nowhere is let go, and so is a mere lead-in
  -- (its hand-in says so: st.leadIn).
  local qid = type(st.id) == "table" and not onOffer(st, id) and st.id[1] or type(st.id) == "number" and st.id or nil
  for _, g in ipairs(qid and links(qid) or {}) do
    local sure = g.kind == "h" or g.kind == "a"
    if g.kind == "o" then for _, q in ipairs(g) do if takes(q, id, true) then sure = true; break end end end -- (as in lacksOf)
    local counts = sure
    for _, q in ipairs(g) do
      if canonOf(q) == st.afterk then counts = false; break end
      local x = story and not sure and not leadIns[canonOf(q)] and takes(q, id) and stepOf(canonOf(q), "none", id, b)
      if x and x.arc.route.min and (x.arc.route == b.route and x.index < st.index or x.arc.route.min < b.route.min) then counts = true end
    end
    if counts and not want(g, g.kind == "a") and g.kind ~= "t" then return nil end
  end
  if #out == 0 then out[1] = st end
  met[st] = out
  return out
end
N.toTake = toTake
-- how an arc stands now (its entry in the evaluation of its route), or nil if it isn't for this character
local function standing(arc, id, loc, far)
  if not arc or not routeOpen(arc.route, id, far) or not N.arcFits(arc, id) then return nil end
  for _, a in ipairs(evaluateRoute(arc.route, id, loc).arcs) do if a.arc == arc then return a end end
end
-- A quest of a chapter you follow that the game doesn't offer at your level yet (st.shy): the quest it wants first besides, and its title (nil: only
-- the level is missing). That one may be on offer already, or come later still.
local function before(st, id)
  if st.afterk and not afterDone(st) then return st.afterk, st.after end
  if st.arc.route.dungeonRoute then return nil end
  local k, title = wantsFirst(st, id)
  if k and k ~= st.qk then return k, title end
end
-- ... or the quest that any other waiting step of such a chapter waits for
local function awaits(st, id)
  -- (one of your level in a chain you follow is held against the links only where the chain leads there: openUpTo)
  if st.shy and st.gate == "later" or st.gate == "ok" and st.a == "accept" and st.qk and not st.done then return before(st, id) end
  if st.gate ~= "wait" or st.done then return nil end
  if st.takeIn then return st.qk, st.q end -- (its quest is taken in another chapter)
  if st.afterk and not afterDone(st) then return st.afterk, st.after end
  if st.withk then return st.withk, st.with end
end
-- The open steps of an arc up to the last one of one of its quests (k, nil: all of it). With none, the quest that
-- has to be done first, and its title: the one the arc waits for, or the one its first waiting step does (and that
-- step, where it waits for something no place has: st.nowhere).
local workOf, workToo -- (below)
local function openUpTo(a, k)
  -- (a dungeon's quests stand side by side: only the one asked for counts, or what it waits for itself)
  if k and a.arc.route.dungeonRoute then
    local open, isOpen, need, title = {}, {}, nil, nil
    for _, st in ipairs(a.open) do isOpen[st] = true end
    for _, st in ipairs(a.arc.steps) do
      if st.qk == k then
        if isOpen[st] then open[#open + 1] = st
        elseif not need and st.gate == "wait" and not st.done and st.afterk and not afterDone(st) then need, title = st.afterk, st.after end
      end
    end
    return open, need, title
  end
  local upto = #a.arc.steps
  if k then for si, st in ipairs(a.arc.steps) do if st.qk == k or st.ofk == k or st.partk == k then upto = si end end end
  if a.waits then return {}, a.arc.afterk, a.arc.after end
  -- (a quest the game doesn't offer before another one is done waits for that, and the chapter goes on with the rest of its steps: "Apple of my
  -- Eye doesnt unlock until after finishing Saving Sunnyglade", the owner, 2026-12-29)
  local open, shut, had, first, name = {}, {}, {}, nil, nil
  for _, st in ipairs(a.open) do
    if st.si <= upto then
      if st.a == "accept" and st.qk and stateOf(st.qk) == "none" and not a.arc.route.dungeonRoute then
        local need, title = wantsFirst(st, ns.identity(), shut)
        if need and need ~= st.qk then shut[st.qk] = true; if not first then first, name = need, title end end
      end
      if st.qk and shut[st.qk] then -- (not on offer)
      elseif st.a == "turnin" and not had[st.qk] and not st.arc.route.dungeonRoute and stateOf(st.qk) == "active" and workToo(st.qk) then
        -- (its work stands in another chapter: that is the step, and without one it can't be handed in yet)
        local w = workOf(st.qk, ns.identity())
        if w then open[#open + 1] = w end
      else open[#open + 1] = st; if st.a == "do" and st.qk then had[st.qk] = true end end
    end
  end
  if #open > 0 then return open end
  if first then return open, first, name end
  -- (what you hold and no place has comes first: a quest further back in its chain would only name the one before it. The tracker says what it
  -- wants, and the story goes on meanwhile)
  for _, st in ipairs(a.arc.steps) do
    if st.nowhere and st.si <= upto and st.gate == "wait" and not st.done and stateOf(st.qk) == "active" then return open, st.qk, st.q, st end
  end
  for _, st in ipairs(a.arc.steps) do
    if st.si <= upto and st.gate == "wait" then
      local q, title = awaits(st)
      if q then return open, q, title end
    end
  end
  return open
end
-- The chain you chose to follow (the tracker's menu, char.ui.focus): any chain or chapter of any of your routes.
-- It takes the main line at once, below your level or above it (evaluateRoute lifts the level rule); the story's
-- own step waits in res.story. When the game wants another quest done first, the line leads there, through as
-- many chapters as that takes: res.focusFirst names that quest. Only when no chapter of yours has it does the
-- chain wait (res.focusWaiting, res.focusAfter), or while the game doesn't offer the next quest at your level (res.focusFrom: its step).
local follow
-- It is over: the story has the line again. A dungeon you did on the way to a key (ui.run.back) hands it back to the key's own
-- quests instead, but not where the next of them is in that dungeon still and nothing there is new: the guide asks again at
-- the next login.
local function over(res, id, loc, arc, new)
  local ui = ns.char.ui
  local back, ride = ui.run and ui.run.back, ui.ride
  ui.focus, ui.run, ui.ride = nil, nil, nil
  lift(arc, nil)
  -- (it came in between, by your Yes to a question: on with what you were following, N.focusArc)
  local was = ride and ride.arc == arc.key and arcByKey[ride.was]
  if was then
    ui.focus, ui.run, ui.ride = was.key, ride.run, ride.ride
    lift(was, ride.run and ride.run.yes and ride.run.arc == was.key and "asked" or true)
    return follow(res, id, loc)
  end
  local key = back and arcByKey[back.key]
  if not key then return res end
  lift(key, back.yes and "asked" or true)
  local a = standing(key, id, loc)
  local st = a and openUpTo(a)[1]
  if not st or (st.cave == arc and not new) then lift(key, nil); return res end
  ui.focus, ui.run = key.key, back.yes and { arc = key.key, yes = true } or nil
  return follow(res, id, loc)
end
follow = function(res, id, loc)
  local ui = ns.char and ns.char.ui
  local arc = ui and ui.focus and arcByKey[ui.focus]
  if ui and ui.focus and not arc then -- (what you followed is in no route any more: another version of the guide had it under another name)
    local was = ui.ride and arcByKey[ui.ride.was]
    ns.print("the chapter you followed isn't in the guide any more. " .. (was and "On with " .. was.title or "The story goes on") .. ".")
    ui.focus, ui.run, ui.ride = was and was.key or nil, was and ui.ride.run or nil, was and ui.ride.ride or nil
    if was then lift(was, ui.run and ui.run.yes and ui.run.arc == was.key and "asked" or true); return follow(res, id, loc) end
  end
  local a = arc and standing(arc, id, loc)
  if not a then return res end
  if a.done >= a.total and not (ui.run and ui.run.ran and lifted[arc.key] == "asked" and ns.Runs and #ns.Runs.others(a, id) > 0) then
    return over(res, id, loc, arc, arc.route.dungeonRoute and ns.Runs and ns.Runs.over(a, id)) -- (what has nothing left asks nothing today: R.over)
  end
  res.focusDone, res.focusTotal = a.done, a.total
  local open, need, needTitle, wants = openUpTo(a) -- (wants: the work that waits for something made or bought)
  -- a key's quests by your Yes (Keys.lua): one after the other, each when it fits your level. Until then the story has the line.
  if arc.route.keyRoute and lifted[arc.key] == "asked" then
    local st = not a.held and open[1]
    if not st or st.cave and id.level < (st.cave.lo or 1) - 2 then return over(res, id, loc, arc) end
  end
  local been, many = {}, nil
  -- What the game doesn't offer at your level (st.shy): the first of them that only wants the level (from). With nothing else to do in a chapter (up to
  -- its last step of the quest k, nil: all of it), the way there and a note wait with them, and what any other step of it waits for is tried one
  -- after the other: the list of that, or nil
  local from
  local function sooner(st) if not from or st.least < from.least then from = st end end
  local function early(b, steps, k, first, title)
    if b.arc.route.dungeonRoute or b.waits then return nil end -- (what the whole chapter waits for comes before its own quests' levels)
    for _, st in ipairs(steps) do if st.qk then return nil end end
    local upto, shy, list = #b.arc.steps, false, { first and { first, title } or nil }
    if k then for si, st in ipairs(b.arc.steps) do if st.qk == k then upto = si end end end
    for si = 1, upto do shy = shy or b.arc.steps[si].shy and b.arc.steps[si].gate == "later" end
    if not shy then return nil end
    for si = 1, upto do
      local st = b.arc.steps[si]
      local n, name = awaits(st, id)
      if n and n ~= k and not (list[#list] and list[#list][1] == n) then list[#list + 1] = { n, name }
      elseif st.shy and st.gate == "later" and not n then sooner(st) end
    end
    return list
  end
  many = early(a, open, nil, need, needTitle)
  if many then open = {} end
  -- a dungeon's chapter: the nearest thing first, and what a quest of it waits for before the run itself
  if arc.route.dungeonRoute and ns.Runs then
    local asked, waited = lifted[arc.key] == "asked", ui.run and ui.run.waits
    local leads
    open, leads = ns.Runs.order(a, id, loc, asked, res.step and res.step.a == "accept")
    if ui.run and ui.run.waits then -- a full log: the story goes on and makes room for its quests
      res.focusWaiting, res.focusFull = arc, waited and "still" or "new"
      return res
    end
    if asked then need = nil end
    local st = open[1]
    if asked and st then
      res.focusLeads = leads[st]
      if st.arc ~= arc then st.early = N.levelGate(st, id.level) == "later" and (st.holdAt or (st.qlevel or id.level) - 2) or nil end
    elseif not asked and not (st and ui.run and ui.run.again) and (not st or ((st.a == "do" or st.inside) and not st.lead and not st.out and not ns.Runs.inside(arc) and N.logRoom() > 0)) then
      -- (while there is room: what its other quests want first. One that starts in there itself comes with the run, as Krol'dok Moulding does,
      -- which Key Ingredients waits for: the owner was led in there on 29 December with most of its quests still to be had outside)
      local on, to = ns.Runs.chain(a, id, loc, st ~= nil)
      if on[1] then
        local x = on[1]
        res.focusLeads, need = to[x], nil
        if x.arc ~= arc then x.early = N.levelGate(x, id.level) == "later" and (x.holdAt or (x.qlevel or id.level) - 2) or nil end
        for _, s in ipairs(open) do on[#on + 1] = s end
        open, st = on, x
      else -- (none you could have at your level: the way to the first of them all the same)
        many = {}
        for _, w in ipairs(a.arc.steps) do
          local late = w.shy and w.gate == "later" and not st -- (nothing else to do for it: what a quest wants first that itself comes later)
          if w.a == "accept" and (w.gate == "wait" or late) and w.afterk and not afterDone(w) and not w.done and N.applies(w, id) and not (ns.char.ui.skipped or {})[w.key]
            and not ns.Runs.startsIn(arc, w.afterk) and not (st and ns.Runs.beyond(w, id, arc)) then
            many[#many + 1] = { w.afterk, w.after }
            if late then sooner(w) end
          end
        end
        if many[1] then need, needTitle = many[1][1], many[1][2] elseif st then need, needTitle = nil, nil end
      end
    end
    if not st and not need then return over(res, id, loc, arc, ns.Runs.over(a, id)) end -- nothing left to do for it
    local key = ui.run and ui.run.back and arcByKey[ui.run.back.key]
    res.focusFor = key and key.title or nil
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
          lift(b, true)
          local bs = standing(b, id, loc, true)
          if bs then
            local shy
            for _, st in ipairs(b.steps) do if st.qk == k and st.shy and st.gate == "later" then shy = st; break end end
            local steps, needs, needsTitle, thing
            -- (not at your level yet: nothing leads there, nor to what stands before it in that chapter, only to what it wants first)
            if shy then
              steps, needs, needsTitle = {}, before(shy, id)
              if not needs then sooner(shy) end
            else steps, needs, needsTitle, thing = openUpTo(bs, k) end
            -- (only the way to a chapter is open, and the quest isn't taken there but handed in: it begins elsewhere)
            local way, here = not steps[1] or steps[1].qk == nil, stateOf(k) ~= "none"
            for _, st in ipairs(steps) do way = way and not st.qk end
            for _, st in ipairs(b.steps) do here = here or st.a == "accept" and st.qk == k end
            if way and (b == arc or not here) then steps = {} end
            local list = not shy and early(bs, steps, k, needs, needsTitle)
            if #steps > 0 and not list then return bs, steps, title end
            wants = wants or thing
            for _, n in ipairs(depth < 14 and (list or { needs and { needs, needsTitle } or nil }) or {}) do
              local on2, steps2, title2 = lead(n[1], n[2], depth + 1)
              if on2 then return on2, steps2, title2 end
            end
            -- (the first waiting quest of that chapter led nowhere yet: what this one itself waits for may)
            if from and not shy and depth < 14 then
              for _, st in ipairs(b.steps) do
                if st.qk == k and st.a == "accept" then
                  local own, ownTitle = awaits(st, id)
                  if own and own ~= needs then
                    local on2, steps2, title2 = lead(own, ownTitle, depth + 1)
                    if on2 then return on2, steps2, title2 end
                  end
                  break
                end
              end
            end
          end
          lift(b, was)
        end
      end
    end
  end
  if #open == 0 or (arc.route.dungeonRoute and need) then
    local on2, steps2, title2
    for _, n in ipairs(many and many[1] and many or { { need, needTitle } }) do
      if n[1] then on2, steps2, title2 = lead(n[1], n[2], 1) end
      if on2 and on2.arc == arc and steps2[1].inside then on2 = nil end -- (in there as well, one quest further back)
      if on2 then break end
    end
    if not on2 and #open > 0 then on2, steps2 = a, open -- nothing leads there: the run as it is
    elseif not on2 then
      if from and arc.route.dungeonRoute then return over(res, id, loc, arc, ns.Runs.over(a, id, from.least)) end
      needTitle = needTitle or many and many[1] and many[1][2]
      res.focusWaiting, res.focusAfter, res.focusWants, res.focusFrom = arc, wants and wants.q or needTitle, wants, not wants and from or nil
      res.focusDungeon = not wants and need and dungeonWith(group[need] or (type(need) == "number" and need) or nil, needTitle) or nil
      return res
    end
    open, res.focusFirst = steps2, title2
  end
  res.story, res.storyUpcoming = res.step, res.upcoming
  if res.story and res.story.arc == open[1].arc then res.story = nil end -- the story is there already
  if res.side and res.side.arc == open[1].arc then res.side = nil end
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
    return ns.Roads.seconds(place({ zone = loc.zone, x = loc.x, y = loc.y }), place({ zone = p.zone, x = p.x, y = p.y }), true)
  end)
  return ok and secs or nil, p
end
-- The finished quests in your log that no line leads you to hand in, the nearest first: their chapter belongs to a
-- route you have left, or is a side chapter with nothing else to do. all: every finished quest. Each is { st = the hand-in,
-- secs, here = in the zone you are in, near = there or within six minutes, p = its place, own = a line of the tracker or a chapter
-- still to come leads there, turn = the story does }. Which there are is found out once an answer (res.finished). skips: only those whose
-- hand-in you skipped (res.finishedSkipped), but for one you skipped once more after that (N.skip).
local function finished(res, id, loc, all, skips)
  if not res.finished then
    res.finished, res.finishedSkipped = {}, {}
    local skipped, at = ns.char and ns.char.ui.skipped or {}, {}
    for _, a in ipairs(res.arcs or {}) do at[a.arc] = a end
    for _, q in ipairs(N.log or {}) do
      local k = (q.complete or q.handIn) and q.id and known[q.id] and canonOf(q.id)
      local st, own, turn, no
      for _, b in ipairs(k and questIn[k] or {}) do
        if routeOpen(b.route, id, true) and N.arcFits(b, id) then
          for _, s in ipairs(b.steps) do
            if s.a == "turnin" and s.qk == k and not s.inside and N.applies(s, id) then
              if skipped[s.key] then no = true end -- (skipped in one chapter it isn't led to from another either)
              st = st or s
              -- a chapter still to come, or one with a line of its own, hands it in when its turn comes
              if b.route.dungeonRoute or b.route.sideRoute or (at[b] and (not b.side or at[b].open[1] ~= s)) then own = true end
              if at[b] and not b.side then turn = true end
            end
          end
        end
      end
      if st and not (no and skipped["again:" .. st.key]) and not N.wall(st) then table.insert(no and res.finishedSkipped or res.finished, { st = st, own = own, turn = turn }) end
    end
  end
  local list = {}
  for _, f in ipairs(skips and res.finishedSkipped or res.finished) do
    if all or not f.own then
      if not f.p then
        f.secs, f.p = away(f.st, loc)
        f.here = f.p ~= nil and loc ~= nil and f.p.zone ~= nil and (f.p.zone == loc.zone or f.p.zone == loc.realZone)
        f.near = f.here or (f.secs ~= nil and f.secs <= 360)
      end
      list[#list + 1] = f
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
-- How many quests in your log are for dungeons, if it is a crowd (else nil), and the lowest of them that is not finished,
-- with its chapter: none of the dungeon you follow.
local CROWD = 10
function N.crowd(id)
  local n, low, of = 0, nil, nil
  local mine = ns.char and ns.char.ui.focus
  for _, q in ipairs(N.log or {}) do
    local arc, own
    for _, b in ipairs(q.id and known[q.id] and questIn[canonOf(q.id)] or {}) do
      if b.route.dungeonRoute then
        if b.key == mine then own = true end
        if not arc or not N.arcFits(arc, id) then arc = b end
      end
    end
    if arc then
      n = n + 1
      if not own and not q.complete and not q.handIn and (not low or (q.level or 0) < (low.level or 0)) then low, of = q, arc end
    end
  end
  if n < CROWD then return nil end
  return n, low, of
end
-- A quest you could abandon for room: the first of those the guide won't lead you back to (Tidy.lua; res.tidy: how many of them can go).
-- With none, one that has gone grey, the lowest first, but no class quest and none of the chapters on your lines, nor of any in this zone
-- while you do what is left there (leaving). With none, one you skipped a step of. Second: true for one you skipped (no line leads to
-- that again). Never one that is finished: handing it in makes the same room, and pays; handIns leads there, skipped or not, before the log
-- stays full.
local function spare(res, id)
  local rows = ns.Tidy and ns.Tidy.list(res) or {}
  if rows[1] and rows[1].tick then
    res.tidy = ns.Tidy.ticked(rows)
    return rows[1].q, rows[1].why == "skipped" or nil
  end
  local best, cut
  local grey, here = N.greyLevel(id.level), res.leaving and res.step and N.place(res.step).zone
  for _, q in ipairs(N.log or {}) do
    local ended = q.complete or q.handIn
    local keep = ended or not q.level or q.level <= 0 or q.level > grey
    for _, b in ipairs(q.id and known[q.id] and questIn[canonOf(q.id)] or {}) do
      if b.route.sideRoute or b == res.focus or (res.step and b == res.step.arc) or (res.side and b == res.side.arc) or here and b.zone == here then keep = true end
    end
    if not keep and (not best or q.level < best.level) then best = q end
    local k = q.id and known[q.id] and canonOf(q.id)
    local s = k and stateOf(k)
    if s == "active" and not ended and (not cut or (q.level or 0) < (cut.level or 0)) and (N.cut(k, s, id) or select(2, stepOf(k, s, id))) then cut = q end
  end
  best = best or cut
  return best, best ~= nil and best == cut or nil
end
-- What the tracker names of a full log, by the lines as they stand: res.spare, res.spareSkipped; with none, a dungeon's (N.crowd).
local function toDrop(res, id)
  local low, of
  res.tidy, res.spareFor = nil, nil
  res.spare, res.spareSkipped = spare(res, id)
  res.forDungeons, low, of = N.crowd(id)
  if not res.spare then res.spare, res.spareFor = low, of end
end
-- ---------- what nobody comes back to ----------
-- "We also need a way to clean up abandoned quests without losing progress or abandoning quests we will return to (so we dont have to
-- pick them up multiple times)" (the owner, 2026-12-28; Tidy.lua has the list). Why the guide won't lead you back to a quest of your log:
--   "grey": it has gone grey, its chapter is in a route you have left, or its dungeon has nothing left that is worth it
--   "skipped": you skipped a step of it
--   "past": worth something still, but its chapter is in a route the story has left
--   "rare": what it asks for drops so rarely that the guide never asks for it (st.rare)
--   "unknown": no chapter of yours has it
-- nil: it will, or the quest is finished. Class quests, the way to a key, the chain you follow and whatever opens a quest that is still
-- worth doing always stay. Second: does it start from a drop? (Once let go it can't be taken again.)
local opensBy -- quest -> those the game offers only after it (QuestLinks.lua)
local function worth(st, id)
  return st.class or st.arc.class or N.difficulty(N.questLevel(st), id.level) ~= "grey"
end
local function leadsOn(k, id, met)
  if not opensBy then
    opensBy = {}
    for q in pairs(ns.QuestLinks or {}) do
      for _, g in ipairs(links(q)) do
        for _, x in ipairs(g) do
          local c = canonOf(x)
          opensBy[c] = opensBy[c] or {}
          table.insert(opensBy[c], canonOf(q))
        end
      end
    end
  end
  local skipped = ns.char.ui.skipped or {}
  for _, q in ipairs(opensBy[k] or {}) do
    if not met[q] then
      met[q] = true
      if stateOf(q) ~= "done" then
        for _, b in ipairs(questIn[q] or {}) do
          for _, st in ipairs(routeOpen(b.route, id) and b.steps or {}) do
            if st.qk == q and st.a == "accept" and not st.word and not skipped[st.key] and applies(st, id) and worth(st, id) then return true end
          end
        end
        if ns.Keys and ns.Keys.wants(q) or leadsOn(q, id, met) then return true end
      end
    end
  end
  return false
end
-- has a route anything left for you in a zone?
local function ahead(route, zone, id)
  for _, st in ipairs(yours(route, id)) do
    if st.qk and (st.zone or st.arc.zone) == zone and stateOf(st.qk) ~= "done" and worth(st, id) then return true end
  end
  return false
end
function N.leftBehind(q, res)
  if q.complete or q.handIn then return nil end
  local k = q.id and known[q.id] and canonOf(q.id)
  if not k then return "unknown" end
  local id, loc, s = res and res.id or ns.identity(), ns.readLocation(), stateOf(k)
  if s ~= "active" then return nil end
  local why, drop, rare
  for _, b in ipairs(questIn[k] or {}) do
    for _, st in ipairs(b.steps) do
      if st.qk == k and st.a == "accept" and st.drop then drop = true end
      if st.qk == k and st.a == "do" and st.rare and applies(st, id) then rare = true end
    end
  end
  -- (skipped in the story, it stays all the same while the chapter of its dungeon leads to it)
  local function cutIn(arc) return N.cut(k, s, id, arc) or select(2, stepOf(k, s, id, arc)) end
  local cut = cutIn()
  if not cut and ns.Keys and ns.Keys.wants(k) then return nil end
  if rare and not cut then return "rare", drop end
  local L, route, skipped = id.level, N.pickRoute(id, loc), ns.char.ui.skipped or {}
  local lines = {}
  for _, l in ipairs({ "step", "side", "classSide", "dungeonSide", "fullFor" }) do if res and res[l] then lines[res[l].arc] = true end end
  for _, b in ipairs(questIn[k] or {}) do
    local r, st = b.route, nil
    for _, x in ipairs(routeOpen(r, id, true) and b.steps or {}) do if x.qk == k and applies(x, id) then st = x; break end end
    if st and not (cut and (not r.dungeonRoute or cutIn(b))) then
      local grey = not worth(st, id)
      if lifted[b.key] or lines[b] or b.class or st.class or r.sideRoute then return nil end
      if ns.db.settings.levelFilter == false then return nil end -- (nothing is left out for its colour)
      if r.dungeonRoute then
        if not grey or L <= (b.hi or 60) + 2 then return nil end
        for _, x in ipairs(b.steps) do
          if x.a == "accept" and not (x.lead or x.errand or skipped[x.key]) and applies(x, id) and stateOf(x.qk) ~= "done" and worth(x, id) then return nil end
        end
        why = "grey"
      elseif not N.routeFits(r, id) then why = why or grey and "grey" or "unknown" -- another race's country
      else
        local zone, opens = N.place(stepOf(k, s, id, b) or st).zone or b.zone, N.opensHere(k)
        if not route or r.min >= route.min or zone == N.zoneWanted() or (opens and N.difficulty(opens, L) ~= "grey") then return nil end
        -- (up to five levels past a route's end the story brings to an end what it finds of it where it comes by)
        if L <= r.max + 5 and (zone == loc.zone or zone == loc.realZone or ahead(route, zone, id)) then return nil end
        why = grey and "grey" or "past"
      end
    end
  end
  if cut then return "skipped", drop end
  if why and why ~= "unknown" and leadsOn(k, id, { [k] = true }) then return nil end
  return why or "unknown", drop
end
-- A full log takes nothing more, so then what is finished comes first: the nearest hand-in, if it is within a quarter of
-- an hour, has the main line until there is room for a few quests again (res.fullFor is the step that waits for it).
-- With none, res.spare is a quest you could abandon (res.spareSkipped: for a step you skipped). With neither, the nearest
-- hand-in has the line however far it is, or res.forDungeons counts the quests for dungeons and res.spare is the lowest of
-- them (res.spareFor: its chapter). A hand-in you skipped comes last of all: with nothing else to make room the line leads to it after all, since
-- the guide names no finished quest as one to drop; skipped there once more it is let be. Short of a full log, a finished quest no line leads to takes the Side line where its
-- hand-in is near, and anywhere when that line would be empty.
local ROOM_AGAIN, FAR = 5, 900
local clearing = false
local function handIns(res, id, loc)
  local st, room = res.step, N.logRoom()
  if room >= ROOM_AGAIN then clearing = false end
  local stop = st and st.a == "accept" and room <= 0 and stateOf(st.qk) == "none"
  if stop or (clearing and st and not res.focus) then
    local f = finished(res, id, loc, true)[1]
    clearing = f ~= nil and (f.near or (f.secs ~= nil and f.secs <= FAR))
    if not f and stop and not spare(res, id) then f = finished(res, id, loc, true, true)[1] end
    if f and f.st ~= st and (clearing or stop and not spare(res, id)) then
      local up = { st }
      for _, s in ipairs(res.upcoming or {}) do if #up < 4 and s ~= f.st then up[#up + 1] = s end end
      res.fullFor, res.step, res.upcoming, res.fullSkipped = st, f.st, up, (ns.char.ui.skipped or {})[f.st.key] or nil
    end
  end
  if res.side and res.step and res.side.qk and res.side.qk == res.step.qk then res.side = nil end
  local s = res.side
  if s and s.a == "accept" and room <= 0 and stateOf(s.qk) == "none" then s, stop = nil, true end -- it can't be taken now
  if stop and not res.fullFor then
    toDrop(res, id)
    -- (no quest for a dungeon is given up for one of the Side line while a hand-in makes the same room: that line leads there, skipped or not)
    local f = not s and res.spareFor and (finished(res, id, loc)[1] or finished(res, id, loc, true, true)[1])
    if f then res.spare, res.spareFor, res.forDungeons, s, res.side, res.sideFrom = nil, nil, nil, f.st, f.st, f.st.arc.route ~= res.route and f.st.arc.route or nil end
  end
  if s and s.drop and ns.Drops and ns.Drops.has(s.dropk) then return end -- just looted: that first
  for _, f in ipairs(finished(res, id, loc)) do
    if (f.near or not s) and not (res.step and res.step.qk == f.st.qk) then
      res.side, res.sideFrom = f.st, f.st.arc.route ~= res.route and f.st.arc.route or nil
      break
    end
  end
end

-- ---------- an extra right beside your work ----------
-- "When doing The Second Rebellion and Bad Medicine, give the player the option to also do The Cook in the Cage for some quick exp" (the
-- owner, 2026-12-28). A zone's extras are offered in their chapter's order, one at a time, so one whose giver stands in the middle of your work
-- waited behind the chapter's first. While the main line is at work in the zone you are in, the Side line has the extra that is taken nearest
-- to that place, if its work and its hand-in are round there too (a talk or a delivery may lead anywhere: it costs you nothing to take
-- it); before that one whose giver stands beside you, such as the next one of who you have just handed in to, wherever it ends. Once taken it
-- keeps the line while its next step is near the main line's place or near you. res.sideNear says so.
local NEAR_WORK, ROUND_IT, BESIDE_YOU = 250, 600, 40 -- yards
local function extra(res, id, loc)
  local st, s, yards = res.step, res.side, ns.Runs and ns.Runs.yards
  if not (st and st.qk and loc and yards) then return end
  if s and s.drop and ns.Drops and ns.Drops.has(s.dropk) then return end -- just looted: that first
  if s and s.a == "turnin" and stateOf(s.qk) == "ready" and (yards(s, loc) or math.huge) <= ROUND_IT then return end
  local at = N.place(st)
  if not (at and at.x and (at.zone == loc.zone or at.zone == loc.realZone)) then at = nil end
  local function round(t, spot, here) -- is all that is asked for the quest this step takes done round there? (here: but for its end)
    local work, back = false, true
    for _, x in ipairs(t.arc.steps) do
      if x.qk == t.qk and x.a ~= "accept" and N.applies(x, id) then
        local near = (yards(x, spot) or math.huge) <= ROUND_IT
        if x.a == "do" then work = true; if not near then return false end elseif x.a == "turnin" then back = back and near end
      end
    end
    return back or here or not work
  end
  local best, far, held
  for _, a in ipairs(res.arcs or {}) do
    if a.arc.side and not a.arc.class and a.arc ~= st.arc and not a.waits and not lifted[a.arc.key] then
      for _, t in ipairs(a.open) do
        local state = t.qk and t.qk ~= st.qk and stateOf(t.qk)
        if state == "none" and t.a == "accept" and not (t.drop or t.rare) and not held and N.logRoom() > 0 then
          local yd, spot = yards(t, loc), loc
          local here = yd and yd <= BESIDE_YOU
          if not here then yd, spot = at and st.a == "do" and yards(t, at), at end
          if yd and yd <= NEAR_WORK then
            if not here then yd = yd + BESIDE_YOU end
            if yd < (far or math.huge) and onOffer(t, id) and round(t, spot, here) then best, far = t, yd end
          end
        elseif state == "active" and t.a == "do" or state == "ready" and t.a == "turnin" then
          local yd = math.min(yards(t, loc) or math.huge, at and yards(t, at) or math.huge)
          if yd <= ROUND_IT and (not held or yd < far) then best, far, held = t, yd, true end
        end
      end
    end
  end
  if best then res.side, res.sideFrom, res.sideNear = best, nil, best end
end

-- ---------- before you leave a zone ----------
-- "The guide should have me turn in Mythology of the titans before leaving ironforge", "The guide wants me to return to desolace when I
-- need to return Past Due in dalaran. I'm in southshore" (the owner, 2026-12-27). When the main line leads out of the zone you are in, what is
-- finished and handed in there or close by comes first, whichever chapter it is of; the nearest first. The step that leads away waits
-- (res.leaving; res.leavingFar: the hand-in is in another zone). MORE: the seconds it may take on top of the way to that step:
-- in the capital you are in, for a dungeon's quest (they are worth the most), and for any other. Another zone's has to lie on
-- the way (turn) when the story comes to it by itself, and while you follow a chain or work in a zone of your choice; and when the
-- story has more to do in that zone (comesFor) and the way doesn't lead there now, it is left for then.
-- Where you hand something in there may be more to do, and the story would only bring you back for it. So before it leads on, and before
-- a hand-in in another zone (ui.along = { arc, zone }; res.leavingOn): what the quest's own chapter goes on with in that zone (true);
-- then what the story has there in a chapter you have begun, or in one that begins there ("more"). That one is another storyline, so
-- the guide asks (res.ask; along.on: the step it asked about; declined: the zone you said No in). It asks about the quest's own chapter as
-- well when that has more than LONG quests there and your story is at another. Without an answer it stays in the zone, and doing that
-- step is a yes. A yes (along.yes) holds until there is nothing more to do there, or until you go on from the menu (N.leave).
local MORE = { city = 300, dungeon = 600, zone = 360, turn = 120, kept = 120 }
local LONG = 4
local going -- the hand-in that has the line for that (its key): it keeps it in the air, at sea, and for a little more time (kept)
local function onWings() return UnitOnTaxi and UnitOnTaxi("player") or false end
local function comesFor(res, f, L, other)
  for _, a in ipairs(res.arcs or {}) do
    if not a.arc.side and not (other and a.arc == f.st.arc) and (a.started or not a.arc.lo or a.arc.lo <= L + 2) then
      for _, s in ipairs(a.arc.steps) do
        if s.qk and s.qk ~= f.st.qk and not s.done and (s.gate == "ok" or s.gate == "wait") and (s.zone or a.arc.zone) == f.p.zone then return true end
      end
    end
  end
  return false
end
-- a chapter's steps that are left for you in a zone, as its route was last worked out: how many quests, and the open ones after a step
local function leftIn(arc, zone, id, after)
  local n, seen, open, past = 0, {}, {}, false
  local skipped = ns.char and ns.char.ui.skipped or {}
  for _, s in ipairs(arc.steps) do
    if s == after then past = true
    elseif N.place(s).zone == zone and not (s.done or s.gate == "outleveled" or s.gate == "later" or skipped[s.key]) and N.applies(s, id) then
      if s.qk and not seen[s.qk] then n = n + 1; seen[s.qk] = true end
      if past and s.gate == "ok" then open[#open + 1] = s end
    end
  end
  return n, open
end
local function agreed(c)
  local st = byKey(c.on)
  if st and not possible(st) and not (ns.char.ui.skipped or {})[st.key] then c.yes = true end
  return c.yes
end
local function goesOn(res, id, loc, still)
  local ui = ns.char and ns.char.ui
  local c = ui and ui.along
  local arc = c and not (res.focus or res.training or res.zone or onward) and arcByKey[c.arc]
  if arc then
    local r, no, st = arc.route, declined == c.zone or ui.changes == "no" or nil, nil
    local function look(route, only)
      local alt = evaluateRoute(route, id, loc, nil, { key = "", arc = c.arc, zone = c.zone, only = only })
      return alt and (alt.stays or 9) <= 4 and not alt.brief and alt.step or nil
    end
    if r ~= res.route and not (r.dungeonRoute or r.keyRoute) and routeOpen(r, id) then st = look(r, true) end
    if not st and c.on and not no and possible(byKey(c.on)) then st = byKey(c.on) end
    st = st or look(res.route, no)
    if not (st or no) then -- (a route you came from may have more there, too)
      for _, x in ipairs(routes) do
        if x ~= res.route and N.routeFits(x, id) and id.level >= x.min and id.level <= x.max + 5 then st = st or look(x) end
      end
    end
    local key = st and st.arc.key
    local new = st and (key ~= c.arc or key ~= res.step.arc.key and leftIn(st.arc, c.zone, id) > LONG)
    if new and (no or ui.changes ~= "yes" and not agreed(c) and tooSoon(st)) then st = nil end -- (no question about a dungeon's quest now)
    -- (a few steps over the zone's border on the way to it change nothing, nor does a flight: still)
    if st and (still or c.zone == loc.zone or c.zone == loc.realZone or (away(st, loc) or 1e6) <= MORE.kept) then
      local ask = new and not (agreed(c) or ui.changes == "yes") or nil
      return { st = st, here = true, on = (key ~= c.arc or c.more) and "more" or true, ask = ask }
    end
  end
  if c and not still then ui.along = nil end
end
local function leaving(res, id, loc)
  local st, R, T, was = res.step, ns.Roads, ns.Travel, going
  going = nil
  if not (st and R and T and loc) or loc.instance then return end
  local function first(f)
    local zone, r, up = N.place(f.st).zone, f.st.arc.route, {}
    if not (res.focus or res.training or res.zone or r.dungeonRoute or r.keyRoute) then -- (its chapter goes on here first: goesOn)
      for i, s in ipairs(select(2, leftIn(f.st.arc, zone, id, f.st))) do if i <= 3 then up[i] = s end end
    end
    up[#up + 1] = st
    for _, s in ipairs(res.upcoming or {}) do if #up < 4 and s ~= f.st then up[#up + 1] = s end end
    going = f.st.key
    res.leaving, res.leavingFar, res.leavingOn, res.step, res.upcoming = st, not f.here or nil, f.on, f.st, up
    local c, key = ns.char and ns.char.ui.along, f.st.arc.key
    if ns.char and not f.on then ns.char.ui.along = { arc = key, zone = zone, yes = c and c.zone == zone and agreed(c) or nil }
    elseif c and f.ask then c.on, res.ask = f.st.key, { to = f.st, old = st, here = true, along = true }
    elseif c then c.arc, c.more = key, f.on == "more" or nil end
    for _, k in ipairs({ "side", "classSide", "dungeonSide", "story" }) do
      if res[k] and res[k].qk == f.st.qk then res[k] = nil end
    end
  end
  if loc.zone ~= declined and loc.realZone ~= declined then declined, onward = nil, nil end
  if onWings() or not loc.x or loc.unsettled then -- (N.arrive looks again when you land)
    res.onWings = onWings() or nil
    for _, f in ipairs(was and finished(res, id, loc, true) or {}) do if f.st.key == was and f.st.qk ~= st.qk then return first(f) end end
    local f = was and goesOn(res, id, loc, true)
    if f and f.st.key == was then first(f) end
    return
  end
  local to = N.place(st)
  if not (to and to.x and to.zone) then return end
  local out = to.zone ~= loc.zone and to.zone ~= loc.realZone
  if not (was or out) then return end
  local list = finished(res, id, loc, true)
  local ok, on = pcall(function()
    local froms = { T.place({ zone = loc.zone, x = loc.x, y = loc.y }) }
    for i, f in ipairs(list) do froms[i + 1] = f.p and f.p.x and T.place({ zone = f.p.zone, x = f.p.x, y = f.p.y }) or froms[1] end
    return list[1] and R.times(froms, T.place({ zone = to.zone, x = to.x, y = to.y }), nil, nil, true) or {}
  end)
  if not ok or not on[1] then list = {} end
  local own = res.focus or res.training or res.zone
  local function fits(f, i)
    if f.st.qk == st.qk or not f.secs or not on[i + 1] or not f.here and f.secs > on[1] then return false end
    if not f.here and f.turn and f.st.key ~= was and f.p.zone ~= to.zone and comesFor(res, f, id.level, not own) then return false end
    local most = f.here and not N.ZONE_LEVELS[f.p.zone] and MORE.city or not f.here and (f.turn or own) and MORE.turn
      or N.isDungeonQuest(f.st) and MORE.dungeon or MORE.zone
    return f.secs + on[i + 1] - on[1] <= most + (f.st.key == was and MORE.kept or 0)
  end
  for i, f in ipairs(list) do if f.st.key == was and fits(f, i) then return first(f) end end
  if not out then return end
  for i, f in ipairs(list) do if f.here and fits(f, i) then return first(f) end end
  local more = goesOn(res, id, loc)
  if more then return first(more) end
  for i, f in ipairs(list) do if fits(f, i) then return first(f) end end
end

-- ---------- finished, and who takes it stands beside you ----------
-- Within a zone a finished quest is handed in when its chapter comes to that, so the arrow walked you off while who takes it stood right there,
-- about 20 times from 1 to 60. So what is handed in within AT_HAND yards of you comes first, the nearest first, unless the next step is nearer still:
-- res.leaving is the step it goes on with, res.leavingBeside says why. In the middle of a quest's work it has to lead FURTHER yards or more away for
-- that. The hand-in keeps the line until you are KEEPS yards off: who walks on goes on.
local AT_HAND, FURTHER, KEEPS = 60, 150, 100
local handy -- the hand-in that has the line for that (its key)
local busy -- the work, or the hand-in, that the arrow led to last: { key, qk, there = you have been at it } (atWork, below)
-- is something of a step's work done already?
local function begun(st)
  local q = st.a == "do" and ns.Assist and N.entryOf(st, N.log)
  for _, o in ipairs(q and ns.Assist.parts(q) or {}) do if o.done or (tonumber(o.have) or 0) > 0 then return true end end
  return false
end
N.begun = begun
local function atHand(res, id, loc)
  local st, was, yards = res.step, handy, ns.Runs and ns.Runs.yards
  handy = nil
  if not (st and loc and loc.x and yards) or res.leaving or loc.instance or loc.unsettled or onWings() then return end
  local at = busy and busy.there and byKey(busy.key)
  at = at and at.a == "do" and begun(at) and at or nil -- (the work you are in the middle of)
  local all = yards(at or st, loc) or math.huge -- (how far the arrow is about to lead you)
  if at and all < FURTHER then return end
  if not res.finished then finished(res, id, loc) end
  local best, far
  for _, f in ipairs(res.finished) do
    local yd = f.st.qk ~= st.qk and yards(f.st, loc)
    local ok = yd and (f.st.key == was and yd <= KEEPS or yd <= AT_HAND and yd <= all)
    if ok and yd < (far or math.huge) then best, far = f.st, yd end
  end
  if not best then return end
  local up = { st }
  for _, s in ipairs(res.upcoming or {}) do if #up < 4 and s ~= best then up[#up + 1] = s end end
  handy, res.leaving, res.leavingBeside, res.step, res.upcoming = best.key, st, true, best, up
  for _, k in ipairs({ "side", "classSide", "dungeonSide", "story" }) do
    if res[k] and res[k].qk == best.qk then res[k] = nil end
  end
end

-- ---------- in your log, and done where you are or on your way ----------
-- "Why are we turning in Stolen Saws and not completing Gnoll Infestation first? [...] The guide can have the player go enroute, but Gnoll
-- Infestation needs to be finished before returning to the quest giver" (the owner, 2026-12-28, among the gnolls). A quest's work waited for its
-- chapter's turn, so the arrow walked you away from work you had the quest for, about 60 times from 1 to 60, and back to it later.
-- So the work of a quest you hold comes before the next step when that one is FAR yards or more away and the two lie APART, and the work is NEAR
-- you or on the way: the way round by it is MORE yards longer at most, or half (REL) as long again as the way from it to the next step, which
-- you would come back on. What is finished goes by the same rule: NEAR you, or on the way with HAND yards more at most; so nobody walks past
-- who takes it, or out of a town with it. Of several the nearest comes first; the one the arrow leads to may be KEEP times as far.
-- (Measured with sixteen sets of these on all 56 races and classes: 1 of 78 hours of travel saved; by time instead of yards, with a wider look
-- or by who takes the quests it was no better.)
-- What has the line keeps it until it is done: "The guide just changed my target from Unsavory Plant Food to Stuff 'Em and Stick 'Em after picking
-- up 1 quest item for Unsavory" (the owner, 2026-12-29; among the murlocs the other's hay lay within FAR yards, a few steps off it no longer did).
-- So the work the arrow led to last stays however near the next step's own comes. Only something quick (a quest to take or to hand in, a talk)
-- goes before it: right beside you, or within FAR of you while you haven't begun the work. The next step's own work holds the line in the
-- same way, once you have been at it or something of it is done. And of several near ones that you have begun goes first.
-- But a work you haven't begun waits while the next step is to pick up a quest that is done in the same place: Freshwater Fiends wants the murlocs
-- of Unsavory Plant Food ("This is a perfect example of why the guide should pick up every quest it will be completing", the owner, 2026-12-29).
-- And where you have been working (within HERE yards of the spot a quest last went on at) you stay until all you hold for that place is done, up to
-- JOB yards away; something quick may come between, and what you still owe the place is kept in mind for that (owed):
-- "Scraps of Knowledge should have been completed during the other two quests in the area" (the owner, the same day: Saving Sunnyglade and Curious
-- Trinkets were done in the same ruins, 310 yards from its place, and its pages were left lying there).
local WORK = { near = 250, far = 150, apart = 120, more = 250, rel = 0.5, hand = 150, keep = 1.5, here = 350, job = 500 }
-- Are two quests one job, done in the same place or with the same creatures? (QuestSpots.lua, ns.QuestNear: each pair once, by the lower number.)
local nearOf = {}
local function oneJob(a, b)
  if type(a) ~= "number" or type(b) ~= "number" then return false end
  if a > b then a, b = b, a end
  local set = nearOf[a]
  if not set then
    set = {}
    for q in (ns.QuestNear and ns.QuestNear[a] or ""):gmatch("%d+") do set[canonOf(tonumber(q))] = true end
    nearOf[a] = set
  end
  return set[b] == true
end
N.oneJob = oneJob
local owed = {} -- the works you still owe the place you have been working at, by their keys
-- a quest's own steps of one kind, from the chapters that are open to you: your own story's first
local function stepsOf(k, id, a, each)
  for pass = 1, 2 do
    for _, b in ipairs(questIn[k] or {}) do
      if not (b.route.dungeonRoute or b.route.keyRoute) and routeOpen(b.route, id, pass == 2) and N.arcFits(b, id) then
        for _, s in ipairs(b.steps) do if s.a == a and s.qk == k and N.applies(s, id) and each(s) then return s end end
      end
    end
  end
end
-- the work a quest in your log still wants; nil where only a dungeon's run does it, and where it waits or was skipped
workOf = function(k, id)
  if notNow[k] or next(runIn[k] or {}) then return nil end
  local skipped = ns.char.ui.skipped or {}
  if stepsOf(k, id, "do", function(s) return skipped[s.key] end) then return nil end
  local st = stepsOf(k, id, "do", function(s) return not (s.rare or s.nowhere or stepDone(s)) end)
  return st and N.levelGate(st, id.level) == "ok" and not N.wall(st) and st or nil
end
function N.workOf(k, id) return workOf(k, id) end
-- where a quest is done, in whichever of its route's chapters: its first work in this zone (nil: none here), and whether it goes on here at all,
-- if all of it is right for you now
local function workIn(t, id, loc)
  local spot, here = nil, false
  for _, b in ipairs(questIn[t.qk] or {}) do
    if b.route == t.arc.route and N.arcFits(b, id) then
      for _, x in ipairs(b.steps) do
        if x.qk == t.qk and x.a ~= "accept" and N.applies(x, id) then
          if x.a == "do" and (x.rare or x.nowhere or N.levelGate(x, id.level) ~= "ok" or N.wall(x)) then return nil, false end
          local z = zoneOf(x)
          if z and (z == loc.zone or z == loc.realZone) then
            here = true
            if x.a == "do" and not spot then spot = x end
          end
        end
      end
    end
  end
  return spot, here
end
-- how near two works lie to be one job, and the other numbers of what is taken along (pickUp, below)
local PICK = { beside = 60, turn = 150, work = 250, round = 1, room = 8, keep = 1.5, out = 0, start = 0, wait = 1 }
local spared = {} -- [a work] = the pickup it waits for
-- does any chapter of yours have work for it?
workToo = function(k) return stepsOf(k, ns.identity(), "do", function() return true end) ~= nil end
local function atWork(res, id, loc)
  local st, was, R = res.step, busy, ns.Runs
  if not (st and R and loc and loc.x) or loc.instance or loc.unsettled or onWings() then return end
  -- (on the way to your trainer, to a dungeon's quest or with a hand-in right beside you: afterwards it goes on where you were)
  local later = res.training or res.beside or res.leavingBeside
  if not later then busy = nil end
  if st.arc.route.dungeonRoute and (st.inside or st.a == "do" and not (st.out or st.lead)) then return end -- (your group is waiting)
  local all = R.yards(st, loc) -- (nil: in another zone, or nowhere)
  local close, own = all and all < WORK.far, st.a == "do"
  local best, least, first, held, nigh -- (nigh: it lies near you, or you owe it the place you are at)
  local job -- the quests you have been working on right here
  local function ofJob(w)
    if not job then
      job = {}
      local seen = {}
      local function here(k, p) seen[k] = true; if p and (R.between(loc, p) or math.huge) <= WORK.here then job[#job + 1] = k end end
      for _, p in ipairs(ns.Collector and ns.Collector.last or {}) do if known[p.id] then here(canonOf(p.id), p) end end
      for _, q in ipairs(N.log or {}) do -- (finished before you logged in: its step's place)
        local k = q.complete and q.id and known[q.id] and canonOf(q.id)
        if k and not seen[k] then local s = stepsOf(k, id, "do", function(x) return x.x end); here(k, s and N.place(s)) end
      end
    end
    for _, k in ipairs(job) do if k ~= w.qk and oneJob(k, w.qk) then return true end end
    return false
  end
  local due = {}
  local function isDue(w, yd)
    if w.a == "do" and yd <= WORK.job * (owed[w.key] and WORK.keep or 1) and (owed[w.key] or ofJob(w)) then due[w.key] = true; return true end
    return false
  end
  local function works(each) -- what the log still wants done, but for the next step's own
    for _, q in ipairs(N.log or {}) do
      local k = not (q.complete or q.handIn) and q.id and known[q.id] and canonOf(q.id)
      local w = k and k ~= st.qk and stateOf(k) == "active" and workOf(k, id)
      if w then each(w) end
    end
  end
  if later then -- (what you owe the place is kept in mind meanwhile)
    works(function(w) local yd = R.yards(w, loc); if yd and isDue(w, yd) then owed[w.key] = true end end)
    return
  end
  local spot -- where the quest you are about to pick up is done
  if st.a == "accept" and PICK.wait > 0 then spot = workIn(st, id, loc); spot = spot and N.place(spot); spot = spot and spot.x and spot end
  local function look(w, more, rel)
    local yd = R.yards(w, loc)
    if not yd then return end
    local mine = isDue(w, yd)
    if held then return end
    local same = was and w.key == was.key
    -- (the quest you are about to pick up is done there too: that first, then both at once; what you kill on the way to it changes nothing. But
    -- where you have been working already nobody goes back for it first)
    if spot and w.a == "do" and not same and (spared[w.key] == st.key or not begun(w)) and (oneJob(w.qk, st.qk) or (R.yards(w, spot) or math.huge) <= PICK.work)
      and not (mine and not close) then
      spared[w.key] = st.key; return
    end
    if close and not (same and (own or all > AT_HAND and begun(w))) then return end
    local back, times, ok = R.yards(st, N.place(w)), same and WORK.keep or 1, nil
    if all and back then
      ok = (same or back >= WORK.apart) and (yd <= WORK.near * times or yd + back - all <= math.max(more, rel * back) * times)
    else ok = yd <= WORK.near * times end -- (the next step is in another zone)
    local near = yd <= WORK.near
    if mine and (owed[w.key] or not (back and back < WORK.apart)) then ok, near = true, true end
    if not ok then return end
    local far = yd - (not same and near and begun(w) and WORK.near or 0)
    if same or far < (first or math.huge) then best, least, first, held, nigh = w, yd, far, same, near end
  end
  -- (what lies beside who gave you a quest and is needed for it comes first: "Do this before leaving the area", the owner, 2026-12-31: Tools.lua)
  if not held and ns.Tools and ns.Tools.grabs() then works(function(w)
    local yd = not held and ns.Tools.grab(w) and R.yards(w, loc)
    if yd and yd <= WORK.far then best, least, first, held, nigh = w, yd, 0, true, true end
  end) end
  works(function(w) look(w, WORK.more, WORK.rel) end)
  if not res.finished then finished(res, id, loc) end
  for _, f in ipairs(res.finished) do if f.st.qk ~= st.qk and not notNow[f.st.qk] then look(f.st, WORK.hand, 0) end end
  if own and all then isDue(st, all) end
  owed = due
  if own and all and not held then
    local same = was and was.qk == st.qk
    if all <= WORK.near * (same and WORK.keep or 1) and (same and was.there or begun(st)) then best = nil end
  end
  -- The arrow is hidden while you are in the area of a work that nobody knows the place of (Areas.lua): meanwhile it has room for another work you hold
  -- that is done in that same area and has a place of its own. Farther away it leads nowhere before this one is done.
  local mute = best or own and st
  local area = mute and mute.a == "do" and ns.Areas and ns.Areas.around(mute, loc)
  if area then
    local real, away
    local function try(w)
      local yd = w ~= mute and ns.Areas.holds(area, w) and R.yards(w, loc)
      yd = yd and was and was.key == w.key and yd / WORK.keep or yd
      if yd and yd < (away or math.huge) then real, away = w, yd end
    end
    works(try)
    if own then try(st) end
    if real == st then best = nil elseif real then best, least, nigh = real, R.yards(real, loc), true end
  end
  local to = best or own and st
  local yd = to and (best and least or all) or math.huge
  if to then busy = { key = to.key, qk = to.qk, there = yd < WORK.far or was and was.qk == to.qk and was.there and yd <= WORK.near * WORK.keep } end
  if not best then return end
  local up = { st }
  for _, s in ipairs(res.upcoming or {}) do if #up < 4 and s ~= best then up[#up + 1] = s end end
  best.early, best.late = nil, nil
  res.leaving, res.leavingWork, res.leavingBeside, res.leavingFar, res.leavingOn = st, nigh and "near" or "way", nil, nil, nil
  res.step, res.upcoming, res.ask = best, up, nil
  for _, k in ipairs({ "side", "classSide", "dungeonSide", "story" }) do
    if res[k] and res[k].qk == best.qk then res[k] = nil end
  end
end

-- ---------- what is offered near you is taken along ----------
-- "This is a perfect example of why the guide should pick up every quest it will be completing. [...] Why did the guide not ask me to pick
-- up Foal Play when I returned My Kingdom for a Horse? It should to minimize trips, right?" (the owner, 2026-12-29): Benjy Wheeler takes the
-- one and offers the other, but that stands in the zone's next chapter. So a quest of the story's chapters in the zone you are in, offered
-- now and right for your level, is taken before the next step when who gives it stands right beside you, or on your way (at most turn
-- yards more), or when it is done where your next work is and the way round by its giver is no longer than the way from there to that
-- work: a second trip would cost as much. What you have begun isn't left for it but for someone right beside you, and some room stays in your log.
-- While you follow a dungeon, a key, a class chain or a side chapter nothing is taken along: "How do I get the guide to focus on that questline to
-- unlock the other dungeon quests?" (the owner, 2026-12-29).
-- The nearest comes first (res.leaving: the step it goes on with; res.leavingOffer: "beside" or "way").
local offer, offered -- the pickup that has the line for that (its key), and N.hand then: once you did something by hand nothing is held
local function pickUp(res, id, loc)
  local st, was, R = res.step, offered == N.hand and offer or nil, ns.Runs
  offer, offered = nil, N.hand
  if not (st and R and loc and loc.x) or st.a == "note" or loc.instance or loc.unsettled or onWings() or res.training or res.beside or res.leavingBeside
    or st.arc.route.dungeonRoute or st.arc.route.keyRoute or N.logRoom() <= PICK.room then return end
  local z = zoneOf(res.leaving or st) -- (not where the way leads out of the zone)
  if z and z ~= loc.zone and z ~= loc.realZone then return end
  local all, at = R.yards(st, loc), N.place(st)
  local now = busy and busy.there and byKey(busy.key)
  now = now and now.a == "do" and begun(now)
  local working = st.a == "do" and owed[st.key] -- (you are where that is done: nobody goes back to a town for more now)
  local f = res.focus or st.arc
  if f.side or f.route.sideRoute or f.route.dungeonRoute or f.route.keyRoute then return end
  local best, far, held
  local function look(t)
    local yd = not held and R.yards(t, loc)
    if not yd then return end
    local same = t.key == was
    local times = same and PICK.keep or 1
    if st.a ~= "do" and all and all <= yd / times or not same and yd >= (far or math.huge) then return end -- (what is nearer and quick goes first)
    local more, back
    if yd > PICK.beside * times then
      back = not now and all and R.yards(st, N.place(t))
      if not back then return end
      more = yd + back - all
    end
    local work, here = workIn(t, id, loc)
    if not (here or PICK.out > 0) then return end
    if more and more > PICK.turn * times then
      local there = work and at and at.x and (R.yards(work, at) or math.huge) <= PICK.work
      if working or not (there or work and at and at.x and oneJob(t.qk, st.qk)) then return end
      -- what a second trip would cost: to where it is done, and if that isn't where your next work is, no more than back to that work. So nobody is led past
      -- the next work to somebody behind it, and back (Strange Pylons at the far pylon, with Mana Mania's rift on the way to it)
      local again = R.yards(work, N.place(t)) or 0
      if more > (there and again or math.min(again, back)) * PICK.round * times then return end
    end
    best, far, held = t, yd, same
  end
  local function each(arcs)
    for _, a in ipairs(arcs or {}) do
      if (a.line == "main" or a.arc == res.focus and not a.arc.side) and a.now and not a.waits then
        for _, t in ipairs(a.open) do
          local tz = t.a == "accept" and t ~= st and t.qk ~= st.qk and zoneOf(t)
          if tz and (tz == loc.zone or tz == loc.realZone) and not (t.drop or t.rare or notNow[t.qk] or next(runIn[t.qk] or {})) and stateOf(t.qk) == "none" and onOffer(t, id) then look(t) end
        end
      end
    end
  end
  each(res.arcs)
  local r = res.focus and res.focus.route
  if r and r ~= res.route and not (r.sideRoute or r.dungeonRoute or r.keyRoute) then each(evaluateRoute(r, id, loc).arcs) end -- (you follow a chapter of another route)
  if not best then return end
  local up = { st }
  for _, s in ipairs(res.upcoming or {}) do if #up < 4 and s ~= best then up[#up + 1] = s end end
  offer = best.key
  res.leaving, res.leavingOffer, res.leavingWork, res.leavingFar, res.leavingOn = st, far <= PICK.beside * PICK.keep and "beside" or "way", nil, nil, nil
  res.step, res.upcoming, res.ask = best, up, nil
  for _, k in ipairs({ "side", "classSide", "dungeonSide", "story" }) do
    if res[k] and res[k].qk == best.qk then res[k] = nil end
  end
  -- its own chapter doesn't count as begun by that: the story goes on in its order (read, keep)
  if PICK.start == 0 and best.arc ~= st.arc then ns.char.ui.ahead = ns.char.ui.ahead or {}; ns.char.ui.ahead[best.qk] = true end
end

-- ---------- quests in one place are one job ----------
-- "IT seems like we need a rule to work on multiple quests at the same time" (the owner, 2026-12-29): Freshwater Fiends and Unsavory Plant
-- Food want the same murlocs. pickUp takes them along together, atWork stays until the last of them is done, and res.together names what
-- is done along with the work in hand, the nearest first: the other quests of your log that are done within JOB.near yards of its place, or
-- that want one of the same creatures. The tracker lists them with it, and their creatures are marked too (Assist.lua).
local JOB = { near = 250, most = 3 }
local function together(res, id)
  local st, R, A = res.step, ns.Runs, ns.Assist
  if not (st and st.a == "do" and R and A) or st.inside then return end
  local at, prey, list = N.place(st), A.prey(N.entryOf(st, N.log)), {}
  for _, q in ipairs(N.log or {}) do
    local k = not (q.complete or q.handIn) and q.id and known[q.id] and canonOf(q.id)
    local w = k and k ~= st.qk and stateOf(k) == "active" and workOf(k, id)
    if w then
      local yd = at and at.x and R.yards(w, at) or math.huge
      if yd > JOB.near and oneJob(k, st.qk) then yd = JOB.near end
      if yd > JOB.near and next(prey) then for who in pairs(A.prey(q)) do if prey[who] then yd = JOB.near; break end end end
      if yd <= JOB.near then list[#list + 1] = { st = w, yd = yd } end
    end
  end
  table.sort(list, function(a, b) if a.yd ~= b.yd then return a.yd < b.yd end return a.st.key < b.st.key end)
  if not list[1] then return end
  res.together = {}
  for i = 1, math.min(#list, JOB.most) do res.together[i] = list[i].st end
end

-- ---------- who else is to be talked to here ----------
-- "The active targets tracker should target quest givers too. Anyone the player needs to target or talk to." (the owner, 2026-12-31): the arrow leads to
-- one at a time, but where four quests are to be had there are four to talk to. res.folk = the steps of everybody who gives a quest that is yours
-- to take now, or takes one that is done, within FOLK.near yards of you or of where the arrow leads, the nearest to you first. The quests are the ones the guide
-- itself goes by: of the story's chapters, or while you follow a chain of that one, and what your log has ready to hand in.
local FOLK = { near = 150 }
local function folk(res, id, loc)
  local st, R = res.step, ns.Runs
  if not (st and R and loc and loc.x) or loc.instance or loc.unsettled then return end
  local at, seen, list = N.place(st), {}, {}
  at = at and at.x and at or nil
  if st.qk then seen[st.qk .. st.a] = true end
  local function put(t)
    if seen[t.qk .. t.a] then return end
    local p = N.place(t)
    if not (p and p.npc and p.x) then return end
    local mine = R.between(loc, p)
    if math.min(mine or math.huge, at and R.between(at, p) or math.huge) > FOLK.near then return end
    if t.a == "accept" and not (stateOf(t.qk) == "none" and N.logRoom() > 0 and not notNow[t.qk] and onOffer(t, id)) then return end
    seen[t.qk .. t.a] = true
    list[#list + 1] = { st = t, yd = mine or math.huge }
  end
  local f = res.focus
  local r = f and f.route
  local alone = f and (f.side or r.sideRoute or r.dungeonRoute or r.keyRoute)
  local function each(arcs, only)
    for _, a in ipairs(arcs or {}) do
      if (only and a.arc == f or not only and a.line == "main") and a.now and not a.waits then
        for _, t in ipairs(a.open) do if t.a == "accept" and not t.drop then put(t) end end
      end
    end
  end
  if not alone then each(res.arcs) end
  if f then each(r == res.route and res.arcs or evaluateRoute(r, id, loc).arcs, true) end
  if not res.finished then finished(res, id, loc) end
  for _, x in ipairs(res.finished) do put(x.st) end
  if not list[1] then return end
  table.sort(list, function(a, b) if a.yd ~= b.yd then return a.yd < b.yd end return a.st.key < b.st.key end)
  res.folk = {}
  for i, x in ipairs(list) do res.folk[i] = x.st end
end

-- ---------- the story in hand ----------
-- Before the guide's own next step others are put: a hand-in that makes room, what lies near you or on your way, a dungeon's quest right beside
-- it, your trainer, a shop, a new home, a flight master. res.own is that next step itself, whatever stands before it, and what counts the
-- guide's quests or places ahead begins there (Supply.lua: "one of the next 5 quests in the current guide"; Hearth.lua, H.ahead). Learning to
-- ride comes in between as well: then it is the next step of what you followed before, or the story's.
function N.inHand(cur) return cur and (cur.own or cur.behind or cur.step) end
local function own(res, id, loc)
  local ride = res.focus and res.focus.mount and (ns.char.ui.ride or {})
  if not ride then return res.step end
  local was = standing(ride.was and arcByKey[ride.was], id, loc)
  return was and openUpTo(was)[1] or res.story or res.step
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
  res.own = own(res, id, loc)
  handIns(res, id, loc)
  extra(res, id, loc)
  if res.classSide and res.step and res.classSide.arc == res.step.arc then res.classSide = nil end
  -- the dungeon quests (Runs.lua), on a line of their own, or on the main line where one lies beside your way
  if ns.Runs and not (ns.db and ns.db.settings.dungeonLine == false) then
    -- the guide asks about a dungeon while you follow nothing, or when the key you follow leads into that one (cave)
    local cave = res.focus and res.focus.route.keyRoute and res.step and res.step.cave or nil
    -- (and not when you have just taken a quest that has nothing to do with one: R.begun. A chain that waits for a level leaves the guide to itself
    -- until then, so it asks as ever; after a Yes the chain comes back: N.focusArc)
    local free = logSeen and (not ns.char.ui.focus or res.focusFrom ~= nil)
    for _, r in ipairs(routes) do
      if r.dungeonRoute and routeOpen(r, id) then
        ns.Runs.choose(res, evaluateRoute(r, id, loc).arcs, id, loc, lifted, free and not ns.Runs.begun("dungeon") or cave and logSeen, cave, cave and lifted[res.focus.key] == "asked")
        ns.Runs.beside(res, loc)
      end
    end
    if free and not (res.dungeonAsk or ns.Runs.begun("key")) and ns.Keys and ns.Keys.waiting(id) then
      for _, r in ipairs(routes) do if r.keyRoute then ns.Keys.choose(res, evaluateRoute(r, id, loc).arcs, id) end end
    end
  end
  local run = res.focus and ns.char.ui.run
  if run and run.again and run.arc == res.focus.key then going = nil; return res end -- (your group stands at the door: nothing comes before another run)
  if ns.Training then ns.Training.put(res) end -- the way to your trainer, once you said yes to it
  leaving(res, id, loc)
  atHand(res, id, loc)
  atWork(res, id, loc)
  pickUp(res, id, loc)
  local st = res.leaving and res.step -- (what a full log could let go: by where that has turned to)
  if st and (res.spare or st.a == "accept" and N.logRoom() <= 0 and stateOf(st.qk) == "none") then toDrop(res, id) end
  if ns.Supply then ns.Supply.put(res, loc) end -- what the next five quests want, while you are in a capital
  if ns.Hearth and not res.shopping then ns.Hearth.put(res, loc) end -- the innkeeper beside you, where a home saves you more than the one you have
  if ns.Flights and not (res.shopping or res.homing) then ns.Flights.put(res, loc) end -- a flight master whose path you lack, before whatever comes next
  together(res, id)
  folk(res, id, loc)
  return res
end

-- How a route stands: every arc of yours in route order (arcs), with its open steps, how many steps it has and how many
-- are behind you, and the level its next held step opens at; line: "main" for the story's, "side", or nil for the chain you
-- follow. It doesn't depend on what the story points at, so one reading serves every question of an answer (memory).
local reading
local function inReach(a, L) return a.started or not a.arc.lo or a.arc.lo <= L + 2 end
-- zone: your own choice of zone, if any. An arc there with an open step is picked before anything else, a side
-- arc of that zone included; res.zoned says the choice took. res.arcs: every arc of yours in route order, with
-- its open steps, how many steps it has and how many are behind you, and the level its next held step opens at.
-- now: what the story pointed at last ({ key, arc, zone }: compute, below), or only the zone to look in first. The answer
-- says how near to it the pick has stayed (res.stays, 1 to 5; nil: by the old rules). Without it: the old rules alone.
local function read(route, id, loc)
  local L = id.level
  local steps, done = routeStates(route, id, loc)
  local skipped = ns.char and ns.char.ui.skipped or {}
  local extras = not (ns.db and ns.db.settings.storyExtras == false)
  local room = N.logRoom()
  local noRoom -- quests a full log keeps you from taking where you stand (st.with)
  local drops -- accept steps that wait for an item to drop (Drops.lua)
  local doneCount, total, outleveled = 0, 0, 0
  local arcs, arcOrder = {}, {}
  local holdLevel, holdBy
  local dead = {} -- quests that were outleveled before you did them
  local arc
  local taking = {} -- by quest: the step that takes it, while it isn't taken (false: it is)
  local scarce = {} -- the quests whose work waits for a drop that is too rare (st.rare)
  local shut, past = {}, {} -- the quests the game doesn't offer yet ("never": nor will it, as far as your chapters lead); those behind you
  local ahead = ns.char and ns.char.ui.ahead or {} -- the quests taken along before their chapter's turn came (pickUp)
  for i = 1, #steps do
    local st = steps[i]
    arc = st.arc
    local mine = lifted[arc.key] or false -- the chain you follow
    local all = mine == true -- (not a dungeon you said Yes to: lifted, above)
    if extras or not st.opt or mine then
      total = total + 1
      local a = arcs[st.arc]
      if not a then
        a = { arc = st.arc, open = {}, started = false, total = 0, done = 0 }
        arcs[st.arc] = a; arcOrder[#arcOrder + 1] = a
      end
      a.total = a.total + 1
      local act, qk, isDone, skip = st.a, st.qk, done[i], skipped[st.key] -- (read often below)
      local gate = N.levelGate(st, L)
      st.wall = nil
      st.indoors = not isDone and gate ~= "outleveled" and indoors(st, id) or nil
      if gate == "ok" and not isDone and not st.indoors and not (st.drop and ns.Drops and ns.Drops.has(st.dropk)) then
        local at, by = N.wall(st)
        if at then gate, st.holdAt, st.wall = "later", at, by end
      end
      -- The chain you follow isn't held for your level, nor left behind for it: you asked for it now. st.early is
      -- the level the guide would have waited for, st.late says it has gone grey, so the tracker can tell.
      st.early, st.late, st.shy = nil, nil, nil
      -- (but what the game itself doesn't offer at your level nobody can take: it waits, and the chain goes on with its other steps. Until 2.27.0
      -- the arrow led there all the same, at level 39 through Azshara and Winterspring for a quest that opens at 47)
      if all and gate == "later" and act == "accept" and stepState(st) == "none" and L < (st.least or least(st)) then st.shy, st.holdAt = true, st.least
      elseif mine and gate == "later" and (all or not (st.holdAt or route.keyRoute)) then gate, st.early = "ok", st.holdAt or ((st.qlevel or L) - 2)
      elseif all and gate == "outleveled" then gate, st.late = "ok", true end
      -- A later part of a same-named chain (st.of) goes the way of the part before it: the game doesn't offer it
      -- once that one was left behind as grey.
      if all then -- (nothing of a followed chain is left behind)
      elseif not isDone and gate ~= "outleveled" then
        if st.ofk and dead[st.ofk] then gate = "outleveled" end
      elseif not isDone and qk then
        dead[qk] = true
      end
      -- (a quest can stand in several chapters, a dungeon's quest in two dungeons: skipped in one of them it is still there for the other, whose own
      -- pickup decides. Until 2.27.0 a Yes to the second one's question led nowhere, and the question was back at once)
      if act == "accept" and qk and shut[qk] and not skip then shut[qk] = nil end
      -- st.after: the quest this step's quest is offered after. Until that one is done the step waits, unless
      -- you hold its quest already; the arc goes on with what comes after it (a zone's errands don't depend on
      -- each other). A chain that waits as a whole carries after on its arc instead.
      if gate == "ok" and not isDone and st.afterk and not afterDone(st)
        and (not qk or stepState(st) == "none") then
        gate = "wait"
        if act == "accept" and qk and not mine and type(st.afterk) == "number" and not takes(st.afterk, id) then shut[qk] = "never" end
      end
      -- What the game surely doesn't offer yet waits the same way, by ForeverDB's links, however little else there is to do. (A chain of the story
      -- that you follow says what it waits for, and leads there: openUpTo. So does a dungeon's: Runs.lua, R.left.)
      if isDone and act == "turnin" then -- (behind you by the spell it teaches, too; not a lead-in nobody took, nor what you only ticked off)
        past[qk] = stepState(st) == "done" or not (st.leadIn or ns.char and ns.char.manualDone[st.key]) or nil
      elseif gate == "ok" and act == "accept" and qk and not isDone and (not mine or route.dungeonRoute) and stepState(st) == "none" then
        local k, never = lacking(st, id, shut, past)
        if k then gate, shut[qk] = "wait", never and "never" or true end
      end
      if skip and act == "accept" and qk and not isDone and stepState(st) == "none" then shut[qk] = "never" end -- (what follows it isn't offered either)
      -- st.with: a quest taken on the same visit as another one, if your log has room for it; otherwise it waits
      -- until that other quest is handed in and brings you back.
      if gate == "ok" and not isDone and st.withk and stateOf(qk) == "none" then
        local s = stateOf(st.withk)
        if s == "active" or s == "ready" then
          local here = not (ns.Travel and ns.Travel.sameplace) or ns.Travel.sameplace(st, loc)
          if not here or room <= 0 then
            gate = "wait"
            if here and not skip then noRoom = noRoom or {}; noRoom[#noRoom + 1] = st end
          end
        end
      end
      -- arc.carried: hand-ins for quests taken elsewhere (dungeon quests). Each counts only while you hold it, and
      -- is asked for once the quest is complete.
      if arc and arc.carried and not isDone and qk then
        local s = stateOf(qk)
        if s == "none" then total = total - 1; a.total = a.total - 1 end
        if s == "none" or (s == "active" and act == "turnin") then gate = "wait" end
      end
      -- the dungeon chapters (Runs.lua): their quests don't wait for one another. What is done inside waits until
      -- you hold the quest, a hand-in until it is complete; one with nothing to do for it only until you hold it.
      if route.dungeonRoute and not isDone and qk and gate ~= "outleveled" and act ~= "accept" then
        local s = stepState(st)
        if s == "none" or (act == "turnin" and st.worked and s ~= "ready") then gate = "wait" end
      end
      -- A quest that starts from a drop waits, with all its steps, until the item is in your bags: nothing here
      -- asks you to farm for it. (The chain you follow does lead to the enemy.) The later parts of its chain wait
      -- with it: the notes of the same name (st.of) and, if the drop opens the rest of the arc, all that follows.
      st.fromDrop = nil
      local drop = route.drops and (route.drops[qk or false] or route.drops[st.ofk or false])
      if (drop or a.shut) and not all and gate ~= "outleveled" and not isDone and not skip
        and (not qk or stepState(st) == "none") and (a.shut or (not skipped[drop.key]
        and stateOf(drop.qk) == "none" and not (ns.Drops and ns.Drops.has(drop.dropk)))) then
        if st == drop then
          if gate == "ok" then drops = drops or {}; drops[#drops + 1] = st end
          if st.opens then a.shut = true end
        end
        gate, st.fromDrop = "wait", true
        total = total - 1; a.total = a.total - 1; a.dropwait = (a.dropwait or 0) + 1
      end
      -- What drops so rarely that nobody should stay for it ("Where's the Key?", "the drop rate is too low", the owner, 2026-12-28): the quest is
      -- there to be taken along (st.rare), its work is never asked for, and it is handed in when it is complete all the same.
      -- (nor does the arrow lead to who takes it before that)
      -- The same for what no place has (st.nowhere): things a craftsman makes, things you buy, things found all over a zone. "8 Solid Sharpening
      -- Stones: blacksmiths make them" had the line, and the arrow, with nowhere to go, led to the next quest of the chapter, which the game
      -- didn't offer yet (the owner, 2026-12-29). The tracker names them while you are in a town (N.wanting).
      if gate == "ok" and not isDone and ((st.rare or st.nowhere) and act == "do"
        or act == "turnin" and scarce[qk or false] and stateOf(qk) == "active") then
        gate, st.fromDrop = "wait", true
        if act == "do" then scarce[qk] = true end
        if not skip then total = total - 1; a.total = a.total - 1 end -- (not counted, so the chapter can come to its end without it)
      end
      if st.indoors and gate ~= "outleveled" then gate, st.holdAt = "wait", nil end -- (its dungeon's own chapter leads there: indoors, above)
      -- What is asked for a quest you don't hold goes the way of the step that takes it: held and skipped with it, and
      -- waiting for it when another chapter takes it. (The dungeon chapters and the carried hand-ins: above.)
      local gone = skip
      -- (a quest you skipped a later step of, and that is out of your log again, isn't offered a second time)
      if not gone and act == "accept" and not isDone and givenUp()[qk] then gone = N.cut(qk, "none", id, st.arc) end
      -- (nor is it handed in unfinished: with its work skipped, its hand-in is too, until the quest is complete all the same)
      if not gone and act == "turnin" and not isDone and not route.dungeonRoute and givenUp()[qk] and stateOf(qk) == "active" then
        gone = select(2, stepOf(qk, "active", id, st.arc)) or nil
      end
      st.takeIn = nil
      if qk and not route.dungeonRoute then
        local t = taking[qk]
        if act == "accept" then
          if isDone then taking[qk] = false
          elseif t == nil or (t and t.gate ~= "ok") then taking[qk] = { st = st, gate = gone and "skipped" or gate } end
        elseif t and not isDone and not gone and gate ~= "outleveled" and not (arc and arc.carried) and stepState(st) == "none" then
          local other = t.st.arc ~= st.arc
          if other and mine then gate, st.takeIn = "wait", t.st -- the chain you follow leads to that chapter first
          elseif t.gate == "skipped" then gone = true
          elseif t.gate ~= "ok" then gate, st.holdAt = t.gate, t.st.holdAt
          elseif other then gate = "wait" end
        end
      end
      -- (what comes after a quest that no chapter of yours takes isn't counted: Crossroads Conscription is for who comes by way of Durotar)
      if gate == "wait" and shut[qk or false] == "never" and not isDone and not gone and not st.fromDrop and not arc.carried then
        total = total - 1; a.total = a.total - 1
      end
      st.gate = gate
      if isDone or gone then
        doneCount = doneCount + 1; a.done = a.done + 1
        if isDone and not (st.leadIn or st.path or st.home or ahead[qk or false]) then a.started = true end -- a skipped lead-in isn't a start, nor is a flight path you have
      elseif gate == "outleveled" then
        doneCount = doneCount + 1; outleveled = outleveled + 1; a.done = a.done + 1
      elseif gate == "later" then
        -- becomes yellow at quest level - 2 (or is offered at st.min)
        local need = st.holdAt or ((st.qlevel or L) - 2)
        if not holdLevel or need < holdLevel then holdLevel, holdBy = need, st.wall end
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
      a.ready = a.can -- (settled by evaluateRoute, once the story's arc is known)
      a.line = "side"
    else
      a.line = "main"
    end
  end
  -- a.now: work there today. An arc you haven't started counts once its levels are in reach, so a travel note
  -- at the head of a zone ten levels up is not "a step open". The zone list and a chosen zone go by it.
  for _, a in ipairs(arcOrder) do
    if a.line then a.now = (a.line == "side" and a.can or a.line == "main" and #a.open > 0) and inReach(a, L) or false end
  end
  local early, hold = {}, {} -- (two marks on the steps that others change in between)
  for i = 1, #steps do local st = steps[i]; early[i], hold[i] = st.early, st.holdAt end
  return { id = id, loc = loc, arcs = arcOrder, done = doneCount, total = total, outleveled = outleveled, holdLevel = holdLevel, holdBy = holdBy,
    noRoom = noRoom, drops = drops, steps = steps, early = early, hold = hold }
end
reading = function(route, id, loc)
  local r = memory and memory.route[route]
  if r and r.id == id and r.loc == loc then
    for i = 1, #r.steps do local st = r.steps[i]; st.early, st.holdAt = r.early[i], r.hold[i] end
    return r
  end
  r = read(route, id, loc)
  if memory then memory.route[route] = r end
  return r
end
evaluateRoute = function(route, id, loc, zone, now)
  local L, room = id.level, N.logRoom()
  local r = reading(route, id, loc)
  local arcOrder, main, sides = {}, {}, {}
  for i, a0 in ipairs(r.arcs) do
    local a = {}
    for k, v in pairs(a0) do a[k] = v end -- (each answer has its own: what is ready differs)
    arcOrder[i] = a
    if a.line == "main" then main[#main + 1] = a elseif a.line == "side" then sides[#sides + 1] = a end
  end
  -- choose the arc: in the zone you chose; else one you've started; else one in your race's home country
  -- (arc.home is a race filter, so a Night Elf starts the 10-20s in Darkshore, not Westfall); else the next
  -- green or yellow arc
  local pick, zoned
  local function fits(a) return #a.open > 0 and (a.open[1].diff == "green" or (a.open[1].qlevel or 0) <= L) end
  -- The target stays, and a zone is finished before the way leads on (the owner, 2026-12-26: "We must avoid it", of being
  -- sent out of a zone and back to it). 1: the step the story pointed at last, until it is done, skipped or no longer
  -- possible. Then whatever can be done in the same zone: 2: in its own chapter, 3: in one you have begun (also a zone's
  -- side chapter), 4: in one you have not, whose first step is there; then in one that only begins elsewhere. 5: the same
  -- chapter where it goes on. Only then the rules below.
  local first, stays, brief
  if now then
    -- (while a dungeon you said Yes to has the line, a full log doesn't cost the story its place: the hand-ins make room.
    -- While that dungeon waits for room itself, the story takes nothing more either: Runs.lua, R.order)
    local room = room
    if lifted[ns.char and ns.char.ui.focus or false] == "asked" then room = (ns.char.ui.run or {}).waits and 0 or 1 end
    local function can(st)
      if st.a == "go" then return true end
      local s = st.qk and stepState(st)
      if st.a == "accept" then return s == "none" and room > 0 and (not st.drop or (ns.Drops and ns.Drops.has(st.dropk)) or false) end
      return (st.a == "do" and s == "active") or (st.a == "turnin" and s == "ready")
    end
    local function ours(a) return not zone or a.arc.zone == zone end
    local function here(st, a) return zoneOf(st) == now.zone and can(st) and (st.a ~= "accept" or onOffer(st, id)) end
    local function look(a, rank)
      if pick or not ours(a) then return end
      for _, st in ipairs(a.open) do if here(st, a) then pick, first, stays = a, st, rank; return end end
    end
    local was
    for _, a in ipairs(main) do if a.arc.key == now.arc then was = a; break end end
    if not was then for _, a in ipairs(sides) do if a.arc.key == now.arc and a.can then was = a; break end end end
    -- (an item in your bags that starts a quest: one click, and then back to the step kept)
    for _, a in ipairs(main) do
      local st = a.open[1]
      if st and st.drop and ours(a) and can(st) and not now.only then pick, first, stays, brief = a, st, 1, true; break end
    end
    if was and not pick then
      for _, st in ipairs(was.open) do if st.key == now.key then if can(st) then pick, first, stays = was, st, 1 end break end end
      look(was, 2)
    end
    if not now.only then
      for _, a in ipairs(main) do if a ~= was and a.started then look(a, 3) end end
      for _, a in ipairs(sides) do
        if a.can and a.started and not a.arc.class and not route.dungeonRoute and not route.classRoute then look(a, 3) end
      end
      -- (4 only with a step kept: where nothing is, your race's own country comes first, as ever)
      for pass = 1, now.key and 2 or 0 do -- (one that suits your level before one that is yellow)
        for _, a in ipairs(main) do
          local st = a.open[1]
          if not pick and a ~= was and not a.started and st and ours(a) and inReach(a, L) and (pass == 2 or fits(a)) and here(st, a) then
            pick, first, stays = a, st, 4
          end
        end
      end
      if now.key then for _, a in ipairs(main) do if a ~= was and not a.started and inReach(a, L) then look(a, 4) end end end
      if now.sides then for _, a in ipairs(sides) do if a.now and not a.arc.class then look(a, 4) end end end -- (the zone you chose: answer)
      -- 4.5: the zone is done. What is in your log just over its border, on this zone's map though the game counts the spot as
      -- the next zone, comes before the way leads on, with whatever else your log has there. Not where that zone has new work
      -- for you as well: it will be done with that.
      if not pick and now.key and now.zone then
        local list, near, busy = {}, {}, {}
        local function sift(a)
          for i, st in ipairs(a.open) do
            local z = st.zone or a.arc.zone or ""
            if st.a == "accept" then
              if (a.started or i == 1) and can(st) and onOffer(st, id) then busy[z] = true end
            elseif st.a ~= "go" and can(st) then
              list[#list + 1] = { a, st, z }
              near[z] = near[z] or onMap(st, now.zone)
            end
          end
        end
        for _, a in ipairs(main) do if ours(a) and inReach(a, L) then sift(a) end end
        for _, a in ipairs(sides) do
          if ours(a) and a.can and a.started and not a.arc.class and not route.dungeonRoute and not route.classRoute then sift(a) end
        end
        for pass = 1, 2 do -- (the same chapter's first)
          for _, e in ipairs(list) do
            if not pick and (pass == 2 or e[1] == was) and near[e[3]] and not busy[e[3]] then pick, first, stays = e[1], e[2], 4.5 end
          end
        end
      end
    end
    if not pick and was and not was.arc.side and #was.open > 0 and ours(was) and (was.started or fits(was)) then
      pick, stays = was, 5
      for _, st in ipairs(was.open) do -- (past a quest the game wouldn't offer yet)
        if can(st) and (st.a ~= "accept" or onOffer(st, id)) then first = st; break end
      end
    end
    if now.only and not first then return nil end -- (only this chapter was asked for, and it has nothing you could do now)
    if not first and room <= 0 and now.key then -- the log is full: no pickup, but something that is in it, wherever that is
      for _, l in ipairs({ main, sides }) do
        for _, a in ipairs(l) do
          if not first and (l == main or a.can and a.started) and ours(a) then
            for _, st in ipairs(a.open) do if st.a ~= "accept" and st.a ~= "go" and can(st) then pick, first, stays = a, st, 5; break end end
          end
        end
      end
    end
    zoned = pick ~= nil and zone ~= nil and pick.arc.zone == zone
  end
  if zone and not pick then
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
  elseif pick.arc.side and first then -- (a side chapter you have begun, kept: is it still all there is?)
    sideFill = true
    for _, a in ipairs(main) do if #a.open > 0 then sideFill = nil; break end end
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
    cur = first or pick.open[1]
    for _, st in ipairs(pick.open) do if st ~= cur and #upcoming < 4 then upcoming[#upcoming + 1] = st end end
    for _, a in ipairs(main) do
      if a ~= pick then for _, st in ipairs(a.open) do if #upcoming < 4 then upcoming[#upcoming + 1] = st end end end
    end
  end
  return { route = route, step = cur, side = side, upcoming = upcoming, done = r.done, total = r.total, id = id,
    outleveled = r.outleveled, holdLevel = (not cur) and r.holdLevel or nil, nextHold = r.holdLevel, holdBy = r.holdBy, arcs = arcOrder, zoned = zoned,
    stays = stays, brief = brief, sideFill = sideFill, sideHere = sideHere, sideStarted = sideStarted, noRoom = r.noRoom, drops = r.drops }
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
  N.hand = N.hand + 1
  ns.char.ui.skipped = ns.char.ui.skipped or {}
  for _, st in ipairs(arc.steps) do ns.char.ui.skipped[st.key] = true end
  mine()
end

-- bringing a skipped chain back
function N.unskipArc(arc)
  local skipped = arc and ns.char and ns.char.ui.skipped
  if not skipped then return end
  for _, st in ipairs(arc.steps) do skipped[st.key] = nil end
  mine()
end
-- The tracker's menu. A zone of your own choice stays until you choose again (nil: the guide picks). It is kept by
-- its number.
function N.setZone(zone)
  if not ns.char then return end
  N.hand = N.hand + 1
  local ui = ns.char.ui
  if zone and not ui.zone then ui.before = ui.now end -- (where the story was: back there when the guide picks again)
  ui.now = nil
  if not zone then ui.now, ui.before = ui.before, nil end
  ui.zone = zone and ns.Zones.key(zone) or nil
  mine()
end
-- A chain or chapter to follow before anything else (nil: the story has the line again). One you had skipped is
-- back with it.
-- asked: a dungeon, by your Yes to the guide's question (Runs.lua). One you stop following isn't asked about again today.
-- between: a question's Yes, and what you were following comes back once this is over (ui.ride; a key's quests do so by themselves: Runs.lua, R.follow)
function N.focusArc(arc, asked, between)
  if not ns.char then return end
  N.hand = N.hand + 1
  local ui = ns.char.ui
  local was, run, ride = ui.focus and arcByKey[ui.focus], ui.run, ui.ride
  if ns.Runs then ns.Runs.follow(arc, asked, was) end
  ui.focus, ui.ride = arc and arc.key or nil, nil
  if between and arc and was and was ~= arc and not (ui.run and ui.run.back) then ui.ride = { arc = arc.key, was = was.key, run = run, ride = ride } end
  local skipped = arc and ui.skipped
  if skipped then
    local all = true
    for _, st in ipairs(arc.steps) do if not skipped[st.key] then all = false; break end end
    if all then for _, st in ipairs(arc.steps) do skipped[st.key] = nil end end
  end
  mine()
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
    if routeOpen(r, id) and kind == (r.sideRoute and "class" or r.dungeonRoute and "dungeon" or r.keyRoute and "key" or "story") then order[#order + 1] = r end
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
function N.keyChains() return chains("key") end

-- a mark made by hand is remembered in order, so Undo takes back the last one made, whatever line it was on
local function noteMark(key)
  local ui = ns.char.ui
  ui.marks = ui.marks or {}
  ui.marks[#ui.marks + 1] = key
  while #ui.marks > 40 do table.remove(ui.marks, 1) end
end
-- (a quest taken along, work near you, a hand-in beside you: with Undo the story stays where it is, as with "let go" below)
local function aside(st) return last and last.leaving and last.step == st and "let go\n" or "" end
-- (st.marks: a shop's goods, each for its quest, in one Undo; the shop itself keeps no mark: Supply.lua)
function N.markDone(st)
  if not (st and ns.char) then return end
  local mark = st.marks and table.concat(st.marks, "\n") or aside(st) .. st.key
  for _, k in ipairs(st.marks or { st.key }) do ns.char.manualDone[k] = true end
  noteMark(mark)
  mine()
end
-- A quest let go by your own tick (Tidy.lua) that a chapter would still offer: its pick-up counts as skipped. Undo brings it back, and once
-- you take it again yourself the guide goes on with it.
function N.passOver(id)
  local k = id and known[id] and canonOf(id)
  if not (k and ns.char) then return end
  local skipped, mark = ns.char.ui.skipped or {}, "let go"
  ns.char.ui.skipped = skipped
  for _, b in ipairs(questIn[k] or {}) do
    for _, st in ipairs(b.steps) do
      if st.qk == k and st.a == "accept" and not skipped[st.key] then skipped[st.key] = true; mark = mark .. "\n" .. st.key end
    end
  end
  if mark ~= "let go" then noteMark(mark) end -- (one Undo for all its chapters)
end
function N.skip(st)
  if st and ns.char then
    N.hand = N.hand + 1
    local skipped, mark = ns.char.ui.skipped or {}, st.marks and table.concat(st.marks, "\n") or aside(st) .. st.key
    ns.char.ui.skipped = skipped
    if skipped[st.key] and st.a == "turnin" then mark = "again:" .. st.key; skipped[mark] = true end -- (led there all the same, for a full log: handIns)
    for _, k in ipairs(st.marks or { st.key }) do skipped[k] = true end
    if st.path and st.pathId then skipped["flight:" .. st.pathId] = true; mark = mark .. "\nflight:" .. st.pathId end -- (nor by the way: Flights.lua)
    noteMark(mark)
    mine()
  end
end
-- the story goes back to a step of its own (one that is no longer marked or skipped)
local function backTo(k)
  for _, r in ipairs(routes) do
    for _, arc in ipairs(r.arcs) do
      for _, st in ipairs(arc.steps) do
        if st.key == k then
          if not (arc.side or r.sideRoute or r.dungeonRoute) then ns.char.ui.now = { key = k, arc = arc.key, zone = st.zone or arc.zone, route = r.id, chosen = ns.char.ui.route } end
          return
        end
      end
    end
  end
end
function N.undo()
  -- un-mark the most recent manual mark or skip
  local c = ns.char
  if not c then return end
  N.hand = N.hand + 1
  local marks = c.ui.marks
  while marks and #marks > 0 do
    local k, any = table.remove(marks), false
    for one in k:gmatch("[^\n]+") do
      if c.manualDone[one] or (c.ui.skipped and c.ui.skipped[one]) then
        c.manualDone[one] = nil
        if c.ui.skipped then c.ui.skipped[one] = nil end
        any = true
      end
    end
    if any then
      backTo(k:match("^[^\n]+")) -- (a quest you had let go is only on offer again: the story stays where it is)
      offer, offered = k:match("^let go\n([^\n]+)"), N.hand -- (and it has the line again, if it had it)
      mine()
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
      backTo(k)
      mine()
      return true
    end
  end
end

-- Where a step is: collected in-game data first (real NPC spots), the route's data otherwise. Of a quest with
-- several parts, some of them finished: where the next one is done (Assist.lua).
local function placeOf(st)
  if st.drop and ns.Drops and ns.Drops.has(st.dropk) then return { use = st.drop } end -- it is in your bags
  local front = st.front and ns.Runs and ns.Runs.spot(st) -- (behind a dungeon's way in: Runs.lua)
  if front then return front end
  local tool = st.a == "do" and ns.Tools and ns.Tools.place(st) -- (a key or a tool first, then where it is used: Tools.lua)
  if tool then return tool end
  local part = ns.Assist and ns.Assist.part(st)
  if part then return part end
  local c = ns.Collector and ns.Collector.placeFor(st)
  if c then return { npc = c.npc or st.npc, zone = c.zone, x = c.x, y = c.y, real = true } end
  if not st.x and not st.nowhere and (st.a == "do" or st.a == "turnin") then
    local m = ns.Assist and ns.Assist.marked(st) -- (where the game itself marks the quest on your map)
    if m then return m end
  end
  return { npc = st.npc, npcId = st.npcId, zone = st.zone, x = st.x, y = st.y }
end
function N.place(st)
  if not st then return nil end
  local fell = ns.char and ns.char.ui.fell
  if fell and fell.at and fell.key == st.key and down() then -- (dead: where it was as you fell, whatever part your group finishes meanwhile)
    local p = {}
    for k, v in pairs(fell.at) do p[k] = v end
    p.zone = p.zone and ns.Zones.name(p.zone)
    return p
  end
  local p = placeOf(st)
  local under, zone, x, y = st.under and p.x and true or nil, p.zone, p.x, p.y -- (in a cave: Caves.lua)
  if not under and not p.open and ns.Caves then
    local cave, z, cx, cy = ns.Caves.mark(st, p)
    if cave then under, zone, x, y = cave, z, cx, cy end
  end
  if under then p = { npc = p.npc, npcId = p.npcId, zone = zone, x = x, y = y, real = p.real, under = under } end
  return p
end
-- Could a step be done right now: a quest the game offers, work whose quest you hold, a hand-in that is complete? (For the arrow, where the step
-- in hand has no place: Windows.lua.)
function N.possible(st)
  if not st.qk then return st.a == "go" or st.a == "note" end
  local s = stepState(st)
  if st.a == "accept" then return s == "none" and N.logRoom() > 0 and not st.drop and onOffer(st, ns.identity()) end
  return st.a == "do" and s == "active" or st.a == "turnin" and s == "ready"
end
-- the work of your log's quests that no place has (st.nowhere): what they want is made, bought or found by the way
function N.wanting(id)
  local out = {}
  for _, q in ipairs(N.log or {}) do
    local k = q.id and known[q.id] and canonOf(q.id)
    if k and stateOf(k) == "active" then
      local hit
      for _, b in ipairs(questIn[k] or {}) do
        for _, st in ipairs(b.steps) do if not hit and st.nowhere and st.qk == k and st.a == "do" and N.applies(st, id) then hit = st end end
      end
      out[#out + 1] = hit
    end
  end
  return out
end

-- You've walked to a travel step: it's done now, not at the next quest event. Travel.lua calls this about once
-- a second with your position; it only looks at the steps on show.
local function arrivedAt(st, loc)
  return st and st.a == "go" and not st.done and stepDone(st, loc)
end
local alive
function N.arrive(loc)
  if alive() then return true end
  local res = last
  if dirty or not res or not loc then return false end
  if arrivedAt(res.step, loc) or arrivedAt(res.side, loc) or arrivedAt(res.classSide, loc) or arrivedAt(res.story, loc) then
    ns.fire("CE_NAV")
    return true
  end
  if ns.Runs and ns.Runs.moved(res, loc) or res.onWings and not onWings() or ns.Areas and ns.Areas.turned(res.step, loc) then ns.fire("CE_NAV"); return true end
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
  if ns.Caves and ns.Caves.entrance then st = ns.Caves.entrance(st, ns.Travel and ns.Travel.map.quick()) or st end -- (and for one in a cave or mine)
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
    for i = 1, GetNumAvailableQuests() do
      local id = N.offeredId(i)
      if N.learnLevel(id or GetAvailableTitle(i), GetAvailableLevel(i)) then news = true end
    end
  end
  if news then ns.fire("CE_NAV") end
end)

-- You die: where, and what you were at (whereFell, above). soul: you are a ghost already and nobody saw it, so only the step is known.
function N.fell(soul)
  local ui = ns.char and ns.char.ui
  if not ui then return end
  local Z, st, was = ns.Zones, last and last.step, ui.fell
  local f = soul and {} or ns.readLocation()
  f.zone, f.realZone, f.subzone = f.zone and Z.key(f.zone), f.realZone and Z.key(f.realZone), nil
  f.key = st and st.key or was and was.key
  if not soul then
    if ns.Collector and ns.Collector.dungeonName then f.inst = select(2, ns.Collector.dungeonName()) end
    local here = ns.Caves and ns.Travel and ns.Travel.map.quick()
    local cave = here and ns.Caves.below(here)
    f.under = here and select(2, ns.Caves.at(here)) or cave and cave.name or nil
    ui.fell = nil
    f.at = saved(N.place(st))
  end
  ui.fell = f
  ns.fire("CE_PROGRESS")
end
-- alive again: the guide looks at everything afresh from where you stand
alive = function()
  local ui = ns.char and ns.char.ui
  if not (ui and ui.fell) or down() then return false end
  ui.fell, handed = nil, nil
  ns.fire("CE_NAV")
  return true
end
ns.on("PLAYER_DEAD", function() N.fell() end)
ns.on("PLAYER_ALIVE", function() if ns.char and ns.char.ui.fell and not alive() then ns.fire("CE_PROGRESS") end end) -- (or your spirit was released: the arrow turns to your corpse)
ns.on("PLAYER_UNGHOST", function() alive() end)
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
  logSeen = true
  local sig = signature(log)
  if sig == lastSig then return end
  lastSig = sig
  handed = log
  ns.fire("CE_NAV")
end)
