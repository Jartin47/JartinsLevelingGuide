# Jartin's Leveling Guide

A story-first quest guide for **WoW Forever** (client 1.60.1). It leads you through quests in story order, arc by
arc, with a short spoiler-light "story so far" for each, keeps quests green or yellow, fills level gaps with quests
and dungeons instead of grinding, and gives gear advice for every class and spec. Works for every race and class
on both factions, including the Skyborne.

Type `/jlg` in game. The tracker is on screen from the start: right-click it for its menu. The minimap button shows or hides it (left-click) and opens Options (right-click).

## Install
1. Download the latest `JartinsLevelingGuide-<version>.zip` from Releases.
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

1. Open that page, click **Code**, then **Download ZIP**.
2. Unzip the folder anywhere inside the game folder (the one that holds `WTF` and `Interface`), for example
   `World of Warcraft\_forever_\JartinsLevelingGuide-Uploader`. Not into the addon's own folder: updating the
   addon replaces that folder.
3. Play, log out (or `/reload`), then double-click `Send my data` in that folder.

- **One double-click.** After playing, log out, open the uploader's folder and double-click `Send my data`. The
  first time it tells you what it is about to send and asks.
- **Or set it once and forget it.** It offers to send by itself each time you sign in to Windows, at most once in
  20 hours. Say yes and there is nothing left to do.
- **Nothing about you is sent.** Only what the guide recorded about the game. No character, account or realm
  names, no chat, no gear or gold, and no record of where you have been or when you played.
- **You bring your friends' finds along.** Copies of the guide swap data in game if you said yes to sharing, so
  your upload also carries what the players you met have found.
- **Yours may be the find that settles it.** A correction goes into the guide once two copies have seen the same
  thing. About 110 quest givers and hand-ins are still unconfirmed, and about 240 steps have no map spot yet.
- **Nothing is hidden.** The two programs are plain text you can open in Notepad, and the uploader's `README.txt`
  says exactly what is sent, where it goes and how to stop it.

The uploader is optional and for Windows. The guide works the same without it.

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

HELP MAKE THE GUIDE BETTER: THE UPLOADER (optional, Windows)
- Why: every copy of the guide learns while you quest: who really gives each quest and who takes it, where the
  objectives are, where the flight masters stand, what drops in each dungeon. The guide's routes are corrected with
  that. About 110 quest givers and hand-ins are still unconfirmed and about 240 steps have no map spot yet. A
  correction goes in once two copies of the guide have seen the same thing, and yours may be the second.
- Get it: the uploader is a program, so it is no part of the addon. Download it from
  github.com/Jartin47/JartinsLevelingGuide-Uploader and unzip it anywhere inside the game folder (the one that
  holds WTF and Interface), but not into the addon's own folder: updating the addon replaces that folder.
- One double-click: play, log out (or /reload), then double-click "Send my data" in the uploader's folder. The
  first time it tells you what it is about to send and asks.
- Or set it once: it offers to send by itself each time you sign in to Windows, at most once in 20 hours. Say yes
  and there is nothing left to do. "Automatic sending on or off" in the same folder turns that off again.
- Nothing about you is sent: only the data code that /jlg export shows. It holds what the guide recorded about the
  game (SHARING QUEST DATA below lists it) and a random install id. No character, account or realm names, no chat,
  no gear or gold, no record of where you have been or when you played.
- You bring your friends' finds along: a code holds what your copy heard from other copies in game as well as what
  it saw, so one upload carries the finds of everyone you swapped with.
- Nothing is hidden: the two programs are plain text you can open in Notepad, and the uploader's README.txt says
  exactly what is sent, where it goes (a form the guide's author owns) and how to stop it.

WHAT RUNS IN THE BACKGROUND (no button presses needed)
- Gear advisor. After login, level-ups, gear changes, talent changes and new loot it re-scores your gear in small
  slices (a few milliseconds per frame, paused in combat).
  * Enhancement Shaman: full 15-second combat simulation against a same-level mob, and stat weights measured from it.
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
  * Bag items that beat what you wear get one chat message each. Every item tooltip shows a JLG line:
    DPS change for Enhancement, % change for other specs, and "(at level N)" for gear you can't wear yet.
- Story guide. Tracks your quest log and turn-ins and moves to the next step on its own.
- Export. Writes your character, gear, bags, talents, quests, rep, logs and the advisor's results to
  WTF\Account\<ACCOUNT>\SavedVariables\JartinsLevelingGuide.lua. The game only writes this file on logout or /reload.

WINDOWS AND BUTTONS
- Tracker: the one window that is always there. A progress bar, the chapter you are in, what to do now with the
  objectives of its quest, what's next, the whole chapter with ticks, the dungeon for your level, and the quests
  you've completed recently. It scrolls (mouse wheel) and moves when dragged.
  * Its size: drag the grip in either of its bottom corners. Or right-click it and pick a width and a height under
    Window size, or type /jlg size 400 500. /jlg size reset is the standard size again.
  * Its text size: right-click it, Text size (the menu's own letters follow). Options has it too, a step at a
    time, and /jlg text 15 sets any size from 8 to 24; the game's own is 10. One setting for all your characters.
  * It has no buttons. Right-click it for the menu: mark the step done, skip it, undo, set a map waypoint, choose
    the zone to work in, a quest chain to follow, your class quests, which parts the window shows, the size of its
    text and of the window, the full guide, the talent planner, Options, hide the window.
  * A click on the step ticks a note or a travel step (a quest's steps tick themselves). A click on a gold
    Class or Side line ticks that line's step.
  * Zone: the guide picks the zone for you. Choose one in the menu and the guide works there first, from whichever
    of your routes has a step open there; orange and red quests still wait. Your choice stays until you pick
    "Automatic" again.
  * Quest chains and Class quests: the menu lists every chain of your routes by zone, the ones with a quest in your
    log first, and your class's chains. Follow one and it is the guide at once, below your level or above it: the
    window goes by its name and progress, and leads you to a quest it needs first. The story's own step waits on a
    "Story" line until the chain is done or you pick "Stop following". Skip a chain, or bring a skipped one back.
- Floating arrow: a small gold arrow that points at your next objective, with distance. Drag it anywhere; lock or
  resize it in Options. It turns green when you're there. When it can't point (in an instance, or on another
  continent with no known boat), it shows what to do instead, such as "Travel to Feralas". When one part of
  a quest is finished and another is done elsewhere, it goes on to that one. /jlg arrow brings it
  back if it's hidden and says what it's pointing at; /jlg arrow reset moves it back to the top of the screen.
- Finding the step's NPC and enemies:
  * Marks: when the NPC to talk to, an enemy the step asks for, or one that carries an item it asks for comes near (a
    name plate, under your mouse, or your target), the guide draws a mark over it: a star for the NPC, a skull, cross, square and so on
    for enemies. Only you see them. They sit on the game's name plates, so turn those on (the V key for enemies). A unit that carries a
    raid mark keeps that instead.
  * Targeting key: give "Target the guide's NPC or enemy" a key in the game's Key Bindings (under Jartin's
    Leveling Guide), or put /click JLGTargetButton in a macro. One press targets the step's NPC or enemy if it
    is close enough and, while you are alone and out of combat, puts a real raid mark on it. (An addon can
    neither target nor place a raid mark by itself: the game takes those only from a key press or a click.)
  * The game's quest tracker: when the quest of the guide's step is tracked there, the guide makes it the
    focused one. Options > Finding things can also add the quest when it isn't tracked; that is off unless you
    turn it on, because on this client a quest added by an addon can make the game's tracker stop updating in
    a fight until you /reload.
- Quests that start from something you loot: when one can drop where you are working, the tracker says what to look out
  for. It sends you out to farm a drop only when a whole chain or a dungeon's quests hang on it.
- Nothing finished is left behind: near the hand-in of a finished quest whose chapter you have moved on from, the gold
  Side line shows it. With a full quest log the guide leads you to the nearest hand-ins first, or names a grey quest
  you could abandon.
- Options: right-click the minimap button, type /jlg options, or find it in the game's AddOns settings.
- Minimap button: left-click shows or hides the tracker, Shift-click for the guide panel, right-click for Options. Drag it
  around the minimap.

QUEST AUTOMATION (all off until you turn it on in Options)
- Auto accept quests, and auto turn in finished quests.
- "Only automate quests in the story guide" (on by default) keeps it to the guide's quests.
- Auto pick the best reward: takes the choice that's the biggest upgrade for your spec (the combat simulator for
  Enhancement Shaman, stat weights for every other spec), or the one that sells for most if nothing is an upgrade.
- "Point out the best reward" (on by default) only marks it and names it in chat.
- Hold Shift while talking to an NPC to skip automation for that conversation.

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
    its riding lesson and first mount. They show on the gold Side line while you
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
  * They run beside the story on a gold "Class" line in the tracker and never hold it up. Click the line for Done;
    the tracker's menu (right-click, Class quests) follows or skips a chain. The Route tab lists your chains
    under the story.
  * Class quests are never skipped as outleveled, and they wait for the level they open at.
  * If you already know the spell a chain teaches (Bear Form, Summon Voidwalker, Defensive Stance...), the guide
    reads your spellbook and counts that chain as done, so characters made before installing aren't sent back.
- Story side arcs (like the Defias Brotherhood) show on a gold "Side" line the same way.
- Quests are grouped into story arcs (Southshore Under Siege, The Syndicate's Web, Hammerfall, Rog'mar...).
  Each arc opens with a short, spoiler-light "story so far". The tracker's menu (Show) folds it away.
- Chains of quests that share one name (Farren's Proof is three quests) are walked part by part: the first by
  its name, each later one with a note for taking it and a note for handing it in, which tick themselves.
- The tracker shows the current step with its quest's objectives, and the next few.
- Quest levels and colours. Every quest shows its level in its difficulty colour ([~33] means estimated until you
  see the quest in your log or at the quest giver; the addon learns real levels as you play, for all characters).
  * Green and yellow quests are guided.
  * Orange and red open-world quests (solo or group) are held back until they turn yellow.
  * Grey (outleveled) quests are skipped, unless you already hold them.
  * Dungeon quests are the exception: you may be sent to pick them up while orange or red, but the dungeon run itself
    is only suggested once you're within two levels of its range.
  * When choosing the next story arc, the guide prefers one whose quests are already green.
- Level gaps are filled with quests, never grinding: first green/yellow quests from your other story routes, then
  the dungeon for your level. If nothing fits, the tracker tells you the level the next quests turn yellow.
- Dungeons. Every dungeon from Ragefire Chasm (13) to Stratholme has a chapter of its own: all of its quests for your
  side and class, the quests that lead up to them, and who takes them (data from ForeverDB.net; the list of quests was
  checked against the addon Dungeon Journal by Exehn). They give a lot of experience and gear, so the tracker has a gold
  Dungeon line for them: the next quest to pick up while you are near its giver, the run once you hold its quests, and
  the hand-ins afterwards. A dungeon quest whose giver stands right beside your way comes first, and so do the
  dungeon's own quests once you are inside. In the tracker's menu, Dungeons lists each one's quests and how many you
  have; from there you can follow a dungeon from its first lead-in to its last hand-in, or skip its quests. Both can be
  switched off in the options. A dungeon whose door is inside the other side's capital isn't offered.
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
  flight masters and innkeepers.
- The guide uses this straight away: waypoints, the arrow and step text switch to the real spots, and estimated
  levels (~) become real ones. It's saved account-wide in WTF\Account\<ACCOUNT>\SavedVariables\JartinsLevelingGuide.lua,
  which is what the guide's author uses to correct the routes. /jlg status shows how many quests have been recorded.
- For the guide's talent builds it also keeps numbers about your character and your fights: your character sheet
  as you level (stats, talent ranks, what your gear adds in sum), the numbers in your spells' tooltips, how often
  your attacks hit, miss or crit against creatures of each level and for how much, what creatures hit you for,
  their health, the experience a kill gives, and the last sixty fights as they went. No names, no items, no
  places. These numbers stay on your PC: they are no part of the export code and are shared with nobody.
  /jlg measure off turns the counting off, /jlg measure clear empties it.

TRAVEL: THE ARROW TAKES THE QUICKEST WAY
- The guide times whole trips and takes the quickest: on foot over the roads, by the flight paths you know, by
  boat, zeppelin, skycutter and the Deeprun Tram (never mage portals), in any combination.
- The label under the arrow says what to do now and next ("Flight path at Ironforge, fly to Menethil Harbor, then
  the boat to Theramore"). Point at the arrow for the whole trip, leg by leg, with about how many minutes each takes.
- On foot to another zone it leads by way of places along the road, so round a mountain and not into it.
- A quest with parts in several zones (Storm, Earth, and Fire has four, on two continents) is done in the order that
  is quickest from where you are, up to the hand-in. The tracker shows where each part is, with a gold > at the
  one the arrow leads to.
- A place with one way in is entered through it: for someone in the City of Dalaran the arrow leads to the entrance
  (Alterac Mountains 20.2, 79) first, and on from there.
- Walking distances, flights with the times players measured, and the ships are data from ForeverDB.net; where every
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
- The tree with most planned points is your future spec. With "Use this plan for gear advice" on, tooltips, bag
  upgrades, quest rewards and dungeon alerts judge gear for that spec, so you keep what you'll want later.
  The talent advice in the Character tab follows your plan's order. With nothing planned it follows the guide's
  build for the spec you're playing, once that spec has one (before your first point: the build offered first).

DUNGEON GEAR ALERTS
- Inside a dungeon the tracker lists the gear to watch for: upgrades for your (planned) spec seen dropping there,
  the guide's own picks, and the dungeon's quests. The guide remembers what drops in each dungeon as you and
  your group loot (items only, never who got them), so the list grows the more you run.

SHARING QUEST DATA WITH OTHER PLAYERS (you choose)
- On your first login the guide asks once whether to share. Say yes and it swaps the quest data it has collected
  with other players who also run the guide, so everyone's waypoints get better faster. Say no and it
  neither sends nor receives anything. Change your mind any time: Options > Sharing, or /jlg share on | off.
- Who it swaps with:
  * your group and your guild;
  * players of your faction that you target or mouse over: one tiny hidden message each, at most once an hour
    per player. Someone without the guide never sees or hears it. Options > Sharing switches this part off;
  * the guide's author, when one of the author's characters is online.
  Every copy passes on what it has heard as well as what it saw (marked as heard), so a find travels from
  player to player and reaches everyone, the author included. That is how the guide's routes get corrected.
- What is shared: quest titles, ids and levels, quest giver and turn-in NPC names and spots, objective spots,
  flight master spots, and the travel and loot data the guide learns for the arrow and the tracker:
  where each zone sits on its continent map, where flight paths are, the boat and zeppelin dock spots learned
  from rides, and which items were seen dropping in each dungeon (item number and how often, nothing more).
  Nothing else: no character names, chat, gear, which flight paths you know, or where you have been.
  What you saw yourself always comes first; other players' spots only fill gaps, and each player counts once.
- How: hidden addon messages (addons can't reach the internet), at the pace the game allows an addon (ten at
  once, then one a second), never in combat. A long record crosses in pieces, over as many meetings as it
  takes, and nothing is sent twice. Each player is counted by a random number made by the addon, never by
  name. /jlg status shows quests known, received from others and shared, how many map placements, flight path
  spots, dock spots and dungeon drops came from others, and how many hellos went out.
- By hand: /jlg export shows everything your copy has recorded as a code made of letters and digits (a long
  record comes as several parts, with a Next part button). Press Ctrl+C and paste it to the guide's author
  at forms.gle/oQCDgwnpdmfdC45J9 (one part per answer), or to a friend, who reads it with /jlg import. A code
  holds the same quest data as above and nothing else.
- The uploader (optional, Windows) sends that same code to that same form for you: see HELP MAKE THE GUIDE
  BETTER near the top. The guide leaves the code in its saved file when the game saves (logout or /reload).
  To stop it writing the code: Options > Sharing > "Keep my data ready for the uploader". /jlg status shows
  when it was made.

COMMANDS
/jlg              open or close the panel (Route, Character, Settings)
/jlg tracker      show or hide the tracker
/jlg menu         open the tracker's menu at your mouse
/jlg size         say the tracker's size (/jlg size 400 500 sets it, /jlg size reset is the standard 320 x 300)
/jlg text         say the tracker's text size (/jlg text 14 sets it, 8 to 24; /jlg text reset is the game's own, 10)
/jlg target       say which key targets the step's NPC or enemy, or how to set one
/jlg arrow        show the arrow and say what it points at (/jlg arrow off hides it, /jlg arrow reset moves it back)
/jlg snap         save a snapshot now (still needs /reload or logout to reach the file)
/jlg status       one-line status, including data sharing
/jlg talents      open the talent planner
/jlg share        ask group and guild for quest data now (/jlg share on | off to switch sharing)
/jlg export       show everything your copy has recorded as a code to copy and send
/jlg import       read a code another player made with /jlg export
/jlg measure      what the guide has counted of your fights, for its talent builds (/jlg measure off | on | clear)
/jlg class        mark the Class line's step done (/jlg class skip skips that chain)
/jlg side         mark the Side line's step done (/jlg side skip skips that arc)
/jlg reset        reset this character's manual Done / Skip marks

LIMITS
- Tooltip parsing expects the English client.
- Stat weights are leveling values from my models, not combat logs. The Enhancement simulator is the most detailed.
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
