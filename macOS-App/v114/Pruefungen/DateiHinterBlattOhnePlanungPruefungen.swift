// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Eine Datei öffnen, während ohne Planung ein Blatt steht (E2425) ───────────────────────────────────────
// Bis 3.0.4 lud die App ohne Planung hinter jedem Blatt, auch hinter der „Kurzanleitung“. Ihre Meldung, darunter die Warnung
// zu fehlenden Vorhaben, verfiel dahinter ungelesen (gemessen am 28.12.2026). Zum Öffnen fordern nur „Neue Planungsdatei“ und
// die Ersteinrichtung auf. Dort lädt sie weiter, auch wenn das Blatt gerade erst kommt.

@Suite("Ohne Planung hinter einem Blatt: abgewiesen wird außer unter „Neue Planungsdatei“ und in der Ersteinrichtung (E2425)")
@MainActor
struct DateiHinterBlattOhnePlanungPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "e2425-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    /// „Biologie 2026/27“ mit drei Vorhaben und einem, dessen Zeile es nicht gibt. Beim Lesen fällt es weg.
    private func dateiMitVerlust(_ quelle: URL) throws -> URL {
        var p = Planung.leer(titel: "Biologie 2026/27", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                             basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        p.eintraege = (0..<3).map {
            Vorhaben(id: "v\($0)", klasseId: p.klassen[0].id, woche: $0, titel: "Vorhaben \($0)", text: "", erledigt: false,
                     materialien: [], links: [])
        }
        var objekt = try #require(try JSONSerialization.jsonObject(with: try Planungsdatei.schreiben(p)) as? [String: Any])
        var eintraege = try #require(objekt["eintraege"] as? [Any])
        eintraege.append(["id": "e-fremd", "klasseId": "k-gibt-es-nicht", "woche": 1, "titel": "Ohne Zeile"])
        objekt["eintraege"] = eintraege
        let datei = quelle.appending(component: "Biologie 2026-27.json")
        try JSONSerialization.data(withJSONObject: objekt).write(to: datei)
        return datei
    }

    /// Eine App ohne Planung, ohne Blatt, an der gestellten Uhr.
    private func ohnePlanung(_ ablage: URL, _ uhr: Stelluhr) -> Planungsspeicher {
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.takt = uhr
        s.starten()
        s.offenerDialog = nil
        return s
    }

    /// Alle Blätter gehen zu, auch ein vorgemerktes.
    private func blaetterSchliessen(_ s: Planungsspeicher) {
        s.offenerDialog = nil
        if s.naechsterDialog != nil {
            s.naechstenDialogOeffnen()
            s.offenerDialog = nil
        }
    }

    private static let abgewiesen = "„Biologie 2026/27“ wurde nicht geöffnet, weil ein Blatt offen war. Bitte die Datei erneut öffnen."
    private static let geladen = "Planung „Biologie 2026/27“ geladen. Übergangen: 1 Vorhaben."

    @Test("E2425: Hinter der „Kurzanleitung“ und jedem anderen Blatt weist die App die Datei mit Ton ab und sagt es danach. Beim zweiten Öffnen lädt sie, und die Warnung ist zu lesen",
          arguments: ["Kurzanleitung", "Update", "Einstellungen", "Verschlüsselung", "Kurzanleitung, dann Ersteinrichtung"])
    func abweisen(_ lage: String) async throws {
        let ablage = try ordner("ablage"), quelle = try ordner("quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let uhr = Stelluhr()
        defer { uhr.abraeumen() }
        let s = ohnePlanung(ablage, uhr)
        switch lage {
        case "Update": s.offenerDialog = .update
        case "Einstellungen": s.offenerDialog = .einstellungen
        case "Verschlüsselung": s.offenerDialog = .verschluesselung
        default: s.offenerDialog = .hilfe
        }
        if lage == "Kurzanleitung, dann Ersteinrichtung" { s.dialogVormerken(.ersteinrichtung) }
        let blatt = s.offenerDialog, toene = s.systemtoene
        let datei = try dateiMitVerlust(quelle)

        s.importieren(von: datei)
        #expect(s.planung == nil, "\(lage): nichts geladen")
        #expect(s.offenerDialog == blatt, "\(lage): Das Blatt steht noch")
        #expect(s.systemtoene == toene + 1, "\(lage): ein Ton — \(s.systemtoene - toene)")
        #expect(s.meldungen.isEmpty, "\(lage): hinter dem Blatt noch kein Text — \(s.meldungen.map(\.text))")

        blaetterSchliessen(s)
        let gesagt = await uhr.vorruecken(bis: { s.meldungen.contains { $0.text == Self.abgewiesen } }, hoechstens: .seconds(1))
        #expect(gesagt, "\(lage): nach dem Blatt der Satz — \(s.meldungen.map(\.text))")
        #expect(s.planung == nil, "\(lage): weiter keine Planung")

        s.importieren(von: datei)
        #expect(s.planung?.eintraege.count == 3, "\(lage): Beim zweiten Öffnen ist sie da")
        #expect(s.meldungen.contains { $0.text.hasPrefix(Self.geladen) && $0.art == .warnung },
                "\(lage): mit der Warnung — \(s.meldungen.map(\.text))")
    }

    @Test("E2425: Unter „Neue Planungsdatei“, in der Ersteinrichtung, wenn eines der beiden gerade erst kommt, und ohne Blatt öffnet die App die Datei wie bisher",
          arguments: ["Neue Planungsdatei", "Ersteinrichtung, Frage 1", "Ersteinrichtung, Schritt 1", "Neue Planungsdatei folgt erst",
                      "Ersteinrichtung folgt erst", "kein Blatt"])
    func weiterOeffnen(_ lage: String) async throws {
        let ablage = try ordner("weiter"), quelle = try ordner("weiter-quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let uhr = Stelluhr()
        defer { uhr.abraeumen() }
        let s = ohnePlanung(ablage, uhr)
        s.ersteinrichtungsschritt = .verschluesselung
        switch lage {
        case "Neue Planungsdatei": s.offenerDialog = .neuePlanung
        case "Ersteinrichtung, Frage 1": s.offenerDialog = .ersteinrichtung
        case "Ersteinrichtung, Schritt 1":
            s.offenerDialog = .ersteinrichtung
            s.ersteinrichtungEinrichten()
        case "Neue Planungsdatei folgt erst": s.dialogVormerken(.neuePlanung)
        case "Ersteinrichtung folgt erst": s.dialogVormerken(.ersteinrichtung)
        default: break
        }
        let toene = s.systemtoene
        s.importieren(von: try dateiMitVerlust(quelle))
        #expect(s.planung?.eintraege.count == 3, "\(lage): geladen — \(s.meldungen.map(\.text))")
        #expect(s.systemtoene == toene, "\(lage): kein Ton")
        // Vor der Ersteinrichtung und unter ihr wartet die Meldung bis nach dem Blatt.
        if lage.hasPrefix("Ersteinrichtung") {
            #expect(!s.meldungen.contains { $0.text.hasPrefix(Self.geladen) }, "\(lage): Sie zeigt keine Meldungen")
        }
        blaetterSchliessen(s)
        let gesagt = await uhr.vorruecken(bis: { s.meldungen.contains { $0.text.hasPrefix(Self.geladen) && $0.art == .warnung } },
                                          hoechstens: .seconds(1))
        #expect(gesagt, "\(lage): die Warnung — \(s.meldungen.map(\.text))")
        #expect(!s.meldungen.contains { $0.text == Self.abgewiesen }, "\(lage): nirgends „nicht geöffnet“")
    }

    @Test("E2425: Eine verschlüsselte Datei öffnet ohne Planung nach dem Entsperren wie bisher, ohne Ton und ohne „nicht geöffnet“",
          arguments: ["Ablage unverschlüsselt", "Ablage verschlüsselt"], ["kein Blatt", "Neue Planungsdatei"])
    func nachDemEntsperren(_ sorte: String, _ lage: String) async throws {
        let ablage = try ordner("entsperren"), quelle = try ordner("entsperren-quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let uhr = Stelluhr()
        defer { uhr.abraeumen() }
        let s = ohnePlanung(ablage, uhr)
        var p = Planung.leer(titel: "Biologie 2026/27", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                             basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        if sorte == "Ablage verschlüsselt" {
            s.planung = p
            s.jetztSichern()
            _ = try s.pruefverschluesselung()
            s.planung = nil
        }
        p.eintraege = [Vorhaben(id: "v0", klasseId: p.klassen[0].id, woche: 2, titel: "Vorhaben 0", text: "", erledigt: false,
                                materialien: [], links: [])]
        let fremder = Tresor.neu()
        try fremder.passphraseSetzen("Ein Satz zu einer anderen Datei", runden: Tresor.rundenMindestens)
        let datei = quelle.appending(component: "Biologie 2026-27.json")
        try fremder.versiegeln(try Planungsdatei.schreiben(p), inhalt: .planung, ziel: .export).write(to: datei)
        if lage == "Neue Planungsdatei" { s.offenerDialog = .neuePlanung }

        let toene = s.systemtoene
        s.importieren(von: datei)
        s.naechstenDialogOeffnen()
        try #require(s.offenerDialog == .entsperren, "Vorbedingung: Das Blatt „Datei entsperren“ steht")
        await s.entsperren(passphrase: "Ein Satz zu einer anderen Datei")
        #expect(s.planung?.eintraege.map(\.id) == ["v0"], "\(sorte), \(lage): geladen — \(s.meldungen.map(\.text))")
        #expect(s.offenerDialog == nil && s.naechsterDialog == nil, "\(sorte), \(lage): kein Blatt steht oder folgt")
        #expect(s.systemtoene == toene, "\(sorte), \(lage): kein Ton")
        #expect(!s.meldungen.contains { $0.text.contains("nicht geöffnet") }, "\(sorte), \(lage): \(s.meldungen.map(\.text))")
    }
}
