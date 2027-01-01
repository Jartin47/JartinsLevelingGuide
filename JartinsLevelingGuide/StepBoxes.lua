-- StepBoxes.lua: what to do now, in boxes above the guide's window (the owner, 2026-12-30: "telling you exactly what to do"). The arrow's step
-- first, then the quests of your log that can be done at the same time ("like the riverglades murlocs": res.together, Nav.lua). Four at most.
-- No button of the game's secure kind sits in here (Actions.lua has those), so the boxes change in a fight as well.
local _, ns = ...
local N, UI, A = ns.Nav, ns.UI, ns.Assist
local C = UI.COLORS
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil
local B = {}
ns.Boxes = B
B.MOST = 4
local GAP, PAD = 3, 8
local boxes = {}

-- "Go in. Then on." -> "Go in.", "Then on."
local function split(t)
  local at = t:find("[%.!]%s+%u")
  if not at then return t, "" end
  return t:sub(1, at), (t:sub(at + 1):gsub("^%s+", ""))
end
B.split = split

-- the steps that get a box
function B.steps(cur)
  local out, seen = {}, {}
  local function put(st)
    local id = st and (st.a == "do" and st.qk or st)
    if st and not seen[id] and #out < B.MOST then seen[id] = true; out[#out + 1] = st end
  end
  if not (cur and cur.step) then return out end
  put(cur.step)
  for _, st in ipairs(cur.together or {}) do put(st) end
  return out
end
-- what a box says: what to do in plain words, how far you are, and for the arrow's step the guide's own hints
function B.text(st, main)
  local t, hint = {}, nil
  local function add(s) if s and s ~= "" then t[#t + 1] = s end end
  local p = N.place(st) or {}
  if st.a == "accept" or st.a == "turnin" then
    add((st.a == "accept" and "Pick up " or "Turn in ") .. C.GOLD .. (st.q or "a quest") .. "|r" .. (p.npc and ((st.a == "accept" and " from " or " to ") .. C.GREEN .. p.npc .. "|r") or ""))
    add(ns.Drops and ns.Drops.line(st))
    hint = st.text
  elseif st.a == "do" and st.q then
    add(C.GOLD .. st.q .. "|r")
    local orders, plain = A.orders(st)
    if plain and st.text then -- (the game only counts something: the guide's words say what to do)
      local first
      first, hint = split(st.text)
      add(first)
    else hint = st.text end
    for _, o in ipairs(orders or {}) do add((o.now and C.GOLD .. "> |r" or "") .. o.text .. (o.count and ("  " .. C.GOLD .. o.count .. "|r") or "") .. (o.zone and (C.GREY .. "  " .. o.zone .. "|r") or "")) end
  else
    add(st.text or UI.goal(st))
  end
  for _, g in ipairs(st.goods and ns.Supply.lines(st) or {}) do if not g.done then add(g.text .. C.GREY .. "  " .. g.quests .. "|r") end end
  if main then
    if hint and hint ~= "" then add(C.GREY .. hint .. "|r") end
    local way = UI.wayIn(st, p)
    if way then add(C.GREY .. way .. "|r") end
  end
  return table.concat(t, "\n")
end

local function make(T, i)
  local b = CreateFrame("Button", "JLGStepBox" .. i, T, BD)
  UI.backdrop(b)
  if i == 1 and b.SetBackdropBorderColor then b:SetBackdropBorderColor(1, 0.82, 0, 0.9) end -- (the arrow's)
  b.text = UI.text(b)
  if b.text.SetSpacing then b.text:SetSpacing(2) end
  b.text:SetPoint("TOPLEFT", PAD, -PAD + 1)
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function() T:GetScript("OnDragStart")(T) end)
  b:SetScript("OnDragStop", function() T:GetScript("OnDragStop")(T) end)
  b:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then return UI.openTrackerMenu() end
    local st = b.step
    if i == 1 and st and (st.a == "note" or st.a == "go") then N.markDone(st) end -- (a quest's step ticks itself)
  end)
  b:SetScript("OnEnter", function(self)
    local st = self.step
    if not st or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(st.arc.title, 1, 0.82, 0)
    GameTooltip:AddLine(UI.stepText(st), 1, 1, 1, true)
    GameTooltip:AddLine((i == 1 and (st.a == "note" or st.a == "go") and "Click: done.  " or "") .. "Right-click: the menu (done, skip, zone, quest chains).", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:Hide()
  return b
end
-- one above the other on top of the window, as wide as it is; under it where the screen ends above; beside it, on the side with more room,
-- where a tall window leaves no room for them either way
function B.lay(T)
  local w, high, shown = tonumber(T:GetWidth()) or UI.STD_W, 0, {}
  for _, b in ipairs(boxes) do
    if b.step then
      UI.fit(b.text)
      b.text:SetWidth(w - 2 * PAD)
      b:SetSize(w, math.max(26, (b.text:GetStringHeight() or 12) + 2 * PAD - 2))
      high = high + b:GetHeight() + GAP
      shown[#shown + 1] = b
    end
  end
  local top, screen = tonumber(T.GetTop and T:GetTop()), tonumber(UIParent:GetHeight())
  local over = top and screen and top + high > screen
  local under = over and (tonumber(T:GetBottom()) or 0) > high
  local left, wide = tonumber(T.GetLeft and T:GetLeft()), tonumber(UIParent:GetWidth())
  local beside = over and not under and left and wide and (left > wide - left - w and "left" or "right") or nil
  local y = under and 0 or high
  if beside then y = math.min(math.max(0, high - GAP - top), screen - top) end -- (level with the window's top, or higher where the screen ends below)
  for _, b in ipairs(shown) do
    b:ClearAllPoints()
    if beside then b:SetPoint("TOPLEFT", T, "TOPLEFT", beside == "left" and -w - GAP or w + GAP, y); y = y - b:GetHeight() - GAP
    elseif under then y = y + GAP; b:SetPoint("TOPLEFT", T, "BOTTOMLEFT", 0, -y); y = y + b:GetHeight()
    else b:SetPoint("TOPLEFT", T, "TOPLEFT", 0, y); y = y - b:GetHeight() - GAP end
  end
  B.under, B.beside, B.high = under or false, beside or false, high
end
function B.refresh(T, cur, on)
  local list = on and B.steps(cur) or {}
  for i = 1, math.max(#list, #boxes) do
    local st = list[i]
    boxes[i] = boxes[i] or make(T, i)
    boxes[i].step = st
    if st then boxes[i].text:SetText(B.text(st, i == 1)); boxes[i]:Show() else boxes[i]:Hide() end
  end
  B.lay(T)
  return list
end
B.list = boxes
