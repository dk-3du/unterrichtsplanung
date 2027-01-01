// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Unterrichtsplanung

/// Die Tags der Startseite im Blatt „Materialien von 3ducation.org“. Namen, Zahlen und Inhalt jedes Tags rechnet die Prüfung aus
/// dem JSON von JavaScriptCore nach, nach den Regeln der Startseite. Was die Suche findet, prüft `MaterialkatalogPruefungen`.
@Suite("Materialtags: die Leiste der Startseite")
struct MaterialtagsPruefungen {
    private static let vorlagen = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Vorlagen")
    /// Mit den Feldern `kurz`, `zeichen` und `fokus`.
    private static let mitFeldern = "inhalte-2026-12-28"
    /// Noch ohne sie.
    private static let ohneFelder = "inhalte-2026-09-17"

    private static func katalog(_ name: String) throws -> Materialkatalog {
        try Materialkatalog.lesen(try Data(contentsOf: vorlagen.appending(path: name + ".js")))
    }

    private static func klein(_ text: String) throws -> Materialkatalog {
        try Materialkatalog.lesen(Data(("const KATEGORIEN = " + text).utf8))
    }

    /// Die Kategorien der Vorlage, wie JavaScriptCore sie sieht.
    private static func roh(_ name: String) throws -> [[String: Any]] {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: vorlagen.appending(path: name + ".erwartet.json")))
        return try #require((json as? [String: Any])?["daten"] as? [[String: Any]])
    }

    @Test("E2431: Die Tags heißen, zählen und folgen aufeinander wie auf der Startseite", arguments: [mitFeldern, ohneFelder])
    func wieDieStartseite(name: String) throws {
        let kategorien = try Self.roh(name)
        let kacheln = kategorien.flatMap { $0["kacheln"] as? [[String: Any]] ?? [] }
        let fokus = min(8, kacheln.count { $0["fokus"] as? Bool == true })
        var soll: [(String, Int)] = fokus > 0 ? [("Im Fokus", fokus)] : []
        soll.append(("Alle", Set(kacheln.compactMap { $0["link"] as? String }).count))
        for k in kategorien {
            soll.append((k["kurz"] as? String ?? k["titel"] as? String ?? "", (k["kacheln"] as? [Any])?.count ?? 0))
        }
        let tags = try Self.katalog(name).tags
        #expect(tags.map(\.name) == soll.map(\.0))
        #expect(tags.map(\.anzahl) == soll.map(\.1))
        #expect(Set(tags.map(\.id)).count == tags.count, "jeder Tag ist eindeutig")
    }

    @Test("E2433: Jedes Zeichen der Liste vom 28.12.2026 hat ein eigenes Symbol, jedes Symbol gibt es im System, ein fremdes ist ein Blatt")
    func symbole() throws {
        let katalog = try Self.katalog(Self.mitFeldern)
        for kategorie in katalog.kategorien {
            #expect(!kategorie.zeichen.isEmpty && Materialtag.symbol(zu: kategorie.zeichen) != "doc", "\(kategorie.titel): \(kategorie.zeichen)")
        }
        #expect(Set(katalog.tags.map(\.symbol)).count == katalog.tags.count, "kein Symbol steht für zwei Tags")
        for tag in katalog.tags {
            #expect(NSImage(systemSymbolName: tag.symbol, accessibilityDescription: nil) != nil, "\(tag.symbol)")
        }
        #expect(Materialtag.symbol(zu: "") == "doc" && Materialtag.symbol(zu: "rakete") == "doc")
    }

    @Test("E2432: Das Blatt beginnt mit „Im Fokus“, ohne hervorgehobene Kacheln mit „Alle“; ein Tag zeigt genau seinen Bereich")
    func bereiche() throws {
        let katalog = try Self.katalog(Self.mitFeldern)
        var auswahl = Materialauswahl()
        #expect(auswahl.gewaehlt(in: katalog) == .fokus)
        let anfang = auswahl.kategorien(aus: katalog)
        #expect(anfang.map(\.titel) == ["Im Fokus"])
        #expect(anfang.map(\.beschreibung) == ["Ausgewählte Inhalte aus allen Bereichen"])
        let soll = try Self.roh(Self.mitFeldern).flatMap { $0["kacheln"] as? [[String: Any]] ?? [] }
            .filter { $0["fokus"] as? Bool == true }.compactMap { $0["titel"] as? String }.prefix(8)
        #expect(anfang.flatMap(\.kacheln).map(\.titel) == Array(soll))
        // Jeder Tag, wie ihn ein Klick wählt: sein Bereich aus dem JSON, unter „Alle“ jeder.
        let roh = try Self.roh(Self.mitFeldern)
        func titel(_ k: [String: Any]) -> [String] { (k["kacheln"] as? [[String: Any]] ?? []).compactMap { $0["titel"] as? String } }
        for tag in katalog.tags where tag.bereich != .fokus {
            auswahl.waehlen(tag.bereich)
            #expect(auswahl.gewaehlt(in: katalog) == tag.bereich)
            let gezeigt = auswahl.kategorien(aus: katalog)
            let erwartet = tag.name == "Alle" ? roh : roh.filter { ($0["kurz"] as? String ?? $0["titel"] as? String) == tag.name }
            #expect(gezeigt.map(\.titel) == erwartet.map { $0["titel"] as? String }, "\(tag.name)")
            #expect(gezeigt.map { $0.kacheln.map(\.titel) } == erwartet.map(titel), "\(tag.name)")
        }
        let alt = try Self.katalog(Self.ohneFelder)
        #expect(Materialauswahl().gewaehlt(in: alt) == .alle)
        #expect(Materialauswahl().kategorien(aus: alt) == alt.kategorien)
    }

    @Test("E2431: Die Suche geht über alle Bereiche und hebt keinen Tag hervor; ein Klick auf einen Tag beendet sie")
    func sucheUndTags() throws {
        let katalog = try Self.katalog(Self.mitFeldern)
        let chemie = try #require(katalog.tags.first { $0.name == "Chemie" }).bereich
        var auswahl = Materialauswahl()
        auswahl.waehlen(chemie)
        auswahl.suche = "Scratch"
        #expect(auswahl.gewaehlt(in: katalog) == nil)
        let treffer = auswahl.kategorien(aus: katalog)
        #expect(treffer == katalog.passend("Scratch"))
        #expect(!treffer.isEmpty && treffer.allSatisfy { Materialbereich.kategorie($0.id) != chemie }, "gefunden wird außerhalb des gewählten Tags")
        // Gelöscht: Der Tag von vorher gilt wieder. Leerzeichen allein sind kein Suchwort.
        for leer in ["", "   "] {
            auswahl.suche = leer
            #expect(auswahl.gewaehlt(in: katalog) == chemie)
        }
        auswahl.suche = "Scratch"
        auswahl.waehlen(.alle)
        #expect(auswahl.suche.isEmpty)
        #expect(auswahl.gewaehlt(in: katalog) == .alle)
    }

    @Test("E2454: Die Suche beginnt wie auf der Startseite beim zweiten Zeichen; ein einzelner Buchstabe lässt den Tag stehen")
    func sucheAbZweiZeichen() throws {
        let katalog = try Self.katalog(Self.mitFeldern)
        let chemie = try #require(katalog.tags.first { $0.name == "Chemie" }).bereich
        for bereich in [Materialbereich.fokus, chemie] {
            var auswahl = Materialauswahl()
            if bereich != .fokus { auswahl.waehlen(bereich) }
            for kurz in ["s", " s ", "Ä"] {
                auswahl.suche = kurz
                #expect(auswahl.gewaehlt(in: katalog) == bereich, "„\(kurz)“ sucht noch nicht")
                #expect(auswahl.kategorien(aus: katalog) == katalog.kategorien(in: bereich))
            }
            for lang in ["sc", "KI", "3D"] {
                auswahl.suche = lang
                #expect(auswahl.gewaehlt(in: katalog) == nil, "„\(lang)“ sucht")
                #expect(auswahl.kategorien(aus: katalog) == katalog.passend(lang))
            }
        }
    }

    @Test("E2431: Höchstens acht im Fokus, fokus gilt nur bei true, leere und namenlose Bereiche haben keinen Tag, eine leere Liste keine Tags")
    func grenzfaelle() throws {
        let zehn = (1...10).map { "{titel:\"t\($0)\",link:\"\($0).html\",fokus:true}" }.joined(separator: ",")
        let viele = try Self.klein("[{titel:\"K\",kacheln:[\(zehn)]}]")
        #expect(viele.tags.map(\.anzahl) == [8, 10, 10])
        #expect(viele.kategorien(in: .fokus).flatMap(\.kacheln).map(\.titel) == (1...8).map { "t\($0)" })
        let andere = try Self.klein("""
            [{titel:"A",kurz:"a",zeichen:7,kacheln:[{titel:"x",link:"x.html",fokus:"true"},{titel:"y",link:"y.html",fokus:1}]},
             {titel:"leer",kacheln:[]}, {kacheln:[{titel:"z",link:"x.html",fokus:false}]}]
            """)
        #expect(andere.tags.map(\.name) == ["Alle", "a"], "nur true hebt hervor")
        #expect(andere.tags.map(\.anzahl) == [2, 2], "dieselbe Adresse zählt unter „Alle“ einmal")
        #expect(andere.kategorien(in: .alle).flatMap(\.kacheln).count == 3, "gezeigt wird sie in jedem ihrer Bereiche")
        #expect(try Self.klein("[]").tags.isEmpty)
    }

    @Test("E2434: Ein Material, das die Website in zwei Bereichen führt, zählt hinterlegt einmal")
    func zaehler() throws {
        let katalog = try Self.katalog(Self.mitFeldern)
        let alle = katalog.kategorien.flatMap(\.kacheln)
        let doppelt = try #require(alle.first { k in alle.count { $0.adresse == k.adresse } == 2 })
        let einfach = try #require(alle.first { k in alle.count { $0.adresse == k.adresse } == 1 })
        let fremd = Weblink(titel: "Anderswo", adresse: "https://example.org/")
        let links = [doppelt, einfach].map { Weblink(titel: $0.titel, adresse: $0.adresse) }
        #expect(katalog.hinterlegt(in: []) == 0)
        #expect(katalog.hinterlegt(in: [fremd]) == 0)
        #expect(katalog.hinterlegt(in: [fremd, links[0]]) == 1)
        #expect(katalog.hinterlegt(in: links) == 2)
    }

    @MainActor
    @Test("E2431: Die Tags brechen um, wo die Zeile endet, und ein zu langer Name wird nicht breiter als sie")
    func umbruch() {
        /// Die Höhe in der Breite `breite`.
        func hoehe(_ inhalt: some View, _ breite: CGFloat) -> CGFloat {
            NSHostingController(rootView: Zeilenumbruch(abstand: 4) { inhalt }).sizeThatFits(in: CGSize(width: breite, height: 4000)).height
        }
        let fuenf = ForEach(0..<5, id: \.self) { _ in Color.clear.frame(width: 100, height: 20) }
        #expect(hoehe(fuenf, 860) == 20, "alle in einer Zeile")
        #expect(hoehe(fuenf, 516) == 20, "genau passend: 5 × 100 und 4 × 4")
        #expect(hoehe(fuenf, 515) == 44, "der fünfte in der zweiten Zeile")
        #expect(hoehe(fuenf, 204) == 68, "zwei je Zeile")
        #expect(hoehe(fuenf, 90) == 116, "auch wer nicht passt, bekommt nur eine Zeile")
        // Ein Text darf umbrechen: Wird er höher, hat er die Breite der Zeile bekommen, nicht seine eigene.
        let lang = Text(String(repeating: "Bereich ", count: 40))
        #expect(hoehe(lang, 200) > 3 * hoehe(lang, 4000))
    }
}
