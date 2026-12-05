Data/Quests.lua is made from classic-db, the world database of the CMaNGOS project for WoW 1.12:
https://github.com/cmangos/classic-db (commit 04bc47631b680b99cdfeee88488dafb5e871c207, file Full_DB/ClassicDB_1_12_1_z2815.sql.gz).
classic-db is released under the GPL v3; as it names no later version, Data/Quests.lua is under version 3
of the GPL as well. LICENSE.md here is that license, unchanged; as the README of classic-db asks, it is part of
this package. AUTHORS, unchanged, tells where the authors of classic-db are named and still calls the license
file LICENSE.mdown. classic-db says it contains Blizzard's material that is not under the GPL (COPYRIGHT.md,
unchanged); of it this addon uses IDs, counts, places and, as comments, the English quest titles.

Changes (Checkov23, 2026-12-05): only the quest goals of the classic dungeons were taken, as kind, count,
order and item; the positions where the goals spawn were turned into points on this addon's map floors,
rounded to 0.001 and merged when closer than 10 map pixels; goals dropped by a boss on the addon's
default route point to that stop instead. The tool that does this is tools/quest_export.py in
https://github.com/Checkov23/ForeverDungeonRoutes.

Data/Quests.lua also holds the goals of WoW Forever's own quests, which classic-db does not know (the quests
of the nine new dungeons and, in classic dungeons, some new quests whose goal a boss drops). They do not come
from classic-db: tools/forever_quests.json in the same repository lists them, compiled from public quest
databases (only facts such as IDs, counts, order and which boss is the goal or drops it, no places).

WoW Forever also lists some classic quests under a new number, or as a quest of its own for the other
faction. For these (pairs of numbers in tools/forever_quests.json, aliases) Data/Quests.lua gives the new
number the goals that classic-db has for the old one, in the same dungeons.
