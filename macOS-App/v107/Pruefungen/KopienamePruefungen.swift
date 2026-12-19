// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Wiederholbarer Zufall (LCG) — dieselben Fälle in jedem Lauf.
private struct Wuerfel {
    var zustand: UInt64
    mutating func naechste(_ n: Int) -> Int {
        zustand = zustand &* 6364136223846793005 &+ 1442695040888963407
        return Int((zustand >> 33) % UInt64(n))
    }
}

/// Titel um die Grenze, an der das Kappen den Namen der Kopie ändern kann: ein
/// Anfang aus Zeichen, die der Dateiname verwirft, knapp unter oder über
/// `maxNamenslaenge`, dann ein kurzes Ende mit Buchstaben. Liegt das Ende hinter
/// der Grenze, trägt der abgelegte Titel keinen Buchstaben mehr, die Eingabe schon.
private func erzeugterTitel(_ w: inout Wuerfel) -> String {
    let verworfen = ["!", "?", ".", " ", "\u{1F600}"]
    let ende = ["A", "b", "!", " "]
    let anfang = (0..<(Planungsdatei.maxNamenslaenge - 8 + w.naechste(16)))
        .map { _ in verworfen[w.naechste(verworfen.count)] }.joined()
    return anfang + (0..<w.naechste(8)).map { _ in ende[w.naechste(ende.count)] }.joined()
}

/// Die Warnung vor dem gleichen Namen der Sicherungskopie gilt dem Titel, den
/// die neue Planung trägt (E214, R74-01, v75). Bis 1.9.3 verglichen Dialog und
/// Speicher den eingegebenen Titel; die Kopie trägt den abgelegten — und das
/// Kappen auf `maxNamenslaenge` kann ihren Namen ändern: Bei einem Titel aus
/// 500 Satzzeichen und einem Buchstaben blieb die Kopie „Unterrichtsplanung.json“,
/// gewarnt wurde nicht.
@Suite("Sicherungskopie: Die Warnung gilt dem Namen, den die Kopie tragen wird")
@MainActor
struct KopienamePruefungen {

    /// `autoexportAktiv` schreibt in die Einstellungen — nur mit eigenem Ablageort.
    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func speicher(titel: String) throws -> (Planungsspeicher, URL) {
        let ziel = URL.temporaryDirectory
            .appending(component: "kopiename-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        let planung = Planung.leer(titel: titel, start: try #require(Tag(iso: "2026-08-10")), wochen: 6,
                                   basis: "", klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                                   fachfarben: [:])
        let s = Planungsspeicher(vorschau: planung)
        s.autoexportOrdner = ziel.path
        s.autoexportAktiv = true
        return (s, ziel)
    }

    private func anlegen(_ s: Planungsspeicher, _ titel: String) throws {
        s.neuePlanung(titel: titel, start: try #require(Tag(iso: "2027-08-09")), wochen: 4, basis: "",
                      klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                      ersterSchultag: nil, uebernahme: [], ohneMitglieder: [])
    }

    private func warnt(_ s: Planungsspeicher) -> Bool {
        s.meldungen.contains { $0.text.contains("Sicherungskopie heißt weiterhin") }
    }

    @Test("Das Beispiel der Review: Die Kopie behält ihren Namen — gewarnt wird")
    func beispielDerReview() throws {
        let (s, ziel) = try speicher(titel: "Unterrichtsplanung")
        defer { try? FileManager.default.removeItem(at: ziel) }
        let roh = String(repeating: "!", count: Planungsdatei.maxNamenslaenge) + "A"
        let vorher = s.autoexportDateiname
        #expect(s.kopienameBliebe(neuerTitel: roh), "der Dialog warnt")
        try anlegen(s, roh)
        #expect(s.autoexportDateiname == vorher, "die Kopie heißt weiter \(vorher)")
        #expect(warnt(s), "derselbe Name der Kopie — die Warnung gehört dazu")
    }

    @Test("Umgekehrt: Die Kopie wechselt ihren Namen — keine Warnung")
    func umgekehrt() throws {
        let (s, ziel) = try speicher(titel: "A")
        defer { try? FileManager.default.removeItem(at: ziel) }
        let roh = String(repeating: "!", count: Planungsdatei.maxNamenslaenge) + "A"
        let vorher = s.autoexportDateiname
        #expect(!s.kopienameBliebe(neuerTitel: roh), "der Dialog warnt nicht")
        try anlegen(s, roh)
        #expect(s.autoexportDateiname != vorher)
        #expect(!warnt(s), "ein anderer Name der Kopie — nichts zu warnen")
    }

    @Test("Invariante über 300 erzeugte Titel: Gewarnt wird genau dann, wenn die Kopie ihren Namen behält")
    func invariante() throws {
        var w = Wuerfel(zustand: 20260919)
        let bisherige = ["Unterrichtsplanung", "A", "Ab", "b", "bA"]
        var abweichend = 0, gleich = 0, dialog = 0
        for _ in 0..<300 {
            let (s, ziel) = try speicher(titel: bisherige[w.naechste(bisherige.count)])
            let roh = erzeugterTitel(&w)
            let vorher = s.autoexportDateiname
            let vorschau = s.kopienameBliebe(neuerTitel: roh)
            try anlegen(s, roh)
            let bleibt = s.autoexportDateiname == vorher
            if bleibt { gleich += 1 }
            if warnt(s) != bleibt { abweichend += 1 }
            if vorschau != bleibt { dialog += 1 }
            try? FileManager.default.removeItem(at: ziel)
        }
        #expect(gleich > 0, "die Fälle enthalten gleiche Namen")
        #expect(abweichend == 0, "\(abweichend) von 300: Warnung und Name der Kopie passen nicht zusammen")
        #expect(dialog == 0, "\(dialog) von 300: Vorschau des Dialogs und Name der Kopie passen nicht zusammen")
    }
}

/// Die Bezeichnung der Planung in den Einstellungen (HP105-01, E2137, E2138). Der Fensterkopf ist als bearbeitbar gebaut
/// (`navigationTitle` mit Bindung), nimmt unter macOS 26.7.3 aber keine Eingabe an (Handprobe, 14.12.2026). Einen anderen Weg
/// gab es bis 2.9.8 nicht.
@Suite("Einstellungen: Die Bezeichnung der Planung (HP105-01)")
@MainActor
struct BezeichnungInEinstellungenPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func speicher(titel: String = "Schuljahr 2026/27", kopie: Bool = false) throws -> Planungsspeicher {
        let planung = Planung.leer(titel: titel, start: try #require(Tag(iso: "2026-08-10")), wochen: 6,
                                   basis: "", klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                                   fachfarben: [:])
        let s = Planungsspeicher(vorschau: planung)
        s.autoexportAktiv = kopie
        s.autoexportOrdner = kopie ? URL.temporaryDirectory.path : ""
        return s
    }

    private func uebernehmen(_ s: Planungsspeicher, _ bezeichnung: String, wochen: Int = 6) throws {
        s.einstellungenUebernehmen(bezeichnung: bezeichnung, start: try #require(Tag(iso: "2026-08-10")), wochen: wochen,
                                   ersterSchultag: nil)
    }

    @Test("HP105-01: Bezeichnung und Zeitraum gelten in einem Schritt, „Widerrufen“ nimmt beide zurück")
    func einSchritt() throws {
        let s = try speicher()
        try uebernehmen(s, "Schuljahr 2027/28", wochen: 8)
        #expect(s.planung?.titel == "Schuljahr 2027/28")
        #expect(s.planung?.wochen == 8)
        #expect(s.widerrufenTitel == "Widerrufen: " + Schrittname.einstellungenUebernehmen)
        s.widerrufen()
        #expect(s.planung?.titel == "Schuljahr 2026/27")
        #expect(s.planung?.wochen == 6)
        s.wiederholen()
        #expect(s.planung?.titel == "Schuljahr 2027/28")
        #expect(s.planung?.wochen == 8)
    }

    @Test("HP105-01: Die Bezeichnung wird zugeschnitten wie beim Anlegen; leer wird sie „Unterrichtsplanung“")
    func zugeschnitten() throws {
        for (eingabe, erwartet) in [("  Schuljahr 2027/28 ", "Schuljahr 2027/28"), ("", "Unterrichtsplanung"),
                                    ("   ", "Unterrichtsplanung"), ("A\u{202E}B", "AB")] {
            let s = try speicher()
            try uebernehmen(s, eingabe)
            #expect(s.planung?.titel == erwartet, "aus „\(eingabe)“")
        }
        let s = try speicher()
        try uebernehmen(s, String(repeating: "l", count: Planungsdatei.maxNamenslaenge + 3))
        #expect(s.planung?.titel.count == Planungsdatei.maxNamenslaenge)
        #expect(s.meldungen.contains { $0.text.hasPrefix("Der Titel war länger als") }, "gekürzt und gesagt")
    }

    @Test("HP105-01: Unverändert bleibt die Bezeichnung, wie sie ist, auch mit Leerzeichen am Rand")
    func unveraendert() throws {
        let s = try speicher(titel: " Schuljahr ")
        try uebernehmen(s, " Schuljahr ", wochen: 8)
        #expect(s.planung?.titel == " Schuljahr ")
        #expect(s.planung?.wochen == 8)
    }

    @Test("HP105-01: Weist die App den Zeitraum ab oder wird die Rückfrage verneint, bleibt auch die Bezeichnung")
    func abgewiesen() throws {
        let s = try speicher()
        let start = try #require(Tag(iso: "2026-08-10"))
        s.einstellungenUebernehmen(bezeichnung: "Neu", start: start, wochen: 6, ersterSchultag: start.plus(tage: 700))
        #expect(s.planung?.titel == "Schuljahr 2026/27", "erster Schultag außerhalb")

        var planung = try #require(s.planung)
        planung.eintraege = [Vorhaben(id: "v", klasseId: planung.klassen[0].id, woche: 5, titel: "spät", text: "",
                                      erledigt: false, materialien: [], links: [])]
        let t = Planungsspeicher(vorschau: planung)
        t.offenerDialog = .einstellungen  // Aus dem Blatt, an dem die Frage hängt (E418).
        try uebernehmen(t, "Neu", wochen: 3)
        try #require(t.rueckfrage != nil)
        #expect(t.planung?.titel == "Schuljahr 2026/27", "solange die Frage steht")
        t.rueckfrageBeantworten(false)
        #expect(t.planung?.titel == "Schuljahr 2026/27", "nach „Abbrechen“")
        #expect(t.planung?.eintraege.count == 1)
        // Bejaht gilt beides.
        let u = Planungsspeicher(vorschau: planung)
        u.offenerDialog = .einstellungen
        try uebernehmen(u, "Neu", wochen: 3)
        try #require(u.rueckfrage).handlung()
        #expect(u.planung?.titel == "Neu" && u.planung?.wochen == 3 && u.planung?.eintraege.isEmpty == true, "nach „Entfernen“")
    }

    @Test("E2138: Der Hinweis kommt nur, wenn die Sicherungskopie an ist und sich ihr Name ändert")
    func neuerKopiename() throws {
        let aus = try speicher()
        #expect(aus.neuerKopiename(bezeichnung: "Schuljahr 2027/28") == nil, "die Kopie ist aus")
        let an = try speicher(kopie: true)
        #expect(an.neuerKopiename(bezeichnung: "Schuljahr 2026/27") == nil, "unverändert")
        #expect(an.neuerKopiename(bezeichnung: "Schuljahr 2026-27") == nil, "andere Bezeichnung, derselbe Dateiname")
        #expect(an.neuerKopiename(bezeichnung: "Schuljahr 2027/28") == "Schuljahr_2027-28.json")
        #expect(an.neuerKopiename(bezeichnung: " ") == "Unterrichtsplanung.json")
        #expect(an.neuerKopiename(bezeichnung: "schuljahr 2026/27") == nil, "nur Groß und Klein: auf dem Mac dieselbe Datei (R105f-03)")
        let ohneOrdner = try speicher(kopie: true)
        ohneOrdner.autoexportOrdner = ""
        #expect(ohneOrdner.neuerKopiename(bezeichnung: "Schuljahr 2027/28") == nil, "kein Zielordner, keine Kopie (R105f-01)")
        // Was der Hinweis nennt, ist der Name nach dem Übernehmen.
        for bezeichnung in ["Schuljahr 2027/28", " ", "Ü/ber: Plan!", String(repeating: "ä", count: 300)] {
            let s = try speicher(kopie: true)
            let genannt = s.neuerKopiename(bezeichnung: bezeichnung)
            try uebernehmen(s, bezeichnung)
            #expect(genannt == s.autoexportDateiname, "aus „\(bezeichnung.prefix(20))“")
        }
        an.autoexportAktiv = false
    }

    @Test("E2137, E2138: Das Feld steht als erste Zeile unter „Zeitraum“, Hinweis und Sätze im freigegebenen Wortlaut")
    func verdrahtung() throws {
        #expect(EinstellungenDialog.kopienhinweis("Schuljahr_2026-27.json")
                == "Die Sicherungskopie heißt danach „Schuljahr_2026-27.json“. "
                + "Eine bereits geschriebene Datei unter dem bisherigen Namen bleibt im Zielordner liegen. "
                + "In der Web App muss die neue Datei geöffnet werden.")
        let text = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/WeitereDialoge.swift"))
        let zeitraum = try #require(text.components(separatedBy: "private var zeitraum: some View {").last?
            .components(separatedBy: "private var vorschau: String {").first)
        let feld = try #require(zeitraum.range(of: "TextField(\"Bezeichnung der Planung\", text: $bezeichnung)"))
        let hinweis = try #require(zeitraum.range(of: "Erlaeuterung(Self.kopienhinweis(name))"))
        let woche = try #require(zeitraum.range(of: "LabeledContent(\"Erste Woche des Schuljahres\")"))
        #expect(feld.lowerBound < hinweis.lowerBound && hinweis.lowerBound < woche.lowerBound)
        let glatt = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(glatt.contains("Entpreller.allesUebernehmen() bezeichnung = getippt ??"), "ein getippter Fensterkopf gilt vorher")
        #expect(text.contains("speicher.einstellungenUebernehmen(bezeichnung: bezeichnung, start: start, wochen: anzahl,"))
        #expect(!text.contains("nur den Zeitraum."), "der bisherige Satz unter „Sicherungskopie“")
        #expect(text.contains("nur die Angaben unter „Zeitraum“."))
    }
}
