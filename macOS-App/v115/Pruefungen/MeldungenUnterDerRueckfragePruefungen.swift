// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

// ── Meldungen unter einer Rückfrage an der Hauptfläche (RS-D7, E1888) ────────────────────────────────────────────
// Bis 2.9.7 lief die Frist einer Meldung auch unter einer Rückfrage ab: Nach einer Übernahme stand die Rückfrage zu
// den Rettungskopien, und wer sie länger las, sah die Meldungen der Übernahme nie (Z-BN2-02, E1578). Seit 2.9.8 bleibt
// eine Meldung stehen, deren Frist unter einer Rückfrage an der Hauptfläche abläuft; ihre Frist beginnt nach der Antwort
// neu. Sie wird nicht neu gemeldet: Sie behält ihren Platz in der Folge und ihre Kennung — was die Antwort meldet,
// steht danach und ist die jüngste Meldung (der Zug dazu in 2.9.6 scheiterte daran, Z-BN2M-01). In einem Blatt und
// unter einer Rückfrage an einem Blatt bleibt alles, wie es war. Alle Prüfungen laufen an der stellbaren Uhr.

@Suite("Meldungen unter einer Rückfrage an der Hauptfläche: Die Frist beginnt nach der Antwort neu (RS-D7, E1888)")
@MainActor
struct MeldungenUnterDerRueckfragePruefungen {
    private func speicher(_ name: String) throws -> (Planungsspeicher, ordner: URL, uhr: Stelluhr) {
        let ordner = URL.temporaryDirectory
            .appending(component: "rs-d7-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let s = Planungsspeicher(ablage: Ablage(ordner: ordner))
        let uhr = Stelluhr()
        s.takt = uhr
        return (s, ordner, uhr)
    }

    private func texte(_ s: Planungsspeicher) -> [String] { s.meldungen.map(\.text) }

    /// Was der Fuß eines Blatts mit eigener Zeile zeigte: nur die jüngste Meldung, sofern sie keiner neueren gewichen ist.
    private func imFuss(_ s: Planungsspeicher) -> [String] {
        Meldungskapseln.gezeigt(s.meldungen, nurJuengste: true, verdraengt: s.gewicheneMeldungen).map(\.text)
    }

    @Test("RS-D7: Hinweis und Warnung bleiben unter einer Rückfrage an der Hauptfläche stehen; nach der Antwort läuft ihre Frist neu, und sie behalten Folge und Kennung")
    func rsD7FristNachDerAntwort() async throws {
        let (s, ordner, uhr) = try speicher("frist")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Hinweis A")
        s.melden("Warnung B", .warnung)
        let kennungen = s.meldungen.map(\.id)
        s.fragen("Frage?", bestaetigung: "Ja") {}
        try #require(s.rueckfrage != nil, "die Rückfrage steht")
        await uhr.vorruecken(um: .seconds(30))
        #expect(texte(s) == ["Hinweis A", "Warnung B"], "unter der Rückfrage bleibt beides stehen: \(texte(s))")
        s.rueckfrageBeantworten(false)
        #expect(s.meldungen.map(\.id) == kennungen, "nicht neu gemeldet: dieselben Kennungen in derselben Folge")
        await uhr.vorruecken(um: .milliseconds(2700))
        #expect(texte(s) == ["Hinweis A", "Warnung B"], "die Frist beginnt mit der Antwort neu: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(200))
        #expect(texte(s) == ["Warnung B"], "der Hinweis verfällt 2,8 s nach der Antwort: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(2200))
        #expect(texte(s) == ["Warnung B"], "die Warnung steht 5,2 s: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(200))
        #expect(s.meldungen.isEmpty, "danach ist auch sie fort: \(texte(s))")
        let wieder = await uhr.vorruecken(bis: { !s.meldungen.isEmpty }, hoechstens: .seconds(30))
        #expect(!wieder, "nichts kommt wieder: \(texte(s))")
    }

    @Test("RS-D7: Was die Antwort meldet, steht nach den gehaltenen Meldungen und ist die jüngste — im Fuß eines Blatts stünde das Ergebnis der Antwort (Z-BN2M-01)")
    func rsD7AntwortMeldetDanach() async throws {
        let (s, ordner, uhr) = try speicher("antwort")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Hinweis A")
        s.fragen("Frage?", bestaetigung: "Ja") { [weak s] in s?.melden("Ergebnis der Antwort", .warnung) }
        try #require(s.rueckfrage != nil, "die Rückfrage steht")
        await uhr.vorruecken(um: .seconds(10))
        #expect(texte(s) == ["Hinweis A"], "unter der Rückfrage: \(texte(s))")
        s.rueckfrageBeantworten(true)
        #expect(texte(s) == ["Hinweis A", "Ergebnis der Antwort"], "die Folge an der Hauptfläche: \(texte(s))")
        #expect(imFuss(s) == ["Ergebnis der Antwort"], "im Fuß: \(imFuss(s))")
        await uhr.vorruecken(um: .milliseconds(2900))
        #expect(texte(s) == ["Ergebnis der Antwort"], "der Hinweis verfällt nach seiner neuen Frist: \(texte(s))")
        #expect(imFuss(s) == ["Ergebnis der Antwort"], "im Fuß weiter das Ergebnis: \(imFuss(s))")
    }

    @Test("RS-D7: Stellt die Antwort die nächste Rückfrage an der Hauptfläche, bleibt die Meldung bis nach der letzten Antwort stehen")
    func rsD7ZweiRueckfragen() async throws {
        let (s, ordner, uhr) = try speicher("zwei")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Hinweis A")
        s.fragen("Erste?", bestaetigung: "Ja") { [weak s] in s?.fragen("Zweite?", bestaetigung: "Ja") {} }
        await uhr.vorruecken(um: .seconds(10))
        s.rueckfrageBeantworten(true)
        let zweite = await uhr.vorruecken(bis: { s.rueckfrage?.text == "Zweite?" }, hoechstens: .seconds(1))
        try #require(zweite, "die zweite Rückfrage steht")
        await uhr.vorruecken(um: .seconds(30))
        #expect(texte(s) == ["Hinweis A"], "unter der zweiten Rückfrage: \(texte(s))")
        s.rueckfrageBeantworten(false)
        await uhr.vorruecken(um: .milliseconds(2700))
        #expect(texte(s) == ["Hinweis A"], "die Frist beginnt mit der letzten Antwort: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(200))
        #expect(s.meldungen.isEmpty, "danach verfällt sie: \(texte(s))")
    }

    @Test("RS-D7: Öffnet sich über der Rückfrage ein Blatt, läuft die Frist einer gehaltenen Meldung neu — keine Meldung bleibt für immer stehen")
    func rsD7BlattUeberDerRueckfrage() async throws {
        let (s, ordner, uhr) = try speicher("blatt-darueber")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Hinweis A")
        s.fragen("Frage?", bestaetigung: "Ja") {}
        try #require(s.rueckfrage != nil, "die Rückfrage steht")
        await uhr.vorruecken(um: .seconds(10))
        #expect(texte(s) == ["Hinweis A"], "unter der Rückfrage: \(texte(s))")
        s.offenerDialog = .einstellungen
        await uhr.vorruecken(um: .milliseconds(2700))
        #expect(texte(s) == ["Hinweis A"], "die Frist läuft seit dem Blatt neu: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(200))
        #expect(s.meldungen.isEmpty, "und endet wie jede: \(texte(s))")
    }

    // ── Nach dem Zug-Review (Z-BP3D7-03, E1918): die Wege, auf denen eine Rückfrage sonst endet ──────────────────

    @Test("RS-D7: Antwort bei hängendem Alert — die Handlung läuft erst nach dem Schließen und meldet hinter der gehaltenen Meldung; deren Frist von 2,8 s läuft seit der Antwort, nach beiden Seiten gemessen (Z-BP3D7-03, Z-BP3A-07)")
    func rsD7HaengenderAlert() async throws {
        let (s, ordner, uhr) = try speicher("alert")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Hinweis A")
        s.fragen("Frage?", bestaetigung: "Ja", nachDemSchliessen: true) { [weak s] in s?.melden("Ergebnis der Antwort", .warnung) }
        try #require(s.rueckfrage != nil, "die Rückfrage steht")
        await uhr.vorruecken(um: .seconds(10))
        let antwort = uhr.jetzt
        antwortenBeiHaengendemAlert(s)
        #expect(texte(s) == ["Hinweis A"], "im Klick meldet die Handlung noch nicht: \(texte(s))")
        let gemeldet = await uhr.vorruecken(bis: { s.meldungen.count == 2 }, hoechstens: .seconds(1))
        #expect(gemeldet && texte(s) == ["Hinweis A", "Ergebnis der Antwort"], "nach dem Schließen, dahinter: \(texte(s))")
        #expect(imFuss(s) == ["Ergebnis der Antwort"], "im Fuß: \(imFuss(s))")
        // Z-BP3A-07: die Frist von 2,8 s nach beiden Seiten, gemessen ab der Antwort — nicht ab dem Schließen des Alerts.
        await uhr.vorruecken(um: .milliseconds(2700) - (uhr.jetzt - antwort))
        #expect(texte(s) == ["Hinweis A", "Ergebnis der Antwort"], "2,7 s nach der Antwort steht der Hinweis noch: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(200))
        #expect(texte(s) == ["Ergebnis der Antwort"], "2,9 s nach der Antwort ist er fort: \(texte(s))")
    }

    @Test("RS-D7: Auch der dritte Knopf und eine Rückfrage, die ohne Antwort endet, lassen die Frist neu laufen (Z-BP3D7-03)",
          arguments: ["dritterKnopf", "ohneAntwort"])
    func rsD7AndereEnden(_ ende: String) async throws {
        let (s, ordner, uhr) = try speicher("ende-\(ende)")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Hinweis A")
        s.fragen("Frage?", bestaetigung: "Ja", weitere: "Anders", beiWeitere: {}) {}
        try #require(s.rueckfrage != nil, "die Rückfrage steht")
        await uhr.vorruecken(um: .seconds(10))
        #expect(texte(s) == ["Hinweis A"], "unter der Rückfrage: \(texte(s))")
        if ende == "dritterKnopf" { s.rueckfrageWeitere() } else { s.rueckfrage = nil }
        await uhr.vorruecken(um: .milliseconds(2700))
        #expect(texte(s) == ["Hinweis A"], "die Frist läuft seit dem Ende der Rückfrage neu: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(200))
        #expect(s.meldungen.isEmpty, "und endet wie jede: \(texte(s))")
    }

    @Test("RS-D7: Öffnet sich über der Rückfrage ein Vorhaben-Blatt, läuft die Frist einer gehaltenen Meldung neu (Z-BP3D7-03)")
    func rsD7VorhabenBlattUeberDerRueckfrage() async throws {
        let (s, ordner, uhr) = try speicher("vorhaben-darueber")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Hinweis A")
        s.fragen("Frage?", bestaetigung: "Ja") {}
        try #require(s.rueckfrage != nil, "die Rückfrage steht")
        await uhr.vorruecken(um: .seconds(10))
        s.vorhabenDialog = VorhabenEntwurf(klasseId: "k1", woche: 1)
        await uhr.vorruecken(um: .milliseconds(2700))
        #expect(texte(s) == ["Hinweis A"], "die Frist läuft seit dem Blatt neu: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(200))
        #expect(s.meldungen.isEmpty, "und endet wie jede: \(texte(s))")
    }

    @Test("RS-D7: Öffnet sich nach einer Antwort, die nichts meldet, ein Blatt mit eigener Zeile, stünde in seinem Fuß die jüngste gehaltene Meldung für den Rest ihrer neuen Frist (Z-BP3D7-01)")
    func rsD7FussNachAntwortOhneMeldung() async throws {
        let (s, ordner, uhr) = try speicher("fuss")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Warnung A", .warnung)
        s.melden("Hinweis B")
        s.fragen("Frage?", bestaetigung: "Ja") {}
        await uhr.vorruecken(um: .seconds(10))
        s.rueckfrageBeantworten(false)
        s.offenerDialog = .klassen
        #expect(imFuss(s) == ["Hinweis B"], "die jüngste, keiner neueren gewichen: \(imFuss(s))")
        await uhr.vorruecken(um: .milliseconds(2900))
        #expect(imFuss(s).isEmpty && texte(s) == ["Warnung A"], "die ältere ist gewichen und kommt im Fuß nicht wieder: \(imFuss(s)), \(texte(s))")
    }

    @Test("RS-D7, Kontrolle: Ohne Rückfrage verfällt ein Hinweis nach 2,8 s und eine Warnung nach 5,2 s, nicht früher")
    func rsD7OhneRueckfrage() async throws {
        let (s, ordner, uhr) = try speicher("ohne")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Hinweis A")
        s.melden("Warnung B", .warnung)
        await uhr.vorruecken(um: .milliseconds(2700))
        #expect(texte(s) == ["Hinweis A", "Warnung B"], "vor der Frist: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(200))
        #expect(texte(s) == ["Warnung B"], "nach 2,9 s: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(2200))
        #expect(texte(s) == ["Warnung B"], "nach 5,1 s, vor der Frist der Warnung: \(texte(s))")
        await uhr.vorruecken(um: .milliseconds(200))
        #expect(s.meldungen.isEmpty, "nach 5,3 s: \(texte(s))")
    }

    @Test("RS-D7, Kontrolle: Unter einer Rückfrage an einem Blatt verfällt eine Meldung wie bisher und kommt nach der Antwort nicht wieder — der Fuß bleibt, wie er ist")
    func rsD7ImBlattWieBisher() async throws {
        let (s, ordner, uhr) = try speicher("blatt")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.offenerDialog = .klassen
        s.melden("Hinweis A")
        s.fragen("Frage am Blatt?", bestaetigung: "Ja", ort: .klassen) {}
        try #require(s.rueckfrage?.ort == .klassen, "die Rückfrage steht am Blatt")
        await uhr.vorruecken(um: .milliseconds(2900))
        #expect(s.meldungen.isEmpty, "verfallen unter der Rückfrage: \(texte(s))")
        s.rueckfrageBeantworten(false)
        let wieder = await uhr.vorruecken(bis: { !s.meldungen.isEmpty }, hoechstens: .seconds(30))
        #expect(!wieder, "nichts kommt wieder: \(texte(s))")
    }

    @Test("RS-D7, Kontrolle: Eine Rückfrage, die nur verdeckt wartet, hält keine Meldung (Z-BN2M-02)")
    func rsD7VerdeckteFrageHaeltNicht() async throws {
        let (s, ordner, uhr) = try speicher("verdeckt")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.offenerDialog = .klassen
        s.farbwahlFuer = Farbwahlziel(klasseId: nil, fach: "Biologie")
        s.fragen("Frage am Blatt?", bestaetigung: "Ja", ort: .klassen) {}
        try #require(s.rueckfrage == nil && s.wartendeRueckfragen.count == 1, "die Rückfrage wartet verdeckt")
        s.melden("Hinweis A")
        await uhr.vorruecken(um: .milliseconds(2900))
        #expect(s.meldungen.isEmpty, "verfallen wie ohne Rückfrage: \(texte(s))")
    }

    @Test("RS-D7, Kontrolle: Eine von Hand geschlossene Meldung bleibt unter der Rückfrage und nach der Antwort fort")
    func rsD7VonHandGeschlossen() async throws {
        let (s, ordner, uhr) = try speicher("hand")
        defer { uhr.abraeumen(); try? FileManager.default.removeItem(at: ordner) }
        s.melden("Hinweis A")
        s.melden("Hinweis B")
        let erste = s.meldungen.first
        let meldung = try #require(erste)
        s.fragen("Frage?", bestaetigung: "Ja") {}
        try #require(s.rueckfrage != nil, "die Rückfrage steht")
        await uhr.vorruecken(um: .seconds(10))
        s.meldungSchliessen(meldung.id)
        #expect(!texte(s).contains("Hinweis A"), "geschlossen: \(texte(s))")
        s.rueckfrageBeantworten(false)
        await uhr.vorruecken(um: .seconds(30))
        #expect(s.meldungen.isEmpty, "nichts kommt wieder, und nichts bleibt stehen: \(texte(s))")
    }
}
