-- =====================================================================
-- Kantine: Prüfabfragen (PostgreSQL)
-- Ausführen nach Create-Skript, Alter-Skript und Inserts.
-- Jede der 27 Tabellen wird mindestens einmal abgefragt.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Zeilenanzahl aller Tabellen (Ist gegen Soll)
-- ---------------------------------------------------------------------
SELECT tabelle, anzahl, soll,
       CASE WHEN anzahl = soll THEN 'OK' ELSE 'ABWEICHUNG' END AS status
FROM (
  SELECT 'KANTINENBETREIBER' AS tabelle, COUNT(*) AS anzahl, 2  AS soll FROM KANTINENBETREIBER
  UNION ALL SELECT 'ANGESTELLTE',         COUNT(*), 14 FROM ANGESTELLTE
  UNION ALL SELECT 'ABTEILUNG',           COUNT(*), 10 FROM ABTEILUNG
  UNION ALL SELECT 'FILIALE',             COUNT(*), 4  FROM FILIALE
  UNION ALL SELECT 'ABTEILUNGSFUNKTION',  COUNT(*), 3  FROM ABTEILUNGSFUNKTION
  UNION ALL SELECT 'VERWALTUNG',          COUNT(*), 6  FROM VERWALTUNG
  UNION ALL SELECT 'ZUTATEN',             COUNT(*), 11 FROM ZUTATEN
  UNION ALL SELECT 'KATEGORIE',           COUNT(*), 5  FROM KATEGORIE
  UNION ALL SELECT 'MWST',                COUNT(*), 4  FROM MWST
  UNION ALL SELECT 'RECHNUNG',            COUNT(*), 3  FROM RECHNUNG
  UNION ALL SELECT 'RECHNUNGSPOSITION',   COUNT(*), 8  FROM RECHNUNGSPOSITION
  UNION ALL SELECT 'SPEISE',              COUNT(*), 8  FROM SPEISE
  UNION ALL SELECT 'VERFUEGBARKEIT',      COUNT(*), 4  FROM VERFUEGBARKEIT
  UNION ALL SELECT 'MENUE',               COUNT(*), 3  FROM MENUE
  UNION ALL SELECT 'GERICHT',             COUNT(*), 5  FROM GERICHT
  UNION ALL SELECT 'WOCHENTAG',           COUNT(*), 7  FROM WOCHENTAG
  UNION ALL SELECT 'MUSTERSPEISEPLAN',    COUNT(*), 3  FROM MUSTERSPEISEPLAN
  UNION ALL SELECT 'SPEISEPLANELEMENT',   COUNT(*), 5  FROM SPEISEPLANELEMENT
  UNION ALL SELECT 'QUALIFIKATION',       COUNT(*), 6  FROM QUALIFIKATION
  UNION ALL SELECT 'BESTEHEN_AUS',        COUNT(*), 18 FROM BESTEHEN_AUS
  UNION ALL SELECT 'ZUGEHOEREN',          COUNT(*), 6  FROM ZUGEHOEREN
  UNION ALL SELECT 'ZUGEORDNET',          COUNT(*), 5  FROM ZUGEORDNET
  UNION ALL SELECT 'ANBIETEN',            COUNT(*), 10 FROM ANBIETEN
  UNION ALL SELECT 'ZUSAMMENGESTELLT_AUS',COUNT(*), 6  FROM ZUSAMMENGESTELLT_AUS
  UNION ALL SELECT 'ANWESEND_AN',         COUNT(*), 16 FROM ANWESEND_AN
  UNION ALL SELECT 'FESTLEGEN',           COUNT(*), 11 FROM FESTLEGEN
  UNION ALL SELECT 'ZUBEREITEN',          COUNT(*), 5  FROM ZUBEREITEN
) t
ORDER BY tabelle;


-- ---------------------------------------------------------------------
-- 2. Betreiber -> Abteilungen -> Abteilungsleiter
--    (KANTINENBETREIBER, ABTEILUNG, ANGESTELLTE)
-- ---------------------------------------------------------------------
SELECT b.BetreiberName,
       a.Abteilungskennung,
       a.Abteilungsname,
       l.Vorname || ' ' || l.Nachname AS Abteilungsleiter
FROM KANTINENBETREIBER b
JOIN ABTEILUNG   a ON a.UmsatzSteuerID = b.UmsatzSteuerID
JOIN ANGESTELLTE l ON l.PersNr         = a.PersNr
ORDER BY b.BetreiberName, a.Abteilungskennung;


-- ---------------------------------------------------------------------
-- 3. Angestellte mit ihrer Abteilung
--    (ANGESTELLTE, ABTEILUNG)
-- ---------------------------------------------------------------------
SELECT g.PersNr, g.Vorname, g.Nachname, g.Geschlecht,
       g.EinstellungsDatum, g.EntlassungsDatum,
       a.Abteilungskennung, a.Abteilungsname
FROM ANGESTELLTE g
JOIN ABTEILUNG a ON a.Abteilungskennung = g.Abteilungskennung
ORDER BY g.PersNr;


-- ---------------------------------------------------------------------
-- 4. Filialen mit Abteilung und Betreiber
--    (FILIALE, ABTEILUNG, KANTINENBETREIBER)
-- ---------------------------------------------------------------------
SELECT f.Abteilungskennung, a.Abteilungsname,
       f.PLZ, f.Ort, f.Strasse, f.HausNr, f.Anzahl_Plaetze,
       b.BetreiberName
FROM FILIALE f
JOIN ABTEILUNG         a ON a.Abteilungskennung = f.Abteilungskennung
JOIN KANTINENBETREIBER b ON b.UmsatzSteuerID    = a.UmsatzSteuerID
ORDER BY f.Abteilungskennung;


-- ---------------------------------------------------------------------
-- 5. Verwaltungsabteilungen mit ihrer Funktion
--    (VERWALTUNG, ABTEILUNGSFUNKTION, ABTEILUNG)
-- ---------------------------------------------------------------------
SELECT v.Abteilungskennung, a.Abteilungsname, a.AbteilungsBeschreibung,
       fn.FunktionsNr, fn.FunktionsBeschreibung
FROM VERWALTUNG v
JOIN ABTEILUNGSFUNKTION fn ON fn.FunktionsNr       = v.FunktionsNr
JOIN ABTEILUNG          a  ON a.Abteilungskennung  = v.Abteilungskennung
ORDER BY v.Abteilungskennung;


-- ---------------------------------------------------------------------
-- 6. Rechnungen mit Steuersatz und Filiale (LEFT JOIN, da MwST_ID nullable)
--    (RECHNUNG, MWST, FILIALE, ABTEILUNG)
-- ---------------------------------------------------------------------
SELECT r.RechnungsNr, r.Datum, r.Ort, r.Zahlart, r.Rechnungsbetrag,
       m.MwST_ID, m.Steuersatz, m.Startdatum, m.Enddatum,
       a.Abteilungsname AS Filiale
FROM RECHNUNG r
LEFT JOIN MWST      m ON m.MwST_ID           = r.MwST_ID
JOIN      FILIALE   f ON f.Abteilungskennung = r.Abteilungskennung
JOIN      ABTEILUNG a ON a.Abteilungskennung = f.Abteilungskennung
ORDER BY r.RechnungsNr;


-- ---------------------------------------------------------------------
-- 7. Rechnungspositionen mit der verkauften Speise
--    (RECHNUNG, RECHNUNGSPOSITION, SPEISE)
-- ---------------------------------------------------------------------
SELECT r.RechnungsNr, p.Positionsnummer,
       s.SpeisenBezeichnung, s.Verkaufspreis,
       p.Anzahl_Identischer_Speisen, p.Bruttopreis
FROM RECHNUNG r
JOIN RECHNUNGSPOSITION p ON p.RechnungsNr = r.RechnungsNr
JOIN SPEISE s            ON s.RechnungsNr = p.RechnungsNr
                        AND s.Positionsnummer = p.Positionsnummer
ORDER BY r.RechnungsNr, p.Positionsnummer;


-- ---------------------------------------------------------------------
-- 8. Abwesenheiten mit Mitarbeiter
--    (VERFUEGBARKEIT, ANGESTELLTE)
-- ---------------------------------------------------------------------
SELECT v.Plan_ID, g.PersNr, g.Vorname, g.Nachname,
       v.AbwesenheitsGrund, v.StartAbwesend, v.EndeAbwesend
FROM VERFUEGBARKEIT v
JOIN ANGESTELLTE g ON g.PersNr = v.PersNr
ORDER BY v.StartAbwesend;


-- ---------------------------------------------------------------------
-- 9. Qualifikationen mit Mitarbeiter
--    (QUALIFIKATION, ANGESTELLTE)
-- ---------------------------------------------------------------------
SELECT q.ZertifikatsNr, q.QualifikationsName, q.Beschreibung,
       g.PersNr, g.Vorname, g.Nachname
FROM QUALIFIKATION q
JOIN ANGESTELLTE g ON g.PersNr = q.PersNr
ORDER BY q.ZertifikatsNr;


-- ---------------------------------------------------------------------
-- 10. Gerichte mit Kategorie, Preis und Zutaten
--     (GERICHT, SPEISE, KATEGORIE, BESTEHEN_AUS, ZUTATEN)
-- ---------------------------------------------------------------------
SELECT gr.SpeisenBezeichnung, k.KategorieName, s.Verkaufspreis,
       gr.ZubereitungsZeit,
       z.Zutaten_ID, z.Beschreibungstext AS Zutat,
       ba.Menge_pro_Portion, z.Einkaufspreis
FROM GERICHT gr
JOIN SPEISE       s  ON s.SpeisenBezeichnung  = gr.SpeisenBezeichnung
JOIN KATEGORIE    k  ON k.KategorieName       = gr.KategorieName
JOIN BESTEHEN_AUS ba ON ba.SpeisenBezeichnung = gr.SpeisenBezeichnung
JOIN ZUTATEN      z  ON z.Zutaten_ID          = ba.Zutaten_ID
ORDER BY gr.SpeisenBezeichnung, z.Zutaten_ID;


-- ---------------------------------------------------------------------
-- 11. Menüs mit ihren Gerichten
--     (MENUE, SPEISE, ZUGEHOEREN, GERICHT)
-- ---------------------------------------------------------------------
SELECT m.SpeisenBezeichnung AS Menue, sm.Verkaufspreis AS Menuepreis,
       gr.SpeisenBezeichnung AS Gericht, sg.Verkaufspreis AS Gerichtpreis
FROM MENUE m
JOIN SPEISE     sm ON sm.SpeisenBezeichnung = m.SpeisenBezeichnung
JOIN ZUGEHOEREN zu ON zu.SpeisenBezeichnungM = m.SpeisenBezeichnung
JOIN GERICHT    gr ON gr.SpeisenBezeichnung  = zu.SpeisenBezeichnungG
JOIN SPEISE     sg ON sg.SpeisenBezeichnung  = gr.SpeisenBezeichnung
ORDER BY m.SpeisenBezeichnung, gr.SpeisenBezeichnung;


-- ---------------------------------------------------------------------
-- 12. Musterspeisepläne mit Filialen und Kalenderwoche
--     (MUSTERSPEISEPLAN, ZUGEORDNET, FILIALE, ABTEILUNG)
-- ---------------------------------------------------------------------
SELECT mp.Musterspeiseplan_ID, mp.MuSPBeschreibung,
       zo.Kalenderwoche, a.Abteilungsname AS Filiale, f.Ort
FROM MUSTERSPEISEPLAN mp
JOIN ZUGEORDNET zo ON zo.Musterspeiseplan_ID = mp.Musterspeiseplan_ID
JOIN FILIALE    f  ON f.Abteilungskennung    = zo.Abteilungskennung
JOIN ABTEILUNG  a  ON a.Abteilungskennung    = f.Abteilungskennung
ORDER BY zo.Kalenderwoche, mp.Musterspeiseplan_ID;


-- ---------------------------------------------------------------------
-- 13. Wochenplan je Musterspeiseplan
--     (FESTLEGEN, MUSTERSPEISEPLAN, WOCHENTAG, SPEISE)
-- ---------------------------------------------------------------------
SELECT mp.Musterspeiseplan_ID, mp.MuSPBeschreibung,
       w.WochentagName, s.SpeisenBezeichnung, s.Verkaufspreis
FROM FESTLEGEN fe
JOIN MUSTERSPEISEPLAN mp ON mp.Musterspeiseplan_ID = fe.Musterspeiseplan_ID
JOIN WOCHENTAG        w  ON w.WochentagName        = fe.Wochentag
JOIN SPEISE           s  ON s.SpeisenBezeichnung   = fe.SpeisenBezeichnung
ORDER BY mp.Musterspeiseplan_ID,
         array_position(ARRAY['Montag','Dienstag','Mittwoch','Donnerstag',
                              'Freitag','Samstag','Sonntag'], w.WochentagName);


-- ---------------------------------------------------------------------
-- 14. Speiseplanelemente: Speisen und anbietende Filialen
--     (SPEISEPLANELEMENT, ZUSAMMENGESTELLT_AUS, SPEISE, ANBIETEN, FILIALE, ABTEILUNG)
-- ---------------------------------------------------------------------
SELECT e.Element_ID, e.Datum, e.Portionen,
       s.SpeisenBezeichnung,
       a.Abteilungsname AS Filiale
FROM SPEISEPLANELEMENT e
JOIN ZUSAMMENGESTELLT_AUS za ON za.Element_ID        = e.Element_ID
JOIN SPEISE               s  ON s.SpeisenBezeichnung = za.SpeisenBezeichnung
JOIN ANBIETEN             an ON an.Element_ID        = e.Element_ID
JOIN FILIALE              f  ON f.Abteilungskennung  = an.Abteilungskennung
JOIN ABTEILUNG            a  ON a.Abteilungskennung  = f.Abteilungskennung
ORDER BY e.Element_ID, a.Abteilungsname, s.SpeisenBezeichnung;


-- ---------------------------------------------------------------------
-- 15. Anwesenheitstage je Mitarbeiter
--     (ANWESEND_AN, WOCHENTAG, ANGESTELLTE)
-- ---------------------------------------------------------------------
SELECT g.PersNr, g.Vorname, g.Nachname,
       string_agg(w.WochentagName, ', '
                  ORDER BY array_position(ARRAY['Montag','Dienstag','Mittwoch','Donnerstag',
                                                'Freitag','Samstag','Sonntag'], w.WochentagName))
         AS Anwesenheitstage
FROM ANWESEND_AN aa
JOIN WOCHENTAG   w ON w.WochentagName = aa.WochentagName
JOIN ANGESTELLTE g ON g.PersNr        = aa.PersNr
GROUP BY g.PersNr, g.Vorname, g.Nachname
ORDER BY g.PersNr;


-- ---------------------------------------------------------------------
-- 16. Zubereitung: wer hat wann welche Speise zubereitet
--     (ZUBEREITEN, SPEISE, ANGESTELLTE)
-- ---------------------------------------------------------------------
SELECT z.Datum, s.SpeisenBezeichnung,
       g.PersNr, g.Vorname, g.Nachname
FROM ZUBEREITEN z
JOIN SPEISE      s ON s.SpeisenBezeichnung = z.SpeisenBezeichnung
JOIN ANGESTELLTE g ON g.PersNr             = z.PersNr
ORDER BY z.Datum, s.SpeisenBezeichnung;


-- ---------------------------------------------------------------------
-- 17. Konsistenzprüfungen (jede Abfrage sollte 0 Zeilen liefern)
-- ---------------------------------------------------------------------

-- 17a) Rechnungsbetrag = Summe der Positionen
SELECT r.RechnungsNr, r.Rechnungsbetrag, SUM(p.Bruttopreis) AS summe_positionen
FROM RECHNUNG r
JOIN RECHNUNGSPOSITION p ON p.RechnungsNr = r.RechnungsNr
GROUP BY r.RechnungsNr, r.Rechnungsbetrag
HAVING r.Rechnungsbetrag <> SUM(p.Bruttopreis);

-- 17b) Bruttopreis = Anzahl * Verkaufspreis
SELECT p.RechnungsNr, p.Positionsnummer, p.Bruttopreis,
       p.Anzahl_Identischer_Speisen * s.Verkaufspreis AS erwartet
FROM RECHNUNGSPOSITION p
JOIN SPEISE s ON s.RechnungsNr = p.RechnungsNr
             AND s.Positionsnummer = p.Positionsnummer
WHERE p.Bruttopreis <> p.Anzahl_Identischer_Speisen * s.Verkaufspreis;

-- 17c) Speisen, die weder Gericht noch Menü sind
SELECT s.SpeisenBezeichnung
FROM SPEISE s
LEFT JOIN GERICHT g ON g.SpeisenBezeichnung = s.SpeisenBezeichnung
LEFT JOIN MENUE   m ON m.SpeisenBezeichnung = s.SpeisenBezeichnung
WHERE g.SpeisenBezeichnung IS NULL AND m.SpeisenBezeichnung IS NULL;

-- 17d) Speisen, die zugleich Gericht und Menü sind
SELECT g.SpeisenBezeichnung
FROM GERICHT g
JOIN MENUE m ON m.SpeisenBezeichnung = g.SpeisenBezeichnung;

-- 17e) Abteilungen, die weder Filiale noch Verwaltung sind
SELECT a.Abteilungskennung, a.Abteilungsname
FROM ABTEILUNG a
LEFT JOIN FILIALE   f ON f.Abteilungskennung = a.Abteilungskennung
LEFT JOIN VERWALTUNG v ON v.Abteilungskennung = a.Abteilungskennung
WHERE f.Abteilungskennung IS NULL AND v.Abteilungskennung IS NULL;

-- 17f) Gerichte ohne Zutaten
SELECT g.SpeisenBezeichnung
FROM GERICHT g
LEFT JOIN BESTEHEN_AUS ba ON ba.SpeisenBezeichnung = g.SpeisenBezeichnung
WHERE ba.SpeisenBezeichnung IS NULL;

-- 17g) Jeder Abteilungsleiter leitet nur eine Abteilung
SELECT PersNr, COUNT(*) AS anzahl_abteilungen
FROM ABTEILUNG
GROUP BY PersNr
HAVING COUNT(*) > 1;