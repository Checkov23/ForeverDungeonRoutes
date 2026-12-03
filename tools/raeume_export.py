"""Schreibt die benannten Räume der Dungeons als Lua-Datei ins Addon (Data/Rooms.lua).

Das Spiel meldet in Dungeons beim Betreten benannter Räume eine Unterzone (GetSubZoneText). Die
Namen stehen in WMOAreaTable, je Gebäudemodell (WMOID) und Gebäudegruppe (WMOGroupID). Wo diese
Gruppen liegen, steht in den Dateien des Forever-Clients (Build 1.60.1.70245, über wago.tools):
  - Map.db2: WDT der Instanz
  - WDT: MODF (Karte nur aus Gebäuden) oder MAID -> obj0-ADTs mit MODF: wo welches Modell steht
  - Wurzel-WMO: MOHD.wmoID (= WMOAreaTable.WMOID), GFID (Gruppendateien)
  - Gruppendatei: MOGP-Kopf mit uniqueID (= WMOAreaTable.WMOGroupID) und Bounding Box
Zu welcher Kartenebene eine Gruppe gehört, steht in Retail-UiMapAssignment (WMOGroupID ->
uiMapID, mit Höhengrenze; Retail-Build 12.1.0.69933). Manche Forever-Dungeons nutzen neu
nummerierte Kopien der Gebäude (etwa Schwarzfelstiefen 86730.. statt 13127..): deren Gruppen
werden über die Lage (gleiche Box) der Retail-Gruppe zugeordnet. Gruppen, die Retail auf keiner
Ebene zeigt (etwa die Obere Schwarzfelsspitze in der Unteren), gehen nach ihrer Lage auf die
Ebene, deren Kartenrechteck sie enthält, aber nur wenn das genau eine ist; sonst bleiben sie weg.

Schlachtzüge im Freien (AUSSEN) nennen statt Gebäudeteilen die Unterzonen ihres Geländes: die
kommen aus den MCNK-Gebieten der ADTs (karte_geometrie.gelaende, Kästen wie in neue_dungeons.py).
Ausgegeben wird je Raum eine Liste gedrehter Rechtecke auf den Ebenen (Mitte 0..1, Breite und
Höhe in Kartenpixeln der 1002x668-Karte, Drehung im Bogenmaß, y nach unten).

Aufruf: python -I raeume_export.py <projektordner>
Ergebnis: addon/ForeverDungeonRoutes/Data/Rooms.lua, Bericht arbeit/raeume/bericht.txt

Im Repo des Addons liegt diese Datei unter tools/ nur als Hilfsmodul für quest_export.py (Gebäudegruppen, Drehung,
Retail-Zuordnung). Ihr eigener Lauf braucht weitere Werkzeuge (karte_geometrie.py, neue_dungeons.py) und die
Routendaten des Projekts, die dort nicht liegen.
"""

import csv
import json
import math
import re
import struct
import subprocess
import sys
import time
from collections import defaultdict
from pathlib import Path

BUILD = "1.60.1.70245"
RETAIL = "12.1.0.69933"
MAP_W, MAP_H = 1002, 668
TILE_OFFSET = 32 * 533.3333333  # Platzierungs-Koordinaten -> Weltkoordinaten
# Obere Blackrockspitze (Instanz 229, seit 1.0.0 eigener Dungeon auf den Ebenen 1002295-1002297, siehe
# ebenen_export.py): ihre Räume nach dem Namen auf ihre Ebenen, nicht auf die der Unteren (sonst schaltet
# etwa die Drachenturmhalle das Addon auf die Untere zurück). Die Halle von Blackhand seit 1.3.11 dazu: nach der Lage
# allein unklar (alle Ebenen teilen ein Rechteck), aber ihr Name steht auf der Kartengrafik der Stadion-Ebene, sie liegt
# auf deren Höhe, und die Standardroute läuft dort von Übergang B zum Stadion
OBERE = {"Dragonspire Hall": 1002295, "Hall of Binding": 1002296, "The Rookery": 1002296,
         "Blackrock Stadium": 1002297, "The Furnace": 1002297, "Spire Throne": 1002297, "Hall of Blackhand": 1002297}


# Schlachtzüge im Freien: Instanz -> Gebiet der Zone (AreaTable); ihre Untergebiete werden Räume
AUSSEN = {309: 1977, 509: 3429}


def lies(pfad: Path):
    with pfad.open(encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def hole(url: str, ziel: Path) -> Path:
    """Lädt einmal und speichert zwischen; wago.tools setzt manchmal kurz aus, dann noch einmal."""
    if ziel.exists() and ziel.stat().st_size > 0:
        return ziel
    ziel.parent.mkdir(parents=True, exist_ok=True)
    for versuch in range(4):
        if subprocess.run(["curl", "-s", "-f", "-o", str(ziel), url]).returncode == 0 and ziel.exists():
            return ziel
        ziel.unlink(missing_ok=True)
        time.sleep(2 + 3 * versuch)
    raise SystemExit(f"Download fehlgeschlagen: {url}")


def casc(cache: Path, fdid: int, endung: str, build: str = BUILD) -> bytes:
    pfad = hole(f"https://wago.tools/api/casc/{fdid}?version={build}&download", cache / f"{fdid}.{endung}")
    return pfad.read_bytes()


def db2(quelle: Path, tabelle: str, locale: str = "enUS") -> list:
    url = f"https://wago.tools/db2/{tabelle}/csv?build={BUILD}" + ("" if locale == "enUS" else f"&locale={locale}")
    return lies(hole(url, quelle / f"{tabelle}_forever_{locale}.csv"))


def bloecke(daten: bytes) -> dict:
    """Chunks einer WoW-Datei: Name -> Liste der Inhalte."""
    aus, pos = defaultdict(list), 0
    while pos + 8 <= len(daten):
        name = daten[pos:pos + 4][::-1].decode("latin1")
        groesse = struct.unpack_from("<I", daten, pos + 4)[0]
        aus[name].append(daten[pos + 8:pos + 8 + groesse])
        pos += 8 + groesse
    return aus


def modf_eintraege(roh: bytes):
    for i in range(len(roh) // 64):
        e = roh[i * 64:(i + 1) * 64]
        name_id, unique_id = struct.unpack_from("<II", e, 0)
        pos = struct.unpack_from("<3f", e, 8)
        rot = struct.unpack_from("<3f", e, 20)
        flags, _, _, skala = struct.unpack_from("<HHHH", e, 56)
        yield {"fdid": name_id, "uid": unique_id, "pos": pos, "rot": rot, "flags": flags,
               "skala": (skala or 1024) / 1024}


def platzierungen(cache: Path, wdt_fdid: int, build: str = BUILD) -> list:
    """Alle Gebäudemodelle einer Karte, je uniqueId einmal. Karten aus einem einzigen Modell
    (MODF direkt in der WDT) stellen es in den Ursprung der Welt: dort keine Kachel-Verschiebung."""
    wdt = bloecke(casc(cache, wdt_fdid, "wdt", build))
    gefunden = {}
    quellen = []
    if wdt.get("MODF"):
        quellen.append((wdt["MODF"][0], True))
    if wdt.get("MAIN") and wdt.get("MAID"):
        main, maid = wdt["MAIN"][0], wdt["MAID"][0]
        for i in range(4096):
            if struct.unpack_from("<I", main, i * 8)[0] & 1:
                obj0 = struct.unpack_from("<8I", maid, i * 32)[1]
                if obj0:
                    quellen.extend((roh, False) for roh in bloecke(casc(cache, obj0, "obj0", build)).get("MODF", []))
    for roh, global_ in quellen:
        for e in modf_eintraege(roh):
            if not e["flags"] & 0x8:
                raise SystemExit(f"MODF ohne FileDataID (uid {e['uid']}), Listfile nötig")
            e["global"] = global_ and all(abs(c) < 1e-3 for c in e["pos"])
            gefunden.setdefault(e["uid"], e)
    return list(gefunden.values())


def gruppen(cache: Path, wmo_fdid: int, build: str = BUILD):
    """wmoID des Modells und je Gruppe (uniqueID, Box min/max)."""
    wurzel = bloecke(casc(cache, wmo_fdid, "wmo", build))
    mohd = wurzel["MOHD"][0]
    n_gruppen = struct.unpack_from("<I", mohd, 4)[0]
    wmo_id = struct.unpack_from("<I", mohd, 32)[0]
    gfid = wurzel.get("GFID", [b""])[0]
    fdids = struct.unpack_from(f"<{len(gfid) // 4}I", gfid)[:n_gruppen]
    aus = []
    for fdid in fdids:
        if not fdid:
            continue
        mogp = bloecke(casc(cache, fdid, "grp", build))["MOGP"][0]
        box = struct.unpack_from("<6f", mogp, 12)
        uid = struct.unpack_from("<I", mogp, 56)[0]
        aus.append({"uid": uid, "min": box[:3], "max": box[3:]})
    return wmo_id, aus


def welt(platz, x, y, z, drehung):
    """Modell-Koordinaten -> Welt (Nord, West, Höhe)."""
    px, py, pz = platz["pos"]
    s = platz["skala"]
    c, sn = math.cos(drehung), math.sin(drehung)
    nord, west = (0.0, 0.0) if platz.get("global") else (TILE_OFFSET - pz, TILE_OFFSET - px)
    return (nord + s * (x * c - y * sn), west + s * (x * sn + y * c), py + s * z)


DREHUNGEN = {
    "A": lambda rot: math.radians(rot[1] + 180),
    "B": lambda rot: math.radians(-rot[1]),
}


def weltbox(platz, g, drehung):
    """Achsparallele Box einer Gruppe in der Welt: (min, max) je (Nord, West, Höhe)."""
    punkte = [welt(platz, x, y, z, drehung) for x in (g["min"][0], g["max"][0])
              for y in (g["min"][1], g["max"][1]) for z in (g["min"][2], g["max"][2])]
    return tuple(min(p[i] for p in punkte) for i in range(3)), tuple(max(p[i] for p in punkte) for i in range(3))


def deckung(a, b) -> float:
    """Anteil gemeinsamen Raums zweier Boxen (Schnitt durch Vereinigung)."""
    schnitt, va, vb = 1.0, 1.0, 1.0
    for i in range(3):
        schnitt *= max(0.0, min(a[1][i], b[1][i]) - max(a[0][i], b[0][i]))
        va *= a[1][i] - a[0][i]
        vb *= b[1][i] - b[0][i]
    gesamt = va + vb - schnitt
    return schnitt / gesamt if gesamt > 0 else 0.0


def ecken(platz, g, drehung):
    (x0, y0, _), (x1, y1, _) = g["min"], g["max"]
    return [welt(platz, x, y, 0, drehung)[:2] for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]


def in_viereck(p, viereck):
    """Punkt in einem konvexen Viereck (Ecken der Reihe nach)."""
    zeichen = 0
    for i in range(4):
        a, b = viereck[i], viereck[(i + 1) % 4]
        kreuz = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
        s = 1 if kreuz > 0 else -1 if kreuz < 0 else 0
        if s and zeichen and s != zeichen:
            return False
        zeichen = zeichen or s
    return True


def zu_karte(rechteck, nord, west):
    min_x, min_y, max_x, max_y = rechteck
    return (max_y - west) / (max_y - min_y), (max_x - nord) / (max_x - min_x)


def zu_welt(rechteck, u, v):
    min_x, min_y, max_x, max_y = rechteck
    return max_x - v * (max_x - min_x), max_y - u * (max_y - min_y)


def lua_str(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def zahl(v: float, stellen: int = 4) -> str:
    text = f"{v:.{stellen}f}".rstrip("0").rstrip(".")
    return text if text not in ("", "-0") else "0"


def main() -> None:
    projekt = Path(sys.argv[1])
    addon = projekt / "addon" / "ForeverDungeonRoutes"
    quelle = projekt / "quelle" / "db2"
    cache = projekt / "quelle" / "wmo"
    cache_retail = projekt / "quelle" / "wmo_retail"
    bericht_pfad = projekt / "arbeit" / "raeume" / "bericht.txt"
    bericht_pfad.parent.mkdir(parents=True, exist_ok=True)

    dungeons = []
    text = (addon / "Data" / "Dungeons.lua").read_text(encoding="utf-8")
    for m in re.finditer(r'key = "(\w+)", instanceID = (\d+), floors = \{ ([\d, ]+) \}', text):
        ebenen = [int(f) for f in m.group(3).split(",")]
        # Bildebenen der neuen Dungeons: werkzeug/neue_dungeons.py
        if all(e < 1000000 or e in OBERE.values() for e in ebenen):
            dungeons.append((m.group(1), int(m.group(2)), ebenen))
    rechtecke = {}
    for m in re.finditer(r"\[(\d+)\] = \{[^\n]*world = \{ ([-\d., ]+) \}", (addon / "Data" / "Floors.lua").read_text(encoding="utf-8")):
        rechtecke[int(m.group(1))] = tuple(float(v) for v in m.group(2).split(","))

    karten = {int(r["ID"]): int(r["WdtFileDataID"]) for r in db2(quelle, "Map")}
    karten_retail = {int(r["ID"]): int(r["WdtFileDataID"]) for r in lies(hole(
        f"https://wago.tools/db2/Map/csv?build={RETAIL}", quelle / "Map_retail_enUS.csv"))}
    namen_en = {(int(r["WMOID"]), int(r["WMOGroupID"])): r["AreaName_lang"].strip() for r in db2(quelle, "WMOAreaTable")}
    # die anderen Sprachen des Forever-Clients (esMX nutzt esES), mit der Endung der Lua-Felder
    sprachen = [("deDE", "DE"), ("frFR", "FR"), ("esES", "ES"), ("ptBR", "PT"), ("ruRU", "RU"),
                ("koKR", "KO"), ("zhCN", "CN"), ("zhTW", "TW")]
    namen_andere = {endung: {(int(r["WMOID"]), int(r["WMOGroupID"])): r["AreaName_lang"].strip()
                             for r in db2(quelle, "WMOAreaTable", loc)} for loc, endung in sprachen}
    # Retail: (Karte, Gruppe) -> [(Ebene, kleinste Höhe)]
    zuordnung = defaultdict(list)
    for r in lies(hole(f"https://wago.tools/db2/UiMapAssignment/csv?build={RETAIL}",
                       quelle / "UiMapAssignment_retail.csv")):
        if int(r["WMOGroupID"]):
            zuordnung[(int(r["MapID"]), int(r["WMOGroupID"]))].append((int(r["UiMapID"]), float(r["Region_2"])))
    retail_karten = {m for m, _ in zuordnung}

    routen = defaultdict(list)  # Schlüssel -> [(Ebene, u, v)]
    for datei in sorted((projekt / "daten" / "routen").glob("*.json")):
        d = json.loads(datei.read_text(encoding="utf-8"))
        for weg in d["wege"]:
            for stueck in weg["stuecke"]:
                for u, v in stueck["punkte"]:
                    routen[d["schluessel"]].append((int(stueck["ebene"]), u, v))

    bericht = []
    # Je Karte: Platzierungen und Gruppen einmal laden
    karten_daten = {}
    for _, instanz, _ in dungeons:
        if instanz in karten_daten:
            continue
        modelle = []
        for platz in platzierungen(cache, karten[instanz]):
            wmo_id, gr = gruppen(cache, platz["fdid"])
            modelle.append((platz, wmo_id, gr))
        karten_daten[instanz] = modelle

    # Drehung wählen: Anteil der Routenpunkte, die in irgendeiner Gruppe liegen
    treffer = {k: [0, 0] for k in DREHUNGEN}
    for key, instanz, ebenen in dungeons:
        for name, formel in DREHUNGEN.items():
            vierecke = [ecken(p, g, formel(p["rot"])) for p, _, gr in karten_daten[instanz] for g in gr]
            for ebene, u, v in routen.get(key, [])[::5]:
                if ebene not in rechtecke:
                    continue
                punkt = zu_welt(rechtecke[ebene], u, v)
                treffer[name][0] += any(in_viereck(punkt, q) for q in vierecke)
                treffer[name][1] += 1
    wahl = max(treffer, key=lambda k: treffer[k][0] / max(1, treffer[k][1]))
    for name, (t, n) in treffer.items():
        bericht.append(f"Drehung {name}: {t}/{n} Routenpunkte in Gebäudegruppen ({100 * t / max(1, n):.1f} %)")
    bericht.append(f"gewählt: {wahl}")
    formel = DREHUNGEN[wahl]

    # Je Instanz (Flügel teilen sich eine): jede benannte Gruppe auf ihre Ebenen, dann zum Flügel,
    # dem die Ebene gehört.
    besitzer = {e: key for key, _, ebenen in dungeons for e in ebenen}
    instanzen = defaultdict(list)
    for _, instanz, ebenen in dungeons:
        instanzen[instanz].extend(e for e in ebenen if e in rechtecke)
    def retail_boxen(instanz):
        """Die Gruppen der Retail-Fassung dieser Karte mit ihren Boxen in der Welt."""
        boxen = []
        for platz in platzierungen(cache_retail, karten_retail[instanz], RETAIL):
            _, gr = gruppen(cache_retail, platz["fdid"], RETAIL)
            boxen.extend((g["uid"], weltbox(platz, g, formel(platz["rot"]))) for g in gr)
        return boxen

    ausgabe = defaultdict(dict)
    offen = defaultdict(list)
    weggelassen = defaultdict(list)
    for instanz, alle_ebenen in instanzen.items():
        if instanz in AUSSEN:
            continue  # im Freien zählen die Unterzonen des Geländes (unten), Gebäude ringsum nicht
        kandidaten = []
        wege = defaultdict(int)
        fremd = None
        for platz, wmo_id, gr in karten_daten[instanz]:
            if any(abs(r) > 0.01 for r in (platz["rot"][0], platz["rot"][2])):
                bericht.append(f"Instanz {instanz}: Modell {platz['fdid']} gekippt {platz['rot']}, nur die Gierung zählt")
            drehung = formel(platz["rot"])
            for g in gr:
                en = namen_en.get((wmo_id, g["uid"]), "")
                if not en:
                    continue
                andere = {endung: n[(wmo_id, g["uid"])] for endung, n in namen_andere.items()
                          if n.get((wmo_id, g["uid"])) and n[(wmo_id, g["uid"])] != en}
                z_max = welt(platz, 0, 0, g["max"][2], drehung)[2]
                mitte = welt(platz, (g["min"][0] + g["max"][0]) / 2, (g["min"][1] + g["max"][1]) / 2, 0, drehung)
                retail = zuordnung.get((instanz, g["uid"]), [])
                weg = "Retail-Nummer"
                if instanz == 229 and en in OBERE and OBERE[en] in alle_ebenen:
                    kandidaten.append([en, andere, platz, g, drehung, [OBERE[en]], True])
                    wege["Obere Blackrockspitze (Name)"] += 1
                    continue
                if not retail and instanz in retail_karten:
                    # neu nummerierte Kopie: die Retail-Gruppe mit derselben Box
                    if fremd is None:
                        fremd = retail_boxen(instanz)
                    box = weltbox(platz, g, drehung)
                    nummer, beste = max(fremd, key=lambda f: deckung(box, f[1]), default=(0, None))
                    if beste and deckung(box, beste) >= 0.5:
                        retail = zuordnung.get((instanz, nummer), [])
                        weg = "Retail-Gruppe gleicher Lage"
                if retail:
                    # Retail kennt die Gruppe: ihre Ebenen über der Höhengrenze
                    ziel = [e for e, unten in retail if e in alle_ebenen and z_max >= unten]
                    sicher = True
                else:
                    # sonst nach der Lage: die Ebenen, deren Rechteck die Mitte enthält
                    ziel = [e for e in alle_ebenen if all(0 <= w <= 1 for w in zu_karte(rechtecke[e], *mitte[:2]))]
                    sicher = len(ziel) == 1
                    weg = "Lage auf der Karte" if sicher else "Lage, mehrdeutig"
                if not ziel:
                    offen[instanz].append(f"{en} ({g['uid']})")
                    continue
                kandidaten.append([en, andere, platz, g, drehung, ziel, sicher])
                wege[weg] += 1
        bericht.append(f"Instanz {instanz}: Gruppen nach " + ", ".join(f"{w} {n}" for w, n in sorted(wege.items())))
        # Passt eine Gruppe nach der Lage auf mehrere Ebenen: die, auf der der Raum sonst liegt;
        # ohne solchen Anhalt bleibt sie weg (lieber nichts zeigen als eine falsche Stelle).
        sonst = defaultdict(lambda: defaultdict(int))
        for k in kandidaten:
            if k[6]:
                for e in k[5]:
                    sonst[k[0]][e] += 1
        for k in kandidaten:
            if not k[6]:
                bekannt = {e: n for e, n in sonst[k[0]].items() if e in k[5]}
                k[5] = [max(bekannt, key=bekannt.get)] if bekannt else []
                if not bekannt:
                    weggelassen[instanz].append(k[0])
        for en, andere, platz, g, drehung, ziel, _ in kandidaten:
            q = ecken(platz, g, drehung)
            for ebene in ziel:
                raum = ausgabe[besitzer[ebene]].setdefault(en, {"name": en, "andere": andere, "kisten": []})
                pixel = [(u * MAP_W, v * MAP_H) for u, v in (zu_karte(rechtecke[ebene], *p) for p in q)]
                cx = sum(p[0] for p in pixel) / 4
                cy = sum(p[1] for p in pixel) / 4
                b = math.dist(pixel[0], pixel[1])
                h = math.dist(pixel[1], pixel[2])
                winkel = math.atan2(pixel[1][1] - pixel[0][1], pixel[1][0] - pixel[0][0])
                raum["kisten"].append((ebene, cx / MAP_W, cy / MAP_H, b, h, winkel))
    # Schlachtzüge im Freien: die Unterzonen des Geländes (erst hier geladen, beide Module nutzen dieses)
    sys.path.insert(0, str(Path(__file__).parent))
    import karte_geometrie as kg
    import neue_dungeons as nd
    gebiet_namen = {endung: {int(r["ID"]): r["AreaName_lang"].strip()
                             for r in lies(quelle / f"AreaTable_forever70338_{loc}.csv")}
                    for loc, endung in [("enUS", "")] + sprachen}
    eltern = {int(r["ID"]): int(r["ParentAreaID"]) for r in lies(quelle / "AreaTable_forever70338_enUS.csv")}
    for key, instanz, ebenen in dungeons:
        if instanz not in AUSSEN:
            continue
        stuecke = kg.gelaende(projekt / "quelle" / "wmo70338", karten[instanz])
        for g in sorted({s["gebiet"] for s in stuecke}):
            if eltern.get(g) != AUSSEN[instanz]:
                continue
            en = gebiet_namen[""][g]
            andere = {e: n[g] for e, n in gebiet_namen.items() if e and n.get(g) and n[g] != en}
            raum = ausgabe[key].setdefault(en, {"name": en, "andere": andere, "kisten": []})
            for ebene in ebenen:
                raum["kisten"].extend(nd.gebiets_kaesten(stuecke, g, nd.projektion(rechtecke[ebene]), ebene))
        bericht.append(f"Instanz {instanz}: Unterzonen des Geländes als Räume")

    for key, instanz, _ in dungeons:
        raeume = ausgabe.get(key, {})
        bericht.append(f"{key}: {len(raeume)} Räume")
        for r in sorted(raeume.values(), key=lambda r: r["name"]):
            ebenen_raum = sorted({k[0] for k in r["kisten"]})
            bericht.append(f"    {r['name']} / {r['andere'].get('DE', r['name'])}: {len(r['kisten'])} Kisten auf {ebenen_raum}")
    for instanz, liste in offen.items():
        bericht.append(f"Instanz {instanz}, außerhalb aller Ebenen: {', '.join(sorted(set(liste)))}")
    for instanz, liste in weggelassen.items():
        bericht.append(f"Instanz {instanz}, Ebene unklar (weggelassen): {', '.join(sorted(set(liste)))}")
    ausgabe = {key: sorted(r.values(), key=lambda r: r["name"]) for key, r in ausgabe.items() if r}

    zeilen = [
        "-- Generated by werkzeug/raeume_export.py from the WoW: Forever client (1.60.1.70245):",
        "-- WMOAreaTable names, WMO group boxes placed by the map's MODF, floors from UiMapAssignment.",
        "-- Do not edit by hand.",
        "local _, DR = ...",
        "",
        "-- [dungeonKey] = { { name, nameDE, nameFR, ..., boxes = { { floor, u, v, width, height, angle }, ... } }, ... }",
        "-- (the other languages where they differ from English)",
        "-- u, v: centre of a box on the floor map (0..1); width, height in pixels of the 1002x668 map;",
        "-- angle: rotation in radians, y pointing down.",
        "DR.Rooms = {",
    ]
    for key, raeume in ausgabe.items():
        zeilen.append(f"\t{key} = {{")
        for r in raeume:
            kisten = ", ".join(
                "{ " + ", ".join([str(e), zahl(u), zahl(v), zahl(b, 1), zahl(h, 1), zahl(w, 3)]) + " }"
                for e, u, v, b, h, w in r["kisten"])
            andere = "".join(f", name{endung} = {lua_str(text)}" for endung, text in r["andere"].items())
            zeilen.append(f"\t\t{{ name = {lua_str(r['name'])}{andere}, boxes = {{ {kisten} }} }},")
        zeilen.append("\t},")
    zeilen.append("}")
    (addon / "Data" / "Rooms.lua").write_text("\n".join(zeilen) + "\n", encoding="utf-8", newline="\n")
    bericht_pfad.write_text("\n".join(bericht) + "\n", encoding="utf-8")
    print("\n".join(bericht))


if __name__ == "__main__":
    main()
