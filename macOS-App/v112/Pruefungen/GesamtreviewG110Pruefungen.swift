// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Observation
import SwiftUI
import Testing

@testable import Unterrichtsplanung

// ── Gesamtreview der Fassung 3.0.1 (seit 3.0.2) ───────────────────────────
// Der Menüeintrag zur gesperrten Ablage, „Lehrertisch entfernen“, ⌘Z in einem Textfeld, dessen Text die App gesetzt hat, der
// Sitzplan auf anderem Papier und zwei Stellen am Quelltext. Personen und Termine prüft `TerminkopplungPruefungen`.

@Suite("Gesamtreview G110: Menüeintrag zur Sperre, Lehrertisch, Textfeld, Sitzplandruck, zwei kleine Stellen")
@MainActor
struct GesamtreviewG110Pruefungen {

    private static func quelle(_ pfad: String) throws -> String {
        let datei = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung/" + pfad)
        return HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // ── Punkt 1 ───────────────────────────────────────────────────────────

    @Test("G110-03: „Unterbrochenen Übergang beiseitelegen …“ steht in einer eigenen Ansicht; die Menüleiste selbst liest die Sperre nicht")
    func eintragZurSperreFuerSich() throws {
        let text = try Self.quelle("App/Befehle.swift")
        #expect(text.ranges(of: "blockadeRaeumbar").count == 1, "eine Stelle")
        let ansicht = try #require(text.range(of: "struct UebergangsBefehl: View { let speicher: Planungsspeicher "),
                                   "eine eigene Ansicht wie „Stand der Web App abrufen“")
        let stelle = try #require(text.range(of: "blockadeRaeumbar"))
        #expect(stelle.lowerBound > ansicht.upperBound, "gelesen wird dort")
        #expect(text.contains("UebergangsBefehl(speicher: speicher)"), "und im Menü „Ablage“ eingesetzt")
    }

    // ── Punkt 3 ───────────────────────────────────────────────────────────

    @Test("G110-30: „Lehrertisch entfernen“ nimmt bei gewählten Tischen nur den Lehrertisch, die Tische bleiben gewählt; „Tische entfernen“ nimmt alle")
    func lehrertischAllein() throws {
        let plan = Sitzplan.anordnen(klasseId: "k1", namen: ["Anna", "Ben", "Cem"]).mitLehrertisch()
        let tische = Set(plan.tische.map(\.id))
        func entfernt(_ kennung: String, auswahl: Set<String>) -> (Sitzplan?, String?, Set<String>) {
            let ansicht = Sitzplanansicht(plan: plan, ton: Farbwelt.ton(0))
            var danach: Sitzplan?, name: String?
            ansicht.beiAenderung = { (danach, name) = ($0, $1.name) }
            ansicht.auswahl = auswahl
            let eintrag = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            eintrag.representedObject = kennung
            _ = ansicht.perform(NSSelectorFromString("elementEntfernen:"), with: eintrag)
            return (danach, name, ansicht.auswahl)
        }
        let alle = tische.union([Sitzplan.lehrertischKennung])
        for auswahl in [alle, [Sitzplan.lehrertischKennung], []] {
            let (danach, name, gewaehlt) = entfernt(Sitzplan.lehrertischKennung, auswahl: auswahl)
            #expect(danach?.tische == plan.tische && danach?.lehrertisch == nil, "\(auswahl.count) gewählt: nur der Lehrertisch geht")
            #expect(name == Schrittname.lehrertischEntfernen)
            #expect(gewaehlt == auswahl.subtracting([Sitzplan.lehrertischKennung]), "die übrige Auswahl bleibt")
        }
        // Am Tisch wie bisher: alle gewählten, sonst der eine.
        let (leer, mehrere, danach) = entfernt(plan.tische[0].id, auswahl: alle)
        #expect(leer?.tische.isEmpty == true && leer?.lehrertisch == nil && mehrere == Schrittname.tischeEntfernen && danach.isEmpty)
        let (einer, name, _) = entfernt(plan.tische[0].id, auswahl: [])
        #expect(einer?.tische.count == 2 && einer?.lehrertisch != nil && name == Schrittname.tischEntfernen)
    }

    // ── Punkt 4 ───────────────────────────────────────────────────────────

    @MainActor
    @Observable
    final class Texte {
        var erster = ""
        var zweiter = ""
    }

    private struct Felderpaar: View {
        @Bindable var texte: Texte
        var body: some View {
            VStack {
                Textfeld(text: $texte.erster, beschriftung: "Erstes Feld")
                Textfeld(text: $texte.zweiter, beschriftung: "Zweites Feld", namen: true)
            }
            .frame(width: 400, height: 300)
        }
    }

    /// Zwei Textfelder in einem Fenster, das nie auf den Bildschirm kommt; sie teilen sich den Verlauf des Fensters. Den Wert hinter
    /// dem Feld führt macOS nach ⌘Z nur am sichtbaren Fenster nach (gemessen am 25.12.2026). Ihn prüft `Blattprobe`, hier zählt das Feld.
    @MainActor
    private final class Felder {
        let texte = Texte()
        let fenster: NSWindow
        let erstes: NSTextView, zweites: NSTextView

        init() throws {
            fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: true)
            fenster.isReleasedWhenClosed = false
            fenster.contentView = NSHostingView(rootView: Felderpaar(texte: texte))
            Felder.anordnen(fenster)
            func alle(_ ansicht: NSView) -> [NSView] { [ansicht] + ansicht.subviews.flatMap(alle) }
            let felder = try #require(fenster.contentView.map(alle)).compactMap { $0 as? NSTextView }
            erstes = try #require(felder.first { $0.accessibilityLabel() == "Erstes Feld" })
            zweites = try #require(felder.first { $0.accessibilityLabel() == "Zweites Feld" })
        }

        /// SwiftUI zeichnet beim Anordnen, AppKit schließt den Schritt am Ende eines Durchgangs der Laufschleife.
        static func anordnen(_ fenster: NSWindow) {
            for _ in 0..<12 {
                fenster.contentView?.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0, false)
            }
        }

        func tippen(_ text: String, _ feld: NSTextView) {
            fenster.makeFirstResponder(feld)
            for zeichen in text {
                feld.insertText(String(zeichen), replacementRange: NSRange(location: NSNotFound, length: 0))
                Felder.anordnen(fenster)
            }
        }

        func zurueck() { zweites.undoManager?.undo(); Felder.anordnen(fenster) }
        func vor() { zweites.undoManager?.redo(); Felder.anordnen(fenster) }
    }

    @Test("G110-28: Setzt die App den Text eines Felds, ändert ⌘Z ihn nicht; danach Getipptes geht zurück und wieder vor, das Feld daneben auch")
    func verlaufNachGesetztemText() throws {
        let f = try Felder()
        f.tippen("xy", f.erstes)
        f.tippen("ab", f.zweites)
        #expect(f.texte.erster == "xy" && f.texte.zweiter == "ab" && f.erstes.undoManager === f.zweites.undoManager)
        // Ergänzt, wie der Import die Klassen an die Liste hängt.
        f.texte.zweiter = "Klasse 6a\nKlasse 7b"
        Felder.anordnen(f.fenster)
        #expect(f.zweites.string == "Klasse 6a\nKlasse 7b")
        f.fenster.makeFirstResponder(f.zweites)
        f.zweites.setSelectedRange(NSRange(location: f.zweites.string.utf16.count, length: 0))
        f.tippen("cd", f.zweites)
        #expect(f.texte.zweiter == "Klasse 6a\nKlasse 7bcd")
        f.zurueck()
        // Vor 3.0.2 stand hier ein falscher Rest. Weiter nur, wenn er stimmt: Am geleerten Feld bräche der alte Verlauf mit einer Ausnahme ab.
        try #require(f.zweites.string == "Klasse 6a\nKlasse 7b", "\(f.zweites.string)")
        f.vor()
        #expect(f.zweites.string == "Klasse 6a\nKlasse 7bcd", "⇧⌘Z")
        f.zurueck()
        f.zurueck()
        try #require(f.zweites.string == "Klasse 6a\nKlasse 7b", "das nächste ⌘Z lässt den gesetzten Text, wie er ist")
        #expect(f.erstes.string == "", "und gilt dem Feld daneben, dessen Verlauf bleibt")
    }

    @Test("G110-28: Leert die App das Feld, bringt ⌘Z das Verworfene nicht zurück, und neu Getipptes lässt sich widerrufen")
    func verlaufNachGeleertemText() throws {
        // Die Einträge des Felds müssen fort sein, ehe ⌘Z sie anfasst: Vor 3.0.2 bräche es hier mit einer Ausnahme ab.
        try verlaufNachGesetztemText()
        let f = try Felder()
        f.tippen("Anna", f.zweites)
        f.texte.zweiter = ""
        Felder.anordnen(f.fenster)
        #expect(f.zweites.string == "")
        f.zurueck()
        #expect(f.zweites.string == "" && f.texte.zweiter == "", "die verworfenen Namen kommen nicht wieder")
        f.tippen("Ben", f.zweites)
        #expect(f.texte.zweiter == "Ben")
        f.zurueck()
        #expect(f.zweites.string == "")
        f.vor()
        #expect(f.zweites.string == "Ben")
    }

    // ── Punkt 5 ───────────────────────────────────────────────────────────

    @Test("G110-21: Ändert der Druckdialog das Papier, zieht das Blatt des Sitzplans nach; ein PDF bleibt bei Verschlüsselung abgewiesen",
          arguments: [NSSize(width: 595, height: 842), NSSize(width: 595, height: 420), NSSize(width: 842, height: 595)])
    func sitzplanAufAnderemPapier(_ papier: NSSize) throws {
        let klasse = Standardkurse.aufbauen([("7a", "Mathematik")])[0]
        let plan = Sitzplan.anordnen(klasseId: klasse.id, namen: ["Name 1", "Name 2"]).mitLehrertisch()
        for verschluesselt in [false, true] {
            let vorgang = try #require(Sitzplandruck.vorgang(plan, klasse: klasse, verschluesselt: verschluesselt) {})
            let blatt = try #require(vorgang.view as? Sitzplanblatt)
            let vorher = blatt.bounds.size
            NSPrintOperation.current = vorgang
            defer { NSPrintOperation.current = nil }
            var bereich = NSRange()
            #expect(blatt.knowsPageRange(&bereich) && blatt.bounds.size == vorher, "ohne Änderung im Dialog bleibt das Blatt")
            vorgang.printInfo.paperSize = papier
            #expect(blatt.knowsPageRange(&bereich) && bereich == NSRange(location: 1, length: 1))
            let bedruckbar = Drucken.blattmass(vorgang.printInfo)
            #expect(blatt.bounds.size == bedruckbar && blatt.rectForPage(1).size == bedruckbar, "\(blatt.bounds.size) statt \(bedruckbar)")
            #expect(bedruckbar.width <= papier.width && bedruckbar.height <= papier.height, "das Blatt passt auf das Papier")
            vorgang.printInfo.jobDisposition = .save
            _ = blatt.knowsPageRange(&bereich)
            #expect(vorgang.printInfo.jobDisposition == (verschluesselt ? .cancel : .save))
        }
    }

    // ── Punkt 7 ───────────────────────────────────────────────────────────

    @Test("G110-15: Nach „Weiter“ leert die Ersteinrichtung beide Felder der Passphrase; bei einem Fehler bleiben sie stehen")
    func ersteinrichtungLeertDieFelder() throws {
        let text = try Self.quelle("Oberflaeche/Dialoge/ErsteinrichtungDialog.swift")
        // Nur wenn das Blatt folgt: Nach „Abbrechen“ endet „Weiter“ ohne Fehler, und im Feld stünde schon neu Getipptes.
        #expect(text.contains("do { try await speicher.ersteinrichtungWeiterAsynchron(passphrase: eingegeben) "
                              + "guard case .blatt = speicher.ersteinrichtungsschritt else { return } passphrase = \"\" "
                              + "wiederholung = \"\" } catch { fehler = error.localizedDescription }"))
    }

    @Test("G110-31: Der Stundenplan zeichnet eine Zeile nur mit einer Stunde, die es im Zeitraster gibt")
    func zeilenkopfMitSchranke() throws {
        let text = try Self.quelle("Oberflaeche/Dialoge/StundenplanAnsicht.swift")
        let zugriffe = text.ranges(of: ".stunden[nummer - 1]")
        #expect(!zugriffe.isEmpty)
        for zugriff in zugriffe {
            let davor = text[..<zugriff.lowerBound].suffix(120)
            #expect(davor.contains(".stunden.indices.contains(nummer - 1)"), "\(davor)")
        }
    }
}
