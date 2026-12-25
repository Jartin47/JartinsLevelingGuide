-- Data.lua: leveling guide content (Dwarf Enhancement Shaman, WoW Forever, build 1.60.1)
local _, ns = ...
local D = {}
ns.Data = D

-- The talents the in-game simulator (Sim.lua) knows: its key, the in-game name, the points of the row. The rows
-- were the guide's first Enhancement build; the builds players are offered are in TalentPaths.lua now.
D.TALENT_ORDER = {
  { "ts", "Thundering Strikes", 5 }, { "md", "Mental Dexterity", 3 }, { "ils", "Improved Lightning Shield", 2 },
  { "sf", "Shamanistic Focus", 1 }, { "ew", "Elemental Weapons", 3 }, { "ils", "Improved Lightning Shield", 1 },
  { "ss", "Stormstrike", 1 }, { "flurry", "Flurry", 4 }, { "iss", "Improved Stormstrike", 1 }, { "flurry", "Flurry", 1 },
  { "iss", "Improved Stormstrike", 1 }, { "mq", "Mental Quickness", 2 }, { "sw", "Spirit Weapons", 1 },
  { "mw", "Maelstrom Weapon", 4 }, { "farseer", "Rage of the Farseer", 1 }, { "mw", "Maelstrom Weapon", 1 },
  { "igw", "Improved Ghost Wolf", 2 }, { "conc", "Concussion", 5 }, { "edev", "Elemental Devastation", 3 },
  { "reverb", "Reverberation", 5 }, { "cof", "Call of Flame", 3 }, { "efocus", "Elemental Focus", 1 },
}
D.TALENT_KEY = {}
for _, row in ipairs(D.TALENT_ORDER) do D.TALENT_KEY[row[2]] = row[1] end

-- Dungeon route. min/max = when to run it.
D.ROUTE = {
  { min = 30, max = 33, name = "City of Dalaran", where = "Alterac Mountains sewers", why = "Defender of Dalaran; 4 quests at 3,950 XP" },
  { min = 34, max = 38, name = "Scarlet Monastery", where = "Tirisfal Glades", why = "Ravager (Herod); Bonebiter chain" },
  { min = 36, max = 40, name = "The Drowned City", where = "Off the Stranglethorn coast", why = "Saltseer's Helm; 8-10k XP quests" },
  { min = 38, max = 40, name = "Tempest ritual", where = "Thousand Needles steam pools", why = "Rage of the Storm (+6.7% DPS)" },
  { min = 40, max = 45, name = "Krol'dok Stronghold", where = "Riverglades", why = "Bigger Rock on Bigger Stick; ~61k quest XP" },
  { min = 42, max = 47, name = "Uldaman", where = "Badlands", why = "The Rockpounder (+4.1% DPS)" },
  { min = 45, max = 49, name = "Zul'Farrak", where = "Tanaris", why = "Vilebranch trinkets; ~42k quest XP" },
  { min = 48, max = 52, name = "Alcaz Prison", where = "Dustwallow Marsh", why = "11-14k XP quests" },
  { min = 50, max = 54, name = "Sunken Temple", where = "Swamp of Sorrows", why = "Class quest: Azurite Fists + Wildstaff + Water Spirit" },
  { min = 52, max = 58, name = "Blackrock Depths", where = "Blackrock Mountain", why = "XP, Hand of Justice" },
  { min = 54, max = 60, name = "Blackmaw Hold", where = "Northern Azshara", why = "Flameslash Crescent (+4.2% DPS); ~86k quest XP" },
  { min = 56, max = 60, name = "Lower Blackrock Spire", where = "Blackrock Mountain", why = "Pre-raid gear" },
  { min = 58, max = 60, name = "Shaper's Terrace", where = "Un'Goro Crater", why = "Endgame-ready gear" },
}

-- Quest checklist. title must match the in-game quest name; minLevel = when it can be picked up.
D.QUESTS = {
  { d = "City of Dalaran", title = "Power Overwhelming", where = "Andromath, Mage Quarter, Stormwind (49, 88)", minLevel = 28 },
  { d = "City of Dalaran", title = "A Green Sample", where = "Shylamiir, The Park, Stormwind (31, 63)", minLevel = 28 },
  { d = "City of Dalaran", title = "An Alarming Request", where = "Emissary Jacques, Southshore (48, 60)", minLevel = 28 },
  { d = "City of Dalaran", title = "Heart of Disruption", where = "Image of Archmage Modera (sewer gate)", minLevel = 28 },
  { d = "City of Dalaran", title = "Starving Arcane", where = "Image of Archmage Modera (sewer gate)", minLevel = 28 },
  { d = "Tempest ritual", title = "Call of Air", where = "Eldrun Stormbreaker, Ironforge", minLevel = 30 },
  { d = "Tempest ritual", title = "Elemental Aid", where = "Veyric Thunderhame, Arathi; loot note from Charlga (RFK)", minLevel = 30 },
  { d = "Tempest ritual", title = "Storm, Earth, and Fire", where = "5 of each Twisted Totem (Dustwallow, Desolace, Swamp, Badlands)", minLevel = 30 },
  { d = "Tempest ritual", title = "Heed My Call", where = "Rune circle, steam pools, Thousand Needles (group)", minLevel = 30 },
  { d = "Tempest ritual", title = "The Tempest's Weapons", where = "Bath'rah the Windwatcher, Alterac (80, 67)", minLevel = 30 },
  { d = "The Drowned City", title = "Take Two With Water", where = "Loremaster Dibbs, Southshore (51, 57)", minLevel = 30 },
  { d = "The Drowned City", title = "Magics of the Drowned City", where = "Loremaster Dibbs, Southshore (51, 57)", minLevel = 30 },
  { d = "The Drowned City", title = "Ancient Gurubashi Secrets", where = "Archmage Timear, City of Dalaran (Alterac Mountains 15.4, 74; the way in is at 20.2, 79)", minLevel = 34 },
  { d = "The Drowned City", title = "Shady Saltseers", where = "Krazek, Booty Bay (27, 77)", minLevel = 33 },
  { d = "The Drowned City", title = "The Saltseer Captain", where = "Krazek, Booty Bay (27, 77)", minLevel = 33 },
  { d = "Scarlet Monastery", title = "In the Name of the Light", where = "Raleigh, Southshore (chain from Brother Crowley, Stormwind)", minLevel = 34 },
  { d = "Scarlet Monastery", title = "Mythology of the Titans", where = "Hall of Explorers, Ironforge", minLevel = 34 },
  { d = "Krol'dok Stronghold", title = "Vengeance of the Highborne", where = "Ranath Nightstride, Dalaran (18, 66)", minLevel = 37 },
  { d = "Krol'dok Stronghold", title = "Bring Me His Head", where = "Farholde Keep chain, Riverglades", minLevel = 38 },
  { d = "Krol'dok Stronghold", title = "Twilight Mementos", where = "Sergeant Riftan, Twilight's Shroud", minLevel = 38 },
  { d = "Krol'dok Stronghold", title = "Tome of Twilight", where = "Ashe Amberhall, Farholde Keep", minLevel = 38 },
  { d = "Krol'dok Stronghold", title = "Eye of Mugg", where = "Riverglades (after Bring Me His Head)", minLevel = 38 },
  { d = "Krol'dok Stronghold", title = "Key Ingredients", where = "Alphonse Dumas, Farholde Keep (4 Thick Leather, 12 Iron Bar)", minLevel = 38 },
  { d = "Zul'Farrak", title = "Saving Sharpbeak", where = "Aerie Peak, Hinterlands", minLevel = 44 },
  { d = "Alcaz Prison", title = "The Dragon's Journal", where = "Archmage Lan'dalock, Dalaran (15, 74)", minLevel = 46 },
  { d = "Alcaz Prison", title = "Our Man in Theramore", where = "Mathias Shaw, Old Town, Stormwind (76, 60)", minLevel = 46 },
  { d = "Alcaz Prison", title = "A Bit of Wet Work", where = "Sully McCleary, Theramore Graveyard (63, 42)", minLevel = 46 },
  { d = "Blackmaw Hold", title = "Get to the Roots of It", where = "Mathrengyl Bearwalker, Darnassus", minLevel = 45 },
  { d = "Blackmaw Hold", title = "Claws That Rend, Tusks that Gore", where = "Ogtinc, Azshara (42, 43)", minLevel = 45 },
  { d = "Blackmaw Hold", title = "Blackmaw Magic", where = "Archmage Timear, Dalaran", minLevel = 52 },
  { d = "Blackmaw Hold", title = "The Twin Bears", where = "Lorekeeper Nok, Ursolan (needs Timbermaw Neutral)", minLevel = 52 },
  { d = "Blackmaw Hold", title = "Blackmaw Reclamation", where = "Gatekeeper Rageroar, Timbermaw Hold", minLevel = 52 },
  { d = "Shaper's Terrace", title = "Torn Field Journal", where = "Inside the dungeon, abandoned camp", minLevel = 55 },
}

-- Two-handers the simulator knows. Stats are bonuses on the weapon itself.
-- procPpm/procDirect/procDot = {dmg, every, duration} for weapon procs (rates are estimates).
D.WEAPONS = {
  { id = 279841, name = "Defender of Dalaran", level = 32, min = 82, max = 124, speed = 3.30, str = 9, agi = 9, src = "Quest: Heart of Disruption (City of Dalaran)" },
  { id = 271766, name = "Heavehammer", level = 31, min = 74, max = 110, speed = 3.30, ap = 32, src = "Quest: Prehistoric Prism" },
  { id = 6687, name = "Corpsemaker", level = 29, min = 88, max = 132, speed = 3.80, str = 15, src = "Overlord Ramtusk, Razorfen Kraul" },
  { id = 7717, name = "Ravager", level = 37, min = 104, max = 157, speed = 3.50, src = "Herod, Scarlet Monastery Armory" },
  { id = 280604, name = "Rage of the Storm", level = 38, min = 103, max = 154, speed = 3.60, str = 16, ssBonus = 10, src = "Shaman quest: The Tempest's Weapons" },
  { id = 6830, name = "Bonebiter", level = 40, min = 106, max = 159, speed = 3.40, str = 20, src = "Quest: In the Name of the Light" },
  { id = 279480, name = "Bigger Rock on Bigger Stick", level = 42, min = 112, max = 168, speed = 3.40, str = 14, procPpm = 1, procDot = { 14, 2, 20 }, procPhysical = true, src = "Quest: Eye of Mugg (Krol'dok)" },
  { id = 9413, name = "The Rockpounder", level = 44, min = 127, max = 190, speed = 3.70, str = 5, crit = 2.8, src = "Archaedas, Uldaman" },
  { id = 276732, name = "Alcaz Willcrusher", level = 47, min = 115, max = 173, speed = 3.20, str = 20, crit = 1, src = "Alcaz Prison" },
  { id = 13285, name = "The Blackrock Slicer", level = 53, min = 159, max = 239, speed = 4.00, procPpm = 1, procDirect = 100, procDot = { 13, 1, 10 }, src = "Spirestone Battle Lord, LBRS" },
  { id = 280056, name = "Flameslash Crescent", level = 54, min = 145, max = 219, speed = 3.60, str = 19, int = 8, hit = 1.5, crit = 1, src = "Impaan the Imprisoner, Blackmaw Hold" },
  { id = 19323, name = "The Unstoppable Force", level = 55, min = 153, max = 255, speed = 3.60, str = 18, crit = 2.8, src = "Alterac Valley, Exalted" },
  { id = 1263, name = "Brain Hacker", level = 55, min = 159, max = 238, speed = 3.50, crit = 1.4, procPpm = 1, procDirect = 250, procPhysical = true, src = "World drop (BoE)" },
  { id = 12784, name = "Arcanite Reaper", level = 58, min = 154, max = 256, speed = 3.80, ap = 62, src = "Blacksmithing (BoE)" },
  { id = 279260, name = "Forest Defender's Axe", level = 60, min = 162, max = 244, speed = 3.30, str = 18, sp = 28, src = "Blacksmithing" },
}
D.WEAPON_BY_ID = {}
for _, w in ipairs(D.WEAPONS) do D.WEAPON_BY_ID[w.id] = w end

-- Armor targets from the guide (stats read from the item when you have it).
D.ARMOR_TARGETS = {
  { id = 279930, slot = "Head", name = "Saltseer's Helm", level = 38, src = "The Drowned City quest" },
  { id = 10743, slot = "Head", name = "Drakefire Headguard", level = 50, src = "" },
  { id = 279850, slot = "Neck", name = "Curio-Adorned Necklace", level = 43, src = "Krol'dok quest chain" },
  { id = 279855, slot = "Back", name = "Torn Cultist Cloak", level = 43, src = "Tome of Twilight (Krol'dok)" },
  { id = 279891, slot = "Back", name = "Guidance of Ursoc", level = 52, src = "The Twin Bears (Blackmaw Hold)" },
  { id = 5739, slot = "Chest", name = "Barbaric Harness", level = 33, src = "Leatherworking BoE" },
  { id = 281303, slot = "Chest", name = "Bleached Scale Vest", level = 40, src = "" },
  { id = 7386, slot = "Wrist", name = "Green Whelp Bracers", level = 33, src = "Leatherworking BoE" },
  { id = 20369, slot = "Hands", name = "Azurite Fists", level = 50, src = "Sunken Temple class quest" },
  { id = 274939, slot = "Legs", name = "Southern Watch Leggings", level = 40, src = "" },
  { id = 4653, slot = "Feet", name = "Ironheel Boots", level = 40, src = "" },
  { id = 260185, slot = "Feet", name = "Hippogryph Hide Boots", level = 52, src = "Blackmaw Hold" },
  { id = 270275, slot = "Trinket", name = "Cleansed Vilebranch Medallion", level = 45, src = "Saving Sharpbeak (Zul'Farrak)" },
  { id = 11815, slot = "Trinket", name = "Hand of Justice", level = 53, src = "Emperor Thaurissan, BRD" },
}
