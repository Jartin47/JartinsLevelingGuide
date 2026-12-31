-- Tidy.lua: cleaning up the quest log.
-- "We also need a way to clean up abandoned quests without losing progress or abandoning quests we will return to (so we dont have to pick
-- them up multiple times)" (the owner, 2026-12-28). N.leftBehind (Nav.lua) says which quests the guide makes no trip for any more, and why.
-- The list is in the tracker's menu (Clean up the quest log). What has gone grey or was skipped, with nothing done for it, has a tick;
-- what has progress, came from a drop, waits for a rare one, still gives experience or is none of the guide's stands there without one, for
-- you to say. What you let go that way isn't offered again.
-- Finished quests and those the guide comes back to are never in it. With five free places or fewer in the log the guide asks whether
-- what has a tick may go. Nothing goes without a click of yours.
local _, ns = ...
local N = ns.Nav
local Y = {}
ns.Tidy = Y

local ROOM = 5 -- free places in the log: with so few left it asks
local WORDS = { grey = "gone grey", skipped = "you skipped it", past = "the story has gone on", rare = "its drop is too rare", unknown = "not in the guide" }

-- What is done for a quest already, in words; nil: nothing.
local function begun(q)
  local list, some, done, last = ns.Assist.parts(q), 0, 0, nil
  for _, o in ipairs(list) do
    last = o
    if o.done or (o.have or 0) > 0 then some = some + 1 end
    if o.done then done = done + 1 end
  end
  if some == 0 then return nil end
  if #list == 1 and last.need then return last.have .. " of " .. last.need .. " done" end
  return done > 0 and (done .. " of " .. #list .. " parts done") or "begun"
end
-- The quests of your log the guide makes no trip for any more: { q, why, begun, drop, tick, kept }, those with a tick first, the lowest
-- first. kept: you said No to letting it go. (N.log is as old as the guide's last answer; what is done for a quest is read now.)
function Y.list(cur)
  local out, kept, here, now = {}, ns.char.ui.keptQuests or {}, {}, {}
  for _, q in ipairs(ns.readQuestLog()) do if q.id then now[q.id] = q end end
  for _, old in ipairs(N.log or {}) do
    local q = now[old.id] or old
    local why, drop = N.leftBehind(q, cur)
    if q.id then here[q.id] = true end
    if why then
      local r = { q = q, why = why, drop = drop, begun = begun(q), kept = q.id and kept[q.id] or nil }
      r.tick = (why == "grey" or why == "skipped") and not (r.begun or r.drop or r.kept) and q.id ~= nil
      out[#out + 1] = r
    end
  end
  for id in pairs(kept) do if not here[id] and #(N.log or {}) > 0 then kept[id] = nil end end
  table.sort(out, function(a, b)
    if a.tick ~= b.tick then return a.tick end
    if (a.q.level or 0) ~= (b.q.level or 0) then return (a.q.level or 0) < (b.q.level or 0) end
    return a.q.title < b.q.title
  end)
  return out
end
function Y.ticked(rows)
  local n = 0
  for _, r in ipairs(rows) do if r.tick then n = n + 1 end end
  return n
end
-- the list as rows of the tracker's menu: a click on a quest sets or takes its tick
function Y.items(rows)
  local out, go = {}, { func = function() Y.drop(rows) end }
  local function name()
    local n = Y.ticked(rows)
    go.text = n == 0 and "Tick what may go" or n == 1 and "Abandon the ticked quest" or "Abandon the " .. n .. " ticked quests"
    go.disabled = n == 0
  end
  name()
  out[1], out[2], out[3] = { text = "The guide makes no trip for these any more", title = true }, go, { sep = true }
  for _, r in ipairs(rows) do
    local it = { checked = r.tick, stay = true, right = (r.begun and r.begun .. ", " or r.drop and "from a drop, " or "") .. WORDS[r.why] }
    it.text = ((r.q.level or 0) > 0 and "[" .. r.q.level .. "] " or "") .. r.q.title
    it.func = function() r.tick = not r.tick; it.checked = r.tick; name() end
    out[#out + 1] = it
  end
  local others = #(N.log or {}) - #rows
  if others > 0 then
    out[#out + 1] = { sep = true }
    out[#out + 1] = { text = "The other " .. others .. " in your log stay: finished, or the guide comes back to them", info = true }
  end
  return out
end

-- ---------- letting one go ----------
-- By its number, and only when the game says that this is the one it is about to abandon.
local function abandon(q)
  local C = C_QuestLog
  if C and C.SetSelectedQuest and C.SetAbandonQuest and C.AbandonQuest then
    if C.CanAbandonQuest and ns.plain(C.CanAbandonQuest(q.id)) == false then return false end
    local was = C.GetSelectedQuest and ns.plain(C.GetSelectedQuest())
    C.SetSelectedQuest(q.id)
    C.SetAbandonQuest()
    local right = not C.GetAbandonQuest or ns.plain(C.GetAbandonQuest()) == q.id
    if right then C.AbandonQuest() end
    if was and was ~= 0 and was ~= q.id then C.SetSelectedQuest(was) end
    return right
  elseif SelectQuestLogEntry and SetAbandonQuest and AbandonQuest and GetAbandonQuestName then
    for _, x in ipairs(ns.readQuestLog()) do
      if x.id == q.id then
        SelectQuestLogEntry(x.index)
        SetAbandonQuest()
        if ns.plain(GetAbandonQuestName()) ~= x.title then return false end
        AbandonQuest()
        return true
      end
    end
  end
  return false
end
-- Those with a tick go. The log is read once more first: what was finished meanwhile stays, and so does what has progress now that
-- the list didn't tell of.
function Y.drop(rows)
  local now, go, gone, stay = {}, {}, {}, {}
  for _, q in ipairs(ns.readQuestLog()) do if q.id then now[q.id] = q end end
  N.hand = N.hand + 1
  -- (which ones is settled before the first goes: an older client tells a quest's progress by its place in the log)
  for _, r in ipairs(rows) do
    local q = r.tick and now[r.q.id]
    if q and not (q.complete or q.handIn) and (r.begun or not begun(q)) then go[#go + 1] = q; go[q] = r.why end
  end
  for _, q in ipairs(go) do
    local ok, did = pcall(abandon, q)
    table.insert(ok and did and gone or stay, q)
    if ok and did and go[q] ~= "grey" and go[q] ~= "skipped" then N.passOver(q.id) end
  end
  local function names(list)
    local t = {}
    for _, q in ipairs(list) do t[#t + 1] = q.title end
    return table.concat(t, ", ")
  end
  ns.after(2, function()
    local held, left = {}, {}
    for _, q in ipairs(ns.readQuestLog()) do if q.id then held[q.id] = true end end
    for i = #gone, 1, -1 do if held[gone[i].id] then table.insert(stay, 1, table.remove(gone, i)) end end
    if gone[1] then ns.print("Out of your quest log: " .. names(gone) .. ".") end
    if stay[1] then ns.print("The game kept " .. names(stay) .. ". You can abandon " .. (stay[2] and "them" or "it") .. " in the game's own quest log.") end
  end)
  ns.fire("CE_NAV")
end

-- ---------- the question ----------
-- With the log nearly full, and something with a tick. Not again about quests you said No to; after "Show me", or with no answer, not
-- before the next login.
local seen, hush
ns.on("PLAYER_LOGIN", function() seen, hush = nil, nil end)
function Y.look(cur)
  if cur == seen then return end
  seen = cur
  local room, max = N.logRoom()
  local rows = cur and room <= ROOM and not hush and Y.list(cur) or {}
  local n = Y.ticked(rows)
  if n == 0 then ns.Ask.drop("tidy"); return end
  local t = {}
  for _, r in ipairs(rows) do if r.tick and #t < 8 then t[#t + 1] = r.q.title end end
  ns.Ask.put({ key = "tidy", rank = 6,
    text = "Your quest log is nearly full (" .. max - room .. " of " .. max .. "). The guide makes no trip for " .. (n == 1 and "this quest any more, and nothing is done for it yet" or "these quests any more, and nothing is done for them yet")
      .. ": " .. ns.UI.COLORS.GOLD .. table.concat(t, ", ") .. "|r" .. (n > #t and " and " .. n - #t .. " more" or "") .. ". Abandon " .. (n == 1 and "it?" or "them?"),
    buttons = { { YES or "Yes", function() Y.drop(rows) end }, { NO or "No", function()
      local kept = ns.char.ui.keptQuests or {}
      ns.char.ui.keptQuests = kept
      for _, r in ipairs(rows) do if r.tick then kept[r.q.id] = true end end
      seen = nil
    end }, { "Show me", function() hush = true; ns.UI.menu(Y.items(rows)) end } },
    closed = function() hush = true end })
end
