// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// F-23.3 (E1378): Klartext an der Stelle der versiegelten `planung.json` lud der Start bis 2.9.3 still — die
// Verschlüsselung galt danach als aus, und das nächste Sichern schrieb im Klartext (gemessen in BL1). Jetzt hält ein
// Merker fest, ob diese App die Ablage zuletzt selbst verschlüsselt geschrieben hat. Gewarnt wird nur, wenn er gesetzt
// ist **und** die Fassung davor noch ein Behälter ist. Die Matrix geht die legitimen Wege durch und verlangt nach jedem
// Neustart: kein Alarm — die Bedingung zu E1378, „unbedingt kein falscher Alarm“.

@Suite("F-23.3: Klartext statt Behälter — Warnung beim Austausch, nie auf einem legitimen Weg")
@MainActor
struct KlartextErsatzPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    /// Die Einstellungen im Speicher: Ein Prüflauf hat keinen Merkerspeicher (`Ablage.merkerVorgabe`).
    private final class Merkerattrappe: Merkerspeicher, @unchecked Sendable {
        private let sperre = NSLock()
        private var werte: [String: Any] = [:]
        func string(forKey schluessel: String) -> String? { sperre.withLock { werte[schluessel] as? String } }
        func set(_ wert: Any?, forKey schluessel: String) { sperre.withLock { werte[schluessel] = wert } }
        /// Läuft beim Löschen, bevor gelöscht wird — so lässt sich messen, was dann auf der Platte liegt (F233-5).
        var beimLoeschen: (() -> Void)?
        func removeObject(forKey schluessel: String) {
            beimLoeschen?()
            sperre.withLock { werte[schluessel] = nil }
        }
    }

    private let passphrase = "Ein Satz, den man behält"

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "f233-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    /// Ein Speicher an `ordner` — wie nach einem Start der App, mit demselben Einstellungsspeicher.
    private func speicher(_ ordner: URL, _ merker: Merkerattrappe?) -> Planungsspeicher {
        Planungsspeicher(ablage: Ablage(ordner: ordner, merker: merker))
    }

    private func gemerkt(_ ordner: URL, _ merker: Merkerattrappe?) -> Bool {
        Ablage(ordner: ordner, merker: merker).zuletztVersiegelt
    }

    /// Eine Änderung über den Weg der App, gesichert: Die Fassung davor rückt nach. Er stempelt `geaendert` — am Weg
    /// vorbei hielte das Sichern die Planung für schon gesichert.
    private func aendern(_ s: Planungsspeicher, _ titel: String) throws {
        #expect(s.aendern("Titel ändern") { $0.titel = titel })
        s.jetztSichern()
    }

    /// Erster Start mit „Echt“, auf Wunsch verschlüsselt, dann „Echt 2“ gesichert — danach liegt eine Fassung davor.
    private func eingerichtet(_ ordner: URL, _ merker: Merkerattrappe?, verschluesselt: Bool) throws -> Planungsspeicher {
        let s = speicher(ordner, merker)
        s.starten()
        s.neuePlanung(titel: "Echt", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G6a", "Informatik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [])
        s.jetztSichern()
        if verschluesselt { try s.pruefverschluesselung(passphrase) }
        try aendern(s, "Echt 2")
        return s
    }

    /// Neustart: ein neuer Speicher am selben Ort; eine versiegelte Ablage wird mit der Passphrase entsperrt.
    private func neustart(_ ordner: URL, _ merker: Merkerattrappe?, passphrase: String? = nil) async -> Planungsspeicher {
        let s = speicher(ordner, merker)
        s.starten()
        if s.verschluesselungsstand == .gesperrt { await s.entsperren(passphrase: passphrase ?? self.passphrase) }
        return s
    }

    private func klartext(_ titel: String) throws -> Data {
        try Planungsdatei.schreiben(Planung.leer(titel: titel, start: try #require(Tag(iso: "2026-08-10")), wochen: 6,
                                                 basis: "", klassen: Standardkurse.aufbauen([("X1", "Mathe")]),
                                                 fachfarben: [:]))
    }

    private func behaelter(_ url: URL) throws -> Bool { Tresor.istBehaelter(try Data(contentsOf: url)) }

    // ── Die Haken in der Ablage ────────────────────────────────────────────

    @Test("Die Ablage selbst: verschlüsselt geschrieben setzt den Merker, vor dem Klartext geht er")
    func ablageSchreiben() throws {
        let o = try ordner("ablage")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let ablage = Ablage(ordner: o, merker: merker)
        let daten = try klartext("Echt")
        try ablage.schreiben(daten, tresor: Tresor.neu())
        #expect(ablage.zuletztVersiegelt, "nach dem verschlüsselten Schreiben gesetzt")
        // Über einen Behälter schreibt die Ablage keinen Klartext (Formwächter, E72) — darum erst fort mit ihm.
        try FileManager.default.removeItem(at: ablage.datei)
        try ablage.schreiben(daten, tresor: nil)
        #expect(!ablage.zuletztVersiegelt, "vor dem Klartext gelöscht")
        #expect(!Ablage(ordner: o, merker: nil).zuletztVersiegelt, "ohne Einstellungsspeicher nie")
        #expect(Ablage.merkerVorgabe == nil, "im Prüflauf kein Merkerspeicher")
        // Gelöscht wird, solange noch der alte Stand liegt — darauf beruht „ein Abbruch kostet höchstens eine Warnung“
        // (F233-5): Klartext über Klartext.
        let alt = try klartext("Alt")
        try alt.write(to: ablage.datei, options: [.atomic])
        merker.set(o.standardizedFileURL.path, forKey: Ablage.merkerSchluessel)
        var liegendBeimLoeschen: Data?
        merker.beimLoeschen = { liegendBeimLoeschen = try? Data(contentsOf: ablage.datei) }
        try ablage.schreiben(try klartext("Neu"), tresor: nil)
        #expect(liegendBeimLoeschen == alt, "vor dem Schreiben gelöscht")
        #expect(!ablage.zuletztVersiegelt)
    }

    @Test("Nur der Merker schützt: Klartext aus eigenem Schreiben, die Fassung davor noch versiegelt — kein Alarm")
    func nurDerMerker() async throws {
        let o = try ordner("nur-merker")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        let ablage = s.sicherung.ablage
        try FileManager.default.removeItem(at: ablage.datei)
        try ablage.schreiben(try klartext("Eigen"), tresor: nil)
        #expect(try behaelter(ablage.vorherigeFassung), "Vorbedingung: Die Fassung davor ist noch versiegelt")
        #expect(!gemerkt(o, merker))
        let n = await neustart(o, merker)
        #expect(!n.klartextAlarm)
        #expect(n.planung?.titel == "Eigen")
    }

    @Test("F233-3: Ein veralteter Merker überdauert keinen Start, der Klartext ohne Alarm lädt")
    func veralteterMerker() async throws {
        let o = try ordner("veraltet")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker, verschluesselt: false)
        merker.set(o.standardizedFileURL.path, forKey: Ablage.merkerSchluessel)
        let n = await neustart(o, merker)
        #expect(!n.klartextAlarm, "die Fassung davor im Klartext")
        #expect(!gemerkt(o, merker), "beim Laden des Klartexts gelöscht")
    }

    @Test("F233-2: Eine beschädigte Datei bei gesetztem Merker ist kein Austausch — Meldung des Lesers, gerettet nach dem Entsperren")
    func beschaedigtKeinAlarm() async throws {
        let o = try ordner("beschaedigt")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        #expect(gemerkt(o, merker), "Vorbedingung: Der Merker steht — ohne ihn ginge es den alten Weg (F233N-4)")
        try Data("kaputt".utf8).write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(!n.klartextAlarm)
        #expect(n.planung?.titel == "Echt", "die versiegelte Fassung davor, nach dem Entsperren")
        #expect(n.meldungen.contains { $0.text.hasPrefix(
            "Die Autosicherung ließ sich nicht lesen (Die Datei ist kein lesbares JSON) — die Fassung davor (") },
                "\(n.meldungen.map(\.text))")
        #expect(!n.meldungen.contains { $0.text.contains("unverschlüsselt") }, "\(n.meldungen.map(\.text))")
    }

    // ── Die legitimen Wege: nach jedem Neustart kein Alarm ────────────────

    @Test("Nie verschlüsselt: kein Merker, kein Alarm")
    func nieVerschluesselt() async throws {
        let o = try ordner("nie")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker, verschluesselt: false)
        #expect(!gemerkt(o, merker))
        let n = await neustart(o, merker)
        #expect(!n.klartextAlarm)
        #expect(n.planung?.titel == "Echt 2")
    }

    @Test("Eingeschaltet: Der Merker steht, der Neustart entsperrt ohne Alarm")
    func eingeschaltet() async throws {
        let o = try ordner("an")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker, verschluesselt: true)
        #expect(gemerkt(o, merker), "nach dem verschlüsselten Schreiben gesetzt")
        let n = await neustart(o, merker)
        #expect(!n.klartextAlarm)
        #expect(n.planung?.titel == "Echt 2")
    }

    @Test("Aufgehoben: Der Merker geht vor dem Klartext, der Neustart lädt ohne Alarm — auch nach weiterem Sichern")
    func aufgehoben() async throws {
        let o = try ordner("aufgehoben")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        // Gelöscht wird, solange noch der Behälter liegt — unmittelbar vor dem Einsetzen (F233-3, F233N-2).
        let datei = s.sicherung.ablage.datei
        let marke = o.appending(component: Uebergangsdienst.markenname)
        var formen: [Ablage.Form] = []
        var markeLag: [Bool] = []
        merker.beimLoeschen = {
            formen.append(Ablage.formAufDerPlatte(datei))
            markeLag.append(FileManager.default.fileExists(atPath: marke.path))
        }
        s.verschluesselungAufheben()
        merker.beimLoeschen = nil
        if case .behaelter? = formen.first, formen.count == 1 {} else { Issue.record("beim Löschen: \(formen)") }
        #expect(markeLag == [true], "nach der Marke gelöscht, nicht schon beim Erzeugen der Generation (F233NN-2)")
        #expect(s.verschluesselungsstand == .aus)
        #expect(!gemerkt(o, merker), "das Aufheben löscht ihn")
        #expect(try !behaelter(s.sicherung.ablage.datei))
        var n = await neustart(o, merker)
        #expect(!n.klartextAlarm)
        #expect(n.planung?.titel == "Echt 2")
        try aendern(n, "Echt 3")
        try aendern(n, "Echt 4")
        n = await neustart(o, merker)
        #expect(!n.klartextAlarm)
        #expect(n.planung?.titel == "Echt 4")
    }

    @Test("Aufheben, wieder einschalten, wieder aufheben: kein Alarm")
    func hinUndHer() async throws {
        let o = try ordner("hin-und-her")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        s.verschluesselungAufheben()
        try s.pruefverschluesselung(passphrase)
        try aendern(s, "Echt 3")
        #expect(gemerkt(o, merker))
        s.verschluesselungAufheben()
        #expect(!gemerkt(o, merker))
        let n = await neustart(o, merker)
        #expect(!n.klartextAlarm)
        #expect(n.planung?.titel == "Echt 3")
    }

    @Test("Passphrase geändert und Schlüssel erneuert: Die Ablage bleibt versiegelt, kein Alarm")
    func passphraseUndSchluessel() async throws {
        let o = try ordner("passphrase")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try s.passphraseAendern(alt: passphrase, neu: "Ein ganz neuer Satz")
        _ = try s.schluesselErneuernVorbereiten(alt: "Ein ganz neuer Satz", neu: "Noch ein neuer Satz")
        s.verschluesselungEinschalten()
        try aendern(s, "Echt 3")
        #expect(gemerkt(o, merker))
        let n = await neustart(o, merker, passphrase: "Noch ein neuer Satz")
        #expect(!n.klartextAlarm)
        #expect(n.planung?.titel == "Echt 3")
    }

    @Test("Rückweg: Hebt eine ältere Fassung ohne Merker die Verschlüsselung auf, warnt 2.9.4 danach nicht")
    func aufgehobenMitAltfassung() async throws {
        let o = try ordner("rueckweg")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        #expect(gemerkt(o, merker))
        // Wie das Aufheben jeder Fassung seit 2.0: Ablage und Fassung davor im Klartext — der Merker bleibt stehen.
        try klartext("Alt").write(to: s.sicherung.ablage.datei, options: [.atomic])
        try klartext("Alt davor").write(to: s.sicherung.ablage.vorherigeFassung, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(!n.klartextAlarm, "die Fassung davor im Klartext: ein Aufheben, kein Austausch")
        #expect(n.planung?.titel == "Alt")
        try aendern(n, "Alt 2")
        #expect(!gemerkt(o, merker), "das erste eigene Klartext-Schreiben löscht ihn")
    }

    @Test("Ohne Einstellungsspeicher (Prüflauf) und mit dem Merker eines anderen Ordners: kein Alarm, wie bisher")
    func ohneMerker() async throws {
        let o = try ordner("ohne")
        defer { try? FileManager.default.removeItem(at: o) }
        let s = try eingerichtet(o, nil, verschluesselt: true)
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        #expect(try behaelter(s.sicherung.ablage.vorherigeFassung), "Vorbedingung: Die Fassung davor ist versiegelt")
        let ohne = await neustart(o, nil)
        #expect(!ohne.klartextAlarm, "ohne Einstellungsspeicher weiß die App nichts")
        #expect(try behaelter(s.sicherung.ablage.vorherigeFassung), "Vorbedingung weiter (F233-5)")
        let fremd = Merkerattrappe()
        fremd.set("/ein/anderer/ordner", forKey: Einstellungen.Schluessel.ablageVersiegelt)
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        let anders = await neustart(o, fremd)
        #expect(!anders.klartextAlarm, "der Merker gilt nur für seinen Ordner")
    }

    // ── Der Austausch: Alarm ──────────────────────────────────────────────

    @Test("Austausch nach dem Sichern: Alarm — die versiegelte Fassung davor wird nach dem Entsperren geladen, nichts im Klartext")
    func austausch() async throws {
        let o = try ordner("austausch")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        let ablage = s.sicherung.ablage
        try klartext("Fremd").write(to: ablage.datei, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(n.klartextAlarm)
        #expect(n.planung?.titel == "Echt", "die Fassung davor, nicht der Klartext")
        #expect(n.verschluesselungsstand != .aus, "die Verschlüsselung bleibt an")
        #expect(try behaelter(ablage.datei), "die gerettete Fassung liegt wieder versiegelt")
        let kopien = try FileManager.default.contentsOfDirectory(atPath: o.path).filter { $0.hasPrefix("planung-beschaedigt-") }
        #expect(kopien.count == 1, "\(kopien)")
        let meldung = try #require(n.meldungen.first { $0.text.hasPrefix("Die Autosicherung lag unverschlüsselt") }?.text)
        #expect(meldung.hasPrefix("Die Autosicherung lag unverschlüsselt in der verschlüsselten Ablage — die Fassung davor (")
                && meldung.contains(") wurde geladen. Die unverschlüsselte Datei liegt als Rettungskopie daneben."),
                Comment(rawValue: meldung))
        #expect(meldung.hasSuffix("Die unverschlüsselte Datei liegt als Rettungskopie daneben. Wurde die Datei bewusst "
                                  + "ersetzt, lässt sie sich über „Öffnen …“ übernehmen."), Comment(rawValue: meldung))
        // Die Rettungskopie bleibt im Klartext (gemessen 26.11.2026, 23:17; so entschieden, E1396): Versiegelt unter dem
        // Schlüssel der Ablage, lüde der Start sie, in `planung.json` umbenannt, still (Z-BL8-01).
        let kopie = try #require(kopien.first)
        #expect(try !behaelter(o.appending(component: kopie)))
        let danach = await neustart(o, merker)
        #expect(!danach.klartextAlarm && danach.planung?.titel == "Echt")
    }

    @Test("E1396, Z-BL8-01: Wird die Rettungskopie in planung.json zurückbenannt, lädt der nächste Start sie nicht still",
          arguments: [false, true])
    func zurueckbenanntWarnt(nachNeustart: Bool) async throws {
        let o = try ordner("zurueckbenannt")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        var n = await neustart(o, merker)
        #expect(n.klartextAlarm && n.planung?.titel == "Echt")
        if nachNeustart { n = await neustart(o, merker) }
        let kopie = try #require(try FileManager.default.contentsOfDirectory(atPath: o.path)
            .first { $0.hasPrefix("planung-beschaedigt-") })
        _ = try FileManager.default.replaceItemAt(n.sicherung.ablage.datei, withItemAt: o.appending(component: kopie))
        let wieder = await neustart(o, merker)
        #expect(wieder.klartextAlarm && wieder.planung?.titel == "Echt", "\(wieder.meldungen.map(\.text))")
    }

    @Test("E1398 (BL8b): Ein Behälter mit bekanntem Inhalt, der keine Planung ist, an der Stelle der Ablage — nie still geladen")
    func behaelterOhnePlanung() async throws {
        let o = try ordner("ohne-planung")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        let tresor = try #require(s.tresor)
        // Wie das Nachholen fremden Klartext versiegelte (gemessen 12:55) — und danach umbenannt.
        try tresor.versiegeln(try klartext("Fremd"), inhalt: .rohdaten, ziel: .ablage)
            .write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(n.planung?.titel != "Fremd", "\(n.meldungen.map(\.text))")
        #expect(n.planung?.titel == "Echt", "die versiegelte Fassung davor ist gerettet")
        let meldung = try #require(n.meldungen.first { $0.text.hasPrefix("Die Autosicherung ließ sich nicht lesen") }?.text)
        #expect(meldung.contains("keine Planung enthält, sondern nachträglich versiegelte Daten unbekannter Art"),
                Comment(rawValue: meldung))
        #expect(Planungsspeicher.behaelterOhnePlanung(try tresor.versiegeln(Data("{}".utf8), inhalt: .planung, ziel: .ablage)) == nil)
    }

    /// Ein Behälter, dessen Inhaltsfeld im Kopf von außen umgeschrieben ist (`von` → `zu`).
    private func umgeschrieben(_ behaelter: Data, von: String, zu: String) throws -> Data {
        let alt = Data("\"inhalt\":\"\(von)\"".utf8), neu = Data("\"inhalt\":\"\(zu)\"".utf8)
        let stelle = try #require(behaelter.range(of: alt), "das Inhaltsfeld steht als JSON im Kopf")
        var ergebnis = behaelter
        ergebnis.replaceSubrange(stelle, with: neu)
        return ergebnis
    }

    @Test("Z-BL8b-05: Ein Rohdaten-Behälter mit umgeschriebenem Inhaltsfeld lädt auch nicht still — der Kopf ist gebunden")
    func inhaltGebunden() async throws {
        let o = try ordner("inhalt-gebunden")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        let tresor = try #require(s.tresor)
        let roh = try tresor.versiegeln(try klartext("Fremd"), inhalt: .rohdaten, ziel: .ablage)
        try umgeschrieben(roh, von: "rohdaten", zu: "planung").write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(n.planung?.titel != "Fremd", "\(n.meldungen.map(\.text))")
    }

    @Test("Z-BL8b-14: Ein unbekannter Inhalt (etwa aus einer neueren Fassung) geht den gewohnten Weg — kein falscher Alarm")
    func unbekannterInhalt() throws {
        let behaelter = try Tresor.neu().versiegeln(Data("{}".utf8), inhalt: .planung, ziel: .ablage)
        #expect(Planungsspeicher.behaelterOhnePlanung(try umgeschrieben(behaelter, von: "planung", zu: "zukunft")) == nil)
        for inhalt: Tresor.Inhalt in [.rohdaten, .status, .sitzplaene, .lesezeichen, .lernende] {
            let fremd = try Tresor.neu().versiegeln(Data("{}".utf8), inhalt: inhalt, ziel: .ablage)
            #expect(Planungsspeicher.behaelterOhnePlanung(fremd) != nil, "\(inhalt.rawValue)")
        }
    }

    @Test("E1399 (BL8b): Eine unverschlüsselte Planung unter einem Registernamen versiegelt das Nachholen nicht — umbenannt warnt der Start")
    func registername() async throws {
        let o = try ordner("registername")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker, verschluesselt: true)
        let gepflanzt = o.appending(component: "planung-vorher-2026-11-27-1300-00.json")
        let fremd = try klartext("Fremd")
        try fremd.write(to: gepflanzt)
        let n = await neustart(o, merker)
        // Bis 2.9.3 versiegelte das Nachholen ihn als Planung, und umbenannt lud der Start ihn still (gemessen 13:06).
        #expect(try Data(contentsOf: gepflanzt) == fremd, "bleibt Klartext (E1399)")
        #expect(!n.meldungen.contains { $0.text.contains("nachträglich versiegelt") })
        #expect(!n.klartextAlarm && n.planung?.titel == "Echt 2" && !n.meldungen.contains { $0.art == .warnung },
                "liegengelassener Klartext bringt keine Warnung — \(n.meldungen.map(\.text))")
        _ = try FileManager.default.replaceItemAt(n.sicherung.ablage.datei, withItemAt: gepflanzt)
        let wieder = await neustart(o, merker)
        #expect(wieder.klartextAlarm && wieder.planung?.titel == "Echt", "\(wieder.meldungen.map(\.text))")
    }

    @Test("E1390: Die Rettungskopie lässt sich über „Öffnen …“ übernehmen — in derselben Sitzung und nach einem Neustart",
          arguments: [false, true])
    func rettungskopieOeffnen(nachNeustart: Bool) async throws {
        let o = try ordner("kopie-oeffnen")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        var n = await neustart(o, merker)
        #expect(n.klartextAlarm && n.planung?.titel == "Echt")
        if nachNeustart { n = await neustart(o, merker) }
        let kopie = try #require(try FileManager.default.contentsOfDirectory(atPath: o.path)
            .first { $0.hasPrefix("planung-beschaedigt-") })
        let roh = try Data(contentsOf: o.appending(component: kopie))
        #expect(!Tresor.istBehaelter(roh), "auch nach dem Neustart unverschlüsselt — kein Nachholen als Rohdaten")
        n.importieren(von: o.appending(component: kopie))
        #expect(n.offenerDialog == .schuljahrOeffnen && n.rueckfrage == nil, "\(String(describing: n.offenerDialog))")
        n.schuljahrOeffnen(gruppen: [], ohneMitglieder: [])
        #expect(n.planung?.titel == "Fremd", "\(n.meldungen.map(\.text))")
        #expect(n.verschluesselungsstand == .an, "die Verschlüsselung bleibt an")
    }

    @Test("E1390: Der Satz nach der Rettung — nach einem Alarm mit dem Weg über „Öffnen …“, sonst wie bisher")
    func rettungsnachsatz() {
        #expect(Planungsspeicher.rettungsnachsatz(klartext: true, gesperrt: false)
                == "Die unverschlüsselte Datei liegt als Rettungskopie daneben. Wurde die Datei bewusst ersetzt, lässt sie "
                   + "sich über „Öffnen …“ übernehmen.")
        #expect(Planungsspeicher.rettungsnachsatz(klartext: true, gesperrt: true)
                == "Bis die unverschlüsselte Datei beiseiteliegt, wird nichts geschrieben.")
        #expect(Planungsspeicher.rettungsnachsatz(klartext: false, gesperrt: false)
                == "Der unlesbare Stand liegt als Rettungskopie daneben.")
        #expect(Planungsspeicher.rettungsnachsatz(klartext: false, gesperrt: true)
                == "Bis der unlesbare Stand beiseiteliegt, wird nichts geschrieben.")
    }

    @Test("Austausch, Ordner schreibgeschützt: Nach dem Entsperren geladen, gesperrt, bis die Datei beiseiteliegt")
    func austauschSchreibgeschuetzt() async throws {
        let o = try ordner("austausch-geschuetzt")
        let verwaltung = FileManager.default
        defer {
            try? verwaltung.setAttributes([.posixPermissions: 0o755], ofItemAtPath: o.path)
            try? verwaltung.removeItem(at: o)
        }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        try verwaltung.setAttributes([.posixPermissions: 0o555], ofItemAtPath: o.path)
        let n = await neustart(o, merker)
        #expect(n.klartextAlarm)
        #expect(n.planung?.titel == "Echt")
        #expect(n.sicherung.gesperrt)
        #expect(n.meldungen.contains { $0.text.contains("Bis die unverschlüsselte Datei beiseiteliegt, wird nichts geschrieben.") },
                "\(n.meldungen.map(\.text))")
    }

    @Test("F233N-1: Abbruch zwischen Marke und Einsetzen beim Aufheben — der Wiederanlauf vollendet, der Merker folgt der Platte, kein Alarm")
    func abbruchNachDerMarke() async throws {
        let o = try ordner("abbruch-marke")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        #expect(gemerkt(o, merker))
        // Wie ein Aufheben, dessen Generation die Fassung davor nicht umstellen konnte: nur `planung.json` im Klartext,
        // die Marke gelegt, dann abgebrochen — vor dem Löschen unter der Sperre der Folge.
        let uebergang = Uebergangsdienst(ordner: o)
        #expect(uebergang.vorbereiten(.aufheben, kennung: nil, stempel: "s",
                                      dateien: ["planung.json": .daten(try klartext("Aufgehoben"))]) == nil)
        #expect(uebergang.uebergeben() == nil)
        #expect(try behaelter(s.sicherung.ablage.vorherigeFassung), "Vorbedingung: Die Fassung davor bleibt versiegelt")
        let n = await neustart(o, merker)
        #expect(!n.klartextAlarm, "\(n.meldungen.map(\.text))")
        #expect(n.planung?.titel == "Aufgehoben")
        #expect(!gemerkt(o, merker), "der Wiederanlauf gleicht an")
        #expect(try behaelter(s.sicherung.ablage.vorherigeFassung), "Vorbedingung weiter: beim Lesen noch versiegelt (F233NN-1)")
    }

    @Test("F233NN-3: Ein zurückgenommenes Aufheben — der Wiederanlauf stellt den Behälter zurück, der Merker folgt der Platte")
    func aufhebenZurueckgenommen() async throws {
        let o = try ordner("zurueck")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        let ablage = s.sicherung.ablage
        let uebergang = Uebergangsdienst(ordner: o)
        #expect(uebergang.vorbereiten(.aufheben, kennung: nil, stempel: "s",
                                      dateien: ["planung.json": .daten(try klartext("Aufgehoben"))]) == nil)
        #expect(uebergang.uebergeben() == nil)
        // Wie unter der Sperre der Folge vor dem Einsetzen gelöscht, dann getauscht — und die eingesetzte Datei beschädigt:
        // Der Wiederanlauf nimmt über den Vorgänger zurück (wie `eingesetzteDateiBeschaedigt` in UebergangPruefungen).
        ablage.merkerLoeschen()
        #expect(!gemerkt(o, merker), "Vorbedingung: vor dem Neustart gelöscht (F233NNN-1)")
        _ = try FileManager.default.replaceItemAt(ablage.datei, withItemAt: o.appending(component: "planung.json.uebergang"),
                                                  backupItemName: "planung.json.vorgaenger",
                                                  options: [.withoutDeletingBackupItem])
        try Data("kaputt".utf8).write(to: ablage.datei)
        let n = await neustart(o, merker)
        #expect(!n.klartextAlarm, "\(n.meldungen.map(\.text))")
        #expect(n.planung?.titel == "Echt 2", "der bisherige Stand gilt")
        #expect(gemerkt(o, merker), "der Wiederanlauf gleicht an: wieder ein Behälter")
    }

    @Test("Austausch gleich nach dem Einschalten, ohne weiteres Sichern: Alarm")
    func austauschNachEinschalten() async throws {
        let o = try ordner("nach-einschalten")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = speicher(o, merker)
        s.starten()
        s.neuePlanung(titel: "Echt", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G6a", "Informatik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [])
        s.jetztSichern()
        try s.pruefverschluesselung(passphrase)
        #expect(gemerkt(o, merker), "das Einsetzen der Generation setzt ihn")
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(n.klartextAlarm)
        #expect(n.planung?.titel == "Echt")
    }

    // ── Nach dem Alarm geht, was immer geht (Bedingung zu E1385) ───────────

    private func neuePlanungAnlegen(_ s: Planungsspeicher, _ titel: String) throws {
        s.neuePlanung(titel: titel, start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G7b", "Informatik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [])
    }

    @Test("E1385: Nach dem Alarm lässt sich eine neue Planung anlegen — sie gilt nach dem Neustart, ohne Alarm")
    func nachAlarmNeuePlanung() async throws {
        let o = try ordner("alarm-neu")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(n.klartextAlarm && n.planung?.titel == "Echt")
        try neuePlanungAnlegen(n, "Neu")
        #expect(n.planung?.titel == "Neu", "\(n.meldungen.map(\.text))")
        n.jetztSichern()
        let danach = await neustart(o, merker)
        #expect(!danach.klartextAlarm)
        #expect(danach.planung?.titel == "Neu")
    }

    @Test("E1385: Nach dem Alarm lässt sich die Verschlüsselung aufheben — danach kein Alarm")
    func nachAlarmAufheben() async throws {
        let o = try ordner("alarm-aufheben")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(n.klartextAlarm && n.planung?.titel == "Echt")
        n.verschluesselungAufheben()
        #expect(n.verschluesselungsstand == .aus, "\(n.meldungen.map(\.text))")
        #expect(try !behaelter(n.sicherung.ablage.datei))
        let danach = await neustart(o, merker)
        #expect(!danach.klartextAlarm)
        #expect(danach.planung?.titel == "Echt")
    }

    @Test("E1385: Entsperren abgebrochen — wie beim gewöhnlichen verschlüsselten Start erst entsperren, dann neue Planung",
          arguments: [true, false])
    func nachAbbruchNeuePlanung(austausch: Bool) async throws {
        let o = try ordner("abbruch-neu")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        if austausch { try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic]) }
        let n = speicher(o, merker)
        n.starten()
        #expect(n.klartextAlarm == austausch)
        n.entsperrungAbbrechen()
        try neuePlanungAnlegen(n, "Neu")
        // Gemessen 26.11.2026, 23:13: in beiden Fällen gleich — vor dem Entsperren keine neue Planung (seit 2.0).
        #expect(n.planung == nil)
        #expect(n.meldungen.last?.text == "Die Planung ist verschlüsselt und noch nicht entsperrt — bitte zuerst entsperren.")
        n.entsperrungFortsetzen()
        await n.entsperren(passphrase: passphrase)
        #expect(n.planung?.titel == (austausch ? "Echt" : "Echt 2"))
        try neuePlanungAnlegen(n, "Neu")
        #expect(n.planung?.titel == "Neu", "\(n.meldungen.map(\.text))")
    }

    @Test("Austausch, Entsperren abgebrochen: Nichts wird überschrieben, der nächste Start warnt wieder")
    func austauschAbgebrochen() async throws {
        let o = try ordner("abgebrochen")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        let ablage = s.sicherung.ablage
        let fremd = try klartext("Fremd")
        try fremd.write(to: ablage.datei, options: [.atomic])
        let n = speicher(o, merker)
        n.starten()
        #expect(n.klartextAlarm)
        n.entsperrungAbbrechen()
        n.jetztSichern()
        #expect(n.planung == nil)
        #expect(try Data(contentsOf: ablage.datei) == fremd, "der Klartext liegt unverändert")
        #expect(try behaelter(ablage.vorherigeFassung), "die Fassung davor bleibt versiegelt")
        let wieder = speicher(o, merker)
        wieder.starten()
        #expect(wieder.klartextAlarm)
    }
}
