#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Dominik Kluge
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Gleicht den Dateileser der Web App (`planungPruefen`) gegen den der App ab
(macOS-App: Modell/Planungsdatei.swift, Prüfungen: DateiPruefungen.swift, dort
„Die Grenzen des Lesers gelten wie in der Web App“ — dieselben Fälle).

Beide Fassungen lesen dieselbe Datei. Eine Obergrenze, ein Ersatzwert oder eine
Wertumdeutung, die nur eine Seite kennt, lässt dieselbe Planung auf Mac und
iPad Verschiedenes bedeuten — der schwerste Fehler, den ein Zwillingsleser
machen kann. Die Funktionen werden per Klammerzählung aus
`unterrichtsplanung-ansicht.html` gezogen und mit `jsc` (JavaScriptCore, ohne
Node) laufen gelassen.

**Neue gemeinsame Regel = neuer Fall hier UND in DateiPruefungen.swift.**

**Was hier NICHT geht: Weblinks.** `jsc` ist die reine Sprachmaschine und kennt
kein `URL`; `linkPruefen` liefe dort in seinen Fangblock und wiese jede Adresse
ab — ein Linkfall waere hier gruen und sagte nichts. Solche Faelle gehoeren an
den echten Browser und nach `ModellPruefungen.swift` („Was der URL-Leser der
Browser abweist, weist auch die App ab“). Die Schranke unten haelt das fest.

Aufruf:  python3 leser_pruefen.py        (Ergebnis je Fall, Exit 0/1)
"""

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import pruefhilfen

HIER = Path(__file__).resolve().parent
HTML = HIER / "unterrichtsplanung-ansicht.html"
JSC = Path("/System/Library/Frameworks/JavaScriptCore.framework"
           "/Versions/A/Helpers/jsc")

GELUNGEN = "Alle Faelle deckungsgleich mit dem Dateileser der App."

LANGER_PFAD = "p" * (1024 + 200)
LANGER_NAME = "n" * (500 + 100)
LANGER_TEXT = "t" * (20000 + 5000)

GRUND = {"typ": "unterrichtsplanung", "version": 2, "start": "2026-08-10", "wochen": 4}

# Zeichen, an denen zwei Leser leicht auseinanderlaufen.
BOM = "\ufeff"      # verschluckt `JSONSerialization`, `JSON.parse` nicht
NEL = "\u0085"      # stutzt `CharacterSet.newlines`, `String.trim()` nicht


def mit(**felder):
    return {**GRUND, **felder}


def plan(ab, tag):
    """Ein Plan mit einem Eintrag ohne Uhrzeit — wie `plan` in StundenplanPruefungen.swift."""
    return {"ab": ab, "eintraege": [{"klasseId": "k1", "tag": tag}]}


# Zwei Zeilen, die erste mit Unterrichtstagen: Sie gelten nur, wo kein Stundenplan steht (3.0.0).
STUNDENPLANZEILEN = [{"id": "k1", "name": "K6a", "unterrichtstage": [1, 3]}, {"id": "k2", "name": "7b"}]


# (Name, Rohdaten, erwartete Werte). Die Namen der Werte stehen unten in
# `ABFRAGEN`; jeder ist ein Ausdruck über die gelesene Planung.
FAELLE = [
    ("Pfade messen an MAX_PFADLAENGE",
     mit(basis=LANGER_PFAD,
         klassen=[{"id": "k1", "name": "5a", "verwaltung": LANGER_PFAD}], eintraege=[]),
     {"basisLaenge": 1024, "verwaltungLaenge": 1024,
      "uebergangen": "Übergangen: 2 gekürzte Texte."}),

    ("Der alte Feldname basisordner wird nicht mehr gelesen",
     mit(basis="", basisordner=LANGER_PFAD, klassen=[], eintraege=[]),
     {"basis": "", "uebergangen": ""}),

    ("Namen messen an MAX_NAMENSLAENGE",
     mit(titel=LANGER_NAME, klassen=[{"id": "k1", "name": LANGER_NAME, "fach": LANGER_NAME}],
         eintraege=[]),
     {"titelLaenge": 500, "klassennameLaenge": 500, "fachLaenge": 500,
      "uebergangen": "Übergangen: 3 gekürzte Texte."}),

    ("Fachfarben ueber der Grenze fallen sortiert weg",
     mit(fachfarben={f"fach{i}": "blau-mittel" for i in range(500 + 100)},
         klassen=[], eintraege=[]),
     {"fachfarben": 500, "fachNullDa": True,
      "uebergangen": "Übergangen: 100 Fachfarben."}),

    ("Texte und Kommentare messen an MAX_TEXTLAENGE",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "T",
                     "text": LANGER_TEXT, "kommentar": LANGER_TEXT}]),
     {"textLaenge": 20000, "kommentarLaenge": 20000,
      "uebergangen": "Übergangen: 2 gekürzte Texte."}),

    ("Der alte Feldname beschreibung wird nicht mehr gelesen",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "T",
                     "text": "", "beschreibung": LANGER_TEXT}]),
     {"textLaenge": 0, "uebergangen": ""}),

    # Typ und Fassung werden geprüft, nicht geraten — Planungsdatei.pruefenMitBilanz.
    ("Ohne typ ist es keine Planung",
     {"version": 2, "klassen": [], "eintraege": []},
     {"fehler": "keine Unterrichtsplanung"}),
    ("Ein fremder typ wird benannt",
     mit(typ="fremd", klassen=[], eintraege=[]),
     {"fehler": "anderen Anwendung"}),
    ("Ohne Fassung: nicht mehr unterstuetzt",
     {"typ": "unterrichtsplanung", "klassen": [], "eintraege": []},
     # Der ganze Satz (W5a-8, der Zwilling Z2 in KorrekturPruefungen.swift; seit 2.9.7, E1703).
     {"fehler": "Die Datei stammt aus einer Fassung, die nicht mehr unterstützt wird. Bitte die Datei einmal mit einer "
                "früheren Fassung der App öffnen und sichern."}),
    ("Fassung 1: nicht mehr unterstuetzt",
     mit(version=1, klassen=[], eintraege=[]),
     {"fehler": "Fassung, die nicht mehr unterstützt wird"}),
    ("Fassung als Zeichenkette: keine Fassung",
     mit(version="2", klassen=[], eintraege=[]),
     {"fehler": "Fassung, die nicht mehr unterstützt wird"}),
    ("Fassung 3: neuer als diese Web App",
     mit(version=3, klassen=[], eintraege=[]),
     # Der ganze Satz (W5a-4). Seit Q5.9 (E1794) rät er zur neuesten Web App; der einstige Zwilling W4-29 in
     # DateiPruefungen.swift rät weiter zum Update der App.
     {"fehler": "Die Datei stammt aus einer neueren Fassung (3) und bleibt unangetastet — bitte die neueste Web App "
                "öffnen."}),
    ("Zahlen nur als Zahlen: Wochen als Zeichenkette fallen auf den Standard",
     mit(wochen="6", klassen=[{"id": "k1", "name": "5a", "unterrichtstage": ["3", 3]}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": "1", "titel": "T"}]),
     {"wochen": 52, "tageEins": [3], "eintraege": 0, "uebergangen": "Übergangen: 1 Vorhaben."}),

    ("Freie Tage und Zellen sind Mengen",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         frei=["2026-08-10", "2026-08-10", "krumm"],
         zellenfrei=[{"klasseId": "k1", "woche": "2026-08-10"} for _ in range(10)],
         eintraege=[]),
     {"frei": 1, "zellenfrei": 1, "uebergangen": "Übergangen: 1 freier Tag."}),

    ("Ende vor Beginn wird nicht gedreht",
     mit(klassen=[], eintraege=[],
         ferien=[{"id": "f1", "name": "F", "von": "2026-08-28", "bis": "2026-08-24"}],
         sperrzeiten=[{"id": "s1", "name": "S", "von": "2026-09-04", "bis": "2026-09-01"}]),
     {"ferienVon": "2026-08-28", "ferienBis": "2026-08-24",
      "sperreVon": "2026-09-04", "sperreBis": "2026-09-01"}),

    ("Ein fuehrendes U+FEFF verschluckt der Leser wie JSONSerialization",
     mit(titel=BOM + "Titel",
         klassen=[{"id": "k1", "name": BOM + "5a", "fach": BOM + "Mathe"}],
         eintraege=[]),
     {"titel": "Titel", "klassenname": "5a", "fach": "Mathe", "uebergangen": ""}),

    ("Nur das erste U+FEFF, und nur am Anfang",
     mit(titel="a" + BOM + "b", klassen=[], eintraege=[]),
     {"titel": "a" + BOM + "b"}),

    ("Kennungen werden ohne Zeilenumbrueche gestutzt — der Umbruch macht sie ungueltig",
     mit(klassen=[{"id": "k1\n", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "T"},
                    {"id": "e2", "klasseId": "k1\n", "woche": 0, "titel": "U"}]),
     # Nur der Verweis, der die ersetzte Kennung wortgleich nennt, folgt ihr.
     {"klassenIdErsetzt": True, "eintraege": 1, "verweiseZeilen": [0],
      "uebergangen": "\u00dcbergangen: 1 Vorhaben, 1 ersetzte Kennung."}),

    # Ein Verweis folgt einer ersetzten Kennung — genannt, wie die Datei sie bei
    # der Zeile nannte; eine doppelte bleibt bei der ersten Zeile —
    # DateiPruefungen.verweiseBeiderFassungen.
    ("Verweise folgen einer ersetzten Kennung, eine doppelte bleibt bei der ersten Zeile",
     mit(klassen=[{"id": "k 1", "name": "5a"}, {"id": "k2", "name": "5b"},
                  {"id": "k2", "name": "5c"}, {"id": " k4", "name": "5d"}],
         zellenfrei=[{"klasseId": "k 1", "woche": "2026-08-10"},
                     {"klasseId": "k2", "woche": "2026-08-10"}],
         sperrzeiten=[{"id": "s1", "name": "S", "von": "2026-08-17", "bis": "2026-08-18",
                       "kurse": ["k 1", "k2", " k4", "k 1"]}],
         eintraege=[{"id": "e1", "klasseId": "k 1", "woche": 0, "titel": "A"},
                    {"id": "e2", "klasseId": "k2", "woche": 0, "titel": "B"},
                    {"id": "e3", "klasseId": " k4", "woche": 0, "titel": "C"},
                    {"id": "e4", "klasseId": "k4", "woche": 0, "titel": "D"}]),
     {"klassen": 4, "eintraege": 4, "zellenfrei": 2, "verweiseZeilen": [0, 1, 3, 3],
      "zellenZeilen": [0, 1], "sperreKurse": [0, 1, 3],
      "uebergangen": "Übergangen: 2 ersetzte Kennungen."}),

    # Kennungen sind Struktur, Texte ohne Steuerzeichen, ein Nicht-Objekt in
    # klassen ist keine Zeile, NFC-gleiche Fachfarben-Schluessel sind einer —
    # DateiPruefungen.formatstrengeBeiderFassungen.
    ("Kennungen, Steuerzeichen und Nicht-Objekte wie in der App",
     mit(titel="Ti\u0000tel\u202e",
         fachfarben={"\u00e9": "blau-mittel", "e\u0301": "rot-hell"},
         ferien=[{"id": "f1", "name": "Herbst", "von": "2026-10-05", "bis": "2026-10-16"},
                 {"id": "f1", "name": "Weihnachten", "von": "2026-12-21", "bis": "2027-01-01"}],
         sperrzeiten=[{"id": "s1", "name": "A", "von": "2026-09-01", "bis": "2026-09-02"},
                      {"id": "s1", "name": "B", "von": "2026-09-03", "bis": "2026-09-04"},
                      {"id": "", "name": "C", "von": "2026-09-07", "bis": "2026-09-08"}],
         klassen=[{"id": "K_1.a:b", "name": "5a", "fach": "\u00e9"}, "kaputt",
                  {"id": "x" * 65, "name": "5b"}, {"id": "k 3", "name": "5c"},
                  {"id": "-k4", "name": "5d"}],
         eintraege=[{"id": "e1", "klasseId": "K_1.a:b", "woche": 0, "titel": "T",
                     "kommentar": "links\u2066rechts\u2069"}]),
     {"titel": "Titel", "kommentarEins": "linksrechts", "ferien": 2, "ferienEinsId": "f1",
      "ferienZweiErsetzt": True, "sperren": 3, "sperrenEindeutig": True, "klassen": 4,
      "klassenId": "K_1.a:b", "klassenRestErsetzt": True, "fachfarben": 1,
      "fachfarbeE": "rot-hell", "farbeEinsRot": True,
      "uebergangen": "Übergangen: 1 Zeile, 2 bereinigte Texte, 6 ersetzte Kennungen."}),

    ("Leerzeichen und Tabulator fallen an der Kennung weg",
     mit(klassen=[{"id": "\tk1 ", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "T"}]),
     {"klassenId": "k1", "eintraege": 1, "uebergangen": ""}),

    ("Der Fachschluessel stutzt U+0085, aber kein U+FEFF",
     mit(klassen=[{"id": "k1", "name": "5a", "fach": NEL + "Mathe"},
                  {"id": "k2", "name": "5b", "fach": "Mathe"},
                  {"id": "k3", "name": "5c", "fach": "Mathe" + BOM}],
         eintraege=[], fachfarben={"mathe": "blau-mittel"}),
     {"farbeEins": 5, "farbeZwei": 5, "farbeDreiAnders": True}),

    # Was keinen Tag Montag bis Freitag nennt, faellt still weg,
    # Dubletten fallen zusammen — DateiPruefungen.unterrichtstageBeiderFassungen.
    ("Unterrichtstage werden nachsichtig gelesen",
     mit(klassen=[{"id": "k1", "name": "5a",
                   "unterrichtstage": [5, "3", 3, 0, 6, 1.9, True, "x", None, -1, 1]},
                  {"id": "k2", "name": "5b", "unterrichtstage": "Mo"},
                  {"id": "k3", "name": "5c"}],
         eintraege=[]),
     {"tageEins": [1, 3, 5], "tageZwei": [], "tageDrei": [], "uebergangen": ""}),

    # Der Stundenplan (3.0.0, B3 und B4) — StundenplanPruefungen.swift, dieselben Rohdaten und Erwartungen.
    ("B3: ohne Stundenplan stehen die Unterrichtstage als „ohne Uhrzeit“ im Plan",
     mit(wochen=40, klassen=STUNDENPLANZEILEN),
     {"stundenplan": " / keine / :k1 1 ohne  ,k1 3 ohne  ", "tageEins": [1, 3], "tageZwei": [], "uebergangen": ""}),
    ("B4: unlesbare Uhrzeiten, Ende vor Beginn, unbekannte Zeile, Stunde außerhalb des Zeitrasters",
     mit(wochen=40, klassen=STUNDENPLANZEILEN, stundenplan={
         "stunden": [{"beginn": "07:45", "ende": "08:30"}, {"beginn": "09:20", "ende": "08:35"},
                     {"beginn": "25:99", "ende": "10:25"}, {"beginn": "10:30", "ende": "11:15"}],
         "wechsel": {"regel": "kalenderwoche", "aWoche": "gerade"},
         "plaene": [{"eintraege": [
             {"klasseId": "k1", "tag": 1, "stunde": 1, "raum": "204"},
             {"klasseId": "k1", "tag": 1, "stunde": 1, "raum": "205"},
             {"klasseId": "k1", "tag": 2, "stunde": 3},
             {"klasseId": "k1", "tag": 3, "beginn": "25:99", "ende": "08:30"},
             {"klasseId": "k1", "tag": 4, "beginn": 745, "ende": "08:30"},
             {"klasseId": "k2", "tag": 4, "beginn": "15:45", "ende": "14:15", "woche": "b"},
             {"klasseId": "k2", "tag": 4, "beginn": "7:45", "ende": "08:30", "woche": "c"},
             {"klasseId": "k9", "tag": 1, "stunde": 1}, {"klasseId": "k2", "tag": 6, "stunde": 1}, "x",
             {"klasseId": "k2", "tag": 5, "stunde": None}]}]}),
     {"stundenplan": "07:45-08:30,09:20-08:35 / kalenderwoche gerade / :k1 1 1  204,k1 2 ohne  ,"
                     "k1 3 ohne  ,k1 4 ohne  ,k2 4 15:45-14:15 b ,k2 4 ohne  ,k2 5 ohne  ",
      "tageEins": [1, 2, 3, 4], "tageZwei": [4, 5],
      "uebergangen": "Übergangen: 2 Stunden des Zeitrasters, 4 regelmäßig wiederkehrende Vorhaben, 4 Uhrzeiten, "
                     "1 Angabe zu A- und B-Wochen."}),
    ("B4: Einträge folgen einer ersetzten Kennung ihrer Zeile (R-G109-M05)",
     mit(wochen=40, klassen=[{"id": "k1", "name": "5c"}, {"id": "k!2", "name": "7b"}], stundenplan={"plaene": [{"eintraege": [
         {"klasseId": "k!2", "tag": 1}, {"klasseId": "k1", "tag": 2}, {"klasseId": "k!3", "tag": 3}]}]}),
     {"stundenplanZeilen": [1, 0], "uebergangen": "Übergangen: 1 regelmäßig wiederkehrendes Vorhaben, 1 ersetzte Kennung."}),

    ("B4: zwei Pläne mit demselben Tag, ein unlesbares „gilt ab“",
     mit(wochen=40, klassen=STUNDENPLANZEILEN,
         stundenplan={"plaene": [plan("2027-02-01", 2), plan("", 1), plan("2027-02-01", 3), plan("2027-13-01", 4)]}),
     {"stundenplan": " / keine / :k1 1 ohne  ;2027-02-01:k1 2 ohne  ", "tageEins": [1, 2],
      "uebergangen": "Übergangen: 2 Stundenpläne."}),
    ("B4: ein „gilt ab“ als Zahl heißt nicht „von Anfang an“ (R-BU2-02)",
     mit(wochen=40, klassen=STUNDENPLANZEILEN,
         stundenplan={"plaene": [{"ab": 20270201, "eintraege": [{"klasseId": "k1", "tag": 2}]}, plan("", 1)]}),
     {"stundenplan": " / keine / :k1 1 ohne  ", "uebergangen": "Übergangen: 1 Stundenplan."}),
    ("B4: Einträge, die keine Liste sind: Die Unterrichtstage bleiben (R-BU2-02)",
     mit(wochen=40, klassen=STUNDENPLANZEILEN, stundenplan={"plaene": [{"eintraege": "x"}]}),
     {"stundenplan": " / keine / :k1 1 ohne  ,k1 3 ohne  ", "uebergangen": "Übergangen: 1 Stundenplan."}),
    ("B4: mehr als zwölf Pläne",
     mit(wochen=40, klassen=STUNDENPLANZEILEN,
         stundenplan={"plaene": [plan("2027-01-%02d" % n, 1) for n in range(1, 14)]}),
     {"plaene": 12, "uebergangen": "Übergangen: 1 Stundenplan."}),
    ("B4: 301 Einträge mit Uhrzeit, zwei ohne, die an der Grenze nicht zählen",
     mit(wochen=40, klassen=STUNDENPLANZEILEN, stundenplan={"plaene": [{"eintraege": [
         {"klasseId": "k1", "tag": i // 60 % 5 + 1, "beginn": "%02d:%02d" % (i // 300, i % 60), "ende": "12:00"}
         for i in range(301)] + [{"klasseId": "k2", "tag": 1}, {"klasseId": "k2", "tag": 2}]}]}),
     {"stundeneintraege": 302, "tageZwei": [1, 2], "uebergangen": "Übergangen: 1 regelmäßig wiederkehrendes Vorhaben."}),
    ("B4: 17 Stunden und 41 Zeichen im Raum",
     mit(wochen=40, klassen=STUNDENPLANZEILEN, stundenplan={
         "stunden": [{"beginn": "08:00", "ende": "08:45"}] * 17,
         "plaene": [{"eintraege": [{"klasseId": "k1", "tag": 1, "stunde": 16, "raum": "r" * 41}]}]}),
     {"stunden": 16, "raumLaenge": 40, "uebergangen": "Übergangen: 1 Stunde des Zeitrasters, 1 gekürzter Text."}),
    ("B4: ein leerer Plan geht den Unterrichtstagen vor, ein Stundenplan ohne Plan nicht",
     mit(wochen=40, klassen=STUNDENPLANZEILEN, stundenplan={"plaene": [{}]}),
     {"stundenplan": " / keine / :", "tageEins": [], "uebergangen": ""}),
] + [
    ("B4: kein lesbarer Plan, Fall %d" % n, mit(wochen=40, klassen=STUNDENPLANZEILEN, stundenplan=wert),
     {"stundenplan": " / keine / :k1 1 ohne  ,k1 3 ohne  ", "uebergangen": ""})
    for n, wert in enumerate(["x", {}, {"plaene": []}, None], 1)
] + [
    ("B4: Wechselregel, Fall %d" % n,
     mit(wochen=40, klassen=STUNDENPLANZEILEN, stundenplan={"wechsel": wechsel, "plaene": [{}]}),
     {"stundenplan": " / " + erwartet + " / :",
      "uebergangen": "Übergangen: 1 Angabe zu A- und B-Wochen." if angaben else ""})
    for n, (wechsel, erwartet, angaben) in enumerate([
        ({"regel": "fortlaufend", "ersteAWoche": "x"}, "fortlaufend 2026-08-10", 1),
        ({"regel": "fortlaufend", "ersteAWoche": "2026-08-19"}, "fortlaufend 2026-08-17", 0),
        ({"regel": "fortlaufend"}, "fortlaufend 2026-08-10", 0),
        ({"regel": "schulwoche"}, "schulwoche ungerade", 0),
        ({"regel": "kalenderwoche", "aWoche": "Gerade"}, "kalenderwoche ungerade", 1),
        ({"regel": "mondphase"}, "keine", 1),
        ({"regel": 3}, "keine", 1),
        ("fortlaufend", "keine", 1),
        (None, "keine", 0)], 1)
] + [
    ("B9: A- und B-Wochen, Fall %d" % n,
     mit(wochen=40, klassen=STUNDENPLANZEILEN, ersterSchultag="2026-08-18",
         ferien=[{"id": "f1", "name": "Herbst", "von": "2026-10-05", "bis": "2026-10-16"},
                 {"id": "f2", "name": "Weihnachten", "von": "2026-12-21", "bis": "2027-01-08"},
                 {"id": "f3", "name": "Br\u00fcckentag", "von": "2027-05-07", "bis": "2027-05-07"}],
         stundenplan={"wechsel": wechsel, "plaene": [{"eintraege": [
             {"klasseId": "k1", "tag": 1, "woche": "a"}, {"klasseId": "k1", "tag": 2, "woche": "b"},
             {"klasseId": "k1", "tag": 5}]}]}),
     {"wochenfolge": folge, "uebergangen": ""})
    # Dieselben Fälle wie `wechselregeln` in StundenplanPruefungen.swift, dort mit der Begründung je Zeile.
    for n, (wechsel, folge) in enumerate([
        ({"regel": "fortlaufend", "ersteAWoche": "2026-08-17"}, "babababababababababababababababababababa"),
        ({"regel": "fortlaufend", "ersteAWoche": "2027-01-04"}, "babababababababababababababababababababa"),
        ({"regel": "fortlaufend", "ersteAWoche": "2026-08-10"}, "abababababababababababababababababababab"),
        ({"regel": "kalenderwoche", "aWoche": "ungerade"}, "ababababababababababaabababababababababa"),
        ({"regel": "kalenderwoche", "aWoche": "gerade"}, "bababababababababababbababababababababab"),
        ({"regel": "schulwoche", "aWoche": "ungerade"}, ".abababa..babababab...ababababababababab"),
        ({"regel": "schulwoche", "aWoche": "gerade"}, ".bababab..ababababa...bababababababababa"),
        (None, "x" * 40)], 1)
] + [


    # Aus dem Abzugvergleich (abzug_pruefen.py): JSONSerialization verschluckt
    # das fuehrende U+FEFF jeder Zeichenkette — in Wahrheitswerten und
    # Schluesseln; bei zwei danach gleichen Schluesseln gilt der erste. Zahlen
    # nimmt keiner der Leser aus Zeichenketten.
    # DateiPruefungen.vorspannBeiderFassungen.
    ("U+FEFF in Wahrheitswerten und Schluesseln — Zahlen nur als Zahlen",
     mit(version=2, wochen=6,
         fachfarben={BOM + "mathe": "blau-mittel", "mathe": "rot-hell"},
         klassen=[{"id": "k1", "name": "5a", "fach": "Mathe", "farbe": 9,
                   "farbeManuell": BOM, "unterrichtstage": [3, BOM + "4"]}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 1, "titel": "T",
                     "erledigt": BOM, "dringend": BOM + "x",
                     "hausaufgabe": BOM, "hausaufgabenText": BOM + "S. 42"},
                    {"id": "e2", "klasseId": "k1", "woche": BOM + "1", "titel": "Zahl als Zeichenkette"}]),
     {"wochen": 6, "farbeEins": 9, "manuellEins": False, "tageEins": [3],
      "eintraege": 1, "wocheEins": 1, "erledigtEins": False, "dringendEins": True,
      "hausaufgabeEins": False, "hausaufgabenTextEins": "S. 42",
      "fachfarbeMathe": "blau-mittel", "uebergangen": "Übergangen: 1 Vorhaben."}),

    # Korrektur: gelesen wie die Dringlichkeit, aber nie neben einer Prüfung —
    # trägt eine Datei beides, gilt die Prüfung. KorrekturmerkmalPruefungen.swift.
    ("Korrektur: fehlt = falsch, Fremdwerte wie bei dringend, neben der Prüfung fällt sie",
     mit(version=2, wochen=6,
         klassen=[{"id": "k1", "name": "8b", "fach": "Chemie", "farbe": 1}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 1, "titel": "Arbeit korrigieren", "korrektur": True},
                    {"id": "e2", "klasseId": "k1", "woche": 1, "titel": "Arbeit", "pruefung": True,
                     "pruefungstag": "2026-08-19", "korrektur": True},
                    {"id": "e3", "klasseId": "k1", "woche": 2, "titel": "von früher"},
                    {"id": "e4", "klasseId": "k1", "woche": 2, "titel": "Fremdwert", "korrektur": "ja",
                     "datum": "2026-08-20", "dringend": True}]),
     {"eintraege": 4, "korrekturEins": True, "korrekturZwei": False, "pruefungZwei": True,
      "korrekturDrei": False, "korrekturVier": True, "dringendVier": True, "uebergangen": ""}),

    # Vorbereitung (v93, E1074, E1075): gelesen wie die Korrektur; Prüfung und Korrektur gehen vor — am Rohwert.
    # Neben einem Termin bleibt sie (E1080: beide Leser gleich).
    # VorbereitungsmerkmalPruefungen.swift.
    ("Vorbereitung: fehlt = falsch, Fremdwerte wie bei dringend, neben Prüfung oder Korrektur fällt sie",
     mit(version=2, wochen=6,
         klassen=[{"id": "k1", "name": "8b", "fach": "Chemie", "farbe": 1}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 1, "titel": "Arbeit vorbereiten", "vorbereitung": True,
                     "termin": "m-1"},
                    {"id": "e2", "klasseId": "k1", "woche": 1, "titel": "Arbeit", "pruefung": True,
                     "pruefungstag": "2026-08-19", "vorbereitung": True},
                    {"id": "e3", "klasseId": "k1", "woche": 2, "titel": "Korrigieren", "korrektur": True,
                     "vorbereitung": True},
                    {"id": "e4", "klasseId": "k1", "woche": 2, "titel": "Fremdwert", "vorbereitung": "ja",
                     "datum": "2026-08-20", "dringend": True},
                    {"id": "e5", "klasseId": "k1", "woche": 3, "titel": "von früher"}]),
     {"eintraege": 5, "vorbereitungEins": True, "vorbereitungZwei": False, "pruefungZwei": True,
      "vorbereitungDrei": False, "korrekturDrei": True, "vorbereitungVier": True, "dringendVier": True,
      "vorbereitungFuenf": False, "uebergangen": ""}),

    # Unbekannte Angaben an Vorhaben (v93, E1079): je Vorhaben einmal gezählt; der Altname beschreibung und Angaben
    # oben in der Datei zählen nicht. UnbekannteAngabenPruefungen.swift.
    ("Unbekannte Angaben: je Vorhaben gezählt, der Altname beschreibung und Angaben oben nicht",
     mit(version=2, wochen=6, zukunft=1,
         klassen=[{"id": "k1", "name": "8b", "fach": "Chemie", "farbe": 1}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 1, "titel": "a", "zukunft": 1},
                    {"id": "e2", "klasseId": "k1", "woche": 1, "titel": "b", "zukunft": True, "farbe": "rot"},
                    {"id": "e3", "klasseId": "k1", "woche": 2, "titel": "c", "beschreibung": "alt"},
                    {"id": "e4", "klasseId": "k1", "woche": 2, "titel": "d", "vorbereitung": True,
                     "termin": "m-1", "terminzeit": "07:45"},
                    {"id": "e5", "klasseId": "fehlt", "woche": 2, "titel": "e", "zukunft": 1}]),
     {"eintraege": 4, "unbekannt": 2, "uebergangen": "Übergangen: 1 Vorhaben.",
      "unbekanntSatz": "Die Datei enthält bei 2 Vorhaben Angaben, die erst eine neuere Fassung kennt."}),

    # Eine Datei aus 2.7.0 meldet nichts (Z-BE4-R03): alle 21 bekannten Angaben an einem Vorhaben.
    ("Unbekannte Angaben: eine Datei aus 2.7.0 mit allen bekannten Angaben meldet nichts",
     mit(version=2, wochen=6,
         klassen=[{"id": "k1", "name": "8b", "fach": "Chemie", "farbe": 1}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 1, "titel": "a", "text": "", "erledigt": False,
                     "materialien": [], "links": [], "pruefung": False, "pruefungstag": "", "datum": "2026-08-18",
                     "dringend": True, "korrektur": False, "vorbereitung": True, "kommentar": "",
                     "statusGeaendert": "", "hausaufgabe": False, "hausaufgabenText": "", "termin": "m-1",
                     "terminzeit": "07:45", "beschreibung": "alt"}]),
     {"eintraege": 1, "unbekannt": 0, "uebergangen": ""}),

    # Termin am Vorhaben (v80, E293): Der Verweis gehört der App (TerminabgleichPruefungen.swift)
    # — die Web App liest daraus nur Tag und Uhrzeit und meldet keinen Verlust.
    ("Termin am Vorhaben: gelesen wird, ob es einer ist und wann er beginnt (3.0.0)",
     mit(klassen=[{"id": "k1", "name": "Weiteres", "art": "weiteres"}],
         eintraege=[{"id": f"e{n}", "klasseId": "k1", "woche": 0, "titel": "T", "termin": termin, "terminzeit": zeit}
                    for n, (termin, zeit) in enumerate([("m-1", "07:45"), ("m-1", "08:00"), ("m-2", "7:45"), ("m 3", "09:00"), ("", "09:00")])]),
     {"termine": "true 07:45,false ,true ,false ,false ", "uebergangen": ""}),
    ("Termin am Vorhaben: die Web App liest termin und terminzeit ohne Verlust",
     mit(klassen=[{"id": "k1", "name": "Weiteres", "art": "weiteres"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "Elterngespräch",
                     "datum": "2026-08-13", "termin": "m-abc", "terminzeit": "07:45"}]),
     {"eintraege": 1, "titelEins": "Elterngespräch", "uebergangen": ""}),

    # Hausaufgabe (v47): Schalter und Zeile — HausaufgabenPruefungen.swift.
    ("Hausaufgabe: Schalter und Zeile werden gelesen",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "T",
                     "hausaufgabe": True, "hausaufgabenText": "S. 42, Nr. 3–5"}]),
     {"hausaufgabeEins": True, "hausaufgabenTextEins": "S. 42, Nr. 3–5", "uebergangen": ""}),
    ("Die Hausaufgabenzeile misst an MAX_NAMENSLAENGE",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "T",
                     "hausaufgabe": True, "hausaufgabenText": LANGER_NAME}]),
     {"hausaufgabenTextLaenge": 500, "uebergangen": "Übergangen: 1 gekürzter Text."}),
    ("Der Schalter gilt wie jeder Wahrheitswert: 0 ist aus, eine Zeichenkette an",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "T", "hausaufgabe": 0},
                    {"id": "e2", "klasseId": "k1", "woche": 0, "titel": "T", "hausaufgabe": "x"}]),
     {"hausaufgabeEins": False, "hausaufgabeZwei": True, "uebergangen": ""}),
    ("Eine Zeile ohne Schalter bleibt beim Lesen stehen — die App schreibt sie so nie",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "T",
                     "hausaufgabe": False, "hausaufgabenText": "Heft"}]),
     {"hausaufgabeEins": False, "hausaufgabenTextEins": "Heft", "uebergangen": ""}),

    # Gemerkt wird ein Wert, der nach dem Stutzen nicht leer ist, nicht Kennung
    # einer früheren Zeile ist und noch keiner Zeile gehört — die leere Kennung
    # wird nie Verweis, ein Duplikat mit Leerraum zieht seine Verweise nach.
    # DateiPruefungen.verweisregelBeiderFassungen.
    ("Die leere Kennung wird kein Verweis, ein Duplikat mit Leerraum zieht seine Verweise nach",
     mit(klassen=[{"id": "k1", "name": "5a"}, {"id": " k1", "name": "5b"}, {"id": "", "name": "5c"},
                  {"name": "5d"}, {"id": 7, "name": "5e"}],
         zellenfrei=[{"klasseId": "", "woche": "2026-08-10"},
                     {"klasseId": " k1", "woche": "2026-08-10"}],
         sperrzeiten=[{"id": "s1", "name": "S", "von": "2026-08-17", "bis": "2026-08-18",
                       "kurse": ["", " k1", "k1"]}],
         eintraege=[{"id": "e1", "klasseId": " k1", "woche": 0, "titel": "A"},
                    {"id": "e2", "klasseId": "k1", "woche": 0, "titel": "B"},
                    {"id": "e3", "klasseId": "", "woche": 0, "titel": "C"},
                    {"id": "e4", "woche": 0, "titel": "D"},
                    {"id": "e5", "klasseId": 7, "woche": 0, "titel": "E"}]),
     {"klassen": 5, "eintraege": 2, "verweiseZeilen": [1, 0], "zellenfrei": 1, "zellenZeilen": [1],
      "sperreKurse": [0, 1],
      "uebergangen": "Übergangen: 3 Vorhaben, 1 freie Zelle, 4 ersetzte Kennungen."}),

    # Texte sind Zeichenketten: Zahl und Wahrheitswert im Textfeld gelten als
    # leer — DateiPruefungen.texteBeiderFassungen.
    ("Zahl und Wahrheitswert im Textfeld gelten als leer",
     mit(titel=1e16, klassen=[{"id": "k1", "name": True, "fach": 1.5, "notiz": 12345678901234567890}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": 1e-7, "text": 7,
                     "kommentar": False, "statusGeaendert": 0}]),
     {"titel": "Unterrichtsplanung", "klassenname": "Klasse/Kurs 1", "fach": "", "notizEins": "",
      "eintraege": 1, "titelEins": "", "textLaenge": 0, "kommentarEins": "", "statusEins": "",
      "uebergangen": ""}),

    ("Leere Bezeichnungen bekommen den Ersatz der App",
     mit(klassen=[{"id": "k1", "name": "", "fach": ""}], eintraege=[],
         ferien=[{"id": "f1", "name": "", "von": "2026-08-10", "bis": "2026-08-14"}],
         sperrzeiten=[{"id": "s1", "name": "", "von": "2026-08-17", "bis": "2026-08-18"}]),
     {"titel": "Unterrichtsplanung", "klassenname": "Klasse/Kurs 1",
      "ferienname": "Ferien", "sperrenname": "Sperrzeitraum", "uebergangen": ""}),

    # Sonderzeilen (v69, E157): die Art aus `art` — fehlend oder unbekannt heißt
    # Unterricht —, der Titel einer Sonderzeile ist fest, Sonderzeilen stehen
    # stets unter den Klassen/Kursen in fester Folge; Fach und Notiz bleiben
    # frei, Verweise wandern mit. DateiPruefungen.sonderzeilenBeiderFassungen.
    ("Sonderzeilen: Art, fester Titel und Ordnung wie in der App",
     mit(klassen=[{"id": "k1", "name": "Vertretungen", "art": "vertretungen", "fach": "7a"},
                  {"id": "k2", "name": "5a"},
                  {"id": "k3", "name": "irgendwas", "art": "klassenleitung", "fach": "7a"},
                  {"id": "k4", "name": "5b", "art": "sonstiges"},
                  {"id": "k5", "name": "5c", "art": 7},
                  {"id": "k6", "name": "", "art": "weiteres", "notiz": "AG-Leitung"}],
         eintraege=[{"id": "v1", "klasseId": "k3", "woche": 0, "titel": "Elternabend"}]),
     {"klassenIds": "k2,k4,k5,k3,k6,k1",
      "klassenArten": "unterricht,unterricht,unterricht,klassenleitung,weiteres,vertretungen",
      "klassenNamen": "5a,5b,5c,Klassenleitung,Weiteres,Vertretungen",
      "fachVier": "7a", "fachSechs": "", "notizFuenf": "AG-Leitung", "verweisEins": "k3", "uebergangen": ""}),

    # E823 (v86, R2-B1N): Ein fuehrendes U+FEFF vor der Art verschluckt der Leser wie `JSONSerialization` — wie bei jedem
    # anderen Text; eines am Ende nicht. Gefunden im Abzugvergleich (E818, `abzug_pruefen.py`).
    # Nur eines: Zwei führende U+FEFF lesen beide Seiten als Unterricht (Zwilling DateiSonderzeilenPruefungen.zeilenartMitBOM).
    ("Zeilenart: ein fuehrendes U+FEFF verschluckt der Leser wie JSONSerialization — nur eines",
     mit(klassen=[{"id": "k1", "name": "AG", "art": BOM + "weiteres"},
                  {"id": "k2", "name": "5a"},
                  {"id": "k3", "name": "5b", "art": "vertretungen" + BOM},
                  {"id": "k4", "name": "5c", "art": BOM + BOM + "weiteres"}]),
     {"klassenIds": "k2,k3,k4,k1", "klassenArten": "unterricht,unterricht,unterricht,weiteres",
      "klassenNamen": "5a,5b,5c,Weiteres", "uebergangen": ""}),

    # B34 (v70, E164): Ein Dateiverweis, den die Art nicht vorsieht (Verwaltung an
    # Vertretungen, Curriculum an jeder Sonderzeile), fällt und zählt in der
    # Verlustbilanz — DateiPruefungen.unerlaubteDateiverweiseFallen.
    ("Dateiverweise, die die Art nicht vorsieht, fallen und zählen",
     mit(klassen=[{"id": "k1", "name": "7a", "verwaltung": "a.numbers", "curriculum": "a.pdf"},
                  {"id": "k2", "art": "klassenleitung", "verwaltung": "b.numbers", "curriculum": "b.pdf"},
                  {"id": "k3", "art": "weiteres", "curriculum": "c.pdf"},
                  {"id": "k4", "art": "vertretungen", "verwaltung": "d.numbers", "curriculum": "d.pdf"}]),
     {"verwaltungen": "a.numbers,b.numbers,,", "curricula": "a.pdf,,,",
      "uebergangen": "Übergangen: 4 Dateiverweise."}),
    ("ein einzelner Dateiverweis in der Einzahl",
     mit(klassen=[{"id": "k1", "art": "vertretungen", "verwaltung": "d.numbers"}]),
     {"verwaltungen": "", "uebergangen": "Übergangen: 1 Dateiverweis."}),

    # E662 (v85, AW8a): Die Leistungsdokumentation ist ein Pfad wie Verwaltungsdatei
    # und Curriculum, aber an jeder Zeilenart vorgesehen — gelesen, gemessen an
    # MAX_PFADLAENGE, bereinigt und gezählt wie jeder Text; angezeigt wird sie in der
    # Web App nicht. LeistungsdokumentationPruefungen.lesenWieDieWebApp.
    ("Leistungsdokumentation: der Pfad misst an MAX_PFADLAENGE",
     mit(klassen=[{"id": "k1", "name": "5a", "leistungsdokumentation": LANGER_PFAD}]),
     {"leistungsdokumentationLaenge": 1024, "uebergangen": "Übergangen: 1 gekürzter Text."}),
    ("Leistungsdokumentation: an jeder Zeilenart gelesen, nichts verworfen",
     mit(klassen=[{"id": "k1", "name": "7a", "leistungsdokumentation": "a.numbers"},
                  {"id": "k2", "art": "klassenleitung", "leistungsdokumentation": "b.numbers"},
                  {"id": "k3", "art": "weiteres", "leistungsdokumentation": "c.numbers"},
                  {"id": "k4", "art": "vertretungen", "leistungsdokumentation": "d.numbers"}]),
     {"leistungsdokumentationen": "a.numbers,b.numbers,c.numbers,d.numbers", "uebergangen": ""}),
    ("Leistungsdokumentation: Steuerzeichen fallen und zählen",
     mit(klassen=[{"id": "k1", "name": "5a", "leistungsdokumentation": "Noten" + chr(0x202E) + "5a.numbers"}]),
     {"leistungsdokumentationen": "Noten5a.numbers", "uebergangen": "Übergangen: 1 bereinigter Text."}),
    ("Leistungsdokumentation: nur Text ist ein Pfad",
     mit(klassen=[{"id": "k1", "name": "5a", "leistungsdokumentation": 7},
                  {"id": "k2", "name": "5b", "leistungsdokumentation": True},
                  {"id": "k3", "name": "5c", "leistungsdokumentation": {}}]),
     {"leistungsdokumentationen": ",,", "uebergangen": ""}),

    # B35 (v70, E165): Zwei Sonderzeilen derselben Art bleiben beide — fester
    # Titel, Dateireihenfolge, Vorhaben hängen — DateiPruefungen.doppelteSonderzeilenBleiben.
    ("Zwei Sonderzeilen derselben Art bleiben beide",
     mit(klassen=[{"id": "k1", "name": "KL 7a", "art": "klassenleitung", "fach": "7a"},
                  {"id": "k2", "name": "9c"},
                  {"id": "k3", "name": "KL 9c", "art": "klassenleitung", "fach": "9c"}],
         eintraege=[{"id": "v1", "klasseId": "k1", "woche": 0, "titel": "A"},
                    {"id": "v2", "klasseId": "k3", "woche": 1, "titel": "B"}]),
     {"klassenIds": "k2,k1,k3", "klassenNamen": "9c,Klassenleitung,Klassenleitung",
      "faecher": ",7a,9c", "verweise": "k1,k3", "uebergangen": ""}),

    # B53 (v74, E209): Den Ersatznamen einer leeren Bezeichnung nimmt der Leser
    # bereinigt und gestutzt, wie der Schreiber ihn schreibt — ein Dateiname nur
    # aus Leerraum, einer nur aus U+202E, einer mit Leerraum am Rand.
    # DateiPruefungen.ersatznameWieBeimSchreiben.
    ("Ersatzname bereinigt und gestutzt wie beim Schreiben",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "T",
                     "materialien": [{"titel": "", "pfad": "/tmp/ "},
                                     {"titel": "", "pfad": "/tmp/" + chr(0x202E)},
                                     {"titel": "", "pfad": "/tmp/ blatt.pdf "}]}]),
     {"materialtitelEins": "", "materialtitelZwei": "", "materialtitelDrei": "blatt.pdf",
      "uebergangen": ""}),

    # F-14 (Review 25.11.2026): `statusGeaendert` nur in der Form eines Zeitstempels der App, sonst leer und als
    # bereinigter Text gezählt; nur ASCII-Ziffern. LeserHaertungenR98Pruefungen.statusGeaendertNurZeitstempel.
    ("F-14: statusGeaendert nur als Zeitstempel der App",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         eintraege=[{"id": f"e{nummer}", "klasseId": "k1", "woche": 0, "titel": "E", "statusGeaendert": wert}
                    for nummer, wert in enumerate(["2026-11-25T10:00:00.000Z", "gestern",
                                                   "\uff12\uff10\uff12\uff16-11-25T10:00:00.000Z",
                                                   "2026-11-25T10:00:00.000Z\n", "", "2026-11-25T10:00:00Z"], start=1)]),
     {"stati": "2026-11-25T10:00:00.000Z|||||", "uebergangen": "Übergangen: 4 bereinigte Texte."}),

    # F-14 (Vorlage vor BK6 Punkt 8 a): Der Materialpfad wird nur gekappt und gezählt, nicht bereinigt — er muss die Datei
    # treffen. LeserHaertungenR98Pruefungen.materialpfadNurGekappt.
    ("F-14: Materialpfad nur gekappt, nicht bereinigt",
     mit(klassen=[{"id": "k1", "name": "5a"}],
         eintraege=[{"id": "e1", "klasseId": "k1", "woche": 0, "titel": "E",
                     "materialien": [{"titel": "A", "pfad": "/Users/a/b\u0007c.pdf"},
                                     {"titel": "B", "pfad": "/" + "p" * 1300}]}]),
     {"materialpfadEins": "/Users/a/b\u0007c.pdf", "materialpfadZweiLaenge": 1024,
      "uebergangen": "Übergangen: 1 gekürzter Text."}),
]

# „Heute“ nach dem Stundenplan (3.0.0, C1 bis C6): Name, Tag, Rohdaten und die Liste in einer Zeile Text, wortgleich mit
# `faelle` in TagesstundenPruefungen.swift.
HEUTEKLASSEN = '"klassen":[{"id":"k1","name":"5c"},{"id":"k2","name":"7b"},{"id":"k3","name":"8c"},{"id":"k4","name":"AG"}]'
HEUTEFAELLE = [
    ("C1: Die Stunden stehen nach ihrem Beginn da, nicht nach den Zeilen; bei gleichem Beginn nach den Zeilen", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":3},{"klasseId":"k4","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":1},{"klasseId":"k3","tag":2,"beginn":"07:15","ende":"07:40"}]}]},"eintraege":[]''',
     "07:15-07:40//k3///;07:45-08:30/1. Stunde/k2///;07:45-08:30/1. Stunde/k4///;09:40-10:25/3. Stunde/k1///|||"),
    ("C3: Jedes Vorhaben steht genau einmal da, unter der ersten Stunde; die zweite verweist dorthin", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"raum":"204"},{"klasseId":"k1","tag":2,"stunde":3,"raum":"204"},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","pruefung":true,"pruefungstag":"2026-08-18"},{"id":"e3","klasseId":"k1","woche":1,"titel":"e3","datum":"2026-08-19"},{"id":"e4","klasseId":"k1","woche":1,"titel":"e4"},{"id":"e5","klasseId":"k2","woche":1,"titel":"e5"}]''',
     "07:45-08:30/1. Stunde/k1/204/e1+e2/;08:35-09:20/2. Stunde/k2///;09:40-10:25/3. Stunde/k1/204//1. Stunde||e4,e5|"),
    ("C3: Ohne Vorhaben verweist die zweite Stunde nirgendwohin", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k1","tag":2,"stunde":3}]}]},"eintraege":[]''',
     "07:45-08:30/1. Stunde/k1///;09:40-10:25/3. Stunde/k1///|||"),
    ("C4: Eine Doppelstunde ist eine Zeile, ein anderer Raum trennt", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":2,"raum":"204"},{"klasseId":"k1","tag":2,"stunde":1,"raum":"204"},{"klasseId":"k1","tag":2,"stunde":3,"raum":"Halle"},{"klasseId":"k1","tag":2,"stunde":4,"raum":"204"},{"klasseId":"k2","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"}]''',
     "07:45-09:20/1.–2. Stunde/k1/204/e1/;07:45-09:20/1.–2. Stunde/k2///;09:40-10:25/3. Stunde/k1/Halle//1.–2. Stunde;10:30-11:15/4. Stunde/k1/204//1.–2. Stunde|||"),
    ("Eine freie Uhrzeit geht vor und trägt das Vorhaben; zwei gleiche sind eine Zeile", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":2},{"klasseId":"k1","tag":2,"beginn":"07:15","ende":"07:40"},{"klasseId":"k1","tag":2,"beginn":"07:15","ende":"07:40","woche":"a"}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"}]''',
     "07:15-07:40//k1//e1/;08:35-09:20/2. Stunde/k1///07:15|||"),
    ("C5: Termine, Korrekturen und Vorbereitungen stehen unter „Weitere“, Termine mit Uhrzeit oben", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","korrektur":true,"datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","vorbereitung":true,"datum":"2026-08-18"},{"id":"e3","klasseId":"k1","woche":1,"titel":"e3","termin":"m-1","terminzeit":"10:00","datum":"2026-08-18"},{"id":"e4","klasseId":"k2","woche":1,"titel":"e4","termin":"m-2","terminzeit":"08:00","datum":"2026-08-18"},{"id":"e5","klasseId":"k1","woche":1,"titel":"e5","termin":"m-3","datum":"2026-08-18"},{"id":"e6","klasseId":"k3","woche":1,"titel":"e6","datum":"2026-08-18"},{"id":"e7","klasseId":"k1","woche":1,"titel":"e7","datum":"2026-08-18"},{"id":"e8","klasseId":"k2","woche":1,"titel":"e8","termin":"m-4","terminzeit":"08:00","datum":"2026-08-18"}]''',
     "07:45-08:30/1. Stunde/k1//e7/;08:35-09:20/2. Stunde/k2///Weitere Vorhaben|e4,e8,e3,e1,e2,e5,e6||"),
    ("C6: Nur Einträge ohne Uhrzeit: keine Stunden, die Folge wie in 2.9.12", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2},{"klasseId":"k2","tag":2}]}]},"eintraege":[{"id":"e1","klasseId":"k2","woche":1,"titel":"e1","termin":"m-1","terminzeit":"08:00","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","datum":"2026-08-18"},{"id":"e3","klasseId":"k1","woche":1,"titel":"e3"}]''',
     "|e2,e1|e3|"),
    ("C6: Ohne Stundenplan: dasselbe", "2026-08-18",
     r'''"eintraege":[{"id":"e1","klasseId":"k2","woche":1,"titel":"e1","termin":"m-1","terminzeit":"08:00","hausaufgabe":true,"kommentar":"Rückruf","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","datum":"2026-08-18"},{"id":"e3","klasseId":"k1","woche":1,"titel":"e3"}]''',
     "|e2,e1|e3|"),
    ("C2: An einem Ferientag findet keine Stunde statt, die Woche bleibt", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2"}],"ferien":[{"id":"f1","name":"Brückentag","von":"2026-08-18","bis":"2026-08-18"}]''',
     "|e1|e2|"),
    ("C2: Eine freie Woche hat weder Stunden noch eine Wochengruppe", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2"}],"frei":["2026-08-17"]''',
     "|e1||"),
    ("C2: Eine in dieser Woche freigestellte Zeile hat keine Stunde, für heute Eingetragenes bleibt", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2"}],"zellenfrei":[{"klasseId":"k1","woche":"2026-08-17"}]''',
     "08:35-09:20/2. Stunde/k2///|e1||"),
    ("In einer A-Woche stehen die Einträge für A und für jede Woche da, derselbe einmal", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"woche":"a"},{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2,"woche":"b"},{"klasseId":"k3","tag":2,"stunde":3,"woche":"a"}]}],"wechsel":{"regel":"fortlaufend","ersteAWoche":"2026-08-17"}},"eintraege":[]''',
     "07:45-08:30/1. Stunde/k1///;09:40-10:25/3. Stunde/k3///|||a"),
    ("In einer B-Woche stehen die für B und für jede Woche da", "2026-08-25",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"woche":"a"},{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2,"woche":"b"},{"klasseId":"k3","tag":2,"stunde":3,"woche":"a"}]}],"wechsel":{"regel":"fortlaufend","ersteAWoche":"2026-08-17"}},"eintraege":[]''',
     "07:45-08:30/1. Stunde/k1///;08:35-09:20/2. Stunde/k2///|||b"),
    ("Am ersten Tag eines neuen Plans gilt der neue", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]},{"ab":"2026-08-18","eintraege":[{"klasseId":"k2","tag":2,"stunde":1}]}]},"eintraege":[]''',
     "07:45-08:30/1. Stunde/k2///|||"),
    ("Solange noch kein Plan gilt, stehen keine Stunden da (R-G109-W02)", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"}],"plaene":[{"ab":"2026-08-25","eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"}]''',
     "|e1||"),
    ("Am Wochenende gibt es keine Stunden", "2026-08-22",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1"}]''',
     "||e1|"),
    ("Außerhalb des Zeitraums gibt es keine Stunden", "2026-09-08",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1"}]''',
     "|||"),
    ("C4: Drei Stunden hintereinander sind eine Zeile, ein Raum nur an einer trennt", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k1","tag":2,"stunde":2},{"klasseId":"k1","tag":2,"stunde":3},{"klasseId":"k2","tag":2,"stunde":1,"raum":"204"},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","erledigt":true,"datum":"2026-08-18"},{"id":"e2","klasseId":"k2","woche":1,"titel":"e2","datum":"2026-08-18"}]''',
     "07:45-10:25/1.–3. Stunde/k1//e1/;07:45-08:30/1. Stunde/k2/204/e2/;08:35-09:20/2. Stunde/k2///1. Stunde|||"),
    ("Bei gleichem Beginn geht das frühere Ende vor", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"beginn":"07:15","ende":"08:00"},{"klasseId":"k2","tag":2,"beginn":"07:15","ende":"07:40"}]}]},"eintraege":[]''',
     "07:15-07:40//k2///;07:15-08:00//k1///|||"),
    ("C5: Hat die Klasse heute nur eine Korrektur und einen Termin, verweisen ihre Stunden auf „Weitere Vorhaben“ (E2338)", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k1","tag":2,"stunde":3}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","korrektur":true,"datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","termin":"m-1","terminzeit":"10:00","datum":"2026-08-18"}]''',
     "07:45-08:30/1. Stunde/k1///Weitere Vorhaben;09:40-10:25/3. Stunde/k1///Weitere Vorhaben|e2,e1||"),
    ("C5: Steht ein Vorhaben unter der ersten Stunde, verweist die spätere dorthin, auch neben einer Korrektur (R-F14-02)", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k1","tag":2,"stunde":3}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","korrektur":true,"datum":"2026-08-18"}]''',
     "07:45-08:30/1. Stunde/k1//e1/;09:40-10:25/3. Stunde/k1///1. Stunde|e2||"),
    ("Nach Schulwoche gezählt: Die erste Woche nach den Ferien ist eine A-Woche", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"wechsel":{"regel":"schulwoche","aWoche":"ungerade"},"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"woche":"a"},{"klasseId":"k2","tag":2,"stunde":1,"woche":"b"}]}]},"eintraege":[],"ferien":[{"id":"f1","name":"Ferien","von":"2026-08-10","bis":"2026-08-14"}]''',
     "07:45-08:30/1. Stunde/k1///|||a"),
    ("C4: Derselbe Raum, einmal mit zusammengesetztem, einmal mit zerlegtem „ü“, trennt nicht", "2026-08-18",
     r'''"stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"raum":"K\u00fcche"},{"klasseId":"k1","tag":2,"stunde":2,"raum":"Ku\u0308che"}]}]},"eintraege":[]''',
     "07:45-09:20/1.–2. Stunde/k1/Küche//|||"),
]

# Das Blatt „Heute“ über dieselben Fälle (Anfang des Namens): Unterzeile und Kästen. „[ ]“ ist ein Haken, „(… …)“ der Anfang eines
# Hinweises, „|“ trennt die Zeilen einer Liste. Die App hält HeuteBlattPruefungen.swift.
# Ohne „erster Schultag“ beginnt die erste Schulwoche mit dem ersten Vorhaben, ohne ein Vorhaben mit der Planung.
_TAG, _WOCHE = "Dienstag, 18.08.2026 · KW 34 / 1. Schulwoche", "(Diese Vorhaben stehen …)"
HEUTEBLATT = [
    ("C3: Jedes", _TAG + " · 4 Vorhaben · 4 offen", [
        "Stundenplan 07:45 1. Stunde 5c Raum: 204 [ ] e1 für heute datiert [ ] e2 Prüfung heute | 08:35 2. Stunde 7b kein Vorhaben "
        "für heute | 09:40 3. Stunde 5c Raum: 204 siehe 1. Stunde (Vorhaben des Stundenplanes …)",
        "Diese Woche, ohne festen Tag [ ] 5c e4 5c · ohne festen Tag | [ ] 7b e5 7b · ohne festen Tag " + _WOCHE, "(Der Haken ist …)"]),
    ("Eine freie Uhrzeit", _TAG + " · 1 Vorhaben · 1 offen", [
        "Stundenplan 07:15 5c [ ] e1 für heute datiert | 08:35 2. Stunde 5c siehe 07:15 (Vorhaben des Stundenplanes …)", "(Der Haken ist …)"]),
    ("C5: Termine", _TAG + " · 8 Vorhaben · 8 offen", [
        "Stundenplan 07:45 1. Stunde 5c [ ] e7 für heute datiert | 08:35 2. Stunde 7b siehe Weitere Vorhaben (Vorhaben des Stundenplanes …)",
        "Weitere Vorhaben heute [ ] 7b e4 7b · für heute datiert · Termin · 08:00 | [ ] 7b e8 7b · für heute datiert · Termin · 08:00 "
        "| [ ] 5c e3 5c · für heute datiert · Termin · 10:00 "
        "| [ ] 5c e1 5c · Korrektur · für heute datiert | [ ] 5c e2 5c · Vorbereitung · für heute datiert | [ ] 5c e5 5c · für heute datiert · Termin "
        "| [ ] 8c e6 8c · für heute datiert (Vorhaben und Prüfungen …)", "(Der Haken ist …)"]),
    ("C6: Ohne Stundenplan", _TAG + " · 3 Vorhaben · 3 offen", [
        "Für heute eingetragen [ ] 5c e2 5c · für heute datiert | [ ] 7b e1 7b · für heute datiert · Termin · 08:00 · Hausaufgabe · Rückruf (Vorhaben, die auf …)",
        "Diese Woche, ohne festen Tag [ ] 5c e3 5c · ohne festen Tag " + _WOCHE, "(Der Haken ist …)"]),
    ("In einer A-Woche", "Dienstag, 18.08.2026 · KW 34 / 2. Schulwoche · A-Woche · keine Vorhaben", [
        "Stundenplan 07:45 1. Stunde 5c kein Vorhaben für heute | 09:40 3. Stunde 8c kein Vorhaben für heute (Vorhaben des Stundenplanes …)"]),
    ("Außerhalb", "Dienstag, 08.09.2026 · nichts eingetragen", [
        "Der heutige Tag liegt außerhalb des Planungszeitraums. (Auf dieser Liste …)"]),
]

# Die Stunden im Blatt „Klassen/Kurse und Fächer“: Name, Tag, Stundenplan, erwartete Zeilen und Unterrichtstage der Klasse k1. Beides
# kommt aus dem Plan von heute (E2341).
_KLASSENPLAN = (r'''{"klasseId":"k1","tag":5,"beginn":"07:15","ende":"07:40"},{"klasseId":"k1","tag":2,"stunde":3,"woche":"b"},'''
                r'''{"klasseId":"k1","tag":2,"stunde":3,"woche":"a","raum":"Halle"},{"klasseId":"k1","tag":1,"stunde":2,"raum":"204"},'''
                r'''{"klasseId":"k1","tag":1,"stunde":1,"raum":"204"},{"klasseId":"k1","tag":4},{"klasseId":"k2","tag":1,"stunde":3}''')
_RASTER = r'''"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"}]'''
KLASSENSTUNDEN = [
    ("mit A- und B-Wochen", "2026-08-18", _RASTER + r''',"wechsel":{"regel":"kalenderwoche"},"plaene":[{"eintraege":[''' + _KLASSENPLAN + "]}]",
     ["Mo. 07:45 · 1.–2. Stunde · Raum: 204", "Di. 09:40 · 3. Stunde · Raum: Halle · A-Woche", "Di. 09:40 · 3. Stunde · B-Woche", "Fr. 07:15"], "Mo. Di. Do. Fr."),
    ("ohne Wechselregel nennt keine Zeile A oder B", "2026-08-18", _RASTER + r''',"plaene":[{"eintraege":[''' + _KLASSENPLAN + "]}]",
     ["Mo. 07:45 · 1.–2. Stunde · Raum: 204", "Di. 09:40 · 3. Stunde · Raum: Halle", "Di. 09:40 · 3. Stunde", "Fr. 07:15"], "Mo. Di. Do. Fr."),
    ("vor dem zweiten Plan gilt der erste", "2026-08-18", _RASTER + r''',"plaene":[{"eintraege":[{"klasseId":"k1","tag":1,"stunde":1}]},{"ab":"2026-08-19","eintraege":[{"klasseId":"k1","tag":3,"stunde":2}]}]''',
     ["Mo. 07:45 · 1. Stunde"], "Mo."),
    ("ab dem zweiten Plan gilt der", "2026-08-19", _RASTER + r''',"plaene":[{"eintraege":[{"klasseId":"k1","tag":1,"stunde":1}]},{"ab":"2026-08-19","eintraege":[{"klasseId":"k1","tag":3,"stunde":2}]}]''',
     ["Mi. 08:35 · 2. Stunde"], "Mi."),
    ("eine Doppelstunde in A und eine in B, B zuerst eingetragen", "2026-08-18", _RASTER + r''',"wechsel":{"regel":"kalenderwoche"},"plaene":[{"eintraege":[{"klasseId":"k1","tag":1,"stunde":2,"woche":"b","raum":"7"},{"klasseId":"k1","tag":1,"stunde":1,"woche":"b","raum":"7"},{"klasseId":"k1","tag":1,"stunde":1,"woche":"a","raum":"8"},{"klasseId":"k1","tag":1,"stunde":2,"woche":"a","raum":"8"}]}]''',
     ["Mo. 07:45 · 1.–2. Stunde · Raum: 8 · A-Woche", "Mo. 07:45 · 1.–2. Stunde · Raum: 7 · B-Woche"], "Mo."),
    ("zwei Stunden mit gleichem Beginn, die zweite zuerst eingetragen (R-BU8N-01)", "2026-08-18", r'''"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"07:45","ende":"09:20"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":1,"stunde":2},{"klasseId":"k1","tag":1,"stunde":1}]}]''',
     ["Mo. 07:45 · 1.–2. Stunde"], "Mo."),
    ("dieselben ohne Wechselregel, die erste mit einer alten Angabe zur Woche (F109-06)", "2026-08-18", r'''"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"07:45","ende":"09:20"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":1,"stunde":2},{"klasseId":"k1","tag":1,"stunde":1,"woche":"a"}]}]''',
     ["Mo. 07:45 · 1.–2. Stunde"], "Mo."),
    ("mit Wechselregel steht jede Woche vor A, A vor B, auch bei gleichem Beginn", "2026-08-18", r'''"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"07:45","ende":"09:20"}],"wechsel":{"regel":"kalenderwoche"},"plaene":[{"eintraege":[{"klasseId":"k1","tag":1,"stunde":1,"woche":"b"},{"klasseId":"k1","tag":1,"stunde":1,"woche":"a"},{"klasseId":"k1","tag":1,"stunde":2}]}]''',
     ["Mo. 07:45 · 2. Stunde", "Mo. 07:45 · 1. Stunde · A-Woche", "Mo. 07:45 · 1. Stunde · B-Woche"], "Mo."),
    ("solange noch kein Plan gilt, keine Zeile, und das Blatt geht auf (R-BU8-01)", "2026-08-18", _RASTER + r''',"plaene":[{"ab":"2026-08-19","eintraege":[{"klasseId":"k1","tag":1,"stunde":1}]}]''', [], ""),
    ("ohne Uhrzeit keine Zeile", "2026-08-18", r'''"plaene":[{"eintraege":[{"klasseId":"k1","tag":1}]}]''', [], "Mo."),
]

# Die Zeile „Wochentag“ im Vorhaben-Blatt: Name, Stundenplan, Woche und Datum des Vorhabens der Klasse k1, erwartete Unterrichtstage
# und Satz (R-G109-W02). KW 33 ist die erste Woche der Planung und eine A-Woche.
_WECHSELPLAN = (_RASTER + r''',"wechsel":{"regel":"kalenderwoche"},"plaene":[{"eintraege":[{"klasseId":"k1","tag":1,"stunde":1},'''
                r'''{"klasseId":"k1","tag":2,"stunde":1,"woche":"a"},{"klasseId":"k1","tag":3,"stunde":1,"woche":"b"}]}]''')
VORHABENTAGE = [
    ("in einer A-Woche", _WECHSELPLAN, 0, "", "Mo. Di.", "Die Unterrichtstage von 5c sind hervorgehoben (Mo., Di.). Kein Wochentag gewählt."),
    ("in einer B-Woche, mit Datum", _WECHSELPLAN, 1, "2026-08-18", "Mo. Mi.", "Die Unterrichtstage von 5c sind hervorgehoben (Mo., Mi.). Gewählt: Dienstag."),
    ("vor dem ersten Plan", _RASTER + r''',"plaene":[{"ab":"2026-08-17","eintraege":[{"klasseId":"k1","tag":1,"stunde":1}]}]''', 0, "", "",
     "Für 5c gibt es in dieser Woche laut Stundenplan keine regelmäßig wiederkehrenden Vorhaben. Kein Wochentag gewählt."),
    ("ohne Eintrag der Klasse", _RASTER + r''',"plaene":[{"eintraege":[{"klasseId":"k2","tag":1,"stunde":1}]}]''', 0, "", "",
     "Für 5c sind unter „Klassen/Kurse und Fächer“ keine Unterrichtstage hinterlegt. Kein Wochentag gewählt."),
]

# Was Vorlesegeräte im Fall C3 hören: je Stunde ihr Name, dann Haken und Knopf jedes Vorhabens (R-BU8-03).
HEUTEVORLESEN = ["07:45, 1. Stunde, 5c, Raum: 204", "Durchgeführt — 5c, e1", "5c, e1", "Durchgeführt — 5c, e2", "5c, e2",
                 "08:35, 2. Stunde, 7b", "09:40, 3. Stunde, 5c, Raum: 204"]

# Ausdruck je Wert, ausgewertet in JS über die gelesene Planung `p`.
# Ein Stundenplan in einer Zeile Text — dieselbe Form wie `kurz` in StundenplanPruefungen.swift.
STUNDENPLANTEXT = """((s) => s.stunden.map((z) => z.beginn + "-" + z.ende).join(",") + " / "
  + (s.wechsel.regel === "" ? "keine" : s.wechsel.regel + " " + (s.wechsel.regel === "fortlaufend"
     ? s.wechsel.ersteAWoche : s.wechsel.aUngerade ? "ungerade" : "gerade")) + " / "
  + s.plaene.map((plan) => plan.abISO + ":" + plan.eintraege.map((e) => [e.klasseId, e.tag,
      e.stunde > 0 ? e.stunde : e.beginn !== "" ? e.beginn + "-" + e.ende : "ohne", e.woche, e.raum].join(" "))
      .join(",")).join(";"))(p.stundenplan)"""

# Je Woche ein Zeichen, wie `wochenfolge` in StundenplanPruefungen.swift: Montag steht für A, Dienstag für B, Freitag für jede.
WOCHENFOLGE = """((wochen) => { const lagen = wochen.map((w) => lage(p, w)), nummern = schulwochen(p, wochen, lagen);
  return wochen.map((w, i) => {
    const tage = unterrichtstageDerWoche(p.stundenplan, "k1", w.montag, nummern[i]);
    return !tage.includes(5) ? "?" : tage.includes(1) ? (tage.includes(2) ? "x" : "a") : tage.includes(2) ? "b" : ".";
  }).join(""); })(wochenListe(p.startISO, p.wochen))"""

ABFRAGEN = {
    "stundenplan": STUNDENPLANTEXT,
    "wochenfolge": WOCHENFOLGE,
    "termine": "p.eintraege.map((e) => e.istTermin + ' ' + e.terminzeit).join(',')",
    "stunden": "p.stundenplan.stunden.length",
    "plaene": "p.stundenplan.plaene.length",
    "stundeneintraege": "p.stundenplan.plaene[0].eintraege.length",
    "raumLaenge": "p.stundenplan.plaene[0].eintraege[0].raum.length",
    "materialtitelEins": "p.eintraege[0].materialien[0].titel",
    "materialtitelZwei": "p.eintraege[0].materialien[1].titel",
    "materialtitelDrei": "p.eintraege[0].materialien[2].titel",
    "basis": "p.basis",
    "basisLaenge": "p.basis.length",
    "titel": "p.titel",
    "titelLaenge": "p.titel.length",
    "klassenname": "p.klassen[0].name",
    "klassennameLaenge": "p.klassen[0].name.length",
    "fach": "p.klassen[0].fach",
    "fachLaenge": "p.klassen[0].fach.length",
    "klassenId": "p.klassen[0].id",
    "klassenIdErsetzt": "p.klassen[0].id !== 'k1\\n' && kennungGueltig(p.klassen[0].id)",
    "klassenRestErsetzt": "p.klassen.slice(1).every((k) => kennungGueltig(k.id) && k.id !== 'k 3')",
    "klassen": "p.klassen.length",
    "klassenIds": "p.klassen.map((k) => k.id).join(',')",
    "klassenArten": "p.klassen.map((k) => k.art).join(',')",
    "klassenNamen": "p.klassen.map((k) => k.name).join(',')",
    "fachVier": "p.klassen[3].fach",
    "fachSechs": "p.klassen[5].fach",
    "notizFuenf": "p.klassen[4].notiz",
    "verweisEins": "p.eintraege[0].klasseId",
    "verweise": "p.eintraege.map((e) => e.klasseId).join(',')",
    "faecher": "p.klassen.map((k) => k.fach).join(',')",
    "verwaltungen": "p.klassen.map((k) => k.verwaltung).join(',')",
    "curricula": "p.klassen.map((k) => k.curriculum).join(',')",
    "leistungsdokumentationen": "p.klassen.map((k) => k.leistungsdokumentation).join(',')",
    "leistungsdokumentationLaenge": "p.klassen[0].leistungsdokumentation.length",
    "kommentarEins": "p.eintraege[0].kommentar",
    "titelEins": "p.eintraege[0].titel",
    "statusEins": "p.eintraege[0].statusGeaendert",
    "stati": "p.eintraege.map((e) => e.statusGeaendert).join('|')",
    "materialpfadEins": "p.eintraege[0].materialien[0].pfad",
    "materialpfadZweiLaenge": "p.eintraege[0].materialien[1].pfad.length",
    "notizEins": "p.klassen[0].notiz",
    "ferien": "p.ferien.length",
    "ferienEinsId": "p.ferien[0].id",
    "ferienZweiErsetzt": "p.ferien[1].id !== 'f1' && kennungGueltig(p.ferien[1].id)",
    "sperren": "p.sperrzeiten.length",
    "sperrenEindeutig": "new Set(p.sperrzeiten.map((s) => s.id)).size === p.sperrzeiten.length",
    "fachfarbeE": "p.fachfarben['\\u00e9']",
    "farbeEinsRot": "p.klassen[0].farbe === farbstelle('rot-hell')",
    "eintraege": "p.eintraege.length",
    "verweiseZeilen": "p.eintraege.map((e) => p.klassen.findIndex((k) => k.id === e.klasseId))",
    "stundenplanZeilen": "p.stundenplan.plaene.flatMap((plan) => plan.eintraege.map((e) => p.klassen.findIndex((k) => k.id === e.klasseId)))",
    "zellenZeilen": "p.zellenfrei.map((z) => p.klassen.findIndex((k) => k.id === z.klasseId))",
    "sperreKurse": "p.sperrzeiten[0].kurse.map((id) => p.klassen.findIndex((k) => k.id === id))",
    "farbeEins": "p.klassen[0].farbe",
    "farbeZwei": "p.klassen[1].farbe",
    "farbeDreiAnders": "p.klassen[2].farbe !== p.klassen[1].farbe",
    "verwaltungLaenge": "p.klassen[0].verwaltung.length",
    "fachfarben": "Object.keys(p.fachfarben).length",
    "fachNullDa": "p.fachfarben.fach0 === 'blau-mittel'",
    "textLaenge": "p.eintraege[0].text.length",
    "kommentarLaenge": "p.eintraege[0].kommentar.length",
    "frei": "p.frei.length",
    "zellenfrei": "p.zellenfrei.length",
    "ferienVon": "p.ferien[0].von",
    "ferienBis": "p.ferien[0].bis",
    "sperreVon": "p.sperrzeiten[0].von",
    "sperreBis": "p.sperrzeiten[0].bis",
    "ferienname": "p.ferien[0].name",
    "tageEins": "p.klassen[0].unterrichtstage",
    "wochen": "p.wochen",
    "manuellEins": "p.klassen[0].farbeManuell",
    "wocheEins": "p.eintraege[0].woche",
    "erledigtEins": "p.eintraege[0].erledigt",
    "dringendEins": "p.eintraege[0].dringend",
    "dringendVier": "p.eintraege[3].dringend",
    "korrekturEins": "p.eintraege[0].korrektur",
    "korrekturZwei": "p.eintraege[1].korrektur",
    "korrekturDrei": "p.eintraege[2].korrektur",
    "korrekturVier": "p.eintraege[3].korrektur",
    "vorbereitungEins": "p.eintraege[0].vorbereitung",
    "vorbereitungZwei": "p.eintraege[1].vorbereitung",
    "vorbereitungDrei": "p.eintraege[2].vorbereitung",
    "vorbereitungVier": "p.eintraege[3].vorbereitung",
    "vorbereitungFuenf": "p.eintraege[4].vorbereitung",
    "pruefungZwei": "p.eintraege[1].pruefung",
    "hausaufgabeEins": "p.eintraege[0].hausaufgabe",
    "hausaufgabeZwei": "p.eintraege[1].hausaufgabe",
    "hausaufgabenTextEins": "p.eintraege[0].hausaufgabenText",
    "hausaufgabenTextLaenge": "p.eintraege[0].hausaufgabenText.length",
    "fachfarbeMathe": "p.fachfarben.mathe",
    "tageZwei": "p.klassen[1].unterrichtstage",
    "tageDrei": "p.klassen[2].unterrichtstage",
    "sperrenname": "p.sperrzeiten[0].name",
    # Wortgleich zur Meldung der App (`Planungsspeicher` fügt sie an den
    # Öffnen-Hinweis an): dieselben Posten, dieselbe Reihenfolge, dieselben
    # Ein- und Mehrzahlformen.
    "uebergangen": "p.uebergangen",
    "unbekannt": "p.unbekannteAngaben",
    "unbekanntSatz": "(typeof unbekannteAngabenText === 'function' ? unbekannteAngabenText(p.unbekannteAngaben) : '')",
}

# `length` zählt UTF-16-Einheiten, beide Fassungen kappen aber nach Zeichen
# (`aufLaenge` teilt mit `Intl.Segmenter`, Swift zählt `Character`). Für die
# Fälle hier ist das dasselbe (nur ASCII); neue Fälle mit Emoji oder
# zusammengesetzten Zeichen über die Zeichenzahl prüfen, nicht über `length`.


# Die Fassung der Statusdatei: dieselben Faelle wie „Die Fassung wird geprüft“
# in DateiPruefungen.swift — 1 gilt, fehlend und alles andere nicht. Eine
# andere Fassung ist „fremd“ (nicht überschreiben), alles Übrige „fehler“.
STATUSFAELLE = [
    ("Fassung 1", '{"version":1,"eintraege":{}}', "gelesen"),
    ("Fassung 1.0", '{"version":1.0,"eintraege":{}}', "gelesen"),
    ("ohne Fassung", '{"eintraege":{}}', "fehler"),
    ("Fassung 0", '{"version":0,"eintraege":{}}', "fremd"),
    ("Fassung 2", '{"version":2,"eintraege":{}}', "fremd"),
    ("Fassung 9999", '{"version":9999,"eintraege":{}}', "fremd"),
    ("Fassung als Zeichenkette", '{"version":"1","eintraege":{}}', "fremd"),
    ("Fassung als Wahrheitswert", '{"version":true,"eintraege":{}}', "fremd"),
    ("Fassung null", '{"version":null,"eintraege":{}}', "fremd"),
    ("Fassung 1.5", '{"version":1.5,"eintraege":{}}', "fremd"),
    ("Fassung 1e100", '{"version":1e100,"eintraege":{}}', "fremd"),
    ("kein Statusstand", '{"x":1}', "fehler"),
    ("andere Anwendung", '{"typ":"x","version":1,"eintraege":{}}', "fehler"),
    ("kein JSON", 'kein JSON', "fehler"),
    ("leer", '', "null"),
]

# Die Schranke vor dem Lesen (`statusstandOeffnen`): dieselbe Regel wie
# `Statusabgleich.entsiegeln` der App (DienstePruefungen.swift) — bei
# verschluesselter Planung nur ein Behaelter unter demselben Schluessel, ohne
# Schluessel nur Klartext. Der Behaelter wird hier nur der Form nach geprueft;
# das Entsiegeln selbst prueft tresor_pruefen.py. Je Fall: Text, Tresor da?
KLARTEXT = '{"typ":"unterrichtsplanung-status","version":1,"eintraege":{}}'
def behaelter(inhalt="status", kennung="00" * 16):
    return json.dumps({"typ": "unterrichtsplanung-tresor", "version": 1, "inhalt": inhalt,
                       "schluesselkennung": kennung, "verfahren": "AES-256-GCM",
                       "nonce": "AAAAAAAAAAAAAAAA", "wicklungen": [], "daten": "AAAAAAAAAAAAAAAAAAAAAA=="})
OEFFNENFAELLE = [
    ("Klartext ohne Schluessel", KLARTEXT, False, "gelesen"),
    ("Klartext bei verschluesselter Planung", KLARTEXT, True, "fehler"),
    ("Behaelter unter demselben Schluessel", behaelter(), True, "gelesen"),
    ("Behaelter ohne Schluessel", behaelter(), False, "fehler"),
    ("Behaelter unter anderem Schluessel", behaelter(kennung="11" * 16), True, "fehler"),
    ("Behaelter mit Inhalt planung", behaelter(inhalt="planung"), True, "fehler"),
    ("Behaelter mit Inhalt sitzplaene", behaelter(inhalt="sitzplaene"), True, "fehler"),
    ("Planungsdatei statt Status", '{"typ":"unterrichtsplanung","version":2,"eintraege":[]}', False, "fehler"),
    ("kein JSON", 'kein JSON', True, "fehler"),
    ("leer ohne Schluessel", '', False, "null"),
    ("leer mit Schluessel", '', True, "null"),
    ("andere Fassung ohne Schluessel", '{"version":2,"eintraege":{}}', False, "fremd"),
]

# Die Gründe im ganzen Wortlaut (seit 2.9.7, E1703): je Fall oben der Satz, mit dem die Web App ihn abweist.
STATUSWORTLAUTE = [
    ("Wortlaut: ohne Fassung",  # W5b-46
     "Der Stand hat keine Fassungsnummer. Er stammt aus einer nicht mehr unterstützten Fassung der Web App und wird "
     "nicht übernommen."),
    ("Wortlaut oeffnen: Behaelter ohne Schluessel",  # W5b-23
     "Die Statusdatei ist verschlüsselt, diese Planung aber nicht. Darum wird die Statusdatei nicht übernommen."),
    ("Wortlaut oeffnen: Behaelter unter anderem Schluessel",  # W5b-42
     "Die Statusdatei ist mit einem anderen Schlüssel versiegelt, gehört zu einer anderen Kopie und wird nicht "
     "übernommen."),
]


def statusFaelleLaufen(skript: str, deklarationen: str) -> int:
    """Laesst `statusstandLesen` der Web App ueber STATUSFAELLE laufen; Zahl der Abweichungen."""
    konstante = re.search(r"^const STATUS_VERSION = (\d+);", skript, re.M)
    if not konstante:
        print("  STATUS_VERSION nicht gefunden.")
        return 1
    statustyp = re.search(r"^const STATUS_TYP = \"[^\"]+\";", skript, re.M)
    if not statustyp:
        print("  STATUS_TYP nicht gefunden.")
        return 1
    probe = deklarationen + "\n" + konstante.group(0) + "\n" + statustyp.group(0) + "\n"
    for name in ("statusstandLesen", "statusstandDeuten", "statusFassungGilt", "istBehaelter",
                 "statusstandOeffnen"):
        probe += pruefhilfen.funktion(skript, name) + "\n"
    # Der Behaelter wird hier nur der Form nach geprueft: Kopf ohne Base64,
    # Entsiegeln liefert einen gueltigen Klartext-Status.
    probe += f"""
const KLARTEXT = {json.dumps(KLARTEXT)};
function kopfLesen(zerlegt) {{
  return {{ inhalt: textwert(zerlegt.inhalt), kennung: textwert(zerlegt.schluesselkennung) }};
}}
async function behaelterOeffnen(kopf, tresor) {{ return KLARTEXT; }}
const zustand = {{ tresor: null }};
function einordnen(fehler) {{
  if (fehler instanceof Statusfremd) return "fremd";
  return fehler instanceof Planungsfehler ? "fehler" : "Ausnahme: " + String(fehler);
}}
const STATUSFAELLE = {json.dumps([[n, t] for n, t, _e in STATUSFAELLE], ensure_ascii=False)};
const OEFFNENFAELLE = {json.dumps([[n, t, s] for n, t, s, _e in OEFFNENFAELLE], ensure_ascii=False)};
const ausgabe = [];
for (const [name, text] of STATUSFAELLE) {{
  let ergebnis;
  try {{
    ergebnis = statusstandLesen(text) === null ? "null" : "gelesen";
  }} catch (fehler) {{
    ergebnis = einordnen(fehler);
    ausgabe.push(["Wortlaut: " + name, String(fehler && fehler.message)]);
  }}
  ausgabe.push([name, ergebnis]);
}}
(async () => {{
  for (const [name, text, mitTresor] of OEFFNENFAELLE) {{
    zustand.tresor = mitTresor ? {{ kennung: "{"00" * 16}" }} : null;
    let ergebnis;
    try {{
      ergebnis = (await statusstandOeffnen(text)) === null ? "null" : "gelesen";
    }} catch (fehler) {{
      ergebnis = einordnen(fehler);
      ausgabe.push(["Wortlaut oeffnen: " + name, String(fehler && fehler.message)]);
    }}
    ausgabe.push(["oeffnen: " + name, ergebnis]);
  }}
  print(JSON.stringify(ausgabe));
}})();
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0:
        print("jsc meldet einen Fehler (Statusleser):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict(json.loads(lauf.stdout))
    fehler = 0
    alle = [(n, e) for n, _t, e in STATUSFAELLE] + [("oeffnen: " + n, e) for n, _t, _s, e in OEFFNENFAELLE]
    for name, erwartet in alle:
        ist = ergebnisse.get(name, "kein Ergebnis")
        if ist != erwartet:
            fehler += 1
            print(f"  ABWEICHUNG Statusdatei, {name}: erwartet {erwartet!r}, Web App {ist!r}")
        else:
            print(f"  stimmt    Statusdatei, {name}")
    for name, soll in STATUSWORTLAUTE:
        ist = ergebnisse.get(name, "kein Ergebnis")
        if ist != soll:
            fehler += 1
            print(f"  ABWEICHUNG Statusdatei, {name}: erwartet {soll!r}, Web App {ist!r}")
        else:
            print(f"  stimmt    Statusdatei, {name}")
    return fehler


# Der Kommentar der Statusdatei (B52, v74, E208): `kommentarKuerzen` der Web App
# wie `Statusdatei.lesen` der App — bereinigen, stutzen, kappen, was das Kappen
# am Ende freilegt, weg. Dieselben Faelle stehen in DateiPruefungen.swift
# („Zwillinge“); dazu je Fall: Zweimal gekuerzt ist einmal gekuerzt.
_A = "a" * (20000 - 1)
KOMMENTARFAELLE = [
    ("Leerzeichen an der Grenze", _A + " b", _A),
    ("Zeilenumbruch an der Grenze", _A + "\nb", _A),
    ("CRLF an der Grenze", _A + "\r\nb", _A),
    ("NEL an der Grenze", _A + chr(0x85) + "b", _A),
    ("U+2028 an der Grenze", _A + chr(0x2028) + "b", _A),
    ("NBSP an der Grenze", _A + chr(0xA0) + "b", _A),
    ("Leerraum innen bleibt", "  a  b  ", "a  b"),
    ("Steuerzeichen und Rand", chr(7) + " x " + chr(0x202E), "x"),
    ("kurz und ohne Rand", "Gut gelaufen.", "Gut gelaufen."),
]


def kommentarFaelleLaufen(skript: str, deklarationen: str) -> int:
    """Laesst die echte `kommentarKuerzen` ueber KOMMENTARFAELLE laufen; Zahl der Abweichungen."""
    grenze = re.search(r"^const STATUS_KOMMENTAR_MAX = [A-Z_]+;", skript, re.M)
    if not grenze:
        print("  STATUS_KOMMENTAR_MAX nicht gefunden.")
        return 1
    probe = deklarationen + "\n" + grenze.group(0) + "\n" + pruefhilfen.funktion(skript, "kommentarKuerzen") + f"""
const FAELLE = {json.dumps([[n, roh] for n, roh, _e in KOMMENTARFAELLE], ensure_ascii=True)};
const ausgabe = [];
for (const [name, roh] of FAELLE) {{
  const einmal = kommentarKuerzen(roh);
  ausgabe.push([name, einmal, kommentarKuerzen(einmal) === einmal]);
}}
print(JSON.stringify(ausgabe));
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0:
        print("jsc meldet einen Fehler (Kommentar):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = {name: (ist, fest) for name, ist, fest in json.loads(lauf.stdout)}
    fehler = 0
    for name, _roh, erwartet in KOMMENTARFAELLE:
        ist, fest = ergebnisse.get(name, (None, False))
        if ist != erwartet or not fest:
            fehler += 1
            laenge = "—" if ist is None else len(ist)
            print(f"  ABWEICHUNG Kommentar, {name}: erwartet {len(erwartet)} Zeichen, "
                  f"Web App {laenge}{'' if fest else ', beim zweiten Mal anders'}")
        else:
            print(f"  stimmt    Kommentar, {name}")
    return fehler


# Das Merken im Browser (`statusMerken`/`inSpeicherSchreiben`): Gemerkt heißt
# gespeichert. Ein gescheitertes `setItem` gilt nicht als erledigt und wird
# beim naechsten Ruf nachgeholt — ohne ein zweites Versiegeln, und ohne einen
# zweiten Schreibvorgang, wenn der Stand schon liegt (1.4.3). Attrappen fuer
# Speicher, Versiegeln und Meldung; `jsc` traegt die Promises aus.
MERKFAELLE = [
    # Die Warnung im ganzen Wortlaut (W5b-25; seit 2.9.7, E1703).
    ("Klartext: Fehlschlag, dann nachgeholt ohne Aenderung",
     {"versuche": 2, "gespeichert": 1, "gespeichertMarke": 1, "warnungen": 1,
      "warntext": "Dieser Browser erlaubt kein Zwischenspeichern. Bitte den Status jetzt über die Diskette ablegen."}),
    ("Klartext: kein zweites Schreiben ohne Aenderung", {"versuche": 2}),
    ("Klartext: Neue Marke schreibt genau einmal", {"versuche": 3, "gespeichertMarke": 2}),
    ("Verschluesselt: Chiffrat bereit, Schreiben nachgeholt ohne neues Versiegeln",
     {"versiegelt": 1, "versuche": 5, "statusChiffratMarke": 3, "gespeichertMarke": 3, "warnungen": 2}),
    ("Verschluesselt: ohne Aenderung weder versiegelt noch geschrieben", {"versiegelt": 1, "versuche": 5}),
    ("Warnung nach jedem Erfolg wieder scharf", {"warnungen": 3, "merkenVerwehrt": True}),
    ("Fremder Stand im Speicher: nichts geschrieben, nichts gemerkt", {"versuche": 6, "gespeichertMarke": 3}),
    # B13: Ein Planungswechsel (statusWiederaufnehmen erhoeht merkLauf) waehrend
    # des Versiegelns — der ueberholte Lauf schreibt nichts unter den neuen Schluessel.
    ("Planungswechsel waehrend des Versiegelns: nichts geschrieben",
     {"versiegelt": 3, "versuche": 6, "gespeichertMarke": 3}),
    ("Ohne Wechsel schreibt der Lauf wie gewohnt", {"versiegelt": 4, "versuche": 7, "gespeichertMarke": 8}),
    # F05: Scheitert das Versiegeln eines ueberholten Laufs, bleibt die neue
    # Planung ohne Warnung und ohne Sperre; der eigene Lauf warnt weiter.
    ("Planungswechsel waehrend des Versiegelns, Versiegeln scheitert: keine Warnung",
     {"versiegelt": 5, "versuche": 7, "warnungen": 3, "merkenVerwehrt": False}),
    ("Versiegeln der eigenen Planung scheitert: Warnung",
     {"versiegelt": 6, "versuche": 7, "warnungen": 4, "merkenVerwehrt": True}),
    # R-BF5-08, E1100 (BF5a): Solange die Wiederaufnahme den Stand der offenen Planung liest, merkt nichts — ⌘S und die
    # Diskette rufen als Erstes `statusMerken`, und der noch leere Status schriebe über den ungelesenen Stand.
    ("Während die Wiederaufnahme liest: nichts gemerkt, danach wie gewohnt",
     {"waehrendGeschrieben": 0, "waehrendVersiegelt": 0, "danachGeschrieben": 1, "danachVersiegelt": 1}),
]


SCHREIBFAELLE = [
    ("Ungestoert: geschrieben und gesichert", {"geschrieben": ["A:text:klar"], "gesichert": 1}),
    # B13: Wechselt die Planung (und mit ihr die Zieldatei), waehrend der Vorgang
    # liest, schreibt er nicht in die neue Datei.
    ("Planungswechsel waehrend des Lesens: nichts in die neue Datei geschrieben",
     {"geschrieben": ["A:text:klar"], "gesichert": 1}),
    # B13: Ein Fehler des ueberholten Vorgangs loest die neue Verbindung nicht.
    ("Fehler nach Neuverbindung: Die neue Verbindung bleibt",
     {"geschrieben": ["A:text:klar"], "verbunden": "D", "schreibtGerade": False}),
    ("Danach schreibt die neue Verbindung", {"geschrieben": ["A:text:klar", "D:text:klar"], "gesichert": 2}),
    # B22: Wechselt die Verbindung, waehrend der Strom schreibt, wird er
    # verworfen (abort), nicht geschlossen — nichts landet in der Datei.
    ("Wechsel waehrend des Schreibens: Strom verworfen, nicht geschlossen",
     {"geschlossen": 2, "abgebrochen": 1, "gesichert": 2, "verbunden": "F", "schreibtGerade": False}),
    ("Danach schreibt die Verbindung F", {"geschrieben": ["A:text:klar", "D:text:klar", "E:text:klar", "F:text:klar"],
                                         "geschlossen": 3, "gesichert": 3}),
]


def groessenteile(skript: str, mitGrenze: bool = True) -> str:
    """`utf8Laenge`, `statusPasst` und ihre Meldungen (R96-02) für Proben, die einzelne Funktionen herauslösen — vor 2.9.1
    gibt es sie nicht, dann bleibt die Probe ohne sie (niemand ruft sie)."""
    try:
        teile = [pruefhilfen.funktion(skript, "utf8Laenge"), pruefhilfen.funktion(skript, "statusPasst"),
                 pruefhilfen.konstante(skript, "STATUS_ZU_GROSS"), pruefhilfen.konstante(skript, "STATUS_ZU_GROSS_GRUND")]
    except SystemExit:
        return ""
    if mitGrenze:
        teile.insert(0, pruefhilfen.konstante(skript, "MAX_STATUSGROESSE"))
    return "\n".join(teile) + "\n"


# R96-02 (v97, E1268): Die fertige Statusdatei wird in Byte gemessen, bevor sie geschrieben, geteilt oder geladen wird.
# Echte Funktionen der Web App (Abschnitt der Statuskonstanten, `inDateiSchreiben`, `dateiHerausgeben`, `herunterladen`,
# `statusGesichert`); Attrappen für Datei, Teilen-Blatt, Dokument, Melder und Behälter (Länge wie `behaelterVersiegeln`:
# Base64 von Klartext plus 16 Byte). Zuerst rot an 2.9.0 (Nachstellung zur Review, R96-02).
GROESSEN_STUBS = r"""
let meldungen = [], geteilt = 0, geladen = 0, gelesen = 0;
function melden(t) { meldungen.push(String(t)); }
function statusKnopfNachfuehren() {}
function kopfLesen(z) { return { inhalt: textwert(z.inhalt), kennung: textwert(z.schluesselkennung) }; }
async function behaelterOeffnen(kopf, tresor) { return ""; }
async function behaelterVersiegeln(text, inhalt, tresor) {
  const laenge = 4 * Math.ceil((utf8Laenge(text) + 16) / 3);
  return JSON.stringify({ typ: TRESOR_TYP, version: TRESOR_VERSION, inhalt, schluesselkennung: tresor.kennung,
                          verfahren: TRESOR_VERFAHREN, nonce: "AAAAAAAAAAAAAAAA", wicklungen: [], daten: "A".repeat(laenge) });
}
const AUSGABE_VERFALLEN = "verfallen";
let platte = "";
const datei = { name: "current_status.json",
  getFile: async () => { gelesen += 1; return { size: utf8Laenge(platte), text: async () => platte }; },
  createWritable: async () => { let puffer = "";
    return { write: async (t) => { puffer += t; }, close: async () => { platte = puffer; }, abort: async () => {} }; } };
class File { constructor(teile, name) { this.inhalt = teile.join(""); this.name = name; } }
const URL = { createObjectURL: () => { geladen += 1; return "blob:x"; }, revokeObjectURL: () => {} };
const document = { createElement: () => ({ click() {}, remove() {} }), body: { append() {} } };
const window = { setTimeout: () => 0 };
let teilenGeht = true;
const navigator = { canShare: () => teilenGeht, share: () => { geteilt += 1; return new Promise(() => {}); } };
const zustand = {};
function neu(planung, status, tresor = null, verbunden = true) {
  Object.assign(zustand, { planung, tresor, status, zieldatei: verbunden ? datei : null,
                           zieldateiFuer: verbunden ? planung.erstellt : "", schreibtGerade: false, schreibLauf: 0,
                           statusMarke: 1, statusOffen: true, zieldateiFremdGemeldet: false, oeffnenUebernommen: 1,
                           zuGrossDatei: null, zuGrossMarke: null });
  meldungen = []; geteilt = 0; geladen = 0; gelesen = 0;
}
const stempel = "2026-11-10T08:00:00.000Z";
const lang = "x".repeat(MAX_TEXTLAENGE);
const kennungen = (n, vor) => Array.from({ length: n }, (_, i) => `${vor}${i}`);
const planMit = (ids) => ({ titel: "A", erstellt: "a", eintraege: ids.map((id) => ({ id })) });
const eintraege = (ids, kommentar) => { const e = Object.create(null);
  ids.forEach((id) => { e[id] = { erledigt: true, kommentar, geaendert: stempel }; }); return e; };
const dateiText = (e) => JSON.stringify({ typ: STATUS_TYP, version: STATUS_VERSION, gespeichert: stempel, planungstitel: "A",
                                          eintraege: e });
/** Ein Stand, dessen fertige Ausgabe (nach dem Versiegeln) knapp unter der Grenze liegt: erst die Zahl voller
    Einträge, dann die Länge des letzten Kommentars, je durch Halbieren (BI1N-04). */
async function knappUnter(tresor) {
  zustand.planung = { titel: "A", erstellt: "a", eintraege: [] };
  const id = (i) => `k${String(i).padStart(4, "0")}`;
  const stand = (n, rest) => { const e = Object.create(null);
    for (let i = 0; i < n; i += 1) e[id(i)] = { erledigt: true, kommentar: lang, geaendert: stempel };
    if (rest >= 0) e[id(n)] = { erledigt: true, kommentar: "x".repeat(rest), geaendert: stempel };
    return e; };
  const passt = async (e) => utf8Laenge(await statusAlsDatei(e, tresor)) <= MAX_STATUSGROESSE;
  let lo = 0, hi = 1000;
  while (lo < hi) { const m = Math.ceil((lo + hi) / 2); if (await passt(stand(m, -1))) lo = m; else hi = m - 1; }
  let a = -1, b = MAX_TEXTLAENGE;  // -1: kein Zusatzeintrag (R97-W1-05)
  while (a < b) { const m = Math.ceil((a + b) / 2); if (await passt(stand(lo, m))) a = m; else b = m - 1; }
  return stand(lo, a);
}
const ergebnis = (vorher) => ({ verbunden: zustand.zieldatei ? zustand.zieldatei.name : null, bytegleich: platte === vorher,
                                 offen: zustand.statusOffen, meldungen: meldungen.slice(), geteilt, geladen, gelesen });
const aus = [];
(async () => {
  const ids = kennungen(450, "v"), plan = planMit(ids);
  // G1: Datei und Gerät je unter der Grenze, vereint darüber — beim ersten Verbinden.
  platte = dateiText(eintraege(ids.slice(0, 225), lang)); let vorher = platte;
  neu(plan, eintraege(ids.slice(225), lang)); await inDateiSchreiben(true, true); aus.push(["G1", ergebnis(vorher)]);
  // G1u: Gegenfall klein.
  platte = dateiText(eintraege(ids.slice(0, 2), "kurz")); vorher = platte;
  neu(plan, eintraege(ids.slice(2, 4), "kurz")); await inDateiSchreiben(true, true); aus.push(["G1u", ergebnis(vorher)]);
  // G2: schon verbunden, der Stand des Geräts allein über der Grenze, Tipp auf die Diskette.
  platte = dateiText(eintraege(ids.slice(0, 2), "kurz")); vorher = platte;
  neu(plan, eintraege(ids, lang)); await inDateiSchreiben(true, false); aus.push(["G2", ergebnis(vorher)]);
  // G2b: dasselbe über die Uhr, zum ersten Mal: einmal gemeldet (E1278).
  neu(plan, eintraege(ids, lang)); await inDateiSchreiben(false, false); aus.push(["G2b", ergebnis(vorher)]);
  // G2c: die Uhr noch einmal, ohne Änderung: still, und gelesen wird nicht (E1278).
  meldungen = []; gelesen = 0; await inDateiSchreiben(false, false); aus.push(["G2c", ergebnis(vorher)]);
  // G2d: nach einer Änderung rechnet die Uhr wieder, meldet aber nicht noch einmal; G2e: der Tipp meldet immer.
  zustand.statusMarke = 2; meldungen = []; gelesen = 0; await inDateiSchreiben(false, false);
  aus.push(["G2d", ergebnis(vorher)]);
  meldungen = []; gelesen = 0; await inDateiSchreiben(true, false); aus.push(["G2e", ergebnis(vorher)]);
  // G2f (BI1N-03): ein gelungenes Schreiben setzt zurück — klein geschrieben, dann wieder groß: die Uhr meldet erneut.
  zustand.status = eintraege(ids.slice(0, 2), "kurz"); zustand.statusMarke = 3; zustand.statusOffen = true;
  await inDateiSchreiben(false, false); aus.push(["G2f1", ergebnis(vorher)]);
  zustand.status = eintraege(ids, lang); zustand.statusMarke = 4; zustand.statusOffen = true; meldungen = [];
  await inDateiSchreiben(false, false); aus.push(["G2f2", ergebnis(vorher)]);
  // G2g (BI1N-03): ein anderes Datei-Objekt (neu gewählt, gleicher Inhalt) bei gleicher Marke — die Uhr rechnet und meldet.
  const datei2 = { ...datei }; zustand.zieldatei = datei2; meldungen = []; gelesen = 0;
  await inDateiSchreiben(false, false); aus.push(["G2g", ergebnis(vorher)]); zustand.zieldatei = datei;
  // G2h (BI1N-01, R97-W1-03): Die Uhr läuft nach einer Änderung, schon einmal gemeldet; ihr Lesen hält an. Ein Tipp
  // dazwischen sagt „Die Datei wird bereits geschrieben …“ und gibt die Meldung frei — der Vorgang meldet die Grenze danach.
  let freigeben = null, halten = true;
  // Nur das erste Lesen hält an (R97-W1N-01): Liefe der Tipp selbst ins Lesen, hinge die Probe sonst.
  const gehalten = { ...datei, getFile: async () => {
    if (halten) { halten = false; await new Promise((r) => { freigeben = r; }); }
    return datei.getFile(); } };
  zustand.zieldatei = gehalten; zustand.zuGrossDatei = gehalten; zustand.zuGrossMarke = zustand.statusMarke;
  zustand.statusMarke += 1; meldungen = [];
  const laufend = inDateiSchreiben(false, false);
  const angehalten = freigeben !== null;  // die Uhr steht im ersten Lesen, wenn der Tipp kommt
  await inDateiSchreiben(true, false);
  const frei = zustand.zuGrossDatei === null;
  if (freigeben) freigeben();
  await laufend;
  aus.push(["G2h", { angehalten, frei, meldungen: meldungen.slice() }]); zustand.zieldatei = datei;
  // G2i (F100-11 a, R3-01; 2.9.8): Der Tipp in einen laufenden Vorgang der Uhr sagt zu, dass der Stand gleich in der
  // Datei steht. Endet der Vorgang auf einem Weg, auf dem die Uhr allein schweigt, sagt er es nach der Zusage.
  const haltend = (basis) => { let frei = null, halt = true;
    const d = { ...basis, getFile: async () => { if (halt) { halt = false; await new Promise((r) => { frei = r; }); }
                                                  return basis.getFile(); } };
    return { d, freigeben: () => { if (frei) frei(); }, steht: () => frei !== null }; };
  const klein = () => { platte = dateiText(eintraege(ids.slice(0, 2), "kurz")); return platte; };
  const zugesagt = async (name, basis, vorbereiten) => {
    for (const tipp of [true, false]) {
      vorher = vorbereiten(); neu(plan, eintraege(ids.slice(2, 4), "kurz"));
      const h = haltend(basis()); zustand.zieldatei = h.d; meldungen = [];
      if (name === "G2i2") zustand.zieldateiFremdGemeldet = true;
      const laufend = inDateiSchreiben(false, false);
      const angehalten = h.steht();
      if (tipp) await inDateiSchreiben(true, false);
      h.freigeben(); await laufend;
      const erste = meldungen.slice(); meldungen = [];
      // Danach die Uhr allein: Die Zusage ist verbraucht, sie schweigt wie zuvor.
      zustand.statusMarke += 1; await inDateiSchreiben(false, false);
      aus.push([name + (tipp ? "" : "u"), { angehalten, meldungen: erste, danach: meldungen.slice(), bytegleich: platte === vorher,
                                          zusageFrei: zustand.schreibZusage == null }]);
    }
    zustand.zieldatei = datei;
  };
  // G2i1: Die verbundene Datei ist übergroß.
  await zugesagt("G2i1", () => ({ ...datei, getFile: async () => ({ size: MAX_STATUSGROESSE + 1, text: async () => "" }) }), klein);
  // G2i2: Die verbundene Datei ist keine Statusdatei, und das ist schon einmal gemeldet.
  await zugesagt("G2i2", () => datei, () => { platte = "kein JSON"; return platte; });
  // G2i3: Die Datei lässt sich nicht lesen.
  await zugesagt("G2i3", () => ({ ...datei, getFile: async () => { throw new Error("fort"); } }), klein);
  // G2i4, Gegenfall: Gelingt der Vorgang, bleibt es bei der Zusage — keine zweite Meldung.
  await zugesagt("G2i4", () => datei, klein);
  // G2j (R3-02): Erstes Verbinden, während ein Vorgang der vorigen Verbindung noch läuft. Der ist überholt und schreibt
  // nicht mehr; die neu gewählte Datei wird geprüft wie bei jedem ersten Verbinden — hier die Statusdatei einer anderen
  // Planung, die nicht verbunden wird (E1177).
  {
    vorher = klein(); neu(plan, eintraege(ids.slice(2, 4), "kurz"));
    const h = haltend(datei); zustand.zieldatei = h.d; meldungen = [];
    const laufend = inDateiSchreiben(false, false);
    let platteB = dateiText(eintraege(["fremd1"], "x")); const vorherB = platteB;
    const dateiB = { name: "andere.json",
      getFile: async () => ({ size: utf8Laenge(platteB), text: async () => platteB }),
      createWritable: async () => { let p = "";
        return { write: async (t) => { p += t; }, close: async () => { platteB = p; }, abort: async () => {} }; } };
    zustand.zieldatei = dateiB;
    const erstes = await inDateiSchreiben(true, true);
    const nachErstem = { verbunden: zustand.zieldatei ? zustand.zieldatei.name : null, meldungen: meldungen.slice() };
    h.freigeben(); await laufend;
    aus.push(["G2j", { erstes, verbunden: nachErstem.verbunden, meldungen: nachErstem.meldungen, bBytegleich: platteB === vorherB,
                       aBytegleich: platte === vorher, amEnde: meldungen.slice(), schreibt: zustand.schreibtGerade }]);
    zustand.zieldatei = datei;
  }
  // G2i5 (Z-BP5-03): Nach der Zusage scheitert das Schreiben selbst — die Verbindung ist hin, und das wird gesagt.
  for (const tipp of [true, false]) {
    vorher = klein(); neu(plan, eintraege(ids.slice(2, 4), "kurz"));
    const h = haltend({ ...datei, createWritable: async () => { throw new Error("entzogen"); } });
    zustand.zieldatei = h.d; meldungen = [];
    const laufend = inDateiSchreiben(false, false);
    if (tipp) await inDateiSchreiben(true, false);
    h.freigeben(); await laufend;
    aus.push(["G2i5" + (tipp ? "" : "u"), { meldungen: meldungen.slice(), bytegleich: platte === vorher,
                                          verbunden: zustand.zieldatei ? zustand.zieldatei.name : null }]);
  }
  zustand.zieldatei = datei;
  // G2i7 (Z-BP5-01): Dieselbe Planung neu geöffnet — die Datei bleibt dieselbe, der alte Vorgang wartet noch. Sein Ende
  // verbraucht die Zusage nicht, die dem neuen Vorgang gilt.
  {
    vorher = klein(); neu(plan, eintraege(ids.slice(2, 4), "kurz"));
    const frei = [];
    const d = { ...datei, getFile: async () => { await new Promise((r) => { frei.push(r); });
                                                  return { size: MAX_STATUSGROESSE + 1, text: async () => "" }; } };
    zustand.zieldatei = d; meldungen = [];
    const alt = inDateiSchreiben(false, false);
    // Wie `statusWiederaufnehmen`: ein neues Objekt der Planung, die Sperre frei, die Zusage zurück.
    zustand.planung = { ...plan }; zustand.schreibLauf += 1; zustand.schreibtGerade = false; zustand.schreibZusage = null;
    const laufend = inDateiSchreiben(false, false);
    await inDateiSchreiben(true, false);
    frei[0](); await alt;
    const zusageSteht = zustand.schreibZusage === d;
    frei[1](); await laufend;
    aus.push(["G2i7", { halten: frei.length, zusageSteht, meldungen: meldungen.slice(), zusageFrei: zustand.schreibZusage == null }]);
    zustand.zieldatei = datei;
  }
  // G2i8 (Z-BP5-02, E2070): Der Vorgang der Uhr hat den Stand schon gelesen und steht vor dem Schreiben, dann kommen
  // eine Änderung und der Tipp. Der Vorgang gelingt, die Änderung fehlt in der Datei: Die Zusage bleibt stehen, der Stand
  // bleibt offen. Scheitert der nächste Vorgang der Uhr, sagt er es (G2i8). Gelingt er, trägt er die Änderung nach und
  // verbraucht die Zusage still (G2i8g). Ohne Tipp schweigt die Uhr wie bisher (G2i8u).
  for (const art of ["scheitert", "gelingt", "ohneTipp"]) {
    vorher = klein(); neu(plan, eintraege(ids.slice(2, 4), "kurz"));
    let kaputt = false, frei = null, halt = true;
    const d = { ...datei, createWritable: async () => {
      if (kaputt) throw new Error("entzogen");
      if (halt) { halt = false; await new Promise((r) => { frei = r; }); }
      return datei.createWritable(); } };
    const steht = (id) => Object.keys(JSON.parse(platte).eintraege).includes(id);
    zustand.zieldatei = d; meldungen = [];
    const laufend = inDateiSchreiben(false, false);
    for (let i = 0; i < 500 && frei === null; i += 1) await Promise.resolve();  // begrenzt: bis vor das Schreiben
    const angehalten = frei !== null;
    zustand.status = { ...zustand.status, ...eintraege([ids[4]], "spät") }; zustand.statusMarke += 1;
    if (art !== "ohneTipp") await inDateiSchreiben(true, false);
    if (frei) frei();
    await laufend;
    const nachErstem = { zusageSteht: zustand.schreibZusage === d, offen: zustand.statusOffen, geschrieben: steht(ids[3]),
                         aenderungFehlt: !steht(ids[4]) };
    const erste = meldungen.slice(); meldungen = [];
    kaputt = art !== "gelingt";
    await inDateiSchreiben(false, false);
    aus.push(["G2i8" + (art === "scheitert" ? "" : art === "gelingt" ? "g" : "u"),
              { angehalten, ...nachErstem, meldungen: erste, danach: meldungen.slice(), nachgetragen: steht(ids[4]),
                zusageFrei: zustand.schreibZusage == null, verbunden: zustand.zieldatei !== null }]);
    zustand.zieldatei = datei;
  }
  // G2i8s (Z-N4-02): Derselbe Ablauf, aber der laufende Vorgang scheitert selbst (zu große Datei). Er sagt es, und damit
  // ist die Zusage verbraucht, auch wenn die Marke weiterging: Der nächste Vorgang meldet es nicht noch einmal.
  {
    vorher = klein(); neu(plan, eintraege(ids.slice(2, 4), "kurz"));
    const h = haltend({ ...datei, getFile: async () => ({ size: MAX_STATUSGROESSE + 1, text: async () => "" }) });
    zustand.zieldatei = h.d; meldungen = [];
    const laufend = inDateiSchreiben(false, false);
    const angehalten = h.steht();
    zustand.status = { ...zustand.status, ...eintraege([ids[4]], "spät") }; zustand.statusMarke += 1;
    await inDateiSchreiben(true, false);
    h.freigeben(); await laufend;
    const zusageSteht = zustand.schreibZusage === h.d;
    const erste = meldungen.slice(); meldungen = [];
    await inDateiSchreiben(false, false);
    aus.push(["G2i8s", { angehalten, zusageSteht, bytegleich: platte === vorher, meldungen: erste, danach: meldungen.slice() }]);
    zustand.zieldatei = datei;
  }
  // G2j2 (Z-BP5-03): Endet der überholte Vorgang, während das erste Verbinden noch läuft, bleibt dessen Sperre stehen.
  {
    vorher = klein(); neu(plan, eintraege(ids.slice(2, 4), "kurz"));
    const h = haltend(datei); zustand.zieldatei = h.d; meldungen = [];
    const laufend = inDateiSchreiben(false, false);
    let platteB = "";
    const hB = haltend({ name: "neu.json", getFile: async () => ({ size: 0, text: async () => platteB }),
      createWritable: async () => { let p = "";
        return { write: async (t) => { p += t; }, close: async () => { platteB = p; }, abort: async () => {} }; } });
    zustand.zieldatei = hB.d;
    const erstes = inDateiSchreiben(true, true);
    h.freigeben(); await laufend;
    const sperreSteht = zustand.schreibtGerade === true;
    hB.freigeben(); const geschrieben = await erstes;
    aus.push(["G2j2", { sperreSteht, geschrieben, verbunden: zustand.zieldatei ? zustand.zieldatei.name : null,
                        bGeschrieben: platteB !== "", aBytegleich: platte === vorher, schreibt: zustand.schreibtGerade }]);
    zustand.zieldatei = datei;
  }
  // G2j3 (F104-09 (1), seit 2.9.9): „Neue Statusdatei anlegen …“, während ein Vorgang der vorigen Verbindung noch läuft —
  // dasselbe wie G2j: Der Vorgang ist überholt, die neue Datei wird sofort geschrieben, ohne „Die Datei wird bereits …“.
  // Gegenfall G2j3u: Läuft der Vorgang derselben Datei, bleibt es bei der Zusage.
  for (const andere of [true, false]) {
    vorher = klein(); neu(plan, eintraege(ids.slice(2, 4), "kurz"));
    const h = haltend(datei); zustand.zieldatei = h.d; meldungen = [];
    const laufend = inDateiSchreiben(false, false);
    const angehalten = h.steht();
    let platteB = "";
    const dateiB = { name: "neu.json", getFile: async () => ({ size: utf8Laenge(platteB), text: async () => platteB }),
      createWritable: async () => { let p = "";
        return { write: async (t) => { p += t; }, close: async () => { platteB = p; }, abort: async () => {} }; } };
    if (andere) zustand.zieldatei = dateiB;
    const geschrieben = await inDateiSchreiben(true);
    const sofort = { geschrieben, bTraegt: platteB !== "", meldungen: meldungen.slice() };
    h.freigeben(); await laufend;
    aus.push(["G2j3" + (andere ? "" : "u"), { angehalten, ...sofort, aBytegleich: platte === vorher,
      verbunden: zustand.zieldatei ? zustand.zieldatei.name : null, schreibt: zustand.schreibtGerade }]);
    zustand.zieldatei = datei;
  }
  // G1k, G3k2 (BI1N-04): im Dateiweg knapp unter der Grenze — Klartext und Behälter werden geschrieben.
  for (const [name, tresor] of [["G1k", null], ["G3k2", { kennung: "00".repeat(16) }]]) {
    const knapp = await knappUnter(tresor);
    platte = ""; neu(planMit(Object.keys(knapp)), knapp, tresor);
    await inDateiSchreiben(true, false);
    aus.push([name, { geschrieben: platte !== "", offen: zustand.statusOffen,
                     knapp: utf8Laenge(platte) <= MAX_STATUSGROESSE && utf8Laenge(platte) > MAX_STATUSGROESSE - 64 }]);
  }
  // G2ä: in Zeichen unter, in Byte über der Grenze (225 Kommentare aus „ä“, BI1-02).
  // Die Fälle davor hinterlassen eine große Datei — G2ä beginnt mit der kleinen.
  platte = dateiText(eintraege(ids.slice(0, 2), "kurz")); vorher = platte;
  neu(plan, eintraege(ids.slice(0, 225), "ä".repeat(MAX_TEXTLAENGE)));
  aus.push(["G2zk", { zeichenUnter: statusAlsText(zustand.status).length <= MAX_STATUSGROESSE }]);
  await inDateiSchreiben(true, false); aus.push(["G2ä", ergebnis(vorher)]);
  // G3: verschlüsselt, „Vorhandene Statusdatei wählen …“ mit leerer Datei, Klartext unter, Behälter über der Grenze.
  const ids3 = kennungen(320, "w");
  platte = ""; vorher = platte;
  neu(planMit(ids3), eintraege(ids3, lang), { kennung: "00".repeat(16) });
  aus.push(["G3k", { klartextUnter: statusPasst(statusAlsText(zustand.status)) }]);
  await inDateiSchreiben(true, true); aus.push(["G3", ergebnis(vorher)]);
  // G3n (R97-W1-02): „Neue Statusdatei anlegen …“ — die eben angelegte, leere Datei ist schon verbunden — über der
  // Grenze: Sie bleibt verbunden und leer, der Stand offen, gemeldet.
  platte = ""; vorher = platte;
  neu(planMit(ids3), eintraege(ids3, lang), { kennung: "00".repeat(16) });
  await inDateiSchreiben(true); aus.push(["G3n", ergebnis(vorher)]);
  // G3u: verschlüsselt, Gegenfall klein, mit leerer Datei (an 2.9.0 hätte G3 sie übergroß hinterlassen).
  platte = ""; vorher = platte;
  neu(planMit(ids3), eintraege(ids3.slice(0, 3), "kurz"), { kennung: "00".repeat(16) });
  await inDateiSchreiben(true, true); aus.push(["G3u", ergebnis(vorher)]);
  // G4: Teilen-Blatt mit einem Stand über der Grenze; G4u darunter.
  neu(plan, Object.create(null), null, false); dateiHerausgeben("x".repeat(MAX_STATUSGROESSE + 1)); aus.push(["G4", ergebnis(platte)]);
  neu(plan, Object.create(null), null, false); dateiHerausgeben("x".repeat(MAX_STATUSGROESSE)); aus.push(["G4u", ergebnis(platte)]);
  // G5: Download ohne Teilen-Blatt über der Grenze; G5u darunter.
  teilenGeht = false;
  neu(plan, Object.create(null), null, false); dateiHerausgeben("x".repeat(MAX_STATUSGROESSE + 1)); aus.push(["G5", ergebnis(platte)]);
  neu(plan, Object.create(null), null, false); dateiHerausgeben("x".repeat(MAX_STATUSGROESSE)); aus.push(["G5u", ergebnis(platte)]);
  // U: Länge in Byte und die Grenze selbst.
  aus.push(["U", { a: utf8Laenge("a"), ae: utf8Laenge("ä"), anf: utf8Laenge("„"), smiley: utf8Laenge("😀"),
                  einzeln: utf8Laenge("\uD800x"), tief: utf8Laenge("\uDC00"), hochAmEnde: utf8Laenge("x\uD800"),
                  an: statusPasst("x".repeat(MAX_STATUSGROESSE)),
                  ueber: statusPasst("x".repeat(MAX_STATUSGROESSE + 1)), umlautAn: statusPasst("ä".repeat(MAX_STATUSGROESSE / 2)),
                  umlautUeber: statusPasst("ä".repeat(MAX_STATUSGROESSE / 2) + "x") }]);
  print(JSON.stringify(aus));
})();
"""

D3_GROSS = "„current_status.json“ wurde nicht verbunden und nicht verändert: Der Stand ist zu groß für eine Statusdatei (höchstens 8 MB)."
ZU_GROSS = "Der Stand ist zu groß für eine Statusdatei (höchstens 8 MB) und wurde nicht gesichert."
ZUSAGE = "Die Datei wird bereits geschrieben, gleich steht der Stand darin."
GROESSENFAELLE = [
    ("G1 Verbinden: Datei und Gerät je unter der Grenze, vereint darüber → nicht verbunden, bytegleich, offen",
     {"verbunden": None, "bytegleich": True, "offen": True, "meldungen": [D3_GROSS]}),
    ("G1u Gegenfall klein → verbunden und geschrieben", {"verbunden": "current_status.json", "bytegleich": False, "offen": False}),
    ("G2 verbunden, Gerät über der Grenze, Tipp → nicht geschrieben, offen, Meldung",
     {"verbunden": "current_status.json", "bytegleich": True, "offen": True, "meldungen": [ZU_GROSS]}),
    ("G2b dasselbe über die Uhr, zum ersten Mal → nicht geschrieben, offen, einmal gemeldet (E1278)",
     {"verbunden": "current_status.json", "bytegleich": True, "offen": True, "meldungen": [ZU_GROSS]}),
    ("G2c die Uhr noch einmal ohne Änderung → still, nichts gelesen (E1278)",
     {"bytegleich": True, "offen": True, "meldungen": [], "gelesen": 0}),
    ("G2d nach einer Änderung rechnet die Uhr wieder, meldet aber nicht noch einmal",
     {"bytegleich": True, "offen": True, "meldungen": [], "gelesen": 1}),
    ("G2e der Tipp meldet immer", {"bytegleich": True, "offen": True, "meldungen": [ZU_GROSS], "gelesen": 1}),
    ("G2f1 klein geschrieben setzt die einmalige Meldung zurück", {"bytegleich": False, "offen": False}),
    ("G2f2 danach wieder über der Grenze → die Uhr meldet erneut", {"offen": True, "meldungen": [ZU_GROSS]}),
    ("G2g ein anderes Datei-Objekt bei gleicher Marke → gerechnet und gemeldet", {"gelesen": 1, "meldungen": [ZU_GROSS]}),
    ("G2h Tipp in einen laufenden Vorgang der Uhr → „Die Datei wird bereits geschrieben …“, danach meldet der Vorgang die "
     "Grenze",
     {"angehalten": True, "frei": True,
      "meldungen": ["Die Datei wird bereits geschrieben, gleich steht der Stand darin.", ZU_GROSS]}),
    ("G2i1 F100-11 a, R3-01: Tipp in einen Vorgang der Uhr, die verbundene Datei ist übergroß → nach der Zusage gemeldet",
     {"angehalten": True, "bytegleich": True, "danach": [], "zusageFrei": True,
      "meldungen": [ZUSAGE, "Die verbundene Datei ist zu groß für eine Statusdatei und wurde nicht überschrieben."]}),
    ("G2i1u Gegenfall ohne Tipp: Die Uhr allein schweigt wie bisher", {"angehalten": True, "meldungen": [], "danach": []}),
    ("G2i2 F100-11 a, R3-01: Tipp in einen Vorgang der Uhr, fremde Datei schon einmal gemeldet → nach der Zusage gemeldet",
     {"angehalten": True, "bytegleich": True, "danach": [], "zusageFrei": True,
      "meldungen": [ZUSAGE, "Die verbundene Datei wurde nicht überschrieben: Die vorhandene Statusdatei ist kein "
                    "lesbares JSON."]}),
    ("G2i2u Gegenfall ohne Tipp: Die Uhr allein schweigt wie bisher", {"angehalten": True, "meldungen": [], "danach": []}),
    ("G2i3 F100-11 a: Tipp in einen Vorgang der Uhr, die Datei lässt sich nicht lesen → nach der Zusage gemeldet",
     {"angehalten": True, "bytegleich": True, "danach": [], "zusageFrei": True,
      "meldungen": [ZUSAGE, "Die verbundene Datei ließ sich nicht lesen und wurde nicht überschrieben."]}),
    ("G2i3u Gegenfall ohne Tipp: Die Uhr allein schweigt wie bisher", {"angehalten": True, "meldungen": [], "danach": []}),
    ("G2i4 Gegenfall: Der Vorgang gelingt → es bleibt bei der Zusage, geschrieben, keine zweite Meldung",
     {"angehalten": True, "bytegleich": False, "meldungen": [ZUSAGE], "danach": [], "zusageFrei": True}),
    ("G2i4u Gegenfall ohne Tipp: Die Uhr schreibt still", {"angehalten": True, "bytegleich": False, "meldungen": [], "danach": []}),
    ("G2j R3-02: Erstes Verbinden neben einem überholten Vorgang → geprüft wie jedes erste Verbinden, nicht ungeprüft "
     "verbunden",
     {"erstes": False, "verbunden": None, "bBytegleich": True, "aBytegleich": True, "schreibt": False,
      "meldungen": ["„andere.json“ wurde nicht verbunden und nicht verändert: Kein Eintrag der Datei gehört zu einem "
                    "Vorhaben dieser Planung. Vermutlich ist es die Statusdatei einer anderen Planung."],
      "amEnde": ["„andere.json“ wurde nicht verbunden und nicht verändert: Kein Eintrag der Datei gehört zu einem "
                 "Vorhaben dieser Planung. Vermutlich ist es die Statusdatei einer anderen Planung."]}),
    ("G2i5 F100-11 a, Z-BP5-03: Tipp in einen Vorgang der Uhr, das Schreiben scheitert → nach der Zusage gemeldet",
     {"bytegleich": True, "verbunden": None,
      "meldungen": [ZUSAGE, "In die verbundene Datei ließ sich nicht schreiben."]}),
    ("G2i5u Gegenfall ohne Tipp: Die Uhr allein schweigt, die Verbindung ist gelöst", {"meldungen": [], "verbunden": None}),
    ("G2i6 F100-11 a, Z-BP5-03: Das Neuöffnen einer Planung setzt die Zusage zurück (Quelltext)", {"zurueck": True}),
    ("G2i7 F100-11 a, Z-BP5-01: Ein überholter Vorgang derselben Datei verbraucht die Zusage des laufenden nicht",
     {"halten": 2, "zusageSteht": True, "zusageFrei": True,
      "meldungen": [ZUSAGE, "Die verbundene Datei ist zu groß für eine Statusdatei und wurde nicht überschrieben."]}),
    ("G2i8 Z-BP5-02, E2070: Der Vorgang gelingt, schrieb aber nicht den neuesten Stand → die Zusage bleibt, und der "
     "nächste Vorgang der Uhr sagt sein Scheitern",
     {"angehalten": True, "zusageSteht": True, "offen": True, "geschrieben": True, "aenderungFehlt": True,
      "meldungen": [ZUSAGE], "danach": ["In die verbundene Datei ließ sich nicht schreiben."], "nachgetragen": False,
      "zusageFrei": True, "verbunden": False}),
    ("G2i8g Gegenfall: Der nächste Vorgang der Uhr gelingt → er trägt die Änderung nach und verbraucht die Zusage still",
     {"angehalten": True, "zusageSteht": True, "offen": True, "geschrieben": True, "aenderungFehlt": True,
      "meldungen": [ZUSAGE], "danach": [], "nachgetragen": True, "zusageFrei": True, "verbunden": True}),
    ("G2i8u Gegenfall ohne Tipp: Die Uhr allein schweigt wie bisher, die Verbindung ist gelöst",
     {"angehalten": True, "zusageSteht": False, "offen": True, "geschrieben": True, "aenderungFehlt": True,
      "meldungen": [], "danach": [], "nachgetragen": False, "zusageFrei": True, "verbunden": False}),
    ("G2i8s Z-N4-02: Der laufende Vorgang scheitert selbst, obwohl die Marke weiterging → er sagt es, und der nächste "
     "meldet es nicht noch einmal",
     {"angehalten": True, "zusageSteht": False, "bytegleich": True, "danach": [],
      "meldungen": [ZUSAGE, "Die verbundene Datei ist zu groß für eine Statusdatei und wurde nicht überschrieben."]}),
    ("G2j2 R3-02, Z-BP5-03: Endet der überholte Vorgang zuerst, bleibt die Sperre des ersten Verbindens stehen",
     {"sperreSteht": True, "geschrieben": True, "verbunden": "neu.json", "bGeschrieben": True, "aBytegleich": True,
      "schreibt": False}),
    ("G2j3 F104-09: „Neue Statusdatei anlegen …“ neben einem Vorgang der vorigen Verbindung → sofort geschrieben, die vorige "
     "bytegleich, keine Zusage",
     {"angehalten": True, "geschrieben": True, "bTraegt": True, "aBytegleich": True, "verbunden": "neu.json", "schreibt": False,
      "meldungen": ["Status in die verbundene Datei geschrieben."]}),
    ("G2j3u Gegenfall: Der Vorgang gilt derselben Datei → es bleibt bei der Zusage",
     {"angehalten": True, "geschrieben": False, "bTraegt": False, "aBytegleich": False, "verbunden": "current_status.json",
      "schreibt": False, "meldungen": [ZUSAGE]}),
    ("G1k Dateiweg, Klartext knapp unter der Grenze → geschrieben", {"geschrieben": True, "offen": False, "knapp": True}),
    ("G3k2 Dateiweg, Behälter knapp unter der Grenze → geschrieben", {"geschrieben": True, "offen": False, "knapp": True}),
    ("G2zk 225 Kommentare aus „ä“: in Zeichen unter der Grenze", {"zeichenUnter": True}),
    ("G2ä dieselben in Byte über der Grenze → nicht geschrieben, offen, Meldung",
     {"bytegleich": True, "offen": True, "meldungen": [ZU_GROSS]}),
    ("G3k verschlüsselt: der Klartext liegt unter der Grenze", {"klartextUnter": True}),
    ("G3 verschlüsselt: Behälter über der Grenze → nicht verbunden, nichts geschrieben, offen",
     {"verbunden": None, "bytegleich": True, "offen": True, "meldungen": [D3_GROSS]}),
    ("G3n „Neue Statusdatei anlegen …“ über der Grenze → bleibt verbunden und leer, offen, Meldung",
     {"verbunden": "current_status.json", "bytegleich": True, "offen": True, "meldungen": [ZU_GROSS]}),
    ("G3u verschlüsselt, Gegenfall klein → geschrieben", {"verbunden": "current_status.json", "bytegleich": False, "offen": False}),
    ("G4 Teilen-Blatt über der Grenze → nicht geteilt, nichts geladen, offen, Meldung",
     {"geteilt": 0, "geladen": 0, "offen": True, "meldungen": [ZU_GROSS]}),
    ("G4u Teilen-Blatt genau an der Grenze → geteilt", {"geteilt": 1, "geladen": 0, "meldungen": []}),
    ("G5 Download über der Grenze → nichts geladen, offen, Meldung", {"geteilt": 0, "geladen": 0, "offen": True, "meldungen": [ZU_GROSS]}),
    ("G5u Download genau an der Grenze → geladen, gesichert", {"geladen": 1, "offen": False}),
    ("U Länge in Byte und Grenze (an der Grenze gilt, ein Byte darüber nicht)",
     {"a": 1, "ae": 2, "anf": 3, "smiley": 4, "einzeln": 4, "tief": 3, "hochAmEnde": 4, "an": True, "ueber": False, "umlautAn": True, "umlautUeber": False}),
]


def groessenFaelleLaufen(skript: str, deklarationen: str) -> int:
    """R96-02: die fertige Statusdatei gegen die Grenze (Datei, Teilen-Blatt, Download, Klartext und Behälter); Zahl der
    Abweichungen. Fehlen die Funktionen (2.9.0), sind die Fälle rot statt abgebrochen."""
    teile = [deklarationen, pruefhilfen.abschnitt(skript, "const STATUS_SCHLUESSEL", "eintraegeVereinen")]
    teile += [pruefhilfen.funktion(skript, n) for n in ("istBehaelter", "statusAlsDatei", "statusstandOeffnen",
              "statusstandLesen", "statusstandDeuten", "statusFassungGilt", "statusGesichert", "inDateiSchreiben",
              "verbundenText", "weggefallenSatz", "dateiHerausgeben", "herunterladen")]
    if "function utf8Laenge" not in teile[1]:
        teile.append("function utf8Laenge(t) { let n = 0; for (let i = 0; i < t.length; i += 1) { const c = t.charCodeAt(i);"
                     " n += c < 0x80 ? 1 : c < 0x800 ? 2 : 3; } return n; }\nfunction statusPasst() { return true; }")
    probe = "\n".join(teile) + "\n" + GROESSEN_STUBS
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    letzte = lauf.stdout.strip().splitlines()[-1] if lauf.stdout.strip() else ""
    if lauf.returncode != 0 or not letzte.startswith("["):
        print("jsc meldet einen Fehler (Größe der Statusdatei):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict((name, werte) for name, werte in json.loads(letzte))
    # G2i6 liest den Quelltext: `statusWiederaufnehmen` setzt mit der Sperre auch die Zusage zurück.
    ergebnisse["G2i6"] = {"zurueck": "zustand.schreibtGerade = false;\n  zustand.schreibZusage = null;"
                                     in funktionOderErsatz(skript, "statusWiederaufnehmen", "")}
    fehler = 0
    for name, erwartet in GROESSENFAELLE:
        ist = ergebnisse.get(name.split(" ", 1)[0])
        abweichend = ["kein Ergebnis"] if ist is None else [
            f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}" for feld, soll in erwartet.items() if ist.get(feld) != soll]
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG Größe der Statusdatei, {name}")
            for zeile in abweichend:
                print(f"              {zeile}")
        else:
            print(f"  stimmt    Größe der Statusdatei, {name}")
    return fehler


def schreibFaelleLaufen(skript: str) -> int:
    """Laesst `inDateiSchreiben` gegen Handle-Attrappen laufen (B13); Zahl der Abweichungen."""
    rumpf = pruefhilfen.funktion(skript, "inDateiSchreiben")
    if not rumpf.startswith("async"):
        rumpf = "async " + rumpf
    probe = groessenteile(skript, mitGrenze=False) + rumpf + "\n" + """
let geschrieben = [], gesichert = 0, geschlossen = 0, abgebrochen = 0;
function melden() {}
function statusGesichert(nachricht, marke) { gesichert += 1; }
async function eintraegeVereinen(text) { return "vereint"; }
async function statusAlsDatei(vereint, tresor) { return "text:" + (tresor ? tresor.kennung : "klar"); }
class Planungsfehler extends Error {}
const MAX_STATUSGROESSE = 1000;
function handle(name) {
  return { name,
    getFile: async () => ({ size: 10, text: async () => "" }),
    createWritable: async () => ({ write: async (t) => { geschrieben.push(name + ":" + t); },
                                   close: async () => { geschlossen += 1; },
                                   abort: async () => { abgebrochen += 1; } }) };
}
const zustand = { zieldatei: null, zieldateiFuer: "", zieldateiFremdGemeldet: false, schreibtGerade: false,
                  schreibLauf: 0, statusMarke: 1, planung: { erstellt: "a" }, tresor: null };
function stand() {
  return { geschrieben: geschrieben.slice(), gesichert, geschlossen, abgebrochen,
           verbunden: zustand.zieldatei ? zustand.zieldatei.name : null, schreibtGerade: zustand.schreibtGerade };
}
const ausgabe = [];
(async () => {
  zustand.zieldatei = handle("A");
  await inDateiSchreiben(false);
  ausgabe.push(["Ungestoert: geschrieben und gesichert", stand()]);

  const alt = handle("A2");
  alt.getFile = async () => {
    zustand.planung = { erstellt: "b" }; zustand.zieldatei = handle("B");
    return { size: 10, text: async () => "" };
  };
  zustand.zieldatei = alt;
  await inDateiSchreiben(false);
  ausgabe.push(["Planungswechsel waehrend des Lesens: nichts in die neue Datei geschrieben", stand()]);

  const c = handle("C");
  c.createWritable = async () => { zustand.zieldatei = handle("D"); throw new Error("weg"); };
  zustand.zieldatei = c;
  await inDateiSchreiben(false);
  ausgabe.push(["Fehler nach Neuverbindung: Die neue Verbindung bleibt", stand()]);

  await inDateiSchreiben(false);
  ausgabe.push(["Danach schreibt die neue Verbindung", stand()]);

  const e = handle("E");
  e.createWritable = async () => ({
    write: async (t) => { geschrieben.push("E:" + t); zustand.zieldatei = handle("F"); },
    close: async () => { geschlossen += 1; },
    abort: async () => { abgebrochen += 1; } });
  zustand.zieldatei = e;
  await inDateiSchreiben(false);
  ausgabe.push(["Wechsel waehrend des Schreibens: Strom verworfen, nicht geschlossen", stand()]);

  await inDateiSchreiben(false);
  ausgabe.push(["Danach schreibt die Verbindung F", stand()]);
  print(JSON.stringify(ausgabe));
})();
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0:
        print("jsc meldet einen Fehler (Schreiben):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict((name, werte) for name, werte in json.loads(lauf.stdout.strip().splitlines()[-1]))
    fehler = 0
    for name, erwartet in SCHREIBFAELLE:
        ist = ergebnisse.get(name, {})
        abweichend = [f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}"
                      for feld, soll in erwartet.items() if ist.get(feld) != soll]
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG {name}")
            for zeile in abweichend:
                print(f"              {zeile}")
        else:
            print(f"  stimmt    {name}")
    return fehler


# R94-01 (v95, E1113): Was Dateiwähler und Teilen-Blatt liefern, gehört der Sitzung, in der die Diskette getippt wurde —
# Planung (Objekt) und Lauf der Öffnung. Ist bei ihrem Abschluss eine andere Planung offen oder dieselbe Datei neu
# geöffnet, wird nicht verbunden, nichts geschrieben, nichts als gesichert gemeldet und nichts geladen; ein Hinweis
# sagt, dass erneut zu sichern ist. Abgebrochen bleibt still.
AUSGABEFAELLE = [
    ("Wähler in derselben Sitzung: verbunden und geschrieben",
     {"verbunden": "X", "fuer": "a", "geschrieben": [["X", "A"]], "hinweis": False}),
    ("Wähler spät nach einem Wechsel: keine Verbindung, nichts geschrieben, Hinweis",
     {"verbunden": None, "geschrieben": [], "hinweis": True}),
    # E1146 (R-BG2-07): Chrome legt die gewählte Datei schon beim Wählen leer an, auch eine vorhandene —
    # verfällt die Wahl, sagt der Hinweis, dass sie jetzt leer ist (Wortlaut E1147).
    ("Wähler spät nach einem Wechsel, Datei leer: nichts geschrieben, Hinweis mit „jetzt leer“",
     {"verbunden": None, "geschrieben": [], "meldungen": ["hinweis-leer"]}),
    ("Wähler spät nach einem Wechsel, Datei nicht lesbar: der bisherige Hinweis",
     {"verbunden": None, "geschrieben": [], "meldungen": ["hinweis"]}),
    # Die Gegenseite: lesbar und nicht leer — der bisherige Hinweis (R-BG2b-01).
    ("Wähler spät nach einem Wechsel, Datei nicht leer: der bisherige Hinweis",
     {"verbunden": None, "geschrieben": [], "meldungen": ["hinweis"]}),
    # Die Wahl verfällt erst während des ersten Schreibens: auch dann der Hinweis (R-BG2b-02).
    ("Wahl verfällt während des ersten Schreibens, Datei leer: Hinweis mit „jetzt leer“",
     {"geschrieben": [], "meldungen": ["hinweis-leer"]}),
    # Verfällt die Wahl im ersten Schreiben, weil dieselbe Datei neu geöffnet wurde, bliebe die Verbindung stehen —
    # die Uhr schriebe weiter hinein, obwohl der Hinweis um neues Sichern bittet (R-BG8-W1-01).
    ("Wahl verfällt während des ersten Schreibens, dieselbe Datei neu geöffnet: Verbindung gelöst, Hinweis",
     {"verbunden": None, "fuer": "", "geschrieben": [], "meldungen": ["hinweis"]}),
    ("Dieselbe Datei erneut geöffnet: Der Wähler der alten Sitzung verfällt",
     {"verbunden": None, "geschrieben": [], "hinweis": True}),
    ("Wähler abgebrochen nach einem Wechsel: still",
     {"verbunden": None, "geschrieben": [], "meldungen": []}),
    ("Wähler scheitert nach einem Wechsel: nur der Hinweis",
     {"verbunden": None, "geschrieben": [], "meldungen": ["hinweis"]}),
    ("Wähler scheitert in derselben Sitzung: die bisherige Meldung",
     {"verbunden": None, "geschrieben": [], "meldungen": ["Die Zieldatei ließ sich nicht anlegen."]}),
    # Ein Wähler, der ohne Fehlerobjekt scheitert, meldet wie bis 2.7.1 — nur „abgebrochen“ bleibt still (R-BG8-W1-02).
    ("Wähler scheitert ohne Fehlerobjekt in derselben Sitzung: die bisherige Meldung",
     {"verbunden": None, "geschrieben": [], "meldungen": ["Die Zieldatei ließ sich nicht anlegen."]}),
    ("Wähler scheitert ohne Fehlerobjekt nach einem Wechsel: nur der Hinweis",
     {"verbunden": None, "geschrieben": [], "meldungen": ["hinweis"]}),
    ("Teilen in derselben Sitzung: gesichert", {"gesichert": ["A"], "geladen": [], "meldungen": []}),
    ("Teilen nach einem Wechsel: keine Erfolgsmeldung, Hinweis",
     {"gesichert": [], "geladen": [], "meldungen": ["hinweis"]}),
    ("Teilen scheitert nach einem Wechsel: kein Download, Hinweis",
     {"gesichert": [], "geladen": [], "meldungen": ["hinweis"]}),
    ("Teilen abgebrochen nach einem Wechsel: still", {"gesichert": [], "geladen": [], "meldungen": []}),
    # Die Seite, die bleibt: in derselben Sitzung der Rückfall auf den Download bzw. die Bitte um einen neuen Tipp.
    ("Teilen scheitert in derselben Sitzung: Download", {"gesichert": [], "geladen": ["A"], "meldungen": []}),
    ("Teilen ohne Geste in derselben Sitzung: Meldung, kein Download",
     {"gesichert": [], "geladen": [], "meldungen": ["Das Teilen-Blatt ließ sich nicht öffnen — bitte noch einmal auf die "
                                                    "Diskette tippen."]}),
    # F100-06 (v101): bis 2.9.4 fiel der zweite Tipp auf den Download zurück und quittierte den Stand.
    ("Teilen-Blatt steht schon (zweiter Tipp): Hinweis, kein Download, das erste gilt",
     {"gesichert": ["A"], "geladen": [], "meldungen": ["Das Teilen-Blatt ist noch offen — bitte dort sichern oder es "
                                                      "schließen."]}),
    # BM4N-R01 (v101): Ein Teilen, das nie zu Ende kommt, sperrte sonst das Sichern bis zum Neuladen.
    # BM4N2-R02 (v101): Die Rücknahme der Zählung nach einem Abbruch.
    ("Zweiter Tipp, das erste abgebrochen: ein neuer Doppeltipp meldet wieder",
     {"gesichert": ["A"], "geladen": [], "quittiert": [],
      "meldungen": ["Das Teilen-Blatt ist noch offen — bitte dort sichern oder es schließen."] * 2}),
    # R101-W2-02 (v101): Ein anderer Fehler des ersten Teilens (hier mit Ausweich-Download) nimmt die Zählung zurück.
    ("Zweiter Tipp, das erste scheitert anders: ein neuer Doppeltipp meldet wieder",
     {"gesichert": ["A"], "geladen": ["A"], "quittiert": ["A"],
      "meldungen": ["Das Teilen-Blatt ist noch offen — bitte dort sichern oder es schließen."] * 2}),
    # E1465 (v101): Der Download nach der zweiten Abweisung quittiert nicht.
    ("Teilen hängt: der erste weitere Tipp meldet, der nächste lädt herunter und quittiert nicht",
     {"gesichert": [], "geladen": ["A"], "quittiert": [],
      "meldungen": ["Das Teilen-Blatt ist noch offen — bitte dort sichern oder es schließen.",
                    "Das Teilen-Blatt ließ sich nicht öffnen, darum wurde der Status heruntergeladen. Bitte die Datei in den Ordner "
                    "der Planung legen."]}),
    # Der Wortlaut des Hinweises wie in E1113 — die Fälle oben lesen ihn aus der Seite (R-BG2-01).
    ("Hinweis wörtlich wie E1113", {"wortlaut": True}),
    ("Hinweis bei leerer Datei wörtlich wie E1147", {"wortlaut": True}),
]


def ausgabeFaelleLaufen(skript: str) -> int:
    """Lässt `zielWaehlen` und `dateiHerausgeben` gegen Attrappen von Dateiwähler und Teilen-Blatt laufen (R94-01);
    Zahl der Abweichungen. Der Hinweis ist der Text der Web App (`AUSGABE_VERFALLEN`)."""
    rumpf = pruefhilfen.funktion(skript, "zielWaehlen") + "\n" + pruefhilfen.funktion(skript, "dateiHerausgeben")
    try:
        hinweis = pruefhilfen.konstante(skript, "AUSGABE_VERFALLEN")
    except SystemExit:
        hinweis = 'const AUSGABE_VERFALLEN = "Inzwischen ist eine andere Planung offen";'
    try:
        hinweis += "\n" + pruefhilfen.konstante(skript, "AUSGABE_VERFALLEN_LEER")
        hinweis += "\n" + pruefhilfen.funktion(skript, "dateiIstLeer")
    except SystemExit:
        hinweis += '\nconst AUSGABE_VERFALLEN_LEER = "(vor E1146 gibt es keinen eigenen Hinweis)";'
    try:
        hinweis += "\n" + pruefhilfen.konstante(skript, "TEILEN_OFFEN")
    except SystemExit:
        hinweis += '\nconst TEILEN_OFFEN = "(vor v101 gibt es keinen eigenen Hinweis)";'
    probe = hinweis + "\n" + groessenteile(skript) + rumpf + "\n" + """
let meldungen = [], gesichert = [], geladen = [], geschrieben = [], quittiert = [];
const STATUS_DATEINAME = "current_status.json";
class File { constructor(teile, name) { this.teile = teile; this.name = name; } }
function melden(text) { meldungen.push(String(text)); }
const titel = () => (zustand.planung ? zustand.planung.titel : null);
function statusGesichert(nachricht, marke) { gesichert.push(titel()); }
// E1465: Der Download nach der zweiten Abweisung quittiert nicht — die Attrappe hält beides auseinander.
function herunterladen(datei, nachricht, marke, quittieren = true) {
  geladen.push(titel());
  if (quittieren) quittiert.push(titel()); else melden(nachricht);
}
let schreibenWechselt = null;
async function inDateiSchreiben(vomNutzer) {
  // Ein Wechsel während des Schreibens: Die echte Funktion bricht dann still ab (`gueltig()` falsch).
  if (schreibenWechselt) { wechseln(schreibenWechselt); schreibenWechselt = null; return false; }
  geschrieben.push([zustand.zieldatei ? zustand.zieldatei.name : null, titel()]);
  return true;
}
let waehler = null, teilen = null;
const window = { showSaveFilePicker: () => new Promise((fertig, fehlschlag) => { waehler = { fertig, fehlschlag }; }) };
const navigator = { canShare: () => true,
                    share: () => new Promise((fertig, fehlschlag) => { teilen = { fertig, fehlschlag }; }) };
const A = { titel: "A", erstellt: "a" }, B = { titel: "B", erstellt: "b" }, A2 = { titel: "A", erstellt: "a" };
const zustand = { planung: A, oeffnenUebernommen: 1, zieldatei: null, zieldateiFuer: "", statusMarke: 1,
                  teilenAbgewiesen: 0 };
const wechseln = (planung) => { zustand.planung = planung; zustand.oeffnenUebernommen += 1; };
const fehlerMit = (name) => { const f = new Error(name); f.name = name; return f; };
const ruhe = async () => { for (let i = 0; i < 8; i += 1) await Promise.resolve(); };
function stand() {
  const s = { verbunden: zustand.zieldatei ? zustand.zieldatei.name : null, fuer: zustand.zieldateiFuer,
              geschrieben: geschrieben.slice(), gesichert: gesichert.slice(), geladen: geladen.slice(),
              quittiert: quittiert.slice(),
              hinweis: meldungen.some((m) => m === AUSGABE_VERFALLEN),
              meldungen: meldungen.map((m) => (m === AUSGABE_VERFALLEN ? "hinweis"
                                               : m === AUSGABE_VERFALLEN_LEER ? "hinweis-leer" : m)) };
  meldungen = []; geschrieben = []; gesichert = []; geladen = []; quittiert = [];
  zustand.zieldatei = null; zustand.zieldateiFuer = "";
  return s;
}
const ausgabe = [];
(async () => {
  let lauf = zielWaehlen(); waehler.fertig({ name: "X" }); await lauf;
  ausgabe.push(["Wähler in derselben Sitzung: verbunden und geschrieben", stand()]);
  lauf = zielWaehlen(); wechseln(B); waehler.fertig({ name: "Y" }); await lauf;
  ausgabe.push(["Wähler spät nach einem Wechsel: keine Verbindung, nichts geschrieben, Hinweis", stand()]);
  wechseln(A); lauf = zielWaehlen(); wechseln(B); waehler.fertig({ name: "L", getFile: async () => ({ size: 0 }) });
  await lauf;
  ausgabe.push(["Wähler spät nach einem Wechsel, Datei leer: nichts geschrieben, Hinweis mit „jetzt leer“", stand()]);
  wechseln(A); lauf = zielWaehlen(); wechseln(B);
  waehler.fertig({ name: "N", getFile: async () => { throw fehlerMit("NotAllowedError"); } }); await lauf;
  ausgabe.push(["Wähler spät nach einem Wechsel, Datei nicht lesbar: der bisherige Hinweis", stand()]);
  wechseln(A); lauf = zielWaehlen(); wechseln(B); waehler.fertig({ name: "V", getFile: async () => ({ size: 104 }) });
  await lauf;
  ausgabe.push(["Wähler spät nach einem Wechsel, Datei nicht leer: der bisherige Hinweis", stand()]);
  wechseln(A); schreibenWechselt = B; lauf = zielWaehlen();
  waehler.fertig({ name: "W", getFile: async () => ({ size: 0 }) }); await lauf;
  ausgabe.push(["Wahl verfällt während des ersten Schreibens, Datei leer: Hinweis mit „jetzt leer“", stand()]);
  wechseln(A); schreibenWechselt = A2; lauf = zielWaehlen();
  waehler.fertig({ name: "S", getFile: async () => ({ size: 104 }) }); await lauf;
  ausgabe.push(["Wahl verfällt während des ersten Schreibens, dieselbe Datei neu geöffnet: Verbindung gelöst, Hinweis",
                stand()]);
  wechseln(A); lauf = zielWaehlen(); wechseln(A2); waehler.fertig({ name: "Z" }); await lauf;
  ausgabe.push(["Dieselbe Datei erneut geöffnet: Der Wähler der alten Sitzung verfällt", stand()]);
  wechseln(A); lauf = zielWaehlen(); wechseln(B); waehler.fehlschlag(fehlerMit("AbortError")); await lauf;
  ausgabe.push(["Wähler abgebrochen nach einem Wechsel: still", stand()]);
  wechseln(A); lauf = zielWaehlen(); wechseln(B); waehler.fehlschlag(fehlerMit("SecurityError")); await lauf;
  ausgabe.push(["Wähler scheitert nach einem Wechsel: nur der Hinweis", stand()]);
  wechseln(A); lauf = zielWaehlen(); waehler.fehlschlag(fehlerMit("SecurityError")); await lauf;
  ausgabe.push(["Wähler scheitert in derselben Sitzung: die bisherige Meldung", stand()]);
  wechseln(A); lauf = zielWaehlen(); waehler.fehlschlag(undefined); await lauf;
  ausgabe.push(["Wähler scheitert ohne Fehlerobjekt in derselben Sitzung: die bisherige Meldung", stand()]);
  wechseln(A); lauf = zielWaehlen(); wechseln(B); waehler.fehlschlag(undefined); await lauf;
  ausgabe.push(["Wähler scheitert ohne Fehlerobjekt nach einem Wechsel: nur der Hinweis", stand()]);
  wechseln(A); dateiHerausgeben("text"); teilen.fertig(); await ruhe();
  ausgabe.push(["Teilen in derselben Sitzung: gesichert", stand()]);
  dateiHerausgeben("text"); wechseln(B); teilen.fertig(); await ruhe();
  ausgabe.push(["Teilen nach einem Wechsel: keine Erfolgsmeldung, Hinweis", stand()]);
  wechseln(A); dateiHerausgeben("text"); wechseln(B); teilen.fehlschlag(fehlerMit("DataError")); await ruhe();
  ausgabe.push(["Teilen scheitert nach einem Wechsel: kein Download, Hinweis", stand()]);
  wechseln(A); dateiHerausgeben("text"); wechseln(B); teilen.fehlschlag(fehlerMit("AbortError")); await ruhe();
  ausgabe.push(["Teilen abgebrochen nach einem Wechsel: still", stand()]);
  wechseln(A); dateiHerausgeben("text"); teilen.fehlschlag(fehlerMit("DataError")); await ruhe();
  ausgabe.push(["Teilen scheitert in derselben Sitzung: Download", stand()]);
  dateiHerausgeben("text"); teilen.fehlschlag(fehlerMit("NotAllowedError")); await ruhe();
  ausgabe.push(["Teilen ohne Geste in derselben Sitzung: Meldung, kein Download", stand()]);
  // F100-06: Ein zweiter Tipp, während das Teilen-Blatt des ersten noch steht — Safari weist ihn mit InvalidStateError
  // ab. Das erste gilt und quittiert einmal; der zweite sagt, dass das Blatt noch offen ist, ohne Download (BM4-R01, -R02).
  dateiHerausgeben("text"); const erstesTeilen = teilen;
  // Wie im Browser: Der zweite Tipp wird sofort abgewiesen, das erste Blatt erst danach erledigt.
  dateiHerausgeben("text"); teilen.fehlschlag(fehlerMit("InvalidStateError")); await ruhe();
  erstesTeilen.fertig(); await ruhe();
  ausgabe.push(["Teilen-Blatt steht schon (zweiter Tipp): Hinweis, kein Download, das erste gilt", stand()]);
  // BM4N2-R02: Ein abgebrochenes Blatt nimmt die Zählung zurück — der nächste Doppeltipp meldet wieder, statt zu laden.
  dateiHerausgeben("text"); const abgebrochen = teilen;
  dateiHerausgeben("text"); teilen.fehlschlag(fehlerMit("InvalidStateError")); await ruhe();
  abgebrochen.fehlschlag(fehlerMit("AbortError")); await ruhe();
  dateiHerausgeben("text"); const drittes = teilen;
  dateiHerausgeben("text"); teilen.fehlschlag(fehlerMit("InvalidStateError")); await ruhe();
  drittes.fertig(); await ruhe();
  ausgabe.push(["Zweiter Tipp, das erste abgebrochen: ein neuer Doppeltipp meldet wieder", stand()]);
  // R101-W2-02: Auch ein anderer Fehler des ersten Teilens nimmt die Zählung zurück.
  dateiHerausgeben("text"); const anders = teilen;
  dateiHerausgeben("text"); teilen.fehlschlag(fehlerMit("InvalidStateError")); await ruhe();
  anders.fehlschlag(fehlerMit("DataError")); await ruhe();
  dateiHerausgeben("text"); const viertes = teilen;
  dateiHerausgeben("text"); teilen.fehlschlag(fehlerMit("InvalidStateError")); await ruhe();
  viertes.fertig(); await ruhe();
  ausgabe.push(["Zweiter Tipp, das erste scheitert anders: ein neuer Doppeltipp meldet wieder", stand()]);
  // BM4N-R01: Kommt das erste Teilen nie zu Ende, weist der Browser jedes weitere ab. Der erste weitere Tipp sagt, dass
  // das Blatt offen ist; der nächste lädt wie bis 2.9.4 herunter — sonst ließe sich bis zum Neuladen nicht sichern.
  dateiHerausgeben("text");
  dateiHerausgeben("text"); teilen.fehlschlag(fehlerMit("InvalidStateError")); await ruhe();
  dateiHerausgeben("text"); teilen.fehlschlag(fehlerMit("InvalidStateError")); await ruhe();
  ausgabe.push(["Teilen hängt: der erste weitere Tipp meldet, der nächste lädt herunter und quittiert nicht", stand()]);
  ausgabe.push(["Hinweis wörtlich wie E1113", { wortlaut: AUSGABE_VERFALLEN
    === "Inzwischen ist eine andere Planung offen — bitte über die Diskette erneut sichern." }]);
  ausgabe.push(["Hinweis bei leerer Datei wörtlich wie E1147", { wortlaut: AUSGABE_VERFALLEN_LEER
    === "Inzwischen ist eine andere Planung offen — die gewählte Datei ist jetzt leer. Bitte die vorige Planung "
      + "wieder öffnen und über die Diskette erneut sichern." }]);
  print(JSON.stringify(ausgabe));
})();
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0 or not lauf.stdout.strip():
        print("jsc meldet einen Fehler (Dateiwähler und Teilen-Blatt):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict((name, werte) for name, werte in json.loads(lauf.stdout.strip().splitlines()[-1]))
    fehler = 0
    for name, erwartet in AUSGABEFAELLE:
        ist = ergebnisse.get(name, {})
        abweichend = [f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}"
                      for feld, soll in erwartet.items() if ist.get(feld) != soll]
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG {name}")
            for zeile in abweichend:
                print(f"              {zeile}")
        else:
            print(f"  stimmt    {name}")
    return fehler


# R95-02 (v96, BH1): Der Ausweich-Download nach gescheitertem Teilen quittiert die Marke vom Tipp, nicht die jetzige —
# die Fälle zeichnen die Marke auf, nicht nur die Sitzung (Lücke von R94-01). Mit echtem `herunterladen` und
# `statusGesichert`.
MARKENFAELLE = [
    ("Teilen scheitert, dazwischen eine Änderung: der Stand bleibt offen", {"offen": True, "geladen": ["Stand-3"]}),
    ("Teilen scheitert ohne Änderung dazwischen: gesichert", {"offen": False, "geladen": ["Stand-5"]}),
    # Die Meldungen im ganzen Wortlaut (W5b-49, W5b-53; seit 2.9.7, E1703).
    ("Teilen gelingt, Änderung während des Teilens: der Stand bleibt offen",
     {"offen": True, "geladen": [], "meldungen": ["Status übergeben. Bitte in „Dateien“ im Ordner der Planung sichern "
                                                 "und die vorhandene Datei ersetzen."]}),
    ("Direkter Download ohne Teilen-Blatt: gesichert",
     {"offen": False, "geladen": ["Stand-7"],
      "meldungen": ["Status heruntergeladen. Bitte die Datei in den Ordner der Planung legen."]}),
    # E1465 (v101): nach der zweiten Abweisung in Folge geladen, aber nicht quittiert.
    ("Teilen zum zweiten Mal abgewiesen: geladen, der Stand bleibt offen",
     {"offen": True, "geladen": ["Stand-9"], "meldungen": ["Das Teilen-Blatt ließ sich nicht öffnen, darum wurde der Status heruntergeladen. Bitte die Datei in den Ordner "
                    "der Planung legen."]}),
]


def markenFaelleLaufen(skript: str) -> int:
    """`dateiHerausgeben`, `herunterladen` und `statusGesichert` gegen eine Attrappe des Teilen-Blatts (R95-02)."""
    teile = [pruefhilfen.funktion(skript, n) for n in ("dateiHerausgeben", "herunterladen", "statusGesichert")]
    probe = groessenteile(skript) + "\n".join(teile) + """
const STATUS_DATEINAME = "current_status.json";
class File { constructor(teile, name) { this.inhalt = teile.join(""); this.name = name; } }
let geladen = [], gemeldet = [];
function melden(text) { gemeldet.push(String(text)); }
function statusKnopfNachfuehren() {}
const AUSGABE_VERFALLEN = "verfallen";
const URL = { createObjectURL: (d) => { geladen.push(d.inhalt); return "blob:x"; }, revokeObjectURL: () => {} };
const document = { createElement: () => ({ click() {}, remove() {} }), body: { append() {} } };
const window = { setTimeout: () => 0 };
let teilen = null, teilenGeht = true;
const navigator = { canShare: () => teilenGeht, share: () => new Promise((f, s) => { teilen = { f, s }; }) };
const zustand = { planung: { titel: "A" }, oeffnenUebernommen: 1, statusMarke: 1, statusOffen: true, statusGesichert: null };
const fehlerMit = (n) => { const e = new Error(n); e.name = n; return e; };
const ruhe = async () => { for (let i = 0; i < 8; i += 1) await Promise.resolve(); };
const neu = (marke) => { zustand.statusMarke = marke; zustand.statusOffen = true; geladen = []; gemeldet = []; };
const stand = () => ({ offen: zustand.statusOffen, geladen: geladen.slice(), meldungen: gemeldet.slice() });
const aus = [];
(async () => {
  neu(3); dateiHerausgeben("Stand-3"); neu(4); geladen = []; teilen.s(fehlerMit("DataError")); await ruhe();
  aus.push(["Teilen scheitert, dazwischen eine Änderung: der Stand bleibt offen", stand()]);
  neu(5); dateiHerausgeben("Stand-5"); teilen.s(fehlerMit("DataError")); await ruhe();
  aus.push(["Teilen scheitert ohne Änderung dazwischen: gesichert", stand()]);
  neu(1); dateiHerausgeben("Stand-1"); neu(2); teilen.f(); await ruhe();
  aus.push(["Teilen gelingt, Änderung während des Teilens: der Stand bleibt offen", stand()]);
  teilenGeht = false; neu(7); dateiHerausgeben("Stand-7"); await ruhe();
  aus.push(["Direkter Download ohne Teilen-Blatt: gesichert", stand()]);
  teilenGeht = true; zustand.teilenAbgewiesen = 1; neu(9); dateiHerausgeben("Stand-9");
  teilen.s(fehlerMit("InvalidStateError")); await ruhe();
  aus.push(["Teilen zum zweiten Mal abgewiesen: geladen, der Stand bleibt offen", stand()]);
  print(JSON.stringify(aus));
})();
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0 or not lauf.stdout.strip():
        print("jsc meldet einen Fehler (Marke des Ausweich-Downloads):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict((name, werte) for name, werte in json.loads(lauf.stdout.strip().splitlines()[-1]))
    fehler = 0
    for name, erwartet in MARKENFAELLE:
        ist = ergebnisse.get(name, {})
        abweichend = [f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}"
                      for feld, soll in erwartet.items() if ist.get(feld) != soll]
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG {name}")
            for zeile in abweichend:
                print(f"              {zeile}")
        else:
            print(f"  stimmt    {name}")
    return fehler


# R95-01 (v96, BH2; E1163, E1177–E1182, E1185): Statusdatei verbinden oder neu anlegen. Die Attrappe der Dateiwähler
# verhält sich wie Chrome: Der Sichern-Dialog legt die gewählte Datei beim Wählen leer an, auch eine vorhandene (E1146),
# und gibt ein Handle mit Schreibrecht; der Öffnen-Dialog leert nichts und gibt ein Handle ohne Schreibrecht. Geschrieben
# wird in eine Wechseldatei, erst `close()` ersetzt. Lesen, Prüfen und Vereinen laufen echt (`inDateiSchreiben`,
# `eintraegeVereinen`, `statusstandOeffnen`); nur Speicher, Melder, Krypto und Dokument sind Attrappen. Der „Nutzer“ hat
# eine Absicht („verbinden“ oder „anlegen“): Zeigt die Diskette die Auswahl, tippt er den passenden Knopf; zeigt sie
# gleich einen Dateiwähler (bis 2.8.0), wählt er dort seine Datei. Jeder Dateiwähler muss in der Geste gerufen sein
# (synchron im Klick), sonst zählt die Attrappe einen Verstoß (Fall 10).
# Gegen 2.8.0 der Sache nach rot — Einträge verloren oder Bytes verändert — sind 1, 1b, 1d, 2–2f, 3, 3b, 6–6d, 7–7e, 7j,
# 9, 12–12c, 12e, 12f, 13 und 13b; nur am Weg oder am Wortlaut rot sind 1c, 5, 5c, 5d, 7h, 7i, 11, 12d und 14
# (R-BH8-W1-03).
STATUSDATEI_VERFALLEN = "Inzwischen ist eine andere Planung offen — bitte über die Diskette erneut sichern."
STATUSDATEI_VERFALLEN_LEER = ("Inzwischen ist eine andere Planung offen — die gewählte Datei ist jetzt leer. Bitte die "
                              "vorige Planung wieder öffnen und über die Diskette erneut sichern.")

STATUSDATEIFAELLE = [
    ("1 Verbinden, vorhandene Statusdatei mit fremden Einträgen: Die Einträge überstehen das erste Sichern",
     {"auswahl": True, "waehler": ["oeffnen"], "verbunden": "current_status.json",
      "kennungen": ["e1", "e2", "f1", "f2"], "e1": "eigen", "e2": "neuer in der Datei", "f1": "fremd 1",
      "offen": False,
      "meldungen": ["„current_status.json“ ist verbunden — 3 Einträge der Datei bleiben erhalten, der Stand dieses "
                    "Geräts ist dazugeschrieben."]}),
    ("1b Verbinden, genau ein fremder Eintrag: Einzahl in der Meldung",
     {"verbunden": "current_status.json", "kennungen": ["e1", "f1"],
      "meldungen": ["„current_status.json“ ist verbunden — 1 Eintrag der Datei bleibt erhalten, der Stand dieses "
                    "Geräts ist dazugeschrieben."]}),
    ("1c Verbinden, leere vorhandene Datei: verbunden, der eigene Stand steht darin",
     {"verbunden": "current_status.json", "kennungen": ["e1"],
      "meldungen": ["„current_status.json“ ist verbunden — der Stand dieses Geräts steht jetzt in der Datei."]}),
    ("1d Nach dem Verbinden: Der nächste Tipp schreibt ohne Auswahl und ohne Wähler, fremde Einträge bleiben",
     {"auswahl": False, "waehler": [], "kennungen": ["e1", "e2", "e9", "f1", "f2"],
      "meldungen": ["Status in die verbundene Datei geschrieben."]}),
    ("2 Verbinden mit einer fremden Datei (planung.json): abgewiesen, bytegleich, nicht verbunden",
     {"waehler": ["oeffnen"], "verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": ["„planung.json“ wurde nicht verbunden und nicht verändert: Die Datei ist keine Statusdatei."]}),
    ("2b Verbinden mit einer Datei einer anderen Anwendung: abgewiesen, bytegleich",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": ["„fremd.json“ wurde nicht verbunden und nicht verändert: Die Datei gehört zu einer anderen "
                    "Anwendung."]}),
    ("2c Verbinden mit einer Datei, die kein JSON ist: abgewiesen, bytegleich",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": ["„notiz.json“ wurde nicht verbunden und nicht verändert: Die vorhandene Statusdatei ist kein "
                    "lesbares JSON."]}),
    ("2d Verbinden mit einer Statusdatei einer anderen Fassung: abgewiesen, bytegleich, Grund zur Datei (R-BH8-W1-01)",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": ["„current_status.json“ wurde nicht verbunden und nicht verändert: Die Datei stammt aus einer anderen "
                    "Fassung."]}),
    ("2e Verschlüsselte Planung, Klartext-Statusdatei: abgewiesen, bytegleich",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0, "meldungAnfang":
      "„current_status.json“ wurde nicht verbunden und nicht verändert: Ein unverschlüsselter Status gilt für eine "
      "verschlüsselte Planung nicht"}),
    ("2f Verschlüsselte Planung, Behälter unter demselben Schlüssel: Die Einträge überstehen, geschrieben wird ein "
     "Behälter",
     {"verbunden": "current_status.json", "behaelter": True, "kennungen": ["e1", "f1", "f2"]}),
    ("3 Verbinden mit einer zu großen Datei: Die Größengrenze greift, bytegleich, nicht verbunden",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": ["„gross.json“ wurde nicht verbunden und nicht verändert: Die Datei ist zu groß für eine "
                    "Statusdatei."]}),
    ("3b Verbinden mit einer Datei, die sich nicht lesen lässt: nicht verbunden, nichts geschrieben",
     {"verbunden": None, "geschlossen": 0,
      "meldungen": ["„weg.json“ wurde nicht verbunden und nicht verändert: Die Datei ließ sich nicht lesen."]}),
    ("4 Neu anlegen: wie bisher — angelegt, verbunden, geschrieben",
     {"waehler": ["sichern"], "verbunden": "current_status.json", "kennungen": ["e1"], "offen": False,
      "warnend": [False], "meldungen": ["Status in die verbundene Datei geschrieben."]}),
    ("4b Neu anlegen über eine vorhandene Datei: ausdrücklich ersetzt",
     {"waehler": ["sichern"], "verbunden": "current_status.json", "kennungen": ["e1"],
      "meldungen": ["Status in die verbundene Datei geschrieben."]}),
    ("5 Öffnen-Dialog abgebrochen: still, nicht verbunden, bytegleich",
     {"waehler": ["oeffnen"], "verbunden": None, "bytegleich": True, "geschlossen": 0, "meldungen": []}),
    ("5b Sichern-Dialog abgebrochen: still, nicht verbunden",
     {"waehler": ["sichern"], "verbunden": None, "bytegleich": True, "geschlossen": 0, "meldungen": []}),
    ("5c Auswahl über „Schließen“ verlassen: still, kein Wähler",
     {"auswahl": True, "waehler": [], "verbunden": None, "meldungen": []}),
    ("5d Öffnen-Dialog scheitert: Meldung, nicht verbunden",
     {"verbunden": None, "geschlossen": 0, "meldungen": ["Die Statusdatei ließ sich nicht wählen."]}),
    ("6 Schreibrecht verweigert: Meldung, nichts geschrieben, nicht verbunden",
     {"rechtefragen": 1, "verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": ["„current_status.json“ wurde nicht verbunden, weil das Schreibrecht fehlt. Die Web App hat "
                    "nichts geschrieben."]}),
    ("6b Rechtefrage verlangt eine Geste: Der Knopf „Schreibrecht erteilen …“ fragt im Klick, dann verbunden",
     {"nachfrage": True, "rechtefragen": 2, "rechtInGeste": True, "verbunden": "current_status.json",
      "kennungen": ["e1", "e2", "f1", "f2"]}),
    ("6c Rechtefrage über den Knopf verweigert: Meldung, bytegleich, nicht verbunden",
     {"nachfrage": True, "rechtefragen": 2, "verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": ["„current_status.json“ wurde nicht verbunden, weil das Schreibrecht fehlt. Die Web App hat "
                    "nichts geschrieben."]}),
    ("6d Rechtefrage scheitert auch im Klick: wie verweigert, keine zweite Nachfrage",
     {"nachfrage": True, "nachfrageZwei": False, "rechtefragen": 2, "verbunden": None, "bytegleich": True,
      "geschlossen": 0,
      "meldungen": ["„current_status.json“ wurde nicht verbunden, weil das Schreibrecht fehlt. Die Web App hat "
                    "nichts geschrieben."]}),
    ("7 Wechsel der Planung bei offenem Öffnen-Dialog: nicht verbunden, bytegleich, Hinweis E1113",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0, "rechtefragen": 0, "meldungen": [STATUSDATEI_VERFALLEN]}),
    ("7b Dieselbe Datei neu geöffnet bei offenem Öffnen-Dialog: nicht verbunden, Hinweis E1113",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0, "meldungen": [STATUSDATEI_VERFALLEN]}),
    ("7c Wechsel während der Rechtefrage: nicht verbunden, bytegleich, Hinweis E1113",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0, "meldungen": [STATUSDATEI_VERFALLEN]}),
    ("7d Wechsel während des ersten Lesens: Verbindung gelöst, bytegleich, Hinweis E1113",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0, "meldungen": [STATUSDATEI_VERFALLEN]}),
    ("7e Dieselbe Datei neu geöffnet während des ersten Lesens: Verbindung gelöst, Hinweis E1113",
     {"verbunden": None, "fuer": "", "bytegleich": True, "geschlossen": 0, "meldungen": [STATUSDATEI_VERFALLEN]}),
    ("7f Wechsel bei offenem Sichern-Dialog (neu anlegen): wie bisher der Hinweis „jetzt leer“ (E1147)",
     {"verbunden": None, "geschlossen": 0, "meldungen": [STATUSDATEI_VERFALLEN_LEER]}),
    ("7g Öffnen-Dialog abgebrochen nach einem Wechsel: still",
     {"verbunden": None, "bytegleich": True, "meldungen": []}),
    ("7h Öffnen-Dialog scheitert nach einem Wechsel: nur der Hinweis E1113",
     {"verbunden": None, "bytegleich": True, "meldungen": [STATUSDATEI_VERFALLEN]}),
    ("7i Auswahl einer früheren Sitzung getippt: kein Wähler, Hinweis E1113",
     {"waehler": [], "verbunden": None, "meldungen": [STATUSDATEI_VERFALLEN]}),
    ("7j Wechsel während der Nachfrage nach dem Schreibrecht: „Schreibrecht erteilen …“ der früheren Sitzung fragt nicht, "
     "Hinweis E1113, nichts verbunden (R-BH8-W1-03)",
     {"nachfrage": True, "rechtefragen": 1, "verbunden": None, "bytegleich": True, "meldungen": [STATUSDATEI_VERFALLEN]}),
    # ── Was bleibt ──
    ("8 Ohne Dateiwähler (Safari, iPad): keine Auswahl, Teilen-Blatt oder Download wie bisher",
     {"auswahl": False, "waehler": [], "herausgegeben": 1, "verbunden": None}),
    ("8b Nur der Sichern-Dialog vorhanden: ohne Auswahl der Sichern-Dialog",
     {"auswahl": False, "waehler": ["sichern"], "verbunden": "current_status.json"}),
    ("9 Nach dem Verbinden schreibt ein weiterer Lauf des Schreibens (wie die Uhr) weiter, fremde Einträge bleiben, keine "
     "Meldung",
     {"kennungen": ["e1", "e2", "e9", "f1", "f2"], "meldungen": []}),
    ("10 Jeder Dateiwähler lief in der Geste (über alle Fälle)", {"gestenverstoesse": 0}),
    # ── E1177 „Nur eigene Einträge“ (unverschlüsselt: nur Kennungen von Vorhaben dieser Planung) ──
    ("12 E1177: Statusdatei einer anderen Planung, alle Kennungen fremd: abgewiesen, bytegleich, nicht verbunden",
     {"waehler": ["oeffnen"], "verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": ["„current_status.json“ wurde nicht verbunden und nicht verändert: Kein Eintrag der Datei gehört "
                    "zu einem Vorhaben dieser Planung. Vermutlich ist es die Statusdatei einer anderen Planung."]}),
    ("12b E1177: gemischte Datei: nur die eigenen bleiben, die fremden stehen danach nicht in der Datei",
     {"verbunden": "current_status.json", "kennungen": ["e1", "f1"], "f1": "fremd 1",
      "meldungen": ["„current_status.json“ ist verbunden — 1 Eintrag der Datei bleibt erhalten, der Stand dieses "
                    "Geräts ist dazugeschrieben. 2 Einträge gehören zu keinem Vorhaben dieser Planung und stehen "
                    "nicht mehr in der Datei."]}),
    ("12c E1177: eigene Datei mit dem Eintrag eines gelöschten Vorhabens: dieser fällt weg, der Rest gilt",
     {"verbunden": "current_status.json", "kennungen": ["e1", "f1"], "e1": "eigen", "f1": "fremd 1",
      "meldungen": ["„current_status.json“ ist verbunden — 1 Eintrag der Datei bleibt erhalten, der Stand dieses "
                    "Geräts ist dazugeschrieben. 1 Eintrag gehört zu keinem Vorhaben dieser Planung und steht "
                    "nicht mehr in der Datei."]}),
    ("12d E1177: leere Eintragsliste: gilt, verbunden",
     {"verbunden": "current_status.json", "kennungen": ["e1"],
      "meldungen": ["„current_status.json“ ist verbunden — der Stand dieses Geräts steht jetzt in der Datei."]}),
    ("12e E1177: verschlüsselte Planung: wie bisher, auch eine fremde Kennung im Behälter bleibt",
     {"verbunden": "current_status.json", "behaelter": True, "kennungen": ["e1", "f1", "x1"],
      "meldungen": ["„current_status.json“ ist verbunden — 2 Einträge der Datei bleiben erhalten, der Stand dieses "
                    "Geräts ist dazugeschrieben."]}),
    ("12f E1177 gilt nur beim Verbinden: Die schon verbundene Datei vereint wie bisher (fremder Eintrag bleibt)",
     {"verbunden": "current_status.json", "kennungen": ["e1", "e9", "f1", "x9"], "meldungen": []}),
    ("13 E1179: Beim Verbinden fiel ein Eintrag weg: Die Meldung steht warnend",
     {"verbunden": "current_status.json", "kennungen": ["e1", "f1"], "warnend": [True],
      "meldungen": ["„current_status.json“ ist verbunden — 1 Eintrag der Datei bleibt erhalten, der Stand dieses "
                    "Geräts ist dazugeschrieben. 1 Eintrag gehört zu keinem Vorhaben dieser Planung und steht "
                    "nicht mehr in der Datei."]}),
    ("13b E1179: Beim Verbinden fiel nichts weg: Die Meldung steht gewöhnlich",
     {"verbunden": "current_status.json", "kennungen": ["e1", "f1"], "warnend": [False],
      "meldungen": ["„current_status.json“ ist verbunden — 1 Eintrag der Datei bleibt erhalten, der Stand dieses "
                    "Geräts ist dazugeschrieben."]}),
    ("12g E1177: Neu anlegen über die Statusdatei einer anderen Planung: ersetzt wie bisher, keine Abweisung",
     {"waehler": ["sichern"], "verbunden": "current_status.json", "kennungen": ["e1"],
      "meldungen": ["Status in die verbundene Datei geschrieben."]}),
    ("11 Wortlaut der Auswahl (D1, E1178)",
     {"titel": "Status sichern", "unter": "Noch ist keine Statusdatei verbunden",
      "knoepfe": ["Neue Statusdatei anlegen …", "Vorhandene Statusdatei wählen …"],
      "fokus": "Vorhandene Statusdatei wählen …",
      "absatz": "Liegt im Ordner der Planung schon eine „current_status.json“? Dann diese Datei wählen — ihre "
                "Einträge zu dieser Planung bleiben erhalten, und der Stand dieses Geräts kommt dazu.",
      "hinweis": "Wer über „Neue Statusdatei anlegen …“ im Sichern-Dialog eine vorhandene Datei wählt, ersetzt sie, "
                 "und ihr bisheriger Inhalt geht verloren."}),
    # E1185: Das Blatt ist so breit, dass die zwei Knöpfe nebeneinander stehen — hier nur die Regel im Text; ob sie
    # trägt, zeigt Chrome.
    ("14 E1185: Das Blatt „Status sichern“ trägt die eigene Breite, nicht die schmale",
     {"klasse": True, "regel": 1, "schmal": False}),
]

STATUSDATEI_FUNKTIONEN = ["bau", "abschnitt", "blattOeffnen", "istBehaelter", "statusAlsDatei", "statusstandOeffnen",
                          "statusstandLesen", "statusstandDeuten", "statusFassungGilt", "statusGesichert",
                          "statusSpeichern", "dateiIstLeer", "zielWaehlen", "inDateiSchreiben"]
# Was es erst mit R95-01 gibt — fehlt es (2.8.0), sind die Fälle rot statt abgebrochen.
STATUSDATEI_FUNKTIONEN_NEU = ["statuswahlFuellen", "statuswahlKnopf", "statuswahlZeigen", "zielVerbinden",
                              "mitSchreibrechtVerbinden", "schreibrechtErfragen", "verbundenText",
                              "weggefallenSatz"]

STATUSDATEI_ATTRAPPE = r"""
// ── Dokument ──
class Knoten {
  constructor(tag, id) { this.tagName = tag; this.id = id || ""; this.className = ""; this.textContent = "";
                         this.kinder = []; this.attribute = {}; this.hoerer = {}; this.open = false; this.type = ""; }
  append(...k) { this.kinder.push(...k); }
  replaceChildren(...k) { this.kinder = [...k]; }
  setAttribute(n, v) { this.attribute[n] = String(v); }
  getAttribute(n) { return this.attribute[n] ?? null; }
  addEventListener(name, f) { (this.hoerer[name] = this.hoerer[name] || []).push(f); }
  click() { geste(() => { for (const f of this.hoerer.click || []) f({ target: this, currentTarget: this }); }); }
  focus() { fokus = this; }
  showModal() { if (this.open) throw new Error("InvalidStateError"); this.open = true; }
  close() { this.open = false; }
  alle() { return [this, ...this.kinder.flatMap((k) => k.alle())]; }
}
let fokus = null;
const knoten = {};
for (const [id, tag] of [["blatt-statusdatei", "dialog"], ["statusdatei-titel", "h2"], ["statusdatei-unter", "p"],
                         ["statusdatei-inhalt", "div"]]) knoten[id] = new Knoten(tag, id);
knoten["statusdatei-titel"].textContent = "Status sichern";
const blatt = knoten["blatt-statusdatei"];
const document = { createElement: (t) => new Knoten(t), getElementById: (id) => knoten[id] || null };
const inhalt = () => knoten["statusdatei-inhalt"].alle();
const knopfMit = (anfang) => inhalt().find((k) => k.tagName === "button" && k.textContent.startsWith(anfang)) || null;

// ── Geste: nur der synchrone Teil eines Klicks ──
let inGeste = false, gestenverstoesse = 0;
function geste(f) { inGeste = true; try { f(); } finally { inGeste = false; } }
const fehlerMit = (name) => { const f = new Error(name); f.name = name; return f; };
const ruhe = async () => { for (let i = 0; i < 300; i += 1) await Promise.resolve(); };

// ── Platte und Handles, wie Chrome ──
let platte = new Map(), geschlossen = 0, rechtefragen = 0, rechtInGeste = false;
// Was der Nutzer auf die Rechtefrage antwortet; `streng`: Die Frage verlangt eine Geste (SecurityError ohne);
// `halten`: Die Frage bleibt offen, bis der Fall sie beantwortet; `beimLesen`: läuft im ersten `getFile()`.
let nutzer = {};
let frage = null;
function handle(name, recht) {
  const h = { name, kind: "file", recht,
    requestPermission: (o) => {
      rechtefragen += 1;
      if (!o || o.mode !== "readwrite") return Promise.reject(new TypeError("mode"));
      if (nutzer.streng && !inGeste) return Promise.reject(fehlerMit("SecurityError"));
      if (nutzer.scheitertImmer) return Promise.reject(fehlerMit("SecurityError"));
      if (inGeste) rechtInGeste = true;
      if (nutzer.halten) return new Promise((fertig) => { frage = (antwort) => { h.recht = antwort; fertig(antwort); }; });
      h.recht = nutzer.recht || "granted";
      return Promise.resolve(h.recht);
    },
    getFile: async () => {
      if (nutzer.beimLesen) { const tun = nutzer.beimLesen; nutzer.beimLesen = null; tun(); }
      if (!platte.has(name)) throw fehlerMit("NotFoundError");
      const text = platte.get(name);
      return { size: text.length, text: async () => text };
    },
    createWritable: async () => {
      if (h.recht !== "granted") throw fehlerMit("NotAllowedError");
      if (nutzer.beimStrom) { const tun = nutzer.beimStrom; nutzer.beimStrom = null; await tun(); }
      if (nutzer.stromWirft) throw fehlerMit("NoModificationAllowedError");
      let puffer = "";
      // Wie Chrome: geschrieben wird in eine Wechseldatei, erst `close()` setzt sie an die Stelle der alten.
      return { write: async (t) => { if (nutzer.schreibenWirft) throw fehlerMit("QuotaExceededError"); puffer += t; },
               close: async () => { if (nutzer.schliessenWirft) throw fehlerMit("AbortError");
                                    // N2d: etwas geschieht, während `close()` läuft (R-BH8-W1-02).
                                    if (nutzer.beimSchliessen) {
                                      const tun = nutzer.beimSchliessen; nutzer.beimSchliessen = null; await tun();
                                    }
                                    platte.set(name, puffer); geschlossen += 1; },
               abort: async () => {} };
    } };
  return h;
}
let waehler = null, waehlerAufrufe = [];
function waehlerBauen(art, liefern) {
  return () => {
    waehlerAufrufe.push(art);
    if (!inGeste) { gestenverstoesse += 1; return Promise.reject(fehlerMit("SecurityError")); }
    return new Promise((fertig, fehlschlag) => {
      waehler = { art, waehlen: (name) => fertig(liefern(name)),
                  abbrechen: () => fehlschlag(fehlerMit("AbortError")),
                  scheitern: () => fehlschlag(fehlerMit("SecurityError")) };
    });
  };
}
// Der Sichern-Dialog legt die Datei beim Wählen leer an, auch eine vorhandene (E1146); das Handle darf schreiben.
const sichernDialog = waehlerBauen("sichern", (name) => { platte.set(name, ""); return handle(name, "granted"); });
// Der Öffnen-Dialog leert nichts; das Handle darf nur lesen.
const oeffnenDialog = waehlerBauen("oeffnen", (name) => [handle(name, "prompt")]);
const window = { showSaveFilePicker: sichernDialog, showOpenFilePicker: oeffnenDialog };

// ── Was die Web App sonst braucht ──
let meldungen = [], warnend = [], herausgegeben = 0;
function melden(text, warnt) { meldungen.push(String(text)); warnend.push(Boolean(warnt)); }
function melderEinhaengen() {}
let blattfolge = [];
function statusMerken() {}
function statusKnopfNachfuehren() {}
function dateiHerausgeben() { herausgegeben += 1; }
function kopfLesen(zerlegt) { return { inhalt: textwert(zerlegt.inhalt), kennung: textwert(zerlegt.schluesselkennung) }; }
// Krypto ist hier nicht Gegenstand (tresor_pruefen.py): Der Behälter trägt den Klartext in `daten`.
async function behaelterOeffnen(kopf, tresor) { return JSON.parse(platte.get("current_status.json")).daten; }
async function behaelterVersiegeln(text, inhaltsart, tresor) {
  return JSON.stringify({ typ: TRESOR_TYP, version: 1, inhalt: inhaltsart, schluesselkennung: tresor.kennung, daten: text });
}

// Die Vorhaben der Planung A (E1177): `f1`, `f2` tragen Einträge eines anderen Geräts; `x…` und `g1` kennt A nicht.
const VORHABEN_A = ["e1", "e2", "e9", "f1", "f2"].map((id) => ({ id }));
const A = { titel: "A", erstellt: "a", eintraege: VORHABEN_A }, B = { titel: "B", erstellt: "b", eintraege: [] };
const A2 = { titel: "A", erstellt: "a", eintraege: VORHABEN_A.slice() };
const eintrag = (kommentar, tag) => ({ erledigt: true, kommentar, geaendert: `2026-10-${tag}T08:00:00.000Z` });
const zustand = {};
function neu() {
  Object.assign(zustand, { planung: A, oeffnenUebernommen: 1, zieldatei: null, zieldateiFuer: "",
                           zieldateiFremdGemeldet: false, schreibtGerade: false, schreibLauf: 0, statusMarke: 1,
                           statusOffen: true, statusGesichert: null, tresor: null, statusChiffrat: "",
                           statusChiffratMarke: -1, status: Object.create(null) });
  zustand.status.e1 = eintrag("eigen", "20");
  zustand.status.e2 = eintrag("älter auf dem Gerät", "05");
  platte = new Map(); geschlossen = 0; rechtefragen = 0; rechtInGeste = false; meldungen = []; warnend = []; herausgegeben = 0;
  nutzer = {}; frage = null; waehler = null; waehlerAufrufe = []; blatt.open = false; fokus = null;
  knoten["statusdatei-inhalt"].kinder = [];
  window.showSaveFilePicker = sichernDialog; window.showOpenFilePicker = oeffnenDialog;
}
// Wie `planungUebernehmen` im Stand vor R-BH2-02, mit Absicht: Blätter zu, die Verbindung einer anderen Planung gelöst;
// die Sitzung ist eine neue. Eine ungeprüfte Verbindung bleibt hier beim Neuöffnen stehen — so bleibt die zweite
// Sicherung in `mitSchreibrechtVerbinden` messbar (G581, Fall 7e). Das Lösen nach R-BH2-02 prüft N2 an den echten Zeilen.
function wechseln(planung) {
  blatt.open = false;
  if (zustand.zieldatei !== null && !(zustand.zieldateiFuer !== "" && zustand.zieldateiFuer === planung.erstellt)) {
    zustand.zieldatei = null; zustand.zieldateiFuer = "";
  }
  zustand.planung = planung; zustand.oeffnenUebernommen += 1;
  zustand.status = Object.create(null); zustand.schreibLauf += 1; zustand.schreibtGerade = false; zustand.schreibZusage = null;
}
const statusdatei = (eintraege, mehr) => JSON.stringify(Object.assign(
  { typ: "unterrichtsplanung-status", version: 1, gespeichert: "2026-10-01T08:00:00.000Z", planungstitel: "A",
    eintraege }, mehr || {}), null, 2);
const FREMD = { f1: eintrag("fremd 1", "02"), f2: eintrag("fremd 2", "03"), e1: eintrag("älter in der Datei", "01"),
                e2: eintrag("neuer in der Datei", "09") };
const PLANUNG_JSON = JSON.stringify({ typ: "unterrichtsplanung", version: 2, start: "2026-08-10", wochen: 4,
                                      klassen: [], eintraege: [] }, null, 2);

// ── Der Nutzer ──
let auswahlGesehen = false, nachfrageGesehen = false;
/** Tippt die Diskette; zeigt sie die Auswahl, den Knopf zur Absicht. Danach steht ein Wähler offen — oder keiner. */
async function tippen(absicht) {
  auswahlGesehen = false; nachfrageGesehen = false;
  geste(() => statusSpeichern());
  await ruhe();
  if (blatt.open) {
    auswahlGesehen = true;
    const knopf = knopfMit(absicht === "verbinden" ? "Vorhandene" : absicht === "anlegen" ? "Neue" : "(keiner)");
    if (knopf) knopf.click();
    await ruhe();
  }
}
/** Wählt im offenen Dateiwähler; erscheint danach die Nachfrage nach dem Schreibrecht, tippt er ihren Knopf. */
async function waehlen(name, nachfrageTippen = true) {
  if (waehler) { const w = waehler; waehler = null; w.waehlen(name); }
  await ruhe();
  if (blatt.open && knopfMit("Schreibrecht")) {
    nachfrageGesehen = true;
    if (nachfrageTippen) { knopfMit("Schreibrecht").click(); await ruhe(); }
  }
}
function gelesen(name) {
  const text = platte.get(name);
  let stand = null;
  try { stand = JSON.parse(text); } catch (fehler) { return { kennungen: null }; }
  const behaelter = stand.typ === TRESOR_TYP;
  if (behaelter) stand = JSON.parse(stand.daten);
  const e = stand.eintraege || {};
  const werte = { behaelter, kennungen: Array.isArray(e) ? null : Object.keys(e).sort() };
  for (const id of werte.kennungen || []) werte[id] = e[id].kommentar;
  return werte;
}
function stand(name, vorher) {
  return Object.assign({
    auswahl: auswahlGesehen, nachfrage: nachfrageGesehen, waehler: waehlerAufrufe.slice(),
    verbunden: zustand.zieldatei ? zustand.zieldatei.name : null, fuer: zustand.zieldateiFuer,
    bytegleich: vorher === undefined ? null : platte.get(name) === vorher, geschlossen, rechtefragen, rechtInGeste,
    offen: zustand.statusOffen, meldungen: meldungen.slice(), warnend: warnend.slice(), meldungAnfang: meldungen[0] || "", herausgegeben,
    blattOffen: blatt.open,
  }, name && platte.has(name) ? gelesen(name) : {});
}
const S = "current_status.json";
const ausgabe = [];
const fall = (name, werte) => ausgabe.push([name, werte]);

(async () => {
  let vorher;

  neu(); platte.set(S, statusdatei(FREMD));
  await tippen("verbinden"); await waehlen(S);
  fall("1", stand(S));

  // 1d und 9 bauen auf 1 auf: verbunden, dann ein weiterer Haken.
  meldungen = []; warnend = []; waehlerAufrufe = [];
  zustand.status.e9 = eintrag("später", "21"); zustand.statusMarke += 1; zustand.statusOffen = true;
  await tippen("verbinden");
  fall("1d", stand(S));
  // Stand der Platte für 9: wie nach 1d, nur ohne e9 in der Datei — die Uhr trägt es nach.
  const nach1d = JSON.parse(platte.get(S)); delete nach1d.eintraege.e9; platte.set(S, JSON.stringify(nach1d));
  meldungen = []; warnend = [];
  if (zustand.zieldatei) await inDateiSchreiben(false);
  fall("9", stand(S));

  neu(); platte.set(S, statusdatei({ f1: FREMD.f1 })); delete zustand.status.e2;
  await tippen("verbinden"); await waehlen(S);
  fall("1b", stand(S));

  neu(); platte.set(S, ""); delete zustand.status.e2;
  await tippen("verbinden"); await waehlen(S);
  fall("1c", stand(S));

  neu(); vorher = PLANUNG_JSON; platte.set("planung.json", vorher);
  await tippen("verbinden"); await waehlen("planung.json");
  fall("2", stand("planung.json", vorher));

  neu(); vorher = JSON.stringify({ typ: "etwas-anderes", version: 1, eintraege: {} }); platte.set("fremd.json", vorher);
  await tippen("verbinden"); await waehlen("fremd.json");
  fall("2b", stand("fremd.json", vorher));

  neu(); vorher = "Einkaufszettel: Kreide, Schwamm"; platte.set("notiz.json", vorher);
  await tippen("verbinden"); await waehlen("notiz.json");
  fall("2c", stand("notiz.json", vorher));

  neu(); vorher = statusdatei(FREMD, { version: 2 }); platte.set(S, vorher);
  await tippen("verbinden"); await waehlen(S);
  fall("2d", stand(S, vorher));

  neu(); zustand.tresor = { kennung: "00".repeat(16) }; vorher = statusdatei(FREMD); platte.set(S, vorher);
  await tippen("verbinden"); await waehlen(S);
  fall("2e", stand(S, vorher));

  neu(); zustand.tresor = { kennung: "00".repeat(16) }; delete zustand.status.e2;
  platte.set(S, await behaelterVersiegeln(statusdatei({ f1: FREMD.f1, f2: FREMD.f2 }), "status", zustand.tresor));
  await tippen("verbinden"); await waehlen(S);
  fall("2f", stand(S));

  neu(); vorher = "x".repeat(MAX_STATUSGROESSE + 1); platte.set("gross.json", vorher);
  await tippen("verbinden"); await waehlen("gross.json");
  fall("3", stand("gross.json", vorher));

  // 3b: Die Datei verschwindet zwischen Wahl und Lesen. Bis 2.8.0 legt der Sichern-Dialog sie neu und leer an.
  neu(); platte.set("weg.json", statusdatei(FREMD));
  await tippen("verbinden");
  if (waehler && waehler.art === "oeffnen") nutzer.beimLesen = () => platte.delete("weg.json");
  await waehlen("weg.json");
  fall("3b", stand("weg.json"));

  neu(); delete zustand.status.e2;
  await tippen("anlegen"); await waehlen(S);
  fall("4", stand(S));

  neu(); delete zustand.status.e2; platte.set(S, statusdatei(FREMD));
  await tippen("anlegen"); await waehlen(S);
  fall("4b", stand(S));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher);
  await tippen("verbinden");
  // Bis 2.8.0 gibt es nur den Sichern-Dialog; wer dort abbricht, hat nichts gewählt — rot ist dort nur der Wähler.
  if (waehler) { const w = waehler; waehler = null; w.abbrechen(); } await ruhe();
  fall("5", stand(S, vorher));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher);
  await tippen("anlegen");
  if (waehler) { const w = waehler; waehler = null; w.abbrechen(); } await ruhe();
  fall("5b", stand(S, vorher));

  neu();
  await tippen("schliessen"); blatt.close(); await ruhe();
  fall("5c", stand());

  neu(); platte.set(S, statusdatei(FREMD));
  await tippen("verbinden");
  if (waehler && waehler.art === "oeffnen") { const w = waehler; waehler = null; w.scheitern(); } await ruhe();
  fall("5d", stand(S));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher); nutzer.recht = "denied";
  await tippen("verbinden"); await waehlen(S);
  fall("6", stand(S, vorher));

  neu(); platte.set(S, statusdatei(FREMD)); nutzer.streng = true;
  await tippen("verbinden"); await waehlen(S);
  fall("6b", stand(S));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher); nutzer.streng = true; nutzer.recht = "denied";
  await tippen("verbinden"); await waehlen(S);
  fall("6c", stand(S, vorher));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher); nutzer.scheitertImmer = true;
  await tippen("verbinden"); await waehlen(S);
  { const s = stand(S, vorher); s.nachfrageZwei = blatt.open; fall("6d", s); }

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher);
  await tippen("verbinden"); wechseln(B); await waehlen(S);
  fall("7", stand(S, vorher));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher);
  await tippen("verbinden"); wechseln(A2); await waehlen(S);
  fall("7b", stand(S, vorher));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher); nutzer.halten = true;
  await tippen("verbinden"); await waehlen(S);
  wechseln(B); if (frage) frage("granted"); await ruhe();
  fall("7c", stand(S, vorher));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher);
  await tippen("verbinden");
  if (waehler && waehler.art === "oeffnen") nutzer.beimLesen = () => wechseln(B);
  await waehlen(S);
  fall("7d", stand(S, vorher));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher);
  await tippen("verbinden");
  if (waehler && waehler.art === "oeffnen") nutzer.beimLesen = () => wechseln(A2);
  await waehlen(S);
  fall("7e", stand(S, vorher));

  neu(); platte.set(S, statusdatei(FREMD));
  await tippen("anlegen"); wechseln(B); await waehlen(S);
  fall("7f", stand(S));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher);
  await tippen("verbinden"); wechseln(B);
  if (waehler && waehler.art === "oeffnen") { const w = waehler; waehler = null; w.abbrechen(); } await ruhe();
  fall("7g", stand(S, vorher));

  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher);
  await tippen("verbinden"); wechseln(B);
  if (waehler && waehler.art === "oeffnen") { const w = waehler; waehler = null; w.scheitern(); } await ruhe();
  fall("7h", stand(S, vorher));

  // 7i: Die Auswahl bleibt (anders als in der Web App) über den Wechsel offen stehen — der Knopf prüft selbst.
  neu(); platte.set(S, statusdatei(FREMD));
  await tippen("schliessen");
  { const offenGeblieben = blatt.open; wechseln(B); blatt.open = offenGeblieben; }
  { const knopf = knopfMit("Vorhandene"); if (knopf) knopf.click(); } await ruhe();
  fall("7i", stand(S));

  // 7j: wie 7i — die Nachfrage bleibt über den Wechsel stehen, ihr Knopf prüft selbst (R-BH8-W1-03).
  neu(); vorher = statusdatei(FREMD); platte.set(S, vorher); nutzer.streng = true;
  await tippen("verbinden"); await waehlen(S, false);
  { const offenGeblieben = blatt.open; wechseln(B); blatt.open = offenGeblieben; }
  { const knopf = knopfMit("Schreibrecht"); if (knopf) knopf.click(); } await ruhe();
  fall("7j", stand(S, vorher));

  neu(); delete window.showSaveFilePicker; delete window.showOpenFilePicker;
  await tippen("verbinden");
  fall("8", stand());

  neu(); delete window.showOpenFilePicker; delete zustand.status.e2;
  await tippen("anlegen"); await waehlen(S);
  fall("8b", stand(S));

  neu();
  await tippen("schliessen");
  { const knoepfe = inhalt().filter((k) => k.tagName === "button").map((k) => k.textContent);
    const absaetze = inhalt().filter((k) => k.tagName === "p");
    fall("11", { titel: knoten["statusdatei-titel"].textContent, unter: knoten["statusdatei-unter"].textContent,
                 knoepfe, fokus: fokus ? fokus.textContent : null,
                 absatz: absaetze[0] ? absaetze[0].textContent : null,
                 hinweis: absaetze[1] ? absaetze[1].textContent : null }); }

  // ── E1177 „Nur eigene Einträge“ ──
  const X = { x1: eintrag("andere Planung 1", "02"), x2: eintrag("andere Planung 2", "03") };

  neu(); vorher = statusdatei(X, { planungstitel: "B" }); platte.set(S, vorher);
  await tippen("verbinden"); await waehlen(S);
  fall("12", stand(S, vorher));

  neu(); delete zustand.status.e2; platte.set(S, statusdatei({ f1: FREMD.f1, x1: X.x1, x2: X.x2 }));
  await tippen("verbinden"); await waehlen(S);
  fall("12b", stand(S));

  neu(); delete zustand.status.e2;
  platte.set(S, statusdatei({ e1: FREMD.e1, f1: FREMD.f1, g1: eintrag("Vorhaben inzwischen gelöscht", "04") }));
  await tippen("verbinden"); await waehlen(S);
  fall("12c", stand(S));

  neu(); delete zustand.status.e2; platte.set(S, statusdatei({}));
  await tippen("verbinden"); await waehlen(S);
  fall("12d", stand(S));

  neu(); zustand.tresor = { kennung: "00".repeat(16) }; delete zustand.status.e2;
  platte.set(S, await behaelterVersiegeln(statusdatei({ f1: FREMD.f1, x1: X.x1 }), "status", zustand.tresor));
  await tippen("verbinden"); await waehlen(S);
  fall("12e", stand(S));

  // 12f: Die schon verbundene Datei vereint wie bisher — ein später dazugekommener fremder Eintrag bleibt stehen.
  neu(); delete zustand.status.e2; platte.set(S, statusdatei({ f1: FREMD.f1 }));
  await tippen("verbinden"); await waehlen(S);
  { const datei = JSON.parse(platte.get(S)); datei.eintraege.x9 = eintrag("später von woanders", "22");
    platte.set(S, JSON.stringify(datei)); }
  zustand.status.e9 = eintrag("später", "21"); zustand.statusMarke += 1; zustand.statusOffen = true; meldungen = []; warnend = [];
  if (zustand.zieldatei) await inDateiSchreiben(false);
  fall("12f", stand(S));

  // 12g: Neu anlegen über die Statusdatei einer anderen Planung — ausdrücklich ersetzt, keine Abweisung.
  neu(); delete zustand.status.e2; platte.set(S, statusdatei(X, { planungstitel: "B" }));
  await tippen("anlegen"); await waehlen(S);
  fall("12g", stand(S));

  // ── E1179: D2 warnend, wenn Einträge wegfielen ──
  neu(); delete zustand.status.e2; platte.set(S, statusdatei({ f1: FREMD.f1, x1: X.x1 }));
  await tippen("verbinden"); await waehlen(S);
  fall("13", stand(S));

  neu(); delete zustand.status.e2; platte.set(S, statusdatei({ f1: FREMD.f1 }));
  await tippen("verbinden"); await waehlen(S);
  fall("13b", stand(S));

  fall("10", { gestenverstoesse });
  print(JSON.stringify(ausgabe));
})().catch((fehler) => { print("AUSNAHME " + fehler + "\n" + (fehler && fehler.stack)); });
"""


def statusdateiFaelleLaufen(html: str, skript: str, deklarationen: str) -> int:
    """Lässt den Weg der Diskette — Auswahl, Dateiwähler, Schreibrecht, `inDateiSchreiben` — gegen die Attrappe laufen
    (R95-01); Zahl der Abweichungen."""
    teile = [deklarationen,
             # Von den Konstanten des Status bis `eintraegeVereinen`: samt `kommentarKuerzen`, `zeitstempelBrauchbar`,
             # `statusAlsText`.
             pruefhilfen.abschnitt(skript, "const STATUS_SCHLUESSEL", "eintraegeVereinen"),
             pruefhilfen.konstante(skript, "AUSGABE_VERFALLEN"),
             pruefhilfen.konstante(skript, "AUSGABE_VERFALLEN_LEER"),
             pruefhilfen.konstante(skript, "sitzungsabschluesse")]  # `statusSpeichern` schließt seit 2.9.3 ab (F-15)
    teile += [pruefhilfen.funktion(skript, name) for name in STATUSDATEI_FUNKTIONEN]
    for name in STATUSDATEI_FUNKTIONEN_NEU:
        try:
            teile.append(pruefhilfen.funktion(skript, name))
        except SystemExit:
            pass
    probe = "\n".join(teile) + "\n" + STATUSDATEI_ATTRAPPE
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    letzte = lauf.stdout.strip().splitlines()[-1] if lauf.stdout.strip() else ""
    if lauf.returncode != 0 or not letzte.startswith("["):
        print("jsc meldet einen Fehler (Statusdatei verbinden oder neu anlegen):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict((name, werte) for name, werte in json.loads(letzte))
    # Fall 14 liest den Text der Seite (E1185).
    blatt = re.search(r'<dialog class="([^"]*)" id="blatt-statusdatei"', html)
    klassen = blatt.group(1).split() if blatt else []
    ergebnisse["14"] = {"klasse": "blatt-statuswahl" in klassen, "schmal": "blatt-schmal" in klassen,
                        "regel": len(re.findall(r"^\.blatt-statuswahl \{ width: min\(620px, 92vw\); \}$", html, re.M))}
    fehler = 0
    for name, erwartet in STATUSDATEIFAELLE:
        ist = ergebnisse.get(name.split(" ", 1)[0])
        if ist is None:
            abweichend = ["kein Ergebnis"]
        else:
            abweichend = []
            for feld, soll in erwartet.items():
                wert = ist.get(feld)
                passt = wert.startswith(soll) if feld == "meldungAnfang" and isinstance(wert, str) else wert == soll
                if not passt:
                    abweichend.append(f"{feld}: erwartet {soll!r}, gelesen {wert!r}")
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG Statusdatei verbinden, {name}")
            for zeile in abweichend:
                print(f"              {zeile}")
        else:
            print(f"  stimmt    Statusdatei verbinden, {name}")
    return fehler


# BH2-Nachfassen (v96; Zug-Review BH2: R-BH2-01 bis -05, Zug-Review BH1: BH1-02). Dieselbe Attrappe wie oben, mit drei
# Unterschieden: `kopfLesen` läuft echt (R-BH2-01), das Neuöffnen einer Planung löst die Verbindung mit den Zeilen aus
# `planungUebernehmen` selbst (R-BH2-02), und `statusMerken` und `inDateiSchreiben` werden gezählt (BH1-02).
NACHFASS_D3 = "„current_status.json“ wurde nicht verbunden und nicht verändert: "
NACHFASS_INFO = ("Am Rechner (Chrome, Edge) fragt die Web App beim ersten Tipp auf die Diskette, ob eine vorhandene "
                 "Statusdatei gewählt oder eine neue angelegt werden soll, und schreibt danach alle 5 Sekunden ohne "
                 "Rückfrage hinein. Safari bietet diesen Weg nicht, auf dem iPad bleibt es daher beim Teilen-Blatt.")
NACHFASSFAELLE = [
    # R-BH2-01 (E1180): Beim ersten Verbinden steht im Grund kein Text und keine Zahl aus der gewählten Datei.
    ("N1 R-BH2-01: verschlüsselt, gültiger Behälter mit anderem Inhalt: D3 „keine Statusdatei“, ohne den Inhalt",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0, "traegtDateitext": False,
      "meldungen": [NACHFASS_D3 + "Die Datei ist keine Statusdatei."]}),
    ("N1b R-BH2-01: verschlüsselt, Behälter aus einer neueren Fassung: D3 ohne die Zahl",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0, "traegtDateitext": False,
      "meldungen": [NACHFASS_D3 + "Die Datei stammt aus einer neueren Fassung."]}),
    ("N1c R-BH2-01, Gegenfall: Die schon verbundene Datei meldet den bisherigen Text samt Inhalt",
     {"verbunden": "current_status.json", "bytegleich": True,
      "meldungen": ["Die verbundene Datei wurde nicht überschrieben: Die Datei ist ein Behälter mit dem Inhalt "
                    "„geheimwort“, kein Status, und wird nicht übernommen."]}),
    ("N1d R-BH2-01, Gegenfall: Die schon verbundene Datei nennt bei neuerer Fassung weiter die Zahl — seit 2.9.8 in "
     "einem eigenen Satz mit dem einen Rat (RS-C6, R3-04; W4-3, E1870)",
     {"verbunden": "current_status.json", "bytegleich": True,
      "meldungen": ["Die verbundene Datei stammt aus einer neueren Fassung (7) und wurde nicht überschrieben — bitte die neueste Web App öffnen."]}),
    ("N1e RS-C6, R3-04: Die schon verbundene Datei aus einer anderen Fassung der Web App — ein Satz, ein Rat (W4-3)",
     {"verbunden": "current_status.json", "bytegleich": True,
      "meldungen": ["Die verbundene Datei stammt aus einer anderen Fassung der Web App und wurde nicht überschrieben — bitte die neueste Web App öffnen."]}),
    ("N1f R3-03: Die schon verbundene Datei mit fremdem Inhalt im Kopf — ohne Richtungszeichen und gekürzt",
     {"verbunden": "current_status.json", "bytegleich": True,
      "meldungen": ["Die verbundene Datei wurde nicht überschrieben: Die Datei ist ein Behälter mit dem Inhalt "
                    "„geheim" + "x" * 34 + "…“, kein Status, und wird nicht übernommen."]}),
    ("N1g RS-C6: Behälter aus einer neueren Fassung — der Fehler trägt den einen Rat (W4-1) und seine zwei Ersatzsätze",
     {"fehler": "Der Behälter stammt aus einer neueren Fassung (7) und bleibt unangetastet — bitte die neueste Web App öffnen.",
      "ersatz": "Die Datei stammt aus einer neueren Fassung.",
      "verbunden": "Die verbundene Datei stammt aus einer neueren Fassung (7) und wurde nicht überschrieben — bitte die neueste Web App öffnen."}),
    # R-BH2-02: Eine noch ungeprüfte Verbindung löst sich, wenn dieselbe Planung neu geöffnet wird.
    ("N2 R-BH2-02: dieselbe Planung neu geöffnet zwischen Lesen und Schreiben: gelöst, ⌘S und Uhr schreiben nicht",
     {"verbundenNachOeffnen": None, "auswahlBeiS": True, "verbunden": None, "bytegleich": True, "geschlossen": 0,
      "ungeprueft": False, "meldungen": [STATUSDATEI_VERFALLEN]}),
    ("N2b R-BH2-02, Gegenfall: Die geprüfte Verbindung bleibt beim Neuöffnen derselben Planung stehen",
     {"verbundenNachOeffnen": "current_status.json", "verbunden": "current_status.json", "ungeprueft": False,
      "kennungen": ["e1", "e9", "f1"]}),
    ("N2c R-BH2-02: nach abgewiesener Datei gilt keine Verbindung mehr als ungeprüft",
     {"verbunden": None, "ungeprueft": False}),
    ("N2d R-BH8-W1-02: dieselbe Planung neu geöffnet, während das erste Schreiben in `close()` steckt: gelöst, Hinweis E1113",
     {"verbunden": None, "ungeprueft": False, "meldungen": [STATUSDATEI_VERFALLEN]}),
    ("N2e R-BH8N-02: wie N2d mit gemischter Datei — der Hinweis nennt den weggefallenen Eintrag (E1179)",
     {"verbunden": None, "ungeprueft": False, "kennungen": ["e1", "f1"],
      "meldungen": [STATUSDATEI_VERFALLEN + " 1 Eintrag gehört zu keinem Vorhaben dieser Planung und steht nicht mehr in "
                    "der Datei."]}),
    ("N2f R-BH8N-09: wie N2e, aber eine andere Planung geöffnet — der Hinweis meint die vorige Planung",
     {"verbunden": None, "ungeprueft": False,
      "meldungen": [STATUSDATEI_VERFALLEN + " 1 Eintrag gehört zu keinem Vorhaben der vorigen Planung und steht nicht mehr "
                    "in der Datei."]}),
    # R-BH2-03: Scheitert das erste Schreiben, im Rahmen von D3 — die Datei war nie verbunden.
    ("N3 R-BH2-03: erstes Verbinden, createWritable wirft: D3, nicht verbunden, bytegleich",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": [NACHFASS_D3 + "In die Datei ließ sich nicht schreiben."]}),
    ("N3b R-BH2-03: erstes Verbinden, write wirft: D3, nicht verbunden, bytegleich",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": [NACHFASS_D3 + "In die Datei ließ sich nicht schreiben."]}),
    ("N3c R-BH2-03: erstes Verbinden, close wirft: D3, nicht verbunden, bytegleich",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": [NACHFASS_D3 + "In die Datei ließ sich nicht schreiben."]}),
    ("N3d R-BH2-03, Gegenfall: Die schon verbundene Datei meldet den bisherigen Text",
     {"verbunden": None, "meldungen": ["In die verbundene Datei ließ sich nicht schreiben."]}),
    # R-BH2-04: Gezählt wird nur, was ein gültiger Eintrag ist.
    ("N4 R-BH2-04: Datei nur aus ungültigen Einträgen: still verbunden, nichts weggefallen",
     {"verbunden": "current_status.json", "kennungen": ["e1"], "warnend": [False],
      "meldungen": ["„current_status.json“ ist verbunden — der Stand dieses Geräts steht jetzt in der Datei."]}),
    ("N4b R-BH2-04: gültig-fremd und ungültig gemischt: weggefallen zählt nur die gültig-fremden",
     {"verbunden": "current_status.json", "kennungen": ["e1", "f1"], "warnend": [True],
      "meldungen": ["„current_status.json“ ist verbunden — 1 Eintrag der Datei bleibt erhalten, der Stand dieses "
                    "Geräts ist dazugeschrieben. 1 Eintrag gehört zu keinem Vorhaben dieser Planung und steht "
                    "nicht mehr in der Datei."]}),
    ("N4c R-BH2-04: gültig-fremd und ungültig, kein eigener: abgewiesen wie bei nur fremden",
     {"verbunden": None, "bytegleich": True, "geschlossen": 0,
      "meldungen": [NACHFASS_D3 + "Kein Eintrag der Datei gehört zu einem Vorhaben dieser Planung. Vermutlich ist "
                    "es die Statusdatei einer anderen Planung."]}),
    # R-BH2-05: Das Info-Blatt beschreibt den Weg von E1163 — wörtlich.
    ("N5 R-BH2-05: Info-Blatt, Absatz zur Diskette am Rechner wörtlich", {"absatz": NACHFASS_INFO}),
    # BH1-02: Liest die Wiederaufnahme den Stand dieser Planung, schreibt die Diskette nicht (wie R-BF5-08, E1100).
    ("N6 BH1-02: Diskette während der Wiederaufnahme, Datei verbunden: kein Schreiben, kein Merken, Meldung",
     {"schreibversuche": 0, "gemerkt": 0, "geschlossen": 0, "bytegleich": True,
      "meldungen": ["Der Stand wird gerade gelesen — bitte gleich noch einmal auf die Diskette tippen."]}),
    ("N6b BH1-02: Diskette während der Wiederaufnahme, nichts verbunden: keine Auswahl, kein Wähler, Meldung",
     {"auswahl": False, "waehler": [], "gemerkt": 0, "herausgegeben": 0,
      "meldungen": ["Der Stand wird gerade gelesen — bitte gleich noch einmal auf die Diskette tippen."]}),
    ("N6c BH1-02, Gegenfall: ohne laufende Wiederaufnahme wie bisher",
     {"schreibversuche": 1, "gemerkt": 1, "geschlossen": 1,
      "meldungen": ["Status in die verbundene Datei geschrieben."]}),
    ("N6d BH1-02, Gegenfall: Die Wiederaufnahme einer anderen Planung hält die Diskette nicht an",
     {"schreibversuche": 1, "gemerkt": 1, "geschlossen": 1,
      "meldungen": ["Status in die verbundene Datei geschrieben."]}),
]

NACHFASS_PROBE = r"""
// ── Was die Gruppe anders hält als die Attrappe oben ──
const atob = (text) => {
  const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  const rein = text.replace(/=+$/, "");
  let bits = 0, zahl = 0, aus = "";
  for (const z of rein) {
    const wert = alphabet.indexOf(z);
    if (wert < 0) throw new Error("InvalidCharacterError");
    zahl = (zahl << 6) | wert; bits += 6;
    if (bits >= 8) { bits -= 8; aus += String.fromCharCode((zahl >> bits) & 255); }
  }
  return aus;
};
let gemerkt = 0, schreibversuche = 0;
statusMerken = () => { gemerkt += 1; };
const schreibenEcht = inDateiSchreiben;
inDateiSchreiben = (...werte) => { schreibversuche += 1; return schreibenEcht(...werte); };
// Das Neuöffnen mit den Zeilen aus `planungUebernehmen` (R-BH2-02).
function verbindungPruefen(planung) {
  __VERBINDUNG__
  return verbindungGeloest;
}
function oeffnen(planung) {
  blatt.open = false;
  verbindungPruefen(planung);
  zustand.planung = planung; zustand.oeffnenUebernommen += 1;
  zustand.status = Object.create(null); zustand.schreibLauf += 1; zustand.schreibtGerade = false; zustand.schreibZusage = null;
}
function neuN() {
  neu();
  zustand.zieldateiUngeprueft = false; zustand.wiederaufnahmeVon = null;
  gemerkt = 0; schreibversuche = 0;
  delete zustand.status.e2;
}
const KENNUNG_A = "00".repeat(16);
const behaelterMit = (mehr) => JSON.stringify(Object.assign(
  { typ: TRESOR_TYP, version: 1, inhalt: "status", schluesselkennung: KENNUNG_A, verfahren: TRESOR_VERFAHREN,
    nonce: "AAAAAAAAAAAAAAAA", wicklungen: [], daten: "AAAAAAAAAAAAAAAAAAAAAA==" }, mehr));
function standN(name, vorher, dateitext) {
  // Ein Behälter in echter Form trägt keinen lesbaren Klartext — dann nur die Bytes.
  let s;
  try { s = stand(name, vorher); } catch (fehler) { s = stand(); s.bytegleich = platte.get(name) === vorher; }
  Object.assign(s, { gemerkt, schreibversuche, ungeprueft: Boolean(zustand.zieldateiUngeprueft),
                     traegtDateitext: dateitext ? meldungen.some((m) => m.includes(dateitext)) : null });
  return s;
}

(async () => {
  let vorher;

  // N1, N1b: erstes Verbinden, verschlüsselte Planung.
  neuN(); zustand.tresor = { kennung: KENNUNG_A };
  vorher = behaelterMit({ inhalt: "geheimwort" }); platte.set(S, vorher);
  await tippen("verbinden"); await waehlen(S);
  fall("N1", standN(S, vorher, "geheimwort"));

  neuN(); zustand.tresor = { kennung: KENNUNG_A };
  vorher = behaelterMit({ version: 7 }); platte.set(S, vorher);
  await tippen("verbinden"); await waehlen(S);
  fall("N1b", standN(S, vorher, "7"));

  // N1c, N1d: erst mit leerer Datei verbinden, dann liegt dort der fremde Behälter.
  for (const [name, mehr] of [["N1c", { inhalt: "geheimwort" }], ["N1d", { version: 7 }]]) {
    neuN(); zustand.tresor = { kennung: KENNUNG_A }; platte.set(S, "");
    await tippen("verbinden"); await waehlen(S);
    vorher = behaelterMit(mehr); platte.set(S, vorher);
    meldungen = []; warnend = [];
    await tippen("verbinden");
    fall(name, standN(S, vorher));
  }
  // N1e: wie N1c, unverschlüsselt — in der verbundenen Datei liegt ein Klartext-Stand einer anderen Fassung (W4-3).
  neuN(); platte.set(S, "");
  await tippen("verbinden"); await waehlen(S);
  vorher = JSON.stringify({ typ: STATUS_TYP, version: STATUS_VERSION + 1, eintraege: {} }); platte.set(S, vorher);
  meldungen = []; warnend = [];
  await tippen("verbinden");
  fall("N1e", standN(S, vorher));
  // N1f: wie N1c, der fremde Inhalt trägt ein Richtungszeichen und 200 Zeichen (R3-03).
  neuN(); zustand.tresor = { kennung: KENNUNG_A }; platte.set(S, "");
  await tippen("verbinden"); await waehlen(S);
  vorher = behaelterMit({ inhalt: "ge\u202Eheim" + "x".repeat(200) }); platte.set(S, vorher);
  meldungen = []; warnend = [];
  await tippen("verbinden");
  fall("N1f", standN(S, vorher));
  // N1g: der Fehler selbst, aus dem echten `kopfLesen` (W4-1).
  fall("N1g", (() => {
    try { kopfLesen(JSON.parse(behaelterMit({ version: 7 }))); return { fehler: "keiner" }; }
    catch (f) { return { fehler: f.message, ersatz: f.ersatz, verbunden: f.verbunden }; }
  })());

  // N2: dieselbe Planung neu geöffnet, während das erste Schreiben auf `createWritable` wartet.
  neuN(); vorher = statusdatei({ f1: FREMD.f1, x1: eintrag("andere Planung", "02") }); platte.set(S, vorher);
  let nachOeffnen = "nicht erreicht", auswahlBeiS = null;
  nutzer.beimStrom = async () => {
    oeffnen(A2);
    nachOeffnen = zustand.zieldatei ? zustand.zieldatei.name : null;
    zustand.status.e9 = eintrag("in der neu geöffneten Planung", "21"); zustand.statusMarke += 1;
    // ⌘S, dann die Uhr — wie `statusUhrStarten`.
    geste(() => statusSpeichern());
    await ruhe();
    auswahlBeiS = blatt.open; blatt.open = false;
    if (zustand.zieldatei) await inDateiSchreiben(false);
    await ruhe();
  };
  await tippen("verbinden"); await waehlen(S);
  // Der Haken oben wartet selbst; erst danach läuft das erste Schreiben zu Ende.
  for (let i = 0; i < 6; i += 1) await ruhe();
  fall("N2", Object.assign(standN(S, vorher), { verbundenNachOeffnen: nachOeffnen, auswahlBeiS }));

  neuN(); platte.set(S, statusdatei({ f1: FREMD.f1 }));
  await tippen("verbinden"); await waehlen(S);
  oeffnen(A2);
  nachOeffnen = zustand.zieldatei ? zustand.zieldatei.name : null;
  zustand.status.e9 = eintrag("in der neu geöffneten Planung", "21"); zustand.statusMarke += 1;
  if (zustand.zieldatei) await inDateiSchreiben(false);
  fall("N2b", Object.assign(standN(S), { verbundenNachOeffnen: nachOeffnen }));

  neuN(); platte.set("planung.json", PLANUNG_JSON);
  await tippen("verbinden"); await waehlen("planung.json");
  fall("N2c", standN("planung.json"));

  // N2d: wie N2, aber das Neuöffnen kommt erst, während das erste Schreiben in `close()` steckt (R-BH8-W1-02).
  neuN(); platte.set(S, statusdatei({ f1: FREMD.f1 }));
  nutzer.beimSchliessen = async () => { oeffnen(A2); };
  await tippen("verbinden"); await waehlen(S);
  for (let i = 0; i < 6; i += 1) await ruhe();
  fall("N2d", standN(S));

  // N2e: wie N2d, die Datei trägt dazu einen Eintrag einer anderen Planung (R-BH8N-02).
  neuN(); platte.set(S, statusdatei({ f1: FREMD.f1, x1: eintrag("andere Planung", "02") }));
  nutzer.beimSchliessen = async () => { oeffnen(A2); };
  await tippen("verbinden"); await waehlen(S);
  for (let i = 0; i < 6; i += 1) await ruhe();
  fall("N2e", standN(S));

  // N2f: wie N2e, aber während `close()` geht eine andere Planung auf (R-BH8N-09).
  neuN(); platte.set(S, statusdatei({ f1: FREMD.f1, x1: eintrag("andere Planung", "02") }));
  nutzer.beimSchliessen = async () => { oeffnen(B); };
  await tippen("verbinden"); await waehlen(S);
  for (let i = 0; i < 6; i += 1) await ruhe();
  fall("N2f", standN(S));

  // N3–N3c: Das erste Schreiben scheitert an einer der drei Stellen.
  for (const [name, stelle] of [["N3", "stromWirft"], ["N3b", "schreibenWirft"], ["N3c", "schliessenWirft"]]) {
    neuN(); vorher = statusdatei({ f1: FREMD.f1 }); platte.set(S, vorher); nutzer[stelle] = true;
    await tippen("verbinden"); await waehlen(S);
    fall(name, standN(S, vorher));
  }
  neuN(); platte.set(S, statusdatei({ f1: FREMD.f1 }));
  await tippen("verbinden"); await waehlen(S);
  meldungen = []; warnend = []; nutzer.stromWirft = true;
  zustand.status.e9 = eintrag("später", "21"); zustand.statusMarke += 1;
  await tippen("verbinden");
  fall("N3d", standN(S));

  // N4–N4c: ungültige Einträge — Kennung außerhalb des Musters, kein Objekt.
  const UNGUELTIG = { "-kennung": eintrag("Kennung außerhalb des Musters", "02"), e5: "kein Objekt" };
  neuN(); platte.set(S, statusdatei(UNGUELTIG));
  await tippen("verbinden"); await waehlen(S);
  fall("N4", standN(S));

  neuN(); platte.set(S, statusdatei(Object.assign({ f1: FREMD.f1, x1: eintrag("andere Planung", "02") }, UNGUELTIG)));
  await tippen("verbinden"); await waehlen(S);
  fall("N4b", standN(S));

  neuN(); vorher = statusdatei(Object.assign({ x1: eintrag("andere Planung", "02") }, UNGUELTIG)); platte.set(S, vorher);
  await tippen("verbinden"); await waehlen(S);
  fall("N4c", standN(S, vorher));

  // N6–N6d: die Diskette, während die Wiederaufnahme liest.
  for (const [name, liest] of [["N6", () => zustand.planung], ["N6c", () => null], ["N6d", () => B]]) {
    neuN(); platte.set(S, statusdatei({ f1: FREMD.f1 }));
    await tippen("verbinden"); await waehlen(S);
    vorher = platte.get(S);
    zustand.status.e9 = eintrag("später", "21"); zustand.statusMarke += 1; zustand.statusOffen = true;
    meldungen = []; warnend = []; geschlossen = 0; gemerkt = 0; schreibversuche = 0;
    zustand.wiederaufnahmeVon = liest();
    await tippen("verbinden");
    fall(name, standN(S, vorher));
  }
  neuN(); zustand.wiederaufnahmeVon = zustand.planung;
  await tippen("verbinden");
  fall("N6b", standN());

  print(JSON.stringify(ausgabe));
})().catch((fehler) => { print("AUSNAHME " + fehler + "\n" + (fehler && fehler.stack)); });
"""


def nachfassFaelleLaufen(skript: str, deklarationen: str) -> int:
    """Die Fälle zum BH2-Nachfassen gegen die Attrappe der Dateiwähler; Zahl der Abweichungen."""
    teile = [deklarationen,
             pruefhilfen.abschnitt(skript, "const STATUS_SCHLUESSEL", "eintraegeVereinen"),
             pruefhilfen.konstante(skript, "AUSGABE_VERFALLEN"),
             pruefhilfen.konstante(skript, "AUSGABE_VERFALLEN_LEER"),
             pruefhilfen.konstante(skript, "sitzungsabschluesse")]  # `statusSpeichern` schließt seit 2.9.3 ab (F-15)
    namen = STATUSDATEI_FUNKTIONEN + STATUSDATEI_FUNKTIONEN_NEU + ["kopfLesen", "base64Von", "hexVon", "wicklungGueltig"]
    teile += [pruefhilfen.funktion(skript, name) for name in namen]
    # Die Attrappe bis vor ihre Fälle; ihr `kopfLesen` weicht dem echten.
    geruest = STATUSDATEI_ATTRAPPE[:STATUSDATEI_ATTRAPPE.index("(async () => {")]
    ersatz = [zeile for zeile in geruest.split("\n") if zeile.startswith("function kopfLesen(")]
    if len(ersatz) != 1:
        print("  Attrappe: `kopfLesen` nicht genau einmal gefunden.")
        return 1
    geruest = geruest.replace(ersatz[0] + "\n", "")
    # Die Zeilen, mit denen `planungUebernehmen` die Verbindung löst — aus der Seite, nicht nachgebaut.
    uebernehmen = pruefhilfen.funktion(skript, "planungUebernehmen")
    # Seit R-BH2N-01 beginnt das Lösen mit `verbindungFremd`; davor gab es nur `verbindungGeloest`.
    anfang = (uebernehmen.index("const verbindungFremd") if "const verbindungFremd" in uebernehmen
              else uebernehmen.index("const verbindungGeloest"))
    wenn = uebernehmen.index("if (verbindungGeloest) {", anfang)
    loesen = uebernehmen[anfang:pruefhilfen.klammerende(uebernehmen, wenn) + 1]
    probe = "\n".join(teile) + "\n" + geruest + NACHFASS_PROBE.replace("__VERBINDUNG__", loesen)
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    letzte = lauf.stdout.strip().splitlines()[-1] if lauf.stdout.strip() else ""
    if lauf.returncode != 0 or not letzte.startswith("["):
        print("jsc meldet einen Fehler (BH2-Nachfassen):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict((name, werte) for name, werte in json.loads(letzte))
    # N5 liest den Absatz aus `infoZeigen`: die Zeichenketten des Aufrufs, aneinandergehängt.
    info = pruefhilfen.funktion(skript, "infoZeigen")
    stelle = info.find('"Am Rechner')
    absatz = ""
    if stelle >= 0:
        absatz = "".join(json.loads(stueck) for stueck in
                         re.findall(r'"(?:[^"\\]|\\.)*"', info[stelle:info.index("));", stelle)]))
    ergebnisse["N5"] = {"absatz": absatz}
    fehler = 0
    for name, erwartet in NACHFASSFAELLE:
        ist = ergebnisse.get(name.split(" ", 1)[0])
        abweichend = (["kein Ergebnis"] if ist is None else
                      [f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}"
                       for feld, soll in erwartet.items() if ist.get(feld) != soll])
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG Nachfassen, {name}")
            for zeile in abweichend:
                print(f"              {zeile}")
        else:
            print(f"  stimmt    Nachfassen, {name}")
    return fehler


# B22: Die Wiederaufnahme aus dem Browserspeicher gehoert der Planung, fuer
# die sie begann — wird waehrend des Wartens eine andere geoeffnet, landet
# nichts von der ersten im Status oder Speicher der zweiten.
WIEDERAUFNAHMEFAELLE = [
    ("Ungestoert: ein Eintrag wieder aufgenommen, gemerkt",
     {"zahl": 1, "status": ["a1"], "offen": True, "gemerkt": 1}),
    ("Wechsel waehrend der Wiederaufnahme: nichts von A in B",
     {"zahlA": 0, "zahlB": 0, "status": [], "offen": False, "gemerkt": 1}),
    # F05: Ein fremder Stand (neuere Fassung), der erst nach dem Wechsel zu B
    # gedeutet wird, sperrt B nicht und warnt B nicht.
    ("Fremder Stand fuer A nach dem Wechsel zu B: B bleibt merkbar, keine Warnung",
     {"zahlA": 0, "zahlB": 0, "speicherFremd": False, "warnungen": 0}),
    ("Fremder Stand der eigenen Planung: gesperrt und gemeldet",
     {"zahl": 0, "speicherFremd": True, "warnungen": 1}),
    # W1-02 (BF5): Scheitert nur das Zurückschreiben der Wiederaufnahme, liegt der gelesene Stand unverändert im
    # Speicher — die Sitzung gilt als gemerkt (E1095 weist nicht ab), bis sich etwas ändert.
    ("Zurückschreiben der Wiederaufnahme gescheitert: gemerkt, bis sich etwas ändert",
     {"zahl": 1, "offen": True, "gemerktGilt": True, "nachAenderung": False}),
    # Änderte sich während des Lesens etwas, liegt nicht alles im Speicher — dann gilt die Ausnahme nicht.
    ("Änderung während der Wiederaufnahme, Zurückschreiben gescheitert: nicht gemerkt",
     {"zahl": 1, "gemerktGilt": False}),
    # R-BF5-08, E1100 (BF5a): Die Schranke „Wiederaufnahme liest“ steht genau, solange gelesen wird; eine überholte
    # Wiederaufnahme räumt die Schranke der neuen nicht ab.
    ("Schranke „Wiederaufnahme liest“: steht beim Lesen, fällt danach",
     {"waehrend": True, "danach": True}),
    ("Überholte Wiederaufnahme räumt die Schranke der neuen nicht ab",
     {"nachA": True, "nachB": True}),
    # Was während des Lesens geändert wurde (statusMerken war gesperrt), bleibt offen und wird danach gemerkt — auch,
    # wenn nichts zu lesen war.
    ("Änderung während des Lesens, nichts gespeichert: offen und danach gemerkt",
     {"offen": True, "gemerktDanach": 1, "gesperrtDanach": 0}),
    ("Änderung während des Lesens, leerer gespeicherter Stand: offen und danach gemerkt",
     {"offen": True, "gemerktDanach": 1, "gesperrtDanach": 0}),
    # R97-W1-01 (E1278): Das Öffnen einer Planung gibt die einmalige Meldung über der Grenze wieder frei.
    ("Öffnen einer Planung setzt die einmalige Meldung über der Grenze zurück (E1278)",
     {"datei": True, "marke": True}),
]


def wiederaufnahmeFaelleLaufen(skript: str) -> int:
    """Laesst `statusWiederaufnehmen` gegen Speicher-Attrappen laufen (B22); Zahl der Abweichungen."""
    rumpf = pruefhilfen.funktion(skript, "statusWiederaufnehmen")
    if not rumpf.startswith("async"):
        rumpf = "async " + rumpf
    # Ob die Sitzung als gemerkt gilt (v94, E1095) — aus der Datei; vor v94 gibt es die Frage nicht.
    try:
        rumpf += "\n" + pruefhilfen.funktion(skript, "sitzungGemerkt")
    except (SystemExit, ValueError, KeyError):
        rumpf += "\nfunction sitzungGemerkt() { return null; }"
    probe = rumpf + "\n" + """
let gemerkt = 0, gesperrt = 0, freigabe = null, gespeichertStand = null, fremdStand = false, warnungen = 0;
// Wie das Original seit E1100: Solange die Wiederaufnahme der offenen Planung liest, merkt es nichts (gezählt).
function statusMerken() {
  if (zustand.wiederaufnahmeVon === zustand.planung) { gesperrt += 1; return; }
  gemerkt += 1;
}
function melden(text, warnung) { if (warnung) warnungen += 1; }
function kommentarKuerzen(t) { return typeof t === "string" ? t : ""; }
function textwert(v) { return typeof v === "string" ? v : ""; }
function zeitstempelBrauchbar(s) { return /^\\d{4}-\\d{2}-\\d{2}T/.test(s); }
function wahrheit(v) { return v === true; }
function istObjekt(v) { return v !== null && typeof v === "object" && !Array.isArray(v); }
const GEFAEHRLICHE_SCHLUESSEL = new Set(["__proto__", "constructor", "prototype"]);
async function statusAusSpeicher(planung) {
  await new Promise((r) => { freigabe = r; });
  return { stand: gespeichertStand, fremd: fremdStand, grund: fremdStand ? "fremd" : "" };
}
const zustand = { status: Object.create(null), ausgang: null, statusOffen: false, statusVerworfen: 0,
                  statusVerworfene: [], merkenVerwehrt: false, kennungGemeldet: false, speicherFremd: false,
                  zieldateiFremdGemeldet: false, statusGesichert: null, statusChiffrat: "",
                  statusChiffratMarke: -1, gespeichertMarke: -1, merkLauf: 0, schreibLauf: 0,
                  schreibtGerade: false, planung: null, statusMarke: 4, wiederaufnahmeVon: null };
function eintrag(id) { return { id, titel: id, erledigt: false, kommentar: "", statusGeaendert: "" }; }
const A = { titel: "A", eintraege: [eintrag("a1")] };
const B = { titel: "B", eintraege: [eintrag("b1")] };
const gespeichertA = { eintraege: { a1: { erledigt: true, kommentar: "k", geaendert: "2026-09-12T10:00:00.000Z" } } };
const ausgabe = [];
(async () => {
  zustand.planung = A;
  const p1 = statusWiederaufnehmen(A);
  gespeichertStand = gespeichertA; freigabe();
  const zahl = await p1;
  ausgabe.push(["Ungestoert: ein Eintrag wieder aufgenommen, gemerkt",
                { zahl, status: Object.keys(zustand.status), offen: zustand.statusOffen, gemerkt }]);

  zustand.planung = A;
  const pA = statusWiederaufnehmen(A);
  const freigabeA = freigabe;
  zustand.planung = B;
  const pB = statusWiederaufnehmen(B);
  const freigabeB = freigabe;
  gespeichertStand = gespeichertA; freigabeA();
  const zahlA = await pA;
  gespeichertStand = null; freigabeB();
  const zahlB = await pB;
  ausgabe.push(["Wechsel waehrend der Wiederaufnahme: nichts von A in B",
                { zahlA, zahlB, status: Object.keys(zustand.status), offen: zustand.statusOffen, gemerkt }]);

  zustand.planung = A;
  const pA2 = statusWiederaufnehmen(A);
  const freigabeA2 = freigabe;
  zustand.planung = B;
  const pB2 = statusWiederaufnehmen(B);
  const freigabeB2 = freigabe;
  gespeichertStand = null; fremdStand = true; freigabeA2();
  const zahlA2 = await pA2;
  fremdStand = false; freigabeB2();
  const zahlB2 = await pB2;
  ausgabe.push(["Fremder Stand fuer A nach dem Wechsel zu B: B bleibt merkbar, keine Warnung",
                { zahlA: zahlA2, zahlB: zahlB2, speicherFremd: zustand.speicherFremd, warnungen }]);

  zustand.planung = B;
  const pB3 = statusWiederaufnehmen(B);
  fremdStand = true; freigabe();
  const zahlB3 = await pB3;
  fremdStand = false;
  ausgabe.push(["Fremder Stand der eigenen Planung: gesperrt und gemeldet",
                { zahl: zahlB3, speicherFremd: zustand.speicherFremd, warnungen }]);

  // Die Attrappe `statusMerken` schreibt nie: Das Zurückschreiben scheitert, `gespeichertMarke` bleibt -1.
  zustand.planung = A;
  const pA5 = statusWiederaufnehmen(A);
  gespeichertStand = gespeichertA; freigabe();
  const zahlA5 = await pA5;
  const gemerktGilt = sitzungGemerkt();
  zustand.statusMarke += 1;
  const nachAenderung = sitzungGemerkt();
  ausgabe.push(["Zurückschreiben der Wiederaufnahme gescheitert: gemerkt, bis sich etwas ändert",
                { zahl: zahlA5, offen: zustand.statusOffen, gemerktGilt, nachAenderung }]);

  zustand.planung = A;
  const pA6 = statusWiederaufnehmen(A);
  zustand.statusMarke += 1;
  gespeichertStand = gespeichertA; freigabe();
  const zahlA6 = await pA6;
  ausgabe.push(["Änderung während der Wiederaufnahme, Zurückschreiben gescheitert: nicht gemerkt",
                { zahl: zahlA6, gemerktGilt: sitzungGemerkt() }]);

  zustand.planung = A;
  const pA7 = statusWiederaufnehmen(A);
  const waehrend = zustand.wiederaufnahmeVon === A;
  gespeichertStand = gespeichertA; freigabe();
  await pA7;
  ausgabe.push(["Schranke „Wiederaufnahme liest“: steht beim Lesen, fällt danach",
                { waehrend, danach: zustand.wiederaufnahmeVon === null }]);

  zustand.planung = A;
  const pA8 = statusWiederaufnehmen(A);
  const freigabeA8 = freigabe;
  zustand.planung = B;
  const pB8 = statusWiederaufnehmen(B);
  const freigabeB8 = freigabe;
  gespeichertStand = null; freigabeA8(); await pA8;
  const nachA = zustand.wiederaufnahmeVon === B;
  freigabeB8(); await pB8;
  ausgabe.push(["Überholte Wiederaufnahme räumt die Schranke der neuen nicht ab",
                { nachA, nachB: zustand.wiederaufnahmeVon === null }]);

  // Wie `statusSetzen` während des Lesens: Marke weiter, offen; sein `statusMerken` war gesperrt.
  zustand.planung = B;
  const pB9 = statusWiederaufnehmen(B);
  zustand.statusMarke += 1; zustand.statusOffen = true;
  const gemerktVorher9 = gemerkt, gesperrtVorher9 = gesperrt;
  gespeichertStand = null; freigabe();
  await pB9;
  // „offen“ setzte hier die Probe selbst (wie `statusSetzen`); der Fall prüft, dass dieser Weg es nicht zurücknimmt.
  ausgabe.push(["Änderung während des Lesens, nichts gespeichert: offen und danach gemerkt",
                { offen: zustand.statusOffen, gemerktDanach: gemerkt - gemerktVorher9,
                  gesperrtDanach: gesperrt - gesperrtVorher9 }]);

  zustand.planung = B;
  const pB10 = statusWiederaufnehmen(B);
  zustand.statusMarke += 1; zustand.statusOffen = true;
  const gemerktVorher10 = gemerkt, gesperrtVorher10 = gesperrt;
  gespeichertStand = { eintraege: {} }; freigabe();
  await pB10;
  ausgabe.push(["Änderung während des Lesens, leerer gespeicherter Stand: offen und danach gemerkt",
                { offen: zustand.statusOffen, gemerktDanach: gemerkt - gemerktVorher10,
                  gesperrtDanach: gesperrt - gesperrtVorher10 }]);
  // R97-W1-01 (E1278): Das Öffnen einer Planung gibt die einmalige Meldung über der Grenze wieder frei.
  zustand.planung = A; zustand.zuGrossDatei = { name: "x" }; zustand.zuGrossMarke = zustand.statusMarke;
  const pA11 = statusWiederaufnehmen(A);
  gespeichertStand = null; freigabe(); await pA11;
  ausgabe.push(["Öffnen einer Planung setzt die einmalige Meldung über der Grenze zurück (E1278)",
                { datei: zustand.zuGrossDatei === null, marke: zustand.zuGrossMarke === null }]);
  print(JSON.stringify(ausgabe));
})();
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0:
        print("jsc meldet einen Fehler (Wiederaufnahme):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict((name, werte) for name, werte in json.loads(lauf.stdout.strip().splitlines()[-1]))
    fehler = 0
    for name, erwartet in WIEDERAUFNAHMEFAELLE:
        ist = ergebnisse.get(name, {})
        abweichend = [f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}"
                      for feld, soll in erwartet.items() if ist.get(feld) != soll]
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG Wiederaufnahme, {name}: " + "; ".join(abweichend))
        else:
            print(f"  stimmt    Wiederaufnahme, {name}")
    return fehler


# Öffnen einer Datei (v93, R92-01, E1072, E1081): Zwei Öffnungen dürfen sich überlappen — Ablegen und Dateiwahl rufen
# `dateiLesen` ohne Abstimmung. Eine verschlüsselte Planung kommt nie ohne ihren Schlüssel an; eine Öffnung, die älter
# ist als eine schon übernommene, übernimmt nichts, meldet nichts und fragt nicht mehr nach der Passphrase; eine jüngere,
# die scheitert, entwertet eine ältere nicht. Entsiegelung, Passphrase-Blatt und Lesen sind angehalten und werden von
# Hand freigegeben.
DATEIOEFFNENFAELLE = [
    ("Allein: die verschlüsselte Planung mit ihrem Schlüssel",
     {"uebernommen": ["C:k"], "meldungen": 0, "tresorAmEnde": "k", "rueckfragen": 0}),
    ("Überholt von Klartext: die ältere übernimmt nicht",
     {"uebernommen": ["B:klar"], "meldungen": 0, "tresorAmEnde": "klar"}),
    ("Zwei verschlüsselte, die spätere zuerst fertig: nur die spätere",
     {"uebernommen": ["C2:k"], "meldungen": 0, "tresorAmEnde": "k"}),
    ("Ältere scheitert nach einer jüngeren: keine Meldung",
     {"uebernommen": ["B:klar"], "meldungen": 0, "tresorAmEnde": "klar"}),
    ("Ältere übernimmt während des Entsiegelns: die jüngere kommt mit ihrem Schlüssel",
     {"uebernommen": ["B:klar", "C:k"], "meldungen": 0, "tresorAmEnde": "k"}),
    ("Mit Passphrase: die Planung mit dem neuen Schlüssel",
     {"uebernommen": ["C:m"], "meldungen": 0, "tresorAmEnde": "m", "rueckfragen": 1}),
    # R97-01 (BJ1-01): Dieselbe Kennung in anderer Hülle wird erfragt, und die Sitzung wechselt auf den neuen Tresor —
    # `dateiLesen` vergleicht die Objekte, nicht die Kennung.
    ("Gleiche Kennung, andere Hülle: gefragt, übernommen mit dem neuen Tresor",
     {"uebernommen": ["C:k"], "meldungen": 0, "tresorAmEnde": "k", "rueckfragen": 1, "huelleAmEnde": "neu"}),
    # R98-W1-07: Wird das Blatt geschlossen, kommt nichts aus dem Kopf in die Sitzung.
    ("Gleiche Kennung, andere Hülle, Blatt geschlossen: Meldung, Sitzung und Hülle bleiben",
     {"uebernommen": [], "meldungen": 1, "tresorAmEnde": "k", "huelleAmEnde": "w"}),
    ("Jüngere scheitert, ältere danach fertig: die ältere übernimmt",
     {"uebernommen": ["A:k"], "meldungen": 1, "tresorAmEnde": "k"}),
    ("Jüngere am offenen Passphrase-Blatt abgewiesen: die ältere übernimmt danach",
     {"uebernommen": ["A:m"], "meldungen": 1, "tresorAmEnde": "m", "rueckfragen": 2}),
    ("Überholt vor der Passphrase: keine Rückfrage mehr",
     {"uebernommen": ["B:klar"], "meldungen": 0, "tresorAmEnde": "klar", "rueckfragen": 0, "aelterFertig": True}),
    ("Ältere übernimmt bei offenem Blatt einer jüngeren: das Blatt bleibt, die jüngere übernimmt danach",
     {"uebernommen": ["A:klar", "B:m"], "meldungen": 0, "tresorAmEnde": "m", "rueckfragen": 1}),
    ("Übernehmen wirft: die Meldung kommt",
     {"uebernommen": [], "meldungen": 1}),
    # Drei Öffnungen (H3-01): Die jüngste wird am Blatt der mittleren abgewiesen — das Blatt gehört weiter der mittleren.
    ("Drei Öffnungen, die jüngste am Blatt der mittleren abgewiesen: das Blatt bleibt, die mittlere übernimmt danach",
     {"uebernommen": ["A:klar", "B:m"], "meldungen": 1, "tresorAmEnde": "m", "rueckfragen": 2}),
    # Das Abschließen der Sitzung wartet (v94, E1090): Übernimmt derweil eine jüngere, gilt die ältere danach nicht mehr.
    ("Ältere wartet beim Abschließen der Sitzung, jüngere übernimmt derweil: die ältere übernimmt nicht",
     {"uebernommen": ["B:klar"], "meldungen": 0, "tresorAmEnde": "klar"}),
    # Ließ sich der Stand der bisherigen Planung nicht merken, wird nicht gewechselt (v94, R-BF2-04, E1095).
    # Mit verschlüsselter B unter fremdem Schlüssel (R-BF2-12): Abgewiesen wird vor der Hochwassermarke und vor dem
    # Tausch des Schlüssels — A bleibt mit seinem Schlüssel offen, eine ältere Öffnung bleibt gültig (E1081).
    ("Merken beim Abschließen gescheitert: die Öffnung wird abgewiesen, mit Meldung",
     {"uebernommen": [], "meldungen": 1, "tresorAmEnde": "k", "rueckfragen": 1, "hochwasserUnveraendert": True,
      "gemerktMit": ["k"],
      # Die Meldung im ganzen Wortlaut (W5b-22; seit 2.9.7, E1703).
      "text": "Die letzten Änderungen in „vorher“ konnten auf diesem Gerät nicht zwischengespeichert werden. Bitte "
              "erst über die Diskette sichern und dann die Datei erneut öffnen."}),
    # W1-06 (BF5): Abgeschlossen wird unter dem Schlüssel der bisherigen Planung, erst danach wechselt er (E1090).
    ("Abschließen unter dem bisherigen Schlüssel, übernommen mit dem neuen",
     {"uebernommen": ["B:m"], "meldungen": 0, "tresorAmEnde": "m", "rueckfragen": 1, "gemerktMit": ["k"]}),
    # W1-03 (BF5): Übernimmt eine ältere Öffnung, während die jüngere beim Abschließen wartet, schließt die jüngere
    # auch deren Sitzung ab — sonst wiese `sitzungGemerkt` sie ab, weil das Merken der älteren noch läuft.
    ("Jüngere wartet beim Abschließen, ältere übernimmt derweil: die jüngere schließt auch deren Sitzung ab",
     {"uebernommen": ["mitStand:klar", "B:klar"], "meldungen": 0, "tresorAmEnde": "klar"}),
    # R94-02 (v95, E1114): In jeder Wartezeit des Abschließens kommt Neues ins Blatt. Nach `SITZUNG_RUNDEN` Runden ohne
    # Ruhe wird nicht gewechselt, eine Meldung sagt es, und ein letzter Abschluss ohne Warten nimmt das zuletzt Getippte
    # in die Sitzung.
    ("Abschließen kommt nicht zur Ruhe: kein Wechsel, Meldung, das Getippte in der Sitzung",
     {"uebernommen": [], "meldungen": 1, "getipptInSitzung": True, "meldungUnruhig": True, "wortlaut": True,
      "tresorAmEnde": "k", "hochwasserUnveraendert": True, "gemerktMit": ["k"], "wartezeiten": 10}),
    # E1141 (zu R-BG3-01): Bringt nur die letzte Wartezeit nichts Neues mehr, ist die Sitzung zur Ruhe gekommen — der
    # Wechsel geht durch, ohne Meldung.
    ("Erst die zehnte Wartezeit bringt nichts Neues: Wechsel ohne Meldung",
     {"uebernommen": ["B:klar"], "meldungen": 0, "wartezeiten": 10}),
]


def huellenteile(skript: str) -> str:
    """`huelleGleich` samt Helfern und Hinweis (R97-01, E1311) — aus der Datei; vor 2.9.2 gibt es sie nicht, dann gilt
    wie damals jede Hülle als gleich."""
    teile = ""
    notfalls = {"TRESOR_WICKLUNGEN_KOPIE": 'const TRESOR_WICKLUNGEN_KOPIE = new Set(["passphrase", "wiederherstellung"]);',
                "PASSPHRASE_GEAENDERT": 'const PASSPHRASE_GEAENDERT = "";'}
    for name, ersatz in notfalls.items():
        try:
            teile += pruefhilfen.konstante(skript, name) + "\n"
        except SystemExit:
            teile += ersatz + "\n"
    for name in ("textwert", "datentext", "huelleGleich"):
        try:
            teile += pruefhilfen.funktion(skript, name) + "\n"
        except (SystemExit, ValueError, KeyError):
            if name == "huelleGleich":
                teile += "function huelleGleich() { return true; }\n"
    return teile


# Die Hülle der Sitzung (R97-01, E1311): Nach „Passphrase ändern“ am Mac trägt die neue Kopie dieselbe Kennung, aber
# andere Wicklungen. Die Sitzung gilt nur bei gleicher Kennung und gleicher Hülle; sonst wird gefragt, mit dem Hinweis
# im Blatt (Wortlaut E1317). Ohne Kryptografie: Öffnen und Frage sind Attrappen, die Wicklungen Platzhalter mit Marke.
HUELLENFAELLE = [
    ("A: andere Hülle, gleiche Kennung", {"gefragt": 1, "dasselbe": False, "traegt": "passphrase:neu",
                                         "sitzungBleibt": True,
                                         "hinweis": "Diese Kopie ist anders versiegelt als die zuvor geöffnete — "
                                                    "vermutlich wurde am Mac die Passphrase geändert. Bitte mit der "
                                                    "Passphrase entsperren, mit der diese Kopie versiegelt wurde."}),
    ("B: gleiche Hülle", {"gefragt": 0, "dasselbe": True, "traegt": "passphrase:alt"}),
    ("B′: gleiche Hülle, andere Reihenfolge der Einträge und Felder", {"gefragt": 0, "dasselbe": True}),
    ("B″: eine fremde Art im Kopf zählt nicht", {"gefragt": 0, "dasselbe": True}),
    ("C: keine Sitzung", {"gefragt": 1, "dasselbe": False, "hinweis": ""}),
    ("D: andere Kennung", {"gefragt": 1, "dasselbe": False, "hinweis": ""}),
    ("E: andere Hülle, aber überholt", {"gefragt": 0, "null": True, "sitzungBleibt": True}),
    ("F: verschachtelte Felder in anderer Reihenfolge — gleiche Hülle", {"gefragt": 0, "dasselbe": True}),
    ("G: eine tragbare Wicklung mehr — andere Hülle", {"gefragt": 1, "dasselbe": False}),
    ("G′: eine tragbare Wicklung weniger — andere Hülle", {"gefragt": 1, "dasselbe": False}),
    ("H: ein verschachtelter Wert anders — andere Hülle", {"gefragt": 1, "dasselbe": False}),
]


def huellenFaelleLaufen(skript: str) -> int:
    """Lässt die echte `behaelterMitFreigabeOeffnen` über HUELLENFAELLE laufen; Zahl der Abweichungen."""
    probe = pruefhilfen.funktion(skript, "behaelterMitFreigabeOeffnen") + "\n" + huellenteile(skript) + """
class Planungsfehler extends Error {}
let gefragt = 0, hinweisAmBlatt = null;
function tresorMoeglich() { return true; }
async function behaelterOeffnen() { return ""; }
async function passphraseErfragen(kopf, dateiname, hinweis) {
  gefragt += 1; hinweisAmBlatt = hinweis === undefined ? "" : hinweis;
  return { schluessel: null, kennung: kopf.kennung, wicklungen: kopf.wicklungen.slice() };
}
const zustand = { tresor: null, passphraseOffen: false, passphraseGilt: null };
const P = (marke) => ({ art: "passphrase", runden: 100000, salz: marke, wicklung: "w-" + marke });
const W = { art: "wiederherstellung", salz: "r", wicklung: "w-r" };
const marken = (t) => t.wicklungen.filter((w) => w.art === "passphrase").map((w) => "passphrase:" + w.salz).join(",");
const ausgabe = [];
async function fall(name, sitzung, kopf, gilt = () => true) {
  gefragt = 0; hinweisAmBlatt = null; zustand.tresor = sitzung;
  const vorher = sitzung ? JSON.stringify(sitzung.wicklungen) : "";
  const r = await behaelterMitFreigabeOeffnen(kopf, "Kopie.json", gilt);
  const werte = { gefragt, null: r === null,
                  sitzungBleibt: sitzung ? JSON.stringify(sitzung.wicklungen) === vorher : true };
  if (r) { werte.dasselbe = r.tresor === sitzung; werte.traegt = marken(r.tresor); }
  if (hinweisAmBlatt !== null) werte.hinweis = hinweisAmBlatt;
  ausgabe.push([name, werte]);
}
(async () => {
  const K = "ab".repeat(16);
  await fall("A: andere Hülle, gleiche Kennung", { kennung: K, wicklungen: [P("alt"), W] }, { kennung: K, wicklungen: [P("neu"), W] });
  await fall("B: gleiche Hülle", { kennung: K, wicklungen: [P("alt"), W] }, { kennung: K, wicklungen: [P("alt"), W] });
  const umgestellt = { wicklung: "w-alt", salz: "alt", art: "passphrase", runden: 100000 };
  await fall("B′: gleiche Hülle, andere Reihenfolge der Einträge und Felder",
             { kennung: K, wicklungen: [P("alt"), W] }, { kennung: K, wicklungen: [W, umgestellt] });
  await fall("B″: eine fremde Art im Kopf zählt nicht",
             { kennung: K, wicklungen: [P("alt"), W] }, { kennung: K, wicklungen: [P("alt"), W, { art: "passkey", kennung: "p-1" }] });
  await fall("C: keine Sitzung", null, { kennung: K, wicklungen: [P("neu"), W] });
  await fall("D: andere Kennung", { kennung: K, wicklungen: [P("alt"), W] }, { kennung: "cd".repeat(16), wicklungen: [P("neu"), W] });
  await fall("E: andere Hülle, aber überholt", { kennung: K, wicklungen: [P("alt"), W] }, { kennung: K, wicklungen: [P("neu"), W] },
             () => false);
  const geschachtelt = { art: "passphrase", salz: "alt", kdf: { name: "PBKDF2", runden: 100000 } };
  const umgestellt2 = { kdf: { runden: 100000, name: "PBKDF2" }, salz: "alt", art: "passphrase" };
  await fall("F: verschachtelte Felder in anderer Reihenfolge — gleiche Hülle",
             { kennung: K, wicklungen: [geschachtelt, W] }, { kennung: K, wicklungen: [W, umgestellt2] });
  await fall("G: eine tragbare Wicklung mehr — andere Hülle",
             { kennung: K, wicklungen: [P("alt"), W] }, { kennung: K, wicklungen: [P("alt"), W, P("zwei")] });
  await fall("G′: eine tragbare Wicklung weniger — andere Hülle",
             { kennung: K, wicklungen: [P("alt"), W] }, { kennung: K, wicklungen: [P("alt")] });
  await fall("H: ein verschachtelter Wert anders — andere Hülle",
             { kennung: K, wicklungen: [geschachtelt, W] },
             { kennung: K, wicklungen: [{ art: "passphrase", salz: "alt", kdf: { name: "PBKDF2", runden: 200000 } }, W] });
  print(JSON.stringify(ausgabe));
})().catch((f) => print(JSON.stringify([["Ausnahme", { fehler: String(f) }]])));
"""
    return faelleAuswerten(probe, HUELLENFAELLE, "Hülle")  # R98-W1-06: mit der Schranke für leere Ausgabe


# Das Passphrase-Blatt mit dem Hinweis zur anderen Hülle (R97-01, E1321; R98-W1-01, -02): Die echte `passphraseErfragen`
# an Attrappen des DOM. Der Hinweis steht beim Öffnen und bleibt nach einem Fehlversuch; im Modus
# Wiederherstellungsschlüssel entfällt er, zurück bei der Passphrase steht er wieder (RR98-W1-01). Beide Felder nennen
# ihn über `aria-describedby`.
T_HINWEIS_BLATT = "Diese Kopie ist anders versiegelt als die zuvor geöffnete — vermutlich wurde am Mac die Passphrase geändert. Bitte mit der Passphrase entsperren, mit der diese Kopie versiegelt wurde."
BLATTFAELLE = [
    ("P1: mit Hinweis — er steht beim Öffnen im Blatt", {"text": T_HINWEIS_BLATT}),
    ("P2: mit Hinweis — nach einem Fehlversuch Grund und Hinweis", {"text": "Die Passphrase passt nicht. " + T_HINWEIS_BLATT,
                                                                    "waehrend": T_HINWEIS_BLATT}),
    # RR98-W1-01: Der Hinweis gilt der Passphrase — im Modus Wiederherstellungsschlüssel entfällt er.
    ("P3: mit Hinweis — nach dem Umschalten zum Wiederherstellungsschlüssel ohne ihn", {"text": ""}),
    ("P3″: mit Hinweis — ein Fehlversuch mit dem Wiederherstellungsschlüssel nennt nur den Grund",
     {"text": "Der Schlüssel passt nicht."}),
    ("P3′: mit Hinweis — zurück zur Passphrase ist er wieder da", {"text": T_HINWEIS_BLATT}),
    ("P4: ohne Hinweis — leer, nach einem Fehlversuch nur der Grund", {"offen": "", "fehlversuch": "Die Passphrase passt nicht."}),
    ("P5: beide Felder nennen ihn (aria-describedby)", {"felder": 2}),
]


def blattFaelleLaufen(skript: str, html: str) -> int:
    """Lässt die echte `passphraseErfragen` über BLATTFAELLE laufen; Zahl der Abweichungen."""
    try:
        teile = pruefhilfen.funktion(skript, "passphraseErfragen") + "\n"
        # Seit 2.9.8 bereinigt das Blatt den Dateinamen selbst (C104-01).
        teile += pruefhilfen.konstante(skript, "STEUERZEICHEN") + "\n" + pruefhilfen.funktion(skript, "ohneSteuerzeichen") + "\n"
    except (SystemExit, ValueError, KeyError):
        teile = "async function passphraseErfragen() { return null; }\n"
    # Je Feld: das Attribut im eigenen <input>-Tag (RR98-W1-04).
    felder = 0
    if 'id="passphrase-fehler"' in html:
        for feld in ("passphrase-feld", "wiederherstellung-feld"):
            tag = re.search(r'<input[^>]*id="' + feld + r'"[^>]*>', html)
            if tag and 'aria-describedby="passphrase-fehler"' in tag.group(0):
                felder += 1
    probe = teile + f"const FELDER = {felder};\nconst HINWEIS = {json.dumps(T_HINWEIS_BLATT)};\n" + """
class Planungsfehler extends Error {}
const zustand = { passphraseOffen: false };
const hoerer = {};
function element(id) {
  return { id, value: "", textContent: "", hidden: false, open: false, focus() {},
           close() { this.open = false; (hoerer[id + ":close"] || (() => {}))(); },
           addEventListener(art, f) { hoerer[id + ":" + art] = f; }, removeEventListener(art) { delete hoerer[id + ":" + art]; } };
}
const elemente = {};
var document = { getElementById(id) { if (!elemente[id]) elemente[id] = element(id); return elemente[id]; } };
function blattOeffnen(id) { document.getElementById(id).open = true; }
let waehrend = null;
async function datenschluesselMitPassphrase() {
  waehrend = document.getElementById("passphrase-fehler").textContent;
  throw new Planungsfehler("Die Passphrase passt nicht.");
}
async function datenschluesselMitWiederherstellung() { throw new Planungsfehler("Der Schlüssel passt nicht."); }
async function tresorAnlegen() { return {}; }
const text = () => document.getElementById("passphrase-fehler").textContent;
async function absenden() { await hoerer["passphrase-formular:submit"]({ preventDefault() {} }); }
function schliessen() { document.getElementById("blatt-passphrase").close(); }
const ausgabe = [];
(async () => {
  let p = passphraseErfragen({ kennung: "k" }, "Kopie.json", HINWEIS); p.catch(() => {});
  ausgabe.push(["P1: mit Hinweis — er steht beim Öffnen im Blatt", { text: text() }]);
  await absenden();
  ausgabe.push(["P2: mit Hinweis — nach einem Fehlversuch Grund und Hinweis", { text: text(), waehrend }]);
  hoerer["passphrase-umschalter:click"]();
  ausgabe.push(["P3: mit Hinweis — nach dem Umschalten zum Wiederherstellungsschlüssel ohne ihn", { text: text() }]);
  await absenden();
  ausgabe.push(["P3″: mit Hinweis — ein Fehlversuch mit dem Wiederherstellungsschlüssel nennt nur den Grund",
                { text: text() }]);
  hoerer["passphrase-umschalter:click"]();
  ausgabe.push(["P3′: mit Hinweis — zurück zur Passphrase ist er wieder da", { text: text() }]);
  schliessen(); await p.catch(() => {});
  p = passphraseErfragen({ kennung: "k" }, "Kopie.json"); p.catch(() => {});
  const offen = text();
  await absenden();
  ausgabe.push(["P4: ohne Hinweis — leer, nach einem Fehlversuch nur der Grund", { offen, fehlversuch: text() }]);
  schliessen(); await p.catch(() => {});
  ausgabe.push(["P5: beide Felder nennen ihn (aria-describedby)", { felder: FELDER }]);
  print(JSON.stringify(ausgabe));
})().catch((f) => print(JSON.stringify([["Ausnahme", { fehler: String(f) }]])));
"""
    return faelleAuswerten(probe, BLATTFAELLE, "Blatt")


def wortlaut(skript: str, name: str) -> str:
    """Eine Konstante aus der Datei; vor 2.9.2 gibt es sie nicht, dann ein leerer Text."""
    try:
        return pruefhilfen.konstante(skript, name) + "\n"
    except SystemExit:
        return f'const {name} = "";\n'


# Der Wechsel des Schutzes im Gerätespeicher (R97-04, R97-E1, E1309): Ein Stand, der zu einem anderen Schutz gehört, wird
# beim Öffnen einmal benannt und nicht umgeschrieben. Echte `statusAusSpeicher`, `statusstandOeffnen` und
# `statusWiederaufnehmen`; Speicher, Kopf und Entsiegeln als Attrappen ohne Kryptografie.
T_VERSCHL = 'Auf diesem Gerät lag ein unverschlüsselter Stand zu dieser Planung. Beim Wechsel zu einer verschlüsselten Planung gehen Haken und Kommentare, die noch nicht übertragen waren, einmalig verloren.'
T_UNVERSCHL = 'Auf diesem Gerät lag ein verschlüsselter Stand zu dieser Planung. Beim Wechsel zu einer unverschlüsselten Planung gehen Haken und Kommentare, die noch nicht übertragen waren, einmalig verloren.'
T_ANDERER = 'Auf diesem Gerät lag ein Stand zu dieser Planung, der mit einem anderen Schlüssel versiegelt ist, weil der Schlüssel am Mac erneuert wurde. Haken und Kommentare, die noch nicht übertragen waren, gehen dabei einmalig verloren.'
WECHSELFAELLE = [
    ("W1: Klartext-Stand, Planung verschlüsselt", {"zahl": 0, "warnungen": 1, "text": T_VERSCHL, "liegt": False}),
    # R98-W1-03: Ein leerer Klartext-Stand geht ohne Verlust — entfernt, ohne Hinweis.
    ("W1′: leerer Klartext-Stand, Planung verschlüsselt — entfernt, kein Hinweis", {"zahl": 0, "warnungen": 0,
                                                                                    "liegt": False}),
    ("W2: verschlüsselter Stand, Planung unverschlüsselt", {"zahl": 0, "warnungen": 1, "text": T_UNVERSCHL, "liegt": True,
                                                            "unveraendert": True, "gemerkt": 0}),
    ("W3: Stand unter anderem Schlüssel", {"zahl": 0, "warnungen": 1, "text": T_ANDERER, "liegt": True,
                                           "unveraendert": True, "gemerkt": 0}),
    ("W4: Klartext-Stand, Planung unverschlüsselt — aufgenommen, kein Hinweis", {"zahl": 1, "warnungen": 0}),
    ("W5: verschlüsselter Stand, gleicher Schlüssel — aufgenommen, kein Hinweis", {"zahl": 1, "warnungen": 0}),
    ("W6: kein Stand — kein Hinweis", {"zahl": 0, "warnungen": 0}),
    ("W7: beschädigter Stand — kein Hinweis zum Wechsel", {"zahl": 0, "warnungen": 0}),
    ("W8: kaputter Behälter bei verschlüsselter Planung — kein Hinweis", {"zahl": 0, "warnungen": 0, "unveraendert": True}),
    ("W9: überholt, ehe der Stand gelesen war — kein Hinweis für die alte", {"zahl": 0, "warnungen": 0}),
]


def wechselFaelleLaufen(skript: str) -> int:
    """Lässt `statusWiederaufnehmen` mit der echten `statusAusSpeicher` über WECHSELFAELLE laufen; Zahl der Abweichungen."""
    teile = ""
    for name in ("STATUS_SCHLUESSEL", "STATUS_TYP", "STATUS_VERSION"):
        teile += pruefhilfen.konstante(skript, name) + "\n"
    for name in ("STATUS_WECHSEL_VERSCHLUESSELT", "STATUS_WECHSEL_UNVERSCHLUESSELT", "STATUS_ANDERER_SCHLUESSEL"):
        teile += wortlaut(skript, name)
    for name in ("statusSchluessel", "statusAusSpeicher", "statusstandOeffnen", "statusstandLesen", "statusstandDeuten",
                 "statusFassungGilt", "statusWiederaufnehmen"):
        teile += pruefhilfen.funktion(skript, name) + "\n"
    teile += fremdteile(skript)
    probe = teile + """
class Planungsfehler extends Error {}
class Statusfremd extends Planungsfehler {}
const speicher = new Map();
var window = { localStorage: { getItem: (k) => (speicher.has(k) ? speicher.get(k) : null),
                                setItem: (k, v) => { speicher.set(k, String(v)); },
                                removeItem: (k) => { speicher.delete(k); } } };
let warnungen = [];
function melden(text, warnung) { if (warnung) warnungen.push(String(text)); }
let gemerkt = 0;
function statusMerken() { gemerkt += 1; }
function kommentarKuerzen(t) { return typeof t === "string" ? t : ""; }
function textwert(v) { return typeof v === "string" ? v : ""; }
function zeitstempelBrauchbar(s) { return /^\\d{4}-\\d{2}-\\d{2}T/.test(s); }
function wahrheit(v) { return v === true; }
function istObjekt(v) { return v !== null && typeof v === "object" && !Array.isArray(v); }
const GEFAEHRLICHE_SCHLUESSEL = new Set(["__proto__", "constructor", "prototype"]);
function istBehaelter(z) { return istObjekt(z) && z.typ === "behaelter"; }
function kopfLesen(z) {
  if (z.kaputt) throw new Planungsfehler("Der Kopf ist beschädigt.");
  return { inhalt: z.inhalt, kennung: z.schluesselkennung, klartext: z.klartext };
}
async function behaelterOeffnen(kopf) { return kopf.klartext; }
const zustand = { status: Object.create(null), ausgang: null, statusOffen: false, statusVerworfen: 0,
                  statusVerworfene: [], merkenVerwehrt: false, kennungGemeldet: false, speicherFremd: false,
                  zieldateiFremdGemeldet: false, statusGesichert: null, statusChiffrat: "",
                  statusChiffratMarke: -1, gespeichertMarke: -1, merkLauf: 0, schreibLauf: 0,
                  schreibtGerade: false, planung: null, statusMarke: 4, wiederaufnahmeVon: null, tresor: null };
function eintrag(id) { return { id, titel: id, erledigt: false, kommentar: "", statusGeaendert: "" }; }
const P = { titel: "P", erstellt: "2026-11-01T08:00:00.000Z", eintraege: [] };
const SCHLUESSEL = statusSchluessel(P);
const STAND = JSON.stringify({ typ: STATUS_TYP, version: STATUS_VERSION,
                               eintraege: { e1: { erledigt: true, kommentar: "Folien fehlen",
                                                  geaendert: "2026-11-18T10:00:00.000Z" } } });
const behaelter = (kennung) => JSON.stringify({ typ: "behaelter", inhalt: "status", schluesselkennung: kennung,
                                                klartext: STAND });
const ausgabe = [];
async function fall(name, tresor, gespeichert, ueberholen = false) {
  speicher.clear(); warnungen = []; gemerkt = 0;
  if (gespeichert !== null) speicher.set(SCHLUESSEL, gespeichert);
  P.eintraege = [eintrag("e1")];
  zustand.tresor = tresor; zustand.planung = P;
  const laeuft = statusWiederaufnehmen(P);
  if (ueberholen) zustand.planung = { titel: "Q", erstellt: "2026-11-02T08:00:00.000Z", eintraege: [] };
  const zahl = await laeuft;
  ausgabe.push([name, { zahl, warnungen: warnungen.length, text: warnungen[0] || "", liegt: speicher.has(SCHLUESSEL),
                        unveraendert: speicher.get(SCHLUESSEL) === gespeichert, gemerkt }]);
}
(async () => {
  const K = { kennung: "k" };
  await fall("W1: Klartext-Stand, Planung verschlüsselt", K, STAND);
  await fall("W1′: leerer Klartext-Stand, Planung verschlüsselt — entfernt, kein Hinweis", K,
             JSON.stringify({ typ: STATUS_TYP, version: STATUS_VERSION, eintraege: {} }));
  await fall("W2: verschlüsselter Stand, Planung unverschlüsselt", null, behaelter("k"));
  await fall("W3: Stand unter anderem Schlüssel", K, behaelter("x"));
  await fall("W4: Klartext-Stand, Planung unverschlüsselt — aufgenommen, kein Hinweis", null, STAND);
  await fall("W5: verschlüsselter Stand, gleicher Schlüssel — aufgenommen, kein Hinweis", K, behaelter("k"));
  await fall("W6: kein Stand — kein Hinweis", K, null);
  await fall("W7: beschädigter Stand — kein Hinweis zum Wechsel", K, "kein JSON");
  await fall("W8: kaputter Behälter bei verschlüsselter Planung — kein Hinweis", K,
             JSON.stringify({ typ: "behaelter", kaputt: true }));
  await fall("W9: überholt, ehe der Stand gelesen war — kein Hinweis für die alte", null, behaelter("k"), true);
  print(JSON.stringify(ausgabe));
})().catch((f) => print(JSON.stringify([["Ausnahme", { fehler: String(f) }]])));
"""
    return faelleAuswerten(probe, WECHSELFAELLE, "Wechsel")


# Die Sperre je Planung (R97-05, E1310): Ein zweiter Tab mit derselben Planung findet sie besetzt und sagt es einmal. Web
# Locks als Attrappe: Was „fremd“ eingetragen ist, hält ein anderer Tab.
T_TAB = 'Diese Planung ist bereits in einem anderen Tab geöffnet. Bitte diesen Tab schließen und zum anderen Tab zurückkehren, um einen Datenverlust zu vermeiden.'
SPERRFAELLE = [
    ("S1: dieselbe Planung in einem anderen Tab — Hinweis", {"hinweise": 1, "text": T_TAB, "haeltA": False}),
    ("S2: eine andere Planung in einem anderen Tab — kein Hinweis", {"hinweise": 0, "haeltA": True}),
    ("S3: Wechsel der Planung im eigenen Tab — die alte frei, die neue gehalten", {"hinweise": 0, "haeltA": False,
                                                                                   "haeltB": True}),
    ("S4: dieselbe Planung im eigenen Tab noch einmal — gehalten, kein Hinweis", {"hinweise": 0, "haeltA": True}),
    ("S5: ohne Web Locks — nichts", {"hinweise": 0, "fehler": ""}),
    ("S6: überholt, ehe die Antwort kam — kein Hinweis für die alte", {"hinweise": 0, "haeltB": True}),
    ("S7: dieselbe Planung als neues Objekt, ehe die Antwort kam — der Hinweis kommt", {"hinweise": 1, "text": T_TAB}),
    ("S8: der andere Tab gibt frei — dieser Tab hält die Planung danach", {"hinweise": 1, "haeltA": True}),
    ("S9: die besetzte Planung noch einmal geöffnet — der Hinweis kommt wieder", {"hinweise": 2}),
    ("S10: besetzt und wartend, dann eine andere Planung — die alte wird nicht gehalten", {"hinweise": 1, "haeltA": False,
                                                                                       "haeltB": True}),
    # R98-W1-04: Ein Wurf oder eine Abweisung von Web Locks lässt die Planung öffnen wie bisher.
    ("S11: request wirft — nichts, kein Fehler, danach gehalten", {"hinweise": 0, "fehler": "", "haeltA": True}),
    ("S12: request weist ab — kein Hinweis, kein Fehler, die Abweisung gefangen", {"hinweise": 0, "fehler": "",
                                                                                   "gefangen": True}),
]


def sperrFaelleLaufen(skript: str) -> int:
    """Lässt die echte `planungSperren` über SPERRFAELLE laufen; Zahl der Abweichungen."""
    teile = pruefhilfen.konstante(skript, "STATUS_SCHLUESSEL") + "\n" + pruefhilfen.funktion(skript, "statusSchluessel") + "\n"
    teile += wortlaut(skript, "ZWEITER_TAB")
    try:
        teile += pruefhilfen.konstante(skript, "TAB_SPERRE") + "\n" + pruefhilfen.funktion(skript, "planungSperren") + "\n"
    except SystemExit:
        teile += 'const TAB_SPERRE = { name: "", freigeben: null };\nfunction planungSperren() {}\n'
    probe = teile + """
// Wie Web Locks: Mit `ifAvailable` weist eine besetzte Sperre sofort ab, ohne wartet die Anfrage in der Reihe, bis
// die Sperre frei wird (BJ2-05). `fremd` hält ein anderer Tab; `fremdFreigeben` lässt ihn gehen.
const gehaltenVon = new Map();
const reihe = new Map();
function weiter(name) {
  const naechste = (reihe.get(name) || []).shift();
  if (naechste) naechste();
}
function gewaehren(name, rueckruf) {
  gehaltenVon.set(name, "hier");
  return Promise.resolve(rueckruf({ name })).then(() => { gehaltenVon.delete(name); weiter(name); });
}
function fremdFreigeben(name) { gehaltenVon.delete(name); weiter(name); }
const verwaltung = { request(name, a, b) {
  const [optionen, rueckruf] = typeof a === "function" ? [{}, a] : [a || {}, b];
  return new Promise((fertig, fehler) => {
    Promise.resolve().then(() => {
      if (!gehaltenVon.has(name)) return gewaehren(name, rueckruf).then(fertig, fehler);
      if (optionen.ifAvailable === true) return Promise.resolve(rueckruf(null)).then(fertig, fehler);
      const liste = reihe.get(name) || [];
      liste.push(() => gewaehren(name, rueckruf).then(fertig, fehler));
      reihe.set(name, liste);
      return undefined;
    });
  });
} };
var navigator = { locks: verwaltung };
let hinweise = [];
function melden(text, warnung) { if (warnung) hinweise.push(String(text)); }
const zustand = { planung: null };
const A = { erstellt: "2026-11-01T08:00:00.000Z" };
const A2 = () => ({ erstellt: A.erstellt });  // wie `dateiLesen`: dieselbe Planung, ein neues Objekt
const B = { erstellt: "2026-11-02T08:00:00.000Z" };
const name = (p) => "unterrichtsplanung.tab:" + statusSchluessel(p);
const haelt = (p) => gehaltenVon.get(name(p)) === "hier";
async function ticks() { for (let i = 0; i < 30; i += 1) await null; }
function oeffnen(p) { zustand.planung = p; planungSperren(p); }
function neu() {
  if (TAB_SPERRE.freigeben) TAB_SPERRE.freigeben();
  TAB_SPERRE.name = ""; TAB_SPERRE.freigeben = null; TAB_SPERRE.besetzt = false;
  gehaltenVon.clear(); reihe.clear(); hinweise = []; zustand.planung = null;
  navigator.locks = verwaltung;
}
const ausgabe = [];
(async () => {
  neu(); gehaltenVon.set(name(A), "fremd"); oeffnen(A); await ticks();
  ausgabe.push(["S1: dieselbe Planung in einem anderen Tab — Hinweis", { hinweise: hinweise.length, text: hinweise[0] || "", haeltA: haelt(A) }]);
  neu(); await ticks(); gehaltenVon.set(name(B), "fremd"); oeffnen(A); await ticks();
  ausgabe.push(["S2: eine andere Planung in einem anderen Tab — kein Hinweis", { hinweise: hinweise.length, haeltA: haelt(A) }]);
  neu(); await ticks(); oeffnen(A); await ticks(); oeffnen(B); await ticks();
  ausgabe.push(["S3: Wechsel der Planung im eigenen Tab — die alte frei, die neue gehalten",
                { hinweise: hinweise.length, haeltA: haelt(A), haeltB: haelt(B) }]);
  neu(); await ticks(); oeffnen(A); await ticks(); oeffnen(A2()); await ticks();
  ausgabe.push(["S4: dieselbe Planung im eigenen Tab noch einmal — gehalten, kein Hinweis", { hinweise: hinweise.length, haeltA: haelt(A) }]);
  neu(); await ticks(); navigator.locks = undefined; let fehler = "";
  try { oeffnen(A); await ticks(); } catch (f) { fehler = String(f); }
  ausgabe.push(["S5: ohne Web Locks — nichts", { hinweise: hinweise.length, fehler }]);
  neu(); await ticks(); gehaltenVon.set(name(A), "fremd"); oeffnen(A); oeffnen(B); await ticks();
  ausgabe.push(["S6: überholt, ehe die Antwort kam — kein Hinweis für die alte", { hinweise: hinweise.length, haeltB: haelt(B) }]);
  neu(); await ticks(); gehaltenVon.set(name(A), "fremd"); oeffnen(A); oeffnen(A2()); await ticks();
  ausgabe.push(["S7: dieselbe Planung als neues Objekt, ehe die Antwort kam — der Hinweis kommt",
                { hinweise: hinweise.length, text: hinweise[0] || "" }]);
  neu(); await ticks(); gehaltenVon.set(name(A), "fremd"); oeffnen(A); await ticks(); fremdFreigeben(name(A)); await ticks();
  ausgabe.push(["S8: der andere Tab gibt frei — dieser Tab hält die Planung danach", { hinweise: hinweise.length, haeltA: haelt(A) }]);
  neu(); await ticks(); gehaltenVon.set(name(A), "fremd"); oeffnen(A); await ticks(); oeffnen(A2()); await ticks();
  ausgabe.push(["S9: die besetzte Planung noch einmal geöffnet — der Hinweis kommt wieder", { hinweise: hinweise.length }]);
  neu(); await ticks(); gehaltenVon.set(name(A), "fremd"); oeffnen(A); await ticks(); oeffnen(B); await ticks();
  fremdFreigeben(name(A)); await ticks();
  ausgabe.push(["S10: besetzt und wartend, dann eine andere Planung — die alte wird nicht gehalten",
                { hinweise: hinweise.length, haeltA: haelt(A), haeltB: haelt(B) }]);
  neu(); await ticks(); navigator.locks = { request() { throw new Error("Web Locks nicht verfügbar"); } };
  let wurf = ""; try { oeffnen(A); await ticks(); } catch (f) { wurf = String(f); }
  navigator.locks = verwaltung; oeffnen(A2()); await ticks();
  ausgabe.push(["S11: request wirft — nichts, kein Fehler, danach gehalten", { hinweise: hinweise.length, fehler: wurf,
                                                                               haeltA: haelt(A) }]);
  // Die Abweisung kommt später; ob die Seite sie fängt, sagt das Versprechen selbst (RR98-W1-05).
  let gefangen = false;
  neu(); await ticks(); navigator.locks = { request() {
    const p = Promise.reject(new Error("abgewiesen"));
    const fangen = p.catch.bind(p);
    p.catch = (f) => { gefangen = true; return fangen(f); };
    return p;
  } };
  let abw = ""; try { oeffnen(A); await ticks(); } catch (f) { abw = String(f); }
  ausgabe.push(["S12: request weist ab — kein Hinweis, kein Fehler, die Abweisung gefangen",
                { hinweise: hinweise.length, fehler: abw, gefangen }]);
  print(JSON.stringify(ausgabe));
})().catch((f) => print(JSON.stringify([["Ausnahme", { fehler: String(f) }]])));
"""
    return faelleAuswerten(probe, SPERRFAELLE, "Sperre")


# „Bewegung reduzieren“ beim Sprung zur laufenden Woche (R97-10, E1314).
BEWEGUNGSFAELLE = [
    ("B1: ohne Vorgabe, Knopf und Kürzel — weich", {"verhalten": "smooth"}),
    ("B2: Bewegung reduzieren, Knopf und Kürzel — Sprung", {"verhalten": "auto"}),
    ("B3: beim Öffnen immer Sprung", {"verhalten": "auto"}),
    ("B4: Umschalten während der Sitzung gilt beim nächsten Sprung", {"verhalten": "smooth,auto"}),
    ("B5: ohne matchMedia — weich", {"verhalten": "smooth"}),
]


def bewegungFaelleLaufen(skript: str) -> int:
    """Lässt die echte `zurLaufendenWoche` über BEWEGUNGSFAELLE laufen; Zahl der Abweichungen."""
    probe = pruefhilfen.funktion(skript, "zurLaufendenWoche") + """
let reduziert = false, zuletzt = null;
const abfrage = (q) => ({ matches: reduziert && q === "(prefers-reduced-motion: reduce)" });
var window = { matchMedia: abfrage };
function laufendeWoche() { return 3; }
const teile = { breite: { value: "280" }, "raster-huelle": { scrollTo(o) { zuletzt = o.behavior; } } };
const ausgabe = [];
reduziert = false; zurLaufendenWoche(); ausgabe.push(["B1: ohne Vorgabe, Knopf und Kürzel — weich", { verhalten: zuletzt }]);
reduziert = true; zurLaufendenWoche(); ausgabe.push(["B2: Bewegung reduzieren, Knopf und Kürzel — Sprung", { verhalten: zuletzt }]);
reduziert = false; zurLaufendenWoche(false); ausgabe.push(["B3: beim Öffnen immer Sprung", { verhalten: zuletzt }]);
reduziert = false; zurLaufendenWoche(); const erst = zuletzt; reduziert = true; zurLaufendenWoche();
ausgabe.push(["B4: Umschalten während der Sitzung gilt beim nächsten Sprung", { verhalten: erst + "," + zuletzt }]);
window.matchMedia = undefined; reduziert = true; zurLaufendenWoche(); ausgabe.push(["B5: ohne matchMedia — weich", { verhalten: zuletzt }]);
print(JSON.stringify(ausgabe));
"""
    return faelleAuswerten(probe, BEWEGUNGSFAELLE, "Bewegung")


def funktionOderErsatz(skript: str, name: str, ersatz: str) -> str:
    """Eine Funktion aus der Datei; vor 2.9.3 gibt es sie nicht, dann der Ersatz."""
    try:
        return pruefhilfen.funktion(skript, name) + "\n"
    except (SystemExit, ValueError, KeyError):
        return ersatz + "\n"


def fremdteile(skript: str) -> str:
    """Was `statusAusSpeicher` seit 2.9.3 für einen Behälter aus einer neueren Fassung braucht (F-16)."""
    return (pruefhilfen.konstante(skript, "TRESOR_VERSION") + "\n" + pruefhilfen.funktion(skript, "ganzzahl") + "\n"
            + funktionOderErsatz(skript, "behaelterNeuer", "function behaelterNeuer() { return false; }")
            + wortlaut(skript, "STATUS_FREMD"))


# ── Externe Review vom 25.11.2026 (v99, BK4b) ─────────────────────────────

def zeitstempelformGleich(skript: str) -> int:
    """F-14: Der Leser prüft `statusGeaendert` an `ZEITSTEMPEL_FORM` (im Abschnitt des Lesers); sie muss dieselbe Form
    sein wie `ZEITSTEMPEL_MUSTER` des Abgleichs weiter unten. Zahl der Abweichungen."""
    def literal(name):
        if f"\nconst {name} = " not in skript:
            return None
        return pruefhilfen.konstante(skript, name).split("=", 1)[1].strip().rstrip(";")
    form, muster = literal("ZEITSTEMPEL_FORM"), literal("ZEITSTEMPEL_MUSTER")
    if form is not None and form == muster:
        print("  stimmt    Zeitstempel, Form: ZEITSTEMPEL_FORM wie ZEITSTEMPEL_MUSTER")
        return 0
    print(f"  ABWEICHUNG Zeitstempel, Form: ZEITSTEMPEL_FORM {form!r}, ZEITSTEMPEL_MUSTER {muster!r}")
    return 1


# ── Externe Review vom 25.11.2026 (v99, BK3) ──────────────────────────────

# F-05: `stutzen` und `stutzenMitZeilen` schneiden wie bisher — verglichen mit der Fassung bis 2.9.2 als Bezug —, aber ohne
# einen Ausdruck mit `[…]+$`, der einen langen Leerlauf von jeder Stelle aus neu prüfte. Die Laufzeit ist einmal mit `jsc`
# belegt (80 000 Leerzeichen 2,7 s vorher); hier wird keine Zeit gemessen, nur das Ergebnis und die Form.
STUTZFAELLE = [
    ("ST1: kurze Eingaben — stutzen wie bisher", {"gleich": True}),
    ("ST2: kurze Eingaben — stutzenMitZeilen wie bisher", {"gleich": True}),
    ("ST3: 20 000 Leerzeichen mitten im Text bleiben, die Ränder fallen", {"stutzen": True, "mitZeilen": True}),
    ("ST4: U+FEFF bleibt, U+0085 fällt nur mit Zeilen", {"feff": "﻿a﻿", "nel": "\u0085a\u0085", "nelZeilen": "a"}),
]


def stutzFaelleLaufen(skript: str) -> int:
    """Lässt die echten `stutzen`/`stutzenMitZeilen` über STUTZFAELLE laufen, dazu die Form; Zahl der Abweichungen."""
    teile = pruefhilfen.abschnitt(skript, "const ZEICHEN_LEER", "stutzenMitZeilen")
    form = 0
    if "]+$" in teile:
        print("  ABWEICHUNG Stutzen, Form: ein Ausdruck mit `[…]+$` schneidet noch (F-05)")
        form = 1
    else:
        print("  stimmt    Stutzen, Form: kein Ausdruck mit `[…]+$`")
    probe = teile + r"""
const ALT_LEER = new RegExp("^[" + ZEICHEN_LEER + "]+|[" + ZEICHEN_LEER + "]+$", "g");
const ALT_BEIDE = new RegExp("^[" + ZEICHEN_LEER + ZEICHEN_ZEILE + "]+|[" + ZEICHEN_LEER + ZEICHEN_ZEILE + "]+$", "g");
const altStutzen = (t) => String(t).replace(ALT_LEER, "");
const altMitZeilen = (t) => String(t).replace(ALT_BEIDE, "");
const EINGABEN = ["", "   ", "  a  ", "\t a b \t", " x ", "　y　", "﻿z﻿", "\u0085q\u0085",
                  "\r\n w \r\n", " v ", "a  b", "  ", "😀 😀",
                  " 😀 ", "  k ", "\u000b\u000cm\u000d", 17, null];
const ausgabe = [];
ausgabe.push(["ST1: kurze Eingaben — stutzen wie bisher", { gleich: EINGABEN.every((e) => stutzen(e) === altStutzen(e)) }]);
ausgabe.push(["ST2: kurze Eingaben — stutzenMitZeilen wie bisher",
              { gleich: EINGABEN.every((e) => stutzenMitZeilen(e) === altMitZeilen(e)) }]);
const mitte = "a" + " ".repeat(20000) + "b";
ausgabe.push(["ST3: 20 000 Leerzeichen mitten im Text bleiben, die Ränder fallen",
              { stutzen: stutzen("   " + mitte + "\t ") === mitte, mitZeilen: stutzenMitZeilen("\n " + mitte + " \r\n") === mitte }]);
ausgabe.push(["ST4: U+FEFF bleibt, U+0085 fällt nur mit Zeilen",
              { feff: stutzen("﻿a﻿"), nel: stutzen("\u0085a\u0085"), nelZeilen: stutzenMitZeilen("\u0085a\u0085") }]);
// Nur ASCII ausgeben: Python teilt Zeilen auch an U+0085, U+2028 und U+2029.
print(JSON.stringify(ausgabe).replace(/[\u007f-\uffff]/g, (z) => "\\u" + z.charCodeAt(0).toString(16).padStart(4, "0")));
"""
    return form + faelleAuswerten(probe, STUTZFAELLE, "Stutzen")


# F-15: ⌘S bzw. die Diskette schließt zuerst die offenen Blätter ab (wie der Wechsel der Planung, R93-01) — sonst fehlte
# der Statusdatei, was im Kommentarfeld in den letzten 500 ms getippt wurde. Die echte `statusSpeichern`, Merken und
# Schreiben als Attrappen, die festhalten, was sie sahen.
SICHERNFAELLE = [
    ("SP1: offenes Kommentarfeld — erst abgeschlossen, dann gemerkt und geschrieben",
     {"folge": ["abschluss", "merken:Folien fehlen", "schreiben"]}),
    ("SP2: ohne offenes Blatt — gemerkt und geschrieben wie bisher", {"folge": ["merken:", "schreiben"]}),
    ("SP3: während die Wiederaufnahme liest — nichts abgeschlossen, nichts gemerkt", {"folge": ["melden"]}),
    # Z-BK3-01: Ohne Sichern-Dialog (Safari), verschlüsselt, ohne verbundene Datei ändert der Abschluss den Stand, und der
    # Behälter ist noch nicht versiegelt — die Meldung statt einer Datei ohne die letzte Eingabe; ohne Änderung wie bisher.
    ("SP4: ohne Sichern-Dialog, verschlüsselt, frische Eingabe — abgeschlossen, dann die Meldung, keine Ausgabe",
     {"folge": ["abschluss", "merken:Folien fehlen", "melden"]}),
    ("SP5: ohne Sichern-Dialog, verschlüsselt, ohne offenes Blatt — der fertige Behälter geht hinaus wie bisher",
     {"folge": ["merken:", "ausgabe"]}),
]


def sichernFaelleLaufen(skript: str) -> int:
    """Lässt die echte `statusSpeichern` über SICHERNFAELLE laufen; Zahl der Abweichungen."""
    teile = pruefhilfen.konstante(skript, "sitzungsabschluesse") + "\n" + pruefhilfen.funktion(skript, "statusSpeichern")
    probe = teile + r"""
let folge = [];
const P = { titel: "P" };
const zustand = { planung: P, wiederaufnahmeVon: null, zieldatei: { name: "current_status.json" }, tresor: null,
                  status: Object.create(null), statusChiffratMarke: 0, statusMarke: 0 };
function statusMerken() { folge.push("merken:" + ((zustand.status.e1 && zustand.status.e1.kommentar) || "")); }
function inDateiSchreiben() { folge.push("schreiben"); }
function melden() { folge.push("melden"); }
function statuswahlZeigen() { folge.push("wahl"); }
function zielWaehlen() { folge.push("ziel"); }
function dateiHerausgeben() { folge.push("ausgabe"); }
function statusAlsText() { return ""; }
var window = {};
const ausgabe = [];
function fall(name, offen, liest) {
  folge = []; zustand.status = Object.create(null); sitzungsabschluesse.clear();
  zustand.wiederaufnahmeVon = liest ? P : null;
  if (offen) sitzungsabschluesse.set("blatt-vorhaben", () => {
    folge.push("abschluss"); zustand.status.e1 = { erledigt: false, kommentar: "Folien fehlen" };
  });
  statusSpeichern();
  ausgabe.push([name, { folge }]);
}
fall("SP1: offenes Kommentarfeld — erst abgeschlossen, dann gemerkt und geschrieben", true, false);
fall("SP2: ohne offenes Blatt — gemerkt und geschrieben wie bisher", false, false);
fall("SP3: während die Wiederaufnahme liest — nichts abgeschlossen, nichts gemerkt", true, true);
function fallOhneDialog(name, offen) {
  folge = []; zustand.status = Object.create(null); sitzungsabschluesse.clear();
  zustand.wiederaufnahmeVon = null; zustand.zieldatei = null; zustand.tresor = { kennung: "k" };
  zustand.statusMarke = 3; zustand.statusChiffratMarke = 3;
  // Wie `statusSetzen` bei einer Änderung: Die Marke steigt, der versiegelte Behälter ist damit älter als der Stand.
  if (offen) sitzungsabschluesse.set("blatt-vorhaben", () => {
    folge.push("abschluss"); zustand.status.e1 = { erledigt: false, kommentar: "Folien fehlen" }; zustand.statusMarke += 1;
  });
  statusSpeichern();
  ausgabe.push([name, { folge }]);
}
fallOhneDialog("SP4: ohne Sichern-Dialog, verschlüsselt, frische Eingabe — abgeschlossen, dann die Meldung, keine Ausgabe", true);
fallOhneDialog("SP5: ohne Sichern-Dialog, verschlüsselt, ohne offenes Blatt — der fertige Behälter geht hinaus wie bisher", false);
print(JSON.stringify(ausgabe));
"""
    return faelleAuswerten(probe, SICHERNFAELLE, "Sichern")


# F-16: Ein Behälter aus einer neueren Fassung im Gerätespeicher bleibt unangetastet wie ein Klartext-Stand aus einer neueren
# Fassung — beide mit demselben Satz. Echte `statusAusSpeicher` und `statusWiederaufnehmen`, Kopf ohne Kryptografie.
# Seit 2.9.8 mit dem einen Rat (RS-C6; W4-2, E1870).
T_FREMD = ("Der abgelegte Stand stammt aus einer anderen Fassung der Web App und bleibt unangetastet — "
           "bitte die neueste Web App öffnen.")
FREMDFAELLE = [
    ("N1: Behälter Fassung 2, Planung verschlüsselt — unangetastet, benannt",
     {"fremd": True, "warnungen": 1, "text": T_FREMD, "unveraendert": True, "gemerkt": 0}),
    ("N2: Behälter Fassung 2, Planung unverschlüsselt — unangetastet, benannt",
     {"fremd": True, "warnungen": 1, "text": T_FREMD, "unveraendert": True, "gemerkt": 0}),
    ("N3: Behälter Fassung 1, gleicher Schlüssel — aufgenommen wie bisher", {"fremd": False, "zahl": 1, "warnungen": 0}),
    ("N4: Klartext-Stand aus einer neueren Fassung — wie bisher, derselbe Satz",
     {"fremd": True, "warnungen": 1, "text": T_FREMD, "unveraendert": True}),
]


# C104-01, R3-03, RS-C6 (2.9.8): Wo die Web App einen Text aus einer fremden Datei zeigt — den Dateinamen, den Inhalt im
# Kopf eines Behälters —, entsteht er ohne Steuer- und Richtungszeichen (V7, E1852). Echte `melden`, `statuswahlFuellen`
# und `inhaltZurAnzeige`; das Dokument als kleinste Attrappe. V3 und V6 lesen den Quelltext.
ANZEIGEFAELLE = [
    ("V1 C104-01: `melden` zeigt einen Dateinamen ohne Richtungszeichen",
     {"text": "„Plannosj.json“ wurde nicht verbunden, weil das Schreibrecht fehlt. Die Web App hat nichts geschrieben.",
      "warnend": True, "roh": True}),
    ("V2 C104-01: Das Blatt zur Statusdatei zeigt Untertitel und Absatz ohne Richtungszeichen",
     {"unter": "Plannosj.json",
      "absatz": "Der Browser fragt gleich, ob die Web App Änderungen in „Plannosj.json“ speichern darf."}),
    ("V3 C104-01: Passphrase-Blatt und Info-Blatt („Geöffnete Planung“) bekommen den Dateinamen bereinigt (Quelltext)",
     {"passphrase": True, "uebernehmen": True}),
    ("V4 R3-03: Der fremde Inhalt eines Behälters für die Meldung — ohne Steuerzeichen, auf 40 Zeichen gekürzt",
     {"lang": "geheim" + "x" * 34 + "…", "kurz": "geheimwort", "grenze": "y" * 40}),
    ("V5 R3-03: Beide Meldungen mit fremdem Inhalt nehmen ihn über `inhaltZurAnzeige` (Quelltext)",
     {"planung": True, "status": True, "roh": 0}),
    ("V6 RS-C6: Kein zweiter und dritter Rat mehr im Skript der Seite (Quelltext)",
     {"neuLaden": 0, "kannNicht": 0, "rat": 6, "fremdGleich": True}),
]


def anzeigeFaelleLaufen(skript: str) -> int:
    """Die Fälle zur Anzeige fremder Texte; Zahl der Abweichungen."""
    teile = "\n".join([pruefhilfen.konstante(skript, "STEUERZEICHEN"), pruefhilfen.konstante(skript, "ZEICHENTEILER"),
                       funktionOderErsatz(skript, "inhaltZurAnzeige", "function inhaltZurAnzeige(t) { return t; }")]
                      + [pruefhilfen.funktion(skript, name) for name in
                         ("ohneSteuerzeichen", "aufLaenge", "bau", "melden", "statuswahlFuellen")])
    probe = teile + r"""
const knoten = (tag) => ({ tag, kinder: [], textContent: "", className: "",
                           append(...k) { this.kinder.push(...k); }, replaceChildren(...k) { this.kinder = k; },
                           remove() {}, focus() {} });
const nachId = {};
const document = { createElement: knoten, getElementById: (id) => (nachId[id] = nachId[id] || knoten(id)) };
const window = { setTimeout() {} };
const teile = { melder: knoten("melder") };
const melderEinhaengen = () => {}, ikon = () => knoten("svg"), abschnitt = () => knoten("section"), blattOeffnen = () => {};
const NAME = "Plan\u202Enosj.json";
const ausgabe = [];
melden(`„${NAME}“ wurde nicht verbunden, weil das Schreibrecht fehlt. Die Web App hat nichts geschrieben.`, true);
const kasten = teile.melder.kinder[0];
ausgabe.push(["V1", { text: kasten.kinder[1].textContent, warnend: kasten.className.includes("warnend"),
                      roh: NAME.includes("\u202E") && NAME.length === 14 }]);
statuswahlFuellen(NAME, `Der Browser fragt gleich, ob die Web App Änderungen in „${NAME}“ speichern darf.`,
                  [knoten("button")], "Hinweis");
ausgabe.push(["V2", { unter: nachId["statusdatei-unter"].textContent,
                      absatz: nachId["statusdatei-inhalt"].kinder[0].kinder[0].textContent }]);
ausgabe.push(["V4", { lang: inhaltZurAnzeige("ge\u202Eheim" + "x".repeat(200)), kurz: inhaltZurAnzeige("geheimwort"),
                      grenze: inhaltZurAnzeige("y".repeat(40)) }]);
print(JSON.stringify(ausgabe));
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    letzte = lauf.stdout.strip().splitlines()[-1] if lauf.stdout.strip() else ""
    if lauf.returncode != 0 or not letzte.startswith("["):
        print("jsc meldet einen Fehler (Anzeige fremder Texte):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return len(ANZEIGEFAELLE)
    ergebnisse = dict((name, werte) for name, werte in json.loads(letzte))
    passphrase = pruefhilfen.funktion(skript, "passphraseErfragen")
    uebernehmen = pruefhilfen.funktion(skript, "planungUebernehmen")
    ergebnisse["V3"] = {
        "passphrase": "dateiname = ohneSteuerzeichen(dateiname || \"\");" in passphrase
                      and passphrase.index("dateiname = ohneSteuerzeichen(") < passphrase.index("nutzer.value"),
        "uebernehmen": "zustand.dateiname = ohneSteuerzeichen(dateiname || \"\");" in uebernehmen
                       and uebernehmen.count("zustand.dateiname =") == 1}
    ergebnisse["V5"] = {
        "planung": "mit dem Inhalt „${inhaltZurAnzeige(kopf.inhalt)}“, `\n" in skript.split("keine Planung.")[0][-200:],
        "status": "mit dem Inhalt „${inhaltZurAnzeige(kopf.inhalt)}“, kein Status" in skript,
        "roh": skript.count("„${kopf.inhalt}“")}
    ergebnisse["V6"] = {"neuLaden": skript.count("Seite neu laden"), "kannNicht": skript.count("kann ihn nicht öffnen"),
                        "rat": skript.count("bitte die neueste Web App öffnen."),
                        # Der Satz zum fremden Stand steht zweimal im Skript (Konstante und `statusstandDeuten`): wortgleich.
                        "fremdGleich": T_FREMD in skript and ('"' + T_FREMD.split(" und bleibt")[0] + ' "\n') in skript
                                       and '+ "und bleibt unangetastet — bitte die neueste Web App öffnen.");' in skript}
    fehler = 0
    for name, erwartet in ANZEIGEFAELLE:
        ist = ergebnisse.get(name.split(" ", 1)[0])
        abweichend = (["kein Ergebnis"] if ist is None else
                      [f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}"
                       for feld, soll in erwartet.items() if ist.get(feld) != soll])
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG Anzeige, {name}")
            for zeile in abweichend:
                print(f"              {zeile}")
        else:
            print(f"  stimmt    Anzeige, {name}")
    return fehler


def fremdFaelleLaufen(skript: str) -> int:
    """Lässt `statusWiederaufnehmen` mit der echten `statusAusSpeicher` über FREMDFAELLE laufen; Zahl der Abweichungen."""
    teile = ""
    for name in ("STATUS_SCHLUESSEL", "STATUS_TYP", "STATUS_VERSION"):
        teile += pruefhilfen.konstante(skript, name) + "\n"
    for name in ("STATUS_WECHSEL_VERSCHLUESSELT", "STATUS_WECHSEL_UNVERSCHLUESSELT", "STATUS_ANDERER_SCHLUESSEL"):
        teile += wortlaut(skript, name)
    for name in ("statusSchluessel", "statusAusSpeicher", "statusstandOeffnen", "statusstandLesen", "statusstandDeuten",
                 "statusFassungGilt", "statusWiederaufnehmen"):
        teile += pruefhilfen.funktion(skript, name) + "\n"
    teile += fremdteile(skript)
    probe = teile + r"""
class Planungsfehler extends Error {}
class Statusfremd extends Planungsfehler {}
const speicher = new Map();
var window = { localStorage: { getItem: (k) => (speicher.has(k) ? speicher.get(k) : null),
                                setItem: (k, v) => { speicher.set(k, String(v)); },
                                removeItem: (k) => { speicher.delete(k); } } };
let warnungen = [];
function melden(text, warnung) { if (warnung) warnungen.push(String(text)); }
let gemerkt = 0;
function statusMerken() { gemerkt += 1; }
function kommentarKuerzen(t) { return typeof t === "string" ? t : ""; }
function textwert(v) { return typeof v === "string" ? v : ""; }
function zeitstempelBrauchbar(s) { return /^\d{4}-\d{2}-\d{2}T/.test(s); }
function wahrheit(v) { return v === true; }
function istObjekt(v) { return v !== null && typeof v === "object" && !Array.isArray(v); }
const GEFAEHRLICHE_SCHLUESSEL = new Set(["__proto__", "constructor", "prototype"]);
function istBehaelter(z) { return istObjekt(z) && z.typ === "behaelter"; }
// Wie das echte `kopfLesen`: Eine neuere Fassung wirft einen gewöhnlichen Planungsfehler (Z-BK3-02) — rückte die
// Prüfung auf `behaelterNeuer` dahinter, wäre N1 wieder „beschädigt“ und rot.
function kopfLesen(z) {
  if (Number.isInteger(z.version) && z.version > TRESOR_VERSION) throw new Planungsfehler("Der Behälter stammt aus einer neueren Fassung.");
  return { inhalt: z.inhalt, kennung: z.schluesselkennung, klartext: z.klartext };
}
async function behaelterOeffnen(kopf) { return kopf.klartext; }
const zustand = { status: Object.create(null), ausgang: null, statusOffen: false, statusVerworfen: 0,
                  statusVerworfene: [], merkenVerwehrt: false, kennungGemeldet: false, speicherFremd: false,
                  zieldateiFremdGemeldet: false, statusGesichert: null, statusChiffrat: "",
                  statusChiffratMarke: -1, gespeichertMarke: -1, merkLauf: 0, schreibLauf: 0,
                  schreibtGerade: false, planung: null, statusMarke: 4, wiederaufnahmeVon: null, tresor: null };
function eintrag(id) { return { id, titel: id, erledigt: false, kommentar: "", statusGeaendert: "" }; }
const P = { titel: "P", erstellt: "2026-11-01T08:00:00.000Z", eintraege: [] };
const SCHLUESSEL = statusSchluessel(P);
const STAND = JSON.stringify({ typ: STATUS_TYP, version: STATUS_VERSION,
                               eintraege: { e1: { erledigt: true, kommentar: "Folien fehlen",
                                                  geaendert: "2026-11-18T10:00:00.000Z" } } });
const behaelter = (version) => JSON.stringify({ typ: "behaelter", version, inhalt: "status", schluesselkennung: "k",
                                                klartext: STAND });
const ausgabe = [];
async function fall(name, tresor, gespeichert) {
  speicher.clear(); warnungen = []; gemerkt = 0;
  speicher.set(SCHLUESSEL, gespeichert);
  P.eintraege = [eintrag("e1")];
  zustand.tresor = tresor; zustand.planung = P;
  const zahl = await statusWiederaufnehmen(P);
  ausgabe.push([name, { zahl, fremd: zustand.speicherFremd, warnungen: warnungen.length, text: warnungen[0] || "",
                        unveraendert: speicher.get(SCHLUESSEL) === gespeichert, gemerkt }]);
}
(async () => {
  const K = { kennung: "k" };
  await fall("N1: Behälter Fassung 2, Planung verschlüsselt — unangetastet, benannt", K, behaelter(2));
  await fall("N2: Behälter Fassung 2, Planung unverschlüsselt — unangetastet, benannt", null, behaelter(2));
  await fall("N3: Behälter Fassung 1, gleicher Schlüssel — aufgenommen wie bisher", K, behaelter(1));
  await fall("N4: Klartext-Stand aus einer neueren Fassung — wie bisher, derselbe Satz", null,
             JSON.stringify({ typ: STATUS_TYP, version: STATUS_VERSION + 1, eintraege: {} }));
  print(JSON.stringify(ausgabe));
})().catch((f) => print(JSON.stringify([["Ausnahme", { fehler: String(f) }]])));
"""
    return faelleAuswerten(probe, FREMDFAELLE, "Fremd")


# F-10: Wird das Passphrase-Blatt geschlossen, während die Ableitung läuft, fasst ihr spätes Ergebnis das Blatt nicht mehr
# an — es kann schon der nächsten Datei gehören. Die echte `passphraseErfragen` an Attrappen des DOM.
SCHLIESSFAELLE = [
    ("PB1: geschlossen, nächste Datei offen, die erste Ableitung gelingt — das Blatt bleibt offen, die Frage steht",
     {"offen": True, "zweite": "offen", "text": ""}),
    ("PB2: geschlossen, nächste Datei offen, die erste Ableitung scheitert — kein fremder Fehler im Blatt",
     {"offen": True, "zweite": "offen", "text": ""}),
    ("PB3: ohne Schließen — gelingt, das Blatt geht zu, die Frage ist beantwortet", {"offen": False, "erste": "erfuellt"}),
    ("PB4: geschlossen, während der Tresor angelegt wird, nächste Datei offen — das Blatt bleibt offen, die Frage steht",
     {"aufbau": True, "offen": True, "zweite": "offen", "text": ""}),
    # F100-11 c (v101): bis 2.9.4 öffnete die Datei, wenn das Ergebnis vor dem close-Ereignis kam (R99-W2-08).
    ("PB5: zu, das close-Ereignis steht noch aus, die Ableitung gelingt — die Datei öffnet nicht",
     {"erste": "abgewiesen", "offen": False}),
    # BM4-R03 (v101): `!blatt.open` hielt ohne <dialog> jede Antwort an — `open` ist dort nicht bekannt. Gesichert ist nur
    # `zu()`: Ohne <dialog> fehlt auch `close()`, der echte Weg endet dort (BM4N-R03); die Attrappe hat es.
    ("PB6: ohne `open` (kein <dialog>) hält `zu()` die gelungene Ableitung nicht an", {"erste": "erfuellt"}),
    # BM4-R05 (v101): die zweite Lücke, nach dem Anlegen des Tresors.
    ("PB7: zu, während der Tresor angelegt wird, das close-Ereignis steht noch aus — die Datei öffnet nicht",
     {"aufbau": True, "erste": "abgewiesen"}),
]


def schliessFaelleLaufen(skript: str) -> int:
    """Lässt die echte `passphraseErfragen` über SCHLIESSFAELLE laufen; Zahl der Abweichungen."""
    teile = pruefhilfen.funktion(skript, "passphraseErfragen") + "\n"
    # Seit 2.9.8 bereinigt das Blatt den Dateinamen selbst (C104-01).
    teile += pruefhilfen.konstante(skript, "STEUERZEICHEN") + "\n" + pruefhilfen.funktion(skript, "ohneSteuerzeichen") + "\n"
    probe = teile + r"""
class Planungsfehler extends Error {}
const zustand = { passphraseOffen: false };
const hoerer = {};
let offen = false, ohneDialog = false;
function element(id) {
  return { id, value: "", textContent: "", hidden: false, focus() {},
           get open() { return id === "blatt-passphrase" ? (ohneDialog ? undefined : offen) : false; },
           close() { if (id === "blatt-passphrase") offen = false; (hoerer[id + ":close"] || (() => {}))(); },
           addEventListener(art, f) { hoerer[id + ":" + art] = f; }, removeEventListener(art) { delete hoerer[id + ":" + art]; } };
}
const elemente = {};
var document = { getElementById(id) { if (!elemente[id]) elemente[id] = element(id); return elemente[id]; } };
function blattOeffnen() { offen = true; }
let freigabe = null;
function datenschluesselMitPassphrase() { return new Promise((ja, nein) => { freigabe = { ja, nein }; }); }
async function datenschluesselMitWiederherstellung() { throw new Planungsfehler("Der Schlüssel passt nicht."); }
// PB4 hält das Anlegen des Tresors an (Z-BK3-03); sonst sofort fertig.
let tresorHalten = false;
let tresorFreigabe = null;
function tresorAnlegen() {
  return tresorHalten ? new Promise((ja) => { tresorFreigabe = ja; }) : Promise.resolve({ kennung: "k" });
}
const text = () => document.getElementById("passphrase-fehler").textContent;
function verfolgen(p) { const z = { stand: "offen" }; p.then(() => { z.stand = "erfuellt"; }, () => { z.stand = "abgewiesen"; }); return z; }
const ruhe = () => new Promise((r) => r()).then(() => undefined).then(() => undefined).then(() => undefined);
const ausgabe = [];
async function fall(name, gelingt) {
  for (const k of Object.keys(hoerer)) delete hoerer[k];
  zustand.passphraseOffen = false; offen = false;
  verfolgen(passphraseErfragen({ kennung: "k" }, "A.json"));
  const lauf = hoerer["passphrase-formular:submit"]({ preventDefault() {} });
  const erste = freigabe;
  document.getElementById("blatt-passphrase").close();
  await ruhe();
  const zweite = verfolgen(passphraseErfragen({ kennung: "k" }, "B.json"));
  if (gelingt) erste.ja(new Uint8Array(32)); else erste.nein(new Planungsfehler("Die Passphrase passt nicht."));
  await lauf; await ruhe();
  ausgabe.push([name, { offen, zweite: zweite.stand, text: text() }]);
  document.getElementById("blatt-passphrase").close(); await ruhe();
}
(async () => {
  await fall("PB1: geschlossen, nächste Datei offen, die erste Ableitung gelingt — das Blatt bleibt offen, die Frage steht", true);
  await fall("PB2: geschlossen, nächste Datei offen, die erste Ableitung scheitert — kein fremder Fehler im Blatt", false);
  for (const k of Object.keys(hoerer)) delete hoerer[k];
  zustand.passphraseOffen = false; offen = false; tresorHalten = true; tresorFreigabe = null;
  verfolgen(passphraseErfragen({ kennung: "k" }, "D.json"));
  const lauf4 = hoerer["passphrase-formular:submit"]({ preventDefault() {} });
  freigabe.ja(new Uint8Array(32));
  await ruhe();
  const aufbau = tresorFreigabe !== null;  // die Ableitung ist durch, das Anlegen steht
  document.getElementById("blatt-passphrase").close();
  await ruhe();
  const zweite4 = verfolgen(passphraseErfragen({ kennung: "k" }, "E.json"));
  tresorHalten = false;
  if (tresorFreigabe) tresorFreigabe({ kennung: "k" });
  await lauf4; await ruhe();
  ausgabe.push(["PB4: geschlossen, während der Tresor angelegt wird, nächste Datei offen — das Blatt bleibt offen, die Frage steht",
                { aufbau, offen, zweite: zweite4.stand, text: text() }]);
  document.getElementById("blatt-passphrase").close(); await ruhe();
  for (const k of Object.keys(hoerer)) delete hoerer[k];
  zustand.passphraseOffen = false; offen = false;
  const erste = verfolgen(passphraseErfragen({ kennung: "k" }, "C.json"));
  const lauf = hoerer["passphrase-formular:submit"]({ preventDefault() {} });
  freigabe.ja(new Uint8Array(32));
  await lauf; await ruhe();
  ausgabe.push(["PB3: ohne Schließen — gelingt, das Blatt geht zu, die Frage ist beantwortet", { offen, erste: erste.stand }]);
  // PB5 (F100-11 c): `close()` macht das Blatt sofort zu, das close-Ereignis kommt erst danach.
  for (const k of Object.keys(hoerer)) delete hoerer[k];
  zustand.passphraseOffen = false; offen = false;
  const fuenfte = verfolgen(passphraseErfragen({ kennung: "k" }, "F.json"));
  const lauf5 = hoerer["passphrase-formular:submit"]({ preventDefault() {} });
  const ereignis = hoerer["blatt-passphrase:close"];
  offen = false;  // wie `dialog.close()`: zu, das Ereignis steht noch aus
  freigabe.ja(new Uint8Array(32));
  await lauf5; await ruhe();
  if (ereignis) ereignis();
  await ruhe();
  ausgabe.push(["PB5: zu, das close-Ereignis steht noch aus, die Ableitung gelingt — die Datei öffnet nicht",
                { erste: fuenfte.stand, offen }]);
  // PB6 (BM4-R03): Ohne <dialog> setzt `blattOeffnen` nur das Attribut; `open` ist dann nicht bekannt.
  for (const k of Object.keys(hoerer)) delete hoerer[k];
  zustand.passphraseOffen = false; offen = false; ohneDialog = true;
  const sechste = verfolgen(passphraseErfragen({ kennung: "k" }, "G.json"));
  const lauf6 = hoerer["passphrase-formular:submit"]({ preventDefault() {} });
  freigabe.ja(new Uint8Array(32));
  await lauf6; await ruhe();
  ohneDialog = false;
  ausgabe.push(["PB6: ohne `open` (kein <dialog>) hält `zu()` die gelungene Ableitung nicht an",
                { erste: sechste.stand }]);
  // PB7 (BM4-R05): zu, während der Tresor angelegt wird; das close-Ereignis kommt erst nach dem Anlegen.
  for (const k of Object.keys(hoerer)) delete hoerer[k];
  zustand.passphraseOffen = false; offen = false; tresorHalten = true; tresorFreigabe = null;
  const siebte = verfolgen(passphraseErfragen({ kennung: "k" }, "H.json"));
  const lauf7 = hoerer["passphrase-formular:submit"]({ preventDefault() {} });
  const ereignis7 = hoerer["blatt-passphrase:close"];
  freigabe.ja(new Uint8Array(32));
  await ruhe();
  const aufbau7 = tresorFreigabe !== null;  // die Ableitung ist durch, das Anlegen steht
  offen = false;  // wie `dialog.close()`: zu, das Ereignis steht noch aus
  tresorHalten = false;
  if (tresorFreigabe) tresorFreigabe({ kennung: "k" });
  await lauf7; await ruhe();
  if (ereignis7) ereignis7();
  await ruhe();
  ausgabe.push(["PB7: zu, während der Tresor angelegt wird, das close-Ereignis steht noch aus — die Datei öffnet nicht",
                { aufbau: aufbau7, erste: siebte.stand }]);
  print(JSON.stringify(ausgabe));
})().catch((f) => print(JSON.stringify([["Ausnahme", { fehler: String(f) }]])));
"""
    return faelleAuswerten(probe, SCHLIESSFAELLE, "Schließen")


# F100-13 b (v101, F-26.2): Wer den Tab schließt, neu lädt oder die Seite in den Hintergrund legt, ohne dass das
# Kommentarfeld den Fokus verliert, gab bis 2.9.4 nicht ab, was seit der letzten kurzen Tipp-Pause getippt wurde. Die echte
# `verlassenAbschliessen` an Attrappen von `window` und `document`.
VERLASSENFAELLE = [
    ("V1: pagehide — die offenen Blätter schließen ihren Stand ab", {"gerufen": 1}),
    ("V2: in den Hintergrund (hidden) — ebenso", {"gerufen": 1}),
    ("V3: wieder sichtbar — nichts", {"gerufen": 0}),
    ("V4: ohne offenes Blatt — nichts zu tun, kein Fehler", {"gerufen": 0}),
    # BM4N-R05: Ein Hörer mit `once` wäre nach der Rückkehr aus dem bfcache taub.
    ("V5: in den bfcache und zurück, dann wieder pagehide — beide Male abgeschlossen", {"gerufen": 2}),
]


def verlassenFaelleLaufen(skript: str) -> int:
    """Lässt die echte `verlassenAbschliessen` über VERLASSENFAELLE laufen; Zahl der Abweichungen."""
    try:
        teile = pruefhilfen.funktion(skript, "verlassenAbschliessen") + "\n"
    except (SystemExit, ValueError, KeyError):
        teile = "function verlassenAbschliessen() {}\n"
    probe = teile + r"""
const hoerer = { window: {}, document: {} };
const anmelden = (wo, art, f, optionen) =>
  (hoerer[wo][art] = hoerer[wo][art] || []).push({ f, einmal: Boolean(optionen && optionen.once) });
var window = { addEventListener(art, f, optionen) { anmelden("window", art, f, optionen); } };
var document = { visibilityState: "visible",
                 addEventListener(art, f, optionen) { anmelden("document", art, f, optionen); } };
let gerufen = 0;
const sitzungsabschluesse = new Map([["blatt-vorhaben", () => { gerufen += 1; }]]);
const feuern = (wo, art, ereignis = {}) => {
  for (const h of [...(hoerer[wo][art] || [])]) {
    h.f(ereignis);
    if (h.einmal) hoerer[wo][art] = hoerer[wo][art].filter((x) => x !== h);
  }
};
const ausgabe = [];
verlassenAbschliessen();
gerufen = 0; feuern("window", "pagehide", { persisted: false });
ausgabe.push(["V1: pagehide — die offenen Blätter schließen ihren Stand ab", { gerufen }]);
gerufen = 0; document.visibilityState = "hidden"; feuern("document", "visibilitychange");
ausgabe.push(["V2: in den Hintergrund (hidden) — ebenso", { gerufen }]);
gerufen = 0; document.visibilityState = "visible"; feuern("document", "visibilitychange");
ausgabe.push(["V3: wieder sichtbar — nichts", { gerufen }]);
gerufen = 0; feuern("window", "pagehide", { persisted: true }); feuern("window", "pageshow", { persisted: true });
feuern("window", "pagehide", { persisted: false });
ausgabe.push(["V5: in den bfcache und zurück, dann wieder pagehide — beide Male abgeschlossen", { gerufen }]);
sitzungsabschluesse.clear(); gerufen = 0; feuern("window", "pagehide");
ausgabe.push(["V4: ohne offenes Blatt — nichts zu tun, kein Fehler", { gerufen }]);
print(JSON.stringify(ausgabe));
"""
    abweichungen = faelleAuswerten(probe, VERLASSENFAELLE, "Verlassen")
    # Die Fälle oben rufen die Funktion selbst; ohne den Aufruf beim Verdrahten bliebe die Seite taub (BM4b).
    try:
        verdrahtet = "\n  verlassenAbschliessen();\n" in pruefhilfen.funktion(skript, "verdrahten")
    except (SystemExit, ValueError, KeyError):
        verdrahtet = False
    if verdrahtet:
        print("  stimmt    Verlassen, Form: `verdrahten` ruft `verlassenAbschliessen`")
    else:
        print("  ABWEICHUNG Verlassen, Form: `verdrahten` ruft `verlassenAbschliessen` nicht")
        abweichungen += 1
    return abweichungen


def faelleAuswerten(probe: str, faelle, art: str) -> int:
    """Lässt eine Probe in `jsc` laufen und hält ihre Ausgabe gegen die Fälle; Zahl der Abweichungen."""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0 or not lauf.stdout.strip():
        print(f"jsc meldet einen Fehler ({art}):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return len(faelle)
    ergebnisse = dict(json.loads(lauf.stdout.strip().splitlines()[-1]))
    fehler = 0
    for name, erwartet in faelle:
        ist = ergebnisse.get(name, {"fehler": ergebnisse.get("Ausnahme", {}).get("fehler", "kein Ergebnis")})
        abweichend = [f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}" for feld, soll in erwartet.items()
                      if ist.get(feld) != soll]
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG {art}, {name}")
            for zeile in abweichend:
                print(f"              {zeile}")
        else:
            print(f"  stimmt    {art}, {name}")
    return fehler


def dateiOeffnenFaelleLaufen(skript: str) -> int:
    """Lässt `dateiLesen` und `behaelterMitFreigabeOeffnen` mit angehaltener Entsiegelung laufen; Zahl der Abweichungen."""
    rumpf = ""
    for name in ("dateiLesen", "behaelterMitFreigabeOeffnen"):
        teil = pruefhilfen.funktion(skript, name)
        rumpf += ("" if teil.startswith("async") else "async ") + teil + "\n"
    rumpf += huellenteile(skript)
    # Welches Blatt beim Übernehmen offen bleibt (Z-BE2n-01) — aus der Datei; fehlt die Funktion (vor v93), schließt
    # die Attrappe jedes Blatt wie damals.
    try:
        rumpf += pruefhilfen.funktion(skript, "blattBleibt") + "\n"
    except (SystemExit, ValueError, KeyError):
        rumpf += "function blattBleibt() { return false; }\n"
    # Vor dem Übernehmen schließt das Öffnen die laufende Sitzung ab (v94, E1090) — die Funktion aus der Datei, ihr
    # Merken als Attrappe; vor v94 gibt es sie nicht.
    try:
        rumpf += pruefhilfen.funktion(skript, "sitzungAbschliessen") + "\n"
    except (SystemExit, ValueError, KeyError):
        rumpf += "async function sitzungAbschliessen() {}\n"
    try:
        rumpf += pruefhilfen.funktion(skript, "sitzungGemerkt") + "\n"
    except (SystemExit, ValueError, KeyError):
        rumpf += "function sitzungGemerkt() { return true; }\n"
    # Das Merken als Attrappe: Es schreibt mit, unter welchem Schlüssel gemerkt wird (W1-06), kann angehalten werden und
    # gelingt nur, wo der Fall es sagt — und nur für ein Merken, das beim Aufruf schon anstand: Was eine andere Öffnung
    # während des Wartens anstößt, wartet dieser Aufruf nicht mehr ab (W1-03).
    try:
        rumpf += pruefhilfen.konstante(skript, "SITZUNG_RUNDEN") + "\n"
    except SystemExit:
        rumpf += "const SITZUNG_RUNDEN = Infinity;\n"
    # Die Meldung, wenn das Abschließen nicht zur Ruhe kommt (v95, E1114) — aus der Datei; vor v95 gibt es sie nicht.
    try:
        rumpf += pruefhilfen.konstante(skript, "SITZUNG_UNRUHIG") + "\n"
    except SystemExit:
        pass
    rumpf += ("const sitzungsabschluesse = new Set();\nlet abschlussAnhalten = false;\nconst abschlussFreigaben = [];\n"
              "let gemerktMit = [];\nlet merkenGelingt = false;\n"
              "async function merkenAbwarten() {\n"
              "  gemerktMit.push(zustand.tresor ? zustand.tresor.kennung : \"klar\");\n"
              "  const gelingt = merkenGelingt;\n"
              "  if (abschlussAnhalten) await new Promise((fertig) => abschlussFreigaben.push(fertig));\n"
              "  if (gelingt) zustand.gespeichertMarke = zustand.statusMarke;\n}\n")
    probe = rumpf + """
class Planungsfehler extends Error {}
const MAX_DATEIGROESSE = 1e9;
const uebernommen = [];
let meldungen = 0;
let freigaben = [];
const zustand = { tresor: null, statusChiffrat: "", statusChiffratMarke: -1, planung: null, oeffnenLauf: 0,
                  oeffnenUebernommen: 0, passphraseGilt: null, passphraseOffen: false };
let rueckfragen = 0;
let passphrasen = [];
let textFreigaben = [];
let blattAbweisen = null;
let aelterFertig = false;
function tresorMoeglich() { return true; }
function istBehaelter(z) { return z.verschluesselt === true; }
// Wie in der App trägt jeder Kopf seine Wicklungen; dieselbe Kopie, dieselbe Hülle (R97-01).
const HUELLE = [{ art: "passphrase", marke: "w" }];
function kopfLesen(z) {
  return { inhalt: "planung", kennung: z.kennung, titel: z.titel, scheitert: z.scheitert, wicklungen: z.wicklungen || HUELLE };
}
// Wie das Blatt der Web App: eines zugleich, geführt in `zustand.passphraseOffen` wie im Original (H3-01) — eine
// zweite Frage wird abgewiesen; geschlossen weist es ab.
async function passphraseErfragen(kopf) {
  rueckfragen += 1;
  if (zustand.passphraseOffen) throw new Planungsfehler("Gerade wird schon eine Datei entsperrt.");
  zustand.passphraseOffen = true;
  try {
    await new Promise((erfuellen, abweisen) => { passphrasen.push(erfuellen); blattAbweisen = abweisen; });
  } finally {
    zustand.passphraseOffen = false; blattAbweisen = null;
  }
  return { kennung: kopf.kennung, wicklungen: kopf.wicklungen };
}
async function behaelterOeffnen(kopf, tresor) {
  await new Promise((r) => { freigaben.push(r); });
  if (kopf.scheitert) throw new Planungsfehler("beschädigt");
  return JSON.stringify({ titel: kopf.titel });
}
function planungPruefen(z) { return z; }
// Wie das Original: Offene Blätter gehen zu, außer was `blattBleibt` (aus der Datei gezogen) offen lässt.
async function planungUebernehmen(planung) {
  if (planung.titel === "wirft") throw new Error("unerwartet");
  if (blattAbweisen && !blattBleibt({ id: "blatt-passphrase" })) {
    blattAbweisen(new Planungsfehler("Ohne Passphrase bleibt die Datei geschlossen."));
  }
  uebernommen.push(planung.titel + ":" + (zustand.tresor ? zustand.tresor.kennung : "klar"));
  zustand.planung = planung;
  // Wie eine Änderung in der eben übernommenen Planung, deren Merken noch läuft (eine reine Wiederaufnahme deckt
  // W1-02 schon ab: sie erhöht die Marke nicht).
  if (planung.titel === "mitStand") { zustand.statusOffen = true; zustand.statusMarke += 1; }
}
let letzteMeldung = "";
function melden(text) { meldungen += 1; letzteMeldung = String(text); }
function datei(inhalt) { return { size: 10, name: "x.json", text: async () => JSON.stringify(inhalt) }; }
function langsam(inhalt) {
  return { size: 10, name: "l.json", text: async () => {
    await new Promise((r) => { textFreigaben.push(r); });
    return JSON.stringify(inhalt);
  } };
}
const C = (titel, scheitert) => datei({ verschluesselt: true, kennung: "k", titel, scheitert: !!scheitert });
const Cm = (titel, kennung) => datei({ verschluesselt: true, kennung, titel });
const B = datei({ titel: "B" });
const kaputt = { size: 10, name: "k.json", text: async () => "{kein json" };
async function ruhe() { for (let i = 0; i < 20; i += 1) await Promise.resolve(); }
function neu(tresor) {
  uebernommen.length = 0; meldungen = 0; freigaben = [];
  rueckfragen = 0; passphrasen = []; textFreigaben = []; blattAbweisen = null; aelterFertig = false;
  if (tresor && !tresor.wicklungen) tresor.wicklungen = HUELLE;
  zustand.tresor = tresor; zustand.planung = null; zustand.passphraseOffen = false; zustand.passphraseGilt = null;
  zustand.statusOffen = false; zustand.statusMarke = 0; zustand.gespeichertMarke = -1;
  gemerktMit = []; merkenGelingt = false;
}
function stand(name) {
  return [name, { uebernommen: uebernommen.slice(), meldungen, rueckfragen, aelterFertig,
                  tresorAmEnde: zustand.tresor ? zustand.tresor.kennung : "klar",
                  huelleAmEnde: zustand.tresor ? zustand.tresor.wicklungen.map((w) => w.marke).join(",") : "",
                  gemerktMit: [...new Set(gemerktMit)] }];
}
const ausgabe = [];
(async () => {
  neu({ kennung: "k" });
  const p0 = dateiLesen(C("C")); await ruhe(); freigaben.shift()(); await p0;
  ausgabe.push(stand("Allein: die verschlüsselte Planung mit ihrem Schlüssel"));

  neu({ kennung: "k" });
  const p1 = dateiLesen(C("C")); await ruhe();
  const p2 = dateiLesen(B); await p2;
  freigaben.shift()(); await p1;
  ausgabe.push(stand("Überholt von Klartext: die ältere übernimmt nicht"));

  neu({ kennung: "k" });
  const p3 = dateiLesen(C("C1")); await ruhe();
  const p4 = dateiLesen(C("C2")); await ruhe();
  freigaben[1](); await p4;
  freigaben[0](); await p3;
  ausgabe.push(stand("Zwei verschlüsselte, die spätere zuerst fertig: nur die spätere"));

  neu({ kennung: "k" });
  const p5 = dateiLesen(C("C", true)); await ruhe();
  const p6 = dateiLesen(B); await p6;
  freigaben.shift()(); await p5;
  ausgabe.push(stand("Ältere scheitert nach einer jüngeren: keine Meldung"));

  // Der Schlüssel wechselt nur durch ein Öffnen: Eine ältere Klartextdatei übernimmt, während die jüngere mit dem
  // Schlüssel der Sitzung entsiegelt — die jüngere kommt mit ihrem Schlüssel an (Z-BE2-04, Z-BE2n-03).
  neu({ kennung: "k" });
  const p7a = dateiLesen(langsam({ titel: "B" })); await ruhe();
  const p7 = dateiLesen(C("C")); await ruhe();
  textFreigaben.shift()(); await p7a;
  freigaben.shift()(); await p7;
  ausgabe.push(stand("Ältere übernimmt während des Entsiegelns: die jüngere kommt mit ihrem Schlüssel"));

  neu({ kennung: "k" });
  const ph = dateiLesen(datei({ verschluesselt: true, kennung: "k", titel: "C",
                               wicklungen: [{ art: "passphrase", marke: "neu" }] })); await ruhe();
  const antwortH = passphrasen.shift();  // fehlt, wenn gar nicht gefragt wird (vor 2.9.2)
  if (antwortH) antwortH();
  await ruhe();
  freigaben.shift()(); await ph;
  ausgabe.push(stand("Gleiche Kennung, andere Hülle: gefragt, übernommen mit dem neuen Tresor"));

  neu({ kennung: "k" });
  const phz = dateiLesen(datei({ verschluesselt: true, kennung: "k", titel: "C",
                                wicklungen: [{ art: "passphrase", marke: "neu" }] })); await ruhe();
  if (blattAbweisen) blattAbweisen(new Planungsfehler("Ohne Passphrase bleibt die Datei geschlossen."));
  await ruhe();
  if (freigaben.length) freigaben.shift()();  // vor 2.9.2 öffnet die Sitzung ohne Frage
  await phz.catch(() => {}); await ruhe();
  ausgabe.push(stand("Gleiche Kennung, andere Hülle, Blatt geschlossen: Meldung, Sitzung und Hülle bleiben"));

  neu(null);
  const p8 = dateiLesen(Cm("C", "m")); await ruhe();
  passphrasen.shift()(); await ruhe();
  freigaben.shift()(); await p8;
  ausgabe.push(stand("Mit Passphrase: die Planung mit dem neuen Schlüssel"));

  neu({ kennung: "k" });
  const p9 = dateiLesen(C("A")); await ruhe();
  const p10 = dateiLesen(kaputt); await p10;
  freigaben.shift()(); await p9;
  ausgabe.push(stand("Jüngere scheitert, ältere danach fertig: die ältere übernimmt"));

  neu(null);
  const p11 = dateiLesen(Cm("A", "m")); await ruhe();
  const p12 = dateiLesen(Cm("B", "n")); await p12;
  passphrasen.shift()(); await ruhe();
  freigaben.shift()(); await p11;
  ausgabe.push(stand("Jüngere am offenen Passphrase-Blatt abgewiesen: die ältere übernimmt danach"));

  // Die ältere wartet noch aufs Lesen; ein offenes Blatt nach ihr bliebe stehen — darum ohne `await` auf sie.
  neu(null);
  dateiLesen(langsam({ verschluesselt: true, kennung: "m", titel: "A" })).then(() => { aelterFertig = true; });
  await ruhe();
  const p14 = dateiLesen(B); await p14;
  textFreigaben.shift()(); await ruhe();
  ausgabe.push(stand("Überholt vor der Passphrase: keine Rückfrage mehr"));

  // Die ältere (Klartext, langsam gelesen) übernimmt, während das Blatt der jüngeren offen ist (Z-BE2n-01).
  neu(null);
  const p15 = dateiLesen(langsam({ titel: "A" })); await ruhe();
  const p16 = dateiLesen(Cm("B", "m")); await ruhe();
  textFreigaben.shift()(); await p15;
  if (passphrasen.length) passphrasen.shift()();
  await ruhe();
  if (freigaben.length) freigaben.shift()();
  await p16;
  ausgabe.push(stand("Ältere übernimmt bei offenem Blatt einer jüngeren: das Blatt bleibt, die jüngere übernimmt danach"));

  // Ein unerwarteter Fehler nach dem eigenen Übernehmen bleibt nicht still (Z-BE2n-02).
  neu({ kennung: "k" });
  await dateiLesen(datei({ titel: "wirft" }));
  ausgabe.push(stand("Übernehmen wirft: die Meldung kommt"));

  // Drei Öffnungen (H3-01): die älteste (Klartext, langsam gelesen), die mittlere am offenen Blatt, die jüngste am Blatt
  // abgewiesen. Danach übernimmt die älteste — das Blatt gehört weiter der mittleren und bleibt offen.
  neu(null);
  const p17 = dateiLesen(langsam({ titel: "A" })); await ruhe();
  const p18 = dateiLesen(Cm("B", "m")); await ruhe();
  const p19 = dateiLesen(Cm("C", "n")); await p19;
  textFreigaben.shift()(); await p17;
  if (passphrasen.length) passphrasen.shift()();
  await ruhe();
  if (freigaben.length) freigaben.shift()();
  await p18;
  ausgabe.push(stand("Drei Öffnungen, die jüngste am Blatt der mittleren abgewiesen: das Blatt bleibt, die mittlere übernimmt danach"));

  neu(null); zustand.planung = { titel: "vorher" };
  abschlussAnhalten = true;
  const p20 = dateiLesen(datei({ titel: "A" })); await ruhe();
  abschlussAnhalten = false;
  const p21 = dateiLesen(B); await p21;
  if (abschlussFreigaben.length) abschlussFreigaben.shift()();
  await p20;
  ausgabe.push(stand("Ältere wartet beim Abschließen der Sitzung, jüngere übernimmt derweil: die ältere übernimmt nicht"));

  neu({ kennung: "k" }); zustand.planung = { titel: "vorher" };
  zustand.statusOffen = true; zustand.statusMarke = 2; zustand.gespeichertMarke = 1;
  const hochwasserVorher = zustand.oeffnenUebernommen;
  const p22 = dateiLesen(Cm("B", "m")); await ruhe();
  if (passphrasen.length) passphrasen.shift()();
  await ruhe();
  if (freigaben.length) freigaben.shift()();
  await p22;
  const gescheitert = stand("Merken beim Abschließen gescheitert: die Öffnung wird abgewiesen, mit Meldung");
  gescheitert[1].hochwasserUnveraendert = zustand.oeffnenUebernommen === hochwasserVorher;
  gescheitert[1].text = letzteMeldung;
  ausgabe.push(gescheitert);
  zustand.statusOffen = false;

  neu({ kennung: "k" }); zustand.planung = { titel: "vorher" };
  const p23 = dateiLesen(Cm("B", "m")); await ruhe();
  if (passphrasen.length) passphrasen.shift()();
  await ruhe();
  if (freigaben.length) freigaben.shift()();
  await p23;
  ausgabe.push(stand("Abschließen unter dem bisherigen Schlüssel, übernommen mit dem neuen"));

  // Die ältere wartet aufs Lesen, die jüngere beim Abschließen; dann übernimmt die ältere mit offenem Stand, dessen
  // Merken erst das nächste Abwarten abschließt.
  neu(null); zustand.planung = { titel: "vorher" };
  const p24 = dateiLesen(langsam({ titel: "mitStand" })); await ruhe();
  abschlussAnhalten = true;
  const p25 = dateiLesen(B); await ruhe();
  abschlussAnhalten = false;
  textFreigaben.shift()(); await p24;
  merkenGelingt = true;
  if (abschlussFreigaben.length) abschlussFreigaben.shift()();
  await p25;
  ausgabe.push(stand("Jüngere wartet beim Abschließen, ältere übernimmt derweil: "
                     + "die jüngere schließt auch deren Sitzung ab"));

  // R94-02: Während jeder Wartezeit des Abschließens wird weitergetippt — jeder Abschluss bringt Neues. Wie der Fall
  // E1095 mit verschlüsselter B unter fremdem Schlüssel: abgewiesen wird vor der Hochwassermarke und vor dem Tausch des
  // Schlüssels (R-BG3-04). Gezählt werden die Wartezeiten — zehn, wie E1114 sagt (R-BG3-02).
  neu({ kennung: "k" }); zustand.planung = { titel: "vorher" };
  zustand.statusOffen = true; merkenGelingt = true;
  let imFeld = "getippt", inSitzung = "", wartezeiten = 0;
  const unruhig = () => { if (imFeld !== inSitzung) { inSitzung = imFeld; zustand.statusMarke += 1; } };
  sitzungsabschluesse.add(unruhig);
  const merkenVorher = merkenAbwarten;
  merkenAbwarten = async () => { wartezeiten += 1; await merkenVorher(); imFeld += "+"; };
  const hochwasserVor26 = zustand.oeffnenUebernommen;
  const p26 = dateiLesen(Cm("B", "m")); await ruhe();
  if (passphrasen.length) passphrasen.shift()();
  await ruhe();
  if (freigaben.length) freigaben.shift()();
  await p26;
  merkenAbwarten = merkenVorher;
  sitzungsabschluesse.delete(unruhig);
  const unruhe = stand("Abschließen kommt nicht zur Ruhe: kein Wechsel, Meldung, das Getippte in der Sitzung");
  unruhe[1].getipptInSitzung = imFeld === inSitzung;
  unruhe[1].hochwasserUnveraendert = zustand.oeffnenUebernommen === hochwasserVor26;
  unruhe[1].wartezeiten = wartezeiten;
  unruhe[1].wortlaut = typeof SITZUNG_UNRUHIG !== "undefined"
    && SITZUNG_UNRUHIG === "Im Blatt laufen noch Änderungen. Bitte die Datei noch einmal öffnen.";
  // Die Meldung aus E1114 — nicht die von „nicht gemerkt“, die ohne die eigene Prüfung ebenso nicht wechselte.
  unruhe[1].meldungUnruhig = typeof SITZUNG_UNRUHIG !== "undefined" && letzteMeldung === SITZUNG_UNRUHIG;
  ausgabe.push(unruhe);
  zustand.statusOffen = false;

  // E1141: neun Wartezeiten mit Neuem, die zehnte ruhig.
  neu(null); zustand.planung = { titel: "vorher" };
  zustand.statusOffen = true; merkenGelingt = true;
  let imFeld2 = "getippt", inSitzung2 = "", wartezeiten2 = 0;
  const fastRuhig = () => { if (imFeld2 !== inSitzung2) { inSitzung2 = imFeld2; zustand.statusMarke += 1; } };
  sitzungsabschluesse.add(fastRuhig);
  const merkenVorher2 = merkenAbwarten;
  merkenAbwarten = async () => { wartezeiten2 += 1; await merkenVorher2(); if (wartezeiten2 < 10) imFeld2 += "+"; };
  await dateiLesen(B);
  merkenAbwarten = merkenVorher2;
  sitzungsabschluesse.delete(fastRuhig);
  const ruhigZuletzt = stand("Erst die zehnte Wartezeit bringt nichts Neues: Wechsel ohne Meldung");
  ruhigZuletzt[1].wartezeiten = wartezeiten2;
  ausgabe.push(ruhigZuletzt);
  zustand.statusOffen = false;
  print(JSON.stringify(ausgabe));
})();
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0:
        print("jsc meldet einen Fehler (Öffnen):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict((name, werte) for name, werte in json.loads(lauf.stdout.strip().splitlines()[-1]))
    fehler = 0
    for name, erwartet in DATEIOEFFNENFAELLE:
        ist = ergebnisse.get(name, {})
        abweichend = [f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}"
                      for feld, soll in erwartet.items() if ist.get(feld) != soll]
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG Öffnen, {name}: " + "; ".join(abweichend))
        else:
            print(f"  stimmt    Öffnen, {name}")
    return fehler


# Die Sitzungsgrenze (v94, R93-01, E1090): `statusSetzen` nimmt nur Vorhaben der offenen Planung, gemessen am Objekt —
# ein Vorhaben einer vorher geöffneten Planung schreibt nichts, frischt nichts nach und meldet sich nur, wenn es etwas
# geändert hätte. `sitzungAbschliessen` gibt den offenen Kommentar noch an die eigene Planung und wartet das Versiegeln
# ab. Den Wechsel im echten Browser (Blatt, Fokus, Entpreller, Wiederaufnahme) prüft sitzung_pruefen.py (E1092).
SITZUNGSFAELLE = [
    ("Vorhaben einer vorher geöffneten Planung, Haken: nichts geschrieben, eine Meldung",
     {"status": [], "gemerkt": 0, "nachgefuehrt": [], "meldungen": 1, "altesObjektErledigt": False}),
    ("Vorhaben einer vorher geöffneten Planung, Kommentar unverändert (spätes blur): still",
     {"status": [], "gemerkt": 0, "nachgefuehrt": [], "meldungen": 0}),
    ("Dieselbe Kennung in der offenen Planung, aber das alte Objekt: nichts geschrieben",
     {"status": [], "gemerkt": 0, "nachgefuehrt": [], "meldungen": 1}),
    ("Vorhaben der offenen Planung: geschrieben, nachgeführt, gemerkt",
     {"status": ["e-1"], "gemerkt": 1, "nachgefuehrt": ["e-1"], "meldungen": 0}),
    ("Abschließen: der offene Kommentar in die eigene Planung, das Versiegeln abgewartet",
     {"kommentar": "getippt", "warteteAufsVersiegeln": True, "geschrieben": True}),
    ("Abschließen ohne offene Planung: nichts",
     {"abschluesse": 0, "gemerkt": 0}),
    # R-BF2-02: Merkt die Uhr neu, während das Abschließen wartet, wartet es auch darauf.
    ("Abschließen wartet auch ein Versiegeln ab, das während des Wartens beginnt",
     {"fertigVorDemLetzten": False, "fertigAmEnde": True}),
    # R-BF2-01: Ein leerer Status (die Wiederaufnahme liest noch) schreibt nicht über einen ungelesenen Stand.
    ("Abschließen mit leerem Status (Wiederaufnahme läuft noch): nichts gemerkt",
     {"gemerkt": 0}),
    # R-BF2-03: Ein spätes blur mit einem Kommentar, den die Datei ungestutzt trug, bleibt still.
    ("Spätes blur mit ungestutztem Kommentar aus der Datei: still",
     {"status": [], "meldungen": 0}),
    # W1-01 (BF5): Was während des Versiegelns noch ins offene Blatt kommt, gehört zur bisherigen Planung — das
    # Abschließen läuft, bis nichts mehr hinzukommt.
    ("Abschließen: was während des Versiegelns ins Blatt kommt, gehört noch dazu",
     {"kommentar": "getippt und weiter", "imSpeicher": True, "fertig": True}),
    # W1-04 (BF5): Ein Stand wird einmal versiegelt — das Abwarten stößt kein zweites Versiegeln für denselben Stand an.
    ("Abschließen versiegelt einen Stand nur einmal",
     {"versiegelt": 1, "fertig": True}),
    # BF5, wie R-BF2-01: Übernimmt während des Wartens eine andere Planung, deren Wiederaufnahme noch liest, merkt das
    # Abwarten nichts für sie — es schriebe ihren leeren Status über den ungelesenen Stand im Speicher.
    ("Wechselt die Planung während des Wartens: nichts für die neue gemerkt",
     {"nachDemWechsel": 0, "fertig": True}),
    # R-BF5-01: Baut sich ein offenes Blatt neu auf (Tipp in der Tagesliste über dem Blatt), ersetzt sein neuer Abschluss
    # den alten — zwei für dasselbe Feld setzten in jeder Runde abwechselnd zwei Werte, und das Abschließen endete nie.
    ("Blatt baut sich neu auf: ein Abschluss je Blatt, der neuere gilt",
     {"anzahl": 1, "fertig": True, "kommentar": "neu getippt", "nachDemSchliessen": 0}),
    # R-BF5-01, zweite Sicherung: Arbeiten doch zwei Abschlüsse gegeneinander, endet das Abschließen nach höchstens
    # `SITZUNG_RUNDEN` Runden; gemerkt ist, was die letzte Runde setzte.
    ("Zwei Abschlüsse arbeiten gegeneinander: das Abschließen endet, der letzte Wert gilt",
     {"fertig": True, "kommentar": "neu getippt", "imSpeicher": True, "ruhig": False}),
]


def sitzungsgrenzeFaelleLaufen(skript: str, deklarationen: str) -> int:
    """Lässt `statusSetzen`, `merkenAbwarten` (samt `laufendesMerkenAbwarten`) und `sitzungAbschliessen` gegen
    Attrappen laufen; Zahl der Abweichungen. Fehlt eine der neuen Funktionen (vor v94, vor BF5), steht eine leere da —
    die Fälle sind dann rot, nicht abgebrochen; bricht die Probe selbst ab, sagt es die letzte Zeile."""
    grenze = re.search(r"^const STATUS_KOMMENTAR_MAX = [A-Z_]+;", skript, re.M)
    if not grenze:
        print("  STATUS_KOMMENTAR_MAX nicht gefunden.")
        return 1
    probe = (deklarationen + "\n" + grenze.group(0) + "\n" + pruefhilfen.funktion(skript, "kommentarKuerzen") + "\n"
             + pruefhilfen.konstante(skript, "GEFAEHRLICHE_SCHLUESSEL") + "\n"
             + pruefhilfen.funktion(skript, "statusSetzen") + "\n")
    for name, ersatz in (("laufendesMerkenAbwarten", "async function laufendesMerkenAbwarten() {}"),
                         ("merkenAbwarten", "async function merkenAbwarten() { statusMerken(); }"),
                         ("sitzungAbschliessen", "async function sitzungAbschliessen() {}"),
                         ("sitzungsabschlussAnmelden", "function sitzungsabschlussAnmelden() {}")):
        try:
            probe += pruefhilfen.funktion(skript, name) + "\n"
        except SystemExit:
            probe += ersatz + "\n"
    # Die Ablage der Abschlüsse und die Rundenschranke aus der Datei (seit BF5 eine Map je Blatt); vorher ein Set.
    for name, ersatz in (("sitzungsabschluesse", "const sitzungsabschluesse = new Set();"),
                         ("SITZUNG_RUNDEN", "const SITZUNG_RUNDEN = Infinity;")):
        try:
            probe += pruefhilfen.konstante(skript, name) + "\n"
        except SystemExit:
            probe += ersatz + "\n"
    probe += """
let gemerkt = 0, meldungen = 0, nachgefuehrt = [], abschluesse = 0, freigaben = [], geschrieben = false;
let versiegelnAngehalten = false, versiegelt = 0, merkLauf = 0;
// Ein Abschluss von Hand dazu, an `sitzungsabschlussAnmelden` vorbei — für Set und Map.
function dazu(abschluss) {
  if (sitzungsabschluesse instanceof Map) sitzungsabschluesse.set(Symbol(), abschluss);
  else sitzungsabschluesse.add(abschluss);
}
// Blätter als Attrappe: `close`-Zuhörer werden gesammelt und beim Schließen gerufen.
const blaetter = {};
const document = { getElementById(id) {
  if (!blaetter[id]) {
    blaetter[id] = { zuhoerer: [], addEventListener(art, f) { if (art === "close") this.zuhoerer.push(f); } };
  }
  return blaetter[id];
} };
function jetztISO() { return "2026-11-07T10:00:00.000Z"; }
function statusKnopfNachfuehren() {}
function statusAnzeigenNachfuehren(v) { nachgefuehrt.push(v.id); }
function melden() { meldungen += 1; }
// Wie das Original: Während die Wiederaufnahme liest, nichts (E1100); nur ein Stand, der noch nicht im Speicher liegt,
// wird gemerkt; verschlüsselt läuft das Versiegeln
// weiter, `zustand.merkVersprechen` hält es fest, und nur der jüngste Lauf schreibt — hier angehalten, bis der Fall es
// freigibt.
function statusMerken() {
  gemerkt += 1;
  if (zustand.wiederaufnahmeVon === zustand.planung) return;
  const marke = zustand.statusMarke;
  if (marke === zustand.gespeichertMarke) return;
  if (!versiegelnAngehalten) { zustand.gespeichertMarke = marke; return; }
  versiegelt += 1;
  const lauf = ++merkLauf;
  zustand.merkVersprechen = new Promise((fertig) => freigaben.push(() => {
    if (lauf === merkLauf) { geschrieben = true; zustand.gespeichertMarke = marke; }
    fertig();
  }));
}
const zustand = { planung: null, status: Object.create(null), ausgang: new Map(), statusOffen: false,
                  statusMarke: 0, gespeichertMarke: -1, merkVersprechen: null, kennungGemeldet: false,
                  wiederaufnahmeVon: null };
function neu(planung) {
  zustand.planung = planung; zustand.status = Object.create(null); zustand.ausgang = new Map();
  zustand.merkVersprechen = null; zustand.gespeichertMarke = -1;
  gemerkt = 0; meldungen = 0; nachgefuehrt = []; abschluesse = 0; freigaben = []; geschrieben = false;
  versiegelnAngehalten = false; versiegelt = 0; sitzungsabschluesse.clear();
}
function stand(name, mehr) {
  return [name, Object.assign({ status: Object.keys(zustand.status), gemerkt, nachgefuehrt: nachgefuehrt.slice(),
                                meldungen }, mehr || {})];
}
async function ruhe() { for (let i = 0; i < 20; i += 1) await Promise.resolve(); }
const ausgabe = [];
(async () => {
  const alt = { id: "e-1", titel: "Alt", erledigt: false, kommentar: "x" };
  const frisch = { id: "e-1", titel: "Frisch", erledigt: false, kommentar: "" };
  const andere = { eintraege: [{ id: "B-e-1", titel: "B", erledigt: false, kommentar: "" }] };

  neu(andere); statusSetzen(alt, { erledigt: true });
  ausgabe.push(stand("Vorhaben einer vorher geöffneten Planung, Haken: nichts geschrieben, eine Meldung",
                     { altesObjektErledigt: alt.erledigt }));
  alt.erledigt = false;

  neu(andere); statusSetzen(alt, { kommentar: "x" });
  ausgabe.push(stand("Vorhaben einer vorher geöffneten Planung, Kommentar unverändert (spätes blur): still"));

  neu({ eintraege: [frisch] }); statusSetzen(alt, { erledigt: true });
  ausgabe.push(stand("Dieselbe Kennung in der offenen Planung, aber das alte Objekt: nichts geschrieben"));
  alt.erledigt = false;

  neu({ eintraege: [frisch] }); statusSetzen(frisch, { erledigt: true });
  ausgabe.push(stand("Vorhaben der offenen Planung: geschrieben, nachgeführt, gemerkt"));

  const offen = { id: "e-1", titel: "Offen", erledigt: false, kommentar: "" };
  neu({ eintraege: [offen] });
  versiegelnAngehalten = true;
  dazu(() => { abschluesse += 1; statusSetzen(offen, { kommentar: "getippt" }); });
  let fertig = false;
  const lauf = sitzungAbschliessen().then(() => { fertig = true; });
  await ruhe();
  const vorFreigabeFertig = fertig;
  while (freigaben.length) freigaben.shift()();
  await lauf;
  ausgabe.push(["Abschließen: der offene Kommentar in die eigene Planung, das Versiegeln abgewartet",
                { kommentar: (zustand.status["e-1"] || {}).kommentar, warteteAufsVersiegeln: !vorFreigabeFertig && fertig,
                  geschrieben }]);

  neu(null);
  dazu(() => { abschluesse += 1; });
  await sitzungAbschliessen();
  ausgabe.push(["Abschließen ohne offene Planung: nichts", { abschluesse, gemerkt }]);

  const zweit = { id: "e-1", titel: "Zweit", erledigt: false, kommentar: "" };
  neu({ eintraege: [zweit] });
  versiegelnAngehalten = true;
  dazu(() => { statusSetzen(zweit, { kommentar: "a" }); });
  let fertig2 = false;
  const lauf2 = sitzungAbschliessen().then(() => { fertig2 = true; });
  await ruhe();
  statusMerken();
  const letzte = freigaben.pop();
  while (freigaben.length) freigaben.shift()();
  await ruhe();
  const vorDemLetzten = fertig2;
  letzte();
  await lauf2;
  ausgabe.push(["Abschließen wartet auch ein Versiegeln ab, das während des Wartens beginnt",
                { fertigVorDemLetzten: vorDemLetzten, fertigAmEnde: fertig2 }]);

  neu({ eintraege: [zweit] });
  await sitzungAbschliessen();
  ausgabe.push(["Abschließen mit leerem Status (Wiederaufnahme läuft noch): nichts gemerkt", { gemerkt }]);

  const roh = { id: "e-1", titel: "Roh", erledigt: false, kommentar: "Gut\\n" };
  neu(andere); statusSetzen(roh, { kommentar: "Gut\\n" });
  ausgabe.push(stand("Spätes blur mit ungestutztem Kommentar aus der Datei: still"));

  // Ohne `await` auf das Abschließen: Bliebe es hängen, stünde der Fall rot da, statt die Probe anzuhalten.
  const weiter = { id: "e-1", titel: "Weiter", erledigt: false, kommentar: "" };
  neu({ eintraege: [weiter] });
  versiegelnAngehalten = true;
  let feldwert = "getippt";
  dazu(() => { statusSetzen(weiter, { kommentar: feldwert }); });
  let fertig3 = false;
  sitzungAbschliessen().then(() => { fertig3 = true; });
  await ruhe();
  feldwert = "getippt und weiter";
  for (let i = 0; i < 5 && !fertig3; i += 1) { while (freigaben.length) freigaben.shift()(); await ruhe(); }
  ausgabe.push(["Abschließen: was während des Versiegelns ins Blatt kommt, gehört noch dazu",
                { kommentar: (zustand.status["e-1"] || {}).kommentar,
                  imSpeicher: zustand.gespeichertMarke === zustand.statusMarke, fertig: fertig3 }]);

  const einmal = { id: "e-1", titel: "Einmal", erledigt: false, kommentar: "" };
  neu({ eintraege: [einmal] });
  versiegelnAngehalten = true;
  dazu(() => { statusSetzen(einmal, { kommentar: "einmal" }); });
  let fertig4 = false;
  sitzungAbschliessen().then(() => { fertig4 = true; });
  for (let i = 0; i < 5 && !fertig4; i += 1) { await ruhe(); while (freigaben.length) freigaben.shift()(); }
  await ruhe();
  ausgabe.push(["Abschließen versiegelt einen Stand nur einmal", { versiegelt, fertig: fertig4 }]);

  const vorher = { id: "e-1", titel: "Vorher", erledigt: false, kommentar: "" };
  neu({ eintraege: [vorher] });
  versiegelnAngehalten = true;
  statusSetzen(vorher, { erledigt: true });
  let fertig5 = false;
  merkenAbwarten().then(() => { fertig5 = true; });
  await ruhe();
  // Eine andere Öffnung übernimmt; ihre Wiederaufnahme liest noch und verwirft das laufende Merken — wie im Original.
  zustand.planung = { eintraege: [] }; zustand.status = Object.create(null);
  zustand.gespeichertMarke = -1; merkLauf += 1; zustand.merkVersprechen = null;
  const gemerktVorher = gemerkt;
  for (let i = 0; i < 5 && !fertig5; i += 1) { while (freigaben.length) freigaben.shift()(); await ruhe(); }
  ausgabe.push(["Wechselt die Planung während des Wartens: nichts für die neue gemerkt",
                { nachDemWechsel: gemerkt - gemerktVorher, fertig: fertig5 }]);

  // Ohne `await` auf das Abschließen: Endete es nie, hinge die Probe sonst bis zur Frist.
  const neuauf = { id: "e-1", titel: "Neuaufbau", erledigt: false, kommentar: "" };
  neu({ eintraege: [neuauf] });
  sitzungsabschlussAnmelden("blatt-vorhaben", () => statusSetzen(neuauf, { kommentar: "" }));
  sitzungsabschlussAnmelden("blatt-vorhaben", () => statusSetzen(neuauf, { kommentar: "neu getippt" }));
  const anzahl = sitzungsabschluesse.size;
  let fertig6 = false;
  sitzungAbschliessen().then(() => { fertig6 = true; });
  for (let i = 0; i < 40 && !fertig6; i += 1) await ruhe();
  const kommentar6 = (zustand.status["e-1"] || {}).kommentar;
  for (const zu of (blaetter["blatt-vorhaben"] || { zuhoerer: [] }).zuhoerer) zu();
  ausgabe.push(["Blatt baut sich neu auf: ein Abschluss je Blatt, der neuere gilt",
                { anzahl, fertig: fertig6, kommentar: kommentar6, nachDemSchliessen: sitzungsabschluesse.size }]);

  const gegen = { id: "e-1", titel: "Gegeneinander", erledigt: false, kommentar: "" };
  neu({ eintraege: [gegen] });
  dazu(() => statusSetzen(gegen, { kommentar: "" }));
  dazu(() => statusSetzen(gegen, { kommentar: "neu getippt" }));
  let fertig7 = false, ruhig7 = null;
  sitzungAbschliessen().then((ruhig) => { fertig7 = true; ruhig7 = ruhig; });
  for (let i = 0; i < 40 && !fertig7; i += 1) await ruhe();
  ausgabe.push(["Zwei Abschlüsse arbeiten gegeneinander: das Abschließen endet, der letzte Wert gilt",
                { fertig: fertig7, kommentar: (zustand.status["e-1"] || {}).kommentar,
                  imSpeicher: zustand.gespeichertMarke === zustand.statusMarke, ruhig: ruhig7 }]);
  print(JSON.stringify(ausgabe));
})().catch((fehler) => { print("Probe abgebrochen: " + fehler); });
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0:
        print("jsc meldet einen Fehler (Sitzungsgrenze):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    zeilen = lauf.stdout.strip().splitlines()
    if not zeilen or not zeilen[-1].startswith("["):
        print("  ABWEICHUNG Sitzungsgrenze: kein Ergebnis — " + (zeilen[-1] if zeilen else "jsc gab nichts aus"))
        return 1
    ergebnisse = dict(json.loads(zeilen[-1]))
    fehler = 0
    for name, erwartet in SITZUNGSFAELLE:
        ist = ergebnisse.get(name, {})
        abweichend = [f"{feld}: erwartet {soll!r}, Web App {ist.get(feld)!r}"
                      for feld, soll in erwartet.items() if ist.get(feld) != soll]
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG Sitzungsgrenze, {name}: " + "; ".join(abweichend))
        else:
            print(f"  stimmt    Sitzungsgrenze, {name}")
    return fehler


# Darstellung der Vorbereitung (v93, E1076, E1078): Klasse, erste Zeile und Text für Bildschirmleser der Kachel aus
# `kachelFuellen` (jsc, kleine DOM-Attrappe), dazu der Stil — Farbe hell/dunkel/Druck, gestrichelter Rahmen, mit dringlich
# gelb durchgezogen, Zeile, Marke im Detailblatt, Wort in der Tagesliste. Die App hält VorbereitungsmerkmalPruefungen.swift.
DARSTELLUNGSFAELLE = [
    ("Vorbereitung: Klasse, Zeile „Vorbereitung“, Text für Bildschirmleser",
     {"vorbereitung": True},
     {"klasse": "kachel vorbereitung", "erste": "vorbereitungsmarke:Vorbereitung", "vorlesenHat": ", Vorbereitung",
      "vorlesenOhne": "Korrektur"}),
    ("Vorbereitung und dringlich: beide Klassen, dringlich vor Vorbereitung vorgelesen",
     {"vorbereitung": True, "dringend": True},
     {"klasse": "kachel vorbereitung dringend", "erste": "vorbereitungsmarke:Vorbereitung",
      "vorlesenHat": ", dringlich, Vorbereitung"}),
    ("Korrektur bleibt, wie sie war",
     {"korrektur": True},
     {"klasse": "kachel korrektur", "erste": "korrekturmarke:Korrektur", "vorlesenHat": ", Korrektur",
      "vorlesenOhne": "Vorbereitung"}),
    ("Ohne Kennzeichnung: keine Zeile",
     {},
     {"klasse": "kachel", "erste": "kopf:"}),
]

STILREGELN = [
    # Je Block (Z-BE6-01): hell in `:root`, dunkel in `[data-thema="dunkel"]`, im Druck der dunkle Block auf Papierfarben.
    ("Farbe hell #0062cc in :root", r"^:root \{[^}]*?--vorbereitung:\s*#0062cc;", 1),
    ("Farbe dunkel #409cff", r"^\[data-thema=\"dunkel\"\] \{[^}]*?--vorbereitung:\s*#409cff;", 1),
    # Nur Zeilen im Druckblock — keine, die mit dessen schließender Klammer beginnt (H2-03).
    ("Farbe im Druck #0062cc", r"^@media print \{\n(?:(?!\}).*\n)*?  \[data-thema=\"dunkel\"\] \{[^}]*?--vorbereitung:\s*#0062cc;", 1),
    ("Rahmen gestrichelt im Blau", r"\.kachel\.vorbereitung\s*\{\s*border-style:\s*dashed;\s*border-color:[^;]*var\(--vorbereitung\)", 1),
    # Schmal bricht die Nebenzeile in „Heute“ um, sonst fehlte die Uhrzeit (E2345). Nach der gleich spezifischen Regel mit `nowrap`.
    ("Schmal bricht die Nebenzeile in „Heute“ um",
     r"\.tagesziel \.zwei small \{\n[^}]*white-space: nowrap;[^}]*\}\n(?:.*\n)*?@media \(max-width: 700px\) \{\n(?:  .*\n)*?"
     r"  \.tagesziel \.zwei small \{ white-space: normal; \}", 1),
    # Ein langer Kommentar schöbe sonst die übrigen Vorhaben weg (R-AB-W01). Eigenes Element: Die ganze Zeile zu begrenzen, schnitte
    # bei vielen Angaben die Uhrzeit ab.
    ("Schmal zeigt „Heute“ vom Kommentar höchstens zwei Zeilen",
     r"@media \(max-width: 700px\) \{\n(?:  .*\n)*?  \.tagesziel \.postenkommentar \{ display: -webkit-box; -webkit-line-clamp: 2; "
     r"-webkit-box-orient: vertical; overflow: hidden; \}", 1),
    # Mit Inhalt und Lage (Z-BE6-02): gleich spezifisch wie `.kachel.vorbereitung:hover` — es gilt, was später steht.
    ("Mit dringlich: gelber Rahmen, 2px, nach dem Blau",
     r"\.kachel\.vorbereitung:hover \{[^}]*\}\n(?:.*\n)*?\.kachel\.dringend,\s*\n\.kachel\.dringend\.korrektur,\s*\n"
     r"\.kachel\.dringend\.vorbereitung,\s*\n\.kachel\.dringend\.pruefung\s*\{\s*border-color:\s*color-mix\(in srgb, "
     r"var\(--dringend\) 80%, transparent\);\s*border-width:\s*2px;\s*\}\n(?:.*\n)*?\.kachel\.dringend:hover", 1),
    ("Mit dringlich: durchgezogen", r"\.kachel\.dringend\.korrektur,\s*\.kachel\.dringend\.vorbereitung\s*\{\s*border-style:\s*solid;", 1),
    ("Zeile umrandet im Blau", r"\.vorbereitungsmarke\s*\{[^}]*border:\s*1px solid color-mix\(in srgb, var\(--vorbereitung\)", 1),
    ("Marke im Detailblatt gestrichelt im Blau",
     r"\.marke\.vorbereitung-marke\s*\{[^}]*color:\s*var\(--vorbereitung\);[^}]*border:\s*1px dashed color-mix\(in srgb, var\(--vorbereitung\)", 1),
    ("Wort in der Tagesliste", r"\.tagesziel \.vorbereitungswort\s*\{\s*color:\s*var\(--vorbereitung\)", 1),
    ("Druckgröße der Zeile", r"\.pruefungsmarke, \.korrekturmarke, \.vorbereitungsmarke, \.datumsmarke \{ font-size: 9px; \}", 1),
    # An Bedingung und Folge verankert (Z-BE6-03): dringlich · … · Vorbereitung · Korrektur.
    ("Detailblatt: Vorbereitung unter ihrer Bedingung, nach dringlich, vor der Korrektur",
     r"if \(vorhaben\.dringend\) \{\n\s*inhalt\.append\(bau\(\"span\", \"marke dringend-marke\", \"Dringlich\"\)\);\n(?:.*\n)*?"
     r"\s*if \(vorhaben\.vorbereitung\) \{\n\s*inhalt\.append\(bau\(\"span\", \"marke vorbereitung-marke\", \"Vorbereitung\"\)\);\n"
     r"\s*\}\n\s*if \(vorhaben\.korrektur\) \{", 1),
    ("Tagesliste: Vorbereitung unter ihrer Bedingung, nach dringlich, vor der Korrektur",
     r"if \(vorhaben\.dringend\) \{\n\s*neben\.append\(bau\(\"span\", \"dringlich\", \"dringlich\"\)[^\n]*\n\s*\}\n"
     r"\s*if \(vorhaben\.vorbereitung\) \{\n\s*neben\.append\(bau\(\"span\", \"vorbereitungswort\", \"Vorbereitung\"\)[^\n]*\n"
     r"\s*\}\n\s*if \(vorhaben\.korrektur\) \{", 1),
    # Außerhalb der Vorbereitung (R-BE8-09): Die Öffnen-Meldung trägt den Satz über unbekannte Angaben und wird mit ihm zur Warnung (H3-07);
    # warnend macht das Lösen nur, wenn die Meldung es nennt — eine andere Planung (R-BH2N-01).
    ("Öffnen-Meldung: der Satz zum Lösen nur bei einer anderen Planung (R-BH2N-01)",
     r'^         \+ \(verbindungFremd \? " Die verbundene Statusdatei gehörte zur vorherigen "$', 1),
    ("Öffnen-Meldung mit dem Satz über unbekannte Angaben, warnend bei einer anderen Planung (R-BH2N-01)",
     r'^         \+ \(planung\.unbekannteAngaben \? " " \+ unbekannteAngabenText\(planung\.unbekannteAngaben\) : ""\),\n'
     r'         verworfen > 0 \|\| verbindungFremd \|\| planung\.uebergangen !== "" \|\| planung\.unbekannteAngaben > 0\);', 1),
]


def darstellungPruefen(html: str, skript: str) -> int:
    """Stilregeln im Text, die Kachel in jsc; Zahl der Abweichungen."""
    fehler = 0
    for name, muster, anzahl in STILREGELN:
        gefunden = len(re.findall(muster, html, re.MULTILINE))
        if gefunden == anzahl:
            print(f"  stimmt    Darstellung, {name}")
        else:
            fehler += 1
            print(f"  ABWEICHUNG Darstellung, {name}: {gefunden}× statt {anzahl}×")
    # `wort` steht seit v103 auf der obersten Ebene; `kachelFuellen` braucht es für „+ 1 weiterer Link“ (W5a-6).
    rumpf = (pruefhilfen.funktion(skript, "bau") + "\n" + pruefhilfen.funktion(skript, "wort") + "\n"
             + pruefhilfen.funktion(skript, "kachelFuellen") + "\n")
    probe = rumpf + """
class Knoten {
  constructor(tag) { this.tagName = tag; this.className = ""; this.textContent = ""; this.kinder = []; this.attribute = {}; }
  append(...k) { for (const x of k) this.kinder.push(x); }
  replaceChildren(...k) { this.kinder = []; this.append(...k); }
  setAttribute(n, v) { this.attribute[n] = String(v); }
  getAttribute(n) { return this.attribute[n] ?? null; }
}
const document = { createElement: (t) => new Knoten(t), createElementNS: (ns, t) => new Knoten(t),
                   createTextNode: (t) => { const k = new Knoten("#text"); k.textContent = t; return k; } };
function ikon(name, klasse) { const k = new Knoten("svg"); k.className = klasse || "ikon"; return k; }
function pruefungstext() { return "Prüfung"; }
function datumstext() { return "Datum"; }
function hausaufgabenBeschriftung() { return "Hausaufgabe"; }
function hausaufgabenDruckmarke() { return "HA"; }
function verweiszeile() { return new Knoten("div"); }
function linkName(a) { return a; }
const zustand = { wochen: [] };
const FAELLE = __FAELLE__;
const ausgabe = [];
for (const [name, felder] of FAELLE) {
  const vorhaben = Object.assign({ id: "e1", titel: "Versuch", text: "", kommentar: "", erledigt: false, pruefung: false,
    korrektur: false, vorbereitung: false, dringend: false, hausaufgabe: false, datumISO: "", pruefungstagISO: "",
    links: [], materialien: [], woche: 0 }, felder);
  const kachel = kachelFuellen(new Knoten("div"), vorhaben, { name: "8b" });
  const erste = kachel.kinder[0];
  ausgabe.push([name, { klasse: kachel.className, erste: erste ? erste.className + ":" + erste.textContent : "",
                        vorlesen: kachel.getAttribute("aria-label") || "" }]);
}
print(JSON.stringify(ausgabe));
""".replace("__FAELLE__", json.dumps([[n, f] for n, f, _ in DARSTELLUNGSFAELLE], ensure_ascii=False))
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0:
        print("jsc meldet einen Fehler (Darstellung):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return fehler + 1
    ergebnisse = dict((n, w) for n, w in json.loads(lauf.stdout.strip().splitlines()[-1]))
    for name, _, erwartet in DARSTELLUNGSFAELLE:
        ist = ergebnisse.get(name, {})
        abweichend = []
        for feld in ("klasse", "erste"):
            if feld in erwartet and ist.get(feld) != erwartet[feld]:
                abweichend.append(f"{feld}: erwartet {erwartet[feld]!r}, gelesen {ist.get(feld)!r}")
        if "vorlesenHat" in erwartet and erwartet["vorlesenHat"] not in ist.get("vorlesen", ""):
            abweichend.append(f"vorgelesen ohne {erwartet['vorlesenHat']!r}: {ist.get('vorlesen')!r}")
        if "vorlesenOhne" in erwartet and erwartet["vorlesenOhne"] in ist.get("vorlesen", ""):
            abweichend.append(f"vorgelesen mit {erwartet['vorlesenOhne']!r}: {ist.get('vorlesen')!r}")
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG Darstellung, {name}: " + "; ".join(abweichend))
        else:
            print(f"  stimmt    Darstellung, {name}")
    return fehler


# Die Sätze der Seite im ganzen Wortlaut (seit 2.9.7, E1703): Was nur in einem Blatt steht oder einen Weg nimmt, den hier
# kein Fall geht, wird am Text der Seite geprüft. „html“: die eine Gruppe des Musters, Leerraum zusammengezogen — das
# Muster trifft genau einmal; „skript“: der Satz, der im Skript mit dem Anfang beginnt (`quellsatz`).
SEITENSAETZE = [
    ("W5a-1: leere Seite", "html", r'<div class="leer" id="leer">\s*<h2>[^<]*</h2>\s*<p>([^<]*)</p>',
     "Bitte eine Planungsdatei aus der macOS-App öffnen: die Sicherungskopie aus dem gewählten Zielordner oder einen "
     "Export über „Als JSON sichern“. Ist die Datei verschlüsselt, fragt die Web App nach der Passphrase. Die Web App "
     "zeigt die Planung an. Nur der Haken „durchgeführt“ und der Kommentar lassen sich hier ändern; beide gelangen über "
     "die Diskette in der Leiste zurück in die macOS-App."),
    ("W5a-2: Passphrase-Blatt", "html", r'<p class="hinweis">(Die Web App braucht die Passphrase[^<]*)</p>',
     "Die Web App braucht die Passphrase nur zum Öffnen und behält sie nicht. Der daraus abgeleitete Datenschlüssel "
     "bleibt für diese Sitzung im Arbeitsspeicher des Browsers. Mit ihm versiegelt die Web App auch den Stand dieses "
     "Geräts. Nach dem Neuladen fragt sie erneut nach der Passphrase."),
    ("W5a-12: Unterzeile des Info-Blatts", "html", r'<h2 id="info-titel">Über diese Web App</h2>\s*<p>([^<]*)</p>',
     "Web App der Unterrichtsplanung zum Abhaken und Kommentieren"),
    ("W5a-13 mit R4 (E1802): Tooltip des Reglers", "html", r'\btitle="(Spaltenbreite der Wochen[^"]*)"',
     "Spaltenbreite der Wochen in drei Stufen einstellen"),
    ("W5b-2: Prüfungen, noch keine", "skript", "In dieser Planung ist noch kein Vorhaben als Prüfung",
     "In dieser Planung ist noch kein Vorhaben als Prüfung gekennzeichnet. Prüfungen werden in der macOS-App "
     "gekennzeichnet, diese Web App liest nur."),
    ("W5b-3: Tagesliste, für heute", "skript", "Vorhaben, die auf den ",
     "Vorhaben, die auf den ${deutsch(stand.tag)} datiert sind, und Prüfungen, die heute geschrieben werden."),
    ("V13: „Heute“, Stundenplan (E2279)", "skript", "Vorhaben des Stundenplanes",
     "Vorhaben des Stundenplanes in chronologischer Reihenfolge, mit den Prüfungen für den ${deutsch(stand.tag)}."),
    ("V13: „Heute“, weitere Vorhaben (E2279)", "skript", "Vorhaben und Prüfungen für den ",
     "Vorhaben und Prüfungen für den ${deutsch(stand.tag)} ohne Einordnung im Stundenplan."),
    ("V13: Titel des Blatts", "html", r'<h2 id="tagesliste-titel">([^<]*)</h2>', "Heute"),
    ("V13: Knopf, Tooltip", "html", r'id="btn-tagesliste"\s*title="([^"]*)"', "Heute — Liste zum Abhaken (⌘D)"),
    ("V13: Knopf, Bedienungshilfe", "html", r'id="btn-tagesliste"[^>]*aria-label="([^"]*)"', "Heute"),
    ("W5b-4: Tagesliste, diese Woche", "skript", "Diese Vorhaben stehen in der laufenden Woche",
     "Diese Vorhaben stehen in der laufenden Woche, haben aber kein Datum. Vorhaben mit einem anderen Tag als heute "
     "stehen nicht hier, ebenso wenig Prüfungen, deren Termin auf einen anderen Tag der Woche fällt."),
    ("W5b-5: Tagesliste, leer", "skript", "Auf dieser Liste steht, was für heute datiert ist",
     "Auf dieser Liste steht, was für heute datiert ist, und dazu, was ohne Datum in der laufenden Woche geplant ist. "
     "Ein Vorhaben bekommt sein Datum in der macOS-App."),
    ("W5b-6: Tagesliste, der Haken", "skript", "Der Haken ist derselbe wie an der Kachel und im Blatt",
     "Der Haken ist derselbe wie an der Kachel und im Blatt des Vorhabens: Es gibt nur einen Stand, und alle drei "
     "zeigen ihn an. Er wird wie jede andere Änderung über die Diskette in der Leiste gesichert."),
    ("W5b-7: Info, was diese Seite tut", "skript", "Die Web App zeigt eine Planungsdatei der macOS-App an.",
     "Die Web App zeigt eine Planungsdatei der macOS-App an. Hier lassen sich genau zwei Dinge ändern: der Haken "
     "„durchgeführt“ und ein Kommentar je Vorhaben. Titel, Wochen, Klassen/Kurse und Termine bleiben unantastbar, "
     "denn die Planung entsteht am Mac."),
    ("W5b-8, W5b-9: Info, Zwischenspeicher", "skript", "Der Browser dieses Geräts merkt sich diese beiden Angaben",
     "Der Browser dieses Geräts merkt sich diese beiden Angaben, aber nur in einem Zwischenspeicher, nicht als "
     "Sicherung. Safari leert ihn, wenn die Seite sieben Tage lang nicht aufgerufen wird, und wer die Websitedaten "
     "löscht, löscht ihn sofort mit. Der Stand ist erst bewahrt, wenn er über die Diskette in einer Datei liegt. Sonst "
     "legt die Web App nichts ab, setzt keine Cookies, baut keine Verbindung nach außen auf und merkt sich weiterhin "
     "auch Darstellung und Spaltenbreite nicht."),
    ("W5b-33, W5b-10: Info, Merkliste", "skript", "Der Knopf mit der Merkliste in der Leiste",
     "Der Knopf mit der Merkliste in der Leiste (⌘D) öffnet „Heute“: die Stunden nach dem Stundenplan, die für heute "
     "datierten Vorhaben und die Vorhaben der laufenden Woche, die noch kein Datum haben. In dieser Liste lassen sich Vorhaben abhaken wie "
     "überall sonst. Es ist derselbe Haken: Wird er umgelegt, steht er sofort an der Kachel, im Blatt des Vorhabens "
     "und in der Liste gleich, und er wird nur ein einziges Mal gespeichert."),
    ("W5b-34, W5b-35, W5b-11: Info, verschlüsselt", "skript", "Die macOS-App schreibt die Sicherungskopie nur",
     "Die macOS-App schreibt die Sicherungskopie nur verschlüsselt (AES-256). Diese Web App öffnet sie mit der "
     "Passphrase oder dem gedruckten Wiederherstellungsschlüssel und entsiegelt sie hier im Browser. Dabei verlässt "
     "nichts das Gerät. Die Web App braucht die Passphrase nur zum Öffnen und behält sie nicht. Der daraus abgeleitete "
     "Datenschlüssel bleibt für diese Sitzung im Arbeitsspeicher des Browsers, und zwar als nicht exportierbarer "
     "Schlüssel der Web-Crypto-Schnittstelle, den kein Skript auslesen kann. Nach dem Neuladen fragt die Web App "
     "erneut nach der Passphrase. Safari darf die Passphrase auf Wunsch im Schlüsselbund des Systems sichern; diese "
     "Seite selbst merkt sie sich nicht."),
    ("W5b-12 bis W5b-15: Info, der Weg zurück", "skript", "Haken und Kommentare gehen denselben Weg zurück",
     "Haken und Kommentare gehen denselben Weg zurück: Bei verschlüsselter Planung enthalten die Statusdatei und der "
     "Zwischenspeicher dieses Geräts nur Chiffrat, mit demselben Datenschlüssel versiegelt. Wird am Mac die Passphrase "
     "geändert, fragt die Web App beim Öffnen der nächsten Kopie nach der neuen, auch in einer schon offenen Sitzung. "
     "Danach öffnet sie die Kopie nur noch mit der neuen Passphrase. Eine Statusdatei aus einem Tab, der noch die "
     "vorige Kopie zeigt, bleibt bis zum nächsten Einlesen am Mac mit der vorigen Passphrase versiegelt. Beim Einlesen "
     "versiegelt die macOS-App sie neu und bittet darum, die Web App neu zu laden. Wird am Mac der Schlüssel erneuert, "
     "lässt sich ein Chiffrat, das mit dem alten Schlüssel versiegelt ist, nicht mehr verwenden. Die Web App weist beim "
     "Öffnen darauf hin und überschreibt es beim nächsten Haken. Wer die Web App als Datei aus „Dateien“ öffnet, "
     "braucht einen sicheren Kontext — sonst bleibt der Weg über https oder den Home-Bildschirm."),
    ("W5b-37, W5b-16: Info, Echtheit", "skript", "Die Sicherheitsrichtlinie dieser Seite",
     "Die Sicherheitsrichtlinie dieser Seite lässt nur ihren eigenen Skript- und Stilblock zu. Das schützt vor "
     "eingeschleustem Code, aber nicht vor einem ersetzten Server. Darum liegt jede Fassung der Web App mit ihrer "
     "SHA-256-Prüfsumme auch als Datei beim Release des Quelltextes. Wer sichergehen will, lädt die Seite mit curl und "
     "vergleicht die Prüfsumme. Die Zeile, die der Befehl curl -s https://3ducation.org/upapp/index.html | shasum -a 256 "
     "ausgibt, muss mit der Prüfsumme beim Release der Fassung ${VERSION} (${VERSIONSSTUFE}) übereinstimmen."),
    ("W5b-38 mit H2: Info, Schritt 1 zurück zum Mac", "skript", "Vorhaben antippen, „Durchgeführt“ umlegen",
     "Vorhaben antippen, „Durchgeführt“ umlegen oder einen Kommentar schreiben. Der Browser merkt sich den Stand alle "
     "5 Sekunden, aber nur in einem Zwischenspeicher, der beim Aufräumen verschwindet. Erst mit dem nächsten Schritt "
     "ist der Stand dauerhaft bewahrt."),
    ("W5b-39: Info, beide Seiten geändert", "skript", "Wird dasselbe Vorhaben auf beiden Seiten geändert",
     "Wird dasselbe Vorhaben auf beiden Seiten geändert, gilt der zuletzt gespeicherte Stand. Die macOS-App meldet "
     "beim Start, was sie übernommen hat."),
    ("W5b-40 mit H3: Info, Schritt 3 der Datei", "skript", "Hier auf „Datei“ tippen",
     "Hier auf „Datei“ tippen und die Kopie in „Dateien“ auswählen. Im Zielordner liegt später auch die Statusdatei. "
     "Ist die Kopie verschlüsselt, fragt die Web App nach der Passphrase."),
    ("W5b-18: Info, Lizenz", "skript", " — ohne Gewährleistung.",
     " — ohne Gewährleistung. Der Quelltext dieser Web App ist die Seite selbst. Wer sie in veränderter Form weitergibt "
     "oder im Netz betreibt, stellt seine Fassung unter dieselbe Lizenz und macht ihren Quelltext zugänglich. Der "
     "Lizenztext liegt als LICENSE.txt neben dieser Datei."),
    ("W5b-21: Öffnen-Meldung, Verbindung gelöst", "skript", " Die verbundene Statusdatei gehörte zur vorherigen ",
     " Die verbundene Statusdatei gehörte zur vorherigen Planung, darum wurde die Verbindung gelöst. Für diese Planung "
     "bitte erneut über die Diskette verbinden."),
    ("W5b-32: Reihe, Unterrichtstage", "skript", "Die Unterrichtstage von ",
     "Die Unterrichtstage von ${klasse.name} sind hervorgehoben (${wochentageText(tage)})."),
    ("3.0.0: Woche ohne Eintrag der Klasse im Stundenplan (E2300)", "skript", "Für ${klasse.name} gibt es in dieser Woche",
     "Für ${klasse.name} gibt es in dieser Woche laut Stundenplan keine regelmäßig wiederkehrenden Vorhaben."),
    ("W5b-19: ohne sicheren Kontext", "skript", "Die Datei ist verschlüsselt, und die Web App kann sie",
     "Die Datei ist verschlüsselt, und die Web App kann sie auf diesem Weg nicht öffnen, denn die Verschlüsselung "
     "braucht einen sicheren Kontext. Bitte die Web App über https oder vom Home-Bildschirm aufrufen."),
    ("W5b-24: Statusdatei nicht entsiegelt", "skript", "Die Statusdatei ließ sich nicht entsiegeln",
     "Die Statusdatei ließ sich nicht entsiegeln, weil sie beschädigt oder verändert ist, und wird nicht übernommen."),
    ("W5b-48: Kennung ohne Eintrag", "skript", '„${vorhaben.titel || "Ohne Titel"}“ hat die Kennung ',
     '„${vorhaben.titel || "Ohne Titel"}“ hat die Kennung „${vorhaben.id}“. Dieser Stand lässt sich nicht sichern und '
     'geht beim nächsten Öffnen verloren.'),
    ("W5b-29: Erinnerung beim Zurückkommen", "skript", "Der Stand ist noch nicht abgelegt",
     "Der Stand ist noch nicht abgelegt und liegt nur im Zwischenspeicher dieses Browsers. Bitte über die Diskette in "
     "eine Datei sichern."),
    ("W5b-54: Grenze des Kommentars", "skript", "Ein Kommentar fasst höchstens ",
     "Ein Kommentar fasst höchstens ${KOMMENTAR_MAX_TEXT} Zeichen. Das Feld nimmt keine weiteren auf."),
    # G10 (b), E1725: W5b-44 aus BO7, Stufe 2 — die Abweisung eines Behälters mit fremdem Inhalt beim Öffnen.
    ("W5b-44: Behälter mit fremdem Inhalt", "skript", "Die Datei ist ein verschlüsselter Behälter mit dem Inhalt ",
     # Seit 2.9.8 steht der fremde Inhalt bereinigt und gekürzt im Satz (R3-03); der Satz selbst ist derselbe.
     "Die Datei ist ein verschlüsselter Behälter mit dem Inhalt „${inhaltZurAnzeige(kopf.inhalt)}“, keine Planung."),
]


def quellsatz(text: str, anfang: str) -> str:
    """Der Satz, der im Skript mit der Zeichenkette `anfang` beginnt: alle Teile, die `+` aneinanderhängt — Zeichenketten
    mit ihrem Text, Vorlagen wörtlich, jeder andere Ausdruck als `${…}`. Leer, wenn der Anfang fehlt oder mehrmals
    dasteht."""
    stellen = [zeichen + anfang for zeichen in "\"`" if zeichen + anfang in text]
    if len(stellen) != 1 or text.count(stellen[0]) != 1:
        return ""
    i, satz = text.index(stellen[0]), ""
    while True:
        if text[i] in "\"`":
            muster = r'"(?:[^"\\\n]|\\.)*"' if text[i] == '"' else r"`(?:[^`\\]|\\.)*`"
            stueck = re.compile(muster).match(text, i)
            if not stueck:
                return ""
            satz += json.loads(stueck.group(0)) if text[i] == '"' else stueck.group(0)[1:-1]
            i = stueck.end()
        else:
            # Ein Ausdruck reicht bis zum nächsten `+`, `,`, `:`, `?` oder `;` oder bis zur schließenden Klammer — außerhalb
            # von Klammern und Zeichenketten.
            tiefe, j = 0, i
            while j < len(text) and not (tiefe == 0 and text[j] in "+,:?;)]}"):
                if text[j] in "\"'`":
                    stueck = re.compile(r"([\"'`])(?:(?!\1)[^\\]|\\.)*\1").match(text, j)
                    if not stueck:
                        return ""
                    j = stueck.end()
                    continue
                tiefe += (text[j] in "([{") - (text[j] in ")]}")
                j += 1
            satz += "${" + text[i:j].strip() + "}"
            i = j
        weiter = re.compile(r"\s*\+\s*").match(text, i)
        if not weiter:
            return satz
        i = weiter.end()


def seitensaetzePruefen(html: str, skript: str) -> int:
    """Die Sätze aus SEITENSAETZE im ganzen Wortlaut; Zahl der Abweichungen."""
    fehler = 0
    for name, art, wo, soll in SEITENSAETZE:
        if art == "html":
            treffer = re.findall(wo, html)
            ist = " ".join(treffer[0].split()) if len(treffer) == 1 else f"{len(treffer)} Treffer statt 1"
        else:
            ist = quellsatz(skript, wo)
        if ist == soll:
            print(f"  stimmt    Wortlaut, {name}")
        else:
            fehler += 1
            print(f"  ABWEICHUNG Wortlaut, {name}: erwartet {soll!r}, gelesen {ist!r}")
    return fehler


JSC_FRIST = 120  # Sekunden — ein haengender jsc haelt die Pruefung nicht ewig (B15)


def jsc_laufen(pfad: Path) -> subprocess.CompletedProcess:
    """jsc mit Frist; laeuft die Frist ab, ist das ein Fehlschlag mit Wortlaut."""
    try:
        return subprocess.run([str(JSC), str(pfad)], capture_output=True, text=True, timeout=JSC_FRIST)
    except subprocess.TimeoutExpired:
        raise SystemExit(f"jsc antwortete nicht binnen {JSC_FRIST} s — Pruefung abgebrochen")


def merkFaelleLaufen(skript: str) -> int:
    """Laesst `statusMerken` der Web App gegen Speicher-Attrappen laufen; Zahl der Abweichungen."""
    probe = pruefhilfen.funktion(skript, "statusMerken") + "\n" \
        + pruefhilfen.funktion(skript, "inSpeicherSchreiben") + "\n" + """
let warnungen = 0, versuche = 0, versiegelt = 0, scheitern = false, versiegelnScheitert = false;
const speicher = {};
let warntext = "";
function melden(text, warnung) { if (warnung) { warnungen += 1; warntext = String(text); } }
function statusSchluessel(p) { return "status:" + p.titel; }
function statusAlsText() { return JSON.stringify({ marke: zustand.statusMarke }); }
async function behaelterVersiegeln(text, inhalt, tresor) {
  versiegelt += 1;
  if (versiegelnScheitert) throw new Error("Versiegeln verweigert");
  return "chiffrat:" + text;
}
const window = { localStorage: { setItem(k, v) {
  versuche += 1;
  if (scheitern) throw new Error("QuotaExceededError");
  speicher[k] = v;
} } };
const zustand = { planung: { titel: "P" }, tresor: null, statusMarke: 1, statusChiffrat: "",
                  statusChiffratMarke: -1, gespeichertMarke: -1, merkLauf: 0,
                  merkenVerwehrt: false, speicherFremd: false };
async function abwarten() { for (let i = 0; i < 6; i += 1) await null; }
function stand() {
  return { versuche, versiegelt, warnungen, gespeichert: Object.keys(speicher).length,
           gespeichertMarke: zustand.gespeichertMarke, statusChiffratMarke: zustand.statusChiffratMarke,
           merkenVerwehrt: zustand.merkenVerwehrt, warntext };
}
const ausgabe = [];
(async () => {
  scheitern = true; statusMerken(); await abwarten();
  scheitern = false; statusMerken(); await abwarten();
  ausgabe.push(["Klartext: Fehlschlag, dann nachgeholt ohne Aenderung", stand()]);
  statusMerken(); await abwarten();
  ausgabe.push(["Klartext: kein zweites Schreiben ohne Aenderung", stand()]);
  zustand.statusMarke = 2; statusMerken(); statusMerken(); await abwarten();
  ausgabe.push(["Klartext: Neue Marke schreibt genau einmal", stand()]);
  zustand.tresor = { kennung: "k" }; zustand.statusMarke = 3;
  scheitern = true; statusMerken(); await abwarten();
  scheitern = false; statusMerken(); await abwarten();
  ausgabe.push(["Verschluesselt: Chiffrat bereit, Schreiben nachgeholt ohne neues Versiegeln", stand()]);
  statusMerken(); statusMerken(); await abwarten();
  ausgabe.push(["Verschluesselt: ohne Aenderung weder versiegelt noch geschrieben", stand()]);
  zustand.statusMarke = 4; scheitern = true; statusMerken(); await abwarten();
  ausgabe.push(["Warnung nach jedem Erfolg wieder scharf", stand()]);
  zustand.speicherFremd = true; scheitern = false; zustand.statusMarke = 3; statusMerken(); await abwarten();
  ausgabe.push(["Fremder Stand im Speicher: nichts geschrieben, nichts gemerkt", stand()]);
  zustand.speicherFremd = false; zustand.statusMarke = 7; statusMerken();
  zustand.merkLauf += 1; zustand.planung = { titel: "Q" }; zustand.statusChiffratMarke = -1;
  await abwarten();
  ausgabe.push(["Planungswechsel waehrend des Versiegelns: nichts geschrieben", stand()]);
  zustand.statusMarke = 8; statusMerken(); await abwarten();
  ausgabe.push(["Ohne Wechsel schreibt der Lauf wie gewohnt", stand()]);
  zustand.statusMarke = 9; versiegelnScheitert = true; statusMerken();
  zustand.merkLauf += 1; zustand.planung = { titel: "R" }; zustand.statusChiffratMarke = -1;
  await abwarten(); versiegelnScheitert = false;
  ausgabe.push(["Planungswechsel waehrend des Versiegelns, Versiegeln scheitert: keine Warnung", stand()]);
  zustand.statusMarke = 10; versiegelnScheitert = true; statusMerken(); await abwarten();
  versiegelnScheitert = false;
  ausgabe.push(["Versiegeln der eigenen Planung scheitert: Warnung", stand()]);
  const versucheVorher = versuche, versiegeltVorher = versiegelt;
  zustand.wiederaufnahmeVon = zustand.planung;
  zustand.tresor = null; zustand.statusMarke = 11; statusMerken();
  zustand.tresor = { kennung: "k" }; zustand.statusMarke = 12; statusMerken();
  await abwarten();
  const waehrendGeschrieben = versuche - versucheVorher, waehrendVersiegelt = versiegelt - versiegeltVorher;
  zustand.wiederaufnahmeVon = null;
  statusMerken(); await abwarten();
  ausgabe.push(["Während die Wiederaufnahme liest: nichts gemerkt, danach wie gewohnt",
                { waehrendGeschrieben, waehrendVersiegelt,
                  danachGeschrieben: versuche - versucheVorher - waehrendGeschrieben,
                  danachVersiegelt: versiegelt - versiegeltVorher - waehrendVersiegelt }]);
  print(JSON.stringify(ausgabe));
})();
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0:
        print("jsc meldet einen Fehler (Merken):")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1
    ergebnisse = dict(json.loads(lauf.stdout))
    fehler = 0
    for name, erwartet in MERKFAELLE:
        ist = ergebnisse.get(name, {})
        abweichend = [f"{feld}: erwartet {soll!r}, Web App {ist.get(feld)!r}"
                      for feld, soll in erwartet.items() if ist.get(feld) != soll]
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG Merken, {name}: " + "; ".join(abweichend))
        else:
            print(f"  stimmt    Merken, {name}")
    return fehler


def linkfallGefunden() -> str:
    """Traegt ein Fall Weblinks? Siehe die Warnung im Kopf dieser Datei."""
    for name, roh, _erwartet in FAELLE:
        for eintrag in roh.get("eintraege", []):
            if eintrag.get("links"):
                return name
    return ""


HEUTEFUNKTIONEN = ("stundentext", "tagesstunden", "raumform", "stundenFassen", "stundenZuordnen", "tagesalle", "tagesliste")


UMWANDLUNGSFALL = "F109-04: Je Eintrag wird der Raum einmal umgewandelt, in „Heute“ und unter „Klassen/Kurse“"


def heuteFaelleLaufen(skript: str, deklarationen: str) -> int:
    """`tagesliste` über die Fälle aus HEUTEFAELLE; Zahl der Abweichungen."""
    teile = "\n".join(pruefhilfen.funktion(skript, name) for name in
                      HEUTEFUNKTIONEN + ("klassenstunden",))
    faelle = [[name, tag, roh] for name, tag, roh, _ in HEUTEFAELLE]
    probe = deklarationen + "\nconst zustand = {};\n" + teile + f"""
const ausgabe = [];
let umwandlungen = 0;
const normalize = String.prototype.normalize;
String.prototype.normalize = function (...form) {{ umwandlungen += 1; return normalize.apply(this, form); }};
for (const [name, tag, felder] of {json.dumps(faelle, ensure_ascii=False)}) {{
  const p = planungPruefen(JSON.parse(`{{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,{HEUTEKLASSEN},${{felder}}}}`));
  const wochen = wochenListe(p.startISO, p.wochen), lagen = wochen.map((w) => lage(p, w));
  Object.assign(zustand, {{ planung: p, wochen, lagen, schulwochen: schulwochen(p, wochen, lagen) }});
  const stand = tagesliste(tagAusISO(tag)), ids = (posten, mit) => posten.map((x) => x.vorhaben.id).join(mit);
  const alle = tagesalle(stand).map((x) => x.vorhaben.id);
  ausgabe.push([name, {{ alle: alle.sort().join(","), liste: [
    stand.stunden.map((s) => [s.beginn + "-" + s.ende, stundentext(s), s.klasse.id, s.raum, ids(s.posten, "+"), s.siehe].join("/")).join(";"),
    ids(stand.amTag, ","), ids(stand.inDerWoche, ","), stand.art].join("|") }}]);
}}
// F109-04: Sechzig Einträge derselben Klasse mit verschiedenen Räumen. Jeder Raum wird einmal umgewandelt, nicht je Vergleich.
{{
  const k1 = {{ id: "k1", name: "5c" }}, viele = Array.from({{ length: 60 }}, (_, n) => ({{ klasseId: "k1", tag: 2, stunde: 0,
    beginn: "07:15", ende: "07:40", woche: "", raum: "R" + n }}));
  const plan = {{ stunden: [], wechsel: {{ regel: "" }}, plaene: [{{ abISO: "", eintraege: viele }}] }}, dienstag = tagAusISO("2026-08-18");
  umwandlungen = 0;
  const heutige = tagesstunden(plan, dienstag, "", new Map([["k1", {{ platz: 0, klasse: k1 }}]]), () => false).length;
  const imBlatt = umwandlungen;
  umwandlungen = 0;
  const zeilen = klassenstunden(plan, "k1", dienstag).length;
  ausgabe.push([{json.dumps(UMWANDLUNGSFALL)}, {{ alle: "", liste: [heutige, imBlatt, zeilen, umwandlungen].join("/") }}]);
}}
print(JSON.stringify(ausgabe));
"""
    return faelleAuswerten(probe, [(name, {"alle": ",".join(sorted(re.findall(r"e[0-9]+", soll))), "liste": soll}) for name, _, _, soll in HEUTEFAELLE] + [(UMWANDLUNGSFALL, {"alle": "", "liste": "60/60/60/60"})], "Heute")


def heuteBlattLaufen(skript: str, deklarationen: str) -> int:
    """`tageslisteZeigen` und `klassenstunden` in jsc mit kleiner DOM-Attrappe; Zahl der Abweichungen."""
    teile = "\n".join([pruefhilfen.konstante(skript, "TAGESGRUND")] + [pruefhilfen.funktion(skript, name) for name in HEUTEFUNKTIONEN + (
        "bau", "abschnitt", "tagesUnterzeile", "tagesposten", "tagesstunde", "tageslisteZeigen", "tagesleertext", "klassenstunden",
        "klassenZeigen", "tagreiheBauen", "vorhabenZeigen", "unterrichtstageSatz",
        "ausserhalbSeinerWoche", "ausserhalbDerWoche", "datumAusserhalb", "terminAusserhalb")])
    faelle = []
    for anfang, unter, kaesten in HEUTEBLATT:
        treffer = [f for f in HEUTEFAELLE if f[0].startswith(anfang)]
        assert len(treffer) == 1, anfang
        faelle.append((treffer[0][0], treffer[0][1], treffer[0][2], unter, kaesten))
    probe = deklarationen + "\nconst zustand = {};\n" + teile + f"""
class Knoten {{
  constructor(tag) {{ Object.assign(this, {{ tagName: tag, className: "", textContent: "", kinder: [], attribute: {{}} }});
    this.classList = {{ toggle() {{}}, add() {{}}, remove() {{}} }}; }}
  append(...k) {{ this.kinder.push(...k); }}
  replaceChildren(...k) {{ this.kinder = k; }}
  setAttribute(n, w) {{ this.attribute[n] = String(w); }}
  addEventListener(art, hoerer) {{ (this.hoerer ??= {{}})[art] = hoerer; }}
  // Nur für `frischauf`: die direkten Kinder, die es vor dem neuen Zeichnen wegnimmt.
  querySelectorAll() {{ return this.kinder.filter((k) => /^(ikon|nur-vorlesen)\\b/.test(k.className)).map((k) =>
    Object.assign(k, {{ remove: () => {{ this.kinder = this.kinder.filter((x) => x !== k); }} }})); }}
  alle(klasse) {{ return (this.className.split(" ").includes(klasse) ? [this] : []).concat(this.kinder.flatMap((k) => k.alle(klasse))); }}
}}
const blaetter = new Map();
const document = {{ createElement: (t) => new Knoten(t),
  createTextNode: (t) => Object.assign(new Knoten("#text"), {{ textContent: t }}),
  getElementById: (id) => blaetter.get(id) ?? blaetter.set(id, new Knoten("div")).get(id) }};
let auffrischen = null, tagHeute = null, offen = "";
let gefragt = 0;
function heute() {{ gefragt += 1; return tagHeute; }}
function ikon() {{ return Object.assign(new Knoten("svg"), {{ className: "ikon" }}); }}
function farbeAnlegen(e) {{ return e; }}
function hausaufgabenBeschriftung() {{ return "Hausaufgabe"; }}
function statusteil() {{ return new Knoten("div"); }}
function statusAnzeigeAnmelden(id, neu) {{ auffrischen = neu; }}
function blattOeffnen(id) {{ offen = id; }}
// Wie die Web App: ändern, dann melden. Den Haken setzt nur sein eigener Zuhörer (R-BU8-06).
function statusSetzen(vorhaben, neu) {{ Object.assign(vorhaben, neu); auffrischen(vorhaben); }}
const lese = (k) => {{
  if (k.className === "statushinweis") return "(" + k.textContent.split(" ").slice(0, 3).join(" ") + " …)";
  if (k.className === "hakenknopf") return k.attribute["aria-pressed"] === "true" ? "[x]" : "[ ]";
  if (k.className === "nur-vorlesen") return "";
  const text = k.kinder.length ? k.kinder.map(lese).join(k.className === "liste" ? " | " : " ") : k.textContent;
  return text.replace(/\\s+/g, " ").trim();
}};
function laden(felder, tag) {{
  const p = planungPruefen(JSON.parse(`{{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,{HEUTEKLASSEN},${{felder}}}}`));
  const wochen = wochenListe(p.startISO, p.wochen), lagen = wochen.map((w) => lage(p, w));
  Object.assign(zustand, {{ planung: p, wochen, lagen, schulwochen: schulwochen(p, wochen, lagen) }});
  tagHeute = tagAusISO(tag);
}}
const ausgabe = [];
for (const [name, tag, felder] of {json.dumps([f[:3] for f in faelle], ensure_ascii=False)}) {{
  laden(felder, tag);
  tageslisteZeigen();
  const inhalt = document.getElementById("tagesliste-inhalt"), unter = document.getElementById("tagesliste-unter");
  const werte = {{ unter: unter.textContent, kaesten: JSON.stringify(inhalt.kinder.map(lese)) }};
  const vorlesen = () => JSON.stringify(inhalt.alle("tagesstunde").flatMap((zeile) => [zeile.attribute["aria-label"]].concat(
    zeile.alle("tagesposten").flatMap((p) => [p.alle("hakenknopf")[0].attribute["aria-label"],
      p.alle("nur-vorlesen")[0]?.textContent + p.alle("zwei")[0].kinder.find((k) => k.tagName === "b").textContent]))));
  // Ein Klick auf jeden Haken: Zeile und Unterzeile folgen, auch unter einer Stunde (C9).
  werte.vorlesen = vorlesen();
  for (const haken of inhalt.alle("hakenknopf")) haken.hoerer.click();
  werte.vorlesenDanach = vorlesen();  // die Klasse am Knopf übersteht das neue Zeichnen (R-BU8N-02)
  werte.danach = inhalt.kinder.map(lese).join(" ").includes("[ ]") ? "ein Haken fehlt" : unter.textContent.split(" · ").pop();
  ausgabe.push([name, werte]);
}}
for (const [name, tag, plan] of {json.dumps([f[:3] for f in KLASSENSTUNDEN], ensure_ascii=False)}) {{
  laden(`"stundenplan":{{${{plan}}}}`, tag);
  offen = ""; gefragt = 0; klassenZeigen();  // das Blatt selbst, nicht nur die Funktion: die Zeilen der ersten Klasse (R-BU8-06)
  const erste = document.getElementById("klassen-inhalt").alle("listenposten")[0];
  const satz = erste.alle("zwei")[0].kinder[1].textContent.split(" · ").pop();
  const reihe = erste.alle("tag").filter((k) => k.title.endsWith("Unterrichtstag")).map((k) => k.textContent).join(" ");
  ausgabe.push([name, {{ zeilen: JSON.stringify(erste.alle("klassenstunde").map((k) => k.textContent)), offen, satz, reihe, gefragt }}]);
}}
for (const [name, plan, woche, datum] of {json.dumps([f[:4] for f in VORHABENTAGE], ensure_ascii=False)}) {{
  laden(`"stundenplan":{{${{plan}}}},"eintraege":[{{"id":"e1","klasseId":"k1","woche":${{woche}},"titel":"e1","datum":"${{datum}}"}}]`, "2026-08-18");
  offen = ""; vorhabenZeigen(zustand.planung.eintraege[0], zustand.planung.klassen[0]);
  const blatt = document.getElementById("vorhaben-inhalt");
  ausgabe.push([name, {{ offen, satz: blatt.alle("hinweis")[0].textContent,
    reihe: blatt.alle("tag").filter((k) => k.title.endsWith("Unterrichtstag")).map((k) => k.textContent).join(" ") }}]);
}}
print(JSON.stringify(ausgabe));
"""
    kurz = lambda werte: json.dumps(werte, ensure_ascii=False, separators=(",", ":"))
    soll = [(name, {"unter": unter, "kaesten": kurz(kaesten), "danach": "0 offen" if " offen" in unter else unter.split(" · ")[-1]}
             | ({"vorlesen": kurz(HEUTEVORLESEN), "vorlesenDanach": kurz(HEUTEVORLESEN)} if name.startswith("C3: Jedes") else {}))
            for name, _, _, unter, kaesten in faelle]
    fehler = faelleAuswerten(probe, soll + [(name, {"zeilen": kurz(zeilen), "offen": "blatt-klassen", "reihe": tage, "gefragt": 1,
               "satz": "Unterrichtstage: " + tage.replace(" ", ", ") if tage else "keine Unterrichtstage hinterlegt"})
              for name, _, _, zeilen, tage in KLASSENSTUNDEN]
             + [(name, {"offen": "blatt-vorhaben", "reihe": tage, "satz": satz}) for name, _, _, _, tage, satz in VORHABENTAGE], "Blatt")
    return fehler


def main() -> int:
    stolperstein = linkfallGefunden()
    if stolperstein:
        print(f"Fall \u201e{stolperstein}\u201c traegt Weblinks. `jsc` kennt kein "
              "`URL`; `linkPruefen` wiese dort jede Adresse ab, und der Fall "
              "waere gruen, ohne etwas zu belegen. Linkfaelle gehoeren nach "
              "ModellPruefungen.swift und an den Browser.")
        return 1
    if not JSC.exists():
        print(f"jsc nicht gefunden: {JSC}")
        return 1
    if not HTML.exists():
        print(f"Web App nicht gefunden: {HTML}")
        return 1
    rumpf = pruefhilfen.skript(HTML)

    # Von den Farbtafeln bis zum Leser: Alles dazwischen sind Deklarationen.
    teil = pruefhilfen.abschnitt(rumpf, "const GRUNDFARBEN", "planungPruefen")

    faelle = [[name, roh, erwartet] for name, roh, erwartet in FAELLE]
    probe = teil + f"""
const FAELLE = {json.dumps(faelle, ensure_ascii=False)};
const ABFRAGEN = {json.dumps(ABFRAGEN, ensure_ascii=False)};
const ausgabe = [];
for (const [name, roh, erwartet] of FAELLE) {{
  const werte = {{}};
  try {{
    const p = planungPruefen(roh);
    for (const feld of Object.keys(erwartet)) {{
      const ausdruck = ABFRAGEN[feld];
      if (!ausdruck) {{ werte[feld] = "unbekannter Wert " + feld; continue; }}
      werte[feld] = Function("p", "return (" + ausdruck + ");")(p);
    }}
  }} catch (fehler) {{
    werte.fehler = String((fehler && fehler.nachricht) || fehler);
  }}
  ausgabe.push([name, werte]);
}}
print(JSON.stringify(ausgabe));
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as datei:
        datei.write(probe)
        pfad = Path(datei.name)
    try:
        lauf = jsc_laufen(pfad)
    finally:
        pfad.unlink(missing_ok=True)
    if lauf.returncode != 0:
        print("jsc meldet einen Fehler:")
        print((lauf.stdout + lauf.stderr)[-2000:])
        return 1

    ergebnisse = dict(json.loads(lauf.stdout))
    fehler = 0
    for name, _roh, erwartet in FAELLE:
        ist = ergebnisse.get(name, {"fehler": "kein Ergebnis"})
        if "fehler" in erwartet:
            # Erwartet ist die Ablehnung — mit dem Satz der App darin.
            abweichend = ([] if erwartet["fehler"] in str(ist.get("fehler", ""))
                          else [f"fehler: erwartet {erwartet['fehler']!r}, gelesen {ist.get('fehler')!r}"])
        else:
            abweichend = [f"{feld}: erwartet {soll!r}, gelesen {ist.get(feld)!r}"
                          for feld, soll in erwartet.items() if ist.get(feld) != soll]
            if "fehler" in ist:
                abweichend.append("Ausnahme: " + str(ist["fehler"]))
        if abweichend:
            fehler += 1
            print(f"  ABWEICHUNG {name}")
            for zeile in abweichend:
                print(f"              {zeile}")
        else:
            print(f"  stimmt    {name}")

    fehler += statusFaelleLaufen(rumpf, teil)
    fehler += kommentarFaelleLaufen(rumpf, teil)
    fehler += merkFaelleLaufen(rumpf)
    fehler += schreibFaelleLaufen(rumpf)
    fehler += ausgabeFaelleLaufen(rumpf)
    fehler += markenFaelleLaufen(rumpf)
    fehler += statusdateiFaelleLaufen(HTML.read_text(encoding="utf-8"), rumpf, teil)
    fehler += groessenFaelleLaufen(rumpf, teil)
    fehler += nachfassFaelleLaufen(rumpf, teil)
    fehler += wiederaufnahmeFaelleLaufen(rumpf)
    fehler += dateiOeffnenFaelleLaufen(rumpf)
    fehler += huellenFaelleLaufen(rumpf)
    fehler += blattFaelleLaufen(rumpf, HTML.read_text(encoding="utf-8"))
    fehler += wechselFaelleLaufen(rumpf)
    fehler += sperrFaelleLaufen(rumpf)
    fehler += bewegungFaelleLaufen(rumpf)
    fehler += sitzungsgrenzeFaelleLaufen(rumpf, teil)
    fehler += darstellungPruefen(HTML.read_text(encoding="utf-8"), rumpf)
    fehler += seitensaetzePruefen(HTML.read_text(encoding="utf-8"), rumpf)
    fehler += stutzFaelleLaufen(rumpf)
    fehler += sichernFaelleLaufen(rumpf)
    fehler += fremdFaelleLaufen(rumpf)
    fehler += anzeigeFaelleLaufen(rumpf)
    fehler += schliessFaelleLaufen(rumpf)
    fehler += verlassenFaelleLaufen(rumpf)
    fehler += zeitstempelformGleich(rumpf)
    fehler += heuteFaelleLaufen(rumpf, teil)
    fehler += heuteBlattLaufen(rumpf, teil)

    gesamt = (len(FAELLE) + len(STATUSFAELLE) + len(OEFFNENFAELLE) + len(KOMMENTARFAELLE) + len(MERKFAELLE)
              + len(SCHREIBFAELLE) + len(AUSGABEFAELLE) + len(MARKENFAELLE) + len(STATUSDATEIFAELLE) + len(NACHFASSFAELLE) + len(WIEDERAUFNAHMEFAELLE) + len(DATEIOEFFNENFAELLE) + len(HUELLENFAELLE) + len(BLATTFAELLE) + len(WECHSELFAELLE) + len(SPERRFAELLE) + len(BEWEGUNGSFAELLE) + len(SITZUNGSFAELLE) + len(GROESSENFAELLE)
              + len(DARSTELLUNGSFAELLE) + len(STILREGELN) + len(SEITENSAETZE) + len(STATUSWORTLAUTE)
              + 2 + len(STUTZFAELLE) + len(SICHERNFAELLE) + len(FREMDFAELLE) + len(SCHLIESSFAELLE) + len(VERLASSENFAELLE) + 1
              + len(ANZEIGEFAELLE) + len(HEUTEFAELLE) + len(HEUTEBLATT) + len(KLASSENSTUNDEN) + len(VORHABENTAGE))
    if fehler:
        print(f"\n{fehler} von {gesamt} Faellen weichen vom Leser der App ab.")
        return 1
    print(f"\n{GELUNGEN} ({len(FAELLE)} Faelle, dazu {len(STATUSFAELLE)} zur Fassung der Statusdatei, "
          f"{len(OEFFNENFAELLE)} zur Schranke vor dem Lesen, {len(KOMMENTARFAELLE)} zum Kommentar, "
          f"{len(MERKFAELLE)} zum Merken und "
          f"{len(SCHREIBFAELLE)} zum Schreiben in die Zieldatei, {len(AUSGABEFAELLE)} zu Dateiwähler und Teilen-Blatt, "
          f"{len(MARKENFAELLE)} zur Marke des Ausweich-Downloads, {len(STATUSDATEIFAELLE)} zum Verbinden der Statusdatei, {len(NACHFASSFAELLE)} zum Nachfassen dazu, "
          f"{len(WIEDERAUFNAHMEFAELLE)} zur Wiederaufnahme und "
          f"{len(DATEIOEFFNENFAELLE)} zum Öffnen einer Datei, {len(HUELLENFAELLE)} zur Hülle der Sitzung, {len(BLATTFAELLE)} zum Passphrase-Blatt, {len(WECHSELFAELLE)} zum Wechsel des Schutzes, {len(SPERRFAELLE)} zur Sperre je Planung, {len(BEWEGUNGSFAELLE)} zu „Bewegung reduzieren“, {len(SITZUNGSFAELLE)} zur Sitzungsgrenze, {len(GROESSENFAELLE)} zur Größe der Statusdatei; dazu {len(DARSTELLUNGSFAELLE) + len(STILREGELN)} zur "
          f"Darstellung der Vorbereitung und der Öffnen-Meldung, {len(SEITENSAETZE) + len(STATUSWORTLAUTE)} zu Sätzen "
          f"der Seite im ganzen Wortlaut; aus der Review vom 25.11.2026 {1 + len(STUTZFAELLE)} zum "
          f"Stutzen, {len(SICHERNFAELLE)} zum Sichern mit offenem Feld, {len(FREMDFAELLE)} zum Stand aus einer neueren "
          f"Fassung, {len(SCHLIESSFAELLE)} zum geschlossenen Passphrase-Blatt, {len(VERLASSENFAELLE) + 1} zum Verlassen der "
          f"Seite und 1 zur Form des Zeitstempels; seit 2.9.8 {len(ANZEIGEFAELLE)} zur Anzeige fremder Texte)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
