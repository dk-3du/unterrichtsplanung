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
        // Die Rettungskopie lässt sich nicht lesen; die Frage sagt das und nicht „im Klartext“ (A1 d, W1, E1858).
        #expect(n.rueckfrage?.text == (liegen.isEmpty ? nil : Planungsspeicher.rettungskopienText(liegen, unlesbar: Set(liegen))),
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
        // Keine der drei lässt sich lesen; die Frage sagt das und nicht „im Klartext“ (A1 d, W1, E1858).
        #expect(n.rueckfrage?.text == Planungsspeicher.rettungskopienText([zweite, planungskopie, kopie],
                                                                          unlesbar: [zweite, planungskopie, kopie]),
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

    @Test("F103-09 Teil 2: Bei unlesbarem Ordner der Ablage sind auch Lesezeichen, Sitzpläne und Lernende zu — ein Zielordner der Sicherungskopie wird nicht angenommen und käme so nicht im Klartext in die Einstellungen (E1862)",
          arguments: ["ordnerOhneRecht", "elternOhneRecht"])
    func f10309DiensteZuBeiUnlesbaremOrdner(_ lage: String) async throws {
        let f = try fall("f10309-\(lage)")
        let ziel = lage == "ordnerOhneRecht" ? f.ablage : f.wurzel
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ziel.path)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        try await klartextMac(f)
        let vorher = liegend(f.ablage)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: ziel.path)
        let n = neuerStart(f)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ziel.path)
        try #require(n.planung == nil && n.blockadeOffen && !n.blockadeRaeumbar, "Vorbedingung: gesperrt, der Ordner war unlesbar")
        #expect(!n.zugriff.schreibbar && !n.sitzplaene.schreibbar,
                "Lesezeichen und Sitzpläne sind zu: \(n.zugriff.schreibbar), \(n.sitzplaene.schreibbar)")
        // Nicht `schreibbar`: Der Lernendendienst ist ab Werk („aus“) schon nicht schreibbar (Z-BP3A-04).
        #expect(n.lernende.quelle == .zu, "auch die Lernenden sind zu, nicht nur aus: \(n.lernende.quelle)")
        n.autoexportOrdner = f.wurzel.path
        #expect(n.autoexportOrdner.isEmpty, "kein Zielordner über einer Ablage, deren Schutz niemand kennt")
        #expect(liegend(f.ablage) == vorher, "im Ordner liegt alles, wie es lag — \(namen(f.ablage))")
        let r = neuerStart(f)
        #expect(r.planung?.titel == "Klar" && !r.blockadeOffen && r.zugriff.schreibbar && r.sitzplaene.schreibbar,
                "mit Recht: wie ein gewöhnlicher Start")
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
        let versiegelt = "Die Lernendenverwaltung ist noch versiegelt. Bitte zuerst die Planung entsperren."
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
        // Die zweite ist kein JSON: Sie steht seit 2.9.8 in einem eigenen Satz (A1 d, W1, E1858).
        #expect(frage.text == "1 Rettungskopie liegt im Klartext neben der versiegelten Planung: "
                + "„lernende-alt-2026-11-30-100000.json“. Eine weitere lässt sich nicht lesen: "
                + "„sitzplaene-unerwartet-2026-11-30-100000.json“. Die App kann nicht erkennen, ob sie beschädigter Klartext oder schon verschlüsselt "
                + "ist. Jetzt versiegeln oder liegen lassen?\n\nVersiegelt sind sie nur noch mit dem Schlüssel dieser Planung "
                + "lesbar. Liegen gelassene Rettungskopien bleiben, wie sie sind; die Übersicht der Verschlüsselung unter "
                + "„Einstellungen“ nennt sie.", "der Wortlaut aus E1553 mit W1 — \(frage.text)")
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
            "„\(fort)“ ließ sich nicht versiegeln (nicht mehr da).",  // nach Grund gruppiert (A16, E1874)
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
                == "„\(kopien[0])“ und „\(kopien[1])“ ließen sich nicht versiegeln (\(grund)).",  // A16, E1874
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
        // Die Rettungskopie ist kein JSON: Die Frage sagt seit 2.9.8 „lässt sich nicht lesen“ (A1 d, W1, E1858).
        #expect(zweite.text == "1 Rettungskopie neben der versiegelten Planung lässt sich nicht lesen: „\(rettung)“. "
                + "Die App kann nicht erkennen, ob sie beschädigter Klartext oder schon verschlüsselt ist. "
                + "Jetzt versiegeln oder liegen lassen?\n\nVersiegelt ist sie nur noch mit dem Schlüssel dieser Planung "
                + "lesbar. Eine liegen gelassene Rettungskopie bleibt, wie sie ist; die Übersicht der Verschlüsselung unter "
                + "„Einstellungen“ nennt sie.", "der Wortlaut aus E1553 mit W1 — \(zweite.text)")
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

    // A2 (E1859; bis 2.9.7 eine hingenommene Grenze, M102-04, E1552): Fehlt `planung.json` und liegt die Fassung
    // davor, bewahrt der Start sie als gestempelte Kopie, und die Übernahme zieht die Fassung davor sofort nach. Die
    // Prüfung hält fest, dass die Rückfrage die Kopie nennt und dass unter dem Namen der Fassung davor sofort ein
    // Behälter liegt.
    @Test("F103-08 (1), RS-F13: Eine Fassung davor im Klartext liegt nach der Übernahme als gestempelte Kopie in der Rückfrage, und unter ihrem Namen liegt sofort ein Behälter (A2)")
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
        // Ohne das entprellte Sichern: Was folgt, gilt gleich nach der Übernahme.
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase, sichern: false)
        #expect(n.planung?.titel == "Klar" && n.verschluesselungsstand == .an, "\(meldungen(n))")
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("planung-vorher-") }, "\(namen(f.ablage))")
        let bewahrt = try Data(contentsOf: f.inAblage(kopie))
        #expect(bewahrt == alt, "die Kopie trägt die Fassung davor, Byte für Byte")
        // Bis 2.9.7 stand sie nicht in der Rückfrage und lag bis zum ersten Sichern im Klartext (M102-04, E1552).
        #expect(n.rueckfrage?.text == Planungsspeicher.rettungskopienText([kopie]),
                "\(n.rueckfrage?.text ?? "keine Rückfrage — " + meldungen(n))")
        let vorher = try Data(contentsOf: f.inAblage("planung-vorher.json"))
        #expect(Tresor.istBehaelter(vorher) && klartextNamen(f.ablage) == [kopie],
                "\(klartextNamen(f.ablage)) — Störung: \(String(describing: n.sicherung.stoerung)) — \(meldungen(n))")
    }

    @Test("F103-08 (1), RS-F13, der Hauptfall: Die Übernahme sichert sofort; unter dem Namen der Fassung davor liegt der übernommene Stand, und der bisherige bleibt als gestempelte Kopie (A2)")
    func fassungDavorVersiegelt() async throws {
        let f = try fall("vorher-versiegelt")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        let alt = try Data(contentsOf: f.inAblage("planung-vorher.json"))
        // Ohne das entprellte Sichern: Was folgt, gilt gleich nach der Übernahme.
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase, sichern: false)
        #expect(n.planung?.titel == "Echt 2", "die Übernahme ist an dieser Stelle vollzogen — \(meldungen(n))")
        let tresor = try #require(n.tresor)
        func titel(_ daten: Data) throws -> String {
            try Planungsdatei.lesenMitBilanz(try tresor.oeffnen(daten)).0.titel
        }
        let vorher = try titel(alt)
        let danach = try titel(try Data(contentsOf: f.inAblage("planung-vorher.json")))
        // Bis 2.9.7 lag hier bis zum ersten Sichern noch „Echt“, und danach war dieser Stand fort (M102-04, E1552).
        #expect(vorher == "Echt" && danach == "Echt 2", "vorher „\(vorher)“, gleich nach der Übernahme „\(danach)“")
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("planung-vorher-") }, "\(namen(f.ablage))")
        let bewahrt = try titel(try Data(contentsOf: f.inAblage(kopie)))
        #expect(bewahrt == "Echt" && n.rueckfrage == nil, "die Kopie trägt den bisherigen Stand — „\(bewahrt)“")
        #expect(namen(f.ablage).filter { $0.hasPrefix("planung") } == [kopie, "planung-vorher.json", "planung.json"],
                "\(namen(f.ablage))")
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

    @Test("Abgewiesene Übernahme einer fremden Planung: Die Dateien liegen, wie sie lagen; die eben angelegte Kopie der Sitzpläne ist wieder fort (seit 2.9.8, RS-D1 Teil 3; bis 2.9.7 blieb sie)")
    func abgewieseneFremde() async throws {
        let f = try fall("abgewiesen-fremd")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, vorher) = try await gestartet(.zweiterStart, f)
        try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.fremdeKopie, material: f.fremdesMaterial,
                               titel: "Fremd", passphrase: Self.fremdePassphrase)
        try hindernisLegen(f)
        let zeuge = kopienBeobachten(n, in: f.ablage)
        try await uebernehmen(n, f.fremdeKopie, passphrase: Self.fremdePassphrase)
        #expect(n.planung == nil && n.verschluesselungsstand == .aus, "\(meldungen(n))")
        #expect(zeuge.gesehen.contains { $0.hasPrefix("sitzplaene-fremd-") },
                "die Kopie lag zwischendurch (R104-W3a-03) — \(zeuge.gesehen)")
        let jetzt = liegend(f.ablage)
        #expect(jetzt["sitzplaene.json"] == vorher["sitzplaene.json"] && jetzt["lernende.json"] == vorher["lernende.json"]
                && jetzt[Self.archivname] == vorher[Self.archivname],
                "Sitzpläne, Jahresdatei und Archiv liegen, wie sie lagen")
        let sitzplaene = try #require(vorher["sitzplaene.json"])
        #expect(rettungskopien(f.ablage).isEmpty, "keine Kopie blieb zurück — \(namen(f.ablage))")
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
        #expect(kopien["sitzplaene-fremd"] == [sitzplaene], "genau eine Kopie der Sitzpläne — \(namen(f.ablage))")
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

    // ── Ein Einsetzen, das erst später gelingt (R102-W1-01, R102-W1-09; seit A4 der Riegel, solange die Nacharbeit aussteht) ───

    private func schreibrecht(_ f: Fall, _ an: Bool) {
        try? FileManager.default.setAttributes([.posixPermissions: an ? 0o700 : 0o500], ofItemAtPath: f.ablage.path)
    }

    /// Ohne Planung die eigene Kopie übernommen; das Einsetzen scheitert am Schreibrecht des Ordners, und das nächste
    /// Sichern holt es nach. Seit A4 (E1861) läuft danach die Nacharbeit der Übernahme, abgesetzt; der Helfer wartet
    /// an ihrer Schranke. Ohne `nacharbeit` ist der Haken ausgehängt: der Stand, solange sie noch aussteht — die
    /// Jahresdatei auf der Platte ist ungelesen (bis 2.9.7 blieb es dabei bis zum nächsten Start). Liefert den Speicher
    /// und die Dateien, wie sie vor dem Start lagen. Ohne `archiv` liegt das Archiv vor dem Start außerhalb: Dann nennt
    /// die Sperrprüfung vor dem Aufheben nichts, und allein der Riegel am Dienst hält den Schutzwechsel auf (gemessen
    /// am 02.12.2026). `vorbereiten` läuft nach dem Start, vor der Übernahme; mit `blattOffen` steht beim Nachholen
    /// das Blatt „Klassen“ offen. Mit `dienstanlass` holt nicht das Sichern nach, sondern der Weg der Dienste
    /// (`uebergangNachholen`, E54) — ohne Wartestelle, also ist danach zu sehen, dass die Nacharbeit noch aussteht.
    /// Mit `fang` gehen die Meldungen ab dem Nachholen in den Meldungsfang: Die Nacharbeit meldet abgesetzt, und hinter
    /// der Schranke wäre eine Meldung unter dem gestauchten Takt schon verfallen (E551).
    private func nachgeholtesEinsetzen(_ f: Fall, archiv: Bool = true, nacharbeit: Bool = true, blattOffen: Bool = false,
                                       jahresdatei: Bool = true, dienstanlass: Bool = false, fang: Bool = false,
                                       vorbereiten: ((Fall) throws -> Void)? = nil) async throws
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
        try vorbereiten?(f)
        var gerufen = 0
        n.sicherung.uebergang.haken = { schritt in
            guard schritt == .einsetzen else { return }
            gerufen += 1
            if gerufen == 1 { self.schreibrecht(f, false) }
        }
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        try #require(n.planung?.titel == "Echt 2" && n.sicherung.liegtStill && n.sicherung.uebergang.istUebergeben,
                     "Vorbedingung: übernommen, das Einsetzen steht aus — \(meldungen(n))")
        try #require(n.sicherung.nacharbeitslaeufe == 0, "Vorbedingung: Ein offenes Einsetzen hat keine Nacharbeit")
        schreibrecht(f, true)
        if !nacharbeit { n.sicherung.nachDemEinsetzen = nil }
        if blattOffen { n.offenerDialog = .klassen }
        if fang { n.meldungsfang = [] }
        if dienstanlass {
            let grund = n.sicherung.uebergangNachholen()
            try #require(grund == nil && n.sicherung.nacharbeitslaeufe == 0 && n.lernende.aufnahmeOffen,
                         "Vorbedingung: nachgeholt; die Nacharbeit läuft nicht im Aufruf des Dienstes — \(grund ?? "kein Grund")")
        } else {
            n.jetztSichern()
            await n.sicherung.entprelltJetzt()
        }
        try #require(!n.sicherung.liegtStill && !n.sicherung.uebergang.istUebergeben,
                     "Vorbedingung: das Einsetzen ist nachgeholt — \(n.sicherung.stillgrund)")
        await n.sicherung.nacharbeitAbwarten()    // A4: die Schranke der abgesetzten Nacharbeit
        try #require(n.sicherung.nacharbeitslaeufe == 1, "Vorbedingung: genau ein Lauf — \(n.sicherung.nacharbeitslaeufe)")
        if nacharbeit {
            try #require(!n.lernende.aufnahmeOffen, "Vorbedingung: Die Nacharbeit hat die Jahresdatei geöffnet")
        } else {
            try #require(n.lernende.aufnahmeOffen && n.lernende.bestand == nil, "Vorbedingung: Die Jahresdatei ist ungelesen")
        }
        if jahresdatei {
            try #require(abdruck(f.inAblage("lernende.json")) == vorher["lernende.json"], "Vorbedingung: Sie liegt, wie sie lag")
        }
        return (n, vorher)
    }

    @Test("Z-BP3A-01, F103-04: Holt erst das Sichern eines Beendens das Einsetzen nach, läuft keine Nacharbeit mehr — keine Rückfrage hält die App auf, mit und ohne offenes Blatt und wenn erst die Frage des Systems sichert (Z-BP3B-02); der Riegel hält bis zum nächsten Start, und die Rettungskopie bietet danach die Übersicht an (E1921)",
          arguments: ["blatt", "ohne", "erlauben"])
    func zBP3A01KeineNacharbeitBeimBeenden(_ weg: String) async throws {
        let blatt = weg == "blatt"
        let f = try fall("e1921-beenden-\(weg)")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let lage = try await gestartet(.dateiFehlt, f)
        let n = lage.0
        let name = "lernende-alt-2026-11-30-100000.json"
        let klartext = Data(#"{"alt":true}"#.utf8)
        try klartext.write(to: f.inAblage(name), options: [.atomic])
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
        var beendet = 0
        var erlaubt = false
        n.appBeenden = {
            beendet += 1
            erlaubt = n.beendenErlauben()
        }
        if blatt { n.offenerDialog = .klassen }
        let uhr = Stelluhr()
        n.takt = uhr
        defer { uhr.abraeumen() }
        if weg == "erlauben" {
            // Das System fragt den Delegaten, ohne dass `beenden()` davor sicherte: Erst `beendenErlauben` holt nach.
            n.appBeenden()
        } else {
            n.beenden()
        }
        #expect(!n.sicherung.beendenSichert, "der Merker steht nur, solange das Beenden sichert (Z-BP3B-02)")
        try #require(!n.sicherung.liegtStill && !n.sicherung.uebergang.istUebergeben,
                     "Vorbedingung: Das Sichern des Beendens hat das Einsetzen nachgeholt — \(n.sicherung.stillgrund)")
        let gegangen = await uhr.vorruecken(bis: { beendet == 1 }, hoechstens: .seconds(2))
        // Eine abgesetzte Nacharbeit liefe spätestens jetzt.
        await uhr.vorruecken(um: .seconds(1))
        #expect(gegangen && erlaubt && beendet == 1, "die App geht: gerufen \(beendet), erlaubt \(erlaubt)")
        #expect(n.sicherung.nacharbeitslaeufe == 0 && n.rueckfrage == nil && n.wartendeRueckfragen.isEmpty,
                "keine Nacharbeit, keine Rückfrage — Läufe \(n.sicherung.nacharbeitslaeufe), \(n.rueckfrage?.text ?? "keine")")
        #expect(n.lernende.aufnahmeOffen, "der Riegel hält bis zum nächsten Start")
        #expect(try Data(contentsOf: f.inAblage(name)) == klartext, "die Rettungskopie liegt, wie sie lag")
        // Der nächste Start liest die Jahresdatei; die Rettungskopie bietet die Übersicht der Verschlüsselung an.
        n.takt = Systemtakt.gemeinsam
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(!r.lernende.aufnahmeOffen && r.lernende.bestand != nil, "nach dem Neustart ist die Jahresdatei gelesen")
        #expect(r.rueckfrage == nil && r.wartendeRueckfragen.isEmpty,
                "der Start fragt nicht nach der Rettungskopie — \(r.rueckfrage?.text ?? "keine")")
        let uebersicht = await r.offenliegendeDateienErmitteln()
        #expect(uebersicht.rettungskopien == [name], "die Übersicht bietet sie am Knopf an: \(uebersicht.rettungskopien)")
    }

    /// Der Sperrhinweis, solange die Jahresdatei auf der Platte ungelesen ist.
    private static let ungelesenHinweis = "Die Lernendenverwaltung ist noch nicht verfügbar. Die App liest die "
        + "Jahresdatei nach dem Übergang der Verschlüsselung, spätestens beim nächsten Start."

    @Test("Nachgeholtes Einsetzen, solange die Nacharbeit aussteht: „Neue Planung“ geht nicht über die ungelesene Jahresdatei — abgewiesen mit Grund; nach dem Neustart sind die Lernenden da, und der Wechsel trägt sie ins Archiv (R102-W1-01; der Verlust aus M102-05 auf diesem Weg)")
    func neuePlanungNachNachgeholtemEinsetzen() async throws {
        let f = try fall("nachgeholt-neu")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, vorher) = try await nachgeholtesEinsetzen(f, nacharbeit: false)
        let bekannt = Set(n.meldungen.map(\.id))
        try neu(n, "Neues Jahr")
        let gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        #expect(n.planung?.titel == "Echt 2", "die bisherige Planung gilt weiter — \(gemeldet)")
        #expect(gemeldet == ["Die neue Planung wurde nicht angelegt: Die App hat die Jahresdatei in dieser Sitzung noch nicht gelesen. Bitte nach dem nächsten Sichern oder einem Neustart erneut versuchen. Die bisherige gilt weiter."],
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

    @Test("Nachgeholtes Einsetzen, solange die Nacharbeit aussteht: Das Blatt „Lernende“ geht nicht leer auf — der Hinweis sagt, wann es weitergeht, und die Sitzung nimmt keinen Stand an (R102-W1-09)")
    func blattLernendeNachNachgeholtemEinsetzen() async throws {
        let f = try fall("nachgeholt-blatt")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, vorher) = try await nachgeholtesEinsetzen(f, nacharbeit: false)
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

    @Test("Nachgeholtes Einsetzen, solange die Nacharbeit aussteht: „Passphrase ändern“ und „Verschlüsselung aufheben“ gehen nicht über die ungelesene Jahresdatei — abgewiesen mit Grund, die Dateien bleiben, mit und ohne Archiv im Ordner (M102-05 auf diesem Weg)",
          arguments: [true, false])
    func schutzwechselNachNachgeholtemEinsetzen(_ archiv: Bool) async throws {
        let f = try fall("nachgeholt-schutz-\(archiv ? "mit" : "ohne")-archiv")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, _) = try await nachgeholtesEinsetzen(f, archiv: archiv, nacharbeit: false)
        let davor = liegend(f.ablage)
        let grund = "Die App hat die Jahresdatei in dieser Sitzung noch nicht gelesen. Bitte nach dem nächsten Sichern oder einem Neustart erneut versuchen. "
            + "Die Planung bleibt, wie sie war."
        // Gelesen, bevor die Prüfung wieder wartet — eine Meldung verfällt nach ihrer Frist (E551).
        var bekannt = Set(n.meldungen.map(\.id))
        _ = try n.passphraseAendern(alt: Self.passphrase, neu: Self.neuePassphrase)
        var gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        #expect(gemeldet == ["Passphrase nicht geändert: " + grund], "\(gemeldet)")
        // Ohne Archiv im Ordner nennt die Sperrprüfung nichts: Dann hält allein der Riegel am Dienst das Aufheben auf.
        let sperre = await n.lernendenAufhebenSperrePruefen()
        let archivsperre = "Das Archiv der Lernendenverwaltung ist nicht leer. Bitte das Archiv zuerst exportieren und "
            + "löschen, dann die Verschlüsselung aufheben."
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

    // ── A4 (F103-04, RS-D3, B104-01, E1861): Die Nacharbeit läuft auch nach dem nachgeholten Einsetzen ───────────

    @Test("F103-04, RS-D3: Nach dem nachgeholten Einsetzen läuft die Nacharbeit genau einmal — die Jahresdatei ist gelesen, das Blatt „Lernende“ geht auf, und „Neue Planung“ trägt das alte Jahr mit seinen Lernenden ins Archiv, ohne Neustart (A4, E1861)")
    func f10304NacharbeitNachDemNachholen() async throws {
        let f = try fall("a4-nacharbeit")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, vorher) = try await nachgeholtesEinsetzen(f)
        #expect(bestand(n) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "die Jahresdatei ist gelesen — \(bestand(n)); \(meldungen(n))")
        #expect(n.lernende.sperrhinweis == nil && n.lernendenBlattAngeboten, "\(n.lernende.sperrhinweis ?? "kein Hinweis")")
        #expect(abdruck(f.inAblage(Self.archivname)) == vorher[Self.archivname], "das Archiv liegt, wie es lag")
        n.lernendenBlattOeffnen()
        let entwurf = n.lernendenEntwurfBeginnen()
        #expect(n.offenerDialog != nil && entwurf?.lernende.count == 2, "das Blatt beginnt mit dem liegenden Bestand — \(meldungen(n))")
        n.offenerDialog = nil
        // Ein weiteres Sichern ist kein Einsetzen: Der Haken läuft nicht noch einmal.
        n.jetztSichern()
        await n.sicherung.entprelltJetzt()
        await n.sicherung.nacharbeitAbwarten()
        #expect(n.sicherung.nacharbeitslaeufe == 1, "genau ein Lauf je Einsetzen: \(n.sicherung.nacharbeitslaeufe)")
        try neu(n, "Neues Jahr")
        await n.sicherung.entprelltJetzt()
        #expect(n.planung?.titel == "Neues Jahr", "\(meldungen(n))")
        let tresor = try #require(n.tresor)
        let archiv = try Archivdatei.lesen(try tresor.oeffnen(try Data(contentsOf: f.inAblage(Self.archivname))))
        let jahre = Set(archiv.jahre.map { jahr in
            "\(jahr.planung.titel): " + (jahr.lernende.map { "\($0.lernende.count) Personen" } ?? "ohne Lernende")
        })
        #expect(jahre == ["Vorjahr: ohne Lernende", "Echt 2: 2 Personen"], "\(jahre)")
    }

    @Test("F103-04, RS-D3: Holt ein Schreibanlass eines Dienstes das Einsetzen nach, läuft die Nacharbeit nicht in seinem Aufruf, sondern abgesetzt danach, einmal (A4, E1861)")
    func f10304NacharbeitAbgesetzt() async throws {
        let f = try fall("a4-abgesetzt")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, _) = try await nachgeholtesEinsetzen(f, dienstanlass: true)
        #expect(bestand(n) == "Sitzpläne 1, Personen 2, Lesezeichen 1" && n.lernende.sperrhinweis == nil,
                "nach der Schranke ist die Jahresdatei gelesen — \(bestand(n)); \(meldungen(n))")
    }

    @Test("F103-04, RS-D3: Nach dem nachgeholten Einsetzen kommt die Rückfrage zu einer Rettungskopie im Klartext, an der Hauptfläche — bis 2.9.7 blieb sie aus, auch nach einem Neustart (A4, E1861)")
    func f10304RueckfrageNachDemNachholen() async throws {
        let f = try fall("a4-rueckfrage")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let name = "lernende-alt-2026-11-30-100000.json"
        let (n, _) = try await nachgeholtesEinsetzen(f) { f in
            try Data(#"{"alt":true}"#.utf8).write(to: f.inAblage(name), options: [.atomic])
        }
        let frage = n.rueckfrage
        #expect(frage?.text.contains(name) == true && frage?.ort == .hauptansicht, "\(frage?.text ?? "keine Rückfrage") — \(meldungen(n))")
    }

    @Test("F103-04, RS-F12: Steht beim nachgeholten Einsetzen ein Blatt offen, entfällt die Rückfrage mit Hinweis — die Datei bleibt, und die Übersicht der Verschlüsselung bietet sie am Knopf „Rettungskopien versiegeln …“ an (A4, E1861)")
    func f10304RueckfrageBeiOffenemBlatt() async throws {
        let f = try fall("a4-blatt-offen")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let name = "lernende-alt-2026-11-30-100000.json"
        let klartext = Data(#"{"alt":true}"#.utf8)
        let (n, _) = try await nachgeholtesEinsetzen(f, blattOffen: true) { f in
            try klartext.write(to: f.inAblage(name), options: [.atomic])
        }
        #expect(n.rueckfrage == nil && n.offenerDialog != nil, "keine Frage über dem offenen Blatt — \(n.rueckfrage?.text ?? "keine")")
        #expect(try Data(contentsOf: f.inAblage(name)) == klartext, "die Datei liegt, wie sie lag")
        let uebersicht = await n.offenliegendeDateienErmitteln()
        #expect(uebersicht.rettungskopien == [name], "die Übersicht bietet sie am Knopf an: \(uebersicht.rettungskopien)")
        // Der Ton kam sofort; der Text kommt, wenn das Blatt zu ist (E330, E394) — über den Takt, hier an der Stelluhr.
        let hinweis = "Eine Rückfrage entfiel, weil ein Blatt offen war."
        #expect(!n.meldungen.contains { $0.text == hinweis }, "noch nicht über dem Blatt — \(meldungen(n))")
        let uhr = Stelluhr()
        n.takt = uhr
        defer { uhr.abraeumen() }
        n.offenerDialog = nil
        let gemeldet = await uhr.vorruecken(bis: { n.meldungen.contains { $0.text == hinweis } }, hoechstens: .seconds(1))
        #expect(gemeldet && n.rueckfrage == nil, "der Hinweis kommt, die Frage nicht — \(meldungen(n))")
    }

    @Test("F103-04, RS-D3: Nach dem nachgeholten Einsetzen geht „Passphrase ändern“ sofort, der Haken läuft je Einsetzen einmal, und „Aufheben“ nennt den gewöhnlichen Grund — mit und ohne Archiv im Ordner (A4, E1861)",
          arguments: [true, false])
    func f10304SchutzwechselNachDemNachholen(_ archiv: Bool) async throws {
        let f = try fall("a4-schutz-\(archiv ? "mit" : "ohne")-archiv")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, _) = try await nachgeholtesEinsetzen(f, archiv: archiv)
        var bekannt = Set(n.meldungen.map(\.id))
        _ = try n.passphraseAendern(alt: Self.passphrase, neu: Self.neuePassphrase)
        var gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        #expect(gemeldet == ["Die Passphrase ist geändert. Die Ablage auf diesem Mac, 2 ältere Stände daneben, die Lesezeichen und "
                             + "die Sitzpläne lassen sich jetzt mit der neuen Passphrase öffnen."], "\(gemeldet)")
        await n.sicherung.nacharbeitAbwarten()
        #expect(n.sicherung.nacharbeitslaeufe == 2, "ein Lauf je Einsetzen: \(n.sicherung.nacharbeitslaeufe)")
        let leer = "Die Lernendenverwaltung ist nicht leer. Bitte die Lernenden zuerst exportieren und löschen, dann die Verschlüsselung aufheben."
        let sperre = await n.lernendenAufhebenSperrePruefen()
        #expect(sperre == leer, "die Sperrprüfung kennt jetzt den Bestand — \(sperre ?? "nichts")")
        let davor = liegend(f.ablage)
        bekannt = Set(n.meldungen.map(\.id))
        _ = n.verschluesselungAufheben()
        gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        #expect(gemeldet == ["Verschlüsselung nicht aufgehoben: " + leer + " Die Planung bleibt, wie sie war."]
                && n.verschluesselungsstand == .an, "\(gemeldet)")
        #expect(n.sicherung.nacharbeitslaeufe == 2 && liegend(f.ablage) == davor, "nichts eingesetzt, nichts geändert — \(namen(f.ablage))")
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.neuePassphrase)
        #expect(r.planung?.titel == "Echt 2" && bestand(r) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "\(meldungen(r))")
    }

    @Test("B104-01: Der Befund der Sitzplan-Aufnahme wird nach dem nachgeholten Einsetzen gemeldet, einmal — ein späterer Übergang meldet ihn nicht noch einmal (A4, E1861)")
    func b10401BefundDerAufnahmeEinmal() async throws {
        let f = try fall("a4-b104-01")
        defer {
            schreibrecht(f, true)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, _) = try await nachgeholtesEinsetzen(f, jahresdatei: false, fang: true) { f in
            // Ohne Jahresdatei und Archiv; die Sitzpläne liegen unter einem fremden Schlüssel.
            for name in ["lernende.json", Self.archivname] {
                try FileManager.default.moveItem(at: f.inAblage(name), to: f.draussen(name))
            }
            try Tresor.neu().versiegeln(Data("{}".utf8), inhalt: .sitzplaene, ziel: .ablage)
                .write(to: f.inAblage("sitzplaene.json"), options: [.atomic])
        }
        let kopien = namen(f.ablage).filter { $0.hasPrefix("sitzplaene-fremd-") }
        try #require(kopien.count == 1, "genau eine Kopie der fremden Datei liegt — \(namen(f.ablage))")
        let befund = "Die Sitzpläne ließen sich nicht öffnen (mit einem anderen Schlüssel versiegelt). "
            + "Die Sitzpläne liegen jetzt als „\(kopien[0])“ neben der Planung — bitte neu anlegen."
        let gefangen = (n.meldungsfang ?? []).map(\.text)
        n.meldungsfang = nil
        let nachNachholen = gefangen.filter { $0.hasPrefix("Die Sitzpläne ließen sich nicht öffnen") }
        #expect(nachNachholen == [befund], "der Befund ist gemeldet, einmal — \(gefangen)")
        // Gelesen, bevor die Prüfung wieder wartet — eine Meldung verfällt nach ihrer Frist (E551).
        let bekannt = Set(n.meldungen.map(\.id))
        _ = try n.passphraseAendern(alt: Self.passphrase, neu: Self.neuePassphrase)
        let gemeldet = n.meldungen.filter { !bekannt.contains($0.id) }.map(\.text)
        // Die zweite Nacharbeit ist hier schon gelaufen. Liefe sie erst danach, sähe die Zeile unten einen Befund nicht,
        // den sie wiederholt.
        #expect(n.sicherung.nacharbeitslaeufe == 2, "gelesen nach der zweiten Nacharbeit: \(n.sicherung.nacharbeitslaeufe)")
        await n.sicherung.nacharbeitAbwarten()
        #expect(gemeldet.count == 1 && gemeldet.first?.hasPrefix("Die Passphrase ist geändert.") == true
                && !gemeldet.contains { $0.contains("bitte neu anlegen") }, "der alte Befund kommt nicht noch einmal — \(gemeldet)")
        #expect(n.sicherung.nacharbeitslaeufe == 2, "ein Lauf je Einsetzen: \(n.sicherung.nacharbeitslaeufe)")
    }

    // ── A6 (F100-04 A mit RS-E8; E1462, E1863): Klartext an der Stelle der versiegelten Ablage, ohne Fassung davor ──

    private static let w3 = "Die Planung liegt unverschlüsselt im Ordner der Ablage, obwohl die App sie zuletzt verschlüsselt "
        + "gesichert hat. Die Fassung davor fehlt. Wurde die Datei nicht bewusst ersetzt, bitte im Ordner der Ablage "
        + "nachsehen, woher sie stammt („Ablage → Ordner der Autosicherung zeigen“)."

    @Test("F100-04 A, RS-E8: Klartext an der Stelle der versiegelten Ablage, ohne Fassung davor — die App lädt ihn wie bisher und sagt es in einem stehenden Hinweis mit „OK“ (W3), einmal (A6, E1863)")
    func f10004AStehenderHinweis() async throws {
        let f = try fall("f100-04a")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        try FileManager.default.moveItem(at: f.inAblage("planung-vorher.json"), to: f.draussen("planung-vorher.json"))
        try klartext("Fremd").write(to: f.inAblage("planung.json"), options: [.atomic])
        try #require(Ablage(ordner: f.ablage, merker: f.merker).zuletztVersiegelt, "Vorbedingung: Der Merker steht")
        let n = neuerStart(f)
        #expect(n.planung?.titel == "Fremd" && !n.klartextAlarm, "geladen wie bisher — \(meldungen(n))")
        let frage = n.rueckfrage
        #expect(frage?.text == Self.w3 && frage?.bestaetigung == "OK" && frage?.ablehnung == "" && frage?.ort == .hauptansicht,
                "\(frage?.text ?? "keine Rückfrage") — \(meldungen(n))")
        n.rueckfrageBeantworten(true)
        #expect(n.rueckfrage == nil && n.planung?.titel == "Fremd", "„OK“ ändert nichts")
        // Der Merker ist mit diesem Start gelöscht (F233-3): Der nächste Start sagt es nicht noch einmal.
        let r = neuerStart(f)
        #expect(r.planung?.titel == "Fremd" && r.rueckfrage == nil, "\(r.rueckfrage?.text ?? "keine Rückfrage")")
    }

    @Test("F100-04 A, Kontrolle: Ohne Merker und mit einer Fassung davor im Klartext kommt kein Hinweis — ein Start im Klartext und ein Aufheben durch eine ältere Fassung bleiben still (A6, E1863)",
          arguments: ["ohneMerker", "fassungDavorImKlartext"])
    func f10004AKontrolle(_ lage: String) async throws {
        let f = try fall("f100-04a-\(lage)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        if lage == "ohneMerker" {
            try await klartextMac(f)
            try #require(!Ablage(ordner: f.ablage, merker: f.merker).zuletztVersiegelt, "Vorbedingung: kein Merker")
        } else {
            try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
            try klartext("Alt").write(to: f.inAblage("planung-vorher.json"), options: [.atomic])
            try klartext("Fremd").write(to: f.inAblage("planung.json"), options: [.atomic])
            try #require(Ablage(ordner: f.ablage, merker: f.merker).zuletztVersiegelt, "Vorbedingung: Der Merker steht")
        }
        let n = neuerStart(f)
        #expect(n.planung != nil && n.rueckfrage == nil, "\(n.rueckfrage?.text ?? "keine Rückfrage") — \(meldungen(n))")
    }

    // ── F103-03 mit RS-D5 (R102-W1-08): ein fremdes Archiv ohne Jahresdatei ─────────────────────────────────────

    @Test("F103-03, RS-D5: Nach einer Übernahme ohne Jahresdatei geht ein fremdes Archiv gleich beiseite, gemeldet — bis 2.9.7 blieb es bis zum Neustart unter seinem Namen und hielt „Passphrase ändern“ und „Aufheben“ auf (E1849)")
    func f10303FremdesArchivOhneJahresdatei() async throws {
        let f = try fall("f103-03")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        let fremd = try Tresor.neu().versiegeln(try Archivdatei.schreiben(Archivbestand.leer), inhalt: .archiv, ziel: .ablage)
        try fremd.write(to: f.inAblage(Self.archivname), options: [.atomic])
        for name in ["lernende.json", "planung.json"] {
            try FileManager.default.moveItem(at: f.inAblage(name), to: f.draussen(name))
        }
        let n = neuerStart(f)
        try #require(n.planung == nil, "Vorbedingung: ohne Planung")
        // Die Meldungen der Übernahme, gelesen vor ihrer letzten Wartestelle (E551).
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        try #require(n.planung?.titel == "Echt 2" && !n.sicherung.liegtStill, "\(gemeldet)")
        let kopien = namen(f.ablage).filter { $0.hasPrefix("archiv-") }
        try #require(kopien.count == 1 && kopien[0].hasPrefix("archiv-fremd-"),
                     "das fremde Archiv liegt als Rettungskopie daneben — \(namen(f.ablage))")
        #expect(try Data(contentsOf: f.inAblage(kopien[0])) == fremd && !namen(f.ablage).contains(Self.archivname),
                "mit seinen Byte, nicht mehr unter seinem Namen — \(namen(f.ablage))")
        #expect(gemeldet.filter { $0.hasPrefix("Das Archiv der Lernendenverwaltung") }
                == ["Das Archiv der Lernendenverwaltung ist nicht als Archiv mit dem Schlüssel dieser Planung versiegelt "
                    + "und wurde nicht übernommen — es liegt als „\(kopien[0])“ neben der Planung."], "\(gemeldet)")
        let sperre = await n.lernendenAufhebenSperrePruefen()
        #expect(sperre == nil, "nichts hält das Aufheben mehr auf — \(sperre ?? "nichts")")
        // Der Neustart findet nichts mehr zu tun.
        let r = try await neuGestartetUndEntsperrt(n, f, passphrase: Self.passphrase)
        #expect(namen(f.ablage).filter { $0.hasPrefix("archiv") } == kopien
                && !r.meldungen.contains { $0.text.hasPrefix("Das Archiv der Lernendenverwaltung") }, "\(meldungen(r))")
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

    @Test("RS-B7 Teil 4 (E1849): Sitzpläne in einer Hülle aus einer neueren Fassung — die Übernahme bewahrt sie als Kopie, die Meldung sagt nicht zugleich, sie blieben unangetastet (E1814), und die Liste „Neben der Ablage liegt noch“ nennt die eben bewahrte Kopie kein zweites Mal")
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
        // Die Meldung der Sitzpläne nennt die Kopie mit ihrem Grund. Bis 2.9.7 stand sie dazu in der Liste der übrigen
        // Dateien (ZR-BO9WX-09 b); seit 2.9.8 nennt die App sie einmal.
        #expect(gemeldet.filter { $0.contains(kopie) } == [satz], "\(gemeldet)")
        #expect(!gemeldet.contains { $0.contains("Neben der Ablage lieg") }, "\(gemeldet)")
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

    /// F103-02 (A14, E1871, E1919): Ein Behälter der Lesezeichen mit Schreib-, aber ohne Leserecht (0o200). Bis 2.9.7 nahm
    /// der Übergang ihn ungelesen in die Generation: Das Einsetzen blieb offen, und kamen die Rechte zurück, ersetzte das
    /// nachgeholte Einsetzen die Datei ohne Kopie — die gemerkten Ordner waren fort (gemessen in BP1).
    @Test("F103-02: Ein Behälter der Lesezeichen ohne Leserecht weist den Übergang ab — die Datei bleibt bytegleich, auch nachdem die Rechte zurück sind, und die Abweisung nennt die Datei und den Grund wie bei den Sitzplänen (E1871, E1919)",
          arguments: ["uebernahme", "einschalten"])
    func f10302UnlesbarerBehaelterWeistAb(_ weg: String) async throws {
        let f = try fall("f103-02-\(weg)")
        let datei = f.inAblage("lesezeichen.json").path
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: datei)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        // Der Grund im vorhandenen Rahmen, wie bei den Sitzplänen (E1919; W5 aus E1871 entfällt, gemessen am 10.12.2026).
        let grund = "Die Lesezeichen ließen sich nicht versiegeln: „lesezeichen.json“ ließ sich nicht öffnen (keine Berechtigung). "
        let s: Planungsspeicher
        let vorher: Data
        var abweisung = ""
        if weg == "uebernahme" {
            let (n, _) = try await gestartet(.zweiterStart, f)
            vorher = try Data(contentsOf: f.inAblage("lesezeichen.json"))
            try FileManager.default.setAttributes([.posixPermissions: 0o200], ofItemAtPath: datei)
            let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
            abweisung = gemeldet.first { $0.contains("Lesezeichen") } ?? "keine Meldung zu den Lesezeichen: \(gemeldet)"
            #expect(n.planung == nil && n.tresor == nil, "nichts übernommen: \(meldungen(n))")
            s = n
        } else {
            let a = Planungsspeicher(ablage: Ablage(ordner: f.ablage, merker: f.merker))
            a.starten()
            try neu(a, "Klar")
            a.jetztSichern()
            vorher = try Tresor.neu().versiegeln(Data(#"{"eintraege":[]}"#.utf8), inhalt: .lesezeichen, ziel: .ablage)
            try vorher.write(to: f.inAblage("lesezeichen.json"), options: [.atomic])
            try FileManager.default.setAttributes([.posixPermissions: 0o200], ofItemAtPath: datei)
            let bisher = Set(a.meldungen.map(\.id))
            _ = try a.pruefverschluesselung(Self.passphrase)
            let gemeldet = a.meldungen.filter { !bisher.contains($0.id) }.map(\.text)
            abweisung = gemeldet.first { $0.contains("Lesezeichen") } ?? "keine Meldung zu den Lesezeichen: \(gemeldet)"
            #expect(a.tresor == nil && a.planung?.titel == "Klar", "nicht eingeschaltet, die Planung gilt weiter")
            s = a
        }
        let erwartet = weg == "uebernahme"
            ? "„Echt 2“ wurde nicht geöffnet, weil sich die Verschlüsselung nicht einschalten ließ. " + grund + "Auf diesem Mac bleibt alles, wie es war."
            : "Verschlüsselung nicht eingeschaltet. " + grund + "Die Planung bleibt, wie sie war."
        #expect(abweisung == erwartet, "die Abweisung: \(abweisung)")
        #expect(!s.sicherung.uebergang.istUebergeben, "kein Einsetzen bleibt offen")
        // Die Rechte kommen zurück, und die App sichert: Nichts holt ein Einsetzen nach.
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: datei)
        s.jetztSichern()
        await s.sicherung.entprelltJetzt()
        let jetzt = try Data(contentsOf: f.inAblage("lesezeichen.json"))
        #expect(jetzt == vorher, "die Datei bleibt bytegleich: \(namen(f.ablage))")
    }

    /// RR-BP2-06 b (E1914): Die gerettete Fassung „Klar“ kennt eine Klasse; in der Ablage liegen Sitzpläne für sie und für
    /// eine weitere Klasse, die erst die geöffnete Datei kennt. Bis zum Zug räumte beim Öffnen zuerst ein Lauf gegen die
    /// gerettete Fassung auf (Nebendateien nach der Startsperre), danach einer gegen die geöffnete Planung.
    @Test("RR-BP2-06 b: Beim Öffnen neben einer geretteten Fassung räumt die App die Sitzpläne nur gegen die geöffnete Planung auf — der Plan einer Klasse, die sie kennt, bleibt; was sie nicht kennt, geht in genau eine Rettungskopie (E1914)",
          arguments: [true, false])
    func rrBp206bOeffnenNebenGeretteterFassung(_ geoeffneteKenntBeide: Bool) async throws {
        let f = try fall("rr-bp2-06b-\(geoeffneteKenntBeide)")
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
        let ersteKlasse = a.planung?.klassen.first
        let alte = try #require(ersteKlasse)
        let weitereKlasse = Standardkurse.aufbauen([("X1", "Mathe")]).first
        let neue = try #require(weitereKlasse)
        // Der Plan der alten Klasse ein zweites Mal, unter der Kennung der weiteren Klasse.
        let gelesen = try JSONSerialization.jsonObject(with: Data(contentsOf: f.inAblage("sitzplaene.json"))) as? [String: Any]
        var objekt = try #require(gelesen)
        let alle = objekt["plaene"] as? [String: Any]
        var plaene = try #require(alle)
        let vorlage = try #require(plaene[alte.id])
        let umbenannt = String(decoding: try JSONSerialization.data(withJSONObject: vorlage), as: UTF8.self)
            .replacingOccurrences(of: alte.id, with: neue.id)
        plaene[neue.id] = try JSONSerialization.jsonObject(with: Data(umbenannt.utf8))
        objekt["plaene"] = plaene
        try JSONSerialization.data(withJSONObject: objekt).write(to: f.inAblage("sitzplaene.json"), options: [.atomic])
        // Die Autosicherung lässt sich nicht lesen und nicht beiseitelegen: Der Start rettet die Fassung davor, die Startsperre steht.
        try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: f.ablage.path)
        let n = neuerStart(f)
        try #require(n.planung?.titel == "Klar" && n.sicherung.startsperre && n.nebendateienAusstehend,
                     "Vorbedingung: gerettete Fassung, Startsperre, Nebendateien zurückgestellt")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: f.ablage.path)
        let geoeffnet = Planung.leer(titel: "Mit neuer Klasse", start: try start(), wochen: 6, basis: "",
                                     klassen: geoeffneteKenntBeide ? [alte, neue] : [neue], fachfarben: [:])
        let datei = f.draussen("Mit neuer Klasse.json")
        try Planungsdatei.schreiben(geoeffnet).write(to: datei, options: [.atomic])
        n.importieren(von: datei)
        var runden = 0
        while n.rueckfrage != nil, runden < 5 {
            n.rueckfrageBeantworten(true)    // „Ersetzen“; im Prüfziel läuft die Handlung im Aufruf
            runden += 1
        }
        // Gelesen, bevor die Prüfung wartet — eine Meldung verfällt nach ihrer Frist (E551).
        let entfernt = n.meldungen.map(\.text).filter { $0.contains("ohne Klasse") }
        await n.sicherung.entprelltJetzt()
        try #require(n.planung?.titel == "Mit neuer Klasse", "die Datei ist geöffnet: \(meldungen(n))")
        // Der Plan der Klasse, die nur die geöffnete Planung kennt, bleibt.
        #expect(n.sitzplaene.plan(fuer: neue.id) != nil, "der Plan der weiteren Klasse: \(meldungen(n))")
        #expect((n.sitzplaene.plan(fuer: alte.id) != nil) == geoeffneteKenntBeide, "der Plan der alten Klasse")
        let kopien = namen(f.ablage).filter { $0.hasPrefix("sitzplaene-verwaist-") }
        if geoeffneteKenntBeide {
            #expect(kopien.isEmpty && entfernt.isEmpty, "nichts ist verwaist: \(kopien), \(entfernt)")
        } else {
            // Ein Lauf, eine Kopie, eine Meldung — und die Kopie trägt nur den Plan der Klasse, die die geöffnete Planung nicht kennt.
            #expect(kopien.count == 1 && entfernt.count == 1, "\(kopien), \(entfernt)")
            let name = try #require(kopien.first)
            #expect(entfernt.first == "Ein Sitzplan ohne Klasse wurde entfernt und liegt als „\(name)“ neben der Planung.")
            let inhalt = try JSONSerialization.jsonObject(with: Data(contentsOf: f.inAblage(name))) as? [String: Any]
            let bewahrt = (inhalt?["plaene"] as? [String: Any])?.keys.sorted() ?? []
            #expect(bewahrt == [alte.id], "in der Kopie: \(bewahrt)")
        }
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

// ── BP2 (v104): Ablage und Rettungskopien ───────────────────────────────────────────────────────────────────────
// Jede Prüfung trägt ihre Kennung im Titel (E1899) und stand zuerst rot.

extension OhnePlanungPruefungen {

    /// Was unter dem Namen liegt: „fehlt“, „leer“, „Klartext“, der Inhalt im Kopf oder „beschädigt“.
    private func bp2Kopf(_ url: URL) -> String {
        guard let daten = try? Data(contentsOf: url) else { return "fehlt" }
        guard Tresor.istBehaelter(daten) else { return daten.isEmpty ? "leer" : "Klartext" }
        return (try? Tresor.kopfLesen(daten).inhalt) ?? "beschädigt"
    }

    @Test("N2 a: Übernahme ohne Ordner der Ablage — nichts steht als Rest neben der Ablage; ein Ordner ohne Leserecht bleibt ein Fehler")
    func bp2N2aUebernahmeOhneOrdner() async throws {
        let f = try fall("bp2-n2a")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: f.material.path)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        // Die verschlüsselte Kopie stammt von „einem anderen Mac“; den eigenen Ordner der Ablage gibt es noch nicht.
        try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.kopie, material: f.fremdesMaterial)
        try FileManager.default.removeItem(at: f.ablage)
        let ablage = Ablage(ordner: f.ablage, merker: f.merker)
        let ohneOrdner = try? ablage.nebendateien()
        #expect(ohneOrdner == [], "ein Ordner, den es noch nicht gibt, hat nichts daneben")
        let n = Planungsspeicher(ablage: ablage)
        n.starten()
        try #require(n.planung == nil, "Vorbedingung: ohne Planung")
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        let alles = (gemeldet + n.meldungen.map(\.text)).joined(separator: " | ")
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "\(alles)")
        #expect(!alles.contains("lässt sich nicht lesen") && !alles.contains("Neben der Ablage lieg"), "\(alles)")
        // Ein Ordner, der da ist und sich nicht lesen lässt, bleibt ein Fehler.
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: f.material.path)
        let ohneLeserecht = try? Ablage(ordner: f.material, merker: Merkerattrappe()).nebendateien()
        #expect(ohneLeserecht == nil, "ein Ordner ohne Leserecht ist keine leere Liste")
    }

    @Test("A104-01, F100-09: Ein Verweis im Register steht nicht in der Rückfrage zu Rettungskopien, und „Versiegeln“ ersetzt ihn nicht")
    func bp2VerweisImRegister() async throws {
        let f = try fall("bp2-a104-01")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        let verweis = "sitzplaene-unerwartet-2026-11-30-100000.json", echt = "lernende-alt-2026-11-30-100000.json"
        let ziel = f.draussen("ziel.json"), inhalt = Data(#"{"ziel":true}"#.utf8)
        try inhalt.write(to: ziel, options: [.atomic])
        try FileManager.default.createSymbolicLink(at: f.inAblage(verweis), withDestinationURL: ziel)
        try Data(#"{"alt":true}"#.utf8).write(to: f.inAblage(echt), options: [.atomic])
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        let frage = try #require(n.rueckfrage, "die Rückfrage steht für die echte Rettungskopie — \(meldungen(n))")
        #expect(frage.text.contains(echt) && !frage.text.contains(verweis), "\(frage.text)")
        n.rueckfrageBeantworten(true)
        let art = (try? FileManager.default.attributesOfItem(atPath: f.inAblage(verweis).path))?[.type] as? FileAttributeType
        let zielJetzt = try Data(contentsOf: ziel)
        #expect(art == .typeSymbolicLink && zielJetzt == inhalt,
                "angefasst: unter dem Namen liegt \(art?.rawValue ?? "nichts"), Ziel unverändert \(zielJetzt == inhalt) — \(meldungen(n))")
        #expect(bp2Kopf(f.inAblage(echt)) != "Klartext", "die echte Rettungskopie: \(bp2Kopf(f.inAblage(echt)))")
        // Unmittelbar an der Schnittstelle: Auch ein ausdrücklich genannter Verweis wird nicht ersetzt.
        let tresor = try #require(n.tresor)
        let bilanz = n.sicherung.ablage.klartextImRegisterVersiegeln([verweis], mit: tresor, hoechstens: Sicherungsdienst.lesedecke)
        let artDanach = (try? FileManager.default.attributesOfItem(atPath: f.inAblage(verweis).path))?[.type] as? FileAttributeType
        #expect(bilanz.umgestellt.isEmpty && artDanach == .typeSymbolicLink, "\(bilanz)")
    }

    @Test("F100-12 b: Ein Verweis ohne Ziel als Quelle oder Ziel des Beiseitelegens — die App folgt ihm nicht",
          arguments: ["quelle", "ziel"])
    func bp2ToterVerweis(_ lage: String) throws {
        let f = try fall("bp2-f100-12b-\(lage)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let ablage = Ablage(ordner: f.ablage)
        let quelle = f.inAblage(Self.archivname), name = "archiv-fremd-2026-11-30-100000.json"
        let nirgends = f.draussen("gibt-es-nicht.json")
        if lage == "quelle" {
            try FileManager.default.createSymbolicLink(at: quelle, withDestinationURL: nirgends)
        } else {
            try Data("archiv".utf8).write(to: quelle, options: [.atomic])
            try FileManager.default.createSymbolicLink(at: f.inAblage(name), withDestinationURL: nirgends)
        }
        let ergebnis = ablage.dateiBeiseitelegen(quelle, als: name)
        let quelleLiegt = (try? FileManager.default.destinationOfSymbolicLink(atPath: quelle.path)) != nil
            || FileManager.default.fileExists(atPath: quelle.path)
        #expect(ergebnis != nil && !quelleLiegt, "Rückgabe \(ergebnis ?? "nil"), Quelle liegt \(quelleLiegt) — \(namen(f.ablage))")
        if lage == "ziel" {
            #expect(ergebnis == "archiv-fremd-2026-11-30-100000-2.json", "die Kopie weicht dem belegten Namen aus: \(ergebnis ?? "nil")")
            #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: f.inAblage(name).path)) != nil,
                    "der Verweis unter dem Namen der Kopie bleibt liegen — \(namen(f.ablage))")
        }
    }

    @Test("F103-06 (1): Zwei Kopien unter demselben Namen — die zweite bekommt einen Zähler und ersetzt die erste nicht")
    func bp2ZweiKopienEinName() throws {
        let f = try fall("bp2-f103-06-1")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let ablage = Ablage(ordner: f.ablage)
        let ziel = f.inAblage("lernende.json"), name = "lernende-beschaedigt-2026-11-30-100000.json"
        try Data("erste".utf8).write(to: ziel, options: [.atomic])
        let erste = ablage.dateiKopieren(ziel, als: name)
        try Data("zweite".utf8).write(to: ziel, options: [.atomic])
        let zweite = ablage.dateiKopieren(ziel, als: name)
        #expect(erste == name && zweite == "lernende-beschaedigt-2026-11-30-100000-2.json", "gemeldet \(erste ?? "nil"), \(zweite ?? "nil")")
        let inhalt = [erste, zweite].compactMap { $0 }.map { String(decoding: (try? Data(contentsOf: f.inAblage($0))) ?? Data(), as: UTF8.self) }
        #expect(inhalt == ["erste", "zweite"], "\(namen(f.ablage)) mit \(inhalt)")
        // Dasselbe für die Sitzpläne.
        try Data("plan eins".utf8).write(to: f.inAblage("sitzplaene.json"), options: [.atomic])
        let p1 = ablage.sitzplaeneKopieren(als: "sitzplaene-bereinigt-2026-11-30-100000.json")
        try Data("plan zwei".utf8).write(to: f.inAblage("sitzplaene.json"), options: [.atomic])
        let p2 = ablage.sitzplaeneKopieren(als: "sitzplaene-bereinigt-2026-11-30-100000.json")
        #expect(p1 == "sitzplaene-bereinigt-2026-11-30-100000.json" && p2 == "sitzplaene-bereinigt-2026-11-30-100000-2.json",
                "gemeldet \(p1 ?? "nil"), \(p2 ?? "nil")")
        #expect((try? Data(contentsOf: f.inAblage("sitzplaene-bereinigt-2026-11-30-100000.json"))) == Data("plan eins".utf8))
    }

    // A3 a (E1860, E1902), F103-08 (2): „Versiegeln“ liest den Schlüssel beim Antworten neu. Der Schutz wechselt hier an
    // der Schnittstelle, an der Oberfläche vorbei: Am Fenster der Probe ließ die Oberfläche den Wechsel unter der
    // stehenden Frage nicht zu (gemessen am 09.12.2026), eine Sperre im Code haben aber nur die Menübefehle. Bis zur
    // Behebung galt der Schlüssel vom Stellen der Frage (gemessen am 06.12.2026): Die Kopie öffnete sich unter dem
    // Schlüssel der Sitzung nicht mehr.
    @Test("F103-08 (2): Wechselt der Schutz unter der stehenden Rückfrage zu Rettungskopien, gilt „Versiegeln“ unter dem Schlüssel, der beim Antworten gilt — nach „Schlüssel erneuern“ öffnet sich die Kopie unter dem neuen Schlüssel, nach dem Aufheben versiegelt die App nichts und meldet es, ohne etwas über die Dateien zu sagen (A3 a, W2, E1910)",
          arguments: ["erneuern", "aufhebenOhneLernende", "aufhebenLernendenkopie"])
    func bp2A3SchluesselBeimAntworten(_ wechsel: String) async throws {
        let f = try fall("bp2-a3-\(wechsel)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        if wechsel != "erneuern" {
            for name in ["lernende.json", Self.archivname] {
                try FileManager.default.moveItem(at: f.inAblage(name), to: f.draussen(name))
            }
        }
        // Beim Aufheben löscht die App Rettungskopien der Lernenden (E278) — darum dort einmal eine der Sitzpläne, die
        // liegen bleibt, und einmal eine der Lernenden, die danach fort ist (RR-BP2-02, E1910).
        let name = wechsel == "aufhebenOhneLernende" ? "sitzplaene-unerwartet-2026-11-30-100000.json" : "lernende-alt-2026-11-30-100000.json"
        try Data(#"{"alt":true}"#.utf8).write(to: f.inAblage(name), options: [.atomic])
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        let frage = try #require(n.rueckfrage, "die Rückfrage steht — \(meldungen(n))")
        #expect(frage.bestaetigung == "Versiegeln" && frage.ort == .hauptansicht)
        // Woran die Menübefehle abprallen: Unter der Frage gilt ein Dialog als offen.
        #expect(n.dialogOffen && n.offenerDialog == nil && n.naechsterDialog == nil)
        let vorher = try Data(contentsOf: f.inAblage(name))
        // An der Schnittstelle, an der Oberfläche vorbei:
        if wechsel == "erneuern" {
            _ = try n.schluesselErneuernVorbereiten(alt: Self.passphrase, neu: Self.neuePassphrase)
            n.verschluesselungEinschalten()
        } else {
            _ = n.verschluesselungAufheben()
        }
        let stehtWeiter = n.rueckfrage?.id == frage.id
        try #require(stehtWeiter, "die Frage steht nach dem Wechsel weiter — \(meldungen(n))")
        n.rueckfrageBeantworten(true)
        let jetzt = (try? Data(contentsOf: f.inAblage(name))) ?? Data()
        let texte = n.meldungen.map(\.text)
        if wechsel == "erneuern" {
            let oeffnet = (try? n.tresor?.oeffnen(jetzt)) != nil
            #expect(Tresor.istBehaelter(jetzt) && oeffnet && n.verschluesselungsstand == .an,
                    "versiegelt unter dem Schlüssel, der beim Antworten gilt — \(bp2Kopf(f.inAblage(name))), öffnet \(oeffnet), Stand \(n.verschluesselungsstand) — \(meldungen(n))")
            #expect(texte.contains("1 Rettungskopie ist jetzt versiegelt."), "\(meldungen(n))")
        } else {
            if wechsel == "aufhebenLernendenkopie" {
                let liegt = FileManager.default.fileExists(atPath: f.inAblage(name).path)
                #expect(!liegt && n.verschluesselungsstand == .aus,
                        "das Aufheben hat die Rettungskopie der Lernenden gelöscht — liegt \(liegt), Stand \(n.verschluesselungsstand) — \(meldungen(n))")
            } else {
                #expect(jetzt == vorher && n.verschluesselungsstand == .aus,
                        "nach dem Aufheben bleibt die Kopie, wie sie lag — \(bp2Kopf(f.inAblage(name))), Stand \(n.verschluesselungsstand) — \(meldungen(n))")
            }
            #expect(texte.contains("Die App hat nichts versiegelt, weil die Verschlüsselung inzwischen aufgehoben ist."), "\(meldungen(n))")
            #expect(!texte.contains { $0.contains("liegen") && $0.contains("Rettungskopie") },
                    "keine Aussage darüber, was mit den Dateien ist — \(meldungen(n))")
        }
    }

    @Test("F103-08 (3): Eine Rettungskopie, zwischen Frage und Antwort geleert, wird nicht zum Behälter ohne Inhalt")
    func bp2GeleerteRettungskopie() async throws {
        let f = try fall("bp2-f103-08-3")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        let name = "lernende-alt-2026-11-30-100000.json"
        try Data(#"{"alt":true}"#.utf8).write(to: f.inAblage(name), options: [.atomic])
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        try #require(n.rueckfrage?.ablehnung == "Liegen lassen", "\(meldungen(n))")
        try Data().write(to: f.inAblage(name), options: [.atomic])
        n.rueckfrageBeantworten(true)
        #expect(bp2Kopf(f.inAblage(name)) == "leer", "liegt jetzt: \(bp2Kopf(f.inAblage(name))) — \(meldungen(n))")
    }

    @Test("F103-06 (2): Das Aufräumen verwaister Sitzpläne meldet einen Schreibfehler (W6), und die Pläne bleiben in der Datei",
          arguments: [1, 2])
    func bp2VerwaisteNichtBeiseitegelegt(_ anzahl: Int) async throws {
        let f = try fall("bp2-f103-06-2-\(anzahl)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let a = Planungsspeicher(ablage: Ablage(ordner: f.ablage, merker: f.merker))
        a.starten()
        try neu(a, "Klar")
        a.jetztSichern()
        for nr in 1...anzahl {
            let grund = a.sitzplaene.setzen(Sitzplan.anordnen(klasseId: "ohne-klasse-\(nr)", namen: ["Cem Can"]), fuer: "ohne-klasse-\(nr)")
            try #require(grund == nil, "Vorbedingung: der Plan ist geschrieben")
        }
        let vorher = a.sitzplaene.plaene.count
        a.sicherung.ablage.schreibsperre = { "eine Sperre der Prüfung" }
        a.sitzplaeneAufraeumen()
        a.sicherung.ablage.schreibsperre = nil
        let satz = anzahl == 1
            ? "Ein Sitzplan ohne Klasse ließ sich nicht beiseitelegen (eine Sperre der Prüfung). Der Plan bleibt in der Datei, "
              + "und die App versucht es beim nächsten Start erneut."
            : "2 Sitzpläne ohne Klasse ließen sich nicht beiseitelegen (eine Sperre der Prüfung). Die Pläne bleiben in der Datei, "
              + "und die App versucht es beim nächsten Start erneut."
        #expect(a.meldungen.contains { $0.text == satz }, "\(meldungen(a))")
        #expect(a.sitzplaene.plaene.count == vorher, "Pläne vorher \(vorher), nachher \(a.sitzplaene.plaene.count)")
        // Ohne das Hindernis gehen die Pläne beim nächsten Aufräumen in die Rettungskopie.
        a.sitzplaeneAufraeumen()
        #expect(a.sitzplaene.plaene.count == vorher - anzahl && namen(f.ablage).contains { $0.hasPrefix("sitzplaene-verwaist-") },
                "\(namen(f.ablage)) — \(meldungen(a))")
    }

    @Test("F103-01: „Versiegeln“ in der Rückfrage gibt Klartext unter dem Namen einer Fassung davor den Inhalt „Rohdaten“, nicht „Planung“ (V6)",
          arguments: ["planung-vorher-2026-11-30-100000.json", "planung-vorher Kopie.json",
                      "planung-bereinigt-2026-11-30-100000.json"])
    func bp2GepflanzteFassungDavor(_ name: String) async throws {
        let f = try fall("bp2-f103-01")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        try klartext("Gepflanzt").write(to: f.inAblage(name), options: [.atomic])
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        try #require(n.planung?.titel == "Echt 2", "\(meldungen(n))")
        let frage = try #require(n.rueckfrage, "die Rückfrage zu Rettungskopien steht — \(meldungen(n))")
        #expect(frage.text.contains(name), "\(frage.text)")
        n.rueckfrageBeantworten(true)
        #expect(bp2Kopf(f.inAblage(name)) == Tresor.Inhalt.rohdaten.rawValue, "Inhalt im Kopf: \(bp2Kopf(f.inAblage(name))) — \(meldungen(n))")
        // Die Folge, die die Review beschreibt: Die Datei wird später zu `planung.json`; der nächste Start lädt sie nicht.
        n.jetztSichern()
        try FileManager.default.moveItem(at: f.inAblage("planung.json"), to: f.draussen("planung-echt.json"))
        try FileManager.default.moveItem(at: f.inAblage(name), to: f.inAblage("planung.json"))
        let r = neuerStart(f)
        if r.entsperrungOffen { await r.entsperren(passphrase: Self.passphrase) }
        #expect(r.planung?.titel != "Gepflanzt", "nach dem Umbenennen geladen: \(r.planung?.titel ?? "keine Planung") — \(meldungen(r))")
    }

    @Test("F103-01 (A27): Die Rückfrage zu Rettungskopien sagt bei der Kopie einer Planung, dass die App sie versiegelt erst nach dem Aufheben wieder öffnet")
    func bp2RueckfrageKopieEinerPlanung() {
        let kopf = "1 Rettungskopie liegt im Klartext neben der versiegelten Planung: "
        let ohne = Planungsspeicher.rettungskopienText(["lernende-alt-2026-11-30-100000.json"])
        #expect(ohne == kopf + "„lernende-alt-2026-11-30-100000.json“. Jetzt versiegeln oder liegen lassen?\n\n"
                + "Versiegelt ist sie nur noch mit dem Schlüssel dieser Planung lesbar. Eine liegen gelassene Rettungskopie bleibt "
                + "im Klartext; die Übersicht der Verschlüsselung unter „Einstellungen“ nennt sie.", "\(ohne)")
        let eine = Planungsspeicher.rettungskopienText(["planung-vorher-2026-11-30-100000.json"])
        #expect(eine == kopf + "„planung-vorher-2026-11-30-100000.json“. Jetzt versiegeln oder liegen lassen?\n\n"
                + "Versiegelt ist sie nur noch mit dem Schlüssel dieser Planung lesbar. Die App öffnet eine versiegelte Kopie einer "
                + "Planung erst nach dem Aufheben der Verschlüsselung wieder. Eine liegen gelassene Rettungskopie bleibt im "
                + "Klartext; die Übersicht der Verschlüsselung unter „Einstellungen“ nennt sie.", "\(eine)")
        let mehrere = Planungsspeicher.rettungskopienText(["lernende-alt-1.json", "planung-bereinigt-1.json", "planung-vorher-1.json"])
        #expect(mehrere == "3 Rettungskopien liegen im Klartext neben der versiegelten Planung: „lernende-alt-1.json“, "
                + "„planung-bereinigt-1.json“, „planung-vorher-1.json“. Jetzt versiegeln oder liegen lassen?\n\n"
                + "Versiegelt sind sie nur noch mit dem Schlüssel dieser Planung lesbar. Die App öffnet versiegelte Kopien einer "
                + "Planung erst nach dem Aufheben der Verschlüsselung wieder. Liegen gelassene Rettungskopien bleiben im "
                + "Klartext; die Übersicht der Verschlüsselung unter „Einstellungen“ nennt sie.", "\(mehrere)")
    }

    @Test("RS-B1: Die Rettungskopien, die sich nicht versiegeln ließen, stehen nach Grund gruppiert, je Grund ein Satz (A16)")
    func bp2UebrigNachGrund() {
        var bilanz = Ablage.Nebendateienbilanz()
        bilanz.uebrig = [.init(name: "a.json", grund: "nicht mehr da"),
                         .init(name: "c.json", grund: "Die Übergangsdatei ist nicht lesbar: Fehler 5."),
                         .init(name: "b.json", grund: "nicht mehr da"), .init(name: "d.json", grund: "nicht mehr da")]
        let text = Planungsspeicher.rettungskopienUebrigText(bilanz)
        #expect(text == "„a.json“, „b.json“ und „d.json“ ließen sich nicht versiegeln (nicht mehr da). "
                + "„c.json“ ließ sich nicht versiegeln. Die Übergangsdatei ist nicht lesbar: Fehler 5.", "\(text)")
        bilanz.uebrig = [.init(name: "a.json", grund: "nicht mehr da"), .init(name: "b.json", grund: "nicht mehr da")]
        let zwei = Planungsspeicher.rettungskopienUebrigText(bilanz)
        #expect(zwei == "„a.json“ und „b.json“ ließen sich nicht versiegeln (nicht mehr da).", "\(zwei)")
    }

    @Test("RS-B6: Lässt sich der Ordner der Ablage nicht lesen, heißt der Grund „der Ordner der Ablage lässt sich nicht lesen“ (A16, R1a-03)")
    func bp2OrdnerUnlesbarAlsGrund() throws {
        let f = try fall("bp2-rs-b6")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: f.ablage.path)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let ablage = Ablage(ordner: f.ablage, merker: f.merker), tresor = Tresor.neu()
        let name = "lernende-alt-2026-11-30-100000.json"
        try Data(#"{"alt":true}"#.utf8).write(to: f.inAblage(name), options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: f.ablage.path)
        let grund = "der Ordner der Ablage lässt sich nicht lesen"
        let frage = ablage.klartextImRegisterVersiegeln([name], mit: tresor, hoechstens: Sicherungsdienst.lesedecke)
        #expect(frage.uebrig.map(\.name) == [name] && frage.uebrig.first?.grund == grund, "\(frage)")
        let start = ablage.altbestaendeVersiegeln(mit: tresor, hoechstens: Sicherungsdienst.lesedecke)
        #expect(start.uebrig.count == 1 && start.uebrig.first?.grund == grund, "\(start)")
        let generation = ablage.generationErzeugen(neu: tresor, alter: nil, hoechstens: Sicherungsdienst.lesedecke).bilanz
        #expect(generation.uebrig.count == 1 && generation.uebrig.first?.grund == grund, "\(generation)")
    }

    @Test("F103-05, RS-F14: Die Rückfrage nennt eine Rettungskopie, die sich nicht lesen lässt, in einem eigenen Satz und nicht als Klartext (A1 d, W1)")
    func bp2NichtLesbarEigenerSatz() async throws {
        let f = try fall("bp2-f103-05")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        let behaelter = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        let nameB = "sitzplaene-beschaedigt-2026-11-30-100000.json", nameK = "lernende-alt-2026-11-30-100000.json"
        try Data(behaelter.prefix(behaelter.count / 2)).write(to: f.inAblage(nameB), options: [.atomic])
        try Data(#"{"alt":true}"#.utf8).write(to: f.inAblage(nameK), options: [.atomic])
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        let frage = try #require(n.rueckfrage, "die Rückfrage steht — \(meldungen(n))")
        #expect(frage.text == "1 Rettungskopie liegt im Klartext neben der versiegelten Planung: „\(nameK)“. Eine weitere lässt "
                + "sich nicht lesen: „\(nameB)“. Die App kann nicht erkennen, ob sie beschädigter Klartext oder schon verschlüsselt ist. Jetzt versiegeln oder "
                + "liegen lassen?\n\nVersiegelt sind sie nur noch mit dem Schlüssel dieser Planung lesbar. Liegen gelassene "
                + "Rettungskopien bleiben, wie sie sind; die Übersicht der Verschlüsselung unter „Einstellungen“ nennt sie.",
                "\(frage.text)")
        // Das Verhalten bleibt (E1858): Die Übersicht nennt beide, und „Versiegeln“ versiegelt beide — um den
        // abgeschnittenen Behälter liegt danach eine zweite Hülle (dokumentierte Grenze, ohne Verlust).
        let uebersicht = await n.offenliegendeDateienErmitteln()
        #expect(uebersicht.namen.contains(nameB) && uebersicht.namen.contains(nameK) && uebersicht.unlesbar == [nameB],
                "\(uebersicht)")
        n.rueckfrageBeantworten(true)
        #expect(bp2Kopf(f.inAblage(nameB)) == "rohdaten" && bp2Kopf(f.inAblage(nameK)) == "rohdaten",
                "\(bp2Kopf(f.inAblage(nameB))), \(bp2Kopf(f.inAblage(nameK))) — \(meldungen(n))")
    }

    @Test("F103-05, RS-F14: Die Rückfrage hat für nicht lesbare Rettungskopien eigene Formen in Einzahl und Mehrzahl, allein und neben lesbaren (W1)")
    func bp2RueckfrageNichtLesbarFormen() {
        let schluss = "die Übersicht der Verschlüsselung unter „Einstellungen“ nennt sie."
        #expect(Planungsspeicher.rettungskopienText(["c.json"], unlesbar: ["c.json"])
                == "1 Rettungskopie neben der versiegelten Planung lässt sich nicht lesen: „c.json“. Die App kann nicht "
                   + "erkennen, ob sie beschädigter Klartext oder schon verschlüsselt ist. Jetzt versiegeln oder liegen lassen?\n\nVersiegelt ist sie nur "
                   + "noch mit dem Schlüssel dieser Planung lesbar. Eine liegen gelassene Rettungskopie bleibt, wie sie ist; "
                   + schluss)
        #expect(Planungsspeicher.rettungskopienText(["c.json", "d.json"], unlesbar: ["c.json", "d.json"])
                == "2 Rettungskopien neben der versiegelten Planung lassen sich nicht lesen: „c.json“, „d.json“. Die App "
                   + "kann nicht erkennen, ob sie beschädigter Klartext oder schon verschlüsselt sind. Jetzt versiegeln oder liegen lassen?\n\n"
                   + "Versiegelt sind sie nur noch mit dem Schlüssel dieser Planung lesbar. Liegen gelassene "
                   + "Rettungskopien bleiben, wie sie sind; " + schluss)
        #expect(Planungsspeicher.rettungskopienText(["a.json", "b.json", "c.json", "d.json"], unlesbar: ["c.json", "d.json"])
                == "2 Rettungskopien liegen im Klartext neben der versiegelten Planung: „a.json“, „b.json“. 2 weitere lassen "
                   + "sich nicht lesen: „c.json“, „d.json“. Die App kann nicht erkennen, ob sie beschädigter Klartext oder schon verschlüsselt sind. "
                   + "Jetzt versiegeln oder liegen lassen?\n\nVersiegelt sind sie nur noch mit dem Schlüssel dieser Planung "
                   + "lesbar. Liegen gelassene Rettungskopien bleiben, wie sie sind; " + schluss)
        #expect(Planungsspeicher.rettungskopienText(["a.json", "c.json"], unlesbar: ["c.json"])
                == "1 Rettungskopie liegt im Klartext neben der versiegelten Planung: „a.json“. Eine weitere lässt sich nicht "
                   + "lesen: „c.json“. Die App kann nicht erkennen, ob sie beschädigter Klartext oder schon verschlüsselt ist. Jetzt versiegeln oder "
                   + "liegen lassen?\n\nVersiegelt sind sie nur noch mit dem Schlüssel dieser Planung lesbar. Liegen "
                   + "gelassene Rettungskopien bleiben, wie sie sind; " + schluss)
        // Ohne nicht lesbare Datei bleibt der Wortlaut, wie er war (E1553) — auch wenn die Menge andere Namen trägt.
        #expect(Planungsspeicher.rettungskopienText(["a.json"], unlesbar: ["x.json"])
                == Planungsspeicher.rettungskopienText(["a.json"]))
        // A27 zählt nur lesbare Kopien einer Planung: Eine, die sich nicht lesen lässt, öffnet die App auch nach dem
        // Aufheben nicht.
        let satz = "Die App öffnet eine versiegelte Kopie einer Planung erst nach dem Aufheben der Verschlüsselung wieder. "
        #expect(!Planungsspeicher.rettungskopienText(["planung-beschaedigt-1.json"], unlesbar: ["planung-beschaedigt-1.json"])
            .contains("öffnet"))
        #expect(Planungsspeicher.rettungskopienText(["planung-beschaedigt-1.json", "planung-vorher-1.json"],
                                                    unlesbar: ["planung-beschaedigt-1.json"]).contains(satz))
    }

    @Test("F103-05, RS-F14: Die Übersicht nennt nicht lesbare Dateien in einem eigenen Satz und trägt dann die Überschrift „Unverschlüsselt oder unlesbar …“ (W1)")
    func bp2UebersichtNichtLesbarFormen() {
        let einzahl = " Die App versiegelt sie nicht von sich aus. Wird sie nicht mehr gebraucht, kann sie im Finder gelöscht "
            + "und der Papierkorb geleert werden („Ablage → Ordner der Autosicherung zeigen“)."
        let mehrzahl = " Die App versiegelt sie nicht von sich aus. Werden sie nicht mehr gebraucht, können sie im Finder "
            + "gelöscht werden („Ablage → Ordner der Autosicherung zeigen“); danach kann der Papierkorb geleert werden."
        #expect(Planungsspeicher.unverschluesseltText(["c.json"], unlesbar: ["c.json"])
                == "„c.json“ lässt sich nicht lesen. Die App kann nicht erkennen, ob diese Datei beschädigter Klartext oder schon verschlüsselt ist."
                   + einzahl)
        #expect(Planungsspeicher.unverschluesseltText(["c.json", "d.json"], unlesbar: ["c.json", "d.json"])
                == "Diese Dateien lassen sich nicht lesen: „c.json“, „d.json“. Die App kann nicht erkennen, ob sie beschädigter Klartext oder schon "
                   + "verschlüsselt sind." + mehrzahl)
        // Der gemischte Fall steht seit E2067 in der Prüfung darunter.
        #expect(Planungsspeicher.unverschluesseltText(["a.json"], unlesbar: ["x.json"])
                == Planungsspeicher.unverschluesseltText(["a.json"]))
        #expect(Planungsspeicher.unverschluesseltUeberschrift(unlesbar: true) == "Unverschlüsselt oder unlesbar im Ordner der Ablage")
        #expect(Planungsspeicher.unverschluesseltUeberschrift(unlesbar: false) == "Unverschlüsselt im Ordner der Ablage")
    }

    @Test("R104-W1c-04 (E2067), Z-N3-01 (E2081): Liegen lesbare und nicht lesbare Dateien zugleich da, nennt die Übersicht die nicht lesbaren als „weitere“ und sagt „Die App versiegelt keine der genannten Dateien von sich aus.“")
    func r104W1c04UebersichtGemischt() {
        let schluss = " Die App versiegelt keine der genannten Dateien von sich aus. Werden sie nicht mehr gebraucht, können sie im "
            + "Finder gelöscht werden („Ablage → Ordner der Autosicherung zeigen“); danach kann der Papierkorb geleert werden."
        let eineUnlesbar = " Eine weitere Datei lässt sich nicht lesen: „c.json“. Die App kann nicht erkennen, ob diese "
            + "Datei beschädigter Klartext oder schon verschlüsselt ist."
        let zweiUnlesbar = " Weitere Dateien lassen sich nicht lesen: „c.json“, „d.json“. Die App kann nicht erkennen, ob "
            + "sie beschädigter Klartext oder schon verschlüsselt sind."
        let eineLesbar = "„a.json“ liegt unverschlüsselt im Ordner der Ablage."
        let zweiLesbar = "Diese Dateien liegen unverschlüsselt im Ordner der Ablage: „a.json“, „b.json“."
        #expect(Planungsspeicher.unverschluesseltText(["a.json", "c.json"], unlesbar: ["c.json"])
                == eineLesbar + eineUnlesbar + schluss)
        #expect(Planungsspeicher.unverschluesseltText(["a.json", "c.json", "d.json"], unlesbar: ["c.json", "d.json"])
                == eineLesbar + zweiUnlesbar + schluss)
        #expect(Planungsspeicher.unverschluesseltText(["a.json", "b.json", "c.json"], unlesbar: ["c.json"])
                == zweiLesbar + eineUnlesbar + schluss)
        #expect(Planungsspeicher.unverschluesseltText(["a.json", "b.json", "c.json", "d.json"], unlesbar: ["c.json", "d.json"])
                == zweiLesbar + zweiUnlesbar + schluss)
        // Ohne Mischung bleibt der mittlere Satz, wie er entschieden ist (E1561), und kein Satz sagt „weitere“.
        for namen in [["a.json"], ["a.json", "b.json"]] {
            let rein = Planungsspeicher.unverschluesseltText(namen)
            #expect(rein.contains(" Die App versiegelt sie nicht von sich aus. ") && !rein.contains("eitere"), Comment(rawValue: rein))
        }
        let nurUnlesbar = Planungsspeicher.unverschluesseltText(["c.json", "d.json"], unlesbar: ["c.json", "d.json"])
        #expect(nurUnlesbar.contains(" Die App versiegelt sie nicht von sich aus. ") && !nurUnlesbar.contains("eitere"),
                Comment(rawValue: nurUnlesbar))
    }

    @Test("R104-W3a-05 (E2066), F64-01 (E2110): Die Abweisungen sagen „noch nicht gelesen“, der Sperrhinweis der Lernendenverwaltung sagt „noch nicht verfügbar“ und wann die App liest")
    func r104W3a05NochNichtGelesen() {
        #expect(Lernendendienst.aufnahmeOffenGrund == "die App hat die Jahresdatei in dieser Sitzung noch nicht gelesen")
        #expect(Lernendendienst.aufnahmeOffenHinweis == Self.ungelesenHinweis,
                Comment(rawValue: Lernendendienst.aufnahmeOffenHinweis))
    }

    // Z-BP2-09 (E1903): Bis dahin sagte die Unterzeile auch von einer nicht lesbaren Datei „nicht versiegelt“, die Zeile
    // darunter aber, die App könne es nicht erkennen. Dass das Blatt diese Funktion nutzt, zeigt nur das Abbild.
    @Test("F103-05, RS-F14: Die Unterzeile der Übersicht sagt von einer Datei, die sich nicht lesen lässt, nicht „nicht versiegelt“ — sie endet dann auf „… die unten genannten Dateien nicht oder nicht erkennbar“; ohne eine solche bleibt sie wörtlich (E1903)")
    func bp2UnterzeileNichtErkennbar() {
        #expect(Planungsspeicher.unverschluesseltUnterzeile(unlesbar: true)
                == "Eingeschaltet — Ablage, Lesezeichen, Sicherungskopie und Export sind versiegelt, die unten genannten Dateien nicht oder nicht erkennbar")
        #expect(Planungsspeicher.unverschluesseltUnterzeile(unlesbar: false)
                == "Eingeschaltet — Ablage, Lesezeichen, Sicherungskopie und Export sind versiegelt, die unten genannten Dateien nicht")
    }

    @Test("F103-08 (1), RS-F13: Beim Start ohne planung.json bewahrt die App die Fassung davor unter einem Stempelnamen; ein zweiter Start legt keine weitere Kopie an (A2)")
    func bp2FassungDavorBewahrt() async throws {
        let f = try fall("bp2-a2-start")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.dateiFehlt, f)
        let vorher = try Data(contentsOf: f.inAblage("planung-vorher.json"))
        let kopien = namen(f.ablage).filter { $0.hasPrefix("planung-vorher-") }
        let kopie = try #require(kopien.first, "eine gestempelte Kopie liegt — \(namen(f.ablage))")
        let bewahrt = try Data(contentsOf: f.inAblage(kopie))
        #expect(kopien.count == 1 && bewahrt == vorher && n.fassungDavorBewahrt == kopie,
                "\(namen(f.ablage)), gemerkt: \(n.fassungDavorBewahrt ?? "nichts")")
        // Der zweite Start findet die bytegleiche Kopie und legt keine weitere an.
        let zweiter = neuerStart(f)
        #expect(zweiter.planung == nil && zweiter.fassungDavorBewahrt == kopie
                && namen(f.ablage).filter { $0.hasPrefix("planung-vorher-") } == kopien, "\(namen(f.ablage))")
        // Ohne Fassung davor gibt es nichts zu bewahren.
        try FileManager.default.moveItem(at: f.inAblage("planung-vorher.json"), to: f.draussen("planung-vorher.json"))
        let dritter = neuerStart(f)
        #expect(dritter.fassungDavorBewahrt == nil
                && namen(f.ablage).filter { $0.hasPrefix("planung-vorher-") } == kopien, "\(namen(f.ablage))")
    }

    @Test("F103-08 (1), RS-F13: Trägt die gestempelte Kopie bei der Übernahme die Fassung davor nicht mehr, zieht die App die Fassung davor nicht nach — sie bleibt, wie sie lag (A2)",
          arguments: ["fehlt", "anders"])
    func bp2OhneKopieKeinNachziehen(_ lage: String) async throws {
        let f = try fall("bp2-a2-ohne-kopie-\(lage)")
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
        let kopie = try #require(n.fassungDavorBewahrt, "Vorbedingung: die Kopie liegt — \(namen(f.ablage))")
        // Zwischen Start und Übernahme geht die Kopie verloren oder bekommt einen anderen Inhalt.
        if lage == "fehlt" {
            try FileManager.default.moveItem(at: f.inAblage(kopie), to: f.draussen(kopie))
        } else {
            try Data(#"{"anders":true}"#.utf8).write(to: f.inAblage(kopie), options: [.atomic])
        }
        try await uebernehmen(n, f.kopie, passphrase: Self.passphrase, sichern: false)
        try #require(n.planung?.titel == "Klar" && n.verschluesselungsstand == .an, "\(meldungen(n))")
        let vorher = try Data(contentsOf: f.inAblage("planung-vorher.json"))
        #expect(vorher == alt, "die Fassung davor liegt, wie sie lag — \(namen(f.ablage))")
    }
}

// ── BP6 (v104): Prüfungslücken und Wächter ───────────────────────────────────────────────────────────────────────
// Jede Prüfung trägt ihre Kennung im Titel (E1899). Die Netze von RS-D6 sind je mit einer Gegenprobe am Programm belegt.

/// Merkt sich jeden Namen mit „-fremd-“, der bei einem Blick in den Ordner dort lag (R104-W3a-03). Sperrt nichts.
private final class Kopienzeuge: @unchecked Sendable {
    private let schloss = NSLock()
    private var bisher: Set<String> = []
    var gesehen: Set<String> { schloss.withLock { bisher } }
    func festhalten(_ ordner: URL) {
        let jetzt = (try? FileManager.default.contentsOfDirectory(atPath: ordner.path)) ?? []
        schloss.withLock { bisher.formUnion(jetzt.filter { $0.contains("-fremd-") }) }
    }
}

/// Eine Sperre der Ablage, die genau einmal greift: Die nächste Änderung scheitert, jede weitere geht wieder durch.
private final class Einmalsperre: @unchecked Sendable {
    private let schloss = NSLock()
    private var offen = true
    func greifen() -> String? {
        schloss.withLock {
            guard offen else { return nil }
            offen = false
            return "eine Sperre der Prüfung"
        }
    }
    var verbraucht: Bool { schloss.withLock { !offen } }
}

extension OhnePlanungPruefungen {

    /// Hält fest, welche Kopien „…-fremd-…“ im Ordner lagen, sooft die Ablage vor einer Änderung nach ihrer Schreibsperre
    /// fragt (R104-W3a-03). Auch das Verwerfen mit Vergleich (`kopieVerwerfenWennGleich`) fragt vorher: Eine Kopie, die
    /// entstand und wieder fort ist, steht danach hier. Die Sperre selbst antwortet wie bisher.
    private func kopienBeobachten(_ n: Planungsspeicher, in ordner: URL) -> Kopienzeuge {
        let ablage = n.sicherung.ablage
        let bisher = ablage.schreibsperre
        let zeuge = Kopienzeuge()
        ablage.schreibsperre = {
            zeuge.festhalten(ordner)
            return bisher?()
        }
        return zeuge
    }

    /// Die nächste Änderung an der Ablage scheitert — über die Schreibsperre, die die Ablage vor jeder Änderung fragt.
    /// Die bisherige Sperre wird weiter zuerst gefragt. Die Aufnahme zur Übernahme legt ihre Kopie an, bevor der
    /// Übergang schreibt; die Prüfungen sichern das am Grund der Abweisung zu.
    private func naechsteAenderungScheitert(_ n: Planungsspeicher) -> Einmalsperre {
        let ablage = n.sicherung.ablage
        let bisher = ablage.schreibsperre
        let sperre = Einmalsperre()
        ablage.schreibsperre = { bisher?() ?? sperre.greifen() }
        return sperre
    }

    @Test("RS-D6 (R102-W3-05, P-N1): Lässt sich die Kopie der Sitzpläne nicht anlegen, weist die App die Übernahme ab, und die Sitzplandatei liegt Byte für Byte wie zuvor")
    func rsD6KopieDerSitzplaeneMisslingt() async throws {
        let f = try fall("rs-d6-sitzplaene")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.zweiterStart, f)
        // Eine Sitzplandatei, die sich unter keinem Schlüssel öffnen lässt: Die Aufnahme will sie als Kopie bewahren.
        let kaputt = Data("kaputt{".utf8)
        try kaputt.write(to: f.inAblage("sitzplaene.json"), options: [.atomic])
        let vorher = liegend(f.ablage), namenVorher = namen(f.ablage)
        let sperre = naechsteAenderungScheitert(n)
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(sperre.verbraucht, "Vorbedingung: Die Sperre der Prüfung hat gegriffen")
        #expect(n.planung == nil && n.verschluesselungsstand == .aus, "die Übernahme ist abgewiesen — \(gemeldet)")
        #expect(gemeldet.contains { $0.contains("die Sitzpläne auf der Platte ließen sich nicht bewahren") }, "\(gemeldet)")
        let jetzt = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        #expect(jetzt == kaputt, "die Sitzplandatei liegt, wie sie lag")
        #expect(liegend(f.ablage) == vorher && namen(f.ablage) == namenVorher,
                "keine Datei kam dazu oder ging fort, die Nebendateien tragen dieselben Byte — \(namen(f.ablage))")
        // Der zweite Versuch in derselben Sitzung: Die Kopie entsteht, erst dann geht die Übernahme durch.
        let zweite = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "\(zweite)")
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("sitzplaene-beschaedigt-") }, "\(namen(f.ablage))")
        let bewahrt = try Data(contentsOf: f.inAblage(kopie))
        #expect(bewahrt == kaputt, "die Kopie trägt die Byte der Sitzplandatei")
    }

    @Test("RS-D6 (R102-W3-05, P-N2): Ist die Sitzplandatei beim Übernehmen nicht mehr zu lesen, weist die App die Übernahme ab und entfernt die Datei nicht")
    func rsD6SitzplaeneBeimUebernehmenUnlesbar() async throws {
        let f = try fall("rs-d6-unlesbar")
        let datei = f.inAblage("sitzplaene.json")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: datei.path)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        let (n, vorher) = try await gestartet(.zweiterStart, f)
        // Beim Start lag sie lesbar; erst danach verliert sie das Leserecht.
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: datei.path)
        try #require((try? Data(contentsOf: datei)) == nil, "Vorbedingung: Die Datei lässt sich nicht lesen")
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung == nil && n.verschluesselungsstand == .aus, "die Übernahme ist abgewiesen — \(gemeldet)")
        #expect(gemeldet == ["„Echt 2“ wurde nicht geöffnet, weil sich die Verschlüsselung nicht einschalten ließ. Die Sitzpläne "
                             + "ließen sich nicht versiegeln: „sitzplaene.json“ ließ sich nicht öffnen (keine Berechtigung). Auf "
                             + "diesem Mac bleibt alles, wie es war."], "\(gemeldet)")
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: datei.path)
        #expect(liegend(f.ablage) == vorher, "Sitzpläne, Jahresdatei, Lesezeichen und Archiv liegen, wie sie lagen")
        #expect(rettungskopien(f.ablage).isEmpty, "\(namen(f.ablage))")
        // Wieder lesbar: Der zweite Versuch in derselben Sitzung gelingt.
        let zweite = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "\(zweite)")
        #expect(bestand(n) == "Sitzpläne 1, Personen 2, Lesezeichen 1", "\(meldungen(n))")
    }

    @Test("RS-D6 (R102-W3-05, P-N3): Lässt sich die Kopie des Behälters der Lesezeichen nicht anlegen, weist die App die Übernahme ab, und der Behälter liegt wie zuvor")
    func rsD6KopieDerLesezeichenMisslingt() async throws {
        let f = try fall("rs-d6-lesezeichen")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        let (n, _) = try await gestartet(.zweiterStart, f)
        let kaputt = Data("auch kaputt{".utf8)
        try kaputt.write(to: f.inAblage("lesezeichen.json"), options: [.atomic])
        let vorher = liegend(f.ablage), namenVorher = namen(f.ablage)
        let sperre = naechsteAenderungScheitert(n)
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(sperre.verbraucht, "Vorbedingung: Die Sperre der Prüfung hat gegriffen")
        #expect(n.planung == nil && n.verschluesselungsstand == .aus, "die Übernahme ist abgewiesen — \(gemeldet)")
        #expect(gemeldet.contains { $0.contains("der Behälter der Lesezeichen auf der Platte ließ sich nicht bewahren") },
                "\(gemeldet)")
        let jetzt = try Data(contentsOf: f.inAblage("lesezeichen.json"))
        #expect(jetzt == kaputt, "der Behälter liegt, wie er lag")
        #expect(liegend(f.ablage) == vorher && namen(f.ablage) == namenVorher,
                "keine Datei kam dazu oder ging fort, die Nebendateien tragen dieselben Byte — \(namen(f.ablage))")
        let zweite = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "\(zweite)")
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("lesezeichen-beschaedigt-") }, "\(namen(f.ablage))")
        let bewahrt = try Data(contentsOf: f.inAblage(kopie))
        #expect(bewahrt == kaputt, "die Kopie trägt die Byte des Behälters")
    }

    @Test("RS-D6 (R102-W3-05; Z-BP6-02): Muss die App die Sitzpläne beim Übernehmen umschreiben oder bereinigen und lässt sich die Kopie des Originals nicht anlegen, weist sie die Übernahme ab, und das Original liegt Byte für Byte wie zuvor")
    func rsD6KopieDesOriginalsMisslingt() async throws {
        let f = try fall("rs-d6-original")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        // Eine Sitzplandatei unter dem Schlüssel der Ablage, die sich nur mit Verlust lesen lässt (Fassung 1, ein Name mit
        // 120 Zeichen). Den Schlüssel gibt ein entsperrter Start.
        let a = neuerStart(f)
        let offen = a.entsperrungOffen
        try #require(offen, "Vorbedingung: Der Start fragt nach der Passphrase")
        await a.entsperren(passphrase: Self.passphrase)
        await a.sicherung.entprelltJetzt()
        let tresor = try #require(a.tresor, "Vorbedingung: entsperrt")
        let roh: [String: Any] = ["typ": Sitzplandatei.typ, "version": 1, "plaene": [
            "k-eins": ["tische": [["id": "t-1", "name": String(repeating: "q", count: 120), "x": 40, "y": 336]]]]]
        let klar = try JSONSerialization.data(withJSONObject: roh)
        let original = try tresor.versiegeln(klar, inhalt: .sitzplaene, ziel: .ablage)
        try original.write(to: f.inAblage("sitzplaene.json"), options: [.atomic])
        // Ohne Planung, zweiter Start — wie `gestartet(.zweiterStart, …)`.
        try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic])
        try FileManager.default.moveItem(at: f.inAblage("planung-vorher.json"), to: f.draussen("planung-vorher.json"))
        _ = neuerStart(f)
        let n = neuerStart(f)
        try #require(n.planung == nil && !n.sicherung.startsperre, "Vorbedingung: ohne Planung, ohne Startsperre")
        let namenVorher = namen(f.ablage)
        let sperre = naechsteAenderungScheitert(n)
        let gemeldet = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(sperre.verbraucht, "Vorbedingung: Die Sperre der Prüfung hat gegriffen")
        #expect(n.planung == nil && n.verschluesselungsstand == .aus, "die Übernahme ist abgewiesen — \(gemeldet)")
        #expect(gemeldet.contains { $0.contains("das Original ist noch nicht bewahrt") }, "\(gemeldet)")
        let jetzt = try Data(contentsOf: f.inAblage("sitzplaene.json"))
        #expect(jetzt == original && namen(f.ablage) == namenVorher, "das Original liegt, wie es lag — \(namen(f.ablage))")
        // Der zweite Versuch in derselben Sitzung: Die Kopie entsteht, erst dann geht die Übernahme durch.
        let zweite = try await uebernehmen(n, f.kopie, passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt 2" && n.verschluesselungsstand == .an, "\(zweite)")
        let kopie = try #require(namen(f.ablage).first { $0.hasPrefix("sitzplaene-bereinigt-") || $0.hasPrefix("sitzplaene-fassung1-") },
                                 "\(namen(f.ablage))")
        // Die Kopie ist ein Behälter: Die Übernahme stellt sie mit um, darum zählt ihr Inhalt, nicht ihre Hülle
        // (gemessen am 11.12.2026: gleiche Länge, andere Byte).
        let bewahrt = try Data(contentsOf: f.inAblage(kopie))
        #expect(Tresor.istBehaelter(bewahrt), "die Kopie liegt verschlüsselt")
        #expect(n.sicherung.ablage.nebendateiTraegt(kopie, klar, tresor: n.tresor), "die Kopie trägt den Inhalt des Originals")
    }

    // ── A8 (E1865): die Fassung davor aus einer neueren Fassung der App ─────────────────────────────────────────────

    /// Die Fassung davor der Ablage, als käme sie aus der nächsten Fassung der App.
    private func a8FassungDavorNeuer(_ f: Fall) throws -> Data {
        let alt = String(decoding: try Data(contentsOf: f.inAblage("planung-vorher.json")), as: UTF8.self)
        let neuer = Data(alt.replacingOccurrences(of: "\"version\":\(Tresor.version),",
                                                  with: "\"version\":\(Tresor.version + 1),").utf8)
        try #require(neuer != Data(alt.utf8), "Vorbedingung: Die Fassung steht, wo sie erwartet wird")
        return neuer
    }

    @Test("A8 (F100-12 c, F101-05 (2), RS-E9; E1865), Wächter 1: Liegt beim Start neben einer unlesbaren Planung eine Fassung davor aus einer neueren Fassung der App, meldet schon der Start die neuere Fassung — ohne Entsperren, ohne Rettung, jede Datei bleibt")
    func a8NeuereFassungDavorBeimStart() async throws {
        let f = try fall("a8-start")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        let neuer = try a8FassungDavorNeuer(f)
        try neuer.write(to: f.inAblage("planung-vorher.json"), options: [.atomic])
        try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic])
        let vorher = namen(f.ablage)
        let n = neuerStart(f)
        let offen = n.entsperrungOffen
        #expect(!offen && n.planung == nil, "der Start fragt nach keiner Passphrase und lädt nichts — \(meldungen(n))")
        #expect(n.meldungen.contains { $0.text.contains("neueren Fassung (\(Tresor.version + 1))") }, "\(meldungen(n))")
        #expect(namen(f.ablage) == vorher, "nichts kam dazu, nichts ging fort — \(namen(f.ablage))")
        let davor = try Data(contentsOf: f.inAblage("planung-vorher.json"))
        let planung = try Data(contentsOf: f.inAblage("planung.json"))
        #expect(davor == neuer && planung == Data("kaputt{".utf8), "beide Dateien liegen Byte für Byte, wie sie lagen")
    }

    @Test("A8 (F100-12 c, RS-E9; GL-19, E1865), Wächter 2: Wird die Fassung davor erst nach dem Start durch eine aus einer neueren Fassung ersetzt, rettet die App mit den beim Start gelesenen Byte — die ersetzte Datei liegt auch nach zwei Sicherungen Byte für Byte als Kopie daneben")
    func a8NeuereFassungDavorNachDemStart() async throws {
        let f = try fall("a8-spaet")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        let neuer = try a8FassungDavorNeuer(f)
        try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic])
        let n = neuerStart(f)
        let offen = n.entsperrungOffen
        try #require(offen, "Vorbedingung: Der Start fragt nach der Passphrase — \(meldungen(n))")
        // Zwischen Start und Entsperren ersetzt: Die Rettung liest die Datei nicht noch einmal.
        try neuer.write(to: f.inAblage("planung-vorher.json"), options: [.atomic])
        await n.entsperren(passphrase: Self.passphrase)
        #expect(n.planung?.titel == "Echt", "geladen ist die Fassung davor, wie sie beim Start lag — \(meldungen(n))")
        #expect(n.meldungen.contains { $0.text.contains("Die Fassung davor") && $0.text.contains("wurde geladen") },
                "die Meldung nennt die Rettung — \(meldungen(n))")
        #expect(!n.meldungen.contains { $0.text.contains("neueren Fassung") },
                "die neuere Fassung liest die Rettung nie — \(meldungen(n))")
        // GL-19: Das Sichern danach schiebt die geöffnete Planung über „planung-vorher.json“. Die ersetzte Datei ist
        // dann nicht fort: Die Rettung hat sie als Kopie bewahrt.
        for titel in ["Gerettet A", "Gerettet B"] {
            #expect(n.aendern("Titel ändern") { $0.titel = titel })
            n.jetztSichern()
        }
        let kopien = namen(f.ablage).filter { $0.hasPrefix("planung-vorher-") }
        let bewahrt = try kopien.map { try Data(contentsOf: f.inAblage($0)) }
        #expect(bewahrt == [neuer], "die ersetzte Fassung davor liegt Byte für Byte als Kopie daneben — \(namen(f.ablage))")
        #expect(bp2Kopf(f.inAblage("planung-vorher.json")) == "planung", "„planung-vorher.json“ trägt wieder diese Fassung")
    }

    // ── RS-B10 (H7): Q4 im Fall „aus“ ───────────────────────────────────────────────────────────────────────────────

    @Test("RS-B10 (H7, Q4): Bei ausgeschalteter Verschlüsselung weist „Lernende einlesen …“ mit der Aufforderung zum Einschalten ab — als Hinweis, nicht als Warnung")
    func rsB10EinlesenBeiAusgeschalteterVerschluesselung() async throws {
        let f = try fall("rs-b10-q4")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await klartextMac(f)
        let n = neuerStart(f)
        try #require(n.planung?.titel == "Klar" && n.lernende.quelle == .aus, "Vorbedingung: Klartext, die Verwaltung ist aus")
        let grund = n.lernendenEinlesenAusgeschlossen
        #expect(grund?.text == Planungsspeicher.lernendenSperrtext && grund?.art == .hinweis, "\(grund?.text ?? "nicht ausgeschlossen")")
        let vorher = Set(n.meldungen.map(\.id))
        n.lernendenEinlesen(daten: Data("{}".utf8), von: f.draussen("Lernende 2026.json"))
        let neu = n.meldungen.filter { !vorher.contains($0.id) }
        #expect(neu.map(\.text) == [Planungsspeicher.lernendenSperrtext] && neu.first?.art == .hinweis, "\(neu.map(\.text))")
    }

    // ── RS-B12 (Z-F63P-01, R1b-04): woran der Prüfstand des Übergangs Beiseitegelegtes erkennt ───────────────────────

    @Test("RS-B12 (Z-F63P-01, R1b-04): Der Prüfstand des Übergangs erkennt eine beiseitegelegte Lernendendatei an Name und Meldung des Starts — als Klartext unter ihrem Namen, beschädigt und unter fremdem Schlüssel; den Behälter der Lesezeichen erkennt er wie bisher",
          arguments: ["klartext", "beschaedigt", "fremd"])
    func rsB12PruefstandErkenntBeiseitegelegtes(_ lage: String) async throws {
        let f = try fall("rs-b12-\(lage)")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        let lernende: Data
        switch lage {
        case "klartext": lernende = Data(#"{"lernende":[]}"#.utf8)
        case "beschaedigt": lernende = Data("kaputt{".utf8)
        default:
            // Die Jahresdatei einer anderen Ablage: ein Behälter unter fremdem Schlüssel.
            try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.fremdeKopie, material: f.fremdesMaterial,
                                   titel: "Fremd", passphrase: Self.fremdePassphrase)
            lernende = try Data(contentsOf: f.fremdeAblage.appending(component: "lernende.json"))
        }
        try lernende.write(to: f.inAblage("lernende.json"), options: [.atomic])
        try Data("auch kaputt{".utf8).write(to: f.inAblage("lesezeichen.json"), options: [.atomic])
        let n = neuerStart(f)
        let offen = n.entsperrungOffen
        try #require(offen, "Vorbedingung: Der Start fragt nach der Passphrase — \(meldungen(n))")
        await n.entsperren(passphrase: Self.passphrase)
        let texte = n.meldungen.map(\.text)
        let art = ["klartext": "lernende-unerwartet-", "beschaedigt": "lernende-beschaedigt-", "fremd": "lernende-fremd-"][lage] ?? ""
        let rettung = try #require(namen(f.ablage).first { $0.hasPrefix(art) }, "\(namen(f.ablage)) — \(texte)")
        #expect(Uebergangsprobe.istRettungskopie(rettung), "\(rettung)")
        #expect(texte.contains { $0.contains(rettung) && Uebergangsprobe.meldetBeiseitegelegt($0) },
                "die Meldung zu „\(rettung)“ zählt als beiseitegelegt — \(texte)")
        let behaelter = try #require(namen(f.ablage).first { $0.hasPrefix("lesezeichen-beschaedigt-") }, "\(namen(f.ablage))")
        #expect(Uebergangsprobe.istRettungskopie(behaelter)
                && texte.contains { $0.contains(behaelter) && Uebergangsprobe.meldetBeiseitegelegt($0) },
                "ebenso der Behälter der Lesezeichen; ihn traf schon die Bedingung bis 2.9.7 — \(texte)")
        // Was nicht beiseitegelegt ist, zählt nicht.
        #expect(!Uebergangsprobe.meldetBeiseitegelegt("Die laufende Woche liegt außerhalb des geplanten Zeitraums."))
        #expect(!Uebergangsprobe.meldetBeiseitegelegt("Die Sitzpläne stammen aus einer älteren Fassung; das Original liegt als "
                                                      + "„sitzplaene-fassung1-2026-12-11-170000.json“ neben der Planung."))
        for name in Self.nebendateien + [Self.archivname, "planung.json", "planung-vorher.json"] {
            #expect(!Uebergangsprobe.istRettungskopie(name), "\(name)")
        }
    }

    // ── RS-B10 (H7): Q3 am Befehl „Neue Planung …“, dazu R1b-05 ────────────────────────────────────────────────────
    // Gemessen am 11.12.2026: Bei unlesbarem Ordner der Ablage steht die Verschlüsselung auf „aus“, und der Befehl öffnet
    // das Blatt, ohne etwas zu melden. Den Sperrhinweis nennt „Planung anlegen“, als Warnung. Der Zweig in
    // `neuePlanungOeffnen`, der `neubeginnHinweis` meldet, ist in dieser Lage nicht erreicht; als Hinweis meldet er nur
    // den Satz zur laufenden Freigabe. In den gemessenen Lagen (Ordner mit den Rechten 000, 100, 300 und 500, Klartext
    // und verschlüsselt) kam derselbe Sperrhinweis nie einmal als Hinweis und einmal als Warnung (R1b-05 trifft dort nicht
    // zu). Eine Lage „gesperrt, Entsperren offen und zugleich Blockade ohne Ausweg“ ließ sich am Lauf nicht herstellen:
    // Ist der Ordner unlesbar, steht der Stand auf „aus“ (Z-BP6-03).

    // Seit E2062 (R104-W3a-02) meldet der Befehl in dieser Lage gleich den Sperrhinweis und öffnet kein Blatt. Die Sätze
    // oben beschreiben den Stand bis dahin.
    @Test("R104-W3a-02 (E2062), RS-B10 (H7, Q3) mit R1b-05: Bei unlesbarem Ordner der Ablage meldet „Neue Planung …“ gleich den Sperrhinweis als Warnung und öffnet kein Blatt — „Planung anlegen“ weist weiter ebenso ab, angelegt wird nichts",
          arguments: [0o000, 0o300])
    func rsB10NeuePlanungBeiUnlesbaremOrdner(_ modus: Int) async throws {
        let f = try fall("rs-b10-q3-\(modus)")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: f.ablage.path)
            try? FileManager.default.removeItem(at: f.wurzel)
        }
        try await klartextMac(f)
        // Jede Datei der Ablage mit dem Abdruck ihrer Byte.
        func abdruecke() -> [String: String] {
            Dictionary(uniqueKeysWithValues: namen(f.ablage).map { ($0, abdruck(f.inAblage($0)) ?? "nicht lesbar") })
        }
        let liegt = abdruecke()
        try FileManager.default.setAttributes([.posixPermissions: modus], ofItemAtPath: f.ablage.path)
        let n = neuerStart(f)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: f.ablage.path)
        try #require(n.planung == nil && n.blockadeOffen && !n.blockadeRaeumbar, "Vorbedingung: gesperrt, ohne Ausweg")
        let vorher = Set(n.meldungen.map(\.id))
        n.neuePlanungOeffnen()
        // Seit E2062 kein Blatt: der Sperrhinweis gleich, als Warnung.
        let gleich = n.meldungen.filter { !vorher.contains($0.id) }
        #expect(n.offenerDialog == nil && n.naechsterDialog == nil,
                "kein Blatt öffnet sich, keines ist vorgemerkt — \(String(describing: n.offenerDialog))")
        #expect(gleich.map(\.text) == [n.sperrhinweis] && gleich.first?.art == .warnung, "\(gleich.map(\.text))")
        // Die Schranke in `neuePlanung` steht weiter: „Planung anlegen“ wiese ebenso ab.
        let danach = Set(n.meldungen.map(\.id))
        try neu(n, "Trotzdem")
        let neue = n.meldungen.filter { !danach.contains($0.id) }
        #expect(neue.map(\.text) == [n.sperrhinweis] && neue.first?.art == .warnung, "\(neue.map(\.text))")
        #expect(n.sperrhinweis.hasPrefix("Die Ablage ist gesperrt: Der Ordner der Ablage ließ sich nicht lesen"),
                "\(n.sperrhinweis)")
        #expect(n.planung == nil && abdruecke() == liegt,
                "nichts ist angelegt, jede Datei trägt dieselben Byte — \(namen(f.ablage))")
        // Der zweite Träger desselben Satzes (W1-01, E1784) lautet gleich.
        #expect(n.neubeginnHinweis == n.sperrhinweis, "\(n.neubeginnHinweis)")
    }

    @Test("R1b-05 (RS-B10): Bei gesperrter Ablage mit offenem Entsperren meldet „Neue Planung …“ den Satz zur laufenden Freigabe als Hinweis — der Sperrhinweis der Ablage lautet anders und kam in den gemessenen Lagen nur als Warnung")
    func r1b05HinweisNurZurLaufendenFreigabe() async throws {
        let f = try fall("r1b-05")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        let n = neuerStart(f)
        let offen = n.entsperrungOffen
        try #require(offen && n.verschluesselungsstand == .gesperrt, "Vorbedingung: gesperrt, das Entsperren steht offen")
        let vorher = Set(n.meldungen.map(\.id))
        n.neuePlanungOeffnen()
        let neue = n.meldungen.filter { !vorher.contains($0.id) }
        #expect(neue.map(\.text) == ["Die Freigabe läuft noch — erst wenn sie beendet oder abgebrochen ist, lässt sich "
                                     + "„Neue Planung …“ wählen."] && neue.first?.art == .hinweis, "\(neue.map(\.text))")
        #expect(neue.first?.text != n.sperrhinweis, "der Sperrhinweis lautet anders — \(n.sperrhinweis)")
    }

    // ── BP7 (v104) ──────────────────────────────────────────────────────

    @Test("F100-05 (A7, E1864): Bringt die übernommene Datei eine Wicklung „dieser Mac“ mit, verwirft die App sie vor dem Einschalten — nach der Übernahme trägt kein Behälter der Ablage sie, und keine Meldung spricht von einer entfernten Wicklung dieses Macs")
    func f10005MitgebrachteWicklungDiesesMacs() async throws {
        let f = try fall("f100-05")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.ablage, f.merker, kopie: f.kopie, material: f.material)
        // Die Datei aus der Ablage eines anderen Macs: derselbe Inhalt, im Kopf zusätzlich eine Wicklung „dieser Mac“
        // (gestellt, ohne Enklave angelegt).
        let a = neuerStart(f)
        let offen = a.entsperrungOffen
        try #require(offen, "Vorbedingung: Der Start fragt nach der Passphrase")
        await a.entsperren(passphrase: Self.passphrase)
        await a.sicherung.entprelltJetzt()
        let tresor = try #require(a.tresor, "Vorbedingung: entsperrt")
        let klar = try tresor.oeffnen(try Data(contentsOf: f.inAblage("planung.json")))
        tresor.wicklungUebernehmen(Wicklung(art: Wicklung.enklave, felder: ["geraet": .text("gestellt")]))
        let mitgebracht = f.draussen("vom-anderen-mac.json")
        try tresor.versiegeln(klar, inhalt: .planung, ziel: .ablage).write(to: mitgebracht, options: [.atomic])
        let kopfDatei = try Tresor.kopfLesen(try Data(contentsOf: mitgebracht))
        try #require(kopfDatei.wicklungen.contains { $0.art == Wicklung.enklave }, "Vorbedingung: Die Datei trägt die Wicklung")
        // Dieser Mac ohne Planung, zweiter Start.
        try Data("kaputt{".utf8).write(to: f.inAblage("planung.json"), options: [.atomic])
        try FileManager.default.moveItem(at: f.inAblage("planung-vorher.json"), to: f.draussen("planung-vorher.json"))
        _ = neuerStart(f)
        let n = neuerStart(f)
        try #require(n.planung == nil && !n.sicherung.startsperre, "Vorbedingung: ohne Planung, ohne Startsperre")
        let gemeldet = try await uebernehmen(n, mitgebracht, passphrase: Self.passphrase, sichern: false)
        #expect(n.planung != nil && n.verschluesselungsstand == .an, "die Übernahme ist gelungen — \(gemeldet)")
        #expect(!gemeldet.contains { $0.contains("Wicklung dieses Macs") }, "\(gemeldet)")
        #expect(n.tresor?.hat(Wicklung.enklave) == false, "die Sitzung trägt die mitgebrachte Wicklung nicht")
        let kopf = try Tresor.kopfLesen(try Data(contentsOf: f.inAblage("planung.json")))
        #expect(!kopf.wicklungen.contains { $0.art == Wicklung.enklave }, "die Ablage trägt sie nicht")
        // Auch kein anderer Behälter im Ordner der Ablage trägt sie (Z-BP7-07).
        var behaelter = 0
        for name in namen(f.ablage) {
            guard let daten = try? Data(contentsOf: f.inAblage(name)), let k = try? Tresor.kopfLesen(daten) else { continue }
            behaelter += 1
            #expect(!k.wicklungen.contains { $0.art == Wicklung.enklave }, Comment(rawValue: name))
        }
        #expect(behaelter >= 1, "Behälter gelesen: \(behaelter) — \(namen(f.ablage))")
        // Die Datei selbst bleibt, wie sie kam.
        let danach = try Tresor.kopfLesen(try Data(contentsOf: mitgebracht))
        #expect(danach.wicklungen.contains { $0.art == Wicklung.enklave }, "die geöffnete Datei bleibt unverändert")
    }

    @Test("RS-D1 Teil 3 (E1888, E1901): Weist die App die Übernahme einer fremden Planung ab, bleibt keine Kopie „sitzplaene-fremd-…“ zurück, solange das Original Byte für Byte liegt — nach der danach gelungenen Übernahme liegt genau eine")
    func rsD1KopieNachAbweisungVerworfen() async throws {
        let f = try fall("rs-d1-teil3")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.fremdeKopie, material: f.fremdesMaterial,
                               titel: "Fremd", passphrase: Self.fremdePassphrase)
        let (n, _) = try await gestartet(.zweiterStart, f)
        // Die Abweisung kommt nach dem Schritt der Sitzpläne: Der Behälter der Lesezeichen lässt sich nicht lesen.
        let lesezeichen = f.inAblage("lesezeichen.json").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: lesezeichen)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: lesezeichen) }
        let sitzplaene = try #require(abdruck(f.inAblage("sitzplaene.json")))
        let namenVorher = namen(f.ablage)
        let zeuge = kopienBeobachten(n, in: f.ablage)
        let gemeldet = try await uebernehmen(n, f.fremdeKopie, passphrase: Self.fremdePassphrase)
        try #require(n.planung == nil && n.verschluesselungsstand == .aus, "Vorbedingung: abgewiesen — \(gemeldet)")
        #expect(gemeldet.contains { $0.contains("wurde nicht geöffnet, weil sich die Verschlüsselung nicht einschalten ließ") },
                "\(gemeldet)")
        #expect(abdruck(f.inAblage("sitzplaene.json")) == sitzplaene, "das Original liegt Byte für Byte")
        #expect(namen(f.ablage) == namenVorher, "keine Kopie blieb zurück — \(namen(f.ablage))")
        // Sie war aber entstanden (R104-W3a-03): Sonst prüfte die Zeile darüber nur, dass die App früher abweist.
        #expect(zeuge.gesehen.contains { $0.hasPrefix("sitzplaene-fremd-") }, "die Kopie lag zwischendurch — \(zeuge.gesehen)")
        // Keine Meldung nennt eine Kopie, die es nicht mehr gibt (Z-BP7-06).
        #expect(!gemeldet.contains { $0.contains("sitzplaene-fremd-") }, "\(gemeldet)")
        // Der zweite Versuch gelingt: Jetzt entfernt der Übergang das Original, und genau eine Kopie bewahrt es.
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: lesezeichen)
        let zweite = try await uebernehmen(n, f.fremdeKopie, passphrase: Self.fremdePassphrase)
        #expect(n.planung != nil && n.verschluesselungsstand == .an, "\(zweite)")
        let kopien = namen(f.ablage).filter { $0.hasPrefix("sitzplaene-fremd-") }
        #expect(kopien.count == 1 && kopien.first.flatMap { abdruck(f.inAblage($0)) } == sitzplaene, "\(namen(f.ablage))")
    }

    @Test("V-BP7-1 (E1995): Scheitert die Übernahme einer fremden Planung erst nach dem Schritt der Lesezeichen, bleibt keine Kopie „lesezeichen-fremd-…“ zurück, solange der Behälter Byte für Byte liegt — nach der danach gelungenen Übernahme liegt genau eine, und keine Meldung nennt eine zweite")
    func vBP71LesezeichenKopieNachAbweisungVerworfen() async throws {
        let f = try fall("v-bp7-1")
        defer { try? FileManager.default.removeItem(at: f.wurzel) }
        try await eingerichtet(f.fremdeAblage, Merkerattrappe(), kopie: f.fremdeKopie, material: f.fremdesMaterial,
                               titel: "Fremd", passphrase: Self.fremdePassphrase)
        let (n, _) = try await gestartet(.zweiterStart, f)
        // Die Abweisung kommt nach dem Schritt der Lesezeichen: Unter dem Namen des neuen Stands liegt ein Hindernis.
        let hindernis = f.inAblage("planung.json.uebergang")
        try FileManager.default.createDirectory(at: hindernis, withIntermediateDirectories: false)
        try Data("x".utf8).write(to: hindernis.appending(component: "voll"))
        let lesezeichen = try #require(abdruck(f.inAblage("lesezeichen.json")))
        let namenVorher = namen(f.ablage)
        let zeuge = kopienBeobachten(n, in: f.ablage)
        let gemeldet = try await uebernehmen(n, f.fremdeKopie, passphrase: Self.fremdePassphrase)
        try #require(n.planung == nil && n.verschluesselungsstand == .aus, "Vorbedingung: abgewiesen — \(gemeldet)")
        #expect(gemeldet.contains { $0.contains("Der neue Stand ließ sich nicht anlegen") }, "\(gemeldet)")
        #expect(abdruck(f.inAblage("lesezeichen.json")) == lesezeichen, "der Behälter liegt Byte für Byte")
        #expect(namen(f.ablage) == namenVorher, "keine Kopie blieb zurück — \(namen(f.ablage))")
        // Sie war aber entstanden (R104-W3a-03).
        #expect(zeuge.gesehen.contains { $0.hasPrefix("lesezeichen-fremd-") }, "die Kopie lag zwischendurch — \(zeuge.gesehen)")
        #expect(!gemeldet.contains { $0.contains("lesezeichen-fremd-") }, "\(gemeldet)")
        // Der zweite Versuch gelingt: Jetzt ersetzt die Generation den Behälter, und genau eine Kopie bewahrt ihn.
        try FileManager.default.removeItem(at: hindernis)
        let zweite = try await uebernehmen(n, f.fremdeKopie, passphrase: Self.fremdePassphrase)
        #expect(n.planung != nil && n.verschluesselungsstand == .an, "\(zweite)")
        let kopien = namen(f.ablage).filter { $0.hasPrefix("lesezeichen-fremd-") }
        #expect(kopien.count == 1 && kopien.first.flatMap { abdruck(f.inAblage($0)) } == lesezeichen, "\(namen(f.ablage))")
        // Bis BP7 nannte die Meldung des Einschaltens hier die liegen gebliebene erste Kopie (Messung vom 11.12.2026).
        #expect(!zweite.contains { $0.contains("Neben der Ablage lieg") }, "\(zweite)")
    }
}
