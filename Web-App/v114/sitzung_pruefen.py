#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Dominik Kluge
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Sitzungswechsel im echten Browser: Haken und Kommentar bleiben bei der Planung, zu der das Blatt gehört (R93-01).

`leser_pruefen.py` läuft in `jsc` mit nachgebautem DOM — Blätter, Fokus und Zeitgeber über einen Wechsel der Planung
hinweg sieht es nicht. Genau dort lag R93-01: Ein Kommentar, im Blatt einer Planung getippt, landete nach dem Ablegen
einer anderen Datei in deren Status und Gerätespeicher; in seiner eigenen Planung kam er nie an. Hier läuft je Fall eine
Testkopie der Web App in Headless-Chrome, mit frischem Profil und mit der CSP der ausgelieferten Seite (`script-src`
mit den Hashes der drei Skripte der Testkopie, `connect-src 'self'` für das Protokoll, alles andere wie ausgeliefert):

* vor dem Skript der Web App ein **Taktgeber**: `setTimeout` und `setInterval` der Seite feuern nur, wenn der Treiber
  den Takt vorschiebt — keine Wanduhr, keine Frist als Prüfbedingung (E1093). Die virtuelle Zeit von Chrome taugt dafür
  nicht: Sie läuft weiter, während WebCrypto rechnet. Grenze: Auch Zeitgeber mit 0 ms warten auf den Takt; wartet die
  Web App beim Öffnen auf einen Zeitgeber, hängt der Fall bis zum Wächter — die Zwischenstände nennen dann den letzten
  Schritt;
* hinter dem Skript der **Treiber**: Er legt Dateien ab wie die Hand (`drop` auf das offene Blatt), tippt, setzt Haken,
  hält Asynchrones an **Schranken** fest (um `planungPruefen`, `statusAusSpeicher`, `behaelterVersiegeln`) und schickt
  Zwischenstände und Protokoll an den Server dieses Skripts (127.0.0.1, freier Port). Der Server nimmt Zwischenstände
  und Protokolle nur mit der Kennung dieses Laufs im Pfad an, mit gültiger, begrenzter Länge und als JSON-Objekt in
  der Form des Protokolls; das erste Ergebnis je Fall gilt. Alles andere bekommt 4xx mit Grund; eine Abweisung des
  eigenen Treibers macht den Fall rot, ein zweites Ergebnis und fremde Absender ändern nichts (R94-03);
* die Prüfplanungen aus der Saat von `tresor_pruefen.py --erzeugen`: `klartext.json` und derselbe Inhalt als Behälter
  `export.json` mit der Probe-Passphrase (E1094). B ist A mit anderem Titel, anderem `erstellt` und eigenen Kennungen.

Die Testkopie verlässt sich auf Namen der Web App — wer einen davon ändert, sieht es hier als Fehler im Protokoll
(W2-06):
* globale Funktionen `dateiLesen`, `planungPruefen`, `statusAusSpeicher`, `behaelterVersiegeln`, `melden`,
  `istBehaelter`, `kopfLesen`, `behaelterOeffnen`, `statusMerken` (S10), `statusGesichert` (S12), `merkenAbwarten`
  (S13) und die Konstanten
  `STATUS_SCHLUESSEL`, `STATUS_TYP`, `STATUS_VERSION` (S7, S10);
* in `zustand`: `planung`, `kacheln` (je `vorhaben` und `element`), `status`, `tresor`, `zieldatei` (S11) — und
  `themaVonHand`, das als einziges still wirkungslos bliebe (nur das Farbthema, ohne Einfluss auf die Messung); hieße
  `zieldatei` anders, prüfte S11 „nicht mit B verbunden“ nicht mehr, die übrigen Bedingungen von S11 trügen weiter;
* im Dokument die Kennungen `blatt-vorhaben`, `blatt-passphrase`, `passphrase-feld`, `passphrase-formular`,
  `btn-status` (S11, S12, S14), `blatt-statusdatei` und `statusdatei-inhalt` (S11, S14) und die Klassen `blatt` (an
  `dialog`), `kommentarfeld`, `statusschalter`; dazu die Anfänge „Vorhandene“ (S11) und „Neue“ (S14) der Knöpfe im
  Blatt „Status sichern“; für S15 und S16 (v103) die Kennungen `plan-unter`,
  `btn-klassen`, `klassen-unter`, `blatt-klassen`, `btn-ferien`, `ferien-unter`, `blatt-ferien` und `druckfassung`,
  die Klassen `ecke` (im Raster ein `div` mit `role="columnheader"`, in der Drucktafel ein `th`) und `verweis mehr`,
  das Ereignis `beforeprint` und der Anfang „„<Titel>“ geöffnet“ der Meldung nach dem Öffnen.
Jeder Fall prüft auch seinen Aufbau (Fokus, blur, Schranke, Saat); ein Fall, dessen Aufbau nicht stand, ist rot mit
„Aufbau: …“, nie grün.

Fälle (S1–S6 gegen 2.7.0 rot, E1092; S7 siehe dort; S8 gegen v94 vor dem Nachfassen rot, W1-01; S9 gegen den Stand
mit Runden ohne einen Abschluss je Blatt — dort hing die Seite, R-BF5-01; S10 gegen den Stand ohne Schranke
„Wiederaufnahme liest“, E1100; S11 und S12 gegen 2.7.1 rot, R94-01; S13 gegen 2.7.1 rot, R94-02; S14 gegen 2.8.0 rot,
weil dort kein Blatt „Status sichern“ erscheint, R95-01):
  S1  Kommentar im Blatt von A, Fokus im Feld; B auf das offene Blatt abgelegt (blur kommt nach dem Wechsel).
  S2  wie S1, ohne Fokus — nur der Entpreller (500 ms) trägt den Kommentar.
  S3  Kommentar im Blatt von A; A noch einmal abgelegt (dieselben Kennungen, neue Objekte).
  S4  A verschlüsselt, Kommentar getippt; B (Klartext) abgelegt — der Kommentar steht nirgends im Klartext.
      In S1, S3 und S4 stellt der Prüfstand die Reihenfolge von Safari selbst her (E1352, 25.11.2026): Safari 27.2 auf dem
      iPad meldet das blur beim Schließen des Blattes nach dem nächsten Bild, Chrome 158 sofort — blur und focusout des
      Browsers werden angehalten und nach dem nächsten Bild nachgereicht; die Ausgabe nennt, wann der Browser das blur
      meldete (vor dem Anhalten).
  S5  Haken im alten Raster, während die Wiederaufnahme von B angehalten ist.
  S6  Haken in A (verschlüsselt), sofort B abgelegt, während das Versiegeln angehalten ist.
  S7  Ein Stand von B liegt schon im Gerätespeicher; B wird abgelegt, seine Wiederaufnahme angehalten, dann C abgelegt —
      der Stand von B bleibt (R-BF2-01). S7 hält eine Regel fest, die erst das Abschließen vor dem Wechsel gefährdet;
      gegen 2.7.0 ist es grün.
  S8  A verschlüsselt, Kommentar getippt, B abgelegt; während das Versiegeln aus dem Abschließen angehalten ist, kommt
      weiterer Text ins noch offene Blatt — auch er gehört zu A, verschlüsselt, ohne Meldung.
  S9  Das offene Blatt baut sich neu auf (derselbe Weg wie ein Tipp in der Tagesliste über dem Blatt), getippt wird ins
      neue Feld, dann B abgelegt — das Abschließen endet, der Kommentar gehört zu A.
  S10 Ein Stand von B liegt schon im Gerätespeicher; B wird abgelegt, seine Wiederaufnahme angehalten, und währenddessen
      wird gemerkt wie mit ⌘S oder der Diskette — der Stand von B bleibt und wird wieder aufgenommen (R-BF5-08, E1100).
  S11 Diskette in A: Das Blatt „Status sichern“ erscheint (R95-01, E1163); „Vorhandene Statusdatei wählen …“ getippt,
      der Öffnen-Dialog steht offen (eine Schranke der Testkopie); B wird abgelegt, dann liefert der Wähler die für A
      gewählte Datei — sie wird nicht mit B verbunden, kein Schreibrecht erbeten, nichts geschrieben, ein Hinweis
      (R94-01, E1113). Der Sichern-Dialog wird auf diesem Weg nie gefragt.
  S12 Diskette in A ohne Dateiwähler, das Teilen-Blatt steht offen (Schranke); B wird abgelegt, dann schließt das
      Blatt — B gilt nicht als gesichert, keine Erfolgsmeldung, ein Hinweis (R94-01, E1113).
  S13 A verschlüsselt, Kommentar getippt, B abgelegt; jedes Mal, wenn ein Versiegeln aus dem Abschließen an der
      Schranke ankommt, kommt ein Zeichen dazu — das Abschließen kommt nie zur Ruhe. A bleibt offen, eine Meldung sagt
      es, und nach dem Schließen des Blattes steht das zuletzt Getippte verschlüsselt im Speicher von A (R94-02, E1114).
  S14 Haken in A, Diskette: Das Blatt „Status sichern“ erscheint; „Neue Statusdatei anlegen …“ getippt, der
      Sichern-Dialog steht offen (Schranke) und liefert dann eine leere Datei — sie wird verbunden, der Stand einmal
      hineingeschrieben, die Meldung wie bisher; der Öffnen-Dialog wird nie gefragt, kein Schreibrecht erbeten
      (R95-01, E1163). Ohne Wechsel der Planung: A bleibt offen. Am offenen Blatt wird die Lage der zwei Knöpfe
      gemessen: nebeneinander und ganz im Blatt (R-BH2-06, E1185); der zweite Klick eines Doppelklicks auf seinen Grund
      schließt es nicht (R-BH8-W1-04), ein einfacher Klick schon (R-BH8N-03).
  S15 Zahlformen bei 1 (v103, Zug BO2): Aus A wird eine Planung mit 1 Woche, 1 Klasse/Kurs, 1 Sonderzeile, einem
      Vorhaben mit 4 Links und einem Stand auf diesem Gerät, den die Datei überholt hat. Gelesen werden die
      Kennzahlen, die Ecke des Rasters, die Kachel („+ 1 weiterer Link“), die Unterzeilen der Blätter „Klassen/Kurse“
      und „Unterrichtsfreie Zeiten“, die Ecke der Drucktafel und die Meldung nach dem Öffnen (W5a-5, W5a-6, W5a-7, W5b-1, W5b-20,
      W5b-30, W5b-31). Gegenprobe G921 (`wort` immer in der Mehrzahl): rot.
  S16 Dasselbe mit je 2 (5 Links, 2 überholte Einträge): die Mehrzahl, auch in der neu gefassten Meldung nach dem
      Öffnen (W5b-20). Gegenprobe G921: grün.
  S17 Haken in A, „Vorhandene Statusdatei wählen …“; während der Browser nach dem Schreibrecht fragt, „Neue Statusdatei
      anlegen …“. Das Schreibrecht kommt, die Web App liest die vorhandene Datei (Schranke), dann liefert der
      Sichern-Dialog die neue: Sie wird sofort geschrieben, ohne „Die Datei wird bereits geschrieben …“, die vorher
      gewählte bleibt unverändert (F104-09, seit 2.9.9; zuerst rot an 2.9.8).
  S18 Derselbe Ablauf wie S17 bis zum Ende: Die zweite Datei („Neue Statusdatei anlegen …“) ist verbunden und einmal
      geschrieben, die erste („Vorhandene Statusdatei wählen …“) hat das Lesen freigegeben. Dann wird dieselbe Planung
      noch einmal abgelegt, ein zweites Vorhaben bekommt einen Haken, und die Diskette wird getippt. Erwartet: Die
      Verbindung zur zweiten Datei bleibt über das Neuöffnen, die Diskette fragt nicht nach einer Datei, und der Stand
      mit beiden Haken landet in der zweiten Datei; in die erste wird nie geschrieben. Löst sich die Verbindung beim
      Neuöffnen, ist der Fall rot, auch wenn eine Meldung es sagt (R106-06). Die Zeitfolge steht wie in S17 an Schranken (Frage nach dem Schreibrecht, Lesen der ersten
      Datei, Sichern-Dialog), nicht an Fristen; geschrieben wird am Ende durch den Tipp auf die Diskette, nicht durch
      die Uhr. Der Fall verlässt sich zusätzlich auf `schreibtGerade` in `zustand` (wie S17) und auf ein zweites
      Vorhaben in der Saat.
  S19 Der Ablauf von S18, nur gibt die erste Datei das Lesen erst frei, nachdem dieselbe Planung noch einmal abgelegt
      ist. Die zweite Datei ist dann verbunden und geschrieben und bleibt es über das Neuöffnen. Erwartet: Das überholte
      Verbinden der ersten Datei endet ohne den Hinweis „Inzwischen ist eine andere Planung offen …“, in die erste Datei
      wird nie geschrieben (F106-04 (1), seit 2.9.11; zuerst rot an 2.9.10).
  S20 Haken in A, „Neue Statusdatei anlegen …“: Datei a ist verbunden. Von außen ersetzt (kein JSON), meldet die Uhr sie
      einmal. Dann lässt sich in a nicht mehr schreiben (verschoben): Der Tipp auf die Diskette löst die Verbindung und
      sagt es. Über die Diskette wird Datei b angelegt und verbunden und danach ebenfalls von außen ersetzt. Erwartet:
      Die Uhr meldet auch b einmal, beim zweiten Lauf schweigt sie, b bleibt verbunden und wird nicht überschrieben
      (F106-04 (2), seit 2.9.11; zuerst rot an 2.9.10). Die Uhr ist der Taktgeber (+5 s), keine Frist. Der Fall verlässt
      sich zusätzlich auf `zieldateiFremdGemeldet` in `zustand` und auf den Anfang „Die verbundene Datei wurde nicht
      überschrieben“ der Meldung.
  S21 Wie S19, nur steht die Frage nach dem Schreibrecht der ersten Datei noch, während die zweite gewählt, verbunden und
      geschrieben und dieselbe Planung noch einmal abgelegt wird. Dann wird das Schreibrecht erteilt. Erwartet: kein
      Hinweis „Inzwischen ist eine andere Planung offen …“, die erste Datei wird weder gelesen noch geschrieben
      (F106-04 (1), seit 2.9.11; zuerst rot an 2.9.10).
  S22 Wie S21, nur scheitert die Frage nach dem Schreibrecht (keine Nutzergeste mehr). Erwartet dasselbe, und das Blatt
      „Schreibrecht erteilen …“ erscheint nicht.
  S23 Wie S20, nur wird Datei b über „Vorhandene Statusdatei wählen …“ verbunden (leer, mit Schreibrecht). Erwartet
      dasselbe: Die Uhr meldet auch b einmal.
  S24 Kommentar in A getippt, noch nicht übernommen; der Browser druckt (`beforeprint`). Erwartet: Die Druckfassung trägt den
      Kommentar, er steht im Gerätespeicher, und das Blatt bleibt offen (G110-52, seit 3.0.2; zuerst rot an 3.0.1).
  S25 „Heute“ offen, darüber das Blatt eines Vorhabens, die Eingabe steht in keinem Feld (wie in Safari nach dem Tipp auf einen
      Knopf): Eine Meldung erscheint im obersten Blatt, nach dessen Schließen in dem darunter. Danach dasselbe in umgekehrter
      Folge (G110-37, seit 3.0.2; zuerst rot an 3.0.1).
In jedem Fall ist am Ende kein Blatt mehr offen. In S1 bis S14 zudem: Kennungen stehen nur unter dem Schlüssel ihrer
Planung, und außer denen von A und B gibt es keinen Schlüssel (in S7 kommt der von C dazu). Die Meldung „… gehört zur vorher
geöffneten Planung“ steht nur in S5 — sonst hat das Abschließen alles übernommen, und ein spätes blur bleibt still.

Aufruf:
  python3 sitzung_pruefen.py --tresor ORDNER                 die Fälle in Headless-Chrome
  python3 sitzung_pruefen.py --selbsttest                    der Ergebnis-Server gegen falsche Anfragen (R94-03)
  python3 sitzung_pruefen.py --tresor ORDNER --dienen ZIEL [--port N] [--frist S] [--stand STAND]
        nur den Server mit den Testkopien (für die Messung in WebKit, iOS-Simulator); die Seiten nacheinander öffnen,
        nie zwei zugleich (sie teilen den Gerätespeicher); jede Testkopie wird nur einmal ausgeliefert, ein erneutes
        Laden bekommt eine Seite ohne Skript, mit `--stand` ebenso jeder Abruf ohne `?stand=STAND` (ein Tab, den
        Safari aus einem früheren Lauf wiederherstellt). Jedes Protokoll als ZIEL/<Fall>.json; Ende, wenn für jeden Fall ein Protokoll da oder eines abgewiesen ist,
        oder nach S Sekunden (Vorgabe 900). Wo der Browser kein `DragEvent` mit Datei bauen lässt, ruft der
        Treiber den Leser selbst; das zählt hier, und die Ausgabe nennt den Weg.
ORDNER ist der Ausgabeordner von `tresor_pruefen.py --erzeugen`. Braucht Google Chrome (`CHROME` setzt einen anderen
Pfad); fehlt es, ist das rot — nie übersprungen. Die Schlusszeile nennt die Fassung von Chrome. Ergebnis: Exit 0/1 (auch
mit `--dienen`: 1, sobald ein Fall rot ist oder fehlt); ein Abbruch vor dem ersten Fall — Saat, Aufbau der Web App,
Server — beginnt mit „sitzung_pruefen.py:“.
"""

import argparse
import base64
import hashlib
import http.server
import json
import os
import re
import secrets
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

HIER = Path(__file__).resolve().parent
HTML = HIER / "unterrichtsplanung-ansicht.html"
CHROME = os.environ.get("CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
PASSPHRASE = "Ein Satz, den man behält — mit ä und ß"  # die Probe-Passphrase aus tresor_pruefen.py
FAELLE = ("S1", "S2", "S3", "S4", "S5", "S6", "S7", "S8", "S9", "S10", "S11", "S12", "S13", "S14", "S15", "S16", "S17",
          "S18", "S19", "S20", "S21", "S22", "S23", "S24", "S25")
# S20: Anfang der Meldung, wenn die verbundene Statusdatei nicht gilt, und die Meldung, wenn sich nicht schreiben ließ.
NICHT_UEBERSCHRIEBEN = "Die verbundene Datei wurde nicht überschrieben"
NICHT_SCHREIBBAR = "In die verbundene Datei ließ sich nicht schreiben."
SITZUNG_UNRUHIG = "Im Blatt laufen noch Änderungen"  # Anfang der Meldung der Web App (E1114; Wortlaut seit 2.9.7 nach W5b-26)
AUSGABE_VERFALLEN = "Inzwischen ist eine andere Planung offen"  # Anfang des Hinweises der Web App (E1113)
# S18: Teil der Meldung nach dem Öffnen, wenn die verbundene Statusdatei zur vorigen Planung gehörte.
VERBINDUNG_GELOEST = "wurde die Verbindung gelöst"
MIT_FOKUS = ("S1", "S3", "S4")
KOMMENTAR = "Kommentar aus A — Sitzungsprobe"
KOMMENTAR_WEITER = KOMMENTAR + ", weitergetippt"  # S8: beginnt mit KOMMENTAR, damit die Klartextprüfung ihn findet
KENNUNG = "e-1"
B_TITEL = "Sitzungsprobe B"
B_ERSTELLT = "2026-11-01T08:00:00.000Z"
C_TITEL = "Sitzungsprobe C"
C_ERSTELLT = "2026-11-02T08:00:00.000Z"
SCHLUESSEL = "unterrichtsplanung.status:"
# S15 und S16 (v103, Zug BO2): eine Prüfplanung aus A mit je 1 und je 2 — eigenes `erstellt`, der Stempel der Datei und
# der ältere Stempel des Stands auf diesem Gerät, den die Datei überholt hat.
ZAHLFAELLE = {"S15": 1, "S16": 2}
Z_ERSTELLT = "2026-11-03T08:00:00.000Z"
Z_DATEI = "2026-11-20T08:00:00.000Z"
Z_GERAET = "2026-11-10T08:00:00.000Z"
FRIST = 120  # Wächter je Fall: bricht nur einen hängenden Lauf ab — immer rot, nie eine Prüfbedingung (B15)
# Der Ergebnis-Server nimmt nur, was ein Treiber dieses Laufs schickt (R94-03, E1115): zuerst der Pfad mit Fall und
# Lauf-Kennung, dann eine gültige, begrenzte Länge, gelesen mit Frist, dann ein JSON-Objekt mit den Feldern des
# Protokolls. Das erste Ergebnis je Fall gilt. Abgewiesenes bekommt 4xx mit Grund und steht in `abweisungen`.
GROESSTE_LAENGE = 4 * 1024 * 1024  # ein Protokoll misst einige Kilobyte
LESEFRIST = 10  # Sekunden je Lesen: bricht nur einen hängenden Absender ab — der Fall ist dann rot (B15)

# Vor dem Skript der Web App: Zeitgeber der Seite laufen am Takt des Treibers (E1093).
TAKTGEBER = r"""
(() => {
  const schlange = [];
  let jetzt = 0;
  let naechste = 1;
  const planen = (rueckruf, ms, args, wiederholt) => {
    const id = naechste;
    naechste += 1;
    const abstand = Math.max(0, Number(ms) || 0);
    schlange.push({ id, faellig: jetzt + abstand, rueckruf, args, wiederholt: wiederholt ? Math.max(1, abstand) : 0 });
    return id;
  };
  const weg = (id) => {
    const i = schlange.findIndex((e) => e.id === id);
    if (i >= 0) schlange.splice(i, 1);
  };
  window.setTimeout = (rueckruf, ms, ...args) => planen(rueckruf, ms, args, false);
  window.setInterval = (rueckruf, ms, ...args) => planen(rueckruf, ms, args, true);
  window.clearTimeout = weg;
  window.clearInterval = weg;
  window.__takt = {
    vor(ms) {
      const ziel = jetzt + ms;
      for (;;) {
        schlange.sort((a, b) => a.faellig - b.faellig || a.id - b.id);
        const e = schlange[0];
        if (!e || e.faellig > ziel) break;
        jetzt = e.faellig;
        if (e.wiederholt) e.faellig += e.wiederholt; else schlange.shift();
        try {
          if (typeof e.rueckruf === "function") e.rueckruf(...e.args);
        } catch (fehler) {
          window.__taktFehler = String(fehler && fehler.stack || fehler);
        }
      }
      jetzt = ziel;
    },
  };
})();
"""

# Hinter dem Skript der Web App: der Treiber eines Falls.
TREIBER = r"""
(async () => {
  const FALL = __FALL__;
  const LAUF = __LAUF__;
  const A_TEXT = __A_TEXT__;
  const A_GEHEIM = __A_GEHEIM__;
  const B_TEXT = __B_TEXT__;
  const B_TITEL = __B_TITEL__;
  const B_ERSTELLT = __B_ERSTELLT__;
  const C_TEXT = __C_TEXT__;
  const KOMMENTAR = __KOMMENTAR__;
  const KOMMENTAR_WEITER = __KOMMENTAR_WEITER__;
  const KENNUNG = __KENNUNG__;
  const Z_ERSTELLT = __Z_ERSTELLT__;
  const Z_DATEI = __Z_DATEI__;
  const Z_GERAET = __Z_GERAET__;
  const prot = { fall: FALL, schritte: [], meldungen: [], weg: "" };
  const titel = () => (zustand.planung ? zustand.planung.titel : "keine");
  // Je Schritt ein Zwischenstand an den Server: Hängt ein Fall, nennt der Wächter den letzten Schritt. Vor dem
  // Ergebnis kommen alle an — sonst beendete der Treiber den Browser über einem halben, und dessen Abweisung machte den
  // Fall rot (R-BG8-W1-08).
  const unterwegs = [];
  const schritt = (text) => {
    prot.schritte.push(text + " — " + titel());
    unterwegs.push(fetch("/zwischen/" + FALL + "/" + LAUF, { method: "POST", body: JSON.stringify(prot) })
      .catch(() => {}));
  };
  const bilder = (n) => new Promise((fertig) => {
    const eins = () => { if (n <= 0) fertig(); else { n -= 1; window.requestAnimationFrame(eins); } };
    eins();
  });
  let tresorA = null;
  try {
    window.localStorage.clear();
    zustand.themaVonHand = true;

    // Mitschnitt: Meldungen, Öffnungen, Versiegelungen.
    const meldenVorher = melden;
    melden = (text, warnend) => { prot.meldungen.push(String(text)); return meldenVorher(text, warnend); };
    let letzteOeffnung = null;
    const lesenVorher = dateiLesen;
    dateiLesen = (datei) => { letzteOeffnung = lesenVorher(datei); return letzteOeffnung; };
    const versiegelungen = new Set();
    let versiegelnSchranke = null;
    let beimAnhalten = null;  // S8: einmal gerufen, sobald ein Versiegeln an der Schranke wartet
    const versiegelnVorher = behaelterVersiegeln;
    behaelterVersiegeln = (...args) => {
      const schranke = versiegelnSchranke;
      if (schranke && beimAnhalten) {
        const angekommen = beimAnhalten;
        beimAnhalten = null;
        angekommen();
      }
      const lauf = (async () => {
        if (schranke) await schranke;
        return versiegelnVorher(...args);
      })();
      versiegelungen.add(lauf);
      lauf.finally(() => versiegelungen.delete(lauf)).catch(() => {});
      return lauf;
    };
    // Bis kein Versiegeln mehr läuft und seine Rückrufe durch sind.
    const ruhe = async () => {
      while (versiegelungen.size) await Promise.allSettled([...versiegelungen]);
      await Promise.resolve();
      await Promise.resolve();
    };

    // Ablegen wie die Hand: `drop` auf das offene Blatt (oder die Seite); nur wo der Browser kein `DragEvent` mit Datei
    // bauen lässt, ruft der Treiber den Leser selbst — das Protokoll sagt, welcher Weg lief.
    const ablegen = (text, name) => {
      const datei = new File([text], name, { type: "application/json" });
      letzteOeffnung = null;
      let ereignis = null;
      try {
        const uebergabe = new DataTransfer();
        uebergabe.items.add(datei);
        ereignis = new DragEvent("drop", { bubbles: true, cancelable: true, dataTransfer: uebergabe });
      } catch { ereignis = null; }
      if (ereignis && ereignis.dataTransfer && ereignis.dataTransfer.files.length === 1) {
        (document.querySelector("dialog.blatt[open]") || document.body).dispatchEvent(ereignis);
        if (!prot.weg) prot.weg = "drop";
      }
      if (!letzteOeffnung) {
        prot.weg = "dateiLesen (kein drop mit Datei in diesem Browser)";
        dateiLesen(datei);
      }
      return letzteOeffnung;
    };
    const passphraseEingeben = () => new Promise((fertig) => {
      const blatt = document.getElementById("blatt-passphrase");
      const ausfuellen = () => {
        document.getElementById("passphrase-feld").value = __PASSPHRASE__;
        document.getElementById("passphrase-formular").requestSubmit();
        fertig();
      };
      if (blatt.open) { ausfuellen(); return; }
      const beobachter = new MutationObserver(() => {
        if (blatt.open) { beobachter.disconnect(); ausfuellen(); }
      });
      beobachter.observe(blatt, { attributes: true, attributeFilter: ["open"] });
    });
    // A öffnen und den Aufbau festhalten: `erstellt` und der Anfangsstand von e-1 (die Saat).
    const oeffnenA = async (text, name, verschluesselt) => {
      const offen = ablegen(text, name);
      if (verschluesselt) await Promise.race([passphraseEingeben(), offen]);
      await offen;
      const e = zustand.planung ? zustand.planung.eintraege.find((x) => x.id === KENNUNG) : null;
      prot.aErstellt = zustand.planung ? zustand.planung.erstellt : null;
      prot.aAnfang = e ? { erledigt: Boolean(e.erledigt), kommentar: e.kommentar || "" } : null;
      schritt("geöffnet: " + name);
    };
    const postenVon = (id) => zustand.kacheln.find((k) => k.vorhaben.id === id);
    const blattVon = (id) => {
      const posten = postenVon(id);
      if (!posten) throw new Error("keine Kachel für " + id);
      posten.element.click();
      const blatt = document.getElementById("blatt-vorhaben");
      if (!blatt.open) throw new Error("das Vorhaben-Blatt ist nicht offen");
      return blatt;
    };
    // Kommentar tippen, dann eine Datei ablegen; danach auf das blur des Feldes warten, das nach dem Schließen des
    // Blattes kommt — mit Fokus das nachgereichte (siehe unten) — ein Ereignis, keine Frist (höchstens 30 Bilder; ob der
    // Fall dann noch gilt, entscheidet die Bewertung am Aufbau).
    const tippenUndAblegen = async (fokus, text, name) => {
      const blatt = blattVon(KENNUNG);
      const feld = blatt.querySelector(".kommentarfeld");
      const planungBeimTippen = zustand.planung;
      let blurWann = "";
      const blurDa = new Promise((fertig) => feld.addEventListener("blur", () => {
        blurWann = zustand.planung === planungBeimTippen ? "vor dem Wechsel" : "nach dem Wechsel";
        fertig();
      }, { once: true }));
      // Die Reihenfolge von Safari, gleich in welchem Browser (E1352, gemessen 25.11.2026): Safari 27.2 auf dem iPad meldet
      // das blur beim Schließen des Blattes erst nach dem nächsten Bild, also nach dem Wechsel der Planung; Chrome 158
      // meldet es sofort im `close()`, vor dem Wechsel — dann käme der Fall nie zustande. Das erste blur des Feldes, das
      // der Browser selbst meldet, hält der Prüfstand darum am `window` an (Capture, vor jedem Zuhörer am Feld), ebenso
      // das erste focusout, und reicht beide nach dem nächsten Bild nach — erst blur, dann focusout. Die Web App hört am
      // Kommentarfeld heute nur auf blur (Z-BK0a-01): Hörte sie auf ein Ereignis, das hier nicht angehalten wird, liefe ihr
      // Zuhörer in Chrome sofort, und der Aufbau bliebe grün, ohne den späten Weg zu messen — dann gehört es hier dazu.
      // `blurBrowser` hält fest, wann der Browser das blur meldete (vor dem Anhalten).
      if (fokus) {
        const angehalten = new Set();
        let nachgereicht = false;
        const anhalten = (ereignis) => {
          if (ereignis.target !== feld || !ereignis.isTrusted || angehalten.has(ereignis.type)) return;
          angehalten.add(ereignis.type);
          if (ereignis.type === "blur") {
            prot.blurBrowser = zustand.planung === planungBeimTippen ? "vor dem Wechsel" : "nach dem Wechsel";
          }
          ereignis.stopImmediatePropagation();
          if (nachgereicht) return;
          nachgereicht = true;
          requestAnimationFrame(() => {
            window.removeEventListener("blur", anhalten, true);
            window.removeEventListener("focusout", anhalten, true);
            feld.dispatchEvent(new FocusEvent("blur"));
            feld.dispatchEvent(new FocusEvent("focusout", { bubbles: true }));
          });
        };
        window.addEventListener("blur", anhalten, true);
        window.addEventListener("focusout", anhalten, true);
      }
      if (fokus) feld.focus();
      prot.fokusImFeld = document.activeElement === feld;
      feld.value = KOMMENTAR;
      feld.dispatchEvent(new Event("input"));
      schritt("getippt");
      await ablegen(text, name);
      schritt("übernommen");
      if (prot.fokusImFeld) await Promise.race([blurDa, bilder(30)]);
      prot.blurGesehen = Boolean(blurWann);
      prot.fokusNachher = document.activeElement === feld;
      prot.feldVerbunden = feld.isConnected;
      prot.blur = blurWann ? "blur " + blurWann : "kein blur";
      window.__takt.vor(600);
      schritt("Takt +600 ms (Entpreller)");
    };

    if (FALL === "S1" || FALL === "S2") {
      await oeffnenA(A_TEXT, "A.json", false);
      await tippenUndAblegen(FALL === "S1", B_TEXT, "B.json");
    } else if (FALL === "S3") {
      await oeffnenA(A_TEXT, "A.json", false);
      await tippenUndAblegen(true, A_TEXT, "A.json");
    } else if (FALL === "S4") {
      await oeffnenA(A_GEHEIM, "A-verschluesselt.json", true);
      tresorA = zustand.tresor;
      prot.aVerschluesselt = Boolean(tresorA);
      await tippenUndAblegen(true, B_TEXT, "B.json");
    } else if (FALL === "S5") {
      await oeffnenA(A_TEXT, "A.json", false);
      let auf = null;
      let angehalten = null;
      const angehaltenDa = new Promise((fertig) => { angehalten = fertig; });
      const ausVorher = statusAusSpeicher;
      statusAusSpeicher = async (planung) => {
        if (planung && planung.titel === B_TITEL && !auf) {
          await new Promise((fertig) => { auf = fertig; angehalten(); });
        }
        return ausVorher(planung);
      };
      const offenB = ablegen(B_TEXT, "B.json");
      await Promise.race([angehaltenDa, offenB]);
      prot.angehalten = Boolean(auf);
      schritt("Wiederaufnahme angehalten");
      const altePosten = postenVon(KENNUNG);
      prot.altesRaster = Boolean(altePosten && zustand.planung && !zustand.planung.eintraege.includes(altePosten.vorhaben));
      if (altePosten) {
        altePosten.element.click();
        const schalter = document.querySelector("#blatt-vorhaben[open] .statusschalter");
        prot.hakenGesetzt = Boolean(schalter);
        if (schalter) schalter.click();
        schritt("Haken am alten Raster");
      }
      if (auf) auf();
      await offenB;
      schritt("übernommen");
      window.__takt.vor(600);
    } else if (FALL === "S6") {
      await oeffnenA(A_GEHEIM, "A-verschluesselt.json", true);
      tresorA = zustand.tresor;
      prot.aVerschluesselt = Boolean(tresorA);
      const blatt = blattVon(KENNUNG);
      let auf = null;
      versiegelnSchranke = new Promise((fertig) => { auf = fertig; });
      // Erst wenn B als Planung bestanden hat, geht die Schranke auf — als Mikrotask, also nach allem, was das Öffnen
      // danach ohne Warten tut.
      const pruefenVorher = planungPruefen;
      planungPruefen = (roh) => {
        const planung = pruefenVorher(roh);
        if (planung.titel === B_TITEL && auf) {
          const oeffnen = auf;
          auf = null;
          queueMicrotask(() => { versiegelnSchranke = null; oeffnen(); });
        }
        return planung;
      };
      blatt.querySelector(".statusschalter").click();
      // Der Beleg des Aufbaus: Der Haken hat ein Versiegeln angestoßen, und es wartet an der Schranke.
      prot.versiegelnAngehalten = versiegelungen.size > 0 && versiegelnSchranke !== null;
      schritt("Haken gesetzt, Versiegeln angehalten");
      await ablegen(B_TEXT, "B.json");
      schritt("übernommen");
      if (auf) { versiegelnSchranke = null; auf(); prot.schrankeNieGeoeffnet = true; }
    } else if (FALL === "S7") {
      await oeffnenA(A_TEXT, "A.json", false);
      // Ein Stand von B auf diesem Gerät, noch nicht abgelegt.
      window.localStorage.setItem(STATUS_SCHLUESSEL + ":" + B_ERSTELLT, JSON.stringify({
        typ: STATUS_TYP, version: STATUS_VERSION,
        eintraege: { "B-e-1": { erledigt: true, kommentar: "", geaendert: new Date(Date.now() - 60000).toISOString() } },
      }));
      let auf = null;
      let angehalten = null;
      const angehaltenDa = new Promise((fertig) => { angehalten = fertig; });
      const ausVorher = statusAusSpeicher;
      statusAusSpeicher = async (planung) => {
        if (planung && planung.titel === B_TITEL && !auf) {
          await new Promise((fertig) => { auf = fertig; angehalten(); });
        }
        return ausVorher(planung);
      };
      const offenB = ablegen(B_TEXT, "B.json");
      await Promise.race([angehaltenDa, offenB]);
      prot.angehalten = Boolean(auf);
      schritt("Wiederaufnahme von B angehalten");
      await ablegen(C_TEXT, "C.json");
      schritt("C übernommen");
      if (auf) auf();
      await offenB;
      schritt("B zu Ende (überholt)");
    } else if (FALL === "S15" || FALL === "S16") {
      // Zahlformen (v103, Zug BO2): aus A eine Planung mit je 1 (S15) und je 2 (S16) — Wochen, Klassen/Kurse,
      // Sonderzeilen, Unterrichtswochen, weitere Links an einer Kachel und überholte Einträge dieses Geräts.
      const n = FALL === "S15" ? 1 : 2;
      const p = JSON.parse(A_TEXT);
      const unterricht = p.klassen.find((k) => (k.art || "unterricht") === "unterricht");
      const sonder = p.klassen.find((k) => k.art === "klassenleitung");
      const vorlage = p.eintraege.find((e) => e.id === KENNUNG);
      if (!unterricht || !sonder || !vorlage) throw new Error("Aufbau: Die Saat trägt keine Unterrichts- und Sonderzeile");
      p.titel = "Zahlformen " + n;
      p.erstellt = Z_ERSTELLT;
      p.wochen = n;
      p.frei = [];
      p.ferien = [];
      p.klassen = n === 1 ? [unterricht, sonder]
        : [unterricht, { ...unterricht, id: "k-3", name: "K7b" }, sonder,
           { ...sonder, id: "k-4", name: "Vertretungen", art: "vertretungen", fach: "" }];
      p.eintraege = Array.from({ length: n }, (_, i) => ({
        ...vorlage, id: "z-" + (i + 1), klasseId: unterricht.id, woche: 0, titel: "Zahlform " + (i + 1),
        links: i > 0 ? [] : Array.from({ length: 3 + n },
                                        (_, j) => ({ titel: "Link " + (j + 1), url: "https://3ducation.org/" + j })),
        statusGeaendert: Z_DATEI,
      }));
      // Je Vorhaben ein älterer Stand auf diesem Gerät: Die Datei hat ihn überholt — die Web App verwirft ihn und sagt es.
      window.localStorage.setItem(STATUS_SCHLUESSEL + ":" + Z_ERSTELLT, JSON.stringify({
        typ: STATUS_TYP, version: STATUS_VERSION,
        eintraege: Object.fromEntries(p.eintraege.map((e) => [e.id, { erledigt: true, kommentar: "", geaendert: Z_GERAET }])),
      }));
      await ablegen(JSON.stringify(p), "Zahlformen.json");
      schritt("geöffnet: Zahlformen.json");
      const text = (wahl) => { const e = document.querySelector(wahl); return e ? e.textContent : null; };
      const zahl = {
        kennzahlen: text("#plan-unter"),
        ecke: text('div.ecke[role="columnheader"] span'),
        mehr: text(".verweis.mehr"),
        oeffnen: prot.meldungen.find((m) => m.startsWith("„" + p.titel + "“ geöffnet")) || null,
      };
      // Die Blätter „Klassen/Kurse“ und „Unterrichtsfreie Zeiten“ über ihre Knöpfe, je danach geschlossen.
      for (const [knopf, feld, name] of [["btn-klassen", "#klassen-unter", "klassen"],
                                         ["btn-ferien", "#ferien-unter", "ferien"]]) {
        document.getElementById(knopf).click();
        await bilder(1);
        zahl[name] = text(feld);
        const offen = document.querySelector("dialog.blatt[open]");
        zahl[name + "Blatt"] = offen ? offen.id : null;
        if (offen) offen.close();
        await bilder(1);
      }
      // Die Drucktafel, wie `beforeprint` sie baut; `afterprint` räumt sie wieder ab.
      zahl.druckWeg = "onbeforeprint" in window ? "beforeprint" : "keiner";
      window.dispatchEvent(new Event("beforeprint"));
      zahl.druck = text("#druckfassung th.ecke span");
      window.dispatchEvent(new Event("afterprint"));
      prot.zahl = zahl;
      schritt("Zahlformen gelesen");
    } else if (FALL === "S8") {
      await oeffnenA(A_GEHEIM, "A-verschluesselt.json", true);
      tresorA = zustand.tresor;
      prot.aVerschluesselt = Boolean(tresorA);
      const blatt = blattVon(KENNUNG);
      const feld = blatt.querySelector(".kommentarfeld");
      const planungBeimTippen = zustand.planung;
      let blurWann = "";
      const blurDa = new Promise((fertig) => feld.addEventListener("blur", () => {
        blurWann = zustand.planung === planungBeimTippen ? "vor dem Wechsel" : "nach dem Wechsel";
        fertig();
      }, { once: true }));
      feld.focus();
      prot.fokusImFeld = document.activeElement === feld;
      feld.value = KOMMENTAR;
      feld.dispatchEvent(new Event("input"));
      schritt("getippt");
      // Das Versiegeln, das der Abschluss beim Ablegen von B anstößt, hält an der Schranke — und derweil kommt weiterer
      // Text ins noch offene Blatt (W1-01). Der Entpreller dieser Eingabe feuert erst am Takt, nach dem Wechsel.
      let auf = null;
      versiegelnSchranke = new Promise((fertig) => { auf = fertig; });
      const angekommen = new Promise((fertig) => { beimAnhalten = () => fertig(true); });
      const offenB = ablegen(B_TEXT, "B.json");
      prot.versiegelnAngehalten = await Promise.race([angekommen, offenB.then(() => false)]);
      feld.value = KOMMENTAR_WEITER;
      feld.dispatchEvent(new Event("input"));
      prot.weitergetippt = blatt.open && feld.isConnected && zustand.planung === planungBeimTippen;
      schritt("weitergetippt, Versiegeln angehalten");
      versiegelnSchranke = null;
      auf();
      await offenB;
      schritt("übernommen");
      await Promise.race([blurDa, bilder(30)]);
      prot.blur = blurWann ? "blur " + blurWann : "kein blur";
      window.__takt.vor(600);
      schritt("Takt +600 ms (Entpreller)");
    } else if (FALL === "S9") {
      await oeffnenA(A_TEXT, "A.json", false);
      const blatt = blattVon(KENNUNG);
      const feldAlt = blatt.querySelector(".kommentarfeld");
      // Das offene Blatt baut sich neu auf — derselbe Weg wie ein Tipp auf dieses Vorhaben in der Tagesliste, die ⌘D
      // über das Blatt legt: `vorhabenZeigen` bei offenem Blatt (R-BF5-01). Hier über den Klick der Kachel.
      postenVon(KENNUNG).element.click();
      const feld = blatt.querySelector(".kommentarfeld");
      prot.neuAufgebaut = blatt.open && feld !== feldAlt && !feldAlt.isConnected;
      const planungBeimTippen = zustand.planung;
      let blurWann = "";
      const blurDa = new Promise((fertig) => feld.addEventListener("blur", () => {
        blurWann = zustand.planung === planungBeimTippen ? "vor dem Wechsel" : "nach dem Wechsel";
        fertig();
      }, { once: true }));
      feld.focus();
      feld.value = KOMMENTAR;
      feld.dispatchEvent(new Event("input"));
      schritt("Blatt neu aufgebaut, getippt");
      await ablegen(B_TEXT, "B.json");
      schritt("übernommen");
      // Auf das späte blur warten wie in S1/S8 — sonst käme eine Meldung erst nach dem Protokoll (Gegenprobe G413).
      await Promise.race([blurDa, bilder(30)]);
      prot.blur = blurWann ? "blur " + blurWann : "kein blur";
      window.__takt.vor(600);
      schritt("Takt +600 ms (Entpreller)");
    } else if (FALL === "S10") {
      await oeffnenA(A_TEXT, "A.json", false);
      // Ein Stand von B auf diesem Gerät, noch nicht abgelegt (wie S7).
      window.localStorage.setItem(STATUS_SCHLUESSEL + ":" + B_ERSTELLT, JSON.stringify({
        typ: STATUS_TYP, version: STATUS_VERSION,
        eintraege: { "B-e-1": { erledigt: true, kommentar: "",
                                geaendert: new Date(Date.now() - 60000).toISOString() } },
      }));
      let auf = null;
      let angehalten = null;
      const angehaltenDa = new Promise((fertig) => { angehalten = fertig; });
      const ausVorher = statusAusSpeicher;
      statusAusSpeicher = async (planung) => {
        if (planung && planung.titel === B_TITEL && !auf) {
          await new Promise((fertig) => { auf = fertig; angehalten(); });
        }
        return ausVorher(planung);
      };
      const offenB = ablegen(B_TEXT, "B.json");
      await Promise.race([angehaltenDa, offenB]);
      prot.angehalten = Boolean(auf) && Boolean(zustand.planung) && zustand.planung.titel === B_TITEL;
      // ⌘S und die Diskette rufen nach dem Abschluss offener Blätter (F-15) `statusMerken` (R-BF5-08, E1100) — das
      // Weitere (Zieldatei, Teilen-Blatt) braucht eine echte Geste und bleibt hier außen vor.
      statusMerken();
      schritt("Wiederaufnahme von B angehalten, gemerkt wie mit ⌘S");
      if (auf) auf();
      await offenB;
      schritt("B übernommen");
    } else if (FALL === "S11") {
      await oeffnenA(A_TEXT, "A.json", false);
      // Der Öffnen-Dialog als Schranke (R94-01, R95-01): Er steht offen, bis der Treiber ihn mit einer Datei schließt;
      // was die Web App an Schreibrecht erbittet und in diese Datei schreibt, zählt der Treiber.
      let waehlerZu = null;
      prot.waehlerGefragt = false;
      prot.sichernGefragt = false;
      prot.rechtGefragt = 0;
      prot.inDateiGeschrieben = 0;
      const handle = { name: "A-status.json", kind: "file",
        requestPermission: async () => { prot.rechtGefragt += 1; return "granted"; },
        getFile: async () => new File([""], "A-status.json", { type: "application/json" }),
        createWritable: async () => ({ write: async () => { prot.inDateiGeschrieben += 1; },
                                       close: async () => {}, abort: async () => {} }) };
      window.showOpenFilePicker = () => {
        prot.waehlerGefragt = true;
        return new Promise((fertig) => { waehlerZu = () => fertig([handle]); });
      };
      window.showSaveFilePicker = () => {
        prot.sichernGefragt = true;
        return new Promise(() => {});
      };
      document.getElementById("btn-status").click();
      // Erst das Blatt „Status sichern“ (E1163), dann der Knopf — der Öffnen-Dialog öffnet erst mit ihm.
      const auswahl = document.getElementById("blatt-statusdatei");
      prot.auswahlOffen = Boolean(auswahl && auswahl.open);
      prot.waehlerVorKnopf = prot.waehlerGefragt || prot.sichernGefragt;
      const knopf = [...document.querySelectorAll("#statusdatei-inhalt button")]
        .find((k) => k.textContent.startsWith("Vorhandene"));
      prot.knopfDa = Boolean(knopf);
      if (knopf) knopf.click();
      prot.auswahlZu = Boolean(auswahl) && !auswahl.open;
      schritt("Diskette in A, Blatt „Status sichern“, Öffnen-Dialog offen");
      await ablegen(B_TEXT, "B.json");
      schritt("B übernommen, Dateiwähler noch offen");
      if (waehlerZu) waehlerZu();
      await ruhe();
      await bilder(3);
      prot.zieldateiVerbunden = Boolean(zustand.zieldatei);
      schritt("Dateiwähler geschlossen");
    } else if (FALL === "S14") {
      await oeffnenA(A_TEXT, "A.json", false);
      // Ein Haken, damit die Diskette etwas zu sichern hat; das Blatt des Vorhabens geht wieder zu.
      const blattA = blattVon(KENNUNG);
      blattA.querySelector(".statusschalter").click();
      blattA.close();
      await ruhe();
      schritt("Haken gesetzt, Blatt des Vorhabens zu");
      // Der Sichern-Dialog als Schranke (R95-01): Er steht offen, bis der Treiber ihn mit einer leeren Datei schließt —
      // so legt Chrome sie an (E1146). Was die Web App hineinschreibt und abschließt, hält der Treiber fest.
      let waehlerZu = null;
      prot.waehlerGefragt = false;
      prot.oeffnenGefragt = false;
      prot.rechtGefragt = 0;
      prot.inDateiGeschrieben = 0;
      prot.dateiGeschlossen = 0;
      let geschrieben = "";
      const handle = { name: "A-status.json", kind: "file",
        requestPermission: async () => { prot.rechtGefragt += 1; return "granted"; },
        getFile: async () => new File([""], "A-status.json", { type: "application/json" }),
        createWritable: async () => ({ write: async (text) => { prot.inDateiGeschrieben += 1; geschrieben = String(text); },
                                       close: async () => { prot.dateiGeschlossen += 1; }, abort: async () => {} }) };
      window.showSaveFilePicker = () => {
        prot.waehlerGefragt = true;
        return new Promise((fertig) => { waehlerZu = () => fertig(handle); });
      };
      window.showOpenFilePicker = () => {
        prot.oeffnenGefragt = true;
        return new Promise(() => {});
      };
      document.getElementById("btn-status").click();
      // Erst das Blatt „Status sichern“ (E1163), dann der Knopf — der Sichern-Dialog öffnet erst mit ihm.
      const auswahl = document.getElementById("blatt-statusdatei");
      prot.auswahlOffen = Boolean(auswahl && auswahl.open);
      // Der zweite Klick eines Doppelklicks auf die Diskette träfe den Grund des Blattes: Es bleibt offen (R-BH8-W1-04).
      if (auswahl) auswahl.dispatchEvent(new MouseEvent("click", { bubbles: true, detail: 2 }));
      prot.doppelklickBleibt = Boolean(auswahl && auswahl.open);
      prot.waehlerVorKnopf = prot.waehlerGefragt || prot.oeffnenGefragt;
      const knopf = [...document.querySelectorAll("#statusdatei-inhalt button")]
        .find((k) => k.textContent.startsWith("Neue"));
      prot.knopfDa = Boolean(knopf);
      // Die Lage der zwei Knöpfe im offenen Blatt (R-BH2-06, E1185): nebeneinander und ganz im Blatt.
      const rechteck = (element) => {
        if (!element) return null;
        const r = element.getBoundingClientRect();
        return { top: r.top, left: r.left, right: r.right, bottom: r.bottom };
      };
      prot.lage = { neu: rechteck(knopf),
                    vorhanden: rechteck([...document.querySelectorAll("#statusdatei-inhalt button")]
                      .find((k) => k.textContent.startsWith("Vorhandene"))),
                    blatt: rechteck(auswahl), fenster: window.innerWidth };
      // Gegenrichtung (R-BH8N-03): Ein einfacher Klick auf den Grund schließt das Blatt weiter; danach steht es wieder.
      if (auswahl) {
        auswahl.dispatchEvent(new MouseEvent("click", { bubbles: true, detail: 1 }));
        prot.einfachSchliesst = !auswahl.open;
        if (!auswahl.open) auswahl.showModal();
      }
      if (knopf) knopf.click();
      prot.auswahlZu = Boolean(auswahl) && !auswahl.open;
      schritt("Diskette in A, Blatt „Status sichern“, Sichern-Dialog offen");
      prot.verbundenVorWahl = Boolean(zustand.zieldatei);
      if (waehlerZu) waehlerZu();
      await ruhe();
      await bilder(3);
      prot.zieldateiVerbunden = Boolean(zustand.zieldatei) && zustand.zieldatei === handle;
      try {
        const stand = JSON.parse(geschrieben);
        prot.dateiTraegtHaken = Boolean(stand.eintraege && stand.eintraege[KENNUNG] && stand.eintraege[KENNUNG].erledigt);
      } catch (fehler) {
        prot.dateiTraegtHaken = false;
      }
      schritt("Sichern-Dialog geschlossen");
    } else if (FALL === "S17") {
      await oeffnenA(A_TEXT, "A.json", false);
      const blattA = blattVon(KENNUNG);
      blattA.querySelector(".statusschalter").click();
      blattA.close();
      await ruhe();
      schritt("Haken gesetzt, Blatt des Vorhabens zu");
      // Zwei Dateien: „alt“ hält beim Lesen an (ein langsames Laufwerk), „neu“ ist leer. Was jede trägt, hält der Treiber fest.
      const dateien = { alt: { text: "", schreiben: 0 }, neu: { text: "", schreiben: 0 } };
      let rechtGeben = null, lesenFrei = null, waehlerZu = null;
      const handleFuer = (art, name, lesen) => ({ name, kind: "file",
        getFile: async () => { await lesen(); return new File([dateien[art].text], name, { type: "application/json" }); },
        createWritable: async () => { let puffer = "";
          return { write: async (text) => { puffer += String(text); },
                   close: async () => { dateien[art].text = puffer; dateien[art].schreiben += 1; }, abort: async () => {} }; } });
      const alt = handleFuer("alt", "alt.json", () => new Promise((fertig) => { lesenFrei = fertig; }));
      alt.requestPermission = () => new Promise((fertig) => { rechtGeben = () => fertig("granted"); });
      const neu = handleFuer("neu", "neu.json", async () => {});
      window.showOpenFilePicker = async () => [alt];
      window.showSaveFilePicker = () => new Promise((fertig) => { waehlerZu = () => fertig(neu); });
      const waehlen = (anfang) => {
        document.getElementById("btn-status").click();
        const knopf = [...document.querySelectorAll("#statusdatei-inhalt button")].find((k) => k.textContent.startsWith(anfang));
        if (knopf) knopf.click();
        return Boolean(knopf);
      };
      prot.vorhandeneDa = waehlen("Vorhandene");
      await ruhe();
      prot.rechtOffen = Boolean(rechtGeben);
      schritt("Vorhandene Statusdatei gewählt, der Browser fragt nach dem Schreibrecht");
      prot.neueDa = waehlen("Neue");
      await ruhe();
      prot.waehlerOffen = Boolean(waehlerZu);
      if (rechtGeben) rechtGeben();
      await ruhe();
      prot.altLiest = Boolean(lesenFrei) && zustand.schreibtGerade && zustand.zieldatei === alt;
      schritt("Schreibrecht erteilt, die Web App liest die vorhandene Datei");
      if (waehlerZu) waehlerZu();
      await ruhe();
      await bilder(3);
      prot.nachWahl = { verbunden: zustand.zieldatei === neu, schreiben: dateien.neu.schreiben, meldungen: prot.meldungen.slice() };
      schritt("Neue Statusdatei gewählt, die vorhandene hält noch beim Lesen");
      if (lesenFrei) lesenFrei();
      await ruhe();
      await bilder(3);
      prot.amEnde = { verbunden: zustand.zieldatei === neu, altSchreiben: dateien.alt.schreiben, altText: dateien.alt.text,
                      neuSchreiben: dateien.neu.schreiben, schreibt: zustand.schreibtGerade };
      try {
        prot.dateiTraegtHaken = Boolean(JSON.parse(dateien.neu.text).eintraege[KENNUNG].erledigt);
      } catch (fehler) {
        prot.dateiTraegtHaken = false;
      }
      schritt("die vorhandene Datei gab das Lesen frei");
    } else if (FALL === "S18") {
      await oeffnenA(A_TEXT, "A.json", false);
      const blattA = blattVon(KENNUNG);
      blattA.querySelector(".statusschalter").click();
      blattA.close();
      await ruhe();
      schritt("Haken gesetzt, Blatt des Vorhabens zu");
      // Zwei Dateien wie in S17: „erste“ hält beim Lesen an (ein langsames Laufwerk), „zweite“ ist leer. Was jede trägt
      // und wie oft sie abgeschlossen wurde, hält der Treiber fest.
      const dateien = { erste: { text: "", schreiben: 0 }, zweite: { text: "", schreiben: 0 } };
      let rechtGeben = null, lesenFrei = null, waehlerZu = null;
      const handleFuer = (art, name, lesen) => ({ name, kind: "file",
        getFile: async () => { await lesen(); return new File([dateien[art].text], name, { type: "application/json" }); },
        createWritable: async () => { let puffer = "";
          return { write: async (text) => { puffer += String(text); },
                   close: async () => { dateien[art].text = puffer; dateien[art].schreiben += 1; }, abort: async () => {} }; } });
      const erste = handleFuer("erste", "erste.json", () => new Promise((fertig) => { lesenFrei = fertig; }));
      erste.requestPermission = () => new Promise((fertig) => { rechtGeben = () => fertig("granted"); });
      const zweite = handleFuer("zweite", "zweite.json", async () => {});
      window.showOpenFilePicker = async () => [erste];
      window.showSaveFilePicker = () => new Promise((fertig) => { waehlerZu = () => fertig(zweite); });
      const auswahl = document.getElementById("blatt-statusdatei");
      const waehlen = (anfang) => {
        document.getElementById("btn-status").click();
        const knopf = [...document.querySelectorAll("#statusdatei-inhalt button")].find((k) => k.textContent.startsWith(anfang));
        if (knopf) knopf.click();
        return Boolean(knopf);
      };
      prot.vorhandeneDa = waehlen("Vorhandene");
      await ruhe();
      prot.rechtOffen = Boolean(rechtGeben);
      schritt("erste Statusdatei gewählt (vorhandene), der Browser fragt nach dem Schreibrecht");
      prot.neueDa = waehlen("Neue");
      await ruhe();
      prot.waehlerOffen = Boolean(waehlerZu);
      if (rechtGeben) rechtGeben();
      await ruhe();
      prot.ersteLiest = Boolean(lesenFrei) && zustand.schreibtGerade && zustand.zieldatei === erste;
      schritt("Schreibrecht erteilt, die Web App liest die erste Datei");
      if (waehlerZu) waehlerZu();
      await ruhe();
      await bilder(3);
      prot.nachWahl = { verbunden: zustand.zieldatei === zweite, schreiben: dateien.zweite.schreiben };
      schritt("zweite Statusdatei gewählt (neue), die erste hält noch beim Lesen");
      if (lesenFrei) lesenFrei();
      await ruhe();
      await bilder(3);
      prot.vorOeffnen = { verbunden: zustand.zieldatei === zweite, schreibt: zustand.schreibtGerade,
                          ersteSchreiben: dateien.erste.schreiben };
      schritt("die erste Datei gab das Lesen frei, das Verbinden der zweiten ist abgeschlossen");
      // Dieselbe Planung noch einmal, wie die Hand: abgelegt. Dieselben Kennungen, neue Objekte (wie S3). Was die Web App
      // von hier an meldet, zählt für „eine Meldung sagt es“.
      const planungVorher = zustand.planung;
      prot.meldungenVorOeffnen = prot.meldungen.length;
      await ablegen(A_TEXT, "A.json");
      await ruhe();
      await bilder(3);
      prot.nachOeffnen = { neuGeoeffnet: Boolean(zustand.planung) && zustand.planung !== planungVorher
                                         && zustand.planung.erstellt === prot.aErstellt,
                           verbunden: zustand.zieldatei === zweite,
                           verbundenMit: zustand.zieldatei ? String(zustand.zieldatei.name) : "keine" };
      schritt("dieselbe Planung noch einmal geöffnet");
      // Ein Haken an einem zweiten Vorhaben: Daran ist in der Datei zu sehen, ob der nächste Schreibvorgang sie traf.
      const weiteres = zustand.kacheln.find((k) => k.vorhaben.id !== KENNUNG);
      prot.zweitesVorhaben = weiteres ? String(weiteres.vorhaben.id) : "";
      prot.zweiterHaken = false;
      if (weiteres) {
        const ohneHaken = !weiteres.vorhaben.erledigt;
        const blattZwei = blattVon(weiteres.vorhaben.id);
        const schalter = blattZwei.querySelector(".statusschalter");
        if (schalter) schalter.click();
        const eintrag = zustand.status[weiteres.vorhaben.id];
        prot.zweiterHaken = ohneHaken && Boolean(eintrag && eintrag.erledigt);
        blattZwei.close();
        await ruhe();
      }
      schritt("Haken an einem zweiten Vorhaben gesetzt");
      // Der nächste Schreibvorgang: der Tipp auf die Diskette. Mit Verbindung schreibt er in die verbundene Datei; ohne
      // fragt das Blatt „Status sichern“ nach einer Datei — es geht dann zu wie von Hand, gewählt wird nichts.
      document.getElementById("btn-status").click();
      await ruhe();
      await bilder(3);
      prot.amEnde = { verbunden: zustand.zieldatei === zweite, auswahlOffen: Boolean(auswahl && auswahl.open),
                      ersteSchreiben: dateien.erste.schreiben, ersteText: dateien.erste.text,
                      zweiteSchreiben: dateien.zweite.schreiben, schreibt: zustand.schreibtGerade };
      if (auswahl && auswahl.open) auswahl.close();
      prot.dateiTraegt = { erster: false, zweiter: false };
      try {
        const stand = JSON.parse(dateien.zweite.text).eintraege;
        prot.dateiTraegt = { erster: Boolean(stand[KENNUNG] && stand[KENNUNG].erledigt),
                             zweiter: Boolean(stand[prot.zweitesVorhaben] && stand[prot.zweitesVorhaben].erledigt) };
      } catch (fehler) {
        prot.dateiTraegt = { erster: false, zweiter: false };
      }
      schritt("Diskette getippt");
    } else if (FALL === "S19" || FALL === "S21" || FALL === "S22") {
      await oeffnenA(A_TEXT, "A.json", false);
      const blattA = blattVon(KENNUNG);
      blattA.querySelector(".statusschalter").click();
      blattA.close();
      await ruhe();
      schritt("Haken gesetzt, Blatt des Vorhabens zu");
      // Zwei Dateien wie in S18: „erste“ hält beim Lesen an (ein langsames Laufwerk), „zweite“ ist leer.
      const dateien = { erste: { text: "", schreiben: 0 }, zweite: { text: "", schreiben: 0 } };
      let rechtGeben = null, lesenFrei = null, waehlerZu = null;
      const handleFuer = (art, name, lesen) => ({ name, kind: "file",
        getFile: async () => { await lesen(); return new File([dateien[art].text], name, { type: "application/json" }); },
        createWritable: async () => { let puffer = "";
          return { write: async (text) => { puffer += String(text); },
                   close: async () => { dateien[art].text = puffer; dateien[art].schreiben += 1; }, abort: async () => {} }; } });
      const erste = handleFuer("erste", "erste.json", () => new Promise((fertig) => { lesenFrei = fertig; }));
      let rechtScheitern = null;
      erste.requestPermission = () => new Promise((fertig, gescheitert) => {
        rechtGeben = () => fertig("granted");
        rechtScheitern = () => gescheitert(new DOMException("Keine Nutzergeste.", "SecurityError"));
      });
      const zweite = handleFuer("zweite", "zweite.json", async () => {});
      window.showOpenFilePicker = async () => [erste];
      window.showSaveFilePicker = () => new Promise((fertig) => { waehlerZu = () => fertig(zweite); });
      const auswahl = document.getElementById("blatt-statusdatei");
      const waehlen = (anfang) => {
        document.getElementById("btn-status").click();
        const knopf = [...document.querySelectorAll("#statusdatei-inhalt button")].find((k) => k.textContent.startsWith(anfang));
        if (knopf) knopf.click();
        return Boolean(knopf);
      };
      prot.vorhandeneDa = waehlen("Vorhandene");
      await ruhe();
      prot.rechtOffen = Boolean(rechtGeben);
      schritt("erste Statusdatei gewählt (vorhandene), der Browser fragt nach dem Schreibrecht");
      prot.neueDa = waehlen("Neue");
      await ruhe();
      prot.waehlerOffen = Boolean(waehlerZu);
      if (FALL === "S19") {
        if (rechtGeben) rechtGeben();
        await ruhe();
        prot.ersteLiest = Boolean(lesenFrei) && zustand.schreibtGerade && zustand.zieldatei === erste;
        schritt("Schreibrecht erteilt, die Web App liest die erste Datei");
      }
      if (waehlerZu) waehlerZu();
      await ruhe();
      await bilder(3);
      prot.nachWahl = { verbunden: zustand.zieldatei === zweite, schreiben: dateien.zweite.schreiben };
      schritt(FALL === "S19" ? "zweite Statusdatei gewählt (neue), die erste hält noch beim Lesen"
                             : "zweite Statusdatei gewählt (neue), die Frage nach dem Schreibrecht der ersten steht noch");
      // Dieselbe Planung noch einmal, wie die Hand: abgelegt, während die erste Datei noch beim Lesen hält (S19) oder der
      // Browser noch nach ihrem Schreibrecht fragt (S21, S22).
      const planungVorher = zustand.planung;
      await ablegen(A_TEXT, "A.json");
      await ruhe();
      await bilder(3);
      prot.nachOeffnen = { neuGeoeffnet: Boolean(zustand.planung) && zustand.planung !== planungVorher
                                         && zustand.planung.erstellt === prot.aErstellt,
                           verbunden: zustand.zieldatei === zweite,
                           verbundenMit: zustand.zieldatei ? String(zustand.zieldatei.name) : "keine",
                           ersteSchreiben: dateien.erste.schreiben };
      schritt("dieselbe Planung noch einmal geöffnet, das Verbinden der ersten Datei steht noch aus");
      // Jetzt endet das überholte Verbinden der ersten Datei. Was die Web App von hier an meldet, zählt.
      prot.meldungenVorFreigabe = prot.meldungen.length;
      prot.ersteGelesenVorher = Boolean(lesenFrei);
      if (FALL === "S19") { if (lesenFrei) lesenFrei(); }
      else if (FALL === "S21") { if (rechtGeben) rechtGeben(); }
      else if (rechtScheitern) rechtScheitern();
      await ruhe();
      await bilder(3);
      prot.amEnde = { verbunden: zustand.zieldatei === zweite, ersteSchreiben: dateien.erste.schreiben,
                      ersteText: dateien.erste.text, zweiteSchreiben: dateien.zweite.schreiben,
                      ersteGelesen: Boolean(lesenFrei), auswahlOffen: Boolean(auswahl && auswahl.open) };
      if (auswahl && auswahl.open) auswahl.close();
      schritt(FALL === "S19" ? "die erste Datei gab das Lesen frei"
              : FALL === "S21" ? "das Schreibrecht der ersten Datei ist erteilt" : "die Frage nach dem Schreibrecht ist gescheitert");
    } else if (FALL === "S20" || FALL === "S23") {
      await oeffnenA(A_TEXT, "A.json", false);
      // Zwei Dateien, nacheinander über „Neue Statusdatei anlegen …“ verbunden. Der Treiber hält fest, was jede trägt, ersetzt
      // ihren Inhalt von außen und lässt das Schreiben scheitern (verschoben, Erlaubnis entzogen).
      const dateien = { a: { text: "", schreiben: 0, fort: false }, b: { text: "", schreiben: 0, fort: false } };
      const handleFuer = (art, name) => ({ name, kind: "file",
        getFile: async () => new File([dateien[art].text], name, { type: "application/json" }),
        createWritable: async () => {
          if (dateien[art].fort) throw new DOMException("Die Datei ist fort.", "NotFoundError");
          let puffer = "";
          return { write: async (text) => { puffer += String(text); },
                   close: async () => { dateien[art].text = puffer; dateien[art].schreiben += 1; }, abort: async () => {} }; } });
      const a = handleFuer("a", "a.json");
      const b = handleFuer("b", "b.json");
      let naechste = a;
      window.showOpenFilePicker = async () => [naechste];
      window.showSaveFilePicker = async () => naechste;
      const auswahl = document.getElementById("blatt-statusdatei");
      const neuAnlegen = (anfang = "Neue") => {
        document.getElementById("btn-status").click();
        const knopf = [...document.querySelectorAll("#statusdatei-inhalt button")].find((k) => k.textContent.startsWith(anfang));
        if (knopf) knopf.click();
        return Boolean(knopf);
      };
      // Der Haken an e-1, umgelegt: Danach ist der Stand offen, und die Uhr hat etwas zu schreiben.
      const umlegen = async () => {
        const blatt = blattVon(KENNUNG);
        blatt.querySelector(".statusschalter").click();
        blatt.close();
        await ruhe();
      };
      const uhr = async () => {
        window.__takt.vor(5000);
        await ruhe();
        await bilder(3);
      };
      const fremd = "von außen ersetzt, kein JSON";
      const seit = (ab) => prot.meldungen.slice(ab);
      await umlegen();
      prot.aGewaehlt = neuAnlegen();
      await ruhe();
      await bilder(3);
      prot.aVerbunden = { verbunden: zustand.zieldatei === a, schreiben: dateien.a.schreiben };
      schritt("Datei a angelegt und verbunden");
      // a von außen ersetzt: Die Uhr meldet es einmal und merkt es sich.
      dateien.a.text = fremd;
      let ab = prot.meldungen.length;
      await umlegen();
      await uhr();
      prot.aFremd = { meldungen: seit(ab), gemerkt: zustand.zieldateiFremdGemeldet === true, verbunden: zustand.zieldatei === a,
                      text: dateien.a.text };
      schritt("a von außen ersetzt, die Uhr lief");
      // a ist wieder leer, lässt sich aber nicht mehr schreiben: Der Tipp auf die Diskette löst die Verbindung.
      dateien.a.text = "";
      dateien.a.fort = true;
      ab = prot.meldungen.length;
      document.getElementById("btn-status").click();
      await ruhe();
      await bilder(3);
      prot.aGeloest = { meldungen: seit(ab), verbunden: zustand.zieldatei !== null, gemerkt: zustand.zieldateiFremdGemeldet === true };
      if (auswahl && auswahl.open) auswahl.close();
      schritt("in a ließ sich nicht schreiben");
      // b anlegen und verbinden — in S23 als vorhandene, leere Datei über den Öffnen-Dialog.
      naechste = b;
      ab = prot.meldungen.length;
      prot.bGewaehlt = neuAnlegen(FALL === "S23" ? "Vorhandene" : "Neue");
      await ruhe();
      await bilder(3);
      prot.bVerbunden = { verbunden: zustand.zieldatei === b, schreiben: dateien.b.schreiben, meldungen: seit(ab) };
      schritt("Datei b angelegt und verbunden");
      // b von außen ersetzt: Die Uhr muss auch das einmal melden.
      dateien.b.text = fremd;
      ab = prot.meldungen.length;
      await umlegen();
      await uhr();
      prot.bFremd = { meldungen: seit(ab), verbunden: zustand.zieldatei === b, schreiben: dateien.b.schreiben, text: dateien.b.text };
      schritt("b von außen ersetzt, die Uhr lief");
      // Ein zweiter Lauf der Uhr schweigt: einmal je verbundener Datei.
      ab = prot.meldungen.length;
      await umlegen();
      await uhr();
      prot.bFremdNochmal = { meldungen: seit(ab), verbunden: zustand.zieldatei === b, schreiben: dateien.b.schreiben };
      if (auswahl && auswahl.open) auswahl.close();
      schritt("die Uhr lief noch einmal");
    } else if (FALL === "S24") {
      await oeffnenA(A_TEXT, "A.json", false);
      const blatt = blattVon(KENNUNG);
      const feld = blatt.querySelector(".kommentarfeld");
      feld.focus();
      feld.value = KOMMENTAR;
      feld.dispatchEvent(new Event("input"));
      const e = zustand.planung.eintraege.find((x) => x.id === KENNUNG);
      prot.vorDemDruck = e.kommentar || "";
      window.dispatchEvent(new Event("beforeprint"));
      const druck = document.getElementById("druckfassung").textContent;
      prot.druck = { zeichen: druck.length, traegtKommentar: druck.includes(KOMMENTAR), kommentar: e.kommentar || "", offen: blatt.open };
      window.dispatchEvent(new Event("afterprint"));
      schritt("Kommentar getippt, gedruckt");
      blatt.close();
      await bilder(1);
    } else if (FALL === "S25") {
      await oeffnenA(A_TEXT, "A.json", false);
      const melder = document.getElementById("melder");
      const wo = () => {
        if (document.activeElement) document.activeElement.blur();
        melden("Probe");
        return { in: melder.parentNode.id || "body", ohneFeld: document.activeElement === document.body };
      };
      const heute = () => document.getElementById("btn-tagesliste").click();
      const vorhaben = () => postenVon(KENNUNG).element.click();
      prot.melder = [];
      for (const [unten, oben] of [[heute, vorhaben], [vorhaben, heute]]) {
        unten();
        const erstes = document.querySelector("dialog[open]");
        oben();
        const zweites = [...document.querySelectorAll("dialog[open]")].find((d) => d !== erstes);
        const stand = { unten: erstes ? erstes.id : null, oben: zweites ? zweites.id : null, beide: wo() };
        if (zweites) zweites.close();
        await bilder(1);
        stand.danach = wo();
        if (erstes) erstes.close();
        await bilder(1);
        stand.ohne = wo();
        prot.melder.push(stand);
      }
      schritt("Meldungen über zwei Blättern");
    } else if (FALL === "S12") {
      await oeffnenA(A_TEXT, "A.json", false);
      // Ohne Dateiwähler der Weg über das Teilen-Blatt (iPad), als Schranke: Es steht offen, bis der Treiber es
      // schließt. Wer danach als gesichert gilt, hält der Treiber fest (R94-01).
      let teilenZu = null;
      prot.teilenGefragt = false;
      prot.gesichertUnter = [];
      window.showSaveFilePicker = undefined;
      Object.defineProperty(navigator, "canShare", { configurable: true, value: () => true });
      Object.defineProperty(navigator, "share", { configurable: true, value: () => {
        prot.teilenGefragt = true;
        return new Promise((fertig) => { teilenZu = fertig; });
      } });
      const gesichertVorher = statusGesichert;
      statusGesichert = (nachricht, marke) => { prot.gesichertUnter.push(titel()); return gesichertVorher(nachricht, marke); };
      document.getElementById("btn-status").click();
      schritt("Diskette in A, Teilen-Blatt offen");
      await ablegen(B_TEXT, "B.json");
      schritt("B übernommen, Teilen-Blatt noch offen");
      if (teilenZu) teilenZu();
      await ruhe();
      await bilder(3);
      schritt("Teilen-Blatt geschlossen");
    } else if (FALL === "S13") {
      await oeffnenA(A_GEHEIM, "A-verschluesselt.json", true);
      tresorA = zustand.tresor;
      prot.aVerschluesselt = Boolean(tresorA);
      const blatt = blattVon(KENNUNG);
      const feld = blatt.querySelector(".kommentarfeld");
      const planungBeimTippen = zustand.planung;
      feld.focus();
      prot.fokusImFeld = document.activeElement === feld;
      feld.value = KOMMENTAR;
      feld.dispatchEvent(new Event("input"));
      schritt("getippt");
      // Jedes Versiegeln, das an der Schranke ankommt, bringt ein Zeichen ins noch offene Blatt (R94-02): Das
      // Abschließen findet in keiner Runde Ruhe. Die Schranke selbst hält nicht an.
      prot.runden = 0;
      prot.wartezeiten = 0;
      let text = KOMMENTAR;
      const abwartenVorher = merkenAbwarten;
      merkenAbwarten = (...args) => { prot.wartezeiten += 1; return abwartenVorher(...args); };
      // Getippt wird in den Wartezeiten der zehn Runden, danach nicht mehr: Was die zehnte bringt, nimmt allein der
      // letzte Abschluss ohne Warten in die Sitzung (R-BG3-03).
      const weitertippen = () => {
        if (zustand.planung !== planungBeimTippen || !blatt.open || !feld.isConnected || prot.runden >= 10) return;
        prot.runden += 1;
        text = KOMMENTAR + " " + prot.runden;
        feld.value = text;
        feld.dispatchEvent(new Event("input"));
        beimAnhalten = weitertippen;
      };
      versiegelnSchranke = Promise.resolve();
      beimAnhalten = weitertippen;
      await ablegen(B_TEXT, "B.json");
      versiegelnSchranke = null;
      beimAnhalten = null;
      merkenAbwarten = abwartenVorher;
      await ruhe();
      prot.zuletztGetippt = text;
      prot.blattNochOffen = blatt.open;
      prot.fokusNachher = document.activeElement === feld;
      prot.inSitzung = ((zustand.status || {})[KENNUNG] || {}).kommentar || "";
      schritt("Ablegen von B beendet, " + prot.runden + " Zeichen dazugetippt");
      // Wie die Hand: das Blatt schließen — dann merkt die Sitzung, was zuletzt im Feld stand.
      blatt.close();
      await ruhe();
      window.__takt.vor(600);
      schritt("Blatt geschlossen, Takt +600 ms (Entpreller)");
    }

    await ruhe();
    window.__takt.vor(5000);
    schritt("Takt +5 s (Statusuhr)");
    await ruhe();

    const aktuelle = new Set(zustand.planung ? zustand.planung.eintraege : []);
    const kennungen = new Set([...aktuelle].map((e) => e.id));
    prot.planungJetzt = titel();
    prot.statusJetzt = Object.fromEntries(Object.entries(zustand.status)
      .map(([k, v]) => [k, { erledigt: Boolean(v.erledigt), kommentar: v.kommentar || "" }]));
    prot.fremdImStatus = Object.keys(zustand.status).filter((k) => !kennungen.has(k));
    prot.kachelnFremd = zustand.kacheln.filter((k) => !aktuelle.has(k.vorhaben)).map((k) => k.vorhaben.id);
    prot.blaetterOffen = [...document.querySelectorAll("dialog.blatt[open]")].map((b) => b.id);
    prot.vorhabenJetzt = {};
    for (const e of aktuelle) prot.vorhabenJetzt[e.id] = { erledigt: Boolean(e.erledigt), kommentar: e.kommentar || "" };
    prot.speicher = {};
    for (let i = 0; i < window.localStorage.length; i += 1) {
      const schluessel = window.localStorage.key(i);
      const text = window.localStorage.getItem(schluessel) || "";
      const eintrag = { klartextTraegtKommentar: text.includes(KOMMENTAR), art: "klartext", eintraege: null };
      try {
        let stand = JSON.parse(text);
        if (istBehaelter(stand)) {
          const kopf = kopfLesen(stand);
          eintrag.art = tresorA && tresorA.kennung === kopf.kennung ? "behälter" : "behälter ohne Schlüssel";
          stand = eintrag.art === "behälter" ? JSON.parse(await behaelterOeffnen(kopf, tresorA)) : null;
        }
        if (stand && stand.eintraege) {
          eintrag.eintraege = Object.fromEntries(Object.entries(stand.eintraege)
            .map(([k, v]) => [k, { erledigt: Boolean(v.erledigt), kommentar: v.kommentar || "" }]));
        }
      } catch (fehler) {
        eintrag.art = "unlesbar: " + fehler;
      }
      prot.speicher[schluessel] = eintrag;
    }
    if (window.__taktFehler) prot.fehler = "Zeitgeber der Seite warf: " + window.__taktFehler;
  } catch (fehler) {
    prot.fehler = String(fehler && fehler.stack || fehler);
  }
  prot.fertig = true;
  document.title = "fertig " + FALL;
  try {
    await Promise.allSettled(unterwegs);
    await fetch("/ergebnis/" + FALL + "/" + LAUF, { method: "POST", body: JSON.stringify(prot) });
  } catch (fehler) {
    document.title = "Protokoll nicht gesendet: " + fehler;
  }
})();
"""


def js(wert) -> str:
    """Ein Wert als JavaScript-Literal, sicher innerhalb von <script>: jedes `<` als Escape."""
    return json.dumps(wert, ensure_ascii=False).replace("<", "\\u003c")


def hashwert(inhalt: str) -> str:
    return "'sha256-" + base64.b64encode(hashlib.sha256(inhalt.encode("utf-8")).digest()).decode("ascii") + "'"


def abbrechen(grund: str):
    """Rot vor dem ersten Fall — mit dem Präfix, an dem `pruefen.sh` die Befundzeile erkennt (W2-05)."""
    raise SystemExit("sitzung_pruefen.py: " + grund)


def planungen(tresor: Path) -> tuple[str, str, str, str, str]:
    """A im Klartext, A als Behälter (dieselbe Planung), B, C — und das `erstellt` von A."""
    try:
        a_text = (tresor / "klartext.json").read_text(encoding="utf-8")
        a_geheim = (tresor / "export.json").read_text(encoding="utf-8")
        a = json.loads(a_text)
        geheim = json.loads(a_geheim)
    except (OSError, ValueError) as fehler:
        abbrechen(f"Saat in {tresor} nicht lesbar: {fehler}")
    if not isinstance(a, dict) or not any(isinstance(e, dict) and e.get("id") == KENNUNG
                                          for e in a.get("eintraege", [])):
        abbrechen(f"klartext.json trägt kein Vorhaben „{KENNUNG}“ — die Saat passt nicht zu dieser Prüfung")
    if not isinstance(geheim, dict) or geheim.get("inhalt") != "planung":
        abbrechen("export.json ist kein Behälter mit Inhalt „planung“")
    b = json.loads(a_text)
    b["titel"] = B_TITEL
    b["erstellt"] = B_ERSTELLT
    for e in b["eintraege"]:
        e["id"] = "B-" + e["id"]
    c = json.loads(a_text)
    c["titel"] = C_TITEL
    c["erstellt"] = C_ERSTELLT
    for e in c["eintraege"]:
        e["id"] = "C-" + e["id"]
    return a_text, a_geheim, json.dumps(b, ensure_ascii=False), json.dumps(c, ensure_ascii=False), a["erstellt"]


def testkopie(fall: str, a_text: str, a_geheim: str, b_text: str, c_text: str, lauf: str) -> str:
    zeilen = HTML.read_text(encoding="utf-8").split("\n")
    csp = [i for i, z in enumerate(zeilen) if 'http-equiv="Content-Security-Policy"' in z]
    skript = [i for i, z in enumerate(zeilen) if z.strip() == "<script>"]
    if len(csp) != 1 or len(skript) != 1:
        abbrechen(f"Aufbau der Web App unerwartet: {len(csp)} CSP-Zeilen, {len(skript)} Skriptanfänge")
    treiber = TREIBER
    for marke, wert in (("__FALL__", fall), ("__LAUF__", lauf), ("__A_TEXT__", a_text), ("__A_GEHEIM__", a_geheim),
                        ("__B_TEXT__", b_text), ("__B_TITEL__", B_TITEL), ("__B_ERSTELLT__", B_ERSTELLT),
                        ("__C_TEXT__", c_text), ("__KOMMENTAR_WEITER__", KOMMENTAR_WEITER),
                        ("__KOMMENTAR__", KOMMENTAR),
                        ("__KENNUNG__", KENNUNG), ("__PASSPHRASE__", PASSPHRASE),
                        ("__Z_ERSTELLT__", Z_ERSTELLT), ("__Z_DATEI__", Z_DATEI), ("__Z_GERAET__", Z_GERAET)):
        treiber = treiber.replace(marke, js(wert))
    # Die CSP der ausgelieferten Seite bleibt: `script-src` lässt genau die drei Skripte der Testkopie zu — Taktgeber,
    # Web App und Treiber, je mit dem Hash ihres Inhalts —, `connect-src` nur das Protokoll an den eigenen Server; sonst
    # gilt jede Regel wie ausgeliefert (R-BF1-08). Der Hash der Web App wird hier berechnet, nicht aus der Datei
    # übernommen: Eine Gegenprobe ändert das Skript, und die Seite liefe sonst gar nicht. Ob der Hash in der Datei
    # stimmt, prüft `csp_hashes.py`.
    anfang = skript[0] + 1
    ende_app = next((i for i in range(anfang, len(zeilen)) if zeilen[i].strip() == "</script>"), None)
    if ende_app is None:
        abbrechen("Aufbau der Web App unerwartet: kein </script> nach dem Skriptanfang")
    app = "\n" + "\n".join(zeilen[anfang:ende_app]) + "\n"
    policy = zeilen[csp[0]]
    alt_script = re.findall(r"script-src 'sha256-[^']+'", policy)
    if len(alt_script) != 1 or policy.count("connect-src 'none'") != 1:
        abbrechen("Aufbau der CSP unerwartet: script-src mit einem Hash und connect-src 'none' erwartet")
    policy = policy.replace(alt_script[0], f"script-src {hashwert(TAKTGEBER)} {hashwert(app)} {hashwert(treiber)}")
    policy = policy.replace("connect-src 'none'", "connect-src 'self'")
    zeilen[csp[0]] = policy
    zeilen[skript[0]] = "<script>" + TAKTGEBER + "</script>\n" + zeilen[skript[0]]
    seite = "\n".join(zeilen)
    ende = seite.rfind("</body>")
    if ende < 0:
        abbrechen("Aufbau der Web App unerwartet: kein </body>")
    return seite[:ende] + "<script>" + treiber + "</script>\n" + seite[ende:]


# Was ein zweiter Abruf derselben Testkopie bekommt: eine Seite ohne Skript. Safari im iOS-Simulator lud eine schon
# gemessene Seite neu, während der nächste Fall lief — die Wiederholung leerte den gemeinsamen Gerätespeicher und
# schrieb hinein (v94 BF5, gemessen: S2 und S3 je zweimal). Je Fall läuft deshalb genau ein Treiber.
SCHON_GELIEFERT = ("<!doctype html><meta charset=\"utf-8\"><title>schon geliefert</title>"
                   "<p>Diese Testkopie wurde schon einmal ausgeliefert und läuft nicht noch einmal.</p>")


def formfehler(art: str, fall: str, p) -> str:
    """Leer, wenn `p` ein Protokoll (oder Zwischenstand) des Treibers für `fall` sein kann; sonst der Grund (R94-03).
    Geprüft werden die Felder, die der Treiber immer setzt, die Texte, die `bewerten` und `ausgeben` als Text lesen,
    und die Zuordnungen, über die `bewerten` geht (`speicher`, `vorhabenJetzt`, `statusJetzt`); die übrigen Felder
    prüft `bewerten` am Inhalt — was dort dennoch nicht zur Form passt, ist „Protokoll unlesbar“, nie ein Absturz."""
    if not isinstance(p, dict):
        return f"kein JSON-Objekt, sondern {type(p).__name__}"
    if p.get("fall") != fall:
        return f"Fall im Protokoll {str(p.get('fall'))[:20]!r} statt {fall!r}"
    if not isinstance(p.get("schritte"), list) or not all(isinstance(s, str) for s in p["schritte"]):
        return "„schritte“ ist keine Liste von Texten"
    if not isinstance(p.get("meldungen"), list) or not all(isinstance(m, str) for m in p["meldungen"]):
        return "„meldungen“ ist keine Liste von Texten"
    for feld in ("speicher", "vorhabenJetzt", "statusJetzt"):
        if feld in p and not (isinstance(p[feld], dict) and all(isinstance(w, dict) for w in p[feld].values())):
            return f"„{feld}“ ist keine Zuordnung von Objekten"
    if not isinstance(p.get("weg"), str):
        return "„weg“ ist kein Text"
    for feld in ("fehler", "blur", "blurBrowser"):
        if feld in p and not isinstance(p[feld], str):
            return f"„{feld}“ ist kein Text"
    if art == "ergebnis" and p.get("fertig") is not True:
        return "„fertig“ ist nicht wahr"
    return ""


class Dienst:
    """Liefert die Testkopien aus — jede genau einmal — und nimmt Zwischenstände und Protokolle an, nur auf
    127.0.0.1; Zwischenstände und Protokolle nur mit der Lauf-Kennung `kennung` im Pfad (R94-03). `abrufe` zählt je
    Seite, wie oft sie verlangt wurde."""

    def __init__(self, seiten: dict, port: int = 0, ziel: Path | None = None, stand: str | None = None,
                 kennung: str = "", lesefrist: float = LESEFRIST):
        self.seiten = seiten
        self.kennung = kennung
        self.lesefrist = lesefrist
        self.abweisungen = []  # (Code, Grund, Pfad) jeder abgewiesenen Anfrage
        self.abgewiesen = {}  # Fall → erster Grund, wenn eine Anfrage mit Pfad und Kennung dieses Laufs abgewiesen wurde
        self.abrufe = {}
        self.protokolle = {}
        self.zwischen = {}
        self.eingang = threading.Condition()
        self.ziel = ziel
        self.stand = stand
        dienst = self

        class Bearbeiter(http.server.BaseHTTPRequestHandler):
            # Die Lesefrist gilt für Kopf und Rumpf jeder Anfrage (Socket-Frist von `StreamRequestHandler`); `do_GET`
            # hebt sie vor dem Ausliefern einer Testkopie auf.
            timeout = dienst.lesefrist

            def log_message(self, *args):
                pass

            def do_GET(self):
                name, _, anfrage = self.path.partition("?")
                name = name.lstrip("/")
                seite = dienst.seiten.get(name)
                if seite is None:
                    self.send_error(404)
                    return
                # Mit `--stand` nur Abrufe dieses Messlaufs: Safari stellt beim Start den zuletzt offenen Tab eines
                # früheren Laufs wieder her und lädt ihn neu — der bekommt die Seite ohne Skript.
                fremd = dienst.stand is not None and f"stand={dienst.stand}" not in anfrage.split("&")
                with dienst.eingang:
                    if not fremd:
                        dienst.abrufe[name] = dienst.abrufe.get(name, 0) + 1
                    if fremd or dienst.abrufe[name] > 1:
                        seite = SCHON_GELIEFERT
                daten = seite.encode("utf-8")
                # Die Lesefrist gilt dem Lesen der Anfrage, nicht dem Ausliefern: Ein langsamer Leser (Safari im
                # Simulator) bekäme sonst eine abgebrochene Seite, und jeder weitere Abruf nur noch die ohne Skript.
                self.connection.settimeout(None)
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Cache-Control", "no-store")
                self.send_header("Content-Length", str(len(daten)))
                self.end_headers()
                self.wfile.write(daten)

            def antworten(self, code: int, grund: str = ""):
                self.send_response(code)
                if code != 204:
                    daten = grund.encode("utf-8")
                    self.send_header("Content-Type", "text/plain; charset=utf-8")
                    self.send_header("Content-Length", str(len(daten)))
                self.send_header("Connection", "close")
                self.end_headers()
                if code != 204:
                    self.wfile.write(daten)
                self.close_connection = True

            def abweisen(self, code: int, grund: str, fall: str | None = None):
                # Mit `fall` nur, wenn Pfad und Kennung zu diesem Lauf gehören: Dann kam die Anfrage vom eigenen
                # Treiber, und der Fall ist rot, sobald der Wächter nachsieht — nicht erst nach der Frist.
                with dienst.eingang:
                    dienst.abweisungen.append((code, grund, self.path[:120]))
                    if fall is not None and fall not in dienst.abgewiesen:
                        dienst.abgewiesen[fall] = f"{code} {grund}"
                    dienst.eingang.notify_all()
                self.antworten(code, grund)

            def do_POST(self):
                # Zuerst der Pfad, ohne den Rumpf zu lesen: /ergebnis/<Fall>/<Lauf> oder /zwischen/<Fall>/<Lauf>.
                teile = self.path.split("?", 1)[0].strip("/").split("/")
                if len(teile) != 3 or teile[0] not in ("ergebnis", "zwischen") or teile[1] not in FAELLE:
                    self.abweisen(404, "unbekannter Pfad")
                    return
                art, fall, lauf = teile
                if lauf != dienst.kennung:
                    self.abweisen(403, "fremde Lauf-Kennung")
                    return
                angabe = self.headers.get("Content-Length")
                if angabe is None:
                    self.abweisen(411, "Content-Length fehlt", fall)
                    return
                if not re.fullmatch(r"[0-9]{1,9}", angabe.strip()):
                    self.abweisen(400, f"Content-Length ungültig: {angabe[:20]!r}", fall)
                    return
                laenge = int(angabe)
                if laenge <= 0 or laenge > GROESSTE_LAENGE:
                    self.abweisen(413 if laenge > 0 else 400, f"Länge {laenge} außerhalb 1 … {GROESSTE_LAENGE}", fall)
                    return
                try:
                    roh = self.rfile.read(laenge)
                except TimeoutError:
                    self.abweisen(408, "Rumpf nicht binnen der Lesefrist gelesen", fall)
                    return
                except OSError as fehler:
                    self.abweisen(400, f"Verbindung beim Lesen abgebrochen: {type(fehler).__name__}", fall)
                    return
                if len(roh) != laenge:
                    self.abweisen(400, f"Rumpf abgeschnitten: {len(roh)} von {laenge} Bytes", fall)
                    return
                try:
                    protokoll = json.loads(roh.decode("utf-8"))
                except (ValueError, RecursionError):  # auch UnicodeDecodeError; tief verschachteltes JSON
                    self.abweisen(400, "Rumpf ist kein JSON in UTF-8", fall)
                    return
                grund = formfehler(art, fall, protokoll)
                if grund:
                    self.abweisen(400, grund, fall)
                    return
                with dienst.eingang:
                    doppelt = art == "ergebnis" and fall in dienst.protokolle
                    if art == "zwischen":
                        dienst.zwischen[fall] = protokoll
                    elif not doppelt:
                        dienst.protokolle[fall] = protokoll
                        dienst.eingang.notify_all()
                if doppelt:
                    # Das erste Ergebnis gilt; ein zweites (etwa eine wiederhergestellte Seite) ändert nichts.
                    self.abweisen(409, "Ergebnis schon angenommen — das erste gilt")
                    return
                self.antworten(204)
                if art == "ergebnis" and dienst.ziel:
                    (dienst.ziel / f"{fall}.json").write_text(json.dumps(protokoll, ensure_ascii=False, indent=1),
                                                             encoding="utf-8")

        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", port), Bearbeiter)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def warten(self, faelle, frist: float, auch_abgewiesen: bool = False) -> bool:
        """Bis für jeden Fall ein Protokoll angenommen ist — mit `auch_abgewiesen` auch, bis eine Anfrage seines
        Treibers abgewiesen ist: Dann kommt keines mehr (jede Testkopie läuft nur einmal, R-BG1-05)."""
        with self.eingang:
            return self.eingang.wait_for(
                lambda: all(f in self.protokolle or (auch_abgewiesen and f in self.abgewiesen) for f in faelle),
                timeout=frist)

    def abweisungen_fuer(self, fall: str) -> str:
        """Was zum Pfad dieses Falls abgewiesen wurde — auch mit fremder Kennung (ein Treiber, dessen Kennung nicht
        ersetzt ist, sähe sonst nur die Frist; R-BG1-04). Genannt werden Code und Grund."""
        with self.eingang:
            treffer = [(code, grund) for code, grund, pfad in self.abweisungen if f"/{fall}/" in pfad + "/"]
        return "; ".join(f"{code} {grund}" for code, grund in treffer[:3]) + (" …" if len(treffer) > 3 else "")

    def abweisung(self, fall: str) -> str:
        with self.eingang:
            return self.abgewiesen.get(fall, "")

    def letzter_schritt(self, fall: str) -> str:
        with self.eingang:
            schritte = (self.zwischen.get(fall) or {}).get("schritte") or []
        return schritte[-1] if schritte else "keiner"

    def schliessen(self):
        self.server.shutdown()
        self.server.server_close()


def chrome_lauf(dienst: Dienst, fall: str, profile: Path) -> dict:
    # Ohne Schlüsselbund, ohne Media Router (mDNS im lokalen Netz), ohne Namensauflösung außer 127.0.0.1 (R-BF1-07).
    befehl = [CHROME, "--headless=new", f"--user-data-dir={profile / fall}", "--no-first-run",
              "--no-default-browser-check", "--disable-gpu", "--disable-extensions", "--disable-sync",
              "--disable-background-networking", "--disable-component-update", "--disable-default-apps",
              "--no-pings", "--use-mock-keychain", "--disable-features=MediaRouter,OptimizationHints,Translate",
              "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1",
              f"http://127.0.0.1:{dienst.port}/{fall}.html"]
    fehlerausgabe = profile / f"{fall}-stderr.txt"
    with open(fehlerausgabe, "w", encoding="utf-8") as stderr:
        prozess = subprocess.Popen(befehl, stdout=subprocess.DEVNULL, stderr=stderr)
    beginn = time.monotonic()
    try:
        # In Scheiben: Endet Chrome vorzeitig, ist das sofort rot, nicht erst am Wächter.
        while not dienst.warten([fall], 1):
            if dienst.abweisung(fall):
                return {"fehler": f"Protokoll vom Server abgewiesen ({dienst.abweisung(fall)}), letzter Schritt "
                                  f"„{dienst.letzter_schritt(fall)}“"}
            if prozess.poll() is not None:
                rest = fehlerausgabe.read_text(encoding="utf-8", errors="replace")[-400:]
                return {"fehler": f"Chrome endete vorzeitig (Rückgabe {prozess.returncode}), letzter Schritt "
                                  f"„{dienst.letzter_schritt(fall)}“: {rest}"}
            if time.monotonic() - beginn > FRIST:
                abgewiesen = dienst.abweisungen_fuer(fall)
                return {"fehler": f"Chrome lieferte binnen {FRIST} s kein Protokoll — Prüfung abgebrochen; letzter "
                                  f"Schritt „{dienst.letzter_schritt(fall)}“"
                                  + (f"; abgewiesen: {abgewiesen}" if abgewiesen else "")}
        return dienst.protokolle[fall]
    finally:
        prozess.terminate()
        try:
            prozess.wait(timeout=20)
        except subprocess.TimeoutExpired:
            prozess.kill()
            prozess.wait()


def chrome_fassung() -> str:
    """Die Fassung des Browsers für die Schlusszeile: Chrome aktualisiert sich selbst, und das Ergebnis hängt an seinem
    Verhalten (Fokus beim Schließen eines Blattes, `DragEvent` mit Datei) — der Vermerk nennt den Stand (W2-04)."""
    try:
        aus = subprocess.run([CHROME, "--version"], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return "Chrome-Fassung unbekannt"
    zeilen = aus.stdout.strip().splitlines()
    return zeilen[0].strip() if aus.returncode == 0 and zeilen else "Chrome-Fassung unbekannt"


# Was S15 und S16 lesen müssen (v103, Zug BO2; Vorlage A, Abschnitte 2.2, 2.3 und 3): „gleich“, „endet“ oder
# „beginnt“ mit dem Text. Gegenprobe G921 (`wort` immer in der Mehrzahl): S15 rot, S16 grün.
ZAHL_SOLL = {
    1: {"kennzahlen": ("endet", " · 1 Woche · 1 Klasse/Kurs · 1 Vorhaben"),
        "ecke": ("gleich", "1 Woche"),
        "druck": ("gleich", "1 Woche"),
        "mehr": ("gleich", "+ 1 weiterer Link"),
        "klassen": ("gleich", "1 Klasse/Kurs · 1 Sonderzeile · 1 Vorhaben"),
        "ferien": ("gleich", "1 Unterrichtswoche · 0 unterrichtsfrei · 1 insgesamt"),
        "oeffnen": ("beginnt", "„Zahlformen 1“ geöffnet — 1 Vorhaben. 1 Eintrag von diesem Gerät wurde verworfen, weil "
                               "die Datei für ihn bereits einen neueren Stand enthält: „Zahlform 1“ (hier ")},
    2: {"kennzahlen": ("endet", " · 2 Wochen · 2 Klassen/Kurse · 2 Vorhaben"),
        "ecke": ("gleich", "2 Wochen"),
        "druck": ("gleich", "2 Wochen"),
        "mehr": ("gleich", "+ 2 weitere Links"),
        "klassen": ("gleich", "2 Klassen/Kurse · 2 Sonderzeilen · 2 Vorhaben"),
        "ferien": ("gleich", "2 Unterrichtswochen · 0 unterrichtsfrei · 2 insgesamt"),
        "oeffnen": ("beginnt", "„Zahlformen 2“ geöffnet — 2 Vorhaben. 2 Einträge von diesem Gerät wurden verworfen, "
                               "weil die Datei für sie bereits einen neueren Stand enthält: „Zahlform 1“ (hier ")},
}


def zahlformen_bewerten(fall: str, p: dict, drop_pflicht: bool) -> list[str]:
    """S15 und S16: der Aufbau (Weg, beide Blätter, Drucktafel), jeder gelesene Text gegen ZAHL_SOLL, am Ende kein Blatt
    offen."""
    n = ZAHLFAELLE[fall]
    z = p.get("zahl") or {}
    gruende = []
    if drop_pflicht and p.get("weg") != "drop":
        gruende.append(f"Aufbau: Weg „{p.get('weg')}“ statt drop")
    for name, blatt in (("klassen", "blatt-klassen"), ("ferien", "blatt-ferien")):
        if z.get(name + "Blatt") != blatt:
            gruende.append(f"Aufbau: {blatt} ging nicht auf ({z.get(name + 'Blatt')!r})")
    if z.get("druckWeg") != "beforeprint":
        gruende.append("Aufbau: kein beforeprint in diesem Browser")
    for feld, (art, soll) in ZAHL_SOLL[n].items():
        wert = z.get(feld)
        passt = isinstance(wert, str) and (wert == soll if art == "gleich" else
                                           wert.endswith(soll) if art == "endet" else wert.startswith(soll))
        if not passt:
            gruende.append(f"{feld}: {wert!r} statt ({art}) {soll!r}")
    if n == 2 and "„Zahlform 2“ (hier " not in (z.get("oeffnen") or ""):
        gruende.append("oeffnen: „Zahlform 2“ nicht genannt")
    if p.get("blaetterOffen"):
        gruende.append(f"am Ende offen: {p.get('blaetterOffen')}")
    return gruende


def bewerten(fall: str, p: dict, a_erstellt: str, drop_pflicht: bool = True) -> list[str]:
    """Die Gründe, aus denen ein Fall rot ist — leer heißt bestanden. „Aufbau: …“ heißt: Der Fall hat nicht gemessen,
    was er messen soll."""
    if p.get("fehler"):
        return ["Fehler: " + str(p["fehler"])[:600]]
    if not p.get("fertig"):
        return ["Protokoll unvollständig"]
    if fall in ZAHLFAELLE:
        return zahlformen_bewerten(fall, p, drop_pflicht)
    gruende = []

    def soll(bedingung: bool, grund: str):
        if not bedingung:
            gruende.append(grund)

    # Der Aufbau: Weg, Saat, Fokus und blur, Schranken.
    if drop_pflicht:
        soll(p.get("weg") == "drop", f"Aufbau: Weg „{p.get('weg')}“ statt drop")
    soll(p.get("aErstellt") == a_erstellt, f"Aufbau: A trägt erstellt {p.get('aErstellt')!r} statt {a_erstellt!r}")
    soll(p.get("aAnfang") == {"erledigt": False, "kommentar": ""},
         f"Aufbau: {KENNUNG} beginnt mit {p.get('aAnfang')!r} statt ohne Haken und Kommentar")
    if fall in MIT_FOKUS:
        soll(p.get("fokusImFeld") is True, "Aufbau: Fokus kam nicht ins Feld")
        # Gemessen wird das blur, das erst nach dem Wechsel ankommt (R93-01) — kam es vorher oder gar nicht, misst der
        # Fall nur noch, was S2 misst (W2-01).
        soll(p.get("blur") == "blur nach dem Wechsel", f"Aufbau: {p.get('blur') or 'kein blur'} statt nach dem Wechsel")
    if fall == "S2":
        soll(p.get("fokusImFeld") is False, "Aufbau: Fokus im Feld, der Fall misst dann nicht den Entpreller allein")
    if fall in ("S4", "S6", "S8"):
        soll(p.get("aVerschluesselt") is True, "Aufbau: A ließ sich nicht verschlüsselt öffnen")
    if fall == "S9":
        soll(p.get("neuAufgebaut") is True, "Aufbau: das offene Blatt baute sich nicht neu auf")
    if fall == "S8":
        soll(p.get("fokusImFeld") is True, "Aufbau: Fokus kam nicht ins Feld")
        soll(p.get("versiegelnAngehalten") is True, "Aufbau: das Abschließen stieß kein Versiegeln an der Schranke an")
        soll(p.get("weitergetippt") is True, "Aufbau: weitergetippt erst, als das Blatt zu oder B schon offen war")
    if fall == "S5":
        soll(p.get("angehalten") is True and p.get("altesRaster") is True and p.get("hakenGesetzt") is True,
             "Aufbau: Wiederaufnahme nicht angehalten oder kein Haken am alten Raster")
    if fall in ("S7", "S10"):
        soll(p.get("angehalten") is True, "Aufbau: Wiederaufnahme von B nicht angehalten")
    if fall == "S6":
        soll(p.get("versiegelnAngehalten") is True, "Aufbau: kein Versiegeln an der Schranke")
        soll(not p.get("schrankeNieGeoeffnet"), "Aufbau: B bestand nie als Planung")

    # Der Speicher: nur die Schlüssel von A und B; Kennungen aus A nur unter A, aus B nur unter B; alles lesbar.
    speicher = p.get("speicher") or {}
    a_schluessel, b_schluessel = SCHLUESSEL + a_erstellt, SCHLUESSEL + B_ERSTELLT
    erlaubt = {a_schluessel: "", b_schluessel: "B-"}
    if fall == "S7":
        erlaubt[SCHLUESSEL + C_ERSTELLT] = "C-"
    dritte = sorted(set(speicher) - set(erlaubt))
    soll(not dritte, f"Speicher trägt weitere Schlüssel {dritte}")
    for schluessel, eintrag in speicher.items():
        soll(eintrag.get("art") in ("klartext", "behälter"), f"Speicher {schluessel}: {eintrag.get('art')!r}")
        praefix = erlaubt.get(schluessel)
        if praefix is None:
            continue
        kennungen = eintrag.get("eintraege") or {}
        falsch = sorted(k for k in kennungen
                        if (not k.startswith(praefix) if praefix else k.startswith(("B-", "C-"))))
        soll(not falsch, f"Speicher {schluessel} trägt fremde Kennungen {falsch}")
    a_speicher = speicher.get(a_schluessel) or {}
    b_speicher = speicher.get(b_schluessel) or {}
    a_eintrag = (a_speicher.get("eintraege") or {}).get(KENNUNG) or {}

    # Die Sitzung am Ende: keine fremden Kennungen, keine alten Objekte, kein offenes Blatt.
    soll(not p.get("fremdImStatus"), f"Status der offenen Planung trägt fremde Kennungen {p.get('fremdImStatus')}")
    soll(not p.get("kachelnFremd"), f"Kacheln halten Vorhaben einer früheren Planung {p.get('kachelnFremd')}")
    soll(not p.get("blaetterOffen"), f"am Ende noch offen: {p.get('blaetterOffen')}")
    # Die Meldung „gehört zur vorher geöffneten Planung“ steht nur, wo ein Rückruf wirklich etwas abwies (S5); sonst
    # hat das Abschließen alles übernommen, und ein spätes blur bleibt still (W2-03).
    if fall != "S5":
        spaet = [m for m in p.get("meldungen") or [] if "vorher geöffneten Planung" in m]
        soll(not spaet, "nach dem Wechsel abgewiesen (das Abschließen hat nicht alles übernommen): "
             + " | ".join(spaet))

    if fall == "S3":
        soll(p.get("planungJetzt") != B_TITEL, "B statt A offen")
        soll(a_eintrag.get("kommentar") == KOMMENTAR, f"Speicher von A: Kommentar {a_eintrag.get('kommentar')!r}")
        jetzt = (p.get("vorhabenJetzt") or {}).get(KENNUNG) or {}
        soll(jetzt.get("kommentar") == KOMMENTAR, f"das offene Vorhaben trägt {jetzt.get('kommentar')!r}")
        return gruende
    if fall == "S7":
        soll(p.get("planungJetzt") == C_TITEL, f"offen ist „{p.get('planungJetzt')}“ statt C")
        b_eintrag = (b_speicher.get("eintraege") or {}).get("B-e-1") or {}
        soll(b_eintrag.get("erledigt") is True,
             f"der Stand von B im Gerätespeicher ist überschrieben (B-e-1: {b_eintrag or 'fehlt'})")
        return gruende
    if fall == "S13":
        soll(p.get("aVerschluesselt") is True, "Aufbau: A ließ sich nicht verschlüsselt öffnen")
        soll(p.get("runden") == 10, f"Aufbau: {p.get('runden')} statt 10 Runden mit Neuem")
        soll(p.get("wartezeiten") == 10, f"{p.get('wartezeiten')} statt 10 Wartezeiten im Abschließen (E1114)")
        soll(p.get("inSitzung") == p.get("zuletztGetippt"),
             f"in der Sitzung vor dem Schließen {p.get('inSitzung')!r} statt des zuletzt getippten "
             f"{p.get('zuletztGetippt')!r} — der letzte Abschluss fehlt")
        if p.get("fokusImFeld"):
            soll(p.get("fokusNachher") is True, "der Fokus verließ das Feld, obwohl nicht gewechselt wurde")
        soll(p.get("planungJetzt") != B_TITEL, "B übernommen, obwohl das Abschließen nicht zur Ruhe kam")
        soll(p.get("blattNochOffen") is True, "das Blatt von A ging zu, obwohl nicht gewechselt wurde")
        soll(any(m.startswith(SITZUNG_UNRUHIG) for m in p.get("meldungen") or []),
             "keine Meldung, dass im Blatt noch geändert wird")
        soll(a_eintrag.get("kommentar") == p.get("zuletztGetippt"),
             f"Speicher von A: Kommentar {a_eintrag.get('kommentar')!r} statt des zuletzt getippten "
             f"{p.get('zuletztGetippt')!r}")
        soll(a_speicher.get("art") == "behälter", f"Speicher von A: {a_speicher.get('art')!r} statt Behälter")
        klar = sorted(k for k, v in speicher.items() if v.get("klartextTraegtKommentar"))
        soll(not klar, f"der Kommentar aus A steht im Klartext unter {klar}")
        return gruende
    if fall == "S17":
        soll(p.get("vorhandeneDa") is True and p.get("rechtOffen") is True and p.get("neueDa") is True
             and p.get("waehlerOffen") is True, "Aufbau: Frage nach dem Schreibrecht und Sichern-Dialog standen nicht zugleich offen")
        soll(p.get("altLiest") is True, "Aufbau: die Web App las die vorhandene Datei nicht, als die neue gewählt wurde")
        nach, ende = p.get("nachWahl") or {}, p.get("amEnde") or {}
        soll(nach.get("verbunden") is True, "die neu gewählte Datei ist nicht verbunden")
        soll(nach.get("schreiben") == 1, f"in die neue Datei {nach.get('schreiben')}× statt 1× geschrieben, bevor die alte fertig ist")
        soll(not any(m.startswith("Die Datei wird bereits geschrieben") for m in p.get("meldungen") or []),
             "Meldung „Die Datei wird bereits geschrieben …“, geschrieben wurde aber die andere Datei")
        soll(any(m == "Status in die verbundene Datei geschrieben." for m in p.get("meldungen") or []),
             "keine Meldung „Status in die verbundene Datei geschrieben.“")
        soll(p.get("dateiTraegtHaken") is True, f"die neue Datei trägt den Haken von {KENNUNG} nicht")
        soll(ende.get("altSchreiben") == 0 and ende.get("altText") == "", "in die vorher gewählte Datei wurde geschrieben")
        soll(ende.get("verbunden") is True and ende.get("schreibt") is False, f"am Ende {ende!r}")
        soll(a_eintrag.get("erledigt") is True, f"Speicher von A: Haken {a_eintrag.get('erledigt')!r} statt gesetzt")
        return gruende
    if fall == "S18":
        # Der Aufbau bis zum Neuöffnen ist der von S17: zwei Wahlen zugleich offen, die erste liest, die zweite ist
        # verbunden und einmal geschrieben, die erste hat das Lesen freigegeben.
        soll(p.get("vorhandeneDa") is True and p.get("rechtOffen") is True and p.get("neueDa") is True
             and p.get("waehlerOffen") is True, "Aufbau: Frage nach dem Schreibrecht und Sichern-Dialog standen nicht zugleich offen")
        soll(p.get("ersteLiest") is True, "Aufbau: die Web App las die erste Datei nicht, als die zweite gewählt wurde")
        nach, vor = p.get("nachWahl") or {}, p.get("vorOeffnen") or {}
        soll(nach.get("verbunden") is True and nach.get("schreiben") == 1,
             f"Aufbau: nach der Wahl der zweiten Datei {nach!r} statt verbunden und 1× geschrieben")
        soll(vor.get("verbunden") is True and vor.get("schreibt") is False and vor.get("ersteSchreiben") == 0,
             f"Aufbau: vor dem Neuöffnen {vor!r} statt mit der zweiten Datei verbunden, ohne laufenden Vorgang")
        offen, ende = p.get("nachOeffnen") or {}, p.get("amEnde") or {}
        soll(offen.get("neuGeoeffnet") is True, "Aufbau: dieselbe Planung wurde nicht noch einmal geöffnet")
        soll(p.get("planungJetzt") not in (B_TITEL, C_TITEL), f"offen ist „{p.get('planungJetzt')}“ statt A")
        zweites = p.get("zweitesVorhaben")
        soll(isinstance(zweites, str) and zweites != "" and p.get("zweiterHaken") is True,
             "Aufbau: kein Haken an einem zweiten Vorhaben nach dem Neuöffnen")
        meldungen = p.get("meldungen") or []
        ab = p.get("meldungenVorOeffnen")
        if not isinstance(ab, int) or isinstance(ab, bool) or not 0 <= ab <= len(meldungen):
            soll(False, f"Aufbau: Stand der Meldungen vor dem Neuöffnen nicht festgehalten ({ab!r})")
            ab = len(meldungen)
        seit = meldungen[ab:]
        gesagt = [m for m in seit if m.startswith(AUSGABE_VERFALLEN) or VERBINDUNG_GELOEST in m]
        # Die Verbindung bleibt, ein zweiter Ausgang gilt nicht (R106-06, E2169): Der nächste Schreibvorgang, der Tipp auf
        # die Diskette, geht in die zweite Datei.
        soll(offen.get("verbunden") is True, "die Verbindung zur zweiten Datei löste sich beim Neuöffnen derselben Planung "
             f"(verbunden nach dem Neuöffnen: {offen.get('verbundenMit')!r}; Meldungen: {' | '.join(gesagt) or 'keine'})")
        soll(not gesagt, "Hinweis auf eine gelöste Verbindung, obwohl die zweite Datei verbunden bleiben soll: " + " | ".join(gesagt))
        soll(ende.get("auswahlOffen") is False, "die Diskette fragte nach einer Statusdatei, obwohl die zweite verbunden war")
        soll(ende.get("verbunden") is True and ende.get("schreibt") is False, f"am Ende {ende!r}")
        soll(ende.get("zweiteSchreiben") == 2,
             f"in die zweite Datei {ende.get('zweiteSchreiben')}× statt 2× geschrieben (einmal beim Verbinden, einmal nach dem Neuöffnen)")
        traegt = p.get("dateiTraegt") or {}
        soll(traegt.get("erster") is True and traegt.get("zweiter") is True,
             f"die zweite Datei trägt nicht beide Haken ({traegt!r})")
        soll(any(m == "Status in die verbundene Datei geschrieben." for m in seit),
             "keine Meldung „Status in die verbundene Datei geschrieben.“ nach dem Neuöffnen")
        soll(ende.get("ersteSchreiben") == 0 and ende.get("ersteText") == "", "in die zuerst gewählte Datei wurde geschrieben")
        # Auf diesem Gerät stehen beide Haken, gleich wohin die Datei ging.
        soll(a_eintrag.get("erledigt") is True, f"Speicher von A: Haken {a_eintrag.get('erledigt')!r} statt gesetzt")
        if isinstance(zweites, str) and zweites:
            zwei_eintrag = (a_speicher.get("eintraege") or {}).get(zweites) or {}
            soll(zwei_eintrag.get("erledigt") is True,
                 f"Speicher von A: Haken an {zweites} {zwei_eintrag.get('erledigt')!r} statt gesetzt")
        return gruende
    if fall in ("S19", "S21", "S22"):
        # Der Aufbau ist der von S18, nur hält die erste Datei über das Neuöffnen beim Lesen (S19) oder ihre Frage nach dem
        # Schreibrecht steht noch (S21, S22).
        soll(p.get("vorhandeneDa") is True and p.get("rechtOffen") is True and p.get("neueDa") is True
             and p.get("waehlerOffen") is True, "Aufbau: Frage nach dem Schreibrecht und Sichern-Dialog standen nicht zugleich offen")
        if fall == "S19":
            soll(p.get("ersteLiest") is True, "Aufbau: die Web App las die erste Datei nicht, als die zweite gewählt wurde")
        else:
            soll(p.get("ersteGelesenVorher") is False, "Aufbau: die erste Datei wurde schon vor der Antwort auf die Frage gelesen")
        nach, offen, ende = p.get("nachWahl") or {}, p.get("nachOeffnen") or {}, p.get("amEnde") or {}
        soll(nach.get("verbunden") is True and nach.get("schreiben") == 1,
             f"Aufbau: nach der Wahl der zweiten Datei {nach!r} statt verbunden und 1× geschrieben")
        soll(offen.get("neuGeoeffnet") is True, "Aufbau: dieselbe Planung wurde nicht noch einmal geöffnet")
        soll(offen.get("verbunden") is True,
             f"Aufbau: nach dem Neuöffnen verbunden mit {offen.get('verbundenMit')!r} statt mit der zweiten Datei")
        meldungen = p.get("meldungen") or []
        ab = p.get("meldungenVorFreigabe")
        if not isinstance(ab, int) or isinstance(ab, bool) or not 0 <= ab <= len(meldungen):
            soll(False, f"Aufbau: Stand der Meldungen vor der Freigabe nicht festgehalten ({ab!r})")
            ab = len(meldungen)
        gesagt = [m for m in meldungen[ab:] if m.startswith(AUSGABE_VERFALLEN)]
        soll(not gesagt, "das überholte Verbinden der ersten Datei bittet darum, erneut zu sichern, obwohl die zweite Datei "
             "verbunden und geschrieben ist: " + " | ".join(gesagt))
        soll(ende.get("verbunden") is True, "am Ende ist die zweite Datei nicht mehr verbunden")
        soll(ende.get("ersteSchreiben") == 0 and ende.get("ersteText") == "", "in die zuerst gewählte Datei wurde geschrieben")
        if fall != "S19":
            soll(ende.get("ersteGelesen") is False, "die erste Datei wurde gelesen, obwohl ihre Wahl verfallen war")
            soll(ende.get("auswahlOffen") is False, "nach der verfallenen Wahl steht ein Blatt „Status sichern“ offen")
        soll(a_eintrag.get("erledigt") is True, f"Speicher von A: Haken {a_eintrag.get('erledigt')!r} statt gesetzt")
        return gruende
    if fall in ("S20", "S23"):
        def gemeldet(stand: dict) -> list[str]:
            return [m for m in stand.get("meldungen") or [] if isinstance(m, str) and m.startswith(NICHT_UEBERSCHRIEBEN)]
        a_da, a_fremd, a_los = p.get("aVerbunden") or {}, p.get("aFremd") or {}, p.get("aGeloest") or {}
        b_da, b_fremd, b_wieder = p.get("bVerbunden") or {}, p.get("bFremd") or {}, p.get("bFremdNochmal") or {}
        soll(p.get("aGewaehlt") is True and a_da.get("verbunden") is True and a_da.get("schreiben") == 1,
             f"Aufbau: Datei a {a_da!r} statt verbunden und 1× geschrieben")
        soll(len(gemeldet(a_fremd)) == 1 and a_fremd.get("gemerkt") is True and a_fremd.get("verbunden") is True,
             f"Aufbau: die Uhr meldete die ersetzte Datei a {len(gemeldet(a_fremd))}× statt 1× ({a_fremd!r})")
        soll(NICHT_SCHREIBBAR in (a_los.get("meldungen") or []) and a_los.get("verbunden") is False,
             f"Aufbau: die Verbindung zu a löste sich nicht mit der Meldung ({a_los!r})")
        soll(p.get("bGewaehlt") is True and b_da.get("verbunden") is True and b_da.get("schreiben") == 1,
             f"Aufbau: Datei b {b_da!r} statt verbunden und 1× geschrieben")
        soll(len(gemeldet(b_fremd)) == 1,
             f"die Uhr meldete die ersetzte Datei b {len(gemeldet(b_fremd))}× statt 1× "
             f"(Meldungen: {' | '.join(b_fremd.get('meldungen') or []) or 'keine'})")
        soll(b_fremd.get("verbunden") is True and b_fremd.get("schreiben") == 1
             and b_fremd.get("text") == "von außen ersetzt, kein JSON",
             f"die ersetzte Datei b blieb nicht verbunden und unverändert ({b_fremd!r})")
        soll(not gemeldet(b_wieder), "die Uhr meldete die ersetzte Datei b ein zweites Mal")
        soll(b_wieder.get("verbunden") is True and b_wieder.get("schreiben") == 1, f"am Ende {b_wieder!r}")
        return gruende
    if fall == "S24":
        druck = p.get("druck") or {}
        soll(p.get("vorDemDruck") == "", f"Aufbau: der Kommentar galt schon vor dem Druck ({p.get('vorDemDruck')!r})")
        soll((druck.get("zeichen") or 0) > 0, "Aufbau: keine Druckfassung")
        soll(druck.get("traegtKommentar") is True, "die Druckfassung trägt den getippten Kommentar nicht")
        soll(druck.get("kommentar") == KOMMENTAR, f"das Vorhaben trägt {druck.get('kommentar')!r} statt des getippten Kommentars")
        soll(druck.get("offen") is True, "das Blatt ging beim Drucken zu")
        soll(a_eintrag.get("kommentar") == KOMMENTAR, f"Speicher von A: Kommentar {a_eintrag.get('kommentar')!r} statt des getippten")
        return gruende
    if fall == "S25":
        folge = p.get("melder") or []
        soll([(s.get("unten"), s.get("oben")) for s in folge] == [("blatt-tagesliste", "blatt-vorhaben"), ("blatt-vorhaben", "blatt-tagesliste")],
             f"Aufbau: die Blätter lagen nicht übereinander ({folge!r})")
        for s in folge:
            soll(all((s.get(k) or {}).get("ohneFeld") is True for k in ("beide", "danach", "ohne")), "Aufbau: die Eingabe stand in einem Feld")
            soll((s.get("beide") or {}).get("in") == s.get("oben"), f"„{s.get('oben')}“ liegt oben, die Meldung steht in {(s.get('beide') or {}).get('in')!r}")
            soll((s.get("danach") or {}).get("in") == s.get("unten"), f"nach dem Schließen steht die Meldung in {(s.get('danach') or {}).get('in')!r} statt in {s.get('unten')!r}")
            soll((s.get("ohne") or {}).get("in") == "body", f"ohne Blatt steht die Meldung in {(s.get('ohne') or {}).get('in')!r}")
        return gruende
    if fall == "S14":
        soll(p.get("auswahlOffen") is True, "Aufbau: die Diskette zeigte das Blatt „Status sichern“ nicht")
        soll(p.get("doppelklickBleibt") is True,
             "der zweite Klick eines Doppelklicks auf den Grund schloss das Blatt „Status sichern“ (R-BH8-W1-04)")
        soll(p.get("einfachSchliesst") is True,
             "ein einfacher Klick auf den Grund schloss das Blatt „Status sichern“ nicht (R-BH8N-03)")
        soll(p.get("waehlerVorKnopf") is False, "ein Dateiwähler öffnete schon vor dem Knopf im Blatt")
        soll(p.get("knopfDa") is True, "Aufbau: kein Knopf „Neue Statusdatei anlegen …“ im Blatt")
        # Die zwei Knöpfe stehen nebeneinander und ganz im Blatt (R-BH2-06, E1185) — gemessen am offenen Blatt.
        lage = p.get("lage") or {}
        neu, vorhanden, blatt = lage.get("neu"), lage.get("vorhanden"), lage.get("blatt")
        if not (isinstance(neu, dict) and isinstance(vorhanden, dict) and isinstance(blatt, dict)):
            soll(False, f"Aufbau: Lage der Knöpfe nicht gemessen ({lage!r})")
        else:
            soll(blatt["right"] - blatt["left"] > 0 and neu["right"] - neu["left"] > 0
                 and vorhanden["right"] - vorhanden["left"] > 0, f"Aufbau: Blatt oder Knopf ohne Breite ({lage!r})")
            soll(abs(neu["top"] - vorhanden["top"]) <= 1,
                 f"die Knöpfe stehen nicht nebeneinander: oben {neu['top']:.1f} und {vorhanden['top']:.1f} "
                 f"(Fenster {lage.get('fenster')} px breit)")
            soll(neu["right"] <= vorhanden["left"] + 1, "die Knöpfe überdecken sich oder stehen in anderer Folge")
            for name, r in (("Neue …", neu), ("Vorhandene …", vorhanden)):
                soll(r["left"] >= blatt["left"] - 1 and r["right"] <= blatt["right"] + 1
                     and r["top"] >= blatt["top"] - 1 and r["bottom"] <= blatt["bottom"] + 1,
                     f"der Knopf „{name}“ ragt aus dem Blatt: {r!r} in {blatt!r}")
        soll(p.get("auswahlZu") is True, "das Blatt „Status sichern“ blieb nach dem Knopf offen")
        soll(p.get("waehlerGefragt") is True, "Aufbau: der Knopf fragte keinen Sichern-Dialog")
        soll(p.get("oeffnenGefragt") is False, "der Öffnen-Dialog wurde gefragt")
        soll(p.get("verbundenVorWahl") is False, "schon vor der Wahl im Sichern-Dialog verbunden")
        soll(p.get("rechtGefragt") == 0, f"Schreibrecht {p.get('rechtGefragt')}× erbeten — das Handle des Sichern-Dialogs "
             "trägt es schon")
        soll(p.get("planungJetzt") not in (B_TITEL, C_TITEL), f"offen ist „{p.get('planungJetzt')}“ statt A")
        soll(p.get("zieldateiVerbunden") is True, "die gewählte Datei ist nicht verbunden")
        soll(p.get("inDateiGeschrieben") == 1, f"in die gewählte Datei {p.get('inDateiGeschrieben')}× statt 1× geschrieben")
        soll(p.get("dateiGeschlossen") == 1, f"die Datei {p.get('dateiGeschlossen')}× statt 1× abgeschlossen")
        soll(p.get("dateiTraegtHaken") is True, f"die Datei trägt den Haken von {KENNUNG} nicht")
        soll(a_eintrag.get("erledigt") is True, f"Speicher von A: Haken {a_eintrag.get('erledigt')!r} statt gesetzt")
        meldungen = p.get("meldungen") or []
        soll(any(m == "Status in die verbundene Datei geschrieben." for m in meldungen),
             "keine Meldung „Status in die verbundene Datei geschrieben.“")
        soll(not any(m.startswith(AUSGABE_VERFALLEN) for m in meldungen), "Hinweis „andere Planung offen“ ohne Wechsel")
        return gruende
    soll(p.get("planungJetzt") == B_TITEL, f"offen ist „{p.get('planungJetzt')}“ statt B")
    if fall == "S10":
        b_eintrag = (b_speicher.get("eintraege") or {}).get("B-e-1") or {}
        soll(b_eintrag.get("erledigt") is True,
             f"der Stand von B im Gerätespeicher ist überschrieben (B-e-1: {b_eintrag or 'fehlt'})")
        jetzt = (p.get("vorhabenJetzt") or {}).get("B-e-1") or {}
        soll(jetzt.get("erledigt") is True, f"B-e-1 nicht wieder aufgenommen ({jetzt or 'fehlt'})")
    if fall in ("S1", "S2", "S4", "S9"):
        soll(a_eintrag.get("kommentar") == KOMMENTAR,
             f"Speicher von A: Kommentar {a_eintrag.get('kommentar')!r} statt des getippten")
    if fall == "S8":
        soll(a_eintrag.get("kommentar") == KOMMENTAR_WEITER,
             f"Speicher von A: Kommentar {a_eintrag.get('kommentar')!r} statt des weitergetippten")
    if fall in ("S4", "S6", "S8"):
        soll(a_speicher.get("art") == "behälter", f"Speicher von A: {a_speicher.get('art')!r} statt Behälter")
    if fall in ("S4", "S8"):
        klar = sorted(k for k, v in speicher.items() if v.get("klartextTraegtKommentar"))
        soll(not klar, f"der Kommentar aus A steht im Klartext unter {klar}")
    if fall == "S5":
        soll(any("vorher geöffneten Planung" in m for m in p.get("meldungen") or []),
             "keine Meldung, dass der Haken zur vorher geöffneten Planung gehörte")
    if fall == "S6":
        soll(a_eintrag.get("erledigt") is True, f"Speicher von A: Haken {a_eintrag.get('erledigt')!r} statt gesetzt")
    if fall in ("S11", "S12"):
        meldungen = p.get("meldungen") or []
        soll(any(m.startswith(AUSGABE_VERFALLEN) for m in meldungen), "kein Hinweis, dass erneut zu sichern ist")
    if fall == "S11":
        soll(p.get("auswahlOffen") is True, "Aufbau: die Diskette zeigte das Blatt „Status sichern“ nicht")
        soll(p.get("waehlerVorKnopf") is False, "ein Dateiwähler öffnete schon vor dem Knopf im Blatt")
        soll(p.get("knopfDa") is True, "Aufbau: kein Knopf „Vorhandene Statusdatei wählen …“ im Blatt")
        soll(p.get("auswahlZu") is True, "das Blatt „Status sichern“ blieb nach dem Knopf offen")
        soll(p.get("waehlerGefragt") is True, "Aufbau: der Knopf fragte keinen Öffnen-Dialog")
        soll(p.get("sichernGefragt") is False, "der Sichern-Dialog wurde gefragt — er leerte die Datei (E1146)")
        soll(p.get("rechtGefragt") == 0, f"Schreibrecht für die für A gewählte Datei {p.get('rechtGefragt')}× erbeten")
        soll(p.get("zieldateiVerbunden") is False, "die für A gewählte Datei ist mit B verbunden")
        soll(p.get("inDateiGeschrieben") == 0, f"in die für A gewählte Datei {p.get('inDateiGeschrieben')}× geschrieben")
        soll(not any("verbundene Datei geschrieben" in m for m in p.get("meldungen") or []),
             "Erfolgsmeldung „in die verbundene Datei geschrieben“")
    if fall == "S12":
        soll(p.get("teilenGefragt") is True, "Aufbau: die Diskette öffnete kein Teilen-Blatt")
        soll(B_TITEL not in (p.get("gesichertUnter") or []), "B als gesichert gemeldet")
        soll(not any(m.startswith("Status übergeben") for m in p.get("meldungen") or []),
             "Erfolgsmeldung „Status übergeben“ nach dem Wechsel")
    return gruende


def urteil(dienst, fall: str, protokoll: dict, a_erstellt: str, drop_pflicht: bool = True) -> list[str]:
    """`bewerten`, dazu: Hat der Server eine Anfrage des eigenen Treibers dieses Falls abgewiesen (Pfad und Kennung
    dieses Laufs), ist der Fall rot — auch wenn ein Ergebnis angenommen ist (R-BG1-03). Was nicht zur Form passt, die
    `bewerten` liest, ist „Protokoll unlesbar“, kein Absturz (R-BG1-06)."""
    try:
        gruende = bewerten(fall, protokoll, a_erstellt, drop_pflicht)
    except (AttributeError, TypeError, KeyError) as fehler:
        gruende = [f"Protokoll unlesbar: {type(fehler).__name__}: {fehler}"[:300]]
    if dienst.abweisung(fall) and not any(g.startswith("Fehler: Protokoll vom Server abgewiesen") for g in gruende):
        gruende.insert(0, f"Server wies eine Anfrage dieses Falls ab ({dienst.abweisung(fall)})")
    return gruende


def ausgeben(fall: str, protokoll: dict, gruende: list[str], mit_weg: bool = False, abrufe: int = 1) -> None:
    zusatz = []
    if protokoll.get("blur"):
        if isinstance(protokoll.get("blurBrowser"), str):
            # Angehalten und nachgereicht (E1352): wann es ankam und wann der Browser es meldete.
            zusatz.append(protokoll["blur"] + ", nachgereicht; Browser meldete es " + protokoll["blurBrowser"])
        else:
            zusatz.append(protokoll["blur"])
    if mit_weg and protokoll.get("weg"):
        zusatz.append("Weg: " + protokoll["weg"])
    if abrufe > 1:
        zusatz.append(f"{abrufe} Abrufe, gelaufen nur der erste")
    klammer = f" ({'; '.join(zusatz)})" if zusatz else ""
    if gruende:
        print(f"✗ {fall}{klammer}: " + "; ".join(gruende))
        for s in protokoll.get("schritte", []):
            print(f"     {s}")
    else:
        print(f"✓ {fall}{klammer}")


def selbsttest() -> int:
    """Der Ergebnis-Server gegen die Fälle der Review (R94-03, E1115), ohne Browser: je Anfrage roh über einen Socket,
    erwartet ist der Statuscode; danach darf nur das gültige Ergebnis und der gültige Zwischenstand angenommen sein.
    Ein langsamer Absender (Lesefrist) ist nicht dabei — das wäre eine Prüfung an der Wanduhr; der abgeschnittene Rumpf
    endet mit dem Schließen der Schreibseite und braucht keine Frist."""
    kennung = "0123456789abcdef"
    gut = {"fall": "S1", "schritte": ["gelaufen — A"], "meldungen": [], "weg": "drop", "fertig": True}
    zweit = dict(gut, schritte=["zweites Ergebnis — A"])
    zwischen = {"fall": "S2", "schritte": ["unterwegs — A"], "meldungen": [], "weg": ""}
    json_bytes = lambda wert: json.dumps(wert, ensure_ascii=False).encode("utf-8")
    try:
        dienst = Dienst({}, kennung=kennung)
    except OSError as fehler:
        abbrechen(f"Server nicht gestartet: {fehler}")

    def senden(pfad: str, rumpf: bytes, laenge) -> tuple[int, str]:
        """Eine rohe Anfrage; `laenge` None = ohne Content-Length, sonst der Wert als Text. Danach schließt die
        Schreibseite — ein Server, der mehr erwartet, liest bis zum Ende und hängt nicht. Zurück: Statuscode und
        Rumpf der Antwort (der Grund einer Abweisung); (0, "") ohne Antwort."""
        kopf = f"POST {pfad} HTTP/1.1\r\nHost: 127.0.0.1\r\n"
        if laenge is not None:
            kopf += f"Content-Length: {laenge}\r\n"
        try:
            with socket.create_connection(("127.0.0.1", dienst.port), timeout=LESEFRIST + 5) as s:
                s.sendall(kopf.encode("latin-1") + b"\r\n" + rumpf)
                s.shutdown(socket.SHUT_WR)
                antwort = s.makefile("rb").read()
        except OSError:
            return 0, ""
        zeile, _, rest = antwort.partition(b"\r\n")
        teile = zeile.decode("latin-1").split()
        code = int(teile[1]) if len(teile) >= 2 and teile[1].isdigit() else 0
        return code, rest.partition(b"\r\n\r\n")[2].decode("utf-8", "replace")

    k = kennung
    g = json_bytes(gut)
    s4 = json_bytes(dict(gut, fall="S4"))
    mit = lambda **felder: json_bytes(dict(gut, fall="S4", **felder))
    # (Name, Pfad, Rumpf, Content-Length, erwarteter Code, erwarteter Anfang des Grundes — leer: nicht geprüft). Der
    # Grund unterscheidet, welche Sicherung griff: Eine negative Länge, die die Längenprüfung durchließe, käme sonst
    # über „abgeschnitten“ ebenfalls mit 400 zurück (R-BG1-01).
    faelle = [
        ("gültiges Ergebnis", f"/ergebnis/S1/{k}", g, str(len(g)), 204, ""),
        ("doppeltes Ergebnis (das erste gilt)", f"/ergebnis/S1/{k}", json_bytes(zweit), str(len(json_bytes(zweit))), 409,
         "Ergebnis schon angenommen"),
        ("gültiger Zwischenstand", f"/zwischen/S2/{k}", json_bytes(zwischen), str(len(json_bytes(zwischen))), 204, ""),
        ("fremde Lauf-Kennung", f"/ergebnis/S3/{'f' * 16}", json_bytes(dict(gut, fall="S3")),
         str(len(json_bytes(dict(gut, fall="S3")))), 403, "fremde Lauf-Kennung"),
        # Pfad und Kennung vor der Länge (R-BG1-02): sonst käme 413 bzw. 400.
        ("fremde Lauf-Kennung, zu groß", f"/ergebnis/S3/{'f' * 16}", b"", str(GROESSTE_LAENGE + 1), 403,
         "fremde Lauf-Kennung"),
        ("unbekannter Pfad, negative Länge", f"/ergebnis/S99/{k}", b"", "-1", 404, "unbekannter Pfad"),
        ("Pfad ohne Kennung (Form von v94)", "/ergebnis/S3", json_bytes(dict(gut, fall="S3")),
         str(len(json_bytes(dict(gut, fall="S3")))), 404, "unbekannter Pfad"),
        ("unbekannter Fall", f"/ergebnis/S99/{k}", g, str(len(g)), 404, "unbekannter Pfad"),
        ("unbekannte Art", f"/anderes/S3/{k}", g, str(len(g)), 404, "unbekannter Pfad"),
        ("ohne Content-Length", f"/ergebnis/S4/{k}", s4, None, 411, "Content-Length fehlt"),
        ("negative Länge", f"/ergebnis/S4/{k}", s4, "-1", 400, "Content-Length ungültig"),
        ("Länge keine Zahl", f"/ergebnis/S4/{k}", s4, "zehn", 400, "Content-Length ungültig"),
        ("zu groß", f"/ergebnis/S4/{k}", b"", str(GROESSTE_LAENGE + 1), 413, "Länge"),
        ("abgeschnitten", f"/ergebnis/S4/{k}", s4, str(len(s4) + 50), 400, "Rumpf abgeschnitten"),
        ("kein JSON", f"/ergebnis/S4/{k}", b"{kein json", "10", 400, "Rumpf ist kein JSON"),
        ("null", f"/ergebnis/S4/{k}", b"null", "4", 400, "kein JSON-Objekt"),
        ("Liste", f"/ergebnis/S4/{k}", b"[1,2]", "5", 400, "kein JSON-Objekt"),
        ("falsche Feldtypen", f"/ergebnis/S4/{k}", mit(schritte="x"), str(len(mit(schritte="x"))), 400, "„schritte“"),
        ("Meldung kein Text", f"/ergebnis/S4/{k}", mit(meldungen=[1]), str(len(mit(meldungen=[1]))), 400, "„meldungen“"),
        ("Speicher keine Zuordnung", f"/ergebnis/S4/{k}", mit(speicher=[1]), str(len(mit(speicher=[1]))), 400,
         "„speicher“"),
        ("„fertig“ nicht wahr", f"/ergebnis/S4/{k}", mit(fertig="ja"), str(len(mit(fertig="ja"))), 400, "„fertig“"),
        ("Fall im Rumpf ein anderer", f"/ergebnis/S5/{k}", json_bytes(dict(gut, fall="S6")),
         str(len(json_bytes(dict(gut, fall="S6")))), 400, "Fall im Protokoll"),
    ]
    rot = 0
    try:
        for name, pfad, rumpf, laenge, erwartet, grund in faelle:
            code, antwort = senden(pfad, rumpf, laenge)
            if code == erwartet and antwort.startswith(grund):
                print(f"✓ Selbsttest: {name} — {code}" + (f" ({antwort})" if antwort else ""))
            else:
                rot += 1
                print(f"✗ Selbsttest: {name} — erwartet {erwartet} „{grund or '…'}“, bekommen "
                      f"{code or 'keine Antwort'}" + (f" „{antwort[:80]}“" if antwort else ""))
        # Die Lesefrist ohne Uhr: Sie hängt am Bearbeiter des Servers (R-BG1-02).
        if getattr(dienst.server.RequestHandlerClass, "timeout", None) != LESEFRIST:
            rot += 1
            print(f"✗ Selbsttest: Lesefrist am Bearbeiter {getattr(dienst.server.RequestHandlerClass, 'timeout', None)!r} "
                  f"statt {LESEFRIST}")
        else:
            print(f"✓ Selbsttest: Lesefrist am Bearbeiter {LESEFRIST} s")
        with dienst.eingang:
            protokolle, zwischenstaende = dict(dienst.protokolle), dict(dienst.zwischen)
            abgewiesen = dict(dienst.abgewiesen)
        # Rot macht nur eine Abweisung des eigenen Treibers (Pfad und Kennung dieses Laufs); ein zweites Ergebnis, eine
        # fremde Kennung und ein unbekannter Pfad markieren keinen Fall (R-BG8-W1-03).
        if set(abgewiesen) != {"S4", "S5"}:
            rot += 1
            print(f"✗ Selbsttest: als abgewiesen markiert {sorted(abgewiesen)} statt S4 und S5")
        else:
            print("✓ Selbsttest: als abgewiesen markiert nur S4 und S5 (eigener Treiber)")
        if set(protokolle) != {"S1"} or protokolle["S1"] != gut:
            rot += 1
            print(f"✗ Selbsttest: angenommen sind Ergebnisse {sorted(protokolle)} statt nur das erste von S1")
        if set(zwischenstaende) != {"S2"}:
            rot += 1
            print(f"✗ Selbsttest: angenommen sind Zwischenstände {sorted(zwischenstaende)} statt nur S2")
    finally:
        dienst.schliessen()
    if rot:
        print(f"\nSelbsttest des Ergebnis-Servers: {rot} Fälle rot.")
        return 1
    print(f"\nSelbsttest des Ergebnis-Servers: alle {len(faelle)} Anfragen wie erwartet, angenommen nur S1 und S2, "
          "als abgewiesen markiert nur S4 und S5.")
    return 0


def main() -> int:
    argumente = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    if sys.argv[1:] == ["--selbsttest"]:
        return selbsttest()
    argumente.add_argument("--tresor", required=True, type=Path, help="Ausgabeordner von tresor_pruefen.py --erzeugen")
    argumente.add_argument("--dienen", type=Path, help="nur den Server starten; Protokolle nach ZIEL/<Fall>.json")
    argumente.add_argument("--port", type=int, default=0)
    argumente.add_argument("--frist", type=int, default=900)
    argumente.add_argument("--stand", help="mit --dienen: nur Abrufe mit ?stand=STAND bekommen die Testkopie")
    a = argumente.parse_args()

    # Der Aufbau vor dem ersten Fall: Was hier scheitert (Saat, Web App, Port), kommt mit Präfix in den Vermerk
    # (R-BF5-06).
    try:
        a_text, a_geheim, b_text, c_text, a_erstellt = planungen(a.tresor)
        # Je Lauf eine Kennung: Der Server nimmt nur Protokolle mit ihr an — keine fremden Absender, keine Seite eines
        # früheren Laufs (R94-03).
        lauf = secrets.token_hex(8)
        seiten = {f"{f}.html": testkopie(f, a_text, a_geheim, b_text, c_text, lauf) for f in FAELLE}
    except (OSError, KeyError, TypeError, ValueError, AttributeError) as fehler:
        abbrechen(f"Aufbau gescheitert: {type(fehler).__name__}: {fehler}")

    if a.dienen:
        try:
            a.dienen.mkdir(parents=True, exist_ok=True)
            dienst = Dienst(seiten, a.port, a.dienen, a.stand, kennung=lauf)
        except OSError as fehler:
            abbrechen(f"Server nicht gestartet: {fehler}")
        print(f"Testkopien unter http://127.0.0.1:{dienst.port}/S1.html … {FAELLE[-1]}.html — Protokolle nach "
              f"{a.dienen}", flush=True)
        dienst.warten(FAELLE, a.frist, auch_abgewiesen=True)
        dienst.schliessen()
        rot = 0
        for fall in FAELLE:
            if fall not in dienst.protokolle:
                rot += 1
                abgewiesen = dienst.abweisungen_fuer(fall)
                abgewiesen = f", abgewiesen: {abgewiesen}" if abgewiesen else ""
                print(f"✗ {fall}: kein Protokoll (letzter Schritt „{dienst.letzter_schritt(fall)}“{abgewiesen})")
                continue
            gruende = urteil(dienst, fall, dienst.protokolle[fall], a_erstellt, drop_pflicht=False)
            rot += bool(gruende)
            ausgeben(fall, dienst.protokolle[fall], gruende, mit_weg=True, abrufe=dienst.abrufe.get(f"{fall}.html", 1))
        print(f"\nSitzungsprüfung (Server): {rot} von {len(FAELLE)} Fällen rot." if rot
              else f"\nSitzungsprüfung (Server): alle {len(FAELLE)} Fälle bestanden.")
        return 1 if rot else 0

    if not Path(CHROME).is_file():
        print(f"✗ Google Chrome fehlt ({CHROME}) — die Sitzungsprüfung braucht einen echten Browser; "
              "CHROME setzt einen anderen Pfad.")
        return 1
    fassung = chrome_fassung()
    try:
        dienst = Dienst(seiten, kennung=lauf)
    except OSError as fehler:
        abbrechen(f"Server nicht gestartet: {fehler}")
    rot = 0
    try:
        with tempfile.TemporaryDirectory(prefix="sitzung-", dir=os.environ.get("TMPDIR")) as profile:
            for fall in FAELLE:
                protokoll = chrome_lauf(dienst, fall, Path(profile))
                gruende = urteil(dienst, fall, protokoll, a_erstellt)
                rot += bool(gruende)
                ausgeben(fall, protokoll, gruende, abrufe=dienst.abrufe.get(f"{fall}.html", 1))
    finally:
        dienst.schliessen()
    if rot:
        print(f"\nSitzungsprüfung: {rot} von {len(FAELLE)} Fällen rot ({fassung}, headless).")
        return 1
    print(f"\nSitzungsprüfung: alle {len(FAELLE)} Fälle bestanden ({fassung}, headless, Taktgeber).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
