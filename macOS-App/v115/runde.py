#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Dominik Kluge
# SPDX-License-Identifier: GPL-3.0-or-later
"""Die Prüfstandsrunde am gebauten Paket — 58 Läufe an einer Probe-Kopie.

    python3 runde.py                 Runde am Paket dieses Fassungsordners
                                     (Paket/Unterrichtsplanung.app); Saat wird
                                     erzeugt; Protokoll nach Paket/Runde-<Stempel>/
    python3 runde.py --packen ZIEL   Rundenpaket für einen anderen Rechner (VM):
                                     ZIEL/Rundenpaket-<Fassung>-<Stufe>/ mit der
                                     fertigen Probe, saat/, diesem Skript, LIESMICH,
                                     Anleitung-VM.txt, Terminalbefehl.txt, PRUEFSUMMEN.txt
                                     und MANIFEST.txt (nach dem Siegeln, über alles) —
                                     im Gast wird nichts signiert
    python3 runde.py --laufen        im Rundenpaket: prüft zuerst jede Datei gegen
                                     MANIFEST.txt und die Signatur der Probe (sonst
                                     startet kein Prüfstand), dann Probe und Saat aus
                                     dem eigenen Ordner, Protokoll-<Rechner>-<Stempel>/
    python3 runde.py --selbsttest    die Bewertung eines Laufs an synthetischen
                                     Ausgaben prüfen (für pruefen.sh; enthält --syntax)
    python3 runde.py --syntax        nur die Form dieses Skripts

Rezept (seit v37, Routine je Fassung): Kopie des Pakets mit der Kennung
`org.3ducation.Unterrichtsplanung.probe`, Manifest ohne Umzugsquelle, ad hoc mit
den Berechtigungen neu gesiegelt; das Programm ist vor dem Umsignieren bytegleich
mit dem Paket (Prüfsumme im Protokoll). **Das echte Paket startet nie** — hier
nicht und im Gast nicht (E147). Vor dem Erststart im Container muss die Domäne
der Probe leer sein — eine eigene Zeile der Bilanz, Teil des Ergebnisses (E862).
Jeder Lauf allein, mit Abstand; Prüfordner
unterhalb des Containers der Probe (`Unterrichtsplanung --container`); Saat aus
`tresor_pruefen.py --erzeugen` (Passphrase und Schlüssel aus `vektoren.json`).
Jeder Prüfstand beginnt mit seiner Paketzeile (E128, E144) und endet — nach seiner
Abmeldung (N67-01 Rest, v69; vorher beendet hieße „ABGEBROCHEN <Name> ✗“; die
Gegenprobe der Runde verlangt dafür seit v70 alle Voraussetzungen ihres Szenarios,
N69-01) — mit „ENDE
<Name>“ (seit v68, N67-01: ein Lauf ohne Ende oder ohne Zusicherung besteht
nicht; ein gewollter Abbruch beweist sich mit der Zeile des Dienstes); jede rote
Zeile ist ein Befund (seit v66 kein „bekanntes ✗“ mehr). Auf jedem System gelten dieselben
58 Läufe und Erwartungen (E148, seit v106 zwei Messungen am Fenster zum ersten Klick in den Tabellen von „Lernende“ und zu einer Eingabe im Feld beim Bestätigen eines Blatts, E2154, E2158, E2166, E2167; seit v104 neun Läufe am Fenster zum nachgeholten Einsetzen, zum Hinweis beim Start und zu den Kürzeln im Sichern-Dialog, E1935, E2015, E2016; seit v86 die Übernahme einer versiegelten Planung auf einem frischen Mac, G3-06, und die Tour mit Lernendendaten, E850; seit v80 fünf der Lernendenverwaltung und vier Abbrüche des Schuljahreswechsels mit je zweitem Start, E306, E319; seit v84 drei Dialogläufe — Klartext, verschlüsselt mit und ohne Jahresdatei, E628, E632); was vom System abhängt — Rechner, Touch ID, die
Bedingung der Wicklung dieses Macs —, steht in der Bilanz, und die Erwartung an
die Bedingung folgt dem Gerät: ohne angelernte Finger „Anmeldepasswort“.
Das Rundenpaket beweist seine Unversehrtheit (seit v68, N67-02): `--packen`
schreibt nach dem Siegeln MANIFEST.txt (SHA-256 jeder Datei); `--laufen` prüft
jede Datei dagegen und die Signatur der Probe, bevor es die Quarantäne entfernt
oder etwas startet, und nennt die Prüfsumme des Manifests — sie muss der Zeile
„Manifest:“ im Packprotokoll auf dem Mac gleichen (der Vertrauensanker liegt
außerhalb des Pakets). Byteverschiedenheit und ein verify-Fehler beim Anlegen
der Probe brechen ab.
Braucht nur, was macOS mitbringt: python3, codesign, lsregister, xattr,
killall, pgrep, defaults, bioutil, sw_vers, sysctl, scutil, cp. Eine Probe über der Frist beendet `subprocess.run`
selbst — ohne `pkill -f` mit dem Pfad als Muster (R89-06, v90).
"""
import glob, hashlib, json, os, plistlib, shutil, subprocess, sys, time

KENNUNG = "org.3ducation.Unterrichtsplanung.probe"
LSREGISTER = ("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework"
              "/Support/lsregister")
NAME = "Unterrichtsplanung"
# Die Vorlage der Materialliste in Pruefungen/Vorlagen/ (ohne Endung), v71.
MATERIAL_VORLAGE = "inhalte-2026-12-28"
ABSTAND = 4
# Der Ende-Vertrag (v68, N67-01): Ein regulär beendeter Prüfstand druckt als
# Letztes „ENDE <Name>“ (der Delegat, beim Beenden); ein gewollter Abbruch
# (Exit 3) druckt stattdessen die Zeile des Dienstes — mit der Stelle, an der
# er geschah (N68-01, v69: die Runde verlangt vier Stellen und vergleicht sie)
# — und kein ENDE.
ENDE = "ENDE"
# Ein Prüfstand, der vor seinem Abschluss regulär beendet wird, hinterlässt
# statt ENDE diese Meldung (N67-01 Rest, v69) — mit ✗, denn er ist unvollständig.
ABGEBROCHEN = "ABGEBROCHEN"
ABBRUCHZEILE = "UEBERGANG_ABBRUCH: harter Abbruch nach"
# Die Zeile des Hakens `Pruefstaende.fruehesEndeFallsVerlangt` — „<Name> PRUEFSTAND_FRUEHES_ENDE: …“;
# die Gegenprobe verlangt sie genau einmal (N69-01, v70).
HAKENZEILE = "PRUEFSTAND_FRUEHES_ENDE:"

MANIFEST = "MANIFEST.txt"
ANLEITUNG = "Anleitung-VM.txt"
TERMINALBEFEHL = "Terminalbefehl.txt"
HIER = os.path.dirname(os.path.abspath(__file__))


# ── Hilfen ────────────────────────────────────────────────────────────────
def sha(pfad):
    h = hashlib.sha256()
    with open(pfad, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def befehl(*teile, **kw):
    return subprocess.run(list(teile), capture_output=True, text=True, **kw)


def plist(pfad):
    with open(pfad, "rb") as f:
        return plistlib.load(f)


def dateisumme(pfad):
    if os.path.islink(pfad):
        return hashlib.sha256(("link:" + os.readlink(pfad)).encode("utf-8")).hexdigest()
    return sha(pfad)


def manifestDateien(ordner):
    """Alle Dateien des Rundenpakets mit relativem Pfad — ohne das Manifest selbst,
    ohne Packprotokoll/ und Protokoll-*/ (entstehen beim Packen und im Gast), ohne
    __pycache__ und ohne .DS_Store (den legt der Finder beim Kopieren an). Ein
    Ordner, der sich nicht lesen lässt, ist ein Fehler (OSError), keine Lücke —
    os.walk übergeht ihn sonst still (R75-02, v76)."""
    treffer = []

    def lesefehler(fehler):
        raise fehler

    for wurzel, unterordner, dateien in os.walk(ordner, onerror=lesefehler):
        rel = os.path.relpath(wurzel, ordner)
        if rel == ".":
            unterordner[:] = [o for o in unterordner
                              if o != "Packprotokoll" and not o.startswith("Protokoll-") and o != "__pycache__"]
        for d in dateien:
            if d == ".DS_Store" or (rel == "." and d == MANIFEST):
                continue
            treffer.append(os.path.normpath(os.path.join(rel, d)))
    return sorted(treffer)


def manifestSumme(ordner):
    return sha(os.path.join(ordner, MANIFEST))


def manifestSchreiben(ordner):
    """Nach dem Siegeln: SHA-256 jeder Datei, eine Zeile je Datei. Liefert die
    Prüfsumme des Manifests — die kommt ins Packprotokoll und in die
    Release-Notiz, damit der Gast sie vergleichen kann."""
    zeilen = [f"{dateisumme(os.path.join(ordner, rel))}  {rel}" for rel in manifestDateien(ordner)]
    with open(os.path.join(ordner, MANIFEST), "w", encoding="utf-8") as f:
        f.write("\n".join(zeilen) + "\n")
    return manifestSumme(ordner)


def manifestPruefen(ordner):
    """Jede Datei gegen das Manifest: fehlend, anders, zusätzlich. → (ok, Gründe)."""
    pfad = os.path.join(ordner, MANIFEST)
    if not os.path.exists(pfad):
        return False, [f"{MANIFEST} fehlt"]
    erwartet = {}
    with open(pfad, encoding="utf-8") as f:
        for zeile in f:
            zeile = zeile.rstrip("\n")
            if zeile:
                summe, _, rel = zeile.partition("  ")
                erwartet[rel] = summe
    try:
        ist = manifestDateien(ordner)
    except OSError as fehler:
        return False, [f"{os.path.relpath(fehler.filename, ordner)}: nicht lesbar ({fehler.strerror})"]
    gruende = []
    for rel in ist:
        if rel not in erwartet:
            gruende.append(f"{rel}: zusätzlich")
        elif dateisumme(os.path.join(ordner, rel)) != erwartet[rel]:
            gruende.append(f"{rel}: anders")
    gruende += [f"{rel}: fehlt" for rel in erwartet if rel not in set(ist)]
    return not gruende, sorted(gruende)


def probePruefen(probe, verify=None):
    """`codesign --verify --strict` an der Probe → (ok, Text). `verify` ist für den
    Selbsttest einspritzbar."""
    if verify is None:
        def verify(pfad):
            r = befehl("codesign", "--verify", "--strict", pfad)
            return r.returncode, r.stderr
    code, text = verify(probe)
    return code == 0, text.strip()


def rechner():
    fassung = befehl("sw_vers", "-productVersion").stdout.strip()
    bau = befehl("sw_vers", "-buildVersion").stdout.strip()
    modell = befehl("sysctl", "-n", "hw.model").stdout.strip()
    return f"macOS {fassung} ({bau}), {modell}"


def touchIDEingerichtet():
    """Angelernte Finger, wie `bioutil` sie zählt — None, wenn nicht zu lesen."""
    r = befehl("bioutil", "-c")
    if r.returncode != 0:
        return None
    for zeile in r.stdout.splitlines():
        if "biometric template" in zeile:
            try:
                return int(zeile.split(":")[1].split()[0]) > 0
            except (IndexError, ValueError):
                return None
    return None


def cfprefsdBeenden():
    """cfprefsd dieses Nutzers beenden und warten, bis die beendeten Prozesse fort sind — beim Beenden schreibt es
    vermutlich seinen Zwischenstand (Annahme von E862, F46-01). Gewartet wird auf ihr Ende, höchstens 5 s; False, wenn
    einer bleibt. Das Urteil über die Domäne fällt danach `vorbedingungUrteil`, nicht diese Rückgabe."""
    def pids():
        return set(befehl("pgrep", "-x", "-U", str(os.getuid()), "cfprefsd").stdout.split())
    vorher = pids()
    befehl("killall", "cfprefsd")
    for _ in range(50):
        if not vorher & pids():
            return True
        time.sleep(0.1)
    return False


def domaeneLeerAus(rueckgabe):
    """Die Antwort von `defaults read` auf eine Domäne: leer, wenn es mit Rückgabe ≠ 0 endet — unabhängig vom Wortlaut,
    der sich mit macOS ändert (macOS 26 „Domain … does not exist“, macOS 27 „Error: Domain '…' not found.“; E863).
    Jeder andere Fehler zählt damit auch als leer; dagegen stehen die Zeugen „Datei liegt nicht“ und die Gegenprobe am
    beiseitegelegten Stück."""
    return rueckgabe != 0


def obersteSchluessel(ausgabe):
    """Die Schlüssel der obersten Ebene in der Ausgabe von `defaults read` — vier Leerzeichen eingerückt, ohne das
    umschließende Paar Anführungszeichen. Nur annähernd und nur für die Auskunft: Die Schlüssel stehen in der
    Schreibweise von `defaults` (Umlaut als \\\\U00fc, Anführungszeichen mit verdoppeltem Backslash), ein Schlüssel mit
    „ = “ erscheint gekürzt (E862-R4-01)."""
    def ohnePaar(k):
        return k[1:-1] if len(k) >= 2 and k[0] == k[-1] == '"' else k
    return {ohnePaar(z[4:].split(" = ")[0]) for z in ausgabe.splitlines()
            if z.startswith("    ") and not z.startswith("     ") and " = " in z}


def domaeneAuskunft(ausgabe, fehler):
    """Was `defaults read` noch zeigt: die Schlüssel der obersten Ebene, die der App zuerst — sonst die erste Zeile
    der Meldung ohne die Klammern (E862-R03, R2-06)."""
    schluessel = obersteSchluessel(ausgabe)
    eigen = sorted(s for s in schluessel if s.startswith("unterrichtsplanung."))
    if schluessel:
        return "defaults kennt noch: " + ", ".join(eigen + sorted(schluessel - set(eigen)))
    zeilen = [z.strip() for z in (ausgabe + fehler).splitlines() if z.strip()]
    meldung = [z for z in zeilen if z not in ("{", "}")]
    return "defaults read: " + (meldung[0][:120] if meldung else "keine Schlüssel" if zeilen else "keine Ausgabe")


def defaultsLesen(domaene):
    return befehl("defaults", "read", domaene[:-len(".plist")] if domaene.endswith(".plist") else domaene)


def leerHinweis(rueckgabe, ausgabe):
    """Worauf „leer“ beruht (E863-R-01): Rückgabe und die letzte Zeile der Meldung — unter macOS 26 steht davor eine
    Zeile mit Zeitstempel und Prozess. Bis 400 Zeichen: Der Pfad im Container ist lang, das Ende der Meldung der Beleg."""
    zeilen = [z.strip() for z in ausgabe.splitlines() if z.strip()]
    return f"defaults read (Rückgabe {rueckgabe}): " + (zeilen[-1][:400] if zeilen else "keine Ausgabe")


def defaultsKennt(domaene):
    """Kennt `defaults read` (über cfprefsd) die Domäne? Rückgabe (kennt, Auskunft) — ist sie leer, sagt die Auskunft,
    worauf das beruht."""
    r = defaultsLesen(domaene)
    leer = domaeneLeerAus(r.returncode)
    return not leer, (leerHinweis(r.returncode, r.stdout + r.stderr) if leer else domaeneAuskunft(r.stdout, r.stderr))


def pruefwegSiehtAus(rueckgaben):
    """Sieht `defaults read` das Stück? `rueckgaben`: je Schlüssel des Stücks die Rückgabe von `defaults read <Stück>
    <Schlüssel>`. Sieht nur, wenn jede 0 ist; ohne Schlüssel None — nichts zu sehen ist kein Beleg (E862-R2-01, R3-01).
    Rückgabe (sieht, fehlende Schlüssel)."""
    if not rueckgaben:
        return None, []
    fehlend = sorted(s for s, r in rueckgaben.items() if r != 0)
    return not fehlend, fehlend


def pruefwegSieht(stueck):
    """Gegenprobe der Vorbedingung am beiseitegelegten Stück (E862-R02): Trägt es Schlüssel, muss `defaults read` jeden
    sehen — einzeln gefragt, der Schlüssel als Argument, so zählt keine Schreibweise der Ausgabe (R3-02). (None, []),
    wenn kein lesbares Stück mit Schlüsseln vorliegt — dann ist keine Gegenprobe möglich."""
    try:
        with open(stueck, "rb") as f:
            inhalt = plistlib.load(f)
    except Exception:  # fehlt, unlesbar, kaputtes XML (ExpatError), ungültiges Datum (AttributeError) — E862-R2-04
        return None, []
    if not isinstance(inhalt, dict):
        return None, []
    basis = stueck[:-len(".plist")] if stueck.endswith(".plist") else stueck
    return pruefwegSiehtAus({s: befehl("defaults", "read", basis, s).returncode for s in inhalt})


def vorbedingungUrteil(kennt, auskunft, datei, ablageLiegt, sieht, beendet, fehlend=()):
    """Das Urteil vor Lauf 02 aus seinen Zeugen (E862, R2-02): `defaults read` kennt die Domäne nicht, ihre Datei und
    die Ablage liegen nicht, und die Gegenprobe am Stück ist nicht rot. Rückgabe (ok, Zeile der Bilanz); dass cfprefsd
    über 5 s blieb, ist nur eine Anmerkung — das Urteil fällt über die Zeugen. Kennt `defaults` die Domäne nicht, steht
    seine Auskunft als Anmerkung dabei (E863-R-01)."""
    reste = [t for t in ((auskunft or "defaults kennt die Domäne") if kennt else "",
                         "die Datei liegt noch" if datei else "",
                         "die Ablage liegt noch" if ablageLiegt else "",
                         ("der Prüfweg sieht das beiseitegelegte Stück nicht"
                          + (f" (fehlt: {', '.join(fehlend)})" if fehlend else "")) if sieht is False else "") if t]
    ok = not reste
    zeile = ("   Vorbedingung von Lauf 02: Einstellungen der Probe leer, Ablage beiseite "
             + ("✓" if ok else "✗ — " + "; ".join(reste))
             + {True: "; Gegenprobe am beiseitegelegten Stück ✓", False: "",
                None: "; Gegenprobe nicht möglich (kein lesbares Stück mit Schlüsseln)"}[sieht]
             + ("" if beendet else "; cfprefsd blieb über 5 s")
             + (f"; {auskunft}" if auskunft and not kennt else ""))
    return ok, zeile


class Bilanz:
    def __init__(self, ordner):
        os.makedirs(ordner, exist_ok=True)
        self.ordner = ordner
        self.datei = open(os.path.join(ordner, "runde.txt"), "w", encoding="utf-8")

    def sag(self, *teile):
        zeile = " ".join(str(t) for t in teile)
        print(zeile, flush=True)
        self.datei.write(zeile + "\n")
        self.datei.flush()


# ── Die Probe-Kopie (E147: hier gebaut, ad hoc gesiegelt) ─────────────────
def probename(info):
    """„Probe 1.7.8 (67)“ — so heißt die Kopie im Bündelnamen, im Finder und
    damit auch ihr Container (B34)."""
    return f"Probe {info['CFBundleShortVersionString']} ({info['CFBundleVersion']})"


def probebuendel(paket):
    return probename(plist(os.path.join(paket, "Contents", "Info.plist"))).replace(" ", "-").replace("(", "").replace(")", "") + ".app"


def probeAnlegen(paket, ziel, berechtigungen, bilanz):
    if os.path.exists(ziel):
        shutil.rmtree(ziel)
    programmPaket = os.path.join(paket, "Contents", "MacOS", NAME)
    bilanz.sag("Paket:", paket)
    bilanz.sag("Programm im Paket:", sha(programmPaket))
    subprocess.run(["cp", "-R", paket, ziel], check=True)
    programmProbe = os.path.join(ziel, "Contents", "MacOS", NAME)
    gleich = sha(programmProbe) == sha(programmPaket)
    bilanz.sag("Programm der Probe vor dem Umsignieren:", sha(programmProbe),
               "— bytegleich" if gleich else "— VERSCHIEDEN ✗")
    if not gleich:
        bilanz.sag("Die Probe trägt nicht das Programm des Pakets — abgebrochen, nichts gestartet (N67-02).")
        sys.exit(1)
    # Eigene Kennung — und ein eigener Anzeigename (B34, 16.09.2026): Der Finder
    # zeigt Container-Ordner unter dem Anzeigenamen ihrer App, und der war bei
    # Original und Probe gleich („Unterrichtsplanung“) — zwei gleichnamige
    # Ordner nebeneinander, der echte nicht von der Probe zu unterscheiden.
    infoPfad = os.path.join(ziel, "Contents", "Info.plist")
    info = plist(infoPfad)
    info["CFBundleIdentifier"] = KENNUNG
    info["CFBundleDisplayName"] = probename(info)
    info["CFBundleName"] = probename(info)   # der Finder nimmt diesen Namen (gemessen 16.09.2026)
    with open(infoPfad, "wb") as f:
        plistlib.dump(info, f)
    with open(os.path.join(ziel, "Contents", "Resources", "container-migration.plist"), "wb") as f:
        plistlib.dump({"Move": []}, f)      # Manifest ohne Umzugsquelle
    r = befehl("codesign", "--force", "--options", "runtime", "--entitlements", berechtigungen, "--sign", "-", ziel)
    if r.returncode:
        bilanz.sag("codesign ✗", r.stderr)
        sys.exit(1)
    ok, text = probePruefen(ziel)
    bilanz.sag("Probe ad hoc gesiegelt, verify --strict:", "✓" if ok else "✗ " + text)
    if not ok:
        bilanz.sag("Die Signatur der Probe hält nicht — abgebrochen, nichts gestartet (N67-02).")
        sys.exit(1)
    # LaunchServices den neuen Namen sagen — sonst zeigt der Finder den Container
    # unter dem Namen einer früheren Probe mit derselben Kennung (B34).
    befehl(LSREGISTER, "-f", ziel)
    return gleich


def probeBeschreiben(probe, bilanz):
    info = plist(os.path.join(probe, "Contents", "Info.plist"))
    bilanz.sag(f"Probe: {info['CFBundleIdentifier']} {info['CFBundleShortVersionString']} "
               f"({info['CFBundleVersion']}), Quellenstand {info.get('UPQuellenstand', '?')[:12]}…, "
               f"Werkzeugstand {info.get('UPWerkzeugstand', '?')[:12]}…, "
               f"Konfiguration {info.get('UPKonfiguration', 'fehlt')}")
    return info


# ── Die Saat ──────────────────────────────────────────────────────────────
def saatErzeugen(fassungsordner, ziel):
    ansicht = os.path.join(os.path.dirname(os.path.dirname(fassungsordner)), "Web-App",
                           os.path.basename(fassungsordner))
    skript = os.path.join(ansicht, "tresor_pruefen.py")
    if not os.path.exists(skript):
        sys.exit(f"Die Saat lässt sich nicht erzeugen: {skript} fehlt")
    r = befehl("python3", skript, "--erzeugen", ziel)
    if r.returncode:
        sys.exit("tresor_pruefen.py --erzeugen scheiterte:\n" + r.stdout + r.stderr)
    # Die Materialliste (v71, E182): die Vorlage des Tages und ihr erwartetes JSON
    # aus jsc — der Prüfstand --materialtest liest die eine und hält die Zahlen
    # gegen das andere. Nichts davon geht ins Netz.
    vorlagen = os.path.join(fassungsordner, "Pruefungen", "Vorlagen")
    for name, ziel_name in ((MATERIAL_VORLAGE + ".js", "inhalte.js"),
                            (MATERIAL_VORLAGE + ".erwartet.json", "inhalte.erwartet.json")):
        quelle = os.path.join(vorlagen, name)
        if not os.path.exists(quelle):
            sys.exit(f"Die Saat lässt sich nicht erzeugen: {quelle} fehlt")
        shutil.copy(quelle, os.path.join(ziel, ziel_name))


def geheimnisse(saat):
    """Passphrase und Wiederherstellungsschlüssel aus vektoren.json."""
    with open(os.path.join(saat, "vektoren.json"), encoding="utf-8") as f:
        daten = json.load(f)

    def suche(objekt, name):
        if isinstance(objekt, dict):
            for schluessel, wert in objekt.items():
                if schluessel.lower() == name and isinstance(wert, str):
                    return wert
                treffer = suche(wert, name)
                if treffer:
                    return treffer
        elif isinstance(objekt, list):
            for eintrag in objekt:
                treffer = suche(eintrag, name)
                if treffer:
                    return treffer
        return None
    return suche(daten, "passphrase"), (suche(daten, "wiederherstellung") or suche(daten, "schluessel"))


# ── Die Läufe ─────────────────────────────────────────────────────────────
def gesperrterOrdner(pfad):
    """Ein Prüfordner mit einem unterbrochenen Übergang, dessen Marke abgeschnitten ist."""
    os.makedirs(pfad)
    marke = '{"typ":"unterrichtsplanung-uebergang","version":9'
    for datei, inhalt in (("planung.json", "neu-planung"), ("sitzplaene.json", "alt"), ("sitzplaene.json.uebergang", "neu-sitzplaene"),
                          ("planung.json.vorgaenger", '{"typ":"unterrichtsplanung","version":2,"titel":"alt"}'),
                          ("uebergang.json", marke), ("uebergang-zweitschrift.json", marke)):
        with open(os.path.join(pfad, datei), "w", encoding="utf-8") as f:
            f.write(inhalt)
    return pfad


def auftragsname(argumente):
    """„--klicktest“ → „KLICKTEST“; „--entsperrtest passphrase“ → „ENTSPERRTEST“:
    der Name, den der Prüfstand vor jeder Zeile und in seiner Ende-Zeile trägt."""
    return argumente[0][2:].upper()


def abbruchzeile(stelle):
    """Die Zeile, die `Uebergang.abbruchFallsVerlangt` für diese Stelle druckt."""
    return f"{ABBRUCHZEILE} „{stelle}“"


def abbruchstelleLesen(zeilen):
    """Die Stelle aus der ersten Abbruchzeile des Protokolls — oder None, wenn
    keine Zeile mit dem Präfix da ist oder ihr die Anführung fehlt."""
    for z in zeilen:
        z = z.strip()
        if z.startswith(ABBRUCHZEILE):
            rest = z[len(ABBRUCHZEILE):].strip()
            if len(rest) >= 3 and rest[0] == "„" and rest[-1] == "“":
                return rest[1:-1]
            return None
    return None


def bewerten(zeilen, code, erwartet, paketanfang, auftrag, abbruchstelle=None):
    """Die Bewertung eines Laufs — eine reine Funktion, damit --selbsttest sie
    füttern kann. Bestanden hat ein Lauf, der (1) mit der erwarteten Rückgabe
    endet, (2) mit der Paketzeile beginnt, (3) keine rote Zeile hat, (4) wenigstens
    eine Zusicherung trägt — ein Lauf ohne eine einzige ist kein Lauf — und (5)
    sein Ende beweist: bei erwarteter Rückgabe 0 die Zeile „ENDE <Name>“, die der
    Delegat beim regulären Beenden druckt; bei einem gewollten Abbruch (Exit 3)
    die Zeile des Dienstes **mit genau der verlangten Stelle** und *kein* ENDE.
    Bis v67 fehlten (4) und (5): Ein Prüfstand, der nach der Paketzeile still
    endete, galt als bestanden (N67-01). Bis v68 genügte bei (5) jede Abbruchzeile:
    Ein Protokoll, das „vorbereitet“ meldete, bestand den Lauf für „einsetzen“
    (N68-01) — jetzt muss `abbruchstelle` genannt sein und gemeldet werden.
    Liefert (ok, gruen, rot, paketOk, endeOk, beobachtet); `beobachtet` ist die
    gemeldete Stelle oder None."""
    erste = zeilen[0] if zeilen else ""
    gruen = sum(1 for z in zeilen if "✓" in z)
    rot = [z for z in zeilen if "✗" in z]
    paketOk = erste.startswith(paketanfang)
    hatEnde = any(z.strip() == f"{ENDE} {auftrag}" for z in zeilen)
    beobachtet = abbruchstelleLesen(zeilen)
    hatAbbruch = (abbruchstelle is not None and beobachtet == abbruchstelle
                  and any(z.strip() == abbruchzeile(abbruchstelle) for z in zeilen))
    endeOk = hatEnde if erwartet == 0 else (hatAbbruch and not hatEnde)
    ok = code == erwartet and paketOk and not rot and gruen >= 1 and endeOk
    return ok, gruen, rot, paketOk, endeOk, beobachtet


# Das Merkmal Korrektur am Paket: Die Saat führt eine Korrektur, der Klicktest
# liest sie aus der Datei und sagt es in dieser Zeile — ohne sie oder ohne ✓
# ist das Merkmal am Paket nicht belegt, und die Runde besteht nicht.
KORREKTURZEILE = "Korrektur aus der Datei"


def korrekturBelegt(zeilen):
    return any(KORREKTURZEILE in z and "✓" in z and "✗" not in z for z in zeilen)


# Das Merkmal Vorbereitung am Paket (v93, Z-BE5-06): Der Klicktest schaltet sie an einem freien Vorhaben an und aus — die
# Zeile muss stehen und zweimal ✓ tragen; fehlt sie oder steht „übersprungen“, ist sie am Paket nicht belegt.
VORBEREITUNGSZEILE = "KLICKTEST Vorbereitung an "


def vorbereitungBelegt(zeilen):
    return any(VORBEREITUNGSZEILE in z and z.count("✓") == 2 and "✗" not in z for z in zeilen)


# Das Ablegen von außen auf eine Kachel (v88, AZ1; E904–E908, E913, E916): Der Klicktest legt Datei und Link über die
# Einstiege des Rasters ab, in neun Teilen mit je einer Marke (der neunte, Aufräumen und Art: Z-AZ3N-01; die Folge im
# Tupel zählt nicht). Jede Marke steht genau einmal, jede Zeile trägt ✓ und kein ✗ — sonst besteht die Runde nicht,
# auch wenn ein Teil einmal still wegfiele (Z-AZ1N-10).
ABLEGEZEILE = "KLICKTEST Ablegen auf eine Kachel:"
ABLEGEMARKEN = ("Grundlinie in die leere Zelle", "Grundlinie auf die Kachel", "Typen angemeldet",
                "oben, Datei und Link", "unten, nur Datei", "unten, nur Link", "oben, Datei wie aus Mail",
                "Aufräumen und Art", "fremd mit dem Typ der Vorhaben", "abgewiesen bei")


def ablegenBelegt(zeilen):
    eigene = [z for z in zeilen if ABLEGEZEILE in z]
    vollstaendig = all(sum(marke in z for z in eigene) == 1 for marke in ABLEGEMARKEN)
    return bool(eigene) and vollstaendig and all("✓" in z and "✗" not in z for z in eigene)


# Die Voraussetzungen der Gegenprobe, in der Reihenfolge der Bilanz (N69-01, v70).
GEGENPROBE_VORAUSSETZUNGEN = ("Paketzeile", "Zusicherung vor dem Haken", "Hakenzeile einmal",
                              "Rückgabe 0", "ABGEBROCHEN einmal, zuletzt", "ENDE fehlt",
                              "keine weitere ✗-Zeile")


def gegenprobeBewerten(zeilen, code, paketanfang, auftrag):
    """Die Gegenprobe (N67-01 Rest, v69; N69-01, v70): Ein Lauf, der mit
    PRUEFSTAND_FRUEHES_ENDE nach seiner ersten Zusicherung regulär endet, darf
    *nicht* bestehen — und er muss sagen, warum: „ABGEBROCHEN <Name>“ statt
    „ENDE <Name>“. Bis v69 genügte der Gegenprobe, dass die Bewertung den Lauf
    abwies, ABGEBROCHEN stand und ENDE fehlte — eine einzelne ABGEBROCHEN-Zeile
    mit Rückgabe 1 und fremder Paketzeile bestand sie (fünfzehnte Review). Jetzt
    beweist sie zuerst ihr Szenario: (1) die Paketzeile, (2) wenigstens eine
    Zusicherung ✓ *vor* der Hakenzeile, (3) die Hakenzeile genau einmal, (4)
    Rückgabe 0 — der Ausstieg war regulär —, (5) „ABGEBROCHEN <Name> ✗“ genau
    einmal, nach dem Haken und als letzte Zeile des Prüfstands, (6) kein ENDE,
    (7) keine weitere ✗-Zeile (ein anderer Fehler wäre ein anderer Befund). Erst
    dann zählt, dass die gewöhnliche Bewertung den Lauf abweist. Liefert
    (ok, voraussetzungen, bewertungOk); `voraussetzungen` ist ein Dict in der
    Reihenfolge von GEGENPROBE_VORAUSSETZUNGEN."""
    glatt = [z.strip() for z in zeilen]
    hakenstellen = [i for i, z in enumerate(glatt) if z.startswith(f"{auftrag} {HAKENZEILE}")]
    haken = hakenstellen[0] if len(hakenstellen) == 1 else None
    abbruchstellen = [i for i, z in enumerate(glatt) if z.startswith(f"{ABGEBROCHEN} {auftrag} ✗")]
    # Die letzte Zeile, die dem Prüfstand gehört — Paketzeile, Name, ENDE, ABGEBROCHEN.
    eigene = [i for i, z in enumerate(glatt)
              if z.startswith(paketanfang) or z.startswith(f"{auftrag} ")
              or z.startswith(f"{ENDE} {auftrag}") or z.startswith(f"{ABGEBROCHEN} {auftrag}")]
    letzte = eigene[-1] if eigene else None
    v = {
        "Paketzeile": bool(glatt) and glatt[0].startswith(paketanfang),
        "Zusicherung vor dem Haken": haken is not None and any("✓" in z for z in glatt[:haken]),
        "Hakenzeile einmal": haken is not None,
        "Rückgabe 0": code == 0,
        "ABGEBROCHEN einmal, zuletzt": (len(abbruchstellen) == 1 and haken is not None
                                        and abbruchstellen[0] > haken and abbruchstellen[0] == letzte),
        "ENDE fehlt": not any(z == f"{ENDE} {auftrag}" for z in glatt),
        "keine weitere ✗-Zeile": all("✗" not in z for i, z in enumerate(glatt) if i not in abbruchstellen),
    }
    assert tuple(v) == GEGENPROBE_VORAUSSETZUNGEN
    bewertungOk = bewerten(zeilen, code, 0, paketanfang, auftrag)[0]
    return all(v.values()) and not bewertungOk, v, bewertungOk


def gegenprobeAusgang(voraussetzungen, bewertungOk):
    """Der Ausgang der Gegenprobe in Worten — für die Bilanz (E163)."""
    fehlend = [name for name, gilt in voraussetzungen.items() if not gilt]
    if fehlend:
        return "Voraussetzung nicht erfüllt: " + ", ".join(fehlend)
    if bewertungOk:
        return "DER BEFUND — ein früher regulärer Ausstieg besteht die Bewertung"
    return "vor dem Abschluss beendet und abgewiesen — wie verlangt"


def runde(probe, saat, bilanz):
    info = probeBeschreiben(probe, bilanz)
    app = os.path.join(probe, "Contents", "MacOS", NAME)
    container = befehl(app, "--container", timeout=60).stdout.strip()
    bilanz.sag("Container:", container)
    if not container.endswith(KENNUNG + "/Data"):
        bilanz.sag("Container unerwartet ✗")
        sys.exit(1)
    tmp = os.path.join(container, "tmp")
    os.makedirs(tmp, exist_ok=True)
    for alt in glob.glob(os.path.join(tmp, "pruef-*")):
        # Ein Lauf zum nachgeholten Einsetzen entzieht seinem Ordner das Schreibrecht; bricht die Runde dort ab, bliebe
        # er sonst liegen, und Lauf 46 der nächsten Runde scheiterte an ihm (Z-BP7B-10).
        if os.path.isdir(alt) and not os.path.islink(alt):
            os.chmod(alt, 0o700)
        shutil.rmtree(alt, ignore_errors=True)
    passphrase, schluessel = geheimnisse(saat)
    bilanz.sag("Saat:", saat, "— Passphrase und Schlüssel gefunden" if passphrase and schluessel else "— UNVOLLSTÄNDIG ✗")
    fingerabdruecke = touchIDEingerichtet()
    bilanz.sag("Rechner:", rechner())
    bilanz.sag("Touch ID:", {True: "eingerichtet", False: "nicht eingerichtet", None: "nicht zu lesen (bioutil)"}[fingerabdruecke])
    erwarteteBedingung = {True: "(Touch ID oder Anmeldepasswort)", False: "(Anmeldepasswort)", None: None}[fingerabdruecke]

    paketanfang = (f"Paket: {KENNUNG} {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}), "
                   f"Quellenstand {info.get('UPQuellenstand', '?')[:12]}…, Werkzeugstand {info.get('UPWerkzeugstand', '?')[:12]}…")
    ergebnisse = []
    protokolle = {}

    def ordner(name, saatdatei=None, beigaben=()):
        pfad = os.path.join(tmp, f"pruef-{name}")
        if os.path.exists(pfad):
            if os.path.isdir(pfad) and not os.path.islink(pfad):
                os.chmod(pfad, 0o700)
            shutil.rmtree(pfad)
        if saatdatei is not None:
            os.makedirs(pfad)
            shutil.copy(os.path.join(saat, saatdatei), os.path.join(pfad, "planung.json"))
        # Weitere Saat unter ihrem eigenen Namen — Jahresdatei, Archiv, IServ-Muster (v80).
        for beigabe in beigaben:
            shutil.copy(os.path.join(saat, beigabe), os.path.join(pfad, beigabe))
        return pfad

    def lauf(name, argumente, umgebung=None, ordnerpfad=None, erwartet=0, frist=420, abbruchstelle=None,
             gegenprobe=False):
        env = dict(os.environ)
        env.pop("PLANUNGSORDNER", None)
        if ordnerpfad is not None:
            env["PLANUNGSORDNER"] = ordnerpfad
        if umgebung:
            env.update(umgebung)
        start = time.time()
        try:
            r = subprocess.run([app] + argumente, env=env, capture_output=True, text=True, timeout=frist)
            code, ausgabe = r.returncode, r.stdout + r.stderr
        except subprocess.TimeoutExpired as e:
            code = "FRIST"
            ausgabe = (e.stdout.decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or ""))
        dauer = time.time() - start
        zeilen = ausgabe.splitlines()
        nummer = len(ergebnisse) + 1
        with open(os.path.join(bilanz.ordner, f"{nummer:02d}-{name}.txt"), "w", encoding="utf-8") as f:
            f.write(ausgabe)
        protokolle[name] = zeilen
        erste = zeilen[0] if zeilen else ""
        ok, gruen, rot, paketOk, endeOk, beobachtet = bewerten(zeilen, code, erwartet, paketanfang,
                                                              auftragsname(argumente), abbruchstelle)
        if gegenprobe:
            # Die Gegenprobe zählt ✓, wenn die Bewertung den Lauf abweist und die
            # Abbruchmeldung steht; „Ende“ heißt hier: Der Abbruch ist bewiesen.
            ok, voraussetzungen, bewertungOk = gegenprobeBewerten(zeilen, code, paketanfang,
                                                                  auftragsname(argumente))
            endeOk = ok
            ergebnisse.append((name, ok, gruen, len(rot), paketOk, endeOk))
            # Jede Voraussetzung einzeln, dann der Ausgang in Worten (N69-01, E163).
            bilanz.sag(f"{nummer:02d} {name:28s} {'✓' if ok else '✗'}  GEGENPROBE — Rückgabe {code}, {gruen} ✓, {len(rot)} ✗; "
                       + "Voraussetzungen: "
                       + ", ".join(f"{n} {'✓' if g else '✗'}" for n, g in voraussetzungen.items())
                       + f"; Bewertung {'✗ wie verlangt' if not bewertungOk else '✓'}; "
                       + f"Ausgang: {gegenprobeAusgang(voraussetzungen, bewertungOk)}, {dauer:.0f} s")
            time.sleep(ABSTAND)
            return ok
        ergebnisse.append((name, ok, gruen, len(rot), paketOk, endeOk))
        # Bei einem gewollten Abbruch nennt die Bilanz verlangte und beobachtete
        # Stelle nebeneinander (N68-01) — „Ende“ heißt hier: Abbruch bewiesen.
        ende = (f"Ende {'✓' if endeOk else '✗'}" if abbruchstelle is None else
                f"Abbruch nach „{abbruchstelle}“ verlangt, „{beobachtet or '—'}“ beobachtet {'✓' if endeOk else '✗'}")
        bilanz.sag(f"{nummer:02d} {name:28s} {'✓' if ok else '✗'}  Rückgabe {code} (erwartet {erwartet}), "
                   f"{gruen} ✓, {len(rot)} ✗, Paketzeile {'✓' if paketOk else '✗ ' + erste[:80]}, "
                   f"{ende}, {dauer:.0f} s")
        for z in rot[:6]:
            bilanz.sag("      ", z[:160])
        time.sleep(ABSTAND)
        return ok

    versiegelt = {"ENTSPERRPROBE_PASSPHRASE": passphrase or ""}
    uebergang = {"UEBERGANG_PASSPHRASE": passphrase or ""}

    # Vorlauf, ungezählt (B35, 16.09.2026): Der erste Dateidialog eines frischen
    # Systems löst die Abfrage „Geräte im lokalen Netzwerk suchen?“ aus; solange
    # sie steht, geht kein Bogen auf, und die Reißleine des Dialogtests (damals 6 s,
    # heute 210 s, E735, E1143, E1155; G3-09) meldete in der zurückgesetzten VM stets ein ✗ in Lauf 12. Darum nimmt
    # dieser Vorlauf den ersten Dateidialog vorweg — wer die Abfrage quittiert,
    # bekommt danach eine Runde ohne Systemdialoge. Sein Ergebnis steht nur
    # zur Auskunft in der Bilanz.
    vorlauf = ordner("vorlauf", "klartext.json")
    start = time.time()
    try:
        r = subprocess.run([app, "--dialogtest"], env={**os.environ, "PLANUNGSORDNER": vorlauf},
                           capture_output=True, text=True, timeout=600)
        ausgabe = r.stdout + r.stderr
    except subprocess.TimeoutExpired:
        ausgabe = ""
    with open(os.path.join(bilanz.ordner, "00-vorlauf-dialog.txt"), "w", encoding="utf-8") as f:
        f.write(ausgabe)
    bilanz.sag(f"00 Vorlauf (erster Dateidialog, ungezählt): {sum(1 for z in ausgabe.splitlines() if '✓' in z)} ✓, "
               f"{sum(1 for z in ausgabe.splitlines() if '✗' in z)} ✗, {time.time() - start:.0f} s — "
               "Systemabfragen (lokales Netzwerk) gehören hierhin, nicht in die Runde")
    time.sleep(ABSTAND)

    # 1 Erststart mit PLANUNGSORDNER auf einen Ordner, den es nicht gibt
    lauf("erststart-ordner", ["--erststarttest"], ordnerpfad=ordner("erststart-neu"))
    # 2 Erststart im Probepaket ohne PLANUNGSORDNER: Ablage und Domäne beiseite, cfprefsd leeren — erst beenden, damit es
    # einen etwaigen Zwischenstand schreibt (Annahme von E862), dann beiseitelegen und noch einmal beenden; danach muss
    # die Domäne leer sein, als eigene Zeile der Bilanz (F46-01: vor dem Lauf lagen schon die Antworten, die er selbst
    # schreibt; Herkunft nicht nachgestellt, vermutlich ein Zwischenstand von cfprefsd).
    ablage = os.path.join(container, "Library", "Application Support", NAME)
    domaene = os.path.join(container, "Library", "Preferences", KENNUNG + ".plist")
    beiseite = os.path.join(tmp, f"pruef-beiseite-{int(time.time())}")
    os.makedirs(beiseite)
    beendet = cfprefsdBeenden()
    for pfad in (ablage, domaene):
        if os.path.exists(pfad):
            shutil.move(pfad, os.path.join(beiseite, os.path.basename(pfad)))
    beendet = cfprefsdBeenden() and beendet
    time.sleep(2)
    kennt, auskunft = defaultsKennt(domaene)
    sieht, fehlend = pruefwegSieht(os.path.join(beiseite, os.path.basename(domaene)))
    domaeneOk, zeile = vorbedingungUrteil(kennt, auskunft, os.path.exists(domaene), os.path.exists(ablage),
                                          sieht, beendet, fehlend)
    bilanz.sag(zeile)
    lauf("erststart-container", ["--erststarttest"])
    # 3–5 Klicktest, seine Gegenprobe, die Tour
    lauf("klick", ["--klicktest"], ordnerpfad=ordner("klick", "klartext.json"))
    # Die Gegenprobe (N67-01 Rest): derselbe Prüfstand, regulär beendet nach der
    # ersten Zusicherung — er darf nicht bestehen und muss ABGEBROCHEN sagen.
    lauf("klick-fruehes-ende", ["--klicktest"], {"PRUEFSTAND_FRUEHES_ENDE": "1"},
         ordnerpfad=ordner("klick-frueh", "klartext.json"), gegenprobe=True)
    tour = ordner("tour", "klartext.json")
    lauf("tour", ["--tourtest"], {"TOURBILD": os.path.join(tour, "tour")}, ordnerpfad=tour)
    # 6–9 je Klartext und versiegelt
    lauf("ordner-klartext", ["--ordnertest"], ordnerpfad=ordner("ordner-klartext", "klartext.json"))
    lauf("ordner-versiegelt", ["--ordnertest"], versiegelt, ordnerpfad=ordner("ordner-versiegelt", "planung.json"))
    lauf("sitzplan-klartext", ["--sitzplantest"], ordnerpfad=ordner("sitzplan-klartext", "klartext.json"))
    lauf("sitzplan-versiegelt", ["--sitzplantest"], versiegelt, ordnerpfad=ordner("sitzplan-versiegelt", "planung.json"))
    # 10 Entsperren
    lauf("entsperr-passphrase", ["--entsperrtest", "passphrase"], versiegelt, ordnerpfad=ordner("entsperr", "planung.json"))
    # 11–12 Widerrufen, zweimal Klartext (der Test entsperrt nicht)
    lauf("widerruf-1", ["--widerruftest"], ordnerpfad=ordner("widerruf-1", "klartext.json"))
    lauf("widerruf-2", ["--widerruftest"], ordnerpfad=ordner("widerruf-2", "klartext.json"))
    # 13–15 Dialoge — mit der Materialliste aus der Saat (v71), damit der Bogen
    # „Material von 3ducation.org“ die Liste zeigt, nicht „nicht erreichbar“
    # Im Sandbox liest die Probe nur ihren Container — die Dateien wandern dorthin
    # (nachgemessen 17.09.2026: von außerhalb hieß es „nicht erreichbar“).
    materialordner = os.path.join(tmp, "pruef-material-quelle")
    if os.path.exists(materialordner):
        shutil.rmtree(materialordner)
    os.makedirs(materialordner)
    for name in ("inhalte.js", "inhalte.erwartet.json"):
        shutil.copy(os.path.join(saat, name), os.path.join(materialordner, name))
    material = {"MATERIAL_QUELLE": os.path.join(materialordner, "inhalte.js"),
                "MATERIAL_ERWARTET": os.path.join(materialordner, "inhalte.erwartet.json")}
    # Jahresdatei, Archiv und IServ-Muster der Saat — auch für dialog-versiegelt: Der Bogen „Lerngruppen zuordnen“
    # braucht Lerngruppen (E628).
    lernendensaat = ("lernende.json", "archiv.json", "iserv-muster.csv")
    lauf("dialog-klartext", ["--dialogtest"], material, ordnerpfad=ordner("dialog-klartext", "klartext.json"))
    lauf("dialog-versiegelt", ["--dialogtest"], {**versiegelt, **material},
         ordnerpfad=ordner("dialog-versiegelt", "planung.json", lernendensaat))
    # Verschlüsselt, aber ohne Jahresdatei (E632): Ohne Lerngruppen öffnet die Vorgabe des Bogens an „Neue Planung“
    # keinen (an ⌘O nicht geprüft, Z-AT8P-12).
    lauf("dialog-versiegelt-leer", ["--dialogtest"], {**versiegelt, **material, "DIALOGPROBE_OHNE_JAHRESDATEI": "1"},
         ordnerpfad=ordner("dialog-versiegelt-leer", "planung.json"))
    # 16–20 Übergänge, fünf Arten
    lauf("uebergang-einschalten", ["--uebergangstest", "einschalten"], uebergang, ordnerpfad=ordner("ueb-einschalten", "klartext.json"))
    for art in ("erneuern", "passphrase", "wicklung", "aufheben"):
        lauf(f"uebergang-{art}", ["--uebergangstest", art], uebergang, ordnerpfad=ordner(f"ueb-{art}", "planung.json"))
    # 21–28 vier Abbrüche (Exit 3) mit zweitem Start
    for stelle in ("vorbereitet", "uebergeben", "einsetzen", "aufgeraeumt"):
        pfad = ordner(f"ueb-abbruch-{stelle}", "klartext.json")
        lauf(f"abbruch-{stelle}", ["--uebergangstest", "einschalten"], {**uebergang, "UEBERGANG_ABBRUCH": stelle},
             ordnerpfad=pfad, erwartet=3, abbruchstelle=stelle)
        lauf(f"abbruch-{stelle}-2.Start", ["--uebergangstest", "pruefen"], uebergang, ordnerpfad=pfad)

    # 29 Die Materialliste von 3ducation.org (v71, E182): aus der Saat, die
    # Sollzahlen aus dem erwarteten JSON — nichts geht ins Netz.
    lauf("material-katalog", ["--materialtest"], material, ordnerpfad=ordner("material", "klartext.json"))

    # 30 Der Stand der Web App nach dem Aufwachen und auf Befehl (v75, E216 d, E218):
    # Der Prüfstand sendet die Meldung des Aufwachens selbst und wartet die echten
    # 15 Sekunden ab — etwa eine Minute.
    lauf("status-aufwachen", ["--statustest"], ordnerpfad=ordner("status", "klartext.json"))

    # 31–35 Die Lernendenverwaltung (v80, AP6): versiegelt mit Jahresdatei, Archiv
    # und IServ-Muster aus der Saat; gesperrt an einer Planung im Klartext (E249);
    # ⌘Q mit geändertem Blatt, dann „Verwerfen“ bzw. „Übernehmen“ — die App endet
    # über ihren eigenen Weg (E319); der Schuljahreswechsel — Planung, Jahresdatei
    # und Archiv in einem Übergang. Die Lernenden-Saat (`lernendensaat`) steht oben bei den Dialogläufen.
    lauf("lernende-versiegelt", ["--lernendentest", "versiegelt"], versiegelt,
         ordnerpfad=ordner("lernende-versiegelt", "planung.json", lernendensaat))
    lauf("lernende-gesperrt", ["--lernendentest", "gesperrt"], ordnerpfad=ordner("lernende-gesperrt", "klartext.json"))
    for antwort in ("verwerfen", "uebernehmen"):
        lauf(f"lernende-e300{antwort}", ["--lernendentest", f"e300{antwort}"], versiegelt,
             ordnerpfad=ordner(f"lernende-e300{antwort}", "planung.json", lernendensaat))
    lauf("jahreswechsel", ["--lernendentest", "jahreswechsel"], versiegelt,
         ordnerpfad=ordner("jahreswechsel", "planung.json", lernendensaat))
    # 36–43 Der Schuljahreswechsel abgebrochen (E306): an jeder Stelle des Übergangs (Exit 3),
    # dann der zweite Start — Planung, Jahresdatei und Archiv alle alt (vor dem Übergeben) oder alle neu.
    for stelle in ("vorbereitet", "uebergeben", "einsetzen", "aufgeraeumt"):
        pfad = ordner(f"jw-abbruch-{stelle}", "planung.json", lernendensaat)
        lauf(f"jw-abbruch-{stelle}", ["--lernendentest", "jahreswechsel"], {**versiegelt, "UEBERGANG_ABBRUCH": stelle},
             ordnerpfad=pfad, erwartet=3, abbruchstelle=stelle)
        lauf(f"jw-abbruch-{stelle}-2.Start", ["--lernendentest", "jahreswechsel-pruefen"],
             {**versiegelt, "JAHRESWECHSEL_ERWARTET": "alt" if stelle == "vorbereitet" else "neu"}, ordnerpfad=pfad)
    # 44 Eine versiegelte Planung auf einem frischen Mac übernehmen (E702, E707; G3-06): leere Ablage, die versiegelte Saat
    # als Datei daneben, mit der Passphrase der Datei, danach Frage 2 der Ersteinrichtung (Z-AW1bM-02) — wie der Einzellauf
    # „entsperr-uebernahme“. Am Ende, damit die Nummern der übrigen Läufe bleiben.
    uebernahmeAblage = ordner("entsperr-uebernahme")
    os.makedirs(uebernahmeAblage)
    uebernahmeQuelle = ordner("entsperr-uebernahme-quelle")
    os.makedirs(uebernahmeQuelle)
    uebernahmeDatei = os.path.join(uebernahmeQuelle, "Planung vom alten Mac.json")
    shutil.copy(os.path.join(saat, "planung.json"), uebernahmeDatei)
    lauf("entsperr-uebernahme", ["--entsperrtest", "uebernahme"],
         {**versiegelt, "ENTSPERRPROBE_DATEI": uebernahmeDatei, "ENTSPERRPROBE_SCHLUESSEL": schluessel or "",
          "ENTSPERRPROBE_FRAGE2": "1"}, ordnerpfad=uebernahmeAblage)
    # 45 Die Tour versiegelt mit Lernendendaten (E850, Z-GR2-01): zehn Karten, seit v97 Karte 3 „Lernende“ am Knopf der
    # Werkzeugleiste mit ⌘L im Wortlaut (E1261, E1262) — wie der Einzellauf „tour-versiegelt“. Am Ende, damit die Nummern der übrigen Läufe bleiben.
    tourVersiegelt = ordner("tour-versiegelt", "planung.json", lernendensaat)
    lauf("tour-versiegelt", ["--tourtest"], {**versiegelt, "TOURBILD": os.path.join(tourVersiegelt, "tour")},
         ordnerpfad=tourVersiegelt)

    # 46–53 Das nachgeholte Einsetzen und der Hinweis beim Start am Fenster (2.9.8, BP7b; E1935, E2016) — wie die
    # Einzelläufe vom 12.12.2026. Ein Mac ohne Planung mit Jahresdatei und Archiv unter dem Schlüssel der Saat, dazu
    # eine Rettungskopie im Klartext; die Probe übernimmt die versiegelte Planung von außerhalb, entzieht dem Ordner
    # am Einsetzen das Schreibrecht und holt es nach — beim Sichern (46, 47 unter dem Blatt „Klassen“) oder beim
    # Beenden (48, 50; der Start danach am selben Ordner 49, 51). Am Ende, damit die Nummern der übrigen Läufe bleiben.
    def nachholordner(name):
        pfad = ordner(name)
        os.makedirs(pfad)
        for beigabe in ("lernende.json", "archiv.json"):
            shutil.copy(os.path.join(saat, beigabe), os.path.join(pfad, beigabe))
        with open(os.path.join(pfad, "lernende-alt-2026-11-30-100000.json"), "w", encoding="utf-8") as f:
            f.write('{"alt":true}')
        quelle = ordner(name + "-quelle")
        os.makedirs(quelle)
        datei = os.path.join(quelle, "Planung vom alten Mac.json")
        shutil.copy(os.path.join(saat, "planung.json"), datei)
        return pfad, {**versiegelt, "ENTSPERRPROBE_DATEI": datei, "ENTSPERRBILD": os.path.join(pfad, "bild")}

    for art in ("nachholen", "nachholen-blatt", "nachholen-beenden", "nachholen-beenden-blatt"):
        pfad, umgebung = nachholordner(art)
        lauf(art, ["--uebergangstest", art], umgebung, ordnerpfad=pfad)
        # Die Probe gibt das Schreibrecht selbst zurück; nach einem Abbruch bliebe der Ordner sonst unlöschbar.
        if os.path.isdir(pfad):
            os.chmod(pfad, 0o700)
        if "beenden" in art:
            lauf(art + "-2.Start", ["--uebergangstest", "nachstart"], versiegelt, ordnerpfad=pfad)
    # 52, 53 Der Hinweis über Klartext ohne Fassung davor (A6): mit nachgestelltem Merker steht er, ohne bleibt der
    # Start still.
    for art, merker in (("klartexthinweis", {"PRUEFSTAND_MERKER": "1"}), ("klartexthinweis-ohne", {})):
        pfad = ordner(art, "klartext.json")
        lauf(art, ["--uebergangstest", art], {"ENTSPERRBILD": os.path.join(pfad, "bild"), **merker}, ordnerpfad=pfad)
    # 54 Der Sichern-Dialog als Bogen am Hauptfenster (HP7-03, E2024, dazu HP7-01): Er hängt am Fenster, zählt wie ein
    # Blatt, und „Widerrufen“ und ⌘A kommen im Namensfeld an. Der Lauf holt die Probe nach vorn und fasst die
    # Zwischenablage nicht an.
    lauf("dialogkuerzel", ["--uebergangstest", "dialogkuerzel"], ordnerpfad=ordner("dialogkuerzel", "klartext.json"))
    # 55, 56 Die Messungen aus 2.9.10 (E2167): der erste Klick in den Tabellen des Blatts „Lernende“ (H106-01, N1; E2154,
    # E2166) und eine Eingabe, die noch im Feld steht, wenn ein Blatt bestätigt wird (F105-01; E2149, E2158), je mit der
    # versiegelten Saat der Lernenden wie die Einzelläufe. Am Ende, damit die Nummern der übrigen Läufe bleiben.
    for art in ("klickmessung", "eingabemessung"):
        lauf(art, ["--uebergangstest", art], versiegelt, ordnerpfad=ordner(art, "planung.json", lernendensaat),
             frist=660 if art == "eingabemessung" else 420)
    # 57 Die gesperrte Ablage (seit 3.0.2, G110-03; vorher in keiner Runde): ein unterbrochener Übergang, dessen Marke sich
    # nicht lesen lässt. Nichts wird geschrieben, und das Menü „Ablage“ führt den Ausweg.
    lauf("uebergang-gesperrt", ["--uebergangstest", "pruefen"], ordnerpfad=gesperrterOrdner(ordner("ueb-gesperrt")))
    # 58 Vier Handgriffe in Blättern (seit 3.0.2, G110-22, G110-28, G110-30; „+ Tisch“ seit 3.0.3).
    lauf("blaetter", ["--uebergangstest", "blaetter"], versiegelt, ordnerpfad=ordner("blaetter", "planung.json", lernendensaat))

    # Die Bedingung der Wicklung dieses Macs folgt dem Gerät (E148, E141).
    bedingungZeile = next((z for z in protokolle.get("uebergang-wicklung", []) if "Wicklung dieses Macs: angelegt" in z), "")
    bedingungOk = None
    if erwarteteBedingung is not None and bedingungZeile:
        bedingungOk = erwarteteBedingung in bedingungZeile
        bilanz.sag(f"Bedingung der Wicklung dieses Macs: {bedingungZeile.strip()} — erwartet nach dem Gerät "
                   f"{erwarteteBedingung} {'✓' if bedingungOk else '✗'}")

    # Das Merkmal Korrektur: aus der Saat gelesen — am Paket, nicht nur in den Prüfungen.
    korrekturOk = korrekturBelegt(protokolle.get("klick", []))
    bilanz.sag(f"Merkmal Korrektur aus der Saat am Paket gelesen (Lauf klick): {'✓' if korrekturOk else '✗'}")
    vorbereitungOk = vorbereitungBelegt(protokolle.get("klick", []))
    bilanz.sag(f"Merkmal Vorbereitung am Paket an und aus (Lauf klick): {'✓' if vorbereitungOk else '✗'}")
    # Das Ablegen von außen auf eine Kachel (v88, AZ1): die Zeilen des Klicktests, alle vollständig grün.
    ablegenOk = ablegenBelegt(protokolle.get("klick", []))
    bilanz.sag(f"Ablegen auf eine Kachel (Lauf klick): {'✓' if ablegenOk else '✗'}")

    gruenGesamt = sum(e[2] for e in ergebnisse)
    rotGesamt = sum(e[3] for e in ergebnisse)
    okLaeufe = sum(1 for e in ergebnisse if e[1])
    bilanz.sag(f"\nRUNDE: {okLaeufe}/{len(ergebnisse)} Läufe grün, {gruenGesamt} Zusicherungen, {rotGesamt} ✗; "
               f"Paketzeile in {sum(1 for e in ergebnisse if e[4])}/{len(ergebnisse)} Läufen; "
               f"Ende in {sum(1 for e in ergebnisse if e[5])}/{len(ergebnisse)} Läufen; "
               f"Bedingung der Wicklung {'✓' if bedingungOk else ('✗' if bedingungOk is False else 'nicht geprüft')}; "
               f"Korrektur aus der Saat {'✓' if korrekturOk else '✗'}; "
               f"Vorbereitung an und aus {'✓' if vorbereitungOk else '✗'}; "
               f"Ablegen auf eine Kachel {'✓' if ablegenOk else '✗'}; "
               f"Vorbedingung von Lauf 02 {'✓' if domaeneOk else '✗'}; "
               f"{rechner()}; Touch ID {'eingerichtet' if fingerabdruecke else 'nicht eingerichtet' if fingerabdruecke is False else 'unbekannt'}")
    # Der Finder nennt den Container nach der Probe, die ihn anlegte — eine frühere Runde kann ihn unter älterem
    # Namen hinterlassen haben (Nutzer, 08.10.2026).
    bilanz.sag(f"Probe-Container (zu entfernen; im Finder unter dem Namen der Probe, die ihn anlegte — "
               f"„{probename(info)}“ oder einer früheren):", os.path.dirname(container))
    return (okLaeufe == len(ergebnisse) and bedingungOk is not False and korrekturOk and vorbereitungOk and ablegenOk
            and domaeneOk)


# ── Die Aufrufarten ───────────────────────────────────────────────────────
def stempel():
    return time.strftime("%Y-%m-%d-%H%M%S")


def imFassungsordner():
    paket = os.path.join(HIER, "Paket", f"{NAME}.app")
    if not os.path.isdir(paket):
        sys.exit(f"Kein Paket unter {paket} — erst ./bauen.sh (mit SIGNATUR für die Routine).")
    protokoll = os.path.join(HIER, "Paket", f"Runde-{stempel()}")
    bilanz = Bilanz(protokoll)
    probe = os.path.join(protokoll, probebuendel(paket))
    probeAnlegen(paket, probe, os.path.join(HIER, "Beiwerk", "Berechtigungen.plist"), bilanz)
    saat = os.path.join(protokoll, "saat")
    saatErzeugen(HIER, saat)
    ok = runde(probe, saat, bilanz)
    bilanz.sag("Protokoll:", protokoll)
    return ok


def packziel(ziel, name):
    """Der Ordner, in den `--packen` schreibt. **ZIEL ist der Elternordner**;
    den Namen `Rundenpaket-<Fassung>-<Stufe>` hängt der Treiber selbst an.

    Wer das schon fertige Ziel übergibt, bekäme ein Rundenpaket im
    Rundenpaket — im Gast läge dann neben `runde.py --laufen` kein Manifest,
    und der Lauf startete nicht. Das wird abgewiesen statt stillschweigend
    verschachtelt (v77): Was ein Skript selbst abfangen kann, gehört nicht in
    die Aufmerksamkeit dessen, der es ruft (Lehre aus R75-02).

    **Geprüft wird der Ort, nicht die Schreibweise (R77-02, E243, v78).** Bis
    1.9.6 sah der Wächter nur den letzten Bestandteil des Aufrufs an, bevor er
    ihn absolut machte — `.` wurde als `.` geprüft, nicht als der Ordner, den
    es benennt. Durchs Netz fielen damit `.`, `..` aus einem Unterordner, jeder
    Unterordner innerhalb eines Rundenpakets und jeder Aliasname: Abgewiesen
    wurde nur, wer sein Ziel genau so buchstabierte, wie der Wächter es
    erwartete. Jetzt wird zuerst aufgelöst (auch über Aliasnamen), und
    abgewiesen wird, wenn **irgendein** Bestandteil des Ortes mit
    `Rundenpaket-` beginnt.

    Aufgelöst wird zum Prüfen, **gebaut wird aus der Schreibweise** des
    Aufrufs: Sonst stünde nach einem Aliasnamen ein anderer Ordner im
    Packprotokoll als der, den der Aufruf nannte.

    **Geprüft wird der Ort, der entsteht (R78-01, E245, v79).** In 1.9.7
    stand dieselbe Absicht schon hier, aber der Wächter prüfte
    `realpath(ziel)` und baute aus `abspath(ziel)` — und das sind nicht
    dieselben Orte: `realpath` löst einen Aliasnamen auf und geht dann durch
    ein folgendes `..` hinauf, `abspath` streicht das Paar `alias/..` rein
    textlich weg, ohne den Alias anzusehen. Hinter einem Alias über die Grenze
    des Rundenpakets wies der Wächter darum den einen Ordner zu und ließ das
    Paket im anderen anlegen — in beide Richtungen: Zeigt ein Aliasname im
    Rundenpaket nach draußen, wurde `…/Rundenpaket-x/<Alias>/..` angenommen
    und das Paket landete doch im Rundenpaket; zeigt einer von draußen hinein,
    wurde `…/<Alias>/..` abgewiesen, obwohl es wieder hinausführt. Beide Fälle
    stehen in `packzielSelbsttest`. Darum steht die Reihenfolge
    jetzt fest: **erst den Ordner bilden, der wirklich beschrieben wird, dann
    dessen Ort auflösen und prüfen.** `packzielSelbsttest` hält das an jedem
    angenommenen Fall nach — eine Zusage, die nur im Kommentar steht, ist keine.

    Rückgabe: (Ordner, None) oder (None, Grund)."""
    gebaut = os.path.abspath(ziel)
    aufgeloest = os.path.realpath(gebaut)
    teile = [t for t in aufgeloest.split(os.sep) if t]
    stelle = next((i for i, t in enumerate(teile) if t.startswith("Rundenpaket-")), None)
    if stelle is not None:
        fuehrend = os.sep if aufgeloest.startswith(os.sep) else ""
        darueber = fuehrend + os.sep.join(teile[:stelle]) if stelle else (fuehrend or ".")
        return None, (f"ZIEL „{ziel}“ liegt in „{teile[stelle]}“ und damit in einem Rundenpaket. "
                      f"ZIEL ist der Ordner darüber — den Namen hängt der Treiber an, sonst läge "
                      f"das Rundenpaket im Rundenpaket und --laufen fände im Gast kein Manifest "
                      f"neben sich. Gemeint war vermutlich: --packen {darueber}")
    return os.path.join(gebaut, name), None


def packen(ziel):
    paket = os.path.join(HIER, "Paket", f"{NAME}.app")
    if not os.path.isdir(paket):
        sys.exit(f"Kein Paket unter {paket} — erst ./bauen.sh mit SIGNATUR.")
    info = plist(os.path.join(paket, "Contents", "Info.plist"))
    name = f"Rundenpaket-{info['CFBundleShortVersionString']}-{info['CFBundleVersion']}"
    ordner, grund = packziel(ziel, name)
    if grund:
        sys.exit(grund)
    if os.path.exists(ordner):
        sys.exit(f"{ordner} gibt es schon — erst in den Papierkorb legen.")
    os.makedirs(ordner)
    bilanz = Bilanz(os.path.join(ordner, "Packprotokoll"))
    probe = os.path.join(ordner, probebuendel(paket))
    gleich = probeAnlegen(paket, probe, os.path.join(HIER, "Beiwerk", "Berechtigungen.plist"), bilanz)
    probeBeschreiben(probe, bilanz)
    saatErzeugen(HIER, os.path.join(ordner, "saat"))
    shutil.copy(os.path.abspath(__file__), os.path.join(ordner, "runde.py"))
    with open(os.path.join(ordner, "PRUEFSUMMEN.txt"), "w", encoding="utf-8") as f:
        f.write(f"Programm im Paket und in der Probe (vor dem Umsignieren, bytegleich: {'ja' if gleich else 'NEIN'}): "
                f"{sha(os.path.join(paket, 'Contents', 'MacOS', NAME))}\n")
        f.write(f"Quellenstand: {info.get('UPQuellenstand', '?')}\nWerkzeugstand: {info.get('UPWerkzeugstand', '?')}\n"
                f"Konfiguration: {info.get('UPKonfiguration', '?')}\nGepackt: {stempel()} auf {rechner()}\n")
    with open(os.path.join(ordner, "LIESMICH.txt"), "w", encoding="utf-8") as f:
        f.write(f"""Rundenpaket {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}) — die Prüfstandsrunde auf einem anderen Mac

Inhalt: {os.path.basename(probe)} (Kopie des Pakets mit der Kennung {KENNUNG} und
dem Anzeigenamen „{probename(info)}“, ad hoc gesiegelt, Manifest ohne Umzugsquelle —
nicht das echte Paket; ihr Container heißt im Finder ebenso), saat/ (Prüfdaten),
runde.py, {ANLEITUNG} (für eine frische virtuelle Maschine), {TERMINALBEFEHL},
PRUEFSUMMEN.txt (Angaben vor dem Umsignieren) und {MANIFEST} (SHA-256 jeder Datei,
nach dem Siegeln). Braucht nur macOS und python3 (3.9 oder neuer), kein Xcode.

Den ganzen Ordner in das Benutzerverzeichnis des Rechners kopieren, dann im Terminal,
angemeldet am Bildschirm (die Prüfstände öffnen Fenster):

    python3 ~/{name}/runde.py --laufen

Das Skript prüft zuerst jede Datei gegen {MANIFEST} und die Signatur der Probe — weicht
etwas ab, startet kein Prüfstand — und nennt die Prüfsumme des Manifests; sie muss der
Zeile „Manifest:“ im Packprotokoll auf dem Mac gleichen. Dann entfernt es die Quarantäne
des Ordners, macht einen ungezählten Vorlauf mit dem ersten Dateidialog — auf einem
frischen System fragt macOS dabei einmal, ob die App Geräte im lokalen Netzwerk suchen
darf; wie das ausbleibt, steht in {ANLEITUNG} —, fährt dann die 58 Läufe (etwa 35
Minuten, jeder Lauf allein — den Rechner derweil nicht benutzen) und schreibt
Protokoll-<Rechner>-<Stempel>/ in diesen Ordner. Diesen Protokollordner zurückbringen.
Danach den Probe-Container entfernen — im Finder heißt er „{probename(info)}“:
~/Library/Containers/{KENNUNG}
""")
    with open(os.path.join(ordner, TERMINALBEFEHL), "w", encoding="utf-8") as f:
        f.write(f"python3 ~/{name}/runde.py --laufen\n")
    with open(os.path.join(ordner, ANLEITUNG), "w", encoding="utf-8") as f:
        f.write(f"""Rundenpaket auf einer frischen virtuellen Maschine — reibungsloser Ablauf

  0. Den Ordner {name} in das Benutzerverzeichnis kopieren. Aus dem Packprotokoll
     auf dem Mac die Zeile „Manifest:“ bereithalten: --laufen nennt zu Beginn dieselbe
     Prüfsumme, sonst ist das Paket nicht das gepackte — dann startet kein Prüfstand.

Damit die Systemabfrage „Darf die Probe nach Geräten in lokalen Netzwerken suchen?“
während der Prüfstände ausbleibt (sie käme sonst beim ersten Öffnen-Dialog und ließe
einen Lauf rot werden), vor dem Start:

  1. Die Probe ({os.path.basename(probe)} aus diesem Ordner) einmal per Doppelklick
     öffnen und wieder beenden — damit kennt macOS sie.
  2. Systemeinstellungen → Datenschutz & Sicherheit → Lokales Netzwerk →
     den Schalter für die Probe einschalten.
  3. Den Container der Probe löschen: ~/Library/Containers/ → Ordner der Probe
     (im Finder „{probename(info)}“) in den Papierkorb — der erste Start hat ihn
     angelegt; die Runde braucht einen frischen.
  4. Das Rundenpaket im Terminal starten (Befehl in {TERMINALBEFEHL}):
         python3 ~/{name}/runde.py --laufen

Empfehlung des Autors vom 16.09.2026; macOS merkt sich die Erlaubnis für die Probe,
bis die virtuelle Maschine zurückgesetzt wird.
""")
    try:
        summe = manifestSchreiben(ordner)
    except OSError as fehler:
        bilanz.sag(f"MANIFEST ✗ — {fehler.filename} nicht lesbar ({fehler.strerror}); das Rundenpaket ist unvollständig")
        return False
    bilanz.sag(f"Manifest: {summe} ({len(manifestDateien(ordner))} Dateien) — im Gast nennt --laufen dieselbe Prüfsumme")
    bilanz.sag("Rundenpaket:", ordner)
    return True


def laufen():
    ordner = HIER
    proben = glob.glob(os.path.join(ordner, "Probe-*.app"))
    saat = os.path.join(ordner, "saat")
    if len(proben) != 1 or not os.path.isdir(saat):
        sys.exit("--laufen gehört ins Rundenpaket: genau eine Probe-<Fassung>-<Stufe>.app und saat/ liegen neben runde.py")
    probe = proben[0]
    kurz = befehl("scutil", "--get", "ComputerName").stdout.strip().replace(" ", "-") or "Rechner"
    bilanz = Bilanz(os.path.join(ordner, f"Protokoll-{kurz}-{stempel()}"))
    bilanz.sag("Rundenpaket:", ordner)
    # Erst der Beweis, dann die Quarantäne, dann der erste Start (N67-02, E152).
    ok, gruende = manifestPruefen(ordner)
    if not ok:
        bilanz.sag(f"MANIFEST ✗ — das Rundenpaket ist nicht das gepackte ({len(gruende)} Abweichungen); kein Prüfstand startet:")
        for grund in gruende[:20]:
            bilanz.sag("   ", grund)
        bilanz.sag("Protokoll:", bilanz.ordner)
        return False
    bilanz.sag(f"Manifest: {manifestSumme(ordner)} ✓ ({len(manifestDateien(ordner))} Dateien unverändert) — mit dem Packprotokoll am Mac vergleichen")
    ok, text = probePruefen(probe)
    if not ok:
        bilanz.sag("codesign --verify --strict ✗ — die Signatur der Probe hält nicht; kein Prüfstand startet:", text)
        bilanz.sag("Protokoll:", bilanz.ordner)
        return False
    bilanz.sag("Probe verify --strict: ✓")
    subprocess.run(["xattr", "-dr", "com.apple.quarantine", ordner], capture_output=True)
    with open(os.path.join(ordner, "PRUEFSUMMEN.txt"), encoding="utf-8") as f:
        for zeile in f:
            bilanz.sag("  " + zeile.rstrip())
    ok = runde(probe, saat, bilanz)
    bilanz.sag("Protokoll:", bilanz.ordner)
    return ok


def selbsttest():
    """Die Bewertung an synthetischen Ausgaben — die Abnahmefälle der dreizehnten
    Review (N67-01) und der eigene Fund (stiller Frühausstieg). Kein Prüfstand
    startet, kein Paket wird gebraucht."""
    syntax()
    P = "Paket: org.3ducation.Unterrichtsplanung.probe 3.1.0 (115), Quellenstand abcabcabcabc…, Werkzeugstand d840422ba290…"
    F = "Paket: org.3ducation.Unterrichtsplanung 3.1.0 (115), Quellenstand abcabcabcabc…, Werkzeugstand d840422ba290…"
    def abbruch(stelle="vorbereitet", gemeldet=None):
        gemeldet = stelle if gemeldet is None else gemeldet
        return ["UEBERGANGSTEST (einschalten)", "  ✓ Planung geladen — Stand aus",
                f"  UEBERGANG_ABBRUCH={stelle}: Der Prozess endet nach diesem Schritt",
                abbruchzeile(gemeldet) if gemeldet else "UEBERGANG_ABBRUCH: harter Abbruch nach"]
    # (Beschreibung, Zeilen, Rückgabe, erwartet, Auftrag, verlangte Abbruchstelle, soll bestehen)
    V = "vorbereitet"
    faelle = [
        ("nur Paketzeile und Rückgabe 0 besteht nicht", [P], 0, 0, "KLICKTEST", None, False),
        ("Zusicherungen ohne Ende bestehen nicht", [P, "KLICKTEST a ✓", "KLICKTEST b ✓", "KLICKTEST c ✓"], 0, 0, "KLICKTEST", None, False),
        ("stiller Frühausstieg (kein ✓, kein ✗, kein Ende) besteht nicht", [P, "KLICKTEST keine Planung"], 0, 0, "KLICKTEST", None, False),
        ("Ende ohne eine einzige Zusicherung besteht nicht", [P, f"{ENDE} KLICKTEST"], 0, 0, "KLICKTEST", None, False),
        ("ein ✗ vor dem Ende besteht nicht", [P, "KLICKTEST a ✓", "KLICKTEST ✗ b", f"{ENDE} KLICKTEST"], 0, 0, "KLICKTEST", None, False),
        ("falsche Paketzeile besteht nicht", [F, "KLICKTEST a ✓", f"{ENDE} KLICKTEST"], 0, 0, "KLICKTEST", None, False),
        ("das Ende eines anderen Prüfstands zählt nicht", [P, "KLICKTEST a ✓", f"{ENDE} TOURTEST"], 0, 0, "KLICKTEST", None, False),
        ("falsche Rückgabe besteht nicht", [P, "KLICKTEST a ✓", f"{ENDE} KLICKTEST"], 1, 0, "KLICKTEST", None, False),
        ("Frist besteht nicht", [P, "KLICKTEST a ✓"], "FRIST", 0, "KLICKTEST", None, False),
        ("vollständiger Lauf besteht", [P, "KLICKTEST a ✓", "KLICKTEST b ✓", f"{ENDE} KLICKTEST"], 0, 0, "KLICKTEST", None, True),
        ("Ende darf vor Zeilen der Fehlerausgabe stehen", [P, "KLICKTEST a ✓", f"{ENDE} KLICKTEST", "2026-09-17 … NSWindow warning"], 0, 0, "KLICKTEST", None, True),
        # v80: Ein Schritt des Lernendentests, dessen Blatt noch fehlt, ist rot — der Lauf besteht nicht.
        ("Lernendentest mit offenem Schritt besteht nicht", [P, "LERNENDENTEST (versiegelt)", "  ✓ entsperrt",
         "  ✗ Blatt „Lernende“ (⌘L): Gruppe anlegen, Namen von Hand — kommt mit AP7", f"{ENDE} LERNENDENTEST"],
         0, 0, "LERNENDENTEST", None, False),
        ("vollständiger Lernendentest besteht", [P, "LERNENDENTEST (jahreswechsel)", "  ✓ neue Planung angelegt",
         f"{ENDE} LERNENDENTEST"], 0, 0, "LERNENDENTEST", None, True),
        ("gewollter Abbruch (Exit 3) mit der Zeile des Dienstes an der verlangten Stelle besteht", [P] + abbruch(), 3, 3, "UEBERGANGSTEST", V, True),
        ("Rückgabe 3 ohne die Abbruchzeile besteht nicht", [P, "UEBERGANGSTEST (einschalten)", "  ✓ Planung geladen"], 3, 3, "UEBERGANGSTEST", V, False),
        ("Abbruch mit Ende-Zeile besteht nicht — regulär beendet statt abgebrochen", [P] + abbruch() + [f"{ENDE} UEBERGANGSTEST"], 3, 3, "UEBERGANGSTEST", V, False),
        ("Abbruch ohne eine einzige Zusicherung besteht nicht", [P, abbruch()[0], abbruch()[2], abbruch()[3]], 3, 3, "UEBERGANGSTEST", V, False),
        # Die vier Fälle der vierzehnten Review (N68-01): Die gemeldete Stelle muss die verlangte sein.
        ("verlangt „vorbereitet“, gemeldet „vorbereitet“ besteht", [P] + abbruch("vorbereitet"), 3, 3, "UEBERGANGSTEST", "vorbereitet", True),
        ("verlangt „einsetzen“, gemeldet „vorbereitet“ besteht nicht", [P] + abbruch("einsetzen", "vorbereitet"), 3, 3, "UEBERGANGSTEST", "einsetzen", False),
        ("verlangt „aufgeraeumt“, gemeldet „uebergeben“ besteht nicht", [P] + abbruch("aufgeraeumt", "uebergeben"), 3, 3, "UEBERGANGSTEST", "aufgeraeumt", False),
        ("Abbruchzeile ohne Stelle besteht nicht", [P] + abbruch("einsetzen", ""), 3, 3, "UEBERGANGSTEST", "einsetzen", False),
        ("Abbruch ohne verlangte Stelle besteht nicht — der Treiber muss sagen, was er verlangt", [P] + abbruch(), 3, 3, "UEBERGANGSTEST", None, False),
        # Das Abschluss-Protokoll (N67-01 Rest, v69): Vor dem Abschluss beendet heißt nicht bestanden.
        ("✓, dann ABGEBROCHEN mit Rückgabe 0 besteht nicht", [P, "KLICKTEST a ✓", f"{ABGEBROCHEN} KLICKTEST ✗ — beendet vor dem Abschluss"], 0, 0, "KLICKTEST", None, False),
        ("ABGEBROCHEN und dennoch ENDE besteht nicht", [P, "KLICKTEST a ✓", f"{ABGEBROCHEN} KLICKTEST ✗ — beendet vor dem Abschluss", f"{ENDE} KLICKTEST"], 0, 0, "KLICKTEST", None, False),
    ]
    alle = True
    for text, zeilen, code, erwartet, auftrag, stelle, soll in faelle:
        ist = bewerten(zeilen, code, erwartet, P, auftrag, stelle)[0]
        gilt = ist == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} {text}" + ("" if gilt else f" — Bewertung sagt {'bestanden' if ist else 'nicht bestanden'}"))
    # Die Gegenprobe (N67-01 Rest): (Beschreibung, Zeilen, Rückgabe, soll bestehen)
    frueh = "KLICKTEST PRUEFSTAND_FRUEHES_ENDE: Der Prozess endet jetzt regulär, vor dem Abschluss des Prüfstands"
    abgebrochen = f"{ABGEBROCHEN} KLICKTEST ✗ — beendet vor dem Abschluss"
    gegenfaelle = [
        ("früher regulärer Ausstieg mit ENDE besteht die Gegenprobe nicht — der Befund", [P, "KLICKTEST a ✓", frueh, f"{ENDE} KLICKTEST"], 0, False),
        ("früher Ausstieg mit ABGEBROCHEN und ohne ENDE besteht die Gegenprobe", [P, "KLICKTEST a ✓", frueh, abgebrochen], 0, True),
        ("ABGEBROCHEN und dennoch ENDE besteht die Gegenprobe nicht — widersprüchlich", [P, "KLICKTEST a ✓", frueh, abgebrochen, f"{ENDE} KLICKTEST"], 0, False),
        ("stiller Ausstieg ohne beides besteht die Gegenprobe nicht — nichts bewiesen", [P, "KLICKTEST a ✓", frueh], 0, False),
        ("die Abbruchmeldung eines anderen Prüfstands zählt nicht", [P, "KLICKTEST a ✓", frueh, f"{ABGEBROCHEN} TOURTEST ✗"], 0, False),
        # Die Tabelle der fünfzehnten Review (N69-01) und die eigenen Fälle (v70):
        ("N69-01, der Fall des Berichts: nur ABGEBROCHEN, Rückgabe 1, fremde Paketzeile — besteht nicht", [abgebrochen], 1, False),
        ("N69-01: Paketzeile fehlt — besteht nicht", ["KLICKTEST a ✓", frueh, abgebrochen], 0, False),
        ("N69-01: fremde Paketzeile (das echte Paket) — besteht nicht", [F, "KLICKTEST a ✓", frueh, abgebrochen], 0, False),
        ("N69-01: keine Zusicherung vor dem Haken — besteht nicht", [P, frueh, abgebrochen], 0, False),
        ("N69-01: Zusicherung erst nach dem Haken — besteht nicht", [P, frueh, "KLICKTEST a ✓", abgebrochen], 0, False),
        ("N69-01: Hakenzeile fehlt — besteht nicht", [P, "KLICKTEST a ✓", abgebrochen], 0, False),
        ("N69-01: Hakenzeile zweimal — besteht nicht", [P, "KLICKTEST a ✓", frueh, frueh, abgebrochen], 0, False),
        ("N69-01: Rückgabe 1 — besteht nicht", [P, "KLICKTEST a ✓", frueh, abgebrochen], 1, False),
        ("N69-01: Frist statt Rückgabe — besteht nicht", [P, "KLICKTEST a ✓", frueh, abgebrochen], "FRIST", False),
        ("N69-01: ABGEBROCHEN zweimal — besteht nicht", [P, "KLICKTEST a ✓", frueh, abgebrochen, abgebrochen], 0, False),
        ("N69-01: ABGEBROCHEN vor dem Haken — besteht nicht", [P, "KLICKTEST a ✓", abgebrochen, frueh], 0, False),
        ("N69-01: nach ABGEBROCHEN noch eine Prüfstandszeile — besteht nicht", [P, "KLICKTEST a ✓", frueh, abgebrochen, "KLICKTEST b ✓"], 0, False),
        ("N69-01: eine fremde ✗-Zeile dazu — ein anderer Befund, besteht nicht", [P, "KLICKTEST a ✓", "KLICKTEST b ✗", frueh, abgebrochen], 0, False),
        ("N69-01: fremde Zeilen ohne Kennzeichen (stderr) stören nicht", [P, "KLICKTEST a ✓", frueh, abgebrochen, "irgendein Systemhinweis"], 0, True),
    ]
    for text, zeilen, code, soll in gegenfaelle:
        ist = gegenprobeBewerten(zeilen, code, P, "KLICKTEST")[0]
        gilt = ist == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Gegenprobe: {text}" + ("" if gilt else f" — Gegenprobe sagt {'bestanden' if ist else 'nicht bestanden'}"))
    # Der Ausgang in Worten (E163): drei Wege, drei Sätze.
    for text, zeilen, code, erwartetText in [
        ("vollständig", [P, "KLICKTEST a ✓", frueh, abgebrochen], 0, "vor dem Abschluss beendet und abgewiesen — wie verlangt"),
        ("der Befund", [P, "KLICKTEST a ✓", frueh, f"{ENDE} KLICKTEST"], 0, "Voraussetzung nicht erfüllt: ABGEBROCHEN einmal, zuletzt, ENDE fehlt"),
        ("Rückgabe 1", [P, "KLICKTEST a ✓", frueh, abgebrochen], 1, "Voraussetzung nicht erfüllt: Rückgabe 0"),
    ]:
        _, v, bewertungOk = gegenprobeBewerten(zeilen, code, P, "KLICKTEST")
        ist = gegenprobeAusgang(v, bewertungOk)
        gilt = ist == erwartetText
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Gegenprobe, Ausgang „{text}“: {ist}")
    # Das Merkmal Korrektur am Paket: Die Zeile des Klicktests muss stehen und ✓ tragen.
    for text, zeilen, soll in [
        ("gelesen — belegt", [P, "KLICKTEST Korrektur aus der Datei: 1 gelesen ✓"], True),
        ("keine in der Planung — nicht belegt", [P, "KLICKTEST Korrektur aus der Datei: keine in dieser Planung — übersprungen"], False),
        ("die Zeile fehlt — nicht belegt", [P, "KLICKTEST Hausaufgabe an ✓, aus ✓"], False),
        ("gelesen, aber mit ✗ — nicht belegt", [P, "KLICKTEST Korrektur aus der Datei: 0 gelesen ✗"], False),
    ]:
        gilt = korrekturBelegt(zeilen) == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Korrektur aus der Saat: {text}")
    # Das Merkmal Vorbereitung am Paket (v93): an und aus, beides ✓.
    for text, zeilen, soll in [
        ("an und aus — belegt", [P, "KLICKTEST Vorbereitung an ✓, aus ✓"], True),
        ("aus mit ✗ — nicht belegt", [P, "KLICKTEST Vorbereitung an ✓, aus ✗"], False),
        ("übersprungen — nicht belegt", [P, "KLICKTEST Vorbereitung: kein freies Vorhaben in dieser Planung — übersprungen"],
         False),
        # Die zweite Zeile beginnt wie die belegende; nur die zwei Haken unterscheiden (H2-04).
        ("übersprungen an der Korrektur — nicht belegt",
         [P, "KLICKTEST Vorbereitung an der Korrektur: keine Korrektur in dieser Planung — übersprungen"], False),
        ("die Zeile fehlt — nicht belegt", [P, "KLICKTEST Korrektur an ✓, aus ✓"], False),
    ]:
        gilt = vorbereitungBelegt(zeilen) == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Vorbereitung am Paket: {text}")
    # Das Ablegen auf eine Kachel (v88, AZ1): Jede Marke genau einmal, jede Zeile mit ✓ und ohne ✗ (Z-AZ1N-10).
    ganz = [P] + [f"KLICKTEST Ablegen auf eine Kachel: {marke}: … ✓" for marke in ABLEGEMARKEN]
    for text, zeilen, soll in [
        ("alle neun Teile grün — belegt", ganz, True),
        ("ein Teil rot — nicht belegt", ganz[:-1] + ["KLICKTEST Ablegen auf eine Kachel: abgewiesen bei offenem Vorhaben-Blatt ✗"], False),
        ("ein Teil fehlt — nicht belegt", ganz[:-1], False),
        ("ein Teil doppelt — nicht belegt", ganz + [ganz[-1]], False),
        ("Voraussetzung fehlt — nicht belegt", [P, "KLICKTEST Ablegen auf eine Kachel: ein Blatt steht vor dem Raster ✗"], False),
        ("die Zeilen fehlen — nicht belegt", [P, "KLICKTEST Korrektur aus der Datei: 1 gelesen ✓"], False),
        ("ohne Zeichen — nicht belegt", ganz[:-1] + ["KLICKTEST Ablegen auf eine Kachel: abgewiesen bei offenem Vorhaben-Blatt"], False),
    ]:
        gilt = ablegenBelegt(zeilen) == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Ablegen auf eine Kachel: {text}")
    for argumente, soll in ((["--klicktest"], "KLICKTEST"), (["--entsperrtest", "passphrase"], "ENTSPERRTEST"),
                            (["--uebergangstest", "einschalten"], "UEBERGANGSTEST"),
                            (["--materialtest"], "MATERIALTEST")):
        gilt = auftragsname(argumente) == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Auftragsname {argumente} → {soll}")
    # Das Ziel von --packen (v77): ZIEL ist der Elternordner. Ein ZIEL, das
    # schon ein Rundenpaket benennt, wird abgewiesen — sonst läge das
    # Rundenpaket im Rundenpaket, und im Gast fände --laufen kein Manifest.
    # Hier nur Schreibweisen; die Lage prüft `packzielSelbsttest` (v78).
    for ziel, sollGrund in (("Paket", False), ("Paket/", False), (".", False),
                            ("Rundenpakete", False),   # nur der genaue Präfix zählt
                            ("Paket/Rundenpaket-3.1.0-115", True),
                            ("Paket/Rundenpaket-3.1.0-115/", True),
                            ("/tmp/Rundenpaket-0.0.0-0", True)):
        ordner, grund = packziel(ziel, "Rundenpaket-3.1.0-115")
        gilt = (grund is not None) == sollGrund and (ordner is None) == sollGrund
        if gilt and sollGrund:
            # Die Meldung muss den richtigen Aufruf nennen, nicht nur abweisen (B65).
            gilt = "--packen" in grund and "Rundenpaket" in grund
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Ziel von --packen „{ziel}“: "
              + ("abgewiesen" if sollGrund else "angenommen")
              + ("" if gilt else f" — der Treiber sagt {'abgewiesen' if grund else 'angenommen'}"))

    # Die Vorbedingung von Lauf 02 (E862, E863): leer, wenn `defaults read` mit Rückgabe ≠ 0 endet. Die Meldung geht in
    # das Urteil nicht ein. Die Meldungen der Fälle macOS 26 und macOS 27 stehen als Beleg der Messung (macOS 26 am Mac,
    # macOS 27 in der VM, 26.10.2026), wörtlich bis auf den Pfad; die übrigen sind gebaut. Die Meldung geht in den
    # Hinweis (`leerHinweis`, unten).
    for text, rueckgabe, ausgabe, soll in [
        ("macOS 26: Domäne gibt es nicht — leer", 1,
         "2026-10-26 16:36:54.847 defaults[22847:3301547] \nDomain /Users/x/gibt-es-nicht does not exist\n", True),
        ("macOS 27: Domäne gibt es nicht — leer", 1, "Error: Domain '/Users/x/gibt-es-nicht' not found.\n", True),
        ("anderer Fehler — zählt als leer (E863)", 1, "defaults: unbekannter Fehler", True),
        ("Domäne mit Antworten — nicht leer", 0, '{\n    "unterrichtsplanung.autoexport.gefragt" = 1;\n}', False),
        ("Rückgabe 0, ein Wert enthält „does not exist“ — nicht leer", 0, '{\n    x = "does not exist";\n}', False),
    ]:
        gilt = domaeneLeerAus(rueckgabe) == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Vorbedingung von Lauf 02: {text}")
    # Worauf „leer“ beruht (E863-R-01): die Fälle macOS 26 und macOS 27 wie gemessen bis auf den Pfad, macOS 26 mit Zeile
    # des Zeitstempels davor; der Container-Fall trägt die gemessene Form mit dem Pfad, den die Runde in der VM fragt; die
    # übrigen sind gebaut (E863-N4-01).
    for text, rueckgabe, ausgabe, soll in [
        ("macOS 26", 1, "2026-10-26 16:36:54.847 defaults[22847:3301547] \nDomain /Users/x/gibt-es-nicht does not exist\n",
         "defaults read (Rückgabe 1): Domain /Users/x/gibt-es-nicht does not exist"),
        ("macOS 27", 1, "Error: Domain '/Users/x/gibt-es-nicht' not found.\n",
         "defaults read (Rückgabe 1): Error: Domain '/Users/x/gibt-es-nicht' not found."),
        ("ohne Ausgabe", 1, "", "defaults read (Rückgabe 1): keine Ausgabe"),
        ("macOS 27, Pfad im Container wie in der VM — das Ende bleibt", 1, "Error: Domain '/Users/developer/Library/"
         "Containers/org.3ducation.Unterrichtsplanung.probe/Data/Library/Preferences/org.3ducation.Unterrichtsplanung."
         "probe' not found.\n", "defaults read (Rückgabe 1): Error: Domain '/Users/developer/Library/Containers/"
         "org.3ducation.Unterrichtsplanung.probe/Data/Library/Preferences/org.3ducation.Unterrichtsplanung.probe' not found."),
    ]:
        ist = leerHinweis(rueckgabe, ausgabe)
        gilt = ist == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Hinweis zu „leer“: {text}" + ("" if gilt else f" — ergibt „{ist}“"))
    # Die Auskunft, wenn sie nicht leer ist (E862-R03): Schlüssel der obersten Ebene, die der App zuerst.
    for text, ausgabe, fehler, soll in [
        ("Schlüssel der App und fremde", '{\n    NSNavPanelExpandedSizeForOpenMode = "{924, 448}";\n'
         '    "NSWindow Frame planungsfenster" = "540 235 1480 940 0 0 2560 1410 ";\n'
         '    "unterrichtsplanung.updates.erlaubt" = 0;\n    "unterrichtsplanung.autoexport.gefragt" = 1;\n}', "",
         "defaults kennt noch: unterrichtsplanung.autoexport.gefragt, unterrichtsplanung.updates.erlaubt, "
         "NSNavPanelExpandedSizeForOpenMode, NSWindow Frame planungsfenster"),
        ("nur fremde, verschachtelt nicht mitgezählt", '{\n    NSOSPLastRootDirectory = {length = 688, bytes = 0x62};\n'
         '    Liste =     (\n        "a = b"\n    );\n}', "", "defaults kennt noch: Liste, NSOSPLastRootDirectory"),
        ("keine Schlüssel, nur eine Meldung", "", "defaults: unbekannter Fehler\nzweite Zeile",
         "defaults read: defaults: unbekannter Fehler"),
        ("nur die Klammern (R2-06)", "{\n}\n", "", "defaults read: keine Schlüssel"),
        ("Anführungszeichen im Schlüssel — nur das umschließende Paar fällt (R4-01; Zeile wie am Lauf)",
         '{\n    "mit \\\\"Zitat\\\\"" = 2;\n}\n', "", 'defaults kennt noch: mit \\\\"Zitat\\\\"'),
        ("gar keine Ausgabe", "", "", "defaults read: keine Ausgabe"),
    ]:
        ist = domaeneAuskunft(ausgabe, fehler)
        gilt = ist == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Auskunft der Vorbedingung: {text}" + ("" if gilt else f" — ergibt „{ist}“"))
    # Die Gegenprobe am beiseitegelegten Stück (R2-01, R3-01): je Schlüssel einzeln gefragt; im Zweifel sieht sie nichts.
    for text, rueckgaben, soll in [
        ("jeder Schlüssel gelesen (Rückgabe 0) — sieht", {"unterrichtsplanung.updates.erlaubt": 0, "schlüssel": 0},
         (True, [])),
        ("ein Schlüssel nicht gelesen — sieht nicht, nennt ihn",
         {"unterrichtsplanung.updates.erlaubt": 0, "NSWindow Frame planungsfenster": 1},
         (False, ["NSWindow Frame planungsfenster"])),
        ("kein Schlüssel gelesen — sieht nicht", {"a": 1, "b": 2}, (False, ["a", "b"])),
        ("ohne Schlüssel — keine Gegenprobe, kein Beleg", {}, (None, [])),
    ]:
        ist = pruefwegSiehtAus(rueckgaben)
        gilt = ist == soll
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Gegenprobe der Vorbedingung: {text}" + ("" if gilt else f" — ergibt {ist}"))
    # Das Urteil aus den Zeugen (R2-02): (kennt, Auskunft, Datei liegt, Ablage liegt, sieht, beendet) → ok, Teil der Zeile.
    for text, zeugen, soll, teil in [
        ("alles leer, Gegenprobe ✓", (False, "", False, False, True, True), True, "beiseite ✓; Gegenprobe am"),
        ("alles leer, keine Gegenprobe möglich", (False, "", False, False, None, True), True, "Gegenprobe nicht möglich"),
        ("Datei liegt, defaults kennt sie nicht", (False, "", True, False, True, True), False, "✗ — die Datei liegt noch"),
        ("defaults kennt die Domäne", (True, "defaults kennt noch: x", False, False, True, True), False,
         "✗ — defaults kennt noch: x"),
        ("defaults kennt sie, ohne Auskunft", (True, "", False, False, True, True), False, "✗ — defaults kennt die Domäne"),
        ("Ablage liegt", (False, "", False, True, True, True), False, "✗ — die Ablage liegt noch"),
        ("Gegenprobe rot", (False, "", False, False, False, True), False, "✗ — der Prüfweg sieht"),
        ("Gegenprobe rot, nennt den Schlüssel", (False, "", False, False, False, True, ["x"]), False, "(fehlt: x)"),
        ("cfprefsd blieb, sonst leer", (False, "", False, False, True, False), True, "; cfprefsd blieb über 5 s"),
        ("leer, mit dem Hinweis als Anmerkung (E863-R-01)", (False, "defaults read (Rückgabe 1): y", False, False, True, True),
         True, "✓; Gegenprobe am beiseitegelegten Stück ✓; defaults read (Rückgabe 1): y"),
    ]:
        ok, zeile = vorbedingungUrteil(*zeugen)
        # Eine Auskunft steht genau einmal — als Grund, wenn defaults die Domäne kennt, sonst als Anmerkung (N-01).
        gilt = ok == soll and teil in zeile and (not zeugen[1] or zeile.count(zeugen[1]) == 1)
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} Urteil der Vorbedingung: {text}" + ("" if gilt else f" — „{zeile.strip()}“"))

    alle = packzielSelbsttest() and alle
    alle = manifestSelbsttest() and alle
    print("Selbsttest des Rundentreibers:", "bestanden" if alle else "mit Befund ✗")
    return alle


def packzielSelbsttest():
    """Das Ziel von `--packen` an einem echten Arbeitsverzeichnis (R77-02, E243,
    v78). Die Fälle in `selbsttest()` prüfen nur Schreibweisen; sie laufen im
    Fassungsordner und können darum nicht sehen, ob ein `.` in ein Rundenpaket
    zeigt. Hier wird die Lage hergestellt: ein Wegwerf-Rundenpaket im
    Temporärordner, hinein gewechselt, geprüft, zurück."""
    import tempfile
    alle = True

    def fall(text, gilt, grund=""):
        nonlocal alle
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} {text}" + ("" if gilt or not grund else f" — {grund}"))

    NAME = "Rundenpaket-3.1.0-115"

    def wache(text, ziel, erwartet, gebaut=None):
        """Ein Fall am Wächter. `erwartet` ist „ab“ oder „an“; `gebaut` nennt
        bei „an“ den Ordner, den die Rückgabe tragen muss — die Schreibweise
        zählt, nicht die Auflösung.

        **An jedem angenommenen Fall wird die Zusage des Wächters mitgeprüft**
        (R78-01, E245, v79): Der Ordner, der wirklich entsteht, darf in keinem
        Rundenpaket liegen — gemessen am **aufgelösten** Ort seines
        Elternordners, nicht an dessen Schreibweise. Bis 1.9.7 prüfte der
        Wächter einen Pfad und baute einen anderen; dass beide denselben Ort
        meinen, stand nur im Kommentar. Ein künftiger Fall bekommt diese
        Prüfung von hier aus von selbst."""
        ordner, grund = packziel(ziel, NAME)
        if erwartet == "ab":
            fall(text, grund is not None and ordner is None, f"angenommen: {ordner}")
            return
        if grund is not None or ordner is None:
            fall(text, False, f"abgewiesen: {grund}")
            return
        if gebaut is not None and ordner != os.path.join(gebaut, NAME):
            fall(text, False, f"gebaut: {ordner}")
            return
        ort = os.path.realpath(os.path.dirname(ordner))
        liegtIn = next((t for t in ort.split(os.sep) if t.startswith("Rundenpaket-")), None)
        fall(text, liegtIn is None, f"der angenommene Ordner liegt in „{liegtIn}“: {ort}")

    zurueck = os.getcwd()
    with tempfile.TemporaryDirectory() as wurzel:
        wurzel = os.path.realpath(wurzel)
        paket = os.path.join(wurzel, "Rundenpaket-0.0.0-0")
        drin = os.path.join(paket, "saat")
        gewoehnlich = os.path.join(wurzel, "Ausgabe")
        kind = os.path.join(gewoehnlich, "kind")
        for d in (drin, kind):
            os.makedirs(d)
        alias = os.path.join(wurzel, "Abkuerzung")
        os.symlink(paket, alias)
        aliasGewoehnlich = os.path.join(wurzel, "Ablage")
        os.symlink(gewoehnlich, aliasGewoehnlich)
        # Zwei Aliasnamen über die Grenze des Rundenpakets: Erst an ihnen gehen
        # das Auflösen und das textliche Streichen eines `..` auseinander
        # (R78-01) — `realpath` löst zuerst auf und geht dann hinauf, `abspath`
        # streicht das Paar `alias/..` weg, ohne den Alias anzusehen.
        os.symlink(os.path.join("..", "Ausgabe", "kind"), os.path.join(paket, "hinaus"))
        os.symlink(os.path.join("..", "Rundenpaket-0.0.0-0", "saat"),
                   os.path.join(gewoehnlich, "hinein"))
        try:
            os.chdir(paket)
            wache("„.“ im Rundenpaket wird abgewiesen", ".", "ab")

            os.chdir(drin)
            wache("„..“ aus einem Unterordner des Rundenpakets wird abgewiesen", "..", "ab")
            wache("ein Unterordner im Rundenpaket wird abgewiesen", ".", "ab")

            os.chdir(wurzel)
            wache("ein Aliasname auf ein Rundenpaket wird abgewiesen", "Abkuerzung", "ab")

            os.chdir(gewoehnlich)
            wache("„.“ in einem gewöhnlichen Ordner wird angenommen", ".", "an", gewoehnlich)

            os.chdir(wurzel)
            wache("ein gewöhnlicher Unterordner wird angenommen", "Ausgabe", "an", gewoehnlich)

            # Aufgelöst wird zum Prüfen, gebaut wird wie bisher: Der Pfad
            # behält die Schreibweise des Aufrufs, sonst stünde plötzlich ein
            # anderer Ordnername im Packprotokoll.
            wache("gebaut wird aus der Schreibweise, nicht aus der Auflösung",
                  "Ablage", "an", aliasGewoehnlich)

            # Die drei Fälle zu R78-01: Geprüft werden muss der Ort, der
            # entsteht — sonst weist der Wächter den einen Ordner zu und legt
            # das Paket in einem anderen an.
            wache("ein Aliasname aus dem Rundenpaket heraus, gefolgt von „..“, wird abgewiesen",
                  os.path.join("Rundenpaket-0.0.0-0", "hinaus", ".."), "ab")
            wache("ein Aliasname in ein Rundenpaket hinein wird abgewiesen",
                  os.path.join("Ausgabe", "hinein"), "ab")
            wache("ein Aliasname in ein Rundenpaket hinein, gefolgt von „..“, wird angenommen — "
                  "er führt wieder hinaus", os.path.join("Ausgabe", "hinein", ".."), "an", gewoehnlich)
        finally:
            os.chdir(zurueck)
    return alle


def manifestSelbsttest():
    """Das Rundenpaket beweist seine Unversehrtheit (N67-02): an einem Wegwerf-Paket
    im Temporärordner — geändert, fehlend, zusätzlich, verify eingespritzt."""
    import tempfile
    alle = True

    def fall(text, gilt, grund=""):
        nonlocal alle
        alle = alle and gilt
        print(f"  {'✓' if gilt else '✗'} {text}" + ("" if gilt or not grund else f" — {grund}"))

    with tempfile.TemporaryDirectory() as wurzel:
        paket = os.path.join(wurzel, "Rundenpaket-0.0.0-0")
        for rel, inhalt in (("Probe-0.0.0-0.app/Contents/MacOS/x", b"programm"), ("Probe-0.0.0-0.app/Contents/Info.plist", b"<plist/>"),
                            ("saat/klartext.json", b"{}"), ("runde.py", b"# skript"), ("LIESMICH.txt", b"lies"),
                            ("Anleitung-VM.txt", b"anleitung"), ("Terminalbefehl.txt", b"befehl"), ("PRUEFSUMMEN.txt", b"summen")):
            pfad = os.path.join(paket, rel)
            os.makedirs(os.path.dirname(pfad), exist_ok=True)
            with open(pfad, "wb") as f:
                f.write(inhalt)
        os.makedirs(os.path.join(paket, "Packprotokoll"))
        with open(os.path.join(paket, "Packprotokoll", "runde.txt"), "w") as f:
            f.write("Packprotokoll\n")
        try:
            summe = manifestSchreiben(paket)
            fall("Manifest geschrieben (8 Dateien, Packprotokoll ausgenommen)", isinstance(summe, str) and len(summe) == 64
                 and sum(1 for _ in open(os.path.join(paket, MANIFEST), encoding="utf-8")) == 8)
            ok, gruende = manifestPruefen(paket)
            fall("unverändertes Paket besteht", ok and not gruende, "; ".join(gruende))
            # Ein Ordner, der sich nicht lesen lässt: benannt, nicht übergangen —
            # beim Prüfen wie beim Schreiben (R75-02, v76).
            saat = os.path.join(paket, "saat")
            os.chmod(saat, 0)
            try:
                ok, gruende = manifestPruefen(paket)
                fall("ein unlesbarer Ordner wird benannt, nicht übergangen",
                     not ok and any("saat" in g and "nicht lesbar" in g for g in gruende), "; ".join(gruende))
                try:
                    manifestSchreiben(paket)
                    fall("über einem unlesbaren Ordner entsteht kein Manifest", False, "geschrieben")
                except OSError:
                    fall("über einem unlesbaren Ordner entsteht kein Manifest", True)
            finally:
                os.chmod(saat, 0o755)
                summe = manifestSchreiben(paket)
            with open(os.path.join(paket, "saat", "klartext.json"), "ab") as f:
                f.write(b" ")
            ok, gruende = manifestPruefen(paket)
            fall("eine geänderte Saatdatei wird benannt", not ok and any("saat/klartext.json" in g and "anders" in g for g in gruende), "; ".join(gruende))
            with open(os.path.join(paket, "saat", "klartext.json"), "wb") as f:
                f.write(b"{}")
            os.remove(os.path.join(paket, "Terminalbefehl.txt"))
            ok, gruende = manifestPruefen(paket)
            fall("eine fehlende Datei wird benannt", not ok and any("Terminalbefehl.txt" in g and "fehlt" in g for g in gruende), "; ".join(gruende))
            with open(os.path.join(paket, "Terminalbefehl.txt"), "wb") as f:
                f.write(b"befehl")
            with open(os.path.join(paket, "Probe-0.0.0-0.app", "Contents", "Resources.txt"), "wb") as f:
                f.write(b"fremd")
            ok, gruende = manifestPruefen(paket)
            fall("eine zusätzliche Datei im Bündel wird benannt", not ok and any("Resources.txt" in g and "zusätzlich" in g for g in gruende), "; ".join(gruende))
            os.remove(os.path.join(paket, "Probe-0.0.0-0.app", "Contents", "Resources.txt"))
            for harmlos in (".DS_Store", "saat/.DS_Store"):
                with open(os.path.join(paket, harmlos), "wb") as f:
                    f.write(b"finder")
            os.makedirs(os.path.join(paket, "Protokoll-Rechner-2026-09-17-120000"))
            with open(os.path.join(paket, "Protokoll-Rechner-2026-09-17-120000", "runde.txt"), "w") as f:
                f.write("x")
            ok, gruende = manifestPruefen(paket)
            fall(".DS_Store des Finders, Packprotokoll und Protokollordner stören nicht", ok and not gruende, "; ".join(gruende))
            with open(os.path.join(paket, MANIFEST), "ab") as f:
                f.write(b"\n")
            fall("ein verändertes Manifest hat eine andere Prüfsumme", manifestSumme(paket) != summe)
            os.remove(os.path.join(paket, MANIFEST))
            ok, gruende = manifestPruefen(paket)
            fall("ohne Manifest besteht nichts", not ok and any(MANIFEST in g for g in gruende), "; ".join(gruende))
            probe = os.path.join(paket, "Probe-0.0.0-0.app")
            ok, text = probePruefen(probe, verify=lambda p: (1, "invalid signature (eingespritzt)"))
            fall("ein eingespritzter verify-Fehler ist tödlich", not ok and "eingespritzt" in text)
            ok, text = probePruefen(probe, verify=lambda p: (0, ""))
            fall("verify ohne Befund besteht", ok)
        except NameError as e:
            fall("Manifestprüfung vorhanden", False, str(e))
    return alle


def syntax():
    # Im Speicher übersetzt, nicht mit py_compile: Das schriebe __pycache__ in
    # den Fassungsordner — neben den Quellenstand, in den es nicht gehört.
    with open(os.path.abspath(__file__), encoding="utf-8") as f:
        compile(f.read(), __file__, "exec")
    print("Form des Rundentreibers stimmig (compile)")
    return True


if __name__ == "__main__":
    argumente = sys.argv[1:]
    if argumente == ["--syntax"]:
        ok = syntax()
    elif argumente == ["--selbsttest"]:
        ok = selbsttest()
    elif argumente == ["--laufen"]:
        ok = laufen()
    elif len(argumente) == 2 and argumente[0] == "--packen":
        ok = packen(argumente[1])
    elif not argumente:
        ok = imFassungsordner()
    else:
        sys.exit(__doc__)
    sys.exit(0 if ok else 1)
