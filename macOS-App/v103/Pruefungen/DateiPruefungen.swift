// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

@Suite("Planungsdatei lesen und schreiben")
struct DateiPruefungen {

    private func beispiel() throws -> Planung {
        var planung = Planung.leer(
            titel: "Unterrichtsplanung 2026/27",
            start: try #require(Tag(iso: "2026-08-12")),
            wochen: 8,
            basis: "/Users/lehrkraft/Unterricht",
            klassen: Standardkurse.aufbauen(Array(Standardkurse.liste.prefix(3))),
            fachfarben: ["mathematik": "rot-mittel"])
        planung.frei = [try #require(Tag(iso: "2026-09-07"))]
        planung.ferien = [Ferienzeitraum(id: "f-1", name: "Herbstferien",
                                         von: try #require(Tag(iso: "2026-10-05")),
                                         bis: try #require(Tag(iso: "2026-10-16")))]
        planung.zellenfrei = [FreieZelle(klasseId: planung.klassen[0].id,
                                         woche: try #require(Tag(iso: "2026-08-24")))]
        planung.klassen[0].unterrichtstage = [.mittwoch, .montag]
        planung.eintraege = [
            Vorhaben(id: "e-1", klasseId: planung.klassen[0].id, woche: 2,
                     titel: "Zellen unter dem Mikroskop",
                     text: "Mikroskopieren, Zeichnen, Beschriften", erledigt: true,
                     materialien: [Material(titel: "Arbeitsblatt", pfad: "Bio/AB-Zelle.pdf"),
                                   Material(titel: "Film", pfad: "/Volumes/Stick/film.mp4")],
                     links: [Weblink(titel: "3ducation", adresse: "https://3ducation.org/")]),
        ]
        return planung
    }

    /// Bis 75 Zeilen werden gelesen; was darüber steht, fällt weg.
    @Test("Mehr Klassen/Kurse als vorgesehen werden beim Lesen abgeschnitten")
    func zuVieleKurse() throws {
        let kurse = (1...80).map {
            #"{"id":"k\#($0)","name":"K\#($0)","fach":"Biologie","farbe":0}"#
        }.joined(separator: ",")
        let roh = #"{"typ":"unterrichtsplanung","version":2,"titel":"Viele","start":"2026-08-03","#
            + #""wochen":4,"klassen":[\#(kurse)]}"#
        let gelesen = try Planungsdatei.lesen(Data(roh.utf8))
        #expect(gelesen.klassen.count == Kennwerte.maxKlassen)
        #expect(gelesen.klassen.last?.name == "K75")
    }

    @Test("Schreiben und wieder Lesen ändert nichts")
    func hinUndZurueck() throws {
        let vorher = try beispiel()
        let daten = try Planungsdatei.schreiben(vorher)
        let nachher = try Planungsdatei.lesen(daten)

        #expect(nachher.titel == vorher.titel)
        #expect(nachher.start == vorher.start)
        #expect(nachher.wochen == vorher.wochen)
        #expect(nachher.basis == vorher.basis)
        #expect(nachher.frei == vorher.frei)
        #expect(nachher.fachfarben == vorher.fachfarben)
        #expect(nachher.zellenfrei == vorher.zellenfrei)
        #expect(nachher.klassen.map(\.id) == vorher.klassen.map(\.id))
        #expect(nachher.klassen.map(\.farbe) == vorher.klassen.map(\.farbe))
        #expect(nachher.klassen.map(\.unterrichtstage) == vorher.klassen.map(\.unterrichtstage))
        #expect(nachher.ferien.map(\.name) == vorher.ferien.map(\.name))
        #expect(nachher.eintraege.count == 1)
        #expect(nachher.eintraege[0].titel == "Zellen unter dem Mikroskop")
        #expect(nachher.eintraege[0].erledigt)
        #expect(nachher.eintraege[0].materialien.map(\.pfad)
                == ["Bio/AB-Zelle.pdf", "/Volumes/Stick/film.mp4"])
        #expect(nachher.eintraege[0].links.map(\.adresse) == ["https://3ducation.org/"])
    }

    @Test("Die geschriebene Datei trägt die Schlüssel des Web-Dashboards")
    func schluessel() throws {
        let daten = try Planungsdatei.schreiben(try beispiel())
        let roh = try #require(try JSONSerialization.jsonObject(with: daten) as? [String: Any])
        #expect(roh["typ"] as? String == "unterrichtsplanung")
        #expect(roh["version"] as? Int == 2)
        for schluessel in ["titel", "erstellt", "geaendert", "basis", "start", "wochen",
                           "ersterSchultag", "frei", "ferien", "sperrzeiten", "fachfarben",
                           "klassen", "zellenfrei", "eintraege"] {
            #expect(roh[schluessel] != nil, "Schlüssel \(schluessel) fehlt")
        }
        let eintraege = try #require(roh["eintraege"] as? [[String: Any]])
        #expect(eintraege[0]["klasseId"] != nil)
        // Die Unterrichtstage je Zeile, aufsteigend als Zahlen.
        let klassen = try #require(roh["klassen"] as? [[String: Any]])
        #expect(klassen[0]["unterrichtstage"] as? [Int] == [1, 3])
        #expect(klassen[1]["unterrichtstage"] as? [Int] == [])
        let links = try #require(eintraege[0]["links"] as? [[String: Any]])
        #expect(links[0]["url"] as? String == "https://3ducation.org/")
        // Schrägstriche stehen unmaskiert in der Datei — wie bei JSON.stringify.
        let text = try #require(String(data: daten, encoding: .utf8))
        #expect(text.contains("Bio/AB-Zelle.pdf"))
        #expect(!text.contains("Bio\\/AB-Zelle.pdf"))
    }

    @Test("Eine vom Web-Dashboard geschriebene Datei wird gelesen")
    func webDatei() throws {
        let text = """
        {
          "typ": "unterrichtsplanung",
          "version": 2,
          "titel": "Aus dem Browser",
          "erstellt": "2026-08-12T15:56:12.345Z",
          "geaendert": "2026-08-12T16:10:00.000Z",
          "basis": "/Users/x/Alt",
          "start": "2026-08-12",
          "wochen": 6,
          "frei": ["2026-08-17", "kaputt"],
          "ferien": [{ "id": "f1", "name": "Herbst", "von": "2026-10-16", "bis": "2026-10-05" }],
          "fachfarben": { "  Mathematik ": "rot-mittel", "Physik": "gibtsnicht" },
          "klassen": [
            { "id": "k1", "name": "G5", "fach": "Biologie", "farbe": 3, "farbeManuell": true },
            { "id": "k1", "name": "G6", "fach": "Chemie", "farbe": "4" },
            { "fach": "Mathematik" }
          ],
          "zellenfrei": [
            { "klasseId": "k1", "woche": "2026-08-24" },
            { "klasseId": "k1", "woche": "2026-08-24" },
            { "klasseId": "unbekannt", "woche": "2026-08-24" }
          ],
          "eintraege": [
            { "id": "e1", "klasseId": "k1", "woche": 1, "titel": "A",
              "text": "Ein Text",
              "materialien": [{ "pfad": "Bio/AB.pdf" }, { "titel": "leer" }],
              "links": [{ "url": "javascript:alert(1)" }, { "url": "3ducation.org" }] },
            { "id": "e2", "klasseId": "k1", "woche": 99, "titel": "Zu weit hinten" },
            { "id": "e3", "klasseId": "weg", "woche": 0, "titel": "Fremder Kurs" }
          ]
        }
        """
        let planung = try Planungsdatei.lesen(try #require(text.data(using: .utf8)))

        #expect(planung.titel == "Aus dem Browser")
        #expect(planung.basis == "/Users/x/Alt")
        // Der Start wird auf den Montag gezogen.
        #expect(planung.start.iso == "2026-08-10")
        #expect(planung.wochen == 6)
        #expect(planung.ersterSchultag == nil)
        // Unlesbare Daten in `frei` fallen weg.
        #expect(planung.frei.count == 1)
        // Vertauschte Ferienangaben bleiben vertauscht — gedreht würden sie
        // beim nächsten Öffnen stillschweigend wirksam.
        #expect(planung.ferien[0].von.iso == "2026-10-16")
        #expect(planung.ferien[0].bis.iso == "2026-10-05")
        #expect(planung.ferien[0].ungueltig)
        // Fachschlüssel normalisiert, unbekannte Farbe verworfen.
        #expect(planung.fachfarben["mathematik"] == "rot-mittel")
        #expect(planung.fachfarben["physik"] == nil)
        #expect(planung.klassen.count == 3)
        #expect(Set(planung.klassen.map(\.id)).count == 3)
        #expect(planung.klassen[0].farbeManuell)
        #expect(Farbwelt.ton(planung.klassen[0].farbe).schluessel == "gruen-mittel")
        // Die einzige Biologiezeile trägt ihre Farbe von Hand — keine Fachfarbe.
        #expect(planung.fachfarbe("Biologie") == nil)
        // „4“ als Zeichenkette ist kein gültiger Farbwert — es wird neu vergeben.
        #expect(Farbwelt.istGueltig(planung.klassen[1].farbe))
        #expect(planung.fachfarbe("Chemie") == planung.klassen[1].farbe)
        #expect(planung.klassen[2].name == "Klasse/Kurs 3")
        #expect(Farbwelt.ton(planung.klassen[2].farbe).schluessel == "rot-mittel")
        // Doppelte und unbekannte Zellen fallen weg.
        #expect(planung.zellenfrei.count == 1)
        #expect(planung.eintraege.count == 1)
        #expect(planung.eintraege[0].text == "Ein Text")
        // Material ohne Pfad fällt weg, Titel wird aus dem Dateinamen gebildet.
        #expect(planung.eintraege[0].materialien.count == 1)
        #expect(planung.eintraege[0].materialien[0].titel == "AB.pdf")
        // javascript: wird abgewiesen, die zweite Adresse ergänzt.
        #expect(planung.eintraege[0].links.map(\.adresse) == ["https://3ducation.org/"])
        #expect(planung.eintraege[0].links[0].titel == "3ducation.org")
    }

    @Test("Fremde und beschädigte Dateien werden benannt")
    func fremdeDateien() throws {
        #expect(throws: Planungsfehler.self) {
            try Planungsdatei.lesen(try #require("[]".data(using: .utf8)))
        }
        #expect(throws: Planungsfehler.self) {
            try Planungsdatei.lesen(try #require("{\"typ\":\"etwasanderes\"}".data(using: .utf8)))
        }
        #expect(throws: Planungsfehler.self) {
            try Planungsdatei.lesen(try #require("{\"foo\":1}".data(using: .utf8)))
        }
        #expect(throws: Planungsfehler.self) {
            try Planungsdatei.lesen(try #require("kein json".data(using: .utf8)))
        }
        // Ohne Typ, ohne Fassung, mit älterer oder neuerer Fassung: benannt, nicht geraten.
        for (roh, erwartet) in [("{\"typ\":null,\"klassen\":[]}", "keine Unterrichtsplanung"),
                                ("{\"typ\":\"\",\"wochen\":4}", "keine Unterrichtsplanung"),
                                ("{\"typ\":\"unterrichtsplanung\",\"klassen\":[]}", "Fassung, die nicht mehr unterstützt wird"),
                                ("{\"typ\":\"unterrichtsplanung\",\"version\":1,\"klassen\":[]}", "Fassung, die nicht mehr unterstützt wird"),
                                ("{\"typ\":\"unterrichtsplanung\",\"version\":\"2\",\"klassen\":[]}", "Fassung, die nicht mehr unterstützt wird"),
                                // Die neuere Fassung mit dem ganzen Satz (W4-29). Die Web App rät seit 2.9.7 zur
                                // neuesten Web App (W5a-4 in leser_pruefen.py, E1794).
                                ("{\"typ\":\"unterrichtsplanung\",\"version\":3,\"klassen\":[]}",
                                 "Die Datei stammt aus einer neueren Fassung (3) und bleibt unangetastet — bitte die App "
                                 + "aktualisieren.")] {
            do {
                _ = try Planungsdatei.lesen(Data(roh.utf8))
                Issue.record("nicht abgewiesen: \(roh)")
            } catch let fehler as Planungsfehler {
                #expect(fehler.text.contains(erwartet), "\(roh): \(fehler.text)")
            }
        }
        let mitLeer = try Planungsdatei.lesen(
            try #require("{\"typ\":\"unterrichtsplanung\",\"version\":2,\"wochen\":4}".data(using: .utf8)))
        #expect(mitLeer.wochen == 4)

        let knapp = try Planungsdatei.lesen(try #require("{\"typ\":\"unterrichtsplanung\",\"version\":2,\"wochen\":4}".data(using: .utf8)))
        #expect(knapp.wochen == 4)
        #expect(knapp.titel == "Unterrichtsplanung")
    }

    @Test("Die Wochenzahl bleibt im erlaubten Bereich")
    func wochengrenzen() throws {
        func wochen(_ roh: String) throws -> Int {
            try Planungsdatei.lesen(try #require("{\"typ\":\"unterrichtsplanung\",\"version\":2,\"wochen\":\(roh)}".data(using: .utf8))).wochen
        }
        #expect(try wochen("0") == 52)
        #expect(try wochen("-3") == 1)
        #expect(try wochen("99") == 52)
        #expect(try wochen("\"12\"") == Kennwerte.wochenStandard, "eine Zeichenkette ist keine Zahl")
        #expect(try wochen("null") == 52)
    }

    @Test("Der Exportname wird entschärft")
    func exportname() {
        let heute = Tag.heute.iso
        #expect(Planungsdatei.exportName(titel: "Unterrichtsplanung 2026/27")
                == "Unterrichtsplanung_2026-27_\(heute).json")
        #expect(Planungsdatei.exportName(titel: "  Bio & Chemie: 5a  ")
                == "Bio_Chemie-_5a_\(heute).json")
        #expect(Planungsdatei.exportName(titel: "") == "Unterrichtsplanung_\(heute).json")
        #expect(Planungsdatei.exportName(titel: "&&&") == "Unterrichtsplanung_\(heute).json")
        #expect(Planungsdatei.exportName(titel: "Größen & Maße")
                == "Größen_Maße_\(heute).json")
    }

    @Test("Die Sicherungskopie trägt denselben Namen ohne Datum")
    func festerName() {
        #expect(Planungsdatei.festerName(titel: "Unterrichtsplanung 2026/27")
                == "Unterrichtsplanung_2026-27.json")
        #expect(Planungsdatei.festerName(titel: "  Bio & Chemie: 5a  ") == "Bio_Chemie-_5a.json")
        #expect(Planungsdatei.festerName(titel: "") == "Unterrichtsplanung.json")
        let heute = Tag.heute.iso
        #expect(Planungsdatei.exportName(titel: "Größen & Maße")
                == "Größen_Maße_\(heute).json")
        #expect(Planungsdatei.festerName(titel: "Größen & Maße") == "Größen_Maße.json")
    }

    /// Dateisysteme nehmen 255 Byte je Namensbestandteil; der Titel darf
    /// 500 Zeichen tragen, ein Umlaut zählt zwei Byte, ein Emoji vier.
    @Test("Der Dateiname bleibt unter der Byte-Grenze der Dateisysteme")
    func dateinameInBytes() {
        for titel in [String(repeating: "t", count: Planungsdatei.maxNamenslaenge),
                      String(repeating: "ä", count: Planungsdatei.maxNamenslaenge),
                      String(repeating: "😀", count: Planungsdatei.maxNamenslaenge)] {
            let mitDatum = Planungsdatei.exportName(titel: titel)
            let ohneDatum = Planungsdatei.festerName(titel: titel)
            #expect(mitDatum.utf8.count <= 255)
            #expect(ohneDatum.utf8.count <= 255)
            // Nicht mitten in ein Zeichen geschnitten.
            #expect(String(data: Data(mitDatum.utf8), encoding: .utf8) == mitDatum)
        }
        // Ein Emoji fällt der Entschärfung ohnehin zum Opfer; übrig bleibt der Ersatz.
        #expect(Planungsdatei.festerName(titel: String(repeating: "😀", count: 300))
                == "Unterrichtsplanung.json")
    }

    @Test("Was die Obergrenzen kappen, weist die Bilanz aus")
    func verlustbilanz() throws {
        let materialien = (1...250).map { #"{"pfad":"m\#($0).pdf"}"# }.joined(separator: ",")
        let links = (1...230).map { #"{"url":"https://a\#($0).org/"}"# }.joined(separator: ",")
        let roh = #"{"typ":"unterrichtsplanung","version":2,"titel":"Grenzfall","start":"2026-08-10","#
            + #""wochen":4,"klassen":[{"id":"k1","name":"5a","fach":"Bio"}],"#
            + #""eintraege":[{"id":"e1","klasseId":"k1","woche":0,"titel":"T","#
            + #""materialien":[\#(materialien)],"links":[\#(links)]}]}"#

        let (planung, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        #expect(planung.eintraege[0].materialien.count == Planungsdatei.maxMaterialien)
        #expect(planung.eintraege[0].links.count == Planungsdatei.maxLinks)
        #expect(bilanz.materialien == 250 - Planungsdatei.maxMaterialien)
        #expect(bilanz.links == 230 - Planungsdatei.maxLinks)
        #expect(!bilanz.istLeer)
        #expect(bilanz.verworfenes.contains("50 Materialien"))
        #expect(bilanz.verworfenes.contains("30 Weblinks")
                || bilanz.verworfenes.contains("30 Links"), "\(bilanz.verworfenes)")
    }

    @Test("Gekürzte Texte werden gezählt, nicht stillschweigend beschnitten")
    func gekuerzteTexte() throws {
        let langerText = String(repeating: "x", count: Planungsdatei.maxTextlaenge + 5_000)
        let langerTitel = String(repeating: "t", count: Planungsdatei.maxNamenslaenge + 200)
        let roh = #"{"typ":"unterrichtsplanung","version":2,"titel":"Kurz","start":"2026-08-10","wochen":4,"#
            + #""klassen":[{"id":"k1","name":"5a","fach":"Bio"}],"#
            + #""eintraege":[{"id":"e1","klasseId":"k1","woche":0,"#
            + #""titel":"\#(langerTitel)","text":"\#(langerText)"}]}"#

        let (planung, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        #expect(planung.eintraege[0].text.count == Planungsdatei.maxTextlaenge)
        #expect(planung.eintraege[0].titel.count == Planungsdatei.maxNamenslaenge)
        #expect(bilanz.gekuerzteTexte == 2)
        #expect(bilanz.hinweise == ["2 gekürzte Texte"])
    }

    /// Dieselben Fälle fährt `Web-App/vNN/leser_pruefen.py` gegen den Leser
    /// der Web App. Eine Grenze, die nur eine der beiden Fassungen
    /// kennt, lässt dieselbe Datei auf Mac und iPad Verschiedenes bedeuten.
    @Test("Die Grenzen des Lesers gelten wie in der Web App")
    func grenzenBeiderFassungen() throws {
        let langerPfad = String(repeating: "p", count: Planungsdatei.maxPfadlaenge + 200)
        let farben = (0..<(Planungsdatei.maxFachfarben + 100))
            .map { #""fach\#($0)":"blau-mittel""# }.joined(separator: ",")

        // Pfade messen an `maxPfadlaenge`, nicht an `maxNamenslaenge`.
        let pfade = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"#
            + #""basis":"\#(langerPfad)","#
            + #""klassen":[{"id":"k1","name":"5a","verwaltung":"\#(langerPfad)"}],"#
            + #""eintraege":[]}"#
        let (mitPfaden, pfadbilanz) = try Planungsdatei.lesenMitBilanz(Data(pfade.utf8))
        #expect(mitPfaden.basis.count == Planungsdatei.maxPfadlaenge)
        #expect(mitPfaden.klassen[0].verwaltung.count == Planungsdatei.maxPfadlaenge)
        #expect(pfadbilanz.gekuerzteTexte == 2)
        // Wortgleich zur Meldung, die die Web App zeigt.
        #expect(pfadbilanz.hinweise == ["2 gekürzte Texte"])

        // Die alten Feldnamen `basisordner` und `beschreibung` werden nicht
        // mehr gelesen — und zählen auch nicht als Verlust.
        let alteNamen = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","#
            + #""wochen":4,"basis":"","basisordner":"\#(langerPfad)","#
            + #""klassen":[{"id":"k1","name":"5a"}],"#
            + #""eintraege":[{"id":"e1","klasseId":"k1","woche":0,"titel":"T","beschreibung":"alt"}]}"#
        let (ohneAlt, ohneVerlust) = try Planungsdatei.lesenMitBilanz(Data(alteNamen.utf8))
        #expect(ohneAlt.basis.isEmpty && ohneAlt.eintraege[0].text.isEmpty)
        #expect(ohneVerlust.gekuerzteTexte == 0)

        let vieleFarben = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","#
            + #""wochen":4,"fachfarben":{\#(farben)},"klassen":[],"eintraege":[]}"#
        let (bunt, farbbilanz) = try Planungsdatei.lesenMitBilanz(Data(vieleFarben.utf8))
        #expect(bunt.fachfarben.count == Planungsdatei.maxFachfarben)
        #expect(farbbilanz.fachfarben == 100)
        // Sortiert gelesen: Welche wegfallen, darf nicht von der Reihenfolge
        // in der Datei abhängen.
        #expect(bunt.fachfarben["fach0"] == "blau-mittel")

        let zellen = (0..<10).map { _ in #"{"klasseId":"k1","woche":"2026-08-10"}"# }
            .joined(separator: ",")
        let doppelt = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","#
            + #""wochen":4,"klassen":[{"id":"k1","name":"5a"}],"#
            + #""frei":["2026-08-10","2026-08-10","krumm"],"#
            + #""zellenfrei":[\#(zellen)],"eintraege":[]}"#
        let (mengen, mengenbilanz) = try Planungsdatei.lesenMitBilanz(Data(doppelt.utf8))
        #expect(mengen.frei.count == 1)
        #expect(mengen.zellenfrei.count == 1)
        #expect(mengenbilanz.freieTage == 1)
    }

    /// Drei Stellen, an denen App und Web App leicht verschieden stutzen könnten —
    /// jede mit einer Wirkung auf die Daten, nicht nur auf die Anzeige.
    @Test("Gestutzt und verschluckt wird wie in der Web App")
    func stutzenBeiderFassungen() throws {
        // 1) `JSONSerialization` verschluckt genau EIN führendes U+FEFF je
        //    Zeichenkette. `JSON.parse` der Web App tut das nicht; ohne
        //    Nachbau hieße dasselbe Fach dort „\u{FEFF}mathe“ — ein zweites
        //    Fach mit eigener Farbe, und die Suche fände es nicht.
        let bom = "\u{FEFF}"
        let mitBOM = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","#
            + #""wochen":4,"titel":"\#(bom)Titel","#
            + #""klassen":[{"id":"k1","name":"\#(bom)5a","fach":"\#(bom)Mathe"}],"#
            + #""eintraege":[]}"#
        let (ohneVorspann, _) = try Planungsdatei.lesenMitBilanz(Data(mitBOM.utf8))
        #expect(ohneVorspann.titel == "Titel")
        #expect(ohneVorspann.klassen[0].name == "5a")
        #expect(ohneVorspann.klassen[0].fach == "Mathe")
        // Nur das erste, nur am Anfang.
        let innen = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","#
            + #""wochen":4,"titel":"a\#(bom)b","klassen":[],"eintraege":[]}"#
        #expect(try Planungsdatei.lesen(Data(innen.utf8)).titel == "a\u{FEFF}b")

        // 2) Kennungen werden an `.whitespaces` gestutzt — ein Zeilenumbruch
        //    bleibt stehen und macht die Kennung ungültig: Die Kennung wird ersetzt,
        //    das Vorhaben findet seine Zeile nicht. Die Web App stutzte mit
        //    `String.trim()` und fand damit eine Zeile, die die App nicht fand:
        //    Dasselbe Vorhaben stand dort im Raster und fehlte hier.
        //    Nur der Verweis, der die ersetzte Kennung wortgleich nennt, folgt ihr.
        let umbruch = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","#
            + #""wochen":4,"klassen":[{"id":"k1\n","name":"5a"}],"#
            + #""eintraege":[{"id":"e1","klasseId":"k1","woche":0,"titel":"T"},"#
            + #"{"id":"e2","klasseId":"k1\n","woche":0,"titel":"U"}]}"#
        let (mitUmbruch, umbruchbilanz) = try Planungsdatei.lesenMitBilanz(Data(umbruch.utf8))
        #expect(mitUmbruch.klassen[0].id != "k1\n" && Kennung.istGueltig(mitUmbruch.klassen[0].id))
        #expect(mitUmbruch.eintraege.map(\.titel) == ["U"])
        #expect(mitUmbruch.eintraege[0].klasseId == mitUmbruch.klassen[0].id)
        #expect(umbruchbilanz.vorhaben == 1)
        #expect(umbruchbilanz.ersetzteKennungen == 1)
        // Leerzeichen und Tabulator dagegen fallen auf beiden Seiten weg.
        let tabulator = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","#
            + #""wochen":4,"klassen":[{"id":"\tk1 ","name":"5a"}],"#
            + #""eintraege":[{"id":"e1","klasseId":"k1","woche":0,"titel":"T"}]}"#
        let (gestutzt, _) = try Planungsdatei.lesenMitBilanz(Data(tabulator.utf8))
        #expect(gestutzt.klassen[0].id == "k1")
        #expect(gestutzt.eintraege.count == 1)

        // 3) Der Fachschlüssel stutzt `.whitespacesAndNewlines` — dazu gehört
        //    U+0085, aber nicht U+FEFF. Genau umgekehrt hielt es die Web App.
        #expect(Farbwelt.fachSchluessel("\u{85}Mathe\u{2028}") == "mathe")
        #expect(Farbwelt.fachSchluessel("Mathe\u{FEFF}") == "mathe\u{FEFF}")
    }

    /// Der Abzugvergleich (erzeugte Grenzfälle, Werkzeug `abzug_pruefen.py`
    /// in der Web App) fand Abweichungen mit einer Ursache:
    /// `JSONSerialization` verschluckt das führende U+FEFF **jeder**
    /// Zeichenkette — auch in einem Wahrheitswert und in einem Schlüssel; die
    /// Web App tat es nur an den Stellen, die durch `textwert` gehen. Bei zwei
    /// danach gleichen Schlüsseln behält `JSONSerialization` den **ersten**
    /// (nachgemessen). Zahlen nimmt keiner der Leser aus Zeichenketten.
    /// Derselbe Fall steht in `leser_pruefen.py`.
    @Test("U+FEFF in Wahrheitswerten und Schlüsseln wird gelesen wie in der Web App — Zahlen nur als Zahlen")
    func vorspannBeiderFassungen() throws {
        let bom = "\u{FEFF}"
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","#
            + #""wochen":6,"#
            + #""fachfarben":{"\#(bom)mathe":"blau-mittel","mathe":"rot-hell"},"#
            + #""klassen":[{"id":"k1","name":"5a","fach":"Mathe","farbe":9,"#
            + #""farbeManuell":"\#(bom)","unterrichtstage":[3,"\#(bom)4"]}],"#
            + #""eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"T","#
            + #""erledigt":"\#(bom)","dringend":"\#(bom)x","#
            + #""hausaufgabe":"\#(bom)","hausaufgabenText":"\#(bom)S. 42"},"#
            + #"{"id":"e2","klasseId":"k1","woche":"\#(bom)1","titel":"Zahl als Zeichenkette"}]}"#
        let gelesen = try Planungsdatei.lesen(Data(roh.utf8))
        #expect(gelesen.wochen == 6)
        #expect(gelesen.klassen[0].farbe == 9)
        #expect(!gelesen.klassen[0].farbeManuell)
        #expect(gelesen.klassen[0].unterrichtstage == [.mittwoch], "„4“ als Zeichenkette ist kein Tag")
        #expect(gelesen.eintraege.count == 1, "die Woche als Zeichenkette ist keine Woche")
        #expect(gelesen.eintraege[0].woche == 1)
        #expect(!gelesen.eintraege[0].erledigt)
        #expect(gelesen.eintraege[0].dringend)
        #expect(!gelesen.eintraege[0].hausaufgabe, "ein bloßes U+FEFF ist die leere Zeichenkette")
        #expect(gelesen.eintraege[0].hausaufgabenText == "S. 42")
        #expect(gelesen.fachfarben["mathe"] == "blau-mittel", "der erste Schlüssel gilt")
    }

    /// Wie `farbe`: Was keinen Tag Montag bis Freitag nennt, fällt still weg,
    /// Dubletten fallen in der Menge zusammen — derselbe Fall steht in
    /// `leser_pruefen.py`, damit die Web App dieselbe Zeile gleich liest.
    @Test("Unterrichtstage werden gelesen wie in der Web App")
    func unterrichtstageBeiderFassungen() throws {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"#
            + #""klassen":[{"id":"k1","name":"5a","#
            + #""unterrichtstage":[5,"3",3,0,6,1.9,true,"x",null,-1,1]},"#
            + #"{"id":"k2","name":"5b","unterrichtstage":"Mo"},{"id":"k3","name":"5c"}],"#
            + #""eintraege":[]}"#
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        #expect(gelesen.klassen[0].unterrichtstage == [.montag, .mittwoch, .freitag])
        #expect(gelesen.klassen[0].unterrichtstage.gespeichert == [1, 3, 5])
        #expect(gelesen.klassen[1].unterrichtstage.isEmpty)
        #expect(gelesen.klassen[2].unterrichtstage.isEmpty)
        // Kein Verlust im Sinne der Bilanz: Es fehlt nichts, das je galt.
        #expect(bilanz.istLeer)
    }

    @Test("Eine gewöhnliche Planung geht ohne Verlust durch")
    func bilanzLeer() throws {
        let (_, bilanz) = try Planungsdatei.lesenMitBilanz(try Planungsdatei.schreiben(beispiel()))
        #expect(bilanz.istLeer)
        #expect(bilanz.verworfenes.isEmpty)
        #expect(bilanz.hinweise.isEmpty)
    }

    /// Kennungen sind Struktur: Was leer, doppelt, zu lang oder außerhalb des
    /// Musters ist, bekommt eine neue und wird gezählt — in allen vier Listen,
    /// nicht nur bei Zeilen und Vorhaben (Befund B16). Steuerzeichen fallen aus
    /// Texten heraus, ein Nicht-Objekt in `klassen` wird verworfen statt als
    /// leere Zeile nachgebildet, und zwei Fachfarben-Schlüssel, die sich nur
    /// in der Unicode-Form unterscheiden, sind einer. Derselbe Fall steht in
    /// `leser_pruefen.py`.
    @Test("Kennungen, Steuerzeichen und Nicht-Objekte werden gelesen wie in der Web App")
    func formatstrengeBeiderFassungen() throws {
        let lang = String(repeating: "x", count: Planungsdatei.maxKennungslaenge + 1)
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"#
            + #""titel":"Ti\u0000tel\u202E","#
            + #""fachfarben":{"\u00E9":"blau-mittel","e\u0301":"rot-hell"},"#
            + #""ferien":[{"id":"f1","name":"Herbst","von":"2026-10-05","bis":"2026-10-16"},"#
            + #"{"id":"f1","name":"Weihnachten","von":"2026-12-21","bis":"2027-01-01"}],"#
            + #""sperrzeiten":[{"id":"s1","name":"A","von":"2026-09-01","bis":"2026-09-02"},"#
            + #"{"id":"s1","name":"B","von":"2026-09-03","bis":"2026-09-04"},"#
            + #"{"id":"","name":"C","von":"2026-09-07","bis":"2026-09-08"}],"#
            + #""klassen":[{"id":"K_1.a:b","name":"5a","fach":"\u00E9"},"kaputt","#
            + #"{"id":"\#(lang)","name":"5b"},{"id":"k 3","name":"5c"},{"id":"-k4","name":"5d"}],"#
            + #""eintraege":[{"id":"e1","klasseId":"K_1.a:b","woche":0,"titel":"T","#
            + #""kommentar":"links\u2066rechts\u2069"}]}"#
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        #expect(gelesen.titel == "Titel")
        #expect(gelesen.eintraege[0].kommentar == "linksrechts")
        #expect(bilanz.bereinigteTexte == 2)

        #expect(gelesen.ferien.count == 2)
        #expect(gelesen.ferien[0].id == "f1")
        #expect(gelesen.ferien[1].id != "f1" && Kennung.istGueltig(gelesen.ferien[1].id))
        #expect(gelesen.sperrzeiten.count == 3)
        #expect(Set(gelesen.sperrzeiten.map(\.id)).count == 3)

        #expect(gelesen.klassen.count == 4, "das Nicht-Objekt ist keine Zeile")
        #expect(bilanz.klassen == 1)
        #expect(gelesen.klassen[0].id == "K_1.a:b")
        for zeile in gelesen.klassen.dropFirst() {
            #expect(Kennung.istGueltig(zeile.id) && !zeile.id.hasPrefix("-") && zeile.id != "k 3")
        }
        // Weihnachten, B, C, die überlange, die mit Leerzeichen, die mit Bindestrich vorn.
        #expect(bilanz.ersetzteKennungen == 6)
        #expect(bilanz.hinweise == ["2 bereinigte Texte", "6 ersetzte Kennungen"])

        // NFC: ein Schlüssel; von zweien gewinnt der in Codepunkt-Ordnung erste
        // (e + U+0301 vor é), und die Zeile mit Fach „é“ findet ihn.
        #expect(gelesen.fachfarben.count == 1)
        #expect(gelesen.fachfarben["\u{E9}"] == "rot-hell")
        #expect(gelesen.klassen[0].farbe == Farbwelt.tonNachSchluessel["rot-hell"]?.stelle)
    }

    /// Ein Verweis folgt einer ersetzten Kennung — genannt, wie die Datei sie
    /// bei der Zeile nannte; eine doppelte bleibt bei der ersten Zeile, die sie
    /// trug. Derselbe Fall in `leser_pruefen.py`.
    @Test("Verweise folgen einer ersetzten Kennung wie in der Web App")
    func verweiseBeiderFassungen() throws {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"#
            + #""klassen":[{"id":"k 1","name":"5a"},{"id":"k2","name":"5b"},"#
            + #"{"id":"k2","name":"5c"},{"id":" k4","name":"5d"}],"#
            + #""zellenfrei":[{"klasseId":"k 1","woche":"2026-08-10"},{"klasseId":"k2","woche":"2026-08-10"}],"#
            + #""sperrzeiten":[{"id":"s1","name":"S","von":"2026-08-17","bis":"2026-08-18","#
            + #""kurse":["k 1","k2"," k4","k 1"]}],"#
            + #""eintraege":[{"id":"e1","klasseId":"k 1","woche":0,"titel":"A"},"#
            + #"{"id":"e2","klasseId":"k2","woche":0,"titel":"B"},"#
            + #"{"id":"e3","klasseId":" k4","woche":0,"titel":"C"},"#
            + #"{"id":"e4","klasseId":"k4","woche":0,"titel":"D"}]}"#
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        func zeile(_ id: String) -> Int? { gelesen.klassen.firstIndex { $0.id == id } }
        #expect(gelesen.klassen.count == 4)
        #expect(gelesen.eintraege.map { zeile($0.klasseId) } == [0, 1, 3, 3])
        #expect(Set(gelesen.zellenfrei.map { zeile($0.klasseId) }) == [0, 1])
        #expect(gelesen.sperrzeiten[0].kurse.map(zeile) == [0, 1, 3])
        #expect(bilanz.vorhaben == 0 && bilanz.freieZellen == 0)
        #expect(bilanz.hinweise == ["2 ersetzte Kennungen"], "„k 1“ und die doppelte „k2“; „ k4“ ist nur gestutzt")
    }

    /// Gemerkt wird ein Wert, der nach dem Stutzen nicht leer ist, nicht
    /// Kennung einer früheren Zeile ist und noch keiner Zeile gehört: Die
    /// leere Kennung wird nie Verweis, ein Duplikat mit Leerraum zieht seine
    /// Verweise nach. Derselbe Fall in `leser_pruefen.py`.
    @Test("Die leere Kennung wird kein Verweis, ein Duplikat mit Leerraum zieht seine Verweise nach — wie in der Web App")
    func verweisregelBeiderFassungen() throws {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"#
            + #""klassen":[{"id":"k1","name":"5a"},{"id":" k1","name":"5b"},{"id":"","name":"5c"},"#
            + #"{"name":"5d"},{"id":7,"name":"5e"}],"#
            + #""zellenfrei":[{"klasseId":"","woche":"2026-08-10"},{"klasseId":" k1","woche":"2026-08-10"}],"#
            + #""sperrzeiten":[{"id":"s1","name":"S","von":"2026-08-17","bis":"2026-08-18","kurse":[""," k1","k1"]}],"#
            + #""eintraege":[{"id":"e1","klasseId":" k1","woche":0,"titel":"A"},"#
            + #"{"id":"e2","klasseId":"k1","woche":0,"titel":"B"},"#
            + #"{"id":"e3","klasseId":"","woche":0,"titel":"C"},"#
            + #"{"id":"e4","woche":0,"titel":"D"},"#
            + #"{"id":"e5","klasseId":7,"woche":0,"titel":"E"}]}"#
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        func zeile(_ id: String) -> Int? { gelesen.klassen.firstIndex { $0.id == id } }
        #expect(gelesen.klassen.count == 5)
        #expect(gelesen.eintraege.map(\.titel) == ["A", "B"], "ohne Kennung hängt kein Vorhaben an einer Zeile")
        #expect(gelesen.eintraege.map { zeile($0.klasseId) } == [1, 0], "„ k1“ meint die zweite Zeile")
        #expect(gelesen.zellenfrei.map { zeile($0.klasseId) } == [1])
        #expect(gelesen.sperrzeiten[0].kurse.map(zeile) == [0, 1])
        #expect(bilanz.vorhaben == 3 && bilanz.freieZellen == 1 && bilanz.ersetzteKennungen == 4)
        #expect(bilanz.verworfenes + bilanz.hinweise == ["3 Vorhaben", "1 freie Zelle", "4 ersetzte Kennungen"])
    }

    /// Texte sind Zeichenketten: Zahl und Wahrheitswert im Textfeld gelten als
    /// leer — `NSNumber.stringValue` und `String(zahl)` schrieben 1e16 und 1e-7
    /// verschieden. Derselbe Fall in `leser_pruefen.py`.
    @Test("Zahl und Wahrheitswert im Textfeld gelten als leer — wie in der Web App")
    func texteBeiderFassungen() throws {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"titel":1e16,"#
            + #""klassen":[{"id":"k1","name":true,"fach":1.5,"notiz":12345678901234567890}],"#
            + #""eintraege":[{"id":"e1","klasseId":"k1","woche":0,"titel":1e-7,"text":7,"#
            + #""kommentar":false,"statusGeaendert":0}]}"#
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        #expect(gelesen.titel == "Unterrichtsplanung")
        #expect(gelesen.klassen[0].name == "Klasse/Kurs 1" && gelesen.klassen[0].fach == "" && gelesen.klassen[0].notiz == "")
        #expect(gelesen.eintraege.count == 1)
        #expect(gelesen.eintraege[0].titel == "" && gelesen.eintraege[0].text == "")
        #expect(gelesen.eintraege[0].kommentar == "" && gelesen.eintraege[0].statusGeaendert == "")
        #expect(bilanz.istLeer)
        #expect(Planungsdatei.text(1e16) == "" && Planungsdatei.text(true) == "" && Planungsdatei.text(nil) == "")
        #expect(Planungsdatei.text("1e16") == "1e16")
    }
}

// ── Sicherungskopie beim Beenden ──────────────────────────────────────────

@Suite("Sicherungskopie beim Beenden")
@MainActor
struct SicherungskopiePruefungen {

    /// Die Vorbedingung für jede Prüfung dieser Reihe, hart statt gemeldet:
    /// Ohne eigenen Ablageort schriebe jedes `autoexportAktiv = …` über die
    /// `didSet` in die Voreinstellungen des laufenden Prozesses, und `Ablage`
    /// zeigte auf die echte Planung.
    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    /// Ein eigener Ordner je Prüfung — geschrieben wird nur dorthin.
    private func ordner() throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "autoexport-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func planung() throws -> Planung {
        var p = Planung.leer(titel: "Kopie & Test", start: try #require(Tag(iso: "2026-08-03")),
                             wochen: 4, basis: "", klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                             fachfarben: [:])
        p.eintraege = [Vorhaben(id: "e-1", klasseId: p.klassen[0].id, woche: 1,
                                titel: "Bits und Bytes", text: "", erledigt: false,
                                materialien: [], links: [])]
        return p
    }

    @Test("Die Kopie landet als lesbare Planung im gewählten Ordner")
    func kopieWirdGeschrieben() throws {
        let ziel = try ordner()
        defer { try? FileManager.default.removeItem(at: ziel) }

        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.autoexportOrdner = ziel.path
        speicher.autoexportAktiv = true
        // Nur verschlüsselt: Gelesen wird durch den Tresor der Sitzung.
        try speicher.pruefverschluesselung()

        #expect(speicher.autoexportAusfuehren())

        let datei = ziel.appending(component: "Kopie_Test.json")
        let tresor = try #require(speicher.tresor)
        let gelesen = try Planungsdatei.lesen(try tresor.oeffnen(try Data(contentsOf: datei)))
        #expect(gelesen.titel == "Kopie & Test")
        #expect(gelesen.eintraege.count == 1)
        #expect(speicher.letzterAutoexport != nil)
    }

    /// RB5-2 (seit 2.9.7, E1703): Die Erläuterung zur Kopie steht nur in den Einstellungen — darum am Quelltext, im
    /// ganzen Wortlaut.
    @Test("Die Erläuterung zur Kopie in den Einstellungen im ganzen Wortlaut")
    func erlaeuterungZurKopie() throws {
        let satzOderNil = try HuelltabellePruefungen.satz("Oberflaeche/Dialoge/WeitereDialoge.swift",
                                                          ab: "Die laufende Autosicherung bleibt davon unberührt")
        let satz = try #require(satzOderNil)
        #expect(satz == "Die laufende Autosicherung bleibt davon unberührt — sie ist weiterhin der maßgebliche Stand. "
                + "Die App schreibt die Kopie bei jedem Beenden unter demselben Namen neu, und die Web App liest genau "
                + "diese Datei. Die App liest im Zielordner nur die Statusdatei der Web App und räumt dort nie auf.",
                Comment(rawValue: satz))
    }

    @Test("Ohne Einstellung wird nichts geschrieben")
    func abgeschaltetSchreibtNichts() throws {
        let ziel = try ordner()
        defer { try? FileManager.default.removeItem(at: ziel) }

        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.autoexportOrdner = ziel.path
        speicher.autoexportAktiv = false

        #expect(!speicher.autoexportAusfuehren())
        #expect(try FileManager.default.contentsOfDirectory(atPath: ziel.path).isEmpty)

        speicher.autoexportAktiv = true
        speicher.autoexportOrdner = ""
        #expect(!speicher.autoexportAusfuehren())
    }

    @Test("Ein fehlender Zielordner wird gemeldet, nicht angelegt")
    func fehlenderOrdner() throws {
        let ziel = try ordner()
        let weg = ziel.appending(component: "nicht-da", directoryHint: .isDirectory)

        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.autoexportOrdner = weg.path
        speicher.autoexportAktiv = true

        #expect(!speicher.autoexportAusfuehren(vomNutzer: true))
        #expect(!FileManager.default.fileExists(atPath: weg.path))
        #expect(speicher.meldungen.contains { $0.art == .warnung })
        try? FileManager.default.removeItem(at: ziel)
    }

    /// Ein Prüflauf darf in den Einstellungen des Nutzers nichts hinterlassen —
    /// **auch nichts wegnehmen.** Die vorgemerkte Autoexport-Warnung wird beim
    /// Anzeigen verbraucht; lief das Löschen an `Einstellungen` vorbei, nahm ein
    /// Prüflauf sie dem Nutzer weg.
    @Test("Im Prüflauf bleiben die Einstellungen unberührt — auch beim Löschen")
    func einstellungenBleibenUnberuehrt() {
        let schluessel = "unterrichtsplanung.pruefung.\(UUID().uuidString)"
        UserDefaults.standard.set("vorher", forKey: schluessel)
        defer { UserDefaults.standard.removeObject(forKey: schluessel) }

        Einstellungen.setzen("nachher", schluessel)
        #expect(UserDefaults.standard.string(forKey: schluessel) == "vorher")

        Einstellungen.entfernen(schluessel)
        #expect(UserDefaults.standard.string(forKey: schluessel) == "vorher",
                "Löschen ist auch Schreiben")
    }

    // ── Der Ordner wandert ──────────────────────────────────────────

    @Test("Ein umbenannter Zielordner wird über das Lesezeichen wiedergefunden")
    func lesezeichenFindetUmbenannten() throws {
        let ziel = try ordner()
        let speicher = Planungsspeicher(vorschau: try planung())
        try speicher.pruefverschluesselung()
        speicher.autoexportZielSetzen(ziel.path)
        #expect(speicher.autoexportAktiv, "die Wahl schaltet die Kopie mit ein")
        #expect(speicher.autoexportAusfuehren())

        let neuerName = ziel.deletingLastPathComponent()
            .appending(component: "umbenannt-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: ziel, to: neuerName)
        defer { try? FileManager.default.removeItem(at: neuerName) }

        #expect(speicher.autoexportAusfuehren(), "das Lesezeichen zeigt weiter auf denselben Ordner")
        // Verglichen wird die aufgelöste Form: Lesezeichen `/private/var/…`, Prüfordner `/var/…`.
        #expect(Systemzugriff.vereinheitlicht(speicher.autoexportOrdner)
                == Systemzugriff.vereinheitlicht(neuerName.path), "der Pfad wird nachgeführt")
        #expect(FileManager.default.fileExists(
            atPath: neuerName.appending(component: "Kopie_Test.json").path))
    }

    @Test("Ein gelöschter Zielordner wird als solcher benannt")
    func geloeschterOrdnerWirdBenannt() throws {
        let ziel = try ordner()
        let speicher = Planungsspeicher(vorschau: try planung())
        try speicher.pruefverschluesselung()
        speicher.autoexportZielSetzen(ziel.path)
        #expect(speicher.autoexportAusfuehren())

        try FileManager.default.removeItem(at: ziel)

        #expect(!speicher.autoexportAusfuehren(vomNutzer: true))
        let warnung = try #require(speicher.meldungen.last { $0.art == .warnung })
        #expect(warnung.text.contains("nicht mehr da"),
                "„nicht mehr da“ und „ließ sich nicht schreiben“ sind zwei Lagen")
    }

    @Test("Ein Zielordner aus einer älteren Fassung bekommt sein Lesezeichen nachgereicht")
    func lesezeichenNachgereicht() throws {
        let ziel = try ordner()
        let speicher = Planungsspeicher(vorschau: try planung())
        try speicher.pruefverschluesselung()
        // Eine Einstellung ohne Lesezeichen: ein Pfad, sonst nichts.
        speicher.autoexportOrdner = ziel.path
        speicher.autoexportAktiv = true
        speicher.lesezeichenNachruesten()

        let neuerName = ziel.deletingLastPathComponent()
            .appending(component: "spaeter-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: ziel, to: neuerName)
        defer { try? FileManager.default.removeItem(at: neuerName) }

        #expect(speicher.autoexportAusfuehren(), "auch die alte Einstellung findet ihren Ordner wieder")
    }

    // ── Ersteinrichtung ─────────────────────────────────────────────

    @Test("Gefragt wird genau einmal — und nie im Prüflauf")
    func ersteinrichtungFaellig() {
        let faellig = Planungsspeicher.ersteinrichtungFaellig

        #expect(faellig(false, "", false), "erster Start, nichts gewählt, nie gefragt")
        #expect(!faellig(false, "", true), "beantwortet ist beantwortet — auch „Später“")
        #expect(!faellig(false, "/tmp/irgendwo", false),
                "wer den Ordner schon hat, hat die Frage längst beantwortet")
        #expect(!faellig(true, "", false), "ein Prüflauf fragt nichts")
    }

    @Test("Im Prüflauf öffnet die Frage kein Blatt")
    func ersteinrichtungSchweigtImPruefstand() throws {
        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.ersteinrichtungPruefen()
        #expect(speicher.offenerDialog == nil)
    }

    // Drei Fragen: erst die Verschlüsselung, dann die Kopie, zuletzt die Updates.

    @Test("Verschlüsselung zuerst: Einrichten, Abbrechen, Weiter, Einschalten — dann Kopie und Updates")
    func ersteinrichtungInSchritten() throws {
        typealias Schritt = Planungsspeicher.Ersteinrichtungsschritt
        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.ersteinrichtungOeffnen()
        #expect(speicher.offenerDialog == .ersteinrichtung)
        #expect(speicher.ersteinrichtungsschritt == Schritt.verschluesselung)

        speicher.ersteinrichtungEinrichten()
        #expect(speicher.ersteinrichtungsschritt == Schritt.passphrase)
        speicher.ersteinrichtungAbbrechen()
        #expect(speicher.ersteinrichtungsschritt == Schritt.verschluesselung,
                "Abbrechen führt zur Frage zurück")
        #expect(!speicher.verschluesselt)

        speicher.ersteinrichtungEinrichten()
        #expect(throws: (any Error).self, "zu kurz — der Schritt bleibt stehen") {
            try speicher.ersteinrichtungWeiter(passphrase: "kurz")
        }
        #expect(speicher.ersteinrichtungsschritt == Schritt.passphrase)
        speicher.ersteinrichtungEinschalten()
        #expect(!speicher.verschluesselt, "ohne Blatt schaltet nichts")

        try speicher.ersteinrichtungWeiter(passphrase: "Ein Satz, den man behält")
        var schluessel: String?
        if case .blatt(let s) = speicher.ersteinrichtungsschritt { schluessel = s }
        #expect((schluessel?.count ?? 0) > 20, "das Blatt zeigt den Wiederherstellungsschlüssel")
        #expect(!speicher.verschluesselt, "scharf ist erst nach dem bestätigten Blatt")
        speicher.ersteinrichtungEinschalten()
        #expect(speicher.verschluesselt)
        #expect(speicher.wicklungen.map(\.art).sorted() == ["passphrase", "wiederherstellung"])
        #expect(speicher.ersteinrichtungsschritt == Schritt.sicherung)

        // Die dritte Frage — „Einschalten“ zählt als Antwort und erlaubt.
        speicher.ersteinrichtungZuUpdates()
        #expect(speicher.ersteinrichtungsschritt == Schritt.updates)
        #expect(!speicher.updatesGefragt)
        speicher.ersteinrichtungUpdates(erlauben: true)
        #expect(speicher.updatesGefragt && speicher.updatesErlaubt)

        // Die vierte Frage — die Materialliste von 3ducation.org (E176).
        #expect(speicher.ersteinrichtungsschritt == Schritt.materialien)
        #expect(!speicher.materialienGefragt)
        speicher.ersteinrichtungMaterialien(erlauben: true)
        #expect(speicher.materialienGefragt && speicher.materialienErlaubt)

        // Eine versiegelte Planung als erste: nur noch die zweite und dritte Frage.
        speicher.offenerDialog = nil
        speicher.ersteinrichtungOeffnen()
        #expect(speicher.ersteinrichtungsschritt == Schritt.sicherung)
    }

    @Test("Überspringen lässt die Verschlüsselung aus und führt zur Kopie — „Nicht jetzt“ zählt als Antwort")
    func ersteinrichtungUeberspringen() throws {
        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.ersteinrichtungOeffnen()
        speicher.ersteinrichtungUeberspringen()
        #expect(speicher.ersteinrichtungsschritt == .sicherung)
        #expect(!speicher.verschluesselt)
        #expect(speicher.wicklungen.isEmpty)

        speicher.ersteinrichtungZuUpdates()
        speicher.ersteinrichtungUpdates(erlauben: false)
        #expect(speicher.updatesGefragt && !speicher.updatesErlaubt,
                "„Nicht jetzt“ ist eine Antwort — gefragt wird nicht wieder")
        #expect(speicher.ersteinrichtungsschritt == .materialien)
        speicher.ersteinrichtungMaterialien(erlauben: false)
        #expect(speicher.materialienGefragt && !speicher.materialienErlaubt,
                "auch die vierte Frage: „Nicht jetzt“ zählt")
    }

    /// Was die Hauptansicht tut, nachdem ein Blatt geschlossen ist — mit
    /// **ihrer** Folge, nicht einer nachgebauten: `angeboteUndFragenPruefen()`
    /// ist dieselbe Funktion, die `onChange(of: offenerDialog)` ruft. Die
    /// Nachwahl bleibt aus, sie braucht einen Sandbox.
    private func nachDemBlatt(_ s: Planungsspeicher) {
        s.naechstenDialogOeffnen()
        s.angeboteUndFragenPruefen()
    }

    /// B67 (v77, E239): Auf dem Weg „Verschlüsselung überspringen → Ordner
    /// wählen …“ gibt es noch keinen Schlüssel. Die Kopie gibt es nur
    /// verschlüsselt, also richtet die App sie ein — und ihr Blatt **ersetzt**
    /// das der Ersteinrichtung, nach der zweiten von vier Fragen. Bis 1.9.5
    /// fielen die Fragen drei und vier damit auf die beiden Ersatzblätter
    /// zurück, die eigentlich für ältere Planungen gedacht sind, und die Tour
    /// kam vor ihnen. Seit 1.9.6 kehrt die Ersteinrichtung zurück.
    ///
    /// Geprüft wird die Folge, die der Abschluss des Ordnerdialogs auslöst —
    /// der Dialog selbst ist ein `NSOpenPanel` und geht hier nicht auf.
    ///
    /// **Der dritte Ausgang, seit v78 (AN3):** Der Übergang kann auch
    /// *scheitern* — die dreiundzwanzigste Review hat ausdrücklich nach ihm
    /// gefragt, und geprüft war er nicht. Er trägt, weil die Rückkehr am
    /// Merker `ersteinrichtungFortsetzen` hängt und nicht am Rückruf
    /// `nachEinrichtung`: Der Rückruf schaltet die Sicherungskopie ein — das
    /// soll nach einem Fehlschlag gerade **nicht** geschehen —, der Merker
    /// führt die Befragung zu Ende, und das soll immer geschehen. Zwei
    /// getrennte Dinge, darum überlebt der Merker jeden Ausgang.
    @Test("Wird zwischendurch die Verschlüsselung eingerichtet, wird die Ersteinrichtung zu Ende geführt (B67)",
          arguments: ["eingerichtet", "abgebrochen", "gescheitert"])
    func ersteinrichtungUeberDieVerschluesselung(_ ausgang: String) throws {
        let ziel = try ordner()
        defer { try? FileManager.default.removeItem(at: ziel) }
        let s = Planungsspeicher(vorschau: try planung())
        s.tourAnbieten = true
        s.ersteinrichtungOeffnen()
        s.ersteinrichtungUeberspringen()
        #expect(s.ersteinrichtungsschritt == .sicherung, "Frage zwei: die Sicherungskopie")

        // „Ordner wählen …“ — was `ErsteinrichtungDialog.waehlen()` und der
        // Abschluss des Ordnerdialogs ohne Schlüssel tun.
        s.ersteinrichtungBeantwortet()
        s.autoexportZielOhneTresor(ziel.path)
        s.ersteinrichtungZuUpdates()
        #expect(!s.ersteinrichtungFaellig, "die zweite Frage gilt als beantwortet")
        #expect(s.naechsterDialog == .verschluesselung, "das Blatt der Ersteinrichtung ist abgelöst")

        nachDemBlatt(s)
        #expect(s.offenerDialog == .verschluesselung)
        switch ausgang {
        case "eingerichtet":
            let fortsetzung = s.nachEinrichtung
            s.nachEinrichtung = nil
            fortsetzung?()
        case "gescheitert":
            // Schritt 2 ohne Vorbereitung: Der Übergang wird zurückgenommen,
            // und die Sicherungskopie bleibt aus. Der Rückruf bleibt hier für
            // einen zweiten Anlauf stehen — richtig so: Gelingt der Übergang
            // später, soll die Kopie angehen.
            //
            // **Was dieser Ausgang deckt und was nicht:** Er ist der einzige
            // Fehlweg, der an einem Vorschau-Speicher erreichbar ist — eine
            // gesperrte Ablage (`schutzuebergangGesperrt`) gibt es dort nicht,
            // `schreibsperrgrund` ist in der Vorschau immer nil. Geprüft wird
            // damit das zurückgenommene Ergebnis. Der andere Fehlweg löscht
            // zusätzlich den Rückruf — dass **das** den Merker nicht mitnimmt,
            // zeigt der Ausgang „abgebrochen“, der genau das tut. Zusammen
            // decken die drei Ausgänge den Mechanismus ab.
            let ergebnis = s.verschluesselungEinschalten()
            #expect(ergebnis.ablage == .zurueckgenommen("es liegt keine Vorbereitung vor"),
                    "der Übergang ist gescheitert")
            #expect(!s.autoexportAktiv, "nach einem Fehlschlag bleibt die Sicherungskopie aus")
        default:
            s.verschluesselungVerwerfen()
        }
        s.offenerDialog = nil

        // Frage drei kommt zurück — im Blatt der Ersteinrichtung, nicht als
        // Ersatzblatt, und vor der Tour.
        nachDemBlatt(s)
        #expect(s.offenerDialog == .ersteinrichtung,
                "\(ausgang): Die Ersteinrichtung wird fortgesetzt")
        #expect(s.ersteinrichtungsschritt == .updates, "\(ausgang): bei der dritten Frage")

        s.ersteinrichtungUpdates(erlauben: false)
        #expect(s.ersteinrichtungsschritt == .materialien, "Frage vier im selben Blatt")
        s.ersteinrichtungMaterialien(erlauben: false)
        s.offenerDialog = nil

        // Und erst jetzt die Tour.
        nachDemBlatt(s)
        #expect(s.offenerDialog == .tour, "\(ausgang): Die Tour kommt zuletzt")
        #expect(s.updatesGefragt && s.materialienGefragt, "alle vier Fragen sind beantwortet")
        #expect(!s.ersteinrichtungFortsetzen, "nichts bleibt vorgemerkt")
    }

    /// E239 (v77), zweiter Teil: Die Fragen kommen vor dem Angebot der Tour.
    ///
    /// **Was hier nicht geprüft werden kann:** Die beiden Ersatzblätter
    /// (`updateNachfrage`, `materialNachfrage`) sind im Prüflauf absichtlich
    /// stumm — `updateNachfrageFaellig` und `materialNachfrageFaellig` tragen
    /// `!pruefstand` in ihrer Bedingung, damit ein Lauf nicht an einem Blatt
    /// hängen bleibt. Die Stellung beider vor der Tour lässt sich darum nur an der
    /// Bedingung selbst zeigen, nicht am geöffneten Blatt; am Paket prüft es
    /// der Live-Test. Prüfbar ist der Teil, an dem B67 hängt: dass die
    /// fortgesetzte Ersteinrichtung das Fenster vor der Tour bekommt.
    @Test("Steht die Ersteinrichtung noch aus, bekommt sie das Fenster vor der Tour")
    func ersteinrichtungVorDerTour() throws {
        let s = Planungsspeicher(vorschau: try planung())
        s.tourAnbieten = true
        s.ersteinrichtungsschritt = .updates
        s.ersteinrichtungFortsetzen = true
        s.angeboteUndFragenPruefen()
        #expect(s.offenerDialog == .ersteinrichtung, "die offene Frage zuerst")
        #expect(s.tourAnbieten, "das Angebot der Tour steht noch aus")

        // Beantwortet, Blatt zu — jetzt ist die Tour an der Reihe.
        s.ersteinrichtungUpdates(erlauben: false)
        s.ersteinrichtungMaterialien(erlauben: false)
        s.offenerDialog = nil
        nachDemBlatt(s)
        #expect(s.offenerDialog == .tour)
    }

    /// Die Folge steht an **einer** Stelle, auch dort, wo die Tour nicht
    /// gehört (v77): Beim Erscheinen des Fensters ruft die Hauptansicht
    /// `angeboteUndFragenPruefen(mitTour: false)` — die Tour gehört zur neuen
    /// Planung, eine geladene ist keine neue. Bis dahin standen die drei
    /// Fragen dort einzeln; eine Folge, die zweimal geschrieben steht, läuft
    /// auseinander. Der Schalter sagt es ausdrücklich, statt sich darauf zu
    /// verlassen, dass `tourAnbieten` beim Start ohnehin falsch ist.
    @Test("Ohne Tour: Die Fragen kommen, das Angebot der Tour nicht — auch wenn es anstünde")
    func fragenOhneTour() throws {
        let s = Planungsspeicher(vorschau: try planung())
        s.tourAnbieten = true
        s.ersteinrichtungsschritt = .updates
        s.ersteinrichtungFortsetzen = true

        s.angeboteUndFragenPruefen(mitTour: false)
        #expect(s.offenerDialog == .ersteinrichtung, "die offene Frage kommt")
        s.ersteinrichtungUpdates(erlauben: false)
        s.ersteinrichtungMaterialien(erlauben: false)
        s.offenerDialog = nil

        s.angeboteUndFragenPruefen(mitTour: false)
        #expect(s.offenerDialog == nil, "ohne Tour bleibt es zu")
        #expect(s.tourAnbieten, "das Angebot steht weiterhin aus — nur nicht hier")

        // Mit Tour — der gewöhnliche Weg nach dem Schließen eines Blatts.
        s.angeboteUndFragenPruefen()
        #expect(s.offenerDialog == .tour)
    }

    /// Dieselbe Reihenfolge an den Bedingungen: Sind die Fragen drei und vier
    /// fällig (eine Planung, die älter ist als sie), stehen sie vor der Tour
    /// in `angeboteUndFragenPruefen()` — nachgewiesen an der Entscheidung
    /// ohne ihre drei Quellen, die es dafür gibt.
    @Test("Bei einer älteren Planung sind beide Ersatzblätter fällig — sie stehen vor dem Angebot der Tour")
    func ersatzblaetterVorDerTour() throws {
        // Ersteinrichtung beantwortet (Zielordner steht), Fragen drei und vier
        // offen: genau die Lage nach dem Weg über die Verschlüsselung, wenn
        // der Nutzer das fortgesetzte Blatt schließt, ohne zu antworten.
        #expect(Planungsspeicher.updateNachfrageFaellig(
            pruefstand: false, hatPlanung: true, ersteinrichtungFaellig: false, gefragt: false))
        #expect(Planungsspeicher.materialNachfrageFaellig(
            pruefstand: false, hatPlanung: true, ersteinrichtungFaellig: false,
            updateGefragt: true, gefragt: false))
        // Und im Prüflauf sind sie stumm — darum steht der Fall oben nur hier.
        #expect(!Planungsspeicher.updateNachfrageFaellig(
            pruefstand: true, hatPlanung: true, ersteinrichtungFaellig: false, gefragt: false))
    }

    /// Die Tour ist ein Angebot, keine Frage — sie kommt nach den Nachfragen,
    /// gleich welcher Weg dorthin führte (E239, v77). Hier der gewohnte Weg,
    /// auf dem die Ersteinrichtung ihre vier Fragen selbst stellt.
    @Test("Der gewohnte Weg stellt alle vier Fragen im Blatt — die Tour danach")
    func ersteinrichtungGewohnterWeg() throws {
        let s = Planungsspeicher(vorschau: try planung())
        s.tourAnbieten = true
        s.ersteinrichtungOeffnen()
        s.ersteinrichtungUeberspringen()
        s.ersteinrichtungBeantwortet()
        s.ersteinrichtungZuUpdates()
        #expect(s.offenerDialog == .ersteinrichtung && s.ersteinrichtungsschritt == .updates,
                "das Blatt bleibt stehen")
        s.ersteinrichtungUpdates(erlauben: false)
        s.ersteinrichtungMaterialien(erlauben: false)
        s.offenerDialog = nil
        nachDemBlatt(s)
        #expect(s.offenerDialog == .tour)
    }

    @Test("Die Kopie überschreibt sich selbst statt danebenzuschreiben")
    func gleicherName() throws {
        let ziel = try ordner()
        defer { try? FileManager.default.removeItem(at: ziel) }

        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.autoexportOrdner = ziel.path
        speicher.autoexportAktiv = true
        try speicher.pruefverschluesselung()

        #expect(speicher.autoexportAusfuehren())
        #expect(speicher.autoexportAusfuehren())
        #expect(try FileManager.default.contentsOfDirectory(atPath: ziel.path).count == 1)
    }
}

// ── Stand aus der Web App ──────────────────────────────────────────────────

@Suite("Statusdatei aus der Web App")
@MainActor
struct StatusPruefungen {

    private func planung() throws -> Planung {
        var p = Planung.leer(titel: "Statusprobe", start: try #require(Tag(iso: "2026-08-03")),
                             wochen: 4, basis: "",
                             klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                             fachfarben: [:])
        p.eintraege = [
            Vorhaben(id: "e-1", klasseId: p.klassen[0].id, woche: 1, titel: "Bits",
                     text: "", erledigt: false, materialien: [], links: []),
            Vorhaben(id: "e-2", klasseId: p.klassen[0].id, woche: 2, titel: "Bytes",
                     text: "", erledigt: true, materialien: [], links: [],
                     kommentar: "lief gut"),
        ]
        return p
    }

    private func datei(_ inhalt: String) -> Data { Data(inhalt.utf8) }

    @Test("Haken und Kommentar kommen an, Unbekanntes wird übergangen")
    func uebernahme() throws {
        let speicher = Planungsspeicher(vorschau: try planung())
        let stand = Statusstand(
            gespeichert: "2026-08-18T18:00:00.000Z", planungstitel: "Statusprobe",
            eintraege: ["e-1": .init(erledigt: true, kommentar: "kam gut an"),
                        "e-fremd": .init(erledigt: true, kommentar: "gehört woanders hin")])

        let (haken, notizen) = speicher.statusAnwenden(stand)
        #expect(haken == 1)
        #expect(notizen == 1)

        let eins = try #require(speicher.planung?.eintraege.first { $0.id == "e-1" })
        #expect(eins.erledigt)
        #expect(eins.kommentar == "kam gut an")
        // Was nicht in der Datei steht, bleibt, wie es war.
        let zwei = try #require(speicher.planung?.eintraege.first { $0.id == "e-2" })
        #expect(zwei.erledigt)
        #expect(zwei.kommentar == "lief gut")
    }

    @Test("Ein zurückgenommener Haken wird ebenso übernommen wie ein gesetzter")
    func zurueckgenommen() throws {
        let speicher = Planungsspeicher(vorschau: try planung())
        let stand = Statusstand(gespeichert: "2026-08-18T18:00:00.000Z", planungstitel: "",
                                eintraege: ["e-2": .init(erledigt: false, kommentar: "")])

        let (haken, notizen) = speicher.statusAnwenden(stand)
        #expect(haken == 1)
        #expect(notizen == 1, "auch der geleerte Kommentar ist eine Änderung")
        let zwei = try #require(speicher.planung?.eintraege.first { $0.id == "e-2" })
        #expect(!zwei.erledigt)
        #expect(zwei.kommentar.isEmpty)
    }

    @Test("Derselbe Stand ein zweites Mal ändert nichts mehr")
    func zweimalGleich() throws {
        let speicher = Planungsspeicher(vorschau: try planung())
        let stand = Statusstand(gespeichert: "2026-08-18T18:00:00.000Z", planungstitel: "",
                                eintraege: ["e-1": .init(erledigt: true, kommentar: "Notiz")])
        #expect(speicher.statusAnwenden(stand) == (1, 1))
        #expect(speicher.statusAnwenden(stand) == (0, 0))
    }

    /// Der Stempel entscheidet, welcher Stand gilt — hier wie in der Web App.
    /// Beide Datumsleser sind darin nachsichtig, aber verschieden nachsichtig:
    /// Foundation nimmt den 30. Februar an und rechnet ihn auf den 2. März, der
    /// des Browsers weist ihn ab; die Schaltsekunde geht dort durch und hier
    /// nicht. Geprüft werden deshalb die Felder selbst.
    @Test("Ein unmöglicher Zeitpunkt taugt auf keiner Seite als Schranke")
    func zeitstempelGrenzfaelle() {
        let gut = "2026-08-10T10:00:00.000Z"
        #expect(Statusabgleich.zeitstempelBrauchbar(gut))
        // Unmögliche Datums- und Uhrzeitfelder.
        #expect(!Statusabgleich.zeitstempelBrauchbar("2026-02-30T10:00:00.000Z"))
        #expect(!Statusabgleich.zeitstempelBrauchbar("2026-02-29T10:00:00.000Z"))
        #expect(Statusabgleich.zeitstempelBrauchbar("2024-02-29T10:00:00.000Z"))
        #expect(!Statusabgleich.zeitstempelBrauchbar("2026-08-10T24:00:00.000Z"))
        #expect(!Statusabgleich.zeitstempelBrauchbar("2026-08-10T10:60:00.000Z"))
        #expect(!Statusabgleich.zeitstempelBrauchbar("2026-08-10T10:00:60.000Z"))
        // Form und Zukunft wie bisher.
        #expect(!Statusabgleich.zeitstempelBrauchbar("2026-08-10T10:00:00Z"))
        #expect(!Statusabgleich.zeitstempelBrauchbar(""))
        #expect(!Statusabgleich.zeitstempelBrauchbar("2099-01-01T00:00:00.000Z"))
        // Dieselbe Jahresschranke wie `Tag(iso:)`.
        #expect(!Statusabgleich.zeitstempelBrauchbar("1899-12-31T23:59:59.999Z"))
    }

    @Test("Was am Mac zuletzt geändert wurde, schlägt den älteren Stand vom iPad")
    func aeltererStandVerliert() throws {
        let speicher = Planungsspeicher(vorschau: try planung())
        // Am Mac kommentiert: setzt den Stempel dieses Vorhabens auf jetzt.
        speicher.vorhabenSichern(try entwurf(speicher, id: "e-1", kommentar: "am Mac getippt"))

        let alt = Statusstand(gespeichert: "2026-08-18T18:00:00.000Z", planungstitel: "",
                              eintraege: ["e-1": .init(erledigt: true, kommentar: "vom iPad",
                                                       geaendert: "2026-08-18T18:00:00.000Z")])
        #expect(speicher.statusAnwenden(alt) == (0, 0))
        let eins = try #require(speicher.planung?.eintraege.first { $0.id == "e-1" })
        #expect(eins.kommentar == "am Mac getippt")
        #expect(!eins.erledigt)
    }

    @Test("Der jüngere Stand vom iPad kommt an, auch neben einer Mac-Änderung")
    func juengererStandGewinnt() throws {
        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.vorhabenSichern(try entwurf(speicher, id: "e-1", kommentar: "am Mac getippt"))
        // Stempel lösen in Millisekunden auf; bei Gleichstand behält der Mac recht.
        Thread.sleep(forTimeInterval: 0.005)  // E145: Uhr (Stempel) — Stempelvorschub: Der nächste Stempel liegt sicher in einer späteren Millisekunde
        let spaeter = Zeitrechnung.jetztAlsZeitstempel()

        let jung = Statusstand(gespeichert: spaeter, planungstitel: "",
                               eintraege: ["e-1": .init(erledigt: true, kommentar: "später vom iPad",
                                                        geaendert: spaeter)])
        #expect(speicher.statusAnwenden(jung) == (1, 1))
        let eins = try #require(speicher.planung?.eintraege.first { $0.id == "e-1" })
        #expect(eins.kommentar == "später vom iPad")
        #expect(eins.erledigt)
    }

    /// Ein Entwurf, der nur den Kommentar setzt und alles Übrige stehen lässt.
    private func entwurf(_ speicher: Planungsspeicher, id: String,
                         kommentar: String) throws -> VorhabenEntwurf {
        let vorhaben = try #require(speicher.planung?.eintraege.first { $0.id == id })
        var e = VorhabenEntwurf(vorhaben)
        e.kommentar = kommentar
        return e
    }

    @Test("Die Datei der Web App wird gelesen — auch ohne Feld „typ“")
    func lesen() throws {
        let stand = try Statusdatei.lesen(datei("""
        {"typ":"unterrichtsplanung-status","version":1,
         "gespeichert":"2026-08-18T18:00:00.000Z","planungstitel":"Statusprobe",
         "eintraege":{"e-1":{"erledigt":true,"kommentar":" mit Rand "}}}
        """))
        #expect(stand.gespeichert == "2026-08-18T18:00:00.000Z")
        #expect(stand.eintraege["e-1"]?.erledigt == true)
        #expect(stand.eintraege["e-1"]?.kommentar == "mit Rand", "Rand wird abgeschnitten")

        let ohneTyp = try Statusdatei.lesen(datei("""
        {"version":1,"gespeichert":"2026-08-18T18:00:00.000Z","eintraege":{"e-1":{"erledigt":true}}}
        """))
        #expect(ohneTyp.eintraege.count == 1)

        // Kennungen nach dem Muster der Planung, Kommentare ohne Steuerzeichen —
        // dieselben Regeln wie im Planungsleser (`eintraegeVereinen` der Web App).
        let streng = try Statusdatei.lesen(datei("""
        {"version":1,"eintraege":{"e-1":{"erledigt":true,"kommentar":"a\\u202Eb\\u0000c"},
         "e 2":{"erledigt":true},"":{"erledigt":true},"-e3":{"erledigt":true}}}
        """))
        #expect(streng.eintraege.count == 1)
        #expect(streng.eintraege["e-1"]?.kommentar == "abc")
    }

    @Test("Eine fremde oder kaputte Datei wird abgewiesen, nicht geraten")
    func abgewiesen() {
        #expect(throws: Planungsfehler.self) {
            try Statusdatei.lesen(datei("{\"typ\":\"etwas-anderes\",\"eintraege\":{}}"))
        }
        #expect(throws: Planungsfehler.self) { try Statusdatei.lesen(datei("kein JSON")) }
        #expect(throws: Planungsfehler.self) { try Statusdatei.lesen(datei("[1,2,3]")) }
        #expect(throws: Planungsfehler.self) {
            try Statusdatei.lesen(datei("{\"gespeichert\":\"2026-08-18T18:00:00.000Z\"}"))
        }
    }

    @Test("Die Fassung wird geprüft — 1 gilt, fehlend und alles andere nicht")
    func fassung() throws {
        // Dieselben Fälle prüft `leser_pruefen.py` am Leser der Web App.
        func mit(_ version: String) -> Data {
            datei("{\"typ\":\"unterrichtsplanung-status\",\"version\":\(version),"
                  + "\"eintraege\":{\"e-1\":{\"erledigt\":true}}}")
        }
        #expect(try Statusdatei.lesen(mit("1")).eintraege.count == 1)
        #expect(try Statusdatei.lesen(mit("1.0")).eintraege.count == 1)
        #expect(throws: Planungsfehler.self, "ohne Fassung: keine unterstützte Web App") {
            try Statusdatei.lesen(datei("{\"eintraege\":{\"e-1\":{\"erledigt\":true}}}"))
        }
        for unzulaessig in ["0", "2", "9999", "\"1\"", "true", "null", "1.5", "1e100"] {
            #expect(throws: Planungsfehler.self, "\(unzulaessig)") { try Statusdatei.lesen(mit(unzulaessig)) }
        }
    }

    @Test("Geschrieben und wieder gelesen ergibt denselben Stand")
    func hinUndZurueck() throws {
        let stand = Statusstand(
            gespeichert: "2026-08-18T18:00:00.000Z", planungstitel: "Statusprobe",
            eintraege: ["e-1": .init(erledigt: true, kommentar: "Notiz mit „Zeichen“ & /"),
                        "e-2": .init(erledigt: false, kommentar: "")])
        #expect(try Statusdatei.lesen(try Statusdatei.schreiben(stand)) == stand)
    }

    @Test("Die Datei wird im Ordner der Sicherungskopie gefunden und übernommen")
    func ausDemOrdner() throws {
        let ordner = URL.temporaryDirectory
            .appending(component: "status-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }

        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.autoexportZielSetzen(ordner.path)

        let stand = Statusstand(gespeichert: Zeitrechnung.jetztAlsZeitstempel(),
                                planungstitel: "Statusprobe",
                                eintraege: ["e-1": .init(erledigt: true, kommentar: "aus dem Ordner")])
        try Statusdatei.schreiben(stand)
            .write(to: ordner.appending(component: Statusdatei.name), options: [.atomic])

        speicher.statusUebernehmen()

        let eins = try #require(speicher.planung?.eintraege.first { $0.id == "e-1" })
        #expect(eins.erledigt)
        #expect(eins.kommentar == "aus dem Ordner")
        #expect(speicher.meldungen.contains { $0.text.contains("Aus der Web App übernommen") })
    }

    /// Wörtlich das, was die Web App schreibt — am laufenden Browser
    /// abgenommen, nicht von Hand nachgebaut.
    @Test("Was die Web App wirklich schreibt, liest die App")
    func abgenommeneDatei() throws {
        let stand = try Statusdatei.lesen(datei("""
        {
          "typ": "unterrichtsplanung-status",
          "version": 1,
          "gespeichert": "2026-08-19T16:00:20.503Z",
          "planungstitel": "Probeplanung",
          "eintraege": {
            "e-1": {
              "erledigt": true,
              "kommentar": "Klasse war laut, Einstieg trotzdem geschafft",
              "geaendert": "2026-08-19T16:00:04.892Z"
            }
          }
        }
        """))
        #expect(stand.planungstitel == "Probeplanung")
        #expect(stand.eintraege.count == 1)
        let eintrag = try #require(stand.eintraege["e-1"])
        #expect(eintrag.erledigt)
        #expect(eintrag.kommentar == "Klasse war laut, Einstieg trotzdem geschafft")

        #expect(stand.gespeichert == "2026-08-19T16:00:20.503Z")
    }

    @Test("Eine übergroße Statusdatei wird nicht eingelesen")
    func zuGross() throws {
        let ordner = URL.temporaryDirectory
            .appending(component: "status-gross-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }

        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.autoexportZielSetzen(ordner.path)

        let riese = String(repeating: "x", count: Statusdatei.hoechstgroesse + 1024)
        let stand = Statusstand(gespeichert: Zeitrechnung.jetztAlsZeitstempel(),
                                planungstitel: "Statusprobe",
                                eintraege: ["e-1": .init(erledigt: true, kommentar: riese)])
        try Statusdatei.schreiben(stand)
            .write(to: ordner.appending(component: Statusdatei.name), options: [.atomic])

        speicher.statusUebernehmen()

        let eins = try #require(speicher.planung?.eintraege.first { $0.id == "e-1" })
        #expect(!eins.erledigt, "nichts übernommen")
        #expect(speicher.meldungen.contains { $0.text.contains("ungewöhnlich groß") })
    }

    /// Eine gescheiterte Größenabfrage ist ein Fehler, keine Null: Ein Ordner
    /// an der Stelle der Datei wird benannt, nicht als „keine“ übergangen.
    @Test("Ein Ordner statt der Statusdatei wird benannt")
    func ordnerStattDatei() throws {
        let ordner = URL.temporaryDirectory
            .appending(component: "status-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner.appending(component: Statusdatei.name),
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.autoexportZielSetzen(ordner.path)
        speicher.statusUebernehmen()
        #expect(speicher.meldungen.contains { $0.text.contains("keine reguläre Datei") },
                "\(speicher.meldungen.map(\.text))")
    }

    @Test("Ohne Statusdatei bleibt es still")
    func ohneDatei() throws {
        let ordner = URL.temporaryDirectory
            .appending(component: "status-leer-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }

        let speicher = Planungsspeicher(vorschau: try planung())
        speicher.autoexportZielSetzen(ordner.path)
        speicher.statusUebernehmen()
        #expect(speicher.meldungen.isEmpty)
    }
}

// ── Eine Datei von außen öffnen ───────────────────────────────────────────

/// Der Weg, den eine Datei per Doppelklick, „Öffnen mit“ oder ⌘O nimmt.
@Suite("Planung von außen öffnen")
@MainActor
struct OeffnenVonAussenPruefungen {

    private func dateiMitPlanung(titel: String) throws -> URL {
        var p = Planung.leer(titel: titel, start: try #require(Tag(iso: "2026-08-03")),
                             wochen: 6, basis: "",
                             klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                             fachfarben: [:])
        p.eintraege = [Vorhaben(id: "e-1", klasseId: p.klassen[0].id, woche: 2,
                                titel: "Bits und Bytes", text: "", erledigt: false,
                                materialien: [], links: [])]
        let ziel = URL.temporaryDirectory.appending(component: "oeffnen-\(UUID().uuidString).json")
        try Planungsdatei.schreiben(p).write(to: ziel)
        return ziel
    }

    @Test("Ohne bestehende Planung wird ohne Rückfrage übernommen")
    func ohneBestand() throws {
        let datei = try dateiMitPlanung(titel: "Von außen")
        defer { try? FileManager.default.removeItem(at: datei) }

        let speicher = Planungsspeicher(vorschau: nil)
        speicher.importieren(von: datei)

        #expect(speicher.rueckfrage == nil)
        #expect(speicher.planung?.titel == "Von außen")
        #expect(speicher.planung?.eintraege.count == 1)
    }

    /// Beim Start ohne Autosicherung steht der Dialog „Neue Planungsdatei“
    /// offen; kommt dann eine Datei herein, läge er über der Planung.
    @Test("Der Dialog „Neue Planungsdatei“ schließt sich, wenn eine Datei hereinkommt")
    func dialogSchliesstSich() throws {
        let datei = try dateiMitPlanung(titel: "Hereingereicht")
        defer { try? FileManager.default.removeItem(at: datei) }

        let speicher = Planungsspeicher(vorschau: nil)
        speicher.offenerDialog = .neuePlanung
        speicher.importieren(von: datei)

        #expect(speicher.offenerDialog == nil)
        #expect(speicher.planung?.titel == "Hereingereicht")
    }

    @Test("Eine bestehende Planung mit Vorhaben wird erst nach Rückfrage ersetzt")
    func mitBestand() throws {
        let datei = try dateiMitPlanung(titel: "Neu")
        defer { try? FileManager.default.removeItem(at: datei) }

        var alt = Planung.leer(titel: "Alt", start: try #require(Tag(iso: "2026-08-03")),
                               wochen: 6, basis: "",
                               klassen: Standardkurse.aufbauen([("G5", "Biologie")]),
                               fachfarben: [:])
        alt.eintraege = [Vorhaben(id: "a-1", klasseId: alt.klassen[0].id, woche: 0,
                                  titel: "Zellen", text: "", erledigt: false,
                                  materialien: [], links: [])]
        let speicher = Planungsspeicher(vorschau: alt)
        speicher.importieren(von: datei)

        #expect(speicher.rueckfrage != nil, "eine bestehende Planung darf nicht stillschweigend weichen")
        #expect(speicher.planung?.titel == "Alt")

        speicher.rueckfrageBeantworten(true)
        #expect(speicher.planung?.titel == "Neu")
    }

    @Test("Eine unbrauchbare Datei wird gemeldet und lässt die Planung stehen")
    func unbrauchbar() throws {
        let datei = URL.temporaryDirectory.appending(component: "kaputt-\(UUID().uuidString).json")
        try Data("{ kein JSON".utf8).write(to: datei)
        defer { try? FileManager.default.removeItem(at: datei) }

        let alt = Planung.leer(titel: "Alt", start: try #require(Tag(iso: "2026-08-03")),
                               wochen: 6, basis: "", klassen: [], fachfarben: [:])
        let speicher = Planungsspeicher(vorschau: alt)
        speicher.importieren(von: datei)

        #expect(speicher.planung?.titel == "Alt")
        #expect(speicher.meldungen.contains { $0.art == .warnung })
    }
}

// ── Ferien und Wochenlage ─────────────────────────────────────────────────

@Suite("Unterrichtsfreie Zeiten")
struct FerienPruefungen {

    private func planung(ferien: [Ferienzeitraum], frei: Set<Tag> = []) throws -> Planung {
        var p = Planung.leer(titel: "T", start: try #require(Tag(iso: "2026-08-10")),
                             wochen: 10, basis: "", klassen: [], fachfarben: [:])
        p.ferien = ferien
        p.frei = frei
        return p
    }

    @Test("Eine ganz getroffene Woche ist unterrichtsfrei")
    func ganzeWoche() throws {
        let p = try planung(ferien: [Ferienzeitraum(
            id: "f", name: "Herbstferien",
            von: try #require(Tag(iso: "2026-08-17")),
            bis: try #require(Tag(iso: "2026-08-23")))])
        let lage = p.lage(p.wochenListe[1])
        #expect(lage.frei)
        #expect(!lage.teilweise)
        #expect(lage.name == "Herbstferien")
    }

    @Test("Eine angeschnittene Woche bleibt bespielbar")
    func angeschnitten() throws {
        // Ferien enden am Mittwoch: Drei von fünf Tagen fallen aus.
        let p = try planung(ferien: [Ferienzeitraum(
            id: "f", name: "Praktikum",
            von: try #require(Tag(iso: "2026-08-17")),
            bis: try #require(Tag(iso: "2026-08-19")))])
        let lage = p.lage(p.wochenListe[1])
        #expect(!lage.frei)
        #expect(lage.teilweise)
        #expect(lage.tage == 3)
        #expect(lage.name == "Praktikum")
    }

    @Test("Zwei Zeiträume, die eine Woche gemeinsam bedecken, machen sie frei")
    func mehrere() throws {
        let p = try planung(ferien: [
            Ferienzeitraum(id: "a", name: "A", von: try #require(Tag(iso: "2026-08-17")),
                           bis: try #require(Tag(iso: "2026-08-18"))),
            Ferienzeitraum(id: "b", name: "B", von: try #require(Tag(iso: "2026-08-19")),
                           bis: try #require(Tag(iso: "2026-08-21"))),
        ])
        let lage = p.lage(p.wochenListe[1])
        #expect(lage.frei)
        #expect(!lage.teilweise)
        #expect(lage.tage == 5)
        #expect(lage.name == "B", "B stellt drei der fünf Tage, A nur zwei")
    }

    @Test("Bei gleich vielen Tagen nennt der Spaltenkopf die Zahl der Zeiträume")
    func gleichstand() throws {
        let p = try planung(ferien: [
            Ferienzeitraum(id: "a", name: "A", von: try #require(Tag(iso: "2026-08-17")),
                           bis: try #require(Tag(iso: "2026-08-18"))),
            Ferienzeitraum(id: "b", name: "B", von: try #require(Tag(iso: "2026-08-20")),
                           bis: try #require(Tag(iso: "2026-08-21"))),
        ])
        let lage = p.lage(p.wochenListe[1])
        #expect(lage.teilweise)
        #expect(lage.tage == 4)
        #expect(lage.name == "2 Zeiträume")
    }

    @Test("Überlappende Zeiträume werden nicht doppelt gezählt")
    func ueberlappend() throws {
        let p = try planung(ferien: [
            Ferienzeitraum(id: "a", name: "A", von: try #require(Tag(iso: "2026-08-17")),
                           bis: try #require(Tag(iso: "2026-08-19"))),
            Ferienzeitraum(id: "b", name: "B", von: try #require(Tag(iso: "2026-08-18")),
                           bis: try #require(Tag(iso: "2026-08-20"))),
        ])
        let lage = p.lage(p.wochenListe[1])
        #expect(lage.teilweise)
        #expect(lage.tage == 4, "Mo–Do, nicht die Summe von sechs")
    }

    @Test("Eine von Hand geschaltete Woche hat Vorrang")
    func vonHand() throws {
        let p = try planung(ferien: [], frei: [try #require(Tag(iso: "2026-08-17"))])
        let lage = p.lage(p.wochenListe[1])
        #expect(lage.frei)
        #expect(lage.name == "unterrichtsfrei")
    }

    @Test("Wochenende zählt nicht mit")
    func wochenende() throws {
        let p = try planung(ferien: [Ferienzeitraum(
            id: "f", name: "Wochenende",
            von: try #require(Tag(iso: "2026-08-15")),
            bis: try #require(Tag(iso: "2026-08-16")))])
        #expect(p.lage(p.wochenListe[0]) == .unterricht)
        #expect(p.lage(p.wochenListe[1]) == .unterricht)
    }

    @Test("Die Bilanz zählt Unterrichts- und Ferienwochen")
    func bilanz() throws {
        let p = try planung(ferien: [Ferienzeitraum(
            id: "f", name: "Ferien",
            von: try #require(Tag(iso: "2026-08-17")),
            bis: try #require(Tag(iso: "2026-08-26")))])
        let b = p.ferienBilanz()
        #expect(b.gesamt == 10)
        #expect(b.frei == 1)          // 17.–21.08. ganz
        #expect(b.teilweise == 1)     // 24.–26.08. angeschnitten
        #expect(b.unterricht == 9)
        #expect(b.text == "9 Unterrichtswochen · 1 unterrichtsfrei · 1 angeschnitten · 10 insgesamt")
    }

    @Test("Die Lagebeschreibung eines Zeitraums")
    func lagetext() throws {
        let zeitraum = Ferienzeitraum(id: "f", name: "Ferien",
                                      von: try #require(Tag(iso: "2026-08-17")),
                                      bis: try #require(Tag(iso: "2026-08-26")))
        let p = try planung(ferien: [zeitraum])
        #expect(zeitraum.lageText(in: p) == "1 ganze Woche · 1 angeschnitten")

        let daneben = Ferienzeitraum(id: "g", name: "Weit weg",
                                     von: try #require(Tag(iso: "2027-08-17")),
                                     bis: try #require(Tag(iso: "2027-08-26")))
        #expect(daneben.lageText(in: p) == "außerhalb des Zeitraums")

        let verdreht = Ferienzeitraum(id: "h", name: "Verdreht",
                                      von: try #require(Tag(iso: "2026-08-26")),
                                      bis: try #require(Tag(iso: "2026-08-17")))
        #expect(verdreht.ungueltig)
        #expect(verdreht.lageText(in: p) == "Ende vor Beginn")
    }
}

// ── Sonderzeilen in der Datei ─────────────────────────────────────────────

@Suite("Planungsdatei: Sonderzeilen (E157)")
struct DateiSonderzeilenPruefungen {

    /// Derselbe Fall steht in `leser_pruefen.py`: Art, Titel und Ordnung liest
    /// die Web App wortgleich — eine Regel, die nur eine Seite kennt, ließe
    /// dieselbe Planung auf Mac und iPad verschieden aussehen.
    @Test("Art, Titel und Ordnung werden gelesen wie in der Web App")
    func sonderzeilenBeiderFassungen() throws {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"#
            + #""klassen":[{"id":"k1","name":"Vertretungen","art":"vertretungen","fach":"7a"},"#
            + #"{"id":"k2","name":"5a"},"#
            + #"{"id":"k3","name":"irgendwas","art":"klassenleitung","fach":"7a"},"#
            + #"{"id":"k4","name":"5b","art":"sonstiges"},"#
            + #"{"id":"k5","name":"5c","art":7},"#
            + #"{"id":"k6","name":"","art":"weiteres","notiz":"AG-Leitung"}],"#
            + #""eintraege":[{"id":"v1","klasseId":"k3","woche":0,"titel":"Elternabend"}]}"#
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        #expect(gelesen.klassen.map(\.id) == ["k2", "k4", "k5", "k3", "k6", "k1"],
                "Unterricht in Dateireihenfolge, dann Klassenleitung, Weiteres, Vertretungen")
        #expect(gelesen.klassen.map(\.art) == [.unterricht, .unterricht, .unterricht, .klassenleitung, .weiteres, .vertretungen])
        #expect(gelesen.klassen.map(\.name) == ["5a", "5b", "5c", "Klassenleitung", "Weiteres", "Vertretungen"],
                "der Titel einer Sonderzeile ist fest, was die Datei nennt, zählt nicht")
        #expect(gelesen.klassen[3].fach == "7a", "die Klassenleitung trägt ihre Klasse als Fach")
        #expect(gelesen.klassen[5].fach == "" && gelesen.klassen[4].notiz == "AG-Leitung",
                "Vertretungen und Weiteres tragen kein Fach — der Leser lässt es fallen; die Notiz bleibt")
        #expect(gelesen.eintraege.first?.klasseId == "k3", "das Vorhaben hängt weiter an seiner Zeile")
        #expect(bilanz.istLeer, "eine unbekannte Art ist kein Verlust — sie heißt Unterricht")
    }

    /// Der Zwilling des Falls „Zeilenart: ein fuehrendes U+FEFF …“ in `leser_pruefen.py` (E823, Z-R2B1N-04):
    /// `JSONSerialization` verschluckt genau ein führendes U+FEFF je Zeichenkette, auch vor der Art; eines am Ende nicht.
    @Test("Ein führendes U+FEFF vor der Art verschluckt der Leser — eines am Ende und ein zweites nicht (E823, wie die Web App)")
    func zeilenartMitBOM() throws {
        let bom = "\u{FEFF}"
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"klassen":["#
            + #"{"id":"k1","name":"AG","art":""# + bom + #"weiteres"},"#
            + #"{"id":"k2","name":"5a"},"#
            + #"{"id":"k3","name":"5b","art":"vertretungen"# + bom + #""},"#
            + #"{"id":"k4","name":"5c","art":""# + bom + bom + #"weiteres"}]}"#
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        let ids = gelesen.klassen.map { $0.id }
        let arten = gelesen.klassen.map { $0.art }
        let namen = gelesen.klassen.map { $0.name }
        #expect(ids == ["k2", "k3", "k4", "k1"])
        #expect(arten == [.unterricht, .unterricht, .unterricht, .weiteres])
        #expect(namen == ["5a", "5b", "5c", "Weiteres"])
        #expect(bilanz.istLeer)
    }

    @Test("Die Art überlebt Schreiben und Lesen; eine Datei ohne das Feld liest sich wie bisher")
    func rundreise() throws {
        var planung = try Planungsdatei.lesen(try Planungsdatei.schreiben(
            Planung.leer(titel: "P", start: .heute, wochen: 4, basis: "",
                         klassen: [Klasse.sonderzeile(.weiteres), Standardkurse.aufbauen([("7a", "Mathematik")])[0]],
                         fachfarben: [:])))
        #expect(planung.klassen.map(\.art) == [.unterricht, .weiteres])
        #expect(planung.klassen[1].name == "Weiteres")
        planung.klassen[1].fach = "Chor"
        let wieder = try Planungsdatei.lesen(try Planungsdatei.schreiben(planung))
        #expect(wieder.klassen[1].art == .weiteres && wieder.klassen[1].fach == "",
                "„Weiteres“ trägt kein Fach (E161) — der Leser lässt es fallen, die Art bleibt")
        // Die Datei nennt an jeder Zeile ihre Art — auch Unterricht, damit sie sich selbst erklärt.
        let roh = try JSONSerialization.jsonObject(with: try Planungsdatei.schreiben(planung)) as? [String: Any]
        let arten = (roh?["klassen"] as? [[String: Any]])?.map { $0["art"] as? String }
        #expect(arten == ["unterricht", "weiteres"])
    }

    /// Derselbe Fall steht in `leser_pruefen.py` („Dateiverweise, die die Art
    /// nicht vorsieht“). Bis v69 blieb ein solcher Verweis in der Planung — im
    /// Raster abgeblendet, im Blatt ohne Menü, im Speicher nicht entfernbar (B34).
    @Test("Ein Dateiverweis, den die Art nicht vorsieht, fällt beim Lesen und zählt in der Verlustbilanz (B34, E164)")
    func unerlaubteDateiverweiseFallen() throws {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"#
            + #""klassen":[{"id":"k1","name":"7a","verwaltung":"a.numbers","curriculum":"a.pdf"},"#
            + #"{"id":"k2","art":"klassenleitung","verwaltung":"b.numbers","curriculum":"b.pdf"},"#
            + #"{"id":"k3","art":"weiteres","curriculum":"c.pdf"},"#
            + #"{"id":"k4","art":"vertretungen","verwaltung":"d.numbers","curriculum":"d.pdf"}]}"#
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        #expect(gelesen.klassen.map(\.verwaltung) == ["a.numbers", "b.numbers", "", ""],
                "Verwaltung: Unterricht und Klassenleitung ja, Vertretungen nein")
        #expect(gelesen.klassen.map(\.curriculum) == ["a.pdf", "", "", ""],
                "Curriculum: nur Unterricht")
        #expect(bilanz.dateiverweise == 4 && !bilanz.istLeer)
        #expect(bilanz.verworfenes == ["4 Dateiverweise"], "die Bilanz nennt sie — nichts fällt still")
        var einzeln = Planungsdatei.Verlustbilanz()
        einzeln.dateiverweise = 1
        #expect(einzeln.verworfenes == ["1 Dateiverweis"])
        // Einmal geschrieben, ist der Stand sauber: Die nächste Lesung meldet nichts.
        let (_, wieder) = try Planungsdatei.lesenMitBilanz(try Planungsdatei.schreiben(gelesen))
        #expect(wieder.istLeer)
    }

    /// Politik E165 (B35): Der Leser verwirft nichts (E157). Zwei Zeilen derselben
    /// Sonderart aus einer fremden Datei laden beide — fester Titel, stabile
    /// Reihenfolge, ihre Vorhaben bleiben; die Eindeutigkeit „eine je Art“ gilt
    /// für das Anlegen in der Oberfläche. Wortgleich in `leser_pruefen.py`.
    @Test("Zwei Sonderzeilen derselben Art aus einer fremden Datei bleiben beide (B35, E165)")
    func doppelteSonderzeilenBleiben() throws {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"#
            + #""klassen":[{"id":"k1","name":"KL 7a","art":"klassenleitung","fach":"7a"},"#
            + #"{"id":"k2","name":"9c"},"#
            + #"{"id":"k3","name":"KL 9c","art":"klassenleitung","fach":"9c"}],"#
            + #""eintraege":[{"id":"v1","klasseId":"k1","woche":0,"titel":"A"},"#
            + #"{"id":"v2","klasseId":"k3","woche":1,"titel":"B"}]}"#
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        #expect(gelesen.klassen.map(\.id) == ["k2", "k1", "k3"], "beide bleiben, in Dateireihenfolge unter dem Unterricht")
        #expect(gelesen.klassen.map(\.name) == ["9c", "Klassenleitung", "Klassenleitung"])
        #expect(gelesen.klassen.map(\.fach) == ["", "7a", "9c"], "jede trägt ihre Klasse")
        #expect(gelesen.eintraege.map(\.klasseId) == ["k1", "k3"], "die Vorhaben hängen an beiden")
        #expect(gelesen.hatSonderzeile(.klassenleitung) && gelesen.sonderzeilenzahl == 2)
        #expect(bilanz.istLeer, "kein Verlust — nichts wird verworfen oder umgedeutet")
        let wieder = try Planungsdatei.lesen(try Planungsdatei.schreiben(gelesen))
        #expect(wieder.klassen.map(\.id) == ["k2", "k1", "k3"], "und so bleibt es über die Rundreise")
    }
}

/// Die Zwillinge der Web App (E208, E209, B52, B53, v74). Dieselben Fälle fährt
/// `Web-App/vNN/leser_pruefen.py` gegen `kommentarKuerzen` und `nichtLeer` der
/// Web App — eine Regel, die nur eine Seite kennt, ließe denselben
/// Kommentar oder dieselbe Bezeichnung auf Mac und iPad Verschiedenes sein.
@Suite("Zwillinge: Status-Kommentar und Ersatzname wie in der Web App")
@MainActor
struct ZwillingePruefungen {

    /// Wortgleich mit `KOMMENTARFAELLE` in leser_pruefen.py.
    private static let kommentarfaelle: [(String, String, String)] = {
        let a = String(repeating: "a", count: Planungsdatei.maxTextlaenge - 1)
        return [
            ("Leerzeichen an der Grenze", a + " b", a),
            ("Zeilenumbruch an der Grenze", a + "\nb", a),
            ("CRLF an der Grenze", a + "\r\nb", a),
            ("NEL an der Grenze", a + "\u{85}b", a),
            ("U+2028 an der Grenze", a + "\u{2028}b", a),
            ("NBSP an der Grenze", a + "\u{A0}b", a),
            ("Leerraum innen bleibt", "  a  b  ", "a  b"),
            ("Steuerzeichen und Rand", "\u{7} x \u{202E}", "x"),
            ("kurz und ohne Rand", "Gut gelaufen.", "Gut gelaufen."),
        ]
    }()

    /// Ein Eintrag der Statusdatei mit diesem Kommentar, gelesen wie von der App.
    private func kommentarGelesen(_ roh: String) throws -> String {
        let objekt: [String: Any] = ["typ": Statusdatei.typ, "version": Statusdatei.version, "gespeichert": "",
                                     "eintraege": ["e-1": ["erledigt": false, "kommentar": roh]]]
        let stand = try Statusdatei.lesen(try JSONSerialization.data(withJSONObject: objekt))
        return try #require(stand.eintraege["e-1"]).kommentar
    }

    @Test("Der Kommentar der Statusdatei: Dieselben Fälle wie in der Web App, zweimal gelesen ist einmal gelesen")
    func kommentar() throws {
        for (name, roh, erwartet) in Self.kommentarfaelle {
            let einmal = try kommentarGelesen(roh)
            #expect(einmal == erwartet, "\(name): \(einmal.count) statt \(erwartet.count) Zeichen")
            #expect(try kommentarGelesen(einmal) == einmal, "\(name): beim zweiten Lesen anders")
        }
    }

    @Test("Der Kommentar der Statusdatei: jedes Paar von Randzeichen an der Grenze übersteht das zweite Lesen")
    func kommentarJedesPaar() throws {
        let bausteine = [" ", "\t", "\n", "\r\n", "\r", "\u{A0}", "\u{2028}", "\u{3000}", "\u{85}",
                         "\u{301}", "\u{7}", "\u{202E}", "\u{FEFF}", "é", "b"]
        let a = String(repeating: "a", count: Planungsdatei.maxTextlaenge - 2)
        var abweichend = 0
        for x in bausteine {
            for y in bausteine {
                let einmal = try kommentarGelesen(a + x + y + "b")
                if try kommentarGelesen(einmal) != einmal { abweichend += 1 }
            }
        }
        #expect(abweichend == 0, "\(abweichend) von \(bausteine.count * bausteine.count) änderten sich beim zweiten Lesen")
    }

    /// Wortgleich mit dem Fall „Ersatzname bereinigt und gestutzt wie beim
    /// Schreiben“ in leser_pruefen.py.
    @Test("Der Ersatzname einer leeren Bezeichnung: bereinigt und gestutzt wie beim Schreiben")
    func ersatznameWieBeimSchreiben() throws {
        let objekt: [String: Any] = [
            "typ": "unterrichtsplanung", "version": 2, "start": "2026-08-10", "wochen": 4,
            "klassen": [["id": "k1", "name": "5a"]],
            "eintraege": [["id": "e1", "klasseId": "k1", "woche": 0, "titel": "T",
                           "materialien": [["titel": "", "pfad": "/tmp/ "],
                                           ["titel": "", "pfad": "/tmp/\u{202E}"],
                                           ["titel": "", "pfad": "/tmp/ blatt.pdf "]]]],
        ]
        let (planung, bilanz) = try Planungsdatei.lesenMitBilanz(try JSONSerialization.data(withJSONObject: objekt))
        #expect(planung.eintraege.first?.materialien.map(\.titel) == ["", "", "blatt.pdf"])
        #expect(bilanz.hinweise.isEmpty, "ein geliehener Name ist kein bereinigter Text")
    }

    @Test("Gesichert gleich gelesen, auch wenn der Dateiname nur aus Leerraum oder Steuerzeichen besteht")
    func ersatznameRundreise() throws {
        let planung = Planung.leer(titel: "Zwillinge", start: try #require(Tag(iso: "2026-08-10")),
                                   wochen: 6, basis: "",
                                   klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                                   fachfarben: [:])
        let s = Planungsspeicher(vorschau: planung)
        var entwurf = VorhabenEntwurf(klasseId: try #require(s.planung?.klassen.first?.id), woche: 0)
        entwurf.titel = "Stunde"
        entwurf.materialien = [Material(titel: "", pfad: "/tmp/ "), Material(titel: "", pfad: "/tmp/\u{202E}"),
                               Material(titel: "", pfad: "/tmp/ blatt.pdf ")]
        s.vorhabenSichern(entwurf)
        let gesichert = try #require(s.planung?.eintraege.first).materialien.map(\.titel)
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(try Planungsdatei.schreiben(try #require(s.planung)))
        #expect(gesichert == ["", "", "blatt.pdf"])
        #expect(gelesen.eintraege.first?.materialien.map(\.titel) == gesichert, "gesichert gleich gelesen")
        #expect(bilanz.bereinigteTexte == 0 && bilanz.gekuerzteTexte == 0, "der Leser findet nichts zu tun")
    }
}
