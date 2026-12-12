-- =====================================================================
-- Kantine - Testdatensatz (PostgreSQL 13+), eigenständig ausführbar
--
-- Ausführungsreihenfolge (PostgreSQL auf 192.168.5.88):
--   1. Kantine_Create_Tables_ohneCheck.sql   Tabellen + FK, ohne CHECK
--   2. Kantine_Alter_Table.sql               9 CHECK-Bedingungen
--   3. Kantine_Testdaten.sql                 (diese Datei)
--
-- Die Datei ist vollstandig: Abschnitt 0 legt die Fremdschlüssel der
-- Zirkularität vorübergehend auf "deferrable", leert alle Tabellen per
-- TRUNCATE ... CASCADE und füllt sie neu. Der Endzustand ist danach
-- reproduzierbar identisch, mehrfaches Ausführen ist ungefährlich.
--
-- ZIRKULARITÄT ABTEILUNG <-> ANGESTELLTE:
--   ABTEILUNG.PersNr         NOT NULL -> ANGESTELLTE  (Abteilungsleiter)
--   ANGESTELLTE.Abteilungskennung NOT NULL -> ABTEILUNG
--   Keine der beiden Tabellen kann gefüllt werden, solange beide FKs
--   sofort geprüft werden. Der automatisch benannte FK von ANGESTELLTE
--   wird daher aus pg_constraint gelesen und in der Transaktion auf
--   DEFERRABLE INITIALLY DEFERRED gesetzt (Prüfung erst beim COMMIT)
--   und am Ende zurückgesetzt. Insert-Reihenfolge: ANGESTELLTE -> ABTEILUNG.
--
-- BEWUSSTE MODELLIERUNGSKANTE (in den Abschnitten kommentiert, außerdem
--   in den Prüf-Abfragen 1 bis 15 und den Negativbeispielen am Dateiende):
--   * BESTEHEN_AUS.SpeisenBezeichnung ist VARCHAR(30), alle anderen
--     SpeisenSpalten sind VARCHAR(64). Alle Speisen dieses Datensatzes
--     haben Namen mit maximal 26 Zeichen, damit kein Schnittstellenfehler
--     entsteht.
--   * SPEISE hat einen NOT-NULL-FK auf RECHNUNGSPOSITION: jede Speise muss
--     an genau einer Rechnungsposition hängen. Der Datensatz hält sich
--     daran (14 Speisen, 14 "Heimatpositionen", zusätzlich 9 Positionen
--     für Waren ohne Speisen-Stammdatensatz).
--   * Zubereiten UNIQUE (PersNr): je Angestellter genau ein Eintrag.
--   * ZUGEORDNET hat als PK (Musterspeiseplan_ID, Abteilungskennung) ohne die
--     Kalenderwoche: ein Plan kann je Filiale nur EINMAL zugeordnet werden,
--     eine wiederkehrende Zuordnung über mehrere Wochen ist nicht abbildbar.
--   * FESTLEGEN hat als PK (Musterspeiseplan_ID, SpeisenBezeichnung): ein
--     Gericht steht je Plan an genau einem Wochentag.
--   * FESTLEGEN.Wochentag und WOCHENTAG.WochentagName sind durch keinen FK
--     verbunden, die Werte passen in diesem Datensatz aber zusammen.
--
-- ID-Bereiche (damit die Daten von Hand prüfbar bleiben):
--   KANTINENBETREIBER   3 Umsatzsteuer-IDs
--   ANGESTELLTE         PersNr   1001 - 1023
--   ABTEILUNG           Kennung  1 - 9   (davon sind 4,5,6,7,8 Filialen)
--   ABTEILUNGSFUNKTION  FunktionsNr 1 - 5 (FunktionsNr 5 ohne Abteilung)
--   ZUTATEN             Zutaten_ID 1 - 18 (Zutat 9 ohne Einkaufspreis)
--   KATEGORIE           7 Namen  (davon "Frühstück" ohne Gericht)
--   MWST                MwST_ID  1 - 5   (5 beginnt in der Zukunft)
--   RECHNUNG            9001 - 9010, je Positionsnummer ab 1
--   SPEISE              14 Speisen (9 GERICHT + 5 MENUE)
--   QUALIFIKATION       30001 - 30009
--   VERFUEGBARKEIT      Plan_ID  4001 - 4007
--   MUSTERSPEISEPLAN    1 - 4    (4 ist keiner Filiale zugeordnet)
--   ZUGEORDNET          Kalenderwoche 49 - 51 (ISO-Wochen 2026)
--   SPEISEPLANELEMENT   Element_ID 1 - 14 (Element 14 unvollstandig)
--   ZUSAMMENGESTELLT_AUS, ANBIETEN, FESTLEGEN, ANWESEND_AN: reine
--   Verknüpfungstabellen ohne eigene Nummernkreise
-- =====================================================================

-- Zeichensatz der Datei: UTF-8 (Umlaute in Text- und Wertefeldern).
-- In psql vor dem Laden ggf.:  SET CLIENT_ENCODING TO 'UTF8';
SET CLIENT_ENCODING TO 'UTF8';

BEGIN;

-- =====================================================================
-- Abschnitt 0 - FK der Zirkularität deferrable machen, Tabellen leeren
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
  ('BioKantine Südwest eG',   'DE555019823');

-- =====================================================================
-- 2 ANGESTELLTE (23 Zeilen) - vor ABTEILUNG, FK wird erst bei COMMIT geprüft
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
  (1010, 'Jürgens',    'Nina',      'd', '2022-05-01', NULL,         5),
  (1011, 'Keller',      'Tobias',    'm', '2020-11-01', NULL,         6),
  (1012, 'Lindqvist',   'Elin',      'w', '2023-03-16', NULL,         4),
  (1013, 'Metzger',     'Ulf',       'm', '2011-07-01', NULL,         7),
  (1014, 'Nadjafi',     'Parisa',    'd', '2021-09-01', NULL,         7),
  (1015, 'Obermeier',   'Clara',     'w', '2019-01-15', NULL,         8),
  (1016, 'Petrov',      'Ivaylo',    'm', '2017-11-20', NULL,         8),
  (1017, 'Quint',       'Fabienne',  'w', '2024-09-01', NULL,         5),
  (1018, 'Rößler',    'Gerd',      'm', '2005-03-01', '2026-06-30', 4),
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
  (1, 'Zentrale Verwaltung',      'Geschäftsführung und Organisation des Betreibers', 1001, 'DE278451392'),
  (2, 'Personal und Buchhaltung', NULL,                                                 1002, 'DE278451392'),
  (3, 'Einkauf und Logistik',     'Beschaffung von Zutaten, Lieferantentermine',        1003, 'DE278451392'),
  (4, 'Kantine Bahnhofstraße',   'Betriebskantine mit Schnellausgabe',                 1004, 'DE278451392'),
  (5, 'Kantine Campus Ost',       'Kantine für Studierende und Hochschulteam',         1005, 'DE278451392'),
  (6, 'Kantine Industriegebiet',  'Versorgung der Werkkantinen im Süden',              1006, 'DE278451392'),
  (7, 'Zentralküche Mainz',      'Produktion der Vorprodukte für alle Filialen',      1020, 'DE881203476'),
  (8, 'Betriebskantine Opelwerk', 'Ausgegeben durch Werkverkehr, Schichtbetrieb',       1021, 'DE881203476'),
  (9, 'Verwaltung Südwest',      NULL,                                                 1022, 'DE555019823');

-- =====================================================================
-- 4 FILIALE (5 Zeilen) - Unterart von ABTEILUNG, Kennung wie Abteilung
--   Filiale 6: Anzahl_Plaetze = 0, grenzgültig wegen CHECK (>= 0)
-- =====================================================================

INSERT INTO FILIALE
  (PLZ, Ort, Strasse, HausNr, Anzahl_Plaetze, Abteilungskennung) VALUES
  ('67063', 'Ludwigshafen am Main', 'Bahnhofstraße',       '12',  140, 4),
  ('55128', 'Mainz',                'Campusallee',          '7',   220, 5),
  ('67227', 'Frankenthal (Pfalz)',  'Industriestraße',     '3a',    0, 6),
  ('55111', 'Mainz-Kastel',         'Kaiserstraße',        '45',   60, 7),
  ('65428', 'Rüsselsheim am Main', 'Heinrich-Büssing-Str','8',   180, 8);

-- =====================================================================
-- 5 ABTEILUNGSFUNKTION (5 Zeilen) und 6 VERWALTUNG (4 Zeilen)
--   FunktionsNr 5 ist angelegt, aber keiner Abteilung zugeordnet.
--   Abteilung 9 hängt an FunktionsNr 4 (Kleinbetrieb, eigene Buchhaltung).
-- =====================================================================

INSERT INTO ABTEILUNGSFUNKTION (FunktionsNr, FunktionsBeschreibung) VALUES
  (1, 'Kaufmännische Gesamtsteuerung des Betriebs'),
  (2, 'Personalplanung, Lohnbuchhaltung und Fehlzeiten'),
  (3, 'Beschaffung von Zutaten, Lieferanten- und Lagerverwaltung'),
  (4, 'Vertrags- und Rechnungswesen in einem Kleinbetrieb'),
  (5, 'Qualitätssicherung und HACCP-Kontrolle');

INSERT INTO VERWALTUNG (FunktionsNr, Abteilungskennung) VALUES
  (1, 1),
  (2, 2),
  (3, 3),
  (4, 9);

-- =====================================================================
-- 7 QUALIFIKATION (9 Zeilen)
--   30009 betrifft einen entlassenen Angestellten (historischer Nachweis).
-- =====================================================================

INSERT INTO QUALIFIKATION (ZertifikatsNr, Name, Beschreibung, PersNr) VALUES
  (30001, 'Koch',                   'Abgeschlossene Ausbildung zum Koch (IHK)',      1004),
  (30002, 'Küchenhilfe',           'Angelernte Kraft in der Produktion',            1009),
  (30003, 'Essensausteiler',        'Ausgabe der Speisen an der Theke',              1012),
  (30004, 'Kassierer',              'Kassenführung und Tagesabschluss',             1010),
  (30005, 'Personalsachbearbeiter', 'Verträge, Urlaubsplanung, Meldewesen',         1002),
  (30006, 'Einkäufer',             'Bestellwesen und Lieferantenverhandlung',       1003),
  (30007, 'Buchhalter',             'Debitoren-, Kreditoren- und Anlagenbuchhaltung',1023),
  (30008, 'Koch',                   'Geprüfter Koch- und Küchenmeister (IHK)',     1013),
  (30009, 'Kassierer',              'Kassenführung (Nachweis, Person ausgeschieden)',1018);

-- =====================================================================
-- 8 VERFUEGBARKEIT (7 Zeilen)
--   4004 Ende noch offen (NULL), 4003 ein einziger Tag,
--   4005 liegt in der Zukunft, 4006 historisch zu entlassener Person.
-- =====================================================================

INSERT INTO VERFUEGBARKEIT
  (AbwesnheitsGrund, StartAbwesend, EndeAbwesend, Plan_ID, PersNr) VALUES
  ('Jahresurlaub',                    '2026-12-21', '2026-12-31', 4001, 1009),
  ('Krankheit',                       '2026-11-23', '2026-11-25', 4002, 1010),
  ('Fortbildung Allergenkennzeichnung','2026-12-08', '2026-12-08', 4003, 1013),
  ('Elternzeit',                      '2026-10-01', NULL,         4004, 1017),
  ('Unbezahlter Urlaub',              '2027-01-04', '2027-01-15', 4005, 1019),
  ('Kur',                             '2026-05-04', '2026-05-15', 4006, 1018),
  ('Betriebsausflug-Teilnahme',       '2026-12-24', '2026-12-24', 4007, 1012);

-- =====================================================================
-- 9 WOCHENTAG (7 Zeilen) - Reine Referenzliste ohne FK aus ANWESEND_AN
-- =====================================================================

INSERT INTO WOCHENTAG (WochentagName) VALUES
  ('Montag'), ('Dienstag'), ('Mittwoch'), ('Donnerstag'),
  ('Freitag'), ('Samstag'), ('Sonntag');

-- =====================================================================
-- 10 ANWESEND_AN (36 Zeilen) - nur aktive Angestellte
--   Samstags/Sonntags arbeitet niemand (Schichtbetrieb nur Mo-Fr).
-- =====================================================================

INSERT INTO ANWESEND_AN (WochentagName, PersNr) VALUES
  ('Montag', 1004), ('Dienstag', 1004), ('Mittwoch', 1004),
  ('Montag', 1009), ('Dienstag', 1009),
  ('Mittwoch', 1012), ('Donnerstag', 1012), ('Freitag', 1012),
  ('Montag', 1005), ('Mittwoch', 1005), ('Freitag', 1005),
  ('Dienstag', 1010), ('Donnerstag', 1010),
  ('Freitag', 1017),
  ('Montag', 1006), ('Dienstag', 1006), ('Mittwoch', 1006), ('Donnerstag', 1006), ('Freitag', 1006),
  ('Montag', 1011), ('Mittwoch', 1011), ('Freitag', 1011),
  ('Donnerstag', 1019), ('Freitag', 1019),
  ('Montag', 1013), ('Mittwoch', 1013),
  ('Dienstag', 1014), ('Donnerstag', 1014),
  ('Montag', 1015), ('Freitag', 1015),
  ('Dienstag', 1016), ('Mittwoch', 1016), ('Donnerstag', 1016),
  ('Montag', 1021), ('Mittwoch', 1021), ('Freitag', 1021);

-- =====================================================================
-- 11 ZUTATEN (18 Zeilen)
--   Zutat 9 ohne Einkaufspreis (darf NULL, CHECK Einkaufspreis >= 0 prüft
--   nur gefüllte Werte). Zubereitungszeit ist TEXT, keine Zahl.
-- =====================================================================

INSERT INTO ZUTATEN
  (Zutaten_ID, Beschreibungstext, Einkaufspreis, Beschreibung_fuer_Zubereitung, Zubereitungszeit) VALUES
  (1,  'Rinderhackfleisch, 1 kg',           9.50, 'In der Pfanne krümelig anbraten',            '10 Minuten'),
  (2,  'Spaghetti, 1 kg',                   2.20, 'In Salzwasser bissfest kochen',               '9 Minuten'),
  (3,  'Passierte Tomaten, 700 g Glas',     1.80, 'Mit Kräutern einköcheln',                   '20 Minuten'),
  (4,  'Zwiebeln, 1 kg',                    1.30, 'Schälen und fein würfeln',                  '6 Minuten'),
  (5,  'Hähnchenbrustfilet, 1 kg',         8.90, 'Würzen und in der Pfanne braten',            '12 Minuten'),
  (6,  'Basmatireis, 1 kg',                 2.80, 'Im Verhältnis 1:2 quellen lassen',           '15 Minuten'),
  (7,  'Festkochende Kartoffeln, 1 kg',     1.10, 'Kochen, pellen, in Scheiben braten',          '25 Minuten'),
  (8,  'Römersalat, 1 Kopf',               1.20, 'Waschen und in Streifen schneiden',           '4 Minuten'),
  (9,  'Hauseigene Gewürzmischung, 100 g', NULL, 'Wird direkt zum Würzen verwendet',           '1 Minute'),
  (10, 'Rote Linsen, 1 kg',                 3.10, 'Ohne Einweichen weich kochen',                '15 Minuten'),
  (11, 'Kokosmilch, 400 ml Dose',           1.50, 'Zum Ablöschen und Verfeinern',               '2 Minuten'),
  (12, 'TK-Spinat, 1 kg',                   3.60, 'Auftauen und im Topf erhitzen',               '8 Minuten'),
  (13, 'Knödelhalbmasse, 1 kg',            4.40, 'Knödel formen und im Salzwasser ziehen',     '20 Minuten'),
  (14, 'Gemüsebrühe, 1 l',                0.90, 'Mit Wasser ansetzen und aufkochen',           '5 Minuten'),
  (15, 'Brokkoli, 1 kg',                    2.40, 'In Röschen teilen und garen',                '6 Minuten'),
  (16, 'Möhren, 1 kg',                     1.40, 'Schälen und in Scheiben schneiden',          '7 Minuten'),
  (17, 'Apfelmus, 800 g Glas',              1.90, 'Mit Zimt abschmecken und kalt anrichten',     '2 Minuten'),
  (18, 'Joghurtsoße, 1 l',                2.60, 'Kühl stellen, vor dem Servieren rühren',    '5 Minuten');

-- =====================================================================
-- 12 KATEGORIE (7 Zeilen) - 'Frühstück' hat kein Gericht (Kante)
-- =====================================================================

INSERT INTO KATEGORIE (KategorieName, KategrieBeschreibung) VALUES
  ('Hauptgericht', 'Warme Hauptgerichte mit Fleisch oder Fisch'),
  ('Suppe',        'Suppen und Eintöpfe'),
  ('Salat',        'Salate als Haupt- oder Beilagespeise'),
  ('Beilage',      NULL),
  ('Vegetarisch',  'Gerichte ohne Fleisch und Fisch'),
  ('Dessert',      'Süße Nachspeise'),
  ('Frühstück',  'Für das Frühstückssortiment vorgesehen, bisher ohne Gericht');

-- =====================================================================
-- 13 MWST (5 Zeilen)
--   MwST_ID 5 startet erst 2027 (noch nicht nutzbar), 1 und 2 sind ausgelaufen.
--   Keine Rechnung benutzt eine ausgelaufene Steuer - siehe Prüfabfrage 6.
-- =====================================================================

INSERT INTO MWST (Steuersatz, Startdatum, Enddatum, MwST_ID) VALUES
  (19.0, '2007-01-01', '2020-06-30', 1),
  (16.0, '2020-07-01', '2020-12-31', 2),
  (19.0, '2021-01-01', NULL,         3),
  ( 7.0, '2021-01-01', NULL,         4),
  ( 8.5, '2027-01-01', NULL,         5);

-- =====================================================================
-- 14 RECHNUNG (10 Zeilen)
--   Ort = Ort der zugehörigen Filiale, Rechnungsbetrag = Summe der
--   Bruttopreise aller Positionen dieser Rechnung (Prüf-Abfrage 4).
--   MwST_ID 3 = 19 % auf die Pachtleistung 9007, sonst 7 % (MwST_ID 4).
-- =====================================================================

INSERT INTO RECHNUNG
  (Rechnungsbetrag, RechnungsNr, Datum, Ort, Zahlart, MwST_ID, Abteilungskennung) VALUES
  (37.60, 9001, '2026-11-30', 'Ludwigshafen am Main', 'Bar',          4, 4),
  (34.50, 9002, '2026-12-01', 'Ludwigshafen am Main', 'Bar',          4, 4),
  (59.30, 9003, '2026-12-02', 'Mainz',                'Karte',        4, 5),
  (36.60, 9004, '2026-12-03', 'Mainz',                'Überweisung', 4, 5),
  (46.20, 9005, '2026-12-04', 'Frankenthal (Pfalz)',  'Mittagscard',  4, 6),
  (41.90, 9006, '2026-12-07', 'Mainz-Kastel',         'Bar',          4, 7),
  (30.00, 9007, '2026-12-08', 'Rüsselsheim am Main', 'EC-Karte',     3, 8),
  (15.00, 9008, '2026-12-09', 'Ludwigshafen am Main', 'Bar',          4, 4),
  (13.80, 9009, '2026-12-10', 'Mainz',                'Karte',        4, 5),
  (15.40, 9010, '2026-12-11', 'Rüsselsheim am Main', 'Bar',          4, 8);

-- =====================================================================
-- 15 RECHNUNGSPOSITION (23 Zeilen)
--   Bruttopreis = Anzahl_Identischer_Speisen * Verkaufspreis.
--   Die 14 mit '-- Heimat:' markierten Positionen sind die von SPEISE
--   referenzierten Positionen (jede Speise genau eine). Die übrigen
--   9 Positionen waren Verkaufspositionen ohne Speisen-Stammdatensatz
--   (Getränke, Pauschalen) - ein Modellierungsloch, das durch den
--   NOT-NULL-FK SPEISE -> RECHNUNGSPOSITION sichtbar wird.
-- =====================================================================

INSERT INTO RECHNUNGSPOSITION
  (Positionsnummer, Anzahl_Identischer_Speisen, Bruttopreis, RechnungsNr) VALUES
  (1, 2, 15.00, 9001),   -- Heimat: Spaghetti Bolognese (2 x 7.50)
  (2, 1,  6.90, 9001),   -- Heimat: Caesar-Salat
  (3, 3, 13.50, 9001),   -- Heimat: Rote-Linsensuppe (3 x 4.50)
  (4, 1,  2.20, 9001),   -- Espresso, kein Stammdatensatz
  (1, 4, 16.80, 9002),   -- Heimat: Bratkartoffeln (4 x 4.20)
  (2, 1, 13.90, 9002),   -- Heimat: Menü Klassik
  (3, 2,  3.80, 9002),   -- Mineralwasser (2 x 1.90), kein Stammdatensatz
  (1, 2, 21.80, 9003),   -- Heimat: Hähnchenbrust mit Reis (2 x 10.90)
  (2, 2, 19.60, 9003),   -- Heimat: Gemüsecurry mit Kokosmilch (2 x 9.80)
  (3, 1,  9.50, 9003),   -- Heimat: Spinat-Knödel mit Sauce
  (4, 2,  8.40, 9003),   -- Heimat: Apfel-Zimt-Dessert (2 x 4.20)
  (1, 2, 25.80, 9004),   -- Heimat: Menü Asia (2 x 12.90)
  (2, 2, 10.80, 9004),   -- Heimat: Kartoffel-Gemüse-Eintopf (2 x 5.40)
  (1, 2, 23.00, 9005),   -- Heimat: Vegetarisches Menü (2 x 11.50)
  (2, 1, 16.80, 9005),   -- Heimat: Familienmenü
  (3, 2,  6.40, 9005),   -- Brotzeit-Teller (2 x 3.20), kein Stammdatensatz
  (1, 2, 37.00, 9006),   -- Heimat: Sondermenü Feiertag (2 x 18.50)
  (2, 1,  4.90, 9006),   -- Beilagensalat, kein Stammdatensatz
  (1, 1, 30.00, 9007),   -- Pauschale Betriebsfeier, kein Stammdatensatz
  (1, 2, 15.00, 9008),   -- Spaghetti Bolognese erneut verkauft (2 x 7.50)
  (1, 2, 13.80, 9009),   -- Caesar-Salat erneut verkauft (2 x 6.90)
  (1, 1, 10.90, 9010),   -- Hähnchenbrust mit Reis erneut verkauft
  (2, 1,  4.50, 9010);   -- Rote-Linsensuppe erneut verkauft

-- =====================================================================
-- 16 SPEISE (14 Zeilen, Supertyp) - 9 Gerichte + 5 Menüs
--   SpeisenBezeichnung ist durchgängig <= 26 Zeichen (BESTEHEN_AUS ist
--   nur VARCHAR(30)). Positionsnummer/RechnungsNr zeigen auf die je-
--   weilige Heimatposition aus Abschnitt 15.
-- =====================================================================

INSERT INTO SPEISE
  (Verkaufspreis, SpeisenBezeichnung, SpeisenBeschreibung, Positionsnummer, RechnungsNr) VALUES
  ( 7.50, 'Spaghetti Bolognese',        'Spaghetti mit Tomaten-Hackfleischsoße',              1, 9001),
  ( 6.90, 'Caesar-Salat',               'Römersalat mit Hähnchenbrust und Joghurtsoße',       2, 9001),
  ( 4.50, 'Rote-Linsensuppe',           'Cremige Linsensuppe mit Kokosmilch',                 3, 9001),
  ( 4.20, 'Bratkartoffeln',             'Kartoffelscheiben mit Zwiebeln, knusprig gebraten',  1, 9002),
  (13.90, 'Menü Klassik',              'Hauptgericht und Salat im Kombinationspreis',        2, 9002),
  (10.90, 'Hähnchenbrust mit Reis',    'Gebratene Hähnchenbrust mit Basmatireis',            1, 9003),
  ( 9.80, 'Gemüsecurry mit Kokosmilch','Brokkoli und Möhren in Kokoscurry mit Reis',         2, 9003),
  ( 9.50, 'Spinat-Knödel mit Sauce',   'Spinatknödel mit Joghurtsoße',                       3, 9003),
  ( 4.20, 'Apfel-Zimt-Dessert',         'Apfelmus mit Zimt, kalt serviert',                   4, 9003),
  (12.90, 'Menü Asia',                 'Gemüsecurry und Linsensuppe als Kombination',        1, 9004),
  ( 5.40, 'Kartoffel-Gemüse-Eintopf',  'Eintopf mit Kartoffeln und Möhren in Brühe',         2, 9004),
  (11.50, 'Vegetarisches Menü',        'Eintopf und Bratkartoffeln als Kombination',         1, 9005),
  (16.80, 'Familienmenü',              'Knödel, Suppe und Dessert für die ganze Belegschaft',2, 9005),
  (18.50, 'Sondermenü Feiertag',       'Festtagsmenü mit Hauptgang und Dessert',            1, 9006);

-- =====================================================================
-- 17 GERICHT (9 Zeilen, Untertyp von SPEISE)
-- =====================================================================

INSERT INTO GERICHT
  (Beschreibung_fuer_Zubereitung, ZubereitungsZeit, KategorieName, SpeisenBezeichnung) VALUES
  ('Hackfleisch mit Zwiebeln anbraten, Tomaten und Gewürze zugeben, 20 Minuten schmoren. Spaghetti separat kochen, anrichten.', '30 Minuten', 'Hauptgericht', 'Spaghetti Bolognese'),
  ('Hähnchenbrust würzen, braten und mit Brühe ablöschen, Reis quellen lassen, getrennt anrichten.',                            '35 Minuten', 'Hauptgericht', 'Hähnchenbrust mit Reis'),
  ('Linsen mit Möhren und Brühe weich kochen, pürieren, mit Kokosmilch abschmecken.',                                           '25 Minuten', 'Suppe',        'Rote-Linsensuppe'),
  ('Römersalat waschen und in Streifen schneiden, Hähnchenbrust braten, mit Joghurtsoße servieren.',                            '15 Minuten', 'Salat',        'Caesar-Salat'),
  ('Kartoffeln kochen, pellen, in Scheiben schneiden und mit Zwiebeln knusprig braten.',                                        '30 Minuten', 'Beilage',      'Bratkartoffeln'),
  ('Brokkoli und Möhren garen, in Kokosmilch mit Gewürzen abschmecken, Reis separat kochen.',                                  '40 Minuten', 'Vegetarisch',  'Gemüsecurry mit Kokosmilch'),
  ('Kartoffeln und Möhren in Brühe 20 Minuten kochen, mit Pfeffer abschmecken.',                                               '35 Minuten', 'Suppe',        'Kartoffel-Gemüse-Eintopf'),
  ('Apfelmus mit Zimt abschmecken, in Schalen füllen und kühl stellen.',                                                      '10 Minuten', 'Dessert',      'Apfel-Zimt-Dessert'),
  ('Knödel aus Halbmasse formen, im Salzwasser ziehen, mit Spinat und Joghurtsoße anrichten.',                                  '45 Minuten', 'Hauptgericht', 'Spinat-Knödel mit Sauce');

-- =====================================================================
-- 18 MENUE (5 Zeilen, Untertyp von SPEISE)
-- =====================================================================

INSERT INTO MENUE (SpeisenBezeichnung) VALUES
  ('Menü Klassik'),
  ('Menü Asia'),
  ('Vegetarisches Menü'),
  ('Familienmenü'),
  ('Sondermenü Feiertag');

-- =====================================================================
-- 19 ZUGEHOEREN (11 Zeilen) - Menü besteht aus Gerichten
--   Rote-Linsensuppe und Apfel-Zimt-Dessert kommen in zwei Menüs vor.
-- =====================================================================

INSERT INTO ZUGEHOEREN (SpeisenBezeichnungG, SpeisenBezeichnungM) VALUES
  ('Spaghetti Bolognese',        'Menü Klassik'),
  ('Caesar-Salat',               'Menü Klassik'),
  ('Gemüsecurry mit Kokosmilch','Menü Asia'),
  ('Rote-Linsensuppe',           'Menü Asia'),
  ('Kartoffel-Gemüse-Eintopf',  'Vegetarisches Menü'),
  ('Bratkartoffeln',             'Vegetarisches Menü'),
  ('Spinat-Knödel mit Sauce',   'Familienmenü'),
  ('Rote-Linsensuppe',           'Familienmenü'),
  ('Apfel-Zimt-Dessert',         'Familienmenü'),
  ('Hähnchenbrust mit Reis',    'Sondermenü Feiertag'),
  ('Apfel-Zimt-Dessert',         'Sondermenü Feiertag');

-- =====================================================================
-- 20 BESTEHEN_AUS (30 Zeilen) - Menge in Gramm bzw. Milliliter je Portion
--   Menüs haben hier keine Einträge, der FK zeigt nur auf GERICHT.
-- =====================================================================

INSERT INTO BESTEHEN_AUS (Menge_pro_Portion, SpeisenBezeichnung, Zutaten_ID) VALUES
  (120, 'Spaghetti Bolognese',        1),
  (100, 'Spaghetti Bolognese',        2),
  (150, 'Spaghetti Bolognese',        3),
  ( 30, 'Spaghetti Bolognese',        4),
  (  3, 'Spaghetti Bolognese',        9),
  (180, 'Hähnchenbrust mit Reis',    5),
  ( 80, 'Hähnchenbrust mit Reis',    6),
  ( 20, 'Hähnchenbrust mit Reis',    4),
  ( 60, 'Hähnchenbrust mit Reis',   18),
  ( 60, 'Rote-Linsensuppe',          10),
  ( 30, 'Rote-Linsensuppe',           4),
  (200, 'Rote-Linsensuppe',          14),
  ( 50, 'Rote-Linsensuppe',          11),
  ( 80, 'Caesar-Salat',               8),
  ( 60, 'Caesar-Salat',               5),
  ( 40, 'Caesar-Salat',              18),
  (250, 'Bratkartoffeln',             7),
  ( 40, 'Bratkartoffeln',             4),
  (100, 'Gemüsecurry mit Kokosmilch',15),
  ( 80, 'Gemüsecurry mit Kokosmilch',16),
  (120, 'Gemüsecurry mit Kokosmilch',11),
  ( 80, 'Gemüsecurry mit Kokosmilch', 6),
  (  4, 'Gemüsecurry mit Kokosmilch', 9),
  (150, 'Kartoffel-Gemüse-Eintopf',  7),
  ( 80, 'Kartoffel-Gemüse-Eintopf', 16),
  (250, 'Kartoffel-Gemüse-Eintopf', 14),
  (150, 'Apfel-Zimt-Dessert',        17),
  (100, 'Spinat-Knödel mit Sauce',  12),
  (120, 'Spinat-Knödel mit Sauce',  13),
  ( 60, 'Spinat-Knödel mit Sauce',  18);

-- =====================================================================
-- 21 Zubereiten (7 Zeilen)
--   UNIQUE (PersNr): jeder Angestellte nur einmal eingetragen.
--   Ausgeschiedene Personen (1007, 1008, 1018) sind bewusst nicht beteiligt.
--   Jede Zeile passt zu einem konkreten Speiseplanelement: Datum = Datum des
--   Elements, Person arbeitet regelmäßig an diesem Wochentag (ANWESEND_AN)
--   und gehört zu einer Filiale, die dieses Element anbietet (ANBIETEN).
--   Prüf-Abfrage 13 und 14 bestätigen das.
-- =====================================================================

INSERT INTO Zubereiten (Datum, SpeisenBezeichnung, PersNr) VALUES
  ('2026-11-30', 'Spaghetti Bolognese',        1004),   -- F1, Mo, Element 1
  ('2026-12-02', 'Vegetarisches Menü',        1011),   -- F3, Mi, Element 7
  ('2026-12-03', 'Bratkartoffeln',             1012),   -- F1, Do, Element 4
  ('2026-12-07', 'Hähnchenbrust mit Reis',    1013),   -- F4, Mo, Element 9
  ('2026-12-08', 'Sondermenü Feiertag',       1016),   -- F5, Di, Element 10
  ('2026-12-09', 'Gemüsecurry mit Kokosmilch',1021),   -- F5, Mi, Element 11
  ('2026-12-14', 'Rote-Linsensuppe',           1009);   -- F1, Mo, Element 12

-- =====================================================================
-- 22 MUSTERSPEISEPLAN (4 Zeilen) - Plan 4 ist keiner Filiale zugeordnet
-- =====================================================================

INSERT INTO MUSTERSPEISEPLAN (Musterspeiseplan_ID, MuSPBeschreibung) VALUES
  (1, 'Standardwoche Klassik, Fleisch und vegetarische Beilage'),
  (2, 'Schlemmerwoche mit Sondermenü am Dienstag'),
  (3, 'Vegetarische Woche ohne Fleisch'),
  (4, 'Sommerwoche 2027, Vorlage noch nicht eingesetzt');

-- =====================================================================
-- 23 ZUGEORDNET (8 Zeilen) - Musterplan je Filiale und Kalenderwoche
--   ACHTUNG Primary Key: (Musterspeiseplan_ID, Abteilungskennung). Die
--   Kalenderwoche ist NICHT Teil des PK: dieselbe Kombination aus Plan und
--   Filiale kann nur genau einmal eingetragen werden. Eine Aussage wie
--   "Plan 1 gilt in Filiale 4 in KW 49 und erneut in KW 50" ist mit diesem
--   Schema nicht abbildbar (Kandidat für eine PK-Erweiterung um die
--   Kalenderwoche). Siehe auch die Negativbeispiele am Dateiende.
--
--   Zuordnung (Kalenderwoche 49 = 30.11.-04.12., KW 50 = 07.12.-11.12.,
--   KW 51 = 14.12.-18.12., ISO-Wochen 2026):
--     KW 49: Filiale 4 und 5 = Plan 1, Filiale 6 = Plan 3
--     KW 50: Filiale 4, 7 und 8 = Plan 2
--     KW 51: Filiale 4 = Plan 3, Filiale 5 = Plan 2
--   Plan 4 (Sommerwoche 2027) ist keiner Filiale zugeordnet.
-- =====================================================================

INSERT INTO ZUGEORDNET (Kalenderwoche, Musterspeiseplan_ID, Abteilungskennung) VALUES
  (49, 1, 4),
  (49, 1, 5),
  (49, 3, 6),
  (50, 2, 4),
  (50, 2, 7),
  (50, 2, 8),
  (51, 3, 4),
  (51, 2, 5);

-- =====================================================================
-- 24 FESTLEGEN (14 Zeilen)
--   PK ist (Musterspeiseplan_ID, SpeisenBezeichnung): jedes Gericht steht
--   je Plan an genau einem Wochentag; mehrere Gerichte am selben Tag sind
--   möglich (Plan 3: Suppe und Eintopf am Montag). Plan 2 hat bewusst
--   keinen Donnerstag, Plan 3 keinen Dienstag.
--   Wochentag hat keinen FK auf WOCHENTAG - es sind reine Textwerte, die
--   zu den Werten in WOCHENTAG.WochentagName passen sollten.
-- =====================================================================

INSERT INTO FESTLEGEN (Wochentag, Musterspeiseplan_ID, SpeisenBezeichnung) VALUES
  ('Montag',     1, 'Spaghetti Bolognese'),
  ('Dienstag',   1, 'Hähnchenbrust mit Reis'),
  ('Mittwoch',   1, 'Menü Klassik'),
  ('Donnerstag', 1, 'Bratkartoffeln'),
  ('Freitag',    1, 'Rote-Linsensuppe'),
  ('Montag',     2, 'Hähnchenbrust mit Reis'),
  ('Dienstag',   2, 'Sondermenü Feiertag'),
  ('Mittwoch',   2, 'Gemüsecurry mit Kokosmilch'),
  ('Freitag',    2, 'Spinat-Knödel mit Sauce'),
  ('Montag',     3, 'Rote-Linsensuppe'),
  ('Montag',     3, 'Kartoffel-Gemüse-Eintopf'),
  ('Mittwoch',   3, 'Vegetarisches Menü'),
  ('Donnerstag', 3, 'Bratkartoffeln'),
  ('Freitag',    3, 'Caesar-Salat');

-- =====================================================================
-- 25 SPEISEPLANELEMENT (14 Zeilen) - konkrete Planung 30.11. bis 18.12.2026
--   Die Elemente passen zeitlich zum Musterplan, den die anbietende Filiale
--   in der jeweiligen Kalenderwoche nutzt (Abschnitt 23), und die zugeord-
--   neten Speisen passen zum Wochentag (Abschnitt 24):
--     Element 1-5   KW 49  Mo-Fr  Filialen 4 und 5  (Plan 1)
--     Element 6-8   KW 49  Mo/Mi/Do  Filiale 6      (Plan 3)
--     Element 9-11  KW 50  Mo-Mi  Filialen 4, 7, 8  (Plan 2)
--     Element 12    KW 51  Mo     Filiale 4         (Plan 3, zwei Speisen)
--     Element 13    KW 51  Mi     Filiale 5         (Plan 2)
--     Element 14    KW 51  Fr     angelegt, aber ohne Speise und ohne
--                    Angebot - Planungsrest, siehe Prüf-Abfrage 12
-- =====================================================================

INSERT INTO SPEISEPLANELEMENT (Portionen, Datum, Element_ID) VALUES
  ( 80, '2026-11-30',  1),
  ( 60, '2026-12-01',  2),
  ( 70, '2026-12-02',  3),
  ( 90, '2026-12-03',  4),
  ( 50, '2026-12-04',  5),
  ( 45, '2026-11-30',  6),
  ( 40, '2026-12-02',  7),
  ( 35, '2026-12-03',  8),
  ( 75, '2026-12-07',  9),
  ( 65, '2026-12-08', 10),
  ( 85, '2026-12-09', 11),
  ( 55, '2026-12-14', 12),
  ( 95, '2026-12-16', 13),
  ( 30, '2026-12-18', 14);

-- =====================================================================
-- 26 ANBIETEN (23 Zeilen) - welches Element in welcher Filiale gilt
-- =====================================================================

INSERT INTO ANBIETEN (Element_ID, Abteilungskennung) VALUES
  (1, 4), (1, 5),
  (2, 4),
  (3, 4), (3, 5),
  (4, 4), (4, 5),
  (5, 4), (5, 5),
  (6, 6),
  (7, 6),
  (8, 6),
  (9, 4), (9, 7), (9, 8),
  (10, 4), (10, 7), (10, 8),
  (11, 4), (11, 7), (11, 8),
  (12, 4),
  (13, 5);

-- =====================================================================
-- 27 ZUSAMMENGESTELLT_AUS (14 Zeilen)
--   Ein Element kann aus mehreren Speisen bestehen (Element 12: Suppe und
--   Eintopf), Menüs zählen als eine Speise, weil ihr Name in SPEISE steht.
--   Jede Speise passt zum Wochentag des Elements im Musterplan der
--   anbietenden Filiale.
-- =====================================================================

INSERT INTO ZUSAMMENGESTELLT_AUS (Element_ID, SpeisenBezeichnung) VALUES
  (1,  'Spaghetti Bolognese'),
  (2,  'Hähnchenbrust mit Reis'),
  (3,  'Menü Klassik'),
  (4,  'Bratkartoffeln'),
  (5,  'Rote-Linsensuppe'),
  (6,  'Rote-Linsensuppe'),
  (7,  'Vegetarisches Menü'),
  (8,  'Bratkartoffeln'),
  (9,  'Hähnchenbrust mit Reis'),
  (10, 'Sondermenü Feiertag'),
  (11, 'Gemüsecurry mit Kokosmilch'),
  (12, 'Rote-Linsensuppe'),
  (12, 'Kartoffel-Gemüse-Eintopf'),
  (13, 'Gemüsecurry mit Kokosmilch');

COMMIT;

-- FK der Zirkularität zurück auf sofortige Prüfung (nicht deferrable).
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
      'ALTER TABLE angestellte ALTER CONSTRAINT %I NOT DEFERRABLE',
      rec.conname);
  END LOOP;
END $$;

-- =====================================================================
-- Prüf-Abfragen. Erwartung: Abfrage 1 meldet "ok" in allen Zeilen,
-- Abfrage 2 bis 8, 10 bis 11 und 13 bis 15 liefern keine Zeile, Abfrage 9
-- und 12 liefern genau die angegebene Zeilenzahl.
-- =====================================================================

-- 1) Zeilenzahl je Tabelle
WITH erwartet(tabellenname, erwartet) AS (VALUES
  ('KANTINENBETREIBER', 3),  ('ANGESTELLTE', 23),        ('ABTEILUNG', 9),
  ('FILIALE', 5),            ('ABTEILUNGSFUNKTION', 5),  ('VERWALTUNG', 4),
  ('ZUTATEN', 18),           ('KATEGORIE', 7),           ('MWST', 5),
  ('RECHNUNG', 10),          ('RECHNUNGSPOSITION', 23),  ('SPEISE', 14),
  ('VERFUEGBARKEIT', 7),     ('MENUE', 5),               ('GERICHT', 9),
  ('WOCHENTAG', 7),          ('MUSTERSPEISEPLAN', 4),    ('SPEISEPLANELEMENT', 14),
  ('QUALIFIKATION', 9),      ('BESTEHEN_AUS', 30),       ('ZUGEHOEREN', 11),
  ('ZUGEORDNET', 8),         ('ANBIETEN', 23),           ('ZUSAMMENGESTELLT_AUS', 14),
  ('ANWESEND_AN', 36),       ('FESTLEGEN', 14),          ('Zubereiten', 7)
), effektiv(tabellenname, anzahl) AS (
  SELECT 'KANTINENBETREIBER', count(*) FROM KANTINENBETREIBER UNION ALL
  SELECT 'ANGESTELLTE',       count(*) FROM ANGESTELLTE       UNION ALL
  SELECT 'ABTEILUNG',         count(*) FROM ABTEILUNG         UNION ALL
  SELECT 'FILIALE',           count(*) FROM FILIALE           UNION ALL
  SELECT 'ABTEILUNGSFUNKTION',count(*) FROM ABTEILUNGSFUNKTION UNION ALL
  SELECT 'VERWALTUNG',        count(*) FROM VERWALTUNG        UNION ALL
  SELECT 'ZUTATEN',           count(*) FROM ZUTATEN           UNION ALL
  SELECT 'KATEGORIE',         count(*) FROM KATEGORIE         UNION ALL
  SELECT 'MWST',              count(*) FROM MWST              UNION ALL
  SELECT 'RECHNUNG',          count(*) FROM RECHNUNG          UNION ALL
  SELECT 'RECHNUNGSPOSITION', count(*) FROM RECHNUNGSPOSITION UNION ALL
  SELECT 'SPEISE',            count(*) FROM SPEISE            UNION ALL
  SELECT 'VERFUEGBARKEIT',    count(*) FROM VERFUEGBARKEIT    UNION ALL
  SELECT 'MENUE',             count(*) FROM MENUE             UNION ALL
  SELECT 'GERICHT',           count(*) FROM GERICHT           UNION ALL
  SELECT 'WOCHENTAG',         count(*) FROM WOCHENTAG         UNION ALL
  SELECT 'MUSTERSPEISEPLAN',  count(*) FROM MUSTERSPEISEPLAN  UNION ALL
  SELECT 'SPEISEPLANELEMENT', count(*) FROM SPEISEPLANELEMENT UNION ALL
  SELECT 'QUALIFIKATION',     count(*) FROM QUALIFIKATION     UNION ALL
  SELECT 'BESTEHEN_AUS',      count(*) FROM BESTEHEN_AUS      UNION ALL
  SELECT 'ZUGEHOEREN',        count(*) FROM ZUGEHOEREN        UNION ALL
  SELECT 'ZUGEORDNET',        count(*) FROM ZUGEORDNET        UNION ALL
  SELECT 'ANBIETEN',          count(*) FROM ANBIETEN          UNION ALL
  SELECT 'ZUSAMMENGESTELLT_AUS', count(*) FROM ZUSAMMENGESTELLT_AUS UNION ALL
  SELECT 'ANWESEND_AN',       count(*) FROM ANWESEND_AN       UNION ALL
  SELECT 'FESTLEGEN',         count(*) FROM FESTLEGEN         UNION ALL
  SELECT 'Zubereiten',        count(*) FROM Zubereiten
)
SELECT e.tabellenname, e.erwartet, a.anzahl,
       CASE WHEN e.erwartet = a.anzahl THEN 'ok' ELSE 'ABWEICHUNG' END AS befund
FROM erwartet e JOIN effektiv a ON a.tabellenname = e.tabellenname
ORDER BY e.tabellenname;

-- 2) Abteilungsleiter arbeitet nicht in der eigenen Abteilung
--    oder der Betreiber des Leiters weicht vom Betreiber der Abteilung ab
SELECT a.Abteilungskennung, a.Abteilungsname, a.PersNr AS leiter
FROM ABTEILUNG a
JOIN ANGESTELLTE p ON p.PersNr = a.PersNr
JOIN ABTEILUNG pa ON pa.Abteilungskennung = p.Abteilungskennung
WHERE p.Abteilungskennung <> a.Abteilungskennung
   OR pa.UmsatzSteuerID <> a.UmsatzSteuerID;

-- 3) Abweichung zwischen Rechnungsort und Ort der abrechnenden Filiale
SELECT r.RechnungsNr, r.Ort AS rechnungsort, f.Ort AS filialort
FROM RECHNUNG r
JOIN FILIALE f ON f.Abteilungskennung = r.Abteilungskennung
WHERE r.Ort <> f.Ort;

-- 4) Rechnungsbetrag ungleich Summe der Positions-Bruttopreise.
--    Toleranz 0.005, weil Bruttopreis und Rechnungsbetrag als DOUBLE
--    PRECISION (Binärkomma) gespeichert sind: 21.80 + 19.60 + 9.50 + 8.40
--    ergibt in Fließkomma-Arithmetik 59.300000000000004. Beträge sollten
--    besser als NUMERIC(10,2) geführt werden.
SELECT r.RechnungsNr, r.Rechnungsbetrag, sum(p.Bruttopreis) AS summe_positionen
FROM RECHNUNG r
JOIN RECHNUNGSPOSITION p ON p.RechnungsNr = r.RechnungsNr
GROUP BY r.RechnungsNr, r.Rechnungsbetrag
HAVING abs(r.Rechnungsbetrag - sum(p.Bruttopreis)) > 0.005;

-- 5) Bruttopreis der Heimatposition passt nicht zu Verkaufspreis x Anzahl
SELECT s.SpeisenBezeichnung, p.RechnungsNr, p.Positionsnummer,
       s.Verkaufspreis * p.Anzahl_Identischer_Speisen AS erwartet,
       p.Bruttopreis
FROM SPEISE s
JOIN RECHNUNGSPOSITION p
  ON p.RechnungsNr = s.RechnungsNr AND p.Positionsnummer = s.Positionsnummer
WHERE abs(s.Verkaufspreis * p.Anzahl_Identischer_Speisen - p.Bruttopreis) > 0.005;

-- 6) Rechnung nutzt einen MwSt-Satz, der am Rechnungsdatum nicht galt
SELECT r.RechnungsNr, r.Datum, m.Steuersatz, m.Startdatum, m.Enddatum
FROM RECHNUNG r
JOIN MWST m ON m.MwST_ID = r.MwST_ID
WHERE r.Datum < m.Startdatum
   OR (m.Enddatum IS NOT NULL AND r.Datum > m.Enddatum);

-- 7) Jemand bereitet an einem Tag zu, an dem er abwesend war
SELECT z.Datum, z.PersNr, a.AbwesnheitsGrund, a.StartAbwesend, a.EndeAbwesend
FROM Zubereiten z
JOIN VERFUEGBARKEIT a ON a.PersNr = z.PersNr
WHERE z.Datum >= a.StartAbwesend
  AND (a.EndeAbwesend IS NULL OR z.Datum <= a.EndeAbwesend);

-- 8) Ausgeschiedene Person ist dennoch als anwesend oder zubereitend erfasst
SELECT 'ANWESEND_AN' AS Quelle, p.PersNr, p.Name, p.EntlassungsDatum
FROM ANWESEND_AN w
JOIN ANGESTELLTE p ON p.PersNr = w.PersNr
WHERE p.EntlassungsDatum IS NOT NULL
UNION ALL
SELECT 'Zubereiten', z.PersNr, p.Name, p.EntlassungsDatum
FROM Zubereiten z
JOIN ANGESTELLTE p ON p.PersNr = z.PersNr
WHERE p.EntlassungsDatum IS NOT NULL;

-- 9) Filiale ohne Plätze, fur die aber Rechnungen existieren (SOLL: 1 Zeile,
--    Filiale 6 wird zum Stichtag umgebaut - fachlicher Widerspruch,
--    Kandidat für eine Nebenbedingung "Plätze > 0, wenn Rechnungen existieren")
SELECT f.Abteilungskennung, f.Ort, f.Anzahl_Plaetze, count(r.RechnungsNr) AS rechnungen
FROM FILIALE f
LEFT JOIN RECHNUNG r ON r.Abteilungskennung = f.Abteilungskennung
WHERE f.Anzahl_Plaetze = 0
GROUP BY f.Abteilungskennung, f.Ort, f.Anzahl_Plaetze
HAVING count(r.RechnungsNr) > 0;

-- 10) Gericht ohne Zutaten
SELECT g.SpeisenBezeichnung
FROM GERICHT g
LEFT JOIN BESTEHEN_AUS b ON b.SpeisenBezeichnung = g.SpeisenBezeichnung
WHERE b.SpeisenBezeichnung IS NULL;

-- 11) Menü ohne zugehöriges Gericht
SELECT m.SpeisenBezeichnung
FROM MENUE m
LEFT JOIN ZUGEHOEREN z ON z.SpeisenBezeichnungM = m.SpeisenBezeichnung
WHERE z.SpeisenBezeichnungM IS NULL;

-- 12) Elemente ohne Speise oder ohne Angebot (SOLL: 1 Zeile, Element 14)
SELECT e.Element_ID, e.Datum, e.Portionen,
       (SELECT count(*) FROM ZUSAMMENGESTELLT_AUS z WHERE z.Element_ID = e.Element_ID) AS speisen,
       (SELECT count(*) FROM ANBIETEN a WHERE a.Element_ID = e.Element_ID) AS angebote
FROM SPEISEPLANELEMENT e
WHERE NOT EXISTS (SELECT 1 FROM ZUSAMMENGESTELLT_AUS z WHERE z.Element_ID = e.Element_ID)
   OR NOT EXISTS (SELECT 1 FROM ANBIETEN a WHERE a.Element_ID = e.Element_ID)
ORDER BY e.Element_ID;

-- 13) Zubereitete Speise, die in der eigenen Filiale am betreffenden Tag nicht
--     angeboten wird (Element + Filiale + Datum + Speise müssen zusammenpassen)
SELECT z.Datum, z.PersNr, p.Name, p.Vorname, p.Abteilungskennung AS eigene_filiale,
       z.SpeisenBezeichnung
FROM Zubereiten z
JOIN ANGESTELLTE p ON p.PersNr = z.PersNr
WHERE NOT EXISTS (
  SELECT 1
  FROM ANBIETEN a
  JOIN SPEISEPLANELEMENT e ON e.Element_ID = a.Element_ID
  JOIN ZUSAMMENGESTELLT_AUS za ON za.Element_ID = e.Element_ID
  WHERE a.Abteilungskennung = p.Abteilungskennung
    AND e.Datum = z.Datum
    AND za.SpeisenBezeichnung = z.SpeisenBezeichnung)
ORDER BY z.Datum;

-- 14) Zubereiten an einem Wochentag, an dem die Person laut ANWESEND_AN
--     regelmäßig nicht arbeitet
SELECT z.Datum, z.PersNr, p.Name, p.Vorname, z.SpeisenBezeichnung
FROM Zubereiten z
JOIN ANGESTELLTE p ON p.PersNr = z.PersNr
WHERE NOT EXISTS (
  SELECT 1 FROM ANWESEND_AN w
  WHERE w.PersNr = z.PersNr
    AND w.WochentagName = CASE extract(isodow FROM z.Datum)::int
                            WHEN 1 THEN 'Montag'     WHEN 2 THEN 'Dienstag'
                            WHEN 3 THEN 'Mittwoch'   WHEN 4 THEN 'Donnerstag'
                            WHEN 5 THEN 'Freitag'    WHEN 6 THEN 'Samstag'
                            ELSE 'Sonntag' END)
ORDER BY z.Datum;

-- 15) Gerichte, die laut Musterplan am betreffenden Tag in der Filiale auf dem
--     Plan stütten, aber als Element nicht angeboten werden
--     (Erwartung: 12 Zeilen - Plan 2 hat keinen Donnerstag, Plan 3 keinen
--     Dienstag, und die Wochen 49 bis 51 sind nicht durchgeplant)
SELECT zuge.Kalenderwoche, zuge.Abteilungskennung AS filiale,
       festl.Wochentag, festl.SpeisenBezeichnung,
       extract(isodow FROM festtag.Datum)::int AS wochentag_nr,
       festtag.Datum
FROM ZUGEORDNET zuge
JOIN FESTLEGEN festl ON festl.Musterspeiseplan_ID = zuge.Musterspeiseplan_ID
CROSS JOIN LATERAL (
  SELECT (date '2026-11-30' + (zuge.Kalenderwoche - 49) * 7
          + (CASE festl.Wochentag
               WHEN 'Montag'     THEN 0 WHEN 'Dienstag'   THEN 1
               WHEN 'Mittwoch'   THEN 2 WHEN 'Donnerstag' THEN 3
               WHEN 'Freitag'    THEN 4 WHEN 'Samstag'    THEN 5
               ELSE 6 END))::date AS Datum
) festtag
WHERE NOT EXISTS (
  SELECT 1
  FROM ANBIETEN a
  JOIN SPEISEPLANELEMENT e ON e.Element_ID = a.Element_ID
  JOIN ZUSAMMENGESTELLT_AUS za ON za.Element_ID = e.Element_ID
  WHERE a.Abteilungskennung = zuge.Abteilungskennung
    AND e.Datum = festtag.Datum
    AND za.SpeisenBezeichnung = festl.SpeisenBezeichnung)
ORDER BY zuge.Kalenderwoche, zuge.Abteilungskennung, festl.Wochentag;

-- =====================================================================
-- Negativbeispiele (absichtlich bewusst AUSKOMMENTIERT).
-- Auskommentierung entfernen und einzeln ausführen, um zu zeigen, dass die
-- CHECK-, FK-, UNIQUE- und PK-Bedingungen greifen. Jede Aussage scheitert
-- mit einer Fehlermeldung.
-- =====================================================================

-- CHECK chk_Geschlecht: value 'x' is not allowed
-- INSERT INTO ANGESTELLTE
--   (PersNr, Name, Vorname, Geschlecht, EinstellungsDatum, EntlassungsDatum, Abteilungskennung)
--   VALUES (1090, 'Negativ', 'CHECK', 'x', '2026-01-01', NULL, 4);

-- CHECK chk_EntlassungsDatum: Entlassung vor Einstellung
-- INSERT INTO ANGESTELLTE
--   (PersNr, Name, Vorname, Geschlecht, EinstellungsDatum, EntlassungsDatum, Abteilungskennung)
--   VALUES (1091, 'Negativ', 'CHECK', 'm', '2026-06-01', '2026-05-31', 4);

-- CHECK chk_Anzahl_Plaetze: negative Platzanzahl
-- INSERT INTO FILIALE (PLZ, Ort, Strasse, HausNr, Anzahl_Plaetze, Abteilungskennung)
--   VALUES ('00000', 'Testort', 'Testweg', '1', -5, 9);

-- CHECK chk_Einkaufspreis: negativer Einkaufspreis
-- INSERT INTO ZUTATEN (Zutaten_ID, Beschreibungstext, Einkaufspreis, Beschreibung_fuer_Zubereitung, Zubereitungszeit)
--   VALUES (91, 'Salz, 1 kg', -0.50, 'Streuen', '1 Minute');

-- CHECK chk_Kalenderwoche: Kalenderwoche 0
-- INSERT INTO ZUGEORDNET (Kalenderwoche, Musterspeiseplan_ID, Abteilungskennung)
--   VALUES (0, 1, 4);

-- CHECK chk_Menge_pro_Portion: negative Menge
-- INSERT INTO BESTEHEN_AUS (Menge_pro_Portion, SpeisenBezeichnung, Zutaten_ID)
--   VALUES (-10, 'Caesar-Salat', 8);

-- FK-Verstoß: neue Speise ohne Referenz auf eine existierende Rechnungsposition
-- (NOT-NULL-FK SPEISE -> RECHNUNGSPOSITION, deshalb ist jede Speise an genau
--  eine Verkaufsposition gebunden)
-- INSERT INTO SPEISE (Verkaufspreis, SpeisenBezeichnung, SpeisenBeschreibung, Positionsnummer, RechnungsNr)
--   VALUES (5.00, 'Ohne Position', 'Scheitert am Fremdschlüssel', 1, 1);

-- FK-Verstoß: Zubereiten durch eine Person, die nicht existiert
-- INSERT INTO Zubereiten (Datum, SpeisenBezeichnung, PersNr)
--   VALUES ('2026-12-14', 'Caesar-Salat', 9999);

-- UNIQUE-Verstoß: Zubereiten hat UNIQUE (PersNr), Person 1004 ist schon eingetragen.
-- Fachlich fragwürdig: damit kann pro Person nur EINE zubereitete Speise
-- (und EINE Kalenderepoche) erfasst werden.
-- INSERT INTO Zubereiten (Datum, SpeisenBezeichnung, PersNr)
--   VALUES ('2026-12-15', 'Caesar-Salat', 1004);

-- PK-Verstoß ZUGEORDNET: Kalenderwoche ist nicht Teil des PK
-- (Musterspeiseplan_ID, Abteilungskennung) - dieselbe Plan-/Filialkombination
-- kann nicht für eine zweite Woche eingetragen werden.
-- INSERT INTO ZUGEORDNET (Kalenderwoche, Musterspeiseplan_ID, Abteilungskennung)
--   VALUES (51, 1, 4);

-- PK-Verstoß FESTLEGEN: PK ist (Musterspeiseplan_ID, SpeisenBezeichnung),
-- deshalb kann ein Gericht je Plan nur an EINEM Wochentag stehen.
-- INSERT INTO FESTLEGEN (Wochentag, Musterspeiseplan_ID, SpeisenBezeichnung)
--   VALUES ('Samstag', 1, 'Spaghetti Bolognese');

-- PK-Verstoß BESTEHEN_AUS: dieselbe Zutat zweimal je Gericht
-- INSERT INTO BESTEHEN_AUS (Menge_pro_Portion, SpeisenBezeichnung, Zutaten_ID)
--   VALUES (5, 'Caesar-Salat', 8);

-- DELETE-Verstoß: Abteilungsleiter kann nicht gelöscht werden, solange
-- ABTEILUNG.PersNr auf ihn zeigt
-- DELETE FROM ANGESTELLTE WHERE PersNr = 1004;

-- DELETE-Verstoß: Gericht löschen, während ein Menü es enthält
-- DELETE FROM GERICHT WHERE SpeisenBezeichnung = 'Caesar-Salat';
