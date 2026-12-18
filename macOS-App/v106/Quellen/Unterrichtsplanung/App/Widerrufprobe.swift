// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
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
    /// Braucht eine gesäte `planung.json` mit mindestens einer Zeile.
    static func laufenUndBeenden(_ speicher: Planungsspeicher) {
        Task { @MainActor in
            var zeilen = ["WIDERRUFTEST"]
            var bestanden = true
            @MainActor func pruefen(_ gilt: Bool, _ text: String) {
                zeilen.append("  \(gilt ? "✓" : "✗") \(text)")
                if !gilt { bestanden = false }
            }
            // Die örtlichen Griffe tragen ihr `@MainActor` selbst: Swift 6.4
            // spricht es ihnen aus dem umgebenden `Task { @MainActor in }` nicht
            // mehr zu (zehn Warnungen in v58 unter Xcode 27).
            @MainActor func ende() async {
                zeilen.append(bestanden ? "WIDERRUFTEST bestanden" : "WIDERRUFTEST mit Befund")
                print(zeilen.joined(separator: "\n"))
                fflush(stdout)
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

    /// Eine Taste durch die Warteschlange der App, wie von der Tastatur. ⌫ über ein Ereignis des Systems: Ein gebautes
    /// `keyEvent` mit diesem Zeichen löste den Menüpunkt nicht aus (gemessen am 13.12.2026).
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
            await pause(80)
        }
        await pause(450)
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
