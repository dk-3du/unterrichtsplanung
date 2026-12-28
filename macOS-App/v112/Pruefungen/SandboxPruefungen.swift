// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

/// Das App Sandbox: die Lesezeichen (hier ohne Sicherheitsbereich — das
/// Prüfziel trägt das Entitlement nicht; den Bereich belegt `--ordnertest` am
/// gesiegelten Paket), der Container, die Prüfstände darin und die Nachwahl.
@Suite("Sandbox: Ordnerzugriff, Container, Nachwahl")
@MainActor
struct SandboxPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    /// Ein eigener Vorrat je Prüfung — wie ihn jeder Sicherungsdienst führt;
    /// im Prüflauf bleibt er im Speicher.
    private let zugriff = Ordnerzugriff(ablage: .shared)

    /// Ein eigener Ordner je Prüfung; das Lesezeichen dazu wird am Ende vergessen.
    private func ordner(_ name: String = "zugriff") throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func aufraeumen(_ orte: URL...) {
        for ort in orte {
            zugriff.vergessen(ort.path)
            try? FileManager.default.removeItem(at: ort)
        }
    }

    // ── Ohne Sandbox ────────────────────────────────────────────────

    @Test("Das Prüfziel läuft ohne Sandbox — und sagt es so")
    func ohneSandbox() {
        #expect(!Ordnerzugriff.imSandbox)
        #expect(Ablage.container == nil)
        #expect(Ablage.pruefordnerZulaessig)
        #expect(zugriff.erreichbar("/nicht/da/\(UUID().uuidString).pdf"),
                "ohne Sandbox ist jeder Ort erreichbar — ob er existiert, sagt das nicht")
        // Kein „kein Zugriff“ ohne Sandbox: Ein fehlender Ort fehlt.
        if case .fehlt = Systemzugriff.dateiOeffnen("/nicht/da/\(UUID().uuidString).pdf", zugriff: zugriff) {} else {
            Issue.record("ohne Sandbox heißt ein fehlender Ort „nicht gefunden“")
        }
    }

    // ── Lesezeichen ─────────────────────────────────────────────────

    @Test("Ein Lesezeichen deckt den Ordner und alles darunter; das nächstliegende gilt")
    func zustaendig() throws {
        let wurzel = try ordner()
        let unten = wurzel.appending(component: "unten", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: unten, withIntermediateDirectories: true)
        defer { aufraeumen(unten, wurzel) }

        let datei = unten.path + "/datei.pdf"
        #expect(zugriff.zustaendig(fuer: datei) == nil)

        let eintrag = try zugriff.merken(wurzel)
        #expect(eintrag == Ordnerzugriff.kanonisch(wurzel.path))
        #expect(zugriff.zustaendig(fuer: datei) == eintrag)
        #expect(zugriff.zustaendig(fuer: wurzel.path + "/") == eintrag, "Endschrägstrich zählt nicht")
        #expect(zugriff.zustaendig(fuer: wurzel.path + "-anderer/x.pdf") == nil,
                "ein gleicher Anfang im Namen ist kein Unterordner")
        #expect(zugriff.zustaendig(fuer: unten.path + "/../oben.pdf") == eintrag,
                "`..` wird zusammengefasst")

        let untenEintrag = try zugriff.merken(unten)
        #expect(zugriff.zustaendig(fuer: datei) == untenEintrag, "das nächstliegende Lesezeichen")
        #expect(zugriff.zustaendig(fuer: wurzel.path + "/oben.pdf") == eintrag)
        #expect(zugriff.alle.contains(eintrag) && zugriff.alle.contains(untenEintrag))
    }

    @Test("Auflösen liefert den Pfad; die Arbeit läuft mit ihm")
    func aufloesenUndMit() throws {
        let wurzel = try ordner()
        defer { aufraeumen(wurzel) }
        let datei = wurzel.appending(component: "notiz.txt")
        try Data("Inhalt".utf8).write(to: datei)

        try zugriff.merken(wurzel)
        #expect(try zugriff.aufloesen(datei.path).path == Ordnerzugriff.kanonisch(datei.path))
        let gelesen = try zugriff.mit(datei.path) { try String(contentsOf: $0, encoding: .utf8) }
        #expect(gelesen == "Inhalt")
    }

    @Test("Ein verschobener Ordner wird über das Lesezeichen wiedergefunden, der Schlüssel nachgeführt")
    func verschobenerOrdner() throws {
        let wurzel = try ordner("wandert")
        let vorher = wurzel.appending(component: "vorher", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: vorher, withIntermediateDirectories: true)
        let datei = vorher.appending(component: "notiz.txt")
        try Data("Inhalt".utf8).write(to: datei)
        let nachher = wurzel.appending(component: "nachher", directoryHint: .isDirectory)
        defer { aufraeumen(nachher, vorher, wurzel) }

        let alterEintrag = try zugriff.merken(vorher)
        try FileManager.default.moveItem(at: vorher, to: nachher)

        let verlegt = try zugriff.aufloesen(datei.path)
        #expect(verlegt.path == Ordnerzugriff.kanonisch(nachher.path) + "/notiz.txt")
        #expect(try zugriff.mit(datei.path) { try String(contentsOf: $0, encoding: .utf8) }
                == "Inhalt")
        #expect(zugriff.zustaendig(fuer: nachher.path) != nil, "der neue Ort hat sein Lesezeichen")
        #expect(zugriff.alle.contains(alterEintrag),
                "der alte Schlüssel bleibt als Zweitname — die Planungsdatei kennt den alten Pfad")
    }

    /// W9-26 (Vorlage D, D11): Die Hilfe am Pfad eines Materials ohne gemerkten Zugriff steht nur in der Oberfläche —
    /// darum am Quelltext, im ganzen Wortlaut.
    @Test("W9-26: die Hilfe am Pfad eines Materials ohne gemerkten Zugriff, im ganzen Wortlaut")
    func hilfeOhneGemerktenZugriff() throws {
        let text = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/VorhabenDialog.swift")
        #expect(text.components(separatedBy: "? \"Die App hat für diesen Ort keinen gemerkten Zugriff — beim Öffnen fragt \"\n"
                                + "                        + \"sie nach der Wahl und merkt sie sich.\"").count == 2)
    }

    /// RB5-11 und Z-BO5-01 (seit 2.9.7, E1703): Was die Hilfe und das Vorhaben-Blatt über gemerkte Orte sagen, steht nur
    /// in der Oberfläche — darum am Quelltext, im ganzen Wortlaut.
    @Test("Die Hilfe „Zugriff auf Dateien“ und die verknüpften Orte im Vorhaben-Blatt im ganzen Wortlaut")
    func gemerkteOrteImGanzenWortlaut() throws {
        let hilfeOderNil = try HuelltabellePruefungen.satz("Oberflaeche/Dialoge/WeitereDialoge.swift",
                                                           ab: "Die App läuft in der App Sandbox von macOS")
        let hilfe = try #require(hilfeOderNil)
        #expect(hilfe == "Die App läuft in der App Sandbox von macOS: Von sich aus liest und schreibt sie nur ihre "
                + "eigenen Dateien. Die App darf auf alles andere (Materialien, Kursdateien, den Ordner der "
                + "Sicherungskopie) erst zugreifen, wenn es ihr einmal gezeigt wurde: über „Datei wählen …“, „Ordner "
                + "wählen …“ oder durch Ziehen aus dem Finder. Die App merkt sich die Wahl, und ein Ordner gilt für alles "
                + "darin. Ist die Verschlüsselung eingeschaltet, liegen die gemerkten Orte und der Zielordner der "
                + "Sicherungskopie versiegelt neben der Planung. Nach einem Update fragt die App einmal nach den Ordnern, "
                + "die sie bisher benutzt hat.", Comment(rawValue: hilfe))
        let verknuepftOderNil = try HuelltabellePruefungen.satz("Oberflaeche/Dialoge/VorhabenDialog.swift",
                                                                ab: "Die App hinterlegt einen Verweis")
        let verknuepft = try #require(verknuepftOderNil)
        #expect(verknuepft == "Die App hinterlegt einen Verweis, kopiert nichts und merkt sich den Zugriff auf jede "
                + "verknüpfte Datei und jeden verknüpften Ordner; nur so darf sie diese später öffnen.",
                Comment(rawValue: verknuepft))
    }

    @Test("Ohne Lesezeichen ein benannter Fehler — und ein gelöschter Ordner ebenso")
    func benannteFehler() throws {
        let fremd = "/nicht/da/\(UUID().uuidString)/datei.pdf"
        #expect(throws: Ordnerzugriff.Fehler.self) { try zugriff.aufloesen(fremd) }
        do {
            _ = try zugriff.aufloesen(fremd)
        } catch let fehler as Ordnerzugriff.Fehler {
            #expect(fehler.art == .keinLesezeichen)
            // W4-45 im ganzen Wortlaut (Vorlage D, D11).
            #expect(fehler.text == "Die App hat für „datei.pdf“ keinen gemerkten Zugriff — bitte den Ort einmal wählen.")
        }

        let wurzel = try ordner("weg")
        try zugriff.merken(wurzel)
        try FileManager.default.removeItem(at: wurzel)
        defer { zugriff.vergessen(wurzel.path) }
        do {
            _ = try zugriff.aufloesen(wurzel.path + "/x.pdf")
            Issue.record("ein gelöschter Ordner löst nicht auf")
        } catch let fehler as Ordnerzugriff.Fehler {
            #expect(fehler.art == .unaufloesbar)
            #expect(fehler.text.contains("nicht wiederfinden"))
        }
    }

    @Test("Ein Ort, der nicht existiert, lässt sich nicht merken")
    func merkenScheitertBenannt() {
        let fremd = URL(fileURLWithPath: "/nicht/da/\(UUID().uuidString)", isDirectory: true)
        #expect(throws: Ordnerzugriff.Fehler.self) { try zugriff.merken(fremd) }
    }

    @Test("Im Prüflauf bleiben Lesezeichen und Zielordner im Speicher, nicht in den Einstellungen")
    func prueflaufSchreibtNichts() throws {
        let wurzel = try ordner()
        defer { aufraeumen(wurzel) }
        try zugriff.merken(wurzel)
        zugriff.zielordner = wurzel.path
        #expect(zugriff.zielordner == wurzel.path && zugriff.quelle == .einstellungen)
        #expect(!zugriff.hatEinstellungsspeicher, "ein Prüflauf bekommt keinen Einstellungsspeicher")
    }

    // ── Container und Prüfstände ────────────────────────────────────

    @Test("Ein Prüfordner zählt im Sandbox nur unterhalb des Containers")
    func pruefordnerImContainer() throws {
        let container = try ordner("Container")
        defer { try? FileManager.default.removeItem(at: container) }
        let innen = container.path + "/tmp/pruefung"
        let aussen = URL.temporaryDirectory.path + "/anderswo"

        #expect(Ablage.pruefordnerZulaessig("", container: container), "ohne Prüfordner gilt nichts")
        #expect(Ablage.pruefordnerZulaessig(aussen, container: nil), "ohne Sandbox überall")
        #expect(Ablage.pruefordnerZulaessig(innen, container: container))
        #expect(!Ablage.pruefordnerZulaessig(container.path, container: container),
                "die Wurzel liegt über der echten Ablage (R97-06)")
        #expect(Ablage.imContainer(container.path, container: container), "für ein Abbild gilt die Wurzel weiter")
        #expect(!Ablage.pruefordnerZulaessig(aussen, container: container))
        #expect(!Ablage.pruefordnerZulaessig(container.path + "-daneben/x", container: container))
        // `/var` und `/private/var` sind derselbe Ort.
        let privat = container.path.hasPrefix("/private") ? String(container.path.dropFirst(8)) : "/private" + container.path
        #expect(Ablage.pruefordnerZulaessig(privat + "/tmp", container: container))
    }

    @Test("Ein Prüfordner überschneidet sich nie mit der echten Ablage (R97-06, E1312)")
    func pruefordnerNichtInDerAblage() throws {
        let container = try ordner("Container")
        defer { try? FileManager.default.removeItem(at: container) }
        let ueber = container.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        let echt = ueber.appending(component: "Unterrichtsplanung", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: echt, withIntermediateDirectories: true)
        let tmp = container.appending(component: "tmp", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let alias = tmp.appending(component: "alias")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: echt)

        // Alle im Container: Abgewiesen werden sie wegen der Überschneidung, nicht als „außerhalb“ (BJ4-06).
        let abgewiesen = [(echt.path, "die echte Ablage selbst"), (echt.path + "/darunter", "unter der Ablage"),
                          (ueber.path, "ein Ordner über der Ablage"), (container.path, "die Wurzel des Containers"),
                          (alias.path, "ein Alias auf die Ablage"),
                          // Ein Alias auf die Ablage und ein Rest, den es noch nicht gibt (R98-W2-09).
                          (alias.path + "/darunter", "unter einem Alias auf die Ablage, noch nicht angelegt"),
                          // APFS trennt die Schreibung in der Regel nicht: derselbe Ordner (BJ4-03).
                          (container.path + "/library/application support/unterrichtsplanung", "andere Schreibung"),
                          // Der Kern löst `..` hinter dem Alias in der Ablage auf, nicht in tmp/ (BJ4-04).
                          (alias.path + "/../Unterrichtsplanung", "„..“ hinter einem Alias")]
        for (pfad, fall) in abgewiesen {
            #expect(Ablage.imContainer(pfad, container: container), "im Container: \(fall)")
            #expect(!Ablage.pruefordnerZulaessig(pfad, container: container), "abgewiesen: \(fall)")
        }
        #expect(Ablage.pruefordnerZulaessig(tmp.path + "/pruefung", container: container), "tmp/pruefung")
        #expect(Ablage.pruefordnerZulaessig(ueber.path + "/Unterrichtsplanung-daneben", container: container),
                "ein Nachbar der Ablage")
    }

    @Test("Auch vor einer Ablage, die es noch nicht gibt: Schreibung und „..“ hinter einem Alias (BJ4-03, BJ4-04)")
    func pruefordnerVorDerAblage() throws {
        let container = try ordner("Container")
        defer { try? FileManager.default.removeItem(at: container) }
        let ueber = container.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        let anderes = ueber.appending(component: "Anderes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: anderes, withIntermediateDirectories: true)
        let tmp = container.appending(component: "tmp", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let alias = tmp.appending(component: "alias")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: anderes)
        let alias2 = tmp.appending(component: "alias2")
        try FileManager.default.createSymbolicLink(at: alias2, withDestinationURL: ueber)
        let tot = tmp.appending(component: "tot")
        try FileManager.default.createSymbolicLink(at: tot, withDestinationURL: Ablage.echteAblage(im: container))
        #expect(!FileManager.default.fileExists(atPath: Ablage.echteAblage(im: container).path))
        // Die Voraussetzung: Der Kern löst `..` hinter dem Alias in Application Support auf, nicht in tmp/.
        #expect(mkdir(alias.path + "/../Kernprobe", 0o755) == 0)
        #expect(FileManager.default.fileExists(atPath: ueber.appending(component: "Kernprobe").path))
        for (pfad, fall) in [(container.path + "/library/application support/unterrichtsplanung", "andere Schreibung"),
                             (alias.path + "/../Unterrichtsplanung", "„..“ hinter einem Alias"),
                             // Ein Alias auf Application Support, ehe es die Ablage gibt (R98-W2-09).
                             (alias2.path + "/Unterrichtsplanung", "Alias auf Application Support"),
                             // Ein toter Alias auf die Ablage, die es noch nicht gibt (RR98-W2-03).
                             (tot.path, "toter Alias auf die Ablage"), (tot.path + "/x", "unter einem toten Alias")] {
            #expect(Ablage.imContainer(pfad, container: container), "im Container: \(fall)")
            #expect(!Ablage.pruefordnerZulaessig(pfad, container: container), "abgewiesen: \(fall)")
        }
    }

    @Test("Die Schranke kennt die Ablage dort, wo ablageort sie anlegt (BJ4-02)")
    func echteAblageWieAblageort() {
        let heimat = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        #expect(Ablage.vergleichbar(Ablage.ablageort(umgebung: "", imPruefziel: false).path)
                == Ablage.vergleichbar(Ablage.echteAblage(im: heimat).path))
    }

    @Test("Ein abgewiesener Prüfordner sperrt die Sicherung — „Neue Planung“ schreibt dort nichts (BJ4-01)")
    func abgewiesenerPruefordnerSperrt() async throws {
        let ziel = try ordner("Abgewiesen")
        defer { try? FileManager.default.removeItem(at: ziel) }
        let speicher = Planungsspeicher(ablage: Ablage(ordner: ziel))
        speicher.starten(pruefordnerZulaessig: false)
        speicher.offenerDialog = nil
        #expect(speicher.sicherung.gesperrt)
        // „Neue Planung“ bleibt anwählbar (`planungAnlegbar` hängt nicht an dieser Sperre); geschrieben wird nichts.
        #expect(speicher.sicherung.liegtStill)
        speicher.neuePlanung(titel: "Abgewiesen", start: try #require(Tag(iso: "2026-08-10")), wochen: 4, basis: "",
                             klassen: Standardkurse.aufbauen([("6a", "Biologie")]), ersterSchultag: nil,
                             uebernahme: [], ohneMitglieder: [], iserv: nil, einschalten: false)
        // Auch ein Sitzplan schreibt nichts (R98-W2-01).
        let erste = speicher.planung?.klassen.first { $0.erlaubtSitzplan }
        let klasse = try #require(erste)
        speicher.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klasse.id, namen: ["Ada Lovelace", "Alan Turing"]))
        await speicher.sicherung.entprelltJetzt()
        let liste = try FileManager.default.contentsOfDirectory(atPath: ziel.path)
        #expect(liste.isEmpty, "nichts geschrieben: \(liste)")
    }

    /// Ein nachgestellter Container mit echter Ablage samt Planung, `tmp/` und einem Alias darin auf die Ablage.
    private func containerMitAblage() throws -> (container: URL, echt: URL, tmp: URL, alias: URL) {
        let container = try ordner("Container")
        let echt = Ablage.echteAblage(im: container)
        try FileManager.default.createDirectory(at: echt, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: echt.appending(component: "planung.json"))
        let tmp = container.appending(component: "tmp", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let alias = tmp.appending(component: "alias")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: echt)
        return (container, echt, tmp, alias)
    }

    @Test("G110-02 (seit 3.0.3, E2401): Eine Datei der echten Ablage weist den Prüflauf ab, auch über einen Alias, in anderer Schreibung und als file:-URL, bei allen fünf Angaben",
          arguments: ["ABBILD_UEBERNAHME", "ENTSPERRPROBE_DATEI", "UPDATE_QUELLE", "MATERIAL_QUELLE", "MATERIAL_ERWARTET"])
    func dateiangabeNichtAusDerAblage(_ name: String) throws {
        let (container, echt, tmp, alias) = try containerMitAblage()
        defer { try? FileManager.default.removeItem(at: container) }
        let planung = echt.appending(component: "planung.json")
        // Ein Alias auf die Datei selbst, nicht auf ihren Ordner.
        let aufDatei = tmp.appending(component: "liste.js")
        try FileManager.default.createSymbolicLink(at: aufDatei, withDestinationURL: planung)
        for (wert, fall) in [(planung.path, "in der echten Ablage"), (planung.absoluteString, "als file:-URL"),
                             (echt.path + "/gibt-es-nicht.json", "in der echten Ablage, noch nicht da"),
                             (alias.path + "/planung.json", "über einen Alias auf den Ordner"), (aufDatei.path, "über einen Alias auf die Datei"),
                             (container.path + "/library/application support/unterrichtsplanung/planung.json", "andere Schreibung"),
                             (alias.path + "/../Unterrichtsplanung/planung.json", "„..“ hinter einem Alias"),
                             ("/Users/lehrkraft/Schreibtisch/planung.json", "außerhalb des Containers")] {
            #expect(Pruefstandsschranke.unzulaessigeDateiangabe(umgebung: [name: wert], container: container) == name, "\(name), \(fall)")
        }
        let eigene = tmp.appending(component: "pruef-material/inhalte.js")
        for (wert, fall) in [(eigene.path, "im eigenen Ordner"), (eigene.absoluteString, "im eigenen Ordner, als file:-URL"), ("", "leer")] {
            #expect(Pruefstandsschranke.unzulaessigeDateiangabe(umgebung: [name: wert], container: container) == nil, "\(name), \(fall)")
        }
        #expect(Pruefstandsschranke.unzulaessigeDateiangabe(umgebung: [:], container: container) == nil, "ohne Angabe")
        #expect(Pruefstandsschranke.unzulaessigeDateiangabe(umgebung: [name: planung.path], container: nil) == nil,
                "ohne Sandbox gilt der Wunsch, wie beim Prüfordner")
    }

    @Test("G110-02: Die Schranke prüft die fünf Angaben vor jedem Prüfstand, und die Karten der Tour nehmen denselben Weg wie jedes Abbild")
    func schrankePrueftDateiangaben() throws {
        #expect(Pruefstandsschranke.dateiangaben == ["ABBILD_UEBERNAHME", "ENTSPERRPROBE_DATEI", "UPDATE_QUELLE", "MATERIAL_QUELLE", "MATERIAL_ERWARTET"])
        func quelle(_ pfad: String) throws -> String {
            let datei = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: "Quellen/Unterrichtsplanung/" + pfad)
            return HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8))
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let schranke = try quelle("App/Pruefstaende.swift")
        let anfang = try #require(schranke.range(of: "static func eigenerOrdnerVerlangt("))
        let ende = try #require(schranke.range(of: "return true } }", range: anfang.upperBound..<schranke.endIndex))
        // Die Abweisung beendet den Prozess, die Suite kann sie nicht rufen: Darum im Quelltext, samt der Stelle (BX-R-05).
        let rumpf = schranke[anfang.upperBound..<ende.lowerBound]
        let abgewiesen = rumpf.range(of: "if let angabe = unzulaessigeDateiangabe(umgebung: ProcessInfo.processInfo.environment, "
                                     + "container: Ablage.container) { abweisen(")
        let zulassen = rumpf.range(of: "guard Ablage.istPruefstand else")
        #expect(abgewiesen != nil, "die Schranke weist mit der Regel ab")
        #expect(zulassen != nil && (abgewiesen?.upperBound ?? rumpf.endIndex) < (zulassen?.lowerBound ?? rumpf.startIndex),
                "vor jedem Weg, der den Lauf zulässt")
        let tour = try quelle("App/Tourprobe.swift")
        #expect(tour.contains("Selbstabbild.abbildort(") && !tour.contains("let ort = URL(fileURLWithPath:"),
                "die Karte der Tour geht nicht am Umlenken vorbei")
    }

    @Test("G110-02: Ein Abbild in die echte Ablage wandert in den Prüfordner, auch über einen Alias und in anderer Schreibung")
    func abbildNichtInDieAblage() throws {
        let (container, echt, tmp, alias) = try containerMitAblage()
        defer { try? FileManager.default.removeItem(at: container) }
        let pruefordner = tmp.appending(component: "pruefung", directoryHint: .isDirectory)
        let erwartet = pruefordner.appendingPathComponent("abbild.png", isDirectory: false)
        for (pfad, fall) in [(echt.path + "/abbild.png", "in der echten Ablage"), (echt.path + "/darunter/abbild.png", "darunter"),
                             (alias.path + "/abbild.png", "über einen Alias"),
                             (container.path + "/library/application support/unterrichtsplanung/abbild.png", "andere Schreibung"),
                             (alias.path + "/../Unterrichtsplanung/abbild.png", "„..“ hinter einem Alias")] {
            #expect(Selbstabbild.abbildziel(URL(fileURLWithPath: pfad), container: container, pruefordner: pruefordner) == erwartet,
                    Comment(rawValue: fall))
        }
        let daneben = tmp.appending(component: "abbild.png")
        #expect(Selbstabbild.abbildziel(daneben, container: container, pruefordner: pruefordner) == daneben, "in tmp/ bleibt der Wunsch")
    }

    @Test("Ein Abbild außerhalb des Containers wandert in den Prüfordner")
    func abbildziel() throws {
        let container = try ordner("Container")
        defer { try? FileManager.default.removeItem(at: container) }
        let pruefordner = container.appending(component: "tmp/pruefung", directoryHint: .isDirectory)
        let innen = container.appending(component: "tmp/abbild.png")
        let aussen = URL(fileURLWithPath: "/Users/lehrkraft/Schreibtisch/abbild.png")

        #expect(Selbstabbild.abbildziel(innen, container: container, pruefordner: pruefordner) == innen)
        let wurzel = container.appending(component: "abbild.png")
        #expect(Selbstabbild.abbildziel(wurzel, container: container, pruefordner: pruefordner) == wurzel,
                "an der Wurzel bleibt der Wunsch: Dort liegt die Datei neben der Ablage, nicht in ihr")
        #expect(Selbstabbild.abbildziel(aussen, container: container, pruefordner: pruefordner)
                == pruefordner.appendingPathComponent("abbild.png", isDirectory: false))
        #expect(Selbstabbild.abbildziel(aussen, container: nil, pruefordner: pruefordner) == aussen,
                "ohne Sandbox bleibt der Wunsch")
    }

    // ── Nachwahl ────────────────────────────────────────────────────

    private func planung(basis: String) throws -> Planung {
        Planung.leer(titel: "Nachwahl", start: try #require(Tag(iso: "2026-08-03")), wochen: 4,
                     basis: basis, klassen: Standardkurse.aufbauen([("K6a", "Informatik")]),
                     fachfarben: [:])
    }

    @Test("Ohne Sandbox und ohne Vorgabe steht nichts aus")
    func nichtsAusstehend() throws {
        let speicher = Planungsspeicher(vorschau: try planung(basis: "/Users/lehrkraft/Unterricht"))
        speicher.nachwahlPruefen()
        #expect(speicher.ausstehendeFreigaben.isEmpty)
        #expect(speicher.offenerDialog == nil)
    }

    @Test("Vorgegebene Ordner ohne Lesezeichen öffnen das Blatt — „Später“ gilt für die Sitzung")
    func nachwahlBlatt() throws {
        let speicher = Planungsspeicher(vorschau: try planung(basis: ""))
        speicher.nachwahlVorgeben(zielordner: "/Users/lehrkraft/Kopie", basis: "/Users/lehrkraft/Unterricht")
        #expect(speicher.ausstehendeFreigaben.map(\.pfad)
                == ["/Users/lehrkraft/Kopie", "/Users/lehrkraft/Unterricht"])
        #expect(speicher.ausstehendeFreigaben.map(\.titel)
                == ["Ordner der Sicherungskopie", "Basisordner der Materialien"])

        speicher.nachwahlPruefen()
        #expect(speicher.offenerDialog == .nachwahl)

        speicher.nachwahlSpaeter()
        #expect(speicher.offenerDialog == nil)
        speicher.nachwahlPruefen()
        #expect(speicher.offenerDialog == nil, "in dieser Sitzung nicht noch einmal")
        #expect(!speicher.ausstehendeFreigaben.isEmpty, "ausstehend bleibt es")
    }

    @Test("Ein gemerkter Ordner steht nicht mehr aus — auch ein Ordner darüber deckt ihn")
    func freigabeErteilt() throws {
        let wurzel = try ordner("basis")
        let basis = wurzel.appending(component: "Unterricht", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: basis, withIntermediateDirectories: true)
        defer { aufraeumen(basis, wurzel) }

        let speicher = Planungsspeicher(vorschau: try planung(basis: ""))
        speicher.nachwahlVorgeben(zielordner: "", basis: basis.path)
        #expect(speicher.ausstehendeFreigaben.map(\.zweck) == [.basisordner])

        try speicher.zugriff.merken(wurzel)
        speicher.nachwahlPruefen()
        #expect(speicher.ausstehendeFreigaben.isEmpty, "der Ordner darüber gilt für alles darin")
        #expect(speicher.offenerDialog == nil)
    }

    @Test("Der Zielordner der Kopie: Ohne Sandbox reicht der Pfad, ein Lesezeichen kommt beim Setzen")
    func zielordnerLesezeichen() throws {
        let ziel = try ordner("kopie")
        defer { aufraeumen(ziel) }
        let speicher = Planungsspeicher(vorschau: try planung(basis: ""))
        speicher.autoexportZielSetzen(ziel.path)
        #expect(speicher.zugriff.zustaendig(fuer: ziel.path) != nil)
        #expect(speicher.ausstehendeFreigaben.isEmpty)
    }
}
