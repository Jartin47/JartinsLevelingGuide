-- What the quests of the routes want that one buys, has made or gets at the auction house, and where that is.
-- Written by tools/foreverdb/gen_supplies.py. Do not edit by hand.
-- Data: ForeverDB.net (https://foreverdb.net), under GPL-3.0 with its attribution term: see NOTICE.txt.
local ADDON, ns = ...

-- [quest id] = "<item id>x<count><how> ...". How one gets it:
--   V sold without limit by a vendor in a city, v by vendors too, but none in a city is on record;
--   made by A alchemy, B blacksmithing, C cooking, E engineering, L leatherworking, T tailoring; N enchanting;
--   H a herb, M mined or smelted, S skinned; D dropped by many creatures. All can be had at the auction
--   house, but for what the innkeepers of Dry Times (116) sell. A * behind the letter: creatures at the quest's own
--   place drop it too, so gather or buy. ns.SupplyVendors has the places of the sellers, as far as they are known.
ns.QuestSupplies = {
  [16] = "159x1v", [103] = "814x5D*", [116] = "1941x1V 1942x1v 1939x1v",
  [339] = "2725x1D* 2728x1D* 2730x1D* 2732x1D*", [340] = "2734x1D* 2735x1D* 2738x1D* 2740x1D*",
  [341] = "2742x1D* 2744x1D* 2745x1D* 2748x1D*", [342] = "2749x1D* 2750x1D* 2751x1D*", [515] = "3388x1A",
  [535] = "3703x1v", [565] = "2997x1T 2321x1V 3719x1L", [713] = "3829x1A", [714] = "4389x1E", [716] = "2868x1B",
  [1073] = "2455x4A 2458x2A", [1203] = "3853x1B", [1218] = "3713x3V", [1371] = "4392x1E", [1644] = "2589x10D",
  [1648] = "2589x10D", [1712] = "3357x8H", [1838] = "3575x10M", [1921] = "2589x10D", [1948] = "1529x1D",
  [1961] = "2589x10D", [2199] = "2842x5M", [2609] = "3421x1V 3372x1V 4371x1E", [2746] = "4306x3D",
  [2948] = "2842x1M 1206x1D*", [2950] = "2842x1M 1206x1D*", [3501] = "10593x1D*", [3842] = "3825x2A",
  [4201] = "8846x4H", [4244] = "10561x1E", [4449] = "4306x15D*", [5247] = "12655x1N",
  [5518] = "14048x4T 8170x8S 14341x2V", [5801] = "12359x2M", [5802] = "12359x2M",
  [6026] = "12359x2M 11128x1B 10562x8E 10560x8E", [6123] = "2449x5H", [6128] = "2449x5H", [7626] = "9264x10A",
  [7627] = "14344x6N 11370x25M", [7628] = "15416x35S", [7630] = "12360x3A", [7642] = "8836x10H 14047x40D 12360x6A",
  [7646] = "12800x1D 18335x1D", [7667] = "12800x1D 18335x1D", [8256] = "7972x1D",
  [8410] = "7069x1D 7068x1D 7067x1D 7070x1D", [8419] = "14256x1D", [8420] = "14256x1D", [8554] = "4457x10C",
  [90854] = "15564x2L 15407x1L", [91564] = "10561x2E 11590x1E", [92433] = "250065x6C", [92749] = "4358x10E",
  [94434] = "2589x10D*", [94974] = "4304x4S 3575x12M", [94981] = "4304x4S 3575x12M", [95184] = "7964x8B",
  [95769] = "14048x6T", [95982] = "274971x10C", [96026] = "3241x10B", [96081] = "4338x20D*", [97119] = "250065x6C",
  [97168] = "12800x1D 18335x1D",
}

-- [item id] = its name in English, for when the game has not loaded the item yet
ns.SupplyNames = {
  [159] = "Refreshing Spring Water", [814] = "Flask of Oil", [1206] = "Moss Agate", [1529] = "Jade",
  [1939] = "Skin of Sweet Rum", [1941] = "Cask of Merlot", [1942] = "Bottle of Moonshine", [2321] = "Fine Thread",
  [2449] = "Earthroot", [2455] = "Minor Mana Potion", [2458] = "Elixir of Minor Fortitude", [2589] = "Linen Cloth",
  [2725] = "Green Hills of Stranglethorn - Page 1", [2728] = "Green Hills of Stranglethorn - Page 4",
  [2730] = "Green Hills of Stranglethorn - Page 6", [2732] = "Green Hills of Stranglethorn - Page 8",
  [2734] = "Green Hills of Stranglethorn - Page 10", [2735] = "Green Hills of Stranglethorn - Page 11",
  [2738] = "Green Hills of Stranglethorn - Page 14", [2740] = "Green Hills of Stranglethorn - Page 16",
  [2742] = "Green Hills of Stranglethorn - Page 18", [2744] = "Green Hills of Stranglethorn - Page 20",
  [2745] = "Green Hills of Stranglethorn - Page 21", [2748] = "Green Hills of Stranglethorn - Page 24",
  [2749] = "Green Hills of Stranglethorn - Page 25", [2750] = "Green Hills of Stranglethorn - Page 26",
  [2751] = "Green Hills of Stranglethorn - Page 27", [2842] = "Silver Bar", [2868] = "Patterned Bronze Bracers",
  [2997] = "Bolt of Woolen Cloth", [3241] = "Heavy Weightstone", [3357] = "Liferoot", [3372] = "Leaded Vial",
  [3388] = "Lesser Troll's Blood Elixir", [3421] = "Simple Wildflowers", [3575] = "Iron Bar",
  [3703] = "Southshore Stout", [3713] = "Soothing Spices", [3719] = "Hillman's Cloak",
  [3825] = "Elixir of Lesser Fortitude", [3829] = "Frost Oil", [3853] = "Moonsteel Broadsword",
  [4304] = "Thick Leather", [4306] = "Silk Cloth", [4338] = "Mageweave Cloth", [4358] = "Rough Dynamite",
  [4371] = "Bronze Tube", [4389] = "Gyrochronatom", [4392] = "Advanced Target Dummy",
  [4457] = "Barbecued Buzzard Wing", [7067] = "Elemental Earth", [7068] = "Elemental Fire",
  [7069] = "Elemental Air", [7070] = "Elemental Water", [7964] = "Solid Sharpening Stone",
  [7972] = "Ichor of Undeath", [8170] = "Rugged Leather", [8836] = "Arthas' Tears", [8846] = "Gromsblood",
  [9264] = "Elixir of Shadow Power", [10560] = "Unstable Trigger", [10561] = "Mithril Casing",
  [10562] = "Hi-Explosive Bomb", [10593] = "Imperfect Draenethyst Fragment", [11128] = "Golden Rod",
  [11370] = "Dark Iron Ore", [11590] = "Mechanical Repair Kit", [12359] = "Thorium Bar", [12360] = "Arcanite Bar",
  [12655] = "Enchanted Thorium Bar", [12800] = "Azerothian Diamond", [14047] = "Runecloth",
  [14048] = "Bolt of Runecloth", [14256] = "Felcloth", [14341] = "Rune Thread", [14344] = "Large Brilliant Shard",
  [15407] = "Cured Rugged Hide", [15416] = "Black Dragonscale", [15564] = "Rugged Armor Kit",
  [18335] = "Pristine Black Diamond", [250065] = "Savory Stag Sliders", [274971] = "Briny Seafood Stew",
}

-- [item id] = { { zone, x, y, name, side ("" = both), how many he has at a time (nil = no limit) }, ... }
ns.SupplyVendors = {
  [1939] = {
    { "Elwynn Forest", 43.9, 65.8, "Barkeep Dobbins", "Alliance" },
  },
  [1941] = {
    { "Stormwind City", 60, 76.9, "Roberto Pupellyverbos", "Alliance" },
  },
  [1942] = {
    { "Duskwood", 73.8, 44.2, "Barkeep Hann", "Alliance" },
  },
  [2321] = {
    { "Stormwind City", 53.4, 81.9, "Alexandra Bolero", "Alliance" },
  },
  [2449] = {
    { "Stonetalon Mountains", 47.6, 61.6, "Jeeda", "Horde" },
  },
  [2455] = {
    { "Elwynn Forest", 64.9, 69.3, "Dawn Brightstar", "Alliance" },
  },
  [3372] = {
    { "Undercity", 51.7, 75.3, "Algernon", "Horde" },
  },
  [3421] = {
    { "Stormwind City", 69.4, 71.5, "Bernard Gump", "Alliance" },
    { "Thunder Bluff", 49.6, 39.8, "Nida Winterhoof", "Horde" },
  },
  [3703] = {
    { "Hillsbrad Foothills", 62.7, 19, "Innkeeper Shay", "Horde" },
  },
  [3713] = {
    { "Ironforge", 46.4, 27.2, "Burbik Gearspanner", "Alliance" },
  },
  [4371] = {
    { "Stormwind City", 62.4, 30.3, "Billibub Cogspinner", "Alliance", 1 },
    { "Ironforge", 67.7, 43.4, "Gearcutter Cogspinner", "Alliance", 1 },
    { "Undercity", 75.7, 73.9, "Elizabeth Van Talen", "Horde", 2 },
  },
  [4389] = {
    { "Stormwind City", 62.4, 30.3, "Billibub Cogspinner", "Alliance", 1 },
    { "Ironforge", 67.7, 43.4, "Gearcutter Cogspinner", "Alliance", 1 },
    { "Undercity", 75.7, 73.9, "Elizabeth Van Talen", "Horde", 1 },
  },
  [14341] = {
    { "Stormwind City", 53.4, 81.9, "Alexandra Bolero", "Alliance" },
    { "Ironforge", 39.5, 34.1, "Bombus Finespindle", "Alliance" }, { "Orgrimmar", 63.2, 51.1, "Borya", "Horde" },
  },
}

-- { zone, x, y, name, side ("" = the neutral houses, a market of their own), players met him in Forever (else his
-- place is Classic's) }: one in each town
ns.Auctioneers = {
  { "Stormwind City", 61.2, 71.1, "Auctioneer Fitch", "Alliance", true },
  { "Ironforge", 24.5, 74, "Auctioneer Redmuse", "Alliance", true },
  { "Darnassus", 56.5, 52.2, "Auctioneer Tolon", "Alliance", true },
  { "Orgrimmar", 55.5, 64.7, "Auctioneer Wabang", "Horde", true },
  { "Undercity", 64.2, 35.7, "Auctioneer Naxxremis", "Horde", true },
  { "Thunder Bluff", 40.5, 52.4, "Auctioneer Stampi", "Horde", true },
  { "Stranglethorn Vale", 27.8, 77, "Auctioneer Kresky", "", false },
  { "Tanaris", 52, 29.7, "Auctioneer Beardo", "", false },
  { "Winterspring", 61.4, 37.2, "Auctioneer Grizzlin", "", false },
}
