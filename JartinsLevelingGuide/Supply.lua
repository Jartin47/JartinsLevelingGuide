-- Supply.lua: what your next quests want from a capital city. "Make sure the player obtains those items in the city before they start working on
-- the questline. This goes for all quests with items, not just dungeon quests" (the owner, 2026-12-29); and since 2.27.3 narrower: "I want it to
-- be only for one of the next 5 quests in the current guide and if the player is in a capital city" (2026-12-30). So while you are in a capital,
-- before the way leads on, the arrow goes to the auctioneer there and to the vendors for what those five lack. Nobody is sent to a city for it.
--   Su.next: the next five quests of the guide. Su.wants: what is lacking for them. Su.put: the shop goes before the guide's next step (Nav.lua)
--   until all of it is in your bags or your bank, or you skip it; the quest then waits in your log, and the tracker names what it wants in every
--   town (N.wanting).
-- SupplyData.lua has what each quest wants. Left out here: what the creatures at the quest's own place drop (but for cloth, which the owner
-- named), what is sold where the quest is done, and what no city is known to have.
local _, ns = ...
local Su = {}
ns.Supply = Su
local N, T, R, H = ns.Nav, ns.Travel, ns.Roads, ns.Hearth
local HUGE = math.huge

local NEXT = 5       -- so many quests of the guide are looked at, the one in hand among them
local AHEAD = 5      -- levels: only those the guide asks for within so many
local STOPS = 250    -- steps looked through for them at most
local BESIDE = 60    -- yards: what is this close to you comes first
local CLOTH = { [2589] = true, [2592] = true, [4306] = true, [4338] = true, [14047] = true }

local function on() return ns.char and not (ns.db and ns.db.settings.shopping == false) end
local function count(item, bags) -- how many you have, your bank's included; nil: the client doesn't say
  local ok, n = pcall(C_Item and C_Item.GetItemCount or GetItemCount or error, item, not bags)
  return ok and tonumber(ns.plain(n)) or nil
end
function Su.name(item)
  local ok, n = pcall(C_Item and C_Item.GetItemNameByID or error, item)
  n = ok and ns.plain(n)
  return type(n) == "string" and n ~= "" and n or (ns.SupplyNames or {})[item] or "item " .. item
end
local function mine(side, faction) return side == "" or side == faction end
-- the auctioneer of a city, for your side: only those players have met in Forever
local function auctioneer(zone, faction)
  for _, a in ipairs(ns.Auctioneers or {}) do if a[1] == zone and a[6] and mine(a[5], faction) then return a end end
end
local function seller(item, zone, faction)
  for _, v in ipairs((ns.SupplyVendors or {})[item] or {}) do if v[1] == zone and mine(v[5], faction) and not v[6] then return v end end
end

-- ---------- which quests want something ----------
-- The quests of your routes that want something a city has: { q = its number, k = the guide's key, title, goods = { { item, n, how }, ... },
-- steps = its steps, zones = where it is taken and done }. Kept while you are the same character with the same settings.
local quests, questsFor
local function wanting(id)
  local who = table.concat({ tostring(id.class), tostring(id.race), tostring(id.raceName), tostring(id.faction), tostring(ns.db and ns.db.settings.storyExtras), #ns.Routes, tostring(id.hard) }, "|")
  if quests and questsFor == who then return quests end
  quests, questsFor = {}, who
  local by, wants, where = {}, {}, {} -- (only the chapters that have one of these quests are looked through)
  for x in pairs(ns.QuestSupplies) do
    local k = N.canon(x)
    wants[k] = true
    for _, arc in ipairs(N.chaptersOf(k)) do where[arc] = true end
  end
  for _, r in ipairs(ns.Routes) do
    if mine(r.faction == "Both" and "" or r.faction, id.faction) then
      for _, arc in ipairs(r.arcs) do
        for _, st in ipairs((where[arc] or r.keyRoute) and arc.steps or {}) do
          local q
          for _, x in ipairs(wants[st.qk] and (type(st.id) == "table" and st.id or { st.id }) or {}) do q = q or ns.QuestSupplies[x] and x end
          if q and N.applies(st, id) then
            local e = by[st.qk]
            if not e then e = { q = q, k = st.qk, title = st.q, goods = {}, steps = {}, zones = {} }; by[st.qk] = e; quests[#quests + 1] = e end
            e.steps[#e.steps + 1] = st
            if st.a ~= "turnin" then e.zones[st.zone or arc.zone or ""] = true end
            if not (r.dungeonRoute or r.sideRoute or r.keyRoute) then e.zones[arc.zone or ""] = true end
          end
        end
      end
    end
  end
  for i = #quests, 1, -1 do
    local e = quests[i]
    for item, n, how, too in ns.QuestSupplies[e.q]:gmatch("(%d+)x(%d+)(%a)(%*?)") do
      item = tonumber(item)
      local near = false -- (the quest's own work leads to who sells it)
      for _, st in ipairs(e.steps) do near = near or how == "V" and st.a == "do" and st.x and not st.nowhere and seller(item, st.zone or st.arc.zone, id.faction) ~= nil end
      if how ~= "v" and not near and (too == "" or CLOTH[item]) then e.goods[#e.goods + 1] = { item = item, n = tonumber(n), how = how } end
    end
    if #e.goods == 0 then table.remove(quests, i) end
  end
  return quests
end
local function mark(q, item) return "buy:" .. q .. ":" .. item end
local function off(q, item) -- skipped in the menu, or ticked
  local c, k = ns.char, mark(q, item)
  return c.manualDone[k] or (c.ui.skipped or {})[k] or false
end
-- a quest you have let one thing go for waits for that: the rest isn't asked for in the next shop, until you have it (or Undo)
local function waits(e)
  for _, g in ipairs(e.goods) do if off(e.q, g.item) and (count(g.item) or 0) < g.n then return true end end
  return false
end
local function begun(arc)
  for _, st in ipairs(arc.steps) do if st.a == "accept" and st.q and N.stepState(st) ~= "none" then return true end end
  return false
end
-- (own: the chapter of the guide's own next step.) Will you want it soon? "held": it is in your log. Else the step that takes it, when the guide asks for that within the next levels.
local function soon(e, id, own)
  local s, L, skipped = N.questState(e.k), id.level, ns.char.ui.skipped or {}
  if s == "done" or s == "ready" then return nil end
  if s == "active" then
    for _, st in ipairs(e.steps) do if st.a ~= "accept" and skipped[st.key] then return nil end end
    return "held"
  end
  local focus, zone, refused = ns.char.ui.focus, ns.char.ui.zone, ns.char.ui.refused or {}
  for _, st in ipairs(e.steps) do
    local arc, r = st.arc, st.arc.route
    -- (grey ones go by the guide's own rule: one that opens a quest still worth doing is asked for)
    if st.a == "accept" and not skipped[st.key] and not ns.char.manualDone[st.key] and N.opensAt(st) <= L + AHEAD and not N.leftGrey(st, L) then
      local way = not r.dungeonRoute and N.toTake(st, id, arc, {})
      -- (a side chapter or a class's own: once you are at it, or it is offered now; a key's: once you are at it; a dungeon's quests may wait for a
      -- drop from in there, and a dungeon you said No to wants nothing until you say Yes)
      if r.dungeonRoute and (arc.key == focus or not refused[arc.key]) or way and (arc.key == focus or arc == own or not (arc.side or r.sideRoute) or begun(arc)
        or arc.side and not r.keyRoute and zone and ns.Zones.name(zone) == arc.zone or r.sideRoute and way[1] == st) then
        return st
      end
    end
  end
end
-- The next quests of the guide: a set of keys, at most NEXT of them. The step in hand first, then what its chapter still has, then what comes after it.
-- With another step put before it (your trainer, a flight master, a dungeon's quest by your way) they are the same five: N.inHand. Only a quest of
-- the story's own that is done first, because it lies near you, is one of them.
function Su.next(cur)
  local set, n, first, now = {}, 0, N.inHand(cur), cur and (cur.behind or cur.step)
  local function add(st)
    if n < NEXT and st.q and st.qk and not set[st.qk] and N.questState(st.qk) ~= "done" then set[st.qk], n = true, n + 1 end
    return n >= NEXT
  end
  if not first then return set end
  if now ~= first and now.q and not (now.arc.route.dungeonRoute or now.arc.mount) and N.stepState(now) ~= "ready" then add(now) end
  add(first)
  for _, st in ipairs(first.arc and first.arc.steps or {}) do -- (a chain you follow isn't always one of the route's)
    if n < NEXT and (first.si == nil or (st.si or 0) > first.si) and N.applies(st, cur.id) and not (ns.char.ui.skipped or {})[st.key] then add(st) end
  end
  if n < NEXT then H.ahead(cur, STOPS, add) end
  return set
end
-- What is lacking for the quests of this set (Su.next): a list of { item, n = how many it takes, have, how, quests = { titles }, marks = { keys for Skip } }.
function Su.wants(id, set, own)
  local by, list = {}, {}
  for _, e in ipairs(wanting(id)) do
    if set[e.k] and soon(e, id, own) and not waits(e) then
      for _, g in ipairs(e.goods) do
        if not off(e.q, g.item) then
          local w = by[g.item]
          if not w then
            local have = count(g.item)
            if not have then return {} end -- (a client that doesn't say what you have: nothing is asked for)
            w = { item = g.item, n = 0, have = have, how = g.how, quests = {}, marks = {} }
            by[g.item] = w; list[#list + 1] = w
          end
          w.n = w.n + g.n
          w.quests[#w.quests + 1], w.marks[#w.marks + 1] = e.title, mark(e.q, g.item)
        end
      end
    end
  end
  for i = #list, 1, -1 do if list[i].have >= list[i].n then table.remove(list, i) end end
  return list
end

-- ---------- where to ----------
-- who has it in that city: { { npc, x, y, goods = {...}, ah = is it the auction house }, ... }
local function shops(list, city, faction)
  local ah, by, out = auctioneer(city, faction), {}, {}
  for _, w in ipairs(list) do
    if w.have < w.n then
      local v = w.how == "V" and seller(w.item, city, faction) or ah
      local s = v and by[v[4]]
      if v and not s then s = { npc = v[4], zone = city, x = v[2], y = v[3], ah = v == ah, goods = {} }; by[v[4]] = s; out[#out + 1] = s end
      if s then s.goods[#s.goods + 1] = w end
    end
  end
  return out
end
Su.shops = shops

local go      -- { city, list, stop = the shop, shown = the arrow has it }
local step
local house, left, mail = false, nil, nil -- are you at the auctioneer's window? when was it closed? has something come by mail since you bought there?
local purse, post -- your money as that window opened; has mail come since?
local function over() go, step, mail = nil, nil, nil end
function Su.going() return go end

-- What you buy at the auction house comes by mail: then the step is a mailbox, the nearest you have opened in that city before (the guide keeps
-- where, ns.db.mailboxes), and until it knows one the arrow stays at the auctioneer.
local function boxes(city) return (ns.db and ns.db.mailboxes or {})[ns.Zones.key(city)] or {} end
local function mailbox(city, here)
  local best, least
  for _, b in ipairs(boxes(city)) do
    local yd = R.yards(here, T.place({ zone = city, x = b[1], y = b[2] })) or HUGE
    if not best or yd < least then best, least = b, yd end
  end
  return best
end

-- The answer of Nav.lua, with the shop before its next step.
function Su.put(res, loc)
  local st, id = res.step, res.id
  if not on() then over(); return end
  -- (in an instance there is no shop, and nothing looks at your bags for one; what you bought still lies in the mailbox when you come out)
  if IsInInstance and IsInInstance() then go, step = nil, nil; return end
  if not st or not id or not (loc and loc.zone) or not ns.QuestSupplies then return end
  local p = N.place(st) or {}
  -- (a city you only fly over is none; and with your group on the way into a dungeon nobody waits for your shopping)
  local city = not (UnitOnTaxi and UnitOnTaxi("player")) and auctioneer(loc.zone, id.faction) and loc.zone or nil
  local many = GetNumGroupMembers and tonumber(ns.plain(GetNumGroupMembers())) or 0
  local list = city and p.zone and not (many > 1 and ns.Runs and ns.Runs.off(res)) and Su.wants(id, Su.next(res), N.inHand(res).arc) or {}
  if #list == 0 then over(); return end
  go = { city = city, list = list, stop = go and go.city == city and go.stop or nil, shown = go and go.city == city and go.shown }
  -- the shop you are at or on the way to, else the nearest
  local here = loc.cx and loc or T.place({ zone = loc.zone, x = loc.x, y = loc.y })
  local best, least
  for _, s in ipairs(shops(go.list, go.city, id.faction)) do
    s.yards = R.yards(here, T.place({ zone = s.zone, x = s.x, y = s.y })) or HUGE
    if go.stop == s.npc then best = s; break end
    if not best or s.yards < least then best, least = s, s.yards end
  end
  if not best then over(); return end
  -- what is right beside you comes first, and in the city itself what is nearer
  local yd = p.zone == loc.zone and p.x and R.yards(here, T.place({ zone = p.zone, x = p.x, y = p.y }))
  if yd and (yd <= BESIDE or not go.shown and yd < best.yards) then go.shown = nil; return end
  go.stop, go.shown = best.npc, true
  local post = best.ah and mail and not house and (mailbox(go.city, here) or true) or nil
  local k = "buy:" .. (post and "mail" or best.npc)
  if not step or step.key ~= k or step.zone ~= best.zone then
    local arc = { key = "supply", title = "Shopping", zone = best.zone, steps = {}, route = { id = "supply", title = "Shopping", arcs = {} } }
    step = { a = "buy", key = k, npc = not post and best.npc or nil, zone = best.zone, x = best.x, y = best.y, arc = arc, si = 1 }
    arc.steps[1] = step
  end
  step.box = post
  if type(post) == "table" then step.x, step.y = post[1], post[2] end
  step.goods, step.ah, step.marks = best.goods, best.ah, {}
  for _, w in ipairs(best.goods) do for _, m in ipairs(w.marks) do step.marks[#step.marks + 1] = m end end
  step.text = post and "Take what you bought from a mailbox." or best.ah and "At the auction house, for your next quests:" or "For your next quests:"
  local up = { st }
  for _, x in ipairs(res.upcoming or {}) do up[#up + 1] = x end
  res.behind, res.shopping, res.step, res.upcoming = st, go, step, up
end

-- what the tracker and the arrow say about it
function Su.lines(st) -- { { text, done }, ... }
  local out = {}
  for _, w in ipairs(st.goods or {}) do
    local have = math.min(count(w.item) or w.have, w.n)
    out[#out + 1] = { text = Su.name(w.item) .. ": " .. have .. "/" .. w.n, done = have >= w.n, quests = table.concat(w.quests, ", ") }
  end
  return out
end
function Su.goal(st)
  if st.box then return "Take what you bought from a mailbox" end
  local n = #(st.goods or {})
  local w = n == 1 and st.goods[1]
  return (w and "Buy " .. w.n .. " " .. Su.name(w.item) or "Buy " .. n .. " things for your quests") .. (st.ah and " (auction house)" or "")
end
function Su.note()
  if not go or not step then return nil end
  local t = {}
  if step.ah and not step.box then t[#t + 1] = "What you buy comes by mail: take it from a mailbox before you go on." end
  t[#t + 1] = step.box and "Bought nothing? Right-click, Skip this step: the quest waits until you have it."
    or "Not there, or too dear? Right-click, Skip this step: the quest waits until you have it."
  return table.concat(t, " ")
end

function Su.fresh() over(); house, left, purse, post = false, nil, nil, nil end -- (a new session)
-- what you buy lands in your bags, or in your bank
local pending
local function bags()
  if pending or not go then return end
  pending = true
  ns.after(0.3, function()
    pending = nil
    local cur = N.held()
    if not (go and cur and cur.shopping == go) then return end -- (the answer has no shop now: nothing to say)
    local all = step
    for _, w in ipairs(all and step.goods or {}) do if (count(w.item) or 0) < w.n then all = false end end
    ns.fire(all and "CE_NAV" or "CE_PROGRESS")
  end)
end
ns.on("BAG_UPDATE_DELAYED", bags)
-- the auctioneer's window, the mail, the mailbox
local function came() if go and (house or left and GetTime() - left < 10) then mail = true; if not house then ns.fire("CE_NAV") end end end
-- The game's two events for a purchase tell it for sure. Mail alone can be anybody's: it only counts, for a client that sends neither of them, when
-- your money has gone down since the window opened.
local function money() return tonumber(ns.plain(GetMoney and GetMoney())) end
local function paid()
  local now = post and purse and money()
  if now and now < purse and not mail then came() end
end
ns.on("AUCTION_HOUSE_SHOW", function() house, purse, post = true, money(), nil; if mail then ns.fire("CE_NAV") end end)
ns.on("AUCTION_HOUSE_CLOSED", function() if house then paid(); house, left = false, GetTime(); if mail then ns.fire("CE_NAV") end end end)
ns.on("UPDATE_PENDING_MAIL", function() if house or left and GetTime() - left < 10 then post = true; paid() end end)
ns.on("COMMODITY_PURCHASE_SUCCEEDED", came)
ns.on("AUCTION_HOUSE_PURCHASE_COMPLETED", came)
ns.on("MAIL_CLOSED", function() if mail then mail = nil; ns.fire("CE_NAV") end end)
ns.on("MAIL_SHOW", function() -- where it stands, in the cities with an auction house
  local p = T.map.read()
  if not (ns.db and p and p.zone and p.x and p.x > 0) or IsInInstance and IsInInstance() then return end
  local city
  for _, a in ipairs(ns.Auctioneers or {}) do city = city or a[1] == p.zone end
  if not city then return end
  local k = ns.Zones.key(p.zone)
  ns.db.mailboxes = ns.db.mailboxes or {}
  local l = ns.db.mailboxes[k] or {}
  for _, b in ipairs(l) do if (R.yards(T.place({ zone = p.zone, x = p.x, y = p.y }), T.place({ zone = p.zone, x = b[1], y = b[2] })) or 0) < 20 then return end end
  l[#l + 1] = { p.x, p.y }
  if #l > 12 then table.remove(l, 1) end
  ns.db.mailboxes[k] = l
end)
ns.on("PLAYER_LOGIN", Su.fresh)
