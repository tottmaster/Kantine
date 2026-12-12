
-- =====================================================================
-- 22 MUSTERSPEISEPLAN (4 Zeilen) - Plan 4 ist keiner Filiale zugeordnet
-- =====================================================================

INSERT INTO MUSTERSPEISEPLAN (Musterspeiseplan_ID, MuSPBeschreibung) VALUES
  (1, 'Standardwoche Klassik, Fleisch und vegetarische Beilage'),
  (2, 'Schlemmerwoche mit Sondermenue am Dienstag'),
  (3, 'Vegetarische Woche ohne Fleisch'),
  (4, 'Sommerwoche 2027, Vorlage noch nicht eingesetzt');

-- =====================================================================
-- 23 ZUGEORDNET (8 Zeilen) - Musterplan je Filiale und Kalenderwoche
--   ACHTUNG Primary Key: (Musterspeiseplan_ID, Abteilungskennung). Die
--   Kalenderwoche ist NICHT Teil des PK: dieselbe Kombination aus Plan und
--   Filiale kann nur genau einmal eingetragen werden. Eine Aussage wie
--   "Plan 1 gilt in Filiale 4 in KW 49 und erneut in KW 50" ist mit diesem
--   Schema nicht abbildbar (Kandidat fuer eine PK-Erweiterung um die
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
--   moeglich (Plan 3: Suppe und Eintopf am Montag). Plan 2 hat bewusst
--   keinen Donnerstag, Plan 3 keinen Dienstag.
--   Wochentag hat keinen FK auf WOCHENTAG - es sind reine Textwerte, die
--   zu den Werten in WOCHENTAG.WochentagName passen sollten.
-- =====================================================================

INSERT INTO FESTLEGEN (Wochentag, Musterspeiseplan_ID, SpeisenBezeichnung) VALUES
  ('Montag',     1, 'Spaghetti Bolognese'),
  ('Dienstag',   1, 'Haehnchenbrust mit Reis'),
  ('Mittwoch',   1, 'Menue Klassik'),
  ('Donnerstag', 1, 'Bratkartoffeln'),
  ('Freitag',    1, 'Rote-Linsensuppe'),
  ('Montag',     2, 'Haehnchenbrust mit Reis'),
  ('Dienstag',   2, 'Sondermenue Feiertag'),
  ('Mittwoch',   2, 'Gemuesecurry mit Kokosmilch'),
  ('Freitag',    2, 'Spinat-Knoedel mit Sauce'),
  ('Montag',     3, 'Rote-Linsensuppe'),
  ('Montag',     3, 'Kartoffel-Gemuese-Eintopf'),
  ('Mittwoch',   3, 'Vegetarisches Menue'),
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
--                    Angebot - Planungsrest, siehe Pruef-Abfrage 12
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
--   Eintopf), Menues zaehlen als eine Speise, weil ihr Name in SPEISE steht.
--   Jede Speise passt zum Wochentag des Elements im Musterplan der
--   anbietenden Filiale.
-- =====================================================================

INSERT INTO ZUSAMMENGESTELLT_AUS (Element_ID, SpeisenBezeichnung) VALUES
  (1,  'Spaghetti Bolognese'),
  (2,  'Haehnchenbrust mit Reis'),
  (3,  'Menue Klassik'),
  (4,  'Bratkartoffeln'),
  (5,  'Rote-Linsensuppe'),
  (6,  'Rote-Linsensuppe'),
  (7,  'Vegetarisches Menue'),
  (8,  'Bratkartoffeln'),
  (9,  'Haehnchenbrust mit Reis'),
  (10, 'Sondermenue Feiertag'),
  (11, 'Gemuesecurry mit Kokosmilch'),
  (12, 'Rote-Linsensuppe'),
  (12, 'Kartoffel-Gemuese-Eintopf'),
  (13, 'Gemuesecurry mit Kokosmilch');

COMMIT;

-- FK der Zirkularitaet zurueck auf sofortige Pruefung (nicht deferrable).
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
