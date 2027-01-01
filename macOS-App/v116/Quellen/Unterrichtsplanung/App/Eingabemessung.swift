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
/// Seit 2.9.11 (F106-01, F106-02; E2189) dazu Handlungen ohne Maus, während getippt ist und das Feld die Schreibmarke
/// behält: im Sitzplan-Editor ⌘P, ⇧⌘P, die beiden Menübefehle (in der Menüleiste ausgelöst), die Knöpfe „Drucken …“ und „Als
/// PDF sichern …“, „Abbrechen“, „Namen neu eingeben …“ und „Sitzplan entfernen“ (dazu als Wache ⎋ im Feld, das nur das
/// Umbenennen abbricht), dazu ein Schließen von außen über den Speicher (SP9: Was das Feld danach übergibt, ändert den
/// nächsten Editor nicht), im Blatt „Lernende“ die Umschalter „Teil“ und „Zeigen“, „Für diese Person entfernen“ und
/// ebenso ein Schließen von außen (LE6a, LE6b; E2200). Die SwiftUI-Knöpfe findet der Lauf an ihren Rahmen (ohne Rolle und
/// Namen, E143), die Umschalter als `NSSegmentedControl`.
/// Seit 3.0.0 der Stundenplan in ⌘K (B12): Beginn und Ende einer Stunde und „Erste A-Woche“ auf den drei Wegen, mit ⎋ und beim Beenden, dazu das
/// Unterblatt „Wiederkehrendes Vorhaben“ auf den drei Wegen, mit ⎋ und beim Beenden samt der Frage am Bogen.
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

    /// Was beim Rechtsklick geschah (VK14): gelesen, während das Kontextmenü aufgeht. Geschlossen wird es danach mit ⎋, wie von
    /// Hand. Ein Abbruch aus der Meldung heraus ließ die Schleife des Menüs stehen: Die Tasten des nächsten Falls kamen nicht
    /// mehr im Feld an (Protokolle vom 20.12.2026). Bleibt die Meldung aus, schließt der Notausgang ein bekanntes Menü.
    @MainActor
    private final class Rechtsklick: NSObject {
        var kam = false
        var feldStand = false
        var fertig = false
        var notausgangGenutzt = false
        var eintraege = ""
        weak var feld: NSTextField?
        weak var menue: NSMenu?
        /// Der Titel in der Planung, gelesen, während das Menü aufgeht.
        var titel: (@MainActor () -> String)?
        var titelBeimAufgehen = ""

        @objc func menueGehtAuf(_ nachricht: Notification) {
            guard !fertig, let offen = nachricht.object as? NSMenu, offen !== NSApp.mainMenu else { return }
            kam = true
            feldStand = feld?.window != nil && feld?.currentEditor() != nil
            titelBeimAufgehen = titel?() ?? ""
            eintraege = offen.items.prefix(2).map(\.title).joined(separator: " · ")
            menue = offen
        }

        func notausgangNutzen() {
            guard !fertig else { return }
            notausgangGenutzt = true
            menue?.cancelTrackingWithoutAnimation()
        }
    }

    /// Alle Textansichten eines Blatts, auch die mehrzeilige Namensliste des Sitzplan-Editors.
    private static func alleTextansichten(_ w: NSWindow) -> [NSTextView] {
        func sammeln(_ ansicht: NSView?) -> [NSTextView] {
            guard let ansicht else { return [] }
            return ((ansicht as? NSTextView).map { [$0] } ?? []) + ansicht.subviews.flatMap { sammeln($0) }
        }
        return sammeln(w.contentView)
    }

    /// Wie ein Fall ausging, der ein Blatt von außen schließt (SP9, LE6a, LE6b): der Zusatz hinter dem Zähler im Protokoll
    /// (K107-01, E2202). `bereit`: Das Feld hat das Schließen überlebt, und das nächste Blatt ist angemeldet. `unberuehrt`:
    /// Entwurf und Verlauf des nächsten Blatts sind, wie sie waren. Grün ist nur der Ausgang ohne Zusatz: Die Fälle
    /// rechnen Grün nicht eigens, sie fragen, ob der Zusatz leer ist (B107-05). Ein nicht hergestellter Fall, in dem
    /// trotzdem etwas geändert ist, sagt beides (B107-04).
    nonisolated static func ausgangVonAussen(bereit: Bool, abgewiesen: Int, unberuehrt: Bool) -> String {
        if !bereit {
            return unberuehrt ? " (nicht hergestellt: so misst der Fall nichts)" : " (nicht hergestellt, und doch geändert)"
        }
        if abgewiesen >= 1 { return unberuehrt ? "" : " (abgewiesen, und doch geändert)" }
        return unberuehrt ? " (nicht hergestellt: keine Übergabe kam an, so misst der Fall nichts)"
            : " (übergeben und nicht abgewiesen)"
    }

    /// Die Rahmen der SwiftUI-Knöpfe: Der eigene Prozess sieht sie nur als Rahmen ohne Rolle und Namen (E143). In
    /// Punkten des Blatts, Ursprung unten links.
    static func knopfrahmen(_ w: NSWindow) -> [NSRect] {
        var liste: [NSRect] = []
        @MainActor func sammeln(_ element: Any, _ tiefe: Int) {
            guard tiefe < 40, let e = element as? NSAccessibilityProtocol else { return }
            let rolle = e.accessibilityRole()
            let r = w.convertFromScreen(e.accessibilityFrame())
            if rolle == nil || rolle == .unknown, r.height >= 18, r.height <= 40, r.width >= 30, r.width < 400,
               !liste.contains(where: { abs($0.midX - r.midX) < 2 && abs($0.midY - r.midY) < 2 }) {
                liste.append(r)
            }
            if let ansicht = e as? NSView { for kind in ansicht.subviews { sammeln(kind, tiefe + 1) } }
            for kind in e.accessibilityChildren() ?? [] where !(kind is NSView) { sammeln(kind, tiefe + 1) }
        }
        if let inhalt = w.contentView { sammeln(inhalt, 0) }
        return liste
    }
    /// Die Rahmen in Reihen, von unten nach oben, je Reihe von links nach rechts.
    static func reihen(_ rahmen: [NSRect]) -> [[NSRect]] {
        var ergebnis: [[NSRect]] = []
        for r in rahmen.sorted(by: { $0.midY < $1.midY }) {
            if let letzte = ergebnis.last, abs(letzte[0].midY - r.midY) <= 4 {
                ergebnis[ergebnis.count - 1].append(r)
            } else {
                ergebnis.append([r])
            }
        }
        return ergebnis.map { $0.sorted { $0.minX < $1.minX } }
    }

    static func laufenUndBeenden(_ speicher: Planungsspeicher, art: String) {
        print("UEBERGANGSTEST (\(art)) — eine Eingabe im Feld, wenn das Blatt bestätigt wird (F105-01) oder eine Handlung sie überginge (F106-01, F106-02)")
        fflush(stdout)
        @MainActor func sag(_ t: String) {
            print("  " + t)
            fflush(stdout)
            // Auch in die Fehlerausgabe, ohne Kennzeichen: Dort meldet SwiftUI seine Warnungen, und so steht dabei, in welchem Fall.
            let fall = t.hasPrefix("✓ ") || t.hasPrefix("✗ ") ? t.dropFirst(2) : t[...]
            FileHandle.standardError.write(Data("Ende des Falls: \(fall.prefix(70))\n".utf8))
        }
        // Die Reißleine wie in den anderen Prüfständen: Kommt der Lauf nicht bis zum Ende, steht ein ✗ im Protokoll.
        let reissleine = Task { @MainActor in
            try? await Task.sleep(for: .seconds(600))
            guard !Task.isCancelled else { return }
            sag("✗ Reißleine nach 600 s")
            await Pruefstaende.abschliessenUndBeenden(speicher)
        }
        Task { @MainActor in
            /// Die eine Uhr des Laufs, für Stellen, an denen kein Signal des Programms meldet, dass Ereignisse und Anzeige durch
            /// sind. Die Hilfsfunktionen, die jeder Fall ruft, kommen ohne sie aus (E2310).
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
                    if art == .leftMouseUp { await Ereignisschlange.durchlauf() }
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
            /// Ein Blatt steht, hat die Tastatur und hat gezeichnet, ohne feste Pause (E2307).
            @MainActor func bereit(_ blatt: @MainActor () -> NSWindow?) async -> NSWindow? {
                _ = await warten(6) { blatt()?.isKeyWindow == true }
                await Ereignisschlange.abgearbeitet(blatt())
                return blatt()
            }
            /// Getippt wie von Hand, Zeichen für Zeichen als Taste (wie in der Lernendenprobe): alles markiert, dann der
            /// neue Text. Ein Feld, das schon bearbeitet wird, behält seinen Editor — ein zweites `makeFirstResponder`
            /// beendete das Umbenennen am Tisch.
            @MainActor func tippen(_ text: String, in w: NSWindow, _ feld: NSTextField) async -> Bool {
                w.makeKeyAndOrderFront(nil)
                await Ereignisschlange.abgearbeitet(w)
                // Setzt das Blatt seine erste Schreibmarke erst jetzt, nimmt das Feld sie danach noch einmal.
                for _ in 0..<3 where feld.currentEditor() == nil {
                    w.makeFirstResponder(feld)
                    await Ereignisschlange.abgearbeitet(w)
                }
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
                    await Ereignisschlange.abgearbeitet(w)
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

            /// Alles schließen, was noch steht — ein Bogen oder Unterblatt zuerst, mit „Verwerfen“, wenn gefragt wird. Am geänderten
            /// Blatt „Lernende“ zuerst ⌘Z, dann fragt es nicht (E995, E2462).
            @MainActor func aufraeumen(_ f: NSWindow) async {
                if speicher.rueckfrage != nil { _ = await Pruefstaende.vonHandAntworten(speicher, false) }
                for _ in 0..<3 {
                    guard let oben = f.attachedSheet else { break }
                    let ziel = oben.attachedSheet ?? oben
                    ziel.makeFirstResponder(nil)
                    await Pruefstaende.lernendeZuruecknehmen(speicher, an: ziel)
                    taste("\u{1b}", code: 53, [], in: ziel)
                    _ = await warten(1.5) { Pruefstaende.alertfenster() != nil || zu(ziel) }
                    if Pruefstaende.alertfenster() != nil {
                        if let frage = speicher.rueckfrage {
                            print("  Auskunft: Aufräumen beantwortet eine Rückfrage per Klick: „\(frage.text.prefix(60))“")
                            fflush(stdout)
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
                // Das nächste Blatt öffnet erst, wenn dieses ganz fort ist: Das Fenster hat die Tastatur wieder, und am Hauptfenster
                // hat SwiftUI auch den Merker des Blatts gelöscht.
                _ = await warten(3) {
                    f.attachedSheet == nil && f.isKeyWindow && (f !== haupt() || (speicher.offenerDialog == nil && speicher.vorhabenDialog == nil))
                }
                await Ereignisschlange.abgearbeitet(f)
            }

            /// Ein Fall: Blatt öffnen, Feld vorbereiten und tippen, auf dem Weg bestätigen, lesen, was gilt.
            @MainActor func fall(_ name: String, _ weg: Weg, in f: NSWindow, blatt: @MainActor () -> NSWindow?,
                                 oeffnen: @MainActor () async -> Void,
                                 feld: @MainActor (NSWindow) async -> NSTextField?, text: @MainActor () -> String,
                                 gilt: @MainActor () -> String, erwartet: @MainActor () -> String,
                                 rueckfrageBestaetigen: Bool = false) async {
                await oeffnen()
                guard let w = await bereit(blatt) else {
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
                guard let w = await bereit(erstesBlatt), let ziel = await feld(w) else {
                    sag("✗ R106-01 \(name): kein Blatt oder kein Feld")
                    await aufraeumen(f)
                    return
                }
                let neu = text(), soll = erwartet(vorher)
                let getippt = await tippen(neu, in: w, ziel)
                let nachTippen = Schreibende.ausstehend.count
                taste("\u{1b}", code: 53, [], in: w)
                let geschlossen = await warten(3) { zu(w) && f.isKeyWindow }
                await Ereignisschlange.abgearbeitet(f)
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
                let vorhabenblatt = await bereit(erstesBlatt)
                let imVorhaben = Schreibende.ausstehend.count, beimOeffnen = gilt()
                guard let v = vorhabenblatt else {
                    sag("✗ R106-01 \(name): kein Vorhaben-Blatt")
                    await aufraeumen(f)
                    return
                }
                let auskunft = await bestaetigen(.klick, v, rueckfrageBestaetigen: true)
                _ = await warten(3) { speicher.planung?.eintraege.contains { $0.titel == "R106-01 \(name)" } == true }
                await Ereignisschlange.abgearbeitet(f)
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
            /// Den Bereich in der Leiste von ⌘K wählen, wie von Hand: 0 „Klassen/Kurse“, 1 „Fachfarben“, 2 „Stundenplan“.
            @MainActor func bereich(_ zeile: Int, in w: NSWindow) async {
                guard let leiste = alle(w.contentView, NSTableView.self).first(where: {
                    $0.identifier?.rawValue == "Seitenleiste" && $0.numberOfRows >= 2 }), leiste.selectedRow != zeile else { return }
                let r = leiste.rect(ofRow: zeile)
                await klicken(leiste.convert(NSPoint(x: r.midX, y: r.midY), to: nil), in: w)
                // Gewählt ist die Zeile, und die Seite dazu steht: „Stundenplan“ meldet sich selbst, „Fachfarben“ zeigt die Messfächer.
                _ = await warten(4) {
                    leiste.selectedRow == zeile && speicher.stundenplanseiteOffen == (zeile == 2)
                        && (zeile != 1 || !felder(w) { $0.stringValue.hasPrefix("messfach") }.isEmpty)
                }
                await Ereignisschlange.abgearbeitet(w)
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
                let blatt = await bereit(erstesBlatt)
                // Erst am offenen Blatt: Verwürfe der Fall davor seinen Wert, gälte der noch beim Öffnen.
                let vorher = gilt()
                guard let w = blatt, let ziel = await feld(w) else {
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
                let geschlossen = await warten(3) { zu(w) && f.isKeyWindow }
                await Ereignisschlange.abgearbeitet(f)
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

            // ── Stundenplan (3.0.0, B12): Beginn und Ende im Kasten, das Unterblatt „Wiederkehrendes Vorhaben“ ──
            if speicher.planung?.stundenplan.stunden.isEmpty == true { speicher.rasterstundeHinzufuegen() }
            @MainActor func stundenzeit(ende: Bool) -> String {
                guard let stunde = speicher.planung?.stundenplan.stunden.first else { return "—" }
                return (ende ? stunde.ende : stunde.beginn).text
            }
            /// Das Feld mit Beginn oder Ende der 1. Stunde. Beide Werte stehen im Kasten nur einmal, solange es eine Stunde gibt.
            @MainActor func stundenfeld(ende: Bool, in w: NSWindow) async -> NSTextField? {
                await bereich(2, in: w)
                let wert = stundenzeit(ende: ende)
                _ = await warten(4) { !felder(w) { $0.stringValue == wert }.isEmpty }
                return felder(w) { $0.stringValue == wert }.first
            }
            for (stelle, weg) in Weg.allCases.enumerated() {
                let neu = "07:4\(stelle + 1)"
                await fall("⌘K · Beginn der 1. Stunde", weg, in: f, blatt: erstesBlatt,
                           oeffnen: { speicher.offenerDialog = .klassen },
                           feld: { await stundenfeld(ende: false, in: $0) }, text: { neu },
                           gilt: { stundenzeit(ende: false) }, erwartet: { neu })
            }
            await escWieFertig("⌘K · Beginn der 1. Stunde", oeffnen: { speicher.offenerDialog = .klassen },
                               feld: { await stundenfeld(ende: false, in: $0) }, text: { "07:50" },
                               erwartet: { _ in "07:50" }, gilt: { stundenzeit(ende: false) })
            await vonAussen("⌘K · Ende der 1. Stunde", beenden: true, oeffnen: { speicher.offenerDialog = .klassen },
                            feld: { await stundenfeld(ende: true, in: $0) }, text: { "08:35" },
                            gilt: { stundenzeit(ende: true) })
            // Der Wechsel des Eintrags der Leiste übernimmt. Eine unlesbare Uhrzeit bleibt beim Wechsel des Felds stehen und ändert
            // nichts, auch nicht beim Schließen; eine lesbare danach gilt.
            for unlesbar in [false, true] {
                let kopf = "⌘K · Beginn der 1. Stunde · \(unlesbar ? "unlesbare Uhrzeit" : "Wechsel der Leiste")"
                let vorher = stundenzeit(ende: false)
                speicher.offenerDialog = .klassen
                guard let w = await bereit(erstesBlatt), let feld = await stundenfeld(ende: false, in: w) else {
                    sag("✗ \(kopf): kein Blatt oder kein Feld")
                    await aufraeumen(f)
                    continue
                }
                let neu = unlesbar ? "25:99" : "07:52"
                let getippt = await tippen(neu, in: w, feld)
                if !unlesbar {
                    await bereich(0, in: w)
                    let fort = felder(w) { $0.stringValue == neu }.isEmpty
                    let gilt = stundenzeit(ende: false)
                    let wieder = await stundenfeld(ende: false, in: w)?.stringValue ?? "kein Feld"
                    sag("\(getippt && fort && gilt == neu && wieder == neu ? "✓" : "✗") \(kopf): vorher „\(vorher)“, getippt „\(neu)“"
                        + "\(getippt ? "" : " (nicht im Feld)"), auf „Klassen/Kurse“\(fort ? "" : " (der Eintrag wechselte nicht)") "
                        + "„\(gilt)“, zurück im Feld „\(wieder)“")
                    await aufraeumen(f)
                    continue
                }
                taste("\t", code: 48, [], in: w)
                await Ereignisschlange.abgearbeitet(w)
                let bleibt = feld.stringValue, gilt = stundenzeit(ende: false)
                taste("\u{1b}", code: 53, [], in: w)
                let geschlossen = await warten(3) { zu(w) }
                await Ereignisschlange.abgearbeitet(f)
                let danach = stundenzeit(ende: false)
                sag("\(getippt && bleibt == neu && gilt == vorher && geschlossen && danach == vorher ? "✓" : "✗") \(kopf): getippt "
                    + "„\(neu)“\(getippt ? "" : " (nicht im Feld)"), nach dem Wechsel des Felds steht dort „\(bleibt)“, es gilt "
                    + "„\(gilt)“, nach ⎋ „\(danach)“, erwartet „\(vorher)“\(geschlossen ? "" : ", das Blatt steht noch")")
                await aufraeumen(f)
            }
            speicher.offenerDialog = .klassen
            if let w = await bereit(erstesBlatt), let feld = await stundenfeld(ende: false, in: w) {
                let vorher = stundenzeit(ende: false)
                let unlesbar = await tippen("25:99", in: w, feld)
                taste("\t", code: 48, [], in: w)
                await Ereignisschlange.abgearbeitet(w)
                let dazwischen = stundenzeit(ende: false)
                let lesbar = await tippen("07:53", in: w, feld)
                taste("\t", code: 48, [], in: w)
                _ = await warten(2) { stundenzeit(ende: false) == "07:53" }
                await Ereignisschlange.abgearbeitet(w)
                let danach = stundenzeit(ende: false), imFeld = feld.stringValue
                sag("\(unlesbar && dazwischen == vorher && lesbar && danach == "07:53" && imFeld == "07:53" ? "✓" : "✗") "
                    + "⌘K · Beginn der 1. Stunde · lesbare nach unlesbarer Uhrzeit: nach „25:99“ gilt „\(dazwischen)“, erwartet „\(vorher)“, "
                    + "nach „07:53“ gilt „\(danach)“, im Feld „\(imFeld)“\(unlesbar && lesbar ? "" : " (nicht im Feld)") (R-H1-06)")
            } else {
                sag("✗ ⌘K · Beginn der 1. Stunde · lesbare nach unlesbarer Uhrzeit: kein Blatt oder kein Feld")
            }
            await aufraeumen(f)
            // „Erste A-Woche“ (3.0.0, B12): auf jedem Weg gilt der Montag der getippten Woche, auch beim Wechsel der Leiste.
            speicher.wechselregelWaehlen(.fortlaufend)
            @MainActor func ersteAWoche() -> Tag? {
                if case .fortlaufend(let woche) = speicher.planung?.stundenplan.wechsel { woche } else { nil }
            }
            @MainActor func ersteAWocheFeld(_ w: NSWindow) async -> NSTextField? {
                await bereich(2, in: w)
                guard let woche = ersteAWoche() else { return nil }
                _ = await warten(4) { datumsfeld(w, woche) != nil }
                return datumsfeld(w, woche)
            }
            for weg in Weg.allCases {
                guard let alt = ersteAWoche() else {
                    sag("✗ ⌘K · Erste A-Woche · \(weg.rawValue): keine erste A-Woche")
                    break
                }
                // Getippt wird der Mittwoch der nächsten Woche.
                await fall("⌘K · Erste A-Woche", weg, in: f, blatt: erstesBlatt, oeffnen: { speicher.offenerDialog = .klassen },
                           feld: { await ersteAWocheFeld($0) }, text: { alt.plus(tage: 9).deutsch },
                           gilt: { ersteAWoche()?.deutsch ?? "—" }, erwartet: { alt.plus(tage: 7).deutsch })
            }
            if let alt = ersteAWoche() {
                await escWieFertig("⌘K · Erste A-Woche", oeffnen: { speicher.offenerDialog = .klassen },
                                   feld: { await ersteAWocheFeld($0) }, text: { alt.plus(tage: 9).deutsch },
                                   erwartet: { _ in alt.plus(tage: 7).deutsch }, gilt: { ersteAWoche()?.deutsch ?? "—" })
            }
            if let alt = ersteAWoche() {
                await vonAussen("⌘K · Erste A-Woche", beenden: true, oeffnen: { speicher.offenerDialog = .klassen },
                                feld: { await ersteAWocheFeld($0) }, text: { alt.plus(tage: 7).deutsch },
                                gilt: { ersteAWoche()?.deutsch ?? "—" })
            }
            speicher.offenerDialog = .klassen
            if let alt = ersteAWoche(), let w = await bereit(erstesBlatt), let feld = await ersteAWocheFeld(w) {
                let neu = alt.plus(tage: 7).deutsch
                let getippt = await tippen(neu, in: w, feld)
                await bereich(0, in: w)
                let fort = felder(w) { $0.stringValue == neu }.isEmpty
                let gilt = ersteAWoche()?.deutsch ?? "—"
                let wieder = await ersteAWocheFeld(w)?.stringValue ?? "kein Feld"
                sag("\(getippt && fort && gilt == neu && wieder == neu ? "✓" : "✗") ⌘K · Erste A-Woche · Wechsel der Leiste: getippt „\(neu)“"
                    + "\(getippt ? "" : " (nicht im Feld)"), auf „Klassen/Kurse“\(fort ? "" : " (der Eintrag wechselte nicht)") gilt "
                    + "„\(gilt)“, zurück im Feld „\(wieder)“")
            } else {
                sag("✗ ⌘K · Erste A-Woche · Wechsel der Leiste: kein Blatt oder kein Feld")
            }
            await aufraeumen(f)
            /// Getippt im Unterblatt an ⌘K: ⎋ verwirft ohne Frage; ⌘Q fragt am Bogen, „Weiter bearbeiten“ lässt ihn stehen, „Verwerfen“
            /// beendet.
            @MainActor func bogenVerwerfen(_ name: String, oeffnen: @MainActor () async -> Void,
                                           feld: @MainActor (NSWindow) async -> NSTextField?, text: @MainActor () -> String,
                                           gilt: @MainActor () -> String) async {
                for beenden in [false, true] {
                    let kopf = "\(name) · \(beenden ? "Beenden" : "⎋")"
                    let vorher = gilt()
                    await oeffnen()
                    guard let w = await bereit(unterblatt), let ziel = await feld(w) else {
                        sag("✗ \(kopf): kein Unterblatt oder kein Feld")
                        await aufraeumen(f)
                        continue
                    }
                    let neu = text()
                    let getippt = await tippen(neu, in: w, ziel)
                    if !beenden {
                        let imBogen = Schreibende.offen(in: w)
                        taste("\u{1b}", code: 53, [], in: w)
                        let geschlossen = await warten(3) { zu(w) }
                        await Ereignisschlange.abgearbeitet(erstesBlatt())
                        // Zählte die Eingabe des Bogens weiter, gälte ⌘Z auf der Seite „Stundenplan“ dem Feld (R-BU5N-01).
                        let offen = Schreibende.offen(in: erstesBlatt())
                        let gruen = getippt && geschlossen && speicher.rueckfrage == nil && gilt() == vorher
                            && erstesBlatt() != nil && !offen
                        sag("\(gruen ? "✓" : "✗") \(kopf): getippt „\(neu)“\(getippt ? "" : " (nicht im Feld)"), danach "
                            + "„\(gilt())“, erwartet „\(vorher)“; das Unterblatt \(geschlossen ? "ist zu" : "steht noch"), "
                            + "⌘K \(erstesBlatt() == nil ? "ist zu" : "steht"), Frage \(speicher.rueckfrage?.text ?? "keine"), "
                            + "offen im Bogen \(imBogen), danach auf der Seite \(offen)")
                        await aufraeumen(f)
                        continue
                    }
                    let wirklich = speicher.appBeenden
                    var gegangen = false
                    speicher.appBeenden = { gegangen = true }
                    _ = menuepunkt("q", in: NSApp.mainMenu?.items.first?.submenu)
                    _ = await warten(4) { Pruefstaende.alertfenster() != nil }
                    let frage = speicher.rueckfrage?.text ?? "keine"
                    let fehlt = await Pruefstaende.vonHandAntworten(speicher, false)
                    _ = await warten(4) { Pruefstaende.alertfenster() == nil }
                    await Ereignisschlange.abgearbeitet(unterblatt())
                    let steht = unterblatt() != nil && !gegangen
                    _ = menuepunkt("q", in: NSApp.mainMenu?.items.first?.submenu)
                    _ = await warten(4) { Pruefstaende.alertfenster() != nil }
                    let fehltAuch = await Pruefstaende.vonHandAntworten(speicher, true)
                    let beendet = await warten(6) { gegangen }
                    speicher.appBeenden = wirklich
                    let gruen = getippt && frage == "Den offenen Bogen verwerfen?" && fehlt == nil && steht && fehltAuch == nil
                        && beendet && gilt() == vorher
                    sag("\(gruen ? "✓" : "✗") \(kopf): getippt „\(neu)“\(getippt ? "" : " (nicht im Feld)"), Frage „\(frage)“"
                        + "\((fehlt ?? fehltAuch).map { ", Knopf fehlt: " + $0 } ?? ""), nach „Weiter bearbeiten“ "
                        + "\(steht ? "steht der Bogen" : "ist der Bogen fort"), nach „Verwerfen“ "
                        + "\(beendet ? "beendet" : "nicht beendet"), danach „\(gilt())“, erwartet „\(vorher)“")
                    await aufraeumen(f)
                }
            }
            // Das Unterblatt für eine freie Zeit: Seine Felder gelten erst mit „Übernehmen“.
            if let klasse = speicher.planung?.klassen.first?.id {
                if let leer = speicher.unterrichtsstundeEintragen(klasse: klasse, tag: .freitag, lage: .ohneUhrzeit) {
                    var frei = leer
                    frei.lage = .zeit(beginn: Uhrzeit(minuten: 14 * 60 + 10), ende: Uhrzeit(minuten: 15 * 60 + 40))
                    speicher.unterrichtsstundeAendern(leer, zu: frei)
                }
                @MainActor func freieZeit() -> Stundenplan.Eintrag? {
                    speicher.planung?.stundenplan.plaene.first?.eintraege.last { $0.klasseId == klasse && $0.tag == .freitag && $0.hatZeit }
                }
                @MainActor func freierBeginn() -> String {
                    guard let frei = freieZeit(), let zeit = speicher.planung?.stundenplan.zeiten(frei) else { return "—" }
                    return zeit.beginn.text
                }
                @MainActor func bogenOeffnen() async {
                    speicher.offenerDialog = .klassen
                    _ = await bereit(erstesBlatt)
                    speicher.unterrichtsstundeFuer = freieZeit().map { Unterrichtsstundenwahl(eintrag: $0, plan: 0) }
                }
                @MainActor func beginnfeld(_ w: NSWindow) async -> NSTextField? {
                    let wert = freierBeginn()
                    _ = await warten(4) { !felder(w) { $0.stringValue == wert }.isEmpty }
                    return felder(w) { $0.stringValue == wert }.first
                }
                for (stelle, weg) in Weg.allCases.enumerated() {
                    let neu = "14:1\(stelle + 1)"
                    await fall("„Wiederkehrendes Vorhaben“ · Beginn", weg, in: f, blatt: unterblatt, oeffnen: { await bogenOeffnen() },
                               feld: { await beginnfeld($0) }, text: { neu }, gilt: { freierBeginn() }, erwartet: { neu })
                }
                await bogenVerwerfen("„Wiederkehrendes Vorhaben“ · Beginn", oeffnen: { await bogenOeffnen() },
                                     feld: { await beginnfeld($0) }, text: { "14:30" }, gilt: { freierBeginn() })
            } else {
                sag("✗ „Wiederkehrendes Vorhaben“: keine Klasse in der Planung")
            }
            // Das Unterblatt „Neuer Plan“ (B10, B12): „Anlegen“ und ⏎ nehmen den getippten Tag, ⎋ verwirft ihn, ⌘Q fragt.
            @MainActor func planOeffnen() async {
                speicher.offenerDialog = .klassen
                _ = await bereit(erstesBlatt)
                speicher.neuenPlanOeffnen()
            }
            @MainActor func giltAbFeld(_ w: NSWindow) async -> NSTextField? {
                guard let vorschlag = speicher.neuerPlan?.ab else { return nil }
                _ = await warten(4) { datumsfeld(w, vorschlag) != nil }
                return datumsfeld(w, vorschlag)
            }
            @MainActor func plantage() -> String {
                speicher.planung?.stundenplan.plaene.map { $0.ab?.deutsch ?? "Beginn" }.joined(separator: ", ") ?? "—"
            }
            @MainActor func einPlan() {
                while let zahl = speicher.planung?.stundenplan.plaene.count, zahl > 1 { speicher.planLoeschen(zahl - 1) }
            }
            let ohneZweiten = plantage()
            for weg in Weg.allCases {
                // Getippt wird der Mittwoch nach dem vorgeschlagenen Montag.
                var neu = "—"
                await fall("„Neuer Plan“ · Gilt ab", weg, in: f, blatt: unterblatt, oeffnen: { await planOeffnen() },
                           feld: { await giltAbFeld($0) },
                           text: {
                               neu = speicher.neuerPlan?.ab.plus(tage: 2).deutsch ?? "—"
                               return neu
                           }, gilt: { plantage() }, erwartet: { ohneZweiten + ", " + neu })
                einPlan()
            }
            // Unlesbares und ein vergebener Tag legen nichts an, das Getippte bleibt stehen. Danach genügt ein Klick (R-BU5-01, R-BU5-02).
            await planOeffnen()
            if let vergeben = speicher.planung?.start.montagDerWoche.deutsch, let neu = speicher.neuerPlan?.ab.plus(tage: 2).deutsch,
               let w = await bereit(unterblatt), let ziel = await giltAbFeld(w) {
                var folge: [String] = []
                for text in ["1.2.", vergeben, neu] {
                    let getippt = await tippen(text, in: w, ziel)
                    _ = await bestaetigen(.klick, w, rueckfrageBestaetigen: false)
                    folge.append((getippt ? "" : "nicht im Feld, ") + (zu(w) ? "zu" : "steht mit „\(ziel.stringValue)“") + ", " + plantage())
                }
                let soll = ["steht mit „1.2.“, " + ohneZweiten, "steht mit „\(vergeben)“, " + ohneZweiten, "zu, " + ohneZweiten + ", " + neu]
                sag("\(folge == soll ? "✓" : "✗") „Neuer Plan“ · Gilt ab · unlesbar, vergeben, berichtigt, je ein Klick auf „Anlegen“: "
                    + folge.joined(separator: " → ") + (folge == soll ? "" : ", erwartet " + soll.joined(separator: " → ")) + " (R-BU5-01)")
            } else {
                sag("✗ „Neuer Plan“ · Gilt ab · unlesbar: kein Unterblatt oder kein Feld")
            }
            await aufraeumen(f)
            einPlan()
            await bogenVerwerfen("„Neuer Plan“ · Gilt ab", oeffnen: { await planOeffnen() }, feld: { await giltAbFeld($0) },
                                 text: { speicher.neuerPlan?.ab.plus(tage: 2).deutsch ?? "—" }, gilt: { plantage() })
            await bogenVerwerfen("„Neuer Plan“ · Gilt ab, unlesbar", oeffnen: { await planOeffnen() }, feld: { await giltAbFeld($0) },
                                 text: { "1.2." }, gilt: { plantage() })
            // Die Fälle danach rechnen mit einem Plan.
            einPlan()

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

            // ── R108-05 (Messung in 2.9.12): Umbenennen, ⎋, ⌘Z, dann Beenden ohne ein Blatt dazwischen ──
            // Seit 2.9.12 schließt jedes Beenden zuerst ab, auch ohne offenes Blatt. Ein Eintrag, der nach ⎋ noch im Verzeichnis
            // steht, käme dann zum Zug. Grün heißt: Nach ⌘Z gilt der alte Name auch beim Beenden.
            @MainActor func nachWiderrufBeenden(_ name: String, oeffnen: @MainActor () -> Void,
                                                feld: @MainActor (NSWindow) async -> NSTextField?, text: @MainActor () -> String,
                                                gilt: @MainActor () -> String) async {
                let vorher = gilt()
                oeffnen()
                _ = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                guard let w = erstesBlatt(), let ziel = await feld(w) else {
                    sag("✗ R108-05 \(name): kein Blatt oder kein Feld")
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
                let vorgemerkt = Schreibende.ausstehend.count
                let wirklich = speicher.appBeenden
                var gegangen = false
                speicher.appBeenden = { gegangen = true }
                let ausgeloest = menuepunkt("q", in: NSApp.mainMenu?.items.first?.submenu)
                let ging = await warten(5) { gegangen }
                let beimGehen = gilt()
                speicher.appBeenden = wirklich
                await pause(500)
                let gruen = getippt && geschlossen && nachEsc != vorher && nachWiderruf == vorher && ausgeloest && ging
                    && beimGehen == vorher
                sag("\(gruen ? "✓" : "✗") R108-05 \(name): vorher „\(vorher)“, getippt „\(neu)“"
                    + "\(getippt ? "" : " (nicht im Feld)"), nach ⎋ „\(nachEsc)“, nach \(griffe) × ⌘Z „\(nachWiderruf)“, "
                    + "vorgemerkt vor dem Beenden \(vorgemerkt), beim Beenden „\(ging ? beimGehen : "Beenden kam nicht")“"
                    + "\(geschlossen ? "" : ", das Blatt blieb bei ⎋ stehen")")
                // Zurück auf den Stand von vorher: Die folgenden Fälle suchen ihre Felder am Inhalt.
                var zurueck = 0
                while gilt() != vorher, zurueck < 3 {
                    let gegriffen = NSApp.mainMenu?.items.contains { menuepunkt("z", in: $0.submenu) } == true
                    zurueck += 1
                    await pause(500)
                    if !gegriffen { break }
                }
                await aufraeumen(f)
            }
            let r5 = Merker()
            await nachWiderrufBeenden("⌘K · Fachname", oeffnen: { speicher.offenerDialog = .klassen },
                                      feld: { w in
                                          await bereich(1, in: w)
                                          let feld = felder(w) { $0.stringValue.hasPrefix("messfach") }.first
                                          r5.neu = (feld?.stringValue ?? "") + "r"
                                          return feld
                                      },
                                      text: { r5.neu }, gilt: { faecher() })
            if let z = speicher.planung?.ferien.first {
                await nachWiderrufBeenden("Ferien · Bezeichnung", oeffnen: { speicher.offenerDialog = .ferien },
                                          feld: { w in felder(w) { $0.stringValue == z.name }.first }, text: { "Messferien R" },
                                          gilt: { speicher.planung?.ferien.first { $0.id == z.id }?.name ?? "—" })
            }

            // ── F106-01, F106-02 (seit 2.9.11; E2189): eine Handlung ohne Maus, während getippt ist ──
            @MainActor func rahmentext(_ reihen: [[NSRect]]) -> String {
                reihen.map { reihe in
                    "y \(Int(reihe[0].midY)): " + reihe.map { "\(Int($0.minX))–\(Int($0.maxX))" }.joined(separator: ", ")
                }.joined(separator: "; ")
            }
            /// Ein Druck ohne Maus: als Klick nachgestellt, während `Schreibende` schweigt (wie in `bestaetigen`).
            @MainActor func ohneMausDruecken(_ punkt: NSPoint, in w: NSWindow) async {
                let beobachter = Schreibende.gesperrt
                Schreibende.gesperrt = { true }
                await klicken(punkt, in: w)
                await pause(300)
                Schreibende.gesperrt = beobachter
            }
            /// Ein Umschalter des Blatts und die Mitte seines Segments `titel` (Breiten nach den Beschriftungen).
            @MainActor func segment(_ w: NSWindow, zahl: Int, erstes: String, titel: String) -> (NSSegmentedControl, Int, NSPoint)? {
                guard let schalter = alle(w.contentView, NSSegmentedControl.self).first(where: {
                    $0.segmentCount == zahl && $0.label(forSegment: 0) == erstes && !$0.isHiddenOrHasHiddenAncestor }),
                      let stelle = (0..<zahl).first(where: { schalter.label(forSegment: $0) == titel }) else { return nil }
                let schrift = schalter.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
                let texte = (0..<zahl).map {
                    ((schalter.label(forSegment: $0) ?? "") as NSString).size(withAttributes: [.font: schrift]).width
                }
                let rand = max(0, (schalter.bounds.width - texte.reduce(0, +)) / CGFloat(zahl))
                let x = texte.prefix(stelle).reduce(0) { $0 + $1 + rand } + (texte[stelle] + rand) / 2
                return (schalter, stelle, schalter.convert(NSPoint(x: schalter.bounds.minX + x, y: schalter.bounds.midY), to: nil))
            }

            /// Der Menüpunkt mit ⌘P oder ⇧⌘P, in der Menüleiste ausgelöst: der Menübefehl samt der Weiche in `Befehle`
            /// (R107-03). Nur mit offenem Sitzplan-Editor, sonst druckte der Befehl die Planung.
            @MainActor func druckmenue(umschalt: Bool) -> Bool {
                @MainActor func ausloesen(_ menue: NSMenu?) -> Bool {
                    guard let menue else { return false }
                    menue.update()
                    for (stelle, punkt) in menue.items.enumerated() {
                        let maske = punkt.keyEquivalentModifierMask
                        if punkt.keyEquivalent.lowercased() == "p", maske.contains(.command), !maske.contains(.option),
                           (maske.contains(.shift) || punkt.keyEquivalent == "P") == umschalt, punkt.isEnabled {
                            menue.performActionForItem(at: stelle)
                            return true
                        }
                        if ausloesen(punkt.submenu) { return true }
                    }
                    return false
                }
                guard speicher.offenerDialog == .sitzplan else { return false }
                return ausloesen(NSApp.mainMenu)
            }
            /// Ein Knopf rechts in der Knopfreihe über der Fläche, ohne Maus gedrückt. `vonRechts` zählt ab 0: zuletzt steht
            /// „Drucken …“, davor „Als PDF sichern …“. Die Reihe ist die oberste, die rechts zwei Knöpfe trägt: Ohne
            /// Verschlüsselung steht darüber der Hinweis mit nur einem, „Verschlüsselung einrichten …“ (RR107-01).
            @MainActor func kopfknopfDruecken(_ w: NSWindow, vonRechts stelle: Int) async -> Bool {
                let breite = w.contentView?.frame.width ?? 0
                let rechts = reihen(knopfrahmen(w)).map { $0.filter { $0.midX > breite / 2 } }.last { $0.count >= 2 } ?? []
                guard rechts.count > stelle else { return false }
                let knopf = rechts[rechts.count - 1 - stelle]
                await ohneMausDruecken(NSPoint(x: knopf.midX, y: knopf.midY), in: w)
                return true
            }

            // ── Sitzplan-Editor: ein Name am Tisch, noch im Feld (F106-01) ──
            if let klasse = speicher.planung?.klassen.first {
                _ = speicher.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Ada", "Alan", "Grace"]))
                /// Den Editor öffnen und am ersten Tisch tippen, ohne das Feld zu verlassen.
                @MainActor func amTischTippen(_ name: String) async -> (NSWindow, Sitzplanansicht)? {
                    speicher.sitzplanOeffnen(klasse: klasse.id)
                    _ = await warten(6) { erstesBlatt() != nil }
                    await pause(800)
                    guard let w = erstesBlatt(), await warten(3, { alle(w.contentView, Sitzplanansicht.self).first != nil }),
                          let flaeche = alle(w.contentView, Sitzplanansicht.self).first,
                          let tisch = flaeche.plan.tische.first else { return nil }
                    flaeche.umbenennenBeginnen(tisch.id)
                    await pause(300)
                    guard let feld = (w.firstResponder as? NSTextView)?.delegate as? NSTextField,
                          await tippen(name, in: w, feld) else { return nil }
                    return (w, flaeche)
                }
                @MainActor func ausgabefall(_ kurz: String, _ was: String,
                                            ausloesen: @MainActor (NSWindow) async -> Bool) async {
                    let neu = "Tisch \(kurz)"
                    var ausgegeben: [String] = []
                    Sitzplandruck.ausgabeprobe = { plan in ausgegeben.append(plan.tische.first?.name ?? "—") }
                    if let (w, _) = await amTischTippen(neu) {
                        let ausgeloest = await ausloesen(w)
                        _ = await warten(2) { !ausgegeben.isEmpty }
                        await pause(300)
                        let text = ausgegeben.isEmpty ? "nichts" : "„" + ausgegeben.joined(separator: "“, „") + "“"
                        sag("\(ausgegeben == [neu] ? "✓" : "✗") \(kurz) Sitzplan · \(was) mit getipptem Namen: ausgegeben würde "
                            + "der Plan mit dem ersten Tisch \(text)\(ausgegeben == [neu] ? "" : ", erwartet „\(neu)“")"
                            + "\(ausgeloest ? "" : " (nicht ausgelöst: Menüpunkt oder Knopf nicht gefunden)")")
                    } else {
                        sag("✗ \(kurz) Sitzplan · \(was): kein Blatt oder kein Feld am Tisch")
                    }
                    Sitzplandruck.ausgabeprobe = nil
                    if let w = erstesBlatt(), (w.firstResponder as? NSTextView)?.isFieldEditor == true {
                        taste("\u{1b}", code: 53, [], in: w)
                        await pause(300)
                    }
                    await aufraeumen(f)
                }
                await ausgabefall("SP1", "⌘P") { taste("p", code: 35, [.command], in: $0); return true }
                await ausgabefall("SP2", "⇧⌘P") { taste("p", code: 35, [.command, .shift], in: $0); return true }
                // Die Menübefehle in der Menüleiste selbst, mit der Weiche in `Befehle` (R107-03).
                await ausgabefall("SP3a", "Menü „Drucken …“") { _ in druckmenue(umschalt: false) }
                await ausgabefall("SP3b", "Menü „Als PDF sichern …“") { _ in druckmenue(umschalt: true) }
                // Die Knöpfe des Editors ohne Maus (R107-03). Die Taste oben nimmt der Knopf oder der Menübefehl, das weist
                // ihr Fall nicht aus. Diese beiden treffen den Knopf.
                await ausgabefall("SP7a", "Knopf „Drucken …“ ohne Maus") { await kopfknopfDruecken($0, vonRechts: 0) }
                await ausgabefall("SP7b", "Knopf „Als PDF sichern …“ ohne Maus") { await kopfknopfDruecken($0, vonRechts: 1) }

                // „Abbrechen“ ohne Maus: Der getippte Name ist die einzige Änderung. Das Blatt muss fragen.
                if let (w, _) = await amTischTippen("Tisch SP4") {
                    let zeilen = reihen(knopfrahmen(w))
                    let fuss = (zeilen.first ?? []).filter { $0.midY < 60 }
                    if fuss.count >= 2 {
                        let knopf = fuss[fuss.count - 2]
                        await ohneMausDruecken(NSPoint(x: knopf.midX, y: knopf.midY), in: w)
                        let gefragt = await warten(2) { Pruefstaende.alertfenster() != nil }
                        let steht = !zu(w)
                        // Nur die Frage des Editors zählt: Sie trägt „Weiter bearbeiten“ und ist keine Rückfrage des Speichers
                        // wie die von „Sitzplan entfernen“, den ein Griff daneben träfe (R107-01).
                        let eigene = gefragt && speicher.rueckfrage == nil
                        var weiter = false
                        if eigene { weiter = await Pruefstaende.eigenesAlertDruecken("Weiter bearbeiten") { true } == true }
                        let gruen = eigene && steht && weiter
                        sag("\(gruen ? "✓" : "✗") SP4 Sitzplan · „Abbrechen“ ohne Maus mit getipptem Namen: gefragt "
                            + "\(gefragt ? "ja" : "nein"), mit „Weiter bearbeiten“ \(weiter ? "ja" : "nein"), das Blatt "
                            + "\(steht ? "steht" : "ist zu")\(gruen ? "" : ", erwartet die Frage nach dem Verwerfen")")
                        await pause(500)
                    } else {
                        sag("✗ SP4 Sitzplan · „Abbrechen“ ohne Maus: Knöpfe im Fuß nicht gefunden (\(rahmentext(zeilen)))")
                    }
                } else {
                    sag("✗ SP4 Sitzplan · „Abbrechen“ ohne Maus: kein Blatt oder kein Feld am Tisch")
                }
                await aufraeumen(f)

                // Wache: ⎋ im Feld bricht nur das Umbenennen ab, wie in 2.9.10. Das Blatt bleibt, nichts fragt.
                if let (w, flaeche) = await amTischTippen("Tisch SP5") {
                    taste("\u{1b}", code: 53, [], in: w)
                    await pause(800)
                    let steht = !zu(w), gefragt = Pruefstaende.alertfenster() != nil
                    let name = flaeche.plan.tische.first?.name ?? "—"
                    let imFeld = (w.firstResponder as? NSTextView)?.isFieldEditor == true
                    let gruen = steht && !gefragt && name == "Ada" && !imFeld
                    sag("\(gruen ? "✓" : "✗") SP5 Sitzplan · ⎋ im Feld (Wache, wie 2.9.10): das Blatt \(steht ? "steht" : "ist zu"), "
                        + "gefragt \(gefragt ? "ja" : "nein"), der Name am Tisch „\(name)“, die Schreibmarke "
                        + "\(imFeld ? "noch im Feld" : "nicht mehr im Feld")")
                } else {
                    sag("✗ SP5 Sitzplan · ⎋ im Feld: kein Blatt oder kein Feld am Tisch")
                }
                await aufraeumen(f)

                // „Namen neu eingeben …“ ohne Maus: Die Liste muss den getippten Namen tragen.
                if let (w, _) = await amTischTippen("Tisch SP6") {
                    let zeilen = reihen(knopfrahmen(w))
                    let breite = w.contentView?.frame.width ?? 0
                    if let knopf = (zeilen.last ?? []).filter({ $0.midX < breite / 2 }).max(by: { $0.width < $1.width }) {
                        await ohneMausDruecken(NSPoint(x: knopf.midX, y: knopf.midY), in: w)
                        let gefragt = await warten(2) { Pruefstaende.alertfenster() != nil }
                        if gefragt { _ = await Pruefstaende.eigenesAlertDruecken("Neu eingeben") { true } }
                        @MainActor func liste() -> String? {
                            Eingabemessung.alleTextansichten(w).first { !$0.isFieldEditor && $0.string.contains("Alan") }?.string
                        }
                        _ = await warten(3) { liste() != nil }
                        let text = liste()?.replacingOccurrences(of: "\n", with: ", ") ?? "keine Liste"
                        let gruen = gefragt && liste()?.contains("Tisch SP6") == true
                        sag("\(gruen ? "✓" : "✗") SP6 Sitzplan · „Namen neu eingeben …“ ohne Maus mit getipptem Namen: gefragt "
                            + "\(gefragt ? "ja" : "nein"), die Liste „\(text)“\(gruen ? "" : ", erwartet mit „Tisch SP6“")"
                            + "\(gefragt ? "" : " (Rahmen: \(rahmentext(zeilen)))")")
                    } else {
                        sag("✗ SP6 Sitzplan · „Namen neu eingeben …“: Knopf nicht gefunden (\(rahmentext(zeilen)))")
                    }
                } else {
                    sag("✗ SP6 Sitzplan · „Namen neu eingeben …“: kein Blatt oder kein Feld am Tisch")
                }
                await aufraeumen(f)

                // „Sitzplan entfernen“ ohne Maus, bestätigt (R107-04): Das Feld am Tisch darf den Editor nicht überleben. Sonst
                // übergäbe es später in den Entwurf des nächsten Editors, und den druckt der Menübefehl.
                let vorDemOeffnen = Schreibende.ausstehend.count
                if let (w, _) = await amTischTippen("Tisch SP8") {
                    let mitFeld = Schreibende.ausstehend.count
                    let zeilen = reihen(knopfrahmen(w))
                    let breite = w.contentView?.frame.width ?? 0
                    let fuss = (zeilen.first ?? []).filter { $0.midY < 60 }
                    if fuss.count >= 3, let knopf = fuss.first, knopf.midX < breite / 2 {
                        await ohneMausDruecken(NSPoint(x: knopf.midX, y: knopf.midY), in: w)
                        let gefragt = await warten(2) { speicher.rueckfrage != nil }
                        if gefragt { _ = await Pruefstaende.vonHandAntworten(speicher, true) }
                        let geschlossen = await warten(4) { zu(w) }
                        await pause(1500)
                        let danach = Schreibende.ausstehend.count
                        // Der nächste Editor: Was noch vorgemerkt ist, übergibt jetzt. Sein Entwurf muss seiner bleiben.
                        var entwurf = "kein Editor"
                        if geschlossen {
                            _ = speicher.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Ada", "Alan", "Grace"]))
                            speicher.sitzplanOeffnen(klasse: klasse.id)
                            _ = await warten(6) { erstesBlatt() != nil }
                            await pause(1200)
                            Schreibende.abschliessen()
                            await pause(300)
                            entwurf = speicher.sitzplanEntwurf?.tische.first?.name ?? "—"
                        }
                        // Ohne vorgemerktes Feld mäße der Fall nichts (RR107-02).
                        let gruen = gefragt && geschlossen && mitFeld == vorDemOeffnen + 1 && danach == vorDemOeffnen
                            && entwurf == "Ada"
                        sag("\(gruen ? "✓" : "✗") SP8 Sitzplan · „Sitzplan entfernen“ ohne Maus mit getipptem Namen: gefragt "
                            + "\(gefragt ? "ja" : "nein"), das Blatt \(geschlossen ? "ist zu" : "steht"), vorgemerkt vor dem Öffnen "
                            + "\(vorDemOeffnen), mit getipptem Namen \(mitFeld), nach dem Schließen \(danach), der Entwurf des "
                            + "nächsten Editors beginnt mit „\(entwurf)“\(gruen ? "" : ", erwartet ein Feld mit dem Namen, danach keines und „Ada“")")
                    } else {
                        sag("✗ SP8 Sitzplan · „Sitzplan entfernen“ ohne Maus: Knopf im Fuß nicht gefunden (\(rahmentext(zeilen)))")
                    }
                } else {
                    sag("✗ SP8 Sitzplan · „Sitzplan entfernen“ ohne Maus: kein Blatt oder kein Feld am Tisch")
                }
                await aufraeumen(f)

                // Der Editor schließt von außen, während am Tisch getippt ist (H2, E2199): Der Speicher schließt alle
                // Blätter, ohne dass ein Weg des Editors vorher übernimmt. Das Feld überlebt ihn. Übergibt es später, darf
                // es weder den Entwurf noch den Verlauf des nächsten Editors ändern.
                let vorSP9 = Schreibende.ausstehend.count
                if let (w, flaeche) = await amTischTippen("Tisch SP9") {
                    let mitFeld = Schreibende.ausstehend.count
                    let abgewiesenVor = speicher.abgewieseneUebergaben
                    speicher.alleDialogeSchliessen()
                    let geschlossen = await warten(4) { zu(w) }
                    await pause(1500)
                    let ueberlebt = Schreibende.ausstehend.count
                    var entwurf = "kein Editor"
                    var schritte = -1
                    var angemeldet = false
                    var nachAbschluss = -1
                    var abgewiesen = 0
                    if geschlossen {
                        speicher.sitzplanOeffnen(klasse: klasse.id)
                        _ = await warten(6) { erstesBlatt() != nil && speicher.sitzplanblattOffen }
                        await pause(1200)
                        angemeldet = speicher.offenerDialog == .sitzplan && speicher.sitzplanblattOffen
                        // Die alte Fläche lebt bis hierher, wann immer SwiftUI sie abbaute (N107-01): Die Vormerkung hält
                        // sie nur schwach, und ohne sie liefe der Abschluss ins Leere, ehe die Kennung gefragt ist.
                        withExtendedLifetime(flaeche) { Schreibende.abschliessen() }
                        // Das Feld trägt sich aus, sobald es übergibt: Daran zeigt sich, dass der Abschluss es erreicht hat.
                        nachAbschluss = Schreibende.ausstehend.count
                        await pause(300)
                        abgewiesen = speicher.abgewieseneUebergaben - abgewiesenVor
                        entwurf = speicher.sitzplanEntwurf?.tische.first?.name ?? "—"
                        schritte = speicher.sitzplanverlauf.zurueck.count
                    }
                    // Ohne ein Feld, das den Editor überlebt und dann übergibt, und ohne einen angemeldeten nächsten Editor mäße
                    // der Fall nichts. Dass die Übergabe ankam und die Kennung sie abwies, zeigt der Zähler (M107-01, E2201).
                    // Was sonst geschah, nennt der Zusatz hinter dem Zähler (K107-01, E2202).
                    // Vorher darf nichts vorgemerkt sein (B107-03): Ein übrig gebliebenes Feld höbe sonst den Zähler, auch
                    // wenn das eigene nichts übergab. Angemeldet ist der nächste Editor nur, wenn der alte zu ist.
                    let bereit = vorSP9 == 0 && mitFeld == 1 && ueberlebt == 1 && angemeldet && nachAbschluss == 0
                    let unberuehrt = entwurf == "Ada" && schritte == 0
                    // Steht das Blatt noch, ist nichts gemessen: Dann gilt auch nichts als geändert (C107-01).
                    let ausgang = Eingabemessung.ausgangVonAussen(bereit: bereit, abgewiesen: abgewiesen,
                                                                  unberuehrt: !geschlossen || unberuehrt)
                    let gruen = ausgang.isEmpty
                    sag("\(gruen ? "✓" : "✗") SP9 Sitzplan · von außen geschlossen mit getipptem Namen: das Blatt "
                        + "\(geschlossen ? "ist zu" : "steht"), vorgemerkt vor dem Öffnen \(vorSP9), mit getipptem Namen \(mitFeld), "
                        + "nach dem Schließen \(ueberlebt), der nächste Editor ist \(angemeldet ? "angemeldet" : "nicht angemeldet"), "
                        + "nach dem Abschluss \(nachAbschluss), abgewiesene Übergaben \(abgewiesen)\(ausgang), der Entwurf des "
                        + "nächsten Editors beginnt mit „\(entwurf)“, Schritte in seinem Verlauf \(schritte)"
                        + "\(gruen ? "" : ", erwartet „Ada“ und 0")")
                } else {
                    sag("✗ SP9 Sitzplan · von außen geschlossen: kein Blatt oder kein Feld am Tisch")
                }
                await aufraeumen(f)
            } else {
                sag("✗ SP1–SP9 Sitzplan: keine Klasse in der Planung")
            }

            // ── Lernende: Leisten unter den Tabellen (F106-02) ──
            // Eine Maßnahme und eine Vereinbarung für zwei Personen, dazu ein eingegangener Rücklauf der Mitteilung.
            let spur = Merker()
            @MainActor func entwurfLernende() -> Lernendenbestand? {
                speicher.lernendenblattGriff?.aenderungen() ?? speicher.lernende.bestand
            }
            /// Ein Fall: Blatt öffnen, in ein Feld der Leiste tippen, ohne Maus drücken, lesen, was im Entwurf gilt.
            /// `druecken` gibt zurück, warum nicht gedrückt wurde, sonst nil.
            @MainActor func ohneMausFall(_ kurz: String, _ name: String, teil: Gruppenteil, anliegen: String,
                                         feld: @MainActor (NSWindow) async -> NSTextField?, text: String,
                                         druecken: @MainActor (NSWindow) async -> String?,
                                         gilt: @MainActor () -> String, erwartet: String) async {
                spur.neu = ""
                speicher.lernendenBlattOeffnen(gruppe: gruppe.id)
                speicher.lernendenVorgabe?.gruppenteil = teil
                speicher.lernendenVorgabe?.anliegen = anliegen
                speicher.lernendenVorgabe?.person = person
                _ = await warten(6) { erstesBlatt() != nil }
                await pause(1000)
                guard let w = erstesBlatt(), let ziel = await feld(w) else {
                    sag("✗ \(kurz) Lernende · \(name): kein Blatt oder kein Feld\(spur.neu)"
                        + "\(erstesBlatt().map { " (Felder: \(feldliste($0)))" } ?? "")")
                    await aufraeumen(f)
                    return
                }
                let getippt = await tippen(text, in: w, ziel)
                let vorDemDruck = Schreibende.ausstehend.count
                if let grund = await druecken(w) {
                    sag("✗ \(kurz) Lernende · \(name): \(grund)")
                    await aufraeumen(f)
                    return
                }
                _ = await warten(2) { gilt() == erwartet }
                let ist = gilt()
                sag("\(getippt && ist == erwartet ? "✓" : "✗") \(kurz) Lernende · \(name): getippt „\(text)“"
                    + "\(getippt ? "" : " (nicht im Feld)"), danach im Entwurf „\(ist)“\(ist == erwartet ? "" : ", erwartet „\(erwartet)“"); "
                    + "offene Eingaben vor dem Druck \(vorDemDruck), danach \(Schreibende.ausstehend.count)\(spur.neu)")
                await aufraeumen(f)
            }
            @MainActor func umschalten(_ w: NSWindow, zahl: Int, erstes: String, titel: String) async -> String? {
                guard let (schalter, stelle, punkt) = segment(w, zahl: zahl, erstes: erstes, titel: titel) else {
                    return "Umschalter mit „\(titel)“ nicht gefunden"
                }
                await ohneMausDruecken(punkt, in: w)
                _ = await warten(2) { schalter.selectedSegment == stelle }
                return schalter.selectedSegment == stelle ? nil : "der Umschalter steht nicht auf „\(titel)“ (Segment \(schalter.selectedSegment))"
            }
            /// Der Knopf „Für diese Person entfernen“ in der Leiste unter der Tabelle (rechts der Gruppenliste, über dem Fuß): in
            /// ihrer untersten Reihe der zweite von rechts, links von „Löschen …“. Die Spur nennt die Reihe.
            @MainActor func personEntfernen(_ w: NSWindow, _ anliegen: String) async -> String? {
                let zeilen = reihen(knopfrahmen(w).filter { $0.minX > 270 && $0.midY > 60 && $0.midY < 220 })
                guard let reihe = zeilen.first, reihe.count >= 2 else { return "Knopfreihe der Leiste nicht gefunden (\(rahmentext(zeilen)))" }
                let knopf = reihe[reihe.count - 2]
                spur.neu = "; gedrückt bei x \(Int(knopf.minX))–\(Int(knopf.maxX)) in der Reihe \(rahmentext([reihe]))"
                await ohneMausDruecken(NSPoint(x: knopf.midX, y: knopf.midY), in: w)
                let fort = await warten(2) { entwurfLernende()?.anliegen.first { $0.id == anliegen }?.betroffene.contains(person) == false }
                return fort ? nil : "„Für diese Person entfernen“ nicht getroffen (\(rahmentext(zeilen)))"
            }
            if let basis = speicher.lernende.bestand,
               let zweite = Lernendenverzeichnis(basis).mitglieder(gruppe.id).map(\.id).first(where: { $0 != person }),
               let m2 = basis.mitNeuemAnliegen(.massnahme, titel: "Messmaßnahme zwei", lerngruppe: gruppe.id,
                                               betroffene: [person, zweite], datum: heute.iso, frist: heute.plus(tage: 9).iso, jetzt: s),
               let v2 = m2.bestand.mitNeuemAnliegen(.vereinbarung, titel: "Messvereinbarung", lerngruppe: gruppe.id,
                                                    betroffene: [person, zweite], datum: heute.iso, frist: "", jetzt: s),
               speicher.lernendenUebernehmen(v2.bestand.mitRuecklauf(mit.id, person, stand: .erledigt, datum: heute.iso,
                                                                     notiz: "", jetzt: s)) == nil {
                @MainActor func anliegen(_ id: String) -> Anliegen? { entwurfLernende()?.anliegen.first { $0.id == id } }
                let alteNotiz = notiz()
                await ohneMausFall("LE1", "„Teil“ ohne Maus, Notiz der Maßnahme getippt", teil: .massnahmen, anliegen: mass.id,
                                   feld: { w in
                                       _ = await warten(4) { !felder(w) { $0.stringValue == alteNotiz }.isEmpty }
                                       return felder(w) { $0.stringValue == alteNotiz }.first
                                   },
                                   text: "Notiz LE1",
                                   druecken: { await umschalten($0, zahl: 4, erstes: "Mitglieder", titel: "Mitteilungen") },
                                   gilt: { entwurfLernende().flatMap { Lernendenverzeichnis($0).rueckmeldung(mass.id, person)?.notiz } ?? "—" },
                                   erwartet: "Notiz LE1")
                let frist = heute.plus(tage: 9), neueFrist = heute.plus(tage: 10)
                await ohneMausFall("LE2", "„Teil“ ohne Maus, Frist der Maßnahme getippt", teil: .massnahmen, anliegen: m2.id,
                                   feld: { w in
                                       _ = await warten(4) { datumsfeld(w, frist) != nil }
                                       return datumsfeld(w, frist)
                                   },
                                   text: neueFrist.deutsch,
                                   druecken: { await umschalten($0, zahl: 4, erstes: "Mitglieder", titel: "Mitglieder") },
                                   gilt: { anliegen(m2.id)?.frist ?? "—" }, erwartet: neueFrist.iso)
                await ohneMausFall("LE3", "„Zeigen“ ohne Maus, Titel der Maßnahme getippt", teil: .massnahmen, anliegen: m2.id,
                                   feld: { w in
                                       _ = await warten(4) { !felder(w) { $0.stringValue == "Messmaßnahme zwei" }.isEmpty }
                                       return felder(w) { $0.stringValue == "Messmaßnahme zwei" }.first
                                   },
                                   text: "Messmaßnahme LE3",
                                   druecken: { await umschalten($0, zahl: 3, erstes: "Lerngruppen", titel: "Alle Lernenden") },
                                   gilt: { anliegen(m2.id)?.titel ?? "—" }, erwartet: "Messmaßnahme LE3")
                await ohneMausFall("LE4", "„Für diese Person entfernen“ ohne Maus, Titel der Maßnahme getippt", teil: .massnahmen,
                                   anliegen: m2.id,
                                   feld: { w in
                                       _ = await warten(4) { !felder(w) { $0.stringValue == "Messmaßnahme zwei" }.isEmpty }
                                       return felder(w) { $0.stringValue == "Messmaßnahme zwei" }.first
                                   },
                                   text: "Messmaßnahme LE4",
                                   druecken: { await personEntfernen($0, m2.id) },
                                   gilt: { anliegen(m2.id)?.titel ?? "—" }, erwartet: "Messmaßnahme LE4")
                await ohneMausFall("LE5", "„Für diese Person entfernen“ ohne Maus, Titel der Vereinbarung getippt",
                                   teil: .vereinbarungen, anliegen: v2.id,
                                   feld: { w in
                                       _ = await warten(4) { !felder(w) { $0.stringValue == "Messvereinbarung" }.isEmpty }
                                       return felder(w) { $0.stringValue == "Messvereinbarung" }.first
                                   },
                                   text: "Messvereinbarung LE5",
                                   druecken: { await personEntfernen($0, v2.id) },
                                   gilt: { anliegen(v2.id)?.titel ?? "—" }, erwartet: "Messvereinbarung LE5")

                // ── LE7, LE8: ein Name der Personenleiste, ohne ⏎, dann ohne Maus umschalten (F107-01) ──
                // Die Namen stehen nicht im Verzeichnis der offenen Eingaben. Sie übergeben, weil das Blatt die Schreibmarke
                // beobachtet: Der Umschalter baut die Leiste ab, die Schreibmarke geht ans Blatt, das Blatt übernimmt.
                @MainActor func nameImEntwurf() -> String {
                    entwurfLernende().flatMap { Lernendenverzeichnis($0).person(person)?.nachname } ?? "—"
                }
                @MainActor func namensfall(_ kurz: String, zahl: Int, erstes: String, hin: String, zurueck: String,
                                           gruppenwechsel: Bool) async {
                    speicher.lernendenBlattOeffnen(gruppe: gruppe.id)
                    speicher.lernendenVorgabe?.gruppenteil = .mitglieder
                    speicher.lernendenVorgabe?.person = person
                    _ = await warten(6) { erstesBlatt() != nil }
                    await pause(1000)
                    let alt = nameImEntwurf()
                    guard let w = erstesBlatt(), let feld = felder(w, { $0.stringValue == alt }).first else {
                        sag("✗ \(kurz): kein Blatt oder kein Feld mit „\(alt)“\(erstesBlatt().map { " (Felder: \(feldliste($0)))" } ?? "")")
                        await aufraeumen(f)
                        return
                    }
                    let name = "Messname \(kurz)"
                    let getippt = await tippen(name, in: w, feld)
                    let vorDemDruck = nameImEntwurf()
                    let grund = await umschalten(w, zahl: zahl, erstes: erstes, titel: hin)
                    await pause(1500)
                    let direkt = nameImEntwurf()
                    _ = await umschalten(w, zahl: zahl, erstes: erstes, titel: zurueck)
                    await pause(1500)
                    var nachWechsel = "nicht gewechselt"
                    if gruppenwechsel {
                        // Die Liste der Lerngruppen steht links: ihre Auswahl ohne Maus setzen, hin und zurück.
                        let tabellen = alle(w.contentView, NSTableView.self).filter { !$0.isHiddenOrHasHiddenAncestor }
                            .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
                        if let tabelle = tabellen.first, tabelle.numberOfRows >= 2 {
                            let vorher = tabelle.selectedRow
                            tabelle.selectRowIndexes(IndexSet(integer: vorher == 0 ? 1 : 0), byExtendingSelection: false)
                            await pause(1500)
                            tabelle.selectRowIndexes(IndexSet(integer: vorher), byExtendingSelection: false)
                            await pause(1500)
                            nachWechsel = "„\(nameImEntwurf())“"
                        } else {
                            nachWechsel = "Liste der Lerngruppen nicht gefunden"
                        }
                    }
                    let bleibt = !gruppenwechsel || nachWechsel == "„\(name)“"
                    sag("\(getippt && direkt == name && bleibt ? "✓" : "✗") \(kurz) Lernende · Name in der Leiste getippt, „\(hin)“ ohne Maus"
                        + "\(grund.map { " (\($0))" } ?? ""): danach im Entwurf „\(direkt)“, erwartet „\(name)“ (vor dem Druck „\(vorDemDruck)“); "
                        + "nach einem Wechsel der Lerngruppe \(nachWechsel)")
                    await aufraeumen(f)
                }
                await namensfall("LE7", zahl: 4, erstes: "Mitglieder", hin: "Mitteilungen", zurueck: "Mitglieder", gruppenwechsel: true)
                await namensfall("LE8", zahl: 3, erstes: "Lerngruppen", hin: "Alle Lernenden", zurueck: "Lerngruppen",
                                 gruppenwechsel: false)

                // Das Blatt „Lernende“ schließt von außen, während in der Leiste getippt ist (N107-07): Der Speicher schließt
                // alle Blätter, ohne dass das Blatt vorher übernimmt. Die Vormerkung des Felds bleibt, bis SwiftUI den Inhalt
                // abbaut. Übergibt es vorher, darf im Verlauf des nächsten Blatts kein Schritt des alten stehen. Zwei
                // Reihenfolgen: LE6a schließt ab, sobald das nächste Blatt angemeldet ist, LE6b davor.
                @MainActor func oeffnenLernende() {
                    speicher.lernendenBlattOeffnen(gruppe: gruppe.id)
                    speicher.lernendenVorgabe?.gruppenteil = .massnahmen
                    speicher.lernendenVorgabe?.anliegen = m2.id
                    speicher.lernendenVorgabe?.person = person
                }
                @MainActor func vonAussenLernende(_ kurz: String, erstNaechstes: Bool) async {
                    let kopf = "\(kurz) Lernende · von außen geschlossen mit getipptem Titel, Abschluss "
                        + (erstNaechstes ? "am nächsten Blatt" : "vor dem nächsten Blatt")
                    let vor = Schreibende.ausstehend.count
                    let neu = "Messmaßnahme \(kurz)"
                    oeffnenLernende()
                    _ = await warten(6) { erstesBlatt() != nil }
                    await pause(1000)
                    guard let w = erstesBlatt(),
                          await warten(4, { !felder(w, { $0.stringValue == "Messmaßnahme zwei" }).isEmpty }),
                          let ziel = felder(w, { $0.stringValue == "Messmaßnahme zwei" }).first else {
                        sag("✗ \(kopf): kein Blatt oder kein Feld")
                        await aufraeumen(f)
                        return
                    }
                    let getippt = await tippen(neu, in: w, ziel)
                    let mitFeld = Schreibende.ausstehend.count
                    let abgewiesenVor = speicher.abgewieseneUebergaben
                    speicher.alleDialogeSchliessen()
                    let geschlossen = await warten(4) { zu(w) }
                    await pause(1500)
                    let ueberlebt = Schreibende.ausstehend.count
                    var beimAbschluss = -1
                    var schritte = -1
                    var titel = "kein Blatt"
                    var angemeldet = false
                    var schritt = ""
                    var gleich = 0
                    if geschlossen {
                        if !erstNaechstes {
                            beimAbschluss = Schreibende.ausstehend.count
                            Schreibende.abschliessen()
                            // Kein Blatt ist angemeldet: Der Verlauf gehört niemandem, und nichts darf darin landen.
                            gleich = speicher.lernendenverlauf.zurueck.count
                        }
                        oeffnenLernende()
                        // So früh wie möglich: Mit dem nächsten Blatt baut SwiftUI das alte ab, und die Vormerkung geht.
                        for _ in 0..<600 {
                            if speicher.lernendenblattOffen { break }
                            await pause(10)
                        }
                        angemeldet = speicher.offenerDialog == .lernende && speicher.lernendenblattOffen
                        if erstNaechstes {
                            beimAbschluss = Schreibende.ausstehend.count
                            Schreibende.abschliessen()
                        }
                        await pause(1000)
                        schritte = speicher.lernendenverlauf.zurueck.count
                        if schritte > 0 { schritt = " (\(speicher.widerrufenTitel))" }
                        titel = anliegen(m2.id)?.titel ?? "—"
                    }
                    // Bereit ist der Fall, wenn vorher nichts vorgemerkt war (K107-02: sonst höbe ein übrig gebliebenes Feld den
                    // Zähler), das Feld das Schließen überlebt hat und das nächste Blatt angemeldet ist. In LE6b muss die
                    // Vormerkung beim Abschluss noch stehen. Grün ist er, wenn die Kennung seitdem mindestens eine Übergabe
                    // abgewiesen hat (M107-01, E2201). In LE6a übergibt das Feld von selbst, sobald SwiftUI das alte Blatt
                    // abbaut (gemessen am 19.12.2026: ohne die Sicherung ein Schritt im Verlauf des nächsten Blatts). Bleibt
                    // die Übergabe aus, ist der Fall rot und nicht still grün.
                    let abgewiesen = speicher.abgewieseneUebergaben - abgewiesenVor
                    let bereit = getippt && vor == 0 && mitFeld == 1 && ueberlebt == 1 && angemeldet
                        && (erstNaechstes || beimAbschluss == 1)
                    let sauber = geschlossen && schritte == 0 && gleich == 0 && titel == "Messmaßnahme zwei"
                    // Steht das Blatt noch, ist nichts gemessen: Dann gilt auch nichts als geändert (C107-01).
                    let ausgang = Eingabemessung.ausgangVonAussen(bereit: bereit, abgewiesen: abgewiesen,
                                                                  unberuehrt: !geschlossen || sauber)
                    let gruen = ausgang.isEmpty
                    let luecke = ", abgewiesene Übergaben \(abgewiesen)\(ausgang)"
                    sag("\(gruen ? "✓" : "✗") \(kopf): getippt „\(neu)“\(getippt ? "" : " (nicht im Feld)"), "
                        + "das Blatt \(geschlossen ? "ist zu" : "steht"), vorgemerkt vor dem Öffnen \(vor), mit getipptem Titel "
                        + "\(mitFeld), nach dem Schließen \(ueberlebt), beim Abschluss \(beimAbschluss), das nächste Blatt ist "
                        + "\(angemeldet ? "angemeldet" : "nicht angemeldet")\(luecke)"
                        + "\(erstNaechstes ? "" : ", Schritte gleich nach dem Abschluss \(gleich)"), Schritte in seinem Verlauf "
                        + "\(schritte)\(schritt), der Titel in seinem Entwurf „\(titel)“"
                        + "\(sauber ? "" : ", erwartet 0 und „Messmaßnahme zwei“")")
                    await aufraeumen(f)
                }
                await vonAussenLernende("LE6a", erstNaechstes: true)
                await vonAussenLernende("LE6b", erstNaechstes: false)

                // Sonde (N107-06): Ist „Archivierte zeigen“ für den eigenen Prozess ein Kontrollkästchen, das sich ohne Maus
                // drücken lässt? Dann wäre der Weg aus E2196 am Fenster messbar. Die Zeile zählt nicht als Fall.
                oeffnenLernende()
                _ = await warten(6) { erstesBlatt() != nil }
                await pause(1000)
                if let w = erstesBlatt() {
                    var kaestchen = 0
                    var treffer: [NSAccessibilityProtocol] = []
                    @MainActor func suchen(_ element: Any, _ tiefe: Int) {
                        guard tiefe < 40, let e = element as? NSAccessibilityProtocol else { return }
                        if e.accessibilityRole() == .checkBox { kaestchen += 1 }
                        let name = (e.accessibilityLabel() ?? "") + " " + (e.accessibilityTitle() ?? "")
                        if name.contains("Archivierte zeigen") { treffer.append(e) }
                        if let ansicht = e as? NSView { for kind in ansicht.subviews { suchen(kind, tiefe + 1) } }
                        for kind in e.accessibilityChildren() ?? [] where !(kind is NSView) { suchen(kind, tiefe + 1) }
                    }
                    if let inhalt = w.contentView { suchen(inhalt, 0) }
                    var text = "Kontrollkästchen im Blatt \(kaestchen), Elemente mit dem Namen \(treffer.count)"
                    if let e = treffer.first {
                        let r = w.convertFromScreen(e.accessibilityFrame())
                        let vorher = e.accessibilityValue().map { "\($0)" } ?? "—"
                        let gedrueckt = e.accessibilityPerformPress()
                        await pause(500)
                        let danach = e.accessibilityValue().map { "\($0)" } ?? "—"
                        text += "; das erste: Rolle \(e.accessibilityRole()?.rawValue ?? "keine"), Rahmen x \(Int(r.minX))–\(Int(r.maxX)), "
                            + "y \(Int(r.minY))–\(Int(r.maxY)), Wert „\(vorher)“, Drücken ohne Maus meldet \(gedrueckt ? "ja" : "nein"), "
                            + "Wert danach „\(danach)“"
                    }
                    sag("· Sonde „Archivierte zeigen“ (N107-06): \(text)")
                } else {
                    sag("· Sonde „Archivierte zeigen“ (N107-06): kein Blatt")
                }
                await aufraeumen(f)
            } else {
                sag("✗ LE1–LE6 Lernende: Maßnahme, Vereinbarung oder Rücklauf nicht angelegt")
            }

            // ── Raster: Titel einer Kachel an Ort und Stelle (⌥⏎, „Titel ändern“) ──
            // Das Feld übergibt bei ⏎ und beim Verlassen, ⎋ verwirft. Gemessen wird, was aus einem getippten, nicht bestätigten
            // Titel wird: gleich nach der Handlung (`sofort`) oder erst, wenn das Feld danach verlassen ist. `neu` nennt, ob
            // der getippte Titel dann gelten soll.
            @MainActor func kachelfall(_ kurz: String, _ was: String, sofort: Bool, neu sollNeu: Bool,
                                       handlung: @MainActor (NSWindow, Kachelansicht, NSTextField, @MainActor () -> String) async
                                           -> (wert: String?, auskunft: String?)) async {
                guard let kachel = alle(f.contentView, Kachelansicht.self).first(where: {
                    $0.stand != nil && !$0.isHiddenOrHasHiddenAncestor && !$0.visibleRect.isEmpty }),
                      let vid = kachel.stand?.vorhaben.id else {
                    sag("✗ \(kurz): keine Kachel im Fenster")
                    return
                }
                @MainActor func titel() -> String { speicher.planung?.eintraege.first { $0.id == vid }?.titel ?? "—" }
                let alt = titel()
                f.makeKeyAndOrderFront(nil)
                kachel.titelBearbeiten()
                await pause(400)
                guard let feld = alle(kachel, NSTextField.self).first(where: { $0.isEditable }) else {
                    sag("✗ \(kurz): kein Titelfeld in der Kachel")
                    return
                }
                let neu = "Messtitel \(kurz)"
                let getippt = await tippen(neu, in: f, feld)
                // Kam der Titel nicht ins Feld, misst der Fall nichts. Die Zeile nennt dann die Lage.
                let lagebild = getippt ? "" : ": im Feld „\((feld.currentEditor() as? NSTextView)?.string ?? feld.stringValue)“, "
                    + "Schreibmarke im Feld \(feld.currentEditor() != nil), Ersthelfer \(ersthelfer(f)), Hauptfenster vorn "
                    + "\(f.isKeyWindow), App vorn \(NSApp.isActive), Schleife \(RunLoop.main.currentMode?.rawValue ?? "—"), sichtbare Fenster "
                    + NSApp.windows.filter(\.isVisible).map { String(describing: type(of: $0)) }.joined(separator: " ")
                let vorgemerkt = Schreibende.ausstehend.count
                let ergebnis = await handlung(f, kachel, feld, titel)
                let direkt = ergebnis.wert ?? titel()
                // Ein Feld, das noch steht, verlassen: Es übergibt dann wie nach einem Klick daneben.
                let standNoch = feld.superview != nil
                f.makeFirstResponder(nil)
                await pause(400)
                let verlassen = titel()
                let erwartet = sollNeu ? neu : alt
                // Nennt die Handlung einen Wert, gilt er: der Titel im entscheidenden Augenblick oder der Grund, aus dem der
                // Fall nichts misst (R108-10).
                let gemessen = sofort ? direkt : (ergebnis.wert ?? verlassen)
                sag("\(getippt && gemessen == erwartet ? "✓" : "✗") \(kurz) Raster · Titel der Kachel getippt, \(was): "
                    + "\(sofort ? "danach" : "nach dem Verlassen des Felds") in der Planung „\(gemessen)“, erwartet "
                    + "„\(erwartet)“ (vorher „\(alt)“, gleich nach der Handlung „\(direkt)“, Feld stand danach \(standNoch)"
                    + "\(getippt ? "" : ", nicht im Feld\(lagebild)")); vorgemerkt nach dem Tippen \(vorgemerkt)"
                    + (ergebnis.auskunft.map { "; \($0)" } ?? ""))
                await aufraeumen(f)
            }
            await kachelfall("VK2", "⏎ im Feld", sofort: true, neu: true) { w, _, _, _ in
                taste("\r", code: 36, [], in: w)
                await pause(600)
                return (nil, nil)
            }
            await kachelfall("VK3", "⎋ im Feld", sofort: false, neu: false) { w, _, _, _ in
                taste("\u{1b}", code: 53, [], in: w)
                await pause(600)
                return (nil, nil)
            }
            await kachelfall("VK4", "Klick auf eine andere Kachel", sofort: true, neu: true) { w, kachel, _, _ in
                guard let andere = alle(w.contentView, Kachelansicht.self).first(where: {
                    $0 !== kachel && $0.stand != nil && !$0.isHiddenOrHasHiddenAncestor && !$0.visibleRect.isEmpty }) else {
                    return (nil, "keine zweite Kachel im Fenster")
                }
                let r = andere.convert(andere.visibleRect, to: nil)
                await klicken(NSPoint(x: r.midX, y: r.midY), in: w)
                await pause(600)
                return (nil, nil)
            }
            // Ein Blatt öffnet sich über dem offenen Feld, wie nach ⌘K. Seit E2232 gilt der Titel, sobald es aufgeht: Unter dem
            // Blatt steht kein Feld mehr.
            await kachelfall("VK5", "⌘K öffnet „Klassen/Kurse und Fächer“ darüber, ⎋ schließt es", sofort: true, neu: true) { w, _, feld, titel in
                speicher.offenerDialog = .klassen
                let kam = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                let unterDemBlatt = titel()
                let stand = feld.superview != nil
                await aufraeumen(w)
                await pause(600)
                return (kam ? (stand ? "das Feld stand unter dem Blatt noch" : unterDemBlatt) : "das Blatt kam nicht, der Fall misst nichts",
                        "Blatt kam \(kam); unter dem offenen Blatt in der Planung „\(unterDemBlatt)“, Feld stand \(stand); nach dem "
                            + "Schließen Ersthelfer \(ersthelfer(w))")
            }
            // Das Vorhaben-Blatt öffnet über eine eigene Stelle. Seit E2236 gilt der Titel auch hier, sobald es aufgeht. Ausgelöst
            // wird der Menüpunkt „Neues Vorhaben …“ (⌘T) in der Menüleiste, der Weg hinter dem Kurzbefehl. Fehlt er, misst der
            // Fall nichts (D108-18): Ein Ersatzweg über die Funktion bliebe sonst still grün.
            await kachelfall("VK17", "⌘T „Neues Vorhaben …“ öffnet das Vorhaben-Blatt darüber, ⎋ schließt es", sofort: true, neu: true) { w, _, feld, titel in
                var ueberDasMenue = false
                for oben in NSApp.mainMenu?.items ?? [] {
                    guard let menue = oben.submenu else { continue }
                    menue.update()
                    if let stelle = menue.items.firstIndex(where: { $0.title == "Neues Vorhaben …" && $0.keyEquivalent == "t" }) {
                        menue.performActionForItem(at: stelle)
                        ueberDasMenue = true
                        break
                    }
                }
                guard ueberDasMenue else { return ("kein Menüpunkt „Neues Vorhaben …“ mit ⌘T, der Fall misst nichts", nil) }
                let kam = await warten(6) { erstesBlatt() != nil && speicher.vorhabenDialog != nil }
                await pause(800)
                let unterDemBlatt = titel()
                let stand = feld.superview != nil
                await aufraeumen(w)
                await pause(600)
                return (kam ? (stand ? "das Feld stand unter dem Blatt noch" : unterDemBlatt) : "das Blatt kam nicht, der Fall misst nichts",
                        "über die Menüleiste \(ueberDasMenue); Blatt kam \(kam); unter dem offenen Blatt in der Planung "
                            + "„\(unterDemBlatt)“, Feld stand \(stand); nach dem Schließen Vorhaben-Blatt offen "
                            + "\(speicher.vorhabenDialog != nil), Ersthelfer \(ersthelfer(w))")
            }
            // Das Raster rollt, ohne Klick: Die Zellen der Sammlung werden wiederverwendet, eine Kachel mit einem anderen
            // Vorhaben verwirft ihr Feld. Nachgestellt über die Rollansicht (kein Ereignis des Rads).
            await kachelfall("VK6", "das Raster rollt weit weg und zurück (nachgestellt)", sofort: false, neu: true) { _, kachel, feld, titel in
                guard let rolle = kachel.enclosingScrollView, let blatt = rolle.documentView else {
                    return ("keine Rollansicht, der Fall misst nichts", nil)
                }
                let anfang = rolle.contentView.bounds.origin
                let weitX = max(0, blatt.frame.width - rolle.contentView.bounds.width)
                let weitY = max(0, blatt.frame.height - rolle.contentView.bounds.height)
                let fern = NSPoint(x: anfang.x < weitX / 2 ? weitX : 0, y: anfang.y < weitY / 2 ? weitY : 0)
                rolle.contentView.scroll(to: fern)
                rolle.reflectScrolledClipView(rolle.contentView)
                await pause(1000)
                let erreicht = rolle.contentView.bounds.origin
                let inDerFerne = titel()
                let standFern = feld.superview != nil
                rolle.contentView.scroll(to: anfang)
                rolle.reflectScrolledClipView(rolle.contentView)
                await pause(1000)
                let rollweg = abs(erreicht.x - anfang.x) + abs(erreicht.y - anfang.y)
                return (rollweg >= 100 ? nil : "kein Rollweg von 100 Punkten, der Fall misst nichts",
                        "gerollt um \(Int(abs(erreicht.x - anfang.x))) und \(Int(abs(erreicht.y - anfang.y))) Punkte (gemessen an der "
                            + "Rollansicht); in der Ferne in der Planung „\(inDerFerne)“, Feld stand \(standFern)")
            }
            await kachelfall("VK7", "⌘J „Zur laufenden Woche“", sofort: false, neu: true) { _, kachel, feld, titel in
                let rolle = kachel.enclosingScrollView
                let vorher = rolle?.contentView.bounds.origin ?? .zero
                speicher.zurLaufendenWoche()
                await pause(1200)
                let nachher = rolle?.contentView.bounds.origin ?? .zero
                return (nil, "nach dem Befehl in der Planung „\(titel())“, Feld stand \(feld.superview != nil); das Raster rollte dabei um "
                    + "\(Int(abs(nachher.x - vorher.x))) und \(Int(abs(nachher.y - vorher.y))) Punkte")
            }
            // ── Messung in 2.9.12 zu R108-01 und R108-04: weitere Wege am offenen Titel der Kachel ──
            /// Das Kontextmenü der Kachel wie nach einem Rechtsklick, über `menu(for:)`. Den Rechtsklick selbst misst VK14.
            @MainActor func kontextmenue(_ kachel: Kachelansicht, in w: NSWindow) -> NSMenu? {
                let r = kachel.convert(kachel.visibleRect, to: nil)
                guard let ereignis = NSEvent.mouseEvent(
                    with: .rightMouseDown, location: NSPoint(x: r.midX, y: r.midY), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: 1) else { return nil }
                let menue = kachel.menu(for: ereignis)
                menue?.update()
                return menue
            }
            await kachelfall("VK10", "Kontextmenü der Kachel → „Öffnen“, im Blatt „Übernehmen“", sofort: true, neu: true) { w, kachel, feld, titel in
                guard let menue = kontextmenue(kachel, in: w),
                      let stelle = menue.items.firstIndex(where: { $0.title == "Öffnen" }) else {
                    return ("kein Eintrag „Öffnen“, der Fall misst nichts", nil)
                }
                let standImMenue = feld.window != nil && feld.currentEditor() != nil
                menue.performActionForItem(at: stelle)
                let kam = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                let unterDemBlatt = titel()
                let standUnter = feld.window != nil
                var auskunft = ""
                if let blatt = erstesBlatt() { auskunft = await bestaetigen(.eingabe, blatt, rueckfrageBestaetigen: true) }
                // „Übernehmen“ muss gewirkt haben: Das Blatt ist zu, ehe aufgeräumt wird (D108-05).
                let uebernommen = await warten(3) { erstesBlatt() == nil }
                await pause(600)
                let danach = titel()
                await aufraeumen(w)
                return (kam && uebernommen ? danach : "das Blatt kam nicht oder „Übernehmen“ schloss es nicht, der Fall misst nichts",
                        "Schreibmarke im Feld, als das Menü gebaut war: \(standImMenue); unter dem Blatt in der Planung "
                            + "„\(unterDemBlatt)“, Feld stand \(standUnter); nach „Übernehmen“ „\(danach)“\(auskunft)")
            }
            await kachelfall("VK11", "„Spalten breiter“ über die Menüleiste (⌘+)", sofort: true, neu: true) { w, _, feld, titel in
                let breite = speicher.spaltenbreite
                let ausgeloest = NSApp.mainMenu?.items.contains { menuepunkt("+", in: $0.submenu) } == true
                if !ausgeloest { speicher.spaltenbreite += Kennwerte.spalteRaster }
                await pause(1000)
                let breiter = speicher.spaltenbreite
                let gleichDanach = titel()
                let stand = feld.window != nil
                let helfer = ersthelfer(w)
                w.makeFirstResponder(nil)
                await pause(400)
                let verlassen = titel()
                speicher.spaltenbreite = breite
                await pause(800)
                return (breiter != breite ? gleichDanach : "die Breite blieb gleich, der Fall misst nichts",
                        "Menüpunkt ausgelöst \(ausgeloest), Spaltenbreite \(Int(breite)) → \(Int(breiter)); gleich danach in der "
                            + "Planung „\(gleichDanach)“, Feld stand \(stand), Ersthelfer \(helfer); nach dem Verlassen „\(verlassen)“")
            }
            // Zum Verschieben braucht es zwei Unterrichtszeilen. Die Saat hat eine, darum bekommt sie für den Fall eine zweite.
            let messklasse = "mess-vk12"
            if let p = speicher.planung, p.unterrichtszeilen < 2, let erste = p.klassen.first(where: { !$0.istSonderzeile }) {
                speicher.aendern(Schrittname.kursHinzufuegen) { p in
                    guard let stelle = p.klassen.firstIndex(where: { $0.id == erste.id }) else { return }
                    var zweite = erste
                    zweite.id = messklasse
                    zweite.name = "Messkurs VK12"
                    p.klassen.insert(zweite, at: stelle + 1)
                }
                await pause(1000)
            }
            await kachelfall("VK12", "in ⌘K die Klasse der Kachel eine Zeile verschieben, ⎋ schließt das Blatt", sofort: true, neu: true) { w, kachel, feld, titel in
                guard let p = speicher.planung, let kid = kachel.stand?.vorhaben.klasseId,
                      let a = p.klassen.firstIndex(where: { $0.id == kid }) else {
                    return ("keine Klasse zur Kachel, der Fall misst nichts", nil)
                }
                let b = a + 1 < p.unterrichtszeilen ? a + 1 : a - 1
                speicher.offenerDialog = .klassen
                let kam = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                // Der Titel gilt, sobald ⌘K aufgeht (E2232). Er wird hier festgehalten, denn auch das Wegnehmen der
                // Schreibmarke gleich danach übergäbe ein offenes Feld.
                let vorher = titel()
                let vorDemSchieben = "unter dem Blatt, vor dem Verschieben: in der Planung „\(vorher)“, Feld stand \(feld.window != nil)"
                // Mit der Schreibmarke in einer Kachel meldet SwiftUI beim Neuaufbau des Rasters einen Zyklus. Der Fall prüft den
                // Titel, nicht die Schreibmarke, und meidet das (E2312).
                w.makeFirstResponder(nil)
                speicher.klassenTauschen(a, b)
                await pause(1000)
                let getauscht = speicher.planung?.klassen.firstIndex(where: { $0.id == kid }) == b
                let unterDemBlatt = titel()
                let stand = feld.window != nil
                let selbeKachel = kachel.stand?.vorhaben.id
                await aufraeumen(w)
                await pause(600)
                let nachSchliessen = titel()
                if getauscht { speicher.klassenTauschen(b, a) }
                await pause(800)
                return (!kam || !getauscht ? "nicht verschoben, der Fall misst nichts"
                            : vorher == unterDemBlatt ? unterDemBlatt : "vor dem Verschieben \(vorher), danach \(unterDemBlatt)",
                        "Blatt kam \(kam), \(vorDemSchieben); Zeile \(a) → \(b); danach in der Planung „\(unterDemBlatt)“, Feld stand \(stand), "
                            + "die Kachel zeigt danach „\(selbeKachel ?? "nichts")“; nach dem Schließen „\(nachSchliessen)“")
            }
            // D108-01 aus der Durchsicht vom 20.12.2026: Bei gleich hohen Zeilen baut das Raster nicht neu auf, es belegt die
            // Kacheln nur neu. Für den Fall bekommt die zweite Zeile Kopien der Vorhaben der ersten; danach gehen sie wieder.
            // Rot gemessen am 20.12.2026 (10:47 und 10:58 Uhr). Seit E2232 gilt der Titel, sobald ⌘K aufgeht.
            if let p = speicher.planung, p.klassen.contains(where: { $0.id == messklasse }),
               let erste = p.klassen.first(where: { !$0.istSonderzeile && $0.id != messklasse }) {
                speicher.aendern(Schrittname.vorhabenHinzufuegen) { p in
                    for vorhaben in p.eintraege where vorhaben.klasseId == erste.id {
                        var kopie = vorhaben
                        kopie.id = "mess-vk16-" + vorhaben.id
                        kopie.klasseId = messklasse
                        p.eintraege.append(kopie)
                    }
                }
                await pause(1000)
                await kachelfall("VK16", "in ⌘K die Klasse der Kachel über eine gleich hohe Zeile verschieben, ⎋ schließt das Blatt",
                                 sofort: true, neu: true) { w, kachel, feld, titel in
                    guard let p = speicher.planung, let vid = kachel.stand?.vorhaben.id, let kid = kachel.stand?.vorhaben.klasseId,
                          let a = p.klassen.firstIndex(where: { $0.id == kid }) else {
                        return ("keine Klasse zur Kachel, der Fall misst nichts", nil)
                    }
                    let b = a + 1 < p.unterrichtszeilen ? a + 1 : a - 1
                    speicher.offenerDialog = .klassen
                    let kam = await warten(6) { erstesBlatt() != nil }
                    await pause(800)
                    let titelVorher = titel()
                    let vorDemSchieben = "unter dem Blatt, vor dem Verschieben: in der Planung „\(titelVorher)“, Feld stand \(feld.window != nil)"
                    speicher.klassenTauschen(a, b)
                    await pause(1000)
                    let getauscht = speicher.planung?.klassen.firstIndex(where: { $0.id == kid }) == b
                    let unterDemBlatt = titel()
                    let stand = feld.window != nil
                    let zeigt = kachel.stand?.vorhaben.id
                    await aufraeumen(w)
                    await pause(600)
                    let nachSchliessen = titel()
                    if getauscht { speicher.klassenTauschen(b, a) }
                    await pause(800)
                    // Im Urteil (D108-14): Die Kachel muss ein anderes Vorhaben bekommen haben, sonst stellt der Fall D108-01 nicht
                    // nach. Und der Titel muss schon vor dem Verschieben gegolten haben.
                    let wert = !(kam && getauscht) ? "nicht verschoben, der Fall misst nichts"
                        : zeigt == vid ? "die Kachel behielt ihr Vorhaben, der Fall misst nichts"
                        : titelVorher != nachSchliessen ? "vor dem Verschieben „\(titelVorher)“, nach dem Schließen „\(nachSchliessen)“"
                        : nachSchliessen
                    return (wert,
                            "Blatt kam \(kam), \(vorDemSchieben); Zeile \(a) → \(b); danach in der Planung „\(unterDemBlatt)“, Feld stand \(stand), "
                                + "die Kachel zeigt danach \(zeigt == vid ? "dasselbe Vorhaben" : "ein anderes Vorhaben"); nach dem "
                                + "Schließen „\(nachSchliessen)“")
                }
                speicher.aendern(Schrittname.vorhabenEntfernen) { p in p.eintraege.removeAll { $0.id.hasPrefix("mess-vk16-") } }
                await pause(1000)
            } else {
                sag("✗ VK16: keine zweite Unterrichtszeile, der Fall misst nichts")
            }
            if speicher.planung?.klassen.contains(where: { $0.id == messklasse }) == true {
                speicher.aendern(Schrittname.kursEntfernen) { p in p.klassen.removeAll { $0.id == messklasse } }
                await pause(1000)
            }
            // Zum Weg an der Wurzel: Schriebe das Feld schon beim Tippen in die Planung, zeichnete das Raster die Kachel unter
            // dem offenen Feld neu. Gemessen wird, ob das Feld das übersteht und sich weitertippen lässt.
            await kachelfall("VK13", "der Titel wird während des Tippens in die Planung geschrieben, dann ein Zeichen mehr und ⏎",
                             sofort: true, neu: true) { w, kachel, feld, titel in
                guard let vid = kachel.stand?.vorhaben.id else { return ("keine Kennung, der Fall misst nichts", nil) }
                let getippt = "Messtitel VK13"
                speicher.titelSetzen(vorhaben: vid, titel: getippt)
                await pause(800)
                let stand = feld.window != nil
                let helfer = ersthelfer(w)
                let imFeld = (feld.currentEditor() as? NSTextView)?.string ?? "kein Editor"
                let selbeKachel = kachel.stand?.vorhaben.id == vid
                taste("x", code: 0, [], in: w)
                await pause(500)
                let weiter = (feld.currentEditor() as? NSTextView)?.string ?? "kein Editor"
                taste("\r", code: 36, [], in: w)
                await pause(600)
                let amEnde = titel()
                let traegt = stand && selbeKachel && imFeld == getippt && weiter == getippt + "x" && amEnde == getippt + "x"
                speicher.titelSetzen(vorhaben: vid, titel: getippt)
                await pause(400)
                return (traegt ? getippt : "das Feld trägt es nicht",
                        "nach dem Schreiben: Feld stand \(stand), dieselbe Kachel \(selbeKachel), Ersthelfer \(helfer), im Feld "
                            + "„\(imFeld)“; nach einem Zeichen mehr „\(weiter)“; nach ⏎ in der Planung „\(amEnde)“")
            }
            // „In der Zelle nach unten schieben“ bei offenem Titel (E2223): Die Zelle bekommt ein zweites Vorhaben, das obere ist
            // gewählt, sein Titel getippt. Dann wird der Menüpunkt mit ⌥⌘↓ in der Menüleiste ausgelöst, der Weg hinter der
            // Taste. Die Kacheln einer Zelle stehen nach ihrem Platz: Ohne den Abschluss im Schieben bekäme die Kachel mit dem
            // Feld das andere Vorhaben und verwürfe das Getippte.
            @MainActor func schiebemenue(_ menue: NSMenu?) -> Bool {
                guard let menue else { return false }
                menue.update()
                for (stelle, punkt) in menue.items.enumerated() {
                    if punkt.keyEquivalent.unicodeScalars.first?.value == UInt32(NSDownArrowFunctionKey),
                       punkt.keyEquivalentModifierMask.contains([.command, .option]), punkt.isEnabled {
                        menue.performActionForItem(at: stelle)
                        return true
                    }
                    if schiebemenue(punkt.submenu) { return true }
                }
                return false
            }
            if let oben = alle(f.contentView, Kachelansicht.self).first(where: {
                $0.stand != nil && !$0.isHiddenOrHasHiddenAncestor && !$0.visibleRect.isEmpty })?.stand?.vorhaben {
                let zweites = "mess-vk9"
                speicher.aendern(Schrittname.vorhabenHinzufuegen) { p in
                    guard let stelle = p.eintraege.firstIndex(where: { $0.id == oben.id }) else { return }
                    p.eintraege.insert(Vorhaben(id: zweites, klasseId: oben.klasseId, woche: oben.woche, titel: "Zweites in der Zelle",
                                                text: "", erledigt: false, materialien: [], links: []), at: stelle + 1)
                }
                await pause(800)
                @MainActor func platz(_ id: String) -> Int { speicher.planung?.eintraege.firstIndex { $0.id == id } ?? -1 }
                let davor = platz(oben.id) >= 0 && platz(oben.id) < platz(zweites)
                if let kachel = alle(f.contentView, Kachelansicht.self).first(where: {
                    $0.stand?.vorhaben.id == oben.id && !$0.isHiddenOrHasHiddenAncestor && !$0.visibleRect.isEmpty }) {
                    speicher.auswahl = [oben.id]
                    f.makeKeyAndOrderFront(nil)
                    kachel.titelBearbeiten()
                    await pause(400)
                    if let feld = alle(kachel, NSTextField.self).first(where: { $0.isEditable }) {
                        let neu = "Messtitel VK9"
                        let getippt = await tippen(neu, in: f, feld)
                        let vorgemerkt = Schreibende.ausstehend.count
                        let ausgeloest = schiebemenue(NSApp.mainMenu)
                        await pause(800)
                        let titel = speicher.planung?.eintraege.first { $0.id == oben.id }?.titel ?? "—"
                        let getauscht = platz(zweites) >= 0 && platz(zweites) < platz(oben.id)
                        let standNoch = feld.superview != nil
                        sag("\(getippt && davor && ausgeloest && getauscht && titel == neu && !standNoch ? "✓" : "✗") VK9 Raster · Titel der "
                            + "Kachel getippt, „In der Zelle nach unten schieben“ über die Menüleiste (⌥⌘↓): in der Planung „\(titel)“, "
                            + "erwartet „\(neu)“ (vorher „\(oben.titel)“); die Vorhaben haben den Platz getauscht: \(getauscht ? "ja" : "nein"); "
                            + "Menüpunkt ausgelöst: \(ausgeloest ? "ja" : "nein, so misst der Fall nichts"); Feld stand danach \(standNoch)"
                            + "\(getippt ? "" : ", nicht im Feld")\(davor ? "" : ", das zweite Vorhaben stand nicht darunter"); "
                            + "vorgemerkt nach dem Tippen \(vorgemerkt)")
                    } else {
                        sag("✗ VK9: kein Titelfeld in der Kachel")
                    }
                } else {
                    sag("✗ VK9: keine Kachel mit dem oberen Vorhaben im Fenster")
                }
                f.makeFirstResponder(nil)
                speicher.auswahl = []
                speicher.aendern(Schrittname.vorhabenEntfernen) { p in
                    p.eintraege.removeAll { $0.id == zweites }
                    if let stelle = p.eintraege.firstIndex(where: { $0.id == oben.id }) { p.eintraege[stelle].titel = oben.titel }
                }
                await pause(600)
                await aufraeumen(f)
            } else {
                sag("✗ VK9: keine Kachel im Fenster")
            }
            // Ein Blatt mit einem Formular liegt über dem offenen Feld, dann endet die App: Der Titel gilt auch dann.
            await kachelfall("VK8", "die Einstellungen öffnen sich darüber, dann Beenden über den Menüpunkt", sofort: true, neu: true) { _, _, feld, titel in
                speicher.offenerDialog = .einstellungen
                let kam = await warten(6) { erstesBlatt() != nil }
                await pause(800)
                let wirklich = speicher.appBeenden
                var gegangen = false
                speicher.appBeenden = { gegangen = true }
                let ausgeloest = menuepunkt("q", in: NSApp.mainMenu?.items.first?.submenu)
                let ging = await warten(8) { gegangen }
                let beimGehen = titel()
                speicher.appBeenden = wirklich
                await pause(500)
                let stehtNoch = feld.superview != nil, fragt = speicher.rueckfrage != nil
                let sauber = kam && ausgeloest && ging && !stehtNoch && !fragt
                return (sauber ? beimGehen : (ging ? "nicht wie verlangt (Blatt, Menüpunkt, Feld oder Rückfrage)" : "Beenden kam nicht"),
                        "Blatt kam \(kam), ausgelöst \(ausgeloest), Beenden kam \(ging), Feld steht noch \(stehtNoch), Rückfrage \(fragt)")
            }
            // VK1 zuletzt: Der Fall geht bis vor das Ende der App, das eine Attrappe ersetzt.
            await kachelfall("VK1", "Beenden über den Menüpunkt", sofort: true, neu: true) { _, _, feld, titel in
                let wirklich = speicher.appBeenden
                var gegangen = false
                speicher.appBeenden = { gegangen = true }
                let ausgeloest = menuepunkt("q", in: NSApp.mainMenu?.items.first?.submenu)
                let kam = await warten(5) { gegangen }
                let beimGehen = titel()
                speicher.appBeenden = wirklich
                await pause(500)
                let stehtNoch = feld.superview != nil, fragt = speicher.rueckfrage != nil
                let sauber = ausgeloest && kam && !stehtNoch && !fragt
                return (sauber ? beimGehen : (kam ? "nicht wie verlangt (Menüpunkt, Feld oder Rückfrage)" : "Beenden kam nicht"),
                        "ausgelöst \(ausgeloest), Beenden kam \(kam), Feld steht noch \(stehtNoch), Rückfrage \(fragt)")
            }

            // Der Rechtsklick selbst, als Ereignis (R108-01, R108-03): Dem Feld nimmt er die Schreibmarke nicht (gemessen am
            // 20.12.2026). Seit E2226 übernimmt das Kontextmenü darum zuerst: Geht es auf, steht der getippte Titel schon in
            // der Planung. Das Menü schließt gleich wieder, ohne Wahl.
            await kachelfall("VK14", "Rechtsklick auf dieselbe Kachel neben dem Feld (als Ereignis), das Menü schließt ohne Wahl",
                             sofort: true, neu: true) { w, kachel, feld, titel in
                // In den Koordinaten der Kachel, neben dem Feld: bevorzugt ein Punkt, an dem die Kachel selbst getroffen wird.
                let sichtbar = kachel.visibleRect
                let feldrahmen = feld.frame.insetBy(dx: -4, dy: -4)
                var punkt: NSPoint?
                var ersatz: NSPoint?
                var arten: [String] = []
                for i in 1...19 where punkt == nil {
                    for j in 1...19 where punkt == nil {
                        let lokal = NSPoint(x: sichtbar.minX + sichtbar.width * CGFloat(i) / 20,
                                            y: sichtbar.minY + sichtbar.height * CGFloat(j) / 20)
                        guard !feldrahmen.contains(lokal) else { continue }
                        let p = kachel.convert(lokal, to: nil)
                        guard let treffer = w.contentView?.superview?.hitTest(p) else { continue }
                        let art = String(describing: type(of: treffer))
                        if !arten.contains(art), arten.count < 4 { arten.append(art) }
                        if treffer is NSTextView || treffer is NSTextField { continue }
                        if treffer === kachel || treffer.isDescendant(of: kachel) { punkt = p } else if ersatz == nil { ersatz = p }
                    }
                }
                let aufDerKachel = punkt != nil
                let masse = "Kachel \(Int(sichtbar.width)) × \(Int(sichtbar.height)), Feld \(Int(feld.frame.width)) × \(Int(feld.frame.height))"
                guard let punkt = punkt ?? ersatz else {
                    return ("kein Punkt der Kachel neben dem Feld (\(masse)), der Fall misst nichts", nil)
                }
                let getroffen = "\(aufDerKachel ? "die Kachel" : "nicht die Kachel") (\(masse); getroffen: \(arten.joined(separator: ", ")))"
                let lage = Rechtsklick()
                lage.feld = feld
                // Eigens gefasst: `titel` gilt nur für die Dauer des Falls, die Meldung kommt aus der Menüschleife.
                let vorhaben = kachel.stand?.vorhaben.id
                lage.titel = { speicher.planung?.eintraege.first { $0.id == vorhaben }?.titel ?? "—" }
                NotificationCenter.default.addObserver(lage, selector: #selector(Rechtsklick.menueGehtAuf(_:)),
                                                       name: NSMenu.didBeginTrackingNotification, object: nil)
                // Der Notausgang nutzt die eine Uhr des Laufs: Bleibt die Meldung aus, schließt er das Menü nach 2,5 s.
                let notausgang = Task { @MainActor in
                    await pause(2500)
                    lage.notausgangNutzen()
                }
                for art in [NSEvent.EventType.rightMouseDown, .rightMouseUp] {
                    if art == .rightMouseUp { await pause(110) }
                    if let e = NSEvent.mouseEvent(with: art, location: punkt, modifierFlags: [],
                                                  timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: w.windowNumber, context: nil, eventNumber: 0,
                                                  clickCount: 1, pressure: art == .rightMouseDown ? 1 : 0) {
                        NSApp.postEvent(e, atStart: false)
                    }
                }
                _ = await warten(4) { lage.kam || lage.notausgangGenutzt }
                await pause(700)
                lage.fertig = true
                notausgang.cancel()
                NotificationCenter.default.removeObserver(lage)
                let standDanach = feld.window != nil && feld.currentEditor() != nil
                let gleichDanach = titel()
                // Erst jetzt, nach dem Lesen: ⎋ schließt das Menü, wie von Hand. Die Taste geht nur an ein Menü, das steht; das
                // Feld der Kachel ist dann schon übergeben (E2226). Bleibt das Menü trotzdem, bricht der Prüfstand es ab.
                @MainActor func menueSteht() -> Bool {
                    NSApp.windows.contains { $0.isVisible && String(describing: type(of: $0)).contains("PopupMenu") }
                }
                let standNoch = menueSteht()
                if standNoch {
                    taste("\u{1b}", code: 53, [], in: w)
                    _ = await warten(3) { !menueSteht() }
                    await pause(400)
                }
                let nachAbbruch = menueSteht()
                if nachAbbruch {
                    lage.menue?.cancelTrackingWithoutAnimation()
                    await pause(500)
                }
                let amEnde = menueSteht()
                w.makeFirstResponder(nil)
                await pause(400)
                let verlassen = titel()
                return (lage.kam && aufDerKachel ? lage.titelBeimAufgehen : "das Menü der Kachel kam nicht, der Fall misst nichts",
                        "unter dem Punkt: \(getroffen); Menü kam \(lage.kam) („\(lage.eintraege)“), als es aufging: in der Planung "
                            + "„\(lage.titelBeimAufgehen)“, Schreibmarke im Feld \(lage.feldStand); nach dem "
                            + "Lesen Schreibmarke im Feld \(standDanach), in der Planung „\(gleichDanach)“; nach dem "
                            + "Verlassen „\(verlassen)“\(lage.notausgangGenutzt ? "; Notausgang genutzt" : ""); das Menü stand nach "
                            + "dem Lesen \(standNoch), nach ⎋ \(nachAbbruch), nach dem Abbruch \(amEnde); Schleife danach "
                            + "\(RunLoop.main.currentMode?.rawValue ?? "—")")
            }
            // „Schließen“ (⌘W) am Hauptfenster, zuletzt (Messung in 2.9.12 zu R108-02): Danach steht das Fenster nicht mehr. Ein
            // zweites Fenster des Prüfstands hält die App, sonst endete sie mit dem letzten Fenster. Den Weg dahinter stellt
            // `beendenErlauben()` nach: Dort wird gesichert.
            await kachelfall("VK15", "„Schließen“ über den Menüpunkt (⌘W), danach das Sichern beim Beenden mit dem letzten Fenster "
                             + "(nachgestellt)", sofort: true, neu: true) { w, _, feld, titel in
                let halter = NSWindow(contentRect: NSRect(x: 40, y: 40, width: 200, height: 60), styleMask: [.titled],
                                      backing: .buffered, defer: false)
                halter.isReleasedWhenClosed = false
                halter.title = "Prüfstand"
                halter.orderFront(nil)
                w.makeKeyAndOrderFront(nil)
                await pause(400)
                let standVorher = feld.window != nil && feld.currentEditor() != nil
                let ausgeloest = NSApp.mainMenu?.items.contains { menuepunkt("w", in: $0.submenu) } == true
                if !ausgeloest { w.performClose(nil) }
                let geschlossen = await warten(4) { !w.isVisible }
                await pause(700)
                let nachSchliessen = titel()
                let stand = feld.window != nil
                let erlaubt = speicher.beendenErlauben()
                await pause(400)
                let amEnde = titel()
                return (geschlossen ? amEnde : "das Fenster blieb offen, der Fall misst nichts",
                        "Schreibmarke im Feld vor dem Schließen \(standVorher), Menüpunkt ausgelöst \(ausgeloest), Fenster zu "
                            + "\(geschlossen); danach in der Planung „\(nachSchliessen)“, Feld im Fenster \(stand); Beenden erlaubt "
                            + "\(erlaubt), dann in der Planung „\(amEnde)“")
            }

            // „Neue Planung“ misst der Lauf nicht: Sie ersetzte die Planung samt Lernendendaten, und ihr Wochenzahlfeld ist dasselbe
            // wie in „Einstellungen“. Dass „Planung anlegen“ zuerst abschließt, prüft `UebernehmenMitOffenerEingabePruefungen`.
            await ende()
        }
    }
}
