-- Automation.lua: optional auto accept, auto turn-in, best-reward picking and combat logging. All off by default.
-- Hold Shift while talking to an NPC to skip automation for that conversation: also after you let go of it to read.
local _, ns = ...
local A = {}
ns.Automation = A

local function S() return ns.db and ns.db.settings or {} end
local held, window -- Shift was down in this conversation (with whom, or true); counts the windows, to tell its end from the next page
local function shift() -- asked again as something is about to be done
  if IsShiftKeyDown and IsShiftKeyDown() then held = held or ns.plain(UnitGUID and UnitGUID("npc") or nil) or true end
  return held ~= nil
end
local function paused() -- as a window opens
  window = (window or 0) + 1
  local who = ns.plain(UnitGUID and UnitGUID("npc") or nil)
  if held and held ~= true and who and who ~= held then held = nil end -- (somebody else)
  return shift()
end
-- One window closes as the next page of the same conversation opens: it is over when none has opened for a second.
local function closed()
  local w = window
  ns.after(1, function() if w == window then held = nil end end)
end
ns.on("GOSSIP_CLOSED", closed)
ns.on("QUEST_FINISHED", closed)

-- is this a quest of the guide: by its id, or by its title where the client tells none
local function number(id) id = tonumber(ns.plain(id)); return id and id > 0 and id or nil end
local function inGuide(title, id) return title and ns.Nav.inGuide(number(id), title) or false end
A.inGuide = inGuide
local function allowed(title, id) -- to hand in: whatever you hold is finished, skipped or not
  if S().autoGuideOnly == false then return true end
  return inGuide(title, id)
end
local function wanted(title, id) -- to accept: only what the guide wants you to have, now or later (N.wanted)
  if S().autoGuideOnly == false then return true end
  return title and ns.Nav.wanted(number(id), title) or false
end
local function shown() return GetTitleText and GetTitleText(), GetQuestID and (GetQuestID()) end -- the open quest window's

-- ---------- accepting ----------
ns.on("QUEST_DETAIL", function()
  if not S().autoAccept or paused() then return end
  if not wanted(shown()) then return end
  ns.after(0.1, function()
    if shift() then return end
    if QuestGetAutoAccept and QuestGetAutoAccept() and AcknowledgeAutoAcceptQuest then AcknowledgeAutoAcceptQuest()
    elseif AcceptQuest then AcceptQuest() end
  end)
end)

-- ---------- gossip and greeting windows: pick finished quests first, then new ones ----------
-- An errand with no objectives is not called complete by the game, though it can be handed in: the reading of the log
-- knows (Core.lua). One that turns out not to be taken yet is opened once, not again and again.
local opened = {} -- the quest's id or title -> when
local function readyAnyway(id, title)
  local k = ns.plain(id) or ns.plain(title)
  if not k or ns.Nav.questState(k) ~= "ready" then return false end
  local now = GetTime()
  if opened[k] and now - opened[k] < 20 then return false end
  opened[k] = now
  return true
end
ns.on("GOSSIP_SHOW", function()
  if paused() then return end
  local s = S()
  if C_GossipInfo and C_GossipInfo.GetActiveQuests then
    if s.autoTurnIn then
      for _, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
        if allowed(q.title, q.questID) and (q.isComplete or readyAnyway(q.questID, q.title)) then C_GossipInfo.SelectActiveQuest(q.questID); return end
      end
    end
    if s.autoAccept then
      for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
        if wanted(q.title, q.questID) then C_GossipInfo.SelectAvailableQuest(q.questID); return end
      end
    end
  elseif GetGossipActiveQuests then
    if s.autoTurnIn then
      local t = { GetGossipActiveQuests() }
      local stride = (#t % 6 == 0) and 6 or 4
      for i = 1, #t, stride do
        local title, isComplete = t[i], t[i + 3]
        if isComplete and allowed(title) and SelectGossipActiveQuest then SelectGossipActiveQuest((i - 1) / stride + 1); return end
      end
    end
    if s.autoAccept and GetGossipAvailableQuests then
      local t = { GetGossipAvailableQuests() }
      local stride = (#t % 7 == 0) and 7 or ((#t % 6 == 0) and 6 or 5)
      for i = 1, #t, stride do
        if wanted(t[i]) and SelectGossipAvailableQuest then SelectGossipAvailableQuest((i - 1) / stride + 1); return end
      end
    end
  end
end)
ns.on("QUEST_GREETING", function()
  if paused() then return end
  local s = S()
  if s.autoTurnIn and GetNumActiveQuests then
    for i = 1, GetNumActiveQuests() do
      local title, complete = GetActiveTitle(i)
      local id = GetActiveQuestID and GetActiveQuestID(i) or nil
      if allowed(title, id) and (complete == nil or complete or readyAnyway(id, title)) then SelectActiveQuest(i); return end
    end
  end
  if s.autoAccept and GetNumAvailableQuests then
    for i = 1, GetNumAvailableQuests() do
      if wanted(GetAvailableTitle(i), ns.Nav.offeredId(i)) then SelectAvailableQuest(i); return end
    end
  end
end)

-- ---------- handing in ----------
ns.on("QUEST_PROGRESS", function()
  if not S().autoTurnIn or paused() then return end
  if not allowed(shown()) then return end
  if IsQuestCompletable and IsQuestCompletable() and CompleteQuest then CompleteQuest() end
end)

-- Best reward: biggest upgrade for your spec; if nothing is an upgrade, whatever sells for most. A reward can't be given
-- back, so nothing is picked before there is something to judge by: the first gear check (8 seconds after login, and it waits
-- out a fight), and every reward loaded. Third answer: true where it is worth asking again in a moment.
function A.bestReward()
  local n = GetNumQuestChoices and GetNumQuestChoices() or 0
  if n <= 1 then return n == 1 and 1 or nil, nil end
  if ns.Riding and ns.Riding.gives(GetQuestID and ns.plain(GetQuestID())) then return nil, "which mount you ride is yours to say" end
  -- While the gear suggestions are hidden (Engine.lua) nothing is chosen. Nor what sells for the most: that may be the upgrade.
  if not ns.Engine.shown() then return nil, "the guide doesn't judge gear for now (Options, Gear advice)" end
  local ctx = ns.state and ns.state.ctx
  if not ctx then return nil, "your gear hasn't been checked yet", true end
  local best, bestGain, bestWhy
  local cash, cashValue = nil, 0
  for i = 1, n do
    local link = GetQuestItemLink and GetQuestItemLink("choice", i)
    local _, _, qty = GetQuestItemInfo("choice", i)
    if not link then return nil, "the game hasn't loaded every reward yet", true end
    do
      local item = ns.Items.describe(link)
      if ctx and ctx.weights and item and not item.unusable then
        local ok, r = pcall(ns.Engine.compare, ctx, item, true) -- quick: the reward window can't wait for a full run
        if ok and r and r.pct and r.pct > 0.05 and (not bestGain or ns.Engine.better(r, bestGain)) then
          best, bestGain = i, r
          bestWhy = r.kind == "dps" and string.format("+%.1f DPS (%+.1f%%)", r.gain, r.pct) or string.format("%s for %s", ns.Engine.share(r), ctx.specName or "your spec")
          bestWhy = bestWhy .. ns.Engine.withText(r)
          if item.needsLevel then bestWhy = bestWhy .. " at level " .. item.needsLevel end
        end
      end
      -- vendor price: 11th return of GetItemInfo where the client has it (nil if unknown or not cached)
      local price = ns.getItemInfo and tonumber((select(11, ns.getItemInfo(link)))) -- Forever has C_Item.GetItemInfo, not the global
      if price and price * (qty or 1) > cashValue then cash, cashValue = i, price * (qty or 1) end
    end
  end
  if best then return best, bestWhy end
  -- nothing is an upgrade: take the one that sells for the most. Without sell prices we can't tell, so the player picks.
  if cash then return cash, string.format("no upgrade; sells for the most (%s)", A.money(cashValue)) end
  return nil, "no upgrade, and the game gave no sell prices to compare"
end
function A.money(copper)
  local g, sv, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  if g > 0 then return string.format("%dg %ds %dc", g, sv, c) end
  if sv > 0 then return string.format("%ds %dc", sv, c) end
  return string.format("%dc", c)
end

-- The best reward gets a border (until 2.21.0 a golden glow lay over it: "too strong", the owner). "Make it slightly thicker, and make the
-- interior color of the border the same blue as the "the drowned city" text" (the owner, 2026-12-28): the line is Media/Border.tga
-- (tools/make_border.py), its inside in the blue of the tracker's title. It lies around the item, but on the right it ends where the
-- item's button does, or inside the quest window where that is narrower: what stands out there is cut off.
local border, around -- (and the button it lies around)
local THICK = 5 -- how far it stands out
local function fit()
  local btn = around
  if not (btn and border:IsShown()) then return end
  local function right(f) -- in the button's own measure
    local r, own, his = f.GetRight and ns.plain(f:GetRight()), btn.GetEffectiveScale and ns.plain(btn:GetEffectiveScale()), f.GetEffectiveScale and ns.plain(f:GetEffectiveScale())
    return r and own and his and own > 0 and r * his / own or r
  end
  local up, mine, cut = btn, right(btn), nil
  for _ = 1, 8 do
    up = up.GetParent and up:GetParent()
    if not up then break end
    if up.GetObjectType and up:GetObjectType() == "ScrollFrame" then cut = right(up); break end
  end
  border:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", mine and cut and math.min(0, cut - mine) or 0, -THICK)
end
local function highlight(index)
  local names = { "QuestInfoRewardsFrameQuestInfoItem", "QuestInfoItem", "QuestRewardItem" }
  local btn
  for _, base in ipairs(names) do btn = _G[base .. index]; if btn then break end end
  if not btn then return end
  if not border then
    border = CreateFrame("Frame", "JLGBestReward", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if border.SetBackdrop then
      border:SetBackdrop({ edgeFile = "Interface\\AddOns\\JartinsLevelingGuide\\Media\\Border", edgeSize = 14 })
      border:SetBackdropBorderColor(ns.UI.rgb(ns.UI.COLORS.BLUE))
    end
  end
  around = btn
  border:SetParent(btn); border:ClearAllPoints()
  border:SetPoint("TOPLEFT", btn, "TOPLEFT", -THICK, THICK)
  border:SetFrameLevel((btn:GetFrameLevel() or 1) + 2); border:Show()
  fit()
  ns.after(0.1, fit) -- (once more when the window has its size)
end

local left = {} -- the quests whose reward the chat has left to you, while the guide judges none: it says so once for each
local wait -- the reward window is open and nothing could be judged yet: looked at again when the gear check or the rewards are in
local function rewards()
  local s = S()
  wait = nil
  if border then border:Hide() end
  local n = GetNumQuestChoices and GetNumQuestChoices() or 0
  local title, id = shown()
  if n > 1 then
    local pick, why, again = A.bestReward()
    if again then wait = true; return end
    if pick and s.highlightReward ~= false then
      highlight(pick)
      local link = GetQuestItemLink and GetQuestItemLink("choice", pick)
      ns.print("best reward: " .. (link or ("choice " .. pick)) .. (why and (" - " .. why) or ""))
    end
    local key = not ns.Engine.shown() and (number(id) or title) or nil
    if not pick and why and s.autoReward and not (key and left[key]) then
      if key then left[key] = true end
      ns.print("reward: " .. why .. ". Choose one yourself.")
    end
    if pick and s.autoReward and not paused() and allowed(title, id) then
      ns.after(0.2, function() if GetQuestReward and not shift() then GetQuestReward(pick) end end)
    end
  elseif s.autoTurnIn and not paused() and allowed(title, id) then
    ns.after(0.2, function() if GetQuestReward and not shift() then GetQuestReward(n) end end) -- (nothing to choose: 0, always a number)
  end
end
ns.on("QUEST_COMPLETE", rewards)
ns.on("CE_GEAR", function() if border then border:Hide() end; if wait then rewards() end end) -- (the gear suggestions were turned on or off)
ns.on("QUEST_FINISHED", function() wait = nil end) -- (the window is closed)
for _, e in ipairs({ "CE_RECS", "QUEST_ITEM_UPDATE", "GET_ITEM_INFO_RECEIVED" }) do ns.on(e, function() if wait then rewards() end end) end

-- ---------- the combat log ----------
-- Turns the game's own combat log on as you log in (the owner, 2026-12-30: "add an option to automatically enable combatlogging"): the client
-- forgets it with every login. It allows five calls in ten seconds, those of all addons together, and answers nil beyond that: then it is
-- asked again a little later. The guide turns it off only when you take the option back, and only if it was the guide that turned it on:
-- ns.db.combatLogMine, which outlasts a /reload (the log may run on then) and ends with the next login.
local TRIES, SOON, LATER = 5, 3, 12
local asking, met
local function mine(yes) if ns.db then ns.db.combatLogMine = yes or nil end end
local function logging(new) -- true, false, or nil: no answer now
  if not LoggingCombat then return nil end
  local ok, on
  if new == nil then ok, on = pcall(LoggingCombat) else ok, on = pcall(LoggingCombat, new) end
  if not ok then return nil end
  return ns.plain(on)
end
local function turnOn(try)
  asking = nil
  if not S().combatLog then return end
  local on = logging()
  if on == false then mine(nil); on = logging(true); if on then mine(true); ns.print("combat logging is on (Options, Quests). The game writes it to its Logs folder.") end end
  if not on and try < TRIES and LoggingCombat then
    asking = true
    ns.after(LATER, function() turnOn(try + 1) end)
  end
end
local function soon(secs)
  if asking or not S().combatLog then return end
  asking = true
  ns.after(secs, function() turnOn(1) end)
end
function A.combatLog(on) -- the option
  S().combatLog = on and true or false
  if on then
    if not LoggingCombat then ns.print("this client doesn't let an addon turn combat logging on. Type /combatlog.") return end
    soon(0)
  elseif ns.db and ns.db.combatLogMine then
    mine(nil)
    logging(false)
    ns.print("combat logging is off.")
  end
end
ns.on("PLAYER_ENTERING_WORLD", function(_, login, reload)
  login, reload = ns.plain(login), ns.plain(reload)
  if login or not met and login == nil and reload == nil then mine(nil) end -- (a client that doesn't say which it is: as after a login)
  met = true
  soon(SOON) -- (a dungeon's door too: another addon may have ended it there)
end)
