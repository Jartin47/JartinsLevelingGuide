-- TalentPaths.lua: the guide's own leveling talent builds, one point per level from 10 to 60.
-- Worked out with the guide's combat simulators (tools/sim in the guide's repository) on the game's own data
-- tables: for each spec the build, and the order of its points, that levels a character quickest in the model.
-- A spec that is missing has not been worked out yet. pick = the build offered first (the class's leveling
-- spec once it is there). split = the points by tree. order = talent name, points, talent name, points, ...
-- in the order the points are spent. The talent planner (Talents.lua) matches the names to the game's own
-- talents. Built by tools/sim/addon_builds.py from tools/sim/addon_builds.json: do not edit by hand.
local _, ns = ...
ns.TalentPaths = {
  WARRIOR = {
    { name = "Arms", tree = "Arms", pick = true, own = true, points = 51, split = "33/16/2",
      order = {
        "Improved Rend", 3, "Deflection", 2, "Improved Overpower", 2, "Improved Charge", 1,
        "Improved Tactical Mastery", 3, "Anger Management", 1, "Deep Wounds", 3, "Spearing Strike", 1,
        "Two-Handed Weapon Specialization", 3, "Impale", 1, "Sweeping Strikes", 1, "Bloodthrill", 2,
        "Weaponmaster", 2, "Improved Slam", 1, "Weaponmaster", 3, "Impale", 1, "Mortal Strike", 1, "Cruelty", 5,
        "Unbridled Wrath", 5, "Enrage", 5, "Improved Charge", 1, "Blood Craze", 1, "Improved Bloodrage", 2,
        "Improved Slam", 1,
      } },
  },
  PALADIN = {
    { name = "Retribution", tree = "Retribution", pick = true, own = true, points = 51, split = "18/0/33",
      order = {
        "Benediction", 5, "Conviction", 3, "Improved Judgement", 2, "Pursuit of Justice", 2,
        "Sanctified Judgement", 3, "Sacred Arbiter", 1, "Two-Handed Weapon Specialization", 3, "Seal of Command", 1,
        "Vengeance", 3, "Vindication", 2, "Champion of the Light", 5, "Divine Strength", 5, "Reverence", 2,
        "Improved Seals", 3, "Holy Conduit", 2, "Improved Seals", 2, "Purifying Power", 2, "Divine Precision", 1,
        "Oath of Light", 1, "Vindication", 1, "Repentance", 1, "Unsealed Wrath", 1,
      } },
  },
  HUNTER = {
    { name = "Beast Mastery", tree = "Beast Mastery", pick = true, own = true, points = 51, split = "31/20/0",
      order = {
        "Deadly Aspects", 5, "Focused Fire", 2, "Improved Aspect of the Monkey", 3, "Pathfinding", 2,
        "Unleashed Fury", 5, "Summon Hawk", 1, "Ferocity", 2, "Bestial Discipline", 2, "Lethal Attacks", 5,
        "Careful Aim", 5, "Ferocity", 3, "Frenzy", 3, "Efficiency", 5, "Trueshot Aura", 1, "Frenzy", 2,
        "Improved Stings", 3, "Hawk Eye", 1, "Bestial Swiftness", 1,
      } },
  },
  ROGUE = {
    { name = "Combat", tree = "Combat", pick = true, own = true, points = 51, split = "3/31/17",
      order = {
        "Efficient Strikes", 2, "Coup de Grace", 3, "Precision", 3, "Deflection", 3, "Riposte", 1, "Endurance", 2,
        "Lightning Reflexes", 1, "Flawless Execution", 1, "Aggression", 3, "Weapon Expertise", 1,
        "Dual Wield Specialization", 2, "Blade Flurry", 1, "Weapon Expertise", 1, "Malice", 3,
        "Lightning Reflexes", 1, "Flash of Steel", 5, "Adrenaline Rush", 1, "Setup", 3, "Opportunity", 2,
        "Dirty Deeds", 2, "Camouflage", 3, "Serrated Blades", 2, "Premeditation", 1, "Initiative", 2,
        "Ghostly Strike", 1, "Initiative", 1,
      } },
  },
  PRIEST = {
    { name = "Shadow", tree = "Shadow", pick = true, own = true, points = 51, split = "17/3/31",
      order = {
        "Wand Specialization", 2, "Spirit Tap", 5, "Shadow Reach", 2, "Shadow Focus", 5, "Improved Mind Blast", 3,
        "Shadow Weaving", 3, "Improved Mind Blast", 2, "Silence", 1, "Vampiric Embrace", 1, "Mind Flay", 1,
        "Improved Mind Flay", 2, "Darkness", 5, "Shadowform", 1, "Twilight Focus", 3, "Twin Disciplines", 5,
        "Martyrdom", 2, "Mental Strength", 1, "Meditation", 3, "Mental Strength", 4,
      } },
  },
  SHAMAN = {
    { name = "Enhancement", tree = "Enhancement", pick = true, own = true, points = 51, split = "8/34/9",
      order = {
        "Thundering Strikes", 5, "Mental Dexterity", 3, "Improved Lightning Shield", 2, "Shamanistic Focus", 1,
        "Anticipation", 3, "Improved Lightning Shield", 1, "Stormstrike", 1, "Improved Ghost Wolf", 2, "Flurry", 2,
        "Improved Stormstrike", 2, "Spirit Weapons", 1, "Mental Quickness", 2, "Maelstrom Weapon", 5,
        "Rage of the Farseer", 1, "Tidal Focus", 5, "Mindfulness", 3, "Flurry", 3, "Convection", 5,
        "Call of Flame", 3, "Totemic Focus", 1,
      } },
    { name = "Elemental", tree = "Elemental", own = true, points = 51, split = "32/11/8",
      order = {
        "Convection", 5, "Elemental Alacrity", 3, "Call of Flame", 3, "Elemental Focus", 1, "Concussion", 3,
        "Eye of the Storm", 3, "Concussion", 2, "Call of Thunder", 1, "Lightning Overload", 3, "Tidal Focus", 5,
        "Mindfulness", 3, "Elemental Reach", 2, "Elemental Fury", 4, "Lightning Mastery", 1, "Thundering Strikes", 5,
        "Ancestral Knowledge", 5, "Shamanistic Focus", 1, "Elemental Fury", 1,
      } },
    { name = "Restoration", tree = "Restoration", own = true, points = 51, split = "0/13/38",
      order = {
        "Tidal Focus", 5, "Mindfulness", 3, "Totemic Focus", 2, "Water Shield", 1, "Ancestral Healing", 3,
        "Totemic Focus", 1, "Mana Tide Totem", 1, "Tidal Mastery", 4, "Healing Way", 3, "Nature's Swiftness", 1,
        "Tidal Mastery", 1, "Purification", 5, "Riptide", 1, "Ancestral Knowledge", 5, "Thundering Strikes", 5,
        "Shamanistic Focus", 1, "Guardian Totems", 2, "Restorative Totems", 5, "Totemic Focus", 2,
      } },
  },
  MAGE = {
    { name = "Frost", tree = "Frost", pick = true, own = true, points = 51, split = "12/0/39",
      order = {
        "Precision", 2, "Improved Frostbolt", 5, "Frostbite", 3, "Ice Lance", 1, "Ice Shards", 1,
        "Frost Channeling", 3, "Shatter", 3, "Ice Shards", 4, "Arctic Reach", 1, "Fingers of Frost", 2,
        "Winter's Chill", 4, "Cold Snap", 1, "Ice Barrier", 1, "Improved Cone of Cold", 3, "Wand Specialization", 2,
        "Arcane Resilience", 3, "Missile Barrage", 2, "Arctic Reach", 1, "Arcane Concentration", 5,
        "Winter's Chill", 1, "Frost Warding", 2, "Precision", 1,
      } },
  },
  WARLOCK = {
    { name = "Demonology", tree = "Demonology", pick = true, own = true, points = 51, split = "12/31/8",
      order = {
        "Improved Corruption", 2, "Unholy Power", 5, "Fel Vitality", 3, "Demonic Energies", 2, "Demonic Aegis", 2,
        "Improved Sayaad", 3, "Demonic Brand", 1, "Decimation", 2, "Demonic Sacrifice", 1, "Demonic Brand", 1,
        "Demonic Knowledge", 3, "Soul Link", 1, "Improved Corruption", 2, "Demonic Brand", 1,
        "Master Demonologist", 5, "Bane", 5, "Cataclysm", 1, "Demonic Pact", 1, "Destructive Reach", 2,
        "Improved Corruption", 1, "Suppression", 5, "Improved Bane of Agony", 2,
      } },
  },
  DRUID = {
    { name = "Feral", tree = "Feral Combat", pick = true, own = true, points = 51, split = "9/31/11",
      order = {
        "Ferocity", 5, "Furor", 3, "Feral Swiftness", 2, "Sharpened Claws", 2, "Savage Fury", 2,
        "Heart of the Wild", 5, "Naturalist", 5, "Furor", 1, "Predatory Strikes", 3, "Blood Frenzy", 2,
        "Leader of the Pack", 1, "Genesis", 5, "Nature's Majesty", 2, "Nature's Reach", 2, "Natural Instinct", 2,
        "Predatory Discipline", 1, "Furor", 1, "Rend and Tear", 5, "Natural Shapeshifter", 1, "Feral Charge", 1,
      } },
  },
}
