// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// „Ablage → Lernende einlesen …“ mit einem Behälter, den eine neuere Fassung der App geschrieben hat (F104-13). Bis 2.9.8
/// hieß er „kein Export der Lernendenverwaltung“, während „Öffnen …“ an derselben Datei den richtigen Grund nannte.
@Suite("Lernende einlesen: Behälter aus einer neueren Fassung")
@MainActor
struct ExportNeuereFassungPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func eingeschaltet(_ ordner: URL) async throws -> Planungsspeicher {
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let s = Planungsspeicher(ablage: Ablage(ordner: ordner))
        s.planung = Planung.leer(titel: "Eigene Planung", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                                 basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        s.jetztSichern()
        _ = try #require(await s.verschluesselungVorbereitenAsynchron(passphrase: "Ein Satz, den man behält"))
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)
        try #require(s.lernendenEinlesenAusgeschlossen == nil, "Vorbedingung: Das Einlesen kann gehen")
        return s
    }

    @Test("Ein Export aus einer neueren Fassung heißt so, mit demselben Satz wie bei „Öffnen …“; ein Blatt öffnet sich nicht (F104-13)")
    func neuererExport() async throws {
        let ordner = URL.temporaryDirectory.appending(component: "f104-13-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let s = try await eingeschaltet(ordner)
        let fremder = Tresor.neu()
        try fremder.passphraseSetzen("Passphrase L 2026", runden: Tresor.rundenMindestens)
        let gueltig = String(decoding: try fremder.versiegeln(Data(#"{"lernende":[]}"#.utf8), inhalt: .lernende, ziel: .export),
                             as: UTF8.self)
        let neuer = gueltig.replacingOccurrences(of: "\"version\":\(Tresor.version),", with: "\"version\":\(Tresor.version + 1),")
        try #require(neuer != gueltig, "die Fassung steht, wo sie erwartet wird")
        let url = ordner.appending(component: "lernende-neuer.json")
        try Data(neuer.utf8).write(to: url)
        let soll = "Der Behälter stammt aus einer neueren Fassung (\(Tresor.version + 1)) und bleibt unangetastet — bitte die App "
            + "aktualisieren."
        for weg in ["Lernende einlesen …", "Öffnen …"] {
            let bekannt = Set(s.meldungen.map(\.id))
            if weg == "Öffnen …" { s.importieren(von: url) } else { s.lernendenEinlesen(von: url) }
            let gemeldet = s.meldungen.filter { !bekannt.contains($0.id) }
            #expect(gemeldet.map(\.text) == [soll] && gemeldet.first?.art == .warnung, "\(weg): \(gemeldet.map(\.text))")
            #expect(!s.entsperrungOffen && s.offenerDialog == nil && s.lernendenLeer, "\(weg): nichts öffnet sich")
        }
    }

    @Test("Eine Datei, die kein Export der Lernendenverwaltung ist, heißt weiter so (F104-13)",
          arguments: ["klartext", "planung", "beschaedigt"])
    func fremdeDatei(_ art: String) async throws {
        let ordner = URL.temporaryDirectory.appending(component: "f104-13-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let s = try await eingeschaltet(ordner)
        let fremder = Tresor.neu()
        try fremder.passphraseSetzen("Passphrase L 2026", runden: Tresor.rundenMindestens)
        let planung = try fremder.versiegeln(Data("{}".utf8), inhalt: .planung, ziel: .export)
        let daten = switch art {
        case "klartext": Data("{}".utf8)
        case "planung": planung
        default: Data(String(decoding: planung, as: UTF8.self)
            .replacingOccurrences(of: "\"verfahren\":", with: "\"verfahrenX\":").utf8)
        }
        let bekannt = Set(s.meldungen.map(\.id))
        s.lernendenEinlesen(daten: daten, von: ordner.appending(component: "fremd.json"))
        let gemeldet = s.meldungen.filter { !bekannt.contains($0.id) }
        #expect(gemeldet.map(\.text) == ["„fremd.json“ ist kein Export der Lernendenverwaltung."] && gemeldet.first?.art == .warnung,
                "\(gemeldet.map(\.text))")
        #expect(!s.entsperrungOffen && s.offenerDialog == nil)
    }
}
