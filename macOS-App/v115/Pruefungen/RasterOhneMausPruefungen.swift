// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Das Raster ohne Maus (seit 3.1.0; G110-34, E2443) ─────────────────────
// Das Raster hält die Tastatur, nicht die einzelne Zelle. Bis 3.0.5 nahm eine leere Zelle sie nicht an: Sie blieb bei der Kachel,
// die zuvor gewählt war, und ⏎ öffnete deren Vorhaben. Gemessen wird am ganzen Raster in einem Fenster, das nie auf den
// Bildschirm kommt. ⌃⏎ erkennt macOS vor der App; hier zählt, welche Zelle dann gemeint ist.
@Suite("Raster ohne Maus: Pfeiltasten, ⏎, ⇥, Kachelmenü und Bedienungshilfen (G110-34)")
@MainActor
struct RasterOhneMausPruefungen {

    /// Was niemand beantwortet, zählt das Fenster, statt einen Ton zu geben.
    private final class Fenster: NSWindow {
        var unbeantwortet = 0
        override func noResponder(for selektor: Selector) { unbeantwortet += 1 }
    }

    private enum Pfeil: UInt16 {
        case links = 123, rechts, unten, oben

        var zeichen: String {
            let wert = switch self {
            case .links: NSLeftArrowFunctionKey
            case .rechts: NSRightArrowFunctionKey
            case .unten: NSDownArrowFunctionKey
            case .oben: NSUpArrowFunctionKey
            }
            return UnicodeScalar(UInt32(wert)).map { String($0) } ?? ""
        }
    }

    /// Das Raster eines Speichers im Fenster.
    @MainActor
    private final class Aufbau {
        let speicher: Planungsspeicher
        let fenster: Fenster
        let inhalt: NSView
        let blatt: Rastersammelblatt
        let roller: NSScrollView

        init(_ planung: Planung) throws {
            speicher = Planungsspeicher(vorschau: planung)
            let flaeche = NSRect(x: 0, y: 0, width: 1400, height: 700)
            inhalt = NSHostingView(rootView: Raster().environment(speicher).frame(width: flaeche.width, height: flaeche.height))
            inhalt.frame = flaeche
            fenster = Fenster(contentRect: flaeche, styleMask: [.titled], backing: .buffered, defer: false)
            fenster.isReleasedWhenClosed = false
            fenster.contentView = inhalt
            Self.anordnen(inhalt)
            let gefunden = Self.alle(Rastersammelblatt.self, in: inhalt).first
            blatt = try #require(gefunden, "das Raster steht im Fenster")
            let rollbereich = blatt.enclosingScrollView
            roller = try #require(rollbereich)
            fenster.recalculateKeyViewLoop()
        }

        static func alle<T: NSView>(_ art: T.Type, in ansicht: NSView) -> [T] {
            ((ansicht as? T).map { [$0] } ?? []) + ansicht.subviews.flatMap { alle(art, in: $0) }
        }

        /// Was ansteht, in einzelnen Durchgängen der Ereignisschleife ohne Warten.
        static func anordnen(_ inhalt: NSView) {
            for _ in 0..<12 {
                inhalt.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0, false)
            }
        }

        func anordnen() { Self.anordnen(inhalt) }

        func kachel(_ id: String) throws -> Kachelansicht {
            let gefunden = Self.alle(Kachelansicht.self, in: blatt).first { $0.stand?.vorhaben.id == id }
            return try #require(gefunden, "die Kachel „\(id)“ ist im Bild")
        }

        func zelle(_ zeile: Int, _ woche: Int) throws -> Zellenkoerper {
            let gefunden = Self.alle(Zellenkoerper.self, in: blatt).first { $0.zeile == zeile && $0.woche == woche }
            return try #require(gefunden, "die Zelle \(zeile)/\(woche) ist im Bild")
        }

        /// Die gewählte Zelle als „Zeile/Woche“.
        var ziel: String {
            guard let ort = speicher.zielzelle, let klassen = speicher.planung?.klassen else { return "keine" }
            return "\(klassen.firstIndex { $0.id == ort.klasse } ?? -1)/\(ort.woche)"
        }

        /// Wer die Tastatur hat: das Raster, eine Kachel mit ihrer Kennung oder etwas anderes.
        var tastatur: String {
            let halter = fenster.firstResponder
            if halter === blatt { return "Raster" }
            if let kachel = halter as? Kachelansicht { return "Kachel \(kachel.stand?.vorhaben.id ?? "?")" }
            return halter.map { String(describing: type(of: $0)) } ?? "niemand"
        }

        func taste(_ code: UInt16, _ zeichen: String, _ dazu: NSEvent.ModifierFlags = []) throws {
            let ereignis = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: dazu, timestamp: 0,
                                            windowNumber: fenster.windowNumber, context: nil, characters: zeichen,
                                            charactersIgnoringModifiers: zeichen, isARepeat: false, keyCode: code)
            fenster.sendEvent(try #require(ereignis))
        }

        func pfeil(_ pfeil: Pfeil, _ dazu: NSEvent.ModifierFlags = []) throws {
            try taste(pfeil.rawValue, pfeil.zeichen, dazu.union([.function, .numericPad]))
        }

        func eingabe() throws { try taste(36, "\r") }

        /// ⇥. Hat noch niemand die Tastatur, beginnt der Weg am Inhalt des Fensters: So hält es macOS bei einem Fenster im Bild,
        /// dieses hier steht nie dort.
        func tabulator() {
            if fenster.firstResponder === fenster { fenster.selectKeyView(following: inhalt) } else { fenster.selectNextKeyView(nil) }
        }

        func tabulatorZurueck() { fenster.selectPreviousKeyView(nil) }

        /// Ein Klick in die Mitte der Ansicht: Was dort wirklich liegt, bekommt ihn. Über `sendEvent` käme er nicht an, das Fenster
        /// steht nicht auf dem Bildschirm.
        func klick(_ ansicht: NSView, mal: Int = 1) throws {
            let punkt = ansicht.convert(NSPoint(x: ansicht.bounds.midX, y: ansicht.bounds.midY), to: nil)
            let getroffen = inhalt.hitTest(inhalt.superview?.convert(punkt, from: nil) ?? punkt)
            let ziel = try #require(getroffen, "an der Stelle liegt nichts")
            try #require(ziel === ansicht, "der Klick trifft \(type(of: ziel)) statt \(type(of: ansicht))")
            func ereignis(_ art: NSEvent.EventType) throws -> NSEvent {
                let maus = NSEvent.mouseEvent(with: art, location: punkt, modifierFlags: [], timestamp: 0,
                                              windowNumber: fenster.windowNumber, context: nil, eventNumber: 0, clickCount: mal,
                                              pressure: 1)
                return try #require(maus)
            }
            ziel.mouseDown(with: try ereignis(.leftMouseDown))
            ziel.mouseUp(with: try ereignis(.leftMouseUp))
        }

        func rollen(bis x: CGFloat) {
            roller.contentView.scroll(to: NSPoint(x: x, y: 0))
            roller.reflectScrolledClipView(roller.contentView)
            anordnen()
        }
    }

    private static let start = "2026-08-10"

    private static func leer(wochen: Int) throws -> Planung {
        Planung.leer(titel: "Raster", start: try #require(Tag(iso: start)), wochen: wochen, basis: "",
                     klassen: Standardkurse.aufbauen([("K6a", "Informatik"), ("K8b", "Chemie"), ("K9c", "Biologie")]), fachfarben: [:])
    }

    /// Fünf Vorhaben in zwanzig Wochen: a und b in 0/0, c in 0/2, d in 1/1, e in 2/0.
    private static func planung() throws -> Planung {
        var p = try leer(wochen: 20)
        let klassen = p.klassen.map(\.id)
        func vorhaben(_ id: String, _ zeile: Int, _ woche: Int, _ titel: String) -> Vorhaben {
            Vorhaben(id: id, klasseId: klassen[zeile], woche: woche, titel: titel, text: "", erledigt: false,
                     materialien: [Material(titel: "Blatt.pdf", pfad: "Ordner/Blatt.pdf")], links: [])
        }
        p.eintraege = [vorhaben("a", 0, 0, "Bits"), vorhaben("b", 0, 0, "Bytes"), vorhaben("c", 0, 2, "Schleifen"),
                       vorhaben("d", 1, 1, "Atome"), vorhaben("e", 2, 0, "Zelle")]
        return p
    }

    /// In jeder Zelle ein Vorhaben „v<Zeile>-<Woche>“.
    private static func volle(wochen: Int) throws -> Planung {
        var p = try leer(wochen: wochen)
        p.eintraege = (0..<wochen).flatMap { woche in
            p.klassen.enumerated().map { zeile, klasse in
                Vorhaben(id: "v\(zeile)-\(woche)", klasseId: klasse.id, woche: woche, titel: "Vorhaben \(zeile)/\(woche)", text: "",
                         erledigt: false, materialien: [], links: [])
            }
        }
        return p
    }

    // ── Punkt 1: Pfeiltasten, ⏎, ⇥, Einfügen ──────────────────────────────

    @Test("G110-34 (1): Eine Pfeiltaste wählt die Nachbarzelle an, am Rand bleibt die Wahl stehen, und nach 25 Schritten ist die letzte Woche im Bild")
    func pfeiltasten() throws {
        let a = try Aufbau(Self.planung())
        try a.klick(a.zelle(1, 0))
        #expect(a.ziel == "1/0", "angeklickt")
        var weg: [String] = []
        for pfeil in [Pfeil.rechts, .rechts, .unten, .links, .oben, .oben, .oben, .links, .links] {
            try a.pfeil(pfeil)
            weg.append(a.ziel)
        }
        #expect(weg == ["1/1", "1/2", "2/2", "2/1", "1/1", "0/1", "0/1", "0/0", "0/0"], "\(weg)")
        #expect(a.speicher.auswahl.isEmpty, "gewählt ist die Zelle, kein Vorhaben")
        #expect(a.fenster.unbeantwortet == 0, "jede Taste ist beantwortet, auch am Rand — \(a.fenster.unbeantwortet)")

        for _ in 0..<25 { try a.pfeil(.rechts) }
        a.anordnen()
        #expect(a.ziel == "0/19", "die letzte Woche — \(a.ziel)")
        let letzte = NSRect(x: 19 * a.speicher.spaltenbreite, y: 0, width: a.speicher.spaltenbreite, height: 10)
        #expect(a.blatt.visibleRect.contains(letzte), "sie ist im Bild — \(a.blatt.visibleRect)")
        for _ in 0..<25 { try a.pfeil(.links) }
        a.anordnen()
        #expect(a.ziel == "0/0" && a.roller.contentView.bounds.minX == 0, "zurück am Anfang — \(a.ziel)")

        // Mit einer Zusatztaste gehört der Pfeil dem Menü oder niemandem.
        for dazu in [NSEvent.ModifierFlags.shift, .option, .control, .command] {
            try a.pfeil(.rechts, dazu)
            #expect(a.ziel == "0/0", "mit Zusatztaste \(dazu.rawValue) wandert nichts — \(a.ziel)")
        }
    }

    @Test("G110-34 (1): Ist noch nichts gewählt, beginnt die erste Pfeiltaste an der ersten Zelle, die ganz im Bild ist; ist ein Vorhaben gewählt, an seiner Zelle")
    func ersterSchritt() throws {
        let a = try Aufbau(Self.planung())
        a.rollen(bis: 1000)
        a.fenster.makeFirstResponder(a.blatt)
        try a.pfeil(.links)
        let erste = Int((1000 / a.speicher.spaltenbreite).rounded(.up))
        #expect(a.ziel == "0/\(erste)", "\(a.ziel) statt 0/\(erste)")
        a.rollen(bis: 0)
        try a.klick(a.kachel("a"))
        #expect(a.tastatur == "Kachel a" && a.ziel == "keine")
        try a.pfeil(.rechts)
        #expect(a.ziel == "0/1" && a.speicher.auswahl.isEmpty, "von der Kachel in die nächste Zelle — \(a.ziel)")
        try a.pfeil(.rechts)
        #expect(a.ziel == "0/2", "und weiter — \(a.ziel)")
    }

    @Test("G110-34 (1): ⏎ öffnet in der angesteuerten Zelle ein neues Vorhaben mit ihrer Klasse und Woche, auch wenn dort schon eines liegt (E2446)")
    func eingabeLegtAn() throws {
        let a = try Aufbau(Self.planung())
        try a.klick(a.zelle(1, 0))
        try a.pfeil(.unten)
        try a.pfeil(.rechts)
        try a.eingabe()
        let klassen = try #require(a.speicher.planung?.klassen)
        let leere = a.speicher.vorhabenDialog
        #expect(leere != nil && leere?.vorhabenId == nil && leere?.klasseId == klassen[2].id && leere?.woche == 1,
                "leere Zelle 2/1 — \(leere?.vorhabenId ?? "neu"), Woche \(leere?.woche ?? -1)")
        a.speicher.vorhabenDialog = nil
        try a.pfeil(.links)   // dort liegt „Zelle“
        try a.eingabe()
        let belegte = a.speicher.vorhabenDialog
        #expect(belegte != nil && belegte?.vorhabenId == nil && belegte?.klasseId == klassen[2].id && belegte?.woche == 0,
                "belegte Zelle 2/0 — \(belegte?.vorhabenId ?? "neu"), Woche \(belegte?.woche ?? -1)")
        a.speicher.vorhabenDialog = nil
    }

    @Test("G110-34 (1): ⇥ führt vom Raster zum ersten Vorhaben ab der gewählten Zelle, ⇧⇥ von dort zum vorigen")
    func tabulator() throws {
        let a = try Aufbau(Self.planung())
        try a.klick(a.zelle(0, 1))
        #expect(a.tastatur == "Raster", "die Tastatur ist am Raster — \(a.tastatur)")
        a.fenster.selectNextKeyView(nil)
        #expect(a.tastatur == "Kachel c" && a.speicher.auswahl == ["c"] && a.ziel == "keine", "ab 0/1 — \(a.tastatur)")
        a.fenster.selectPreviousKeyView(nil)
        #expect(a.tastatur == "Kachel b", "zurück — \(a.tastatur)")
        try a.klick(a.zelle(1, 2))
        a.fenster.selectNextKeyView(nil)
        #expect(a.tastatur == "Kachel e", "in der nächsten Zeile — \(a.tastatur)")
    }

    @Test("G110-34 (1): Eingefügt wird in der angesteuerten Zelle")
    func einfuegen() throws {
        let a = try Aufbau(Self.planung())
        a.speicher.anwaehlen(vorhaben: "a")
        a.speicher.kopieren()
        try a.klick(a.zelle(1, 0))
        try a.pfeil(.unten)
        try a.pfeil(.rechts)
        let vorher = Set(a.speicher.planung?.eintraege.map(\.id) ?? [])
        a.speicher.einfuegen()
        let neue = a.speicher.planung?.eintraege.filter { !vorher.contains($0.id) } ?? []
        #expect(neue.count == 1 && neue.first?.klasseId == a.speicher.planung?.klassen[2].id && neue.first?.woche == 1,
                "\(neue.map { "\($0.titel), Woche \($0.woche)" })")
    }

    @Test("G110-34 (1): Steht ein Titelfeld offen, gilt der getippte Titel, und die angeklickte Zelle bekommt Wahl und Tastatur")
    func offenerTitel() throws {
        let a = try Aufbau(Self.planung())
        try a.kachel("a").titelBearbeiten()
        let schreibmarke = a.fenster.firstResponder as? NSTextView
        let feld = try #require(schreibmarke, "das Feld hat die Schreibmarke")
        feld.insertText("Bits neu", replacementRange: NSRange(location: 0, length: feld.string.utf16.count))
        try a.klick(a.zelle(1, 2))
        #expect(a.speicher.planung?.eintraege.first { $0.id == "a" }?.titel == "Bits neu", "der Titel gilt")
        #expect(a.ziel == "1/2" && a.speicher.auswahl.isEmpty, "gewählt ist die Zelle — \(a.ziel), \(a.speicher.auswahl.sorted())")
        #expect(a.tastatur == "Raster", "\(a.tastatur)")
        try a.eingabe()
        #expect(a.speicher.vorhabenDialog?.woche == 2 && a.speicher.vorhabenDialog?.vorhabenId == nil, "⏎ gilt der Zelle")
        a.speicher.vorhabenDialog = nil
    }

    @Test("G110-34 (1): Ein leeres Raster lässt sich bedienen: ⇥, eine Pfeiltaste und ⏎ legen das erste Vorhaben an")
    func leeresRaster() throws {
        let a = try Aufbau(Self.leer(wochen: 20))
        a.tabulator()
        #expect(a.tastatur == "Raster", "\(a.tastatur)")
        try a.pfeil(.unten)
        #expect(a.ziel == "0/0", "\(a.ziel)")
        try a.eingabe()
        let entwurf = a.speicher.vorhabenDialog
        #expect(entwurf != nil && entwurf?.vorhabenId == nil && entwurf?.woche == 0 && entwurf?.klasseId == a.speicher.planung?.klassen.first?.id)
        a.speicher.vorhabenDialog = nil
    }

    // ── Punkt 2: Klick auf eine leere Zelle ───────────────────────────────

    @Test("G110-34 (2): Nach einem Klick auf eine leere Zelle gilt ⏎ dieser Zelle, nicht dem Vorhaben, das zuvor gewählt war")
    func eingabeNachKlick() throws {
        let a = try Aufbau(Self.planung())
        try a.klick(a.kachel("a"))
        #expect(a.speicher.auswahl == ["a"], "„Bits“ ist gewählt")
        try a.klick(a.zelle(1, 0))
        #expect(a.ziel == "1/0" && a.speicher.auswahl.isEmpty)
        try a.eingabe()
        let entwurf = a.speicher.vorhabenDialog
        #expect(entwurf?.vorhabenId == nil, "geöffnet: \(entwurf?.titel ?? "nichts")")
        #expect(entwurf?.woche == 0 && entwurf?.klasseId == a.speicher.planung?.klassen[1].id)
        a.speicher.vorhabenDialog = nil
        // Der Doppelklick auf die freie Fläche legt an wie bisher.
        try a.klick(a.zelle(2, 2), mal: 2)
        #expect(a.speicher.vorhabenDialog?.vorhabenId == nil && a.speicher.vorhabenDialog?.woche == 2, "Doppelklick")
        a.speicher.vorhabenDialog = nil
    }

    // ── Punkt 3: ⌘+, ⌘− und Rollen ────────────────────────────────────────

    enum Wahl: String, CaseIterable, Sendable { case klick = "mit der Maus", tabulator = "mit ⇥" }

    @Test("G110-34 (3): Nach ⌘+ und ⌘− und nach dem Rollen über 40 Wochen bleibt das Vorhaben gewählt, die Tastatur bleibt im Raster, und ⏎ öffnet es",
          arguments: Wahl.allCases)
    func wahlBleibt(_ wahl: Wahl) throws {
        let a = try Aufbau(Self.volle(wochen: 40))
        switch wahl {
        case .klick: try a.klick(a.kachel("v1-1"))
        case .tabulator:
            for _ in 0..<60 where a.speicher.auswahl != ["v1-1"] { a.tabulator() }
        }
        #expect(a.speicher.auswahl == ["v1-1"] && a.tastatur == "Kachel v1-1", "Vorbedingung — \(a.tastatur)")

        func gilt(_ nach: String) throws {
            #expect(a.speicher.auswahl == ["v1-1"], "\(nach): gewählt \(a.speicher.auswahl.sorted())")
            #expect(a.tastatur == "Raster" || a.tastatur == "Kachel v1-1", "\(nach): \(a.tastatur)")
            try a.eingabe()
            #expect(a.speicher.vorhabenDialog?.vorhabenId == "v1-1", "\(nach), ⏎: \(a.speicher.vorhabenDialog?.vorhabenId ?? "nichts")")
            a.speicher.vorhabenDialog = nil
        }
        a.speicher.spaltenbreite += Kennwerte.spalteRaster
        a.anordnen()
        try gilt("⌘+")
        a.speicher.spaltenbreite -= Kennwerte.spalteRaster
        a.anordnen()
        try gilt("⌘−")
        for x in stride(from: CGFloat(200), through: 9000, by: 400) { a.rollen(bis: x) }
        try gilt("gerollt")
        // Eine Pfeiltaste geht vom gewählten Vorhaben aus und holt die Zelle zurück ins Bild.
        try a.pfeil(.rechts)
        a.anordnen()
        #expect(a.ziel == "1/2", "\(a.ziel)")
        let dort = try a.zelle(1, 2)
        #expect(a.blatt.visibleRect.contains(dort.convert(dort.bounds, to: a.blatt)), "wieder im Bild — \(a.blatt.visibleRect)")
    }

    @Test("G110-34 (3): Die gewählte Zelle bleibt bei ⌘+ gewählt, und ⏎ gilt ihr")
    func zelleBleibt() throws {
        let a = try Aufbau(Self.planung())
        try a.klick(a.zelle(1, 2))
        a.speicher.spaltenbreite += Kennwerte.spalteRaster
        a.anordnen()
        #expect(a.ziel == "1/2" && a.tastatur == "Raster" && a.speicher.auswahl.isEmpty, "\(a.ziel), \(a.tastatur)")
        try a.eingabe()
        #expect(a.speicher.vorhabenDialog?.vorhabenId == nil && a.speicher.vorhabenDialog?.woche == 2)
        a.speicher.vorhabenDialog = nil
    }

    /// Wie `planung()`, dazu zwei Vorhaben in 0/3: Die Zeile bleibt gleich hoch, wenn sich 0/0 ändert, und das Raster belegt seine
    /// Kacheln neu, statt sie neu aufzubauen.
    private static func gleichHoch() throws -> Planung {
        var p = try planung()
        for id in ["x", "y"] {
            p.eintraege.append(Vorhaben(id: id, klasseId: p.klassen[0].id, woche: 3, titel: "Hoch \(id)", text: "", erledigt: false,
                                        materialien: p.eintraege[0].materialien, links: []))
        }
        return p
    }

    /// Das Vorhaben, dessen Titelfeld offen steht.
    private static func titelfeld(_ a: Aufbau) -> String? {
        Aufbau.alle(Kachelansicht.self, in: a.blatt)
            .first { !Aufbau.alle(NSTextField.self, in: $0).filter(\.isEditable).isEmpty }?.stand?.vorhaben.id
    }

    @Test("G110-34 (3): ⏎ und ⌥⏎ gelten dem hervorgehobenen Vorhaben, auch wenn ⌥⌘↓ es in der Zelle nach unten geschoben hat")
    func tastaturFolgtDemUmordnen() throws {
        let a = try Aufbau(Self.gleichHoch())
        try a.klick(a.kachel("a"))
        a.speicher.auswahlReihen(nachOben: false)
        a.anordnen()
        #expect(a.speicher.auswahl == ["a"] && a.tastatur == "Raster", "\(a.speicher.auswahl.sorted()), \(a.tastatur)")
        try a.eingabe()
        #expect(a.speicher.vorhabenDialog?.vorhabenId == "a", "geöffnet: \(a.speicher.vorhabenDialog?.vorhabenId ?? "nichts")")
        a.speicher.vorhabenDialog = nil
        a.anordnen()
        try a.taste(36, "\r", .option)
        #expect(Self.titelfeld(a) == "a", "Titelfeld an \(Self.titelfeld(a) ?? "nichts")")
    }

    @Test("G110-34 (3): Nach dem Entfernen gelten ⏎ und Pfeiltasten der Zelle, die dann als gewählt hervorgehoben ist",
          arguments: [("a", "0/0", "0/1"), ("c", "0/2", "0/3")])
    func tastaturNachDemEntfernen(_ id: String, _ zelle: String, _ rechts: String) throws {
        let a = try Aufbau(Self.gleichHoch())
        try a.klick(a.kachel(id))
        a.speicher.vorhabenLoeschen(id, ort: .hauptansicht)
        a.speicher.rueckfrageBeantworten(true)
        a.anordnen()
        #expect(a.ziel == zelle && a.tastatur == "Raster", "\(a.ziel), \(a.tastatur)")
        try a.eingabe()
        let blatt = try #require(a.speicher.vorhabenDialog, "⏎ öffnet ein Blatt")
        #expect(blatt.vorhabenId == nil, "ein neues Vorhaben, nicht \(blatt.vorhabenId ?? "")")
        a.speicher.vorhabenDialog = nil
        a.anordnen()
        try a.pfeil(.rechts)
        #expect(a.ziel == rechts && a.fenster.unbeantwortet == 0, "\(a.ziel)")
    }

    @Test("G110-34 (3): Nach ⌘+ gelten auch ⌃⏎, ⌥⏎, ⇥ und die Bedienungshilfen dem gewählten Vorhaben")
    func rasterKenntDasGewaehlteVorhaben() throws {
        let a = try Aufbau(Self.planung())
        var gemeint: [String] = []
        a.blatt.menueAn = { ansicht, _ in gemeint.append((ansicht as? Kachelansicht)?.stand?.vorhaben.id ?? "keine Kachel") }
        try a.klick(a.kachel("d"))
        a.speicher.spaltenbreite += 40
        a.anordnen()
        #expect(a.speicher.auswahl == ["d"] && a.tastatur == "Raster", "Vorbedingung — \(a.tastatur)")
        a.blatt.showContextMenuForSelection(nil)
        #expect(gemeint == ["d"], "⌃⏎ — \(gemeint)")
        #expect((a.blatt.accessibilityFocusedUIElement as? Kachelansicht)?.stand?.vorhaben.id == "d", "die Bedienungshilfen")
        a.tabulator()
        #expect(a.speicher.auswahl == ["e"], "⇥ führt zum nächsten — \(a.speicher.auswahl.sorted())")
        try a.klick(a.kachel("d"))
        a.speicher.spaltenbreite -= 40
        a.anordnen()
        try a.taste(36, "\r", .option)
        #expect(Self.titelfeld(a) == "d", "⌥⏎ — \(Self.titelfeld(a) ?? "nichts")")
    }

    @Test("G110-34 (3): Nach ⌘+ geht ⇧⇥ zum vorigen Vorhaben, und nach dem letzten beginnt ⇥ wieder beim ersten, wie ohne ⌘+")
    func tabulatorAnDenRaendern() throws {
        let a = try Aufbau(Self.planung())
        try a.klick(a.kachel("e"))
        a.tabulator()
        a.tabulator()
        #expect(a.speicher.auswahl == ["a"], "ohne ⌘+, von der letzten Kachel über das Raster — \(a.speicher.auswahl.sorted())")
        try a.klick(a.kachel("e"))
        a.speicher.spaltenbreite += 40
        a.anordnen()
        #expect(a.speicher.auswahl == ["e"] && a.tastatur == "Raster", "Vorbedingung — \(a.tastatur)")
        a.tabulator()
        #expect(a.speicher.auswahl == ["a"], "⇥ — \(a.speicher.auswahl.sorted())")
        try a.klick(a.kachel("e"))
        a.speicher.spaltenbreite -= 40
        a.anordnen()
        a.tabulatorZurueck()
        #expect(a.speicher.auswahl == ["d"], "⇧⇥ — \(a.speicher.auswahl.sorted())")
    }

    @Test("G110-34 (3): Ist die Kachel mit der Tastatur nicht mehr gewählt, gilt ⏎ dem Hervorgehobenen, auch nach dem Rechtsklick auf eine andere")
    func tastaturFolgtDerAuswahl() throws {
        let a = try Aufbau(Self.planung())
        try a.klick(a.kachel("a"))
        let rechts = NSEvent.mouseEvent(with: .rightMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                                        windowNumber: a.fenster.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        _ = try a.kachel("d").menu(for: try #require(rechts))
        a.anordnen()
        #expect(a.speicher.auswahl == ["d"] && a.tastatur == "Raster", "\(a.speicher.auswahl.sorted()), \(a.tastatur)")
        try a.eingabe()
        #expect(a.speicher.vorhabenDialog?.vorhabenId == "d", "geöffnet: \(a.speicher.vorhabenDialog?.vorhabenId ?? "nichts")")
        a.speicher.vorhabenDialog = nil
        a.anordnen()

        // Mehrere gewählt, die Kachel mit der Tastatur zuletzt abgewählt, wie mit ⌘ und Klick.
        try a.klick(a.kachel("a"))
        for id in ["b", "d", "a"] { a.speicher.anwaehlen(vorhaben: id, erweitern: true) }
        a.anordnen()
        #expect(a.speicher.auswahl == ["b", "d"] && a.tastatur == "Raster", "\(a.speicher.auswahl.sorted()), \(a.tastatur)")
        try a.eingabe()
        #expect(a.speicher.vorhabenDialog == nil, "⏎ öffnet kein abgewähltes Vorhaben")
        try a.pfeil(.rechts)
        #expect(a.ziel == "0/1", "ab dem ersten gewählten — \(a.ziel)")
    }

    // ── Punkt 4: Kachelmenü und Bedienungshilfen ──────────────────────────

    @Test("G110-34 (4): Das Kachelmenü führt unter „Titel ändern“ den Eintrag zum Durchgeführten; er schaltet um, und ⌘Z nimmt es zurück")
    func kachelmenue() throws {
        let a = try Aufbau(Self.planung())
        func eintrag(_ titel: String) throws -> NSMenuItem {
            let ereignis = NSEvent.mouseEvent(with: .rightMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
                                              windowNumber: a.fenster.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            let menue = try a.kachel("a").menu(for: try #require(ereignis))
            let eintraege = try #require(menue).items
            let stelle = eintraege.firstIndex { $0.title == titel }
            let gefunden = try #require(stelle, "„\(titel)“ fehlt — \(eintraege.prefix(4).map(\.title))")
            #expect(gefunden > 0 && eintraege[gefunden - 1].title == "Titel ändern", "unter „Titel ändern“")
            return eintraege[gefunden]
        }
        func waehlen(_ eintrag: NSMenuItem) throws {
            NSApplication.shared.sendAction(try #require(eintrag.action), to: eintrag.target, from: eintrag)
            a.anordnen()
        }
        func durchgefuehrt() -> Bool? { a.speicher.planung?.eintraege.first { $0.id == "a" }?.erledigt }
        try waehlen(eintrag("Als durchgeführt kennzeichnen"))
        #expect(durchgefuehrt() == true)
        _ = try eintrag("Als noch offen führen")
        a.speicher.widerrufen()
        a.anordnen()
        #expect(durchgefuehrt() == false, "⌘Z nimmt es zurück")
        _ = try eintrag("Als durchgeführt kennzeichnen")
    }

    @Test("G110-34 (4): Für VoiceOver öffnet „Drücken“ das Vorhaben, und die Aktionen der Kachel nennen den Haken und jede Datei")
    func kachelFuerVoiceOver() throws {
        let daten = Rasterdaten(try Self.planung(), stand: 1, breite: 280)
        let stand = try #require(daten.kacheln(zeile: 0, woche: 0).first)
        let kachel = Kachelansicht(frame: NSRect(x: 0, y: 0, width: 280, height: stand.hoehe))
        var notiert: [String] = []
        var griffe = Kachelansicht.Griffe()
        griffe.oeffnen = { notiert.append("Öffnen \($0)") }
        griffe.erledigtUmschalten = { notiert.append("Haken \($0)") }
        griffe.materialOeffnen = { notiert.append("Datei \($0)") }
        kachel.setzen(stand, ton: Farbwelt.ton(0), angewaehlt: false, griffe: griffe)
        #expect(kachel.accessibilityPerformPress() && notiert == ["Öffnen a"], "Drücken — \(notiert)")
        notiert = []
        let aktionen = kachel.accessibilityCustomActions() ?? []
        #expect(aktionen.map(\.name) == ["Als durchgeführt kennzeichnen", "Datei öffnen: Blatt.pdf"], "\(aktionen.map(\.name))")
        // Hinter einem offenen Blatt geschieht nichts.
        griffe.gesperrt = { true }
        kachel.setzen(stand, ton: Farbwelt.ton(0), angewaehlt: false, griffe: griffe)
        #expect(!kachel.accessibilityPerformPress() && aktionen.allSatisfy { $0.handler?() == false } && notiert.isEmpty, "gesperrt — \(notiert)")
        griffe.gesperrt = { false }
        kachel.setzen(stand, ton: Farbwelt.ton(0), angewaehlt: false, griffe: griffe)
        for aktion in aktionen { #expect(aktion.handler?() == true, "\(aktion.name)") }
        #expect(notiert == ["Haken a", "Datei Ordner/Blatt.pdf"], "\(notiert)")

        var fertig = try Self.planung()
        fertig.eintraege[0].erledigt = true
        let danach = try #require(Rasterdaten(fertig, stand: 2, breite: 280).kacheln(zeile: 0, woche: 0).first)
        kachel.setzen(danach, ton: Farbwelt.ton(0), angewaehlt: false, griffe: griffe)
        #expect(kachel.accessibilityCustomActions()?.first?.name == "Als noch offen führen")
    }

    @Test("G110-34 (4): Solange ein Blatt offen ist, öffnet „Drücken“ im Raster kein Vorhaben")
    func hinterEinemBlatt() throws {
        let a = try Aufbau(Self.planung())
        a.speicher.offenerDialog = .hilfe
        a.anordnen()
        #expect(try !a.kachel("a").accessibilityPerformPress() && a.speicher.vorhabenDialog == nil, "das Blatt ist offen")
        a.speicher.offenerDialog = nil
        a.anordnen()
        #expect(try a.kachel("a").accessibilityPerformPress() && a.speicher.vorhabenDialog?.vorhabenId == "a", "ohne Blatt")
    }

    @Test("G110-34 (4): Die Bedienungshilfen stehen auf der gewählten Zelle, nicht auf dem ganzen Raster; ihr gilt auch das Kontextmenü der Tastatur")
    func fokusAufDerZelle() throws {
        let a = try Aufbau(Self.planung())
        try a.klick(a.zelle(1, 1))
        let zelle = a.blatt.accessibilityFocusedUIElement as? Zellenkoerper
        #expect(zelle?.zeile == 1 && zelle?.woche == 1, "\(zelle?.zeile ?? -1)/\(zelle?.woche ?? -1)")
        try a.pfeil(.rechts)
        let naechste = a.blatt.accessibilityFocusedUIElement as? Zellenkoerper
        #expect(naechste?.zeile == 1 && naechste?.woche == 2, "\(naechste?.zeile ?? -1)/\(naechste?.woche ?? -1)")
        var gemeint: [NSView] = []
        a.blatt.menueAn = { ansicht, _ in gemeint.append(ansicht) }
        a.blatt.showContextMenuForSelection(nil)
        #expect(gemeint.count == 1 && gemeint.first === naechste, "⌃⏎ öffnet das Menü dieser Zelle")
    }
}
