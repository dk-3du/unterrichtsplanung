// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Die Lesezeichen als Behälter ──────────────────────────────────────────
// Bei eingeschalteter Verschlüsselung liegen Lesezeichen und Zielordner
// versiegelt neben der Ablage: hin und zurück ohne Verlust, unter den neuen
// Schlüssel, beschädigt beiseite, zu bis zum Entsperren.

@Suite("Lesezeichen versiegelt: Behälter, Übergänge, Start hinter versiegelter Ablage")
@MainActor
struct LesezeichenPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private let passphrase = "Ein Satz, den man behält"

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "lesezeichen-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func aufraeumen(_ orte: URL...) {
        for ort in orte { try? FileManager.default.removeItem(at: ort) }
    }

    private func tresor() throws -> Tresor {
        let t = Tresor.neu()
        try t.passphraseSetzen(passphrase, runden: Tresor.rundenMindestens)
        return t
    }

    /// Ein Zugriff mit einem Lesezeichen und einem Zielordner — im Klartext.
    private func vorrat(_ ablage: Ablage, material: URL, ziel: URL) throws -> (Ordnerzugriff, String) {
        let zugriff = Ordnerzugriff(ablage: ablage)
        let eintrag = try zugriff.merken(material)
        zugriff.zielordner = ziel.path
        return (zugriff, eintrag)
    }

    private func behaelterKopf(_ ablage: Ablage) throws -> Behaelterkopf {
        try Tresor.kopfLesen(try Data(contentsOf: ablage.lesezeichen))
    }

    /// Der Übergang am Zugriff, wie der Übergabestand ihn ausführt: den
    /// Behälter liefern, hinlegen, umschalten.
    private func versiegeln(_ zugriff: Ordnerzugriff, _ ablage: Ablage, unter t: Tresor) throws {
        try ablage.lesezeichenSchreiben(try zugriff.behaelter(unter: t))
        zugriff.umschalten(auf: t)
    }

    /// Das Aufheben am Zugriff: Einstellungen vorbereiten, Behälter fort, umschalten.
    private func entsiegeln(_ zugriff: Ordnerzugriff, _ ablage: Ablage) {
        zugriff.entsiegelnVorbereiten()
        ablage.lesezeichenEntfernen()
        zugriff.umschalten(auf: nil)
    }

    // ── Die Nutzlast ────────────────────────────────────────────────

    @Test("Die Nutzlast geht Byte für Byte hin und zurück; Unbrauchbares wird benannt")
    func nutzlast() throws {
        let eintraege = ["/Users/lehrkraft/Unterricht": Data([1, 2, 3, 250]), "/Volumes/Stick": Data()]
        let daten = try Ordnerzugriff.nutzlast(eintraege: eintraege, zielordner: "/Users/lehrkraft/Kopie")
        let gelesen = try Ordnerzugriff.nutzlastLesen(daten)
        #expect(gelesen.eintraege == eintraege && gelesen.zielordner == "/Users/lehrkraft/Kopie")
        #expect(String(decoding: daten, as: UTF8.self).contains("\"version\":1"))
        for kaputt in ["{}", "[]", "kein JSON",
                       "{\"version\":true,\"lesezeichen\":{},\"zielordner\":\"\"}",
                       "{\"version\":2,\"lesezeichen\":{},\"zielordner\":\"\"}",
                       "{\"version\":1,\"lesezeichen\":{\"/x\":\"%%%\"},\"zielordner\":\"\"}",
                       "{\"version\":1,\"lesezeichen\":{\"\":\"AA==\"},\"zielordner\":\"\"}",
                       "{\"version\":1,\"lesezeichen\":[],\"zielordner\":\"\"}",
                       "{\"version\":1,\"lesezeichen\":{},\"zielordner\":1}"] {
            #expect(throws: Tresorfehler.self, "\(kaputt)") { try Ordnerzugriff.nutzlastLesen(Data(kaputt.utf8)) }
        }
    }

    // ── Übergänge am Zugriff ────────────────────────────────────────

    @Test("Versiegeln, schließen, öffnen, entsiegeln: Der Vorrat bleibt Byte für Byte, der Behälter kommt und geht")
    func hinUndZurueck() throws {
        let ablageOrdner = try ordner("ablage")
        let ziel = try ordner("ziel")
        let material = try ordner("material")
        defer { aufraeumen(ablageOrdner, ziel, material) }
        let ablage = Ablage(ordner: ablageOrdner)
        let (zugriff, eintrag) = try vorrat(ablage, material: material, ziel: ziel)
        #expect(zugriff.quelle == .einstellungen)
        let bytesVorher = zugriff.eintraege
        let t = try tresor()

        try versiegeln(zugriff, ablage, unter: t)
        #expect(zugriff.quelle == .behaelter)
        #expect(zugriff.zustaendig(fuer: material.path + "/x.pdf") == eintrag, "offen bleibt offen")
        #expect(zugriff.zielordner == ziel.path)
        let kopf = try behaelterKopf(ablage)
        #expect(kopf.inhalt == "lesezeichen" && kopf.kennung == t.kennung)
        let nutzlast = try Ordnerzugriff.nutzlastLesen(try t.oeffnen(kopf: kopf))
        #expect(nutzlast.eintraege == bytesVorher && nutzlast.zielordner == ziel.path)

        // Ein Merken im Behälter-Zustand schreibt den Behälter neu.
        let zweites = try ordner("zweites")
        defer { aufraeumen(zweites) }
        let zweiterEintrag = try zugriff.merken(zweites)
        #expect(try Ordnerzugriff.nutzlastLesen(try t.oeffnen(kopf: try behaelterKopf(ablage)))
                    .eintraege.keys.sorted() == [eintrag, zweiterEintrag].sorted())

        // Wie nach einem Neustart: ein frischer Zugriff an derselben Ablage — zu, bis der Schlüssel da ist.
        let neustart = Ordnerzugriff(ablage: ablage)
        neustart.schliessen()
        #expect(neustart.quelle == .zu)
        #expect(neustart.zustaendig(fuer: material.path) == nil && neustart.zielordner.isEmpty && neustart.alle.isEmpty)
        #expect(throws: Ordnerzugriff.Fehler.self) { try neustart.merken(material) }
        #expect(throws: Ordnerzugriff.Fehler.self) { try neustart.aufloesen(material.path) }
        do {
            _ = try neustart.aufloesen(material.path)
        } catch let fehler as Ordnerzugriff.Fehler {
            #expect(fehler.art == .versiegelt && fehler.text.contains("entsperren"))
        }
        neustart.zielordner = "/anderswo"
        #expect(neustart.zielordner.isEmpty, "zu heißt: nichts nehmen, nichts zeigen")

        #expect(neustart.oeffnen(mit: t, stempel: "s") == .geoeffnet(2))
        #expect(neustart.quelle == .behaelter && neustart.zielordner == ziel.path)
        #expect(neustart.eintraege == zugriff.eintraege, "Byte für Byte, was vorher da war")
        #expect(try neustart.aufloesen(material.path).path == Ordnerzugriff.kanonisch(material.path))

        // Entsiegeln: zurück in die Einstellungen, der Behälter weg — der Vorrat bleibt.
        entsiegeln(neustart, ablage)
        #expect(neustart.quelle == .einstellungen)
        #expect(!FileManager.default.fileExists(atPath: ablage.lesezeichen.path))
        #expect(neustart.eintraege == bytesVorher.merging(zugriff.eintraege) { _, b in b })
        #expect(neustart.zustaendig(fuer: material.path) == eintrag && neustart.zielordner == ziel.path)
        #expect(UserDefaults.standard.dictionary(forKey: "unterrichtsplanung.lesezeichen") == nil,
                "im Prüflauf nichts in den Einstellungen")
    }

    @Test("Erneuern: Der Behälter wandert unter den neuen Schlüssel; der alte öffnet ihn nicht mehr")
    func erneuern() throws {
        let ablageOrdner = try ordner("ablage")
        let ziel = try ordner("ziel")
        let material = try ordner("material")
        defer { aufraeumen(ablageOrdner, ziel, material) }
        let ablage = Ablage(ordner: ablageOrdner)
        let (zugriff, eintrag) = try vorrat(ablage, material: material, ziel: ziel)
        let alter = try tresor()
        let neuer = try tresor()
        try versiegeln(zugriff, ablage, unter: alter)
        let vorher = zugriff.eintraege

        try versiegeln(zugriff, ablage, unter: neuer)
        let kopf = try behaelterKopf(ablage)
        #expect(kopf.kennung == neuer.kennung)
        #expect(throws: Tresorfehler.self) { try alter.oeffnen(kopf: kopf) }
        let gelesen = try Ordnerzugriff.nutzlastLesen(try neuer.oeffnen(kopf: kopf))
        #expect(gelesen.eintraege == vorher && gelesen.zielordner == ziel.path)
        #expect(zugriff.zustaendig(fuer: material.path) == eintrag)
    }

    @Test("Der Übergang am Zugriff (E47): Der Behälter entsteht ohne Schreiben, zu oder gesperrt liefert keinen; Umschalten folgt der Platte")
    func behaelterUndUmschalten() throws {
        let ablageOrdner = try ordner("ablage")
        let ziel = try ordner("ziel")
        let material = try ordner("material")
        defer { aufraeumen(ablageOrdner, ziel, material) }
        let ablage = Ablage(ordner: ablageOrdner)
        let (zugriff, eintrag) = try vorrat(ablage, material: material, ziel: ziel)
        let alter = try tresor()
        let neuer = try tresor()

        // Der Behälter unter dem neuen Schlüssel — nichts liegt auf der Platte.
        let behaelter = try zugriff.behaelter(unter: neuer)
        #expect(!FileManager.default.fileExists(atPath: ablage.lesezeichen.path))
        #expect(zugriff.quelle == .einstellungen, "die Sitzung bleibt, bis die Marke liegt")
        let kopf = try Tresor.kopfLesen(behaelter)
        #expect(kopf.inhalt == "lesezeichen" && kopf.kennung == neuer.kennung)
        let nutzlast = try Ordnerzugriff.nutzlastLesen(try neuer.oeffnen(kopf: kopf))
        #expect(nutzlast.eintraege == zugriff.eintraege && nutzlast.zielordner == ziel.path)

        // Umschalten nach dem Einsetzen: Quelle und Schlüssel folgen, nichts wird geschrieben.
        try ablage.lesezeichenSchreiben(behaelter)
        zugriff.umschalten(auf: neuer)
        #expect(zugriff.quelle == .behaelter && zugriff.ungesichert == nil)
        #expect(zugriff.zustaendig(fuer: material.path) == eintrag && zugriff.zielordner == ziel.path)
        #expect(try Data(contentsOf: ablage.lesezeichen) == behaelter, "unverändert")
        // Ein Merken schreibt jetzt unter dem neuen Schlüssel.
        try zugriff.merken(ziel)
        #expect(try behaelterKopf(ablage).kennung == neuer.kennung)
        #expect(try Tresor.kopfLesen(try zugriff.behaelter(unter: alter)).kennung == alter.kennung,
                "unter dem alten ebenso lieferbar (Rücknahme gibt es nicht mehr — die Marke entscheidet)")

        // Zu oder gesperrt: kein Behälter — die Datei gehört nicht in die Generation.
        let zu = Ordnerzugriff(ablage: ablage)
        zu.schliessen()
        #expect(throws: Uebergangsfehler.self) { try zu.behaelter(unter: neuer) }
        zu.umschalten(auf: neuer)
        #expect(zu.quelle == .zu, "zu bleibt zu")
        zu.umschalten(auf: nil)
        #expect(zu.quelle == .zu, "auch das Aufheben entlässt einen zuen Vorrat nicht")

        // Aufheben: Vorbereiten und Verwerfen sind ohne Einstellungsspeicher still; Umschalten auf nil geht in die Einstellungen.
        zugriff.entsiegelnVorbereiten()
        zugriff.entsiegelnVerwerfen()
        #expect(zugriff.quelle == .behaelter)
        ablage.lesezeichenEntfernen()
        zugriff.umschalten(auf: nil)
        #expect(zugriff.quelle == .einstellungen && zugriff.zustaendig(fuer: material.path) == eintrag)
    }

    @Test("Beschädigt, fremd versiegelt oder falscher Inhalt: beiseitegelegt, leer neu angelegt — mit Namen")
    func beschaedigt() throws {
        let ablageOrdner = try ordner("ablage")
        defer { aufraeumen(ablageOrdner) }
        let ablage = Ablage(ordner: ablageOrdner)
        let t = try tresor()
        let fremder = try tresor()
        let faelle: [(String, Data, String)] = [
            ("Unsinn", Data("kein Behälter, kein JSON".utf8), "kein Behälter"),
            ("fremder Schlüssel",
             try fremder.versiegeln(try Ordnerzugriff.nutzlast(eintraege: [:], zielordner: ""),
                                    inhalt: .lesezeichen, ziel: .ablage),
             "anderen Schlüssel"),
            ("falscher Inhalt",
             try t.versiegeln(Data("{}".utf8), inhalt: .planung, ziel: .ablage), "Inhalt „planung“"),
            ("Nutzlast beschädigt",
             try t.versiegeln(Data("{\"version\":1}".utf8), inhalt: .lesezeichen, ziel: .ablage), "Nutzlast"),
        ]
        for (nummer, (name, roh, erwartet)) in faelle.enumerated() {
            try roh.write(to: ablage.lesezeichen)
            let zugriff = Ordnerzugriff(ablage: ablage)
            zugriff.schliessen()
            let befund = zugriff.oeffnen(mit: t, stempel: "fall-\(nummer)")
            guard case .beiseitegelegt(let grund, let rettung, let versiegelt) = befund else {
                Issue.record("\(name): erwartet beiseitegelegt, war \(befund)")
                continue
            }
            #expect(grund.contains(erwartet), "\(name): \(grund)")
            // Ein fremder Schlüssel ist keine Beschädigung — der Name sagt es.
            let art = name == "fremder Schlüssel" ? "fremd" : "beschaedigt"
            #expect(rettung == "lesezeichen-\(art)-fall-\(nummer).json" && versiegelt == 0, "\(name): \(rettung)")
            #expect(try Data(contentsOf: ablageOrdner.appending(component: rettung)) == roh,
                    "\(name): Die Rettungskopie ist das Original")
            #expect(zugriff.quelle == .behaelter && zugriff.alle.isEmpty && zugriff.zielordner.isEmpty)
            let frisch = try behaelterKopf(ablage)
            #expect(frisch.kennung == t.kennung, "\(name): ein leerer Behälter unter dem eigenen Schlüssel")
            #expect(try Ordnerzugriff.nutzlastLesen(try t.oeffnen(kopf: frisch)).eintraege.isEmpty)
        }
        // Die Rettungskopien stehen im Register der Nebendateien — jeder
        // Wechsel der Hülle zieht sie nach.
        #expect(try ablage.nebendateien().count == faelle.count)
    }

    /// Die eine Frage der Nachwahl — statt `zustaendig == nil`, das vier Lagen mischt.
    // ── Zugang und Auflösen, getrennt (R76-02, E237, v77) ────────────────

    @Test("Zugangsdaten holen berührt keine Datei; aufgelöst wird damit ohne Vorrat und ohne Sitzung")
    func zugangsdatenUndAufloesen() throws {
        let ablageOrdner = try ordner("zugang")
        let material = try ordner("zugang-material")
        defer { aufraeumen(ablageOrdner, material) }
        let zugriff = Ordnerzugriff(ablage: Ablage(ordner: ablageOrdner))
        _ = try zugriff.merken(material)

        let z = try zugriff.zugangsdaten(material.path)
        #expect(z.eintrag == Ordnerzugriff.kanonisch(material.path))
        #expect(!z.lesezeichen.isEmpty, "die Bytes des Lesezeichens, mehr nicht")

        // `aufloesen` ist `nonisolated` — im Betrieb läuft es im Arbeiter.
        let (bereich, erneuert) = try Ordnerzugriff.aufloesen(z)
        #expect(bereich.ordner.standardizedFileURL == material.standardizedFileURL)
        #expect(erneuert == nil, "ein frisches Lesezeichen ist nicht veraltet")
        // Und der Bereich trägt, was er tragen muss: Lesen gelingt darin.
        try Data("x".utf8).write(to: material.appending(component: "probe.txt"))
        let gelesen = try bereich.mit { ordner in
            try Data(contentsOf: ordner.appending(component: "probe.txt"))
        }
        #expect(gelesen == Data("x".utf8))
    }

    @Test("Ein verschobener Ordner: Das Lesezeichen wird im Arbeiter erneuert und erst danach abgelegt")
    func lesezeichenErneuernGetrennt() throws {
        let ablageOrdner = try ordner("erneuern")
        let material = try ordner("erneuern-material")
        defer { aufraeumen(ablageOrdner, material) }
        let zugriff = Ordnerzugriff(ablage: Ablage(ordner: ablageOrdner))
        let eintrag = try zugriff.merken(material)
        let vorher = try #require(zugriff.eintraege[eintrag])

        let neuerOrt = material.deletingLastPathComponent()
            .appending(component: "erneuern-verlegt-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: material, to: neuerOrt)
        defer { aufraeumen(neuerOrt) }

        let z = try zugriff.zugangsdaten(material.path)
        let (bereich, erneuert) = try Ordnerzugriff.aufloesen(z)
        #expect(bereich.ordner.lastPathComponent == neuerOrt.lastPathComponent, "nachgeführt")
        let e = try #require(erneuert, "das veraltete Lesezeichen wurde erneuert")
        #expect(zugriff.eintraege[eintrag] == vorher,
                "im Vorrat steht noch das alte — das Ablegen ist Sache des Hauptakteurs")

        zugriff.lesezeichenErneuern(e)
        #expect(zugriff.eintraege[eintrag] != vorher, "jetzt liegt das neue")
        #expect(zugriff.eintraege[Ordnerzugriff.kanonisch(neuerOrt.path)] == zugriff.eintraege[eintrag],
                "der neue Ort bekommt seinen eigenen Schlüssel, der alte bleibt als Zweitname")
    }

    @Test("Ein Lesezeichen, das sich nicht auflösen lässt, wird beim Auflösen benannt — nicht beim Zugang")
    func unaufloesbarErstBeimAufloesen() throws {
        let ablageOrdner = try ordner("unaufloesbar")
        let material = try ordner("unaufloesbar-material")
        defer { aufraeumen(ablageOrdner) }
        let zugriff = Ordnerzugriff(ablage: Ablage(ordner: ablageOrdner))
        _ = try zugriff.merken(material)
        let z = try zugriff.zugangsdaten(material.path)   // wirft nicht: keine Datei berührt
        aufraeumen(material)
        #expect(throws: Ordnerzugriff.Fehler.self) { try Ordnerzugriff.aufloesen(z) }
    }

    @Test("zugang(fuer:) nennt offen, nie gewählt und noch zu")
    func zugang() throws {
        let ablageOrdner = try ordner("ablage")
        let material = try ordner("material")
        let anderes = try ordner("anderes")
        defer { aufraeumen(ablageOrdner, material, anderes) }
        let zugriff = Ordnerzugriff(ablage: Ablage(ordner: ablageOrdner))
        #expect(zugriff.zugang(fuer: material.path) == .nieGewaehlt)
        let eintrag = try zugriff.merken(material)
        #expect(zugriff.zugang(fuer: material.appending(component: "tief/er.pdf").path) == .offen(eintrag))
        #expect(zugriff.zugang(fuer: anderes.path) == .nieGewaehlt)
        zugriff.schliessen()
        #expect(zugriff.zugang(fuer: material.path) == .nochZu)
    }

    /// Der Schlüssel eines Ortes ist lexikalisch: Symlinks bleiben, wie gewählt
    /// — das Auflösen bräuchte Zugriff, den der nächste Start noch nicht hat.
    @Test("Der Schlüssel eines Ortes ist lexikalisch — ein Symlink bleibt, wie gewählt")
    func kanonischLexikalisch() throws {
        #expect(Ordnerzugriff.kanonisch("/tmp/a/./b/../c/") == "/tmp/a/c")
        #expect(Ordnerzugriff.kanonisch("/private/tmp/x") == "/tmp/x")
        #expect(Ordnerzugriff.kanonisch("/private/var/folders/y/") == "/var/folders/y")
        #expect(Ordnerzugriff.kanonisch("/private/etc") == "/etc")
        #expect(Ordnerzugriff.kanonisch("/privateer/x") == "/privateer/x")
        #expect(Ordnerzugriff.kanonisch("/") == "/" && Ordnerzugriff.kanonisch("/..") == "/")

        let wurzel = try ordner("symlink")
        defer { aufraeumen(wurzel) }
        let echt = wurzel.appending(component: "echt", directoryHint: .isDirectory)
        let link = wurzel.appending(component: "link", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: echt, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: echt)
        try Data("dahinter".utf8).write(to: echt.appending(component: "notiz.txt"))
        #expect(Ordnerzugriff.kanonisch(link.path).hasSuffix("/link"), "nicht aufgelöst")
        #expect(Ablage.vergleichbar(link.path).hasSuffix("/echt"), "die Schranke des Prüfordners löst weiter auf")

        let zugriff = Ordnerzugriff(ablage: Ablage(ordner: wurzel))
        let eintrag = try zugriff.merken(link)
        #expect(eintrag == Ordnerzugriff.kanonisch(link.path))
        let datei = link.appending(component: "notiz.txt").path
        #expect(zugriff.zustaendig(fuer: datei) == eintrag)
        #expect(zugriff.zustaendig(fuer: echt.path) == nil, "der wirkliche Ort ist ein anderer Schlüssel")
        #expect(try zugriff.mit(datei) { try String(contentsOf: $0, encoding: .utf8) } == "dahinter")
    }

    @Test("Unlesbar oder aus einer neueren Fassung: Der Behälter bleibt liegen, der Vorrat ist gesperrt")
    func gesperrt() throws {
        let ablageOrdner = try ordner("ablage")
        let material = try ordner("material")
        defer { aufraeumen(ablageOrdner, material) }
        let ablage = Ablage(ordner: ablageOrdner)
        let t = try tresor()
        let gueltig = try t.versiegeln(try Ordnerzugriff.nutzlast(eintraege: [:], zielordner: ""),
                                       inhalt: .lesezeichen, ziel: .ablage)
        let neuer = Data(String(decoding: gueltig, as: UTF8.self)
                            .replacingOccurrences(of: "\"version\":1", with: "\"version\":2").utf8)
        try neuer.write(to: ablage.lesezeichen)

        let zugriff = Ordnerzugriff(ablage: ablage)
        zugriff.schliessen()
        guard case .gesperrt(let grund) = zugriff.oeffnen(mit: t, stempel: "s") else {
            Issue.record("erwartet gesperrt"); return
        }
        #expect(grund.contains("neueren Fassung") && zugriff.sperrgrund == grund && !zugriff.schreibbar)
        #expect(zugriff.sperreAusNeuererFassung, "aus einer neueren Fassung (H12, E1739)")
        #expect(zugriff.zugang(fuer: material.path) == .gesperrt(grund))
        #expect(try Data(contentsOf: ablage.lesezeichen) == neuer, "unangetastet")
        #expect(zugriff.zustaendig(fuer: material.path) == nil && zugriff.alle.isEmpty)
        #expect(throws: Ordnerzugriff.Fehler.self) { try zugriff.merken(material) }
        do { _ = try zugriff.merken(material) } catch let fehler as Ordnerzugriff.Fehler {
            // Aus einer neueren Fassung ohne die Zusage — ein Neustart hilft dort nicht (H12, E1739); der Satz zum
            // Aufheben gilt auch hier (U2, E1816).
            #expect(fehler.art == .gesperrt && fehler.text == "Die Lesezeichen sind gerade nicht verfügbar: Der Behälter "
                    + "stammt aus einer neueren Fassung (2) und bleibt unangetastet — bitte die App aktualisieren. Nach "
                    + "dem Aufheben der Verschlüsselung lassen sich Ordner wieder wählen, aber die App kennt die im "
                    + "Behälter gemerkten Ordner dann nicht mehr.", Comment(rawValue: fehler.text))
        }
        zugriff.zielordner = "/anderswo"
        #expect(zugriff.zielordner.isEmpty)
        #expect(throws: Uebergangsfehler.self) { try zugriff.behaelter(unter: t) }
        #expect(try Data(contentsOf: ablage.lesezeichen) == neuer, "auch danach unangetastet")
        // Aufheben lässt den Behälter liegen — er trägt Chiffrat unter einem fremden Schlüssel.
        zugriff.umschalten(auf: nil)
        #expect(zugriff.quelle == .einstellungen)
        #expect(FileManager.default.fileExists(atPath: ablage.lesezeichen.path))
    }

    @Test("Kein Behälter beim Öffnen: Der Klartext-Vorrat wird versiegelt — der erste Start dieser Fassung")
    func nachruesten() throws {
        let ablageOrdner = try ordner("ablage")
        let ziel = try ordner("ziel")
        let material = try ordner("material")
        defer { aufraeumen(ablageOrdner, ziel, material) }
        let ablage = Ablage(ordner: ablageOrdner)
        let (zugriff, eintrag) = try vorrat(ablage, material: material, ziel: ziel)
        let t = try tresor()

        zugriff.schliessen()
        #expect(zugriff.zustaendig(fuer: material.path) == nil, "zu, obwohl der Klartext im Speicher liegt")
        #expect(zugriff.oeffnen(mit: t, stempel: "s") == .angelegt(1, zielordner: true))
        #expect(zugriff.quelle == .behaelter && zugriff.zustaendig(fuer: material.path) == eintrag)
        let gelesen = try Ordnerzugriff.nutzlastLesen(try t.oeffnen(kopf: try behaelterKopf(ablage)))
        #expect(gelesen.eintraege == zugriff.eintraege && gelesen.zielordner == ziel.path)

        // Ohne alles: angelegt, aber nichts zu melden.
        let leerOrdner = try ordner("leer")
        defer { aufraeumen(leerOrdner) }
        let leer = Ordnerzugriff(ablage: Ablage(ordner: leerOrdner))
        leer.schliessen()
        #expect(leer.oeffnen(mit: t, stempel: "s") == .angelegt(0, zielordner: false))
    }

    @Test("Lässt sich der Behälter nicht schreiben, bleibt nichts im Klartext: Der Vorrat gilt für die Sitzung, ungesichert")
    func schreibenScheitert() throws {
        let ablageOrdner = try ordner("ablage-zu")
        let material = try ordner("material")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ablageOrdner.path)
            aufraeumen(ablageOrdner, material)
        }
        let ablage = Ablage(ordner: ablageOrdner)
        let zugriff = Ordnerzugriff(ablage: ablage)
        let eintrag = try zugriff.merken(material)
        let t = try tresor()
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: ablageOrdner.path)

        // Der Behälter entsteht, hinlegen geht nicht — der Übergang bricht vor der Marke ab, nichts ändert sich.
        #expect(throws: (any Error).self) { try ablage.lesezeichenSchreiben(try zugriff.behaelter(unter: t)) }
        #expect(zugriff.quelle == .einstellungen && zugriff.zustaendig(fuer: material.path) == eintrag)
        #expect(!FileManager.default.fileExists(atPath: ablage.lesezeichen.path))

        zugriff.schliessen()
        guard case .ungesichert = zugriff.oeffnen(mit: t, stempel: "s") else {
            Issue.record("erwartet: ungesichert")
            return
        }
        #expect(zugriff.quelle == .behaelter && zugriff.ungesichert != nil, "kein Rückfall in den Klartext")
        #expect(zugriff.zustaendig(fuer: material.path) == eintrag, "gilt für die Sitzung")

        // Im Behälter-Zustand: Das Merken gilt für die Sitzung, die Störung wird gemeldet.
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ablageOrdner.path)
        zugriff.zielordner = material.path
        #expect(zugriff.ungesichert == nil, "der nächste Anlass holt nach")
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: ablageOrdner.path)
        var gemeldet: [String] = []
        zugriff.melden = { text, _ in gemeldet.append(text) }
        let zweites = try ordner("zweites")
        defer { aufraeumen(zweites) }
        let zweiterEintrag = try zugriff.merken(zweites)
        #expect(zugriff.zustaendig(fuer: zweites.path) == zweiterEintrag, "gilt für die Sitzung")
        #expect(gemeldet.count == 1 && gemeldet[0].contains("nicht versiegelt sichern"))
    }

    /// Einstellungen im Speicher — kein Prüflauf hinterlässt eine Datei unter `~/Library/Preferences`.
    private final class Einstellungsattrappe: Einstellungsspeicher, @unchecked Sendable {
        var werte: [String: Any] = [:]
        func object(forKey defaultName: String) -> Any? { werte[defaultName] }
        func dictionary(forKey defaultName: String) -> [String: Any]? { werte[defaultName] as? [String: Any] }
        func string(forKey defaultName: String) -> String? { werte[defaultName] as? String }
        func set(_ value: Any?, forKey defaultName: String) { werte[defaultName] = value }
        func removeObject(forKey defaultName: String) { werte.removeValue(forKey: defaultName) }
    }

    @Test("Mit Einstellungen: Der Klartext-Vorrat steht dort, verschwindet beim Versiegeln und kommt beim Entsiegeln zurück")
    func einstellungen() throws {
        let ablageOrdner = try ordner("ablage")
        let ziel = try ordner("ziel")
        let material = try ordner("material")
        let einstellungen = Einstellungsattrappe()
        defer { aufraeumen(ablageOrdner, ziel, material) }
        let ablage = Ablage(ordner: ablageOrdner)
        let zugriff = Ordnerzugriff(ablage: ablage, einstellungen: einstellungen)
        let eintrag = try zugriff.merken(material)
        zugriff.zielordner = ziel.path
        #expect(einstellungen.dictionary(forKey: "unterrichtsplanung.lesezeichen")?.keys.sorted() == [eintrag])
        #expect(einstellungen.string(forKey: Einstellungen.Schluessel.autoexportOrdner) == ziel.path)

        // Ein zweiter Zugriff liest die Einstellungen — wie nach einem Neustart im Klartext.
        let neustart = Ordnerzugriff(ablage: ablage, einstellungen: einstellungen)
        #expect(neustart.eintraege == zugriff.eintraege && neustart.zielordner == ziel.path)

        let t = try tresor()
        try versiegeln(zugriff, ablage, unter: t)
        #expect(einstellungen.dictionary(forKey: "unterrichtsplanung.lesezeichen") == nil, "kein Lesezeichen im Klartext")
        #expect(einstellungen.string(forKey: Einstellungen.Schluessel.autoexportOrdner) == nil, "kein Pfad im Klartext")
        try zugriff.merken(ziel)
        #expect(einstellungen.dictionary(forKey: "unterrichtsplanung.lesezeichen") == nil, "auch später nicht")

        // Aufheben: Vorbereiten legt den Vorrat in die Einstellungen, solange der Behälter noch gilt; Verwerfen leert sie wieder.
        zugriff.entsiegelnVorbereiten()
        #expect(einstellungen.dictionary(forKey: "unterrichtsplanung.lesezeichen")?.count == 2 && zugriff.quelle == .behaelter)
        zugriff.entsiegelnVerwerfen()
        #expect(einstellungen.dictionary(forKey: "unterrichtsplanung.lesezeichen") == nil)
        entsiegeln(zugriff, ablage)
        #expect(einstellungen.dictionary(forKey: "unterrichtsplanung.lesezeichen")?.count == 2)
        #expect(einstellungen.string(forKey: Einstellungen.Schluessel.autoexportOrdner) == ziel.path)

        // Der erste Start dieser Fassung: aus den Einstellungen in den Behälter, die Einstellungen leer.
        let dritter = Ordnerzugriff(ablage: ablage, einstellungen: einstellungen)
        dritter.schliessen()
        #expect(dritter.oeffnen(mit: t, stempel: "s") == .angelegt(2, zielordner: true))
        #expect(einstellungen.dictionary(forKey: "unterrichtsplanung.lesezeichen") == nil)
        #expect(einstellungen.string(forKey: Einstellungen.Schluessel.autoexportOrdner) == nil)
        #expect(dritter.zielordner == ziel.path && dritter.eintraege == zugriff.eintraege)
    }

    @Test("R100-W1-03: Nach dem Neubeginn steht der Vorrat aus den Einstellungen — was der beiseitegelegte Behälter trug, kommt nicht in den Klartext")
    func neubeginnOhneAltenVorrat() throws {
        let ablageOrdner = try ordner("neubeginn")
        let material = try ordner("material-alt")
        let anderes = try ordner("material-neu")
        let zielAlt = try ordner("ziel-alt")
        let einstellungen = Einstellungsattrappe()
        defer { aufraeumen(ablageOrdner, material, anderes, zielAlt) }
        let ablage = Ablage(ordner: ablageOrdner)
        let zugriff = Ordnerzugriff(ablage: ablage, einstellungen: einstellungen)
        let alt = try zugriff.merken(material)
        zugriff.zielordner = zielAlt.path
        let t = try tresor()
        zugriff.schliessen()
        #expect(zugriff.oeffnen(mit: t, stempel: "s") == .angelegt(1, zielordner: true))
        #expect(einstellungen.dictionary(forKey: "unterrichtsplanung.lesezeichen") == nil, "versiegelt, nichts im Klartext")
        #expect(einstellungen.string(forKey: Einstellungen.Schluessel.autoexportOrdner) == nil, "auch kein Zielordner")
        // Wie der Speicher: Die Planung aus einer neueren Fassung schließt den Vorrat (gemessen 28.11.2026: der Behälter
        // war schon offen), der Neubeginn öffnet ihn neben der neuen Klartext-Planung.
        zugriff.schliessen()
        zugriff.klartextOeffnen()
        #expect(zugriff.quelle == .einstellungen && zugriff.eintraege[alt] == nil, "der alte Vorrat ist fort")
        #expect(zugriff.zielordner.isEmpty, "der alte Zielordner auch (Z-E1430-02)")
        let neu = try zugriff.merken(anderes)
        let gespeichert = (einstellungen.dictionary(forKey: "unterrichtsplanung.lesezeichen") ?? [:]).keys.sorted()
        #expect(gespeichert == [neu], "nur das neue Lesezeichen im Klartext, nicht das der beiseitegelegten Planung")
        #expect(einstellungen.string(forKey: Einstellungen.Schluessel.autoexportOrdner) == nil,
                "der Zielordner der beiseitegelegten Planung kommt nicht in den Klartext")
    }

    // ── Der Speicher hinter versiegelter Ablage ─────────────────────

    private func planung() throws -> Planung {
        var p = Planung.leer(titel: "Versiegelt", start: try #require(Tag(iso: "2026-08-03")), wochen: 4,
                             basis: "", klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                             fachfarben: [:])
        p.eintraege = [Vorhaben(id: "e-1", klasseId: p.klassen[0].id, woche: 1, titel: "Bits",
                                text: "", erledigt: false, materialien: [], links: [])]
        return p
    }

    @Test("H12 (E1739): Lesezeichen aus einer neueren Fassung — das Abweisen sagt keinen Neustart zu")
    func neuereFassungOhneNeustart() async throws {
        let ablageOrdner = try ordner("neuere-fassung")
        defer { aufraeumen(ablageOrdner) }
        let ablage = Ablage(ordner: ablageOrdner)
        let erster = Planungsspeicher(ablage: ablage)
        erster.planung = try planung()
        _ = try erster.verschluesselungVorbereiten(passphrase: passphrase)
        _ = erster.verschluesselungEinschalten()
        let tresor = try #require(erster.tresor)
        let gueltig = String(decoding: try tresor.versiegeln(try Ordnerzugriff.nutzlast(eintraege: [:], zielordner: ""),
                                                             inhalt: .lesezeichen, ziel: .ablage), as: UTF8.self)
        let neuer = gueltig.replacingOccurrences(of: "\"version\":\(Tresor.version),",
                                                 with: "\"version\":\(Tresor.version + 1),")
        #expect(neuer != gueltig, "die Fassung steht, wo sie erwartet wird")
        try Data(neuer.utf8).write(to: ablage.lesezeichen)

        let zweiter = Planungsspeicher(ablage: ablage)
        zweiter.starten()
        await zweiter.entsperren(passphrase: passphrase)
        #expect(zweiter.zugriff.sperrgrund != nil && zweiter.zugriff.sperreAusNeuererFassung)
        // Die Meldung nach dem Öffnen der Lesezeichen sagt keinen Neustart zu, im ganzen Wortlaut (Q2, E1783), mit dem
        // Aufheben (U2, E1816).
        let gesperrt = "Der Behälter der Lesezeichen bleibt unangetastet: Der Behälter stammt aus einer neueren Fassung "
            + "(\(Tresor.version + 1)) und bleibt unangetastet — bitte die App aktualisieren. Die App öffnet keine "
            + "Materialien außerhalb ihres Containers und schreibt keine Sicherungskopie. Nach dem Aufheben der "
            + "Verschlüsselung lassen sich Ordner wieder wählen, aber die App kennt die im Behälter gemerkten Ordner "
            + "dann nicht mehr."
        #expect(zweiter.meldungen.contains { $0.text == gesperrt },
                Comment(rawValue: zweiter.meldungen.map(\.text).joined(separator: "\n")))
        let ergebnis = try zweiter.passphraseAendern(alt: passphrase, neu: "Ein anderer Satz, den man auch behält")
        guard case .zurueckgenommen(let grund) = ergebnis.ablage else {
            Issue.record("erwartet abgewiesen, war \(ergebnis.ablage)")
            return
        }
        #expect(grund.hasPrefix("die Lesezeichen sind gerade nicht lesbar: ") && !grund.contains("Neustart"),
                Comment(rawValue: grund))
        // Die Abweisung im ganzen Wortlaut: Der Grund trägt einen Doppelpunkt und folgt als eigener Satz (R15, E1748).
        let fassung = Tresor.version + 1
        #expect(zweiter.meldungen.contains { $0.text == "Passphrase nicht geändert. Die Lesezeichen sind gerade nicht "
                    + "lesbar: Der Behälter stammt aus einer neueren Fassung (\(fassung)) und bleibt unangetastet — bitte "
                    + "die App aktualisieren. Die Planung bleibt, wie sie war." },
                Comment(rawValue: zweiter.meldungen.map(\.text).joined(separator: " | ")))
        // Ebenso der Zielordner, der sich nicht merken lässt — ohne Neustart (H12, E1739; Z-BO7H-04).
        zweiter.autoexportZielSetzen("/Unterricht/Sicherung")
        #expect(zweiter.meldungen.last?.text == "Der Zielordner lässt sich gerade nicht merken. Die Lesezeichen sind "
                + "gesperrt: Der Behälter stammt aus einer neueren Fassung (\(fassung)) und bleibt unangetastet — bitte die "
                + "App aktualisieren.", Comment(rawValue: zweiter.meldungen.last?.text ?? "keine"))

        // Das Aufheben beendet die Sperre (U2, E1816; gemessen): Der Behälter liegt, wie er lag, die App kennt die
        // gemerkten Ordner nicht mehr, und ein Zielordner lässt sich wieder merken.
        let ziel = try ordner("neuere-fassung-ziel")
        defer { aufraeumen(ziel) }
        guard case .geschrieben = zweiter.verschluesselungAufheben().ablage else {
            Issue.record("erwartet aufgehoben — \(zweiter.meldungen.map(\.text))")
            return
        }
        #expect(zweiter.zugriff.sperrgrund == nil && zweiter.zugriff.eintraege.isEmpty)
        #expect(try Data(contentsOf: ablage.lesezeichen) == Data(neuer.utf8), "der Behälter liegt, wie er lag")
        let vorDemZiel = zweiter.meldungen.count
        zweiter.autoexportZielSetzen(ziel.path)
        #expect(zweiter.meldungen.count == vorDemZiel && zweiter.autoexportOrdner == ziel.path,
                Comment(rawValue: zweiter.meldungen.map(\.text).joined(separator: "\n")))
        // Wieder eingeschaltet: Der Behälter geht als Kopie beiseite, und die Meldung sagt nicht zugleich, er bleibe
        // unangetastet (E1814, wie bei den Sitzplänen).
        let vorDemEinschalten = zweiter.meldungen.count
        _ = try zweiter.verschluesselungVorbereiten(passphrase: passphrase)
        _ = zweiter.verschluesselungEinschalten()
        let kopieOderNil = try FileManager.default.contentsOfDirectory(atPath: ablageOrdner.path)
            .first { $0.hasPrefix("lesezeichen-beschaedigt-") }
        let kopie = try #require(kopieOderNil)
        let danach = zweiter.meldungen.dropFirst(vorDemEinschalten).map(\.text)
        #expect(danach.contains("Der bisherige Behälter der Lesezeichen ließ sich nicht lesen (aus einer neueren Fassung "
                                + "der App). Der Behälter liegt als „\(kopie)“ neben der Planung. Die App kennt die darin "
                                + "gemerkten Ordner nicht mehr."), Comment(rawValue: danach.joined(separator: "\n")))
        #expect(!danach.contains { $0.contains("bleibt unangetastet") }, Comment(rawValue: danach.joined(separator: "\n")))
    }

    @Test("S3, U0–U2, U6 (E1806, E1814–E1816, E1820): Ein unlesbarer Behälter — Meldung, Fehlertext, Zielordner und Abweisung nennen die Wege eines späteren Starts, Meldung und Fehlertext auch das Aufheben, und das Aufheben gelingt")
    func unlesbarerBehaelterOhneZusage() async throws {
        let ablageOrdner = try ordner("unlesbar-meldung")
        defer { aufraeumen(ablageOrdner) }
        let ablage = Ablage(ordner: ablageOrdner)
        let erster = Planungsspeicher(ablage: ablage)
        erster.planung = try planung()
        _ = try erster.verschluesselungVorbereiten(passphrase: passphrase)
        _ = erster.verschluesselungEinschalten()
        let tresor = try #require(erster.tresor)
        try tresor.versiegeln(try Ordnerzugriff.nutzlast(eintraege: [:], zielordner: ""), inhalt: .lesezeichen,
                              ziel: .ablage).write(to: ablage.lesezeichen)

        let zweiter = Planungsspeicher(ablage: ablage)
        zweiter.starten()
        // Erst nach dem Start unlesbar: Das Öffnen nach dem Entsperren endet in `.unlesbar`, nicht in einer neueren
        // Fassung — der Zweig der Meldung, der von einem späteren Start spricht.
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: ablage.lesezeichen.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: ablage.lesezeichen.path) }
        await zweiter.entsperren(passphrase: passphrase)
        #expect(zweiter.zugriff.sperrgrund != nil && !zweiter.zugriff.sperreAusNeuererFassung)
        // Der ganze Satz (U6, E1820), mit dem Grund, den die App selbst auf Deutsch setzt (`Ablage.grund(errno:)`), und
        // dem Aufheben (U2, E1816).
        let grund = "„lesezeichen.json“ ließ sich nicht öffnen (keine Berechtigung)."
        let aufheben = " Nach dem Aufheben der Verschlüsselung lassen sich Ordner wieder wählen, aber die App kennt die im "
            + "Behälter gemerkten Ordner dann nicht mehr."
        let satz = "Der Behälter der Lesezeichen bleibt unangetastet: \(grund) Bis die App den Behälter bei einem "
            + "späteren Start lesen oder beiseitelegen kann, öffnet sie keine Materialien außerhalb ihres Containers und "
            + "schreibt keine Sicherungskopie." + aufheben
        let texte = zweiter.meldungen.map(\.text)
        #expect(texte.contains(satz), Comment(rawValue: texte.joined(separator: "\n")))
        #expect(!texte.contains { $0.contains("beim nächsten Start lesen kann") }, "die alte Zusage ist fort")
        // Der Fehlertext beim Merken eines Orts nennt dieselben Wege wie die Einstellungen (U1, E1815).
        #expect(throws: Ordnerzugriff.Fehler.self) { try zweiter.zugriff.merken(ablageOrdner) }
        do { _ = try zweiter.zugriff.merken(ablageOrdner) } catch let fehler as Ordnerzugriff.Fehler {
            #expect(fehler.text == "Die Lesezeichen sind gerade nicht verfügbar: \(grund) Die App kann den Behälter der "
                    + "Lesezeichen erst bei einem späteren Start lesen oder beiseitelegen." + aufheben,
                    Comment(rawValue: fehler.text))
        }
        // Der Zielordner: statt der Bitte, neu zu starten, die Wege eines späteren Starts (E1814).
        zweiter.autoexportZielSetzen("/Unterricht/Sicherung")
        #expect(zweiter.meldungen.last?.text == "Der Zielordner lässt sich gerade nicht merken. Die Lesezeichen sind "
                + "gesperrt: \(grund) Die App kann den Behälter der Lesezeichen erst bei einem späteren Start lesen oder "
                + "beiseitelegen.", Comment(rawValue: zweiter.meldungen.last?.text ?? "keine"))
        // Das Abweisen beim Ändern der Passphrase sagt, wann es wieder geht (E1822).
        _ = try zweiter.passphraseAendern(alt: passphrase, neu: "Ein anderer Satz, den man auch behält")
        #expect(zweiter.meldungen.last?.text == "Passphrase nicht geändert. Die Lesezeichen sind gerade nicht lesbar: "
                + "\(grund) Bitte erneut versuchen, sobald ein späterer Start den Behälter der Lesezeichen gelesen oder "
                + "beiseitegelegt hat. Die Planung bleibt, wie sie war.",
                Comment(rawValue: zweiter.meldungen.last?.text ?? "keine"))
        // Auch hier beendet das Aufheben die Sperre (U2, E1816; ZR-BO9V-05): Die Sperre ist fort, der Behälter bleibt
        // liegen, und ein Zielordner lässt sich wieder merken.
        guard case .geschrieben = zweiter.verschluesselungAufheben().ablage else {
            Issue.record("erwartet aufgehoben — \(zweiter.meldungen.map(\.text))")
            return
        }
        #expect(zweiter.zugriff.sperrgrund == nil && zweiter.zugriff.eintraege.isEmpty)
        #expect(FileManager.default.fileExists(atPath: ablage.lesezeichen.path), "der Behälter liegt noch")
        let ziel = try ordner("unlesbar-ziel")
        defer { aufraeumen(ziel) }
        let vorDemZiel = zweiter.meldungen.count
        zweiter.autoexportZielSetzen(ziel.path)
        #expect(zweiter.meldungen.count == vorDemZiel && zweiter.autoexportOrdner == ziel.path,
                Comment(rawValue: zweiter.meldungen.map(\.text).joined(separator: "\n")))
    }

    @Test("Start hinter versiegelter Ablage: zu bis zum Entsperren, dann aus dem Behälter — ohne Nachwahl")
    func startGesperrt() async throws {
        let ablageOrdner = try ordner("ablage")
        let ziel = try ordner("ziel")
        defer { aufraeumen(ablageOrdner, ziel) }
        // Einrichten: Planung, Zielordner samt Lesezeichen, Verschlüsselung an.
        let erster = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        erster.planung = try planung()
        erster.autoexportZielSetzen(ziel.path)
        _ = try erster.verschluesselungVorbereiten(passphrase: passphrase)
        #expect(erster.verschluesselungEinschalten().lesezeichen == .erledigt)
        let lesezeichenVorher = erster.zugriff.eintraege
        #expect(!lesezeichenVorher.isEmpty)

        // Neuer Prozessstart nachgestellt: Ein zweiter Speicher an derselben Ablage kennt nichts.
        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        zweiter.nachwahlProbe = true
        let uhr = Stelluhr()
        zweiter.takt = uhr
        defer { uhr.abraeumen() }
        zweiter.starten()
        #expect(zweiter.verschluesselungsstand == .gesperrt)
        #expect(zweiter.zugriff.quelle == .zu)
        #expect(zweiter.autoexportOrdner.isEmpty, "vor dem Entsperren kein Zielordner")
        #expect(zweiter.zugriff.zustaendig(fuer: ziel.path) == nil)
        #expect(zweiter.ausstehendeFreigaben.isEmpty, "nichts fragt vor dem Entsperren nach einem Ort")

        await zweiter.entsperren(passphrase: passphrase)
        // Was ohne Frist ansteht, läuft (etwa Vorgemerktes nach dem Blatt „Planung entsperren“) — geprüft vor und nach jedem Ereignis.
        let gesagt = await uhr.vorruecken(bis: {
            zweiter.meldungen.contains { $0.art == .warnung }
        }, hoechstens: .zero)
        #expect(!gesagt, "auch nicht kurz gewarnt")
        #expect(zweiter.verschluesselungsstand == .an && zweiter.planung?.titel == "Versiegelt")
        #expect(zweiter.zugriff.quelle == .behaelter)
        #expect(zweiter.autoexportOrdner == ziel.path, "der Zielordner kommt aus dem Behälter")
        #expect(zweiter.zugriff.eintraege == lesezeichenVorher, "die Lesezeichen Byte für Byte")
        #expect(zweiter.zugriff.zustaendig(fuer: ziel.path) != nil)
        #expect(zweiter.ausstehendeFreigaben.isEmpty, "keine Nachwahl: Alles liegt im Behälter")
        #expect(!zweiter.meldungen.contains { $0.art == .warnung }, "nichts zu warnen")

        // Aufheben und wieder einschalten: Die Lesezeichen gehen mit — hin und zurück.
        zweiter.verschluesselungAufheben()
        #expect(zweiter.zugriff.quelle == .einstellungen && zweiter.zugriff.eintraege == lesezeichenVorher)
        _ = try zweiter.verschluesselungVorbereiten(passphrase: passphrase)
        #expect(zweiter.verschluesselungEinschalten().lesezeichen == .erledigt)
        #expect(zweiter.zugriff.quelle == .behaelter && zweiter.zugriff.eintraege == lesezeichenVorher)
    }

    @Test("Der erste Start dieser Fassung hinter versiegelter Ablage: Der Klartext-Vorrat zieht in den Behälter")
    func startMitKlartextVorrat() async throws {
        let ablageOrdner = try ordner("ablage")
        let ziel = try ordner("ziel")
        defer { aufraeumen(ablageOrdner, ziel) }
        let erster = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        erster.planung = try planung()
        _ = try erster.verschluesselungVorbereiten(passphrase: passphrase)
        erster.verschluesselungEinschalten()
        // Wie eine ältere Fassung: Ablage versiegelt, Lesezeichen noch im Klartext, kein Behälter.
        Ablage(ordner: ablageOrdner).lesezeichenEntfernen()

        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        zweiter.nachwahlProbe = true
        // Der Klartext-Vorrat, wie ihn die Einstellungen trügen — im Prüflauf im Speicher.
        try zweiter.zugriff.merken(ziel)
        zweiter.zugriff.zielordner = ziel.path
        zweiter.starten()
        #expect(zweiter.zugriff.quelle == .zu && zweiter.autoexportOrdner.isEmpty)

        await zweiter.entsperren(passphrase: passphrase)
        #expect(zweiter.zugriff.quelle == .behaelter && zweiter.autoexportOrdner == ziel.path)
        #expect(FileManager.default.fileExists(atPath: Ablage(ordner: ablageOrdner).lesezeichen.path))
        #expect(zweiter.meldungen.contains { $0.text.contains("liegen jetzt versiegelt") && $0.art == .hinweis })
        #expect(zweiter.ausstehendeFreigaben.isEmpty)
    }

    @Test("Ein Ort, den die Wahl schon gemerkt hat, bekommt kein zweites Lesezeichen")
    func lesezeichenNurEinmal() throws {
        let ablageOrdner = try ordner("ablage")
        let ziel = try ordner("ziel")
        let weiterer = try ordner("weiterer")
        defer { aufraeumen(ablageOrdner, ziel, weiterer) }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        s.planung = try planung()
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        s.verschluesselungEinschalten()
        #expect(s.zugriff.quelle == .behaelter)
        let behaelter = Ablage(ordner: ablageOrdner).lesezeichen

        // Die Wahl über den Dialog merkt den Ort — nachgestellt; danach legt
        // niemand ein zweites Lesezeichen an, und der Behälter bleibt Byte für Byte.
        try s.zugriff.merken(ziel)
        s.autoexportZielSetzen(ziel.path)
        let vorher = try Data(contentsOf: behaelter)
        let eintraege = s.zugriff.eintraege
        s.sicherung.lesezeichenAblegen(ziel)
        #expect(s.zugriff.eintraege == eintraege)
        #expect(try Data(contentsOf: behaelter) == vorher, "kein zweites Versiegeln")

        // Ein Ort ohne Lesezeichen bekommt seines.
        s.sicherung.lesezeichenAblegen(weiterer)
        #expect(s.zugriff.zustaendig(fuer: weiterer.path) != nil)
        #expect(try Data(contentsOf: behaelter) != vorher)
    }

    @Test("Ein beschädigter Behälter beim Start wird benannt und beiseitegelegt; die Planung öffnet trotzdem")
    func startMitBeschaedigtemBehaelter() async throws {
        let ablageOrdner = try ordner("ablage")
        defer { aufraeumen(ablageOrdner) }
        let erster = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        erster.planung = try planung()
        _ = try erster.verschluesselungVorbereiten(passphrase: passphrase)
        erster.verschluesselungEinschalten()
        try Data("Unsinn".utf8).write(to: Ablage(ordner: ablageOrdner).lesezeichen)

        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        zweiter.starten()
        await zweiter.entsperren(passphrase: passphrase)
        #expect(zweiter.planung?.titel == "Versiegelt" && zweiter.zugriff.quelle == .behaelter)
        let warnung = try #require(zweiter.meldungen.first { $0.text.hasPrefix("Die Lesezeichen ließen sich nicht öffnen (") })
        #expect(warnung.art == .warnung && warnung.text.contains("lesezeichen-beschaedigt-"))
        let rettungen = try FileManager.default.contentsOfDirectory(atPath: ablageOrdner.path)
            .filter { $0.hasPrefix("lesezeichen-beschaedigt-") }
        #expect(rettungen.count == 1)
    }
}
