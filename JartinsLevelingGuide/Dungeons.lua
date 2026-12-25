-- Dungeons.lua: every dungeon of the Forever client: its levels (its group finder's) and where its door is.
-- Data: ForeverDB.net (https://foreverdb.net), under GPL-3.0 with its attribution term: see NOTICE.txt.
-- Data from ForeverDB.net; The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold and Shaper's Terrace
-- from the wowforeverinfo.com guides. Its quests are in Routes/Dungeon_Quests.lua, which fills D.DUNGEON_QUEST
-- (quest id -> dungeon): those may be orange or red, unlike open-world quests.
-- A dungeon with faction = ... has its door inside that side's capital. id is the number the game has for its
-- instance: that tells which one you are in, whatever the client calls it, and drops are kept under it.
local _, ns = ...
local D = ns.Data

D.DUNGEONS = {
  { id = 389, name = "Ragefire Chasm", min = 13, max = 18, zone = "Orgrimmar", faction = "Horde" },
  { id = 3065, name = "The Hall of Thanes", min = 13, max = 20, zone = "Ironforge", faction = "Alliance" },
  { id = 2999, name = "Ruins of Lordaeron", min = 15, max = 22, zone = "Tirisfal Glades" },
  { id = 43, name = "Wailing Caverns", min = 15, max = 24, zone = "The Barrens" },
  { id = 36, name = "Deadmines", min = 17, max = 26, zone = "Westfall" },
  { id = 33, name = "Shadowfang Keep", min = 20, max = 30, zone = "Silverpine Forest" },
  { id = 48, name = "Blackfathom Deeps", min = 24, max = 32, zone = "Ashenvale" },
  { id = 34, name = "Stormwind Stockade", min = 24, max = 32, zone = "Elwynn Forest", faction = "Alliance" },
  { id = 2998, name = "Excavation Site: Wetlands", min = 26, max = 33, zone = "Wetlands" },
  { id = 2959, name = "City of Dalaran", min = 28, max = 35, zone = "Silverpine Forest" },
  { id = 90, name = "Gnomeregan", min = 29, max = 38, zone = "Dun Morogh" },
  { id = 47, name = "Razorfen Kraul", min = 29, max = 38, zone = "The Barrens" },
  { id = 189, name = "Scarlet Monastery", min = 30, max = 38, zone = "Tirisfal Glades" },
  { id = 2970, name = "The Drowned City", min = 36, max = 40, zone = "Stranglethorn Vale" },
  { id = 129, name = "Razorfen Downs", min = 37, max = 46, zone = "The Barrens" },
  { id = 3039, name = "Krol'dok Stronghold", min = 40, max = 45, zone = "Riverglades" },
  { id = 70, name = "Uldaman", min = 41, max = 51, zone = "Badlands" },
  { id = 209, name = "Zul'Farrak", min = 44, max = 54, zone = "Tanaris" },
  { id = 349, name = "Maraudon", min = 46, max = 55, zone = "Desolace" },
  { id = 2994, name = "Alcaz Prison", min = 48, max = 52, zone = "Dustwallow Marsh" },
  { id = 109, name = "Sunken Temple", min = 50, max = 60, zone = "Swamp of Sorrows" },
  { id = 230, name = "Blackrock Depths", min = 52, max = 60, zone = "Searing Gorge" },
  { id = 2974, name = "Blackmaw Hold", min = 54, max = 60, zone = "Azshara" },
  { id = 429, name = "Dire Maul", min = 54, max = 60, zone = "Feralas" },
  { id = 229, name = "Blackrock Spire", min = 55, max = 60, zone = "Burning Steppes" },
  { id = 289, name = "Scholomance", min = 58, max = 60, zone = "Western Plaguelands" },
  { id = 3001, name = "Shaper's Terrace", min = 58, max = 60, zone = "Un'Goro Crater" },
  { id = 329, name = "Stratholme", min = 58, max = 60, zone = "Eastern Plaguelands" },
}

-- quest id -> the dungeon it is done in, so the level rule can let it through (filled by N.addRoute)
D.DUNGEON_QUEST = {}
D.DUNGEON_BY_NAME, D.DUNGEON_BY_ID = {}, {}
for _, d in ipairs(D.DUNGEONS) do D.DUNGEON_BY_NAME[d.name], D.DUNGEON_BY_ID[d.id] = d, d end
-- other names a client may give the same place
for alias, name in pairs({ ["The Deadmines"] = "Deadmines", ["The Stockade"] = "Stormwind Stockade",
  ["The Temple of Atal'Hakkar"] = "Sunken Temple", ["Lower Blackrock Spire"] = "Blackrock Spire",
  ["Upper Blackrock Spire"] = "Blackrock Spire" }) do
  D.DUNGEON_BY_NAME[alias] = D.DUNGEON_BY_NAME[alias] or D.DUNGEON_BY_NAME[name]
end
