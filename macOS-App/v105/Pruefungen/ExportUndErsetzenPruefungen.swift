// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Export und Ersetzen nach der externen Review vom 25.11.2026 (v99, BK1) ─────────────
// F-06: „Als JSON sichern …“ (⌘S) leerte den Verlauf zum Widerrufen — der Stempel lief nicht auf dem eigenen Weg.
// F-25.1: Dieselbe Planung, schon mit Klassen, aber ohne Vorhaben, wurde beim Öffnen ohne Rückfrage ersetzt.
// Der Export geht hier über `exportNach`: Der Weg der Hand (⌘S → `exportieren` → Sichern-Dialog) hat keine eigene
// Bedingung davor; der Dialog selbst lässt sich in `swift test` nicht bedienen.

@Suite("Review 25.11.2026: Export lässt den Verlauf stehen, Ersetzen fragt auch ohne Vorhaben (F-06, F-25.1)")
@MainActor
struct ExportUndErsetzenPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private let passphrase = "Ein Satz, den man behält"

    /// Ein Stempel weit vor jedem Prüflauf — der Export muss ihn ersetzen (Z-BK1-01).
    private let alterStempel = "2020-01-06T08:00:00.000Z"

    /// Setzt den alten Stempel auf dem eigenen Weg (wie ein Stand der Web App, B59): Der Verlauf bleibt.
    private func alterStempelSetzen(_ s: Planungsspeicher) throws {
        var p = try #require(s.planung)
        p.geaendert = alterStempel
        s.stempelEinsetzen(p)
        try #require(s.verlauf.kannZurueck && s.planung?.geaendert == alterStempel)
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "export-ersetzen-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func planung(klassen: Bool = true) throws -> Planung {
        var p = Planung.leer(titel: "Schuljahr 2026/27", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                             basis: "",
                             klassen: klassen ? Standardkurse.aufbauen([("6a", "Biologie"), ("7b", "Chemie")]) : [],
                             fachfarben: [:])
        p.farbenVervollstaendigen()
        return p
    }

    @Test("F-06: Der Export lässt den Verlauf zum Widerrufen stehen, bleibt in derselben Sitzung und trägt den Stempel der Ablage")
    func exportKlartext() throws {
        let o = try ordner("f06")
        defer { try? FileManager.default.removeItem(at: o) }
        let s = Planungsspeicher(ablage: Ablage(ordner: o))
        s.planung = try planung()
        s.jetztSichern()
        s.aendern(Schrittname.titelAendern) { $0.titel = "Probe" }
        try #require(s.verlauf.kannZurueck)
        let marke = s.sitzungsmarke
        try alterStempelSetzen(s)
        let ziel = o.appending(component: "export.json")

        s.exportNach(ziel, klartext: false)

        #expect(s.verlauf.kannZurueck, "⌘Z bleibt nach dem Export")
        #expect(s.sitzungsmarke == marke, "kein Wechsel der Sitzung — ein laufender Abruf der Statusdatei gilt weiter")
        let datei = try Data(contentsOf: ziel)
        #expect(!Tresor.istBehaelter(datei), "ohne Verschlüsselung Klartext")
        let exportiert = try Planungsdatei.lesen(datei)
        let abgelegt = try Planungsdatei.lesen(try Data(contentsOf: Ablage(ordner: o).datei))
        #expect(exportiert.titel == "Probe" && exportiert.geaendert == s.planung?.geaendert)
        #expect(exportiert.geaendert != alterStempel, "der Export stempelt neu")
        #expect(abgelegt.geaendert == exportiert.geaendert, "Ablage und Export tragen denselben Stand")
        s.widerrufen()
        #expect(s.planung?.titel == "Schuljahr 2026/27", "der Schritt vor dem Export lässt sich widerrufen")
        s.jetztSichern()  // kein entprellter Auftrag am Systemtakt über das Ende der Prüfung hinaus (R99-W1-08)
    }

    @Test("F-06: Verschlüsselt ebenso — der Export ist ein Behälter, der Klartext-Weg ein Klartext, der Verlauf bleibt")
    func exportVerschluesselt() async throws {
        let o = try ordner("f06v")
        defer { try? FileManager.default.removeItem(at: o) }
        let s = Planungsspeicher(ablage: Ablage(ordner: o))
        s.planung = try planung()
        s.jetztSichern()
        _ = try #require(await s.verschluesselungVorbereitenAsynchron(passphrase: passphrase))
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)
        s.aendern(Schrittname.titelAendern) { $0.titel = "Probe" }
        try #require(s.verlauf.kannZurueck)
        let marke = s.sitzungsmarke
        try alterStempelSetzen(s)

        let behaelter = o.appending(component: "export.json")
        s.exportNach(behaelter, klartext: false)
        #expect(Tresor.istBehaelter(try Data(contentsOf: behaelter)))
        #expect(s.verlauf.kannZurueck && s.sitzungsmarke == marke)
        #expect(s.planung?.geaendert != alterStempel, "auch verschlüsselt neu gestempelt")

        let klartext = o.appending(component: "export-klartext.json")
        s.exportNach(klartext, klartext: true)
        #expect(!Tresor.istBehaelter(try Data(contentsOf: klartext)))
        #expect(s.verlauf.kannZurueck && s.sitzungsmarke == marke)
    }

    /// Dieselbe Planung (gleiche Herkunft) als Datei, mit anderem Titel und einer Klasse weniger.
    private func ersatzdatei(_ s: Planungsspeicher, in quelle: URL) throws -> URL {
        var ersatz = try #require(s.planung)
        ersatz.titel = "Ersatz"
        if ersatz.klassen.count > 1 { ersatz.klassen.removeLast() }
        let datei = quelle.appending(component: "ersatz-\(UUID().uuidString).json")
        try Planungsdatei.schreiben(ersatz).write(to: datei)
        return datei
    }

    private func speicher(_ p: Planung, ablage: URL) -> (Planungsspeicher, Stelluhr) {
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = p
        s.jetztSichern()
        s.rueckfrageSichtbar = { [weak s] in s?.rueckfrage != nil }
        let uhr = Stelluhr()
        s.takt = uhr
        return (s, uhr)
    }

    @Test("F-25.1: Dieselbe Planung mit Klassen, aber ohne Vorhaben — vor dem Ersetzen kommt die Rückfrage (Wortlaut E1347)")
    func ersetzenOhneVorhaben() throws {
        let ablage = try ordner("f25")
        let quelle = try ordner("f25-quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let (s, uhr) = speicher(try planung(), ablage: ablage)
        defer { uhr.abraeumen() }
        let vorher = try #require(s.planung)

        s.importieren(von: try ersatzdatei(s, in: quelle))

        let frage = try #require(s.rueckfrage, "es wird gefragt")
        #expect(frage.text == "Die geöffnete Planung „Schuljahr 2026/27“ wird samt ihren Klassen ersetzt — sie enthält noch "
                + "keine Vorhaben.\n\nFortfahren? (Vorher ggf. exportieren.)", Comment(rawValue: frage.text))
        s.rueckfrageBeantworten(false)
        #expect(s.planung == vorher, "abgelehnt: die Planung bleibt, mit beiden Klassen")
    }

    @Test("F-25.1: Mit Vorhaben fragt die App wie bisher, mit dem bisherigen Text")
    func ersetzenMitVorhaben() throws {
        let ablage = try ordner("f25v")
        let quelle = try ordner("f25v-quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        var p = try planung()
        p.eintraege = [Vorhaben(id: "e1", klasseId: p.klassen[0].id, woche: 0, titel: "Zellen", text: "", erledigt: false,
                                materialien: [], links: [])]
        let (s, uhr) = speicher(p, ablage: ablage)
        defer { uhr.abraeumen() }

        s.importieren(von: try ersatzdatei(s, in: quelle))

        let frage = try #require(s.rueckfrage)
        #expect(frage.text == "Die geöffnete Planung „Schuljahr 2026/27“ mit 1 Vorhaben wird ersetzt.\n\nFortfahren? "
                + "(Vorher ggf. exportieren.)", Comment(rawValue: frage.text))
        s.rueckfrageBeantworten(false)
    }

    @Test("F-25.1: Ohne Klassen, aber mit Ferien — die Frage kommt, ohne „samt ihren Klassen“ (Vorlage vor BK6)")
    func ersetzenNurFerien() throws {
        let ablage = try ordner("f25f")
        let quelle = try ordner("f25f-quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        var p = try planung(klassen: false)
        p.ferien = [Ferienzeitraum(id: "ferien-1", name: "Herbstferien", von: try #require(Tag(iso: "2026-10-12")),
                                   bis: try #require(Tag(iso: "2026-10-24")))]
        let (s, uhr) = speicher(p, ablage: ablage)
        defer { uhr.abraeumen() }
        try #require(s.planung?.ferien.count == 1 && s.planung?.klassen.isEmpty == true)

        s.importieren(von: try ersatzdatei(s, in: quelle))

        let frage = try #require(s.rueckfrage, "es wird gefragt")
        #expect(frage.text == "Die geöffnete Planung „Schuljahr 2026/27“ wird ersetzt — sie enthält noch keine Vorhaben."
                + "\n\nFortfahren? (Vorher ggf. exportieren.)", Comment(rawValue: frage.text))
        s.rueckfrageBeantworten(false)
    }

    @Test("F-25.1: Ohne Verschlüsselung gilt die Frage auch für eine andere Planung (Z-BK1-05)")
    func ersetzenFremdOhneVerschluesselung() throws {
        let ablage = try ordner("f25x")
        let quelle = try ordner("f25x-quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let (s, uhr) = speicher(try planung(), ablage: ablage)
        defer { uhr.abraeumen() }
        var fremd = try planung()
        fremd.titel = "Fremd"
        fremd.erstellt = "2025-08-01T08:00:00.000Z"
        try #require(fremd.erstellt != s.planung?.erstellt)
        let datei = quelle.appending(component: "fremd.json")
        try Planungsdatei.schreiben(fremd).write(to: datei)

        s.importieren(von: datei)

        let frage = try #require(s.rueckfrage, "es wird gefragt")
        #expect(frage.text.hasPrefix("Die geöffnete Planung „Schuljahr 2026/27“ wird samt ihren Klassen ersetzt"),
                Comment(rawValue: frage.text))
        s.rueckfrageBeantworten(false)
        #expect(s.planung?.titel == "Schuljahr 2026/27")
    }

    @Test("F-25.1: Eine Planung ganz ohne Inhalt — keine Klasse, keine Ferien, keine Sperrzeit, kein Vorhaben — wird wie bisher ohne Frage ersetzt")
    func ersetzenLeer() throws {
        let ablage = try ordner("f25l")
        let quelle = try ordner("f25l-quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let leer = try planung(klassen: false)
        try #require(leer.klassen.isEmpty && leer.ferien.isEmpty && leer.sperrzeiten.isEmpty && leer.eintraege.isEmpty)
        let (s, uhr) = speicher(leer, ablage: ablage)
        defer { uhr.abraeumen() }

        s.importieren(von: try ersatzdatei(s, in: quelle))

        #expect(s.rueckfrage == nil, Comment(rawValue: s.rueckfrage?.text ?? "—"))
        #expect(s.planung?.titel == "Ersatz")
    }
}
