// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── VoiceOver im Sitzplan: Fokus, Rahmen und Lage (seit 3.1.2, E2467) ─────
// Kein Fenster steht auf dem Bildschirm, keine Prüfung wartet.

/// Eine Taste auf der Fläche, unmittelbar an sie geschickt.
@MainActor
enum Flaechentaste {
    static let ruecktaste: UInt16 = 51, entfernen: UInt16 = 117, tab: UInt16 = 48, escape: UInt16 = 53
    static let links: UInt16 = 123, rechts: UInt16 = 124, runter: UInt16 = 125, rauf: UInt16 = 126

    static func senden(_ code: UInt16, an ansicht: Sitzplanansicht, mit tasten: NSEvent.ModifierFlags = [],
                       losgelassen: Bool = false, gehalten: Bool = false) throws {
        let ereignis = try #require(NSEvent.keyEvent(
            with: losgelassen ? .keyUp : .keyDown, location: .zero, modifierFlags: tasten, timestamp: 0,
            windowNumber: ansicht.window?.windowNumber ?? 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: gehalten, keyCode: code))
        if losgelassen { ansicht.keyUp(with: ereignis) } else { ansicht.keyDown(with: ereignis) }
    }
}

/// Die Fläche allein in einem Fenster und was sie den Bedienungshilfen mitteilt: Ada, Ben und Cleo auf Platz 2 bis 4 der
/// ersten Reihe, dazu der Lehrertisch.
@MainActor
final class Sitzplanhorcher {
    let plan: Sitzplan
    let ansicht: Sitzplanansicht
    let fenster: NSWindow
    /// Nur mit `rollend`: ein Rollfeld, das kleiner ist als die Fläche.
    private(set) var rollfeld: NSScrollView?
    /// Der Name so, wie er beim Hinausgehen der Mitteilung galt.
    private(set) var gemeldet: [(element: NSObject, was: NSAccessibility.Notification, name: String)] = []

    init(tastatur: Bool = true, rollend: Bool = false) throws {
        plan = Sitzplan.anordnen(klasseId: "k-eins", namen: ["Ada", "Ben", "Cleo"]).mitLehrertisch()
        ansicht = Sitzplanansicht(plan: plan, ton: Farbwelt.ton(0))
        fenster = NSWindow(contentRect: ansicht.frame, styleMask: [.titled], backing: .buffered, defer: true)
        fenster.isReleasedWhenClosed = false
        let halter = NSView(frame: ansicht.frame)
        if rollend {
            let feld = NSScrollView(frame: NSRect(x: 40, y: 40, width: 300, height: 200))
            feld.documentView = ansicht
            halter.addSubview(feld)
            rollfeld = feld
        } else {
            halter.addSubview(ansicht)
        }
        fenster.contentView = halter
        ansicht.mitteilen = { [weak self] element, was in
            guard let objekt = element as? NSObject else { return }
            self?.gemeldet.append((objekt, was, Self.name(objekt)))
        }
        if tastatur { try #require(fenster.makeFirstResponder(ansicht), "Vorbedingung: die Fläche hat die Tastatur") }
        gemeldet = []
    }

    private static func name(_ objekt: NSObject) -> String {
        objekt is Sitzplanansicht ? "Fläche" : (objekt as? NSAccessibilityElement)?.accessibilityLabel() ?? "ohne Namen"
    }

    func leeren() { gemeldet = [] }
    func schluss() { fenster.contentView = nil }
    func taste(_ code: UInt16, mit tasten: NSEvent.ModifierFlags = [], losgelassen: Bool = false, gehalten: Bool = false) throws {
        try Flaechentaste.senden(code, an: ansicht, mit: tasten, losgelassen: losgelassen, gehalten: gehalten)
    }

    var fokus: [String] { gemeldet.filter { $0.was == .focusedUIElementChanged }.map(\.name) }
    var fort: [String] { gemeldet.filter { $0.was == .uiElementDestroyed }.map(\.name) }
    /// Der Tisch, den die Fläche auf die Frage nach dem Fokus nennt.
    var gefragt: Sitzplanelement? { ansicht.accessibilityFocusedUIElement as? Sitzplanelement }
    var kinder: [NSAccessibilityElement] { (ansicht.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement } }
    func tisch(_ id: String) throws -> Sitzplanelement {
        try #require(kinder.compactMap { $0 as? Sitzplanelement }.first { $0.id == id })
    }
}

/// Der ganze Editor in einem Fenster, wie im Blatt (820 × 700), mit Ada, Ben und Cleo.
@MainActor
final class Sitzplaneditor {
    let speicher: Planungsspeicher
    let flaeche: Sitzplanansicht
    let fenster: NSWindow
    private let inhalt: NSView
    private(set) var gemeldet: [NSAccessibility.Notification] = []

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
        let planung = Planung.leer(titel: "Sitzplan", start: try #require(Tag(iso: "2026-08-10")), wochen: 4, basis: "",
                                   klassen: Standardkurse.aufbauen([("K6a", "Informatik")]), fachfarben: [:])
        let klasse = try #require(planung.klassen.first { $0.erlaubtSitzplan }, "eine Klasse, die einen Sitzplan trägt")
        speicher = Planungsspeicher(vorschau: planung)
        speicher.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Ada", "Ben", "Cleo"]))
        speicher.sitzplanOeffnen(klasse: klasse.id)
        // Scheitert der Aufbau, gehen die Bedienungshilfen wieder aus: Sonst stünden sie für alle folgenden Prüfungen an.
        Sitzplaneditor.hilfe(true)
        var steht = false
        defer { if !steht { Sitzplaneditor.hilfe(false) } }
        inhalt = NSHostingView(rootView: SitzplanDialog().environment(speicher))
        inhalt.frame = NSRect(x: 0, y: 0, width: SitzplanDialog.blattbreite, height: SitzplanDialog.blatthoehe)
        fenster = NSWindow(contentRect: inhalt.frame, styleMask: [.titled], backing: .buffered, defer: false)
        fenster.isReleasedWhenClosed = false
        fenster.contentView = inhalt
        Sitzplaneditor.anordnen(inhalt)
        flaeche = try #require(Sitzplaneditor.flaeche(in: inhalt), "die Fläche steht im Editor")
        flaeche.mitteilen = { [weak self] _, was in self?.gemeldet.append(was) }
        try #require(fenster.makeFirstResponder(flaeche), "die Fläche hat die Tastatur")
        // Erst der gelesene Baum kennt die Fläche mit Namen, wie nach dem Öffnen mit VoiceOver.
        try #require(Self.gelesen("Tisch: Ben", in: inhalt), "der Baum der Bedienungshilfen führt die Tische")
        steht = true
    }

    func schluss() {
        fenster.contentView = nil
        Self.hilfe(false)
    }

    /// Eine Taste, danach ein paar Durchgänge der Ereignisschleife: Plan und Auswahl laufen über SwiftUI.
    func taste(_ code: UInt16, losgelassen: Bool = false) throws {
        gemeldet = []
        try Flaechentaste.senden(code, an: flaeche, losgelassen: losgelassen)
        anordnen()
    }

    func anordnen() { Self.anordnen(inhalt) }

    /// Was das Fenster den Bedienungshilfen als Fokus nennt, beim Namen.
    var fokus: String { Self.lies(fenster.accessibilityFocusedUIElement as? NSObject, "accessibilityLabel") as? String ?? "ohne Namen" }

    /// Die Knoten von SwiftUI tragen das Protokoll von AppKit nicht, antworten aber auf seine Methoden.
    private static func lies(_ knoten: NSObject?, _ name: String) -> Any? {
        let methode = NSSelectorFromString(name)
        guard let knoten, knoten.responds(to: methode) else { return nil }
        return knoten.perform(methode)?.takeUnretainedValue()
    }

    private static func gelesen(_ anfang: String, in wurzel: Any, tiefe: Int = 0) -> Bool {
        guard tiefe < 40, let knoten = wurzel as? NSObject else { return false }
        if (lies(knoten, "accessibilityLabel") as? String)?.hasPrefix(anfang) == true { return true }
        return ((lies(knoten, "accessibilityChildren") as? [Any]) ?? []).contains { gelesen(anfang, in: $0, tiefe: tiefe + 1) }
    }

    private static func flaeche(in ansicht: NSView) -> Sitzplanansicht? {
        if let gefunden = ansicht as? Sitzplanansicht { return gefunden }
        for unter in ansicht.subviews { if let gefunden = flaeche(in: unter) { return gefunden } }
        return nil
    }

    /// Was ansteht, in einzelnen Durchgängen der Ereignisschleife ohne Warten.
    private static func anordnen(_ ansicht: NSView) {
        for _ in 0..<12 {
            ansicht.layoutSubtreeIfNeeded()
            CFRunLoopRunInMode(.defaultMode, 0, false)
        }
    }

    /// SwiftUI baut den Baum erst auf, wenn sich eine Bedienungshilfe meldet, wie VoiceOver es tut.
    private static func hilfe(_ an: Bool) {
        _ = NSApplication.shared.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"),
                                         with: NSNumber(value: an), with: "AXEnhancedUserInterface" as NSString)
    }
}

@Suite("Sitzplan mit VoiceOver: Fokus, Rahmen und Lage (E2467)")
@MainActor
struct SitzplanFokusPruefungen {

    // ── Die Lage in Worten ────────────────────────────────────────────────

    @Test("E2472: Die Lage in Worten nennt Reihe, Platz und in Punkt, was zum Platz fehlt; der Lehrertisch steht vorn")
    func lageInWorten() {
        let plan = Sitzplan.anordnen(klasseId: "k-eins", namen: ["Ada", "Ben", "Cleo"]).mitLehrertisch()
        let ben = plan.tische[1].id, lehrer = Sitzplan.lehrertischKennung
        func lage(_ id: String, _ x: CGFloat, _ y: CGFloat) -> String? {
            plan.verschoben([id], um: CGPoint(x: x, y: y), fangen: false).ortsangabe(id)
        }
        #expect(lage(ben, 0, 0) == "Reihe 1, Platz 3")
        #expect(lage(ben, 72, 0) == "Reihe 1, Platz 4")
        #expect(lage(ben, 8, 0) == "Reihe 1, Platz 3, 8 Punkt weiter rechts")
        #expect(lage(ben, -1, 0) == "Reihe 1, Platz 3, 1 Punkt weiter links")
        #expect(lage(ben, 0, -72) == "Reihe 2, Platz 3", "die Reihe zählt von der Tafel aus")
        #expect(lage(ben, 0, -64) == "Reihe 2, Platz 3, 8 Punkt weiter unten")
        #expect(lage(ben, 8, -16) == "Reihe 1, Platz 3, 8 Punkt weiter rechts, 16 Punkt weiter oben")
        #expect(lage(ben, 0, 1000) == "Reihe 1, Platz 3", "tiefer als die erste Reihe steht kein Tisch")
        // Die vier Ecken, in die sich ein Tisch schieben lässt.
        #expect(lage(ben, -1000, 1000) == "Reihe 1, Platz 1, 24 Punkt weiter links")
        #expect(lage(ben, 1000, 1000) == "Reihe 1, Platz 10, 24 Punkt weiter rechts")
        #expect(lage(ben, -1000, -1000) == "Reihe 5, Platz 1, 24 Punkt weiter links, 48 Punkt weiter oben")
        #expect(lage(ben, 1000, -1000) == "Reihe 5, Platz 10, 24 Punkt weiter rechts, 48 Punkt weiter oben")
        #expect(lage(lehrer, 0, 0) == "vorn, Platz 1")
        #expect(lage(lehrer, 1000, 0) == "vorn, Platz 10, 8 Punkt weiter links")
        #expect(lage(lehrer, 0, -55) == "vorn, Platz 1, 55 Punkt weiter oben", "einen Punkt vor der ersten Reihe")
        #expect(lage(lehrer, 0, -56) == "Reihe 1, Platz 1", "auf der Höhe der ersten Reihe steht auch er in ihr")
        #expect(lage(lehrer, 0, -128) == "Reihe 2, Platz 1")
        #expect(plan.ortsangabe("t-fehlt") == nil)
    }

    @Test("E2472: Jede Lage hat ihren eigenen Satz, waagerecht und senkrecht je Punkt und gemeinsam auf einem Gitter",
          arguments: [(false, 696, 336), (true, 664, 392)])
    func jedeLageEigenerSatz(lehrertisch: Bool, breit: Int, hoch: Int) {
        let plan = Sitzplan.anordnen(klasseId: "k-eins", namen: ["Ada"]).mitLehrertisch()
        let id = lehrertisch ? Sitzplan.lehrertischKennung : plan.tische[0].id
        let ecke = plan.verschoben([id], um: CGPoint(x: -2000, y: -2000), fangen: false)
        func satz(_ x: Int, _ y: Int) -> String {
            ecke.verschoben([id], um: CGPoint(x: x, y: y), fangen: false).ortsangabe(id) ?? "—"
        }
        #expect(Set((0...breit).map { satz($0, 0) }).count == breit + 1, "waagerecht")
        #expect(Set((0...hoch).map { satz(0, $0) }).count == hoch + 1, "senkrecht")
        #expect(satz(breit, 0) == satz(breit + 1, 0) && satz(0, hoch) == satz(0, hoch + 1),
                "die Ränder sind erreicht, mehr Lagen gibt es nicht")
        var gitter: Set<String> = [], zahl = 0
        for x in stride(from: 0, through: breit, by: 24) {
            for y in stride(from: 0, through: hoch, by: 8) {
                gitter.insert(satz(x, y))
                zahl += 1
            }
        }
        #expect(gitter.count == zahl, "gemeinsam: \(gitter.count) Sätze für \(zahl) Lagen")
    }

    @Test("E2473: Der Name eines Elements nennt die Lage in Worten, auch mit zugeordneter Person und nach dem Schieben")
    func namenNennenDieLage() throws {
        let h = try Sitzplanhorcher()
        defer { h.schluss() }
        #expect(h.kinder.map { $0.accessibilityLabel() ?? "" }
                == ["Tisch: Ada, Reihe 1, Platz 2", "Tisch: Ben, Reihe 1, Platz 3", "Tisch: Cleo, Reihe 1, Platz 4",
                    "Lehrertisch, vorn, Platz 1", "Tafel"])
        var gebunden = h.plan
        gebunden.tische[1].lernender = "person-1"
        h.ansicht.personenname = { $0 == "person-1" ? "Ben Beispiel" : nil }
        h.ansicht.plan = gebunden
        let ben = try h.tisch(h.plan.tische[1].id)
        #expect(ben.accessibilityLabel() == "Tisch: Ben, zugeordnet: Ben Beispiel, Reihe 1, Platz 3")
        h.ansicht.plan = gebunden.verschoben([ben.id], um: CGPoint(x: 8, y: 0), fangen: false)
        #expect(ben.accessibilityLabel() == "Tisch: Ben, zugeordnet: Ben Beispiel, Reihe 1, Platz 3, 8 Punkt weiter rechts",
                "dasselbe Element, ohne die Kinder neu abzurufen")
    }

    // ── Der Fokus folgt der Auswahl ───────────────────────────────────────

    @Test("E2471: ⇥, ⇧⇥ und ⎋: je Wechsel genau eine Mitteilung, für den gewählten Tisch oder danach für die Fläche")
    func jeWechselEineMitteilung() throws {
        let h = try Sitzplanhorcher()
        defer { h.schluss() }
        try h.taste(Flaechentaste.tab)
        #expect(h.fokus == ["Tisch: Ada, Reihe 1, Platz 2"] && h.ansicht.auswahl == [h.plan.tische[0].id])
        let ada = try #require(h.gefragt, "gefragt nennt die Fläche den Tisch")
        #expect(ada === h.gemeldet.first?.element && ada.isAccessibilityFocused(), "dasselbe Element in Mitteilung und Antwort")
        try h.taste(Flaechentaste.tab)
        #expect(h.fokus.count == 2 && h.fokus.last == "Tisch: Ben, Reihe 1, Platz 3" && !ada.isAccessibilityFocused())
        try h.taste(Flaechentaste.tab, mit: .shift)
        #expect(h.fokus.count == 3 && h.fokus.last == "Tisch: Ada, Reihe 1, Platz 2" && h.gefragt === ada, "⇧⇥ zurück, dasselbe Element")
        try h.taste(Flaechentaste.escape)
        #expect(h.fokus.count == 4 && h.fokus.last == "Fläche" && h.gefragt == nil)
        #expect(h.gemeldet.count == 4, "sonst geht nichts hinaus")
    }

    @Test("E2471: Mit mehreren gewählten Tischen steht der Fokus auf der Fläche; weitere dazu melden nichts Neues")
    func mehrereGewaehlt() throws {
        let h = try Sitzplanhorcher()
        defer { h.schluss() }
        h.ansicht.auswahl = [h.plan.tische[0].id]
        h.ansicht.auswahl = [h.plan.tische[0].id, h.plan.tische[1].id]
        #expect(h.gefragt == nil)
        h.ansicht.auswahl = Set(h.plan.tische.map(\.id))
        h.ansicht.auswahl = []
        #expect(h.fokus == ["Tisch: Ada, Reihe 1, Platz 2", "Fläche"], "\(h.fokus)")
    }

    @Test("E2471: Hat etwas anderes die Tastatur, meldet eine neue Auswahl nichts; mit der Tastatur meldet sie sich")
    func ohneTastaturStill() throws {
        let h = try Sitzplanhorcher(tastatur: false)
        defer { h.schluss() }
        try #require(h.fenster.firstResponder !== h.ansicht, "Vorbedingung")
        h.ansicht.auswahl = [h.plan.tische[1].id]
        #expect(h.gemeldet.isEmpty, "\(h.fokus)")
        #expect(h.gefragt?.isAccessibilityFocused() != true, "und kein Tisch nennt sich im Fokus")
        try #require(h.fenster.makeFirstResponder(h.ansicht))
        h.leeren()
        h.ansicht.auswahl = [h.plan.tische[2].id]
        #expect(h.fokus == ["Tisch: Cleo, Reihe 1, Platz 4"])
    }

    @Test("E2471: „Drücken“ wählt zuerst und holt dann die Tastatur: Wer beim Wechsel fragt, bekommt schon den neuen Tisch")
    func drueckenWaehltZuerst() throws {
        let h = try Sitzplanhorcher(tastatur: false)
        defer { h.schluss() }
        let ben = try h.tisch(h.plan.tische[1].id), cleo = try h.tisch(h.plan.tische[2].id)
        #expect(ben.accessibilityPerformPress() && h.ansicht.auswahl == [ben.id] && h.fenster.firstResponder === h.ansicht)
        #expect(h.fokus.isEmpty, "den Wechsel der Tastatur meldet AppKit, die Fläche nicht noch einmal — \(h.fokus)")
        #expect(h.gefragt === ben)
        #expect(cleo.accessibilityPerformPress() && h.fokus == ["Tisch: Cleo, Reihe 1, Platz 4"], "mit der Tastatur meldet sie selbst")
    }

    @Test("E2471: Beim Umbenennen nennt die Fläche keinen Tisch — der Fokus gehört dem Namensfeld; danach wieder den Tisch")
    func namensfeldHatDenFokus() throws {
        let h = try Sitzplanhorcher()
        defer { h.schluss() }
        let ben = h.plan.tische[1].id
        h.ansicht.auswahl = [ben]
        try #require(h.gefragt?.id == ben, "Vorbedingung: ohne Namensfeld der Tisch")
        h.ansicht.umbenennenBeginnen(ben)
        let feld = try #require(h.ansicht.subviews.compactMap { $0 as? NSTextField }.first, "das Namensfeld steht")
        #expect(h.gefragt == nil)
        #expect(try !h.tisch(ben).isAccessibilityFocused())
        try #require(feld.currentEditor(), "die Schreibmarke steht im Feld").string = "Bert"
        #expect(h.ansicht.control(feld, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:))))
        #expect(h.gefragt?.accessibilityLabel() == "Tisch: Bert, Reihe 1, Platz 3" && h.fenster.firstResponder === h.ansicht)
    }

    @Test("E2471: Verschwindet der gewählte Tisch von außen, meldet sich sein Element einmal ab und wird nicht mehr genannt")
    func tischVerschwindetVonAussen() throws {
        let h = try Sitzplanhorcher()
        defer { h.schluss() }
        // Wie bei ⌘Z nach „Tisch hinzufügen“: SwiftUI setzt erst den Plan, dann die Auswahl.
        let mit = h.plan.mitNeuemTisch(name: "Dora")
        let neu = try #require(mit.tische.last?.id)
        h.ansicht.plan = mit
        h.ansicht.auswahl = [neu]
        let dora = try #require(h.gefragt)
        h.leeren()
        h.ansicht.plan = h.plan
        #expect(h.gemeldet.count == 1 && h.gemeldet.first?.element === dora && h.gemeldet.first?.was == .uiElementDestroyed)
        #expect(h.gefragt == nil, "gewählt, aber nicht mehr da")
        h.ansicht.auswahl = []
        #expect(h.fokus == ["Fläche"] && h.fort.count == 1, "\(h.fokus), abgemeldet \(h.fort.count)")
    }

    // ── Der Rahmen auf dem Bildschirm ─────────────────────────────────────

    /// Der Rahmen auf dem Bildschirm, unabhängig vom Element gerechnet.
    private func soll(_ rahmen: CGRect, _ h: Sitzplanhorcher) -> NSRect {
        h.fenster.convertToScreen(h.ansicht.convert(rahmen, to: nil))
    }

    private func gezeichnet(_ plan: Sitzplan) throws -> [CGRect] {
        plan.tische.map(\.rahmen) + [try #require(plan.lehrertischRahmen), Sitzplanmasse.tafel]
    }

    @Test("E2467: Der Rahmen von Tischen, Lehrertisch und Tafel wandert mit dem Fenster, ohne neue Frage nach den Kindern")
    func rahmenWandertMitDemFenster() throws {
        let h = try Sitzplanhorcher()
        defer { h.schluss() }
        let elemente = h.kinder, rahmen = try gezeichnet(h.plan)
        try #require(elemente.count == 5, "drei Tische, Lehrertisch, Tafel")
        let vorher = elemente.map { $0.accessibilityFrame() }
        #expect(vorher == rahmen.map { soll($0, h) }, "vor dem Verschieben")
        h.fenster.setFrameOrigin(NSPoint(x: h.fenster.frame.minX + 50, y: h.fenster.frame.minY + 30))
        try #require(soll(rahmen[0], h) != vorher[0], "Vorbedingung: das Fenster hat sich bewegt")
        #expect(elemente.map { $0.accessibilityFrame() } == rahmen.map { soll($0, h) }, "danach")
    }

    @Test("E2467: Der Rahmen wandert auch beim Rollen mit")
    func rahmenWandertBeimRollen() throws {
        let h = try Sitzplanhorcher(rollend: true)
        defer { h.schluss() }
        let feld = try #require(h.rollfeld), elemente = h.kinder, rahmen = try gezeichnet(h.plan)
        try #require(elemente.count == 5)
        let vorher = elemente.map { $0.accessibilityFrame() }
        feld.contentView.scroll(to: NSPoint(x: 80, y: 60))
        feld.reflectScrolledClipView(feld.contentView)
        let nachher = elemente.map { $0.accessibilityFrame() }
        try #require(soll(rahmen[0], h) != vorher[0], "Vorbedingung: es ist gerollt")
        #expect(nachher == rahmen.map { soll($0, h) })
        for (alt, neu) in zip(vorher, nachher) { #expect(neu == alt.offsetBy(dx: -80, dy: 60), "\(alt) → \(neu)") }
    }

    // ── Der ganze Editor ──────────────────────────────────────────────────

    @Test("E2467: Im ganzen Editor nennt das Fenster nach ⇥ den gewählten Tisch, nach ⎋ und ⌫ die Fläche, beim Umbenennen das Feld")
    func ganzerEditor() throws {
        let e = try Sitzplaneditor()
        defer { e.schluss() }
        try e.taste(Flaechentaste.tab)
        #expect(e.fokus == "Tisch: Ada, Reihe 1, Platz 2" && e.gemeldet == [.focusedUIElementChanged])
        try e.taste(Flaechentaste.tab)
        #expect(e.fokus == "Tisch: Ben, Reihe 1, Platz 3" && e.gemeldet == [.focusedUIElementChanged])
        try e.taste(Flaechentaste.escape)
        #expect(e.fokus == "Sitzplanfläche" && e.gemeldet == [.focusedUIElementChanged])
        try e.taste(Flaechentaste.tab)
        try e.taste(Flaechentaste.ruecktaste)
        #expect(e.flaeche.plan.tische.map(\.name) == ["Ben", "Cleo"] && e.fokus == "Sitzplanfläche")
        #expect(e.gemeldet == [.focusedUIElementChanged, .uiElementDestroyed], "erst der Fokus, dann ist das Element fort")
        try e.taste(Flaechentaste.tab)
        #expect(e.fokus == "Tisch: Ben, Reihe 1, Platz 3")
        e.flaeche.umbenennenBeginnen(try #require(e.flaeche.auswahl.first))
        e.anordnen()
        let feld = try #require(e.flaeche.subviews.compactMap { $0 as? NSTextField }.first, "das Namensfeld steht")
        // AppKit nennt die Zelle des Felds, der Name steht am Feld (gemessen am 01.01.2027).
        #expect(e.fenster.accessibilityFocusedUIElement as? NSCell === feld.cell && feld.accessibilityLabel() == "Name am Tisch")
        #expect(e.flaeche.control(feld, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        e.anordnen()
        #expect(e.fokus == "Tisch: Ben, Reihe 1, Platz 3", "nach ⎋ im Feld wieder der Tisch")
    }

    @Test("E2467: In der App geht die Mitteilung an AppKit")
    func vorgabeDerMitteilung() throws {
        // Was AppKit hinausschickt, sieht nur ein anderes Programm. Darum am Quelltext.
        let code = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Oberflaeche/Sitzplanflaeche.swift"))
        #expect(code.contains("var mitteilen: (Any, NSAccessibility.Notification) -> Void = { NSAccessibility.post(element: $0, notification: $1) }"))
        #expect(code.ranges(of: "NSAccessibility.post(").count == 1, "und nur über diese Stelle")
    }
}
