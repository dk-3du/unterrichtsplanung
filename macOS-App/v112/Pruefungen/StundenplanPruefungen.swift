// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag
private typealias Eintrag = Stundenplan.Eintrag

/// Der Stundenplan im Modell und in der Datei (3.0.0, BU2): B1 bis B4, B7, B8.
@Suite("Stundenplan: Modell und Datei")
struct StundenplanPruefungen {

    private static func uhr(_ text: String) -> Uhrzeit { Uhrzeit(eingabe: text) ?? Uhrzeit(minuten: 0) }

    private static let raster = [Stundenplan.Stunde(beginn: uhr("07:45"), ende: uhr("08:30")),
                                 Stundenplan.Stunde(beginn: uhr("08:35"), ende: uhr("09:20")),
                                 Stundenplan.Stunde(beginn: uhr("09:40"), ende: uhr("10:25"))]

    /// „K6a“, „7b“ und die Zeile „Vertretungen“, ab Montag, 10.08.2026.
    private static func planung() throws -> Planung {
        let start = try #require(Tag(iso: "2026-08-10"))
        return Planung.leer(
            titel: "Stundenplan", start: start, wochen: 40, basis: "",
            klassen: [Klasse(id: "k1", name: "K6a", fach: "Biologie", notiz: "", farbe: 0, farbeManuell: false),
                      Klasse(id: "k2", name: "7b", fach: "Informatik", notiz: "", farbe: 1, farbeManuell: false),
                      Klasse(id: "k3", name: "Vertretungen", fach: "", notiz: "", farbe: Farbwelt.ohneFarbe,
                             farbeManuell: false, art: .vertretungen)],
            fachfarben: [:])
    }

    /// Alles, was die Datei tragen kann: Raster, freie Zeit, Eintrag ohne Uhrzeit, Raum, A und B, zwei Pläne.
    private static func voll() throws -> Planung {
        var p = try planung()
        p.stundenplan.stunden = raster
        p.stundenplan.wechsel = .fortlaufend(ersteAWoche: p.start)
        p.stundenplan.plaene = [
            Stundenplan.Plan(eintraege: [
                Eintrag(klasseId: "k1", tag: .montag, lage: .stunde(1), raum: "204"),
                Eintrag(klasseId: "k1", tag: .montag, lage: .stunde(2), raum: "204"),
                Eintrag(klasseId: "k2", tag: .dienstag, lage: .stunde(3), woche: .a, raum: "112"),
                Eintrag(klasseId: "k3", tag: .dienstag, lage: .stunde(3), woche: .b),
                Eintrag(klasseId: "k2", tag: .mittwoch, lage: .zeit(beginn: uhr("14:15"), ende: uhr("15:45")), raum: "AG"),
                Eintrag(klasseId: "k2", tag: .freitag, lage: .ohneUhrzeit),
            ]),
            Stundenplan.Plan(ab: Tag(iso: "2027-02-01"), eintraege: [
                Eintrag(klasseId: "k1", tag: .donnerstag, lage: .stunde(1), woche: .b, raum: "Halle 2"),
            ]),
        ]
        return p
    }

    private func schluessel(_ daten: Data) throws -> [String: Any] {
        let objekt = try JSONSerialization.jsonObject(with: daten) as? [String: Any]
        return try #require(objekt)
    }

    /// Ein Stundenplan in einer Zeile Text, dieselbe Form wie `STUNDENPLANTEXT` in `leser_pruefen.py`.
    private func kurz(_ s: Stundenplan) -> String {
        let stunden: String = s.stunden.map { $0.beginn.text + "-" + $0.ende.text }.joined(separator: ",")
        let regel: String = switch s.wechsel {
        case .keiner: "keine"
        case .fortlaufend(let woche): "fortlaufend " + woche.iso
        case .kalenderwoche(let ungerade): "kalenderwoche " + (ungerade ? "ungerade" : "gerade")
        case .schulwoche(let ungerade): "schulwoche " + (ungerade ? "ungerade" : "gerade")
        }
        var plaene: [String] = []
        for plan in s.plaene {
            let eintraege: [String] = plan.eintraege.map { eintragstext($0) }
            plaene.append((plan.ab?.iso ?? "") + ":" + eintraege.joined(separator: ","))
        }
        return stunden + " / " + regel + " / " + plaene.joined(separator: ";")
    }

    private func eintragstext(_ e: Eintrag) -> String {
        let lage: String = switch e.lage {
        case .stunde(let nummer): "\(nummer)"
        case .zeit(let beginn, let ende): beginn.text + "-" + ende.text
        case .ohneUhrzeit: "ohne"
        }
        return [e.klasseId, String(e.tag.rawValue), lage, e.woche.rawValue, e.raum].joined(separator: " ")
    }

    private func lesen(_ felder: String) throws -> (planung: Planung, uebergangen: String) {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":40,"klassen":["#
            + #"{"id":"k1","name":"K6a","unterrichtstage":[1,3]},{"id":"k2","name":"7b"}]"# + felder + "}"
        let (planung, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        let teile = bilanz.verworfenes + bilanz.hinweise
        return (planung, teile.isEmpty ? "" : "Übergangen: " + teile.joined(separator: ", ") + ".")
    }

    // ── B1: hin und zurück ────────────────────────────────────────────────

    @Test("B1: Schreiben und Lesen ergibt denselben Stundenplan, mit Raster, freier Zeit, ohne Uhrzeit, Raum, A und B, zwei Plänen")
    func rundreise() throws {
        let ersteAWoche = try #require(Tag(iso: "2026-08-17"))
        let alle: [Stundenplan.Wechsel] = [.keiner, .fortlaufend(ersteAWoche: ersteAWoche),
                                           .kalenderwoche(aUngerade: true), .kalenderwoche(aUngerade: false),
                                           .schulwoche(aUngerade: true), .schulwoche(aUngerade: false)]
        for wechsel in alle {
            var vorher = try Self.voll()
            vorher.stundenplan.wechsel = wechsel
            let (nachher, bilanz) = try Planungsdatei.lesenMitBilanz(try Planungsdatei.schreiben(vorher))
            #expect(nachher.stundenplan == vorher.stundenplan)
            #expect(bilanz.istLeer && bilanz.unbekannteAngaben == 0)
        }
    }

    @Test("B1: Die Datei nennt je Eintrag nur, was gesetzt ist")
    func formDerDatei() throws {
        let d = try schluessel(try Planungsdatei.schreiben(try Self.voll()))
        #expect(d["version"] as? Int == 2, "die Fassung der Datei bleibt 2 (E2260)")
        let s = try #require(d["stundenplan"] as? [String: Any])
        #expect(Set(s.keys) == ["stunden", "wechsel", "plaene"])
        #expect((s["stunden"] as? [[String: String]])?.first == ["beginn": "07:45", "ende": "08:30"])
        #expect(s["wechsel"] as? [String: String] == ["regel": "fortlaufend", "ersteAWoche": "2026-08-10"])
        let plaene = try #require(s["plaene"] as? [[String: Any]])
        #expect(plaene.map { $0["ab"] as? String } == [nil, "2027-02-01"])
        let eintraege = try #require(plaene[0]["eintraege"] as? [[String: Any]])
        #expect(eintraege.map { $0.keys.sorted() } == [
            ["klasseId", "raum", "stunde", "tag"], ["klasseId", "raum", "stunde", "tag"],
            ["klasseId", "raum", "stunde", "tag", "woche"], ["klasseId", "stunde", "tag", "woche"],
            ["beginn", "ende", "klasseId", "raum", "tag"], ["klasseId", "tag"],
        ])
        // Ältere Versionen sehen die Tage aller Pläne und Wochen (E2274).
        let klassen = try #require(d["klassen"] as? [[String: Any]])
        #expect(klassen.map { $0["unterrichtstage"] as? [Int] } == [[1, 4], [2, 3, 5], [2]])
    }

    // ── B2, B3: Planungen ohne Stundenplan ────────────────────────────────

    @Test("B2: Eine Planung ohne Stundenplan schreibt sich Byte für Byte wie bisher, ohne neuen Schlüssel")
    func ohneStundenplanBytegleich() throws {
        let alt = Data(LeistungsdokumentationPruefungen.dateiOhneLeistungsdokumentation.utf8)
        let (gelesen, bilanz) = try Planungsdatei.lesenMitBilanz(alt)
        #expect(bilanz.istLeer)
        #expect(gelesen.stundenplan.nurTage)
        let neu = try Planungsdatei.schreiben(gelesen)
        #expect(neu == alt, "Byte für Byte, wie 2.9.12 sie schrieb")

        // Schon eine Stunde des Rasters: genau ein Schlüssel mehr. Wieder entfernt: die alten Bytes.
        var mit = gelesen
        mit.stundenplan.stunden = [Self.raster[0]]
        let mitDaten = try Planungsdatei.schreiben(mit)
        let mehr = Set(try schluessel(mitDaten).keys).subtracting(try schluessel(alt).keys)
        #expect(mehr == ["stundenplan"])
        mit.stundenplan.letzteStundeEntfernen()
        let ohne = try Planungsdatei.schreiben(mit)
        #expect(ohne == alt)
    }

    @Test("B3: Die Unterrichtstage einer älteren Datei stehen als „ohne Uhrzeit“ im Plan und nach dem Sichern wie vorher")
    func alteUnterrichtstage() throws {
        let (gelesen, uebergangen) = try lesen("")
        #expect(uebergangen == "")
        #expect(gelesen.stundenplan == Stundenplan(plaene: [Stundenplan.Plan(eintraege: [
            Eintrag(klasseId: "k1", tag: .montag, lage: .ohneUhrzeit),
            Eintrag(klasseId: "k1", tag: .mittwoch, lage: .ohneUhrzeit),
        ])]))
        #expect(gelesen.unterrichtstage(klasse: "k1") == [.montag, .mittwoch])
        #expect(gelesen.unterrichtstage(klasse: "k2").isEmpty)
        let klassen = try #require(try schluessel(try Planungsdatei.schreiben(gelesen))["klassen"] as? [[String: Any]])
        #expect(klassen.map { $0["unterrichtstage"] as? [Int] } == [[1, 3], []])
    }

    @Test("B3: 75 Zeilen mit je fünf Unterrichtstagen bleiben vollständig, auch wenn der Stundenplan danach in der Datei steht")
    func vieleTageOhneVerlust() throws {
        let klassen = (1...75).map { #"{"id":"k\#($0)","name":"K\#($0)","unterrichtstage":[1,2,3,4,5]}"# }
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":40,"klassen":["#
            + klassen.joined(separator: ",") + "]}"
        var p = try Planungsdatei.lesen(Data(roh.utf8))
        #expect(p.stundenplan.plaene[0].eintraege.count == 375)
        p.stundenplan.stunden = Self.raster
        let (nachher, bilanz) = try Planungsdatei.lesenMitBilanz(try Planungsdatei.schreiben(p))
        #expect(bilanz.istLeer)
        #expect(nachher.stundenplan == p.stundenplan)
    }

    // ── B4: beide Leser gleich ────────────────────────────────────────────
    // Dieselben Rohdaten und Erwartungen stehen in `leser_pruefen.py`.

    @Test("B4: Unlesbare Uhrzeiten, Ende vor Beginn, unbekannte Zeile und Stunde außerhalb des Zeitrasters, gelesen wie in der Web App")
    func lesenWieDieWebApp() throws {
        let (gelesen, uebergangen) = try lesen(#","stundenplan":{"stunden":[{"beginn":"07:45","ende":"08:30"},"#
            + #"{"beginn":"09:20","ende":"08:35"},{"beginn":"25:99","ende":"10:25"},{"beginn":"10:30","ende":"11:15"}],"#
            + #""wechsel":{"regel":"kalenderwoche","aWoche":"gerade"},"plaene":[{"eintraege":["#
            + #"{"klasseId":"k1","tag":1,"stunde":1,"raum":"204"},"#
            + #"{"klasseId":"k1","tag":1,"stunde":1,"raum":"205"},"#
            + #"{"klasseId":"k1","tag":2,"stunde":3},"#
            + #"{"klasseId":"k1","tag":3,"beginn":"25:99","ende":"08:30"},"#
            + #"{"klasseId":"k1","tag":4,"beginn":745,"ende":"08:30"},"#
            + #"{"klasseId":"k2","tag":4,"beginn":"15:45","ende":"14:15","woche":"b"},"#
            + #"{"klasseId":"k2","tag":4,"beginn":"7:45","ende":"08:30","woche":"c"},"#
            + #"{"klasseId":"k9","tag":1,"stunde":1},{"klasseId":"k2","tag":6,"stunde":1},"x","#
            + #"{"klasseId":"k2","tag":5,"stunde":null}]}]}"#)
        #expect(kurz(gelesen.stundenplan) == "07:45-08:30,09:20-08:35 / kalenderwoche gerade / :k1 1 1  204,k1 2 ohne  ,"
                + "k1 3 ohne  ,k1 4 ohne  ,k2 4 15:45-14:15 b ,k2 4 ohne  ,k2 5 ohne  ")
        #expect(uebergangen == "Übergangen: 2 Stunden des Zeitrasters, 4 regelmäßig wiederkehrende Vorhaben, 4 Uhrzeiten, "
                + "1 Angabe zu A- und B-Wochen.")
    }

    @Test("B4: Einträge folgen einer ersetzten Kennung ihrer Zeile, gelesen wie in der Web App (R-G109-M05)")
    func ersetzteKennung() throws {
        let roh = #"{"typ":"unterrichtsplanung","version":2,"start":"2026-08-10","wochen":40,"klassen":["#
            + #"{"id":"k1","name":"5c"},{"id":"k!2","name":"7b"}],"stundenplan":{"plaene":[{"eintraege":["#
            + #"{"klasseId":"k!2","tag":1},{"klasseId":"k1","tag":2},{"klasseId":"k!3","tag":3}]}]}}"#
        let (p, bilanz) = try Planungsdatei.lesenMitBilanz(Data(roh.utf8))
        #expect(p.klassen.count == 2 && p.klassen[1].id != "k!2")
        #expect(p.stundenplan.plaene[0].eintraege.map { e in p.klassen.firstIndex { $0.id == e.klasseId } } == [1, 0])
        #expect((bilanz.verworfenes + bilanz.hinweise).joined(separator: ", ")
                == "1 regelmäßig wiederkehrendes Vorhaben, 1 ersetzte Kennung")
    }

    @Test("B4: Zwei Pläne mit demselben Tag, ein unlesbares „gilt ab“ und mehr als zwölf Pläne, gelesen wie in der Web App")
    func plaeneWieDieWebApp() throws {
        func plan(_ ab: String, _ tag: Int) -> String {
            #"{"ab":"\#(ab)","eintraege":[{"klasseId":"k1","tag":\#(tag)}]}"#
        }
        let doppelt = try lesen(#","stundenplan":{"plaene":["# + [plan("2027-02-01", 2), plan("", 1), plan("2027-02-01", 3),
            plan("2027-13-01", 4)].joined(separator: ",") + "]}")
        #expect(kurz(doppelt.planung.stundenplan) == " / keine / :k1 1 ohne  ;2027-02-01:k1 2 ohne  ")
        #expect(doppelt.uebergangen == "Übergangen: 2 Stundenpläne.")

        // Ein „gilt ab“ als Zahl heißt nicht „von Anfang an“ (R-BU2-02).
        let zahl = try lesen(#","stundenplan":{"plaene":[{"ab":20270201,"eintraege":[{"klasseId":"k1","tag":2}]},"#
            + plan("", 1) + "]}")
        #expect(kurz(zahl.planung.stundenplan) == " / keine / :k1 1 ohne  ")
        #expect(zahl.uebergangen == "Übergangen: 1 Stundenplan.")

        let viele = try lesen(#","stundenplan":{"plaene":["#
            + (1...13).map { plan("2027-01-\($0 < 10 ? "0" : "")\($0)", 1) }.joined(separator: ",") + "]}")
        #expect(viele.planung.stundenplan.plaene.count == Stundenplan.maxPlaene)
        #expect(viele.uebergangen == "Übergangen: 1 Stundenplan.")
    }

    @Test("B4: Was über einer Grenze liegt, fällt weg, und die Meldung nennt es: 301 Einträge, 17 Stunden, 41 Zeichen im Raum")
    func grenzenWieDieWebApp() throws {
        // 301 freie Zeiten, dazu zwei Einträge ohne Uhrzeit: Die zählen an der Grenze nicht.
        let zeiten = (0...300).map { i in
            let minute = i % 60
            return #"{"klasseId":"k1","tag":\#(i / 60 % 5 + 1),"beginn":"0\#(i / 300):\#(minute < 10 ? "0" : "")\#(minute)","ende":"12:00"}"#
        }
        let ohne = [#"{"klasseId":"k2","tag":1}"#, #"{"klasseId":"k2","tag":2}"#]
        let viele = try lesen(#","stundenplan":{"plaene":[{"eintraege":["# + (zeiten + ohne).joined(separator: ",") + "]}]}")
        #expect(viele.planung.stundenplan.plaene[0].eintraege.count == Stundenplan.maxEintraege + 2)
        #expect(viele.planung.stundenplan.plaene[0].istVoll)
        #expect(viele.uebergangen == "Übergangen: 1 regelmäßig wiederkehrendes Vorhaben.")

        let stunde = #"{"beginn":"08:00","ende":"08:45"}"#
        let raum = String(repeating: "r", count: Stundenplan.maxRaum + 1)
        let lang = try lesen(#","stundenplan":{"stunden":["# + Array(repeating: stunde, count: 17).joined(separator: ",")
            + #"],"plaene":[{"eintraege":[{"klasseId":"k1","tag":1,"stunde":16,"raum":"\#(raum)"}]}]}"#)
        #expect(lang.planung.stundenplan.stunden.count == Stundenplan.maxStunden)
        #expect(lang.planung.stundenplan.plaene[0].eintraege[0].raum.count == Stundenplan.maxRaum)
        #expect(lang.uebergangen == "Übergangen: 1 Stunde des Zeitrasters, 1 gekürzter Text.")
    }

    @Test("B4: Ohne lesbaren Plan gelten die Unterrichtstage der Zeilen, mit einem gehen sie nach")
    func planVorTagen() throws {
        for roh in [#","stundenplan":"x""#, #","stundenplan":{}"#, #","stundenplan":{"plaene":[]}"#, #","stundenplan":null"#] {
            let (gelesen, uebergangen) = try lesen(roh)
            #expect(kurz(gelesen.stundenplan) == " / keine / :k1 1 ohne  ,k1 3 ohne  ", Comment(rawValue: roh))
            #expect(uebergangen == "")
        }
        let leer = try lesen(#","stundenplan":{"plaene":[{}]}"#)
        #expect(kurz(leer.planung.stundenplan) == " / keine / :")
        #expect(leer.planung.unterrichtstage(klasse: "k1").isEmpty)
        // Einträge, die keine Liste sind: Der Plan fällt weg, die Unterrichtstage bleiben (R-BU2-02).
        let keineListe = try lesen(#","stundenplan":{"plaene":[{"eintraege":"x"}]}"#)
        #expect(kurz(keineListe.planung.stundenplan) == " / keine / :k1 1 ohne  ,k1 3 ohne  ")
        #expect(keineListe.uebergangen == "Übergangen: 1 Stundenplan.")
    }

    @Test("B4: Die Wechselregel, gelesen wie in der Web App; was sich nicht lesen lässt, nennt die Meldung (R-BU2-01)")
    func wechselregelLesen() throws {
        // Die Regel „fortlaufend“ ohne lesbare Woche beginnt mit der Planung, jede unbekannte Regel heißt „keine“.
        let faelle: [(roh: String, erwartet: String, angaben: Int)] = [
            (#"{"regel":"fortlaufend","ersteAWoche":"x"}"#, "fortlaufend 2026-08-10", 1),
            (#"{"regel":"fortlaufend","ersteAWoche":"2026-08-19"}"#, "fortlaufend 2026-08-17", 0),
            (#"{"regel":"fortlaufend"}"#, "fortlaufend 2026-08-10", 0),
            (#"{"regel":"schulwoche"}"#, "schulwoche ungerade", 0),
            (#"{"regel":"kalenderwoche","aWoche":"Gerade"}"#, "kalenderwoche ungerade", 1),
            (#"{"regel":"mondphase"}"#, "keine", 1),
            (#"{"regel":3}"#, "keine", 1),
            (#""fortlaufend""#, "keine", 1),
            ("null", "keine", 0),
        ]
        for fall in faelle {
            let (gelesen, uebergangen) = try lesen(#","stundenplan":{"wechsel":"# + fall.roh + #","plaene":[{}]}"#)
            #expect(kurz(gelesen.stundenplan) == " / " + fall.erwartet + " / :", Comment(rawValue: fall.roh))
            #expect(uebergangen == (fall.angaben == 0 ? "" : "Übergangen: 1 Angabe zu A- und B-Wochen."), Comment(rawValue: fall.roh))
        }
    }

    // ── Der Plan eines Tages ──────────────────────────────────────────────

    @Test("Für einen Tag gilt der letzte Plan, dessen „gilt ab“ erreicht ist, auch mitten in der Woche")
    func planAmTag() throws {
        var p = try Self.planung()
        p.stundenplan.plaene = [
            Stundenplan.Plan(eintraege: [Eintrag(klasseId: "k1", tag: .montag, lage: .ohneUhrzeit),
                                         Eintrag(klasseId: "k1", tag: .freitag, lage: .ohneUhrzeit)]),
            Stundenplan.Plan(ab: Tag(iso: "2026-09-02"), eintraege: [Eintrag(klasseId: "k1", tag: .montag, lage: .ohneUhrzeit),
                                                                    Eintrag(klasseId: "k1", tag: .donnerstag, lage: .ohneUhrzeit)]),
        ]
        func tage(_ iso: String) throws -> Set<Wochentag> {
            p.unterrichtstage(klasse: "k1", inWocheVon: try #require(Tag(iso: iso)))
        }
        #expect(try tage("2026-08-24") == [.montag, .freitag])
        // Der Mittwoch, 02.09.2026, trennt: Montag nach dem ersten Plan, Donnerstag nach dem zweiten, Freitag entfällt.
        #expect(try tage("2026-08-31") == [.montag, .donnerstag])
        #expect(try tage("2026-09-07") == [.montag, .donnerstag])
        #expect(p.unterrichtstage(klasse: "k1") == [.montag, .donnerstag, .freitag])
        p.stundenplan.plaene.removeFirst()
        #expect(try tage("2026-08-24").isEmpty, "vor dem ersten Plan gilt keiner")
    }

    // ── B10: mehrere Pläne mit „gilt ab“ ──────────────────────────────────

    /// „K6a“ montags in der 1. Stunde (Raum 204) und „7b“ freitags ohne Uhrzeit, in einem Plan von Anfang an.
    private static func einPlan() throws -> Planung {
        var p = try planung()
        p.stundenplan.stunden = raster
        p.stundenplan.plaene = [Stundenplan.Plan(eintraege: [
            Eintrag(klasseId: "k1", tag: .montag, lage: .stunde(1), raum: "204"),
            Eintrag(klasseId: "k2", tag: .freitag, lage: .ohneUhrzeit)])]
        return p
    }

    @MainActor
    @Test("B10: Ein neuer Plan beginnt als Kopie des vorigen, gilt ab seinem Tag auch mitten in der Woche, am Vortag gilt der alte; ein Schritt")
    func neuerPlan() throws {
        let mittwoch = try #require(Tag(iso: "2027-02-03"))
        try amSpeicher(try Self.einPlan()) { s in
            let vorher = s.planung
            #expect(s.planAnlegen(ab: mittwoch))
            let plaene = try #require(s.planung?.stundenplan.plaene)
            #expect(plaene.map(\.ab) == [nil, mittwoch])
            #expect(plaene[1].eintraege == plaene[0].eintraege, "eine Kopie samt Räumen")
            #expect(s.widerrufenTitel.contains(Schrittname.planAnlegen))

            // Im neuen Plan rückt die K6a vom Montag auf den Donnerstag. Der alte bleibt, wie er war.
            let montags = try #require(plaene[1].eintraege.first)
            s.unterrichtsstundeVerschieben(montags, nach: .donnerstag, stunde: 1, plan: 1)
            #expect(s.planung?.stundenplan.plaene[0] == plaene[0])
            let p = try #require(s.planung)
            func plan(_ tag: Tag) -> Int { p.stundenplan.stelle(am: tag) }
            #expect(plan(mittwoch.plus(tage: -1)) == 0 && plan(mittwoch) == 1 && plan(mittwoch.plus(tage: 200)) == 1)
            #expect(p.unterrichtstage(klasse: "k1", inWocheVon: mittwoch.plus(tage: -7)) == [.montag])
            #expect(p.unterrichtstage(klasse: "k1", inWocheVon: mittwoch) == [.montag, .donnerstag], "Montag noch alt, Donnerstag neu")
            #expect(p.unterrichtstage(klasse: "k1", inWocheVon: mittwoch.plus(tage: 7)) == [.donnerstag])
            #expect(p.unterrichtstage(klasse: "k1") == [.montag, .donnerstag], "ältere Versionen sehen die Tage aller Pläne")
            s.widerrufen()
            s.widerrufen()
            #expect(s.planung == vorher, "Anlegen ist ein Schritt")
        }
    }

    @MainActor
    @Test("B10: Zwischen zwei Plänen beginnt ein dritter als Kopie dessen, der dort gilt; die Folge richtet sich nach „gilt ab“")
    func planDazwischen() throws {
        let (nov, feb, apr) = (try #require(Tag(iso: "2026-11-02")), try #require(Tag(iso: "2027-02-01")), try #require(Tag(iso: "2027-04-12")))
        try amSpeicher(try Self.einPlan()) { s in
            #expect(s.planAnlegen(ab: feb))
            s.unterrichtsstundeEintragen(klasse: "k3", tag: .dienstag, lage: .stunde(2), plan: 1)
            #expect(s.planAnlegen(ab: apr) && s.planAnlegen(ab: nov))
            let plaene = try #require(s.planung?.stundenplan.plaene)
            #expect(plaene.map(\.ab) == [nil, nov, feb, apr])
            #expect(plaene.map { $0.eintraege.contains { $0.klasseId == "k3" } } == [false, false, true, true])
            // In der Datei und zurück.
            let gelesen = try Planungsdatei.lesen(try Planungsdatei.schreiben(try #require(s.planung)))
            #expect(gelesen.stundenplan.plaene == plaene)
        }
    }

    @MainActor
    @Test("B10: Nach dem Löschen gilt der vorige Plan weiter; fällt der erste weg, gilt der nächste von Anfang an; der letzte bleibt")
    func planLoeschen() throws {
        let (nov, feb) = (try #require(Tag(iso: "2026-11-02")), try #require(Tag(iso: "2027-02-01")))
        try amSpeicher(try Self.einPlan()) { s in
            s.planAnlegen(ab: nov)
            s.planAnlegen(ab: feb)
            s.unterrichtsstundeEintragen(klasse: "k3", tag: .dienstag, lage: .stunde(2), plan: 1)
            let drei = try #require(s.planung?.stundenplan)
            s.planLoeschen(1)
            #expect(s.planung?.stundenplan.plaene == [drei.plaene[0], drei.plaene[2]] && s.planung?.stundenplan.stelle(am: nov) == 0)
            #expect(s.widerrufenTitel.contains(Schrittname.planLoeschen))
            s.widerrufen()
            #expect(s.planung?.stundenplan == drei)
            s.planLoeschen(0)
            #expect(s.planung?.stundenplan.plaene.map(\.ab) == [nil, feb], "kein Tag am Anfang ohne Plan")
            #expect(s.planung?.stundenplan.plaene[0].eintraege == drei.plaene[1].eintraege)
            s.planLoeschen(1)
            let einer = s.planung
            s.planLoeschen(0)
            #expect(s.planung == einer && einer?.stundenplan.plaene.count == 1)
        }
    }

    @MainActor
    @Test("B10: Kein zweiter Plan am selben Tag, keiner außerhalb des Zeitraums und keiner über zwölf; der Vorschlag ist ein freier Montag")
    func planhindernisse() throws {
        try amSpeicher(try Self.einPlan()) { s in
            let start = try #require(s.planung?.start)
            @MainActor func hindernis(_ tag: Tag) -> Stundenplan.Planhindernis? { s.planung?.planhindernis(ab: tag) }
            #expect(hindernis(start) == .vergeben, "der erste Plan gilt ab dem Beginn der Planung")
            #expect(hindernis(start.plus(tage: -1)) == .ausserhalb && hindernis(start.plus(tage: 40 * 7)) == .ausserhalb)
            #expect(hindernis(start.plus(tage: 1)) == nil && hindernis(start.plus(tage: 40 * 7 - 1)) == nil)
            for tag in [start, start.plus(tage: -1)] { #expect(!s.planAnlegen(ab: tag)) }

            // Der Vorschlag: der Montag nach heute, nach dem jüngsten Plan und nach dem Beginn der Planung, höchstens der letzte.
            @MainActor func vorschlag(_ iso: String) throws -> String? { s.planung?.planvorschlag(heute: try #require(Tag(iso: iso))).iso }
            #expect(try vorschlag("2026-07-01") == "2026-08-17")
            #expect(try vorschlag("2026-12-23") == "2026-12-28")
            #expect(try vorschlag("2028-01-01") == "2027-05-10")
            #expect(s.planAnlegen(ab: start.plus(tage: 25 * 7)))
            #expect(try vorschlag("2026-12-23") == start.plus(tage: 26 * 7).iso)

            for n in 2..<Stundenplan.maxPlaene { #expect(s.planAnlegen(ab: start.plus(tage: n))) }
            let voll = s.planung
            #expect(voll?.stundenplan.plaene.count == 12 && !s.planAnlegen(ab: start.plus(tage: 100)) && s.planung == voll)
            s.neuenPlanOeffnen()
            #expect(s.neuerPlan == nil)
            #expect(s.meldungen.last?.text == "Mehr als 12 Pläne sind nicht vorgesehen.")
        }
    }

    // ── B11: Übernahme in eine neue Planung ───────────────────────────────

    @Test("B11: Eine neue Planung übernimmt Zeitraster und Wechselregel, Einträge, Pläne und Tage nicht, auch ohne übernommene Zeile")
    func neuePlanungUebernimmtZeiten() throws {
        let start = try #require(Tag(iso: "2027-08-09")), schulbeginn = try #require(Tag(iso: "2027-08-18"))
        let alt = try Self.voll()
        let wunsch = Planung.Uebernahmewunsch(klasse: alt.klassen[0], mitVorhaben: true)
        for (regel, erwartet) in [(alt.stundenplan.wechsel, Stundenplan.Wechsel.fortlaufend(ersteAWoche: schulbeginn.montagDerWoche)),
                                  (.kalenderwoche(aUngerade: false), .kalenderwoche(aUngerade: false)),
                                  (.schulwoche(aUngerade: true), .schulwoche(aUngerade: true)), (.keiner, .keiner)] {
            var alte = alt
            alte.stundenplan.wechsel = regel
            for wuensche in [[], [wunsch]] {
                let (neue, _) = Planung.mitUebernahme(titel: "2027/28", start: start, wochen: 40, basis: "", klassen: [], fachfarben: [:],
                                                      ersterSchultag: schulbeginn, von: alte, uebernahme: wuensche)
                #expect(neue.klassen.count == wuensche.count)
                #expect(neue.stundenplan.stunden == alte.stundenplan.stunden, "\(wuensche.count) Zeilen")
                #expect(neue.stundenplan.wechsel == erwartet, "\(wuensche.count) Zeilen")
                #expect(neue.stundenplan.plaene == [Stundenplan.Plan()], "\(wuensche.count) Zeilen")
            }
        }
        // Ohne bisherige Planung bleibt der Stundenplan leer.
        let (erste, _) = Planung.mitUebernahme(titel: "Erste", start: start, wochen: 40, basis: "", klassen: [], fachfarben: [:],
                                               von: nil, uebernahme: [])
        #expect(erste.stundenplan == Stundenplan())
    }

    // ── B9: A- und B-Wochen ───────────────────────────────────────────────

    /// Montag steht für A, Dienstag für B, Freitag für jede Woche. Je Woche ein Zeichen: „a“, „b“, „.“ keine von beiden, „x“ beide.
    /// Dieselbe Form und dieselben Fälle wie `WOCHENFOLGE` in `leser_pruefen.py`.
    private func wochenfolge(_ p: Planung) -> String {
        p.wochenListe.map { woche in
            let tage = p.unterrichtstage(klasse: "k1", inWocheVon: woche.montag)
            guard tage.contains(.freitag) else { return "?" }
            return switch (tage.contains(.montag), tage.contains(.dienstag)) {
            case (true, true): "x"
            case (true, false): "a"
            case (false, true): "b"
            case (false, false): "."
            }
        }.joined()
    }

    @Test("B9: Alle drei Regeln für A- und B-Wochen über KW 53 zu KW 1, über Ferien mit gerader und ungerader Länge und vor Schulbeginn, wie in der Web App")
    func wechselregeln() throws {
        // Ab KW 33: Woche 1 liegt vor Schulbeginn, Herbst zwei volle Wochen, Weihnachten drei, dazu ein freier Freitag.
        let rahmen = #","ersterSchultag":"2026-08-18","ferien":[{"id":"f1","name":"Herbst","von":"2026-10-05","bis":"2026-10-16"},"#
            + #"{"id":"f2","name":"Weihnachten","von":"2026-12-21","bis":"2027-01-08"},{"id":"f3","name":"Brückentag","von":"2027-05-07","bis":"2027-05-07"}]"#
        let plan = #""plaene":[{"eintraege":[{"klasseId":"k1","tag":1,"woche":"a"},{"klasseId":"k1","tag":2,"woche":"b"},{"klasseId":"k1","tag":5}]}]"#
        let faelle: [(wechsel: String, folge: String)] = [
            // Jede zweite Woche, auch über KW 53 und die Ferien hinweg, vor der ersten A-Woche rückwärts gezählt.
            (#"{"regel":"fortlaufend","ersteAWoche":"2026-08-17"}"#, "babababababababababababababababababababa"),
            (#"{"regel":"fortlaufend","ersteAWoche":"2027-01-04"}"#, "babababababababababababababababababababa"),
            (#"{"regel":"fortlaufend","ersteAWoche":"2026-08-10"}"#, "abababababababababababababababababababab"),
            // KW 53 und KW 1 sind beide ungerade.
            (#"{"regel":"kalenderwoche","aWoche":"ungerade"}"#, "ababababababababababaabababababababababa"),
            (#"{"regel":"kalenderwoche","aWoche":"gerade"}"#, "bababababababababababbababababababababab"),
            // Volle Ferienwochen und die Woche vor Schulbeginn haben keine Nummer, also weder A noch B.
            (#"{"regel":"schulwoche","aWoche":"ungerade"}"#, ".abababa..babababab...ababababababababab"),
            (#"{"regel":"schulwoche","aWoche":"gerade"}"#, ".bababab..ababababa...bababababababababa"),
            // Ohne Regel gilt jeder Eintrag in jeder Woche.
            ("null", "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"),
        ]
        for fall in faelle {
            let (gelesen, uebergangen) = try lesen(rahmen + #","stundenplan":{"wechsel":"# + fall.wechsel + "," + plan + "}")
            #expect(wochenfolge(gelesen) == fall.folge, Comment(rawValue: fall.wechsel))
            #expect(uebergangen.isEmpty)
        }
    }

    @MainActor
    @Test("B6: In einer B-Woche schlägt „Als Termin führen …“ den Tag der B-Woche vor, in einer A-Woche den der A-Woche")
    func terminvorschlagNachWochenart() throws {
        var p = try Self.planung()
        p.stundenplan.plaene = [Stundenplan.Plan(eintraege: [
            Eintrag(klasseId: "k1", tag: .dienstag, lage: .ohneUhrzeit, woche: .a),
            Eintrag(klasseId: "k1", tag: .donnerstag, lage: .ohneUhrzeit, woche: .b)])]
        p.stundenplan.wechsel = .fortlaufend(ersteAWoche: p.start)
        p.eintraege = [0, 1].map { Vorhaben(id: "e-\($0)", klasseId: "k1", woche: $0, titel: "Zellen", text: "",
                                            erledigt: false, materialien: [], links: []) }
        try amSpeicher(p) { s in
            for (id, erwartet) in [("e-0", "2026-08-11"), ("e-1", "2026-08-20")] {
                s.vorhabenOeffnen(id: id, alsTermin: true)
                #expect(s.vorhabenDialog?.datum?.iso == erwartet, Comment(rawValue: id))
                s.vorhabenDialog = nil
            }
        }
    }

    @MainActor
    @Test("B9: Die Wahl der Regel gilt sofort als ein Schritt, mit einer brauchbaren Vorbelegung; dieselbe Wahl noch einmal ist keiner")
    func wechselregelWaehlen() throws {
        var p = try Self.planung()
        p.ersterSchultag = Tag(iso: "2026-08-19")
        let schulbeginn = try #require(Tag(iso: "2026-08-17"))
        try amSpeicher(p) { s in
            let vorher = s.planung
            s.wechselregelWaehlen(.fortlaufend)
            #expect(s.planung?.stundenplan.wechsel == .fortlaufend(ersteAWoche: schulbeginn), "ab der Woche des ersten Schultags")
            var ohne = try #require(s.planung)
            ohne.ersterSchultag = nil
            #expect(ohne.ersteAWocheVorbelegt == ohne.start.montagDerWoche && ohne.start.montagDerWoche != schulbeginn, "ohne ihn ab der ersten Woche")
            #expect(s.widerrufenTitel.contains(Schrittname.wechselAendern))
            s.wechselregelWaehlen(.fortlaufend)
            s.widerrufen()
            #expect(s.planung == vorher, "ein Schritt, und die zweite gleiche Wahl war keiner")

            s.wechselregelWaehlen(.kalenderwoche)
            #expect(s.planung?.stundenplan.wechsel == .kalenderwoche(aUngerade: true))
            s.aWocheWaehlen(ungerade: false)
            s.wechselregelWaehlen(.schulwoche)
            #expect(s.planung?.stundenplan.wechsel == .schulwoche(aUngerade: false), "„gerade“ bleibt beim Wechsel der Zählweise")
            s.wechselregelWaehlen(.keine)
            #expect(s.planung?.stundenplan.wechsel == .keiner)

            // Eine erste A-Woche ist immer eine Woche: Jeder Tag darin meint ihren Montag. Ohne die Regel ändert sie nichts.
            s.ersteAWocheSetzen(try #require(Tag(iso: "2026-09-02")))
            #expect(s.planung?.stundenplan.wechsel == .keiner)
            s.wechselregelWaehlen(.fortlaufend)
            s.ersteAWocheSetzen(try #require(Tag(iso: "2026-09-02")))
            #expect(s.planung?.stundenplan.wechsel == .fortlaufend(ersteAWoche: try #require(Tag(iso: "2026-08-31"))))
        }
    }

    @Test("Eine Uhrzeit: aus der Datei nur „hh:mm“, aus einem Feld auch „7:45“ und „7.45“")
    func uhrzeiten() {
        #expect(Uhrzeit(datei: "07:45")?.minuten == 465)
        #expect(Uhrzeit(datei: "23:59")?.text == "23:59")
        for roh in ["7:45", "07.45", " 07:45", "07:45\n", "24:00", "12:60", "", "x", "0745", "٠٧:٤٥"] {
            #expect(Uhrzeit(datei: roh) == nil, Comment(rawValue: roh))
        }
        #expect(Uhrzeit(eingabe: "7:45")?.text == "07:45")
        #expect(Uhrzeit(eingabe: " 7.45 ")?.text == "07:45")
        for roh in ["", " ", "7", "25:99", "abc"] { #expect(Uhrzeit(eingabe: roh) == nil, Comment(rawValue: roh)) }
    }

    // ── B7, B8: am Speicher ───────────────────────────────────────────────

    /// Ein Speicher in einem eigenen Ordner, unter angehaltener Uhr: Sonst trüge der Stand nach ⌘Z eine andere Änderungszeit.
    @MainActor
    private func amSpeicher(_ p: @autoclosure () throws -> Planung, _ tun: @MainActor (Planungsspeicher) throws -> Void) throws {
        try Pruefuhr.angehalten {
            let ordner = URL.temporaryDirectory
                .appending(component: "stundenplan-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: ordner) }
            let s = Planungsspeicher(ablage: Ablage(ordner: ordner))
            // Erst hier: Vorher liefe die Uhr noch. Auch eine vorher gebaute Planung trägt so den Stempel der angehaltenen Uhr.
            var planung = try p()
            planung.geaendert = Zeitrechnung.jetztAlsZeitstempel()
            s.planung = planung
            try tun(s)
        }
    }

    @MainActor
    @Test("B8: Eine entfernte Stunde wird zur freien Zeit, ihr Unterricht bleibt; ⌘Z bringt sie zurück")
    func stundeEntfernen() throws {
        try amSpeicher(try Self.voll()) { s in
            let vorher = try #require(s.planung)
            s.letzteRasterstundeEntfernen()
            let plan = try #require(s.planung?.stundenplan)
            #expect(plan.stunden.count == 2)
            let zeit = Stundenplan.Lage.zeit(beginn: Self.uhr("09:40"), ende: Self.uhr("10:25"))
            #expect(plan.plaene[0].eintraege.count == vorher.stundenplan.plaene[0].eintraege.count, "kein Eintrag geht verloren")
            #expect(plan.plaene[0].eintraege[2] == Eintrag(klasseId: "k2", tag: .dienstag, lage: zeit, woche: .a, raum: "112"))
            #expect(plan.plaene[0].eintraege[3] == Eintrag(klasseId: "k3", tag: .dienstag, lage: zeit, woche: .b))
            s.widerrufen()
            #expect(s.planung == vorher)

            // Bis zur ersten: In beiden Plänen stehen danach nur noch freie Zeiten.
            for _ in 0..<4 { s.letzteRasterstundeEntfernen() }
            #expect(s.planung?.stundenplan.stunden.isEmpty == true)
            #expect(s.planung?.stundenplan.plaene.map(\.eintraege.count) == [6, 1])
            let raster = s.planung?.stundenplan.plaene.flatMap(\.eintraege).filter { if case .stunde = $0.lage { true } else { false } }
            #expect(raster?.isEmpty == true)
        }
    }

    @MainActor
    @Test("B8: Eine entfernte Zeile nimmt ihre Einträge im Stundenplan mit; ⌘Z bringt beides zurück")
    func zeileEntfernen() throws {
        try amSpeicher(try Self.voll()) { s in
            let vorher = try #require(s.planung)
            s.offenerDialog = .klassen  // Aus dem Blatt, an dem die Frage hängt (E418).
            s.klasseEntfernen(try #require(vorher.klasse("k2")))
            s.rueckfrageBeantworten(true)
            s.offenerDialog = nil  // Das Blatt ist zu; ⌘Z gilt der Planung.
            #expect(s.planung?.klasse("k2") == nil)
            #expect(s.planung?.stundenplan.plaene.map { $0.eintraege.map(\.klasseId) } == [["k1", "k1", "k3"], ["k1"]])
            s.widerrufen()
            #expect(s.planung == vorher)
        }
    }

    @MainActor
    @Test("E2301: Ein neuer Eintrag hat nie einen Raum, auch wenn dieselbe Klasse schon einen trägt")
    func raumImmerVonHand() throws {
        var p = try Self.planung()
        p.stundenplan.stunden = Self.raster
        try amSpeicher(p) { s in
            let erste = try #require(s.unterrichtsstundeEintragen(klasse: "k1", tag: .montag, lage: .stunde(1)))
            var mitRaum = erste
            mitRaum.raum = "  204 "
            #expect(s.unterrichtsstundeAendern(erste, zu: mitRaum))
            #expect(s.planung?.stundenplan.plaene[0].eintraege[0].raum == "204", "zugeschnitten wie jeder Text")
            for (klasse, tag, lage) in [("k1", Wochentag.dienstag, Stundenplan.Lage.stunde(2)), ("k1", .montag, .stunde(2)),
                                        ("k2", .montag, .stunde(1)), ("k1", .freitag, .ohneUhrzeit)] {
                let neu = try #require(s.unterrichtsstundeEintragen(klasse: klasse, tag: tag, lage: lage))
                #expect(neu.raum == "", Comment(rawValue: "\(klasse) \(tag) \(lage)"))
            }
            #expect(s.planung?.stundenplan.plaene[0].eintraege.map(\.raum) == ["204", "", "", "", ""], "der erste behält seinen Raum")
            // Noch einmal an derselben Stelle: nichts geschieht.
            let stand = s.planung
            #expect(s.unterrichtsstundeEintragen(klasse: "k1", tag: .dienstag, lage: .stunde(2)) == nil)
            #expect(s.planung == stand)
        }
    }

    @MainActor
    @Test("Ein Raum mit mehr als 40 Zeichen wird gekürzt und gemeldet, einer mit 40 nicht (R-G109-M04)")
    func raumGekuerzt() throws {
        var p = try Self.planung()
        p.stundenplan.stunden = Self.raster
        try amSpeicher(p) { s in
            let erste = try #require(s.unterrichtsstundeEintragen(klasse: "k1", tag: .montag, lage: .stunde(1)))
            let meldung = "Der Raum war länger als 40 Zeichen und wurde gekürzt."
            var genau = erste
            genau.raum = String(repeating: "r", count: 40)
            #expect(s.unterrichtsstundeAendern(erste, zu: genau))
            #expect(!s.meldungen.contains { $0.text == meldung })
            var lang = genau
            lang.raum = String(repeating: "s", count: 41)
            #expect(s.unterrichtsstundeAendern(genau, zu: lang))
            #expect(s.planung?.stundenplan.plaene[0].eintraege[0].raum == String(repeating: "s", count: 40))
            #expect(s.meldungen.contains { $0.text == meldung }, "\(s.meldungen.map(\.text))")
        }
    }

    @MainActor
    @Test("Eine Stunde, die das Raster nicht hat, lässt sich weder eintragen noch durch eine Änderung setzen (R-BU2-03)")
    func nurStundenDesRasters() throws {
        var p = try Self.planung()
        p.stundenplan.stunden = Self.raster
        try amSpeicher(p) { s in
            let erste = try #require(s.unterrichtsstundeEintragen(klasse: "k1", tag: .montag, lage: .stunde(1)))
            let stand = s.planung
            for nummer in [0, Self.raster.count + 1] {
                #expect(s.unterrichtsstundeEintragen(klasse: "k1", tag: .dienstag, lage: .stunde(nummer)) == nil)
                var neu = erste
                neu.lage = .stunde(nummer)
                #expect(!s.unterrichtsstundeAendern(erste, zu: neu))
            }
            #expect(s.planung == stand)
        }
    }

    @MainActor
    @Test("„Als Termin führen …“ schlägt den ersten Unterrichtstag der Woche des Vorhabens vor, nicht den eines späteren Plans")
    func terminvorschlagJeWoche() throws {
        var p = try Self.planung()
        let ab = try #require(Tag(iso: "2026-08-17"))
        p.stundenplan.plaene = [Stundenplan.Plan(eintraege: [Eintrag(klasseId: "k1", tag: .donnerstag, lage: .ohneUhrzeit)]),
                                Stundenplan.Plan(ab: ab, eintraege: [Eintrag(klasseId: "k1", tag: .dienstag, lage: .ohneUhrzeit)])]
        p.eintraege = [0, 1].map { Vorhaben(id: "e-\($0)", klasseId: "k1", woche: $0, titel: "Zellen", text: "",
                                            erledigt: false, materialien: [], links: []) }
        try amSpeicher(p) { s in
            for (id, erwartet) in [("e-0", "2026-08-13"), ("e-1", "2026-08-18")] {
                s.vorhabenOeffnen(id: id, alsTermin: true)
                #expect(s.vorhabenDialog?.datum?.iso == erwartet, Comment(rawValue: id))
                s.vorhabenDialog = nil
            }
        }
    }

    @MainActor
    @Test("Eine Stunde an einem Tag, der bisher ohne Uhrzeit im Plan stand, tritt an dessen Stelle")
    func ohneUhrzeitErsetzt() throws {
        var p = try Self.planung()
        p.stundenplan = .ausTagen([("k1", [.montag, .mittwoch])])
        p.stundenplan.stunden = Self.raster
        try amSpeicher(p) { s in
            s.unterrichtsstundeEintragen(klasse: "k1", tag: .montag, lage: .stunde(1))
            #expect(s.planung?.stundenplan.plaene[0].eintraege.map(\.lage) == [.ohneUhrzeit, .stunde(1)])
            #expect(s.planung?.unterrichtstage(klasse: "k1") == [.montag, .mittwoch])
            s.widerrufen()
            #expect(s.planung?.stundenplan == p.stundenplan, "ein Schritt")
        }
    }

    @MainActor
    @Test("Ein Eintrag ohne Uhrzeit, der einen Raum trägt, bleibt neben einer neuen Stunde am selben Tag stehen (R-BU3-04)")
    func ohneUhrzeitMitRaumBleibt() throws {
        var p = try Self.planung()
        p.stundenplan.stunden = Self.raster
        p.stundenplan.plaene = [Stundenplan.Plan(eintraege: [
            Eintrag(klasseId: "k1", tag: .dienstag, lage: .ohneUhrzeit, raum: "Halle 2"),
            Eintrag(klasseId: "k1", tag: .mittwoch, lage: .ohneUhrzeit)])]
        try amSpeicher(p) { s in
            s.unterrichtsstundeEintragen(klasse: "k1", tag: .dienstag, lage: .stunde(2))
            s.unterrichtsstundeEintragen(klasse: "k1", tag: .mittwoch, lage: .stunde(1))
            let eintraege = s.planung?.stundenplan.plaene[0].eintraege ?? []
            #expect(eintraege.map(\.tag) == [.dienstag, .dienstag, .mittwoch])
            #expect(eintraege.map(\.lage) == [.ohneUhrzeit, .stunde(2), .stunde(1)])
            #expect(eintraege.first?.raum == "Halle 2")
        }
    }

    @MainActor
    @Test("B7: An der Grenze lässt sich nichts hinzufügen, Vorhandenes bleibt und lässt sich ändern")
    func grenzenAmSpeicher() throws {
        var p = try Self.planung()
        p.stundenplan.plaene[0].eintraege = (0..<Stundenplan.maxEintraege).map { i in
            Eintrag(klasseId: "k1", tag: .montag, lage: .zeit(beginn: Uhrzeit(minuten: i), ende: Uhrzeit(minuten: i + 45)))
        }
        for _ in 0..<Stundenplan.maxStunden { p.stundenplan.stunden.append(p.stundenplan.naechsteStunde) }
        try amSpeicher(p) { s in
            let voll = s.planung
            #expect(s.unterrichtsstundeEintragen(klasse: "k1", tag: .dienstag, lage: .stunde(1)) == nil)
            #expect(s.meldungen.last?.text == "Mehr als 300 regelmäßig wiederkehrende Vorhaben je Plan sind nicht vorgesehen.")
            s.rasterstundeHinzufuegen()
            #expect(s.meldungen.last?.text == "Mehr als 16 Stunden sind nicht vorgesehen.")
            #expect(s.planung == voll)

            let erster = try #require(voll?.stundenplan.plaene[0].eintraege.first)
            var neu = erster
            neu.raum = "12"
            #expect(s.unterrichtsstundeAendern(erster, zu: neu), "ändern geht auch am vollen Plan")
            // Ohne Uhrzeit zählt nicht: Der Tag lässt sich noch eintragen.
            #expect(s.unterrichtsstundeEintragen(klasse: "k2", tag: .freitag, lage: .ohneUhrzeit) != nil)
            // An einen Platz, an dem die Klasse schon steht, geht es nicht.
            var belegt = neu
            belegt.lage = .zeit(beginn: Uhrzeit(minuten: 5), ende: Uhrzeit(minuten: 50))
            #expect(!s.unterrichtsstundeAendern(neu, zu: belegt))
            #expect(s.meldungen.last?.text == "Dieses regelmäßig wiederkehrende Vorhaben steht schon im Stundenplan.")
        }
    }

    @MainActor
    @Test("Neue Stunden schließen an die letzte an und bleiben im Tag")
    func naechsteStunde() throws {
        try amSpeicher(try Self.planung()) { s in
            s.rasterstundeHinzufuegen()
            s.stundenzeitSetzen(1, beginn: Self.uhr("07:45"), ende: Self.uhr("08:30"))
            s.rasterstundeHinzufuegen()
            #expect(s.planung?.stundenplan.stunden.map { $0.beginn.text + "-" + $0.ende.text } == ["07:45-08:30", "08:30-09:15"])
            s.stundenzeitSetzen(2, beginn: Self.uhr("23:00"), ende: Self.uhr("23:45"))
            s.rasterstundeHinzufuegen()
            #expect(s.planung?.stundenplan.stunden.last?.ende.text == "23:59")
            s.stundenzeitSetzen(9, beginn: Self.uhr("10:00"))
            #expect(s.verlauf.naechsterName == Schrittname.stundeHinzufuegen, "eine Stunde, die es nicht gibt, ist kein Schritt")
        }
    }
}
