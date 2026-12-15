"""Kantinen-Betrieb: Lesen und Schreiben entlang des vorhandenen Schemas.

Die Funktionen halten sich an die Tabellen, wie sie sind. Insbesondere:

* Eine Speise zeigt auf genau eine Rechnungsposition. Ein weiterer Verkauf
  legt nur eine neue Position an und haengt die Speise nicht um.
* Zubereiten hat keinen Primaerschluessel, aber UNIQUE(PersNr). Ein neuer
  Kocheinsatz ersetzt deshalb den bisherigen Eintrag derselben Person.
* ZUGEORDNET merkt sich die Kalenderwoche ohne Jahr. Die Woche in der
  Oberflaeche kommt aus dem gewaehlten Datum, der Plan aus der Woche.
"""

from __future__ import annotations

from datetime import date, datetime, timedelta
from decimal import Decimal

from store import DbError, store

WOCHENTAGE = (
    "Montag", "Dienstag", "Mittwoch", "Donnerstag",
    "Freitag", "Samstag", "Sonntag",
)

ZAHLARTEN = ("Bar", "Karte", "EC-Karte", "Überweisung", "Mittagscard")


def _plain(value):
    if isinstance(value, dict):
        return {k: _plain(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_plain(v) for v in value]
    if isinstance(value, (date, datetime)):
        return value.isoformat()[:10]
    if isinstance(value, Decimal):
        return float(value)
    return value


def geld(value):
    if value is None:
        return None
    return float(f"{float(value):.2f}")


def _de(value) -> str:
    if isinstance(value, str):
        value = date.fromisoformat(value[:10])
    return value.strftime("%d.%m.%Y")


def _datum(value) -> date:
    try:
        return date.fromisoformat(str(value)[:10])
    except (TypeError, ValueError):
        raise DbError("Das Datum muss die Form JJJJ-MM-TT haben.") from None


def _int(value, feld: str, minimum: int | None = None,
         maximum: int | None = None) -> int:
    if isinstance(value, bool):
        raise DbError(f"{feld} muss eine ganze Zahl sein.")
    if isinstance(value, float):
        if not value.is_integer():
            raise DbError(f"{feld} muss eine ganze Zahl sein.")
        value = int(value)
    try:
        zahl = int(value)
    except (TypeError, ValueError):
        raise DbError(f"{feld} muss eine ganze Zahl sein.") from None
    if minimum is not None and zahl < minimum:
        raise DbError(f"{feld} muss mindestens {minimum} sein.")
    if maximum is not None and zahl > maximum:
        raise DbError(f"{feld} darf höchstens {maximum} sein.")
    return zahl


def _name(vorname, nachname) -> str:
    return f"{vorname} {nachname}".strip()


def _wochentag(tag: date) -> str:
    return WOCHENTAGE[tag.isoweekday() - 1]


def _q(sql: str, args=()):
    _, rows, _ = store.query(sql, args)
    return rows


def _rows(cur, sql: str, args=()):
    cur.execute(sql, args)
    return [dict(r) for r in cur.fetchall()]


def _one(cur, sql: str, args=()):
    gefunden = _rows(cur, sql, args)
    return gefunden[0] if gefunden else None


def _filiale(kennung: int) -> dict:
    rows = _q(
        """
        SELECT f.abteilungskennung, a.abteilungsname, f.ort, f.plz,
               f.strasse, f.hausnr, f.anzahl_plaetze,
               l.persnr AS leiter_nr, l.vorname AS leiter_vorname,
               l.name AS leiter_name
        FROM filiale f
        JOIN abteilung a ON a.abteilungskennung = f.abteilungskennung
        JOIN angestellte l ON l.persnr = a.persnr
        WHERE f.abteilungskennung = %s
        """,
        (kennung,),
    )
    if not rows:
        raise DbError("Diese Filiale gibt es nicht.")
    zeile = rows[0]
    return {
        "id": zeile["abteilungskennung"],
        "name": zeile["abteilungsname"],
        "ort": zeile["ort"],
        "plz": (zeile["plz"] or "").strip(),
        "strasse": zeile["strasse"],
        "hausnr": (zeile["hausnr"] or "").strip(),
        "plaetze": zeile["anzahl_plaetze"],
        "leitung": _name(zeile["leiter_vorname"], zeile["leiter_name"]),
        "leitung_nr": zeile["leiter_nr"],
    }


def uebersicht() -> dict:
    filialen = []
    for zeile in _q(
        """
        SELECT f.abteilungskennung, a.abteilungsname, f.ort, f.anzahl_plaetze
        FROM filiale f
        JOIN abteilung a ON a.abteilungskennung = f.abteilungskennung
        ORDER BY a.abteilungsname
        """
    ):
        filialen.append({
            "id": zeile["abteilungskennung"],
            "name": zeile["abteilungsname"],
            "ort": zeile["ort"],
            "plaetze": zeile["anzahl_plaetze"],
        })
    return _plain({
        "heute": date.today(),
        "filialen": filialen,
        "leer": not filialen,
        "zahlarten": list(ZAHLARTEN),
    })


def _plaene(filiale: int, kw: int) -> list[dict]:
    plaene = []
    for zeile in _q(
        """
        SELECT z.musterspeiseplan_id, z.kalenderwoche, m.muspbeschreibung
        FROM zugeordnet z
        JOIN musterspeiseplan m
          ON m.musterspeiseplan_id = z.musterspeiseplan_id
        WHERE z.abteilungskennung = %s AND z.kalenderwoche = %s
        ORDER BY z.musterspeiseplan_id
        """,
        (filiale, kw),
    ):
        plaene.append({
            "id": zeile["musterspeiseplan_id"],
            "kalenderwoche": zeile["kalenderwoche"],
            "text": zeile["muspbeschreibung"],
        })
    return plaene


def _angebot(filiale: int, tag: date) -> list[dict]:
    gruppen: dict[int, dict] = {}
    for zeile in _q(
        """
        SELECT e.element_id, e.portionen, za.speisenbezeichnung,
               s.verkaufspreis, s.speisenbeschreibung,
               COALESCE(g.kategoriename,
                        CASE WHEN me.speisenbezeichnung IS NOT NULL
                             THEN 'Menü' END) AS kategorie,
               z.persnr, p.vorname, p.name AS nachname,
               p.abteilungskennung AS koch_filiale
        FROM anbieten an
        JOIN speiseplanelement e ON e.element_id = an.element_id
        LEFT JOIN zusammengestellt_aus za ON za.element_id = e.element_id
        LEFT JOIN speise s ON s.speisenbezeichnung = za.speisenbezeichnung
        LEFT JOIN gericht g ON g.speisenbezeichnung = za.speisenbezeichnung
        LEFT JOIN menue me ON me.speisenbezeichnung = za.speisenbezeichnung
        LEFT JOIN zubereiten z
          ON z.datum = e.datum AND z.speisenbezeichnung = za.speisenbezeichnung
        LEFT JOIN angestellte p ON p.persnr = z.persnr
        WHERE an.abteilungskennung = %s AND e.datum = %s
        ORDER BY e.element_id, za.speisenbezeichnung, z.persnr
        """,
        (filiale, tag),
    ):
        element = gruppen.setdefault(zeile["element_id"], {
            "element_id": zeile["element_id"],
            "portionen": zeile["portionen"],
            "speisen": {},
        })
        name = zeile["speisenbezeichnung"]
        if not name:
            continue
        speise = element["speisen"].setdefault(name, {
            "name": name,
            "preis": geld(zeile["verkaufspreis"]),
            "beschreibung": zeile["speisenbeschreibung"],
            "kategorie": zeile["kategorie"] or "Speise",
            "koeche": [],
        })
        if zeile["persnr"] and all(
                k["persnr"] != zeile["persnr"] for k in speise["koeche"]):
            speise["koeche"].append({
                "persnr": zeile["persnr"],
                "name": _name(zeile["vorname"], zeile["nachname"]),
                "eigene_filiale": zeile["koch_filiale"] == filiale,
            })
    angebot = []
    for element in gruppen.values():
        element["speisen"] = list(element["speisen"].values())
        angebot.append(element)
    return angebot


def _mannschaft(filiale: int, tag: date) -> list[dict]:
    wochentag = _wochentag(tag)
    leute = []
    for zeile in _q(
        """
        SELECT p.persnr, p.vorname, p.name, p.entlassungsdatum,
               EXISTS (
                 SELECT 1 FROM anwesend_an w
                 WHERE w.persnr = p.persnr AND w.wochentagname = %s
               ) AS geplant,
               abw.abwesnheitsgrund,
               COALESCE((
                 SELECT string_agg(q.name, ', ' ORDER BY q.name)
                 FROM qualifikation q WHERE q.persnr = p.persnr
               ), '') AS qualifikationen
        FROM angestellte p
        LEFT JOIN LATERAL (
          SELECT v.abwesnheitsgrund
          FROM verfuegbarkeit v
          WHERE v.persnr = p.persnr
            AND v.startabwesend <= %s
            AND (v.endeabwesend IS NULL OR v.endeabwesend >= %s)
          ORDER BY v.startabwesend
          LIMIT 1
        ) abw ON TRUE
        WHERE p.abteilungskennung = %s
          AND (p.entlassungsdatum IS NULL OR p.entlassungsdatum >= %s)
        ORDER BY p.name, p.vorname
        """,
        (wochentag, tag, tag, filiale, tag),
    ):
        leute.append({
            "persnr": zeile["persnr"],
            "name": _name(zeile["vorname"], zeile["name"]),
            "geplant": bool(zeile["geplant"]),
            "abwesend": zeile["abwesnheitsgrund"],
            "qualifikationen": zeile["qualifikationen"],
            "ausgeschieden": zeile["entlassungsdatum"] == tag,
        })
    return leute


def tagesbild(filiale: int, datum: str) -> dict:
    tag = _datum(datum)
    standort = _filiale(filiale)
    kw = tag.isocalendar()[1]
    plantage = [
        _plain(zeile["datum"]) for zeile in _q(
            """
            SELECT DISTINCT e.datum
            FROM anbieten an
            JOIN speiseplanelement e ON e.element_id = an.element_id
            WHERE an.abteilungskennung = %s
            ORDER BY e.datum
            """,
            (filiale,),
        )
    ]
    return _plain({
        "datum": tag,
        "wochentag": _wochentag(tag),
        "kalenderwoche": kw,
        "jahr": tag.isocalendar()[0],
        "filiale": standort,
        "plaene": _plaene(filiale, kw),
        "angebot": _angebot(filiale, tag),
        "mannschaft": _mannschaft(filiale, tag),
        "plantage": plantage,
    })


def wochenbild(filiale: int, datum: str) -> dict:
    tag = _datum(datum)
    standort = _filiale(filiale)
    montag = tag - timedelta(days=tag.isoweekday() - 1)
    sonntag = montag + timedelta(days=6)
    kw = tag.isocalendar()[1]
    plaene = _plaene(filiale, kw)
    plan_ids = [p["id"] for p in plaene]
    fest = []
    if plan_ids:
        fest = _q(
            """
            SELECT musterspeiseplan_id, wochentag, speisenbezeichnung
            FROM festlegen
            WHERE musterspeiseplan_id = ANY(%s)
            ORDER BY speisenbezeichnung
            """,
            (plan_ids,),
        )
    elemente: dict[str, dict[int, dict]] = {}
    for zeile in _q(
        """
        SELECT e.element_id, e.datum, e.portionen, za.speisenbezeichnung
        FROM anbieten an
        JOIN speiseplanelement e ON e.element_id = an.element_id
        LEFT JOIN zusammengestellt_aus za ON za.element_id = e.element_id
        WHERE an.abteilungskennung = %s
          AND e.datum BETWEEN %s AND %s
        ORDER BY e.datum, e.element_id, za.speisenbezeichnung
        """,
        (filiale, montag, sonntag),
    ):
        key = _plain(zeile["datum"])
        tag_map = elemente.setdefault(key, {})
        element = tag_map.setdefault(zeile["element_id"], {
            "element_id": zeile["element_id"],
            "portionen": zeile["portionen"],
            "speisen": [],
        })
        name = zeile["speisenbezeichnung"]
        if name and name not in element["speisen"]:
            element["speisen"].append(name)
    katalog = [
        {"name": zeile["speisenbezeichnung"], "preis": geld(zeile["verkaufspreis"])}
        for zeile in _q(
            """
            SELECT speisenbezeichnung, verkaufspreis
            FROM speise ORDER BY speisenbezeichnung
            """
        )
    ]
    tage = []
    for versatz in range(7):
        aktuell = montag + timedelta(days=versatz)
        wochentag = _wochentag(aktuell)
        geplant = []
        for zeile in fest:
            if zeile["wochentag"] == wochentag and zeile["speisenbezeichnung"] not in geplant:
                geplant.append(zeile["speisenbezeichnung"])
        iso = _plain(aktuell)
        tage.append({
            "datum": iso,
            "wochentag": wochentag,
            "plan": geplant,
            "elemente": list(elemente.get(iso, {}).values()),
            "ausgewaehlt": aktuell == tag,
        })
    return _plain({
        "filiale": standort,
        "kalenderwoche": kw,
        "jahr": tag.isocalendar()[0],
        "von": montag,
        "bis": sonntag,
        "plaene": plaene,
        "tage": tage,
        "katalog": katalog,
    })


def speisekarte() -> dict:
    gerichte = []
    menues = []
    zutaten: dict[str, list] = {}
    for zeile in _q(
        """
        SELECT b.speisenbezeichnung, b.menge_pro_portion,
               z.beschreibungstext, z.einkaufspreis
        FROM bestehen_aus b
        JOIN zutaten z ON z.zutaten_id = b.zutaten_id
        ORDER BY b.speisenbezeichnung, z.beschreibungstext
        """
    ):
        zutaten.setdefault(zeile["speisenbezeichnung"], []).append({
            "text": zeile["beschreibungstext"],
            "menge": zeile["menge_pro_portion"],
            "einkaufspreis": geld(zeile["einkaufspreis"]),
        })
    bestandteile: dict[str, list] = {}
    for zeile in _q(
        """
        SELECT g.speisenbezeichnungm AS menue,
               g.speisenbezeichnungg AS gericht,
               s.verkaufspreis
        FROM zugehoeren g
        JOIN speise s ON s.speisenbezeichnung = g.speisenbezeichnungg
        ORDER BY g.speisenbezeichnungm, g.speisenbezeichnungg
        """
    ):
        bestandteile.setdefault(zeile["menue"], []).append({
            "name": zeile["gericht"],
            "preis": geld(zeile["verkaufspreis"]),
        })
    for zeile in _q(
        """
        SELECT s.speisenbezeichnung, s.verkaufspreis, s.speisenbeschreibung,
               g.kategoriename, g.zubereitungszeit,
               g.beschreibung_fuer_zubereitung,
               me.speisenbezeichnung IS NOT NULL AS ist_menue
        FROM speise s
        LEFT JOIN gericht g ON g.speisenbezeichnung = s.speisenbezeichnung
        LEFT JOIN menue me ON me.speisenbezeichnung = s.speisenbezeichnung
        ORDER BY COALESCE(g.kategoriename, 'Menü'), s.speisenbezeichnung
        """
    ):
        name = zeile["speisenbezeichnung"]
        if zeile["ist_menue"]:
            teile = bestandteile.get(name, [])
            summe = geld(sum(teil["preis"] or 0 for teil in teile))
            menues.append({
                "name": name,
                "preis": geld(zeile["verkaufspreis"]),
                "beschreibung": zeile["speisenbeschreibung"],
                "bestandteile": teile,
                "summe_gerichte": summe,
            })
        else:
            gerichte.append({
                "name": name,
                "preis": geld(zeile["verkaufspreis"]),
                "beschreibung": zeile["speisenbeschreibung"],
                "kategorie": zeile["kategoriename"] or "Speise",
                "zeit": zeile["zubereitungszeit"],
                "zubereitung": zeile["beschreibung_fuer_zubereitung"],
                "zutaten": zutaten.get(name, []),
            })
    return _plain({"gerichte": gerichte, "menues": menues})


def _rechnungen(filiale: int) -> list[dict]:
    liste = []
    for zeile in _q(
        """
        SELECT r.rechnungsnr, r.datum, r.zahlart, r.rechnungsbetrag,
               r.ort, m.steuersatz,
               (SELECT count(*) FROM rechnungsposition p
                 WHERE p.rechnungsnr = r.rechnungsnr) AS positionen,
               (SELECT coalesce(sum(p.bruttopreis), 0)
                  FROM rechnungsposition p
                 WHERE p.rechnungsnr = r.rechnungsnr) AS summe
        FROM rechnung r
        JOIN mwst m ON m.mwst_id = r.mwst_id
        WHERE r.abteilungskennung = %s
        ORDER BY r.datum DESC, r.rechnungsnr DESC
        LIMIT 8
        """,
        (filiale,),
    ):
        liste.append({
            "nr": zeile["rechnungsnr"],
            "datum": _plain(zeile["datum"]),
            "zahlart": zeile["zahlart"],
            "betrag": geld(zeile["rechnungsbetrag"]),
            "summe": geld(zeile["summe"]),
            "ort": zeile["ort"],
            "steuersatz": geld(zeile["steuersatz"]),
            "positionen": zeile["positionen"],
        })
    return liste


def kassenbild(filiale: int, datum: str) -> dict:
    tag = _datum(datum)
    standort = _filiale(filiale)
    speisen = []
    for zeile in _q(
        """
        SELECT s.speisenbezeichnung, s.verkaufspreis,
               COALESCE(g.kategoriename,
                        CASE WHEN me.speisenbezeichnung IS NOT NULL
                             THEN 'Menü' ELSE 'Speise' END) AS kategorie
        FROM speise s
        LEFT JOIN gericht g ON g.speisenbezeichnung = s.speisenbezeichnung
        LEFT JOIN menue me ON me.speisenbezeichnung = s.speisenbezeichnung
        ORDER BY kategorie, s.speisenbezeichnung
        """
    ):
        speisen.append({
            "name": zeile["speisenbezeichnung"],
            "preis": geld(zeile["verkaufspreis"]),
            "kategorie": zeile["kategorie"],
        })
    steuern = []
    for zeile in _q(
        """
        SELECT mwst_id, steuersatz, startdatum, enddatum,
               (startdatum <= %s AND (enddatum IS NULL OR enddatum >= %s)) AS gueltig
        FROM mwst
        ORDER BY startdatum, mwst_id
        """,
        (tag, tag),
    ):
        steuern.append({
            "id": zeile["mwst_id"],
            "satz": geld(zeile["steuersatz"]),
            "von": _plain(zeile["startdatum"]),
            "bis": _plain(zeile["enddatum"]) if zeile["enddatum"] else None,
            "gueltig": bool(zeile["gueltig"]),
        })
    return _plain({
        "filiale": standort,
        "datum": tag,
        "speisen": speisen,
        "steuern": steuern,
        "zahlarten": list(ZAHLARTEN),
        "rechnungen": _rechnungen(filiale),
    })


def rechnungsbild(nummer: int) -> dict:
    koepfe = _q(
        """
        SELECT r.rechnungsnr, r.datum, r.zahlart, r.rechnungsbetrag, r.ort,
               r.abteilungskennung, a.abteilungsname, m.steuersatz, m.mwst_id
        FROM rechnung r
        JOIN filiale f ON f.abteilungskennung = r.abteilungskennung
        JOIN abteilung a ON a.abteilungskennung = f.abteilungskennung
        JOIN mwst m ON m.mwst_id = r.mwst_id
        WHERE r.rechnungsnr = %s
        """,
        (nummer,),
    )
    if not koepfe:
        raise DbError("Diese Rechnung gibt es nicht.")
    kopf = koepfe[0]
    positionen = []
    for zeile in _q(
        """
        SELECT p.positionsnummer, p.anzahl_identischer_speisen AS anzahl,
               p.bruttopreis, s.speisenbezeichnung
        FROM rechnungsposition p
        LEFT JOIN speise s
          ON s.rechnungsnr = p.rechnungsnr
         AND s.positionsnummer = p.positionsnummer
        WHERE p.rechnungsnr = %s
        ORDER BY p.positionsnummer
        """,
        (nummer,),
    ):
        positionen.append({
            "nr": zeile["positionsnummer"],
            "anzahl": zeile["anzahl"],
            "preis": geld(zeile["bruttopreis"]),
            "speise": zeile["speisenbezeichnung"],
        })
    return _plain({
        "nr": kopf["rechnungsnr"],
        "datum": kopf["datum"],
        "zahlart": kopf["zahlart"],
        "betrag": geld(kopf["rechnungsbetrag"]),
        "ort": kopf["ort"],
        "filiale_id": kopf["abteilungskennung"],
        "filiale": kopf["abteilungsname"],
        "steuersatz": geld(kopf["steuersatz"]),
        "positionen": positionen,
    })


def personalbild(filiale: int, datum: str) -> dict:
    tag = _datum(datum)
    standort = _filiale(filiale)
    leute = []
    for zeile in _q(
        """
        SELECT p.persnr, p.vorname, p.name, p.geschlecht,
               p.einstellungsdatum, p.entlassungsdatum,
               COALESCE(array_agg(DISTINCT w.wochentagname)
                        FILTER (WHERE w.wochentagname IS NOT NULL), ARRAY[]::varchar[]) AS tage,
               COALESCE(string_agg(DISTINCT q.name, ', ' ORDER BY q.name)
                        FILTER (WHERE q.name IS NOT NULL), '') AS qualifikationen
        FROM angestellte p
        LEFT JOIN anwesend_an w ON w.persnr = p.persnr
        LEFT JOIN qualifikation q ON q.persnr = p.persnr
        WHERE p.abteilungskennung = %s
        GROUP BY p.persnr
        ORDER BY p.entlassungsdatum NULLS FIRST, p.name, p.vorname
        """,
        (filiale,),
    ):
        roh_tage = zeile["tage"] or []
        if isinstance(roh_tage, str):
            roh_tage = [teil.strip().strip('"')
                        for teil in roh_tage.strip("{}").split(",") if teil.strip()]
        tage = list(roh_tage)
        leute.append({
            "persnr": zeile["persnr"],
            "name": _name(zeile["vorname"], zeile["name"]),
            "geschlecht": zeile["geschlecht"],
            "seit": _plain(zeile["einstellungsdatum"]),
            "bis": _plain(zeile["entlassungsdatum"]) if zeile["entlassungsdatum"] else None,
            "leitung": zeile["persnr"] == standort["leitung_nr"],
            "tage": [name for name in WOCHENTAGE if name in tage],
            "qualifikationen": zeile["qualifikationen"],
        })
    abwesenheiten = []
    for zeile in _q(
        """
        SELECT v.persnr, p.vorname, p.name, v.abwesnheitsgrund,
               v.startabwesend, v.endeabwesend, v.plan_id
        FROM verfuegbarkeit v
        JOIN angestellte p ON p.persnr = v.persnr
        WHERE p.abteilungskennung = %s
        ORDER BY v.startabwesend DESC, p.name
        """,
        (filiale,),
    ):
        abwesenheiten.append({
            "persnr": zeile["persnr"],
            "name": _name(zeile["vorname"], zeile["name"]),
            "grund": zeile["abwesnheitsgrund"],
            "von": _plain(zeile["startabwesend"]),
            "bis": _plain(zeile["endeabwesend"]) if zeile["endeabwesend"] else None,
            "plan_id": zeile["plan_id"],
            "trifft_tag": (
                zeile["startabwesend"] <= tag
                and (zeile["endeabwesend"] is None or zeile["endeabwesend"] >= tag)
            ),
        })
    return _plain({
        "filiale": standort,
        "datum": tag,
        "wochentag": _wochentag(tag),
        "leute": leute,
        "abwesenheiten": abwesenheiten,
    })


def kuechenbild(filiale: int, datum: str) -> dict:
    tag = _datum(datum)
    bild = tagesbild(filiale, datum)
    gerichte = []
    gesehen = set()
    for element in bild["angebot"]:
        for speise in element["speisen"]:
            if speise["name"] in gesehen:
                continue
            gesehen.add(speise["name"])
            gerichte.append({
                "name": speise["name"],
                "kategorie": speise["kategorie"],
                "koeche": speise["koeche"],
            })
    mannschaft = []
    for person in bild["mannschaft"]:
        eintrag = _q(
            """
            SELECT datum, speisenbezeichnung
            FROM zubereiten WHERE persnr = %s
            """,
            (person["persnr"],),
        )
        bisher = None
        if eintrag:
            bisher = {
                "datum": _plain(eintrag[0]["datum"]),
                "speise": eintrag[0]["speisenbezeichnung"],
            }
        mannschaft.append({**person, "bisher": bisher})
    return _plain({
        "filiale": bild["filiale"],
        "datum": tag,
        "wochentag": bild["wochentag"],
        "gerichte": gerichte,
        "mannschaft": mannschaft,
    })


def _plan_speisen(cur, filiale: int, tag: date) -> list[str]:
    kw = tag.isocalendar()[1]
    wochentag = _wochentag(tag)
    namen = []
    for zeile in _rows(
        cur,
        """
        SELECT DISTINCT f.speisenbezeichnung
        FROM festlegen f
        JOIN zugeordnet z ON z.musterspeiseplan_id = f.musterspeiseplan_id
        WHERE z.abteilungskennung = %s
          AND z.kalenderwoche = %s
          AND f.wochentag = %s
        ORDER BY f.speisenbezeichnung
        """,
        (filiale, kw, wochentag),
    ):
        namen.append(zeile["speisenbezeichnung"])
    return namen


def _schon_angeboten(cur, filiale: int, tag: date) -> set[str]:
    return {
        zeile["speisenbezeichnung"]
        for zeile in _rows(
            cur,
            """
            SELECT za.speisenbezeichnung
            FROM anbieten an
            JOIN speiseplanelement e ON e.element_id = an.element_id
            JOIN zusammengestellt_aus za ON za.element_id = e.element_id
            WHERE an.abteilungskennung = %s AND e.datum = %s
            """,
            (filiale, tag),
        )
    }


def _koerper(value) -> dict:
    if not isinstance(value, dict):
        raise DbError("Die Anfrage ist unvollständig.")
    return value


def tag_einplanen(body: dict) -> dict:
    body = _koerper(body)
    filiale = _int(body.get("filiale"), "Filiale")
    tag = _datum(body.get("datum"))
    portionen = _int(body.get("portionen"), "Portionen", minimum=1, maximum=100000)
    gewuenscht = body.get("speisen")
    if gewuenscht is not None and not isinstance(gewuenscht, list):
        raise DbError("Die Speisen müssen eine Liste sein.")

    def arbeit(cur):
        if not _one(cur, "SELECT 1 AS ok FROM filiale WHERE abteilungskennung = %s",
                    (filiale,)):
            raise DbError("Diese Filiale gibt es nicht.")
        if gewuenscht:
            namen = []
            for eintrag in gewuenscht:
                name = str(eintrag or "").strip()
                if not name:
                    continue
                if len(name) > 64:
                    raise DbError("Ein Speisenname darf höchstens 64 Zeichen haben.")
                if name not in namen:
                    namen.append(name)
            if not namen:
                raise DbError("Bitte mindestens eine Speise auswählen.")
            vorhanden = {
                zeile["speisenbezeichnung"]
                for zeile in _rows(
                    cur,
                    "SELECT speisenbezeichnung FROM speise WHERE speisenbezeichnung = ANY(%s)",
                    (namen,),
                )
            }
            fehlend = [name for name in namen if name not in vorhanden]
            if fehlend:
                raise DbError("Unbekannte Speise: " + ", ".join(fehlend))
            quelle = "auswahl"
        else:
            namen = _plan_speisen(cur, filiale, tag)
            if not namen:
                raise DbError(
                    f"Für {_wochentag(tag)}, Kalenderwoche {tag.isocalendar()[1]}, "
                    "ist dieser Filiale kein Gericht im Musterplan zugeordnet."
                )
            quelle = "plan"
        schon = _schon_angeboten(cur, filiale, tag)
        neu = [name for name in namen if name not in schon]
        if not neu:
            raise DbError("Diese Gerichte stehen an dem Tag schon auf der Karte.")
        naechste = _one(cur, "SELECT COALESCE(MAX(element_id), 0) + 1 AS id FROM speiseplanelement")
        element_id = naechste["id"]
        cur.execute(
            "INSERT INTO speiseplanelement (portionen, datum, element_id) VALUES (%s, %s, %s)",
            (portionen, tag, element_id),
        )
        cur.execute(
            "INSERT INTO anbieten (element_id, abteilungskennung) VALUES (%s, %s)",
            (element_id, filiale),
        )
        for name in neu:
            cur.execute(
                """
                INSERT INTO zusammengestellt_aus (element_id, speisenbezeichnung)
                VALUES (%s, %s)
                """,
                (element_id, name),
            )
        return {
            "element_id": element_id,
            "datum": tag,
            "portionen": portionen,
            "speisen": neu,
            "quelle": quelle,
            "uebergangen": [name for name in namen if name in schon],
        }

    return _plain(store.transaction(arbeit))


def verkauf_buchen(body: dict) -> dict:
    body = _koerper(body)
    filiale = _int(body.get("filiale"), "Filiale")
    tag = _datum(body.get("datum"))
    zahlart = str(body.get("zahlart") or "").strip()
    if not zahlart or len(zahlart) > 30:
        raise DbError("Die Zahlart fehlt oder ist länger als 30 Zeichen.")
    mwst_id = _int(body.get("mwst_id"), "Steuersatz")
    roh = body.get("positionen")
    if not isinstance(roh, list) or not roh:
        raise DbError("Die Rechnung braucht mindestens eine Position.")

    def arbeit(cur):
        standort = _one(
            cur,
            """
            SELECT f.ort
            FROM filiale f
            WHERE f.abteilungskennung = %s
            """,
            (filiale,),
        )
        if not standort:
            raise DbError("Diese Filiale gibt es nicht.")
        steuer = _one(
            cur,
            "SELECT steuersatz, startdatum, enddatum FROM mwst WHERE mwst_id = %s",
            (mwst_id,),
        )
        if not steuer:
            raise DbError("Diesen Steuersatz gibt es nicht.")
        if tag < steuer["startdatum"] or (
                steuer["enddatum"] is not None and tag > steuer["enddatum"]):
            bis = _de(steuer["enddatum"]) if steuer["enddatum"] else "offen"
            raise DbError(
                f"Der Steuersatz {geld(steuer['steuersatz'])} % gilt vom "
                f"{_de(steuer['startdatum'])} bis {bis}, nicht am {_de(tag)}."
            )
        positionen = []
        for index, eintrag in enumerate(roh, start=1):
            if not isinstance(eintrag, dict):
                raise DbError(f"Position {index} ist unvollständig.")
            anzahl = _int(eintrag.get("anzahl"), f"Anzahl in Position {index}",
                          minimum=1, maximum=100000)
            speise = str(eintrag.get("speise") or "").strip()
            if speise:
                stamm = _one(
                    cur,
                    "SELECT verkaufspreis FROM speise WHERE speisenbezeichnung = %s",
                    (speise,),
                )
                if not stamm:
                    raise DbError(f"„{speise}“ steht nicht auf der Speisekarte.")
                einzel = geld(stamm["verkaufspreis"])
                brutto = geld(einzel * anzahl)
                positionen.append({
                    "speise": speise, "anzahl": anzahl, "preis": brutto,
                    "gespeichert_als": "katalog",
                })
            else:
                bezeichnung = str(eintrag.get("bezeichnung") or "").strip() or "Ohne Katalogspeise"
                if "bruttopreis" not in eintrag or eintrag.get("bruttopreis") in (None, ""):
                    raise DbError(f"Position {index} braucht einen Bruttopreis.")
                try:
                    brutto = geld(eintrag.get("bruttopreis"))
                except (TypeError, ValueError):
                    raise DbError(f"Der Preis in Position {index} ist keine Zahl.") from None
                if brutto < 0:
                    raise DbError(f"Der Preis in Position {index} darf nicht negativ sein.")
                positionen.append({
                    "speise": None, "bezeichnung": bezeichnung, "anzahl": anzahl,
                    "preis": brutto, "gespeichert_als": "betrag",
                })
        summe = geld(sum(p["preis"] for p in positionen))
        nummer = _one(cur, "SELECT COALESCE(MAX(rechnungsnr), 9000) + 1 AS nr FROM rechnung")["nr"]
        cur.execute(
            """
            INSERT INTO rechnung
              (rechnungsbetrag, rechnungsnr, datum, ort, zahlart, mwst_id, abteilungskennung)
            VALUES (%s, %s, %s, %s, %s, %s, %s)
            """,
            (summe, nummer, tag, standort["ort"], zahlart, mwst_id, filiale),
        )
        for pos_nr, position in enumerate(positionen, start=1):
            cur.execute(
                """
                INSERT INTO rechnungsposition
                  (positionsnummer, anzahl_identischer_speisen, bruttopreis, rechnungsnr)
                VALUES (%s, %s, %s, %s)
                """,
                (pos_nr, position["anzahl"], position["preis"], nummer),
            )
            position["nr"] = pos_nr
        return {
            "nr": nummer,
            "datum": tag,
            "filiale": filiale,
            "ort": standort["ort"],
            "zahlart": zahlart,
            "steuersatz": geld(steuer["steuersatz"]),
            "betrag": summe,
            "positionen": positionen,
        }

    return _plain(store.transaction(arbeit))


def kochen_setzen(body: dict) -> dict:
    body = _koerper(body)
    persnr = _int(body.get("persnr"), "Person")
    tag = _datum(body.get("datum"))
    speise = str(body.get("speise") or "").strip()
    filiale = body.get("filiale")
    filial_id = _int(filiale, "Filiale") if filiale not in (None, "") else None
    if not speise:
        raise DbError("Bitte ein Gericht auswählen.")

    def arbeit(cur):
        person = _one(
            cur,
            """
            SELECT persnr, vorname, name, abteilungskennung, entlassungsdatum
            FROM angestellte WHERE persnr = %s
            """,
            (persnr,),
        )
        if not person:
            raise DbError("Diese Person gibt es nicht.")
        if person["entlassungsdatum"] and person["entlassungsdatum"] < tag:
            raise DbError(
                f"{_name(person['vorname'], person['name'])} ist seit dem "
                f"{_de(person['entlassungsdatum'])} ausgeschieden."
            )
        if not _one(cur, "SELECT 1 AS ok FROM speise WHERE speisenbezeichnung = %s", (speise,)):
            raise DbError("Diese Speise steht nicht auf der Karte.")
        alt = _one(
            cur,
            "SELECT datum, speisenbezeichnung FROM zubereiten WHERE persnr = %s",
            (persnr,),
        )
        cur.execute("DELETE FROM zubereiten WHERE persnr = %s", (persnr,))
        cur.execute(
            "INSERT INTO zubereiten (datum, speisenbezeichnung, persnr) VALUES (%s, %s, %s)",
            (tag, speise, persnr),
        )
        warnungen = []
        name = _name(person["vorname"], person["name"])
        if alt and (alt["datum"] != tag or alt["speisenbezeichnung"] != speise):
            warnungen.append(
                f"Der bisherige Eintrag vom {_de(alt['datum'])} "
                f"für „{alt['speisenbezeichnung']}“ wurde ersetzt. "
                "Je Person speichert die Tabelle nur einen Kocheinsatz."
            )
        wochentag = _wochentag(tag)
        if not _one(
            cur,
            """
            SELECT 1 AS ok FROM anwesend_an
            WHERE persnr = %s AND wochentagname = %s
            """,
            (persnr, wochentag),
        ):
            warnungen.append(f"{name} arbeitet laut Plan nicht am {wochentag}.")
        abwesend = _one(
            cur,
            """
            SELECT abwesnheitsgrund FROM verfuegbarkeit
            WHERE persnr = %s AND startabwesend <= %s
              AND (endeabwesend IS NULL OR endeabwesend >= %s)
            ORDER BY startabwesend LIMIT 1
            """,
            (persnr, tag, tag),
        )
        if abwesend:
            warnungen.append(
                f"{name} ist an dem Tag abwesend ({abwesend['abwesnheitsgrund']})."
            )
        if filial_id is not None and person["abteilungskennung"] != filial_id:
            warnungen.append(f"{name} gehört zu einer anderen Abteilung.")
        return {
            "persnr": persnr,
            "name": name,
            "datum": tag,
            "speise": speise,
            "warnungen": warnungen,
        }

    return _plain(store.transaction(arbeit))
