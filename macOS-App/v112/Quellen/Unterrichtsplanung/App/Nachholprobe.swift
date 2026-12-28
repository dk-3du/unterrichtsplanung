// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation

/// Das nachgeholte Einsetzen und der Hinweis beim Start am echten Fenster (2.9.8, BP7b; E1935).
///
/// Drei Lagen waren bis 2.9.8 nur im Prüfziel gemessen (E1933): das Nachholen des Einsetzens bei offenem Blatt (A4,
/// E1861), das Nachholen beim Beenden (E1921) und der stehende Hinweis beim Start über Klartext an der Stelle der
/// versiegelten Ablage (A6, E1863). Am Fenster zeigt sich, was das Prüfziel nicht sieht: ob ein Alert über einem
/// Blatt hängt, ob die App wirklich geht, ob der Hinweis als Alert mit einem Knopf steht.
@MainActor
enum Nachholprobe {

    /// Die Arten von `--uebergangstest`, die diese Probe führt — alle anderen führt `Uebergangsprobe`.
    static let arten: Set<String> = [
        "nachholen", "nachholen-blatt", "nachholen-beenden", "nachholen-beenden-blatt", "nachstart",
        "klartexthinweis", "klartexthinweis-ohne",
    ]

    /// Die Rettungskopie im Klartext, die der Treiber vor dem Start in den Prüfordner legt.
    static let rettungskopie = "lernende-alt-2026-11-30-100000.json"

    /// Der Hinweis, wenn eine Rückfrage an der Hauptfläche entfällt, weil ein Blatt offen ist (E1550).
    static let entfallen = "Eine Rückfrage entfiel, weil ein Blatt offen war."

    /// `--uebergangstest nachholen|nachholen-blatt`: Ein Mac ohne Planung übernimmt die versiegelte Datei
    /// `ENTSPERRPROBE_DATEI`; das Einsetzen scheitert am Schreibrecht des Ordners (Haken am Übergang, wie in den
    /// Prüfungen), das nächste Sichern holt es nach. Ohne Blatt steht danach die Rückfrage zur Rettungskopie als Alert
    /// am Fenster; mit dem Blatt „Klassen“ entfällt sie, kein Alert hängt über dem Blatt, und der Hinweis kommt, sobald das
    /// Blatt zu ist (E330, E394).
    /// `nachholen-beenden|nachholen-beenden-blatt`: Statt zu sichern, beendet der Lauf die App über ihren eigenen Weg
    /// („Unterrichtsplanung beenden“) — sie geht, ohne dass eine Rückfrage sie hält; die Zusicherungen dazu druckt
    /// die Schlussprüfung im Beenden. `nachstart`: der Start danach am selben Ordner — die Jahresdatei ist gelesen,
    /// keine Rückfrage, die Übersicht bietet die Rettungskopie an.
    /// `klartexthinweis`: Klartext im Prüfordner, der Merker „zuletzt selbst verschlüsselt geschrieben“ nachgestellt
    /// (`PRUEFSTAND_MERKER=1`, siehe `Pruefstaende.ablageMitNachgestelltemMerker`), keine Fassung davor — der Hinweis
    /// steht als Alert mit einem Knopf „OK“. `klartexthinweis-ohne`: dasselbe ohne Merker, kein Hinweis.
    /// Die Passphrase kommt aus `ENTSPERRPROBE_PASSPHRASE`, Abbilder nach `ENTSPERRBILD` (Pfadanfang).
    static func laufenUndBeenden(_ speicher: Planungsspeicher, art: String) {
        let umgebung = ProcessInfo.processInfo.environment
        let passphrase = umgebung["ENTSPERRPROBE_PASSPHRASE"] ?? ""
        let bildanfang = umgebung["ENTSPERRBILD"]
        Task { @MainActor in
            var zeilen = ["UEBERGANGSTEST (\(art))"]
            var bestanden = true
            func pruefen(_ gilt: Bool, _ text: String, _ sonst: String = "") {
                zeilen.append("  \(gilt ? "✓" : "✗") \(text)" + (gilt || sonst.isEmpty ? "" : " — \(sonst)"))
                if !gilt { bestanden = false }
            }
            @MainActor func ende() async {
                zeilen.append(bestanden ? "UEBERGANGSTEST bestanden" : "UEBERGANGSTEST mit Befund")
                print(zeilen.joined(separator: "\n"))
                await Pruefstaende.abschliessenUndBeenden(speicher)
            }
            @MainActor func hauptfenster() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.parent == nil } }
            @MainActor func pause(_ millisekunden: Int) async { try? await Task.sleep(for: .milliseconds(millisekunden)) }
            /// Ein Blatt steht, wenn der Speicher es führt und das Fenster es trägt.
            @MainActor func steht(_ dialog: Dialogfenster) async -> Bool {
                for _ in 0..<40 where speicher.offenerDialog != dialog || hauptfenster()?.attachedSheet == nil {
                    await pause(250)
                }
                return speicher.offenerDialog == dialog && hauptfenster()?.attachedSheet != nil
            }
            @MainActor func blattFort() async {
                for _ in 0..<40 where speicher.offenerDialog != nil || hauptfenster()?.attachedSheet != nil {
                    await pause(250)
                }
            }
            @MainActor func abbild(_ name: String) async {
                guard let bildanfang, let fenster = hauptfenster() else { return }
                await pause(900)
                Selbstabbild.ablegen(fenster.attachedSheet ?? fenster, nach: URL(fileURLWithPath: bildanfang + "-" + name + ".png"))
            }
            @MainActor func knoepfe(_ ansicht: NSView?) -> [NSButton] {
                guard let ansicht else { return [] }
                var gefunden: [NSButton] = []
                if let knopf = ansicht as? NSButton { gefunden.append(knopf) }
                for kind in ansicht.subviews { gefunden += knoepfe(kind) }
                return gefunden
            }
            @MainActor func texte(_ ansicht: NSView?) -> [String] {
                guard let ansicht else { return [] }
                var gefunden: [String] = []
                if let feld = ansicht as? NSTextField { gefunden.append(feld.stringValue) }
                for kind in ansicht.subviews { gefunden += texte(kind) }
                return gefunden
            }
            let ablage = speicher.sicherung.ablage
            let kopie = ablage.ordner.appendingPathComponent(Nachholprobe.rettungskopie, isDirectory: false)
            @MainActor func stand() -> String {
                "still \(speicher.sicherung.liegtStill), übergeben \(speicher.sicherung.uebergang.istUebergeben), "
                    + "Läufe \(speicher.sicherung.nacharbeitslaeufe), Riegel \(speicher.lernende.aufnahmeOffen), "
                    + "Frage „\(speicher.rueckfrage?.bestaetigung ?? "keine")“, Blatt \(speicher.offenerDialog?.rawValue ?? "—")"
            }
            @MainActor func uebersichtBietetAn() async {
                let uebersicht = await speicher.offenliegendeDateienErmitteln()
                pruefen(uebersicht.rettungskopien == [Nachholprobe.rettungskopie],
                        "die Übersicht der Verschlüsselung bietet die Rettungskopie an", "\(uebersicht.rettungskopien)")
            }

            // ── A6: der Hinweis beim Start ────────────────────────────────────────
            if art.hasPrefix("klartexthinweis") {
                let mitMerker = art == "klartexthinweis"
                // Der Hinweis entsteht beim Laden, vor dem Fenster; angeheftet wird er, sobald es steht.
                for _ in 0..<(mitMerker ? 40 : 16) where speicher.rueckfrage == nil || Pruefstaende.alertfenster() == nil {
                    await pause(250)
                }
                pruefen(speicher.planung != nil && !speicher.klartextAlarm && speicher.verschluesselungsstand == .aus,
                        "die Planung im Klartext ist geladen, ohne Alarm", "Stand \(speicher.verschluesselungsstand)")
                guard mitMerker else {
                    pruefen(speicher.rueckfrage == nil && Pruefstaende.alertfenster() == nil,
                            "ohne Merker steht kein Hinweis am Fenster", speicher.rueckfrage?.text ?? "ein Alert steht")
                    await ende()
                    return
                }
                let frage = speicher.rueckfrage
                guard let alert = Pruefstaende.alertfenster(), let frage else {
                    pruefen(false, "der Hinweis steht als Alert am Fenster", stand())
                    await ende()
                    return
                }
                pruefen(frage.text == Planungsspeicher.klartextOhneFassungDavorText && frage.ablehnung.isEmpty,
                        "der Hinweis steht als Alert am Fenster, mit dem Wortlaut von W3", frage.text)
                let titel = knoepfe(alert.contentView).map(\.title).filter { !$0.isEmpty }
                pruefen(titel == ["OK"], "der Alert hat genau einen Knopf „OK“", "\(titel)")
                let sichtbar = texte(alert.contentView)
                pruefen(sichtbar.contains { $0.contains("Die Planung liegt unverschlüsselt im Ordner der Ablage") }
                        && sichtbar.contains { $0.contains("Die Fassung davor fehlt.") },
                        "der Alert zeigt den Wortlaut", "\(sichtbar.map { String($0.prefix(40)) })")
                pruefen(sichtbar.contains("Hinweis") && !sichtbar.contains("Rückfrage"),
                        "die Überschrift lautet „Hinweis“ (E2017)", "\(sichtbar.map { String($0.prefix(40)) })")
                pruefen(!ablage.zuletztVersiegelt, "der Merker ist mit diesem Start gelöscht")
                await abbild("hinweis")
                if let fehlt = await Pruefstaende.vonHandAntworten(speicher, true) {
                    pruefen(false, "der Knopf „\(fehlt)“ ließ sich klicken")
                }
                for _ in 0..<24 where speicher.rueckfrage != nil || Pruefstaende.alertfenster() != nil { await pause(250) }
                pruefen(speicher.rueckfrage == nil && Pruefstaende.alertfenster() == nil && speicher.planung != nil,
                        "„OK“ schließt den Hinweis, die Planung bleibt geladen", stand())
                await ende()
                return
            }

            // ── Der Start nach dem Beenden ────────────────────────────────────────
            if art == "nachstart" {
                guard speicher.verschluesselungsstand == .gesperrt, await steht(.entsperren) else {
                    pruefen(false, "vorher: die Ablage ist versiegelt, das Blatt „Passphrase eingeben“ steht",
                            "Stand \(speicher.verschluesselungsstand), Blatt \(speicher.offenerDialog?.rawValue ?? "—")")
                    await ende()
                    return
                }
                pruefen(true, "vorher: die Ablage ist versiegelt, das Blatt „Passphrase eingeben“ steht")
                await speicher.entsperren(passphrase: passphrase)
                await speicher.sicherung.entprelltJetzt()
                await blattFort()
                await pause(1500)
                pruefen(speicher.planung != nil && speicher.verschluesselungsstand == .an, "entsperrt, die Planung ist geladen",
                        "Stand \(speicher.verschluesselungsstand)")
                pruefen(!speicher.lernende.aufnahmeOffen && speicher.lernende.bestand != nil,
                        "der Start hat die Jahresdatei gelesen, der Riegel ist fort", stand())
                pruefen(speicher.rueckfrage == nil && Pruefstaende.alertfenster() == nil,
                        "der Start fragt nicht nach der Rettungskopie", speicher.rueckfrage?.text ?? "ein Alert steht")
                await uebersichtBietetAn()
                await ende()
                return
            }

            // ── Die Übernahme, deren Einsetzen am Schreibrecht scheitert ───────────
            let mitBlatt = art.hasSuffix("-blatt")
            let kopieVorher = try? Data(contentsOf: kopie)
            guard await steht(.neuePlanung), speicher.planung == nil, speicher.verschluesselungsstand == .aus,
                  kopieVorher != nil, let datei = umgebung["ENTSPERRPROBE_DATEI"] else {
                pruefen(false, "vorher: keine Planung, keine Verschlüsselung, „Neue Planungsdatei“ steht, die Rettungskopie liegt",
                        "Stand \(speicher.verschluesselungsstand), Blatt \(speicher.offenerDialog?.rawValue ?? "—"), "
                        + "Kopie \(kopieVorher == nil ? "fehlt" : "liegt"), Datei \(umgebung["ENTSPERRPROBE_DATEI"] ?? "fehlt")")
                await ende()
                return
            }
            pruefen(true, "vorher: keine Planung, keine Verschlüsselung, „Neue Planungsdatei“ steht, die Rettungskopie liegt")
            let pfad = ablage.ordner.path
            var gerufen = 0
            speicher.sicherung.uebergang.haken = { schritt in
                guard schritt == .einsetzen else { return }
                gerufen += 1
                if gerufen == 1 {
                    try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: pfad)
                }
            }
            @MainActor func schreibrechtZurueck() {
                try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: pfad)
            }
            speicher.importieren(von: URL(fileURLWithPath: datei))
            guard speicher.entsperrungUebernimmt, await steht(.entsperren) else {
                pruefen(false, "das Blatt „Planung übernehmen“ steht",
                        "Blatt \(speicher.offenerDialog?.rawValue ?? "—"), „\(speicher.meldungen.last?.text ?? "–")“")
                await ende()
                return
            }
            await speicher.entsperren(passphrase: passphrase)
            await blattFort()
            let offen = speicher.planung != nil && speicher.sicherung.liegtStill && speicher.sicherung.uebergang.istUebergeben
            let grund = speicher.sicherung.stillgrund
            schreibrechtZurueck()
            pruefen(offen && gerufen == 1, "übernommen, das Einsetzen steht aus — der Ordner war ohne Schreibrecht",
                    "\(stand()), Haken \(gerufen)×, „\(speicher.meldungen.last?.text ?? "–")“")
            zeilen.append("  Grund der Störung: „\(grund)“")
            guard offen else {
                await ende()
                return
            }
            pruefen(speicher.sicherung.nacharbeitslaeufe == 0 && speicher.lernende.aufnahmeOffen,
                    "noch keine Nacharbeit, die Lernendenverwaltung ist verriegelt", stand())
            if let frage = speicher.rueckfrage {
                zeilen.append("  nach der Übernahme steht eine Rückfrage: „\(frage.text.split(separator: "\n").first ?? "")“")
            }
            if mitBlatt {
                speicher.dialogOeffnen(.klassen)
                guard await steht(.klassen) else {
                    pruefen(false, "das Blatt „Klassen“ steht am Fenster", stand())
                    await ende()
                    return
                }
                pruefen(true, "das Blatt „Klassen“ steht am Fenster")
            }

            // ── Das Beenden holt nach ─────────────────────────────────────────────
            if art.hasPrefix("nachholen-beenden") {
                let davor = zeilen
                Pruefstaende.schlusspruefung = {
                    var schluss: [String] = []
                    var gut = bestanden
                    func zusichern(_ gilt: Bool, _ text: String, _ sonst: String = "") {
                        schluss.append("  \(gilt ? "✓" : "✗") \(text)" + (gilt || sonst.isEmpty ? "" : " — \(sonst)"))
                        if !gilt { gut = false }
                    }
                    zusichern(!speicher.sicherung.liegtStill && !speicher.sicherung.uebergang.istUebergeben,
                              "im Beenden: das Sichern hat das Einsetzen nachgeholt", speicher.sicherung.stillgrund)
                    zusichern(speicher.sicherung.nacharbeitslaeufe == 0, "im Beenden: keine Nacharbeit mehr",
                              "Läufe \(speicher.sicherung.nacharbeitslaeufe)")
                    zusichern(speicher.rueckfrage == nil && Pruefstaende.alertfenster() == nil,
                              "im Beenden: keine Rückfrage hält die App auf", speicher.rueckfrage?.text ?? "ein Alert steht")
                    zusichern(speicher.lernende.aufnahmeOffen, "im Beenden: der Riegel hält bis zum nächsten Start")
                    zusichern((try? Data(contentsOf: kopie)) == kopieVorher, "im Beenden: die Rettungskopie liegt, wie sie lag")
                    schluss.append("  die App geht über ihren eigenen Weg ✓")
                    schluss.append(gut ? "UEBERGANGSTEST bestanden" : "UEBERGANGSTEST mit Befund")
                    return schluss
                }
                print(davor.joined(separator: "\n"))
                fflush(stdout)
                // Abgemeldet ist der Lauf erst hier: Was folgt, ist das Beenden selbst und seine Schlussprüfung.
                Pruefstaende.abschliessen()
                speicher.beenden()
                // Ohne Blatt kehrt `beenden()` nur zurück, wenn es abgelehnt wurde; mit Blatt geht die App abgesetzt.
                await pause(8000)
                Pruefstaende.schlusspruefung = nil
                print("  ✗ die App ging nicht — \(stand()), Alert \(Pruefstaende.alertfenster() == nil ? "keiner" : "steht")")
                print("UEBERGANGSTEST mit Befund")
                fflush(stdout)
                await Pruefstaende.abschliessenUndBeenden(speicher)
                return
            }

            // ── Das Sichern holt nach ─────────────────────────────────────────────
            speicher.jetztSichern()
            await speicher.sicherung.entprelltJetzt()
            pruefen(!speicher.sicherung.liegtStill && !speicher.sicherung.uebergang.istUebergeben,
                    "das Sichern hat das Einsetzen nachgeholt", "\(stand()), „\(speicher.sicherung.stillgrund)“")
            await speicher.sicherung.nacharbeitAbwarten()
            // Meldungen verfallen nach ihrer Frist: gleich lesen und über die nächsten Sekunden sammeln.
            var gemeldet = Set(speicher.meldungen.map(\.text))
            for _ in 0..<8 {
                await pause(250)
                gemeldet.formUnion(speicher.meldungen.map(\.text))
            }
            pruefen(speicher.sicherung.nacharbeitslaeufe == 1, "die Nacharbeit lief genau einmal",
                    "Läufe \(speicher.sicherung.nacharbeitslaeufe)")
            pruefen(!speicher.lernende.aufnahmeOffen && speicher.lernende.bestand != nil,
                    "die Jahresdatei ist gelesen, der Riegel ist fort", stand())
            if mitBlatt {
                pruefen(speicher.rueckfrage == nil && Pruefstaende.alertfenster() == nil,
                        "keine Rückfrage, kein Alert über dem Blatt", speicher.rueckfrage?.text ?? "ein Alert steht")
                // Der Ton kommt sofort; der Text kommt, wenn das Blatt zu ist (E330, E394).
                pruefen(!gemeldet.contains(Nachholprobe.entfallen), "über dem Blatt steht der Hinweis auf die entfallene Rückfrage noch nicht")
                pruefen(speicher.offenerDialog == .klassen && hauptfenster()?.attachedSheet != nil,
                        "das Blatt „Klassen“ steht weiter", stand())
                pruefen((try? Data(contentsOf: kopie)) == kopieVorher, "die Rettungskopie liegt, wie sie lag")
                await uebersichtBietetAn()
                await abbild("blatt")
                speicher.offenerDialog = nil
                await blattFort()
                var danach = Set(speicher.meldungen.map(\.text))
                for _ in 0..<20 where !danach.contains(Nachholprobe.entfallen) {
                    await pause(250)
                    danach.formUnion(speicher.meldungen.map(\.text))
                }
                pruefen(danach.contains(Nachholprobe.entfallen),
                        "nach dem Schließen des Blatts ist der Hinweis „\(Nachholprobe.entfallen)“ gemeldet",
                        danach.sorted().map { String($0.prefix(60)) }.joined(separator: " | "))
                await pause(1000)
                pruefen(speicher.rueckfrage == nil && Pruefstaende.alertfenster() == nil,
                        "die Rückfrage kommt nach dem Schließen nicht nach", speicher.rueckfrage?.text ?? "ein Alert steht")
                await abbild("danach")
            } else {
                for _ in 0..<40 where speicher.rueckfrage?.bestaetigung != "Versiegeln" || Pruefstaende.alertfenster() == nil {
                    await pause(250)
                }
                let frage = speicher.rueckfrage
                pruefen(frage?.bestaetigung == "Versiegeln" && frage?.ablehnung == "Liegen lassen"
                        && Pruefstaende.alertfenster() != nil,
                        "die Rückfrage zur Rettungskopie steht als Alert am Fenster", stand())
                let ueberschriften = texte(Pruefstaende.alertfenster()?.contentView)
                pruefen(ueberschriften.contains("Rückfrage") && !ueberschriften.contains("Hinweis"),
                        "die Überschrift lautet „Rückfrage“ (E2017)", "\(ueberschriften.map { String($0.prefix(40)) })")
                await abbild("frage")
                if frage != nil, let fehlt = await Pruefstaende.vonHandAntworten(speicher, false) {
                    pruefen(false, "der Knopf „\(fehlt)“ ließ sich klicken")
                }
                for _ in 0..<24 where speicher.rueckfrage != nil || Pruefstaende.alertfenster() != nil { await pause(250) }
                pruefen((try? Data(contentsOf: kopie)) == kopieVorher, "nach „Liegen lassen“ liegt die Rettungskopie, wie sie lag")
            }
            await ende()
        }
    }
}
