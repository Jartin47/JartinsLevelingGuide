-- FlightNames.lua: the flight masters by the number of their flight path: { name, the number of the NPC }.
-- Data: CMaNGOS classic-db (https://github.com/cmangos/classic-db), see NOTICE.txt: who stands at each flight path in Classic, and their numbers. 16 of
-- the names were held against Forever's own client: the same. Gretchen Mayberry of the Riverglades is new in Forever: her name and number are the client's own.
-- Not known yet: Rog'mar (3203) and Mount Hyjal's two (559, 3242). Whoever opens a flight map teaches the guide who stands there (Collector.lua), and that
-- comes first (Flights.lua, Fl.master).
local _, ns = ...
ns.FlightNames = {
  [2] = { "Dungar Longdrink", 352 }, [4] = { "Thor", 523 }, [5] = { "Ariena Stormfeather", 931 }, [6] = { "Gryth Thurden", 1573 },
  [7] = { "Shellei Brondir", 1571 }, [8] = { "Thorgrum Borrelson", 1572 }, [10] = { "Karos Razok", 2226 }, [11] = { "Michael Garrett", 4551 },
  [12] = { "Felicia Maline", 2409 }, [13] = { "Zarise", 2389 }, [14] = { "Darla Harris", 2432 }, [16] = { "Cedrik Prose", 2835 },
  [17] = { "Urda", 2851 }, [18] = { "Gringer", 2858 }, [19] = { "Gyll", 2859 }, [20] = { "Thysta", 1387 }, [21] = { "Gorrik", 2861 },
  [22] = { "Tal", 2995 }, [23] = { "Doras", 3310 }, [25] = { "Devrak", 3615 }, [26] = { "Caylais Moonfeather", 3841 }, [27] = { "Vesprystus", 3838 },
  [28] = { "Daelyshia", 4267 }, [29] = { "Tharm", 4312 }, [30] = { "Nyse", 4317 }, [31] = { "Thyssiana", 4319 }, [32] = { "Baldruc", 4321 },
  [33] = { "Teloren", 4407 }, [37] = { "Baritanas Skyriver", 6706 }, [38] = { "Thalon", 6726 }, [39] = { "Bera Stonehammer", 7823 },
  [40] = { "Bulkrek Ragefist", 7824 }, [41] = { "Fyldren Moonfeather", 8019 }, [42] = { "Shyn", 8020 }, [43] = { "Guthrum Thunderfist", 8018 },
  [44] = { "Kroum", 8610 }, [45] = { "Alexandra Constantine", 8609 }, [48] = { "Brakkar", 11900 }, [49] = { "Sindrayl", 10897 },
  [52] = { "Maethrya", 11138 }, [53] = { "Yugrek", 11139 }, [55] = { "Shardi", 11899 }, [56] = { "Breyk", 6026 }, [58] = { "Andruk", 11901 },
  [61] = { "Vhulgra", 12616 }, [62] = { "Silva Fil'naveth", 11800 }, [63] = { "Bunthen Plainswind", 11798 }, [64] = { "Jarrodenus", 12577 },
  [65] = { "Mishellena", 12578 }, [66] = { "Bibilfaz Featherwhistle", 12596 }, [67] = { "Khaelyn Steelwing", 12617 }, [68] = { "Georgia", 12636 },
  [69] = { "Faustron", 12740 }, [70] = { "Vahgruk", 13177 }, [71] = { "Borgus Stoutarm", 2299 }, [72] = { "Runk Windtamer", 15178 },
  [73] = { "Cloud Skydancer", 15177 }, [74] = { "Lanie Reed", 2941 }, [75] = { "Grisha", 3305 }, [76] = { "Gorkas", 4314 },
  [77] = { "Omusa Thunderhorn", 10378 }, [79] = { "Gryfe", 10583 }, [80] = { "Bragok", 16227 }, [3276] = { "Gretchen Mayberry", 257087 },
}
