-- Automation.lua: optional auto accept, auto turn-in and best-reward picking. All off by default.
-- Hold Shift while talking to an NPC to skip automation for that conversation.
local _, ns = ...
local A = {}
ns.Automation = A

local function S() return ns.db and ns.db.settings or {} end
local function paused() return IsShiftKeyDown and IsShiftKeyDown() end

-- is this a quest of the guide: by its id, or by its title where the client tells none
local function inGuide(title, id) return title and ns.Nav.inGuide(tonumber(ns.plain(id)), title) or false end
A.inGuide = inGuide
local function allowed(title, id)
  if S().autoGuideOnly == false then return true end
  return inGuide(title, id)
end
local function shown() return GetTitleText and GetTitleText(), GetQuestID and (GetQuestID()) end -- the open quest window's

-- ---------- accepting ----------
ns.on("QUEST_DETAIL", function()
  if not S().autoAccept or paused() then return end
  if not allowed(shown()) then return end
  ns.after(0.1, function()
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
        if allowed(q.title, q.questID) then C_GossipInfo.SelectAvailableQuest(q.questID); return end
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
        if allowed(t[i]) and SelectGossipAvailableQuest then SelectGossipAvailableQuest((i - 1) / stride + 1); return end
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
      if allowed(GetAvailableTitle(i)) then SelectAvailableQuest(i); return end
    end
  end
end)

-- ---------- handing in ----------
ns.on("QUEST_PROGRESS", function()
  if not S().autoTurnIn or paused() then return end
  if not allowed(shown()) then return end
  if IsQuestCompletable and IsQuestCompletable() and CompleteQuest then CompleteQuest() end
end)

-- Best reward: biggest upgrade for your spec; if nothing is an upgrade, whatever sells for most.
function A.bestReward()
  local n = GetNumQuestChoices and GetNumQuestChoices() or 0
  if n <= 1 then return n == 1 and 1 or nil, nil end
  local ctx = ns.state and ns.state.ctx
  local best, bestGain, bestWhy
  local cash, cashValue = nil, 0
  for i = 1, n do
    local link = GetQuestItemLink and GetQuestItemLink("choice", i)
    local _, _, qty = GetQuestItemInfo("choice", i)
    if link then
      local item = ns.Items.describe(link)
      if ctx and ctx.weights and item and not item.unusable then
        local ok, r = pcall(ns.Engine.compare, ctx, item, true) -- quick: the reward window can't wait for a full run
        if ok and r and r.pct and r.pct > 0.05 and (not bestGain or r.pct > bestGain) then
          best, bestGain = i, r.pct
          bestWhy = r.kind == "dps" and string.format("+%.1f DPS (%+.1f%%)", r.gain, r.pct) or string.format("%+.1f%% for %s", r.pct, ctx.specName or "your spec")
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

local glow
local function highlight(index)
  local names = { "QuestInfoRewardsFrameQuestInfoItem", "QuestInfoItem", "QuestRewardItem" }
  local btn
  for _, base in ipairs(names) do btn = _G[base .. index]; if btn then break end end
  if not btn then return end
  if not glow then
    glow = CreateFrame("Frame", nil, UIParent)
    glow.tex = glow:CreateTexture(nil, "OVERLAY")
    glow.tex:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    glow.tex:SetBlendMode("ADD")
    glow.tex:SetAllPoints()
  end
  glow:SetParent(btn); glow:ClearAllPoints(); glow:SetAllPoints(btn); glow:SetFrameLevel((btn:GetFrameLevel() or 1) + 2); glow:Show()
end

ns.on("QUEST_COMPLETE", function()
  local s = S()
  if glow then glow:Hide() end
  local n = GetNumQuestChoices and GetNumQuestChoices() or 0
  local title = GetTitleText and GetTitleText()
  if n > 1 then
    local pick, why = A.bestReward()
    if pick and s.highlightReward ~= false then
      highlight(pick)
      local link = GetQuestItemLink and GetQuestItemLink("choice", pick)
      ns.print("best reward: " .. (link or ("choice " .. pick)) .. (why and (" - " .. why) or ""))
    end
    if not pick and why and s.autoReward then ns.print("reward: " .. why .. ". Choose one yourself.") end
    if pick and s.autoReward and not paused() and allowed(title) then
      ns.after(0.2, function() if GetQuestReward then GetQuestReward(pick) end end)
    end
  elseif s.autoTurnIn and not paused() and allowed(title) then
    ns.after(0.2, function() if GetQuestReward then GetQuestReward(n == 1 and 1 or nil) end end)
  end
end)
