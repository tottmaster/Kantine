
-- =====================================================================
-- 7 QUALIFIKATION (9 Zeilen)
--   30009 betrifft einen entlassenen Angestellten (historischer Nachweis).
-- =====================================================================

INSERT INTO QUALIFIKATION (ZertifikatsNr, Name, Beschreibung, PersNr) VALUES
  (30001, 'Koch',                   'Abgeschlossene Ausbildung zum Koch (IHK)',      1004),
  (30002, 'Kuechenhilfe',           'Angelernte Kraft in der Produktion',            1009),
  (30003, 'Essensausteiler',        'Ausgabe der Speisen an der Theke',              1012),
  (30004, 'Kassierer',              'Kassenfuehrung und Tagesabschluss',             1010),
  (30005, 'Personalsachbearbeiter', 'Vertraege, Urlaubsplanung, Meldewesen',         1002),
  (30006, 'Einkaeufer',             'Bestellwesen und Lieferantenverhandlung',       1003),
  (30007, 'Buchhalter',             'Debitoren-, Kreditoren- und Anlagenbuchhaltung',1023),
  (30008, 'Koch',                   'Gepruefter Koch- und Kuechenmeister (IHK)',     1013),
  (30009, 'Kassierer',              'Kassenfuehrung (Nachweis, Person ausgeschieden)',1018);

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
--   Zutat 9 ohne Einkaufspreis (darf NULL, CHECK Einkaufspreis >= 0 prueft
--   nur befuellte Werte). Zubereitungszeit ist TEXT, keine Zahl.
-- =====================================================================

INSERT INTO ZUTATEN
  (Zutaten_ID, Beschreibungstext, Einkaufspreis, Beschreibung_fuer_Zubereitung, Zubereitungszeit) VALUES
  (1,  'Rinderhackfleisch, 1 kg',           9.50, 'In der Pfanne kruemelig anbraten',            '10 Minuten'),
  (2,  'Spaghetti, 1 kg',                   2.20, 'In Salzwasser bissfest kochen',               '9 Minuten'),
  (3,  'Passierte Tomaten, 700 g Glas',     1.80, 'Mit Kraeutern einkoecheln',                   '20 Minuten'),
  (4,  'Zwiebeln, 1 kg',                    1.30, 'Schaelen und fein wuerfeln',                  '6 Minuten'),
  (5,  'Haehnchenbrustfilet, 1 kg',         8.90, 'Wuerzen und in der Pfanne braten',            '12 Minuten'),
  (6,  'Basmatireis, 1 kg',                 2.80, 'Im Verhaeltnis 1:2 quellen lassen',           '15 Minuten'),
  (7,  'Festkochende Kartoffeln, 1 kg',     1.10, 'Kochen, pellen, in Scheiben braten',          '25 Minuten'),
  (8,  'Roemersalat, 1 Kopf',               1.20, 'Waschen und in Streifen schneiden',           '4 Minuten'),
  (9,  'Hauseigene Gewuerzmischung, 100 g', NULL, 'Wird direkt zum Wuerzen verwendet',           '1 Minute'),
  (10, 'Rote Linsen, 1 kg',                 3.10, 'Ohne Einweichen weich kochen',                '15 Minuten'),
  (11, 'Kokosmilch, 400 ml Dose',           1.50, 'Zum Abloeschen und Verfeinern',               '2 Minuten'),
  (12, 'TK-Spinat, 1 kg',                   3.60, 'Auftauen und im Topf erhitzen',               '8 Minuten'),
  (13, 'Knoedelhalbmasse, 1 kg',            4.40, 'Knoedel formen und im Salzwasser ziehen',     '20 Minuten'),
  (14, 'Gemuesebruehe, 1 l',                0.90, 'Mit Wasser ansetzen und aufkochen',           '5 Minuten'),
  (15, 'Brokkoli, 1 kg',                    2.40, 'In Roeschen teilen und garen',                '6 Minuten'),
  (16, 'Moehren, 1 kg',                     1.40, 'Schaelen und in Scheiben schneiden',          '7 Minuten'),
  (17, 'Apfelmus, 800 g Glas',              1.90, 'Mit Zimt abschmecken und kalt anrichten',     '2 Minuten'),
  (18, 'Joghurtsoesse, 1 l',                2.60, 'Kuehl stellen, vor dem Servieren ruehren',    '5 Minuten');

-- =====================================================================
-- 12 KATEGORIE (7 Zeilen) - 'Fruehstueck' hat kein Gericht (Kante)
-- =====================================================================

INSERT INTO KATEGORIE (KategorieName, KategrieBeschreibung) VALUES
  ('Hauptgericht', 'Warme Hauptgerichte mit Fleisch oder Fisch'),
  ('Suppe',        'Suppen und Eintoepfe'),
  ('Salat',        'Salate als Haupt- oder Beilagespeise'),
  ('Beilage',      NULL),
  ('Vegetarisch',  'Gerichte ohne Fleisch und Fisch'),
  ('Dessert',      'Suesse Nachspeise'),
  ('Fruehstueck',  'Fuers Fruehstuecksortiment vorgesehen, bisher ohne Gericht');

-- =====================================================================
-- 13 MWST (5 Zeilen)
--   MwST_ID 5 startet erst 2027 (noch nicht nutzbar), 1 und 2 sind ausgelaufen.
--   Keine Rechnung benutzt eine ausgelaufene Steuer - siehe PruefAbfrage 6.
-- =====================================================================

INSERT INTO MWST (Steuersatz, Startdatum, Enddatum, MwST_ID) VALUES
  (19.0, '2007-01-01', '2020-06-30', 1),
  (16.0, '2020-07-01', '2020-12-31', 2),
  (19.0, '2021-01-01', NULL,         3),
  ( 7.0, '2021-01-01', NULL,         4),
  ( 8.5, '2027-01-01', NULL,         5);
