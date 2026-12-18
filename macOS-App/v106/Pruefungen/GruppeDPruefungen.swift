// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// Gruppe D der externen Review vom 25.11.2026, soweit in lesbaren Dateien (v100 = 2.9.4, E1377, E1378).
// F-23.1: `Ablage.entsiegelt` gab Klartext zurück, sobald er kein Behälter war — auch bei gesetztem Tresor. Gemessen in
// BL1: Kein Weg der App braucht das; die Generation versiegelt Vorgängerfassung und Nebendateien beim Einschalten neu.

@Suite("Gruppe D: Härtungen in lesbaren Dateien (v100)")
struct GruppeDPruefungen {

    private static func ablage() throws -> Ablage {
        let ordner = URL.temporaryDirectory.appending(component: "gruppe-d-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return Ablage(ordner: ordner)
    }

    @Test("F-23.1: Klartext an der Stelle eines Behälters wird bei gesetztem Tresor abgewiesen; ohne Tresor geht er durch")
    func klartextBeiGesetztemTresor() throws {
        let ablage = try Self.ablage()
        defer { try? FileManager.default.removeItem(at: ablage.ordner) }
        let klartext = Data(#"{"typ":"unterrichtsplanung"}"#.utf8)
        let tresor = Tresor.neu()
        #expect("bei gesetztem Tresor kein Klartext — als beschädigt, nicht als „erst entsperren“") {
            try ablage.entsiegelt(klartext, tresor: tresor)
        } throws: { ($0 as? Tresorfehler)?.art == .beschaedigt }
        #expect(try ablage.entsiegelt(klartext, tresor: nil) == klartext, "ohne Tresor wie bisher")
        let behaelter = try tresor.versiegeln(klartext, inhalt: .planung, ziel: .ablage)
        #expect(try ablage.entsiegelt(behaelter, tresor: tresor) == klartext, "ein Behälter öffnet wie bisher")
    }

    @Test("F-23.1, B1: Die Meldung nennt eine unverschlüsselte Fassung davor in einer verschlüsselten Ablage — nur dann")
    func vorigeKlartextSatz() throws {
        let klartext = Data(#"{"typ":"unterrichtsplanung"}"#.utf8)
        let behaelter = try Tresor.neu().versiegeln(klartext, inhalt: .planung, ziel: .ablage)
        #expect(Planungsspeicher.vorigeKlartextSatz(klartext, tresorGesetzt: true)
                == " Die Fassung davor liegt unverschlüsselt in der verschlüsselten Ablage und wurde darum nicht geladen; "
                + "sie bleibt erhalten.")
        #expect(Planungsspeicher.vorigeKlartextSatz(klartext, tresorGesetzt: false).isEmpty, "ohne Tresor rettet die App wie bisher")
        #expect(Planungsspeicher.vorigeKlartextSatz(behaelter, tresorGesetzt: true).isEmpty, "ein Behälter ist kein Klartext")
        #expect(Planungsspeicher.vorigeKlartextSatz(nil, tresorGesetzt: true).isEmpty, "ohne Fassung davor nichts")
    }

    @Test("BL4b: Scheitert das Beiseitelegen eines unlesbaren oder übergroßen Stands, sperrt die App und sagt nicht „beiseitegelegt“",
          arguments: [false, true])
    @MainActor
    func beiseitelegenGescheitert(uebergross: Bool) throws {
        let ablage = try Self.ablage()
        let verwaltung = FileManager.default
        defer {
            try? verwaltung.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ablage.ordner.path)
            try? verwaltung.removeItem(at: ablage.ordner)
        }
        try Data("kaputt".utf8).write(to: ablage.datei)
        if uebergross {
            let griff = try FileHandle(forWritingTo: ablage.datei)
            try griff.truncate(atOffset: UInt64(Sicherungsdienst.lesedecke + 1))  // dünn: gemessen, nicht geschrieben
            try griff.close()
        }
        // Ein schreibgeschützter Ordner: Lesen geht, Umbenennen scheitert.
        try verwaltung.setAttributes([.posixPermissions: 0o555], ofItemAtPath: ablage.ordner.path)
        let s = Planungsspeicher(ablage: ablage)
        s.starten()
        let meldung = try #require(s.meldungen.last?.text)
        #expect(!meldung.contains("beiseitegelegt"), Comment(rawValue: meldung))
        let mib = Sicherungsdienst.lesedecke / 1_048_576
        // Der Grund ohne seinen Schlusspunkt (BL4b-5); die Größe aufgerundet, sonst stünde dieselbe Zahl zweimal da (BL4b-1).
        let grund = uebergross ? "\(mib + 1) MB, größer als die Decke der eigenen Ablage von \(mib) MB"
                               : "Die Datei ist kein lesbares JSON"
        // Ein kurzer Grund in Klammern, ein Satz nach dem Doppelpunkt (R14, H1, E1727).
        let gerahmt = uebergross ? " (\(grund))" : ": \(grund)"
        #expect(meldung.hasPrefix("Die Autosicherung ließ sich nicht lesen\(gerahmt). Die App überschreibt nichts"),
                Comment(rawValue: meldung))
        #expect(s.sicherung.gesperrt && s.sicherung.startsperre, "gesperrt, bis der Stand beiseiteliegt (BL4b-2)")
        #expect(s.planung == nil)
        #expect(verwaltung.fileExists(atPath: ablage.datei.path), "der Stand liegt noch")
    }

    @Test("BL4b-3: Scheitert das Beiseitelegen, rettet die App die Fassung davor — und schreibt nichts, solange der Stand im Weg liegt")
    @MainActor
    func beiseitelegenGescheitertMitFassungDavor() throws {
        let ablage = try Self.ablage()
        let verwaltung = FileManager.default
        defer {
            try? verwaltung.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ablage.ordner.path)
            try? verwaltung.removeItem(at: ablage.ordner)
        }
        let kaputt = Data("kaputt".utf8)
        let davor = try Planungsdatei.schreiben(Planung.leer(
            titel: "Davor", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
            klassen: Standardkurse.aufbauen([("G6a", "Informatik")]), fachfarben: [:]))
        try kaputt.write(to: ablage.datei)
        try davor.write(to: ablage.vorherigeFassung)
        try verwaltung.setAttributes([.posixPermissions: 0o555], ofItemAtPath: ablage.ordner.path)
        let s = Planungsspeicher(ablage: ablage)
        s.starten()
        #expect(s.planung?.titel == "Davor", "die Fassung davor ist geladen")
        #expect(s.sicherung.gesperrt && s.sicherung.startsperre, "gesperrt, bis der Stand beiseiteliegt (BL4bN-3)")
        let meldung = try #require(s.meldungen.first { $0.text.hasPrefix("Die Autosicherung ließ sich nicht lesen") }?.text)
        #expect(meldung.contains("Bis der unlesbare Stand beiseiteliegt, wird nichts geschrieben.")
                && !meldung.contains("beiseitegelegt"), Comment(rawValue: meldung))
        // Auch hier der Grund ohne seinen Schlusspunkt (BL4bN-4).
        #expect(meldung.hasPrefix("Die Autosicherung ließ sich nicht lesen: Die Datei ist kein lesbares JSON. Die Fassung davor ("),
                Comment(rawValue: meldung))
        s.jetztSichern()
        // Im schreibgeschützten Ordner scheiterte jedes Schreiben ohnehin — die Sperre zeigt sich daran, dass keines
        // versucht wird (BL4bN-3).
        #expect(s.sicherung.stoerung == nil, "kein Schreibversuch")
        #expect(try Data(contentsOf: ablage.datei) == kaputt)
        #expect(try Data(contentsOf: ablage.vorherigeFassung) == davor)
    }

    @Test("BL4bN-2: Steht eine Größe neben ihrer Grenze, ist sie aufgerundet — knapp darüber nie dieselbe Zahl zweimal")
    @MainActor
    func megabyteAufgerundet() {
        let mib = 1_048_576
        #expect(Ablage.megabyteAufgerundet(32 * mib) == 32)
        #expect(Ablage.megabyteAufgerundet(32 * mib + 1) == 33)
        let grenze = Sicherungsdienst.schreibgrenze / mib
        #expect(Sicherungsdienst.Stoerung.zuGross(Sicherungsdienst.schreibgrenze + 1).kurz
                == "die Planung ist mit \(grenze + 1) MB über der Schreibgrenze von \(grenze) MB")
        // Alle Sätze mit Größe neben Grenzzahl (F233-6).
        #expect(Sicherungsdienst.Stoerung.zuGross(Sicherungsdienst.schreibgrenze + 1).text
                .hasPrefix("Die Planung ist mit \(grenze + 1) MB über der Schreibgrenze (\(grenze) MB"))
        #expect(Ablage.Schreibfehler(groesse: Sicherungsdienst.schreibgrenze + 1, grenze: Sicherungsdienst.schreibgrenze)
                .errorDescription?.hasPrefix("Die Planung ist mit \(grenze + 1) MB größer als die Lesegrenze (\(grenze) MB)") == true)
        #expect(Planungsspeicher.lesegrenzeHinweis(groesse: Planungsdatei.hoechstgroesse + 1)?
                .hasPrefix("Die Datei ist mit \(grenze + 1) MB größer als die Lesegrenze von App und Web App (\(grenze) MB)") == true)
    }

    @Test("BL4bN-6: Eine Datei ohne Leserecht — die Klammer im Grund schließt")
    func ohneLeserecht() throws {
        let ablage = try Self.ablage()
        let verwaltung = FileManager.default
        defer {
            try? verwaltung.setAttributes([.posixPermissions: 0o644], ofItemAtPath: ablage.datei.path)
            try? verwaltung.removeItem(at: ablage.ordner)
        }
        try Data("x".utf8).write(to: ablage.datei)
        try verwaltung.setAttributes([.posixPermissions: 0o000], ofItemAtPath: ablage.datei.path)
        guard case .unlesbar(let fehler) = Ablage.gebundenLesen(ablage.datei, hoechstens: 1_000) else {
            Issue.record("ohne Leserecht gelesen")
            return
        }
        let text = fehler.localizedDescription
        #expect(text.filter { $0 == "(" }.count == text.filter { $0 == ")" }.count, Comment(rawValue: text))
    }

    @Test("B2: Scheitert die Rettung über die Fassung davor, bleibt sie gestempelt erhalten, bevor eine neue Planung sie fortschöbe")
    @MainActor
    func gescheiterteRettungStempelt() throws {
        let ablage = try Self.ablage()
        defer { try? FileManager.default.removeItem(at: ablage.ordner) }
        try Data("kaputt".utf8).write(to: ablage.datei)
        try Data("auch kaputt".utf8).write(to: ablage.vorherigeFassung)
        let s = Planungsspeicher(ablage: ablage)
        s.starten()
        #expect(s.planung == nil, "keine Rettung möglich")
        let gestempelt = try FileManager.default.contentsOfDirectory(atPath: ablage.ordner.path)
            .filter { $0.hasPrefix("planung-vorher-") && $0.hasSuffix(".json") }
        #expect(gestempelt.count == 1, "\(gestempelt)")
        // BL2N-2: Ohne Tresor nennt die Meldung keine unverschlüsselte Fassung davor — eine vertauschte Bedingung fiele hier auf.
        let meldung = try #require(s.meldungen.last?.text)
        #expect(meldung.hasSuffix("als Rettungskopie beiseitegelegt."), Comment(rawValue: meldung))
    }
}
