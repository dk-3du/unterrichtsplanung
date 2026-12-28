// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// Der erste Klick in den Tabellen des Blatts „Lernende“ (H106-01, seit 2.9.10; E2153, E2154): Trifft er? Die Klicks sind
/// eingereiht wie von der Maus (Drücken, 110 ms, Loslassen), das Blatt öffnet ⌘L. Je Fall ein Klick in eine Zeile, die
/// noch nicht gewählt ist: die Gruppenliste gleich nach dem Öffnen, wenn das Suchfeld die Schreibmarke hat (A), die
/// Mitglieder nach dem Wechsel der Gruppe (B), beides noch einmal mit einer Vorwahl (A2, B2), die Mitglieder, nachdem die
/// Gruppenliste die Tastatur hat (B3), und je die neue Tabelle nach dem Reiter „Mitteilungen“ (C) und „Maßnahmen“ (D).
/// Wählt der erste Klick nicht, ist der Fall rot; ein zweiter Klick steht dann zur Auskunft im Protokoll. Bis 2.9.9 gingen
/// A und C verloren: SwiftUI rechnete während der Mausverfolgung die Ansicht über der Tabelle neu, und die Hülle schrieb
/// die alte Wahl der Bindung zurück (Klickmessung an einer Versuchskopie, 16.12.2026).
/// Danach die Auskünfte F0 und F ohne ✓ oder ✗, ein Klick in die Seitenleiste von ⌘K ohne und mit Schreibmarke im Feld
/// „Klasse/Kurs“ (Hinweis N2 der Lesung zu H106-01, 16.12.2026). Zuletzt der Fall E (N1, seit 2.9.10, E2166): ein Klick
/// auf eine andere Person, nachdem ein Nachname in der Leiste geändert ist und die Schreibmarke noch im Feld steht. Der
/// Klick übernimmt den Namen, die Mitglieder ordnen sich neu, und bis 2.9.9 lud die Hülle sie mitten im Klick neu: Der
/// erste Klick wählte die angeklickte Person nicht (gemessen am 17.12.2026).
/// Dazu die Fälle G, H und I (F106-03, seit 2.9.11; E2188): ein Klick in die Seitenleiste, gleich nachdem getippt wurde und
/// die Schreibmarke noch im Feld steht — im Vorhaben-Blatt (Prüfungstag), in ⌘K (Fachname unter „Fachfarben“) und in den
/// Einstellungen (erster Schultag). Der Klick nimmt dem Feld die Schreibmarke beim Drücken, das Feld übergibt, und SwiftUI
/// zeichnet neu, während die Leiste die Maus noch verfolgt. Ein Fall ist nur grün, wenn der erste Klick wählt, das Blatt
/// danach die andere Seite zeigt (R107-02: Die Tabelle wählt schon beim Drücken, die Seite folgt erst ihrer Meldung), das
/// Getippte danach gilt und das Feld seine Eingabe zwischen Drücken und Loslassen übergeben hat (`Schreibende.ausstehend`
/// vor dem Tippen, danach und beim Loslassen). Ohne diese Übergabe misst er nichts und ist rot. Ob die Leiste während des
/// Klicks neu gezeichnet wurde, sagt der Zähler des Koordinators. In G gehört es zum Urteil: Ohne Neuzeichnen löst der Fall
/// den Fehler nicht aus (R107-02). In H und I ist es Auskunft. Gemessen am 18.12.2026: Im
/// Vorhaben-Blatt zeichnet sie neu (ihre Plaketten hängen am Entwurf), und bis 2.9.10 ging der Klick verloren. In ⌘K und in
/// den Einstellungen zeichnet sie beim Übergeben nicht neu. Die Auskunft F wartete bis 2.9.10 nach dem Tippen 600 ms, das
/// Feld schreibt aber schon nach 300 ms: Beim Klick war nichts mehr zu übergeben. Sie klickt jetzt nach 120 ms und nennt
/// den Zähler.
/// Zum Schluss zählt eine Zeile die gemessenen Fälle. Fehlt einer, ist sie rot (R106-09).
/// Aufruf `--uebergangstest klickmessung` mit der versiegelten Saat der Lernenden und `ENTSPERRPROBE_PASSPHRASE`.
@MainActor
enum Klickmessung {
    static let arten: Set<String> = ["klickmessung"]

    static func laufenUndBeenden(_ speicher: Planungsspeicher, art: String) {
        print("UEBERGANGSTEST (\(art)) — der erste Klick in den Tabellen des Blatts „Lernende“ (H106-01) und in die Seitenleiste (F106-03)")
        fflush(stdout)
        @MainActor func sag(_ t: String) {
            print("  " + t)
            fflush(stdout)
        }
        // Die Reißleine wie in den anderen Prüfständen: Kommt der Lauf nicht bis zum Ende, steht ein ✗ im Protokoll.
        let reissleine = Task { @MainActor in
            try? await Task.sleep(for: .seconds(120))
            guard !Task.isCancelled else { return }
            sag("✗ Reißleine nach 120 s")
            await Pruefstaende.abschliessenUndBeenden(speicher)
        }
        Task { @MainActor in
            // Die Fälle, die nach ihrem Klick ✓ oder ✗ bekamen; die Schlusszeile zählt sie (R106-09).
            var gemessen: [String] = []
            /// Die eine Uhr des Laufs: AppKit braucht zwischen Drücken und Loslassen und nach jedem Schritt Zeit für Ereignisse
            /// und Anzeige, die kein Signal des Programms meldet.
            @MainActor func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
            @MainActor func ende() async {
                reissleine.cancel()
                await Pruefstaende.abschliessenUndBeenden(speicher)
            }
            @MainActor func liste(_ zeilen: IndexSet) -> String {
                "[" + zeilen.map(String.init).joined(separator: ",") + "]"
            }
            @MainActor func ersthelfer(_ fenster: NSWindow?) -> String {
                guard let helfer = fenster?.firstResponder else { return "keiner" }
                if let text = helfer as? NSTextView, text.isFieldEditor { return "ein Textfeld" }
                return String(describing: type(of: helfer))
            }
            @MainActor func haupt() -> NSWindow? {
                NSApp.windows.first { $0.isVisible && $0.sheetParent == nil && !($0 is NSPanel) && $0.canBecomeMain }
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
            @MainActor func links(_ v: NSView) -> CGFloat { v.convert(v.bounds, to: nil).minX }
            @MainActor func huellen(_ blatt: NSWindow) -> [NSTableView] {
                alle(blatt.contentView, Huellansicht.self).filter { $0.window != nil && !$0.isHiddenOrHasHiddenAncestor }
            }
            @MainActor func punkt(_ t: NSTableView, _ zeile: Int) -> NSPoint {
                let r = t.rect(ofRow: zeile)
                return t.convert(NSPoint(x: r.minX + min(40, r.width / 4), y: r.midY), to: nil)
            }

            /// Ein Klick in eine Zeile, die noch nicht gewählt ist. Trifft er nicht, ist der Fall rot, und ein zweiter Klick
            /// steht zur Auskunft im Protokoll.
            @MainActor func klickfall(_ name: String, _ t: NSTableView) async {
                guard let fenster = t.window else { sag("✗ \(name): Tabelle ohne Fenster"); return }
                let vorher = t.selectedRowIndexes
                guard t.numberOfRows >= 1 else { sag("✗ \(name): keine Zeile in der Saat"); return }
                let ziel = t.numberOfRows >= 2 ? (vorher == IndexSet(integer: 1) ? 0 : 1) : 0
                guard vorher != IndexSet(integer: ziel) else {
                    sag("✗ \(name): Zeile \(ziel) ist schon gewählt, der Fall ist mit dieser Saat nicht messbar")
                    return
                }
                sag("\(name): \(t.numberOfRows) Zeilen, gewählt \(liste(vorher)), Tastatur bei \(ersthelfer(fenster)), "
                    + "klicke Zeile \(ziel)")
                await klicken(punkt(t, ziel), in: fenster)
                await pause(800)
                let erst = t.selectedRowIndexes == IndexSet(integer: ziel)
                gemessen.append(String(name.prefix { $0 != " " }))
                sag("\(erst ? "✓" : "✗") \(name): Der erste Klick wählt Zeile \(ziel) (gewählt \(liste(t.selectedRowIndexes))"
                    + "\(t.window == nil ? ", Tabelle nicht mehr im Fenster" : ""))")
                guard !erst, t.window != nil else { return }
                await klicken(punkt(t, ziel), in: fenster)
                await pause(800)
                sag("  Auskunft: nach einem zweiten Klick gewählt \(liste(t.selectedRowIndexes))")
            }

            /// Ein Klick auf die eine gewählte Zeile: Die Tabelle bekommt die Tastatur, die Wahl bleibt.
            @MainActor func klickAufGewaehlte(_ name: String, _ t: NSTableView) async {
                guard let fenster = t.window, t.selectedRowIndexes.count == 1, let zeile = t.selectedRowIndexes.first else {
                    sag("✗ \(name): keine einzelne gewählte Zeile")
                    return
                }
                await klicken(punkt(t, zeile), in: fenster)
                await pause(800)
                sag("\(name): gewählt \(liste(t.selectedRowIndexes)), Tastatur bei \(ersthelfer(fenster))")
            }
            @MainActor func mitgliedertabelle(_ blatt: NSWindow, ohne gruppen: NSTableView) -> NSTableView? {
                huellen(blatt).filter { $0 !== gruppen }.min(by: { links($0) < links($1) })
            }

            /// Der Reiter wie von Hand: ein Klick auf die Mitte seines Segments (Breiten nach den Beschriftungen).
            @MainActor func reiter(_ blatt: NSWindow, _ titel: String, wertend: Bool = true) async -> Bool {
                guard let schalter = alle(blatt.contentView, NSSegmentedControl.self).first(where: {
                    $0.segmentCount == 4 && $0.label(forSegment: 1) == "Mitteilungen" }),
                      let stelle = (0..<4).first(where: { schalter.label(forSegment: $0) == titel }) else {
                    sag("✗ Reiter „\(titel)“ nicht gefunden")
                    return false
                }
                let schrift = schalter.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
                let texte = (0..<4).map { ((schalter.label(forSegment: $0) ?? "") as NSString)
                    .size(withAttributes: [.font: schrift]).width }
                let rand = max(0, (schalter.bounds.width - texte.reduce(0, +)) / 4)
                let x = texte.prefix(stelle).reduce(0) { $0 + $1 + rand } + (texte[stelle] + rand) / 2
                let ort = schalter.convert(NSPoint(x: schalter.bounds.minX + x, y: schalter.bounds.midY), to: nil)
                await klicken(ort, in: blatt)
                await pause(1200)
                let gewaehlt = schalter.selectedSegment == stelle
                sag("\(wertend ? (gewaehlt ? "✓" : "✗") : "Auskunft:") Der erste Klick wählt den Reiter „\(titel)“ "
                    + "(Segment \(schalter.selectedSegment))")
                return gewaehlt
            }

            // ── Aufbau ───────────────────────────────────────────────
            await pause(2500)
            if speicher.verschluesselungsstand == .gesperrt {
                await speicher.entsperren(passphrase: ProcessInfo.processInfo.environment["ENTSPERRPROBE_PASSPHRASE"] ?? "")
                await pause(600)
            }
            for _ in 0..<40 where haupt() == nil || speicher.lernende.bestand == nil { await pause(250) }
            guard let f = haupt(), speicher.lernende.bestand != nil else {
                sag("✗ kein Fenster oder keine Lernenden")
                await ende()
                return
            }
            NSApp.activate(ignoringOtherApps: true)
            f.makeKeyAndOrderFront(nil)
            await pause(800)
            sag("Hauptfenster vorn: Hauptfokus \(f.isKeyWindow ? "ja" : "nein"), App aktiv \(NSApp.isActive ? "ja" : "nein")")

            // ── A und B: das Blatt mit ⌘L, ein Klick in die Gruppenliste, dann in die Mitglieder ──
            taste("l", code: 37, [.command], in: f)
            for _ in 0..<40 where f.attachedSheet == nil { await pause(150) }
            guard let blatt = f.attachedSheet else {
                sag("✗ ⌘L öffnet kein Blatt")
                await ende()
                return
            }
            await pause(1500)
            sag("Blatt offen: Tastatur bei \(ersthelfer(blatt)), Tabellen \(huellen(blatt).map { "\($0.numberOfRows) Zeilen" })")
            guard let gruppen = huellen(blatt).min(by: { links($0) < links($1) }) else {
                sag("✗ keine Gruppenliste")
                await ende()
                return
            }
            await klickfall("A Gruppenliste gleich nach dem Öffnen", gruppen)
            await pause(800)
            if let mitglieder = mitgliedertabelle(blatt, ohne: gruppen) {
                await klickfall("B Mitglieder nach dem Wechsel der Gruppe", mitglieder)
            } else {
                sag("✗ B: keine Mitgliedertabelle neben der Gruppenliste")
            }
            await pause(800)

            // ── A2, B2, B3: mit Vorwahl, ohne Suchfeld ──
            await klickfall("A2 Gruppenliste mit Vorwahl, Tastatur bei den Mitgliedern", gruppen)
            await pause(800)
            if let mitglieder = mitgliedertabelle(blatt, ohne: gruppen) {
                await klickfall("B2 Mitglieder nach dem zweiten Wechsel der Gruppe", mitglieder)
            } else {
                sag("✗ B2: keine Mitgliedertabelle neben der Gruppenliste")
            }
            await pause(800)
            await klickAufGewaehlte("Gruppenliste, Klick auf die gewählte Gruppe", gruppen)
            await pause(800)
            if let mitglieder = mitgliedertabelle(blatt, ohne: gruppen) {
                await klickfall("B3 Mitglieder mit Vorwahl, Tastatur bei der Gruppenliste", mitglieder)
            } else {
                sag("✗ B3: keine Mitgliedertabelle neben der Gruppenliste")
            }
            await pause(800)

            // ── C und D: Reiter „Mitteilungen“, dann „Maßnahmen“, je ein Klick in die neue Tabelle ──
            for (fall, titel) in [("C", "Mitteilungen"), ("D", "Maßnahmen")] {
                let vorher = Set(huellen(blatt).map { ObjectIdentifier($0) })
                guard await reiter(blatt, titel) else { continue }
                let neu = huellen(blatt).filter { $0 !== gruppen && !vorher.contains(ObjectIdentifier($0)) }
                guard let tabelle = neu.min(by: { links($0) < links($1) }) else {
                    sag("✗ \(fall): keine neue Tabelle nach dem Reiter „\(titel)“")
                    continue
                }
                await klickfall("\(fall) \(titel) nach dem Wechsel des Reiters", tabelle)
                await pause(800)
            }

            // ── Auskünfte ohne ✓/✗ (N1, N2): zuerst ⌘K (F0, F), dann wieder ⌘L (E) ──
            @MainActor func tippen(_ text: String, in fenster: NSWindow) {
                for zeichen in text { taste(String(zeichen), code: 0, [], in: fenster) }
            }
            @MainActor func blattZu(_ b: NSWindow) async -> Bool {
                for _ in 0..<2 where f.attachedSheet === b {
                    b.makeFirstResponder(nil)
                    taste("\u{1b}", code: 53, [], in: b)
                    for _ in 0..<20 where f.attachedSheet === b { await pause(150) }
                }
                return f.attachedSheet == nil
            }
            /// Ein Klick in die Leiste wie von der Maus. Zurück kommt, wie oft der Koordinator zwischen Drücken und Loslassen
            /// einen Stand übernommen hat, also ob SwiftUI während des Klicks neu gezeichnet hat (F106-03), und wie viele
            /// Eingaben beim Loslassen noch bei `Schreibende` vorgemerkt sind.
            @MainActor func leisteKlicken(_ leiste: NSTableView, _ ziel: Int, in w: NSWindow) async
                -> (gezeichnet: Int, offen: Int) {
                let k = leiste.dataSource as? Seitenleistenkoordinator
                let vorher = k?.uebernahmen ?? 0
                let ort = punkt(leiste, ziel)
                var waehrend = 0, offen = 0
                for art in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if art == .leftMouseUp {
                        await pause(110)
                        waehrend = (k?.uebernahmen ?? 0) - vorher
                        offen = Schreibende.ausstehend.count
                    }
                    if let e = NSEvent.mouseEvent(with: art, location: ort, modifierFlags: [],
                                                  timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: w.windowNumber, context: nil, eventNumber: 0,
                                                  clickCount: 1, pressure: art == .leftMouseDown ? 1 : 0) {
                        NSApp.postEvent(e, atStart: false)
                    }
                }
                return (waehrend, offen)
            }
            @MainActor func leistenklick(_ name: String, _ leiste: NSTableView, _ ziel: Int, in b: NSWindow) async {
                let waehrend = await leisteKlicken(leiste, ziel, in: b).gezeichnet
                await pause(800)
                let erst = leiste.selectedRow == ziel
                sag("Auskunft \(name): Der erste Klick wählt Zeile \(ziel) der Seitenleiste: \(erst ? "ja" : "nein") "
                    + "(gewählt \(leiste.selectedRow), Tastatur bei \(ersthelfer(b)), während des Klicks neu gezeichnet: "
                    + "\(waehrend)-mal)")
                guard !erst else { return }
                await klicken(punkt(leiste, ziel), in: b)
                await pause(800)
                sag("  Auskunft: nach einem zweiten Klick gewählt \(leiste.selectedRow)")
            }
            if await blattZu(blatt) {
                await pause(800)
                taste("k", code: 40, [.command], in: f)
                for _ in 0..<40 where f.attachedSheet == nil { await pause(150) }
                if let k = f.attachedSheet {
                    await pause(1500)
                    if let leiste = alle(k.contentView, NSTableView.self).first(where: {
                        $0.identifier?.rawValue == "Seitenleiste" && $0.numberOfRows >= 2 }) {
                        if leiste.selectedRow != 0 { await klicken(punkt(leiste, 0), in: k); await pause(800) }
                        k.makeFirstResponder(nil)
                        await pause(300)
                        await leistenklick("F0 ⌘K ohne Feld", leiste, 1, in: k)
                        await klicken(punkt(leiste, 0), in: k)
                        await pause(1000)
                        if leiste.selectedRow == 0, let feld = alle(k.contentView, NSTextField.self).first(where: {
                            $0.isEditable && $0.placeholderString == "Klasse/Kurs" && !$0.isHiddenOrHasHiddenAncestor }) {
                            k.makeFirstResponder(feld)
                            await pause(300)
                            feld.currentEditor()?.moveToEndOfDocument(nil)
                            tippen("x", in: k)
                            // Das Feld schreibt 300 ms nach dem letzten Zeichen (`namensentpreller`). Der Klick kommt vorher,
                            // damit beim Drücken noch etwas zu übergeben ist. Bis 2.9.10 wartete die Auskunft hier 600 ms
                            // und maß so nichts (F106-03).
                            await pause(120)
                            sag("Auskunft F: im Feld „Klasse/Kurs“ getippt, Tastatur bei \(ersthelfer(k))")
                            await leistenklick("F ⌘K mit Schreibmarke im Feld „Klasse/Kurs“", leiste, 1, in: k)
                        } else {
                            sag("Auskunft F: nicht messbar (Bereich „Klassen/Kurse“ nicht gewählt oder kein Feld „Klasse/Kurs“)")
                        }
                    } else {
                        sag("Auskunft F0, F: nicht messbar (keine Seitenleiste mit zwei Zeilen)")
                    }
                    _ = await blattZu(k)
                } else {
                    sag("Auskunft F0, F: nicht messbar (⌘K öffnet kein Blatt)")
                }
            } else {
                sag("Auskunft F0, F: nicht messbar (das Blatt „Lernende“ schließt nicht mit ⎋)")
            }
            // ── G, H, I: die Seitenleiste nach einer getippten Eingabe (F106-03, seit 2.9.11; E2188) ──
            // Ein Klick neben ein Feld nimmt ihm die Schreibmarke schon beim Drücken. Übergibt es dabei einen neuen Wert,
            // zeichnet SwiftUI neu, während die Leiste die Maus noch verfolgt. Ein Fall misst nur, wenn das Feld zwischen
            // Drücken und Loslassen übergeben hat: `basis` Eingaben waren vor dem Tippen vorgemerkt, danach eine mehr, beim
            // Loslassen wieder `basis`. Sonst ist er rot, auch wenn der Klick wählt.
            @MainActor func seitenleiste(_ w: NSWindow) -> NSTableView? {
                alle(w.contentView, NSTableView.self).first {
                    $0.identifier?.rawValue == "Seitenleiste" && $0.numberOfRows >= 2 && !$0.isHiddenOrHasHiddenAncestor }
            }
            /// Ein Feld am Inhalt: Im Feld, das gerade bearbeitet wird, gilt der Text des Feldeditors.
            @MainActor func feldMit(_ w: NSWindow, _ text: String) -> NSTextField? {
                alle(w.contentView, NSTextField.self).first {
                    $0.isEditable && !$0.isHiddenOrHasHiddenAncestor
                        && (($0.currentEditor() as? NSTextView)?.string ?? $0.stringValue) == text }
            }
            /// Alles markieren und tippen, ohne das Feld zu verlassen.
            @MainActor func ueberschreiben(_ feld: NSTextField, mit text: String, in w: NSWindow) async -> Bool {
                w.makeFirstResponder(feld)
                await pause(300)
                guard let editor = feld.currentEditor() as? NSTextView else { return false }
                editor.selectAll(nil)
                tippen(text, in: w)
                for _ in 0..<20 where (feld.currentEditor() as? NSTextView)?.string != text { await pause(100) }
                return (feld.currentEditor() as? NSTextView)?.string == text
            }
            @MainActor func blattAuf(_ oeffnen: @MainActor () -> Void) async -> NSWindow? {
                guard f.attachedSheet == nil else { return nil }
                oeffnen()
                for _ in 0..<40 where f.attachedSheet == nil { await pause(150) }
                await pause(1200)
                return f.attachedSheet
            }
            @MainActor func leistenfall(_ kurz: String, _ name: String, _ leiste: NSTableView, _ ziel: Int, in w: NSWindow,
                                        getippt: Bool, basis: Int, zeichnet: Bool, seite: String,
                                        gewechselt: @MainActor () -> Bool, beleg: String,
                                        gilt: @MainActor () async -> Bool) async {
                let vorher = leiste.selectedRow
                let vorgemerkt = Schreibende.ausstehend.count
                guard getippt, vorher >= 0, vorher != ziel, vorgemerkt == basis + 1 else {
                    sag("✗ \(kurz) \(name): nicht messbar (getippt \(getippt ? "ja" : "nein"), gewählt \(vorher), vorgemerkt "
                        + "\(vorgemerkt) nach \(basis) vor dem Tippen)")
                    return
                }
                sag("\(kurz) \(name): \(leiste.numberOfRows) Zeilen, gewählt \(vorher), Tastatur bei \(ersthelfer(w)), "
                    + "klicke Zeile \(ziel)")
                let klick = await leisteKlicken(leiste, ziel, in: w)
                let uebergeben = klick.offen == basis
                await pause(800)
                let gewaehlt = leiste.selectedRow
                let erst = gewaehlt == ziel
                // Die Tabelle allein belegt den Wechsel nicht: Sie wählt schon beim Drücken, die Seite folgt erst ihrer Meldung
                // beim Loslassen (R107-02). Darum zählt, was das Blatt danach zeigt.
                let wechsel = gewechselt()
                let ausgeloest = !zeichnet || klick.gezeichnet >= 1
                if !erst {
                    _ = await leisteKlicken(leiste, ziel, in: w)
                    await pause(800)
                }
                let zweiter = leiste.selectedRow
                let galt = await gilt()
                gemessen.append(kurz)
                sag("\(erst && wechsel && uebergeben && ausgeloest && galt ? "✓" : "✗") \(kurz) \(name): Der erste Klick wählt "
                    + "Zeile \(ziel): \(erst ? "ja" : "nein") (gewählt \(gewaehlt)), \(seite): \(wechsel ? "ja" : "nein"), das Feld "
                    + "hat während des Klicks übergeben: \(uebergeben ? "ja" : "nein, so misst der Fall nichts") (vorgemerkt "
                    + "\(basis), dann \(vorgemerkt), beim Loslassen \(klick.offen)), die Leiste während des Klicks neu gezeichnet: "
                    + "\(klick.gezeichnet)-mal\(ausgeloest ? "" : ", so löst der Fall den Fehler nicht aus"), "
                    + "\(beleg): \(galt ? "ja" : "nein")")
                if !erst { sag("  Auskunft: nach einem zweiten Klick gewählt \(zweiter)") }
            }

            // G: Vorhaben-Blatt auf „Prüfung“, der Prüfungstag getippt, dann ein Klick auf „Links“ (Zeile 6). Der getippte Tag
            // ist der erste nach dem Montag der Woche, an dem geprüft werden darf (ein gesperrter Tag würde abgewiesen).
            await pause(800)
            if let klasse = speicher.planung?.klassen.first, let start = speicher.planung?.start.montagDerWoche,
               speicher.sperre(am: start, fuer: klasse.id) == nil,
               let neuerTag = (1...4).map({ start.plus(tage: $0) }).first(where: { speicher.sperre(am: $0, fuer: klasse.id) == nil }),
               let w = await blattAuf({
                   var entwurf = VorhabenEntwurf(klasseId: klasse.id, woche: 0)
                   entwurf.titel = "Klickmessung G"
                   entwurf.pruefung = true
                   entwurf.pruefungstag = start
                   entwurf.vorbelegungMerken()
                   // Erst das Blatt, dann die Seite: Beim Öffnen stellt der Speicher die Leiste auf „Grundlegendes“ (E731).
                   speicher.vorhabenDialog = entwurf
                   speicher.vorhabenReiter = .pruefung
               }), let leiste = seitenleiste(w), let feld = feldMit(w, start.deutsch) {
                let neu = neuerTag.deutsch
                let basis = Schreibende.ausstehend.count
                let getippt = await ueberschreiben(feld, mit: neu, in: w)
                await leistenfall("G", "Vorhaben, Prüfungstag getippt", leiste, 6, in: w, getippt: getippt, basis: basis,
                                  zeichnet: true, seite: "die Seite ist „Links“",
                                  gewechselt: { speicher.vorhabenReiter == .links },
                                  beleg: "das Feld zeigt den getippten Tag") {
                    speicher.vorhabenReiter = .pruefung
                    for _ in 0..<20 where feldMit(w, neu) == nil { await pause(100) }
                    return feldMit(w, neu).map { $0.currentEditor() == nil } ?? false
                }
            } else {
                sag("✗ G: nicht messbar (keine Klasse, Montag gesperrt, kein Blatt, keine Leiste oder kein Feld mit dem Tag)")
            }
            speicher.vorhabenDialog = nil
            for _ in 0..<30 where f.attachedSheet != nil { await pause(150) }
            await pause(800)

            // H: ⌘K auf „Fachfarben“, ein Fachname getippt, dann ein Klick auf „Klassen/Kurse“. Umbenennen lässt sich nur
            // ein Fach, das noch keine Klasse und kein Kurs trägt — angelegt wie mit „Fachfarbe festlegen“.
            if let p = speicher.planung, !p.kenntFach("klickfach") {
                speicher.fachfarbeSetzen(fach: "klickfach", ton: Farbwelt.ton(Farbwelt.naechsteFreieFarbe(p.farbnutzung)).schluessel)
                await pause(300)
            }
            if let w = await blattAuf({ speicher.offenerDialog = .klassen }), let leiste = seitenleiste(w) {
                // Die Leiste auf „Fachfarben“ ist Vorbereitung, notfalls mit einem zweiten Klick.
                for _ in 0..<2 where leiste.selectedRow != 1 {
                    await klicken(punkt(leiste, 1), in: w)
                    await pause(800)
                }
                let feld = alle(w.contentView, NSTextField.self).first {
                    $0.isEditable && !$0.isHiddenOrHasHiddenAncestor && $0.stringValue.hasPrefix("klickfach") }
                let neu = (feld?.stringValue ?? "") + "y"
                var getippt = false
                let basis = Schreibende.ausstehend.count
                if let feld, leiste.selectedRow == 1 { getippt = await ueberschreiben(feld, mit: neu, in: w) }
                await leistenfall("H", "⌘K, Fachname unter „Fachfarben“ getippt", leiste, 0, in: w, getippt: getippt, basis: basis,
                                  zeichnet: false, seite: "die Seite „Fachfarben“ ist fort",
                                  gewechselt: { !alle(w.contentView, NSTextField.self).contains {
                                      $0.isEditable && !$0.isHiddenOrHasHiddenAncestor && $0.stringValue.hasPrefix("klickfach") } },
                                  beleg: "der Fachname ist umbenannt") {
                    speicher.planung?.fachfarben[Farbwelt.fachSchluessel(neu)] != nil
                }
                _ = await blattZu(w)
            } else {
                sag("✗ H: nicht messbar (⌘K öffnet kein Blatt mit Leiste)")
            }
            await pause(800)

            // I: Einstellungen auf „Zeitraum“, der erste Schultag getippt, dann ein Klick auf den zweiten Eintrag. Fehlt ein
            // erster Schultag oder liegt er auf dem Start, setzt der Lauf ihn vorher (wie die Eingabemessung).
            if let p = speicher.planung, p.ersterSchultag == nil || p.ersterSchultag == p.start {
                speicher.einstellungenUebernehmen(start: p.start, wochen: p.wochen, ersterSchultag: p.start.plus(tage: 2))
                await pause(300)
            }
            if let start = speicher.planung?.start, let alt = speicher.planung?.ersterSchultag,
               let w = await blattAuf({ speicher.offenerDialog = .einstellungen }), let leiste = seitenleiste(w),
               let feld = feldMit(w, alt.deutsch) {
                let neu = (alt == start.plus(tage: 1) ? start.plus(tage: 2) : start.plus(tage: 1)).deutsch
                let basis = Schreibende.ausstehend.count
                let getippt = await ueberschreiben(feld, mit: neu, in: w)
                await leistenfall("I", "Einstellungen, erster Schultag getippt", leiste, 1, in: w, getippt: getippt, basis: basis,
                                  zeichnet: false, seite: "die Seite „Zeitraum“ ist fort",
                                  gewechselt: { feldMit(w, neu) == nil },
                                  beleg: "das Feld zeigt den getippten Tag") {
                    for _ in 0..<2 where leiste.selectedRow != 0 {
                        await klicken(punkt(leiste, 0), in: w)
                        await pause(800)
                    }
                    for _ in 0..<20 where feldMit(w, neu) == nil { await pause(100) }
                    return feldMit(w, neu).map { $0.currentEditor() == nil } ?? false
                }
                _ = await blattZu(w)
            } else {
                sag("✗ I: nicht messbar (kein erster Schultag, kein Blatt, keine Leiste oder kein Feld mit dem Tag)")
                if let w = f.attachedSheet { _ = await blattZu(w) }
            }

            await pause(800)
            if f.attachedSheet == nil {
                taste("l", code: 37, [.command], in: f)
                for _ in 0..<40 where f.attachedSheet == nil { await pause(150) }
            }
            if let b = f.attachedSheet, let gruppen2 = huellen(b).min(by: { links($0) < links($1) }) {
                await pause(1500)
                if gruppen2.selectedRowIndexes.count != 1 { await klicken(punkt(gruppen2, 0), in: b); await pause(800) }
                // Die Mitglieder stehen in einer Spalte „Mitglied“ als „Nachname, Vorname“.
                let mitglieder = mitgliedertabelle(b, ohne: gruppen2)
                if let mitglieder, mitglieder.numberOfRows >= 2, mitglieder.numberOfColumns >= 1,
                   let hk = mitglieder.dataSource as? Huellkoordinator {
                    let spalte = 0
                    @MainActor func nachname(_ zeile: Int) -> String {
                        (hk.tipptext(spalte, zeile) ?? "").components(separatedBy: ", ").first ?? ""
                    }
                    // Die Person wählen, notfalls mit einem zweiten Klick — das ist Vorbereitung, nicht der gemessene Klick.
                    for _ in 0..<2 where mitglieder.selectedRowIndexes != IndexSet(integer: 0) {
                        await klicken(punkt(mitglieder, 0), in: b)
                        await pause(800)
                    }
                    let person = hk.kennungen.first
                    let name = nachname(0)
                    if mitglieder.selectedRowIndexes == IndexSet(integer: 0), !name.isEmpty,
                       let feld = alle(b.contentView, NSTextField.self).first(where: {
                           $0.isEditable && $0.stringValue == name && !$0.isHiddenOrHasHiddenAncestor }) {
                        b.makeFirstResponder(feld)
                        await pause(300)
                        feld.currentEditor()?.selectAll(nil)
                        tippen("Zzmessung", in: b)
                        await pause(600)
                        let folge = hk.kennungen
                        let ziel = folge[1]
                        sag("E: Nachname „Zzmessung“ getippt, Tastatur bei \(ersthelfer(b)), klicke Zeile 1")
                        await klicken(punkt(mitglieder, 1), in: b)
                        await pause(800)
                        let jetzt = hk.kennungen
                        let zielzeile = jetzt.firstIndex(of: ziel)
                        let getroffen = zielzeile.map { mitglieder.selectedRowIndexes == IndexSet(integer: $0) } ?? false
                        let uebernommen = person.flatMap { jetzt.firstIndex(of: $0) }.map { nachname($0) }
                        // Ohne neue Folge misst der Fall nicht, was er soll (N1): dann rot.
                        let gruen = getroffen && uebernommen == "Zzmessung" && jetzt != folge
                        gemessen.append("E")
                        sag("\(gruen ? "✓" : "✗") E (N1): Nachname übernommen \(uebernommen == "Zzmessung" ? "ja" : "nein"), Folge "
                            + "\(jetzt == folge ? "gleich" : "neu"), der erste Klick wählt die angeklickte Person: "
                            + "\(getroffen ? "ja" : "nein") (gewählt \(liste(mitglieder.selectedRowIndexes)), die Person jetzt in "
                            + "Zeile \(zielzeile.map(String.init) ?? "–"))")
                        if !getroffen, let zielzeile {
                            await klicken(punkt(mitglieder, zielzeile), in: b)
                            await pause(800)
                            sag("  Auskunft: nach einem zweiten Klick gewählt \(liste(mitglieder.selectedRowIndexes))")
                        }
                    } else {
                        sag("✗ E: nicht messbar (gewählt \(liste(mitglieder.selectedRowIndexes)), Nachname „\(name)“, "
                            + "kein Feld mit diesem Text)")
                    }
                } else {
                    let tabelle = mitglieder.map { "\($0.numberOfRows) Zeilen, \($0.numberOfColumns) Spalten" } ?? "keine Tabelle"
                    sag("✗ E: nicht messbar (Mitglieder: \(tabelle))")
                }
            } else {
                sag("✗ E: nicht messbar (⌘L öffnet kein Blatt)")
            }
            let soll = ["A", "B", "A2", "B2", "B3", "C", "D", "E", "G", "H", "I"]
            let fehlend = soll.filter { !gemessen.contains($0) }
            sag("\(fehlend.isEmpty ? "✓" : "✗") \(soll.count - fehlend.count) von \(soll.count) Fällen gemessen"
                + (fehlend.isEmpty ? "" : ", es fehlt \(fehlend.joined(separator: ", "))"))
            await ende()
        }
    }
}
