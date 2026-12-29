#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Dominik Kluge
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Abzugvergleich beider Dateileser: Dieselben erzeugten Grenzfall-Planungen gehen
durch `Planungsdatei.lesenMitBilanz` der App (die Modell-Dateien werden mit
`swiftc` zu einem kleinen Programm übersetzt — sie hängen an nichts als
Foundation) und durch `planungPruefen` der Web App (per `jsc`). Beide geben je
Planung einen zeilenweisen Abzug aus; verglichen wird Zeile für Zeile.

Anders als `leser_pruefen.py` braucht das keine Erwartungswerte: Gefüttert wird
mit **erzeugten** Fällen — krumme Zahlen, unsichtbare Zeichen, doppelte und
leere Kennungen, Datumsformen am Rand, Farben außerhalb der Palette,
Unterrichtstage aller Art. Der Erzeuger setzt U+FEFF gezielt auch vor `woche`,
`wochen`, `version` und Wahrheitswerte — die Stelle, an der zwei JSON-Leser am
leichtesten auseinandergehen (siehe DateiPruefungen.vorspannBeiderFassungen) —,
seit E818 auch vor die Zeilenart: Dort las die Web App es anders als die App, behoben
mit E823 (keine dokumentierte Abweichung).
Ein Werkzeug, das nie ausschlägt, belegt nichts: Mit `--html` und `--modell`
lässt es sich gegen eine andere Fassung richten, bei der es ausschlagen muss.

Was hier NICHT geprüft wird: Weblinks (`jsc` kennt kein `URL` — siehe
`weblinks_pruefen.py`).

**Doppelte Schlüssel im selben Objekt** sind die erste dokumentierte Abweichung:
`JSONSerialization` behält den ersten Wert, `JSON.parse` den letzten (beides
nachgemessen; die App schreibt nie doppelte Schlüssel, nur eine von Hand
bearbeitete Datei hat welche). Die Fälle `doppelt-*` unten halten genau das
fest — schlägt einer aus, hat sich ein Leser geändert, und die dokumentierte
Regel (README, CHANGELOG 1.4.2) stimmt nicht mehr. Kanonisch äquivalente Schlüssel
(é gegen e + U+0301) lesen beide seit v42 als einen (NFC); der Erzeuger baut sie.

**Ein gewollt verschiedener Wortlaut** (seit Q5.9, E1794): Die Meldung zu einer
Datei aus einer neueren Fassung endet in der App mit „bitte die App
aktualisieren.“, in der Web App mit „bitte die neueste Web App öffnen.“ Nur
genau dieses Paar gilt als gleich; jede andere Abweichung der Zeile schlägt
weiter aus.

Aufruf:  python3 abzug_pruefen.py [--anzahl 1500] [--saat 7] [--zeigen 12]
Braucht `swiftc` (Xcode Command Line Tools) und `jsc`. Ergebnis: Exit 0/1.
"""

import argparse
import datetime
import glob
import json
import os
import random
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import pruefhilfen

HIER = Path(__file__).resolve().parent
HTML = HIER / "unterrichtsplanung-ansicht.html"
# …/Web-App/vNN → …/macOS-App/vNN/Quellen/Unterrichtsplanung/Modell
MODELL = HIER.parent.parent / "macOS-App" / HIER.name / "Quellen" / "Unterrichtsplanung" / "Modell"
JSC = Path("/System/Library/Frameworks/JavaScriptCore.framework/Versions/A/Helpers/jsc")

GELUNGEN = "Beide Dateileser lesen alle erzeugten Faelle gleich."

# ── Der Erzeuger ──────────────────────────────────────────────────────

BOM, NEL, LS, NBSP, VOLL3 = "\ufeff", "\u0085", "\u2028", "\u00a0", "\uff13"
SONDER = ["", " ", "\t", "\n", NEL, LS, BOM, NBSP, "  a  ", BOM + "Mathe", "Mathe" + BOM,
          "a" + BOM + "b", "Mathe", "\tk1 ", "k1\n", "x" * 600, "Ü", "ß",
          "constructor", "__proto__", "a – b", "AG – Schul-Imkerei", "5a",
          NEL + "Mathe" + LS, "\U0001F600" * 3, "e\u0301" * 4,
          # Steuer- und Bidi-Zeichen, NFC gegen NFD.
          "a\u0000b", "\u001b[31mrot", "links\u202eRTL", "\u2066a\u2069", "\u007f",
          "e\u0301", "\u00e9", "\r\n", "\ta\tb"]
KENNUNGEN = ["k1", "k2", "k3", "k1\n", "\tk1 ", "", None, 7, "x" * 64, "x" * 65,
             "-k1", "k 1", "K_1.a:b", "kä", "__proto__", BOM + "k1", BOM + BOM + "k1", "k1\u0000",
             " k1", "k1 ", 1e16, True]
# Zahl, Wahrheitswert, Objekt in einem Textfeld: Texte sind Zeichenketten —
# alles andere gilt in beiden Lesern als leer (1e16 und 1e-7 schrieben sie verschieden).
NICHTTEXTE = [1e16, 1e-7, 12345678901234567890, 0, -1, 1.5, True, False, None, 7, {}, [], "3"]
ZAHLEN = [0, 1, 2, 3, 4, 5, 6, 7, -1, 1.9, 4.99, 5.0, "3", " 2", "2 ", "+1", "-1", "1e2",
          "1-2", "x", "", None, True, False, 1e15, 1e16, 2 ** 63, -(2 ** 63) - 1, 3.5,
          BOM + "3", VOLL3, "\n3", "5\n", " 3", 0.9999, -0.5]
DATEN = ["2026-08-10", "2026-08-12", "2026-08-15", "2026-08-16", "2026-02-29", "2024-02-29",
         "2026-13-01", "2026-8-1", "", None, 5, "1899-12-31", "1900-01-01", "2999-12-31",
         "3000-01-01", "2026-08-10T00:00", " 2026-08-10", "2026-08-32", "0000-01-01",
         "2027-01-01", BOM + "2026-08-10", "2026-08-10\n"]
FARBEN = [0, 1, 5, 23, 24, -1, 2.5, "3", True, None, "", 1e15, 12, 23.0]
TOENE = ["blau-mittel", "rot-hell", "gruen-dunkel", "lila", "", None, 3, "BLAU-MITTEL",
         "orange-dunkel", BOM + "blau-mittel"]


# Der eigene Strom der Leistungsdokumentation (E772) und ihre Werte: Pfade beiderseits der Grenzen 500
# (MAX_NAMENSLAENGE) und 1024 (MAX_PFADLAENGE), Steuerzeichen, Nichttexte.
# Schon bei der Anlage gesät — wie mit der Vorgabe-Saat 7; `saeen` sät beide Ströme für jede andere (Z-AX6-03).
LEISTUNG = random.Random("leistungsdokumentation-7")
LEISTUNGSDOKUMENTATIONEN = ["/a/noten.numbers", "rel/n.pdf", "", "~/x", "file:///a/b", "p" * 700, "p" * 1300,
                            BOM + "Noten.numbers", "Noten" + chr(0x202E) + "5a.numbers", 7, None, True, {}]


# Der eigene Strom der Zeilenart (E818), wie der der Leistungsdokumentation: schon bei der Anlage gesät, letzter Schlüssel.
# Die vier Arten der Datei und was beide Leser als Unterricht lesen müssen: andere Schreibung, Leerraum, ein U+FEFF am
# Ende, Nichttexte. Ein führendes U+FEFF verschlucken beide wie in jedem Text und lesen „Weiteres“ — die Web App seit
# E823 auch vor der Art (gefunden mit E818: 10 von 1500 Fällen lasen dort „Unterricht“).
ZEILENART = random.Random("zeilenart-7")
ZEILENARTEN = ["unterricht", "klassenleitung", "weiteres", "vertretungen", "", "Klassenleitung", " weiteres",
               "Vertretungen ", BOM + "weiteres", "vertretungen" + BOM, 7, None, True, {}, ["weiteres"]]


# Der Stundenplan (3.0.0, BU2, B4): ebenso aus einem eigenen Strom und als letzter Schlüssel der Planung. Uhrzeiten in
# jeder Form, Tage und Stunden außerhalb, unbekannte Zeilen, doppelte Einträge und Pläne, Werte über den Grenzen.
STUNDENPLAN = random.Random("stundenplan-7")
UHRZEITEN = ["07:45", "08:30", "08:35", "09:20", "14:15", "00:00", "23:59", "24:00", "12:60", "25:99", "7:45", "07.45",
             " 07:45", "07:45 ", "07:45\n", "", None, 745, True, BOM + "07:45", "07:45" + BOM, "\uff10\uff17:45", "0745", {}]
WECHSEL = [{"regel": "fortlaufend", "ersteAWoche": "2026-08-10"}, {"regel": "fortlaufend", "ersteAWoche": "2026-08-15"},
           {"regel": "fortlaufend"}, {"regel": "fortlaufend", "ersteAWoche": 7}, {"regel": "kalenderwoche"},
           {"regel": "kalenderwoche", "aWoche": "gerade"}, {"regel": "schulwoche", "aWoche": "ungerade"},
           {"regel": "schulwoche", "aWoche": "Gerade"}, {"regel": BOM + "schulwoche", "aWoche": BOM + "gerade"},
           {"regel": "Fortlaufend"}, {"regel": 3}, {}, "fortlaufend", None, []]


def saeen(saat):
    """Die Ströme aus der Saat — der globale wie bisher, die der Leistungsdokumentation und der Zeilenart daneben."""
    random.seed(saat)
    LEISTUNG.seed("leistungsdokumentation-%d" % saat)
    ZEILENART.seed("zeilenart-%d" % saat)
    STUNDENPLAN.seed("stundenplan-%d" % saat)


def wahl(liste):
    return random.choice(liste)


def text():
    r = random.random()
    if r < 0.08:
        return wahl(NICHTTEXTE)
    return wahl(SONDER) if r < 0.4 else wahl(["Titel", "5a", "Bio", "Info", "K6a"])


def klasse(i):
    k = {"id": wahl(KENNUNGEN + ["k%d" % i])
         if random.random() < 0.5 else "k%d" % i,
         "name": text(), "fach": text()}
    if random.random() < 0.7:
        k["farbe"] = wahl(FARBEN)
    if random.random() < 0.5:
        k["farbeManuell"] = wahl([True, False, 0, 1, "", "ja", None, BOM])
    if random.random() < 0.5:
        k["notiz"] = text()
    if random.random() < 0.4:
        k["verwaltung"] = wahl(["/a/b.numbers", "rel/x.pdf", "p" * 1300, "", "~/x", "file:///a/b"])
    if random.random() < 0.4:
        k["curriculum"] = wahl(["/a/b.pdf", "../x.pdf", ""])
    r = random.random()
    if r < 0.6:
        k["unterrichtstage"] = [wahl(ZAHLEN) for _ in range(random.randint(0, 8))]
    elif r < 0.75:
        k["unterrichtstage"] = wahl(["Mo", 3, None, True, {}, {"0": 1}, "", "1,2"])
    # E662, E772 (v86, AX6): die Leistungsdokumentation aus einem eigenen Strom und als letzter Schlüssel — der
    # globale Strom bleibt, wie er war: Ohne diesen Schlüssel sind die Fälle Byte für Byte die bisherigen.
    if LEISTUNG.random() < 0.4:
        k["leistungsdokumentation"] = LEISTUNG.choice(LEISTUNGSDOKUMENTATIONEN)
    # E818 (v86, R2-B1): die Zeilenart, ebenso aus einem eigenen Strom und als letzter Schlüssel.
    if ZEILENART.random() < 0.5:
        k["art"] = ZEILENART.choice(ZEILENARTEN)
    return k


def eintrag(i, ids, wochen):
    e = {"id": wahl(["e1", "e1", "e2", "", None, "e%d" % i, "e1 ", "e1\n", "e 1", "-e1",
                     "x" * 65, "e\u00e4"])
         if random.random() < 0.4 else "e%d" % i,
         "klasseId": wahl(ids + ["k9", "", None, "k1 ", " k1", BOM + BOM + "k1", 7, True]),
         "woche": wahl([0, 1, wochen - 1, wochen, -1, "2", 1.5, None, "x", True, BOM + "1"])}
    if random.random() < 0.8:
        e["titel"] = text()
    if random.random() < 0.5:
        e["text"] = wahl(["Text", "", "t" * 25000, None, 3])
    if random.random() < 0.3:
        e["beschreibung"] = wahl(["Alt", "b" * 25000])
    if random.random() < 0.5:
        e["erledigt"] = wahl([True, False, 0, 1, "", "ja", None, BOM])
    if random.random() < 0.5:
        e["pruefung"] = wahl([True, False, 0, "x", BOM])
    if random.random() < 0.5:
        e["pruefungstag"] = wahl(DATEN)
    if random.random() < 0.6:
        e["datum"] = wahl(DATEN)
    if random.random() < 0.4:
        e["dringend"] = wahl([True, False, "", 0, 2])
    # Korrektur: nie neben einer Prüfung — trägt eine Datei beides, gilt die Prüfung.
    if random.random() < 0.4:
        e["korrektur"] = wahl([True, False, "", 0, 2, "x", BOM, None])
    # Vorbereitung (v93, E1075): Prüfung und Korrektur gehen vor — am Rohwert.
    if random.random() < 0.4:
        e["vorbereitung"] = wahl([True, False, "", 0, 2, "x", BOM, None])
    # Unbekannte Angaben (v93, E1079) — auch Namen, die in JavaScript am Prototyp hängen.
    if random.random() < 0.15:
        e[wahl(["zukunft", "farbe", "__proto__", "constructor", "toString", "Titel"])] = wahl([True, 1, "x", None, {}])
    if random.random() < 0.4:
        e["kommentar"] = wahl(["Kommentar", "", "k" * 25000, None, 1e-7, False])
    if random.random() < 0.3:
        # Dazu die Grenzen der Form (F-14, Z-BK4b-04): BOM davor, Zeilenende danach, Ziffern in voller Breite.
        e["statusGeaendert"] = wahl(["2026-08-10T10:00:00.000Z", "", "x", 5, BOM + "2026-08-10T10:00:00.000Z",
                                     "2026-08-10T10:00:00.000Z\n", "\uff12\uff10\uff12\uff16-08-10T10:00:00.000Z"])
    if random.random() < 0.4:
        e["hausaufgabe"] = wahl([True, False, 0, 1, "", "x", BOM, None])
    if random.random() < 0.4:
        e["hausaufgabenText"] = wahl(["S. 42", "", "h" * 600, BOM + "S. 1", None, 3, "a\nb", "x\u0007y"])
    # Ob es ein Termin ist und wann er beginnt, liest seit 3.0.0 auch die Web App.
    if random.random() < 0.3:
        e["termin"] = wahl(["m-1", "m-2", "m-3", "m-1", "", "x y", None, 3, BOM + "m-4"])
    if random.random() < 0.3:
        e["terminzeit"] = wahl(UHRZEITEN)
    if random.random() < 0.3:
        e["materialien"] = [wahl([{"titel": text(),
                                   "pfad": wahl(["/" + "p" * 1100, "x\u0007y.pdf", "a/b.pdf", "/abs/c.key", "", "../d", "~/e",
                                                 "file:///f/g", "p" * 1100])},
                                  {"pfad": "x.pdf"}, {}, "kaputt", None])
                            for _ in range(random.randint(0, 4))]
    return e


def stundenplan(ids):
    """Ein Stundenplan zu den Zeilen `ids`, meist brauchbar, oft an einer Stelle krumm."""
    r = STUNDENPLAN
    if r.random() < 0.1:
        return r.choice(["x", None, 3, [], {}, {"plaene": "x"}, {"plaene": []}, {"stunden": {}, "plaene": [{}]}])

    def uhr():
        return r.choice(UHRZEITEN[:7]) if r.random() < 0.85 else r.choice(UHRZEITEN)

    def eintrag_im_plan():
        if r.random() < 0.05:
            return r.choice(["x", None, 3, {}, []])
        e = {"klasseId": r.choice(ids) if ids and r.random() < 0.85 else r.choice(KENNUNGEN + ["k9"]),
             "tag": r.randint(1, 5) if r.random() < 0.85 else r.choice(ZAHLEN)}
        art = r.random()
        if art < 0.5:
            e["stunde"] = r.randint(1, 6) if r.random() < 0.85 else r.choice(ZAHLEN)
        if art > 0.4 and art < 0.85:
            e["beginn"], e["ende"] = uhr(), uhr()
        if r.random() < 0.4:
            e["woche"] = r.choice(["a", "b", "a", "b", "A", "", None, 1, BOM + "a", "a "])
        if r.random() < 0.6:
            e["raum"] = r.choice(["204", "Halle 2", "", "r" * 41, "e\u0301" * 41, " 12 ", "2\u000704", 204, None, BOM + "R1"])
        return e

    s = {"plaene": []}
    if r.random() < 0.7:
        s["stunden"] = [{"beginn": uhr(), "ende": uhr()} if r.random() < 0.95 else r.choice(["x", None, {}, {"beginn": "07:45"}])
                        for _ in range(r.choice([0, 1, 3, 6, 6, 8, 16, 17, 20]))]
    if r.random() < 0.6:
        s["wechsel"] = r.choice(WECHSEL)
    for nummer in range(r.choice([1, 1, 1, 2, 2, 3, 13])):
        p = {"eintraege": [eintrag_im_plan() for _ in range(r.choice([0, 1, 3, 8, 8, 20]))]}
        # Ein Plan über der Grenze: 320 freie Zeiten, alle verschieden.
        if ids and r.random() < 0.02:
            p["eintraege"] += [{"klasseId": ids[0], "tag": 1 + k % 5, "beginn": "%02d:%02d" % (k // 60, k % 60),
                                "ende": "12:00"} for k in range(320)]
        if nummer or r.random() < 0.3:
            p["ab"] = r.choice(DATEN) if r.random() < 0.4 else "2026-%02d-%02d" % (r.randint(8, 12), r.randint(1, 28))
        # Einträge, die keine Liste sind, und ein „gilt ab“ als Zahl (R-BU2-02).
        if r.random() < 0.04:
            p["eintraege"] = r.choice(["x", 3, {}, None])
        if r.random() < 0.04:
            p["ab"] = r.choice([20270201, True, None, ""])
        s["plaene"].append(p if r.random() < 0.95 else r.choice(["x", None, 3]))
    return s


def planung(i):
    wochen = wahl([4, 8, 52, 53, 0, -3, "6", None, 1, 1.9, BOM + "6"])
    klassen = [klasse(j) for j in range(random.randint(0, 6))]
    ids = [k["id"] for k in klassen if isinstance(k.get("id"), str)]
    w_int = wochen if isinstance(wochen, int) and wochen > 0 else 52
    p = {"typ": wahl(["unterrichtsplanung"] * 8 + ["", "fremd"]),
         "version": wahl([2, 1, 0, "2", None, 3, 1e15, BOM + "2"]),
         "titel": text(), "start": wahl(DATEN), "wochen": wochen,
         "klassen": klassen if random.random() < 0.9 else "kaputt",
         "eintraege": [eintrag(j, ids, w_int) for j in range(random.randint(0, 8))]}
    if random.random() < 0.5:
        p["ersterSchultag"] = wahl(DATEN)
    if random.random() < 0.5:
        p["basis"] = wahl(["/Users/x/U", "", "p" * 1300, None, "rel"])
    if random.random() < 0.3:
        p["basisordner"] = wahl(["/alt", "q" * 1300])
    if random.random() < 0.5:
        p["frei"] = [wahl(DATEN) for _ in range(random.randint(0, 5))]
    if random.random() < 0.5:
        p["ferien"] = [{"id": wahl(["f1", "f1", "", None, "f 1", "x" * 65]), "name": text(),
                        "von": wahl(DATEN), "bis": wahl(DATEN)}
                       for _ in range(random.randint(0, 3))]
    if random.random() < 0.5:
        p["sperrzeiten"] = [{"id": wahl(["s1", "s1", "", "-s1", 3]), "name": text(),
                             "von": wahl(DATEN), "bis": wahl(DATEN),
                             "kurse": ([wahl(ids + ["k9", 3, None])
                                        for _ in range(random.randint(0, 3))]
                                       if ids else wahl([[], "x"]))}
                            for _ in range(random.randint(0, 3))]
    if random.random() < 0.6:
        p["fachfarben"] = {wahl(SONDER + ["mathe", "Mathe", "bio", "\u00e9", "e\u0301",
                                          "\u00c9", "E\u0301"]): wahl(TOENE)
                           for _ in range(random.randint(0, 5))}
    if random.random() < 0.4:
        p["zellenfrei"] = [wahl([{"klasseId": wahl(ids + ["k9", "", " k1", 7]), "woche": wahl(DATEN)}, "x", {}])
                           for _ in range(random.randint(0, 4))]
    if STUNDENPLAN.random() < 0.6:
        p["stundenplan"] = stundenplan(ids)
    return p


def stundenplanfall(i):
    """Heiler Rahmen, immer ein Stundenplan: Von den Fällen aus `planung` liest sich nur etwa jeder zehnte, meist scheitert er
    schon am Kopf, und für den Stundenplan bliebe wenig übrig."""
    r = STUNDENPLAN
    klassen = [{"id": "k%d" % j, "name": "K%d" % j, "fach": "", "farbe": j,
                "unterrichtstage": r.choice([[], [1, 3], [5, 2], [1, 2, 3, 4, 5]])} for j in range(1, r.randint(2, 5))]
    fall = {"typ": "unterrichtsplanung", "version": 2, "titel": "Fall %d" % i, "start": "2026-08-10", "wochen": 40,
            "klassen": klassen, "eintraege": [], "stundenplan": stundenplan([k["id"] for k in klassen])}
    # Danach richten sich die Schulwochen (B9): Ferien verschiedener Länge und in jedem zweiten Fall ein erster Schultag.
    beginn = datetime.date(2026, 8, 10)
    fall["ferien"] = []
    for nummer in range(r.randint(0, 3)):
        von = beginn + datetime.timedelta(days=r.randint(0, 270))
        fall["ferien"].append({"id": "f%d" % nummer, "name": "Ferien %d" % nummer, "von": von.isoformat(),
                               "bis": (von + datetime.timedelta(days=r.choice([0, 4, 11, 13, 18, 20]))).isoformat()})
    if r.random() < 0.5:
        fall["ersterSchultag"] = (beginn + datetime.timedelta(days=r.randint(0, 40))).isoformat()
    return fall


# ── Der Abzug in Swift ────────────────────────────────────────────────

MAIN_SWIFT = r'''
import Foundation

/// Stellvertreter für Gestaltung/Bausteine.swift — das Modell nennt nur die
/// Symbolnamen der Kursdateien.
enum Zeichen {
    static let kursdatei = ""
    static let kursdateiGesetzt = ""
    static let curriculum = ""
    static let curriculumGesetzt = ""
    static let leistungsdokumentation = ""
    static let leistungsdokumentationGesetzt = ""
}

func esc(_ s: String) -> String {
    var aus = ""
    for scalar in s.unicodeScalars {
        if scalar.value < 32 || scalar.value > 126 || scalar == "|" || scalar == ";" {
            aus += String(format: "\\u%04X", scalar.value)
        } else {
            aus.unicodeScalars.append(scalar)
        }
    }
    return aus
}

let erzeugt = try! NSRegularExpression(pattern: "^[kefs]-[0-9a-z]+-[0-9a-z]{5}$")
func norm(_ id: String) -> String {
    erzeugt.firstMatch(in: id, range: NSRange(id.startIndex..., in: id)) != nil ? "<neu>" : esc(id)
}

func abzug(_ daten: Data) -> [String] {
    var zeilen: [String] = []
    let planung: Planung
    let bilanz: Planungsdatei.Verlustbilanz
    do {
        (planung, bilanz) = try Planungsdatei.lesenMitBilanz(daten)
    } catch {
        return ["FEHLER=" + esc((error as? Planungsfehler)?.text ?? "\(error)")]
    }
    zeilen.append("kopf=\(esc(planung.titel))|\(planung.start.iso)|\(planung.wochen)|"
                  + "\(esc(planung.basis))|\(planung.ersterSchultag?.iso ?? "")")
    zeilen.append("frei=" + planung.frei.map(\.iso).sorted().joined(separator: ","))
    for f in planung.ferien {
        zeilen.append("ferien=\(norm(f.id))|\(esc(f.name))|\(f.von.iso)|\(f.bis.iso)")
    }
    for s in planung.sperrzeiten {
        zeilen.append("sperre=\(norm(s.id))|\(esc(s.name))|\(s.von.iso)|\(s.bis.iso)|"
                      + s.kurse.map(norm).joined(separator: ","))
    }
    let farben = planung.fachfarben.map { (esc($0.key), esc($0.value)) }.sorted { $0.0 < $1.0 }
    zeilen.append("fachfarben=" + farben.map { "\($0.0)=\($0.1)" }.joined(separator: ";"))
    for k in planung.klassen {
        zeilen.append("klasse=\(norm(k.id))|\(esc(k.name))|\(esc(k.fach))|\(esc(k.notiz))|"
                      + "\(k.farbe)|\(k.farbeManuell)|\(esc(k.verwaltung))|\(esc(k.curriculum))|"
                      + "\(esc(k.leistungsdokumentation))|\(k.art.rawValue)|"
                      + planung.unterrichtstage(klasse: k.id).gespeichert.map(String.init).joined(separator: ","))
    }
    let plan = planung.stundenplan
    zeilen.append("stunden=" + plan.stunden.map { "\($0.beginn.text)-\($0.ende.text)" }.joined(separator: ","))
    switch plan.wechsel {
    case .keiner: zeilen.append("wechsel=")
    case .fortlaufend(let woche): zeilen.append("wechsel=fortlaufend|\(woche.iso)")
    case .kalenderwoche(let ungerade): zeilen.append("wechsel=kalenderwoche|\(ungerade)")
    case .schulwoche(let ungerade): zeilen.append("wechsel=schulwoche|\(ungerade)")
    }
    for p in plan.plaene {
        var teile: [String] = []
        for e in p.eintraege {
            let lage: String = switch e.lage {
            case .stunde(let nummer): "\(nummer)"
            case .zeit(let beginn, let ende): "\(beginn.text)-\(ende.text)"
            case .ohneUhrzeit: "ohne"
            }
            teile.append("\(norm(e.klasseId))|\(e.tag.rawValue)|\(lage)|\(e.woche.rawValue)|\(esc(e.raum))")
        }
        zeilen.append("plan=\(p.ab?.iso ?? "")|" + teile.joined(separator: ";"))
    }
    // Die Tage je Zeile in jeder Woche: Welcher Plan gilt und ob A- oder B-Woche ist, rechnen beide Seiten.
    for woche in planung.wochenListe {
        zeilen.append("woche=\(woche.montag.iso)|" + planung.klassen.map { k in
            planung.unterrichtstage(klasse: k.id, inWocheVon: woche.montag).gespeichert.map(String.init).joined(separator: ",")
        }.joined(separator: ";"))
    }
    let zellen = planung.zellenfrei.map { "\(norm($0.klasseId))|\($0.woche.iso)" }.sorted()
    zeilen.append("zellenfrei=" + zellen.joined(separator: ";"))
    for e in planung.eintraege {
        let material = e.materialien.map { "\(esc($0.titel))>\(esc($0.pfad))" }.joined(separator: ",")
        zeilen.append("eintrag=\(norm(e.id))|\(norm(e.klasseId))|\(e.woche)|\(esc(e.titel))|"
                      + "\(esc(e.text))|\(e.erledigt)|\(e.pruefung)|\(e.pruefungstag?.iso ?? "")|"
                      + "\(e.datum?.iso ?? "")|\(e.wochentag?.rawValue ?? 0)|\(e.dringend)|\(e.korrektur)|\(e.vorbereitung)|"
                      + "\(esc(e.kommentar))|\(esc(e.statusGeaendert))|"
                      + "\(e.hausaufgabe)|\(esc(e.hausaufgabenText))|\(e.istTermin)|\(e.terminzeit)|\(material)")
    }
    let teile = bilanz.verworfenes + bilanz.hinweise
    zeilen.append("bilanz=" + (teile.isEmpty ? "" : esc("Übergangen: " + teile.joined(separator: ", ") + ".")))
    zeilen.append("unbekannt=\(bilanz.unbekannteAngaben)")
    return zeilen
}

for pfad in CommandLine.arguments.dropFirst() {
    print("### " + (pfad as NSString).lastPathComponent)
    guard let daten = FileManager.default.contents(atPath: pfad) else {
        print("FEHLER=unlesbar")
        continue
    }
    for zeile in abzug(daten) { print(zeile) }
}
'''

# ── Der Abzug in JavaScript ───────────────────────────────────────────

JS_ABZUG = r'''
const ERZEUGT = /^[kefs]-[0-9a-z]+-[0-9a-z]{5}$/;
function esc(s) {
  let aus = "";
  for (const ch of String(s)) {
    const c = ch.codePointAt(0);
    aus += (c < 32 || c > 126 || ch === "|" || ch === ";")
      ? "\\u" + c.toString(16).toUpperCase().padStart(4, "0") : ch;
  }
  return aus;
}
function norm(id) { return ERZEUGT.test(id) ? "<neu>" : esc(id); }
function abzug(text) {
  const z = [];
  let p;
  // Aus dem Rohtext, wie `dateiLesen`: So kommen auch doppelte Schlüssel an.
  let roh;
  try { roh = JSON.parse(text); }
  catch { return ["FEHLER=" + esc("Die Datei ist kein lesbares JSON.")]; }
  try { p = planungPruefen(roh); }
  catch (e) { return ["FEHLER=" + esc(e && (e.nachricht ?? e.message) || e)]; }
  z.push(`kopf=${esc(p.titel)}|${p.startISO}|${p.wochen}|${esc(p.basis)}|${p.ersterSchultagISO}`);
  z.push("frei=" + [...p.frei].sort().join(","));
  for (const f of p.ferien) z.push(`ferien=${norm(f.id)}|${esc(f.name)}|${f.von}|${f.bis}`);
  for (const s of p.sperrzeiten) z.push(`sperre=${norm(s.id)}|${esc(s.name)}|${s.von}|${s.bis}|` + s.kurse.map(norm).join(","));
  const farben = Object.keys(p.fachfarben).map((k) => [esc(k), esc(p.fachfarben[k])]).sort((a, b) => a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0);
  z.push("fachfarben=" + farben.map(([k, v]) => `${k}=${v}`).join(";"));
  for (const k of p.klassen) {
    z.push(`klasse=${norm(k.id)}|${esc(k.name)}|${esc(k.fach)}|${esc(k.notiz)}|${k.farbe}|${k.farbeManuell}|${esc(k.verwaltung)}|${esc(k.curriculum)}|${esc(k.leistungsdokumentation)}|${k.art}|` + k.unterrichtstage.join(","));
  }
  const plan = p.stundenplan;
  z.push("stunden=" + plan.stunden.map((s) => `${s.beginn}-${s.ende}`).join(","));
  z.push("wechsel=" + (plan.wechsel.regel === "" ? "" : plan.wechsel.regel === "fortlaufend"
    ? `fortlaufend|${plan.wechsel.ersteAWoche}` : `${plan.wechsel.regel}|${plan.wechsel.aUngerade}`));
  for (const einer of plan.plaene) {
    z.push(`plan=${einer.abISO}|` + einer.eintraege.map((e) => [norm(e.klasseId), e.tag,
      e.stunde > 0 ? e.stunde : e.beginn !== "" ? `${e.beginn}-${e.ende}` : "ohne", e.woche, esc(e.raum)].join("|")).join(";"));
  }
  const wochen = wochenListe(p.startISO, p.wochen);
  const nummern = schulwochen(p, wochen, wochen.map((w) => lage(p, w)));
  wochen.forEach((w, i) => z.push(`woche=${w.montagISO}|`
    + p.klassen.map((k) => unterrichtstageDerWoche(plan, k.id, w.montag, nummern[i]).join(",")).join(";")));
  z.push("zellenfrei=" + p.zellenfrei.map((x) => `${norm(x.klasseId)}|${x.woche}`).sort().join(";"));
  for (const e of p.eintraege) {
    const material = e.materialien.map((m) => `${esc(m.titel)}>${esc(m.pfad)}`).join(",");
    const tag = e.datumISO ? (wochentagISO(tagAusISO(e.datumISO)) ?? 0) : 0;
    z.push(`eintrag=${norm(e.id)}|${norm(e.klasseId)}|${e.woche}|${esc(e.titel)}|${esc(e.text)}|${e.erledigt}|${e.pruefung}|${e.pruefungstagISO}|${e.datumISO}|${tag}|${e.dringend}|${e.korrektur}|${e.vorbereitung}|${esc(e.kommentar)}|${esc(e.statusGeaendert)}|${e.hausaufgabe}|${esc(e.hausaufgabenText)}|${e.istTermin}|${e.terminzeit}|${material}`);
  }
  z.push("bilanz=" + esc(p.uebergangen));
  z.push("unbekannt=" + p.unbekannteAngaben);
  return z;
}
const AUS = [];
for (const [name, text] of ALLE) { AUS.push("### " + name); AUS.push(...abzug(text)); }
print(AUS.join("\n"));
'''


# ── Doppelte Schlüssel: die dokumentierte Abweichung ─────────────────
# Rohtexte, die kein Wörterbuch hergibt. Erwartet: Die App liest den ERSTEN
# Wert, die Web App den LETZTEN. (Name, Rohtext, Zeile der App, Zeile der Web App)
DOPPELT = [
    ("doppelt-titel",
     '{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,'
     '"titel":"Erster","titel":"Letzter","klassen":[],"eintraege":[]}',
     "kopf=Erster|2026-08-10|4||", "kopf=Letzter|2026-08-10|4||"),
    ("doppelt-eintraege",
     '{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,'
     '"klassen":[{"id":"k1","name":"5a"}],'
     '"eintraege":[{"id":"e1","klasseId":"k1","woche":0,"titel":"A"}],'
     '"eintraege":[{"id":"e2","klasseId":"k1","woche":1,"titel":"B"}]}',
     # Mit der Spalte der Vorbereitung (v93): dringend|korrektur|vorbereitung.
     "eintrag=e1|k1|0|A||false|false|||0|false|false|false|||",
     "eintrag=e2|k1|1|B||false|false|||0|false|false|false|||"),
    ("doppelt-version",
     '{"typ":"unterrichtsplanung","version":2,"version":3,"klassen":[],"eintraege":[]}',
     "kopf=Unterrichtsplanung|", "FEHLER=Die Datei stammt aus einer neueren Fassung (3)"),
]


# ── Gewollt verschiedener Schluss (Q5.9, E1794) ─────────────────────
# In der Form des Abzugs (esc: Zeichen ab U+0080 als \\uXXXX).
NEUERE_FASSUNG = "FEHLER=Die Datei stammt aus einer neueren Fassung ("
SCHLUSS_APP = " und bleibt unangetastet \\u2014 bitte die App aktualisieren."
SCHLUSS_WEB = " und bleibt unangetastet \\u2014 bitte die neueste Web App \\u00F6ffnen."


def schlussAngleichen(faelle: dict) -> int:
    """Setzt in den Zeilen der Web App den Schluss der App ein — nur in der Meldung zu einer neueren Fassung und
    nur bei genau diesem Schluss. Gibt die Zahl der angeglichenen Zeilen zurück."""
    zahl = 0
    for name, zeilen in faelle.items():
        for i, z in enumerate(zeilen):
            if z.startswith(NEUERE_FASSUNG) and z.endswith(SCHLUSS_WEB):
                zeilen[i] = z[:-len(SCHLUSS_WEB)] + SCHLUSS_APP
                zahl += 1
    return zahl


def doppeltePruefen(app: dict, ansicht: dict) -> int:
    fehler = 0
    for name, _text, appZeile, ansichtZeile in DOPPELT:
        schluessel = name + ".json"
        sa, sb = app.get(schluessel, []), ansicht.get(schluessel, [])
        treffer_app = any(z.startswith(appZeile) for z in sa)
        treffer_ansicht = any(z.startswith(ansichtZeile) for z in sb)
        if treffer_app and treffer_ansicht:
            print(f"  dokumentiert  {name}: App liest den ersten, Web App den letzten Wert")
        else:
            fehler += 1
            print(f"  ABWEICHUNG {name}: erwartet App {appZeile!r} / Web App {ansichtZeile!r}")
            print(f"              App     : {sa[:3]}")
            print(f"              Web App : {sb[:3]}")
    return fehler


def zerlegen(text: str) -> dict:
    faelle, aktuell = {}, None
    for zeile in text.split("\n"):
        if zeile.startswith("### "):
            aktuell = zeile[4:]
            faelle[aktuell] = []
        elif aktuell is not None and zeile != "":
            faelle[aktuell].append(zeile)
    return faelle


def laufen(befehl: list, frist: int) -> subprocess.CompletedProcess:
    """Ein Kindprozess mit Frist in Sekunden — ein haengender Lauf haelt die Pruefung nicht ewig (B15)."""
    try:
        return subprocess.run(befehl, capture_output=True, text=True, timeout=frist)
    except subprocess.TimeoutExpired:
        raise SystemExit(f"{Path(befehl[0]).name} antwortete nicht binnen {frist} s — Pruefung abgebrochen")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--anzahl", type=int, default=1500)
    parser.add_argument("--saat", type=int, default=7)
    parser.add_argument("--zeigen", type=int, default=12)
    # Für die Gegenprobe gegen eine andere Fassung: Das Werkzeug muss einmal
    # ausgeschlagen haben, bevor ein grüner Lauf etwas belegt.
    parser.add_argument("--html", type=Path, default=HTML)
    parser.add_argument("--modell", type=Path, default=MODELL)
    args = parser.parse_args()
    html, modell = args.html, args.modell

    if not JSC.exists():
        print(f"jsc nicht gefunden: {JSC}")
        return 1
    if not modell.exists():
        print(f"Modell der App nicht gefunden: {modell}")
        return 1
    teil = pruefhilfen.abschnitt(pruefhilfen.skript(html), "const GRUNDFARBEN", "planungPruefen")

    saeen(args.saat)
    alle = [planung(i) for i in range(args.anzahl)] + [stundenplanfall(i) for i in range(args.anzahl // 5)]

    with tempfile.TemporaryDirectory() as ordner:
        ordner = Path(ordner)
        (ordner / "main.swift").write_text(MAIN_SWIFT, encoding="utf-8")
        quellen = sorted(glob.glob(str(modell / "*.swift")))
        print(f"  uebersetze {len(quellen)} Modell-Dateien mit swiftc …")
        bau = laufen(["swiftc", "-O", "-o", str(ordner / "abzug_swift"),
                      str(ordner / "main.swift")] + quellen, frist=600)
        if bau.returncode != 0:
            print("swiftc meldet einen Fehler:")
            print((bau.stdout + bau.stderr)[-3000:])
            return 1

        fallordner = ordner / "faelle"
        fallordner.mkdir()
        # Beide Leser bekommen denselben Rohtext — die Web App parst ihn selbst,
        # wie im Browser; nur so kommen doppelte Schlüssel überhaupt an.
        rohtexte = [("%04d.json" % i, json.dumps(p, ensure_ascii=False))
                    for i, p in enumerate(alle)]
        rohtexte += [(name + ".json", text) for name, text, _a, _b in DOPPELT]
        for name, text in rohtexte:
            (fallordner / name).write_text(text, encoding="utf-8")
        dateien = sorted(glob.glob(str(fallordner / "*.json")))
        sw = laufen([str(ordner / "abzug_swift")] + dateien, frist=300)
        if sw.returncode != 0:
            print("Das Swift-Programm meldet einen Fehler:")
            print((sw.stdout + sw.stderr)[-3000:])
            return 1

        # Als JSON-Text, nicht als Objektliteral: Ein Literal mit dem Schlüssel
        # "__proto__" setzt den Prototyp; JSON.parse legt eine eigene
        # Eigenschaft an — wie im Browser.
        probe = (teil + "\nconst ALLE = JSON.parse("
                 + json.dumps(json.dumps(rohtexte, ensure_ascii=False), ensure_ascii=False)
                 + ");\n" + JS_ABZUG)
        (ordner / "probe.js").write_text(probe, encoding="utf-8")
        js = laufen([str(JSC), str(ordner / "probe.js")], frist=300)
        if js.returncode != 0:
            print("jsc meldet einen Fehler:")
            print((js.stdout + js.stderr)[-3000:])
            return 1

    app, ansicht = zerlegen(sw.stdout), zerlegen(js.stdout)
    angeglichen = schlussAngleichen(ansicht)
    print(f"  dokumentiert  Schluss der Meldung zu einer neueren Fassung (E1794): {angeglichen} Zeilen der Web App")
    doppelt = doppeltePruefen(app, ansicht)
    doppeltNamen = {name + ".json" for name, _t, _a, _b in DOPPELT}
    abweichend = 0
    gezeigt = 0
    ursachen = {}
    for name in sorted(app):
        if name in doppeltNamen or app[name] == ansicht.get(name):
            continue
        abweichend += 1
        sa, sb = app[name], ansicht.get(name, [])
        erste = next(((x, y) for x, y in zip(sa, sb) if x != y),
                     (sa[len(sb):len(sb) + 1], sb[len(sa):len(sa) + 1]))
        schluessel = str(erste[0]).split("=", 1)[0]
        ursachen[schluessel] = ursachen.get(schluessel, 0) + 1
        if gezeigt < args.zeigen:
            gezeigt += 1
            print(f"  ABWEICHUNG {name}")
            print(f"              App     : {str(erste[0])[:160]}")
            print(f"              Web App : {str(erste[1])[:160]}")
    if abweichend:
        print(f"\n{abweichend} von {len(app) - len(doppeltNamen)} Faellen weichen ab (Saat {args.saat}).")
        print("Erste abweichende Zeile, nach Feld:")
        for k, v in sorted(ursachen.items(), key=lambda kv: -kv[1]):
            print(f"  {v:5d}  {k}")
        return 1
    if doppelt:
        print(f"\n{doppelt} Faelle mit doppelten Schluesseln lesen nicht wie dokumentiert.")
        return 1
    print(f"\n{GELUNGEN} ({len(app) - len(doppeltNamen)} Faelle, Saat {args.saat}; "
          f"{len(DOPPELT)} dokumentierte Faelle mit doppelten Schluesseln)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
