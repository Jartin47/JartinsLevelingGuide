-- Windows.lua: the floating arrow, the data-code window, the Options window and the minimap button.
local _, ns = ...
local UI, N = ns.UI, ns.Nav
local C = UI.COLORS
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil

local function S() return ns.db.settings end

-- ====================================================================== floating arrow
local Arrow = {}
ns.Arrow = Arrow
local arrow
local ARROW_TEX = "Interface\\AddOns\\JartinsLevelingGuide\\Media\\Arrow"
local GLOW = 90 / 64 -- (the border's picture, ArrowGlow, reaches this much further out than the arrow's)
local DEFAULT_POS = { "TOP", UIParent, "TOP", 0, -140 }
local function setWhy(why)
  Arrow.why = why
  if ns.db and ns.db.api then ns.db.api.arrow = why or "pointing" end -- saved, so the guide's author can see it
end
-- "I want the arrow color to change based on how "forward" it is pointing, a gradient from red (180 degrees off) to green (pointing straight
-- forward). Once you are within 10 yards of an NPC target, I want it to slowly and gently pulse with a golden border" (the owner, 2026-12-29).
-- angle: from the way you face to the way to go. By way of yellow, as halfway from green to red lies a dull brown.
local AHEAD, ASIDE, BEHIND = { 0.2, 1, 0.2 }, { 1, 0.9, 0.1 }, { 1, 0.15, 0.1 }
function Arrow.colour(angle)
  local off = math.abs((angle + math.pi) % (2 * math.pi) - math.pi) / math.pi -- 0: straight ahead, 1: right behind you
  local a, b, t = AHEAD, ASIDE, off * 2
  if off > 0.5 then a, b, t = ASIDE, BEHIND, off * 2 - 1 end
  return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
end
local NEAR, OFF = 10, 12 -- yards: the border comes, and goes
local PULSE, LOW = 2.6, 0.25 -- seconds from one glow to the next, and how much of it stays between them
local function buildArrow()
  arrow = CreateFrame("Frame", "JLGArrow", UIParent)
  Arrow.frame = arrow
  arrow:SetSize(56, 62)
  arrow:SetFrameStrata("MEDIUM")
  arrow:SetClampedToScreen(true)
  UI.movable(arrow, "arrowPos")
  UI.loadPos(arrow, "arrowPos", DEFAULT_POS)
  arrow.tex = arrow:CreateTexture(nil, "ARTWORK")
  -- the addon's own arrow (Media/Arrow.tga); the minimap's arrow if the client can't load it
  local ok = arrow.tex:SetTexture(ARROW_TEX)
  if ok == false or (ok == nil and arrow.tex.GetTexture and not arrow.tex:GetTexture()) then arrow.tex:SetTexture("Interface\\Minimap\\MinimapArrow") end
  arrow.tex:SetSize(42, 42)
  arrow.tex:SetPoint("TOP", 0, 0)
  arrow.glow = arrow:CreateTexture(nil, "BORDER") -- the golden border, behind it
  arrow.glow:SetTexture(ARROW_TEX .. "Glow")
  arrow.glow:SetVertexColor(1, 0.82, 0.1)
  arrow.glow:SetSize(42 * GLOW, 42 * GLOW)
  arrow.glow:SetPoint("CENTER", arrow.tex, "CENTER")
  arrow.glow:Hide()
  arrow.cast = arrow:CreateTexture(nil, "ARTWORK") -- in the arrow's place while your Hearthstone or a spell is the way
  arrow.cast:SetSize(36, 36)
  arrow.cast:SetPoint("CENTER", arrow.tex, "CENTER")
  arrow.cast:Hide()
  arrow.dist = arrow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  arrow.dist:SetPoint("TOP", arrow.tex, "BOTTOM", 0, 2)
  arrow.time = arrow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- how long it takes to get there
  arrow.time:SetPoint("TOP", arrow.dist, "BOTTOM", 0, -1)
  arrow.goal = arrow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- what to do there
  arrow.goal:SetPoint("TOP", arrow.time, "BOTTOM", 0, -1)
  arrow.goal:SetWidth(180)
  arrow.label = arrow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall") -- how to get there
  arrow.label:SetPoint("TOP", arrow.goal, "BOTTOM", 0, -1)
  arrow.label:SetWidth(160)
  arrow:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Jartin's Leveling Guide")
    local st = arrow.step
    if arrow.soul then GameTooltip:AddLine("Back to your corpse. Once you are alive again, on with:", 1, 0.82, 0, true) end
    if st then GameTooltip:AddLine(UI.stepText(st):gsub("\n.*", ""), 1, 1, 1, true) end
    -- the whole trip, leg by leg, when it is more than a walk
    local Tr, Ro = ns.Travel, ns.Roads
    local ok, way, other = pcall(function()
      local here = Tr and Tr.map.quick()
      local w = st and Tr and Ro and not arrow.soul and Tr.route(st, here)
      if w and w.kind == "cast" then
        if ns.Hearth.declined(w, here) then return w.road, { "With " .. w.cast.name, w.eta } end
        return w, { "By road", w.road.eta }
      end
      return w
    end)
    local all = ok and way and way.kind ~= "cast" and arrow.secs or nil -- (what the arrow says: it knows the way you walk)
    local legs = ok and way and Ro.lines(way, all and way.rest and all - way.rest) or {}
    if #legs > 1 or (ok and other) then
      local function minutes(s) return math.max(1, math.floor(s / 60 + 0.5)) .. " min" end
      for _, l in ipairs(legs) do GameTooltip:AddDoubleLine(l[1], l[2] .. " min", 1, 0.82, 0, 1, 0.82, 0) end
      GameTooltip:AddDoubleLine("In all, about", minutes(all or way.eta), 1, 1, 1, 1, 1, 1)
      if other then GameTooltip:AddDoubleLine(other[1], minutes(other[2]), 0.6, 0.6, 0.6, 0.6, 0.6, 0.6) end
    end
    GameTooltip:AddLine("Drag to move. Lock or resize it in /jlg options.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  arrow:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  -- The way to go is worked out 20 times a second from a quick position (Travel.lua: T.aim); the arrow turns with your facing every frame, and
  -- into a new direction within a third of a second, so it never jumps. Text and colour change only when they differ, so an idle arrow costs next to nothing.
  local calc, aim, yd, near, shown, lastStep, wasSoul = 1, nil, nil, false, nil, nil, false
  local lit, beat, glowing = 0, 0, false -- the border: how much of it is there, where in its beat it is, and is it on the screen
  local ydWhole, ydText, fallback = nil, "", nil
  local function setText(fs, text) if fs.cur ~= text then fs.cur = text; fs:SetText(text) end end
  local function hideTex()
    if shown ~= false then arrow.tex:Hide(); shown = false end
    if glowing then arrow.glow:Hide(); lit, beat, glowing = 0, 0, false end
  end
  local icon
  local function setIcon(v) -- the spell's picture, or nil
    if v == icon then return end
    icon = v
    if type(v) == "number" or type(v) == "string" then arrow.cast:SetTexture(v); arrow.cast:Show() else arrow.cast:Hide() end
  end
  -- "Can we add an estimated time enroute line under the distance below the arrow?" (the owner, 2026-12-28): the whole way, with its flights, boats
  -- and waits. Under a minute in steps of ten seconds; what is shown holds until it is clearly another number. more: the distance above ends before
  -- the spot, at a flight master or a dock.
  local told, toldMore
  local function setTime(secs, more)
    arrow.secs = secs
    if not secs or secs < 5 then told = nil; setText(arrow.time, ""); return end
    local unit = secs < 55 and 10 or 60
    if told and toldMore == more and math.abs(secs - told) <= unit * 0.6 then return end
    local n = math.max(1, math.floor(secs / unit + 0.5))
    told, toldMore = n * unit, more
    local text = unit == 10 and n * 10 .. " s" or n < 60 and n .. " min" or math.floor(n / 60) .. " h " .. n % 60 .. " min"
    setText(arrow.time, "about " .. text .. (more and " in all" or ""))
  end
  local turn -- the direction shown
  arrow:SetScript("OnUpdate", function(_, dt)
    local st = arrow.step
    calc = calc + dt
    if calc >= 0.05 or st ~= lastStep then
      local Tr = ns.Travel
      local soul = Tr and Tr.soul and Tr.soul() or false -- (a ghost: back to your corpse, whatever the step is)
      if st ~= lastStep or soul ~= wasSoul then
        fallback, told, turn, near = soul and "" or nil, nil, nil, false
        -- ("add (or skip this step) under the arrow for steps where a player is changing their hearthstone": the owner, 2026-12-30)
        setText(arrow.goal, soul and "Back to your corpse" or UI.goal(st) .. (st and st.home and " (or skip this step)" or ""))
      end
      calc, lastStep, wasSoul, arrow.soul = 0, st, soul, soul
      if not (st or soul) then
        aim = nil; hideTex(); setIcon(nil); setText(arrow.dist, ""); setTime(nil); setText(arrow.label, "")
        setWhy("no step with a map spot"); return
      end
      -- the next leg of the quickest way there: flight path, dock, or the spot itself
      if not (Tr and Tr.aim) then return end
      local ok, h, yards, msg, spell, secs, who = pcall(Tr.aim, st)
      if not ok then
        ns.fail("arrow", h)
        h, yards, msg, spell, secs, who = nil, nil, nil, nil, nil, nil
      end
      aim, yd = h, yards
      near = h and who and yards and yards <= (near and OFF or NEAR) or false
      setIcon(spell)
      setTime(secs, secs and (not yards or secs > yards / Tr.pace() + 5) or false)
      if h then
        -- the distance is written out again only when its whole number changes
        local whole = yards and math.floor(yards) or nil
        if whole ~= ydWhole then ydWhole = whole; ydText = whole and (whole .. " yd") or "" end
        setText(arrow.dist, ydText)
        setText(arrow.label, msg or "")
        setWhy(nil)
      else
        if not msg and fallback == nil then
          -- worked out once per step, not 20 times a second
          local p = N.place(st)
          fallback = p and p.zone and ("to " .. p.zone) or ""
        end
        setText(arrow.dist, "")
        setText(arrow.label, msg or fallback or "")
        setWhy(not ok and "error" or msg or "no direction")
      end
    end
    if not aim then hideTex(); return end
    local Tr = ns.Travel
    local facing = Tr and Tr.map.facing() or (GetPlayerFacing and GetPlayerFacing())
    if not facing then hideTex(); return end
    if shown ~= true then arrow.tex:Show(); shown = true; arrow.angle, turn = nil, nil end
    turn = turn and turn + ((aim - turn + math.pi) % (2 * math.pi) - math.pi) * math.min(1, dt * 8) or aim
    local angle = turn - facing
    if not arrow.angle or math.abs(angle - arrow.angle) > 0.002 then
      arrow.angle = angle
      UI.rotate(arrow.tex, angle)
      arrow.tex:SetVertexColor(Arrow.colour(angle))
      if glowing then UI.rotate(arrow.glow, angle) end
    end
    -- the border comes and goes within a third of a second, and brightens and fades as it stays
    lit = math.max(0, math.min(1, lit + (near and dt or -dt) * 3))
    if lit > 0 then
      if not glowing then glowing = true; UI.rotate(arrow.glow, arrow.angle); arrow.glow:Show() end
      beat = (beat + dt / PULSE) % 1
      arrow.glow:SetAlpha(lit * (LOW + (1 - LOW) * (0.5 - 0.5 * math.cos(2 * math.pi * beat))))
    elseif glowing then arrow.glow:Hide(); beat, glowing = 0, false end
  end)
end
function Arrow.apply()
  if not arrow then buildArrow() end
  local s = S()
  arrow:SetScale(s.arrowScale or 1)
  arrow:EnableMouse(not s.arrowLocked)
  if s.arrow == false then arrow:Hide() else arrow:Show() end
end
-- /jlg arrow: show it, and say where it points or why it can't
function Arrow.status()
  if not arrow then return "the arrow isn't built yet" end
  if ns.db.settings.arrow == false then return "the arrow is turned off" end
  local st = arrow.step
  if arrow.soul then return "leading back to your corpse" .. (Arrow.why and ": " .. Arrow.why or "") end
  if not st then return "nothing to point at: the current steps have no map spot" end
  local p = N.place(st)
  local where = (p.npc and (p.npc .. ", ") or "") .. tostring(p.zone or "?") .. (p.x and string.format(" (%.1f, %.1f)", p.x, p.y) or "")
  local here = ns.Travel and ns.Travel.map.read()
  local loc = here and string.format("you: %s (%.1f, %.1f)%s", tostring(here.zone), here.x or 0, here.y or 0, here.cx and "" or ", zone not placed on its continent yet") or "you: no map position (in an instance or a city the map can't show?)"
  if Arrow.why then return "can't point at " .. where .. ": " .. Arrow.why .. ". " .. loc end
  return "pointing at " .. where .. ". " .. loc
end
function Arrow.reset()
  if not arrow then buildArrow() end
  if ns.char then ns.char.ui.arrowPos = nil end
  arrow:ClearAllPoints(); arrow:SetPoint(unpack(DEFAULT_POS))
end
function Arrow.refresh()
  if not arrow then return end
  local cur = N.latest()
  local st = cur and cur.step
  arrow.step = st
  if st and not st.qk and not N.place(st).x then
    -- No spot for this step (a note, something to do anywhere): on to the next one that has a spot and can be done now. A quest's own work never
    -- gives the arrow to another quest: its line says what to do, and nothing points elsewhere ("Apple of my Eye doesnt unlock until after
    -- finishing Saving Sunnyglade", the owner, 2026-12-29: the arrow led there while the tracker asked for something else).
    for _, s2 in ipairs(cur.upcoming or {}) do if N.possible(s2) and N.place(s2).x then arrow.step = s2; break end end
  end
end

-- ====================================================================== data codes (export and import)
-- /jlg export shows this copy's record as a code to copy; /jlg import reads a code someone gave you.
local DC = {}
ns.DataCode = DC
local dc
local function buildDataCode()
  dc = CreateFrame("Frame", "JLGDataCode", UIParent, BD)
  dc:SetSize(470, 220)
  UI.backdrop(dc)
  UI.movable(dc, "dataCodePos")
  UI.loadPos(dc, "dataCodePos", { "CENTER", UIParent, "CENTER", 0, 140 })
  dc:SetFrameStrata("DIALOG")
  dc:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "JLGDataCode") end
  local close = CreateFrame("Button", nil, dc, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  dc.title = UI.text(dc, "big")
  dc.title:SetPoint("TOPLEFT", 14, -12)
  dc.note = UI.text(dc)
  dc.note:SetPoint("TOPLEFT", 14, -38); dc.note:SetWidth(440)
  if dc.note.SetJustifyH then dc.note:SetJustifyH("LEFT") end
  local box = CreateFrame("EditBox", "JLGDataCodeBox", dc, "InputBoxTemplate")
  box:SetSize(430, 24)
  box:SetPoint("BOTTOMLEFT", 22, 44)
  box:SetAutoFocus(false)
  dc.box = box
  dc.status = UI.text(dc)
  dc.status:SetPoint("BOTTOMLEFT", 14, 14); dc.status:SetWidth(440)
  if dc.status.SetJustifyH then dc.status:SetJustifyH("LEFT") end
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); dc:Hide() end)
  box:SetScript("OnEditFocusGained", function(self) if dc.mode == "export" then self:HighlightText() end end)
  -- export: the box only ever holds the code (typing over it puts it back, still selected)
  box:SetScript("OnTextChanged", function(self, user)
    if user and dc.mode == "export" and dc.code then self:SetText(dc.code); self:HighlightText() end
  end)
  -- a long record comes as several codes: this steps through them
  dc.next = UI.button(dc, "Next part", 90, function() DC.part((dc.at or 1) % #(dc.codes or { 1 }) + 1) end)
  dc.next:SetPoint("BOTTOMRIGHT", -14, 12)
  dc.next:Hide()
  -- import: a paste arrives one character at a time. The box itself takes none of it (a long text would freeze
  -- it); the characters are gathered here and read on the next frame, when the paste has all arrived.
  local got, n, pasting = {}, 0, false
  local function pasted()
    dc:SetScript("OnUpdate", nil)
    pasting = false
    local text = table.concat(got, "", 1, n)
    got, n = {}, 0
    DC.read(text)
  end
  box:SetScript("OnChar", function(self, ch)
    if dc.mode ~= "import" then return end
    if not pasting then
      pasting, got, n = true, {}, 0
      dc:SetScript("OnUpdate", pasted)
    end
    n = n + 1
    got[n] = ch
  end)
  dc:Hide()
end
-- import: read a code into this copy (the window's paste box ends up here)
function DC.read(text)
  if not ns.Share then return end
  local function say(msg) if dc and dc.status then dc.status:SetText(msg) end end
  local ok, why = ns.Share.importCode(text, function(res, err)
    if not res then say(C.GREY .. "Not read: " .. tostring(err) .. ".|r"); return end
    say(string.format("Read %d records from another copy of the guide: %s%d were new to you|r%s%s.", res.lines, C.GOLD, res.merged,
      res.rejected > 0 and string.format(" (%d could not be used)", res.rejected) or "",
      (res.damaged or 0) > 0 and string.format("; %d more code%s damaged", res.damaged, res.damaged == 1 and " was" or "s were") or ""))
    ns.print(string.format("data code read: %d records, %d new.", res.lines, res.merged))
  end)
  if ok then say("Reading the code...") else say(C.GREY .. "Not read: " .. tostring(why) .. ".|r") end
  return ok, why
end
-- export: put one of the codes in the box, selected
function DC.part(i)
  if not dc or not dc.codes or not dc.codes[i] then return end
  dc.at, dc.code = i, dc.codes[i]
  local box, n, info = dc.box, #dc.codes, dc.info or {}
  box:SetText(dc.code)
  box:SetFocus()
  box:HighlightText()
  if box.SetCursorPosition then box:SetCursorPosition(0) end
  if n > 1 then
    dc.status:SetText(string.format("%sPart %d of %d|r (%d quests, %d records in all). Selected: press Ctrl+C, paste it, then Next part.",
      C.GOLD, i, n, info.quests or 0, info.lines or 0))
    dc.next:Show()
  else
    dc.status:SetText(string.format("%d quests, %d records, %d characters. Selected: press Ctrl+C.", info.quests or 0, info.lines or 0, #dc.code))
    dc.next:Hide()
  end
end
function DC.show(mode)
  if not ns.Share then return end
  if not dc then buildDataCode() end
  dc.mode, dc.code, dc.codes, dc.at = mode, nil, nil, nil
  dc.next:Hide()
  local box = dc.box
  if box.SetMaxBytes then box:SetMaxBytes(mode == "import" and 1 or 0) end
  if box.SetMaxLetters then box:SetMaxLetters(0) end
  box:SetText("")
  dc.status:SetText("")
  dc:Show()
  if mode == "import" then
    dc.title:SetText(C.BLUE .. "Read a data code|r")
    dc.note:SetText("Click the box and press Ctrl+V to paste a code another player made with /jlg export. Their quest givers, "
      .. "turn-ins, objective spots, flight paths and dungeon drops are added to what your copy knows.")
    box:SetFocus()
    return
  end
  dc.title:SetText(C.BLUE .. "Your data as a code|r")
  dc.note:SetText("Everything your copy of the guide has recorded: quest givers, turn-ins, levels, objective spots, flight paths, "
    .. "docks and dungeon drops, yours and what other copies passed on. No character names, chat or gear.\n"
    .. "Press Ctrl+C to copy it, then paste it to the guide's author" .. (ns.CONTRIBUTE_AT and (" at " .. C.GOLD .. ns.CONTRIBUTE_AT .. "|r") or "")
    .. ", or to a friend (they read it with /jlg import). Or let the guide's uploader send it: a download of its own for Windows, Mac and Linux, " .. ns.UPLOADER_AT .. ".")
  dc.status:SetText("Making the code...")
  ns.Share.exportCode(function(codes, info)
    if not dc or dc.mode ~= "export" then return end
    dc.codes, dc.info = codes, info
    DC.part(1)
  end)
end

-- ====================================================================== Options window
local Opt = {}
ns.Options = Opt
local opt
local function buildOptions(parent)
  local f = parent or CreateFrame("Frame", "JLGOptions", UIParent, BD)
  if not parent then
    f:SetSize(460, 600)
    UI.backdrop(f)
    UI.movable(f, "optionsPos")
    UI.loadPos(f, "optionsPos", { "CENTER", UIParent, "CENTER", 0, 0 })
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    if UISpecialFrames then table.insert(UISpecialFrames, "JLGOptions") end
  end
  local title = UI.text(f, "big")
  title:SetPoint("TOPLEFT", 16, -12)
  title:SetText(C.BLUE .. "Jartin's Leveling Guide|r  options")
  -- the settings scroll: there are more of them than a small screen is high
  local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 0, -34); sf:SetPoint("BOTTOMRIGHT", -28, 10)
  local body = CreateFrame("Frame", nil, sf)
  body:SetSize(424, 10)
  sf:SetScrollChild(body)
  local y = -2
  local refreshers = {}
  local function header(label)
    local h = UI.text(body, "big"); h:SetPoint("TOPLEFT", 16, y - 4); h:SetText(C.GOLD .. label .. "|r")
    y = y - 22
  end
  -- needs: does this option work now? Where not, its line is grey and says so; what you chose stays as it is
  local gearOn = function() return ns.Engine.shown() end
  local function check(label, get, put, tip, needs)
    local cb = CreateFrame("CheckButton", nil, body, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 14, y)
    local fs = UI.text(body); fs:SetPoint("LEFT", cb, "RIGHT", 2, 0); fs:SetWidth(380); fs:SetText(label)
    cb:SetScript("OnClick", function(self) put(self:GetChecked() and true or false); Opt.apply() end)
    if tip then
      cb:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(label); GameTooltip:AddLine(tip, 1, 1, 1, true); GameTooltip:Show()
      end)
      cb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    refreshers[#refreshers + 1] = function()
      cb:SetChecked(get() and true or false)
      if needs then fs:SetText(needs() and label or C.GREY .. label .. " (only with the gear suggestions on)|r") end
    end
    y = y - 24
  end
  local function cycle(labelFn, btnText, onClick)
    local fs = UI.text(body); fs:SetPoint("TOPLEFT", 18, y - 5); fs:SetWidth(280)
    local b = UI.button(body, btnText, 110, function() onClick(); Opt.apply() end)
    b:SetPoint("TOPLEFT", 310, y)
    refreshers[#refreshers + 1] = function() fs:SetText(labelFn()) end
    y = y - 26
  end
  -- words of their own over the window's whole width, as tall as the client says they are; empty: how much to keep free where it doesn't say
  local function words(text, empty)
    local fs = UI.text(body); fs:SetPoint("TOPLEFT", 18, y - 4); fs:SetWidth(390)
    fs:SetText(text)
    local tall = fs.GetStringHeight and fs:GetStringHeight() or 0
    y = y - ((tall > 12 and tall or empty) + 10)
    return fs
  end
  -- a line with two buttons: less and more
  local function pair(labelFn, lessText, less, moreText, more)
    local fs = UI.text(body); fs:SetPoint("TOPLEFT", 18, y - 5); fs:SetWidth(226)
    local a = UI.button(body, lessText, 82, function() less(); Opt.apply() end)
    a:SetPoint("TOPLEFT", 250, y)
    local b = UI.button(body, moreText, 82, function() more(); Opt.apply() end)
    b:SetPoint("TOPLEFT", 338, y)
    refreshers[#refreshers + 1] = function() fs:SetText(labelFn()) end
    y = y - 26
  end

  header("Guide")
  check("Show the tracker", function() return not ns.char.ui.trackerHidden end, function(v) ns.char.ui.trackerHidden = not v end,
    "The guide's window: what to do now, what comes next, the chapter you are in. Drag it anywhere, drag one of its bottom corners to resize it, right-click it for its menu.")
  pair(function()
    local n = UI.textSize()
    return "Tracker text size: " .. C.GOLD .. n .. "|r" .. (n == UI.TEXT_STD and (C.GREY .. "  (standard)|r") or "")
  end, "Smaller", function() UI.stepTextSize(-1) end, "Larger", function() UI.stepTextSize(1) end)
  cycle(function()
    local w, h = UI.trackerSize()
    return "Tracker window: " .. C.GOLD .. w .. " x " .. h .. "|r" .. C.GREY .. "  (drag a bottom corner)|r"
  end, "Standard size", function() UI.setTrackerSize(nil, nil, "options") end)
  check("Show the floating arrow", function() return S().arrow ~= false end, function(v) S().arrow = v end, "A small arrow pointing to your next objective. Drag it anywhere.")
  check("Lock the arrow in place", function() return S().arrowLocked end, function(v) S().arrowLocked = v end)
  check("Use the Hearthstone, Astral Recall and teleports where they are quicker", function() return S().hearth ~= false end,
    function(v) S().hearth = v; if ns.Travel then ns.Travel.forgetRoute() end end,
    "Where your Hearthstone saves four minutes over the road, or a spell of yours one, the arrow shows it first (with Astral Recall one minute is enough for the stone too). Walk on without it and the arrow shows the road again. In a town where a home would save you at least four minutes, the arrow leads to the innkeeper. It casts nothing itself.")
  check("Take a dangerous road where that saves time", function() return S().dangerousRoads ~= false end,
    function(v) S().dangerousRoads = v; if ns.Travel then ns.Travel.version = (ns.Travel.version or 0) + 1 end; ns.fire("CE_NAV") end,
    "Where the quickest way leads through a zone above your level, the guide estimates how often you would die on it. It takes that way only if it still saves three minutes with those deaths counted, and with two of them to be expected at most. Only where no such way saves enough may there be more, and then no more than on the safe way. The tracker tells you first. For one trip, the tracker's right-click menu has the safe way.")
  check("Lead round what is in the way", function() return S().waypoints ~= false end,
    function(v) S().waypoints = v; ns.fire("CE_NAV") end,
    "On foot the arrow goes by the corners of the way: through gates and passes, over bridges, round mountains, lakes and cliffs. The yards under it are the yards to walk. Off, it always points straight at the next stop.")
  check("Lead to new flight paths that save time", function() return S().flightPaths ~= false end,
    function(v) S().flightPaths = v; ns.fire("CE_NAV") end,
    "The arrow stops at a flight master whose path you don't have yet when he is right by your way, or when his path makes your next trips shorter by more than the way round by him takes.")
  check("Buy what the next quests want while you are in a capital city", function() return S().shopping ~= false end,
    function(v) S().shopping = v; ns.fire("CE_NAV") end,
    "While you are in a capital city, the arrow goes to the auction house or a vendor there for what one of the next five quests of your guide wants: metal bars, cloth, crafted things. It never leads you to a city for that. Skip the step to go on without it.")
  check("Ask when new skills at your trainer are worth the way", function() return S().training ~= false end,
    function(v) S().training = v; ns.fire("CE_NAV") end,
    "Near a flight master the guide asks whether you want to go to your trainer first, when the skills you could learn there save more time over the next two levels than the way costs. A trainer right by your way gets a line in the tracker.")
  check("Ask when I can learn to ride", function() return S().riding ~= false end,
    function(v) S().riding = v; ns.fire("CE_NAV") end,
    "From level 40, once you have 92 gold and are honored with your race's faction, the guide asks whether you want to train riding, and tells you how much travel it saves you until level 60. Paladins and Warlocks are asked at 40: a quest of their class teaches it for nothing.")
  cycle(function() return "Arrow size: " .. C.GOLD .. string.format("%d%%", (S().arrowScale or 1) * 100) .. "|r" end, "Change size", function()
    local steps = { 0.7, 0.85, 1, 1.2, 1.5 }
    local cur, nextV = S().arrowScale or 1, 0.7
    for i, v in ipairs(steps) do if math.abs(v - cur) < 0.01 then nextV = steps[i % #steps + 1] end end
    S().arrowScale = nextV
  end)
  check("Keep quests green or yellow (skip grey, hold orange and red; dungeon quests excepted)", function() return S().levelFilter ~= false end, function(v) S().levelFilter = v end, "What the guide leads you to. Auto accept has a rule of its own: even with this off it leaves orange and red quests to you, except dungeon quests, unless you also turn off \"Only automate quests in the story guide\".")
  check("Include story extras (lore quests that give little XP)", function() return S().storyExtras ~= false end, function(v) S().storyExtras = v end)
  check("Dungeon quests: the tracker's gold Dungeon line, and the question when one is ready", function() return S().dungeonLine ~= false end, function(v) S().dungeonLine = v; ns.fire("CE_NAV") end)
  check("A dungeon quest right beside your way takes the main line for a moment", function() return S().dungeonBeside ~= false end, function(v) S().dungeonBeside = v; ns.fire("CE_NAV") end)
  cycle(function()
    local how = ns.char.ui.changes
    return "When the guide would leave a storyline: " .. C.GOLD .. (how == "yes" and "go" or how == "no" and "stay" or "ask") .. "|r"
  end, "Change", function()
    local how = ns.char.ui.changes
    ns.char.ui.changes = (not how and "yes") or (how == "yes" and "no") or nil
  end)
  cycle(function()
    local cur = N.current()
    return "Story route: " .. C.GOLD .. (ns.char.ui.route or ("Auto: " .. (cur and cur.route.title or "none"))) .. "|r"
  end, "Change route", function()
    local id = ns.identity()
    local list = { "Auto" }
    for _, r in ipairs(ns.Routes) do
      if N.routeFits(r, id) then list[#list + 1] = r.id end
    end
    local curName = ns.char.ui.route or "Auto"
    local idx = 1
    for i, n in ipairs(list) do if n == curName then idx = i end end
    local nextName = list[idx % #list + 1]
    ns.char.ui.route = nextName ~= "Auto" and nextName or nil
  end)

  header("Quests")
  check("Auto accept quests", function() return S().autoAccept end, function(v) S().autoAccept = v end, "Accepts quests as soon as a quest giver offers them. Hold Shift while talking to skip it.")
  check("Auto turn in quests", function() return S().autoTurnIn end, function(v) S().autoTurnIn = v end, "Hands in finished quests when you talk to the NPC. Hold Shift to skip it. With several rewards it waits for you, unless the guide picks the best one (below).")
  check("Only automate quests in the story guide", function() return S().autoGuideOnly ~= false end, function(v) S().autoGuideOnly = v end, "When on, auto accept and auto turn in only act on quests the guide includes.")
  check("Auto pick the best quest reward", function() return S().autoReward end, function(v) S().autoReward = v end, "Picks the reward that's the biggest upgrade for your spec (the simulator for Enhancement Shaman, stat weights for others), or the one that sells for most if nothing is an upgrade, and takes it. While the gear suggestions are off (Gear advice, below) it never picks: you choose every reward.", gearOn)
  check("Point out the best reward", function() return S().highlightReward ~= false end, function(v) S().highlightReward = v end, "Marks the best reward and names it in chat, without choosing for you.", gearOn)
  check("Turn on combat logging when I log in", function() return S().combatLog == true end, function(v) ns.Automation.combatLog(v) end,
    "The game then writes every fight to a file in its Logs folder, as /combatlog does. The guide sends that file nowhere. It grows by some megabytes an hour and is never deleted by itself.")

  header("Finding things")
  check("Mark the step's NPC and enemies when they come near", function() return S().marks ~= false end, function(v) S().marks = v end,
    "Draws a star over the NPC to talk to, and a cross, square, moon and so on over the enemies the step asks for. Only you see them. They sit on the game's name plates, so turn those on (the V key for enemies). A unit that carries a raid mark keeps that instead.")
  check("Active Targets: buttons for who the step wants", function() return S().targetPanel ~= false end, function(v) S().targetPanel = v; UI.refresh() end,
    "A small window with a button for everybody the steps in hand want. A click targets the one nearest to you and, with the marks above on, puts a raid mark on them that your group sees too (never the skull). The game doesn't let such buttons change in a fight: they catch up when it ends.")
  check("Active Items: buttons for what a quest wants used", function() return S().itemPanel ~= false end, function(v) S().itemPanel = v; UI.refresh() end,
    "A small window with a button for each item of yours that a quest in hand wants used. A click uses it, as from your bags.")
  cycle(function()
    local key = ns.Assist and ns.Assist.key()
    return "Targeting key: " .. C.GOLD .. (key or "not set") .. "|r"
  end, "How to set it", function() if ns.Assist then ns.Assist.keyHelp() end end)
  check("Focus the guide's quest in the game's quest tracker", function() return S().questFocus ~= false end, function(v) S().questFocus = v end,
    "When the quest of the guide's step is in the game's quest tracker, it becomes the focused one there. The guide's own window always lists the quest's objectives.")
  check("Also add the guide's quest to the game's quest tracker", function() return S().questWatch == true end, function(v) S().questWatch = v end,
    "The game tracks most quests by itself when you accept them. With this on, the guide adds its quest when it isn't tracked and takes it off again when it moves on. On this client a quest added by an addon can make the game's tracker stop updating in a fight until you /reload, so it is off unless you turn it on.")

  header("Sharing")
  check("Share quest data with other players running the guide", function() return S().share == true end,
    function(v) if ns.Share then ns.Share.set(v) else S().share, S().shareAsked = v, true end end,
    "Swaps the quest data the guide collects (quest givers, turn-ins, levels, objective spots, flight masters) with group and guild members who also run the guide. No character names, chat, gear or location history are shared.")
  check("Also swap with guide users I target or mouse over", function() return S().share == true and S().shareNearby ~= false end,
    function(v) if ns.Share then ns.Share.setNearby(v) else S().shareNearby = v end end,
    "Players following the same guide stand at the same quest givers. With sharing on, the guide sends one tiny hidden message to a player of your faction you target or mouse over; a copy of the guide answers and the two swap data. Anyone without the guide sees and hears nothing.")
  check("Keep my data ready for the uploader", function() return S().uploadCode ~= false end,
    function(v) S().uploadCode = v; if not v and ns.db then ns.db.uploadCode = nil end end,
    "When the game saves (logout or /reload) the guide writes the code that Export shows into its saved file. The guide's uploader, a download of its own for Windows, Mac and Linux (" .. ns.UPLOADER_AT .. "), sends that code to the guide's author. Nothing leaves your PC unless you run it.")
  cycle(function() return "Your data as a code, for the guide's author or a friend" end, "Export", function() DC.show("export") end)
  cycle(function() return "Read a code another player gave you" end, "Import", function() DC.show("import") end)

  header("Talents")
  cycle(function()
    local p = ns.Talents and ns.Talents.plan()
    local n = p and #p.order or 0
    if n == 0 then return "Talent plan: " .. C.GREY .. "none yet|r" end
    return "Talent plan: " .. C.GOLD .. (ns.Talents.spec() or "?") .. "|r, " .. n .. " points" .. (p.useForGear and "" or C.GREY .. " (not used for gear)|r")
  end, "Plan talents", function() if ns.Talents then ns.Talents.toggle(true) end end)

  header("Gear advice")
  f.gearNote = words("These suggestions aren't accurate yet. The values behind them are still being measured, and some are far off.", 28) -- (goes when they are)
  check("Show gear suggestions", gearOn, function(v) ns.Engine.show(v) end,
    "Upgrades on item tooltips, in your bags and in dungeons, what stats are worth to you, and the best quest reward. Off for now, for every spec: the values behind them are still being measured, and some are far off.")
  check("Show upgrade lines on item tooltips", function() return S().tooltips ~= false end, function(v) S().tooltips = v end, nil, gearOn)
  check("Tell me in chat when a bag item is an upgrade", function() return S().toasts ~= false end, function(v) S().toasts = v end, nil, gearOn)
  -- (the talent advice and the question about your trainer go by it as well, so it works either way)
  cycle(function() return (gearOn() and "Spec for gear advice: " or "Spec for talents and trainer: ") .. C.GOLD .. (ns.char.ui.spec or ("Auto: " .. (ns.state.specName or "?"))) .. "|r" end, "Change spec", function()
    local id = ns.identity()
    local c = ns.Specs.CLASSES[id.class]; if not c then return end
    local list = {}
    for name in pairs(c.specs) do list[#list + 1] = name end
    table.sort(list)
    table.insert(list, 1, "Auto")
    local curName = ns.char.ui.spec or "Auto"
    local idx = 1
    for i, n in ipairs(list) do if n == curName then idx = i end end
    local nextName = list[idx % #list + 1]
    ns.char.ui.spec = nextName ~= "Auto" and nextName or nil
    ns.Engine.request("spec", 0.1)
  end)

  header("Interface")
  check("Show the minimap button", function() return S().minimap ~= false end, function(v) S().minimap = v end)

  header("About")
  f.about = words("Jartin's Leveling Guide " .. tostring(ns.VERSION) .. " is free software under the " .. ns.LICENSE
    .. ": use it, share it and change it. LICENSE.txt and NOTICE.txt in the addon's folder have the terms and name every source.\n"
    .. C.GOLD .. ns.CREDIT .. "|r", 44)

  body:SetHeight(12 - y)
  f.refresh = function() for _, r in ipairs(refreshers) do r() end end
  f:SetScript("OnShow", f.refresh)
  return f
end

function Opt.apply()
  Arrow.apply()
  if ns.Assist then ns.Assist.sig, ns.Assist.tracking = nil, nil end -- a changed setting takes effect now
  if ns.Minimap then ns.Minimap.apply() end
  ns.UI.refresh()
  Arrow.refresh()
  if opt and opt:IsShown() and opt.refresh then opt.refresh() end
end
function Opt.toggle()
  if not opt then opt = buildOptions(); opt:Hide() end
  if opt:IsShown() then opt:Hide() else opt:Show() end
end

-- also list the options in the game's own AddOns settings, where the client supports it
local function registerBlizzardPanel()
  local holder = CreateFrame("Frame")
  holder.name = "Jartin's Leveling Guide"
  local built
  holder:SetScript("OnShow", function(self)
    if not built then built = buildOptions(self) end
    built.refresh()
  end)
  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local cat = Settings.RegisterCanvasLayoutCategory(holder, holder.name)
    Settings.RegisterAddOnCategory(cat)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(holder)
  end
end

-- ====================================================================== minimap button
local MM = {}
ns.Minimap = MM
local mm
local function placeMM()
  local angle = math.rad(S().minimapAngle or 210)
  local r = (Minimap and Minimap.GetWidth and Minimap:GetWidth() or 140) / 2 + 6
  mm:ClearAllPoints()
  mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end
local function buildMM()
  if not Minimap then return end
  mm = CreateFrame("Button", "JLGMinimapButton", Minimap)
  mm:SetSize(31, 31)
  mm:SetFrameStrata("MEDIUM")
  mm:SetFrameLevel(8)
  mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  mm:RegisterForDrag("LeftButton")
  local icon = mm:CreateTexture(nil, "BACKGROUND")
  -- the guide's own picture (Media/Icon.tga, made round by tools/make_icon.py); the game's book if the client can't load it
  local ok = icon:SetTexture("Interface\\AddOns\\JartinsLevelingGuide\\Media\\Icon")
  if ok == false or (ok == nil and icon.GetTexture and not icon:GetTexture()) then icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09") end
  icon:SetSize(21, 21)
  mm.icon = icon
  icon:SetPoint("CENTER", 0, 1)
  local border = mm:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  mm:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then Opt.toggle()
    elseif IsShiftKeyDown and IsShiftKeyDown() then ns.UI.togglePanel()
    else ns.UI.toggleTracker() end
  end)
  mm:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      cx, cy = cx / scale, cy / scale
      S().minimapAngle = math.deg(math.atan2(cy - my, cx - mx))
      placeMM()
    end)
  end)
  mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  mm:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Jartin's Leveling Guide")
    GameTooltip:AddLine("Left-click: the tracker", 1, 1, 1)
    GameTooltip:AddLine("Shift-click: guide panel", 1, 1, 1)
    GameTooltip:AddLine("Right-click: options", 1, 1, 1)
    GameTooltip:AddLine("Drag to move around the minimap.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  mm:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  placeMM()
end
function MM.apply()
  if not mm then buildMM() end
  if not mm then return end
  if S().minimap == false then mm:Hide() else mm:Show(); placeMM() end
end

-- ====================================================================== wiring
ns.on("CE_LOADED", function()
  Arrow.apply()
  MM.apply()
  pcall(registerBlizzardPanel)
  ns.after(2.5, Arrow.refresh)
end)
-- the arrow is refreshed with the tracker (UI.refresh), once per burst of changes
