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

    @Test("F103-05, RS-F14: Die Übersicht kennt, was sich nicht lesen lässt — Unsinn, eine abgeschnittene Planung, ein abgeschnittener Behälter; heiler Klartext zählt nicht dazu (A1 d, W1)")
    func bp2WasSichNichtLesenLaesst() async throws {
        let o = try ordner("bp2-unlesbar")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try Data("kaputt{".utf8).write(to: o.appending(component: "planung-beschaedigt-unsinn.json"))
        let planung = try klartext("Halb")
        try planung.prefix(planung.count / 2).write(to: o.appending(component: "planung-beschaedigt-halb.json"))
        let behaelter = try Tresor.neu().versiegeln(Data("{}".utf8), inhalt: .rohdaten, ziel: .ablage)
        try behaelter.prefix(behaelter.count / 2).write(to: o.appending(component: "lernende-abgeschnitten.json"))
        try klartext("Sitz").write(to: o.appending(component: "sitzplaene.json"))
        try Data("{\"alt\":true}".utf8).write(to: o.appending(component: "archiv-x.json"))
        let lage = await s.offenliegendeDateienErmitteln()
        #expect(lage.namen == ["archiv-x.json", "lernende-abgeschnitten.json", "planung-beschaedigt-halb.json",
                               "planung-beschaedigt-unsinn.json", "sitzplaene.json"], "\(lage.namen)")
        #expect(lage.unlesbar == ["lernende-abgeschnitten.json", "planung-beschaedigt-halb.json",
                                  "planung-beschaedigt-unsinn.json"], "\(lage.unlesbar.sorted())")
        // Was fehlt, leer ist oder ein Behälter, zählt nicht.
        try Data().write(to: o.appending(component: "lernende-leer.json"))
        #expect(s.sicherung.ablage.nichtDeutbar(["fehlt.json", "lernende-leer.json", "planung.json"]).isEmpty)
    }

    // ── W8 (RS-F12, E1887): der Knopf „Rettungskopien versiegeln …“ unter der Übersicht ───────────────────────────
    // Am Speicher gemessen: was die Übersicht für den Knopf führt (`rettungskopien`) und was die Frage tut, die er
    // stellt (`rettungskopienFragen` am Ort `.verschluesselung`). Dass der Knopf im Blatt steht, zeigt der Fensterlauf.

    /// Der Inhalt im Kopf eines Behälters; sonst „Klartext“, „leer“ oder „fehlt“.
    private func bp2Inhalt(_ url: URL) -> String {
        guard let daten = try? Data(contentsOf: url) else { return "fehlt" }
        guard Tresor.istBehaelter(daten) else { return daten.isEmpty ? "leer" : "Klartext" }
        return (try? Tresor.kopfLesen(daten).inhalt) ?? "beschädigt"
    }

    @Test("RS-F12: Die Übersicht führt die Rettungskopien im Register eigens, ohne die festen Dateien; der Knopf „Rettungskopien versiegeln …“ fragt am Blatt für genau diese, und „Versiegeln“ versiegelt nur sie (W8)")
    func bp2KnopfVersiegeltRettungskopien() async throws {
        let o = try ordner("bp2-w8")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        let alt = Data("{\"alt\":true}".utf8), feste = ["planung-vorher.json", "sitzplaene.json"]
        for name in ["archiv-x.json"] + feste { try alt.write(to: o.appending(component: name)) }
        try klartext("Gerettet").write(to: o.appending(component: "planung-beschaedigt-y.json"))
        let lage = await s.offenliegendeDateienErmitteln()
        #expect(lage.namen == ["archiv-x.json", "planung-beschaedigt-y.json", "planung-vorher.json", "sitzplaene.json"],
                "\(lage.namen)")
        #expect(lage.rettungskopien == ["archiv-x.json", "planung-beschaedigt-y.json"], "\(lage.rettungskopien)")
        s.offenerDialog = .verschluesselung
        s.rettungskopienFragen(lage.rettungskopien, unlesbar: lage.unlesbar.intersection(lage.rettungskopien),
                               ort: .verschluesselung)
        let frage = try #require(s.rueckfrage, "die Rückfrage steht — \(s.meldungen.map(\.text))")
        #expect(frage.ort == .verschluesselung && frage.bestaetigung == "Versiegeln" && frage.ablehnung == "Liegen lassen")
        // Der Wortlaut aus E1553, mit dem Satz aus A27 für die Kopie einer Planung.
        #expect(frage.text == "2 Rettungskopien liegen im Klartext neben der versiegelten Planung: „archiv-x.json“, "
                + "„planung-beschaedigt-y.json“. Jetzt versiegeln oder liegen lassen?\n\nVersiegelt sind sie nur noch mit dem "
                + "Schlüssel dieser Planung lesbar. Die App öffnet eine versiegelte Kopie einer Planung erst nach dem Aufheben "
                + "der Verschlüsselung wieder. Liegen gelassene Rettungskopien bleiben im Klartext; die Übersicht der "
                + "Verschlüsselung unter „Einstellungen“ nennt sie.", "\(frage.text)")
        let festVorher = try abdruck(o).filter { feste.contains($0.key) }
        s.rueckfrageBeantworten(true)
        #expect(bp2Inhalt(o.appending(component: "archiv-x.json")) == "rohdaten"
                && bp2Inhalt(o.appending(component: "planung-beschaedigt-y.json")) == "rohdaten",
                "\(bp2Inhalt(o.appending(component: "archiv-x.json"))), \(bp2Inhalt(o.appending(component: "planung-beschaedigt-y.json")))")
        #expect(try abdruck(o).filter { feste.contains($0.key) } == festVorher, "die festen Dateien fasst der Knopf nicht an")
        #expect(s.meldungen.contains { $0.text == "2 Rettungskopien sind jetzt versiegelt." }, "\(s.meldungen.map(\.text))")
        let danach = await s.offenliegendeDateienErmitteln()
        #expect(danach.namen == feste && danach.rettungskopien.isEmpty, "\(danach)")
    }

    @Test("RS-F12: Am Knopf der Übersicht lässt sich die Frage zu Rettungskopien wieder stellen — „Liegen lassen“ ändert nichts und nimmt den Knopf nicht; erst „Versiegeln“ ruft die Nacharbeit des Blatts (W8)")
    func bp2KnopfFragtWieder() async throws {
        let o = try ordner("bp2-w8-wieder")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        let name = "lernende-alt-2026-11-30-100000.json"
        try Data("{\"alt\":true}".utf8).write(to: o.appending(component: name))
        s.offenerDialog = .verschluesselung
        var nacharbeit = 0
        let vorher = try abdruck(o)
        var lage = await s.offenliegendeDateienErmitteln()
        s.rettungskopienFragen(lage.rettungskopien, unlesbar: [], ort: .verschluesselung) { nacharbeit += 1 }
        #expect(s.rueckfrage?.text.hasPrefix("1 Rettungskopie liegt im Klartext") == true, "\(s.rueckfrage?.text ?? "—")")
        s.rueckfrageBeantworten(false)
        lage = await s.offenliegendeDateienErmitteln()
        #expect(try abdruck(o) == vorher && nacharbeit == 0 && lage.rettungskopien == [name], "\(lage) — \(nacharbeit)")
        s.rettungskopienFragen(lage.rettungskopien, unlesbar: [], ort: .verschluesselung) { nacharbeit += 1 }
        #expect(s.rueckfrage != nil, "die Frage steht ein zweites Mal")
        s.rueckfrageBeantworten(true)
        lage = await s.offenliegendeDateienErmitteln()
        #expect(bp2Inhalt(o.appending(component: name)) == "rohdaten" && nacharbeit == 1 && lage.namen.isEmpty,
                "\(bp2Inhalt(o.appending(component: name))) — \(nacharbeit) — \(lage)")
        // Ohne Rettungskopie stellt der Weg keine Frage.
        s.rettungskopienFragen([], unlesbar: [], ort: .verschluesselung)
        #expect(s.rueckfrage == nil)
    }

    @Test("RS-E7: Klartext im Register aus der App selbst — die Rettungskopie nach der Warnung F-23.3 — lässt sich über den Knopf der Übersicht nachträglich versiegeln (W8)")
    func bp2EigenerKlartextNachgeholt() async throws {
        let o = try ordner("bp2-rs-e7")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: true)
        try klartext("Fremd").write(to: s.sicherung.ablage.datei, options: [.atomic])
        let n = await neustart(o, merker)
        #expect(n.klartextAlarm && n.verschluesselungsstand == .an, "\(n.meldungen.map(\.text))")
        let kopie = try #require(try FileManager.default.contentsOfDirectory(atPath: o.path)
            .first { $0.hasPrefix("planung-beschaedigt-") })
        let lage = await n.offenliegendeDateienErmitteln()
        #expect(lage.rettungskopien == [kopie], "die App schrieb die Kopie selbst, und der Knopf steht für sie — \(lage)")
        n.offenerDialog = .verschluesselung
        n.rettungskopienFragen(lage.rettungskopien, unlesbar: [], ort: .verschluesselung)
        #expect(n.rueckfrage?.text.contains("Die App öffnet eine versiegelte Kopie einer Planung erst nach dem Aufheben") == true,
                "\(n.rueckfrage?.text ?? "—")")
        n.rueckfrageBeantworten(true)
        #expect(bp2Inhalt(o.appending(component: kopie)) == "rohdaten", "\(bp2Inhalt(o.appending(component: kopie)))")
        #expect(await n.unverschluesselteDateienErmitteln().isEmpty, "die Übersicht nennt sie nicht mehr")
    }

    @Test("RS-E5: Eigener Klartext, den ein Einschalten im Register übrig ließ, steht in der Übersicht mit dem Knopf, und „Versiegeln“ holt ihn nach (W8)")
    func bp2RestDesEinschaltensNachgeholt() async throws {
        let o = try ordner("bp2-rs-e5")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644],
                                                   ofItemAtPath: o.appending(component: "sitzplaene-alt-x.json").path)
            try? FileManager.default.removeItem(at: o)
        }
        let merker = Merkerattrappe()
        let s = try eingerichtet(o, merker, verschluesselt: false)
        let name = "sitzplaene-alt-x.json", datei = o.appending(component: name)
        try Data("{\"alt\":true}".utf8).write(to: datei)
        // Ohne Leserecht kann das Einschalten die Datei nicht versiegeln: Sie bleibt übrig, im Klartext.
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: datei.path)
        _ = try s.pruefverschluesselung(passphrase)
        s.jetztSichern()
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: datei.path)
        let uebrig = s.verschluesselungsstand == .an && bp2Inhalt(datei) == "Klartext"
        try #require(uebrig, "Vorbedingung: eingeschaltet, die Datei blieb übrig — \(bp2Inhalt(datei)) — \(s.meldungen.map(\.text))")
        let lage = await s.offenliegendeDateienErmitteln()
        #expect(lage.namen == [name] && lage.rettungskopien == [name], "\(lage)")
        s.offenerDialog = .verschluesselung
        s.rettungskopienFragen(lage.rettungskopien, unlesbar: [], ort: .verschluesselung)
        try #require(s.rueckfrage != nil, "die Rückfrage steht")
        s.rueckfrageBeantworten(true)
        #expect(bp2Inhalt(datei) == "rohdaten", "\(bp2Inhalt(datei)) — \(s.meldungen.map(\.text))")
        #expect(await s.unverschluesselteDateienErmitteln().isEmpty)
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
