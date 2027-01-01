// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

/// Zeichnet die Oberfläche abseits des Bildschirms in PNG-Dateien: Es fällt
/// auf, wenn sich eine Ansicht nicht mehr anlegen lässt, und die Bilder lassen
/// sich ansehen. Ablageort in `ABBILDER`, sonst der Zwischenordner.
@Suite("Abbilder der Oberfläche", .serialized)
@MainActor
struct Abbilder {

    /// Die Vorbedingung dieser Reihe, hart statt gemeldet: Ohne eigenen
    /// Ablageort schriebe jedes `speicher.erscheinung = …` über sein `didSet`
    /// in die Voreinstellungen des laufenden Prozesses.
    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Abbilder brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private var ordner: URL {
        let pfad = ProcessInfo.processInfo.environment["ABBILDER"] ?? NSTemporaryDirectory()
        let url = URL(fileURLWithPath: pfad, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func beispielplanung() throws -> Planung {
        var planung = Planung.leer(
            titel: "Unterrichtsplanung 2026/27",
            start: try #require(Tag(iso: "2026-08-10")),
            wochen: 20,
            basis: "/Users/lehrkraft/Unterricht",
            klassen: Standardkurse.aufbauen(Standardkurse.liste),
            fachfarben: [:])

        planung.ferien = [
            Ferienzeitraum(id: "f1", name: "Herbstferien",
                           von: try #require(Tag(iso: "2026-10-12")),
                           bis: try #require(Tag(iso: "2026-10-23"))),
            Ferienzeitraum(id: "f2", name: "Betriebspraktikum",
                           von: try #require(Tag(iso: "2026-09-14")),
                           bis: try #require(Tag(iso: "2026-09-16"))),
        ]
        planung.frei = [try #require(Tag(iso: "2026-11-02"))]
        planung.zellenfrei = [FreieZelle(klasseId: planung.klassen[1].id,
                                         woche: try #require(Tag(iso: "2026-08-24")))]

        let inhalte: [(Int, Int, String, String, Bool, [String], [String])] = [
            (0, 0, "Zellen unter dem Mikroskop", "Mikroskopieren, Zeichnen, Beschriften — Einführung in die Lupe und das Lichtmikroskop.", true,
             ["Bio/AB-Zelle.pdf", "/Volumes/Stick/mikroskop.mp4"], ["https://3ducation.org/"]),
            (0, 1, "Vom Bau der Pflanzenzelle", "Chloroplasten, Zellwand, Vakuole.", false, ["Bio/Zellwand.key"], []),
            (2, 0, "Bewegung und Gelenke", "", false, [], []),
            (4, 0, "Terme und Variablen", "Zahlenrätsel als Term — mit Beispielen aus dem Alltag.", false,
             ["Mathe/Einstieg.pdf"], ["https://www.inf-schule.de/", "https://scratch.mit.edu/"]),
            (4, 2, "Scratch: erste Schleifen", "Wiederholung als Baustein.", true, [], []),
            (6, 1, "Stoffe und ihre Eigenschaften", "Dichte, Löslichkeit, Schmelztemperatur.", false,
             ["Chemie/AB-Stoffe.pdf", "Chemie/Versuch.pdf", "Chemie/Tabelle.pdf", "Chemie/Extra.pdf"], []),
            (12, 3, "Honigglas gestalten", "Etiketten entwerfen und Pflichtangaben ergänzen.", false, [], []),
            (3, 4, "Klimazonen der Erde", "Karten lesen, Diagramme auswerten.", false, ["Geo/Klima.pdf"], []),
        ]
        for (kurs, woche, titel, text, erledigt, pfade, adressen) in inhalte {
            planung.eintraege.append(Vorhaben(
                id: Kennung.neu("e"), klasseId: planung.klassen[kurs].id, woche: woche,
                titel: titel, text: text, erledigt: erledigt,
                materialien: pfade.map { Material(titel: Pfade.dateiName($0), pfad: $0) },
                links: adressen.map { Weblink(titel: Weblinks.name($0), adresse: $0) }))
        }
        return planung
    }

    /// Zeichnet über eine echte AppKit-Ansicht in einem unsichtbaren Fenster.
    /// `ImageRenderer` wäre einfacher, ließe aber alles aus, was auf AppKit
    /// aufsetzt — Rollbereiche, Textfelder und Menüs blieben leer.
    private func ablegen(_ name: String, _ bild: some View,
                         breite: CGFloat, hoehe: CGFloat, dunkel: Bool,
                         rollen: CGPoint? = nil, ansEnde: Bool = false) throws {
        let anwendung = NSApplication.shared
        if anwendung.activationPolicy() != .accessory {
            anwendung.setActivationPolicy(.accessory)
        }

        let wurzel = bild.frame(width: breite, height: hoehe)

        let ansicht = NSHostingView(rootView: AnyView(wurzel))
        ansicht.appearance = NSAppearance(named: dunkel ? .darkAqua : .aqua)
        ansicht.frame = CGRect(x: 0, y: 0, width: breite, height: hoehe)

        let fenster = NSWindow(contentRect: ansicht.frame,
                               styleMask: [.borderless], backing: .buffered, defer: false)
        fenster.appearance = ansicht.appearance
        fenster.contentView = ansicht
        fenster.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        fenster.orderFrontRegardless()

        // Kurz laufen lassen, damit SwiftUI seine Anordnung abschließt.
        ansicht.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))  // E145: Uhr (Abbild) — Anordnung für ein Abbild abwarten
        ansicht.layoutSubtreeIfNeeded()

        // Zum Prüfen der klebenden Köpfe: den Rollbereich von Hand verschieben.
        if let rollen, let rollbereich = grosserRollbereich(in: ansicht) {
            rollbereich.contentView.scroll(to: rollen)
            rollbereich.reflectScrolledClipView(rollbereich.contentView)
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))  // E145: Uhr (Abbild) — Anordnung für ein Abbild abwarten
            ansicht.layoutSubtreeIfNeeded()
        }
        // Ans Ende gerollt — für die Abschnitte unter der Falz eines langen
        // Blatts (wie `ABBILD_ENDE=1` am Prüfstand).
        if ansEnde, let rollbereich = grosserRollbereich(in: ansicht),
           let dokument = rollbereich.documentView {
            let unten = max(0, dokument.bounds.height - rollbereich.contentView.bounds.height)
            rollbereich.contentView.scroll(to: NSPoint(x: 0, y: dokument.isFlipped ? unten : 0))
            rollbereich.reflectScrolledClipView(rollbereich.contentView)
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))  // E145: Uhr (Abbild) — Anordnung für ein Abbild abwarten
            ansicht.layoutSubtreeIfNeeded()
        }

        fenster.displayIfNeeded()

        let abzug = try #require(ansicht.bitmapImageRepForCachingDisplay(in: ansicht.bounds),
                                 "\(name) ließ sich nicht zeichnen")
        ansicht.cacheDisplay(in: ansicht.bounds, to: abzug)
        let daten = try #require(abzug.representation(using: .png, properties: [:]))
        try daten.write(to: ordner.appendingPathComponent(name + ".png"))

        fenster.orderOut(nil)
        fenster.contentView = nil
    }

    /// Die Abschnitte mit Inhalt auf der senkrechten Linie bei `x` pt eines abgelegten Abbilds, in Punkt von oben — Weiß und
    /// Durchsichtiges (das Abbild hat keinen Blattgrund) zählen als Grund. Für Abstände, die nur das Bild zeigt (E1195).
    private func abschnitte(_ name: String, x: CGFloat) throws -> [ClosedRange<CGFloat>] {
        let daten = try Data(contentsOf: ordner.appendingPathComponent(name + ".png"))
        let bild = try #require(NSBitmapImageRep(data: daten), "\(name) ließ sich nicht lesen")
        let mass = CGFloat(bild.pixelsWide) / bild.size.width
        let spalte = Int((x * mass).rounded())
        var stuecke: [Range<Int>] = []
        var beginn: Int?
        for zeile in 0..<bild.pixelsHigh {
            let farbe = bild.colorAt(x: spalte, y: zeile)?.usingColorSpace(.sRGB)
            var hell: CGFloat = 1
            if let farbe {
                let deck = farbe.alphaComponent
                let mittel: CGFloat = (farbe.redComponent + farbe.greenComponent + farbe.blueComponent) / 3
                hell = mittel * deck + (1 - deck)
            }
            let inhalt = hell < 0.98
            if inhalt, beginn == nil { beginn = zeile }
            if !inhalt, let anfang = beginn { stuecke.append(anfang..<zeile); beginn = nil }
        }
        if let anfang = beginn { stuecke.append(anfang..<bild.pixelsHigh) }
        // In Punkt, ungerundet (Pixel durch Maßstab, R-BH4N-06), ohne Splitter (Schrift, Linien unter 2 pt).
        return stuecke.map { (CGFloat($0.lowerBound) / mass)...(CGFloat($0.upperBound) / mass) }
            .filter { $0.upperBound - $0.lowerBound >= 2 }
    }

    /// Die Höhe des längsten Abschnitts auf der Linie bei `x` pt — im Abbild mit der Namensliste das Feld (E1194).
    private func laengster(_ name: String, x: CGFloat) throws -> CGFloat {
        let stueck = try #require(try abschnitte(name, x: x).max { $0.upperBound - $0.lowerBound < $1.upperBound - $1.lowerBound })
        return stueck.upperBound - stueck.lowerBound
    }

    /// Über und unter der Sitzplanfläche gleich viel Luft (E1195): an der Linie bei x = 50 pt (durch „+ Tisch“, die Fläche
    /// und „Sitzplan entfernen“) die Lücke Knopfreihe → Fläche gegen Fläche → Fuß, auf 1 pt genau.
    private func flaecheMittig(_ name: String) throws {
        let stuecke = try abschnitte(name, x: 50)
        let hoehe = { (stueck: ClosedRange<CGFloat>) in stueck.upperBound - stueck.lowerBound }
        let flaeche = try #require(stuecke.indices.max { hoehe(stuecke[$0]) < hoehe(stuecke[$1]) })
        try #require(flaeche > 0 && flaeche < stuecke.count - 1, "\(name): Fläche ohne Knopfreihe darüber oder Fuß darunter")
        let oben = stuecke[flaeche].lowerBound - stuecke[flaeche - 1].upperBound
        let unten = stuecke[flaeche + 1].lowerBound - stuecke[flaeche].upperBound
        print("  Auskunft Abbild \(name): über der Fläche \(oben) pt, darunter \(unten) pt (E1195)")
        #expect(abs(oben - unten) <= 1, "\(name): über der Fläche \(oben) pt, darunter \(unten) pt (E1195)")
    }

    /// Der flächengrößte Rollbereich der Ansicht — das ist das Raster.
    private func grosserRollbereich(in wurzel: NSView) -> NSScrollView? {
        var gefunden: [NSScrollView] = []
        func absuchen(_ ansicht: NSView) {
            if let rollbereich = ansicht as? NSScrollView { gefunden.append(rollbereich) }
            ansicht.subviews.forEach(absuchen)
        }
        absuchen(wurzel)
        return gefunden.max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }

    @Test("Die klebenden Köpfe bleiben beim Rollen an ihrem Platz")
    func klebendeKoepfe() throws {
        var planung = try beispielplanung()
        planung.wochen = 30
        let speicher = Planungsspeicher(vorschau: planung)
        speicher.erscheinung = .dunkel
        try ablegen("14-gerollt", Hauptansicht().environment(speicher),
                    breite: 1480, hoehe: 900, dunkel: true,
                    rollen: CGPoint(x: 1100, y: 260))
    }

    @Test("Das Raster mit Planung zeichnet sich in beiden Darstellungen")
    func hauptfenster() throws {
        let planung = try beispielplanung()
        for dunkel in [true, false] {
            let speicher = Planungsspeicher(vorschau: planung)
            speicher.erscheinung = dunkel ? .dunkel : .hell
            try ablegen(dunkel ? "01-raster-dunkel" : "02-raster-hell",
                        Hauptansicht().environment(speicher),
                        breite: 1480, hoehe: 940, dunkel: dunkel)
        }
    }

    @Test("Der Leerzustand zeichnet sich")
    func leerzustand() throws {
        let speicher = Planungsspeicher(vorschau: nil)
        try ablegen("03-leer", Hauptansicht().environment(speicher),
                    breite: 1200, hoehe: 760, dunkel: true)
    }

    /// Ohne Planung steht Frage 1 vor „Neue Planung“ (v84, AT6: D1b, E537, E538) — alle hell: Das dunkle
    /// Offscreen-Abbild eines gruppierten Formulars kommt weiß; „Neue Planung“ mit der Fußzeile der Vorbereitung.
    /// Ohne Schlüsselableitung, mit festem Schlüsseltext: Eine echte — synchron wie abseits des Hauptstrangs — lief
    /// so lange neben der einen Prüfung mit Uhr („Sicherungsweg“, E145), dass die ihr entprelltes Sichern nicht
    /// rechtzeitig sah (AT6, getrennt am Lauf, E539).
    @Test("Die Ersteinrichtung vor der ersten Planung zeichnet sich")
    func ersteinrichtungVorDerPlanung() throws {
        let speicher = Planungsspeicher(vorschau: nil)
        speicher.ersteinrichtungsschritt = .verschluesselung
        try ablegen("04a-ersteinrichtung-vor-der-planung", ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 680, dunkel: false)
        speicher.ersteinrichtungsschritt = .blatt("ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ23-4567")
        try ablegen("04a3-ersteinrichtung-blatt-vor-der-planung", ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 680, dunkel: false, ansEnde: true)
        speicher.verschluesselungsfrage = .vorbereitet
        try ablegen("04a4-neue-planung-vorbereitet", NeuePlanungDialog().environment(speicher),
                    breite: 760, hoehe: 700, dunkel: false, ansEnde: true)
        speicher.neuePlanungAbbrechen()
        #expect(speicher.verschluesselungsfrage == .verworfen && speicher.ersteinrichtungsschritt == .verschluesselung)
        try ablegen("04a2-ersteinrichtung-verworfen", ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 680, dunkel: false)
    }

    @Test("E779: Die Zeile zum Verlust beim Öffnen steht über der Frage — bei Frage 1 und im kurzen Blatt der dritten (Z-AX0b-11)")
    func ersteinrichtungMitVerlustzeile() throws {
        let speicher = Planungsspeicher(vorschau: try beispielplanung())
        speicher.verlustUnterDerErsteinrichtung = "Biologie 2026/27"
        speicher.ersteinrichtungsschritt = .verschluesselung
        try ablegen("04i-ersteinrichtung-verlustzeile", ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 680, dunkel: false)
        speicher.ersteinrichtungsschritt = .updates
        try ablegen("04j-ersteinrichtung-verlustzeile-kurz", ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 560, dunkel: false)
    }

    @Test("Die Dialoge zeichnen sich")
    func dialoge() throws {
        var planung = try beispielplanung()
        // Mit einem gültigen und einem verdrehten Zeitraum: Der zweite kann seit
        // 0.22 nur noch aus einer Datei kommen und steht rot da.
        planung.sperrzeiten = [
            Sperrzeitraum(id: "s1", name: "Projektwoche",
                          von: try #require(Tag(iso: "2026-09-21")),
                          bis: try #require(Tag(iso: "2026-09-25")),
                          kurse: [planung.klassen[0].id]),
            Sperrzeitraum(id: "s2", name: "Aus einer älteren Datei",
                          von: try #require(Tag(iso: "2026-11-20")),
                          bis: try #require(Tag(iso: "2026-11-16"))),
        ]
        let speicher = Planungsspeicher(vorschau: planung)

        try ablegen("04-neue-planung", NeuePlanungDialog().environment(speicher),
                    breite: 760, hoehe: 700, dunkel: true)
        // Drei Fragen: erst die Verschlüsselung samt ihren zwei Schritten,
        // dann die Kopie, zuletzt die Updates. Alle hell — das dunkle Offscreen-
        // Abbild eines gruppierten Formulars kommt weiß (wie 09b).
        try ablegen("04b-ersteinrichtung", ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 600, dunkel: false)
        speicher.ersteinrichtungEinrichten()
        try ablegen("04c-ersteinrichtung-passphrase",
                    ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 520, dunkel: false)
        try speicher.ersteinrichtungWeiter(passphrase: "Ein Satz, den man behält")
        try ablegen("04d-ersteinrichtung-blatt", ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 600, dunkel: false)
        // Nichts einschalten: Die übrigen Abbilder zeigen die Klartextfassung.
        speicher.ersteinrichtungAbbrechen()
        speicher.ersteinrichtungUeberspringen()
        // Wie nach Frage 1 vor der Planung (v84, AT6): „Frage 2 von 4“.
        speicher.verschluesselungsfrage = .uebersprungen
        try ablegen("04e-ersteinrichtung-sicherung",
                    ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 680, dunkel: false)
        speicher.ersteinrichtungZuUpdates()
        try ablegen("04f-ersteinrichtung-updates",
                    ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 560, dunkel: false)
        // Die vierte Frage: die Materialliste von 3ducation.org (v71, E176).
        speicher.ersteinrichtungUpdates(erlauben: false)
        try ablegen("04h-ersteinrichtung-materialien",
                    ErsteinrichtungDialog().environment(speicher),
                    breite: 640, hoehe: 560, dunkel: false)
        // Die Nachwahl im Sandbox — mit eigenem Speicher, damit die Vorgabe die
        // übrigen Abbilder nicht verändert.
        let nachwahl = Planungsspeicher(vorschau: planung)
        nachwahl.nachwahlVorgeben(
            zielordner: "/Users/lehrkraft/Library/Mobile Documents/com~apple~CloudDocs/Unterrichtsplanung",
            basis: "/Users/lehrkraft/Unterricht")
        try ablegen("04g-nachwahl", NachwahlDialog().environment(nachwahl),
                    breite: 660, hoehe: 600, dunkel: false)
        // So groß wie das Vorhaben-Blatt (E1136); eröffnet mit „Klassen/Kurse“ (E1133).
        try ablegen("05-klassen", KlassenDialog().environment(speicher),
                    breite: 980, hoehe: 820, dunkel: true)
        // Der übrige Eintrag (E1130, E1122: die Erläuterungen im Kasten), so wie die Leiste ihn zeigt; „Lernende“ hat seit
        // v97 keinen Eintrag mehr in ⌘K, sondern einen Knopf in der Werkzeugleiste (E1258).
        try ablegen("05-klassen-fachfarben", KlassenDialog(bereich: .fachfarben).environment(speicher),
                    breite: 980, hoehe: 820, dunkel: true)
        // Der Stundenplan (3.0.0, B13), hell und dunkel, mit eigenem Speicher: sechs Stunden mit Pausen, ein Eintrag außerhalb
        // des Rasters und einer ohne Uhrzeit. Dazu das Unterblatt für eine Stunde und für eine freie Zeit.
        let stundenplaner = Planungsspeicher(vorschau: planung)
        for (beginn, ende) in [("07:45", "08:30"), ("08:35", "09:20"), ("09:40", "10:25"), ("10:30", "11:15"),
                               ("11:35", "12:20"), ("12:25", "13:10")] {
            stundenplaner.rasterstundeHinzufuegen()
            stundenplaner.stundenzeitSetzen(stundenplaner.planung?.stundenplan.stunden.count ?? 0,
                                            beginn: Uhrzeit(eingabe: beginn), ende: Uhrzeit(eingabe: ende))
        }
        let zeilen = planung.klassen
        for (zeile, tag, stunde, raum) in [(0, Wochentag.dienstag, 1, "204"), (0, .donnerstag, 2, "204"), (2, .montag, 2, "112"),
                                           (2, .mittwoch, 3, "112"), (4, .freitag, 3, "Computerraum"), (4, .montag, 5, ""),
                                           (6, .dienstag, 4, "Chemie 1"), (3, .donnerstag, 6, "")] {
            let neu = stundenplaner.unterrichtsstundeEintragen(klasse: zeilen[zeile].id, tag: tag, lage: .stunde(stunde))
            if let neu, neu.raum != raum {
                var mitRaum = neu
                mitRaum.raum = raum
                stundenplaner.unterrichtsstundeAendern(neu, zu: mitRaum)
            }
        }
        if let frei = stundenplaner.unterrichtsstundeEintragen(klasse: zeilen[12].id, tag: .mittwoch, lage: .ohneUhrzeit) {
            var mitZeit = frei
            mitZeit.lage = .zeit(beginn: Uhrzeit(minuten: 14 * 60 + 15), ende: Uhrzeit(minuten: 15 * 60 + 45))
            mitZeit.raum = "Garten"  // steht unter der Uhrzeit (E2355)
            stundenplaner.unterrichtsstundeAendern(frei, zu: mitZeit)
        }
        if let ohneZeit = stundenplaner.unterrichtsstundeEintragen(klasse: zeilen[1].id, tag: .freitag, lage: .ohneUhrzeit) {
            var mitRaum = ohneZeit
            mitRaum.raum = "204"
            stundenplaner.unterrichtsstundeAendern(ohneZeit, zu: mitRaum)
        }
        // Dienstag, 5. Stunde: in der A-Woche die eine, in der B-Woche die andere Klasse (E2263).
        for (zeile, woche) in [(1, Stundenplan.Wochenwahl.b), (4, .a)] {
            if let neu = stundenplaner.unterrichtsstundeEintragen(klasse: zeilen[zeile].id, tag: .dienstag, lage: .stunde(5)) {
                var mitWoche = neu
                mitWoche.woche = woche
                stundenplaner.unterrichtsstundeAendern(neu, zu: mitWoche)
            }
        }
        for (name, dunkel) in [("05-klassen-stundenplan", false), ("05-klassen-stundenplan-dunkel", true)] {
            // Mit eigenem Grund: Das Abbild trägt keinen Blattgrund, dunkel stünde helle Schrift auf nichts.
            try ablegen(name, KlassenDialog(bereich: .stundenplan).environment(stundenplaner)
                                .background(Color(nsColor: .windowBackgroundColor)),
                        breite: 980, hoehe: 820, dunkel: dunkel)
        }
        for regel in Stundenplan.Wechselregel.allCases {
            stundenplaner.wechselregelWaehlen(regel)
            try ablegen("05-klassen-stundenplan-ende-\(regel)", KlassenDialog(bereich: .stundenplan).environment(stundenplaner),
                        breite: 980, hoehe: 820, dunkel: false, ansEnde: true)
        }
        let abwechselnd = try #require(stundenplaner.planung?.stundenplan.plaene.first?.eintraege.last)
        try ablegen("05b-unterrichtsstunde-woche",
                    UnterrichtsstundeBlatt(wahl: Unterrichtsstundenwahl(eintrag: abwechselnd, plan: 0)).environment(stundenplaner),
                    breite: 460, hoehe: 390, dunkel: false)
        var freiAbwechselnd = abwechselnd
        freiAbwechselnd.lage = .zeit(beginn: Uhrzeit(minuten: 14 * 60 + 15), ende: Uhrzeit(minuten: 15 * 60 + 45))
        try ablegen("05b-unterrichtsstunde-frei-woche",
                    UnterrichtsstundeBlatt(wahl: Unterrichtsstundenwahl(eintrag: freiAbwechselnd, plan: 0)).environment(stundenplaner),
                    breite: 460, hoehe: 526, dunkel: false)
        stundenplaner.wechselregelWaehlen(.keine)
        // Ein zweiter Plan (B10): die Wahl über dem Raster und das Unterblatt mit Erläuterung und mit Warnung.
        let beginn = try #require(stundenplaner.planung?.start)
        for (name, tag) in [("05c-neuer-plan", beginn.plus(tage: 7)), ("05c-neuer-plan-warnung", beginn)] {
            try ablegen(name, NeuerPlanBlatt(vorschlag: tag).environment(stundenplaner), breite: 460, hoehe: 250, dunkel: false)
        }
        stundenplaner.planAnlegen(ab: beginn.plus(tage: 7))
        try ablegen("05-klassen-stundenplan-zwei-plaene", KlassenDialog(bereich: .stundenplan).environment(stundenplaner),
                    breite: 980, hoehe: 820, dunkel: false)
        stundenplaner.widerrufen()
        let eingetragen = stundenplaner.planung?.stundenplan.plaene.first?.eintraege ?? []
        let imRaster = try #require(eingetragen.first)
        try ablegen("05b-unterrichtsstunde",
                    UnterrichtsstundeBlatt(wahl: Unterrichtsstundenwahl(eintrag: imRaster, plan: 0)).environment(stundenplaner),
                    breite: 460, hoehe: 350, dunkel: false)
        let freieZeit = try #require(eingetragen.first { $0.tag == .mittwoch && $0.klasseId == zeilen[12].id })
        try ablegen("05b-unterrichtsstunde-frei",
                    UnterrichtsstundeBlatt(wahl: Unterrichtsstundenwahl(eintrag: freieZeit, plan: 0)).environment(stundenplaner),
                    breite: 460, hoehe: 486, dunkel: false)
        // Mit einer Meldung: Sie steht über den Knöpfen, die Felder darüber bleiben zu sehen (R-BU3-02).
        for (name, eintrag, hoehe) in [("05b-unterrichtsstunde-meldung", imRaster, 350.0),
                                       ("05b-unterrichtsstunde-frei-meldung", freieZeit, 486.0)] {
            stundenplaner.melden("Mehr als 300 regelmäßig wiederkehrende Vorhaben je Plan sind nicht vorgesehen.", .warnung)
            try ablegen(name, UnterrichtsstundeBlatt(wahl: Unterrichtsstundenwahl(eintrag: eintrag, plan: 0)).environment(stundenplaner),
                        breite: 460, hoehe: hoehe, dunkel: false)
        }
        try ablegen("06-ferien", FerienDialog().environment(speicher),
                    breite: 744, hoehe: 700, dunkel: true)
        try ablegen("06b-pruefungen", PruefungsDialog().environment(speicher),
                    breite: 744, hoehe: 700, dunkel: true)
        // Der Sitzplan-Editor in 820 × 700 (v96, E1192), hell — das Abbild hat keinen Blattgrund, dunkel verschwände die
        // Schrift —, im Klartext mit dem Datenschutzhinweis: die Fläche mit und ohne Lehrertisch (dann mit dem Knopf
        // „+ Lehrertisch“ in der Reihe, E1193), die Namensliste einer Klasse ohne Plan und die Bedienung hinter dem ⓘ
        // (E1191). Eigener Speicher, damit das Blatt die übrigen Abbilder nicht verändert. Erfundene Namen.
        let sitzplan = Planungsspeicher(vorschau: planung)
        let mitSitzplan = planung.klassen.filter(\.erlaubtSitzplan)
        let erste = try #require(mitSitzplan.first), zweite = try #require(mitSitzplan.dropFirst().first)
        sitzplan.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: erste.id, namen: [
            "Amira Yilmaz", "Ben Fischer", "Clara Weber", "David Schulz", "Elif Kaya", "Finn Hoffmann", "Greta Wagner",
            "Hannes Becker", "Ida Schröder", "Jonas Neumann", "Karla Schwarz", "Leon Zimmermann", "Mia Braun", "Noah Krüger",
            "Olivia Hartmann", "Paul Lange", "Rosa Krause", "Samuel Lehmann", "Tara Köhler", "Umut Demir", "Vera Huber",
            "Wanda Fuchs", "Yusuf Peters", "Zoe Richter"]))
        sitzplan.sitzplanOeffnen(klasse: erste.id)
        try ablegen("19-sitzplan", SitzplanDialog().environment(sitzplan), breite: 820, hoehe: 700, dunkel: false)
        try flaecheMittig("19-sitzplan")
        sitzplan.sitzplanDialogSchliessen()
        sitzplan.offenerDialog = nil
        var ohneLehrertisch = try #require(sitzplan.sitzplan(fuer: erste.id))
        ohneLehrertisch.lehrertisch = nil
        sitzplan.sitzplanUebernehmen(ohneLehrertisch)
        sitzplan.sitzplanOeffnen(klasse: erste.id)
        try ablegen("19b-sitzplan-ohne-lehrertisch", SitzplanDialog().environment(sitzplan), breite: 820, hoehe: 700,
                    dunkel: false)
        try flaecheMittig("19b-sitzplan-ohne-lehrertisch")
        sitzplan.sitzplanDialogSchliessen()
        sitzplan.offenerDialog = nil
        sitzplan.sitzplanOeffnen(klasse: zweite.id)
        try ablegen("19c-sitzplan-namen", SitzplanDialog().environment(sitzplan), breite: 820, hoehe: 700, dunkel: false)
        // Das Namensfeld nimmt den Platz bis kurz über den Fuß (E1194): mit Datenschutzhinweis gut 400 pt statt der
        // Mindesthöhe 300 — das längste Stück der Linie bei x = 50 pt ist das Feld.
        let namensfeld = try laengster("19c-sitzplan-namen", x: 50)
        print("  Auskunft Abbild 19c: das Namensfeld \(namensfeld) pt hoch (E1194)")
        #expect(namensfeld >= 400, "19c: das Namensfeld \(namensfeld) pt hoch, erwartet ≥ 400 (E1194)")
        sitzplan.sitzplanDialogSchliessen()
        sitzplan.offenerDialog = nil
        // Ohne Datenschutzhinweis, wie bei einer verschlüsselten Planung — dem Regelfall (R-BH4-01): Dort ist Platz frei, die
        // Fläche steht mittig (die beiden `Spacer`), und das Namensfeld nimmt auch den Platz des Hinweises.
        var wiederMitLehrertisch = ohneLehrertisch
        wiederMitLehrertisch.lehrertisch = Sitzplanmasse.lehrertischStart
        sitzplan.sitzplanUebernehmen(wiederMitLehrertisch)
        sitzplan.sitzplanOeffnen(klasse: erste.id)
        try ablegen("19e-sitzplan-ohne-hinweis", SitzplanDialog(ohneDatenschutzhinweis: true).environment(sitzplan),
                    breite: 820, hoehe: 700, dunkel: false)
        try flaecheMittig("19e-sitzplan-ohne-hinweis")
        sitzplan.sitzplanDialogSchliessen()
        sitzplan.offenerDialog = nil
        sitzplan.sitzplanOeffnen(klasse: zweite.id)
        try ablegen("19f-sitzplan-namen-ohne-hinweis", SitzplanDialog(ohneDatenschutzhinweis: true).environment(sitzplan),
                    breite: 820, hoehe: 700, dunkel: false)
        let namensfeldOhne = try laengster("19f-sitzplan-namen-ohne-hinweis", x: 50)
        print("  Auskunft Abbild 19f: das Namensfeld \(namensfeldOhne) pt hoch, mit Hinweis \(namensfeld) pt (E1194)")
        #expect(namensfeldOhne >= namensfeld + 40,
                "19f: das Namensfeld ohne Hinweis \(namensfeldOhne) pt, mit Hinweis \(namensfeld) pt (E1194)")
        sitzplan.sitzplanDialogSchliessen()
        sitzplan.offenerDialog = nil
        try ablegen("19d-sitzplan-bedienung", Sitzplanbedienung(), breite: 368, hoehe: 200, dunkel: false)
        try ablegen("07-einstellungen", EinstellungenDialog().environment(speicher),
                    breite: 780, hoehe: 640, dunkel: true)
        // Die übrigen fünf Einträge (E1118, E1122: die Erläuterungen im Kasten), so wie die Leiste sie zeigt.
        for (name, bereich) in [("sicherungskopie", Einstellungsbereich.sicherungskopie),
                                ("verschluesselung", .verschluesselung), ("updates", .updates),
                                ("3ducation", .materialien), ("stand", .stand)] {
            try ablegen("07-einstellungen-" + name, EinstellungenDialog(bereich: bereich).environment(speicher),
                        breite: 780, hoehe: 640, dunkel: true)
        }
        // Eine geänderte Bezeichnung mit dem Hinweis auf den neuen Namen der Sicherungskopie (E2138).
        speicher.autoexportAktiv = true
        speicher.autoexportOrdner = NSTemporaryDirectory()
        try ablegen("07-einstellungen-bezeichnung", EinstellungenDialog(getippt: "Schuljahr 2027/28").environment(speicher),
                    breite: 780, hoehe: 640, dunkel: false)
        speicher.autoexportAktiv = false
        speicher.autoexportOrdner = ""
        // Das Update-Blatt mit dem erfundenen Release der Probe und die
        // einmalige Frage für bestehende Planungen — beide hell.
        speicher.updateVorgeben(.probe)
        try ablegen("07b-update", UpdateDialog().environment(speicher),
                    breite: 640, hoehe: 640, dunkel: false)
        try ablegen("07c-update-nachfrage", UpdateNachfrageDialog().environment(speicher),
                    breite: 640, hoehe: 520, dunkel: false)
        // Die einmalige Frage nach der Materialliste für bestehende Planungen (v71).
        try ablegen("07d-material-nachfrage", MaterialNachfrageDialog().environment(speicher),
                    breite: 640, hoehe: 520, dunkel: false)
        try ablegen("08-farbwahl",
                    FarbwahlDialog(ziel: .kurs(planung.klassen[0].id)).environment(speicher),
                    breite: 760, hoehe: 520, dunkel: true)
        try ablegen("08b-farbwahl-fach",
                    FarbwahlDialog(ziel: .fach("biologie")).environment(speicher),
                    breite: 760, hoehe: 520, dunkel: false)
        try ablegen("09-hilfe", HilfeDialog().environment(speicher),
                    breite: 680, hoehe: 660, dunkel: true)
        // Die Einrichtung der Verschlüsselung (Schritt 1) und die Freigabe.
        try ablegen("09b-verschluesselung", VerschluesselungDialog().environment(speicher),
                    breite: 744, hoehe: 640, dunkel: true)
        try ablegen("09c-entsperren", EntsperrenDialog().environment(speicher),
                    breite: 620, hoehe: 580, dunkel: false)
        let gesperrt = Planungsspeicher(vorschau: planung)
        gesperrt.entsperrungswegWechseln()
        // Hell wie 09c: Das dunkle Abbild eines gruppierten Formulars bleibt
        // abseits des Bildschirms leer (siehe 09b).
        try ablegen("09d-entsperren-schluessel", EntsperrenDialog().environment(gesperrt),
                    breite: 620, hoehe: 580, dunkel: false)

        let entwurf = VorhabenEntwurf(planung.eintraege[0])
        // So groß wie das Blatt „Lernende“ (AW3-neu). Hell wie 09c: Das dunkle Abbild eines freien Körpers bleibt
        // abseits des Bildschirms weiß auf weiß (O1 der Review AW3-neu) — dunkel zeigen es die Abbilder über die Probe.
        // 10 auf „Material“ mit der Ablagefläche nur für Dateien (E734), 11 auf „Grundlegendes“ — die Namen sagen es (G1-06).
        speicher.vorhabenReiter = .material
        try ablegen("10-vorhaben-material", VorhabenDialog(start: entwurf).environment(speicher),
                    breite: 980, hoehe: 820, dunkel: false)
        speicher.vorhabenReiter = .grundlegendes
        try ablegen("11-vorhaben-grundlegendes", VorhabenDialog(start: entwurf).environment(speicher),
                    breite: 980, hoehe: 820, dunkel: false)
        // „Material von 3ducation.org“ steht unter „Links“ (v71, AW3-neu).
        speicher.vorhabenReiter = .links
        try ablegen("11b-vorhaben-material", VorhabenDialog(start: entwurf).environment(speicher),
                    breite: 980, hoehe: 820, dunkel: false)
        // Die übrigen Reiter — alle sieben Lagen auch hier (AW4), belegt, damit Felder und Kennzeichen zu sehen sind; der
        // Termin bleibt gesperrt: Die Vorschau hat keine offene Lernendenverwaltung.
        var belegt = entwurf
        belegt.kommentar = "Lief gut; die Gruppenarbeit brauchte länger als geplant."
        belegt.pruefung = true
        belegt.pruefungstag = planung.start.montagDerWoche.plus(tage: belegt.woche * 7 + 2)
        belegt.hausaufgabe = true
        belegt.hausaufgabenText = "S. 42, Nr. 3–5"
        for (name, reiter) in [("11c-vorhaben-kommentar", Vorhabenreiter.kommentar), ("11d-vorhaben-pruefung", .pruefung),
                               ("11e-vorhaben-termin", .termin), ("11f-vorhaben-hausaufgabe", .hausaufgabe)] {
            speicher.vorhabenReiter = reiter
            try ablegen(name, VorhabenDialog(start: belegt).environment(speicher), breite: 980, hoehe: 820, dunkel: false)
        }
        speicher.vorhabenReiter = .grundlegendes
        // Das Material-Blatt in seinen Zuständen — mit der Vorlage des Tages,
        // ohne Netz (v71, E179, E181).
        let vorlage = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "Vorlagen/inhalte-2026-12-28.js")
        let katalog = try Materialkatalog.lesen(try Data(contentsOf: vorlage))
        var mitMaterial = entwurf
        // Die erste Kachel „Im Fokus“: Die Website führt sie in zwei Bereichen, unten steht „1 Material hinterlegt.“ (E2434).
        if let erstes = katalog.kategorien(in: .fokus).first?.kacheln.first {
            mitMaterial.links.append(Weblink(titel: erstes.titel, adresse: erstes.adresse))
        }
        // Hell wie 09c: Das dunkle Abbild eines freien Körpers bleibt abseits
        // des Bildschirms ohne Fensterfläche — weiß auf weiß.
        try ablegen("16-material", MaterialDialog(entwurf: .constant(mitMaterial), vorgabe: .geladen(katalog))
                        .environment(speicher), breite: 900, hoehe: 740, dunkel: false)
        try ablegen("16b-material-frage", MaterialDialog(entwurf: .constant(entwurf), vorgabe: .frage)
                        .environment(speicher), breite: 640, hoehe: 520, dunkel: false)
        try ablegen("16c-material-fehlt", MaterialDialog(entwurf: .constant(entwurf), vorgabe: .nichtErreichbar)
                        .environment(speicher), breite: 900, hoehe: 740, dunkel: false)
        // Unlesbar — mit dem Grund in einer Zeile.
        try ablegen("16e-material-unlesbar",
                    MaterialDialog(entwurf: .constant(entwurf),
                                   vorgabe: .unlesbar("Einzelheit in Zeile 12, Spalte 5: eine Zahl mit führender Null — "
                                                      + "JavaScript läse sie anders"))
                        .environment(speicher), breite: 900, hoehe: 740, dunkel: false)
        try ablegen("16d-material-laedt", MaterialDialog(entwurf: .constant(entwurf), vorgabe: .laedt)
                        .environment(speicher), breite: 900, hoehe: 740, dunkel: false)

        // Das Angebot der Tour und eine ihrer Karten.
        try ablegen("14-tour", TourDialog().environment(speicher),
                    breite: 600, hoehe: 460, dunkel: false)
        let tour = Planungsspeicher(vorschau: planung)
        tour.tourBeginnen()
        // Die Karte an der Kurszelle (K3) — hell: Dunkle Offscreen-Abbilder einer Karte kommen weiß (siehe 14b). Der
        // Schritt direkt gesetzt, nicht gezählt: Die Folge der Tour wechselt mit den Fassungen (v97, E1263; BI4-04).
        tour.tourSchritt = .kurszelle
        try ablegen("14c-tourkarte-kurszelle", Tourkarte().environment(tour),
                    breite: 420, hoehe: 340, dunkel: false)
        tour.tourSchritt = .zelle
        tour.tourZelle = "5a, KW 33"
        try ablegen("14b-tourkarte", Tourkarte().environment(tour),
                    breite: 420, hoehe: 260, dunkel: false)

        let tag = Planungsspeicher(vorschau: try heuteplanung())
        try ablegen("12-heute", HeuteDialog().environment(tag),
                    breite: 744, hoehe: 700, dunkel: true)
        try ablegen("13-heute-hell", HeuteDialog().environment(tag),
                    breite: 744, hoehe: 700, dunkel: false)
        // C6: dieselbe Planung ohne Stundenplan, Kästen wie in 2.9.12.
        var ohne = try heuteplanung()
        ohne.stundenplan = Stundenplan()
        try ablegen("13b-heute-ohne-stundenplan", HeuteDialog().environment(Planungsspeicher(vorschau: ohne)),
                    breite: 744, hoehe: 700, dunkel: false)
    }

    /// Für die Tagesliste: dieselbe Planung, so verschoben, dass der heutige
    /// Tag in Woche 1 liegt — sonst zeigte das Bild je nach Kalendertag eine
    /// leere Liste.
    private func heuteplanung() throws -> Planung {
        var planung = try beispielplanung()
        planung.start = Tag.heute.montagDerWoche.plus(tage: -7)
        planung.eintraege.append(Vorhaben(
            id: Kennung.neu("e"), klasseId: planung.klassen[0].id, woche: 1,
            titel: "Bau der Blüte", text: "", erledigt: false, materialien: [], links: [],
            datum: Tag.heute))
        planung.eintraege.append(Vorhaben(
            id: Kennung.neu("e"), klasseId: planung.klassen[4].id, woche: 1,
            titel: "Klassenarbeit: Schleifen", text: "", erledigt: true,
            materialien: [], links: [], pruefung: true, pruefungstag: Tag.heute))
        planung.eintraege.append(Vorhaben(
            id: Kennung.neu("e"), klasseId: planung.klassen[1].id, woche: 1,
            titel: "Korrektur: Vergleichsarbeit", text: "", erledigt: false, materialien: [], links: [],
            datum: Tag.heute, korrektur: true))
        // Montag bis Freitag dasselbe (am Wochenende stehen keine Stunden da): eine Frühzeit, eine Doppelstunde, eine zweite Stunde derselben Klasse, eine ohne Vorhaben.
        let k = planung.klassen.map(\.id)
        planung.stundenplan.stunden = [(465, 510), (515, 560), (580, 625), (630, 675)].map {
            Stundenplan.Stunde(beginn: Uhrzeit(minuten: $0.0), ende: Uhrzeit(minuten: $0.1))
        }
        planung.stundenplan.wechsel = .fortlaufend(ersteAWoche: Tag.heute.montagDerWoche)
        planung.stundenplan.plaene = [Stundenplan.Plan(eintraege: Wochentag.allCases.flatMap { tag in
            [Stundenplan.Eintrag(klasseId: k[0], tag: tag, lage: .stunde(1), raum: "204"),
             Stundenplan.Eintrag(klasseId: k[0], tag: tag, lage: .stunde(2), raum: "204"),
             Stundenplan.Eintrag(klasseId: k[4], tag: tag, lage: .stunde(3), raum: "Computerraum 1"),
             Stundenplan.Eintrag(klasseId: k[0], tag: tag, lage: .stunde(4), raum: "Halle"),
             Stundenplan.Eintrag(klasseId: k[2], tag: tag, lage: .zeit(beginn: Uhrzeit(minuten: 435), ende: Uhrzeit(minuten: 460)))]
        })]
        return planung
    }

    @Test("Der Größtfall — 52 Wochen mal 75 Klassen/Kurse — bleibt zügig")
    func vollausbau() throws {
        var planung = try beispielplanung()
        planung.wochen = Kennwerte.wochenMax
        // 75 Zeilen, in jeder zweiten Woche etwas: 3 900 Zellen.
        while planung.klassen.count < Kennwerte.maxKlassen {
            planung.klassen.append(Klasse(id: Kennung.neu("k"), name: "Z\(planung.klassen.count)",
                                          fach: "Mathematik", notiz: "",
                                          farbe: Farbwelt.ohneFarbe, farbeManuell: false))
        }
        planung.farbenVervollstaendigen()
        for klasse in planung.klassen {
            for woche in stride(from: 0, to: planung.wochen, by: 2) {
                planung.eintraege.append(Vorhaben(
                    id: Kennung.neu("e"), klasseId: klasse.id, woche: woche,
                    titel: "Vorhaben \(woche)", text: "Kurzbeschreibung des Vorhabens.",
                    erledigt: woche % 6 == 0, materialien: [], links: []))
            }
        }
        #expect(planung.eintraege.count >= Kennwerte.maxKlassen * 26)

        // Gemessen wird das Öffnen des Fensters: aufbauen und einmal anordnen.
        // Das Abzeichnen zählt nicht mit — `cacheDisplay` rastert und dauert ein Vielfaches.
        // Die Wanduhr ist eine Uhr; deshalb fährt pruefen.sh diese Prüfung allein und seriell, nie unter fremder Last (E591).
        func anordnungsdauer(_ p: Planung) -> (dauer: TimeInterval, kacheln: Int) {
            let speicher = Planungsspeicher(vorschau: p)
            let ansicht = NSHostingView(rootView: AnyView(
                Hauptansicht()
                    .environment(speicher)
                    .frame(width: 1680, height: 1000)))
            let beginn = Date()
            // Innerhalb der Messung, weil das Vermessen des Rasters zum Öffnen
            // des Fensters gehört; sein Ergebnis liefert zugleich die Kachelzahl.
            let daten = Rasterdaten.bereitstellen(p, stand: speicher.planungsstand,
                                                  breite: CGFloat(speicher.spaltenbreite))
            ansicht.frame = CGRect(x: 0, y: 0, width: 1680, height: 1000)
            ansicht.layoutSubtreeIfNeeded()
            let dauer = Date().timeIntervalSince(beginn)
            let kacheln = daten.zeilen.reduce(0) { summe, zeile in
                summe + zeile.kacheln.values.reduce(0) { $0 + $1.count }
            }
            return (dauer, kacheln)
        }

        var ohne = planung
        ohne.eintraege = []
        let leer = anordnungsdauer(ohne)
        let voll = anordnungsdauer(planung)
        #expect(voll.kacheln == planung.eintraege.count,
                "die Messung muss alle Vorhaben angeordnet haben")

        try ablegen("13-vollausbau",
                    Hauptansicht().environment(Planungsspeicher(vorschau: planung)),
                    breite: 1680, hoehe: 1000, dunkel: true)

        let bericht = "Anordnung Vollausbau: \(String(format: "%.2f", voll.dauer)) s · "
            + "leeres Raster \(String(format: "%.2f", leer.dauer)) s · "
            + "\(planung.eintraege.count) Vorhaben"
        // Gebaut werden nur die sichtbaren Zellen; der Bericht stellt die Zeit
        // des Vollausbaus der des leeren Rasters gegenüber.
        #expect(voll.dauer < 1.0, Comment(rawValue: bericht))
    }

    /// Was gezeichnet wird, muss in die vorausberechnete Höhe passen.
    ///
    /// Daran hängt das ganze Raster: Die Anordnung bekommt ihre Zeilenhöhen aus
    /// `Zellenmass`, **bevor** eine Zelle gebaut ist. Zu knapp gerechnet wird
    /// Inhalt abgeschnitten, zu großzügig klaffen Lücken; geprüft wird deshalb
    /// gegen das, was die Kachel wirklich anordnet.
    @Test("Was die Kachel anordnet, passt in die vorausberechnete Höhe")
    func kachelhoeheTraegt() throws {
        let planung = try beispielplanung()
        let klasse = planung.klassen[0]
        var groesstAbweichung: CGFloat = 0
        var bericht: [String] = []

        for breite in [CGFloat(160), 200, 280, 400] {
            for (nummer, vorhaben) in vergleichsfaelle(klasse: klasse).enumerated() {
                var eigene = planung
                eigene.eintraege = vorhaben
                let daten = Rasterdaten(eigene, stand: nummer, breite: breite)
                for stand in daten.kacheln(zeile: 0, woche: 0) {
                    let ansicht = Kachelansicht(frame: .zero)
                    ansicht.setzen(stand, ton: Farbwelt.ton(klasse.farbe),
                                   angewaehlt: false, griffe: .init())
                    let innen = breite - Zellenmass.polsterZelle * 2
                    ansicht.frame = NSRect(x: 0, y: 0, width: innen, height: stand.hoehe)
                    ansicht.layoutSubtreeIfNeeded()

                    // Gezeichneter Text ist keine Unteransicht — daher `inhaltsende`.
                    let unterkante = max(ansicht.inhaltsende,
                                         ansicht.subviews.map(\.frame.maxY).max() ?? 0)
                    let abweichung = stand.hoehe - unterkante
                    groesstAbweichung = max(groesstAbweichung, abs(abweichung))
                    let zeile = String(format: "Fall %2d bei %.0f pt: %.1f hoch, Inhalt bis %.1f (%+.1f)",
                                       nummer + 1, breite, stand.hoehe, unterkante, abweichung)
                    bericht.append(zeile)
                    #expect(unterkante <= stand.hoehe + 0.5,
                            Comment(rawValue: "ragt hinaus — " + zeile))
                }
            }
        }
        // Zu großzügig ist kein Fehler, aber sichtbar als Leerraum.
        #expect(groesstAbweichung < 6, Comment(rawValue: bericht.joined(separator: "\n")))
    }

    /// Aus dem Zeigerort wird die Einfügestelle: aus einer Bildschirmkoordinate
    /// das Vorhaben, vor dem eingesetzt wird.
    @Test("Die Einfügestelle folgt der Mitte der Kacheln")
    func einfuegestelle() throws {
        var planung = try beispielplanung()
        let klasse = planung.klassen[0]
        planung.eintraege = (1...3).map { nummer in
            Vorhaben(id: "e\(nummer)", klasseId: klasse.id, woche: 0,
                     titel: "Vorhaben \(nummer)", text: "", erledigt: false,
                     materialien: [], links: [])
        }
        let breite: CGFloat = 280
        let daten = Rasterdaten(planung, stand: 1, breite: breite)
        let koerper = Zellenkoerper(frame: .zero)
        koerper.setzen(daten: daten, zeile: 0, woche: 0, angewaehlt: false,
                       auswahl: [], treffer: nil, griffe: .init())
        koerper.frame = NSRect(x: 0, y: 0, width: breite, height: daten.zeilen[0].hoehe)
        koerper.layoutSubtreeIfNeeded()

        let kacheln = koerper.subviews.compactMap { $0 as? Kachelansicht }
        #expect(kacheln.count == 3)

        #expect(koerper.einfuegestelle(bei: NSPoint(x: 10, y: kacheln[0].frame.minY + 1)).vorId
                == "e1")
        #expect(koerper.einfuegestelle(bei: NSPoint(x: 10, y: kacheln[0].frame.maxY - 1)).vorId
                == "e2")
        let unten = koerper.einfuegestelle(bei: NSPoint(x: 10, y: kacheln[2].frame.maxY + 5))
        #expect(unten.vorId == nil)
        #expect(unten.stelle == 3)
    }

    /// Die Zellenhöhe trägt alle Kacheln samt Abständen und Fußzeile.
    @Test("Die Zellenhöhe trägt ihre Kacheln")
    func zellenhoeheTraegt() throws {
        let planung = try beispielplanung()
        let klasse = planung.klassen[0]
        for breite in [CGFloat(160), 280, 400] {
            for vorhaben in vergleichsfaelle(klasse: klasse) {
                var eigene = planung
                eigene.eintraege = vorhaben
                let daten = Rasterdaten(eigene, stand: 0, breite: breite)
                let staende = daten.kacheln(zeile: 0, woche: 0)
                let gebraucht = Zellenmass.polsterZelle * 2
                    + staende.reduce(CGFloat(0)) { $0 + $1.hoehe }
                    + Zellenmass.abstandKacheln * CGFloat(staende.count + 1)
                    + Zellenmass.hoeheFuss
                let zeilenhoehe = daten.zeilen[0].hoehe
                #expect(zeilenhoehe >= gebraucht - 0.5,
                        "Zeile \(zeilenhoehe) pt trägt \(gebraucht) pt Inhalt nicht")
            }
        }
    }

    /// Kacheln, die die Höhe auf jede mögliche Weise wachsen lassen.
    private func vergleichsfaelle(klasse: Klasse) -> [[Vorhaben]] {
        func machen(_ titel: String, _ text: String, _ mat: Int, _ links: Int,
                    erledigt: Bool = false, pruefung: Bool = false,
                    datum: Tag? = nil, dringend: Bool = false, korrektur: Bool = false) -> Vorhaben {
            Vorhaben(id: Kennung.neu("e"), klasseId: klasse.id, woche: 0,
                     titel: titel, text: text, erledigt: erledigt,
                     materialien: (0..<mat).map { Material(titel: "AB \($0).pdf",
                                                           pfad: "Ordner/AB \($0).pdf") },
                     links: (0..<links).map { Weblink(titel: "3ducation.org",
                                                      adresse: "https://3ducation.org/\($0)") },
                     pruefung: pruefung,
                     pruefungstag: pruefung ? Tag(iso: "2026-08-12") : nil,
                     datum: datum, dringend: dringend, korrektur: korrektur)
        }
        let tag = Tag(iso: "2026-08-13")
        let lang = "Kompetenzen, Stundenverlauf und Differenzierung — eine Beschreibung, "
            + "die über mehrere Zeilen läuft und deshalb umgebrochen wird."
        return [
            [machen("Kurz", "", 0, 0)],
            [machen("Ein deutlich längerer Titel, der über mehrere Zeilen umbricht", "", 0, 0)],
            [machen("Kurz", "Eine Zeile.", 0, 0)],
            [machen("Kurz", lang, 0, 0)],
            [machen("Kurz", "", 1, 0)],
            [machen("Kurz", "", 0, 1)],
            [machen("Kurz", "Kurzbeschreibung des Vorhabens.", 1, 1)],
            [machen("Kurz", lang, 3, 3)],
            [machen("Kurz", lang, 5, 5)],
            [machen("Erstes", "Kurz.", 1, 0), machen("Zweites", "Kurz.", 0, 1, erledigt: true)],
            [machen("Eins", lang, 2, 1), machen("Zwei", "", 0, 0), machen("Drei", "Kurz.", 1, 1)],
            [machen("Mit Datum", "Kurz.", 0, 0, datum: tag)],
            [machen("Dringlich", lang, 1, 1, dringend: true)],
            [machen("Prüfung und Datum", "Kurz.", 1, 0, pruefung: true, datum: tag,
                    dringend: true)],
            [machen("Korrektur", "", 0, 0, korrektur: true)],
            [machen("Korrektur mit Datum, dringlich", lang, 1, 1, datum: tag, dringend: true, korrektur: true)],
        ]
    }

    /// Ein Handgriff im Raster muss sofort sichtbar werden. Gemessen wird die
    /// Rechenzeit des Hauptstrangs zwischen Klick und fertigem Bild, nicht die
    /// Anordnung allein — SwiftUI erledigt einen Teil erst im Ablaufring.
    /// pruefen.sh fährt diese Prüfung allein und seriell, nie unter fremder Last (E553).
    @Test("Eine Zelle freizuschalten wird sofort sichtbar")
    func handgriffsdauer() throws {
        let planung = try grosseplanung()
        let speicher = Planungsspeicher(vorschau: planung)

        let ansicht = NSHostingView(rootView: AnyView(
            Hauptansicht().environment(speicher).frame(width: 1680, height: 1000)))
        ansicht.frame = CGRect(x: 0, y: 0, width: 1680, height: 1000)
        let fenster = NSWindow(contentRect: ansicht.frame,
                               styleMask: [.borderless], backing: .buffered, defer: false)
        fenster.contentView = ansicht
        fenster.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        fenster.orderFrontRegardless()
        ansicht.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))  // E145: Uhr (Messung) — Anordnung vor der Messung der Rechenzeit

        let wochen = planung.wochenListe
        let klasse = planung.klassen[3].id
        let vorher = rechenzeit()
        let handgriffe = 8
        for stelle in 0..<handgriffe {
            speicher.zelleFreiSchalten(klasse: klasse, woche: wochen[stelle * 3])
            ansicht.layoutSubtreeIfNeeded()
            fenster.displayIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))  // E145: Uhr (Messung) — Rechenzeit: ein Durchlauf der Ereignisschleife je Handgriff
        }
        let dauer = (rechenzeit() - vorher) / Double(handgriffe)

        fenster.orderOut(nil)
        fenster.contentView = nil

        let bericht = String(format: "Handgriff im Raster: %.0f ms im Hauptstrang "
                             + "(%d Kurse, %d Wochen, %d Vorhaben)", dauer * 1000,
                             planung.klassen.count, planung.wochen,
                             planung.eintraege.count)
        // Unter 100 ms wirkt ein Handgriff unmittelbar; prozessweit gemessen 18 ms,
        // der Hauptstrang allein bleibt darunter. Die Schranke schlägt an, wenn
        // wieder das ganze Raster durchgerechnet wird.
        #expect(dauer < 0.1, Comment(rawValue: bericht))
    }

    /// Die Rechenzeit des **Hauptstrangs**, nicht die des Prüfprozesses.
    ///
    /// `getrusage(RUSAGE_SELF)` summiert alle Stränge: Was die nebenläufig
    /// gefahrenen Suiten im Messfenster rechnen, landete sonst im Messwert —
    /// nachgestellt ergaben zwei rechnende Fremdstränge über 0,4 s Wartezeit
    /// +102 ms je Handgriff. Während des Ablaufrings wartet der Hauptstrang
    /// und verbraucht dabei nichts; gezählt wird also genau die Arbeit, die
    /// der Handgriff auslöst.
    private func rechenzeit() -> Double {
        var angabe = thread_basic_info()
        var anzahl = mach_msg_type_number_t(
            MemoryLayout<thread_basic_info_data_t>.size / MemoryLayout<natural_t>.size)
        // Jeder Aufruf holt ein eigenes Senderecht; ohne Rückgabe liefe der
        // Port-Zähler des Hauptstrangs mit jeder Messung weiter hoch.
        let strang = mach_thread_self()
        defer { mach_port_deallocate(mach_task_self_, strang) }
        let ergebnis = withUnsafeMutablePointer(to: &angabe) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(anzahl)) {
                thread_info(strang, thread_flavor_t(THREAD_BASIC_INFO), $0, &anzahl)
            }
        }
        guard ergebnis == KERN_SUCCESS else { return 0 }
        let nutzer = angabe.user_time
        let system = angabe.system_time
        return Double(nutzer.seconds) + Double(nutzer.microseconds) / 1e6
            + Double(system.seconds) + Double(system.microseconds) / 1e6
    }

    /// Der Größtfall: volle 52 Wochen, alle Zeilen, in jeder zweiten Woche etwas.
    private func grosseplanung() throws -> Planung {
        var planung = try beispielplanung()
        planung.wochen = Kennwerte.wochenMax
        while planung.klassen.count < Kennwerte.maxKlassen {
            planung.klassen.append(Klasse(id: Kennung.neu("k"), name: "Z\(planung.klassen.count)",
                                          fach: "Mathematik", notiz: "",
                                          farbe: Farbwelt.ohneFarbe, farbeManuell: false))
        }
        planung.farbenVervollstaendigen()
        for klasse in planung.klassen {
            for woche in stride(from: 0, to: planung.wochen, by: 2) {
                planung.eintraege.append(Vorhaben(
                    id: Kennung.neu("e"), klasseId: klasse.id, woche: woche,
                    titel: "Vorhaben \(woche)", text: "Kurzbeschreibung des Vorhabens.",
                    erledigt: woche % 6 == 0,
                    materialien: [Material(titel: "AB.pdf", pfad: "Material/AB.pdf")],
                    links: [Weblink(titel: "3ducation.org", adresse: "https://3ducation.org/")]))
            }
        }
        return planung
    }

    /// Zeichnet wie `ablegen`, gibt den Abzug aber zum Nachmessen heraus.
    private func abzug(_ bild: some View, breite: CGFloat, hoehe: CGFloat)
        throws -> NSBitmapImageRep {
        let anwendung = NSApplication.shared
        if anwendung.activationPolicy() != .accessory {
            anwendung.setActivationPolicy(.accessory)
        }
        let ansicht = NSHostingView(rootView: AnyView(bild.frame(width: breite, height: hoehe)))
        ansicht.appearance = NSAppearance(named: .aqua)
        ansicht.frame = CGRect(x: 0, y: 0, width: breite, height: hoehe)

        let fenster = NSWindow(contentRect: ansicht.frame,
                               styleMask: [.borderless], backing: .buffered, defer: false)
        fenster.appearance = ansicht.appearance
        fenster.contentView = ansicht
        fenster.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        fenster.orderFrontRegardless()
        ansicht.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))  // E145: Uhr (Abbild) — Anordnung für ein Abbild abwarten
        fenster.displayIfNeeded()

        let bitmuster = try #require(ansicht.bitmapImageRepForCachingDisplay(in: ansicht.bounds))
        ansicht.cacheDisplay(in: ansicht.bounds, to: bitmuster)
        fenster.orderOut(nil)
        fenster.contentView = nil
        return bitmuster
    }

    /// Zwei aufeinanderfolgende `.background` stapeln nach hinten: Stünde die
    /// deckende Fensterfläche vor der Tönung, wäre die Kursfarbe im Kopf nicht
    /// zu sehen. Gemessen statt beteuert.
    @Test("Die Kursfarbe tönt den Klassenkopf sichtbar")
    func kursfarbeImKopf() throws {
        func flaeche(_ ton: String) throws -> NSColor {
            let planung = Planung.leer(
                titel: "Farbe", start: try #require(Tag(iso: "2026-08-10")), wochen: 4,
                basis: "", klassen: [], fachfarben: [:])
            let speicher = Planungsspeicher(vorschau: planung)
            let klasse = Klasse(id: "k1", name: "5a", fach: "", notiz: "",
                                farbe: try #require(Farbwelt.stelle(ton)), farbeManuell: true)
            let bild = Klassenkopf(klasse: klasse).environment(speicher)
            let abzug = try abzug(bild, breite: 200, hoehe: 90)
            // Unten rechts: abseits von Schrift, Farbstreifen und Trennlinien.
            return try #require(abzug.colorAt(x: abzug.pixelsWide - 20,
                                              y: abzug.pixelsHigh - 20)?
                .usingColorSpace(.sRGB))
        }

        let rot = try flaeche("rot-mittel")
        let blau = try flaeche("blau-mittel")
        #expect(rot.redComponent > rot.blueComponent + 0.01)
        #expect(blau.blueComponent > blau.redComponent + 0.01)
    }

    /// Vier Zeilen je Klasse, immer — gesetzt oder als Angebot (E34, E662); mit
    /// Sitzplan trägt die dritte das Stuhl-Symbol, die vierte die Leistungsdokumentation
    /// (an „10c“ gesetzt, Z-AX6-08). Beide Darstellungen.
    @Test("Die Kurszelle zeigt vier Zeilen — gesetzt oder als Angebot, hell und dunkel")
    func kurszelle() throws {
        let ohne = Klasse(id: "k1", name: "5a", fach: "Biologie", notiz: "",
                          farbe: 0, farbeManuell: false)
        var eine = Klasse(id: "k2", name: "K6a", fach: "Informatik", notiz: "Raum 204",
                          farbe: 4, farbeManuell: false)
        eine.verwaltung = "Noten/K6a.numbers"
        var alle = Klasse(id: "k3", name: "10c", fach: "Chemie", notiz: "",
                          farbe: 8, farbeManuell: false)
        alle.verwaltung = "Noten/10c.numbers"
        alle.curriculum = "Chemie/Lehrplan-10.pdf"
        alle.leistungsdokumentation = "Noten/10c-Leistungen.numbers"
        let planung = Planung.leer(titel: "Kurszelle", start: try #require(Tag(iso: "2026-08-10")),
                                   wochen: 4, basis: "", klassen: [ohne, eine, alle], fachfarben: [:])
        let speicher = Planungsspeicher(vorschau: planung)
        speicher.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: "k3", namen: ["Amira Yilmaz", "Ben Fischer"]))
        #expect(speicher.sitzplan(fuer: "k3") != nil)

        let hoehen = planung.klassen.map { max(Masse.zelleMinHoehe, Zellenmass.kopfhoehe($0)) }
        let bild = VStack(spacing: 0) {
            ForEach(Array(planung.klassen.enumerated()), id: \.element.id) { stelle, klasse in
                Klassenkopf(klasse: klasse)
                    .frame(width: Masse.spalteKlasse, height: hoehen[stelle])
            }
        }
        .environment(speicher)
        for dunkel in [true, false] {
            try ablegen(dunkel ? "15-kurszelle-dunkel" : "15b-kurszelle-hell", bild,
                        breite: Masse.spalteKlasse, hoehe: hoehen.reduce(0, +), dunkel: dunkel)
        }
    }

    /// Eine Zeile, fünf Wochen: gewöhnlich, Prüfung, Korrektur, Korrektur und
    /// dringlich, Korrektur mit festem Datum — nebeneinander, damit sich Bezug
    /// und Unterschied auf einen Blick zeigen.
    private func korrekturplanung() throws -> Planung {
        var planung = Planung.leer(
            titel: "Merkmal Korrektur", start: Tag.heute.montagDerWoche.plus(tage: -7), wochen: 6,
            basis: "", klassen: Standardkurse.aufbauen([("8b", "Chemie"), ("9a", "Biologie")]), fachfarben: [:])
        let k = planung.klassen[0].id
        func vorhaben(_ woche: Int, _ titel: String, _ text: String = "") -> Vorhaben {
            Vorhaben(id: Kennung.neu("e"), klasseId: k, woche: woche, titel: titel, text: text,
                     erledigt: false, materialien: [], links: [])
        }
        var pruefung = vorhaben(1, "Klassenarbeit: Stoffe und ihre Eigenschaften")
        pruefung.pruefung = true
        pruefung.pruefungstag = Tag.heute
        var korrektur = vorhaben(2, "Klassenarbeit korrigieren", "Erwartungshorizont, Notenspiegel.")
        korrektur.korrektur = true
        var eilig = vorhaben(3, "Test korrigieren")
        eilig.korrektur = true
        eilig.dringend = true
        var mitDatum = vorhaben(4, "Rückgabe und Berichtigung")
        mitDatum.korrektur = true
        mitDatum.datum = Tag.heute.montagDerWoche.plus(tage: 23)
        var heute = vorhaben(1, "Lernstandserhebung korrigieren")
        heute.korrektur = true
        heute.datum = Tag.heute
        planung.eintraege = [vorhaben(0, "Dichte bestimmen", "Überlaufgefäß, Waage."), pruefung, heute,
                             korrektur, eilig, mitDatum]
        return planung
    }

    @Test("Das Merkmal Korrektur zeichnet sich — im Raster, im Dialog, in der Tagesliste, im Druck")
    func korrektur() throws {
        let planung = try korrekturplanung()
        for dunkel in [true, false] {
            let speicher = Planungsspeicher(vorschau: planung)
            speicher.erscheinung = dunkel ? .dunkel : .hell
            try ablegen(dunkel ? "17-korrektur-raster-dunkel" : "17b-korrektur-raster-hell",
                        Hauptansicht().environment(speicher), breite: 1480, hoehe: 520, dunkel: dunkel)
        }
        let speicher = Planungsspeicher(vorschau: planung)
        let korrektur = try #require(planung.eintraege.first { $0.korrektur && !$0.dringend && $0.datum == nil })
        let pruefung = try #require(planung.eintraege.first { $0.pruefung })
        try ablegen("17c-vorhaben-korrektur", VorhabenDialog(start: VorhabenEntwurf(korrektur)).environment(speicher),
                    breite: 980, hoehe: 820, dunkel: false)
        // Bei einer Prüfung ist „Als Korrektur kennzeichnen“ gesperrt — auf „Grundlegendes“ (AW3-neu, Z-AW3n-02).
        try ablegen("17d-vorhaben-pruefung-gesperrt", VorhabenDialog(start: VorhabenEntwurf(pruefung)).environment(speicher),
                    breite: 980, hoehe: 820, dunkel: false)
        try ablegen("17e-heute-korrektur", HeuteDialog().environment(speicher),
                    breite: 744, hoehe: 520, dunkel: false)
        try ablegen("17f-druck-korrektur", Druckansicht(planung: planung),
                    breite: Druckansicht.breite(planung), hoehe: 420, dunkel: false)
    }

    /// Eine Zeile Chemie, eine Zeile in Blau: gewöhnlich, Vorbereitung dringlich, Vorbereitung, Vorbereitung heute,
    /// Prüfung, Vorbereitung mit Datum, Korrektur — und im blauen Kurs Vorbereitungen gegen die Fachfarbe (E1078) und
    /// ein erledigter Termin (der Haken auf der Titelzeile, E1082).
    private func vorbereitungsplanung() throws -> Planung {
        var planung = Planung.leer(
            titel: "Merkmal Vorbereitung", start: Tag.heute.montagDerWoche.plus(tage: -7), wochen: 6,
            basis: "", klassen: Standardkurse.aufbauen([("8b", "Chemie"), ("9a", "Physik")]), fachfarben: [:])
        planung.klassen[1].farbe = try #require(Farbwelt.toene.firstIndex { $0.grundfarbe == "blau" })
        planung.klassen[1].farbeManuell = true
        let k = planung.klassen[0].id, blau = planung.klassen[1].id
        func vorhaben(_ klasse: String, _ woche: Int, _ titel: String, _ text: String = "") -> Vorhaben {
            Vorhaben(id: Kennung.neu("e"), klasseId: klasse, woche: woche, titel: titel, text: text,
                     erledigt: false, materialien: [], links: [])
        }
        var eilig = vorhaben(k, 0, "Versuch vorbereiten")
        eilig.vorbereitung = true
        eilig.dringend = true
        var vorbereitung = vorhaben(k, 1, "Klassenarbeit vorbereiten", "Aufgaben, Erwartungshorizont.")
        vorbereitung.vorbereitung = true
        var heute = vorhaben(k, 1, "Stationenlernen vorbereiten")
        heute.vorbereitung = true
        heute.dringend = true
        heute.datum = Tag.heute
        var pruefung = vorhaben(k, 2, "Klassenarbeit: Stoffe und ihre Eigenschaften")
        pruefung.pruefung = true
        pruefung.pruefungstag = Tag.heute.montagDerWoche.plus(tage: 9)
        var mitDatum = vorhaben(k, 4, "Exkursion vorbereiten")
        mitDatum.vorbereitung = true
        mitDatum.datum = Tag.heute.montagDerWoche.plus(tage: 23)
        var korrektur = vorhaben(k, 3, "Klassenarbeit korrigieren")
        korrektur.korrektur = true
        var imBlauen = vorhaben(blau, 1, "Schülerversuch Pendel vorbereiten")
        imBlauen.vorbereitung = true
        var imBlauenEilig = vorhaben(blau, 2, "Messreihe vorbereiten")
        imBlauenEilig.vorbereitung = true
        imBlauenEilig.dringend = true
        var termin = vorhaben(blau, 3, "Elterngespräch")
        termin.termin = "m-1"
        termin.terminzeit = "07:45"
        termin.erledigt = true
        planung.eintraege = [vorhaben(k, 0, "Dichte bestimmen", "Überlaufgefäß, Waage."), eilig, vorbereitung, heute,
                             pruefung, mitDatum, korrektur, imBlauen, imBlauenEilig, termin]
        return planung
    }

    @Test("Das Merkmal Vorbereitung zeichnet sich — Raster hell, dunkel, angewählt; Dialog; Tagesliste; Druck; Kurzanleitung")
    func vorbereitung() throws {
        let planung = try vorbereitungsplanung()
        for dunkel in [true, false] {
            let speicher = Planungsspeicher(vorschau: planung)
            speicher.erscheinung = dunkel ? .dunkel : .hell
            try ablegen(dunkel ? "18-vorbereitung-raster-dunkel" : "18b-vorbereitung-raster-hell",
                        Hauptansicht().environment(speicher), breite: 1480, hoehe: 600, dunkel: dunkel)
        }
        let gewaehlt = try #require(planung.eintraege.first { $0.vorbereitung && !$0.dringend && $0.datum == nil
                                                             && $0.klasseId == planung.klassen[0].id })
        let angewaehlt = Planungsspeicher(vorschau: planung)
        angewaehlt.anwaehlen(vorhaben: gewaehlt.id)
        try ablegen("18c-vorbereitung-angewaehlt", Hauptansicht().environment(angewaehlt),
                    breite: 1480, hoehe: 600, dunkel: false)
        let speicher = Planungsspeicher(vorschau: planung)
        try ablegen("18d-vorhaben-vorbereitung", VorhabenDialog(start: VorhabenEntwurf(gewaehlt)).environment(speicher),
                    breite: 980, hoehe: 820, dunkel: false)
        // Bei einer Korrektur ist „Als Vorbereitung kennzeichnen“ gesperrt (E1075).
        let korrektur = try #require(planung.eintraege.first { $0.korrektur })
        try ablegen("18e-vorhaben-korrektur-gesperrt",
                    VorhabenDialog(start: VorhabenEntwurf(korrektur)).environment(speicher),
                    breite: 980, hoehe: 820, dunkel: false)
        try ablegen("18f-heute-vorbereitung", HeuteDialog().environment(speicher), breite: 744, hoehe: 520, dunkel: false)
        try ablegen("18g-druck-vorbereitung", Druckansicht(planung: planung),
                    breite: Druckansicht.breite(planung), hoehe: 520, dunkel: false)
        try ablegen("18h-kurzanleitung", HilfeDialog().environment(speicher), breite: 760, hoehe: 900, dunkel: false)
    }

    @Test("Die Druckfassung zeichnet sich")
    func druckfassung() throws {
        var planung = try beispielplanung()
        planung.wochen = 6
        planung.eintraege.removeAll { $0.woche >= 6 }
        try ablegen("12-druck", Druckansicht(planung: planung),
                    breite: Druckansicht.breite(planung), hoehe: 1400, dunkel: false)
    }
}
