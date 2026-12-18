// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

// RS-F9 (Z-BL3b-05, W7, E1887). Gemessen in 2.9.4 (28.11.2026): „Abbrechen“ im Blatt „Entsperren“ beendet die laufende
// Ableitung nicht. Kam währenddessen eine zweite verschlüsselte Datei, nahm die App sie an, und der erste Klick auf
// „Entsperren“ in ihrem Blatt blieb ohne Wirkung und ohne Meldung. Seit 2.9.8 weist die Schranke beim Öffnen die Datei
// so lange ab, mit Grund. Die Prüfung stellt die laufende Ableitung am Merker des Speichers nach: Eine echte endet im
// Prüfstand nach Bruchteilen einer Sekunde, und ihr Ende hat keine Schranke.

@Suite("RS-F9: Eine Datei, die ankommt, während die App noch eine Passphrase oder einen Wiederherstellungsschlüssel prüft, wird mit Grund abgewiesen")
@MainActor
struct DateiWaehrendAbleitungPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "rs-f9-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func fremdeVersiegelt(_ titel: String, passphrase: String, von s: Planungsspeicher, nach ziel: URL) throws -> URL {
        let fremder = Tresor.neu()
        try fremder.passphraseSetzen(passphrase, runden: Tresor.rundenMindestens)
        var p = try #require(s.planung)
        p.titel = titel
        p.erstellt = "2027-07-01T10:00:00.000Z"
        try fremder.versiegeln(try Planungsdatei.schreiben(p), inhalt: .planung, ziel: .export).write(to: ziel)
        return ziel
    }

    @Test("Z-BP3A-04, RS-F9: Ist die Ablage noch gesperrt, bekommt eine Datei den Satz dazu, auch während die Ableitung läuft — der Satz W7 steht erst hinter den Schranken der gesperrten Ablage")
    func zBP3A04GesperrteAblageVorDerAbleitung() async throws {
        let ablage = try ordner("ablage-gesperrt")
        let quelle = try ordner("quelle-gesperrt")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = Planung.leer(titel: "Eigene Planung", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                                 basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        s.jetztSichern()
        _ = try #require(await s.verschluesselungVorbereitenAsynchron(passphrase: "Ein Satz, den man behält"))
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)
        let c = try fremdeVersiegelt("Planung C", passphrase: "Passphrase C 2026", von: s,
                                     nach: quelle.appending(component: "planung-c.json"))
        let n = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        n.takt = uhr
        defer { uhr.abraeumen() }
        n.starten()
        try #require(n.entsperrungOffen && n.offenerDialog == .entsperren, "Vorbedingung: Die Ablage wartet auf das Entsperren")
        n.rueckfrageSichtbar = { [weak n] in n?.rueckfrage != nil }
        // Die Ableitung der Ablage läuft — nachgestellt am Merker.
        n.entsperrungLaeuft = true
        let davor = Set(n.meldungen.map(\.id))
        n.importieren(von: c)
        n.entsperrungLaeuft = false
        n.entsperrungAbbrechen()
        let erwartet = "„planung-c.json“ wurde nicht geöffnet, weil die Planung noch nicht entsperrt war. Bitte die Datei erneut öffnen."
        let gesehen = await uhr.vorruecken(bis: { n.meldungen.contains { !davor.contains($0.id) } }, hoechstens: .seconds(1))
        let neu = n.meldungen.filter { !davor.contains($0.id) }.map(\.text)
        #expect(gesehen && neu == [erwartet], "der Satz der gesperrten Ablage, nicht W7 — \(neu)")
    }

    @Test("RS-F9: Läuft noch die Ableitung einer verlassenen Datei, nimmt die App eine zweite Datei nicht an und nennt den Grund mit Passphrase und Wiederherstellungsschlüssel (W7, E1930, Z-BP3A-05) — danach geht dieselbe Datei auf (Z-BL3b-05, E1887)")
    func rsF9ZweiteDateiWaehrendDerAbleitung() async throws {
        let ablage = try ordner("ablage")
        let quelle = try ordner("quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = Planung.leer(titel: "Eigene Planung", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                                 basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        s.jetztSichern()
        _ = try #require(await s.verschluesselungVorbereitenAsynchron(passphrase: "Ein Satz, den man behält"))
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.rueckfrageSichtbar = { [weak s] in s?.rueckfrage != nil }
        let c = try fremdeVersiegelt("Planung C", passphrase: "Passphrase C 2026", von: s,
                                     nach: quelle.appending(component: "planung-c.json"))
        try #require(!s.entsperrungOffen && s.offenerDialog == nil && s.planung?.titel == "Eigene Planung",
                     "Vorbedingung: Die Ablage ist offen, nichts wartet")

        // Die Ableitung einer abgebrochenen Datei läuft noch — nachgestellt am Merker.
        s.entsperrungLaeuft = true
        let bekannt = Set(s.meldungen.map(\.id))
        s.importieren(von: c)
        let gemeldet = s.meldungen.filter { !bekannt.contains($0.id) }
        #expect(!s.entsperrungOffen && s.offenerDialog == nil && s.dateiEntsperrung == nil, "die Datei ist nicht angenommen")
        // W7 nach E1930 (Z-BP3A-05): Der Satz nennt Passphrase und Wiederherstellungsschlüssel, im ganzen Wortlaut.
        #expect(gemeldet.map(\.text) == ["„planung-c.json“ wurde nicht geöffnet, weil die App gerade noch die Passphrase oder "
                                         + "den Wiederherstellungsschlüssel prüft. Bitte die Datei erneut öffnen."]
                && gemeldet.first?.art == .warnung,
                "\(gemeldet.map(\.text))")
        #expect(s.planung?.titel == "Eigene Planung", "die Sitzung bleibt, wie sie war")

        // Die Ableitung ist zu Ende: Dieselbe Datei wird angenommen, ihr Blatt erscheint.
        s.entsperrungLaeuft = false
        s.importieren(von: c)
        #expect(s.entsperrungOffen && s.dateiEntsperrung?.ziel.datei?.lastPathComponent == "planung-c.json",
                "danach geht sie auf — \(s.meldungen.map(\.text))")
    }

    @Test("R104-W1c-02 (E2065): Auch „Lernende einlesen …“ nimmt einen Export unter fremdem Schlüssel nicht an, solange die Ableitung einer verlassenen Datei läuft, und nennt denselben Grund — danach geht das Blatt zum Entsperren auf")
    func r104W1c02LernendeEinlesenWaehrendDerAbleitung() async throws {
        let ablage = try ordner("ablage-lernende")
        let quelle = try ordner("quelle-lernende")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        s.planung = Planung.leer(titel: "Eigene Planung", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                                 basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        s.jetztSichern()
        _ = try #require(await s.verschluesselungVorbereitenAsynchron(passphrase: "Ein Satz, den man behält"))
        #expect(s.verschluesselungEinschalten().offenes.isEmpty)
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.rueckfrageSichtbar = { [weak s] in s?.rueckfrage != nil }
        // Ein Export der Lernendenverwaltung unter einem anderen Schlüssel.
        let fremder = Tresor.neu()
        try fremder.passphraseSetzen("Passphrase L 2026", runden: Tresor.rundenMindestens)
        let url = quelle.appending(component: "lernende-fremd.json")
        let export = try fremder.versiegeln(Data(#"{"lernende":[]}"#.utf8), inhalt: .lernende, ziel: .export)
        try export.write(to: url)
        let ausgeschlossen = s.lernendenEinlesenAusgeschlossen
        try #require(ausgeschlossen == nil && !s.entsperrungOffen && s.offenerDialog == nil,
                     "Vorbedingung: Das Einlesen kann gehen, nichts wartet — \(ausgeschlossen?.text ?? "–")")

        // Die Ableitung einer abgebrochenen Datei läuft noch — nachgestellt am Merker.
        s.entsperrungLaeuft = true
        let bekannt = Set(s.meldungen.map(\.id))
        let toene = s.systemtoene
        s.lernendenEinlesen(daten: export, von: url)
        let gemeldet = s.meldungen.filter { !bekannt.contains($0.id) }
        #expect(!s.entsperrungOffen && s.offenerDialog == nil && s.dateiEntsperrung == nil, "der Export ist nicht angenommen")
        #expect(s.systemtoene == toene + 1, "mit Ton (Z-N2-05) — \(s.systemtoene - toene)")
        #expect(gemeldet.map(\.text) == ["„lernende-fremd.json“ wurde nicht geöffnet, weil die App gerade noch die Passphrase "
                                         + "oder den Wiederherstellungsschlüssel prüft. Bitte die Datei erneut öffnen."]
                && gemeldet.first?.art == .warnung,
                "\(gemeldet.map(\.text))")

        // Die Ableitung ist zu Ende: Derselbe Export wird angenommen, das Blatt zum Entsperren erscheint.
        s.entsperrungLaeuft = false
        s.lernendenEinlesen(daten: export, von: url)
        #expect(s.entsperrungOffen && s.dateiEntsperrung?.ziel.datei?.lastPathComponent == "lernende-fremd.json",
                "danach geht das Blatt auf — \(s.meldungen.map(\.text))")
    }
}
