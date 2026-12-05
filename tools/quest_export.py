"""Schreibt die Questziele der Dungeons als Lua-Datei ins Addon (Data/Quests.lua).

Quelle: die Welt-Datenbank von CMaNGOS, classic-db (GPL-3.0, https://github.com/cmangos/classic-db), fest
auf Commit 04bc476 und dessen Vollstand Full_DB/ClassicDB_1_12_1_z2815.sql.gz (SHA-256 geprüft). Die
späteren Nachträge (Updates/*.sql) sind SQL-Skripte für einen MySQL-Server und werden nicht angewandt;
die Dungeon-Spawns aus Updates/Instances stecken schon im Vollstand (Todesminen: dieselben 207 GUIDs).
Der Dump wird nur gelesen und geparst (INSERT-Zeilen), nichts daraus wird ausgeführt.

Je Quest die Ziele wie im Questlog, mit Anzahl, und wo sie in der Instanz zu finden sind:
  - Gegner töten: Spawns des Gegners und der Gegner, die für ihn zählen (KillCredit1/2)
  - Gegenstände: Spawns der Gegner und Truhen, die ihn fallen lassen (Beute mit aufgelösten Referenzen,
    Gruppen teilen den Rest gleich, Behälter eine Stufe), ab MIN_CHANCE Prozent oder als Questbeute
  - Objekte benutzen: Spawns des Objekts
  - Orte erkunden: Bereichsauslöser (areatrigger_involvedrelation, Lage aus AreaTrigger des Forever-Clients)
Steht die Quelle als Halt in der Standardroute (gleicher englischer Name), kommt statt ihrer Spawns der
Halt (stops), auch wenn die Quelle keinen Spawn hat (Bosse, die erst gerufen werden, wie Rend oder Gahz'rilla).
Das gilt auch, wenn mehr als MAX_HALTE Bosse und dazu weitere Gegner einen Gegenstand fallen lassen
(Dunkeleisenabschaum): seit dem 04.12.2026 bekommen ihre Halte die Marke wie die übrigen, der Bericht nennt solche
Ziele (vorher kopierte das Werkzeug ihre Lage als Punkte, die nach einer Routenänderung veraltete, danach zeigte die
Laufzeit sie kurz als Punkte unter dem Halt). Die übrigen Spawns werden Punkte auf den Kartenebenen: Ebene nach dem
Kartenrechteck, wo
mehrere passen nach der Gebäudegruppe (Retail-UiMapAssignment mit Höhengrenze, neu nummerierte Kopien
über die Lage wie in raeume_export.py, Obere Schwarzfelsspitze über die Raumnamen), sonst nach der
Auffangzeile der Karte (WMOGroupID 0). Was auf keiner Ebene liegt oder unklar bleibt, fällt weg und
steht im Bericht. Punkte eines Ziels, die auf der großen Karte näher als MERGE_PX Pixel beieinander
liegen, werden zusammengelegt.

Welche Ziele: eines kommt in einen 5er-Dungeon (Schlachtzüge nur mit MIT_RAIDS), wenn es dort Spawns hat
und das Questlog die Quest dort einordnet (ZoneOrSort, auch über die Zonen vor dem Eingang, ZONEN_VOR; ein
Allerweltsbeute dann erst ab ANTEIL_ZONE in Dungeons) oder
mindestens die Hälfte seiner Spawns in Dungeons liegt (Schlachtzüge zählen ohne MIT_RAIDS als draußen); so
bleiben Allerweltsziele wie Stoff draußen. Je Ziel steht seine Stelle unter den Zielen seiner Art (n) und deren
Zahl (of), damit die Laufzeit die Stelle nur nutzt, wo das Spiel ebenso viele listet. Ein Gegenstand, der die Quest selbst
startet (item_template.startquest), ist kein Ziel: wer die Quest hat, hat ihn.

Die Quests, die WoW Forever neu eingeführt hat (die der neun neuen Dungeons und neue Quests mit Zielen in alten
Dungeons), kennt die Quelle nicht. Sie stehen von Hand gesammelt in der Handtabelle tools/forever_quests.json des
Addon-Repos (neben dem Addon-Ordner; Fakten aus Wowhead, WarcraftDB, Warcraft Tavern und foreverchanges.pro vom
04.12.2026): Art, Anzahl, Stelle, Gegenstand und die Halte der Standardroute, keine Orte.
Das Werkzeug prüft sie (Schlüssel und Halte wie im Addon, Art, Anzahl, Stelle, Gegenstandsnummer, keine Quest, die
die Quelle kennt) und bricht bei einem Fehler ab, statt ein Ziel still wegzulassen; dann kommen sie zu den Zielen
aus der Quelle. Ein Ziel ohne Halt steht im Spiel nur in der Liste am „!“.
Seit dem 05.12.2026 nennt die Handtabelle unter aliases klassische Quests, die WoW Forever auch unter einer neuen
Nummer führt oder als eigene Quest für die andere Fraktion: Die neue Nummer bekommt in jedem Dungeon, in dem die alte
Ziele hat, dieselben Ziele, in Data/Quests.lua
als Verweis am Ende (die Einträge der alten bleiben, wie sie sind). Geprüft wird: Nummern ohne führende Null, die neue
weder eine Quest der Quelle noch unter quests, die alte eine Quest der Quelle mit Zielen in einem Dungeon (damit kann
keine alte Nummer selbst ein Alias sein).

Aufruf: python -I quest_export.py <projektordner> [<addon-ordner> [<berichtsordner>]]
Ergebnis (Handtabelle aus <addon-ordner>/../tools/forever_quests.json):
addon/ForeverDungeonRoutes/Data/Quests.lua, addon/ForeverDungeonRoutes/Data/classic-db/
(LICENSE.md und AUTHORS der Quelle unverändert, README.txt mit Herkunft und Änderungen),
Bericht arbeit/quests/bericht.txt und arbeit/quests/quests.json (für die Prüfungen). Ein anderer Addon-Ordner
(etwa ein Arbeitsbaum des Addon-Repos) und ein anderer Berichtsordner lassen sich angeben, die Quelldaten bleiben
unter <projektordner>/quelle.

Eingaben: Im Projektordner liegt das Addon-Repo als Unterordner addon/, die Quelldaten unter quelle/. Selbst lädt
das Werkzeug classic-db (nach quelle/cmangos) und über wago.tools mit den Hilfen aus raeume_export.py die Tabellen
Map und WMOAreaTable des Forever-Clients 1.60.1.70245 (nach quelle/db2) sowie die Gebäudedateien (WDT, ADT, WMO)
von Forever 1.60.1.70245 und Retail 12.1.0.69933 (nach quelle/wmo und quelle/wmo_retail). Vorher in quelle/db2
liegen müssen Map_retail_enUS.csv und UiMapAssignment_retail.csv (Tabellen Map und UiMapAssignment von Retail
12.1.0.69933; raeume_export.py lädt sie bei seinem eigenen Lauf von wago.tools) sowie AreaTable_forever70338_enUS.csv
und AreaTrigger_forever70338.csv (Tabellen AreaTable und AreaTrigger des Forever-Clients 1.60.1.70338).
"""

import csv
import gzip
import hashlib
import json
import math
import re
import sqlite3
import subprocess
import sys
import time
from collections import Counter, defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import raeume_export as rx  # noqa: E402  (Gebäudegruppen, Drehung, Retail-Zuordnung)

COMMIT = "04bc47631b680b99cdfeee88488dafb5e871c207"
ROH = f"https://raw.githubusercontent.com/cmangos/classic-db/{COMMIT}/"
DUMP = "Full_DB/ClassicDB_1_12_1_z2815.sql.gz"
DATEIEN = {
    DUMP: "4f92db520868ab4e566726f68b5b2e380ae781209beaf22237b4f7f04600d0c0",
    "LICENSE.md": "8b1ba204bb69a0ade2bfcf65ef294a920f6bb361b317dba43c7ef29d96332b9b",
    "AUTHORS": "34d0bd78147053a9b51432ed0131c94ab40c281f22b03aa286176e3480172c9c",
    "COPYRIGHT.md": "82d2406c330adb4e4b96795821f79e7c171332008f5827d9ddc6433045477385",
    "README.md": "e6547f5dd10dcf9c6ee91abe7e96a69772a0cd697c95c19d95789794a23bc546",
}
TABELLEN = {
    "quest_template", "creature", "creature_template", "creature_spawn_entry", "gameobject",
    "gameobject_template", "gameobject_spawn_entry", "spawn_group", "spawn_group_spawn", "spawn_group_entry",
    "creature_loot_template", "gameobject_loot_template", "item_loot_template", "reference_loot_template",
    "areatrigger_involvedrelation", "item_template", "db_version",
}
MIN_CHANCE = 1.0   # Prozent; Questbeute (negative Chance) zählt immer
MERGE_PX = 10      # Punkte eines Ziels näher als das (Pixel der 1002x668-Karte) werden einer (so groß
                   # wie ein Punkt auf der großen Karte, zwei solche lägen fast ganz übereinander)
MIT_RAIDS = False  # Schlachtzüge: Ruf- und Setquests verlangen dort Beute von jedem Gegner (Naxxramas allein
                   # fast 30 000 Punkte), das ist kein Weg, sondern Rauschen; gefragt waren Dungeonquests
ANTEIL = 0.5       # Mindestanteil der Spawns in Instanzen, wenn das Questlog die Quest woanders einordnet
ANTEIL_ZONE = 0.2  # ordnet das Questlog sie hier ein: Mindestanteil für Allerweltsbeute (keine Questbeute); gemessen
                   # 03.12.2026: Manatrank 3 %, Sternrubin 10 %, Süßer Nektar 13 % draußen, Zerbrochene Halskette 25 % drin
MAX_HALTE = 3      # mehr Bosse, die einen Gegenstand fallen lassen, und dazu weitere Gegner: im Bericht genannt
# Questlog-Zonen der Dungeons, die als Gebiet vor dem Eingang auf dem Kontinent stehen: Schwarzfelsspitze,
# Schwarzfelstiefen, Gnomeregan, Zul'Farrak, Uldaman, Kral der Klingenhauer
ZONEN_VOR = {1583: 229, 1584: 230, 133: 90, 978: 209, 1517: 70, 1717: 47}
DREHUNG = "A"      # wie raeume_export.py (dort liegen damit 99.7 % der Routenpunkte in Gebäudegruppen)
ART = {"monster": 0, "object": 1, "item": 2, "event": 3}
HANDTABELLE = "forever_quests.json"  # im Ordner tools/ des Addon-Repos, neben dem Addon-Ordner
WORT = {"monster": "Gegner", "object": "Objekt", "item": "Gegenstand", "event": "Ereignis"}


# ---------------------------------------------------------------- Quelle laden

def sha256(pfad: Path) -> str:
    h = hashlib.sha256()
    with pfad.open("rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def hole_quelle(ordner: Path) -> None:
    """Lädt die festen Dateien des Commits (einmal) und prüft ihre Prüfsummen."""
    ordner.mkdir(parents=True, exist_ok=True)
    for name, soll in DATEIEN.items():
        ziel = ordner / Path(name).name
        if not ziel.exists():
            for versuch in range(4):
                if subprocess.run(["curl", "-s", "-f", "-o", str(ziel), ROH + name]).returncode == 0:
                    break
                ziel.unlink(missing_ok=True)
                time.sleep(2 + 3 * versuch)
        if not ziel.exists():
            raise SystemExit(f"Download fehlgeschlagen: {ROH + name}")
        ist = sha256(ziel)
        if ist != soll:
            raise SystemExit(f"{ziel.name}: SHA-256 {ist}, erwartet {soll}")


CREATE_RE = re.compile(r"^CREATE TABLE `([^`]+)` \(")
SPALTE_RE = re.compile(r"^\s+`([^`]+)` ")
INSERT_RE = re.compile(r"^INSERT INTO `([^`]+)`(?: \(([^)]*)\))? VALUES\s*")
TOKEN_RE = re.compile(r"""'((?:[^'\\]|\\.)*)'|(NULL)|(-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)|(\()|(\))|(,)|(;)|(\s+)""", re.S)
ESC = {"0": "\0", "n": "\n", "r": "\r", "t": "\t", "Z": "\x1a", "b": "\b"}
ESC_RE = re.compile(r"\\(.)", re.S)


def werte(text: str, pos: int) -> list:
    """Die Zeilen eines INSERT ... VALUES (...),(...); als Listen."""
    zeilen, zeile = [], None
    while pos < len(text):
        m = TOKEN_RE.match(text, pos)
        if not m:
            raise ValueError(f"Unerwartetes Zeichen bei {pos}: {text[pos:pos + 60]!r}")
        pos = m.end()
        s, null, zahl_, auf, zu, komma, ende, leer = m.groups()
        if leer is not None or komma is not None:
            continue
        if auf is not None:
            zeile = []
        elif zu is not None:
            zeilen.append(zeile)
            zeile = None
        elif ende is not None:
            break
        elif null is not None:
            zeile.append(None)
        elif zahl_ is not None:
            zeile.append(float(zahl_) if any(c in zahl_ for c in ".eE") else int(zahl_))
        else:
            zeile.append(ESC_RE.sub(lambda e: ESC.get(e.group(1), e.group(1)), s))
    return zeilen


def importiere(gz: Path, ziel: Path) -> None:
    """MySQL-Dump (gz) -> SQLite, nur die Tabellen in TABELLEN, nur einmal."""
    if ziel.exists():
        return
    tmp = ziel.with_suffix(".tmp")
    tmp.unlink(missing_ok=True)
    con = sqlite3.connect(tmp)
    spalten, aktuell = {}, None
    with gzip.open(gz, "rt", encoding="utf-8", errors="replace") as fh:
        for zeile in fh:
            m = CREATE_RE.match(zeile)
            if m:
                aktuell = m.group(1)
                spalten[aktuell] = []
                continue
            if aktuell is not None:
                ms = SPALTE_RE.match(zeile)
                if ms:
                    spalten[aktuell].append(ms.group(1))
                elif zeile.startswith(")"):
                    if aktuell in TABELLEN:
                        con.execute(f'DROP TABLE IF EXISTS "{aktuell}"')
                        con.execute(f'CREATE TABLE "{aktuell}" (' + ", ".join(f'"{c}"' for c in spalten[aktuell]) + ")")
                    aktuell = None
                continue
            mi = INSERT_RE.match(zeile)
            if not mi:
                continue
            satz = zeile
            while not satz.rstrip().endswith(";"):
                weiter = fh.readline()
                if not weiter:
                    break
                satz += weiter
            tabelle = mi.group(1)
            if tabelle not in TABELLEN:
                continue
            mi = INSERT_RE.match(satz)
            zeilen = werte(satz, mi.end())
            if mi.group(2):
                namen = [c.strip().strip("`") for c in mi.group(2).split(",")]
                idx = {c: i for i, c in enumerate(namen)}
                zeilen = [[z[idx[c]] if c in idx else None for c in spalten[tabelle]] for z in zeilen]
            k = len(spalten[tabelle])
            if any(len(z) != k for z in zeilen):
                raise ValueError(f"Tabelle {tabelle}: Zeilen mit falscher Spaltenzahl")
            con.executemany(f'INSERT INTO "{tabelle}" VALUES ({",".join("?" * k)})', zeilen)
    fehlt = TABELLEN - set(spalten)
    if fehlt:
        raise SystemExit(f"Tabellen fehlen im Dump: {sorted(fehlt)}")
    con.commit()
    con.close()
    tmp.rename(ziel)


# ---------------------------------------------------------------- Addon-Daten

def lies_addon(addon: Path):
    data = addon / "Data"
    dungeons = []
    for m in re.finditer(r'key = "(\w+)", instanceID = (\d+), floors = \{ ([\d, ]+) \}([^\n]*)',
                         (data / "Dungeons.lua").read_text(encoding="utf-8")):
        dungeons.append(dict(key=m.group(1), instanz=int(m.group(2)),
                             ebenen=[int(f) for f in m.group(3).split(",")], raid="raid = true" in m.group(4)))
    rechtecke = {int(m.group(1)): tuple(float(v) for v in m.group(2).split(","))
                 for m in re.finditer(r"\[(\d+)\] = \{[^\n]*world = \{ ([-\d., ]+) \}",
                                      (data / "Floors.lua").read_text(encoding="utf-8"))}
    text = (data / "DefaultRoutes.lua").read_text(encoding="utf-8")
    halte = defaultdict(list)
    for m in re.finditer(r'DR\.DefaultRoutes\["(\w+)"\] = \{', text):
        ende = text.find("\nDR.DefaultRoutes[", m.end())
        for s in re.finditer(r'\{kind="(boss|rare|optional)", floor=(\d+), x=([\d.]+), y=([\d.]+), name="((?:[^"\\]|\\.)*)"',
                             text[m.end():ende if ende > 0 else len(text)]):
            halte[m.group(1)].append(dict(art=s.group(1), ebene=int(s.group(2)), u=float(s.group(3)),
                                          v=float(s.group(4)), name=s.group(5).replace('\\"', '"')))
    return dungeons, rechtecke, halte


def lies_handtabelle(pfad: Path, dungeons, halte, quelle_ids):
    """Die von Hand gesammelten Ziele der Forever-eigenen Quests (tools/forever_quests.json), geprüft.

    Gibt ({Schlüssel: {Quest: [Ziel, ...]}}, {Quest: Titel}, {neue Nummer: alte Nummer}) mit Zielen im Format derer
    aus der Quelle zurück (ohne Punkte). Jeder Fehler bricht ab: ein Tippfehler im Halt gäbe sonst still keine Marke,
    eine falsche Stelle ein falsch zugeordnetes Ziel. Ob die alte Nummer eines Alias Ziele in einem Dungeon hat, prüft
    main, sobald die Ziele aus der Quelle feststehen.
    """
    if not pfad.is_file():
        sys.exit(f"Handtabelle fehlt: {pfad}")
    doppelt = []

    def ohne_doppelte(paare):   # json behielte von doppelten Schlüsseln still nur den letzten
        obj = {}
        for k, v in paare:
            if k in obj:
                doppelt.append(k)
            obj[k] = v
        return obj

    try:
        roh = json.loads(pfad.read_text(encoding="utf-8"), object_pairs_hook=ohne_doppelte)
    except ValueError as e:  # JSONDecodeError (auch BOM, führende Null in einer Zahl) und UnicodeDecodeError
        sys.exit(f"Handtabelle {pfad} fehlerhaft: kein gültiges JSON in UTF-8 ohne BOM ({e})")
    if (not isinstance(roh, dict) or set(roh) - {"about", "fields", "quests", "aliases"}
            or not isinstance(roh.get("quests"), dict)):
        sys.exit(f"Handtabelle {pfad} fehlerhaft: oben nur about, fields, quests (Pflicht, ein Objekt) und aliases")
    keys = {d["key"] for d in dungeons}
    raids = {d["key"] for d in dungeons if d["raid"]}
    fehler, daten, titel = [], {}, {}
    if doppelt:
        fehler.append(f"doppelte Schlüssel {sorted(set(doppelt))}")
    arten_je_quest = defaultdict(dict)   # Quest -> {Art: Zahl der Art (of)}, über alle Dungeons gleich
    stellen_je_quest = defaultdict(set)  # Quest -> {(Art, Stelle)}, jede Stelle nur in einem Dungeon
    for key, quests in sorted(roh["quests"].items()):
        if key not in keys:
            fehler.append(f"{key}: kein Dungeon des Addons")
            continue
        if key in raids and not MIT_RAIDS:
            fehler.append(f"{key}: Schlachtzug, die gehen ohne MIT_RAIDS nicht in die Questdaten")
            continue
        if not isinstance(quests, dict):
            fehler.append(f"{key}: die Quests sind kein Objekt")
            continue
        namen = {h["name"] for h in halte.get(key, [])}
        for qid_text, q in sorted(quests.items()):
            if not re.fullmatch(r"[1-9][0-9]*", qid_text):  # nur ASCII-Ziffern, wie bei den Aliasen
                fehler.append(f"{key} {qid_text}: keine Questnummer (Ziffern ohne führende Null)")
                continue
            qid = int(qid_text)
            if not isinstance(q, dict) or set(q) - {"title", "goals"} or not isinstance(q.get("goals"), list):
                fehler.append(f"{key} {qid}: eine Quest hat nur title und goals (eine Liste)")
                continue
            if qid in quelle_ids:
                fehler.append(f"{key} {qid}: die Quelle kennt die Quest, sie gehört nicht in die Handtabelle")
            name = q.get("title")
            if not isinstance(name, str) or not name.strip():
                fehler.append(f"{key} {qid}: Titel fehlt")
            elif any(ord(c) < 32 for c in name):
                fehler.append(f"{key} {qid}: Steuerzeichen im Titel (er steht als Kommentar in Data/Quests.lua)")
            elif titel.get(qid, name) != name:
                fehler.append(f"{key} {qid}: anderer Titel als in einem anderen Dungeon")
            titel[qid] = name
            ziele = []
            for i, g in enumerate(q["goals"], 1):
                wo = f"{key} {qid} Ziel {i}"
                if not isinstance(g, dict):
                    fehler.append(f"{wo}: kein Objekt")
                    continue
                unbekannt = set(g) - {"kind", "count", "n", "of", "id", "what", "stops"}
                if unbekannt:
                    fehler.append(f"{wo}: unbekannte Felder {sorted(unbekannt)}")
                art, anzahl, n, von, ding = g.get("kind"), g.get("count"), g.get("n"), g.get("of"), g.get("id")
                if art not in ART:
                    fehler.append(f"{wo}: Art {art!r}")
                    continue
                if type(anzahl) is not int or anzahl < 1:
                    fehler.append(f"{wo}: Anzahl {anzahl!r}")
                if type(n) is not int or type(von) is not int or not 1 <= n <= von:
                    fehler.append(f"{wo}: Stelle {n!r} von {von!r}")
                else:
                    if arten_je_quest[qid].setdefault(art, von) != von:
                        fehler.append(f"{wo}: andere Zahl der Art {art} als ein anderes Ziel der Quest")
                    if (art, n) in stellen_je_quest[qid]:
                        fehler.append(f"{wo}: Stelle {n} der Art {art} schon vergeben (je Quest gilt jede Stelle nur"
                                      " einmal, auch über die Dungeons hinweg)")
                    stellen_je_quest[qid].add((art, n))
                if art == "item" and (type(ding) is not int or ding < 1):
                    fehler.append(f"{wo}: Gegenstand ohne Nummer")
                if art != "item" and ding is not None:
                    fehler.append(f"{wo}: Nummer nur bei Gegenständen")
                was = g.get("what")
                if was is not None and (not isinstance(was, str) or any(ord(c) < 32 for c in was)):
                    fehler.append(f"{wo}: what kein Text oder mit Steuerzeichen")
                stops = g.get("stops", [])
                if (not isinstance(stops, list) or not all(isinstance(s, str) for s in stops)
                        or len(set(stops)) != len(stops)):
                    fehler.append(f"{wo}: Halte keine Liste von Namen oder doppelt")
                    stops = []
                for s in stops:
                    if s not in namen:
                        fehler.append(f"{wo}: Halt {s!r} nicht in der Standardroute von {key}")
                ziele.append(dict(art=art, anzahl=anzahl, nr=n, von=von, id=ding, stops=list(stops), pts={},
                                  text=f"{WORT[art]} {g.get('what') or ding or ''}".strip() + " (Handtabelle)",
                                  ordnung=len(ziele)))
            if not ziele:
                fehler.append(f"{key} {qid}: keine Ziele")
            daten.setdefault(key, {})[qid] = ziele
    # Aliase {neue Nummer: alte Nummer}: klassische Quests, die WoW Forever auch unter einer neuen Nummer führt oder
    # als eigene Quest für die andere Fraktion
    aliase = {}
    roh_aliase = roh.get("aliases", {})
    if not isinstance(roh_aliase, dict):
        fehler.append("aliases ist kein Objekt")
        roh_aliase = {}
    for neu_text, alt in sorted(roh_aliase.items()):
        wo = f"aliases {neu_text}"
        if not re.fullmatch(r"[1-9][0-9]*", neu_text):
            fehler.append(f"{wo}: keine Questnummer (Ziffern ohne führende Null)")
            continue
        neu = int(neu_text)
        if type(alt) is not int or alt < 1:
            fehler.append(f"{wo}: alte Nummer {alt!r} ist keine Questnummer")
            continue
        if neu in quelle_ids:
            fehler.append(f"{wo}: die Quelle kennt die neue Nummer, der Alias verdeckte ihre Ziele")
        if neu in titel:
            fehler.append(f"{wo}: die neue Nummer steht schon unter quests")
        if alt not in quelle_ids:   # die neue nie, die alte immer aus der Quelle: so gibt es keine Ketten
            fehler.append(f"{wo}: alte Nummer {alt} ist keine Quest der Quelle")
        aliase[neu] = alt
    if fehler:
        sys.exit(f"Handtabelle {pfad} fehlerhaft:\n  " + "\n  ".join(fehler))
    return daten, titel, aliase


def norm(name: str) -> str:
    return re.sub(r"[^a-z0-9]", "", name.lower().replace("’", "'"))


# ---------------------------------------------------------------- Ebenen

class Ebenen:
    """Welche Kartenebene des Addons ein Weltpunkt (Nord, West, Höhe) einer Instanz trifft."""

    def __init__(self, instanz, ebenen, rechtecke, modelle, zuordnung, auffang):
        self.instanz = instanz
        self.ebenen = [e for e in ebenen if e in rechtecke]
        self.rechtecke = rechtecke
        self.gruppen = modelle
        self.zuordnung = zuordnung
        self.auffang = auffang
        self.cache = {}

    def innen(self, e, x, y):
        min_x, min_y, max_x, max_y = self.rechtecke[e]
        return 0 <= (max_y - y) / (max_y - min_y) <= 1 and 0 <= (max_x - x) / (max_x - min_x) <= 1

    @staticmethod
    def in_gruppe(gr, x, y, z):
        p = gr["platz"]
        s = p["skala"]
        px, py, pz = p["pos"]
        n0, w0 = (0.0, 0.0) if p.get("global") else (rx.TILE_OFFSET - pz, rx.TILE_OFFSET - px)
        a, b = (x - n0) / s, (y - w0) / s
        c, sn = math.cos(gr["dreh"]), math.sin(gr["dreh"])
        lokal = (a * c + b * sn, -a * sn + b * c, (z - py) / s)
        lo, hi = gr["min"], gr["max"]
        return all(lo[i] - 0.5 <= lokal[i] <= hi[i] + 0.5 for i in range(3))

    def ebene(self, x, y, z):
        if (x, y, z) not in self.cache:
            self.cache[(x, y, z)] = self._ebene(x, y, z)
        return self.cache[(x, y, z)]

    def _ebene(self, x, y, z):
        auf = [e for e in self.ebenen if self.innen(e, x, y)]
        if len(auf) == 1:
            return auf[0], "Rechteck"
        if not auf:
            return None, "außerhalb aller Ebenen"
        for gr in sorted((g for g in self.gruppen if self.in_gruppe(g, x, y, z)), key=lambda g: g["vol"]):
            if self.instanz == 229 and rx.OBERE.get(gr["name"]) in auf:
                return rx.OBERE[gr["name"]], "Raumname"
            for e, unten in sorted(self.zuordnung.get(gr["uid_retail"], []), key=lambda t: -t[1]):
                if z >= unten and e in auf:
                    return e, "Gebäudegruppe"
        if self.auffang in auf:
            return self.auffang, "Auffangzeile"
        return None, "Ebene unklar"

    def karte(self, e, x, y):
        return rx.zu_karte(self.rechtecke[e], x, y)


def lade_ebenen(projekt: Path, dungeons, rechtecke):
    quelle = projekt / "quelle" / "db2"
    cache, cache_retail = projekt / "quelle" / "wmo", projekt / "quelle" / "wmo_retail"
    karten = {int(r["ID"]): int(r["WdtFileDataID"]) for r in rx.db2(quelle, "Map")}
    karten_retail = {int(r["ID"]): int(r["WdtFileDataID"]) for r in rx.lies(quelle / "Map_retail_enUS.csv")}
    namen_en = {(int(r["WMOID"]), int(r["WMOGroupID"])): r["AreaName_lang"].strip() for r in rx.db2(quelle, "WMOAreaTable")}
    zuordnung, auffang = defaultdict(list), {}
    for r in rx.lies(quelle / "UiMapAssignment_retail.csv"):
        if int(r["WMOGroupID"]):
            zuordnung[(int(r["MapID"]), int(r["WMOGroupID"]))].append((int(r["UiMapID"]), float(r["Region_2"])))
        else:
            auffang.setdefault(int(r["MapID"]), int(r["UiMapID"]))
    retail_karten = {m for m, _ in zuordnung}
    formel = rx.DREHUNGEN[DREHUNG]
    je_instanz = defaultdict(list)
    for d in dungeons:
        je_instanz[d["instanz"]].extend(d["ebenen"])
    aus, wege = {}, {}
    for instanz, ebenen in je_instanz.items():
        if instanz >= 1000:
            continue  # neue Forever-Dungeons: nicht in der Quelle
        modelle, fremd, wege[instanz] = [], None, Counter()
        for platz in rx.platzierungen(cache, karten[instanz]):
            wmo_id, gr = rx.gruppen(cache, platz["fdid"])
            drehung = formel(platz["rot"])
            for g in gr:
                uid = g["uid"]
                if (instanz, uid) not in zuordnung and instanz in karten_retail and instanz in retail_karten:
                    if fremd is None:
                        fremd = []
                        for p2 in rx.platzierungen(cache_retail, karten_retail[instanz], rx.RETAIL):
                            _, gr2 = rx.gruppen(cache_retail, p2["fdid"], rx.RETAIL)
                            fremd.extend((g2["uid"], rx.weltbox(p2, g2, formel(p2["rot"]))) for g2 in gr2)
                    box = rx.weltbox(platz, g, drehung)
                    nummer, beste = max(fremd, key=lambda f: rx.deckung(box, f[1]), default=(0, None))
                    if beste and rx.deckung(box, beste) >= 0.5:
                        uid = nummer
                        wege[instanz]["Kopie über die Lage"] += 1
                s = platz["skala"]
                vol = s ** 3 * math.prod(g["max"][i] - g["min"][i] for i in range(3))
                modelle.append(dict(platz=platz, dreh=drehung, min=g["min"], max=g["max"], vol=vol,
                                    uid_retail=(instanz, uid), name=namen_en.get((wmo_id, g["uid"]), "")))
        aus[instanz] = Ebenen(instanz, ebenen, rechtecke, modelle, zuordnung, auffang.get(instanz))
    return aus, wege


# ---------------------------------------------------------------- Beute und Spawns

class Welt:
    def __init__(self, con):
        q = con.execute
        self.q = q
        self.name_c = dict(q("SELECT Entry, Name FROM creature_template"))
        self.rang = dict(q("SELECT Entry, Rank FROM creature_template"))
        self.name_g = dict(q("SELECT entry, name FROM gameobject_template"))
        self.name_i = dict(q("SELECT entry, name FROM item_template"))
        self.startet = dict(q("SELECT entry, startquest FROM item_template WHERE startquest != 0"))
        self.kredit = defaultdict(set)
        for e, k1, k2 in q("SELECT Entry, KillCredit1, KillCredit2 FROM creature_template"):
            for k in (k1, k2):
                if k:
                    self.kredit[k].add(e)
        # Spawns: Eintrag -> [(Karte, x, y, z, guid)], auch über Zufallseinträge und Spawn-Gruppen
        self.sp_c, self.sp_g = defaultdict(dict), defaultdict(dict)
        for tab, ziel, typ in (("creature", self.sp_c, 0), ("gameobject", self.sp_g, 1)):
            for g, e, m, x, y, z in q(f"SELECT guid, id, map, position_x, position_y, position_z FROM {tab}"):
                if e:
                    ziel[e][g] = (m, x, y, z)
            for e, g, m, x, y, z in q(f"SELECT s.entry, c.guid, c.map, c.position_x, c.position_y, c.position_z "
                                      f"FROM {tab}_spawn_entry s JOIN {tab} c ON c.guid = s.guid"):
                ziel[e][g] = (m, x, y, z)
            for e, g, m, x, y, z in q(f"SELECT ge.Entry, c.guid, c.map, c.position_x, c.position_y, c.position_z "
                                      f"FROM spawn_group_entry ge JOIN spawn_group sg ON sg.Id = ge.Id AND sg.Type = ? "
                                      f"JOIN spawn_group_spawn gs ON gs.Id = ge.Id JOIN {tab} c ON c.guid = gs.Guid "
                                      f"WHERE c.id = 0", (typ,)):
                ziel[e][g] = (m, x, y, z)
        # Beute
        roh = {}
        for tab in ("creature_loot_template", "gameobject_loot_template", "item_loot_template", "reference_loot_template"):
            d = defaultdict(list)
            for e, it, ch, grp, mc in q(f"SELECT entry, item, ChanceOrQuestChance, groupid, mincountOrRef FROM {tab}"):
                d[e].append((it, ch or 0, grp or 0, mc or 0))
            roh[tab] = d
        self.roh, self.memo = roh, {}
        self.lootid_c = defaultdict(set)
        for e, lid in q("SELECT Entry, LootId FROM creature_template WHERE LootId != 0"):
            self.lootid_c[lid].add(e)
        self.lootid_g = defaultdict(set)
        for e, d1 in q("SELECT entry, data1 FROM gameobject_template WHERE type IN (3, 25) AND data1 != 0"):
            self.lootid_g[d1].add(e)
        self.beute_von = {}  # Gegenstand -> {("c"|"g", Eintrag): (Chance, Questbeute)}
        for tab, art, lootids in (("creature_loot_template", "c", self.lootid_c), ("gameobject_loot_template", "g", self.lootid_g)):
            for lid in roh[tab]:
                for it, (ch, qb) in self.aufloesen(tab, lid).items():
                    for e in lootids.get(lid, ()):
                        d = self.beute_von.setdefault(it, {})
                        alt = d.get((art, e))
                        if not alt or ch > alt[0]:
                            d[(art, e)] = (ch, qb or (alt[1] if alt else False))
        self.behaelter_von = defaultdict(dict)  # Gegenstand -> {Behälter: (Chance, Questbeute)}
        for lid in roh["item_loot_template"]:
            for it, wert in self.aufloesen("item_loot_template", lid).items():
                self.behaelter_von[it][lid] = wert

    @staticmethod
    def chancen(zeilen):
        """(Gegenstand oder Referenz, Chance in %, Questbeute, mincountOrRef) einer Beute-ID."""
        aus, gruppen = [], defaultdict(list)
        for z in zeilen:
            gruppen[z[2]].append(z)
        for grp, zs in gruppen.items():
            if grp == 0:
                aus.extend((it, abs(ch), ch < 0, mc) for it, ch, _, mc in zs)
                continue
            fest = sum(abs(ch) for _, ch, _, _ in zs if ch)
            gleich = [z for z in zs if not z[1]]
            rest = max(0.0, 100.0 - fest) / len(gleich) if gleich else 0.0
            aus.extend((it, abs(ch) if ch else rest, ch < 0, mc) for it, ch, _, mc in zs)
        return aus

    def aufloesen(self, tab, lid, tiefe=0):
        """{Gegenstand: (Chance in %, Questbeute)} einer Beute-ID mit Referenzen (höchste Chance je Weg)."""
        schluessel = (tab, lid)
        if schluessel in self.memo:
            return self.memo[schluessel]
        self.memo[schluessel] = {}
        erg = {}
        for it, ch, qb, mc in self.chancen(self.roh[tab].get(lid, [])):
            if mc < 0:
                if tiefe < 6:
                    for it2, (ch2, qb2) in self.aufloesen("reference_loot_template", -mc, tiefe + 1).items():
                        c = ch / 100 * ch2
                        if it2 not in erg or c > erg[it2][0]:
                            erg[it2] = (c, qb or qb2)
            elif it not in erg or ch > erg[it][0]:
                erg[it] = (ch, qb)
        self.memo[schluessel] = erg
        return erg

    def quellen_gegenstand(self, item):
        """[(art, Eintrag, Chance, Questbeute)] für einen Gegenstand, Behälter eine Stufe."""
        d = dict(self.beute_von.get(item, {}))
        for beh, (ch_b, qb_b) in self.behaelter_von.get(item, {}).items():
            for quelle, (ch, qb) in self.beute_von.get(beh, {}).items():
                c = ch / 100 * ch_b
                if quelle not in d or c > d[quelle][0]:
                    d[quelle] = (c, qb or qb_b)
        return [(a, e, ch, qb) for (a, e), (ch, qb) in d.items()]

    def spawns(self, art, e):
        return (self.sp_c if art == "c" else self.sp_g).get(e, {})

    def name(self, art, e):
        return (self.name_c if art == "c" else self.name_g).get(e, f"#{e}")


# ---------------------------------------------------------------- Zusammenlegen und Ausgabe

def zusammenlegen(punkte):
    """Punkte (u, v) näher als MERGE_PX Kartenpixel werden einer (Mittelwert), so oft, bis keine zwei mehr so nah sind."""
    haufen = [[u, v, 1] for u, v in sorted(punkte)]
    while True:
        neu = []
        for u, v, n in haufen:
            for h in neu:
                if math.hypot((h[0] / h[2] - u / n) * rx.MAP_W, (h[1] / h[2] - v / n) * rx.MAP_H) < MERGE_PX:
                    h[0] += u
                    h[1] += v
                    h[2] += n
                    break
            else:
                neu.append([u, v, n])
        if len(neu) == len(haufen):
            break
        haufen = neu
    return sorted((round(h[0] / h[2], 3), round(h[1] / h[2], 3)) for h in haufen)


def lua_str(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def zahl(v: float) -> str:
    t = f"{v:.3f}".rstrip("0").rstrip(".")
    return t if t not in ("", "-0") else "0"


def schreibe_lua(ziel: Path, daten, titel, heute, aliase):
    """aliase: {Schlüssel: [(neue Nummer, alte Nummer), ...]}, am Ende als Verweis auf die Ziele der alten."""
    z = [
        "-- Quest goals of the dungeons: what to kill, loot or use, and where.",
        "-- Generated by tools/quest_export.py from the CMaNGOS world database classic-db",
        f"-- (https://github.com/cmangos/classic-db, commit {COMMIT[:7]}, {DUMP}), released under the GPL v3;",
        "-- this file is under the GPL v3 as well, see Data/classic-db/LICENSE.md. Changed by Checkov23 on " + heute + ":",
        "-- only the quest goals of these instances, reduced to kind, count, order and item; spawn positions turned into",
        f"-- points on the addon's map floors (rounded, merged when closer than {MERGE_PX} map pixels); bosses on the default",
        "-- route as stop names.",
        "-- WoW Forever's own quests, which classic-db does not know (the nine new dungeons and, in classic dungeons, some",
        f"-- new quests whose goal a boss drops), come from tools/{HANDTABELLE}: compiled from public quest databases, facts",
        "-- only, no places; their goals name stops or stand only in the list at the \"!\".",
    ]
    if aliase:
        z += [
            "-- Some classic quests that WoW Forever also lists under a new number, or as a quest of its own for the other",
            f"-- faction, get the goals of the old number under the new one too (pairs from tools/{HANDTABELLE}, at the end).",
        ]
    z += [
        "-- Do not edit by hand.",
        "local _, DR = ...",
        "",
        "-- [dungeonKey] = { [questID] = { goal, ... } }, goals in the order of the quest's objectives:",
        "--   { kind, count, n = order, of = goals of the kind, id = item, stops = { stop name, ... },",
        "--     pts = { [floor] = { u, v, u, v, ... } } }",
        "-- kind as C_QuestLog.GetQuestObjectives names it (\"monster\", \"item\", \"object\", \"event\"),",
        "-- count: how many the quest asks for; n: its place among the quest's objectives of its kind, of: how many of its",
        "-- kind the quest has (also those not found in a dungeon); id: the item of",
        "-- an item goal (its name finds the objective in the game's list); stops: English names of route stops that",
        "-- drop or are the goal (the mark at the stop, also where many bosses drop it);",
        "-- pts: where the goal (or what drops it) is found, u and v from 0 to 1 on the floor map. Places that",
        "-- several goals share (the same drop for several quests) stand once in P.",
    ]
    # Punktlisten, die mehrere Ziele teilen, einmal (P[n]); die Laufzeit liest pts nur
    zaehl = Counter()
    for key in daten:
        for qid in daten[key]:
            for ziel_ in daten[key][qid]:
                if ziel_["pts"]:
                    zaehl[json.dumps(ziel_["pts"], sort_keys=True)] += 1
    geteilt = {}
    def pts_lua(pts):
        ebenen = []
        for e in sorted(pts):
            werte_ = ", ".join(f"{zahl(u)}, {zahl(v)}" for u, v in pts[e])
            ebenen.append(f"[{e}] = {{ {werte_} }}")
        return "{ " + ", ".join(ebenen) + " }"
    z.append("local P = {")
    for key in sorted(daten):
        for qid in sorted(daten[key]):
            for ziel_ in daten[key][qid]:
                k = json.dumps(ziel_["pts"], sort_keys=True)
                if ziel_["pts"] and zaehl[k] > 1 and k not in geteilt:
                    geteilt[k] = len(geteilt) + 1
                    z.append(f"	[{geteilt[k]}] = {pts_lua(ziel_['pts'])},")
    z.append("}")
    z.append("")
    z.append("DR.QuestData = {")
    for key in sorted(daten):
        z.append(f"\t{key} = {{")
        for qid in sorted(daten[key]):
            z.append(f"\t\t[{qid}] = {{ -- {titel[qid]}")
            for ziel_ in daten[key][qid]:
                teile = [lua_str(ziel_["art"]), str(ziel_["anzahl"]), f"n = {ziel_['nr']}", f"of = {ziel_['von']}"]
                if ziel_["id"]:
                    teile.append(f"id = {ziel_['id']}")
                if ziel_["stops"]:
                    teile.append("stops = { " + ", ".join(lua_str(s) for s in ziel_["stops"]) + " }")
                if ziel_["pts"]:
                    k = json.dumps(ziel_["pts"], sort_keys=True)
                    teile.append(f"pts = P[{geteilt[k]}]" if k in geteilt else "pts = " + pts_lua(ziel_["pts"]))
                z.append("\t\t\t{ " + ", ".join(teile) + " },")
            z.append("\t\t},")
        z.append("\t},")
    z.append("}")
    if aliase:
        z.append("")
        z.append("-- Classic quests that WoW Forever also lists under a new number, or as a quest of its own for the other faction")
        z.append(f"-- (pairs from tools/{HANDTABELLE}): the new number gets the goals of the old one (the same table) in each")
        z.append("-- dungeon where the old one has goals; [new] = [old] -- title of the old quest")
        z.append("local Q = DR.QuestData")
        for key in sorted(aliase):
            for neu, alt in aliase[key]:
                z.append(f"Q.{key}[{neu}] = Q.{key}[{alt}] -- {titel[alt]}")
    ziel.write_text("\n".join(z) + "\n", encoding="utf-8", newline="\n")


# ---------------------------------------------------------------- Hauptteil

def main() -> None:
    projekt = Path(sys.argv[1])
    addon = Path(sys.argv[2]) if len(sys.argv) > 2 else projekt / "addon" / "ForeverDungeonRoutes"
    berichte = Path(sys.argv[3]) if len(sys.argv) > 3 else projekt / "arbeit" / "quests"
    ordner = projekt / "quelle" / "cmangos"
    hole_quelle(ordner)
    db = ordner / "classicdb_z2815.sqlite"
    importiere(ordner / Path(DUMP).name, db)
    con = sqlite3.connect(db)
    welt = Welt(con)
    q = con.execute

    dungeons, rechtecke, halte = lies_addon(addon)
    hand, hand_titel, aliase = lies_handtabelle(addon.parent / "tools" / HANDTABELLE, dungeons, halte,
                                                {r[0] for r in q("SELECT entry FROM quest_template")})
    klassisch = {d["instanz"] for d in dungeons if d["instanz"] < 1000}
    raid_karten = {d["instanz"] for d in dungeons if d["raid"]}
    besitzer = {e: d["key"] for d in dungeons for e in d["ebenen"]}
    ebenen_je, wege = lade_ebenen(projekt, [d for d in dungeons if MIT_RAIDS or not d["raid"]], rechtecke)
    halt_namen = {d["key"]: {norm(h["name"]): h["name"] for h in halte.get(d["key"], [])} for d in dungeons}
    dungeon_von = {d["key"]: d for d in dungeons}
    heute = time.strftime("%Y-%m-%d")

    # Zonen der Instanzen (Questlog-Einordnung): Gebiete ohne Eltern auf der Instanzkarte
    zone_zu_karte = {}
    for r in rx.lies(projekt / "quelle" / "db2" / "AreaTable_forever70338_enUS.csv"):
        if int(r["ContinentID"]) in klassisch and int(r["ParentAreaID"]) == 0:
            zone_zu_karte[int(r["ID"])] = int(r["ContinentID"])
    for zone, karte in ZONEN_VOR.items():
        if karte in klassisch:
            zone_zu_karte.setdefault(zone, karte)
    ausloeser = {int(r["ID"]): (int(r["ContinentID"]), float(r["Pos_0"]), float(r["Pos_1"]), float(r["Pos_2"]))
                 for r in rx.lies(projekt / "quelle" / "db2" / "AreaTrigger_forever70338.csv")}
    ausloeser_je_quest = defaultdict(list)
    for at, quest in q("SELECT id, quest FROM areatrigger_involvedrelation"):
        ausloeser_je_quest[quest].append(at)

    spalten = [c[1] for c in q("PRAGMA table_info(quest_template)")]
    daten = defaultdict(lambda: defaultdict(list))
    titel = {}
    bericht, stat = [], Counter()
    weg_stat = Counter()
    raus = defaultdict(list)           # (Instanz) -> Ziele, die der Filter draußen lässt
    verloren = Counter()               # (Instanz, Grund) -> Spawns ohne Ebene
    ohne_halt = defaultdict(Counter)   # Schlüssel -> {Name: Spawns} für Elite/Boss-Quellen ohne Halt
    gering = 0
    halte_ohne_spawn, viele_halte, ohne_ort, ueber_zone = [], [], [], []
    questbeute = set()  # Gegenstände, die irgendwo nur mit der Quest fallen
    for zeile in q("SELECT * FROM quest_template ORDER BY entry"):
        r = dict(zip(spalten, zeile))
        qid = r["entry"]
        ziele = []
        # nr: die Stelle des Ziels unter den Zielen seiner Art in der Reihenfolge der Slots (so listet das Spiel sie);
        # mitgezählt wird jedes Ziel der Quest, auch eines, das hier nicht mitkommt (Startgegenstand, außerhalb)
        nr = Counter()
        for i in range(1, 5):
            v, n = r.get(f"ReqCreatureOrGOId{i}") or 0, r.get(f"ReqCreatureOrGOCount{i}") or 0
            if v > 0:
                nr["monster"] += 1
                ziele.append(("monster", n or 1, nr["monster"], None, [("c", v)] + [("c", e) for e in sorted(welt.kredit.get(v, ()))], f"Gegner {welt.name_c.get(v, v)}"))
            elif v < 0:
                nr["object"] += 1
                ziele.append(("object", n or 1, nr["object"], None, [("g", -v)], f"Objekt {welt.name_g.get(-v, -v)}"))
        for i in range(1, 5):
            it, n = r.get(f"ReqItemId{i}") or 0, r.get(f"ReqItemCount{i}") or 0
            if it:
                nr["item"] += 1
            if it and welt.startet.get(it) == qid:
                stat["Startgegenstand übersprungen"] += 1
            elif it:
                quellen = []
                for art, e, ch, qb in welt.quellen_gegenstand(it):
                    if ch >= MIN_CHANCE or qb:
                        quellen.append((art, e))
                        if qb:
                            questbeute.add(it)
                    else:
                        gering += 1
                ziele.append(("item", n or 1, nr["item"], it, sorted(quellen), f"Gegenstand {welt.name_i.get(it, it)}"))
        for at in ausloeser_je_quest.get(qid, ()):
            nr["event"] += 1
            ziele.append(("event", 1, nr["event"], None, [("t", at)], f"Ort {at}"))
        zone_karte = zone_zu_karte.get(r.get("ZoneOrSort") or 0)
        geschrieben, offen = 0, []
        for art, anzahl, stelle, ding, quellen, text in ziele:
            punkte_alle = []  # (Quelle, Karte, x, y, z)
            ohne_spawn = []   # (Schlüssel, Halt): Gegner ohne Spawn in der Quelle, die als Halt einer Standardroute stehen
            for quelle in quellen:
                if quelle[0] == "t":
                    if quelle[1] in ausloeser:
                        m, x, y, z_ = ausloeser[quelle[1]]
                        punkte_alle.append((quelle, m, x, y, z_))
                    continue
                spawns = welt.spawns(*quelle)
                if quelle[0] == "c" and not spawns:
                    nm = norm(welt.name_c.get(quelle[1], ""))
                    ohne_spawn.extend((key, namen[nm]) for key, namen in halt_namen.items() if nm and nm in namen)
                for m, x, y, z_ in spawns.values():
                    punkte_alle.append((quelle, m, x, y, z_))
            # Anteil in Dungeons; Schlachtzüge zählen ohne MIT_RAIDS als draußen (sonst holen Ruf- und Setquests von
            # dort Allerweltsbeute in die Dungeons)
            gezaehlt = [p for p in punkte_alle if p[1] in klassisch and (MIT_RAIDS or p[1] not in raid_karten)]
            anteil = len(gezaehlt) / len(punkte_alle) if punkte_alle else None
            ergebnis = defaultdict(lambda: dict(stops=set(), pts=defaultdict(set)))
            je_karte = defaultdict(list)
            for p in punkte_alle:
                if p[1] in klassisch:
                    je_karte[p[1]].append(p)
            for m, ps in je_karte.items():
                if zone_karte != m and anteil < ANTEIL:
                    raus[m].append(f"{qid} {r['Title']}: {text} ({len(ps)} Spawns hier, {100 * anteil:.0f} % in Dungeons)")
                    continue
                if m not in ebenen_je or (m in raid_karten and not MIT_RAIDS):
                    continue
                if anteil < ANTEIL_ZONE and art == "item" and ding not in questbeute:
                    # das Questlog ordnet die Quest hier ein, der Gegenstand ist aber Allerweltsbeute, die meist draußen
                    # fällt (Manatrank, Sternrubin, robustes Leder): kein Ziel des Dungeons
                    raus[m].append(f"{qid} {r['Title']}: {text} ({len(ps)} Spawns hier, {100 * anteil:.1f} % in "
                                   "Dungeons, Questlog hier, keine Questbeute)")
                    continue
                if anteil < ANTEIL:
                    ueber_zone.append((anteil, f"{qid} {r['Title']}: {text} ({len(ps)} Spawns hier, {100 * anteil:.1f} % in Dungeons)"))
                for quelle, _, x, y, z_ in ps:
                    e, weg = ebenen_je[m].ebene(x, y, z_)
                    weg_stat[weg] += 1
                    if e is None:
                        verloren[(m, weg)] += 1
                        continue
                    key = besitzer[e]
                    if quelle[0] == "c":
                        nm = welt.name_c.get(quelle[1], "")
                        if norm(nm) in halt_namen[key]:
                            ergebnis[key]["stops"].add(halt_namen[key][norm(nm)])
                            continue
                        if (welt.rang.get(quelle[1]) or 0) >= 1 and len(welt.spawns(*quelle)) <= 2:
                            ohne_halt[key][nm] += 1
                    u, v = ebenen_je[m].karte(e, x, y)
                    ergebnis[key]["pts"][e].add((u, v))
            # Bosse ohne Spawn in der Quelle: der Halt gleichen Namens, nach denselben Regeln wie ein Spawn. Ganz ohne
            # Spawn (anteil None) nur, wenn das Questlog die Quest keinem anderen Dungeon zuordnet (seit dem 04.12.2026:
            # sonst kam die Valthalak-Kette 8966 bis 8968 an Kormok in Scholomance, ihr Boss wird woanders gerufen)
            for key, halt in ohne_spawn:
                d = dungeon_von[key]
                m = d["instanz"]
                if m not in ebenen_je or (d["raid"] and not MIT_RAIDS):
                    continue
                if zone_karte == m or (anteil is None and zone_karte is None) or (anteil is not None and anteil >= ANTEIL):
                    ergebnis[key]["stops"].add(halt)
                    halte_ohne_spawn.append(f"{key}: {qid} {r['Title']}: {text}: Halt {halt}")
                else:
                    grund = (f"{100 * anteil:.0f} % in Dungeons" if anteil is not None
                             else "kein Spawn, das Questlog nennt einen anderen Dungeon")
                    raus[m].append(f"{qid} {r['Title']}: {text} (Halt {halt} ohne Spawn, {grund})")
            vorher = geschrieben
            for key, inhalt in ergebnis.items():
                stops = sorted(inhalt["stops"])
                if art == "item" and len(stops) > MAX_HALTE and any(inhalt["pts"].values()):
                    # viele Bosse und dazu weitere Gegner lassen es fallen: alle ihre Halte bekommen die Marke (seit
                    # dem 04.12.2026, vorher Punkte), der Bericht nennt das Ziel
                    viele_halte.append(f"{key}: {qid} {r['Title']}: {text}: {len(stops)} Halte")
                pts = {e: zusammenlegen(p) for e, p in inhalt["pts"].items() if p}
                if not pts and not stops:
                    continue
                daten[key][qid].append(dict(art=art, anzahl=anzahl, nr=stelle, von=nr[art], id=ding, stops=stops,
                                            pts=pts, text=text, ordnung=len(daten[key][qid])))
                titel[qid] = r["Title"]
                stat["Ziele"] += 1
                stat["Punkte"] += sum(len(p) for p in pts.values())
                geschrieben += 1
            if geschrieben == vorher:
                offen.append(text)
        if geschrieben and offen:
            ohne_ort.append(f"{qid} {r['Title']}: " + "; ".join(offen))

    # die Forever-eigenen Quests der Handtabelle dazu (die Quelle kennt sie nicht, lies_handtabelle prüft das)
    for key, qs in hand.items():
        for qid, ziele in qs.items():
            daten[key][qid] = ziele
            titel[qid] = hand_titel[qid]
            stat["Ziele Handtabelle"] += len(ziele)
            stat["Halte Handtabelle"] += sum(len(z["stops"]) for z in ziele)
    # die Aliase der Handtabelle: die neue Nummer in jedem Dungeon, in dem die alte Ziele hat (ohne einen bricht ab)
    alias_je_key, ohne_ziele = defaultdict(list), []
    for neu, alt in sorted(aliase.items()):
        keys = [key for key in sorted(daten) if alt in daten[key]]
        if not keys:
            ohne_ziele.append(f"{neu} = {alt}")
        for key in keys:
            alias_je_key[key].append((neu, alt))
    if ohne_ziele:
        sys.exit(f"Handtabelle tools/{HANDTABELLE}: Aliase, deren alte Nummer in keinem Dungeon Ziele hat: "
                 + ", ".join(ohne_ziele))
    schreibe_lua(addon / "Data" / "Quests.lua", daten, titel, heute, alias_je_key)
    lizenz = addon / "Data" / "classic-db"
    lizenz.mkdir(exist_ok=True)
    for name in ("LICENSE.md", "AUTHORS", "COPYRIGHT.md"):
        (lizenz / name).write_bytes((ordner / name).read_bytes())
    (lizenz / "README.txt").write_text(
        "Data/Quests.lua is made from classic-db, the world database of the CMaNGOS project for WoW 1.12:\n"
        f"https://github.com/cmangos/classic-db (commit {COMMIT}, file {DUMP}).\n"
        "classic-db is released under the GPL v3; as it names no later version, Data/Quests.lua is under version 3\n"
        "of the GPL as well. LICENSE.md here is that license, unchanged; as the README of classic-db asks, it is part of\n"
        "this package. AUTHORS, unchanged, tells where the authors of classic-db are named and still calls the license\n"
        "file LICENSE.mdown. classic-db says it contains Blizzard's material that is not under the GPL (COPYRIGHT.md,\n"
        "unchanged); of it this addon uses IDs, counts, places and, as comments, the English quest titles.\n\n"
        f"Changes (Checkov23, {heute}): only the quest goals of the classic dungeons were taken, as kind, count,\n"
        "order and item; the positions where the goals spawn were turned into points on this addon's map floors,\n"
        f"rounded to 0.001 and merged when closer than {MERGE_PX} map pixels; goals dropped by a boss on the addon's\n"
        "default route point to that stop instead. The tool that does this is tools/quest_export.py in\n"
        "https://github.com/Checkov23/ForeverDungeonRoutes.\n\n"
        "Data/Quests.lua also holds the goals of WoW Forever's own quests, which classic-db does not know (the quests\n"
        "of the nine new dungeons and, in classic dungeons, some new quests whose goal a boss drops). They do not come\n"
        f"from classic-db: tools/{HANDTABELLE} in the same repository lists them, compiled from public quest\n"
        "databases (only facts such as IDs, counts, order and which boss is the goal or drops it, no places).\n"
        + ("\nWoW Forever also lists some classic quests under a new number, or as a quest of its own for the other\n"
           f"faction. For these (pairs of numbers in tools/{HANDTABELLE}, aliases) Data/Quests.lua gives the new\n"
           "number the goals that classic-db has for the old one, in the same dungeons.\n" if alias_je_key else ""),
        encoding="utf-8", newline="\n")

    # Bericht
    bericht.append(f"Quelle: classic-db {COMMIT[:7]} {DUMP}; {q('SELECT * FROM db_version').fetchone()[0]}")
    bericht.append(f"Aus der Quelle: Ziele {stat['Ziele']}, Punkte {stat['Punkte']}; mit der Handtabelle: Quests "
                   f"{len(titel)}, Schlüssel {len(daten)}")
    bericht.append(f"Handtabelle tools/{HANDTABELLE}: {len(hand_titel)} Quests, {stat['Ziele Handtabelle']} Ziele, "
                   f"{stat['Halte Handtabelle']} Halte, {len(hand)} Schlüssel ({', '.join(sorted(hand))})")
    bericht.append(f"Aliase der Handtabelle (neue Nummer mit den Zielen der alten): {len(aliase)}, als "
                   f"{sum(len(v) for v in alias_je_key.values())} Verweise in {len(alias_je_key)} Schlüsseln "
                   f"({', '.join(sorted(alias_je_key))})")
    bericht.append(f"Beutequellen unter {MIN_CHANCE} % (keine Questbeute) weggelassen: {gering}; "
                   f"Startgegenstände übersprungen: {stat['Startgegenstand übersprungen']}; Schlachtzüge: {'ja' if MIT_RAIDS else 'nein'}")
    bericht.append("Ebenenwahl je Spawn: " + ", ".join(f"{w} {n}" for w, n in weg_stat.most_common()))
    for instanz, w in sorted(wege.items()):
        if w:
            bericht.append(f"  Instanz {instanz}: " + ", ".join(f"{a} {n}" for a, n in w.items()))
    for (m, grund), n in sorted(verloren.items()):
        bericht.append(f"  Instanz {m}: {n} Spawns weggelassen ({grund})")
    bericht.append("")
    for d in dungeons:
        key = d["key"]
        if key not in daten:
            continue
        qs = daten[key]
        n_pts = sum(len(p) for g in (z for zs in qs.values() for z in zs) for p in g["pts"].values())
        bericht.append(f"{key} (Instanz {d['instanz']}): {len(qs)} Quests, {sum(len(z) for z in qs.values())} Ziele, {n_pts} Punkte")
        for qid in sorted(qs):
            bericht.append(f"  {qid} {titel[qid]}")
            for z in qs[qid]:
                pts = ", ".join(f"{e}: {len(p)}" for e, p in sorted(z["pts"].items()))
                bericht.append(f"      {z['art']} x{z['anzahl']} {z['text']}" + (f"; Halt {', '.join(z['stops'])}" if z["stops"] else "")
                               + (f"; Punkte {pts}" if pts else ""))
        for neu, alt in alias_je_key.get(key, ()):
            bericht.append(f"  {neu} Alias: die Ziele von {alt} {titel[alt]}")
        if ohne_halt.get(key):
            bericht.append("  Elite-Quellen mit 1-2 Spawns ohne Halt: " + ", ".join(f"{n} ({c})" for n, c in ohne_halt[key].most_common()))
        bericht.append("")
    bericht.append(f"Bosse ohne Spawn in der Quelle, als Halt übernommen ({len(halte_ohne_spawn)}):")
    bericht.extend("    " + t_ for t_ in halte_ohne_spawn)
    bericht.append(f"Mehr als {MAX_HALTE} Bosse und weitere Gegner, alle Halte mit Marke ({len(viele_halte)}):")
    bericht.extend("    " + t_ for t_ in viele_halte)
    bericht.append(f"Nur über die Questlog-Zone übernommen, unter {100 * ANTEIL:.0f} % in Dungeons ({len(ueber_zone)}):")
    bericht.extend("    " + t_ for _, t_ in sorted(ueber_zone))
    bericht.append(f"Quests mit Zielen ohne Ort in einem Dungeon (die übrigen Ziele stehen in den Daten; {len(ohne_ort)}):")
    bericht.extend("    " + t_ for t_ in ohne_ort)
    bericht.append("")
    for m in sorted(raus):
        bericht.append(f"Instanz {m}, nicht übernommen (Questlog woanders, unter {100 * ANTEIL:.0f} % in Dungeons):")
        bericht.extend("    " + t for t in sorted(set(raus[m])))
    berichte.mkdir(parents=True, exist_ok=True)
    (berichte / "bericht.txt").write_text("\n".join(bericht) + "\n", encoding="utf-8")
    (berichte / "quests.json").write_text(json.dumps(
        {k: {str(qid): [dict(art=z["art"], anzahl=z["anzahl"], n=z["nr"], of=z["von"], id=z["id"], stops=z["stops"],
                             pts={str(e): p for e, p in z["pts"].items()}) for z in zs]
             for qid, zs in v.items()} for k, v in daten.items()}, ensure_ascii=False, indent=0), encoding="utf-8")
    print("\n".join(bericht[:12]))
    print(f"... Bericht: {berichte / 'bericht.txt'}")


if __name__ == "__main__":
    main()
