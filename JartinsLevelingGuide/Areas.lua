-- Areas.lua: no arrow inside an area of which the guide knows only the middle.
-- "For quests that still point to the center of an area, hide the arrow like it is when in flight and just have the text instructions under where the
-- arrow lives remain visible" (the owner, 2027-01-01). For some quests no source knows more than the blue area the game draws on the map, and its middle
-- is nobody's place. From afar the arrow leads there as to any other place, in a cave by its mouth. Once you are in the area the arrow goes away with its
-- distance and its time, and the words stay. It is back when you leave the area, and by itself when the next thing to do has a place of its own.
-- So it is at the camps whose middle it is: "Should the arrow also disappear at those 45 camps once you're there?" "Yes" (the owner, the same day).
-- AreaSpots.lua has the quests. What the collector or other players' data knows of such a quest goes before it: then the arrow has a real place.
local ADDON, ns = ...
local A = {}
ns.Areas = A

local WIDE = 100    -- yards from the middle: the area, where the client doesn't say whether you are in it. No source knows how large they are
local CAMP = 40     -- in a camp of what the quest wants (ns.AreaCamps) you see them by then; a larger one has its own number there
local NEAR = 30     -- and where it says you aren't: this near to the middle there is nothing left to lead to
local BACK = 30     -- the arrow is back when you are so many yards from where you were last in the area: it doesn't flicker at the edge
local SAME = 55     -- a step's place is one of these middles: the guide's numbers are rounded, in the Barrens that makes 51 yards
local LOOK = 0.5    -- seconds from one look to the next
local WALK = 900    -- whoever you walk out of there takes you far from it: so many seconds at most the arrow stays away, and never when you ride

-- a quest's areas: one list of middles for each of its parts, wide = how many yards from them it reaches; out = somebody is walked out of there;
-- camp = it is known where they stand. False: it has none
local read = {}
local function areasOf(id)
  local l = read[id]
  if l ~= nil then return l end
  l = false
  local camp = ns.AreaCamps and ns.AreaCamps[id]
  local row = ns.AreaSpots and ns.AreaSpots[id] or camp
  if row then
    l = { out = row:sub(1, 1) == "e", camp = row == camp }
    local wide = l.camp and (tonumber(row:match("^(%d+)/")) or CAMP) or WIDE
    for z, list in row:gmatch("(%d+):([^;]+)") do
      for part in list:gmatch("[^|]+") do
        local g = { wide = wide }
        for x, y in part:gmatch("([%d.]+),([%d.]+)") do g[#g + 1] = { zone = ns.AreaZones[tonumber(z)], x = tonumber(x), y = tonumber(y) } end
        l[#l + 1] = g
      end
    end
  end
  read[id] = l
  return l
end
local function areas(st)
  for _, id in ipairs(type(st.id) == "table" and st.id or { st.id or st.qk }) do
    local l = type(id) == "number" and areasOf(id)
    if l then return l, id end
  end
end

local function yards(a, b)
  local T, R = ns.Travel, ns.Roads
  local p, q = T.place({ zone = a.zone, x = a.x, y = a.y }), T.place({ zone = b.zone, x = b.x, y = b.y })
  return T.yards(p, q) or R and R.yards(p, q) or math.huge
end
-- What the client says of the blue area on your map: are you in it (nil: no answer that counts), and does it draw one at all?
local function ask(f, id)
  if type(f) ~= "function" then return nil end
  local ok, v = pcall(f, id)
  if ok then return ns.plain(v) end
end
local function drawn(id)
  local n, inn = ask(GetQuestPOIBlobCount, id), ask(C_Minimap and C_Minimap.IsInsideQuestBlob, id)
  local map = type(n) == "number" and n > 0
  if inn == true then return true, true end
  if map and inn == false then return false, true end
  return nil, map
end

-- The area a place is the middle of: one of the lists above, or nil (a real place, or another part's)
local function partOf(l, p)
  local part, off = nil, SAME
  for _, g in ipairs(l or {}) do
    for _, s in ipairs(g) do local yd = yards(p, s); if yd <= off then part, off = g, yd end end
  end
  return part
end
local function nearest(here, g)
  local yd = math.huge
  for _, s in ipairs(g) do yd = math.min(yd, yards(here, s)) end
  return yd
end

-- How many parts of the quest are done: the next one may lie elsewhere
local function stage(st)
  local n = 0
  for _, o in ipairs(ns.Assist and ns.Assist.objectives(st) or {}) do if o.done then n = n + 1 end end
  return n
end

-- The look itself. was: the last one at this step. Returns the words for where the arrow was, and the middles of the area; nil: the arrow leads.
local function look(st, here, was, now)
  local l, id = areas(st)
  local p = (l or not st.x) and ns.Nav.place(st)
  if not (p and p.x) or not (p.real or l or p.marked) then return nil end
  -- What you find here yourself is a place for the next time. Now the arrow would only lead back to where you have been, in the midst of the area: it
  -- stays away until you leave, or until the part is done
  local part
  if p.real then part = was.at and was.g and was.stage == stage(st) and nearest(p, was.g) <= WIDE and was.g or nil
  else part = p.marked and { p } or partOf(l, p) end -- (marked: no source at all, the game's own mark on your map, the middle of what it draws there)
  if not part then was.at = nil; return nil end -- (another part, with a place of its own)
  local name = p.real and was.part or p.marked and "mark" or part[1].zone .. part[1].x .. "," .. part[1].y
  local mark = name == "mark"
  if was.part ~= name then was.part, was.at = name, nil end -- (a part is done, the next one has an area of its own: where you were counts no more)
  -- what lies in a cave lies there and not in the field above it: first in by its mouth, or out
  local C = ns.Caves
  local cave = C and (C.at(here) or C.below(here)) or nil
  if p.under then
    if not cave or cave ~= C.of(p) and cave.name ~= p.under then return nil end
  elseif cave then return nil end
  local inn, map = drawn(id or type(st.id) == "number" and st.id or st.qk)
  local yd = nearest(here, part)
  if l and l.camp and not mark then inn = nil end -- (what the client draws can be much larger than the camp: you are there when you see them)
  -- (the client speaks of the whole quest: nearer to another part's middle its yes means that one)
  if inn and not mark then for _, g in ipairs(l) do if nearest(here, g) < yd then inn = nil; break end end end
  local inside = inn == true or not mark and yd <= (inn == false and NEAR or part.wide or WIDE)
  local out = l and l.out
  if inside then
    if not p.real then was.stage = stage(st) end
    was.at, was.since, was.g = { zone = here.zone, x = here.x, y = here.y }, now, part
  else
    local along = was.at and out and now - was.since < WALK and not (IsMounted and ns.plain(IsMounted())) -- (on foot, with whoever it is)
    if not (along or was.at and yards(here, was.at) <= BACK) then was.at = nil; return nil end
  end
  if out then return "Stay close to the one you escort", nil end
  -- (the line above it names the quest. Two such quests can share an area, and the map may show the other one's: so the words say whose)
  return map and "Somewhere in this quest's area on your map" or "Somewhere in this area", part
end

-- For the arrow, 20 times a second (T.aim): the words it leaves behind while it is hidden, or nil
local on, turned = {}, false
local kept = setmetatable({}, { __mode = "k" }) -- step -> its last look: a quest picked up on the way doesn't make it forget whom you escort
function A.hush(st, here)
  if st and st.corpse and (on.st or next(kept)) then on, kept = {}, setmetatable({}, { __mode = "k" }) end -- (after a death the arrow leads back there)
  if not st or st.corpse or st.a ~= "do" or not (here and here.zone and here.x) then return nil end
  local now = GetTime()
  if on.st ~= st then
    on = kept[st] or { st = st }
    kept[st] = on
  elseif on.t and now >= on.t and now - on.t < LOOK then return on.text end
  local had = on.text
  on.text, on.t = look(st, here, on, now), now
  if (on.text == nil) ~= (had == nil) then turned = true end
  return on.text
end
-- Has it gone or come back since this was asked last? (Nav.lua looks for something else to do in the area then, with the arrow's window shut, too.)
function A.turned(st, here)
  A.hush(st, here)
  local t = turned
  turned = false
  return t
end
function A.forget() on, turned, kept = {}, false, setmetatable({}, { __mode = "k" }) end
-- The area you are in without an arrow, for a step: the middles of it (nil: you aren't, or you walk somebody out of it)
function A.around(st, here)
  if not st or st.a ~= "do" or not (here and here.zone and here.x) then return nil end
  local o = kept[st] or {}
  local w = { at = o.at, since = o.since, part = o.part, g = o.g, stage = o.stage }
  local _, part = look(st, here, w, GetTime())
  return part
end
-- Does another step's work have a place of its own in that area?
function A.holds(part, st)
  local p = ns.Nav.place(st)
  local l = areas(st)
  if not (p and p.x) or p.marked or l and (p.real or partOf(l, p)) then return false end -- (real: where you found the first of them)
  for _, s in ipairs(part) do if yards(p, s) <= (part.wide or WIDE) then return true end end
  return false
end
