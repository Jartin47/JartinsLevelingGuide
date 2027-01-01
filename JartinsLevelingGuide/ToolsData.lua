-- ToolsData.lua: quests where something has to be got in one place and is used in another: a key and its cage, a lure and the place to lay it out.
-- The quest log only counts the end of it, so the arrow led to one of the two places ("The guide has the wrong position for Sharpbeak's cage it should be
-- at 53.40, 66.98 in the hinterlands", the owner, 2026-12-31: it stayed with Hexx, who has the key). Tools.lua reads this.
-- Data: ForeverDB.net (https://foreverdb.net), under GPL-3.0 with its attribution term: see NOTICE.txt.
-- Data: CMaNGOS classic-db, under GPL-3.0: which item it is, who or what has it, and the spot where it is used (see NOTICE.txt). Sharpbeak's cage: the
-- owner's own reading in Forever.
-- quest id -> its stages in order. A stage with get is done once that item is in your bags (n of it, or one of into, which it is made into); one with quest
-- once you hold that quest; the first that isn't done is where the arrow leads. The last one has neither: there it is used.
--   name: the item's; from: who has it, to be killed; pick: who has it, to be pick-pocketed; talk: whom to talk to; or say: what to do, in words
--   use: the item to use there (Active Items); also: another one; bags: it is done in your bags, wherever you are
--   after: what is left to do once it has been used up (Ishamuhale comes when the carcass is laid out). The log counts only that, wherever it was done:
--   so what this copy finds doesn't move the tool's own place (Tools.lua, spotIn)
--   line: the quest log counts it too, in the line with this word; spots: its places, x and y being the first, to: what comes after it;
--   none: the words once nothing was at one of those places (Tools.lua, watch)
--   brief: shorter words for the line under the arrow
--   giver: it lies beside who gives the quest: taken before the arrow leads away from there (Nav.lua, atWork)
--   open: out in the open, though the quest's other places lie in the cave beside it (Caves.lua)
--   owner: the place is the owner's own reading in Forever: what this copy finds doesn't move it (Tools.lua, spotIn)
--   keep: nor does it here, where the log may count at another place than the one the tool is used at
--   till: it is used up bit by bit, by the lines with this word
-- A row's part: the line of the quest log it is about, where there are others. first: only until one line of the quest is done (a key for each).
-- log: its stages look at the quest log themselves, and after the last one the quest's own places count.
local _, ns = ...
local AL, AV, BA, DS, EP, FE, HB = "Alterac Mountains", "Ashenvale", "The Barrens", "Darkshore", "Eastern Plaguelands", "Feralas", "Hillsbrad Foothills"
local HI, MG, SM, ST, TG, WP = "The Hinterlands", "Moonglade", "Stonetalon Mountains", "Stranglethorn Vale", "Tirisfal Glades", "Western Plaguelands"
local SD = "Shen'dralas"
local REMULOS = { use = 15883, say = "Put the two halves together at the Shrine of Remulos", zone = MG, x = 35.9, y = 41.5, keep = true }
local BAUBLE = {
  { get = 15877, name = "Shrine Bauble", say = "Pick up a Shrine Bauble on the bottom of Lake Elune'ara", zone = MG, x = 52.9, y = 48.5 },
  { use = 15877, say = "Use the Shrine Bauble at the Shrine of Remulos", zone = MG, x = 35.9, y = 41.5 },
}
ns.QuestTools = {
  [28] = BAUBLE, [29] = BAUBLE, -- Trial of the Lake
  [30] = { -- Trial of the Sea Lion
    { get = 15882, name = "Half Pendant of Aquatic Endurance", say = "Take the Half Pendant of Aquatic Endurance from the lockbox under water", zone = "Silverpine Forest", x = 29.6, y = 29.5 },
    { get = 15883, name = "Half Pendant of Aquatic Agility", say = "Take the Half Pendant of Aquatic Agility from the lockbox under water", zone = BA, x = 56.7, y = 8.3 },
    REMULOS,
  },
  [272] = { -- Trial of the Sea Lion
    { get = 15882, name = "Half Pendant of Aquatic Endurance", say = "Take the Half Pendant of Aquatic Endurance from the lockbox under water", zone = "Westfall", x = 17.9, y = 33.0 },
    { get = 15883, name = "Half Pendant of Aquatic Agility", say = "Take the Half Pendant of Aquatic Agility from the lockbox under water", zone = DS, x = 48.9, y = 11.3 },
    REMULOS,
  },
  [498] = { first = true, -- The Rescue
    { get = 3467, name = "Dull Iron Key", from = "Jailor Eston", zone = HB, x = 79.5, y = 41.6 },
    { get = 3499, name = "Burnished Gold Key", from = "Jailor Marlgen", zone = HB, x = 79.5, y = 40.6 },
  },
  [882] = { -- Ishamuhale
    { get = 10338, name = "Fresh Zhevra Carcass", from = "Zhevra Charger;Zhevra Runner;Zhevra Courser", zone = BA, x = 60.2, y = 31.6 },
    { use = 10338, say = "Lay out the Fresh Zhevra Carcass at the dead tree", after = "Kill Ishamuhale and loot his fang", zone = BA, x = 59.9, y = 30.2 },
  },
  [924] = { -- The Demon Seed
    { get = 4986, giver = true, name = "Flawed Power Stone", say = "Take a Flawed Power Stone beside Ak'Zeloth", zone = BA, x = 62.3, y = 20.0 },
    { use = 4986, say = "Bring the Flawed Power Stone to the Altar of Fire before it expires", zone = BA, x = 48.0, y = 19.1 },
  },
  [1026] = { -- Raene's Cleansing: the Iron Shaft
    { get = 5475, name = "Wooden Key", from = "Withered Ancient;Crazed Ancient", zone = AV, x = 55.1, y = 33.1 },
    { say = "Open the Worn Chest with the Wooden Key", zone = AV, x = 54.4, y = 35.3 },
  },
  [1089] = { -- The Den
    { get = 5687, name = "Gatekeeper's Key", say = "Take the Gatekeeper's Key from the Gatekeeper's Hold", zone = SM, x = 29.9, y = 15.4, open = true },
  },
  [1136] = { -- Frostmaw
    { get = 5810, name = "Fresh Carcass", from = "Mountain Lion;Hulking Mountain Lion", zone = AL, x = 32.1, y = 82.8 },
    { use = 5810, say = "Lay out the Fresh Carcass at the Flame of Uzel", after = "Kill Frostmaw and loot his mane", zone = AL, x = 37.5, y = 66.3 },
  },
  [1182] = { -- Goblin Sponsorship
    { get = 5851, name = "Cozzle's Key", from = "Foreman Cozzle", zone = ST, x = 42.7, y = 18.4 },
    { say = "Open Cozzle's Footlocker with his key", zone = ST, x = 43.4, y = 20.3 },
  },
  [1195] = { -- The Sacred Flame
    { get = 5867, name = "Etched Phial", from = "Laughing Sister", zone = AV, x = 59.2, y = 57.0 },
    { use = 5867, say = "Fill the Etched Phial at the moonwell", zone = AV, x = 60.2, y = 72.9 },
  },
  [1858] = { -- The Shattered Hand
    { get = 7208, name = "Tazan's Key", pick = "Gamon", zone = "Orgrimmar", x = 54.0, y = 67.9 },
    { use = 7209, say = "Open Tazan's Satchel in your bags", bags = true },
  },
  [1948] = { part = "bolt charged bramble", -- Items of Power
    { get = 7273, n = 10, name = "Witherbark Totem Stick", from = "Witherbark Shadow Hunter;Witherbark Headhunter;Witherbark Axe Thrower", zone = "Arathi Highlands", x = 69.4, y = 80.7 },
    { use = 7273, say = "Use the Witherbark Totem Sticks at the Stone of Outer Binding", after = "Take the Bolt Charged Bramble", zone = "Arathi Highlands", x = 52.0, y = 50.7 },
  },
  [2879] = { -- The Stave of Equinex: once round the monolith
    { get = 9258, name = "Byltan Essence", say = "Take the Byltan Essence from the Flame of Byltan", zone = FE, x = 38.5, y = 15.7 },
    { get = 9257, name = "Samha Essence", say = "Take the Samha Essence from the Flame of Samha", zone = FE, x = 40.5, y = 12.6 },
    { get = 9256, name = "Imbel Essence", say = "Take the Imbel Essence from the Flame of Imbel", zone = FE, x = 39.9, y = 9.3 },
    { get = 9255, name = "Lahassa Essence", say = "Take the Lahassa Essence from the Flame of Lahassa", zone = FE, x = 37.8, y = 12.1 },
    { use = 9263, say = "Use Troyas' Stave at the Equinex Monolith", zone = FE, x = 38.8, y = 13.1 },
  },
  [2932] = { -- Grim Message
    { get = 9320, n = 20, into = { 9319 }, name = "Witherbark Skull", from = "Witherbark Hideskinner;Witherbark Venomblood", zone = HI, x = 31.1, y = 57.4 },
    { get = 9319, name = "Nimboya's Laden Pike", use = 15002, say = "Use Nimboya's Pike to put the 20 skulls on it", zone = HI, x = 31.9, y = 58.0 },
    { use = 9319, say = "Plant Nimboya's Laden Pike in Hiri'watha", zone = HI, x = 31.9, y = 58.0 },
  },
  [2994] = { -- Saving Sharpbeak
    { get = 9472, name = "Hexx's Key", from = "Vile Priestess Hexx", zone = HI, x = 59.5, y = 78.3 },
    { say = "Open Sharpbeak's Cage with Hexx's Key", zone = HI, x = 53.40, y = 66.98, owner = true },
  },
  [3062] = { -- Dark Heart
    { get = 9530, name = "Horn of Hatetalon", from = "Northspring Windcaller;Northspring Harpy;Northspring Slayer;Northspring Roguefeather", zone = FE, x = 39.2, y = 13.0 },
    { use = 9530, say = "Blow the Horn of Hatetalon", after = "Kill Edana Hatetalon and loot her heart", zone = FE, x = 40.6, y = 8.5 },
  },
  [3909] = { -- The Videre Elixir: Gregan has a quest of his own for it
    { quest = 4041, or_ = 11242, talk = "Gregan Brewspewer", say = "Ask Gregan Brewspewer for a Videre Elixir", zone = FE, x = 45.1, y = 25.5 },
    { get = 11242, name = "Evoroot", say = "Pick up an Evoroot", zone = FE, x = 44.5, y = 10.0 },
    { talk = "Gregan Brewspewer", say = "Bring Gregan Brewspewer the Evoroot", zone = FE, x = 45.1, y = 25.5 },
  },
  [4763] = { -- The Blackwood Corrupted
    { get = 12347, name = "Filled Cleansing Bowl", use = 12346, say = "Fill the Empty Cleansing Bowl at Auberdine's moonwell", zone = DS, x = 37.8, y = 44.0 },
    { get = 12342, name = "Blackwood Grain Sample", say = "Take a Blackwood Grain Sample from the stores", zone = DS, x = 50.6, y = 35.0 },
    { get = 12343, name = "Blackwood Nut Sample", say = "Take a Blackwood Nut Sample from the stores", zone = DS, x = 51.8, y = 33.5 },
    { get = 12341, name = "Blackwood Fruit Sample", say = "Take a Blackwood Fruit Sample from the stores", zone = DS, x = 52.8, y = 33.4 },
    { use = 12347, say = "Use the Filled Cleansing Bowl at the bonfire", after = "Kill Xabraxxis and take the talisman from his Demon Bag", zone = DS, x = 52.4, y = 33.4 },
  },
  [5096] = { -- Scarlet Diversions
    { get = 12814, name = "Flame in a Bottle", say = "Take a Flame in a Bottle from the Box of Incendiaries", zone = WP, x = 26.6, y = 56.2 },
    { use = 12814, also = 12807, say = "Burn the Scarlet command tent with the Flame in a Bottle", after = "Plant the Scourge Banner by the tent", zone = WP, x = 40.7, y = 52.0 },
  },
  [6022] = { -- To Kill With Purpose
    { get = 15447, n = 7, name = "Living Rot", from = "Hate Shrieker;Gibbering Ghoul;Unseen Servant;Scourge Warder", zone = EP, x = 52.4, y = 58.4 },
    { use = 15454, say = "Use the Mortar and Pestle on the 7 Living Rot, which lasts ten minutes", bags = true },
  },
  [6395] = { -- Marla's Last Wish
    { get = 16333, name = "Samuel's Remains", from = "Samuel Fipps", zone = TG, x = 36.7, y = 61.6 },
    { use = 16333, say = "Bury Samuel's Remains at Marla's Grave", zone = TG, x = 31.2, y = 65.1 },
  },
  [93450] = { -- Phantasmal Problems: "you have to pick up the Unfinished Masterwork Sword at the quest giver. Do this before leaving the area"; "you have to
    -- die with the Unfinished Masterwork Sword in your inventory and release spirit. the easiest way to die is to jump off the platform right next to
    -- the quest giver. You do have to resurrect though before handing it in" (the owner, 2026-12-31). Not for Hardcore characters: dies, in the routes
    { get = 258734, into = { 258735, 271992 }, giver = true, name = "Unfinished Masterwork Sword", say = "Take the Unfinished Masterwork Sword beside Vindael", zone = SD, x = 42.1, y = 78.8, owner = true },
    { say = "Die on purpose with the sword in your bags: jump off the platform beside Vindael, then release your spirit",
      brief = "Jump off the platform beside Vindael: dying is meant here", zone = SD, x = 42.1, y = 78.8, owner = true },
  },
  [93444] = { part = "baited", -- Bait the Beast
    { get = 274151, name = "Tender Nightsaber Haunch", from = "Nightsaber Guardian", zone = "Mount Hyjal", x = 71.5, y = 38.0 },
    { use = 274151, say = "Bait Ghansurok with the Tender Nightsaber Haunch", zone = "Mount Hyjal", x = 68.4, y = 19.2 },
  },
  -- Powering the Pylons. "And you have to do it in order, sieve, crystals, pylons. You need 8 crystals to repair both pylons"; "Coalesced Mana Crystals
  -- come from running through the little blue balls that appear around the unstable mana rifts. There was a rift at 38, 46"; "There's another
  -- unstable mana rift at 45.6, 37.4" (the owner, 2026-12-31)
  [96018] = { log = true,
    { get = 255662, line = "mana sieve", name = "Mana Sieve", say = "Take the Mana Sieve in the temple", zone = SD, x = 45.9, y = 78.1, owner = true },
    { get = 255667, n = 8, till = "repaired", name = "Coalesced Mana Crystal", say = "Run through the blue balls around a Mana Rift: Coalesced Mana Crystals",
      zone = SD, x = 45.6, y = 37.4, spots = { { 45.6, 37.4 }, { 38, 46 }, { 45.2, 54.1 } }, to = { 44.1, 34.8 }, none = "Look for an Unstable Mana Rift in the area on your map" },
  },
  [99258] = { log = true, -- Mana Mania
    -- (done by the kill alone: "If we're lucky, you'll have a fight on your hands", says its giver. The rifts: two from the owner's
    -- words, the first from their own fight; 46.1, 56.4 in a player's record is close to it, and 46.5, 68.9 only the middle of the area the game draws)
    { use = 286648, also = 286647, say = "Throw the Depleted Crystal Heart into an Unstable Mana Rift", none = "Look for an Unstable Mana Rift in the area on your map",
      zone = SD, x = 45.2, y = 54.1, spots = { { 45.2, 54.1 }, { 45.6, 37.4 }, { 38, 46 } }, to = { 45.9, 78.2 } },
  },
}
-- the numbers of those NpcIds.lua has no number for
for name, id in pairs({ ["Hate Shrieker"] = 8541, ["Unseen Servant"] = 8538, ["Scourge Warder"] = 8525, ["Withered Ancient"] = 3919, ["Crazed Ancient"] = 3834, ["Samuel Fipps"] = 1919, ["Witherbark Hideskinner"] = 2651, ["Witherbark Venomblood"] = 2652, ["Gamon"] = 6466, ["Jailor Eston"] = 2427, ["Jailor Marlgen"] = 2428 }) do
  if not ns.NpcIds[name] then ns.NpcIds[name] = id end
end
