// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── ⌘Q, während „Datei entsperren“ steht (G110-08, E2404) ────────────────────────────────────────────────
// ⌘Q schließt das Blatt. Bleibt die App danach offen, weil die Sicherung scheiterte und „Abbrechen“ gewählt ist, galt die
// Datei bis 3.0.2 bis zum Neustart als offen: „Planung anlegen“ ging nicht, und dieselbe Datei wies die App mit dem Satz zur
// neueren Fassung ab (am Fenster gemessen am 28.12.2026).

@Suite("⌘Q bei offenem „Datei entsperren“: Bleibt die App offen, ist die Datei nicht mehr angefragt (G110-08)")
@MainActor
struct DateiEntsperrenUndBeendenPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "g110-08-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func schreibrecht(_ ordner: URL, _ an: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: an ? 0o700 : 0o500], ofItemAtPath: ordner.path)
    }

    private func speicher(_ ablage: URL) throws -> Planungsspeicher {
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = Planung.leer(titel: "Eigene Planung", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                                 basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        s.jetztSichern()
        return s
    }

    /// Eine Planung unter einer anderen Passphrase, wie sie ein alter Mac hinterließe.
    private func fremdeDatei(_ s: Planungsspeicher, in ordner: URL) throws -> URL {
        let fremder = Tresor.neu()
        try fremder.passphraseSetzen("Passphrase vom alten Mac", runden: Tresor.rundenMindestens)
        var p = try #require(s.planung)
        p.titel = "Planung vom alten Mac"
        p.erstellt = "2027-07-01T10:00:00.000Z"
        let ziel = ordner.appending(component: "Planung vom alten Mac.json")
        try fremder.versiegeln(try Planungsdatei.schreiben(p), inhalt: .planung, ziel: .export).write(to: ziel)
        return ziel
    }

    @Test("G110-08 (seit 3.0.3, E2404): ⌘Q, die Sicherung scheitert, „Abbrechen“: Danach geht „Planung anlegen“, und dieselbe Datei öffnet wieder „Datei entsperren“")
    func dateiNachAbgebrochenemBeenden() async throws {
        let ablage = try ordner("ablage")
        let quelle = try ordner("quelle")
        defer {
            try? schreibrecht(ablage, true)
            for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) }
        }
        let s = try speicher(ablage)
        // Neben einer Planung im Klartext nimmt die App keine verschlüsselte Datei an.
        _ = try s.pruefverschluesselung("Ein Satz, den man behält")
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.rueckfrageSichtbar = { [weak s] in s?.rueckfrage != nil }
        s.fensterFuerFrage = { {} }
        var beendet = 0
        s.appBeenden = { beendet += 1 }
        let datei = try fremdeDatei(s, in: quelle)
        s.importieren(von: datei)
        try #require(s.offenerDialog == .entsperren && s.dateiEntsperrung != nil && s.entsperrungOffen, "Vorbedingung: „Datei entsperren“ steht")

        try schreibrecht(ablage, false)
        s.titelSetzen("Noch nicht gesichert")
        s.beenden()
        try #require(s.rueckfrage?.bestaetigung == "Trotzdem beenden", "Vorbedingung: die Frage nach dem Verlust")
        s.rueckfrageBeantworten(false)
        await uhr.vorruecken(um: .seconds(1))
        #expect(beendet == 0 && s.offenerDialog == nil && s.rueckfrage == nil, "„Abbrechen“: Die App bleibt, das Blatt ist zu")
        try schreibrecht(ablage, true)
        s.jetztSichern()
        #expect(!s.verlustDroht, Comment(rawValue: s.sicherung.stillgrund))

        #expect(!s.entsperrungOffen && s.dateiEntsperrung == nil, "die Datei ist nicht mehr angefragt")
        #expect(s.planungAnlegbar, "„Planung anlegen“ geht")
        let bekannt = Set(s.meldungen.map(\.id))
        s.importieren(von: datei)
        #expect(s.offenerDialog == .entsperren && s.dateiEntsperrung?.ziel.datei?.lastPathComponent == datei.lastPathComponent,
                "dieselbe Datei öffnet wieder ihr Blatt — \(s.meldungen.filter { !bekannt.contains($0.id) }.map(\.text))")
        #expect(s.planung?.titel == "Noch nicht gesichert", "die eigene Planung bleibt, wie sie war")
    }

    @Test("G110-08 (BX-R-01): ⌘Q, während „Datei entsperren“ einem anderen Blatt erst folgt: Bleibt die App offen, ist auch diese Datei nicht mehr angefragt")
    func vorgemerkteDateiBeimBeenden() throws {
        let ablage = try ordner("vorgemerkt"), quelle = try ordner("vorgemerkt-quelle"), fremd = try ordner("vorgemerkt-fremd")
        defer { for o in [ablage, quelle, fremd] { try? FileManager.default.removeItem(at: o) } }
        let datei = try fremdeDatei(try speicher(fremd), in: quelle)
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.starten()
        s.offenerDialog = nil
        s.ersteinrichtungsschritt = .verschluesselung
        s.offenerDialog = .ersteinrichtung
        // Die App bleibt, obwohl das Beenden durchging, wie bei einem Blatt, das AppKit noch hält.
        var beendet = 0
        s.appBeenden = { beendet += 1 }
        s.importieren(von: datei)
        try #require(s.offenerDialog == nil && s.naechsterDialog == .entsperren && s.dateiEntsperrung != nil,
                     "Vorbedingung: Frage 1 blendet aus, „Datei entsperren“ ist vorgemerkt")
        s.beenden()
        #expect(beendet == 1 && s.offenerDialog == nil && s.naechsterDialog == nil, "beendet ohne Frage, kein Blatt steht oder folgt")
        #expect(!s.entsperrungOffen && s.dateiEntsperrung == nil, "die Datei ist nicht mehr angefragt")
        #expect(s.planungAnlegbar, "„Planung anlegen“ geht")
        s.importieren(von: datei)
        #expect(s.offenerDialog == .entsperren && s.dateiEntsperrung != nil, "dieselbe Datei öffnet wieder ihr Blatt")
    }

    @Test("G110-08: Eine gesperrte eigene Planung bleibt auch nach einem abgelehnten Beenden gesperrt und lässt sich wieder entsperren")
    func eigenePlanungBleibtGesperrt() async throws {
        let ablage = try ordner("gesperrt")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = try speicher(ablage)
        _ = try #require(await s.verschluesselungVorbereitenAsynchron(passphrase: "Ein Satz, den man behält"))
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)

        let n = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        n.takt = uhr
        defer { uhr.abraeumen() }
        n.starten()
        try #require(n.entsperrungOffen && n.offenerDialog == .entsperren, "Vorbedingung: Die Ablage wartet auf das Entsperren")
        // Die App bleibt, obwohl das Beenden durchging, wie bei einem Blatt, das AppKit noch hält.
        var beendet = 0
        n.appBeenden = { beendet += 1 }
        n.beenden()
        let versucht = await uhr.vorruecken(bis: { beendet == 1 }, hoechstens: .seconds(2))
        #expect(versucht && n.offenerDialog == nil, "beendet ohne Frage, das Blatt ist zu")
        #expect(n.verschluesselungsstand == .gesperrt && n.entsperrungOffen && !n.planungAnlegbar && n.planung == nil,
                "die eigene Planung bleibt gesperrt, „Planung anlegen“ bleibt zu")
        n.entsperrungMitBlatt()
        #expect(n.offenerDialog == .entsperren, "der Leerzustand führt wieder zum Entsperren")
        await n.entsperren(passphrase: "Ein Satz, den man behält")
        #expect(n.verschluesselungsstand == .an && n.planung?.titel == "Eigene Planung")
    }
}
