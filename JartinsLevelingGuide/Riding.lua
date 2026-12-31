-- Riding.lua: learning to ride. "I want you to make a popup when the player has at least 92 gold and is honored with their race's faction and
-- is at least level 40 asking if the player wants to train riding and telling them how much time it will save their race/class on the way to
-- level 60" (the owner, 2026-12-29). After a Yes the guide follows the race's own chapter, the riding trainer and then the quest that gives
-- the first mount, and after that goes on with what was followed before.
--   A Paladin's and a Warlock's mount comes with a quest of the class, which teaches riding as well and costs nothing: they are asked at 40,
--   whatever they carry, and led to that quest.
--   What a mount saves was measured with this guide (RidingData.lua).
--   Ri.can: can you ride? Travel.lua counts on a mount only for who can. Ri.look: is it time to ask? (Ask.lua, with every answer of the guide)
local _, ns = ...
local Ri = {}
ns.Riding = Ri
local N, T, R, H, Tr = ns.Nav, ns.Travel, ns.Roads, ns.Hearth, ns.Training
local plain = ns.plain

local LEVEL, MONEY, HONORED = 40, 92 * 10000, 6 -- (6: Honored, as the client counts: 4 Neutral, 5 Friendly)
-- each race's faction, by the game's own table (Faction.db2, build 1.60.1)
local FACTION = { Human = 72, Dwarf = 47, NightElf = 69, Gnome = 54, Orc = 76, Troll = 530, Tauren = 81, Scourge = 68, Undead = 68 }
local SKY = { Alliance = 2779, Horde = 2778 } -- the Skyborne: the High Order, the Windshapers
-- Who knows one of these can ride: Apprentice and Journeyman Riding, the old riding skills of each race, and the mounts Warlocks and Paladins call
local SPELLS = { 33388, 33391, 824, 825, 826, 828, 10861, 10906, 10907, 18995, 1285849, 5784, 23161, 13819, 1279399, 23214, 1296534 }

-- ---------- can you ride? ----------
local known, looked -- the book's answer, and whether it was asked
local lesson -- the quest that teaches it is behind you
-- true, false, or nil where the client doesn't tell what you know
function Ri.can()
  if not looked then
    local set, ids = ns.knownSpells()
    if not next(set) then return nil end
    looked, known = true, false
    for _, id in ipairs(SPELLS) do if Tr.knows(ids or {}, id) then known = true; break end end
  end
  return known or lesson or false
end
ns.on("SPELLS_CHANGED", function() looked = nil end)

-- ---------- your chapter ----------
local mine -- { arc, race, class, faction }
-- the chapter with your first mount (arc.mount): your class's own, else your race's
function Ri.arc(id)
  id = id or ns.identity()
  if not (mine and mine.race == id.race and mine.class == id.class and mine.faction == id.faction) then
    mine = { race = id.race, class = id.class, faction = id.faction }
    for _, r in ipairs(ns.Routes) do
      for _, arc in ipairs(r.arcs) do
        if arc.mount and (r.faction == "Both" or r.faction == id.faction) and N.arcFits(arc, id) and (not mine.arc or arc.class) then mine.arc = arc end
      end
    end
  end
  return mine.arc
end
-- Does this quest give a first mount? Which of them it is, nobody else chooses (Automation.lua).
local gives
function Ri.gives(quest)
  if not gives then
    gives = {}
    for _, r in ipairs(ns.Routes) do
      for _, arc in ipairs(r.arcs) do
        if arc.mount then for _, st in ipairs(arc.steps) do for _, q in ipairs(type(st.id) == "table" and st.id or { st.id }) do gives[q] = true end end end
      end
    end
  end
  return gives[tonumber(quest) or 0] or false
end
-- Who to go to: the riding trainer, who gives the race's first quest too; for a quest of your class whoever has the next thing for you.
local function whom(arc, id)
  local st
  for _, s in ipairs(arc.steps) do
    if N.applies(s, id) and s.npc then
      st = st or s
      local is = arc.class and N.stepState(s)
      if not arc.class or s.a == "accept" and is == "none" and not s.leadIn or s.a == "turnin" and (is == "active" or is == "ready") then return s end
    end
  end
  return st
end
local function skipped(arc, id)
  local no = ns.char.ui.skipped or {}
  for _, st in ipairs(arc.steps) do if N.applies(st, id) and not no[st.key] and N.stepState(st) ~= "done" then return false end end
  return true
end

-- ---------- is it time to ask? ----------
local quiet -- after a No: not before the next login
local function honored(id)
  local f, standing = N.raceMatch({ match = "sky" }, id) and SKY[id.faction] or FACTION[id.race or ""], nil
  if not f then return false end
  local ok, d = pcall(C_Reputation and C_Reputation.GetFactionDataByID or error, f)
  if ok and type(d) == "table" then standing = plain(d.reaction)
  else
    local fine, _, _, s = pcall(GetFactionInfoByID or error, f)
    standing = fine and plain(s)
  end
  return (tonumber(standing) or 0) >= HONORED
end
-- your chapter, when everything for it is there and you can't ride yet; else nil
function Ri.ready(id)
  id = id or ns.identity()
  local arc = ns.char and (tonumber(id.level) or 1) >= LEVEL and Ri.arc(id)
  if not arc then return nil end
  local teaches = arc.class and arc.steps[#arc.steps] or arc.steps[1]
  lesson = N.stepState(teaches) == "done"
  if Ri.can() ~= false or skipped(arc, id) then return nil end
  if not arc.class and ((tonumber(plain(GetMoney and GetMoney())) or 0) < MONEY or not honored(id)) then return nil end
  return arc
end
-- Minutes of travel a mount saves you from your level on to 60, nil where nobody measured it.
function Ri.saves(id)
  id = id or ns.identity()
  local race = N.raceMatch({ match = "sky" }, id) and "Skyborne" or id.race == "Undead" and "Scourge" or id.race
  local row, i = (ns.RidingData or {})[tostring(id.faction) .. "/" .. tostring(race) .. "/" .. tostring(id.class)], (tonumber(id.level) or 60) - LEVEL
  for v in (row or ""):gmatch("%d+") do
    if i == 0 then return tonumber(v) end
    i = i - 1
  end
end
local function about(m)
  if m >= 90 then return "about " .. math.floor(m / 60 + 0.5) .. " hours" end
  if m >= 50 then return "about an hour" end
  return "about " .. math.max(5, math.floor(m / 5 + 0.5) * 5) .. " minutes"
end
local function a(name) return (name:find("^[AEIOUaeiou]") and "an " or "a ") .. name end
-- The question and the small line below it. far: minutes to the trainer, by: the spell that way begins with.
function Ri.words(arc, id, far, by)
  local C, saves, st = ns.UI.COLORS, Ri.saves(id), whom(arc, id)
  local who = tostring(id.raceName or id.race) .. " " .. tostring(id.className or id.class)
  local text = (arc.class and "Your class has a quest for a mount of its own." or "You can learn to ride now.")
    .. (saves and saves >= 3 and (" For " .. a(who) .. " that saves " .. C.GOLD .. about(saves) .. "|r of travel on the way to level 60.") or "")
    .. (arc.class and " Do you want to do it now?" or " Do you want to train riding now?")
  local way = far and (", about " .. far .. (far == 1 and " minute" or " minutes") .. " from here" .. (by and (" with " .. by) or "")) or ""
  local place = st.npc .. ", " .. (N.place(st).zone or arc.zone)
  if arc.class then return text, "It starts with " .. place .. way .. ". It teaches you to ride as well, and costs nothing." end
  return text, "The riding trainer is " .. place .. way .. ". Your first mount is free: it comes with the quest after the training."
end
-- Yes: your chapter is followed. What you were following before comes back once it is over (Nav.lua, ui.ride).
function Ri.start(arc) N.focusArc(arc, nil, true) end
function Ri.answer(arc, yes)
  if yes then Ri.start(arc) else quiet = true end
end
local asked -- what the question on the window was worked out for
local function drop() asked = nil; ns.Ask.drop("riding") end
function Ri.look(cur)
  local id = ns.identity()
  local arc = not quiet and not (ns.db and ns.db.settings.riding == false) and Ri.ready(id)
  -- (not while you follow it already, nor in a group on the way into a dungeon)
  if not arc or ns.char.ui.focus == arc.key or (ns.Runs and ns.Runs.off(cur) and (tonumber(plain(GetNumGroupMembers and GetNumGroupMembers())) or 0) > 1) then return drop() end
  local here = T.map.quick()
  local key = arc.key .. "|" .. tostring(id.level) .. "|" .. tostring(here and here.zone)
  if key == asked then return end
  asked = key
  ns.Engine.queueJob("riding", function()
    local p, far, by = N.place(whom(arc, id)), nil, nil
    local spot = p and p.x and T.place({ zone = p.zone, x = p.x, y = p.y })
    local from = here and here.x and T.place({ zone = here.zone, x = here.x, y = here.y })
    if R.known(spot) and R.known(from) then
      local d = (H.detours(from, { spot }, spot, ns.Engine.yield) or {})[1]
      if d then
        far = math.max(1, math.floor((H.alone(from, spot, d.by) or d.there % R.DREAD) / 60 + 0.5))
        by = d.by and d.by.name
      end
    end
    if asked ~= key then return end
    local text, small = Ri.words(arc, id, far, by)
    ns.Ask.put({ key = "riding", rank = 1.5, text = text .. "\n\n" .. ns.UI.COLORS.GREY .. small .. "|r",
      buttons = { { YES or "Yes", function() Ri.answer(arc, true) end }, { NO or "No", function() Ri.answer(arc, false) end } },
      closed = function() Ri.answer(arc, nil) end })
  end)
end
function Ri.fresh() quiet, asked, looked, lesson = nil, nil, nil, nil end -- (a new session)
ns.on("PLAYER_LOGIN", Ri.fresh)
-- money and reputation change without the guide having to choose anew
local soon
for _, e in ipairs({ "PLAYER_MONEY", "UPDATE_FACTION" }) do
  ns.on(e, function()
    if soon then return end
    soon = true
    ns.after(1, function() soon = nil; if ns.char then Ri.look(N.latest()) end end)
  end)
end
