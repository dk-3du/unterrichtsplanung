// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── ⌘Q, während die App den Schlüssel ableitet (Rest von G110-08, E2414) ─────────────────────────────────
// Bis 3.0.3 endete die App nach „Ändern“ und sofort ⌘Q, bevor die neue Passphrase galt (gemessen am 28.12.2026, 5 von 5).
// Seit 3.0.4 prallt ⌘Q ab, solange die Ableitung läuft und ihr Ergebnis gebraucht wird. Gewartet wird hier auf Beginn und
// Ende der Ableitung, nie auf eine Zeit.

@Suite("⌘Q, während die App den Schlüssel ableitet (G110-08, E2414)")
@MainActor
struct BeendenWaehrendSchluesselarbeitPruefungen {

    private let alt = "Ein Satz, den man behält"
    private let neu = "Ein anderer Satz, den man behält"

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "g110-08-ableitung-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func speicher(_ ablage: URL, verschluesselt: Bool) throws -> Planungsspeicher {
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = Planung.leer(titel: "Eigene Planung", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                                 basis: "", klassen: Standardkurse.aufbauen([("5a", "Biologie")]), fachfarben: [:])
        s.jetztSichern()
        if verschluesselt { _ = try s.pruefverschluesselung(alt) }
        return s
    }

    /// Eine Ablage nach dem Beenden, wie sie der nächste Start vorfindet.
    private func nachNeustart(_ ablage: URL, passphrase: String) async -> Planungsspeicher {
        let n = Planungsspeicher(ablage: Ablage(ordner: ablage))
        n.starten()
        await n.entsperren(passphrase: passphrase)
        return n
    }

    /// ⌘Q mitten in der Ableitung: abgeprallt, mit Ton, das Blatt steht, ein wartendes Skript erfährt den Grund.
    private func abprallen(_ s: Planungsspeicher, _ beendet: () -> Int) throws {
        try #require(s.schluesselarbeitLaeuft, "Vorbedingung: Die Ableitung läuft")
        var gruende: [String] = []
        s.beendenAbgelehnt = { gruende.append($0) }
        let toene = s.systemtoene
        let blatt = s.offenerDialog
        s.beenden()
        #expect(beendet() == 0 && !s.beendetGleich, "die App ist nicht auf dem Weg zum Ende")
        #expect(s.offenerDialog == blatt && blatt != nil, "das Blatt steht noch")
        #expect(s.systemtoene == toene + 1, "mit Ton — \(s.systemtoene - toene)")
        let grund = "Ein Blatt ließ sich nicht schließen; das Beenden wurde abgelehnt."
        #expect(gruende == [grund], "ein wartendes Skript erfährt den Grund — \(gruende)")
        #expect(s.beendengrundJetzt(wartete: false) == grund, "ein neues ebenso — \(s.beendengrundJetzt(wartete: false))")
        s.beendenAbgelehnt = nil
    }

    @Test("G110-08 (E2414): „Ändern“ und sofort ⌘Q: Es prallt mit Ton ab, danach gilt die neue Passphrase, und das nächste ⌘Q beendet")
    func passphraseAendern() async throws {
        let ablage = try ordner("aendern")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = try speicher(ablage, verschluesselt: true)
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        var beendet = 0
        s.appBeenden = { beendet += 1 }
        s.offenerDialog = .verschluesselung
        let arbeit = Task { @MainActor in try await s.passphraseAendernAsynchron(alt: alt, neu: neu) }
        try await folgeAufDemHauptakteur { try abprallen(s) { beendet } }
        let ergebnis = try await arbeit.value
        #expect(ergebnis?.ablage == .geschrieben, "die Änderung wird fertig")
        await uhr.vorruecken(um: .seconds(1))
        #expect(beendet == 0, "das abgeprallte Beenden kommt nicht nach")
        s.beenden()
        let zu = await uhr.vorruecken(bis: { beendet == 1 }, hoechstens: .seconds(2))
        #expect(zu && s.offenerDialog == nil, "das nächste ⌘Q beendet")
        #expect(await nachNeustart(ablage, passphrase: neu).planung?.titel == "Eigene Planung", "die neue Passphrase öffnet")
        #expect(await nachNeustart(ablage, passphrase: alt).planung == nil, "die bisherige öffnet nicht mehr")
    }

    @Test("G110-08 (E2414): ⌘Q beim Einrichten und beim Erneuern: Es prallt ab, der Wiederherstellungsschlüssel kommt, das nächste ⌘Q beendet, und eingeschaltet oder erneuert ist nichts",
          arguments: ["Einrichten", "Erneuern"])
    func einrichtenUndErneuern(was: String) async throws {
        let ablage = try ordner("vorbereiten")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = try speicher(ablage, verschluesselt: was == "Erneuern")
        let kennung = s.tresor?.kennung
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        var beendet = 0
        s.appBeenden = { beendet += 1 }
        s.offenerDialog = .verschluesselung
        let arbeit = Task { @MainActor in
            was == "Erneuern" ? try await s.schluesselErneuernVorbereitenAsynchron(alt: alt, neu: neu)
                              : try await s.verschluesselungVorbereitenAsynchron(passphrase: neu)
        }
        try await folgeAufDemHauptakteur { try abprallen(s) { beendet } }
        let blatt = try await arbeit.value
        #expect(blatt != nil && s.vorbereitung != nil, "\(was): der Wiederherstellungsschlüssel kommt")
        s.beenden()
        let zu = await uhr.vorruecken(bis: { beendet == 1 }, hoechstens: .seconds(2))
        #expect(zu, "\(was): das nächste ⌘Q beendet")
        #expect(s.tresor?.kennung == kennung, "\(was): eingeschaltet oder erneuert ist nichts")
        let n = await nachNeustart(ablage, passphrase: alt)
        #expect(n.planung?.titel == "Eigene Planung" && n.verschluesselungsstand == (was == "Erneuern" ? .an : .aus),
                "\(was): Der nächste Start findet den Stand von vorher")
    }

    @Test("G110-08 (E2414): Stimmt die bisherige Passphrase nicht, nennt das Blatt nach dem abgeprallten ⌘Q den Fehler, und das nächste ⌘Q beendet")
    func falschePassphrase() async throws {
        let ablage = try ordner("falsch")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = try speicher(ablage, verschluesselt: true)
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        var beendet = 0
        s.appBeenden = { beendet += 1 }
        s.offenerDialog = .verschluesselung
        let arbeit = Task { @MainActor in try await s.passphraseAendernAsynchron(alt: "nicht die richtige", neu: neu) }
        try await folgeAufDemHauptakteur { try abprallen(s) { beendet } }
        await #expect(throws: Tresorfehler.self, "der Fehler kommt am Blatt an") { try await arbeit.value }
        s.beenden()
        let zu = await uhr.vorruecken(bis: { beendet == 1 }, hoechstens: .seconds(2))
        #expect(zu, "das nächste ⌘Q beendet")
        #expect(await nachNeustart(ablage, passphrase: alt).planung != nil, "die bisherige Passphrase gilt weiter")
    }

    @Test("G110-08 (E2414): Nach „Abbrechen“ rechnet die Ableitung zu Ende, ⌘Q beendet trotzdem sofort und ohne Ton, und die bisherige Passphrase gilt weiter")
    func nachAbbrechen() async throws {
        let ablage = try ordner("abbrechen")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = try speicher(ablage, verschluesselt: true)
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        var beendet = 0
        s.appBeenden = { beendet += 1 }
        s.offenerDialog = .verschluesselung
        let toene = s.systemtoene
        let arbeit = Task { @MainActor in try await s.passphraseAendernAsynchron(alt: alt, neu: neu) }
        try await folgeAufDemHauptakteur {
            try #require(s.schluesselarbeitLaeuft, "Vorbedingung: Die Ableitung läuft")
            s.schluesselarbeitVerwerfen()
            #expect(s.schluesselarbeitLaeuft, "sie rechnet nach „Abbrechen“ noch zu Ende")
            s.beenden()
            #expect(s.offenerDialog == nil, "das Blatt geht zu")
        }
        let zu = await uhr.vorruecken(bis: { beendet == 1 }, hoechstens: .seconds(2))
        #expect(zu && s.systemtoene == toene, "beendet beim ersten Mal, ohne Ton")
        #expect(try await arbeit.value == nil, "das Ergebnis ist verworfen")
        #expect(await nachNeustart(ablage, passphrase: alt).planung != nil, "die bisherige Passphrase gilt weiter")
    }

    @Test("G110-08 (BY-R-01): Auch ein ⌘Q, das bei „Ändern“ oder „Weiter“ schon wartete, prallt ab: Die Ableitung beginnt noch im Klick",
          arguments: ["Ändern", "Einrichten", "Erneuern", "Ersteinrichtung"])
    func wartendesBeenden(was: String) async throws {
        let ablage = try ordner("wartend")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = try speicher(ablage, verschluesselt: was == "Ändern" || was == "Erneuern")
        if was == "Ersteinrichtung" { s.ersteinrichtungEinrichten() }
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        var beendet = 0
        s.appBeenden = { beendet += 1 }
        s.offenerDialog = was == "Ersteinrichtung" ? .ersteinrichtung : .verschluesselung
        // Wie im Blatt angestoßen. Dazwischen kommt nichts anderes an die Reihe, auch keine gewöhnliche `Task`.
        let arbeit = s.schluesselarbeitAnstossen {
            switch was {
            case "Ändern": _ = try? await s.passphraseAendernAsynchron(alt: alt, neu: neu)
            case "Einrichten": _ = try? await s.verschluesselungVorbereitenAsynchron(passphrase: neu)
            case "Erneuern": _ = try? await s.schluesselErneuernVorbereitenAsynchron(alt: alt, neu: neu)
            default: try? await s.ersteinrichtungWeiterAsynchron(passphrase: neu)
            }
        }
        try abprallen(s) { beendet }
        await arbeit.value
        s.beenden()
        let zu = await uhr.vorruecken(bis: { beendet == 1 }, hoechstens: .seconds(2))
        #expect(zu, "\(was): das nächste ⌘Q beendet")
        guard was == "Ändern" else { return }
        #expect(await nachNeustart(ablage, passphrase: neu).planung != nil, "die neue Passphrase öffnet")
    }

    @Test("G110-08 (BY-RR-01): Beide Blätter beginnen jede Ableitung über `schluesselarbeitAnstossen`, keine in einer gewöhnlichen `Task`")
    func aufrufstellen() throws {
        let ordner = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung/Oberflaeche/Dialoge", directoryHint: .isDirectory)
        var gefunden = 0
        for name in ["VerschluesselungDialog.swift", "ErsteinrichtungDialog.swift"] {
            let code = try String(contentsOf: ordner.appending(component: name), encoding: .utf8)
                .split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            for ruf in ["passphraseAendernAsynchron(", "schluesselErneuernVorbereitenAsynchron(",
                        "verschluesselungVorbereitenAsynchron(", "ersteinrichtungWeiterAsynchron("] {
                for stelle in code.ranges(of: ruf) {
                    gefunden += 1
                    // Was zuletzt davor beginnt, trägt den Aufruf.
                    let davor = code[..<stelle.lowerBound]
                    let anstoss = davor.ranges(of: "schluesselarbeitAnstossen {").last?.lowerBound ?? code.startIndex
                    let aufgabe = davor.ranges(of: "Task {").last?.lowerBound ?? code.startIndex
                    #expect(anstoss > aufgabe, "\(name): „\(ruf)…“ liefe erst nach einem wartenden ⌘Q an")
                }
            }
        }
        #expect(gefunden == 4, "vier Aufrufe — \(gefunden)")
    }

    @Test("G110-08 (BY-R-05): Auch in der Ersteinrichtung ohne Planung prallt ⌘Q ab, der Wiederherstellungsschlüssel kommt, und das nächste ⌘Q beendet")
    func ersteinrichtung() async throws {
        let ablage = try ordner("erst")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        var beendet = 0
        s.appBeenden = { beendet += 1 }
        s.ersteinrichtungEinrichten()
        s.offenerDialog = .ersteinrichtung
        let arbeit = Task { @MainActor in try await s.ersteinrichtungWeiterAsynchron(passphrase: neu) }
        try await folgeAufDemHauptakteur { try abprallen(s) { beendet } }
        try await arbeit.value
        var schluesselSteht = false
        if case .blatt = s.ersteinrichtungsschritt { schluesselSteht = true }
        #expect(schluesselSteht && s.offenerDialog == .ersteinrichtung, "das Blatt zeigt den Wiederherstellungsschlüssel")
        s.beenden()
        let zu = await uhr.vorruecken(bis: { beendet == 1 }, hoechstens: .seconds(2))
        #expect(zu && s.tresor == nil, "das nächste ⌘Q beendet, eingeschaltet ist nichts")
    }

    @Test("G110-08 (E2414): Beim Entsperren der eigenen Planung geht nichts verloren, ⌘Q beendet deshalb sofort und ohne Ton")
    func beimEntsperren() async throws {
        let ablage = try ordner("entsperren")
        defer { try? FileManager.default.removeItem(at: ablage) }
        _ = try speicher(ablage, verschluesselt: true)
        let n = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        n.takt = uhr
        defer { uhr.abraeumen() }
        n.starten()
        try #require(n.offenerDialog == .entsperren, "Vorbedingung: Die Ablage wartet auf das Entsperren")
        var beendet = 0
        n.appBeenden = { beendet += 1 }
        let toene = n.systemtoene
        let arbeit = Task { @MainActor in await n.entsperren(passphrase: alt) }
        try await folgeAufDemHauptakteur {
            try #require(n.entsperrungLaeuft, "Vorbedingung: Das Entsperren rechnet")
            n.beenden()
        }
        let zu = await uhr.vorruecken(bis: { beendet == 1 }, hoechstens: .seconds(2))
        #expect(zu && n.systemtoene == toene, "beendet beim ersten Mal, ohne Ton")
        await arbeit.value
        #expect(await nachNeustart(ablage, passphrase: alt).planung?.titel == "Eigene Planung")
    }
}
