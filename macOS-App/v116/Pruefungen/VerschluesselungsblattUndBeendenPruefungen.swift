// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── ⌘Q, während das Blatt „Verschlüsselung“ steht oder kommt (Rest von G110-08, E2424) ────────────────────
// Das Blatt merkt sich, was nach dem Einrichten folgen soll, etwa die Sicherungskopie. „Abbrechen“ löscht diesen Vermerk, ⌘Q
// ließ ihn bis 3.0.4 stehen. Blieb die App danach offen, ging die Kopie an, sobald die Verschlüsselung später eingeschaltet
// wurde (gemessen am 28.12.2026).

@Suite("⌘Q bei offenem Blatt „Verschlüsselung“: Bleibt die App offen, ist nichts mehr vorgemerkt (G110-08, E2424)")
@MainActor
struct VerschluesselungsblattUndBeendenPruefungen {

    private let erste = "Ein Satz, den man behält"
    private let zweite = "Ein anderer Satz, den man behält"

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "g110-08-blatt-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func schreibrecht(_ ordner: URL, _ an: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: an ? 0o700 : 0o500], ofItemAtPath: ordner.path)
    }

    private func inhalt(_ ordner: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: ordner.path)
    }

    private func speicher(_ ablage: URL, _ uhr: Stelluhr) throws -> Planungsspeicher {
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.takt = uhr
        s.rueckfrageSichtbar = { [weak s] in s?.rueckfrage != nil }
        s.fensterFuerFrage = { {} }
        s.planung = Planung.leer(titel: "Eigene Planung", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                                 basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        s.jetztSichern()
        return s
    }

    /// ⌘Q, die Sicherung scheitert, „Abbrechen“ in der Frage. Danach lässt sich wieder sichern.
    private func beendenAbbrechen(_ s: Planungsspeicher, _ ablage: URL, _ uhr: Stelluhr) async throws {
        var beendet = 0
        s.appBeenden = { beendet += 1 }
        try schreibrecht(ablage, false)
        s.titelSetzen("Noch nicht gesichert")
        s.beenden()
        try #require(s.rueckfrage?.bestaetigung == "Trotzdem beenden", "Vorbedingung: die Frage nach dem Verlust")
        s.rueckfrageBeantworten(false)
        await uhr.vorruecken(um: .seconds(1))
        #expect(beendet == 0 && s.offenerDialog == nil && s.naechsterDialog == nil && s.rueckfrage == nil,
                "„Abbrechen“: Die App bleibt, kein Blatt steht oder folgt")
        try schreibrecht(ablage, true)
        s.jetztSichern()
        #expect(!s.verlustDroht, Comment(rawValue: s.sicherung.stillgrund))
    }

    @Test("G110-08 (E2424): ⌘Q abgebrochen, die Verschlüsselung später über das Menü eingeschaltet: Die Sicherungskopie bleibt aus, bis der Schalter sie einschaltet",
          arguments: ["Schritt 2 steht", "das Blatt folgt erst", "über den Schalter in den Einstellungen"])
    func sicherungskopieBleibtAus(_ lage: String) async throws {
        let ablage = try ordner("kopie"), ziel = try ordner("kopie-ziel")
        defer {
            try? schreibrecht(ablage, true)
            for o in [ablage, ziel] { try? FileManager.default.removeItem(at: o) }
        }
        let uhr = Stelluhr()
        defer { uhr.abraeumen() }
        let s = try speicher(ablage, uhr)
        if lage != "Schritt 2 steht" { s.offenerDialog = .einstellungen }
        if lage == "über den Schalter in den Einstellungen" {
            // Der Ordner steht schon, nur der Schalter wird betätigt. Das Blatt folgt auf die „Einstellungen“ (BZ-R-03).
            s.autoexportOrdner = ziel.path
            s.autoexportUmschalten(true)
        } else {
            s.autoexportZielOhneTresor(ziel.path)
        }
        if lage == "Schritt 2 steht" { _ = try s.verschluesselungVorbereiten(passphrase: erste) }
        try #require(s.nachEinrichtung != nil && (s.offenerDialog ?? s.naechsterDialog) == .verschluesselung,
                     "Vorbedingung: Das Blatt steht oder folgt, danach soll die Sicherungskopie angehen")

        try await beendenAbbrechen(s, ablage, uhr)
        #expect(s.nachEinrichtung == nil && s.vorbereitung == nil, "\(lage): Mit dem Blatt endet, was danach folgen sollte")

        s.dialogOeffnen(.verschluesselung)
        _ = try s.verschluesselungVorbereiten(passphrase: zweite)
        #expect(s.verschluesselungEinschalten().offenes.isEmpty, "\(lage): eingeschaltet")
        s.offenerDialog = nil
        #expect(!s.autoexportAktiv, "\(lage): Die Sicherungskopie ist aus")
        let liegt = try inhalt(ziel)
        #expect(liegt.isEmpty, "\(lage): Im Ordner liegt nichts — \(liegt)")
        #expect(s.autoexportOrdner == ziel.path, "\(lage): Der Ordner bleibt eingetragen")
        s.autoexportUmschalten(true)
        #expect(s.autoexportAktiv, "\(lage): Der Schalter schaltet sie ein")
        s.jetztSichern()

        let n = Planungsspeicher(ablage: Ablage(ordner: ablage))
        n.starten()
        await n.entsperren(passphrase: zweite)
        #expect(n.planung?.titel == "Noch nicht gesichert", "\(lage): Nach dem Neustart öffnet die spätere Passphrase")
    }

    @Test("G110-08 (E2424): ⌘Q abgebrochen und gleich noch einmal über die „Einstellungen“: Nach dem Einrichten geht die Sicherungskopie an wie immer")
    func gleichNochEinmal() async throws {
        let ablage = try ordner("nochmal"), ziel = try ordner("nochmal-ziel")
        defer {
            try? schreibrecht(ablage, true)
            for o in [ablage, ziel] { try? FileManager.default.removeItem(at: o) }
        }
        let uhr = Stelluhr()
        defer { uhr.abraeumen() }
        let s = try speicher(ablage, uhr)
        s.autoexportZielOhneTresor(ziel.path)
        try await beendenAbbrechen(s, ablage, uhr)
        s.autoexportUmschalten(true)
        try #require(s.offenerDialog == .verschluesselung, "Vorbedingung: Der Schalter öffnet wieder das Blatt")
        _ = try s.verschluesselungVorbereiten(passphrase: zweite)
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)
        #expect(s.autoexportAktiv, "die Sicherungskopie ist an")
        let liegt = try inhalt(ziel)
        #expect(!liegt.isEmpty, "im Ordner liegt sie")
    }

    @Test("G110-08 (E2424): ⌘Q beim Erneuern des Schlüssels abgebrochen: Der neue ist verworfen, der bisherige gilt, ein neuer Anlauf gelingt")
    func erneuernAbgebrochen() async throws {
        let ablage = try ordner("erneuern")
        defer {
            try? schreibrecht(ablage, true)
            try? FileManager.default.removeItem(at: ablage)
        }
        let uhr = Stelluhr()
        defer { uhr.abraeumen() }
        let s = try speicher(ablage, uhr)
        _ = try s.pruefverschluesselung(erste)
        let kennung = try #require(s.tresor?.kennung)
        s.dialogOeffnen(.verschluesselung)
        _ = try s.schluesselErneuernVorbereiten(alt: erste, neu: zweite)
        try #require(s.vorbereitung != nil, "Vorbedingung: Schritt 2, der neue Schlüssel liegt bereit")

        try await beendenAbbrechen(s, ablage, uhr)
        #expect(s.vorbereitung == nil, "der neue Schlüssel ist verworfen")
        #expect(s.verschluesselt && s.tresor?.kennung == kennung, "der bisherige gilt")
        let n = Planungsspeicher(ablage: Ablage(ordner: ablage))
        n.starten()
        await n.entsperren(passphrase: erste)
        #expect(n.planung?.titel == "Noch nicht gesichert", "die bisherige Passphrase öffnet")

        s.dialogOeffnen(.verschluesselung)
        _ = try s.schluesselErneuernVorbereiten(alt: erste, neu: zweite)
        #expect(s.verschluesselungEinschalten().offenes.isEmpty, "ein neuer Anlauf gelingt")
        s.jetztSichern()
        let m = Planungsspeicher(ablage: Ablage(ordner: ablage))
        m.starten()
        await m.entsperren(passphrase: zweite)
        #expect(m.planung?.titel == "Noch nicht gesichert", "dann öffnet die neue")
    }
}
