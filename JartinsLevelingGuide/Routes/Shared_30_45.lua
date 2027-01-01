-- Arcs both factions share, levels 30-45: the centaur clans and the coast of Desolace, the Wyrmbog camp in
-- Data: ForeverDB.net (https://foreverdb.net), under GPL-3.0 with its attribution term: see NOTICE.txt.
-- Dustwallow Marsh, and Powderfuse Port in the Riverglades. Each is a function returning a fresh table.
-- Givers, turn-ins, levels and spots are copied from ForeverDB.net quest pages (seen by Forever players) by
-- tools/foreverdb/routegen.py; the advice in the step texts is from the wowforeverinfo.com zone guides.
-- Data from ForeverDB.net. Story intros are original summaries, light on spoilers.
local _, ns = ...
ns.Shared = ns.Shared or {}
local function S(a, q, npc, zone, x, y, extra)
  local st = { a = a, q = q, npc = npc, zone = zone, x = x, y = y }
  if extra then for k, v in pairs(extra) do st[k] = v end end
  return st
end
local M = {}
ns.Shared.mid = M

function M.gelkis()
  return {
    title = "The Gelkis Clan", zone = "Desolace", lvl = "33-37", side = true,
    story = "The Gelkis centaur hold the south-west of Desolace and hate the Magram more than they hate outsiders. Uthek the Wise will talk to anyone who has spilled the right blood, and what he asks for first is whatever his rivals have.",
    steps = {
      S("accept", "Strange Alliance", "Captain Pentigast", "Desolace", 66.7, 11.0, { id = 1382, lvl = 35, text = "Pick one centaur clan and stay with it, the Gelkis here or the Magram in the east: what pleases the one angers the other (right-click the Side line to skip a chapter). You can hand it in once the clan is Friendly with you: kill Kolkar centaurs, or the other clan's.", faction = "Alliance" }),
      S("accept", "Gelkis Alliance", "Gurda Wildmane", "Desolace", 56.3, 59.6, { id = 1368, lvl = 33, text = "Pick one centaur clan and stay with it, the Gelkis here or the Magram in the east: what pleases the one angers the other (right-click the Side line to skip a chapter). You can hand it in once the clan is Friendly with you: kill Kolkar centaurs, or the other clan's.", faction = "Horde" }),
      S("do", "Strange Alliance", nil, "Desolace", 68.7, 83.0, { id = 1382, lvl = 35, text = "The Magram hold the south-east: every one of them you kill wins the Gelkis over. Go on until the Gelkis are Friendly.", faction = "Alliance" }),
      S("do", "Gelkis Alliance", nil, "Desolace", 65.7, 70.6, { id = 1368, lvl = 33, text = "The Magram hold the south-east: every one of them you kill wins the Gelkis over. Go on until the Gelkis are Friendly.", faction = "Horde" }),
      S("turnin", "Strange Alliance", "Uthek the Wise", "Desolace", 36.3, 79.2, { id = 1382, lvl = 35, faction = "Alliance" }),
      S("turnin", "Gelkis Alliance", "Uthek the Wise", "Desolace", 36.3, 79.2, { id = 1368, lvl = 33, faction = "Horde" }),
      S("accept", "Raid on the Kolkar", "Uthek the Wise", "Desolace", 36.3, 79.2, { id = 1384, lvl = 32, faction = "Alliance" }),
      S("do", "Raid on the Kolkar", nil, "Desolace", 69.3, 49.0, { id = 1384, lvl = 32, text = "10 Crude Charms from the Kolkar in the east.", faction = "Alliance" }),
      S("turnin", "Raid on the Kolkar", "Uthek the Wise", "Desolace", 36.3, 79.2, { id = 1384, lvl = 32, faction = "Alliance" }),
      S("accept", "Stealing Supplies", "Uthek the Wise", "Desolace", 36.3, 79.2, { id = 1370, lvl = 35 }),
      S("do", "Stealing Supplies", nil, "Desolace", 73.6, 72.8, { id = 1370, lvl = 35, text = "6 Crudely Dried Meat from the Magram village in the south-east." }),
      S("turnin", "Stealing Supplies", "Uthek the Wise", "Desolace", 36.3, 79.2, { id = 1370, lvl = 35 }),
      S("accept", "Ongeku", "Uthek the Wise", "Desolace", 36.3, 79.2, { id = 1373, lvl = 37, text = "A Draenethyst Shard from Ongeku, in the Swamp of Sorrows: a long trip, so carry it until you go there. Uthek's later quests follow it.", opt = true }),
      S("do", "Ongeku", nil, "Swamp of Sorrows", 62.0, 22.9, { id = 1373, lvl = 37, text = "Ongeku carries the shard.", opt = true }),
      S("turnin", "Ongeku", "Uthek the Wise", "Desolace", 36.3, 79.2, { id = 1373, lvl = 37, opt = true }),
    },
  }
end

function M.magram()
  return {
    title = "The Magram Clan", zone = "Desolace", lvl = "33-40", side = true,
    story = "The Magram centaur hold the south-east of Desolace and respect strength and little else. Warug will deal with outsiders who have proved themselves against his enemies, and his first errands are all aimed at the Gelkis.",
    steps = {
      S("accept", "Brutal Politics", "Captain Pentigast", "Desolace", 66.7, 10.9, { id = 1385, lvl = 35, text = "Pick one centaur clan and stay with it, the Magram here or the Gelkis in the west: what pleases the one angers the other (right-click the Side line to skip a chapter). You can hand it in once the clan is Friendly with you: kill Kolkar centaurs, or the other clan's.", faction = "Alliance" }),
      S("accept", "Magram Alliance", "Gurda Wildmane", "Desolace", 56.3, 59.6, { id = 1367, lvl = 33, text = "Pick one centaur clan and stay with it, the Magram here or the Gelkis in the west: what pleases the one angers the other (right-click the Side line to skip a chapter). You can hand it in once the clan is Friendly with you: kill Kolkar centaurs, or the other clan's.", faction = "Horde" }),
      S("do", "Brutal Politics", nil, "Desolace", 37.7, 85.4, { id = 1385, lvl = 35, text = "The Gelkis hold the south-west: every one of them you kill wins the Magram over. Go on until the Magram are Friendly.", faction = "Alliance" }),
      S("do", "Magram Alliance", nil, "Desolace", 38.4, 86.8, { id = 1367, lvl = 33, text = "The Gelkis hold the south-west: every one of them you kill wins the Magram over. Go on until the Magram are Friendly.", faction = "Horde" }),
      S("turnin", "Brutal Politics", "Warug", "Desolace", 75.0, 68.1, { id = 1385, lvl = 35, faction = "Alliance" }),
      S("turnin", "Magram Alliance", "Warug", "Desolace", 75.0, 68.1, { id = 1367, lvl = 33, faction = "Horde" }),
      S("accept", "Assault on the Kolkar", "Warug", "Desolace", 75.0, 68.1, { id = 1386, lvl = 32, faction = "Alliance" }),
      S("do", "Assault on the Kolkar", nil, "Desolace", 68.8, 51.4, { id = 1386, lvl = 32, text = "Kolkar in the east; the counts are in your quest log.", faction = "Alliance" }),
      S("turnin", "Assault on the Kolkar", "Warug", "Desolace", 75.0, 68.1, { id = 1386, lvl = 32, faction = "Alliance" }),
      S("accept", "Broken Tears", "Warug", "Desolace", 75.0, 68.1, { id = 1369, lvl = 33 }),
      S("do", "Broken Tears", nil, "Desolace", 38.4, 93.3, { id = 1369, lvl = 33, text = "3 Broken Tears from the Gelkis village in the south-west." }),
      S("turnin", "Broken Tears", "Warug", "Desolace", 75.0, 68.1, { id = 1369, lvl = 33 }),
      S("accept", "Gizmo for Warug", "Warug", "Desolace", 75.0, 68.1, { id = 1371, lvl = 35, opt = true, after = "Broken Tears", afterId = 1369 }),
      S("do", "Gizmo for Warug", nil, "Desolace", nil, nil, { id = 1371, lvl = 35, nowhere = true, text = "An Advanced Target Dummy, which engineers make.", opt = true, after = "Broken Tears", afterId = 1369 }),
      S("turnin", "Gizmo for Warug", "Warug", "Desolace", 74.9, 68.1, { id = 1371, lvl = 35, opt = true, after = "Broken Tears", afterId = 1369 }),
      S("accept", "A Conqueror's Crown", "Warug", "Desolace", 75.0, 68.1, { id = 92743, lvl = 40, text = "New in Forever. Forever players found the Conqueror's Helm far away, in the Badlands, so carry this until you go there. It also needs the Magram Friendly." }),
      S("do", "A Conqueror's Crown", nil, "Badlands", 57.1, 40.1, { id = 92743, lvl = 40, text = "The Conqueror's Helm (around 57.1, 40.1 in the Badlands)." }),
      S("turnin", "A Conqueror's Crown", "Warug", "Desolace", 75.0, 68.1, { id = 92743, lvl = 40 }),
    },
  }
end

function M.deadCoast()
  return {
    title = "The Dead Coast", zone = "Desolace", lvl = "36-39",
    story = "Not everything in Desolace is at war. A trader pays for kodo bones, a traveller needs walking back to camp, a scholar at the tower of Ethel Rethor wants a book the naga keep, and a drowned captain's log promises treasure to whoever finds his keys.",
    steps = {
      S("accept", "Bone Collector", "Bibbly F'utzbuckle", "Desolace", 62.3, 38.9, { id = 5501, lvl = 39 }),
      S("do", "Bone Collector", nil, "Desolace", 46.3, 61.4, { id = 5501, lvl = 39, text = "10 Kodo Bones in the Kodo Graveyard." }),
      S("turnin", "Bone Collector", "Bibbly F'utzbuckle", "Desolace", 62.3, 38.9, { id = 5501, lvl = 39 }),
      S("accept", "Get Me Out of Here!", "Melizza Brimbuzzle", "Desolace", 33.9, 53.6, { id = 6132, lvl = 39, text = "An escort to Hornizz Brimbuzzle, at the edge of the Kodo Graveyard.", opt = true }),
      S("turnin", "Get Me Out of Here!", "Hornizz Brimbuzzle", "Desolace", 47.8, 61.8, { id = 6132, lvl = 39, opt = true }),
      S("accept", "Ghost-o-plasm Round Up", "Hornizz Brimbuzzle", "Desolace", 47.9, 61.8, { id = 6134, lvl = 39 }),
      S("do", "Ghost-o-plasm Round Up", nil, "Shen'dralas", 34.0, 27.8, { id = 6134, lvl = 39, text = "8 Ghost-o-plasms from the Magrami Spectres in the far south. The game counts the place as Shen'dralas." }),
      S("turnin", "Ghost-o-plasm Round Up", "Hornizz Brimbuzzle", "Desolace", 47.9, 61.8, { id = 6134, lvl = 39 }),
      S("accept", "Gizelton Caravan", "Rigger Gizelton", "Desolace", 45.4, 75.3, { id = 5943, lvl = 38, text = "A caravan escort through Mannoroc Coven. He walks with the caravan, so look along its road, and bring help.", opt = true }),
      S("do", "Gizelton Caravan", nil, "Desolace", 45.4, 75.3, { id = 5943, lvl = 38, text = "Walk with the caravan through Mannoroc Coven.", opt = true }),
      S("turnin", "Gizelton Caravan", "Smeed Scrabblescrew", "Desolace", 60.8, 61.9, { id = 5943, lvl = 38, opt = true }),
      S("accept", "Book of the Ancients", "Azore Aldamort", "Desolace", 38.9, 27.2, { id = 6027, lvl = 38, text = "Azore offers it after Sceptre of Light." }),
      S("accept", "Claim Rackmore's Treasure!", nil, "Desolace", 36.1, 30.4, { id = 6161, lvl = 36, text = "Rackmore's Log, on a small barrel on the shore, starts it." }),
      S("do", "Claim Rackmore's Treasure!", nil, "Desolace", 31.7, 33.4, { id = 6161, lvl = 36, text = "Rackmore's Silver Key drops from the Drysnap crabs on the coast (around 31.4, 28.2), the Golden Key from the Slitherblade naga in the north-west (around 28.1, 10.9)." }),
      S("do", "Book of the Ancients", nil, "Desolace", 27.9, 6.0, { id = 6027, lvl = 38, text = "Click the serpent statue on the north-west coast to call Lord Kragaru (level 38), and loot the book. Clear the naga around it first." }),
      S("turnin", "Claim Rackmore's Treasure!", "Rackmore's Chest", "Desolace", 30.0, 8.8, { id = 6161, lvl = 36, text = "The chest lies on the ground." }),
      S("turnin", "Book of the Ancients", "Azore Aldamort", "Desolace", 38.9, 27.2, { id = 6027, lvl = 38 }),
    },
  }
end

function M.marauders()
  return {
    title = "The Marauders' Loot", zone = "Desolace", lvl = "40", side = true, near = true,
    story = "Somebody emptied a camp in the middle of Desolace and left the fire to go out by itself. Bibbly hears about everything that is bought and sold on that road, and one of the marauders has already found a harbour to spend her share in.",
    steps = {
      S("accept", "Highway Robbery", "Extinguished Campfire", "Desolace", 47.5, 54.6, { id = 79229, lvl = 40, text = "New in Forever. The cold campfire in the plundered camp starts it." }),
      S("turnin", "Highway Robbery", "Bibbly F'utzbuckle", "Desolace", 62.3, 38.9, { id = 79229, lvl = 40 }),
      S("accept", "On the Lam", "Bibbly F'utzbuckle", "Desolace", 62.3, 38.9, { id = 79235, lvl = 40 }),
      S("turnin", "On the Lam", "Tokal", "Stranglethorn Vale", 27.0, 77.3, { id = 79235, lvl = 40, text = "In Booty Bay." }),
      S("accept", "Cherry for Your Thoughts?", "Tokal", "Stranglethorn Vale", 27.0, 77.3, { id = 79236, lvl = 40 }),
      S("do", "Cherry for Your Thoughts?", nil, "Stranglethorn Vale", 27.0, 77.3, { id = 79236, lvl = 40, text = "A Cherry Grog. Nixxrax Fillamug sells it, right beside Tokal." }),
      S("turnin", "Cherry for Your Thoughts?", "Tokal", "Stranglethorn Vale", 27.0, 77.3, { id = 79236, lvl = 40 }),
      S("accept", "No Honor Among Thieves", "Tokal", "Stranglethorn Vale", 27.0, 77.3, { id = 79242, lvl = 40 }),
      S("do", "No Honor Among Thieves", nil, "Arathi Highlands", 93.8, 71.4, { id = 79242, lvl = 40, text = "Find Illari Duskfeather on the coast in the far east of Arathi (around 94, 71)." }),
      S("turnin", "No Honor Among Thieves", "Illari's Loot Cache", "Arathi Highlands", 94.0, 69.5, { id = 79242, lvl = 40, text = "The cache is a little north of her." }),
    },
  }
end

function M.desertSkies()
  return {
    title = "Terror of the Desert Skies", zone = "Badlands", lvl = "40", side = true, near = true,
    story = "Somebody among the troggs and ogres of the Badlands has tried to draw what circles over them. It is a clumsy picture of something very large, and Hemet Nesingwary would pay to know where it was made.",
    steps = {
      S("accept", "Terror of the Desert Skies", nil, "Badlands", 50.3, 66.8, { id = 78823, lvl = 40, drop = "Primitive Drawing", dropId = 211269, from = "Stonevault Bonesnapper;Dustbelcher Ogre;Stonevault Shaman;Dustbelcher Brute", pct = 44.1, opens = true }),
      S("turnin", "Terror of the Desert Skies", "Hemet Nesingwary", "Stranglethorn Vale", 35.7, 10.8, { id = 78823, lvl = 40 }),
      S("accept", "Terror of the Desert Skies", "Hemet Nesingwary", "Stranglethorn Vale", 35.7, 10.8, { id = 78830, lvl = 40, after = "Terror of the Desert Skies", afterId = 78823 }),
      S("do", "Terror of the Desert Skies", nil, "Badlands", 22.5, 67.6, { id = 78830, lvl = 40, text = "A Crimson Trophy Quill from Gharrik, in the west of the Badlands (22.5, 67.6).", after = "Terror of the Desert Skies", afterId = 78823 }),
      S("turnin", "Terror of the Desert Skies", "Hemet Nesingwary", "Stranglethorn Vale", 35.7, 10.8, { id = 78830, lvl = 40, after = "Terror of the Desert Skies", afterId = 78823 }),
    },
  }
end

function M.wyrmbog()
  return {
    title = "The Edge of the Wyrmbog", zone = "Dustwallow Marsh", lvl = "42-44",
    story = "Two fortune-seekers have set up camp at the edge of the Wyrmbog, where the black dragons nest. They want plants, shed scales and fewer whelps, and they would rather not fetch any of it themselves.",
    steps = {
      S("accept", "Active Ingredient", "Gizzix Grimegurgle", "Dustwallow Marsh", 40.9, 75.7, { id = 98231, lvl = 44, text = "New in Forever." }),
      S("accept", "Dragon Scales, Post Burnt Tails", "Drazzit Dripvalve", "Dustwallow Marsh", 41.0, 75.7, { id = 98215, lvl = 44, text = "New in Forever." }),
      S("do", "Active Ingredient", nil, "Dustwallow Marsh", 44.6, 72.0, { id = 98231, lvl = 44, text = "10 Wyrmtail." }),
      S("do", "Dragon Scales, Post Burnt Tails", nil, "Dustwallow Marsh", 41.7, 75.3, { id = 98215, lvl = 44, text = "20 Shed Dark Dragonscales." }),
      S("turnin", "Active Ingredient", "Gizzix Grimegurgle", "Dustwallow Marsh", 40.9, 75.7, { id = 98231, lvl = 44 }),
      S("turnin", "Dragon Scales, Post Burnt Tails", "Drazzit Dripvalve", "Dustwallow Marsh", 41.0, 75.8, { id = 98215, lvl = 44 }),
      S("accept", "Whelps are the Worst!", "Drazzit Dripvalve", "Dustwallow Marsh", 41.0, 75.7, { id = 98205, lvl = 44 }),
      S("do", "Whelps are the Worst!", nil, "Dustwallow Marsh", 42.3, 71.1, { id = 98205, lvl = 44, text = "8 Searing Hatchlings and 8 Searing Whelps." }),
      S("turnin", "Whelps are the Worst!", "Drazzit Dripvalve", "Dustwallow Marsh", 40.9, 75.8, { id = 98205, lvl = 44 }),
    },
  }
end

function M.powderfuse1()
  return {
    title = "Powderfuse Port", zone = "Riverglades", lvl = "38-41",
    story = "Powderfuse Port is a goblin town on the east coast, where the ship from Tanaris docks and both factions are welcome as long as they pay. Its wharfmaster has a murloc problem, an inventor wants marsh gas, and everyone there seems to know a goblin named Friz.",
    steps = {
      -- ("There is no flight path in Powderfuse Port", the owner, 2026-12-29: the client's table has two flight points here, but no flight to or from them)
      S("go", nil, "Innkeeper Zizplink", "Riverglades", 78.8, 54.0, { text = "Powderfuse Port: an inn, a bank (76.7, 54.2) and a ship to Tanaris, but no flight path. Powderfuse Bruisers guard the town, so it is safe ground for both factions." }),
      S("turnin", "Lost Shipping Crate", "Friz Frazzlespark", "Riverglades", 77.1, 52.9, { id = 94895, lvl = 38, leadIn = true, faction = "Horde" }),
      S("turnin", "The Goblin Trader", "Friz Frazzlespark", "Riverglades", 77.1, 52.9, { id = 93976, lvl = 36, faction = "Horde" }),
      S("accept", "Frazzlespark's Crate", "Friz Frazzlespark", "Riverglades", 77.1, 52.9, { id = 95062, lvl = 36, min = 36, faction = "Horde" }),
      S("accept", "A Taste of the Sea", "Fimbo Greasemitz", "Riverglades", 79.0, 54.2, { id = 95121, lvl = 40, faction = "Horde" }),
      S("accept", "Not My Circus", "Jasper Geartoggle", "Riverglades", 76.0, 52.6, { id = 95982, lvl = 38, opt = true }),
      S("accept", "Gaseous Gold", "Sleebo Fizzlespout", "Riverglades", 68.2, 48.6, { id = 96063, lvl = 38 }),
      S("accept", "WANTED: Old Rot-Chum", nil, "Riverglades", 78.5, 54.0, { id = 95120, lvl = 42, text = "The WANTED! board in the port starts it." }),
      S("do", "A Taste of the Sea", nil, "Riverglades", 74.8, 66.2, { id = 95121, lvl = 40, text = "12 Saltwater Murloc Eyes from the murlocs on the coast north of Farholde (around 65-68, 74-78) and 6 Sand Crawler Meat from the crawlers on the coasts." }),
      S("do", "WANTED: Old Rot-Chum", nil, "Riverglades", 78.3, 71.7, { id = 95120, lvl = 42, text = "Rot-Covered Harpoon." }),
      S("turnin", "WANTED: Old Rot-Chum", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95120, lvl = 42 }),
      S("accept", "Saltwater Savages", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95118, lvl = 41 }),
      S("do", "Saltwater Savages", nil, "Riverglades", 74.2, 65.8, { id = 95118, lvl = 41, text = "South of the port (around 74.2, 65.8). The targets are in your quest log." }),
      S("turnin", "Saltwater Savages", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95118, lvl = 41 }),
      S("turnin", "A Taste of the Sea", "Fimbo Greasemitz", "Riverglades", 79.0, 54.2, { id = 95121, lvl = 40 }),
      S("do", "Gaseous Gold", nil, "Riverglades", 64.3, 56.7, { id = 96063, lvl = 38, text = "Marsh Gas Vial (8)." }),
      S("turnin", "Gaseous Gold", "Sleebo Fizzlespout", "Riverglades", 68.1, 48.6, { id = 96063, lvl = 38 }),
      S("accept", "Rock 'em and Sock 'em", "Sleebo Fizzlespout", "Riverglades", 68.1, 48.6, { id = 96067, lvl = 40 }),
      S("do", "Rock 'em and Sock 'em", nil, "Riverglades", 68.1, 48.6, { id = 96067, lvl = 40, text = "Fight G45-B4G in a stress test of Sleebo's engine." }),
      S("turnin", "Rock 'em and Sock 'em", "Sleebo Fizzlespout", "Riverglades", 68.1, 48.7, { id = 96067, lvl = 40 }),
      S("do", "Not My Circus", nil, "Riverglades", nil, nil, { id = 95982, lvl = 38, nowhere = true, text = "10 Briny Seafood Stews, which cooks make.", opt = true }),
      S("turnin", "Not My Circus", "Jasper Geartoggle", "Riverglades", 76.0, 52.6, { id = 95982, lvl = 38, opt = true }),
      S("turnin", "Frazzlespark's Crate", "Krom'rosh", "Riverglades", 59.4, 45.7, { id = 95062, lvl = 36, faction = "Horde" }),
    },
  }
end

function M.powderfuse2()
  return {
    title = "Pirates of Eastwind Shore", zone = "Riverglades", lvl = "42-45",
    story = "North of the port, the Eastsea pirates have beached their ships and started to build. Wharfmaster Whizzbuzz wants them gone, their powder with them and their admiral most of all, and something large has been seen in the water to the south.",
    steps = {
      S("accept", "WANTED: Trapclaw", nil, "Riverglades", 78.5, 54.0, { id = 95254, lvl = 42, text = "The WANTED! board in the port starts it." }),
      S("do", "WANTED: Trapclaw", nil, "Riverglades", 82, 53.7, { id = 95254, lvl = 42, text = "Trapclaw (42) is in the water by the port." }),
      S("turnin", "WANTED: Trapclaw", "Fimbo Greasemitz", "Riverglades", 79.0, 54.2, { id = 95254, lvl = 42 }),
      S("accept", "Terrors From the Deep", nil, "Riverglades", 72.3, 61.9, { id = 95260, lvl = 42, text = "The Painted Hide on the shore south of the port starts it." }),
      S("turnin", "Terrors From the Deep", "Argo Brinewhistle", "Riverglades", 79.9, 52.5, { id = 95260, lvl = 42 }),
      S("accept", "It Takes Guts", "Argo Brinewhistle", "Riverglades", 79.9, 52.5, { id = 95261, lvl = 42 }),
      S("do", "It Takes Guts", nil, "Riverglades", 75.5, 27.2, { id = 95261, lvl = 42, text = "15 Beast Entrails from Mature Paletusks, Sand and Shore Crawlers and Twilight Worgs, and 8 Rotflesh Mushrooms (around 75.5, 27.2)." }),
      S("turnin", "It Takes Guts", "Argo Brinewhistle", "Riverglades", 79.9, 52.5, { id = 95261, lvl = 42 }),
      S("accept", "The Monster Surfaces", "Argo Brinewhistle", "Riverglades", 79.9, 52.5, { id = 95267, lvl = 42 }),
      S("do", "The Monster Surfaces", nil, "Riverglades", 74.4, 72.4, { id = 95267, lvl = 42, text = "Sea Monster's Head." }),
      S("turnin", "The Monster Surfaces", "Argo Brinewhistle", "Riverglades", 79.9, 52.5, { id = 95267, lvl = 42 }),
      S("accept", "Smuggler's Paradise", "Friz Frazzlespark", "Riverglades", 77.1, 52.9, { id = 95288, lvl = 43, text = "Friz offers it after The Goblin Trader (Horde) or A Few Furs for Friz (Alliance)." }),
      S("accept", "Unfriendly Competition", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95119, lvl = 43 }),
      S("do", "Smuggler's Paradise", nil, "Riverglades", 85.7, 36.6, { id = 95288, lvl = 43, text = "8 Smuggled Goods from the Eastsea Buccaneers and Musketeers on Eastwind Shore (around 81-89, 29-45)." }),
      S("do", "Unfriendly Competition", nil, "Riverglades", 86.4, 38.1, { id = 95119, lvl = 43, text = "The pirates on Eastwind Shore. The targets are in your quest log." }),
      S("turnin", "Smuggler's Paradise", "Friz Frazzlespark", "Riverglades", 77.2, 52.9, { id = 95288, lvl = 43 }),
      S("turnin", "Unfriendly Competition", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95119, lvl = 43 }),
      S("accept", "Smuggler's Special", "Friz Frazzlespark", "Riverglades", 77.2, 52.9, { id = 95293, lvl = 42 }),
      S("turnin", "Smuggler's Special", "Captain Bentcoin", "Riverglades", 91.2, 39.7, { id = 95293, lvl = 42 }),
      S("accept", "Smuggler's Bargain", "Captain Haynes", "Riverglades", 91.2, 39.8, { id = 95294, lvl = 42 }),
      S("turnin", "Smuggler's Bargain", "Friz Frazzlespark", "Riverglades", 77.2, 52.9, { id = 95294, lvl = 42 }),
      S("accept", "A Blast Ye Scurvy Dogs!", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95123, lvl = 44 }),
      S("accept", "Unchecked Expansion", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95122, lvl = 44 }),
      S("do", "A Blast Ye Scurvy Dogs!", nil, "Riverglades", 77.6, 33.8, { id = 95123, lvl = 44, text = "Eastsea Powder Keg (5)." }),
      S("do", "Unchecked Expansion", nil, "Riverglades", 77.7, 33.6, { id = 95122, lvl = 44, text = "The pirate camp (around 77.7, 33.6). The targets are in your quest log." }),
      S("turnin", "A Blast Ye Scurvy Dogs!", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95123, lvl = 44 }),
      S("turnin", "Unchecked Expansion", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95122, lvl = 44 }),
      S("accept", "See Ya, Scallywags!", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95165, lvl = 44 }),
      S("accept", "Admiral Lamora", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95124, lvl = 45 }),
      S("do", "See Ya, Scallywags!", nil, "Riverglades", nil, nil, { id = 95165, lvl = 44, text = "First Ship Charge planted, Second Ship Charge planted, Third Ship Charge planted." }),
      S("do", "Admiral Lamora", nil, "Riverglades", 90.7, 29.6, { id = 95124, lvl = 45, text = "Admiral Lamora slain, Lamora's Loot." }),
      S("turnin", "See Ya, Scallywags!", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95165, lvl = 44 }),
      S("turnin", "Admiral Lamora", "Wharfmaster Whizzbuzz", "Riverglades", 79.4, 52.7, { id = 95124, lvl = 45 }),
      S("accept", "I Know a Guy", "Friz Frazzlespark", "Riverglades", 77.2, 52.9, { id = 95295, lvl = 40, text = "The first of Friz's two long errands.", opt = true, after = "Smuggler's Bargain", afterId = 95294 }),
      S("turnin", "I Know a Guy", "Caravaneer Ruzzgot", "Stranglethorn Vale", 27.4, 74.1, { id = 95295, lvl = 40, opt = true }),
      S("accept", "Get the Goods", "Caravaneer Ruzzgot", "Stranglethorn Vale", 27.4, 74.1, { id = 95322, lvl = 40, opt = true, after = "I Know a Guy", afterId = 95295 }),
      S("do", "Get the Goods", nil, "Stranglethorn Vale", 29.9, 71.0, { id = 95322, lvl = 40, text = "Find the Bloodsail Trunk outside Booty Bay.", opt = true }),
      S("turnin", "Get the Goods", "Caravaneer Ruzzgot", "Stranglethorn Vale", 27.3, 74.1, { id = 95322, lvl = 40, opt = true }),
      S("accept", "We've Been Robbed!", "Caravaneer Ruzzgot", "Stranglethorn Vale", 27.3, 74.1, { id = 95325, lvl = 40, opt = true, after = "Get the Goods", afterId = 95322 }),
      S("turnin", "We've Been Robbed!", "Venture Co. Ledger", "Stranglethorn Vale", 42.7, 18.5, { id = 95325, lvl = 40, opt = true }),
      S("accept", "The Big Payback", "Venture Co. Ledger", "Stranglethorn Vale", 42.7, 18.5, { id = 95326, lvl = 39, opt = true, after = "We've Been Robbed!", afterId = 95325 }),
      S("do", "The Big Payback", nil, "Stranglethorn Vale", 43.6, 20.4, { id = 95326, lvl = 39, text = "The Venture Co. Agent has Ruzzgot's shipment.", opt = true }),
      S("turnin", "The Big Payback", "Caravaneer Ruzzgot", "Stranglethorn Vale", 27.4, 74.1, { id = 95326, lvl = 39, opt = true }),
      S("accept", "All's Well That Ends Well", "Caravaneer Ruzzgot", "Stranglethorn Vale", 27.4, 74.1, { id = 95327, lvl = 40, opt = true, after = "The Big Payback", afterId = 95326 }),
      S("turnin", "All's Well That Ends Well", "Friz Frazzlespark", "Riverglades", 77.1, 52.9, { id = 95327, lvl = 40, opt = true }),
      S("accept", "Shipping and Handling", "Friz Frazzlespark", "Riverglades", 77.2, 52.9, { id = 95296, lvl = 40, text = "The other long errand, by way of Tanaris.", opt = true, after = "Smuggler's Bargain", afterId = 95294 }),
      S("turnin", "Shipping and Handling", "Wharfmaster Steamfizzle", "Tanaris", 67.6, 23.1, { id = 95296, lvl = 40, opt = true }),
      S("accept", "Shipping and Handling", "Wharfmaster Steamfizzle", "Tanaris", 67.6, 23.1, { id = 95383, lvl = 40, opt = true, after = "Shipping and Handling", afterId = 95296 }),
      S("turnin", "Shipping and Handling", "Tazzik", "Tanaris", 67.4, 23.9, { id = 95383, lvl = 40, opt = true }),
      S("accept", "Coming to Collect", "Tazzik", "Tanaris", 67.4, 23.9, { id = 95312, lvl = 40, opt = true, after = "Shipping and Handling", afterId = 95383 }),
      S("turnin", "Coming to Collect", "Fizbuz Mithril", "Tanaris", 51.7, 27.8, { id = 95312, lvl = 40, opt = true }),
      S("accept", "Tazzik's Dues", "Fizbuz Mithril", "Tanaris", 51.7, 27.8, { id = 95321, lvl = 40, opt = true, after = "Coming to Collect", afterId = 95312 }),
      S("do", "Tazzik's Dues", nil, "Tanaris", 67.4, 24.0, { id = 95321, lvl = 40, text = "Have a word with Tazzik.", opt = true }),
      S("turnin", "Tazzik's Dues", "Tazzik", "Tanaris", 67.4, 23.9, { id = 95321, lvl = 40, opt = true }),
      S("accept", "Consolation Prize", "Tazzik", "Tanaris", 67.4, 23.9, { id = 95472, lvl = 40, opt = true, after = "Tazzik's Dues", afterId = 95321 }),
      S("turnin", "Consolation Prize", "Friz Frazzlespark", "Riverglades", 77.1, 52.9, { id = 95472, lvl = 40, opt = true }),
      S("accept", "From Port to Port", "Friz Frazzlespark", "Riverglades", 77.1, 52.9, { id = 95219, lvl = 41, min = 40, text = "A lead-in for Feralas. Hand it in when you get there.", opt = true, faction = "Alliance" }),
      S("accept", "Clear 'em Out", "Gelinda Coppergleam", "Riverglades", 30.2, 69.0, { id = 95792, lvl = 42, text = "In the south-west of the zone." }),
      S("accept", "Proof of Profit", "Gelinda Coppergleam", "Riverglades", 30.2, 69.0, { id = 95934, lvl = 42 }),
      S("do", "Clear 'em Out", nil, "Riverglades", 30.3, 69.5, { id = 95792, lvl = 42, text = "Cinderscale Whelp slain (8), Cinderscale Warrior slain (4)." }),
      S("do", "Proof of Profit", nil, "Riverglades", 30.2, 73.2, { id = 95934, lvl = 42, text = "Cubic Draconia." }),
      S("turnin", "Clear 'em Out", "Gelinda Coppergleam", "Riverglades", 30.2, 69.2, { id = 95792, lvl = 42 }),
      S("turnin", "Proof of Profit", "Gelinda Coppergleam", "Riverglades", 30.2, 69.2, { id = 95934, lvl = 42 }),
    },
  }
end
