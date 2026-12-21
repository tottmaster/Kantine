BEGIN;

INSERT INTO KANTINENBETREIBER
    (BetreiberName, UmsatzSteuerID) VALUES
    ('STW Mainz Catering', 'DE123456789'),
    ('TH Bingen Mensa', 'DE987654321');


INSERT INTO ANGESTELLTE
    (PersNr, Nachname, Vorname, Geschlecht, EinstellungsDatum, EntlassungsDatum, Abteilungskennung) VALUES
    (10001, 'Andreessen', 'Marc', 'm', '2015-03-01', NULL, 20001),
    (10002, 'Atanasoff', 'John', 'm', '2016-07-15', NULL, 20002),
    (10003, 'Babbage', 'Charles', 'm', '2018-01-10', NULL, 20003),
    (10004, 'Alt', 'Franz', 'm', '2017-05-02', NULL, 20004),
    (10005, 'Blanch', 'Gertrude', 'w', '2019-09-01', NULL, 20005),
    (10006, 'Bayer', 'Rudolf', 'd', '2020-02-17', NULL, 20006),
    (10007, 'Bechtolsheim', 'Andreas', 'm', '2020-02-17', NULL, 20007),
    (10008, 'Berry', 'Clifford', 'd', '2020-02-17', NULL, 20008),
    (10009, 'Boehm', 'Barry', 'm', '2020-02-17', '2024-06-30', 20009),
    (10010, 'Boole', 'George', 'm', '2020-02-17', NULL, 20010),
    (10011, 'Chen', 'Peter', 'm', '2020-02-17', NULL, 20001),
    (10012, 'Chomsky', 'Noam', 'm', '2020-02-17', NULL, 20002),
    (10013, 'Cook', 'Stephanie', 'w', '2020-02-17', NULL, 20003),
    (10014, 'Cray', 'Seymour', 'm', '2020-02-17', NULL, 20009);

INSERT INTO ABTEILUNG
    (Abteilungskennung, Abteilungsname, AbteilungsBeschreibung, PersNr, UmsatzSteuerID) VALUES
    (20001, 'Verwaltung', 'Geschäftsführung, Organisation und Übersicht über das STW Mainz Catering', 10001, 'DE123456789'),
    (20002, 'Verwaltung', 'Geschäftsführung, Organisation und Übersicht über die TH Bingen Mensa', 10002, 'DE987654321'),
    (20003, 'Personalwesen', 'Personalangelegenheiten der STW Mainz Catering', 10003, 'DE123456789'),
    (20004, 'Personalwesen', 'Personalangelegenheiten der TH Bingen Mensa', 10004, 'DE987654321'),
    (20005, 'Logistik', 'Einkauf und Transportangelegenheiten der STW Mainz Catering', 10005, 'DE123456789'),
    (20006, 'Logistik', 'Einkauf und Transportangelegenheiten der TH Bingen Mensa', 10006, 'DE987654321'),
    (20007, 'Kantine TH Bingen', 'Kantine für Studierende und Mitarbeiter am Campus in Bingen', 10007, 'DE987654321'),
    (20008, 'Kantine HHT', 'Kantine für Studierende und Mitarbeiter im Stadtgebäude der TH Bingen', 10008, 'DE987654321'),
    (20009, 'Kantine Uni Mainz Nord', 'Große Mensa im Nördlichen Campus von Mainz', 10014, 'DE123456789'),
    (20010, 'Kantine Uni Mainz Süd', 'Kleine Mensa im Südlichen Campus von Mainz', 10010, 'DE123456789');

/* Jede Abteilung muss hier einen Abteilungsleiter bekommen, sonst fehler bei Zirkulärer Abhängigket*/
    
INSERT INTO FILIALE
    (PLZ, Ort, Strasse, HausNr, Anzahl_Plaetze, Abteilungskennung) VALUES
    ('55099', 'Mainz', 'Ackermannweg', '11', 200, 20009),
    ('55099', 'Mainz', 'Südcampus', '6b', 50, 20010),
    ('55411', 'Bingen', 'Berlinstraße', '109', 100, 20007),
    ('55411', 'Bingen', 'Rochusallee', '4', 80, 20008);

INSERT INTO ABTEILUNGSFUNKTION
    (FunktionsNR, Funktionsbeschreibung) VALUES
    (1, 'Zentrale Leitung'),
    (2, 'Personalverwaltung'),
    (3, 'Einkauf und Distribution');

INSERT INTO VERWALTUNG
    (FunktionsNr, Abteilungskennung) VALUES
    (1, 20001),
    (1, 20002),
    (2, 20003),
    (2, 20004),
    (3, 20005),
    (3, 20006);

INSERT INTO ZUTATEN
    (Zutaten_ID, Beschreibungstext, Einkaufspreis, Beschreibung_fuer_Zubereitung, ZubereitungsZeit) VALUES
    (30001, 'Rinderhackfleisch', 14.50, 'Anbraten', '10min'),
    (30002, 'Spaghetti', 3.50, 'Kochen bis sie weich sind', '5min'),
    (30003, 'Tomaten', 1.0, 'Langsam einkochen', '20min'),
    (30004, 'Zwiebeln', 1.50, 'Würfeln und dünsten', '5min'),
    (30005, 'Hähnchenbrust', 11.0, 'Marinieren und Anbraten', '12min'),
    (30006, 'Reis', 14.50, 'Kochen', '15min'),
    (30007, 'Kartoffeln', 1.1, 'Abkochen, in scheiben schneiden, braten', '25min'),
    (30008, 'Salat', 2.3, 'Waschen, zupfen', '2,3 Min'),
    (30009, 'Hauseigene Gewürze', NULL, 'Ingredentien kleinschneiden und mischen', '45sek'),
    (30010, 'Linsen', 3.1, 'Kochen', '15min'),
    (30011, 'Kokosmilch', 1.5, 'Kokosfruchtfleisch zerkleinern, mit Wasser mischen, auspressen', '1h');

INSERT INTO KATEGORIE
    (KategorieName, KategrieBeschreibung) VALUES
    ('Hauptgericht', 'Warme Hauptspeise mit Fleisch'),
    ('Suppe', NULL),
    ('Salat', 'Als Hauptgericht, oder Beilage'),
    ('Vegetarisch', 'Gericht ohne Fleisch'),
    ('Dessert', NULL);

INSERT INTO MWST
    (MwST_ID, Steuersatz, Startdatum, Enddatum) VALUES
    (1, 19.0, '2007-01-01', '2020-06-30'),
    (2, 16.0, '2020-07-01', '2020-12-31'),
    (3, 19.0, '2021-01-01', NULL),
    (4, 7.0, '2021-01-01', NULL);

INSERT INTO RECHNUNG
  (Rechnungsbetrag, RechnungsNr, Datum, Ort, Zahlart, MwST_ID, Abteilungskennung) VALUES
  (36.80, 40001, '2026-12-02', 'Mainz', 'Karte', 4 , 20009),
  (27.20, 40002, '2026-12-03', 'Mainz', 'Bar' , 4 , 20010),
  (34.90, 40003, '2026-12-04', 'Bingen', 'Überweisung' , 3 , 20008);

INSERT INTO RECHNUNGSPOSITION
  (Positionsnummer, Anzahl_Identischer_Speisen, Bruttopreis, RechnungsNr) VALUES
  (1, 2, 15.00, 40001),
  (2, 1, 8.90, 40001),
  (3, 1, 12.90, 40001),
  (1, 3, 13.50, 40002),
  (2, 1, 6.90, 40002),
  (3, 1, 6.80, 40002),
  (1, 2, 25.00, 40003),
  (2, 1, 9.90, 40003);

INSERT INTO SPEISE
    (Verkaufspreis, SpeisenBezeichnung, SpeisenBeschreibung, Positionsnummer, RechnungsNr) VALUES
    (7.5, 'Spaghetti Bolognese', 'Spaghetti mit Hacksoße', 1, 40001),
    (8.9, 'Curry mit Reis', 'Hähnchencurry mit Reis', 2, 40001),
    (12.9, 'Klassik Menü', 'Spaghetti mit Hacksoße und Salat', 3, 40001),
    (4.5, 'Linsensuppe', 'Suppe mit Linsen', 1, 40002),
    (6.9, 'Salatteller', 'Salat als Hauptspeise', 2, 40002),
    (6.8, 'Bratkartoffeln', 'Goldgelb gebratene Kartoffelscheiben', 3, 40002),
    (12.5, 'Asia Menü', 'Linsensuppe und Curry mit Reis', 1, 40003),
    (9.9, 'Menü Vegetarisch', 'Linsensuppe mit Bratkartoffeln', 2, 40003);

INSERT INTO VERFUEGBARKEIT
    (AbwesenheitsGrund, StartAbwesend, EndeAbwesend, Plan_ID, PersNr) VALUES
    ('Jahresurlaub', '2026-12-21', '2026-12-31', 1, 10007),
    ('Krankheit', '2026-11-23', '2026-11-27', 2, 10010),
    ('Fortbildung', '2026-12-18', '2026-12-18', 3, 10004),
    ('Elternzeit', '2026-10-01', NULL, 4, 10011);

INSERT INTO MENUE
    (SpeisenBezeichnung) VALUES
    ('Klassik Menü'),
    ('Asia Menü'),
    ('Menü Vegetarisch');

INSERT INTO GERICHT
    (SpeisenBezeichnung, Beschreibung_fuer_Zubereitung, ZubereitungsZeit, KategorieName) VALUES
    ('Spaghetti Bolognese', 'Hackfleisch anbraten, Tomaten zugeben, Spaghetti kochen und vermengen.', '30min', 'Hauptgericht'),
    ('Curry mit Reis', 'Hähnchen anbraten, Kokosmilch dazugeben und würzen, Reis kochen.', '35min', 'Hauptgericht'),
    ('Linsensuppe', 'Linsen mit Zwiebeln und Kokosmilch kochen, pürieren', '25min', 'Suppe'),
    ('Salatteller', 'Salat zupfen, Hähnchen braten, anrichten', '15min', 'Salat'),
    ('Bratkartoffeln', 'Kartoffeln kochen, in Scheiben schneiden und mit Zwiebeln braten', '30min', 'Vegetarisch');

INSERT INTO WOCHENTAG
    (WochentagName) VALUES
    ('Montag'),
    ('Dienstag'),
    ('Mittwoch'),
    ('Donnerstag'),
    ('Freitag'),
    ('Samstag'),
    ('Sonntag');

INSERT INTO MUSTERSPEISEPLAN
    (Musterspeiseplan_ID, MuSPBeschreibung) VALUES
    (1, 'Standardwoche Klassik'),
    (2, 'Standardwoche International'),
    (3, 'Vegetarische Woche');

INSERT INTO SPEISEPLANELEMENT
    (Portionen, Datum, Element_ID) VALUES
    (80, '2026-12-14', 1),
    (60, '2026-12-14', 2),
    (45, '2026-12-15', 3),
    (100, '2026-12-16', 4),
    (30, '2026-12-16', 5);

INSERT INTO QUALIFIKATION
    (ZertifikatsNr, QualifikationsName, Beschreibung, PersNr) VALUES
    (90001, 'Hygieneschulung', 'Belehrung nach Infektionsschutzgesetz', 10007),
    (90002, 'Küchenmeister', 'Geprüfter Küchenmeister', 10004),
    (90003, 'Hygieneschulung', 'Belehrung nach Infektionsschutzgesetz', 10009),
    (90004, 'Ersthelfer', 'Betrieblicher Ersthelfer', 10009),
    (90005, 'Koch', 'Abgeschlossene Ausbildung zum Koch', 10010),
    (90006, 'Allergenmanagement', 'Schulung zur Allergenkennzeichnung', 10012);

INSERT INTO BESTEHEN_AUS
    (Menge_pro_Portion, SpeisenBezeichnung, Zutaten_ID) VALUES
    (120, 'Spaghetti Bolognese', 30001),
    (100, 'Spaghetti Bolognese', 30002),
    (150, 'Spaghetti Bolognese', 30003),
    ( 30, 'Spaghetti Bolognese', 30004),
    (5, 'Spaghetti Bolognese', 30009),
    (150, 'Curry mit Reis', 30005),
    (80, 'Curry mit Reis', 30006),
    (100, 'Curry mit Reis', 30011),
    (30, 'Curry mit Reis', 30004),
    (5, 'Curry mit Reis', 30009),
    (60, 'Linsensuppe', 30010),
    (30, 'Linsensuppe', 30004),
    (50, 'Linsensuppe', 30011),
    (3, 'Linsensuppe', 30009),
    (100, 'Salatteller', 30008),
    ( 80, 'Salatteller', 30005),
    (250, 'Bratkartoffeln', 30007),
    (40, 'Bratkartoffeln', 30004);

INSERT INTO ZUGEHOEREN
    (SpeisenBezeichnungG, SpeisenBezeichnungM) VALUES
    ('Spaghetti Bolognese', 'Klassik Menü'),
    ('Salatteller', 'Klassik Menü'),
    ('Curry mit Reis', 'Asia Menü'),
    ('Linsensuppe', 'Asia Menü'),
    ('Linsensuppe', 'Menü Vegetarisch'),
    ('Bratkartoffeln', 'Menü Vegetarisch');

INSERT INTO ZUGEORDNET
    (Kalenderwoche, Musterspeiseplan_ID, Abteilungskennung) VALUES
    (50, 1, 20007),
    (50, 1, 20008),
    (51, 3, 20009),
    (51, 2, 20010),
    (52, 2, 20008);

INSERT INTO ANBIETEN
    (Element_ID, Abteilungskennung) VALUES
    (1, 20007),
    (2, 20008),
    (3, 20009),
    (4, 20010),
    (5, 20007),
    (1, 20008),
    (2, 20009),
    (3, 20010),
    (4, 20007),
    (5, 20010);

INSERT INTO ZUSAMMENGESTELLT_AUS
    (Element_ID, SpeisenBezeichnung) VALUES
    (1, 'Spaghetti Bolognese'),
    (2, 'Asia Menü'),
    (3, 'Curry mit Reis'),
    (4, 'Klassik Menü'),
    (5, 'Linsensuppe'),
    (5, 'Bratkartoffeln');

INSERT INTO ANWESEND_AN
    (WochentagName, PersNr) VALUES
    ('Montag', 10001),
    ('Dienstag', 10002),
    ('Mittwoch', 10003),
    ('Donnerstag', 10004),
    ('Freitag', 10005),
    ('Samstag', 10006),
    ('Sonntag', 10007),
    ('Montag', 10008),
    ('Dienstag', 10009),
    ('Mittwoch', 10010),
    ('Donnerstag', 10011),
    ('Freitag', 10012),
    ('Samstag', 10013),
    ('Sonntag', 10014),
    ('Montag', 10010),
    ('Dienstag', 10010);

INSERT INTO FESTLEGEN
    (Wochentag, Musterspeiseplan_ID, SpeisenBezeichnung) VALUES
    ('Montag',     1, 'Spaghetti Bolognese'),
    ('Dienstag',   1, 'Curry mit Reis'),
    ('Mittwoch',   1, 'Klassik Menü'),
    ('Donnerstag', 1, 'Bratkartoffeln'),
    ('Freitag',    1, 'Linsensuppe'),
    ('Montag',     2, 'Curry mit Reis'),
    ('Mittwoch',   2, 'Asia Menü'),
    ('Freitag',    2, 'Salatteller'),
    ('Montag',     3, 'Linsensuppe'),
    ('Dienstag',   3, 'Bratkartoffeln'),
    ('Mittwoch',   3, 'Menü Vegetarisch');

INSERT INTO ZUBEREITEN
    (Datum, SpeisenBezeichnung, PersNr) VALUES
    ('2026-12-14', 'Spaghetti Bolognese', 10007),
    ('2026-12-14', 'Curry mit Reis', 10008),
    ('2026-12-15', 'Linsensuppe', 10010),
    ('2026-12-16', 'Bratkartoffeln', 10012),
    ('2026-12-16', 'Salatteller', 10004);

COMMIT;