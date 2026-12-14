// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

private typealias Tag = Unterrichtsplanung.Tag

// ── Lade- und Rettungswege der verschlüsselten Ablage (v101, BM2; E1456, V2 a) ──────────────────────
// Zwei Regeln nach der externen Review vom 28.11.2026: Jeder Weg, der die Fassung davor als Planung laden würde, geht
// durch dieselbe Prüfung (`fassungDavorPruefen`); Nebendateien fasst die App erst an, wenn die Ablage offen ist.
// Gemessen am 28.11.2026 an v100 (F100-01 Fall A und B, F100-02 Fall D), hier als Prüfungen.

@Suite("Ladewege: Fassung davor und Nebendateien (F100-01, F100-02, F100-04 B)")
@MainActor
struct LadewegePruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    /// Die Einstellungen im Speicher: Ein Prüflauf hat keinen Merkerspeicher (`Ablage.merkerVorgabe`).
    private final class Merkerattrappe: Merkerspeicher, @unchecked Sendable {
        private let sperre = NSLock()
        private var werte: [String: Any] = [:]
        func string(forKey schluessel: String) -> String? { sperre.withLock { werte[schluessel] as? String } }
        func set(_ wert: Any?, forKey schluessel: String) { sperre.withLock { werte[schluessel] = wert } }
        func removeObject(forKey schluessel: String) { sperre.withLock { werte[schluessel] = nil } }
    }

    private let passphrase = "Ein Satz, den man behält"

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "ladewege-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func klartext(_ titel: String) throws -> Data {
        try Planungsdatei.schreiben(Planung.leer(titel: titel, start: try #require(Tag(iso: "2026-08-10")), wochen: 6,
                                                 basis: "", klassen: Standardkurse.aufbauen([("X1", "Mathe")]),
                                                 fachfarben: [:]))
    }

    /// „Echt“ angelegt, verschlüsselt, als „Echt 2“ gesichert — danach liegt eine versiegelte Fassung davor. Dazu
    /// versiegelte Sitzpläne (leer, aber gültig) unter dem Schlüssel der Ablage.
    private func eingerichtet(_ o: URL, _ merker: Merkerattrappe?) throws -> Planungsspeicher {
        let s = Planungsspeicher(ablage: Ablage(ordner: o, merker: merker))
        s.starten()
        s.neuePlanung(titel: "Echt", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G6a", "Informatik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [])
        s.jetztSichern()
        try s.pruefverschluesselung(passphrase)
        #expect(s.aendern("Titel ändern") { $0.titel = "Echt 2" })
        s.jetztSichern()
        let tresor = try #require(s.tresor)
        try tresor.versiegeln(try Sitzplandatei.schreiben([:]), inhalt: .sitzplaene, ziel: .ablage)
            .write(to: s.sicherung.ablage.sitzplaene, options: [.atomic])
        return s
    }

    private func namen(_ o: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: o.path).sorted()
    }

    private func behaelter(_ url: URL) throws -> Bool { Tresor.istBehaelter(try Data(contentsOf: url)) }

    @Test("RS-E12 (R100-W1-09): Unlesbare planung.json und ein nicht lesbarer Kopf der Fassung davor — der Startbildschirm zeigt nicht „Planung aus einer neueren Fassung“, „Neue Planung“ öffnet, beide Dateien bleiben liegen; als neuere Fassung gilt allein eine höhere Fassungsnummer; passt bei lesbarem Kopf keine Wicklung, geht „Neue Planung“ nach „Abbrechen“ (E1425, E1929; Z-BP3C-01, Z-BP3C-02)",
          arguments: ["ohne-wicklungen", "ohne-version", "ohne-kennung", "version-text", "wicklungen-text", "verfahren-fremd",
                      "ohne-nonce", "ohne-daten", "ohne-inhalt", "version-99", "wicklungen-leer", "wicklung-fremd"], [true, false])
    func rsE12KopfDerFassungDavorUnlesbar(_ art: String, _ mitMerker: Bool) throws {
        let o = try ordner("rs-e12-" + art)
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = mitMerker ? Merkerattrappe() : nil
        let s = try eingerichtet(o, merker)
        let vorher = o.appending(component: "planung-vorher.json")
        var kopf = try #require(try JSONSerialization.jsonObject(with: try Data(contentsOf: vorher)) as? [String: Any])
        switch art {
        case "ohne-wicklungen": kopf["wicklungen"] = nil
        case "ohne-version": kopf["version"] = nil
        case "ohne-kennung": kopf["schluesselkennung"] = nil
        case "version-text": kopf["version"] = "eins"
        case "wicklungen-text": kopf["wicklungen"] = "x"
        case "verfahren-fremd": kopf["verfahren"] = "fremd"
        case "ohne-nonce": kopf["nonce"] = nil
        case "ohne-daten": kopf["daten"] = nil
        case "ohne-inhalt": kopf["inhalt"] = nil
        case "wicklungen-leer": kopf["wicklungen"] = [Any]()
        case "wicklung-fremd": kopf["wicklungen"] = [["art": "fremd", "daten": "AAAA"]]
        default: kopf["version"] = 99
        }
        let beschaedigt = try JSONSerialization.data(withJSONObject: kopf)
        #expect(Tresor.istBehaelter(beschaedigt), "die Fassung davor gilt weiter als Behälter — sonst prüfte der Fall nichts")
        try beschaedigt.write(to: vorher, options: [.atomic])
        let unlesbar = Data("kaputt{".utf8)
        try unlesbar.write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = Planungsspeicher(ablage: Ablage(ordner: o, merker: merker))
        n.starten()
        let texte = n.meldungen.map(\.text)
        if art == "version-99" {
            // Der Gegenfall: Die Fassung davor trägt wirklich eine höhere Fassungsnummer — dann, und nur dann, sagt der
            // Startbildschirm „Planung aus einer neueren Fassung“.
            #expect(n.ausNeuererFassung && n.offenerDialog == nil, "\(texte)")
        } else if ["wicklungen-leer", "wicklung-fremd"].contains(art) {
            // Z-BP3C-02: Der Kopf ist lesbar, aber keine Wicklung passt zu einer Passphrase — das Blatt „Entsperren“
            // öffnet. Der Ausweg bleibt: Nach „Abbrechen“ geht „Neue Planung“ (E1386), und nichts ist angefasst.
            #expect(!n.ausNeuererFassung && n.entsperrungOffen && n.offenerDialog == .entsperren, "\(texte)")
            n.entsperrungAbbrechen()
            #expect(!n.ausNeuererFassung && n.neubeginnMoeglich, "nach „Abbrechen“ geht „Neue Planung“ — \(n.meldungen.map(\.text))")
        } else {
            #expect(!n.ausNeuererFassung, "kein „Planung aus einer neueren Fassung“ — \(texte)")
            #expect(n.verschluesselungsstand != .gesperrt && !n.entsperrungOffen, "nichts zu entsperren — \(texte)")
            #expect(n.offenerDialog == .neuePlanung, "„Neue Planung“ öffnet (E1386) — \(texte)")
            #expect(texte.contains { $0.contains("Auch die Fassung davor ist beschädigt.") }, "\(texte)")
        }
        #expect(n.planung == nil)
        #expect(try Data(contentsOf: n.sicherung.ablage.datei) == unlesbar, "der unlesbare Stand bleibt liegen")
        #expect(try Data(contentsOf: vorher) == beschaedigt, "die Fassung davor bleibt liegen")
        // Z-BP3C-01: Die versiegelten Sitzpläne liegen, wie sie lagen — wie bei den Nachbarn (BM2-02, F100-01 B).
        #expect(try behaelter(n.sicherung.ablage.sitzplaene) && !namen(o).contains { $0.hasPrefix("sitzplaene-fremd") })
    }

    @Test("F100-01 A: Unlesbare planung.json ohne Merker, versiegelte Fassung davor — erst entsperren, dann retten; Sitzpläne unberührt")
    func unlesbarOhneMerker() async throws {
        let o = try ordner("ohne-merker")
        defer { try? FileManager.default.removeItem(at: o) }
        let s = try eingerichtet(o, nil)
        try Data("kaputt{".utf8).write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = Planungsspeicher(ablage: Ablage(ordner: o, merker: nil))
        n.starten()
        #expect(n.verschluesselungsstand == .gesperrt && n.entsperrungOffen, "\(n.meldungen.map(\.text))")
        #expect(n.offenerDialog != .neuePlanung)
        #expect(try behaelter(n.sicherung.ablage.sitzplaene), "die versiegelten Sitzpläne liegen, wie sie lagen")
        #expect(try !namen(o).contains { $0.hasPrefix("sitzplaene-fremd") })
        await n.entsperren(passphrase: passphrase)
        await n.sicherung.entprelltJetzt()  // der gerettete Stand geht über die Sicherungsfolge
        #expect(n.planung?.titel == "Echt", "die Fassung davor — \(n.meldungen.map(\.text))")
        #expect(n.verschluesselungsstand == .an)
        #expect(try behaelter(n.sicherung.ablage.datei), "wieder versiegelt hingelegt")
        #expect(try behaelter(n.sicherung.ablage.sitzplaene) && !namen(o).contains { $0.hasPrefix("sitzplaene-fremd") })
        #expect(try namen(o).contains { $0.hasPrefix("planung-beschaedigt-") }, "der unlesbare Stand liegt als Rettungskopie daneben")
        #expect(n.sitzplaene.quelle == .behaelter, "die Sitzpläne sind unter dem Schlüssel offen (BM2-08)")
        #expect(n.meldungen.contains { $0.text.contains("Der unlesbare Stand liegt als Rettungskopie daneben.") },
                "\(n.meldungen.map(\.text))")
    }

    @Test("BM2-01, E1472: Entsperren abgebrochen, die App neu gestartet — der nächste Start fragt wieder, Stand und Sitzpläne bleiben; nach dem Entsperren die Fassung davor")
    func abgebrochenNeustart() async throws {
        let o = try ordner("abgebrochen")
        defer { try? FileManager.default.removeItem(at: o) }
        _ = try eingerichtet(o, nil)
        try Data("kaputt{".utf8).write(to: Ablage(ordner: o).datei, options: [.atomic])
        let n = Planungsspeicher(ablage: Ablage(ordner: o, merker: nil))
        n.starten()
        #expect(n.entsperrungOffen)
        n.entsperrungAbbrechen()
        let m = Planungsspeicher(ablage: Ablage(ordner: o, merker: nil))
        m.starten()
        // E1472 (R101-W1-01): Der unlesbare Stand liegt noch — auch dieser Start fragt, die Sitzpläne bleiben ein Behälter.
        // Bis zum Nachfassen legte der erste Start den Stand beiseite; der zweite öffnete „Neue Planung“, und die
        // versiegelten Sitzpläne gingen als fremd beiseite (gemessen 28.11.2026, 21:24).
        #expect(m.entsperrungOffen && m.planung == nil, "\(m.meldungen.map(\.text))")
        #expect(try !namen(o).contains { $0.hasPrefix("planung-beschaedigt-") }, "der unlesbare Stand liegt, bis entsperrt ist")
        #expect(try behaelter(m.sicherung.ablage.sitzplaene) && !namen(o).contains { $0.hasPrefix("sitzplaene-fremd") })
        await m.entsperren(passphrase: passphrase)
        // Die Rettung schreibt selbst, ohne einen Anstoß von außen (R101-W1-02).
        #expect(try behaelter(m.sicherung.ablage.datei), "die gerettete Planung liegt versiegelt in der Ablage")
        #expect(m.planung?.titel == "Echt", "\(m.meldungen.map(\.text))")
        #expect(try namen(o).contains { $0.hasPrefix("planung-beschaedigt-") }, "jetzt liegt der unlesbare Stand daneben")
        #expect(try behaelter(m.sicherung.ablage.sitzplaene) && !namen(o).contains { $0.hasPrefix("sitzplaene-fremd") })
    }

    @Test("BM2-02: Unlesbare planung.json ohne Merker und ohne Fassung davor — Sitzpläne bleiben, bis eine Planung angelegt ist")
    func unlesbarOhneFassungDavor() throws {
        let o = try ordner("ohne-alles")
        defer { try? FileManager.default.removeItem(at: o) }
        let s = try eingerichtet(o, nil)
        try Data("kaputt{".utf8).write(to: s.sicherung.ablage.datei, options: [.atomic])
        try FileManager.default.removeItem(at: s.sicherung.ablage.vorherigeFassung)
        let n = Planungsspeicher(ablage: Ablage(ordner: o, merker: nil))
        n.starten()
        #expect(n.planung == nil && n.offenerDialog == .neuePlanung && n.nebendateienAusstehend, "\(n.meldungen.map(\.text))")
        // E1464 (v101): Der beschädigte Weg ohne Fassung davor meldet nur, dass der Stand beiseiteliegt — keine allgemeine
        // Meldung „… schlägt fehl“ (sie kam hier auch vorher nicht; Schutz gegen einen Rückschritt).
        #expect(!n.meldungen.contains { $0.text.contains("Die Autosicherung schlägt fehl") }, "\(n.meldungen.map(\.text))")
        #expect(n.meldungen.contains { $0.text.hasPrefix("Die letzte Autosicherung war unlesbar und wurde als Rettungskopie "
                                                          + "beiseitegelegt.") }, "\(n.meldungen.map(\.text))")
        #expect(try behaelter(n.sicherung.ablage.sitzplaene) && !namen(o).contains { $0.hasPrefix("sitzplaene-fremd") })
        n.neuePlanung(titel: "Neu", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G7b", "Physik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [])
        #expect(n.planung?.titel == "Neu" && !n.sicherung.startsperre && !n.nebendateienAusstehend)
        #expect(try namen(o).contains { $0.hasPrefix("sitzplaene-fremd") })
    }

    @Test("F100-01 B: Behälter ohne Planung (E1398) ohne Fassung davor — Sitzpläne bleiben, bis eine Planung angelegt ist")
    func ohneFassungDavor() throws {
        let o = try ordner("ohne-vorige")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker)
        let tresor = try #require(s.tresor)
        try tresor.versiegeln(try klartext("Fremd"), inhalt: .rohdaten, ziel: .ablage)
            .write(to: s.sicherung.ablage.datei, options: [.atomic])
        try FileManager.default.removeItem(at: s.sicherung.ablage.vorherigeFassung)
        let n = Planungsspeicher(ablage: Ablage(ordner: o, merker: merker))
        n.starten()
        #expect(n.planung == nil && n.offenerDialog == .neuePlanung && n.sicherung.startsperre, "\(n.meldungen.map(\.text))")
        #expect(n.nebendateienAusstehend)
        #expect(try behaelter(n.sicherung.ablage.sitzplaene), "unberührt, solange die Startsperre steht")
        #expect(try !namen(o).contains { $0.hasPrefix("sitzplaene-fremd") })
        #expect(!n.meldungen.contains { $0.text.contains("Die Sitzpläne ließen sich nicht öffnen") }, "\(n.meldungen.map(\.text))")
        // E1464, E1463 (v101): ohne Planung keine allgemeine Meldung „… schlägt fehl. Bitte über „Export“ …“, die Störung
        // bleibt vermerkt; der kurze Satz passt in den Fuß des Blatts „Neue Planungsdatei“.
        #expect(!n.meldungen.contains { $0.text.contains("Die Autosicherung schlägt fehl") }, "\(n.meldungen.map(\.text))")
        #expect(n.sicherung.stoerung == .schreiben, "die Autosicherung bleibt als gestört vermerkt")
        #expect(n.meldungen.contains { $0.text == "Die Autosicherung enthält keine Planung und bleibt unberührt — bitte die Datei prüfen." }, "\(n.meldungen.map(\.text))")
        // Erst die neue Planung macht die Ablage auf — dann gelten die versiegelten Sitzpläne als fremd.
        n.neuePlanung(titel: "Neu", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G7b", "Physik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [])
        #expect(n.planung?.titel == "Neu" && !n.sicherung.startsperre && !n.nebendateienAusstehend)
        #expect(try namen(o).contains { $0.hasPrefix("sitzplaene-fremd") })
    }

    @Test("F100-02: Ein Rohdaten-Behälter als planung-vorher.json wird bei unlesbarer planung.json nie als Planung gerettet")
    func rohdatenAlsFassungDavor() async throws {
        for mitMerker in [true, false] {
            let o = try ordner("rohdaten-\(mitMerker)")
            defer { try? FileManager.default.removeItem(at: o) }
            let merker: Merkerattrappe? = mitMerker ? Merkerattrappe() : nil
            let s = try eingerichtet(o, merker)
            let tresor = try #require(s.tresor)
            try tresor.versiegeln(try klartext("Fremd"), inhalt: .rohdaten, ziel: .ablage)
                .write(to: s.sicherung.ablage.vorherigeFassung, options: [.atomic])
            try Data("kaputt{".utf8).write(to: s.sicherung.ablage.datei, options: [.atomic])
            let n = Planungsspeicher(ablage: Ablage(ordner: o, merker: merker))
            if case .keine = n.fassungDavorPruefen() {} else { Issue.record("ohne Schlüssel: keine erwartet (BM2-07)") }
            n.starten()
            #expect(try behaelter(n.sicherung.ablage.sitzplaene) && !namen(o).contains { $0.hasPrefix("sitzplaene-fremd") },
                    "mit Merker \(mitMerker): die Sitzpläne bleiben unberührt")
            if n.verschluesselungsstand == .gesperrt { await n.entsperren(passphrase: passphrase) }
            #expect(n.planung?.titel != "Fremd", "mit Merker \(mitMerker): \(n.meldungen.map(\.text))")
            #expect(n.planung == nil && n.offenerDialog == .neuePlanung, "mit Merker \(mitMerker)")
            #expect(try Tresor.kopfLesen(Data(contentsOf: n.sicherung.ablage.vorherigeFassung)).inhalt == "rohdaten",
                    "der Behälter bleibt, wie er ist")
        }
    }

    @Test("Die Prüfung der Fassung davor: keine, entsperren, lesbar, Behälter ohne Planung")
    func fassungDavorPruefen() throws {
        let o = try ordner("pruefung")
        defer { try? FileManager.default.removeItem(at: o) }
        let s = try eingerichtet(o, nil)
        guard case .lesbar(let gerettet, _) = s.fassungDavorPruefen() else {
            Issue.record("mit Schlüssel: lesbar erwartet"); return
        }
        #expect(gerettet.titel == "Echt")
        let n = Planungsspeicher(ablage: Ablage(ordner: o, merker: nil))
        guard case .entsperren = n.fassungDavorPruefen() else { Issue.record("ohne Schlüssel: entsperren erwartet"); return }
        let tresor = try #require(s.tresor)
        try tresor.versiegeln(try klartext("Fremd"), inhalt: .rohdaten, ziel: .ablage)
            .write(to: s.sicherung.ablage.vorherigeFassung, options: [.atomic])
        guard case .keine = s.fassungDavorPruefen() else { Issue.record("Rohdaten: keine erwartet"); return }
        try FileManager.default.removeItem(at: s.sicherung.ablage.vorherigeFassung)
        guard case .keine = s.fassungDavorPruefen() else { Issue.record("ohne Datei: keine erwartet"); return }
    }

    @Test("F100-04 B: Ein Aufheben, dessen Generation der Wiederanlauf beiseitelegt — der Merker folgt der Platte")
    func aufhebenBeiseitegelegt() async throws {
        let o = try ordner("beiseite")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker)
        let ablage = s.sicherung.ablage
        #expect(ablage.zuletztVersiegelt)
        let uebergang = Uebergangsdienst(ordner: o)
        #expect(uebergang.vorbereiten(.aufheben, kennung: nil, stempel: "s",
                                      dateien: ["planung.json": .daten(try klartext("Aufgehoben"))]) == nil)
        #expect(uebergang.uebergeben() == nil)
        // Wie unter der Sperre der Folge vor dem Einsetzen gelöscht; dann weicht der Zwilling ab — eingesetzt war nichts.
        ablage.merkerLoeschen()
        #expect(!Ablage(ordner: o, merker: merker).zuletztVersiegelt, "Vorbedingung: gelöscht, wie unter der Sperre der Folge")
        try Data("verändert".utf8).write(to: o.appending(component: "planung.json.uebergang"))
        let n = Planungsspeicher(ablage: Ablage(ordner: o, merker: merker))
        n.starten()
        #expect(n.meldungen.contains { $0.text.contains("Eingesetzt war noch nichts; es gilt der bisherige Stand.") }, "\(n.meldungen.map(\.text))")
        #expect(try behaelter(ablage.datei), "der bisherige, versiegelte Stand gilt")
        #expect(Ablage(ordner: o, merker: merker).zuletztVersiegelt, "der Wiederanlauf gleicht an: wieder ein Behälter")
    }

    @Test("Z-BP3C-01 (E1934): Sind planung.json und der Kopf der Fassung davor beschädigt, bittet keine Meldung um einen Export — es gibt keine Planung dafür; die Störung bleibt vermerkt, alles andere bleibt", arguments: [true, false])
    func zBP3C01KeineExportBitteOhnePlanung(_ mitMerker: Bool) throws {
        let o = try ordner("z-bp3c-01")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = mitMerker ? Merkerattrappe() : nil
        let s = try eingerichtet(o, merker)
        let vorher = o.appending(component: "planung-vorher.json")
        var kopf = try #require(try JSONSerialization.jsonObject(with: try Data(contentsOf: vorher)) as? [String: Any])
        kopf["nonce"] = nil
        try JSONSerialization.data(withJSONObject: kopf).write(to: vorher, options: [.atomic])
        try Data("kaputt{".utf8).write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = Planungsspeicher(ablage: Ablage(ordner: o, merker: merker))
        n.starten()
        let texte = n.meldungen.map(\.text)
        try #require(n.planung == nil && texte.contains { $0.contains("Auch die Fassung davor ist beschädigt.") },
                     "Vorbedingung: die Lage aus dem Befund — \(texte)")
        #expect(!texte.contains { $0.contains("Die Autosicherung schlägt fehl") }, "\(texte)")
        #expect(n.sicherung.stoerung == .schreiben, "die Autosicherung bleibt als gestört vermerkt")
        #expect(n.offenerDialog == .neuePlanung, "„Neue Planung“ öffnet wie zuvor (E1386) — \(texte)")
    }

    @Test("Z-BP3C-01, Nachbarstelle (Vorlage B, V6b): Ist planung.json beschädigt und lässt sich die Fassung davor nach der Freigabe nicht entsiegeln, bittet keine Meldung um einen Export — die Störung bleibt vermerkt, und „Neue Planung“ öffnet")
    func zBP3C01NachbarstelleOhneExportBitte() async throws {
        let o = try ordner("z-bp3c-01-b")
        defer { try? FileManager.default.removeItem(at: o) }
        let s = try eingerichtet(o, nil)
        // Der Kopf der Fassung davor bleibt heil (die Passphrase öffnet die Wicklung), ihre Nutzlast nicht.
        let vorher = o.appending(component: "planung-vorher.json")
        var kopf = try #require(try JSONSerialization.jsonObject(with: try Data(contentsOf: vorher)) as? [String: Any])
        let text = try #require(kopf["daten"] as? String)
        var daten = try #require(Data(base64Encoded: text))
        daten[daten.count / 2] ^= 0x01
        kopf["daten"] = daten.base64EncodedString()
        try JSONSerialization.data(withJSONObject: kopf).write(to: vorher, options: [.atomic])
        try Data("kaputt{".utf8).write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = Planungsspeicher(ablage: Ablage(ordner: o))
        n.starten()
        try #require(n.verschluesselungsstand == .gesperrt, "Vorbedingung: Die App fragt nach der Freigabe — \(n.meldungen.map(\.text))")
        await n.entsperren(passphrase: passphrase)
        let texte = n.meldungen.map(\.text)
        try #require(n.planung == nil && texte.contains { $0.contains("Auch die Fassung davor ließ sich nicht entsiegeln.") },
                     "Vorbedingung: die Lage der Nachbarstelle — \(texte)")
        #expect(!texte.contains { $0.contains("Die Autosicherung schlägt fehl") }, "\(texte)")
        #expect(n.sicherung.stoerung == .schreiben, "die Autosicherung bleibt als gestört vermerkt")
        #expect(n.offenerDialog == .neuePlanung, "„Neue Planung“ öffnet wie zuvor (E1386) — \(texte)")
    }
}
