// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI
import Testing

@testable import Unterrichtsplanung

private typealias Tag = Unterrichtsplanung.Tag

/// „Heute“ nach dem Stundenplan (3.0.0, BU6: C1 bis C6). Dieselben Fälle mit denselben Rohdaten rechnet die Web App in
/// `leser_pruefen.py` (`HEUTEFAELLE`); dass sie wortgleich sind, prüft `masse_pruefen.py`.
@Suite("Heute: die Stunden des Tages")
struct TagesstundenPruefungen {

    private static let klassen = #""klassen":[{"id":"k1","name":"5c"},{"id":"k2","name":"7b"},{"id":"k3","name":"8c"},{"id":"k4","name":"AG"}]"#

    /// Name, Tag, Rohdaten und die Liste in einer Zeile Text (`kurz`).
    static let faelle: [(name: String, tag: String, felder: String, erwartet: String)] = [
        ("C1: Die Stunden stehen nach ihrem Beginn da, nicht nach den Zeilen; bei gleichem Beginn nach den Zeilen", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":3},{"klasseId":"k4","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":1},{"klasseId":"k3","tag":2,"beginn":"07:15","ende":"07:40"}]}]},"eintraege":[]"#,
         "07:15-07:40//k3///;07:45-08:30/1. Stunde/k2///;07:45-08:30/1. Stunde/k4///;09:40-10:25/3. Stunde/k1///|||"),
        ("C3: Jedes Vorhaben steht genau einmal da, unter der ersten Stunde; die zweite verweist dorthin", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"raum":"204"},{"klasseId":"k1","tag":2,"stunde":3,"raum":"204"},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","pruefung":true,"pruefungstag":"2026-08-18"},{"id":"e3","klasseId":"k1","woche":1,"titel":"e3","datum":"2026-08-19"},{"id":"e4","klasseId":"k1","woche":1,"titel":"e4"},{"id":"e5","klasseId":"k2","woche":1,"titel":"e5"}]"#,
         "07:45-08:30/1. Stunde/k1/204/e1+e2/;08:35-09:20/2. Stunde/k2///;09:40-10:25/3. Stunde/k1/204//1. Stunde||e4,e5|"),
        ("C3: Ohne Vorhaben verweist die zweite Stunde nirgendwohin", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k1","tag":2,"stunde":3}]}]},"eintraege":[]"#,
         "07:45-08:30/1. Stunde/k1///;09:40-10:25/3. Stunde/k1///|||"),
        ("C4: Eine Doppelstunde ist eine Zeile, ein anderer Raum trennt", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":2,"raum":"204"},{"klasseId":"k1","tag":2,"stunde":1,"raum":"204"},{"klasseId":"k1","tag":2,"stunde":3,"raum":"Halle"},{"klasseId":"k1","tag":2,"stunde":4,"raum":"204"},{"klasseId":"k2","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"}]"#,
         "07:45-09:20/1.–2. Stunde/k1/204/e1/;07:45-09:20/1.–2. Stunde/k2///;09:40-10:25/3. Stunde/k1/Halle//1.–2. Stunde;10:30-11:15/4. Stunde/k1/204//1.–2. Stunde|||"),
        ("Eine freie Uhrzeit geht vor und trägt das Vorhaben; zwei gleiche sind eine Zeile", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":2},{"klasseId":"k1","tag":2,"beginn":"07:15","ende":"07:40"},{"klasseId":"k1","tag":2,"beginn":"07:15","ende":"07:40","woche":"a"}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"}]"#,
         "07:15-07:40//k1//e1/;08:35-09:20/2. Stunde/k1///07:15|||"),
        ("C5: Termine, Korrekturen und Vorbereitungen stehen unter „Weitere“, Termine mit Uhrzeit oben", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","korrektur":true,"datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","vorbereitung":true,"datum":"2026-08-18"},{"id":"e3","klasseId":"k1","woche":1,"titel":"e3","termin":"m-1","terminzeit":"10:00","datum":"2026-08-18"},{"id":"e4","klasseId":"k2","woche":1,"titel":"e4","termin":"m-2","terminzeit":"08:00","datum":"2026-08-18"},{"id":"e5","klasseId":"k1","woche":1,"titel":"e5","termin":"m-3","datum":"2026-08-18"},{"id":"e6","klasseId":"k3","woche":1,"titel":"e6","datum":"2026-08-18"},{"id":"e7","klasseId":"k1","woche":1,"titel":"e7","datum":"2026-08-18"},{"id":"e8","klasseId":"k2","woche":1,"titel":"e8","termin":"m-4","terminzeit":"08:00","datum":"2026-08-18"}]"#,
         "07:45-08:30/1. Stunde/k1//e7/;08:35-09:20/2. Stunde/k2///Weitere Vorhaben|e4,e8,e3,e1,e2,e5,e6||"),
        ("C6: Nur Einträge ohne Uhrzeit: keine Stunden, die Folge wie in 2.9.12", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2},{"klasseId":"k2","tag":2}]}]},"eintraege":[{"id":"e1","klasseId":"k2","woche":1,"titel":"e1","termin":"m-1","terminzeit":"08:00","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","datum":"2026-08-18"},{"id":"e3","klasseId":"k1","woche":1,"titel":"e3"}]"#,
         "|e2,e1|e3|"),
        ("C6: Ohne Stundenplan: dasselbe", "2026-08-18",
         #""eintraege":[{"id":"e1","klasseId":"k2","woche":1,"titel":"e1","termin":"m-1","terminzeit":"08:00","hausaufgabe":true,"kommentar":"Rückruf","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","datum":"2026-08-18"},{"id":"e3","klasseId":"k1","woche":1,"titel":"e3"}]"#,
         "|e2,e1|e3|"),
        ("C2: An einem Ferientag findet keine Stunde statt, die Woche bleibt", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2"}],"ferien":[{"id":"f1","name":"Brückentag","von":"2026-08-18","bis":"2026-08-18"}]"#,
         "|e1|e2|"),
        ("C2: Eine freie Woche hat weder Stunden noch eine Wochengruppe", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2"}],"frei":["2026-08-17"]"#,
         "|e1||"),
        ("C2: Eine in dieser Woche freigestellte Zeile hat keine Stunde, für heute Eingetragenes bleibt", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2"}],"zellenfrei":[{"klasseId":"k1","woche":"2026-08-17"}]"#,
         "08:35-09:20/2. Stunde/k2///|e1||"),
        ("In einer A-Woche stehen die Einträge für A und für jede Woche da, derselbe einmal", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"woche":"a"},{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2,"woche":"b"},{"klasseId":"k3","tag":2,"stunde":3,"woche":"a"}]}],"wechsel":{"regel":"fortlaufend","ersteAWoche":"2026-08-17"}},"eintraege":[]"#,
         "07:45-08:30/1. Stunde/k1///;09:40-10:25/3. Stunde/k3///|||a"),
        ("In einer B-Woche stehen die für B und für jede Woche da", "2026-08-25",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"woche":"a"},{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k2","tag":2,"stunde":2,"woche":"b"},{"klasseId":"k3","tag":2,"stunde":3,"woche":"a"}]}],"wechsel":{"regel":"fortlaufend","ersteAWoche":"2026-08-17"}},"eintraege":[]"#,
         "07:45-08:30/1. Stunde/k1///;08:35-09:20/2. Stunde/k2///|||b"),
        ("Am ersten Tag eines neuen Plans gilt der neue", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]},{"ab":"2026-08-18","eintraege":[{"klasseId":"k2","tag":2,"stunde":1}]}]},"eintraege":[]"#,
         "07:45-08:30/1. Stunde/k2///|||"),
        ("Solange noch kein Plan gilt, stehen keine Stunden da (R-G109-W02)", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"}],"plaene":[{"ab":"2026-08-25","eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"}]"#,
         "|e1||"),
        ("Am Wochenende gibt es keine Stunden", "2026-08-22",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1"}]"#,
         "||e1|"),
        ("Außerhalb des Zeitraums gibt es keine Stunden", "2026-09-08",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1"}]"#,
         "|||"),
        ("C4: Drei Stunden hintereinander sind eine Zeile, ein Raum nur an einer trennt", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k1","tag":2,"stunde":2},{"klasseId":"k1","tag":2,"stunde":3},{"klasseId":"k2","tag":2,"stunde":1,"raum":"204"},{"klasseId":"k2","tag":2,"stunde":2}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","erledigt":true,"datum":"2026-08-18"},{"id":"e2","klasseId":"k2","woche":1,"titel":"e2","datum":"2026-08-18"}]"#,
         "07:45-10:25/1.–3. Stunde/k1//e1/;07:45-08:30/1. Stunde/k2/204/e2/;08:35-09:20/2. Stunde/k2///1. Stunde|||"),
        ("Bei gleichem Beginn geht das frühere Ende vor", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"beginn":"07:15","ende":"08:00"},{"klasseId":"k2","tag":2,"beginn":"07:15","ende":"07:40"}]}]},"eintraege":[]"#,
         "07:15-07:40//k2///;07:15-08:00//k1///|||"),
        ("C5: Hat die Klasse heute nur eine Korrektur und einen Termin, verweisen ihre Stunden auf „Weitere Vorhaben“ (E2338)", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k1","tag":2,"stunde":3}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","korrektur":true,"datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","termin":"m-1","terminzeit":"10:00","datum":"2026-08-18"}]"#,
         "07:45-08:30/1. Stunde/k1///Weitere Vorhaben;09:40-10:25/3. Stunde/k1///Weitere Vorhaben|e2,e1||"),
        ("C5: Steht ein Vorhaben unter der ersten Stunde, verweist die spätere dorthin, auch neben einer Korrektur (R-F14-02)", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1},{"klasseId":"k1","tag":2,"stunde":3}]}]},"eintraege":[{"id":"e1","klasseId":"k1","woche":1,"titel":"e1","datum":"2026-08-18"},{"id":"e2","klasseId":"k1","woche":1,"titel":"e2","korrektur":true,"datum":"2026-08-18"}]"#,
         "07:45-08:30/1. Stunde/k1//e1/;09:40-10:25/3. Stunde/k1///1. Stunde|e2||"),
        ("Nach Schulwoche gezählt: Die erste Woche nach den Ferien ist eine A-Woche", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"wechsel":{"regel":"schulwoche","aWoche":"ungerade"},"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"woche":"a"},{"klasseId":"k2","tag":2,"stunde":1,"woche":"b"}]}]},"eintraege":[],"ferien":[{"id":"f1","name":"Ferien","von":"2026-08-10","bis":"2026-08-14"}]"#,
         "07:45-08:30/1. Stunde/k1///|||a"),
        ("C4: Derselbe Raum, einmal mit zusammengesetztem, einmal mit zerlegtem „ü“, trennt nicht", "2026-08-18",
         #""stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},{"beginn":"08:35","ende":"09:20"},{"beginn":"09:40","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"plaene":[{"eintraege":[{"klasseId":"k1","tag":2,"stunde":1,"raum":"K\u00fcche"},{"klasseId":"k1","tag":2,"stunde":2,"raum":"Ku\u0308che"}]}]},"eintraege":[]"#,
         "07:45-09:20/1.–2. Stunde/k1/Küche//|||")
    ]

    /// Je Stunde „Beginn-Ende/Stunde/Klasse/Raum/Vorhaben/siehe“, dann die weiteren Vorhaben, die der Woche, A oder B.
    private func kurz(_ liste: Tagesliste) -> String {
        let stunden: [String] = liste.stunden.map { s in
            [s.beginn.text + "-" + s.ende.text, s.stundentext ?? "", s.klasse.id, s.raum,
             s.posten.map(\.id).joined(separator: "+"), s.siehe ?? ""].joined(separator: "/")
        }
        return [stunden.joined(separator: ";"), liste.amTag.map(\.id).joined(separator: ","),
                liste.inDerWoche.map(\.id).joined(separator: ","), liste.wochenart?.rawValue ?? ""].joined(separator: "|")
    }

    fileprivate static func planung(_ felder: String) throws -> Planung {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":4,"# + klassen + "," + felder + "}"
        return try Planungsdatei.lesenMitBilanz(Data(roh.utf8)).planung
    }

    @Test("C1 bis C6: Die Stunden des Tages, ihre Vorhaben und was sonst ansteht, gerechnet wie in der Web App", arguments: faelle.indices)
    func wieDieWebApp(_ nummer: Int) throws {
        let fall = Self.faelle[nummer]
        let liste = try Self.planung(fall.felder).tagesliste(am: try #require(Tag(iso: fall.tag)))
        let ist = kurz(liste)
        #expect(ist == fall.erwartet, Comment(rawValue: fall.name))
        // Jedes Vorhaben genau einmal, keines fehlt (R-BU6-01).
        #expect(liste.alle.map(\.id).sorted() == fall.erwartet.matches(of: /e[0-9]+/).map { String($0.output) }.sorted())
        #expect(Set(liste.stunden.map(\.id)).count == liste.stunden.count)
    }

    @Test("Eine Stunde ohne Vorhaben steht auf der Liste, gezählt werden nur Vorhaben (E2268)")
    func stundeOhneVorhaben() throws {
        let liste = try Self.planung(Self.faelle[0].felder).tagesliste(am: try #require(Tag(iso: Self.faelle[0].tag)))
        #expect(!liste.istLeer && liste.anzahl == 0 && liste.offen == 0)
    }

    @Test("Ein Vorhaben unter einer Stunde zählt mit, ein erledigtes nicht als offen (R-BU6-01)")
    func gezaehlt() throws {
        let fallOderNil = Self.faelle.first { $0.name.hasPrefix("C4: Drei") }
        let fall = try #require(fallOderNil)
        let liste = try Self.planung(fall.felder).tagesliste(am: try #require(Tag(iso: fall.tag)))
        #expect(liste.amTag.isEmpty && liste.anzahl == 2 && liste.erledigt == 1 && liste.offen == 1)
    }
}

/// Das Blatt „Heute“ (3.0.0, BU7: C6, C7).
@Suite("Heute: das Blatt")
@MainActor
struct HeuteBlattPruefungen {

    /// Die Liste des Falls, dessen Name so beginnt.
    private func liste(_ anfang: String) throws -> Tagesliste {
        let fallOderNil = TagesstundenPruefungen.faelle.first { $0.name.hasPrefix(anfang) }
        let fall = try #require(fallOderNil)
        return try TagesstundenPruefungen.planung(fall.felder).tagesliste(am: try #require(Tag(iso: fall.tag)))
    }

    @Test("C6: Ohne Stunden stehen die Kästen aus 2.9.12 da, mit ihnen „Stundenplan“ und „Weitere Vorhaben heute“")
    func kaesten() throws {
        #expect(HeuteDialog.abschnitte(try liste("C6: Ohne Stundenplan")) == [.eingetragen, .woche, .hinweis])
        #expect(HeuteDialog.abschnitte(try liste("C6: Nur Einträge ohne Uhrzeit")) == [.eingetragen, .woche, .hinweis])
        #expect(HeuteDialog.abschnitte(try liste("C5")) == [.stundenplan, .weitere, .hinweis])
        #expect(HeuteDialog.abschnitte(try liste("C3: Jedes")) == [.stundenplan, .woche, .hinweis])
        #expect(HeuteDialog.abschnitte(try liste("C1")) == [.stundenplan], "ohne Haken kein Hinweis zum Haken")
        #expect(HeuteDialog.abschnitte(try liste("Außerhalb")).isEmpty)
        // Der Körper baut die Kästen aus dieser Folge und mit diesen Überschriften (R-BU7-02).
        #expect([.stundenplan, .weitere, .eingetragen, .woche, .hinweis].map(\HeuteDialog.Abschnitt.ueberschrift)
                == ["Stundenplan", "Weitere Vorhaben heute", "Für heute eingetragen", "Diese Woche, ohne festen Tag", nil])
    }

    @Test("C7: Titel, Menü und Knopf sagen „Heute“, im leeren Blatt steht keine Überschrift (R-BU7-02)")
    func titelUeberall() throws {
        let blatt = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/HeuteDialog.swift"))
        #expect(blatt.contains(#"Dialograhmen(titel: "Heute","#) && blatt.components(separatedBy: #""Heute""#).count == 2,
                "nur der Titel, keine Überschrift in irgendeiner Form (R-BU8-06)")
        #expect(blatt.contains("ForEach(Self.abschnitte(liste), id: \\.self) { kasten($0, liste) }"))
        #expect(try HuelltabellePruefungen.quelle("App/Befehle.swift").contains(#""Heute …""#))
        #expect(try HuelltabellePruefungen.quelle("Oberflaeche/Hauptansicht.swift").contains("Heute — Liste zum Abhaken (⌘D)"))
    }

    @Test("Die Zeile einer Stunde passt mit langem Namen, Raum und Vorhaben in den Kasten (R-BU7-01)")
    func stundenzeileImKasten() throws {
        // Das Blatt erzwingt seine Breite selbst (R-BG8c-02), darum die Zeile für sich, an einem festen Tag.
        let lang = String(repeating: "Lang ", count: 12)
        let fallOderNil = TagesstundenPruefungen.faelle.first { $0.name.hasPrefix("C3: Jedes") }
        let fall = try #require(fallOderNil)
        var planung = try TagesstundenPruefungen.planung(fall.felder)
        for i in planung.klassen.indices { planung.klassen[i].name = lang; planung.klassen[i].fach = lang }
        for i in planung.eintraege.indices { planung.eintraege[i].titel = lang }
        for i in planung.stundenplan.plaene[0].eintraege.indices {
            planung.stundenplan.plaene[0].eintraege[i].raum = String(repeating: "R", count: Stundenplan.maxRaum)
        }
        let stunden = planung.tagesliste(am: try #require(Tag(iso: fall.tag))).stunden
        #expect(stunden.contains { !$0.posten.isEmpty } && stunden.contains { $0.posten.isEmpty })
        let speicher = Planungsspeicher(vorschau: planung)
        for stunde in stunden {
            let breite = NSHostingController(rootView: Tagesstundenzeile(stunde: stunde).environment(speicher))
                .sizeThatFits(in: CGSize(width: Formblatt.zeile, height: 400)).width
            #expect(breite > 270 && breite <= Formblatt.zeile + 0.5, "\(stunde.beginn.text): \(breite) pt")
        }
    }

    @Test("Die Unterzeile von „Heute“ nennt Tag, Woche, A oder B und die Zahl der Vorhaben")
    func unterzeile() throws {
        #expect(HeuteDialog.unterzeile(try liste("C5"), schulwoche: 2) == "Dienstag, 18.08.2026 · KW 34 / 2. Schulwoche · 8 Vorhaben · 8 offen")
        #expect(HeuteDialog.unterzeile(try liste("In einer A-Woche"), schulwoche: nil) == "Dienstag, 18.08.2026 · KW 34 · A-Woche · keine Vorhaben")
        #expect(HeuteDialog.unterzeile(try liste("In einer B-Woche"), schulwoche: nil) == "Dienstag, 25.08.2026 · KW 35 · B-Woche · keine Vorhaben")
        #expect(HeuteDialog.unterzeile(try liste("Außerhalb"), schulwoche: nil) == "Dienstag, 08.09.2026 · nichts eingetragen")
    }

    @Test("An einer Stunde ohne Vorhaben steht „kein Vorhaben für heute“, an der zweiten der Verweis auf die erste")
    func stundenhinweise() throws {
        #expect(try liste("C3: Jedes").stunden.map(HeuteDialog.stundenhinweis) == [nil, "kein Vorhaben für heute", "siehe 1. Stunde"])
        #expect(try liste("Eine freie Uhrzeit").stunden.map(HeuteDialog.stundenhinweis) == [nil, "siehe 07:15"])
        #expect(try liste("C3: Ohne").stunden.map(HeuteDialog.stundenhinweis) == ["kein Vorhaben für heute", "kein Vorhaben für heute"])
        #expect(try liste("C5: Hat").stunden.map(HeuteDialog.stundenhinweis) == ["siehe Weitere Vorhaben", "siehe Weitere Vorhaben"])
    }

    @Test("E2340: Der Vorhaben-Dialog nennt an der Hausaufgabe „Heute“, im ganzen Wortlaut")
    func hausaufgabe() throws {
        let datei = "Oberflaeche/Dialoge/VorhabenDialog.swift"
        #expect(try HuelltabellePruefungen.satz(datei, ab: "Die Zeile ist freiwillig.") == "Die Zeile ist freiwillig. Die Hausaufgabe "
                + "steht in „Heute“, im Ausdruck und im Detail der Web App, im Raster nur als Zeichen an der Kachel.")
        #expect(try HuelltabellePruefungen.satz(datei, ab: "Das Vorhaben bekommt eine Hausaufgabe") == "Das Vorhaben bekommt eine "
                + "Hausaufgabe — mit Zeichen im Raster, in „Heute“ und in der Web App.")
    }

    @Test("Die neuen Erläuterungen in „Heute“ im ganzen Wortlaut (V13, E2279)")
    func neueErlaeuterungen() throws {
        let datei = "Oberflaeche/Dialoge/HeuteDialog.swift"
        let ersteOderNil = try HuelltabellePruefungen.satz(datei, ab: "Vorhaben des Stundenplanes")
        #expect(ersteOderNil == #"Vorhaben des Stundenplanes in chronologischer Reihenfolge, mit den Prüfungen für den \(liste.tag.deutsch)."#)
        let zweiteOderNil = try HuelltabellePruefungen.satz(datei, ab: "Vorhaben und Prüfungen für den")
        #expect(zweiteOderNil == #"Vorhaben und Prüfungen für den \(liste.tag.deutsch) ohne Einordnung im Stundenplan."#)
    }

    @Test("Auch mit 16 Stunden, langen Namen und Räumen bleibt „Heute“ 744 breit und höchstens 700 hoch")
    func mass() throws {
        var planung = Planung.leer(titel: "Voll", start: Tag.heute.montagDerWoche, wochen: 2, basis: "",
                                   klassen: [Klasse(id: "k1", name: String(repeating: "Lange Bezeichnung ", count: 5), fach: "Fach",
                                                    notiz: "", farbe: 0, farbeManuell: false)], fachfarben: [:])
        planung.stundenplan.stunden = (0..<16).map { Stundenplan.Stunde(beginn: Uhrzeit(minuten: 420 + $0 * 45), ende: Uhrzeit(minuten: 460 + $0 * 45)) }
        planung.stundenplan.plaene = [Stundenplan.Plan(eintraege: Wochentag.allCases.flatMap { tag in
            (1...16).map { Stundenplan.Eintrag(klasseId: "k1", tag: tag, lage: .stunde($0), raum: String(repeating: "R", count: 39) + String($0 % 10)) }
        })]
        let gross = NSHostingController(rootView: HeuteDialog().environment(Planungsspeicher(vorschau: planung)))
            .sizeThatFits(in: CGSize(width: 4000, height: 4000))
        #expect(abs(gross.width - 744) < 0.5 && gross.height <= 700.5, "\(Int(gross.width)) × \(Int(gross.height))")
    }
}
