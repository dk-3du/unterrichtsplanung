// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

private typealias Tag = Unterrichtsplanung.Tag

// ── Kleine Härtungen nach der externen Review vom 28.11.2026 (v101, BM3; E1455) ───────────────────

@Suite("Review 28.11.2026: Schranke der Release-Seiten, Anzeige ohne Steuerzeichen, Rettungskopien, Ersetzen hinter einem Blatt (F100-03, -07, -09, -12)")
@MainActor
struct HaertungenG4NPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "g4n-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func veroeffentlichung(_ adresse: String, name: String? = nil, body: String? = nil) -> Veroeffentlichung {
        Veroeffentlichung(tagName: "v101", name: name, htmlUrl: adresse, body: body, publishedAt: nil, assets: nil)
    }

    private static func steuerzeichen(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x202A...0x202E).contains($0.value) || (0x2066...0x2069).contains($0.value) }
    }

    @Test("F100-03: „..“ vor einem kombinierenden Zeichen — die Schranke prüft Skalare, der Browser löst es auf")
    func punktePunktVorKombinierendemZeichen() throws {
        // Nachgestellt am 28.11.2026: Swift trennte „/\u{301}“ nicht, der Browser löste „..“ eine Ebene auf.
        for adresse in ["https://github.com/dk-3du/unterrichtsplanung/releases/../%CC%81",
                        "https://github.com/dk-3du/unterrichtsplanung/releases/../%CC%81tag/v101"] {
            #expect(veroeffentlichung(adresse).seite == nil, "\(adresse)")
        }
        for adresse in ["https://github.com/dk-3du/unterrichtsplanung/../%CC%81",
                        "https://3ducation.org/upapp/../%CC%81"] {
            #expect(!Veroeffentlichung.notizverweisErlaubt(try #require(URL(string: adresse))), "\(adresse)")
        }
        // Gewöhnliche Adressen gehen weiter.
        #expect(veroeffentlichung("https://github.com/dk-3du/unterrichtsplanung/releases/tag/v101").seite != nil)
        #expect(Veroeffentlichung.notizverweisErlaubt(try #require(URL(string: "https://3ducation.org/upapp/"))))
        #expect(Veroeffentlichung.notizverweisErlaubt(try #require(URL(string: "https://github.com/dk-3du/unterrichtsplanung"))))
    }

    @Test("F100-07: Titel und Notizen eines Release ohne Steuer- und Bidi-Zeichen")
    func releasetexteOhneSteuerzeichen() {
        let v = veroeffentlichung("https://github.com/dk-3du/unterrichtsplanung/releases/tag/v101",
                                  name: " 2.9.5\u{202E}fdp.exe ", body: "Neu:\u{202E} eins\r\nZeile\u{2066} zwei\u{0007}")
        #expect(v.titel == "2.9.5fdp.exe" && !Self.steuerzeichen(v.titel))
        #expect(v.notizen == "Neu: eins\nZeile zwei" && !Self.steuerzeichen(v.notizen))
        let ohneName = Veroeffentlichung(tagName: "v1\u{202E}01", name: nil, htmlUrl: "", body: nil, publishedAt: nil, assets: nil)
        #expect(ohneName.titel == "v101")
    }

    @Test("F100-07: Ein Pfad in der Anzeige ohne Steuer- und Bidi-Zeichen")
    func pfadInDerAnzeige() {
        #expect(Pfade.angezeigt("aufgaben_\u{202E}fdp.html") == "aufgaben_fdp.html")
        #expect(Pfade.angezeigt("Ordner\u{2067}/Blatt.pdf") == "Ordner/Blatt.pdf")
        #expect(Pfade.angezeigt("Unterricht/Blatt 1.pdf") == "Unterricht/Blatt 1.pdf")
    }

    @Test("F100-09: Die Übersicht nennt unverschlüsselte Dateien ohne Steuer- und Bidi-Zeichen")
    func uebersichtOhneSteuerzeichen() {
        let text = Planungsspeicher.unverschluesseltText(["rettung_\u{202E}nosj.txt", "planung-beschaedigt-1.json"])
        #expect(!Self.steuerzeichen(text), "\(text)")
        #expect(text.contains("„rettung_nosj.txt“"))
    }

    @Test("F100-10: Die Fehlenden-Texte nennen jede Person einmal — auch wenn sie in mehreren Zielgruppen fehlt")
    func fehlendeJePersonEinmal() {
        var bilanz = Importbilanz()
        bilanz.fehlende = ["l-1"]
        bilanz.fehlendeAnderswo = [Fehlmitgliedschaft(person: "l-1", gruppe: "g1"), Fehlmitgliedschaft(person: "l-2", gruppe: "g1"),
                                   Fehlmitgliedschaft(person: "l-2", gruppe: "g2")]
        let t = ImportBogen.fehlendeTexte(bilanz) { ["l-1": "Abel, Anna", "l-2": "Bauer, Ben"][$0] ?? "—" }
        #expect(t.fehlen == "In der Datei fehlen 2 bisherige Mitglieder: Abel, Anna; Bauer, Ben.", "\(t.fehlen ?? "nil")")
    }

    @Test("F100-12 b: Zwei Rettungskopien derselben Sekunde — keine ersetzt die andere")
    func rettungskopienDerselbenSekunde() throws {
        let o = try ordner("beiseite")
        defer { try? FileManager.default.removeItem(at: o) }
        let ablage = Ablage(ordner: o)
        try Data("erste".utf8).write(to: ablage.sitzplaene)
        let erste = try #require(ablage.sitzplaeneBeiseitelegen(stempel: "s", fremd: true))
        try Data("zweite".utf8).write(to: ablage.sitzplaene)
        let zweite = try #require(ablage.sitzplaeneBeiseitelegen(stempel: "s", fremd: true))
        #expect(erste == "sitzplaene-fremd-s.json" && zweite == "sitzplaene-fremd-s-2.json", "\(erste), \(zweite)")
        #expect(try Data(contentsOf: o.appending(component: erste)) == Data("erste".utf8), "die ältere bleibt")
        #expect(try Data(contentsOf: o.appending(component: zweite)) == Data("zweite".utf8))
        #expect(!FileManager.default.fileExists(atPath: ablage.sitzplaene.path))
    }

    @Test("F100-12 a: Eine leere Planung wird nicht hinter einem offenen Blatt ersetzt")
    func leerePlanungHinterBlatt() async throws {
        let o = try ordner("leer"), quelle = try ordner("leer-quelle")
        defer { try? FileManager.default.removeItem(at: o); try? FileManager.default.removeItem(at: quelle) }
        let s = Planungsspeicher(ablage: Ablage(ordner: o))
        s.starten()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.neuePlanung(titel: "Leer", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "", klassen: [],
                      ersterSchultag: nil, uebernahme: [], ohneMitglieder: [])
        #expect(s.planung?.titel == "Leer" && s.offenerDialog == .klassen, "Vorbedingung: die neue, leere Planung, das Blatt der Klassen")
        let andere = quelle.appending(component: "andere.json")
        try Planungsdatei.schreiben(Planung.leer(titel: "Andere", start: try #require(Tag(iso: "2026-08-10")), wochen: 6,
                                                 basis: "", klassen: Standardkurse.aufbauen([("X1", "Mathe")]),
                                                 fachfarben: [:])).write(to: andere)
        let toene = s.systemtoene
        s.importieren(von: andere)
        #expect(s.planung?.titel == "Leer" && s.offenerDialog == .klassen, "nicht hinter dem Blatt ersetzt")
        #expect(s.systemtoene == toene + 1, "der Ton sofort")
        s.offenerDialog = nil
        let gesehen = await uhr.vorruecken(bis: {
            s.meldungen.last?.text == "„Andere“ wurde nicht geöffnet, weil ein Blatt offen war. Bitte die Datei erneut öffnen."
        }, hoechstens: .seconds(1))
        #expect(gesehen, "nach dem Blatt der Text: \(s.meldungen.map(\.text))")
        #expect(s.planung?.titel == "Leer", "weiter die leere Planung")
        // Ohne Blatt öffnet dieselbe Datei wie bisher (Z-BM3-05): Abgewiesen wird nur hinter einem Blatt.
        s.importieren(von: andere)
        #expect(s.planung?.titel == "Andere", "ohne Blatt ersetzt: \(s.meldungen.map(\.text))")
    }
}
