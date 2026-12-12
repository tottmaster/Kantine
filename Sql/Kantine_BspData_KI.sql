-- =====================================================================
-- Kantine – Beispieldatensätze (PostgreSQL)
-- Ausführungsreihenfolge:
--   1. Kantine_Create_Tables_ohneCheck.sql
--   2. Kantine_Alter_Table.sql
--   3. Kantine_Insert_Data.sql   (diese Datei)
--
-- Zirkularität ABTEILUNG <-> ANGESTELLTE:
-- ABTEILUNG.PersNr (Leiter) ist NOT NULL und verweist auf ANGESTELLTE,
-- ANGESTELLTE.Abteilungskennung ist NOT NULL und verweist auf ABTEILUNG.
-- Keine der beiden Tabellen kann zuerst befüllt werden, solange beide
-- FKs sofort geprüft werden. Daher wird der FK von ANGESTELLTE
-- vorübergehend auf "DEFERRABLE INITIALLY DEFERRED" gestellt (Prüfung
-- erst beim COMMIT) und am Ende wieder zurückgesetzt.
-- Reihenfolge der Inserts: ANGESTELLTE -> ABTEILUNG.
-- =====================================================================

ALTER TABLE ANGESTELLTE
  ALTER CONSTRAINT angestellte_abteilungskennung_fkey DEFERRABLE INITIALLY DEFERRED;

BEGIN;

-- ---------------------------------------------------------------------
-- Organisation
-- ---------------------------------------------------------------------

INSERT INTO KANTINENBETREIBER (Name, UmsatzSteuerID) VALUES
  ('Gourmet Catering GmbH',      'DE123456789'),
  ('Frischküche Rhein-Main AG',  'DE987654321');

-- Angestellte zuerst (FK auf ABTEILUNG wird erst beim COMMIT geprüft)
-- Abteilung 1-3 = Verwaltung, 4-6 = Filialen
INSERT INTO ANGESTELLTE
  (PersNr, Name, Vorname, Geschlecht, EinstellungsDatum, EntlassungsDatum, Abteilungskennung) VALUES
  -- Abteilungsleiter
  (1001, 'Müller',   'Anna',      'w', '2015-03-01', NULL,         1),
  (1002, 'Schneider','Thomas',    'm', '2016-07-15', NULL,         2),
  (1003, 'Fischer',  'Julia',     'w', '2018-01-10', NULL,         3),
  (1004, 'Weber',    'Michael',   'm', '2017-05-02', NULL,         4),
  (1005, 'Wagner',   'Sabine',    'w', '2019-09-01', NULL,         5),
  (1006, 'Becker',   'Jonas',     'm', '2020-02-17', NULL,         6),
  -- weitere Angestellte
  (1007, 'Hoffmann', 'Lena',      'w', '2021-04-01', NULL,         4),
  (1008, 'Schulz',   'Markus',    'm', '2019-11-11', '2024-06-30', 4),  -- entlassen
  (1009, 'Koch',     'Svenja',    'd', '2022-08-01', NULL,         5),
  (1010, 'Richter',  'Daniel',    'm', '2020-10-05', NULL,         5),
  (1011, 'Klein',    'Laura',     'w', '2023-01-16', NULL,         6),
  (1012, 'Wolf',     'Sebastian', 'm', '2018-06-01', NULL,         6),
  (1013, 'Neumann',  'Eva',       'w', '2021-09-01', NULL,         1),
  (1014, 'Schwarz',  'Alex',      'd', '2022-03-01', NULL,         3);

-- Jede Abteilung hat genau einen Leiter (PersNr), jeder Leiter leitet nur eine Abteilung
INSERT INTO ABTEILUNG
  (Abteilungskennung, Abteilungsname, AbteilungsBeschreibung, PersNr, UmsatzSteuerID) VALUES
  (1, 'Zentrale Verwaltung',   'Geschäftsführung und Organisation des Betreibers', 1001, 'DE123456789'),
  (2, 'Personalwesen',         NULL,                                               1002, 'DE123456789'),
  (3, 'Einkauf und Logistik',  'Beschaffung von Zutaten und Lieferantenmanagement', 1003, 'DE987654321'),
  (4, 'Kantine Hauptbahnhof',  'Große Kantine mit Schnellausgabe',                 1004, 'DE123456789'),
  (5, 'Kantine Campus Nord',   'Kantine für Studierende und Mitarbeitende',        1005, 'DE123456789'),
  (6, 'Kantine Rathaus',       NULL,                                               1006, 'DE987654321');

INSERT INTO FILIALE (PLZ, Ort, Strasse, HausNr, Anzahl_Plaetze, Abteilungskennung) VALUES
  ('60329', 'Frankfurt am Main', 'Am Hauptbahnhof', '1',  150, 4),
  ('55128', 'Mainz',             'Campusallee',     '7a', 200, 5),
  ('55543', 'Bad Kreuznach',     'Rathausplatz',    '3',   80, 6);

INSERT INTO ABTEILUNGSFUNKTION (FunktionsNr, FunktionsBeschreibung) VALUES
  (1, 'Zentrale Leitung und Geschäftsführung'),
  (2, 'Personalverwaltung und Lohnbuchhaltung'),
  (3, 'Einkauf und Lieferantenmanagement');

INSERT INTO VERWALTUNG (FunktionsNr, Abteilungskennung) VALUES
  (1, 1),
  (2, 2),
  (3, 3);

-- ---------------------------------------------------------------------
-- Personal
-- ---------------------------------------------------------------------

INSERT INTO QUALIFIKATION (ZertifikatsNr, Name, Beschreibung, PersNr) VALUES
  (90001, 'Hygieneschulung',    'Belehrung nach Infektionsschutzgesetz',      1007),
  (90002, 'Küchenmeister',      'Geprüfter Küchenmeister (IHK)',              1004),
  (90003, 'Hygieneschulung',    'Belehrung nach Infektionsschutzgesetz',      1009),
  (90004, 'Ersthelfer',         'Betrieblicher Ersthelfer',                   1009),
  (90005, 'Koch (IHK)',         'Abgeschlossene Ausbildung zum Koch',         1010),
  (90006, 'Allergenmanagement', 'Schulung zur Allergenkennzeichnung',         1012);

INSERT INTO VERFUEGBARKEIT (AbwesnheitsGrund, StartAbwesend, EndeAbwesend, Plan_ID, PersNr) VALUES
  ('Jahresurlaub', '2026-12-21', '2026-12-31', 1, 1007),
  ('Krankheit',    '2026-11-23', '2026-11-27', 2, 1010),
  ('Fortbildung',  '2026-12-18', '2026-12-18', 3, 1004),
  ('Elternzeit',   '2026-10-01', NULL,         4, 1011);  -- Ende noch offen

INSERT INTO WOCHENTAG (WochentagName) VALUES
  ('Montag'), ('Dienstag'), ('Mittwoch'), ('Donnerstag'),
  ('Freitag'), ('Samstag'), ('Sonntag');

INSERT INTO ANWESEND_AN (WochentagName, PersNr) VALUES
  ('Montag',     1007), ('Dienstag',   1007), ('Mittwoch',   1007),
  ('Montag',     1009), ('Mittwoch',   1009), ('Freitag',    1009),
  ('Dienstag',   1010), ('Donnerstag', 1010),
  ('Montag',     1012), ('Dienstag',   1012), ('Mittwoch',   1012),
  ('Donnerstag', 1012), ('Freitag',    1012),
  ('Mittwoch',   1004), ('Donnerstag', 1004);

-- ---------------------------------------------------------------------
-- Zutaten, Kategorien
-- ---------------------------------------------------------------------

INSERT INTO ZUTATEN
  (Zutaten_ID, Beschreibungstext, Einkaufspreis, Beschreibung_fuer_Zubereitung, Zubereitungszeit) VALUES
  (1,  'Rinderhackfleisch, 1 kg',        9.50, 'Krümelig anbraten',                  '10 Minuten'),
  (2,  'Spaghetti, 1 kg',                2.20, 'In Salzwasser al dente kochen',      '9 Minuten'),
  (3,  'Passierte Tomaten, 1 Dose',      0.99, 'Mit Gewürzen einköcheln',            '20 Minuten'),
  (4,  'Zwiebeln, 1 kg',                 1.30, 'Würfeln und glasig dünsten',         '5 Minuten'),
  (5,  'Hähnchenbrustfilet, 1 kg',       8.90, 'Marinieren und braten',              '12 Minuten'),
  (6,  'Basmatireis, 1 kg',              2.80, 'Im Verhältnis 1:2 kochen',           '15 Minuten'),
  (7,  'Kartoffeln, 1 kg',               1.10, 'Kochen, abkühlen, in Scheiben braten','25 Minuten'),
  (8,  'Römersalat, 1 Kopf',             1.20, 'Waschen und zupfen',                 '3 Minuten'),
  (9,  'Hauseigene Gewürzmischung',      NULL, 'Direkt zum Würzen verwenden',        '1 Minute'),  -- Preis unbekannt
  (10, 'Rote Linsen, 1 kg',              3.10, 'Weich kochen',                       '15 Minuten'),
  (11, 'Kokosmilch, 400 ml',             1.50, 'Zum Ablöschen verwenden',            '2 Minuten');

INSERT INTO KATEGORIE (KategorieName, KategrieBeschreibung) VALUES
  ('Hauptgericht', 'Warme Hauptspeisen mit Fleisch oder Fisch'),
  ('Suppe',        NULL),
  ('Salat',        'Frische Salate als Haupt- oder Beilage'),
  ('Vegetarisch',  'Gerichte ohne Fleisch und Fisch'),
  ('Dessert',      NULL);  -- bisher ohne Gericht

-- ---------------------------------------------------------------------
-- Abrechnung (vor SPEISE, da SPEISE auf RECHNUNGSPOSITION verweist)
-- ---------------------------------------------------------------------

INSERT INTO MWST (MwST_ID, Steuersatz, Startdatum, Enddatum) VALUES
  (1, 19.0, '2007-01-01', '2020-06-30'),
  (2, 16.0, '2020-07-01', '2020-12-31'),
  (3, 19.0, '2021-01-01', NULL),
  (4,  7.0, '2021-01-01', NULL);

INSERT INTO RECHNUNG
  (Rechnungsbetrag, RechnungsNr, Datum, Ort, Zahlart, MwST_ID, Abteilungskennung) VALUES
  (36.80, 5001, '2026-11-02', 'Frankfurt am Main', 'Karte',       4, 4),
  (27.20, 5002, '2026-11-03', 'Mainz',             'Bar',         4, 5),
  (34.90, 5003, '2026-11-10', 'Bad Kreuznach',     'Überweisung', 3, 6);

-- Bruttopreis = Anzahl_Identischer_Speisen * Verkaufspreis der zugehörigen Speise
INSERT INTO RECHNUNGSPOSITION
  (Positionsnummer, Anzahl_Identischer_Speisen, Bruttopreis, RechnungsNr) VALUES
  (1, 2, 15.00, 5001),   -- 2 x Spaghetti Bolognese
  (2, 1,  8.90, 5001),   -- 1 x Hähnchen-Curry mit Reis
  (3, 1, 12.90, 5001),   -- 1 x Menü Klassik
  (1, 3, 13.50, 5002),   -- 3 x Rote Linsensuppe
  (2, 1,  6.90, 5002),   -- 1 x Caesar Salad
  (3, 1,  6.80, 5002),   -- 1 x Bratkartoffelpfanne
  (1, 2, 25.00, 5003),   -- 2 x Menü Asia
  (2, 1,  9.90, 5003);   -- 1 x Menü Vegetarisch

-- ---------------------------------------------------------------------
-- Speisen (Supertyp) mit Untertypen GERICHT und MENUE
-- ---------------------------------------------------------------------

INSERT INTO SPEISE
  (Verkaufspreis, SpeisenBezeichnung, SpeisenBeschreibung, Positionsnummer, RechnungsNr) VALUES
  ( 7.50, 'Spaghetti Bolognese',      'Spaghetti mit klassischer Hackfleischsoße',      1, 5001),
  ( 8.90, 'Hähnchen-Curry mit Reis',  'Mildes Curry mit Kokosmilch und Basmatireis',    2, 5001),
  (12.90, 'Menü Klassik',             'Spaghetti Bolognese und Caesar Salad',           3, 5001),
  ( 4.50, 'Rote Linsensuppe',         'Cremige Suppe aus roten Linsen',                 1, 5002),
  ( 6.90, 'Caesar Salad',             'Römersalat mit gebratener Hähnchenbrust',        2, 5002),
  ( 6.80, 'Bratkartoffelpfanne',      'Knusprige Bratkartoffeln mit Zwiebeln',          3, 5002),
  (12.50, 'Menü Asia',                'Hähnchen-Curry mit Reis und Rote Linsensuppe',   1, 5003),
  ( 9.90, 'Menü Vegetarisch',         'Rote Linsensuppe und Bratkartoffelpfanne',       2, 5003);

INSERT INTO GERICHT
  (Beschreibung_fuer_Zubereitung, ZubereitungsZeit, KategorieName, SpeisenBezeichnung) VALUES
  ('Hackfleisch mit Zwiebeln anbraten, Tomaten zugeben, Spaghetti kochen und vermengen.', '30 Minuten', 'Hauptgericht', 'Spaghetti Bolognese'),
  ('Hähnchen anbraten, mit Kokosmilch ablöschen und würzen, Reis separat kochen.',        '35 Minuten', 'Hauptgericht', 'Hähnchen-Curry mit Reis'),
  ('Linsen mit Zwiebeln und Kokosmilch weich kochen und pürieren.',                       '25 Minuten', 'Suppe',        'Rote Linsensuppe'),
  ('Salat zupfen, Hähnchen braten, mit Dressing anrichten.',                              '15 Minuten', 'Salat',        'Caesar Salad'),
  ('Kartoffeln kochen, in Scheiben schneiden und mit Zwiebeln knusprig braten.',          '30 Minuten', 'Vegetarisch',  'Bratkartoffelpfanne');

INSERT INTO MENUE (SpeisenBezeichnung) VALUES
  ('Menü Klassik'),
  ('Menü Asia'),
  ('Menü Vegetarisch');

-- Menge in Gramm bzw. Milliliter pro Portion
INSERT INTO BESTEHEN_AUS (Menge_pro_Portion, SpeisenBezeichnung, Zutaten_ID) VALUES
  (120, 'Spaghetti Bolognese',     1),
  (100, 'Spaghetti Bolognese',     2),
  (150, 'Spaghetti Bolognese',     3),
  ( 30, 'Spaghetti Bolognese',     4),
  (  5, 'Spaghetti Bolognese',     9),
  (150, 'Hähnchen-Curry mit Reis', 5),
  ( 80, 'Hähnchen-Curry mit Reis', 6),
  (100, 'Hähnchen-Curry mit Reis', 11),
  ( 30, 'Hähnchen-Curry mit Reis', 4),
  (  5, 'Hähnchen-Curry mit Reis', 9),
  ( 60, 'Rote Linsensuppe',        10),
  ( 30, 'Rote Linsensuppe',        4),
  ( 50, 'Rote Linsensuppe',        11),
  (  3, 'Rote Linsensuppe',        9),
  (100, 'Caesar Salad',            8),
  ( 80, 'Caesar Salad',            5),
  (250, 'Bratkartoffelpfanne',     7),
  ( 40, 'Bratkartoffelpfanne',     4);

-- Menü besteht aus Gerichten (Rote Linsensuppe ist in zwei Menüs enthalten)
INSERT INTO ZUGEHOEREN (SpeisenBezeichnungG, SpeisenBezeichnungM) VALUES
  ('Spaghetti Bolognese',     'Menü Klassik'),
  ('Caesar Salad',            'Menü Klassik'),
  ('Hähnchen-Curry mit Reis', 'Menü Asia'),
  ('Rote Linsensuppe',        'Menü Asia'),
  ('Rote Linsensuppe',        'Menü Vegetarisch'),
  ('Bratkartoffelpfanne',     'Menü Vegetarisch');

-- Wer bereitet welche Speise an welchem Datum zu (je Angestellter höchstens ein Eintrag, UNIQUE(PersNr))
INSERT INTO Zubereiten (Datum, SpeisenBezeichnung, PersNr) VALUES
  ('2026-12-14', 'Spaghetti Bolognese',     1007),
  ('2026-12-14', 'Hähnchen-Curry mit Reis', 1009),
  ('2026-12-15', 'Rote Linsensuppe',        1010),
  ('2026-12-16', 'Bratkartoffelpfanne',     1012),
  ('2026-12-16', 'Caesar Salad',            1004);

-- ---------------------------------------------------------------------
-- Speisepläne
-- ---------------------------------------------------------------------

INSERT INTO MUSTERSPEISEPLAN (Musterspeiseplan_ID, MuSPBeschreibung) VALUES
  (1, 'Standardwoche Klassik'),
  (2, 'Standardwoche International'),
  (3, 'Vegetarische Woche');

-- Welche Filiale nutzt welchen Musterplan in welcher Kalenderwoche
INSERT INTO ZUGEORDNET (Kalenderwoche, Musterspeiseplan_ID, Abteilungskennung) VALUES
  (50, 1, 4),
  (50, 1, 5),
  (51, 3, 5),
  (51, 2, 6),
  (52, 2, 4);

-- Welche Speise steht im Musterplan an welchem Wochentag
INSERT INTO FESTLEGEN (Wochentag, Musterspeiseplan_ID, SpeisenBezeichnung) VALUES
  ('Montag',     1, 'Spaghetti Bolognese'),
  ('Dienstag',   1, 'Hähnchen-Curry mit Reis'),
  ('Mittwoch',   1, 'Menü Klassik'),
  ('Donnerstag', 1, 'Bratkartoffelpfanne'),
  ('Freitag',    1, 'Rote Linsensuppe'),
  ('Montag',     2, 'Hähnchen-Curry mit Reis'),
  ('Mittwoch',   2, 'Menü Asia'),
  ('Freitag',    2, 'Caesar Salad'),
  ('Montag',     3, 'Rote Linsensuppe'),
  ('Dienstag',   3, 'Bratkartoffelpfanne'),
  ('Mittwoch',   3, 'Menü Vegetarisch');

-- Konkrete Speiseplanelemente (14.-16.12.2026 = Montag bis Mittwoch)
INSERT INTO SPEISEPLANELEMENT (Portionen, Datum, Element_ID) VALUES
  ( 80, '2026-12-14', 1),
  ( 60, '2026-12-14', 2),
  ( 45, '2026-12-15', 3),
  (100, '2026-12-16', 4),
  ( 30, '2026-12-16', 5);

INSERT INTO ZUSAMMENGESTELLT_AUS (Element_ID, SpeisenBezeichnung) VALUES
  (1, 'Spaghetti Bolognese'),
  (2, 'Menü Asia'),
  (3, 'Hähnchen-Curry mit Reis'),
  (4, 'Menü Klassik'),
  (5, 'Rote Linsensuppe'),            -- Element mit zwei Speisen
  (5, 'Bratkartoffelpfanne');

-- Welche Filiale bietet welches Element an
INSERT INTO ANBIETEN (Element_ID, Abteilungskennung) VALUES
  (1, 4), (1, 5),
  (2, 6),
  (3, 4), (3, 5),
  (4, 4), (4, 5), (4, 6),
  (5, 6);

COMMIT;  -- hier wird der zurückgestellte FK ANGESTELLTE -> ABTEILUNG geprüft

-- FK wieder auf Standardverhalten (sofortige Prüfung) zurücksetzen
ALTER TABLE ANGESTELLTE
  ALTER CONSTRAINT angestellte_abteilungskennung_fkey NOT DEFERRABLE;