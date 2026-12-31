-- Keys.lua: the keys to dungeons and raids, and the quests that lead to them ("Keys & Attunements" in the tracker's menu).
-- Data: ForeverDB.net (https://foreverdb.net), under GPL-3.0 with its attribution term: see NOTICE.txt.
-- The quests stand in the story's and the dungeons' chapters already. A key that has any gets a chapter of its own here, put
-- together from those steps when the guide loads, so it can be followed and counted. It is a line of its own, not another
-- route: nothing leads through it but following it.
--   The way into a dungeon is a part of that dungeon's own question (Runs.lua). Only Onyxia's Lair, a raid, has one here:
--   its quests are offered from the level they fit, and again at every login until you have the amulet (K.choose).
--   A key that only opens a side door has no question. The tracker names it while you are in there without it (K.hint).
local _, ns = ...
local N = ns.Nav
local K = {}
ns.Keys = K

-- item: the key. place: what it belongs to; door: the dungeon's chapter whose entrance it opens; quests: what leads to it, by
-- side or for both, in order (a/b/c: offered together, so all are taken before the first is done; ?: the next one doesn't
-- wait for it; ~: only a word that sends you to the next one; +: the key comes with the quest, whose own work no longer
-- counts). opens, who, from: for the menu. hint: said in there while you lack it. ready: said instead of asking for the key
-- once its last quest is complete.
local ONE = "One in the group is enough."
K.list = {
  { item = 277507, name = "Dalaran Sewer Key", place = "City of Dalaran", door = "City of Dalaran", lvl = "30-35", own = true,
    opens = "The sewer gate, the way into the City of Dalaran.", who = ONE,
    quests = { Alliance = "92432 +92458", Horde = "?544 93680 545 92434 +96984" }, zone = "Silverpine Forest",
    story = "The mages of Dalaran shut their gates and drew a violet dome over the city. One way in is left, on the shore of Lordamere Lake, and somebody behind the walls would like to see it used." },
  { item = 13704, name = "Skeleton Key", place = "Scholomance", door = "Scholomance", lvl = "50-60", own = true,
    opens = "The door of Scholomance.", who = "One in the group is enough. A Rogue with 280 lockpicking can do it too.",
    quests = { Alliance = "5092 5097 5533 5537 5538 5801 5803 5505", Horde = "5096 5098 838 964 5514 5802 5804 5511" }, zone = "Western Plaguelands",
    story = "The school below Caer Darrow keeps its door locked, and does not lend the key. A new one can be made. It takes old bones from Andorhal, a mold from the desert, the fire of a volcano, and something a lich will not part with." },
  { item = 12344, name = "Seal of Ascension", place = "Upper Blackrock Spire", door = "Upper Blackrock Spire", lvl = "57-60",
    opens = "The door to Upper Blackrock Spire.", who = ONE,
    quests = "4742 4743", zone = "Searing Gorge", ready = "Hand in your quest at the Scarshield Infiltrator first, in the lower halls: you get the Seal of Ascension.",
    story = "The upper halls of the spire open to nobody but the bearers of a seal. In the lower halls, among the orcs, stands one who is not what he seems, and he knows how such a seal is made." },
  { item = 16309, name = "Drakefire Amulet", place = "Onyxia's Lair", lvl = "48-60", asks = true,
    opens = "Onyxia's Lair, a raid in Dustwallow Marsh.", who = "Everyone in the raid needs an amulet in the bags.",
    quests = { Alliance = "4182 4183 4184 4185 4186 4223 4224 4241 4242 4264 4282 4322 6402 6403 6501 6502",
      Horde = "~98325 4903 4941 4974 6566 6567 6568 6569 6570 6584/6582/6583 6585 6601 6602" }, zone = "Burning Steppes",
    story = "The black dragons have more friends in high places than anyone cares to say aloud. Whoever follows that thread comes through a mountain prison, before a throne, and at last to the top of Blackrock Spire. At its end is an amulet, and an amulet opens one door in the marshes." },
  { item = 6893, name = "Workshop Key", place = "Gnomeregan", opens = "The back door of Gnomeregan.", from = "Electrocutioner 6000 has it.",
    hint = "Electrocutioner 6000 has the Workshop Key: it opens the back door for the next visit." },
  { item = 7146, name = "The Scarlet Key", place = "Scarlet Monastery", opens = "The Armory and the Cathedral.", from = "In Doan's Strongbox, at the end of the Library.",
    hint = "The Scarlet Key lies in Doan's Strongbox at the end of the Library. It opens the Armory and the Cathedral." },
  { item = 267089, name = "Krol'dok Compound Key", place = "Krol'dok Stronghold", lvl = "38-45",
    opens = "Not known for sure yet. You get in without it.", who = ONE,
    quests = { Alliance = "94980 94981", Horde = "94973 94974" }, zone = "Riverglades",
    hint = "The mold of a key lies at the forge, beside War Handler Ashka. Somebody at home can make the Krol'dok Compound Key from it.",
    story = "By a forge in Krol'dok Stronghold lies the mold of a key, and nobody minds it. A smith on your side can make the rest, for some leather and iron." },
  { item = 17191, name = "Scepter of Celebras", place = "Maraudon", lvl = "41-55",
    opens = "A way straight to Earth Song Falls, the inner part.", who = ONE,
    quests = "7044 7046", zone = "Desolace",
    hint = "The Scepter of Celebras opens a way straight to the inner part. Cavindra, in the caves outside, has the quest.",
    story = "Cavindra waits in the caves before Maraudon and speaks of a scepter that was broken in two. Made whole, it opens a way straight to the falls at the heart of the place." },
  { item = 9240, name = "Mallet of Zul'Farrak", place = "Zul'Farrak", opens = "The gong at the pool: it calls up Gahz'rilla.", who = ONE,
    from = "Made from the Sacred Mallet of Qiaga the Keeper, in the Hinterlands.",
    hint = "Gahz'rilla comes up when somebody strikes the gong with the Mallet of Zul'Farrak. It is made from the Sacred Mallet of Qiaga the Keeper, in the Hinterlands (48.6, 68.2)." },
  { item = 11000, name = "Shadowforge Key", place = "Blackrock Depths", lvl = "48-55",
    opens = "Shortcuts past the lower part of Blackrock Depths.", who = ONE,
    quests = "3801 3802", zone = "Burning Steppes",
    hint = "The Shadowforge Key opens shortcuts in here. The ghost of Franclorn Forgewright, outside in the mountain, has the quest: you see him while you are dead.",
    story = "The dwarf who built the great halls of Blackrock Mountain has been dead for a long time, and still he knows every door in them. What became of his hammer gives him no rest." },
  { item = 18249, name = "Crescent Key", place = "Dire Maul", opens = "The west and the north wing of Dire Maul.", who = ONE, from = "Pusillin has it, in the east wing: that one first.",
    hint = "Pusillin, in the east wing, has the Crescent Key. It opens the west and the north wing." },
  { item = 12382, name = "Key to the City", place = "Stratholme", opens = "The gate to the undead side of Stratholme.", who = "One in the group is enough. There is a way through the living side too.",
    from = "Magistrate Barthilas has it.",
    hint = "Magistrate Barthilas has the Key to the City: it opens the gate to the undead side." },
}
-- Steps that go better another way here than in the chapters they come from. The note starts four more quests, so this is one
-- of the drops worth fighting for: it drops in the dungeon, and from the slaves right before it.
local OTHER = { [4264] = { accept = { drop = "Crumpled Up Note", hunt = "chain", inside = false, x = 32.6, y = 85.4,
  from = "Quarry Slave;Anvilrage Guardsman;Anvilrage Footman;Bloodhound",
  text = "The Quarry Slaves are just outside Blackrock Depths, the others in it. It doesn't drop before Abandoned Hope is handed in." } } }

-- ---------- the chapters ----------
local COPIED = { "a", "q", "npc", "npcId", "zone", "x", "y", "text", "id", "lvl", "min", "class", "race", "drop", "dropId", "from", "pct", "hunt", "unsure", "inside", "parts" }
local function build()
  -- each quest's steps: those of the first story chapter that has it, and those of the dungeon's
  local wanted, has = {}, {}
  for _, k in ipairs(K.list) do
    for _, l in pairs(type(k.quests) == "table" and k.quests or { k.quests }) do for q in l:gmatch("%d+") do wanted[tonumber(q)] = true end end
  end
  for _, r in ipairs(ns.Routes) do
    for _, arc in ipairs(r.arcs) do
      for _, st in ipairs(arc.steps) do
        for _, id in ipairs(type(st.id) == "table" and st.id or { st.id }) do
          if wanted[id] and (st.a == "accept" or st.a == "do" or st.a == "turnin") then
            has[id] = has[id] or {}
            local kind = r.dungeonRoute and "dungeon" or "story"
            local from = has[id][kind] or { arc = arc }
            has[id][kind] = from
            if from.arc == arc then from[#from + 1] = st end
          end
        end
      end
    end
  end
  local arcs = {}
  for _, k in ipairs(K.list) do
    if k.quests then
      local arc = { title = k.name, zone = k.zone, lvl = k.lvl, side = true, story = k.story, steps = {} }
      local function add(id, act, side, after)
        local e = has[id] or {}
        local own = e.dungeon or {}
        for _, st in ipairs(e.story or own) do
          if st.a == act then
            local t = { faction = side }
            for _, f in ipairs(COPIED) do t[f] = st[f] end
            if act == "accept" and after then t.after, t.afterId = after.q, after.id end
            for _, x in ipairs(own) do
              if x.a == act and (x.inside or act == "do" and not x.lead and not x.out) then t.inside, t.cave = x.inside, own.arc end
            end
            for f, v in pairs(OTHER[id] and OTHER[id][act] or {}) do t[f] = v end
            if t.inside == false then t.inside, t.cave = nil, nil end
            arc.steps[#arc.steps + 1] = t
          end
        end
        return arc.steps[#arc.steps]
      end
      for _, side in ipairs({ "Alliance", "Horde", "Both" }) do
        local l, last = type(k.quests) == "table" and k.quests[side] or side == "Both" and type(k.quests) == "string" and k.quests or "", nil
        for mark, word, rest in l:gmatch("([?~+]?)(%S+)%s*()") do
          local together, now = {}, nil
          for q in word:gmatch("%d+") do together[#together + 1] = tonumber(q) end
          for _, act in ipairs(mark == "+" and { "accept" } or { "accept", "do", "turnin" }) do
            for _, q in ipairs(together) do now = add(q, act, side ~= "Both" and side or nil, last) or now end
          end
          if mark == "+" then now.gives = true end
          if mark == "~" then
            for _, st in ipairs(arc.steps) do if st.q == now.q and st.faction == now.faction then st.word = tonumber(l:match("%d+", rest)) end end
          elseif mark ~= "?" then last = { q = now.q, id = type(now.id) == "table" and now.id[1] or now.id } end
        end
      end
      arcs[#arcs + 1] = arc
      k.arc = arc
    end
  end
  return arcs
end
N.addRoute({ id = "KEY", faction = "Both", min = 1, max = 60, keyRoute = true, title = "Keys & Attunements", arcs = build() })
local byArc = {}
for _, k in ipairs(K.list) do if k.arc then byArc[k.arc] = k end end
function K.of(arc) return arc and byArc[arc] or nil end

-- ---------- what you have ----------
-- its quests for this character, by their first steps (not one that is only a word)
local function quests(k, id)
  local out = {}
  for _, st in ipairs(k.arc and k.arc.steps or {}) do if st.a == "accept" and not st.word and N.applies(st, id) then out[#out + 1] = st end end
  return out
end
-- in the key ring, where the client has one: a count of the bags may leave it out
local function ring(item)
  local bag = Enum and Enum.BagIndex and Enum.BagIndex.Keyring or KEYRING_CONTAINER
  if type(bag) ~= "number" then return false end
  for i = 1, GetKeyRingSize and ns.plain(GetKeyRingSize()) or ns.plain(ns.bagSlots(bag)) or 0 do
    local link = ns.plain(ns.bagLink(bag, i))
    if type(link) == "string" and tonumber(link:match("item:(%d+)")) == item then return true end
  end
  return false
end
-- Do you have it: in the bags, at the bank, in the key ring, seen there before, or by its quests.
function K.have(k)
  local seen = ns.char and ns.char.doorKeys
  if seen and seen[k.item] then return true end
  local f = C_Item and C_Item.GetItemCount or GetItemCount
  local ok, n = pcall(f or function() end, k.item, true)
  n = ok and ns.plain(n)
  local got = type(n) == "number" and n > 0
  if not got then
    local fine, there = pcall(ring, k.item)
    got = fine and there == true
  end
  if not got and k.arc then
    local mine = quests(k, ns.identity())
    local last = mine[#mine]
    local s = last and N.stepState(last)
    got = s == "done" or (s ~= nil and s ~= "none" and last.gives == true) -- (it came with the quest)
  end
  if got and ns.char then ns.char.doorKeys = seen or {}; ns.char.doorKeys[k.item] = true end
  return got
end
-- how many of its quests are behind you, how many there are, and is one in your log?
function K.count(k, id)
  local done, held, list = 0, false, quests(k, id)
  for _, st in ipairs(list) do
    local s = N.stepState(st)
    if s == "done" then done = done + 1 elseif s ~= "none" then held = true end
  end
  return done, #list, held
end
-- What the door of a dungeon (its chapter) wants from the group while you don't have it, or nil. all: nothing is left to do
-- for the dungeon outside (a key from its own quests is among what the guide leads you to until then).
function K.door(arc, all)
  for _, k in ipairs(K.list) do
    if k.door == arc.title and (all or not k.own) and not K.have(k) then
      local mine = quests(k, ns.identity())
      return k.ready and mine[1] and N.stepState(mine[#mine]) == "ready" and k.ready or "Someone in your group needs the " .. k.name .. "."
    end
  end
end
-- the key that a quest found by parts belongs to, by its name (the Seal of Ascension: its first quest), or nil
function K.partOf(qk)
  for _, k in ipairs(K.list) do
    if k.door and not k.own and k.arc and k.arc.steps[1].qk == qk then return k.name end
  end
end
-- is a quest on the way to a key you don't have?
function K.wants(qk)
  for _, k in ipairs(K.list) do
    for _, st in ipairs(k.arc and k.arc.steps or {}) do
      if st.qk == qk then
        if not (K.skipped(k) or K.have(k)) then return true end
        break
      end
    end
  end
  return false
end
-- the key you lack in the dungeon you are in, in a sentence
function K.hint()
  local here = ns.Collector and ns.Collector.dungeonName and ns.Collector.dungeonName()
  for _, k in ipairs(here and K.list or {}) do
    if k.hint and k.place == here and not K.skipped(k) and not K.have(k) then return k.hint end
  end
end

-- ---------- the quests you don't want ----------
-- Skipped from the menu, a key's quests are left out wherever something waits for them: the dungeon that wants the key first
-- (st.unlocks) goes on without it, and the raid's question doesn't come.
function K.skipped(k)
  local skipped = ns.char and ns.char.ui.skipped
  if not (skipped and k.arc) then return false end
  for _, st in ipairs(k.arc.steps) do if not skipped[st.key] then return false end end
  return true
end
function K.skip(k, on)
  local mine = {}
  for _, st in ipairs(k.arc.steps) do if st.qk then mine[st.qk] = true end end
  local skipped = ns.char.ui.skipped or {}
  ns.char.ui.skipped = skipped
  for _, r in ipairs(ns.Routes) do
    for _, arc in ipairs(r.dungeonRoute and r.arcs or {}) do
      for _, st in ipairs(arc.steps) do if st.unlocks and mine[st.qk] then skipped[st.key] = on and true or nil end end
    end
  end
  if on then N.skipArc(k.arc) else N.unskipArc(k.arc) end
end

-- ---------- the raid's question ----------
-- "You are ready to start the quests for Onyxia's Lair": when the next of them can be done at your level and isn't in a dungeon
-- (that one's question has it). After a No, or when you stop following them, not before the next login.
local quiet = {}
ns.on("PLAYER_LOGIN", function() quiet = {} end)
function K.hush(key) quiet[key] = true end -- (the chapter's key)
-- is there one it may still ask about? (asked first: the chapters are only looked through for that)
function K.waiting(id)
  for _, k in ipairs(K.list) do
    if k.asks and k.arc and id.level >= (k.arc.lo or 1) and not quiet[k.arc.key] and not K.have(k) then return true end
  end
  return false
end
-- arcs: the keys' chapters as the route engine left them. Fills res.keyAsk = { key, arc, done, total, held }.
function K.choose(res, arcs, id)
  for _, a in ipairs(arcs) do
    local k = byArc[a.arc]
    if k and k.asks and a.can and not a.open[1].cave and not quiet[a.arc.key] and not K.have(k) then
      local done, total, held = K.count(k, id)
      res.keyAsk = { key = k, arc = a.arc, done = done, total = total, held = held }
      return
    end
  end
end
function K.words(q)
  if q.done == 0 and not q.held then
    return "You are ready to start the quests for " .. q.key.place .. ". Everyone in the raid needs the " .. q.key.name .. " they lead to. Would you like to do them now?"
  end
  return string.format("You are ready to go on with the quests for %s (%d of %d done). Would you like to do them now?", q.key.place, q.done, q.total)
end
-- your answer (yes; false: No; nil: the window was closed)
function K.answer(q, yes)
  if yes then N.focusArc(q.arc, true, true); return end
  K.hush(q.arc.key)
  ns.fire("CE_NAV")
end
