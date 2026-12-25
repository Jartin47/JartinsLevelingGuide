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
local function routePart(st, o)
  local name = N.norm(counted(o):gsub("%s+slain$", ""):gsub("%s+killed$", ""))
  for k, p in pairs(st.parts or {}) do
    if N.norm(k) == name then return { npc = p.npc, zone = p.zone or st.zone, x = p.x, y = p.y }, name end
  end
  return nil, name
end
local function partSpot(st, q, i, o, n)
  local C = ns.Collector
  local h = C and C.hotspot(q.id or q.title, i)
  if h and h.n >= 3 then return { zone = h.zone, x = h.x, y = h.y, real = true } end
  local said, name = routePart(st, o)
  if said then return said end
  local id = q.id or st.qk
  local row = ns.QuestSpots and type(id) == "number" and (ns.QuestSpots[id] or ns.QuestSpots[N.canon(id)])
  if row then
    -- by its name; a part the page has no name for, by its place in the list and how many it wants
    local k, hit, placed = 0, nil, nil
    for need, part, spots in row:gmatch("(%d+) ?([^=;]*)=([^;]*)") do
      k = k + 1
      if part == name and part ~= "" then hit = hit or spots end
      if k == i and part == "" and tonumber(need) == o.need then placed = spots end
    end
    hit = hit or (k == n and placed) or ""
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
-- made again when a part is finished, when you come into another zone and when you learn a flight path, and then
-- only changes if that saves more than a minute. A part in the zone you stand in is done while you are there,
-- unless coming back for it saves more than three. Returns the zone to do next, or nil where the times can't be told.
local SWITCH, HERE = 60, 180
local picks = {} -- the quest's id -> { key, zone }
local function handIn(st)
  local side = UnitFactionGroup and UnitFactionGroup("player")
  for _, s in ipairs(st.arc and st.arc.steps or {}) do
    if s.a == "turnin" and s.qk == (st.qk or st.ofk) and s.zone and s.x and (not s.faction or s.faction == side) then return s end
  end
end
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
  if prev and UnitOnTaxi and UnitOnTaxi("player") then return prev.zone end
  local here = Tr.map.quick()
  if not here then return prev and prev.zone end
  local key = table.concat({ table.concat(mask, ","), here.zone or "?", Tr.version or 0 }, "|")
  if prev and prev.key == key then return prev.zone end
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
-- Also says which objective that is, and for parts in several zones the zone of each one left: { [i] = zone }.
function A.part(st)
  if not st or not (st.a == "do" and st.q or st.doneId) then return nil end
  local q = entryFor(st, log())
  if not q or q.complete then return nil end
  local objs = objectives(q)
  if #objs < 2 and not st.doneId then return nil end
  -- until a part is finished the step's own spot is where to begin (if it has one)
  local begun, open = st.doneId or not st.x, {}
  for i, o in ipairs(objs) do
    if o.done then begun = true else open[#open + 1] = { i = i, o = o, p = partSpot(st, q, i, o, #objs) } end
  end
  local zones, one, several = {}, nil, false
  for _, e in ipairs(open) do
    local z = e.p and e.p.zone
    zones[e.i] = z
    if z and one and one ~= z then several = true end
    one = one or z
  end
  local zone = several and nextZone(st, q, open) or nil
  if not several then zones = nil end
  for _, e in ipairs(open) do
    if not zone or zones[e.i] == zone then
      if not begun and (not zone or zone == st.zone) then return (routePart(st, e.o)), e.i, zones end -- (unless the route names this very part)
      if e.p then return e.p, e.i, zones end
    end
  end
end

-- "Kobold Vermin slain: 3/10": the name of what to kill
local function mobName(o)
  if o.kind ~= "monster" or o.done then return nil end
  local t = counted(o):gsub("%s+slain$", ""):gsub("%s+killed$", "")
  if t == "" then return nil end
  return t
end
-- An objective that asks for an item names the item, not who carries it: that comes from ForeverDB's quest pages
-- (QuestMobs.lua, by the quest's number). Which of the quest's items it is, its name tells, or what this client calls
-- the item of that number; where the quest has only the one item, nothing has to (only). Empty for an item nobody is
-- listed for.
local function carriers(q, o, name, only)
  local names, rows, hit = {}, {}, nil
  if o.done then return names end
  local key = N.norm(name or counted(o))
  for row in ((ns.QuestMobs or {})[q.id or 0] or ""):gmatch("[^|]+") do
    local item, word, who = row:match("^(%d+) (.-)=(.*)$")
    if who then
      rows[#rows + 1] = who
      local called = item ~= "0" and GetItemInfo and ns.plain((GetItemInfo(tonumber(item)))) or nil
      if not hit and key ~= "" and (word == key or (type(called) == "string" and N.norm(called) == key)) then hit = who end
    end
  end
  if not hit and only and #rows == 1 then hit = rows[1] end
  for who in (hit or ""):gmatch("[^;]+") do names[#names + 1] = who end
  return names
end

-- ---------- who the step wants ----------
-- name -> { name, kind = "npc" | "kill", one = a single target }; the same by the NPC's number (NpcIds.lua); and the
-- names in order
local wanted, wantedId, wantList = {}, {}, {}
local called = {} -- name -> what this client calls that NPC, once one was in sight
local function want(name, kind, one, id)
  if type(name) ~= "string" then return end
  name = name:gsub("^%s+", ""):gsub("%s*%([^()]*%)%s*$", ""):gsub("%s+$", "") -- ("Thor (gryphon master)" is Thor)
  if name == "" then return end
  local w = wanted[name]
  if not w then
    w = { name = name, kind = kind, one = one }
    wanted[name] = w
    wantList[#wantList + 1] = name
  end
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
local function gather(st, list)
  if not st then return end
  -- the step's own NPC is someone to talk to (on a "do" step too: a vendor to buy from); the enemies come from
  -- the quest's objectives
  local p = N.place(st)
  if p and p.npc then want(p.npc, "npc", true, p.npcId) end
  if st.a == "accept" and st.drop and not p.use then
    for who in tostring(st.hunt ~= "object" and st.from or ""):gmatch("[^;]+") do want(who, "kill", st.hunt and not st.from:find(";", 1, true)) end
  end
  if st.a == "do" or st.doneId then
    local q = entryFor(st, list)
    if q and not q.complete then
      local objs, items = objectives(q), 0
      for _, o in ipairs(objs) do if o.kind == "item" then items = items + 1 end end
      for _, o in ipairs(objs) do
        local name = mobName(o)
        if name then want(name, "kill", o.need == 1) end
        local names = carriers(q, o, name, items == 1 and o.kind == "item")
        for _, who in ipairs(names) do want(who, "kill", o.need == 1 and #names == 1) end
      end
    end
  end
end
-- the names for the step in hand and the gold lines, the step's own first
function A.targets()
  wanted, wantedId, wantList = {}, {}, {}
  local cur = N.latest()
  if cur then
    local list = log()
    gather(cur.step, list); gather(cur.classSide, list); gather(cur.dungeonSide, list); gather(cur.side, list)
  end
  return wantList
end
function A.wants(name) return wanted[name] end

local function say(msg)
  if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(msg, 1, 0.82, 0) else ns.print(msg) end
  A.said = msg
end

-- ---------- marks ----------
-- A star over someone to talk to; a skull, a cross, a square and the others over the step's enemies. They are the
-- guide's own pictures, drawn on the name plates the game shows, and only you see them. The game's own raid marks
-- are out of an addon's reach here: the client forbids SetRaidTarget to addons, and answers the call with a
-- warning on the player's screen (2.14.3 and before made it). The targeting key's macro still places a real one.
-- A unit that carries a raid mark already gets no picture over it.
local NPC_MARK = 1
local KILL_MARKS = { 8, 7, 6, 5, 4, 3, 2 }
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
-- the mark of an enemy: the one it had, else the first no other enemy in sight has, else the skull once more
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
  -- say it once: someone to talk to, or the one enemy the step is after
  local now = GetTime()
  if (w.kind == "npc" or w.one) and (not lastSeen[w.name] or now - lastSeen[w.name] > 120) then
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
-- since a mark set twice comes off again; then a skull for what you can attack and a star for anyone else. In a
-- fight it only targets, and in a group too: a group's marks are its own.
local MACRO_MAX = 255
function A.macroText()
  local lines, tail = {}, {}
  local tm = _G.SLASH_TARGET_MARKER1
  if S().marks ~= false and tm then
    lines[1] = "/cleartarget [nocombat]"
    tail[1] = "/stopmacro [combat][group]"
    tail[2] = tm .. " [exists] 0"
    tail[3] = tm .. " [harm,nodead] 8; [exists,nodead] 1"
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
  for _, field in ipairs({ "step", "classSide", "dungeonSide", "side" }) do
    for _, o in ipairs(A.objectives(cur[field]) or {}) do t[#t + 1] = o.text .. (o.done and "+" or "-") end
  end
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
