// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// Eine Eingabe, die noch im Feld steht, wenn das Blatt bestätigt wird (F105-01, seit 2.9.10; E2149, E2158): Gilt sie? Je
/// Blatt tippt der Lauf in ein Feld, ohne es zu verlassen, und bestätigt dann auf drei Wegen: mit einem Klick auf den Knopf,
/// mit ⏎ und mit einem Druck ohne Maus, wie ihn die Sprachsteuerung oder eine andere Bedienungshilfe auslöst. Den Druck ohne
/// Maus stellt der Lauf als Klick nach, während `Schreibende` schweigt: Dann bleibt die Schreibmarke im Feld wie bei einer
/// Bedienungshilfe, die kein Mausereignis schickt. Die Knöpfe sind SwiftUI-Knöpfe, im Baum der Bedienungshilfen des eigenen
/// Prozesses ohne Rolle (App/Entsperrprobe.swift). Der Knopf liegt im Fuß des Blatts rechts, der Punkt 40 pt vor dem
/// rechten Rand und 28 pt über dem unteren. Übernimmt das Feld ⏎ selbst und das Blatt bleibt stehen, folgt der Klick.
/// Blätter: Ferien, Prüfungen, ⌘K (Fachname), Einstellungen (Wochenzahl und erster Schultag, R106-05), Vorhaben, Sitzplan
/// (Name am Tisch), Lernende (Notiz zu einer Maßnahme), „Einstellungen der Mitteilung“ und Bogen „Termin“. „Neue Planung“
/// nicht: Sie ersetzte die
/// Planung, und ihr Wochenzahlfeld ist dasselbe wie in „Einstellungen“.
/// Zuletzt zwei Fälle zu R106-01 (E2168, E2172): In „Ferien“ und in ⌘K tippen, dann ⎋ mit der Schreibmarke im Feld. ⎋ wirkt
/// dort wie „Fertig“: Das Getippte gilt gleich danach und bleibt, wenn danach das Vorhaben-Blatt geöffnet und übernommen wird.
/// Dazu, aus der Re-Review: Beenden und der Sprung ins Raster, während getippt ist (RR106-01, RR106-02, E2176), eine mit ⌘Z
/// zurückgenommene Umbenennung, die nicht wiederkommt (RR106-03, E2177), und „Termin ändern“ mit einem Tag außerhalb der
/// Planung (R106-03, E2178).
/// Aufruf `--uebergangstest eingabemessung` mit der versiegelten Saat der Lernenden und `ENTSPERRPROBE_PASSPHRASE`.
@MainActor
enum Eingabemessung {
    static let arten: Set<String> = ["eingabemessung"]

    enum Weg: String, CaseIterable {
        case klick = "Klick"
        case eingabe = "⏎"
        case ohneMaus = "ohne Maus"

        /// Für getippte Texte: nur Zeichen, die jede Tastenbelegung liefert.
        var kurz: String {
            switch self {
            case .klick: "Klick"
            case .eingabe: "Eingabe"
            case .ohneMaus: "ohne Maus"
            }
        }
    }

    /// Was ein Fall erst am offenen Blatt erfährt — etwa den Namen des Fachs, das im Feld steht.
    @MainActor
    private final class Merker {
        var alt = ""
        var neu = ""
    }

    static func laufenUndBeenden(_ speicher: Planungsspeicher, art: String) {
        print("UEBERGANGSTEST (\(art)) — eine Eingabe im Feld, wenn das Blatt bestätigt wird (F105-01)")
        fflush(stdout)
        @MainActor func sag(_ t: String) {
            print("  " + t)
            fflush(stdout)
        }
        // Die Reißleine wie in den anderen Prüfständen: Kommt der Lauf nicht bis zum Ende, steht ein ✗ im Protokoll.
        let reissleine = Task { @MainActor in
            try? await Task.sleep(for: .seconds(420))
            guard !Task.isCancelled else { return }
            sag("✗ Reißleine nach 420 s")
            await Pruefstaende.abschliessenUndBeenden(speicher)
        }
        Task { @MainActor in
            /// Die eine Uhr des Laufs: AppKit braucht zwischen Drücken und Loslassen und nach jedem Schritt Zeit für Ereignisse
            /// und Anzeige, die kein Signal des Programms meldet.
            @MainActor func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
            @MainActor func warten(_ sekunden: Double, _ bis: @MainActor () -> Bool) async -> Bool {
                for _ in 0..<Int(sekunden * 10) where !bis() { await pause(100) }
                return bis()
            }
            @MainActor func ende() async {
                reissleine.cancel()
                await Pruefstaende.abschliessenUndBeenden(speicher)
            }
            @MainActor func haupt() -> NSWindow? {
                NSApp.windows.first { $0.isVisible && $0.sheetParent == nil && !($0 is NSPanel) && $0.canBecomeMain }
            }
            @MainActor func ersthelfer(_ fenster: NSWindow?) -> String {
                guard let helfer = fenster?.firstResponder else { return "keiner" }
                if let text = helfer as? NSTextView, text.isFieldEditor { return "ein Textfeld" }
                return String(describing: type(of: helfer))
            }
            @MainActor func taste(_ zeichen: String, code: UInt16, _ tasten: NSEvent.ModifierFlags, in fenster: NSWindow?) {
                for art in [NSEvent.EventType.keyDown, .keyUp] {
                    guard let e = NSEvent.keyEvent(with: art, location: .zero, modifierFlags: tasten,
                                                   timestamp: ProcessInfo.processInfo.systemUptime,
                                                   windowNumber: fenster?.windowNumber ?? 0, context: nil,
                                                   characters: zeichen, charactersIgnoringModifiers: zeichen,
                                                   isARepeat: false, keyCode: code) else { continue }
                    NSApp.postEvent(e, atStart: false)
                }
            }
            @MainActor func klicken(_ punkt: NSPoint, in fenster: NSWindow) async {
                for art in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if art == .leftMouseUp { await pause(110) }
                    if let e = NSEvent.mouseEvent(with: art, location: punkt, modifierFlags: [],
                                                  timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: fenster.windowNumber, context: nil, eventNumber: 0,
                                                  clickCount: 1, pressure: art == .leftMouseDown ? 1 : 0) {
                        NSApp.postEvent(e, atStart: false)
                    }
                }
            }
            @MainActor func alle<T: NSView>(_ ansicht: NSView?, _ art: T.Type) -> [T] {
                guard let ansicht else { return [] }
                return ((ansicht as? T).map { [$0] } ?? []) + ansicht.subviews.flatMap { alle($0, art) }
            }
            @MainActor func felder(_ w: NSWindow, _ passt: (NSTextField) -> Bool) -> [NSTextField] {
                alle(w.contentView, NSTextField.self).filter { $0.isEditable && !$0.isHiddenOrHasHiddenAncestor && passt($0) }
            }
            /// Gefunden am Inhalt, nicht am Platzhalter: Im gruppierten `Form` wird der Titel eines Felds zur verborgenen
            /// Beschriftung, einen Platzhalter gibt es dort nicht (erster Lauf am 17.12.2026).
            @MainActor func datumsfeld(_ w: NSWindow, _ tag: Tag) -> NSTextField? {
                felder(w) { $0.stringValue == tag.deutsch }.first
            }
            /// Für einen Befund: welche Felder das Blatt zeigt.
            @MainActor func feldliste(_ w: NSWindow) -> String {
                felder(w) { _ in true }.prefix(8).map { "„\($0.stringValue)“" + ($0.placeholderString.map { " [\($0)]" } ?? "") }
                    .joined(separator: ", ")
            }
            @MainActor func zu(_ w: NSWindow) -> Bool { !w.isVisible || w.sheetParent == nil }
            /// Getippt wie von Hand, Zeichen für Zeichen als Taste (wie in der Lernendenprobe): alles markiert, dann der
            /// neue Text. Ein Feld, das schon bearbeitet wird, behält seinen Editor — ein zweites `makeFirstResponder`
            /// beendete das Umbenennen am Tisch.
            @MainActor func tippen(_ text: String, in w: NSWindow, _ feld: NSTextField) async -> Bool {
                w.makeKeyAndOrderFront(nil)
                if feld.currentEditor() == nil { w.makeFirstResponder(feld) }
                await pause(250)
                guard let editor = feld.currentEditor() as? NSTextView else { return false }
                editor.selectAll(nil)
                for zeichen in text { taste(String(zeichen), code: 0, [], in: w) }
                return await warten(2) { (feld.currentEditor() as? NSTextView)?.string == text }
            }

            /// Das Blatt bestätigen, auf einem der drei Wege; zurück kommt, was dabei auffiel.
            @MainActor func bestaetigen(_ weg: Weg, _ w: NSWindow, rueckfrageBestaetigen: Bool) async -> String {
                guard let inhalt = w.contentView else { return ", Blatt ohne Inhalt" }
                let punkt = NSPoint(x: inhalt.frame.width - 40, y: 28)
                var auskunft = ""
                switch weg {
                case .klick:
                    await klicken(punkt, in: w)
                case .eingabe:
                    taste("\r", code: 36, [], in: w)
                    if !(await warten(1.5) { zu(w) || Pruefstaende.alertfenster() != nil }) {
                        auskunft = ", ⏎ übernahm im Feld, danach der Klick"
                        await klicken(punkt, in: w)
                    }
                case .ohneMaus:
                    let beobachter = Schreibende.gesperrt
                    Schreibende.gesperrt = { true }
                    auskunft = ", Tastatur beim Druck bei \(ersthelfer(w))"
                    await klicken(punkt, in: w)
                    await pause(300)
                    Schreibende.gesperrt = beobachter
                }
                if await warten(1.5, { zu(w) || Pruefstaende.alertfenster() != nil }), Pruefstaende.alertfenster() != nil,
                   let frage = speicher.rueckfrage {
                    auskunft += ", Rückfrage „\(frage.text.prefix(70))“"
                    _ = await Pruefstaende.vonHandAntworten(speicher, rueckfrageBestaetigen)
                }
                if !(await warten(3) { zu(w) }) { auskunft += ", das Blatt steht noch" }
                return auskunft
            }

            /// Alles schließen, was noch steht — ein Bogen oder Unterblatt zuerst, mit „Verwerfen“, wenn gefragt wird.
            @MainActor func aufraeumen(_ f: NSWindow) async {
                if speicher.rueckfrage != nil { _ = await Pruefstaende.vonHandAntworten(speicher, false) }
                for _ in 0..<3 {
                    guard let oben = f.attachedSheet else { break }
                    let ziel = oben.attachedSheet ?? oben
                    ziel.makeFirstResponder(nil)
                    taste("\u{1b}", code: 53, [], in: ziel)
                    _ = await warten(1.5) { Pruefstaende.alertfenster() != nil || zu(ziel) }
                    if Pruefstaende.alertfenster() != nil {
                        if speicher.rueckfrage != nil {
                            _ = await Pruefstaende.vonHandAntworten(speicher, true)
                        } else {
                            _ = await Pruefstaende.eigenesAlertDruecken("Verwerfen") { true }
                        }
                    }
                    _ = await warten(2) { zu(ziel) }
                }
                if f.attachedSheet != nil {
                    speicher.alleDialogeSchliessen()
                    _ = await warten(3) { f.attachedSheet == nil }
                }
                await pause(500)
            }

            /// Ein Fall: Blatt öffnen, Feld vorbereiten und tippen, auf dem Weg bestätigen, lesen, was gilt.
            @MainActor func fall(_ name: String, _ weg: Weg, in f: NSWindow, blatt: @MainActor () -> NSWindow?,
                                 oeffnen: @MainActor () async -> Void,
                                 feld: @MainActor (NSWindow) async -> NSTextField?, text: @MainActor () -> String,
                                 gilt: @MainActor () -> String, erwartet: @MainActor () -> String,
                                 rueckfrageBestaetigen: Bool = false) async {
                await oeffnen()
                _ = await warten(6) { blatt() != nil }
                await pause(800)
                guard let w = blatt() else {
                    sag("✗ \(name) · \(weg.rawValue): kein Blatt")
                    await aufraeumen(f)
                    return
                }
                // Ohne das gesuchte Feld wird nicht getippt — nie in ein anderes, das gerade die Schreibmarke hat.
                guard let ziel = await feld(w) else {
                    sag("✗ \(name) · \(weg.rawValue): kein Feld im Blatt (Felder: \(feldliste(w)))")
                    await aufraeumen(f)
                    return
                }
                let neu = text()
                let getippt = await tippen(neu, in: w, ziel)
                let auskunft = await bestaetigen(weg, w, rueckfrageBestaetigen: rueckfrageBestaetigen)
                // Was das Blatt übergibt, kann einen Durchgang der Anzeige später ankommen.
                _ = await warten(3) { gilt() == erwartet() }
                let ist = gilt(), soll = erwartet()
                sag("\(ist == soll ? "✓" : "✗") \(name) · \(weg.rawValue): getippt „\(neu)“"
                    + "\(getippt ? "" : " (nicht im Feld)"), danach „\(ist)“\(ist == soll ? "" : ", erwartet „\(soll)“")"
                    + auskunft)
                await aufraeumen(f)
            }

            // ── Aufbau ───────────────────────────────────────────────
            await pause(2500)
            if speicher.verschluesselungsstand == .gesperrt {
                await speicher.entsperren(passphrase: ProcessInfo.processInfo.environment["ENTSPERRPROBE_PASSPHRASE"] ?? "")
                await pause(600)
            }
            for _ in 0..<40 where haupt() == nil || speicher.lernende.bestand == nil || speicher.planung == nil {
                await pause(250)
            }
            guard let f = haupt(), speicher.lernende.bestand != nil, let planung = speicher.planung else {
                sag("✗ kein Fenster, keine Planung oder keine Lernenden")
                await ende()
                return
            }
            NSApp.activate(ignoringOtherApps: true)
            f.makeKeyAndOrderFront(nil)
            await pause(800)
            sag("Hauptfenster vorn: Hauptfokus \(f.isKeyWindow ? "ja" : "nein"), App aktiv \(NSApp.isActive ? "ja" : "nein")")
            let erstesBlatt: @MainActor () -> NSWindow? = { f.attachedSheet }
            let unterblatt: @MainActor () -> NSWindow? = { f.attachedSheet?.attachedSheet }

            // ── Ferien: Beginn eines Zeitraums ──
            if planung.ferien.isEmpty { _ = speicher.ferienHinzufuegen() }
            for weg in Weg.allCases {
                guard let z = speicher.planung?.ferien.first else {
                    sag("✗ Ferien · Beginn · \(weg.rawValue): kein Zeitraum")
                    break
                }
                let neu = z.von.plus(tage: 1)
                await fall("Ferien · Beginn", weg, in: f, blatt: erstesBlatt,
                           oeffnen: { speicher.offenerDialog = .ferien },
                           feld: { datumsfeld($0, z.von) }, text: { neu.deutsch },
                           gilt: { speicher.planung?.ferien.first { $0.id == z.id }?.von.deutsch ?? "—" },
                           erwartet: { neu.deutsch })
            }

            // ── Prüfungen: Beginn einer Sperre ──
            if speicher.planung?.sperrzeiten.isEmpty == true { _ = speicher.sperrzeitHinzufuegen() }
            for weg in Weg.allCases {
                guard let z = speicher.planung?.sperrzeiten.first else {
                    sag("✗ Prüfungen · Beginn der Sperre · \(weg.rawValue): keine Sperre")
                    break
                }
                let neu = z.von.plus(tage: 1)
                await fall("Prüfungen · Beginn der Sperre", weg, in: f, blatt: erstesBlatt,
                           oeffnen: { speicher.offenerDialog = .pruefungen },
                           feld: { datumsfeld($0, z.von) }, text: { neu.deutsch },
                           gilt: { speicher.planung?.sperrzeiten.first { $0.id == z.id }?.von.deutsch ?? "—" },
                           erwartet: { neu.deutsch })
            }

            // ── ⌘K: Fachname unter „Fachfarben“ ──
            // Umbenennen lässt sich nur ein Fach, das noch keine Klasse und kein Kurs trägt — angelegt wie mit „Fachfarbe
            // festlegen“.
            if let p = speicher.planung, !p.kenntFach("messfach") {
                speicher.fachfarbeSetzen(fach: "messfach", ton: Farbwelt.ton(Farbwelt.naechsteFreieFarbe(p.farbnutzung)).schluessel)
            }
            for weg in Weg.allCases {
                let m = Merker()
                await fall("⌘K · Fachname", weg, in: f, blatt: erstesBlatt,
                           oeffnen: { speicher.offenerDialog = .klassen },
                           feld: { w in
                               // Die Leiste auf „Fachfarben“, wie von Hand.
                               if let leiste = alle(w.contentView, NSTableView.self).first(where: {
                                   $0.identifier?.rawValue == "Seitenleiste" && $0.numberOfRows >= 2 }) {
                                   let r = leiste.rect(ofRow: 1)
                                   await klicken(leiste.convert(NSPoint(x: r.midX, y: r.midY), to: nil), in: w)
                                   _ = await warten(2) { leiste.selectedRow == 1 }
                                   await pause(500)
                               }
                               let feld = felder(w) { $0.stringValue.hasPrefix("messfach") }.first
                               m.alt = feld?.stringValue ?? ""
                               m.neu = m.alt + "x"
                               return feld
                           },
                           text: { m.neu },
                           gilt: {
                               guard let farben = speicher.planung?.fachfarben, !m.alt.isEmpty else { return "kein Fach" }
                               if farben[Farbwelt.fachSchluessel(m.neu)] != nil { return m.neu }
                               return farben[Farbwelt.fachSchluessel(m.alt)] != nil ? m.alt : "—"
                           },
                           erwartet: { m.neu })
            }

            // ── Einstellungen: Unterrichtswochen ──
            for weg in Weg.allCases {
                let alt = speicher.planung?.wochen ?? 1
                let neu = alt < Kennwerte.wochenMax ? alt + 1 : alt - 1
                await fall("Einstellungen · Unterrichtswochen", weg, in: f, blatt: erstesBlatt,
                           oeffnen: { speicher.offenerDialog = .einstellungen },
                           feld: { w in felder(w) { $0.stringValue == String(alt) }.first }, text: { String(neu) },
                           gilt: { String(speicher.planung?.wochen ?? 0) }, erwartet: { String(neu) },
                           rueckfrageBestaetigen: true)
            }

            // ── Einstellungen: erster Schultag (R106-05, E2169) ──
            // Das Datumsfeld des Blatts, das bei `Schreibende` angemeldet ist (die Wochenzahl übergibt ohne Anmeldung). Fehlt
            // ein erster Schultag oder liegt er auf dem Start, setzt der Lauf ihn vorher auf den Mittwoch der ersten Woche. Dann
            // ist das Feld da und zeigt einen anderen Tag als „Erste Woche des Schuljahres“.
            if let p = speicher.planung, p.ersterSchultag == nil || p.ersterSchultag == p.start {
                speicher.einstellungenUebernehmen(start: p.start, wochen: p.wochen, ersterSchultag: p.start.plus(tage: 2))
                await pause(300)
            }
            for weg in Weg.allCases {
                guard let start = speicher.planung?.start, let alt = speicher.planung?.ersterSchultag else {
                    sag("✗ Einstellungen · Erster Schultag · \(weg.rawValue): kein erster Schultag")
                    break
                }
                let neu = alt == start.plus(tage: 1) ? start.plus(tage: 2) : start.plus(tage: 1)
                await fall("Einstellungen · Erster Schultag", weg, in: f, blatt: erstesBlatt,
                           oeffnen: { speicher.offenerDialog = .einstellungen },
                           feld: { w in datumsfeld(w, alt) }, text: { neu.deutsch },
                           gilt: { speicher.planung?.ersterSchultag?.deutsch ?? "keiner" }, erwartet: { neu.deutsch },
                           rueckfrageBestaetigen: true)
            }

            // ── Vorhaben: Datum ──
            if let klasse = speicher.planung?.klassen.first, let start = speicher.planung?.start {
                for (stelle, weg) in Weg.allCases.enumerated() {
                    let titel = "Eingabemessung \(stelle + 1)"
                    // In der Woche des Vorhabens (Woche 1), damit nichts außerhalb der gewählten Woche liegt.
                    let alt = start, neu = start.plus(tage: 1 + stelle)
                    await fall("Vorhaben · Datum", weg, in: f, blatt: erstesBlatt,
                               oeffnen: {
                                   var entwurf = VorhabenEntwurf(klasseId: klasse.id, woche: 1)
                                   entwurf.titel = titel
                                   entwurf.datum = alt
                                   entwurf.vorbelegungMerken()
                                   speicher.vorhabenReiter = .grundlegendes
                                   speicher.vorhabenDialog = entwurf
                               },
                               feld: { datumsfeld($0, alt) }, text: { neu.deutsch },
                               gilt: { speicher.planung?.eintraege.first { $0.titel == titel }.map { $0.datum?.deutsch ?? "ohne Datum" }
                                   ?? "nicht gesichert" },
                               erwartet: { neu.deutsch }, rueckfrageBestaetigen: true)
                }
            } else {
                sag("✗ Vorhaben · Datum: keine Klasse in der Planung")
            }

            // ── Sitzplan: Name am Tisch ──
            if let klasse = speicher.planung?.klassen.first {
                _ = speicher.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Ada", "Alan", "Grace"]))
                for weg in Weg.allCases {
                    let neu = "Tisch \(weg.kurz)"
                    await fall("Sitzplan · Name am Tisch", weg, in: f, blatt: erstesBlatt,
                               oeffnen: { speicher.sitzplanOeffnen(klasse: klasse.id) },
                               feld: { w in
                                   guard await warten(3, { alle(w.contentView, Sitzplanansicht.self).first != nil }),
                                         let flaeche = alle(w.contentView, Sitzplanansicht.self).first,
                                         let tisch = flaeche.plan.tische.first else { return nil }
                                   flaeche.umbenennenBeginnen(tisch.id)
                                   await pause(300)
                                   return ((w.firstResponder as? NSTextView)?.delegate as? NSTextField)
                               },
                               text: { neu },
                               gilt: { speicher.sitzplan(fuer: klasse.id)?.tische.first?.name ?? "—" },
                               erwartet: { neu })
                }
            } else {
                sag("✗ Sitzplan · Name am Tisch: keine Klasse in der Planung")
            }

            // ── Lernende: eine Maßnahme mit Notiz, eine Mitteilung mit Tag ──
            let s = Zeitrechnung.jetztAlsZeitstempel(), heute = Tag.heute
            guard let vorher = speicher.lernende.bestand,
                  let gruppe = vorher.lerngruppen.first(where: {
                      $0.archiviert.isEmpty && !Lernendenverzeichnis(vorher).mitglieder($0.id).isEmpty }),
                  let person = Lernendenverzeichnis(vorher).mitglieder(gruppe.id).first?.id,
                  let mit = vorher.mitNeuemAnliegen(.mitteilung, titel: "Eingabemessung Mitteilung", lerngruppe: gruppe.id,
                                                    betroffene: [person], datum: heute.iso, frist: "", jetzt: s),
                  let mass = mit.bestand.mitRuecklauf(mit.id, person, stand: .offen, datum: "", notiz: "", jetzt: s)
                      .mitNeuemAnliegen(.massnahme, titel: "Eingabemessung Maßnahme", lerngruppe: gruppe.id,
                                        betroffene: [person], datum: heute.iso, frist: heute.plus(tage: 7).iso, jetzt: s),
                  speicher.lernendenUebernehmen(mass.bestand.mitRuecklauf(mass.id, person, stand: .offen, datum: "",
                                                                          notiz: "Notiz alt", jetzt: s)) == nil else {
                sag("✗ Lernende: Mitteilung und Maßnahme nicht angelegt")
                await ende()
                return
            }
            @MainActor func notiz() -> String {
                speicher.lernende.bestand.flatMap { Lernendenverzeichnis($0).rueckmeldung(mass.id, person)?.notiz } ?? "—"
            }
            for weg in Weg.allCases {
                let alt = notiz(), neu = "Notiz \(weg.kurz)"
                await fall("Lernende · Notiz zur Maßnahme", weg, in: f, blatt: erstesBlatt,
                           oeffnen: {
                               speicher.lernendenBlattOeffnen(gruppe: gruppe.id)
                               speicher.lernendenVorgabe?.gruppenteil = .massnahmen
                               speicher.lernendenVorgabe?.anliegen = mass.id
                               speicher.lernendenVorgabe?.person = person
                           },
                           feld: { w in
                               _ = await warten(4) { !felder(w) { $0.stringValue == alt }.isEmpty }
                               return felder(w) { $0.stringValue == alt }.first
                           },
                           text: { neu }, gilt: { notiz() }, erwartet: { neu })
            }
            for (stelle, weg) in Weg.allCases.enumerated() {
                let neu = heute.plus(tage: -(stelle + 1))
                await fall("„Einstellungen der Mitteilung“ · Tag", weg, in: f, blatt: unterblatt,
                           oeffnen: {
                               speicher.lernendenBlattOeffnen(gruppe: gruppe.id)
                               speicher.lernendenVorgabe?.gruppenteil = .mitteilungen
                               speicher.lernendenVorgabe?.anliegen = mit.id
                               speicher.lernendenVorgabe?.mitteilungseinstellungen = true
                           },
                           feld: { w in
                               _ = await warten(4) { datumsfeld(w, heute) != nil }
                               return datumsfeld(w, heute)
                           },
                           text: { neu.deutsch },
                           gilt: {
                               speicher.lernendenblattGriff?.aenderungen()?.anliegen.first { $0.id == mit.id }?.datum ?? "unverändert"
                           },
                           erwartet: { neu.iso })
            }
            for (stelle, weg) in Weg.allCases.enumerated() {
                let titel = "Termin \(weg.kurz)", neu = heute.plus(tage: 3 + stelle)
                await fall("Bogen „Termin“ · Tag", weg, in: f, blatt: unterblatt,
                           oeffnen: {
                               speicher.lernendenBlattOeffnen()
                               speicher.lernendenVorgabe?.ansicht = .alle
                               speicher.lernendenVorgabe?.person = person
                               speicher.lernendenVorgabe?.anliegentag = heute
                               speicher.lernendenVorgabe?.anliegenbogen = .termin
                           },
                           feld: { w in
                               _ = await warten(4) { datumsfeld(w, heute) != nil }
                               guard let titelfeld = felder(w, { $0.placeholderString == "etwa Elterngespräch" }).first
                                       ?? felder(w, { $0.stringValue.isEmpty }).first,
                                     await tippen(titel, in: w, titelfeld) else { return nil }
                               return datumsfeld(w, heute)
                           },
                           text: { neu.deutsch },
                           gilt: {
                               speicher.lernendenblattGriff?.aenderungen()?.anliegen.first { $0.titel == titel }?.datum
                                   ?? "nicht angelegt"
                           },
                           erwartet: { neu.iso })
            }

            // ── R106-03 (E2169, E2178): „Termin ändern“ mit einem Tag außerhalb der Planung ──
            // Ein Termin, der schon ein Vorhaben hat, braucht einen Tag in der Planung. Gedrückt wird ohne Maus: Der Tag gilt erst
            // mit dem Abschluss im Knopf, und der Bogen muss danach stehen bleiben. Dass der Knopf getroffen ist, zeigt die Liste
            // der offenen Eingaben (1 vor dem Druck, 0 danach). Vorher als Gegenstück ein Tag in der Planung: Damit geht der
            // Bogen zu, und der Tag gilt.
            if let bestand = speicher.lernende.bestand, let p = speicher.planung, let klasse = p.klassen.first,
               let termin = bestand.mitNeuemAnliegen(.termin, titel: "Eingabemessung Termin", lerngruppe: "", betroffene: [person],
                                                     datum: p.start.plus(tage: 1).iso, frist: "", jetzt: s),
               speicher.termineUebernehmen(termin.bestand.mitTerminwunsch(termin.id, zeile: klasse.id)) == nil,
               speicher.hatVorhaben(termin.id) {
                let alt = p.start.plus(tage: 1), letzter = p.start.montagDerWoche.plus(tage: max(1, p.wochen) * 7 - 1)
                for (was, neu, bleibt) in [("Tag in der Planung", p.start.plus(tage: 2), false),
                                           ("Tag außerhalb der Planung", letzter.plus(tage: 3), true)] {
                    speicher.lernendenBlattOeffnen()
                    speicher.lernendenVorgabe?.ansicht = .alle
                    speicher.lernendenVorgabe?.person = person
                    speicher.lernendenVorgabe?.anliegen = termin.id
                    speicher.lernendenVorgabe?.anliegenbogen = .termin
                    _ = await warten(6) { unterblatt() != nil }
                    await pause(800)
                    guard let w = unterblatt(), await warten(4, { datumsfeld(w, alt) != nil }),
                          let ziel = datumsfeld(w, alt) else {
                        sag("✗ R106-03 „Termin ändern“ · \(was): kein Bogen oder kein Feld"
                            + "\(unterblatt().map { " (Felder: \(feldliste($0)))" } ?? "")")
                        await aufraeumen(f)
                        continue
                    }
                    let getippt = await tippen(neu.deutsch, in: w, ziel)
                    let vorDemDruck = Schreibende.ausstehend.count
                    let auskunft = await bestaetigen(.ohneMaus, w, rueckfrageBestaetigen: false)
                    await pause(500)
                    let nachDemDruck = Schreibende.ausstehend.count, steht = !zu(w)
                    let gilt = speicher.lernendenblattGriff?.aenderungen()?.anliegen.first { $0.id == termin.id }?.datum
                    let gruen = getippt && vorDemDruck == 1 && nachDemDruck == 0 && steht == bleibt
                        && (bleibt ? gilt == nil || gilt == alt.iso : gilt == neu.iso)
                    sag("\(gruen ? "✓" : "✗") R106-03 „Termin ändern“ · \(was): getippt „\(neu.deutsch)“"
                        + "\(getippt ? "" : " (nicht im Feld)"), danach der Bogen \(steht ? "offen" : "zu"), "
                        + "Tag im Entwurf „\(gilt ?? "unverändert")“"
                        + "\(gruen ? "" : ", erwartet \(bleibt ? "offen und unverändert" : "zu und „\(neu.iso)“")"); "
                        + "offene Eingaben vor dem Druck \(vorDemDruck), danach \(nachDemDruck)" + auskunft)
                    await aufraeumen(f)
                }
            } else {
                sag("✗ R106-03 „Termin ändern“: kein Termin mit Vorhaben")
            }

            // ── R106-01 (E2168, E2172): ⎋ wirkt in „Ferien“, „Prüfungen“ und ⌘K wie „Fertig“ ──
            // Wie von Hand: tippen und ⎋ drücken, während die Schreibmarke im Feld steht (anders als `aufraeumen`, das sie
            // vorher abnimmt). Grün heißt: Das Getippte gilt gleich nach ⎋ und unverändert weiter, nachdem das Vorhaben-Blatt
            // an seiner zweiten Anmeldung geöffnet und mit einem Klick übernommen ist. Bis E2172 galt es erst beim Abbau des
            // Blatts, still beim Öffnen des nächsten (gemessen mit E2168). `erwartet` rechnet aus dem Stand davor den Stand mit
            // dem Getippten.
            @MainActor func escWieFertig(_ name: String, oeffnen: @MainActor () -> Void,
                                          feld: @MainActor (NSWindow) async -> NSTextField?, text: @MainActor () -> String,
                                          erwartet: @MainActor (String) -> String, gilt: @MainActor () -> String) async {
                let vorher = gilt()
                oeffnen()
                _ = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                guard let w = erstesBlatt(), let ziel = await feld(w) else {
                    sag("✗ R106-01 \(name): kein Blatt oder kein Feld")
                    await aufraeumen(f)
                    return
                }
                let neu = text(), soll = erwartet(vorher)
                let getippt = await tippen(neu, in: w, ziel)
                let nachTippen = Schreibende.ausstehend.count
                taste("\u{1b}", code: 53, [], in: w)
                let geschlossen = await warten(3) { zu(w) }
                await pause(500)
                let nachEsc = gilt(), nachEscVorgemerkt = Schreibende.ausstehend.count
                guard let klasse = speicher.planung?.klassen.first, let start = speicher.planung?.start else {
                    sag("✗ R106-01 \(name): keine Klasse in der Planung")
                    await aufraeumen(f)
                    return
                }
                var entwurf = VorhabenEntwurf(klasseId: klasse.id, woche: 1)
                entwurf.titel = "R106-01 \(name)"
                entwurf.datum = start
                entwurf.vorbelegungMerken()
                speicher.vorhabenReiter = .grundlegendes
                speicher.vorhabenDialog = entwurf
                _ = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                let imVorhaben = Schreibende.ausstehend.count, beimOeffnen = gilt()
                guard let v = erstesBlatt() else {
                    sag("✗ R106-01 \(name): kein Vorhaben-Blatt")
                    await aufraeumen(f)
                    return
                }
                let auskunft = await bestaetigen(.klick, v, rueckfrageBestaetigen: true)
                await pause(500)
                let ist = gilt()
                let uebernommen = speicher.planung?.eintraege.contains { $0.titel == "R106-01 \(name)" } == true
                let gruen = geschlossen && nachEsc == soll && ist == soll && uebernommen
                sag("\(gruen ? "✓" : "✗") R106-01 \(name): getippt „\(neu)“\(getippt ? "" : " (nicht im Feld)"), ⎋"
                    + "\(geschlossen ? "" : " (das Blatt blieb stehen)"), danach „\(nachEsc)“, nach „Übernehmen“ im Vorhaben-Blatt "
                    + "„\(ist)“\(gruen ? "" : ", erwartet beide Male „\(soll)“, vorher „\(vorher)“")"
                    + "\(uebernommen ? "" : ", das Vorhaben ist nicht übernommen"); "
                    + "vorgemerkt nach dem Tippen \(nachTippen), "
                    + "nach ⎋ \(nachEscVorgemerkt), im Vorhaben-Blatt \(imVorhaben); gleich nach dem Öffnen des Vorhaben-Blatts "
                    + "„\(beimOeffnen)“" + auskunft)
                await aufraeumen(f)
            }
            if let z = speicher.planung?.ferien.first {
                await escWieFertig("Ferien · Beginn", oeffnen: { speicher.offenerDialog = .ferien },
                                   feld: { datumsfeld($0, z.von) }, text: { z.von.plus(tage: 2).deutsch },
                                   erwartet: { _ in z.von.plus(tage: 2).deutsch },
                                   gilt: { speicher.planung?.ferien.first { $0.id == z.id }?.von.deutsch ?? "—" })
            } else {
                sag("✗ R106-01 Ferien · Beginn: kein Zeitraum")
            }
            /// Den Bereich in der Leiste von ⌘K wählen, wie von Hand: 0 „Klassen/Kurse“, 1 „Fachfarben“.
            @MainActor func bereich(_ zeile: Int, in w: NSWindow) async {
                guard let leiste = alle(w.contentView, NSTableView.self).first(where: {
                    $0.identifier?.rawValue == "Seitenleiste" && $0.numberOfRows >= 2 }), leiste.selectedRow != zeile else { return }
                let r = leiste.rect(ofRow: zeile)
                await klicken(leiste.convert(NSPoint(x: r.midX, y: r.midY), to: nil), in: w)
                _ = await warten(2) { leiste.selectedRow == zeile }
                await pause(500)
            }
            let r = Merker()
            await escWieFertig("⌘K · Fachname", oeffnen: { speicher.offenerDialog = .klassen },
                                  feld: { w in
                                      await bereich(1, in: w)
                                      let feld = felder(w) { $0.stringValue.hasPrefix("messfach") }.first
                                      r.alt = feld?.stringValue ?? ""
                                      r.neu = r.alt + "y"
                                      return feld
                                  },
                                  text: { r.neu },
                                  erwartet: { alt in
                                      alt.components(separatedBy: ", ").map { $0 == r.alt ? r.neu : $0 }.sorted()
                                          .joined(separator: ", ")
                                  },
                                  gilt: {
                                      (speicher.planung?.fachfarben.keys.filter { $0.hasPrefix("messfach") }.sorted()
                                          .joined(separator: ", ")) ?? "kein Fach"
                                  })

            // ── RR106-01, RR106-02 (E2176): Das Blatt geht von außen zu, während getippt ist ──
            // „Unterrichtsplanung beenden“ über den Menüpunkt, wie ⌘Q ihn auslöst. `appBeenden` ist dabei eine Attrappe: Was in
            // dem Augenblick gilt, sichert das Beenden als Letztes (`beendenErlauben`). Und der Sprung aus „Prüfungen“ ins Raster,
            // gerufen wie von der Zeile, ohne Maus.
            @MainActor func menuepunkt(_ taste: String, in menue: NSMenu?) -> Bool {
                guard let menue else { return false }
                menue.update()
                guard let stelle = menue.items.firstIndex(where: {
                    $0.keyEquivalent == taste && !$0.keyEquivalentModifierMask.contains(.shift) }) else { return false }
                menue.performActionForItem(at: stelle)
                return true
            }
            @MainActor func vonAussen(_ name: String, beenden: Bool, oeffnen: @MainActor () -> Void,
                                      feld: @MainActor (NSWindow) async -> NSTextField?, text: @MainActor () -> String,
                                      gilt: @MainActor () -> String) async {
                let kopf = "\(beenden ? "RR106-01" : "RR106-02") \(name) · \(beenden ? "Beenden" : "Sprung ins Raster")"
                oeffnen()
                _ = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                // Erst am offenen Blatt: Verwürfe der Fall davor seinen Wert, gälte der noch beim Öffnen.
                let vorher = gilt()
                guard let w = erstesBlatt(), let ziel = await feld(w) else {
                    sag("✗ \(kopf): kein Blatt oder kein Feld")
                    await aufraeumen(f)
                    return
                }
                let neu = text()
                let getippt = await tippen(neu, in: w, ziel)
                let nachTippen = Schreibende.ausstehend.count
                var beimGehen: String?
                if beenden {
                    let wirklich = speicher.appBeenden
                    var gegangen = false
                    speicher.appBeenden = { gegangen = true }
                    if menuepunkt("q", in: NSApp.mainMenu?.items.first?.submenu), await warten(5, { gegangen }) { beimGehen = gilt() }
                    speicher.appBeenden = wirklich
                } else if let ziel = speicher.planung?.eintraege.first {
                    speicher.zeigeVorhaben(ziel.id)
                    beimGehen = gilt()
                }
                let geschlossen = await warten(3) { zu(w) }
                await pause(500)
                let danach = gilt()
                let gruen = getippt && geschlossen && beimGehen?.contains(neu) == true && danach.contains(neu)
                sag("\(gruen ? "✓" : "✗") \(kopf): getippt „\(neu)“\(getippt ? "" : " (nicht im Feld)"), vorher „\(vorher)“, "
                    + "\(beenden ? "beim Beenden" : "nach dem Sprung") „\(beimGehen ?? "kam nicht dazu")“, danach „\(danach)“; "
                    + "vorgemerkt nach dem Tippen \(nachTippen)\(geschlossen ? "" : ", das Blatt steht noch")")
                await aufraeumen(f)
            }
            @MainActor func faecher() -> String {
                (speicher.planung?.fachfarben.keys.filter { $0.hasPrefix("messfach") }.sorted().joined(separator: ", ")) ?? "kein Fach"
            }
            let q = Merker()
            /// Das Feld mit dem Tag, der am offenen Blatt gilt; getippt wird der Tag danach.
            @MainActor func feldMit(_ tag: Tag?, in w: NSWindow) -> NSTextField? {
                guard let tag else { return nil }
                q.neu = tag.plus(tage: 1).deutsch
                return datumsfeld(w, tag)
            }
            await vonAussen("Ferien · Beginn", beenden: true, oeffnen: { speicher.offenerDialog = .ferien },
                            feld: { feldMit(speicher.planung?.ferien.first?.von, in: $0) }, text: { q.neu },
                            gilt: { speicher.planung?.ferien.first?.von.deutsch ?? "—" })
            for beenden in [true, false] {
                await vonAussen("Prüfungen · Beginn der Sperre", beenden: beenden,
                                oeffnen: { speicher.offenerDialog = .pruefungen },
                                feld: { feldMit(speicher.planung?.sperrzeiten.first?.von, in: $0) }, text: { q.neu },
                                gilt: { speicher.planung?.sperrzeiten.first?.von.deutsch ?? "—" })
            }
            await vonAussen("⌘K · Fachname", beenden: true, oeffnen: { speicher.offenerDialog = .klassen },
                            feld: { w in
                                await bereich(1, in: w)
                                let feld = felder(w) { $0.stringValue.hasPrefix("messfach") }.first
                                q.neu = (feld?.stringValue ?? "") + "q"
                                return feld
                            },
                            text: { q.neu }, gilt: { faecher() })

            // ── RR106-03 (E2177): Umbenennen, ⎋, ⌘Z, ein anderes Blatt ──
            // Die Schreibmarke steht bei ⎋ im Feld. Grün heißt: Nach ⌘Z gilt der alte Name, auch nachdem „Einstellungen“ geöffnet
            // und wieder geschlossen ist.
            @MainActor func zurueckgenommen(_ name: String, oeffnen: @MainActor () -> Void,
                                            feld: @MainActor (NSWindow) async -> NSTextField?, text: @MainActor () -> String,
                                            gilt: @MainActor () -> String) async {
                let vorher = gilt()
                oeffnen()
                _ = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                guard let w = erstesBlatt(), let ziel = await feld(w) else {
                    sag("✗ RR106-03 \(name): kein Blatt oder kein Feld")
                    await aufraeumen(f)
                    return
                }
                let neu = text()
                let getippt = await tippen(neu, in: w, ziel)
                await pause(700)
                taste("\u{1b}", code: 53, [], in: w)
                let geschlossen = await warten(3) { zu(w) }
                await pause(500)
                let nachEsc = gilt()
                var griffe = 0
                while gilt() != vorher, griffe < 3 {
                    let gegriffen = NSApp.mainMenu?.items.contains { menuepunkt("z", in: $0.submenu) } == true
                    griffe += 1
                    await pause(500)
                    if !gegriffen { break }
                }
                let nachWiderruf = gilt()
                speicher.offenerDialog = .einstellungen
                _ = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                let beimNaechsten = gilt()
                await aufraeumen(f)
                let amEnde = gilt()
                let gruen = getippt && geschlossen && nachEsc != vorher && nachWiderruf == vorher && beimNaechsten == vorher
                    && amEnde == vorher
                sag("\(gruen ? "✓" : "✗") RR106-03 \(name): vorher „\(vorher)“, getippt „\(neu)“"
                    + "\(getippt ? "" : " (nicht im Feld)"), nach ⎋ „\(nachEsc)“, "
                    + "nach \(griffe) × ⌘Z „\(nachWiderruf)“, im nächsten Blatt „\(beimNaechsten)“, danach „\(amEnde)“"
                    + "\(geschlossen ? "" : ", das Blatt blieb bei ⎋ stehen")")
            }
            if let z = speicher.planung?.ferien.first {
                await zurueckgenommen("Ferien · Bezeichnung", oeffnen: { speicher.offenerDialog = .ferien },
                                      feld: { w in felder(w) { $0.stringValue == z.name }.first }, text: { "Messferien" },
                                      gilt: { speicher.planung?.ferien.first { $0.id == z.id }?.name ?? "—" })
            }
            if let z = speicher.planung?.sperrzeiten.first {
                await zurueckgenommen("Prüfungen · Bezeichnung der Sperre", oeffnen: { speicher.offenerDialog = .pruefungen },
                                      feld: { w in felder(w) { $0.stringValue == z.name }.first }, text: { "Messsperre" },
                                      gilt: { speicher.planung?.sperrzeiten.first { $0.id == z.id }?.name ?? "—" })
            }
            if let k = speicher.planung?.klassen.first(where: { !$0.istSonderzeile }) {
                await zurueckgenommen("⌘K · Klasse/Kurs", oeffnen: { speicher.offenerDialog = .klassen },
                                      feld: { w in
                                          await bereich(0, in: w)
                                          return felder(w) { $0.stringValue == k.name }.first
                                      },
                                      text: { "Messkurs" },
                                      gilt: { speicher.planung?.klassen.first { $0.id == k.id }?.name ?? "—" })
            }
            let u = Merker()
            await zurueckgenommen("⌘K · Fachname", oeffnen: { speicher.offenerDialog = .klassen },
                                  feld: { w in
                                      await bereich(1, in: w)
                                      let feld = felder(w) { $0.stringValue.hasPrefix("messfach") }.first
                                      u.neu = (feld?.stringValue ?? "") + "z"
                                      return feld
                                  },
                                  text: { u.neu }, gilt: { faecher() })

            // „Neue Planung“ misst der Lauf nicht: Sie ersetzte die Planung samt Lernendendaten, und ihr Wochenzahlfeld ist dasselbe
            // wie in „Einstellungen“. Dass „Planung anlegen“ zuerst abschließt, prüft `UebernehmenMitOffenerEingabePruefungen`.
            await ende()
        }
    }
}
