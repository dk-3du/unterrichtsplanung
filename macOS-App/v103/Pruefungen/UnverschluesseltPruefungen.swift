// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// E1404, E1406 (Z-BL8b-09): Seit E1399 bleibt Klartext neben einer verschlüsselten Ablage liegen — etwa die Rettungskopie
// nach der Warnung F-23.3 oder eine fremde Datei unter einem Registernamen. Die App nannte ihn nur einmal, in der Meldung.
// Jetzt nennt ihn die Übersicht der Verschlüsselung, solange er liegt: die Dateien, die die App beim Namen führt, soweit
// der Leser sie als Klartext deutet. Nichts wird versiegelt, verschoben oder gelöscht.

@Suite("E1404: Unverschlüsselte Dateien in der verschlüsselten Ablage — genannt, solange sie liegen")
@MainActor
struct UnverschluesseltPruefungen {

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

    private let passphrase = "Genannt, nicht versiegelt"

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "unverschluesselt-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func speicher(_ o: URL, _ merker: Merkerattrappe) -> Planungsspeicher {
        Planungsspeicher(ablage: Ablage(ordner: o, merker: merker))
    }

    private func klartext(_ titel: String) throws -> Data {
        try Planungsdatei.schreiben(Planung.leer(titel: titel, start: try #require(Tag(iso: "2026-08-10")), wochen: 6,
                                                 basis: "", klassen: Standardkurse.aufbauen([("X1", "Mathe")]),
                                                 fachfarben: [:]))
    }

    /// „Echt“ angelegt, auf Wunsch verschlüsselt, gesichert.
    private func eingerichtet(_ o: URL, _ merker: Merkerattrappe, verschluesselt: Bool) throws -> Planungsspeicher {
        let s = speicher(o, merker)
        s.starten()
        s.neuePlanung(titel: "Echt", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G7b", "Informatik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [])
        s.jetztSichern()
        if verschluesselt {
            _ = try s.pruefverschluesselung(passphrase)
            s.jetztSichern()
        }
        return s
    }

    /// Neustart, entsperrt, wenn versiegelt.
    private func neustart(_ o: URL, _ merker: Merkerattrappe) async -> Planungsspeicher {
        let n = speicher(o, merker)
        n.starten()
        if n.verschluesselungsstand == .gesperrt { await n.entsperren(passphrase: passphrase) }
        return n
    }

    /// Name → Inhalt jeder Datei unmittelbar in `o`.
    private func abdruck(_ o: URL) throws -> [String: Data] {
        var ergebnis: [String: Data] = [:]
        for name in try FileManager.default.contentsOfDirectory(atPath: o.path) {
            let url = o.appending(component: name)
            var verzeichnis: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &verzeichnis), !verzeichnis.boolValue else {
                continue
            }
            ergebnis[name] = try Data(contentsOf: url)
        }
        return ergebnis
    }

    @Test("Die Rettungskopie nach der Warnung F-23.3 wird genannt, solange sie liegt — gelöscht, nicht mehr")
    func rettungskopieGenannt() async throws {
        let o = try ordner("rettung")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(n.klartextAlarm && n.verschluesselungsstand == .an, "\(n.meldungen.map(\.text))")
        let kopie = try #require(try FileManager.default.contentsOfDirectory(atPath: o.path)
            .first { $0.hasPrefix("planung-beschaedigt-") })
        let vorher = try abdruck(o)
        #expect(await n.unverschluesselteDateienErmitteln() == [kopie])
        #expect(try abdruck(o) == vorher, "nur gelesen — nichts versiegelt, verschoben oder gelöscht")
        try FileManager.default.removeItem(at: o.appending(component: kopie))
        #expect(await n.unverschluesselteDateienErmitteln().isEmpty)
    }

    @Test("Klartext unter einem Registernamen neben der verschlüsselten Ablage (der Fall aus E1399) wird genannt, auch nach dem Neustart")
    func registernameGenannt() async throws {
        let o = try ordner("register")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker, verschluesselt: true)
        try klartext("Fremd").write(to: o.appending(component: "planung-vorher-fremd.json"))
        try Data("{\"fremd\":true}".utf8).write(to: o.appending(component: "lernende-fremd.json"))
        let n = await neustart(o, merker)
        #expect(n.verschluesselungsstand == .an)
        #expect(await n.unverschluesselteDateienErmitteln() == ["lernende-fremd.json", "planung-vorher-fremd.json"])
    }

    @Test("Alles versiegelt — auch ein Behälter unter fremdem Schlüssel: nichts genannt")
    func allesBehaelter() async throws {
        let o = try ordner("behaelter")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try Tresor.neu().versiegeln(Data("{}".utf8), inhalt: .rohdaten, ziel: .ablage)
            .write(to: o.appending(component: "lernende-fremd.json"))
        #expect(await s.unverschluesselteDateienErmitteln().isEmpty)
        let n = await neustart(o, merker)
        #expect(await n.unverschluesselteDateienErmitteln().isEmpty)
    }

    @Test("Ohne Verschlüsselung keine Zeile — dort ist alles Klartext")
    func ohneVerschluesselung() async throws {
        let o = try ordner("aus")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: false)
        try klartext("Alt").write(to: o.appending(component: "planung-beschaedigt-alt.json"))
        #expect(s.verschluesselungsstand == .aus)
        #expect(s.sicherung.ablage.unverschluesselteDateien().contains("planung-beschaedigt-alt.json"),
                "die Ablage selbst sähe es")
        #expect(await s.unverschluesselteDateienErmitteln().isEmpty, "die Übersicht nennt nichts")
    }

    @Test("Leere Datei, fremder Name, Unterordner: nicht genannt (E1406)")
    func leerFremdUnterordner() async throws {
        let o = try ordner("leer")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try Data().write(to: o.appending(component: "planung-beschaedigt-leer.json"))
        try klartext("Notiz").write(to: o.appending(component: "notiz.json"))
        let unter = o.appending(component: "versiegelt-alt", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: unter, withIntermediateDirectories: false)
        try klartext("Alt").write(to: unter.appending(component: "planung.json"))
        #expect(await s.unverschluesselteDateienErmitteln().isEmpty)
    }

    @Test("Z-BL8c-06: nach Namen geordnet, die Fassung davor genau einmal (fester Name und Register), ein Ordner unter einem Registernamen nicht")
    func reihenfolgeEinmalOrdner() async throws {
        let o = try ordner("folge")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        // Ein fester Name, ein Registername davor im Alphabet, und die Fassung davor, die beides ist.
        try klartext("Sitz").write(to: o.appending(component: "sitzplaene.json"))
        try Data("{\"alt\":true}".utf8).write(to: o.appending(component: "archiv-x.json"))
        try klartext("Vorher").write(to: s.sicherung.ablage.vorherigeFassung, options: [.atomic])
        // Lässt sich nicht als Datei einsehen — es steht nicht fest, dass es Klartext ist.
        try FileManager.default.createDirectory(at: o.appending(component: "planung-beschaedigt-ordner.json"),
                                                withIntermediateDirectories: false)
        // Ein Behälter, den der Leser abweist (unbekanntes Verfahren): nicht Klartext, mit Inhalt — G795 blieb ohne ihn
        // grün, weil der Ordner schon an der Größe scheitert.
        var kaputt = try #require(JSONSerialization.jsonObject(
            with: Tresor.neu().versiegeln(Data("{}".utf8), inhalt: .rohdaten, ziel: .ablage)) as? [String: Any])
        kaputt["verfahren"] = "unbekannt"
        try JSONSerialization.data(withJSONObject: kaputt).write(to: o.appending(component: "lernende-kaputt.json"))
        #expect(await s.unverschluesselteDateienErmitteln() == ["archiv-x.json", "planung-vorher.json", "sitzplaene.json"])
    }

    @Test("E1549: Auch was der Leser nicht deuten kann, wird genannt, wenn es kein Behälter ist — etwa eine beschädigte Rettungskopie; bekannte Grenze: auch ein abgeschnittener Behälter")
    func beschaedigtesGenannt() async throws {
        let o = try ordner("beschaedigt")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        // Kein JSON; eine abgeschnittene Planung im Klartext; ein Behälter, dem die zweite Hälfte fehlt.
        try Data("kaputt{".utf8).write(to: o.appending(component: "planung-beschaedigt-unsinn.json"))
        let planung = try klartext("Halb")
        try planung.prefix(planung.count / 2).write(to: o.appending(component: "planung-beschaedigt-halb.json"))
        let behaelter = try Tresor.neu().versiegeln(Data("{}".utf8), inhalt: .rohdaten, ziel: .ablage)
        try behaelter.prefix(behaelter.count / 2).write(to: o.appending(component: "lernende-abgeschnitten.json"))
        // Bis 2.9.5 nannte die Übersicht keine der drei. Bekannte Grenze beim dritten: Ein abgeschnittener Behälter ist
        // für die App kein Behälter mehr (gemessen) — sie nennt ihn mit, weil sie ihn von anderem Unlesbaren nicht
        // unterscheiden kann.
        #expect(await s.unverschluesselteDateienErmitteln()
                == ["lernende-abgeschnitten.json", "planung-beschaedigt-halb.json", "planung-beschaedigt-unsinn.json"])
        let n = await neustart(o, merker)
        #expect(await n.unverschluesselteDateienErmitteln().count == 3, "auch nach dem Neustart")
    }

    @Test("E1410 (Z-BL8c-05): Eine bei laufender Sitzung hingelegte Klartext-Planung wird nicht als planung.json genannt — nach dem nächsten Sichern als Fassung davor")
    func laufendePlanung() async throws {
        let o = try ordner("laufend")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try klartext("Zurückgeholt").write(to: s.sicherung.ablage.datei, options: [.atomic])
        #expect(await s.unverschluesselteDateienErmitteln().isEmpty, "die Datei der laufenden Sitzung nicht")
        #expect(s.aendern("Titel ändern") { $0.titel = "Echt 2" })
        s.jetztSichern()
        #expect(await s.unverschluesselteDateienErmitteln() == ["planung-vorher.json"], "gemessen 21:29")
    }

    @Test("Z-BL8c-01: Eine feste Datei, die beim ersten Lesen leer war, wird genannt, sobald sie Klartext trägt")
    func leerDannBeschrieben() async throws {
        let o = try ordner("leer-dann")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try Data().write(to: s.sicherung.ablage.archiv)
        #expect(await s.unverschluesselteDateienErmitteln().isEmpty)
        try klartext("Archiv").write(to: s.sicherung.ablage.archiv)
        #expect(await s.unverschluesselteDateienErmitteln() == ["archiv.json"])
    }

    @Test("Der Wortlaut: eine Datei, mehrere Dateien")
    func wortlaut() {
        // E1408: am festen Halt vom Nutzer neu gefasst; E1409: der Papierkorb; E1561: der mittlere Satz; E1640: die
        // Mehrzahl wie die Einzahl im Passiv, die Klammer beim Finder (W1-20).
        #expect(Planungsspeicher.unverschluesseltText(["planung-beschaedigt-x.json"])
                == "„planung-beschaedigt-x.json“ liegt unverschlüsselt im Ordner der Ablage. Die App versiegelt sie nicht "
                   + "von sich aus. Wird sie nicht mehr gebraucht, kann sie im Finder gelöscht und der "
                   + "Papierkorb geleert werden („Ablage → Ordner der Autosicherung zeigen“).")
        #expect(Planungsspeicher.unverschluesseltText(["a.json", "b.json"])
                == "Diese Dateien liegen unverschlüsselt im Ordner der Ablage: „a.json“, „b.json“. Die App versiegelt sie "
                   + "nicht von sich aus. Werden sie nicht mehr gebraucht, können sie im Finder "
                   + "gelöscht werden („Ablage → Ordner der Autosicherung zeigen“); danach kann der Papierkorb geleert "
                   + "werden.")
    }
}
