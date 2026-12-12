// Bereiche der Speiseplan-Verwaltung, Kurz Erklaerungen und vordefinierte
// Abfragen fuer die SQL-Konsole. Tabellen, die hier nicht genannt sind,
// erscheinen am Ende unter "Weitere Tabellen".
//
// Wichtig: die Schluessel sind durchgehend klein geschrieben, so wie
// PostgreSQL nicht anfuehrungszeichen Bezeichner in pg_class ablegt
// ("Zubereiten" -> "zubereiten"). Anzeigt werden die Namen gross
// (siehe display() in ui.js).

const DOMAINS = [
  {
    title: 'Organisation',
    tables: [
      'kantinenbetreiber', 'abteilung', 'filiale', 'verwaltung',
      'abteilungsfunktion'
    ]
  },
  {
    title: 'Personal',
    tables: [
      'angestellte', 'qualifikation', 'verfuegbarkeit', 'anwesend_an',
      'wochentag'
    ]
  },
  {
    title: 'Speisekarte',
    tables: [
      'speise', 'gericht', 'menue', 'zugehoeren', 'bestehen_aus', 'zutaten',
      'kategorie'
    ]
  },
  {
    title: 'Speiseplan',
    tables: [
      'musterspeiseplan', 'festlegen', 'zugeordnet', 'speiseplanelement',
      'anbieten', 'zusammengestellt_aus'
    ]
  },
  {
    title: 'Abrechnung',
    tables: ['rechnung', 'rechnungsposition', 'mwst']
  },
  {
    title: 'Produktion',
    tables: ['zubereiten']
  }
];

// Kurze Erklaerung je Tabelle, damit die Maske nicht raten laesst.
const TABLE_INFO = {
  kantinenbetreiber: 'Caterer, identifiziert ueber die UmsatzSteuerID (CHAR(11))',
  abteilung: 'Verwaltung und Filialen; Leiter (PersNr) ist Pflicht – zirkulaerer Fremdschluessel zu angestellte',
  filiale: 'Kantinenstandort, untergeordnete Abteilung (PK = Abteilungskennung)',
  verwaltung: 'Zentrale Bereiche, untergeordnete Abteilung (PK = Abteilungskennung)',
  abteilungsfunktion: 'Stellenfunktionen der Verwaltung, verknuepft ueber verwaltung',
  angestellte: 'Personalstamm; PersNr wird von Hand vergeben, EntlassungsDatum darf NULL sein',
  qualifikation: 'Nachweise je Person (ZertifikatsNr eindeutig)',
  verfuegbarkeit: 'Abwesenheit je Person und Zeitraum (Plan_ID ist der Schluessel)',
  anwesend_an: 'Regelmaessige Anwesenheit je Wochentag',
  wochentag: 'Referenzliste der Wochentage – feste Verbindung zu FESTLEGEN gibt es nicht',
  speise: 'Verkaufbare Speise; jeder Eintrag haengt an genau einer Rechnungsposition',
  gericht: 'Untertyp von speise mit Zubereitung und Kategorie',
  menue: 'Untertyp von speise, besteht laut zugehoeren aus Gerichten',
  zugehoeren: 'Menue -> enthaltene Gerichte',
  bestehen_aus: 'Zutaten und Menge je Gericht (SpeisenBezeichnung hier nur VARCHAR(30))',
  zutaten: 'Einkaufsliste, Einkaufspreis darf NULL sein',
  kategorie: 'Gerichtekategorien',
  musterspeiseplan: 'Wochenvorlage fuer das Angebot',
  festlegen: 'Gericht je Musterplan (PK: Plan + Speise); Wochentag ist ein Attribut ohne FK',
  zugeordnet: 'Musterplan je Filiale und Kalenderwoche (PK: Plan + Filiale)',
  speiseplanelement: 'Konkreter Tag mit Portionen (PK: Element_ID)',
  anbieten: 'Dieses Element wird in dieser Filiale angeboten',
  zusammengestellt_aus: 'Speisen eines Elements',
  rechnung: 'Rechnung je Filiale; Rechnungsbetrag = Summe der Positionen (nicht durch die DB geprueft)',
  rechnungsposition: 'Position je Rechnung (PK: Positionsnummer + RechnungsNr)',
  mwst: 'Steuersaetze mit Gueltigkeitszeitraum',
  zubereiten: 'Wer bereitet welche Speise an welchem Tag zu – UNIQUE(PersNr): je Person nur ein Eintrag'
};

// Die zwei zirkulaeren Fremdschluessel machen das Anlegen manchmal unnoetig
// schwer. Der Hinweis in der Maske zeigt die Reihenfolge, die immer klappt.
const RING_HINWEISE = {
  abteilung: 'Zirkel mit angestellte: neue Abteilung zuerst OHNE Leitung anlegen, '
    + 'dann die Person dieser Abteilung zuordnen und zuletzt die Leitung setzen.',
  verwaltung: 'Zirkel ueber abteilung: erst die uebergeordnete Abteilung und ihre '
    + 'Leitung anlegen, dann diese Verwaltung.',
  filiale: 'Zirkel ueber abteilung: erst die uebergeordnete Abteilung und ihre '
    + 'Leitung anlegen, dann diese Filiale.',
  angestellte: 'Zirkel mit abteilung: Abteilungskennung muss schon existieren. '
    + 'Vor dem Loeschen pruefen, ob die Abteilung diese Person als Leitung nennt.'
};

// Einschraenkbare Felder als Auswahlliste statt Freitext. Der Schluessel ist
// "tabelle.spalte" in der Schreibweise der Datenbank (also klein).
const FELDAUSWAHL = {
  'angestellte.geschlecht': [
    ['m', 'm - maennlich'],
    ['w', 'w - weiblich'],
    ['d', 'd - divers']
  ]
};

// Vorlagen fuer die SQL-Konsole. Der Stil entspricht den Sql/-Dateien des
// Projekts: Bezeichner ohne Anfuhrungszeichen, also in der Datenbank durchgaengig
// klein gespeichert (RECHNUNG -> rechnung, SpeisenBezeichnung -> speisenbezeichnung).
// Gross-/Kleinschreibung ist in den Vorlagen deshalb Absicht, nicht Syntax.
const SQL_PRESETS = {
  counts: `-- Groesse und Spaltenzahl je Tabelle. reltuples ist ein Schaetzungswert
-- aus den Statistiken; nach ANALYZE wieder aktuell.
SELECT cls.relname AS tabelle,
       cls.reltuples::bigint AS geschaetzte_zeilen,
       (SELECT count(*) FROM pg_attribute a
         WHERE a.attrelid = cls.oid AND a.attnum > 0 AND NOT a.attisdropped) AS spalten,
       pg_size_pretty(pg_total_relation_size(cls.oid)) AS groesse
FROM pg_class cls
JOIN pg_namespace n ON n.oid = cls.relnamespace
WHERE n.nspname = current_schema() AND cls.relkind = 'r'
ORDER BY cls.relname;`,

  abrechnung: `SELECT r.RechnungsNr, r.Datum, r.Ort, r.Zahlart, m.Steuersatz,
       r.Rechnungsbetrag AS gespeichert,
       sum(p.Bruttopreis) AS summe_positionen,
       r.Rechnungsbetrag - sum(p.Bruttopreis) AS abweichung
FROM RECHNUNG r
JOIN MWST m ON m.MwST_ID = r.MwST_ID
JOIN RECHNUNGSPOSITION p ON p.RechnungsNr = r.RechnungsNr
GROUP BY r.RechnungsNr, r.Datum, r.Ort, r.Zahlart, m.Steuersatz, r.Rechnungsbetrag
ORDER BY r.Datum, r.RechnungsNr;`,

  plan: `SELECT e.Element_ID, e.Datum, e.Portionen,
       string_agg(DISTINCT f.Ort, ', ') AS filialen,
       string_agg(za.SpeisenBezeichnung, ' + ' ORDER BY za.SpeisenBezeichnung) AS speisen
FROM SPEISEPLANELEMENT e
LEFT JOIN ANBIETEN a ON a.Element_ID = e.Element_ID
LEFT JOIN FILIALE f ON f.Abteilungskennung = a.Abteilungskennung
LEFT JOIN ZUSAMMENGESTELLT_AUS za ON za.Element_ID = e.Element_ID
GROUP BY e.Element_ID, e.Datum, e.Portionen
ORDER BY e.Datum, e.Element_ID;`,

  karte: `SELECT s.SpeisenBezeichnung, s.Verkaufspreis,
       COALESCE(g.KategorieName, 'Menue') AS kategorie,
       COALESCE(b.zutaten, '') AS zutaten
FROM SPEISE s
LEFT JOIN GERICHT g ON g.SpeisenBezeichnung = s.SpeisenBezeichnung
LEFT JOIN (SELECT SpeisenBezeichnung,
                  string_agg(Zutaten_ID::text || ' = ' || Menge_pro_Portion::text,
                             ', ' ORDER BY Zutaten_ID) AS zutaten
           FROM BESTEHEN_AUS
           GROUP BY SpeisenBezeichnung) b
       ON b.SpeisenBezeichnung = s.SpeisenBezeichnung
ORDER BY kategorie, s.SpeisenBezeichnung;`,

  personal: `SELECT p.PersNr, p.Vorname, p.Name, a.Abteilungsname,
       COALESCE(string_agg(DISTINCT q.Name, ', '), '') AS qualifikationen
FROM ANGESTELLTE p
JOIN ABTEILUNG a ON a.Abteilungskennung = p.Abteilungskennung
LEFT JOIN QUALIFIKATION q ON q.PersNr = p.PersNr
GROUP BY p.PersNr, p.Vorname, p.Name, a.Abteilungsname
ORDER BY p.PersNr;`,

  luecken: `-- Speise ohne Angebot, Element ohne Speise, luckenhafte Zuordnung
SELECT 'Speise ohne Angebot' AS befund, SpeisenBezeichnung AS objekt
FROM SPEISE s
WHERE NOT EXISTS (SELECT 1 FROM ZUSAMMENGESTELLT_AUS za
                  WHERE za.SpeisenBezeichnung = s.SpeisenBezeichnung)
UNION ALL
SELECT 'Element ohne Speise', Element_ID::text
FROM SPEISEPLANELEMENT e
WHERE NOT EXISTS (SELECT 1 FROM ZUSAMMENGESTELLT_AUS za
                  WHERE za.Element_ID = e.Element_ID)
UNION ALL
SELECT 'Filiale ohne Rechnung', f.Abteilungskennung::text || ' (' || f.Ort || ')'
FROM FILIALE f
WHERE NOT EXISTS (SELECT 1 FROM RECHNUNG r
                  WHERE r.Abteilungskennung = f.Abteilungskennung)
UNION ALL
SELECT 'Person ohne Qualifikation', PersNr::text || ' (' || Vorname || ' ' || Name || ')'
FROM ANGESTELLTE p
WHERE p.EntlassungsDatum IS NULL
  AND NOT EXISTS (SELECT 1 FROM QUALIFIKATION q WHERE q.PersNr = p.PersNr)
ORDER BY 1, 2;`,

  regeln: `-- Alle Regeln der Datenbank: Primarschluessel, Fremdschluessel, CHECK, UNIQUE
SELECT cls.relname AS tabelle,
       CASE con.contype WHEN 'p' THEN 'PK' WHEN 'f' THEN 'FK'
                        WHEN 'u' THEN 'UNIQUE' WHEN 'c' THEN 'CHECK' END AS art,
       con.conname AS name,
       pg_get_constraintdef(con.oid) AS definition
FROM pg_constraint con
JOIN pg_class cls ON cls.oid = con.conrelid
JOIN pg_namespace n ON n.oid = cls.relnamespace
WHERE n.nspname = current_schema()
ORDER BY tabelle, art, name;`
};
