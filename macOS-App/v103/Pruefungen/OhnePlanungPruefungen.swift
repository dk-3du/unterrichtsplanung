// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import Foundation
import Testing

@testable import Unterrichtsplanung

private typealias Tag = Unterrichtsplanung.Tag

// ── Der Zustand „ohne Planung“ neben verschlüsselten Nebendateien (v102; E1517) ─────────────────────────
// Drei Regeln nach der externen Review vom 30.11.2026 (F101-01) und der Messung vom 01.12.2026 (M102-01 bis -03):
//  1. Bevor der Schlüssel feststeht, benennt die App keine verschlüsselte Nebendatei um und überschreibt keine.
//  2. Steht er fest, öffnet sie die liegenden Nebendateien unter ihm; passt er nicht, legt sie sie als fremd beiseite.
//  3. Jeder Weg aus „ohne Planung“ bleibt offen.
// Die Prüfungen gehen die Matrix „Lage × Ausgang“ durch. Der Aufbau ist in jedem Fall derselbe: eine verschlüsselte
// Ablage mit der Planung „Echt 2“, der Fassung davor, einem Sitzplan, einer Jahresdatei mit zwei Personen und einem
// gemerkten Ordner; außerhalb der Ablage liegt die eigene verschlüsselte Kopie. Dazu die Fälle am Rand: Dateien, die
// sich nicht aufnehmen lassen, eine abgewiesene Übernahme, Sitzpläne im Klartext, Rettungskopien im Klartext, Sitzpläne
// aus einer neueren Fassung der App, Sitzpläne, die schon beim Start gesperrt bleiben, und der Hinweis neben einer
// geretteten Fassung davor.

/// Wie die App „ohne Planung“ dasteht — außerhalb des Hauptakteurs, damit `@Test(arguments:)` die Fälle lesen kann.
fileprivate enum OhnePlanungLage: String, CaseIterable, Sendable, CustomTestStringConvertible {
    /// `planung.json` unlesbar, keine Fassung davor — der erste Start danach (Startsperre).
    case startsperre
    /// Dasselbe, die App danach geschlossen und neu gestartet (F101-01).
    case zweiterStart
    /// `planung.json` von Hand fortbewegt, die versiegelte Fassung davor liegt.
    case dateiFehlt

    var testDescription: String { rawValue }
}

/// Die zwei Wege, die eine Planung im Klartext über „ohne Planung“ legen.
fileprivate enum KlartextAusgang: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case klartextOeffnen, neuePlanung

    var testDescription: String { rawValue }
}

/// Zwei Arten, auf die sich eine Datei nicht aufnehmen lässt.
fileprivate enum Hindernis: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case beschaedigt, zuGross

    var testDescription: String { rawValue }
}

/// Die zwei Antworten auf die Rückfrage zu Sitzplänen im Klartext (E43 (b)).
fileprivate enum KlartextAntwort: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case versiegeln, beiseitelegen

    var testDescription: String { rawValue }
}

/// Die zwei Antworten auf die Rückfrage zu Rettungskopien im Klartext (E1547).
fileprivate enum RettungAntwort: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case versiegeln, liegenLassen

    var testDescription: String { rawValue }
}

/// Zwei Gründe, aus denen die Sitzpläne schon beim Start gesperrt bleiben.
fileprivate enum SperreBeimStart: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case neuereFassung, ohneLeserecht

    var testDescription: String { rawValue }
}

@Suite("Ohne Planung: verschlüsselte Nebendateien (F101-01, M102-01 bis -03)")
@MainActor
struct OhnePlanungPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    /// Der Merker „zuletzt selbst verschlüsselt geschrieben“ — in der App die Einstellungen; er überdauert jeden Neustart.
    private final class Merkerattrappe: Merkerspeicher, @unchecked Sendable {
        private let sperre = NSLock()
        private var werte: [String: Any] = [:]
        func string(forKey schluessel: String) -> String? { sperre.withLock { werte[schluessel] as? String } }
        func set(_ wert: Any?, forKey schluessel: String) { sperre.withLock { werte[schluessel] = wert } }
        func removeObject(forKey schluessel: String) { sperre.withLock { werte[schluessel] = nil } }
    }

    /// Einstellungen im Speicher — kein Prüflauf hinterlässt etwas in den Einstellungen des Nutzers.
    private final class Einstellungsattrappe: Einstellungsspeicher, @unchecked Sendable {
        var werte: [String: Any] = [:]
        func object(forKey defaultName: String) -> Any? { werte[defaultName] }
        func dictionary(forKey defaultName: String) -> [String: Any]? { werte[defaultName] as? [String: Any] }
        func string(forKey defaultName: String) -> String? { werte[defaultName] as? String }
        func set(_ value: Any?, forKey defaultName: String) { werte[defaultName] = value }
        func removeObject(forKey defaultName: String) { werte.removeValue(forKey: defaultName) }
    }

    private static let passphrase = "Ein Satz, den man behält"
    private static let fremdePassphrase = "Ein ganz anderer Satz 2026"
    private static let neuePassphrase = "Neue Passphrase 2026"
    private static let stempel = "2026-10-03T08:00:00.000Z"
    private static let nebendateien = ["sitzplaene.json", "lernende.json", "lesezeichen.json"]
    /// Das Archiv der Lernendenverwaltung: keine Nebendatei der Übergänge ohne Planung, aber es liegt daneben, und die
    /// Lernendenverwaltung prüft es nach jedem Öffnen am Kopf (R102-W3-04).
    private static let archivname = "archiv.json"

    // ── Aufbau ────────────────────────────────────────────────────────────

    /// Die Ordner eines Falls: die Ablage, ein Ort außerhalb (Kopien, fortbewegte Dateien), ein gemerkter Ordner — und
    /// dasselbe für eine zweite Ablage unter anderem Schlüssel.
    private struct Fall {
        let wurzel: URL
        let merker = Merkerattrappe()
        var ablage: URL { wurzel.appending(component: "ablage", directoryHint: .isDirectory) }
        var aussen: URL { wurzel.appending(component: "aussen", directoryHint: .isDirectory) }
        var material: URL { wurzel.appending(component: "material", directoryHint: .isDirectory) }
        var fremdeAblage: URL { wurzel.appending(component: "fremde-ablage", directoryHint: .isDirectory) }
        var fremdesMaterial: URL { wurzel.appending(component: "fremdes-material", directoryHint: .isDirectory) }
        var kopie: URL { aussen.appending(component: "Echt 2 (Sicherungskopie).json") }
        var fremdeKopie: URL { aussen.appending(component: "Fremd 2 (Sicherungskopie).json") }
        func inAblage(_ name: String) -> URL { ablage.appending(component: name) }
        func draussen(_ name: String) -> URL { aussen.appending(component: name) }
    }

    private func fall(_ name: String) throws -> Fall {
        let f = Fall(wurzel: URL.temporaryDirectory
            .appending(component: "ohne-planung-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory))
        for ordner in [f.ablage, f.aussen, f.material, f.fremdeAblage, f.fremdesMaterial] {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        }
        return f
    }

    private func start() throws -> Tag { try #require(Tag(iso: "2026-08-10")) }

    private func klartext(_ titel: String) throws -> Data {
        try Planungsdatei.schreiben(Planung.leer(titel: titel, start: try start(), wochen: 6, basis: "",
                                                 klassen: Standardkurse.aufbauen([("X1", "Mathe")]), fachfarben: [:]))
    }

    private func neu(_ s: Planungsspeicher, _ titel: String, _ kurs: (String, String) = ("G7b", "Physik")) throws {
        s.neuePlanung(titel: titel, start: try start(), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([kurs]), ersterSchultag: nil, uebernahme: [], ohneMitglieder: [])
    }

    /// „<Titel>“ angelegt, verschlüsselt, als „<Titel> 2“ gesichert — danach liegt eine versiegelte Fassung davor. Dazu
    /// unter dem Schlüssel der Ablage: ein Sitzplan mit zwei Tischen, eine Jahresdatei mit zwei Personen, ein Archiv
    /// mit einem Vorjahr ohne Lernende und ein Behälter mit einem gemerkten Ordner. Die verschlüsselte Kopie der Planung
    /// kommt nach `kopie`.
    private func eingerichtet(_ o: URL, _ merker: Merkerattrappe, kopie: URL, material: URL, titel: String = "Echt",
                              passphrase: String = OhnePlanungPruefungen.passphrase) async throws {
        let s = Planungsspeicher(ablage: Ablage(ordner: o, merker: merker))
        s.starten()
        try neu(s, titel, ("G6a", "Informatik"))
        s.jetztSichern()
        try s.pruefverschluesselung(passphrase)
        #expect(s.aendern("Titel ändern") { $0.titel = "\(titel) 2" })
        s.jetztSichern()
        let tresor = try #require(s.tresor, "Vorbedingung: verschlüsselt")
        let planung = try #require(s.planung)
        let klasse = try #require(planung.klassen.first)
        let grund = s.sitzplaene.setzen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Anna Abel", "Ben Berg"]),
                                        fuer: klasse.id)
        try #require(grund == nil, "Vorbedingung: der Sitzplan ist geschrieben")
        var bestand = Lernendenbestand.leer(planung: planung.erstellt, schuljahr: "2026/27", jetzt: Self.stempel)
        bestand.lernende = [
            Lernender(id: "l-1", vorname: "Anna", nachname: "Abel", angelegt: Self.stempel, geaendert: Self.stempel,
                      archiviert: ""),
            Lernender(id: "l-2", vorname: "Ben", nachname: "Berg", angelegt: Self.stempel, geaendert: Self.stempel,
                      archiviert: ""),
        ]
        try tresor.versiegeln(try Lernendendatei.schreiben(bestand), inhalt: .lernende, ziel: .ablage)
            .write(to: s.sicherung.ablage.lernende, options: [.atomic])
        let vorjahr = Planung.leer(titel: "Vorjahr", start: try start(), wochen: 6, basis: "",
                                   klassen: Standardkurse.aufbauen([("X1", "Mathe")]), fachfarben: [:])
        let archiv = Archivbestand.leer.mitJahr(planung: vorjahr, lernende: nil, jetzt: Self.stempel)
        try tresor.versiegeln(try Archivdatei.schreiben(archiv), inhalt: .archiv, ziel: .ablage)
            .write(to: s.sicherung.ablage.archiv, options: [.atomic])
        _ = try s.zugriff.merken(material)
        try tresor.versiegeln(try Planungsdatei.schreiben(planung), inhalt: .planung, ziel: .kopie)
            .write(to: kopie, options: [.atomic])
        await s.sicherung.entprelltJetzt()
        s.jetztSichern()
        for name in Self.nebendateien {
            let daten = try Data(contentsOf: o.appending(component: name))
            try #require(Tresor.istBehaelter(daten), "Vorbedingung: \(name) liegt verschlüsselt")
        }
    }

    /// Die App „neu gestartet“: ein neuer Speicher über demselben Ordner, mit denselben Einstellungen.
    private func neuerStart(_ f: Fall) -> Planungsspeicher {
        let n = Planungsspeicher(ablage: Ablage(ordner: f.ablage, merker: f.merker))
        n.starten()
        return n
    }

    private func namen(_ o: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: o.path)) ?? []).sorted()
    }

    private func abdruck(_ url: URL) -> String? {
        guard let daten = try? Data(contentsOf: url) else { return nil }
        return SHA256.hash(data: daten).map { String(format: "%02x", $0) }.joined()
    }

    /// Die drei Nebendateien und das Archiv, wie sie liegen: Name → Abdruck der Byte (fehlt die Datei, fehlt der
    /// Eintrag).
    private func liegend(_ o: URL) -> [String: String] {
        var erg: [String: String] = [:]
        for name in Self.nebendateien + [Self.archivname] { erg[name] = abdruck(o.appending(component: name)) }
        return erg
    }

    /// Die Kopien des Archivs, die die Lernendenverwaltung neben die Planung legt — „archiv-fremd-…“ und jede andere
    /// Art („archiv-beschaedigt-…“, „archiv-bereinigt-…“ …): ihre Abdrücke.
    private func archivkopien(_ o: URL) -> [String] {
        namen(o).filter { $0.hasPrefix("archiv-") }.compactMap { abdruck(o.appending(component: $0)) }
    }

    /// Jede Rettungskopie der drei Nebendateien, gleich welcher Art: „<Stamm>-<Art>“ → Abdrücke, etwa
    /// „sitzplaene-fremd“ oder „lesezeichen-beschaedigt“.
    private func rettungskopien(_ o: URL) -> [String: [String]] {
        var erg: [String: [String]] = [:]
        for name in namen(o) where name.hasSuffix(".json") {
            let teile = name.split(separator: "-", maxSplits: 2).map(String.init)
            guard teile.count == 3, ["sitzplaene", "lernende", "lesezeichen"].contains(teile[0]),
                  let wert = abdruck(o.appending(component: name)) else { continue }
            erg["\(teile[0])-\(teile[1])", default: []].append(wert)
        }
        return erg
    }

    /// Was im Ordner der Ablage im Klartext liegt und nicht leer ist — die Namen, sortiert.
    private func klartextNamen(_ o: URL) -> [String] {
        namen(o).filter { name in
            guard let daten = try? Data(contentsOf: o.appending(component: name)) else { return false }
            return !daten.isEmpty && !Tresor.istBehaelter(daten)
        }
    }

    /// Der Wortlaut der Rückfrage zu den Sitzplänen, wie der Nutzer ihn entschieden hat (E1540) — für einen Sitzplan.
    private static let sitzplanfrage =
        "1 Sitzplan liegt im Klartext neben der versiegelten Planung. Jetzt versiegeln oder beiseitelegen?\n\n"
        + "Versiegelt gehört er zu dieser Planung. Beiseitegelegtes bleibt als Rettungskopie neben der Planung."

    /// Was die Sitzung trägt — in einem Satz, damit ein Fehlschlag alle drei Zahlen zeigt.
    private func bestand(_ s: Planungsspeicher) -> String {
        "Sitzpläne \(s.sitzplaene.plaene.count), Personen "
            + (s.lernende.bestand.map { String($0.lernende.count) } ?? "keine Jahresdatei")
            + ", Lesezeichen \(s.zugriff.eintraege.count)"
    }

    private func meldungen(_ s: Planungsspeicher) -> String { s.meldungen.map(\.text).joined(separator: " | ") }

    /// Die Lage herstellen und die App starten. Liefert den Speicher nach dem Start und die Nebendateien, wie sie
    /// **vor** dem Start lagen.
    private func gestartet(_ lage: OhnePlanungLage, _ f: Fall) async throws -> (Planungsspeicher, vorher: [String: String]) {
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        let verwaltung = FileManager.default
        let vorher = liegend(f.ablage)
        try #require(vorher.count == 4, "Vorbedingung: alle drei Nebendateien und das Archiv liegen")
        switch lage {
        case .startsperre, .zweiterStart:
            try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic])
            try verwaltung.moveItem(at: f.inAblage("planung-vorher.json"), to: f.draussen("planung-vorher.json"))
            var n = neuerStart(f)
            try #require(n.planung == nil && n.sicherung.startsperre, "Vorbedingung: Startsperre")
            if lage == .zweiterStart {
                n = neuerStart(f)
                try #require(n.planung == nil && !n.sicherung.startsperre, "Vorbedingung: zweiter Start ohne Startsperre")
            }
            return (n, vorher)
        case .dateiFehlt:
            try verwaltung.moveItem(at: f.inAblage("planung.json"), to: f.draussen("planung.json"))
            let n = neuerStart(f)
            try #require(n.planung == nil, "Vorbedingung: ohne Planung")
            return (n, vorher)
        }
    }

    /// „Öffnen …“ mit einer verschlüsselten Datei und ihrer Passphrase. Das Blatt zum Entsperren ist erst vorgemerkt; die
    /// Hauptansicht öffnet es, sobald „Neue Planungsdatei“ abgelöst ist — hier an ihrer Stelle.
    /// Liefert, was die App dabei neu meldete — gelesen, bevor die Prüfung wieder wartet: Eine Meldung verfällt nach
    /// ihrer Frist, und im gestauchten Takt der Verzögerungsprobe ist die Frist null (E551).
    /// Nicht erfasst ist, was die App aufschiebt (`spaeterMelden`) oder erst beim entprellten Sichern meldet. Die
    /// Erwartungen an das Ergebnis halten, solange `entsperren` nach diesen Meldungen nicht mehr wartet (Z-BN2-01).
    /// `sichern: false` lässt das entprellte Sichern aus — für den Stand gleich nach der Übernahme (RR102-W3-01).
    @discardableResult
    private func uebernehmen(_ n: Planungsspeicher, _ datei: URL, passphrase: String,
                             sichern: Bool = true) async throws -> [String] {
        let vorher = Set(n.meldungen.map(\.id))
        n.importieren(von: datei)
        n.naechstenDialogOeffnen()
        let offen = n.entsperrungOffen
        try #require(offen, "das Blatt zum Entsperren der Datei steht")
        await n.entsperren(passphrase: passphrase)
        let gemeldet = n.meldungen.filter { !vorher.contains($0.id) }.map(\.text)
        if sichern { await n.sicherung.entprelltJetzt() }
        return gemeldet
    }

    /// Schließen, neu starten, entsperren.
    private func neuGestartetUndEntsperrt(_ n: Planungsspeicher, _ f: Fall, passphrase: String) async throws -> Planungsspeicher {
        n.jetztSichern()
        let r = neuerStart(f)
        let offen = r.entsperrungOffen
        try #require(offen, "der Neustart fragt nach der Passphrase")
        await r.entsperren(passphrase: passphrase)
        await r.sicherung.entprelltJetzt()
        return r
    }

    /// Ein Sitzplan lässt sich anlegen und liegt danach auf der Platte — die Sitzpläne sind nicht mehr zurückgestellt.
    private func sitzplanLaesstSichAnlegen(_ n: Planungsspeicher, _ f: Fall) throws {
        let klasse = try #require(n.planung?.klassen.first)
        let grund = n.sitzplaene.setzen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Cem Can"]), fuer: klasse.id)
        #expect(grund == nil, "ein Sitzplan lässt sich anlegen — \(grund ?? "")")
        #expect(FileManager.default.fileExists(atPath: f.inAblage("sitzplaene.json").path), "und liegt auf der Platte")
    }

    /// Ein Ordner unter dem Namen des Lesezeichen-Behälters: Die Generation des Übergangs entsteht nicht. Der Behälter
    /// selbst liegt solange außerhalb.
    private func hindernisLegen(_ f: Fall) throws {
        try FileManager.default.moveItem(at: f.inAblage("lesezeichen.json"), to: f.draussen("lesezeichen.json"))
        try FileManager.default.createDirectory(at: f.inAblage("lesezeichen.json"), withIntermediateDirectories: false)
    }

    private func hindernisRaeumen(_ f: Fall) throws {
        try FileManager.default.moveItem(at: f.inAblage("lesezeichen.json"), to: f.draussen("hindernis"))
        try FileManager.default.moveItem(at: f.draussen("lesezeichen.json"), to: f.inAblage("lesezeichen.json"))
    }

    // ── Regel 1: der Start ────────────────────────────────────────────────

    @Test("Start ohne Planung: keine verschlüsselte Nebendatei umbenannt oder überschrieben, keine Meldung rät zum Neuanlegen (F101-01)",
          arguments: OhnePlanungLage.allCases)
    fileprivate func startFasstNichtsAn(_ lage: OhnePlanungLage) async throws {
        let f = try fall("start-\(lage.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, vorher) = try await gestartet(lage, f)
        #expect(liegend(f.ablage) == vorher, "die drei Nebendateien und das Archiv liegen Byte für Byte, wie sie lagen — \(namen(f.ablage))")
        #expect(archivkopien(f.ablage).isEmpty, "\(namen(f.ablage))")
        #expect(n.sitzplaene.zurueckgestellt && n.lernende.zurueckgestellt, "Sitzpläne und Lernende sind zurückgestellt")
        #expect(rettungskopien(f.ablage).isEmpty, "nichts ist beiseitegelegt — \(namen(f.ablage))")
        #expect(!n.meldungen.contains { $0.text.contains("neu anlegen") }, "\(meldungen(n))")
        #expect(n.nebendateienAusstehend && n.sitzplaene.sperrhinweis != nil, "für die Oberfläche sind die Sitzpläne zu")
    }

    // ── Regel 2 und 3: die eigene verschlüsselte Kopie ────────────────────

    @Test("„Öffnen …“ mit der eigenen verschlüsselten Kopie: Planung, Sitzplan, Lernende und Lesezeichen sind da — in der Sitzung und nach dem Neustart (M102-01, M102-03)",
          arguments: OhnePlanungLage.allCases)
    fileprivate func eigeneKopie(_ lage: OhnePlanungLage) async throws {
        let f = try fall("eigene-\(lage.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, vorher) = try await gestartet(lage, f)
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "\(meldungen(n))")
        #expect(bestand(n) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "in derselben Sitzung — \(meldungen(n))")
        #expect(liegend(f.ablage)[Self.archivname] == vorher[Self.archivname] && archivkopien(f.ablage).isEmpty,
                "das Archiv liegt, wie es lag (R102-W3-04) — \(namen(f.ablage))")
        #expect(!n.nebendateienAusstehend && n.sitzplaene.sperrhinweis == nil && !n.lernende.aufnahmeOffen)
        if case .offen = n.zugriff.zugang(fuer: f.material.path) {} else {
            Issue.record("der gemerkte Ordner ist ohne neue Wahl erreichbar — \(n.zugriff.zugang(fuer: f.material.path))")
        }
        #expect(rettungskopien(f.ablage).isEmpty, "unter dem eigenen Schlüssel geht nichts beiseite — \(namen(f.ablage))")
        // In zwei der drei Lagen liegt die unlesbare Planung als Rettungskopie im Klartext daneben: Die Übernahme
        // versiegelt sie nicht still — die Rückfrage nennt sie (E1543, E1547). Wo keine liegt, fragt die App nicht.
        let liegen = klartextNamen(f.ablage)
        #expect(liegen == namen(f.ablage).filter { $0.hasPrefix("planung-beschaedigt-") } && liegen.count == (lage == .dateiFehlt ? 0 : 1),
                "\(namen(f.ablage))")
        #expect(n.rueckfrage?.text == (liegen.isEmpty ? nil : Planungsspeicher.rettungskopienText(liegen)),
                "\(n.rueckfrage?.text ?? "keine Rückfrage")")
        // Solange sie im Klartext liegt, nennt die Übersicht der Verschlüsselung sie — auch wenn der Leser sie nicht
        // deuten kann (E1549).
        #expect(await n.unverschluesselteDateienErmitteln() == liegen, "\(namen(f.ablage))")
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.planung?.titel == "Echt 2", "\(meldungen(r))")
        #expect(bestand(r) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "nach dem Neustart — \(meldungen(r))")
        #expect(liegend(f.ablage)[Self.archivname] == vorher[Self.archivname] && archivkopien(f.ablage).isEmpty,
                "auch nach dem Neustart liegt das Archiv, wie es lag — \(namen(f.ablage))")
        #expect(rettungskopien(f.ablage).isEmpty, "\(namen(f.ablage))")
    }

    @Test("Nach der Übernahme der eigenen Kopie beginnt das Blatt „Lernende“ mit dem liegenden Bestand; „Übernehmen“ schreibt ihn fort (M102-02)",
          arguments: OhnePlanungLage.allCases)
    fileprivate func lernendeNachUebernahme(_ lage: OhnePlanungLage) async throws {
        let f = try fall("lernende-\(lage.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(lage, f)
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        let begonnen = n.lernendenEntwurfBeginnen()
        var entwurf = try #require(begonnen, "das Blatt „Lernende“ lässt sich beginnen — \(meldungen(n))")
        #expect(entwurf.lernende.count == 2, "das Blatt beginnt mit den zwei Personen der Jahresdatei")
        let ausgang = entwurf
        entwurf.lernende.append(Lernender(id: "l-neu", vorname: "Neu", nachname: "Person", angelegt: Self.stempel,
                                          geaendert: Self.stempel, archiviert: ""))
        let grund = n.lernendenUebernehmen(entwurf, ausgang: ausgang)
        #expect(grund == nil, "„Übernehmen“ gelingt — \(grund ?? "")")
        await n.sicherung.entprelltJetzt()
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.lernende.bestand?.lernende.count == 3, "die Jahresdatei trägt danach drei Personen — \(bestand(r))")
    }

    // ── Regel 2: eine Planung unter anderem Schlüssel ─────────────────────

    @Test("„Öffnen …“ mit einer fremden verschlüsselten Planung: geöffnet; jede liegende Nebendatei liegt danach genau einmal als fremd daneben, keine ist überschrieben",
          arguments: OhnePlanungLage.allCases)
    fileprivate func fremdePlanung(_ lage: OhnePlanungLage) async throws {
        let f = try fall("fremd-\(lage.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, vorher) = try await gestartet(lage, f)
        try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.fremdeKopie, material: f.fremdesMaterial,
                               titel: "Fremd", passphrase: Self.fremdePassphrase)
        let gemeldet = try await uebernehmen(n, f.fremdeKopie, passphrase: Self.fremdePassphrase)
        #expect(n.planung?.titel == "Fremd 2" && n.verschluesselungsstand == .an, "\(gemeldet)")
        let kopien = rettungskopien(f.ablage)
        for name in Self.nebendateien {
            let stamm = String(name.dropLast(".json".count))
            let erwartet = try #require(vorher[name])
            #expect(kopien["\(stamm)-fremd"] == [erwartet],
                    "\(name) liegt unverändert und genau einmal als „\(stamm)-fremd-…“ daneben — \(namen(f.ablage))")
        }
        #expect(kopien.count == 3, "keine weitere Rettungskopie — \(namen(f.ablage))")
        // Auch das Archiv der bisherigen Planung liegt unter dem anderen Schlüssel: bewahrt und genannt (R102-W3-04).
        let archiv = try #require(vorher[Self.archivname])
        #expect(liegend(f.ablage)[Self.archivname] == nil && archivkopien(f.ablage) == [archiv],
                "das Archiv liegt unverändert und genau einmal als „archiv-fremd-…“ daneben — \(namen(f.ablage))")
        #expect(gemeldet.contains { $0.hasPrefix("Das Archiv der Lernendenverwaltung ist nicht als Archiv mit dem Schlüssel dieser Planung versiegelt") },
                "\(gemeldet)")
        #expect(bestand(n) == "Sitzpläne 0, Personen keine Jahresdatei, Lesezeichen 0",
                "die fremde Planung beginnt ohne die Nebendaten der bisherigen — \(meldungen(n))")
        #expect(gemeldet.contains { $0.contains("passt nicht zum Schlüssel dieser Planung") }, "\(gemeldet)")
        #expect(!n.nebendateienAusstehend && !n.lernende.aufnahmeOffen)
    }

    // ── Regel 3: die Wege im Klartext bleiben, wie sie sind ───────────────

    @Test("Planung im Klartext öffnen oder neu anlegen: Die verschlüsselten Sitzpläne gehen als fremd beiseite, Lernende und Lesezeichen bleiben liegen; danach lässt sich ein Sitzplan anlegen",
          arguments: OhnePlanungLage.allCases, KlartextAusgang.allCases)
    fileprivate func imKlartext(_ lage: OhnePlanungLage, _ ausgang: KlartextAusgang) async throws {
        let f = try fall("klartext-\(lage.rawValue)-\(ausgang.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, vorher) = try await gestartet(lage, f)
        switch ausgang {
        case .klartextOeffnen:
            let datei = f.draussen("Andere.json")
            try klartext("Andere").write(to: datei, options: [.atomic])
            n.importieren(von: datei)
            #expect(n.planung?.titel == "Andere", "\(meldungen(n))")
        case .neuePlanung:
            try neu(n, "Neu")
            #expect(n.planung?.titel == "Neu", "\(meldungen(n))")
        }
        await n.sicherung.entprelltJetzt()
        #expect(n.verschluesselungsstand == .aus)
        let sitzplaene = try #require(vorher["sitzplaene.json"])
        #expect(rettungskopien(f.ablage) == ["sitzplaene-fremd": [sitzplaene]],
                "nur die Sitzpläne liegen, unverändert, als „sitzplaene-fremd-…“ daneben — \(namen(f.ablage))")
        let jetzt = liegend(f.ablage)
        #expect(jetzt["lernende.json"] == vorher["lernende.json"], "die Jahresdatei liegt, wie sie lag")
        #expect(jetzt["lesezeichen.json"] == vorher["lesezeichen.json"], "der Lesezeichen-Behälter liegt, wie er lag")
        #expect(jetzt[Self.archivname] == vorher[Self.archivname] && archivkopien(f.ablage).isEmpty,
                "das Archiv liegt, wie es lag (R102-W3-04) — \(namen(f.ablage))")
        #expect(!n.nebendateienAusstehend, "die Nebendateien sind geladen")
        try sitzplanLaesstSichAnlegen(n, f)
    }

    @Test("„Neue Planung“ mit Einschalten: Der liegende Lesezeichen-Behälter geht als fremd beiseite, statt überschrieben zu werden (M102-03)",
          arguments: OhnePlanungLage.allCases)
    fileprivate func neuePlanungMitEinschalten(_ lage: OhnePlanungLage) async throws {
        let f = try fall("einschalten-\(lage.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, vorher) = try await gestartet(lage, f)
        _ = try n.verschluesselungVorbereiten(passphrase: Self.neuePassphrase)
        n.verschluesselungsfrage = .vorbereitet
        n.neuePlanung(titel: "Neu", start: try start(), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G7b", "Physik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [], einschalten: n.einschaltenBeimAnlegen)
        await n.sicherung.entprelltJetzt()
        #expect(n.planung?.titel == "Neu" && n.verschluesselungsstand == .an, "\(meldungen(n))")
        let sitzplaene = try #require(vorher["sitzplaene.json"])
        let lesezeichen = try #require(vorher["lesezeichen.json"])
        let lernende = try #require(vorher["lernende.json"])
        let kopien = rettungskopien(f.ablage)
        #expect(kopien["sitzplaene-fremd"] == [sitzplaene], "\(namen(f.ablage))")
        #expect(kopien["lesezeichen-fremd"] == [lesezeichen],
                "der Lesezeichen-Behälter liegt unverändert als „lesezeichen-fremd-…“ daneben — \(namen(f.ablage))")
        #expect(kopien["lernende-fremd"] == [lernende],
                "die Jahresdatei unter dem alten Schlüssel liegt als „lernende-fremd-…“ daneben — \(namen(f.ablage))")
        // Ebenso das Archiv (R102-W3-04).
        let archiv = try #require(vorher[Self.archivname])
        #expect(liegend(f.ablage)[Self.archivname] == nil && archivkopien(f.ablage) == [archiv],
                "das Archiv unter dem alten Schlüssel liegt als „archiv-fremd-…“ daneben — \(namen(f.ablage))")
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.neuePassphrase)
        #expect(r.planung?.titel == "Neu", "\(meldungen(r))")
        #expect(rettungskopien(f.ablage) == kopien, "der Neustart legt nichts Weiteres beiseite — \(namen(f.ablage))")
    }

    // ── Dateien, die sich nicht aufnehmen lassen ──────────────────────────

    @Test("Übernahme über Sitzplänen und Lesezeichen, die sich nicht aufnehmen lassen: Die Planung ist geöffnet, je eine Kopie bewahrt die Datei",
          arguments: Hindernis.allCases)
    fileprivate func nichtAufnehmbar(_ hindernis: Hindernis) async throws {
        let f = try fall("nicht-\(hindernis.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.zweiterStart, f)
        // Nach dem Start, vor der Übernahme: beide Dateien sind keine, die sich unter einem Schlüssel öffnen lassen.
        let sitzplaene: Data, lesezeichen: Data
        switch hindernis {
        case .beschaedigt:
            sitzplaene = Data("kaputt{".utf8)
            lesezeichen = Data("auch kaputt{".utf8)
        case .zuGross:
            sitzplaene = Data(count: Sitzplandienst.hoechstgroesse + 1)
            lesezeichen = Data(count: Ordnerzugriff.hoechstgroesse + 1)
        }
        try sitzplaene.write(to: f.inAblage("sitzplaene.json"), options: [.atomic])
        try lesezeichen.write(to: f.inAblage("lesezeichen.json"), options: [.atomic])
        let abdruecke = liegend(f.ablage)
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "der Weg bleibt offen — \(meldungen(n))")
        let kopien = rettungskopien(f.ablage)
        // Beide Kopien liegen, wie die Dateien lagen — im Klartext: Die Übernahme versiegelt keine Rettungskopie still
        // (E1543).
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("sitzplaene-beschaedigt-") }, "\(namen(f.ablage))")
        #expect(try Data(contentsOf: f.inAblage(kopie)) == sitzplaene, "die Kopie trägt die Byte der Sitzplandatei")
        #expect(kopien["sitzplaene-beschaedigt"] == [try #require(abdruecke["sitzplaene.json"])], "\(namen(f.ablage))")
        #expect(kopien["lesezeichen-beschaedigt"] == [try #require(abdruecke["lesezeichen.json"])], "\(namen(f.ablage))")
        #expect(kopien.count == 2, "\(namen(f.ablage))")
        #expect(bestand(n) == "Sitzpläne 0, Personen 2, Lesezeichen 0", "\(meldungen(n))")
        // Die Gründe stehen ohne Klammer in der Klammer und ohne Punkt in der Klammer (E1522).
        let gruende: (sitzplaene: String, lesezeichen: String) = switch hindernis {
        case .beschaedigt: ("kein lesbares JSON", "kein Behälter")
        case .zuGross: ("mit \(Sitzplandienst.hoechstgroesse / 1024 / 1024) MB ungewöhnlich groß",
                        "mit \(Ordnerzugriff.hoechstgroesse / 1024 / 1024) MB ungewöhnlich groß")
        }
        let zweite = try #require(namen(f.ablage).first { $0.hasPrefix("lesezeichen-beschaedigt-") }, "\(namen(f.ablage))")
        let saetze = [
            "Die Sitzpläne ließen sich nicht öffnen (\(gruende.sitzplaene)). Die Sitzpläne liegen jetzt als „\(kopie)“ "
                + "neben der Planung — bitte neu anlegen.",
            "Der bisherige Behälter der Lesezeichen ließ sich nicht lesen (\(gruende.lesezeichen)). Der Behälter liegt "
                + "als „\(zweite)“ neben der Planung. Die App kennt die darin gemerkten Ordner nicht mehr.",
        ]
        for satz in saetze {
            #expect(gemeldet.contains(satz), "erwartet: \(satz) — gemeldet: \(gemeldet)")
        }
        // Die Rückfrage nennt, was nach der Übernahme im Klartext daneben liegt: die Rettungskopie der unlesbaren Planung
        // und die beiden Kopien, die die Übernahme selbst anlegte (E1547).
        let planungskopie = try #require(namen(f.ablage).first { $0.hasPrefix("planung-beschaedigt-") }, "\(namen(f.ablage))")
        #expect(n.rueckfrage?.text == Planungsspeicher.rettungskopienText([zweite, planungskopie, kopie]),
                "\(n.rueckfrage?.text ?? "keine Rückfrage")")
    }

    @Test("Sitzpläne, die sich schon beim Start nicht lesen lassen, bleiben liegen; die Übernahme gelingt trotzdem")
    func sitzplaeneUnlesbar() async throws {
        let f = try fall("unlesbar")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        let verwaltung = FileManager.default
        // Ohne Planung; unter dem Namen der Sitzpläne liegt ein Ordner — die Datei lässt sich nicht lesen.
        try verwaltung.moveItem(at: f.inAblage("planung.json"), to: f.draussen("planung.json"))
        try verwaltung.moveItem(at: f.inAblage("sitzplaene.json"), to: f.draussen("sitzplaene.json"))
        try verwaltung.createDirectory(at: f.inAblage("sitzplaene.json"), withIntermediateDirectories: false)
        let n = neuerStart(f)
        #expect(n.planung == nil && n.sitzplaene.sperrgrund != nil && !n.sitzplaene.zurueckgestellt, "\(meldungen(n))")
        #expect(n.meldungen.contains { $0.text.hasPrefix("Die Sitzpläne bleiben unangetastet") }, "\(meldungen(n))")
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "der Weg bleibt offen — \(meldungen(n))")
        var istOrdner: ObjCBool = false
        #expect(verwaltung.fileExists(atPath: f.inAblage("sitzplaene.json").path, isDirectory: &istOrdner)
                && istOrdner.boolValue, "was unter dem Namen lag, liegt dort noch")
        #expect(n.lernende.bestand?.lernende.count == 2 && n.zugriff.eintraege.count == 1, "\(bestand(n))")
    }

    /// Dieser Mac arbeitet im Klartext: die Planung „Klar“ mit einem Sitzplan.
    private func klartextMac(_ f: Fall) async throws {
        let a = Planungsspeicher(ablage: Ablage(ordner: f.ablage, merker: f.merker))
        a.starten()
        try neu(a, "Klar")
        a.jetztSichern()
        try sitzplanLaesstSichAnlegen(a, f)
        await a.sicherung.entprelltJetzt()
        a.jetztSichern()
        try #require(!Tresor.istBehaelter(try Data(contentsOf: f.inAblage("sitzplaene.json"))), "Vorbedingung: Klartext")
    }

    /// Dieselbe Planung, anderswo verschlüsselt, als Kopie außerhalb — die Lage entsteht nur über ein zweites Gerät oder
    /// nach dem Aufheben; wer im Klartext arbeitet, hat sonst keine verschlüsselte Kopie seiner Planung.
    private func dieselbeVerschluesselt(_ f: Fall) throws {
        let b = Planungsspeicher(ablage: Ablage(ordner: f.fremdeAblage, merker: Merkerattrappe()))
        b.starten()
        b.importieren(von: f.inAblage("planung.json"))
        try b.pruefverschluesselung(Self.passphrase)
        let tresor = try #require(b.tresor), planung = try #require(b.planung)
        try #require(planung.titel == "Klar")
        try tresor.versiegeln(try Planungsdatei.schreiben(planung), inhalt: .planung, ziel: .kopie)
            .write(to: f.kopie, options: [.atomic])
    }

    /// Die Planung dieses Macs ist fort, die Sitzpläne liegen noch im Klartext — dann „Öffnen …“ mit `datei`.
    private func ohnePlanungUebernommen(_ f: Fall, _ datei: URL, passphrase: String) async throws -> Planungsspeicher {
        for name in namen(f.ablage) where name.hasPrefix("planung") {
            try FileManager.default.moveItem(at: f.inAblage(name), to: f.draussen(name))
        }
        let n = neuerStart(f)
        try #require(n.planung == nil && n.nebendateienAusstehend, "Vorbedingung: ohne Planung")
        try await uebernehmen(n, datei, passphrase: passphrase)
        return n
    }

    @Test("Übernahme über Sitzplänen im Klartext: Sie werden nicht still übernommen — die Rückfrage entscheidet (E1531)",
          arguments: KlartextAntwort.allCases)
    fileprivate func klartextSitzplaene(_ antwort: KlartextAntwort) async throws {
        let f = try fall("klartext-sitzplaene-\(antwort.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        try dieselbeVerschluesselt(f)
        let klartext = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        let n = try await ohnePlanungUebernommen(f, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Klar" && n.verschluesselungsstand == .an, "der Weg bleibt offen — \(meldungen(n))")
        // Nichts ist übernommen: Die Datei liegt im Klartext, wie sie lag, und die Rückfrage steht.
        #expect(try Data(contentsOf: f.inAblage("sitzplaene.json")) == klartext, "die Datei liegt, wie sie lag")
        #expect(n.sitzplaene.klartextUnbestaetigt && rettungskopien(f.ablage).isEmpty, "\(namen(f.ablage))")
        let frage = try #require(n.rueckfrage, "die Rückfrage steht — \(meldungen(n))")
        #expect(frage.bestaetigung == "Versiegeln" && frage.ablehnung == "Beiseitelegen" && frage.ort == .hauptansicht)
        #expect(frage.text == Self.sitzplanfrage, "der Wortlaut aus E1540 — \(frage.text)")
        // Bis zur Antwort trägt die Sitzung die Pläne nicht, und kein Sitzplan lässt sich anlegen oder öffnen (E1544):
        // Nichts geht über die Datei.
        let klasse = try #require(n.planung?.klassen.first)
        #expect(n.sitzplaene.plaene.isEmpty && n.sitzplan(fuer: klasse.id) == nil, "\(bestand(n))")
        let abgewiesen = n.sitzplaene.setzen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Dana Demir"]), fuer: klasse.id)
        #expect(abgewiesen == Sitzplandienst.unbestaetigtHinweis, "\(abgewiesen ?? "gesetzt")")
        n.sitzplanOeffnen(klasse: klasse.id)
        #expect(n.offenerDialog == nil && n.meldungen.last?.text == Sitzplandienst.unbestaetigtHinweis, "\(meldungen(n))")
        #expect(try Data(contentsOf: f.inAblage("sitzplaene.json")) == klartext, "die Datei liegt weiter, wie sie lag")
        switch antwort {
        case .versiegeln:
            n.rueckfrageBeantworten(true)
            #expect(n.rueckfrage == nil && !n.sitzplaene.klartextUnbestaetigt && n.sitzplaene.plaene.count == 1,
                    "\(meldungen(n))")
            #expect(Tresor.istBehaelter(try Data(contentsOf: f.inAblage("sitzplaene.json"))), "erst jetzt versiegelt")
            #expect(n.meldungen.contains { $0.text == "1 Sitzplan ist jetzt versiegelt." }, "\(meldungen(n))")
            let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
            #expect(r.sitzplaene.plaene.count == 1 && r.rueckfrage == nil, "\(meldungen(r))")
        case .beiseitelegen:
            n.rueckfrageBeantworten(false)
            #expect(n.rueckfrage == nil && !n.sitzplaene.klartextUnbestaetigt && n.sitzplaene.plaene.isEmpty,
                    "\(meldungen(n))")
            let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("sitzplaene-unerwartet-") }, "\(namen(f.ablage))")
            #expect(try Data(contentsOf: f.inAblage(kopie)) == klartext, "die Kopie trägt die Byte der Datei")
            #expect(!FileManager.default.fileExists(atPath: f.inAblage("sitzplaene.json").path), "unter dem Namen liegt nichts mehr")
            let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
            #expect(r.sitzplaene.plaene.isEmpty && r.rueckfrage == nil, "\(meldungen(r))")
        }
    }

    @Test("Übernahme einer fremden Planung über Sitzplänen im Klartext: „Versiegeln“ nimmt sie auf, und ein Plan ohne Klasse geht mit einer Rettungskopie")
    func klartextSitzplaeneFremdePlanung() async throws {
        let f = try fall("klartext-fremd")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.fremdeKopie, material: f.fremdesMaterial,
                               titel: "Fremd", passphrase: Self.fremdePassphrase)
        let klartext = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        let n = try await ohnePlanungUebernommen(f, f.fremdeKopie, passphrase: Self.fremdePassphrase)
        #expect(n.planung?.titel == "Fremd 2" && n.verschluesselungsstand == .an, "der Weg bleibt offen — \(meldungen(n))")
        #expect(try Data(contentsOf: f.inAblage("sitzplaene.json")) == klartext, "die Datei liegt, wie sie lag")
        try #require(n.rueckfrage != nil && n.sitzplaene.klartextUnbestaetigt, "die Rückfrage steht — \(meldungen(n))")
        n.rueckfrageBeantworten(true)
        #expect(n.rueckfrage == nil && n.sitzplaene.plaene.isEmpty, "der Plan gehört zu keiner Klasse dieser Planung — \(meldungen(n))")
        #expect(namen(f.ablage).contains { $0.hasPrefix("sitzplaene-verwaist-") }, "\(namen(f.ablage))")
        #expect(n.meldungen.contains { $0.text.hasPrefix("Ein Sitzplan ohne Klasse wurde entfernt") }, "\(meldungen(n))")
    }

    @Test("Bleibt die Rückfrage unbeantwortet, bleibt die Datei im Klartext liegen: Kein Übergang geht über sie, und der nächste Start fragt wieder")
    func klartextSitzplaeneUnbeantwortet() async throws {
        let f = try fall("klartext-offen")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        try dieselbeVerschluesselt(f)
        let klartext = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        let n = try await ohnePlanungUebernommen(f, f.kopie, passphrase: Self.passphrase)
        try #require(n.rueckfrage != nil && n.sitzplaene.klartextUnbestaetigt, "die Rückfrage steht — \(meldungen(n))")
        // Der Hinweis sagt, was dieser Test unten misst: Der nächste Start fragt erneut (W6-19, E1602).
        #expect(n.sitzplaene.sperrhinweis == "Die Sitzpläne liegen im Klartext neben der versiegelten Planung und sind noch "
                + "nicht übernommen. Beim nächsten Start fragt die App erneut.", "\(n.sitzplaene.sperrhinweis ?? "kein Hinweis")")
        // Kein Übergang versiegelt, was der Nutzer nicht bestätigt hat (E43, F04): Die Passphrase bleibt die alte.
        // Der Übergang nennt, woran er scheitert (R102-W3-03).
        _ = try n.passphraseAendern(alt: Self.passphrase, neu: Self.neuePassphrase)
        // Der Grund trägt einen Doppelpunkt in seiner Klammer: Sätze nach dem Vorgang (R15, E1748), im ganzen Wortlaut.
        #expect(n.meldungen.contains { $0.text == "Passphrase nicht geändert. Die Sitzpläne ließen sich nicht versiegeln. Die "
                    + "Frage zu den Sitzplänen ist noch offen: versiegeln oder beiseitelegen. Die Planung bleibt, wie sie war." },
                "\(meldungen(n))")
        #expect(try Data(contentsOf: f.inAblage("sitzplaene.json")) == klartext, "die Datei liegt, wie sie lag")
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.planung?.titel == "Klar" && r.rueckfrage?.bestaetigung == "Versiegeln" && r.sitzplaene.klartextUnbestaetigt,
                "der nächste Start fragt wieder — \(meldungen(r))")
        #expect(n.sitzplaene.plaene.isEmpty && r.sitzplaene.plaene.isEmpty, "bis zur Antwort trägt keine Sitzung die Pläne (E1544)")
        #expect(try Data(contentsOf: f.inAblage("sitzplaene.json")) == klartext, "auch nach dem Neustart")
    }

    @Test("W7-14 (E1694): Ein unlesbarer Ordner der Ablage sperrt ohne den Ausweg eines Übergangs; mit Recht startet die App wie sonst",
          arguments: ["ordnerOhneRecht", "elternOhneRecht"])
    func ordnerDerAblageUnlesbar(_ lage: String) async throws {
        let f = try fall("w714-\(lage)")
        let ziel = lage == "ordnerOhneRecht" ? f.ablage : f.wurzel
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ziel.path)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        try await klartextMac(f)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: ziel.path)
        let n = neuerStart(f)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ziel.path)
        #expect(n.planung == nil)
        #expect(n.blockadeOffen && !n.blockadeRaeumbar, "gesperrt, aber ohne „Unterbrochenen Übergang beiseitelegen …“")
        let grund = "Der Ordner der Ablage ließ sich nicht lesen (keine Berechtigung)"
        #expect(n.meldungen.contains { $0.text == grund + ". Die App lädt nichts, schreibt nichts und ändert nichts. "
                    + "Bitte prüfen, ob sich der Ordner der Ablage im Finder öffnen lässt, und die App neu starten." },
                Comment(rawValue: meldungen(n)))
        #expect(n.sperrhinweis == "Die Ablage ist gesperrt: " + grund + ". Bitte prüfen, ob sich der Ordner der Ablage im "
                    + "Finder öffnen lässt, und die App neu starten; bis dahin legt die App nichts an und öffnet nichts.")
        // „Neue Planung …“ verweist hier nicht auf den fehlenden Menüpunkt, sondern nennt den Sperrhinweis (W1-01, E1784).
        #expect(n.neubeginnHinweis == n.sperrhinweis, Comment(rawValue: n.neubeginnHinweis))
        let r = neuerStart(f)
        #expect(r.planung?.titel == "Klar" && !r.blockadeOffen, "mit Recht: wie ein gewöhnlicher Start")
    }

    @Test("W6-18 (E1595): Ist die Verschlüsselung eingeschaltet und die Lernendenverwaltung noch versiegelt, nennt das Einlesen eines Exports den Hinweis der Lage als Warnung (W1-02, E1785) — nicht die Aufforderung zum Einschalten")
    func einlesenBeiVersiegelterLernendenverwaltung() async throws {
        let f = try fall("einlesen-versiegelt")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        // Ein Behälter der Lernendenverwaltung, wie ihn „Öffnen …“ liest.
        let export = try Data(contentsOf: f.inAblage("lernende.json"))
        let n = neuerStart(f)
        try #require(n.entsperrungOffen && n.tresor == nil && n.lernende.quelle == .zu,
                     "Vorbedingung: eingeschaltet, noch nicht entsperrt — \(meldungen(n))")
        let versiegelt = "Die Lernendenverwaltung ist noch versiegelt — bitte zuerst die Planung entsperren."
        let grund = try #require(n.lernendenEinlesenAusgeschlossen, "das Einlesen ist ausgeschlossen")
        #expect(grund.text == versiegelt && grund.art == .warnung, "\(grund.text)")
        n.lernendenEinlesen(daten: export, von: f.draussen("Lernende 2026.json"))
        #expect(n.meldungen.last?.text == versiegelt && n.meldungen.last?.art == .warnung, "\(meldungen(n))")
        #expect(!n.meldungen.contains { $0.text == Planungsspeicher.lernendenSperrtext },
                "keine Aufforderung zum Einschalten, wenn sie schon eingeschaltet ist")
    }

    @Test("Verschlüsselung einschalten über einer Planung im Klartext: Ihre Sitzpläne und Rettungskopien kommen mit unter den Schlüssel, ohne Rückfrage (E1531, E1543)")
    func einschaltenNimmtSitzplaeneMit() async throws {
        let f = try fall("einschalten-sitzplaene")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        // Dazu eine Rettungskopie im Klartext — sie gehört zur eigenen, bis dahin unverschlüsselten Ablage.
        let rettung = "planung-beschaedigt-2026-11-30-100000.json"
        try Data("kaputt{".utf8).write(to: f.inAblage(rettung), options: [.atomic])
        let n = neuerStart(f)
        try #require(n.planung?.titel == "Klar" && n.sitzplaene.plaene.count == 1, "Vorbedingung: Klartext-Planung mit einem Sitzplan")
        try n.pruefverschluesselung(Self.passphrase)
        #expect(n.verschluesselungsstand == .an && n.rueckfrage == nil && !n.sitzplaene.klartextUnbestaetigt, "\(meldungen(n))")
        let liegt = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        #expect(n.sitzplaene.plaene.count == 1 && Tresor.istBehaelter(liegt), "der Sitzplan gilt und liegt versiegelt — \(meldungen(n))")
        // Das Einschalten versiegelt die eigene Ablage samt ihren Rettungskopien wie bisher (E1399, E1403) — nur die
        // Übernahme einer Planung in eine Ablage ohne eigene lässt Klartext liegen und fragt (E1543).
        let tresor = try #require(n.tresor)
        let bewahrt = try tresor.oeffnen(try Data(contentsOf: f.inAblage(rettung)))
        #expect(bewahrt == Data("kaputt{".utf8) && klartextNamen(f.ablage).isEmpty, "\(namen(f.ablage))")
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.sitzplaene.plaene.count == 1 && r.rueckfrage == nil, "\(meldungen(r))")
    }

    // ── Rettungskopien im Klartext (E1543, E1547) ─────────────────────────

    /// Zwei Rettungskopien im Klartext und eine leere Datei im Register — gelegt nach dem Start, vor der Übernahme.
    private func rettungskopienLegen(_ f: Fall) throws -> [String: Data] {
        let kopien = [
            "lernende-alt-2026-11-30-100000.json": Data(#"{"alt":true}"#.utf8),
            "sitzplaene-unerwartet-2026-11-30-100000.json": Data("kaputt{".utf8),
        ]
        for (name, daten) in kopien { try daten.write(to: f.inAblage(name), options: [.atomic]) }
        try Data().write(to: f.inAblage("archiv-leer-2026-11-30-100000.json"), options: [.atomic])
        return kopien
    }

    @Test("Übernahme über Rettungskopien im Klartext: Sie werden nicht still versiegelt — eine eigene Rückfrage entscheidet, einmal (E1543, E1547)",
          arguments: RettungAntwort.allCases)
    fileprivate func rettungskopienRueckfrage(_ antwort: RettungAntwort) async throws {
        let f = try fall("rettungskopien-\(antwort.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        let gelegt = try rettungskopienLegen(f)
        let erwartet = gelegt.keys.sorted()
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "der Weg bleibt offen — \(meldungen(n))")
        #expect(bestand(n) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "\(meldungen(n))")
        // Nichts ist versiegelt: Jede Rettungskopie liegt Byte für Byte, wie sie lag, und die Rückfrage nennt beide.
        for (name, daten) in gelegt {
            #expect(try Data(contentsOf: f.inAblage(name)) == daten, "\(name) liegt, wie sie lag")
        }
        let frage = try #require(n.rueckfrage, "die Rückfrage steht — \(meldungen(n))")
        #expect(frage.bestaetigung == "Versiegeln" && frage.ablehnung == "Liegen lassen" && frage.ort == .hauptansicht)
        #expect(frage.text == "2 Rettungskopien liegen im Klartext neben der versiegelten Planung: "
                + "„lernende-alt-2026-11-30-100000.json“, „sitzplaene-unerwartet-2026-11-30-100000.json“. "
                + "Jetzt versiegeln oder liegen lassen?\n\nVersiegelt sind sie nur noch mit dem Schlüssel dieser Planung "
                + "lesbar. Liegen gelassene Rettungskopien bleiben im Klartext; die Übersicht der Verschlüsselung unter "
                + "„Einstellungen“ nennt sie.", "der Wortlaut aus E1553 — \(frage.text)")
        let tresor = try #require(n.tresor)
        switch antwort {
        case .versiegeln:
            n.rueckfrageBeantworten(true)
            for (name, daten) in gelegt {
                let liegt = try Data(contentsOf: f.inAblage(name))
                try #require(Tresor.istBehaelter(liegt), "\(name) liegt versiegelt")
                let offen = try tresor.oeffnen(liegt)
                #expect(offen == daten, "\(name) trägt unter dem Schlüssel dieselben Byte")
            }
            #expect(n.meldungen.last?.text == "2 Rettungskopien sind jetzt versiegelt." && n.rueckfrage == nil, "\(meldungen(n))")
            #expect(klartextNamen(f.ablage).isEmpty, "nichts liegt mehr im Klartext — \(namen(f.ablage))")
        case .liegenLassen:
            let vorher = n.meldungen.count
            n.rueckfrageBeantworten(false)
            for (name, daten) in gelegt {
                #expect(try Data(contentsOf: f.inAblage(name)) == daten, "\(name) liegt weiter, wie sie lag")
            }
            #expect(n.meldungen.count == vorher && n.rueckfrage == nil, "\(meldungen(n))")
            // Der Satz der Rückfrage hält: Die Übersicht nennt beide — auch die, die der Leser nicht deuten kann (E1549).
            #expect(await n.unverschluesselteDateienErmitteln() == erwartet, "\(namen(f.ablage))")
        }
        // Die leere Datei bleibt, wie sie ist — sie stand nicht in der Rückfrage.
        #expect(try Data(contentsOf: f.inAblage("archiv-leer-2026-11-30-100000.json")).isEmpty)
        // Gefragt wird einmal: Der nächste Start fragt nicht wieder, und was liegen blieb, liegt weiter im Klartext.
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.planung?.titel == "Echt 2" && r.rueckfrage == nil, "\(meldungen(r))")
        #expect(klartextNamen(f.ablage) == (antwort == .liegenLassen ? erwartet : []), "\(namen(f.ablage))")
        #expect(await r.unverschluesselteDateienErmitteln() == (antwort == .liegenLassen ? erwartet : []),
                "die Übersicht nach dem Neustart — \(namen(f.ablage))")
    }

    @Test("„Versiegeln“ über einer Rettungskopie, die inzwischen fort ist: Die übrige wird versiegelt, die fehlende genannt")
    func rettungskopieFortVorDerAntwort() async throws {
        let f = try fall("rettungskopie-fort")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        _ = try rettungskopienLegen(f)
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        try #require(n.rueckfrage?.ablehnung == "Liegen lassen", "die Rückfrage steht — \(meldungen(n))")
        let fort = "lernende-alt-2026-11-30-100000.json", bleibt = "sitzplaene-unerwartet-2026-11-30-100000.json"
        try FileManager.default.moveItem(at: f.inAblage(fort), to: f.draussen(fort))
        n.rueckfrageBeantworten(true)
        #expect(Tresor.istBehaelter(try Data(contentsOf: f.inAblage(bleibt))), "\(namen(f.ablage))")
        let saetze = [
            "1 Rettungskopie ist jetzt versiegelt.",
            "Eine Rettungskopie ließ sich nicht versiegeln: „\(fort)“ (nicht mehr da).",
        ]
        for satz in saetze {
            #expect(n.meldungen.contains { $0.text == satz }, "erwartet: \(satz) — gemeldet: \(meldungen(n))")
        }
        #expect(!FileManager.default.fileExists(atPath: f.inAblage(fort).path), "nichts wird neu angelegt")
    }

    @Test("„Versiegeln“ unter einer Schreibsperre der Ablage: Jede Rettungskopie steht mit dem Grund in der Bilanz, keine wird angefasst (Z9-BN1-05)")
    func rettungskopienUnterDerSperre() throws {
        let f = try fall("rettungskopien-sperre")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let ablage = Ablage(ordner: f.ablage)
        let kopien = ["lernende-alt-2026-11-30-100000.json", "sitzplaene-unerwartet-2026-11-30-100000.json"]
        for name in kopien { try Data("kaputt{".utf8).write(to: f.inAblage(name), options: [.atomic]) }
        // Wie solange ein Übergang übergeben, aber nicht eingesetzt ist (E62).
        let grund = "ein Übergang ist noch nicht eingesetzt"
        ablage.schreibsperre = { grund }
        let bilanz = ablage.klartextImRegisterVersiegeln(kopien, mit: Tresor.neu(), hoechstens: Sicherungsdienst.lesedecke)
        #expect(bilanz.umgestellt.isEmpty && bilanz.uebrig.map(\.name) == kopien, "\(bilanz.beschreibung)")
        #expect(Planungsspeicher.rettungskopienUebrigText(bilanz)
                == "2 Rettungskopien ließen sich nicht versiegeln: „\(kopien[0])“ (\(grund)), „\(kopien[1])“ (\(grund)).",
                "\(Planungsspeicher.rettungskopienUebrigText(bilanz))")
        for name in kopien {
            #expect(try Data(contentsOf: f.inAblage(name)) == Data("kaputt{".utf8), "\(name) liegt, wie sie lag")
        }
    }

    @Test("Sitzpläne und eine Rettungskopie im Klartext: erst die Rückfrage zu den Sitzplänen, nach ihrer Antwort die zur Rettungskopie — ohne die eben beiseitegelegte Datei",
          arguments: KlartextAntwort.allCases)
    fileprivate func beideRueckfragen(_ antwort: KlartextAntwort) async throws {
        let f = try fall("beide-\(antwort.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        try dieselbeVerschluesselt(f)
        // Eine ältere Rettungskopie im Klartext — etwa von einem früheren „Beiseitelegen“.
        let rettung = "sitzplaene-unerwartet-2026-11-30-100000.json", alt = Data("kaputt{".utf8)
        try alt.write(to: f.inAblage(rettung), options: [.atomic])
        let klartext = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        let n = try await ohnePlanungUebernommen(f, f.kopie, passphrase: Self.passphrase)
        // Erst die Sitzpläne; die zweite Rückfrage wartet auf diese Antwort.
        let erste = try #require(n.rueckfrage, "die Rückfrage zu den Sitzplänen steht — \(meldungen(n))")
        #expect(erste.text == Self.sitzplanfrage && n.sitzplaene.klartextUnbestaetigt, "\(erste.text)")
        #expect(try Data(contentsOf: f.inAblage(rettung)) == alt, "die Rettungskopie liegt, wie sie lag")
        n.rueckfrageBeantworten(antwort == .versiegeln)
        #expect(!n.sitzplaene.klartextUnbestaetigt && n.sitzplaene.plaene.count == (antwort == .versiegeln ? 1 : 0),
                "\(meldungen(n))")
        let zweite = try #require(n.rueckfrage, "die Rückfrage zur Rettungskopie steht — \(meldungen(n))")
        #expect(zweite.ablehnung == "Liegen lassen", "\(zweite.text)")
        #expect(zweite.text == "1 Rettungskopie liegt im Klartext neben der versiegelten Planung: „\(rettung)“. "
                + "Jetzt versiegeln oder liegen lassen?\n\nVersiegelt ist sie nur noch mit dem Schlüssel dieser Planung "
                + "lesbar. Eine liegen gelassene Rettungskopie bleibt im Klartext; die Übersicht der Verschlüsselung unter "
                + "„Einstellungen“ nennt sie.", "der Wortlaut aus E1553 — \(zweite.text)")
        #expect(try Data(contentsOf: f.inAblage(rettung)) == alt, "bis zur Antwort liegt sie, wie sie lag")
        n.rueckfrageBeantworten(true)
        let versiegelt = try Data(contentsOf: f.inAblage(rettung))
        #expect(Tresor.istBehaelter(versiegelt) && n.rueckfrage == nil, "\(namen(f.ablage))")
        #expect(n.meldungen.last?.text == "1 Rettungskopie ist jetzt versiegelt.", "\(meldungen(n))")
        if antwort == .beiseitelegen {
            // Die eben beiseitegelegten Sitzpläne bleiben im Klartext: Über sie hat der Nutzer gerade entschieden.
            let neue = try #require(namen(f.ablage).first { $0.hasPrefix("sitzplaene-unerwartet-") && $0 != rettung },
                                    "\(namen(f.ablage))")
            #expect(try Data(contentsOf: f.inAblage(neue)) == klartext, "die beiseitegelegte Datei trägt die Byte der Sitzpläne")
        }
    }

    // Kein Ziel, sondern eine hingenommene Grenze (M102-04; E1552: dokumentieren): Fehlt `planung.json` und liegt die
    // Fassung davor, ersetzt das erste Sichern nach einer Übernahme sie — ohne Kopie, wie in 2.9.5. Die Prüfung hält
    // fest, dass die Rückfrage sie nicht nennt und was danach unter dem Namen liegt. Ob die Übernahme sie vorher
    // versiegelt, zeigt sie nicht.
    @Test("Bekannte Grenze (M102-04, E1552): Eine Fassung davor im Klartext steht nicht in der Rückfrage, und nach dem ersten Sichern liegt unter ihrem Namen ein Behälter")
    func fassungDavorImKlartext() async throws {
        let f = try fall("vorher-klartext")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        try dieselbeVerschluesselt(f)
        let alt = try Data(contentsOf: f.inAblage("planung.json"))
        for name in namen(f.ablage) where name.hasPrefix("planung") || name == "sitzplaene.json" {
            try FileManager.default.moveItem(at: f.inAblage(name), to: f.draussen(name))
        }
        try alt.write(to: f.inAblage("planung-vorher.json"), options: [.atomic])
        let n = neuerStart(f)
        try #require(n.planung == nil && n.nebendateienAusstehend, "Vorbedingung: ohne Planung")
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Klar" && n.verschluesselungsstand == .an && n.rueckfrage == nil,
                "geöffnet, keine Rückfrage — \(n.rueckfrage?.text ?? meldungen(n))")
        // Über die Fassung davor geht das Sichern: Unter dem Namen liegt danach der vorige Stand dieser Planung, versiegelt.
        let vorher = try Data(contentsOf: f.inAblage("planung-vorher.json"))
        #expect(Tresor.istBehaelter(vorher) && klartextNamen(f.ablage).isEmpty, "\(namen(f.ablage))")
    }

    @Test("Bekannte Grenze (M102-04, E1552), der Hauptfall: Die Übernahme lässt der versiegelten Fassung davor ihren Stand; das erste Sichern danach ersetzt ihn durch den übernommenen — der bisherige ist fort, ohne Kopie")
    func fassungDavorVersiegelt() async throws {
        let f = try fall("vorher-versiegelt")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        let alt = try Data(contentsOf: f.inAblage("planung-vorher.json"))
        // Zuerst ohne das entprellte Sichern: Gleich nach der Übernahme trägt die Fassung davor noch ihren Stand
        // (gemessen am 02.12.2026, RR102-W3-01).
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase, sichern: false)
        #expect(n.planung?.titel == "Echt 2", "die Übernahme ist an dieser Stelle vollzogen — \(meldungen(n))")
        let tresor = try #require(n.tresor)
        func titel(_ daten: Data) throws -> String {
            try Planungsdatei.lesenMitBilanz(try tresor.oeffnen(daten)).0.titel
        }
        let vorher = try titel(alt)
        let uebernommen = try titel(try Data(contentsOf: f.inAblage("planung-vorher.json")))
        #expect(vorher == "Echt" && uebernommen == "Echt", "gleich nach der Übernahme liegt der bisherige Stand noch — vorher „\(vorher)“, danach „\(uebernommen)“")
        // Das erste Sichern schiebt wie jedes Sichern den Stand von `planung.json` unter den Namen der Fassung davor.
        await n.sicherung.entprelltJetzt()
        let danach = try titel(try Data(contentsOf: f.inAblage("planung-vorher.json")))
        // Unerwünscht, aber hingenommen und dokumentiert: Der Stand „Echt“ ist danach fort.
        #expect(danach == "Echt 2", "nach dem ersten Sichern liegt unter dem Namen der übernommene Stand — „\(danach)“")
        #expect(namen(f.ablage).filter { $0.hasPrefix("planung") } == ["planung-vorher.json", "planung.json"],
                "keine Kopie der bisherigen Fassung davor — \(namen(f.ablage))")
    }

    // ── Eine Übernahme, die nicht zustande kommt ──────────────────────────

    @Test("Eine abgewiesene Übernahme ändert weder die Nebendateien noch die Sitzung; der zweite Versuch in derselben Sitzung gelingt")
    func abgewieseneUebernahme() async throws {
        let f = try fall("abgewiesen")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, vorher) = try await gestartet(.zweiterStart, f)
        // Der Übergang entsteht nicht — nachdem der Sitzplandienst seine Datei schon aufgenommen hat.
        try hindernisLegen(f)
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung == nil && n.verschluesselungsstand == .aus, "\(gemeldet)")
        #expect(gemeldet.contains { $0.contains("wurde nicht geöffnet") }, "\(gemeldet)")
        #expect(n.nebendateienAusstehend && n.sitzplaene.plaene.isEmpty && n.lernende.bestand == nil,
                "die Sitzung trägt nichts aus dem abgewiesenen Übergang")
        let jetzt = liegend(f.ablage)
        #expect(jetzt["sitzplaene.json"] == vorher["sitzplaene.json"] && jetzt["lernende.json"] == vorher["lernende.json"]
                && jetzt[Self.archivname] == vorher[Self.archivname],
                "Sitzpläne, Jahresdatei und Archiv liegen, wie sie lagen")
        #expect(rettungskopien(f.ablage).isEmpty, "\(namen(f.ablage))")
        // Das Hindernis fort, der Behälter zurück — der zweite Versuch in derselben Sitzung.
        try hindernisRaeumen(f)
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "\(meldungen(n))")
        #expect(bestand(n) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "\(meldungen(n))")
        #expect(rettungskopien(f.ablage).isEmpty, "\(namen(f.ablage))")
    }

    @Test("Abgewiesene Übernahme einer fremden Planung: Die Dateien liegen, wie sie lagen; die schon bewahrte Kopie bleibt")
    func abgewieseneFremde() async throws {
        let f = try fall("abgewiesen-fremd")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, vorher) = try await gestartet(.zweiterStart, f)
        try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.fremdeKopie, material: f.fremdesMaterial,
                               titel: "Fremd", passphrase: Self.fremdePassphrase)
        try hindernisLegen(f)
        try await uebernehmen(n, f.fremdeKopie, passphrase: Self.fremdePassphrase)
        #expect(n.planung == nil && n.verschluesselungsstand == .aus, "\(meldungen(n))")
        let jetzt = liegend(f.ablage)
        #expect(jetzt["sitzplaene.json"] == vorher["sitzplaene.json"] && jetzt["lernende.json"] == vorher["lernende.json"]
                && jetzt[Self.archivname] == vorher[Self.archivname],
                "Sitzpläne, Jahresdatei und Archiv liegen, wie sie lagen")
        let sitzplaene = try #require(vorher["sitzplaene.json"])
        #expect(rettungskopien(f.ablage) == ["sitzplaene-fremd": [sitzplaene]],
                "dazugekommen ist nur die Kopie der Sitzpläne — \(namen(f.ablage))")
        try hindernisRaeumen(f)
        try await uebernehmen(n, f.fremdeKopie, passphrase: Self.fremdePassphrase)
        #expect(n.planung?.titel == "Fremd 2" && n.verschluesselungsstand == .an, "\(meldungen(n))")
        let kopien = rettungskopien(f.ablage)
        for name in Self.nebendateien {
            let stamm = String(name.dropLast(".json".count))
            let erwartet = try #require(vorher[name])
            #expect(Set(kopien["\(stamm)-fremd"] ?? []) == [erwartet],
                    "\(name) ist bewahrt; jede Kopie trägt dieselben Byte — \(namen(f.ablage))")
        }
    }

    // ── Der Rückweg von Hand ──────────────────────────────────────────────

    @Test("planung.json von Hand zurückgelegt: Nach dem Neustart und dem Entsperren ist alles da (F101-01)")
    func zurueckgelegt() async throws {
        let f = try fall("zurueck")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        try FileManager.default.moveItem(at: f.draussen("planung.json"), to: f.inAblage("planung.json"))
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.planung?.titel == "Echt 2", "\(meldungen(r))")
        #expect(bestand(r) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "\(meldungen(r))")
        #expect(rettungskopien(f.ablage).isEmpty, "\(namen(f.ablage))")
    }

    // ── Wege, die ohne Schlüssel eine Planung setzen ──────────────────────

    @Test("Rettung der Fassung davor im Klartext: Danach sind die Nebendateien geladen, und ein Sitzplan lässt sich anlegen")
    func rettungImKlartext() async throws {
        let f = try fall("rettung-klartext")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let a = Planungsspeicher(ablage: Ablage(ordner: f.ablage, merker: f.merker))
        a.starten()
        try neu(a, "Klar")
        a.jetztSichern()
        #expect(a.aendern("Titel ändern") { $0.titel = "Klar 2" })
        a.jetztSichern()
        try sitzplanLaesstSichAnlegen(a, f)
        await a.sicherung.entprelltJetzt()
        try #require(FileManager.default.fileExists(atPath: f.inAblage("planung-vorher.json").path),
                     "Vorbedingung: die Fassung davor liegt")
        try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic])
        let n = neuerStart(f)
        #expect(n.planung?.titel == "Klar", "die Fassung davor ist geladen — \(meldungen(n))")
        #expect(!n.nebendateienAusstehend && n.sitzplaene.plaene.count == 1, "die Sitzpläne sind geladen — \(meldungen(n))")
        try sitzplanLaesstSichAnlegen(n, f)
    }

    // ── Kontrolle: der erste Start in einem leeren Ordner (E702, E707, E715) ──

    @Test("Kontrolle: Im leeren Ordner lässt sich die verschlüsselte Kopie öffnen — der Umzug auf einen neuen Mac")
    func leererOrdnerKopie() async throws {
        let f = try fall("leer-kopie")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        // Die Kopie stammt aus einer zweiten, eingerichteten Ablage — in dieser liegt nichts.
        try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.kopie, material: f.fremdesMaterial)
        let n = neuerStart(f)
        try #require(n.planung == nil && namen(f.ablage).isEmpty, "Vorbedingung: der erste Start im leeren Ordner")
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "\(meldungen(n))")
        #expect(!n.nebendateienAusstehend && !n.lernende.aufnahmeOffen)
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.planung?.titel == "Echt 2", "\(meldungen(r))")
        #expect(rettungskopien(f.ablage).isEmpty, "\(namen(f.ablage))")
    }

    @Test("Kontrolle: Im leeren Ordner lässt sich eine neue Planung anlegen und danach ein Sitzplan")
    func leererOrdnerNeu() async throws {
        let f = try fall("leer-neu")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let n = neuerStart(f)
        try neu(n, "Neu")
        await n.sicherung.entprelltJetzt()
        #expect(n.planung?.titel == "Neu" && n.verschluesselungsstand == .aus, "\(meldungen(n))")
        #expect(namen(f.ablage).contains("planung.json"), "\(namen(f.ablage))")
        #expect(!n.nebendateienAusstehend, "die Nebendateien sind geladen")
        try sitzplanLaesstSichAnlegen(n, f)
    }

    // ── Die Lesezeichen für sich ──────────────────────────────────────────

    @Test("Lesezeichen: Der Vorrat aus den Einstellungen und der Behälter auf der Platte kommen zusammen — erst nach der Marke")
    func lesezeichenVereint() throws {
        let f = try fall("vereint")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let ablage = Ablage(ordner: f.ablage)
        let t = Tresor.neu()
        try t.passphraseSetzen(Self.passphrase, runden: Tresor.rundenMindestens)
        // Auf der Platte: ein Behälter unter dem Schlüssel mit dem Ordner „material“.
        let frueher = Ordnerzugriff(ablage: ablage, einstellungen: nil)
        _ = frueher.oeffnen(mit: t, stempel: "s")
        _ = try frueher.merken(f.material)
        // Der Behälter trägt einen anderen Zielordner als die Sitzung (R102-W3-07).
        frueher.zielordner = f.fremdeAblage.path
        try #require(Tresor.istBehaelter(try Data(contentsOf: ablage.lesezeichen)), "Vorbedingung: der Behälter liegt")
        let gelegt = Ordnerzugriff(ablage: ablage, einstellungen: nil)
        _ = gelegt.oeffnen(mit: t, stempel: "s")
        try #require(gelegt.zielordner == f.fremdeAblage.path, "Vorbedingung: der Behälter trägt den anderen Zielordner")
        // In den Einstellungen dieses Macs: der Ordner „fremdes-material“ und ein Zielordner.
        let einstellungen = Einstellungsattrappe()
        let dienst = Ordnerzugriff(ablage: ablage, einstellungen: einstellungen)
        _ = try dienst.merken(f.fremdesMaterial)
        dienst.zielordner = f.aussen.path
        try #require(dienst.quelle == .einstellungen && dienst.eintraege.count == 1 && !einstellungen.werte.isEmpty)
        // Vor der Marke: Der Behälter für die Generation trägt beide, die Sitzung noch nicht.
        let daten = try dienst.behaelter(unter: t)
        #expect(dienst.eintraege.count == 1 && !einstellungen.werte.isEmpty, "vor der Marke bleibt die Sitzung, wie sie war")
        // Die Generation setzt den Behälter ein; danach schaltet der Dienst um.
        try daten.write(to: ablage.lesezeichen, options: [.atomic])
        dienst.umschalten(auf: t)
        #expect(dienst.quelle == .behaelter && dienst.eintraege.count == 2 && dienst.zielordner == f.aussen.path,
                "der Zielordner der Sitzung gewinnt über den des Behälters — die spätere Wahl (\(dienst.zielordner))")
        #expect(einstellungen.werte.isEmpty, "kein Pfad bleibt im Klartext")
        #expect(dienst.aufnahmebefundNehmen() == nil, "nichts war zu bewahren")
        let neustart = Ordnerzugriff(ablage: ablage, einstellungen: nil)
        #expect(neustart.oeffnen(mit: t, stempel: "s") == .geoeffnet(2))
        #expect(neustart.zielordner == f.aussen.path, "nach dem Neustart kommt er aus dem Behälter (\(neustart.zielordner))")
    }

    // ── Ein Einsetzen, das erst später gelingt (R102-W1-01, R102-W1-09) ───

    private func schreibrecht(_ f: Fall, _ an: Bool) {
        try? FileManager.default.setAttributes([.posixPermissions: an ? 0o700 : 0o500], ofItemAtPath: f.ablage.path)
    }

    /// Ohne Planung die eigene Kopie übernommen; das Einsetzen scheitert am Schreibrecht des Ordners, und das nächste
    /// Sichern holt es nach. Die Nacharbeit der Übernahme läuft dabei nicht: Die Jahresdatei auf der Platte bleibt
    /// ungelesen. Liefert den Speicher und die Dateien, wie sie vor dem Start lagen. Ohne `archiv` liegt das Archiv
    /// vor dem Start außerhalb: Dann nennt die Sperrprüfung vor dem Aufheben nichts, und allein der Riegel am Dienst
    /// hält den Schutzwechsel auf (gemessen am 02.12.2026).
    private func nachgeholtesEinsetzen(_ f: Fall, archiv: Bool = true) async throws
        -> (Planungsspeicher, vorher: [String: String]) {
        let n: Planungsspeicher
        let vorher: [String: String]
        if archiv {
            let lage = try await gestartet(.dateiFehlt, f)
            n = lage.0
            vorher = lage.vorher
        } else {
            try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
            for name in [Self.archivname, "planung.json"] {
                try FileManager.default.moveItem(at: f.inAblage(name), to: f.draussen(name))
            }
            vorher = liegend(f.ablage)
            n = neuerStart(f)
            try #require(n.planung == nil, "Vorbedingung: ohne Planung und ohne Archiv")
        }
        var gerufen = 0
        n.sicherung.uebergang.haken = { schritt in
            guard schritt == .einsetzen else { return }
            gerufen += 1
            if gerufen == 1 { self.schreibrecht(f, false) }
        }
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        try #require(n.planung?.titel == "Echt 2" && n.sicherung.liegtStill && n.sicherung.uebergang.istUebergeben,
                     "Vorbedingung: übernommen, das Einsetzen steht aus — \(meldungen(n))")
        schreibrecht(f, true)
        n.jetztSichern()
        await n.sicherung.entprelltJetzt()
        try #require(!n.sicherung.liegtStill && !n.sicherung.uebergang.istUebergeben,
                     "Vorbedingung: das Einsetzen ist nachgeholt — \(n.sicherung.stillgrund)")
        try #require(n.lernende.aufnahmeOffen && n.lernende.bestand == nil, "Vorbedingung: Die Jahresdatei ist ungelesen")
        try #require(abdruck(f.inAblage("lernende.json")) == vorher["lernende.json"], "Vorbedingung: Sie liegt, wie sie lag")
        return (n, vorher)
    }

    /// Der Sperrhinweis, solange die Jahresdatei auf der Platte ungelesen ist.
    private static let ungelesenHinweis = "Die Lernendenverwaltung ist bis zum nächsten Start nicht verfügbar: Die App "
        + "hat die Jahresdatei in dieser Sitzung nicht gelesen."

    @Test("Nachgeholtes Einsetzen: „Neue Planung“ geht nicht über die ungelesene Jahresdatei — abgewiesen mit Grund; nach dem Neustart sind die Lernenden da, und der Wechsel trägt sie ins Archiv (R102-W1-01; der Verlust aus M102-05 auf diesem Weg)")
    func neuePlanungNachNachgeholtemEinsetzen() async throws {
        let f = try fall("nachgeholt-neu")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, vorher) = try await nachgeholtesEinsetzen(f)
        let bekannt = Set(n.meldungen.map(\.id))
        try neu(n, "Neues Jahr")
        let gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        #expect(n.planung?.titel == "Echt 2", "die bisherige Planung gilt weiter — \(gemeldet)")
        #expect(gemeldet == ["Die neue Planung wurde nicht angelegt (die App hat die Jahresdatei in dieser Sitzung nicht gelesen — nach einem Neustart erneut versuchen). Die bisherige gilt weiter."],
                "\(gemeldet)")
        await n.sicherung.entprelltJetzt()
        let jetzt = liegend(f.ablage)
        #expect(jetzt["lernende.json"] == vorher["lernende.json"] && jetzt[Self.archivname] == vorher[Self.archivname],
                "Jahresdatei und Archiv liegen, wie sie lagen — \(namen(f.ablage))")
        // Der Neustart liest die Jahresdatei; danach gelingt der Wechsel, und das alte Jahr geht mit seinen Lernenden
        // ins Archiv.
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.planung?.titel == "Echt 2" && bestand(r) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "\(meldungen(r))")
        try neu(r, "Neues Jahr")
        await r.sicherung.entprelltJetzt()
        #expect(r.planung?.titel == "Neues Jahr", "\(meldungen(r))")
        let tresor = try #require(r.tresor)
        let archiv = try Archivdatei.lesen(try tresor.oeffnen(try Data(contentsOf: f.inAblage(Self.archivname))))
        let jahre = Set(archiv.jahre.map { jahr in
            "\(jahr.planung.titel): " + (jahr.lernende.map { "\($0.lernende.count) Personen" } ?? "ohne Lernende")
        })
        #expect(jahre == ["Vorjahr: ohne Lernende", "Echt 2: 2 Personen"], "\(jahre)")
    }

    @Test("Nachgeholtes Einsetzen: Das Blatt „Lernende“ geht nicht leer auf — der Hinweis sagt, wann es weitergeht, und die Sitzung nimmt keinen Stand an (R102-W1-09)")
    func blattLernendeNachNachgeholtemEinsetzen() async throws {
        let f = try fall("nachgeholt-blatt")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, vorher) = try await nachgeholtesEinsetzen(f)
        let planung = try #require(n.planung)
        #expect(n.lernende.sperrhinweis == Self.ungelesenHinweis && !n.lernendenBlattAngeboten
                && n.lernendenKnopfhilfe == Self.ungelesenHinweis, "\(n.lernende.sperrhinweis ?? "kein Hinweis")")
        n.lernendenBlattOeffnen()
        #expect(n.offenerDialog == nil && n.meldungen.last?.text == Self.ungelesenHinweis, "\(meldungen(n))")
        #expect(n.lernendenEntwurfBeginnen() == nil, "kein leerer Entwurf über der ungelesenen Jahresdatei")
        // Auch die Nebenwege nennen den Grund (RR102-W1-01, -02): „Lernende einlesen …“ ist nicht angeboten und wird
        // abgewiesen, bevor eine Passphrase nötig wird; eine Lerngruppe an einer Zeile ebenso.
        let einlesen = n.lernendenEinlesenAusgeschlossen
        #expect(!n.lernendenEinlesenAngeboten && einlesen?.text == Self.ungelesenHinweis && einlesen?.art == .warnung,
                "\(einlesen?.text ?? "nicht ausgeschlossen")")
        let klasse = try #require(planung.klassen.first)
        let bindung = n.lerngruppeAusZeileAnlegen(klasse.id)
        #expect(bindung == Self.ungelesenHinweis, "\(bindung ?? "angelegt")")
        var eingabe = Lernendenbestand.leer(planung: planung.erstellt, schuljahr: "2026/27", jetzt: Self.stempel)
        eingabe.lernende = [Lernender(id: "l-neu", vorname: "Neu", nachname: "Person", angelegt: Self.stempel,
                                      geaendert: Self.stempel, archiviert: "")]
        let grund = n.lernendenUebernehmen(eingabe)
        #expect(grund == Self.ungelesenHinweis && n.lernende.bestand == nil,
                "die Sitzung nimmt den Stand nicht an — \(grund ?? "übernommen"), \(bestand(n))")
        await n.sicherung.entprelltJetzt()
        #expect(abdruck(f.inAblage("lernende.json")) == vorher["lernende.json"], "die Jahresdatei liegt, wie sie lag")
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(bestand(r) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "nach dem Neustart — \(meldungen(r))")
        #expect(r.lernende.sperrhinweis == nil && r.lernendenBlattAngeboten && r.lernendenEntwurfBeginnen()?.lernende.count == 2,
                "nach dem Neustart beginnt das Blatt mit dem liegenden Bestand")
    }

    @Test("Nachgeholtes Einsetzen: „Passphrase ändern“ und „Verschlüsselung aufheben“ gehen nicht über die ungelesene Jahresdatei — abgewiesen mit Grund, die Dateien bleiben, mit und ohne Archiv im Ordner (M102-05 auf diesem Weg)",
          arguments: [true, false])
    func schutzwechselNachNachgeholtemEinsetzen(_ archiv: Bool) async throws {
        let f = try fall("nachgeholt-schutz-\(archiv ? "mit" : "ohne")-archiv")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, _) = try await nachgeholtesEinsetzen(f, archiv: archiv)
        let davor = liegend(f.ablage)
        let grund = "Die App hat die Jahresdatei in dieser Sitzung nicht gelesen — nach einem Neustart erneut versuchen. "
            + "Die Planung bleibt, wie sie war."
        // Gelesen, bevor die Prüfung wieder wartet — eine Meldung verfällt nach ihrer Frist (E551).
        var bekannt = Set(n.meldungen.map(\.id))
        _ = try n.passphraseAendern(alt: Self.passphrase, neu: Self.neuePassphrase)
        var gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        #expect(gemeldet == ["Passphrase nicht geändert: " + grund], "\(gemeldet)")
        // Ohne Archiv im Ordner nennt die Sperrprüfung nichts: Dann hält allein der Riegel am Dienst das Aufheben auf.
        let sperre = await n.lernendenAufhebenSperrePruefen()
        let archivsperre = "Das Archiv der Lernendenverwaltung ist nicht leer — zuerst exportieren und löschen, "
            + "dann die Verschlüsselung aufheben."
        #expect(sperre == (archiv ? archivsperre : nil), "die Sperrprüfung nennt nur ein liegendes Archiv — \(sperre ?? "nichts")")
        bekannt = Set(n.meldungen.map(\.id))
        _ = n.verschluesselungAufheben()
        gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        #expect(gemeldet == ["Verschlüsselung nicht aufgehoben: " + grund] && n.verschluesselungsstand == .an, "\(gemeldet)")
        await n.sicherung.entprelltJetzt()
        #expect(liegend(f.ablage) == davor, "Nebendateien und Archiv liegen, wie sie lagen — \(namen(f.ablage))")
        // Die alte Passphrase öffnet weiter, und der Neustart liest die Jahresdatei.
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.planung?.titel == "Echt 2" && bestand(r) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "\(meldungen(r))")
    }

    // ── „Neue Planung“ ohne bisherige Planung über Sitzplänen im Klartext (R102-W1-02) ───

    @Test("„Neue Planung“ ohne bisherige Planung über Sitzplänen im Klartext: Sie gehen als Rettungskopie beiseite, gemeldet — bis 2.9.5 entfernt ohne Kopie (R102-W1-02)",
          arguments: [OhnePlanungLage.startsperre, .dateiFehlt])
    fileprivate func neuePlanungUeberSitzplaenenImKlartext(_ lage: OhnePlanungLage) async throws {
        let f = try fall("neu-klartext-\(lage.rawValue)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        let klartext = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        for name in namen(f.ablage) where name.hasPrefix("planung") {
            try FileManager.default.moveItem(at: f.inAblage(name), to: f.draussen(name))
        }
        if lage == .startsperre { try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic]) }
        let n = neuerStart(f)
        try #require(n.planung == nil && n.sicherung.startsperre == (lage == .startsperre), "Vorbedingung: ohne Planung")
        #expect(try Data(contentsOf: f.inAblage("sitzplaene.json")) == klartext, "der Start lässt die Datei liegen")
        let bekannt = Set(n.meldungen.map(\.id))
        try neu(n, "Neu")
        let gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        await n.sicherung.entprelltJetzt()
        #expect(n.planung?.titel == "Neu" && n.sitzplaene.plaene.isEmpty, "\(gemeldet)")
        let kopien = namen(f.ablage).filter { $0.hasPrefix("sitzplaene-verwaist-") }
        try #require(kopien.count == 1, "genau eine Rettungskopie liegt — \(namen(f.ablage))")
        #expect(try Data(contentsOf: f.inAblage(kopien[0])) == klartext, "sie trägt die Byte der Datei")
        #expect(gemeldet.contains("Ein Sitzplan ohne Klasse wurde entfernt und liegt als „\(kopien[0])“ neben der Planung."),
                "\(gemeldet)")
        try sitzplanLaesstSichAnlegen(n, f)
    }

    @Test("„Neue Planung“ mit Einschalten, ohne bisherige Planung, über Sitzplänen im Klartext: Das Einschalten versiegelt die Rettungskopie mit — nichts bleibt im Klartext (E1551)")
    func neuePlanungMitEinschaltenUeberSitzplaenenImKlartext() async throws {
        let f = try fall("neu-klartext-einschalten")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        let klartext = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        for name in namen(f.ablage) where name.hasPrefix("planung") {
            try FileManager.default.moveItem(at: f.inAblage(name), to: f.draussen(name))
        }
        let n = neuerStart(f)
        try #require(n.planung == nil, "Vorbedingung: ohne Planung")
        _ = try n.verschluesselungVorbereiten(passphrase: Self.neuePassphrase)
        n.verschluesselungsfrage = .vorbereitet
        // Gelesen, bevor die Prüfung wieder wartet — eine Meldung verfällt nach ihrer Frist (E551).
        let bekannt = Set(n.meldungen.map(\.id))
        n.neuePlanung(titel: "Neu", start: try start(), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G7b", "Physik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [], einschalten: n.einschaltenBeimAnlegen)
        let gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        await n.sicherung.entprelltJetzt()
        #expect(n.planung?.titel == "Neu" && n.verschluesselungsstand == .an, "\(meldungen(n))")
        let kopien = namen(f.ablage).filter { $0.hasPrefix("sitzplaene-verwaist-") }
        try #require(kopien.count == 1, "genau eine Rettungskopie liegt — \(namen(f.ablage))")
        let kopie = try Data(contentsOf: f.inAblage(kopien[0]))
        #expect(Tresor.istBehaelter(kopie) && klartextNamen(f.ablage).isEmpty, "die Kopie liegt versiegelt, nichts im Klartext — \(klartextNamen(f.ablage))")
        // Versiegelt unter dem Schlüssel dieser Planung, mit den Byte der Datei (gemessen am 02.12.2026, RB102-W3-01).
        let tresor = try #require(n.tresor)
        #expect(try tresor.oeffnen(kopie) == klartext, "der Schlüssel der Planung öffnet die Kopie, und sie trägt die Byte der Datei")
        #expect(gemeldet.contains("Ein Sitzplan ohne Klasse wurde entfernt und liegt als „\(kopien[0])“ neben der Planung."),
                "\(gemeldet)")
    }

    // ── Zwei Folgepunkte des Gesamtreviews, als Stand festgehalten ────────

    @Test("Verschlüsselung einschalten über einer Planung im Klartext neben einer Jahresdatei unter fremdem Schlüssel: Sie geht als fremd beiseite, und die Lernendenverwaltung ist danach offen")
    func einschaltenNebenJahresdatei() async throws {
        let f = try fall("einschalten-jahresdatei")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.fremdeKopie, material: f.fremdesMaterial,
                               titel: "Fremd", passphrase: Self.fremdePassphrase)
        try FileManager.default.copyItem(at: f.fremdeAblage.appending(component: "lernende.json"),
                                         to: f.inAblage("lernende.json"))
        let fremd = try #require(abdruck(f.inAblage("lernende.json")))
        let n = neuerStart(f)
        try #require(n.planung?.titel == "Klar" && n.lernende.quelle == .aus, "Vorbedingung: Klartext-Planung")
        try n.pruefverschluesselung(Self.passphrase)
        // Gelesen, bevor die Prüfung wieder wartet (E551).
        let gemeldet = n.meldungen.map(\.text)
        #expect(n.verschluesselungsstand == .an && n.lernende.schreibbar && !n.lernende.aufnahmeOffen
                && n.lernende.sperrhinweis == nil, "\(gemeldet)")
        #expect(rettungskopien(f.ablage)["lernende-fremd"] == [fremd]
                && !FileManager.default.fileExists(atPath: f.inAblage("lernende.json").path), "\(namen(f.ablage))")
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("lernende-fremd-") }, "\(namen(f.ablage))")
        #expect(gemeldet.contains("Die Lernendendatei ließ sich nicht öffnen (mit einem anderen Schlüssel versiegelt). Die Datei liegt als „\(kopie)“ neben der Planung."),
                "\(gemeldet)")
        #expect(n.lernendenEntwurfBeginnen()?.lernende.isEmpty == true, "das Blatt beginnt leer — diese Planung hat keine Jahresdatei")
        await n.sicherung.entprelltJetzt()
    }

    @Test("Übernahme aus „Neue Planungsdatei“ und aus Frage 1 über Sitzplänen im Klartext: Danach ist kein Blatt offen oder vorgemerkt, und die Rückfrage steht (R102-W1-04)",
          arguments: [false, true])
    func rueckfrageNachUebernahmeAusBlatt(_ ausFrage1: Bool) async throws {
        let f = try fall("rueckfrage-\(ausFrage1 ? "frage1" : "neue-planungsdatei")")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        try dieselbeVerschluesselt(f)
        for name in namen(f.ablage) where name.hasPrefix("planung") {
            try FileManager.default.moveItem(at: f.inAblage(name), to: f.draussen(name))
        }
        let n = neuerStart(f)
        try #require(n.planung == nil && n.nebendateienAusstehend, "Vorbedingung: ohne Planung")
        if ausFrage1 {
            n.ersteinrichtungsschritt = .verschluesselung
            n.offenerDialog = .ersteinrichtung
        } else {
            n.offenerDialog = .neuePlanung
        }
        n.importieren(von: f.kopie)
        #expect(n.offenerDialog == nil && n.naechsterDialog == .entsperren, "das Blatt weicht dem Entsperren")
        n.naechstenDialogOeffnen()
        await n.entsperren(passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Klar" && n.offenerDialog == nil && n.naechsterDialog == nil, "\(meldungen(n))")
        #expect(n.rueckfrage?.text == Self.sitzplanfrage && n.sitzplaene.klartextUnbestaetigt, "die Rückfrage steht — \(meldungen(n))")
        // Die Rufe der Hauptansicht danach legen kein Blatt über die stehende Rückfrage. Im Prüfstand ist die
        // Ersteinrichtung nie fällig; gehalten ist hier, was die Übernahme selbst vormerkt: nichts.
        n.naechstenDialogOeffnen()
        n.ersteinrichtungPruefen()
        #expect(n.offenerDialog == nil && n.rueckfrage?.text == Self.sitzplanfrage, "\(meldungen(n))")
        await n.sicherung.entprelltJetzt()
    }

    // ── Sitzpläne aus einer neueren Fassung der App ───────────────────────

    /// Sitzpläne in einer Fassung, die diese App nicht kennt.
    private static let neuereSitzplaene =
        Data(#"{"plaene":{},"typ":"unterrichtsplanung-sitzplaene","version":99}"#.utf8)

    /// „Ohne Planung“ nach dem zweiten Start — `sitzplaene.json` liegt dabei schon vor diesem Start, wie `aendern` sie
    /// hinterlässt.
    private func gestartetUeber(_ f: Fall, _ aendern: (URL) throws -> Void) throws -> Planungsspeicher {
        try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic])
        try FileManager.default.moveItem(at: f.inAblage("planung-vorher.json"), to: f.draussen("planung-vorher.json"))
        let erster = neuerStart(f)
        try #require(erster.planung == nil && erster.sicherung.startsperre, "Vorbedingung: Startsperre")
        try aendern(f.inAblage("sitzplaene.json"))
        let n = neuerStart(f)
        try #require(n.planung == nil && !n.sicherung.startsperre, "Vorbedingung: zweiter Start ohne Startsperre")
        return n
    }

    /// Der Satz, wenn die Übernahme Sitzpläne aus einer neueren Fassung als Kopie bewahrt.
    private func bewahrtSatz(_ kopie: String) -> String {
        "Die Sitzpläne ließen sich nicht öffnen (aus einer neueren Fassung der App). Die Sitzpläne liegen jetzt als "
            + "„\(kopie)“ neben der Planung — bitte neu anlegen."
    }

    @Test("Sitzpläne im Klartext aus einer neueren Fassung bleiben liegen wie in 2.9.5: beim Start, bei der Übernahme, nach dem Neustart")
    func neuereFassungKlartext() async throws {
        let f = try fall("neuere-klartext")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        let n = try gestartetUeber(f) { try Self.neuereSitzplaene.write(to: $0, options: [.atomic]) }
        // Schon der Start erkennt sie — ohne Schlüssel — und sagt es wie beim Laden.
        #expect(n.sitzplaene.sperrgrund?.contains("neueren Fassung") == true && !n.sitzplaene.zurueckgestellt,
                "\(meldungen(n))")
        #expect(n.meldungen.contains { $0.text.hasPrefix("Die Sitzpläne bleiben unangetastet: ") }, "\(meldungen(n))")
        // Die Startmeldung nennt den Grund schon; geprüft wird, was der Übergang dazu neu meldet.
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "der Weg bleibt offen — \(gemeldet)")
        #expect(gemeldet.contains { $0.contains("neueren Fassung") }, "der Übergang nennt den Grund — \(gemeldet)")
        // Kein Satz sagt einen Start zu, weder beim Start noch bei der Übernahme (H12, E1739; ZR-BO9V-04).
        #expect(!(gemeldet + n.meldungen.map(\.text)).contains(where: NeuereFassungOhneStartzusagePruefungen.sagtEinenStartZu),
                "\(gemeldet) — danach: \(meldungen(n))")
        #expect(try Data(contentsOf: f.inAblage("sitzplaene.json")) == Self.neuereSitzplaene, "die Datei liegt, wie sie lag")
        #expect(rettungskopien(f.ablage).isEmpty, "keine Kopie, nichts beiseite — \(namen(f.ablage))")
        #expect(n.sitzplaene.sperrgrund != nil && bestand(n) == "Sitzpläne 0, Personen 2, Lesezeichen 1", "\(gemeldet)")
        // Weder bei der Übernahme noch in dem, was nach dem entprellten Sichern noch steht.
        #expect(!gemeldet.contains { $0.contains("neu anlegen") } && !n.meldungen.contains { $0.text.contains("neu anlegen") },
                "\(gemeldet) — danach: \(meldungen(n))")
        let klasse = try #require(n.planung?.klassen.first)
        let grund = n.sitzplaene.setzen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Cem Can"]), fuer: klasse.id)
        #expect(grund != nil, "nichts geht über die Datei")
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(r.planung?.titel == "Echt 2" && r.sitzplaene.sperrgrund != nil, "\(meldungen(r))")
        // Auch der Neustart und die Sperrhinweise sagen keinen Start zu (H12, E1739).
        let danach = r.meldungen.map(\.text) + [n.sitzplaene.sperrhinweis, r.sitzplaene.sperrhinweis].compactMap { $0 }
        #expect(!danach.contains(where: NeuereFassungOhneStartzusagePruefungen.sagtEinenStartZu), "\(danach)")
        #expect(try Data(contentsOf: f.inAblage("sitzplaene.json")) == Self.neuereSitzplaene, "auch nach dem Neustart")
        #expect(rettungskopien(f.ablage).isEmpty, "\(namen(f.ablage))")
    }

    @Test("Sitzpläne aus einer neueren Fassung, versiegelt unter dem Schlüssel der Planung: Eine Kopie bewahrt sie, und die Wege danach bleiben offen")
    func neuereFassungUnterDemSchluessel() async throws {
        let f = try fall("neuere-versiegelt")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        // Derselbe Schlüssel: Eine Hilfsablage übernimmt die Kopie und versiegelt unter deren Schlüssel.
        let h = Planungsspeicher(ablage: Ablage(ordner: f.fremdeAblage, merker: Merkerattrappe()))
        h.starten()
        try await uebernehmen(h, f.kopie, passphrase: Self.passphrase)
        let helfer = try #require(h.tresor, "Vorbedingung: die Hilfsablage ist verschlüsselt")
        let versiegelt = try helfer.versiegeln(Self.neuereSitzplaene, inhalt: .sitzplaene, ziel: .ablage)
        let n = try gestartetUeber(f) { try versiegelt.write(to: $0, options: [.atomic]) }
        #expect(n.nebendateienAusstehend && n.sitzplaene.sperrgrund == nil, "ohne Schlüssel ist nichts zu erkennen")
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "der Weg bleibt offen — \(meldungen(n))")
        let tresor = try #require(n.tresor)
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("sitzplaene-beschaedigt-") }, "\(namen(f.ablage))")
        let bewahrt = try tresor.oeffnen(try Data(contentsOf: f.inAblage(kopie)))
        #expect(bewahrt == Self.neuereSitzplaene, "die Kopie trägt den Inhalt der Datei")
        #expect(rettungskopien(f.ablage).values.joined().count == 1, "genau eine Kopie — \(namen(f.ablage))")
        let satz = bewahrtSatz(kopie)
        #expect(gemeldet.contains(satz), "erwartet: \(satz) — gemeldet: \(gemeldet)")
        // Die Wege danach bleiben offen wie in 2.9.5: Ein Sitzplan lässt sich anlegen, die Passphrase lässt sich ändern.
        #expect(n.sitzplaene.sperrgrund == nil && !n.nebendateienAusstehend, "\(meldungen(n))")
        try sitzplanLaesstSichAnlegen(n, f)
        _ = try n.passphraseAendern(alt: Self.passphrase, neu: Self.neuePassphrase)
        // Eine Abweisung wirft nicht und nennt nichts Offenes: Sie zeigt sich an der Meldung — und daran, dass die neue
        // Passphrase nach dem Neustart nicht öffnet.
        #expect(n.meldungen.contains { $0.text.hasPrefix("Die Passphrase ist geändert.") }
                && !n.meldungen.contains { $0.text.hasPrefix("Passphrase nicht geändert") }, "\(meldungen(n))")
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.neuePassphrase)
        #expect(r.planung?.titel == "Echt 2" && r.sitzplaene.plaene.count == 1, "\(meldungen(r))")
        // In 2.9.5 war die Jahresdatei nach dieser Folge fort — Übernahme, dann „Passphrase ändern“ (gemessen 01.12.2026).
        let jahresdatei = FileManager.default.fileExists(atPath: f.inAblage("lernende.json").path)
        #expect(jahresdatei && r.lernende.bestand?.lernende.count == 2,
                "die Jahresdatei liegt, und das Blatt zeigt beide Personen — \(bestand(r))")
        // Das Archiv geht mit unter die neue Passphrase und nicht als Kopie beiseite (R102-W3-04).
        let neuerTresor = try #require(r.tresor)
        let archiv = try Archivdatei.lesen(try neuerTresor.oeffnen(try Data(contentsOf: f.inAblage(Self.archivname))))
        #expect(archivkopien(f.ablage).isEmpty && archiv.jahre.map(\.planung.titel) == ["Vorjahr"], "\(namen(f.ablage))")
    }

    @Test("Sitzpläne in einer Hülle aus einer neueren Fassung: Die Übernahme bewahrt sie als Kopie, und die Meldung sagt nicht zugleich, sie blieben unangetastet (E1814)")
    func neuereHuelleUnterDemSchluessel() async throws {
        let f = try fall("neuere-huelle")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        // Derselbe Schlüssel wie in `neuereFassungUnterDemSchluessel`; die Datei darin ist gültig, nur die Hülle neuer.
        let h = Planungsspeicher(ablage: Ablage(ordner: f.fremdeAblage, merker: Merkerattrappe()))
        h.starten()
        try await uebernehmen(h, f.kopie, passphrase: Self.passphrase)
        let helfer = try #require(h.tresor, "Vorbedingung: die Hilfsablage ist verschlüsselt")
        let gueltig = Data(#"{"plaene":{},"typ":"unterrichtsplanung-sitzplaene","version":2}"#.utf8)
        let alt = String(decoding: try helfer.versiegeln(gueltig, inhalt: .sitzplaene, ziel: .ablage), as: UTF8.self)
        let neuer = Data(alt.replacingOccurrences(of: "\"version\":\(Tresor.version),",
                                                  with: "\"version\":\(Tresor.version + 1),").utf8)
        try #require(neuer != Data(alt.utf8), "die Fassung steht, wo sie erwartet wird")
        let n = try gestartetUeber(f) { try neuer.write(to: $0, options: [.atomic]) }
        #expect(n.nebendateienAusstehend && n.sitzplaene.sperrgrund == nil, "ohne Schlüssel ist nichts zu erkennen")
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "der Weg bleibt offen — \(meldungen(n))")
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("sitzplaene-beschaedigt-") }, "\(namen(f.ablage))")
        #expect(try Data(contentsOf: f.inAblage(kopie)) == neuer, "die Kopie trägt die Byte der Datei")
        let satz = bewahrtSatz(kopie)
        #expect(gemeldet.contains(satz), "erwartet: \(satz) — gemeldet: \(gemeldet)")
        // Die Liste der Rettungskopien nennt die Kopie mit ihrem eigenen Grund; sie bleibt ja unangetastet.
        #expect(!gemeldet.contains { $0.hasPrefix("Die Sitzpläne ließen sich nicht öffnen") && $0.contains("unangetastet") },
                "\(gemeldet)")
        // Kein Satz sagt zu, ein späterer Start hole die Kopie nach, denn die Kopie stammt aus einer neueren Fassung (E1821).
        #expect(!gemeldet.contains(where: NeuereFassungOhneStartzusagePruefungen.sagtEinenStartZu), "\(gemeldet)")
        // Der Rat hinter der Liste stimmt auch für die Kopie aus einer neueren Fassung (ZR-BO9WX-09).
        #expect(gemeldet.contains { $0.contains("Neben der Ablage liegt noch: „\(kopie)“ (aus einer neueren Fassung der "
                                                + "App). " + NeuereFassungOhneStartzusagePruefungen.ratZurNeuerenDatei + " ") },
                "\(gemeldet)")
    }

    @Test("Klartext aus einer neueren Fassung, der erst nach dem Start unter dem Namen liegt: Die Übernahme bewahrt ihn als Kopie")
    func neuereFassungNachDemStart() async throws {
        let f = try fall("neuere-nach-start")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.zweiterStart, f)
        try Self.neuereSitzplaene.write(to: f.inAblage("sitzplaene.json"), options: [.atomic])
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "der Weg bleibt offen — \(meldungen(n))")
        // Die Kopie liegt, wie die Datei lag — im Klartext: Die Übernahme versiegelt keine Rettungskopie still (E1543).
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("sitzplaene-beschaedigt-") }, "\(namen(f.ablage))")
        #expect(try Data(contentsOf: f.inAblage(kopie)) == Self.neuereSitzplaene, "die Kopie trägt die Byte der Datei")
        #expect(rettungskopien(f.ablage).values.joined().count == 1, "genau eine Kopie — \(namen(f.ablage))")
        let satz = bewahrtSatz(kopie)
        #expect(gemeldet.contains(satz), "erwartet: \(satz) — gemeldet: \(gemeldet)")
        try sitzplanLaesstSichAnlegen(n, f)
    }

    // ── Sitzpläne, die schon beim Start gesperrt bleiben ──────────────────

    @Test("Sitzpläne, die schon beim Start gesperrt bleiben: Der Start sagt es, und „Neue Planung“ im Klartext lässt die Datei liegen",
          arguments: SperreBeimStart.allCases)
    fileprivate func gesperrtBeimStartDannNeuePlanung(_ grund: SperreBeimStart) async throws {
        let f = try fall("sperre-\(grund.rawValue)")
        let pfad = f.inAblage("sitzplaene.json").path
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: pfad)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        let n = try gestartetUeber(f) { datei in
            switch grund {
            case .neuereFassung: try Self.neuereSitzplaene.write(to: datei, options: [.atomic])
            case .ohneLeserecht: try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: datei.path)
            }
        }
        func groesse() -> Int? { ((try? FileManager.default.attributesOfItem(atPath: pfad))?[.size] as? NSNumber)?.intValue }
        let vorher = try #require(groesse(), "Vorbedingung: die Datei liegt")
        #expect(n.sitzplaene.sperrgrund != nil && !n.sitzplaene.zurueckgestellt, "\(meldungen(n))")
        // Beide Gründe sind ganze Sätze und folgen dem Doppelpunkt (R14, H1, E1727).
        let gemeldet = n.meldungen.filter { $0.text.hasPrefix("Die Sitzpläne bleiben unangetastet: ") }.count
        #expect(gemeldet == 1, "der Start sagt es, einmal — \(meldungen(n))")
        try neu(n, "Neu")
        #expect(n.planung?.titel == "Neu" && n.sitzplaene.sperrgrund != nil && !n.nebendateienAusstehend, "\(meldungen(n))")
        #expect(groesse() == vorher && !namen(f.ablage).contains { $0.hasPrefix("sitzplaene-") },
                "die Datei liegt, wie sie lag, und nichts ist beiseitegelegt — \(namen(f.ablage))")
        let klasse = try #require(n.planung?.klassen.first)
        let abgewiesen = n.sitzplaene.setzen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Cem Can"]), fuer: klasse.id)
        #expect(abgewiesen != nil, "nichts geht über die Datei")
    }

    // ── Der Hinweis neben einer geretteten Fassung davor ──────────────────

    @Test("Fassung davor gerettet, der unlesbare Stand liegt im Weg: Der Hinweis zu den Sitzplänen nennt keinen Weg, der dort nicht hilft")
    func hinweisNebenGeretteterFassung() async throws {
        let f = try fall("hinweis")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: f.ablage.path)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let a = Planungsspeicher(ablage: Ablage(ordner: f.ablage, merker: f.merker))
        a.starten()
        try neu(a, "Klar")
        a.jetztSichern()
        #expect(a.aendern("Titel ändern") { $0.titel = "Klar 2" })
        a.jetztSichern()
        try sitzplanLaesstSichAnlegen(a, f)
        await a.sicherung.entprelltJetzt()
        try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic])
        // Ein schreibgeschützter Ordner: Lesen geht, Beiseitelegen scheitert (wie `GruppeDPruefungen`, BL4b-3).
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: f.ablage.path)
        let n = neuerStart(f)
        try #require(n.planung?.titel == "Klar" && n.sicherung.startsperre, "Vorbedingung: gerettet, Startsperre steht")
        #expect(n.nebendateienAusstehend && n.sitzplaene.sperrhinweis == "Die Sitzpläne sind noch nicht geladen.")
        let klasse = try #require(n.planung?.klassen.first)
        n.sitzplanOeffnen(klasse: klasse.id)
        #expect(n.meldungen.last?.text == "Die Sitzpläne sind noch nicht geladen." && n.offenerDialog == nil,
                "\(meldungen(n))")
        // Zurückgestellt trägt die Sitzung keine Pläne: Wo nichts zu tun ist, kommt kein Hinweis; ein Plan lässt sich
        // nicht setzen. Kein Schreiben ist versucht worden — der Ordner allein hielte es auf, ohne dass man es sähe.
        #expect(n.sitzplaene.entfernen(klassen: [klasse.id]) == nil && n.sitzplaene.umschreiben(zuordnung: [:]) == nil)
        let grund = n.sitzplaene.setzen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Cem Can"]), fuer: klasse.id)
        #expect(grund == Sitzplandienst.zurueckgestelltHinweis)
        #expect(n.sitzplaene.ungesichert == nil
                && !n.meldungen.contains { $0.text.hasPrefix("Die Sitzpläne ließen sich nicht sichern") }, "\(meldungen(n))")
    }

    // ── Ein Behälter der Lesezeichen, der sich nicht lesen lässt ──────────

    @Test("Ein Behälter der Lesezeichen ohne Leserecht: Die Übernahme wird abgewiesen, die Dateien bleiben unberührt (wie 2.9.5)")
    func lesezeichenOhneLeserecht() async throws {
        let f = try fall("ohne-leserecht")
        let datei = f.inAblage("lesezeichen.json").path
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: datei)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, vorher) = try await gestartet(.zweiterStart, f)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: datei)
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung == nil && n.verschluesselungsstand == .aus, "\(gemeldet)")
        #expect(gemeldet.contains { $0.contains("wurde nicht geöffnet") }, "\(gemeldet)")
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: datei)
        #expect(liegend(f.ablage) == vorher, "alle drei Dateien und das Archiv liegen, wie sie lagen")
        #expect(rettungskopien(f.ablage).isEmpty, "\(namen(f.ablage))")
        // Mit Leserecht gelingt der zweite Versuch in derselben Sitzung.
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "\(meldungen(n))")
        #expect(bestand(n) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "\(meldungen(n))")
    }
}
