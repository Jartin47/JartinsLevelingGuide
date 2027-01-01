-- Tools.lua: a key or a tool is got in one place and used in another (ToolsData.lua has the quests). While it isn't in your bags, the arrow, the box and
-- Active Targets are about getting it ("Loot Hexx's Key from Vile Priestess Hexx"); once it is, about using it ("Open Sharpbeak's Cage with Hexx's Key").
-- Your bags and the quest log say which: nobody clicks on Done.
-- What is used up by using it (the carcass that brings Ishamuhale) is gone from the bags while its quest isn't done yet. So where everything was there, and
-- something is missing now that you stand at the place, it has been used: the arrow stays, for as long as you do, HOLD seconds at most.
local _, ns = ...
local To = {}
ns.Tools = To
local N = ns.Nav
local NEAR, HOLD, LOOK, KEEP = 150, 300, 5, 40 -- yards, seconds, seconds between two looks while something has been used, yards
local ELSEWHERE, FINDS = 60, 3 -- yards, and how many finds it takes for a part that is counted (To.place)
local AT, WAIT = 40, 20 -- yards to be at one of several places, seconds without anything until the next one has its turn

local function count(id)
  local f = C_Item and C_Item.GetItemCount or GetItemCount
  local ok, n = pcall(f or error, id)
  return ok and tonumber(ns.plain(n)) or 0
end
local function holds(id) -- is that quest in your log
  for _, q in ipairs(N.log or ns.readQuestLog()) do if q.id == id then return true end end
  return false
end
local stock = {} -- quest id -> what a stage with till collects: true: enough was there, false: it ran out
local function has(s, q, objs)
  if s.quest then return holds(s.quest) or count(s.or_) > 0 end
  if s.line then for _, o in ipairs(objs) do if o.done and N.norm(o.text):find(s.line, 1, true) then return true end end end
  local n = count(s.get)
  if s.till then -- (used up bit by bit: with enough once, you go on until nothing is left; after a login one part that is done says you had enough)
    if n >= s.n then stock[q.id] = true elseif n == 0 then stock[q.id] = false end
    if stock[q.id] ~= nil then return stock[q.id] end
    for _, o in ipairs(objs) do if o.done and N.norm(o.text):find(s.till, 1, true) then return true end end
    return false
  end
  if n >= (s.n or 1) then return true end
  for _, id in ipairs(s.into or {}) do if count(id) > 0 then return true end end
  return false
end
-- where a stage is done. With several places (spots) the one that is the shortest way on to what comes after (to); it stays that one unless another
-- is KEEP yards better. What can be at any of them (a mana rift) isn't always at the one you come to: after WAIT seconds there with no fight, and
-- nothing new in your bags, the arrow goes on to the next, and comes back only when it has been to all of them (watch).
local picked, tried, stood, eyes = {}, {}, {}, {}
local function spot(s, i) return ns.Travel.place({ zone = s.zone, x = s.spots[i][1], y = s.spots[i][2] }) end
local function watch(s) -- are you still at that place; has its time run out
  local here, i = ns.Travel.map.quick(), picked[s]
  local yd = i and here and here.x and ns.Roads.yards(here, spot(s, i))
  if not yd or yd > AT or N.down() then stood[s] = nil; return yd and yd <= AT end
  local n, was = s.get and count(s.get) or 0, stood[s]
  if not was or was.i ~= i or was.n ~= n or UnitAffectingCombat and ns.plain(UnitAffectingCombat("player")) then stood[s] = { i = i, n = n, t = GetTime() }; return true end
  if GetTime() - was.t < WAIT then return true end
  local t, left = tried[s] or {}, false
  t[i] = true
  for k in ipairs(s.spots) do left = left or not t[k] end
  tried[s], stood[s], picked[s] = left and t or { [i] = true }, nil, nil
  return false, true
end
local function eye(s)
  if eyes[s] then return end
  eyes[s] = true
  ns.after(LOOK, function()
    eyes[s] = nil
    local ok, near, over = pcall(watch, s)
    if not ok then ns.fail("tools", near) elseif over then ns.fire("CE_NAV") elseif near then eye(s) end
  end)
end
local spotIn
local function spotOf(s, q)
  if not s.spots then return spotIn(s, q, ns.QuestTools[q.id]) end
  local T, R = ns.Travel, ns.Roads
  local here = T and R and T.map.quick()
  local to, best, cost, near = T and T.place({ zone = s.zone, x = s.to[1], y = s.to[2] }), nil, nil, nil
  for i in ipairs(here and here.x and s.spots or {}) do
    local off = not (tried[s] and tried[s][i]) and R.yards(here, spot(s, i))
    local yd = off and off + (R.yards(spot(s, i), to) or 0) - (picked[s] == i and KEEP or 0)
    if yd and (not cost or yd < cost) then best, cost, near = i, yd, off <= AT end
  end
  if best then picked[s] = best end
  if near then eye(s) end
  local p = s.spots[picked[s] or 1]
  return p[1], p[2]
end
-- Most places here are the old game's (classic-db), and Forever has moved some. So where the quest log counted this very part for a character of this
-- copy somewhere else, that is the place: more than ELSEWHERE yards off in the same zone (less is where you stood to shoot or to loot), seen once, or
-- FINDS times for a part with a count. Not what other copies say, and never over the owner's own readings (owner) or where there are several places. The
-- log counts only the end of a quest, and a stage with a line of its own: of the others nothing is known. And where something is left to do once the tool was
-- used (after: a kill and a loot, somewhere near), or another place could count as well (keep), what the log counted says nothing about the tool's place.
function spotIn(s, q, row)
  local C, T, R = ns.Collector, ns.Travel, ns.Roads
  if s.owner or s.after or s.keep or s.spots or not (s.x and q and C and T and R) or not s.line and (s.get or s.quest) then return s.x, s.y end
  local objs, part = ns.Assist and ns.Assist.parts(q) or {}, nil
  local word = s.line or row.part
  for i, o in ipairs(objs) do if word and N.norm(o.text):find(word, 1, true) or not word and #objs == 1 then part = i; break end end
  if not part then return s.x, s.y end
  local p, n = C.mine(q.id, part, s.zone)
  if not p or n < ((tonumber(objs[part].need) or 1) > 1 and FINDS or 1) then return s.x, s.y end
  local yd = R.yards(T.place({ zone = s.zone, x = s.x, y = s.y }), T.place({ zone = s.zone, x = p.x, y = p.y }))
  if yd and yd > ELSEWHERE then return p.x, p.y end
  return s.x, s.y
end
-- how far you are from a stage's place in yards, nil where nobody can tell
local function away(s, q, row)
  local T, R = ns.Travel, ns.Roads
  local here = s.x and T and T.map.quick()
  if not (here and here.x and R) then return nil end
  local x, y = spotIn(s, q, row)
  return R.yards(here, T.place({ zone = s.zone, x = x, y = y })) or nil
end

-- quest id -> everything was there; { at = when something of it was gone at its place } (what is used in the bags finishes its quest at once)
local full, used = {}, {}
local function stageOf(q, row)
  local objs = (row.part or row.first or row.log) and ns.Assist and ns.Assist.parts(q) or {}
  for _, o in ipairs(row.log and {} or objs) do
    if o.done and (row.first or N.norm(o.text):find(row.part, 1, true)) then return nil end
  end
  local at
  for i, s in ipairs(row) do if not (s.get or s.quest) or not has(s, q, objs) then at = i; break end end
  local last = row[#row]
  if last.get or last.quest then return at and row[at], at end -- (from here on the quest's own places do)
  if at == #row then full[q.id], used[q.id] = true, nil; return last, at end
  if full[q.id] then
    local u, yd = used[q.id], away(last, q, row)
    if not u and yd and yd <= NEAR then u = { at = GetTime() }; used[q.id] = u end
    if u and GetTime() - u.at <= HOLD and (N.down() or yd and yd <= NEAR) then return last, #row, true end
    full[q.id], used[q.id] = nil, nil
  end
  return row[at], at
end
-- The quests of the table by the key the steps have (Nav.lua: st.qk). Asked for every step the guide looks at, and hardly any is one of them: those are
-- told apart here, without a look through the quest log.
local keys, keysFor = {}, nil
local function none(st)
  if keysFor ~= #ns.Routes then
    keys, keysFor = {}, #ns.Routes
    for id in pairs(ns.QuestTools) do keys[N.canon(id)] = true end
  end
  return type(st.qk) == "number" and not keys[st.qk] and not st.haveId and not st.doneId
end
-- the stage a step of yours is at: the stage, its number, and whether what it needs has been used already
function To.now(st)
  if not (st and st.a == "do" and st.q) or none(st) then return nil end
  local q = N.entryOf(st, N.log or ns.readQuestLog())
  local row = q and q.id and not q.complete and ns.QuestTools[q.id]
  if not row then return nil end
  local s, at, gone = stageOf(q, row)
  return s, at, gone, q
end
-- is there something to be taken beside who gave you the quest, before you leave them?
function To.grab(st) local s = To.now(st); return s and s.giver or false end
-- is a quest of that kind in your log at all? (Nav.lua looks through all your steps for it only then)
function To.grabs()
  for _, q in ipairs(N.log or ns.readQuestLog()) do
    for _, s in ipairs(q.id and not q.complete and ns.QuestTools[q.id] or {}) do if s.giver then return true end end
  end
  return false
end
-- where it is done; what is done in the bags has the place where the quest is handed in
function To.place(st)
  local s, _, _, q = To.now(st)
  if not s then return nil end
  if s.bags then
    local id = ns.identity()
    for _, t in ipairs(st.arc and st.arc.steps or {}) do
      if t.a == "turnin" and t.qk == st.qk and t.x and N.applies(t, id) then return { zone = t.zone, x = t.x, y = t.y, tool = true } end
    end
    return { zone = st.zone, tool = true }
  end
  local x, y = spotOf(s, q)
  return { npc = s.talk, zone = s.zone, x = x, y = y, tool = true, open = s.open }
end
local function names(list) local out = {}; for who in tostring(list or ""):gmatch("[^;]+") do out[#out + 1] = who end return out end
-- what to do there: the words, the count ("12/20"), and whether the quest's own line says nothing more (it has only the one, or this is that one)
function To.order(st, short)
  local s, _, gone = To.now(st)
  if not s then return nil end
  local have = s.get and s.n and math.min(count(s.get), s.n) .. "/" .. s.n or nil
  if gone and s.after then return s.after end
  if s.none and tried[s] then return s.none, have end
  if s.say then return short and s.brief or s.say, have end
  if s.pick then return "Pick-pocket " .. s.name .. " from " .. s.pick end
  local who = names(s.from)
  if short and #who > 1 then return "Loot " .. s.name, have end
  return "Loot " .. s.name .. " from " .. (#who == 1 and who[1] or #who == 2 and (who[1] .. " or " .. who[2]) or (who[1] .. ", " .. who[2] .. (#who == 3 and (" or " .. who[3]) or " and others"))), have
end
-- does this line of the quest log say the same again?
function To.covers(st, q, o, lines)
  local s = To.now(st)
  if not s then return false end
  if s.line then return N.norm(o.text):find(s.line, 1, true) ~= nil end
  local row = ns.QuestTools[q.id]
  if row.part then return N.norm(o.text):find(row.part, 1, true) ~= nil end
  if row.log then return false end
  return lines == 1
end
-- whom it is about: a list of { name, kill = true: an enemy }
function To.who(st)
  local s, out = To.now(st), {}
  for _, who in ipairs(names(s and s.from)) do out[#out + 1] = { name = who, kill = true } end
  for _, who in ipairs(names(s and (s.pick or s.talk))) do out[#out + 1] = { name = who } end
  return out
end
-- whom a quest of your log has you fight for its tool (Nav.lua: which quests are one job)
function To.prey(q)
  local row = q and q.id and not q.complete and ns.QuestTools[q.id]
  return names((row and stageOf(q, row) or {}).from)
end
-- what to use there, those in your bags: a list of item ids
function To.items(st)
  local s, out = To.now(st), {}
  for _, id in ipairs({ s and s.use or 0, s and s.also or 0 }) do if id > 0 and count(id) > 0 then out[#out + 1] = id end end
  return out
end

-- Something came into your bags or left them: is a quest of yours at another stage now?
local was, again = {}, nil
function To.look()
  again = nil
  local now, other, wait = {}, false, false
  for _, q in ipairs(N.log or {}) do
    local row = q.id and not q.complete and ns.QuestTools[q.id]
    if row then
      local _, i, gone = stageOf(q, row)
      now[q.id] = (i or 0) + (gone and 0.5 or 0)
      wait = wait or gone
      if was[q.id] and was[q.id] ~= now[q.id] then other = true end
    end
  end
  for id in pairs(full) do if now[id] == nil then full[id], used[id] = nil, nil end end
  for id in pairs(stock) do if now[id] == nil then stock[id] = nil end end -- (handed in, or given up)
  for id, row in pairs(next(tried) and ns.QuestTools or {}) do if now[id] == nil then for _, s in ipairs(row) do tried[s], picked[s] = nil, nil end end end
  was = now
  if wait then again = true; ns.after(LOOK, function() if again then To.look() end end) end
  if other then ns.fire("CE_NAV") end
end
local pending
local function soon()
  if pending then return end
  pending = true
  ns.after(0.3, function() pending = nil; local ok, err = pcall(To.look); if not ok then ns.fail("tools", err) end end)
end
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "BAG_UPDATE", "PLAYER_LOGIN", "QUEST_ACCEPTED" }) do ns.on(e, soon) end
