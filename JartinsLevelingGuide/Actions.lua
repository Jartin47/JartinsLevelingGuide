-- Actions.lua: two small panels to click on (the owner, 2026-12-30). Active Targets has everybody the steps in hand want: a click targets that one
-- and puts a raid mark on it. Active Items has what a quest in hand wants used: a click uses it out of your bags.
-- The buttons are the game's secure ones: an addon can't make, show, hide, move or change one in a fight. What changes then waits for its end.
-- Nothing else of the guide hangs on these two windows, since a window with such a button in it is as locked as the button is.
local ADDON, ns = ...
local N, UI, A = ns.Nav, ns.UI, ns.Assist
local C = UI.COLORS
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil
local Act = {}
ns.Actions = Act

local SIZE, GAP, EDGE, HEAD, LEAST = 32, 4, 7, 20, 92
local SMALL = 0.9 -- "10% smaller" (the owner, 2026-12-31, first of Active Targets, then of Active Items too): the buttons, the rims and the title
Act.TARGETS, Act.ITEMS = 8, 4 -- so many buttons a panel has (in a town up to ten are to be talked to at once; more than eight very seldom)
local LEAST_FOES = 2 -- (so many of the creatures you are at keep theirs, however many there are to talk to)
local SWORD, SPEECH, BAG = "Interface\\Icons\\INV_Sword_04", "Interface\\GossipFrame\\GossipGossipIcon", "Interface\\Icons\\INV_Misc_Bag_08"
local function S() return ns.db.settings end
local function locked() return InCombatLockdown and InCombatLockdown() or false end
local function ask(f, ...) -- what the client says, or nil: a call it doesn't know, or an answer it keeps to itself
  if type(f) ~= "function" then return nil end
  local r = { pcall(f, ...) }
  if not r[1] then return nil end
  return ns.plain(r[2]), ns.plain(r[3]), ns.plain(r[4]), ns.plain(r[5]), ns.plain(r[6]), ns.plain(r[7])
end

-- ---------- the raid mark ----------
-- Every one of them but the skull (the owner, 2026-12-30: "Use all the raid marker except skull, and always place them in a group"): each button
-- has its own, for people from the star up, for enemies from the cross down.
local PEOPLE, FOES = { 1, 2, 3, 4, 5, 6, 7 }, { 7, 6, 5, 4, 3, 2, 1 }
function Act.marks() return S().marks ~= false end
local function marked(list)
  local taken = {}
  for _, w in ipairs(list) do
    w.mark = nil
    for _, m in ipairs(w.kind == "kill" and FOES or PEOPLE) do if not taken[m] then taken[m] = true; w.mark = m; break end end
  end
  return list
end
-- Your target is cleared first, so that nobody else gets the mark when the one wanted isn't near; the old mark comes off before the new one,
-- since one set twice comes off again. In a fight, with nobody of that name near (a button may be of the step before then), your own target
-- comes back.
function Act.macro(name, mark)
  local t, tm = "/cleartarget\n/targetexact " .. name, _G.SLASH_TARGET_MARKER1
  if tm and mark and Act.marks() then t = t .. "\n" .. tm .. " [exists] 0\n" .. tm .. " [exists,nodead] " .. mark end
  return t .. "\n/targetlasttarget [combat,noexists]"
end

-- ---------- what there is to use ----------
-- Something has to be used before the next boss falls: the quest that follows wants what that boss drops.
--   quest = the one in your log, have = all of these in your bags, use = then this
Act.NOW = {
  { quest = 2201, have = { 7669, 7670, 7671 }, use = 7667, name = "Talvash's Phial of Scrying", -- (Find the Gems, Uldaman)
    text = "Use Talvash's Phial of Scrying from your inventory to complete this quest NOW and BEFORE you fight Archaedas" },
}
local function count(id) return tonumber((ask(C_Item and C_Item.GetItemCount or GetItemCount, id))) or 0 end
local function inLog(list, id) for _, q in ipairs(list) do if q.id == id then return q end end end
function Act.due(list) -- the one of these that is due now
  for _, e in ipairs(Act.NOW) do
    if inLog(list, e.quest) then
      local all = true
      for _, id in ipairs(e.have) do if count(id) < 1 then all = false; break end end
      if all then return e end
    end
  end
end
local function bags() -- what of your bags can be used: { id, name }
  local out, seen = {}, {}
  for bag = 0, 5 do
    for slot = 1, tonumber((ask(ns.bagSlots, bag))) or 0 do
      local link = ask(ns.bagLink, bag, slot)
      local id, name = tostring(link or ""):match("item:(%d+).-%[(.-)%]")
      id = tonumber(id)
      if id and not seen[id] then
        seen[id] = true
        out[#out + 1] = { id = id, name = name }
      end
    end
  end
  return out
end
local function usable(id) return ask(C_Item and C_Item.GetItemSpell or GetItemSpell, id) ~= nil end
local function questItem(id)
  local _, _, _, _, _, class = ask(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant, id)
  return class == 12
end
-- a quest's item to use: the one the game itself puts beside the quest; else a quest item of yours with a use, which the quest's lines or
-- the guide's words for the step name. None rather than a wrong one.
local function itemOf(q, st, held)
  -- (where the quest stands in the log now: one you have just taken moves the others, and the list the guide holds is a moment old)
  local at = tonumber((ask(C_QuestLog and C_QuestLog.GetLogIndexForQuestID or GetQuestLogIndexByID, q.id)))
  local link, icon, _, late = ask(GetQuestLogSpecialItemInfo, at and at > 0 and at or q.index)
  local id = tonumber(tostring(link or ""):match("item:(%d+)"))
  if id then
    if q.complete and not late then return nil end
    return { id = id, name = tostring(link):match("%[(.-)%]"), icon = icon }
  end
  if q.complete then return nil end
  local words = tostring(st.text or "")
  for _, o in ipairs(A.objectives(st) or {}) do if not o.done then words = words .. "\n" .. o.text end end
  words = words:lower()
  for _, it in ipairs(held) do
    if #it.name > 3 and words:find(it.name:lower(), 1, true) and questItem(it.id) and usable(it.id) then return { id = it.id, name = it.name } end
  end
end
-- the steps in hand: the arrow's own, what is done along with it, then those of the gold lines that are done around here
function Act.steps(cur)
  local out, seen = {}, {}
  local function put(st) if st and not seen[st] then seen[st] = true; out[#out + 1] = st end end
  if cur then
    put(cur.step)
    for _, st in ipairs(cur.together or {}) do put(st) end
    for _, k in ipairs({ "classSide", "dungeonSide", "side" }) do if cur[k] and N.isHere(cur[k]) then put(cur[k]) end end
  end
  return out
end
function Act.items(cur)
  local out, seen, list, held = {}, {}, N.log or ns.readQuestLog(), bags()
  local function put(it, st)
    if it and it.id and not seen[it.id] and #out < Act.ITEMS and count(it.id) > 0 then
      seen[it.id] = true
      it.step = st
      out[#out + 1] = it
    end
  end
  local now = Act.due(list)
  if now then put({ id = now.use, name = now.name }) end
  for _, st in ipairs(Act.steps(cur)) do
    local use = st.a == "accept" and (N.place(st) or {}).use -- (what starts a quest is in your bags)
    if use then for _, it in ipairs(held) do if st.dropId and it.id == st.dropId or not st.dropId and it.name == use then put({ id = it.id, name = it.name }, st) end end end
    for _, id in ipairs(ns.Tools and ns.Tools.items(st) or {}) do put({ id = id }, st) end -- (what is to be used where the arrow leads: Tools.lua)
    local q = st.a ~= "accept" and N.entryOf(st, list)
    if q then put(itemOf(q, st, held), st) end
  end
  return out
end

-- ---------- the panels ----------
local panels = {}
local faces, faceN = {}, 0 -- name -> the picture of somebody once seen: { tex, at = when it was taken, on = the button that wears it }
local FACES = 40 -- so many are kept: the game never gives a texture back, so the one taken longest ago is used again
local function drag(f, key)
  f:SetScript("OnDragStart", function(self) if not locked() then self.moving = true; self:StartMoving() end end)
  local function drop(self)
    if not self.moving then return end
    self.moving = nil
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint()
    ns.char.ui[key] = { point, rel, x, y }
  end
  f:SetScript("OnDragStop", drop)
  f.drop = drop
end
local function tip(b)
  local e = b.entry
  if not (e and GameTooltip) then return end
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
  if b.item then
    if not (GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, e.id)) then GameTooltip:AddLine(e.name or "", 1, 1, 1) end
    GameTooltip:AddLine("Click: use it", 0.6, 0.6, 0.6)
  else
    local kill = e.kind == "kill"
    GameTooltip:AddLine(e.shown, kill and 1 or 0.25, kill and 0.25 or 1, 0.25)
    if e.about then GameTooltip:AddLine(e.about, 1, 0.82, 0) end
    GameTooltip:AddLine("Click: target" .. (Act.marks() and " and mark" or ""), 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end
local function build(kind, title, n, key, default)
  if locked() then Act.pending = true; return nil end
  local f = CreateFrame("Frame", kind == "item" and "JLGActiveItems" or "JLGActiveTargets", UIParent, BD)
  UI.backdrop(f); UI.movable(f, key); drag(f, key)
  UI.loadPos(f, key, default)
  f:SetClampedToScreen(true)
  f:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then UI.openTrackerMenu() end end)
  f.title = UI.text(f, nil, false)
  f.title:SetPoint("TOP", 0, -5); f.title:SetText(C.WHITE .. title .. "|r")
  f.buttons, f.scale = {}, SMALL
  if f.title.SetTextScale then pcall(f.title.SetTextScale, f.title, f.scale) end -- (the font itself is left alone)
  for i = 1, n do
    local ok, b = pcall(CreateFrame, "Button", (kind == "item" and "JLGItemButton" or "JLGTargetButton") .. i, f, "SecureActionButtonTemplate")
    if not ok or not b then ns.db.api[kind .. "Panel"] = "no secure button"; f:Hide(); return false end
    b:SetSize(SIZE * f.scale, SIZE * f.scale)
    b.item = kind == "item"
    b.face = b:CreateTexture(nil, "ARTWORK"); b.face:SetAllPoints()
    if b.item then
      b.many = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall"); b.many:SetPoint("BOTTOMRIGHT", -1, 1)
      local got, cd = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
      if got and cd then cd:SetAllPoints(); b.cd = cd end
    end
    if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD") end
    b:RegisterForClicks("AnyUp", "AnyDown") -- (the template acts on the one the game's key-down setting asks for)
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:Hide()
    f.buttons[i] = b
  end
  f:Hide()
  return f
end
local function panel(kind)
  if panels[kind] == nil then
    if kind == "item" then panels.item = build("item", "Active Items", Act.ITEMS, "itemsPos", { "BOTTOM", UIParent, "BOTTOM", -170, 270 })
    else panels.target = build("target", "Active Targets", Act.TARGETS, "targetsPos", { "BOTTOM", UIParent, "BOTTOM", -330, 270 }) end
  end
  return panels[kind]
end
Act.panel = panel
-- somebody wanted is in sight: their picture for the button (a picture may change in a fight, a button may not)
function Act.seen(name, unit)
  if not SetPortraitTexture or faces[name] and faces[name].at and GetTime() - faces[name].at < 60 then return end
  for _, b in ipairs(panels.target and panels.target.buttons or {}) do
    if b.entry and b.entry.name == name then
      local e = faces[name]
      if not e then
        local old
        if faceN >= FACES then
          for who, x in pairs(faces) do if not (x.on and x.on:IsShown()) and (not old or (x.at or 0) < (faces[old].at or 0)) then old = who end end
        end
        e = { tex = old and faces[old].tex or b:CreateTexture(nil, "ARTWORK") }
        if old then
          if faces[old].on then faces[old].on.worn = nil end
          faces[old] = nil; e.tex:Hide()
        else faceN = faceN + 1 end
        faces[name] = e
      end
      e.at = pcall(SetPortraitTexture, e.tex, unit) and GetTime() or nil
      if e.at then Act.dress(b) end
      return
    end
  end
end
function Act.dress(b)
  local e, face = b.entry, faces[b.entry.name]
  if b.worn and b.worn ~= face and b.worn.on == b then b.worn.tex:Hide(); b.worn.on = nil end -- (another button may wear it by now)
  b.worn = face and face.at and face or nil
  if b.worn then
    b.worn.on = b
    b.worn.tex:SetParent(b); b.worn.tex:ClearAllPoints(); b.worn.tex:SetAllPoints(b); b.worn.tex:Show()
    b.face:Hide()
  else
    b.face:SetTexture(e.kind == "kill" and SWORD or SPEECH)
    b.face:Show()
  end
end
local ROW = 4 -- (so many side by side; more stand in a second row, or the window would be as wide as the action bars)
local function lay(f, list, on, set)
  local shown, k = 0, f.scale
  for i, b in ipairs(f.buttons) do
    local e = on and list[i] or nil
    b.entry = e
    if e then
      shown = i
      set(b, e)
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", k * (EDGE + (i - 1) % ROW * (SIZE + GAP)), -k * (HEAD + math.floor((i - 1) / ROW) * (SIZE + GAP)))
      b:Show()
    else b:Hide() end
  end
  if shown == 0 then f:Hide(); return end
  local wide, rows = math.min(shown, ROW), math.ceil(shown / ROW)
  f:SetSize(k * math.max(LEAST, 2 * EDGE + wide * SIZE + (wide - 1) * GAP), k * (HEAD + rows * SIZE + (rows - 1) * GAP + EDGE))
  f:Show()
end
-- Whom the arrow leads to comes first, then everybody else to talk to, the nearest first, then the other creatures; where there are more than buttons,
-- creatures make room for people ("Anyone the player needs to target or talk to", the owner, 2026-12-31). Somebody in another zone gets a button
-- once you are there. The order holds as long as the same are wanted: a button that jumps from under the mouse targets somebody else.
local order, orderOf = {}, nil
function Act.targets()
  local groups, near, sig = { {}, {}, {} }, {}, {}
  local loc, R = ns.readLocation(), ns.Runs
  for _, w in ipairs(A.list()) do
    if w.here ~= false then
      sig[#sig + 1] = w.name .. (w.own and "!" or "") .. w.kind
      near[w] = w.at and loc and loc.x and R and R.between(loc, w.at) or math.huge
      local g = groups[w.own and 1 or w.kind == "kill" and 3 or 2]
      g[#g + 1] = w
      near[#near + 1] = w
    end
  end
  table.sort(sig)
  local key = table.concat(sig, "|")
  local at = {}
  for i, w in ipairs(near) do at[w] = i end
  table.sort(groups[2], function(a, b)
    if orderOf == key and order[a.name] ~= order[b.name] then return (order[a.name] or 99) < (order[b.name] or 99) end
    if near[a] ~= near[b] then return near[a] < near[b] end
    return at[a] < at[b]
  end)
  if orderOf ~= key then orderOf, order = key, {}; for i, w in ipairs(groups[2]) do order[w.name] = i end end
  local others, room, out = #groups[2], Act.TARGETS, {}
  local function put(list, most) for _, w in ipairs(list) do if #out < most then out[#out + 1] = w end end end
  local foes = 0
  for _, w in ipairs(groups[1]) do if w.kind == "kill" then foes = foes + 1 end end
  local most = foes > 0 and math.max(room - others, math.min(#groups[1], LEAST_FOES + #groups[1] - foes)) or room
  -- (somebody the arrow's own quest has you speak with keeps a button, however many creatures stand before them)
  local first, left = {}, math.min(most, room) - (#groups[1] - foes)
  for _, w in ipairs(groups[1]) do if w.kind ~= "kill" or left > 0 then first[#first + 1] = w; if w.kind == "kill" then left = left - 1 end end end
  put(first, most)
  put(groups[2], room); put(groups[3], room)
  return marked(out)
end
function Act.cooldowns()
  for _, b in ipairs(panels.item and panels.item.buttons or {}) do
    if b.entry and b.cd then
      local from, secs = ask(C_Item and C_Item.GetItemCooldown or C_Container and C_Container.GetItemCooldown or GetItemCooldown, b.entry.id)
      if tonumber(from) and tonumber(secs) then b.cd:SetCooldown(from, secs) end
    end
  end
end
function Act.refresh()
  if not ns.char then return end
  if locked() then Act.pending = true; return end
  Act.pending = nil
  local cur = N.held() or N.latest()
  local up = not ns.char.ui.trackerHidden -- (the guide's window put away: these two as well)
  local T, I = panel("target"), panel("item")
  if T then
    lay(T, Act.targets(), up and S().targetPanel ~= false, function(b, e)
      local m = Act.macro(e.shown, e.mark)
      if b.macro ~= m then b.macro = m; b:SetAttribute("type", "macro"); b:SetAttribute("macrotext", m) end
      Act.dress(b)
    end)
  end
  if I then
    lay(I, up and S().itemPanel ~= false and Act.items(cur) or {}, true, function(b, e)
      local what = "item:" .. e.id
      if b.what ~= what then b.what = what; b:SetAttribute("type", "item"); b:SetAttribute("item", what) end
      b.face:SetTexture(e.icon or ask(C_Item and C_Item.GetItemIconByID or GetItemIcon, e.id) or BAG)
      local n = count(e.id)
      b.many:SetText(n > 1 and tostring(n) or "")
    end)
    Act.cooldowns()
  end
end
local waits
ns.on("BAG_UPDATE_DELAYED", function()
  if waits then return end
  waits = true
  ns.after(0.3, function() waits = nil; Act.refresh(); if ns.Ask and ns.char then ns.Ask.now() end end)
end)
ns.on("BAG_UPDATE_COOLDOWN", Act.cooldowns)
ns.on("PLAYER_REGEN_DISABLED", function() for _, f in pairs(panels) do if f and f.moving then f:drop() end end end) -- (the last moment to let go of it)
ns.on("PLAYER_REGEN_ENABLED", function() if Act.pending then Act.refresh() end end)
