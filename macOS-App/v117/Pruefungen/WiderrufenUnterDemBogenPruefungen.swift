// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Unterrichtsplanung

/// ⌘Z unter einem Bogen am Blatt „Lernende“ (G2-07, E776).
///
/// Steht ein Bogen auf dem Blatt („Rückmeldungsliste“, „Zeilen wählen“, Maßnahme/Termin, Import), zeigt er eine Kopie des
/// Entwurfs. Nähme ⌘Z darunter einen Schritt zurück, liefen Bogen und Entwurf auseinander. Darum weist der Speicher ⌘Z und ⇧⌘Z
/// ab, solange ein Bogen steht — mit Ton, der Verlauf bleibt. Ohne Bogen wie bisher.
@Suite("⌘Z unter einem Bogen am Blatt „Lernende“ (G2-07, E776)")
@MainActor
struct WiderrufenUnterDemBogenPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    /// Ein Speicher mit offenem Blatt „Lernende“ und einem Schritt im Verlauf des Blatts.
    private func blattMitSchritt(_ ordner: URL, bogen: @escaping () -> Bool,
                                 gesetzt: @escaping @MainActor (Lernendenbestand) -> Void) -> Planungsspeicher {
        let s = Planungsspeicher(ablage: Ablage(ordner: ordner))
        s.lernendenblattUebernimmt(gesetzt, griff: Lernendenblattgriff(bogenOffen: bogen))
        let vorher = Lernendenbestand.leer(planung: "p-1", schuljahr: "2026/27", jetzt: "2026-10-23T10:00:00Z")
        let nachher = Lernendenbestand.leer(planung: "p-1", schuljahr: "2026/27", jetzt: "2026-10-23T10:05:00Z")
        s.lernendenverlauf.anmelden(Schrittname.lerngruppeAnlegen, vorher: vorher, nachher: nachher)
        return s
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory.appending(component: "bogen-z-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    @Test("Bei offenem Bogen: ⌘Z nimmt nichts zurück, ein Ton")
    func abgewiesen() throws {
        let ablage = try ordner("offen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        var gesetzt: [Lernendenbestand] = []
        let s = blattMitSchritt(ablage, bogen: { true }, gesetzt: { gesetzt.append($0) })
        let toene = s.systemtoene
        s.widerrufen()
        #expect(gesetzt.isEmpty && s.lernendenverlauf.kannZurueck, "der Schritt bleibt, der Entwurf auch")
        #expect(s.systemtoene == toene + 1, "ein Ton")
        s.lernendenblattGibtAb()
    }

    @Test("Ohne Bogen wie bisher: ⌘Z nimmt den Schritt zurück, ⇧⌘Z bringt ihn")
    func ohneBogen() throws {
        let ablage = try ordner("zu")
        defer { try? FileManager.default.removeItem(at: ablage) }
        var gesetzt: [Lernendenbestand] = []
        let s = blattMitSchritt(ablage, bogen: { false }, gesetzt: { gesetzt.append($0) })
        let toene = s.systemtoene
        s.widerrufen()
        #expect(gesetzt.count == 1 && !s.lernendenverlauf.kannZurueck && s.systemtoene == toene, "zurückgenommen, ohne Ton")
        s.wiederholen()
        #expect(gesetzt.count == 2 && s.lernendenverlauf.kannZurueck, "wiederholt")
        s.lernendenblattGibtAb()
    }

    @Test("E841: Bei offenem Bogen nennt das Menü keinen Schritt — ohne Bogen wieder mit Namen, auch „Wiederholen: …“")
    func titelOhneNamen() throws {
        let ablage = try ordner("titel")
        defer { try? FileManager.default.removeItem(at: ablage) }
        var bogen = true
        let s = blattMitSchritt(ablage, bogen: { bogen }, gesetzt: { _ in })
        #expect(s.widerrufenTitel == "Widerrufen" && s.wiederholenTitel == "Wiederholen", "Bogen offen: ohne Namen")
        bogen = false
        #expect(s.widerrufenTitel == "Widerrufen: " + Schrittname.lerngruppeAnlegen, "Bogen zu: der Name kommt wieder")
        s.widerrufen()
        #expect(s.wiederholenTitel == "Wiederholen: " + Schrittname.lerngruppeAnlegen)
        bogen = true
        #expect(s.wiederholenTitel == "Wiederholen", "Bogen offen: auch „Wiederholen“ ohne Namen")
        s.lernendenblattGibtAb()
    }

    @Test("Bei offenem Bogen bleibt auch ⇧⌘Z ohne Wirkung, mit Ton")
    func wiederholenAbgewiesen() throws {
        let ablage = try ordner("vor")
        defer { try? FileManager.default.removeItem(at: ablage) }
        var gesetzt: [Lernendenbestand] = []
        var bogen = false
        let s = blattMitSchritt(ablage, bogen: { bogen }, gesetzt: { gesetzt.append($0) })
        s.widerrufen()
        try #require(gesetzt.count == 1, "ohne Bogen zurückgenommen")
        bogen = true
        let toene = s.systemtoene
        s.wiederholen()
        #expect(gesetzt.count == 1 && !s.lernendenverlauf.kannZurueck, "nichts wiederholt")
        #expect(s.systemtoene == toene + 1, "ein Ton")
        s.lernendenblattGibtAb()
    }

    // ── Die Probe räumt ohne Rückfrage auf (E2462) ───────────────────────

    @Test("E2462: Zum Aufräumen nimmt die Probe am Blatt „Lernende“ mit ⌘Z genau bis zum Stand beim Öffnen zurück, ohne Änderung nichts")
    func probeNimmtZurueck() throws {
        let ablage = try ordner("probe")
        defer { try? FileManager.default.removeItem(at: ablage) }
        func stand(_ minute: Int) -> Lernendenbestand {
            Lernendenbestand.leer(planung: "p-1", schuljahr: "2026/27", jetzt: "2026-10-23T10:0\(minute):00Z")
        }
        let ausgang = stand(0)
        var entwurf = ausgang, bogen = false, namen = false
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.lernendenblattUebernimmt({ entwurf = $0 }, griff: Lernendenblattgriff(
            bogenOffen: { bogen }, ausgang: { ausgang }, namenOffen: { namen }, aenderungen: { entwurf == ausgang ? nil : entwurf }))
        let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: true)
        fenster.isReleasedWhenClosed = false
        func gedrueckt() -> Int {
            var tasten: [NSEvent] = []
            Pruefstaende.zuruecknahmeEinreihen(s, an: fenster) { tasten.append($0) }
            #expect(tasten.allSatisfy { $0.charactersIgnoringModifiers == "z" && $0.modifierFlags.contains(.command) }, "nur ⌘Z")
            let unten = tasten.filter { $0.type == .keyDown }.count
            #expect(tasten.count == 2 * unten, "zu jedem Druck ein Loslassen")
            return unten
        }
        #expect(gedrueckt() == 0, "keine Änderung, kein Schritt")
        // Wie im Schritt „Rückmeldungsliste“: ein Schritt im Verlauf, der Entwurf wie beim Öffnen. ⌘Z änderte ihn erst.
        s.lernendenverlauf.anmelden(Schrittname.lerngruppeAnlegen, vorher: stand(9), nachher: ausgang)
        #expect(gedrueckt() == 0, "ein Schritt, aber keine Änderung")
        s.lernendenverlauf.anmelden(Schrittname.lerngruppeAnlegen, vorher: ausgang, nachher: stand(8))
        s.lernendenverlauf.anmelden(Schrittname.lerngruppeAnlegen, vorher: stand(8), nachher: ausgang)
        #expect(gedrueckt() == 0, "hin und wieder her: Der Entwurf ist wie beim Öffnen")
        for minute in 1...3 {
            s.lernendenverlauf.anmelden(Schrittname.lerngruppeAnlegen, vorher: entwurf, nachher: stand(minute))
            entwurf = stand(minute)
        }
        bogen = true
        #expect(gedrueckt() == 0, "ein Bogen steht")
        bogen = false
        namen = true
        #expect(gedrueckt() == 0, "eine getippte Namensliste steht")
        namen = false
        let zahl = gedrueckt()
        #expect(zahl == 3, "drei Schritte seit dem Öffnen")
        for _ in 0..<zahl { s.widerrufen() }
        #expect(entwurf == ausgang && gedrueckt() == 0, "danach steht der Entwurf wie beim Öffnen, ⎋ fragt nicht")
        entwurf = stand(1)
        s.lernendenblattGibtAb()
        #expect(gedrueckt() == 0, "kein Blatt „Lernende“")
    }

    @Test("E2462: Beide Aufräumwege der Prüfstände nehmen zurück, bevor ⎋ kommt",
          arguments: [("App/Lernendenprobe.swift", "func blattSchliessen("), ("App/Eingabemessung.swift", "func aufraeumen(")])
    func zurueckVorDemEscape(datei: String, anfang: String) throws {
        let teile = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle(datei)).components(separatedBy: anfang)
        try #require(teile.count == 2, "der Aufräumweg steht genau einmal da")
        let rumpf = teile[1].components(separatedBy: "\n            }\n")[0]
        let bisEscape = rumpf.components(separatedBy: #"taste("\u{1"#)
        #expect(bisEscape.count == 2 && bisEscape[0].contains("await Pruefstaende.lernendeZuruecknehmen(speicher, an: "),
                "im Rumpf selbst, vor dem einen ⎋")
    }
}
