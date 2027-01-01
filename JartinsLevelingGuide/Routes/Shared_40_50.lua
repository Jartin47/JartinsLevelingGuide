-- Shared 40-50 arcs for neutral zones (Tanaris, Searing Gorge, Badlands goblins, Zul'Farrak).
-- Data: ForeverDB.net (https://foreverdb.net), under GPL-3.0 with its attribution term: see NOTICE.txt.
-- Givers, turn-ins and spots checked against ForeverDB.net, where Forever players saw them. Data from ForeverDB.net.
-- Each call returns fresh tables, because a route stamps its own keys onto its arcs.
-- Sources: wowforeverinfo.com Forever zone guides (Tanaris 40-50, Searing Gorge 43-50, Badlands 35-45).
local _, ns = ...
ns.Shared = ns.Shared or {}
local SH = ns.Shared

local function S(a, q, npc, zone, x, y, extra)
  local st = { a = a, q = q, npc = npc, zone = zone, x = x, y = y }
  if extra then for k, v in pairs(extra) do st[k] = v end end
  return st
end
SH.S = S
local TAN, SG, BL = "Tanaris", "Searing Gorge", "Badlands"

-- Gadgetzan, first visit (40-43). faction: "Alliance" or "Horde"
function SH.gadgetzan(faction)
  local steps = {
    S("go", nil, faction == "Alliance" and "Bera Stonehammer (gryphon master)" or "Bulkrek Ragefist (wind rider master)", TAN,
      faction == "Alliance" and 51.0 or 51.6, faction == "Alliance" and 29.3 or 25.4,
      { path = true, text = "Learn the Gadgetzan flight path. Innkeeper Fizzgrimble (52.5, 27.9) can be your hearth for the Tanaris weeks." }),
    S("accept", "Wastewander Justice", "Chief Engineer Bilgewhizzle", TAN, 52.5, 28.5, { id = 1690, lvl = 43 }),
    S("accept", "Water Pouch Bounty", "Spigot Operator Luglunket", TAN, 52.5, 28.4, { id = 1707, lvl = 44 }),
    S("accept", "Gadgetzan Water Survey", "Senior Surveyor Fizzledowser", TAN, 50.2, 27.5, { id = 992, lvl = 46 }),
    S("accept", "WANTED: Caliph Scorpidsting", "Wanted Poster", TAN, 66.8, 22.3, { id = 2781, lvl = 46, text = "He patrols the southern bandit camp (around 61.8, 38.2); you'll finish it with More Wastewander Justice." }),
  }
  if faction == "Alliance" then
    steps[#steps + 1] = S("accept", "Handle With Care", "Curgle Cranklehop", TAN, 52.4, 26.9, { id = 3022, lvl = 47, opt = true, text = "A crate for Erelas Ambersky in Rut'theran Village. Carry it until you next pass through Teldrassil." })
  end
  local rest = {
    S("do", "Wastewander Justice", nil, TAN, 63.2, 29.4, { id = 1690, lvl = 43, text = "Wastewander Bandits and Thieves (59-66, 23-34). Keep five of the Wastewander Water Pouches you loot." }),
    S("do", "Water Pouch Bounty", nil, "Tanaris", 64.1, 29.7, { id = 1707, lvl = 44, text = "5 Wastewander Water Pouches, from the same bandits." }),
    S("do", "Gadgetzan Water Survey", nil, TAN, 39.0, 29.2, { id = 992, lvl = 46, text = "Use the dowsing rod at Sandsorrow Watch, west of Gadgetzan." }),
    S("turnin", "Wastewander Justice", "Chief Engineer Bilgewhizzle", TAN, 52.4, 28.5, { id = 1690, lvl = 43 }),
    S("turnin", "Water Pouch Bounty", "Spigot Operator Luglunket", TAN, 52.5, 28.4, { id = 1707, lvl = 44, text = "Five pouches. It can be handed in again, but only the first time gives experience." }),
    S("turnin", "Gadgetzan Water Survey", "Senior Surveyor Fizzledowser", TAN, 50.2, 27.5, { id = 992, lvl = 46 }),
    S("accept", "More Wastewander Justice", "Chief Engineer Bilgewhizzle", TAN, 52.5, 28.5, { id = 1691, lvl = 44 }),
    S("do", "More Wastewander Justice", nil, TAN, 62, 36, { id = 1691, lvl = 44, text = "Shadow Mages, Rogues and Assassins (58-66, 32-41)." }),
    S("do", "WANTED: Caliph Scorpidsting", nil, TAN, 60.2, 37.4, { id = 2781, lvl = 46, text = "He walks this camp. Kill him for his head." }),
    S("turnin", "More Wastewander Justice", "Chief Engineer Bilgewhizzle", TAN, 52.4, 28.5, { id = 1691, lvl = 44 }),
    S("turnin", "WANTED: Caliph Scorpidsting", "Chief Engineer Bilgewhizzle", TAN, 52.4, 28.5, { id = 2781, lvl = 46 }),
  }
  for _, st in ipairs(rest) do steps[#steps + 1] = st end
  return {
    title = "Water and Wastewanders", zone = TAN, lvl = "40-44",
    story = "Gadgetzan runs on water, and the Wastewander bandits have learned to steal it. The goblins will pay anyone, of any banner, to make the desert roads safe again. It's a town where favours are currency and grudges are kept in ledgers.",
    steps = steps,
  }
end

-- Steamwheedle Port (44-46)
function SH.steamwheedle()
  return {
    title = "Pirates of the Southsea", zone = TAN, lvl = "44-46",
    story = "East of Gadgetzan, Steamwheedle Port watches the Southsea pirates loot its ships from a cove just down the coast. The port's security chief wants them gone. A fashionable lady wants their hats.",
    steps = {
      S("accept", "Southsea Shakedown", "Security Chief Bilgewhizzle", TAN, 67.1, 23.9, { id = 8366, lvl = 45 }),
      S("turnin", "Stoley's Debt", "Stoley", "Tanaris", 67.1, 24.0, { id = 2872, lvl = 45, leadIn = true }),
      S("accept", "Pirate Hats Ahoy!", "Haughty Modiste", TAN, 66.6, 22.3, { id = 8365, lvl = 45 }),
      S("accept", "WANTED: Andre Firebeard", "Wanted Poster", TAN, 66.8, 22.3, { id = 2875, lvl = 45 }),
      S("accept", "Screecher Spirits", "Yeh'kinya", TAN, 67.0, 22.4, { id = 3520, lvl = 44, text = "The screechers are in Feralas; you'll finish this there." }),
      S("do", "Southsea Shakedown", nil, TAN, 73, 46, { id = 8366, lvl = 45, text = "Southsea Pirates, Freebooters, Dock Workers and Swashbucklers at Lost Rigger Cove (71-76, 42-49). Hats drop from all of them." }),
      S("do", "Pirate Hats Ahoy!", nil, TAN, 73, 46, { id = 8365, lvl = 45 }),
      S("do", "WANTED: Andre Firebeard", nil, TAN, 73.4, 47.1, { id = 2875, lvl = 45, text = "Andre stands in the cove. Look out for the Ship Schedules item while you're here." }),
      S("turnin", "Southsea Shakedown", "Security Chief Bilgewhizzle", TAN, 67.0, 23.9, { id = 8366, lvl = 45 }),
      S("turnin", "Pirate Hats Ahoy!", "Haughty Modiste", TAN, 66.6, 22.3, { id = 8365, lvl = 45 }),
      S("turnin", "WANTED: Andre Firebeard", "Security Chief Bilgewhizzle", TAN, 67.1, 23.9, { id = 2875, lvl = 45 }),
    },
  }
end

-- Tanaris deep desert (46-50)
function SH.tanarisDeep()
  return {
    title = "Secrets Under the Sand", zone = TAN, lvl = "46-50",
    story = "The surveyors have found something in the southern dunes: insect hives that hum at night, a buried temple's ornaments, and ogres guarding something they don't understand. The goblins want answers before the sand gives up its secrets on its own terms.",
    steps = {
      S("accept", "Noxious Lair Investigation", "Senior Surveyor Fizzledowser", TAN, 50.2, 27.5, { id = 82, lvl = 47 }),
      S("accept", "The Dunemaul Compound", "Andi Lynn", TAN, 52.8, 27.4, { id = 5863, lvl = 49 }),
      S("accept", "The Thirsty Goblin", "Marin Noggenfogger", TAN, 51.8, 28.7, { id = 2605, lvl = 49 }),
      S("accept", "Gahz'ridian", "Marvon Rivetseeker", TAN, 52.7, 45.9, { id = 3161, lvl = 48, text = "Marvon wears the detector helm you need to find the ornaments." }),
      S("do", "Noxious Lair Investigation", nil, TAN, 34, 45, { id = 82, lvl = 47, text = "Centipaar Insect Parts in the Noxious Lair (30-37, 38-51)." }),
      S("do", "Gahz'ridian", nil, TAN, 49.6, 59.1, { id = 3161, lvl = 48, text = "Buried Gahz'ridian Ornaments across the desert (36-58, 25-79). Do this alongside everything else in the south." }),
      S("do", "The Dunemaul Compound", nil, TAN, 40.4, 59, { id = 5863, lvl = 49, text = "Dunemaul Brutes and Enforcers (38-48, 51-75) and Gor'marok the Ravager (41.5, 57.8)." }),
      S("do", "The Thirsty Goblin", nil, TAN, 29, 66, { id = 2605, lvl = 49, text = "A Laden Dew Gland from Thistleshrub Dew Collectors (28-31, 63-69)." }),
      S("turnin", "Noxious Lair Investigation", "Alchemist Pestlezugg", TAN, 50.9, 27.0, { id = 82, lvl = 47 }),
      S("turnin", "The Dunemaul Compound", "Andi Lynn", TAN, 52.8, 27.4, { id = 5863, lvl = 49 }),
      S("turnin", "The Thirsty Goblin", "Marin Noggenfogger", TAN, 51.8, 28.7, { id = 2605, lvl = 49 }),
      S("turnin", "Gahz'ridian", "Marvon Rivetseeker", TAN, 52.7, 45.9, { id = 3161, lvl = 48 }),
      S("accept", "The Scrimshank Redemption", "Senior Surveyor Fizzledowser", TAN, 50.2, 27.5, { id = 10, lvl = 48 }),
      S("do", "The Scrimshank Redemption", nil, TAN, 56.0, 71.2, { id = 10, lvl = 48, text = "Scrimshank's Surveying Gear lies deep in the Gaping Chasm." }),
      S("turnin", "The Scrimshank Redemption", "Senior Surveyor Fizzledowser", TAN, 50.2, 27.5, { id = 10, lvl = 48 }),
      S("accept", "Insect Part Analysis", "Senior Surveyor Fizzledowser", TAN, 50.2, 27.5, { id = 110, lvl = 48 }),
      S("turnin", "Insect Part Analysis", "Alchemist Pestlezugg", TAN, 50.9, 27.0, { id = 110, lvl = 48 }),
      S("accept", "Insect Part Analysis", "Alchemist Pestlezugg", "Tanaris", 50.9, 27, { id = 113, lvl = 48, after = "Insect Part Analysis", afterId = 110 }),
      S("turnin", "Insect Part Analysis", "Senior Surveyor Fizzledowser", "Tanaris", 50.2, 27.5, { id = 113, lvl = 48 }),
      S("accept", "Thistleshrub Valley", "Tran'rek", TAN, 51.6, 26.8, { id = 3362, lvl = 50 }),
      S("do", "Thistleshrub Valley", nil, TAN, 29, 66, { id = 3362, lvl = 50, text = "Gnarled Thistleshrubs and Thistleshrub Rootshapers." }),
      S("turnin", "Thistleshrub Valley", "Tran'rek", TAN, 51.6, 26.8, { id = 3362, lvl = 50 }),
      S("accept", "Tooga's Quest", "Tooga", "Tanaris", 29.7, 67.5, { id = 1560, lvl = 50, opt = true }),
      S("do", "Tooga's Quest", nil, "Tanaris", 66.7, 25.6, { id = 1560, lvl = 50, text = "Walk the lost turtle all the way to Torta at Steamwheedle Port. Slow, sweet and very long.", opt = true }),
      S("turnin", "Tooga's Quest", "Torta", "Tanaris", 66.5, 25.6, { id = 1560, lvl = 50, opt = true }),
    },
  }
end

-- Zul'Farrak dungeon prep (45-49)
function SH.zulFarrak()
  return {
    title = "The Sandfury Stronghold", zone = TAN, lvl = "45-49", dungeon = "Zul'Farrak",
    story = "The Sandfury trolls of Zul'Farrak keep prisoners, idols and a hydra god in their sandstone city. Half of Gadgetzan has a reason to want something from inside. Gather the requests before you gather a group.",
    steps = {
      S("accept", "Scarab Shells", "Tran'rek", TAN, 51.6, 26.8, { id = 2865, lvl = 45, text = "Uncracked Scarab Shells drop inside Zul'Farrak." }),
      S("accept", "Divino-matic Rod", "Chief Engineer Bilgewhizzle", TAN, 52.5, 28.5, { id = 2768, lvl = 47 }),
      S("accept", "Troll Temper", "Trenton Lighthammer", TAN, 51.4, 28.7, { id = 3042, lvl = 45 }),
      S("do", "Scarab Shells", nil, TAN, 38.7, 20.0, { id = 2865, lvl = 45, text = "Run Zul'Farrak (group of 5). The entrance is in the north-west of Tanaris." }),
      S("do", "Divino-matic Rod", nil, "Tanaris", 38.7, 20.0, { id = 2768, lvl = 47, text = "The Divino-matic Rod, inside Zul'Farrak." }),
      S("do", "Troll Temper", nil, "Tanaris", 38.7, 20.0, { id = 3042, lvl = 45, text = "20 Vials of Troll Temper, inside Zul'Farrak." }),
      S("turnin", "Scarab Shells", "Tran'rek", TAN, 51.6, 26.8, { id = 2865, lvl = 45 }),
      S("turnin", "Divino-matic Rod", "Chief Engineer Bilgewhizzle", TAN, 52.4, 28.5, { id = 2768, lvl = 47 }),
      S("turnin", "Troll Temper", "Trenton Lighthammer", TAN, 51.4, 28.7, { id = 3042, lvl = 45 }),
    },
  }
end

-- Searing Gorge (45-50)
function SH.searingGorge(faction)
  local steps = {
    S("go", nil, "Thorium Point flight master", SG, faction == "Alliance" and 37.9 or 34.9, faction == "Alliance" and 30.4 or 30.6, { path = true, text = "Climb to Thorium Point and learn the flight path. Both factions share this camp." }),
    S("accept", "Curse These Fat Fingers", "Hansel Heavyhands", SG, 38.6, 27.8, { id = 7723, lvl = 49 }),
    S("accept", "Fiery Menace!", "Hansel Heavyhands", SG, 38.6, 27.8, { id = 7724, lvl = 49 }),
    S("accept", "Incendosaurs? Whateverosaur is More Like It", "Hansel Heavyhands", SG, 38.6, 27.8, { id = 7727, lvl = 49 }),
    S("accept", "JOB OPPORTUNITY: Culling the Competition", "Wanted/Missing/Lost & Found", SG, 37.6, 26.7, { id = 7729, lvl = 48, text = "Read the board at 37.7, 26.5; Scrange also wants a stolen Smithing Tuyere and Lookout's Spyglass." }),
    S("accept", "STOLEN: Smithing Tuyere and Lookout's Spyglass", "Wanted/Missing/Lost & Found", "Searing Gorge", 37.6, 26.7, { id = 7728, lvl = 48, text = "The notice board." }),
    S("accept", "Divine Retribution", "Velarok Windblade", SG, 39.1, 39.0, { id = 3441, lvl = 48, text = "Listen to his story; it opens The Flawless Flame." }),
    S("turnin", "Divine Retribution", "Velarok Windblade", SG, 39.1, 39.0, { id = 3441, lvl = 48 }),
    S("accept", "The Flawless Flame", "Velarok Windblade", SG, 39.1, 39.0, { id = 3442, lvl = 48, text = "4 Hearts of Flame and 4 Golem Oil." }),
    S("do", "Curse These Fat Fingers", nil, SG, 40, 45, { id = 7723, lvl = 49, text = "Heavy War Golems; their Golem Oil counts for Velarok." }),
    S("do", "The Flawless Flame", nil, "Searing Gorge", 42.5, 34.7, { id = 3442, lvl = 48, text = "4 Hearts of Flame from the fire elementals (around 42, 35) and 4 Golem Oil from the Heavy War Golems (around 45, 37)." }),
    S("do", "Fiery Menace!", nil, SG, 29.1, 49.8, { id = 7724, lvl = 49, text = "20 Greater Lava Spiders (around 29, 50)." }),
    S("do", "Incendosaurs? Whateverosaur is More Like It", nil, SG, 49.5, 39.5, { id = 7727, lvl = 49, text = "20 Incendosaurs (around 49.5, 39.5 and 48, 27)." }),
    S("do", "JOB OPPORTUNITY: Culling the Competition", nil, SG, 43.3, 40.8, { id = 7729, lvl = 48, text = "Dark Iron Taskmasters and Slavers (34-58, 23-59). Steamsmiths drop the Tuyere and Lookouts the Spyglass (39-44, 50-61)." }),
    S("do", "STOLEN: Smithing Tuyere and Lookout's Spyglass", nil, "Searing Gorge", 38.6, 50.1, { id = 7728, lvl = 48, text = "The Smithing Tuyere from the Dark Iron Steamsmiths, and the Lookout's Spyglass from the Dark Iron Lookouts (34.2, 52.7)." }),
    S("turnin", "Curse These Fat Fingers", "Hansel Heavyhands", SG, 38.6, 27.8, { id = 7723, lvl = 49 }),
    S("turnin", "Fiery Menace!", "Hansel Heavyhands", SG, 38.6, 27.8, { id = 7724, lvl = 49 }),
    S("turnin", "Incendosaurs? Whateverosaur is More Like It", "Hansel Heavyhands", SG, 38.6, 27.8, { id = 7727, lvl = 49 }),
    S("turnin", "JOB OPPORTUNITY: Culling the Competition", "Taskmaster Scrange", SG, 39.0, 27.5, { id = 7729, lvl = 48 }),
    S("turnin", "STOLEN: Smithing Tuyere and Lookout's Spyglass", "Taskmaster Scrange", "Searing Gorge", 38.8, 27.7, { id = 7728, lvl = 48 }),
    S("turnin", "The Flawless Flame", "Velarok Windblade", SG, 39.1, 39.0, { id = 3442, lvl = 48 }),
  }
  return {
    title = "The Dark Iron Gorge", zone = SG, lvl = "43-50",
    story = "The Dark Iron dwarves have turned the Searing Gorge into a slave camp beneath Blackrock Mountain. At Thorium Point a brotherhood of smiths keeps a precarious foothold, and a strange elf on a ledge has a story about a flame that should never have been lit.",
    steps = steps,
  }
end

-- Badlands goblins and scholars (both factions, 38-45)
function SH.badlandsNeutral()
  return {
    title = "Stone and Dust", zone = BL, lvl = "38-45",
    story = "The Badlands are a dead red country where dragons once fought and dwarves still dig. A pair of goblin tinkerers want rocks, an exiled gnome wants metal, and a scholar lost among the ruins thinks the stones themselves are speaking.",
    steps = {
      S("accept", "Power Stones", "Rigglefuzz", BL, 42.4, 52.9, { id = 2418, lvl = 36 }),
      S("accept", "Barbecued Buzzard Wings", "Rigglefuzz", BL, 42.4, 52.9, { id = 703, lvl = 40 }),
      S("accept", "Study of the Elements: Rock", "Lotwil Veriatus", BL, 25.9, 44.9, { id = 710, lvl = 37 }),
      S("do", "Study of the Elements: Rock", nil, BL, 19, 43, { id = 710, lvl = 37, text = "Small Stone Shards from Lesser Rock Elementals." }),
      S("do", "Barbecued Buzzard Wings", nil, BL, 57, 27, { id = 703, lvl = 40, text = "Buzzard Wings from Starving Buzzards." }),
      S("do", "Power Stones", nil, BL, 45, 11, { id = 2418, lvl = 36, text = "Dentrium and An'Alleum Power Stones from Shadowforge dwarves at Angor Fortress." }),
      S("turnin", "Study of the Elements: Rock", "Lotwil Veriatus", BL, 25.9, 44.9, { id = 710, lvl = 37 }),
      S("accept", "Study of the Elements: Rock", "Lotwil Veriatus", "Badlands", 25.9, 44.9, { id = 711, lvl = 39, after = "Study of the Elements: Rock", afterId = 710 }),
      S("turnin", "Power Stones", "Rigglefuzz", BL, 42.4, 52.9, { id = 2418, lvl = 36 }),
      S("turnin", "Barbecued Buzzard Wings", "Rigglefuzz", BL, 42.4, 52.9, { id = 703, lvl = 40 }),
      S("do", "Study of the Elements: Rock", nil, "Badlands", 13.2, 36.1, { id = 711, lvl = 39, text = "3 Large Stone Slab." }),
      S("turnin", "Study of the Elements: Rock", "Lotwil Veriatus", "Badlands", 25.9, 44.9, { id = 711, lvl = 39 }),
      S("accept", "Study of the Elements: Rock", "Lotwil Veriatus", "Badlands", 25.9, 44.9, { id = 712, lvl = 42, after = "Study of the Elements: Rock", afterId = 711 }),
      S("do", "Study of the Elements: Rock", nil, "Badlands", 6.3, 78.4, { id = 712, lvl = 42, text = "5 Bracers of Rock Binding." }),
      S("turnin", "Study of the Elements: Rock", "Lotwil Veriatus", "Badlands", 25.9, 45, { id = 712, lvl = 42 }),
      S("accept", "Coolant Heads Prevail", "Lotwil Veriatus", "Badlands", 26.0, 45.0, { id = 713, lvl = 37 }),
      S("do", "Coolant Heads Prevail", nil, "Badlands", nil, nil, { id = 713, lvl = 37, nowhere = true, text = "A Frost Oil, which alchemists make." }),
      S("turnin", "Coolant Heads Prevail", "Lotwil Veriatus", "Badlands", 26.0, 44.9, { id = 713, lvl = 37 }),
      S("accept", "Gyro... What?", "Lotwil Veriatus", "Badlands", 25.9, 44.9, { id = 714, lvl = 37, after = "Coolant Heads Prevail", afterId = 713 }),
      S("do", "Gyro... What?", nil, "Badlands", nil, nil, { id = 714, lvl = 37, nowhere = true, text = "A Gyrochronatom, which engineers make." }),
      S("turnin", "Gyro... What?", "Lotwil Veriatus", "Badlands", 25.9, 44.9, { id = 714, lvl = 37 }),
      S("accept", "This Is Going to Be Hard", "Lotwil Veriatus", "Badlands", 25.9, 45.0, { id = 734, lvl = 42, after = "Study of the Elements: Rock", afterId = 712 }),
      S("turnin", "This Is Going to Be Hard", "Lucien Tosselwrench", "Badlands", 25.8, 44.4, { id = 734, lvl = 42 }),
      S("accept", "This Is Going to Be Hard", "Lucien Tosselwrench", "Badlands", 25.8, 44.4, { id = 777, lvl = 42, after = "This Is Going to Be Hard", afterId = 734 }),
      S("turnin", "This Is Going to Be Hard", "Lotwil Veriatus", "Badlands", 25.9, 44.8, { id = 777, lvl = 42 }),
      S("accept", "This Is Going to Be Hard", "Lotwil Veriatus", "Badlands", 25.9, 44.8, { id = 778, lvl = 45, after = "This Is Going to Be Hard", afterId = 777 }),
      S("do", "This Is Going to Be Hard", nil, "Badlands", 25.8, 45.0, { id = 778, lvl = 45, text = "Lotwil's Shackles of Elemental Binding." }),
      S("turnin", "This Is Going to Be Hard", "Lotwil Veriatus", "Badlands", 26.1, 44.9, { id = 778, lvl = 45 }),
      S("accept", "Stone Is Better than Cloth", "Lucien Tosselwrench", "Badlands", 25.8, 44.4, { id = 716, lvl = 42, opt = true, after = "Study of the Elements: Rock", afterId = 712 }),
      S("do", "Stone Is Better than Cloth", nil, "Badlands", nil, nil, { id = 716, lvl = 42, nowhere = true, text = "Patterned Bronze Bracers, which blacksmiths make.", opt = true, after = "Study of the Elements: Rock", afterId = 712 }),
      S("turnin", "Stone Is Better than Cloth", "Lucien Tosselwrench", "Badlands", 25.9, 44.4, { id = 716, lvl = 42, opt = true, after = "Study of the Elements: Rock", afterId = 712 }),
    },
  }
end

-- Shen'dralas (40-49, both factions): the Shen'dralar forest south of Desolace, through the Valley of Bones.
-- No Forever zone guide covers it yet. Source: foreverdb.net quest pages (Data from ForeverDB.net): givers,
-- turn-ins and spots seen by players in Forever; unsure where only QuestieDB has the spot.
-- The Gelkis and Magram chains follow on from the centaur clans of Desolace, so they are side arcs.
-- SH.shendralas(i) returns a fresh copy of arc i (1-5).
local SD, DS, BAR = "Shen'dralas", "Desolace", "The Barrens"
function SH.shendralas(i)
  local arcs = {
      {
        title = "The Shen'dralar Pylons", zone = SD, lvl = "41-43",
        story = "South of Desolace, past a valley choked with giant bones, lies a forest the Shen'dralar elves kept hidden for ten thousand years. Crystal pylons still hum among the trees, and a scholar camped in the ruins wants to know what they were built to power, and why they are waking now.",
        steps = {
          S("go", nil, nil, SD, 43.6, 34.4, { text = "Shen'dralas lies south of Desolace, through the Valley of Bones. Fly to Nijel's Point (Alliance) or Shadowprey Village (Horde), then ride south." }),
          S("accept", "Strange Pylons", nil, SD, 43.6, 34.4, { id = 92914, lvl = 43, text = "Starts from the Shen'dralar Pylon." }),
          S("do", "Strange Pylons", nil, SD, 47.4, 77.9, { id = 92914, lvl = 43, text = "Find the western, eastern and temple pylons." }),
          S("turnin", "Strange Pylons", "Mordent Evenshade", SD, 35.1, 46.4, { id = 92914, lvl = 43 }),
          S("accept", "Fragments of the Pylons", "Mordent Evenshade", SD, 35.1, 46.4, { id = 96010, lvl = 41 }),
          S("do", "Fragments of the Pylons", nil, SD, nil, nil, { id = 96010, lvl = 41, text = "A Pylon Fragment and a Pylon Shard, guarded in the Magram and Gelkis camps at the northern edge of the forest." }),
          S("turnin", "Fragments of the Pylons", "Mordent Evenshade", SD, 35.1, 46.4, { id = 96010, lvl = 41 }),
          S("accept", "Powering the Pylons", "Mordent Evenshade", SD, 35.1, 46.4, { id = 96018, lvl = 43 }),
          S("do", "Powering the Pylons", nil, SD, 45.9, 78.1, { id = 96018, lvl = 43, first = "Mana Sieve", text = "First take the Mana Sieve, which lies in the temple. Then run through the small blue balls around an Unstable Mana Rift until you have 8 Coalesced Mana Crystals: rifts were seen at 45.6, 37.4 and at 38, 46. With the crystals you repair both pylons." }),
          S("turnin", "Powering the Pylons", "Mordent Evenshade", SD, 35.1, 46.4, { id = 96018, lvl = 43 }),
          S("accept", "A Brief History Lesson", "Mordent Evenshade", SD, 35.1, 46.4, { id = 93016, lvl = 43 }),
          S("turnin", "A Brief History Lesson", "Mordent Evenshade", SD, 35.1, 46.4, { id = 93016, lvl = 43 }),
          S("accept", "Tattered Journal", nil, SD, 30.5, 29.4, { id = 93644, lvl = 45, opt = true, drop = "Tattered Journal", dropId = 260347, from = "Outcast Necromancer;Magram Necromancer" }),
          S("turnin", "Tattered Journal", "Mordent Evenshade", SD, 35.1, 46.5, { id = 93644, lvl = 45, opt = true }),
          S("accept", "Meeting the Magister", "Mordent Evenshade", SD, 35.1, 46.4, { id = 93394, lvl = 43 }),
          S("turnin", "Meeting the Magister", "Magister Kirandis", SD, 47.4, 76.2, { id = 93394, lvl = 43 }),
        },
      },
      {
        title = "The Forlorn Gardens", zone = SD, lvl = "42-45",
        story = "The magister's people live on in the south of the forest, tending gardens that have gone wrong and forging with ore that will not stay solid. Their historian collects crystal hearts, their gardener mourns her flowers, and none of them will say aloud what is rotting the woods.",
        steps = {
          S("accept", "A Heart of Crystal", "Historian Biraxas", SD, 45.9, 78.2, { id = 99257, lvl = 43 }),
          S("accept", "Phantasmal Problems", "Vindael", SD, 42.1, 78.8, { id = 93450, lvl = 42, dies = true }),
          S("accept", "Forlorn Gardens", "Mithera", SD, 53.2, 76, { id = 93341, lvl = 43 }),
          S("do", "A Heart of Crystal", nil, SD, 74, 24.1, { id = 99257, lvl = 43, text = "Depleted Crystal Heart from Decrepit Pylon Protector (around 74, 24.1)." }),
          S("do", "Phantasmal Problems", nil, SD, 42.1, 78.8, { id = 93450, lvl = 42, dies = true, text = "Dying is meant here: take the Unfinished Masterwork Sword beside Vindael, jump off the platform next to him with it in your bags and release your spirit. Hand in once you are alive again, not as a ghost." }),
          S("do", "Forlorn Gardens", nil, SD, 70.6, 79.8, { id = 93341, lvl = 43, text = "Pedestal examined (around 70.6, 79.8)." }),
          S("turnin", "A Heart of Crystal", "Historian Biraxas", SD, 45.9, 78.2, { id = 99257, lvl = 43 }),
          S("accept", "Mana Mania", "Historian Biraxas", SD, 45.9, 78.2, { id = 99258, lvl = 43 }),
          S("turnin", "Phantasmal Problems", "Vindael", SD, 42.1, 78.8, { id = 93450, lvl = 42, dies = true }),
          S("accept", "Spectral Iron Ore", "Vindael", SD, 42.1, 78.8, { id = 93546, lvl = 42, dies = true }),
          S("turnin", "Forlorn Gardens", "Mithera", SD, 53.2, 75.9, { id = 93341, lvl = 43 }),
          S("accept", "What They've Done to My Peonies", "Mithera", SD, 53.2, 75.9, { id = 93362, lvl = 43 }),
          S("accept", "Word of the Woods", "Mithera", SD, 53.2, 75.9, { id = 93594, lvl = 43 }),
          S("do", "Mana Mania", nil, SD, 45.2, 54.1, { id = 99258, lvl = 43, text = "Throw the Depleted Crystal Heart into an Unstable Mana Rift and kill the Nascent Pylon Protector that may come out. The rifts can be anywhere in the area on your map; known ones were at 45.2, 54.1, at 45.6, 37.4 and at 38, 46." }),
          S("do", "Spectral Iron Ore", nil, SD, 31.3, 62.5, { id = 93546, lvl = 42, dies = true, text = "Spectral Iron Ore x10 from the Spectral Iron Deposits around Shen'dralas; there are several round 31.3, 62.5, and others at 55.0, 77.8 and 28.7, 68.3." }),
          S("do", "What They've Done to My Peonies", nil, SD, 67, 74.6, { id = 93362, lvl = 43, text = "Kill Rowdy Rose x4; kill Terrible Tulip x4; kill Malevolent Marigold x20 (around 67, 74.6)." }),
          S("turnin", "Mana Mania", "Historian Biraxas", SD, 45.9, 78.2, { id = 99258, lvl = 43 }),
          S("turnin", "Spectral Iron Ore", "Vindael", SD, 42.1, 78.8, { id = 93546, lvl = 42, dies = true }),
          S("accept", "Tempered Expectations", "Vindael", SD, 42.1, 78.8, { id = 96060, lvl = 42, dies = true }),
          S("do", "Tempered Expectations", nil, SD, 53, 57.8, { id = 96060, lvl = 42, dies = true, text = "Shen'dralas wildlife slain with the blade x8 (around 53, 57.8)." }),
          S("turnin", "Tempered Expectations", "Vindael", SD, 42.1, 78.8, { id = 96060, lvl = 42, dies = true }),
          S("turnin", "What They've Done to My Peonies", "Mithera", SD, 53.2, 75.9, { id = 93362, lvl = 43 }),
          S("accept", "Partially Digested Collar", nil, SD, 36.4, 56, { id = 93568, lvl = 45, opt = true, drop = "Partially Digested Collar", dropId = 259461, from = "Prowler", hunt = true }),
          S("turnin", "Partially Digested Collar", "Liranne", SD, 47.3, 65.6, { id = 93568, lvl = 45, opt = true }),
        },
      },
      {
        title = "The Rot in the Woods", zone = SD, lvl = "44-49",
        story = "Something old and green speaks for the forest in the east, and it is not happy. The woods are rotting, each neighbour blames the next, and it would like somebody from outside to find out who is right.",
        steps = {
          S("turnin", "Word of the Woods", "Woodwyrd", SD, 69.5, 71.9, { id = 93594, lvl = 43 }),
          S("accept", "Rot and Regret", "Woodwyrd", SD, 69.5, 71.9, { id = 93404, lvl = 49 }),
        S("do", "Rot and Regret", nil, "Desolace", 29.1, 62.5, { id = 93404, lvl = 49, text = "A Vial of Earth Song Water, from inside Maraudon (group of 5). Then put out the fire on Woodwyrd with it (69.5, 71.9 in Shen'dralas).",
          parts = { ["Woodwyrd extinguished"] = { zone = SD, x = 69.5, y = 71.9 } } }),
          S("turnin", "Rot and Regret", "Woodwyrd", SD, 69.5, 71.7, { id = 93404, lvl = 49 }),
          S("accept", "Passing the Blame", "Woodwyrd", SD, 69.5, 71.7, { id = 93601, lvl = 45, after = "Rot and Regret", afterId = 93404 }),
          S("turnin", "Passing the Blame", "Kog'thug the Brave", SD, 72.6, 31.5, { id = 93601, lvl = 45 }),
          S("accept", "Corpsefeeder's Carapace", nil, SD, 47.1, 30.4, { id = 93574, lvl = 45, opt = true, drop = "Corpsefeeder's Carapace", dropId = 259893, from = "Corpsefeeder", hunt = true }),
          S("turnin", "Corpsefeeder's Carapace", "Kog'thug the Brave", SD, 72.7, 31.2, { id = 93574, lvl = 45, opt = true }),
          S("accept", "Agamaggan's Blood", "Kog'thug the Brave", SD, 72.6, 31.5, { id = 93604, lvl = 45, after = "Passing the Blame", afterId = 93601 }),
          S("do", "Agamaggan's Blood", nil, BAR, 49.2, 93.3, { id = 93604, lvl = 45, text = "The Virulent Blood of Agamaggan, in the elite area outside Razorfen Downs, in the south of the Barrens. The blood of Razorfen Kraul will not do." }),
          S("turnin", "Agamaggan's Blood", "Kog'thug the Brave", SD, 72.7, 31.3, { id = 93604, lvl = 45 }),
          S("accept", "Not on Squealing Terms", "Kog'thug the Brave", SD, 72.7, 31.3, { id = 93606, lvl = 45, after = "Agamaggan's Blood", afterId = 93604 }),
          S("do", "Not on Squealing Terms", nil, SD, nil, nil, { id = 93606, lvl = 45, text = "Make a Benevolent Bouquet from flowers in the Forlorn Gardens, and bring the Virulent Blood of Agamaggan too." }),
          S("turnin", "Not on Squealing Terms", "Quolga the Wise", SD, 58.1, 14.8, { id = 93606, lvl = 45, unsure = true }),
          S("accept", "Forlorn Necklace", nil, SD, 72.7, 31.3, { id = 93609, lvl = 45, text = "Starts from the Forlorn Necklace (around 72.7, 31.3).", after = "Not on Squealing Terms", afterId = 93606 }),
          S("turnin", "Forlorn Necklace", "Mithera", SD, 53.3, 76, { id = 93609, lvl = 45, unsure = true }),
        },
      },
      {
        title = "The Gelkis in the Valley", zone = SD, lvl = "38-42", side = true,
        story = "The Gelkis centaur hold that their earth mother speaks through the land. When outcast necromancers start raising the dead in the Valley of Bones, the clan's elders want proof of who is behind it before they decide what it means for their people.",
        steps = {
          S("accept", "Valley of Bones", "Uthek the Wise", DS, 36.3, 79.2, { id = 93034, lvl = 38, text = "It carries on the Gelkis story from Desolace: he offers it after Ongeku. If you worked for the Magram, right-click the Side line to skip this chapter." }),
          S("turnin", "Valley of Bones", "Nerlokh", SD, 20.9, 22.6, { id = 93034, lvl = 38 }),
          S("accept", "Ravaging Ravagers", "Nerlokh", SD, 20.9, 22.6, { id = 93035, lvl = 38 }),
          S("accept", "Outing Outcasts", "Nerlokh", SD, 21, 22.5, { id = 93037, lvl = 40 }),
          S("do", "Ravaging Ravagers", nil, SD, 33.7, 22.5, { id = 93035, lvl = 38, text = "Kill Undead Ravager x6 (around 33.7, 22.5)." }),
          S("do", "Outing Outcasts", nil, SD, 30.4, 25.6, { id = 93037, lvl = 40, text = "Necromantic Garb from Outcast Necromancer (around 30.4, 25.6)." }),
          S("turnin", "Ravaging Ravagers", "Nerlokh", SD, 21, 22.8, { id = 93035, lvl = 38 }),
          S("turnin", "Outing Outcasts", "Nerlokh", SD, 20.9, 22.6, { id = 93037, lvl = 40 }),
          S("accept", "Facing the Truth", "Nerlokh", SD, 20.9, 22.6, { id = 93041, lvl = 38 }),
          S("do", "Facing the Truth", nil, SD, 31.5, 24.1, { id = 93041, lvl = 38, text = "Accursed Skull (around 31.5, 24.1)." }),
          S("turnin", "Facing the Truth", "Uthek the Wise", DS, 36.3, 79.3, { id = 93041, lvl = 38 }),
          S("accept", "A Cleansing Cry", "Uthek the Wise", DS, 36.3, 79.3, { id = 93044, lvl = 38 }),
          S("do", "A Cleansing Cry", nil, DS, 38.8, 95.2, { id = 93044, lvl = 38, text = "Speak with Mulara; Tear of Theradras x3 (around 38.8, 95.2)." }),
          S("turnin", "A Cleansing Cry", "Uthek the Wise", DS, 36.3, 79.3, { id = 93044, lvl = 38 }),
          S("accept", "Test Your Theory", "Uthek the Wise", DS, 36.3, 79.3, { id = 93045, lvl = 38 }),
          S("turnin", "Test Your Theory", "Nerlokh", SD, 20.8, 22.5, { id = 93045, lvl = 38 }),
          S("accept", "Saving Our Own", "Nerlokh", SD, 20.9, 22.5, { id = 93058, lvl = 42 }),
          S("accept", "Bone Burying", "Nerlokh", SD, 20.9, 22.5, { id = 93062, lvl = 42 }),
          S("do", "Saving Our Own", nil, SD, 43, 31.2, { id = 93058, lvl = 42, text = "Free Gelkis Captives in the Valley of Bones (around 43, 31.2)." }),
          S("do", "Bone Burying", nil, SD, nil, nil, { id = 93062, lvl = 42, text = "Use Uthek's Draenethyst Staff on 8 Haggard Bones in the Valley of Bones." }),
          S("turnin", "Saving Our Own", "Nerlokh", SD, 20.9, 22.7, { id = 93058, lvl = 42, unsure = true }),
          S("turnin", "Bone Burying", "Nerlokh", SD, 20.9, 22.7, { id = 93062, lvl = 42, unsure = true }),
          S("accept", "Checking Things Out", "Nerlokh", SD, 20.9, 22.7, { id = 93122, lvl = 43, unsure = true }),
          S("do", "Checking Things Out", nil, SD, nil, nil, { id = 93122, lvl = 43, text = "Look over the centaur sites around the forest." }),
          S("turnin", "Checking Things Out", "Nerlokh", SD, 20.9, 22.7, { id = 93122, lvl = 43, unsure = true }),
          S("accept", "Going Home", "Rokren", SD, 34.2, 77.9, { id = 93125, lvl = 43 }),
          S("do", "Going Home", nil, SD, nil, nil, { id = 93125, lvl = 43, text = "Escort Rokren out of the Outcast Hideaway." }),
          S("turnin", "Going Home", "Nerlokh", SD, 21.1, 22.8, { id = 93125, lvl = 43 }),
          S("accept", "Khan Jehn", "Nerlokh", SD, 21.1, 22.8, { id = 93128, lvl = 42 }),
          S("do", "Khan Jehn", nil, DS, nil, nil, { id = 93128, lvl = 42, text = "Kill the khan in the Magram village in Desolace." }),
          S("turnin", "Khan Jehn", "Uthek the Wise", DS, 36.3, 79.2, { id = 93128, lvl = 42 }),
        },
      },
      {
        title = "The Magram in the Valley", zone = SD, lvl = "40-43", side = true,
        story = "The Magram centaur respect strength and little else. Their scouts have found necromancers digging in the giant bones south of their lands, and Warug would rather crush the problem than understand it. Understanding it turns out to be the hard part.",
        steps = {
          S("accept", "Valley of Bones", "Warug", "Desolace", 75.0, 68.1, { id = 92841, lvl = 40, text = "This is the Magram side. If you worked for the Gelkis, right-click the Side line to skip this chain.", after = "A Conqueror's Crown", afterId = 92743 }),
          S("turnin", "Valley of Bones", "Orgrul", "Shen'dralas", 35.7, 12.7, { id = 92841, lvl = 40 }),
          S("accept", "Mountain of Bones", "Orgrul", SD, 35.7, 12.7, { id = 92844, lvl = 42 }),
          S("accept", "Outcast Necromancers", "Orgrul", SD, 35.7, 12.7, { id = 92846, lvl = 40, after = "Valley of Bones", afterId = 92841 }),
          S("do", "Mountain of Bones", nil, SD, 31.1, 22.7, { id = 92844, lvl = 42, text = "Gently Cursed Bone x426 (around 31.1, 22.7)." }),
          S("do", "Outcast Necromancers", nil, SD, 27.9, 25.7, { id = 92846, lvl = 40, text = "Kill Outcast Necromancer x6 (around 27.9, 25.7)." }),
          S("turnin", "Mountain of Bones", "Orgrul", SD, 35.7, 12.8, { id = 92844, lvl = 42 }),
          S("turnin", "Outcast Necromancers", "Orgrul", SD, 35.7, 12.8, { id = 92846, lvl = 40 }),
          S("accept", "Corrupting Tears", "Orgrul", SD, 35.7, 12.8, { id = 92847, lvl = 42 }),
          S("do", "Corrupting Tears", nil, SD, 41.6, 28.7, { id = 92847, lvl = 42, text = "Petrified Bark x3; Imbued Tears x3 (around 41.6, 28.7)." }),
          S("turnin", "Corrupting Tears", "Orgrul", SD, 35.8, 12.9, { id = 92847, lvl = 42 }),
          S("accept", "Proof of Concept", "Orgrul", SD, 35.8, 12.9, { id = 92873, lvl = 41 }),
          S("do", "Proof of Concept", nil, SD, 42.1, 14, { id = 92873, lvl = 41, text = "Well Cursed Bone x426 from Nascent Undead Ravager (around 42.1, 14)." }),
          S("turnin", "Proof of Concept", "Orgrul", SD, 35.7, 12.9, { id = 92873, lvl = 41 }),
          S("accept", "No Mercy for the Weak", "Orgrul", SD, 35.7, 12.9, { id = 92893, lvl = 42 }),
          S("accept", "Bone Raising", "Orgrul", SD, 35.7, 12.9, { id = 92894, lvl = 40 }),
          S("do", "No Mercy for the Weak", nil, SD, 49.2, 28.6, { id = 92893, lvl = 42, text = "Kill Gelkis Captive x5 (around 49.2, 28.6)." }),
          S("do", "Bone Raising", nil, SD, 47.9, 30.4, { id = 92894, lvl = 40, text = "Summon or slay 10 Haggard Bones; the Magram Necrokhan are around 47.9, 30.4." }),
          S("turnin", "No Mercy for the Weak", "Orgrul", SD, 35.7, 12.9, { id = 92893, lvl = 42 }),
          S("turnin", "Bone Raising", "Orgrul", SD, 35.7, 12.9, { id = 92894, lvl = 40 }),
          S("accept", "Bristleback Retreat", "Orgrul", SD, 35.7, 12.9, { id = 93066, lvl = 43 }),
          S("do", "Bristleback Retreat", nil, "Shen'dralas", 63.9, 22.0, { id = 93066, lvl = 43, text = "At Bristleback Retreat: 4 Nomads (64, 22), 6 Thornweavers (66, 25) and 6 Skullcrushers (62, 23)." }),
          S("turnin", "Bristleback Retreat", "Hagiak", SD, 59.1, 53.8, { id = 93066, lvl = 43 }),
          S("accept", "Long-Term Solutions", "Hagiak", SD, 59.2, 53.9, { id = 93072, lvl = 43 }),
          S("accept", "Threat of Starvation", "Hagiak", SD, 59.2, 54, { id = 93129, lvl = 43 }),
          S("do", "Long-Term Solutions", nil, SD, 37.3, 70.3, { id = 93072, lvl = 43, text = "Kill Outcast Scout x2; kill Outcast Marauder x6; kill Outcast Necromancer x8 (around 37.3, 70.3)." }),
          S("do", "Threat of Starvation", nil, SD, 29.5, 74.4, { id = 93129, lvl = 43, text = "Stolen Supplies x6 (around 29.5, 74.4)." }),
          S("turnin", "Long-Term Solutions", "Hagiak", SD, 59.2, 54, { id = 93072, lvl = 43 }),
          S("turnin", "Threat of Starvation", "Hagiak", SD, 59.2, 54, { id = 93129, lvl = 43 }),
          S("accept", "Return to Orgrul", "Hagiak", SD, 59.2, 54, { id = 93188, lvl = 43 }),
          S("turnin", "Return to Orgrul", "Orgrul", SD, 35.7, 12.8, { id = 93188, lvl = 43 }),
          S("accept", "Khan Jehn", "Orgrul", "Shen'dralas", 35.7, 12.8, { id = 93196, lvl = 42, after = "Return to Orgrul", afterId = 93188 }),
          S("turnin", "Khan Jehn", "Khan Jehn", "Desolace", 73.8, 73.8, { id = 93196, lvl = 42, after = "Return to Orgrul", afterId = 93188 }),
        },
      },
  }
  return arcs[i]
end
