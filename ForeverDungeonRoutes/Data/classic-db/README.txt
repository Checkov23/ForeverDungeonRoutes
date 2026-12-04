Data/Quests.lua is made from classic-db, the world database of the CMaNGOS project for WoW 1.12:
https://github.com/cmangos/classic-db (commit 04bc47631b680b99cdfeee88488dafb5e871c207, file Full_DB/ClassicDB_1_12_1_z2815.sql.gz).
classic-db is released under the GPL v3; as it names no later version, Data/Quests.lua is under version 3
of the GPL as well. LICENSE.md here is that license, unchanged; as the README of classic-db asks, it is part of
this package. AUTHORS, unchanged, tells where the authors of classic-db are named and still calls the license
file LICENSE.mdown. classic-db says it contains Blizzard's material that is not under the GPL (COPYRIGHT.md,
unchanged); of it this addon uses IDs, counts, places and, as comments, the English quest titles.

Changes (Checkov23, 2026-12-04): only the quest goals of the classic dungeons were taken, as kind, count,
order and item; the positions where the goals spawn were turned into points on this addon's map floors,
rounded to 0.001 and merged when closer than 10 map pixels; goals dropped by a boss on the addon's
default route point to that stop instead. The tool that does this is tools/quest_export.py in
https://github.com/Checkov23/ForeverDungeonRoutes.
