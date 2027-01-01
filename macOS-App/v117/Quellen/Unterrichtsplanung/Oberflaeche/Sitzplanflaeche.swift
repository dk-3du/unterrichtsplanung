// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

/// Die Fläche des Sitzplan-Editors — eine `NSView`, weil Ziehen, Gummiband,
/// Kontextmenü und Tastatur dort unmittelbar sind. Die Fläche zeichnet
/// Tafel, Lehrertisch und Tische; verändert wird der Plan nur über die reinen
/// Funktionen des Modells (`verschoben`, `umbenannt`, `ohne` …), und jede
/// Änderung geht als Ganzes an das Blatt zurück.
///
/// Bedienung: Linke Maustaste wählt an und zieht — einen Tisch oder alle
/// angewählten gemeinsam; ⇧ und ⌘ nehmen dazu. Rechte Maustaste gezogen
/// zieht eine Bereichsauswahl auf, kurz gedrückt öffnet sie das Kontextmenü.
/// Doppelklick oder ⌥⏎ benennt um, ⌫/⌦ entfernt die Auswahl, ⏎ übernimmt.
/// Pfeile verschieben um 8 Punkt, mit ⇧ um 1; Tab wechselt den Tisch; Escape
/// hebt die Auswahl auf. Fangen am unsichtbaren 8-Punkt-Raster, ⌥ beim
/// Ziehen hebt es auf (E26).
@MainActor
/// Was auf der Fläche geschehen ist — der Name fürs Menü und, wo Eingaben
/// fortgesetzt werden, die Kennung für die Schreibphase (S6, E88).
struct Sitzplanhandgriff: Sendable {
    let name: String
    var kennung: String?
}

final class Sitzplanansicht: NSView, NSTextFieldDelegate, NSViewToolTipOwner {

    var plan: Sitzplan {
        didSet {
            if plan != oldValue {
                needsDisplay = true
                elementeNachfuehren()
                hinweiseSetzen()
            }
        }
    }
    /// Der Name der Person hinter einem gebundenen Tisch (E284) — `nil`, wenn
    /// die Lernendenverwaltung sie nicht (mehr) kennt.
    var personenname: (String) -> String? = { _ in nil }
    var auswahl: Set<String> = [] {
        didSet {
            guard auswahl != oldValue else { return }
            needsDisplay = true
            elementeNachfuehren()
            vorDemSchieben = nil
            // Ist vorher wie nachher nicht genau ein Tisch gewählt, bleibt der Fokus auf der Fläche.
            if auswahl.count == 1 || oldValue.count == 1 { fokusMelden() }
        }
    }
    var ton: Farbton {
        didSet { needsDisplay = true }
    }
    /// Der Plan hat sich geändert — als Ganzes, nach jedem Handgriff.
    var beiAenderung: (Sitzplan, Sitzplanhandgriff) -> Void = { _, _ in }
    var beiAuswahl: (Set<String>) -> Void = { _ in }
    /// ⏎ auf der Fläche: übernehmen — über diesen Haken, nicht über die
    /// Responder-Kette, die den Knopf des Blatts nicht verlässlich fand (B08).
    var beiUebernehmen: () -> Void = {}

    /// Wo das Ziehen begann, was darunter lag und der Stand davor: Der Weg
    /// wird vom Anfang gerechnet, nicht Schritt für Schritt aufsummiert.
    private var ziehanker: String?
    private var ziehstart: NSPoint?
    private var planBeimDruecken: Sitzplan?
    private var bewegt = false

    private var rechtsstart: NSPoint?
    private var gummiband: NSRect?

    private var umbenennfeld: NSTextField?
    private var umbenennTisch: String?

    init(plan: Sitzplan, ton: Farbton) {
        self.plan = plan
        self.ton = ton
        super.init(frame: NSRect(x: 0, y: 0, width: Sitzplanmasse.breite, height: Sitzplanmasse.hoehe))
        setAccessibilityRole(.group)
        setAccessibilityLabel("Sitzplanfläche")
        hinweiseSetzen()
    }

    // Die Vormerkung geht mit der Fläche, auch wenn sie während des Umbenennens freigegeben wird, ohne dass das Feld
    // verlassen wurde (F105-02, E2213). Bis 2.9.11 blieb der Eintrag im Verzeichnis, ohne Folge.
    isolated deinit {
        Schreibende.vormerken(umbenennkennung, nil)
    }

    // ── Gebundene Tische (E284): Symbol, Hilfetext ────────────────────────

    /// Ein kleines Personen-Symbol oben rechts im Tisch — nur auf der Fläche,
    /// nicht im Druck (der zeichnet selbst).
    private static let personensymbol = NSImage(systemSymbolName: Zeichen.person, accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.secondaryLabelColor])))

    private func hinweiseSetzen() {
        removeAllToolTips()
        for tisch in plan.tische where !tisch.lernender.isEmpty {
            addToolTip(tisch.rahmen, owner: self, userData: nil)
        }
    }

    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
              userData data: UnsafeMutableRawPointer?) -> String {
        guard let id = plan.element(bei: point), let tisch = plan.tisch(id), !tisch.lernender.isEmpty else { return "" }
        return "Zugeordnet: " + (personenname(tisch.lernender) ?? "eine Person der Lernendenverwaltung")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("nicht aus einer Datei geladen") }

    /// Ursprung oben links wie im Modell und auf dem Blatt.
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var intrinsicContentSize: NSSize {
        NSSize(width: Sitzplanmasse.breite, height: Sitzplanmasse.hoehe)
    }

    // ── Zeichnen ──────────────────────────────────────────────────────────

    private static let namensschrift = NSFont.systemFont(ofSize: 10, weight: .medium)
    private static let beschriftungsschrift = NSFont.systemFont(ofSize: 10)
    /// Die Zeilenhöhe, wie der Satz sie nimmt — `boundingRectForFont` liegt
    /// einen Bruchteil darunter, und zwei Zeilen passten dann nicht mehr.
    private static let zeilenhoehe = NSLayoutManager().defaultLineHeight(for: namensschrift)

    private func text(_ wert: String, schrift: NSFont, farbe: NSColor, in rahmen: NSRect, zeilen: Int) {
        let absatz = NSMutableParagraphStyle()
        absatz.alignment = .center
        // Umbrechen, nicht kürzen — gekürzt wird erst die letzte sichtbare Zeile.
        absatz.lineBreakMode = .byWordWrapping
        let attribute: [NSAttributedString.Key: Any] = [
            .font: schrift, .foregroundColor: farbe, .paragraphStyle: absatz]
        let inhalt = NSAttributedString(string: wert, attributes: attribute)
        let innen = rahmen.insetBy(dx: 2, dy: 3)
        // Etwas Luft über den Zeilen, aber weniger als eine dritte Zeile.
        let hoechstens = CGFloat(zeilen) * Sitzplanansicht.zeilenhoehe + 2
        let gemessen = inhalt.boundingRect(
            with: NSSize(width: innen.width, height: min(innen.height, hoechstens)),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        let hoehe = min(innen.height, ceil(gemessen.height))
        let ziel = NSRect(x: innen.minX, y: innen.midY - hoehe / 2, width: innen.width, height: hoehe)
        inhalt.draw(with: ziel, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    override func draw(_ ausschnitt: NSRect) {
        let flaeche = NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12)
        NSColor.quaternaryLabelColor.withAlphaComponent(0.06).setFill()
        flaeche.fill()
        NSColor.separatorColor.setStroke()
        flaeche.lineWidth = 1
        flaeche.stroke()

        // Die Tafel — die feste Leiste unten.
        let tafel = NSBezierPath(roundedRect: Sitzplanmasse.tafel, xRadius: 4, yRadius: 4)
        NSColor.secondaryLabelColor.withAlphaComponent(0.35).setFill()
        tafel.fill()
        text("Tafel", schrift: Sitzplanansicht.beschriftungsschrift, farbe: .labelColor,
             in: Sitzplanmasse.tafel, zeilen: 1)

        if let rahmen = plan.lehrertischRahmen {
            let gewaehlt = auswahl.contains(Sitzplan.lehrertischKennung)
            let pfad = NSBezierPath(roundedRect: rahmen, xRadius: 6, yRadius: 6)
            NSColor.quaternaryLabelColor.withAlphaComponent(0.12).setFill()
            pfad.fill()
            pfad.lineWidth = gewaehlt ? 2 : 1
            pfad.setLineDash([4, 3], count: 2, phase: 0)
            (gewaehlt ? NSColor.controlAccentColor : NSColor.secondaryLabelColor).setStroke()
            pfad.stroke()
            text("Lehrertisch", schrift: Sitzplanansicht.beschriftungsschrift,
                 farbe: .secondaryLabelColor, in: rahmen, zeilen: 1)
        }

        for tisch in plan.tische {
            let gewaehlt = auswahl.contains(tisch.id)
            let pfad = NSBezierPath(roundedRect: tisch.rahmen, xRadius: 6, yRadius: 6)
            (gewaehlt ? NSColor.controlAccentColor.withAlphaComponent(0.22)
                      : Kursfarben.nsFlaeche(ton)).setFill()
            pfad.fill()
            pfad.lineWidth = gewaehlt ? 2 : 1
            (gewaehlt ? NSColor.controlAccentColor : Kursfarben.nsFarbe(ton).withAlphaComponent(0.6)).setStroke()
            pfad.stroke()
            if umbenennTisch != tisch.id {
                text(tisch.name, schrift: Sitzplanansicht.namensschrift, farbe: .labelColor,
                     in: tisch.rahmen, zeilen: 2)
            }
            if !tisch.lernender.isEmpty, let symbol = Sitzplanansicht.personensymbol {
                let rahmen = tisch.rahmen
                symbol.draw(in: NSRect(x: rahmen.maxX - 11, y: rahmen.minY + 2, width: 8, height: 8),
                            from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
        }

        if let gummiband {
            let pfad = NSBezierPath(rect: gummiband)
            NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
            pfad.fill()
            NSColor.controlAccentColor.withAlphaComponent(0.7).setStroke()
            pfad.lineWidth = 1
            pfad.stroke()
        }
    }

    // ── Auswahl ───────────────────────────────────────────────────────────

    private func auswaehlen(_ neu: Set<String>) {
        guard neu != auswahl else { return }
        auswahl = neu
        beiAuswahl(neu)
    }

    private func planAendern(_ neu: Sitzplan, _ handgriff: Sitzplanhandgriff) {
        guard neu != plan else { return }
        plan = neu
        beiAenderung(neu, handgriff)
    }

    // ── Linke Maustaste: anwählen und ziehen ──────────────────────────────

    override func mouseDown(with ereignis: NSEvent) {
        window?.makeFirstResponder(self)
        umbenennenBeenden(uebernehmen: true)
        let punkt = convert(ereignis.locationInWindow, from: nil)
        let getroffen = plan.element(bei: punkt)
        if ereignis.clickCount == 2, let id = getroffen, id != Sitzplan.lehrertischKennung {
            umbenennenBeginnen(id)
            return
        }
        var neu = auswahl
        if let id = getroffen {
            if ereignis.modifierFlags.contains(.shift) || ereignis.modifierFlags.contains(.command) {
                if neu.contains(id) { neu.remove(id) } else { neu.insert(id) }
            } else if !neu.contains(id) {
                neu = [id]
            }
        } else {
            neu = []
        }
        auswaehlen(neu)
        ziehanker = getroffen
        ziehstart = punkt
        planBeimDruecken = plan
        bewegt = false
    }

    override func mouseDragged(with ereignis: NSEvent) {
        guard let start = ziehstart, let ausgang = planBeimDruecken, let anker = ziehanker,
              auswahl.contains(anker) else { return }
        let punkt = convert(ereignis.locationInWindow, from: nil)
        let weg = CGPoint(x: punkt.x - start.x, y: punkt.y - start.y)
        let fangen = !ereignis.modifierFlags.contains(.option)
        let neu = ausgang.verschoben(auswahl, um: weg, anker: anker, fangen: fangen)
        if neu != plan {
            plan = neu
            bewegt = true
        }
    }

    override func mouseUp(with ereignis: NSEvent) {
        // Ein Zug ist ein Schritt: Gemeldet wird erst hier, nicht bei jedem
        // Rasterpunkt — das ist die gröbere Körnung, die der Nutzer wollte.
        if bewegt { beiAenderung(plan, Sitzplanhandgriff(name: Schrittname.tischeVerschieben)) }
        ziehstart = nil
        ziehanker = nil
        planBeimDruecken = nil
        bewegt = false
    }

    // ── Rechte Maustaste: Bereichsauswahl oder Kontextmenü ────────────────

    override func rightMouseDown(with ereignis: NSEvent) {
        window?.makeFirstResponder(self)
        umbenennenBeenden(uebernehmen: true)
        rechtsstart = convert(ereignis.locationInWindow, from: nil)
        gummiband = nil
    }

    override func rightMouseDragged(with ereignis: NSEvent) {
        guard let start = rechtsstart else { return }
        let punkt = convert(ereignis.locationInWindow, from: nil)
        guard abs(punkt.x - start.x) > 3 || abs(punkt.y - start.y) > 3 else { return }
        let bereich = NSRect(x: min(start.x, punkt.x), y: min(start.y, punkt.y),
                             width: abs(punkt.x - start.x), height: abs(punkt.y - start.y))
        gummiband = bereich
        needsDisplay = true
    }

    override func rightMouseUp(with ereignis: NSEvent) {
        defer {
            rechtsstart = nil
            gummiband = nil
            needsDisplay = true
        }
        guard rechtsstart != nil else { return }
        let punkt = convert(ereignis.locationInWindow, from: nil)
        guard let bereich = gummiband else {
            kontextmenue(bei: punkt, ereignis: ereignis)
            return
        }
        var neu = ereignis.modifierFlags.contains(.shift) ? auswahl : []
        neu.formUnion(plan.imBereich(bereich))
        auswaehlen(neu)
    }

    private func kontextmenue(bei punkt: NSPoint, ereignis: NSEvent) {
        guard let menue = menue(fuer: plan.element(bei: punkt)) else { return }
        NSMenu.popUpContextMenu(menue, with: ereignis, for: self)
    }

    /// Das Menü eines Tischs, des Lehrertischs oder der freien Fläche (`nil`) — für den Rechtsklick und, seit 3.1.0, für ⌃⏎ und
    /// die Bedienungshilfen (G110-34).
    func menue(fuer kennung: String?) -> NSMenu? {
        let menue = NSMenu()
        if let id = kennung {
            if !auswahl.contains(id) { auswaehlen([id]) }
            if id == Sitzplan.lehrertischKennung {
                let entfernen = NSMenuItem(title: "Lehrertisch entfernen", action: #selector(elementEntfernen(_:)),
                                           keyEquivalent: "")
                entfernen.representedObject = id
                menue.addItem(entfernen)
            } else {
                let umbenennen = NSMenuItem(title: "Umbenennen", action: #selector(tischUmbenennen(_:)),
                                            keyEquivalent: "")
                umbenennen.representedObject = id
                menue.addItem(umbenennen)
                if plan.tisch(id)?.lernender.isEmpty == false {
                    let loesen = NSMenuItem(title: "Bindung lösen", action: #selector(bindungLoesen(_:)),
                                            keyEquivalent: "")
                    loesen.representedObject = id
                    menue.addItem(loesen)
                }
                let entfernen = NSMenuItem(title: auswahl.count > 1 ? "\(auswahl.count) Tische entfernen" : "Tisch entfernen",
                                           action: #selector(elementEntfernen(_:)), keyEquivalent: "")
                entfernen.representedObject = id
                menue.addItem(entfernen)
            }
        } else if plan.lehrertisch == nil {
            menue.addItem(NSMenuItem(title: "Lehrertisch hinzufügen", action: #selector(lehrertischHinzufuegen(_:)),
                                     keyEquivalent: ""))
        } else {
            return nil
        }
        for eintrag in menue.items { eintrag.target = self }
        return menue
    }

    private func rahmen(_ id: String) -> NSRect? {
        id == Sitzplan.lehrertischKennung ? plan.lehrertischRahmen : plan.tisch(id)?.rahmen
    }

    /// Öffnet ein Menü ohne Maus — in der App AppKit selbst, in der Suite nur gezählt.
    var menueOeffnen: (NSMenu, NSPoint, NSView) -> Void = { menue, punkt, ansicht in
        _ = menue.popUp(positioning: nil, at: punkt, in: ansicht)
    }

    /// Das Tastaturkürzel von macOS für Kontextmenüs (⌃⏎): das Menü des gewählten Tischs, an ihm. AppKit fragt sonst nach dem Menü
    /// in der Mitte der Fläche. Der Rechtsklick bleibt, wie er ist.
    override func showContextMenuForSelection(_ sender: Any?) {
        guard umbenennfeld == nil, let id = plan.elementKennungen.first(where: { auswahl.contains($0) }), menueZeigen(id) else {
            nextResponder?.tryToPerform(#selector(NSResponder.showContextMenuForSelection(_:)), with: sender)
            return
        }
    }

    @discardableResult
    private func menueZeigen(_ id: String) -> Bool {
        guard let rahmen = rahmen(id), let menue = menue(fuer: id) else { return false }
        menueOeffnen(menue, NSPoint(x: rahmen.minX, y: rahmen.maxY), self)
        return true
    }

    @objc private func tischUmbenennen(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        umbenennenBeginnen(id)
    }

    @objc private func bindungLoesen(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        planAendern(plan.ohneBindung(id), Sitzplanhandgriff(name: Schrittname.tischBindungLoesen, kennung: id))
    }

    @objc private func elementEntfernen(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        // „Lehrertisch entfernen“ meint nur ihn: Gewählte Tische bleiben stehen und gewählt (G110-30).
        let nurLehrertisch = id == Sitzplan.lehrertischKennung
        let weg = !nurLehrertisch && auswahl.contains(id) ? auswahl : [id]
        let vorher = plan
        var neu = plan
        for kennung in weg { neu = neu.ohne(kennung) }
        let handgriff = Sitzplanansicht.entfernungsname(weg)
        auswaehlen(nurLehrertisch ? auswahl.subtracting(weg) : [])
        planAendern(neu, handgriff)
        entfernenAnsagen(weg, aus: vorher)
    }

    /// Sagt VoiceOver, was fort ist (E2471). Den Namen kennt nur der Plan von vorher. Das Entfernen zählt als Fokuswechsel, denn oft
    /// schließt sich dabei ein Menü: Im selben Augenblick ginge die Ansage verloren.
    private func entfernenAnsagen(_ weg: Set<String>, aus vorher: Sitzplan) {
        Ansager.gemeinsam.fokusGewechselt()
        let name = weg.first.flatMap(vorher.tisch).map { "Tisch \($0.name)" } ?? "Lehrertisch"
        ansagen((weg.count > 1 ? "\(weg.count) Tische" : name) + " entfernt", UUID())
    }

    /// Ein Tisch, mehrere Tische oder der Lehrertisch — das Menü sagt es
    /// hinterher genauso.
    static func entfernungsname(_ weg: Set<String>) -> Sitzplanhandgriff {
        if weg == [Sitzplan.lehrertischKennung] {
            return Sitzplanhandgriff(name: Schrittname.lehrertischEntfernen)
        }
        return Sitzplanhandgriff(name: weg.count > 1 ? Schrittname.tischeEntfernen
                                                     : Schrittname.tischEntfernen)
    }

    @objc private func lehrertischHinzufuegen(_ sender: NSMenuItem) {
        planAendern(plan.mitLehrertisch(), Sitzplanhandgriff(name: Schrittname.lehrertischHinzufuegen))
    }

    /// Entfernt die Auswahl in einem Schritt: ⌫, ⌦ und „Löschen“ aus dem Menü „Bearbeiten“.
    private func auswahlEntfernen() {
        let vorher = plan, weg = auswahl
        var neu = plan
        for kennung in weg { neu = neu.ohne(kennung) }
        auswaehlen([])
        planAendern(neu, Sitzplanansicht.entfernungsname(weg))
        entfernenAnsagen(weg, aus: vorher)
    }

    /// „Löschen“ aus dem Menü „Bearbeiten“, das den Befehl an den schickt, der die Tastatur hat (E2466). Beim Umbenennen
    /// nimmt ihn das Namensfeld.
    @objc func delete(_ sender: Any?) {
        guard umbenennfeld == nil, !auswahl.isEmpty else { return }
        auswahlEntfernen()
    }

    // ── Tastatur ──────────────────────────────────────────────────────────

    override func keyDown(with ereignis: NSEvent) {
        guard umbenennfeld == nil else { super.keyDown(with: ereignis); return }
        let schritt: CGFloat = ereignis.modifierFlags.contains(.shift) ? 1 : Sitzplanmasse.fangraster
        switch ereignis.keyCode {
        case 123, 124, 125, 126:
            guard !auswahl.isEmpty else { super.keyDown(with: ereignis); return }
            let weg: CGPoint = switch ereignis.keyCode {
            case 123: CGPoint(x: -schritt, y: 0)
            case 124: CGPoint(x: schritt, y: 0)
            case 125: CGPoint(x: 0, y: schritt)
            default: CGPoint(x: 0, y: -schritt)
            }
            // Jeder neue Druck merkt sich den Plan neu: Nach einem Fensterwechsel fehlt das Loslassen des vorigen.
            if vorDemSchieben == nil || !ereignis.isARepeat { vorDemSchieben = plan }
            // Mit Kennung: Wer die Pfeiltaste hält, schiebt einen Tisch, nicht zehn.
            planAendern(plan.verschoben(auswahl, um: weg, fangen: false),
                        Sitzplanhandgriff(name: Schrittname.tischeVerschieben,
                                          kennung: auswahl.sorted().joined(separator: ",")))
        case 48:
            let reihe = plan.elementKennungen
            guard !reihe.isEmpty else { super.keyDown(with: ereignis); return }
            let rueckwaerts = ereignis.modifierFlags.contains(.shift)
            let stelle = auswahl.count == 1 ? reihe.firstIndex(of: auswahl.first ?? "") : nil
            let naechste: Int = if let stelle {
                (stelle + (rueckwaerts ? reihe.count - 1 : 1)) % reihe.count
            } else {
                rueckwaerts ? reihe.count - 1 : 0
            }
            auswaehlen([reihe[naechste]])
        case 53:
            guard !auswahl.isEmpty else { super.keyDown(with: ereignis); return }
            auswaehlen([])
        case 36 where ereignis.modifierFlags.contains(.option):
            // ⌥⏎ benennt den einen angewählten Tisch um (B06).
            guard auswahl.count == 1, let id = auswahl.first, id != Sitzplan.lehrertischKennung else {
                super.keyDown(with: ereignis)
                return
            }
            umbenennenBeginnen(id)
        case 36:
            beiUebernehmen()
        case 51, 117:
            // ⌫ und ⌦ entfernen die Auswahl — wie „Tisch entfernen“ im Menü (B06).
            guard !auswahl.isEmpty else { super.keyDown(with: ereignis); return }
            auswahlEntfernen()
        default:
            super.keyDown(with: ereignis)
        }
    }

    /// Der Plan beim Druck der Pfeiltaste, bis sie losgelassen ist oder die Auswahl wechselt.
    private var vorDemSchieben: Sitzplan?
    /// Dieselbe für jede Lage: Die neue ersetzt eine, die noch wartet (E2476).
    private let lagekennung = UUID()

    /// Nach dem Loslassen einer Pfeiltaste sagt VoiceOver einmal, wo der Tisch steht, auch nach langem Halten und am Rand, wo nichts
    /// mehr geht (E2471). Mehrere Tische nennt es nur, wenn sich etwas bewegt hat.
    override func keyUp(with ereignis: NSEvent) {
        guard (123...126).contains(ereignis.keyCode), umbenennfeld == nil, let vorher = vorDemSchieben
        else { super.keyUp(with: ereignis); return }
        vorDemSchieben = nil
        if auswahl.count == 1, let id = auswahl.first, let ort = plan.ortsangabe(id) {
            ansagen("\(plan.tisch(id)?.name ?? "Lehrertisch"), \(ort)", lagekennung)
        } else if auswahl.count > 1, plan != vorher {
            ansagen("\(auswahl.count) Tische verschoben", UUID())
        }
    }

    // ── Umbenennen am Tisch ───────────────────────────────────────────────

    func umbenennenBeginnen(_ id: String) {
        guard let tisch = plan.tisch(id) else { return }
        umbenennenBeenden(uebernehmen: true)
        let feld = NSTextField(frame: tisch.rahmen.insetBy(dx: 3, dy: 12))
        feld.stringValue = tisch.name
        feld.font = Sitzplanansicht.namensschrift
        feld.alignment = .center
        feld.isBezeled = true
        feld.bezelStyle = .roundedBezel
        feld.focusRingType = .none
        feld.delegate = self
        feld.setAccessibilityLabel("Name am Tisch")
        addSubview(feld)
        umbenennfeld = feld
        umbenennTisch = id
        Schreibende.vormerken(umbenennkennung) { [weak self] in self?.umbenennenBeenden(uebernehmen: true) }
        needsDisplay = true
        window?.makeFirstResponder(feld)
        feld.currentEditor()?.selectAll(nil)
    }

    /// Unter dieser Kennung merkt `Schreibende` den getippten Namen vor (A105-01, E2126).
    private let umbenennkennung = UUID()

    private func umbenennenBeenden(uebernehmen: Bool) {
        guard let feld = umbenennfeld, let id = umbenennTisch else { return }
        let neu = feld.stringValue
        umbenennfeld = nil
        umbenennTisch = nil
        Schreibende.vormerken(umbenennkennung, nil)
        feld.removeFromSuperview()
        if uebernehmen {
            planAendern(plan.umbenannt(id, name: neu),
                        Sitzplanhandgriff(name: Schrittname.tischUmbenennen, kennung: id))
        }
        needsDisplay = true
        if window?.firstResponder !== self { window?.makeFirstResponder(self) }
    }

    func controlTextDidEndEditing(_ nachricht: Notification) {
        umbenennenBeenden(uebernehmen: true)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy befehl: Selector) -> Bool {
        if befehl == #selector(NSResponder.cancelOperation(_:)) {
            umbenennenBeenden(uebernehmen: false)
            return true
        }
        if befehl == #selector(NSResponder.insertNewline(_:)) {
            umbenennenBeenden(uebernehmen: true)
            return true
        }
        return false
    }

    // ── Bedienungshilfen: jeder Tisch ein Element mit Name und Lage ───────

    /// Je Tisch dasselbe Element, solange es den Tisch gibt: VoiceOver verlöre seinen Platz, entstünden sie bei jeder Frage neu.
    private var elemente: [String: Sitzplanelement] = [:]

    /// Der Rahmen zählt von der Fläche aus: So wandert er mit dem Fenster und beim Rollen mit (E2467). AppKit zählt dabei von
    /// unten, auch an einer gekippten Fläche (gemessen am 01.01.2027).
    private func rahmenSetzen(_ rahmen: NSRect, an e: NSAccessibilityElement) {
        e.setAccessibilityFrameInParentSpace(NSRect(x: rahmen.minX, y: bounds.height - rahmen.maxY,
                                                    width: rahmen.width, height: rahmen.height))
    }

    /// Name, Lage und „gewählt“ eines Elements nach dem jetzigen Stand.
    private func beschriften(_ e: Sitzplanelement) {
        guard let rahmen = rahmen(e.id), let ort = plan.ortsangabe(e.id) else { return }
        rahmenSetzen(rahmen, an: e)
        if let tisch = plan.tisch(e.id) {
            let person = tisch.lernender.isEmpty ? ""
                : ", zugeordnet: " + (personenname(tisch.lernender) ?? "eine Person der Lernendenverwaltung")
            e.setAccessibilityLabel("Tisch: \(tisch.name)\(person), \(ort)")
        } else {
            e.setAccessibilityLabel("Lehrertisch, \(ort)")
        }
        e.setAccessibilitySelected(auswahl.contains(e.id))
        e.setAccessibilityValue(auswahl.contains(e.id) ? "gewählt" : nil)
    }

    /// VoiceOver fragt das Element, auf dem es steht, ohne vorher die Kinder neu abzurufen.
    private func elementeNachfuehren() {
        // Wer selbst Mitteilungen schickt, meldet sich auch ab, wenn es ihn nicht mehr gibt (`NSAccessibility.h`).
        for (id, e) in elemente where rahmen(id) == nil {
            elemente[id] = nil
            mitteilen(e, .uiElementDestroyed)
        }
        elemente.values.forEach(beschriften)
    }

    private func element(_ id: String) -> Sitzplanelement {
        let e = elemente[id] ?? Sitzplanelement(id: id, flaeche: self)
        elemente[id] = e
        beschriften(e)
        return e
    }

    /// Eine Mitteilung an VoiceOver: in der App AppKit selbst, in der Suite nur gezählt.
    var mitteilen: (Any, NSAccessibility.Notification) -> Void = { NSAccessibility.post(element: $0, notification: $1) }

    /// Eine Ansage: in der App über den `Ansager`, in der Suite nur gezählt. Die Kennung sagt, welche wartende sie ersetzt.
    var ansagen: (String, UUID) -> Void = { Ansager.gemeinsam.ansagen([Ansageeintrag(id: $1, warnung: false, text: $0, einzeln: true)]) }

    fileprivate var hatTastatur: Bool { window?.firstResponder === self }

    /// Auch wer aus dem Namensfeld oder von einem Knopf kommt, wechselt den Fokus: Die nächste Ansage wartet danach.
    override func becomeFirstResponder() -> Bool {
        Ansager.gemeinsam.fokusGewechselt()
        return super.becomeFirstResponder()
    }

    /// Das Element des einen gewählten Tischs. Beim Umbenennen steht der Fokus im Namensfeld. Nimmt ⌘Z den Tisch fort, folgt die
    /// Auswahl dem Plan erst danach: Dazwischen gibt es ihn nicht mehr.
    private func gewaehltesElement() -> Sitzplanelement? {
        guard umbenennfeld == nil, auswahl.count == 1, let id = auswahl.first, rahmen(id) != nil else { return nil }
        return element(id)
    }

    /// VoiceOver folgt der Auswahl, solange die Fläche die Tastatur hat (E2471).
    private func fokusMelden() {
        guard hatTastatur else { return }
        Ansager.gemeinsam.fokusGewechselt()
        mitteilen(gewaehltesElement() ?? self, .focusedUIElementChanged)
    }

    /// VoiceOver steht damit auf dem gewählten Tisch statt auf der ganzen Fläche, wie im Raster.
    override var accessibilityFocusedUIElement: Any? {
        // AppKit bindet diese Eigenschaft nicht an den Hauptakteur, fragt sie aber auf dem Hauptthread ab.
        guard Thread.isMainThread else { return super.accessibilityFocusedUIElement }
        nonisolated(unsafe) var e: Sitzplanelement?
        MainActor.assumeIsolated { e = gewaehltesElement() }
        return e ?? super.accessibilityFocusedUIElement
    }

    override func accessibilityChildren() -> [Any]? {
        guard window != nil else { return nil }
        var kinder: [Any] = plan.tische.map { element($0.id) }
        if plan.lehrertischRahmen != nil { kinder.append(element(Sitzplan.lehrertischKennung)) }
        if let umbenennfeld { kinder += NSAccessibility.unignoredChildren(from: [umbenennfeld]) }
        let tafel = NSAccessibilityElement()
        tafel.setAccessibilityRole(.staticText)
        tafel.setAccessibilityLabel("Tafel")
        tafel.setAccessibilityParent(self)
        rahmenSetzen(Sitzplanmasse.tafel, an: tafel)
        kinder.append(tafel)
        return kinder
    }

    /// Drücken mit VoiceOver wählt den Tisch an und gibt der Fläche die Tastatur: Pfeiltasten, ⌥⏎ und ⌫ gelten dann ihm. Erst die
    /// Auswahl, dann die Tastatur: Wer dabei nach dem Fokus fragt, bekommt schon den neuen Tisch (außer aus dem Namensfeld).
    fileprivate func ohneMausWaehlen(_ id: String) -> Bool {
        guard plan.elementKennungen.contains(id) else { return false }
        umbenennenBeenden(uebernehmen: true)
        auswaehlen([id])
        window?.makeFirstResponder(self)
        return true
    }

    fileprivate func ohneMausMenue(_ id: String) -> Bool {
        guard ohneMausWaehlen(id) else { return false }
        return menueZeigen(id)
    }
}

/// Ein Tisch für die Bedienungshilfen: wählbar, mit dem Menü des Rechtsklicks (3.1.0, G110-34).
final class Sitzplanelement: NSAccessibilityElement {
    let id: String
    private weak var flaeche: Sitzplanansicht?

    init(id: String, flaeche: Sitzplanansicht) {
        self.id = id
        self.flaeche = flaeche
        super.init()
        setAccessibilityRole(.button)
        setAccessibilityParent(flaeche)
    }

    override func isAccessibilityFocused() -> Bool { ausfuehren { $0.hatTastatur && $0.auswahl == [$1] } }
    override func accessibilityPerformPress() -> Bool { ausfuehren { $0.ohneMausWaehlen($1) } }
    override func accessibilityPerformShowMenu() -> Bool { ausfuehren { $0.ohneMausMenue($1) } }

    /// AppKit bindet diese Methoden nicht an den Hauptakteur, ruft sie aber auf dem Hauptthread.
    private func ausfuehren(_ handlung: @MainActor (Sitzplanansicht, String) -> Bool) -> Bool {
        guard Thread.isMainThread, let flaeche else { return false }
        let id = id
        return MainActor.assumeIsolated { handlung(flaeche, id) }
    }
}

/// Die Fläche im Blatt — Plan und Auswahl als Bindungen, ein Umbenennen-Wunsch
/// von außen („Tisch hinzufügen“ öffnet gleich das Feld).
struct Sitzplanflaeche: NSViewRepresentable {
    @Binding var plan: Sitzplan
    @Binding var auswahl: Set<String>
    @Binding var umbenennen: String?
    let ton: Farbton
    /// Der Name der Person hinter einem gebundenen Tisch (E284).
    var personenname: (String) -> String? = { _ in nil }
    /// ⏎ auf der Fläche — das Blatt verdrahtet sein „Übernehmen“ (B08).
    var beiUebernehmen: () -> Void = {}
    /// Jede Änderung mit ihrem Handgriff — das Blatt führt den Verlauf (S6).
    var beiAenderung: (Sitzplan, Sitzplanhandgriff) -> Void = { _, _ in }

    func makeNSView(context: Context) -> Sitzplanansicht {
        let ansicht = Sitzplanansicht(plan: plan, ton: ton)
        // Die Fläche schreibt den Entwurf nicht selbst: Das Blatt nimmt ihn
        // entgegen, meldet den Schritt an und setzt ihn dann (S6).
        ansicht.beiAenderung = { neu, handgriff in context.coordinator.aenderung(neu, handgriff) }
        ansicht.beiAuswahl = { neu in context.coordinator.auswahl.wrappedValue = neu }
        ansicht.beiUebernehmen = { context.coordinator.uebernehmen() }
        ansicht.personenname = personenname
        return ansicht
    }

    func updateNSView(_ ansicht: Sitzplanansicht, context: Context) {
        context.coordinator.uebernehmen = beiUebernehmen
        context.coordinator.aenderung = beiAenderung
        ansicht.personenname = personenname
        if ansicht.plan != plan { ansicht.plan = plan }
        if ansicht.auswahl != auswahl { ansicht.auswahl = auswahl }
        if ansicht.ton != ton { ansicht.ton = ton }
        if let id = umbenennen {
            // Erst nach dem Durchlauf: Das Feld will die Schreibmarke, und ein
            // Zustand darf sich nicht mitten im Aufbau der Ansicht ändern.
            let wunsch = context.coordinator.umbenennen
            DispatchQueue.main.async {
                ansicht.umbenennenBeginnen(id)
                wunsch.wrappedValue = nil
            }
        }
    }

    func sizeThatFits(_ vorschlag: ProposedViewSize, nsView: Sitzplanansicht, context: Context) -> CGSize? {
        CGSize(width: Sitzplanmasse.breite, height: Sitzplanmasse.hoehe)
    }

    func makeCoordinator() -> Koordinator {
        Koordinator(plan: $plan, auswahl: $auswahl, umbenennen: $umbenennen)
    }

    @MainActor
    final class Koordinator {
        let plan: Binding<Sitzplan>
        let auswahl: Binding<Set<String>>
        let umbenennen: Binding<String?>
        var uebernehmen: () -> Void = {}
        var aenderung: (Sitzplan, Sitzplanhandgriff) -> Void = { _, _ in }

        init(plan: Binding<Sitzplan>, auswahl: Binding<Set<String>>, umbenennen: Binding<String?>) {
            self.plan = plan
            self.auswahl = auswahl
            self.umbenennen = umbenennen
        }
    }
}
