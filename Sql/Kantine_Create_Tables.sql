CREATE TABLE KANTINENBETREIBER
(
  Name VARCHAR(30) NOT NULL,
  UmsatzSteuerID CHAR(11) NOT NULL,
  PRIMARY KEY (UmsatzSteuerID)
);

CREATE TABLE ANGESTELLTE
(
  PersNr INT NOT NULL,
  Name VARCHAR(30) NOT NULL,
  Vorname VARCHAR(30) NOT NULL,
  Geschlecht CHAR(1) NOT NULL CHECK (Geschlecht IN ('m', 'w', 'd')),
  EinstellungsDatum DATE NOT NULL,
  EntlassungsDatum DATE CHECK (EntlassungsDatum IS NULL OR EntlassungsDatum >= EinstellungsDatum),
  Abteilungskennung INT NOT NULL,
  PRIMARY KEY (PersNr) 
);

CREATE TABLE ABTEILUNG
(
  Abteilungskennung INT NOT NULL,
  Abteilungsname VARCHAR(30) NOT NULL,
  AbteilungsBeschreibung VARCHAR(512),
  PersNr INT NOT NULL,
  UmsatzSteuerID CHAR(11) NOT NULL,
  PRIMARY KEY (Abteilungskennung),
  FOREIGN KEY (PersNr) REFERENCES ANGESTELLTE(PersNr),
  FOREIGN KEY (UmsatzSteuerID) REFERENCES KANTINENBETREIBER(UmsatzSteuerID)
);

ALTER TABLE ANGESTELLTE ADD FOREIGN KEY (Abteilungskennung) REFERENCES ABTEILUNG(Abteilungskennung);


CREATE TABLE FILIALE
(
  PLZ CHAR(5) NOT NULL,
  Ort VARCHAR(30) NOT NULL,
  Strasse VARCHAR(30) NOT NULL,
  HausNr VARCHAR(4) NOT NULL,
  Anzahl_Plaetze INT NOT NULL,
  Abteilungskennung INT NOT NULL,
  PRIMARY KEY (Abteilungskennung),
  FOREIGN KEY (Abteilungskennung) REFERENCES ABTEILUNG(Abteilungskennung),
  CHECK (Anzahl_Plaetze >= 0)
);

CREATE TABLE ABTEILUNGSFUNKTION
(
  FunktionsNr INT NOT NULL,
  FunktionsBeschreibung VARCHAR(512) NOT NULL,
  PRIMARY KEY (FunktionsNr)
);

CREATE TABLE VERWALTUNG
(
  FunktionsNr INT NOT NULL,
  Abteilungskennung INT NOT NULL,
  PRIMARY KEY (Abteilungskennung),
  FOREIGN KEY (FunktionsNr) REFERENCES ABTEILUNGSFUNKTION(FunktionsNr),
  FOREIGN KEY (Abteilungskennung) REFERENCES ABTEILUNG(Abteilungskennung)
);

CREATE TABLE ZUTATEN
(
  Zutaten_ID INT NOT NULL,
  Beschreibungstext VARCHAR(512) NOT NULL,
  Einkaufspreis FLOAT,
  Beschreibung_fuer_Zubereitung VARCHAR(512) NOT NULL,
  Zubereitungszeit VARCHAR(30) NOT NULL,
  PRIMARY KEY (Zutaten_ID),
  CHECK (Einkaufspreis >= 0)
);

CREATE TABLE KATEGORIE
(
  KategorieName VARCHAR(30) NOT NULL,
  KategrieBeschreibung VARCHAR(512),
  PRIMARY KEY (KategorieName)
);

CREATE TABLE MWST
(
  Steuersatz FLOAT NOT NULL,
  Startdatum DATE NOT NULL,
  Enddatum DATE,
  MwST_ID INT NOT NULL,
  PRIMARY KEY (MwST_ID),
  CHECK (Enddatum IS NULL OR Enddatum >= Startdatum)
);

CREATE TABLE RECHNUNG
(
  Rechnungsbetrag FLOAT NOT NULL,
  RechnungsNr INT NOT NULL,
  Datum DATE NOT NULL,
  Ort VARCHAR(30) NOT NULL,
  Zahlart VARCHAR(30) NOT NULL,
  MwST_ID INT NOT NULL,
  Abteilungskennung INT NOT NULL,
  PRIMARY KEY (RechnungsNr),
  FOREIGN KEY (MwST_ID) REFERENCES MWST(MwST_ID),
  FOREIGN KEY (Abteilungskennung) REFERENCES FILIALE(Abteilungskennung)
);

CREATE TABLE RECHNUNGSPOSITION
(
  Positionsnummer INT NOT NULL,
  Anzahl_Identischer_Speisen INT NOT NULL,
  Bruttopreis FLOAT NOT NULL,
  RechnungsNr INT NOT NULL,
  PRIMARY KEY (Positionsnummer, RechnungsNr),
  FOREIGN KEY (RechnungsNr) REFERENCES RECHNUNG(RechnungsNr),
  CHECK (Anzahl_Identischer_Speisen >= 0)
);

CREATE TABLE SPEISE
(
  Verkaufspreis FLOAT NOT NULL,
  SpeisenBezeichnung VARCHAR(64) NOT NULL,
  SpeisenBeschreibung VARCHAR(512) NOT NULL,
  Positionsnummer INT NOT NULL,
  RechnungsNr INT NOT NULL,
  PRIMARY KEY (SpeisenBezeichnung),
  FOREIGN KEY (Positionsnummer, RechnungsNr) REFERENCES RECHNUNGSPOSITION(Positionsnummer, RechnungsNr)
);

CREATE TABLE VERFUEGBARKEIT
(
  AbwesnheitsGrund VARCHAR(512) NOT NULL,
  StartAbwesend DATE NOT NULL,
  EndeAbwesend DATE,
  Plan_ID INT NOT NULL,
  PersNr INT NOT NULL,
  PRIMARY KEY (Plan_ID),
  FOREIGN KEY (PersNr) REFERENCES ANGESTELLTE(PersNr),
  CHECK (EndeAbwesend IS NULL OR EndeAbwesend >= StartAbwesend)
);

CREATE TABLE MENUE
(
  SpeisenBezeichnung VARCHAR(64) NOT NULL,
  PRIMARY KEY (SpeisenBezeichnung),
  FOREIGN KEY (SpeisenBezeichnung) REFERENCES SPEISE(SpeisenBezeichnung)
);

CREATE TABLE GERICHT
(
  Beschreibung_fuer_Zubereitung VARCHAR(512) NOT NULL,
  ZubereitungsZeit VARCHAR(30) NOT NULL,
  KategorieName VARCHAR(30) NOT NULL,
  SpeisenBezeichnung VARCHAR(64) NOT NULL,
  PRIMARY KEY (SpeisenBezeichnung),
  FOREIGN KEY (KategorieName) REFERENCES KATEGORIE(KategorieName),
  FOREIGN KEY (SpeisenBezeichnung) REFERENCES SPEISE(SpeisenBezeichnung)
);

CREATE TABLE WOCHENTAG
(
  WochentagName VARCHAR(10) NOT NULL,
  PRIMARY KEY (WochentagName)
);

CREATE TABLE MUSTERSPEISEPLAN
(
  Musterspeiseplan_ID INT NOT NULL,
  MuSPBeschreibung VARCHAR(512) NOT NULL,
  PRIMARY KEY (Musterspeiseplan_ID)
);

CREATE TABLE SPEISEPLANELEMENT
(
  Portionen INT NOT NULL,
  Datum DATE NOT NULL,
  Element_ID INT NOT NULL,
  PRIMARY KEY (Element_ID)
);

CREATE TABLE QUALIFIKATION
(
  ZertifikatsNr INT NOT NULL,
  Name VARCHAR(30) NOT NULL,
  Beschreibung VARCHAR(256) NOT NULL,
  PersNr INT NOT NULL,
  PRIMARY KEY (ZertifikatsNr),
  FOREIGN KEY (PersNr) REFERENCES ANGESTELLTE(PersNr)
);

CREATE TABLE BESTEHEN_AUS
(
  Menge_pro_Portion INT NOT NULL,
  SpeisenBezeichnung VARCHAR(30) NOT NULL,
  Zutaten_ID INT NOT NULL,
  PRIMARY KEY (SpeisenBezeichnung, Zutaten_ID),
  FOREIGN KEY (SpeisenBezeichnung) REFERENCES GERICHT(SpeisenBezeichnung),
  FOREIGN KEY (Zutaten_ID) REFERENCES ZUTATEN(Zutaten_ID),
  CHECK (Menge_pro_Portion >= 0)
);

CREATE TABLE ZUGEHOEREN
(
  SpeisenBezeichnungG VARCHAR(64),
  SpeisenBezeichnungM VARCHAR(64),
  PRIMARY KEY (SpeisenBezeichnungG, SpeisenBezeichnungM),
  FOREIGN KEY (SpeisenBezeichnungG) REFERENCES GERICHT(SpeisenBezeichnung),
  FOREIGN KEY (SpeisenBezeichnungM) REFERENCES MENUE(SpeisenBezeichnung)
);

CREATE TABLE ZUGEORDNET
(
  Kalenderwoche INT NOT NULL,
  Musterspeiseplan_ID INT NOT NULL,
  Abteilungskennung INT NOT NULL,
  PRIMARY KEY (Musterspeiseplan_ID, Abteilungskennung),
  FOREIGN KEY (Musterspeiseplan_ID) REFERENCES MUSTERSPEISEPLAN(Musterspeiseplan_ID),
  FOREIGN KEY (Abteilungskennung) REFERENCES FILIALE(Abteilungskennung),
  CHECK (Kalenderwoche > 0)
);

CREATE TABLE ANBIETEN
(
  Element_ID INT NOT NULL,
  Abteilungskennung INT NOT NULL,
  PRIMARY KEY (Element_ID, Abteilungskennung),
  FOREIGN KEY (Element_ID) REFERENCES SPEISEPLANELEMENT(Element_ID),
  FOREIGN KEY (Abteilungskennung) REFERENCES FILIALE(Abteilungskennung)
);

CREATE TABLE ZUSAMMENGESTELLT_AUS
(
  Element_ID INT NOT NULL,
  SpeisenBezeichnung VARCHAR(64) NOT NULL,
  PRIMARY KEY (Element_ID, SpeisenBezeichnung),
  FOREIGN KEY (Element_ID) REFERENCES SPEISEPLANELEMENT(Element_ID),
  FOREIGN KEY (SpeisenBezeichnung) REFERENCES SPEISE(SpeisenBezeichnung)
);

CREATE TABLE ANWESEND_AN
(
  WochentagName VARCHAR(10) NOT NULL,
  PersNr INT NOT NULL,
  PRIMARY KEY (WochentagName, PersNr),
  FOREIGN KEY (WochentagName) REFERENCES WOCHENTAG(WochentagName),
  FOREIGN KEY (PersNr) REFERENCES ANGESTELLTE(PersNr)
);

CREATE TABLE FESTLEGEN
(
  Wochentag VARCHAR(10) NOT NULL,
  Musterspeiseplan_ID INT NOT NULL,
  SpeisenBezeichnung VARCHAR(64) NOT NULL,
  PRIMARY KEY (Musterspeiseplan_ID, SpeisenBezeichnung),
  FOREIGN KEY (Musterspeiseplan_ID) REFERENCES MUSTERSPEISEPLAN(Musterspeiseplan_ID),
  FOREIGN KEY (SpeisenBezeichnung) REFERENCES SPEISE(SpeisenBezeichnung)
);

CREATE TABLE Zubereiten
(
  Datum DATE NOT NULL,
  SpeisenBezeichnung VARCHAR(64) NOT NULL,
  PersNr INT NOT NULL,
  FOREIGN KEY (SpeisenBezeichnung) REFERENCES SPEISE(SpeisenBezeichnung),
  FOREIGN KEY (PersNr) REFERENCES ANGESTELLTE(PersNr),
  UNIQUE (PersNr)
);