// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Kalender ──────────────────────────────────────────────────────────────

@Suite("Kalenderwochen nach ISO 8601")
struct KalenderPruefungen {

    @Test("Der Montag einer Woche wird richtig bestimmt")
    func montag() throws {
        // 12.08.2026 ist ein Mittwoch.
        let mittwoch = try #require(Tag(iso: "2026-08-12"))
        #expect(mittwoch.montagDerWoche.iso == "2026-08-10")
        let sonntag = try #require(Tag(iso: "2026-08-16"))
        #expect(sonntag.montagDerWoche.iso == "2026-08-10")
        let montag = try #require(Tag(iso: "2026-08-10"))
        #expect(montag.montagDerWoche.iso == "2026-08-10")
    }

    @Test("Kalenderwoche und Wochenjahr")
    func kalenderwoche() throws {
        #expect(try #require(Tag(iso: "2026-08-10")).kalenderwoche == (33, 2026))
        #expect(try #require(Tag(iso: "2026-01-01")).kalenderwoche == (1, 2026))
        // 2026 hat 53 Wochen — der 01.01.2027 gehört noch dazu.
        #expect(try #require(Tag(iso: "2027-01-01")).kalenderwoche == (53, 2026))
        #expect(try #require(Tag(iso: "2024-12-31")).kalenderwoche == (1, 2025))
    }

    @Test("Nur die strenge Form JJJJ-MM-TT wird angenommen")
    func strengeForm() {
        #expect(Tag(iso: "2026-8-10") == nil)
        #expect(Tag(iso: "26-08-10") == nil)
        #expect(Tag(iso: "2026/08/10") == nil)
        #expect(Tag(iso: "") == nil)
        #expect(Tag(iso: "2026-08-10x") == nil)
        #expect(Tag(iso: "2026-08-10") != nil)
    }

    @Test("Die Wochenliste beginnt beim Montag und zählt in Siebenerschritten")
    func wochenliste() throws {
        let liste = Tag.wochenListe(start: try #require(Tag(iso: "2026-08-12")), anzahl: 4)
        #expect(liste.count == 4)
        #expect(liste[0].montag.iso == "2026-08-10")
        #expect(liste[0].freitag.iso == "2026-08-14")
        #expect(liste[3].montag.iso == "2026-08-31")
        #expect(liste.map(\.kw) == [33, 34, 35, 36])
        #expect(liste[0].spanne == "10.08.–14.08.")
    }

    @Test("Die Ordnung der Tage entspricht der ihrer ISO-Schreibweise")
    func ordnung() throws {
        let a = try #require(Tag(iso: "2026-08-09"))
        let b = try #require(Tag(iso: "2026-08-10"))
        #expect(a < b)
        #expect(a.iso < b.iso)
        #expect(min(b, a) == a)
    }

    /// Foundation zählt ab Sonntag, ISO 8601 ab Montag — der Wochentag eines
    /// Vorhabens rechnet in ISO, wie die Ansichtsfassung (`wochentagISO`).
    /// Rettungskopien heißen nach der Uhr des Nutzers, nicht nach UTC — wie
    /// jede Anzeige der App.
    @Test("Der Dateistempel steht in Ortszeit")
    func dateistempelOrtszeit() {
        let zeitpunkt = Date(timeIntervalSince1970: 1_789_000_000)
        let erwartet = DateFormatter()
        erwartet.locale = Locale(identifier: "de_DE")
        erwartet.timeZone = .current
        erwartet.dateFormat = "yyyy-MM-dd-HHmmss"
        #expect(Zeitrechnung.dateistempel(zeitpunkt) == erwartet.string(from: zeitpunkt))
        #expect(Zeitrechnung.dateistempel().count == "2026-08-27-231205".count)
    }

    @Test("Montag bis Freitag tragen einen Wochentag, das Wochenende keinen")
    func wochentage() throws {
        let montag = try #require(Tag(iso: "2026-08-10"))
        #expect(montag.wochentag == .montag)
        #expect(montag.plus(tage: 2).wochentag == .mittwoch)
        #expect(montag.plus(tage: 4).wochentag == .freitag)
        #expect(montag.plus(tage: 5).wochentag == nil)
        #expect(montag.plus(tage: 6).wochentag == nil)
        #expect(Wochentag.allCases.map(\.rawValue) == [1, 2, 3, 4, 5])
        #expect(Wochentag.allCases.map(\.kurz) == ["Mo.", "Di.", "Mi.", "Do.", "Fr."])
        #expect(Wochentag.freitag.lang == "Freitag")
        // Aus dem Wochentag wird das Datum der Woche — der Weg des Dialogs.
        let woche = Woche(nummer: 0, montag: montag)
        #expect(woche.tag(.mittwoch) == Tag(iso: "2026-08-12"))
        #expect(woche.tag(.mittwoch).wochentag == .mittwoch)
        // Anzeige und Dateiform einer Menge: in Wochenreihenfolge, egal wie befüllt.
        let tage: Set<Wochentag> = [.freitag, .montag, .mittwoch]
        #expect(tage.beschriftung == "Mo., Mi., Fr.")
        #expect(tage.gespeichert == [1, 3, 5])
        #expect(Set<Wochentag>().beschriftung == "")
    }
}

// ── Farben ────────────────────────────────────────────────────────────────

@Suite("Farblogik")
struct FarbPruefungen {

    @Test("Die Palette hat 24 Farben: acht Grundfarben in je drei Stufen")
    func palette() {
        #expect(Farbwelt.grundfarben.count == 8)
        #expect(Farbwelt.stufen.count == 3)
        #expect(Farbwelt.toene.count == 24)
        #expect(Set(Farbwelt.toene.map(\.schluessel)).count == 24)
        for (stelle, ton) in Farbwelt.toene.enumerated() {
            #expect(ton.stelle == stelle)
        }
        for grund in Farbwelt.grundfarben {
            let seine = Farbwelt.toene.filter { $0.grundfarbe == grund.schluessel }
            #expect(seine.count == 3)
            #expect(Set(seine.map(\.stufe)) == Set(Farbwelt.stufen.map(\.schluessel)))
            #expect(Set(seine.map(\.h)).count == 1)
        }
    }

    @Test("Die acht Farbtöne liegen äquidistant über dem Farbkreis")
    func aequidistant() {
        let toene = Farbwelt.grundfarben.map(\.h).sorted()
        #expect(toene.count == 8)
        // Reihum, über den Nullpunkt hinweg: acht gleiche Schritte von 45°.
        var abstaende: [Double] = []
        for (stelle, wert) in toene.enumerated() {
            let naechster = toene[(stelle + 1) % toene.count]
            abstaende.append((naechster - wert + 360).truncatingRemainder(dividingBy: 360))
        }
        #expect(abstaende.allSatisfy { abs($0 - 45) < 0.001 },
                Comment(rawValue: "Abstände: \(abstaende)"))
    }

    @Test("Die drei Stufen unterscheiden sich nur in der Helligkeit")
    func stufen() {
        for grund in Farbwelt.grundfarben {
            let seine = Farbwelt.toene.filter { $0.grundfarbe == grund.schluessel }
            #expect(Set(seine.map(\.ds)).count == 1, "eine Sättigung je Grundfarbe")
            #expect(Set(seine.map(\.dl)).count == 3, "drei Helligkeiten je Grundfarbe")
        }
        let hell = Farbwelt.tonNachSchluessel["blau-hell"]?.dl
        let mittel = Farbwelt.tonNachSchluessel["blau-mittel"]?.dl
        let dunkel = Farbwelt.tonNachSchluessel["blau-dunkel"]?.dl
        #expect(hell != nil && mittel != nil && dunkel != nil)
        #expect((hell ?? 0) > (mittel ?? 0))
        #expect((mittel ?? 0) > (dunkel ?? 0))
    }

    /// Die Grundwerte tendieren ins Pastellige: weniger Sättigung, mehr
    /// Helligkeit als die kräftige ältere Palette (55 / 45 bzw. 52 / 62).
    @Test("Die Grundwerte liegen im pastelligen Bereich")
    func pastell() {
        #expect(Farbwelt.saettigungHell < 55)
        #expect(Farbwelt.helligkeitHell > 45)
        #expect(Farbwelt.saettigungDunkel < 52)
        #expect(Farbwelt.helligkeitDunkel > 62)
    }

    @Test("Kein Fach ist fest belegt — die Festlegung entscheidet")
    func keineFesteZuweisung() {
        let leer = Planung.leer(titel: "P", start: .heute, wochen: 4, basis: "",
                                klassen: [], fachfarben: [:])
        #expect(leer.fachfarbe("Biologie") == nil)
        #expect(leer.fachfarbe("Informatik") == nil)
        #expect(leer.fachfarbe("") == nil)

        let gesetzt = Planung.leer(
            titel: "P", start: .heute, wochen: 4, basis: "", klassen: [],
            fachfarben: ["biologie": "magenta-hell", "mathematik": "rot-dunkel"])
        #expect(gesetzt.fachfarbe("Biologie") == Farbwelt.stelle("magenta-hell"))
        #expect(gesetzt.fachfarbe(" Mathematik ") == Farbwelt.stelle("rot-dunkel"))

        // Unsinn und alte Familienschlüssel zählen nicht als Festlegung.
        let unsinn = Planung.leer(titel: "P", start: .heute, wochen: 4, basis: "", klassen: [],
                                  fachfarben: ["mathematik": "quatsch", "physik": "rot"])
        #expect(unsinn.fachfarbe("Mathematik") == nil)
        #expect(unsinn.fachfarbe("Physik") == nil)
    }

    @Test("Die Fachfarbe kommt von der ersten Zeile, die sie nicht von Hand trägt")
    func fachfarbeHergeleitet() throws {
        var planung = Planung.leer(
            titel: "P", start: .heute, wochen: 4, basis: "",
            klassen: Standardkurse.aufbauen([("7a", "Mathematik"), ("8b", "Mathematik")]),
            fachfarben: [:])
        let geerbt = planung.klassen[0].farbe
        #expect(planung.fachfarbe("Mathematik") == geerbt)
        #expect(planung.klassen[1].farbe == geerbt)
        // Hergeleitetes wird nicht geschrieben — sonst bliebe es hängen.
        #expect(planung.fachfarben.isEmpty)

        planung.klassen[0].farbe = try #require(Farbwelt.stelle("limette-hell"))
        planung.klassen[0].farbeManuell = true
        #expect(planung.fachfarbe("Mathematik") == geerbt)

        planung.fachfarben["mathematik"] = "violett-dunkel"
        #expect(planung.fachfarbe("Mathematik") == Farbwelt.stelle("violett-dunkel"))
    }

    @Test("Die Farbwahl zeigt jede Stufe genau einmal, von hell nach dunkel")
    func anzeigezeilen() {
        #expect(Farbwelt.anzeigezeilen.count == Farbwelt.stufen.count)
        #expect(Farbwelt.anzeigezeilen.map(\.stufe.schluessel) == ["hell", "mittel", "dunkel"])
        #expect(Farbwelt.anzeigezeilen.allSatisfy {
            $0.toene.count == Farbwelt.grundfarben.count
        })
        #expect(Set(Farbwelt.anzeigezeilen.flatMap { $0.toene.map(\.stelle) })
                == Set(Farbwelt.toene.map(\.stelle)))
    }

    @Test("Die nächste freie Farbe geht erst durch alle acht Grundfarben")
    func freieFarben() {
        var nutzung: [Int: Int] = [:]
        var reihe: [Int] = []
        for _ in 0..<10 {
            let farbe = Farbwelt.naechsteFreieFarbe(nutzung)
            nutzung[farbe, default: 0] += 1
            reihe.append(farbe)
        }
        #expect(reihe == Array(0..<10))
        let ersteAcht = reihe.prefix(8).map { Farbwelt.ton($0) }
        #expect(Set(ersteAcht.map(\.grundfarbe)).count == 8)
        #expect(ersteAcht.allSatisfy { $0.stufe == "mittel" })
    }

    @Test("Ist die Palette voll, geht die Vergabe von vorn durch alle 24")
    func volleParette() {
        var nutzung = Dictionary(uniqueKeysWithValues: Farbwelt.toene.map { ($0.stelle, 1) })
        var reihe: [Int] = []
        for _ in Farbwelt.toene.indices {
            let farbe = Farbwelt.naechsteFreieFarbe(nutzung)
            nutzung[farbe, default: 0] += 1
            reihe.append(farbe)
        }
        // Nicht 24-mal dieselbe: die am seltensten benutzte, also reihum.
        #expect(reihe == Array(Farbwelt.toene.indices))
    }

    @Test("Mehr Zeilen als Farben verteilen sich weiter über die Palette")
    func mehrZeilenAlsFarben() {
        let roh = (0..<30).map { (name: "Z\($0)", fach: "Fach \($0)") }
        let planung = Planung.leer(titel: "P", start: .heute, wochen: 4, basis: "",
                                   klassen: Standardkurse.aufbauen(roh), fachfarben: [:])
        let farben = planung.klassen.map(\.farbe)
        #expect(Set(farben).count == Farbwelt.toene.count)
        #expect(Set(farben.suffix(6)).count == 6)
    }

    @Test("Eine Planung vergibt jedem Fach eine eigene Farbe")
    func farbenVervollstaendigen() {
        var planung = Planung.leer(
            titel: "P", start: .heute, wochen: 4, basis: "",
            klassen: Standardkurse.aufbauen(Standardkurse.liste), fachfarben: [:])
        #expect(planung.klassen.count == 13)
        #expect(planung.klassen.allSatisfy { Farbwelt.istGueltig($0.farbe) })

        let mathematik = planung.klassen.filter { $0.fach == "Mathematik" }
        #expect(mathematik.count == 5)
        #expect(Set(mathematik.map(\.farbe)).count == 1)
        var jeFach: [String: Set<Int>] = [:]
        for klasse in planung.klassen {
            jeFach[Farbwelt.fachSchluessel(klasse.fach), default: []].insert(klasse.farbe)
        }
        #expect(jeFach.values.allSatisfy { $0.count == 1 })
        #expect(Set(jeFach.values.flatMap { $0 }).count == jeFach.count)
        #expect(Set(planung.fachfarbenWirksam().keys) == Set(jeFach.keys.filter { !$0.isEmpty }))
        #expect(planung.fachfarben.isEmpty)

        let vorher = planung.klassen.map(\.farbe)
        planung.farbenVervollstaendigen()
        #expect(planung.klassen.map(\.farbe) == vorher)
    }

    @Test("Eine Zeile ohne Fach bekommt eine eigene Farbe")
    func ohneFach() {
        let planung = Planung.leer(
            titel: "P", start: .heute, wochen: 4, basis: "",
            klassen: Standardkurse.aufbauen([("Chorprobe", ""), ("Aufsicht", ""),
                                             ("7a", "Mathematik")]),
            fachfarben: [:])
        #expect(planung.klassen.allSatisfy { Farbwelt.istGueltig($0.farbe) })
        #expect(Set(planung.klassen.map(\.farbe)).count == 3)
        #expect(planung.fachfarbe("Mathematik") == planung.klassen[2].farbe)
        #expect(planung.fachfarben.isEmpty)
    }

    @Test("Die Farbnutzung zählt Fachfarben und Zeilen zusammen")
    func farbnutzung() throws {
        let planung = Planung.leer(
            titel: "P", start: .heute, wochen: 4, basis: "",
            klassen: Standardkurse.aufbauen([("7a", "Mathematik")]),
            fachfarben: ["kunst": "violett-dunkel"])
        let violett = try #require(Farbwelt.stelle("violett-dunkel"))
        let nutzung = planung.farbnutzung
        #expect(nutzung[violett] == 1)
        #expect(nutzung[planung.klassen[0].farbe] == 1)
        #expect(planung.klassen[0].farbe != violett)
    }

    @Test("Ein Fach gilt als bekannt, sobald eine Zeile es trägt")
    func kenntFach() {
        let planung = Planung.leer(
            titel: "P", start: .heute, wochen: 4, basis: "",
            klassen: Standardkurse.aufbauen([("7a", "Mathematik")]),
            fachfarben: ["kunst": "violett-dunkel"])
        #expect(planung.kenntFach("Mathematik"), "hergeleitet, steht nicht in der Zuordnung")
        #expect(planung.kenntFach(" mathematik "))
        #expect(planung.kenntFach("Kunst"), "festgelegt, ohne Zeile")
        #expect(!planung.kenntFach("Physik"))
        #expect(!planung.kenntFach(""))
    }

}

// ── Eingabezeilen ─────────────────────────────────────────────────────────

@Suite("Eingabezeilen einlesen")
struct KurszeilenPruefungen {

    @Test("Gültige Zeilen mit beiden Strichformen")
    func gueltig() {
        let ergebnis = Kurszeilen.pruefen("""
        10b - Mathematik
        9c – Mathematik
        AG – Schul-Imkerei

        9d - Chemie
        """)
        #expect(ergebnis.fehler.isEmpty)
        #expect(ergebnis.kurse.count == 4)
        #expect(ergebnis.kurse[0].name == "10b")
        #expect(ergebnis.kurse[0].fach == "Mathematik")
        #expect(ergebnis.kurse[2].name == "AG")
        #expect(ergebnis.kurse[2].fach == "Schul-Imkerei")
    }

    @Test("Ohne Strich ist die ganze Zeile die Klasse bzw. der Kurs")
    func fachIstFreiwillig() {
        let ergebnis = Kurszeilen.pruefen("K6a\nChorprobe\nK6a-Informatik\n7a Sport")
        #expect(ergebnis.fehler.isEmpty)
        #expect(ergebnis.kurse.count == 4)
        #expect(ergebnis.kurse[0].name == "K6a")
        #expect(ergebnis.kurse[0].fach == "")
        #expect(ergebnis.kurse[1].name == "Chorprobe")
        // Ein Bindestrich ohne Leerzeichen gehört zur Bezeichnung.
        #expect(ergebnis.kurse[2].name == "K6a-Informatik")
        #expect(ergebnis.kurse[2].fach == "")
        #expect(ergebnis.kurse[3].name == "7a Sport")
        #expect(ergebnis.kurse[3].fach == "")
    }

    @Test("Ein angefangener Strich wird benannt")
    func fehler() {
        let vorn = Kurszeilen.pruefen("– Informatik")
        #expect(vorn.kurse.isEmpty)
        #expect(vorn.fehler.count == 1)
        #expect(vorn.fehler[0].nummer == 1)
        #expect(vorn.fehler[0].grund == "Vor dem Strich fehlt die Klasse bzw. der Kurs.")

        let hinten = Kurszeilen.pruefen("K6a -")
        #expect(hinten.kurse.isEmpty)
        #expect(hinten.fehler.count == 1)
        #expect(hinten.fehler[0].grund.hasPrefix("Nach dem Strich fehlt das Fach."))
    }

    @Test("Die Zeilennummer zählt Leerzeilen mit")
    func zeilennummer() {
        let ergebnis = Kurszeilen.pruefen("K6a - Informatik\n\n- \nK9 - Chemie")
        #expect(ergebnis.fehler.count == 1)
        #expect(ergebnis.fehler[0].nummer == 3)
        #expect(ergebnis.kurse.count == 2)
    }

    @Test("Windows-Zeilenenden zählen nicht als Fehler")
    func wagenruecklauf() {
        let ergebnis = Kurszeilen.pruefen("K6a - Informatik\r\n\r\nK9 - Chemie\r\n")
        #expect(ergebnis.fehler.isEmpty)
        #expect(ergebnis.kurse.count == 2)
        #expect(ergebnis.kurse[1].fach == "Chemie")
    }

    @Test("Das erste Strichpaar trennt, nicht das letzte")
    func ersterStrich() {
        let ergebnis = Kurszeilen.pruefen("AG – Schul – Imkerei")
        #expect(ergebnis.fehler.isEmpty)
        #expect(ergebnis.kurse[0].name == "AG")
        #expect(ergebnis.kurse[0].fach == "Schul – Imkerei")
    }
}

// ── Weblinks ──────────────────────────────────────────────────────────────

@Suite("Weblinks prüfen")
struct WeblinkPruefungen {

    @Test("Fehlender Vorsatz wird zu https ergänzt")
    func vorsatz() {
        #expect(Weblinks.pruefen("3ducation.org") == "https://3ducation.org/")
        #expect(Weblinks.pruefen("www.example.org/pfad") == "https://www.example.org/pfad")
        #expect(Weblinks.pruefen("localhost:8000") == "https://localhost:8000/")
        #expect(Weblinks.pruefen("example.org:8080/x") == "https://example.org:8080/x")
    }

    @Test("Nur http und https werden zugelassen")
    func schemata() {
        #expect(Weblinks.pruefen("http://example.org") == "http://example.org/")
        #expect(Weblinks.pruefen("https://example.org/") == "https://example.org/")
        #expect(Weblinks.pruefen("javascript:alert(1)") == nil)
        #expect(Weblinks.pruefen("file:///etc/passwd") == nil)
        #expect(Weblinks.pruefen("data:text/html,<h1>x") == nil)
        #expect(Weblinks.pruefen("mailto:jemand@example.org") == nil)
        #expect(Weblinks.pruefen("ftp://example.org") == nil)
    }

    @Test("Was nicht nach einem Rechnernamen aussieht, wird abgewiesen")
    func keinRechnername() {
        #expect(Weblinks.pruefen("einfach nur text") == nil)
        #expect(Weblinks.pruefen("kaputt") == nil)
        #expect(Weblinks.pruefen("") == nil)
        #expect(Weblinks.pruefen("   ") == nil)
    }

    @Test("Spitze Klammern und Leerraum werden abgestreift")
    func klammern() {
        #expect(Weblinks.pruefen("  <https://example.org/a>  ") == "https://example.org/a")
    }

    @Test("Ein Nutzerteil vor dem Rechnernamen weist die Adresse ab; ein @ im Pfad oder in der Abfrage nicht (F-18.2)")
    func nutzerteil() {
        // Wortgleich in weblink_faelle.json (Messung im Browser, weblinks_pruefen.py).
        for adresse in ["https://nutzer@example.org/x", "https://nutzer:kennwort@example.org/", "nutzer@example.org",
                        "https://@example.org/", "https://3ducation.org@example.org/", "https://user:pw@a.de/x"] {
            #expect(Weblinks.pruefen(adresse) == nil, "\(adresse)")
        }
        #expect(Weblinks.pruefen("https://medium.com/@nutzer/beitrag") == "https://medium.com/@nutzer/beitrag")
        #expect(Weblinks.pruefen("https://example.org/?q=a@b") == "https://example.org/?q=a@b")
    }

    @Test("Ein kombinierendes Zeichen hinter „//“, „/“ oder „@“ ändert das Urteil nicht: gemessen an Skalaren wie im Browser (Z-BK4b-02)")
    func kombinierendeZeichen() {
        #expect(Weblinks.pruefen("https://\u{301}nutzer@example.org/") == nil, "kein Nutzerteil hinter einem Zeichen an „//“")
        #expect(Weblinks.pruefen("https://nutzer@\u{301}example.org/") == nil)
        #expect(Weblinks.pruefen("https://a.de/\u{301}@x") == "https://a.de/%CC%81@x", "ein „@“ im Pfad bleibt")
    }

    /// Die Fälle aus `weblink_faelle.json` der Web App dieser Fassung. Als NSDictionary: `[String: Any]` legte kanonisch
    /// gleiche Schlüssel zusammen (Z-BK4bN-03); verglichen wird an Unicode-Skalaren, nicht kanonisch.
    private func sammlung() throws -> NSDictionary {
        let fassung = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let datei = fassung.deletingLastPathComponent().deletingLastPathComponent()
            .appending(components: "Web-App", fassung.lastPathComponent, "weblink_faelle.json")
        let wurzel = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: datei)) as? NSDictionary)
        let faelle = try #require(wurzel["faelle"] as? NSDictionary)
        // Die Zahl der Fälle von 2.9.10 (2.9.9: 158, 2.9.8: 148, bis 2.9.7: 112): Fiele einer still weg, bliebe die Prüfung
        // sonst grün (Z-BL4R-05, Z-BP5-05). „[::ffff:0177.0.0.1]“ steht seit der Messung in Chrome unter
        // `bekannt_ohne_fall` (F105-03, 16.12.2026).
        #expect(faelle.count >= 161, "\(datei.path)")
        return faelle
    }

    @Test("Alle Fälle aus weblink_faelle.json — dieselben, die die Web App im Browser trifft (Z-BK4b-04)")
    func alleFaelleDerSammlung() throws {
        for (schluessel, soll) in try sammlung() {
            let roh = try #require(schluessel as? String)
            let ist = Weblinks.pruefen(roh).map { Array($0.unicodeScalars) }
            #expect(ist == (soll as? String).map { Array($0.unicodeScalars) }, "\(roh.debugDescription)")
            // Der Dateileser prüft jeden gespeicherten Link beim Laden erneut: Was die App speichert, muss die zweite Prüfung
            // unverändert überstehen, sonst fiele es weg oder änderte sich bei jedem Öffnen (RR100-03).
            if let gespeichert = soll as? String {
                #expect(Weblinks.pruefen(gespeichert) == gespeichert, "\(gespeichert): zweimal geprüft dasselbe")
            }
        }
    }

    @Test("IPv4 in ungewöhnlicher Schreibweise weist die App ab; der Browser schreibt sie um — abweisen ist die sichere Richtung (R100-W2-02)")
    func ipv4UngewoehnlichAbgewiesen() {
        for adresse in ["192.168.1/plan", "https://192.168.001.1/", "https://192.168.1.10./", "https://1.2.3.04/"] {
            #expect(Weblinks.pruefen(adresse) == nil, "\(adresse)")
        }
        #expect(Weblinks.pruefen("https://192.168.178.1/plan") == "https://192.168.178.1/plan")
    }

    @Test("F100-11 d, R3-05: Die Sammlung trägt IPv4 in ungewöhnlicher Schreibweise, Prozentfolgen und Vollbreitenziffern im Rechnernamen — die App urteilt darüber wie die Browser")
    func f10011dRechnernameInDerSammlung() throws {
        let faelle = try sammlung()
        // Abgewiesen auf beiden Seiten — seit 2.9.8 auch in der Web App, vorher schrieb der Browser sie um
        // („192.168.010.1“ zu „192.168.8.1“, gemessen am 11.12.2026 in Chrome 158).
        for adresse in ["192.168.1/plan", "https://192.168.001.1/", "https://192.168.010.1/", "https://192.168.1.10./",
                        "https://1.2.3.04/", "https://192.168.%31/", "https://0x7f.0.0.1/", "https://2130706433/"] {
            #expect(faelle[adresse] is NSNull, "\(adresse): steht als abgewiesen in der Sammlung")
            #expect(Weblinks.pruefen(adresse) == nil, "\(adresse)")
        }
        // Zugelassen auf beiden Seiten: mit Prozentfolge oder Vollbreitenziffern geschrieben, gemeint ist die
        // gewöhnliche Schreibweise.
        let zugelassen = [("https://127.0.0.%31/", "https://127.0.0.1/"), ("https://\u{FF11}\u{FF12}\u{FF17}.0.0.1/", "https://127.0.0.1/"),
                          ("https://192.168.1%2E1/", "https://192.168.1.1/"), ("https://1.2.3.4 >", "https://1.2.3.4/")]
        for (adresse, soll) in zugelassen {
            #expect(faelle[adresse] as? String == soll, "\(adresse): steht so in der Sammlung")
            #expect(Weblinks.pruefen(adresse) == soll, "\(adresse)")
        }
    }

    @Test("F104-10: Ein kodiertes Prozentzeichen im Rechnernamen weist die App ab wie die Browser — vorher änderte sich die Adresse bei jedem Öffnen der Planung")
    func f10410ProzentzeichenImRechnernamen() throws {
        let faelle = try sammlung()
        for adresse in ["https://127.0.0.1%2531/", "127.0.0.1%2531/x", "https://a%252eb.de/", "https://a%25.de/",
                        "https://a%2525b.de/", "http://example.org%25/", "https://a.de%2520b/"] {
            #expect(faelle[adresse] is NSNull, "\(adresse): steht als abgewiesen in der Sammlung")
            #expect(Weblinks.pruefen(adresse) == nil, "\(adresse)")
        }
        // In Pfad, Abfrage und Anker bleibt ein kodiertes Prozentzeichen, wie es ist.
        for adresse in ["https://a.de/50%25", "https://a.de/?q=%2531", "https://a.de/x#%2520"] {
            #expect(faelle[adresse] as? String == adresse, "\(adresse): steht so in der Sammlung")
            #expect(Weblinks.pruefen(adresse) == adresse, "\(adresse)")
        }
    }

    @Test("F100-12 d (1), R3-05: Eine IPv6-Adresse lässt die App stehen, wie sie geschrieben ist — der Browser schreibt sie um (gemessen, bekannt, kein Fall der Sammlung). Eine Zonenangabe weist die App seit 2.9.10 ab wie der Browser (F105-03)")
    func f10012dIPv6BleibtWieGeschrieben() throws {
        let faelle = try sammlung()
        for adresse in ["https://[::ffff:1.2.3.4]/x", "https://[0:0:0:0:0:0:0:1]/"] {
            #expect(Weblinks.pruefen(adresse) == adresse, "\(adresse)")
            #expect(faelle[adresse] == nil, "\(adresse): bekannter Unterschied, kein Fall der Sammlung")
        }
        #expect(Weblinks.pruefen("https://[::1%25en0]/") == nil, "die Zonenangabe weist die App ab (F105-03)")
        #expect(faelle["https://[::1%25en0]/"] == nil, "bekannt, kein Fall der Sammlung; der Fall ist „[fe80::1%25eth0]“")
        // Die kürzeste Form schreibt auch der Browser nicht um: Sie ist ein Fall der Sammlung.
        #expect(faelle["https://[::ffff:102:304]/x"] as? String == "https://[::ffff:102:304]/x")
    }

    @Test("F105-03: Eine führende Null im IPv4-Teil einer IPv6-Adresse weist die App ab wie WebKit — Chrome liest sie als Oktalzahl (gemessen, bekannt, kein Fall der Sammlung)")
    func f10503OktalImIPv4TeilAbgewiesen() throws {
        let faelle = try sammlung()
        // Chrome 159 schrieb daraus „https://[::ffff:7f00:1]/“, also 127.0.0.1; WebKit weist ab wie die App, nach WHATWG ist
        // es eine Abweisung (gemessen am 16.12.2026). Abweisen ist die sichere Richtung.
        let adresse = "https://[::ffff:0177.0.0.1]/"
        #expect(Weblinks.pruefen(adresse) == nil, "\(adresse)")
        #expect(faelle[adresse] == nil, "\(adresse): bekannter Unterschied, kein Fall der Sammlung")
        // Ohne die führende Null bleibt die Adresse, wie sie geschrieben ist.
        #expect(Weblinks.pruefen("https://[::ffff:127.0.0.1]/") == "https://[::ffff:127.0.0.1]/")
    }

    @Test("Jede geprüfte Adresse der Sammlung öffnet als gültige URL mit demselben Ziel des Ankers wie im Browser (Z-BL4R-01)")
    func zumOeffnenGueltig() throws {
        for (_, soll) in try sammlung() {
            guard let adresse = soll as? String else { continue }
            let offen = Weblinks.zumOeffnen(adresse)
            let url = try #require(URL(string: offen, encodingInvalidCharacters: false), "\(adresse): gültig, ohne Nachkodieren")
            #expect(url.absoluteString == offen, "\(adresse)")
            let anker = adresse.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).dropFirst().first
            #expect(url.fragment(percentEncoded: false) == anker.flatMap { String($0).removingPercentEncoding },
                    "\(adresse): Der Browser dekodiert den Anker zum selben Ziel")
        }
        // Gemessen unter macOS 26: `URL(string:)` machte aus „#a%20b#c“ ein „#a%2520b%23c“.
        #expect(Weblinks.zumOeffnen("https://a.de/x#a%20b#c") == "https://a.de/x#a%20b%23c")
    }

    @Test("Eine gültige Prozentfolge bleibt stehen: aus %20 wird nicht %2520 (F-18.3)")
    func prozentfolgeBleibtStehen() {
        #expect(Weblinks.pruefen("https://example.org/a%20b c") == "https://example.org/a%20b%20c")
        #expect(Weblinks.pruefen("example.org/a%2Fb c") == "https://example.org/a%2Fb%20c")
        #expect(Weblinks.pruefen("https://a.de/a b") == "https://a.de/a%20b", "ohne Prozentzeichen wie bisher")
        // Neben Umlauten in Pfad, Abfrage und Rechnername — gemessen im Browser wie hier (25.11.2026).
        #expect(Weblinks.pruefen("https://a.de/ä%20b") == "https://a.de/%C3%A4%20b")
        #expect(Weblinks.pruefen("https://a.de/?q=ä%20b#c d") == "https://a.de/?q=%C3%A4%20b#c%20d")
        #expect(Weblinks.pruefen("https://münchen.de/a%20b c") == "https://xn--mnchen-3ya.de/a%20b%20c")
        #expect(Weblinks.pruefen("münchen.de/x%2Fy z") == "https://xn--mnchen-3ya.de/x%2Fy%20z")
    }

    @Test("Vorgabe-Ports fallen weg, Schema und Rechner werden kleingeschrieben")
    func normalisierung() {
        #expect(Weblinks.pruefen("HTTPS://Example.ORG:443/Pfad") == "https://example.org/Pfad")
        #expect(Weblinks.pruefen("http://Example.org:80") == "http://example.org/")
        #expect(Weblinks.pruefen("https://example.org:8443/a") == "https://example.org:8443/a")
    }

    @Test("Sonderzeichen werden kodiert statt die Adresse zu verwerfen")
    func sonderzeichen() {
        #expect(Weblinks.pruefen("https://example.org/a b") == "https://example.org/a%20b")
        #expect(Weblinks.pruefen("example.org/Größen und Maße")
                == "https://example.org/Gr%C3%B6%C3%9Fen%20und%20Ma%C3%9Fe")
        // Kodieren macht aus etwas Unbrauchbarem nichts Gültiges.
        #expect(Weblinks.pruefen("javascript:alert(1) x") == nil)
    }

    /// Alles hier könnte die App von der Ansicht trennen: `URLComponents`
    /// nimmt an, was der URL-Leser der Browser abweist, und umgekehrt. Was nur
    /// eine Seite gelten lässt, stünde in der Datei und fehlte auf dem anderen
    /// Gerät — samt der Meldung „1 Link übergangen“ an einer Datei, an der
    /// niemand etwas geändert hat. Gegenstück: `linkPruefen` der Ansicht.
    @Test("Was der URL-Leser der Browser abweist, weist auch die App ab")
    func gleichlaufMitDerAnsicht() {
        // Über 65 535 gibt es keinen Anschluss.
        #expect(Weblinks.pruefen("https://example.org:99999/") == nil)
        #expect(Weblinks.pruefen("https://example.org:65535/") == "https://example.org:65535/")
        // Angebrochene Prozentfolge: Kodiert ergäbe sie „%25zz“ — eine andere
        // Adresse als die, die die Ansicht daraus liest.
        #expect(Weblinks.pruefen("https://example.org/x?y=%zz") == nil)
        #expect(Weblinks.pruefen("https://example.org/x%2Fy") == "https://example.org/x%2Fy")
        // Gegenschrägstrich: Der Browser macht daraus einen Schrägstrich.
        #expect(Weblinks.pruefen("http://example.org\\x") == nil)
        // Tabulator und Zeilenumbruch fallen heraus, statt kodiert zu werden.
        #expect(Weblinks.pruefen("https://example.org/x\ty") == "https://example.org/xy")
        #expect(Weblinks.pruefen("https://example.org/x\ny") == "https://example.org/xy")
        // Ein Schema ohne „//“ trägt für `URLComponents` keinen Rechnernamen;
        // der Browser ergänzt es stillschweigend. Beide weisen ab.
        #expect(Weblinks.pruefen("https:example.org") == nil)
        #expect(Weblinks.pruefen("https:///example.org") == nil)
    }

    @Test("Der Anzeigename ist der Rechner ohne www.")
    func anzeigename() {
        #expect(Weblinks.name("https://www.example.org/a") == "example.org")
        #expect(Weblinks.name("https://3ducation.org/") == "3ducation.org")
    }
}

// ── Pfade ─────────────────────────────────────────────────────────────────

@Suite("Materialpfade")
struct PfadPruefungen {
    private let basis = "/Users/lehrkraft/Unterricht"

    @Test("file://-Adressen, Anführungszeichen und Endschrägstriche")
    func normalisieren() {
        #expect(Pfade.normalisieren("file:///Users/lehrkraft/Unterricht/AB.pdf", basis: basis)
                == "/Users/lehrkraft/Unterricht/AB.pdf")
        #expect(Pfade.normalisieren("file:///Users/lehrkraft/Bio%20Klasse%205/AB.pdf", basis: basis)
                == "/Users/lehrkraft/Bio Klasse 5/AB.pdf")
        #expect(Pfade.normalisieren("\"/Users/lehrkraft/AB.pdf\"", basis: basis)
                == "/Users/lehrkraft/AB.pdf")
        #expect(Pfade.normalisieren("  /Users/lehrkraft/Ordner/  ", basis: basis)
                == "/Users/lehrkraft/Ordner")
        #expect(Pfade.normalisieren("", basis: basis) == "")
        #expect(Pfade.normalisieren("/", basis: basis) == "/")
    }

    @Test("Die Tilde wird am Basisordner aufgelöst")
    func tilde() {
        #expect(Pfade.normalisieren("~/Unterricht/AB.pdf", basis: basis)
                == "/Users/lehrkraft/Unterricht/AB.pdf")
        let heim = FileManager.default.homeDirectoryForCurrentUser.path
        #expect(Pfade.normalisieren("~/AB.pdf", basis: "") == heim + "/AB.pdf")
    }

    @Test("Innerhalb des Basisordners relativ, außerhalb absolut")
    func relativMachen() {
        #expect(Pfade.relativMachen("/Users/lehrkraft/Unterricht/Bio/AB.pdf", basis: basis)
                == "Bio/AB.pdf")
        #expect(Pfade.relativMachen("/Users/lehrkraft/Unterricht", basis: basis) == ".")
        #expect(Pfade.relativMachen("/Users/lehrkraft/Sonstiges/AB.pdf", basis: basis)
                == "/Users/lehrkraft/Sonstiges/AB.pdf")
        // Ein Ordner mit gleichem Vorsatz ist nicht derselbe Ordner.
        #expect(Pfade.relativMachen("/Users/lehrkraft/Unterrichtsmaterial/AB.pdf", basis: basis)
                == "/Users/lehrkraft/Unterrichtsmaterial/AB.pdf")
        #expect(Pfade.relativMachen("/anderswo/AB.pdf", basis: "") == "/anderswo/AB.pdf")
    }

    @Test("Der vollständige Pfad setzt den Basisordner wieder davor")
    func vollerPfad() {
        #expect(Pfade.vollerPfad("Bio/AB.pdf", basis: basis) == basis + "/Bio/AB.pdf")
        #expect(Pfade.vollerPfad("/anderswo/AB.pdf", basis: basis) == "/anderswo/AB.pdf")
        #expect(Pfade.vollerPfad("Bio/AB.pdf", basis: basis + "/") == basis + "/Bio/AB.pdf")
        #expect(Pfade.vollerPfad("Bio/AB.pdf", basis: "") == "Bio/AB.pdf")
    }

    @Test("Dateiname und Absolutheit")
    func namen() {
        #expect(Pfade.dateiName("/a/b/c.pdf") == "c.pdf")
        #expect(Pfade.dateiName("c.pdf") == "c.pdf")
        #expect(Pfade.dateiName("/a/b/") == "b")
        #expect(Pfade.istAbsolut("/a"))
        #expect(!Pfade.istAbsolut("a"))
    }
}

// ── Sperre für Ausführbares ───────────────────────────────────────────────

@Suite("Was geöffnet werden darf")
@MainActor
struct OeffnenPruefungen {

    @Test("Programmbündel bleiben gesperrt — auch über Umwege im Pfad")
    func programme() {
        let rechner = "/System/Applications/Rechner.app"
        let vorhanden = FileManager.default.fileExists(atPath: rechner)
        let bündel = vorhanden ? rechner : "/System/Applications/Calculator.app"

        #expect(!Systemzugriff.oeffnenErlaubt(bündel))
        #expect(!Systemzugriff.oeffnenErlaubt(bündel + "/"))
        #expect(!Systemzugriff.oeffnenErlaubt(bündel + "/."))
        #expect(!Systemzugriff.oeffnenErlaubt(bündel + "/Contents/.."))
        #expect(!Systemzugriff.oeffnenErlaubt("/System/Applications/../Applications/"
                                              + (bündel as NSString).lastPathComponent))
    }

    @Test("Auch die übrigen Bündelformate sind gesperrt")
    func weitereBuendel() {
        for pfad in ["/System/Library/PreferencePanes/Bluetooth.prefPane",
                     "/System/Library/Automator"] where FileManager.default.fileExists(atPath: pfad) {
            var istOrdner: ObjCBool = false
            _ = FileManager.default.fileExists(atPath: pfad, isDirectory: &istOrdner)
            let werte = try? URL(fileURLWithPath: pfad).resourceValues(forKeys: [.isPackageKey])
            if werte?.isPackage == true {
                #expect(!Systemzugriff.oeffnenErlaubt(pfad), "Bündel \(pfad) müsste gesperrt sein")
            }
        }
        #expect(Systemzugriff.oeffnenErlaubt(NSTemporaryDirectory()))
    }

    @Test("Was der Inhaltstyp nicht hergibt, fängt die Endungsliste")
    func typloseStartbare() throws {
        // `.term` erbt von keinem der startbaren Typen, führt beim Öffnen aber
        // den hinterlegten Befehl in Terminal aus; die Abbild-Formate hängen
        // sich ein wie `.dmg`.
        let ordner = URL.temporaryDirectory
            .appending(component: "oeffnen-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }

        for endung in ["term", "terminal", "wflow", "iso", "img", "cdr", "xip",
                       "sparseimage", "smi", "toast"] {
            let datei = ordner.appending(component: "probe." + endung)
            try Data("beliebig".utf8).write(to: datei)
            #expect(!Systemzugriff.oeffnenErlaubt(datei.path),
                    ".\(endung) müsste gesperrt sein")
        }

        // Gegenprobe: Gewöhnliche Unterrichtsmaterialien bleiben offen.
        for endung in ["pdf", "docx", "png", "mp4", "csv"] {
            let datei = ordner.appending(component: "material." + endung)
            try Data("beliebig".utf8).write(to: datei)
            #expect(Systemzugriff.oeffnenErlaubt(datei.path),
                    ".\(endung) müsste sich öffnen lassen")
        }
    }

    @Test("Ein PDF mit gesetztem Ausführungsbit bleibt eine gewöhnliche Datei")
    func pdfMitAusfuehrungsrecht() throws {
        // FAT-, Netz- und manche Cloud-Ordner setzen das POSIX-Ausführungsbit;
        // beurteilt wird deshalb der Inhaltstyp.
        let ordner = URL.temporaryDirectory
            .appending(component: "oeffnen-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }

        let pdf = ordner.appending(component: "Lehrplan.pdf")
        try Data("%PDF-1.4\n1 0 obj<</Type/Catalog>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n".utf8)
            .write(to: pdf)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: pdf.path)

        #expect(FileManager.default.isExecutableFile(atPath: pdf.path),
                "die Vorbedingung der Prüfung: Das Bit ist gesetzt")
        #expect(Systemzugriff.oeffnenErlaubt(pdf.path))
    }

    @Test("Skripte und ausführbare Dateien bleiben gesperrt, gewöhnliche nicht")
    func skripte() throws {
        let ordner = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("unterrichtsplanung-pruefung-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }

        let skript = ordner.appendingPathComponent("start.command")
        try "echo hallo".write(to: skript, atomically: true, encoding: .utf8)
        #expect(!Systemzugriff.oeffnenErlaubt(skript.path))

        let pdf = ordner.appendingPathComponent("Arbeitsblatt.pdf")
        try Data("%PDF-1.4".utf8).write(to: pdf)
        #expect(Systemzugriff.oeffnenErlaubt(pdf.path))

        let ausfuehrbar = ordner.appendingPathComponent("programm")
        try Data("#!/bin/sh\necho hallo".utf8).write(to: ausfuehrbar)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ausfuehrbar.path)
        #expect(!Systemzugriff.oeffnenErlaubt(ausfuehrbar.path))
    }

    /// Z-BO5-02 (seit 2.9.7, E1703): Die Hilfe sagt, was die App nicht öffnet — nur in der Oberfläche, darum am
    /// Quelltext, im ganzen Wortlaut. Der erste Satz ohne Kette, mit „sondern“ (Q7.1, E1804).
    @Test("Die Hilfe „Materialien“ im ganzen Wortlaut")
    func hilfeMaterialienImGanzenWortlaut() throws {
        let satzOderNil = try HuelltabellePruefungen.satz("Oberflaeche/Dialoge/WeitereDialoge.swift",
                                                          ab: "Die App kopiert oder verschiebt Materialien nie")
        let satz = try #require(satzOderNil)
        #expect(satz == "Die App kopiert oder verschiebt Materialien nie, sondern hinterlegt einen Verweis — relativ zum "
                + "Basisordner, sofern die Datei darin liegt, sonst als vollständiger Pfad (an ↗ erkennbar). Ein Klick auf "
                + "ein Material zeigt es im Finder, der kleine Knopf daneben öffnet die Datei selbst. Die App öffnet "
                + "bewusst keine ausführbaren Dateien (Programme, .command-Dateien, Skripte).", Comment(rawValue: satz))
    }

    /// Eine Aliasdatei trägt weder Endung noch Inhaltstyp ihres Ziels — ein
    /// Alias auf ein Programm kam so an der Sperre vorbei, denn
    /// `NSWorkspace.open` startet über ihn das Ziel. Beurteilt wird das ZIEL.
    @Test("Ein Alias auf ein Programm bleibt gesperrt, einer auf ein PDF nicht")
    func aliasdateien() throws {
        let rechner = "/System/Applications/Rechner.app"
        let programm = FileManager.default.fileExists(atPath: rechner)
            ? rechner : "/System/Applications/Calculator.app"
        try #require(FileManager.default.fileExists(atPath: programm),
                     "die Vorbedingung: Irgendein Programmbündel muss da sein")

        let ordner = URL.temporaryDirectory.appending(component: "alias-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }

        func aliasAnlegen(auf ziel: URL, name: String) throws -> URL {
            let daten = try ziel.bookmarkData(options: [.suitableForBookmarkFile],
                                              includingResourceValuesForKeys: nil, relativeTo: nil)
            let alias = ordner.appending(component: name)
            try URL.writeBookmarkData(daten, to: alias)
            return alias
        }

        let aufProgramm = try aliasAnlegen(auf: URL(fileURLWithPath: programm), name: "Rechner-Alias")
        #expect(Systemzugriff.aufgeloest(aufProgramm)?.path == programm,
                "die Vorbedingung: Der Alias muss sich auflösen lassen")
        #expect(!Systemzugriff.oeffnenErlaubt(aufProgramm.path))

        let pdf = ordner.appending(component: "Lehrplan.pdf")
        try Data("%PDF-1.4".utf8).write(to: pdf)
        let aufPDF = try aliasAnlegen(auf: pdf, name: "Lehrplan-Alias")
        #expect(Systemzugriff.oeffnenErlaubt(aufPDF.path))
    }

    /// Verweisdateien tragen eine Adresse statt eines Inhalts — und die kann
    /// auf alles zeigen, auch auf ein Programm.
    @Test("Verweisdateien werden nicht geöffnet")
    func verweisdateien() throws {
        let ordner = URL.temporaryDirectory.appending(component: "verweis-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }

        for (name, adresse) in [("Ziel.webloc", "https://3ducation.org/"),
                                ("Ziel.fileloc", "file:///System/Applications/")] {
            let datei = ordner.appending(component: name)
            let inhalt = try PropertyListSerialization.data(
                fromPropertyList: ["URL": adresse], format: .xml, options: 0)
            try inhalt.write(to: datei)
            #expect(!Systemzugriff.oeffnenErlaubt(datei.path),
                    Comment(rawValue: "\(name) müsste abgewiesen werden"))
        }
    }
}

// ── Standarddatensatz ─────────────────────────────────────────────────────

@Suite("Standardkurse")
struct StandardkursePruefungen {

    /// Klasse **und** Fach zusammen sind eindeutig, der Name allein nicht:
    /// „10b“ steht dreimal in der Liste, und dreimal dieselbe `ForEach`-Kennung
    /// ist für SwiftUI undefiniertes Verhalten.
    @Test("Klasse und Fach zusammen sind eindeutig")
    func eindeutigkeit() {
        let namen = Standardkurse.liste.map(\.name)
        #expect(Set(namen).count < namen.count,
                "die Vorbedingung: Derselbe Klassenname kommt mehrfach vor")

        let paare = Standardkurse.liste.map { $0.name + "|" + $0.fach }
        #expect(Set(paare).count == paare.count, "Klasse und Fach müssen zusammen eindeutig sein")
    }

    @Test("Jeder Standardkurs trägt Klasse und Fach")
    func vollstaendig() {
        #expect(!Standardkurse.liste.isEmpty)
        #expect(Standardkurse.liste.count <= Kennwerte.maxKlassen)
        #expect(Kennwerte.maxKlassen == 75)
        for kurs in Standardkurse.liste {
            #expect(!kurs.name.trimmingCharacters(in: .whitespaces).isEmpty)
            #expect(!kurs.fach.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }
}

// ── Kennungen ─────────────────────────────────────────────────────────────

@Suite("Kennungen")
struct KennungPruefungen {

    @Test("Erzeugte Kennungen passen auf das Muster")
    func erzeugt() {
        for vorsatz in ["k", "e", "f", "s"] {
            let id = Kennung.neu(vorsatz)
            #expect(Kennung.istGueltig(id), "\(id)")
            #expect(id.hasPrefix(vorsatz + "-"))
        }
    }

    /// Dieselben Fälle prüft `leser_pruefen.py` an `kennungGueltig` der Ansicht.
    @Test("Das Muster: ASCII, Buchstabe oder Ziffer vorn, begrenzt")
    func muster() {
        for gut in ["k1", "e-mf3x2a1b-ab12c", "K_1.a:b", "0", "A",
                    String(repeating: "x", count: Planungsdatei.maxKennungslaenge)] {
            #expect(Kennung.istGueltig(gut), "\(gut)")
        }
        for schlecht in ["", "-k1", "_k1", ".k", ":k", "k 1", "k1\n", "k1 ", "\tk1",
                         "kä", "k/1", "k1;", "__proto__", "\u{FEFF}k1",
                         String(repeating: "x", count: Planungsdatei.maxKennungslaenge + 1)] {
            #expect(!Kennung.istGueltig(schlecht), "\(schlecht.debugDescription)")
        }
    }

    @Test("Die Ordnung nach Codepunkten stellt e + U+0301 vor é und nichts vor U+FFFF um")
    func ordnung() {
        #expect(Kennung.nachCodepunkten("e\u{301}", "\u{E9}"))
        #expect(!Kennung.nachCodepunkten("\u{E9}", "e\u{301}"))
        // Swifts `<` hielte beide für gleich.
        #expect("e\u{301}" == "\u{E9}")
        // Ein Zeichen jenseits der Grundebene steht hinter U+FFFF — nach
        // UTF-16-Einheiten stünde es davor.
        #expect(Kennung.nachCodepunkten("\u{FFFF}", "\u{1F600}"))
        #expect(!Kennung.nachCodepunkten("b", "a") && Kennung.nachCodepunkten("a", "ab"))
    }
}

// ── Pfade zusammenfassen ──────────────────────────────────────────────────

@Suite("Verweise aus einer Datei zusammenfassen")
struct ZusammenfassenPruefungen {
    private let basis = "/Users/lehrkraft/Unterricht"

    @Test("„..“ verlässt den Basisordner und wird danach als außerhalb geführt")
    func hinaus() {
        let ergebnis = Pfade.zusammenfassen("../../../System/Applications/Rechner.app", basis: basis)
        #expect(ergebnis == "/System/Applications/Rechner.app")
        #expect(Pfade.istAbsolut(ergebnis))
    }

    @Test("Verweise innerhalb bleiben relativ")
    func drinnen() {
        #expect(Pfade.zusammenfassen("Bio/AB.pdf", basis: basis) == "Bio/AB.pdf")
        #expect(Pfade.zusammenfassen("Bio/../Chemie/AB.pdf", basis: basis) == "Chemie/AB.pdf")
        #expect(Pfade.zusammenfassen("/Users/lehrkraft/Unterricht/Bio/AB.pdf", basis: basis)
                == "Bio/AB.pdf")
    }

    @Test("Ohne Basisordner bleibt alles, wie es ist")
    func ohneBasis() {
        #expect(Pfade.zusammenfassen("Bio/AB.pdf", basis: "") == "Bio/AB.pdf")
    }
}

// ── Sonderzeilen ──────────────────────────────────────────────────────────

@Suite("Sonderzeilen: Klassenleitung, Weiteres, Vertretungen (E157)")
struct SonderzeilenPruefungen {

    private func zeile(_ name: String, _ art: Zeilenart = .unterricht) -> Klasse {
        art.istSonderzeile ? Klasse.sonderzeile(art)
                           : Klasse(id: Kennung.neu("k"), name: name, fach: "", notiz: "",
                                    farbe: Farbwelt.ohneFarbe, farbeManuell: false)
    }

    @Test("Die Art aus der Datei: Bekannt heißt die Art, alles andere heißt Unterricht")
    func artLesen() {
        #expect(Zeilenart.lesen("klassenleitung") == .klassenleitung)
        #expect(Zeilenart.lesen("weiteres") == .weiteres)
        #expect(Zeilenart.lesen("vertretungen") == .vertretungen)
        #expect(Zeilenart.lesen("unterricht") == .unterricht)
        #expect(Zeilenart.lesen(nil) == .unterricht, "jede Datei bis v68 kennt kein Feld art")
        #expect(Zeilenart.lesen("Klassenleitung") == .unterricht, "genau der Schlüssel, keine Deutung")
        #expect(Zeilenart.lesen(7) == .unterricht)
        #expect(Zeilenart.lesen("") == .unterricht)
        #expect(Zeilenart.sonderzeilen == [.klassenleitung, .weiteres, .vertretungen], "die feste Folge")
        #expect(Zeilenart.sonderzeilen.map(\.titel) == ["Klassenleitung", "Weiteres", "Vertretungen"])
        #expect(Zeilenart.unterricht.titel.isEmpty && !Zeilenart.unterricht.istSonderzeile)
        #expect(Zeilenart.allCases.map(\.rang) == [0, 1, 2, 3])
    }

    @Test("Was eine Sonderzeile kann (E161): Klassenleitung und Weiteres eine Verwaltungsdatei, kein Curriculum, keinen Sitzplan; Vertretungen nichts davon (die Leistungsdokumentation jede, E662)")
    func funktionsumfang() {
        for art in Kursdateiart.allCases {
            #expect(Zeilenart.unterricht.erlaubt(art), "Unterricht kann alles")
        }
        for zeile in Zeilenart.allCases {
            #expect(zeile.erlaubt(.leistungsdokumentation),
                    Comment(rawValue: "die Leistungsdokumentation jede (E662): " + zeile.rawValue))
        }
        #expect(Zeilenart.unterricht.erlaubtSitzplan)
        for zeile in [Zeilenart.klassenleitung, .weiteres] {
            #expect(zeile.erlaubt(.verwaltung), Comment(rawValue: zeile.titel))
            #expect(!zeile.erlaubt(.curriculum), Comment(rawValue: zeile.titel))
            #expect(!zeile.erlaubtSitzplan, Comment(rawValue: zeile.titel))
        }
        #expect(!Zeilenart.vertretungen.erlaubt(.verwaltung) && !Zeilenart.vertretungen.erlaubt(.curriculum)
                && !Zeilenart.vertretungen.erlaubtSitzplan)
        let k = Klasse.sonderzeile(.klassenleitung)
        #expect(k.erlaubt(.verwaltung) && !k.erlaubt(.curriculum) && !k.erlaubtSitzplan, "die Zeile fragt ihre Art")
        // Ein Fach trägt nur, was eine Lerngruppe hat: Unterricht und die Klassenleitung.
        #expect(Zeilenart.unterricht.erlaubtFach && Zeilenart.klassenleitung.erlaubtFach)
        #expect(!Zeilenart.weiteres.erlaubtFach && !Zeilenart.vertretungen.erlaubtFach)
        #expect(k.erlaubtFach && !Klasse.sonderzeile(.weiteres).erlaubtFach)
    }

    @Test("Die Kennzahlen zählen nur die Klassen/Kurse, nicht die Sonderzeilen (Nutzer, 17.09.2026)")
    func kennzahlenOhneSonderzeilen() {
        let planung = Planung.leer(titel: "P", start: .heute, wochen: 4, basis: "",
                                   klassen: [zeile("7a"), zeile("8b"), zeile("", .klassenleitung), zeile("", .vertretungen)],
                                   fachfarben: [:])
        #expect(planung.kennzahlen.contains("2 Klassen/Kurse"), Comment(rawValue: planung.kennzahlen))
        #expect(!planung.kennzahlen.contains("4 Klassen/Kurse"))
        #expect(planung.sonderzeilenzahl == 2)
    }

    @Test("Die Fabrik: fester Titel, kein Fach, eigene Kennung, noch keine Farbe")
    func fabrik() {
        let k = Klasse.sonderzeile(.weiteres)
        #expect(k.art == .weiteres && k.istSonderzeile)
        #expect(k.name == "Weiteres" && k.fach == "" && k.notiz == "")
        #expect(k.farbe == Farbwelt.ohneFarbe && !k.farbeManuell)
        #expect(k.id.hasPrefix("k") && k.id != Klasse.sonderzeile(.weiteres).id)
        #expect(!zeile("7a").istSonderzeile)
    }

    @Test("Sonderzeilen stehen stets unter den Klassen/Kursen, in fester Folge, sonst bleibt die Reihenfolge")
    func ordnung() {
        let roh = [zeile("", .vertretungen), zeile("7a"), zeile("", .klassenleitung), zeile("8b"),
                   zeile("", .weiteres), zeile("AG")]
        let planung = Planung.leer(titel: "P", start: .heute, wochen: 4, basis: "",
                                   klassen: roh, fachfarben: [:])
        #expect(planung.klassen.map(\.name) == ["7a", "8b", "AG", "Klassenleitung", "Weiteres", "Vertretungen"])
        #expect(planung.klassen.map(\.id) == [roh[1], roh[3], roh[5], roh[2], roh[4], roh[0]].map(\.id),
                "die Kennungen wandern mit — es wird umgestellt, nicht neu angelegt")
        #expect(planung.unterrichtszeilen == 3)
        #expect(planung.hatSonderzeile(.klassenleitung) && planung.hatSonderzeile(.weiteres)
                && planung.hatSonderzeile(.vertretungen))
        #expect(planung.klassen.allSatisfy { Farbwelt.istGueltig($0.farbe) }, "jede Zeile bekommt ihre Farbe")

        // Eine geordnete Liste bleibt, wie sie ist; eine Liste ohne Sonderzeilen auch.
        #expect(Planung.geordnet(planung.klassen) == planung.klassen)
        let ohne = [zeile("9c"), zeile("5a")]
        #expect(Planung.geordnet(ohne) == ohne)
        var p2 = planung
        p2.klassen.append(zeile("10d"))
        p2.zeilenOrdnen()
        #expect(p2.klassen.map(\.name) == ["7a", "8b", "AG", "10d", "Klassenleitung", "Weiteres", "Vertretungen"],
                "eine angehängte Unterrichtszeile rückt vor die Sonderzeilen")
        #expect(p2.unterrichtszeilen == 4)
        let leer = Planung.leer(titel: "P", start: .heute, wochen: 4, basis: "", klassen: [], fachfarben: [:])
        #expect(leer.unterrichtszeilen == 0 && !leer.hatSonderzeile(.weiteres))
    }

    @Test("Zwei Zeilen derselben Art bleiben beide — der Leser verwirft nichts, die Ordnung hält ihre Folge")
    func doppelteArt() {
        let a = zeile("", .weiteres), b = zeile("", .weiteres)
        let planung = Planung.leer(titel: "P", start: .heute, wochen: 4, basis: "",
                                   klassen: [a, zeile("7a"), b], fachfarben: [:])
        #expect(planung.klassen.map(\.id) == [planung.klassen[0].id, a.id, b.id])
        #expect(planung.klassen.count == 3)
    }

    @Test("Die Übernahme in eine neue Planung trägt die Art mit und ordnet")
    func uebernahme() {
        var alte = Planung.leer(titel: "Alt", start: .heute, wochen: 4, basis: "",
                                klassen: [zeile("7a"), zeile("", .klassenleitung)], fachfarben: [:])
        let leitung = alte.klassen[1]
        alte.eintraege.append(Vorhaben(id: "v1", klasseId: leitung.id, woche: 0, titel: "Elternabend",
                                       text: "", erledigt: false, materialien: [], links: []))
        let (neue, bilanz) = Planung.mitUebernahme(
            titel: "Neu", start: .heute, wochen: 4, basis: "", klassen: [zeile("", .vertretungen), zeile("9c")],
            fachfarben: [:], ersterSchultag: nil, von: alte,
            uebernahme: [Planung.Uebernahmewunsch(klasse: leitung, mitVorhaben: true)])
        #expect(neue.klassen.map(\.name) == ["9c", "Klassenleitung", "Vertretungen"])
        #expect(neue.klassen[1].art == .klassenleitung && neue.klassen[1].id != leitung.id)
        #expect(bilanz.klassen == 1 && bilanz.vorhaben == 1)
        #expect(neue.eintraege.first?.klasseId == neue.klassen[1].id)
    }

    @Test("Die Höchstzahl gilt beim Anlegen für Klassen/Kurse, Sonderzeilen und Übernommene zusammen (Empfehlung der fünfzehnten Review)")
    func hoechstzahlMitSonderzeilen() {
        var alte = Planung.leer(titel: "Alt", start: .heute, wochen: 4, basis: "",
                                klassen: [zeile("7a"), zeile("", .weiteres)], fachfarben: [:])
        let weiteres = alte.klassen[1]
        alte.eintraege.append(Vorhaben(id: "v1", klasseId: weiteres.id, woche: 0, titel: "AG",
                                       text: "", erledigt: false, materialien: [], links: []))
        // 73 Klassen/Kurse + Klassenleitung + Vertretungen = 75; das Übernommene passt nicht mehr.
        let neueZeilen = (1...(Kennwerte.maxKlassen - 2)).map { zeile("K\($0)") }
            + [zeile("", .klassenleitung), zeile("", .vertretungen)]
        let (neue, bilanz) = Planung.mitUebernahme(
            titel: "Neu", start: .heute, wochen: 4, basis: "", klassen: neueZeilen,
            fachfarben: [:], ersterSchultag: nil, von: alte,
            uebernahme: [Planung.Uebernahmewunsch(klasse: weiteres, mitVorhaben: true)])
        #expect(neue.klassen.count == Kennwerte.maxKlassen)
        #expect(neue.klassen.suffix(2).map(\.art) == [.klassenleitung, .vertretungen], "die gewählten Sonderzeilen stehen unten")
        #expect(!neue.hatSonderzeile(.weiteres) && bilanz.klassen == 0 && bilanz.vorhaben == 0,
                "was nicht mehr passt, wird nicht übernommen — die Bilanz sagt es")
        #expect(neue.eintraege.isEmpty)
    }
}
