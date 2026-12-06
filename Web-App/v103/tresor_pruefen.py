#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Dominik Kluge
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Prüfvektoren für den Tresor — derselbe Behälter, von beiden Seiten geöffnet.

Die App (`Dienste/Tresor.swift`) und die Web App (`kopfLesen`, `entwickeln`,
`behaelterOeffnen`, `behaelterVersiegeln` …) müssen denselben verschlüsselten
Behälter lesen und schreiben — Passphrase über PBKDF2-HMAC-SHA256, der
Wiederherstellungsschlüssel über HKDF, die Nutzlast über AES-256-GCM, die
Zusatzdaten als kurze feste Zeichenketten. Zwei Stellen, an denen die beiden
Fassungen stumm auseinanderlaufen könnten: die NFC-Normalisierung der
Passphrase und die Base64/Hex-Kodierung der Felder. `jsc` kennt kein
`crypto.subtle`; die Seite der Web App läuft deshalb nur im echten Browser.

Dieses Skript liefert beides:

* die App-Seite als kleines Programm — `Tresor.swift`, `Ablage.swift`,
  `Modell/Pruefuhr.swift` und `Modell/Satzbausteine.swift` der
  App werden mit `swiftc` übersetzt (sie hängen an nichts als Foundation,
  CryptoKit, Security und LocalAuthentication);
* eine Probeseite `tresor_probe.html`, die die Tresor-Funktionen der Web App
  (per Klammerzählung aus der HTML gezogen) mit eingebetteten Vektoren im
  Browser laufen lässt, jedes Ergebnis groß auf den Schirm schreibt und einen
  von der Web App versiegelten Statusbehälter zum Gegenlesen anbietet.

  python3 tresor_pruefen.py --erzeugen ORDNER            Vektoren mit der App-Seite schreiben
  python3 tresor_pruefen.py --oeffnen DATEI --passphrase         fragt verdeckt nach der Passphrase
  python3 tresor_pruefen.py --oeffnen DATEI --wiederherstellung  fragt nach dem Schlüssel
  python3 tresor_pruefen.py --kopf DATEI [--ziel ablage|kopie|export]   den Kopf ohne Schlüssel prüfen
  python3 tresor_pruefen.py --probe ORDNER               Probeseite aus den Vektoren in ORDNER bauen

Passphrase und Wiederherstellungsschlüssel kommen nie auf die Kommandozeile
(`ps`, Shell-Verlauf): Im Terminal fragt das Skript verdeckt (getpass), sonst
liest es eine Zeile von stdin — `echo "$WORT" | python3 tresor_pruefen.py
--oeffnen DATEI --passphrase`. An das Swift-Werkzeug geht das Geheimnis über
eine Pipe. `--ziel` sagt, wofür der Kopf steht: Die Ablage darf die Wicklung
dieses Macs tragen, Kopie und Export nicht; der Export nur Passphrase und
Wiederherstellung. Braucht `swiftc` (Xcode). Die Probeseite verlangt einen
sicheren Kontext (http://localhost oder https). Ergebnis: Exit 0/1.
"""

import argparse
import base64
import getpass
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import pruefhilfen

HIER = Path(__file__).resolve().parent
HTML = HIER / "unterrichtsplanung-ansicht.html"
DIENSTE = HIER.parent.parent / "macOS-App" / HIER.name / "Quellen" / "Unterrichtsplanung" / "Dienste"
PASSPHRASE = "Ein Satz, den man behält — mit ä und ß"

# Rückgabe von tresor_cli, wenn der Tresor einen Behälter abweist (v93, E1071): ein gewollter Prüffall, kein Absturz —
# muss zu `exit(3)` im Hauptprogramm von `CLI` passen; jeder andere geworfene Fehler endet dort mit 4. Bis 2.6.1 reichte das
# Hauptprogramm den Fehler ungefangen nach oben: Die Swift-Laufzeit beendete es bei jeder Saat mit einem Trap (Rückgabe
# −5); macOS schrieb dazu, wenn nicht gedrosselt, einen Absturzbericht.
ABGEWIESEN = 3
# Jeder andere geworfene Fehler, auch ein Lesefehler der Eingabe (R1-01), endet mit 4; ein Aufruf mit unbekanntem Befehl oder
# zu wenigen Argumenten mit 2 (R1-02). Alle drei stehen als `exit(…)` in `CLI` — `rueckgabenAbgleichen` hält beide Seiten
# zusammen (R1-05).
GESCHEITERT = 4
FALSCHER_AUFRUF = 2

CLI = r'''
import CryptoKit
import Foundation

// Ein Lesefehler wirft und endet als „gescheitert“ (Rückgabe 4) — bis v93 wurde er still zu leeren Daten (R1-01).
func lesen(_ pfad: String) throws -> Data { try Data(contentsOf: URL(fileURLWithPath: pfad)) }
func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }
func sha(_ d: Data) -> String { hex(Data(SHA256.hash(data: d))) }
func aus(_ zeilen: [String: Any]) throws {
    let daten = try JSONSerialization.data(withJSONObject: zeilen, options: [.sortedKeys])
    print(String(decoding: daten, as: UTF8.self))
}

// Keine Enklave in einem Werkzeug: Der Prüfstand-Riegel der App greift über die Umgebung.
setenv("PLANUNGSORDNER", "/nirgends", 1)
// Das Geheimnis kommt über die Pipe, nie über die Kommandozeile.
func geheimnis() -> String { readLine(strippingNewline: true) ?? "" }
let args = CommandLine.arguments
// Ein abgewiesener Behälter ist ein gewollter Prüffall (v93, E1071): Meldung nach stderr, Rückgabe 3 (= ABGEWIESEN in
// tresor_pruefen.py), jeder andere Fehler Rückgabe 4 — nie ein ungefangener Fehler auf oberster Ebene, den die
// Swift-Laufzeit mit einem Trap beendet (dazu oft ein Absturzbericht).
// Zu wenige Argumente enden mit Rückgabe 2, nie mit einem Trap beim Index (R1-02).
let mindestens = ["erzeugen": 4, "oeffnen": 4, "kopf": 3]
if args.count < 2 || args.count < (mindestens[args[1]] ?? 2) {
    FileHandle.standardError.write(Data("zu wenige Argumente: \(args.dropFirst().joined(separator: " "))\n".utf8))
    exit(2)
}
do {
switch args[1] {
case "erzeugen":
    let klartext = try lesen(args[2])
    let ziel = args[3]
    let passphrase = geheimnis()
    let t = Tresor.neu()
    try t.passphraseSetzen(passphrase)
    let blatt = try t.wiederherstellungAnlegen()
    try t.versiegeln(klartext, inhalt: .planung, ziel: .kopie)
        .write(to: URL(fileURLWithPath: ziel + "/planung.json"))
    try t.versiegeln(klartext, inhalt: .planung, ziel: .export)
        .write(to: URL(fileURLWithPath: ziel + "/export.json"))
    let status = Data("{\"typ\":\"unterrichtsplanung-status\",\"version\":1,\"eintraege\":{}}".utf8)
    try t.versiegeln(status, inhalt: .status, ziel: .kopie)
        .write(to: URL(fileURLWithPath: ziel + "/status.json"))
    // Köpfe der übrigen Inhalte der Ablage (B70, v80): Sitzpläne, Jahresdatei,
    // Archiv — und die Jahresdatei als Export. Kein Inhalt, nur die Form.
    let koepfe = ziel + "/koepfe"
    try FileManager.default.createDirectory(atPath: koepfe, withIntermediateDirectories: true)
    let kurz = Data("{}".utf8)
    try t.versiegeln(kurz, inhalt: .sitzplaene, ziel: .ablage).write(to: URL(fileURLWithPath: koepfe + "/sitzplaene.json"))
    try t.versiegeln(kurz, inhalt: .lernende, ziel: .ablage).write(to: URL(fileURLWithPath: koepfe + "/lernende.json"))
    try t.versiegeln(kurz, inhalt: .archiv, ziel: .ablage).write(to: URL(fileURLWithPath: koepfe + "/archiv.json"))
    try t.versiegeln(kurz, inhalt: .lernende, ziel: .export)
        .write(to: URL(fileURLWithPath: koepfe + "/lernende-export.json"))
    // Die Saat der Lernendenverwaltung (v80, AP6): Jahresdatei und Archiv,
    // als Klartext übergeben, unter demselben Schlüssel versiegelt.
    if args.count > 5 {
        try t.versiegeln(lesen(args[4]), inhalt: .lernende, ziel: .ablage)
            .write(to: URL(fileURLWithPath: ziel + "/lernende.json"))
        try t.versiegeln(lesen(args[5]), inhalt: .archiv, ziel: .ablage)
            .write(to: URL(fileURLWithPath: ziel + "/archiv.json"))
    }
    try aus(["kennung": t.kennungHex, "wiederherstellung": blatt, "passphrase": passphrase,
         "runden": Tresor.rundenStandard, "klartextSHA256": sha(klartext), "klartextBytes": klartext.count])
case "oeffnen":
    let kopf = try Tresor.kopfLesen(lesen(args[2]))
    let wort = geheimnis()
    let t = args[3] == "passphrase"
        ? try Tresor.oeffnen(kopf: kopf, passphrase: wort)
        : try Tresor.oeffnen(kopf: kopf, wiederherstellung: wort)
    let klar = try t.oeffnen(kopf: kopf)
    if args.count > 4 { try klar.write(to: URL(fileURLWithPath: args[4])) }
    try aus(["inhalt": kopf.inhalt, "kennung": kopf.kennungHex, "sha256": sha(klar), "bytes": klar.count,
         "wicklungen": kopf.wicklungen.map(\.art)])
case "kopf":
    let kopf = try Tresor.kopfLesen(lesen(args[2]))
    try aus(["inhalt": kopf.inhalt, "kennung": kopf.kennungHex, "version": kopf.version,
         "wicklungen": kopf.wicklungen.map(\.art), "chiffratBytes": kopf.daten.count])
default:
    FileHandle.standardError.write(Data("unbekannt: \(args[1])\n".utf8))
    exit(2)
}
} catch let fehler as Tresorfehler {
    FileHandle.standardError.write(Data("abgewiesen: \(String(describing: fehler))\n".utf8))
    exit(3)
} catch {
    FileHandle.standardError.write(Data("gescheitert: \(String(describing: error))\n".utf8))
    exit(4)
}
'''


def laufen(befehl: list, frist: int, **weiteres) -> subprocess.CompletedProcess:
    """Ein Kindprozess mit Frist in Sekunden — ein haengender Lauf haelt die Pruefung nicht ewig (B15)."""
    try:
        return subprocess.run(befehl, capture_output=True, text=True, timeout=frist, **weiteres)
    except subprocess.TimeoutExpired:
        raise SystemExit(f"{Path(befehl[0]).name} antwortete nicht binnen {frist} s — Pruefung abgebrochen")


def cli_bauen(arbeitsordner: Path) -> Path:
    """Übersetzt Tresor.swift, Ablage.swift, Modell/Pruefuhr.swift und Modell/Satzbausteine.swift samt
    Hauptprogramm."""
    ziel = arbeitsordner / "tresor_cli"
    if ziel.exists():
        return ziel
    # `Ablage` fragt die Modellschicht, ob dieser Prozess ein Prüfziel ist
    # (`Pruefziel.ja`) — die eine Regel, die auch die `Pruefuhr` braucht —,
    # und setzt ihre Gründe mit den Satzbausteinen (`alsGrund`).
    quellen = [DIENSTE / "Tresor.swift", DIENSTE / "Ablage.swift",
               DIENSTE.parent / "Modell" / "Pruefuhr.swift",
               DIENSTE.parent / "Modell" / "Satzbausteine.swift"]
    for q in quellen:
        if not q.exists():
            raise SystemExit(f"Quelle der App nicht gefunden: {q}")
    haupt = arbeitsordner / "main.swift"
    haupt.write_text(CLI, encoding="utf-8")
    befehl = ["swiftc", "-O", "-swift-version", "6", "-target", "arm64-apple-macosx26.0",
              "-module-name", "TresorCLI", *map(str, quellen), str(haupt), "-o", str(ziel)]
    lauf = laufen(befehl, frist=600)
    if lauf.returncode != 0:
        raise SystemExit("swiftc scheiterte:\n" + lauf.stderr)
    return ziel


def cli(arbeitsordner: Path, *args: str, geheimnis: str = "") -> dict:
    """Das Geheimnis geht über stdin an das Werkzeug — nie als Argument."""
    lauf = laufen([str(cli_bauen(arbeitsordner)), *args], frist=120, input=geheimnis + "\n")
    if lauf.returncode != 0:
        raise SystemExit("tresor_cli scheiterte: " + (lauf.stderr or lauf.stdout).strip())
    return json.loads(lauf.stdout.strip().splitlines()[-1])


def geheimnisLesen(frage: str) -> str:
    """Verdeckt im Terminal, sonst eine Zeile von stdin."""
    if sys.stdin.isatty():
        return getpass.getpass(frage)
    return sys.stdin.readline().rstrip("\n")


def rueckgabenAbgleichen() -> None:
    """Die Rückgaben von `tresor_cli` stehen zweimal — als Namen hier und als `exit(…)` im Hauptprogramm (R1-05)."""
    for name, wert in (("ABGEWIESEN", ABGEWIESEN), ("GESCHEITERT", GESCHEITERT), ("FALSCHER_AUFRUF", FALSCHER_AUFRUF)):
        if f"exit({wert})" not in CLI:
            raise SystemExit(f"tresor_pruefen.py: {name} = {wert}, aber `exit({wert})` fehlt im Hauptprogramm von CLI")


def cli_scheitern_befund(arbeitsordner: Path, erwartet: str, *args: str, rueckgabe: int = ABGEWIESEN) -> str:
    """Ein Aufruf, der scheitern muss — mit der erwarteten Rückgabe und dem Wortlaut. → leer oder der Befund.
    stdin ist leer: Ein Fall, der ein Geheimnis läse, wartet nie auf das Terminal (R1-04)."""
    lauf = laufen([str(cli_bauen(arbeitsordner)), *args], frist=120, input="")
    if lauf.returncode == 0:
        return f"tresor_cli hat angenommen, was es abweisen muss: {args}"
    if lauf.returncode != rueckgabe:
        art = (f"Signal {-lauf.returncode}, etwa ein Trap" if lauf.returncode < 0
               else "abgewiesen, ein Tresorfehler" if lauf.returncode == ABGEWIESEN
               else "gescheitert, kein Tresorfehler" if lauf.returncode == GESCHEITERT
               else "Aufruf abgewiesen" if lauf.returncode == FALSCHER_AUFRUF else "eine andere Rückgabe")
        return (f"tresor_cli weist ab, aber nicht sauber: Rückgabe {lauf.returncode} statt {rueckgabe} ({art}) — "
                + (lauf.stderr or lauf.stdout).strip()[-300:])
    if erwartet not in (lauf.stderr + lauf.stdout):
        return f"tresor_cli weist ab, aber nicht mit „{erwartet}“: " + (lauf.stderr or lauf.stdout).strip()[-300:]
    return ""


def cli_muss_scheitern(arbeitsordner: Path, erwartet: str, *args: str) -> None:
    """Für Vektoren, die die App abweisen muss — mit dem erwarteten Wortlaut und der Rückgabe `ABGEWIESEN`."""
    befund = cli_scheitern_befund(arbeitsordner, erwartet, *args)
    if befund:
        raise SystemExit(befund)


def probeplanung() -> bytes:
    """Eine kleine, gültige Planung — mit Umlaut, einem Link und einer Korrektur."""
    p = {
        "typ": "unterrichtsplanung", "version": 2, "titel": "Prüfvektor 2026/27",
        "erstellt": "2026-09-04T12:00:00.000Z", "geaendert": "2026-09-04T12:00:00.000Z",
        "basis": "", "start": "2026-08-10", "wochen": 6, "ersterSchultag": "2026-08-10",
        "frei": [], "ferien": [], "sperrzeiten": [], "fachfarben": {},
        "klassen": [{"id": "k-1", "name": "G6a", "fach": "Informatik", "notiz": "",
                     "farbe": 0, "farbeManuell": False, "verwaltung": "", "curriculum": "",
                     "unterrichtstage": [1, 3]},
                    # Eine Sonderzeile (v69, E159): So sieht jede Runde die Zeile am Paket.
                    {"id": "k-2", "name": "Klassenleitung", "art": "klassenleitung", "fach": "G6a",
                     "notiz": "", "farbe": 0, "farbeManuell": False, "verwaltung": "",
                     "curriculum": "", "unterrichtstage": []}],
        "zellenfrei": [],
        "eintraege": [{"id": "e-1", "klasseId": "k-1", "woche": 1, "titel": "Bits und Bytes",
                       "text": "Zeichen, Daten, Information — mit ä, ö, ü und ß.",
                       "erledigt": False, "materialien": [], "links": [
                           {"titel": "3ducation", "url": "https://3ducation.org/"}],
                       "pruefung": False, "pruefungstag": "", "datum": "", "dringend": False,
                       "korrektur": False, "kommentar": "", "statusGeaendert": ""},
                      # Eine Korrektur: So liest jede Runde das Merkmal am Paket — aus
                      # dem Klartext (Lauf klick). Der Behälter führt sie auch; nach
                      # dem Entsperren liest derselbe Dateileser.
                      {"id": "e-2", "klasseId": "k-1", "woche": 2, "titel": "Test korrigieren",
                       "text": "", "erledigt": False, "materialien": [], "links": [],
                       "pruefung": False, "pruefungstag": "", "datum": "", "dringend": False,
                       "korrektur": True, "kommentar": "", "statusGeaendert": ""}],
    }
    return json.dumps(p, ensure_ascii=False, indent=2).encode("utf-8")


# ── Die Saat der Lernendenverwaltung (v80, AP6) ──────────────────────────
# Erfundene Namen, keine echten. Gebunden an die Probeplanung (Herkunft und
# Zeilen k-1 Informatik, k-2 Klassenleitung); dazu ein Vorjahr im Archiv und
# die IServ-Musterdatei des Nutzers (anonymisiert) samt einer schon
# vorhandenen und einer fehlerhaften Zeile — in der Form der echten Datei:
# UTF-8 mit BOM, Zeilenenden CRLF.
SAAT_PLANUNG_ERSTELLT = "2026-09-04T12:00:00.000Z"
SAAT_STEMPEL = "2026-09-04T12:05:00.000Z"
SAAT_NAMEN = [("Amira", "Yilmaz"), ("Ben", "Bauer"), ("Clara", "Çelik"), ("David", "Dietz"),
              ("Emil", "Ernst"), ("Fatma", "Özdemir"), ("Greta", "Groß"), ("Hannes", "Hübner"),
              ("Ida", "Iversen"), ("Jonas", "Jäger"), ("Klara", "König"), ("Luca", "Lange")]


def saat_lernende() -> dict:
    s = SAAT_STEMPEL
    personen = [{"id": f"l-{i + 1}", "vorname": v, "nachname": n, "angelegt": s, "geaendert": s, "archiviert": ""}
                for i, (v, n) in enumerate(SAAT_NAMEN)]
    alle = [p["id"] for p in personen]

    def gruppe(gid, name, fach, klasse):
        return {"id": gid, "name": name, "fach": fach, "art": "klasse", "mitglieder": alle,
                "zeilen": [{"planung": SAAT_PLANUNG_ERSTELLT, "klasseId": klasse}], "skalen": {},
                "halbjahreswechsel": "", "geaendert": s, "archiviert": ""}

    def anliegen(aid, art, titel, gruppe_id, betroffene, frist=""):
        return {"id": aid, "art": art, "titel": titel, "lerngruppe": gruppe_id, "betroffene": betroffene,
                "datum": "2026-09-07", "frist": frist, "notiz": "", "angelegt": s, "geaendert": s}

    def rueck(aid, lid, stand):
        return {"anliegen": aid, "lernender": lid, "stand": stand, "datum": "2026-09-09", "notiz": "", "geaendert": s}

    return {"typ": "unterrichtsplanung-lernende", "version": 1, "planung": SAAT_PLANUNG_ERSTELLT,
            "schuljahr": "2026/27", "erstellt": s, "geaendert": s, "lernende": personen,
            "lerngruppen": [gruppe("g-1", "G6a", "Informatik", "k-1"), gruppe("g-2", "G6a", "", "k-2")],
            "anliegen": [anliegen("m-1", "mitteilung", "Elternbrief Wandertag", "g-2", alle),
                         anliegen("m-2", "mitteilung", "Einverständnis Videoaufnahme", "g-1", alle),
                         anliegen("m-3", "massnahme", "Nacharbeit Arbeitsblatt 3", "g-1", ["l-4"], "2026-09-14")],
            "rueckmeldungen": [rueck("m-1", "l-1", "erledigt"), rueck("m-1", "l-2", "erledigt"),
                               rueck("m-1", "l-3", "abgelehnt")],
            "erfassung": [], "beurteilung": [], "verhalten": [], "leistungen": []}


def saat_archiv() -> dict:
    vorjahr = json.loads(probeplanung().decode("utf-8"))
    herkunft = "2025-08-01T08:00:00.000Z"
    vorjahr.update({"titel": "Prüfvektor 2025/26", "erstellt": herkunft, "geaendert": herkunft,
                    "start": "2025-08-11", "ersterSchultag": "2025-08-11", "eintraege": []})
    s = "2025-08-01T08:05:00.000Z"
    lernende = {"typ": "unterrichtsplanung-lernende", "version": 1, "planung": herkunft, "schuljahr": "2025/26",
                "erstellt": s, "geaendert": s,
                "lernende": [{"id": f"l-{i + 1}", "vorname": v, "nachname": n, "angelegt": s, "geaendert": s,
                              "archiviert": ""} for i, (v, n) in enumerate(SAAT_NAMEN[:3])],
                "lerngruppen": [{"id": "g-1", "name": "G5", "fach": "Informatik", "art": "klasse",
                                 "mitglieder": ["l-1", "l-2", "l-3"],
                                 "zeilen": [{"planung": herkunft, "klasseId": "k-1"}], "skalen": {},
                                 "halbjahreswechsel": "", "geaendert": s, "archiviert": ""}],
                "anliegen": [], "rueckmeldungen": [], "erfassung": [], "beurteilung": [],
                "verhalten": [], "leistungen": []}
    return {"typ": "unterrichtsplanung-archiv", "version": 1, "geaendert": "2026-08-10T08:00:00.000Z",
            "jahre": [{"id": "j-vorjahr-1", "schuljahr": "2025/26", "archiviert": "2026-08-10T08:00:00.000Z",
                       "planung": vorjahr, "lernende": lernende}]}


def saat_iserv() -> bytes:
    """Die Musterdatei des Nutzers (anonymisiert), Zeile für Zeile, dazu eine
    vorhandene Person (unverändert) und eine Zeile ohne Namen (übergangen) —
    mit BOM, CRLF, ohne Zeilenwechsel am Ende wie das Muster."""
    zeilen = ['Account;Vorname;Nachname;Status;"Erstellt am";"Erstellt von";Klasse/Information;E-Mail-Adresse']
    for i in (1, 2, 3):
        zeilen.append(f'vorname{i}.nachname{i};Vorname{i};Nachname{i};aktiviert;01.08.2026;"Administrator";'
                      f'Klasse1;vorname{i}.nachname{i}@iserv.de')
    zeilen.append('amira.yilmaz;Amira;Yilmaz;aktiviert;01.08.2026;"Administrator";G6a;amira.yilmaz@iserv.de')
    zeilen.append('ohne.namen;;;aktiviert;01.08.2026;"Administrator";G6a;ohne.namen@iserv.de')
    return "\ufeff".encode("utf-8") + "\r\n".join(zeilen).encode("utf-8")


def erzeugen(ordner: Path) -> int:
    ordner.mkdir(parents=True, exist_ok=True)
    klartext = ordner / "klartext.json"
    klartext.write_bytes(probeplanung())
    with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as arbeit:
        lernende_klar = Path(arbeit) / "lernende-klartext.json"
        archiv_klar = Path(arbeit) / "archiv-klartext.json"
        lernende_klar.write_text(json.dumps(saat_lernende(), ensure_ascii=False), encoding="utf-8")
        archiv_klar.write_text(json.dumps(saat_archiv(), ensure_ascii=False), encoding="utf-8")
        (ordner / "iserv-muster.csv").write_bytes(saat_iserv())
        ergebnis = cli(Path(arbeit), "erzeugen", str(klartext), str(ordner), str(lernende_klar), str(archiv_klar),
                       geheimnis=PASSPHRASE)
        # Gegenprobe mit derselben Seite: Passphrase und Wiederherstellung öffnen.
        for datei in ("planung.json", "export.json", "status.json"):
            kopf = cli(Path(arbeit), "kopf", str(ordner / datei))
            print(f"  {datei}: inhalt={kopf['inhalt']} wicklungen={kopf['wicklungen']}")
        # Der Vektor „Fassung ≠ 1“: derselbe Behälter mit einer Fassung, die es
        # nicht gibt — beide Seiten benennen ihn, keine öffnet ihn (die
        # Zusatzdaten tragen die Fassung aus dem Kopf).
        neuere = ordner / "neuere-fassung.json"
        neuere.write_text((ordner / "planung.json").read_text(encoding="utf-8")
                          .replace('"version":1,', '"version":2,', 1), encoding="utf-8")
        cli_muss_scheitern(Path(arbeit), "neueren Fassung", "kopf", str(neuere))
        print("  neuere-fassung.json: Fassung 2 — die App benennt sie und öffnet nicht")
        # Fehlerwege des Werkzeugs selbst (R1-01, R1-02): eine fehlende Eingabe ist kein Tresorfehler, zu wenige Argumente
        # kein Trap. Beide Fälle laufen, auch wenn der erste scheitert — der Befund nennt jeden.
        rueckgabenAbgleichen()
        befunde = [b for b in (
            cli_scheitern_befund(Path(arbeit), "gescheitert:", "kopf", str(ordner / "gibt-es-nicht.json"),
                                 rueckgabe=GESCHEITERT),
            cli_scheitern_befund(Path(arbeit), "zu wenige Argumente", "kopf", rueckgabe=FALSCHER_AUFRUF),
        ) if b]
        if befunde:
            raise SystemExit("\n".join(befunde))
        print("  Fehlerwege: fehlende Datei → Rückgabe 4, zu wenige Argumente → Rückgabe 2, kein Trap")
        # Die Ablage trägt auch Sitzpläne, Jahresdatei und Archiv, der Export auch
        # die Jahresdatei (B70, v80): Die Köpfe dieser Dateien müssen der Regel genügen, die
        # dieses Werkzeug für das Ziel anlegt — sonst nennte es einen gültigen
        # Behälter abweichend.
        for name, ziel in (("koepfe/sitzplaene.json", "ablage"), ("koepfe/lernende.json", "ablage"),
                           ("koepfe/archiv.json", "ablage"), ("koepfe/lernende-export.json", "export"),
                           ("lernende.json", "ablage"), ("archiv.json", "ablage")):
            if kopf_pruefen(ordner / name, ziel) != 0:
                print(f"  {name}: der Kopf genügt der Regel „{ziel}“ nicht — abgebrochen.")
                return 1
        mitPass = cli(Path(arbeit), "oeffnen", str(ordner / "planung.json"), "passphrase",
                      geheimnis=PASSPHRASE)
        mitBlatt = cli(Path(arbeit), "oeffnen", str(ordner / "export.json"), "wiederherstellung",
                       geheimnis=ergebnis["wiederherstellung"].lower())
    if mitPass["sha256"] != ergebnis["klartextSHA256"] or mitBlatt["sha256"] != ergebnis["klartextSHA256"]:
        print("Die App-Seite öffnet ihre eigenen Vektoren nicht — abgebrochen.")
        return 1
    (ordner / "vektoren.json").write_text(json.dumps(ergebnis, ensure_ascii=False, indent=2),
                                          encoding="utf-8")
    print(f"Vektoren geschrieben nach {ordner} (Kennung {ergebnis['kennung']}, "
          f"{ergebnis['runden']} Runden).")
    return 0


def oeffnen(datei: Path, mitPassphrase: bool, klartext_nach: Path | None) -> int:
    wort = geheimnisLesen("Passphrase: " if mitPassphrase else "Wiederherstellungsschlüssel: ")
    with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as arbeit:
        args = ["oeffnen", str(datei), "passphrase" if mitPassphrase else "wiederherstellung"]
        if klartext_nach:
            args.append(str(klartext_nach))
        ergebnis = cli(Path(arbeit), *args, geheimnis=wort)
    print(json.dumps(ergebnis, ensure_ascii=False))
    return 0


# Was ein Behälter je Ziel tragen darf — wie `Tresor.wicklungen(fuer:)`. Die
# Ablage trägt auch Sitzpläne (bis 1.9.8 fehlten sie hier, B70) sowie Jahresdatei
# und Archiv der Lernendenverwaltung; der Export auch die Jahresdatei (v80). Die
# Kopie außer Haus trägt nie Lernendendaten.
ZIELE = {
    "ablage": {"wicklungen": None,
               "inhalte": ("planung", "status", "rohdaten", "lesezeichen", "sitzplaene", "lernende", "archiv")},
    "kopie": {"wicklungen": ("passphrase", "wiederherstellung"), "inhalte": ("planung", "status")},
    "export": {"wicklungen": ("passphrase", "wiederherstellung"), "inhalte": ("planung", "lernende")},
}


def kopf_pruefen(datei: Path, ziel: str = "kopie") -> int:
    """Strukturell, ohne Schlüssel und ohne Swift: Was Python prüfen kann.
    `ziel` sagt, wofür der Behälter steht — die Ablage darf die Wicklung
    dieses Macs tragen (`enklave`) und den Inhalt `lesezeichen`, Kopie und
    Export nicht; unbekannte Arten trägt nur die Ablage (und die Kopie)."""
    regel = ZIELE[ziel]
    roh = datei.read_bytes()
    if not roh.startswith(b'{"typ":"unterrichtsplanung-tresor"'):
        print("  Hinweis: `typ` steht nicht vorne (die Web App schreibt es so, die App auch).")
    zerlegt = json.loads(roh.decode("utf-8"))
    fehler = []
    if zerlegt.get("typ") != "unterrichtsplanung-tresor":
        fehler.append("typ")
    # Genau die Zahl 1 — `True == 1` gilt in Python, im Behälter aber nicht.
    version = zerlegt.get("version")
    if type(version) is not int or version != 1:
        fehler.append("version (genau die Zahl 1)")
    if zerlegt.get("inhalt") not in regel["inhalte"]:
        fehler.append(f"inhalt (für {ziel}: {', '.join(regel['inhalte'])})")
    kennung = zerlegt.get("schluesselkennung", "")
    if not re.fullmatch(r"[0-9a-f]{32}", str(kennung)):
        fehler.append("schluesselkennung (32 Hexziffern, klein)")
    if zerlegt.get("verfahren") != "AES-256-GCM":
        fehler.append("verfahren")

    def b64(text, laenge=None):
        try:
            bytes_ = base64.b64decode(text, validate=True)
        except Exception:
            return None
        return bytes_ if laenge is None or len(bytes_) == laenge else None

    if b64(zerlegt.get("nonce", ""), 12) is None:
        fehler.append("nonce (12 Byte Base64 mit Auffüllung)")
    daten = b64(zerlegt.get("daten", ""))
    if daten is None or len(daten) < 16:
        fehler.append("daten (Base64, Chiffrat + 16 Byte)")
    wicklungen = zerlegt.get("wicklungen", [])
    if not isinstance(wicklungen, list) or len(wicklungen) > 4:
        fehler.append("wicklungen (Liste, höchstens 4)")
        wicklungen = wicklungen if isinstance(wicklungen, list) else []
    for w in wicklungen:
        art = w.get("art") if isinstance(w, dict) else None
        if not isinstance(art, str) or not art:
            fehler.append("wicklung ohne art")
            continue
        if regel["wicklungen"] is not None and art not in regel["wicklungen"]:
            fehler.append(f"{art}: für {ziel} nur {', '.join(regel['wicklungen'])}")
        if b64(w.get("nonce", ""), 12) is None or b64(w.get("umschlag", ""), 48) is None:
            fehler.append(f"{art}: nonce 12 Byte, umschlag 48 Byte")
        if art == "passphrase":
            if w.get("kdf") != "PBKDF2-HMAC-SHA256":
                fehler.append("passphrase: kdf")
            if not isinstance(w.get("runden"), int) or not 100_000 <= w["runden"] <= 10_000_000:
                fehler.append("passphrase: runden")
            if b64(w.get("salz", "")) is None or len(b64(w.get("salz", ""))) < 8:
                fehler.append("passphrase: salt (Feld salz)")
        if art == "wiederherstellung" and w.get("kdf") != "HKDF-SHA256":
            fehler.append("wiederherstellung: kdf")
    print(f"  {datei.name} ({ziel}): inhalt={zerlegt.get('inhalt')} "
          f"wicklungen={[w.get('art') for w in wicklungen if isinstance(w, dict)]} "
          f"chiffrat={len(daten) if daten else 0} B")
    for f in fehler:
        print("  ABWEICHUNG", f)
    return 1 if fehler else 0


# ── Die Probeseite ────────────────────────────────────────────────────

BLOECKE = ["class Planungsfehler", "function istObjekt", "function textwert",
           "function ganzzahl",
           "const TRESOR_TYP", "const TRESOR_VERSION", "const TRESOR_VERFAHREN",
           "const TRESOR_KDF_PASSPHRASE", "const TRESOR_KDF_WIEDERHERSTELLUNG",
           "const TRESOR_WICKLUNGEN_HOECHSTENS", "const TRESOR_WICKLUNG_TIEFE_HOECHSTENS",
           "const TRESOR_WICKLUNG_EINTRAEGE_HOECHSTENS", "const TRESOR_WICKLUNG_TEXT_HOECHSTENS",
           "const TRESOR_WICKLUNGEN_KOPIE", "function wicklungGueltig",
           "const TRESOR_RUNDEN_MINDESTENS", "const TRESOR_RUNDEN_HOECHSTENS",
           "const TRESOR_PASSPHRASE_MINDESTLAENGE", "const TRESOR_KENNUNG_LAENGE",
           "const TRESOR_WIEDERHERSTELLUNG_LAENGE", "const TRESOR_WIEDERHERSTELLUNG_ALPHABET",
           "const KODIERER", "const DEKODIERER",
           "function tresorMoeglich", "function istBehaelter", "function base64Zu",
           "function base64Von", "function hexVon", "function zusatz", "function kopfLesen",
           "function wicklung", "async function schluesselAusPassphrase",
           "async function schluesselAusWiederherstellung", "function wiederherstellungRoh",
           "async function entwickeln", "async function datenschluesselMitPassphrase",
           "async function datenschluesselMitWiederherstellung", "async function tresorAnlegen",
           "async function behaelterOeffnen", "async function behaelterVersiegeln"]


def probe_bauen(ordner: Path) -> int:
    skript = pruefhilfen.skript(HTML)
    teile = [pruefhilfen.block(skript, k) for k in BLOECKE]
    vektoren = json.loads((ordner / "vektoren.json").read_text(encoding="utf-8"))
    dateien = {name: (ordner / name).read_text(encoding="utf-8")
               for name in ("planung.json", "export.json", "status.json", "neuere-fassung.json")}
    seite = PROBE.replace("/*FUNKTIONEN*/", "\n\n".join(teile)) \
        .replace("/*VEKTOREN*/", json.dumps(vektoren, ensure_ascii=False)) \
        .replace("/*DATEIEN*/", json.dumps(dateien, ensure_ascii=False))
    ziel = ordner / "tresor_probe.html"
    ziel.write_text(seite, encoding="utf-8")
    print(f"Probeseite: {ziel} — über http://localhost oder https aufrufen; die Ergebnisse "
          "stehen groß auf der Seite, der versiegelte Status zum Gegenlesen im Textfeld.")
    return 0


PROBE = r'''<!DOCTYPE html>
<html lang="de"><head><meta charset="utf-8"><title>Tresor-Probe</title>
<style>
body { font: 16px/1.5 -apple-system, system-ui, sans-serif; margin: 24px; }
#ergebnis { font-size: 28px; line-height: 1.35; white-space: pre-wrap; }
#ergebnis .gut { color: #0f766e; } #ergebnis .schlecht { color: #b42318; font-weight: 700; }
textarea { width: 100%; height: 160px; font: 12px ui-monospace, monospace; }
</style></head><body>
<h1>Tresor-Probe</h1>
<div id="ergebnis">läuft …</div>
<h2>Von der Web App versiegelter Status (zum Gegenlesen mit tresor_pruefen.py --oeffnen)</h2>
<textarea id="status" readonly></textarea>
<script>
/*FUNKTIONEN*/

const VEKTOREN = /*VEKTOREN*/;
const DATEIEN = /*DATEIEN*/;
const zeilen = [];
// Über das Dokumentmodell, nie über innerHTML: Die Zeilen tragen Text aus
// den Vektoren und aus entsiegeltem Klartext.
function schreiben(gut, text) {
  const zeile = document.createElement("span");
  zeile.className = gut ? "gut" : "schlecht";
  zeile.textContent = (gut ? "✔ " : "✘ ") + text;
  zeilen.push(zeile);
  const ziel = document.getElementById("ergebnis");
  ziel.replaceChildren();
  zeilen.forEach((z, i) => { if (i > 0) ziel.append("\n"); ziel.append(z); });
}
async function sha(text) {
  const h = await crypto.subtle.digest("SHA-256", KODIERER.encode(text));
  return Array.from(new Uint8Array(h)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
(async () => {
  schreiben(window.isSecureContext, `isSecureContext = ${window.isSecureContext}, crypto.subtle = ${tresorMoeglich()}`);
  if (!tresorMoeglich()) return;
  try {
    const kopf = kopfLesen(JSON.parse(DATEIEN["planung.json"]));
    schreiben(kopf.kennung === VEKTOREN.kennung, `Kopf gelesen: Kennung ${kopf.kennung}, Wicklungen ${kopf.wicklungen.map((w) => w.art).join(", ")}`);
    const t0 = performance.now();
    const roh = await datenschluesselMitPassphrase(kopf, VEKTOREN.passphrase);
    const ms = Math.round(performance.now() - t0);
    schreiben(true, `Passphrase-Wicklung offen — PBKDF2 mit ${VEKTOREN.runden} Runden: ${ms} ms`);
    const tresor = await tresorAnlegen(roh, kopf);
    const klar = await behaelterOeffnen(kopf, tresor);
    const digest = await sha(klar);
    schreiben(digest === VEKTOREN.klartextSHA256, `Nutzlast entsiegelt: SHA-256 ${digest.slice(0, 16)}… (${klar.length} Zeichen) — erwartet ${VEKTOREN.klartextSHA256.slice(0, 16)}…`);
    // NFC: zerlegte Umlaute
    const zerlegt = VEKTOREN.passphrase.normalize("NFD");
    const roh2 = await datenschluesselMitPassphrase(kopf, zerlegt);
    schreiben(roh2.length === 32, "Dieselbe Passphrase in zerlegter Form (NFD) öffnet ebenfalls");
    try {
      await datenschluesselMitPassphrase(kopf, VEKTOREN.passphrase + "x");
      schreiben(false, "Falsche Passphrase hat geöffnet — das darf nicht sein");
    } catch (f) {
      schreiben(/passt nicht/.test(f.message), `Falsche Passphrase: „${f.message}“`);
    }
    const exportKopf = kopfLesen(JSON.parse(DATEIEN["export.json"]));
    const roh3 = await datenschluesselMitWiederherstellung(exportKopf, VEKTOREN.wiederherstellung.toLowerCase().replace(/-/g, " ").replace(/O/gi, "0"));
    const t3 = await tresorAnlegen(roh3, exportKopf);
    schreiben((await sha(await behaelterOeffnen(exportKopf, t3))) === VEKTOREN.klartextSHA256, "Wiederherstellungsschlüssel (klein, ohne Striche, 0 statt O) öffnet den Export");
    try {
      kopfLesen(JSON.parse(DATEIEN["neuere-fassung.json"]));
      schreiben(false, "Ein Behälter der Fassung 2 wurde gelesen — das darf nicht sein");
    } catch (f) {
      schreiben(/neueren Fassung/.test(f.message), `Fassung 2 benannt, nicht geöffnet: „${f.message}“`);
    }
    const statusKopf = kopfLesen(JSON.parse(DATEIEN["status.json"]));
    const statusKlar = await behaelterOeffnen(statusKopf, tresor);
    schreiben(JSON.parse(statusKlar).typ === "unterrichtsplanung-status", "Statusbehälter der App entsiegelt: " + statusKlar.slice(0, 60));
    const eigener = await behaelterVersiegeln(JSON.stringify({ typ: "unterrichtsplanung-status", version: 1, gespeichert: new Date().toISOString(), planungstitel: "Prüfvektor", eintraege: { "e-1": { erledigt: true, kommentar: "aus dem Browser — mit ä und ß", geaendert: new Date().toISOString() } } }), "status", tresor);
    document.getElementById("status").value = eigener;
    const eigenerKopf = kopfLesen(JSON.parse(eigener));
    const wieder = await behaelterOeffnen(eigenerKopf, tresor);
    schreiben(/aus dem Browser/.test(wieder) && eigener.startsWith('{"typ":"unterrichtsplanung-tresor"'), `Eigener Status versiegelt und wieder geöffnet (${eigener.length} Zeichen, Wicklungen ${eigenerKopf.wicklungen.map((w) => w.art).join(", ")})`);
    schreiben(true, "FERTIG");
  } catch (f) {
    schreiben(false, "Abbruch: " + (f && f.message ? f.message : f));
  }
})();
</script></body></html>
'''


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--erzeugen", metavar="ORDNER")
    p.add_argument("--oeffnen", metavar="DATEI")
    p.add_argument("--passphrase", action="store_true",
                   help="bei --oeffnen: die Passphrase verdeckt erfragen (oder von stdin lesen)")
    p.add_argument("--wiederherstellung", action="store_true",
                   help="bei --oeffnen: den Wiederherstellungsschlüssel erfragen (oder von stdin)")
    p.add_argument("--klartext", metavar="DATEI", help="bei --oeffnen: den Klartext dorthin schreiben")
    p.add_argument("--kopf", metavar="DATEI")
    p.add_argument("--ziel", choices=sorted(ZIELE), default="kopie",
                   help="bei --kopf: wofür der Behälter steht (Vorgabe: kopie)")
    p.add_argument("--probe", metavar="ORDNER")
    a = p.parse_args()
    if a.erzeugen:
        return erzeugen(Path(a.erzeugen))
    if a.oeffnen:
        if a.passphrase == a.wiederherstellung:
            raise SystemExit("--oeffnen braucht --passphrase oder --wiederherstellung (genau eines)")
        return oeffnen(Path(a.oeffnen), a.passphrase, Path(a.klartext) if a.klartext else None)
    if a.kopf:
        return kopf_pruefen(Path(a.kopf), a.ziel)
    if a.probe:
        return probe_bauen(Path(a.probe))
    p.print_help()
    return 2


if __name__ == "__main__":
    sys.exit(main())
