// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import Foundation
import Testing

@testable import Unterrichtsplanung

// ── Gesamtreview zu 2.9.7 (BO9, Vorlagen Q bis U) ───────────────────────────────────────────────────────────────
// Die Abhilfe einer Schreibsperre nur bei zu großer Planung (W2-09, E1782), die Lesezeichen im Blatt „Verschlüsselung“
// ohne Zusage eines Neustarts bei einer Sperre aus einer neueren Fassung (W2-01, E1783), mit den Folgen wie in der
// Meldung, auch in den Einstellungen (S2, S3, E1805, E1806), dort und im Blatt mit dem Aufheben (U2, E1816), neue
// Wortlaute aus Q5 (E1786–E1789, E1792) und aus Q7 (b) (E1801–E1803). Sätze, die kein Prüfstand zeigt, am Quelltext
// und im ganzen Wortlaut.

@Suite("Gesamtreview 2.9.7: Abhilfe nur bei zu großer Planung, Lesezeichen ohne Zusage eines Neustarts, Wortlaute aus Q5 und Q7")
@MainActor
struct GesamtreviewV103Pruefungen {

    @Test("W2-09 (E1782): Nur die Planung über der Schreibgrenze gilt als Sperre wegen der Größe, die übrigen Störungen nicht")
    func sperreWegenGroesse() {
        #expect(Sicherungsdienst.Stoerung.zuGross(40 * 1024 * 1024).wegenGroesse)
        let andere: [Sicherungsdienst.Stoerung] = [.schreiben, .uebergangOffen("die Marke fehlt"), .form("Klartext"),
                                                   .formUnklar("keine Berechtigung"),
                                                   .formUnbrauchbar("Der verschlüsselte Behälter ist beschädigt.")]
        for stoerung in andere {
            #expect(!stoerung.wegenGroesse, "\(stoerung)")
        }
    }

    @Test("W2-09 (E1782): Beide Blätter nennen „Abhilfe: …“ nur bei einer Sperre wegen der Größe")
    func abhilfeNurBeiGroesse() throws {
        let abhilfe = "\"Abhilfe: Beschreibungen und Kommentare kürzen oder Vorhaben entfernen. \""
        // Vorn an „(“ verankert: Eine verneinte Bedingung („!speicher.…“) träfe das Muster nicht (ZR-BO9N-04, E1807).
        let muster = #"\(\s*speicher\.sicherung\.sperreWegenGroesse\s*\?\s*"#
            + NSRegularExpression.escapedPattern(for: abhilfe) + #"\s*:\s*"# + "\"\""
        for pfad in ["Oberflaeche/Dialoge/ErsteinrichtungDialog.swift", "Oberflaeche/Dialoge/VerschluesselungDialog.swift"] {
            let code = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle(pfad))
            #expect(code.components(separatedBy: "Abhilfe:").count == 2, "\(pfad): die Abhilfe genau einmal")
            #expect(code.range(of: muster, options: .regularExpression) != nil, "\(pfad): nur bei einer Sperre wegen der Größe")
        }
    }

    @Test("W2-01, S2, S3, U2 (E1783, E1805, E1806, E1816): Das Blatt „Verschlüsselung“ nennt bei gesperrten Lesezeichen die Folgen wie die Meldung, mit dem Aufheben")
    func lesezeichenImBlatt() throws {
        let pfad = "Oberflaeche/Dialoge/VerschluesselungDialog.swift"
        let anfangOderNil = try HuelltabellePruefungen.satz(pfad, ab: "Der Behälter der Lesezeichen bleibt unangetastet")
        let anfang = try #require(anfangOderNil)
        #expect(anfang == #"Der Behälter der Lesezeichen bleibt unangetastet\(grund.alsGrund). "#, Comment(rawValue: anfang))
        let sonstOderNil = try HuelltabellePruefungen.satz(pfad, ab: "Bis die App den Behälter bei einem späteren Start")
        let sonst = try #require(sonstOderNil)
        #expect(sonst == "Bis die App den Behälter bei einem späteren Start lesen oder beiseitelegen "
                + "kann, öffnet sie keine Materialien außerhalb ihres Containers und schreibt keine Sicherungskopie.", Comment(rawValue: sonst))
        let neuereOderNil = try HuelltabellePruefungen.satz(pfad, ab: "Die App öffnet keine Materialien außerhalb")
        let neuere = try #require(neuereOderNil)
        #expect(neuere == "Die App öffnet keine Materialien außerhalb ihres Containers und schreibt keine Sicherungskopie.",
                Comment(rawValue: neuere))
        let aufhebenOderNil = try HuelltabellePruefungen.satz(pfad, ab: " Nach dem Aufheben der Verschlüsselung")
        let aufheben = try #require(aufhebenOderNil)
        #expect(aufheben == " Nach dem Aufheben der Verschlüsselung lassen sich Ordner wieder wählen, aber die App kennt "
                + "die im Behälter gemerkten Ordner dann nicht mehr.", Comment(rawValue: aufheben))
        let code = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle(pfad))
        // Hinter der Weiche, also in beiden Fällen (U2, E1816).
        #expect(code.range(of: #""Sicherungskopie\."\)\s*\+\s*" Nach dem Aufheben der Verschlüsselung"#,
                           options: .regularExpression) != nil, "der Satz zum Aufheben gilt in beiden Fällen")
        // Vorn an „(“ verankert wie das Muster der Abhilfe (ZR-BO9N-04, E1807).
        #expect(code.range(of: #"\(\s*speicher\.zugriff\.sperreAusNeuererFassung\s*\?\s*"Die App öffnet keine Materialien"#,
                           options: .regularExpression) != nil, "aus einer neueren Fassung ohne Zusage (H12, E1739)")
        #expect(!code.contains("Bis der nächste Start ihn liest") && !code.contains("beim nächsten Start lesen kann"),
                "die alten Formen sind fort")
        #expect(!code.contains("keine Orte außerhalb"), "die Folgesätze wie in der Meldung (S2, E1805)")
    }

    @Test("S3, U2 (E1806, E1816): Die Zeile „Lesezeichen“ der Einstellungen nennt bei gesperrten Lesezeichen beide Wege eines späteren Starts und das Aufheben")
    func lesezeichenInDenEinstellungen() throws {
        let pfad = "Oberflaeche/Dialoge/WeitereDialoge.swift"
        let satzOderNil = try HuelltabellePruefungen.satz(pfad, ab: " Die App kann den Behälter der Lesezeichen erst")
        let satz = try #require(satzOderNil)
        #expect(satz == " Die App kann den Behälter der Lesezeichen erst bei einem späteren Start lesen oder beiseitelegen.", Comment(rawValue: satz))
        let code = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle(pfad))
        #expect(code.range(of: #"\(\s*speicher\.zugriff\.sperreAusNeuererFassung\s*\?\s*""\s*:\s*" Die App kann den Behälter"#,
                           options: .regularExpression) != nil, "aus einer neueren Fassung kein Satz zum Start (H12, E1739)")
        #expect(!code.contains("liest die Lesezeichen erst beim nächsten Start"), "die alte Form ist fort")
        let aufhebenOderNil = try HuelltabellePruefungen.satz(pfad, ab: " Nach dem Aufheben der Verschlüsselung")
        let aufheben = try #require(aufhebenOderNil)
        #expect(aufheben == " Nach dem Aufheben der Verschlüsselung lassen sich Ordner wieder wählen, aber die App kennt "
                + "die im Behälter gemerkten Ordner dann nicht mehr.", Comment(rawValue: aufheben))
        // Hinter der Weiche, also in beiden Fällen (U2, E1816).
        #expect(code.range(of: #""beiseitelegen\."\)\s*\+\s*" Nach dem Aufheben der Verschlüsselung"#,
                           options: .regularExpression) != nil, "der Satz zum Aufheben gilt in beiden Fällen")
    }

    @Test("Q5.1–Q5.3 (E1786–E1788): Archiv, Kopie der Lernendenverwaltung und Schuljahreswechsel im ganzen Wortlaut")
    func wortlauteAmQuelltext() throws {
        let archivOderNil = try HuelltabellePruefungen.satz("Oberflaeche/Dialoge/ArchivAnsicht.swift",
                                                            ab: "Das Archiv lässt sich nicht lesen")
        let archiv = try #require(archivOderNil)
        #expect(archiv == #"Das Archiv lässt sich nicht lesen\(grund.alsGrund). Das Archiv bleibt unangetastet."#,
                Comment(rawValue: archiv))
        let kopieOderNil = try HuelltabellePruefungen.satz("Speicher/Planungsspeicher+Lernende.swift",
                                                           ab: " Diese Kopie ist kein überholter Stand")
        let kopie = try #require(kopieOderNil)
        #expect(kopie == #" Diese Kopie ist kein überholter Stand, sondern ließ sich nicht öffnen \(art) und kann die "#
                + "einzige Fassung dieser Daten sein.", Comment(rawValue: kopie))
        let wechselOderNil = try HuelltabellePruefungen.satz("Speicher/Planungsspeicher+Jahreswechsel.swift",
                                                             ab: "Die App hat noch nicht alle Dateien des Schuljahreswechsels")
        let wechsel = try #require(wechselOderNil)
        // Seit 2.9.8 verbindet der Satz „Schuljahreswechsel“ und „Übergang“ (RS-C8, A22, E1880).
        #expect(wechsel == #"Die App hat noch nicht alle Dateien des Schuljahreswechsels eingesetzt\(grund.alsGrund). Bis "#
                + "dieser Übergang eingesetzt ist, ruht die Autosicherung. Die App versucht es bei jedem Schreiben erneut "
                + "und vollendet den Übergang spätestens beim nächsten Start.", Comment(rawValue: wechsel))
    }

    @Test("Q5.4 (E1789): Ein offener Übergang — „Bis der Übergang eingesetzt ist“ trägt den Bezug auch nach einem Grund als eigenem Satz")
    func uebergangOffen() {
        let kurz = Sicherungsdienst.Stoerung.uebergangOffen("die Marke ließ sich nicht schreiben").text
        #expect(kurz == "Ein Übergang ist übergeben, aber noch nicht eingesetzt (die Marke ließ sich nicht schreiben). Bis "
                + "der Übergang eingesetzt ist, ruht die Autosicherung; die App versucht es bei jedem Schreiben erneut und "
                + "vollendet den Übergang spätestens beim nächsten Start. Falls es eilt: über „Export“ als Datei sichern.",
                Comment(rawValue: kurz))
        let satz = Sicherungsdienst.Stoerung.uebergangOffen("Die Dateien ließen sich nicht entfernen: a.json, b.json").text
        #expect(satz.hasPrefix("Ein Übergang ist übergeben, aber noch nicht eingesetzt. Die Dateien ließen sich nicht "
                               + "entfernen: a.json, b.json. Bis der Übergang eingesetzt ist, ruht die Autosicherung;"),
                Comment(rawValue: satz))
    }

    @Test("RS-C7 (E2050), Q5.7 (E1792): Der Beipackzettel nennt den zurückgenommenen Schritt, den unterbrochenen Übergang im ganzen Wortlaut und den unlesbaren Ordner der Ablage")
    func beipackzettelUebergang() throws {
        let bauen = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "bauen.sh")
        let text = try String(contentsOf: bauen, encoding: .utf8).split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let erwartet: String = "Bricht ein solcher Schritt ab, vollendet die App ihn beim nächsten Start oder nimmt ihn "
            + "zurück, wenn er sich nicht vollenden lässt. Bis ein solcher Schritt vollendet oder zurückgenommen ist, "
            + "ändert die App nichts an "
            + "der Ablage. Lässt sich nicht mehr feststellen, welche Dateien zu einem unterbrochenen Übergang gehören, "
            + "rührt die App nichts an und sperrt die Ablage samt Sitzplänen und Lesezeichen. Dann steht im Menü "
            + "„Ablage“ der Befehl „Unterbrochenen Übergang beiseitelegen …“ bereit. Mit ihm legt die App die "
            + "liegengebliebenen Dateien des Übergangs unter Stempelnamen daneben, löscht nichts und liest danach den "
            + "Stand neu ein."
        #expect(text.contains(erwartet))
        let ordner: String = "und nennt den Grund. Lässt sich der Ordner der Ablage beim Start nicht lesen, lädt, schreibt "
            + "und ändert die App nichts. Die Meldung nennt dann den Grund und rät, im Finder zu prüfen, ob sich der "
            + "Ordner öffnen lässt, und die App danach neu zu starten."
        #expect(text.contains(ordner))
    }

    /// Die Bilder liegen außerhalb der Fassung im Ordner `Bildschirmfotos` des Projekts. Wer eines ersetzt, sichtet es
    /// neu und trägt die neue Prüfsumme hier ein.
    @Test("RS-B13 (E1854, E2052, 3.0.1): Alle neun README-Bilder sind die gesichteten Aufnahmen, ein weiteres fällt auf")
    func readmeBilderGesichtet() throws {
        let ordner = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Bildschirmfotos")
        let gesichtet: [(String, String)] = [
            ("01-wochenraster.png", "3a3f41314ad91574b00a48802df2da7727c7579a7aec51495d86b6567d028958"),
            ("02-material.png", "e1cc4deeb1e23cfeb8465d45cef10ca31687a1661fdeb3d9215c2a88ffdee808"),
            ("03-tagesliste.png", "5216caefd7d609710e5a782cb769b90a26df232274ceebc0e20a3dd5b351cdde"),
            ("04-lerngruppen-mitteilung.png", "e0b96abd74a9ef12f6e7be67db72a6a813e5a402c74db8b2447afa3da4281c54"),
            ("05-sitzplan.png", "672e9bd60bcf4a656ce3d34c6270f80bfca0541f4e8b5348657f57a915167d68"),
            ("06-web-app-ipad.png", "a85b654e446cc0f088ac92f60172fca6da299b2fdd1708c75267731df954decc"),
            ("07-vorhaben-blatt.png", "b627a1e9308969fdac0b98f249f4fafc4df18aa56c66059921da93974f3f5479"),
            ("08-stundenplan.png", "be3e5c396d10ff433c5998feb48c41e0ea1f29fdc2d8ccc98b6d5cb5c9e49725"),
            ("09-heute.png", "2172202d4047ab95586bb2c565d7ec609e094cad46beb6839b6e9c6557511696")
        ]
        let vorhanden = try FileManager.default.contentsOfDirectory(atPath: ordner.path).filter { $0.hasSuffix(".png") }
        #expect(vorhanden.sorted() == gesichtet.map(\.0), "Jedes Bild im Ordner braucht seine Prüfsumme")
        for (name, summe) in gesichtet {
            let daten = try Data(contentsOf: ordner.appending(path: name))
            let ist = SHA256.hash(data: daten).map { String(format: "%02x", $0) }.joined()
            #expect(ist == summe, "Das Bild \(name) ist nicht die gesichtete Aufnahme")
        }
    }

    @Test("Q7 (b) (E1801–E1803): Fuß der Klassen ohne Kette, Hilfe am Regler und VoiceOver-Name des Menüs mit Verb")
    func wortlauteAusQ7() throws {
        #expect(KlassenDialog.fussKlassen.hasSuffix("Das Personen-Symbol bindet eine Lerngruppe an die Zeile. Dann zeigt die "
                                                    + "Zeile im Raster die Lerngruppe statt der Verwaltungsdatei. Der "
                                                    + "Verweis auf die Verwaltungsdatei bleibt erhalten."),
                Comment(rawValue: KlassenDialog.fussKlassen))
        let haupt = try HuelltabellePruefungen.quelle("Oberflaeche/Hauptansicht.swift")
        #expect(haupt.contains(".help(\"Spaltenbreite der Wochen in drei Stufen einstellen (⌘+ und ⌘−)\")"))
        let bogen = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/ZuordnungsBogen.swift")
        #expect(bogen.contains(".accessibilityLabel(\"Lerngruppen der Zeile \" + z.titel + \" wählen\")"))
    }
}
