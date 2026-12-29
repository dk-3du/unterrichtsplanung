// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Die Zahlformen von v103 (Zug BO2, Vorlage A, E1638 und E1639): Jede Stelle mit 1 und mit 2 — bei 1 die Einzahl,
/// sonst die Mehrzahl wie bisher. Die Zwillinge der Web App prüft `sitzung_pruefen.py` im Browser. Dazu aus BO4
/// (Vorlage B, E1659): die Zeile unter den Materialien einer Kachel (B9) und der Rest im Unterordner (W4-5). Aus BO5
/// (Vorlage C, E1668 und E1670): die Rückfragen vor dem Löschen einer Mitteilung (W1-48) und vor dem Entfernen einer
/// Klasse oder eines Kurses (W9-16).
@Suite("Zahlformen bei 1 und 2 (v103, BO2)")
@MainActor
struct ZahlformenPruefungen {

    private static let stempel = "2026-10-03T08:00:00.000Z"

    private static func zeile(_ name: String, _ art: Zeilenart = .unterricht) -> Klasse {
        art.istSonderzeile ? Klasse.sonderzeile(art)
                           : Klasse(id: Kennung.neu("k"), name: name, fach: "", notiz: "",
                                    farbe: Farbwelt.ohneFarbe, farbeManuell: false)
    }

    /// `n` Zeilen für den Unterricht und `n` Sonderzeilen (höchstens zwei Arten).
    private static func planung(wochen: Int, n: Int) throws -> Planung {
        let sonder: [Zeilenart] = Array([.klassenleitung, .vertretungen].prefix(n))
        return Planung.leer(titel: "P", start: try #require(Tag(iso: "2026-08-10")), wochen: wochen, basis: "",
                            klassen: (0..<n).map { zeile("\($0 + 5)a") } + sonder.map { zeile("", $0) },
                            fachfarben: [:])
    }

    @Test("W3-1: die Hilfe einer angeschnittenen Woche", arguments: [1, 2])
    func ausfall(_ n: Int) {
        #expect(Wochenkopf.ausfallhilfe(name: "Herbstferien", tage: n)
                == (n == 1 ? "Herbstferien — 1 von 5 Unterrichtstagen fällt aus"
                           : "Herbstferien — 2 von 5 Unterrichtstagen fallen aus"))
    }

    @Test("W3-2, W3-14: Hilfe und Bedienname am Verweis auf die Lerngruppe — „öffnen“ vorn, im Bedienname auch „offene Anliegen“",
          arguments: [1, 2])
    func lerngruppenverweis(_ n: Int) {
        #expect(Lerngruppenverweis.hilfe(beschriftung: "6a", zahl: n, offen: n)
                == (n == 1 ? "Lerngruppe „6a“ öffnen: 1 Person, 1 offenes Anliegen"
                           : "Lerngruppe „6a“ öffnen: 2 Lernende, 2 offene Anliegen"))
        #expect(Lerngruppenverweis.bedienname(gruppe: "6a", klasse: "6a Deutsch", zahl: n, offen: n)
                == (n == 1 ? "Lerngruppe 6a von 6a Deutsch öffnen, 1 Person, 1 offenes Anliegen"
                           : "Lerngruppe 6a von 6a Deutsch öffnen, 2 Lernende, 2 offene Anliegen"))
    }

    @Test("W6-1: die Meldung nach dem Anlegen", arguments: [1, 2])
    func angelegt(_ n: Int) {
        #expect(Planungsspeicher.angelegtText(wochen: n, zeilen: 2 * n, unterrichtszeilen: n, sonderzeilen: n)
                == (n == 1 ? "1 Woche angelegt für 1 Klasse/Kurs und 1 Sonderzeile."
                           : "2 Wochen angelegt für 2 Klassen/Kurse und 2 Sonderzeilen."))
        #expect(Planungsspeicher.angelegtText(wochen: n, zeilen: 0, unterrichtszeilen: 0, sonderzeilen: 0)
                == (n == 1 ? "1 Woche angelegt." : "2 Wochen angelegt."))
        #expect(Planungsspeicher.angelegtText(wochen: 6, zeilen: n, unterrichtszeilen: n, sonderzeilen: 0)
                == (n == 1 ? "6 Wochen angelegt für 1 Klasse/Kurs." : "6 Wochen angelegt für 2 Klassen/Kurse."))
    }

    @Test("W6-2: die Kennzahlen der Planung", arguments: [1, 2])
    func kennzahlen(_ n: Int) throws {
        let p = try Self.planung(wochen: n, n: n)
        #expect(p.kennzahlen.hasSuffix(n == 1 ? " · 1 Woche · 1 Klasse/Kurs · 0 Vorhaben"
                                              : " · 2 Wochen · 2 Klassen/Kurse · 0 Vorhaben"),
                Comment(rawValue: p.kennzahlen))
    }

    @Test("W6-3: die Zählung im Blatt „Klassen/Kurse“", arguments: [1, 2])
    func zaehlung(_ n: Int) throws {
        let p = try Self.planung(wochen: 6, n: n)
        #expect(KlassenDialog.zaehlung(p)
                == (n == 1 ? "1 Klasse/Kurs, 1 Sonderzeile — 2 von \(Kennwerte.maxKlassen) Zeilen"
                           : "2 Klassen/Kurse, 2 Sonderzeilen — 4 von \(Kennwerte.maxKlassen) Zeilen"))
    }

    @Test("W6-4: die Ecke des Rasters", arguments: [1, 2])
    func ecke(_ n: Int) {
        #expect(Ecke.wochentext(n) == (n == 1 ? "1 Woche" : "2 Wochen"))
    }

    @Test("W6-5: die Zahl an einer Lerngruppe beim Öffnen des neuen Schuljahrs", arguments: [1, 2])
    func lernendentext(_ n: Int) {
        #expect(ZuordnungsBogen.lernendentext(n, bleiben: n, kommtMit: true, mitMitgliedern: false)
                == (n == 1 ? "1 Person bleibt im Archiv" : "2 Lernende bleiben im Archiv"))
        #expect(ZuordnungsBogen.lernendentext(n, bleiben: 0, kommtMit: true, mitMitgliedern: false)
                == (n == 1 ? "1 Person" : "2 Lernende"))
    }

    @Test("W8-6: die neuen Lerngruppen nach dem Einlesen", arguments: [1, 2])
    func neueGruppen(_ n: Int) {
        #expect(ImportBogen.neueGruppenText(Array(["6a", "6b"].prefix(n)))
                == (n == 1 ? "Neue Lerngruppe: 6a" : "Neue Lerngruppen: 6a, 6b"))
    }

    @Test("W8-8: die weiteren Zeilen unter den Fehlern einer Prüfung", arguments: [1, 2])
    func weitereZeilen(_ n: Int) {
        #expect(Pruefzeile.weitereZeilen(n) == (n == 1 ? "… und 1 weitere Zeile" : "… und 2 weitere Zeilen"))
    }

    @Test("W8-9: die Hilfe am Knopf „Namen aus der Lerngruppe übernehmen“", arguments: [1, 2])
    func gruppenhilfe(_ n: Int) {
        let g = Lerngruppe(id: "g-1", name: "9a", art: .klasse, mitglieder: [], zeilen: [], skalen: [:],
                           halbjahreswechsel: "", geaendert: Self.stempel, archiviert: "")
        #expect(SitzplanDialog.gruppenhilfe(g, plaetze: n, gebunden: [g])
                == (n == 1 ? "Das einzige Mitglied von „9a“ als Tisch anordnen (⇧⌘L)"
                           : "Die 2 Mitglieder von „9a“ als Tische anordnen (⇧⌘L)"))
    }

    @Test("W8-10: was der Regler des Zeitraums kostet", arguments: [1, 2])
    func verlusthinweis(_ n: Int) {
        #expect(EinstellungenDialog.verlusthinweis(n)
                == (n == 1 ? ". Achtung: 1 Vorhaben läge außerhalb und würde entfernt."
                           : ". Achtung: 2 Vorhaben lägen außerhalb und würden entfernt."))
    }

    @Test("W8-72: die Bilanz der Ferien", arguments: [1, 2])
    func bilanz(_ n: Int) {
        let b = Planung.Bilanz(gesamt: n + 1, frei: 1, teilweise: 0, unterricht: n)
        #expect(b.text == (n == 1 ? "1 Unterrichtswoche · 1 unterrichtsfrei · 2 insgesamt"
                                  : "2 Unterrichtswochen · 1 unterrichtsfrei · 3 insgesamt"))
    }

    @Test("W5a-6 in der App (Z-BO2-01): die Zeile unter den Links einer Kachel, bei 4 und 5 Links", arguments: [1, 2])
    func mehrLinks(_ n: Int) {
        #expect(Kachelansicht.mehrLinks(n) == (n == 1 ? "+ 1 weiterer Link" : "+ 2 weitere Links"))
    }

    @Test("B9 (E1659): die Zeile unter den Materialien einer Kachel, bei 4 und 5 Materialien", arguments: [1, 2])
    func mehrMaterialien(_ n: Int) {
        #expect(Kachelansicht.mehrMaterialien(n) == (n == 1 ? "+ 1 weiteres" : "+ 2 weitere"))
    }

    @Test("W4-5: was nach einem unvollständigen Rückweg noch im Unterordner liegt", arguments: [1, 2])
    func teilscheitern(_ n: Int) {
        let uebrig = n == 1 ? ["a.json"] : ["b.json", "a.json"]
        #expect(Ablage.teilscheiternText(grund: "Keine Berechtigung.", unterordner: "versiegelt-x", uebrig: uebrig)
                == "Keine Berechtigung. " + (n == 1 ? "„a.json“ liegt" : "„a.json“, „b.json“ liegen")
                + " noch im Unterordner „versiegelt-x“. Bitte diese " + (n == 1 ? "Datei" : "Dateien")
                + " zurück in den Ordner der Ablage legen.")
    }

    @Test("W1-48 (E1668): die Rückfrage vor dem Löschen einer Mitteilung, auch im Archiv; ohne Rücklauf leer (D10)",
          arguments: [0, 1, 2])
    func ruecklaeufeGeloescht(_ n: Int) {
        #expect(Planungsspeicher.ruecklaeufeGeloescht("Mit ihr", n)
                == [0: "", 1: "Mit ihr wird auch 1 Rücklauf gelöscht.", 2: "Mit ihr werden auch 2 Rückläufe gelöscht."][n])
    }

    @Test("W9-16 (E1670): die Rückfrage vor dem Entfernen einer Klasse oder eines Kurses", arguments: [1, 2])
    func vorhabenGeloescht(_ n: Int) {
        #expect(Planungsspeicher.vorhabenGeloescht(n)
                == (n == 1 ? "Damit wird auch 1 Vorhaben gelöscht" : "Damit werden auch 2 Vorhaben gelöscht"))
    }

    /// Die Prüfungen oben rufen die Hilfsfunktionen auf, nicht die Oberfläche. Stünde an einer Stelle wieder ein fester
    /// Text, blieben sie grün (RR-BO2-01). Darum am Quelltext: Jede Stelle ruft ihre Hilfsfunktion auf.
    @Test("Die Stellen rufen ihre Hilfsfunktion auf (RR-BO2-01)", arguments: [
        ("Oberflaeche/Raster.swift", "? Wochenkopf.ausfallhilfe(name: lage.name, tage: lage.tage)"),
        ("Oberflaeche/Raster.swift", "Text(Ecke.wochentext(wochen))"),
        ("Oberflaeche/Raster.swift", ".help(Lerngruppenverweis.hilfe(beschriftung: gruppe.beschriftung,"),
        ("Oberflaeche/Raster.swift", ".accessibilityLabel(Lerngruppenverweis.bedienname(gruppe: gruppe.name,"),
        ("Speicher/Planungsspeicher+Dateien.swift", "var meldung = Planungsspeicher.angelegtText(wochen: wochen,"),
        ("Oberflaeche/Dialoge/ImportBogen.swift", "Text(ImportBogen.neueGruppenText(bilanz.neueGruppenGeordnet))"),
        ("Oberflaeche/Dialoge/LernendenDialog.swift", "Text(Pruefzeile.weitereZeilen(gelesen.fehler.count - 3))"),
        ("Oberflaeche/Dialoge/NeuePlanungDialog.swift", "Text(Pruefzeile.weitereZeilen(ergebnis.fehler.count - 6))"),
        ("Oberflaeche/Dialoge/SitzplanDialog.swift", "Text(Pruefzeile.weitereZeilen(ergebnis.fehler.count - 4))"),
        ("Oberflaeche/Dialoge/WeitereDialoge.swift", "? EinstellungenDialog.verlusthinweis(verlust) : \"\""),
        ("Raster/Kachelansicht.swift", "innen: innen, text: Self.mehrLinks)"),
        ("Raster/Kachelansicht.swift", "innen: innen, text: Self.mehrMaterialien)"),
        ("Speicher/Planungsspeicher+Bearbeiten.swift", "entfernen? \\(Self.vorhabenGeloescht(anzahl))"),
        ("Speicher/Planungsspeicher+Lernende.swift",
         "vereinbarungStaende(anliegen.betroffene.count)\n            : Self.ruecklaeufeGeloescht(mit, zahl.rueckmeldungen)"),
        ("Speicher/Planungsspeicher+Lernende.swift",
         "vereinbarungStaende(a.betroffene.count)\n            : Self.ruecklaeufeGeloescht(mit, zahl.rueckmeldungen)"),
    ])
    func verdrahtet(_ datei: String, _ aufruf: String) throws {
        let quellen = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung")
        let text = try String(contentsOf: quellen.appending(path: datei), encoding: .utf8)
        #expect(text.components(separatedBy: aufruf).count == 2, "\(datei): genau ein Aufruf „\(aufruf)“")
    }
}
