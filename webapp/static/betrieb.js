// Kantinen-Betrieb: Tageskarte, Wochenplan, Speisekarte, Kasse, Küche, Personal.
// Schreibt nur über die Betriebs-API, damit Rechnung, Plan und Kochdienst
// in jeweils einer Transaktion und passend zum Schema landen.

const B = {
  sicht: 'heute',
  filiale: null,
  datum: '',
  filialen: [],
  korb: [],
  kasse: null,
  beleg: null
};

const SICHTEN = ['heute', 'woche', 'karte', 'kasse', 'kueche', 'personal'];

function euro(wert) {
  if (wert === null || wert === undefined || wert === '') return '–';
  return Number(wert).toLocaleString('de-DE', { style: 'currency', currency: 'EUR' });
}

function deDatum(iso) {
  if (!iso) return '';
  const [jahr, monat, tag] = String(iso).slice(0, 10).split('-');
  return `${tag}.${monat}.${jahr}`;
}

function merken() {
  try {
    sessionStorage.setItem('kantine-filiale', String(B.filiale));
    sessionStorage.setItem('kantine-datum', B.datum);
    sessionStorage.setItem('kantine-sicht', B.sicht);
  } catch (err) { /* privates Fenster */ }
}

function lesen(schluessel) {
  try { return sessionStorage.getItem(schluessel); }
  catch (err) { return null; }
}

function filialeNachId(id) {
  return B.filialen.find((eintrag) => eintrag.id === id) || null;
}

function kopfAktualisieren() {
  const standort = filialeNachId(B.filiale);
  $('#filialzeile').textContent = standort
    ? `${standort.name} · ${standort.ort}`
    : 'Betrieb';
  $('#filiale').value = B.filiale ? String(B.filiale) : '';
  $('#datum').value = B.datum;
  document.querySelectorAll('#reiter button').forEach((knopf) => {
    knopf.classList.toggle('aktiv', knopf.dataset.sicht === B.sicht);
  });
}

function setzeSicht(sicht) {
  B.sicht = sicht;
  merken();
  kopfAktualisieren();
  zeige();
}

function sprung(datum) {
  B.datum = datum;
  merken();
  kopfAktualisieren();
  zeige();
}

async function boot() {
  try {
    const gesundheit = await api('/api/health');
    $('#dbinfo').textContent = `${gesundheit.database} · ${gesundheit.tables} Tabellen`;
  } catch (err) {
    $('#dbinfo').textContent = 'Datenbank nicht erreichbar';
    $('#dbinfo').classList.add('fehler');
    $('#main').append(el('div', { class: 'leer' }, dbErrorToText(err)));
    return;
  }
  let ueber;
  try { ueber = await api('/api/betrieb/uebersicht'); }
  catch (err) {
    $('#main').append(el('div', { class: 'leer' }, dbErrorToText(err)));
    return;
  }
  B.filialen = ueber.filialen;
  const feld = $('#filiale');
  for (const standort of B.filialen) {
    feld.append(el('option', { value: String(standort.id) },
      `${standort.name} · ${standort.ort}`));
  }
  const gemerkteFiliale = Number(lesen('kantine-filiale'));
  B.filiale = B.filialen.some((eintrag) => eintrag.id === gemerkteFiliale)
    ? gemerkteFiliale
    : (B.filialen.find((eintrag) => eintrag.id === 4) || B.filialen[0] || {}).id || null;
  const gemerktesDatum = lesen('kantine-datum');
  B.datum = /^\d{4}-\d{2}-\d{2}$/.test(gemerktesDatum || '') ? gemerktesDatum : ueber.heute;
  const sicht = lesen('kantine-sicht');
  if (SICHTEN.includes(sicht)) B.sicht = sicht;
  if (ueber.leer) {
    kopfAktualisieren();
    $('#filiale').disabled = true;
    $('#main').append(leereDatenbank());
    return;
  }
  kopfAktualisieren();
  await zeige();
}

function leereDatenbank() {
  return el('div', { class: 'leer' },
    el('h2', {}, 'Die Tabellen sind noch leer'),
    el('p', {},
      'Beispieldaten für alle 27 Tabellen stehen in ',
      el('code', {}, 'Sql/Kantine_Testdaten.sql'),
      '. Auf dem Server lädt sie ',
      el('code', {}, 'deploy/db-einrichten.sh --mit-testdaten'),
      '. Die ältere Datei ',
      el('code', {}, 'Sql/Kantine_BspData_KI.sql'),
      ' gehört nicht dazu, die Schlüssel passen nicht zusammen.'));
}

async function zeige() {
  const main = $('#main');
  main.replaceChildren(el('p', { class: 'leise' }, 'Wird geladen …'));
  try {
    if (B.sicht === 'heute') await zeichneHeute();
    else if (B.sicht === 'woche') await zeichneWoche();
    else if (B.sicht === 'karte') await zeichneKarte();
    else if (B.sicht === 'kasse') await zeichneKasse();
    else if (B.sicht === 'kueche') await zeichneKueche();
    else await zeichnePersonal();
  } catch (err) {
    main.replaceChildren(el('div', { class: 'leer' }, dbErrorToText(err)));
    toast('Nicht geladen', dbErrorToText(err), 'bad');
  }
}

function tagleiste(plantage, aktuell) {
  if (!plantage || !plantage.length) return null;
  return el('div', { class: 'chips' },
    ...plantage.map((tag) => el('button', {
      type: 'button',
      class: tag === aktuell ? 'aktiv' : '',
      onclick: () => sprung(tag)
    }, deDatum(tag))));
}

function speisezeile(name, preis, extra) {
  return el('div', { class: 'speise' },
    el('div', {}, el('strong', {}, name), extra ? el('div', { class: 'leise' }, extra) : null),
    preis === undefined ? null : el('span', { class: 'preis' }, euro(preis)));
}

async function zeichneHeute() {
  const bild = await api(`/api/betrieb/heute?filiale=${B.filiale}&datum=${B.datum}`);
  const angebot = bild.angebot.flatMap((element) => element.speisen);
  const links = el('div', { class: 'stapel' });
  if (!bild.plaene.length) {
    links.append(el('div', { class: 'hinweis' },
      `Für Kalenderwoche ${bild.kalenderwoche} ist dieser Filiale kein Musterplan zugeordnet. `
      + 'Die Zuordnung merkt sich nur die Kalenderwoche, nicht das Jahr.'));
  } else {
    links.append(el('div', { class: 'karte' },
      el('div', { class: 'kicker' }, `Kalenderwoche ${bild.kalenderwoche} · ${bild.jahr}`),
      ...bild.plaene.map((plan) => el('div', {},
        el('strong', {}, `Plan ${plan.id}`),
        el('div', { class: 'leise' }, plan.text)))));
  }
  if (!bild.angebot.length) {
    links.append(el('div', { class: 'leer' },
      `${bild.wochentag}, ${deDatum(bild.datum)}: an diesem Tag ist in dieser Filiale nichts geplant.`));
  }
  for (const element of bild.angebot) {
    const karte = el('article', { class: 'karte' },
      el('div', { class: 'kicker' }, `Ausgabe · ${element.portionen} Portionen`),
      el('h3', {}, element.speisen.length ? 'Auf der Karte' : 'Tag ohne Gericht'));
    if (!element.speisen.length) {
      karte.append(el('p', { class: 'leise' }, 'Diesem Planungstag ist noch keine Speise zugeordnet.'));
    }
    for (const speise of element.speisen) {
      const koeche = speise.koeche.length
        ? speise.koeche.map((koch) => koch.name).join(', ')
        : 'noch niemand in der Küche';
      karte.append(speisezeile(speise.name, speise.preis, `${speise.kategorie} · ${koeche}`));
    }
    links.append(karte);
  }

  const rechts = el('aside', { class: 'karte' },
    el('div', { class: 'kicker' }, bild.wochentag),
    el('h3', {}, 'Mannschaft'),
    el('p', { class: 'leise' },
      `${bild.filiale.plaetze} Plätze · Leitung ${bild.filiale.leitung}`));
  const da = bild.mannschaft.filter((person) => person.geplant && !person.abwesend);
  const weg = bild.mannschaft.filter((person) => !person.geplant || person.abwesend);
  if (!bild.mannschaft.length) rechts.append(el('p', { class: 'leise' }, 'In dieser Filiale ist niemand zugeordnet.'));
  for (const person of da) rechts.append(personzeile(person, true));
  for (const person of weg) rechts.append(personzeile(person, false));

  $('#main').replaceChildren(
    tagleiste(bild.plantage, bild.datum) || '',
    el('div', { class: 'layout' }, links, rechts));
}

function personzeile(person, imDienst) {
  let status = 'nicht im Wochenplan';
  if (person.abwesend) status = person.abwesend;
  else if (person.geplant) status = person.qualifikationen || 'im Dienst';
  return el('div', { class: imDienst ? 'person' : 'person weg' },
    el('div', {}, el('strong', {}, person.name), el('div', { class: 'leise' }, status)),
    el('span', { class: imDienst ? 'marke-klein' : 'marke-klein ruh' },
      person.abwesend ? 'abwesend' : (person.geplant ? 'da' : 'frei')));
}

async function zeichneWoche() {
  const bild = await api(`/api/betrieb/woche?filiale=${B.filiale}&datum=${B.datum}`);
  const kopf = el('div', { class: 'karte' },
    el('div', { class: 'kicker' },
      `Kalenderwoche ${bild.kalenderwoche} · ${deDatum(bild.von)} – ${deDatum(bild.bis)}`));
  if (bild.plaene.length) {
    kopf.append(...bild.plaene.map((plan) => el('div', {},
      el('strong', {}, plan.text))));
  } else {
    kopf.append(el('p', { class: 'leise' },
      'Dieser Filiale ist in dieser Kalenderwoche kein Musterplan zugeordnet. '
      + 'Gespeichert wird nur die Woche, nicht das Jahr.'));
  }
  const raster = el('div', { class: 'woche' });
  for (const tag of bild.tage) raster.append(tagkarte(tag));
  const zusatz = el('form', { class: 'karte' },
    el('h3', {}, 'Weiteres Gericht an einem Tag'),
    el('p', { class: 'leise' },
      'Das kommt zusätzlich auf die Karte, auch wenn der Musterplan es an dem Wochentag nicht vorsieht.'),
    el('div', { class: 'zeile' },
      el('label', { class: 'feld' }, 'Tag',
        el('select', { id: 'zusatz-tag' },
          ...bild.tage.map((tag) => el('option', {
            value: tag.datum,
            selected: tag.ausgewaehlt ? 'selected' : null
          }, `${tag.wochentag} ${deDatum(tag.datum)}`)))),
      el('label', { class: 'feld' }, 'Speise',
        el('select', { id: 'zusatz-speise' },
          ...bild.katalog.map((speise) => el('option', { value: speise.name },
            `${speise.name} · ${euro(speise.preis)}`)))),
      el('label', { class: 'feld' }, 'Portionen',
        el('input', { id: 'zusatz-portionen', type: 'number', min: '1', value: '40' })),
      el('button', { class: 'btn gruen', type: 'submit' }, 'Hinzufügen')));
  zusatz.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const knopf = zusatz.querySelector('button');
    knopf.disabled = true;
    try {
      await post('/api/betrieb/tag', {
        filiale: B.filiale,
        datum: $('#zusatz-tag').value,
        portionen: Number($('#zusatz-portionen').value),
        speisen: [$('#zusatz-speise').value]
      });
      toast('Karte ergänzt', $('#zusatz-speise').value, 'good');
      await zeichneWoche();
    } catch (err) {
      toast('Nicht eingeplant', dbErrorToText(err), 'bad');
      knopf.disabled = false;
    }
  });
  $('#main').replaceChildren(kopf, el('div', { style: 'height:12px' }), raster,
    el('div', { style: 'height:12px' }), zusatz);
}

function tagkarte(tag) {
  const schon = new Set(tag.elemente.flatMap((element) => element.speisen));
  const offen = tag.plan.filter((name) => !schon.has(name));
  const karte = el('article', {
    class: 'tag' + (tag.ausgewaehlt ? ' heute' : '') + (tag.plan.length || tag.elemente.length ? '' : ' ruhe')
  }, el('div', { class: 'kicker' }, tag.wochentag),
    el('h3', {}, deDatum(tag.datum)));
  if (tag.plan.length) {
    karte.append(el('div', { class: 'leise' }, 'Musterplan'));
    for (const name of tag.plan) {
      karte.append(el('div', { class: schon.has(name) ? 'leise' : '' },
        schon.has(name) ? `${name} · auf der Karte` : name));
    }
  } else karte.append(el('div', { class: 'leise' }, 'Im Musterplan frei'));
  for (const element of tag.elemente) {
    karte.append(el('div', { class: 'leise', style: 'margin-top:8px' },
      `${element.portionen} Portionen`));
    for (const name of element.speisen) karte.append(el('div', {}, name));
    if (!element.speisen.length) karte.append(el('div', { class: 'leise' }, 'ohne Speise'));
  }
  if (offen.length) {
    const portionen = el('input', {
      type: 'number', min: '1', value: '40', 'aria-label': 'Portionen'
    });
    const knopf = el('button', { class: 'btn gruen klein', type: 'button' }, 'Aus dem Plan');
    knopf.addEventListener('click', async () => {
      knopf.disabled = true;
      try {
        const antwort = await post('/api/betrieb/tag', {
          filiale: B.filiale,
          datum: tag.datum,
          portionen: Number(portionen.value)
        });
        toast('Eingeplant', antwort.speisen.join(', '), 'good');
        await zeichneWoche();
      } catch (err) {
        toast('Nicht eingeplant', dbErrorToText(err), 'bad');
        knopf.disabled = false;
      }
    });
    karte.append(el('div', { class: 'zeile' }, portionen, knopf));
  }
  karte.append(el('button', {
    class: 'btn klein', type: 'button', style: 'margin-top:8px',
    onclick: () => { B.datum = tag.datum; setzeSicht('heute'); }
  }, 'Tag im Betrieb öffnen'));
  return karte;
}

async function zeichneKarte() {
  const bild = await api('/api/betrieb/karte');
  const gerichte = el('section', { class: 'stapel' }, el('h2', {}, 'Gerichte'));
  let kategorie = '';
  for (const gericht of bild.gerichte) {
    if (gericht.kategorie !== kategorie) {
      kategorie = gericht.kategorie;
      gerichte.append(el('div', { class: 'kicker' }, kategorie));
    }
    const zutaten = gericht.zutaten.length
      ? gericht.zutaten.map((zutat) => `${zutat.menge} ${zutat.text}`).join(' · ')
      : 'keine Zutaten erfasst';
    gerichte.append(el('article', { class: 'karte' },
      speisezeile(gericht.name, gericht.preis, gericht.zeit || ''),
      el('p', { class: 'leise' }, gericht.beschreibung),
      el('p', { class: 'leise' }, zutaten)));
  }
  const menues = el('section', { class: 'stapel' }, el('h2', {}, 'Menüs'));
  for (const menue of bild.menues) {
    const karte = el('article', { class: 'karte' },
      speisezeile(menue.name, menue.preis),
      el('p', { class: 'leise' }, menue.beschreibung));
    for (const teil of menue.bestandteile) karte.append(speisezeile(teil.name, teil.preis));
    const differenz = Math.round((menue.preis - menue.summe_gerichte) * 100) / 100;
    karte.append(el('p', { class: 'leise' },
      `Einzelpreise zusammen ${euro(menue.summe_gerichte)}`
      + (differenz === 0 ? '' : `, Menüpreis liegt ${euro(Math.abs(differenz))} `
        + (differenz < 0 ? 'darunter' : 'darüber'))));
    menues.append(karte);
  }
  $('#main').replaceChildren(
    el('p', { class: 'hinweis' },
      'Eine neue Speise braucht im Datenmodell eine Rechnungsposition. Anlegen geht deshalb in der ',
      el('a', { href: '/?tabelle=speise' }, 'Datenpflege'),
      '. Verkauft wird eine vorhandene Speise an der Kasse, ohne sie an die neue Rechnung zu hängen.'),
    el('div', { class: 'layout' }, gerichte, menues));
}

async function zeichneKasse() {
  B.kasse = await api(`/api/betrieb/kasse?filiale=${B.filiale}&datum=${B.datum}`);
  const gueltig = B.kasse.steuern.filter((steuer) => steuer.gueltig);
  const vorzug = gueltig.find((steuer) => steuer.satz === 7) || gueltig[0];
  const steuerfeld = el('select', { id: 'steuer' },
    ...B.kasse.steuern.map((steuer) => el('option', {
      value: String(steuer.id),
      disabled: steuer.gueltig ? null : 'disabled',
      selected: vorzug && steuer.id === vorzug.id ? 'selected' : null
    }, `${steuer.satz} %${steuer.gueltig ? '' : ' · an diesem Tag nicht gültig'}`)));
  const zahlart = el('select', { id: 'zahlart' },
    ...B.kasse.zahlarten.map((art) => el('option', { value: art }, art)));
  const speisen = el('div', { class: 'raster' });
  let kategorie = '';
  for (const speise of B.kasse.speisen) {
    if (speise.kategorie !== kategorie) kategorie = speise.kategorie;
    speisen.append(el('button', {
      class: 'karte', type: 'button', style: 'text-align:left;cursor:pointer',
      onclick: () => korbDazu(speise)
    }, el('div', { class: 'kicker' }, speise.kategorie),
      el('strong', {}, speise.name),
      el('div', { class: 'preis' }, euro(speise.preis))));
  }
  const frei = el('form', { class: 'karte' },
    el('h3', {}, 'Ohne Katalog, nur Betrag'),
    el('p', { class: 'leise' },
      'Getränke und Pauschalen haben keine Speisenzeile. Die Datenbank speichert davon Anzahl und Preis, nicht den Namen.'),
    el('div', { class: 'zeile' },
      el('input', { id: 'frei-name', placeholder: 'z. B. Espresso' }),
      el('input', { id: 'frei-preis', type: 'number', min: '0', step: '0.01', placeholder: 'Preis' }),
      el('button', { class: 'btn', type: 'submit' }, 'In den Bon')));
  frei.addEventListener('submit', (ev) => {
    ev.preventDefault();
    const name = $('#frei-name').value.trim();
    const preis = Number($('#frei-preis').value);
    if (!name || !(preis >= 0)) {
      toast('Position', 'Name und Preis werden gebraucht', 'bad');
      return;
    }
    B.korb.push({ bezeichnung: name, anzahl: 1, einzel: preis });
    $('#frei-name').value = '';
    $('#frei-preis').value = '';
    zeichneKorb();
  });
  const seite = el('div', { class: 'kasse' },
    el('div', { class: 'stapel' }, speisen, frei),
    el('aside', { class: 'karte korb', id: 'korb-karte' },
      el('div', { class: 'kicker' }, `Bon · ${deDatum(B.datum)}`),
      el('div', { id: 'korb' }),
      el('div', { class: 'zeile' },
        el('label', { class: 'feld' }, 'Zahlart', zahlart),
        el('label', { class: 'feld' }, 'Steuer', steuerfeld)),
      el('button', { class: 'btn ton', id: 'zahlen', type: 'button' }, 'Bon schließen')));
  $('#main').replaceChildren(belegkasten(), seite, vergangeneRechnungen());
  zeichneKorb();
  $('#zahlen').addEventListener('click', bonSchliessen);
}

function korbDazu(speise) {
  const da = B.korb.find((zeile) => zeile.speise === speise.name);
  if (da) da.anzahl += 1;
  else B.korb.push({ speise: speise.name, anzahl: 1, einzel: speise.preis });
  zeichneKorb();
}

function korbSumme() {
  return B.korb.reduce((summe, zeile) => summe + zeile.einzel * zeile.anzahl, 0);
}

function zeichneKorb() {
  const box = $('#korb');
  if (!box) return;
  if (!B.korb.length) {
    box.replaceChildren(el('p', { class: 'leise' }, 'Noch nichts auf dem Bon.'));
    return;
  }
  box.replaceChildren(
    ...B.korb.map((zeile, index) => el('div', { class: 'speise' },
      el('div', {},
        el('strong', {}, zeile.speise || zeile.bezeichnung),
        el('div', { class: 'leise' },
          `${zeile.anzahl} × ${euro(zeile.einzel)}`,
          zeile.speise ? '' : ' · Name wird nicht gespeichert')),
      el('div', {},
        el('span', { class: 'preis' }, euro(zeile.einzel * zeile.anzahl)),
        ' ',
        el('button', {
          class: 'btn klein', type: 'button',
          onclick: () => { B.korb.splice(index, 1); zeichneKorb(); }
        }, 'weg')))),
    el('div', { class: 'summe' }, el('span', {}, 'Summe'), el('span', {}, euro(korbSumme()))));
}

function belegkasten() {
  if (!B.beleg) return el('div');
  const beleg = B.beleg;
  return el('section', { class: 'karte erfolg' },
    el('div', { class: 'kicker' }, 'Gerade kassiert'),
    el('h3', {}, `Rechnung ${beleg.nr} · ${euro(beleg.betrag)}`),
    el('p', { class: 'leise' },
      `${deDatum(beleg.datum)} · ${beleg.ort} · ${beleg.zahlart} · ${beleg.steuersatz} %`),
    ...beleg.positionen.map((zeile) => el('div', { class: 'beleg-zeile' },
      el('span', {},
        `${zeile.anzahl} × ${zeile.speise || zeile.bezeichnung}`),
      el('span', {}, euro(zeile.preis)))),
    el('p', { class: 'leise' },
      'Die Speisen der Karte bleiben an ihrer ersten Rechnung hängen. Dieser Bon ist eine eigene Rechnung mit Positionen.'));
}

function vergangeneRechnungen() {
  const block = el('section', { style: 'margin-top:16px' }, el('h2', {}, 'Letzte Rechnungen dieser Filiale'));
  if (!B.kasse.rechnungen.length) {
    block.append(el('p', { class: 'leise' }, 'Noch keine Rechnung.'));
    return block;
  }
  const tabelle = el('table', { class: 'liste' },
    el('tr', {}, el('th', {}, 'Nr'), el('th', {}, 'Tag'), el('th', {}, 'Zahlart'),
      el('th', {}, 'Positionen'), el('th', {}, 'Betrag')));
  for (const rechnung of B.kasse.rechnungen) {
    tabelle.append(el('tr', {},
      el('td', {}, el('button', {
        class: 'btn klein', type: 'button',
        onclick: () => rechnungZeigen(rechnung.nr)
      }, String(rechnung.nr))),
      el('td', {}, deDatum(rechnung.datum)),
      el('td', {}, rechnung.zahlart),
      el('td', {}, String(rechnung.positionen)),
      el('td', { class: 'preis' }, euro(rechnung.betrag))));
  }
  block.append(tabelle, el('div', { id: 'rechnung-detail' }));
  return block;
}

async function rechnungZeigen(nr) {
  const ziel = $('#rechnung-detail');
  try {
    const rechnung = await api(`/api/betrieb/rechnung?nr=${nr}`);
    ziel.replaceChildren(el('article', { class: 'karte', style: 'margin-top:12px' },
      el('h3', {}, `Rechnung ${rechnung.nr} · ${rechnung.filiale}`),
      el('p', { class: 'leise' },
        `${deDatum(rechnung.datum)} · ${rechnung.zahlart} · ${rechnung.steuersatz} % · ${rechnung.ort}`),
      ...rechnung.positionen.map((zeile) => speisezeile(
        zeile.speise || `Position ${zeile.nr} ohne Katalogspeise`,
        zeile.preis,
        `${zeile.anzahl} Stück`))));
  } catch (err) {
    toast('Rechnung', dbErrorToText(err), 'bad');
  }
}

async function bonSchliessen() {
  if (!B.korb.length) {
    toast('Bon', 'Zuerst eine Speise auf den Bon legen', 'bad');
    return;
  }
  const knopf = $('#zahlen');
  knopf.disabled = true;
  try {
    B.beleg = await post('/api/betrieb/verkauf', {
      filiale: B.filiale,
      datum: B.datum,
      zahlart: $('#zahlart').value,
      mwst_id: Number($('#steuer').value),
      positionen: B.korb.map((zeile) => zeile.speise
        ? { speise: zeile.speise, anzahl: zeile.anzahl }
        : { bezeichnung: zeile.bezeichnung, anzahl: zeile.anzahl, bruttopreis: zeile.einzel * zeile.anzahl })
    });
    B.korb = [];
    toast('Kassiert', `Rechnung ${B.beleg.nr}`, 'good');
    await zeichneKasse();
  } catch (err) {
    toast('Nicht kassiert', dbErrorToText(err), 'bad');
    knopf.disabled = false;
  }
}

async function zeichneKueche() {
  const bild = await api(`/api/betrieb/kueche?filiale=${B.filiale}&datum=${B.datum}`);
  if (!bild.gerichte.length) {
    $('#main').replaceChildren(el('div', { class: 'leer' },
      `Am ${bild.wochentag}, ${deDatum(bild.datum)}, bietet diese Filiale kein Gericht an. `
      + 'Zuerst den Tag in der Woche einplanen.'),
      el('p', {}, el('button', {
        class: 'btn gruen', type: 'button', onclick: () => setzeSicht('woche')
      }, 'Zur Woche')));
    return;
  }
  const form = el('form', { class: 'karte' },
    el('h3', {}, `Wer kocht am ${bild.wochentag}?`),
    el('p', { class: 'leise' },
      'Je Person gibt es nur einen Kocheintrag. Ein neuer Dienst ersetzt den bisherigen.'),
    el('div', { class: 'zeile' },
      el('label', { class: 'feld' }, 'Gericht',
        el('select', { id: 'koch-speise' },
          ...bild.gerichte.map((gericht) => el('option', { value: gericht.name }, gericht.name)))),
      el('label', { class: 'feld' }, 'Person',
        el('select', { id: 'koch-person' },
          ...bild.mannschaft.map((person) => el('option', { value: String(person.persnr) },
            person.name + (person.abwesend ? ' · abwesend' : (person.geplant ? '' : ' · nicht im Plan')))))),
      el('button', { class: 'btn gruen', type: 'submit' }, 'Einteilen')));
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const knopf = form.querySelector('button');
    knopf.disabled = true;
    try {
      const antwort = await post('/api/betrieb/kochen', {
        filiale: B.filiale,
        datum: B.datum,
        speise: $('#koch-speise').value,
        persnr: Number($('#koch-person').value)
      });
      toast('Küche', `${antwort.name} kocht ${antwort.speise}`, antwort.warnungen.length ? '' : 'good');
      for (const warnung of antwort.warnungen) toast('Hinweis', warnung);
      await zeichneKueche();
    } catch (err) {
      toast('Nicht eingeteilt', dbErrorToText(err), 'bad');
      knopf.disabled = false;
    }
  });
  const liste = el('div', { class: 'stapel' });
  for (const gericht of bild.gerichte) {
    const namen = gericht.koeche.length
      ? gericht.koeche.map((koch) => koch.name).join(', ')
      : 'niemand';
    liste.append(el('article', { class: 'karte' },
      el('div', { class: 'kicker' }, gericht.kategorie),
      el('h3', {}, gericht.name),
      el('p', {}, namen)));
  }
  $('#main').replaceChildren(el('div', { class: 'layout' }, form, liste));
}

async function zeichnePersonal() {
  const bild = await api(`/api/betrieb/personal?filiale=${B.filiale}&datum=${B.datum}`);
  const tabelle = el('table', { class: 'liste' },
    el('tr', {}, el('th', {}, 'Person'), el('th', {}, 'Qualifikation'),
      el('th', {}, 'Woche'), el('th', {}, 'Stand')));
  const kuerzel = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
  for (const person of bild.leute) {
    const wochen = el('div', { class: 'tage' });
    WOCHENTAGE.forEach((name, index) => {
      wochen.append(el('i', { class: person.tage.includes(name) ? 'an' : '', title: name }, kuerzel[index]));
    });
    let stand = person.bis ? `ausgeschieden ${deDatum(person.bis)}` : `seit ${deDatum(person.seit)}`;
    if (person.leitung) stand = `Leitung · ${stand}`;
    tabelle.append(el('tr', {},
      el('td', {}, el('a', { href: `/?tabelle=angestellte` }, person.name),
        el('div', { class: 'leise' }, String(person.persnr))),
      el('td', {}, person.qualifikationen || '–'),
      el('td', {}, wochen),
      el('td', {}, stand)));
  }
  const fehl = el('section', { class: 'stapel' }, el('h2', {}, 'Abwesenheiten'));
  if (!bild.abwesenheiten.length) fehl.append(el('p', { class: 'leise' }, 'Keine eingetragen.'));
  for (const eintrag of bild.abwesenheiten) {
    fehl.append(el('article', { class: 'karte' },
      el('strong', {}, eintrag.name),
      el('div', {}, eintrag.grund),
      el('div', { class: 'leise' },
        `${deDatum(eintrag.von)} – ${eintrag.bis ? deDatum(eintrag.bis) : 'offen'}`),
      eintrag.trifft_tag ? el('span', { class: 'marke-klein warn' }, 'trifft den gewählten Tag') : null));
  }
  $('#main').replaceChildren(
    el('p', { class: 'leise' },
      `${bild.filiale.name}, ${bild.wochentag} ${deDatum(bild.datum)}. `
      + 'Stammdaten, Qualifikationen und die Wochenplanung der Anwesenheit liegen in der ',
      el('a', { href: '/?tabelle=angestellte' }, 'Datenpflege'), '.'),
    tabelle,
    el('div', { style: 'height:16px' }),
    fehl);
}

const WOCHENTAGE = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];

$('#filiale').addEventListener('change', () => {
  B.filiale = Number($('#filiale').value);
  B.korb = [];
  B.beleg = null;
  merken();
  kopfAktualisieren();
  zeige();
});
$('#datum').addEventListener('change', () => {
  if (!$('#datum').value) return;
  B.datum = $('#datum').value;
  B.beleg = null;
  merken();
  kopfAktualisieren();
  zeige();
});
document.querySelectorAll('#reiter button').forEach((knopf) => {
  knopf.addEventListener('click', () => setzeSicht(knopf.dataset.sicht));
});

boot();
