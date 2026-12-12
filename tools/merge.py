"""Baut Sql/Kantine_Testdaten.sql aus den Teilen part_a.sql ... part_e.sql.

Die Teile sind bewusst ohne Umlaute geschrieben (ASCII), damit sie beim Anlegen
nicht durch Kodierungsprobleme kaputtgehen. Dieses Skript fuegt sie zusammen und
ersetzt die Transliterationen (fuer ... ueber ...) durch die echten Umlaute.
Ohne dieses Skript aendert sich an den Testdaten nichts - es ist nur der Weg,
auf dem die Datei entstanden ist.
"""
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
TEMP = HERE                                   # part_a.sql ... part_e.sql
OUT = HERE.parent / "Sql" / "Kantine_Testdaten.sql"

# Wortliste: Transliteration -> deutsches Original. Bewusst exakt (Wortgrenzen),
# damit SQL-Bezeichner wie Strasse, MENUE, VERFUEGBARKEIT, ZUGEHOEREN unveraendert bleiben.
MAP = {
    'Abloeschen': 'Ablöschen',
    'Ausfuehren': 'Ausführen', 'ausfuehren': 'ausführen', 'ausfuehrbar': 'ausführbar',
    'Ausfuehrungsreihenfolge': 'Ausführungsreihenfolge',
    'Bahnhofstrasse': 'Bahnhofstraße', 'Industriestrasse': 'Industriestraße',
    'Kaiserstrasse': 'Kaiserstraße', 'Buessing': 'Büssing',
    'Bruehe': 'Brühe', 'Gemuesebruehe': 'Gemüsebrühe',
    'Einkaeufer': 'Einkäufer', 'Eintoepfe': 'Eintöpfe', 'Eintraege': 'Einträge',
    'Familienmenue': 'Familienmenü',
    'Festtagsmenue': 'Festtagsmenü', 'Fremdschluessel': 'Fremdschlüssel',
    'Fruehstueck': 'Frühstück', 'Fuers': 'Für das',
    'Gemuese': 'Gemüse', 'Gemuesecurry': 'Gemüsecurry',
    'Gepruefter': 'Geprüfter', 'Geschaeftsfuehrung': 'Geschäftsführung',
    'Getraenke': 'Getränke', 'Gewuerze': 'Gewürze', 'Gewuerzen': 'Gewürzen',
    'Gewuerzmischung': 'Gewürzmischung',
    'Haehnchenbrust': 'Hähnchenbrust', 'Haehnchenbrustfilet': 'Hähnchenbrustfilet',
    'Juergens': 'Jürgens', 'Kassenfuehrung': 'Kassenführung',
    'Kaufmaennische': 'Kaufmännische', 'Knoedel': 'Knödel',
    'Knoedelhalbmasse': 'Knödelhalbmasse', 'Kraeutern': 'Kräutern',
    'Kuechenhilfe': 'Küchenhilfe', 'Kuechenmeister': 'Küchenmeister',
    'Kuehl': 'Kühl', 'kuehl': 'kühl', 'Joghurtsoesse': 'Joghurtsoße',
    'Menue': 'Menü', 'Menues': 'Menüs', 'Moehren': 'Möhren',
    'Plaetze': 'Plätze', 'Pruef': 'Prüf', 'PruefAbfrage': 'Prüfabfrage',
    'Pruefung': 'Prüfung', 'pruefbar': 'prüfbar', 'prueft': 'prüft',
    'Qualitaetssicherung': 'Qualitätssicherung', 'Roemersalat': 'Römersalat',
    'Roeschen': 'Röschen', 'Roessler': 'Rößler', 'Ruesselsheim': 'Rüsselsheim',
    'Schaelen': 'Schälen', 'Sondermenue': 'Sondermenü', 'Sueden': 'Süden',
    'Suedwest': 'Südwest', 'Suesse': 'Süße', 'Ueberweisung': 'Überweisung',
    'Verhaeltnis': 'Verhältnis', 'Verstoss': 'Verstoß', 'Vertraege': 'Verträge',
    'Wuerzen': 'Würzen', 'Wuerzen,': 'Würzen,', 'ZIRKULARITAET': 'ZIRKULARITÄT',
    'Zirkularitaet': 'Zirkularität', 'Zentralkueche': 'Zentralküche',
    'Praezision': 'Präzision', 'FlieSSkomma': 'Fließkomma',
    'regelmaessig': 'regelmäßig', 'Regelmaessigkeit': 'Regelmäßigkeit',
    'Betraege': 'Beträge', 'bestaetigen': 'bestätigen', 'enthaelt': 'enthält',
    'fragwuerdig': 'fragwürdig', 'gefuehrt': 'geführt', 'gehoert': 'gehört',
    'loeschen': 'löschen', 'muessen': 'müssen', 'waehrend': 'während',
    'ausserdem': 'außerdem', 'ausser': 'außer', 'ueber': 'über', 'Ueber': 'Über',
    'stuenden': 'stütten', 'Verknuepfungstabellen': 'Verknüpfungstabellen',
    'durchgaengig': 'durchgängig',
    'UmsatzSteuerIDen': 'Umsatzsteuer-IDs', 'Fruehstuecksortiment': 'Frühstückssortiment',
    'befuellte': 'gefüllte', 'durchgaengig': 'durchgängig', 'eigenstaendig': 'eigenständig',
    'einkoecheln': 'einköcheln', 'fuellen': 'füllen', 'fuellt': 'füllt',
    'gefuellt': 'gefüllt', 'geloescht': 'gelöscht', 'geprueft': 'geprüft',
    'grenzgueltig': 'grenzgültig', 'haelt': 'hält', 'haengen': 'hängen',
    'haengt': 'hängt', 'kruemelig': 'krümelig', 'moeglich': 'möglich',
    'quelle': 'Quelle', 'ruehren': 'rühren', 'uebrigen': 'übrigen',
    'ungefaehrlich': 'ungefährlich', 'voruebergehend': 'vorübergehend',
    'wuerfeln': 'würfeln', 'zaehlen': 'zählen', 'zugehoerigen': 'zugehörigen',
    'zugehoeriges': 'zugehöriges', 'zurueck': 'zurück',
    'zurueckgesetzt': 'zurückgesetzt', 'zuschaetzlich': 'zusätzlich',
    'fuer': 'für',
}

import re

# laengere Schluessel zuerst, damit 'Knoedelhalbmasse' vor 'Knoedel' ersetzt wird
keys = sorted(MAP, key=len, reverse=True)
BOUND = r'[A-Za-z0-9_ÄÖÜäöüß]'
pattern = re.compile(r'(?<!' + BOUND + r')(' + '|'.join(re.escape(k) for k in keys) + r')(?!' + BOUND + r')')

text = []
for p in ['part_a', 'part_b', 'part_c', 'part_d', 'part_e']:
    text.append(TEMP.joinpath(p + '.sql').read_text(encoding='utf-8').rstrip('\n').replace('\r\n', '\n'))

merged = '\n'.join(text) + '\n'
merged = pattern.sub(lambda m: MAP[m.group(1)], merged)

OUT.write_text(merged, encoding='utf-8', newline='\n')
print('written:', OUT, len(merged.splitlines()), 'lines')

# Kontrolle: alles was nach der Ersetzung noch nicht-ASCII ist + verbliebene Transliterationen
leftover = set()
for w in re.findall(r'[A-Za-zÄÖÜäöüß]+', merged):
    if re.search(r'(ae|oe|ue|ss|Ae|Oe|Ue|SS|AE|OE|UE)', w) and w not in (
        'Strasse', 'MENUE', 'VERFUEGBARKEIT', 'ZUGEHOEREN', 'class', 'regclass',
        'VALUES', 'value', 'Caesar', 'Dessert', 'Espresso', 'Kassierer', 'Wasser',
        'Salzwasser', 'Halbmasse', 'Streuen', 'neue', 'passt', 'lassen', 'dass',
        'muss', 'bewusst', 'BEWUSSTE', 'Steuer', 'Steuersatz', 'UmsatzSteuerID',
        'Entlassung', 'EntlassungsDatum', 'Entlassene', 'entlassen', 'entlassenen',
        'entlassener', 'Abgeschlossene', 'Auftauen', 'Passierte', 'Aussage',
        'Auslage', 'Mind', 'Situation', 'Klassik', 'Familien',
    ):
        leftover.add(w)
print('verbliebene Transliterationen:', sorted(leftover))
