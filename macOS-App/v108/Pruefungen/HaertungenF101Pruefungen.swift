// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Unterrichtsplanung

// ── Kleine Härtungen nach der externen Review vom 30.11.2026 (v102, BN3; E1516) ───────────────────
// Dazu drei Hilfen mit einem vollen Pfad, die der Bericht nicht nennt (E1579, E1582), und der rohe Pfad an den zwei
// Knöpfen eines Materials der Kachel (E1583).

@Suite("Review 30.11.2026: Gegenschrägstrich und Punkt-Segment in der Schranke, vier Anzeigestellen ohne Steuerzeichen (F101-02, F101-03); dazu drei Hilfen mit vollem Pfad (E1579, E1582) und der rohe Pfad an den zwei Knöpfen eines Materials der Kachel (E1583)")
@MainActor
struct HaertungenF101Pruefungen {

    /// Das Umkehrzeichen (U+202E): Dahinter erscheint „fdp.exe“ in der Anzeige als „exe.pdf“.
    private static let umkehr = "\u{202E}"

    private func veroeffentlichung(_ adresse: String) -> Veroeffentlichung {
        Veroeffentlichung(tagName: "v102", name: nil, htmlUrl: adresse, body: nil, publishedAt: nil, assets: nil)
    }

    private static func steuerzeichen(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x202A...0x202E).contains($0.value) || (0x2066...0x2069).contains($0.value) }
    }

    // ── F101-02 ───────────────────────────────────────────────────────────

    // Die Schranke prüft den entschlüsselten Pfad: Ein roher Gegenschrägstrich, `%5C` und `%5c` stehen dort gleich, und
    // `%2E` ist dort ein Punkt (Z-BN3-02). Die Weblinks weisen nur den rohen Gegenschrägstrich ab.
    @Test("F101-02: Ein Gegenschrägstrich im Pfad (roh, %5C, %5c) und ein „.“-Segment (auch als %2E) — die Schranke weist beide ab")
    func gegenschraegstrichUndPunktSegment() throws {
        for adresse in ["https://github.com/dk-3du/unterrichtsplanung/releases/..%5C..%5Cevil",
                        "https://github.com/dk-3du/unterrichtsplanung/releases/tag%5Cv102",
                        "https://github.com/dk-3du/unterrichtsplanung/releases/tag%5cv102",
                        "https://github.com/dk-3du/unterrichtsplanung/releases/tag\\v102",
                        "https://github.com/dk-3du/unterrichtsplanung/releases/./tag/v102",
                        "https://github.com/dk-3du/unterrichtsplanung/releases/%2E/tag/v102",
                        "https://github.com/dk-3du/unterrichtsplanung/releases/%2e/tag/v102",
                        "https://github.com/dk-3du/unterrichtsplanung/releases/tag/v102/.",
                        "https://github.com/dk-3du/unterrichtsplanung/releases/tag/v102/%2E"] {
            #expect(veroeffentlichung(adresse).seite == nil, "\(adresse)")
        }
        for adresse in ["https://3ducation.org/upapp/..%5Cphishing",
                        "https://github.com/dk-3du/unterrichtsplanung/./x",
                        "https://3ducation.org/upapp/./"] {
            let gelesen = URL(string: adresse)
            let url = try #require(gelesen, "\(adresse)")
            #expect(!Veroeffentlichung.notizverweisErlaubt(url), "\(adresse)")
        }
    }

    @Test("F101-02, Kontrolle: Gewöhnliche Adressen gehen weiter — auch mit einem Punkt mitten im Segment; ein doppelt kodierter Gegenschrägstrich bleibt Text")
    func gewoehnlicheAdressen() throws {
        #expect(veroeffentlichung("https://github.com/dk-3du/unterrichtsplanung/releases/tag/v102").seite != nil)
        #expect(veroeffentlichung("https://github.com/dk-3du/unterrichtsplanung/releases/tag/v2.9.6").seite != nil)
        // Gehaltene Grenze: Entschlüsselt wird einmal. Ein doppelt kodierter Gegenschrägstrich ist danach der Text „%5C“
        // und geht durch; geöffnet wird er wieder doppelt kodiert, nie als Gegenschrägstrich.
        let doppelt = veroeffentlichung("https://github.com/dk-3du/unterrichtsplanung/releases/tag%255Cv102").seite
        #expect(doppelt?.absoluteString == "https://github.com/dk-3du/unterrichtsplanung/releases/tag%255Cv102")
        for adresse in ["https://3ducation.org/upapp/", "https://github.com/dk-3du/unterrichtsplanung",
                        "https://github.com/dk-3du/unterrichtsplanung/blob/main/README.md"] {
            let gelesen = URL(string: adresse)
            let url = try #require(gelesen, "\(adresse)")
            #expect(Veroeffentlichung.notizverweisErlaubt(url), "\(adresse)")
        }
    }

    // ── F101-03: vier Anzeigestellen, je mit einem Umkehrzeichen im Namen ──

    @Test("F101-03 (1): Die drei Fehlertexte des Ordnerzugriffs nennen den Namen ohne Steuer- und Bidi-Zeichen; der Pfad selbst bleibt roh",
          arguments: [Ordnerzugriff.Fehler.Art.keinLesezeichen, .unaufloesbar, .keinZugriff])
    func fehlertexteDesOrdnerzugriffs(_ art: Ordnerzugriff.Fehler.Art) {
        let pfad = "/Unterricht/aufgaben_\(Self.umkehr)fdp.exe"
        let fehler = Ordnerzugriff.Fehler(art, pfad: pfad)
        #expect(fehler.text.contains("„aufgaben_fdp.exe“") && !Self.steuerzeichen(fehler.text), "\(fehler.text.unicodeScalars.map(\.value))")
        #expect(fehler.pfad == pfad, "die Datei wird weiter unter ihrem rohen Pfad gesucht")
    }

    @Test("F101-03 (1), Z-BN3-01: Auch der Zusatz — etwa die Beschreibung eines Systemfehlers, ein Satz hinter dem Doppelpunkt (R14) — steht ohne Steuer- und Bidi-Zeichen",
          arguments: [Ordnerzugriff.Fehler.Art.unaufloesbar, .keinZugriff, .gesperrt])
    func zusatzDerFehlertexte(_ art: Ordnerzugriff.Fehler.Art) {
        // Ein Systemtext ist ein Satz mit Schlusspunkt (Z-BO7H-05).
        let grund = "Die Datei „aufgaben_\(Self.umkehr)fdp.exe“ konnte nicht geöffnet werden."
        let fehler = Ordnerzugriff.Fehler(art, pfad: "/Unterricht/liste.pdf", grund: grund)
        #expect(fehler.text.contains(": Die Datei „aufgaben_fdp.exe“ konnte nicht geöffnet werden.") && !Self.steuerzeichen(fehler.text),
                "\(fehler.text.unicodeScalars.map(\.value))")
        if art == .gesperrt {
            // RB5-5 im ganzen Wortlaut (seit 2.9.7, E1703), mit und ohne Zusatz: wie die Zeile der Einstellungen (U1,
            // E1815), mit dem Aufheben (U2, E1816).
            let folge = " Die App kann den Behälter der Lesezeichen erst bei einem späteren Start lesen oder "
                + "beiseitelegen. Nach dem Aufheben der Verschlüsselung lassen sich Ordner wieder wählen, aber die App "
                + "kennt die im Behälter gemerkten Ordner dann nicht mehr."
            #expect(fehler.text == "Die Lesezeichen sind gerade nicht verfügbar: Die Datei „aufgaben_fdp.exe“ konnte "
                    + "nicht geöffnet werden." + folge, Comment(rawValue: fehler.text))
            let ohneZusatz = Ordnerzugriff.Fehler(.gesperrt, pfad: "/Unterricht/liste.pdf").text
            #expect(ohneZusatz == "Die Lesezeichen sind gerade nicht verfügbar." + folge, Comment(rawValue: ohneZusatz))
        }
    }

    @Test("F101-03 (2): Rückfrage und Warnung zum Ordnerzugriff nennen Datei, gewählten Ordner und Grund ohne Steuer- und Bidi-Zeichen")
    func rueckfrageZumOrdnerzugriff() {
        let pfad = "/Unterricht/aufgaben_\(Self.umkehr)fdp.exe"
        let frage = Planungsspeicher.zugriffsfrage(grund: "Grund.", pfad: pfad)
        #expect(frage == "Grund.\n\nDie App darf nur auf Orte zugreifen, die ihr einmal gezeigt wurden. Im nächsten Dialog "
                + "„aufgaben_fdp.exe“ oder den Ordner, in dem die Datei liegt, auswählen; die App merkt sich die Wahl.")
        // Der Grund kann die Beschreibung eines Systemfehlers sein, die den Namen selbst nennt (Z-BN3-01).
        let mitSystemtext = Planungsspeicher.zugriffsfrage(grund: "Fehler bei „x\(Self.umkehr)y“.", pfad: pfad)
        #expect(mitSystemtext.hasPrefix("Fehler bei „xy“.\n\nDie App darf nur") && !Self.steuerzeichen(mitSystemtext))
        let warnung = Planungsspeicher.falscheWahl(gewaehlt: "Ordner\(Self.umkehr)x", pfad: pfad)
        #expect(warnung == "„Ordnerx“ enthält „aufgaben_fdp.exe“ nicht — bitte die Datei selbst oder ihren Ordner wählen.")
    }

    @Test("F101-03 (3): Der Satz zum dauerhaften Zugriff nennt das Material ohne Steuer- und Bidi-Zeichen")
    func satzZumDauerhaftenZugriff() {
        let satz = Planungsspeicher.zugriffSatz(["/Unterricht/aufgaben_\(Self.umkehr)fdp.exe"])
        #expect(satz == "„aufgaben_fdp.exe“ ist verknüpft, der dauerhafte Zugriff ließ sich aber nicht sichern — "
                + "nach einem Neustart fragt die App beim Öffnen danach.")
    }

    @Test("F101-03 (4): Die Hilfe zur zugewiesenen Kursdatei in ⌘K nennt den Pfad ohne Steuer- und Bidi-Zeichen")
    func hilfeZurKursdatei() {
        let art = Kursdateiart.leistungsdokumentation
        #expect(art.zuweisenHilfe(gesetzt: "/Noten/7b_\(Self.umkehr)xslx.exe") == "Externe Leistungsdokumentation: /Noten/7b_xslx.exe")
        #expect(art.zuweisenHilfe(gesetzt: "/Noten/7b.xlsx") == "Externe Leistungsdokumentation: /Noten/7b.xlsx")
        #expect(art.zuweisenHilfe(gesetzt: nil) == "Externe Leistungsdokumentation zuweisen")
    }

    // ── Drei Hilfen mit einem vollen Pfad, die der Bericht nicht nennt (E1579, E1582) ──

    // Der Leser bereinigt die Pfade der Kursdateien schon, und die Dateiwahl lehnt einen Pfad mit einem Steuer- oder
    // Richtungszeichen ab (E964). Die Hilfe der Kurszelle bereinigt trotzdem, wie die in ⌘K.
    @Test("E1579: Die Hilfe zur Kursdatei in der Kurszelle nennt den Pfad ohne Steuer- und Bidi-Zeichen")
    func hilfeInDerKurszelle() {
        let art = Kursdateiart.leistungsdokumentation
        #expect(art.oeffnenHilfe("/Noten/7b_\(Self.umkehr)xslx.exe") == "Externe Leistungsdokumentation öffnen: /Noten/7b_xslx.exe")
        #expect(art.oeffnenHilfe("/Noten/7b.xlsx") == "Externe Leistungsdokumentation öffnen: /Noten/7b.xlsx")
    }

    // Der Leser bereinigt einen Materialpfad nicht — der Pfad muss die Datei treffen (F-14). Die zwei Hilfen an einem
    // Material der Kachel bereinigen den vollen Pfad darum selbst.
    @Test("E1582: Die zwei Hilfen an einem Material der Kachel nennen den vollen Pfad ohne Steuer- und Bidi-Zeichen")
    func hilfenAmMaterialDerKachel() {
        let voll = "/Unterricht/aufgaben_\(Self.umkehr)fdp.exe"
        #expect(Material.finderHilfe(voll) == "Im Finder zeigen: /Unterricht/aufgaben_fdp.exe")
        #expect(Material.oeffnenHilfe(voll) == "Datei öffnen: /Unterricht/aufgaben_fdp.exe")
        #expect(Material.finderHilfe("/Unterricht/liste.pdf") == "Im Finder zeigen: /Unterricht/liste.pdf")
        #expect(Material.oeffnenHilfe("/Unterricht/liste.pdf") == "Datei öffnen: /Unterricht/liste.pdf")
    }

    @Test("E1582: Die Kachel selbst zeigt beide Hilfen bereinigt, wenn der Materialpfad ein Umkehrzeichen trägt; der Pfad im Modell bleibt roh")
    func kachelZeigtDieHilfenBereinigt() throws {
        let beginn = Unterrichtsplanung.Tag(iso: "2026-08-10")
        var planung = Planung.leer(titel: "Hilfen", start: try #require(beginn), wochen: 4, basis: "",
                                   klassen: Standardkurse.aufbauen(Standardkurse.liste), fachfarben: [:])
        let pfad = "/Unterricht/aufgaben_\(Self.umkehr)fdp.exe"
        planung.eintraege = [Vorhaben(id: "e1", klasseId: planung.klassen[0].id, woche: 0, titel: "E", text: "",
                                      erledigt: false, materialien: [Material(titel: "Aufgaben", pfad: pfad)], links: [])]
        let erste = Rasterdaten(planung, stand: 1, breite: 280).kacheln(zeile: 0, woche: 0).first
        let stand = try #require(erste)
        let kachel = Kachelansicht(frame: .zero)
        kachel.setzen(stand, ton: Farbwelt.ton(planung.klassen[0].farbe), angewaehlt: false, griffe: .init())
        let hilfen = kachel.subviews.compactMap { ($0 as? NSButton)?.toolTip }
        #expect(hilfen.contains("Im Finder zeigen: /Unterricht/aufgaben_fdp.exe"), "\(hilfen.map { $0.unicodeScalars.map(\.value) })")
        #expect(hilfen.contains("Datei öffnen: /Unterricht/aufgaben_fdp.exe"), "\(hilfen.map { $0.unicodeScalars.map(\.value) })")
        #expect(!hilfen.contains(where: Self.steuerzeichen))
        #expect(stand.vorhaben.materialien.first?.pfad == pfad, "der Pfad im Modell bleibt roh")
    }

    // Die Hilfe zeigt den Pfad bereinigt; die zwei Knöpfe reichen ihn roh weiter — sonst fände die App die Datei nicht
    // (F-14). Die Prüfung löst beide Knöpfe über deren Ziel und Handlung aus, ohne Fenster und ohne Mausereignis.
    @Test("E1583: Die zwei Knöpfe an einem Material der Kachel reichen den rohen Pfad weiter, auch mit Umkehrzeichen")
    func kachelReichtDenRohenPfadWeiter() throws {
        let beginn = Unterrichtsplanung.Tag(iso: "2026-08-10")
        var planung = Planung.leer(titel: "Klick", start: try #require(beginn), wochen: 4, basis: "",
                                   klassen: Standardkurse.aufbauen(Standardkurse.liste), fachfarben: [:])
        let pfad = "/Unterricht/aufgaben_\(Self.umkehr)fdp.exe"
        planung.eintraege = [Vorhaben(id: "e1", klasseId: planung.klassen[0].id, woche: 0, titel: "E", text: "",
                                      erledigt: false, materialien: [Material(titel: "Aufgaben", pfad: pfad)],
                                      links: [])]
        let erste = Rasterdaten(planung, stand: 1, breite: 280).kacheln(zeile: 0, woche: 0).first
        let stand = try #require(erste)
        var gezeigt: [String] = []
        var geoeffnet: [String] = []
        var griffe = Kachelansicht.Griffe()
        griffe.materialZeigen = { gezeigt.append($0) }
        griffe.materialOeffnen = { geoeffnet.append($0) }
        let kachel = Kachelansicht(frame: .zero)
        kachel.setzen(stand, ton: Farbwelt.ton(planung.klassen[0].farbe), angewaehlt: false, griffe: griffe)
        let knoepfe = kachel.subviews.compactMap { $0 as? NSButton }
        let zeigenKnopf = knoepfe.first { $0.toolTip?.hasPrefix("Im Finder zeigen: ") == true }
        let oeffnenKnopf = knoepfe.first { $0.toolTip?.hasPrefix("Datei öffnen: ") == true }
        let zeigen = try #require(zeigenKnopf)
        let oeffnen = try #require(oeffnenKnopf)
        try Self.ausloesen(zeigen, an: kachel)
        try Self.ausloesen(oeffnen, an: kachel)
        #expect(gezeigt == [pfad], "„Im Finder zeigen“: \(gezeigt.map { $0.unicodeScalars.map(\.value) })")
        #expect(geoeffnet == [pfad], "„Datei öffnen“: \(geoeffnet.map { $0.unicodeScalars.map(\.value) })")
    }

    /// Löst einen Knopf der Kachel ohne Fenster und ohne Mausereignis aus: Die Handlung des Knopfs geht an sein Ziel,
    /// mit dem Knopf als Absender. Das Ziel muss die Kachel selbst sein.
    private static func ausloesen(_ knopf: NSButton, an kachel: Kachelansicht) throws {
        let handlung = try #require(knopf.action)
        let ziel = try #require(knopf.target as? Kachelansicht)
        #expect(ziel === kachel, "das Ziel des Knopfs ist die Kachel")
        _ = ziel.perform(handlung, with: knopf)
    }
}
