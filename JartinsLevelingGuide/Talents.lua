-- Talents.lua: the talent planner. Plan your build point by point, in the order you'll take it.
-- The tree with most planned points is your future spec, and gear advice (bags, tooltips, quest rewards)
-- follows it, so the guide keeps gear you'll want later instead of what suits your current points. (While the gear
-- suggestions are hidden the talent advice and the question about your trainer still do.)
-- The planned order also drives "next talent" advice as you level. Talent trees come from the game itself,
-- so every class works with nothing written by hand.
local _, ns = ...
local T = {}
ns.Talents = T
local UI = ns.UI
local C = UI.COLORS

T.MAX_POINTS = 51 -- level 60: one point a level from 10

-- ---------- the game's talent trees ----------
-- read by Core (ns.talentTrees): the classic talent API, or Forever's trait tree with its three classic groups
function T.trees()
  return (ns.talentTrees())
end

-- ---------- the plan ----------
local function plan()
  if not ns.char then return { order = {} } end
  local _, class = UnitClass("player")
  local p = ns.char.plan
  if not p or p.class ~= class then
    p = { class = class, order = {}, useForGear = true }
    ns.char.plan = p
  end
  p.order = p.order or {}
  return p
end
T.plan = plan
local function key(t, i) return t .. ":" .. i end
local function split(k) local t, i = k:match("^(%d+):(%d+)$"); return tonumber(t), tonumber(i) end

-- replay an order; returns ranks[t][i], spent[t], total, and the first invalid position (or nil)
function T.replay(order, trees)
  local ranks, spent, total = {}, {}, 0
  for n, k in ipairs(order) do
    local t, i = split(k)
    local tree = t and trees[t]
    local tal = tree and tree.talents[i]
    if not tal then return ranks, spent, total, n, "unknown talent" end
    ranks[t] = ranks[t] or {}
    local r = ranks[t][i] or 0
    if r >= tal.max then return ranks, spent, total, n, tal.name .. " is already at full rank" end
    if total >= T.MAX_POINTS then return ranks, spent, total, n, "all " .. T.MAX_POINTS .. " points are planned" end
    if (spent[t] or 0) < (tal.tier - 1) * 5 then
      return ranks, spent, total, n, string.format("%s needs %d points in %s first", tal.name, (tal.tier - 1) * 5, tree.name or "this tree")
    end
    if tal.prereq then
      for j, other in pairs(tree.talents) do
        if other.tier == tal.prereq.tier and other.col == tal.prereq.col and (ranks[t][j] or 0) < other.max then
          return ranks, spent, total, n, tal.name .. " needs " .. other.name .. " at full rank first"
        end
      end
    end
    ranks[t][i] = r + 1
    spent[t] = (spent[t] or 0) + 1
    total = total + 1
  end
  return ranks, spent, total
end

function T.add(t, i)
  local p, trees = plan(), T.trees()
  p.order[#p.order + 1] = key(t, i)
  local _, _, _, bad, why = T.replay(p.order, trees)
  if bad then table.remove(p.order); return false, why end
  p.guide = nil -- no longer the build as the guide gave it
  T.changed()
  return true
end
-- take back the last planned point of a talent, if nothing planned later depends on it
function T.remove(t, i)
  local p, trees = plan(), T.trees()
  local k = key(t, i)
  for n = #p.order, 1, -1 do
    if p.order[n] == k then
      table.remove(p.order, n)
      local _, _, _, bad = T.replay(p.order, trees)
      if bad then table.insert(p.order, n, k); return false, "talents planned after it depend on it" end
      p.guide = nil
      T.changed()
      return true
    end
  end
  return false, "no planned points there"
end
function T.clear() local p = plan(); p.order = {}; p.guide = nil; T.changed() end
-- start from the talents you have now (lowest tiers first, so the order stays valid)
function T.fromCurrent()
  local trees = T.trees()
  local order = {}
  for tier = 1, 11 do
    for t, tree in ipairs(trees) do
      for i, tal in pairs(tree.talents) do
        if tal.tier == tier then for _ = 1, tal.rank do order[#order + 1] = key(t, i) end end
      end
    end
  end
  local p = plan()
  p.order = order
  p.guide = nil
  T.changed()
end

-- ---------- the guide's builds ----------
-- Leveling builds for a class (yours if none is given): the guide's own, worked out with its combat simulators
-- (TalentPaths.lua), the class's leveling spec first. A class or spec the simulators have not finished has none.
-- Each: name, tree (where most points go), pick, own, split ("8/34/9"), names (a talent name per point).
local buildCache = {}
function T.guideBuilds(class)
  if not class then local _; _, class = UnitClass("player") end
  if not class then return {} end
  if buildCache[class] then return buildCache[class] end
  local out = {}
  for _, b in ipairs(ns.TalentPaths and ns.TalentPaths[class] or {}) do
    local names = {}
    for i = 1, #b.order, 2 do for _ = 1, b.order[i + 1] do names[#names + 1] = b.order[i] end end
    local e = { name = b.name, tree = b.tree, pick = b.pick, own = b.own, split = b.split, names = names }
    if b.pick then table.insert(out, 1, e) else out[#out + 1] = e end
  end
  buildCache[class] = out
  return out
end
-- the build that puts most of its points into this tree
function T.pathFor(class, tree)
  for _, b in ipairs(T.guideBuilds(class)) do if b.tree == tree then return b end end
  return nil
end
-- what that build has by this level that you lack: { { name, have, want }, ... } in the order it takes them.
-- With no point spent yet the tree is only the class's usual one (Specs.lua), so where that tree has no build
-- the build offered first is followed. Once a point is spent, a tree without a build gets no advice.
function T.pathAdvice(class, tree, level, ranks)
  local b = T.pathFor(class, tree)
  if not b then
    for _, rank in pairs(ranks or {}) do if rank > 0 then return nil end end
    b = T.guideBuilds(class)[1]
    if not b then return nil end
  end
  local pts = math.max(0, math.min(#b.names, (level or 0) - 9))
  local want, first, out = {}, {}, {}
  for i = 1, pts do
    local name = b.names[i]
    want[name] = (want[name] or 0) + 1
    first[name] = first[name] or i
  end
  for name, rank in pairs(want) do
    local have = ranks and ranks[name] or 0
    if have < rank then out[#out + 1] = { name = name, have = have, want = rank, at = first[name] } end
  end
  table.sort(out, function(a, c) return a.at < c.at end)
  return out
end
-- Load a guide build into the plan, matched to the game's talents by name. n: which build; without it, the one
-- after the build loaded last (the first time, the recommended one). Returns true, the build and how many of
-- its points the game's trees took.
function T.fromGuide(n)
  local builds = T.guideBuilds()
  if #builds == 0 then return false end
  local p = plan()
  if not n then
    n = 1
    for i, b in ipairs(builds) do if b.name == p.guide then n = i % #builds + 1 end end
  end
  local b = builds[n]
  if not b then return false end
  local trees = T.trees()
  local where = {}
  for t, tree in ipairs(trees) do for i, tal in pairs(tree.talents) do where[tal.name] = key(t, i) end end
  local order = {}
  for _, name in ipairs(b.names) do if where[name] then order[#order + 1] = where[name] end end
  local _, _, _, bad = T.replay(order, trees)
  if bad then for k = #order, bad, -1 do order[k] = nil end end
  if #order == 0 then return false end
  p.order = order
  p.guide = b.name
  T.changed()
  return true, b, #order
end

-- the future spec: the tree with most planned points
function T.spec(trees)
  local p = plan()
  if #p.order == 0 then return nil end
  local _, spent = T.replay(p.order, trees or T.trees())
  local _, class = UnitClass("player")
  local c = ns.Specs.CLASSES[class]
  local best, bestPts
  for t, n in pairs(spent) do if not bestPts or n > bestPts then best, bestPts = t, n end end
  return c and best and c.trees[best] or nil, spent
end
-- what Engine asks: the planned spec and planned ranks by talent name, when the plan drives gear advice
-- trees: the game's trees if the caller has just read them (reading them is the costly part)
function T.active(trees)
  local p = plan()
  if not p.useForGear or #p.order == 0 then return nil end
  trees = trees or T.trees()
  local ranks = T.replay(p.order, trees)
  local byName = {}
  for t, list in pairs(ranks) do for i, r in pairs(list) do byName[trees[t].talents[i].name] = r end end
  return { spec = (T.spec(trees)), ranks = byName, points = #p.order }
end
-- the next talents to take, following the plan's order: { {name, have, want}, ... } (want = planned rank)
function T.nextPicks(maxCount, trees)
  local p = plan()
  trees = trees or T.trees()
  local out, seen, cum = {}, {}, {}
  for _, k in ipairs(p.order) do
    local t, i = split(k)
    local tal = trees[t] and trees[t].talents[i]
    if tal then
      cum[k] = (cum[k] or 0) + 1
      if cum[k] > tal.rank then
        if seen[k] then seen[k].want = cum[k]
        elseif #out < (maxCount or 3) then
          seen[k] = { name = tal.name, have = tal.rank, want = cum[k] }
          out[#out + 1] = seen[k]
        end
      end
    end
  end
  return out
end

-- ---------- window ----------
local win
local BTN, GAP, COLS, TIERS = 30, 36, 4, 7
local over -- the talent button under the mouse
-- what the talent does: at the rank you have, at the next one, and at the planned one if that is further up
local function effects(tal, planned)
  local now, want, some = tal.rank or 0, {}, false
  if now > 0 then want[#want + 1] = { now, "you have this" } end
  if now < tal.max then want[#want + 1] = { now + 1, now > 0 and "next" or nil } end
  if planned > now + 1 then want[#want + 1] = { planned, "planned" } end
  for _, w in ipairs(want) do
    local text, exact = ns.talentEffect(tal, w[1])
    if text then
      some = true
      if exact and tal.max > 1 then
        GameTooltip:AddLine("Rank " .. w[1] .. (w[2] and (" (" .. w[2] .. ")") or "") .. ":", 0.6, 0.6, 0.6)
      end
      local has = w[1] <= now
      GameTooltip:AddLine(text, has and 0.3 or 1, has and 1 or 0.82, has and 0.3 or 0, true)
      if not exact then break end -- the same words for every rank
    end
  end
  if not some then GameTooltip:AddLine("The game is still loading what it does.", 0.6, 0.6, 0.6, true) end
end
local function tip(self)
  if not GameTooltip then return end
  over = self
  local tal, trees = self.tal, T.trees()
  local ranks = T.replay(plan().order, trees)
  local planned = ranks[self.t] and ranks[self.t][self.i] or 0
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  -- a 1.x client has the whole tooltip ready: name, rank, what it does now and at the next rank
  local ready = ns.talentAPI == "classic" and GameTooltip.SetTalent and pcall(GameTooltip.SetTalent, GameTooltip, self.t, tal.index or self.i)
  if not ready then GameTooltip:AddLine(tal.name) end
  GameTooltip:AddLine(string.format("Now: %d / %d    Planned: %d / %d", tal.rank, tal.max, planned, tal.max), 1, 1, 1)
  if not ready then effects(tal, planned) end
  GameTooltip:AddLine("Left-click: plan a point. Right-click: take one back.", 0.6, 0.6, 0.6, true)
  GameTooltip:Show()
end
local function build()
  local BD = BackdropTemplateMixin and "BackdropTemplate" or nil
  win = CreateFrame("Frame", "JLGTalents", UIParent, BD)
  local W = 3 * (COLS * GAP + 16) + 24
  win:SetSize(W, TIERS * GAP + 150)
  UI.backdrop(win)
  UI.movable(win, "talentsPos")
  UI.loadPos(win, "talentsPos", { "CENTER", UIParent, "CENTER", 0, 40 })
  win:SetFrameStrata("DIALOG")
  win:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "JLGTalents") end
  local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  win.title = UI.text(win, "big")
  win.title:SetPoint("TOPLEFT", 14, -12)
  win.info = UI.text(win)
  win.info:SetPoint("TOPLEFT", 14, -32)
  win.info:SetWidth(W - 28)
  win.cols, win.buttons = {}, {}
  for t = 1, 3 do
    local x = 12 + (t - 1) * (COLS * GAP + 16)
    local head = UI.text(win)
    head:SetPoint("TOPLEFT", x + 4, -60)
    win.cols[t] = head
    win.buttons[t] = {}
  end
  local y0 = -80
  win.useCb = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
  win.useCb:SetSize(24, 24)
  win.useCb:SetPoint("BOTTOMLEFT", 12, 40)
  win.useText = UI.text(win)
  win.useText:SetPoint("LEFT", win.useCb, "RIGHT", 2, 0)
  win.useCb:SetScript("OnClick", function(self) plan().useForGear = self:GetChecked() and true or false; T.changed() end)
  local bx = 12
  local function btn(label, w, fn)
    local b = UI.button(win, label, w, fn)
    b:SetPoint("BOTTOMLEFT", bx, 12)
    bx = bx + w + 4
    return b
  end
  btn("Clear", 60, function() T.clear() end)
  btn("From my talents", 120, function() T.fromCurrent() end)
  win.guideBtn = btn("Guide's build", 110, function()
    local ok, b, placed = T.fromGuide()
    if not ok then return end
    local builds, after = T.guideBuilds(), nil
    for i, x in ipairs(builds) do if x == b and #builds > 1 then after = builds[i % #builds + 1] end end
    ns.print(string.format("Talent plan: the guide's %s leveling build%s, %d points.%s", b.name,
      b.split and (" (" .. b.split .. ")") or "", placed,
      after and (" Click again for " .. after.name .. ".") or ""))
  end)
  win.y0 = y0
  win:Hide()
end
local function talentButton(t, i)
  local b = win.buttons[t][i]
  if b then return b end
  b = CreateFrame("Button", nil, win)
  b:SetSize(BTN, BTN)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.rank = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.rank:SetPoint("BOTTOMRIGHT", 4, -4)
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  b:SetScript("OnClick", function(self, button)
    button = button or arg1
    local ok, why
    if button == "RightButton" then ok, why = T.remove(self.t, self.i) else ok, why = T.add(self.t, self.i) end
    if not ok and why then ns.print("talent plan: " .. why .. ".") end
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then tip(self) end
  end)
  b:SetScript("OnEnter", tip)
  b:SetScript("OnLeave", function() over = nil; if GameTooltip then GameTooltip:Hide() end end)
  b.t, b.i = t, i
  win.buttons[t][i] = b
  return b
end
-- the words for a talent have arrived from the game: show them if the mouse is still there
local function loaded()
  if over and over.tal and win and win:IsShown() and GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(over)) then tip(over) end
end
ns.on("SPELL_TEXT_UPDATE", loaded)
ns.on("SPELL_DATA_LOAD_RESULT", loaded)
function T.refresh()
  if not win or not win:IsShown() then return end
  local p, trees = plan(), T.trees()
  local ranks, spent, total = T.replay(p.order, trees)
  local specName = T.spec()
  win.title:SetText(C.BLUE .. "Talent plan|r")
  local nextList = {}
  for _, n in ipairs(T.nextPicks(3)) do nextList[#nextList + 1] = n.name .. " " .. (n.have + 1) end
  win.info:SetText(string.format("%d / %d points planned.  Future spec: %s%s|r.%s%s", total, T.MAX_POINTS, C.GOLD, specName or "none yet",
    p.guide and ("  Guide build: " .. p.guide .. ".") or "",
    #nextList > 0 and ("  Next: " .. table.concat(nextList, ", ")) or ""))
  for t = 1, 3 do
    local tree = trees[t]
    win.cols[t]:SetText(tree and string.format("%s%s|r  %d", C.GOLD, tree.name or "?", spent[t] or 0) or "")
    for i, tal in pairs(tree and tree.talents or {}) do
      local b = talentButton(t, i)
      b.tal = tal
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 12 + (t - 1) * (COLS * GAP + 16) + (tal.col - 1) * GAP + 4, win.y0 - (tal.tier - 1) * GAP)
      if tal.icon then b.icon:SetTexture(tal.icon) end
      local planned = ranks[t] and ranks[t][i] or 0
      b.rank:SetText(string.format("%d/%d", planned, tal.max))
      if planned >= tal.max then b.icon:SetVertexColor(1, 1, 1); b.rank:SetTextColor(1, 0.82, 0)
      elseif planned > 0 then b.icon:SetVertexColor(1, 1, 1); b.rank:SetTextColor(0.3, 1, 0.3)
      else b.icon:SetVertexColor(0.35, 0.35, 0.35); b.rank:SetTextColor(0.6, 0.6, 0.6) end
      b:Show()
    end
  end
  win.useCb:SetChecked(p.useForGear and true or false)
  win.useText:SetText(ns.Engine.shown() and "Use this plan for gear advice (tooltips, bag upgrades, quest rewards)"
    or "Go by this plan's spec (and for gear advice, once that is on again)")
  if #T.guideBuilds() > 0 then win.guideBtn:Show() else win.guideBtn:Hide() end
end
function T.toggle(force)
  if not win then build() end
  local show = force
  if show == nil then show = not win:IsShown() end
  if show then win:Show(); T.refresh() else win:Hide() end
end
ns.on("CE_GEAR", function() T.refresh() end) -- (the gear suggestions were turned on or off: the line under the trees)
-- the plan changed: redraw and re-check gear against the future spec
function T.changed()
  T.refresh()
  if ns.Engine and ns.Engine.request then ns.Engine.request("talent plan", 0.5) end
end
for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED" }) do
  ns.on(e, function() T.refresh() end)
end
