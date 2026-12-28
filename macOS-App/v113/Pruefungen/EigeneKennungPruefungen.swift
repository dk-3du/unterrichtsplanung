// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Jedes neue Vorhaben hat eine eigene Kennung (G110-20, E2413) ─────────────────────────────────────────
// Bei der Übernahme entstehen Hunderte Kennungen in derselben Millisekunde, dann trennt sie nur der Zufallsanteil. Bis 3.0.3
// traf es etwa eine von 300 Übernahmen mit 600 Vorhaben (gemessen am 28.12.2026). Wer eines der beiden verschob oder löschte,
// verlor das andere. Hier gibt die Prüfung die Kennungen vor, darunter absichtlich doppelte.

@Suite("Jedes übernommene und kopierte Vorhaben hat eine eigene Kennung (G110-20)")
@MainActor
struct EigeneKennungPruefungen {

    /// Gibt die genannten Kennungen der Reihe nach aus, danach lauter verschiedene.
    private final class Vorgabe {
        private var folge: ArraySlice<String>
        private(set) var vergeben = 0
        init(_ folge: [String]) { self.folge = folge[...] }
        func naechste(_ vorsatz: String) -> String {
            vergeben += 1
            return folge.popFirst() ?? "\(vorsatz)-danach-\(vergeben)"
        }
    }

    private func vorhaben(_ id: String, _ klasse: String, woche: Int, _ titel: String) -> Vorhaben {
        Vorhaben(id: id, klasseId: klasse, woche: woche, titel: titel, text: "Text zu \(titel)", erledigt: false,
                 materialien: [], links: [])
    }

    private func planung(start: String = "2026-08-03") throws -> Planung {
        Planung.leer(titel: "Altes Jahr", start: try #require(Tag(iso: start)), wochen: 40, basis: "",
                     klassen: Standardkurse.aufbauen([("5a", "Biologie"), ("7c", "Mathematik"), ("8c", "Mathematik")]),
                     fachfarben: [:], ersterSchultag: Tag(iso: start))
    }

    /// Sechs Vorhaben in drei Klassen, übernommen in das nächste Schuljahr.
    private func uebernahme(_ vorgabe: Vorgabe) throws -> (alt: Planung, neu: Planung) {
        var alt = try planung()
        let k = alt.klassen.map(\.id)
        alt.eintraege = [
            vorhaben("v1", k[0], woche: 2, "Weimarer Republik"), vorhaben("v2", k[0], woche: 2, "Mikroskop"),
            vorhaben("v3", k[1], woche: 5, "Klassenarbeit"), vorhaben("v4", k[1], woche: 9, "Brüche"),
            vorhaben("v5", k[2], woche: 9, "Terme"), vorhaben("v6", k[2], woche: 20, "Dreiecke"),
        ]
        let (neu, bilanz) = Planung.mitUebernahme(
            titel: "Neues Jahr", start: try #require(Tag(iso: "2027-08-02")), wochen: 40, basis: "", klassen: [],
            fachfarben: [:], ersterSchultag: Tag(iso: "2027-08-02"), von: alt,
            uebernahme: alt.klassen.map { Planung.Uebernahmewunsch(klasse: $0, mitVorhaben: true) },
            quelle: vorgabe.naechste)
        try #require(bilanz.vorhaben == 6 && bilanz.uebergangen == 0, "Vorbedingung: alle sechs kommen an")
        return (alt, neu)
    }

    @Test("G110-20 (E2413): Liefert der Zufall bei der Übernahme dreimal dieselbe Kennung, hat trotzdem jedes Vorhaben eine eigene. Zahl, Reihenfolge, Woche und Inhalt bleiben")
    func uebernahmeMitDoppelten() throws {
        let vorgabe = Vorgabe(["e-1", "e-1", "e-1", "e-2", "e-2", "e-3"])
        let (alt, neu) = try uebernahme(vorgabe)
        #expect(Set(neu.eintraege.map(\.id)).count == 6, "eigene Kennungen — \(neu.eintraege.map(\.id))")
        #expect(neu.eintraege.map(\.titel) == alt.eintraege.map(\.titel), "dieselbe Reihenfolge")
        #expect(neu.eintraege.map(\.woche) == alt.eintraege.map(\.woche), "dieselbe Schulwoche")
        #expect(neu.eintraege.map(\.text) == alt.eintraege.map(\.text), "derselbe Inhalt")
        let namen = { (p: Planung, v: Vorhaben) in p.klasse(v.klasseId)?.name }
        #expect(neu.eintraege.map { namen(neu, $0) } == alt.eintraege.map { namen(alt, $0) }, "dieselbe Klasse")
    }

    @Test("G110-20: Nach der Übernahme bleibt beim Verschieben und beim Löschen eines Vorhabens jedes andere stehen")
    func verschiebenUndLoeschen() throws {
        let (_, neu) = try uebernahme(Vorgabe(["e-1", "e-2", "e-1"]))
        let s = Planungsspeicher(vorschau: neu)
        func stand() -> [String: Int] {
            Dictionary((s.planung?.eintraege ?? []).map { ($0.titel, $0.woche) }, uniquingKeysWith: { erste, _ in erste })
        }
        var soll = stand()
        try #require(soll.count == 6, "Vorbedingung: sechs Vorhaben")
        let arbeit = try #require(s.planung?.eintraege.first { $0.titel == "Klassenarbeit" })
        s.versetzen([arbeit], nach: Zellenort(klasse: arbeit.klasseId, woche: arbeit.woche + 1), verschieben: true)
        soll["Klassenarbeit"] = arbeit.woche + 1
        #expect(stand() == soll, "verschoben ist nur die „Klassenarbeit“")
        s.vorhabenLoeschen(arbeit.id, ort: .hauptansicht)
        s.rueckfrageBeantworten(true)
        soll["Klassenarbeit"] = nil
        #expect(stand() == soll, "gelöscht ist nur die „Klassenarbeit“")
    }

    @Test("BY-R-06: Liefert der Zufall für die Zeilen einer neuen Planung dieselbe Kennung, hat trotzdem jede eine eigene, auch die Sonderzeilen")
    func neueZeilen() {
        let vorgabe = Vorgabe(["k-1", "k-1", "k-1", "k-2", "k-2", "k-3", "k-1", "k-4"])
        let zeilen = Standardkurse.aufbauen([("5a", "Biologie"), ("8c", "Chemie")], sonderzeilen: [.klassenleitung, .weiteres],
                                            quelle: vorgabe.naechste)
        #expect(zeilen.map(\.id) == ["k-1", "k-2", "k-3", "k-4"], "\(zeilen.map(\.id))")
        #expect(zeilen.map(\.name) == ["5a", "8c", Zeilenart.klassenleitung.titel, Zeilenart.weiteres.titel], "die Reihenfolge bleibt")
        #expect(zeilen.map(\.art) == [.unterricht, .unterricht, .klassenleitung, .weiteres])
    }

    @Test("G110-20: Eine Kopie in eine Zelle bekommt eine eigene Kennung, auch wenn der Zufall die des Originals liefert")
    func kopieInEineZelle() throws {
        var p = try planung()
        let k = p.klassen.map(\.id)
        p.eintraege = [vorhaben("a", k[0], woche: 1, "Weimarer Republik"), vorhaben("b", k[0], woche: 1, "Mikroskop")]
        let s = Planungsspeicher(vorschau: p)
        s.kennungsquelle = Vorgabe(["a", "b", "e-1", "e-1", "a", "e-2"]).naechste
        s.auswahl = ["a", "b"]
        s.kopieren()
        s.anwaehlen(zelle: Zellenort(klasse: k[1], woche: 4))
        s.einfuegen()
        let danach = try #require(s.planung?.eintraege)
        #expect(danach.map(\.id).sorted() == ["a", "b", "e-1", "e-2"], "vier eigene Kennungen — \(danach.map(\.id))")
        #expect(danach.filter { $0.woche == 1 && $0.klasseId == k[0] } == p.eintraege, "die Originale bleiben, wie sie waren")
        #expect(danach.filter { $0.woche == 4 && $0.klasseId == k[1] }.map(\.titel) == ["Weimarer Republik", "Mikroskop"])
        #expect(s.auswahl == ["e-1", "e-2"], "angewählt sind die Kopien")
    }

    @Test("G110-20: Kopien über mehrere Zellen bekommen eigene Kennungen, die Anordnung bleibt")
    func kopieUeberMehrereZellen() throws {
        var p = try planung()
        let k = p.klassen.map(\.id)
        p.eintraege = [vorhaben("a", k[0], woche: 1, "Weimarer Republik"), vorhaben("b", k[1], woche: 3, "Klassenarbeit")]
        let s = Planungsspeicher(vorschau: p)
        s.kennungsquelle = Vorgabe(["b", "e-1", "a", "e-1", "e-2"]).naechste
        s.auswahl = ["a", "b"]
        s.kopieren()
        s.anwaehlen(zelle: Zellenort(klasse: k[1], woche: 10))
        s.einfuegen()
        let danach = try #require(s.planung?.eintraege)
        #expect(danach.map(\.id).sorted() == ["a", "b", "e-1", "e-2"], "vier eigene Kennungen — \(danach.map(\.id))")
        #expect(danach.filter { ["a", "b"].contains($0.id) && $0.woche < 10 } == p.eintraege, "die Originale bleiben, wie sie waren")
        let kopien = danach.filter { $0.woche >= 10 }
        #expect(kopien.map(\.titel) == ["Weimarer Republik", "Klassenarbeit"])
        #expect(kopien.map(\.woche) == [10, 12] && kopien.map(\.klasseId) == [k[1], k[2]], "dieselbe Anordnung zueinander")
        #expect(s.auswahl == ["e-1", "e-2"], "angewählt sind die Kopien")
    }
}
