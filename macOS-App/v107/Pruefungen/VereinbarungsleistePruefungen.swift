// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Vereinbarungen aus den Handproben H-AX9-02 bis -05 und die Meldung im Fuß (v86, AX9: E851–E855) ──
// Die Leiste in drei Zeilen (E851), der Stand als Menü in der Spalte (E852), „Alle Mitglieder der Lerngruppe“ in „Auch für …“
// (E853), die Zeile „Vereinbarungen: …“ unter „Alle Lernenden“ (E854), die Meldungskapsel eines Blatts im Fuß (E855).

@Suite("Vereinbarungen: Leiste, Standmenü, alle Mitglieder, Zeile unter „Alle Lernenden“; Meldung im Fuß")
@MainActor
struct VereinbarungsleistePruefungen {

    private static let s = "2026-10-03T08:00:00.000Z"

    private func tag(_ iso: String) throws -> Tag { try #require(Tag(iso: iso)) }

    private static func person(_ id: String, _ vorname: String, _ nachname: String, archiviert: String = "") -> Lernender {
        Lernender(id: id, vorname: vorname, nachname: nachname, angelegt: s, geaendert: s, archiviert: archiviert)
    }

    /// „6a“ mit Anna Abel, Ben Abel, Cem Çelik und Dora Dietz; „Handyregel“ (6a) für Ben und Cem, gültig bis einschließlich
    /// 31.10.2026; „Nachreichen per Mail“ ohne Lerngruppe für Ben, ohne Datum.
    private static func bestand(doraArchiviert: Bool = false) -> Lernendenbestand {
        var b = Lernendenbestand.leer(planung: "p-1", schuljahr: "2026/27", jetzt: s)
        b.lernende = [person("l-1", "Anna", "Abel"), person("l-2", "Ben", "Abel"), person("l-3", "Cem", "Çelik"),
                      person("l-4", "Dora", "Dietz", archiviert: doraArchiviert ? s : "")]
        b.lerngruppen = [Lerngruppe(id: "g-6a", name: "6a", art: .klasse, mitglieder: ["l-1", "l-2", "l-3", "l-4"], zeilen: [],
                                    skalen: [:], halbjahreswechsel: "", geaendert: s, archiviert: "")]
        b.anliegen = [
            Anliegen(id: "v-1", art: .vereinbarung, titel: "Handyregel", lerngruppe: "g-6a", betroffene: ["l-2", "l-3"],
                     datum: "2026-10-01", frist: "2026-10-31", notiz: "", angelegt: s, geaendert: s),
            Anliegen(id: "v-2", art: .vereinbarung, titel: "Nachreichen per Mail", lerngruppe: "", betroffene: ["l-2"],
                     datum: "2026-10-01", frist: "", notiz: "", angelegt: s, geaendert: s),
        ]
        return b
    }

    private static func quelltext(_ pfad: String) throws -> String {
        let datei = URL(filePath: #filePath)
            .deletingLastPathComponent()      // Pruefungen
            .deletingLastPathComponent()      // v86
            .appending(path: "Quellen/Unterrichtsplanung/" + pfad)
        return try String(contentsOf: datei, encoding: .utf8)
    }

    @Test("E854: Unter „Alle Lernenden“ die Zeile „Vereinbarungen: …“ — alle der Person, mit Lerngruppe und Stand; ohne keine")
    func personenzeile() throws {
        let vorher = Lernendenverzeichnis(Self.bestand(), heute: try tag("2026-10-05"))
        #expect(Vereinbarungstext.personenzeile("l-2", vorher)
                == "Vereinbarungen: Handyregel (6a, gültig) · Nachreichen per Mail (ohne Lerngruppe, gültig)")
        #expect(Vereinbarungstext.personenzeile("l-3", vorher) == "Vereinbarungen: Handyregel (6a, gültig)")
        #expect(Vereinbarungstext.personenzeile("l-1", vorher) == nil, "ohne Vereinbarung keine Zeile")
        // Abgelaufen: abgeleitet „ungültig“ (E743, E806).
        let danach = Lernendenverzeichnis(Self.bestand(), heute: try tag("2026-11-01"))
        #expect(Vereinbarungstext.personenzeile("l-3", danach) == "Vereinbarungen: Handyregel (6a, ungültig)")
    }

    @Test("E853: „Alle Mitglieder der Lerngruppe“ nimmt die aktiven, noch nicht Betroffenen in einem Schritt — erst ab zweien")
    func alleMitglieder() throws {
        #expect(Vereinbarungstext.auchFuerAlle == "Alle Mitglieder der Lerngruppe")
        let b = Self.bestand()
        let v = try #require(b.anliegen.first { $0.id == "v-1" })
        let ids = Vereinbarungsliste.alleAufzunehmen(b.lernende, v, gruppe: "g-6a")
        #expect(ids == ["l-1", "l-4"], "Anna und Dora — Ben und Cem sind schon betroffen")
        let danach = Vereinbarungsliste.alleAufnehmen(b, "v-1", ids, jetzt: Self.s)
        let alle = danach.anliegen.first { $0.id == "v-1" }?.betroffene
        #expect(alle == ["l-2", "l-3", "l-1", "l-4"], "ein Schritt nimmt beide auf")
        // Archivierte nicht; bliebe dann nur eine, steht ihr Name schon darunter — kein Eintrag.
        let mitArchiv = Self.bestand(doraArchiviert: true)
        #expect(Vereinbarungsliste.alleAufzunehmen(mitArchiv.lernende, v, gruppe: "g-6a").isEmpty)
        // Nur an einer Vereinbarung dieser Lerngruppe — nicht an einer ohne Lerngruppe oder aus einer anderen (Z-AX9R2-03).
        let ohne = try #require(b.anliegen.first { $0.id == "v-2" })
        #expect(Vereinbarungsliste.alleAufzunehmen(b.lernende, ohne, gruppe: "g-6a").isEmpty)
        #expect(Vereinbarungsliste.alleAufzunehmen(b.lernende, v, gruppe: "g-6b").isEmpty)
    }

    @Test("E851, E852: Leiste in drei Zeilen — Titel ohne feste Breite, die Knöpfe in eigener Zeile; der Stand der Spalte ist das Menü, die Segmente bleiben")
    func leisteUndStandmenue() throws {
        let text = try Self.quelltext("Oberflaeche/Dialoge/AnliegenAnsicht.swift")
        let anfang = try #require(text.range(of: "struct Vereinbarungsliste: View {"))
        let ende = try #require(text.range(of: "// ── Maßnahmen und Termine ohne Lerngruppe", range: anfang.upperBound..<text.endIndex))
        let liste = String(text[anfang.upperBound..<ende.lowerBound])
        #expect(!liste.contains(".frame(width: 180)"), "der Titel nimmt die volle Breite (E851)")
        #expect(liste.contains("HStack(spacing: 8) {\n                Spacer(minLength: 0)\n                if !weitere.isEmpty {"),
                "„Auch für …“ beginnt eine eigene, rechtsbündige Zeile (E851)")
        // An der Spalte selbst, nicht irgendwo (Z-AX9R2-05); am Titelfeld keine feste Breite. Die Spalte der Hülle trägt das
        // Menü als Steuerung (E1029).
        #expect(liste.contains("Huellspalte(\"Stand\", ordnen: KeyPathComparator(\\.stand), breite: .fest(130),"),
                "die Spalte „Stand“ ordnet (E852)")
        #expect(liste.contains("bedienbar: true) { z in\n                        standmenue(z)"), "die Spalte ruft das Menü (E852)")
        #expect(liste.contains("return Gueltigkeitsmenue(stand:"), "das Menü ist `Gueltigkeitsmenue`")
        let titelfeld = try #require(liste.range(of: "TextField(\"Titel\", text: $titel)"))
        let bisKaestchen = try #require(liste.range(of: "Toggle(", range: titelfeld.upperBound..<liste.endIndex))
        #expect(!liste[titelfeld.upperBound..<bisKaestchen.lowerBound].contains(".frame(width:"), "Titelfeld ohne feste Breite")
        #expect(liste.contains(".pickerStyle(.segmented)"), "die Segmente in der Leiste bleiben (E852)")
    }

    @Test("BC5: „Neue Vereinbarung“ zweizeilig — oben Feld und „für“, darunter „gültig bis einschließlich“, Datum, „Anlegen“")
    func anlegezeileZweizeilig() throws {
        let text = try Self.quelltext("Oberflaeche/Dialoge/AnliegenAnsicht.swift")
        let anfang = try #require(text.range(of: "struct Vereinbarungsliste: View {"))
        let ende = try #require(text.range(of: "if zeilen.isEmpty {", range: anfang.upperBound..<text.endIndex))
        let zeile = String(text[anfang.upperBound..<ende.lowerBound])
        let feld = try #require(zeile.range(of: "TextField(Vereinbarungstext.neue, text: $neuerTitel)"))
        let fuer = try #require(zeile.range(of: "Picker(\"für\", selection: $fuer)"))
        let kaestchen = try #require(zeile.range(of: "Toggle(Vereinbarungstext.gueltigBis, isOn: $mitAblauf)"))
        let knopf = try #require(zeile.range(of: "Label(\"Anlegen\", systemImage: Zeichen.plus)"))
        #expect(feld.upperBound <= fuer.lowerBound && fuer.upperBound <= kaestchen.lowerBound
                && kaestchen.upperBound <= knopf.lowerBound, "Feld, „für“ — dann Kästchen, Datum, „Anlegen“")
        #expect(zeile[fuer.upperBound..<kaestchen.lowerBound].contains("HStack(spacing: 8) {"), "eine zweite Zeile")
        let amFeld = zeile[feld.upperBound..<fuer.lowerBound]
        #expect(amFeld.contains(".frame(maxWidth: .infinity)") && !amFeld.contains(".frame(maxWidth: 260)"),
                "das Feld in der Breite der Zeile")
        let amFuer = zeile[fuer.upperBound..<kaestchen.lowerBound]
        #expect(!amFuer.contains(".fixedSize()") && amFuer.contains(".frame(maxWidth: 280, alignment: .trailing)"),
                "„für“ verdrängt das Feld nicht — höchstens 280 breit, rechts bündig")
        // Das Datum in der zweiten Zeile; Kästchen und Datum für VoiceOver von der Leiste unterschieden (Z-BC5-01).
        let datum = try #require(zeile.range(of: "Datumsfeld(tag: $neuerAblauf)"))
        #expect(kaestchen.upperBound <= datum.lowerBound && datum.upperBound <= knopf.lowerBound, "das Datum in der zweiten Zeile")
        let bezeichnung = ".accessibilityLabel(Vereinbarungstext.datumNeuBezeichnung)"
        #expect(zeile[kaestchen.upperBound..<datum.lowerBound].contains(bezeichnung), "das Kästchen trägt die Bezeichnung")
        #expect(zeile[datum.upperBound..<knopf.lowerBound].contains(bezeichnung), "das Datum ebenso")
    }

    @Test("Z-BC5-04: „Neue Maßnahme“ zweizeilig wie die Vereinbarungen — ein langer Name in „für“ verdrängt Feld und „Anlegen“ nicht")
    func massnahmenzeileZweizeilig() throws {
        let text = try Self.quelltext("Oberflaeche/Dialoge/AnliegenAnsicht.swift")
        let anfang = try #require(text.range(of: "struct Massnahmenliste: View {"))
        let ende = try #require(text.range(of: "if zeilen.isEmpty {", range: anfang.upperBound..<text.endIndex))
        let zeile = String(text[anfang.upperBound..<ende.lowerBound])
        let feld = try #require(zeile.range(of: "TextField(\"Neue Maßnahme\", text: $neuerTitel)"))
        let fuer = try #require(zeile.range(of: "Picker(\"für\", selection: $fuer)"))
        let frist = try #require(zeile.range(of: "Text(\"Frist\")"))
        let knopf = try #require(zeile.range(of: "Label(\"Anlegen\", systemImage: Zeichen.plus)"))
        #expect(feld.upperBound <= fuer.lowerBound && fuer.upperBound <= frist.lowerBound && frist.upperBound <= knopf.lowerBound,
                "Feld, „für“ — dann Frist, Datum, „Anlegen“")
        let amFuer = zeile[fuer.upperBound..<frist.lowerBound]
        #expect(amFuer.contains("HStack(spacing: 8) {"), "eine zweite Zeile")
        #expect(!amFuer.contains(".fixedSize()") && amFuer.contains(".frame(maxWidth: 280, alignment: .trailing)"),
                "„für“ höchstens 280 breit, rechts bündig — ein langer Name wird gekürzt")
        #expect(zeile[feld.upperBound..<fuer.lowerBound].contains(".frame(maxWidth: .infinity)"),
                "das Feld in der Breite der Zeile")
    }

    @Test("E2203: Leiste der Maßnahme in drei Zeilen wie die der Vereinbarung — Titel ohne feste Breite, die Knöpfe in eigener Zeile")
    func massnahmenleisteDreizeilig() throws {
        let text = try Self.quelltext("Oberflaeche/Dialoge/AnliegenAnsicht.swift")
        let anfang = try #require(text.range(of: "struct Massnahmenliste: View {"))
        let ende = try #require(text.range(of: "struct Vereinbarungsliste: View {", range: anfang.upperBound..<text.endIndex))
        let liste = String(text[anfang.upperBound..<ende.lowerBound])
        let leiste = try #require(liste.range(of: "private func leiste(_ z: Massnahmenzeile) -> some View {"))
        let rumpf = liste[leiste.upperBound...]
        // In der Reihe mit Titel und Frist kürzte SwiftUI die Knöpfe auf „Für…“ und „Lös…“ (Handprobe 19.12.2026).
        #expect(rumpf.contains("HStack(spacing: 8) {\n                Spacer(minLength: 0)\n                if !weitere.isEmpty {"),
                "„Auch für …“ beginnt eine eigene, rechtsbündige Zeile")
        let titelfeld = try #require(rumpf.range(of: "TextField(\"Titel\", text: $titel)"))
        let frist = try #require(rumpf.range(of: "Text(\"Frist\")", range: titelfeld.upperBound..<rumpf.endIndex))
        #expect(!rumpf[titelfeld.upperBound..<frist.lowerBound].contains(".frame(width:"), "Titelfeld ohne feste Breite")
        let menue = try #require(rumpf.range(of: "Menu(\"Auch für …\")", range: frist.upperBound..<rumpf.endIndex))
        #expect(rumpf[frist.upperBound..<menue.lowerBound].contains("HStack(spacing: 8) {"),
                "zwischen Frist und „Auch für …“ beginnt die neue Reihe")
        let entfernen = try #require(rumpf.range(of: "Button(\"Für diese Person entfernen\")",
                                                 range: menue.upperBound..<rumpf.endIndex))
        let loeschen = try #require(rumpf.range(of: "Button(\"Löschen …\", role: .destructive)",
                                                range: entfernen.upperBound..<rumpf.endIndex))
        #expect(!rumpf[menue.lowerBound..<loeschen.lowerBound].contains("HStack("), "die drei Knöpfe in einer Reihe")
        // An der Einrückung: „Löschen …“ steht in der Reihe, nicht dahinter im Stapel (B107-06).
        #expect(rumpf.contains("\n                Button(\"Löschen …\", role: .destructive) { bezug.loeschen(m.id) }"),
                "„Löschen …“ als Kind der dritten Reihe")
    }

    @Test("E2203, B107-01: Die Abbild-Lage der Leiste nimmt die zweite Person aus der Lerngruppe der Maßnahme und meldet, wenn sie nicht greift")
    func abbildLageZweiPersonen() throws {
        let text = try Self.quelltext("App/Lernendenprobe.swift")
        let anfang = try #require(text.range(of: "case \"massnahmen-zwei\":"))
        let ende = try #require(text.range(of: "case \"eingabe\":", range: anfang.upperBound..<text.endIndex))
        let lage = text[anfang.upperBound..<ende.lowerBound]
        #expect(lage.contains("mitglieder(m.lerngruppe).map(\\.id).first(where: { !m.betroffene.contains($0) })"),
                "die zweite Person aus der Lerngruppe, keine feste Kennung")
        #expect(!lage.contains("\"l-2\""), "keine feste zweite Person")
        #expect(lage.contains("if danach.count < 2 || !danach.contains(\"l-4\") {")
                && lage.contains("print(\"✗ Abbild massnahmen-zwei"),
                "greift die Lage nicht oder ist die gewählte Person nicht betroffen (C107-03), steht es im Protokoll")
    }

    @Test("E855: Jedes Blatt mit eigener Meldungszeile trägt die Lücke im Fuß; über dem Körper liegt keine Kapsel mehr")
    func meldungImFuss() throws {
        let rahmen = try Self.quelltext("Gestaltung/Dialograhmen.swift")
        #expect(!rahmen.contains(".overlay(alignment: .bottom)"), "keine Kapsel über dem Körper")
        // Der Rahmen der Blätter mit Seitenleiste (v95, E1101) folgt derselben Regel: die Meldung im Fuß, im Abbild keine
        // zweite Kapsel unter einem Bogen.
        // Beide Rahmen bauen den Fuß über denselben Baustein `Blattfuss` — die Regel steht an einer Stelle (R-BG5-01).
        let seitenrahmen = try Self.quelltext("Gestaltung/Seitenleistenrahmen.swift")
        #expect(seitenrahmen.contains("Blattfuss(meldungsblatt: meldungsblatt, zeileAbgegeben: zeileAbgegeben,"))
        #expect(rahmen.contains("Blattfuss(meldungsblatt: meldungsblatt, zeileAbgegeben: zeileAbgegeben, breite: breite,"))
        #expect(!seitenrahmen.contains("meldungImFuss") && !seitenrahmen.contains("Meldungskapseln"),
                "keine zweite Fassung der Regel im Rahmen mit Leiste")
        #expect(!seitenrahmen.contains(".overlay(alignment: .bottom)"), "keine Kapsel über dem Körper")
        // E1061: in schmalen Bögen am Blatt „Lernende“ steht die Meldung darüber, nicht in der Lücke.
        #expect(rahmen.contains(".environment(\\.meldungImFuss, eigene && !darueber)"))
        // Im Abbild keine zweite Kapsel unter einem Bogen (Z-AX9R2-10).
        #expect(rahmen.contains("if !eigene, !zeileAbgegeben, Meldungszeile.imAbbild"))
        // Ein Blatt mit eigener Zeile gibt sie ab, solange ein Bogen darauf liegt — der Bogen zeigt die Meldungen,
        // sonst stünden sie zweimal (E490, Z-AX9R2-10; ⌘K seit E968, Z-BA7N2-01).
        for (datei, bedingung, blatt) in [("LernendenDialog.swift", "bogenDarauf", "lernende"),
                                          ("VorhabenDialog.swift", "speicher.materialblattOffen", "vorhaben"),
                                          ("KlassenDialog.swift", "speicher.farbwahlFuer != nil", "klassen")] {
            let text = try Self.quelltext("Oberflaeche/Dialoge/" + datei)
            #expect(text.contains("meldungsblatt: \(bedingung) ? nil : .\(blatt)"), Comment(rawValue: datei))
            #expect(text.contains("zeileAbgegeben: \(bedingung)"), Comment(rawValue: datei))
        }
        // Auch Blätter ohne eigene Zeile, auf denen ein Bogen liegt (Z-AX9R4-04).
        #expect(try Self.quelltext("Oberflaeche/Dialoge/NeuePlanungDialog.swift").contains("zeileAbgegeben: bogen != nil"))
        #expect(try Self.quelltext("Oberflaeche/Dialoge/SchuljahrOeffnenDialog.swift").contains("zeileAbgegeben: zuordnung != nil"))
        var blaetter = 0
        for datei in ["LernendenDialog.swift", "ImportBogen.swift", "AnliegenAnsicht.swift", "RueckmeldungslisteBogen.swift",
                      "MaterialDialog.swift", "VorhabenDialog.swift", "KlassenDialog.swift", "WeitereDialoge.swift",
                      "AdressatenBogen.swift"] {
            let zeilen = try Self.quelltext("Oberflaeche/Dialoge/" + datei)
                .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            for (stelle, zeile) in zeilen.enumerated()
            where zeile.contains("Dialograhmen(") || zeile.contains("Seitenleistenrahmen(") {
                let kopf = zeilen[stelle...].prefix { !$0.contains("} fuss: {") }
                guard kopf.contains(where: { $0.contains("meldungsblatt:") }) else { continue }
                blaetter += 1
                // Der Fuß bis zur schließenden Klammer auf seiner Einrückung.
                let fussStelle = stelle + kopf.count
                let einzug = zeilen[fussStelle].prefix { $0 == " " }.count
                let fuss = zeilen[(fussStelle + 1)...].prefix {
                    !($0.trimmingCharacters(in: .whitespaces) == "}" && $0.prefix { $0 == " " }.count == einzug)
                }
                // Je Zweig des Fußes eine Lücke — sonst fehlten dort die Meldungen ganz (Z-AX9R2-07).
                // Nur die Zweige des Fußes selbst, nicht die in Knopfaktionen (eine Ebene tiefer eingerückt).
                let zweige = fuss.filter {
                    $0.trimmingCharacters(in: .whitespaces) == "} else {" && $0.prefix { $0 == " " }.count == einzug + 4
                }.count + 1
                let luecken = fuss.filter { $0.contains("Fussluecke()") }.count
                #expect(luecken >= zweige, Comment(rawValue: "\(datei):\(fussStelle + 1): \(luecken) Lücken, \(zweige) Zweige"))
            }
        }
        // Seit v96 dazu die drei Unterblätter von ⌘L: Lerngruppe, Neue Mitteilung, Mitteilung (E1169, E1172, E1175).
        #expect(blaetter == 14, "alle Blätter mit eigener Meldungszeile — mit ⌘K, Farbbogen (E968), „Einzelne …“, Unterblättern von ⌘L")
        // Allgemein (Z-AX9R5-02): Ein Blatt ohne eigene Zeile, das einen Bogen trägt, gibt seine Zeile im Abbild ab.
        // Grenzen: nur `Oberflaeche/Dialoge`, nur ein `.sheet(` in derselben Datei, geprüft wird das Vorkommen von
        // `zeileAbgegeben:` — die Bedingungen der zwei Blätter (Neue Planungsdatei, Schuljahr öffnen) stehen oben
        // wörtlich (Z-AX9R6-02; ⌘K trägt seit E968 eine eigene Zeile, Z-BA7N3-02). Gelesen über die URL, nicht über den
        // prozentkodierten Pfad — unter „Claude Code“ fände `FileManager` den Ordner sonst nicht (Z-AX9R6-01).
        let ordner = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung/Oberflaeche/Dialoge")
        var mitBogen = 0
        let dateien = try FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)
        for name in dateien.map(\.lastPathComponent).sorted() where name.hasSuffix(".swift") {
            let zeilen = try Self.quelltext("Oberflaeche/Dialoge/" + name)
                .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            guard zeilen.contains(where: { $0.contains(".sheet(") }) else { continue }
            for (stelle, zeile) in zeilen.enumerated()
            where (zeile.contains("Dialograhmen(") || zeile.contains("Seitenleistenrahmen(")) && !zeile.contains("struct ") {
                var kopf = [String]()
                for weitere in zeilen[stelle...] {
                    kopf.append(weitere)
                    if weitere.trimmingCharacters(in: .whitespaces).hasSuffix("{") { break }
                }
                guard !kopf.contains(where: { $0.contains("meldungsblatt:") }) else { continue }
                mitBogen += 1
                #expect(kopf.contains { $0.contains("zeileAbgegeben:") }, Comment(rawValue: "\(name):\(stelle + 1)"))
            }
        }
        #expect(mitBogen == 2, "Neue Planungsdatei, Schuljahr öffnen — ⌘K trägt seit E968 eine eigene Zeile")
    }

    @Test("E856, Z-AX9R5-03: Gewichen ist am Speicher vermerkt — auch ein neuer Fuß zeigt sie nicht wieder; mit ihr fällt der Vermerk")
    func gewicheneAmSpeicher() async throws {
        let ablage = URL.temporaryDirectory.appending(component: "gewichen-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ablage, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.melden("Warnung", .warnung)
        s.melden("Hinweis")
        let warnung = try #require(s.meldungen.first)
        #expect(s.gewicheneMeldungen == [warnung.id], "die ältere wich der neueren")
        let vorher = Meldungskapseln.gezeigt(s.meldungen, nurJuengste: true, verdraengt: s.gewicheneMeldungen)
        #expect(vorher.map(\.text) == ["Hinweis"])
        await uhr.vorruecken(um: .milliseconds(2810))
        #expect(s.meldungen.map(\.text) == ["Warnung"], "der Hinweis ist verfallen")
        #expect(Meldungskapseln.gezeigt(s.meldungen, nurJuengste: true, verdraengt: s.gewicheneMeldungen).isEmpty,
                "die gewichene kommt nicht wieder — auch nicht in einem neuen Fuß")
        await uhr.vorruecken(um: .milliseconds(2400))
        #expect(s.meldungen.isEmpty && s.gewicheneMeldungen.isEmpty, "verfallen, der Vermerk fällt mit")
    }

    @Test("E856: Im Fuß steht nur die jüngste Meldung — der Fuß wächst nicht mit jeder; das Hauptfenster zeigt weiter alle")
    func nurDieJuengsteImFuss() throws {
        let erste = Meldung(text: "Die Gültigkeit bis einschließlich 24.10.2026 ist aufgehoben — „Handyregel“ gilt wieder für Ben Abel.",
                            art: .hinweis)
        let zweite = Meldung(text: "Die Gültigkeit bis einschließlich 24.10.2026 ist aufgehoben — „Sitzplatz“ gilt wieder für Cem Çelik.",
                             art: .hinweis)
        #expect(Meldungskapseln.gezeigt([erste, zweite], nurJuengste: true).map(\.text) == [zweite.text])
        #expect(Meldungskapseln.gezeigt([erste, zweite], nurJuengste: false).map(\.text) == [erste.text, zweite.text])
        #expect(Meldungskapseln.gezeigt([], nurJuengste: true).isEmpty)
        // Eine gewichene wird nicht gezeigt, auch wenn sie die letzte ist (Z-AX9R3-05).
        #expect(Meldungskapseln.gezeigt([erste], nurJuengste: true, verdraengt: [erste.id]).isEmpty)
        // Höchstens zwei Zeilen, ohne Hilfe; der Fuß nimmt nur die jüngste (Z-AX9R3-06, -07).
        let haupt = try Self.quelltext("Oberflaeche/Hauptansicht.swift")
        #expect(haupt.contains(".lineLimit(kompakt ? 2 : nil)"))
        #expect(haupt.contains("verdraengt: speicher.gewicheneMeldungen"), "der Vermerk am Speicher (Z-AX9R4-03, Z-AX9R5-03)")
        let kapseln = try #require(haupt.range(of: "struct Meldungskapseln: View {"))
        let melder = try #require(haupt.range(of: "struct Melder: View {"))
        #expect(!haupt[kapseln.upperBound..<melder.lowerBound].contains(".help("), "keine Hilfe an der Kapsel")
        #expect(try Self.quelltext("Gestaltung/Dialograhmen.swift").contains("Meldungskapseln(kompakt: true, nurJuengste: true)"))
    }
}
