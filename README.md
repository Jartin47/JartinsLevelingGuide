# Jartin's Leveling Guide

A story-first quest guide for **WoW Forever** (client 1.60.1). It leads you through quests in story order, arc by
arc, with a short spoiler-light "story so far" for each, keeps quests green or yellow, fills level gaps with quests
and dungeons instead of grinding. Works for every race and class on both factions, including the Skyborne. Its gear
suggestions are off for now, for every spec: the stat values behind them are still being measured.

Type `/jlg` in game. The tracker is on screen from the start: right-click it for its menu. The minimap button shows or hides it (left-click) and opens Options (right-click).

## What it looks like

**What to do now** stands in a box above the tracker, with your chapter and your trainer below it:

![The step box and the tracker](.github/images/tracker.png)

**The arrow** leads you there, and a click on **Active Targets** targets who you need:

![The arrow, with what to do under it](.github/images/arrow.png) ![Active Targets](.github/images/active-targets.png)

**The full guide** shows every chapter with its steps, ticked off as you go:

![The full guide](.github/images/full-guide.png)

## Install
1. Download the latest `JartinsLevelingGuide.zip` from Releases.
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns\` so you have `AddOns\JartinsLevelingGuide\JartinsLevelingGuide.toc`.
3. Restart the game and enable it on the AddOns screen. TomTom is optional (map waypoints).

The zip holds the addon only. The optional uploader (below) is a separate download from
[its own repository](https://github.com/Jartin47/JartinsLevelingGuide-Uploader).

Updating: delete the old `JartinsLevelingGuide` folder first, then unzip the new one. Your settings and progress
are kept (they are in the game's `WTF` folder).

## Help make the guide better: the uploader
Every copy of the guide learns while its player quests: who really gives each quest and who takes it, where the
objectives are, where the flight masters stand, what drops in each dungeon. The uploader sends what your copy has
learned to the guide's author, and later versions lead everyone to the right NPC and the right spot.

**The uploader is not in the addon's zip. It is a separate download:**
**[github.com/Jartin47/JartinsLevelingGuide-Uploader](https://github.com/Jartin47/JartinsLevelingGuide-Uploader)**

1. Open [its latest release](https://github.com/Jartin47/JartinsLevelingGuide-Uploader/releases/latest) and
   download the zip.
2. Unzip it and put the folder anywhere you like, your Desktop for example. It finds the game by itself, and asks
   you for the folder if it cannot. Only not into the addon's own folder: updating the addon replaces that folder.
3. Play, log out (or `/reload`), then start `Send my data` in that folder: a double-click on Windows,
   `Send my data.command` on a Mac, `sh "Send my data.sh"` in a terminal on Linux.

- **One double-click.** After playing, log out, open the uploader's folder and double-click `Send my data`. The
  first time it tells you what it is about to send and asks. It says every time what it found and what it sent.
- **Or set it once and forget it.** It offers to send by itself after you play. With your yes it stays running in the
  background, watches the guide's saved file and sends when the game has written it, at each logout and `/reload`.
  Leave the folder where it is. If you move it, run `Send my data` once from the new place.
- **Nothing about you is sent.** Only what the guide recorded about the game. No character, account or realm
  names, no chat, no gear or gold, and no record of where you have been or when you played. The one time in it is
  when the game last saved the guide's data (your last logout or `/reload`), so that the newest record counts.
- **Numbers from your fights, only if you want.** It asks once, apart from the rest, whether it may also send numbers
  from your combat log: damage, hits, misses, by spell and creature, for each day and dungeon. No names, and never a
  line of the log. They make the guide's advice on talents and gear better.
- **You bring your friends' finds along.** Copies of the guide swap data in game if you said yes to sharing, so
  your upload also carries what the players you met have found.
- **Yours may be the find that settles it.** A correction goes into the guide once two copies have seen the same
  thing. About 110 quest givers and hand-ins are still unconfirmed, and about 240 steps have no map spot yet.
- **Nothing is hidden.** The two programs are plain text you can open in Notepad, and the uploader's `README.txt`
  says exactly what is sent, where it goes and how to stop it.

The uploader is optional, and the guide works the same without it. It runs on Windows, and since its version 1.4.0 on a
Mac and on Linux, where nobody has tried it with the real game yet. There it needs PowerShell 7, Microsoft's free
program: if it isn't installed, the start file offers to fetch it into the uploader's own folder. What a Mac asks the
first time stands on [the uploader's page](https://github.com/Jartin47/JartinsLevelingGuide-Uploader).

## Details
```
INSTALL
1. Delete any old JartinsLevelingGuide folder from Interface\AddOns first. Your settings and progress are not in
   it: they stay in the game's WTF folder.
2. Unzip so you have a folder named JartinsLevelingGuide.
3. Put that folder in your Forever install's Interface\AddOns folder,
   e.g. ...\World of Warcraft\_forever_\Interface\AddOns\JartinsLevelingGuide\JartinsLevelingGuide.toc
4. Restart the game (a /reload is not enough the first time) and tick Jartin's Leveling Guide on the AddOns screen.
5. Optional: install TomTom for map waypoints. Without it the guide uses the built-in map pin plus its own arrow.

HELP MAKE THE GUIDE BETTER: THE UPLOADER (optional; Windows, Mac and Linux)
- Why: every copy of the guide learns while you quest: who really gives each quest and who takes it, where the
  objectives are, where the flight masters stand, what drops in each dungeon. The guide's routes are corrected with
  that. About 110 quest givers and hand-ins are still unconfirmed and about 240 steps have no map spot yet. A
  correction goes in once two copies of the guide have seen the same thing, and yours may be the second.
- Get it: the uploader is a program, so it is no part of the addon. Download it from
  github.com/Jartin47/JartinsLevelingGuide-Uploader (under Releases), unzip it and put the folder anywhere you
  like. It finds the game by itself, and asks you for the folder if it cannot. Only not into the addon's own
  folder: updating the addon replaces that folder.
- One double-click: play, log out (or /reload), then double-click "Send my data" in the uploader's folder. The
  first time it tells you what it is about to send and asks.
- On a Mac start "Send my data.command", on Linux type  sh "Send my data.sh"  in the folder. Both since the uploader's
  version 1.4.0, and nobody has tried them with the real game yet. They need PowerShell 7, Microsoft's free program: if
  it isn't installed, the start file offers to fetch it into the uploader's own folder. Its README.txt has the rest.
- Or set it once: it offers to send by itself after you play. With your yes it stays running in the background,
  watches the guide's saved file and sends when the game has written it, at each logout and /reload. Leave the
  folder where it is; if you move it, run "Send my data" once from the new place. "Automatic sending on or off" in
  the same folder ends that again.
- Numbers from your fights, only if you want: it asks once, apart from the rest, whether it may also send numbers
  from your combat log (damage, hits, misses, by spell and creature, for each day and dungeon). No names, and never
  a line of the log. After each send you find all of it in a file beside the program.
- Nothing about you is sent: only the data code that /jlg export shows. It holds what the guide recorded about the
  game (SHARING QUEST DATA below lists it) and a random install id. No character, account or realm names, no chat,
  no gear or gold, no record of where you have been or when you played. The one time in it is when the game last
  saved the guide's data (your last logout or /reload), so that the newest record counts.
- You bring your friends' finds along: a code holds what your copy heard from other copies in game as well as what
  it saw, so one upload carries the finds of everyone you swapped with.
- Nothing is hidden: the two programs are plain text you can open in Notepad, and the uploader's README.txt says
  exactly what is sent, where it goes (a form the guide's author owns) and how to stop it.

WHAT RUNS IN THE BACKGROUND (no button presses needed)
- Gear advisor. OFF FOR NOW, for every spec: the stat values behind it are still being measured, and some are far off.
  Until then no tooltip, chat message, window or quest reward says what is an upgrade. Options > Gear advice > "Show
  gear suggestions" turns it on all the same. Then, after login, level-ups, gear changes, talent changes and new loot,
  it re-scores your gear in small slices (a few milliseconds per frame, paused in combat).
  * Enhancement Shaman with a two-hander, from level 20: simulated fights against a same-level mob with the game's own
    numbers, and stat weights measured from them. The mob hits somebody else, as in a group, so Lightning Shield
    doesn't count.
  * Every other class and spec: stat weights per spec for your level (crit, hit, haste and expertise are worth less at
    low levels). These are estimates, not a simulation.
  * Hit and expertise count by what you would have without the item: what keeps you at the cap keeps its worth, and
    past the cap they count for little (hit still helps Fury warriors and rogues who fight with two weapons).
  * Weapons are compared as whole set-ups. A one-hander replaces your two-hander together with the best shield or
    off-hand item in your bags (the line says "with <its name>"), and a shield or off-hand item only counts beside a
    one-hander. A second weapon counts only if you can dual wield.
  * A weapon's speed counts where the spec's attacks care: slow for Arms, Retribution, Enhancement, hunters' ranged
    weapons and rogues' main hands, fast for an off hand with poison. Assassination and Subtlety prefer daggers. These
    figures were measured with ForeverDB.net's simulator.
  * Effects the figure leaves out are named: "(without its chance on hit)", "(without its Use effect)".
  * A difference under 0.3% is smaller than the estimate is exact. The tooltip then says "about the same", in grey: go by
    health and armor.
  * Bag items that beat what you wear get one chat message each. Every item tooltip shows a JLG line:
    DPS change for Enhancement, % change for other specs, and "(at level N)" for gear you can't wear yet.
- Story guide. Tracks your quest log and turn-ins and moves to the next step on its own.
- Export. Writes your character, gear, bags, talents, quests, rep, logs and the advisor's results to
  WTF\Account\<ACCOUNT>\SavedVariables\JartinsLevelingGuide.lua. The game only writes this file on logout or /reload.

WINDOWS AND BUTTONS
- Tracker: the window that is always there: the chapter you are in, what to do now, the next three steps, and what you
  must not miss. It scrolls (mouse wheel) and moves when dragged.
  * Step boxes stand above it and tell you exactly what to do. The first is the arrow's quest; the others, up to
    three, are quests of your log that can be done at the same time, with how far each one is.
  * A chapter's story is there when the chapter starts and folds away after its first step. Hold the mouse over the
    chapter's name to read it again, together with your progress and why the guide leads you where it does.
  * Right-click, Show, brings back what the window leaves out by itself: the story all the time, your experience, the
    zone and its levels, the explanations, the whole chapter with ticks, the gold Dungeon, Side and Story lines, the
    dungeon for your level, and the quests you've completed recently. The step boxes and the two panels below are
    turned off there as well. The gold Class line is always there, and so is a quest right beside your work.
  * Its size: drag the grip in either of its bottom corners. Or right-click it and pick a width and a height under
    Window size, or type /jlg size 400 500. /jlg size reset is the standard size again.
  * Its text size: right-click it, Text size (the menu's own letters follow). Options has it too, a step at a time,
    and /jlg text 15 sets any size from 8 to 24; the game's own is 10. One setting for all your characters.
  * It has no buttons of its own. Right-click it for the menu: mark the step done, skip it, undo, set a map waypoint,
    choose the zone to work in, a quest chain to follow, your class quests, the dungeons, the keys and attunements,
    clean up the quest log, which parts the window shows, the size of its text and of the window, the full guide, the
    talent planner, Options, hide the window.
  * A click on the step ticks a note or a travel step, on the gold Class, Dungeon and Side lines too. A quest's steps
    tick themselves.
  * Zone: the guide picks the zone for you. Choose one in the menu and the guide works there first, from whichever of
    your routes has a step open there; orange and red quests still wait. Your choice stays until you pick "Automatic"
    again.
  * Quest chains and Class quests: the menu lists every chain of your routes by zone, the ones with a quest in your
    log first, and your class's chains. Follow one and it is the guide at once, below your level or above it: the
    window goes by its name and progress, and leads you to a quest it needs first. The story's own step waits on a
    "Story" line until the chain is done or you pick "Stop following". Skip a chain, or bring a skipped one back. When
    the game doesn't offer the chain's next quest at your level yet, the window says from which level it does, the
    story goes on meanwhile, and at that level the chain has the line again.
- Floating arrow: a small arrow that points the way to your next objective, with the distance to walk and about how
  long the whole way takes. Its color shows how well you are headed: green straight ahead, yellow to the side, red
  behind you. Within 10 yards of somebody you are sent to (a quest giver, a trainer, an innkeeper, a shop, a flight
  master) a golden border slowly pulses around it. Drag it anywhere; lock or resize it in Options. When it can't point
  (in an instance, or on another continent with no known boat), it shows what to do instead, such as "Travel to
  Feralas". When one part of a quest is finished and another is done elsewhere, it goes on to that one. /jlg arrow
  brings it back if it's hidden and says what it's pointing at; /jlg arrow reset moves it back to the top of the
  screen.
- Finding the step's NPC and enemies:
  * Active Targets: a small window with a button for everybody you have to target or talk to in the zone you are in.
    First whoever the arrow leads to, a flight master too. Then the others to talk to, the nearest first: whoever has
    a quest for you or takes one back close by, whom an objective sends you to or has you escort, a seller, an
    innkeeper, your trainer. Then the creatures. A click targets the one nearest to you and puts a raid mark on them,
    which your group sees too. There are eight buttons at most. Seven of them have a mark, each its own, since the
    skull is never used. A poster or a grave has no button: the game can't target those.
  * Active Items: a button for each item of yours that a quest in hand wants used. A click uses it, as from your bags.
    The game doesn't let such buttons change in a fight, so both windows catch up when it ends. Drag them anywhere.
  * Find the Gems (Uldaman): when you hold all three gems, the guide tells you once, with an Ok button, to use Talvash's
    Phial of Scrying before you fight Archaedas.
  * Marks: when the NPC to talk to, an enemy the step asks for, or one that carries an item it asks for comes near (a
    name plate, under your mouse, or your target), the guide draws a mark over it: a star for the NPC, a cross,
    square, moon and so on for enemies. Only you see them. They sit on the game's name plates, so turn those on (the V
    key for enemies). A unit that carries a raid mark keeps that instead.
  * Targeting key: give "Target the guide's NPC or enemy" a key in the game's Key Bindings (under Jartin's Leveling
    Guide), or put /click JLGTargetButton in a macro. One press targets the step's NPC or enemy if it is close enough
    and, while you are out of combat, puts a real raid mark on it. (An addon can neither target nor place a raid mark
    by itself: the game takes those only from a key press or a click.)
  * The game's quest tracker: when the quest of the guide's step is tracked there, the guide makes it the focused one.
    Options > Finding things can also add the quest when it isn't tracked; that is off unless you turn it on, because
    on this client a quest added by an addon can make the game's tracker stop updating in a fight until you /reload.
- Quests that start from something you loot: when one can drop where you are working, the tracker says what to look out
  for. It sends you out to farm a drop only when a whole chain or a dungeon's quests hang on it.
- Nothing finished is left behind: before the arrow leads you out of a zone it takes you to what you can hand in
  there, or close by on your way, whichever chapter it belongs to. Within a zone it never walks you away from
  someone who would take a finished quest right beside you. What the quest's chapter goes on with in that zone
  comes first as well. If that is a lot, or another storyline has more for you there, the guide asks first. Your
  answer holds until you are done there; right-click, "Go on with the story now", leaves sooner.
  Near the hand-in of a finished quest whose chapter you have moved on from, the gold Side line shows it. With a full
  quest log the guide leads you to the nearest hand-ins first, or names a quest you could abandon: a grey one, one
  you skipped a step of, or the lowest of many dungeon quests. A quest you skipped the rest of isn't offered again.
  With ten dungeon quests or more in the log, its last five places are kept for the story.
- Work near you comes first: when the next step leads away and a quest in your log is done near you or on your way, the
  arrow leads there before. What you have started it stays on until it is done; only someone right beside you who takes
  a finished quest comes in between. Right-click, "Leave this for later", goes on without it.
- Quests that belong together are done together. When someone near you or on your way offers a quest the guide will need
  in this zone anyway, the arrow goes there first, so you never make the trip twice. The story still comes in its order.
  While you work, the tracker lists the other quests of your log that are done in the same place or want the same
  creatures under "At the same time", and marks those creatures too. Everything you hold for that area is finished
  before the arrow leaves it.
- The arrow only leads to what you can do now: never to a quest the game doesn't offer you yet. A quest for something
  that is crafted, bought or found by chance never holds it up. It waits in your log, the tracker names what it wants
  while you are in a town, and once you have it the arrow leads to the hand-in. Where nobody has written down the place
  of a quest's work, the arrow takes the game's own mark on your map.
- Under the ground: where a quest is done in a cave or mine below the spot on your map, the arrow leads to the way in,
  through the passages and out again, and the tracker names the cave and where its entrance is. A pin you set on the map
  marks the entrance too, until you are inside. This covers 69 caves and mines, from the Fargodeep Mine to the caves
  under Sunnyglade ("Jump down the hole").
- When you die, the target stays what it was until you are alive again, whatever happens around you. Only your own clicks
  in the tracker's menu change it. As a ghost the arrow leads you back to your corpse, or to the door of the dungeon you
  died in, and once you are alive again back to your target.
- Elite quests: when the arrow turns to one while you are alone, a message across the screen says that it is time to
  look for a group. The tracker names the other elite quests of your log in that zone, so one group does them all.
- Clean up the quest log (right-click the tracker): the quests the guide makes no trip for any more, each with the
  reason. One that has gone grey, or that you skipped, has a tick when nothing is done for it yet. What has progress,
  came from a drop, waits for a very rare one or isn't in the guide is listed without a tick, so it stays unless you
  say so. What you let go isn't offered again. Finished quests and those the guide comes back to aren't in the list at
  all. With five free places or fewer in your log the guide asks whether the ticked ones may go. It never abandons
  anything without a click of yours.
- Quests beside your work: when an optional quest is done right where you are working, the gold Side line offers it while
  you are there (The Cook in the Cage during The Second Rebellion, for one). Quests that hang on a rare drop are left out.
- Options: right-click the minimap button, type /jlg options, or find it in the game's AddOns settings.
- Minimap button: left-click shows or hides the tracker, Shift-click for the guide panel, right-click for Options. Drag it
  around the minimap.

QUEST AUTOMATION (all off until you turn it on in Options)
- Auto accept quests, and auto turn in finished quests.
- "Only automate quests in the story guide" (on by default) keeps it to the guide's quests. Of those, auto accept takes
  green and yellow ones, plus dungeon quests of any color. An orange or red quest you take yourself.
- While the gear suggestions are off (they are for now), the guide never picks a reward where there is a choice, and
  marks none. With "Auto pick the best quest reward" on, the chat says once per quest that the choice is yours. A quest
  with one reward or none is handed in as ever. The next two options work only with the gear suggestions on.
- Auto pick the best reward: takes the choice that's the biggest upgrade for your spec (the combat simulator for
  Enhancement Shaman, stat weights for every other spec), or the one that sells for most if nothing is an upgrade.
  It takes nothing before it has looked at your gear (a few seconds after login) and the game has loaded every reward.
- "Point out the best reward" (on by default) only puts a blue border around it and names it in chat.
- "Turn on combat logging when I log in" does what typing `/combatlog` does, at every login. The game writes the file to
  its Logs folder; the guide sends it nowhere, and nobody deletes it but you.
- Hold Shift when you talk to an NPC to skip automation for the whole conversation. You can let go of it to read.

SHARING
- Share the zipped JartinsLevelingGuide folder. It works for every class and race on both factions; each player's
  settings, progress and collected data stay in their own WTF folder.

THE STORY GUIDE
- Covers the starting zones for every race (Elwynn, Dun Morogh, Teldrassil, Zephras Isle, Durotar, Mulgore,
  Tirisfal) and levels 12-60 for Alliance and Horde.
  - 12-30 Alliance: Westfall, Loch Modan, Darkshore, Redridge, Duskwood, the Wetlands and Ashenvale.
  - 12-30 Horde: the Barrens, Silverpine, Stonetalon, Ashenvale, Hillsbrad (Tarren Mill) and Thousand Needles.
  - 30-50: Hillsbrad, Alterac, Arathi, Stranglethorn, Desolace, Riverglades, Dustwallow, Swamp of Sorrows, Badlands,
    Tanaris, Feralas, the Hinterlands and the Searing Gorge, with Dalaran, Krol'dok, Uldaman and Zul'Farrak arcs.
    Desolace has both sides' camps (Nijel's Point, Ghost Walker Post, Shadowprey), its coast, and the two centaur
    clans as side arcs. The Riverglades run from 36 to 47 for each side: Farholde or Rog'mar, the ruins of
    Sunnyglade, the ogres of Bolder'ok, Twilight's Shroud, and the goblins and pirates of Powderfuse Port.
  - Chains run in the order the game gives them: a quest that opens only after another is handed in comes
    after it in the guide, from the starting zones up (checked against ForeverDB's quest links).
  - The zones of 20-40 also have their extra quests, as side chapters: The Legend of Stalvan, Morbent's Bane, the
    Tests of Dorn Plainstalker, the Shimmering Flats and its racers' errands, the sigils of Stromgarde, The Green
    Hills of Stranglethorn, the errands and bounties of each town. At 40 the Side line sends each race home for
    its riding lesson and first mount. They show on the gold Side line (right-click, Show) while you
    are in their zone, never hold the story up, wait for the story quest they follow, and fill a level gap
    before a dungeon is suggested.
  - Each race starts its 10-20s at home: Westfall for Humans and Skyborne, Loch Modan for Dwarves and Gnomes,
    Darkshore for Night Elves, the Barrens for Orcs, Trolls, Tauren and Skyborne, Silverpine for the Forsaken.
    The other zones of the bracket stay open to fill level gaps.
  - 40-49, both factions: Shen'dralas, the Shen'dralar forest south of Desolace, with the Gelkis and Magram chains
    as side arcs.
  - 50-60, both factions: Un'Goro, Felwood, Azshara, the Burning Steppes, the Blasted Lands, both Plaguelands,
    Winterspring and Silithus, then Mount Hyjal (56-60: Ketharas's grove, the Shrine of Aviana, the summit, and
    each faction's own camp), ending with the Fallen Hero.
  - Shen'dralas and Mount Hyjal have no Forever zone guide yet, so they're built from ForeverDB's quest data: givers,
    turn-ins and spots that players have seen in Forever. Data from ForeverDB.net.
  - Every route's quest givers, turn-ins and spots were checked against the same data: when Forever players saw a
    quest start or end with someone else, or somewhere else, the guide follows what they saw.
- The guide is broken down by zone, each with its level range: Durotar (1-12), the Barrens (10-20) and so on.
- Class quests for every class and race, 1-60: Defensive Stance and the Whirlwind weapon, Redemption, Verigan's Fist
  and the warhorse, your first pet, the Blade of Cunning, poisons and Ravenholdt, priest robes and race spells, the
  four totems and the Tempest's weapons, mage robes and orbs, every warlock demon and both mounts, and the druid forms.
  * They run beside the story on a gold "Class" line in the tracker and never hold it up. The
    tracker's menu (right-click, Class quests) follows or skips a chain. The Route tab lists your chains
    under the story.
  * Class quests are never skipped as outleveled, and they wait for the level they open at.
  * If you already know the spell a chain teaches (Bear Form, Summon Voidwalker, Defensive Stance...), the guide
    reads your spellbook and counts that chain as done, so characters made before installing aren't sent back.
- Story side arcs (like the Defias Brotherhood) show on a gold "Side" line the same way.
- Quests are grouped into story arcs (Southshore Under Siege, The Syndicate's Web, Hammerfall, Rog'mar...).
  Each arc opens with a short, spoiler-light "story so far". The tracker's menu (Show) folds it away.
- Chains of quests that share one name (Farren's Proof is three quests) are walked part by part: the first by
  its name, each later one with a note for taking it and a note for handing it in, which tick themselves.
- The first time the guide leads you to a zone, a few spoiler-light words about it stand above the chapter's.
- The guide asks before it leaves a storyline that still has something for you: Yes, No, Always Yes or Always No. Until
  you answer, the arrow stays where it is. Whenever the target changes by itself, "New target: ..." shows across the
  screen, and under the arrow's distance stands what to do there ("Talk to ...", "Turn in ...").
- The tracker shows the current step with its quest's objectives, and the next few.
- Some quests need a thing from one place at another: a key and its cage, a lure and the spot for it. The arrow leads to
  the key first and then to the cage, and your bags say which of the two is next.
  * Where it can be at several spots, like the Unstable Mana Rifts of Shen'dralas, the arrow goes on to the next spot by
    itself when you have been at one for 20 seconds without a fight and without anything new in your bags.
  * Where the last part of such a quest counted somewhere else for a character of yours, the arrow leads your other
    characters there.
  * Phantasmal Problems asks you to die, and the guide says so. A Hardcore character never sees that quest here,
    and neither does anybody whose game does not say whether the character is one.
- Quest levels and colours. Every quest shows its level in its difficulty colour ([~33] means estimated until you
  see the quest in your log or at the quest giver; the addon learns real levels as you play, for all characters).
  * Green and yellow quests are guided.
  * Orange and red open-world quests (solo or group) are held back until they turn yellow.
  * Grey (outleveled) quests are skipped, unless you already hold them.
  * Dungeon quests are the exception: you may be sent to pick them up while orange or red, but the dungeon run itself
    is only suggested once you're within two levels of its range.
  * When choosing the next story arc, the guide prefers one whose quests are already green.
- Zones above your level. The arrow leads you round zones that begin more than two levels above yours, and past no guards
  of the other side, wherever there is a way round. A quest with no such way to it waits until you are high enough, and
  the lists say why ("from level 46: the way leads through Felwood"). When every way out leads through one, the tracker
  says so before you set out.
  * Sometimes a dangerous road is worth it, such as the one through Stranglethorn Vale to the boat in Booty Bay. The guide
    estimates how many deaths each way costs you at your level, and how much time those take. It leads you the dangerous
    way only when that still saves three minutes and you can expect two deaths at most. With more than two it does so only
    when the safe way has as many or more. The tracker warns you before you set out; right-click it to
    take the safe way. Options has a switch for it.
- Level gaps are filled with quests, never grinding: first green/yellow quests from your other story routes, then
  the dungeon for your level. If nothing fits, the tracker tells you the level at which the story goes on.
- Dungeons. Every dungeon from Ragefire Chasm (13) to Stratholme has a chapter of its own: all of its quests for your
  side and class, the quests that lead up to them, and who takes them (data from ForeverDB.net; the list of quests was
  checked against the addon Dungeon Journal by Exehn). They give a lot of experience and gear, so the tracker has a gold
  Dungeon line for them (right-click, Show; the run itself is always said): the next quest to pick up while you are near its giver, the run once you hold its quests, and
  the hand-ins afterwards. A dungeon quest whose giver stands right beside your way comes first, and so do the
  dungeon's own quests once you are inside. In the tracker's menu, Dungeons lists each one's quests and how many you
  have; from there you can follow a dungeon from its first lead-in to its last hand-in, or skip its quests. Both can be
  switched off in the options. A dungeon whose door is inside the other side's capital isn't offered.
  * When a dungeon is ready for you, from two levels below its range and once you are high enough to be offered its
    quests, the guide asks: "You are ready to complete ..."
    while there is something to pick up or to unlock outside, orange and red quests too, and "You have all the quests
    for ..." when you only have to go in. Of several dungeons the lowest comes first. Below the question stands which
    quests are still open. A quest that needs a run of another dungeon first counts only once that run is done.
  * Yes: the arrow leads to the quests without crossing the world twice, to the dungeon, and then from hand-in to
    hand-in in the quickest order. Your story goes on where it was. No: the guide asks again at your next login,
    until all of its quests are grey. After three No's in a row the other dungeons wait for your next login too, and
    come first then.
  * Quests that start inside a dungeon are a reason to go back: the guide asks once you can take them.
  * A dungeon you follow yourself (right-click the tracker, Dungeons) leads first to everything that can be done
    outside for its quests, the nearest first, and then to the run. After a run the arrow doesn't lead back in for a
    quest that starts from a drop you didn't find: a message names it, and you can follow the dungeon again for it.
    A quest that only leads to one of the dungeon's (Tran'rek leads to Scarab Shells) is taken along where you pass its
    giver. Once you have the other quest the game no longer offers it, and the guide drops it.
    It never leads to a quest the game doesn't offer at your level. When only such quests are left, a message names
    the level, and the guide asks about the dungeon again when it is time.
  * Once you have all its quests and the arrow turns to the dungeon, a message across the screen says that it is time to
    look for a group, once a run. The tracker keeps a line with how many your group still needs until you are inside.
  * One run isn't always enough. When all but some counting is done in there (7 of 10 artifacts), a message says so before
    you leave. Outside, with your group still together, the guide asks whether you want to run it again now. Yes: the
    arrow stays at the dungeon and the hand-ins wait. No: hand in what is finished and go on, and at your next login the
    question names what is left ("Only ... is left for ...").
  * Some of these quests are done in front of the dungeon, in the yard or the caves before its portal. They go with the
    run: before you go in, and when you come out the arrow stays with them until they are finished, as long as your
    group is there with you.
- Keys and attunements. In the tracker's menu, Keys & Attunements lists the twelve keys to dungeons and raids: what each
  opens, who needs it, its quests with how far you are, or who has it. You can follow a key's quests from there.
  * The quests for the keys to the City of Dalaran and to Scholomance are a part of what those dungeons ask of you first.
  * The quests for Onyxia's Lair have a question of their own from the level they fit (everyone in the raid needs the
    Drakefire Amulet). It comes back at each login until you have the amulet, at level 60 too.
  * A key that only opens a shortcut or a side door gets one line in the tracker while you are in that dungeon without it.
- Quests you finished before installing the guide count as done: the guide knows the quest number of every quest in its
  routes (about 3,500) and asks the game which of them your character has completed.
- Quests are told apart by those numbers, never by their names. Many chains have several parts with one name (Call of
  Water has nine); the guide walks them part by part, each with its own giver, place and hand-in.
- XP. The tracker shows level, % into the level, XP to next level, rested XP, XP per hour (after 5 minutes of play)
  and roughly how many quests to level (from what your last turn-ins brought you, the kills on the way included).
- Steps marked "(story extra)" are optional lore quests. Turn them off under Settings if you want a leaner route.
- Class steps (like the Shaman Call of Air chain) only show for that class.
- "go" and "note" steps can't be detected automatically. Press Done when you've done them. (A note that stands for
  the rest of a quest chain ticks itself once the game says the chain's last quest is complete.)
- Some turn-in NPCs couldn't be confirmed from Forever sources (fewer now, after the ForeverDB check); those steps say
  so, and any turn-in of that quest counts.

AUTOMATIC DATA COLLECTION (nothing to do)
- As you play, the addon records each quest's giver and turn-in NPC with their exact spots, its real level,
  its objectives, and where your objectives progressed (where the mobs and items really are). It also records
  flight masters and innkeepers as you talk to them: their name and number, where they stand and which side's
  characters they talked to. An inn the guide didn't know is one it can suggest as your home from then on. Where the
  game names nobody who gives a quest, the guide notes the spot where you picked it up.
- The guide uses this straight away: waypoints, the arrow and step text switch to the real spots, and estimated
  levels (~) become real ones. It's saved account-wide in WTF\Account\<ACCOUNT>\SavedVariables\JartinsLevelingGuide.lua,
  which is what the guide's author uses to correct the routes. /jlg status shows how many quests have been recorded.
- For the guide's talent builds it also keeps numbers about your character and your fights: your character sheet
  as you level (stats, talent ranks, what your gear adds in sum), the numbers in your spells' tooltips, how often
  your attacks hit, miss or crit against creatures of each level and for how much, what creatures hit you for,
  their health, the experience a kill gives (with the levels of those in your group, and the number of the map or
  dungeon), and the last sixty fights as they went. No names and no items. These numbers stay on your PC: they are
  no part of the export code and are shared with nobody.
  /jlg measure off turns the counting off, /jlg measure clear empties it.

TRAVEL: THE ARROW TAKES THE QUICKEST WAY
- The guide times whole trips and takes the quickest: on foot over the roads, by the flight paths you know, by
  boat, zeppelin, skycutter and the Deeprun Tram (never mage portals), in any combination. With a Goblin Transponder in
  the bags, the Horde's transporter from Booty Bay to Gnomeregan counts too.
- The label under the arrow says what to do now and next ("Flight path at Ironforge, fly to Menethil Harbor, then
  the boat to Theramore"). Point at the arrow for the whole trip, leg by leg, with about how many minutes each takes.
- On foot it leads along the roads, in their middle, where creatures beside them would attack you, and straight across
  the open ground where nothing does. It goes round mountains, walls, water and cliffs, through gates and over bridges. It
  leads through water only where the way by land is much longer, all the more where creatures in it would attack you. In
  the six big cities it leads along the streets, straight across a hall, up stairs and by the lifts. It takes you up to
  Thunder Bluff only when there is something for you up there, else past it on the ground. Off the roads it goes
  round creatures that are dangerous for you when the way round is short, and past no guards of the other side where there
  is another way: at the Great Lift the Alliance takes the east elevator. The arrow turns little by little as you go. The
  Badlands have no roads: there it leads over the open ground and round the mountains. Options has a switch for all of it
  ("Lead round what is in the way").
- In a zone whose highest level is below yours the arrow leads straight to your objective, on or off the road, through
  creatures that are no danger to you. Mountains, walls, water and cliffs stay in the way as before, gates, passes and
  bridges are used, and a city's streets too. Elites close to your level and the other side's guards it still goes round.
- Under the distance stands about how long the way takes: the whole of it, with flights, ships and the wait for them.
- A quest with several parts is done in the order that is quickest from where you are, up to the hand-in, in one zone or
  in several (Storm, Earth, and Fire has four parts, on two continents). The tracker shows where each part is, with a
  gold > at the one the arrow leads to.
- New flight paths: when a flight path you don't know would shorten your next trips by more time than fetching it takes,
  the arrow leads to its flight master first, and the tracker says how much it saves. It also stops at one who stands
  right beside your way (15 seconds at most). It never leads you out of a zone while your next step is in it. Skip the
  step to leave one out, or switch all of it off in Options.
- What your quests want from a city: some quests ask for things that are crafted, sold or found in the auction house.
  While you are in a capital city, the arrow leads to the auctioneer and the vendors there for what you lack for one of
  the next five quests of your guide, and the tracker lists it with the numbers. It never leads you to a city for that.
  What you buy at the auction house comes by mail, so the arrow leads to a mailbox next, once you have opened one in
  that city. Skip the step to go on without it: the quest then waits in your log until you have it. All of it can be
  switched off in Options.
- Your Hearthstone, a Shaman's Astral Recall and the teleports of mages and druids count too. When one is ready and saves
  enough (four minutes for the stone, one for a spell; for a Shaman with Astral Recall one for the stone too), the arrow
  says so. Walk on without it and it shows the road again. When the place you are going to lies in the zone you are in and
  the road there is more than four times as long as the straight line, a Hearthstone, recall or teleport that leads out of
  that zone and away from the place has to beat the straight line too: a road that long may be a mistake in the map.
  In a town where a home would save you at least four minutes more on the way ahead than the one you have, the arrow leads
  to the innkeeper and says "Set your hearthstone at ... (or skip this step)". Right-click the tracker, Skip this step, to
  leave it out: that inn isn't offered again while your home stays where it is.
- Your trainer: near a flight master the guide asks whether to go and train when what you could learn saves you more time
  than the way takes, and it leads to the trainer you reach the fastest. One that lies on your way gets a line in the
  tracker instead. How much each skill is worth at your level comes from the guide's own combat simulators.
- Learning to ride: at level 40, with 92 gold and honored with your own people, the guide asks whether you want to train
  riding now, and says how much travel a mount saves your race and class on the way to 60. Yes: the arrow leads to your
  riding trainer and through the quests that give your first mount, then back to what you were doing. No: it asks again
  at your next login. Paladins and Warlocks are asked at 40 whatever they carry, since their class quest teaches riding
  for free. Which of the first mounts to take is yours to say. Options has a switch for the question.
- A place with one way in is entered through it: for someone in the City of Dalaran the arrow leads to the entrance
  (Alterac Mountains 20.2, 79) first, and on from there.
- Walking distances, the map of where one can walk, flights with the times players measured, and the ships are data from ForeverDB.net; where every
  zone sits on its continent comes from the game's own map. Which flight paths you know it learns as you play:
  when you find a new one, and from the flight map. The game tells the old ones only at a flight master, so open
  the flight map once on each continent; the tracker reminds you when that could save a long walk.

TALENT PLANNER
- /jlg talents (or Options > Talents) opens your class's three trees, read from the game (on Forever, from its
  talent tree's three groups). Point at a talent to read what it does: at the rank you have, at the next one and at
  the rank you planned. Left-click plans a point, right-click takes
  it back, in the order you'll take them. "From my talents" starts from what you have. "Guide's build" loads a
  leveling build for your class, one point per level from 10 to 60. The builds are the guide's own: its combat
  simulators, built on the game's own data, tried each spec's talents for the order that levels quickest. Your
  class's leveling spec comes first (click again for the next); a spec without a build is still being worked out.
- The tree with most planned points is your future spec. With the box under the trees ticked, the guide goes by it: the
  talent advice and, once the gear suggestions are on, tooltips, bag upgrades, quest rewards and dungeon alerts, so you
  keep what you'll want later.
  The talent advice in the Character tab follows your plan's order. With nothing planned it follows the guide's
  build for the spec you're playing, once that spec has one (before your first point: the build offered first).

DUNGEON GEAR ALERTS (only with the gear suggestions on; without them the tracker names the dungeon's quests alone)
- Inside a dungeon the tracker lists the gear to watch for: upgrades for your (planned) spec seen dropping there,
  the guide's own picks, and the dungeon's quests. The guide remembers what drops in each dungeon as you and
  your group loot (items only, never who got them), so the list grows the more you run.

SHARING QUEST DATA WITH OTHER PLAYERS (you choose)
- On your first login the guide asks once whether to share. Say yes and it swaps the quest data it has collected
  with other players who also run the guide, so everyone's waypoints get better faster. Say no and it
  neither sends nor receives anything. Change your mind any time: Options > Sharing, or /jlg share on | off.
  Off stops at once, also in the middle of a swap.
- Who it swaps with:
  * your group and your guild;
  * players of your faction that you target or mouse over: one tiny hidden message each, at most once an hour
    per player. Someone without the guide never sees or hears it. Options > Sharing switches this part off:
    then a stranger's copy gets no answer from yours either, and nothing it sends is taken in;
  * the guide's author, when one of the author's characters is online.
  Every copy passes on what it has heard as well as what it saw (marked as heard), so a find travels from
  player to player and reaches everyone, the author included. That is how the guide's routes get corrected.
- What is shared: quest titles, ids and levels, quest giver and turn-in NPC names and spots, objective spots,
  flight master spots, and the travel and loot data the guide learns for the arrow and the tracker:
  where each zone sits on its continent map, where flight paths are, the boat and zeppelin dock spots learned
  from rides, and which items were seen dropping in each dungeon (item number and how often, nothing more).
  Nothing else: no character names, chat, gear, which flight paths you know, or where you have been.
  What you saw yourself always comes first. Where you haven't seen a quest giver, a hand-in or a quest's work
  yourself, other players' word only leads you once two of them say the same, and each character counts once.
  The same goes for docks and for where a zone lies on its continent. Where a flight path is, the game's own map
  says; only for one that it doesn't show is a single player's word enough.
  /jlg share forget drops everything other copies told yours and keeps what you saw.
- What a greeting tells: before two copies swap, yours says which version of the guide you have, how many quests it
  knows and which zones it has data for. Your guild and your group's copies get that at login and when a group forms,
  a player you target or mouse over when their copy answers. Nobody sees it in chat.
- How: hidden addon messages (addons can't reach the internet), at the pace the game allows an addon (ten at
  once, then one a second), never in combat. A long record crosses in pieces, over as many meetings as it
  takes, and nothing is sent twice. Each player is counted by a random number made by the addon, never by
  name. So that nobody counts twice under two such numbers, your copy keeps a small number made from the
  sender's name, for up to 1,000 senders. It is not a name and is never sent. Somebody who had your saved file
  and a list of names could check which of them fit.
  /jlg status shows quests known, received from others and shared, how many map placements, flight path
  spots, dock spots and dungeon drops came from others, and how many hellos went out.
- By hand: /jlg export shows everything your copy has recorded as a code made of letters and digits (a long
  record comes as several parts, with a Next part button). Press Ctrl+C and paste it to the guide's author
  at forms.gle/oQCDgwnpdmfdC45J9 (one part per answer), or to a friend, who reads it with /jlg import. A code
  holds the same quest data as above, the guide's version, the random number of your copy and the time it was made.
  Three things are in the code alone, for the guide's author, and are never swapped in game: the innkeepers you talked
  to (name, number, spot, and whether Alliance or Horde characters did), the spot where you picked up a quest that
  had no giver the guide could name, and up to four more spots where you made progress on a part of a quest, beside the
  one that is swapped.
  Of the places in one code yours counts as one player's word, whatever it passes on from others.
- The uploader (optional) sends that same code to that same form for you: see HELP MAKE THE GUIDE
  BETTER near the top. The guide leaves the code in its saved file when the game saves (logout or /reload).
  To stop it writing the code: Options > Sharing > "Keep my data ready for the uploader". /jlg status shows
  when it was made.

COMMANDS
/jlg              open or close the panel (Route, Character, Settings)
/jlg tracker      show or hide the tracker
/jlg menu         open the tracker's menu at your mouse
/jlg size         say the tracker's size (/jlg size 400 500 sets it, /jlg size reset is the standard 320 x 180)
/jlg text         say the tracker's text size (/jlg text 14 sets it, 8 to 24; /jlg text reset is the game's own, 10)
/jlg target       say which key targets the step's NPC or enemy, or how to set one
/jlg arrow        show the arrow and say what it points at (/jlg arrow off hides it, /jlg arrow reset moves it back)
/jlg snap         save a snapshot now (still needs /reload or logout to reach the file)
/jlg status       one-line status, including data sharing
/jlg talents      open the talent planner
/jlg share        ask group and guild for quest data now (/jlg share on | off to switch sharing)
/jlg share forget drop what other players' copies told yours; what you saw yourself stays
/jlg export       show everything your copy has recorded as a code to copy and send
/jlg import       read a code another player made with /jlg export
/jlg measure      what the guide has counted of your fights, for its talent builds (/jlg measure off | on | clear)
/jlg class        mark the Class line's step done (/jlg class skip skips that chain)
/jlg side         mark the Side line's step done (/jlg side skip skips that arc)
/jlg reset        reset this character's manual Done / Skip marks

LIMITS
- Tooltip parsing expects the English client.
- Stat weights are leveling values from my models, not combat logs (so the gear suggestions are off for now). The
  Enhancement simulator is the most detailed.
- The figures leave out chance on hit, Use and unusual Equip effects (the tooltip says so) and set bonuses.
- Quest coordinates come from ForeverDB.net's data and community guides for Forever and may be a few yards off.
  If a step is wrong, press Skip and let the addon's author know which one so it can be fixed.
- About 240 steps say what to do but have no map spot, because no source gives one yet. The addon learns the
  spot when you do the quest, and the quest log has the counts.

LICENCE AND CREDITS
- Free software under the GNU General Public License, version 3: use it, share it and change it. If you share a
  changed version, share it under the same licence. LICENSE.txt in the addon's folder has the full text. There
  is no warranty.
- Data from ForeverDB.net (https://foreverdb.net): who gives and takes each quest and where, where a quest's
  parts are done, levels, who carries what, and travel times. Parts of it come from QuestieDB and CMaNGOS
  classic-db (both GPL-3.0).
- NOTICE.txt in the addon's folder names every source and its licence.
```

## Development
- This repository holds the addon as it is released. The tests, the tools that build its data and the combat
  simulators the talent builds come from are kept apart for now.
- The uploader has a repository of its own (github.com/Jartin47/JartinsLevelingGuide-Uploader), so that no zip
  of the addon holds a program.

## Licence
GPL-3.0 (version 3 of the GNU General Public License): see `LICENSE`. Copyright (C) 2026 Jartin.

Data from ForeverDB.net (https://foreverdb.net), which publishes it under GPL-3.0 with an attribution term: if you
reuse any of it, keep that credit and the lines in the data files that start `-- Data: ForeverDB.net`.
`JartinsLevelingGuide/NOTICE.txt` names every source and its licence.
