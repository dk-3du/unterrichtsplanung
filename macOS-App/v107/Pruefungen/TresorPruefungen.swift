// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import Foundation
import LocalAuthentication
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

/// Der Umschlag ohne Enklave: Behälter erkennen, wickeln, entwickeln,
/// versiegeln, öffnen — mit festem Datenschlüssel und fester Passphrase, damit
/// kein Prüflauf je in einen Touch-ID-Dialog läuft.
@Suite("Tresor")
struct TresorPruefungen {

    /// Die Mindestzahl an Runden, damit die Prüfungen schnell bleiben.
    private let runden = Tresor.rundenMindestens
    private let wort = "Ein Satz, den man behält"

    private func planung() throws -> Data {
        var p = Planung.leer(titel: "Tresorprobe", start: try #require(Tag(iso: "2026-08-10")),
                             wochen: 4, basis: "", klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                             fachfarben: [:])
        p.eintraege = [Vorhaben(id: "e-1", klasseId: p.klassen[0].id, woche: 1,
                                titel: "Bits und Bytes", text: "Schülername steht hier nicht",
                                erledigt: false, materialien: [], links: [],
                                kommentar: "lief gut")]
        return try Planungsdatei.schreiben(p)
    }

    private func tresor() throws -> Tresor {
        let t = Tresor.neu()
        try t.passphraseSetzen(wort, runden: runden)
        return t
    }

    @Test("Klartext bleibt erkennbar, ein Behälter ebenso")
    func erkennen() throws {
        let klartext = try planung()
        #expect(!Tresor.istBehaelter(klartext))
        let t = try tresor()
        let behaelter = try t.versiegeln(klartext, inhalt: .planung, ziel: .ablage)
        #expect(Tresor.istBehaelter(behaelter))
        // `typ` steht vorne — `head -c 40` zeigt es.
        #expect(String(decoding: behaelter.prefix(40), as: UTF8.self)
                    .hasPrefix("{\"typ\":\"unterrichtsplanung-tresor\""))
        // Ein anders geordneter Kopf (die Ansicht schreibt ihn) wird ebenso erkannt.
        let umgeordnet = Data("{\"version\":1,\"typ\":\"unterrichtsplanung-tresor\"}".utf8)
        #expect(Tresor.istBehaelter(umgeordnet))
        #expect(!Tresor.istBehaelter(Data("{\"typ\":\"unterrichtsplanung\"}".utf8)))
        #expect(!Tresor.istBehaelter(Data("kein JSON".utf8)))
        // Die Regel der Ansicht (E107): Marke und Leerraum davor ändern nichts,
        // eine Ausweichschreibung im Typnamen auch nicht — deuten, dann `typ`.
        #expect(Tresor.istBehaelter(Data([0xEF, 0xBB, 0xBF]) + behaelter))
        #expect(Tresor.istBehaelter(Data(String(repeating: " ", count: 200).utf8) + behaelter))
        #expect(Tresor.istBehaelter(Data("{\"typ\":\"\\u0075nterrichtsplanung-tresor\"}".utf8)))
        // Und drei Antworten, nicht zwei: Was sich nicht deuten lässt, ist kein Klartext (E108).
        #expect(Tresor.deuten(behaelter) == .behaelter)
        #expect(Tresor.deuten(klartext) == .klartext)
        #expect(Tresor.deuten(Data()) == .klartext && Tresor.deuten(Data("\n\n".utf8)) == .klartext)
        #expect(Tresor.deuten(Data("[1,2]".utf8)) == .klartext, "deutbar, aber kein Behälter")
        #expect(Tresor.deuten(Data("kein JSON".utf8)) == .undeutbar)
        #expect(Tresor.deuten(behaelter.dropLast(3)) == .undeutbar, "abgeschnitten")
    }

    @Test("Versiegelt und geöffnet ergibt dieselben Bytes — nichts Lesbares dazwischen")
    func rundlauf() throws {
        let klartext = try planung()
        let t = try tresor()
        let behaelter = try t.versiegeln(klartext, inhalt: .planung, ziel: .ablage)
        #expect(try t.oeffnen(behaelter) == klartext)
        let text = String(decoding: behaelter, as: UTF8.self)
        #expect(!text.contains("Bits und Bytes"))
        #expect(!text.contains("lief gut"))
        #expect(!text.contains("Tresorprobe"))
        let kopf = try Tresor.kopfLesen(behaelter)
        #expect(kopf.inhalt == "planung")
        #expect(kopf.kennung == t.kennung)
        #expect(kopf.wicklungen.map(\.art) == [Wicklung.passphrase])
    }

    @Test("Die Passphrase-Wicklung geht auf — die falsche nicht, und die Daten bleiben zu")
    func passphrase() throws {
        let klartext = try planung()
        let t = try tresor()
        let behaelter = try t.versiegeln(klartext, inhalt: .planung, ziel: .kopie)
        let kopf = try Tresor.kopfLesen(behaelter)

        let offen = try Tresor.oeffnen(kopf: kopf, passphrase: wort)
        #expect(offen.kennung == t.kennung)
        #expect(try offen.oeffnen(kopf: kopf) == klartext)

        #expect(throws: Tresorfehler.self) {
            try Tresor.oeffnen(kopf: kopf, passphrase: "Ein Satz, den man vergisst")
        }
        do {
            _ = try Tresor.oeffnen(kopf: kopf, passphrase: "Ein Satz, den man vergisst")
        } catch let fehler as Tresorfehler {
            #expect(fehler.art == .falscherSchluessel, "falsch, nicht beschädigt")
        }
    }

    @Test("Zerlegtes und zusammengesetztes ä sind dieselbe Passphrase")
    func normalisierung() throws {
        let zusammengesetzt = "Käse und Brötchen 2026"          // U+00E4, U+00F6
        let zerlegt = "Ka\u{0308}se und Bro\u{0308}tchen 2026"  // a + U+0308
        // Swift vergleicht Zeichenketten kanonisch — die Bytes müssen verschieden sein.
        #expect(Array(zusammengesetzt.utf8) != Array(zerlegt.utf8),
                "die Prüfung braucht zwei verschiedene Kodierungen")
        let t = Tresor.neu()
        try t.passphraseSetzen(zusammengesetzt, runden: runden)
        let kopf = try Tresor.kopfLesen(try t.versiegeln(try planung(), inhalt: .planung, ziel: .kopie))
        #expect(try Tresor.oeffnen(kopf: kopf, passphrase: zerlegt).kennung == t.kennung)
    }

    @Test("Zu kurze Passphrasen werden abgewiesen")
    func mindestlaenge() {
        let t = Tresor.neu()
        #expect(throws: Tresorfehler.self) { try t.passphraseSetzen("elf zeichen", runden: 100_000) }
        #expect(!t.hat(Wicklung.passphrase))
    }

    @Test("Der Wiederherstellungsschlüssel öffnet — auch klein geschrieben, ohne Striche, mit 0 statt O")
    func wiederherstellung() throws {
        let t = try tresor()
        let blatt = try t.wiederherstellungAnlegen()
        #expect(blatt.count == 39, "8 Gruppen zu 4 Zeichen mit 7 Strichen: \(blatt)")
        #expect(blatt.split(separator: "-").count == 8)
        #expect(!blatt.contains("0") && !blatt.contains("1"))
        let kopf = try Tresor.kopfLesen(try t.versiegeln(try planung(), inhalt: .planung, ziel: .export))
        #expect(kopf.wicklungen.map(\.art).sorted() == [Wicklung.passphrase, Wicklung.wiederherstellung])

        #expect(try Tresor.oeffnen(kopf: kopf, wiederherstellung: blatt).kennung == t.kennung)
        let nachlaessig = " " + blatt.lowercased().replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "o", with: "0") + "\n"
        #expect(try Tresor.oeffnen(kopf: kopf, wiederherstellung: nachlaessig).kennung == t.kennung)

        var falsch = Array(blatt)
        falsch[0] = falsch[0] == "A" ? "B" : "A"
        #expect(throws: Tresorfehler.self) {
            try Tresor.oeffnen(kopf: kopf, wiederherstellung: String(falsch))
        }
        #expect(throws: Tresorfehler.self) {
            try Tresor.oeffnen(kopf: kopf, wiederherstellung: "zu kurz")
        }
    }

    @Test("Ein beschädigter Behälter heißt beschädigt, nicht „falscher Schlüssel“")
    func beschaedigt() throws {
        let t = try tresor()
        var behaelter = try t.versiegeln(try planung(), inhalt: .planung, ziel: .ablage)
        // Ein Byte in der Nutzlast kippen — die Beglaubigung schlägt an.
        let stelle = behaelter.lastIndex(of: UInt8(ascii: "\"")).map { $0 - 20 } ?? behaelter.count - 30
        behaelter[stelle] = behaelter[stelle] == UInt8(ascii: "A") ? UInt8(ascii: "B") : UInt8(ascii: "A")
        do {
            _ = try t.oeffnen(behaelter)
            Issue.record("ein gekippter Behälter darf nicht aufgehen")
        } catch let fehler as Tresorfehler {
            #expect(fehler.art == .beschaedigt)
        }
        #expect(throws: Tresorfehler.self) { try Tresor.kopfLesen(Data("{\"typ\":\"unterrichtsplanung-tresor\"".utf8)) }
        #expect(throws: Tresorfehler.self) {
            try Tresor.kopfLesen(Data("{\"typ\":\"unterrichtsplanung-tresor\",\"version\":1}".utf8))
        }
    }

    @Test("Eine Wicklung mit lächerlicher Rundenzahl wird nicht geöffnet")
    func rundenSchranke() throws {
        let t = try tresor()
        let behaelter = try t.versiegeln(try planung(), inhalt: .planung, ziel: .kopie)
        let text = String(decoding: behaelter, as: UTF8.self)
            .replacingOccurrences(of: "\"runden\":\(runden)", with: "\"runden\":10")
        let kopf = try Tresor.kopfLesen(Data(text.utf8))
        do {
            _ = try Tresor.oeffnen(kopf: kopf, passphrase: wort)
            Issue.record("zehn Runden dürfen nicht genügen")
        } catch let fehler as Tresorfehler {
            #expect(fehler.art == .beschaedigt)
        }
    }

    @Test("Zahlen außerhalb des Bereichs werden abgewiesen, nicht abgestürzt")
    func zahlenAusserhalb() throws {
        // `Int(z)` bräche bei diesen Werten den Prozess ab — die Zahl kommt aus einer fremden Datei.
        for wert in [1e100, -1e100, .greatestFiniteMagnitude, .infinity, -.infinity, .nan, 1.5] as [Double] {
            #expect(JSONWert.zahl(wert).ganzzahl == nil, "\(wert)")
        }
        #expect(JSONWert.zahl(0).ganzzahl == 0)
        #expect(JSONWert.zahl(100_000).ganzzahl == 100_000)
        #expect(JSONWert.zahl(Double(Int.min)).ganzzahl == Int.min)
        #expect(JSONWert.text("100000").ganzzahl == nil)

        // Die Schranke sitzt in der Ableitung selbst — kein Aufrufer kommt vorbei.
        for verboten in [-1, 0, Tresor.rundenMindestens - 1, Tresor.rundenHoechstens + 1, Int.max, Int.min] {
            #expect(throws: Tresorfehler.self, "\(verboten)") { try Tresor.gepruefteRundenzahl(verboten) }
            #expect(throws: Tresorfehler.self, "\(verboten)") {
                try Tresor.pbkdf2("Passphrase", salt: Data(count: 16), runden: verboten)
            }
        }
        #expect(try Tresor.gepruefteRundenzahl(Tresor.rundenMindestens) == UInt32(Tresor.rundenMindestens))
        #expect(try Tresor.gepruefteRundenzahl(Tresor.rundenHoechstens) == UInt32(Tresor.rundenHoechstens))

        let t = try tresor()
        let blatt = try t.wiederherstellungAnlegen()
        let behaelter = try t.versiegeln(try planung(), inhalt: .planung, ziel: .export)
        let text = String(decoding: behaelter, as: UTF8.self)
        #expect(text.contains("\"runden\":\(runden)") && text.contains("\"version\":1"))
        // Ein Wahrheitswert ist keine Fassung — wie in der Ansicht.
        #expect(throws: Tresorfehler.self) {
            try Tresor.kopfLesen(Data(text.replacingOccurrences(of: "\"version\":1", with: "\"version\":true").utf8))
        }
        for unsinn in ["1e100", "-1e100", "1e19", "1.5", "1e400"] {
            let daten = Data(text.replacingOccurrences(
                of: "\"runden\":\(runden)", with: "\"runden\":\(unsinn)").utf8)
            let kopf: Behaelterkopf
            do {
                kopf = try Tresor.kopfLesen(daten)
            } catch is Tresorfehler {
                continue   // 1e400 ist schon für den JSON-Leser keine Zahl — ein sauberes Nein
            }
            // Der Passphrase-Weg benennt den Kopf als beschädigt …
            #expect(throws: Tresorfehler.self, "\(unsinn)") { try Tresor.oeffnen(kopf: kopf, passphrase: wort) }
            // … und wer über einen anderen Weg hereinkam, bekommt für die Passphrase
            // ein Nein statt eines Absturzes oder einer endlosen Ableitung.
            let ueberBlatt = try Tresor.oeffnen(kopf: kopf, wiederherstellung: blatt)
            #expect(!ueberBlatt.passphraseStimmt(wort), "\(unsinn)")
        }
        // Dieselbe Zahl als Fassung des Behälters.
        #expect(throws: Tresorfehler.self) {
            try Tresor.kopfLesen(Data(text.replacingOccurrences(of: "\"version\":1", with: "\"version\":1e100").utf8))
        }
    }

    @Test("Ein Behälter unter fremdem Schlüssel wird benannt, nicht geraten")
    func fremderSchluessel() throws {
        let eins = try tresor()
        let zwei = try tresor()
        let behaelter = try eins.versiegeln(try planung(), inhalt: .status, ziel: .kopie)
        do {
            _ = try zwei.oeffnen(behaelter)
            Issue.record("fremde Kennung darf nicht aufgehen")
        } catch let fehler as Tresorfehler {
            #expect(fehler.art == .falscherSchluessel)
        }
        #expect(!zwei.passt(zu: try Tresor.kopfLesen(behaelter)))
    }

    @Test("Ziel entscheidet, welche Wicklungen reisen — die Enklave nie, der Export nur zwei")
    func ziele() throws {
        let t = try tresor()
        _ = try t.wiederherstellungAnlegen()
        // Eine Enklaven-Wicklung und eine unbekannte, wie sie aus einem fremden Kopf kämen.
        let fremd = Behaelterkopf(
            version: 1, inhalt: "status", kennung: t.kennung, nonce: Data(count: 12),
            wicklungen: [Wicklung(art: Wicklung.enklave, felder: ["geraet": .text("AAAA")]),
                         Wicklung(art: "passkey", felder: ["kennung": .text("p-1"),
                                                            "salz": .text("QUJD"),
                                                            "runden": .zahl(3),
                                                            "extras": .liste([.wahr(true), .leer])])],
            daten: Data(count: 16))
        // Beide hier direkt angehängt, wie ein Mac sie in seiner Ablage trüge —
        // von außen nimmt kein Weg mehr eine Wicklung an.
        let mitEnklave = Tresor(schluessel: t.schluessel, kennung: t.kennung,
                                wicklungen: t.wicklungen + fremd.wicklungen)

        let klartext = try planung()
        func arten(_ ziel: Tresor.Ziel) throws -> [String] {
            try Tresor.kopfLesen(try mitEnklave.versiegeln(klartext, inhalt: .planung, ziel: ziel))
                .wicklungen.map(\.art).sorted()
        }
        #expect(try arten(.ablage) == ["enklave", "passkey", "passphrase", "wiederherstellung"])
        #expect(try arten(.kopie) == ["passkey", "passphrase", "wiederherstellung"])
        #expect(try arten(.export) == ["passphrase", "wiederherstellung"])
    }

    @Test("Eine unbekannte Wicklung überlebt Schreiben und Lesen Feld für Feld")
    func unbekannteWicklung() throws {
        let t = try tresor()
        let fremd = Wicklung(art: "passkey", felder: [
            "kennung": .text("p-1"), "salz": .text("QUJD"), "runden": .zahl(3),
            "verschachtelt": .objekt(["a": .liste([.zahl(1.5), .wahr(false), .leer, .text("x/y")])]),
        ])
        let haltend = Tresor(schluessel: t.schluessel, kennung: t.kennung, wicklungen: t.wicklungen + [fremd])
        let behaelter = try haltend.versiegeln(try planung(), inhalt: .planung, ziel: .kopie)
        let gelesen = try Tresor.kopfLesen(behaelter).wicklung("passkey")
        #expect(gelesen == fremd)

        // Und durch einen zweiten Tresor, der sie nur trägt:
        let traeger = try Tresor.oeffnen(kopf: try Tresor.kopfLesen(behaelter), passphrase: wort)
        let weiter = try traeger.versiegeln(Data("x".utf8), inhalt: .status, ziel: .kopie)
        #expect(try Tresor.kopfLesen(weiter).wicklung("passkey") == fremd)
    }

    /// Der Kopf kommt aus einer fremden Datei: Zahl, Tiefe, Breite und
    /// Textlänge der Wicklungen sind begrenzt — dieselben Grenzen wie in der
    /// Ansicht (`kopfLesen`, `masse_pruefen.py`).
    @Test("Zu viele, zu tiefe oder zu breite Wicklungen heißen beschädigt")
    func wicklungsgrenzen() throws {
        let t = try tresor()
        let behaelter = try t.versiegeln(try planung(), inhalt: .planung, ziel: .kopie)
        var objekt = try #require(JSONSerialization.jsonObject(with: behaelter) as? [String: Any])
        let echte = try #require(objekt["wicklungen"] as? [[String: Any]])
        func mit(_ wicklungen: [[String: Any]]) throws -> Data {
            objekt["wicklungen"] = wicklungen
            return try JSONSerialization.data(withJSONObject: objekt)
        }
        // Vier gehen, fünf nicht.
        let fremd: [String: Any] = ["art": "fremd", "x": "y"]
        #expect(try Tresor.kopfLesen(try mit(echte + [fremd, fremd, fremd])).wicklungen.count == 4)
        #expect(throws: Tresorfehler.self) { try Tresor.kopfLesen(try mit(echte + [fremd, fremd, fremd, fremd])) }
        // Tiefe: Objekt in Objekt in Liste in Objekt geht, eine Stufe mehr nicht.
        let tief: [String: Any] = ["art": "fremd", "a": ["b": [["c": 1]]]]
        #expect(try Tresor.kopfLesen(try mit(echte + [tief])).wicklung("fremd") != nil)
        let zuTief: [String: Any] = ["art": "fremd", "a": ["b": [["c": ["d": 1]]]]]
        #expect(throws: Tresorfehler.self) { try Tresor.kopfLesen(try mit(echte + [zuTief])) }
        // Breite und Textlänge.
        var breit: [String: Any] = ["art": "fremd"]
        for i in 0..<Tresor.wicklungEintraegeHoechstens { breit["f\(i)"] = i }
        #expect(throws: Tresorfehler.self) { try Tresor.kopfLesen(try mit(echte + [breit])) }
        let lang: [String: Any] = ["art": "fremd",
                                   "x": String(repeating: "x", count: Tresor.wicklungTextHoechstens + 1)]
        #expect(throws: Tresorfehler.self) { try Tresor.kopfLesen(try mit(echte + [lang])) }
        let gerade: [String: Any] = ["art": "fremd",
                                     "x": String(repeating: "x", count: Tresor.wicklungTextHoechstens)]
        #expect(try Tresor.kopfLesen(try mit(echte + [gerade])).wicklung("fremd") != nil)
        // Der echte Behälter bleibt, wie er ist.
        #expect(try Planungsdatei.lesen(try t.oeffnen(behaelter)).titel == "Tresorprobe")
    }

    /// Die Zusatzdaten (AAD) tragen die Fassung aus dem Kopf, nicht die
    /// Konstante — wie die Ansicht. Heute byteweise dasselbe; ein Kopf, dessen
    /// Fassung nicht zum Chiffrat passt, geht nicht auf.
    @Test("Lernende und Archiv (v80): die Inhaltsart steckt in den Zusatzdaten — kein Behälter öffnet als andere Art")
    func inhaltsartenDerLernenden() throws {
        let t = try tresor()
        #expect(Tresor.Inhalt.lernende.rawValue == "lernende" && Tresor.Inhalt.archiv.rawValue == "archiv")
        for inhalt in [Tresor.Inhalt.lernende, .archiv] {
            let behaelter = try t.versiegeln(Data("x".utf8), inhalt: inhalt, ziel: .ablage)
            #expect(try Tresor.kopfLesen(behaelter).inhalt == inhalt.rawValue)
            #expect(try t.oeffnen(behaelter) == Data("x".utf8))
        }
        let sitzplaene = String(decoding: try t.versiegeln(Data("x".utf8), inhalt: .sitzplaene, ziel: .ablage),
                                as: UTF8.self)
        for falsch in ["lernende", "archiv"] {
            let umbenannt = sitzplaene.replacingOccurrences(of: "\"inhalt\":\"sitzplaene\"",
                                                            with: "\"inhalt\":\"\(falsch)\"")
            #expect(umbenannt != sitzplaene, "der Kopf trägt die Inhaltsart")
            #expect(throws: Tresorfehler.self, "\(falsch)") { try t.oeffnen(Data(umbenannt.utf8)) }
        }
    }

    @Test("Die Zusatzdaten tragen die Fassung des Kopfes")
    func zusatzdatenNachKopf() throws {
        let t = try tresor()
        let behaelter = try t.versiegeln(Data("x".utf8), inhalt: .status, ziel: .kopie)
        let kopf = try Tresor.kopfLesen(behaelter)
        #expect(Tresor.zusatz(inhalt: "status", kennung: t.kennung, version: kopf.version)
                == Data("unterrichtsplanung-tresor|1|status|\(t.kennungHex)".utf8))
        #expect(Tresor.zusatz(inhalt: "status", kennung: t.kennung, version: 2)
                != Tresor.zusatz(inhalt: "status", kennung: t.kennung, version: 1))
        let umgeschrieben = Behaelterkopf(version: 2, inhalt: kopf.inhalt, kennung: kopf.kennung,
                                          nonce: kopf.nonce, wicklungen: kopf.wicklungen, daten: kopf.daten)
        #expect(throws: Tresorfehler.self, "die Fassung im Kopf ist beglaubigt") {
            try Tresor.entsiegeln(umgeschrieben, mit: t.schluessel)
        }
        #expect(try Tresor.entsiegeln(kopf, mit: t.schluessel) == Data("x".utf8))
    }

    /// Ein Kopf, den das Öffnen als beschädigt abweist, kommt über das Blatt
    /// auf — das Belegen der Passphrase nennt ihn dann ebenso beschädigt, nicht
    /// „passt nicht“.
    @Test("Kurzes Salt oder fremdes kdf: Öffnen und Belegen antworten gleich — beschädigt, nicht falsch")
    func wicklungBeschaedigt() throws {
        let t = try tresor()
        let blatt = try t.wiederherstellungAnlegen()
        let behaelter = try t.versiegeln(try planung(), inhalt: .planung, ziel: .export)
        var objekt = try #require(JSONSerialization.jsonObject(with: behaelter) as? [String: Any])
        let echte = try #require(objekt["wicklungen"] as? [[String: Any]])
        func art(_ arbeit: () throws -> Void) -> Tresorfehler.Art? {
            do { try arbeit() } catch let fehler as Tresorfehler { return fehler.art } catch { return nil }
            return nil
        }
        for (feld, wert) in [("salz", Data(count: 4).base64EncodedString()), ("kdf", "fremd")] {
            var wicklungen = echte
            for i in wicklungen.indices where wicklungen[i]["art"] as? String == Wicklung.passphrase {
                wicklungen[i][feld] = wert
            }
            objekt["wicklungen"] = wicklungen
            let kopf = try Tresor.kopfLesen(try JSONSerialization.data(withJSONObject: objekt))
            #expect(art { _ = try Tresor.oeffnen(kopf: kopf, passphrase: wort) } == .beschaedigt, "\(feld)")
            let ueberBlatt = try Tresor.oeffnen(kopf: kopf, wiederherstellung: blatt)
            #expect(art { try ueberBlatt.passphraseBelegen(wort) } == .beschaedigt, "\(feld)")
            #expect(!ueberBlatt.passphraseStimmt(wort), "\(feld)")
        }
        // Die falsche Passphrase heißt weiter falsch, die richtige geht durch.
        #expect(art { try t.passphraseBelegen("Ein Satz, den man vergisst") } == .falscherSchluessel)
        #expect(art { try t.passphraseBelegen(wort) } == nil)
    }

    @Test("Passphrase ändern wickelt neu, der Datenschlüssel bleibt")
    func passphraseWechsel() throws {
        let t = try tresor()
        let klartext = try planung()
        let alt = try t.versiegeln(klartext, inhalt: .planung, ziel: .ablage)
        #expect(t.passphraseStimmt(wort))
        #expect(!t.passphraseStimmt("Ein Satz, den man vergisst"))

        try t.passphraseSetzen("Ein ganz anderer Satz", runden: runden)
        let neu = try t.versiegeln(klartext, inhalt: .planung, ziel: .ablage)
        // Die alte Datei geht mit dem alten Wort auf, die neue nur mit dem neuen.
        #expect(try Tresor.oeffnen(kopf: try Tresor.kopfLesen(alt), passphrase: wort).kennung == t.kennung)
        #expect(throws: Tresorfehler.self) {
            try Tresor.oeffnen(kopf: try Tresor.kopfLesen(neu), passphrase: wort)
        }
        let offen = try Tresor.oeffnen(kopf: try Tresor.kopfLesen(neu), passphrase: "Ein ganz anderer Satz")
        #expect(try offen.oeffnen(alt) == klartext, "derselbe Datenschlüssel öffnet auch die alte Datei")
    }

    @Test("Im Prüfstand gibt es keine Enklave")
    func keineEnklaveImPruefstand() {
        #expect(!Tresor.enklaveVerfuegbar)
        let t = Tresor.neu()
        #expect(throws: Tresorfehler.self) { try t.enklaveAnlegen() }
        #expect(!t.hat(Wicklung.enklave))
    }

    /// Der Prüfstein ohne Dialog: Der Enklaven-Schlüssel wird wirklich angelegt
    /// und die Wicklung wirklich gewickelt; das Entwickeln läuft mit
    /// unterbundener Nachfrage in die erwartete Abweisung (LAError −1004,
    /// nachgemessen) — belegt also den ganzen Weg bis zur Enklave,
    /// ohne dass ein Touch-ID-Dialog erscheint.
    @Test("Die Enklaven-Wicklung entsteht ohne Nachfrage und verlangt beim Öffnen die Freigabe")
    func enklaveOhneDialog() throws {
        guard SecureEnclave.isAvailable else { return }
        let t = try tresor()
        try t.enklaveAnlegen(auchImPruefstand: true)
        #expect(t.hat(Wicklung.enklave))
        let behaelter = try t.versiegeln(try planung(), inhalt: .planung, ziel: .ablage)
        let kopf = try Tresor.kopfLesen(behaelter)
        let w = try #require(kopf.wicklung(Wicklung.enklave))
        #expect((w.daten("geraet")?.count ?? 0) > 300, "der Blob der Enklave")
        #expect(w.daten("fluechtig")?.count == 64)
        // Die Kopie trägt sie nie.
        #expect(try Tresor.kopfLesen(try t.versiegeln(Data("x".utf8), inhalt: .status, ziel: .kopie))
                    .wicklung(Wicklung.enklave) == nil)

        let kontext = LAContext()
        kontext.interactionNotAllowed = true
        do {
            _ = try Tresor.oeffnen(kopf: kopf, enklave: kontext)
            Issue.record("ohne Freigabe darf die Wicklung nicht aufgehen")
        } catch let fehler as Tresorfehler {
            #expect(fehler.art == .abgebrochen, "\(fehler.text)")
        }
    }

    @Test("Erkannt wird am Feld typ — nicht an einer Zeichenfolge im Titel")
    func erkennungAmFeld() throws {
        var p = Planung.leer(titel: "unterrichtsplanung-tresor", start: try #require(Tag(iso: "2026-08-10")),
                             wochen: 2, basis: "", klassen: [], fachfarben: [:])
        p.eintraege = []
        let klartext = try Planungsdatei.schreiben(p)
        #expect(String(decoding: klartext, as: UTF8.self).contains("\"unterrichtsplanung-tresor\""))
        #expect(!Tresor.istBehaelter(klartext), "ein Titel ist kein Typ")
        // Ein Behälter mit `typ` weit hinten — von einem fremden Schreiber — wird trotzdem erkannt.
        let t = try tresor()
        let text = String(decoding: try t.versiegeln(klartext, inhalt: .planung, ziel: .kopie), as: UTF8.self)
        let umgeordnet = "{" + text.dropFirst().replacingOccurrences(
            of: "\"typ\":\"unterrichtsplanung-tresor\",", with: "") .dropLast(2)
            + ",\"typ\":\"unterrichtsplanung-tresor\"}"
        #expect(Tresor.istBehaelter(Data(umgeordnet.utf8)))
        #expect(try t.oeffnen(Data(umgeordnet.utf8)) == klartext)
    }

    @Test("Ein Behälter aus einer neueren Fassung wird benannt, nicht beschädigt genannt")
    func neuereFassung() throws {
        let t = try tresor()
        let text = String(decoding: try t.versiegeln(try planung(), inhalt: .planung, ziel: .kopie),
                          as: UTF8.self)
            .replacingOccurrences(of: "\"version\":1,", with: "\"version\":2,")
        do {
            _ = try Tresor.kopfLesen(Data(text.utf8))
            Issue.record("Fassung 2 darf diese App nicht lesen")
        } catch let fehler as Tresorfehler {
            #expect(fehler.art == .neuereFassung)
        }
    }

    @Test("Zu viele Runden sind eine Bremse und werden abgewiesen")
    func rundenObergrenze() throws {
        let t = try tresor()
        let text = String(decoding: try t.versiegeln(try planung(), inhalt: .planung, ziel: .kopie),
                          as: UTF8.self)
            .replacingOccurrences(of: "\"runden\":\(runden)", with: "\"runden\":\(Tresor.rundenHoechstens + 1)")
        let kopf = try Tresor.kopfLesen(Data(text.utf8))
        do {
            _ = try Tresor.oeffnen(kopf: kopf, passphrase: wort)
            Issue.record("über der Obergrenze darf nicht gerechnet werden")
        } catch let fehler as Tresorfehler {
            #expect(fehler.art == .beschaedigt)
        }
    }

    @Test("Hex nur aus Hexziffern, Wiederherstellung nur aus ASCII")
    func strengeKodierung() {
        #expect(Data(hex: "+f00") == nil, "ein Vorzeichen ist keine Hexziffer")
        #expect(Data(hex: "0F0a") == Data([0x0f, 0x0a]))
        let roh = Data.zufall(Tresor.wiederherstellungLaenge)
        let text = Tresor.wiederherstellungText(roh)
        #expect(Tresor.wiederherstellungRoh(text + " ä") == roh, "Fremdzeichen fallen weg wie in der Ansicht")
        // „ß“ wird beim Großschreiben zu „SS“ — zwei ASCII-Buchstaben zu viel,
        // hier wie in der Ansicht (`toUpperCase`): beide weisen ab.
        #expect(Tresor.wiederherstellungRoh("ß" + text) == nil)
    }

    @Test("Eine leere Passphrase ist falsch, nicht beschädigt")
    func leerePassphrase() throws {
        let t = try tresor()
        let kopf = try Tresor.kopfLesen(try t.versiegeln(Data("x".utf8), inhalt: .status, ziel: .kopie))
        do {
            _ = try Tresor.oeffnen(kopf: kopf, passphrase: "")
            Issue.record("leer darf nicht öffnen")
        } catch let fehler as Tresorfehler {
            #expect(fehler.art == .falscherSchluessel)
        }
    }

    @Test("Base32 hin und zurück, byteweise")
    func base32() {
        for _ in 0..<20 {
            let roh = Data.zufall(Tresor.wiederherstellungLaenge)
            let text = Tresor.wiederherstellungText(roh)
            #expect(Tresor.wiederherstellungRoh(text) == roh)
        }
        #expect(Data(hex: "00ff10") == Data([0x00, 0xff, 0x10]))
        #expect(Data(hex: "0ff") == nil)
        #expect(Data([0x00, 0xff, 0x10]).hex == "00ff10")
    }
}

// ── Die Ablage versiegelt ─────────────────────────────────────────────────

@Suite("Ablage versiegelt")
struct AblageVersiegeltPruefungen {

    private func ablage() throws -> (Ablage, URL) {
        let ordner = URL.temporaryDirectory
            .appending(component: "tresor-ablage-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return (Ablage(ordner: ordner), ordner)
    }

    private func tresor() throws -> Tresor {
        let t = Tresor.neu()
        try t.passphraseSetzen("Ein Satz, den man behält", runden: Tresor.rundenMindestens)
        return t
    }

    @Test("Mit Tresor liegt ein Behälter auf der Platte, ohne Klartext")
    func schreibenVersiegelt() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let t = try tresor()
        try ablage.schreiben(Data("{\"titel\":\"Geheimes\"}".utf8), tresor: t)
        let roh = try Data(contentsOf: ablage.datei)
        #expect(Tresor.istBehaelter(roh))
        #expect(!String(decoding: roh, as: UTF8.self).contains("Geheimes"))
        guard case .daten(let gelesen) = ablage.lesen(hoechstens: Planungsdatei.hoechstgroesse) else { Issue.record("erwartet .daten"); return }
        #expect(try ablage.entsiegelt(gelesen, tresor: t) == Data("{\"titel\":\"Geheimes\"}".utf8))
    }

    @Test("Ohne Tresor ist ein Behälter nicht zu entsiegeln — und Klartext geht durch")
    func ohneTresor() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let t = try tresor()
        let behaelter = try t.versiegeln(Data("x".utf8), inhalt: .planung, ziel: .ablage)
        #expect(throws: Tresorfehler.self) { try ablage.entsiegelt(behaelter, tresor: nil) }
        #expect(try ablage.entsiegelt(Data("{}".utf8), tresor: nil) == Data("{}".utf8))
    }

    @Test("Altbestände werden an Ort und Stelle versiegelt und wieder entsiegelt — nie gelöscht")
    func altbestaende() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        try ablage.schreiben(Data("{\"titel\":\"eins\"}".utf8), tresor: nil)
        try ablage.schreiben(Data("{\"titel\":\"zwei\"}".utf8), tresor: nil)   // → planung-vorher.json = eins
        let kaputt = ordner.appendingPathComponent("planung-beschaedigt-2026-09-04-1200-00.json")
        try Data("{kaputt".utf8).write(to: kaputt)
        let gestempelt = ordner.appendingPathComponent("planung-vorher-2026-09-04-1200-00.json")
        try Data("{\"titel\":\"alt\"}".utf8).write(to: gestempelt)
        let fremd = ordner.appendingPathComponent("notiz.txt")
        try Data("bleibt".utf8).write(to: fremd)

        let t = try tresor()
        // E1399: Das Nachholen versiegelt keinen Klartext — er stammt nicht nachweislich vom Nutzer.
        let erster = ablage.altbestaendeVersiegeln(mit: t, hoechstens: Planungsdatei.hoechstgroesse)
        #expect(erster.umgestellt.isEmpty && erster.vollstaendig)
        #expect(try Data(contentsOf: kaputt) == Data("{kaputt".utf8))
        // Die Altbestände der eigenen Ablage nimmt das Einschalten unter den Schlüssel — die Generation; ihre Zwillinge
        // setzt der Übergang an Ort und Stelle ein (hier von Hand).
        let ein = ablage.generationErzeugen(neu: t, alter: nil, hoechstens: Planungsdatei.hoechstgroesse)
        #expect(ein.bilanz.umgestellt.count == 3 && ein.bilanz.vollstaendig)
        for (name, daten) in ein.dateien { try daten.write(to: ordner.appendingPathComponent(name), options: [.atomic]) }
        for url in [ablage.vorherigeFassung, kaputt, gestempelt] {
            let roh = try Data(contentsOf: url)
            #expect(Tresor.istBehaelter(roh), Comment(rawValue: url.lastPathComponent))
            // Der Schlüssel samt Anführungszeichen — „titel“ allein steht bisweilen zufällig im Base64 (v84, AT6a, E544).
            #expect(!String(decoding: roh, as: UTF8.self).contains("\"titel\""))
        }
        #expect(try Tresor.kopfLesen(try Data(contentsOf: ablage.vorherigeFassung)).inhalt == "planung")
        #expect(try Tresor.kopfLesen(try Data(contentsOf: kaputt)).inhalt == "rohdaten")
        #expect(try Data(contentsOf: fremd) == Data("bleibt".utf8), "Fremdes bleibt unberührt")
        #expect(try ablage.entsiegelt(try Data(contentsOf: kaputt), tresor: t) == Data("{kaputt".utf8))
        // Ein zweiter Lauf schreibt neu (frische Nonces), verliert aber nichts.
        #expect(ablage.altbestaendeVersiegeln(mit: t, hoechstens: Planungsdatei.hoechstgroesse).umgestellt.count == 3)

        // Der Rückweg als Generation des Aufhebens: Behälter kommen in den Klartext,
        // die Vorgängerfassung entsteht aus der Ablage (hier Klartext: nichts zu tun),
        // geschrieben wird nichts.
        let zurueck = ablage.generationErzeugen(neu: nil, alter: t, hoechstens: Planungsdatei.hoechstgroesse)
        #expect(zurueck.bilanz.umgestellt == [kaputt.lastPathComponent, gestempelt.lastPathComponent] && zurueck.bilanz.vollstaendig)
        #expect(zurueck.dateien[kaputt.lastPathComponent] == Data("{kaputt".utf8))
        #expect(zurueck.dateien[gestempelt.lastPathComponent] == Data("{\"titel\":\"alt\"}".utf8))
        #expect(zurueck.dateien["planung-vorher.json"] == nil, "die Ablage liegt im Klartext — die Vorgängerfassung braucht nichts")
        #expect(Tresor.istBehaelter(try Data(contentsOf: ablage.vorherigeFassung)), "die Platte ist unberührt")
        let liegt = try FileManager.default.contentsOfDirectory(atPath: ordner.path).sorted()
        #expect(liegt.count == 5, "nichts gelöscht: \(liegt)")
    }

    @Test("Ein neuer Schlüssel: Die Generation trägt die Vorgängerfassung aus der Ablage unter dem neuen Schlüssel — ohne den alten bleibt sie übrig")
    func schluesselwechsel() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let alter = try tresor()
        try ablage.schreiben(Data("{\"titel\":\"eins\"}".utf8), tresor: alter)
        try ablage.schreiben(Data("{\"titel\":\"zwei\"}".utf8), tresor: alter)
        let neuer = try tresor()
        let generation = ablage.generationErzeugen(neu: neuer, alter: alter, hoechstens: Planungsdatei.hoechstgroesse)
        #expect(generation.bilanz.umgestellt == ["planung-vorher.json"] && generation.bilanz.vollstaendig)
        let vorher = try #require(generation.dateien["planung-vorher.json"])
        #expect(try Tresor.kopfLesen(vorher).kennung == neuer.kennung)
        #expect(try ablage.entsiegelt(vorher, tresor: neuer) == Data("{\"titel\":\"zwei\"}".utf8),
                "die Vorgängerfassung ist der Stand der Ablage vor dem Übergang")
        #expect(try ablage.entsiegelt(try Data(contentsOf: ablage.vorherigeFassung), tresor: alter)
                == Data("{\"titel\":\"eins\"}".utf8), "die Platte ist unberührt")
        // Ohne den alten Schlüssel bleibt ein fremder Behälter außerhalb der Generation —
        // und wird benannt, nicht verschwiegen.
        let ohneAlten = ablage.generationErzeugen(neu: neuer, alter: nil, hoechstens: Planungsdatei.hoechstgroesse)
        #expect(ohneAlten.dateien.isEmpty && ohneAlten.bilanz.uebrig.map(\.name) == ["planung-vorher.json"])
        #expect(ohneAlten.bilanz.beschreibung.contains("anderen Schlüssel"))
    }
}
