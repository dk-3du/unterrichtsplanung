// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Köpfe und Sitzplan für die Bedienungshilfen (seit 3.1.0; G110-34, E2443) ──
// Was der Mauszeiger erst hervorholt, fehlte VoiceOver: SwiftUI nimmt einen durchsichtigen Knopf aus dem Baum der
// Bedienungshilfen. Im Sitzplan waren die Tische nur Text.
@Suite("Bedienungshilfen: Köpfe des Rasters und Tische im Sitzplan (G110-34)")
@MainActor
struct BedienungshilfenPruefungen {

    /// Ein Element im Baum der Bedienungshilfen, dessen Name so beginnt. Die Knoten von SwiftUI tragen das Protokoll von
    /// AppKit nicht, antworten aber auf seine Methoden, daher über deren Namen.
    private static func element(_ anfang: String, in wurzel: Any, tiefe: Int = 0) -> NSObject? {
        guard tiefe < 40, let knoten = wurzel as? NSObject else { return nil }
        func lies(_ name: String) -> Any? {
            let methode = NSSelectorFromString(name)
            return knoten.responds(to: methode) ? knoten.perform(methode)?.takeUnretainedValue() : nil
        }
        if (lies("accessibilityLabel") as? String)?.hasPrefix(anfang) == true { return knoten }
        let kinder = ((wurzel as? NSView)?.subviews ?? []) as [Any]
            + ((lies("accessibilityChildren") as? [Any]) ?? []).filter { !($0 is NSView) }
        for kind in kinder {
            if let gefunden = element(anfang, in: kind, tiefe: tiefe + 1) { return gefunden }
        }
        return nil
    }

    private static func druecken(_ element: NSObject?) {
        let methode = NSSelectorFromString("accessibilityPerformPress")
        if let element, element.responds(to: methode) { _ = element.perform(methode) }
    }

    /// SwiftUI baut den Baum erst auf, wenn sich eine Bedienungshilfe meldet, wie VoiceOver es tut.
    private static func hilfe(_ an: Bool) {
        _ = NSApplication.shared.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"),
                                         with: NSNumber(value: an), with: "AXEnhancedUserInterface" as NSString)
    }

    private static func fenster(_ ansicht: NSView, _ groesse: NSSize) -> NSWindow {
        ansicht.frame = NSRect(origin: .zero, size: groesse)
        let fenster = NSWindow(contentRect: ansicht.frame, styleMask: [.titled], backing: .buffered, defer: false)
        fenster.isReleasedWhenClosed = false
        fenster.contentView = ansicht
        anordnen(ansicht)
        return fenster
    }

    /// Was ansteht, in einzelnen Durchgängen der Ereignisschleife ohne Warten.
    private static func anordnen(_ ansicht: NSView) {
        for _ in 0..<12 {
            ansicht.layoutSubtreeIfNeeded()
            CFRunLoopRunInMode(.defaultMode, 0, false)
        }
    }

    // ── Punkt 4: die Köpfe ────────────────────────────────────────────────

    @Test("G110-34 (4): Das Schirmsymbol im Wochenkopf und der Stift im Klassenkopf sind ohne Mauszeiger für VoiceOver da und wirken")
    func koepfe() throws {
        let planung = Planung.leer(titel: "Köpfe", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                                   klassen: Standardkurse.aufbauen([("K6a", "Informatik")]), fachfarben: [:])
        let speicher = Planungsspeicher(vorschau: planung)
        let inhalt = NSHostingView(rootView: Raster().environment(speicher).frame(width: 1400, height: 700))
        Self.hilfe(true)
        defer { Self.hilfe(false) }
        let fenster = Self.fenster(inhalt, NSSize(width: 1400, height: 700))
        defer { fenster.contentView = nil }
        try #require(Self.element("Sitzplan für K6a anlegen", in: inhalt) != nil, "der Baum von SwiftUI ist da")
        let schirm = Self.element("Woche 33 als unterrichtsfrei kennzeichnen", in: inhalt)
        #expect(schirm != nil, "das Schirmsymbol der Woche 33")
        Self.druecken(schirm)
        Self.anordnen(inhalt)
        #expect(speicher.planung?.frei.count == 1, "die Woche ist unterrichtsfrei — \(speicher.planung?.frei.count ?? -1)")
        #expect(Self.element("Woche 33 wieder als Unterrichtswoche führen", in: inhalt) != nil)
        let stift = Self.element("Klasse/Kurs K6a bearbeiten", in: inhalt)
        #expect(stift != nil, "der Stift der K6a")
        Self.druecken(stift)
        #expect(speicher.offenerDialog == .klassen, "⌘K ist offen — \(speicher.offenerDialog?.rawValue ?? "nichts")")
        // Hinter einem offenen Blatt geschieht nichts, und das Blatt bleibt stehen.
        speicher.offenerDialog = .hilfe
        Self.druecken(stift)
        Self.druecken(Self.element("Woche 33 wieder als Unterrichtswoche führen", in: inhalt))
        #expect(speicher.offenerDialog == .hilfe && speicher.planung?.frei.count == 1, "hinter einem Blatt")
    }

    // ── Punkt 6: der Sitzplan ─────────────────────────────────────────────

    private static func sitzplan() throws -> (ansicht: Sitzplanansicht, plan: Sitzplan, fenster: NSWindow) {
        var plan = Sitzplan.anordnen(klasseId: "k-eins", namen: ["Ada", "Ben", "Cleo"]).mitLehrertisch()
        plan.tische[1].lernender = "person-1"
        let ansicht = Sitzplanansicht(plan: plan, ton: Farbwelt.ton(0))
        return (ansicht, plan, fenster(ansicht, NSSize(width: Sitzplanmasse.breite, height: Sitzplanmasse.hoehe)))
    }

    @Test("G110-34 (6): Jeder Tisch ist für VoiceOver ein Knopf mit Namen; „Drücken“ wählt ihn an und gibt der Fläche die Tastatur")
    func tischeSindKnoepfe() throws {
        let (ansicht, plan, fenster) = try Self.sitzplan()
        defer { fenster.contentView = nil }
        func kinder() -> [NSAccessibilityElement] { (ansicht.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement } }
        let vorher = kinder()
        #expect(vorher.map { $0.accessibilityRole() } == [.button, .button, .button, .button, .staticText],
                "drei Tische, Lehrertisch, Tafel — \(vorher.map { $0.accessibilityRole()?.rawValue ?? "" })")
        #expect(vorher.map { $0.accessibilityLabel()?.prefix(11) ?? "" } == ["Tisch: Ada,", "Tisch: Ben,", "Tisch: Cleo", "Lehrertisch", "Tafel"])
        let ben = try #require(vorher.dropFirst().first)
        // Ein bloßer Text wirft beim Drücken eine Ausnahme, die den ganzen Lauf beendet.
        try #require(ben.accessibilityRole() == .button, "nur ein Knopf lässt sich drücken")
        #expect(kinder().dropFirst().first === ben, "dasselbe Element beim nächsten Abruf")
        #expect(ben.accessibilityPerformPress())
        #expect(ansicht.auswahl == [plan.tische[1].id], "gewählt — \(ansicht.auswahl.count)")
        // VoiceOver steht auf diesem Element und fragt es selbst, ohne die Kinder neu abzurufen.
        #expect(ben.isAccessibilitySelected() && ben.accessibilityValue() as? String == "gewählt", "das Element nennt sich gewählt")
        ansicht.plan.tische[1].name = "Bert"
        #expect(ben.accessibilityLabel()?.hasPrefix("Tisch: Bert,") == true, "\(ben.accessibilityLabel() ?? "")")
        #expect(fenster.firstResponder === ansicht, "die Fläche hat die Tastatur")
        #expect(kinder().prefix(4).map { $0.isAccessibilitySelected() } == [false, true, false, false])
    }

    // ── Punkt 5: „Stand ändern“ ───────────────────────────────────────────

    @Test("G110-34 (5): „Stand ändern“ öffnet das Menü mit der Maus an der Stelle des Klicks, mit der Leertaste und mit VoiceOver links an der Marke")
    func ortDesStandmenues() throws {
        let halter = Standanker.Halter()
        let inhalt = NSHostingView(rootView: Text("offen").background(Standanker(halter: halter)).padding(40).frame(width: 300, height: 200))
        let fenster = Self.fenster(inhalt, NSSize(width: 300, height: 200))
        defer { fenster.contentView = nil }
        let gefunden = halter.ansicht
        let anker = try #require(gefunden, "die Marke trägt ihren Anker")
        let marke = anker.convert(anker.bounds, to: nil)
        func maus(_ punkt: NSPoint) throws -> NSEvent {
            let ereignis = NSEvent.mouseEvent(with: .leftMouseUp, location: punkt, modifierFlags: [], timestamp: 0,
                                              windowNumber: fenster.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            return try #require(ereignis)
        }
        /// Im Fenster gemessen.
        func ort(_ ereignis: NSEvent?) -> NSPoint? {
            Standwahl.ort(ereignis, an: anker).map { $0.ansicht.convert($0.punkt, to: nil) }
        }
        let mitte = NSPoint(x: marke.midX, y: marke.midY)
        #expect(ort(try maus(mitte)) == mitte, "am Klick")
        let anDerMarke = NSPoint(x: marke.minX, y: marke.midY)
        let leertaste = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                         windowNumber: fenster.windowNumber, context: nil, characters: " ",
                                         charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)
        let taste: NSEvent = try #require(leertaste)
        #expect(ort(taste) == anDerMarke, "mit der Leertaste")
        #expect(ort(nil) == anDerMarke, "ohne Ereignis, wie mit VoiceOver")
        #expect(ort(try maus(NSPoint(x: 5, y: 5))) == anDerMarke, "das letzte Ereignis war ein Klick anderswo")
        let ohneFenster = NSView()
        #expect(Standwahl.ort(nil, an: ohneFenster) == nil && Standwahl.ort(nil, an: nil) == nil, "ohne Fenster kein Menü")
    }

    @Test("G110-34 (6): VoiceOver und das Kontextmenü der Tastatur (⌃⏎) öffnen am gewählten Tisch dasselbe Menü; „Bindung lösen“ wirkt")
    func menueDesTischs() throws {
        let (ansicht, plan, fenster) = try Self.sitzplan()
        defer { fenster.contentView = nil }
        var geoeffnet: [(titel: [String], punkt: NSPoint)] = []
        var letztes: NSMenu?
        ansicht.menueOeffnen = { menue, punkt, _ in
            letztes = menue
            geoeffnet.append((menue.items.map(\.title), punkt))
        }
        let ben = (ansicht.accessibilityChildren() ?? []).compactMap { $0 as? Sitzplanelement }.first { $0.id == plan.tische[1].id }
        #expect(try #require(ben).accessibilityPerformShowMenu())
        #expect(ansicht.auswahl == [plan.tische[1].id], "der Tisch ist gewählt")
        ansicht.showContextMenuForSelection(nil)
        #expect(geoeffnet.map(\.titel) == Array(repeating: ["Umbenennen", "Bindung lösen", "Tisch entfernen"], count: 2),
                "\(geoeffnet.map(\.titel))")
        let ecke = NSPoint(x: plan.tische[1].rahmen.minX, y: plan.tische[1].rahmen.maxY)
        #expect(geoeffnet.map(\.punkt) == [ecke, ecke], "am Tisch — \(geoeffnet.map(\.punkt))")
        let loesen = try #require(letztes?.items.first { $0.title == "Bindung lösen" })
        NSApplication.shared.sendAction(try #require(loesen.action), to: loesen.target, from: loesen)
        #expect(ansicht.plan.tische[1].lernender.isEmpty && ansicht.plan.tische[1].name == "Ben", "gelöst, der Name bleibt")

        // Ohne gewählten Tisch und beim Umbenennen öffnet ⌃⏎ hier nichts.
        geoeffnet = []
        ansicht.auswahl = []
        ansicht.showContextMenuForSelection(nil)
        #expect(geoeffnet.isEmpty, "nichts gewählt")
        ansicht.umbenennenBeginnen(plan.tische[0].id)
        ansicht.showContextMenuForSelection(nil)
        #expect(geoeffnet.isEmpty, "das Namensfeld ist offen")
    }
}
