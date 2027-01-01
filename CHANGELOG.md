# Changelog

## 1.9.0

Three new designs for the whole addon. Each one is a layout of its own, not just other colors, and you pick your favorite from three
previews when you log in.

- **Tactics:** the map fills the window and the next boss stands large beside it. All bosses run along the lower edge as a row of
  portraits.
- **Journal:** an open book. The bosses are listed on the left page, the map is glued onto the right one, and bookmarks at the edge
  lead to the dungeons and the settings.
- **Gilded:** the golden look, drawn anew: a slim frame, the map levels as tabs, and a stone for every boss that lights up once it is
  down.
- The boss guides, the replays, the small map, the small display, the route editor and the questions of the addon follow the design
  you choose.
- **You choose:** the choice opens once after you log in, with a picture of each design, never in a dungeon or in a fight. A click
  picks one, and "Open the route map" shows it with your own route. "Keep my current design" changes nothing. The choice comes back
  with "Compare the new designs" in the settings. New installs start with the new Gilded.
- The designs from before stay in the list of window styles: "Gilded (old)", Dark, Parchment and Classic.
- **All dungeons and raids on one page** in the new designs, with their pictures, your progress and your best time: click the name of
  the dungeon.
- **The settings as a page** in the new designs: everything in one place, with a switch for each, instead of a long menu. With a
  controller the lists stay as they are.
- The next boss comes with picture, room and note, and with a button that shows it on the map.
- **A calmer map:** the name of your room ("You are in: ...") no longer stands on it by itself, nor in the small display. "Show the
  name of your room" in the settings brings it back. The map still changes to the level of your room.
- The pictures of the bosses on the map come as soon as the game has loaded them. Before, one that came late stayed empty until the
  map was drawn again.
- **Fresh replays:** 58 of the 69 fights are new, from the Warcraft Logs rankings of December 31. © Warcraft Logs.
- Should a new design stop with an error, the window goes on in the style Gilded (old) and says so. `/fdr report` then names the
  error, please send it to us.
- New fonts for the designs Tactics and Journal: Roboto and Noto Serif, under the SIL Open Font License 1.1.
- **Quit the game completely and start it again after this update:** it brings new pictures and fonts, and `/reload` does not load
  them. Until then you see your old design.
- The arrow for your position in dungeons, missing for some players since 1.8.3, has been repaired. It shows with "My position in
  dungeons (experimental)" in the settings, which is off at first. Should it still be missing for you, please send us `/fdr report`.
- The new designs were checked in the simulator of the game's interface in all ten languages. Nothing of this version has been tried
  in the running game yet.

## 1.8.3

A new, independently written dungeon position solver. The experimental arrow and optional group positions stay, and the
addon asks once whether you want to try the new implementation.

- The solver intersects world rays from the raw positions of Blizzard's navigation frame for known flight masters,
  including raw positions beyond the visible screen. It does not need the game's blocked distance function.
- The former terrain maps, terrain movement and camera-collision code have been removed. Position and camera direction
  come from the new triangulation. Cold starts try several distinct camera orientations; a warm start uses the last pose.
- Every large correction needs two distinct, agreeing solutions. A single outlier or alternating mirrored solutions
  does not move the arrow. A large camera turn still needs direction consensus.
- A short movement estimate uses your measured speed, ends after 0.16 seconds and stops when you stop. Searches resume
  across frames with a 2-ms budget; there is no terrain preparation or terrain lookup in the frame loop.
- At the first start a Forever Dungeon Routes window with a small map preview asks "Try it" or "Not now". Only "Try it"
  enables the position; declining keeps it off and the question does not return. The gear switch and group privacy stay.
- **Fresh replays:** 46 of the 69 fights are new, from the Warcraft Logs rankings of December 29. © Warcraft Logs.
- **Quit and restart the game after this update:** 1.8.3 adds new Lua files, so `/reload` is not enough.
- If the arrow jumps or the map stutters, please send `/fdr report`. `/fdr trace` shows the latest position decisions.
- Checked in the simulator in all ten languages, including cold starts, camera turns, movement, mirrored outliers and
  the frame budget. Not tried in the running game yet.

## 1.8.2

The map follows you: your arrow stays in the middle, with the zoom you set. For everyone who uses the experimental position in
dungeons.

- **Your arrow in the middle:** as soon as the addon knows where you are, the map comes closer and keeps your arrow in the middle,
  in the window and on the small map. It glides along as you walk, past the edge of the map and from level to level.
- **Your zoom stays:** the mouse wheel zooms around your arrow, and the map remembers how close you like it, also for the next
  dungeon and the next login. A right-click on the map still shows all of it, until you zoom in or click the crosshair.
- **Look around whenever you want:** drag the map and it waits half a minute, and longer while you stand still. A click on the
  crosshair in the corner of the map brings you back at once. The crosshair is blue while the map follows your arrow.
- **Easy to switch off:** right-click the crosshair, or switch off "Keep your arrow in the middle of the map" behind the gear
  button. It is on from the start, but it needs "My position in dungeons (experimental)". That stays off until you switch it on,
  because your group sees your position too. While it is off, the map moves as before.
- In a fight the position rests as before, and the map rests with it; if you come into another room on the same level, it shows
  that room. Both also rest while a tooltip is open, for example that of a boss under your mouse; once it closes, the map
  catches up.
- With "Center map on your room or next boss" switched on as well, your arrow comes first. As long as the map does not show your
  arrow, it centers on your room or the next boss.
- With or without your position: when someone in your group shows a stop that lies outside the part of the map you see, its ring
  waits at the edge of the map on that side.
- Fixed: with your position on, a room that lies on several levels (the Hall of the Crafters in Uldaman, for example) could zoom
  the map out as you came in.
- **Fresh replays:** 5 of the 69 fights are new, from the rankings of Warcraft Logs of the evening of December 27. © Warcraft
  Logs.
- We tried this in our simulator of the game's interface, not in the game yet. If the map trembles or falls behind, please send
  us the text that `/fdr report` shows.
- No new files: coming from 1.8.0 or 1.8.1, /reload is enough. Coming from an older version, quit the game completely and start
  it again.

## 1.8.1

Every quest in its own color, and fresh replays of the fastest raids.

- **A color for each quest:** with several quests in your log, all their dots on the map were yellow. Now each quest has its
  own color, on the map, at its bosses, in the stop list and in the tooltips. Point at the "!" on the map to see which color
  belongs to which quest. Where two quests need the same place, the dot is split and shows both colors. With only one quest
  everything stays yellow, and a quest keeps its color while you finish the others.
- **Fresh replays:** the three fastest kills of every raid boss from the rankings of Warcraft Logs of December 27. 18 of the 69
  fights are new. © Warcraft Logs.
- No new files: coming from 1.8.0, /reload is enough. Coming from an older version, quit the game completely and start it again.

## 1.8.0

Click a boss and watch the fight: animated guides for all 23 raid bosses, replays of the fastest raids inside the game, and a
plan your raid leader can draw on.

- **Boss guides for Hyjal Summit, The Barrow Deeps and Onyxia's Lair:** click a boss on the map or in the stop list, and its
  fight plays as a short film seen from above: the arena, the boss, its adds and a raid, every ability where and when it comes.
  The steps beside it say what the boss does and what you do about it. Pause, or jump to any step.
- **Tips for your role:** tank, healer, melee or ranged. The addon starts with the role you have in the group, and your own
  figure on the plan has a golden ring. "In short" sums the fight up in a few lines; a button among the drawing tools posts them
  in the group chat, for players without the addon.
- **Replays of the fastest raids:** "Replay" plays the three fastest kills of each boss from the rankings of Warcraft Logs,
  right inside the game, at up to four times the speed: who stood where, what the boss cast, who died when. The links below
  lead to the report of the fight and to today's rankings. Every update brings the best kills of its day, these are from
  December 24. © Warcraft Logs.
- **Draw the plan with your raid:** pen, arrow, circle, text and the eight raid marks, on every step of a guide and on the
  replays. The raid leader and the assistants can go live: everyone in the raid with the addon gets a small note, joins with
  one click and sees every step and every stroke at once. Alone you draw for yourself, and your plan is kept.
- **Raid marks in the game:** a small bar with buttons that place the eight marks on the ground or on your target. The game
  wants one click for each mark, so an addon cannot set them all at once.
- **What changes for you:** a click on a raid boss opens its guide now. To tick the boss off, right-click it on the map, or
  click the check at the end of its line in the stop list. If you like the old way better: gear button, "Click on a boss",
  "Ticks it off". The bosses in dungeons have no guides yet and work as before.
- New key binding "Show or hide the guide of the next boss" (Key Bindings, section AddOns), and the command `/fdr guide`.
- While a boss fight runs, the game holds back the messages between addons. So drawing live is for the time before the pull and
  between two attempts. Guides and replays work at any time.
- Only players of your group or your guild can send you a route now, and the same route asks you once, however often it is sent.
- Everything comes in every language of the game, with the names your client uses for bosses and spells.
- The guides are written in our own words after public raid logs and written guides. The addon runs in a simulator of the game's
  interface, we have not seen the guides in the game yet. If a step is wrong, tell us the boss and the step, and we fix it.
- Should a guide stop with an error, the map comes back and the addon works as before until the next start. `/fdr report` then
  names the error: please send it to us.

**Quit the game completely and start it again:** this update brings many new files, and /reload does not load them.

## 1.7.5

A steadier experimental dungeon locator: fewer large position jumps, movement constrained by terrain, and clearer diagnostics.

- A large position correction or a return to an earlier position needs two distinct matching solutions. A single mirrored or
  distant estimate cannot move the arrow by itself. Normal movement remains immediate.
- A short, bounded movement estimate follows your actual speed while you walk. It stops at obstacles or slides along them
  instead of predicting a path through walls.
- Camera zoom is limited by terrain where needed, reducing bad fixes when a wall or ceiling is close behind you.
- Terrain preparation runs one small record per call. The projection solver keeps its existing two-millisecond frame budget.
- Terrain data covers all 34 dungeons and the three open raids. Older raid maps keep their existing fallback.
- Map-floor selection uses the position, the room the game reports and the previous floor, reducing flicker between levels.
- Group positions use the same stable floor selection. Nothing about these decisions is saved between game sessions.
- New diagnostic command: `/fdr trace` shows recent position decisions. `/fdr report` includes the last eight decisions,
  so jump reports can distinguish position, floor and camera changes.
- The experimental locator remains off by default and can be enabled behind the gear button, "My position in dungeons
  (experimental)".

**Quit the game completely and start it again:** this update adds new code and terrain files; /reload is not enough.
The new behavior has been checked in a simulator of the game's interface, not yet played through in the game. If something
still jumps, please include the dungeon, a short video and `/fdr trace` or `/fdr report`.

## 1.7.4

Santiago Reyes' maps for the two new raids, The Barrow Deeps down to its last boss, and a key for the small map.

- **Maps:** Santiago Reyes' maps of The Barrow Deeps and Hyjal Summit (Atlas de Azeroth: Forever), used with his
  permission. Click "Map" in the upper left corner to see them: where the game has enough minimap pictures, the map still
  starts with those.
- **The Barrow Deeps has three levels:** the caves, Vor'danaar Prison and The Shadow Expanse. The map should change the
  level by itself when you enter a room of another one.
- **All nine bosses:** Ravus and Darlissa stand in the Prison of Desire, Del'lynar Songwood in the Enfeeblement Chamber
  and Sonya Darkhallow on the Seat of the Raven. New is Umbrinoth, the last boss, in the Vault of Chains. The route leads
  all the way there.
- The route begins with the Well of Sorrow now, which lies on the way in from Winterspring. Bosses you have already killed
  this week stay ticked off.
- Your own routes and your green marker in the two raids move onto the new maps by themselves, and routes shared in the
  group still fit when someone has 1.7.3. If you edited a copy of the old route through The Barrow Deeps, it keeps its
  old stops: start from the standard route again to get Umbrinoth and the new places.
- The places and the order come from public raid logs, the ways from the walkable ground in the game's files. We have not
  walked them in the game, so if something is off, tell us the boss and the place.
- Santiago's watermark is in full view again where the addon turns his maps to north and cut it off: The Underbelly of
  Dalaran, both levels of Alcaz Prison and the four Depths of Blackmaw Hold. It stands in the lower left corner there.
- **New key binding: "Show or hide the small map"** (Key Bindings, section AddOns). With the window open it changes to the
  small map. Thank you for the idea on GitHub!

Quit the game once completely and start it again: this update brings new map files, and /reload does not load them.

## 1.7.3

Straighter routes for four of the new dungeons, the settings under Options > AddOns, and fixes for what you reported on
CurseForge and on GitHub. Thank you for the comments!

- **Blackmaw Hold** follows the order of the written guides now: Impaan the Imprisoner, Withermaw, Bonesnout, Unbound
  Spirit, Elder Shaman Bloodmane, Blackmaw Behemoth, Varrox Bleakhoof. The line goes through the Festering Grotto and
  out at its east mouth. The jump that skips two bosses is only a note, and new notes mark where the way forks.
- **Krol'dok Stronghold:** Handler Ashka and Bossman Toof are numbered bosses of the route, no longer "optional". The
  line now follows the road past Tunk's forge and under the bridge to Nar'gurk, not over the bridge.
- **The Shaper's Terrace** is one round trip, instead of going back for Snowtalon and Vitrix at the end. It starts at
  the pond in the south-west, where you jump down from the ledge.
- **The Drowned City:** the rare Umbra on the way to Var'Taka, the line along the streets, and notes where you go
  down, turn off or jump. The side way to the Primeval Elemental starts at the pool beside Var'Taka's stairs now.
- Your group can still leave out Impaan, Ashka or Toof: each of them is "next boss" only until a later boss is down,
  then the map goes on, and the run can end without them. The game does not report Toof's death, so he is ticked off
  together with Overseer Mugg, or by hand.
- These routes come from guides and the terrain in the game's files. We have not walked the new lines in the game yet,
  so if something is off, tell us the dungeon, the boss and the place.
- Checkmarks of a run still open in Blackmaw Hold, The Shaper's Terrace or The Drowned City are cleared once with this
  update, because the stops changed places in the list. Your own routes keep theirs.
- All settings behind the gear button are also in the game's options now (Options, AddOns), except the switch for the
  experimental position in dungeons.
- The menu behind the gear stays open after every choice.
- New, off at first: **Center map on your room or next boss.** The map opens closer and moves along from room to room
  and from boss to boss. Move or zoom it by hand and it stays put for 30 seconds, then it moves along again; zoom out
  completely and it stays that way until you click the crosshair or open the map again.
- New, off at first (gear button, Opacity): **Small map always fully visible**, not only under the mouse.
- New installs no longer show your group on the map at first. The switch is behind the gear button: "Show your group on
  the map (players with this addon)". If you already use the addon, nothing changes for you.
- Fixed: with button collectors such as HidingBar the minimap icon was there twice.
- Fixed: zoomed in, the place you look at stays in the middle when you switch between the small map and the window or
  change their size.

From 1.7.0 on, /reload is enough; coming from 1.6.x or older, quit the game once completely and start it again.

## 1.7.2

A steadier direction for the experimental dungeon locator, using a short direction history instead of one-off estimates.

- Large direction changes now need a majority of recent estimates in the same direction, not only a second match.
  Alternating mirrored solutions cannot make the arrow flip back and forth. Real turns still pass once confirmed.
- A small angular-speed estimate approaches the accepted direction between solutions, bounded by time and never past the
  target. Confirmation and history windows adapt to the actual frame rate.
- The position solver, its two-millisecond frame budget and the player's position glide are unchanged. This is an
  independent, bounded direction calculation, not another position solve. It can reduce direction jitter, but it cannot
  prove every estimated position or map floor correct.

Includes the raid maps from 1.7.0: quit and restart the game once when updating from 1.6.x; from 1.7.0, /reload is enough.

## 1.7.1

Smooths the experimental locator's camera direction.

- A single large, mirrored direction estimate no longer flips the player's arrow: a turn of more than 60 degrees is
  accepted only after a second nearby estimate agrees within two seconds. Real camera turns still go through once
  confirmed, and returning to the previous direction discards an outlier instead of bouncing back and forth.
- Small direction corrections keep their existing smoothing. The position solver, its two-millisecond frame budget and
  the player's position glide are unchanged; the new check is constant work per projection solution.
- Includes 1.7.0's new raid map files: quit and restart the game once when updating from 1.6.x; from 1.7.0, /reload
  is enough. If the point itself still moves sideways, please send `/fdr pos` and, if possible, a short video so the
  remaining position corrections can be investigated separately.
## 1.7.0

The two new raids of WoW: Forever: **The Barrow Deeps** and **Hyjal Summit**, with maps, routes and notes.

- The Barrow Deeps on one map, Hyjal Summit on four: the summit, The Undergrove, The Rootspire and the Dreambound
  Pinnacle. The game has no maps for these raids, so the addon brings its own, drawn from the floors in the game's
  files. For The Barrow Deeps and the summit there are the game's minimap pictures too; they come first, as everywhere.
- The way from boss to boss, with notes in every language of the game: 13 bosses on Hyjal Summit, 8 in The Barrow Deeps.
  The places and the order come from public raid logs of opening night; we have not checked them in the game ourselves yet.
- Bosses tick themselves off when they die, and in these two raids the checkmarks stay until the weekly reset. The run
  time counts your raid evenings, not the days between.
- After Bandalar, Hyjal Summit has three wings that can be done in any order. Once a boss of a wing is down, the next
  stop is the next boss of that wing. Copies, exported and shared routes keep the wings.
- Not known yet: the exact places of Ravus and Darlissa, Del'lynar Songwood and Sonya Darkhallow behind the gate of
  Vor'danaar Prison (until then they stand side by side in its big room), and how you get from Nythus to The Wild King.
  If you have been there, tell us in an issue or a comment.
- The submenu "Raids" starts with the three raids that are open in WoW: Forever: The Barrow Deeps, Hyjal Summit and
  Onyxia's Lair.
- Shared and exported routes keep long notes in full. Before, a note lost its end after 200 bytes, in Russian almost
  every third one.
- A note you change in a copy of a route now shows in every language, before only in English and German.
- "Route from the last run" puts a boss whose room spans two levels on the level where the boss stands.
- Through a door into the next instance (from Blackmaw Hold into The Barrow Deeps) the map follows you again, even if you
  had picked a level by hand.
- New map files: quit the game completely and start it again, /reload is not enough.

## 1.6.6

Makes the update offer unmistakable: its title now says **Forever Dungeon Routes**, with the question about the
experimental dungeon navigation directly below. The existing map preview, privacy explanation and `/fdr report` hint
stay unchanged. No locator or group behavior changes; /reload is enough.

## 1.6.5

Fixes the small map preview in the update offer: the player's arrow and both group points now sit on the standard route
instead of decorative positions beside it. The arrow points along the route. The dialog also invites feedback with
`/fdr report`, in all supported languages. No other feature or locator code changes; /reload is enough.

## 1.6.4

Optional live group positions and a one-time update offer with a small map preview.

- Group members who enable the experimental dungeon navigation share their position only with their group and only
  while somebody is looking at that dungeon. Requests renew every ten seconds and expire after 25 seconds; there is no
  continuous background locating just in case somebody might need it.
- Class-colored points with names and direction appear on the correct map level and glide to new positions. A last known
  position fades after 12 seconds and is forgotten after 60 seconds. You can receive these positions even with your own
  locator switched off. No position is saved, nothing is sent in combat, and switching your locator off asks the group to
  remove your position.
- Coming from 1.6.3 with the locator off, a one-time dialog offers to try it and shows where to switch it on or off later
  (the gear menu). The preview uses the existing map art. New installations and anyone already using it get no prompt;
  "Not now" keeps it off.
- The locator's solver and its two-millisecond frame budget are unchanged. Received group points use their own small
  display pool; their per-frame smoothing does not query the game or run the solver.
- No new files: /reload is enough.

## 1.6.3

Stability improvements for the experimental dungeon locator and a quicker way to hide the stop list.

- The arrow glides over position corrections up to a fifth of the map width instead of teleporting immediately. Its
  timing and the locator's solver and two-millisecond frame budget are unchanged from 1.6.2.
- New small chevron button beside the quest goals, lock and help buttons: show or hide the stop list with one click.
  The existing setting in the gear menu does the same and the state is kept.
- No new files: /reload is enough.

## 1.6.2

Fixes the "script ran too long" error from the first projection locator.

- The position and camera search is split into small pieces that continue over multiple frames, with a two-millisecond
  budget per frame, instead of running a whole search in one `OnUpdate`. Candidate costs are also calculated only once
  before sorting. A camera turn cancels an obsolete search.
- The dungeon locator is switched off once for everyone on this update. New installations already had it off by default.
  If you want to use it, enable "My position in dungeons (experimental)" again in the gear menu; that choice stays on.
- Coming from 1.6.1 there are no new files, so /reload is enough. From 1.6.0 or older, quit and restart the game once
  because 1.6.1 added `Projection.lua`.

## 1.6.1

Your position in dungeons works again after the game stopped answering `C_Navigation.GetDistance`.

- The locator now fits your position and camera direction from the two-dimensional navigation markers of known flight
  masters, including markers clamped to an edge of the screen. It no longer calls the distance function in this mode.
- The existing tracking safeguards remain: your quest, map pin or waypoint is restored when the map closes, a fight
  starts or you leave; your own tracking changes are respected. Secret marker data disables locating safely.
- New code file `Projection.lua`: quit and restart the game once after this update; a /reload is not enough.

## 1.6.0

Quest goals on the map. For the quests in your quest log, the map shows where in the dungeon to find what they need.

- Yellow dots mark where the monsters, items or objects a quest asks for are found. A stop of the route whose boss a
  quest needs, or whose boss drops what it needs, gets a yellow dot at its corner, also in the stop list; if the route
  shown has no stop for that boss, a dot marks where the standard route has it. Hover over a dot or stop for the quest
  and your progress.
- Where the game does not tell the progress of a goal, its dots stay and the tooltip says the progress is unknown.
- The "!" left of the padlock on the map shows or hides them, as does "Quest goals on the map" in the gear menu (on by
  default). The "!" stands in every dungeon the addon has quest goals for, also while no quest in your log needs
  anything there. Its tooltip lists the quests of your log that still need something in the dungeon, with your
  progress, and names the map level where a goal lies only on another level.
- Minimap button: "Quest goals on the map" in its right-click menu, and a Shift-click shows or hides the quest goals.
  Its tooltip says whether they show. The same works on the LibDBIcon button and in broker bars (Titan Panel and the
  like).
- The places come from the CMaNGOS world database for classic WoW; in WoW: Forever some may differ or be missing. The
  tooltip of a yellow dot tells where the places come from, and a dot that stands for a boss the route shown lacks
  names the boss.
- The nine new Forever dungeons have quest goals too, from Forever quest databases and with no places: a stop whose
  boss a quest needs gets the yellow dot at its corner, and goals without a boss stand only in the list at the "!". In
  the Sunken Temple, Shade of Eranikus is marked for Ysera's Tear (In Demand - Titan Relics).
- Six more of Forever's new quests in classic dungeons whose goal a boss drops have quest goals too: In Demand -
  Blackrock Legal Records, In Demand - Ancient Elven Curiosities, Fragment of the Firelands, The Witch Doctor's
  Head, Zum'rah's Head and Elemental Aid. The boss's stop gets the yellow dot at its corner; the two In Demand
  quests mark in each dungeon only the boss there.
- Some classic quests that, according to quest databases, WoW: Forever also has under a new number or as a version
  for the other faction show the goals of the classic quest under the new number too: many of the tier 0.5
  (dungeon set 2) quests (An Earnest Proposition, Just Compensation, Anthion's Parting Words, Saving the Best for
  Last), Material Assistance, Collection of Goods, The Last Element and Attunement to the Core. The raids have no
  quest goals yet.
- `/fdr quests` prints what the addon knows about the quests in your log for the dungeon on the map, or the one you
  are in while the map is closed, and tells when the addon has no quest goals there (helps with bug reports).
- The English combat hint on the map is shorter ("Position paused in combat"), to leave room for the "!" on the small
  map.
- Blackrock Depths: the route was checked against the floors and walls in the game files. The line now goes through
  the middle of doors and gates instead of along their frames and keeps clear of wall corners, pillars and stair
  edges, among others at the doors between Lord Incendius and the Hall of Crafting, the exit of the Ring of Law, the
  stairs and back door of the Grim Guzzler, the loop to Pyromancer Loregrain, the door after the Seven, the stairs to
  the Lyceum, the door to Magmus and the dashed way to the Vault. The route now starts on the dungeon side of the
  entrance portal.
- Dire Maul East: the route now takes the ramp up to the gallery where Lethtendris stands, and her stop sits where she
  stands. For Pusillin it now follows the ramp up to where his chase ends, and his stop sits there. Smaller fixes at
  doors and corners on both map levels; the level change now sits in the middle of the ramp.
- Dire Maul North (tribute run) and Dire Maul West: the route no longer cuts a wall corner.
- Your own copies of these routes keep the old way: copy the standard route again.
- License: from this version on the addon is under the GNU GPL (version 3 or later), as the quest goals of the
  classic dungeons come from CMaNGOS (GPL); the README has the details. Versions up to 1.5.6 keep the MIT license.
- Two new code files since 1.5.6: quit and restart the game once, a /reload is not enough. Coming from 1.6.0-beta.1
  or beta.2: /reload is enough.

## 1.6.0-beta.2

Beta: 1.6.0-beta.1 with the route fixes of 1.5.6 in Dire Maul and Blackrock Depths.

- Dire Maul East: the way to Hydrospawn stays inside his room. From there, the route takes the door in the northeast
  corner and the hallway up to Zevrim Thornhoof.
- Dire Maul North (full clear and tribute run): between Slip'kik and Kromcrush the route follows the two ramps instead
  of going through a wall.
- Dire Maul West: the route is redrawn with the same boss order and takes the stairs down into the pit. The note to
  jump into the pit is gone.
- Blackrock Depths: after the Shadowforge Lock the route takes the walkway and the bridge into the West Garrison
  instead of crossing the drop. The note about the lock now sits at the lock.
- Your own copies of these routes keep the old way: copy the standard route again.
- The quest goals on the map work as in 1.6.0-beta.1.
- No new files: coming from 1.6.0-beta.1, /reload is enough. Coming from 1.5.6 or older: quit and restart the game
  once (1.6.0-beta.1 added two files).

## 1.6.0-beta.1

Beta: quest goals on the map. For the quests in your quest log, the map shows where in the dungeon to find what they
need.

- Yellow dots mark where the monsters, items or objects a quest asks for are found. A stop of the route whose boss a
  quest needs gets a yellow dot at its corner, also in the stop list; if the route shown has no stop for that boss, a
  dot marks where the standard route has it. Hover over a dot or stop for the quest and your progress.
- Where the game does not tell the progress of a goal, its dots stay and the tooltip says the progress is unknown.
- The "!" left of the padlock on the map shows or hides them, as does "Quest goals on the map" in the gear menu (on by
  default). The "!" only shows while a quest in your log needs something in this dungeon.
- The places come from the CMaNGOS world database for classic WoW; in WoW: Forever some may differ or be missing. The
  nine new Forever dungeons and the raids have no quest goals yet.
- `/fdr quests` prints what the addon knows about the quests in your log for the shown dungeon (helps with bug
  reports).
- License: from this version on the addon is under the GNU GPL (version 3 or later), as the quest data comes from
  CMaNGOS (GPL). Versions up to 1.5.5 keep the MIT license.
- Two new files: quit and restart the game once, a /reload is not enough.

## 1.5.6

Route fixes in Dire Maul and Blackrock Depths.

- Dire Maul East: the way to Hydrospawn stays inside his room. From there, the route takes the door in the northeast
  corner and the hallway up to Zevrim Thornhoof.
- Dire Maul North (full clear and tribute run): between Slip'kik and Kromcrush the route follows the two ramps instead
  of going through a wall.
- Dire Maul West: the route is redrawn with the same boss order and takes the stairs down into the pit. The note to
  jump into the pit is gone.
- Blackrock Depths: after the Shadowforge Lock the route takes the walkway and the bridge into the West Garrison
  instead of crossing the drop. The note about the lock now sits at the lock.
- Your own copies of these routes keep the old way: copy the standard route again.
- No new files: /reload is enough. Coming from 1.5.3 or older: quit and restart the game once (1.5.4 added a file).

## 1.5.5

A tidier map, and a note when a fight pauses your position.

- The band at the top of the map about your own marker is gone. Shift-click on the map still sets your marker, and
  the "?" on the map tells the keys.
- Your position in dungeons (gear button, "My position in dungeons (experimental)"): in a fight the addon does not
  measure, and your arrow waits faintly where it was. The lower left corner of the map now says so, "Position paused
  during the fight", until the fight is over. Where the name of your room stands there, it stays.
- No new files: /reload is enough. Coming from 1.5.3 or older: quit and restart the game once (1.5.4 added a file).

## 1.5.4

Boss pictures on the map now show in WoW: Forever too.

- The boss pictures on the map (since 1.5.0) came from the game's dungeon journal, which WoW: Forever does not have,
  so the bosses kept their numbers. The addon now brings the models of the bosses along: 277 of 301 bosses show their
  picture, the number of the route small at the upper left. A boss without a known model keeps its number in the ring.
- One new file: quit and restart the game once, a /reload is not enough.

## 1.5.3

Your position in dungeons runs smoother; the name of your room only while no arrow shows where you are.

- Your position in dungeons (gear button, "My position in dungeons (experimental)"): the arrow glides to each new
  place and turns softly with your view, instead of jumping several times a second. A new place comes after nearly
  every distance the game gives, checked against the way you can have walked since; flight masters that answer late
  sit out for a moment.
- Setting off after standing still, the arrow follows at once and no longer turns faint. It turns faint only after
  three seconds without a new place, also when you stop now and then.
- Looking around while standing, the arrow follows the camera: the flight master in view stays tracked, and the next
  one is found quickly.
- The name of your room in the lower left of the map ("You are in: ...") stands only while the map shows no arrow of
  yours. Gear button, "Always show the name of your room" shows it always. The list of your group stands above the
  buttons now.
- No new files: /reload is enough. Coming from 1.3.16 or older: quit and restart the game once (1.4.0 added two
  files).

## 1.5.2

Blackrock Spire without mix-ups; Razorfen Kraul in the order groups go.

- Upper Blackrock Spire: the map no longer jumps to the lower part in the middle of a run. The game names the entrance
  hall "Blackrock Spire" and the bridge from the Furnace to the Spire Throne "Hordemar City", names of the lower part,
  and the addon took them for a sign of the lower part. Now such a place switches only until a room of the part itself
  or one of its bosses has shown where you are, so a run of the lower part after one of the upper part still switches
  at the entrance. A boss fight of the other part switches over at the pull already, not only at the kill.
- Upper Blackrock Spire: its first two levels (Dragonspire Hall, Hall of Binding) always show the game's minimap
  pictures. The game's drawn map there is the one of the lower part, with its title and bosses, so "Map" is not
  offered on these two levels.
- Upper Blackrock Spire: the change markers A and B sit where the levels meet.
- Lower Blackrock Spire: change markers on the way down into Hordemar City, the change to the Chamber of Battle at the
  foot of the ramp, Gizrul the Slavener at his spot in the game's journal, Bijou's pin off War Master Voone's.
- Razorfen Kraul: Death Speaker Jargba first, then Aggem Thorncurse, as groups go in WoW: Forever: the low path north
  past Aggem's room to Jargba, over the ledges back to Aggem, then on to Overlord Ramtusk. Ticks of a run there saved
  by an older version are cleared once more, as the stops changed places.
- After a change of part in the same visit, the run's clock runs for the part you are in, from the moment you entered.
- No new files: /reload is enough. Coming from 1.3.16 or older: quit and restart the game once (1.4.0 added two
  files).

## 1.5.1

Razorfen Kraul after the change in WoW: Forever.

- Razorfen Kraul: in WoW: Forever a gate blocks the first passage to the left after the entrance, and Roogug was moved
  (thanks for the reports on CurseForge). The route now keeps right to Aggem Thorncurse, and Roogug is boss 4: past
  Overlord Ramtusk, over the small bridge, on the left before the long bridge. A note in the closed passage says so.
  His new place comes from players' reports and videos, not checked in the game.
- As the stops of that route changed places, ticks of a Razorfen Kraul run saved by an older version are cleared once.
  Your own copies of the route keep the old way: copy the standard route again.
- No new files: /reload is enough. Coming from 1.3.16 or older: quit and restart the game once (1.4.0 added two
  files).

## 1.5.0

Your position in dungeons live, with the arrow of the minimap; the other levels faint below; pictures of the bosses.

- The position in dungeons (if you switched it on: gear button, "My position in dungeons (experimental)") now follows
  you live while the map or the small map is open, also while you walk. Its arrow is the arrow of the game's minimap
  and points where you look: the addon reads that from where the game puts its (hidden) navigation marker on the
  screen, and learns the width of your view from it while you stand; where it cannot, the arrow points the way you
  walk.
- While the map is open in a dungeon with the position on, the game tracks flight masters for it: your own quest or
  waypoint and the game's navigation marker come back as soon as you close the map or a fight starts. With the world
  map open nothing changes until you close it, so quest details opened there stay open. A quest you turn in or
  untrack meanwhile does not come back, and one you accept is tracked as the game would do. In combat, as a ghost and
  while a tooltip is shown it does not measure, and the arrow stays faint where it was.
- Where the game answers slowly and no place comes out, it rests a few seconds after each round while you stand, and
  where too few flight masters answer, it stops for that dungeon, instead of switching on and on.
- On the game's minimap pictures (the view shown first), the other levels of the dungeon lie grey and faint under the
  level shown, so you see where the rooms above and below are.
- Bosses show their picture inside their ring, the number of the route small at the upper left (gear button: "Boss
  pictures on the map", on at first). The pictures come from the game's own dungeon journal; where it has none, the
  number stays in the ring.
- The button at the minimap keeps to the edge of a square minimap (EllesmereUI and others), and where another addon
  brought LibDBIcon, it is one of its buttons, so collectors of minimap buttons take it (thanks for the question on
  CurseForge).
- The way the position is measured is still the one of Dungeon Maps Navigation © Stiven_RS.
- No new files: /reload is enough. Coming from 1.3.16 or older: quit and restart the game once (1.4.0 added two
  files).

## 1.4.3

No measuring while the world map is open.

- The position in dungeons (if you switched it on) no longer measures while the world map with the quest log is
  open, and stops a measurement when you open it: every change of the tracked target made the game close the
  quest details you were reading (thanks for the report on GitHub).
- No new files: /reload is enough. Coming from 1.3.16 or older: quit and restart the game once (1.4.0 added two
  files).

## 1.4.2

Your position in dungeons as an arrow.

- The position in dungeons (switched on behind the gear button) now shows as an arrow, like on the minimap,
  pointing the way you last walked. The game does not tell addons which way you face inside dungeons, so the arrow
  does not turn while you stand and turn; before your first walk it is a dot with a ring.
- No new files: /reload is enough. Coming from 1.3.16 or older: quit and restart the game once (1.4.0 added two
  files).

## 1.4.1

The position in dungeons is off at first now, and much calmer when you switch it on.

- The experimental position in dungeons from 1.4.0 is now off unless you switch it on: gear button, "My position in
  dungeons (experimental)". This update switches it off once for everyone, as 1.4.0 had it on for all; switched on
  again, it stays on.
- Switched on, it no longer measures all the time: only once when you stop for a moment after moving, never while you
  move, in combat or while a tooltip is shown. While you move, the dot stays faint where you stood. Where the game
  answers at once, a measurement takes a single frame, and the game's navigation marker is hidden while it runs. With
  1.4.0 players saw the arrows at the minimap flicker, the game stutter and tooltips vanish (thanks for the reports);
  this should stop that.
- The technique comes from the addon Dungeon Maps Navigation by Stiven_RS, and 1.4.1 follows it also in reading the
  distances at once, hiding the navigation marker and noticing when you start and stop moving. Dungeon Maps
  Navigation © Stiven_RS.
- No new files: /reload is enough. Coming from 1.3.16 or older: quit and restart the game once (1.4.0 added two
  files).

## 1.4.0

Your own position in dungeons, and the way to the Vault in Blackrock Depths.

- New, experimental: inside dungeons the map shows where you stand, as a dot with a ring that follows you as you walk.
  The game gives addons no position there, so the addon works it out from the distances the game reports to a few
  flight masters, which it has the game track for a moment; what you track yourself (a quest, a map pin) comes back
  right after. Only your own position, and only while the map or the small map is open. In combat the dot stays faint
  where it was and follows you again after the fight. The gear button switches it off ("My position in dungeons
  (experimental)"). Should a patch of the game stop this, it switches itself off.
- Blackrock Depths: the dashed way to the Vault (Warder Stilgiss and Verek) now goes from Fineous Darkvire in the Hall
  of Crafting through the door marked A, then on the next map level (Shadowforge City) from A along the square and
  south to the Vault, instead of around the square from Phalanx, where there is no way (thanks for the report).
- Two new files: quit and restart the game once after the update (/reload is not enough).

## 1.3.16

Maraudon: inside, the routes go to the Princess first.

- Maraudon, all three standard routes: after Landslide the route goes over the bridge to Princess Theradras, back onto
  the bridge and down into the water to Rotgrip, then up again and back to the fork, and on to Tinkerer Gizlock (the
  order most groups run, thanks for the tip). Gizlock is the last stop now, on the route line instead of a side path.
- No new files: /reload is enough. Coming from 1.3.13 or older: quit and restart the game once (1.3.14 added a file).

## 1.3.15

The route of The Drowned City stays on land now.

- The Drowned City: from the entrance the route follows the arc of the Sunken Hollow over the hill to Zul'Alai,
  instead of straight across the bay. From Zul'Alai it goes west through the gatehouse into the city and over the
  bridge in the south-east, instead of across the water in the north-east. Three shorter stretches over water, at
  Captain Dreadrise and in the north-west, follow the walkways now (thanks for the report).
- No new files: /reload is enough. Coming from 1.3.13 or older: quit and restart the game once (1.3.14 added a file).

## 1.3.14

The weekly quest of Booty Bay, very small on the screen.

- New for characters of level 60: a very small display of the weekly quest of Pix Xizzix in Booty Bay ("In Demand").
  It shows which quest it is this week, whether you have accepted it and which of its three dungeons are done; with
  all three items it says to turn in, after that "done". The mouse on it names the items and their bosses.
- Drag it where you like. The X hides it until next week; a right-click on the X switches it off. The gear button or
  a right-click on the button at the minimap switches it on again.
- Quest and items are named by the game, in your language. Which quest it is this week, the addon learns from the
  quest window in Booty Bay or when you accept it; one of your characters is enough. Until then it shows "?".
- One new file: quit and restart the game once after the update (/reload is not enough).

## 1.3.13

Closing the big map brings the small map back, Maraudon gets a route over both sides, and the thinnest route line is
the default.

- Closing the big map in a dungeon (Escape, X, /fdr or the key) brings the small map back, if it was open before. The
  X on the small map still closes it for good (thanks for the suggestion).
- New standard route for Maraudon, "Both sides": through the orange side (Noxxion, Razorlash, Veng the 5th Khan), then
  on the purple side past Lord Vyletongue to Maraudos, the 4th Khan, and back, and on to the bosses inside. One run
  with both Khans and all bosses of both sides. The purple side stays the default (thanks for the feedback).
- The route line is thinner by default: 3 instead of 4, as the thin one shows the most. It changes once for everyone
  whose line was at 4; pick another width behind the gear button (Route line) and it stays.
- No new files: /reload is enough. Coming from 1.3.6 or older: quit and restart the game once (1.3.7 changed the drawn
  maps of the new dungeons).

## 1.3.12

The route can fade up to the last stop you ticked off, so the way still to go stands out.

- New behind the gear button under "Route line": "Fade the route up to the last stop ticked off" (off by
  default). Once a boss or another stop is ticked off, by the kill or by hand, the line up to it, its arrows and the
  start sign turn faint, and the rest of the route stays bright. That helps in dungeons where the route goes back
  and forth (thanks for the suggestion). A stop the line does not pass (some side rooms) leaves the faint part where
  it is.
- No new files: /reload is enough. Coming from 1.3.6 or older: quit and restart the game once (1.3.7 changed the drawn
  maps of the new dungeons).

## 1.3.11

Upper Blackrock Spire now shows the pictures of the game's minimap, like the other dungeons.

- With "Map from the game's minimap" on (the default), the three levels of Upper Blackrock Spire (Dragonspire Hall,
  Hall of Binding, Blackrock Stadium) show the minimap pictures of their rooms instead of the old map art. Lower
  Blackrock Spire keeps the map art: Forever rebuilt the spire, and there one large part of Hordemar City would cover
  the lower rooms on five of its six levels.
- The Hall of Blackhand now counts as a room of the Blackrock Stadium level: when you walk in from the Hall of Binding,
  the map moves on to that level, as it does in the other rooms.
- No new files: /reload is enough. Coming from 1.3.6 or older: quit and restart the game once (1.3.7 changed the drawn
  maps of the new dungeons).

## 1.3.10

The background setting is now for the small map only, so the big map always shows in full.

- "Map background" behind the gear button (Opacity) is now "Small map background": it fades only the small map, so
  you can lay that over your minimap while the big map stays fully usable, inside and outside dungeons (thanks for
  the suggestion). Your choice from 1.3.9 stays and now applies to the small map.
- No new files: /reload is enough. Coming from 1.3.6 or older: quit and restart the game once (1.3.7 changed the drawn
  maps of the new dungeons).

## 1.3.9

The map background can be turned down on its own, so the route can lie over your minimap.

- Behind the gear button, "Opacity" now has two parts: "Window" as before, and "Map background" (100, 75, 50, 25
  or 0 %). It fades the map pictures and the dark ground behind them, while the route with its arrows, the start
  sign, the stops and the other signs stay as they are. At 0 % the small map is see-through down to the route, so you
  can lay it over your minimap and drag it into place (thanks for the suggestion). Your minimap stays centred on you,
  so the route only lines up while you stand still; drag the map along as you go.
- No new files: /reload is enough. Coming from 1.3.6 or older: quit and restart the game once (1.3.7 changed the drawn
  maps of the new dungeons).

## 1.3.8

A sign marks where the route starts, and the arrows on the line are easier to see.

- A round sign in the colour of the line marks the start of the route, with an arrow that shows which way the line
  leaves it. Hover over it for a short note. It shows on the map level where the route begins and steps aside while
  you edit the route; the "?" on the map explains it.
- The arrows on the route line are bigger and light with a dark edge, so they no longer get lost on the line or on
  the map. They grow with the line width (gear button, "Route line").
- No new files: /reload is enough. Coming from 1.3.6 or older: quit and restart the game once (1.3.7 changed the drawn
  maps of the new dungeons).

## 1.3.7

The map starts with the game's own minimap pictures, has a switch for them on every map, and always shows north at the
top, as the minimap does.

- The map shows the game's minimap pictures first: they look like the minimap in your game, which makes it easier to
  see where you are on the route. The switch "Minimap | Map" in the upper left corner of the map, on the small map
  too, changes between them and the drawn map, and your choice stays. After the update everyone starts with the
  minimap pictures once.
- The map always faces the way the minimap does. Where Santiago's map of a new dungeon is turned against north (Alcaz
  Prison, City of Dalaran and The Underbelly, Ataal'Byzal, the depths of Blackmaw Hold, and a few levels by a degree
  or two), the drawn map now turns north up as well, so switching between the two keeps everything in place (thanks
  for the suggestion).
- Where the game's minimap shows too little of the way (Ironclad Cove in the Deadmines, the Wall Walk of Shadowfang
  Keep, the Temple Gates of Ahn'Qiraj), the drawn map stays.
- Quit and restart the game once after the update: the drawn maps of the new dungeons changed (the space around them
  is clear now, so they can turn).

## 1.3.6

The map follows you down in Uldaman, and the route list no longer joins a chat channel on its own.

- Where the game gives a room the same name on two map levels, the map now shows the level of the next open boss when
  you walk in or a boss dies there. In Uldaman the Hall of the Crafters leads from the upper level down to Archaedas,
  and the map stayed up until Khaz'goroth's Seat. The same goes for 21 more rooms, among them Shadowforge City in
  Blackrock Depths and the halls of Gnomeregan. A map level you choose by hand still stays until you click the
  crosshair.
- The route list no longer joins the chat channel FDRoutes unless you turn on "Route list over the server channel"
  behind the gear button. Joined by default, it took a channel number, could move your own chat channels and came back
  after /leave (thanks for the report). After the update the addon leaves the channel by itself; your guild and your
  party still share their lists.
- No new files since 1.3.3: /reload is enough. Coming from 1.3.2 or older: quit and restart the game once (the map tiles
  of 1.3.3 are new files).

## 1.3.5

The minimap pictures with north at the top, like the minimap in your game.

- On eight levels of the new dungeons the drawn map is turned against north (City of Dalaran, Ataal'Byzal, both levels
  of Alcaz Prison and the four Depths of Blackmaw Hold), and the view from the game's minimap pictures (the round
  button left of the padlock) was turned with it. It now shows these levels with north at the top, like the minimap in
  your game. The route, the stops, the squares to other levels, your marker and the glowing rooms turn with the
  pictures. The drawn maps stay as they are.
- On these levels the minimap view frames the dungeon itself: the caves of Blackmaw Hold show larger than before,
  Alcaz Prison, Ataal'Byzal and Dalaran a little smaller (a turned map needs more room). Where your own route reaches
  beyond that frame, the map shows that much more.
- The north-up view can show a little more around the drawn map (at Alcaz Prison the entrance hall east of the main
  corridor). Your marker goes there too. While you edit a route there, a thin line marks the edge of the drawn map:
  route points can only go inside it.
- Saved and shared routes and everything the addon sends to your group stay as they are: only the drawing turns.
- No new files since 1.3.3: /reload is enough. Coming from 1.3.2 or older: quit and restart the game once (the map tiles
  of 1.3.3 are new files).

## 1.3.4

A switch on the map between the drawn map and the game's minimap pictures.

- A small round button left of the padlock on the map switches between the drawn map and the game's minimap pictures.
  The minimap pictures look like the minimap in your game (on some levels of the new dungeons turned like the drawn
  map), which makes it easier to see where you are on the route.
  It is the same setting as "Map from the game's minimap" behind the gear button; the button shows where a map level
  has minimap pictures and the map is wide enough.
- On the small map a long room name now ends before the buttons in its lower right corner instead of running under them.
- No new files since 1.3.3: /reload is enough. Coming from 1.3.2 or older: quit and restart the game once (the map tiles
  of 1.3.3 are new files).

## 1.3.3

Maps on every game client, and reporting a problem or an idea gets easier.

- No more green maps on the Russian, Spanish (Mexico) and Italian clients: these clients lack the game's tiles of the
  classic dungeon and raid maps. The addon now brings them along and uses them on every client (Blizzard's files,
  unchanged; the addon grows by about 37 MB). Thanks to the players who reported it.
- "Report a problem or idea" at the bottom of the gear menu (or /fdr report) shows a text to copy with Ctrl+C into a
  comment on CurseForge or an issue on GitHub. It holds what helps to find a problem: the versions of the addon and
  the game, the language of the client, the map on screen and whether the game accepted its map pictures, and the
  settings that change the map. Nothing about you or your character.
- New files: after the update, quit and restart the game once (/reload is not enough). Until then the game's own
  tiles stand in; on the clients without them the map asks for the restart.

## 1.3.2

Two wishes from the comments: a padlock that keeps the window in place, and a marker you put on the map yourself.

- A padlock beside the "?" on the map locks the window and the small map: they stay where they are, keep their size,
  and Escape no longer closes the window (the X, /fdr and the key still do). Click it again to unlock.
- Your own marker: Shift-click on the map puts a green marker there. Drag it along as you go, right-click removes it,
  and a new run takes it away. Only you see it. WoW gives addons no position inside dungeons, so this is the way to
  keep track of where you are on the route. Inside a dungeon a tip at the top of the map tells the keys until you set
  your first marker or click the tip away; the "?" on the map mentions it too.
- The source of the classic routes now reads "aetherflask.com, checked against the game's map data".
- No new files: /reload is enough.

## 1.3.1

Short tips from guides for many more bosses, shown when you point at a stop, and Stratholme shows the side you are on.

- Stratholme: the map shows the standard route of the side you are on, the living side on Crusader's Square and the
  undead side on The Gauntlet. A boss fight of the other side switches over as well, and the run time goes on.
  Choosing a side in the route menu opens its map level. Own routes are never switched; variants on the same ground
  (Maraudon, Dire Maul North, the raids) stay as chosen.
- New short tips for 62 bosses, following the WoW: Forever guides of method.gg, wow.gg and Warcraft Tavern: what a
  group must know so it does not wipe or get stuck, such as the adds to kill first, curses to remove, spells to
  interrupt and events to start. For example Mr. Smite and Edwin VanCleef (their guards first), Archmage Arugal (do not
  kill the cursed player), Ambassador Flamelash (stop the fire spirits), Baron Rivendare (kill his skeletons at once),
  The Drowned City (at least three waves of adds before Deathless Marrow) and most bosses of the new dungeons.
- Fixed notes: the Avatar of Hakkar starts with the Egg of Hakkar, not the Ancient Egg; Finkle Einhorn is called Pip
  Quickwit; Immol'thar's pylons shut down when the elementals around them die; Knot Thimblejack makes the ogre suit
  before you free him; Mekgineer Thermaplugg keeps switching on bomb machines; Lady Anacondra's place varies. In
  German, the quest giver and the room for Kirtonos carry the game's names.
- All new tips in every language of the addon. No new files: /reload is enough.

## 1.3.0

Thank you for more than 100,000 downloads! This version brings wishes from the comments and checks every
route once more.

- The colour of the route line can be chosen: gear button, "Route line", with the width as before, the colour
  (turquoise to orange as before, white, magenta or cyan) and the arrows on the route. Side paths take the chosen
  colour too and stay dashed. The gear menu has one entry less on top.
- One count of the bosses: the window now counts the numbered bosses like the small display (before it counted every
  stop); the mouse on the count tells the optional and rare stops you ticked off besides. In the styles Dark,
  Parchment and Classic the count stands beside the level.
- A round "?" beside the crosshair explains the signs on the map: the numbers, R, +, !, the blue boxes and the line.
- The name of the room you are in ("You are in: ...") now shows whenever the game names a room. The gear setting is
  now called "Rooms glow on the map (yours and your group's)" and only switches the glow, still off at first.
- When a boss fight starts, the map (window or small map) shows the map level of that boss, unless you chose a level
  by hand in the last 30 seconds. This helps where the game names no rooms, as in Blackmaw Hold and Alcaz Prison.
- A map that is new in an update no longer shows as a bright green area after a /reload: the map says "This map is
  new: quit and restart the game once (/reload is not enough)" and shows the game's minimap pictures of that level
  where there are some.

All routes checked once more, against the game's own minimap pictures and building files: paths that
ran through walls or over cliffs, bosses in the wrong room, level changes in the wrong place, notes
that were too long or unclear. The most noticeable changes:

- Wailing Caverns: Lord Serpentis and Verdan the Everliving had swapped places. The route now also shows
  the way back from the pool behind Verdan to the Disciple of Naralex, through the passage between the
  river and the lower cave.
- Blackfathom Deeps: Lorgus Jett on the right map level, with the other spots where he can stand; Old
  Serra'kis as a side path in the Forgotten Pool; from Baron Aquanis straight on to the sanctum instead
  of a second loop through the ruins.
- Gnomeregan: the level changes sit at the jump onto the gear, the jump from the Electrocutioner's
  platform and the elevator, without lines across the halls.
- Blackrock Depths: bosses in the order you walk past them (Bael'Gar, Lord Incendius, Fineous Darkvire,
  Gerstahn, Grebmar, Roccor, Ring of Law ...); in the Grim Guzzler Phalanx stands at the back door.
- Lower Blackrock Spire: every level change at its ramp, marked "v"/"^", no diagonals through walls.
  Upper Blackrock Spire: Goraluk Anvilcrack no longer counts as a boss (the game has no boss fight for him).
- Maraudon: the way up to Landslide and the start of the orange side no longer go over cliffs.
- Stratholme: Ramstein the Gorger on Slaughter Square, Baron Rivendare in the slaughterhouse,
  Magistrate Barthilas at the gate, Stonespine on the path.
- Shadowfang Keep, Uldaman, Dire Maul West and East, Razorfen Kraul and Downs, Zul'Farrak, Ragefire
  Chasm, The Deadmines, The Stockade, Scarlet Monastery, Scholomance and the newer dungeons: smoother
  paths, bosses on their spots, side paths (Cookie, Bruegal Ironknuckle, Belnistrasz).
- Raids: Blackwing Lair over the right stairs, Ruins of Ahn'Qiraj over the stairs instead of through
  walls, the teleporters in Naxxramas marked "P", Molten Core with Baron Geddon before Shazzrah.
- Notes for events and keys where they were missing: Sneed's Shredder, the gunpowder for the cannon,
  Grubbis, the gong at Tuten'kash, the Ring of Law, the Seven, Emberseer, Rend, the service entrance of
  Stratholme, Majordomo, Onyxia's Drakefire Amulet, Hakkar and more. On The Shaper's Terrace the notes say
  that Nanaya needs the crystals of all four panels; the note on Grox in Krol'dok is shorter. All of them
  in every language of the addon.
- Map: where a level change has its own sign (stairs "v", portal "P"), no second square sits on top of
  it any more, and at the end of a piece its tooltip says "Route continues on".

## 1.2.7

- The Drowned City: a second map level, Ataal'Byzal, the sunken temple of the Primeval Elemental, on a map by
  Santiago Reyes. The map switches to it when the game names the area; the Primeval Elemental now stands on the
  round platform in there, and the city map marks the spot where you dive down.
- Krol'dok Stronghold: Slavecrusher Grox wanders back and forth east of the entrance, between the ends of two side
  roads off the main road. His stop moved to the middle of that area; the route goes down the lower road and back up
  the upper one to the main road.

After the update, restart the game once (quit and start again): the new map file is not loaded by /reload.

## 1.2.6

- Broker bars: with a display addon for LibDataBroker (Titan Panel, ChocolateBar, ElvUI datatexts and the like)
  "Forever Dungeon Routes" now shows up in its bar with the addon's icon. A click shows or hides the map, a
  right-click opens the same switches as the minimap button. The addon does not ship LibDataBroker: the display
  brings it along, and without one nothing changes. Thanks for the suggestion on CurseForge.
- Controller mode: a menu opens upwards when its button sits in the lower half of the screen, for example in a
  broker bar at the bottom.

## 1.2.5

- Controller mode: choosing a map in the dropdown no longer ends with "ForeverDungeonRoutes has been blocked from an
  action only available to the Blizzard UI". In controller mode the game steers its own menus itself and blocks
  them when an addon opens them, so there all menus of the addon (dungeon, map level, route, gear, minimap button,
  editor) now show as a list of the addon's own: the same entries, a submenu opens in place with a line back at the
  top ("< ..."). A click beside the list, Escape or a second click on the same button closes it. With mouse and
  keyboard nothing changes. Thanks to the players who reported it.

## 1.2.4

- Your group on the map: the others in your group who also use the addon show as a small blue number in the room
  the game names for them, with a legend in the lower left corner of the map: number, name and room ("room unknown"
  where the game names none, grey when they are on another level). Nothing else covers the map. On at first; the gear
  menu has "Show your group on the map (players with this addon)". Exact positions are not possible: inside dungeons
  the game gives addons no positions, and it has no dungeon maps of its own to draw the group on.
- "Show rooms on the map" still lets the rooms glow, your own in gold and, while the group is shown, theirs in blue;
  their names are in the legend now instead of on the map.

## 1.2.3

- After an update with /reload only, the game does not know the addon's new pictures yet and showed the window style
  "Gilded" bright green. The addon now checks whether the game has its pictures; if not, the window shows in the style
  "Dark" until the next start of the game, and the chat says once to restart the game (quit and start again).

## 1.2.2

- Scarlet Monastery and Dire Maul: the door you came through tells the wing, already in the antechambers. In there
  the game names neither a room nor the wing's map, so until now the map showed the wing you saw last until the
  first named room (Scarlet Monastery) or the first kill (Dire Maul). The addon notes where you stood outside right
  before the loading screen and takes the wing whose portal is there.

## 1.2.1

- The crosshair on the map finds the dungeon and its wing anew when clicked, and it is there in every dungeon the
  addon knows, also while the map shows another one: one click shows where you are. Handy for whoever loads the
  addon inside a dungeon and sees another one. Two seconds after login or /reload the addon also looks once more, as
  the game may name the instance only after the loading screen.
- Big rooms (the Chapel Gardens in the Cathedral, Ironclad Cove, Shadowforge City, the Spiral of Thorns and a few
  more) glow faint and still when "Show rooms on the map" is on; before, the whole map pulsed there.

## 1.2.0

- A new look for the default window style "Gilded": a beveled gold frame with a fine inner line, lit from the top, on
  a dark ground with a faint diamond pattern instead of the brick walls, a soft shadow around the window and red
  stones on the corners. The title plate on the top edge has pointed ends and lies above the frame: no line runs
  through the name any more. The map is set into the window with a soft inner shadow, the map levels are tabs standing
  on it, the next stop of the list sits on a warm row of its own. Gold-framed buttons instead of the red ones (the
  main button of a dialog a little brighter, disabled buttons look disabled), close and smaller as signs like the gear.
- Scarlet Monastery and Dire Maul: on entering, the map shows the right wing at once, the game's map tells it. Before,
  it opened on the wing you saw last and only switched in the first named room.
- In every window style the choice fields have an arrow instead of a "v", and the text of the buttons keeps its size
  under the mouse.

## 1.1.1

- The four levels below ground in Blackmaw Hold have names in every language of the game now, in the level tabs and
  in the notes. The game itself does not name them; the names follow Santiago Reyes' maps and the words the game uses
  for its own places (depths, elders, groves).

## 1.1.0

- The notes on the routes and maps are in every language of the game now: French, Spanish, Korean and Chinese
  (simplified and traditional) are new; Russian and Brazilian Portuguese use more of the game's own names (NPCs, items)
  and have a few fixes. Names come from the game where it has them.
- Blackmaw Hold: the maps of Santiago Reyes with all six levels (outside, the Festering Grotto and four levels below
  ground) and a first route from a video run: Withermaw, Bonesnout, Blackmaw Behemoth, Varrox, Elder Shaman Bloodmane
  and Unbound Spirit; Impaan the Imprisoner as an optional stop (place from one source only), Moontouched Wanderer and
  Gortek the Apprentice as rares. Below ground the map does not switch levels by itself, use the level tabs.
- Better routes for the other new dungeons: the boss spots were compared across guides with maps, other addons, the
  game's NPC positions and more run videos.
  - Ruins of Lordaeron: five bosses moved to where they stand; The Butcher is called The Baron in the game.
  - The Hall of Thanes: the way leads through the Dark Iron cave, because the door north of Anvilmar's Rest only opens
    after Plunder; Infurnus is called Magmatus in the game.
  - Excavation Site: Wetlands: the way leads over the Lost Dig Site, Highland Horror (only for an Alliance quest) is
    north of it.
  - City of Dalaran: Arcanic Enigma is the boss list's Mana Elemental and ticks itself off.
  - Krol'dok Stronghold: Handler Ashka is optional (many groups skip her), Tunk and Zalfan Moonshadow are not rares,
    Overseer Mugg moved east.
  - Alcaz Prison: new spots for Ca'zass, Katerina, Blazeroar and The Questioner, the stairs at the west junction.
  - The Drowned City: new spots for Zul'Alai, Var'Taka, Deathless Marrow and the Primeval Elemental (on the round
    platform at Ataal'Byzal, dive in at the south-east corner of the central pool); the rares Gill and Pyromancer
    Braxton are on the route.
  - The Shaper's Terrace: Cinder (summoned with red Power Crystals at Ruby Spring) and King Op (rare, place from one
    source only) are on the route; the four console bosses are optional; Titanosaur and Bolt moved.
- Where the game shows another name than its boss list, the note says it.

## 1.0.15

- The notes on the routes and maps are in Russian too now, in the Russian client: stops, route notes and map notes
  (207 texts). Names come from the game where it has them; other names (some NPCs and quest items) stay English.

## 1.0.14

- The room setting now covers your group too: "Show rooms on the map (yours and your group's)" in the gear menu
  switches the gold glow of your room and the blue glow and names of your group's rooms together. Off at first.
- Switching it off takes effect at once, and no glow stays behind on the map if drawing a room was interrupted.

## 1.0.13

- The Shaper's Terrace has a rough route now, from a video guide (the minimap during each fight, matched with the
  game's own minimap): Titanosaur by the entrance, Izha'Rel and Tor'Rel (the game's Ravasaur Hunters), Direhorn
  Matriarch, Thunderhoof, Venomridge, Bolt, Snowtalon, Vitrix and Nanaya on the island, in the order of the video.
  Cinder and King Op from the game's boss list did not show up there and are not placed yet. The places are
  approximate, corrections are welcome.
- Your room on the map is off at first now (also after updating): the map still follows you to the level of the
  room you are in, but the room only glows on the map when you tick "Show your room on the map" in the gear menu.
- Rooms glow softly instead of the boxes: a gently pulsing golden glow with soft edges for your room, a blue one
  for the rooms of your group.

## 1.0.12

- Alcaz Prison has a rough route now, over both levels, from a video guide (the minimap during each fight,
  matched with the game's own minimap; the level from the area name the game shows above the minimap):
  Tidemistress Ca'zass and Overseer Wrex on the main level, down the stairs into Maximum Security to Katerina the
  Cleaner and Blazeroar, and back up to The Questioner. Commander Folkar in the cells (hostile for the Alliance, a
  quest giver for the Horde) is an optional stop. The places are approximate; the place of The Questioner is the
  least certain, corrections are welcome.

## 1.0.11

- Checkmarks no longer stay after a reset of the dungeon. WoW: Forever tells addons nothing about which copy of a
  dungeon you are in, so the addon starts over at two moments: when the game reports the reset (the player who
  resets gets that message, and the addon passes it on to group members who have it too), and when a boss that
  already died in this run is fought again, which is only possible in a new copy. Bosses ticked by hand do not
  count for that.

## 1.0.10

- Krol'dok Stronghold has a rough route now, from two video guides (the minimap during each fight, matched with
  the game's own minimap): Slavecrusher Grox on the open ground in the west, Twilight Commander Zarmok among the
  buildings in the middle, Handler Ashka in the yard in the east, Nar'gurk at the ritual circle on the stone walkway
  and Overseer Mugg in the large hall at the top. Tunk (he drops Krol'dok Moulding) and Zalfan Moonshadow are rare
  stops, Bossman Toof at the north-east end of the large wooden bridge is an optional stop (he is not in the game's
  boss list). The places are approximate; corrections are welcome.

## 1.0.9

- The notes at the stops, on the maps and about the map art are now also in Brazilian Portuguese (asked for on
  CurseForge). Places and bosses carry the game's own Portuguese names where the client has them. Corrections by
  native speakers are welcome.

## 1.0.8

- City of Dalaran has a better rough route, from a video guide (the minimap during each fight, matched with the
  game's own minimap): the way out of the sewers is on the route now (at Atrexis turn right into the channel to the
  east; at the end of the pipe a portal takes you up into the city, north of Krasus' Landing; a "P" square switches
  between the two map levels). Mana Devourer stands in the courtyard north of the Violet Hold, Unstable Sentinel and
  the optional Arcanic Enigma closer to where they are fought; Arcane Anomaly and the Fel Ancient were confirmed.

## 1.0.7

- The Drowned City has a rough standard route, "Approximate (from guides)": Zul'Alai in the Sunken Hollow, Var'Taka in
  the Deep Archives, Captain Dreadrise at the Altar of the Serpent, Deathless Marrow in the Eternal Amphitheater and
  Min'loth the Serpent at the Abyssal Dais, the optional Primeval Elemental under water in Ataal'Byzal. The area of
  each boss comes from a video guide (the area name the game shows above the minimap during the fight), the way to
  the hidden room from written guides; the spots within the areas are approximate.
- City of Dalaran: the Fel Ancient now stands where the game files place a sound at him.

## 1.0.6

- Alcaz Prison has a second map level, Maximum Security, from the second map of the prison by Santiago Reyes
  (Atlas de Azeroth: Forever). When the game names Maximum Security as your area, the map turns to that level.
  The game gives the rest of the prison no names of its own, so back on the main level use the level tabs above
  the map.
- The game's minimap pictures of Alcaz Prison are split the same way between the two levels (19 building parts
  above, 11 below).

## 1.0.5

- The Shaper's Terrace and Alcaz Prison show the new maps of Santiago Reyes (Atlas de Azeroth: Forever, used with
  his permission). Of the nine new dungeons only Blackmaw Hold still uses the map the addon draws from the game's
  files.
- Alcaz Prison: 1.0.4 drew only the lowest level of the prison by mistake (a mixed-up height range); the whole prison
  is on the map now, and the game's minimap pictures cover all 30 building parts.

## 1.0.4

- Five more new dungeons, which came into the game client with the update of November 7: The Drowned City,
  Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold and The Shaper's Terrace (levels 35 to 60). The game has no
  map art for them: The Drowned City and Krol'dok Stronghold show the new maps of Santiago Reyes (Atlas de
  Azeroth: Forever, used with his permission), for the other three the addon draws the maps from the game's
  files (walkable floors, terrain, water, walls, the names of the areas). Their bosses tick themselves off,
  their rooms light up where the game names them. No standard routes yet: no guide places their bosses so far; draw your
  own or use "Route from the last run".
- Rough routes: Highland Horror (Excavation Site: Wetlands, at the Lost Dig Site) and Lyn the Ignored (City of
  Dalaran, summoned with the Tome of Dalaran in the room with planks over water on the east side of the
  Underbelly) are optional stops now, on side paths, placed after warcraft.wiki.gg. Their kills tick them off.
- Boss lists from the game client of November 7: in City of Dalaran the Shade of the Archmage and in Ruins of
  Lordaeron Rath'mael now come last, as on the rough routes. Room names from the same client: Runeweaver
  Lounge in Dalaran is a room of its own.

## 1.0.3

- The four new dungeons have rough standard routes, "Approximate (from guides)": where the bosses
  stand comes from the texts of written guides (Icy Veins), the order from the game's boss list, and
  the paths follow the floors on the maps of Santiago Reyes. The places are approximate, and every
  stop says what is known about it. Bosses no guide places yet are not on the route: Highland Horror
  (Excavation Site), Mana Elemental, Mana Wraith and Lyn the Ignored (City of Dalaran).
  - The Hall of Thanes: Faldrim Anvilmar, Infurnus on a side path (place inferred, not confirmed),
    Plunder, Durgen Dirgehammer.
  - Ruins of Lordaeron: from King's Alley through the south and the west to Rath'mael in the middle;
    the Lordaeron Captain (rare, Horde only) is marked.
  - Excavation Site: Wetlands: Saltspine on the lake, Shadetooth, Relic Guardian.
  - City of Dalaran: Atrexis in the Underbelly first, then Krasus' Landing, the Violet Hold, the
    middle of the city, the north end and the Violet Citadel. Arcanic Enigma, named in a guide but
    not in the game's boss list, is an optional stop and does not hold up the run.
- City of Dalaran now opens on the Underbelly, where the first boss of the route stands.

## 1.0.2

- The small map can be resized: drag the grip in its lower right corner (at least 200 x 150). Size
  and place are kept; "Reset window size and position" in the gear menu brings back the default.

## 1.0.1

- Small map when you enter a dungeon: the map shows small and slightly transparent at the right edge
  of the screen (fully visible while the mouse is over it) and follows your run like the big map.
  "+" makes it the full route map, X closes it, and it closes when you leave the dungeon. In the
  route map, "-" makes it small again; /fdr, the key binding and the minimap button open the route
  map. Drag the small map by its title bar.
- The gear button chooses what shows on entering a dungeon: the small map (new default), the route
  map or nothing. "Open automatically in dungeons" is gone; who had it on keeps the route map.

## 1.0.0

- Release for the launch of WoW: Forever. Checked against the live game client (build 1.60.1.70707):
  the boss list is the same as in the beta, there are no new dungeons, and every map art file the
  addon draws is in the client.
- Upper Blackrock Spire is a dungeon of its own with a standard route: from the entrance through
  Dragonspire Hall, the Hall of Binding and the Rookery to the Hall of Blackhand, the stadium, the
  Furnace and the Spire Throne. Pyroguard Emberseer, Warchief Rend Blackhand, The Beast, General
  Drakkisath and Lord Valthalak (optional, summoned) tick themselves off; Solakar Flamewreath,
  Goraluk Anvilcrack and Jed Runewatcher are ticked by hand. The map is Blizzard's old seventh map
  level of Blackrock Spire, which is still in the game client; Dragonspire Hall and the Hall of
  Binding are shown on the map levels of the Lower Spire. Its rooms light up, and Dragonspire Hall or
  a kill there switches the map from Lower to Upper Blackrock Spire.
- Lower Blackrock Spire: Dragonspire Hall and the Rookery belong to the Upper Spire now; before,
  entering them showed the Lower Spire.
- Stratholme, living side: Ezra Grimm, who took the place of Fras Siabi, is an optional stop at his
  tobacco box; his kill ticks him off.
- Blackrock Depths: The Vault is an optional stop. Watchman Doomgrip appears once all 12 relic
  coffers in the Vault are open; his kill ticks it off.

## 0.5.21

- The four new dungeons show the maps of Santiago Reyes (Atlas de Azeroth: Forever), used with his
  permission, with his name at the top of the map. City of Dalaran gets the Underbelly as a second
  map level; the map switches there when the game reports the Underbelly. Rooms light up on his
  maps, and the game's minimap pictures stay available behind the gear button. Routes you drew
  yourself on the old maps of these dungeons need to be drawn again.

## 0.5.20

- More of the bosses the game reports are on the routes now, so their kills tick them off:
  Houndmaster Grebmar (Blackrock Depths, before only a note), Cho'Rush the Observer (Dire Maul
  North; optional in the tribute run, where he stays alive) and Shadowpriest Sezz'ziz (Zul'Farrak,
  together with Nekrum).
- Optional stops (+) with a short note: Ribbly Screwspigot and Princess Moira Bronzebeard (Blackrock
  Depths), Postmaster Malown, the Crimson Hammersmith and the Black Guard Swordsmith (Stratholme),
  Kormok (Scholomance) and Lord Hel'nurath (Dire Maul West).

## 0.5.19

- Map notes where the drawn map marks a boss that WoW: Forever does not have there: the map art of
  some dungeons comes from later versions of the game (Ragefire Chasm, Wailing Caverns, Maraudon, the
  Deadmines). In the Wailing Caverns the drawn map also leaves out the Winding Chasm, where Lord
  Pythas and Skum stand; a note says so, and the game's minimap pictures show it. The notes show with
  every route, not with the minimap pictures.
- Stratholme, living side: Malor the Zealous is on the route now, between Timmy the Cruel and Cannon
  Master Willey; his kill ticks him off.
- Lower Blackrock Spire: Urok Doomhowl and Bannok Grimaxe stand on the map level Hall of Blackhand,
  Overlord Wyrmthalak in the Chamber of Battle, as the game's map shows them; the route leads there.

## 0.5.18

- New installs start in the window style "Gilded", and it comes first in the style menu. A style
  chosen before stays; the gear button switches between all four.
- The preview images show the new style.

## 0.5.17

- New window style "Gilded" behind the gear button: dark brick walls in a gold frame with a title
  plate, the dungeon as title with its level and entrance below, the map levels as tabs, a head line
  over the stops with the progress, the next stop with a gold edge, and a footer with the run time.
  The other styles stay as they are.

## 0.5.16

- Paths for the raids: the standard routes now lead from the entrance from boss to boss, over the
  walkable floors in the game's files (around lava and deep water, through the doors). Blue squares
  switch the map level in Blackwing Lair and Ahn'Qiraj Temple; in Naxxramas each quarter starts at
  the center.
- Zul'Gurub, Ruins of Ahn'Qiraj and Ahn'Qiraj Temple come with two routes: "Full clear" with the
  optional bosses, and "Efficient" with only the bosses on the way to the last one. Zul'Gurub's
  bosses stand in their areas of the game, at the skulls of its map where it has one.

## 0.5.15

- The game's minimap pictures for every dungeon and raid: gear button, "Map from the game's
  minimap" (until now only for the four new dungeons). Each map level shows the pictures of the
  building parts the game puts on it, outdoors those of the terrain, turned and placed where the
  map art lies, so routes, rooms and notes fit. Off by default.

## 0.5.14

- The four new dungeons can show the game's own minimap pictures instead of the drawn maps: gear
  button, "New dungeons: map from the game's minimap". Outdoors these are the pictures of the
  terrain, in The Hall of Thanes those of each part of the building, put together into one map.
  Routes, rooms and notes lie on them as on the drawn maps. Off by default.

## 0.5.13

- All seven raids of WoW: Forever: Molten Core, Onyxia's Lair, Blackwing Lair, Zul'Gurub, Ruins of
  Ahn'Qiraj, Ahn'Qiraj Temple and Naxxramas, with the game's map art, the rooms and areas the game
  names, and bosses that tick themselves off. The standard route "Bosses" shows each boss where the
  game's dungeon journal has it (no paths yet); Zul'Gurub has no boss positions in the journal.
- In the dungeon list the raids sit in their own submenu "Raids", so the list stays short.
- Entrances of the raids for the waypoint, except Naxxramas (the game's table only knows its
  Northrend entrance).

## 0.5.12

- Window styles behind the gear button ("Window style"): Dark (as before), Parchment (light like the
  map art, with dark text) and Classic (the game's gold dialog frame, fields like its tooltips). The
  style applies at once to the map window, the small display and the dialogs.

## 0.5.11

- Your group on the map: the rooms the game names for the others in your group (with the addon)
  light up blue, with their names. A stop ticked by hand (a rare, say) is ticked for the whole
  group.
- Show a stop to your group: Alt-click it on the map or in the stop list. A ring marks it on the
  map of everyone in the group for half a minute, and their chat names it.
- Route from the last run: the addon notes the rooms and bosses of your run. "Route from the last
  run" in the route menu turns them into an own route, the bosses where they fell and the path
  through the rooms in the order of the run. A first route for a dungeon without a standard route,
  without drawing; the editor refines it.
- Recommend a route of the route list: a route you took over from the list can be recommended once
  (route menu). The list shows recommended routes first, with their number; the author's addon
  counts them, and they stay when the author improves the route.
- Last runs: the mouse on the run time above the stop list shows your last ten runs of the dungeon.
- The small display names the room of the next boss, where the game names one.
- Right-click on the minimap button: show or hide the map, the small display and the route list
  channel, without opening the window.
- Text size of the stop list (gear button).

## 0.5.10

- Route list: put an own route in the list (route menu, "Share", "In the route list") and every
  player with the addon can take it over with one click (route menu, "Route list"). The list
  reaches your guild at once and every party you play in; "Refresh the list" also asks the players
  in the chat channel FDRoutes, which the addon joins and hides from your chat (switch it off behind
  the gear button).
- The route itself comes by whisper from its author or from someone who took it over, so it stays
  available while the author is offline.
- Blizzard lets addons send no hidden messages to a chat channel; the request there is the short
  line "FDR:Q", which the addon hides, and the answers come by whisper.

## 0.5.9

- The four new dungeons of WoW: Forever: The Hall of Thanes, Ruins of Lordaeron, Excavation Site:
  Wetlands and City of Dalaran. The game has no map art for them, so the addon brings its own maps,
  drawn from the floor plans in the game's files (buildings, terrain, water, walls). The areas and
  named places the game reports light up like the rooms of the classic dungeons ("You are in:
  King's Alley"), and the bosses are known, so stops named like them tick themselves off.
- No standard routes for them yet: create your own route ("New route") or import one.
- Boss names from the current Forever client (one Korean name changed).

## 0.5.8

- Dungeon names as WoW: Forever names its zones, the text you see when you enter: Deadmines,
  Stormwind Stockade, Sunken Temple; in German Todesminen, Blackrocktiefen, Burg Shadowfang,
  Ragefireabgrund, Blackfathom-Tiefe, Verlies von Stormwind, Kral and Hügel von Razorfen,
  Versunkener Tempel. The other languages used the game's names already. A map level named after
  its dungeon carries the same name.
- Lower Blackrock Spire: the game has one zone for both spires; the name adds "Lower" like the
  game's group finder does.

## 0.5.7

- The way to the dungeon: outside a dungeon its entrance stands above the stop list ("Entrance:
  Westfall"). A click sets a map pin there that the game tracks, so the arrow on the screen leads
  to the entrance. Also `/fdr way`. The positions come from the game: WoW: Forever's own map points
  where it has them (Wailing Caverns, Uldaman, Maraudon, Temple, Scholomance), else Blizzard's table
  of dungeon entrances.
- Dungeons for your level: in the dungeon list the names are coloured by your level like quests
  (red too high, orange a bit high, green fitting, grey easy), the level above the stop list too.
- Run time: the clock starts when you enter the dungeon and stops at the last boss. The time and
  your best time per dungeon stand above the stop list, and the chat tells a new best time.
  "New run" starts the clock again.
- Small display in dungeons (gear button, off by default): a small movable box with the dungeon,
  bosses down, run time, the next boss and the room you are in, for when the map stays closed. A
  click opens the map.
- The route menu has a "Share" submenu: send to the group, send to the guild (new), post the boss
  order in the group chat as plain text for players without the addon (new; outside a group only
  you see it), export.
- Seven more languages: French, Spanish, Portuguese, Russian, Korean and Chinese (simplified and
  traditional). Names of bosses, dungeons, map levels and rooms come from the game in every
  language; the addon's own texts are translated, corrections are welcome. Notes on the maps stay
  English (German in the German client).
- Boss names in Russian, Korean and Chinese link a stop to its boss and tick it off (letters
  beyond the Latin alphabet were ignored when comparing names).

## 0.5.6

- Where you are, as well as the game allows: inside dungeons WoW gives addons no position, but
  it names the room you are in (the subzone, like the text above the minimap). The addon now
  knows where these rooms lie, taken from the game's own building files: the room lights up on
  the map, its name stands below ("You are in: Mast Room"), and the map follows you to its
  level. Between named rooms and in dungeons without them the map follows your boss kills.
- Rooms come with all dungeons except Shadowfang Keep, The Stockade, Razorfen Kraul, Zul'Farrak and
  Dire Maul (there only the entrance of East and West): the game names no rooms there.
- Scarlet Monastery: the first named room tells the wing, before the first boss.
- The crosshair button shows where you are: your room, else the next open boss.
- `/fdr pos` also prints the room text of the game and the room the addon recognized.
- Copyright: the settings menu ends with version and copyright, the download now contains the
  license (LICENSE.txt).

## 0.5.5

- The minimap ping experiment of 0.5.4 is gone again. Inside dungeons WoW: Forever reports the
  position of a minimap ping as 0, 0, also for pings you click yourself, so it cannot show where
  you stand. Its setting is removed from your saved settings. Inside dungeons the map follows
  your boss kills as in 0.5.3.

## 0.5.4

- Experiment: your own position inside dungeons through a minimap ping. Off by default, switch
  it on behind the gear button. When you enter a dungeon the addon pings the minimap once (your
  group sees it) and then follows that ping, so your arrow walks with you. Ctrl-click on the map
  sets your position by hand. If the game does not play along, the addon says so and stops.

## 0.5.3

- Fixed a Lua error when the mouse rests on the route button or on "New run" (issue #1).
- Button at the minimap: a click shows or hides the map, dragging moves it around the minimap.
  It can be switched off behind the gear button.
- WoW gives addons no position inside dungeons (since patch 7.1), so the arrow for you and your
  group could never show there. Instead the map now follows your run: after a boss kill it shows
  the level of the next open boss, and it opens there. The crosshair button shows the next open
  boss. The setting "Show my position and group" and the hint on the map are gone.
- Scarlet Monastery and Dire Maul: a boss kill tells which wing you are in.

## 0.5.2

- Share routes with your group in game: "Send to group" in the route menu or `/fdr send`. Group
  members with the addon are asked whether to take the route over; a route they already have is
  not added twice. Standard routes travel as a short hint, own routes in pieces of at most 255
  characters. Sending waits while the game holds addon messages back (boss fights).
- Imported routes (text or group) lose the "|" character in names and notes, so they cannot bring
  colour codes, links or pictures along.

## 0.5.1

- Hints in the tooltips and in the editor toolbar stand on separate lines. They were separated by
  the "|" character, which is a control character in WoW texts.
- README: preview images of the map window.

## 0.5.0

- Bosses tick themselves off: when the game reports a boss kill, its stop gets the checkmark. Rares
  without a boss fight stay manual. Can be switched off behind the gear button.
- Standard routes for the last three dungeons: Maraudon (purple and orange side, both to the
  Princess), Temple of Atal'Hakkar and Scholomance. All 24 classic dungeons now have a route.
- Boss names in the language of the game client, taken from the game's own boss list.
- Editor: a stop named like a boss of the dungeon is linked to it; the stop menu has "Boss in the
  game" to link it by hand. Shared routes keep the link.
- Scholomance: the stairs between the map levels are clickable on the map.
- Fixed boss names: Wolf Master Nandos, Grimlok, The Lost Dwarves.

## 0.4.0

The map moves into its own window and no longer needs a map addon.

- Own map window in the spirit of Mythic Dungeon Tools: dungeon and map level in the header, the map
  on the left, the stops on the right. Size and position can be changed, settings sit behind the
  gear button.
- The dungeon maps are the game's own map art, drawn by the addon. WoW: Forever has no dungeon maps
  in its map tables, so 0.3.0 could not show the routes without MapUtils; MapUtils is no longer
  needed.
- Your position as an arrow and your group as dots, where the game reveals them. Inside a dungeon
  the map follows you to the next map level; the crosshair button brings it back after browsing.
- Scarlet Monastery and Dire Maul: the wing is recognized by position.
- Zoom with the mouse wheel, move by dragging, right-click zooms out.
- Key binding (section AddOns) and an entry in the addon list at the minimap.
- Optional: open the map automatically when entering a dungeon.
- `/fdr` now opens and closes the map; `/fdr pos` prints the position data for bug reports.
- Dire Maul North uses one map level instead of two identical ones.
- Imported routes keep only what lies on the levels of their dungeon.
- Safe with the secret values of restricted instances (no errors, no guessing).

## 0.3.0

First public test version for the WoW: Forever beta.

- Routes on the world map for 21 classic dungeons, drawn on top of the dungeon maps of a map addon
  such as MapUtils. Color runs from the entrance to the last boss, arrows show the walking direction.
- Numbered boss pins in route order, rares and optional bosses, notes from the original maps
  (keys, events, quest items). Link pins switch to the next map level.
- Panel on the world map with the stops of the route and checkmarks per character. "New run" clears
  them, an old run is cleared automatically after three hours.
- Stratholme (living and undead side) and Dire Maul North (full clear and tribute run) have two
  standard routes each.
- Route editor: paths, side paths, stops and notes, drag to move, undo. Editing a standard route
  creates a copy.
- Export and import of routes as text.
- Own routes also for dungeons without a standard route, including the new Forever dungeons.
- English and German.
