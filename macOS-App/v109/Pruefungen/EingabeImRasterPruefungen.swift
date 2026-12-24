// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// ── Eingaben im Feld außerhalb der Blätter (2.9.12; VK1, E2212 und F105-02 Teil 1, E2213) ────────────────────────
// Der Titel einer Kachel wird an Ort und Stelle getippt (⌥⏎, „Titel ändern“). Das Feld übergibt bei ⏎ und beim
// Verlassen. ⌘Q nimmt ihm die Schreibmarke nicht: Darum meldet es sich bei `Schreibende` an wie der Name am Tisch, und
// das Beenden schließt zuerst ab. Dass ⌘Q den Titel wirklich übernimmt, misst die Eingabemessung am Fenster (VK1).
// Eine Vormerkung geht mit ihrer Ansicht: Wird die Fläche oder die Kachel freigegeben, ohne dass das Feld verlassen
// wurde, bleibt nichts im Verzeichnis.
@Suite("Eingabe im Feld: Titel der Kachel im Raster, Aufräumen des Verzeichnisses (VK1, F105-02)")
@MainActor
struct EingabeImRasterPruefungen {
    private func kachelstaende() throws -> (erster: Rasterdaten.Kachelstand, zweiter: Rasterdaten.Kachelstand, ton: Farbton) {
        var planung = Planung.leer(titel: "Raster", start: try #require(Tag(iso: "2026-08-10")),
                                   wochen: 6, basis: "",
                                   klassen: Standardkurse.aufbauen([("K8b", "Chemie")]),
                                   fachfarben: [:])
        let klasse = try #require(planung.klassen.first?.id)
        planung.eintraege = [
            Vorhaben(id: "erstes", klasseId: klasse, woche: 1, titel: "Bits und Bytes", text: "", erledigt: false,
                     materialien: [], links: []),
            Vorhaben(id: "zweites", klasseId: klasse, woche: 2, titel: "Schleifen", text: "", erledigt: false,
                     materialien: [], links: []),
        ]
        let daten = Rasterdaten(planung, stand: 1, breite: 280)
        return (try #require(daten.kacheln(zeile: 0, woche: 1).first), try #require(daten.kacheln(zeile: 0, woche: 2).first),
                Farbwelt.ton(planung.klassen[0].farbe))
    }

    /// Eine Kachel im Fenster, mit offenem Titelfeld und getipptem Titel. `gesetzt` sammelt, was die Kachel übergibt.
    @MainActor
    private final class Aufbau {
        let kachel = Kachelansicht(frame: NSRect(x: 20, y: 20, width: 280, height: 80))
        let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [.titled],
                               backing: .buffered, defer: true)
        var gesetzt: [String] = []
        /// Was ein Menü beim Aufbau sah.
        var notiert: [String] = []
        /// Die Reihenfolge der Vorhaben im Speicher, als die Kachel ihren Titel übergab.
        var reihenfolge: [String] = []
        var griffe = Kachelansicht.Griffe()
    }

    /// Mit `speicher` reicht die Kachel ihren Titel auch dorthin, wie im Raster.
    private func tippen(_ stand: Rasterdaten.Kachelstand, _ ton: Farbton, speicher: Planungsspeicher? = nil,
                        anpassen: (Aufbau) -> Void = { _ in }) throws -> (aufbau: Aufbau, editor: NSTextView) {
        let aufbau = Aufbau()
        aufbau.griffe.titelSetzen = { [unowned aufbau, weak speicher] id, titel in
            aufbau.gesetzt.append("\(id)=\(titel)")
            if let ids = speicher?.planung?.eintraege.map(\.id) { aufbau.reihenfolge.append(ids.joined(separator: ",")) }
            speicher?.titelSetzen(vorhaben: id, titel: titel)
        }
        anpassen(aufbau)
        aufbau.kachel.setzen(stand, ton: ton, angewaehlt: false, griffe: aufbau.griffe)
        let inhalt = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 300))
        aufbau.fenster.contentView = inhalt
        inhalt.addSubview(aufbau.kachel)
        aufbau.kachel.titelBearbeiten()
        let editor = try #require(aufbau.fenster.firstResponder as? NSTextView, "das Feld hat die Schreibmarke")
        editor.insertText("Neuer Titel", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        return (aufbau, editor)
    }

    @Test("VK1: Der getippte Titel der Kachel meldet sich als offene Eingabe und gilt, sobald sie abgeschlossen wird (E2212)")
    func titelMeldetSichAn() throws {
        let (erster, _, ton) = try kachelstaende()
        let vorher = Schreibende.ausstehend.count
        let (aufbau, _) = try tippen(erster, ton)
        defer { Schreibende.abschliessen() }
        #expect(aufbau.gesetzt.isEmpty, "im Feld, noch nicht in der Planung")
        #expect(Schreibende.ausstehend.count == vorher + 1, "angemeldet — \(Schreibende.ausstehend.count - vorher)")
        Schreibende.abschliessen()
        #expect(aufbau.gesetzt == ["erstes=Neuer Titel"], "\(aufbau.gesetzt)")
        #expect(Schreibende.ausstehend.count == vorher, "nach der Übergabe abgemeldet")
        Schreibende.abschliessen()
        #expect(aufbau.gesetzt.count == 1, "nur einmal")
    }

    @Test("⎋ im Titelfeld verwirft wie in 2.9.11 — und danach übernimmt auch ein Abschluss nichts mehr")
    func escVerwirft() throws {
        let (erster, _, ton) = try kachelstaende()
        let vorher = Schreibende.ausstehend.count
        let (aufbau, editor) = try tippen(erster, ton)
        defer { Schreibende.abschliessen() }
        let feld = try #require(editor.delegate as? NSTextField, "der Feldeditor gehört dem Titelfeld")
        #expect(aufbau.kachel.control(feld, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        #expect(Schreibende.ausstehend.count == vorher, "abgemeldet")
        Schreibende.abschliessen()
        #expect(aufbau.gesetzt.isEmpty, "verworfen — \(aufbau.gesetzt)")
    }

    @Test("Bekommt die Kachel ein anderes Vorhaben, verwirft sie das Feld wie in 2.9.11 — kein später Titel am falschen Vorhaben")
    func anderesVorhabenVerwirft() throws {
        let (erster, zweiter, ton) = try kachelstaende()
        let vorher = Schreibende.ausstehend.count
        let (aufbau, _) = try tippen(erster, ton)
        defer { Schreibende.abschliessen() }
        aufbau.kachel.setzen(zweiter, ton: ton, angewaehlt: false, griffe: aufbau.griffe)
        #expect(Schreibende.ausstehend.count == vorher, "abgemeldet")
        Schreibende.abschliessen()
        #expect(aufbau.gesetzt.isEmpty, "nichts übergeben — \(aufbau.gesetzt)")
    }

    @Test("Die Vormerkung des Titels geht mit der Kachel: freigegeben mit offenem Feld bleibt nichts im Verzeichnis")
    func kachelGibtVormerkungFrei() throws {
        let (erster, _, ton) = try kachelstaende()
        let vorher = Schreibende.ausstehend.count
        weak var schwach: Kachelansicht?
        var angemeldet = 0
        autoreleasepool {
            // Ohne Fenster: Nichts nimmt dem Feld die Schreibmarke, die Kachel geht mit offenem Feld.
            let kachel = Kachelansicht(frame: NSRect(x: 0, y: 0, width: 280, height: 80))
            schwach = kachel
            kachel.setzen(erster, ton: ton, angewaehlt: false, griffe: .init())
            kachel.titelBearbeiten()
            angemeldet = Schreibende.ausstehend.count - vorher
        }
        try #require(schwach == nil, "Vorbedingung: die Kachel ist freigegeben")
        #expect(angemeldet == 1, "Vorbedingung: mit offenem Feld angemeldet — \(angemeldet)")
        #expect(Schreibende.ausstehend.count == vorher, "nichts bleibt vorgemerkt — \(Schreibende.ausstehend.count - vorher)")
    }

    // „In der Zelle schieben“ (⌥⌘↑, ⌥⌘↓, Kontextmenü) tauscht zwei Vorhaben einer Zelle. Die Kacheln einer Zelle stehen nach
    // ihrem Platz: Die Kachel mit dem offenen Feld bekäme dabei das andere Vorhaben und verwürfe das Getippte (von Hand
    // bestätigt am 19.12.2026). Darum übernimmt das Schieben zuerst, wie die anderen Handlungen (E2223).
    @Test("E2223: „In der Zelle schieben“ übernimmt zuerst den getippten Titel, dann tauschen die Vorhaben den Platz",
          arguments: [false, true])
    func schiebenUebernimmtZuerst(ueberDieAuswahl: Bool) throws {
        var planung = Planung.leer(titel: "Raster", start: try #require(Tag(iso: "2026-08-10")),
                                   wochen: 6, basis: "",
                                   klassen: Standardkurse.aufbauen([("K8b", "Chemie")]),
                                   fachfarben: [:])
        let klasse = try #require(planung.klassen.first?.id)
        planung.eintraege = [
            Vorhaben(id: "oben", klasseId: klasse, woche: 1, titel: "Bits und Bytes", text: "", erledigt: false,
                     materialien: [], links: []),
            Vorhaben(id: "unten", klasseId: klasse, woche: 1, titel: "Zahlensysteme", text: "", erledigt: false,
                     materialien: [], links: []),
        ]
        let speicher = Planungsspeicher(vorschau: planung)
        let stand = try #require(Rasterdaten(planung, stand: 1, breite: 280).kacheln(zeile: 0, woche: 1).first)
        #expect(stand.vorhaben.id == "oben", "die obere Kachel der Zelle")
        let vorher = Schreibende.ausstehend.count
        let (aufbau, _) = try tippen(stand, Farbwelt.ton(planung.klassen[0].farbe), speicher: speicher)
        defer { Schreibende.abschliessen() }
        #expect(Schreibende.ausstehend.count == vorher + 1, "das Feld ist offen und angemeldet")
        if ueberDieAuswahl {
            speicher.auswahl = ["oben"]
            speicher.auswahlReihen(nachOben: false)   // ⌥⌘↓ und der Menübefehl
        } else {
            speicher.reihen("oben", nachOben: false)   // „Nach unten“ im Kontextmenü
        }
        let eintraege = try #require(speicher.planung?.eintraege)
        #expect(eintraege.map(\.id) == ["unten", "oben"], "die Vorhaben haben den Platz getauscht — \(eintraege.map(\.id))")
        #expect(eintraege.first { $0.id == "oben" }?.titel == "Neuer Titel",
                "der getippte Titel gilt am geschobenen Vorhaben — \(eintraege.map(\.titel))")
        #expect(eintraege.first { $0.id == "unten" }?.titel == "Zahlensysteme", "das andere Vorhaben behält seinen Titel")
        #expect(aufbau.gesetzt == ["oben=Neuer Titel"], "einmal übergeben — \(aufbau.gesetzt)")
        #expect(aufbau.reihenfolge == ["oben,unten"], "übergeben, ehe die Vorhaben den Platz tauschten — \(aufbau.reihenfolge)")
        #expect(Schreibende.ausstehend.count == vorher, "danach ist nichts mehr vorgemerkt")
    }

    // Ein Blatt, das sich über dem Raster öffnet, nahm dem Titelfeld die Schreibmarke nicht: Das Feld stand darunter weiter.
    // Stellte eine Handlung des Blatts dann Vorhaben um, bekam die Kachel ein anderes Vorhaben und verwarf das Getippte (in
    // ⌘K eine Klasse über eine gleich hohe Zeile schieben: am Fenster gemessen und von Hand bestätigt am 20.12.2026). Darum
    // gilt der getippte Titel, sobald sich ein Blatt öffnet, wie bei den anderen Handlungen (E2232).
    private func zweiKlassen() throws -> Planung {
        var planung = Planung.leer(titel: "Raster", start: try #require(Tag(iso: "2026-08-10")),
                                   wochen: 6, basis: "",
                                   klassen: Standardkurse.aufbauen([("K8a", "Chemie"), ("K8b", "Chemie")]),
                                   fachfarben: [:])
        try #require(planung.klassen.count >= 2 && planung.unterrichtszeilen >= 2, "zwei Unterrichtszeilen")
        planung.eintraege = [
            Vorhaben(id: "in-a", klasseId: planung.klassen[0].id, woche: 1, titel: "Bits und Bytes", text: "", erledigt: false,
                     materialien: [], links: []),
            Vorhaben(id: "in-b", klasseId: planung.klassen[1].id, woche: 1, titel: "Schleifen", text: "", erledigt: false,
                     materialien: [], links: []),
        ]
        return planung
    }

    @Test("E2232: Öffnet sich ein Blatt über dem Raster, gilt zuerst der getippte Titel — unter dem Blatt steht kein Feld mehr",
          arguments: [Dialogfenster.klassen, .ferien, .pruefungen, .einstellungen, .heute, .hilfe])
    func blattOeffnenUebernimmtZuerst(_ blatt: Dialogfenster) throws {
        let planung = try zweiKlassen()
        let speicher = Planungsspeicher(vorschau: planung)
        let stand = try #require(Rasterdaten(planung, stand: 1, breite: 280).kacheln(zeile: 0, woche: 1).first)
        #expect(stand.vorhaben.id == "in-a", "die Kachel der ersten Zeile")
        let vorher = Schreibende.ausstehend.count
        let (aufbau, _) = try tippen(stand, Farbwelt.ton(planung.klassen[0].farbe), speicher: speicher)
        defer { Schreibende.abschliessen() }
        #expect(aufbau.gesetzt.isEmpty && Schreibende.ausstehend.count == vorher + 1, "das Feld ist offen und angemeldet")
        speicher.offenerDialog = blatt
        #expect(speicher.offenerDialog == blatt, "das Blatt ist offen")
        #expect(aufbau.gesetzt == ["in-a=Neuer Titel"], "einmal übergeben, als das Blatt aufging — \(aufbau.gesetzt)")
        #expect(speicher.planung?.eintraege.first { $0.id == "in-a" }?.titel == "Neuer Titel",
                "der getippte Titel steht in der Planung — \(speicher.planung?.eintraege.map(\.titel) ?? [])")
        #expect(Schreibende.ausstehend.count == vorher, "unter dem Blatt ist nichts mehr vorgemerkt")
    }

    @Test("D108-01: In ⌘K eine Klasse verschieben, während darunter ein Titel getippt war — der Titel gilt, ehe die Zeilen tauschen (E2232)")
    func klasseVerschiebenUnterDemBlatt() throws {
        let planung = try zweiKlassen()
        let speicher = Planungsspeicher(vorschau: planung)
        let stand = try #require(Rasterdaten(planung, stand: 1, breite: 280).kacheln(zeile: 0, woche: 1).first)
        let (aufbau, _) = try tippen(stand, Farbwelt.ton(planung.klassen[0].farbe), speicher: speicher)
        defer { Schreibende.abschliessen() }
        speicher.offenerDialog = .klassen
        // Das Neubelegen der Kachel stellt die Prüfung nicht nach (das misst VK16 am Fenster). Sie hält fest, dass übergeben
        // ist, ehe die Zeilen tauschen (D108-15).
        #expect(aufbau.gesetzt == ["in-a=Neuer Titel"], "übergeben, als ⌘K aufging, vor dem Tausch — \(aufbau.gesetzt)")
        speicher.klassenTauschen(0, 1)
        let danach = try #require(speicher.planung)
        #expect(danach.klassen.prefix(2).map(\.name) == ["K8b", "K8a"], "die Zeilen haben getauscht — \(danach.klassen.map(\.name))")
        #expect(danach.eintraege.first { $0.id == "in-a" }?.titel == "Neuer Titel",
                "der getippte Titel gilt an seinem Vorhaben — \(danach.eintraege.map(\.titel))")
        #expect(danach.eintraege.first { $0.id == "in-b" }?.titel == "Schleifen", "das Vorhaben der anderen Klasse behält seinen Titel")
        #expect(aufbau.gesetzt == ["in-a=Neuer Titel"], "nur einmal übergeben — \(aufbau.gesetzt)")
    }

    // In der App löst ein Blatt ein anderes über `dialogOeffnen` ab: erst ohne Blatt, dann das zweite. Dabei läuft der Abschluss
    // (D108-11). Hier geprüft ist die unmittelbare Zuweisung.
    @Test("E2232: Übernommen wird, wenn sich ein Blatt über dem Hauptfenster öffnet — nicht, wenn eines schließt oder unmittelbar ersetzt wird")
    func nurBeimOeffnenEinesBlatts() throws {
        let speicher = Planungsspeicher(vorschau: try zweiKlassen())
        speicher.offenerDialog = .einstellungen
        let feld = UUID()
        var uebernommen = 0
        // Wie ein Feld des offenen Blatts.
        Schreibende.vormerken(feld) { uebernommen += 1 }
        defer { Schreibende.vormerken(feld, nil) }
        speicher.offenerDialog = .hilfe
        #expect(uebernommen == 0, "ein unmittelbar ersetztes Blatt übernimmt nichts — \(uebernommen)")
        speicher.offenerDialog = nil
        #expect(uebernommen == 0, "das Schließen übernimmt an dieser Stelle nichts — \(uebernommen)")
        speicher.offenerDialog = .klassen
        #expect(uebernommen == 1, "das Öffnen über dem Hauptfenster übernimmt einmal — \(uebernommen)")
    }

    // Das Vorhaben-Blatt öffnet über eine eigene Stelle, nicht über die der anderen Blätter: Das Titelfeld einer Kachel blieb
    // darunter offen und wurde erst beim Schließen des Blatts übernommen. Nun gilt der getippte Titel auch hier, sobald das
    // Blatt aufgeht, und zwar bevor es seinen Entwurf baut: Das Blatt derselben Kachel zeigt den getippten Titel (E2236).
    enum Vorhabenweg: String, CaseIterable {
        case neues = "⌘T „Neues Vorhaben …“", leereZelle = "leere Zelle", dieselbeKachel = "dieselbe Kachel öffnen"
    }

    @Test("E2236: Öffnet sich das Vorhaben-Blatt über dem Raster, gilt zuerst der getippte Titel — auch im Blatt derselben Kachel",
          arguments: Vorhabenweg.allCases)
    func vorhabenblattUebernimmtZuerst(_ weg: Vorhabenweg) throws {
        let planung = try zweiKlassen()
        let speicher = Planungsspeicher(vorschau: planung)
        let stand = try #require(Rasterdaten(planung, stand: 1, breite: 280).kacheln(zeile: 0, woche: 1).first)
        #expect(stand.vorhaben.id == "in-a", "die Kachel der ersten Zeile")
        let vorher = Schreibende.ausstehend.count
        let (aufbau, _) = try tippen(stand, Farbwelt.ton(planung.klassen[0].farbe), speicher: speicher)
        defer { Schreibende.abschliessen(); speicher.vorhabenDialog = nil }
        #expect(aufbau.gesetzt.isEmpty && Schreibende.ausstehend.count == vorher + 1, "das Feld ist offen und angemeldet")
        switch weg {
        case .neues: speicher.vorhabenOeffnen(woche: 1)
        case .leereZelle: speicher.vorhabenOeffnen(klasse: planung.klassen[1].id, woche: 3)
        case .dieselbeKachel: speicher.vorhabenOeffnen(id: "in-a")
        }
        let entwurf = try #require(speicher.vorhabenDialog, "\(weg.rawValue): das Vorhaben-Blatt ist offen")
        #expect(aufbau.gesetzt == ["in-a=Neuer Titel"], "\(weg.rawValue): einmal übergeben, als das Blatt aufging — \(aufbau.gesetzt)")
        #expect(speicher.planung?.eintraege.first { $0.id == "in-a" }?.titel == "Neuer Titel",
                "\(weg.rawValue): der getippte Titel steht in der Planung — \(speicher.planung?.eintraege.map(\.titel) ?? [])")
        #expect(Schreibende.ausstehend.count == vorher, "\(weg.rawValue): unter dem Blatt ist nichts mehr vorgemerkt")
        if weg == .dieselbeKachel {
            #expect(entwurf.titel == "Neuer Titel", "das Blatt derselben Kachel zeigt den getippten Titel — „\(entwurf.titel)“")
        } else {
            #expect(entwurf.titel.isEmpty, "\(weg.rawValue): das neue Vorhaben beginnt leer — „\(entwurf.titel)“")
        }
    }

    // Wie bei den anderen Blättern nur beim Öffnen über dem Hauptfenster (E2232): Ist schon ein Blatt offen, gehören stehende
    // Einträge diesem Blatt. In der App sind ⌘T und das Raster dann ohnehin gesperrt.
    @Test("E2236: Das Vorhaben-Blatt übernimmt nur, wenn noch kein Blatt offen ist",
          arguments: [false, true])
    func vorhabenblattNurOhneOffenesBlatt(ueberVorhabenblatt: Bool) throws {
        let planung = try zweiKlassen()
        let speicher = Planungsspeicher(vorschau: planung)
        if ueberVorhabenblatt { speicher.vorhabenOeffnen(id: "in-b") } else { speicher.offenerDialog = .einstellungen }
        defer { speicher.vorhabenDialog = nil; speicher.offenerDialog = nil }
        let feld = UUID()
        var uebernommen = 0
        // Wie ein Feld des offenen Blatts.
        Schreibende.vormerken(feld) { uebernommen += 1 }
        defer { Schreibende.vormerken(feld, nil) }
        speicher.vorhabenOeffnen(id: "in-a")
        #expect(uebernommen == 0, "über einem offenen Blatt übernimmt das Öffnen nichts — \(uebernommen)")
        speicher.vorhabenDialog = nil
        speicher.offenerDialog = nil
        speicher.vorhabenOeffnen(woche: 1)
        #expect(uebernommen == 1, "über dem Hauptfenster übernimmt das Öffnen einmal — \(uebernommen)")
    }

    // Der Abschluss steht in `vorhabenOeffnen`, nicht am Zustand `vorhabenDialog`. Er trägt nur, solange in der App nichts
    // anderes dem Vorhaben-Blatt einen Entwurf gibt. Die Prüfstände setzen `vorhabenDialog` unmittelbar und sind ausgenommen
    // (D108-19). Die drei gesperrten Dateien liest diese Prüfung nicht (D108-20).
    private static let pruefstaende: Set<String> = ["App/Dialogprobe.swift", "App/Widerrufprobe.swift", "App/Lernendenprobe.swift",
                                                    "App/Klickproben.swift", "App/Klickmessung.swift", "App/Eingabemessung.swift"]
    private static let ungelesen: Set<String> = ["Tresor.swift", "Uebergang.swift", "Planungsspeicher+Verschluesselung.swift"]

    @Test("E2236: Außer den Prüfständen gibt in den gelesenen Quellen nur `vorhabenOeffnen` dem Vorhaben-Blatt einen Entwurf, und davor wird abgeschlossen")
    func vorhabenblattHatEineStelle() throws {
        let ordner = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung", directoryHint: .isDirectory)
        let wurzel = ordner.standardizedFileURL.path + "/"
        let gang = try #require(FileManager.default.enumerator(at: ordner, includingPropertiesForKeys: nil))
        let zuweisung = try NSRegularExpression(pattern: #"\bvorhabenDialog\s*=(?!=)(?!\s*nil\b)"#)
        var fundorte: [String: Int] = [:]
        var blaetter: [String: Int] = [:]
        var gelesen = 0
        for case let datei as URL in gang where datei.pathExtension == "swift" && !Self.ungelesen.contains(datei.lastPathComponent) {
            let pfad = String(datei.standardizedFileURL.path.dropFirst(wurzel.count))
            guard !Self.pruefstaende.contains(pfad) else { continue }
            let text = HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8))
            gelesen += 1
            let zahl = zuweisung.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
            if zahl > 0 { fundorte[pfad] = zahl }
            // Ein zweites Blatt mit dem Vorhaben-Blatt an einem anderen Zustand ginge an der Stelle vorbei (D108-21).
            let blatt = text.components(separatedBy: "VorhabenDialog(").count - 1
            if blatt > 0 { blaetter[pfad] = blatt }
        }
        try #require(gelesen > 100, "die Quellen gefunden — \(gelesen) Dateien")
        #expect(fundorte == ["Speicher/Planungsspeicher+Vorhaben.swift": 2],
                "einen Entwurf bekommt das Vorhaben-Blatt nur hier — \(fundorte.sorted { $0.key < $1.key })")
        #expect(blaetter == ["Oberflaeche/Hauptansicht.swift": 1],
                "das Vorhaben-Blatt entsteht an einer Stelle, am Zustand `vorhabenDialog` — \(blaetter.sorted { $0.key < $1.key })")
        // Vor jeder Verzweigung, damit jeder Zweig (⌘T, leere Zelle, ein vorhandenes Vorhaben) den Abschluss sieht (D108-21).
        let text = try Self.quelle("Speicher/Planungsspeicher+Vorhaben.swift")
        let kopf = try #require(text.range(of: "func vorhabenOeffnen("), "die Funktion gefunden")
        let zweige = try #require(text.range(of: "guard let p = planung else {", range: kopf.upperBound..<text.endIndex))
        #expect(text[kopf.upperBound..<zweige.lowerBound].contains("Schreibende.abschliessen()"),
                "in `vorhabenOeffnen` wird abgeschlossen, ehe die Funktion die Planung liest und verzweigt")
    }

    // Ein Rechtsklick nimmt dem Titelfeld die Schreibmarke nicht (gemessen am Fenster, 20.12.2026): Das Menü ging auf, der
    // getippte Titel stand noch im Feld. „Öffnen“ zeigte dann das Blatt mit dem alten Titel, und „Übernehmen“ dort überschrieb
    // den getippten. Darum übernehmen die beiden Kontextmenüs des Rasters zuerst, wie die anderen Handlungen (E2226).
    private func zelleMitZwei() throws -> (planung: Planung, daten: Rasterdaten, ton: Farbton) {
        var planung = Planung.leer(titel: "Raster", start: try #require(Tag(iso: "2026-08-10")),
                                   wochen: 6, basis: "",
                                   klassen: Standardkurse.aufbauen([("K8b", "Chemie")]),
                                   fachfarben: [:])
        let klasse = try #require(planung.klassen.first?.id)
        planung.eintraege = [
            Vorhaben(id: "oben", klasseId: klasse, woche: 1, titel: "Bits und Bytes", text: "", erledigt: false,
                     materialien: [], links: []),
            Vorhaben(id: "unten", klasseId: klasse, woche: 1, titel: "Zahlensysteme", text: "", erledigt: false,
                     materialien: [], links: []),
        ]
        return (planung, Rasterdaten(planung, stand: 1, breite: 280), Farbwelt.ton(planung.klassen[0].farbe))
    }

    private func rechtsklick(_ fenster: NSWindow) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: NSPoint(x: 30, y: 30), modifierFlags: [],
                                        timestamp: 0, windowNumber: fenster.windowNumber, context: nil, eventNumber: 0,
                                        clickCount: 1, pressure: 1))
    }

    @Test("E2226: Das Kontextmenü der Kachel übernimmt zuerst den getippten Titel — das Menü und alles dahinter sehen ihn schon")
    func kontextmenueDerKachelUebernimmtZuerst() throws {
        let (planung, daten, ton) = try zelleMitZwei()
        let speicher = Planungsspeicher(vorschau: planung)
        let stand = try #require(daten.kacheln(zeile: 0, woche: 1).first)
        let vorher = Schreibende.ausstehend.count
        let (aufbau, _) = try tippen(stand, ton, speicher: speicher) { aufbau in
            aufbau.griffe.menue = { [unowned aufbau] id, _, _ in
                aufbau.notiert.append("Menü: " + (speicher.planung?.eintraege.first { $0.id == id }?.titel ?? "–"))
                return NSMenu(title: "Kachel")
            }
        }
        defer { Schreibende.abschliessen() }
        #expect(Schreibende.ausstehend.count == vorher + 1, "Vorbedingung: das Feld ist offen und angemeldet")
        let menue = aufbau.kachel.menu(for: try rechtsklick(aufbau.fenster))
        #expect(menue?.title == "Kachel", "das Menü kommt")
        #expect(aufbau.notiert == ["Menü: Neuer Titel"], "erst übernommen, dann das Menü gebaut — \(aufbau.notiert)")
        #expect(aufbau.gesetzt == ["oben=Neuer Titel"], "einmal übergeben — \(aufbau.gesetzt)")
        #expect(Schreibende.ausstehend.count == vorher, "danach ist nichts mehr vorgemerkt")
    }

    @Test("E2226: Auch das Kontextmenü einer Zelle übernimmt zuerst — „Hier einfügen“ und „Vorhaben anlegen“ treffen den frischen Stand")
    func kontextmenueDerZelleUebernimmtZuerst() throws {
        let (planung, daten, ton) = try zelleMitZwei()
        let speicher = Planungsspeicher(vorschau: planung)
        let stand = try #require(daten.kacheln(zeile: 0, woche: 1).first)
        let vorher = Schreibende.ausstehend.count
        let (aufbau, _) = try tippen(stand, ton, speicher: speicher)
        defer { Schreibende.abschliessen() }
        let zelle = Zellenkoerper(frame: NSRect(x: 0, y: 0, width: 280, height: 120))
        var griffe = Zellenkoerper.Griffe()
        griffe.zelleAnwaehlen = { [unowned aufbau] _, _ in aufbau.notiert.append("angewählt nach \(aufbau.gesetzt.count)") }
        griffe.zellenmenue = { [unowned aufbau] _, _ in
            aufbau.notiert.append("Menü: " + (speicher.planung?.eintraege.first { $0.id == "oben" }?.titel ?? "–"))
            return NSMenu(title: "Zelle")
        }
        zelle.setzen(daten: daten, zeile: 0, woche: 3, angewaehlt: false, auswahl: [], treffer: nil, griffe: griffe)
        #expect(Schreibende.ausstehend.count == vorher + 1, "Vorbedingung: das Feld der Kachel ist offen und angemeldet")
        let menue = zelle.menu(for: try rechtsklick(aufbau.fenster))
        #expect(menue?.title == "Zelle", "das Menü kommt")
        #expect(aufbau.notiert == ["angewählt nach 1", "Menü: Neuer Titel"],
                "erst übernommen, dann angewählt und das Menü gebaut — \(aufbau.notiert)")
        #expect(aufbau.gesetzt == ["oben=Neuer Titel"], "einmal übergeben — \(aufbau.gesetzt)")
        #expect(Schreibende.ausstehend.count == vorher, "danach ist nichts mehr vorgemerkt")
    }

    // Das Menü der Zelle hat zwei Eingänge, die Maus und VoiceOver (VO-Umschalt-M). Beide gehen durch dieselbe Stelle; der
    // zweite öffnet das Menü selbst und lässt sich hier nicht aufrufen.
    @Test("E2226: Jedes der beiden Kontextmenüs des Rasters wird an genau einer Stelle gebaut, und davor wird abgeschlossen",
          arguments: [("Raster/Kachelansicht.swift", "griffe.menue("), ("Raster/Zellenansicht.swift", "griffe.zellenmenue(")])
    func kontextmenueHatEineStelle(datei: String, aufruf: String) throws {
        let text = try Self.quelle(datei)
        let teile = text.components(separatedBy: aufruf)
        try #require(teile.count == 2, "\(datei): „\(aufruf)“ steht \(teile.count - 1)-mal")
        let davor = teile[0]
        let kopf = try #require(davor.range(of: "func ", options: .backwards), "\(datei): Funktion gefunden")
        #expect(davor[kopf.lowerBound...].contains("Schreibende.abschliessen()"), "\(datei): vor „\(aufruf)“ wird abgeschlossen")
    }

    // Der Namensvorschlag des Sichern-Dialogs kam aus der gereichten Kopie der Planung. Lief gerade ein Entpreller mit dem
    // Titel der Planung, schlug der Dialog den alten Namen vor, während die Datei den neuen Titel trug (R108-06, E2229).
    @Test("E2229: „Als PDF sichern“ schlägt den Namen aus dem frischen Stand vor, wie das Drucken ihn als Titel des Auftrags nimmt",
          arguments: [false, true])
    func pdfNameAusFrischemStand(ueberEntpreller: Bool) throws {
        let alt = Planung.leer(titel: "Alter Titel", start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                               klassen: Standardkurse.aufbauen([("K8b", "Chemie")]), fachfarben: [:])
        let speicher = Planungsspeicher(vorschau: alt)
        let feld = UUID()
        let entpreller = Entpreller()
        defer { Schreibende.vormerken(feld, nil); entpreller.abbrechen() }
        if ueberEntpreller {
            entpreller.nach(60_000) { speicher.titelSetzen("Neuer Titel") }
        } else {
            Schreibende.vormerken(feld) { speicher.titelSetzen("Neuer Titel") }
        }
        let stand = Drucken.frischerStand(alt, speicher: speicher)
        #expect(stand.titel == "Neuer Titel", "der Stand für Blatt, Datei und Namen: \(stand.titel)")
        #expect(speicher.planung?.titel == "Neuer Titel", "der Titel gilt schon — \(speicher.planung?.titel ?? "–")")
        let text = try Self.quelle("Dienste/Drucken.swift")
        let kopf = try #require(text.range(of: "static func alsPDFSichern(_ planung: Planung, speicher: Planungsspeicher) {"))
        let dialog = try #require(text.range(of: "Dialogort.zeigen(dialog)", range: kopf.upperBound..<text.endIndex))
        let davor = text[kopf.upperBound..<dialog.lowerBound]
        #expect(davor.contains("let name = Planungsdatei.exportName(titel: frischerStand(planung, speicher: speicher).titel, endung: \"pdf\")")
                && davor.contains("dialog.nameFieldStringValue = name"), "der Dialog schlägt den Namen aus diesem Stand vor")
    }

    /// Der Quelltext ohne Kommentare und mit zusammengezogenem Leerraum, wie in `UebernehmenMitOffenerEingabePruefungen`.
    private static func quelle(_ pfad: String) throws -> String {
        let datei = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung/" + pfad)
        return HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // Drucken und Sichern arbeiten mit dem Stand der Planung. Steht im Raster noch ein getippter Titel, trügen Blatt und
    // Datei sonst den alten (E2220). Am Fenster lässt sich das nicht messen: Der Prüfstand öffnet keinen Dialog des
    // Systems aus eigenem Antrieb. Darum hier die Verdrahtung am Quelltext, dazu eine Handprobe.
    @Test("E2220: Drucken, „Als PDF sichern“ und „Als JSON sichern“ schließen ab, ehe sie die Planung lesen oder ihren Dialog zeigen",
          arguments: [
              ("Dienste/Drucken.swift", "static func frischerStand(_ planung: Planung, speicher: Planungsspeicher) -> Planung {",
               "return speicher.planung ?? planung", "Schreibende.abschliessen()"),
              ("Dienste/Drucken.swift", "static func drucken(_ planung: Planung, speicher: Planungsspeicher) {",
               "Druckblatt(", "let aktuell = frischerStand(planung, speicher: speicher)"),
              ("Dienste/Drucken.swift", "static func alsPDFSichern(_ planung: Planung, speicher: Planungsspeicher) {",
               "Dialogort.zeigen(dialog)", "frischerStand(planung, speicher: speicher)"),
              ("Speicher/Planungsspeicher+Dateien.swift", "private func exportSchreiben(klartext: Bool) {",
               "Systemzugriff.zielWaehlen(", "Schreibende.abschliessen()"),
          ])
    func ausgabeSchliesstAb(datei: String, kopf: String, bis: String, was: String) throws {
        let text = try Self.quelle(datei)
        let anfang = try #require(text.range(of: kopf), "\(datei): Funktion gefunden")
        let ende = try #require(text.range(of: bis, range: anfang.upperBound..<text.endIndex), "\(datei): „\(bis)“ gefunden")
        #expect(text[anfang.upperBound..<ende.lowerBound].contains(was),
                "\(datei): \(kopf.prefix(40)) … hat vor „\(bis)“ „\(was)“")
    }

    @Test("F105-02: Die Vormerkung des Namens am Tisch geht mit der Fläche — freigegeben während des Umbenennens bleibt nichts im Verzeichnis")
    func flaecheGibtVormerkungFrei() throws {
        let plan = Sitzplan.anordnen(klasseId: "k-1", namen: ["Ada", "Alan"])
        let tisch = try #require(plan.tische.first)
        let vorher = Schreibende.ausstehend.count
        weak var schwach: Sitzplanansicht?
        var angemeldet = 0
        autoreleasepool {
            // Ohne Fenster, wie beim Schließen aus dem Programm: Das Feld wird nicht verlassen, die Fläche geht.
            let ansicht = Sitzplanansicht(plan: plan, ton: Farbwelt.ton(0))
            schwach = ansicht
            ansicht.umbenennenBeginnen(tisch.id)
            angemeldet = Schreibende.ausstehend.count - vorher
        }
        try #require(schwach == nil, "Vorbedingung: die Fläche ist freigegeben")
        #expect(angemeldet == 1, "Vorbedingung: während des Umbenennens angemeldet — \(angemeldet)")
        #expect(Schreibende.ausstehend.count == vorher, "nichts bleibt vorgemerkt — \(Schreibende.ausstehend.count - vorher)")
    }
}
