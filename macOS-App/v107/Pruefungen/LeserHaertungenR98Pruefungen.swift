// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

// ── Leser nach der externen Review vom 25.11.2026 (v99, BK4b) ─────────────────────────
// F-14: `statusGeaendert` wurde ungeprüft übernommen, beliebig lang und in beliebiger Form. Wortgleich mit dem Fall
// „F-14: statusGeaendert nur als Zeitstempel der App“ in leser_pruefen.py.

@Suite("Review 25.11.2026: statusGeaendert nur als Zeitstempel (F-14)")
struct LeserHaertungenR98Pruefungen {

    @Test("F-14: statusGeaendert gilt nur in der Form eines Zeitstempels der App; sonst leer, als bereinigter Text gezählt")
    func statusGeaendertNurZeitstempel() throws {
        let stempel = ["2026-11-25T10:00:00.000Z", "gestern", "\u{FF12}\u{FF10}\u{FF12}\u{FF16}-11-25T10:00:00.000Z",
                       "2026-11-25T10:00:00.000Z\n", "", "2026-11-25T10:00:00Z"]
        let eintraege: [[String: Any]] = stempel.enumerated().map { nummer, wert in
            ["id": "e\(nummer + 1)", "klasseId": "k1", "woche": 0, "titel": "E", "statusGeaendert": wert]
        }
        let objekt: [String: Any] = [
            "typ": "unterrichtsplanung", "version": 2, "start": "2026-08-10", "wochen": 4,
            "klassen": [["id": "k1", "name": "5a"]], "eintraege": eintraege,
        ]
        let (planung, bilanz) = try Planungsdatei.lesenMitBilanz(try JSONSerialization.data(withJSONObject: objekt))
        #expect(planung.eintraege.map(\.statusGeaendert) == ["2026-11-25T10:00:00.000Z", "", "", "", "", ""])
        #expect(bilanz.bereinigteTexte == 4 && bilanz.gekuerzteTexte == 0, "vier verworfene Stempel, gezählt")
        // Was die App schreibt, liest sie wieder gleich: Ein gültiger Stempel bleibt in der Rundreise.
        let (wieder, wiederBilanz) = try Planungsdatei.lesenMitBilanz(try Planungsdatei.schreiben(planung))
        #expect(wieder.eintraege.map(\.statusGeaendert) == planung.eintraege.map(\.statusGeaendert))
        #expect(wiederBilanz.istLeer, "der Leser findet nichts zu tun")
    }

    @Test("F-14: Der Materialpfad wird nur gekappt, nicht bereinigt — er muss die Datei treffen (Vorlage vor BK6 Punkt 8 a)")
    func materialpfadNurGekappt() throws {
        let objekt: [String: Any] = [
            "typ": "unterrichtsplanung", "version": 2, "start": "2026-08-10", "wochen": 4,
            "klassen": [["id": "k1", "name": "5a"]],
            "eintraege": [["id": "e1", "klasseId": "k1", "woche": 0, "titel": "E",
                           "materialien": [["titel": "A", "pfad": "/Users/a/b\u{7}c.pdf"],
                                           ["titel": "B", "pfad": "/" + String(repeating: "p", count: 1_300)]]]],
        ]
        let (planung, bilanz) = try Planungsdatei.lesenMitBilanz(try JSONSerialization.data(withJSONObject: objekt))
        let pfade = try #require(planung.eintraege.first).materialien.map(\.pfad)
        #expect(pfade.first == "/Users/a/b\u{7}c.pdf", "nicht bereinigt")
        #expect(pfade.last?.count == Planungsdatei.maxPfadlaenge)
        #expect(bilanz.gekuerzteTexte == 1 && bilanz.bereinigteTexte == 0 && bilanz.materialien == 0)
    }
}
