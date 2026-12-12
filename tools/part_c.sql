
-- =====================================================================
-- 14 RECHNUNG (10 Zeilen)
--   Ort = Ort der zugehoerigen Filiale, Rechnungsbetrag = Summe der
--   Bruttopreise aller Positionen dieser Rechnung (Pruef-Abfrage 4).
--   MwST_ID 3 = 19 % auf die Pachtleistung 9007, sonst 7 % (MwST_ID 4).
-- =====================================================================

INSERT INTO RECHNUNG
  (Rechnungsbetrag, RechnungsNr, Datum, Ort, Zahlart, MwST_ID, Abteilungskennung) VALUES
  (37.60, 9001, '2026-11-30', 'Ludwigshafen am Main', 'Bar',          4, 4),
  (34.50, 9002, '2026-12-01', 'Ludwigshafen am Main', 'Bar',          4, 4),
  (59.30, 9003, '2026-12-02', 'Mainz',                'Karte',        4, 5),
  (36.60, 9004, '2026-12-03', 'Mainz',                'Ueberweisung', 4, 5),
  (46.20, 9005, '2026-12-04', 'Frankenthal (Pfalz)',  'Mittagscard',  4, 6),
  (41.90, 9006, '2026-12-07', 'Mainz-Kastel',         'Bar',          4, 7),
  (30.00, 9007, '2026-12-08', 'Ruesselsheim am Main', 'EC-Karte',     3, 8),
  (15.00, 9008, '2026-12-09', 'Ludwigshafen am Main', 'Bar',          4, 4),
  (13.80, 9009, '2026-12-10', 'Mainz',                'Karte',        4, 5),
  (15.40, 9010, '2026-12-11', 'Ruesselsheim am Main', 'Bar',          4, 8);

-- =====================================================================
-- 15 RECHNUNGSPOSITION (23 Zeilen)
--   Bruttopreis = Anzahl_Identischer_Speisen * Verkaufspreis.
--   Die 14 mit '-- Heimat:' markierten Positionen sind die von SPEISE
--   referenzierten Positionen (jede Speise genau eine). Die uebrigen
--   9 Positionen waren Verkaufspositionen ohne Speisen-Stammdatensatz
--   (Getraenke, Pauschalen) - ein Modellierungsloch, das durch den
--   NOT-NULL-FK SPEISE -> RECHNUNGSPOSITION sichtbar wird.
-- =====================================================================

INSERT INTO RECHNUNGSPOSITION
  (Positionsnummer, Anzahl_Identischer_Speisen, Bruttopreis, RechnungsNr) VALUES
  (1, 2, 15.00, 9001),   -- Heimat: Spaghetti Bolognese (2 x 7.50)
  (2, 1,  6.90, 9001),   -- Heimat: Caesar-Salat
  (3, 3, 13.50, 9001),   -- Heimat: Rote-Linsensuppe (3 x 4.50)
  (4, 1,  2.20, 9001),   -- Espresso, kein Stammdatensatz
  (1, 4, 16.80, 9002),   -- Heimat: Bratkartoffeln (4 x 4.20)
  (2, 1, 13.90, 9002),   -- Heimat: Menue Klassik
  (3, 2,  3.80, 9002),   -- Mineralwasser (2 x 1.90), kein Stammdatensatz
  (1, 2, 21.80, 9003),   -- Heimat: Haehnchenbrust mit Reis (2 x 10.90)
  (2, 2, 19.60, 9003),   -- Heimat: Gemuesecurry mit Kokosmilch (2 x 9.80)
  (3, 1,  9.50, 9003),   -- Heimat: Spinat-Knoedel mit Sauce
  (4, 2,  8.40, 9003),   -- Heimat: Apfel-Zimt-Dessert (2 x 4.20)
  (1, 2, 25.80, 9004),   -- Heimat: Menue Asia (2 x 12.90)
  (2, 2, 10.80, 9004),   -- Heimat: Kartoffel-Gemuese-Eintopf (2 x 5.40)
  (1, 2, 23.00, 9005),   -- Heimat: Vegetarisches Menue (2 x 11.50)
  (2, 1, 16.80, 9005),   -- Heimat: Familienmenue
  (3, 2,  6.40, 9005),   -- Brotzeit-Teller (2 x 3.20), kein Stammdatensatz
  (1, 2, 37.00, 9006),   -- Heimat: Sondermenue Feiertag (2 x 18.50)
  (2, 1,  4.90, 9006),   -- Beilagensalat, kein Stammdatensatz
  (1, 1, 30.00, 9007),   -- Pauschale Betriebsfeier, kein Stammdatensatz
  (1, 2, 15.00, 9008),   -- Spaghetti Bolognese erneut verkauft (2 x 7.50)
  (1, 2, 13.80, 9009),   -- Caesar-Salat erneut verkauft (2 x 6.90)
  (1, 1, 10.90, 9010),   -- Haehnchenbrust mit Reis erneut verkauft
  (2, 1,  4.50, 9010);   -- Rote-Linsensuppe erneut verkauft

-- =====================================================================
-- 16 SPEISE (14 Zeilen, Supertyp) - 9 Gerichte + 5 Menues
--   SpeisenBezeichnung ist durchgaengig <= 26 Zeichen (BESTEHEN_AUS ist
--   nur VARCHAR(30)). Positionsnummer/RechnungsNr zeigen auf die je-
--   weilige Heimatposition aus Abschnitt 15.
-- =====================================================================

INSERT INTO SPEISE
  (Verkaufspreis, SpeisenBezeichnung, SpeisenBeschreibung, Positionsnummer, RechnungsNr) VALUES
  ( 7.50, 'Spaghetti Bolognese',        'Spaghetti mit Tomaten-Hackfleischsoße',              1, 9001),
  ( 6.90, 'Caesar-Salat',               'Römersalat mit Hähnchenbrust und Joghurtsoße',       2, 9001),
  ( 4.50, 'Rote-Linsensuppe',           'Cremige Linsensuppe mit Kokosmilch',                 3, 9001),
  ( 4.20, 'Bratkartoffeln',             'Kartoffelscheiben mit Zwiebeln, knusprig gebraten',  1, 9002),
  (13.90, 'Menue Klassik',              'Hauptgericht und Salat im Kombinationspreis',        2, 9002),
  (10.90, 'Haehnchenbrust mit Reis',    'Gebratene Hähnchenbrust mit Basmatireis',            1, 9003),
  ( 9.80, 'Gemuesecurry mit Kokosmilch','Brokkoli und Möhren in Kokoscurry mit Reis',         2, 9003),
  ( 9.50, 'Spinat-Knoedel mit Sauce',   'Spinatknödel mit Joghurtsoße',                       3, 9003),
  ( 4.20, 'Apfel-Zimt-Dessert',         'Apfelmus mit Zimt, kalt serviert',                   4, 9003),
  (12.90, 'Menue Asia',                 'Gemüsecurry und Linsensuppe als Kombination',        1, 9004),
  ( 5.40, 'Kartoffel-Gemuese-Eintopf',  'Eintopf mit Kartoffeln und Möhren in Brühe',         2, 9004),
  (11.50, 'Vegetarisches Menue',        'Eintopf und Bratkartoffeln als Kombination',         1, 9005),
  (16.80, 'Familienmenue',              'Knödel, Suppe und Dessert für die ganze Belegschaft',2, 9005),
  (18.50, 'Sondermenue Feiertag',       'Festtagsmenue mit Hauptgang und Dessert',            1, 9006);

-- =====================================================================
-- 17 GERICHT (9 Zeilen, Untertyp von SPEISE)
-- =====================================================================

INSERT INTO GERICHT
  (Beschreibung_fuer_Zubereitung, ZubereitungsZeit, KategorieName, SpeisenBezeichnung) VALUES
  ('Hackfleisch mit Zwiebeln anbraten, Tomaten und Gewuerze zugeben, 20 Minuten schmoren. Spaghetti separat kochen, anrichten.', '30 Minuten', 'Hauptgericht', 'Spaghetti Bolognese'),
  ('Hähnchenbrust würzen, braten und mit Brühe ablöschen, Reis quellen lassen, getrennt anrichten.',                            '35 Minuten', 'Hauptgericht', 'Haehnchenbrust mit Reis'),
  ('Linsen mit Möhren und Brühe weich kochen, pürieren, mit Kokosmilch abschmecken.',                                           '25 Minuten', 'Suppe',        'Rote-Linsensuppe'),
  ('Römersalat waschen und in Streifen schneiden, Hähnchenbrust braten, mit Joghurtsoße servieren.',                            '15 Minuten', 'Salat',        'Caesar-Salat'),
  ('Kartoffeln kochen, pellen, in Scheiben schneiden und mit Zwiebeln knusprig braten.',                                        '30 Minuten', 'Beilage',      'Bratkartoffeln'),
  ('Brokkoli und Möhren garen, in Kokosmilch mit Gewuerzen abschmecken, Reis separat kochen.',                                  '40 Minuten', 'Vegetarisch',  'Gemuesecurry mit Kokosmilch'),
  ('Kartoffeln und Möhren in Bruehe 20 Minuten kochen, mit Pfeffer abschmecken.',                                               '35 Minuten', 'Suppe',        'Kartoffel-Gemuese-Eintopf'),
  ('Apfelmus mit Zimt abschmecken, in Schalen fuellen und kuehl stellen.',                                                      '10 Minuten', 'Dessert',      'Apfel-Zimt-Dessert'),
  ('Knödel aus Halbmasse formen, im Salzwasser ziehen, mit Spinat und Joghurtsoße anrichten.',                                  '45 Minuten', 'Hauptgericht', 'Spinat-Knoedel mit Sauce');

-- =====================================================================
-- 18 MENUE (5 Zeilen, Untertyp von SPEISE)
-- =====================================================================

INSERT INTO MENUE (SpeisenBezeichnung) VALUES
  ('Menue Klassik'),
  ('Menue Asia'),
  ('Vegetarisches Menue'),
  ('Familienmenue'),
  ('Sondermenue Feiertag');

-- =====================================================================
-- 19 ZUGEHOEREN (11 Zeilen) - Menue besteht aus Gerichten
--   Rote-Linsensuppe und Apfel-Zimt-Dessert kommen in zwei Menues vor.
-- =====================================================================

INSERT INTO ZUGEHOEREN (SpeisenBezeichnungG, SpeisenBezeichnungM) VALUES
  ('Spaghetti Bolognese',        'Menue Klassik'),
  ('Caesar-Salat',               'Menue Klassik'),
  ('Gemuesecurry mit Kokosmilch','Menue Asia'),
  ('Rote-Linsensuppe',           'Menue Asia'),
  ('Kartoffel-Gemuese-Eintopf',  'Vegetarisches Menue'),
  ('Bratkartoffeln',             'Vegetarisches Menue'),
  ('Spinat-Knoedel mit Sauce',   'Familienmenue'),
  ('Rote-Linsensuppe',           'Familienmenue'),
  ('Apfel-Zimt-Dessert',         'Familienmenue'),
  ('Haehnchenbrust mit Reis',    'Sondermenue Feiertag'),
  ('Apfel-Zimt-Dessert',         'Sondermenue Feiertag');

-- =====================================================================
-- 20 BESTEHEN_AUS (30 Zeilen) - Menge in Gramm bzw. Milliliter je Portion
--   Menues haben hier keine Eintraege, der FK zeigt nur auf GERICHT.
-- =====================================================================

INSERT INTO BESTEHEN_AUS (Menge_pro_Portion, SpeisenBezeichnung, Zutaten_ID) VALUES
  (120, 'Spaghetti Bolognese',        1),
  (100, 'Spaghetti Bolognese',        2),
  (150, 'Spaghetti Bolognese',        3),
  ( 30, 'Spaghetti Bolognese',        4),
  (  3, 'Spaghetti Bolognese',        9),
  (180, 'Haehnchenbrust mit Reis',    5),
  ( 80, 'Haehnchenbrust mit Reis',    6),
  ( 20, 'Haehnchenbrust mit Reis',    4),
  ( 60, 'Haehnchenbrust mit Reis',   18),
  ( 60, 'Rote-Linsensuppe',          10),
  ( 30, 'Rote-Linsensuppe',           4),
  (200, 'Rote-Linsensuppe',          14),
  ( 50, 'Rote-Linsensuppe',          11),
  ( 80, 'Caesar-Salat',               8),
  ( 60, 'Caesar-Salat',               5),
  ( 40, 'Caesar-Salat',              18),
  (250, 'Bratkartoffeln',             7),
  ( 40, 'Bratkartoffeln',             4),
  (100, 'Gemuesecurry mit Kokosmilch',15),
  ( 80, 'Gemuesecurry mit Kokosmilch',16),
  (120, 'Gemuesecurry mit Kokosmilch',11),
  ( 80, 'Gemuesecurry mit Kokosmilch', 6),
  (  4, 'Gemuesecurry mit Kokosmilch', 9),
  (150, 'Kartoffel-Gemuese-Eintopf',  7),
  ( 80, 'Kartoffel-Gemuese-Eintopf', 16),
  (250, 'Kartoffel-Gemuese-Eintopf', 14),
  (150, 'Apfel-Zimt-Dessert',        17),
  (100, 'Spinat-Knoedel mit Sauce',  12),
  (120, 'Spinat-Knoedel mit Sauce',  13),
  ( 60, 'Spinat-Knoedel mit Sauce',  18);

-- =====================================================================
-- 21 Zubereiten (7 Zeilen)
--   UNIQUE (PersNr): jeder Angestellte nur einmal eingetragen.
--   Ausgeschiedene Personen (1007, 1008, 1018) sind bewusst nicht beteiligt.
--   Jede Zeile passt zu einem konkreten Speiseplanelement: Datum = Datum des
--   Elements, Person arbeitet regelmaessig an diesem Wochentag (ANWESEND_AN)
--   und gehoert zu einer Filiale, die dieses Element anbietet (ANBIETEN).
--   Pruef-Abfrage 13 und 14 bestaetigen das.
-- =====================================================================

INSERT INTO Zubereiten (Datum, SpeisenBezeichnung, PersNr) VALUES
  ('2026-11-30', 'Spaghetti Bolognese',        1004),   -- F1, Mo, Element 1
  ('2026-12-02', 'Vegetarisches Menue',        1011),   -- F3, Mi, Element 7
  ('2026-12-03', 'Bratkartoffeln',             1012),   -- F1, Do, Element 4
  ('2026-12-07', 'Haehnchenbrust mit Reis',    1013),   -- F4, Mo, Element 9
  ('2026-12-08', 'Sondermenue Feiertag',       1016),   -- F5, Di, Element 10
  ('2026-12-09', 'Gemuesecurry mit Kokosmilch',1021),   -- F5, Mi, Element 11
  ('2026-12-14', 'Rote-Linsensuppe',           1009);   -- F1, Mo, Element 12
