-- UI.lua: the tracker (the one window that is always on screen) and its right-click menu, the guide panel,
-- item tooltips, slash commands
local _, ns = ...
local UI = {}
ns.UI = UI
local N, E = ns.Nav, ns.Engine
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil

local GOLD, GREY, BLUE, GREEN, WHITE = "|cffffd100", "|cff9d9d9d", "|cff4cc3ff", "|cff40ff40", "|cffffffff"
local VERB = { accept = "Accept", ["do"] = "Complete", turnin = "Turn in", go = "Go to", buy = "Buy from", note = "" }

-- The guide's windows have one outline, light blue.
UI.OUTLINE = { 0.3, 0.45, 0.65, 0.9 }
local function backdrop(f)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.04, 0.07, 0.12, 0.88)
    f:SetBackdropBorderColor(unpack(UI.OUTLINE))
  end
end
-- one of the colours above as the game's numbers: red, green, blue
function UI.rgb(code) return tonumber(code:sub(5, 6), 16) / 255, tonumber(code:sub(7, 8), 16) / 255, tonumber(code:sub(9, 10), 16) / 255 end
-- The size of the tracker's letters, and of its menu's: the height of the small text, 10 as the game has it;
-- headings are two points more. One setting for the account (settings.textSize; nil is the game's own size).
-- text() notes which of the game's fonts a string was made from, and fit() gives it that font at the height
-- chosen. At the game's own size nothing is touched: the strings stay the game's.
local TEXT_STD, TEXT_MIN, TEXT_MAX = 10, 8, 24
UI.TEXT_STD, UI.TEXT_MIN, UI.TEXT_MAX = TEXT_STD, TEXT_MIN, TEXT_MAX
UI.TEXT_SIZES = { 9, 10, 11, 12, 13, 14, 16, 18, 20 }
function UI.textSize()
  local n = ns.db and ns.db.settings and tonumber(ns.db.settings.textSize)
  if not n or n ~= n then return TEXT_STD end
  return math.max(TEXT_MIN, math.min(TEXT_MAX, math.floor(n + 0.5)))
end
local function text(parent, size, wrap)
  local font = size == "big" and "GameFontNormal" or "GameFontHighlightSmall"
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs.jlgFont, fs.jlgBase = font, size == "big" and 12 or 10
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(wrap ~= false) end
  return fs
end
-- a string made by text(), at the size chosen. What the client made of it is noted for the guide's author
-- (JLGDB.api.textFont: "set", or "refused" when the client would not take the font).
local function fit(fs)
  if not fs or not fs.jlgFont or not fs.SetFont then return end
  local file, base, flags
  local obj = _G[fs.jlgFont] -- the game's font as it is now (another addon may have changed its face)
  if type(obj) == "table" and obj.GetFont then file, base, flags = obj:GetFont() end
  local mine, now, mflags
  if fs.GetFont then mine, now, mflags = fs:GetFont() end
  base = tonumber(base) or fs.jlgBase
  now = tonumber(now)
  local want = base + UI.textSize() - TEXT_STD
  if now and math.abs(now - want) < 0.05 then return true end -- as it should be: always so at the game's own size
  if not now and UI.textSize() == TEXT_STD then return true end
  local ok, res = pcall(fs.SetFont, fs, file or mine or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", want, flags or mflags or "")
  local took = ok and res ~= false
  if took and fs.GetFont then
    local _, after = fs:GetFont()
    after = tonumber(after)
    if after and math.abs(after - want) > 0.5 then took = false end
  end
  if ns.db and ns.db.api then ns.db.api.textFont = took and "set" or "refused" end
  return took
end
UI.fit = fit
local function button(parent, label, w, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 60, 22)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end
local function savePos(f, key)
  local point, _, rel, x, y = f:GetPoint()
  ns.char.ui[key] = { point, rel, x, y }
  if key == "trackerPos" and ns.Boxes then ns.Boxes.lay(f) end -- (the boxes look for room anew)
end
local function loadPos(f, key, default)
  local p = ns.char and ns.char.ui[key]
  f:ClearAllPoints()
  if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint(unpack(default)) end
end
local function movable(f, key)
  f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos(self, key) end)
end

UI.backdrop, UI.text, UI.button, UI.movable, UI.loadPos = backdrop, text, button, movable, loadPos
-- turn a texture counter-clockwise by angle (radians); 1.x textures have no SetRotation, so rotate the corners
function UI.rotate(tex, angle)
  if tex.SetRotation and pcall(tex.SetRotation, tex, angle) then return end
  local c, s = math.cos(angle), math.sin(angle)
  local function corner(ux, uy) return 0.5 + c * ux - s * uy, 0.5 + s * ux + c * uy end
  local ulx, uly = corner(-0.5, -0.5)
  local llx, lly = corner(-0.5, 0.5)
  local urx, ury = corner(0.5, -0.5)
  local lrx, lry = corner(0.5, 0.5)
  tex:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
end
UI.COLORS = { GOLD = GOLD, GREY = GREY, BLUE = BLUE, GREEN = GREEN, WHITE = WHITE }

-- the objective in a few words (under the arrow, in the guide's questions)
local DO = { accept = "Pick up ", turnin = "Turn in ", ["do"] = "Work on " }
function UI.goal(st)
  if not st then return "" end
  local tool = ns.Tools and ns.Tools.order(st, true) -- ("Loot Hexx's Key from Vile Priestess Hexx")
  if tool then return tool end
  if st.q and DO[st.a] then return DO[st.a] .. st.q end
  if st.goods then return ns.Supply.goal(st) end
  if st.path then return "Learn the flight path" elseif st.home then return "Set your hearthstone at " .. st.home end
  local t = tostring(st.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%.:;\n].*", "")
  if #t > 60 then t = t:sub(1, 57):gsub("%s+%S*$", "") .. "..." end
  local p = N.place(st)
  if t == "" then t = p.npc and ("Talk to " .. p.npc) or p.zone and ("Go to " .. p.zone) or "" end
  return t
end
function UI.stepText(st)
  if not st then return "" end
  local parts = {}
  if st.qlevel and st.q then
    parts[#parts + 1] = (N.COLOR[st.diff] or GREY) .. "[" .. (st.qlevelSure and "" or "~") .. st.qlevel .. "]|r"
  end
  local verb = st.box and "" or VERB[st.a] or ""
  if st.q then parts[#parts + 1] = (verb ~= "" and (verb .. " ") or "") .. GOLD .. st.q .. "|r"
  elseif verb ~= "" then parts[#parts + 1] = verb end
  local p = N.place(st)
  if p.npc then
    local prep = (st.a == "accept" and "from ") or (st.a == "turnin" and "to ") or ""
    parts[#parts + 1] = prep .. WHITE .. p.npc .. "|r"
  end
  if p.zone and p.x and st.box ~= true then parts[#parts + 1] = GREY .. string.format("%s (%.0f, %.0f)", p.zone, p.x, p.y) .. "|r"
  elseif p.zone then parts[#parts + 1] = GREY .. p.zone .. "|r" end
  local line = table.concat(parts, " ")
  local drop = ns.Drops and ns.Drops.line(st)
  if drop then line = (line ~= "" and (line .. "\n") or "") .. drop end
  if st.text then line = (line ~= "" and (line .. "\n") or "") .. st.text end
  local way = UI.wayIn(st, p)
  if way then line = line .. "\n" .. way end
  if st.opt then line = line .. GREY .. "  (story extra)|r" end
  if (st.diff == "orange" or st.diff == "red") and N.isDungeonQuest(st) then line = line .. GREY .. "  (dungeon quest)|r" end
  if st.unsure and st.a == "turnin" and not p.real then line = line .. GREY .. "  (turn-in NPC unconfirmed; any turn-in counts)|r" end
  return line
end
-- somebody or something under the ground: where the way in is
function UI.wayIn(st, p)
  local line
  local door = ns.Travel and ns.Travel.doorTo and ns.Travel.doorTo(p)
  if door then
    line = (p.npc and (p.npc .. " is") or "It is") .. " in " .. door.name .. ": the way in is " .. (door.by and door.by .. " " or "") .. "at " ..
      string.format("%.1f, %.1f", door.x, door.y):gsub("%.0", "") .. "."
    local how = door.links and ns.Caves.how(p)
    if how then line = line .. " " .. how end
  elseif type(p.under) == "string" then
    local ways = ns.Caves.ways(p)
    line = (p.npc and (p.npc .. " is") or "It is") .. " in " .. p.under .. (ways and ": " .. ways or "") .. "."
  end
  return line
end

-- the grey mark of a step that waits for your level: for its quest's colour, or for the way there (N.wall)
function UI.laterText(st)
  if not (st.wall and st.holdAt) then return "(later)" end
  return "(from level " .. st.holdAt .. (st.wall == (st.zone or st.arc.zone) and "" or ": the way leads through " .. st.wall) .. ")"
end
-- the same for a step that waits for something else: its dungeon (st.indoors, Nav.lua), a drop, another quest, the quest itself
function UI.waitText(st)
  local q = st.after or st.with
  return st.indoors and "(inside " .. st.indoors .. ")" or st.nowhere and "(when you have it)" or st.fromDrop and "(from a drop)" or q and "(after " .. q .. ")" or "(not in your log)"
end
local function commas(n)
  local s2 = tostring(math.floor(n or 0))
  local k
  repeat s2, k = s2:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return s2
end
function UI.xpLine()
  local x = ns.xpSummary()
  if x.level >= 60 then return GREY .. "Level 60" .. "|r" end
  local parts = { string.format("%sLevel %d|r  %.0f%%  %s%s XP to %d|r", WHITE, x.level, x.pct, GREY, commas(x.toLevel), x.level + 1) }
  if x.questsToLevel then parts[#parts + 1] = GREY .. string.format("about %d quest%s|r", x.questsToLevel, x.questsToLevel == 1 and "" or "s") end
  if x.perHour then parts[#parts + 1] = GREY .. commas(x.perHour) .. " XP/hr|r" end
  if x.restedPct >= 1 then parts[#parts + 1] = BLUE .. string.format("rested %.0f%%", x.restedPct) .. "|r" end
  return table.concat(parts, GREY .. "  /  |r")
end
local function dungeonLine(limit)
  local list = N.dungeons()
  local out = {}
  for i, d in ipairs(list) do
    if i > (limit or 1) then break end
    local tag = d.status == "now" and (GREEN .. "Dungeon now:|r ") or (GOLD .. "Dungeon soon:|r ")
    local ready, need, inside, later = 0, 0, 0, 0
    for _, q in ipairs(d.quests) do
      -- a quest that starts in there, or after another one, can't be fetched first
      if q.state ~= "none" then ready = ready + 1
      elseif q.inside or not q.where or q.where == "" then inside = inside + 1
      elseif q.after then later = later + 1 else need = need + 1 end
    end
    local function quests(n) return n .. (n == 1 and " quest" or " quests") end
    local qtxt = need > 0 and ("pick up " .. quests(need) .. " first") or ready > 0 and (quests(ready) .. " in your log") or nil
    if inside > 0 then qtxt = qtxt and (qtxt .. ", " .. inside .. " more inside") or (quests(inside) .. " inside")
    elseif not qtxt and later > 0 then qtxt = quests(later) .. " after others" end
    qtxt = qtxt and (GREY .. "  " .. qtxt .. "|r") or ""
    out[#out + 1] = string.format("%s%s %s(%d-%d)|r%s", tag, d.name, GREY, d.min, d.max, qtxt)
  end
  return table.concat(out, "\n")
end
UI.dungeonLine = dungeonLine

-- ---------- menu ----------
-- A small menu of the guide's own: rows that act, rows with a tick, rows that open another menu. (The game's
-- menu systems differ between clients, and both run the game's own code as the addon's.) An item:
--   { text, right = "grey text at the right", checked, disabled, info = true (a line to read), title = true,
--     sep = true, func, sub = items, or a function that returns them, stay = true (the menu stays open: a tick to set) }
-- A list longer than the screen is shown a page at a time: the wheel moves it, or its first and last row do.
local menus, catcher = {}, nil
-- a row is as high as its letters need: 18 at the game's own size
local function rowH() return math.max(18, UI.textSize() + 8) end
local function pageRows()
  local h = UIParent.GetHeight and UIParent:GetHeight() or 768
  return math.max(10, math.min(30, math.floor(((type(h) == "number" and h > 0) and h or 768) * 0.8 / rowH())))
end
local function closeMenus(from)
  from = from or 1
  for i = #menus, from, -1 do menus[i]:Hide() end
  if from <= 1 and catcher then catcher:Hide() end
end
UI.closeMenus = closeMenus
local showMenu
local function subItems(it)
  if type(it.sub) == "function" then it.sub = it.sub() end -- worked out once, when first opened
  return it.sub
end
local function plainLen(t)
  return #(tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end
local function menuRow(m, i)
  local r = m.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, m)
  r.check = r:CreateTexture(nil, "ARTWORK")
  r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  r.check:SetSize(14, 14); r.check:SetPoint("LEFT", 2, 0)
  r.right = text(r, nil, false); r.right:SetPoint("RIGHT", -4, 0)
  r.label = text(r, nil, false); r.label:SetPoint("LEFT", 18, 0); r.label:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
  r.sized = TEXT_STD -- the size of letters its tick and its text were placed for
  local hl = r:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  if hl.SetColorTexture then hl:SetColorTexture(1, 1, 1, 0.14) end
  r:SetScript("OnEnter", function(self)
    local it = self.item
    if it and it.sub and not it.disabled then showMenu(self.level + 1, subItems(it), self) else closeMenus(self.level + 1) end
  end)
  r:SetScript("OnClick", function(self)
    local it = self.item
    if not it or it.disabled or it.info or it.title or it.sep then return end
    if it.turn then UI.turnMenu(self.level, it.turn); return end
    if it.sub then showMenu(self.level + 1, subItems(it), self); return end
    if it.stay then
      local m = menus[self.level]
      it.func()
      showMenu(self.level, m.items, m.anchorRow, m.off)
      return
    end
    closeMenus(1)
    if it.func then
      local ok, err = pcall(it.func)
      if not ok then ns.fail("menu", err) end
    end
  end)
  m.rows[i] = r
  return r
end
showMenu = function(level, items, anchor, off)
  local m = menus[level]
  if not m then
    m = CreateFrame("Frame", "JLGMenu" .. level, UIParent, BD)
    backdrop(m)
    if m.SetBackdropColor then m:SetBackdropColor(0.04, 0.07, 0.12, 0.97) end
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetFrameLevel(10 * level)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    if m.EnableMouseWheel then
      m:EnableMouseWheel(true)
      m:SetScript("OnMouseWheel", function(_, delta) UI.turnMenu(level, (delta or 0) > 0 and -5 or 5) end)
    end
    m.rows = {}
    m:Hide()
    menus[level] = m
    if level == 1 then
      if UISpecialFrames then table.insert(UISpecialFrames, "JLGMenu1") end -- Escape closes it
      m:SetScript("OnHide", function()
        closeMenus(2)
        if catcher then catcher:Hide() end
      end)
    end
  end
  closeMenus(level + 1)
  -- the page of a long list: off rows are above it
  m.items, m.anchorRow, m.off = items, anchor, nil
  local page = pageRows()
  if #items > page then
    off = math.max(0, math.min(off or 0, #items - page))
    m.off, m.most = off, #items - page
    local shown = {}
    if off > 0 then shown[1] = { text = "...", right = off .. " above", turn = -(page - 2) } end
    local from, to = off + 1 + #shown, off + page
    if to < #items then to = to - 1 end
    for i = from, to do shown[#shown + 1] = items[i] end
    if to < #items then shown[#shown + 1] = { text = "...", right = (#items - to) .. " more", turn = page - 2 } end
    items = shown
  end
  -- the letters' size (Text size, in the tracker's menu): the rows' height, the tick's box, and a letter's width
  -- where the client can't measure the text
  local size, rh = UI.textSize(), rowH()
  local box, per, most = math.max(14, size + 4), 0.6 * size, math.max(480, 48 * size)
  local across = UIParent.GetWidth and tonumber(UIParent:GetWidth())
  if across and across > 200 and most > across - 20 then most = across - 20 end -- never wider than the screen
  local w, y, n = 130, 5, 0
  for _, it in ipairs(items) do
    n = n + 1
    local r = menuRow(m, n)
    r.item, r.level = it, level
    if r.sized ~= size then
      fit(r.label); fit(r.right)
      r.check:SetSize(box, box)
      r.label:ClearAllPoints()
      r.label:SetPoint("LEFT", box + 4, 0); r.label:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
      r.sized = size
    end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 5, -y); r:SetPoint("TOPRIGHT", -5, -y)
    if it.sep then
      r:SetHeight(7); r.label:SetText(""); r.right:SetText(""); r.check:Hide(); r:EnableMouse(false)
      y = y + 7
    else
      r:SetHeight(rh)
      r:EnableMouse(not (it.title or it.info))
      local colour = it.title and GOLD or ((it.disabled or it.info) and GREY or WHITE)
      r.label:SetText(colour .. it.text .. "|r")
      local right = it.right or ""
      if it.sub then right = right .. (right ~= "" and "  " or "") .. ">" end
      r.right:SetText(right ~= "" and (GREY .. right .. "|r") or "")
      if it.checked then r.check:Show() else r.check:Hide() end
      local lw = (r.label.GetUnboundedStringWidth and r.label:GetUnboundedStringWidth()) or plainLen(it.text) * per
      local rw = right ~= "" and ((r.right:GetStringWidth() or #right * per) + 14) or 0
      if lw + rw + box + 18 > w then w = lw + rw + box + 18 end
      y = y + rh
    end
    r:Show()
  end
  for i = n + 1, #m.rows do m.rows[i]:Hide() end
  m.count = n
  m:SetSize(math.min(w, most), y + 5)
  m:ClearAllPoints()
  if anchor then
    -- beside its row: to the right, or to the left when the screen ends there
    local right, screen = anchor.GetRight and anchor:GetRight(), UIParent:GetWidth()
    if right and screen and right + math.min(w, most) + 8 > screen then
      m:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -4, 5)
    else
      m:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 5)
    end
  else
    local x, cy = 0, 0
    if GetCursorPosition then x, cy = GetCursorPosition() end
    local scale = UIParent:GetEffectiveScale() or 1
    if scale == 0 then scale = 1 end
    m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x or 0) / scale, (cy or 0) / scale)
  end
  m:Show()
  return m
end
-- another page of a long list, rows further down (or up)
function UI.turnMenu(level, rows)
  local m = menus[level]
  if not m or not m.off then return end
  local off = math.max(0, math.min(m.off + rows, m.most))
  if off ~= m.off then showMenu(level, m.items, m.anchorRow, off) end
end
function UI.menu(items)
  if not catcher then
    -- a click anywhere else closes the menu
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    if catcher.RegisterForClicks then catcher:RegisterForClicks("AnyUp") end
    catcher:SetScript("OnClick", function() closeMenus(1) end)
  end
  catcher:Show()
  return showMenu(1, items)
end

-- ---------- tracker ----------
-- The one window that is always there: what to do now, what comes next, the chapter you are in. It scrolls, is
-- resized by a grip in either bottom corner (or by number: its menu's Window size) and its letters take the size
-- chosen in the menu (Text size). It has no buttons: a right-click anywhere opens its menu, a click on the step
-- ticks a note or a travel step, a click on a gold line ticks that line's step.
local tracker
local PARTS = { "arc", "xp", "story", "step", "classLine", "runLine", "sideLine", "storyLine", "rest" }
local GAP = { arc = 2, xp = 4, story = 6, step = 6, classLine = 2, runLine = 2, sideLine = 2, storyLine = 4, rest = 0 }
local SECTIONS = { { "boxes", "Step boxes" }, { "story", "Story when a chapter starts" }, { "open", "Story all the time" }, { "next", "Next steps" },
  { "xp", "Experience" }, { "zone", "Zone and its levels" }, { "why", "Explanations" }, { "arc", "This chapter's steps" },
  { "others", "Dungeon, side and story lines" }, { "dungeons", "Dungeons" }, { "done", "Completed recently" } }
-- what is on until you say otherwise (2.28.0: the window says less, and what to do now stands in boxes of its own)
UI.SHOWN = { boxes = true, story = true, next = true }
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:%d|t "
local MARK_DONE = TICK:format(11) -- before what is done; a point higher than the letters (UI.applyTextSize)
local function first(t) return (t:gsub("\n.*", "")) end
-- which parts of the window are on (the menu's Show list); the Playbook's and the old tracker's choices carry over
local function sections()
  local ui = ns.char.ui
  if not ui.trackerShow then
    local old = ui.playbookShow or {}
    ui.trackerShow = { story = not ui.storyHidden, next = old.next ~= false, arc = old.arc ~= false,
      dungeons = old.dungeons ~= false, done = old.done == true }
    ui.playbookShow, ui.storyHidden, ui.playbookOpen = nil, nil, nil
  end
  -- (once, for a choice made before 2.28.0: next steps turned off stay off, and what is no longer on by itself goes. The story was in the
  -- window all the time then: having turned that off says nothing about a story that folds away by itself)
  local show = ui.trackerShow
  if not show.slim then
    show.slim = true
    for _, s in ipairs(SECTIONS) do
      local k = s[1]
      if k ~= "done" and not (k == "next" and show[k] == false) then show[k] = UI.SHOWN[k] or false end
    end
  end
  return show
end
function UI.toggleTracker(force)
  local show
  if force ~= nil then show = force else show = ns.char.ui.trackerHidden and true or false end
  ns.char.ui.trackerHidden = not show
  UI.refresh()
end

function UI.trackerMenu()
  local cur = N.latest()
  local st = cur and cur.step
  local ui = ns.char.ui
  local items = {}
  local function add(t) items[#items + 1] = t end
  add({ text = "Jartin's Leveling Guide", title = true })
  local followed = cur and (cur.focus or cur.focusWaiting)
  if followed then add({ text = "Stop following", right = followed.title, func = function() N.focusArc(nil) end }) end
  add({ text = "Mark this step done", disabled = not st, func = function() N.markDone(st) end })
  add({ text = "Skip this step", disabled = not st, func = function() N.skip(st) end })
  add({ text = "Undo the last mark", func = function() N.undo() end })
  if cur and cur.other then add({ text = "Go on with the other storyline", right = cur.other.arc.title, func = function() N.answer("yes") end }) end
  if cur and (cur.leavingWork or cur.leavingOffer) then add({ text = "Leave this for later", right = UI.goal(cur.leaving), func = function() N.leave() end }) end
  if cur and cur.leavingOn then add({ text = "Go on with the story now", right = cur.leaving.arc.title, func = function() N.leave() end }) end
  local old = ns.Tidy and ns.Tidy.list(cur) or {}
  if old[1] then
    local n = ns.Tidy.ticked(old)
    add({ text = "Clean up the quest log", right = n > 0 and (n .. (n == 1 and " quest" or " quests") .. " to let go") or (#old .. " to look at"), sub = function() return ns.Tidy.items(old) end })
  end
  local skills = ns.Training and not (cur and cur.training) and ns.Training.count() or 0
  if skills > 0 then add({ text = "Go to your trainer", right = skills .. (skills == 1 and " new skill" or " new skills"), func = function() ns.Training.go() end }) end
  -- the safe way or the quick one, where the two differ (Roads.lua)
  local ok, way = pcall(function() return st and ns.Travel and ns.Travel.route(st, ns.Travel.map.quick()) end)
  way = ok and way and (way.road or way) or nil
  if way and (way.saves or way.spares) then
    add({ text = way.saves and "Take the safe way" or "Take the quick, dangerous way", right = ns.Roads.minutes(way.saves or way.spares) .. (way.saves and " min longer" or " min quicker"),
      func = function() ns.Roads.takeSafe(way.to, way.saves ~= nil); ns.fire("CE_NAV") end })
  end
  add({ text = "Set a map waypoint", disabled = not st, func = function()
    if not N.setWaypoint(st) then ns.print("No coordinates for this step, or no map waypoint support (TomTom helps).") end
  end })
  add({ sep = true })
  -- the zone to work in: the guide's own pick, or yours until you choose again
  add({ text = "Zone", right = N.zoneWanted() or "automatic", sub = function()
    local out = { { text = "Automatic: the guide picks", checked = not ui.zone, func = function() N.setZone(nil) end } }
    for _, z in ipairs(N.zoneChoices()) do
      local right = (z.open > 0 and (z.left .. " steps")) or (z.at and ("from level " .. z.at)) or "nothing open"
      out[#out + 1] = { text = z.label, right = right, checked = z.chosen, func = function() N.setZone(z.zone) end }
    end
    return out
  end })
  -- A chain's row: how it stands, and what you can do with it. Following one puts it on the main line at once,
  -- whatever its level.
  -- (what: the words for a dungeon's or a key's quests; skip: how those are skipped and brought back)
  local function chainItem(c, name, what, skip)
    local state = (c.focused and "following") or (c.left == 0 and ((c.grey > 0 and "below your level") or (c.skipped and "skipped") or "done"))
      or (c.next and (c.left .. " steps")) or (c.drop and "from a drop") or (c.at and ("from level " .. c.at)) or (c.left .. " steps")
    local sub = {}
    if c.next then sub[#sub + 1] = { text = "Next: " .. first(UI.stepText(c.next)), info = true }
    elseif c.drop then sub[#sub + 1] = { text = "It starts from something you loot", info = true }
    elseif c.left > 0 and c.at then sub[#sub + 1] = { text = "The guide would start it at level " .. c.at, info = true } end
    if c.left > 0 or c.grey > 0 or c.skipped then
      sub[#sub + 1] = { text = what or "Follow this chain now", checked = c.focused, func = function() N.focusArc((not c.focused) and c.arc or nil) end }
    end
    skip = skip or function(on) if on then N.skipArc(c.arc) else N.unskipArc(c.arc) end end
    if c.left > 0 then sub[#sub + 1] = { text = what and "Skip its quests" or "Skip this chain", func = function() skip(true) end } end
    if c.skipped then sub[#sub + 1] = { text = what and "Bring its quests back" or "Bring this chain back", func = function() skip(false) end } end
    return { text = name or c.title, right = state, checked = c.focused, chain = c, sub = #sub > 0 and sub or nil, disabled = #sub == 0 }
  end
  -- every chapter and side chapter of your routes that isn't behind you: those with a quest in your log, then by
  -- zone, the one you are in first
  add({ text = "Quest chains", sub = function()
    local out, held, zones, by = {}, {}, {}, {}
    local here = ns.readLocation().zone
    for _, c in ipairs(N.chains()) do
      if c.left > 0 or c.grey > 0 or c.skipped or c.focused then
        local row = chainItem(c, c.lvl and (c.title .. GREY .. "  (" .. c.lvl .. ")|r") or c.title)
        if c.held then held[#held + 1] = row end
        local z = c.zone or "Elsewhere"
        local e = by[z]
        if not e then
          e = { zone = z, lo = 99, rows = {}, label = N.zoneLabel(z, cur and cur.id and cur.id.faction, c.arc.route) }
          by[z] = e; zones[#zones + 1] = e
        end
        e.rows[#e.rows + 1] = row
        if c.arc.lo and c.arc.lo < e.lo then e.lo = c.arc.lo end
        if c.focused then e.on = true end
      end
    end
    table.sort(zones, function(a, b)
      if (a.zone == here) ~= (b.zone == here) then return a.zone == here end
      if a.lo ~= b.lo then return a.lo < b.lo end
      return a.zone < b.zone
    end)
    if #held > 0 then
      out[1] = { text = "With a quest in your log", right = tostring(#held), sub = held }
      out[2] = { sep = true }
    end
    for _, e in ipairs(zones) do
      out[#out + 1] = { text = e.label or e.zone, right = e.zone == here and "you are here" or tostring(#e.rows), checked = e.on, sub = e.rows }
    end
    return out
  end })
  -- your class's chains
  local chains = N.classChains()
  if #chains > 0 then
    add({ text = "Class quests", sub = function()
      local out = {}
      for _, c in ipairs(chains) do out[#out + 1] = chainItem(c, (c.title:gsub("^[%a' ]-: ", ""))) end
      return out
    end })
  end
  -- The dungeons: how many of each one's quests you hold or have done, each quest with its giver. Following one
  -- leads to its quests one after the other, then into it, then to whoever waits for them.
  local function questList(arc, id)
    local list, have, done = {}, 0, 0
    for _, s in ipairs(arc.steps) do
      if s.a == "accept" and not s.lead and not s.errand and N.applies(s, id) then
        local state = N.stepState(s)
        if state == "done" then done = done + 1 elseif state ~= "none" then have = have + 1 end
        list[#list + 1] = { text = s.q, info = true, right = (state == "done" and "done") or (state ~= "none" and "in your log")
          or (s.inside and "inside") or (s.gate == "wait" and (s.after and not s.fromDrop and ("after " .. s.after) or "from a drop")) or s.zone or "" }
      end
    end
    return list, have, done
  end
  add({ text = "Dungeons", sub = function()
    local out, later = {}, {}
    local id = ns.identity()
    for _, c in ipairs(N.dungeonChains()) do
      local list, have, done = questList(c.arc, id)
      if #list > 0 then
        local row = chainItem(c, c.title .. GREY .. "  (" .. (c.lvl or "?") .. ")|r", "Follow this dungeon now")
        if not c.focused and c.left > 0 then row.right = done == #list and "done" or string.format("%d of %d quests", have + done, #list) end
        row.sub = row.sub or {}
        row.disabled = nil
        row.sub[#row.sub + 1] = { text = "Its quests", right = tostring(#list), sub = list }
        if (c.arc.lo or 1) <= id.level + 5 and (c.arc.hi or 60) >= id.level - 3 or have > 0 or c.focused then out[#out + 1] = row else later[#later + 1] = row end
      end
    end
    if #later > 0 then out[#out + 1] = { text = "Dungeons of other levels", right = tostring(#later), sub = later } end
    return out
  end })
  -- The keys (Keys.lua): those that open the way in, then those that only open a side door. What each opens, who needs it,
  -- and its quests, or who has it.
  if ns.Keys then add({ text = "Keys & Attunements", sub = function()
    local K, id = ns.Keys, ns.identity()
    local by, inn, side = {}, { { text = "To get in", title = true } }, { { text = "Shortcuts and side doors", title = true } }
    for _, c in ipairs(N.keyChains()) do by[c.arc] = c end
    for _, k in ipairs(K.list) do
      local c, have, state = by[k.arc or false], K.have(k), nil
      local row = { sub = {} }
      if c then
        local list, done, all = questList(k.arc, id), K.count(k, id)
        row = chainItem(c, nil, "Follow these quests now", function(on) K.skip(k, on) end)
        row.sub = row.sub or {}
        if have then row.sub = {} -- (nothing left to do for it)
        elseif not c.focused and c.left > 0 and (done > 0 or c.next) then state = string.format("%d of %d done", done, all) end
        row.sub[#row.sub + 1] = { text = "Its quests", right = tostring(#list), sub = list }
      end
      row.disabled = nil
      row.text = k.name .. GREY .. "  (" .. k.place .. ")|r"
      row.right = have and "you have it" or state or row.right or "no quest"
      if k.from and not have then table.insert(row.sub, 1, { text = k.from, info = true }) end
      if k.who then table.insert(row.sub, 1, { text = k.who, info = true }) end
      table.insert(row.sub, 1, { text = "Opens: " .. k.opens, info = true })
      local to = (k.door or k.asks) and inn or side
      to[#to + 1] = row
    end
    for _, row in ipairs(side) do inn[#inn + 1] = row end
    return inn
  end }) end
  if cur and cur.side then
    local s = cur.side
    add({ text = "Side chain", right = s.arc.title, sub = {
      { text = "Next: " .. first(UI.stepText(s)), info = true },
      { text = "Follow this chain now", func = function() N.focusArc(s.arc) end },
      { text = "Mark its step done", func = function() N.markDone(s) end },
      { text = "Skip this chain", func = function() N.skipArc(s.arc) end } } })
  end
  if ns.Assist then
    local key = ns.Assist.key()
    add({ text = "Targeting key", right = key or "not set", func = function() ns.Assist.keyHelp() end })
  end
  add({ sep = true })
  add({ text = "Show", sub = function()
    local show, out = sections(), {}
    for _, s in ipairs(SECTIONS) do
      out[#out + 1] = { text = s[2], checked = show[s[1]], func = function() show[s[1]] = not show[s[1]]; UI.refresh() end }
    end
    for _, s in ipairs({ { "targetPanel", "Active Targets" }, { "itemPanel", "Active Items" } }) do -- (Actions.lua)
      local on = ns.db.settings[s[1]] ~= false
      out[#out + 1] = { text = s[2], checked = on, func = function() ns.db.settings[s[1]] = not on; UI.refresh() end }
    end
    return out
  end })
  add({ text = "Text size", right = tostring(UI.textSize()), sub = function()
    local out, cur, listed = {}, UI.textSize(), false
    for _, n in ipairs(UI.TEXT_SIZES) do
      if n == cur then listed = true end
      out[#out + 1] = { text = n .. (n == TEXT_STD and "  (standard)" or ""), checked = n == cur, func = function() UI.setTextSize(n) end }
    end
    -- a size of your own (/jlg text 15) has a row too
    if not listed then table.insert(out, 1, { text = cur .. "  (set by /jlg text)", checked = true, disabled = true }) end
    out[#out + 1] = { text = "/jlg text 15 sets any size from " .. TEXT_MIN .. " to " .. TEXT_MAX, info = true }
    return out
  end })
  local tw, th = UI.trackerSize()
  add({ text = "Window size", right = tw .. " x " .. th, sub = function()
    local out = { { text = "Drag a bottom corner of the window, or pick:", info = true }, { text = "Width", title = true } }
    for _, p in ipairs(UI.WIDTHS) do
      out[#out + 1] = { text = p[1], right = tostring(p[2]), checked = p[2] == tw, func = function() local _, h = UI.trackerSize(); UI.setTrackerSize(p[2], h, "menu") end }
    end
    out[#out + 1] = { text = "Height", title = true }
    for _, p in ipairs(UI.HEIGHTS) do
      out[#out + 1] = { text = p[1], right = tostring(p[2]), checked = p[2] == th, func = function() local w = UI.trackerSize(); UI.setTrackerSize(w, p[2], "menu") end }
    end
    out[#out + 1] = { sep = true }
    out[#out + 1] = { text = "Standard size", right = UI.STD_W .. " x " .. UI.STD_H, func = function() UI.setTrackerSize(nil, nil, "menu") end }
    out[#out + 1] = { text = "/jlg size 400 500 sets any size", info = true }
    return out
  end })
  add({ text = "Full guide: every chapter, and your character", func = function() UI.togglePanel() end })
  add({ text = "Talent planner", func = function() if ns.Talents then ns.Talents.toggle() end end })
  add({ text = "Options", func = function() if ns.Options then ns.Options.toggle() end end })
  add({ text = "Hide this window", func = function()
    UI.toggleTracker(false)
    ns.print("tracker hidden. /jlg tracker or the minimap button brings it back.")
  end })
  return items
end
function UI.openTrackerMenu() return UI.menu(UI.trackerMenu()) end

-- ---- the window's size ----
-- Drag the grip in either bottom corner, or set a size by number (the menu's Window size, /jlg size, Options).
-- The drag is the guide's own work: while the button is down it reads the mouse each frame and sets the size, the
-- top corner across from the grip staying where it is. ForeverDungeonJournal sizes its window that way on this
-- client. (Up to 2.19.3 one small grip asked the game to do it, StartSizing; the owner could not resize the window
-- with it. It also lay half under the scroll bar's arrow, and a window that stands at the right edge of the
-- screen could only grow to the left, where there was no grip.) What a drag did is noted in JLGDB.api.resize:
-- "started", "drag 400x520", "no place" (the client gave no edges) or "no mouse"; a size by number is noted
-- with where it came from ("menu 420x300").
local STD_W, STD_H, MIN_W, MIN_H = 320, 180, 220, 120
local FOOT = 20 -- the band at the window's foot: the two grips sit in it, clear of the text and of the scroll bar
UI.STD_W, UI.STD_H = STD_W, STD_H
UI.WIDTHS = { { "Narrow", 240 }, { "Standard", STD_W }, { "Wide", 420 }, { "Wider", 540 } }
UI.HEIGHTS = { { "Short", 140 }, { "Standard", STD_H }, { "Tall", 440 }, { "Taller", 600 } }
local function noteSize(what)
  if ns.db and ns.db.api then ns.db.api.resize = what end
end
local function screenSize()
  local w = UIParent and UIParent.GetWidth and tonumber(UIParent:GetWidth())
  local h = UIParent and UIParent.GetHeight and tonumber(UIParent:GetHeight())
  return (w and w > 0) and w or nil, (h and h > 0) and h or nil
end
-- the smallest it may be: the title, the bar and four lines, at the size the letters have
local function minSize()
  local size = UI.textSize()
  return MIN_W, math.max(MIN_H, 8 + (size + 2) + 6 + size + 6 + FOOT + 4 * (size + 4))
end
-- where the mouse is, in the window's own measure
local function mouseAt(f)
  if not GetCursorPosition then return nil end
  local x, y = GetCursorPosition()
  x, y = tonumber(ns.plain(x)), tonumber(ns.plain(y))
  local s = f.GetEffectiveScale and tonumber(f:GetEffectiveScale()) or 1
  if not s or s <= 0 then s = 1 end
  if not x or not y then return nil end
  return x / s, y / s
end
function UI.trackerSize()
  local T = tracker
  local w, h = T and tonumber(T:GetWidth()), T and tonumber(T:GetHeight())
  return math.floor((w or STD_W) + 0.5), math.floor((h or STD_H) + 0.5)
end
-- The limits the game itself knows for the window. The guide keeps to its own (minSize, the screen), so these
-- only matter on a client that holds every size to them: they are as wide as the screen is now.
local function bounds(T)
  local sw, sh = screenSize()
  if T.SetResizeBounds then T:SetResizeBounds(MIN_W, MIN_H, math.max(sw or 4000, MIN_W), math.max(sh or 3000, MIN_H))
  elseif T.SetMinResize then T:SetMinResize(MIN_W, MIN_H) end
end
-- the size it has now is the one to keep (in whole numbers), with the corner it is held by
local function keepSize(how)
  local T = tracker
  local w, h = tonumber(T:GetWidth()), tonumber(T:GetHeight())
  if w and h then
    local rw, rh = math.floor(w + 0.5), math.floor(h + 0.5)
    if rw ~= w or rh ~= h then T:SetSize(rw, rh) end
    ns.char.ui.trackerSize = { rw, rh }
    noteSize(how .. " " .. rw .. "x" .. rh)
  end
  savePos(T, "trackerPos")
  UI.layoutTracker()
end
function UI.sizeStart(g, corner)
  local T = tracker
  if not T or g.sizing then return end
  local left, right, top, bottom = T:GetLeft(), T:GetRight(), T:GetTop(), T:GetBottom()
  local mx, my = mouseAt(T)
  if not (left and right and top and bottom) then noteSize("no place"); return end
  if not mx then noteSize("no mouse"); return end
  local byRight = corner ~= "BOTTOMLEFT"
  bounds(T)
  -- the top corner across from the grip stays where it is
  T:ClearAllPoints()
  T:SetPoint(byRight and "TOPLEFT" or "TOPRIGHT", UIParent, "BOTTOMLEFT", byRight and left or right, top)
  local sw = screenSize()
  local minW, minH = minSize()
  local w, h = right - left, top - bottom
  g.sizing = { byRight = byRight, x = mx, y = my, w = w, h = h, minW = minW, minH = minH,
    maxW = math.max(w, byRight and ((sw or 100000) - left) or right), -- as far as the screen goes
    maxH = math.max(h, top) }
  T.sizing = g
  noteSize("started")
  g:SetScript("OnUpdate", UI.sizeMove)
end
function UI.sizeMove(g)
  local s, T = g.sizing, tracker
  if not s or not T then return end
  -- the button came up somewhere the grip did not hear of it
  if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then return UI.sizeEnd(g) end
  local mx, my = mouseAt(T)
  if not mx then return end
  local w = s.w + (s.byRight and (mx - s.x) or (s.x - mx))
  local h = s.h + (s.y - my)
  w = math.max(s.minW, math.min(s.maxW, w))
  h = math.max(s.minH, math.min(s.maxH, h))
  if math.abs(w - (tonumber(T:GetWidth()) or 0)) >= 0.5 or math.abs(h - (tonumber(T:GetHeight()) or 0)) >= 0.5 then
    T:SetSize(w, h) -- OnSizeChanged lays the text out again
  end
end
function UI.sizeEnd(g)
  if not g.sizing then return end
  g.sizing = nil
  g:SetScript("OnUpdate", nil)
  local T = tracker
  if not T then return end
  T.sizing = nil
  keepSize("drag")
end
-- A size by number. The top corner nearer to its side of the screen stays (a window at the right edge grows to
-- the left), and all of the window stays on the screen. No numbers: the standard size.
function UI.setTrackerSize(w, h, how)
  local T = tracker
  if not T then return end
  local minW, minH = minSize()
  local sw, sh = screenSize()
  w = math.max(minW, math.min(sw or 4000, tonumber(w) or STD_W))
  h = math.max(minH, math.min(sh or 3000, tonumber(h) or STD_H))
  bounds(T)
  local left, right, top = T:GetLeft(), T:GetRight(), T:GetTop()
  if left and right and top and sw and sh then
    local byRight = (left + right) / 2 > sw / 2
    local x = byRight and math.max(w, math.min(sw, right)) or math.max(0, math.min(sw - w, left))
    T:ClearAllPoints()
    T:SetPoint(byRight and "TOPRIGHT" or "TOPLEFT", UIParent, "BOTTOMLEFT", x, math.max(h, math.min(sh, top)))
  end
  T:SetSize(w, h)
  keepSize(how or "set")
  return UI.trackerSize()
end

-- ---- the size of its letters ----
function UI.applyTextSize()
  local size = UI.textSize()
  MARK_DONE = TICK:format(size + 1)
  local T = tracker
  if not T then return end
  for _, fs in ipairs(T.fonts) do fit(fs) end
  T.headFor = nil -- the title and the bar are placed again (UI.layoutTracker)
  -- the window is never smaller than its head and four lines of these letters
  local _, minH = minSize()
  local h = tonumber(T:GetHeight())
  if h and h < minH then UI.setTrackerSize(T:GetWidth(), minH, "text") end
end
-- nil or the game's own size: the setting is dropped
function UI.setTextSize(n)
  n = tonumber(n)
  if n and n == n then n = math.max(TEXT_MIN, math.min(TEXT_MAX, math.floor(n + 0.5))) else n = nil end
  ns.db.settings.textSize = (n and n ~= TEXT_STD) and n or nil
  UI.applyTextSize()
  UI.refreshTracker() -- its lines hold the tick at the letters' height, and all of it is laid out again
  return UI.textSize()
end
function UI.stepTextSize(by) return UI.setTextSize(UI.textSize() + by) end

-- A zone in a few words (ZoneStories.lua), under the chapter's zone when the guide first leads you there: until the first
-- step of a chapter there is done, then only on hover over the chapter's head.
local function zoneStory(zone) local id = ns.Zones.id(zone); return id and (ns.ZoneStories or {})[id], id end
-- the chapter's zone; the quests for a key (Keys.lua) lead through many, so there it is the step's
local function zoneOf(st) return st.arc.route.keyRoute and st.zone or st.arc.zone end
local function zoneIntro(st, beside)
  local text, id = zoneStory(zoneOf(st))
  if not text then return nil end
  local ui = ns.char.ui
  ui.zoneMet = ui.zoneMet or {}
  if not ui.zoneMet[id] then ui.zoneMet[id] = st.key
  elseif ui.zoneMet[id] ~= st.key and not beside then ui.zoneMet[id] = true end
  return ui.zoneMet[id] ~= true and text or nil
end

-- A chapter's story stands in the window from its first step until the next one, and for two minutes at least; then it folds away (the owner,
-- 2026-12-30), and the chapter's name has it when the mouse is over it.
local READ = 120
local function storyOpen(st, beside)
  local ui, key = ns.char.ui, st.arc.key
  ui.storyMet = ui.storyMet or {}
  local met = ui.storyMet[key]
  if met == nil then ui.storyMet[key] = { st.key, time() }; return true end
  if met == true then return false end
  if met[1] ~= st.key and not beside and time() - (tonumber(met[2]) or 0) >= READ then ui.storyMet[key] = true; return false end
  return true
end

local function buildTracker()
  tracker = CreateFrame("Frame", "JLGTracker", UIParent, BD)
  local T = tracker
  T:SetSize(STD_W, STD_H)
  backdrop(T)
  movable(T, "trackerPos")
  T:SetScript("OnDragStart", function(self) if not self.sizing then self:StartMoving() end end)
  loadPos(T, "trackerPos", { "RIGHT", UIParent, "RIGHT", -40, 120 })
  T:SetClampedToScreen(true)
  T:SetResizable(true)
  local sw, sh = screenSize()
  local minW, minH = minSize()
  bounds(T)
  local sz = ns.char.ui.trackerSize
  if type(sz) == "table" and tonumber(sz[1]) and tonumber(sz[2]) then
    T:SetSize(math.max(minW, math.min(sw or 4000, tonumber(sz[1]))), math.max(minH, math.min(sh or 3000, tonumber(sz[2]))))
  end
  T:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then UI.openTrackerMenu() end end)

  T.title = text(T, "big", false)
  T.title:SetPoint("TOPLEFT", 10, -8); T.title:SetPoint("TOPRIGHT", -10, -8)
  T.fonts = { T.title } -- every string of the window: they take the text size chosen

  local sf = CreateFrame("ScrollFrame", "JLGTrackerScroll", T, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 10, -26); sf:SetPoint("BOTTOMRIGHT", -28, FOOT)
  sf:EnableMouse(false) -- clicks and drags go to the window; the wheel still scrolls
  -- (and where the wheel reaches the window instead of the scroll frame, the window scrolls it)
  if T.EnableMouseWheel then T:EnableMouseWheel(true) end
  T:SetScript("OnMouseWheel", function(_, delta)
    local max = sf:GetVerticalScrollRange() or 0
    local v = (sf:GetVerticalScroll() or 0) - (delta or 0) * 3 * UI.textSize()
    if v > max then v = max end
    if v < 0 then v = 0 end
    sf:SetVerticalScroll(v)
  end)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(270, 10)
  sf:SetScrollChild(child)
  T.sf, T.child = sf, child
  -- the parts of the text, top to bottom
  for _, name in ipairs(PARTS) do
    local fs = text(child, name == "arc" and "big" or nil)
    if fs.SetSpacing then fs:SetSpacing(2) end
    T[name] = fs
    T.fonts[#T.fonts + 1] = fs
  end
  T.story:SetTextColor(0.75, 0.82, 0.9)

  -- the lines that take clicks. A drag that starts on one still moves the window.
  local function hitFor(line, field, tip)
    local b = CreateFrame("Button", nil, child)
    b:SetAllPoints(line)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() if not T.sizing then T:StartMoving() end end)
    b:SetScript("OnDragStop", function() T:StopMovingOrSizing(); savePos(T, "trackerPos") end)
    b:SetScript("OnClick", function(_, btn)
      if btn == "RightButton" then UI.openTrackerMenu(); return end
      local st = T[field]
      if not st or line == T.arc then return end
      -- a quest's step ticks itself; a note or a travel step takes your word for it, on the gold lines too (the owner, 2026-12-31)
      if st.a == "note" or st.a == "go" then N.markDone(st) end
    end)
    b:SetScript("OnEnter", function(self)
      local st = T[field]
      if not st or not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine(st.arc.title, 1, 0.82, 0)
      if line == T.arc then -- the chapter's head: its zone, and its own summary where the window doesn't show that
        local about = zoneStory(zoneOf(st))
        if about then GameTooltip:AddLine(zoneOf(st), 1, 1, 1); GameTooltip:AddLine(about, 0.75, 0.82, 0.9, true) end
        if (T.folded or not sections().story) and st.arc.story then GameTooltip:AddLine(st.arc.story, 0.75, 0.82, 0.9, true) end
        if T.progress then GameTooltip:AddLine(T.progress, 0.6, 0.6, 0.6) end
        for _, n in ipairs(T.hushed or {}) do GameTooltip:AddLine(n, 0.8, 0.8, 0.8, true) end
        GameTooltip:AddLine(tip, 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
        return
      end
      GameTooltip:AddLine(UI.stepText(st), 1, 1, 1, true)
      -- the gold lines' chapters have their summary here: the window has room for the story's own only
      if field ~= "cur" and st.arc.story then GameTooltip:AddLine(st.arc.story, 0.75, 0.82, 0.9, true) end
      if field == "dungeonSide" and st.xp then GameTooltip:AddLine(commas(st.xp) .. " experience", 0.5, 0.8, 1) end
      if field == "dungeonSide" and st.a == "do" then GameTooltip:AddLine(tip, 0.6, 0.6, 0.6, true)
      elseif st.a == "note" or st.a == "go" then GameTooltip:AddLine("Click: done.  " .. tip, 0.6, 0.6, 0.6, true)
      else GameTooltip:AddLine(tip, 0.6, 0.6, 0.6, true) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:Hide()
    return b
  end
  T.headHit = hitFor(T.arc, "cur", "Right-click: the menu (done, skip, zone, quest chains).")
  T.stepHit = hitFor(T.step, "cur", "Right-click: the menu (done, skip, zone, quest chains).")
  T.classHit = hitFor(T.classLine, "classSide", "Right-click: the menu (Class quests follows or skips a chain).")
  T.runHit = hitFor(T.runLine, "dungeonSide", "Right-click: the menu (Dungeons follows one, or skips its quests).")
  T.sideHit = hitFor(T.sideLine, "side", "Right-click: the menu (Side chain follows or skips it).")

  -- A grip in each bottom corner: drag it and the window follows the mouse (UI.sizeStart). They lie above all else
  -- in the window, the scroll bar's arrows too.
  local GRAB = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
  local function grip(corner)
    local right = corner == "BOTTOMRIGHT"
    local g = CreateFrame("Button", nil, T)
    g:SetSize(FOOT - 2, FOOT - 2)
    g:SetPoint(corner, right and -2 or 2, 2)
    if g.SetFrameLevel then g:SetFrameLevel((T.GetFrameLevel and tonumber(T:GetFrameLevel()) or 1) + 20) end
    g:SetNormalTexture(GRAB .. "Up"); g:SetHighlightTexture(GRAB .. "Highlight"); g:SetPushedTexture(GRAB .. "Down")
    if not right then
      -- the picture is drawn for the right corner: turned over for the left one
      for _, get in ipairs({ "GetNormalTexture", "GetHighlightTexture", "GetPushedTexture" }) do
        local tex = g[get] and g[get](g)
        if tex and tex.SetTexCoord then tex:SetTexCoord(1, 0, 0, 1) end
      end
    end
    if g.RegisterForClicks then g:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    g:SetScript("OnMouseDown", function(self, btn) if btn ~= "RightButton" then UI.sizeStart(self, corner) end end)
    g:SetScript("OnMouseUp", function(self, btn)
      if self.sizing then UI.sizeEnd(self) elseif btn == "RightButton" then UI.openTrackerMenu() end
    end)
    g:SetScript("OnHide", function(self) UI.sizeEnd(self) end)
    g:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, right and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
      GameTooltip:AddLine("Drag to resize the window", 1, 0.82, 0)
      GameTooltip:AddLine("Right-click the window for its menu: Window size has set sizes, Text size the letters' size.", 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return g
  end
  T.grip, T.gripLeft = grip("BOTTOMRIGHT"), grip("BOTTOMLEFT")
  T:SetScript("OnSizeChanged", function() UI.layoutTracker() end)
  UI.applyTextSize() -- the size of letters chosen before, if it is not the game's own
  UI.layoutTracker()
end

-- each part that has text, under the one before it
function UI.layoutTracker()
  local T = tracker
  if not T then return end
  local size = UI.textSize()
  if T.headFor ~= size then
    -- the title, and under it where the text begins, by the height of the letters: 26 at the game's own size
    T.sf:ClearAllPoints()
    T.sf:SetPoint("TOPLEFT", 10, -(8 + (size + 2) + 6)); T.sf:SetPoint("BOTTOMRIGHT", -28, FOOT)
    T.headFor = size
  end
  local w = math.max(150, (tonumber(T:GetWidth()) or STD_W) - 44)
  T.child:SetWidth(w)
  local y = 0
  for _, name in ipairs(PARTS) do
    local fs = T[name]
    local t = fs:GetText()
    if t and t ~= "" and not (name == "step" and T.boxed) then -- (what to do now has its own boxes: StepBoxes.lua)
      fs:SetWidth(w)
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", T.child, "TOPLEFT", 0, -y)
      fs:Show()
      y = y + (fs:GetStringHeight() or 12) + GAP[name]
    else
      fs:Hide()
    end
  end
  T.child:SetHeight(y + 8)
  if T.boxed and ns.Boxes then ns.Boxes.lay(T) end
end

-- in a dungeon: the gear to watch for (Engine.lua builds the list in the background); while the suggestions are hidden only its quests
function UI.watchLines(out)
  local name = ns.Collector and ns.Collector.dungeonName()
  local w = ns.state.watch
  if not name or not w or w.dungeon ~= name then return end
  local quests = #w.quests > 0 and GREY .. "Quest rewards: " .. table.concat(w.quests, ", ") .. "|r" or nil
  if not E.shown() then
    if quests then out[#out + 1] = ""; out[#out + 1] = quests end
    return
  end
  out[#out + 1] = ""
  out[#out + 1] = GOLD .. "Watch for in " .. name .. "|r" .. (ns.state.ctx and ns.state.ctx.planned and (GREY .. "  (for your planned " .. (ns.state.ctx.specName or "spec") .. ")|r") or "")
  local n = 0
  for _, it in ipairs(w.items) do
    n = n + 1
    if n > 8 then break end
    local amount = it.kind == "dps" and string.format("+%.1f DPS", it.gain) or ns.Engine.share(it)
    out[#out + 1] = string.format("%s %s%s|r%s", it.link or it.name, GREEN, amount,
      GREY .. (it.vs and (" over " .. it.vs) or "") .. E.withText(it) .. (it.needsLevel and (", level " .. it.needsLevel) or "") .. "|r")
  end
  for _, g in ipairs(w.guide) do
    out[#out + 1] = string.format("%s%s|r %s(guide pick, level %d: %s)|r", BLUE, g.name, GREY, g.level or 0, g.src or "")
  end
  if #w.items == 0 and #w.guide == 0 then
    out[#out + 1] = GREY .. "No known upgrades here yet. The guide learns what drops as you and your group loot.|r"
  end
  out[#out + 1] = quests
end

-- the step in hand, with the objectives of its quest as your log has them (Assist.lua), and the quests that are done along with it
-- (res.together, Nav.lua) with what they still want
local function stepWithObjectives(st, along)
  local t = UI.stepText(st)
  local objs = ns.Assist and ns.Assist.objectives(st)
  if objs then
    -- parts in several places: which one the arrow leads to, and in several zones where each is
    local _, now, zones, one = ns.Assist.part(st)
    local tool, got = nil, nil
    if ns.Tools then tool, got = ns.Tools.order(st) end
    if tool then t = t .. "\n" .. GOLD .. "  > |r" .. WHITE .. tool .. (got and ("  " .. got) or "") .. "|r"; now, zones, one = nil, nil, nil end
    for i, o in ipairs(objs) do
      local z = zones and zones[i]
      t = t .. ((z or one) and i == now and ("\n" .. GOLD .. "  > |r") or "\n    ") .. (o.done and (GREY .. MARK_DONE) or WHITE) .. o.text .. "|r"
        .. (z and (GREY .. "  " .. z .. "|r") or "")
    end
  end
  for _, g in ipairs(st.goods and ns.Supply.lines(st) or {}) do -- (what to buy, and for which quest)
    t = t .. "\n    " .. (g.done and (GREY .. MARK_DONE) or WHITE) .. g.text .. "|r" .. GREY .. "  " .. g.quests .. "|r"
  end
  for i, w in ipairs(along or {}) do
    t = t .. "\n" .. (i == 1 and GOLD .. "At the same time: |r" or "") .. (w.q or "")
    for _, o in ipairs(ns.Assist and ns.Assist.objectives(w) or {}) do
      if not o.done then t = t .. "\n    " .. WHITE .. o.text .. "|r" end
    end
  end
  return t
end

-- a step to come, in one short line: its zone only where that is another one
function UI.brief(st, zone)
  local p = N.place(st)
  return UI.goal(st) .. (st.q and st.a ~= "do" and p.npc and (GREY .. (st.a == "accept" and " from " or " to ") .. "|r" .. p.npc) or "") .. (p.zone and p.zone ~= zone and (GREY .. ", " .. p.zone .. "|r") or "")
end

function UI.refreshTracker()
  local T = tracker
  if not T then return end
  if ns.char.ui.trackerHidden then T:Hide(); return end
  T:Show()
  local show = sections()
  local cur = N.latest()
  T.xpCur = UI.xpLine()
  T.xp:SetText(show.xp and T.xpCur or "")
  T.boxed = show.boxes and cur and cur.step and ns.Boxes and true or false
  local boxed = {}
  if ns.Boxes then for _, s2 in ipairs(ns.Boxes.refresh(T, cur, T.boxed)) do boxed[s2] = true end end
  local rest = {}
  local function gold(line, hit, field, label, st, words, arc, to)
    T[field] = st
    if st then
      line:SetText(GOLD .. label .. " (" .. (arc or st.arc).title .. "):|r " .. (words or first(UI.stepText(st))) .. (to and to ~= st.q and (", for " .. to) or ""))
      hit:Show()
    else
      line:SetText(""); hit:Hide()
    end
  end
  local function finish()
    if ns.Share and ns.Share.enabled() then
      local n = ns.Share.players()
      if n > 0 then
        rest[#rest + 1] = ""
        rest[#rest + 1] = GREY .. string.format("Quest data from %d other player%s.", n, n == 1 and "" or "s") .. "|r"
      end
    end
    if rest[1] == "" then table.remove(rest, 1) end
    T.rest:SetText(table.concat(rest, "\n"))
    UI.layoutTracker()
  end
  if not cur then
    T.title:SetText(BLUE .. "Story guide|r")
    T.progress = nil
    T.arc:SetText("")
    T.story:SetText("No story route for your faction and level yet. More zones are being added.")
    T.step:SetText(""); T.cur = nil; T.stepHit:Hide(); T.headHit:Hide()
    gold(T.classLine, T.classHit, "classSide", "Class", nil)
    gold(T.runLine, T.runHit, "dungeonSide", "Dungeon", nil)
    gold(T.sideLine, T.sideHit, "side", "Side", nil)
    T.storyLine:SetText("")
    UI.watchLines(rest)
    finish()
    return
  end
  -- a chain you follow is the guide while you do: its name, its progress
  local done, total = cur.done, cur.total
  if cur.focus then done, total = cur.focusDone, cur.focusTotal end
  T.title:SetText(BLUE .. (cur.focus and cur.focus.title or cur.route.title) .. "|r")
  -- (the progress bar went with 2.28.0, the owner's wish of 2026-12-30: the tooltip of the chapter's name has the count)
  T.progress = string.format("%d / %d steps  (%d%%)", done, total, math.floor((total > 0 and done / total or 0) * 100 + 0.5))
  local st = cur.step
  T.cur = st
  gold(T.classLine, T.classHit, "classSide", "Class", cur.classSide)
  -- what could be done beside it has a line only if you want it (Show); the tooltip of the chapter's name has it. A dungeon
  -- to go into now is said, and so is a quest right beside your work (The Cook in the Cage: the owner, 2026-12-28).
  local all, go = sections().others, ns.Runs and ns.Runs.line(cur)
  gold(T.runLine, T.runHit, "dungeonSide", "Dungeon", (all or go) and cur.dungeonSide or nil, go, cur.dungeonFor, cur.dungeonLeads)
  gold(T.sideLine, T.sideHit, "side", "Side", (all or cur.side == cur.sideNear) and cur.side or nil, cur.side and cur.side == cur.sideNear and cur.side.a == "accept"
    and first(UI.stepText(cur.side)) .. ", right beside your work" or nil)
  T.storyLine:SetText(all and cur.story and (GOLD .. "Story (" .. cur.story.arc.title .. "):|r " .. first(UI.stepText(cur.story))) or "")
  -- what you chose in the menu, said plainly. (An explanation is for the tooltip of the chapter's name, unless you want them all: Show.)
  local notes, hush = {}, {}
  local function explain(t) if t then notes[#notes + 1] = t; hush[t] = true end end
  local off = ns.Runs and ns.Runs.offText(cur, true) -- (on the way to a dungeon)
  if off then notes[1] = "|r" .. GOLD .. off end
  local front = ns.Runs and ns.Runs.frontText(cur) -- (or done in front of its door)
  if front then notes[#notes + 1] = "|r" .. GOLD .. front end
  local big = ns.Runs and ns.Runs.eliteText(cur, true) -- (an elite quest, and you are alone)
  if big then notes[#notes + 1] = "|r" .. GOLD .. big end
  if N.down() then
    table.insert(notes, 1, "|r" .. GOLD .. (ns.Travel.soul() and "The arrow leads back to your corpse. " or "") .. "This stays your target until you are alive again.")
  end
  if cur.zone and not cur.focus then explain("Your choice of zone. Right-click, Zone, to change it.") end
  if cur.zoneIdle and not cur.focus then explain(cur.zoneIdle .. " has nothing open for you right now, so the story goes on. Right-click, Zone, to choose again.") end
  if cur.shopping then notes[#notes + 1] = ns.Supply.note()
  elseif cur.flight then notes[#notes + 1] = ns.Flights.note()
  elseif cur.homing then -- (what it saves is said below: tipText)
  elseif cur.leavingBeside then
    explain("It is finished, and who takes it is right beside you. After that: " .. first(UI.stepText(cur.leaving)) .. ".")
  elseif cur.leavingOffer then
    explain((cur.leavingOffer == "beside" and "It is offered right beside you" or "It is offered on your way") .. ", and the guide needs it here: taken along now, it saves a trip. After that: "
      .. first(UI.stepText(cur.leaving)) .. " (right-click to go there now).")
  elseif cur.leavingWork then
    explain((st.a == "turnin" and "It is finished, and handed in " or "It is in your quest log and done ")
      .. (cur.leavingWork == "near" and "close by: that before the way leads on" or "on your way") .. ". After that: "
      .. first(UI.stepText(cur.leaving)) .. " (right-click to go there now).")
  elseif cur.leaving then
    local here = N.place(st).zone
    explain((cur.leavingFar and "It is finished and handed in close by: that before you travel on"
      or (cur.leavingOn == "more" and "There is more to do here" or cur.leavingOn and "What you handed in goes on right here" or "It is finished and handed in here") .. ": that before you leave" .. (here and " " .. here or "")) .. ". After that: " .. first(UI.stepText(cur.leaving))
      .. (cur.leavingOn and " (right-click to go there now)." or "."))
  elseif cur.training then
    explain("To your trainer first. Right-click, Skip this step, to go on without it.")
  elseif cur.beside then
    explain(cur.dungeonWhy == "in" and "You are in the dungeon: its quests come first while you are."
      or cur.dungeonWhy == "front" and "The story goes on after it." or "A dungeon quest right beside your way. The story goes on after it.")
  end
  if st and (st.path or st.home) then
    explain((st.path and "The guide goes on once you have the flight path." or "The guide goes on once this inn is your home.") .. " Right-click, Skip this step, to go on without it.")
  end
  if cur.focusLeads and not (cur.leaving or cur.flight or cur.shopping or cur.homing) then explain("It leads to " .. cur.focusLeads .. ", a quest of " .. cur.focus.title .. ".") end
  if cur.focusFirst and not (cur.leaving or cur.flight or cur.shopping or cur.homing) then
    explain(st and st.a == "accept" and st.q == cur.focusFirst and (cur.focus.title .. " goes on with " .. cur.focusFirst .. ", which is taken here.")
      or (cur.focus.title .. " opens after " .. cur.focusFirst .. ", so this comes first."))
  end
  if cur.focusFor then explain("On the way to the " .. cur.focusFor .. ".") end
  if cur.focus then explain("You follow " .. (st and st.arc ~= cur.focus and cur.focus.title or "this chain") .. ". Right-click, Stop following, to go back to the story.") end
  if ns.Keys then
    -- a key's quest that is done in a dungeon; what the door of the one you are led to wants; a key you lack where you are
    local cave = st and cur.focus and st.cave
    local door = cave or st and cur.focus and st.arc.route.dungeonRoute and (st.inside or st.a == "do" and not st.lead and not st.out) and st.arc
    local inside = door and ns.Runs and ns.Runs.inside(door)
    local wants = door and not inside and ns.Keys.door(door, true)
    if wants then notes[#notes + 1] = wants end
    local lack = ns.Keys.hint()
    if lack then notes[#notes + 1] = lack end
  end
  if cur.focus and st and st.early and not (st.wall and st.wall ~= (st.zone or st.arc.zone)) then -- (the road has its own warning, below)
    -- (where the game's own level is known the chapter waits for it: Nav.lua, st.shy)
    notes[#notes + 1] = (st.a == "accept" and st.holdAt and not st.wall and (st.least or 1) <= 1) and ("It may not be on offer before level " .. st.early .. ".")
      or ("It is meant for level " .. st.early .. " and up: expect a hard fight, or bring help.")
  end
  if cur.focus and st and st.late then notes[#notes + 1] = "It is below your level now: it gives little experience." end
  if cur.focusWaiting and cur.focusFull then
    notes[#notes + 1] = ns.Runs.name(cur.focusWaiting) .. " goes on when your quest log has room for its quests."
  elseif cur.focusWaiting and cur.focusFrom then
    explain(cur.focusWaiting.title .. " waits for level " .. cur.focusFrom.least .. ", when the game offers " .. cur.focusFrom.q .. ": the story goes on meanwhile.")
  elseif cur.focusWaiting then
    explain(cur.focusWaiting.title .. (cur.focusAfter and (" waits until " .. cur.focusAfter .. " is done" ..
      (type(cur.focusDungeon) == "string" and (", a quest of " .. cur.focusDungeon) or "") ..
      (cur.focusWants and cur.focusWants.text and (" (" .. cur.focusWants.text:gsub("%.$", "") .. ")") or "")) or " has no step open") .. ": the story goes on meanwhile.")
  end
  if cur.fullFor then
    notes[#notes + 1] = (cur.fullSkipped and "Your quest log is full, and only this hand-in, which you skipped, makes room. Skip it again and it stays out. After that: "
      or "Your quest log is full or nearly so: hand in what is finished first. After that: ") .. first(UI.stepText(cur.fullFor)) .. "."
  elseif ((st and st.a == "accept") or (cur.side and cur.side.a == "accept" and (cur.focus or not cur.noRoom))) and N.logRoom() <= 0 then
    notes[#notes + 1] = "Your quest log is full: hand a quest in, or drop one you won't do, to make room for " .. (st and st.a == "accept" and "this one." or "the next one.")
      .. (cur.spareSkipped and (" You skipped a step of " .. cur.spare.title .. ", for one.")
        or cur.spare and not cur.spareFor and (" " .. cur.spare.title .. " (level " .. cur.spare.level .. ") has gone grey, for one.")
        or cur.forDungeons and (" " .. cur.forDungeons .. " of its quests are for dungeons" .. (cur.spareFor and (", the lowest is " .. cur.spare.title
          .. " (" .. ((cur.spare.level or 0) > 0 and ("level " .. cur.spare.level .. ", ") or "") .. ns.Runs.name(cur.spareFor) .. ")") or "") .. ".") or "")
      .. (cur.tidy and " Right-click: Clean up the quest log shows what can go." or "")
  elseif cur.noRoom and not cur.focus then
    local names = {}
    for _, s2 in ipairs(cur.noRoom) do names[#names + 1] = s2.q end
    notes[#notes + 1] = "Your quest log is full: " .. table.concat(names, " and ") .. " can wait until " .. cur.noRoom[1].with .. " is handed in."
  end
  if cur.borrowedFrom and not cur.focus then explain("Filling a level gap from " .. cur.route.title) end
  if cur.other and not cur.focus then explain("You stay with this storyline. The guide would go on with " .. cur.other.arc.title .. " (right-click to go there).")
  elseif cur.finishing and not cur.focus then explain("Finishing what is left here before the story leads on.") end
  if cur.sideFill and not cur.zone and not cur.focus then
    explain(cur.nextHold and ("The story goes on at level " .. cur.nextHold .. (cur.holdBy and ", when you are high enough for " .. cur.holdBy or "")
      .. ". This side chapter fills the gap.")
      or "The story's own chapters are done here. This side chapter is what is left.")
  end
  -- a long walk where the guide knows no flight path of yours: the game tells them only at a flight master
  if st and ns.Roads and ns.Travel then
    local ok, way = pcall(function()
      local here = ns.Travel.map.quick()
      local plan = ns.Travel.route(st, here)
      -- (or your Hearthstone, a recall or a teleport that beats the road)
      return ns.Hearth and ns.Hearth.note(plan, here) or ns.Roads.advice(plan and plan.road or plan, here)
    end)
    if ok and way then notes[#notes + 1] = way end
  end
  local inn = ns.Hearth and ns.Hearth.tipText()
  if inn then notes[#notes + 1] = inn end
  local skills = ns.Training and ns.Training.tipText()
  if skills then notes[#notes + 1] = skills end
  -- what a quest of your log wants and no place has (st.nowhere): named in an inn or a city, where someone may sell or make it
  if not (cur.focusLeads or cur.shopping) and ns.plain(IsResting and IsResting() or false) then
    for i, s2 in ipairs(N.wanting(cur.id or ns.identity())) do
      if i <= 2 and s2.text then notes[#notes + 1] = "In town you may find what " .. s2.q .. " wants: " .. s2.text end
    end
  end
  -- quests that start from something you loot (Drops.lua)
  if ns.Drops then
    local ok, list = pcall(function() return ns.Drops.notes(cur, ns.Travel and ns.Travel.map.quick()) end)
    if ok then for _, t in ipairs(list) do notes[#notes + 1] = t end else ns.fail("drops", list) end
  end
  local head = {}
  if st then
    local arc = st.arc
    head[1] = string.format("%s%s|r %s%s|r", BLUE, arc.title, GREY, (not cur.focus or cur.focus == arc) and not cur.beside and not cur.training and not cur.leaving and not cur.flight and not cur.shopping and not cur.homing and (done .. "/" .. total) or "")
    local zl = N.zoneLabel(zoneOf(st), cur.id and cur.id.faction, arc.route or cur.route)
    if zl and show.zone then head[#head + 1] = GREY .. zl .. "|r" end
    local intro = show.story and not cur.training and not cur.flight and not cur.shopping and not cur.homing and zoneIntro(st, cur.beside or cur.leaving and not cur.leavingOffer)
    local open = show.open or show.story and storyOpen(st, cur.beside or cur.training or cur.leaving or cur.flight or cur.shopping or cur.homing)
    T.folded = not open
    T.story:SetText(open and (show.story and intro and intro .. "\n\n" or "") .. (arc.story or "") or "")
    T.step:SetText(stepWithObjectives(st, cur.together))
    if T.boxed then T.stepHit:Hide() else T.stepHit:Show() end
    T.headHit:Show()
  else
    head[1] = BLUE .. cur.route.title .. "|r"
    if cur.holdLevel then
      T.story:SetText(string.format("The next story quests are still above your level. The story goes on at %slevel %d|r.", GOLD, cur.holdLevel))
      if #N.dungeons() > 0 then
        T.step:SetText("Fill the gap with the dungeon below and its quests. Rested XP makes it go faster.")
      else
        T.step:SetText("No dungeon fits right now. " .. (ns.db.settings.storyExtras == false and "Turn on story extras in Options for more quests at your level, or hand" or "Hand") .. " in anything you're holding.")
      end
    else
      T.story:SetText("You've finished this route. Well told.")
      T.step:SetText("")
    end
    T.stepHit:Hide(); T.headHit:Hide()
  end
  T.hushed = {}
  for _, n in ipairs(notes) do
    if show.why or not hush[n] then head[#head + 1] = GREY .. n .. "|r" else T.hushed[#T.hushed + 1] = n end
  end
  if cur and not sections().others then -- (the lines the window leaves out)
    for _, o in ipairs({ { "Dungeon", not T.dungeonSide and cur.dungeonSide }, { "Side", not T.side and cur.side }, { "Story", cur.story } }) do
      if o[2] then T.hushed[#T.hushed + 1] = o[1] .. " (" .. o[2].arc.title .. "): " .. first(UI.stepText(o[2])) end
    end
  end
  T.arc:SetText(table.concat(head, "\n"))

  UI.watchLines(rest)
  if st and show.next and #cur.upcoming > 0 then
    rest[#rest + 1] = ""
    rest[#rest + 1] = GOLD .. "Next|r"
    local n = 0
    for _, s2 in ipairs(cur.upcoming) do
      if not boxed[s2] and n < 3 then n = n + 1; rest[#rest + 1] = GREY .. "-|r " .. UI.brief(s2, N.place(st).zone) end
    end
    if n == 0 then rest[#rest], rest[#rest - 1] = nil, nil end
  end
  -- the whole chapter you are in, with state marks
  if st and show.arc then
    rest[#rest + 1] = ""
    rest[#rest + 1] = GOLD .. st.arc.title .. "|r"
    for _, s2 in ipairs(st.arc.steps) do
      if N.applies(s2, cur.id) then
        local mark
        if s2 == st then mark = BLUE .. ">>|r "
        elseif s2.done then mark = MARK_DONE -- left on the step when the route was last worked out
        elseif s2.gate == "outleveled" then mark = GREY .. "(skip)|r "
        elseif s2.gate == "later" then mark = GREY .. UI.laterText(s2) .. "|r "
        elseif s2.gate == "wait" then mark = GREY .. UI.waitText(s2) .. "|r "
        else mark = GREY .. "-|r " end
        rest[#rest + 1] = mark .. first(UI.stepText(s2))
      end
    end
  end
  if show.dungeons then
    local line = dungeonLine(2)
    if line ~= "" then rest[#rest + 1] = ""; rest[#rest + 1] = line end
  end
  -- completed: most recent turn-ins first
  if show.done then
    rest[#rest + 1] = ""
    rest[#rest + 1] = GOLD .. "Completed recently|r"
    local log = ns.char.questTurnIns or {}
    local n = 0
    for i = #log, 1, -1 do
      local e = log[i]
      if e.title then
        n = n + 1
        rest[#rest + 1] = MARK_DONE .. e.title .. GREY .. "  (level " .. tostring(e.level or "?") .. (e.xp and e.xp > 0 and (", " .. e.xp .. " xp") or "") .. ")|r"
        if n >= 25 then break end
      end
    end
    if n == 0 then rest[#rest + 1] = GREY .. "Nothing handed in yet this install.|r" end
  end
  finish()
end

-- ---------- panel ----------
local panel
local function scrollArea(parent)
  local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 12, -60); sf:SetPoint("BOTTOMRIGHT", -32, 12)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(400, 10)
  sf:SetScrollChild(child)
  local fs = text(child)
  fs:SetPoint("TOPLEFT", 0, 0); fs:SetWidth(400)
  fs:SetSpacing(2)
  sf.fs, sf.child = fs, child
  return sf
end

local function buildPanel()
  panel = CreateFrame("Frame", "JLGPanel", UIParent, BD)
  panel:SetSize(460, 480)
  backdrop(panel)
  movable(panel, "panelPos")
  loadPos(panel, "panelPos", { "CENTER", UIParent, "CENTER", 0, 40 })
  panel:SetFrameStrata("HIGH")
  panel:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, "JLGPanel") end

  local title = text(panel, "big")
  title:SetPoint("TOPLEFT", 14, -10)
  panel.title = title
  local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)

  panel.tabs, panel.views = {}, {}
  local names = { "Route", "Character" }
  for i, name in ipairs(names) do
    local b = button(panel, name, 90, function() UI.showTab(name) end)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 94, -30)
    panel.tabs[name] = b
  end
  panel.views.Route = scrollArea(panel)
  panel.views.Character = scrollArea(panel)

  local opt = button(panel, "Options", 90, function() if ns.Options then ns.Options.toggle() end end)
  opt:SetPoint("TOPLEFT", 12 + 2 * 94, -30)
  local pb = button(panel, "Tracker", 90, function() UI.toggleTracker() end)
  pb:SetPoint("TOPLEFT", 12 + 3 * 94, -30)
end

function UI.showTab(name)
  if not panel then return end
  for n, v in pairs(panel.views) do if n == name then v:Show() else v:Hide() end end
  ns.char.ui.tab = name
  UI.refreshPanel()
end

local STATE_MARK = { done = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t ", current = BLUE .. ">>|r ", todo = GREY .. "-|r " }
-- a chapter in full: its title, its story and every step with its mark
local function chapterText(out, arc, cur)
  out[#out + 1] = GOLD .. arc.title .. "|r" .. (arc.lvl and (GREY .. "  level " .. arc.lvl .. "|r") or "") .. (arc.side and (GREY .. "  (side)|r") or "")
  if arc.story then out[#out + 1] = "|cffbfd0e6" .. arc.story .. "|r" end
  for _, st in ipairs(arc.steps) do
    -- st.done, st.gate: left on each step when the route was last worked out (Nav.lua)
    local mark
    if st == cur.step then mark = STATE_MARK.current
    elseif st.done or ns.char.manualDone[st.key] or (ns.char.ui.skipped and ns.char.ui.skipped[st.key]) then mark = STATE_MARK.done
    elseif st.gate == "outleveled" then mark = GREY .. "(outleveled)|r "
    elseif st.gate == "later" then mark = GREY .. UI.laterText(st) .. "|r "
    elseif st.gate == "wait" then mark = GREY .. UI.waitText(st) .. "|r "
    else mark = STATE_MARK.todo end
    out[#out + 1] = mark .. UI.stepText(st):gsub("\n", "\n    ")
  end
  out[#out + 1] = ""
end
local function routeText()
  local cur = N.latest()
  if not cur then return "No story route for your faction and level yet." end
  local out = { UI.xpLine(), "" }
  -- dungeons first
  local ds = N.dungeons()
  out[#out + 1] = GOLD .. "Dungeons for your level|r " .. GREY .. "(dungeon quests may be orange or red)|r"
  if #ds == 0 then out[#out + 1] = GREY .. "None in range right now.|r" end
  for i, d in ipairs(ds) do
    -- the two best fits get their quests listed; the others stay one line each, so the route below isn't buried
    local full = i <= 2
    local extra = d.where or ""
    if not full then
      extra = #d.quests > 0 and (GREY .. string.format("%d quest%s", #d.quests, #d.quests == 1 and "" or "s")) or ""
    end
    out[#out + 1] = string.format("%s%s|r %s(%d-%d, %s)|r  %s", d.status == "now" and GREEN or GOLD, d.name, GREY, d.min, d.max,
      d.status == "now" and "go now" or "in a level or two", extra) .. "|r"
    if full then
      for _, q in ipairs(d.quests) do
        local mark = q.state ~= "none" and (GREEN .. "have|r ") or q.inside and (GREY .. "inside|r ")
          or q.after and (GREY .. "later|r ") or (GREY .. "pick up|r ")
        local where = q.where or ""
        if where == "" and q.state == "none" then where = "giver not known yet (it may start inside)" end
        if q.after then where = "after " .. q.after .. (where ~= "" and (": " .. where) or "") end
        if q.xp and q.xp > 0 then where = where .. (where ~= "" and ", " or "") .. q.xp .. " XP" end
        out[#out + 1] = "    " .. mark .. GOLD .. q.title .. "|r" .. GREY .. "  " .. where .. "|r"
      end
    end
  end
  out[#out + 1] = ""
  if cur.focus then
    out[#out + 1] = BLUE .. "The chain you follow|r  " .. GREY .. cur.focusDone .. " of " .. cur.focusTotal .. " steps|r"
    chapterText(out, cur.focus, cur)
  end
  out[#out + 1] = BLUE .. cur.route.title .. "|r  " .. GREY .. cur.done .. " of " .. cur.total .. " steps" ..
    ((cur.outleveled or 0) > 0 and (", " .. cur.outleveled .. " outleveled and skipped") or "") .. "|r"
  out[#out + 1] = GREY .. "Quest levels: green and yellow are shown. Orange and red open-world quests wait until they turn yellow. ~ means estimated.|r"
  out[#out + 1] = ""
  local id = ns.identity()
  local zones, byZone = {}, {}
  for _, arc in ipairs(cur.route.arcs) do
    local z = arc.zone or "Other"
    if not byZone[z] then byZone[z] = {}; zones[#zones + 1] = z end
    table.insert(byZone[z], arc)
  end
  local ordered = {}
  for _, z in ipairs(zones) do for _, arc in ipairs(byZone[z]) do ordered[#ordered + 1] = arc end end
  local lastZone
  for _, arc in ipairs(ordered) do
    local z = arc.zone or "Other"
    if z ~= lastZone then
      lastZone = z
      out[#out + 1] = BLUE .. (N.zoneLabel(arc.zone, id.faction, cur.route) or "Other") .. "|r"
    end
    chapterText(out, arc, cur)
  end
  -- your class quest chains: they run beside the story, and the tracker's side line shows their next step
  local skipped = ns.char.ui.skipped or {}
  for _, r in ipairs(ns.Routes) do
    if r.sideRoute and (r.faction == id.faction or r.faction == "Both") then
      local doneMap = N.stepStates(r)
      local header
      for _, arc in ipairs(r.arcs) do
        if N.arcFits(arc, id) then
          local lines, left = {}, 0
          for _, st in ipairs(arc.steps) do
            if N.applies(st, id) then
              local isDone = doneMap[st] or skipped[st.key]
              if not isDone then left = left + 1 end
              local mark = (st == cur.classSide and STATE_MARK.current) or (isDone and STATE_MARK.done) or STATE_MARK.todo
              lines[#lines + 1] = mark .. UI.stepText(st):gsub("\n", "\n    ")
            end
          end
          if #lines > 0 then
            if not header then
              header = true
              out[#out + 1] = BLUE .. r.title .. "|r  " .. GREY .. "(beside the story: the tracker's gold Class line shows the next step. The tracker's menu follows or skips a chain.)|r"
            end
            out[#out + 1] = GOLD .. arc.title .. "|r" .. GREY .. "  level " .. (arc.lvl or "?") .. (left == 0 and "  (done)" or "") .. "|r"
            if left > 0 then
              if arc.story then out[#out + 1] = "|cffbfd0e6" .. arc.story .. "|r" end
              for _, l in ipairs(lines) do out[#out + 1] = l end
            end
            out[#out + 1] = ""
          end
        end
      end
    end
  end
  return table.concat(out, "\n")
end
UI.routeText = routeText

local function characterText()
  local r = ns.state.recs
  local id = ns.identity()
  local out = {}
  out[#out + 1] = string.format("%s%s %s|r, level %d / %s", GOLD, id.raceName or "", id.className or "", id.level, ns.state.specName or "spec unknown")
  local gear = E.shown()
  if not r or gear and not r.upgrades then -- (the suggestions were only just turned on)
    out[#out + 1] = GREY .. (E.busy() and "Working it out in the background..." or "Waiting for the first evaluation (out of combat).") .. "|r"
    return table.concat(out, "\n")
  end
  if r.simulated and r.dps then
    out[#out + 1] = string.format("Simulated damage: %s%.1f DPS|r over a 15-second fight against a mob of your level.", BLUE, r.dps)
  end
  out[#out + 1] = ""
  -- talents
  if (r.unspent or 0) > 0 or #r.talentAdvice > 0 then
    out[#out + 1] = GOLD .. "Talents|r"
    if (r.unspent or 0) > 0 then out[#out + 1] = string.format("You have %d unspent point%s.", r.unspent, r.unspent == 1 and "" or "s") end
    for i, t in ipairs(r.talentAdvice) do
      if i > 6 then break end
      out[#out + 1] = string.format(r.talentPlan and "- %s: %d, plan %d" or "- %s: %d/%d by now", t.name, t.have, t.want)
    end
    out[#out + 1] = ""
  end
  local checked = GREY .. "Updated " .. date("%H:%M", r.updated) .. ". Re-checks itself when your gear, %slevel or talents change.|r"
  if not gear then
    out[#out + 1] = GREY .. "The gear suggestions are off for now (Options, Gear advice): the values behind them are still being measured.|r"
    out[#out + 1] = ""
    out[#out + 1] = checked:format("")
    return table.concat(out, "\n")
  end
  -- upgrades
  out[#out + 1] = GOLD .. "Upgrades in your bags|r"
  if #r.upgrades == 0 then out[#out + 1] = GREY .. "Nothing in your bags beats what you're wearing.|r" end
  for i, u in ipairs(r.upgrades) do
    if i > 8 then break end
    local amt = u.kind == "dps" and string.format("%+.1f DPS (%+.1f%%)", u.gain, u.pct) or ns.Engine.share(u)
    out[#out + 1] = string.format("- %s  %s%s|r%s%s", u.link or u.name, GREEN, amt, GREY .. (u.vs and (" over " .. u.vs) or "") .. E.withText(u) .. "|r",
      u.needsLevel and (" " .. GOLD .. "at level " .. u.needsLevel .. "|r") or "")
  end
  -- weapon targets
  if #r.weaponTargets > 0 then
    out[#out + 1] = ""
    out[#out + 1] = GOLD .. "Weapons worth chasing|r"
    for i, w in ipairs(r.weaponTargets) do
      if i > 5 then break end
      out[#out + 1] = string.format("- %s %s(level %d)|r  %s%+.1f DPS (%+.1f%%)|r\n    %s%s|r", w.name, GREY, w.level, GREEN, w.gain, w.pct, GREY, w.src or "")
    end
  end
  -- weights
  out[#out + 1] = ""
  out[#out + 1] = GOLD .. "What stats are worth to you|r " .. GREY .. "(per point; crit, hit, haste per 1%)|r"
  local order = { "wdps", "rwdps", "str", "agi", "int", "sp", "heal", "ap", "crit", "hit", "haste", "exp", "spi", "mp5", "sta" }
  local names = { wdps = "Weapon DPS", rwdps = "Ranged weapon DPS", str = "Strength", agi = "Agility", int = "Intellect", sp = "Spell power",
    heal = "Healing", ap = "Attack power", crit = "Crit", hit = "Hit", haste = "Haste", exp = "Expertise", spi = "Spirit", mp5 = "Mana per 5", sta = "Stamina" }
  local row = {}
  for _, k in ipairs(order) do
    local v = r.weights and r.weights[k]
    -- the next 1%, with what you have: little once you are at the cap
    if v and (k == "hit" or k == "exp") then v = ns.Specs.score(r.weights, { [k] = 1 }, r.have) end
    if v and v > 0.04 then row[#row + 1] = string.format("%s %.2f", names[k], v) end
  end
  out[#out + 1] = table.concat(row, " / ")
  out[#out + 1] = ""
  out[#out + 1] = checked:format("bags, ")
  return table.concat(out, "\n")
end

function UI.refreshPanel()
  if not panel or not panel:IsShown() then return end
  panel.title:SetText(BLUE .. "Jartin's Leveling Guide|r  story quests" .. (E.shown() and " & gear advice" or ""))
  local tab = ns.char.ui.tab or "Route"
  local view = panel.views[tab]
  if tab == "Route" then view.fs:SetText(routeText())
  elseif tab == "Character" then view.fs:SetText(characterText()) end
  if view.fs then view.child:SetHeight(view.fs:GetStringHeight() + 20) end
end

function UI.togglePanel()
  if not panel then buildPanel() end
  if panel:IsShown() then panel:Hide() else
    N.invalidate() -- opened by hand: show it fresh
    panel:Show()
    local tab = ns.char.ui.tab
    if tab ~= "Route" and tab ~= "Character" then tab = "Route" end
    UI.showTab(tab)
  end
end

-- One pass for every window. Your place in the route is worked out afresh, once (N.invalidate), and every window
-- reads that one answer (N.latest), however many are open.
function UI.refresh()
  N.invalidate()
  UI.refreshTracker()
  UI.refreshPanel()
  if ns.Arrow then ns.Arrow.refresh() end
  if ns.Assist then ns.Assist.refresh() end
  if ns.Actions then ns.Actions.refresh() end
  if ns.Ask then ns.Ask.look() end
end

-- ---------- tooltips ----------
local tipLines = {} -- tooltip -> { link, fs }: the line we added, so it can be corrected in place
local function onTooltipItem(tt)
  if not ns.db or ns.db.settings.tooltips == false then return end
  local _, link = tt:GetItem()
  if not link then return end
  local line = E.tooltipLine(link)
  if line then
    tt:AddLine(line)
    local rec = tipLines[tt]
    if not rec then rec = {}; tipLines[tt] = rec end
    local name, n = tt.GetName and tt:GetName(), tt.NumLines and tt:NumLines()
    rec.link, rec.fs = link, (name and n and _G[name .. "TextLeft" .. n]) or nil
    tt:Show()
  end
end
-- a two-hander's simulated figure has arrived (Engine.lua): if its tooltip is still up, put it in
ns.on("CE_TIP", function(link)
  for tt, rec in pairs(tipLines) do
    if rec.link == link and rec.fs and tt.IsShown and tt:IsShown() then
      local _, shownLink = tt:GetItem()
      local line = shownLink == link and E.tooltipLine(link)
      if line then rec.fs:SetText(line); tt:Show() end
    end
  end
end)
local function hookTooltips()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt) if tt == GameTooltip or tt == ItemRefTooltip then onTooltipItem(tt) end end)
  else
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
      if tt and tt.HookScript then tt:HookScript("OnTooltipSetItem", onTooltipItem) end
    end
  end
end

-- ---------- wiring ----------
ns.on("CE_LOADED", function()
  buildTracker()
  hookTooltips()
  ns.after(2, UI.refresh)
end)
local navPending = false
ns.on("CE_NAV", function()
  -- what moves your place in the route can come in bursts (a turn-in is several events): one refresh for them all
  if navPending then return end
  navPending = true
  ns.after(0.15, function() navPending = false; UI.refresh() end)
end)
-- an objective's count: what shows it, without working the route out again
ns.on("CE_PROGRESS", function()
  UI.refreshTracker()
  if ns.Arrow then ns.Arrow.refresh() end
  if ns.Assist then ns.Assist.refresh() end
  if ns.Actions then ns.Actions.refresh() end
end)
-- experience: the XP line alone, nothing worked out again
ns.on("CE_XP", function()
  if tracker and tracker.IsShown and tracker:IsShown() and not ns.char.ui.trackerHidden then
    local line = UI.xpLine()
    if tracker.xpCur ~= line then tracker.xpCur = line; tracker.xp:SetText(sections().xp and line or ""); UI.layoutTracker() end
  end
end)
ns.on("CE_RECS", function() UI.refreshPanel() end)
ns.on("CE_GEAR", function() UI.refreshPanel(); UI.refreshTracker() end) -- the gear suggestions were turned on or off
ns.on("CE_WATCH", function() UI.refreshTracker() end) -- the dungeon's watch list is ready
ns.on("CE_WAY", function() UI.refreshTracker(); if ns.Assist then ns.Assist.refresh() end; if ns.Actions then ns.Actions.refresh() end end) -- a quicker way, or an inn (Hearth.lua)

SLASH_JARTINSGUIDE1 = "/jlg"
SlashCmdList.JARTINSGUIDE = function(msg)
  msg = (msg or ""):lower()
  if msg == "snap" then
    ns.snapshot("manual"); ns.print("snapshot taken. /reload or log out to write it to disk.")
  elseif msg == "tracker" or msg == "playbook" or msg == "pb" then
    UI.toggleTracker() -- (the Playbook is part of the tracker since 2.14.0)
  elseif msg == "menu" then
    UI.openTrackerMenu()
  elseif msg == "target" or msg == "key" then
    if ns.Assist then ns.Assist.keyHelp() end
  elseif msg == "options" or msg == "config" or msg == "opt" then
    if ns.Options then ns.Options.toggle() end
  elseif msg == "arrow" or msg:find("^arrow ") then
    -- /jlg arrow: show it and say what it's doing; /jlg arrow off: hide it; /jlg arrow reset: back to the top of the screen
    local arg = msg:match("^arrow%s+(%a+)")
    if arg == "off" or arg == "hide" then
      ns.db.settings.arrow = false; if ns.Arrow then ns.Arrow.apply() end; ns.print("arrow hidden. /jlg arrow brings it back.")
    elseif ns.Arrow then
      ns.db.settings.arrow = true
      if arg == "reset" then ns.Arrow.reset() end
      ns.Arrow.apply(); ns.Arrow.refresh()
      if ns.Arrow.frame and ns.Arrow.frame.GetScript and ns.Arrow.frame:GetScript("OnUpdate") then ns.Arrow.frame:GetScript("OnUpdate")(ns.Arrow.frame, 1) end
      ns.print("arrow: " .. ns.Arrow.status())
    end
  elseif msg == "size" or msg:find("^size ") then
    -- /jlg size: the tracker's size; /jlg size 400 500 sets it; /jlg size reset is the standard one
    local w, h = msg:match("^size%s+(%d+)%D+(%d+)")
    if msg:find("reset") or msg:find("standard") then UI.setTrackerSize(nil, nil, "slash")
    elseif w then UI.setTrackerSize(tonumber(w), tonumber(h), "slash") end
    w, h = UI.trackerSize()
    ns.print(string.format("tracker window: %d x %d. Drag one of its bottom corners to resize it, or type /jlg size 400 500 (/jlg size reset: the standard %d x %d).", w, h, UI.STD_W, UI.STD_H))
  elseif msg == "text" or msg:find("^text ") then
    -- /jlg text: the size of the tracker's letters; /jlg text 14 sets it; /jlg text reset is the game's own
    local n = msg:match("^text%s+(%d+)")
    if msg:find("reset") or msg:find("standard") then UI.setTextSize(nil)
    elseif n then UI.setTextSize(tonumber(n)) end
    ns.print(string.format("tracker text size: %d. The standard is %d: /jlg text %d to %d sets another, /jlg text reset goes back.", UI.textSize(), UI.TEXT_STD, UI.TEXT_MIN, UI.TEXT_MAX))
  elseif msg == "reset" then
    ns.char.manualDone, ns.char.ui.skipped, ns.char.reached, ns.char.ui.marks = {}, {}, {}, nil
    ns.print("route progress marks cleared."); N.mine(); UI.refresh()
  elseif msg:find("^side") or msg:find("^class") then
    -- /jlg class [skip]: your class chain; /jlg side [skip]: the story's side arc
    local cur = N.current()
    local st = cur and (msg:find("^class") and cur.classSide or cur.side)
    if not st then ns.print("nothing on that line right now.")
    elseif msg:find("skip") then N.skipArc(st.arc); ns.print("skipped the chain: " .. st.arc.title)
    else N.markDone(st); ns.print("done: " .. UI.stepText(st):gsub("\n.*", "")) end
  elseif msg == "talents" or msg == "plan" then
    if ns.Talents then ns.Talents.toggle() end
  elseif msg == "share" or msg:find("^share ") then
    if ns.Share then ns.Share.slash(msg:match("^share%s+(%a+)")) end
  elseif msg == "measure" or msg:find("^measure ") then
    -- /jlg measure: what the guide has counted of your fights for the combat simulators; off, on, clear
    if ns.Measure then ns.Measure.slash(msg:match("^measure%s+(%a+)")) end
  elseif msg == "export" or msg == "import" then
    -- your copy's record as a code to hand to the guide's author or a friend, and the way to read one
    if ns.DataCode then ns.DataCode.show(msg) end
  elseif msg == "status" then
    local when = ns.char.updated and date("%b %d %H:%M", ns.char.updated) or "never"
    ns.print(string.format("last snapshot %s; spec %s; %d quest turn-ins logged.", when, ns.state.specName or "?", #ns.char.questTurnIns))
    local c = ns.db.collected
    local nq = 0
    if c then for _ in pairs(c.quests) do nq = nq + 1 end end
    ns.print(string.format("collected data: %d quest%s recorded so far (givers, turn-ins, levels, objective spots).", nq, nq == 1 and "" or "s"))
    if ns.Share then
      local s = ns.Share.stats()
      ns.print(string.format("data sharing %s: %d quests known, %d with data from others (%d players), %d records received, %d shared.",
        ns.Share.enabled() and "on" or "off", s.quests, s.fromOthers, s.players, s.received, s.sent))
      if s.zones + s.nodes + s.docks + s.drops > 0 then
        ns.print(string.format("from others: %d zone map placements, %d flight path spots, %d dock spots, %d dungeon drops.",
          s.zones, s.nodes, s.docks, s.drops))
      end
      if ns.Share.enabled() then
        local api = ns.db.api or {}
        ns.print(string.format("hellos: %d to players nearby, %d received%s; whisper self-test %s; %d waiting to send.",
          s.pings, s.met, s.home > 0 and string.format(", %d to the guide's author", s.homePings) or "",
          api.shareLoop == "ok" and "passed" or (api.shareLoop == "sent" and "not answered yet" or "not run yet"), s.pending))
      end
      -- the code the uploader program sends (a download of its own); made when the game saves
      local up = ns.Share.uploadInfo and ns.Share.uploadInfo()
      if not ns.Share.stageWanted() then
        ns.print("upload code: off (Options, Sharing).")
      elseif up then
        ns.print(string.format("upload code: made %s, %d characters in %d part%s. The guide's uploader sends it (a download of its own: %s).",
          date("%b %d %H:%M", up.at or 0), up.size, up.parts, up.parts == 1 and "" or "s", ns.UPLOADER_AT))
      else
        ns.print("upload code: not made yet. The guide makes it when the game saves (logout or /reload).")
      end
    end
    if ns.Measure then ns.print(ns.Measure.status()) end
    ns.print("version " .. tostring(ns.VERSION) .. ".")
    if ns.char.lastError then ns.print("|cffff6060last error this session:|r " .. ns.char.lastError) end
    local errs = ns.char.errors
    local e = errs and errs[#errs]
    if e and not ns.char.lastError then
      ns.print(string.format("%slast error on record (version %s, %s%s):|r %s", GREY, tostring(e.v), date("%b %d %H:%M", e.t or 0),
        (e.n or 1) > 1 and (", " .. e.n .. " times") or "", tostring(e.msg)))
    end
  else
    UI.togglePanel()
  end
end
