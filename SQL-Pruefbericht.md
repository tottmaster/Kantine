# SQL-Prüfbericht – Schema, Regeln und Testbestand

Prüftag: 2026-12-13. Geprüft habe ich die SQL-Dateien des Projekts (`Sql/Kantine_Create_Tables_ohneCheck.sql`,
`Sql/Kantine_Alter_Table.sql`, `Sql/Kantine_Testdaten.sql`) inhaltlich, also nicht nur "läuft es durch", sondern
"ergibt das, was darin steht, fachlich Sinn". **Es wurde nichts geändert** – DDL, Testdaten, Backend und
Oberfläche sind unangetastet. Diese Datei ist ein Vorschlagskatalog.

So bin ich vorgegangen: die Ersatz-Datenbank aus `tools/serve.mjs` (PGlite, meldet sich als PostgreSQL 19) mit dem
eingelesenen Schema und Testbestand, darüber die SQL-Konsole der Weboberfläche (`POST /api/sql`) und ausschließlich
**lesende** Abfragen. Alle Zahlen im Bericht stammen daraus; die Abfragen stehen im Anhang (letzter Abschnitt)
zum Nachbauen.

Der Testbestand zum Zeitpunkt der Prüfung: 23 Angestellte, 9 Abteilungen (davon 5 Filialen, 4 Verwaltungen),
14 Speisen (9 Gerichte, 5 Menüs), 18 Zutaten, 30 Rezeptzeilen, 10 Rechnungen mit 23 Positionen, 14
Speiseplanelemente an 11 verschiedenen Tagen, 23 Angebote, 14 Planfestlegungen, 8 Planzuordnungen, 36
Anwesenheitstage, 7 Abwesenheiten, 7 Zubereitungen, 7 Kategorien, 7 Wochentage, 9 Qualifikationen, 5
MwST-Sätze, 4 Musterspeisepläne.

Regelbestand, wie die Datenbank ihn tatsächlich kennt: 26 Primary Keys, 1 UNIQUE, 31 Foreign Keys, 9 CHECKs,
27 Indexe (die 26 PK-Indexe plus `zubereiten_persnr_key`), 0 Sichten, 0 Identitätsspalten. **Auffällig:** nur 26 PKs bei
27 Tabellen – `Zubereiten` hat keinen. Und jeder Index stammt von einem Schlüssel, kein einziger wurde zusätzlich
angelegt: 11 der 31 Fremdschlüssel haben damit überhaupt keine Indexunterstützung (B8).

Bewertungsschlüssel: **A** = fachlich falsch oder zu eng, behindert korrekte Eingaben · **B** = riskant oder
lückenhaft · **C** = Aufräumen, Komfort, Leistung.

---

## 1 Kurzfazit

Das Modell ist schlank und konsistent umgesetzt: jede ERD-Beziehung ist ein Fremdschlüssel, die Vererbung
(`Speise` → `Gericht`/`Menü`, `Abteilung` → `Filiale`/`Verwaltung`) ist sauber untergebracht, die 9 CHECKs sind
sinnvoll formuliert, und der Testbestand verletzt keine Regel. Was stört, sitzt an wenigen Stellen: die
**Preislogik** (FLOAT, Positionspreis gegen Artikelpreis, redundant gespeicherter Rechnungsbetrag), die
**Wochenplanung** (Kalenderwoche ohne Jahr, kein Bezug zwischen Element und Plan), **`Zubereiten`** (kein
Primary Key, UNIQUE auf der Person) und die **Mengeneinheit** bei den Zutaten. Diese vier Punkte sind A. Dazu
kommen handfeste Kleinigkeiten, die im Testbestand schon sichtbar sind: doppelt vergebene Qualifikationsnamen,
ein fehlender Fremdschlüssel auf `Wochentag`, elf Fremdschlüssel ohne Index und eine VARCHAR(30)-Spalte, die
64-Zeichen-Speisen nicht aufnehmen kann.

---

## 2 B1 (A) · `Zubereiten` hat keinen Primary Key und blockiert die eigene Geschichte

Befund: `CREATE TABLE Zubereiten` hat nur `UNIQUE (PersNr)` – die Tabelle ist die einzige ohne PK.

Beleg: `select ... where not exists (... contype = 'p')` liefert genau `zubereiten`. Im Testbestand stehen
7 Zeilen: 7 Einträge, 7 Personen, 7 Tage.

Wirkung: Wer kocht am 30.11. und am 2.12.? Beides geht nicht, weil pro Person genau eine Zeile existieren darf –
der zweite Versuch scheitert an `zubereiten_persnr_key`. Damit ist die Tabelle kein Kochprotokoll, sondern ein
"wer kocht gerade einmal"-Zustand. Die Oberfläche muss beim Speichern erst die alte Zeile löschen; die Historie
geht dabei verloren (genau so habe ich es im Backend eingebaut, damit Speichern nicht scheitert).

Vorschlag:

```sql
-- Vorschlag, nicht ausgefuehrt
ALTER TABLE Zubereiten ADD PRIMARY KEY (Datum, PersNr);
ALTER TABLE Zubereiten ADD UNIQUE (Datum, SpeisenBezeichnung, PersNr);
```

Wenn gemeint ist "pro Tag kocht höchstens eine Person", reicht `UNIQUE (Datum)` zusätzlich. Wenn eine Person pro
Tag mehrere Speisen zubereiten darf, ist `UNIQUE (PersNr)` in jedem Fall falsch.

## 3 B2 (A) · Ein Gericht kann seinem Modell nach nur ein einziges Mal verkauft werden

Befund: `SPEISE` enthält `Positionsnummer` + `RechnungsNr` und einen Fremdschlüssel darauf. Die Katalogtabelle
`SPEISE` (PK `SpeisenBezeichnung`) hängt also an **einer konkreten Rechnungsposition**.

Beleg: `select speisenbezeichnung, rechnungsnr, positionsnummer, (count an derselben Position) …` – jeder der
14 Katalogsätze zeigt auf genau eine Position, keine Position trägt zwei verschiedene Katalogsätze. Umgekehrt
haben 9 der 23 Rechnungspositionen **keinen** Katalogsatz (`position_ohne_speise = 9`).

Wirkung: Das ist der Kern der Preislogik und er passt nicht: "Bratkartoffeln" steht in Rechnung 9002, Position 1 –
für alle Ewigkeit. Dieselbe Speise ein zweites Mal verkaufen (andere Woche, andere Filiale) ist unmöglich, ohne
den Katalogsatz umzuhängen, und der Katalogsatz verschwindet streng genommen aus dem Sortiment, wenn die
Rechnung gelöscht wird. Die 9 Positionen ohne Speise sind die praktische Folge: da bleibt der Position nur ein
Betrag ohne Artikel.

Vorschlag: Beziehung auslagern, `SPEISE` wird zum reinen Katalog.

```sql
-- Vorschlag, nicht ausgefuehrt
CREATE TABLE POSITION_SPEISE (
  RechnungsNr   INT NOT NULL REFERENCES RECHNUNG(RechnungsNr),
  Positionsnummer INT NOT NULL,
  SpeisenBezeichnung VARCHAR(64) NOT NULL REFERENCES SPEISE(SpeisenBezeichnung),
  Anzahl INT NOT NULL CHECK (Anzahl > 0),
  Einzelpreis NUMERIC(8,2) NOT NULL CHECK (Einzelpreis >= 0),
  PRIMARY KEY (RechnungsNr, Positionsnummer, SpeisenBezeichnung)
);
-- SPEISE verliert Positionsnummer, RechnungsNr und den zugehorigen Fremdschluessel
```

Dazu passend: `RECHNUNGSPOSITION.Bruttopreis` ist im Testbestand immer `Anzahl_Identischer_Speisen ×
SPEISE.Verkaufspreis` (9001/1: 2 × 7,50 = 15,00 · 9003/2: 2 × 9,80 = 19,60). Der eine Preis ist ein
Positionsgesamtbetrag, der andere ein Stückpreis – das steht nirgends da und ist ohne diese Rechnung nicht
erschließbar. Benennung (`PositionsGesamtPreis` / `Stueckpreis`) oder eine generierte Spalte wäre hier klarer.

## 4 B3 (A) · Mengeneinheit fehlt – Rohkostenrechnungen sind um Faktor 1000 falsch

Befund: `BESTEHEN_AUS.Menge_pro_Portion INT` (im Testbestand in Gramm: 100 g Spaghetti, 150 g passierte
Tomaten, bis zu 250 g je Zutat) und `ZUTATEN.Einkaufspreis` ohne Bezugsgröße – im Text steht sie versteckt:
"Spaghetti, **1 kg**" 2,20.

Beleg: naiv zusammengerechnet (`Menge × Einkaufspreis`) ergeben sich absurde Werte, durch 1000 geteilt plausible:

| Gericht | Verkaufspreis | Menge × Preis | /1000 | Zutaten |
| --- | --- | --- | --- | --- |
| Hähnchenbrust mit Reis | 10,90 | 2008,0 | 2,01 | 4 |
| Spaghetti Bolognese | 7,50 | 1669,0 | 1,67 | 5 |
| Caesar-Salat | 6,90 | 734,0 | 0,73 | 3 |

Wirkung: Kalkulation, Kalkulationsaufschlag, Wareneinsatz je Portion – nichts davon ist aus dem Schema
berechenbar, weil erst aus dem Beschreibungstext geraten werden muss, worauf sich der Preis bezieht.

Vorschlag:

```sql
-- Vorschlag, nicht ausgefuehrt
ALTER TABLE ZUTATEN  ADD COLUMN Mengeneinheit VARCHAR(6) NOT NULL DEFAULT 'g';  -- g, ml, Stueck
ALTER TABLE ZUTATEN  ADD COLUMN PreisProEinheit NUMERIC(10,4);                  -- z. B. 0,0022 je g
ALTER TABLE BESTEHEN_AUS ALTER COLUMN Menge_pro_Portion TYPE NUMERIC(8,2);
```

`Menge_pro_Portion INT` macht außerdem "0,5 Stück Zitrone" und "30 ml Sahne" unmöglich; die 30 Rezeptzeilen des
Testbestands kommen zwar mit ganzen Gramm aus, im Betrieb nicht.

## 5 B4 (A) · Wochenplanung: Kalenderwoche ohne Jahr, und kein Bezug Element ↔ Plan

Befund: `ZUGEORDNET` speichert nur `Kalenderwoche INT` mit `CHECK (Kalenderwoche > 0)` – kein Jahr, keine
Obergrenze. `SPEISEPLANELEMENT` hat ein `Datum`, aber keine Kalenderwoche; welches Element zu welchem
Musterspeiseplan gehört, steht an keiner Stelle (nur indirect über die Speisen in `ZUSAMMENGESTELLT_AUS` und
`FESTLEGEN`).

Beleg: `angeboten` × `zugeordnet` für dieselbe Filiale ergibt ein Kreuzprodukt – Filiale 4 hat die Pläne 1, 2, 3
(KW 49, 50, 51) und bekommt Element 1 vom 30.11.2026 (KW 49) zu **allen drei** Plänen zugeordnet. Von den 49
Kombinationen aus angebotener Speise und Plan der betreffenden Filiale sind **20** in diesem Plan gar nicht
festgelegt (`im_plan_geplant = 0`). Die acht Zuordnungen verteilen sich ungleichmäßig: Plan 2 hängt an den
Filialen 4, 7, 8 mit KW 50 und an Filiale 5 mit KW 51 – dieselbe Vorlage, zwei verschiedene Wochen, kein Jahr
dazu. `speiseplanelement` hat denselben Tag mehrfach (30.11.: Elemente 1 und 6 · 02.12.: 3 und 7 · 03.12.: 4 und
8), ohne dass entschieden werden kann, zu welcher Filiale welcher Tag gehört – das löst erst `ANBIETEN`. Vier der
14 Elemente haben an ihrem Datum keinen Koch (Element 2 am 01.12., 5 am 04.12., 13 am 16.12., 14 am 18.12.). Noch
deutlicher: Element 14 am 18.12.2026 hat in `ZUSAMMENGESTELLT_AUS` gar keine Speise und wird auch nirgends
angeboten – ein Planungstag ohne Gericht ist also ohne weiteres möglich, Element 12 trägt dagegen zwei Speisen.

Wirkung: Kein Plan ist jahresfest (KW 5 aus 2026 und KW 5 aus 2027 sind dieselbe Zeile), und die Frage
"Dürfte dieses Gericht heute in dieser Filiale angeboten werden?" lässt sich nicht beantworten, ohne die
Speisenmengen zu vergleichen. `chk_Kalenderwoche` lässt KW 999 zu.

Vorschlag:

```sql
-- Vorschlag, nicht ausgefuehrt
ALTER TABLE ZUGEORDNET ADD COLUMN Jahr INT NOT NULL DEFAULT 2026 CHECK (Jahr BETWEEN 2000 AND 2100);
ALTER TABLE ZUGEORDNET ADD CHECK (Kalenderwoche BETWEEN 1 AND 53);
ALTER TABLE ZUGEORDNET DROP PRIMARY KEY,
  ADD PRIMARY KEY (Musterspeiseplan_ID, Abteilungskennung, Jahr);
ALTER TABLE ZUGEORDNET ADD COLUMN GueltigAb DATE, ADD COLUMN GueltigBis DATE;
```

Zusätzlich eine Sicht, die Angebot gegen Plan und Datum prüft (die zweite Abfrage im Anhang-Abschnitt
"Planungs- und Personendaten"), damit falsche Zuordnungen sichtbar werden, statt sie per Trigger zu erzwingen.

Zwei Details verstärken das: `FESTLEGEN.Wochentag` ist `VARCHAR(10)` **ohne** Fremdschlüssel auf `WOCHENTAG`,
obwohl `ANWESEND_AN.Wochentagname` denselben Bezug per Fremdschlüssel hat – ein Tippfehler ("Montag ") wäre also
erlaubt. Genutzt werden nur Montag bis Freitag; `Samstag` und `Sonntag` haben jeweils 0 Festlegungen und
0 Anwesenheitstage, obwohl beide in `WOCHENTAG` stehen. Und von den vier Musterspeiseplänen hat Plan 4
("Sommerwoche 2027, Vorlage noch nicht eingesetzt") weder eine Festlegung noch eine Zuordnung – die Vorlage wird
also nie scharfgeschaltet, ohne dass das irgendeine Regel anzeigen würde. Beim Rest gilt: an einem Plan-Tag stehen
mehrere Gerichte (Plan 3 legt montags zwei fest), denn der Schlüssel ist `(Musterspeiseplan_ID,
SpeisenBezeichnung)` und nicht `(Plan, Wochentag)`.

## 6 B5 (A) · Fünf Geld-/Satzwerte sind FLOAT

Befund: `mwst.steuersatz`, `rechnung.rechnungsbetrag`, `rechnungsposition.bruttopreis`, `speise.verkaufspreis`,
`zutaten.einkaufspreis` sind `double precision`.

Beleg: `sum(bruttopreis)` über die Positionen von 9003 liefert `59.300000000000004`, über 9005
`46.199999999999996`; als `numeric(10,2)` addiert stehen dort saubere `59.30` und `46.20`. Genau zwei der zehn
Rechnungen im Testbestand sind davon betroffen, und `round(double precision, int)` gibt es in PostgreSQL nicht –
die Kalkulationsabfragen brauchen deshalb überall eine `::numeric`-Notbremse.

Wirkung: Der gespeicherte `Rechnungsbetrag` weicht bei 9003 und 9005 um `7,1e-15` von der Positionssumme ab.
Rechnerisch harmlos, aber die Datenbank kann nicht mehr entscheiden, ab welcher Abweichung ein Erfassungsfehler
vorliegt: ein echter Fehler von 0,05 € und ein Rundungsrest unterscheiden sich in FLOAT nicht sauber. Für das
Schulungsprojekt mag das trivial wirken, für "stimmt die Abrechnung?" ist es der entscheidende Punkt.

Derselbe Effekt taucht überall sonst auf, wo addiert wird: `sum(verkaufspreis)` über die Bestandteile von
*Sondermenü Feiertag* ergibt `15.100000000000001`, über *Vegetarisches Menü* `9.600000000000001`. Jede Auswertung,
die Preise aufsummiert, muss deshalb typsicher casten.

Vorschlag: alle fünf auf `NUMERIC(10,2)` (Satz: `NUMERIC(5,2)`) und die CHECKs nachziehen
(`Verkaufspreis > 0`, `Bruttopreis >= 0`, `Rechnungsbetrag >= 0`, `Steuersatz BETWEEN 0 AND 100`).

## 7 B6 (B) · `Rechnungsbetrag` ist eine zweite Wahrheit

Befund: Der Gesamtbetrag wird gespeichert und ist zugleich die Summe der Positionsbruttopreise.

Beleg: Alle zehn Rechnungen stimmen auf den Cent mit der Summe ihrer Positionen überein (`0` Abweichungen über
0,005) – die Redundanz ist also bislang gut gepflegt. Was bleibt, sind die zwei FLOAT-Restgrößen aus B5
(9003, 9005). Zusätzlich ist `RECHNUNG.Ort` redundant zu `FILIALE.Ort` – in allen 10 Rechnungen identisch,
aber ohne jede Regel frei änderbar. Immerhin zeigt `rechnung.abteilungskennung` per Fremdschlüssel direkt auf
`FILIALE`, nicht auf `ABTEILUNG`, sodass Rechnungen auf einer Verwaltung ausgeschlossen sind (0 Treffer).

Wirkung: Wer eine Position nachträgt, muss den Kopf mitpflegen; die Oberfläche macht das nicht automatisch
(sie prüft nur die Regeln der Datenbank). Redundante Felder ohne Regel sind der Klassiker für schleichende
Unstimmigkeiten.

Vorschlag:

```sql
-- Vorschlag, nicht ausgefuehrt
ALTER TABLE RECHNUNG DROP COLUMN Rechnungsbetrag;   -- oder:
-- ALTER TABLE RECHNUNG ADD COLUMN Rechnungsbetrag NUMERIC(10,2)
--   GENERATED ALWAYS AS (coalesce((SELECT ...), 0)) STORED  -- geht so nicht, deshalb Sicht:
CREATE VIEW v_rechnungsstand AS
  SELECT r.rechnungsnr, r.datum, f.ort AS ort, m.steuersatz,
         coalesce(sum(p.bruttopreis), 0) AS summe_positionen,
         r.rechnungsbetrag, r.rechnungsbetrag - coalesce(sum(p.bruttopreis), 0) AS abweichung
  FROM rechnung r
  JOIN rechnungsposition p ON p.rechnungsnr = r.rechnungsnr
  LEFT JOIN filiale f ON f.abteilungskennung = r.abteilungskennung
  LEFT JOIN mwst m ON m.mwst_id = r.mwst_id
  GROUP BY 1, 2, 3, 4, 6;
```

## 8 B7 (B) · Rechnungsdatum gegen MwST-Gültigkeit: keine Prüfung, überlappende Zeiträume

Befund: `MWST` hat `Startdatum`/`Enddatum`, aber nichts prüft, ob der gewählte Steuersatz am Rechnungsdatum
überhaupt gültig war, und nichts verhindert überlappende Zeiträume.

Beleg: `mwst` 3 (19 %) und 4 (7 %) beginnen beide am 2021-01-01 mit `Enddatum = NULL`, mwst 5 beginnt
2027-01-01. Die Überlappungsabfrage im Anhang liefert **drei Paare** (3–4, 3–5, 4–5). Die Abfrage
"Rechnungsdatum außerhalb des Satzzeitraums" liefert trotzdem keine Zeile, weil alle drei Sätze grenzenlos gültig
sind – die Antwort "7 % war am 30.11.2026 korrekt" kann die Datenbank nicht geben, sie kann nur sagen, dass der
gewählte Satz zu dem Datum *irgendwie* passt.

Wirkung: Zwei offene Zeiträume mit unterschiedlichen Sätzen nebeneinander ist genau der Fall, den man in einer
Küche braucht (19 % auf den Verzehr außer Haus, 7 % in der Kantine). Welche Nummer dann auf der Rechnung
steht, entscheidet allein der Fremdschlüssel auf `MwST_ID`, nicht das Datum – und ein Tippfehler bei der
Nummer bleibt ungeprüft.

Vorschlag: Sicht für den jeweils gültigen Satz (`STEUERSATZ_Am(Datum)`-Funktion oder Sicht mit
`NOT EXISTS`-Bedingung) und eine Eindeutigkeitsregel gegen überlappende Zeiträume:

```sql
-- Vorschlag, nicht ausgefuehrt (braucht btree_gist)
CREATE EXTENSION IF NOT EXISTS btree_gist;
ALTER TABLE MWST ADD CONSTRAINT excl_mwst_zeitraum
  EXCLUDE USING gist (daterange(Startdatum, coalesce(Enddatum, '9999-12-31'), '[]') WITH &&);
```

## 9 B8 (B) · Fremdschlüssel ohne Index, Suche ohne Index

Befund: 11 Fremdschlüsselspalten haben keinen Index, und es gibt überhaupt nur die 27 PK-/UNIQUE-Indexe.

Beleg (Auswahl aus `pg_constraint`, contype='f', ohne zugehörigen Index):
`angestellte.abteilungskennung`, `abteilung.persnr`, `abteilung.umsatzsteuerid`, `verwaltung.funktionsnr`,
`rechnung.abteilungskennung`, `rechnung.mwst_id`, `speise(positionsnummer, rechnungsnr)`,
`verfuegbarkeit.persnr`, `gericht.kategoriename`, `qualifikation.persnr`, `zubereiten.speisenbezeichnung`.

Wirkung: Jedes "Löschen?" prüft die Datenbank auf der Kinderseite per Sequenz-Scan, und jede
`ORDER BY`/Kindabfrage der Oberfläche läuft unindexiert. Bei 300 Zeilen spürt das niemand – aber es ist die
Stelle, an der das Schema später teuer wird. Zusätzlich sucht die Oberfläche mit `LIKE '%…%'` über alle Spalten,
wofür ein normaler BTree-Index ohnehin nicht hilft.

Vorschlag:

```sql
-- Vorschlag, gefahrlos ausfuehrbar
CREATE INDEX ix_angestellte_abteilung   ON angestellte (abteilungskennung);
CREATE INDEX ix_verfuegbarkeit_persnr   ON verfuegbarkeit (persnr);
CREATE INDEX ix_qualifikation_persnr    ON qualifikation (persnr);
CREATE INDEX ix_gericht_kategorie       ON gericht (kategoriename);
CREATE INDEX ix_rechnung_abteilung      ON rechnung (abteilungskennung);
CREATE INDEX ix_rechnung_mwst           ON rechnung (mwst_id);
CREATE INDEX ix_zubereiten_speise       ON zubereiten (speisenbezeichnung);
CREATE INDEX ix_zubereiten_datum        ON zubereiten (datum);
-- erst bei groesseren Bestaenden:
-- CREATE EXTENSION pg_trgm;
-- CREATE INDEX ix_suche_speise ON speise USING gin (speisenbezeichnung gin_trgm_ops);
```

## 10 B9 (B) · `ON DELETE` nirgends festgelegt

Befund: alle 31 Fremdschlüssel haben `confdeltype = 'a'` (NO ACTION), auch die Vererbungsbezieungen
`Menü→Speise`, `Gericht→Speise`, `Filiale→Abteilung`, `Verwaltung→Abteilung` und
`Rechnungsposition→Rechnung`.

Wirkung: Eine Speise löschen heißt erst `ZUSAMMENGESTELLT_AUS`, `BESTEHEN_AUS`, `MENUE`/`GERICHT`,
`ZUBEREITEN` aufräumen – in dieser Reihenfolge, sonst Fehler 23503. Genau dieses Ablaufen hat die Oberfläche
in den Hinweisen (`_SQLSTATE_TEXTE` in `webapp/store.py`) und im Kinderblock der Detailmaske abgebildet, damit
Benutzerinnen und Benutzer nicht raten müssen. Aber es
ist Arbeit, die das Schema selbst erledigen könnte.

Vorschlag: bei Vererbung `ON DELETE CASCADE` (ein Menü *ist* eine Speise, ohne Oberklasse gibt es es nicht),
bei `RECHNUNGSPOSITION → RECHNUNG` ebenfalls, bei allem mit Aussagekraft (`angeboten`, `zubereiten`,
`bestehen_aus`) besser bewusst `ON DELETE RESTRICT`, damit niemand versehentlich Historie löscht.

## 11 B10 (B) · `VERFUEGBARKEIT.Plan_ID` ist ein Schlüssel ohne Bedeutung

Befund: Primary Key der Abwesenheitstabelle ist `Plan_ID`, der Name verspricht einen Speiseplan, ein
Fremdschlüssel fehlt völlig; `PersNr NOT NULL` ist bloß Fremdschlüssel auf `ANGESTELLTE`.

Beleg: die `Plan_ID`-Werte im Testbestand sind 4001…4007, die `Element_ID` der Speiseplanelemente 1…14 –
kein Wert deckt sich (`element_gleicher_nr = 0` in allen Zeilen). Eine Person kann mehrere Abwesenheiten
bekommen (aktuell je eine), aber es gibt keine Regel wie `UNIQUE (PersNr, StartAbwesend)`, also auch kein
Schutz gegen Doppelanlagen für denselben Zeitraum.

Wirkung: Beim Bearbeiten weiß niemand, was `Plan_ID` bedeuten soll – die Oberfläche zeigt ihn als
Schlüsselzeile an, und neue Zeilen brauchen eine manuell gewählte Nummer. Zwei Abwesenheiten derselben Person
für dieselbe Woche sind möglich und fallen nicht auf.

Vorschlag:

```sql
-- Vorschlag, nicht ausgefuehrt
ALTER TABLE VERFUEGBARKEIT ADD COLUMN Abwesenheit_ID INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY;
ALTER TABLE VERFUEGBARKEIT DROP CONSTRAINT verfuegbarkeit_pkey;   -- Plan_ID war der PK
ALTER TABLE VERFUEGBARKEIT ADD UNIQUE (PersNr, StartAbwesend);
ALTER TABLE VERFUEGBARKEIT ADD CHECK (EndeAbwesend IS NULL OR EndeAbwesend >= StartAbwesend); -- existiert schon
```

Falls `Plan_ID` wirklich eine geplante Vertretung meinen sollte: Fremdschlüssel auf `SPEISEPLANELEMENT`
und Umbenennung in `VertretungFuerElement`.

## 12 B11 (B) · Qualifikation verwechselt Urkunde und Art

Befund: `QUALIFIKATION` hat `PRIMARY KEY (ZertifikatsNr)` und genau eine `PersNr`. Die *Art* steht im Feld
`Name`, die *Urkundennummer* ist der Schlüssel.

Beleg: gleichnamige Qualifikationen mit verschiedenen Nummern kommen im Testbestand schon vor –
`Kassierer` (Nummern 30004 und 30009, Personen 1010 und 1018) und `Koch` (Nummern 30001 und 30008, Personen 1004
und 1013). Es sind also vier Urkunden für zwei Arten, nicht zwei Personen mit derselben Urkunde.

Wirkung: "Welche Personen haben eine Kochausbildung?" geht nur über `WHERE lower(name) = …`, also über
Textvergleich. Eine Urkunde, die zwei Personen haben, gibt es nicht; eine Urkunde, die ihre Person wechselt,
ebenso nicht; ein Verfallsdatum fehlt.

Vorschlag: zweiteilig machen, mit Gültigkeit:

```sql
-- Vorschlag, nicht ausgefuehrt
CREATE TABLE QUALIFIKATIONSTYP (QualifikationNr INT PRIMARY KEY, Name VARCHAR(30) UNIQUE,
                                Beschreibung VARCHAR(256) NOT NULL);
CREATE TABLE IM_BESITZ (ZertifikatsNr INT PRIMARY KEY, PersNr INT NOT NULL REFERENCES ANGESTELLTE(PersNr),
                        QualifikationNr INT NOT NULL REFERENCES QUALIFIKATIONSTYP(QualifikationNr),
                        GueltigBis DATE);
```

## 13 B12 (B) · Jede Abteilung braucht sofort ihre Leitung (Huhn-und-Ei)

Befund: `ABTEILUNG.PersNr NOT NULL` mit Fremdschlüssel auf `ANGESTELLTE`, und `ANGESTELLTE.Abteilungskennung
NOT NULL` mit Fremdschlüssel auf `ABTEILUNG`. Zusätzlich ist die Leitung zeitlich nicht erfasst.

Beleg: `Kantine_Create_Tables_ohneCheck.sql` Zeile 32 setzt den zweiten Fremdschlüssel erst per `ALTER TABLE`;
`Sql/Kantine_Testdaten.sql` muss die Fremdschlüsselregel auf `DEFERRABLE INITIALLY DEFERRED` umstellen, sonst ist
überhaupt kein Einspielen möglich. Die Abfrage "Leitung arbeitet in anderer Abteilung" liefert keine Zeile – die
Testdaten halten sich daran, aber erzwungen wird es nirgends.

Wirkung: Eine neue Abteilung kann nicht angelegt werden, bevor ihre Leitung nicht schon als Angestellter
existiert – und die nicht, bevor die Abteilung existiert. Außerdem steht an der Abteilung nur die *aktuelle*
Leitung: wer die Abteilung 2023 geleitet hat, ist nicht mehr rekonstruierbar, sobald `PersNr` überschrieben wird.

Vorschlag: `PersNr` in `ABTEILUNG` NULLBAR machen (Leitung später nachtragen) oder, saubere Lösung, Leitung als
eigene Zeittabelle:

```sql
-- Vorschlag, nicht ausgefuehrt
CREATE TABLE AbteilungsLeitung (
  Abteilungskennung INT NOT NULL REFERENCES ABTEILUNG(Abteilungskennung),
  PersNr INT NOT NULL REFERENCES ANGESTELLTE(PersNr),
  Von DATE NOT NULL, Bis DATE,
  PRIMARY KEY (Abteilungskennung, Von)
);
```

Eine Sicht, die die Leitung auf ein Datum zieht, ersetzt dann die Spalte `ABTEILUNG.PersNr`.

## 14 B13 (B) · Natürliche Schlüssel dürfen sich doppeln

Befund: außer den Primary Keys existiert nur eine UNIQUE-Regel (`zubereiten.persnr`).

Beleg: Duplikate gibt es heute nur an einer Stelle, und zwar genau dort, wo der Name frei getippt wird:
`Qualifikation.Name` ist zweimal doppelt vergeben (`Kassierer` mit den Nummern 30004 und 30009, `Koch` mit 30001
und 30008). Dagegen sind `Abteilungsname`, `Beschreibungstext` (Zutaten) und `KategorieName` einmalig – verhindert
wird eine Doppelanlage nirgends. Bei `Kategorie`, `Wochentag` und `Musterspeiseplan` ist der Name bzw. die ID
zugleich Schlüssel, dort ist die Gefahr am größten, weil frei getippt wird ("Suppe" und "suppe " sind zwei
Kategorien). Umsatzsteuer-IDs dürfen sich dagegen bewusst teilen: 9 Abteilungen gehören zu 3 Betreibern
(`DE278451392` für 6, `DE881203476` für 2, `DE555019823` für 1), der Fremdschlüssel zeigt auf `KANTINENBETREIBER`.

Vorschlag: dort UNIQUE setzen, wo der Name die Bedeutung trägt, und Groß-/Kleinschreibung normalisieren:

```sql
-- Vorschlag, nicht ausgefuehrt
ALTER TABLE ABTEILUNG  ADD UNIQUE (Abteilungsname);
ALTER TABLE ZUTATEN    ADD UNIQUE (Beschreibungstext);
ALTER TABLE KATEGORIE  ADD UNIQUE (lower(KategorieName));   -- Ausdruck, keine einfache Spalte
ALTER TABLE MUSTERSPEISEPLAN ADD UNIQUE (MuSPBeschreibung);
```

## 15 B14 (B) · `BESTEHEN_AUS.SpeisenBezeichnung` ist nur 30 Zeichen lang

Befund: in `SPEISE`, `GERICHT`, `MENUE`, `FESTLEGEN`, `ZUBEREITEN`, `ZUSAMMENGESTELLT_AUS` heißt die Spalte
`VARCHAR(64)`, in `BESTEHEN_AUS` `VARCHAR(30)`.

Beleg: `information_schema.columns` nach Spaltenname gruppiert – 30 gegen 64. Der längste Name im Testbestand
ist "Gemüsecurry mit Kokosmilch" mit 26 Zeichen, also knapp unter der Grenze.

Wirkung: Sobald ein Gericht einen Namen ab 31 Zeichen bekommt, lassen sich seine Zutaten nicht mehr speichern –
Fehler 22001 an einer Stelle, an der niemand ihn erwartet. Genau diese Art von stiller Asymmetrik steckt meist in
aus ERD-Werkzeugen exportierter DDL.

Vorschlag: `ALTER TABLE BESTEHEN_AUS ALTER COLUMN SpeisenBezeichnung TYPE VARCHAR(64);`

## 16 B15 (B) · `Zubereitungszeit` als Freitext, Einkaufspreis optional

Befund: `ZUTATEN.Zubereitungszeit VARCHAR(30) NOT NULL` und `GERICHT.ZubereitungsZeit VARCHAR(30) NOT NULL`;
`chk_Einkaufspreis CHECK (Einkaufspreis >= 0)` lässt NULL ungeprüft durch.

Beleg: Werte wie "1 Minute", "20 Minuten"; Zutat 9 ("Hauseigene Gewürzmischung, 100 g") hat
`einkaufspreis = NULL`.

Wirkung: Welche Zutat braucht am längsten, wann muss um 10:30 Uhr angefangen werden, damit um 12:00 das
Essen steht – alles nicht berechenbar, weil "20 Minuten" Text ist. Und eine Zutat ohne Preis macht jede
Kalkulation (siehe B3) unauffällig falsch: die Summe lässt NULL einfach weg.

Vorschlag: `Minuten INT CHECK (Minuten >= 0)` (oder `INTERVAL`), und
`CHECK (Einkaufspreis IS NOT NULL AND Einkaufspreis >= 0)` beziehungsweise eine Kalkulations-Regel, die
fehlende Preise anzeigt statt zu verschlucken.

## 17 B16 (C) · Rechtschreibung und Bezeichner

Befund: `KategrieBeschreibung` (in `KATEGORIE`) und `AbwesnheitsGrund` (in `VERFUEGBARKEIT`) sind vertippt;
`Zubereiten` ist in der DDL gemischt geschrieben, alles andere groß.

Beleg: `pg_get_constraintdef` und die Spaltennamen der Datenbank zeigen durchgehend Kleinschreibung –
PostgreSQL wandelt unzitierte Namen um, `Zubereiten` wird zu `zubereiten`. Alle Handabfragen müssen deshalb
kleingeschrieben oder durchgehend zitiert werden (davon lebt `tools/check.py`).

Wirkung: In der Oberfläche stehen die Tippfehler als Feldbezeichnungen ("KategrieBeschreibung"), und jede
per Hand getippte Abfrage scheitert an der Groß-/Kleinschreibung, wenn sie die DDL-Kaschierung nachahmt.

Vorschlag: nur nach Abstimmung, weil ERD-Diagramm, Glossar und die Labels der Oberfläche davon abhängen. Wenn
überhaupt, dann in einem Rutsch: `ALTER TABLE KATEGORIE RENAME COLUMN KategrieBeschreibung TO
KategorieBeschreibung;` und danach die Labels in `webapp/static/data.js` nachziehen. Für die Kaschierung wäre
die konsistenteste Regel "in der DDL durchgehend kleingeschrieben, ohne Anführungszeichen".

## 18 B17 (C) · Menüs können keine Zutaten haben

Befund: `BESTEHEN_AUS.SpeisenBezeichnung` zeigt per Fremdschlüssel auf `GERICHT`, nicht auf `SPEISE`.

Wirkung: Ein Menü hat nur untergeordnete Gerichte (`ZUGEHOEREN`), nie eigene Zutaten – fachlich richtig, solange
Menüs immer Summen ihrer Gerichte sind. Sobald aber ein "Sondermenü Feiertag" ohne Unterpunkte, aber mit Rezept
gedacht wird (der Testbestand hat fünf Speisen, die nie angeboten werden, und Sondermenüs genau dafür), geht es
nicht. Die Oberfläche kann das auch nicht anzeigen: `besteht_aus`-Kinder erscheinen nur bei Gerichten.

Vorschlag: Fremdschlüssel auf `SPEISE(SpeisenBezeichnung)` lockern und per CHECK/Sicht regeln, dass Menüs ihre
Bestandteile in `ZUGEHOEREN` haben – oder bewusst so lassen und im Glossar festhalten.

Passend dazu fehlt jede Aussage darüber, was ein Menüpreis wert sein darf: *Familienmenü* kostet 16,80 bei
18,20 € Summe seiner drei Gerichte, *Menü Klassik* 13,90 bei 14,40 €, *Menü Asia* 12,90 bei 14,30 € – drei Menüs
sind also billiger als ihre Bestandteile. *Sondermenü Feiertag* kostet 18,50 für zwei Gerichte zu zusammen 15,10 €,
*Vegetarisches Menü* 11,50 für 9,60 €. Weder die DDL noch ein CHECK noch die Oberfläche sagen, ob ein Menüpreis
über der Summe seiner Gerichte liegen darf oder nicht.

## 19 B18 (C) · Keine Sichten, alle Antworten stecken in der Anwendung

Befund: die Datenbank enthält keine einzige Sicht; Speisekarte, Wochenplan, Abrechnung und Personalübersicht
stehen als SQL-Schnipsel in `webapp/store.py` (Vorlagen `speisekarte`, `abrechnung`, `plan`, `personal`,
`lucken`, `regeln`).

Wirkung: Für Datenbankmenschen (Dozent, nächste Gruppe, SQL-Kurs) ist nichts nachnutzbar; wer mit `psql`
arbeitet, fängt wieder bei Null an. Zugleich sind die Vorlagen bereits gut geschrieben und getestet – sie fehlen
nur dort, wo sie hingehören.

Vorschlag: eine Datei `Sql/Kantine_Sichten.sql` mit genau diesen Abfragen als Sichten
(`v_speisekarte`, `v_wochenplan`, `v_abrechnung`, `v_personal`, `v_lücken`), in `db-einrichten.sh` nach der DDL
einspielen. Damit wäre auch B6 erledigt, ohne `Rechnungsbetrag` anzufassen.

## 20 B19 (C) · Keine Identitätskolonnen, alle Nummern per Hand

Befund: alle `INT`-Schlüssel sind einfache Zahlen ohne `SERIAL`/`IDENTITY`.

Wirkung: Die Oberfläche schlägt `max + 1` vor, zwei gleichzeitige Bearbeiter erzeugen Kollisionen (23505), und
im Testbestand liegen die ID-Bereiche künstlich getrennt (PersNr 1001…, Rechnungen 9001…, Zertifikate 30001…,
Plan_ID 4001…), was das Anlegen neuer Zeilen unnötig unübersichtlich macht.

Vorschlag: `GENERATED ALWAYS AS IDENTITY` für `PersNr`, `RechnungsNr`, `Zutaten_ID`, `Element_ID`,
`Musterspeiseplan_ID`, `ZertifikatsNr`, `FunktionsNr`, `Abteilungskennung`. Der Testbestand bleibt erhalten,
die Sequenzen werden mit `setval` hinter die letzten Werte gesetzt.

## 21 B20 (C) · DDL ist nicht wiederholbar ausführbar, Testdaten schon

Befund: `Sql/Kantine_Testdaten.sql` ist idempotent (eigener `DO`-Block mit `TRUNCATE … CASCADE`), die DDL-Dateien
nicht – kein `DROP TABLE`, kein `IF NOT EXISTS`, kein Umschalten der Zirkularität.

Wirkung: Ein zweiter Lauf von `Kantine_Create_Tables_ohneCheck.sql` bricht mit "relation already exists" ab;
`db-einrichten.sh` fängt das über `--neu` ab, aber "mal eben nachlegen" geht nicht.

Vorschlag: entweder eine Datei `Sql/Kantine_Create_Tables_if_not_exists.sql` oder in `db-einrichten.sh` die
Reihenfolge `DROP … CASCADE` voranstellen (mit `--neu` ist das bereits der Fall). Ein Hinweis in der DDL selbst,
dass sie nur auf eine leere Datenbank gehört, wäre der billigste Ersatz.

## 22 Fragen, die das Projekt erst beantworten muss

Bevor aus den Vorschlägen Änderungen werden, gehören diese Punkte fachlich entschieden – sie sind der Grund,
warum ich nichts umgesetzt habe:

1. **Ist `Zubereiten` ein Protokoll oder ein Zustand?** Protokoll → PRIMARY KEY `(Datum, PersNr)`. Zustand →
   dann wenigstens `(Datum)` eindeutig und der Tabellenname sollte `Kuechenchef_Am_Tag` o. ä. heißen.
2. **Darf dieselbe Speise mehrfach verkauft werden?** Wenn ja (Kantine doch wohl), ist B2 die wichtigste
   Änderung im ganzen Schema. Wenn nein, muss die DDL erklären, warum der Katalog an einer Rechnung hängt.
3. **Worauf bezieht sich `Einkaufspreis`?** Kilogramm, Stück, Gebinde? Ohne diese Antwort ist jede
   Kostenrechnung geraten (B3).
4. **Gehört zu einem Speiseplanelement ein Plan und eine Filiale?** Dann fehlt die Verknüpfung (B4) – oder ist
   das bewusst `ANBIETEN` überlassen?
5. **Was soll `Plan_ID` in `VERFUEGBARKEIT` bedeuten?** Name, Schlüssel und fehlender Fremdschlüssel passen
   nicht zusammen (B10).
6. **Soll eine Abteilung ohne Leitung existieren dürfen?** Und soll die Leitung historisch werden (B12)?
7. **Dürfen zwei Personen dieselbe Urkundennummer haben?** Nein, aber können zwei dieselbe Qualifikationsart
   haben? Dann ist B11 fällig.
8. **Sind Tippfehler in Spaltenname Teil der Abgabe?** `KategrieBeschreibung` und `AbwesnheitsGrund` stehen im
   ERD und damit vermutlich in der Bewertung (B16).
9. **Was gilt für den Menüpreis?** Darf ein Menü teurer sein als die Summe seiner Gerichte (im Testbestand sind
   zwei von fünf Menüs teurer, drei billiger), und wer kalkuliert den Preis – aus den Gerichten oder frei?
10. **Arbeitet die Kantine nur von Montag bis Freitag?** Der Testbestand plant ausschließlich Mo–Fr, obwohl
   `WOCHENTAG` sieben Tage enthält und `ANWESEND_AN` samstags keine Anwesenheit kennt. Wenn geschlossen ist, sollte `WOCHENTAG` das
    auch hergeben (Spalte `Geoeffnet` o. ä.), wenn nicht, fehlt die Wochenendplanung.
11. **Gehört zu einem Speisetag mehr als ein Gericht?** 14 Einträge in `ZUSAMMENGESTELLT_AUS` verteilen sich auf
    13 der 14 Planelemente: Element 12 trägt zwei Speisen (Kartoffel-Gemüse-Eintopf + Rote-Linsensuppe), Element 14
    vom 18.12.2026 keine einzige. Vorspeise, Hauptgang und Dessert an einem Tag wären modellierbar, ein Element
    ohne Speise ist aber ebenso erlaubt – beides wird nirgends geprüft.

## 23 Reihenfolge, falls etwas daraus umgesetzt wird

| Schritt | Grund | Risiko |
| --- | --- | --- |
| Indexe aus B8 anlegen | bringt sofort saubere Fremdschlüsselprüfungen, ändert keine Werte | ohne |
| Sicht `v_abrechnung` u. a. anlegen (B18) | macht B6 sichtbar, ohne Daten anzufassen | ohne |
| `BESTEHEN_AUS.Speisenbezeichnung` auf 64 Zeichen (B14) | behebt eine stille Falle | ohne |
| CHECKs ergänzen (Preise > 0, KW 1..53, Menge > 0) | findet reale Lücken (B5, B4) | Daten prüfen vorher |
| Geld auf `NUMERIC(10,2)` (B5) | Rundungsthema endlich los | Typänderung, Testdaten neu einspielen |
| `Zubereiten`-Schlüssel (B1) | Chronik möglich | Oberfläche/Backend anpassen |
| Rechnungsposition ↔ Speise entwirren (B2) | fachlich die größte Verbesserung | eigenes Migrationsskript nötig |
| Wochenplanung mit Jahr (B4) | Pläne werden jahresfest | bestehende Zuordnungen per Hand setzen |
| Umbenennungen (B16) | nur nach Abstimmung | ERD, Glossar, Labels, alle Abfragen |

Für jeden Schritt gilt: erst Prüfabfrage aus Abschnitt 25 laufen lassen, dann ändern, dann
`python tools/check.py 1` (oder `123`), dann `node tools/smoke.mjs`. Beides meldet "Probleme: keine", wenn
nichts kaputt ist. Die Backend-Hinweise in `webapp/store.py` (`_CHK_TEXTE`) brauchen bei neuen CHECKs jeweils
einen deutschen Fachtext, sonst zeigt die Oberfläche nur die Rohechnung der Datenbank.

## 24 Was ausdrücklich unverändert geblieben ist

DDL-Dateien, `Sql/Kantine_Testdaten.sql`, `webapp/`, `deploy/`, `tools/` – keine Zeile bearbeitet. Auch die
Datenbank der Prüfumgebung (`tools/.pglite-daten`) hat nur lesende Abfragen gesehen; die Testdaten dort
entsprechen dem Stand des letzten `Sql/Kantine_Testdaten.sql`-Laufs (nachgeprüft an den Zeilenzahlen aller
27 Tabellen). Einzige Ausnahmen in diesem Projekt: diese Datei selbst und ein Hinweis im README, dass es sie gibt.
Alle SQL-Schnipsel hier sind unausgeführt – kein `CREATE`, kein `ALTER`, kein `INSERT` ist gelaufen.

## 25 Anhang: die Prüfabfragen

Alle Abfragen sind lesend und können direkt in der SQL-Konsole der Oberfläche laufen. PostgreSQL hat die
Namen der DDL in Kleinschreibung umgewandelt, deshalb hier durchgehend kleingeschrieben.

**Regelbestand und Indexlücken**

```sql
select case contype when 'p' then 'PK' when 'u' then 'UNIQUE' when 'f' then 'FK'
                    when 'c' then 'CHECK' else contype::text end as art, count(*)
from pg_constraint
where connamespace = (select oid from pg_namespace where nspname = 'public')
group by 1;

select conname as regel, pg_get_constraintdef(oid) as definition, confdeltype as loeschverhalten
from pg_constraint
where connamespace = (select oid from pg_namespace where nspname = 'public') and contype = 'f'
order by 1;

select c.conrelid::regclass as tabelle,
       (select string_agg(att.attname, ', ' order by k.ord)
          from unnest(c.conkey) with ordinality k(col, ord)
          join pg_attribute att on att.attrelid = c.conrelid and att.attnum = k.col) as spalten,
       conname as regel
from pg_constraint c
where c.contype = 'f'
  and c.connamespace = (select oid from pg_namespace where nspname = 'public')
  and not exists (select 1 from pg_index i
                  where i.indrelid = c.conrelid and i.indkey::int[] @> c.conkey::int[])
order by 1;

select relname as tabelle from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r'
  and not exists (select 1 from pg_constraint k where k.conrelid = c.oid and k.contype = 'p');

select table_name as tabelle, column_name as spalte, data_type as typ
from information_schema.columns
where table_schema = 'public' and data_type in ('double precision','real') order by 1, 2;

select table_name as tabelle, character_maximum_length as laenge
from information_schema.columns
where table_schema = 'public' and column_name = 'speisenbezeichnung' order by laenge nulls last, 1;
```

**Preise, Rechnungen, MwST**

```sql
select p.rechnungsnr as rechnung, p.positionsnummer as position,
       p.anzahl_identischer_speisen as anzahl, p.bruttopreis als brutto,
       count(s.speisenbezeichnung) as speisen_gezaehlt,
       coalesce(sum(s.verkaufspreis), 0) as summe_verkaufspreis
from rechnungsposition p
left join speise s on s.positionsnummer = p.positionsnummer and s.rechnungsnr = p.rechnungsnr
group by 1, 2, 3, 4 order by 1, 2;

select r.rechnungsnr as rechnung, r.rechnungsbetrag as gespeichert,
       sum(p.bruttopreis) as summe_positionen,
       r.ort as ort_in_rechnung, f.ort as ort_in_filiale, m.steuersatz
from rechnung r
join rechnungsposition p on p.rechnungsnr = r.rechnungsnr
left join filiale f on f.abteilungskennung = r.abteilungskennung
left join mwst m on m.mwst_id = r.mwst_id
group by 1, 2, 4, 5, 6 order by 1;

select a.mwst_id as satz_a, a.steuersatz as satz_a_wert, a.startdatum, a.enddatum,
       b.mwst_id as satz_b, b.startdatum as start_b
from mwst a join mwst b on a.mwst_id < b.mwst_id
where a.startdatum <= coalesce(a.enddatum, b.startdatum)
  and b.startdatum <= coalesce(a.enddatum, b.startdatum)
order by 1, 2;

-- Rohkosten: zeigt das Einheitenproblem (rechte Spalte ist die plausibile)
select g.speisenbezeichnung as gericht, sp.verkaufspreis als verkaufspreis,
       sum(b.menge_pro_portion * z.einkaufspreis) als einfach_gerechnet,
       round((sum(b.menge_pro_portion * z.einkaufspreis) / 1000)::numeric, 2) als durch_1000
from gericht g
join speise sp on sp.speisenbezeichnung = g.speisenbezeichnung
left join bestehen_aus b on b.speisenbezeichnung = g.speisenbezeichnung
left join zutaten z on z.zutaten_id = b.zutaten_id
group by 1, 2 order by 4 desc nulls last;
```

**Planungs- und Personendaten**

```sql
select an.element_id as element, an.abteilungskennung as filiale, se.datum,
       extract(week from se.datum) as kw_des_datums,
       z.musterspeiseplan_id as musp, z.kalenderwoche as kw_zugeordnet
from anbieten an
join speiseplanelement se on se.element_id = an.element_id
left join zugeordnet z on z.abteilungskennung = an.abteilungskennung
order by 1, 2;

select za.element_id as element, za.speisenbezeichnung as speise,
       an.abteilungskennung as filiale, z.musterspeiseplan_id as musp,
       (select count(*) from festlegen f
         where f.musterspeiseplan_id = z.musterspeiseplan_id
           and f.speisenbezeichnung = za.speisenbezeichnung) as im_plan_geplant
from zusammengestellt_aus za
join anbieten an on an.element_id = za.element_id
left join zugeordnet z on z.abteilungskennung = an.abteilungskennung
order by 1, 2;

select z.datum, z.persnr,
       case extract(isodow from z.datum)
         when 1 then 'Montag' when 2 then 'Dienstag' when 3 then 'Mittwoch'
         when 4 then 'Donnerstag' when 5 then 'Freitag' when 6 then 'Sonnabend'
         when 7 then 'Sonntag' end as wochentag
from zubereiten z
where not exists (
  select 1 from anwesend_an aa
  where aa.persnr = z.persnr
    and aa.wochentagname = case extract(isodow from z.datum)
         when 1 then 'Montag' when 2 then 'Dienstag' when 3 then 'Mittwoch'
         when 4 then 'Donnerstag' when 5 then 'Freitag' when 6 then 'Sonnabend'
         when 7 then 'Sonntag' end)
order by 1, 2;

select v.persnr, v.plan_id, v.startabwesend, coalesce(v.endeabwesend, v.startabwesend) as ende,
       (select count(*) from zubereiten z
         where z.persnr = v.persnr
           and z.datum between v.startabwesend and coalesce(v.endeabwesend, v.startabwesend))
         as einsatz_in_der_abwesenheit
from verfuegbarkeit v order by 2;

select a.abteilungskennung as abteilung, a.persnr as leitung,
       ang.abteilungskennung as abteilung_der_leitung
from abteilung a join angestellte ang on ang.persnr = a.persnr
where ang.abteilungskennung <> a.abteilungskennung;

select umsatzsteuerid as ustid, count(*) as abteilungen
from abteilung group by 1 order by 1;
```

**Bestandskontrolle (was existiert, aber nie benutzt wird)**

```sql
select s.speisenbezeichnung as speise, s.verkaufspreis as preis
from speise s
where not exists (select 1 from zusammengestellt_aus z
                  where z.speisenbezeichnung = s.speisenbezeichnung) order by 1;

select z.zutaten_id as zutat, z.beschreibungstext as text
from zutaten z
where not exists (select 1 from bestehen_aus b where b.zutaten_id = z.zutaten_id) order by 1;

select 'position ohne Speise' as befund, count(*) as anzahl
from rechnungsposition p
where not exists (select 1 from speise s
                  where s.rechnungsnr = p.rechnungsnr
                    and s.positionsnummer = p.positionsnummer)
union all
select 'Speise nie angeboten', count(*) from speise s
where not exists (select 1 from zusammengestellt_aus z
                  where z.speisenbezeichnung = s.speisenbezeichnung)
union all
select 'Zutat ohne Einkaufspreis', count(*) from zutaten where einkaufspreis is null
union all
select 'Speiseplanelement ohne Koch', count(*) from speiseplanelement e
where not exists (select 1 from zubereiten z where z.datum = e.datum);
```

**Duplikate, Menüs, Wochentage**

```sql
-- doppelt vergebene Qualifikationsarten (Beleg fuer B13)
select name as qualifizierung, count(*) as eintraege,
       string_agg(zertifikatsnr::text, ', ' order by zertifikatsnr) as nummern
from qualifikation group by 1 having count(*) > 1 order by 1;

-- Menüpreis gegen Summe seiner Gerichte (Beleg fuer B17, FLOAT-Rest in B5)
select m.speisenbezeichnung as menue, sp.verkaufspreis as menuepreis,
       sum(g2.verkaufspreis) as summe_gerichte, count(g.speisenbezeichnungg) as gerichte
from menue m
join speise sp on sp.speisenbezeichnung = m.speisenbezeichnung
left join zugehoeren g on g.speisenbezeichnungm = m.speisenbezeichnung
left join speise g2 on g2.speisenbezeichnung = g.speisenbezeichnungg
group by 1, 2 order by 1;

-- Referenzspalten ohne Fremdschlüssel (Beleg fuer B4: festlegen.wochentag).
-- Eigene Primary Keys und UNIQUE-Schluessel werden herausgerechnet, damit nur
-- echte Fremdbeziehungen ohne Regel uebrig bleiben.
with spaetten as (
  select c.table_name as tabelle, c.column_name as spalte, c.character_maximum_length as laenge,
         (select attnum::int from pg_attribute
           where attrelid = c.table_name::regclass and attname = c.column_name) as nr
  from information_schema.columns c
  where c.table_schema = 'public'
    and c.column_name in ('wochentag', 'wochentagname', 'kategoriename', 'umsatzsteuerid',
                          'funktionsnr', 'plan_id', 'persnr', 'speisenbezeichnung')
)
select tabelle, spalte, laenge from spaetten s
where not exists (select 1 from pg_constraint p
                   where p.contype = 'f' and p.conrelid = s.tabelle::regclass
                     and p.conkey::int[] @> array[s.nr])
  and not exists (select 1 from pg_constraint k
                   where k.contype in ('p', 'u') and k.conrelid = s.tabelle::regclass
                     and k.conkey::int[] @> array[s.nr])
order by 1, 2;

-- Welche Musterspeisepläne legen wann fest, und welche Tage werden genutzt?
select musterspeiseplan_id as musp, count(distinct wochentag) as tage, count(*) as eintraege,
       string_agg(distinct wochentag, ', ' order by wochentag) as wochentage
from festlegen group by 1 order by 1;

-- Elemente ohne Koch (im Testbestand vier Treffer)
select e.element_id as element, e.datum, e.portionen
from speiseplanelement e
where not exists (select 1 from zubereiten z where z.datum = e.datum) order by 2;
```

