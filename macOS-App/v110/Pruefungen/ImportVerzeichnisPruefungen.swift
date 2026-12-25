// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

// BL9 (E1391): Der Import „Je Klasse“ baut das Namensverzeichnis einmal je Import statt je Gruppe — bei 200 Gruppen und
// 2 000 Personen kostete das Neubauen 1,1 s je Vorschau (Debug-Bau, gemessen 27.11.2026). Das Ergebnis bleibt gleich; die
// Stelle, an der ein gemeinsames Verzeichnis brechen könnte, ist die Folge über die Gruppen.

@Suite("BL9 (E1391): Import „Je Klasse“ — ein Namensverzeichnis über alle Gruppen, Ergebnis wie zuvor")
struct ImportVerzeichnisPruefungen {

    @Test("Wer in einer Klasse neu angelegt wird, ist in der nächsten Klasse dieselbe Person (E288) — das Verzeichnis folgt über die Gruppen")
    func ueberGruppenNachgefuehrt() throws {
        let s = "2026-10-04T08:00:00.000Z"
        let bestand = Lernendenbestand(planung: "2026-08-01T08:00:00.000Z", schuljahr: "2026/27", erstellt: s,
                                       geaendert: s, lernende: [], lerngruppen: [], anliegen: [],
                                       rueckmeldungen: [], erfassung: [], beurteilung: [])
        let zeilen = [ImportPruefungen.zeile("Max", "Muster", klasse: "7a"),
                      ImportPruefungen.zeile("Max", "Muster", klasse: "7b")]
        let lesung = try ImportPruefungen.lesung(ImportPruefungen.datei(zeilen))
        let (neu, bilanz) = bestand.mitImport(lesung, ziel: .jeKlasse, jetzt: ImportPruefungen.jetzt)
        #expect(neu.lernende.count == 1, "eine Person, nicht zwei")
        #expect(bilanz.neu.count == 1 && bilanz.zugeordnet.count == 1)
        let max = try #require(neu.lernende.first).id
        #expect(neu.lerngruppen.count == 2 && neu.lerngruppen.allSatisfy { $0.mitglieder == [max] })
    }

    @Test("Wer in einer Klasse zurückgeholt wird (E299), ist in der nächsten Klasse dieselbe, wieder aktive Person (E288) — das Verzeichnis zeigt auf den jeweils aktuellen Stand, nicht auf einen Abzug (Z-BL9-02)")
    func zurueckgeholtUndZugeordnet() throws {
        let s = "2026-10-04T08:00:00.000Z"
        func klasse(_ id: String, _ name: String, _ mitglieder: [String]) -> Lerngruppe {
            Lerngruppe(id: id, name: name, art: .klasse, mitglieder: mitglieder, zeilen: [], skalen: [:],
                       halbjahreswechsel: "", geaendert: s, archiviert: "")
        }
        // Pia steht archiviert in 7a; 7b kennt sie nicht.
        let bestand = Lernendenbestand(planung: "2026-08-01T08:00:00.000Z", schuljahr: "2026/27", erstellt: s,
                                       geaendert: s,
                                       lernende: [Lernender(id: "l-1", vorname: "Pia", nachname: "Pohl", angelegt: s,
                                                            geaendert: s, archiviert: s)],
                                       lerngruppen: [klasse("k-a", "7a", ["l-1"]), klasse("k-b", "7b", [])], anliegen: [],
                                       rueckmeldungen: [], erfassung: [], beurteilung: [])
        let zeilen = [ImportPruefungen.zeile("Pia", "Pohl", klasse: "7a"),
                      ImportPruefungen.zeile("Pia", "Pohl", klasse: "7b")]
        let lesung = try ImportPruefungen.lesung(ImportPruefungen.datei(zeilen))
        let (neu, bilanz) = bestand.mitImport(lesung, ziel: .jeKlasse, jetzt: ImportPruefungen.jetzt)
        #expect(bilanz.zurueckgeholt.map(\.klasse) == ["7a"], "in 7a zurückgeholt")
        #expect(bilanz.zugeordnet.map(\.klasse) == ["7b"], "in 7b dieselbe Person zugeordnet, nicht neu angelegt")
        #expect(bilanz.neu.isEmpty && neu.lernende.count == 1)
        #expect(neu.lernende.first?.archiviert.isEmpty == true)
        #expect(neu.lerngruppen.map(\.mitglieder) == [["l-1"], ["l-1"]])
    }
}
