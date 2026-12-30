// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation

/// Der Übergabestand am echten Paket (E52).
@MainActor
enum Uebergangsprobe {

    /// `--uebergangstest einschalten|erneuern|passphrase|wicklung|aufheben|pruefen`:
    /// Findet der Start eine blockierte Ablage vor (E66), prüft der Lauf
    /// stattdessen die Blockade: Kein Weg schreibt, und der Ausweg räumt
    /// gestempelt ins Register (E67).
    /// führt den Übergang an der gesäten Planung aus — vorher liegen ein
    /// Lesezeichen (Ordner `material` im Prüfordner) und ein Sitzplan, damit
    /// die Generation alle Dateien trägt — und prüft danach, dass der Ordner
    /// einen Stand trägt: keine Marke, kein Zwilling, keine Rettungskopie.
    /// Mit `UEBERGANG_ABBRUCH=vorbereitet|uebergeben|einsetzen|aufgeraeumt` bricht die
    /// App im Dienst hart ab (`exit 3`); der zweite Start mit `pruefen` zeigt
    /// den Befund des Wiederanlaufs. Passphrasen aus `UEBERGANG_PASSPHRASE`
    /// (Vorgabe „Ein Satz, den man behält“) und `UEBERGANG_PASSPHRASE_NEU`
    /// (Vorgabe „Ein anderer Satz, den man behält“); liegt die Planung
    /// versiegelt, entsperrt der Prüfstand mit `ENTSPERRPROBE_PASSPHRASE`,
    /// sonst mit der Passphrase, die nach dem Übergang gilt. Die Arten `nachholen…`, `nachstart` und
    /// `klartexthinweis…` führt `Nachholprobe` (BP7b, E1935), die Art `dialogkuerzel` führt `Kuerzelprobe` (HP7-01, E2015).
    static func laufenUndBeenden(_ speicher: Planungsspeicher, art: String) {
        let umgebung = ProcessInfo.processInfo.environment
        let passphrase = umgebung["UEBERGANG_PASSPHRASE"] ?? "Ein Satz, den man behält"
        let neue = umgebung["UEBERGANG_PASSPHRASE_NEU"] ?? "Ein anderer Satz, den man behält"
        Task { @MainActor in
            var zeilen = ["UEBERGANGSTEST (\(art))"]
            var bestanden = true
            func pruefen(_ gilt: Bool, _ text: String) {
                zeilen.append("  \(gilt ? "✓" : "✗") \(text)")
                if !gilt { bestanden = false }
            }
            func ende() async {
                zeilen.append(bestanden ? "UEBERGANGSTEST bestanden" : "UEBERGANGSTEST mit Befund")
                print(zeilen.joined(separator: "\n"))
                await Pruefstaende.abschliessenUndBeenden(speicher)
            }
            let ablage = speicher.sicherung.ablage
            func inventar() -> [String] {
                ((try? FileManager.default.contentsOfDirectory(atPath: ablage.ordner.path)) ?? [])
                    .filter { $0.hasSuffix(".json") || $0.hasSuffix(Uebergangsdienst.zwillingssuffix)
                              || $0.hasSuffix(Uebergangsdienst.vorgaengersuffix) }.sorted()
            }
            func einStand() {
                let namen = inventar()
                pruefen(!namen.contains(Uebergangsdienst.markenname)
                        && !namen.contains(Uebergangsdienst.zweitschriftname), "keine Marke")
                pruefen(!namen.contains { $0.hasSuffix(Uebergangsdienst.zwillingssuffix) }, "kein Zwilling")
                pruefen(!namen.contains { $0.hasSuffix(Uebergangsdienst.vorgaengersuffix) }, "kein Vorgänger")
                pruefen(!namen.contains { Uebergangsprobe.istRettungskopie($0) }, "keine Rettungskopie")
                zeilen.append("  Dateien: " + namen.joined(separator: ", "))
            }
            func kopfzeile() {
                guard let roh = try? Data(contentsOf: ablage.datei) else {
                    zeilen.append("  planung.json fehlt")
                    return
                }
                if Tresor.istBehaelter(roh), let kopf = try? Tresor.kopfLesen(roh) {
                    zeilen.append("  planung.json: Behälter, Kennung \(kopf.kennungHex.prefix(8))…, Wicklungen "
                                  + kopf.wicklungen.map(\.art).sorted().joined(separator: ", "))
                } else {
                    zeilen.append("  planung.json: Klartext, \(roh.count) Byte")
                }
            }

            try? await Task.sleep(for: .seconds(2.5))
            // Was der Start gemeldet hat — beim zweiten Start der Befund des Wiederanlaufs.
            for meldung in speicher.meldungen {
                zeilen.append("  Start meldet: " + meldung.text)
            }
            if speicher.verschluesselungsstand == .gesperrt {
                // Beim zweiten Start gilt die neue Passphrase, wenn die Marke lag — sonst die bisherige.
                let kandidaten = umgebung["ENTSPERRPROBE_PASSPHRASE"].map { [$0] }
                    ?? (art == "pruefen" ? [neue, passphrase] : [passphrase])
                for kandidat in kandidaten where speicher.verschluesselungsstand == .gesperrt {
                    await speicher.entsperren(passphrase: kandidat)
                    try? await Task.sleep(for: .milliseconds(600))
                }
                pruefen(speicher.verschluesselungsstand == .an, "entsperrt")
            }
            // Ein blockierter Wiederanlauf lädt nichts — und lässt nichts mehr
            // schreiben. Das ist ein eigener Prüflauf (E66, E67).
            if speicher.blockadeOffen {
                // Ein blockierter Wiederanlauf lädt nichts — und lässt nichts
                // mehr schreiben (E66); der Ausweg räumt gestempelt ins
                // Register (E67).
                pruefen(speicher.blockadeOffen, "der Wiederanlauf blockiert")
                let vorher = inventar()
                if let klasse = speicher.planung?.klassen.first?.id {
                    pruefen(speicher.sitzplanUebernehmen(
                        Sitzplan.anordnen(klasseId: klasse, namen: ["Dana", "Emil"])) != nil,
                        "der Sitzplan wird abgewiesen")
                }
                speicher.jetztSichern()
                pruefen(!ablage.beschaedigtenStandBeiseitelegen(stempel: "probe"), "nichts beiseitegelegt")
                pruefen(ablage.sitzplaeneKopieren(als: "sitzplaene-bereinigt-probe.json") == nil,
                        "keine Rettungskopie")
                pruefen(inventar() == vorher, "der Ordner ist unberührt")
                zeilen.append("  Dateien: " + vorher.joined(separator: ", "))
                // Und der Ausweg, wie von Hand über das Menü „Ablage“ (seit 3.0.2, G110-03): Die Sperre kommt erst, wenn die
                // Menüleiste schon gebaut ist. Nach der Rückfrage liegt alles im Register.
                @MainActor func eintrag() -> (menue: NSMenu, stelle: Int)? {
                    for menue in (NSApp.mainMenu?.items ?? []).compactMap(\.submenu) {
                        // Wie beim Öffnen durch den Nutzer: erst der Delegat, dann `update()` (siehe `Statusprobe`).
                        menue.delegate?.menuNeedsUpdate?(menue)
                        menue.update()
                        if let stelle = menue.items.firstIndex(where: { $0.title == "Unterbrochenen Übergang beiseitelegen …" }) {
                            return (menue, stelle)
                        }
                    }
                    return nil
                }
                /// Alle übrigen Einträge mit ihren Kürzeln: Mit der Sperre kommt nur der eine dazu.
                // Ohne „Diktat starten“: Den Eintrag setzt macOS selbst ins Menü und benennt ihn um (gemessen am 25.12.2026).
                @MainActor func uebrige() -> [String] {
                    (NSApp.mainMenu?.items ?? []).compactMap(\.submenu).flatMap(\.items)
                        .filter { !$0.isSeparatorItem && !$0.title.hasPrefix("Unterbrochenen Übergang") && $0.action != Selector(("startDictation:")) }
                        .map { "\($0.title) \($0.keyEquivalentModifierMask.rawValue) \($0.keyEquivalent)" }
                }
                await Ereignisschlange.abgearbeitet(nil)
                let gefunden = eintrag()
                let mitSperre = uebrige()
                pruefen(gefunden != nil, "„Unterbrochenen Übergang beiseitelegen …“ steht im Menü")
                if let gefunden { gefunden.menue.performActionForItem(at: gefunden.stelle) } else { speicher.blockadeRaeumenFragen() }
                guard let frage = speicher.rueckfrage else {
                    pruefen(false, "die Rückfrage steht")
                    await ende()
                    return
                }
                pruefen(frage.text.contains("Die App löscht nichts."), "die Rückfrage sagt, dass nichts gelöscht wird")
                frage.handlung()
                pruefen(!speicher.blockadeOffen, "die Sperre ist geräumt")
                await Ereignisschlange.abgearbeitet(nil)
                pruefen(eintrag() == nil, "der Eintrag ist wieder fort")
                let ohneSperre = uebrige()
                pruefen(mitSperre.count > 20 && ohneSperre == mitSperre, "die übrigen \(mitSperre.count) Einträge und ihre Kürzel bleiben — "
                        + "nur mit Sperre: \(mitSperre.filter { !ohneSperre.contains($0) }), nur ohne: \(ohneSperre.filter { !mitSperre.contains($0) })")
                let danach = inventar()
                pruefen(!danach.contains { $0 == Uebergangsdienst.markenname
                                           || $0 == Uebergangsdienst.zweitschriftname
                                           || $0.hasSuffix(Uebergangsdienst.zwillingssuffix)
                                           || $0.hasSuffix(Uebergangsdienst.vorgaengersuffix) },
                        "keine Spur mehr im Weg")
                pruefen(danach.contains { $0.contains("-uebergang-") || $0.contains("-vorgaenger-") },
                        "alles liegt gestempelt im Register")
                zeilen.append("  Register: " + danach.joined(separator: ", "))
                await ende()
                return
            }
            pruefen(speicher.planung != nil, "Planung geladen — Stand \(speicher.verschluesselungsstand)")
            pruefen((NSApp.mainMenu?.items ?? []).allSatisfy { oben in
                if let menue = oben.submenu { menue.delegate?.menuNeedsUpdate?(menue) }
                oben.submenu?.update()
                return oben.submenu?.items.contains { $0.title.hasPrefix("Unterbrochenen Übergang") } != true
            }, "ohne Sperre kein Eintrag dazu im Menü")
            guard let klasse = speicher.planung?.klassen.first else {
                pruefen(false, "keine Klasse")
                await ende()
                return
            }
            kopfzeile()
            let material = ablage.ordner.appendingPathComponent("material", isDirectory: true)

            if art == "pruefen" {
                // Der zweite Start: alles offen, ein Stand.
                pruefen(speicher.zugriff.schreibbar, "Lesezeichen offen (\(speicher.zugriff.quelle))")
                pruefen(speicher.sitzplaene.schreibbar, "Sitzpläne offen (\(speicher.sitzplaene.quelle))")
                pruefen(speicher.sitzplan(fuer: klasse.id) != nil, "der Sitzplan von „\(klasse.name)“ liegt vor")
                // Die Jahresdatei der Lernendenverwaltung (v80), wenn eine liegt: im selben Stand offen.
                if FileManager.default.fileExists(atPath: ablage.lernende.path) {
                    pruefen(speicher.lernende.schreibbar && speicher.lernende.bestand?.lernende.count == 2,
                            "Lernendenverwaltung offen, Jahresdatei mit 2 Personen (\(speicher.lernende.quelle))")
                }
                if speicher.zugriff.quelle == .behaelter {
                    pruefen(speicher.zugriff.zustaendig(fuer: material.path) != nil, "das Lesezeichen auf „material“ gilt")
                } else {
                    // Im Klartext liegen die Lesezeichen in den Einstellungen — ein Prüflauf
                    // hat keinen Einstellungsspeicher, über den Neustart trägt sie nichts.
                    zeilen.append("  Lesezeichen im Klartext: in den Einstellungen — im Prüflauf ohne Einstellungsspeicher nicht prüfbar")
                }
                einStand()
                pruefen(!speicher.meldungen.contains { Uebergangsprobe.meldetBeiseitegelegt($0.text) },
                        "nichts beiseitegelegt")
                await ende()
                return
            }

            // Saat: ein Lesezeichen und ein Sitzplan, damit die Generation alle Dateien trägt.
            try? FileManager.default.createDirectory(at: material, withIntermediateDirectories: true)
            if speicher.zugriff.zustaendig(fuer: material.path) == nil {
                pruefen((try? speicher.zugriff.merken(material)) != nil, "Lesezeichen auf „material“ gemerkt")
            }
            if speicher.sitzplan(fuer: klasse.id) == nil {
                let plan = Sitzplan.anordnen(klasseId: klasse.id, namen: Array(Sitzplanprobe.beispielnamen.prefix(12)))
                pruefen(speicher.sitzplanUebernehmen(plan) == nil, "Sitzplan mit 12 Plätzen übernommen")
            }
            // Die Lernendenverwaltung (v80): Jahresdatei und Archiv, damit die Generation
            // sie trägt — wo das Modul offen ist und der Übergang sie tragen darf; beim
            // Aufheben nicht, das weist Lernendendaten ab (E250).
            let mitLernenden = speicher.lernende.schreibbar && art != "aufheben"
            if mitLernenden, speicher.lernende.bestand == nil, let p = speicher.planung {
                let jetzt = Zeitrechnung.jetztAlsZeitstempel()
                var b = Lernendenbestand.leer(planung: p.erstellt, schuljahr: Lernendenbestand.schuljahr(fuer: p.start), jetzt: jetzt)
                b.lernende = [Lernender(id: "l-1", vorname: "Amira", nachname: "Yilmaz", angelegt: jetzt, geaendert: jetzt, archiviert: ""),
                              Lernender(id: "l-2", vorname: "Ben", nachname: "Bauer", angelegt: jetzt, geaendert: jetzt, archiviert: "")]
                b.lerngruppen = [Lerngruppe(id: "g-1", name: klasse.name, art: .klasse,
                                            mitglieder: ["l-1", "l-2"],
                                            zeilen: [Zeilenbindung(planung: p.erstellt, klasseId: klasse.id)],
                                            skalen: [:], halbjahreswechsel: "", geaendert: jetzt, archiviert: "")]
                pruefen(speicher.lernende.setzen(b) == nil, "Jahresdatei mit 2 Personen gesichert")
                pruefen(speicher.lernende.archivSetzen(Archivbestand.leer.mitJahr(planung: p, lernende: nil, jetzt: jetzt),
                                                       stempel: Zeitrechnung.dateistempel()) == nil,
                        "Archiv mit einem Jahr gesichert")
            }
            speicher.jetztSichern()
            zeilen.append("  vor dem Übergang: " + inventar().joined(separator: ", "))

            // Der Übergang — mit UEBERGANG_ABBRUCH endet der Prozess im Dienst.
            if let abbruch = umgebung["UEBERGANG_ABBRUCH"] {
                zeilen.append("  UEBERGANG_ABBRUCH=\(abbruch): Der Prozess endet nach diesem Schritt")
                print(zeilen.joined(separator: "\n"))
                fflush(stdout)
            }
            let ergebnis: Planungsspeicher.Schutzergebnis
            do {
                switch art {
                case "einschalten":
                    _ = try speicher.verschluesselungVorbereiten(passphrase: passphrase)
                    ergebnis = speicher.verschluesselungEinschalten()
                case "erneuern":
                    _ = try speicher.schluesselErneuernVorbereiten(alt: passphrase, neu: neue)
                    ergebnis = speicher.verschluesselungEinschalten()
                case "passphrase":
                    ergebnis = try speicher.passphraseAendern(alt: passphrase, neu: neue)
                case "wicklung":
                    speicher.enklaveImPruefstandAnlegen = true
                    let vorher = speicher.enklaveEingerichtet
                    speicher.enklaveAufDiesemMac(!vorher)
                    ergebnis = Planungsspeicher.Schutzergebnis(
                        ablage: speicher.enklaveEingerichtet != vorher ? .geschrieben : .zurueckgenommen("Wicklung unverändert"))
                    // Seit 1.7.6 mit der Bedingung aus dem Feld der Wicklung (E141).
                    let bedingung = speicher.geraeteWicklungBedingung.map { $0 ? " (Touch ID oder Anmeldepasswort)" : " (Anmeldepasswort)" } ?? ""
                    zeilen.append("  Wicklung dieses Macs: \(vorher ? "entfernt" : "angelegt" + bedingung)")
                case "aufheben":
                    ergebnis = speicher.verschluesselungAufheben()
                default:
                    pruefen(false, "unbekannte Art „\(art)“ — einschalten|erneuern|passphrase|wicklung|aufheben|pruefen")
                    await ende()
                    return
                }
            } catch {
                pruefen(false, "Vorbereitung: \(error.localizedDescription)")
                await ende()
                return
            }
            pruefen(ergebnis.ablage == .geschrieben, "Übergang: \(ergebnis.ablage)")
            pruefen(ergebnis.offenes.isEmpty, "nichts offen" + (ergebnis.offenes.isEmpty ? "" : ": " + ergebnis.offenes.joined(separator: "; ")))
            if let letzte = speicher.meldungen.last { zeilen.append("  Meldung: " + letzte.text) }
            kopfzeile()
            einStand()
            pruefen(speicher.zugriff.schreibbar && speicher.zugriff.zustaendig(fuer: material.path) != nil,
                    "Lesezeichen offen (\(speicher.zugriff.quelle))")
            pruefen(speicher.sitzplaene.schreibbar && speicher.sitzplan(fuer: klasse.id) != nil,
                    "Sitzpläne offen (\(speicher.sitzplaene.quelle))")
            if mitLernenden {
                pruefen(speicher.lernende.schreibbar && speicher.lernende.bestand?.lernende.count == 2,
                        "Lernendenverwaltung offen, Jahresdatei mit 2 Personen (\(speicher.lernende.quelle))")
                if case .gelesen(let archiv, _, _) = speicher.lernende.archivLesen(stempel: Zeitrechnung.dateistempel()) {
                    pruefen(archiv.jahre.count == 1, "Archiv mit einem Jahr unter dem Schlüssel der Sitzung")
                } else {
                    pruefen(false, "das Archiv öffnet")
                }
            }
            await ende()
        }
    }
}

// ── Woran der Prüfstand Beiseitegelegtes erkennt (RS-B12, Z-F63P-01, R1b-04) ─────────────────────────────────────
// Für sich, damit die Prüfungen die Bedingungen an den Meldungen und Namen messen, die der Start wirklich erzeugt.

extension Uebergangsprobe {

    /// Die Arten von Rettungsdateien, die der Start neben die Planung legt, wenn er eine Nebendatei nicht aufnimmt:
    /// unter anderem Schlüssel, beschädigt oder im Klartext unter dem Namen einer verschlüsselten Datei. Die dritte
    /// fehlte bis 2.9.7 (Z-F63P-01).
    nonisolated static let rettungsarten = ["-fremd-", "-beschaedigt-", "-unerwartet-"]

    /// Ob der Name eine Rettungskopie oder ein Stück des Registers ist.
    nonisolated static func istRettungskopie(_ name: String) -> Bool {
        (rettungsarten + ["-uebergang-", "-vorgaenger-"]).contains { name.contains($0) }
    }

    /// Ob eine Meldung sagt, dass eine Nebendatei beiseitegelegt wurde. Bis 2.9.7 zählte nur die Wendung „ließen sich
    /// nicht öffnen“; sie trifft die Meldungen des Starts zu Sitzplänen und Lesezeichen. Die Meldungen zur
    /// Lernendendatei und zum Archiv nennen den Namen der Rettungsdatei in Anführungszeichen, daran erkennt sie der
    /// Prüfstand (R1b-04). Gemessen ist das an der Lernendendatei; das Archiv und die übrigen Stämme stehen nach dem
    /// Code dabei.
    nonisolated static func meldetBeiseitegelegt(_ text: String) -> Bool {
        text.contains("ließen sich nicht öffnen") || rettungsarten.contains { art in
            ["sitzplaene", "lernende", "lesezeichen", "archiv"].contains { text.contains("„\($0)\(art)") }
        }
    }
}
