-- Share.lua: swaps collected quest data with other players running the guide, in game.
-- Only quest, NPC (innkeepers in codes alone), flight-path, dock, map-placement and dungeon-drop data is shared: no character names, chat,
-- gear, flight paths you know, or location history.
-- Off until you say yes (a one-time question on first login, or the Options window).
--
-- Protocol (addon prefix "JLG", fields split by "|", fields escaped):
--   HELLO|pid|version|questCount|reply|zone|digest|zone|digest...   who has what, per zone (may span messages).
--                                                                   A digest is twelve hex digits: six for what the
--                                                                   sender saw itself in that zone, six for what it
--                                                                   only heard from others
--   REQ|pid|<mask>zone|<mask>zone...                                whispered: send me these zones (mask 1 = what you
--                                                                   saw, 2 = what you heard, 3 = both)
--   Q|title|id|level|gName|gZone|gx|gy|tName|tZone|tx|ty|seen|gId|tId  one quest: what the sender saw itself (gId, tId:
--                                                                   the two NPCs' numbers; none from copies up to 2.16.0)
--   R|...same fields as Q...                                        the parts of a quest the sender only heard of
--   H|quest|idx|zone|x|y|n                                          objective hotspot (sender's own sightings); the
--                                                                   quest by its id ("#1690"), or by its title where
--                                                                   no id is known (and from 2.15.2 and before)
--   F|name|zone|x|y|faction|npc                                     flight master the sender saw
--   G|...same fields as F...                                        flight master the sender only heard of
--   Z|zone|cont|ox|sx|oy|sy|n                                       zone placement on its continent map, solved
--                                                                   (cont = o + s * zone coord, per axis; n samples)
--   T|name|zone|x|y|cont|cx|cy|node                                 flight path spot (zone and continent coords, and the
--                                                                   client's number for it)
--   K|zone|town|otherZone|x|y|n                                     boat/zeppelin dock learned from rides
--   L|dungeon|itemID|n|itemID|n...                                  items seen dropping in a dungeon (ids only;
--                                                                   the link is rebuilt from the local item cache)
-- Z, T, K and L carry the sender's own observations only (never what it received), so resending is harmless:
-- each peer's entry is replaced, never added twice.
-- pid is a random id made once per install, so peers can be counted without knowing who they are.
--   PING|pid|version                                                whispered to a player you target or mouse over,
--                                                                   and to the guide's author (Sh.HOME): a copy of
--                                                                   the guide answers with its HELLO
--   E|zone|mask|digest                                              after a zone's last line: "that was all of it".
--                                                                   The asker notes the digest (share.got) and
--                                                                   doesn't ask for that half again until it changes
--   LOOP                                                            whispered to yourself once: did it come back?
--
-- Getting the data back to the guide's author. An addon can't reach the internet, so data leaves a computer in
-- one of two ways, and the design makes each go as far as it can:
--   1. In game, to the author's own copy. Every copy carries what it heard: quest and flight-master records are
--      passed on from copy to copy, across guilds and groups and (with PING) between strangers at the same quest
--      giver. And each copy says hello to the author's character when it is online (Sh.HOME), so the author's
--      copy becomes a hub: it gathers everyone's findings in its saved-variables file, and hands every visitor
--      what it has heard from the others.
--   2. /jlg export makes a code: this copy's whole record, own sightings and what it heard from others kept
--      apart, packed into letters and digits that survive being pasted anywhere. One player's code carries
--      what their whole circle found. tools/aggregate.py reads codes and saved-variables files into one data
--      set and a report against the routes. /jlg import reads a code into another copy.
-- A code holds four more record kinds, never sent in game (another copy reads the last three without an error and keeps nothing of them):
--   P|pid|quest|idx|zone|x|y|n                                      an objective hotspot another copy (pid) saw
--   I|npc|name|zone|x|y|faction                                     an innkeeper this copy talked to (npc: the number; faction:
--                                                                   which side's characters did, Neutral for both, empty for
--                                                                   one noted before 2.28.5)
--   A|quest|zone|x|y                                                where this copy picked up a quest that nobody gave, as far
--                                                                   as the client said; only while no giver is known
--   W|quest|idx|zone|x|y|n                                          a further spot of this copy's own for that part, beside its H,
--                                                                   which holds the best one (n: how many finds lie round this
--                                                                   one and round none before it); four at most
local _, ns = ...
local Sh = {}
ns.Share = Sh

local PREFIX = "JLG"
local MAX_LEN = 250          -- the client allows 255; keep a margin
local RATE, BURST = 3, 10    -- messages per second, and how many at once, on a client that doesn't answer a send;
                             -- the modern client allows ten at once and one more a second (see "sending")
local OUTBOX_CAP = 1000
local FEED_LOW = 12          -- lines waiting for one player before more of their answer is built
local RESEND_AFTER = 1800    -- a zone sent to a peer isn't sent again this soon unless it changed
local GOT_PEERS = 80         -- peers whose finished zones are remembered between sessions
local IN_CAP = 300           -- messages accepted per sender per minute
local REQ_COOLDOWN = 600     -- seconds between syncs with the same peer
local BUSY = 300             -- messages waiting to go: a greeting gets no answer until there are fewer (they try again)
local MAX_FIELDS = 64
local PEER_ZONES = 600       -- zones remembered from one peer's hello or request

-- ---------- storage ----------
local function S() return ns.db and ns.db.settings or {} end
function Sh.enabled() return S().share == true end
local function shareDB()
  if not ns.db then return nil end
  local d = ns.db.share or {}
  ns.db.share = d
  d.peers = d.peers or {}
  d.sent = d.sent or 0
  d.received = d.received or 0
  d.got = d.got or {}     -- pid -> { zone = the digest we last received all of }: only what changed is asked for again
  d.gotAt = d.gotAt or {} -- pid -> when
  d.marks = d.marks or {} -- a player's mark (below) -> the pid they first came with
  d.same = d.same or {}   -- pid -> the pid it counts as: two ids of one player are one copy
  if not d.byId then d.got, d.gotAt, d.byId = {}, {}, 1 end -- (up to 2.16.0 under the zones' names, over other lines)
  if not d.pid or not tostring(d.pid):match("^%x%x%x%x%x%x$") then d.pid = string.format("%06x", math.random(0, 16777215)) end
  return d
end
local function collected()
  if not ns.db then return nil end
  ns.db.collected = ns.db.collected or {}
  local c = ns.db.collected
  c.quests, c.flight, c.inns = c.quests or {}, c.flight or {}, c.inns or {}
  return c
end
local function plain(v) if ns.plain then return ns.plain(v) end return v end
local function background(key, job)
  if ns.Engine and ns.Engine.queueJob then ns.Engine.queueJob(key, job) else job() end
end
local peers = {}     -- pid -> { name = whisper target (memory only), lastReq, lastHello, lastAnswer, asked, sentZone }
local inbound = {}   -- sender -> { t, n }  (memory only, for flood control)
local oneCopy = {}   -- sender -> the pid they came with (memory only): one player is one copy, whatever ids they name
-- And after the next login too. Names are never kept, so what is kept is a mark: a number below 65,536 made from the name and this copy's own id.
-- It is no name and means nothing in another copy, and it is never sent; but whoever has the saved file and a list of names can try which of them fit. Two players
-- with the same mark count as one copy: then their two words are one, which only keeps the guide from going by them.
local MARKS = 1000
function Sh.copyOf(pid)
  pid = tostring(pid)
  local same = ns.db and ns.db.share and ns.db.share.same
  for _ = 1, 20 do
    if not (same and same[pid]) then break end
    pid = same[pid]
  end
  return pid
end
local function mark(d, who)
  local h = 5381
  for _, c in ipairs({ (d.pid .. who):byte(1, -1) }) do h = (h * 33 + c) % 16777213 end
  return h % 65536
end
local function cameWith(d, who, pid)
  local m = mark(d, who)
  local first = d.marks[m]
  if not first then
    local n = 0
    for _ in pairs(d.marks) do n = n + 1 end
    if n < MARKS then d.marks[m] = pid end
    return
  end
  local a, b = Sh.copyOf(first), Sh.copyOf(pid)
  if a ~= b then
    d.same[b] = a
    if ns.Collector then ns.Collector.spotsChanged() end
    if ns.Travel then ns.Travel.version = (ns.Travel.version or 0) + 1 end
  end
end

-- ---------- encoding ----------
local ESC = { ["\\"] = "\\\\", ["|"] = "\\p", ["\n"] = "\\n", ["\r"] = "\\r" }
local UNESC = { ["\\"] = "\\", p = "|", n = "\n", r = "\r" }
function Sh.escape(s)
  s = tostring(s == nil and "" or s)
  return (s:gsub("[\\|\n\r]", ESC))
end
function Sh.unescape(s)
  local bad = false
  local out = s:gsub("\\(.?)", function(c) local v = UNESC[c]; if not v then bad = true; return "" end; return v end)
  if bad then return nil end
  return out
end
local function num(v)
  if v == nil then return "" end
  return tostring(math.floor(v * 10 + 0.5) / 10)
end
function Sh.encode(fields)
  local t = {}
  for i = 1, #fields do t[i] = Sh.escape(fields[i]) end
  return table.concat(t, "|")
end
-- split on raw "|" (escaped pipes are "\p"), then unescape each field; nil if malformed
function Sh.decode(msg)
  if type(msg) ~= "string" or #msg == 0 or #msg > 255 then return nil end
  local out, n = {}, 0
  for raw in (msg .. "|"):gmatch("([^|]*)|") do
    n = n + 1
    if n > MAX_FIELDS then return nil end
    local f = Sh.unescape(raw)
    if not f then return nil end
    out[n] = f
  end
  return out
end

-- ---------- places ----------
-- A zone and a dungeon go by their numbers, as everything does: "#1424" is the zone whose map has that number (Zones.lua),
-- "@33" the dungeon whose instance has it. One without a number goes by its name. This is also what the record is
-- split by (digests, requests): a peer's word for a part of its record is only ever handed back to it as it came.
local Z = ns.Zones
local function dungeonCode(key) return type(key) == "number" and "@" .. key or key end
local function dungeonKey(code)
  local id = tonumber(code:match("^@(%d+)$"))
  if id then return id end
  local d = ns.Data.DUNGEON_BY_NAME[code]
  return d and d.id or code
end

-- ---------- validation (anything from the wire is hostile until checked) ----------
local function text(s, maxLen, optional)
  if s == nil or s == "" then if optional then return nil, true end return nil, false end
  if #s > maxLen then return nil, false end
  if s:find("[%z\1-\31\127|]") then return nil, false end -- no control chars, no UI escape codes
  return s, true
end
local function number(s, lo, hi, optional, integer)
  if s == nil or s == "" then return nil, optional and true or false end
  if #s > 12 or not s:match("^%-?%d+%.?%d*$") then return nil, false end
  local v = tonumber(s)
  if not v or v ~= v or v < lo or v > hi then return nil, false end
  if integer and v ~= math.floor(v) then return nil, false end
  return v, true
end
-- a zone, as it is kept: its number or its name
local function zone(s, optional)
  local id = type(s) == "string" and s:match("^#(%d+)$")
  if id then return number(id, 1, 99999, false, true) end
  local v, good = text(s, 48, optional)
  if v then v = Z.key(v) end
  return v, good
end
-- an NPC's number; an object's has a minus before it. 0 is none (tools/aggregate.py: the same).
local function who(s)
  local v, good = number(s, -9999999, 9999999, true, true)
  if v == 0 then v = nil end
  return v, good
end
-- May this be somebody's name? Until 2.28.1 a player who shared a quest was written down as its giver, and a copy that
-- old still says so: a name without a number has to be one the guide knows itself.
local function npc(name, id) return id ~= nil or ns.knownName(name) end
-- Is that a copy from before 2.28.2 (or of no version it tells)? It counted a drop once for every line of the chat.
local function countedLines(v)
  local a, b, c = tostring(v):match("^(%d+)%.(%d+)%.?(%d*)")
  a, b, c = tonumber(a), tonumber(b), tonumber(c) or 0
  return not a or a < 2 or (a == 2 and (b < 28 or (b == 28 and c < 2)))
end
-- the quest an H or P line speaks of: "#1690", or a title
local function quest(r, s)
  local id = type(s) == "string" and s:match("^#(%d+)$")
  if id then
    local good
    r.id, good = number(id, 1, 9999999, false, true)
    return good
  end
  local good
  r.title, good = text(s, 80)
  return good
end
-- returns a record table or nil
-- full: the line comes from an export code, which may also hold P, W, I and A records (never accepted off the wire)
function Sh.parse(f, full)
  local kind = f[1]
  local relayed = kind == "R" or nil -- (R: the same fields as Q, for parts the sender only heard of)
  if relayed then kind = "Q" end
  if kind == "Q" and (#f == 13 or #f == 15) then -- (13: up to 2.16.0, without the NPCs' numbers)
    local r, ok = { kind = "Q", relayed = relayed }, true
    local good
    r.title, good = text(f[2], 80); ok = ok and good
    r.id, good = number(f[3], 1, 9999999, true, true); ok = ok and good
    r.level, good = number(f[4], 1, 63, true, true); ok = ok and good
    local gName, gZone, gx, gy, gId, tName, tZone, tx, ty, tId
    gName, good = text(f[5], 48, true); ok = ok and good
    gZone, good = zone(f[6], true); ok = ok and good
    gx, good = number(f[7], 0, 100, true); ok = ok and good
    gy, good = number(f[8], 0, 100, true); ok = ok and good
    tName, good = text(f[9], 48, true); ok = ok and good
    tZone, good = zone(f[10], true); ok = ok and good
    tx, good = number(f[11], 0, 100, true); ok = ok and good
    ty, good = number(f[12], 0, 100, true); ok = ok and good
    r.seen, good = number(f[13], 1, 9999, false, true); ok = ok and good
    gId, good = who(f[14]); ok = ok and good
    tId, good = who(f[15]); ok = ok and good
    if not ok then return nil end
    if gName and gZone and gx and gy and npc(gName, gId) then r.giver = { name = gName, id = gId, zone = gZone, x = gx, y = gy } end
    if tName and tZone and tx and ty and npc(tName, tId) then r.turnin = { name = tName, id = tId, zone = tZone, x = tx, y = ty } end
    return r
  elseif (kind == "H" or full and kind == "W") and #f == 7 then
    local r, ok, good = { kind = kind }, true
    ok = quest(r, f[2])
    r.idx, good = number(f[3], 1, 10, false, true); ok = ok and good
    r.zone, good = zone(f[4]); ok = ok and good
    r.x, good = number(f[5], 0, 100); ok = ok and good
    r.y, good = number(f[6], 0, 100); ok = ok and good
    r.n, good = number(f[7], 1, 1000, false, true); ok = ok and good
    return ok and r or nil
  elseif full and kind == "P" and #f == 8 then
    local r, ok, good = { kind = "P" }, true
    r.pid = f[2]
    if type(r.pid) ~= "string" or not r.pid:match("^%x%x%x%x%x%x$") then ok = false end
    ok = quest(r, f[3]) and ok
    r.idx, good = number(f[4], 1, 10, false, true); ok = ok and good
    r.zone, good = zone(f[5]); ok = ok and good
    r.x, good = number(f[6], 0, 100); ok = ok and good
    r.y, good = number(f[7], 0, 100); ok = ok and good
    r.n, good = number(f[8], 1, 1000, false, true); ok = ok and good
    return ok and r or nil
  elseif full and kind == "I" and #f == 7 then
    local r, ok, good = { kind = "I" }, true
    r.id, good = number(f[2], 1, 9999999, false, true); ok = ok and good
    r.name, good = text(f[3], 48); ok = ok and good
    r.zone, good = zone(f[4]); ok = ok and good
    r.x, good = number(f[5], 0, 100); ok = ok and good
    r.y, good = number(f[6], 0, 100); ok = ok and good
    r.faction = f[7] ~= "" and f[7] or nil
    if r.faction and r.faction ~= "Alliance" and r.faction ~= "Horde" and r.faction ~= "Neutral" then ok = false end
    return ok and r or nil
  elseif full and kind == "A" and #f == 5 then
    local r, ok, good = { kind = "A" }, true
    ok = quest(r, f[2])
    r.zone, good = zone(f[3]); ok = ok and good
    r.x, good = number(f[4], 0, 100); ok = ok and good
    r.y, good = number(f[5], 0, 100); ok = ok and good
    return ok and r or nil
  elseif (kind == "F" or kind == "G") and (#f == 6 or #f == 7) then
    local r, ok, good = { kind = "F" }, true
    r.name, good = text(f[2], 48); ok = ok and good
    r.zone, good = zone(f[3]); ok = ok and good
    r.x, good = number(f[4], 0, 100); ok = ok and good
    r.y, good = number(f[5], 0, 100); ok = ok and good
    r.id, good = who(f[7]); ok = ok and good
    r.faction = f[6]
    if r.faction ~= "Alliance" and r.faction ~= "Horde" and r.faction ~= "Neutral" then ok = false end
    return ok and npc(r.name, r.id) and r or nil
  elseif kind == "Z" and #f == 8 then
    local r, ok, good = { kind = "Z" }, true
    r.zone, good = zone(f[2]); ok = ok and good
    r.cont, good = number(f[3], 1, 99999, false, true); ok = ok and good
    r.ox, good = number(f[4], -1, 2); ok = ok and good
    r.sx, good = number(f[5], 0.00001, 0.05); ok = ok and good
    r.oy, good = number(f[6], -1, 2); ok = ok and good
    r.sy, good = number(f[7], 0.00001, 0.05); ok = ok and good
    r.n, good = number(f[8], 2, 999999, false, true); ok = ok and good
    if not ok then return nil end
    -- the zone has to land on its continent map: its middle inside, its edges not far outside
    for _, a in ipairs({ { r.ox, r.sx }, { r.oy, r.sy } }) do
      local mid, far = a[1] + 50 * a[2], a[1] + 100 * a[2]
      if mid < 0 or mid > 1 or a[1] < -0.5 or far > 1.5 then return nil end
    end
    return r
  elseif kind == "T" and (#f == 8 or #f == 9) then
    local r, ok, good = { kind = "T" }, true
    r.name, good = text(f[2], 64); ok = ok and good
    r.zone, good = zone(f[3]); ok = ok and good
    r.id, good = number(f[9], 1, 999999, true, true); ok = ok and good
    r.x, good = number(f[4], 0, 100); ok = ok and good
    r.y, good = number(f[5], 0, 100); ok = ok and good
    r.cont, good = number(f[6], 1, 99999, false, true); ok = ok and good
    r.cx, good = number(f[7], 0, 1); ok = ok and good
    r.cy, good = number(f[8], 0, 1); ok = ok and good
    return ok and r or nil
  elseif kind == "K" and #f == 7 then
    local r, ok, good = { kind = "K" }, true
    local from, town, to
    from, good = zone(f[2]); ok = ok and good
    town, good = text(f[3], 32); ok = ok and good
    to, good = zone(f[4]); ok = ok and good
    r.x, good = number(f[5], 0, 100); ok = ok and good
    r.y, good = number(f[6], 0, 100); ok = ok and good
    r.n, good = number(f[7], 1, 1000, false, true); ok = ok and good
    if not ok then return nil end
    -- only docks the guide knows about: the record names one end of a known boat, zeppelin or skycutter
    local e = Sh.endpoint(from, town, to)
    if not e then return nil end
    r.key, r.zone = e.key, e.zone
    return r
  elseif kind == "L" and #f >= 4 and #f % 2 == 0 then
    local r, ok, good = { kind = "L", items = {} }, true
    r.dungeon, good = text(f[2], 48); ok = ok and good
    if good then r.dungeon = dungeonKey(r.dungeon) end
    for i = 3, #f, 2 do
      local id, n
      id, good = number(f[i], 1, 999999, false, true); ok = ok and good
      n, good = number(f[i + 1], 1, 1000, false, true); ok = ok and good
      if not ok then return nil end
      r.items[#r.items + 1] = { id = id, n = n }
    end
    return ok and r or nil
  end
  return nil
end

-- ---------- what we know, per zone ----------
local function questZone(e)
  return Z.code((e.giver and e.giver.zone) or (e.turnin and e.turnin.zone) or "?")
end
local function effSeen(e) return math.max(e.seen or 0, e.rseen or 0, 1) end
-- What is gathered over a whole area has no single place. Beside the best spot (at) a code names further ones: of the finds more than
-- APART units of the zone's map from every spot chosen before, again the one with the most others round it, SPOTS in all.
-- (tools/aggregate.py chooses the same from a saved file: _further.)
local APART, SPOTS = 5, 5
local function beyond(finds, at)
  local rest = {}
  for _, p in ipairs(finds) do
    local dx, dy = p.x - at.x, p.y - at.y
    if dx * dx + dy * dy > APART * APART then rest[#rest + 1] = p end
  end
  return rest
end
local function further(finds, at)
  local out, rest = {}, beyond(finds, at)
  while #rest > 0 and #out < SPOTS - 1 do
    at = ns.Collector.middle(rest)
    local left = beyond(rest, at)
    at.n = #rest - #left
    out[#out + 1], rest = at, left
  end
  return out
end
-- the sender's own sightings for one quest, one entry per objective and zone. full: with the further spots of each
local function localHotspots(e, full)
  local out = {}
  for idx, list in pairs(e.areas or {}) do
    if type(idx) == "number" and idx >= 1 and idx <= 10 then
      local byZone = {}
      for _, p in ipairs(list) do
        if p.zone and p.x and p.y then
          local z = byZone[p.zone] or {}
          z[#z + 1] = { x = p.x, y = p.y, n = 1 }
          byZone[p.zone] = z
        end
      end
      for zone, z in pairs(byZone) do -- (a spot where somebody was, never the average: Collector.lua, C.middle)
        local at = ns.Collector.middle(z)
        out[#out + 1] = { idx = idx, zone = zone, x = at.x, y = at.y, n = #z, more = full and further(z, at) or {} }
      end
    end
  end
  table.sort(out, function(a, b) if a.idx ~= b.idx then return a.idx < b.idx end return Z.code(a.zone) < Z.code(b.zone) end)
  return out
end
local function questFields(kind, title, e, g, t, seen)
  g, t = g or {}, t or {}
  return Sh.encode({ kind, title, e.id or "", e.level or "", g.name or "", g.zone and Z.code(g.zone) or "", num(g.x), num(g.y),
    t.name or "", t.zone and Z.code(t.zone) or "", num(t.x), num(t.y), seen, g.id or "", t.id or "" })
end
-- What this copy saw itself: a giver or turn-in it recorded (a part taken from a peer carries r; when a peer's
-- part replaced one of ours, ours was kept in e.own).
local function ownPart(e, part)
  local p = e[part]
  if p and not p.r then return p end
  return e.own and e.own[part] or nil
end
-- One quest's lines. Q is what this copy saw itself and H its own hotspots (the "own" half, which = 1); R is
-- what it only heard from others (the "heard" half, which = 2). Keeping seen and heard apart lets the guide's
-- author count how many players saw a thing, however many copies passed it on, and lets two copies skip what
-- hasn't changed. skip: a peer's id; what this copy heard from that very peer isn't sent back to it.
-- full (an export code): also W, its further spots for a part, A, where this copy picked it up from nobody, and P, the hotspots other copies saw, each under that copy's id.
local function reportQuest(lines, key, e, full, which, skip)
  which = which or 3
  local title = e.title or key
  if type(title) ~= "string" then return end -- (an id nobody has named yet)
  local ref = e.id and "#" .. e.id or title
  local g, t = ownPart(e, "giver"), ownPart(e, "turnin")
  -- (a quest no other copy is credited for came from this copy's own quest log, giver seen or not)
  local own = (e.seen or 0) >= 1 or g or t or not (e.from and next(e.from))
  if which % 2 == 1 then
    if own then lines[#lines + 1] = questFields("Q", title, e, g, t, math.max(e.seen or 0, 1)) end
    for _, h in ipairs(localHotspots(e, full)) do
      lines[#lines + 1] = Sh.encode({ "H", ref, h.idx, Z.code(h.zone), num(h.x), num(h.y), h.n })
      for _, w in ipairs(h.more) do lines[#lines + 1] = Sh.encode({ "W", ref, h.idx, Z.code(h.zone), num(w.x), num(w.y), w.n }) end
    end
    local at = full and not g and not e.giver and e.taken
    if at and at.zone and at.x and at.y then lines[#lines + 1] = Sh.encode({ "A", ref, Z.code(at.zone), num(at.x), num(at.y) }) end
  end
  if which < 2 then return end
  local hg = e.giver and e.giver.r and e.giver or nil
  local ht = e.turnin and e.turnin.r and e.turnin or nil
  local rg = hg and hg.r ~= skip and hg or nil
  local rt = ht and ht.r ~= skip and ht or nil
  if rg or rt or (not own and not hg and not ht) then
    lines[#lines + 1] = questFields("R", title, e, rg, rt, math.max(e.rseen or 0, 1))
  end
  if not full then return end
  local theirs = {}
  for idx, slot in pairs(e.rareas or {}) do
    if type(idx) == "number" then
      for key, h in pairs(slot) do
        local pid = type(key) == "string" and key:match("^(%x%x%x%x%x%x)@")
        if pid and h.zone and h.x and h.y then theirs[#theirs + 1] = { pid = pid, idx = idx, h = h } end
      end
    end
  end
  table.sort(theirs, function(a, b)
    if a.idx ~= b.idx then return a.idx < b.idx end
    if a.pid ~= b.pid then return a.pid < b.pid end
    return Z.code(a.h.zone) < Z.code(b.h.zone)
  end)
  for _, p in ipairs(theirs) do
    lines[#lines + 1] = Sh.encode({ "P", p.pid, ref, p.idx, Z.code(p.h.zone), num(p.h.x), num(p.h.y), p.h.n or 1 })
  end
end
-- ---------- travel and loot (the sender's own observations) ----------
local endpointCache
local function endpointIndex()
  if endpointCache then return endpointCache end
  local T = ns.Travel
  if not (T and T.TRANSPORTS) then return { byKey = {}, byIdent = {} } end
  local idx = { byKey = {}, byIdent = {} }
  for _, tr in ipairs(T.TRANSPORTS) do
    for _, e in ipairs({ tr.a, tr.b }) do
      idx.byKey[e.key] = e
      idx.byIdent[Z.code(e.zone) .. "\n" .. e.town .. "\n" .. Z.code(e.other.zone)] = e
    end
  end
  endpointCache = idx
  return idx
end
-- one end of a known transport: the zone it is in, its town, and the zone at the other end
function Sh.endpoint(from, town, to) return endpointIndex().byIdent[Z.code(from) .. "\n" .. town .. "\n" .. Z.code(to)] end
local function fmt(v, places) return string.format("%." .. places .. "f", v) end
-- solved zone placements: zone -> line
local function zoneFitLine(zone)
  local T = ns.Travel
  if not (T and T.localFit and zone) then return nil end
  local cont, ox, sx, oy, sy, n = T.localFit(zone)
  if not cont or type(cont) ~= "number" or cont < 1 or cont ~= math.floor(cont) then return nil end
  local line = Sh.encode({ "Z", Z.code(zone), cont, fmt(ox, 5), fmt(sx, 8), fmt(oy, 5), fmt(sy, 8), n })
  -- only what we'd accept ourselves
  if not Sh.parse(Sh.decode(line) or {}) then return nil end
  return line
end
-- flight paths with a spot this install saw itself (where they are, never which ones a character knows)
local function ownNode(n)
  return n and not n.shared and n.zone and n.x and n.y and n.cont and n.cx and n.cy and true or false
end
local function taxiNodes(c) return c.taxi and c.taxi.nodes or {} end
local function nodeLine(key, n)
  return Sh.encode({ "T", n.name or key, Z.code(n.zone), num(n.x), num(n.y), n.cont, fmt(n.cx, 5), fmt(n.cy, 5), type(key) == "number" and key or "" })
end
local function ownDocks(c)
  local out = {}
  local idx = endpointIndex().byKey
  for key, d in pairs(c.docks or {}) do
    local e = idx[key]
    if e and d.x and d.y and (d.n or 0) >= 1 then out[#out + 1] = { key = key, e = e, d = d } end
  end
  table.sort(out, function(a, b) return a.key < b.key end)
  return out
end
local function lootLines(dungeon, list)
  local ids = {}
  for id, e in pairs(list or {}) do
    if type(id) == "number" and id >= 1 and id <= 999999 and (e.n or 0) >= 1 then ids[#ids + 1] = id end
  end
  table.sort(ids)
  local lines = {}
  if #ids == 0 then return lines end
  local head = Sh.encode({ "L", dungeonCode(dungeon) })
  local cur, size = {}, #head
  for _, id in ipairs(ids) do
    local pair = id .. "|" .. math.min(list[id].n, 1000)
    if size + #pair + 1 > MAX_LEN or #cur >= 30 then
      lines[#lines + 1] = head .. "|" .. table.concat(cur, "|"); cur, size = {}, #head
    end
    cur[#cur + 1] = pair; size = size + #pair + 1
  end
  if #cur > 0 then lines[#lines + 1] = head .. "|" .. table.concat(cur, "|") end
  return lines
end

-- What we hold, grouped by zone (its code) in one pass. A digest of every zone would otherwise walk everything once
-- per zone.
local function put(group, zone, v)
  local l = group[zone]
  if not l then l = {}; group[zone] = l end
  l[#l + 1] = v
end
local function index(c)
  local ix = { quests = {}, flight = {}, nodes = {}, docks = {}, inns = {} }
  for key, e in pairs(c.quests) do put(ix.quests, questZone(e), key) end
  for key, f in pairs(c.flight) do if f.zone then put(ix.flight, Z.code(f.zone), key) end end
  for key, n in pairs(taxiNodes(c)) do if ownNode(n) then put(ix.nodes, Z.code(n.zone), key) end end
  for _, k in ipairs(ownDocks(c)) do put(ix.docks, Z.code(k.e.zone), k) end
  for key, i in pairs(c.inns) do if type(key) == "number" and key > 0 and i.name and i.zone and i.x and i.y then put(ix.inns, Z.code(i.zone), key) end end
  return ix
end
local NONE = {}
-- a steady order: by number, then those that have none by name
local function byKey(a, b)
  if type(a) ~= type(b) then return type(a) == "number" end
  return a < b
end
-- every line we'd send for a zone or a dungeon (its code), in a stable order. which: 1 = what this copy saw itself, 2 = what it only
-- heard, 3 (default) = both, own first. skip: see reportQuest. full: the lines of an export code.
function Sh.zoneLines(zone, yield, ix, full, which, skip)
  local c = collected()
  local lines = {}
  if not c then return lines end
  ix = ix or index(c)
  which = which or 3
  local own, heard = which % 2 == 1, which >= 2
  local keys = ix.quests[zone] or NONE
  local masters = ix.flight[zone] or NONE
  table.sort(keys, byKey)
  table.sort(masters, byKey)
  local function flight(kind, shared)
    for _, key in ipairs(masters) do
      local f = c.flight[key]
      if (f.shared and true or false) == shared and not (shared and skip and f.from == skip) then
        lines[#lines + 1] = Sh.encode({ kind, f.name or key, zone, num(f.x), num(f.y), f.faction or "Neutral", type(key) == "number" and key or "" })
      end
    end
  end
  local place, dungeon = Z.read(zone), dungeonKey(zone)
  if own then
    for _, key in ipairs(keys) do
      reportQuest(lines, key, c.quests[key], full, 1)
      if yield then yield() end
    end
    flight("F", false)
    local keepers = full and ix.inns[zone] or NONE -- (every one of them this copy's own)
    table.sort(keepers)
    for _, key in ipairs(keepers) do
      local i = c.inns[key]
      lines[#lines + 1] = Sh.encode({ "I", key, i.name, zone, num(i.x), num(i.y), i.faction or "" })
    end
    local zl = c.zones and c.zones[place] and zoneFitLine(place)
    if zl then lines[#lines + 1] = zl end
    local nodes = ix.nodes[zone] or NONE
    table.sort(nodes, byKey)
    for _, key in ipairs(nodes) do lines[#lines + 1] = nodeLine(key, taxiNodes(c)[key]) end
    for _, k in ipairs(ix.docks[zone] or NONE) do -- already in key order (ownDocks)
      lines[#lines + 1] = Sh.encode({ "K", zone, k.e.town, Z.code(k.e.other.zone), num(k.d.x), num(k.d.y), math.min(k.d.n, 1000) })
    end
    for _, l in ipairs(lootLines(dungeon, c.loot and c.loot[dungeon])) do lines[#lines + 1] = l end
  end
  if heard then
    for _, key in ipairs(keys) do
      reportQuest(lines, key, c.quests[key], full, 2, skip)
      if yield then yield() end
    end
    flight("G", true)
  end
  return lines
end
-- h = (h * 33 + byte) mod 16777213 over every byte, taken four bytes at a time. The sums stay far below 2^53,
-- so the result is the same number the one-byte-at-a-time form gives (other versions of the guide compare digests).
local byte = string.byte
local function hash(s, h)
  h = h or 5381
  local n, i = #s, 1
  while i + 3 <= n do
    local a, b, c, d = byte(s, i, i + 3)
    h = (h * 1185921 + a * 35937 + b * 1089 + c * 33 + d) % 16777213
    i = i + 4
  end
  for j = i, n do h = (h * 33 + byte(s, j)) % 16777213 end
  return h
end
Sh.hash = hash
-- every zone and dungeon we hold something about, by its code
function Sh.zones()
  local c, set = collected(), {}
  if not c then return set end
  for _, e in pairs(c.quests) do set[questZone(e)] = true end
  for _, f in pairs(c.flight) do if f.zone then set[Z.code(f.zone)] = true end end
  for key in pairs(c.zones or {}) do if zoneFitLine(key) then set[Z.code(key)] = true end end
  for _, n in pairs(taxiNodes(c)) do if ownNode(n) then set[Z.code(n.zone)] = true end end
  for _, k in ipairs(ownDocks(c)) do set[Z.code(k.e.zone)] = true end
  for dungeon, list in pairs(c.loot or {}) do
    if #lootLines(dungeon, list) > 0 then set[dungeonCode(dungeon)] = true end
  end
  return set
end
-- A digest per zone: a pass over everything collected. Give it a yield and it pauses along the way.
-- Twelve hex digits: six over what this copy saw itself in the zone, six over what it only heard. A peer asks
-- again for a half only when that half's digest has changed since it last received it.
local function digestOf(lines)
  local h = 5381
  for _, l in ipairs(lines) do h = hash(l, h) end
  return string.format("%06x", h)
end
local function zoneDigest(zone, yield, ix)
  return digestOf(Sh.zoneLines(zone, yield, ix, false, 1)) .. digestOf(Sh.zoneLines(zone, yield, ix, false, 2))
end
local EMPTY = digestOf({})
function Sh.digests(yield)
  local out = {}
  local c = collected()
  if not c then return out end
  local ix = index(c)
  for zone in pairs(Sh.zones()) do
    out[zone] = zoneDigest(zone, yield, ix)
    if yield then yield() end
  end
  return out
end
-- The pass runs in the background (Engine's scheduler: a little each frame, never in combat), and one pass
-- serves everyone who asked while it was waiting to start. So a burst of hellos costs one pass, off the frame
-- that received them, and nothing is kept between passes that could go stale.
local digestWaiters = {}
local function withDigests(fn)
  digestWaiters[#digestWaiters + 1] = fn
  local function job()
    local mine = digestWaiters
    digestWaiters = {}
    if #mine == 0 then return end
    local d = Sh.digests(ns.Engine and ns.Engine.yield)
    for _, w in ipairs(mine) do w(d) end
  end
  if ns.Engine and ns.Engine.queueJob then ns.Engine.queueJob("share:digests", job) else job() end
end
function Sh.questCount()
  local c, n = collected(), 0
  if c then for _ in pairs(c.quests) do n = n + 1 end end
  return n
end

-- ---------- merging ----------
local function near(a, b) return a and b and a.zone == b.zone and math.abs(a.x - b.x) <= 2 and math.abs(a.y - b.y) <= 2 end
-- the same NPC: by their numbers, or by name where one of the two has none
local function samePerson(a, b)
  if a.id and b.id then return a.id == b.id end
  return a.name == b.name
end
local function credit(e, pid)
  e.from = e.from or {}
  e.from[pid] = true
end
local function count(t, limit)
  local n = 0
  for _ in pairs(t) do n = n + 1; if limit and n >= limit then return n end end
  return n
end
-- per-peer slot: replaced on resend, capped in size; returns true if it changed
local function putPeer(slot, pid, value, same, cap)
  local old = slot[pid]
  if old and same(old, value) then return false end
  if not old and count(slot, cap) >= cap then return false end
  slot[pid] = value
  return true
end
local CAP_ZONES, CAP_NODES, CAP_DUNGEONS, CAP_ITEMS, CAP_PEERS = 300, 400, 150, 400, 40
local CAP_SAID = 12 -- copies whose own words about a quest's giver or turn-in are kept
local CAP_SEEN = 50 -- how often a copy says it saw something: more is cut to this, so nobody wins by a big number
local function sameText(a, b) return a == b end
-- one record per quest, by its id; the side seen more often wins; spots within 2 map units are the same spot
-- v: the version of the copy it came from
function Sh.merge(r, pid, v)
  local c = collected()
  if not c or not r then return false end
  local changed = false
  if r.kind == "Q" then
    local seen = math.min(r.seen, CAP_SEEN)
    local e, learned = ns.Collector.record(r.id, r.title)
    if not e then
      e = ns.Collector.record(r.id, r.title, true)
      e.faction, e.rseen = UnitFactionGroup and UnitFactionGroup("player") or nil, seen
      changed = true
    end
    local theirs = seen > effSeen(e)
    if learned then changed = true end
    -- (a level from another copy is kept for the guide's author; the guide goes by its own and by your quest log)
    if r.level and (e.level == nil or (theirs and e.level ~= r.level and (e.seen or 0) < 1)) then e.level = r.level; changed = true end
    for _, part in ipairs({ "giver", "turnin" }) do
      local mine, inc = e[part], r[part]
      if inc then
        -- what each copy said, a short line per copy that is replaced when it says it again: the guide's author
        -- can then count who agrees, where the one record kept below only shows the best-attested answer
        -- (only what that copy saw itself: a part it merely passes on, in an R line, is nobody's sighting)
        if not r.relayed then
          e.said = e.said or {}
          e.said[part] = e.said[part] or {}
          local line = table.concat({ inc.name, Z.code(inc.zone), inc.x, inc.y, seen, inc.id or "" }, "|")
          if putPeer(e.said[part], pid, line, sameText, CAP_SAID) then
            changed = true
          end
        end
        -- a part taken from a peer is marked (r), and one this copy saw itself is kept beside it (e.own): the
        -- record that goes back to the guide's author can then tell seen from heard. The guide itself goes by what
        -- this copy saw, and by others only where two say the same (Collector.lua)
        -- (r is the peer it came from, so it isn't sent back to them; h marks what that peer only passed on)
        inc.r, inc.h = pid, r.relayed and 1 or nil
        if not mine then e[part] = inc; changed = true
        -- (a peer's later word also replaces its own earlier one of the same kind, whatever the counts)
        elseif (theirs or (mine.r == pid and mine.h == inc.h)) and not (near(mine, inc) and samePerson(mine, inc) and not (mine.r and inc.id and not mine.id)) then
          if not mine.r then e.own = e.own or {}; e.own[part] = mine end
          e[part] = inc; changed = true
        end
      end
    end
    ns.Collector.giverKnown(e)
    if theirs then e.rseen = seen; changed = true end
    if changed then credit(e, pid) end -- credit a peer only for what it added
    return changed
  elseif r.kind == "H" then
    local e = ns.Collector.record(r.id, r.title)
    if not e then return false end -- hotspots ride along with their quest
    e.rareas = e.rareas or {}
    e.rareas[r.idx] = e.rareas[r.idx] or {}
    local slot = e.rareas[r.idx]
    local key = pid .. "@" .. r.zone
    local old = slot[key]
    if old and old.x == r.x and old.y == r.y and old.n == r.n then return false end
    if not old then
      local count = 0
      for _ in pairs(slot) do count = count + 1 end
      if count >= 40 then return false end
    end
    slot[key] = { zone = r.zone, x = r.x, y = r.y, n = math.min(r.n, 50) } -- each peer counts once, replaced on resend
    ns.Collector.spotsChanged(e)
    credit(e, pid)
    return true
  elseif r.kind == "P" then
    -- from an export code: a hotspot a third copy saw, kept under that copy's id (never under the carrier's)
    local d = shareDB()
    if d and r.pid == d.pid then return false end -- our own sighting, come back to us
    local e = ns.Collector.record(r.id, r.title)
    if not e then return false end
    e.rareas = e.rareas or {}
    e.rareas[r.idx] = e.rareas[r.idx] or {}
    local slot = e.rareas[r.idx]
    local key = r.pid .. "@" .. r.zone
    local n = math.min(r.n, 50)
    local old = slot[key]
    if old and (old.n or 0) >= n then return false end -- what we hold is as new: a count only grows
    if not old and count(slot, 40) >= 40 then return false end
    slot[key] = { zone = r.zone, x = r.x, y = r.y, n = n, via = pid ~= r.pid and pid or nil } -- (via: whose code brought it)
    ns.Collector.spotsChanged(e)
    return true
  elseif r.kind == "F" then
    if c.flight[r.id or r.name] then return false end
    for key, f in pairs(c.flight) do if (f.name or key) == r.name and not (r.id and type(key) == "number") then return false end end
    c.flight[r.id or r.name] = { name = r.name, zone = r.zone, x = r.x, y = r.y, faction = r.faction, shared = true, from = pid }
    return true
  elseif r.kind == "Z" then
    -- kept apart from our own samples (collected.zones): Travel uses its own fit first, then the peers' average
    c.rzones = c.rzones or {}
    local slot = c.rzones[r.zone]
    if not slot then
      if count(c.rzones, CAP_ZONES) >= CAP_ZONES then return false end
      slot = {}
      c.rzones[r.zone] = slot
    end
    local v = { cont = r.cont, ox = r.ox, sx = r.sx, oy = r.oy, sy = r.sy, n = math.min(r.n, 1000) }
    local changed = putPeer(slot, pid, v, function(a, b)
      return a.cont == b.cont and a.ox == b.ox and a.sx == b.sx and a.oy == b.oy and a.sy == b.sy and a.n == b.n end, CAP_PEERS)
    if not next(slot) then c.rzones[r.zone] = nil end
    if changed and ns.Travel then ns.Travel.version = (ns.Travel.version or 0) + 1 end
    return changed
  elseif r.kind == "T" then
    -- fills a flight path's spot we haven't seen ourselves; never touches which flight paths a character knows
    c.taxi = c.taxi or {}
    c.taxi.nodes = c.taxi.nodes or {}
    local key = ns.Travel and ns.Travel.nodeKey(r.id, r.name) or r.id or r.name
    local n = c.taxi.nodes[key]
    if n and n.cx then return false end
    if n and n.cont and n.cont ~= r.cont then return false end
    if not n then
      if count(c.taxi.nodes, CAP_NODES) >= CAP_NODES then return false end
      n = { name = r.name }
      c.taxi.nodes[key] = n
    end
    n.zone, n.x, n.y, n.cont, n.cx, n.cy, n.shared = r.zone, r.x, r.y, r.cont, r.cx, r.cy, true
    if ns.Travel then ns.Travel.version = (ns.Travel.version or 0) + 1 end
    return true
  elseif r.kind == "K" then
    c.rdocks = c.rdocks or {}
    local slot = c.rdocks[r.key] or {}
    local changed = putPeer(slot, pid, { x = r.x, y = r.y, n = r.n }, function(a, b)
      return a.x == b.x and a.y == b.y and a.n == b.n end, CAP_PEERS)
    if next(slot) then c.rdocks[r.key] = slot end
    if changed and ns.Travel then ns.Travel.version = (ns.Travel.version or 0) + 1 end
    return changed
  elseif r.kind == "L" then
    c.loot = c.loot or {}
    local list = c.loot[r.dungeon]
    if not list then
      if count(c.loot, CAP_DUNGEONS) >= CAP_DUNGEONS then return false end
      list = {}
    end
    local size, once = count(list), countedLines(v)
    local changed = false
    for _, it in ipairs(r.items) do
      local e = list[it.id]
      if not e and size < CAP_ITEMS then
        e = { n = 0 }
        list[it.id] = e
        size = size + 1
      end
      if e then
        e.r = e.r or {}
        if putPeer(e.r, pid, once and 1 or it.n, function(a, b) return a == b end, CAP_PEERS) then changed = true end
        if not next(e.r) then e.r = nil end
        if not e.link and ns.Collector and ns.Collector.itemLink then e.link = ns.Collector.itemLink(it.id) end
      end
    end
    if next(list) then c.loot[r.dungeon] = list end
    if changed then ns.fire("CE_LOOT", r.dungeon) end
    return changed
  end
  return false
end

-- Drops everything other copies told this one, and keeps what it saw itself (/jlg share forget). Says of how many quests
-- something went.
function Sh.forget()
  local c, d = collected(), shareDB()
  if not c or not d then return 0 end
  local n = 0
  for key, e in pairs(c.quests) do
    if type(e) == "table" then
      local g, t = ownPart(e, "giver"), ownPart(e, "turnin")
      local heard = e.from and next(e.from) and true or false
      if heard or e.said or e.rareas or e.own then n = n + 1 end
      if heard and (e.seen or 0) < 1 and not g and not t and not (e.areas and next(e.areas)) then c.quests[key] = nil
      else e.giver, e.turnin, e.own, e.said, e.from, e.rareas, e.rseen = g, t, nil, nil, nil, nil, nil end
    end
  end
  for key, f in pairs(c.flight) do if type(f) == "table" and f.shared then c.flight[key] = nil end end
  for _, nd in pairs(taxiNodes(c)) do
    if nd.shared then nd.zone, nd.x, nd.y, nd.cx, nd.cy, nd.shared = nil, nil, nil, nil, nil, nil end -- (its name stays: you may know the path)
  end
  c.rzones, c.rdocks = nil, nil
  for where, list in pairs(c.loot or {}) do
    for id, e in pairs(list) do
      e.r = nil
      if (e.n or 0) < 1 then list[id] = nil end
    end
    if not next(list) then c.loot[where] = nil end
  end
  d.peers, d.got, d.gotAt, d.marks, d.same = {}, {}, {}, {}, {}
  ns.Collector.spotsChanged()
  ns.db.uploadCode = nil -- (it holds what went; the next save makes a new one)
  if ns.Travel then ns.Travel.version = (ns.Travel.version or 0) + 1 end
  ns.fire("CE_NAV")
  return n
end

-- ---------- sending ----------
-- Never in combat. The modern client lets an addon send ten messages at once and one more each second, and
-- answers each send with a result; a send it refuses for that reason stays first in line and goes again. An
-- older client answers nothing, and there the guide holds itself to a few a second.
-- Two kinds of queue: "urgent" for hellos, requests and greetings (short, sent first), and one per whisper
-- target for data lines, served a line at a time in turn so one long answer can't hold up another.
local urgent = {}
local feeds, turn, turnAt, feedN = {}, {}, 1, 0
local todo = {}       -- whisper target -> { p = peer, zones = { ... }, at = n }: what they asked for, not yet built
local whispered = {}  -- whisper target -> when we last sent to them (see "gone offline")
local tokens, rate, hold = BURST, RATE, 0
local THROTTLED = { [3] = true, [8] = true }
do
  local R = Enum and Enum.SendAddonMessageResult
  if type(R) == "table" then
    THROTTLED = {}
    if R.AddonMessageThrottle then THROTTLED[R.AddonMessageThrottle] = true end
    if R.ChannelThrottle then THROTTLED[R.ChannelThrottle] = true end
    rate = 1
  end
end
local function inCombat()
  return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end
local function rawSend(msg, chan, target)
  if C_ChatInfo and C_ChatInfo.SendAddonMessage then return C_ChatInfo.SendAddonMessage(PREFIX, msg, chan, target) end
  if SendAddonMessage then return SendAddonMessage(PREFIX, msg, chan, target) end
end
local pump, wantFeed
-- data = true: a data line for one player (their own queue); otherwise it goes first
function Sh.queue(msg, chan, target, data)
  if not Sh.enabled() then return false end
  if #msg > MAX_LEN or #urgent + feedN >= OUTBOX_CAP then return false end
  local m = { msg = msg, chan = chan, target = target }
  if data and target then
    local q = feeds[target]
    if not q then q = { at = 1, n = 0 }; feeds[target] = q; turn[#turn + 1] = target end
    q.n = q.n + 1
    q[q.n] = m
    feedN = feedN + 1
  else
    urgent[#urgent + 1] = m
  end
  if pump then pump:Show() end
  return true
end
function Sh.pending() return #urgent + feedN end
-- the next message to go, and whose queue it is from (nil: the urgent one)
local function head()
  if urgent[1] then return urgent[1] end
  while turn[1] do
    if turnAt > #turn then turnAt = 1 end
    local name = turn[turnAt]
    local q = feeds[name]
    local m = q and q[q.at]
    if m then return m, name end
    feeds[name] = nil -- nothing waiting for them: out of the rotation
    table.remove(turn, turnAt)
  end
end
local function wentOut(name)
  if not name then table.remove(urgent, 1) return end
  local q = feeds[name]
  q[q.at] = nil
  q.at = q.at + 1
  feedN = feedN - 1
  turnAt = turnAt + 1 -- the next player's turn
  if todo[name] and q.n - q.at + 1 < FEED_LOW then wantFeed() end
end
-- Off means off: nothing that waits goes out any more, no answer goes on being built, and whoever was in the middle of a swap is forgotten, so that
-- it starts afresh when sharing is turned on again.
function Sh.stop()
  urgent, feeds, turn, turnAt, feedN, todo = {}, {}, {}, 1, 0, {}
  for pid in pairs(peers) do peers[pid] = nil end
end
local function noteWhisper(name)
  local t = GetTime()
  if not whispered[name] then
    for k, when in pairs(whispered) do if t - when > 30 then whispered[k] = nil end end
  end
  whispered[name] = t
end
function Sh.pump(elapsed)
  if not Sh.enabled() then
    if Sh.pending() > 0 or next(todo) then Sh.stop() end
    if pump then pump:Hide() end
    return
  end
  elapsed = elapsed or 0
  tokens = math.min(BURST, tokens + elapsed * rate)
  if hold > 0 then hold = hold - elapsed end
  local m, name = head()
  if not m then
    if next(todo) then wantFeed() -- an answer is being built
    -- nothing to send: once the bucket is full again the frame hides, and a hidden frame gets no OnUpdate
    elseif tokens >= BURST and pump then pump:Hide() end
    return
  end
  if hold > 0 or inCombat() then return end
  local api = ns.db and ns.db.api
  while m and tokens >= 1 do
    local ok, res = pcall(rawSend, m.msg, m.chan, m.target)
    if ok then res = plain(res) end
    if ok and THROTTLED[res] then
      -- the client's own limit: the message stays first in line, and the guide falls back to the client's pace
      rate, tokens, hold = 1, 0, 1.2
      if api then api.shareThrottled = (api.shareThrottled or 0) + 1 end
      return
    end
    wentOut(name)
    tokens = tokens - 1
    if ok and type(res) == "number" then rate = 1 end -- a client that answers with a result keeps that limit
    if m.chan == "WHISPER" and m.target then noteWhisper(m.target) end
    -- what the client answered for each kind of send, saved so the guide's author can see what Forever allows
    if api then
      local v = ok and tostring(res) or "error"
      api.shareSend = api.shareSend or {}
      if api.shareSend[m.chan] ~= v then api.shareSend[m.chan] = v end
    end
    m, name = head()
  end
end
pump = CreateFrame("Frame")
pump:SetScript("OnUpdate", function(_, elapsed) Sh.pump(elapsed) end)
pump:Hide()

-- ---------- gone offline ----------
-- A whisper to someone who has just logged out makes the game print "No player named ..." once for every
-- message. The guide hides that line for players it whispered itself in the last moments, and drops whatever
-- was still queued for them.
function Sh.dropTarget(name)
  local q = feeds[name]
  if q then feedN = feedN - (q.n - q.at + 1); feeds[name] = nil end
  todo[name] = nil
  for i = #urgent, 1, -1 do
    if urgent[i].chan == "WHISPER" and urgent[i].target == name then table.remove(urgent, i) end
  end
  for _, p in pairs(peers) do if p.name == name then p.name, p.asked = nil, nil end end
end
local notFoundPattern
local function notFound(msg)
  if notFoundPattern == nil then
    local fmt = ERR_CHAT_PLAYER_NOT_FOUND_S
    notFoundPattern = type(fmt) == "string"
      and ("^" .. fmt:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)") .. "$") or false
  end
  if not notFoundPattern or type(msg) ~= "string" then return nil end
  local who = msg:match(notFoundPattern)
  if not who then return nil end
  who = who:lower()
  local t = GetTime()
  for name, when in pairs(whispered) do
    if t - when <= 30 and (name:lower() == who or name:lower():match("^[^%-]+") == who) then
      Sh.dropTarget(name)
      return name
    end
  end
end
do
  local function filter(_, _, msg) return notFound(plain(msg)) ~= nil end
  local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
  if type(add) == "function" and pcall(add, "CHAT_MSG_SYSTEM", filter) then
    Sh.chatFilter = filter
  else
    ns.on("CHAT_MSG_SYSTEM", function(msg) notFound(plain(msg)) end) -- can't hide the line here, but still stop sending
  end
end

-- ---------- who is answered ----------
-- With "players I target or mouse over" switched off the guide swaps with your group, your guild and its author's characters only: anybody else gets
-- no answer, and nothing they send is taken in.
local CLOSE = { GUILD = true, OFFICER = true, PARTY = true, RAID = true, INSTANCE_CHAT = true }
local mates = {} -- who was heard in the guild's channel (memory only)
local function is(f, ...)
  local ok, v = pcall(f, ...)
  v = ok and plain(v) or nil
  return v ~= nil and v ~= false
end
local function guildMate(name, short)
  if mates[name] then return true end
  if not (IsInGuild and plain(IsInGuild())) then return false end
  if C_GuildInfo and C_GuildInfo.MemberExistsByName and (is(C_GuildInfo.MemberExistsByName, name) or is(C_GuildInfo.MemberExistsByName, short)) then return true end
  local ok, n = pcall(GetNumGuildMembers)
  for i = 1, ok and tonumber(plain(n)) or 0 do
    local ok2, who = pcall(GetGuildRosterInfo, i)
    who = ok2 and plain(who) or nil
    if who == name or who == short then return true end
  end
  return false
end
function Sh.welcome(name, chan)
  if CLOSE[chan or ""] then
    if chan == "GUILD" or chan == "OFFICER" then mates[name] = true end
    return true
  end
  if S().shareNearby ~= false then return true end
  local ok, short = pcall(Ambiguate, name, "none") -- (as the client calls somebody of your own realm: without it)
  short = ok and plain(short) or name
  if is(UnitInParty, short) or is(UnitInRaid, short) or guildMate(name, short) then return true end
  for _, home in ipairs(Sh.homeNames()) do if home == name or home == short then return true end end
  return false
end
function Sh.setNearby(on)
  S().shareNearby = on and true or false
  if on then return end
  local names = {}
  for name in pairs(todo) do names[name] = true end
  for name in pairs(feeds) do names[name] = true end
  for _, m in ipairs(urgent) do if m.chan == "WHISPER" and m.target then names[m.target] = true end end
  for name in pairs(names) do if not Sh.welcome(name) then Sh.dropTarget(name) end end
  for pid, p in pairs(peers) do if not (p.name and Sh.welcome(p.name)) then peers[pid] = nil end end
end

-- ---------- answering a request ----------
-- What a peer asked for goes a zone at a time: the next zone's lines are built (in the background) only when
-- the last ones have nearly gone, so the queue stays short however much there is to send. After a zone's last
-- line goes "E|zone|digest": the peer notes it holds that zone as of that digest, and asks again only when our
-- hello shows another. So a long record crosses in pieces, over as many meetings as it takes, and nothing is
-- sent twice.
local feedAt
local function feed()
  local yield = ns.Engine and ns.Engine.yield
  local c, d = collected(), shareDB()
  if not c or not d then return end
  local names = {}
  for name in pairs(todo) do names[#names + 1] = name end
  table.sort(names)
  local known, ix
  for _, name in ipairs(names) do
    local job = todo[name]
    while job and todo[name] == job and job.zones[job.at] do
      local q = feeds[name]
      if q and q.n - q.at + 1 >= FEED_LOW then break end
      if not Sh.welcome(name) then Sh.dropTarget(name); break end
      if not known then known, ix = Sh.zones(), index(c) end
      local zone, mask = job.zones[job.at], job.masks[job.zones[job.at]] or 3
      job.at = job.at + 1
      if known[zone] then
        local dg = zoneDigest(zone, yield, ix)
        local key, t = zone .. "#" .. mask, GetTime()
        local was = job.p.sentZone[key]
        if todo[name] == job and not (was and was.dg == dg and t - was.t < RESEND_AFTER) then
          -- (what we heard from this very peer stays out: it has it)
          local lines = Sh.zoneLines(zone, yield, ix, false, mask, job.pid)
          local all = todo[name] == job
          for _, l in ipairs(lines) do
            if not all then break end
            if Sh.queue(l, "WHISPER", name, true) then d.sent = d.sent + 1 else all = false end
          end
          if all and Sh.queue(Sh.encode({ "E", zone, mask, dg }), "WHISPER", name, true) then
            job.p.sentZone[key] = { dg = dg, t = t }
          else
            job.zones = {} -- the queue is full (or they have gone): stop here; they ask again for what they lack
          end
        end
      end
    end
    if job and todo[name] == job and not job.zones[job.at] then todo[name] = nil end
  end
end
wantFeed = function()
  local t = GetTime()
  if feedAt and t - feedAt < 20 then return end
  feedAt = t
  background("share:feed", function() feed(); feedAt = nil end)
end

-- ---------- channels ----------
local function inGuild() return IsInGuild and IsInGuild() and true or false end
local function inRaid()
  if IsInRaid then return IsInRaid() and true or false end
  return GetNumRaidMembers and GetNumRaidMembers() > 0 or false
end
local function inParty()
  if IsInGroup then return IsInGroup() and true or false end
  if GetNumPartyMembers then return GetNumPartyMembers() > 0 end
  return GetNumGroupMembers and GetNumGroupMembers() > 0 or false
end

-- ---------- hello / request / answer ----------
function Sh.helloLines(reply, digests)
  local d = shareDB()
  local head = { "HELLO", d.pid, ns.VERSION or "?", Sh.questCount(), reply and "1" or "0" }
  local zones = {}
  for zone, dg in pairs(digests or Sh.digests()) do zones[#zones + 1] = { zone, dg } end
  table.sort(zones, function(a, b) return a[1] < b[1] end)
  local lines, cur = {}, {}
  local function flush(force)
    if #cur > 0 or force then
      local f = {}
      for i, v in ipairs(head) do f[i] = v end
      for _, z in ipairs(cur) do f[#f + 1] = z[1]; f[#f + 1] = z[2] end
      lines[#lines + 1] = Sh.encode(f)
      cur = {}
    end
  end
  local base = #Sh.encode(head)
  local size = base
  for _, z in ipairs(zones) do
    local add = #Sh.escape(z[1]) + #z[2] + 2
    if base + add <= MAX_LEN then
      if size + add > MAX_LEN then flush(); size = base end
      cur[#cur + 1] = z; size = size + add
    end
  end
  flush(#lines == 0)
  return lines
end
function Sh.hello(chan, target, reply)
  if not Sh.enabled() then return end
  withDigests(function(dg)
    if not Sh.enabled() then return end
    for _, l in ipairs(Sh.helloLines(reply, dg)) do Sh.queue(l, chan, target) end
  end)
end
function Sh.broadcast()
  if not Sh.enabled() then return end
  if inGuild() then
    if S().shareNearby == false then pcall(C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster) end -- (who is in it: see Sh.welcome)
    Sh.hello("GUILD")
  end
  if inRaid() then Sh.hello("RAID") elseif inParty() then Sh.hello("PARTY") end
end

local function peer(pid)
  peers[pid] = peers[pid] or {}
  return peers[pid]
end

local function onHello(f, sender)
  local pid = f[2]
  local p = peer(pid)
  p.name, p.v = sender, f[3]
  local t = GetTime()
  if p.lastReq and t - p.lastReq < REQ_COOLDOWN then return end
  -- tell them what we have too (once per cooldown), so the sync runs both ways
  if f[5] ~= "1" and not (p.lastHello and t - p.lastHello < REQ_COOLDOWN) then
    p.lastHello = t
    Sh.hello("WHISPER", sender, true)
  end
  -- Note what they hold. It is set against ours once their hello has all arrived (it can span messages), in the
  -- background: receiving a hello costs this frame nothing but the note.
  p.theirs = p.theirs or {}
  p.theirsN = p.theirsN or 0
  local i = 6
  while f[i] and f[i + 1] do
    local zone = text(f[i], 48)
    if zone and #f[i + 1] == 12 and not f[i + 1]:find("%X") then
      if p.theirs[zone] == nil then
        if p.theirsN >= PEER_ZONES then break end
        p.theirsN = p.theirsN + 1
      end
      p.theirs[zone] = f[i + 1]
    end
    i = i + 2
  end
  if p.flushPending then return end
  p.flushPending = true
  ns.after(2, function()
    p.flushPending = false
    withDigests(function(mine)
      if not Sh.enabled() or peers[pid] ~= p then return end -- (switched off meanwhile)
      -- ask for the zones where they hold something we don't: not ours to the letter, and not what we already
      -- received all of from them (share.got)
      local d = shareDB()
      -- (each half on its own: what they saw, what they heard)
      local got = d.got[pid] or NONE
      local zones, masks = {}, {}
      for z, dg in pairs(p.theirs or {}) do
        local have, ours = got[z] or "", mine[z] or ""
        local mask = 0
        if dg:sub(1, 6) ~= EMPTY and dg:sub(1, 6) ~= have:sub(1, 6) then mask = 1 end
        if dg:sub(7) ~= EMPTY and dg:sub(7) ~= have:sub(7) and dg:sub(7) ~= ours:sub(7) then mask = mask + 2 end
        if mask > 0 then zones[#zones + 1] = z; masks[z] = mask end
      end
      p.theirs, p.theirsN = {}, 0
      if #zones == 0 or not p.name then return end
      table.sort(zones)
      p.lastReq = GetTime()
      p.asked = p.asked or {}
      for _, z in ipairs(zones) do p.asked[z] = masks[z] end
      local head = Sh.encode({ "REQ", d.pid })
      local cur = {}
      local function send() if #cur > 0 then Sh.queue(head .. "|" .. table.concat(cur, "|"), "WHISPER", p.name); cur = {} end end
      local size = #head
      for _, z in ipairs(zones) do
        local ez = masks[z] .. Sh.escape(z)
        if size + #ez + 1 > MAX_LEN then send(); size = #head end
        cur[#cur + 1] = ez; size = size + #ez + 1
      end
      send()
    end)
  end)
end

-- ---------- hello on sight ----------
-- People following the same guide stand at the same quest givers. When you target or mouse over a player of
-- your own faction, the guide whispers them one tiny hidden addon message. A copy of the guide answers with its
-- hello and the two swap what differs; anyone without the guide never sees or hears a thing. One greeting per
-- player per hour, one every few seconds at most, never in combat or inside an instance.
local PING_GAP, PING_HOUR, PING_NAMES, PING_AGAIN = 4, 90, 600, 3600
local greeted, greetedN = {}, 0
local lastPing, pingHour, pingCount = -1000, -10000, 0
local function onPing(f, sender)
  local p = peer(f[2])
  p.name, p.v = sender, f[3]
  local t = GetTime()
  if p.lastHello and t - p.lastHello < REQ_COOLDOWN then return end
  -- A copy that many others greet at once (the author's) answers as many as it can keep up with; the rest get
  -- their answer when they greet again.
  if Sh.pending() >= BUSY then return end
  p.lastHello = t
  local d = shareDB()
  d.met = (d.met or 0) + 1
  Sh.hello("WHISPER", sender) -- their hello comes back as the reply, and each side asks for what differs
end
function Sh.sight(unit)
  if not Sh.enabled() or S().shareNearby == false then return end
  if inCombat() then return end
  local t = GetTime()
  if t - lastPing < PING_GAP then return end
  if not (UnitIsPlayer and plain(UnitIsPlayer(unit))) then return end
  if IsInInstance and plain((IsInInstance())) then return end
  if UnitIsUnit and plain(UnitIsUnit(unit, "player")) then return end
  if UnitIsConnected and plain(UnitIsConnected(unit)) == false then return end
  local theirs = UnitFactionGroup and plain((UnitFactionGroup(unit)))
  if not theirs or theirs ~= plain((UnitFactionGroup("player"))) then return end -- whispers don't cross factions
  local name, realm = UnitName(unit)
  name, realm = plain(name), plain(realm)
  if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT or name == UNKNOWN then return end
  if type(realm) == "string" and realm ~= "" then name = name .. "-" .. realm end
  local last = greeted[name]
  if last and t - last < PING_AGAIN then return end
  if not last then
    if greetedN >= PING_NAMES then greeted, greetedN = {}, 0 end -- names are kept in memory only, and not many
    greetedN = greetedN + 1
  end
  greeted[name] = t
  -- party and raid members hear the group's hello anyway
  if (UnitInParty and plain(UnitInParty(unit))) or (UnitInRaid and plain(UnitInRaid(unit))) then return end
  if t - pingHour > 3600 then pingHour, pingCount = t, 0 end
  if pingCount >= PING_HOUR then return end
  lastPing, pingCount = t, pingCount + 1
  local d = shareDB()
  d.pings = (d.pings or 0) + 1
  Sh.queue(Sh.encode({ "PING", d.pid, ns.VERSION or "?" }), "WHISPER", name)
end

-- ---------- the guide's author ----------
-- An addon can't reach the internet, so what players' copies learn can travel to the guide's author only in
-- game (or by hand, as an export code). Sh.HOME names the author's characters, per faction (whispers don't
-- cross factions). A copy with sharing on says hello to the ones on its own faction a little after login and
-- every half hour; if one is online the two swap what differs, as any two copies do. The author's copy ends
-- up holding everyone's findings, and hands each visitor everything it has heard: a hub, with no server.
-- Empty lists: nothing is sent.
Sh.HOME = { Alliance = {}, Horde = {} }
local HOME_FIRST, HOME_EVERY, HOME_RETRY = 45, 1800, 120
local lastHome = -100000
function Sh.homeNames()
  local f = UnitFactionGroup and plain((UnitFactionGroup("player")))
  return f and Sh.HOME[f] or NONE
end
-- Returns whether a hello went out, and (when it didn't) whether that was only because of a fight or a dungeon.
function Sh.callHome()
  if not Sh.enabled() then return false end
  if inCombat() or (IsInInstance and plain((IsInInstance()))) then return false, true end
  local t = GetTime()
  if t - lastHome < HOME_EVERY - 60 then return false end
  local me = UnitName and plain((UnitName("player")))
  local d, any = shareDB(), false
  for _, name in ipairs(Sh.homeNames()) do
    if type(name) == "string" and name ~= "" and name ~= me then
      Sh.queue(Sh.encode({ "PING", d.pid, ns.VERSION or "?" }), "WHISPER", name)
      any = true
    end
  end
  if any then lastHome = t; d.homePings = (d.homePings or 0) + 1 end
  return any
end
local function homeLoop()
  if #Sh.homeNames() == 0 then return end
  local _, busy = Sh.callHome()
  ns.after(busy and HOME_RETRY or HOME_EVERY, homeLoop) -- in a fight or a dungeon: again in a couple of minutes
end

local function onReq(f, sender)
  local p = peer(f[2])
  local t = GetTime()
  -- a request can span a few messages: gather them for a moment, then answer once
  if p.lastAnswer and t - p.lastAnswer < 60 then return end
  -- which of these we hold is looked up when the answer is built, in the background
  p.reqZones = p.reqZones or {}
  p.reqN = p.reqN or 0
  for i = 3, #f do
    local mask, z = tostring(f[i]):match("^([123])(.+)$")
    z = z and text(z, 48)
    if z then
      mask = tonumber(mask)
      local had = p.reqZones[z]
      if had then
        if had ~= 3 and had ~= mask then p.reqZones[z] = 3 end
      elseif p.reqN < PEER_ZONES then
        p.reqZones[z] = mask; p.reqN = p.reqN + 1
      end
    end
  end
  if p.answerPending then return end
  p.answerPending = true
  ns.after(1, function()
    p.answerPending = false
    if not Sh.enabled() or peers[f[2]] ~= p then return end -- (switched off meanwhile)
    local zones, masks = {}, p.reqZones or {}
    for z in pairs(masks) do zones[#zones + 1] = z end
    p.reqZones, p.reqN = {}, 0
    if #zones == 0 then return end
    table.sort(zones)
    p.lastAnswer = GetTime()
    p.sentZone = p.sentZone or {}
    -- (a newer request replaces what was left of the last)
    todo[sender] = { p = p, pid = f[2], zones = zones, masks = masks, at = 1 }
    if pump then pump:Show() end
    wantFeed()
  end)
end

local LOOP = "LOOP"
function Sh.receive(prefix, msg, chan, sender)
  prefix, msg, chan, sender = plain(prefix), plain(msg), plain(chan), plain(sender) -- (the client can hide these)
  if prefix ~= PREFIX or type(msg) ~= "string" or not Sh.enabled() then return end
  if type(sender) ~= "string" or sender == "" or #sender > 64 then return end
  local me = UnitName and UnitName("player")
  if me and sender:match("^[^%-]+") == me then
    -- our own words echoed back. The whisper to ourselves is how the guide learns that whispers work here.
    if msg == LOOP and chan == "WHISPER" and ns.db and ns.db.api then ns.db.api.shareLoop = "ok" end
    return
  end
  -- flood control per sender
  local t = GetTime()
  local fl = inbound[sender]
  if not fl or t - fl.t > 60 then fl = { t = t, n = 0 }; inbound[sender] = fl end
  fl.n = fl.n + 1
  if fl.n > IN_CAP then return end
  if S().shareNearby == false or CLOSE[chan or ""] then -- (looked up once a minute for each sender)
    if fl.ok == nil or CLOSE[chan or ""] then fl.ok = Sh.welcome(sender, chan) end
    if not fl.ok then return end
  end
  local f = Sh.decode(msg)
  if not f or #f < 2 then return end
  local d = shareDB()
  local kind = f[1]
  if kind == "HELLO" or kind == "REQ" or kind == "PING" then
    if not tostring(f[2]):match("^%x%x%x%x%x%x$") or f[2] == d.pid then return end
    local ok, who = pcall(Ambiguate, sender, "none") -- (the same player with and without the realm's name)
    who = ok and plain(who) or sender
    if (oneCopy[who] or f[2]) ~= f[2] then return end -- (a second id from the same player would make two of one)
    oneCopy[who] = f[2]
    cameWith(d, who, f[2])
    if kind == "HELLO" then onHello(f, sender) elseif kind == "REQ" then onReq(f, sender) else onPing(f, sender) end
    return
  end
  -- data records only arrive whispered, from a peer that said hello
  local pid
  for id, p in pairs(peers) do if p.name == sender then pid = id end end
  if not pid then return end
  if kind == "E" then
    -- "that was all of that zone": remembered, so it isn't asked for again until their digest changes
    local zone, p = text(f[2], 48), peers[pid]
    local mask, dg = tonumber(f[3]), f[4]
    if zone and (mask == 1 or mask == 2 or mask == 3) and type(dg) == "string" and #dg == 12 and not dg:find("%X")
      and p.asked and p.asked[zone] == mask then
      p.asked[zone] = nil
      if not d.got[pid] then
        d.got[pid] = {}
        if count(d.got) > GOT_PEERS then -- forget the peer we heard from longest ago
          local oldest, when
          for id in pairs(d.got) do
            local at = d.gotAt[id] or 0
            if id ~= pid and (not when or at < when) then oldest, when = id, at end
          end
          if oldest then d.got[oldest], d.gotAt[oldest] = nil, nil end
        end
      end
      local have = d.got[pid][zone] or (EMPTY .. EMPTY)
      d.got[pid][zone] = (mask % 2 == 1 and dg:sub(1, 6) or have:sub(1, 6)) .. (mask >= 2 and dg:sub(7) or have:sub(7))
      d.gotAt[pid] = time and time() or 0
    end
    return
  end
  local r = Sh.parse(f)
  if not r then return end
  d.received = d.received + 1
  if Sh.merge(r, pid, peers[pid].v) then d.peers[pid] = true end
end

-- ---------- export and import codes ----------
-- Text packed into letters, digits, "-" and "_": LZW whose codes grow from 9 to 16 bits as its table fills
-- (65,536 entries, then it stops growing), the bits written six to a character. Quest data comes out a little
-- over half its size, and there is nothing in it that a chat box, a web form or the game's own text escapes
-- could mangle. tools/aggregate.py reads and writes the same format.
-- The width of each code follows from how many codes came before it, so both sides agree without marker codes:
-- the writer's table holds 255 + k entries when it writes code k.
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local B64V
local sub, char = string.sub, string.char
local floor = math.floor
function Sh.packText(s, yield)
  local dict, n = {}, 256
  for i = 0, 255 do dict[char(i)] = i end
  local out, on = {}, 0
  local width, limit = 9, 512 -- limit = 2 ^ width
  local acc, bits = 0, 0
  local function emit(code)
    while n > limit do width = width + 1; limit = limit * 2 end
    acc = acc * limit + code
    bits = bits + width
    while bits >= 6 do
      bits = bits - 6
      local p = 2 ^ bits
      local top = floor(acc / p)
      acc = acc - top * p
      on = on + 1
      out[on] = sub(B64, top + 1, top + 1)
    end
  end
  local w = ""
  for i = 1, #s do
    local ch = sub(s, i, i)
    local wc = w .. ch
    if dict[wc] then
      w = wc
    else
      emit(dict[w])
      if n < 65536 then dict[wc] = n; n = n + 1 end
      w = ch
    end
    if yield and i % 200 == 0 then yield() end
  end
  if w ~= "" then emit(dict[w]) end
  if bits > 0 then
    local top = acc * 2 ^ (6 - bits) -- the last bits, padded with zeros
    on = on + 1
    out[on] = sub(B64, top + 1, top + 1)
  end
  return table.concat(out)
end
-- nil if the code is malformed or would unpack to more than maxOut bytes
function Sh.unpackText(code, maxOut, yield)
  if type(code) ~= "string" then return nil end
  if not B64V then B64V = {}; for i = 1, 64 do B64V[byte(B64, i)] = i - 1 end end
  maxOut = maxOut or 2000000
  local dict, size = {}, 256 -- the reader's table is one entry behind the writer's
  for i = 0, 255 do dict[i] = char(i) end
  local n = 256              -- the writer's table size when it wrote the code read next
  local width, limit = 9, 512
  local acc, bits = 0, 0
  local out, on, total, prev = {}, 0, 0, nil
  for i = 1, #code do
    local v = B64V[byte(code, i)]
    if not v then return nil end
    acc = acc * 64 + v
    bits = bits + 6
    while n > limit do width = width + 1; limit = limit * 2 end
    if bits >= width then
      bits = bits - width
      local p = 2 ^ bits
      local c = floor(acc / p)
      acc = acc - c * p
      local entry = dict[c]
      if not entry then
        if c == size and prev then entry = prev .. sub(prev, 1, 1) else return nil end
      end
      on = on + 1
      out[on] = entry
      total = total + #entry
      if total > maxOut then return nil end
      if prev and size < 65536 then dict[size] = prev .. sub(entry, 1, 1); size = size + 1 end
      prev = entry
      if n < 65536 then n = n + 1 end
      if yield and on % 200 == 0 then yield() end
    end
  end
  if bits >= 6 or acc ~= 0 then return nil end -- what is left over must be padding: under six bits, all zero
  return table.concat(out)
end
-- every line of this copy's record, zone by zone: what an export code holds
function Sh.reportLines(yield)
  local c, lines = collected(), {}
  if not c then return lines end
  local ix = index(c)
  local zones = {}
  local held = Sh.zones()
  for z in pairs(ix.inns) do held[z] = true end -- (not in Sh.zones: what copies tell each other in game holds no innkeepers)
  for z in pairs(held) do zones[#zones + 1] = z end
  table.sort(zones)
  for _, zone in ipairs(zones) do
    for _, l in ipairs(Sh.zoneLines(zone, yield, ix, true)) do lines[#lines + 1] = l end
    if yield then yield() end
  end
  return lines
end
local CODE_MAX, CODE_LINES = 600000, 40000
-- The longest code made, in characters. A longer record comes as several codes, each whole in itself, so that
-- every one fits where codes go: the author's Google Form takes about 32,700 characters in one answer (tried on
-- 2026-12-14: 32,500 went through, 32,890 came back "413 too large"), and a sheet cell holds 50,000.
Sh.CODE_PART = 30000
-- "JLG1.<install id>.<checksum>.<length>.<packed text>". The text's first line is
-- JLG|1|addon version|install id|time|lines|part|more (more = 1 when another part follows).
local function makeCode(d, lines, from, to, part, more, stamp, yield)
  local head = Sh.encode({ "JLG", 1, ns.VERSION or "?", d.pid, stamp, to - from + 1, part, more and 1 or 0 })
  local payload = head .. "\n" .. table.concat(lines, "\n", from, to)
  local body = Sh.packText(payload, yield)
  return "JLG1." .. d.pid .. "." .. string.format("%06x", hash(payload)) .. "." .. #body .. "." .. body
end
-- The record as codes: one unless it is long, each whole in itself and no longer than CODE_PART.
local function makeCodes(d, lines, stamp, yield)
  local codes, n, from, total = {}, #lines, 1, 0
  local budget = Sh.CODE_PART * 1.6 -- bytes of text that should pack into one code; checked, and cut finer if not
  while from <= n or #codes == 0 do
    local to, size = from - 1, 0
    while to < n and (to < from or size + #lines[to + 1] + 1 <= budget) do to = to + 1; size = size + #lines[to] + 1 end
    local code = makeCode(d, lines, from, to, #codes + 1, to < n, stamp, yield)
    if #code > Sh.CODE_PART and to > from then
      budget = budget * 0.8
    else
      codes[#codes + 1] = code
      total = total + #code
      from = to + 1
      if n == 0 then break end
    end
  end
  return codes, total
end
-- done(codes, info): built in the background; codes is a list, one entry unless the record is long
function Sh.exportCode(done)
  background("share:export", function()
    local yield = ns.Engine and ns.Engine.yield
    local d = shareDB()
    local lines = Sh.reportLines(yield)
    local codes, total = makeCodes(d, lines, time and time() or 0, yield)
    d.exported = (d.exported or 0) + 1
    done(codes, { lines = #lines, quests = Sh.questCount(), size = total, parts = #codes })
  end)
end

-- ---------- the upload code ----------
-- An addon cannot reach the internet, so a small program outside the game does (the guide's uploader, a download of its own: ns.UPLOADER_AT). For
-- it the guide leaves the code /jlg export shows in its saved file, as JLGDB.uploadCode: the program posts that
-- text and needs to read nothing else. The code is made when the game saves (logout, /reload, exit), and only
-- if the record changed since the last one, so nothing runs for it while you play.
-- JLGDB.uploadCode = { v = 1, pid, at, digest, size, lines, quests, version, part, codes = { ... } }
Sh.STAGE_SYNC = 1500000 -- bytes of record packed in one go at a save (about a second and a half); more waits for the next login
function Sh.stageWanted() return S().uploadCode ~= false end
-- "made", "same" (the record has not changed), "large" (left for the background), "empty", "off" or "no data"
function Sh.stage(yield, limit)
  local db = ns.db
  if not db then return "no data" end
  if not Sh.stageWanted() then db.uploadCode = nil; return "off" end
  local d = shareDB()
  local lines = Sh.reportLines(yield)
  if #lines == 0 then db.uploadCode = nil; return "empty" end
  local text = table.concat(lines, "\n")
  local digest = string.format("%06x", hash(text))
  local up = db.uploadCode
  -- (up.part: a code made for another part size is made again, so that every part fits the form)
  if type(up) == "table" and up.v == 1 and up.pid == d.pid and up.digest == digest and up.size == #text
    and up.part == Sh.CODE_PART and type(up.codes) == "table" and #up.codes > 0 then
    return "same"
  end
  if limit and #text > limit then return "large" end
  local stamp = time and time() or 0
  local codes = makeCodes(d, lines, stamp, yield)
  db.uploadCode = { v = 1, pid = d.pid, at = stamp, digest = digest, size = #text, lines = #lines, quests = Sh.questCount(),
    version = ns.VERSION or "?", part = Sh.CODE_PART, codes = codes }
  return "made"
end
-- what happened is kept in JLGDB.api.stage (state, the milliseconds it took, parts), for the owner's report
local function staged(state, ms)
  if not ns.db then return end
  ns.db.api = ns.db.api or {}
  local api = ns.db.api
  local up = ns.db.uploadCode
  api.stage = { state = state, ms = ms and math.floor(ms + 0.5) or nil, parts = type(up) == "table" and type(up.codes) == "table" and #up.codes or 0 }
end
function Sh.stageAtSave()
  local t0 = debugprofilestop and debugprofilestop()
  local ok, state = pcall(Sh.stage, nil, Sh.STAGE_SYNC)
  if not ok then
    -- a code that may be half made is worse than none: the program sends nothing, the next save tries again
    if ns.db then ns.db.uploadCode = nil end
    state = "error"
  end
  staged(state, t0 and debugprofilestop and (debugprofilestop() - t0))
  return state
end
-- a record too long to pack at a save is packed in the background, a little each frame, once after login
function Sh.stageLater()
  local api = ns.db and ns.db.api
  if not (api and type(api.stage) == "table" and api.stage.state == "large") or not Sh.stageWanted() then return end
  -- no pcall here: a background job pauses by yielding, and Lua 5.1 cannot yield across one. If it fails the
  -- engine notes the error, the old code stays, and the next login tries again.
  background("share:stage", function()
    local state = Sh.stage(ns.Engine and ns.Engine.yield, nil)
    staged(state == "made" and "made in the background" or state)
  end)
end
function Sh.uploadInfo()
  local up = ns.db and ns.db.uploadCode
  if type(up) ~= "table" or type(up.codes) ~= "table" then return nil end
  local size = 0
  for _, c in ipairs(up.codes) do size = size + #tostring(c) end
  return { at = up.at, parts = #up.codes, size = size, quests = up.quests }
end
-- every code in a piece of text, with the line breaks and spaces that pasting put into them taken out
function Sh.findCodes(s)
  local found, at = {}, 1
  while #found < 50 do
    local a, b, pid, sum, len = s:find("JLG1%.(%x%x%x%x%x%x)%.(%x%x%x%x%x%x)%.(%d%d?%d?%d?%d?%d?%d?)%.", at)
    if not a then break end
    len = tonumber(len)
    local body = s:sub(b + 1, b + len + math.floor(len / 20) + 200):gsub("%s+", ""):sub(1, len)
    found[#found + 1] = { pid = pid:lower(), sum = sum:lower(), len = len, body = body }
    at = b + 1
  end
  return found
end
-- Reads the code or codes in a piece of text into this copy, as data from the install that made them. Returns
-- true when at least one code looks right and the work has started, or nil and why not; done(result) or
-- done(nil, why) follows from the background.
function Sh.importCode(s, done)
  done = done or function() end
  if type(s) ~= "string" then return nil, "there is no code" end
  if #s > CODE_MAX then return nil, "that is too long to be a guide data code" end
  local d = shareDB()
  if not d then return nil, "the guide hasn't loaded yet" end
  local good, why = {}, "that isn't a guide data code (one starts with JLG1.)"
  for _, c in ipairs(Sh.findCodes(s)) do
    if c.pid == d.pid then why = "that is your own code"
    elseif #c.body < c.len or c.body:find("[^%w%-_]") then why = "the code is cut short or damaged: copy all of it and try again"
    else good[#good + 1] = c end
  end
  if #good == 0 then return nil, why end
  background("share:import", function()
    local yield = ns.Engine and ns.Engine.yield
    local read, merged, bad, damaged, pids = 0, 0, 0, 0, {}
    for _, c in ipairs(good) do
      local payload = Sh.unpackText(c.body, 2000000, yield)
      local first, ok, v = true, payload ~= nil and string.format("%06x", hash(payload)) == c.sum, nil
      for line in (ok and payload or ""):gmatch("[^\n]+") do
        if first then
          first = false
          local h = Sh.decode(line)
          if not h or h[1] ~= "JLG" or h[4] ~= c.pid then ok = false; break end
          v = h[3]
        else
          read = read + 1
          if read > CODE_LINES then break end
          local f = Sh.decode(line)
          local r = f and Sh.parse(f, true)
          if r then
            if Sh.merge(r, c.pid, v) then merged = merged + 1; pids[c.pid] = true end
          else
            bad = bad + 1
          end
          if yield then yield() end
        end
      end
      if not ok then damaged = damaged + 1 end
    end
    if damaged == #good then done(nil, "the code is damaged: copy all of it and try again"); return end
    if merged > 0 then
      for pid in pairs(pids) do d.peers[pid] = true end
      d.imported = (d.imported or 0) + 1
      ns.fire("CE_NAV") -- spots the route shows may have changed
    end
    done({ lines = read, merged = merged, rejected = bad, codes = #good - damaged, damaged = damaged, pid = good[1].pid })
  end)
  return true
end

-- ---------- status ----------
-- how many other players' data we hold (the tracker's line; Sh.stats walks everything, this doesn't)
function Sh.players()
  local d, n = shareDB(), 0
  for _ in pairs(d and d.peers or {}) do n = n + 1 end
  return n
end
function Sh.stats()
  local d = shareDB() or { peers = {}, sent = 0, received = 0 }
  local c = collected()
  local fromOthers, n = 0, 0
  for _, e in pairs(c and c.quests or {}) do if e.from and next(e.from) then fromOthers = fromOthers + 1 end end
  for _ in pairs(d.peers) do n = n + 1 end
  -- travel and loot data received from others
  local zones, nodes, docks, drops = 0, 0, 0, 0
  if c then
    zones = count(c.rzones or {})
    for _, nd in pairs(taxiNodes(c)) do if nd.shared then nodes = nodes + 1 end end
    docks = count(c.rdocks or {})
    for _, list in pairs(c.loot or {}) do for _, e in pairs(list) do if e.r and next(e.r) then drops = drops + 1 end end end
  end
  return { quests = Sh.questCount(), fromOthers = fromOthers, players = n, sent = d.sent, received = d.received, pending = Sh.pending(),
    zones = zones, nodes = nodes, docks = docks, drops = drops,
    pings = d.pings or 0, met = d.met or 0, homePings = d.homePings or 0, home = #Sh.homeNames() }
end

-- ---------- consent ----------
function Sh.set(on)
  local s = S()
  s.share, s.shareAsked = on and true or false, true
  if on then
    ns.after(1, Sh.broadcast)
    ns.after(5, function() Sh.callHome() end)
  else Sh.stop() end
end
local function ask()
  local s = S()
  if s.shareAsked or s.share ~= nil then return end
  local text = "Jartin's Leveling Guide can share the quest data it collects (quest givers, turn-ins, levels, "
    .. "objective spots, flight masters, flight path and dock spots, zone map placement and items seen dropping "
    .. "in dungeons) with other players who also run the guide (your group, your guild, players you target "
    .. "or mouse over, and the guide's author when online), and receive theirs. "
    .. "No character names, chat, gear, known flight paths or location history are shared.\n\nShare quest data?"
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs.JLG_SHARE_ASK = { text = text, button1 = YES or "Yes", button2 = NO or "No",
      OnAccept = function() Sh.set(true); ns.print("quest data sharing is on. Change it any time in /jlg options.") end,
      OnCancel = function(_, _, reason)
        if reason == "clicked" then Sh.set(false); ns.print("quest data sharing is off. Change it any time in /jlg options.") end
      end,
      timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3 }
    StaticPopup_Show("JLG_SHARE_ASK")
  else
    ns.print("Share collected quest data with group and guild members running the guide? Type /jlg share on or /jlg share off.")
  end
end
function Sh.slash(arg)
  if arg == "export" or arg == "import" then
    if ns.DataCode then ns.DataCode.show(arg) end
  elseif arg == "on" then Sh.set(true); ns.print("quest data sharing is on.")
  elseif arg == "off" then Sh.set(false); ns.print("quest data sharing is off.")
  elseif arg == "forget" then
    local n = Sh.forget()
    ns.print("dropped what other players' copies told yours (" .. n .. (n == 1 and " quest" or " quests") .. "). What you saw yourself is untouched."
      .. (Sh.enabled() and " Sharing is on, so new data comes in as you meet others." or ""))
  elseif Sh.enabled() then Sh.broadcast(); ns.print("asked group and guild for quest data.")
  else ns.print("quest data sharing is off. Type /jlg share on to turn it on.") end
end

-- ---------- events ----------
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, PREFIX) end
ns.on("CHAT_MSG_ADDON", function(prefix, msg, chan, sender) Sh.receive(prefix, msg, chan, sender) end)

local entered = false
ns.on("PLAYER_ENTERING_WORLD", function()
  if entered then return end
  entered = true
  shareDB()
  ns.after(6, ask)
  ns.after(20, Sh.broadcast)
  -- one whisper to ourselves: if it comes back, addon whispers work on this server (saved as api.shareLoop)
  ns.after(30, function()
    local api = ns.db and ns.db.api
    local me = UnitName and plain((UnitName("player")))
    if Sh.enabled() and api and api.shareLoop ~= "ok" and type(me) == "string" then
      api.shareLoop = "sent"
      Sh.queue(LOOP, "WHISPER", me)
    end
  end)
  ns.after(HOME_FIRST, homeLoop)
  ns.after(90, Sh.stageLater)
end)
local groupPending, lastGroupHello = false, -1000
local function groupChanged()
  if groupPending then return end
  groupPending = true
  ns.after(10, function()
    groupPending = false
    if not Sh.enabled() or GetTime() - lastGroupHello < 120 then return end
    lastGroupHello = GetTime()
    if inRaid() then Sh.hello("RAID") elseif inParty() then Sh.hello("PARTY") end
  end)
end
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE" }) do ns.on(e, groupChanged) end
ns.on("PLAYER_LOGOUT", function() Sh.stageAtSave() end)
ns.on("PLAYER_TARGET_CHANGED", function() Sh.sight("target") end)
ns.on("UPDATE_MOUSEOVER_UNIT", function() Sh.sight("mouseover") end)
