// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import UniformTypeIdentifiers
import Foundation

/// Widerrufen und Wiederholen am echten Fenster (S7).
///
/// Warum am gebauten Paket und nicht nur im Prüfziel: Das Menü kommt von
/// SwiftUI, die Freigabe eines Eintrags von AppKits Prüfung der Verantwortungs-
/// kette, und wem ⌘Z gehört, entscheidet der Ersthelfer der Tastatur (E87).
/// Keines davon gibt es im Prüflauf ohne Fenster — dieses Projekt hat mit genau
/// solchen Unterschieden Geschichte.
@MainActor
enum Widerrufprobe {

    /// `--widerruftest`: Menütitel und Freigabe, ⌘Z über das Menü, der Vorrang
    /// des Feldeditors, die Kappung und das Leeren beim Wechsel des
    /// Schauplatzes — und das Sitzplanblatt mit seinem eigenen Verlauf. Dazu das Titelfeld eines Vorhabens, in dem noch
    /// nichts getippt ist (N105-01), und ⌘Q mit ungesicherten Änderungen im Vorhaben-Blatt und im Sitzplan-Editor (A105-01).
    /// Seit 3.0.0 auch die Seite „Stundenplan“ in ⌘K, auf der ⌘Z den Schritten am Stundenplan gilt (E2302).
    /// Braucht eine gesäte `planung.json` mit mindestens einer Zeile.
    static func laufenUndBeenden(_ speicher: Planungsspeicher) {
        Task { @MainActor in
            // Jede Zeile sofort: Bliebe der Lauf stehen, zeigt die letzte, wo (R-H1-02).
            @MainActor func zeile(_ text: String) {
                print(text)
                fflush(stdout)
            }
            zeile("WIDERRUFTEST")
            var bestanden = true
            @MainActor func pruefen(_ gilt: Bool, _ text: String) {
                zeile("  \(gilt ? "✓" : "✗") \(text)")
                if !gilt { bestanden = false }
            }
            // Die örtlichen Griffe tragen ihr `@MainActor` selbst: Swift 6.4
            // spricht es ihnen aus dem umgebenden `Task { @MainActor in }` nicht
            // mehr zu (zehn Warnungen in v58 unter Xcode 27).
            @MainActor func ende() async {
                zeile(bestanden ? "WIDERRUFTEST bestanden" : "WIDERRUFTEST mit Befund")
                await Pruefstaende.abschliessenUndBeenden(speicher)
            }
            @MainActor func fenster() -> NSWindow? { NSApp.windows.first { $0.isVisible } }
            /// Die App nach vorn — und ihr Zeit lassen.
            ///
            /// Gemessen wird eine App, die vorn steht: Im Hintergrund hält
            /// SwiftUI seine Auffrischung an (der Menütitel bliebe stehen), und
            /// `NSApp.keyWindow` ist dann nichts. Beides hat diesen Lauf schon
            /// zweimal wackeln lassen.
            @MainActor func vorndran(_ millisekunden: Int = 400) async {
                NSApp.activate(ignoringOtherApps: true)
                fenster()?.makeKeyAndOrderFront(nil)
                try? await Task.sleep(for: .milliseconds(millisekunden))
            }
            @MainActor func suchen<T: NSView>(_ ansicht: NSView?, _ art: T.Type) -> T? {
                guard let ansicht else { return nil }
                if let treffer = ansicht as? T { return treffer }
                for kind in ansicht.subviews {
                    if let treffer = suchen(kind, art) { return treffer }
                }
                return nil
            }

            // ── Das Menü, wie AppKit es führt ─────────────────────────────
            /// Der Eintrag aus dem Menü „Bearbeiten“ — gesucht am Kürzel, nicht
            /// am Titel: Der Titel ist ja gerade das, was geprüft wird.
            @MainActor func eintrag(umschalt: Bool) -> NSMenuItem? {
                Menuetitel.eintrag(umschalt: umschalt)
            }
            /// AppKit fragt beim Öffnen des Menüs, ob ein Eintrag gilt.
            @MainActor func freigegeben(_ eintrag: NSMenuItem?) -> Bool {
                guard let eintrag, let menue = eintrag.menu else { return false }
                menue.update()
                return eintrag.isEnabled
            }
            /// ⌘Z als Tastendruck durch die Menüleiste — der Weg, den auch
            /// eine Hand nimmt.
            @discardableResult
            @MainActor func kuerzel() -> Bool {
                guard let ereignis = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [.command],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: fenster()?.windowNumber ?? 0, context: nil,
                    characters: "z", charactersIgnoringModifiers: "z",
                    isARepeat: false, keyCode: 6) else { return false }
                return NSApp.mainMenu?.performKeyEquivalent(with: ereignis) == true
            }

            /// ⇧⌘Z über den Eintrag selbst.
            ///
            /// Nicht als synthetischer Tastendruck: AppKit vergleicht bei
            /// Buchstaben das Zeichen mit der Umschalttaste zusammen, und ein
            /// gebautes Ereignis traf hier entweder den Eintrag mit ⌘Z (mit
            /// kleinem z) oder gar nichts (mit großem Z) — am Lauf gemessen.
            /// Was diese Probe prüfen soll, ist der Griff hinter dem Eintrag;
            /// dass die Menüleiste Kürzel zustellt, zeigt der Weg darüber.
            @MainActor @discardableResult
            func ueberDenEintrag(_ eintrag: NSMenuItem?) -> Bool {
                guard let eintrag, let griff = eintrag.action else { return false }
                return NSApp.sendAction(griff, to: eintrag.target, from: eintrag)
            }

            try? await Task.sleep(for: .seconds(2.5))
            guard let hauptfenster = fenster(), speicher.planung != nil else {
                pruefen(false, "kein Fenster oder keine Planung")
                await ende()
                return
            }
            NSApp.activate(ignoringOtherApps: true)
            hauptfenster.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .milliseconds(600))

            let widerrufen = eintrag(umschalt: false)
            let wiederholen = eintrag(umschalt: true)
            pruefen(widerrufen != nil && wiederholen != nil,
                    "die Einträge stehen im Menü (⌘Z, ⇧⌘Z)")
            pruefen(widerrufen?.title == "Widerrufen" && wiederholen?.title == "Wiederholen",
                    "ohne Verlauf heißen sie schlicht „\(widerrufen?.title ?? "—")“ / "
                    + "„\(wiederholen?.title ?? "—")“")
            // Freigegeben bleiben sie immer: Ein abgeblendeter Eintrag schluckt
            // sein Kürzel, und ⌘Z käme dann auch im Textfeld nicht mehr an.
            // Entschieden wird beim Griff — hier: Es passiert nichts.
            pruefen(freigegeben(widerrufen), "sie bleiben freigegeben (entschieden wird beim Griff)")
            let unberuehrt = speicher.planung
            kuerzel()
            try? await Task.sleep(for: .milliseconds(300))
            pruefen(speicher.planung == unberuehrt, "⌘Z ohne Verlauf tut nichts")

            // ── Eine Änderung, ihr Name im Menü, ⌘Z über das Menü ─────────
            let titelVorher = speicher.planung?.titel ?? ""
            speicher.titelSetzen(titelVorher + " — geprüft")
            await vorndran()
            pruefen(widerrufen?.title == "Widerrufen: " + Schrittname.planungstitelAendern,
                    "der Name steht im Menü: „\(widerrufen?.title ?? "—")“")

            kuerzel()
            try? await Task.sleep(for: .milliseconds(400))
            pruefen(speicher.planung?.titel == titelVorher,
                    "⌘Z über das Menü nimmt zurück — Titel „\(speicher.planung?.titel ?? "—")“")
            pruefen(wiederholen?.title == "Wiederholen: " + Schrittname.planungstitelAendern,
                    "und „\(wiederholen?.title ?? "—")“ steht bereit")
            let angenommen = ueberDenEintrag(wiederholen)
            try? await Task.sleep(for: .milliseconds(400))
            pruefen(speicher.planung?.titel == titelVorher + " — geprüft" && angenommen,
                    "„Wiederholen“ stellt wieder her (über den Eintrag im Menü)")
            kuerzel()
            try? await Task.sleep(for: .milliseconds(300))

            // ── Der Vorrang des Feldeditors (E87) ─────────────────────────
            await vorndran()
            Suchfeldbefehl.fokussieren()
            try? await Task.sleep(for: .milliseconds(700))
            let ersthelfer = hauptfenster.firstResponder
            let feld = ersthelfer as? NSTextView
            pruefen(feld != nil, "das Suchfeld hat die Schreibmarke (\(type(of: ersthelfer)))")
            if let feld {
                feld.insertText("Bruch", replacementRange: NSRange(location: 0, length: 0))
                try? await Task.sleep(for: .milliseconds(400))
                let getippt = feld.string
                let standVorher = speicher.planung?.titel ?? ""
                // Gemessen wird die Weiche, nicht der Text: Ein Suchfeld hängt
                // an seiner Bindung und bekommt den Wert des Modells sofort
                // wieder — sein Feldeditor darf ⌘Z trotzdem bekommen.
                pruefen(Schreibmarke.feldeditor != nil,
                        "die Weiche zeigt auf den Feldeditor („\(getippt)“, Verlauf: "
                        + "\(feld.undoManager?.canUndo == true))")
                kuerzel()
                try? await Task.sleep(for: .milliseconds(500))
                pruefen(speicher.planung?.titel == standVorher,
                        "und ⌘Z lässt die Planung unberührt")
            }
            hauptfenster.makeFirstResponder(nil)
            try? await Task.sleep(for: .milliseconds(300))

            // ── Das Titelfeld eines Vorhabens, noch nichts getippt (N105-01) ──
            await titelfeldPruefen(speicher, hauptfenster, pruefen)

            // ── Ein Blatt vor dem Schauplatz (E112) ───────────────────────
            // Das Vorhaben-Blatt puffert seinen Entwurf: Solange es steht, ruht
            // der Hauptverlauf — ⌘Z über das Menü ändert nichts dahinter, und
            // das Menü verspricht keinen Schritt; zu, und der Schritt ist wieder da.
            if let klasse = speicher.planung?.klassen.first {
                await vorndran()
                let titelDavor = speicher.planung?.titel ?? ""
                speicher.titelSetzen(titelDavor + " — vor dem Blatt")
                try? await Task.sleep(for: .milliseconds(300))
                speicher.vorhabenDialog = VorhabenEntwurf(klasseId: klasse.id, woche: 0)
                for _ in 0..<40 where hauptfenster.attachedSheet == nil {
                    try? await Task.sleep(for: .milliseconds(150))
                }
                await vorndran()
                pruefen(hauptfenster.attachedSheet != nil && speicher.blattVorDemSchauplatz,
                        "das Vorhaben-Blatt steht vor dem Schauplatz")
                pruefen(!speicher.kannWiderrufen && eintrag(umschalt: false)?.title == "Widerrufen",
                        "der Hauptverlauf ruht — im Menü steht „\(eintrag(umschalt: false)?.title ?? "—")“")
                kuerzel()
                speicher.widerrufen()
                try? await Task.sleep(for: .milliseconds(400))
                pruefen(speicher.planung?.titel == titelDavor + " — vor dem Blatt",
                        "⌘Z ändert nichts hinter dem Blatt")
                speicher.vorhabenDialog = nil
                for _ in 0..<40 where hauptfenster.attachedSheet != nil {
                    try? await Task.sleep(for: .milliseconds(150))
                }
                await vorndran()
                pruefen(speicher.kannWiderrufen
                        && eintrag(umschalt: false)?.title == "Widerrufen: " + Schrittname.planungstitelAendern,
                        "Blatt zu: Der Schritt ist wieder da — „\(eintrag(umschalt: false)?.title ?? "—")“")
                kuerzel()
                try? await Task.sleep(for: .milliseconds(400))
                pruefen(speicher.planung?.titel == titelDavor, "und ⌘Z nimmt ihn zurück")
            }

            await stundenplanPruefen(speicher, hauptfenster, wiederholen: { ueberDenEintrag(eintrag(umschalt: true)) }, pruefen)

            // ── ⌘Q mit ungesicherten Änderungen im Vorhaben-Blatt (A105-01) ──
            // Das Beenden selbst wird nur gezählt — die App soll den Lauf zu Ende bringen.
            var beendet = 0
            let wirklichBeenden = speicher.appBeenden
            speicher.appBeenden = { beendet += 1 }
            if let klasse = speicher.planung?.klassen.first {
                for geaendert in [true, false] {
                    speicher.vorhabenDialog = VorhabenEntwurf(klasseId: klasse.id, woche: 0)
                    _ = await warten { hauptfenster.attachedSheet?.firstResponder is NSTextView }
                    await vorndran()
                    let feld = hauptfenster.attachedSheet?.firstResponder as? NSTextView
                    if geaendert {
                        feld?.insertText("Geprüft", replacementRange: NSRange(location: 0, length: 0))
                        await pause(400)
                        pruefen(feld?.string == "Geprüft", "im Vorhaben-Blatt steht ein neuer Titel, nicht übernommen")
                        await beendenAmGeaendertenBlatt("Vorhaben-Blatt", Planungsspeicher.vorhabenVerwerfenfrage, speicher, hauptfenster,
                                                        stand: { textfelder(hauptfenster.attachedSheet?.contentView).contains("Geprüft") ? "Geprüft" : "fort" },
                                                        beendet: { beendet }, pruefen)
                    } else {
                        await beendenAmUnveraendertenBlatt("Vorhaben-Blatt", speicher, hauptfenster, beendet: { beendet }, pruefen)
                    }
                }
            }

            await offeneEingabenPruefen(speicher, hauptfenster, beendet: { beendet }, pruefen)

            // ── Kappung und Leeren beim Wechsel ──────────────────────────
            speicher.verlauf.leeren()
            // Echte Handgriffe, jeder ein eigener Schritt: Zellen freischalten
            // trägt keine Kennung und wächst darum nicht zusammen.
            let wochen = speicher.planung?.wochenListe ?? []
            let kurs = speicher.planung?.klassen.first?.id
            if let kurs, wochen.count >= 4 {
                for lauf in 0..<(speicher.verlauf.tiefe + 5) {
                    speicher.zelleFreiSchalten(klasse: kurs, woche: wochen[lauf % wochen.count])
                }
                pruefen(speicher.verlauf.zurueck.count == speicher.verlauf.tiefe,
                        "der Verlauf hält genau \(speicher.verlauf.tiefe) Schritte "
                        + "(\(speicher.verlauf.zurueck.count))")
            }
            speicher.verlauf.leeren()

            // ── Das Sitzplanblatt mit eigenem Verlauf (E82) ───────────────
            if let klasse = speicher.planung?.klassen.first {
                speicher.sitzplanUebernehmen(
                    Sitzplan.anordnen(klasseId: klasse.id, namen: ["Ada", "Alan", "Grace"]))
                speicher.sitzplanOeffnen(klasse: klasse.id)
                for _ in 0..<40 where hauptfenster.attachedSheet == nil {
                    try? await Task.sleep(for: .milliseconds(150))
                }
                if let blatt = hauptfenster.attachedSheet,
                   let flaeche = suchen(blatt.contentView, Sitzplanansicht.self) {
                    pruefen(speicher.sitzplanblattOffen, "das Blatt steht und führt seinen Verlauf")
                    let vorher = flaeche.plan
                    let tisch = vorher.tische[0]
                    @MainActor func maus(_ art: NSEvent.EventType, _ punkt: NSPoint) {
                        guard let ereignis = NSEvent.mouseEvent(
                            with: art, location: punkt, modifierFlags: [],
                            timestamp: ProcessInfo.processInfo.systemUptime,
                            windowNumber: blatt.windowNumber, context: nil, eventNumber: 0,
                            clickCount: 1, pressure: art == .leftMouseDown ? 1 : 0) else { return }
                        NSApp.postEvent(ereignis, atStart: false)
                    }
                    let mitte = flaeche.convert(CGPoint(x: tisch.rahmen.midX, y: tisch.rahmen.midY),
                                                to: nil)
                    // Die Ereignisse gehen durch die Warteschlange der App:
                    // Das Blatt muss vorn sein, und zwischen den Schritten
                    // braucht die Schleife ihren Durchlauf.
                    NSApp.activate(ignoringOtherApps: true)
                    blatt.makeKeyAndOrderFront(nil)
                    blatt.makeFirstResponder(flaeche)
                    try? await Task.sleep(for: .milliseconds(300))
                    maus(.leftMouseDown, mitte)
                    try? await Task.sleep(for: .milliseconds(120))
                    for schritt in 1...4 {
                        maus(.leftMouseDragged,
                             NSPoint(x: mitte.x + CGFloat(schritt) * 16, y: mitte.y))
                        try? await Task.sleep(for: .milliseconds(80))
                    }
                    maus(.leftMouseUp, NSPoint(x: mitte.x + 64, y: mitte.y))
                    try? await Task.sleep(for: .milliseconds(800))
                    NSApp.activate(ignoringOtherApps: true)
                    try? await Task.sleep(for: .milliseconds(400))
                    pruefen(speicher.sitzplanverlauf.zurueck.count == 1,
                            "ein Zug ist ein Schritt (\(speicher.sitzplanverlauf.zurueck.count))")
                    pruefen(eintrag(umschalt: false)?.title
                                == "Widerrufen: " + Schrittname.tischeVerschieben,
                            "im Menü steht „\(eintrag(umschalt: false)?.title ?? "—")“")
                    blatt.makeFirstResponder(flaeche)
                    kuerzel()
                    try? await Task.sleep(for: .milliseconds(600))
                    pruefen(speicher.sitzplanEntwurf?.tische.first?.x == vorher.tische[0].x,
                            "⌘Z legt den Tisch zurück")
                    // ⌘Q mit dem verschobenen Tisch (A105-01): Der Schritt kommt wieder, dann fragt das Beenden.
                    speicher.wiederholen()
                    await pause(400)
                    pruefen(speicher.sitzplanEntwurf?.tische.first?.x != vorher.tische[0].x, "der Tisch steht wieder verschoben")
                    await beendenAmGeaendertenBlatt("Sitzplan-Editor", Planungsspeicher.sitzplanVerwerfenfrage, speicher, hauptfenster,
                                                    stand: { "\(speicher.sitzplanEntwurf?.tische.first?.x ?? -1)" },
                                                    beendet: { beendet }, dialog: { speicher.sitzplanAlsPDFSichern() }, pruefen)
                    pruefen(speicher.sitzplan(fuer: klasse.id)?.tische.first?.x == vorher.tische[0].x,
                            "der gesicherte Sitzplan trägt den alten Stand")
                    speicher.sitzplanOeffnen(klasse: klasse.id)
                    _ = await warten { hauptfenster.attachedSheet != nil && speicher.sitzplanblattOffen }
                    await pause(600)
                    await beendenAmUnveraendertenBlatt("Sitzplan-Editor", speicher, hauptfenster, beendet: { beendet }, pruefen)
                }
                speicher.alleDialogeSchliessen()
                for _ in 0..<40 where hauptfenster.attachedSheet != nil {
                    try? await Task.sleep(for: .milliseconds(150))
                }
                try? await Task.sleep(for: .milliseconds(400))
                pruefen(!speicher.sitzplanblattOffen && speicher.sitzplanverlauf.zurueck.isEmpty,
                        "nach dem Schließen ist der Verlauf des Blatts fort (E85) — Blatt offen: "
                        + "\(speicher.sitzplanblattOffen), Schritte: "
                        + "\(speicher.sitzplanverlauf.zurueck.count), Blatt am Fenster: "
                        + "\(hauptfenster.attachedSheet != nil), Dialog: "
                        + "\(String(describing: speicher.offenerDialog))")
            }
            speicher.appBeenden = wirklichBeenden

            await ende()
        }
    }
}

// ── Das Titelfeld eines Vorhabens und ⌘Q am geänderten Blatt (2.9.9) ──────
extension Widerrufprobe {

    private static func pause(_ millisekunden: Int) async {
        try? await Task.sleep(for: .milliseconds(millisekunden))
    }

    /// Bis etwas gilt, höchstens `frist` Sekunden.
    private static func warten(_ frist: Double = 6, bis gilt: () -> Bool) async -> Bool {
        for _ in 0..<Int(frist * 10) {
            if gilt() { return true }
            await pause(100)
        }
        return gilt()
    }

    private static func kachel(_ ansicht: NSView?) -> Kachelansicht? {
        guard let ansicht else { return nil }
        if let treffer = ansicht as? Kachelansicht, !treffer.isHiddenOrHasHiddenAncestor { return treffer }
        for kind in ansicht.subviews { if let treffer = kachel(kind) { return treffer } }
        return nil
    }

    /// Was in den Textfeldern einer Ansicht steht.
    private static func textfelder(_ ansicht: NSView?) -> [String] {
        guard let ansicht else { return [] }
        return ((ansicht as? NSTextField).map { [$0.stringValue] } ?? []) + ansicht.subviews.flatMap(textfelder)
    }

    /// Eine Taste durch die Warteschlange der App, wie von der Tastatur. Zurück geht es, wenn die App sie verarbeitet und das
    /// Fenster gezeichnet hat, ohne feste Pause (E2310). ⌫ über ein Ereignis des Systems: Ein gebautes `keyEvent` mit diesem
    /// Zeichen löste den Menüpunkt nicht aus (gemessen am 13.12.2026).
    private static func taste(_ zeichen: String, _ code: UInt16, _ flaggen: NSEvent.ModifierFlags = []) async {
        for unten in [true, false] {
            var ereignis: NSEvent?
            if code == 51 {
                ereignis = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: unten).flatMap { $0.flags = []; return NSEvent(cgEvent: $0) }
            } else {
                ereignis = NSEvent.keyEvent(with: unten ? .keyDown : .keyUp, location: .zero, modifierFlags: flaggen,
                                            timestamp: ProcessInfo.processInfo.systemUptime,
                                            windowNumber: NSApp.keyWindow?.windowNumber ?? 0, context: nil, characters: zeichen,
                                            charactersIgnoringModifiers: zeichen, isARepeat: false, keyCode: code)
            }
            if let ereignis { NSApp.postEvent(ereignis, atStart: false) }
        }
        await Ereignisschlange.abgearbeitet(NSApp.keyWindow)
    }

    /// Hört mit, ob ein Kontextmenü aufgeht, und schließt es gleich wieder (R-H1-02). Im offenen Menü käme das Ereignis, auf das
    /// `Ereignisschlange` wartet, nicht an, und der Lauf bliebe stehen.
    @MainActor
    private final class Menuewache: NSObject {
        private(set) var aufgegangen = 0
        /// Der laufende Klick auf ein Auswahlfeld: Das nächste Menü gehört ihm und wird nicht gezählt.
        private var klick: Klick?
        private var klicks = 0

        private struct Klick {
            let nummer: Int
            /// Der Eintrag, der gewählt werden soll; `nil`: nur lesen.
            let waehle: String?
            var weiter: CheckedContinuation<Void, Never>?
            weak var menue: NSMenu?
            var gezeigt: String?
        }

        override init() {
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(gehtAuf), name: NSMenu.didBeginTrackingNotification,
                                                   object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(istZu), name: NSMenu.didEndTrackingNotification,
                                                   object: nil)
        }

        /// Öffnet ein Auswahlfeld mit einem Klick und nennt den Eintrag mit dem Haken, also was es zeigt; `titel` wählt danach einen
        /// anderen. `nil`: Dort ging kein Menü auf, oder ihm fehlt der Haken oder `titel`. Derselbe Weg unter macOS 26 und 27: Ab 27
        /// zeichnet SwiftUI das Auswahlfeld selbst, sein Menü bleibt ein `NSMenu`. Zurück geht es ohne Uhr, mit der Meldung, dass es zu ist, oder wenn die App den Klick
        /// abgearbeitet hat und keins aufging.
        func auswahlfeld(_ fenster: NSWindow, _ punkt: NSPoint, waehle titel: String? = nil) async -> String? {
            klicks += 1
            let nummer = klicks
            await withCheckedContinuation { weiter in
                klick = Klick(nummer: nummer, waehle: titel, weiter: weiter)
                for art in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: art, location: punkt, modifierFlags: [],
                                                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: fenster.windowNumber,
                                                  context: nil, eventNumber: 0, clickCount: 1, pressure: art == .leftMouseDown ? 1 : 0) {
                        NSApp.postEvent(e, atStart: false)
                    }
                }
                Task {
                    await Ereignisschlange.abgearbeitet(fenster)
                    if klick?.nummer == nummer, klick?.menue == nil { weitermachen() }
                }
            }
            let gezeigt = klick?.gezeigt
            klick = nil
            await Ereignisschlange.abgearbeitet(fenster)
            return gezeigt
        }

        private func weitermachen() {
            klick?.weiter?.resume()
            klick?.weiter = nil
        }

        @objc private func istZu(_ nachricht: Notification) {
            guard let zu = nachricht.object as? NSMenu, zu === klick?.menue else { return }
            weitermachen()
        }

        @objc private func gehtAuf(_ nachricht: Notification) {
            guard let offen = nachricht.object as? NSMenu, offen !== NSApp.mainMenu else { return }
            let gewollt = klick?.weiter != nil && klick?.menue == nil
            if gewollt { klick?.menue = offen } else { aufgegangen += 1 }
            nonisolated(unsafe) let menue = offen
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated {
                    if gewollt {
                        let gezeigt = menue.items.first { $0.state == .on }?.title
                        if let titel = self.klick?.waehle {
                            if let stelle = menue.items.firstIndex(where: { $0.title == titel }) {
                                self.klick?.gezeigt = gezeigt
                                menue.performActionForItem(at: stelle)
                            }
                        } else {
                            self.klick?.gezeigt = gezeigt
                        }
                    }
                    menue.cancelTrackingWithoutAnimation()
                }
            }
        }

        func beenden() { NotificationCenter.default.removeObserver(self) }
    }

    /// Wartet ohne Uhr auf Meldungen eines Fensters (R-AB-A01): Gefragt wird gleich und nach jeder Meldung, wenn das Fenster mit ihr
    /// fertig ist. Bleibt sie aus, beendet erst die Grenze des ganzen Laufs die Probe.
    @MainActor
    private final class Fenstermeldung: NSObject {
        private let gilt: @MainActor () -> Bool
        private var weiter: CheckedContinuation<Void, Never>?

        private init(_ gilt: @escaping @MainActor () -> Bool) { self.gilt = gilt }

        static func bis(_ namen: [Notification.Name], _ gilt: @escaping @MainActor () -> Bool) async {
            if gilt() { return }
            let horcher = Fenstermeldung(gilt)
            for name in namen {
                NotificationCenter.default.addObserver(horcher, selector: #selector(gemeldet), name: name, object: nil)
            }
            await withCheckedContinuation { horcher.weiter = $0 }
            NotificationCenter.default.removeObserver(horcher)
        }

        @objc private func gemeldet(_ nachricht: Notification) {
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated {
                    guard self.weiter != nil, self.gilt() else { return }
                    self.weiter?.resume()
                    self.weiter = nil
                }
            }
        }
    }

    /// Im Titelfeld eines Vorhabens gelten ⌘A und ⌫ dem Text, schon bevor etwas getippt ist (N105-01); im Raster bleiben
    /// sie, wie sie sind. ⌘C, ⌘X und ⌘V löst die Probe nicht aus, sie griffen in die Zwischenablage des Macs — sie fragen
    /// dieselbe Regel (`Befehle.schreibt`).
    private static func titelfeldPruefen(_ speicher: Planungsspeicher, _ fenster: NSWindow,
                                         _ pruefen: @MainActor (Bool, String) -> Void) async {
        let alle = speicher.planung?.eintraege.count ?? 0
        guard alle >= 2, let kachel = kachel(fenster.contentView) else {
            pruefen(false, "Titelfeld nicht gemessen: \(alle) Vorhaben, keine Kachel im Raster")
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        fenster.makeKeyAndOrderFront(nil)
        _ = await warten(3) { NSApp.isActive && fenster.isKeyWindow }
        fenster.makeFirstResponder(kachel)  // wählt sein Vorhaben an
        await pause(300)
        let titel = speicher.planung?.eintraege.first { speicher.auswahl.contains($0.id) }?.titel ?? "—"
        await taste("\r", 36, .option)
        _ = await warten(3) { fenster.firstResponder is NSTextView }
        let feld = fenster.firstResponder as? NSTextView
        pruefen(feld?.string == titel && speicher.auswahl.count == 1, "⌥⏎ öffnet das Titelfeld des einen angewählten Vorhabens")
        guard let feld else { return }
        feld.setSelectedRange(NSRange(location: feld.string.utf16.count, length: 0))
        await taste("a", 0, .command)
        pruefen(speicher.auswahl.count == 1 && feld.selectedRange().length == titel.utf16.count,
                "⌘A wählt im Titelfeld den Text, nicht die Vorhaben (N105-01) — angewählt \(speicher.auswahl.count) von \(alle), "
                + "markiert \(feld.selectedRange().length) von \(titel.utf16.count) Zeichen")
        // Nur, wenn der Titel markiert ist: Sonst fragte ⌫ nach dem Löschen aller Vorhaben.
        if speicher.auswahl.count == 1 {
            await taste("\u{7f}", 51)
            pruefen(feld.string.isEmpty && speicher.rueckfrage == nil && speicher.planung?.eintraege.count == alle,
                    "⌫ löscht dort den Text, kein Vorhaben")
        }
        await taste("\u{1b}", 53)
        fenster.makeFirstResponder(nil)
        await pause(300)
        pruefen(speicher.planung?.eintraege.contains { $0.titel == titel } == true, "⎋ lässt den Titel, wie er war")
        if let eines = speicher.planung?.eintraege.first?.id { speicher.anwaehlen(vorhaben: eines) }
        await taste("a", 0, .command)
        pruefen(speicher.auswahl.count == alle, "ohne Textfeld wählt ⌘A alle Vorhaben — \(speicher.auswahl.count) von \(alle)")
        await taste("\u{7f}", 51)
        let gefragt = await warten(3) { speicher.rueckfrage != nil && Pruefstaende.alertfenster() != nil }
        pruefen(gefragt, "und ⌫ fragt nach dem Löschen der Vorhaben")
        if gefragt, let fehlt = await Pruefstaende.vonHandAntworten(speicher, false) {
            pruefen(false, "Knopf „\(fehlt)“ im Alert gefunden")
        }
        _ = await warten(3) { Pruefstaende.alertfenster() == nil }
        pruefen(speicher.planung?.eintraege.count == alle, "„Abbrechen“: Alle Vorhaben sind noch da")
        speicher.auswahlAufheben()
        await pause(300)
    }

    /// Die erste Ansicht einer Art, auf die `gilt` zutrifft.
    private static func finden<T: NSView>(_ ansicht: NSView?, _ gilt: (T) -> Bool) -> T? {
        guard let ansicht else { return nil }
        if let treffer = ansicht as? T, !treffer.isHiddenOrHasHiddenAncestor, gilt(treffer) { return treffer }
        for kind in ansicht.subviews { if let treffer: T = finden(kind, gilt) { return treffer } }
        return nil
    }

    /// Alle Ansichten einer Art, auch in Unteransichten.
    private static func alle<T: NSView>(_ ansicht: NSView?, _ art: T.Type) -> [T] {
        guard let ansicht else { return [] }
        return ((ansicht as? T).map { $0.isHiddenOrHasHiddenAncestor ? [] : [$0] } ?? []) + ansicht.subviews.flatMap { alle($0, art) }
    }

    /// Die Zellen des Stundenplans im Fenster: von oben nach unten, in der Zeile von Montag bis Freitag.
    private static func zellen(_ blatt: NSWindow) -> [(ansicht: Ablagezielansicht, rahmen: NSRect)] {
        alle(blatt.contentView, Ablagezielansicht.self).map { ($0, $0.convert($0.bounds, to: nil)) }.sorted { a, b in
            abs(a.1.midY - b.1.midY) > 1 ? a.1.midY > b.1.midY : a.1.midX < b.1.midX
        }
    }

    /// Das Kontextmenü an einem Punkt des Fensters, ohne es zu öffnen. Gefragt wird wie bei einem Rechtsklick zuerst die getroffene
    /// Ansicht, dann jede weiter außen: In einem `Form` trägt es erst die Hosting-Ansicht.
    static func kontextmenue(_ fenster: NSWindow, _ punkt: NSPoint) -> NSMenu? {
        guard let klick = NSEvent.mouseEvent(with: .rightMouseDown, location: punkt, modifierFlags: [],
                                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: fenster.windowNumber,
                                             context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return nil }
        var ansicht = fenster.contentView?.superview?.hitTest(punkt)
        if ansicht is NSTextField || ansicht is NSTextView { return nil }
        while let diese = ansicht {
            if let menue = diese.menu(for: klick) {
                menue.update()
                return menue
            }
            ansicht = diese.superview
        }
        return nil
    }

    /// „Stunde“ im Unterblatt mit der Maus wählen (E2351): Mit „außerhalb des Zeitrasters“ kommen Beginn und Ende dazu, und das Blatt
    /// wächst mit; zurück in einer Stunde schrumpft es wieder. Beide Male steht alles ohne Rollen da, und das Blatt liegt, wo macOS
    /// jedes hinsetzt: mittig im Hauptfenster, auch wenn es an ⌘K hängt (gemessen unter 26 und 27). ⎋ verwirft die Wahl.
    private static func unterblattPruefen(_ speicher: Planungsspeicher, _ blatt: NSWindow, _ wache: Menuewache,
                                          oeffnen: () async -> Void, _ pruefen: @MainActor (Bool, String) -> Void) async {
        let stand = speicher.planung?.stundenplan
        await oeffnen()
        await Fenstermeldung.bis([NSWindow.didBecomeKeyNotification]) { blatt.attachedSheet?.isKeyWindow == true }
        guard let bogen = blatt.attachedSheet, let haupt = blatt.sheetParent, let plan = stand else {
            pruefen(false, "„Stunde“ im Unterblatt nicht gemessen: kein Unterblatt (E2351)")
            return
        }
        await Ereignisschlange.abgearbeitet(bogen)
        let (stunde, ausserhalb) = (Stundenplantext.rasterzeile(1, in: plan), Stundenplantext.rasterzeile(nil, in: plan))
        /// Was „Stunde“ zeigt; `neu` wählt danach eine andere. Die Zeile steht 38 pt über „Raum“, dem obersten Textfeld, die Wahl rechts.
        @MainActor func stundenwahl(waehle neu: String) async -> String? {
            let felder = alle(bogen.contentView, NSTextField.self).filter(\.isEditable).map { $0.convert($0.bounds, to: nil) }
            guard let raum = felder.max(by: { $0.midY < $1.midY }) else { return nil }
            return await wache.auswahlfeld(bogen, NSPoint(x: raum.maxX - 40, y: raum.midY + 38), waehle: neu)
        }
        /// Höhe des Blatts, Zahl der Felder, wie viel Inhalt unten fehlt (9999, wo kein Rollbereich ist) und wie weit das Blatt neben
        /// der Mitte des Hauptfensters liegt.
        @MainActor func mass() -> (hoehe: CGFloat, felder: Int, fehlt: Int, daneben: CGFloat) {
            let rolle: NSScrollView? = finden(bogen.contentView) { $0.documentView != nil }
            let fehlt = rolle.map { Int((($0.documentView?.frame.height ?? 0) - $0.contentView.bounds.height).rounded(.up)) } ?? 9999
            return (bogen.frame.height, textfelder(bogen.contentView).count, fehlt,
                    abs(bogen.frame.minY - Dialogprobe.unterkanteNachMuster(bogen, in: haupt)))
        }
        @MainActor func schliessen() async {
            await taste("\u{1b}", 53)
            await Fenstermeldung.bis([NSWindow.didEndSheetNotification, NSWindow.didBecomeKeyNotification]) {
                blatt.attachedSheet == nil && blatt.isKeyWindow
            }
            await Ereignisschlange.abgearbeitet(blatt)
        }
        @MainActor func abbrechen(_ grund: String) async {
            await schliessen()
            pruefen(false, "„Stunde“ im Unterblatt nicht gemessen: \(grund) (E2351)")
        }
        let anfang = mass()
        guard anfang.daneben <= 1 else {
            await abbrechen("Es liegt beim Öffnen \(anfang.daneben) pt neben der Mitte des Hauptfensters")
            return
        }
        let vorn = await stundenwahl(waehle: ausserhalb)
        guard vorn == stunde else {
            await abbrechen("Dort steht „\(vorn ?? "kein Menü mit Haken und „\(ausserhalb)“")“ statt „\(stunde)“")
            return
        }
        let bewegt = [NSWindow.didResizeNotification, NSWindow.didMoveNotification]
        await Fenstermeldung.bis(bewegt) { mass().hoehe > anfang.hoehe && mass().fehlt <= 0 && mass().daneben <= 1 }
        await Ereignisschlange.abgearbeitet(bogen)
        let aussen = mass()
        let dann = await stundenwahl(waehle: stunde)
        guard dann == ausserhalb else {
            await abbrechen("Nach der Wahl steht dort „\(dann ?? "kein Menü mit Haken und „\(stunde)“")“ statt „\(ausserhalb)“")
            return
        }
        await Fenstermeldung.bis(bewegt) { mass().hoehe == anfang.hoehe && mass().daneben <= 1 }
        await Ereignisschlange.abgearbeitet(bogen)
        let ende = mass()
        await schliessen()
        pruefen(aussen.felder == anfang.felder + 2 && ende.felder == anfang.felder && aussen.hoehe > anfang.hoehe
                && ende.hoehe == anfang.hoehe && [anfang, aussen, ende].allSatisfy { $0.fehlt <= 0 && $0.daneben <= 1 }
                && blatt.attachedSheet == nil && speicher.planung?.stundenplan == stand,
                "„Stunde“ im Unterblatt: „\(ausserhalb)“ und zurück. Höhe \(Int(anfang.hoehe)) → \(Int(aussen.hoehe)) → \(Int(ende.hoehe)), "
                + "Felder \(anfang.felder) → \(aussen.felder) → \(ende.felder), unten fehlen "
                + "\([anfang, aussen, ende].map { "\($0.fehlt)" }.joined(separator: ", ")) pt, neben "
                + "der Mitte des Hauptfensters \([anfang, aussen, ende].map { "\($0.daneben)" }.joined(separator: ", ")) pt, "
                + "⎋ verwirft (\(speicher.planung?.stundenplan == stand)) (E2351)")
    }

    /// Einen Eintrag im Raster ziehen und ablegen (E2304). Der Zug beginnt mit Mausereignissen an der Kachel, wie von Hand. Statt der
    /// Sitzung von macOS, die an der echten Maus hinge, hält die Probe fest, was SwiftUI ihr mitgibt, und legt genau das in jeder
    /// Zelle ab. Nicht gemessen ist damit nur, was zwischen beidem macOS tut.
    private static func ziehenPruefen(_ speicher: Planungsspeicher, _ blatt: NSWindow, ab punkt: NSPoint,
                                      _ pruefen: @MainActor (Bool, String) -> Void) async {
        guard let eintrag = speicher.planung?.stundenplan.zelle(plan: 0, tag: .freitag, stunde: 1).first else {
            pruefen(false, "Ziehen nicht gemessen: kein Eintrag am Freitag (E2304)")
            return
        }
        Zugmitschrift.letzter = nil
        Zugmitschrift.umschalten()
        @MainActor func maus(_ art: NSEvent.EventType, _ weg: CGFloat) async {
            if let e = NSEvent.mouseEvent(with: art, location: NSPoint(x: punkt.x - weg, y: punkt.y - weg / 2), modifierFlags: [],
                                          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: blatt.windowNumber,
                                          context: nil, eventNumber: 0, clickCount: 1, pressure: art == .leftMouseUp ? 0 : 1) {
                NSApp.postEvent(e, atStart: false)
            }
            await Ereignisschlange.durchlauf()
        }
        await maus(.leftMouseDown, 0)
        for weg in [2, 5, 9, 15, 24, 36, 50] as [CGFloat] { await maus(.leftMouseDragged, weg) }
        _ = await warten(2) { Zugmitschrift.letzter != nil }
        await maus(.leftMouseUp, 50)
        await Ereignisschlange.abgearbeitet(blatt)
        Zugmitschrift.umschalten()
        guard let zug = Zugmitschrift.letzter, let schreiber = zug.stuecke.first?.item as? any NSPasteboardWriting else {
            pruefen(false, "Ziehen an der Kachel beginnt keinen Zug (E2304)")
            return
        }
        let ablage = NSPasteboard(name: NSPasteboard.Name("Ziehprobe-\(UUID().uuidString)"))
        defer { ablage.releaseGlobally() }
        ablage.clearContents()
        ablage.writeObjects([schreiber])
        let arten = zug.quelle.draggingSession(zug.sitzung, sourceOperationMaskFor: .withinApplication)
        let bild = zug.stuecke.first?.draggingFrame.size ?? .zero
        let bildteile = zug.stuecke.first?.imageComponents?.count ?? 0
        let typen = ablage.types?.map(\.rawValue) ?? []
        let traegt = zug.stuecke.count == 1 && typen.contains(UTType.stundenplaneintrag.identifier)
        let sichtbar = bild.width > 60 && bild.height > 15
        let nichtsOffen = speicher.unterrichtsstundeFuer == nil && blatt.attachedSheet == nil
        let bewegen = arten.contains(.move)
        let draussen = zug.quelle.draggingSession(zug.sitzung, sourceOperationMaskFor: .outsideApplication)
        let gemerkt = speicher.gezogeneUnterrichtsstunde == eintrag
        pruefen(traegt && sichtbar && nichtsOffen && gemerkt && bewegen && draussen.isEmpty,
                "Ziehen an der Kachel beginnt einen Zug mit dem Eintrag (\(traegt)): \(typen.joined(separator: ", ")); Bild "
                + "\(Int(bild.width)) × \(Int(bild.height)) aus \(bildteile) Teilen, gemerkt (\(gemerkt)), Bewegen erlaubt "
                + "(\(bewegen)), außerhalb der App nichts erlaubt (\(draussen.isEmpty), \(draussen.rawValue)), nichts öffnet sich "
                + "(\(nichtsOffen)) (E2304)")

        // In jede Zelle legen: von oben nach unten die 1. Stunde und „außerhalb“, von links nach rechts Montag bis Freitag.
        func ort(_ ansicht: NSView) -> NSPoint {
            ansicht.convert(NSPoint(x: ansicht.bounds.midX, y: ansicht.bounds.midY), to: nil)
        }
        @MainActor func ziele() -> [NSView] { zellen(blatt).map(\.ansicht).filter { !$0.registeredDraggedTypes.isEmpty } }
        let anfang = speicher.planung?.stundenplan
        var (richtig, falsch) = (0, [String]())
        let zahl = ziele().count
        for stelle in 0..<min(zahl, 10) {
            let (tag, stunde) = (Wochentag.allCases[stelle % 5], stelle < 5 ? 1 : nil)
            // Was der Speicher allein aus demselben Griff machte.
            speicher.unterrichtsstundeVerschieben(eintrag, nach: tag, stunde: stunde)
            let soll = speicher.planung?.stundenplan
            if soll != anfang { speicher.widerrufen() }
            await Ereignisschlange.abgearbeitet(blatt)
            guard speicher.planung?.stundenplan == anfang, ziele().count == zahl else {
                falsch.append("\(tag.kurz) \(stunde ?? 0): Ausgangsstand fehlt")
                break
            }
            let ziel = ziele()[stelle]
            let info = Ablageattrappe(fenster: blatt, ort: ort(ziel), ablage: ablage, arten: arten, quelle: zug.quelle)
            // Je Zelle ein neuer Zug: Was sich die App beim Anfassen gemerkt hat, verbraucht das Ablegen.
            speicher.gezogeneUnterrichtsstunde = eintrag
            let antwort = (ziel.draggingEntered(info), ziel.draggingUpdated(info))
            await Ereignisschlange.abgearbeitet(blatt)
            // Sonst bliebe das Bild nach dem Loslassen über dem Raster stehen (E2308).
            let bereit = ziel.prepareForDragOperation(info)
            let bildBleibt = info.animatesToDestination
            let abgelegt = bereit && ziel.performDragOperation(info)
            ziel.concludeDragOperation(info)
            (ziel as any NSDraggingDestination).draggingEnded?(info)
            await Ereignisschlange.abgearbeitet(blatt)
            // „Abgelegt“ nur, wenn sich etwas ändert, nicht in der eigenen Zelle und nicht, wo das Vorhaben schon steht.
            if speicher.planung?.stundenplan == soll, abgelegt == (soll != anfang), arten.contains(antwort.1), !bildBleibt {
                richtig += 1
            } else {
                falsch.append("\(tag.kurz) \(stunde ?? 0): \(antwort.0.rawValue)/\(antwort.1.rawValue), abgelegt \(abgelegt), Bild bleibt \(bildBleibt)")
            }
            if speicher.planung?.stundenplan != anfang { speicher.widerrufen() }
        }
        zug.quelle.draggingSession?(zug.sitzung, endedAt: .zero, operation: .move)
        await Ereignisschlange.abgearbeitet(blatt)
        let abweichend = falsch.isEmpty ? "" : ", anders " + falsch.joined(separator: "; ")
        let wieVorher = speicher.planung?.stundenplan == anfang
        pruefen(zahl == 10 && richtig == 10 && wieVorher,
                "Abgelegt in \(zahl) Zellen: \(richtig) wie im Speicher\(abweichend), danach steht der Stundenplan wie vorher "
                + "(\(wieVorher)) (E2304)")
    }

    /// Eine Uhrzeit in ein Feld tippen, das Alte ganz ersetzt. Das Feld behält die Schreibmarke.
    private static func uhrzeitTippen(_ uhrzeit: String, _ blatt: NSWindow, _ feld: NSTextField) async {
        blatt.makeFirstResponder(feld)
        await Ereignisschlange.abgearbeitet(blatt)
        (blatt.firstResponder as? NSTextView)?.selectAll(nil)
        let codes: [Character: UInt16] = ["0": 29, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25, ":": 47]
        for zeichen in uhrzeit { await taste(String(zeichen), codes[zeichen] ?? 0, zeichen == ":" ? .shift : []) }
        await Ereignisschlange.abgearbeitet(blatt)
    }

    /// Steht in „Beginn“ eine unlesbare Uhrzeit und ist das Feld verlassen, gelten ⌘Z und ⇧⌘Z trotzdem dem Stundenplan (F109-01). Die
    /// unlesbare bleibt dabei stehen (E2292).
    private static func unlesbarPruefen(_ speicher: Planungsspeicher, _ blatt: NSWindow, _ beginn: NSTextField, wiederholen: () -> Bool,
                                        _ pruefen: @MainActor (Bool, String) -> Void) async {
        @MainActor func stunde() -> Stundenplan.Stunde? { speicher.planung?.stundenplan.stunden.first }
        guard let vorher = stunde(),
              let ende: NSTextField = finden(blatt.contentView, { $0.isEditable && $0 !== beginn && $0.stringValue == vorher.ende.text }) else {
            pruefen(false, "⌘Z neben „25:99“ nicht gemessen: keine Stunde oder kein Feld für das Ende (F109-01)")
            return
        }
        await uhrzeitTippen("25:99", blatt, beginn)
        await taste("\t", 48)
        await uhrzeitTippen("08:40", blatt, ende)
        await taste("\r", 36)
        await Ereignisschlange.abgearbeitet(blatt)
        @MainActor func lage() -> String { "\(stunde()?.ende.text ?? "—") / \(ende.stringValue) / \(beginn.stringValue)" }
        let getippt = lage()
        await taste("z", 6, .command)
        await Ereignisschlange.abgearbeitet(blatt)
        let zurueck = lage()
        _ = wiederholen()
        await Ereignisschlange.abgearbeitet(blatt)
        let wieder = lage()
        let (neu, alt) = ("08:40 / 08:40 / 25:99", "\(vorher.ende.text) / \(vorher.ende.text) / 25:99")
        pruefen(getippt == neu && zurueck == alt && wieder == neu && stunde()?.beginn == vorher.beginn,
                "„25:99“ in „Beginn“, ⇥, „08:40“ in „Ende“, ⏎ (Planung / Feld / „Beginn“): \(getippt), nach ⌘Z \(zurueck), nach ⇧⌘Z "
                + "\(wieder), erwartet \(neu) → \(alt) → \(neu) (F109-01)")
        await uhrzeitTippen(vorher.beginn.text, blatt, beginn)
        await taste("\t", 48)
        while speicher.planung?.stundenplan.stunden.first != vorher, speicher.kannWiderrufen { speicher.widerrufen() }
        await Ereignisschlange.abgearbeitet(blatt)
    }

    /// Ein Kontextmenü lässt dem Feld die Schreibmarke. Eine getippte Uhrzeit gilt trotzdem, ehe „Bearbeiten …“, Eintragen oder
    /// Entfernen wirkt (F109-05).
    private static func menuePruefen(_ speicher: Planungsspeicher, _ blatt: NSWindow, _ feld: NSTextField, _ punkt: NSPoint,
                                     klasse: String, _ pruefen: @MainActor (Bool, String) -> Void) async {
        guard let anfang = speicher.planung?.stundenplan else { return }
        @MainActor func beginn() -> String { speicher.planung?.stundenplan.stunden.first?.beginn.text ?? "—" }
        @MainActor func griff(_ stelle: Int) -> NSMenuItem? {
            kontextmenue(blatt, punkt)?.items.filter { !$0.isSeparatorItem }.dropFirst(stelle).first
        }
        for (stelle, name) in ["Bearbeiten …", "Weiteres wiederkehrendes Vorhaben", "Wiederkehrendes Vorhaben entfernen"].enumerated() {
            await uhrzeitTippen("07:50", blatt, feld)
            guard let eintrag = griff(stelle), eintrag.title == name, let menue = eintrag.menu else {
                pruefen(false, "„\(name)“ mit getippter Uhrzeit nicht gemessen: kein solcher Menüpunkt (F109-05)")
                continue
            }
            let davor = beginn()
            var ziel: NSMenuItem? = eintrag
            if let unter = eintrag.submenu {
                unter.delegate?.menuNeedsUpdate?(unter)
                unter.update()
                ziel = unter.items.first { $0.isEnabled && !$0.isSeparatorItem }
                if let ziel { unter.performActionForItem(at: unter.index(of: ziel)) }
            } else {
                menue.performActionForItem(at: menue.index(of: eintrag))
            }
            let gleich = beginn()
            await Ereignisschlange.abgearbeitet(blatt)
            let gewirkt = switch stelle {
            case 0: speicher.unterrichtsstundeFuer?.eintrag.klasseId == klasse
            case 1: (speicher.planung?.stundenplan.plaene.first?.eintraege.count ?? 0) > (anfang.plaene.first?.eintraege.count ?? 0)
            default: (speicher.planung?.stundenplan.plaene.first?.eintraege.count ?? 0) < (anfang.plaene.first?.eintraege.count ?? 0)
            }
            if stelle == 0, gewirkt {
                await Fenstermeldung.bis([NSWindow.didBecomeKeyNotification]) { blatt.attachedSheet?.isKeyWindow == true }
                await taste("\u{1b}", 53)
                await Fenstermeldung.bis([NSWindow.didEndSheetNotification, NSWindow.didBecomeKeyNotification]) {
                    blatt.attachedSheet == nil && blatt.isKeyWindow
                }
            }
            pruefen(ziel != nil && gewirkt && davor != "07:50" && gleich == "07:50",
                    "„07:50“ getippt, dann im Kontextmenü „\(name)“\(stelle == 1 ? " → „\(ziel?.title ?? "—")“" : ""): davor in der Planung "
                    + "„\(davor)“, danach „\(gleich)“, gewirkt \(gewirkt) (F109-05)")
            blatt.makeFirstResponder(nil)
            await Ereignisschlange.abgearbeitet(blatt)
            while speicher.planung?.stundenplan != anfang, speicher.kannWiderrufen { speicher.widerrufen() }
            await Ereignisschlange.abgearbeitet(blatt)
        }
    }

    /// Das Zeitraster ausfüllen (E2371): Wer unten auf der Seite steht, bleibt dort. „Stunde hinzufügen“ bleibt unter dem Mauszeiger, die
    /// neue Zeile erscheint darüber, und eine Uhrzeit mit ⇥ oder ⏎ bewegt nichts.
    private static func rollenPruefen(_ speicher: Planungsspeicher, _ blatt: NSWindow,
                                      _ pruefen: @MainActor (Bool, String) -> Void) async {
        guard let anfang = speicher.planung?.stundenplan,
              let rolle: NSScrollView = finden(blatt.contentView, { $0.frame.width > 500 && $0.documentView != nil }) else {
            pruefen(false, "Rollen im Zeitraster nicht gemessen: kein Rollbereich (E2371)")
            return
        }
        @MainActor func stunden() -> [Stundenplan.Stunde] { speicher.planung?.stundenplan.stunden ?? [] }
        /// Beginn und Ende der letzten Zeile, mit ihrer Höhe im Fenster: Daran hängt der Knopf darunter.
        @MainActor func letzteZeile() -> (beginn: NSTextField, ende: NSTextField, y: Int)? {
            let felder = alle(blatt.contentView, NSTextField.self).filter { $0.isEditable && Uhrzeit(eingabe: $0.stringValue) != nil }
                .map { ($0, $0.convert($0.bounds, to: nil)) }
            guard let unten = felder.map(\.1.midY).min() else { return nil }
            let zeile = felder.filter { abs($0.1.midY - unten) < 1 }.sorted { $0.1.midX < $1.1.midX }
            return zeile.count == 2 ? (zeile[0].0, zeile[1].0, Int(unten.rounded())) : nil
        }
        /// „oben 50, unten 0, Zeile 136“: wie weit gerollt ist, was unten fehlt, wo die letzte Zeile steht.
        @MainActor func lage() -> String {
            let sichtbar = rolle.contentView.bounds
            return "\(Int(sichtbar.minY.rounded()))/\(Int(((rolle.documentView?.frame.height ?? 0) - sichtbar.maxY).rounded()))/\(letzteZeile()?.y ?? 0)"
        }
        @MainActor func ansEnde() async {
            rolle.contentView.scroll(to: NSPoint(x: 0, y: max(0, (rolle.documentView?.frame.height ?? 0) - rolle.contentView.bounds.height)))
            rolle.reflectScrolledClipView(rolle.contentView)
            await Ereignisschlange.abgearbeitet(blatt)
        }
        @MainActor func klicken(_ punkt: NSPoint) async {
            for art in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(with: art, location: punkt, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                              windowNumber: blatt.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                                              pressure: art == .leftMouseDown ? 1 : 0) { NSApp.postEvent(e, atStart: false) }
                await Ereignisschlange.durchlauf()
            }
            await Ereignisschlange.abgearbeitet(blatt)
        }
        blatt.makeFirstResponder(nil)
        // So viele Stunden, dass die Seite länger ist als das Blatt.
        while stunden().count < 5 { speicher.rasterstundeHinzufuegen() }
        await Ereignisschlange.abgearbeitet(blatt)
        await ansEnde()
        // „Stunde hinzufügen“ steht unter der letzten Zeile. Wie weit, sagt der erste Klick, der eine Stunde bringt.
        let x = rolle.convert(rolle.bounds, to: nil).minX + 100
        var abstand = 0
        for versuch in stride(from: 30, through: 65, by: 5) where abstand == 0 {
            let davor = stunden().count
            await klicken(NSPoint(x: x, y: CGFloat((letzteZeile()?.y ?? 0) - versuch)))
            if stunden().count == davor + 1 { abstand = versuch }
        }
        guard abstand > 0 else {
            pruefen(false, "Rollen im Zeitraster nicht gemessen: „Stunde hinzufügen“ nicht getroffen, \(lage()) (E2371)")
            return
        }
        // Zuletzt mit einer Warnzeile, die erst der Klick auflöst, wie nach einer Pause: neuer Beginn hinter dem alten Ende, dann das
        // Ende getippt. Die Seite wird beim Drücken eine Zeile kürzer (BV-R-03).
        for art in ["", "Uhrzeit getippt, dann ", "Uhrzeit getippt, die Warnzeile geht, dann "] {
            let (getippt, mitWarnung) = (!art.isEmpty, art.contains("Warnzeile"))
            var warnzeile = 0
            @MainActor func warnen() async {
                guard mitWarnung, let zeile = letzteZeile(), let letzte = stunden().last else { return }
                let davor = rolle.documentView?.frame.height ?? 0
                await uhrzeitTippen(Uhrzeit(minuten: letzte.ende.minuten + 5).text, blatt, zeile.beginn)
                await taste("\t", 48)
                await Ereignisschlange.abgearbeitet(blatt)
                warnzeile = Int(((rolle.documentView?.frame.height ?? 0) - davor).rounded())
                await ansEnde()
            }
            await ansEnde()
            var lagen = [lage()]
            var steht = true
            let knopf = NSPoint(x: x, y: CGFloat((letzteZeile()?.y ?? 0) - abstand))
            for _ in 1...2 {
                await warnen()
                let (davor, zeile) = (stunden(), letzteZeile())
                var neu = davor.last?.ende
                // Die Uhrzeit steht noch im Feld, wenn der Klick kommt.
                if getippt, let zeile, let letzte = davor.last {
                    neu = Uhrzeit(minuten: letzte.beginn.minuten + 40)
                    await uhrzeitTippen(neu?.text ?? "", blatt, zeile.ende)
                }
                await klicken(knopf)
                lagen.append(lage())
                let danach = stunden()
                if danach.count != davor.count + 1 || danach.dropLast().last?.ende != neu || abs((letzteZeile()?.y ?? 0) - (zeile?.y ?? 0) + warnzeile) > 2
                    || mitWarnung != (warnzeile > 10) {
                    steht = false
                    await ansEnde()
                }
            }
            pruefen(steht, "\(art)„Stunde hinzufügen“ zweimal an derselben Stelle (gerollt / fehlt unten / "
                    + "letzte Zeile): \(lagen.joined(separator: " → ")), Stunden \(stunden().count) (E2371)")
        }
        for (name, zeichen, code) in [("⇥", "\t", UInt16(48)), ("⏎", "\r", 36)] {
            await ansEnde()
            guard let zeile = letzteZeile(), let letzte = stunden().last else {
                pruefen(false, "letzte Zeile mit \(name) nicht gemessen: keine Zeile (E2371)")
                break
            }
            let davor = lage()
            let (beginn, ende) = (Uhrzeit(minuten: letzte.beginn.minuten + 1), Uhrzeit(minuten: letzte.ende.minuten + 1))
            await uhrzeitTippen(beginn.text, blatt, zeile.beginn)
            await taste(zeichen, code)
            await Ereignisschlange.abgearbeitet(blatt)
            let nachBeginn = lage()
            await uhrzeitTippen(ende.text, blatt, zeile.ende)
            await taste(zeichen, code)
            await Ereignisschlange.abgearbeitet(blatt)
            let nachEnde = lage()
            let wo = ((blatt.firstResponder as? NSTextView)?.delegate as? NSTextField).map { "Feld „\($0.stringValue)“" }
                ?? blatt.firstResponder.map { String(describing: type(of: $0)) } ?? "nirgends"
            pruefen(nachBeginn == davor && nachEnde == davor && stunden().last?.beginn == beginn && stunden().last?.ende == ende,
                    "letzte Zeile mit \(name) ausgefüllt: \(davor), nach „Beginn“ \(nachBeginn), nach „Ende“ \(nachEnde), die Schreibmarke "
                    + "danach: \(wo) (E2371)")
        }
        blatt.makeFirstResponder(nil)
        await Ereignisschlange.abgearbeitet(blatt)
        while speicher.planung?.stundenplan != anfang, speicher.kannWiderrufen { speicher.widerrufen() }
        await Ereignisschlange.abgearbeitet(blatt)
        rolle.contentView.scroll(to: .zero)
        rolle.reflectScrolledClipView(rolle.contentView)
        await Ereignisschlange.abgearbeitet(blatt)
    }

    /// Die Seite „Stundenplan“ in ⌘K (E2302): ⌘Z nimmt dort den letzten Schritt am Stundenplan zurück, ⇧⌘Z bringt ihn wieder, auch
    /// aus einem Uhrzeitfeld heraus, in dem nichts getippt ist. Getipptes nimmt das Feld selbst zurück. Auf „Klassen/Kurse“ ruht
    /// der Verlauf wie bisher.
    private static func stundenplanPruefen(_ speicher: Planungsspeicher, _ fenster: NSWindow, wiederholen: () -> Bool,
                                           _ pruefen: @MainActor (Bool, String) -> Void) async {
        @MainActor func titel() -> String { Menuetitel.eintrag(umschalt: false)?.title ?? "—" }
        @MainActor func beginn() -> String { speicher.planung?.stundenplan.stunden.first?.beginn.text ?? "—" }
        let wache = Menuewache()
        defer { wache.beenden() }
        speicher.verlauf.leeren()
        let anfang = speicher.planung?.stundenplan
        while speicher.planung?.stundenplan.stunden.isEmpty == false { speicher.letzteRasterstundeEntfernen() }
        speicher.rasterstundeHinzufuegen()
        speicher.offenerDialog = .klassen
        @MainActor func leisteIn(_ w: NSWindow?) -> NSTableView? {
            finden(w?.contentView, { $0.identifier?.rawValue == "Seitenleiste" && $0.numberOfRows == 3 })
        }
        _ = await warten { leisteIn(fenster.attachedSheet) != nil }
        await Ereignisschlange.abgearbeitet(fenster.attachedSheet)
        guard let klasse = speicher.planung?.klassen.first?.id, let blatt = fenster.attachedSheet,
              let leiste = leisteIn(blatt) else {
            pruefen(false, "⌘Z auf „Stundenplan“ nicht gemessen: keine Zeile, kein Blatt oder keine Leiste")
            return
        }
        /// Eine Zeile der Leiste wählen, per Klick wie von Hand.
        @MainActor func waehlen(_ zeile: Int) async {
            let r = leiste.rect(ofRow: zeile)
            let punkt = leiste.convert(NSPoint(x: r.midX, y: r.midY), to: nil)
            for art in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(with: art, location: punkt, modifierFlags: [],
                                              timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: blatt.windowNumber,
                                              context: nil, eventNumber: 0, clickCount: 1, pressure: art == .leftMouseDown ? 1 : 0) {
                    NSApp.postEvent(e, atStart: false)
                }
                await Ereignisschlange.durchlauf()
            }
            _ = await warten(3) { leiste.selectedRow == zeile && speicher.stundenplanseiteOffen == (zeile == 2) }
            await Ereignisschlange.abgearbeitet(blatt)
        }
        NSApp.activate(ignoringOtherApps: true)
        blatt.makeKeyAndOrderFront(nil)
        _ = await warten(3) { NSApp.isActive && blatt.isKeyWindow }

        // Beim Öffnen steht „Klassen/Kurse“ vorn: Der Verlauf ruht. Ohne Schreibmarke, sonst gälte ⌘Z ohnehin dem Feld.
        blatt.makeFirstResponder(nil)
        await taste("z", 6, .command)
        await Ereignisschlange.abgearbeitet(blatt)
        pruefen(titel() == "Widerrufen" && speicher.planung?.stundenplan.stunden.count == 1,
                "auf „Klassen/Kurse“ ruht der Verlauf: „\(titel())“, \(speicher.planung?.stundenplan.stunden.count ?? -1) Stunde")

        await waehlen(2)
        speicher.unterrichtsstundeEintragen(klasse: klasse, tag: .freitag, lage: .stunde(1))
        await Ereignisschlange.abgearbeitet(blatt)
        let eingetragen = speicher.planung?.stundenplan
        let titelMit = titel()
        await taste("z", 6, .command)
        _ = await warten(2) { speicher.planung?.stundenplan != eingetragen }
        let zurueck = speicher.planung?.stundenplan.plaene.first?.eintraege.contains { $0.klasseId == klasse && $0.lage == .stunde(1) } == false
        await Ereignisschlange.abgearbeitet(blatt)
        _ = wiederholen()
        _ = await warten(2) { speicher.planung?.stundenplan == eingetragen }
        pruefen(titelMit == "Widerrufen: " + Schrittname.unterrichtsstundeEintragen && zurueck
                && speicher.planung?.stundenplan == eingetragen && fenster.attachedSheet === blatt,
                "auf „Stundenplan“ nimmt ⌘Z den Eintrag zurück (\(zurueck)), ⇧⌘Z bringt ihn wieder "
                + "(\(speicher.planung?.stundenplan == eingetragen)), im Menü „\(titelMit)“, das Blatt steht")

        // Ein zweiter Plan (B10): Anlegen, ⌘Z und ⇧⌘Z sind je ein Schritt, und die Seite zeigt danach den Plan, um den es ging.
        // Gelesen am Haken im Menü der Wahl „Plan“: Ihre Zeile steht 92 pt über der obersten Zeile des Rasters, die Wahl rechts.
        // Was das geschlossene Auswahlfeld zeichnet, ist damit nicht geprüft.
        @MainActor func gezeigterPlan() async -> String {
            await Ereignisschlange.abgearbeitet(blatt)
            guard let zelle = zellen(blatt).dropFirst(4).first?.rahmen else { return "kein Raster" }
            return await wache.auswahlfeld(blatt, NSPoint(x: zelle.maxX - 40, y: zelle.maxY + 92)) ?? "kein Menü mit Haken"
        }
        if let start = speicher.planung?.start.montagDerWoche {
            let (erster, zweiter) = ("ab " + start.deutsch, "ab " + start.plus(tage: 7).deutsch)
            // Gleich nach ⇧⌘Z hat die Seite den Schritt davor noch nicht gezeichnet; sie sähe sonst beide als einen.
            await Ereignisschlange.abgearbeitet(blatt)
            speicher.planAnlegen(ab: start.plus(tage: 7))
            let (angelegt, titelPlan) = (await gezeigterPlan(), titel())
            // Zu „Klassen/Kurse“ und zurück: Der gezeigte Plan bleibt (E2346).
            await waehlen(0)
            let ohneSeite = await gezeigterPlan()
            await waehlen(2)
            let nachDerLeiste = await gezeigterPlan()
            pruefen(ohneSeite == "kein Raster" && nachDerLeiste == zweiter,
                    "Der gewählte Plan bleibt beim Wechsel der Leiste: „\(angelegt)“, auf „Klassen/Kurse“ „\(ohneSeite)“, zurück "
                    + "„\(nachDerLeiste)“ (E2346)")
            await taste("z", 6, .command)
            let (fort, plaene) = (await gezeigterPlan(), speicher.planung?.stundenplan.plaene.count ?? 0)
            _ = wiederholen()
            let wieder = await gezeigterPlan()
            speicher.planLoeschen(1)
            let geloescht = await gezeigterPlan()
            // Zweimal ⌘Z: der gelöschte steht wieder da, dann ist der Verlauf wie vor dem Anlegen. Die Fälle danach zählen darauf.
            var zurueck: [String] = []
            for _ in 0..<2 {
                await taste("z", 6, .command)
                zurueck.append(await gezeigterPlan())
            }
            pruefen(titelPlan == "Widerrufen: " + Schrittname.planAnlegen && angelegt == zweiter && fort == erster && plaene == 1
                    && wieder == zweiter && geloescht == erster && zurueck == [zweiter, erster]
                    && speicher.planung?.stundenplan == eingetragen,
                    "Neuer Plan: die Seite zeigt „\(angelegt)“, nach ⌘Z „\(fort)“ (\(plaene) Plan), nach ⇧⌘Z „\(wieder)“, gelöscht "
                    + "„\(geloescht)“, zweimal ⌘Z „\(zurueck.joined(separator: "“, „"))“; im Menü „\(titelPlan)“")
        } else {
            pruefen(false, "Neuer Plan nicht gemessen: keine Planung")
        }

        // Der Eintrag mit der Maus (E2303): Ein einfacher Klick öffnet nichts, ein Doppelklick „Bearbeiten …“. Wo er steht, sagt sein
        // Kontextmenü: Die Probe fragt es Punkt für Punkt ab, von oben nach unten, ohne es zu öffnen.
        @MainActor func klick(_ art: NSEvent.EventType, _ punkt: NSPoint, _ zaehler: Int) -> NSEvent? {
            NSEvent.mouseEvent(with: art, location: punkt, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: blatt.windowNumber, context: nil, eventNumber: 0, clickCount: zaehler,
                               pressure: art == .leftMouseUp ? 0 : 1)
        }
        @MainActor func eintragspunkt() -> NSPoint? {
            guard let rahmen = blatt.contentView?.superview else { return nil }
            for y in stride(from: rahmen.bounds.maxY - 20, to: 20, by: -10) {
                for x in stride(from: leiste.convert(leiste.bounds, to: nil).maxX + 20, to: rahmen.bounds.maxX, by: 30) {
                    let punkt = NSPoint(x: x, y: y)
                    if kontextmenue(blatt, punkt)?.items.first?.title == "Bearbeiten …" { return punkt }
                }
            }
            return nil
        }
        @MainActor func klicken(_ punkt: NSPoint, _ klicks: Int) async {
            for n in 1...klicks {
                for art in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = klick(art, punkt, n) { NSApp.postEvent(e, atStart: false) }
                    await Ereignisschlange.durchlauf()
                }
            }
            await Ereignisschlange.abgearbeitet(blatt)
        }
        // Gleich nach ⇧⌘Z steht der Eintrag noch nicht wieder auf der Seite: Erst zeichnen lassen, sonst träfe die Suche einen anderen.
        await Ereignisschlange.abgearbeitet(blatt)
        let punkt = eintragspunkt()
        if let punkt {
            let stand = speicher.planung?.stundenplan
            await klicken(punkt, 2)
            _ = await warten(3) { blatt.attachedSheet != nil }
            let offen = speicher.unterrichtsstundeFuer?.eintrag
            let unterblatt = blatt.attachedSheet != nil
            // Ohne Unterblatt schlösse ⎋ das ganze Blatt (E2172).
            if unterblatt { await taste("\u{1b}", 53) }
            _ = await warten(3) { blatt.attachedSheet == nil }
            pruefen(unterblatt && offen?.klasseId == klasse && offen?.tag == .freitag && offen?.lage == .stunde(1)
                    && blatt.attachedSheet == nil && speicher.unterrichtsstundeFuer == nil && speicher.planung?.stundenplan == stand,
                    "Ein Doppelklick auf den Eintrag öffnet „Bearbeiten …“ (\(unterblatt)) für diesen Eintrag "
                    + "(\(offen.map { "\($0.tag.kurz), \($0.lage)" } ?? "keiner"), erwartet Fr, 1. Stunde), ⎋ schließt es ohne Änderung (E2303)")
            await Ereignisschlange.abgearbeitet(blatt)
            await unterblattPruefen(speicher, blatt, wache, oeffnen: { await klicken(punkt, 2) }, pruefen)
            await ziehenPruefen(speicher, blatt, ab: punkt, pruefen)
            // Der einfache Klick zuletzt: Vor einem Doppelklick zählte SwiftUI ihn mit, und dazwischen hülfe nur eine Uhr. Bis zum
            // Tippen der Uhrzeit darf nichts aufgehen, auch nicht verspätet.
            await klicken(punkt, 1)
        } else {
            pruefen(false, "Doppelklick auf den Eintrag und Ziehen nicht gemessen: Kein Punkt des Blatts zeigt sein Kontextmenü "
                    + "(E2303, E2304)")
        }

        // Eine Uhrzeit tippen, ⇥ ins nächste Feld, dann ⌘Z: Es gilt der Uhrzeit, nicht dem leeren Verlauf des nächsten Felds.
        let alt = beginn()
        if let feld: NSTextField = finden(blatt.contentView, { $0.isEditable && $0.stringValue == alt }) {
            blatt.makeFirstResponder(feld)
            await Ereignisschlange.abgearbeitet(blatt)
            (blatt.firstResponder as? NSTextView)?.selectAll(nil)
            for (zeichen, code) in [("0", 29), ("7", 26), (":", 47), ("4", 21), ("1", 18)] as [(String, UInt16)] {
                await taste(zeichen, code, zeichen == ":" ? .shift : [])
            }
            await Ereignisschlange.abgearbeitet(blatt)
            let getippt = (blatt.firstResponder as? NSTextView)?.string ?? "—"
            await taste("\t", 48)
            _ = await warten(2) { beginn() == "07:41" }
            await Ereignisschlange.abgearbeitet(blatt)
            let neu = beginn()
            let naechstes = blatt.firstResponder as? NSTextView
            let imFeld = naechstes.map { "„\($0.string)“, widerrufbar \($0.undoManager?.canUndo == true)" } ?? "kein Feld"
            await taste("z", 6, .command)
            _ = await warten(2) { beginn() == alt }
            await Ereignisschlange.abgearbeitet(blatt)
            let (danach, imAlten) = (beginn(), feld.stringValue)
            _ = wiederholen()
            _ = await warten(2) { beginn() == neu }
            await Ereignisschlange.abgearbeitet(blatt)
            pruefen(getippt == "07:41" && neu == "07:41" && naechstes != nil && danach == alt && imAlten == alt && beginn() == neu
                    && feld.stringValue == neu,
                    "Uhrzeit getippt „\(getippt)“, ⇥ (nächstes Feld \(imFeld)): ⌘Z bringt „\(danach)“, im Feld „\(imAlten)“, "
                    + "⇧⌘Z „\(beginn())“, im Feld „\(feld.stringValue)“ (vorher „\(alt)“)")

            // Getippt und nicht verlassen: ⌘Z gehört dem Feld, der Stundenplan bleibt.
            blatt.makeFirstResponder(feld)
            await Ereignisschlange.abgearbeitet(blatt)
            let stand = speicher.planung?.stundenplan
            await taste("9", 25)
            await Ereignisschlange.abgearbeitet(blatt)
            let mitten = (blatt.firstResponder as? NSTextView)?.string ?? "—"
            await taste("z", 6, .command)
            await Ereignisschlange.abgearbeitet(blatt)
            let wieder = (blatt.firstResponder as? NSTextView)?.string ?? "—"
            pruefen(mitten != neu && wieder == neu && speicher.planung?.stundenplan == stand,
                    "Getipptes nimmt das Feld zurück: „\(mitten)“, nach ⌘Z „\(wieder)“, der Stundenplan bleibt")

            // Dasselbe Feld, während ⌘Z und ⇧⌘Z dem Stundenplan gelten (E2309). SwiftUI trägt auch die Uhrzeit, die ein Schritt am
            // Stundenplan ins Feld setzt, in dessen Verlauf ein; das Feld nimmt sie trotzdem nicht zurück.
            @MainActor func lage() -> [String] {
                let steht = speicher.planung?.stundenplan.plaene.first?.eintraege
                    .contains { $0.klasseId == klasse && $0.lage == .stunde(1) } == true
                return [beginn(), (blatt.firstResponder as? NSTextView)?.string ?? "kein Feld", steht ? "mit Eintrag" : "ohne Eintrag"]
            }
            @MainActor func zurueckBis(_ soll: [String]) async -> [String] {
                await taste("z", 6, .command)
                _ = await warten(2) { lage() == soll }
                await Ereignisschlange.abgearbeitet(blatt)
                return lage()
            }
            @MainActor func vorBis(_ soll: [String]) async -> [String] {
                _ = wiederholen()
                _ = await warten(2) { lage() == soll }
                await Ereignisschlange.abgearbeitet(blatt)
                return lage()
            }
            blatt.makeFirstResponder(nil)
            await Ereignisschlange.abgearbeitet(blatt)
            blatt.makeFirstResponder(feld)
            await Ereignisschlange.abgearbeitet(blatt)
            let voll = [neu, neu, "mit Eintrag"], ohneZeit = [alt, alt, "mit Eintrag"], ohneBeides = [alt, alt, "ohne Eintrag"]
            let folge = [await zurueckBis(ohneZeit), await zurueckBis(ohneBeides), await vorBis(ohneZeit), await vorBis(voll)]
            pruefen(folge == [ohneZeit, ohneBeides, ohneZeit, voll],
                    "zweimal ⌘Z und zweimal ⇧⌘Z im selben Uhrzeitfeld gelten dem Stundenplan: "
                    + folge.map { $0.joined(separator: " / ") }.joined(separator: " → ") + " (E2309)")

            // Getippt, während der Stundenplan etwas zu wiederholen hat: ⇧⌘Z lässt es stehen (R-H1-01), ⌘Z nimmt es zurück. Das
            // nächste ⌘Z gilt dem Stundenplan, und dann auch ⇧⌘Z, nicht dem zurückgenommenen Getippten.
            let davor = await zurueckBis(ohneZeit)
            (blatt.firstResponder as? NSTextView)?.selectAll(nil)
            for (zeichen, code) in [("0", 29), ("7", 26), (":", 47), ("5", 23)] as [(String, UInt16)] {
                await taste(zeichen, code, zeichen == ":" ? .shift : [])
            }
            let halb = lage()
            _ = wiederholen()
            await Ereignisschlange.abgearbeitet(blatt)
            let nachVor = lage()
            var griffe = 0
            while lage()[1] != alt, griffe < 4 {
                await taste("z", 6, .command)
                griffe += 1
            }
            let leer = lage()
            let weiter = [await zurueckBis(ohneBeides), await vorBis(ohneZeit), await vorBis(voll)]
            pruefen(davor == ohneZeit && halb == [alt, "07:5", "mit Eintrag"] && nachVor == halb && leer == ohneZeit
                    && weiter == [ohneBeides, ohneZeit, voll] && speicher.planung?.stundenplan == stand,
                    "getippt „\(halb[1])“, ⇧⌘Z lässt es stehen („\(nachVor[1])“, in der Planung „\(nachVor[0])“), ⌘Z nimmt es zurück "
                    + "(\(griffe)-mal, „\(leer[1])“), danach ⌘Z, ⇧⌘Z, ⇧⌘Z: "
                    + weiter.map { $0.joined(separator: " / ") }.joined(separator: " → ") + " (E2309)")

            // Mit ⏎ übernommen, die Schreibmarke bleibt im Feld: ⌘Z gilt der Uhrzeit im Stundenplan, nicht den Zeichen im Feld.
            (blatt.firstResponder as? NSTextView)?.selectAll(nil)
            for (zeichen, code) in [("0", 29), ("7", 26), (":", 47), ("4", 21), ("3", 20)] as [(String, UInt16)] {
                await taste(zeichen, code, zeichen == ":" ? .shift : [])
            }
            await taste("\r", 36)
            let bestaetigt = ["07:43", "07:43", "mit Eintrag"]
            _ = await warten(2) { lage() == bestaetigt }
            await Ereignisschlange.abgearbeitet(blatt)
            let mitEingabe = [lage(), await zurueckBis(voll), await vorBis(bestaetigt), await zurueckBis(voll)]
            pruefen(mitEingabe == [bestaetigt, voll, bestaetigt, voll] && fenster.attachedSheet === blatt,
                    "Uhrzeit mit ⏎ übernommen, dann ⌘Z, ⇧⌘Z, ⌘Z: "
                    + mitEingabe.map { $0.joined(separator: " / ") }.joined(separator: " → ") + " (E2309)")

            // Getippt und nicht verlassen, dann der Doppelklick auf den Eintrag: Das Getippte geht nicht verloren (E2303).
            if let punkt {
                pruefen(speicher.unterrichtsstundeFuer == nil && blatt.attachedSheet == nil && wache.aufgegangen == 0,
                        "ein einfacher Klick auf den Eintrag öffnet nichts, auch nicht verspätet, und kein Menü "
                        + "(aufgegangen: \(wache.aufgegangen)) (E2303)")
                blatt.makeFirstResponder(feld)
                await Ereignisschlange.abgearbeitet(blatt)
                (blatt.firstResponder as? NSTextView)?.selectAll(nil)
                for (zeichen, code) in [("0", 29), ("7", 26), (":", 47), ("5", 23), ("2", 19)] as [(String, UInt16)] {
                    await taste(zeichen, code, zeichen == ":" ? .shift : [])
                }
                await klicken(punkt, 2)
                _ = await warten(3) { blatt.attachedSheet != nil }
                let unterblatt = blatt.attachedSheet != nil
                let (dabei, imFeldDabei) = (beginn(), feld.stringValue)
                if unterblatt { await taste("\u{1b}", 53) }
                _ = await warten(3) { blatt.attachedSheet == nil }
                blatt.makeFirstResponder(nil)
                _ = await warten(2) { beginn() == "07:52" }
                pruefen(unterblatt && imFeldDabei == "07:52" && dabei == "07:52" && beginn() == "07:52" && feld.stringValue == "07:52",
                        "Uhrzeit getippt, dann Doppelklick auf den Eintrag: Unterblatt \(unterblatt), dabei im Feld „\(imFeldDabei)“, in der "
                        + "Planung „\(dabei)“; nach ⎋ und dem Verlassen des Felds „\(beginn())“ (E2303)")
            }
            blatt.makeFirstResponder(nil)
            await Ereignisschlange.abgearbeitet(blatt)
            await unlesbarPruefen(speicher, blatt, feld, wiederholen: wiederholen, pruefen)
            if let punkt { await menuePruefen(speicher, blatt, feld, punkt, klasse: klasse, pruefen) }
            await rollenPruefen(speicher, blatt, pruefen)
        } else {
            pruefen(false, "⌘Z im Uhrzeitfeld nicht gemessen: kein Feld mit „\(alt)“")
        }

        // „Erste A-Woche“ (R-BU4-01, R-BU4-02): Das Datumsfeld zeigt, was ⌘Z und ⇧⌘Z in der Planung ändern, und schreibt beim Verlassen
        // nichts zurück. Eine Pfeiltaste ist ein Schritt, und nach ⌘Z rechnet die nächste von dort weiter.
        // Davor in „Neuer Plan“ getippt und mit ⎋ verworfen: SwiftUI hält dessen Inhalt bis zum nächsten Blatt, die Eingabe bleibt
        // so lange vorgemerkt. ⌘Z gilt auf der Seite trotzdem dem Stundenplan (R-BU5N-01).
        speicher.neuenPlanOeffnen()
        _ = await warten(3) { blatt.attachedSheet?.isKeyWindow == true }
        await Ereignisschlange.abgearbeitet(blatt.attachedSheet)
        let vorschlag = speicher.neuerPlan?.ab.deutsch
        if let bogen = blatt.attachedSheet, let feld: NSTextField = finden(bogen.contentView, { $0.isEditable && $0.stringValue == vorschlag }) {
            bogen.makeFirstResponder(feld)
            await Ereignisschlange.abgearbeitet(bogen)
            await taste("9", 25)
            await Ereignisschlange.abgearbeitet(bogen)
            let imBogen = Schreibende.offen(in: bogen)
            await taste("\u{1b}", 53)
            _ = await warten(3) { blatt.attachedSheet == nil && blatt.isKeyWindow }
            await Ereignisschlange.abgearbeitet(blatt)
            pruefen(imBogen && blatt.attachedSheet == nil && !Schreibende.offen(in: blatt),
                    "„Neuer Plan“: getippt, ⎋. Offen im Bogen \(imBogen), danach auf der Seite \(Schreibende.offen(in: blatt)), "
                    + "vorgemerkt \(Schreibende.ausstehend.count) (R-BU5N-01)")
        } else {
            pruefen(false, "„Neuer Plan“, getippt und ⎋: nicht gemessen, kein Bogen oder kein Feld (R-BU5N-01)")
        }
        speicher.wechselregelWaehlen(.fortlaufend)
        @MainActor func ersteAWoche() -> Tag? {
            if case .fortlaufend(let woche) = speicher.planung?.stundenplan.wechsel { woche } else { nil }
        }
        @MainActor func datumsfeld(_ text: String?) -> NSTextField? {
            finden(blatt.contentView) { $0.isEditable && $0.stringValue == text }
        }
        _ = await warten(4) { datumsfeld(ersteAWoche()?.deutsch) != nil }
        if let erste = ersteAWoche(), let feld = datumsfeld(erste.deutsch) {
            let (a, b) = (erste.deutsch, erste.plus(tage: 7).deutsch)
            @MainActor func lage() -> String { "\(ersteAWoche()?.deutsch ?? "—") / \(feld.currentEditor()?.string ?? feld.stringValue)" }
            @MainActor func bis(_ soll: String) async -> String {
                _ = await warten(2) { lage() == soll }
                await Ereignisschlange.abgearbeitet(blatt)
                return lage()
            }
            @MainActor func hoch() async { await taste("\u{F700}", 126, [.function, .numericPad]) }
            let (vorn, danach) = ("\(a) / \(a)", "\(b) / \(b)")
            var folge: [String] = []
            blatt.makeFirstResponder(feld)
            await Ereignisschlange.abgearbeitet(blatt)
            await hoch()
            folge.append(await bis(danach))
            await taste("z", 6, .command)
            folge.append(await bis(vorn))
            await hoch()
            folge.append(await bis(danach))
            pruefen(folge == [danach, vorn, danach], "„Erste A-Woche“ mit ↑, ⌘Z, ↑ (Planung / Feld): " + folge.joined(separator: " → ")
                    + " (R-BU4-02)")

            await taste("9", 25)
            await Ereignisschlange.abgearbeitet(blatt)
            let getippt = lage()
            var griffe = 0
            while lage() != danach, griffe < 4 {
                await taste("z", 6, .command)
                await Ereignisschlange.abgearbeitet(blatt)
                griffe += 1
            }
            folge = [lage()]
            await taste("z", 6, .command)
            folge.append(await bis(vorn))
            blatt.makeFirstResponder(nil)
            await Ereignisschlange.abgearbeitet(blatt)
            folge.append(lage())
            _ = wiederholen()
            folge.append(await bis(danach))
            pruefen(getippt != danach && getippt.hasPrefix(b) && folge == [danach, vorn, vorn, danach],
                    "„Erste A-Woche“ getippt („\(getippt)“), ⌘Z nimmt es zurück (\(griffe)-mal), dann ⌘Z, Feld verlassen, ⇧⌘Z: "
                    + folge.joined(separator: " → ") + " (R-BU4-01)")
        } else {
            pruefen(false, "⌘Z an „Erste A-Woche“ nicht gemessen: kein Feld (R-BU4-01)")
        }

        await waehlen(0)
        blatt.makeFirstResponder(nil)
        let vorher = speicher.planung?.stundenplan
        await taste("z", 6, .command)
        await Ereignisschlange.abgearbeitet(blatt)
        pruefen(titel() == "Widerrufen" && speicher.planung?.stundenplan == vorher, "zurück auf „Klassen/Kurse“ ruht er wieder: „\(titel())“")

        speicher.offenerDialog = nil
        _ = await warten { fenster.attachedSheet == nil }
        await Ereignisschlange.abgearbeitet(fenster)
        let offen = titel()
        while speicher.kannWiderrufen { speicher.widerrufen() }
        pruefen(offen.hasPrefix("Widerrufen: ") && speicher.planung?.stundenplan == anfang && !speicher.stundenplanseiteOffen,
                "Blatt zu: Der Schritt ist wieder da — „\(offen)“, und alles geht zurück bis zum Anfang")
        speicher.verlauf.leeren()
    }

    /// „Unterrichtsplanung beenden“ über den Menüpunkt, wie ⌘Q ihn auslöst.
    private static func beendenWaehlen() {
        guard let menue = NSApp.mainMenu?.items.first?.submenu,
              let stelle = menue.items.firstIndex(where: { $0.keyEquivalent == "q" }) else { return }
        menue.update()
        menue.performActionForItem(at: stelle)
    }

    /// ⌘Q am Blatt mit ungesicherten Änderungen (A105-01): „Weiter bearbeiten“ lässt alles stehen, mit einem Dialog des
    /// Systems am Blatt prallt es ab, „Verwerfen“ schließt das Blatt und beendet.
    private static func beendenAmGeaendertenBlatt(_ name: String, _ frage: String, _ speicher: Planungsspeicher, _ fenster: NSWindow,
                                                  stand: () -> String, beendet: () -> Int, dialog: (() -> Void)? = nil, vorher erwartet: String? = nil,
                                                  _ pruefen: @MainActor (Bool, String) -> Void) async {
        guard let blatt = fenster.attachedSheet else { pruefen(false, "\(name): kein Blatt am Fenster"); return }
        let (vorher, zahl) = (erwartet ?? stand(), beendet())
        func fragt() async -> Bool {
            beendenWaehlen()
            return await warten(3) { speicher.rueckfrage?.text == frage && blatt.attachedSheet != nil
                && blatt.attachedSheet === Pruefstaende.alertfenster() }
        }
        func antworten(_ verwerfen: Bool) async {
            if let fehlt = await Pruefstaende.vonHandAntworten(speicher, verwerfen) { pruefen(false, "\(name): Knopf „\(fehlt)“ im Alert gefunden") }
        }
        pruefen(await fragt(), "\(name): ⌘Q fragt am Blatt „\(frage)“ (A105-01)")
        await antworten(false)
        _ = await warten(3) { blatt.attachedSheet == nil }
        await pause(800)
        pruefen(fenster.attachedSheet === blatt && stand() == vorher && beendet() == zahl,
                "\(name): „Weiter bearbeiten“ — das Blatt steht mit seinem Entwurf (\(stand())), die App bleibt")
        if let dialog {
            dialog()
            let da = await warten { (blatt.attachedSheet as? NSSavePanel)?.isVisible == true }
            await pause(800)
            let toene = speicher.systemtoene
            beendenWaehlen()
            await pause(1200)
            pruefen(da && blatt.attachedSheet is NSSavePanel && speicher.systemtoene == toene + 1 && speicher.rueckfrage == nil
                        && speicher.wartendeRueckfragen.isEmpty && stand() == vorher && beendet() == zahl,
                    "\(name): Mit einem Sichern-Dialog am Blatt prallt ⌘Q ab, mit Ton (\(speicher.systemtoene - toene)), nichts ändert sich")
            (blatt.attachedSheet as? NSSavePanel)?.cancel(nil)
            _ = await warten(3) { blatt.attachedSheet == nil }
            await pause(500)
        }
        pruefen(await fragt(), "\(name): Das nächste ⌘Q fragt wieder")
        await antworten(true)
        let gegangen = await warten { beendet() == zahl + 1 }
        pruefen(gegangen && fenster.attachedSheet == nil && speicher.rueckfrage == nil,
                "\(name): „Verwerfen“ schließt das Blatt und beendet")
        await pause(500)
    }

    /// Was ein Feld noch nicht übergeben hat, zählt mit (A105-01, E2126, E2127): ein getipptes Datum bei ⌘Q und ⎋, ein
    /// getippter Name am Tisch bei ⌘Q. Und ein zweites ⌘Q gleich nach „Verwerfen“ fragt nicht noch einmal.
    private static func offeneEingabenPruefen(_ speicher: Planungsspeicher, _ fenster: NSWindow, beendet: () -> Int,
                                              _ pruefen: @MainActor (Bool, String) -> Void) async {
        guard let klasse = speicher.planung?.klassen.first, let montag = speicher.planung?.start else { return }
        let alt = montag.plus(tage: 9), neu = montag.plus(tage: 10)
        func feld(_ ansicht: NSView?, _ inhalt: String) -> NSTextField? {
            guard let ansicht else { return nil }
            if let treffer = ansicht as? NSTextField, treffer.isEditable, treffer.stringValue == inhalt { return treffer }
            for kind in ansicht.subviews { if let treffer = feld(kind, inhalt) { return treffer } }
            return nil
        }
        func flaeche(_ ansicht: NSView?) -> Sitzplanansicht? {
            guard let ansicht else { return nil }
            if let treffer = ansicht as? Sitzplanansicht { return treffer }
            for kind in ansicht.subviews { if let treffer = flaeche(kind) { return treffer } }
            return nil
        }
        func tippen(_ text: String) async -> Bool {
            guard let editor = fenster.attachedSheet?.firstResponder as? NSTextView else { return false }
            editor.insertText(text, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            await pause(400)
            return editor.string == text
        }
        /// Das Vorhaben-Blatt mit einem neuen Tag im Datumsfeld, das die Schreibmarke behält.
        func mitGetipptemTag() async -> Bool {
            var entwurf = VorhabenEntwurf(klasseId: klasse.id, woche: 1)
            entwurf.datum = alt
            entwurf.vorbelegungMerken()
            speicher.vorhabenReiter = .grundlegendes
            speicher.vorhabenDialog = entwurf
            guard await warten(bis: { feld(fenster.attachedSheet?.contentView, alt.deutsch) != nil }), let blatt = fenster.attachedSheet else { return false }
            await pause(700)
            blatt.makeFirstResponder(feld(blatt.contentView, alt.deutsch))
            await pause(300)
            return await tippen(neu.deutsch)
        }
        pruefen(await mitGetipptemTag(), "im Datumsfeld des Vorhaben-Blatts steht ein neuer Tag, das Feld ist nicht verlassen")
        await beendenAmGeaendertenBlatt("Datum getippt", Planungsspeicher.vorhabenVerwerfenfrage, speicher, fenster,
                                        stand: { feld(fenster.attachedSheet?.contentView, neu.deutsch) != nil ? neu.deutsch : "fort" },
                                        beendet: beendet, pruefen)
        let getippt = await mitGetipptemTag()
        await taste("\u{1b}", 53)
        let alert = await warten(3) { Pruefstaende.alertfenster() != nil }
        pruefen(getippt && alert && fenster.attachedSheet != nil, "Datum getippt: ⎋ fragt wie „Abbrechen“ (E2127)")
        if alert { _ = await Pruefstaende.eigenesAlertDruecken("Verwerfen") { true } }
        _ = await warten { fenster.attachedSheet == nil }
        await pause(500)

        speicher.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Ada", "Alan", "Grace"]))
        speicher.sitzplanOeffnen(klasse: klasse.id)
        _ = await warten { flaeche(fenster.attachedSheet?.contentView) != nil }
        await pause(700)
        if let plan = flaeche(fenster.attachedSheet?.contentView), let tisch = plan.plan.tische.first {
            plan.umbenennenBeginnen(tisch.id)
            await pause(300)
            pruefen(await tippen("Neuer Name") && plan.plan.tische.first?.name == "Ada", "am Tisch „Ada“ steht ein neuer Name, das Feld ist nicht verlassen")
            await beendenAmGeaendertenBlatt("Name am Tisch getippt", Planungsspeicher.sitzplanVerwerfenfrage, speicher, fenster,
                                            stand: { speicher.sitzplanEntwurf?.tische.first?.name ?? "—" }, beendet: beendet, vorher: "Neuer Name", pruefen)
            pruefen(speicher.sitzplan(fuer: klasse.id)?.tische.first?.name == "Ada", "der gesicherte Sitzplan trägt den alten Namen")
        } else {
            pruefen(false, "Name am Tisch: keine Fläche am Sitzplan-Editor")
        }

        _ = await mitGetipptemTag()
        let zahl = beendet()
        beendenWaehlen()
        _ = await warten(3) { speicher.rueckfrage != nil && Pruefstaende.alertfenster() != nil }
        _ = await Pruefstaende.vonHandAntworten(speicher, true)
        for _ in 0..<400 where speicher.alertSteht || speicher.handlungAussteht { await pause(5) }
        let dazwischen = fenster.attachedSheet != nil && beendet() == zahl
        beendenWaehlen()
        let gegangen = await warten { beendet() > zahl }
        await pause(600)
        pruefen(dazwischen && gegangen && speicher.rueckfrage == nil && fenster.attachedSheet == nil,
                "ein zweites ⌘Q gleich nach „Verwerfen“ fragt nicht noch einmal (E2126) — dazwischen \(dazwischen)")
        pruefen(Schreibende.ausstehend.isEmpty, "nach den Blättern ist keine Eingabe mehr vorgemerkt (\(Schreibende.ausstehend.count))")
    }

    /// ⌘Q am Blatt ohne ungesicherte Änderungen: Es geht ohne Frage zu, und die App endet, wie bisher.
    private static func beendenAmUnveraendertenBlatt(_ name: String, _ speicher: Planungsspeicher, _ fenster: NSWindow,
                                                     beendet: () -> Int, _ pruefen: @MainActor (Bool, String) -> Void) async {
        let (stand, zahl, toene) = (fenster.attachedSheet != nil, beendet(), speicher.systemtoene)
        beendenWaehlen()
        let ohneFrage = speicher.rueckfrage == nil
        let gegangen = await warten { beendet() == zahl + 1 }
        pruefen(stand && ohneFrage && gegangen && fenster.attachedSheet == nil && speicher.systemtoene == toene,
                "\(name): ohne Änderungen beendet ⌘Q ohne Frage")
        await pause(500)
    }
}

/// Was SwiftUI beim Beginn eines Zugs an macOS gäbe. Nur für `Widerrufprobe.ziehenPruefen`.
@MainActor
private enum Zugmitschrift {
    struct Zug { let stuecke: [NSDraggingItem]; let quelle: any NSDraggingSource; let sitzung: NSDraggingSession }
    static var letzter: Zug?

    /// Fängt den Beginn eines Zugs ab, ein zweiter Aufruf gibt ihn wieder frei. Ab macOS 27 gibt es dafür zwei Aufrufe: mit dem
    /// Ereignis und mit der Geste. Bliebe einer offen, zöge macOS den Eintrag wirklich.
    static func umschalten() {
        tauschen(#selector(NSView.beginDraggingSession(with:event:source:)), #selector(NSView.zugFesthalten(with:event:source:)))
        if #available(macOS 27.0, *) {
            tauschen(#selector(NSView.beginDraggingSession(items:gesture:source:)), #selector(NSView.zugFesthalten(items:gesture:source:)))
        }
    }

    private static func tauschen(_ original: Selector, _ ersatz: Selector) {
        guard let a = class_getInstanceMethod(NSView.self, original), let b = class_getInstanceMethod(NSView.self, ersatz) else { return }
        method_exchangeImplementations(a, b)
    }
}

private extension NSView {
    /// Tritt in der Probe an die Stelle von `beginDraggingSession(with:event:source:)`: hält fest, ohne einen Zug zu beginnen.
    @objc func zugFesthalten(with stuecke: [NSDraggingItem], event: NSEvent, source: any NSDraggingSource) -> NSDraggingSession {
        let sitzung = NSDraggingSession()
        Zugmitschrift.letzter = Zugmitschrift.Zug(stuecke: stuecke, quelle: source, sitzung: sitzung)
        return sitzung
    }

    /// Dasselbe für den Aufruf mit der Geste, den es ab macOS 27 gibt.
    @objc func zugFesthalten(items stuecke: [NSDraggingItem], gesture: NSGestureRecognizer, source: any NSDraggingSource) -> NSDraggingSession? {
        let sitzung = NSDraggingSession()
        Zugmitschrift.letzter = Zugmitschrift.Zug(stuecke: stuecke, quelle: source, sitzung: sitzung)
        return sitzung
    }
}
