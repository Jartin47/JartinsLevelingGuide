-- Ask.lua: the guide's own questions, and what it says when the arrow's target changes by itself.
-- One window for all of them, one question at a time, with up to four buttons. Escape or the cross closes it, which is
-- no answer. It keeps out of a fight, a dungeon and a ghost's walk, and comes when that is over.
local _, ns = ...
local N, UI = ns.Nav, ns.UI
local C = UI.COLORS
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil
local Ask = {}
ns.Ask = Ask

local list = {} -- the questions waiting: { key, rank, text, buttons = { { label, what it does } }, closed = what no answer does }
local box, open, since -- the window, the question it shows, and when that came up
local away -- is the window put away for one of the game's own?
local leaving -- a loading screen
local again -- the question that was put away for no reason the guide knows, and was brought back once

-- The game puts every window away when it opens a big one of its own (the map, a flight master's, its menu), when you die and
-- perhaps at a loading screen. That is no answer. The question comes back once that is over.
local BIG = { "WorldMapFrame", "FlightMapFrame", "TaxiFrame", "GameMenuFrame", "SettingsPanel" }
local function covered()
  for _, n in ipairs(BIG) do
    local f = _G[n]
    if f and f.IsShown and f:IsShown() then return true end
  end
  for _, at in ipairs({ "center", "fullscreen" }) do
    local ok, f = pcall(GetUIPanel, at)
    if ok and f then return true end
  end
  return false
end
local function back()
  if leaving or covered() then return ns.after(1, back) end
  away = nil
  Ask.refresh()
end

local function quiet(indoors)
  if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then return false end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
  return indoors or not (IsInInstance and IsInInstance())
end
-- the first question that may be asked now: in a dungeon only one that is about it (q.indoors)
local function first() for _, q in ipairs(list) do if quiet(q.indoors) then return q end end end
local function build()
  box = CreateFrame("Frame", "JLGAsk", UIParent, BD)
  Ask.frame = box
  box:SetSize(420, 130)
  UI.backdrop(box)
  UI.movable(box, "askPos")
  UI.loadPos(box, "askPos", { "CENTER", UIParent, "CENTER", 0, 180 })
  box:SetFrameStrata("DIALOG")
  box:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "JLGAsk") end -- Escape closes it
  local close = CreateFrame("Button", nil, box, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  box.cross = close
  close:SetScript("OnClick", function() box.crossed = true; box:Hide() end)
  box.title = UI.text(box, "big")
  box.title:SetPoint("TOPLEFT", 14, -12)
  box.title:SetText(C.BLUE .. "Jartin's Leveling Guide|r")
  box.text = UI.text(box)
  box.text:SetPoint("TOPLEFT", 14, -36); box.text:SetWidth(392)
  if box.text.SetJustifyH then box.text:SetJustifyH("LEFT") end
  box.buttons = {}
  for i = 1, 4 do
    box.buttons[i] = UI.button(box, "", 92, function()
      local q = open
      local b = q and q.buttons[i]
      if not b or GetTime() - since < 0.4 then return end -- (a double click is no answer to the question that comes next)
      open = nil
      box:Hide() -- (before the next question comes up: hiding that one would count as closing it)
      Ask.drop(q.key)
      b[2]()
    end)
  end
  box:SetScript("OnHide", function(self)
    if self:IsShown() then return end -- (only the whole interface was put away)
    local q, crossed = open, self.crossed
    open, self.crossed = nil, nil
    if not q then return end
    local function no()
      away = nil
      for _, x in ipairs(list) do
        if x == q then Ask.drop(q.key); if q.closed then q.closed() end; return end
      end
      Ask.refresh()
    end
    if crossed or (IsKeyDown and IsKeyDown("ESCAPE")) then return no() end
    away = true
    ns.after(0.1, function()
      if leaving or covered() or not quiet(q.indoors) then return back() end
      if again == q.key then return no() end -- (it doesn't stay up: then that is no answer)
      again = q.key; back() -- the game put it away for something of its own, or Escape did and the client doesn't say so: once more
    end)
  end)
  box:Hide()
end
-- show the most urgent question, or put the window away
function Ask.refresh()
  local q = not away and first() or nil
  if not q then
    open = nil
    if box and box:IsShown() then box:Hide() end
    return
  end
  if not box then build() end
  if open == q and box:IsShown() then return end
  open, since = q, GetTime()
  box.text:SetText(q.text)
  local n = #q.buttons
  for i, b in ipairs(box.buttons) do
    local is = q.buttons[i]
    if is then
      b:SetText(is[1])
      b:ClearAllPoints(); b:SetPoint("BOTTOM", (i - (n + 1) / 2) * 98, 12)
      b:Show()
    else b:Hide() end
  end
  box:SetHeight(math.max(110, 84 + (tonumber(box.text.GetStringHeight and box.text:GetStringHeight()) or 40)))
  box:Show()
end
-- A question. One with the same key takes the place of the one that waits; a lower rank comes first.
function Ask.put(q)
  local at
  for i, x in ipairs(list) do if x.key == q.key then at = i end end
  if at and list[at].text == q.text then return end
  if not at and again == q.key then again = nil end
  if at then table.remove(list, at) end
  q.rank = q.rank or 5
  at = #list + 1
  while at > 1 and list[at - 1].rank > q.rank do at = at - 1 end
  table.insert(list, at, q)
  Ask.refresh()
end
-- A question that is settled some other way.
function Ask.drop(key)
  for i, x in ipairs(list) do if x.key == key then table.remove(list, i); break end end
  if open and open.key == key then open = nil; box:Hide() end
  Ask.refresh()
end
function Ask.waiting() return list[1], #list end
function Ask.shows(key) return open ~= nil and open.key == key end

-- ---------- the target changes by itself ----------
-- "New target: ..." across the screen, as "... is here" does it, when the arrow turns to something else than the next step.
local function called(st)
  local p = N.place(st) or {}
  if st.a == "fly" then return "Flight master, " .. st.town end
  if st.box then return "a mailbox, " .. p.zone end
  local who = st.a == "do" and st.arc.route.dungeonRoute and st.arc.title or p.npc or (p.use and ("the " .. p.use)) or st.q
  local zone = p.zone or st.arc.zone
  return who and zone and who ~= zone and (who .. ", " .. zone) or who or zone or "the next step"
end
Ask.called = called
local seen, hand -- the step the arrow had last, and how many things the player had done with the guide by hand then
local function look()
  local cur = N.latest()
  Ask.now()
  local st = cur and cur.step
  if st and not cur.leavingBeside and cur.leavingOffer ~= "beside" then -- (a hand-in or a quest right beside you is no new target: the arrow goes on after it as it would have)
    local off = ns.Runs and ns.Runs.call(cur) -- (the arrow turns to a dungeon: time to look for a group)
    if off then
      Ask.said = off
      ns.Assist.tell(off)
    elseif seen and st.key ~= seen.key and hand == N.hand and not N.down() and not (st.box or seen.box and st.goods) and N.jumped(seen, st, cur) then
      Ask.said = "New target: " .. called(st)
      ns.Assist.say(Ask.said, "target")
    end
    seen, hand = st, N.hand
  end
  local big = ns.Runs and ns.Runs.eliteCall(cur) -- (an elite quest, and you are alone)
  if big then Ask.said = big; ns.Assist.tell(big) end
  local lost = ns.Runs and ns.Runs.missed() -- (a dungeon you followed is done, but for a drop nobody found)
  if lost then Ask.said = lost; ns.Assist.tell(lost) end
  if ns.Tidy then ns.Tidy.look(cur) end -- the log is nearly full: may what nobody comes back to go?
  -- out of a dungeon with something unfinished, and your group is still there: once more? (Runs.lua; in there again it is settled)
  local v = ns.Runs and ns.Runs.watch(cur)
  if v then
    local text, small = ns.Runs.againText(v)
    Ask.put({ key = "again", rank = 0, text = text .. "\n\n" .. C.GREY .. small .. "|r",
      buttons = { { YES or "Yes", function() ns.Runs.again(v, true) end }, { NO or "No", function() ns.Runs.again(v, false) end } },
      closed = function() ns.Runs.again(v, false) end })
  elseif v == false then Ask.drop("again") end
  if ns.Riding then ns.Riding.look(cur) end -- is it time to learn to ride?
  -- a dungeon is ready: do you want to do it now? (Runs.lua)
  local d, R = cur and cur.dungeonAsk, ns.Runs
  if d then
    local text, door = R.words(d)
    Ask.put({ key = "dungeon", rank = 2, text = text .. (door and ("\n\n" .. C.GREY .. door .. "|r") or ""),
      buttons = { { YES or "Yes", function() R.answer(d, true) end }, { NO or "No", function() R.answer(d, false) end } },
      closed = function() R.answer(d, nil) end })
  else Ask.drop("dungeon") end
  -- the quests that lead into a raid (Keys.lua)
  local k, K = cur and cur.keyAsk, ns.Keys
  if k then
    Ask.put({ key = "key", rank = 4, text = K.words(k),
      buttons = { { YES or "Yes", function() K.answer(k, true) end }, { NO or "No", function() K.answer(k, false) end } },
      closed = function() K.answer(k, nil) end })
  else Ask.drop("key") end
  -- the guide wants to leave a storyline that still has something for you: may it?
  local q = cur and not cur.focus and cur.ask -- (not while you follow a chain of your own choice)
  if not q then Ask.drop("target"); return end
  local function place(s) return N.place(s).zone or s.arc.zone or "?" end
  local function goal(s) local kind = N.kind(s); return UI.goal(s) .. (kind and " (" .. kind .. ")" or "") end
  local to, old = q.to, q.old
  Ask.put({ key = "target", rank = 1,
    text = (q.here and ("There is more to do here in " .. place(to) .. (q.along and ", starting with: " or ": ")) or "Next: ") .. C.GOLD .. goal(to) .. "|r"
      .. (q.here and "" or (", " .. place(to))) .. " (" .. to.arc.title .. "). " .. (q.along and "Do it before you leave?" or q.here and "Do that first?" or "Go there now?") .. "\n\n"
      .. C.GREY .. "No: go on with " .. old.arc.title .. " (" .. goal(old) .. ", " .. place(old) .. ").|r",
    buttons = { { YES or "Yes", function() N.answer("yes") end }, { NO or "No", function() N.answer("no") end },
      { "Always Yes", function() N.answer("yes", true) end }, { "Always No", function() N.answer("no", true) end } },
    closed = function() N.answer(nil) end })
end
-- Something has to be used at once, in there (Actions.lua, NOW): said until you press Ok, once for the quest.
function Ask.now()
  local log = N.log or ns.readQuestLog()
  local e = ns.Actions and ns.Actions.due(log)
  local ui = ns.char.ui
  if not e then
    Ask.drop("now")
    for id in pairs(ui.toldNow or {}) do -- (the quest is gone: taken again, it is said again)
      local held
      for _, q in ipairs(log) do held = held or q.id == id end
      if not held then ui.toldNow[id] = nil end
    end
    return
  end
  if ui.toldNow and ui.toldNow[e.quest] then return end
  local function told() ui.toldNow = ui.toldNow or {}; ui.toldNow[e.quest] = true end
  Ask.put({ key = "now", rank = -1, indoors = true, text = e.text, buttons = { { "Ok", told } }, closed = told })
end
Ask.look = look -- (UI.refresh calls it: it reads the one answer every window reads, and works nothing out again)
ns.on("PLAYER_REGEN_DISABLED", function() Ask.refresh() end)
ns.on("PLAYER_REGEN_ENABLED", function() ns.after(1, Ask.refresh) end)
ns.on("PLAYER_LEAVING_WORLD", function() leaving = true end)
ns.on("PLAYER_ENTERING_WORLD", function() ns.after(3, function() leaving = nil; Ask.refresh() end) end)
