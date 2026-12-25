-- Drops.lua: quests that start from something you loot.
-- An accept step with a drop says what starts its quest and who carries it:
--   S("accept", "Furlbrow's Deed", nil, "Elwynn Forest", 70.2, 78.3, { id = 184, lvl = 9, drop = "Westfall Deed",
--     dropId = 1972, from = "Defias Bandit;Defias Rogue Wizard", pct = 3 })
--   (dropId: the item's id, which is what is looked for in your bags; its name is for you)
-- Such a step never asks you to farm: until the item is in your bags its quest waits (Nav.lua: gate "wait", and not
-- counted in the chapter), and the tracker only says what to look out for while you are among those enemies or near
-- their place. Once you have the item the quest takes the Side line, or the main line in a story chapter.
--   hunt = true: one named enemy that surely drops it. The step then asks for that enemy, like any other.
--   hunt = "chain", or a dungeon's name: worth fighting for until it drops, because a whole chain or that dungeon's
--     quests hang on it. The only farming the guide ever asks for (the owner's rule).
--   hunt = "object": it lies there for the taking: from is the chest, crate or keg it is in.
--   opens = true: the rest of the arc belongs to its chain and waits with it.
-- The chain you follow (the tracker's menu) asks for the enemy either way.
-- It also reads from the client which items in your bags start a quest, so the tracker can tell of those no route has.
local _, ns = ...
local Dr = {}
ns.Drops = Dr
local N = ns.Nav
local norm = N.norm

local have = {}     -- item id (its compared name, where a step has no id for it) -> true: the routes' starting items in your bags
local starters = {} -- { item, id }: whatever else in your bags starts a quest you haven't taken or done
function Dr.has(k) return have[k] == true end
function Dr.starters() return starters end

local function questOver(id)
  if not C_QuestLog then return false end
  for _, f in ipairs({ C_QuestLog.IsQuestFlaggedCompleted or false, C_QuestLog.IsOnQuest or false }) do
    if f then
      local ok, v = pcall(f, id)
      if ok and ns.plain(v) then return true end
    end
  end
  return false
end
-- quest -> the routes' step it is: the client knows an item by the quest it starts, whatever our data calls it
local function byQuest()
  local out = {}
  for _, st in pairs(N.dropItems) do if type(st.qk) == "number" then out[st.qk] = st end end
  return out
end
function Dr.scan()
  local wanted, quests = N.dropItems, byQuest()
  local now, list, seen, same = {}, {}, {}, true
  local ask = C_Container and C_Container.GetContainerItemQuestInfo
  for bag = 0, 5 do
    for slot = 1, ns.plain(ns.bagSlots(bag)) or 0 do
      local link = ns.plain(ns.bagLink(bag, slot))
      local name = type(link) == "string" and link:match("%[(.-)%]")
      if name then
        local ok, info = pcall(ask or function() end, bag, slot)
        local id = ok and type(info) == "table" and tonumber(ns.plain(info.questID))
        local st = wanted[tonumber(link:match("item:(%d+)"))] or wanted[norm(name)] or (id and quests[N.canon(id)])
        if st then now[st.dropk] = true end
        if id and id > 0 and not ns.plain(info.isActive) and not seen[id] and not questOver(id) then
          seen[id] = true
          list[#list + 1] = { item = name, id = id, known = st }
        end
      end
    end
  end
  for k in pairs(now) do if not have[k] then same = false end end
  for k in pairs(have) do if not now[k] then same = false end end
  local told = #list == #starters
  for i, s in ipairs(list) do if told and s.id ~= starters[i].id then told = false end end
  have, starters = now, list
  if not same then ns.fire("CE_NAV") elseif not told then ns.fire("CE_PROGRESS") end
end
-- looting fires a burst of bag events: one look a moment later
local pending
local function soon()
  if pending then return end
  pending = true
  ns.after(0.3, function() pending = nil; local ok, err = pcall(Dr.scan); if not ok then ns.fail("drops", err) end end)
end
ns.on("BAG_UPDATE_DELAYED", soon)
ns.on("BAG_UPDATE", soon)
ns.on("PLAYER_LOGIN", soon)
ns.on("QUEST_ACCEPTED", soon)

-- "Defias Bandit, Defias Rogue Wizard or Erlan Drudgemoor"; three names are enough
function Dr.names(st)
  local l = {}
  for who in tostring(st.from or ""):gmatch("[^;]+") do l[#l + 1] = who end
  if #l == 0 then return nil end
  if #l > 3 then return l[1] .. ", " .. l[2] .. ", " .. l[3] .. " and others" end
  local last_ = table.remove(l)
  return #l > 0 and (table.concat(l, ", ") .. " or " .. last_) or last_
end
-- what a drop's accept step says: use the item you have, or who has it
function Dr.line(st)
  if not st.drop then return nil end
  if have[st.dropk] then return "The " .. st.drop .. " in your bags starts it: use it." end
  local who = Dr.names(st)
  if st.hunt == "object" then
    return who == st.drop and ("It starts from " .. who .. ", which lies here.") or ("It starts from the " .. st.drop .. ": look for the " .. tostring(who) .. " here.")
  end
  if type(st.hunt) == "string" and who then
    return "It starts from the " .. st.drop .. ": fight " .. who .. " until it drops" .. (st.pct and (" (" .. st.pct .. "%)") or "") .. ". " ..
      (st.hunt == "chain" and "A whole chain begins with it." or ("It leads to " .. st.hunt .. "."))
  end
  return "It starts from the " .. st.drop .. (who and (st.hunt and (": kill " .. who .. " for it.")
    or (", which " .. who .. " can drop" .. (st.pct and (" (" .. st.pct .. "%)") or "") .. ".")) or ".")
end

-- ---------- what the tracker tells beside the step ----------
local NEAR = 6 -- map units
local function close(a, b)
  if not a or not b or not a.x or not b.x or a.zone ~= b.zone then return false end
  local dx, dy = a.x - b.x, (a.y - b.y) * 2 / 3
  return dx * dx + dy * dy <= NEAR * NEAR
end
-- The drops to look out for now: their enemies are ones the step in hand wants, or their place is close to the
-- step's or to yours. Two at most. Then the items in your bags that start a quest no step here speaks of.
function Dr.notes(cur, here)
  local out = {}
  if not cur then return out end
  local A = ns.Assist
  local place = cur.step and N.place(cur.step)
  for _, st in ipairs(cur.drops or {}) do
    if #out >= 2 then break end
    local hit = close(st, place) or close(st, here)
    if not hit and A then
      for who in tostring(st.from or ""):gmatch("[^;]+") do
        local w = A.wants(who)
        if w and w.kind == "kill" then hit = true; break end
      end
    end
    if hit and st ~= cur.step and st ~= cur.side then
      out[#out + 1] = "Look out for: " .. st.drop .. " from " .. (Dr.names(st) or "the enemies here") ..
        (st.pct and (" (" .. st.pct .. "%)") or "") .. ". It starts " .. st.q .. "."
    end
  end
  local L = cur.id and cur.id.level
  local function told(st, line) return line and line.qk == st.qk end -- (both sides' routes may have the step)
  for _, s in ipairs(starters) do
    local st = s.known
    if not (st and (told(st, cur.step) or told(st, cur.side) or told(st, cur.dungeonSide) or told(st, cur.story))) then
      local level = st and L and N.levelGate(st, L) == "later" and (st.holdAt or (st.qlevel and st.qlevel - 2))
      out[#out + 1] = "The " .. s.item .. " in your bags starts a quest" .. (st and (": " .. st.q) or "") .. "." ..
        (level and (" It turns yellow at level " .. level .. ".") or "")
      if #out >= 4 then break end
    end
  end
  return out
end
