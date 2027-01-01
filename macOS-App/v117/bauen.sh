#!/bin/bash
# SPDX-FileCopyrightText: 2026 Dominik Kluge
# SPDX-License-Identifier: GPL-3.0-or-later
# ──────────────────────────────────────────────────────────────────────────
#  Unterrichtsplanung — bauen und als App-Paket schnüren
#
#     ./bauen.sh              Release bauen, App-Paket erzeugen
#     ./bauen.sh --debug      Debug bauen (schnellerer Übersetzungslauf)
#     ./bauen.sh --starten    danach gleich öffnen — nur mit geprüftem Siegel und
#                             App Sandbox (R97-08)
#     ./bauen.sh --installieren   zusätzlich nach /Applications legen
#     ./bauen.sh --dmg        zusätzlich ein DMG-Image zur Weitergabe schnüren
#     ./bauen.sh --nur-dmg    kein Neubau: das Abbild um das vorhandene Paket
#                             schnüren — nach der Beglaubigung, damit die App
#                             ihr Ticket behält (./beglaubigen.sh)
#
#  Umgebung:
#     SIGNATUR="Developer ID Application: Name (TEAMID)"
#                             mit dieser Kennung signieren, samt beglaubigtem
#                             Zeitstempel — Bedingung für die Beglaubigung bei
#                             Apple (siehe beglaubigen.sh);
#                             ohne SIGNATUR wird wie bisher ad hoc signiert
#     SCHLUESSELBUND=<Pfad>   Schlüsselbund mit der Kennung, nur für Prüfläufe
#
#  Das Paket trägt den Stand seiner Quellen (./pruefen.sh --stand) als
#  UPQuellenstand in der Info.plist, mitsigniert — beglaubigen.sh verlangt,
#  dass er der aktuelle ist (N51-04). Seit v63 ebenso den Werkzeugstand
#  (UPWerkzeugstand, aus bauumgebung.sh: Xcode, Swift, SDK, Mindestsystem,
#  Ziel, Linker) — beglaubigen.sh verlangt, dass Vermerk, Paket und dieser
#  Rechner denselben tragen (E127, N61-01). Seit v65 (E138, N61-01 Rest)
#  gehört die Konfiguration dazu: Das Paket trägt sie als UPKonfiguration,
#  der Werkzeugstand eines Debug-Baus ist ein anderer, und ein Debug-Bau wird
#  weder signiert weitergegeben noch installiert — er ist der Entwicklungslauf.
#  Seit v73 (E197, R72-01) wird der Stand vor dem Übersetzen bestimmt — ohne
#  stimmiges Inventar wird nicht übersetzt — und danach noch einmal: Weichen
#  beide ab, hat sich während des Übersetzens etwas geändert, und es entsteht
#  kein Paket. Ebenso nach dem Signieren und nach dem Schnüren des Abbilds, den
#  letzten Stellen, an denen Quellen gelesen werden (E201, B49): Weicht der
#  Stand dann ab, wird verworfen.
# ──────────────────────────────────────────────────────────────────────────
set -euo pipefail

HIER="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HIER"
# Die Bauumgebung an einer Stelle (E124): dieselben Linkerargumente wie pruefen.sh.
. "$HIER/bauumgebung.sh"

NAME="Unterrichtsplanung"
KONFIGURATION="release"
STARTEN=0
INSTALLIEREN=0
DMG=0
NURDMG=0
SIGNATUR="${SIGNATUR:-}"
SCHLUESSELBUND="${SCHLUESSELBUND:-}"
SYMBOLBAU=""
BUEHNE=""
PROTOKOLL=""

# Sonst bleiben die mktemp-Ordner bei jedem Abbruch stehen.
trap 'rm -rf "$SYMBOLBAU" "$BUEHNE" "$PROTOKOLL"' EXIT

for arg in "$@"; do
  case "$arg" in
    --debug)        KONFIGURATION="debug" ;;
    --starten)      STARTEN=1 ;;
    --installieren) INSTALLIEREN=1 ;;
    --dmg)          DMG=1 ;;
    --nur-dmg)      DMG=1; NURDMG=1 ;;
    *) echo "Unbekannte Angabe: $arg"; exit 2 ;;
  esac
done

# Ein Debug-Bau ist der Entwicklungslauf (E138, N61-01 Rest): -Onone, mit
# Symboltabelle, ohne strip. Er trägt denselben Quellenstand und dieselbe
# LC_BUILD_VERSION wie das Release — darum sagt das Paket seine Konfiguration
# (UPKonfiguration, unten), und darum entsteht aus ihm weder ein signiertes
# Paket noch ein Abbild noch eine Installation.
if [ "$KONFIGURATION" = "debug" ] && { [ -n "$SIGNATUR" ] || [ "$DMG" = "1" ] || [ "$INSTALLIEREN" = "1" ]; }; then
  echo "Ein Debug-Bau wird weder signiert weitergegeben noch installiert: --debug nur ohne SIGNATUR, --dmg und --installieren (E138)."
  exit 2
fi

PAKET="$HIER/Paket/$NAME.app"

# Was die Signatur eines Pakets oder Abbilds tatsächlich trägt.
signaturBeschreibung() { codesign -dvv "$1" 2>&1; }

# Mit SIGNATUR muss das Paket genau diese Kennung, den Hardened Runtime und
# einen Zeitstempel tragen und darf nicht ad hoc gesiegelt sein — sonst weist
# Apple die Einreichung ab, und zwar erst nach dem Hochladen.
signaturPruefen() {
  [ "$ENTWICKLERSIGNATUR" = "1" ] || return 0
  local b fehler=0
  b="$(signaturBeschreibung "$1")"
  grep -qxF "Authority=$SIGNATUR" <<<"$b" || { echo "Signaturkennung fehlt: $SIGNATUR"; fehler=1; }
  grep -q '^Signature=adhoc' <<<"$b" && { echo "Das Paket ist ad hoc gesiegelt."; fehler=1; }
  grep -q '^CodeDirectory .*runtime' <<<"$b" || { echo "Hardened Runtime fehlt."; fehler=1; }
  grep -q '^Timestamp=' <<<"$b" || { echo "Der beglaubigte Zeitstempel fehlt."; fehler=1; }
  return $fehler
}

# Trägt die Signatur des Pakets die App Sandbox? Als XML-Plist gelesen (`--xml`, plutil; die Punkte des Namens
# maskiert), nicht über die Textform, deren Gestalt codesign nicht zusichert.
sandboxImSiegel() {
  [ "$(codesign -d --entitlements - --xml "$1" 2>/dev/null \
        | plutil -extract 'com\.apple\.security\.app-sandbox' raw -o - - 2>/dev/null || true)" = "true" ]
}

# Darf das Paket starten? Nur mit einem Siegel, das `codesign --verify --strict` besteht, und mit der App Sandbox
# darin — auch ohne Neubau (--nur-dmg), wo der Weg des Signierens nicht durchlaufen wird (R97-08, BJ5-01).
startbereit() {
  codesign --verify --strict "$1" >/dev/null 2>&1 && sandboxImSiegel "$1"
}

signaturZeile() {
  local b
  b="$(signaturBeschreibung "$1")"
  printf 'Team-ID %s, Zeitstempel %s' \
    "$(sed -n 's/^TeamIdentifier=//p' <<<"$b")" "$(sed -n 's/^Timestamp=//p' <<<"$b")"
}

# Developer ID oder ad hoc? Beim Neubau entscheidet SIGNATUR; ohne Neubau das
# Paket selbst, und SIGNATUR muss dazu passen (das Abbild wird damit signiert).
if [ "$NURDMG" = "1" ]; then
  if [ ! -d "$PAKET" ]; then
    echo "Kein Paket unter $PAKET — erst ./bauen.sh."
    exit 1
  fi
  # Erst in eine Variable: `befehl | grep -q` lügt unter pipefail, sobald grep
  # die Leitung vor dem Ende schließt.
  if grep -q '^Signature=adhoc' <<<"$(signaturBeschreibung "$PAKET")"; then
    ENTWICKLERSIGNATUR=0
    if [ -n "$SIGNATUR" ]; then
      echo "Das Paket ist ad hoc gesiegelt, SIGNATUR ist aber gesetzt — erst ./bauen.sh mit SIGNATUR."
      exit 1
    fi
  else
    ENTWICKLERSIGNATUR=1
    if [ -z "$SIGNATUR" ]; then
      echo "Das Paket trägt eine Developer-ID-Signatur; zum Signieren des Abbilds fehlt SIGNATUR."
      exit 1
    fi
    signaturPruefen "$PAKET" || exit 1
  fi
  echo "▸ Kein Neubau — das Abbild entsteht um $PAKET"
  # Mit --starten erst prüfen, ob das Paket starten darf — sonst entstünde das Abbild um ein Paket, das danach
  # abgewiesen wird (R98-W3-06).
  if [ "$STARTEN" = "1" ] && ! startbereit "$PAKET"; then
    echo "  Abbruch: Das Paket trägt kein geprüftes Siegel und damit keine bestätigte App Sandbox. Es bleibt zur Ansicht unter Paket/ liegen und wird nicht gestartet."
    exit 1
  fi
elif [ -n "$SIGNATUR" ]; then
  ENTWICKLERSIGNATUR=1
else
  ENTWICKLERSIGNATUR=0
fi

if [ "$(uname -m)" != "arm64" ]; then
  echo "Diese App ist ausschließlich für Macs mit M-Prozessor gedacht (arm64)."
  exit 1
fi

if [ "$NURDMG" = "0" ]; then
  # Mindestsystem und Bau-SDK getrennt benennen (E106, v59). Der neue
  # `swift build` aus Xcode 27 trägt sonst das Mindestsystem zugleich als
  # Bau-SDK in LC_BUILD_VERSION ein (`sdk 26.0` statt 27.0; v58 aus Xcode 26.6
  # trug noch das wahre SDK 26.5) — und die Frameworks behandeln die App dann
  # wie eine gegen 26.0 gebaute, älter als v58. `-macos_version_min` täte
  # dasselbe, `-sdk_version` ist obsolet; `-platform_version` benennt beides.
  # Das Mindestsystem kommt aus der Info.plist, das SDK von der Werkzeugkette,
  # die Argumente aus bauumgebung.sh — dieselben wie im Prüfbau (E126).
  MINDESTSYSTEM="$(mindestsystem)" || exit 1
  SDKVERSION="$(sdkversion)" || exit 1
  linkerargumente || exit 1
  # Der Stand vor dem Übersetzen (E197, R72-01): Ohne stimmiges Inventar gibt
  # es keinen — dann wird gar nicht erst übersetzt (der Grund steht darüber).
  # Nach dem Übersetzen wird er noch einmal bestimmt; nur wenn beide gleich
  # sind, ist das Programm aus dem Stand entstanden, den das Paket nennt.
  STANDVORHER="$("$HIER/pruefen.sh" --stand)" || { echo "Der Stand der Quellen ließ sich nicht bestimmen (./pruefen.sh --stand) — es wird nicht übersetzt."; exit 1; }
  echo "▸ Übersetze ($KONFIGURATION, arm64; Mindestsystem $MINDESTSYSTEM, Bau-SDK $SDKVERSION) …"
  swift build --configuration "$KONFIGURATION" --arch arm64 "${LINKER[@]}"

  BINAER="$(swift build --configuration "$KONFIGURATION" --arch arm64 --show-bin-path)/$NAME"
  if [ ! -x "$BINAER" ]; then
    echo "Das Programm wurde nicht gefunden: $BINAER"
    exit 1
  fi

  # Der Stand der Quellen, aus denen dieses Paket entsteht (./pruefen.sh --stand),
  # kommt als UPQuellenstand in die Info.plist des Pakets — mitsigniert. Die
  # Beglaubigung verlangt, dass Paket, Prüfvermerk und Quellen denselben Stand
  # tragen: Geprüft und gebaut ist dann dasselbe (N51-04). Er wird vor dem
  # Schnüren bestimmt: Ohne ihn entsteht kein Paket, und das bisherige bleibt
  # liegen (E63).
  QUELLENSTAND="$("$HIER/pruefen.sh" --stand)" || { echo "Der Stand der Quellen ließ sich nicht bestimmen (./pruefen.sh --stand) — es wird nichts geschnürt."; exit 1; }
  if [ "$QUELLENSTAND" != "$STANDVORHER" ]; then
    echo "Die Quellen haben sich während des Übersetzens geändert ($(cut -c1-12 <<<"$STANDVORHER")… → $(cut -c1-12 <<<"$QUELLENSTAND")…) — es wird nichts geschnürt."
    exit 1
  fi
  # Und der Werkzeugstand (E127): womit dieses Paket entsteht — ebenfalls vor
  # dem Schnüren, ebenfalls ohne Ausweg.
  WERKZEUGSTAND="$(werkzeugkennung "$KONFIGURATION")" || { echo "Der Werkzeugstand ließ sich nicht bestimmen (bauumgebung.sh) — es wird nichts geschnürt."; exit 1; }

  echo "▸ Schnüre $PAKET …"
  rm -rf "$PAKET"
  mkdir -p "$PAKET/Contents/MacOS" "$PAKET/Contents/Resources"

  cp "$BINAER" "$PAKET/Contents/MacOS/$NAME"
  cp "$HIER/Beiwerk/Info.plist" "$PAKET/Contents/Info.plist"

  # Nachgeprüft, nicht vermutet: Das Programm trägt beides so, wie es gebaut
  # werden sollte — sonst wird nicht gepackt (E106).
  BAUVERSION="$(bauversionPruefen "$PAKET/Contents/MacOS/$NAME")" || { echo "  — es wird nichts geschnürt."; exit 1; }
  echo "  Mindestsystem $MINDESTSYSTEM, Bau-SDK $SDKVERSION (LC_BUILD_VERSION geprüft: $BAUVERSION)"

  /usr/libexec/PlistBuddy -c "Add :UPQuellenstand string $QUELLENSTAND" "$PAKET/Contents/Info.plist"
  echo "  Quellenstand $(cut -c1-12 <<<"$QUELLENSTAND")… in der Info.plist"
  /usr/libexec/PlistBuddy -c "Add :UPWerkzeugstand string $WERKZEUGSTAND" "$PAKET/Contents/Info.plist"
  echo "  Werkzeugstand $(cut -c1-12 <<<"$WERKZEUGSTAND")… in der Info.plist"
  # Und die Konfiguration im Klartext (E138): beglaubigen.sh verlangt release.
  /usr/libexec/PlistBuddy -c "Add :UPKonfiguration string $KONFIGURATION" "$PAKET/Contents/Info.plist"
  echo "  Konfiguration $KONFIGURATION in der Info.plist"

  # Der Umzug in den Container (App Sandbox): Ohne das Manifest fände die App
  # beim ersten Start dieser Fassung die Ablage bisheriger Fassungen nicht.
  if [ ! -f "$HIER/Beiwerk/container-migration.plist" ]; then
    echo "Das Migrationsmanifest fehlt: $HIER/Beiwerk/container-migration.plist — ohne es wird nicht gepackt."
    exit 1
  fi
  cp "$HIER/Beiwerk/container-migration.plist" "$PAKET/Contents/Resources/container-migration.plist"

  # Der Lizenztext gehört zu jeder Weitergabe (GPL § 4 und § 6) — ohne ihn kein Paket.
  if [ ! -f "$HIER/LICENSE.txt" ]; then
    echo "Der Lizenztext fehlt: $HIER/LICENSE.txt — ohne ihn wird nicht gepackt."
    exit 1
  fi
  cp "$HIER/LICENSE.txt" "$PAKET/Contents/Resources/LICENSE.txt"
  printf 'APPL????' > "$PAKET/Contents/PkgInfo"

  # Vor dem Signieren, sonst bricht die Signatur. Spart 2,21 MB.
  if [ "$KONFIGURATION" = "release" ]; then
    echo "▸ Beschneide die Symboltabelle …"
    strip -x "$PAKET/Contents/MacOS/$NAME" 2>/dev/null || \
      echo "  (fehlgeschlagen — das Programm läuft trotzdem, nur größer)"
  fi

  SYMBOL="$HIER/Beiwerk/AppIcon.icon"
  if [ -d "$SYMBOL" ] && xcrun --find actool >/dev/null 2>&1; then
    echo "▸ Übersetze das Symbol …"
    SYMBOLBAU="$(mktemp -d)"
    ( cd "$HIER/Beiwerk" && xcrun actool AppIcon.icon \
        --compile "$SYMBOLBAU" --app-icon AppIcon --platform macosx \
        --minimum-deployment-target 26.0 \
        --output-partial-info-plist "$SYMBOLBAU/partial.plist" \
        --errors ) > "$SYMBOLBAU/protokoll.txt" 2>&1 \
      || { cat "$SYMBOLBAU/protokoll.txt"; exit 1; }
    # actool meldet ein fehlendes Ebenenbild nur im Protokoll und liefert 0 zurück.
    if grep -q "does not exist" "$SYMBOLBAU/protokoll.txt"; then
      echo "  Achtung: eine Ebene verweist auf ein fehlendes Bild:"
      grep "does not exist" "$SYMBOLBAU/protokoll.txt" | sed 's/^/    /'
    fi
    if [ -f "$SYMBOLBAU/Assets.car" ]; then
      cp "$SYMBOLBAU/Assets.car" "$PAKET/Contents/Resources/"
      [ -f "$SYMBOLBAU/AppIcon.icns" ] && cp "$SYMBOLBAU/AppIcon.icns" "$PAKET/Contents/Resources/"
    else
      echo "  (fehlgeschlagen — die App läuft auch ohne eigenes Symbol)"
    fi
  else
    echo "▸ Symbol übersprungen (actool nicht gefunden — dafür braucht es Xcode)."
  fi

  # Hardened Runtime greift auch bei ad hoc signierten Paketen und ist Bedingung
  # für die Beglaubigung. Kein --deep: Es gibt keinen geschachtelten Code, das
  # Signieren des Bündels signiert das Hauptprogramm mit. Mit SIGNATUR kommt der
  # beglaubigte Zeitstempel dazu: Ohne ihn nimmt Apple nichts an, und mit ihm
  # bleibt die Signatur gültig, wenn das Zertifikat abläuft.
  SIGNIEREN=(codesign --force --options runtime \
             --entitlements "$HIER/Beiwerk/Berechtigungen.plist")
  if [ "$ENTWICKLERSIGNATUR" = "1" ]; then
    echo "▸ Signiere (Developer ID, Hardened Runtime, Zeitstempel) …"
    SIGNIEREN+=(--timestamp --sign "$SIGNATUR")
    [ -n "$SCHLUESSELBUND" ] && SIGNIEREN+=(--keychain "$SCHLUESSELBUND")
  else
    echo "▸ Signiere (ad hoc, Hardened Runtime) …"
    SIGNIEREN+=(--sign -)
  fi
  PROTOKOLL="$(mktemp)"
  if "${SIGNIEREN[@]}" "$PAKET" >"$PROTOKOLL" 2>&1 &&
     codesign --verify --strict "$PAKET" >>"$PROTOKOLL" 2>&1 &&
     signaturPruefen "$PAKET" >>"$PROTOKOLL" 2>&1; then
    echo "  geprüft (codesign --verify --strict)"
    [ "$ENTWICKLERSIGNATUR" = "1" ] && echo "  $(signaturZeile "$PAKET")"
    # Das Sandbox hängt an der Signatur — ohne den Eintrag liefe die App wie zuvor.
    if sandboxImSiegel "$PAKET"; then
      echo "  App Sandbox: an (Entitlement in der Signatur)"
    else
      echo "  App Sandbox fehlt in der Signatur — Abbruch."
      exit 1
    fi
  else
    echo "  Signieren fehlgeschlagen:"
    sed 's/^/    /' "$PROTOKOLL"
    # Ohne gültiges Bündelsiegel führt der in der Anleitung genannte Weg über
    # „Dennoch öffnen“ beim Empfänger nicht weiter; die App gilt dort als kaputt.
    # Und mit SIGNATUR ist die Signatur der Zweck des Laufs.
    if [ "$ENTWICKLERSIGNATUR" = "1" ] || [ "$DMG" = "1" ] || [ "$INSTALLIEREN" = "1" ]; then
      echo "  Abbruch: aus einem so gesiegelten Paket entsteht weder DMG noch Installation."
      exit 1
    fi
    # Auch lokal kein Start: Ohne geprüftes Siegel gibt es keine bestätigte App Sandbox, und gestartet liefe die App
    # ohne sie, mit der Ablage am Ort der Fassungen vor v37 (R97-08, E1313; Wortlaut E1317).
    echo "  Abbruch: Das Paket trägt kein geprüftes Siegel und damit keine bestätigte App Sandbox. Es bleibt zur Ansicht unter Paket/ liegen und wird nicht gestartet."
    exit 1
  fi

  # Der Stand nach dem letzten Lesen (E201, B49): Beiwerk und Lizenz liest das
  # Schnüren erst nach dem Übersetzen, die Berechtigungen erst beim Signieren.
  # Nur wenn der Stand jetzt noch der vom Anfang ist, trägt das Paket, was es
  # nennt — sonst wird es verworfen, wie vor jedem Schnüren das bisherige.
  # (Eine Änderung, die bis hierher schon wieder zurückgenommen ist, sieht kein
  # Vergleich zweier Stände.)
  STANDNACHHER="$("$HIER/pruefen.sh" --stand)" || STANDNACHHER=""
  if [ "$STANDNACHHER" != "$STANDVORHER" ]; then
    rm -rf "$PAKET"
    echo "Die Quellen haben sich während des Baus geändert ($(cut -c1-12 <<<"$STANDVORHER")… → $(cut -c1-12 <<<"${STANDNACHHER:-kein Stand}")…) — das Paket ist verworfen."
    exit 1
  fi

  # Damit der Finder Symbol und Namen sofort übernimmt.
  touch "$PAKET"

  echo "▸ Fertig: $PAKET"
fi

# ── Weitergabe ────────────────────────────────────────────────────────────
# DMG statt ZIP: bringt den Ordner „Applications“ mit, und die Signatur übersteht das Kopieren.
if [ "$DMG" = "1" ]; then
  # Ohne Neubau gibt es noch kein Protokoll.
  [ -n "$PROTOKOLL" ] || PROTOKOLL="$(mktemp)"
  FASSUNG="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
    "$PAKET/Contents/Info.plist" 2>/dev/null || echo "0")"
  STUFE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' \
    "$PAKET/Contents/Info.plist" 2>/dev/null || echo "")"
  DATENTRAEGER="$NAME $FASSUNG${STUFE:+ ($STUFE)}"
  ABBILD="$HIER/Paket/$NAME-$FASSUNG${STUFE:+-$STUFE}.dmg"
  # Wo der Quelltext liegt — derselbe Schlüssel, den der Über-Dialog liest.
  QUELLTEXT="$(/usr/libexec/PlistBuddy -c 'Print :UPQuelltext' \
    "$PAKET/Contents/Info.plist" 2>/dev/null || echo "")"
  if [ -n "$QUELLTEXT" ]; then
    QUELLTEXTZEILE="Quelltext: $QUELLTEXT"
  else
    QUELLTEXTZEILE="Der Quelltext liegt an derselben Stelle wie dieses Abbild."
  fi

  # Reihenfolge der Beglaubigung: erst die App einreichen und ihr Ticket
  # anheften, dann das Abbild darum — sonst steckt eine unbeglaubigte App im
  # Abbild, und ein Neubau nähme der App das Ticket wieder.
  if [ "$ENTWICKLERSIGNATUR" = "1" ]; then
    if xcrun stapler validate -q "$PAKET" >/dev/null 2>&1; then
      echo "▸ Die App trägt ihr Beglaubigungsticket (stapler validate)."
    else
      echo "▸ Die App trägt noch kein Beglaubigungsticket — kein Abbild."
      echo "  Reihenfolge: ./bauen.sh → ./beglaubigen.sh --app → ./bauen.sh --nur-dmg;"
      echo "  ./beglaubigen.sh ohne Angabe erledigt alles ab dem zweiten Schritt."
      exit 1
    fi
  fi

  echo "▸ Schnüre $ABBILD …"
  BUEHNE="$(mktemp -d)"
  cp -R "$PAKET" "$BUEHNE/"
  ln -s /Applications "$BUEHNE/Applications"
  cp "$HIER/LICENSE.txt" "$BUEHNE/Lizenz (GNU GPL v3).txt"

  # Der Absatz zum ersten Start hängt an der Signatur: Ohne den Hinweis gilt
  # die nur ad hoc signierte App beim Empfänger als kaputt; die beglaubigte
  # braucht nur den Doppelklick.
  if [ "$ENTWICKLERSIGNATUR" = "1" ]; then
    STARTHINWEIS="$(cat <<TEXT
Beim ersten Start
  Die App ist mit Developer ID signiert und von Apple beglaubigt (notarisiert);
  das Ticket dazu steckt in App und Abbild. macOS fragt beim ersten Öffnen
  einmal, ob die aus dem Internet geladene App geöffnet werden soll; ein Klick
  auf „Öffnen“ genügt. Meldet macOS stattdessen, die App sei beschädigt, ist das
  Abbild unvollständig angekommen. Dann das Abbild erneut laden.
TEXT
)"
  else
    STARTHINWEIS="$(cat <<TEXT
Beim ersten Start
  Die App ist ad hoc signiert und nicht notariell beglaubigt. macOS weist sie
  deshalb beim ersten Doppelklick ab. Die Meldung mit „Fertig“ schließen, auf
  keinen Fall mit „In den Papierkorb legen“. Dann die Systemeinstellungen
  öffnen. Unter „Datenschutz & Sicherheit“ steht weiter unten ein Hinweis auf
  „${NAME}“ mit der Schaltfläche „Dennoch öffnen“. Diese anklicken und mit Touch
  ID oder Kennwort bestätigen. Danach startet die App wie jedes andere Programm.
TEXT
)"
  fi

  cat > "$BUEHNE/Bitte zuerst lesen.txt" <<HINWEIS
$NAME $FASSUNG${STUFE:+ ($STUFE)}

Ablegen
  Das Programmsymbol auf den Ordner „Applications“ ziehen.

$STARTHINWEIS

Voraussetzung
  macOS 26 oder neuer, Mac mit M-Prozessor.

Daten
  Alles bleibt auf diesem Rechner. Die App sichert die Planung laufend in ihrem
  Container (~/Library/Containers/org.3ducation.Unterrichtsplanung/Data/
  Library/Application Support/$NAME/). Die verbindliche Sicherung bleibt der
  Export als JSON-Datei (⌘S). Auf Wunsch legt die App beim Beenden zusätzlich
  eine Kopie in einem frei gewählten Ordner ab; das lässt sich unter
  „Einstellungen“ einrichten.

Zugriff auf Ordner
  Die App läuft in der App Sandbox von macOS: Von sich aus liest und schreibt sie
  nur ihre eigenen Dateien. Die App darf auf alles andere (Materialien,
  Kursdateien, den Ordner der Sicherungskopie) erst zugreifen, wenn es ihr
  einmal gezeigt wurde: im Auswahldialog, auch aus der Kurszelle über
  „+ Verwaltungsdatei“ und „+ Curriculum“, oder durch Ziehen aus dem Finder.
  Die App merkt sich die Wahl, und ein Ordner gilt für alles darin. Bei
  eingeschalteter Verschlüsselung liegen die gemerkten Orte und der Zielordner
  der Sicherungskopie versiegelt neben der Planung, nirgends im Klartext. Nach
  einem Update fragt die App einmal nach den Ordnern, die sie bisher benutzt
  hat.

Verschlüsselung
  Die Planung lässt sich mit AES-256 versiegeln: Ablage, Sicherungskopie und
  Export enthalten dann nur noch Chiffrat. Auf diesem Mac lässt sich die
  Planung mit Touch ID oder dem Anmeldepasswort öffnen (Secure Enclave; ohne
  eingerichtete Touch ID mit dem Anmeldepasswort allein), überall sonst mit
  der Passphrase oder, wenn die Passphrase vergessen ist, mit dem gedruckten
  Wiederherstellungsschlüssel.
  Mit „Passphrase ändern“ wickelt die App jede ihrer Dateien sofort neu. Mit
  „Schlüssel erneuern“ entstehen eine neue Passphrase und ein neuer
  Datenschlüssel. Keiner der beiden Befehle erreicht Kopien, die vorher jemand
  mitgenommen hat.
  Einschalten, Erneuern, Passphrase ändern und Aufheben geschehen ganz oder
  gar nicht. Bricht ein solcher Schritt ab, vollendet die App ihn beim
  nächsten Start oder nimmt ihn zurück, wenn er sich nicht vollenden lässt.
  Bis ein solcher Schritt vollendet oder zurückgenommen ist, ändert die App
  nichts an der Ablage. Lässt sich nicht mehr feststellen, welche Dateien zu
  einem unterbrochenen Übergang gehören, rührt die App nichts an und sperrt
  die Ablage samt Sitzplänen und Lesezeichen. Dann steht im Menü „Ablage“ der
  Befehl „Unterbrochenen Übergang beiseitelegen …“ bereit. Mit ihm legt die
  App die liegengebliebenen Dateien des Übergangs unter Stempelnamen daneben,
  löscht nichts und liest danach den Stand neu ein. Unabhängig davon ersetzt
  die App eine versiegelte Datei nie durch Klartext oder durch eine Datei mit
  fremdem Schlüssel. Stößt die App auf einen solchen Fall, hält sie die
  Autosicherung an und nennt den Grund. Lässt sich der Ordner der Ablage beim
  Start nicht lesen, lädt, schreibt und ändert die App nichts. Die Meldung
  nennt dann den Grund und rät, im Finder zu prüfen, ob sich der Ordner öffnen
  lässt, und die App danach neu zu starten.
  Der Klartext-Export bleibt als eigener Befehl im Menü „Ablage“. Die
  Sitzpläne der Klassen (in „sitzplaene.json“ neben der Planung) sind genauso
  geschützt wie die Planung. Eine gesicherte PDF liegt im Klartext und lässt
  sich auf Wunsch mit einem Kennwort schützen. Das ist der
  Standard-Kennwortschutz des PDF-Formats (nur ASCII, höchstens 32 Zeichen)
  und kein Ersatz für die Verschlüsselung der App.
  Liegen Sitzpläne im Klartext neben der versiegelten Planung, fragt die App
  beim Entsperren, ob sie versiegelt oder beiseitegelegt werden.

Updates
  Auf Wunsch sieht die App beim Öffnen nach, ob im Repository ein neueres
  Release liegt, höchstens einmal je Woche. Dabei überträgt sie nur die
  IP-Adresse dieses Rechners, die Versionsnummer der App und das Kennzeichen
  der zuletzt gesehenen Antwort. Die App fragt bei der Ersteinrichtung,
  ob sie nachsehen soll; der Schalter steht unter „Einstellungen“. Von
  selbst lädt und installiert die App nichts. Von Hand: „Nach Updates
  suchen …“ im Menü „Unterrichtsplanung“.

Bevor personenbezogene Daten hineingehen
  Hinweis zur Datenverwaltung: Die App schreibt die Sicherungskopie beim Beenden
  nur verschlüsselt (AES-256). Mit der Wahl eines Zielordners richtet die App die
  Verschlüsselung ein, mit Passphrase und Wiederherstellungsschlüssel. Die
  laufende Sicherung auf diesem Rechner ist unverschlüsselt, solange die
  Verschlüsselung unter „Einstellungen“ ausgeschaltet ist; FileVault schützt die
  laufende Sicherung unabhängig davon. Ältere Kopien, Schnappschüsse und
  Sicherungen des Systems bleiben von einem späteren Einschalten unberührt.

Web App
  Die Planung lässt sich unterwegs ansehen unter

      https://3ducation.org/upapp/

  Dort die JSON-Datei öffnen, die diese App beim Beenden ablegt oder die über
  „Als JSON sichern“ (⌘S) entsteht; ist sie verschlüsselt, fragt die Web App
  nach der Passphrase. In Safari lässt sich die Web App über
  „Teilen → Zum Home-Bildschirm“ wie eine App ablegen. Jedem Release liegt die
  Web App auch als Datei bei, samt SHA-256-Prüfsumme. Die Seite im Netz muss
  dieselbe Prüfsumme haben (curl -s …/upapp/index.html | shasum -a 256).

  Dort lassen sich Vorhaben abhaken und kommentieren. Die Web App legt beides
  als „current_status.json“ im Ordner der Sicherungskopie ab. Diese App liest
  die Datei beim Start und 15 Sekunden nach dem Aufwachen des Macs aus dem
  Ruhezustand ein, außerdem jederzeit über „Stand der Web App abrufen“ im Menü
  „Ablage“, und meldet, was sie übernommen hat. Alles Übrige an der Planung
  bleibt dem Mac vorbehalten, etwa Titel, Wochen, Klassen/Kurse und Termine.

Erstellt mit Claude Code.
© 2026 Dominik Kluge. Freie Software unter der GNU General Public License,
Version 3 oder neuer — ohne Gewährleistung. Der vollständige Lizenztext liegt
als „Lizenz (GNU GPL v3).txt“ in diesem Abbild.
$QUELLTEXTZEILE
HINWEIS

  rm -f "$ABBILD"
  hdiutil create -volname "$DATENTRAEGER" -srcfolder "$BUEHNE" \
    -fs HFS+ -format UDZO -ov -quiet "$ABBILD"

  if hdiutil verify "$ABBILD" >"$PROTOKOLL" 2>&1; then
    echo "  geprüft, $(du -h "$ABBILD" | cut -f1) — Datenträger „${DATENTRAEGER}“"
  else
    echo "  Das Abbild ließ sich nicht prüfen:"
    sed 's/^/    /' "$PROTOKOLL"
    rm -f "$ABBILD"
    echo "  Abbruch — ein ungeprüftes Abbild wird nicht weitergegeben."
    exit 1
  fi

  # Das Abbild liest die Lizenz aus den Quellen (E201, B49) — auch lange nach
  # dem Bau, wenn beglaubigen.sh es nach der Beglaubigung schnürt. Es gilt nur,
  # wenn der Stand jetzt noch der ist, den das Paket nennt.
  PAKETSTAND="$(/usr/libexec/PlistBuddy -c 'Print :UPQuellenstand' "$PAKET/Contents/Info.plist" 2>/dev/null || true)"
  STANDJETZT="$("$HIER/pruefen.sh" --stand)" || STANDJETZT=""
  if [ -z "$PAKETSTAND" ] || [ "$STANDJETZT" != "$PAKETSTAND" ]; then
    rm -f "$ABBILD"
    echo "  Der Stand der Quellen ist nicht der des Pakets ($(cut -c1-12 <<<"${STANDJETZT:-kein Stand}")… statt $(cut -c1-12 <<<"${PAKETSTAND:-keiner}")…) — das Abbild ist verworfen."
    exit 1
  fi

  # Das Abbild selbst wird signiert, damit Apple es beglaubigt und Gatekeeper
  # schon das Abbild einordnen kann; die Prüfsumme des Abbilds übersteht das.
  if [ "$ENTWICKLERSIGNATUR" = "1" ]; then
    echo "▸ Signiere das Abbild (Developer ID, Zeitstempel) …"
    SIEGEL=(codesign --force --timestamp --sign "$SIGNATUR")
    [ -n "$SCHLUESSELBUND" ] && SIEGEL+=(--keychain "$SCHLUESSELBUND")
    if "${SIEGEL[@]}" "$ABBILD" >"$PROTOKOLL" 2>&1 &&
       codesign --verify "$ABBILD" >>"$PROTOKOLL" 2>&1 &&
       hdiutil verify "$ABBILD" >>"$PROTOKOLL" 2>&1; then
      echo "  geprüft (codesign --verify, hdiutil verify) — beglaubigt ist das"
      echo "  Abbild damit noch nicht: ./beglaubigen.sh --dmg"
    else
      echo "  Das Abbild ließ sich nicht signieren:"
      sed 's/^/    /' "$PROTOKOLL"
      rm -f "$ABBILD"
      echo "  Abbruch — ein unsigniertes Abbild um eine signierte App wird nicht weitergegeben."
      exit 1
    fi
  fi
fi

if [ "$INSTALLIEREN" = "1" ]; then
  echo "▸ Lege die App nach /Applications …"
  # Erst daneben legen und prüfen, dann tauschen: Die bisherige App bleibt,
  # bis die neue vollständig und signiert an ihrem Platz steht.
  ZIEL="/Applications/$NAME.app"
  NEU="$ZIEL.neu"
  ALT="$ZIEL.alt"
  # Ein früherer Lauf brach zwischen den beiden Tauschschritten ab: Die
  # beiseitegelegte App kommt zurück, bevor hier etwas geräumt wird.
  if [ ! -e "$ZIEL" ] && [ -e "$ALT" ]; then mv "$ALT" "$ZIEL"; fi
  rm -rf "$NEU" "$ALT"
  if ! cp -R "$PAKET" "$NEU" || ! codesign --verify --strict "$NEU" >"$PROTOKOLL" 2>&1; then
    rm -rf "$NEU"
    echo "  Die neue App ließ sich nicht vollständig ablegen — die bisherige bleibt unverändert."
    exit 1
  fi
  if [ -e "$ZIEL" ] && ! mv "$ZIEL" "$ALT"; then
    rm -rf "$NEU"
    echo "  Die bisherige App ließ sich nicht beiseitelegen — sie bleibt unverändert."
    exit 1
  fi
  if ! mv "$NEU" "$ZIEL"; then
    [ -e "$ALT" ] && mv "$ALT" "$ZIEL"
    rm -rf "$NEU"
    echo "  Die neue App ließ sich nicht an ihren Platz bringen — die bisherige ist zurück."
    exit 1
  fi
  rm -rf "$ALT"
  echo "  $ZIEL"
fi

if [ "$STARTEN" = "1" ]; then
  if ! startbereit "$PAKET"; then
    echo "  Abbruch: Das Paket trägt kein geprüftes Siegel und damit keine bestätigte App Sandbox. Es bleibt zur Ansicht unter Paket/ liegen und wird nicht gestartet."
    exit 1
  fi
  open "$PAKET"
fi
