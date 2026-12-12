-- =====================================================================
-- Kantine - Testdatensatz (PostgreSQL 13+), eigenstaendig ausfuehrbar
--
-- Ausfuehrungsreihenfolge (PostgreSQL auf 192.168.5.88):
--   1. Kantine_Create_Tables_ohneCheck.sql   Tabellen + FK, ohne CHECK
--   2. Kantine_Alter_Table.sql               9 CHECK-Bedingungen
--   3. Kantine_Testdaten.sql                 (diese Datei)
--
-- Die Datei ist vollstandig: Abschnitt 0 legt die Fremdschluessel der
-- Zirkularitaet voruebergehend auf "deferrable", leert alle Tabellen per
-- TRUNCATE ... CASCADE und fuellt sie neu. Der Endzustand ist danach
-- reproduzierbar identisch, mehrfaches Ausfuehren ist ungefaehrlich.
--
-- ZIRKULARITAET ABTEILUNG <-> ANGESTELLTE:
--   ABTEILUNG.PersNr         NOT NULL -> ANGESTELLTE  (Abteilungsleiter)
--   ANGESTELLTE.Abteilungskennung NOT NULL -> ABTEILUNG
--   Keine der beiden Tabellen kann gefuellt werden, solange beide FKs
--   sofort geprueft werden. Der automatisch benannte FK von ANGESTELLTE
--   wird daher aus pg_constraint gelesen und in der Transaktion auf
--   DEFERRABLE INITIALLY DEFERRED gesetzt (Pruefung erst beim COMMIT)
--   und am Ende zurueckgesetzt. Insert-Reihenfolge: ANGESTELLTE -> ABTEILUNG.
--
-- BEWUSSTE MODELLIERUNGSKANTE (in den Abschnitten kommentiert, ausserdem
--   in den Pruef-Abfragen 1 bis 15 und den Negativbeispielen am Dateiende):
--   * BESTEHEN_AUS.SpeisenBezeichnung ist VARCHAR(30), alle anderen
--     SpeisenSpalten sind VARCHAR(64). Alle Speisen dieses Datensatzes
--     haben Namen mit maximal 26 Zeichen, damit kein Schnittstellenfehler
--     entsteht.
--   * SPEISE hat einen NOT-NULL-FK auf RECHNUNGSPOSITION: jede Speise muss
--     an genau einer Rechnungsposition haengen. Der Datensatz haelt sich
--     daran (14 Speisen, 14 "Heimatpositionen", zuschaetzlich 9 Positionen
--     fuer Waren ohne Speisen-Stammdatensatz).
--   * Zubereiten UNIQUE (PersNr): je Angestellter genau ein Eintrag.
--   * ZUGEORDNET hat als PK (Musterspeiseplan_ID, Abteilungskennung) ohne die
--     Kalenderwoche: ein Plan kann je Filiale nur EINMAL zugeordnet werden,
--     eine wiederkehrende Zuordnung ueber mehrere Wochen ist nicht abbildbar.
--   * FESTLEGEN hat als PK (Musterspeiseplan_ID, SpeisenBezeichnung): ein
--     Gericht steht je Plan an genau einem Wochentag.
--   * FESTLEGEN.Wochentag und WOCHENTAG.WochentagName sind durch keinen FK
--     verbunden, die Werte passen in diesem Datensatz aber zusammen.
--
-- ID-Bereiche (damit die Daten von Hand pruefbar bleiben):
--   KANTINENBETREIBER   3 UmsatzSteuerIDen
--   ANGESTELLTE         PersNr   1001 - 1023
--   ABTEILUNG           Kennung  1 - 9   (davon sind 4,5,6,7,8 Filialen)
--   ABTEILUNGSFUNKTION  FunktionsNr 1 - 5 (FunktionsNr 5 ohne Abteilung)
--   ZUTATEN             Zutaten_ID 1 - 18 (Zutat 9 ohne Einkaufspreis)
--   KATEGORIE           7 Namen  (davon "Fruehstueck" ohne Gericht)
--   MWST                MwST_ID  1 - 5   (5 beginnt in der Zukunft)
--   RECHNUNG            9001 - 9010, je Positionsnummer ab 1
--   SPEISE              14 Speisen (9 GERICHT + 5 MENUE)
--   QUALIFIKATION       30001 - 30009
--   VERFUEGBARKEIT      Plan_ID  4001 - 4007
--   MUSTERSPEISEPLAN    1 - 4    (4 ist keiner Filiale zugeordnet)
--   ZUGEORDNET          Kalenderwoche 49 - 51 (ISO-Wochen 2026)
--   SPEISEPLANELEMENT   Element_ID 1 - 14 (Element 14 unvollstandig)
--   ZUSAMMENGESTELLT_AUS, ANBIETEN, FESTLEGEN, ANWESEND_AN: reine
--   Verknuepfungstabellen ohne eigene Nummernkreise
-- =====================================================================

-- Zeichensatz der Datei: UTF-8 (Umlaute in Text- und Wertefeldern).
-- In psql vor dem Laden ggf.:  SET CLIENT_ENCODING TO 'UTF8';
SET CLIENT_ENCODING TO 'UTF8';

BEGIN;

-- =====================================================================
-- Abschnitt 0 - FK der Zirkularitaet deferrable machen, Tabellen leeren
-- =====================================================================

DO $$
DECLARE
  rec record;
BEGIN
  FOR rec IN
    SELECT con.conname
    FROM pg_constraint con
    JOIN pg_class cls ON cls.oid = con.conrelid
    WHERE cls.relname = 'angestellte'
      AND con.contype = 'f'
      AND con.confrelid = 'abteilung'::regclass
  LOOP
    EXECUTE format(
      'ALTER TABLE angestellte ALTER CONSTRAINT %I DEFERRABLE INITIALLY DEFERRED',
      rec.conname);
  END LOOP;
END $$;

SET CONSTRAINTS ALL DEFERRED;

TRUNCATE TABLE
  Zubereiten, ANWESEND_AN, ZUSAMMENGESTELLT_AUS, ANBIETEN, ZUGEORDNET,
  ZUGEHOEREN, BESTEHEN_AUS, QUALIFIKATION, SPEISEPLANELEMENT,
  MUSTERSPEISEPLAN, FESTLEGEN, WOCHENTAG, MENUE, GERICHT, SPEISE,
  RECHNUNGSPOSITION, RECHNUNG, MWST, KATEGORIE, ZUTATEN, VERWALTUNG,
  ABTEILUNGSFUNKTION, FILIALE, ABTEILUNG, ANGESTELLTE, KANTINENBETREIBER
  CASCADE;

-- =====================================================================
-- 1 KANTINENBETREIBER (3 Zeilen)
--   Betreiber 3 hat nur eine Verwaltungsabteilung, keine Filiale.
-- =====================================================================

INSERT INTO KANTINENBETREIBER (Name, UmsatzSteuerID) VALUES
  ('Nordpfalz Catering GmbH',  'DE278451392'),
  ('Mahlzeit Service AG',      'DE881203476'),
  ('BioKantine Suedwest eG',   'DE555019823');

-- =====================================================================
-- 2 ANGESTELLTE (23 Zeilen) - vor ABTEILUNG, FK wird erst bei COMMIT geprueft
--   1007, 1008, 1018 sind entlassen (1008 am gleichen Tag wie Eintritt =
--   Grenzfall des CHECK EntlassungsDatum >= EinstellungsDatum).
--   Entlassene tauchen in QUALIFIKATION und VERFUEGBARKEIT (historisch) auf,
--   aber bewusst nicht in ANWESEND_AN oder Zubereiten.
-- =====================================================================

INSERT INTO ANGESTELLTE
  (PersNr, Name, Vorname, Geschlecht, EinstellungsDatum, EntlassungsDatum, Abteilungskennung) VALUES
  (1001, 'Aldinger',    'Beate',     'w', '2009-02-01', NULL,         1),
  (1002, 'Brandt',      'Katrin',    'w', '2013-08-15', NULL,         2),
  (1003, 'Castellucci', 'Luca',      'm', '2016-03-01', NULL,         3),
  (1004, 'Dorn',        'Markus',    'm', '2012-06-16', NULL,         4),
  (1005, 'Eicker',      'Sandra',    'w', '2018-01-02', NULL,         5),
  (1006, 'Faulhaber',   'Jonas',     'm', '2019-09-01', NULL,         6),
  (1007, 'Gruber',      'Helene',    'w', '2015-04-01', '2024-05-31', 4),
  (1008, 'Hartmann',    'Miriam',    'w', '2014-10-15', '2014-10-15', 5),
  (1009, 'Ivanov',      'Alexej',    'm', '2021-02-01', NULL,         4),
  (1010, 'Juergens',    'Nina',      'd', '2022-05-01', NULL,         5),
  (1011, 'Keller',      'Tobias',    'm', '2020-11-01', NULL,         6),
  (1012, 'Lindqvist',   'Elin',      'w', '2023-03-16', NULL,         4),
  (1013, 'Metzger',     'Ulf',       'm', '2011-07-01', NULL,         7),
  (1014, 'Nadjafi',     'Parisa',    'd', '2021-09-01', NULL,         7),
  (1015, 'Obermeier',   'Clara',     'w', '2019-01-15', NULL,         8),
  (1016, 'Petrov',      'Ivaylo',    'm', '2017-11-20', NULL,         8),
  (1017, 'Quint',       'Fabienne',  'w', '2024-09-01', NULL,         5),
  (1018, 'Roessler',    'Gerd',      'm', '2005-03-01', '2026-06-30', 4),
  (1019, 'Sattler',     'Yara',      'd', '2025-01-01', NULL,         6),
  (1020, 'Tuncel',      'Emine',     'w', '2010-05-01', NULL,         7),
  (1021, 'Ullrich',     'Frank',     'm', '2013-02-15', NULL,         8),
  (1022, 'Vogt',        'Stephanie', 'w', '2022-10-03', NULL,         9),
  (1023, 'Weber',       'Dennis',    'm', '2018-08-01', NULL,         9);

-- =====================================================================
-- 3 ABTEILUNG (9 Zeilen) - Leiter sind Personen aus Abschnitt 2
-- =====================================================================

INSERT INTO ABTEILUNG
  (Abteilungskennung, Abteilungsname, AbteilungsBeschreibung, PersNr, UmsatzSteuerID) VALUES
  (1, 'Zentrale Verwaltung',      'Geschaeftsfuehrung und Organisation des Betreibers', 1001, 'DE278451392'),
  (2, 'Personal und Buchhaltung', NULL,                                                 1002, 'DE278451392'),
  (3, 'Einkauf und Logistik',     'Beschaffung von Zutaten, Lieferantentermine',        1003, 'DE278451392'),
  (4, 'Kantine Bahnhofstrasse',   'Betriebskantine mit Schnellausgabe',                 1004, 'DE278451392'),
  (5, 'Kantine Campus Ost',       'Kantine fuer Studierende und Hochschulteam',         1005, 'DE278451392'),
  (6, 'Kantine Industriegebiet',  'Versorgung der Werkkantinen im Sueden',              1006, 'DE278451392'),
  (7, 'Zentralkueche Mainz',      'Produktion der Vorprodukte fuer alle Filialen',      1020, 'DE881203476'),
  (8, 'Betriebskantine Opelwerk', 'Ausgegeben durch Werkverkehr, Schichtbetrieb',       1021, 'DE881203476'),
  (9, 'Verwaltung Suedwest',      NULL,                                                 1022, 'DE555019823');

-- =====================================================================
-- 4 FILIALE (5 Zeilen) - Unterart von ABTEILUNG, Kennung wie Abteilung
--   Filiale 6: Anzahl_Plaetze = 0, grenzgueltig wegen CHECK (>= 0)
-- =====================================================================

INSERT INTO FILIALE
  (PLZ, Ort, Strasse, HausNr, Anzahl_Plaetze, Abteilungskennung) VALUES
  ('67063', 'Ludwigshafen am Main', 'Bahnhofstrasse',       '12',  140, 4),
  ('55128', 'Mainz',                'Campusallee',          '7',   220, 5),
  ('67227', 'Frankenthal (Pfalz)',  'Industriestrasse',     '3a',    0, 6),
  ('55111', 'Mainz-Kastel',         'Kaiserstrasse',        '45',   60, 7),
  ('65428', 'Ruesselsheim am Main', 'Heinrich-Buessing-Str','8',   180, 8);

-- =====================================================================
-- 5 ABTEILUNGSFUNKTION (5 Zeilen) und 6 VERWALTUNG (4 Zeilen)
--   FunktionsNr 5 ist angelegt, aber keiner Abteilung zugeordnet.
--   Abteilung 9 haengt an FunktionsNr 4 (Kleinbetrieb, eigene Buchhaltung).
-- =====================================================================

INSERT INTO ABTEILUNGSFUNKTION (FunktionsNr, FunktionsBeschreibung) VALUES
  (1, 'Kaufmaennische Gesamtsteuerung des Betriebs'),
  (2, 'Personalplanung, Lohnbuchhaltung und Fehlzeiten'),
  (3, 'Beschaffung von Zutaten, Lieferanten- und Lagerverwaltung'),
  (4, 'Vertrags- und Rechnungswesen in einem Kleinbetrieb'),
  (5, 'Qualitaetssicherung und HACCP-Kontrolle');

INSERT INTO VERWALTUNG (FunktionsNr, Abteilungskennung) VALUES
  (1, 1),
  (2, 2),
  (3, 3),
  (4, 9);
