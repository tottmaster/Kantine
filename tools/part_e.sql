
-- =====================================================================
-- Pruef-Abfragen. Erwartung: Abfrage 1 meldet "ok" in allen Zeilen,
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
--    ergibt in FlieSSkomma-Arithmetik 59.300000000000004. Betraege sollten
--    besser als NUMERIC(10,2) gefuehrt werden.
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
SELECT 'ANWESEND_AN' AS quelle, p.PersNr, p.Name, p.EntlassungsDatum
FROM ANWESEND_AN w
JOIN ANGESTELLTE p ON p.PersNr = w.PersNr
WHERE p.EntlassungsDatum IS NOT NULL
UNION ALL
SELECT 'Zubereiten', z.PersNr, p.Name, p.EntlassungsDatum
FROM Zubereiten z
JOIN ANGESTELLTE p ON p.PersNr = z.PersNr
WHERE p.EntlassungsDatum IS NOT NULL;

-- 9) Filiale ohne Plaetze, fur die aber Rechnungen existieren (SOLL: 1 Zeile,
--    Filiale 6 wird zum Stichtag umgebaut - fachlicher Widerspruch,
--    Kandidat fuer eine Nebenbedingung "Plaetze > 0, wenn Rechnungen existieren")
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

-- 11) Menue ohne zugehoeriges Gericht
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
--     angeboten wird (Element + Filiale + Datum + Speise muessen zusammenpassen)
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
--     regelmaessig nicht arbeitet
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
--     Plan stuenden, aber als Element nicht angeboten werden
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
-- Auskommentierung entfernen und einzeln ausfuehren, um zu zeigen, dass die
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

-- FK-Verstoss: neue Speise ohne Referenz auf eine existierende Rechnungsposition
-- (NOT-NULL-FK SPEISE -> RECHNUNGSPOSITION, deshalb ist jede Speise an genau
--  eine Verkaufsposition gebunden)
-- INSERT INTO SPEISE (Verkaufspreis, SpeisenBezeichnung, SpeisenBeschreibung, Positionsnummer, RechnungsNr)
--   VALUES (5.00, 'Ohne Position', 'Scheitert am Fremdschluessel', 1, 1);

-- FK-Verstoss: Zubereiten durch eine Person, die nicht existiert
-- INSERT INTO Zubereiten (Datum, SpeisenBezeichnung, PersNr)
--   VALUES ('2026-12-14', 'Caesar-Salat', 9999);

-- UNIQUE-Verstoss: Zubereiten hat UNIQUE (PersNr), Person 1004 ist schon eingetragen.
-- Fachlich fragwuerdig: damit kann pro Person nur EINE zubereitete Speise
-- (und EINE Kalenderepoche) erfasst werden.
-- INSERT INTO Zubereiten (Datum, SpeisenBezeichnung, PersNr)
--   VALUES ('2026-12-15', 'Caesar-Salat', 1004);

-- PK-Verstoss ZUGEORDNET: Kalenderwoche ist nicht Teil des PK
-- (Musterspeiseplan_ID, Abteilungskennung) - dieselbe Plan-/Filialkombination
-- kann nicht fuer eine zweite Woche eingetragen werden.
-- INSERT INTO ZUGEORDNET (Kalenderwoche, Musterspeiseplan_ID, Abteilungskennung)
--   VALUES (51, 1, 4);

-- PK-Verstoss FESTLEGEN: PK ist (Musterspeiseplan_ID, SpeisenBezeichnung),
-- deshalb kann ein Gericht je Plan nur an EINEM Wochentag stehen.
-- INSERT INTO FESTLEGEN (Wochentag, Musterspeiseplan_ID, SpeisenBezeichnung)
--   VALUES ('Samstag', 1, 'Spaghetti Bolognese');

-- PK-Verstoss BESTEHEN_AUS: dieselbe Zutat zweimal je Gericht
-- INSERT INTO BESTEHEN_AUS (Menge_pro_Portion, SpeisenBezeichnung, Zutaten_ID)
--   VALUES (5, 'Caesar-Salat', 8);

-- DELETE-Verstoss: Abteilungsleiter kann nicht geloescht werden, solange
-- ABTEILUNG.PersNr auf ihn zeigt
-- DELETE FROM ANGESTELLTE WHERE PersNr = 1004;

-- DELETE-Verstoss: Gericht loeschen, waehrend ein Menue es enthaelt
-- DELETE FROM GERICHT WHERE SpeisenBezeichnung = 'Caesar-Salat';
