-- UI.lua: the tracker (the one window that is always on screen) and its right-click menu, the guide panel,
-- item tooltips, slash commands
local _, ns = ...
local UI = {}
ns.UI = UI
local N, E = ns.Nav, ns.Engine
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil

local GOLD, GREY, BLUE, GREEN, WHITE = "|cffffd100", "|cff9d9d9d", "|cff4cc3ff", "|cff40ff40", "|cffffffff"
local VERB = { accept = "Accept", ["do"] = "Complete", turnin = "Turn in", go = "Go to", note = "" }

local function backdrop(f)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.04, 0.07, 0.12, 0.88)
    f:SetBackdropBorderColor(0.3, 0.45, 0.65, 0.9)
  end
end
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

function UI.stepText(st)
  if not st then return "" end
  local parts = {}
  if st.qlevel and st.q then
    parts[#parts + 1] = (N.COLOR[st.diff] or GREY) .. "[" .. (st.qlevelSure and "" or "~") .. st.qlevel .. "]|r"
  end
  local verb = VERB[st.a] or ""
  if st.q then parts[#parts + 1] = (verb ~= "" and (verb .. " ") or "") .. GOLD .. st.q .. "|r"
  elseif verb ~= "" then parts[#parts + 1] = verb end
  local p = N.place(st)
  if p.npc then
    local prep = (st.a == "accept" and "from ") or (st.a == "turnin" and "to ") or ""
    parts[#parts + 1] = prep .. WHITE .. p.npc .. "|r"
  end
  if p.zone and p.x then parts[#parts + 1] = GREY .. string.format("%s (%.0f, %.0f)", p.zone, p.x, p.y) .. "|r"
  elseif p.zone then parts[#parts + 1] = GREY .. p.zone .. "|r" end
  local line = table.concat(parts, " ")
  local drop = ns.Drops and ns.Drops.line(st)
  if drop then line = (line ~= "" and (line .. "\n") or "") .. drop end
  if st.text then line = (line ~= "" and (line .. "\n") or "") .. st.text end
  local door = ns.Travel and ns.Travel.doorTo and ns.Travel.doorTo(p)
  if door then
    line = line .. "\n" .. (p.npc and (p.npc .. " is") or "It is") .. " in " .. door.name .. ": the way in is at " ..
      string.format("%.1f, %.1f", door.x, door.y):gsub("%.0", "") .. "."
  end
  if st.opt then line = line .. GREY .. "  (story extra)|r" end
  if (st.diff == "orange" or st.diff == "red") and N.isDungeonQuest(st) then line = line .. GREY .. "  (dungeon quest)|r" end
  if st.unsure and st.a == "turnin" and not p.real then line = line .. GREY .. "  (turn-in NPC unconfirmed; any turn-in counts)|r" end
  return line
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
--     sep = true, func, sub = items, or a function that returns them }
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
local SECTIONS = { { "story", "Story intro" }, { "next", "Next steps" }, { "arc", "This chapter's steps" },
  { "dungeons", "Dungeons" }, { "done", "Completed recently" } }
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
  return ui.trackerShow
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
  local function chainItem(c, name, what)
    local state = (c.focused and "following") or (c.left == 0 and ((c.grey > 0 and "below your level") or (c.skipped and "skipped") or "done"))
      or (c.next and (c.left .. " steps")) or (c.drop and "from a drop") or (c.at and ("from level " .. c.at)) or (c.left .. " steps")
    local sub = {}
    if c.next then sub[#sub + 1] = { text = "Next: " .. first(UI.stepText(c.next)), info = true }
    elseif c.drop then sub[#sub + 1] = { text = "It starts from something you loot", info = true }
    elseif c.left > 0 and c.at then sub[#sub + 1] = { text = "The guide would start it at level " .. c.at, info = true } end
    if c.left > 0 or c.grey > 0 or c.skipped then
      sub[#sub + 1] = { text = what and "Follow this dungeon now" or "Follow this chain now", checked = c.focused, func = function() N.focusArc((not c.focused) and c.arc or nil) end }
    end
    if c.left > 0 then sub[#sub + 1] = { text = what and "Skip its quests" or "Skip this chain", func = function() N.skipArc(c.arc) end } end
    if c.skipped then sub[#sub + 1] = { text = what and "Bring its quests back" or "Bring this chain back", func = function() N.unskipArc(c.arc) end } end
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
  add({ text = "Dungeons", sub = function()
    local out, later = {}, {}
    local id = ns.identity()
    for _, c in ipairs(N.dungeonChains()) do
      local list, have, done = {}, 0, 0
      for _, s in ipairs(c.arc.steps) do
        if s.a == "accept" and not s.lead and not s.errand and N.applies(s, id) then
          local state = N.stepState(s)
          if state == "done" then done = done + 1 elseif state ~= "none" then have = have + 1 end
          list[#list + 1] = { text = s.q, info = true, right = (state == "done" and "done") or (state ~= "none" and "in your log")
            or (s.inside and "inside") or (s.gate == "wait" and (s.after and not s.fromDrop and ("after " .. s.after) or "from a drop")) or s.zone or "" }
        end
      end
      if #list > 0 then
        local row = chainItem(c, c.title .. GREY .. "  (" .. (c.lvl or "?") .. ")|r", true)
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
local STD_W, STD_H, MIN_W, MIN_H = 320, 300, 220, 120
local FOOT = 20 -- the band at the window's foot: the two grips sit in it, clear of the text and of the scroll bar
UI.STD_W, UI.STD_H = STD_W, STD_H
UI.WIDTHS = { { "Narrow", 240 }, { "Standard", STD_W }, { "Wide", 420 }, { "Wider", 540 } }
UI.HEIGHTS = { { "Short", 200 }, { "Standard", STD_H }, { "Tall", 440 }, { "Taller", 600 } }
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
  -- progress bar
  T.bar = CreateFrame("StatusBar", nil, T)
  T.bar:SetPoint("TOPLEFT", 10, -26); T.bar:SetPoint("TOPRIGHT", -10, -26)
  T.bar:SetHeight(10)
  T.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  T.bar:SetStatusBarColor(0.3, 0.65, 1)
  T.bar:SetMinMaxValues(0, 1)
  T.bar.bg = T.bar:CreateTexture(nil, "BACKGROUND")
  T.bar.bg:SetAllPoints()
  if T.bar.bg.SetColorTexture then T.bar.bg:SetColorTexture(0, 0, 0, 0.5) end
  T.barText = T.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  T.barText.jlgFont, T.barText.jlgBase = "GameFontHighlightSmall", 10
  T.barText:SetPoint("CENTER")
  T.fonts = { T.title, T.barText } -- every string of the window: they take the text size chosen

  local sf = CreateFrame("ScrollFrame", "JLGTrackerScroll", T, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 10, -42); sf:SetPoint("BOTTOMRIGHT", -28, FOOT)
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
      if not st then return end
      if field == "dungeonSide" and st.a == "do" then return end -- a run isn't done by a click
      -- a quest's step ticks itself; a note or a travel step takes your word for it. The gold lines always did.
      if field ~= "cur" or st.a == "note" or st.a == "go" then N.markDone(st) end
    end)
    b:SetScript("OnEnter", function(self)
      local st = T[field]
      if not st or not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine(st.arc.title, 1, 0.82, 0)
      GameTooltip:AddLine(UI.stepText(st), 1, 1, 1, true)
      if field == "dungeonSide" and st.xp then GameTooltip:AddLine(commas(st.xp) .. " experience", 0.5, 0.8, 1) end
      if field == "dungeonSide" and st.a == "do" then GameTooltip:AddLine(tip, 0.6, 0.6, 0.6, true)
      elseif field ~= "cur" or st.a == "note" or st.a == "go" then GameTooltip:AddLine("Click: done.  " .. tip, 0.6, 0.6, 0.6, true)
      else GameTooltip:AddLine(tip, 0.6, 0.6, 0.6, true) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:Hide()
    return b
  end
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
    -- the title, the bar under it and where the text begins, by the height of the letters: 26, 10 and 42 at the
    -- game's own size
    local barTop = 8 + (size + 2) + 6
    T.bar:ClearAllPoints()
    T.bar:SetPoint("TOPLEFT", 10, -barTop); T.bar:SetPoint("TOPRIGHT", -10, -barTop)
    T.bar:SetHeight(size)
    T.sf:ClearAllPoints()
    T.sf:SetPoint("TOPLEFT", 10, -(barTop + size + 6)); T.sf:SetPoint("BOTTOMRIGHT", -28, FOOT)
    T.headFor = size
  end
  local w = math.max(150, (tonumber(T:GetWidth()) or STD_W) - 44)
  T.child:SetWidth(w)
  local y = 0
  for _, name in ipairs(PARTS) do
    local fs = T[name]
    local t = fs:GetText()
    if t and t ~= "" then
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
end

-- in a dungeon: the gear to watch for (Engine.lua builds the list in the background)
function UI.watchLines(out)
  local name = ns.Collector and ns.Collector.dungeonName()
  local w = ns.state.watch
  if not name or not w or w.dungeon ~= name then return end
  out[#out + 1] = ""
  out[#out + 1] = GOLD .. "Watch for in " .. name .. "|r" .. (ns.state.ctx and ns.state.ctx.planned and (GREY .. "  (for your planned " .. (ns.state.ctx.specName or "spec") .. ")|r") or "")
  local n = 0
  for _, it in ipairs(w.items) do
    n = n + 1
    if n > 8 then break end
    local amount = it.kind == "dps" and string.format("+%.1f DPS", it.gain) or string.format("+%.1f%%", it.pct)
    out[#out + 1] = string.format("%s %s%s|r%s", it.link or it.name, GREEN, amount,
      GREY .. (it.vs and (" over " .. it.vs) or "") .. E.withText(it) .. (it.needsLevel and (", level " .. it.needsLevel) or "") .. "|r")
  end
  for _, g in ipairs(w.guide) do
    out[#out + 1] = string.format("%s%s|r %s(guide pick, level %d: %s)|r", BLUE, g.name, GREY, g.level or 0, g.src or "")
  end
  if #w.items == 0 and #w.guide == 0 then
    out[#out + 1] = GREY .. "No known upgrades here yet. The guide learns what drops as you and your group loot.|r"
  end
  if #w.quests > 0 then out[#out + 1] = GREY .. "Quest rewards: " .. table.concat(w.quests, ", ") .. "|r" end
end

-- the step in hand, with the objectives of its quest as your log has them (Assist.lua)
local function stepWithObjectives(st)
  local t = UI.stepText(st)
  local objs = ns.Assist and ns.Assist.objectives(st)
  if objs then
    -- parts in several zones: where each is, and which one the arrow leads to
    local _, now, zones = ns.Assist.part(st)
    for i, o in ipairs(objs) do
      local z = zones and zones[i]
      t = t .. (z and i == now and ("\n" .. GOLD .. "  > |r") or "\n    ") .. (o.done and (GREY .. MARK_DONE) or WHITE) .. o.text .. "|r"
        .. (z and (GREY .. "  " .. z .. "|r") or "")
    end
  end
  return t
end

function UI.refreshTracker()
  local T = tracker
  if not T then return end
  if ns.char.ui.trackerHidden then T:Hide(); return end
  T:Show()
  local show = sections()
  local cur = N.latest()
  T.xpCur = UI.xpLine()
  T.xp:SetText(T.xpCur)
  local rest = {}
  local function gold(line, hit, field, label, st, words)
    T[field] = st
    if st then
      line:SetText(GOLD .. label .. " (" .. st.arc.title .. "):|r " .. (words or first(UI.stepText(st))))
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
    T.bar:SetValue(0); T.barText:SetText("")
    T.arc:SetText("")
    T.story:SetText("No story route for your faction and level yet. More zones are being added.")
    T.step:SetText(""); T.cur = nil; T.stepHit:Hide()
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
  local frac = total > 0 and done / total or 0
  T.bar:SetValue(frac)
  T.barText:SetText(string.format("%d / %d steps  (%d%%)", done, total, math.floor(frac * 100 + 0.5)))
  local st = cur.step
  T.cur = st
  gold(T.classLine, T.classHit, "classSide", "Class", cur.classSide)
  gold(T.runLine, T.runHit, "dungeonSide", "Dungeon", cur.dungeonSide, ns.Runs and ns.Runs.line(cur))
  gold(T.sideLine, T.sideHit, "side", "Side", cur.side)
  T.storyLine:SetText(cur.story and (GOLD .. "Story (" .. cur.story.arc.title .. "):|r " .. first(UI.stepText(cur.story))) or "")
  -- what you chose in the menu, said plainly
  local notes = {}
  if cur.zone and not cur.focus then notes[#notes + 1] = "Your choice of zone. Right-click, Zone, to change it." end
  if cur.zoneIdle and not cur.focus then notes[#notes + 1] = cur.zoneIdle .. " has nothing open for you right now, so the story goes on. Right-click, Zone, to choose again." end
  if cur.beside then
    notes[#notes + 1] = cur.dungeonWhy == "in" and "You are in the dungeon: its quests come first while you are."
      or "A dungeon quest right beside your way. The story goes on after it."
  end
  if cur.focusFirst then
    notes[#notes + 1] = st and st.a == "accept" and st.q == cur.focusFirst and (cur.focus.title .. " goes on with " .. cur.focusFirst .. ", which is taken here.")
      or (cur.focus.title .. " opens after " .. cur.focusFirst .. ", so this comes first.")
  end
  if cur.focus then notes[#notes + 1] = "You follow this chain. Right-click, Stop following, to go back to the story." end
  if cur.focus and st and st.early then
    notes[#notes + 1] = (st.a == "accept" and st.min) and ("It may not be on offer before level " .. st.early .. ".")
      or ("It is meant for level " .. st.early .. " and up: expect a hard fight, or bring help.")
  end
  if cur.focus and st and st.late then notes[#notes + 1] = "It is below your level now: it gives little experience." end
  if cur.focusWaiting then
    notes[#notes + 1] = cur.focusWaiting.title .. (cur.focusAfter and (" waits until " .. cur.focusAfter .. " is done" ..
      (type(cur.focusDungeon) == "string" and (", a quest of " .. cur.focusDungeon) or "")) or " has no step open") .. ": the story goes on meanwhile."
  end
  if cur.fullFor then
    notes[#notes + 1] = "Your quest log is full or nearly so: hand in what is finished first. After that: " .. first(UI.stepText(cur.fullFor)) .. "."
  elseif ((st and st.a == "accept") or (cur.side and cur.side.a == "accept" and (cur.focus or not cur.noRoom))) and N.logRoom() <= 0 then
    notes[#notes + 1] = "Your quest log is full: hand a quest in, or drop one you won't do, to make room for " .. (st and st.a == "accept" and "this one." or "the next one.")
      .. (cur.spare and (" " .. cur.spare.title .. " (level " .. cur.spare.level .. ") has gone grey, for one.") or "")
  elseif cur.noRoom and not cur.focus then
    local names = {}
    for _, s2 in ipairs(cur.noRoom) do names[#names + 1] = s2.q end
    notes[#notes + 1] = "Your quest log is full: " .. table.concat(names, " and ") .. " can wait until " .. cur.noRoom[1].with .. " is handed in."
  end
  if cur.borrowedFrom and not cur.focus then notes[#notes + 1] = "Filling a level gap from " .. cur.route.title end
  if cur.sideFill and not cur.zone and not cur.focus then
    notes[#notes + 1] = cur.nextHold and ("The story's next quests turn yellow at level " .. cur.nextHold .. ". This side chapter fills the gap.")
      or "The story's own chapters are done here. This side chapter is what is left."
  end
  -- a long walk where the guide knows no flight path of yours: the game tells them only at a flight master
  if st and ns.Roads and ns.Travel then
    local ok, way = pcall(function() local here = ns.Travel.map.quick(); return ns.Roads.advice(ns.Travel.route(st, here), here) end)
    if ok and way then notes[#notes + 1] = way end
  end
  -- quests that start from something you loot (Drops.lua)
  if ns.Drops then
    local ok, list = pcall(function() return ns.Drops.notes(cur, ns.Travel and ns.Travel.map.quick()) end)
    if ok then for _, t in ipairs(list) do notes[#notes + 1] = t end else ns.fail("drops", list) end
  end
  local head = {}
  if st then
    local arc = st.arc
    head[1] = string.format("%s%s|r %s%s|r", BLUE, arc.title, GREY, (not cur.focus or cur.focus == arc) and not cur.beside and (done .. "/" .. total) or "")
    local zl = N.zoneLabel(arc.zone, cur.id and cur.id.faction, arc.route or cur.route)
    if zl then head[#head + 1] = GREY .. zl .. "|r" end
    T.story:SetText(show.story and (arc.story or "") or "")
    T.step:SetText(stepWithObjectives(st))
    T.stepHit:Show()
  else
    head[1] = BLUE .. cur.route.title .. "|r"
    if cur.holdLevel then
      T.story:SetText(string.format("The next story quests are still orange or red for you. They turn yellow at %slevel %d|r.", GOLD, cur.holdLevel))
      if #N.dungeons() > 0 then
        T.step:SetText("Fill the gap with the dungeon below and its quests. Rested XP makes it go faster.")
      else
        T.step:SetText("No dungeon fits right now. Turn on story extras in Options for more quests at your level, or hand in anything you're holding.")
      end
    else
      T.story:SetText("You've finished this route. Well told.")
      T.step:SetText("")
    end
    T.stepHit:Hide()
  end
  for _, n in ipairs(notes) do head[#head + 1] = GREY .. n .. "|r" end
  T.arc:SetText(table.concat(head, "\n"))

  UI.watchLines(rest)
  if st and show.next and #cur.upcoming > 0 then
    rest[#rest + 1] = ""
    rest[#rest + 1] = GOLD .. "Next|r"
    for _, s2 in ipairs(cur.upcoming) do rest[#rest + 1] = GREY .. "-|r " .. first(UI.stepText(s2)) end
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
        elseif s2.gate == "later" then mark = GREY .. "(later)|r "
        elseif s2.gate == "wait" then mark = GREY .. (s2.fromDrop and "(from a drop)" or (s2.after or s2.with) and ("(after " .. (s2.after or s2.with) .. ")") or "(not in your log)") .. "|r "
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
  title:SetText(BLUE .. "Jartin's Leveling Guide|r  story quests & gear advice")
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
    elseif st.gate == "later" then mark = GREY .. "(later)|r "
    elseif st.gate == "wait" then mark = GREY .. (st.fromDrop and "(from a drop)" or (st.after or st.with) and ("(after " .. (st.after or st.with) .. ")") or "(not in your log)") .. "|r "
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
              out[#out + 1] = BLUE .. r.title .. "|r  " .. GREY .. "(beside the story: the tracker's gold Class line shows the next step. Click it for Done; the tracker's menu follows or skips a chain.)|r"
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
  if not r then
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
  -- upgrades
  out[#out + 1] = GOLD .. "Upgrades in your bags|r"
  if #r.upgrades == 0 then out[#out + 1] = GREY .. "Nothing in your bags beats what you're wearing.|r" end
  for i, u in ipairs(r.upgrades) do
    if i > 8 then break end
    local amt = u.kind == "dps" and string.format("%+.1f DPS (%+.1f%%)", u.gain, u.pct) or string.format("%+.1f%%", u.pct)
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
  out[#out + 1] = GREY .. "Updated " .. date("%H:%M", r.updated) .. ". Re-checks itself when your gear, bags, level or talents change.|r"
  return table.concat(out, "\n")
end

function UI.refreshPanel()
  if not panel or not panel:IsShown() then return end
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
end)
-- experience: the XP line alone, nothing worked out again
ns.on("CE_XP", function()
  if tracker and tracker.IsShown and tracker:IsShown() and not ns.char.ui.trackerHidden then
    local line = UI.xpLine()
    if tracker.xpCur ~= line then tracker.xpCur = line; tracker.xp:SetText(line); UI.layoutTracker() end
  end
end)
ns.on("CE_RECS", function() UI.refreshPanel() end)
ns.on("CE_WATCH", function() UI.refreshTracker() end) -- the dungeon's watch list is ready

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
    ns.print("route progress marks cleared."); UI.refresh()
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
