// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Höchstens 20 000 Vorhaben, auch beim Einfügen (Rest von G110-20, E2426) ───────────────────────────────
// Bis 3.0.4 galt die Höchstzahl nur beim Lesen. Wer alle 1120 Vorhaben eines Schuljahrs kopierte und 17 Mal einfügte, hatte
// 20 160, und beim nächsten Start fehlten 160 (gemessen am 28.12.2026). Seit 3.0.5 fügt die App dann nichts ein.

@Suite("Einfügen über die Höchstzahl der Vorhaben: Nichts wird eingefügt, und die App sagt es (G110-20, E2426)")
@MainActor
struct HoechstzahlBeimEinfuegenPruefungen {

    private static let satz = "Mehr als 20\u{00A0}000 Vorhaben je Planung sind nicht vorgesehen. Es wurde nichts eingefügt."

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "g110-20-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func vorhaben(_ id: String, _ zeile: String, _ woche: Int) -> Vorhaben {
        Vorhaben(id: id, klasseId: zeile, woche: woche, titel: "Vorhaben \(id)", text: "", erledigt: false, materialien: [], links: [])
    }

    private func planung(zeilen: Int, wochen: Int) throws -> Planung {
        Planung.leer(titel: "Schuljahr 2026/27", start: try #require(Tag(iso: "2026-08-03")), wochen: wochen, basis: "",
                     klassen: Standardkurse.aufbauen((1...zeilen).map { ("K\($0)", "Fach") }), fachfarben: [:])
    }

    /// Was der nächste Start in dieser Ablage findet.
    private func nachNeustart(_ ablage: URL) -> (kennungen: Set<String>, meldungen: [String]) {
        let n = Planungsspeicher(ablage: Ablage(ordner: ablage))
        n.starten()
        return (Set(n.planung?.eintraege.map(\.id) ?? []), n.meldungen.map(\.text))
    }

    @Test("G110-20 (E2426): 1120 Vorhaben alle kopiert und immer wieder eingefügt: Beim 17. Mal bleibt es bei 19 040. Die App sagt es, ⌘Z nimmt das 16. Einfügen zurück, und nach dem Neustart fehlt nichts")
    func immerWieder() throws {
        let ablage = try ordner("immer-wieder")
        defer { try? FileManager.default.removeItem(at: ablage) }
        var p = try planung(zeilen: 28, wochen: 40)
        p.eintraege = p.klassen.enumerated().flatMap { k, zeile in (0..<40).map { vorhaben("o-\(k)-\($0)", zeile.id, $0) } }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = p
        s.jetztSichern()
        s.allesAnwaehlen()
        s.kopieren()
        for _ in 1...16 { s.einfuegen() }
        try #require(s.planung?.eintraege.count == 19_040, "Vorbedingung: 17 × 1120 — \(s.planung?.eintraege.count ?? 0)")
        let davor = s.planung, auswahl = s.auswahl

        s.einfuegen()
        #expect(s.planung?.eintraege.count == 19_040, "nichts eingefügt — \(s.planung?.eintraege.count ?? 0)")
        // Erst vergleichen, dann melden: Sonst schriebe eine rote Prüfung alle Vorhaben ins Protokoll.
        let unveraendert = s.planung == davor && s.auswahl == auswahl
        #expect(unveraendert, "Planung und Auswahl bleiben, wie sie waren")
        #expect(s.meldungen.last?.text == Self.satz && s.meldungen.last?.art == .warnung, "\(s.meldungen.last?.text ?? "keine Meldung")")
        s.jetztSichern()
        let danach = nachNeustart(ablage)
        let da = Set(s.planung?.eintraege.map(\.id) ?? [])
        let fehlen = da.subtracting(danach.kennungen).count
        #expect(fehlen == 0 && danach.kennungen.count == da.count, "nach dem Neustart fehlen \(fehlen)")
        #expect(!danach.meldungen.contains { $0.contains("Übergangen") }, "\(danach.meldungen)")
        s.widerrufen()
        #expect(s.planung?.eintraege.count == 17_920, "⌘Z nimmt das 16. Einfügen zurück — \(s.planung?.eintraege.count ?? 0)")
    }

    @Test("G110-20 (E2426): Fünf Vorhaben aus einer Zelle, knapp unter der Höchstzahl in dieselbe Zelle eingefügt: Nichts wird eingefügt, und nach dem Neustart ist jedes eigene da")
    func gruppeAusEinerZelle() throws {
        let ablage = try ordner("eine-zelle")
        defer { try? FileManager.default.removeItem(at: ablage) }
        var p = try planung(zeilen: 2, wochen: 10)
        let (oben, unten) = (p.klassen[0].id, p.klassen[1].id)
        p.eintraege = (0..<5).map { vorhaben("gruppe-\($0)", oben, 1) }
            + (0..<(Planungsdatei.maxVorhaben - 7)).map { vorhaben("eigen-\($0)", unten, $0 % 10) }
        let eigene = Set(p.eintraege.map(\.id))
        let zahl = eigene.count
        try #require(zahl == 19_998, "Vorbedingung: knapp unter der Höchstzahl")
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = p
        s.auswahl = Set((0..<5).map { "gruppe-\($0)" })
        s.kopieren()
        s.einfuegen()
        #expect(s.planung?.eintraege.count == 19_998, "nichts eingefügt — \(s.planung?.eintraege.count ?? 0)")
        #expect(s.meldungen.last?.text == Self.satz, "\(s.meldungen.last?.text ?? "keine Meldung")")
        s.jetztSichern()
        let fehlen = eigene.subtracting(nachNeustart(ablage).kennungen)
        #expect(fehlen.isEmpty, "nach dem Neustart fehlen eigene Vorhaben — \(fehlen.sorted())")
    }

    @Test("G110-20 (E2426): Genau 20 000 lassen sich einfügen, eines mehr nicht. Eine Kopie eines Termins legt dann auch keinen Termin an, und Verschieben geht weiter")
    func genauAnDerGrenze() async throws {
        let ablage = try ordner("grenze")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = try planung(zeilen: 2, wochen: 10)
        s.jetztSichern()
        _ = try s.pruefverschluesselung()
        let zeile = try #require(s.planung?.klassen.first?.id), andere = try #require(s.planung?.klassen.last?.id)

        // Ein Termin für eine Person, mit Vorhaben in der ersten Zeile.
        let a = try #require(s.lernendenEntwurfBeginnen())
        let (b, gruppe) = try #require(a.mitNeuerGruppe(name: "K1", art: .klasse, jetzt: a.erstellt))
        let c = b.mitPersonen(Namenszeilen.lesen("Muster, Anna").namen, inGruppe: gruppe, jetzt: a.erstellt).bestand
            .mitBindung(gruppe, an: Zeilenbindung(planung: a.planung, klasseId: zeile), jetzt: a.erstellt)
        let anna = try #require(c.lernende.first).id
        let (d, termin) = try #require(c.mitNeuemAnliegen(.termin, titel: "Elterngespräch", lerngruppe: "", betroffene: [anna],
                                                          datum: "2026-08-20", frist: "", uhrzeit: "07:45", jetzt: a.erstellt))
        #expect(s.lernendenUebernehmen(d.mitTerminwunsch(termin, zeile: zeile)) == nil)
        let original = try #require(s.planung?.eintraege.first { $0.termin == termin })
        func termine() -> Int { s.lernende.bestand?.anliegen.filter { $0.art == .termin }.count ?? 0 }
        try #require(termine() == 1, "Vorbedingung: ein Termin")

        s.aendern(Schrittname.vorhabenEinsetzen) { p in
            p.eintraege += (p.eintraege.count..<(Planungsdatei.maxVorhaben - 1)).map { vorhaben("fuellung-\($0)", andere, 9) }
        }
        try #require(s.planung?.eintraege.count == 19_999, "Vorbedingung: eines fehlt noch")
        s.auswahl = [original.id]
        s.kopieren()
        s.anwaehlen(zelle: Zellenort(klasse: zeile, woche: 4))
        s.einfuegen()
        #expect(s.planung?.eintraege.count == 20_000 && termine() == 2, "Das 20 000. geht, mit eigenem Termin")

        s.anwaehlen(zelle: Zellenort(klasse: zeile, woche: 5))
        let davor = s.planung
        s.einfuegen()
        let unveraendert = s.planung == davor
        #expect(s.planung?.eintraege.count == 20_000 && unveraendert, "das nächste nicht — \(s.planung?.eintraege.count ?? 0)")
        let vorgemerkt = s.terminablage.values.filter(\.neu).count
        #expect(termine() == 2 && vorgemerkt == 0, "auch kein weiterer Termin — \(termine()), vorgemerkt \(vorgemerkt)")
        #expect(s.meldungen.last?.text == Self.satz, "\(s.meldungen.last?.text ?? "keine Meldung")")

        s.versetzen([original], nach: Zellenort(klasse: zeile, woche: 6), verschieben: true)
        #expect(s.planung?.eintraege.first { $0.id == original.id }?.woche == 6 && s.planung?.eintraege.count == 20_000, "Verschieben geht")
        // Über zwei Zellen nimmt es den anderen Weg.
        let zweite = try #require(s.planung?.eintraege.first { $0.id == "fuellung-500" })
        let erste = try #require(s.planung?.eintraege.first { $0.id == original.id })
        s.versetzen([erste, zweite], nach: Zellenort(klasse: zeile, woche: 5), verschieben: true)
        #expect(s.planung?.eintraege.first { $0.id == original.id }?.woche == 5
                && s.planung?.eintraege.first { $0.id == "fuellung-500" }?.woche == 8 && s.planung?.eintraege.count == 20_000,
                "auch über mehrere Zellen")
    }
}
