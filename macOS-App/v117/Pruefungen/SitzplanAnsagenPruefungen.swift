// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── VoiceOver im Sitzplan: die Ansagen (seit 3.1.2, E2471) ────────────────
// Gezählt wird, was die Fläche und der Speicher ansagen wollen. Keine Prüfung wartet auf den `Ansager`.
@Suite("Sitzplan mit VoiceOver: Ansagen nach Pfeiltaste, Entfernen, ⌘Z und ⇧⌘Z (E2471)")
@MainActor
struct SitzplanAnsagenPruefungen {

    private final class Gesagt {
        var texte: [String] = []
        var kennungen: [UUID] = []
    }

    private func horchen() throws -> (h: Sitzplanhorcher, gesagt: Gesagt) {
        let h = try Sitzplanhorcher(), gesagt = Gesagt()
        h.ansicht.ansagen = { text, kennung in
            gesagt.texte.append(text)
            gesagt.kennungen.append(kennung)
        }
        return (h, gesagt)
    }

    // ── Pfeiltasten ───────────────────────────────────────────────────────

    @Test("E2471: Die Pfeiltaste sagt die neue Lage beim Loslassen, einmal; am Rand kommt derselbe Satz noch einmal")
    func pfeiltasteSagtDieLage() throws {
        let (h, gesagt) = try horchen()
        defer { h.schluss() }
        h.ansicht.auswahl = [h.plan.tische[1].id]
        h.leeren()
        try h.taste(Flaechentaste.rechts)
        #expect(gesagt.texte.isEmpty, "erst beim Loslassen")
        try h.taste(Flaechentaste.rechts, losgelassen: true)
        #expect(gesagt.texte == ["Ben, Reihe 1, Platz 3, 8 Punkt weiter rechts"])
        try h.taste(Flaechentaste.rechts, losgelassen: true)
        #expect(gesagt.texte.count == 1, "ein Loslassen ohne Druck sagt nichts")
        try h.taste(Flaechentaste.links)
        try h.taste(Flaechentaste.links, losgelassen: true)
        for _ in 0..<2 {  // tiefer als die erste Reihe steht kein Tisch
            try h.taste(Flaechentaste.runter)
            try h.taste(Flaechentaste.runter, losgelassen: true)
        }
        #expect(gesagt.texte.dropFirst() == ["Ben, Reihe 1, Platz 3", "Ben, Reihe 1, Platz 3", "Ben, Reihe 1, Platz 3"])
        #expect(Set(gesagt.kennungen).count == 1, "jede Lage unter derselben Kennung: Die neue ersetzt eine wartende")
        #expect(h.gemeldet.isEmpty, "Schieben ist kein Wechsel des Fokus")
    }

    @Test("E2471: Lange gehalten, auch mit ⇧: eine Ansage mit der letzten Lage",
          arguments: [(false, "Ben, Reihe 1, Platz 4"), (true, "Ben, Reihe 1, Platz 3, 9 Punkt weiter rechts")])
    func gehalten(umschalt: Bool, lage: String) throws {
        let (h, gesagt) = try horchen()
        defer { h.schluss() }
        let tasten: NSEvent.ModifierFlags = umschalt ? .shift : []
        h.ansicht.auswahl = [h.plan.tische[1].id]
        try h.taste(Flaechentaste.rechts, mit: tasten)
        for _ in 0..<8 { try h.taste(Flaechentaste.rechts, mit: tasten, gehalten: true) }
        #expect(gesagt.texte.isEmpty, "beim Halten nichts")
        try h.taste(Flaechentaste.rechts, losgelassen: true)  // ⇧ ist beim Loslassen womöglich schon oben
        #expect(gesagt.texte == [lage])
    }

    @Test("E2473: Auch der Lehrertisch sagt seine Lage")
    func lehrertischSagtDieLage() throws {
        let (h, gesagt) = try horchen()
        defer { h.schluss() }
        h.ansicht.auswahl = [Sitzplan.lehrertischKennung]
        try h.taste(Flaechentaste.rechts, mit: .shift)
        try h.taste(Flaechentaste.rechts, mit: .shift, losgelassen: true)
        #expect(gesagt.texte == ["Lehrertisch, vorn, Platz 1, 1 Punkt weiter rechts"])
    }

    @Test("E2473: Mehrere Tische: „3 Tische verschoben“ nur, wenn sich etwas bewegt hat, auch nach einem verlorenen Loslassen")
    func mehrereVerschoben() throws {
        let (h, gesagt) = try horchen()
        defer { h.schluss() }
        h.ansicht.auswahl = Set(h.plan.tische.map(\.id))
        try h.taste(Flaechentaste.runter)
        try h.taste(Flaechentaste.runter, losgelassen: true)
        #expect(gesagt.texte.isEmpty, "am Rand bewegt sich nichts")
        try h.taste(Flaechentaste.rechts)
        try h.taste(Flaechentaste.rechts, gehalten: true)
        try h.taste(Flaechentaste.rechts, losgelassen: true)
        #expect(gesagt.texte == ["3 Tische verschoben"])
        // Gehalten bis zum Rand: Der letzte Schritt bewegt nichts mehr, der Druck im Ganzen schon.
        try h.taste(Flaechentaste.links)
        for _ in 0..<60 { try h.taste(Flaechentaste.links, gehalten: true) }
        try h.taste(Flaechentaste.links, losgelassen: true)
        #expect(gesagt.texte.count == 2, "zählt der Stand beim Druck, nicht der vor dem letzten Schritt")
        // Das Fenster wechselt bei gehaltener Taste: Ihr Loslassen kommt nie an.
        try h.taste(Flaechentaste.rechts)
        try h.taste(Flaechentaste.runter)
        try h.taste(Flaechentaste.runter, losgelassen: true)
        #expect(gesagt.texte.count == 2, "der alte Druck zählt nicht mehr mit")
    }

    @Test("E2471: ⇥ während des Haltens und ein offenes Namensfeld: Das Loslassen sagt nichts")
    func gehaltenUndGewechselt() throws {
        let (h, gesagt) = try horchen()
        defer { h.schluss() }
        h.ansicht.auswahl = [h.plan.tische[0].id]
        try h.taste(Flaechentaste.rechts)
        try h.taste(Flaechentaste.rechts, losgelassen: true)
        try #require(gesagt.texte == ["Ada, Reihe 1, Platz 2, 8 Punkt weiter rechts"], "Vorbedingung: ohne Störung kommt die Lage")
        try h.taste(Flaechentaste.rechts)
        try h.taste(Flaechentaste.tab)
        try h.taste(Flaechentaste.rechts, losgelassen: true)
        #expect(gesagt.texte.count == 1, "die Lage gälte dem falschen Tisch — \(gesagt.texte)")
        try h.taste(Flaechentaste.rechts)
        h.ansicht.umbenennenBeginnen(h.plan.tische[1].id)
        try h.taste(Flaechentaste.rechts, losgelassen: true)
        #expect(gesagt.texte.count == 1, "das Namensfeld ist offen")
    }

    // ── Entfernen ─────────────────────────────────────────────────────────

    @Test("E2471: ⌫, ⌦, „Löschen“ und das Menü am Tisch sagen denselben Satz, einmal; der Fokus geht vorher auf die Fläche",
          arguments: ["⌫", "⌦", "Löschen", "Menü"])
    func entfernenWirdGesagt(_ weg: String) throws {
        let (h, gesagt) = try horchen()
        defer { h.schluss() }
        func entfernen(_ ids: Set<String>) throws {
            h.ansicht.auswahl = ids
            h.leeren()
            gesagt.texte = []
            switch weg {
            case "⌫": try h.taste(Flaechentaste.ruecktaste)
            case "⌦": try h.taste(Flaechentaste.entfernen)
            case "Löschen": h.ansicht.delete(nil)
            default:
                let menue = try #require(h.ansicht.menue(fuer: ids.first))
                let punkt = try #require(menue.items.last)
                NSApplication.shared.sendAction(try #require(punkt.action), to: punkt.target, from: punkt)
            }
        }
        try entfernen([h.plan.tische[1].id])
        #expect(gesagt.texte == ["Tisch Ben entfernt"])
        #expect(h.gemeldet.map(\.was) == [.focusedUIElementChanged, .uiElementDestroyed] && h.fokus == ["Fläche"])
        try entfernen([Sitzplan.lehrertischKennung])
        #expect(gesagt.texte == ["Lehrertisch entfernt"])
        try entfernen([h.plan.tische[0].id, h.plan.tische[2].id])
        #expect(gesagt.texte == ["2 Tische entfernt"] && h.ansicht.plan.tische.isEmpty)
        #expect(Set(gesagt.kennungen).count == 3, "keine ersetzt eine andere")
    }

    @Test("E2471: Ohne Auswahl sagt „Löschen“ nichts")
    func ohneAuswahlStill() throws {
        let (h, gesagt) = try horchen()
        defer { h.schluss() }
        h.ansicht.delete(nil)
        #expect(gesagt.texte.isEmpty && h.ansicht.plan == h.plan)
        h.ansicht.auswahl = [h.plan.tische[0].id]
        h.ansicht.delete(nil)
        #expect(gesagt.texte == ["Tisch Ada entfernt"], "mit Auswahl schon")
    }

    @Test("E2471: „Lehrertisch entfernen“ nennt nur ihn, auch wenn Tische mit ihm gewählt sind")
    func lehrertischAusDerMehrfachauswahl() throws {
        let (h, gesagt) = try horchen()
        defer { h.schluss() }
        h.ansicht.auswahl = [Sitzplan.lehrertischKennung, h.plan.tische[0].id, h.plan.tische[1].id]
        let punkt = try #require(h.ansicht.menue(fuer: Sitzplan.lehrertischKennung)?.items.last)
        NSApplication.shared.sendAction(try #require(punkt.action), to: punkt.target, from: punkt)
        #expect(gesagt.texte == ["Lehrertisch entfernt"] && h.ansicht.auswahl.count == 2)
    }

    // ── ⌘Z und ⇧⌘Z ────────────────────────────────────────────────────────

    @Test("E2471: ⌘Z und ⇧⌘Z sagen den Schritt im Wortlaut des Menüs; ohne Schritt, hinter einer Rückfrage und hinter einem Dialog nichts")
    func ruecknahmeWirdGesagt() throws {
        let s = try speicher()
        var gesagt: [String] = []
        s.sitzplanschrittAnsagen = { gesagt.append($0) }
        var entwurf = Sitzplan.anordnen(klasseId: "k-eins", namen: ["Ada", "Ben"])
        s.sitzplanblattUebernimmt { entwurf = $0 }
        defer { s.sitzplanblattGibtAb() }
        s.widerrufen()
        s.wiederholen()
        #expect(gesagt.isEmpty, "nichts zurückzunehmen")
        let vorher = entwurf, nachher = entwurf.ohne(entwurf.tische[1].id)
        s.sitzplanverlauf.anmelden(Schrittname.tischEntfernen, vorher: vorher, nachher: nachher)
        entwurf = nachher
        s.rueckfrageSichtbar = { true }
        s.widerrufen()
        s.rueckfrageSichtbar = { false }
        #expect(gesagt.isEmpty && entwurf == nachher, "hinter einer Rückfrage gilt ⌘Z nicht")
        let widerrufen = s.widerrufenTitel
        s.widerrufen()
        #expect(gesagt == ["Widerrufen: Tisch entfernen"] && gesagt == [widerrufen] && entwurf == vorher)
        Dialogort.blattbogenAuf()
        s.wiederholen()
        Dialogort.blattbogenZu()
        #expect(gesagt.count == 1 && entwurf == vorher, "hinter einem Dialog des Systems ruht der Verlauf")
        let wiederholen = s.wiederholenTitel
        s.wiederholen()
        #expect(gesagt.count == 2 && gesagt.last == "Wiederholen: Tisch entfernen" && gesagt.last == wiederholen && entwurf == nachher)
    }

    @Test("E2471: Außerhalb des Sitzplans bleibt ⌘Z still: am Hauptfenster und am Blatt „Lernende“")
    func andereVerlaeufeStill() throws {
        let s = try speicher()
        var gesagt: [String] = []
        s.sitzplanschrittAnsagen = { gesagt.append($0) }
        s.titelSetzen("Geändert")
        s.widerrufen()
        s.wiederholen()
        #expect(s.planung?.titel == "Geändert" && gesagt.isEmpty, "der Verlauf der Planung")
        var gesetzt = 0
        s.lernendenblattUebernimmt({ _ in gesetzt += 1 }, griff: Lernendenblattgriff(bogenOffen: { false }))
        let leer = Lernendenbestand.leer(planung: "p-1", schuljahr: "2026/27", jetzt: "2026-10-23T10:00:00Z")
        let danach = Lernendenbestand.leer(planung: "p-1", schuljahr: "2026/27", jetzt: "2026-10-23T10:05:00Z")
        s.lernendenverlauf.anmelden(Schrittname.lerngruppeAnlegen, vorher: leer, nachher: danach)
        s.widerrufen()
        s.wiederholen()
        s.lernendenblattGibtAb()
        #expect(gesetzt == 2 && gesagt.isEmpty, "der Verlauf des Blatts „Lernende“")
        // Derselbe Speicher sagt im Sitzplan an: Die Stille davor lag nicht an der Prüfung.
        let eins = Sitzplan.anordnen(klasseId: "k-eins", namen: ["Ada", "Ben"])
        s.sitzplanblattUebernimmt { _ in }
        defer { s.sitzplanblattGibtAb() }
        s.sitzplanverlauf.anmelden(Schrittname.tischEntfernen, vorher: eins, nachher: eins.ohne(eins.tische[0].id))
        s.widerrufen()
        #expect(gesagt == ["Widerrufen: Tisch entfernen"])
    }

    @Test("E2471: Im ganzen Editor: ⌫, ⌘Z und ⇧⌘Z sagen je einen Satz, und der Plan folgt")
    func ganzerEditor() throws {
        let e = try Sitzplaneditor()
        defer { e.schluss() }
        var gesagt: [String] = []
        e.flaeche.ansagen = { text, _ in gesagt.append(text) }
        e.speicher.sitzplanschrittAnsagen = { gesagt.append($0) }
        try e.taste(Flaechentaste.tab)
        try e.taste(Flaechentaste.rechts)
        try e.taste(Flaechentaste.rechts, losgelassen: true)
        #expect(gesagt == ["Ada, Reihe 1, Platz 2, 8 Punkt weiter rechts"] && e.gemeldet.isEmpty)
        try e.taste(Flaechentaste.ruecktaste)
        #expect(gesagt.last == "Tisch Ada entfernt" && e.flaeche.plan.tische.count == 2)
        e.speicher.widerrufen()
        e.anordnen()
        #expect(gesagt.last == "Widerrufen: Tisch entfernen" && e.flaeche.plan.tische.map(\.name) == ["Ada", "Ben", "Cleo"])
        e.speicher.wiederholen()
        e.anordnen()
        #expect(gesagt.last == "Wiederholen: Tisch entfernen" && e.flaeche.plan.tische.count == 2 && gesagt.count == 4, "\(gesagt)")
    }

    private func speicher() throws -> Planungsspeicher {
        Planungsspeicher(vorschau: Planung.leer(titel: "Ansage", start: try #require(Tag(iso: "2026-08-03")), wochen: 4, basis: "",
                                                klassen: [], fachfarben: [:]))
    }

    // ── Der Ansager ───────────────────────────────────────────────────────

    @Test("E2467: Ein Wechsel im Sitzplan zählt beim Ansager wie ein Fensterwechsel; danach wartet er die vorhandenen 0,8 Sekunden")
    func wechselZaehlt() throws {
        let ansager = Ansager()
        #expect(ansager.letzterWechsel == 0)
        ansager.fokusGewechselt()
        #expect(ansager.letzterWechsel > 0)
        #expect(Ansager.naechsterSchritt(appVorn: true, freieDialoge: 0, seitWechsel: 0, seitBeginn: 5) == .warten)
        #expect(Ansager.naechsterSchritt(appVorn: true, freieDialoge: 0, seitWechsel: Ansager.ruhe, seitBeginn: 5) == .sprechen)
        // An der Fläche: ⇥ zählt, auch das Menü, das nach dem Entfernen mehrerer Tische schließt; Schieben zählt nicht.
        let (h, _) = try horchen()
        defer { h.schluss() }
        var stand = Ansager.gemeinsam.letzterWechsel
        func gezaehlt() -> Bool {
            defer { stand = Ansager.gemeinsam.letzterWechsel }
            return Ansager.gemeinsam.letzterWechsel > stand
        }
        try h.taste(Flaechentaste.tab)
        #expect(gezaehlt(), "⇥")
        try h.taste(Flaechentaste.rechts)
        try h.taste(Flaechentaste.rechts, losgelassen: true)
        #expect(!gezaehlt(), "Schieben")
        h.ansicht.auswahl = [h.plan.tische[0].id, h.plan.tische[1].id]
        #expect(gezaehlt(), "von einem Tisch auf zwei")
        let punkt = try #require(h.ansicht.menue(fuer: h.plan.tische[0].id)?.items.last)
        NSApplication.shared.sendAction(try #require(punkt.action), to: punkt.target, from: punkt)
        #expect(gezaehlt() && h.fokus.count == 2, "das Menü, ohne eigene Mitteilung — \(h.fokus)")
        // Die Tastatur kommt zurück, von einem Knopf oder aus dem Namensfeld (CC-R-04).
        h.fenster.makeFirstResponder(nil)
        #expect(!gezaehlt())
        h.fenster.makeFirstResponder(h.ansicht)
        #expect(gezaehlt(), "die Fläche bekommt die Tastatur")
    }

    @Test("E2476: Im Sitzplan zählt jeder Schritt für sich, in der Folge, in der er geschah; eine neue Lage ersetzt die wartende; Meldungen der App sammeln sich wie bisher")
    func jederSchrittFuerSich() {
        func schritt(_ id: UUID, _ text: String) -> Ansageeintrag { Ansageeintrag(id: id, warnung: false, text: text, einzeln: true) }
        func meldung(_ id: UUID, _ text: String) -> Ansageeintrag { Ansageeintrag(id: id, warnung: false, text: text) }
        let ort = UUID(), a = UUID(), b = UUID()
        let wartend = [schritt(ort, "Ben, Reihe 1, Platz 3"), meldung(a, "Ein Hinweis")]
        #expect(Ansager.gesammelt(wartend, [schritt(ort, "Ben, Reihe 1, Platz 4")]) == [wartend[1], schritt(ort, "Ben, Reihe 1, Platz 4")],
                "die neue Lage, hinter dem, was vorher geschah")
        let zurueck = "Widerrufen: Tische verschieben", vor = "Wiederholen: Tische verschieben"
        let folge = [schritt(UUID(), zurueck), schritt(UUID(), vor), schritt(UUID(), zurueck)]
        #expect(folge.reduce([]) { Ansager.gesammelt($0, [$1]) } == folge, "⌘Z, ⇧⌘Z, ⌘Z: drei Sätze, zuletzt „Widerrufen“ (CC-R-01)")
        #expect(Ansager.gesammelt([schritt(a, "Ben"), schritt(ort, "Ada")], [schritt(ort, "Ben")]) == [schritt(a, "Ben"), schritt(ort, "Ben")],
                "ersetzt wird nach der Kennung, nicht nach dem Text (CC-R-08)")
        #expect(Ansager.gesammelt(wartend, [meldung(b, "Ein Hinweis")]) == [wartend[0], meldung(b, "Ein Hinweis")], "eine Meldung der App")
    }

    @Test("E2476: Mit den Vorgaben der App: Drei Lagen kurz nacheinander warten als eine, zweimal ⌘Z als zwei Sätze")
    func vorgabenDerApp() throws {
        // Der Ansager legt sofort ab und entscheidet danach in einer eigenen Aufgabe. Ohne `await` liegt beides getrennt: Was
        // hier abgelegt ist, steht noch da.
        let h = try Sitzplanhorcher()
        defer { h.schluss() }
        let plan = Sitzplan.anordnen(klasseId: "k-eins", namen: ["Vorgabeprobe"])
        h.ansicht.plan = plan
        h.ansicht.auswahl = [plan.tische[0].id]
        for _ in 0..<3 {
            try h.taste(Flaechentaste.rechts)
            try h.taste(Flaechentaste.rechts, losgelassen: true)
        }
        #expect(Ansager.gemeinsam.ausstehend.map(\.text).filter { $0.hasPrefix("Vorgabeprobe, ") }
                == ["Vorgabeprobe, Reihe 1, Platz 2, 24 Punkt weiter rechts"])

        func wartend() -> Int { Ansager.gemeinsam.ausstehend.filter { $0.text == "Widerrufen: Tisch entfernen" }.count }
        let s = try speicher(), davor = wartend(), wechsel = Ansager.gemeinsam.letzterWechsel
        s.sitzplanblattUebernimmt { _ in }
        defer { s.sitzplanblattGibtAb() }
        for _ in 0..<2 { s.sitzplanverlauf.anmelden(Schrittname.tischEntfernen, vorher: plan, nachher: plan.ohne(plan.tische[0].id)) }
        s.widerrufen()
        s.widerrufen()
        #expect(wartend() == davor + 2, "zweimal rasch ⌘Z: zwei Sätze, auch mit demselben Wortlaut (CC-R-01)")
        #expect(Ansager.gemeinsam.letzterWechsel > wechsel, "der Schritt zählt vorweg als Wechsel")
    }
}
