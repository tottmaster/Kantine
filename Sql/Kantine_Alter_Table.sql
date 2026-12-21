ALTER TABLE ANGESTELLTE
  ADD CONSTRAINT chk_Geschlecht
  CHECK (Geschlecht IN ('m', 'w', 'd'));

ALTER TABLE ANGESTELLTE
  ADD CONSTRAINT chk_EntlassungsDatum
  CHECK (EntlassungsDatum IS NULL OR EntlassungsDatum >= EinstellungsDatum);

ALTER TABLE FILIALE
  ADD CONSTRAINT chk_Anzahl_Plaetze
  CHECK (Anzahl_Plaetze >= 0);

ALTER TABLE ZUTATEN
  ADD CONSTRAINT chk_Einkaufspreis
  CHECK (Einkaufspreis >= 0);

ALTER TABLE MWST
  ADD CONSTRAINT chk_Enddatum
  CHECK (Enddatum IS NULL OR Enddatum >= Startdatum);

ALTER TABLE RECHNUNGSPOSITION
  ADD CONSTRAINT chk_Anzahl_Identischer_Speisen
  CHECK (Anzahl_Identischer_Speisen > 0);

ALTER TABLE VERFUEGBARKEIT
  ADD CONSTRAINT chk_EndeAbwesend
  CHECK (EndeAbwesend IS NULL OR EndeAbwesend >= StartAbwesend);

ALTER TABLE BESTEHEN_AUS
  ADD CONSTRAINT chk_Menge_pro_Portion
  CHECK (Menge_pro_Portion >= 0);

ALTER TABLE ZUGEORDNET
  ADD CONSTRAINT chk_Kalenderwoche
  CHECK (Kalenderwoche BETWEEN 1 AND 53);

ALTER TABLE FESTLEGEN
  ADD CONSTRAINT chk_Wochentag
  CHECK (Wochentag in ('Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'));

ALTER TABLE WOCHENTAG
  ADD CONSTRAINT chk_WochentagInTable
  CHECK (WochentagName in ('Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'));