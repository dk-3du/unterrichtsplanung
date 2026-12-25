// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

/// Was ein Abschluss zählt oder die Prüfung umstellt.
@MainActor
private final class Lage {
    var geaendert = true
    var bogen = false
    /// Das Alert hängt noch, obwohl die Antwort gefallen ist.
    var haengt = false
    var beendet = 0
    var gruende: [String] = []
    var ablage: URL?
}

// ── ⌘Q mit ungesicherten Änderungen im Vorhaben-Blatt oder im Sitzplan-Editor (A105-01, E2122) ───────────
// Was bei „Abbrechen“ fragt, fragt auch bei ⌘Q, mit denselben Sätzen. Den Entwurf hält das Blatt; hier reicht die Prüfung
// herein, ob er geändert ist, wie es das Blatt beim Erscheinen tut. Dass die Blätter es wirklich tun, misst die
// Widerrufprobe am Fenster.

@Suite("Beenden mit ungesicherten Änderungen im Vorhaben-Blatt oder im Sitzplan-Editor (A105-01)")
@MainActor
struct BeendenMitEntwurfPruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    enum Blatt: String, CaseIterable, Sendable {
        case vorhaben, sitzplan

        var ort: Rueckfrageort { self == .vorhaben ? .vorhaben : .sitzplan }
        var frage: String {
            self == .vorhaben ? "Die Änderungen an diesem Vorhaben verwerfen?" : "Die Änderungen am Sitzplan verwerfen?"
        }
    }

    private static let blattgrund = "Ein Blatt ließ sich nicht schließen; das Beenden wurde abgelehnt."
    private static let wartegrund = "Eine Rückfrage steht; das Beenden wartet auf eine Antwort."

    /// Ein Speicher im Klartext mit offenem Blatt. Ein Alert hängt wie an AppKit nur, wenn der Ort der Frage zu sehen ist;
    /// `lage.bogen` stellt einen Dialog des Systems am Blatt nach.
    private func speicher(_ name: String, _ blatt: Blatt, _ lage: Lage) throws -> (Planungsspeicher, Stelluhr) {
        let ablage = URL.temporaryDirectory
            .appending(component: "a105-\(name)-\(blatt.rawValue)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ablage, withIntermediateDirectories: true)
        lage.ablage = ablage
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        var p = Planung.leer(titel: "Schuljahr 2026/27", start: try #require(Tag(iso: "2026-08-03")), wochen: 10,
                             basis: "", klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        p.farbenVervollstaendigen()
        s.planung = p
        s.jetztSichern()
        s.bogenSichtbar = { lage.bogen }
        s.rueckfrageSichtbar = { [weak s] in
            guard let s, let frage = s.rueckfrage else { return false }
            return s.ortAngezeigt(frage.ort)
        }
        s.appBeenden = { lage.beendet += 1 }
        s.beendenAbgelehnt = { lage.gruende.append($0) }
        let uhr = Stelluhr()
        s.takt = uhr
        try oeffnen(s, blatt, lage)
        return (s, uhr)
    }

    /// Das Blatt öffnet und reicht herein, ob sein Entwurf geändert ist.
    private func oeffnen(_ s: Planungsspeicher, _ blatt: Blatt, _ lage: Lage) throws {
        let klasse = try #require(s.planung?.klassen.first).id
        switch blatt {
        case .vorhaben:
            s.vorhabenDialog = VorhabenEntwurf(klasseId: klasse, woche: 1)
            s.vorhabenblattVeraendert = { lage.geaendert }
        case .sitzplan:
            s.sitzplanOeffnen(klasse: klasse)
            s.sitzplanblattUebernimmt(veraendert: { lage.geaendert }) { _ in }
        }
    }

    private func steht(_ s: Planungsspeicher, _ blatt: Blatt) -> Bool {
        blatt == .vorhaben ? s.vorhabenDialog != nil : s.offenerDialog == .sitzplan && s.sitzplanblattOffen
    }

    private func aufraeumen(_ lage: Lage, _ uhr: Stelluhr) {
        uhr.abraeumen()
        if let ablage = lage.ablage { try? FileManager.default.removeItem(at: ablage) }
    }

    @Test("⌘Q fragt am geänderten Blatt wie „Abbrechen“: „Weiter bearbeiten“ lässt alles stehen, „Verwerfen“ beendet (A105-01)",
          arguments: Blatt.allCases)
    func beendenFragt(_ blatt: Blatt) async throws {
        let lage = Lage()
        let (s, uhr) = try speicher("fragt", blatt, lage)
        defer { aufraeumen(lage, uhr) }
        s.beenden()
        let frage = try #require(s.rueckfrage, "die Frage steht")
        #expect(frage.text == blatt.frage && frage.ort == blatt.ort && frage.bestaetigung == "Verwerfen" && frage.gefahr
                && frage.ablehnung == "Weiter bearbeiten" && frage.weitere == nil, Comment(rawValue: frage.text))
        #expect(steht(s, blatt) && lage.beendet == 0 && !s.beendetGleich && !s.nachwahlVerschoben,
                "das Blatt bleibt, nichts ist beendet")
        // Ein zweites ⌘Q legt keine zweite Frage darüber (E315).
        s.beenden()
        #expect(s.rueckfrage?.id == frage.id && s.wartendeRueckfragen.isEmpty && lage.beendet == 0)
        s.rueckfrageBeantworten(false)
        await uhr.vorruecken(um: .seconds(2))
        #expect(steht(s, blatt) && s.rueckfrage == nil && lage.beendet == 0, "„Weiter bearbeiten“: Das Blatt steht, die App bleibt")

        s.beenden()
        #expect(s.rueckfrage?.text == blatt.frage, "das nächste ⌘Q fragt wieder")
        s.rueckfrageBeantworten(true)
        #expect(steht(s, blatt) && lage.beendet == 0, "im Klick noch nicht")
        let gegangen = await uhr.vorruecken(bis: { lage.beendet == 1 }, hoechstens: .seconds(2))
        await uhr.vorruecken(um: .seconds(1))
        #expect(gegangen && lage.beendet == 1 && s.rueckfrage == nil && !steht(s, blatt),
                "„Verwerfen“: Das Blatt geht zu, die App endet — gerufen \(lage.beendet)")
    }

    @Test("Ohne ungesicherte Änderungen endet die App wie bisher, ohne Frage und ohne Ton (A105-01)", arguments: Blatt.allCases)
    func ohneAenderungKeineFrage(_ blatt: Blatt) async throws {
        let lage = Lage()
        lage.geaendert = false
        let (s, uhr) = try speicher("ohne", blatt, lage)
        defer { aufraeumen(lage, uhr) }
        // Auch mit einem Dialog des Systems am Blatt, wie gemessen am 13.12.2026.
        lage.bogen = true
        let toene = s.systemtoene
        s.beenden()
        let gegangen = await uhr.vorruecken(bis: { lage.beendet == 1 }, hoechstens: .seconds(2))
        #expect(gegangen && s.rueckfrage == nil && s.wartendeRueckfragen.isEmpty && s.systemtoene == toene,
                "keine Frage, kein Ton — gerufen \(lage.beendet), Töne \(s.systemtoene - toene)")
    }

    @Test("Hängt am geänderten Blatt ein Dialog des Systems, prallt ⌘Q mit Ton ab: keine verdeckte Frage, nichts geht verloren (A105-01)",
          arguments: Blatt.allCases)
    func amDialogDesSystems(_ blatt: Blatt) async throws {
        let lage = Lage()
        let (s, uhr) = try speicher("bogen", blatt, lage)
        defer { aufraeumen(lage, uhr) }
        lage.bogen = true
        let toene = s.systemtoene
        s.beenden()
        #expect(s.systemtoene == toene + 1 && lage.gruende == [Self.blattgrund], Comment(rawValue: lage.gruende.joined(separator: " | ")))
        await uhr.vorruecken(um: .seconds(2))
        #expect(steht(s, blatt) && s.rueckfrage == nil && s.wartendeRueckfragen.isEmpty && lage.beendet == 0
                && !s.nachwahlVerschoben, "das Blatt steht, keine Frage wartet, die Nachwahl ist nicht verschoben")
        // Ist der Dialog zu, fragt das nächste ⌘Q am Blatt.
        lage.bogen = false
        s.beenden()
        #expect(s.rueckfrage?.text == blatt.frage)
    }

    @Test("Steht über dem geänderten Vorhaben das Blatt „Materialien von 3ducation.org“, prallt ⌘Q mit Ton ab (A105-01)")
    func amMaterialblatt() async throws {
        let lage = Lage()
        let (s, uhr) = try speicher("material", .vorhaben, lage)
        defer { aufraeumen(lage, uhr) }
        s.materialblattOffen = true
        let toene = s.systemtoene
        s.beenden()
        await uhr.vorruecken(um: .seconds(2))
        #expect(s.systemtoene == toene + 1 && s.rueckfrage == nil && s.wartendeRueckfragen.isEmpty && lage.beendet == 0
                && s.vorhabenDialog != nil && s.materialblattOffen, "beide Blätter stehen, keine Frage wartet")
    }

    @Test("Kommt nach „Verwerfen“ eine andere Frage dazwischen, entfällt dieses Beenden, und das nächste ⌘Q fragt wieder (A105-01)",
          arguments: Blatt.allCases)
    func andereFrageDazwischen(_ blatt: Blatt) async throws {
        let lage = Lage()
        let (s, uhr) = try speicher("dazwischen", blatt, lage)
        defer { aufraeumen(lage, uhr) }
        s.beenden()
        s.rueckfrageBeantworten(true)
        s.fragen("Eine andere Frage des Blatts", bestaetigung: "Ja", ort: blatt.ort) {}
        await uhr.vorruecken(um: .seconds(2))
        #expect(steht(s, blatt) && lage.beendet == 0 && s.rueckfrage?.text == "Eine andere Frage des Blatts",
                "die andere Frage gilt, das Blatt steht mit seinem Entwurf")
        s.rueckfrageBeantworten(false)
        s.beenden()
        #expect(s.rueckfrage?.text == blatt.frage, "wieder gefragt — \(s.rueckfrage?.text ?? "keine Frage")")
    }

    @Test("Prallt das Beenden nach „Verwerfen“ doch ab, gilt die Antwort nur für dieses eine Beenden (A105-01)",
          arguments: Blatt.allCases)
    func antwortGiltEinmal(_ blatt: Blatt) async throws {
        let lage = Lage()
        let (s, uhr) = try speicher("einmal", blatt, lage)
        defer { aufraeumen(lage, uhr) }
        s.beenden()
        s.rueckfrageBeantworten(true)
        // In der Wartezeit hängt ein eigenes Alert des Blatts: `beenden()` kehrt an seiner Sperre um.
        let sichtbar = s.rueckfrageSichtbar
        var abgeprallt = false
        s.rueckfrageSichtbar = { [weak s] in
            guard s?.ausstehendeFortsetzungen == 0 else { return sichtbar() }
            abgeprallt = true
            return true
        }
        await uhr.vorruecken(um: .seconds(2))
        #expect(abgeprallt && steht(s, blatt) && lage.beendet == 0, "abgeprallt, das Blatt steht")
        s.rueckfrageSichtbar = sichtbar
        s.beenden()
        #expect(s.rueckfrage?.text == blatt.frage, "das nächste ⌘Q fragt wieder — \(s.rueckfrage?.text ?? "keine Frage")")
    }

    @Test("Mit dem Blatt geht auch, was es über seinen Entwurf meldete: Das nächste Blatt fragt erst nach eigenen Änderungen (A105-01)",
          arguments: Blatt.allCases)
    func meldungGehtMitDemBlatt(_ blatt: Blatt) async throws {
        let lage = Lage()
        let (s, uhr) = try speicher("naechstes", blatt, lage)
        defer { aufraeumen(lage, uhr) }
        s.alleDialogeSchliessen()
        // Das nächste Blatt ist im Kommen und hat noch nichts hereingereicht.
        let klasse = try #require(s.planung?.klassen.first).id
        if blatt == .vorhaben { s.vorhabenDialog = VorhabenEntwurf(klasseId: klasse, woche: 2) } else { s.sitzplanOeffnen(klasse: klasse) }
        s.beenden()
        #expect(s.rueckfrage == nil)
        let gegangen = await uhr.vorruecken(bis: { lage.beendet == 1 }, hoechstens: .seconds(2))
        #expect(gegangen, "ohne eigene Änderungen endet die App")
    }

    @Test("Ein Skript, das beenden will, erfährt, dass eine Rückfrage steht, nicht, dass die Planung sich nicht sichern ließ (A105-01)",
          arguments: Blatt.allCases)
    func grundFuerSkripte(_ blatt: Blatt) throws {
        let lage = Lage()
        let (s, uhr) = try speicher("skript", blatt, lage)
        defer { aufraeumen(lage, uhr) }
        s.beenden()
        try #require(s.rueckfrage != nil, "Vorbedingung: Die Frage steht")
        #expect(s.beendengrundJetzt(wartete: false) == Self.wartegrund, Comment(rawValue: s.beendengrundJetzt(wartete: false)))
        #expect(s.beendengrundJetzt(wartete: true) == Self.wartegrund)
    }

    // ── Was noch im Feld steht (E2126, E2127) ─────────────────────────────

    @Test("Eine Eingabe, die ihr Feld noch nicht übergeben hat, zählt bei ⌘Q mit: Erst gilt sie, dann fragt das Beenden (A105-01, E2126)",
          arguments: Blatt.allCases)
    func offeneEingabeZaehlt(_ blatt: Blatt) async throws {
        let lage = Lage()
        lage.geaendert = false
        let (s, uhr) = try speicher("feld", blatt, lage)
        let feld = UUID()
        defer { aufraeumen(lage, uhr); Schreibende.vormerken(feld, nil) }
        Schreibende.vormerken(feld) { lage.geaendert = true }
        s.beenden()
        #expect(lage.geaendert && s.rueckfrage?.text == blatt.frage && steht(s, blatt) && lage.beendet == 0,
                "übernommen \(lage.geaendert), \(s.rueckfrage?.text ?? "keine Frage")")
        // Weitergetippt, ohne das Feld zu verlassen: Auch beim nächsten ⌘Q zählt, was dann im Feld steht.
        lage.geaendert = false
        s.rueckfrageBeantworten(false)
        s.beenden()
        #expect(lage.geaendert, "nach „Weiter bearbeiten“ wieder übernommen")
    }

    @Test("In Ferien, Prüfungen und ⌘K gilt beim Beenden, was noch im Feld steht (RR106-01, E2176)",
          arguments: [(Dialogfenster.ferien, true), (.pruefungen, true), (.klassen, true)])
    func offeneEingabeBeimBeenden(_ blatt: Dialogfenster, _ gilt: Bool) async throws {
        let lage = Lage()
        let (s, uhr) = try speicher("offen-\(blatt.rawValue)", .vorhaben, lage)
        let feld = UUID()
        defer { aufraeumen(lage, uhr); Schreibende.vormerken(feld, nil) }
        s.alleDialogeSchliessen()
        s.offenerDialog = blatt
        var uebernommen = false
        // Wie ein Feld dieser Blätter: Die Übernahme ändert unmittelbar die Planung, als gemeldeter Schritt.
        Schreibende.vormerken(feld) {
            uebernommen = true
            s.titelSetzen("noch im Feld")
        }
        s.beenden()
        // Gleich gelesen und wieder fort, vor dem ersten Warten: Die Liste gilt für die ganze App, und eine Prüfung, die
        // nebenher an einem Blatt beendet, übernähme den Eintrag.
        #expect(uebernommen == gilt && Schreibende.ausstehend[feld] != nil, "\(blatt.rawValue): übernommen \(uebernommen)")
        Schreibende.vormerken(feld, nil)
        let gegangen = await uhr.vorruecken(bis: { lage.beendet == 1 }, hoechstens: .seconds(2))
        #expect(gegangen && s.rueckfrage == nil)
        // Gesichert, nicht nur gesetzt: Übernommen wird vor dem Sichern des Beendens.
        let datei = Ablage(ordner: try #require(lage.ablage)).datei
        let gelesen = try String(contentsOf: datei, encoding: .utf8)
        #expect(gelesen.contains("noch im Feld") == gilt, "\(blatt.rawValue): auf der Platte")
    }

    // Die Felder der „Einstellungen“ schreiben in das Formular; was dort steht, gilt erst mit „Übernehmen“ (E2176). Das
    // Formular selbst prüft diese Prüfung nicht: Das Feld hier stellt nur nach, dass seine Übernahme nicht in die Planung
    // schreibt. Geprüft ist der Titel, der darunter im Raster noch in seinem Feld steht: Er schreibt unmittelbar in die
    // Planung und gilt beim Beenden wie nach ⏎ (E2212, E2227).
    @Test("„Einstellungen“ offen: Der Titel im Raster darunter gilt beim Beenden und steht auf der Platte (E2227)")
    func einstellungenBeimBeenden() async throws {
        let lage = Lage()
        let (s, uhr) = try speicher("offen-einstellungen", .vorhaben, lage)
        let formularfeld = UUID(), titelfeld = UUID()
        defer { aufraeumen(lage, uhr); Schreibende.vormerken(formularfeld, nil); Schreibende.vormerken(titelfeld, nil) }
        s.alleDialogeSchliessen()
        s.offenerDialog = .einstellungen
        var imFormular = "", titelUebernommen = false
        // Wie ein Feld der Einstellungen: Die Übernahme schreibt in den Entwurf des Blatts.
        Schreibende.vormerken(formularfeld) { imFormular = "nur im Formular" }
        // Wie der Titel einer Kachel im Raster darunter: Die Übernahme ändert unmittelbar die Planung.
        Schreibende.vormerken(titelfeld) {
            titelUebernommen = true
            s.titelSetzen("noch im Feld")
        }
        s.beenden()
        #expect(titelUebernommen, "der Titel darunter ist übernommen")
        Schreibende.vormerken(formularfeld, nil)
        Schreibende.vormerken(titelfeld, nil)
        let gegangen = await uhr.vorruecken(bis: { lage.beendet == 1 }, hoechstens: .seconds(2))
        #expect(gegangen && s.rueckfrage == nil && s.offenerDialog == nil, "das Blatt ist zu, die App endet")
        let gelesen = try String(contentsOf: Ablage(ordner: try #require(lage.ablage)).datei, encoding: .utf8)
        #expect(gelesen.contains("noch im Feld"), "der Titel steht auf der Platte")
        #expect(!gelesen.contains("nur im Formular") && s.planung?.titel == "noch im Feld",
                "aus dem Formular steht nichts in der Planung — im Formular „\(imFormular)“")
    }

    // ⌘W am letzten Fenster beendet die App ohne den Menübefehl: AppKit fragt nur noch, ob es gehen darf. Dem Titelfeld nimmt
    // das Schließen die Schreibmarke nicht (gemessen am Fenster, 20.12.2026). Darum übernimmt auch diese Antwort zuerst (E2226).
    @Test("⌘W am letzten Fenster: Auch die Antwort auf das Beenden-Ereignis übernimmt zuerst, was noch im Feld steht, und sichert es (E2226)")
    func letztesFensterUebernimmt() throws {
        let lage = Lage()
        let (s, uhr) = try speicher("fenster", .vorhaben, lage)
        let feld = UUID()
        defer { aufraeumen(lage, uhr); Schreibende.vormerken(feld, nil) }
        s.alleDialogeSchliessen()
        var uebernommen = 0
        Schreibende.vormerken(feld) {
            uebernommen += 1
            s.titelSetzen("noch im Feld")
        }
        let erlaubt = s.beendenErlauben()
        #expect(uebernommen == 1, "übernommen: \(uebernommen)")
        Schreibende.vormerken(feld, nil)
        #expect(erlaubt && s.rueckfrage == nil, "die App darf gehen, ohne Frage")
        // Gesichert, nicht nur gesetzt: Übernommen wird vor dem Sichern des Beendens.
        let gelesen = try String(contentsOf: Ablage(ordner: try #require(lage.ablage)).datei, encoding: .utf8)
        #expect(gelesen.contains("noch im Feld"), "auf der Platte")
    }

    @Test("Der Sprung aus „Prüfungen“ ins Raster übernimmt, was noch im Feld steht (RR106-02, E2176)")
    func offeneEingabeBeimSprung() throws {
        let lage = Lage()
        let (s, uhr) = try speicher("sprung", .vorhaben, lage)
        let feld = UUID()
        defer { aufraeumen(lage, uhr); Schreibende.vormerken(feld, nil) }
        let klasse = try #require(s.planung?.klassen.first).id
        s.alleDialogeSchliessen()
        var entwurf = VorhabenEntwurf(klasseId: klasse, woche: 1)
        entwurf.titel = "Sprungziel"
        s.vorhabenSichern(entwurf)
        let ziel = try #require(s.planung?.eintraege.first { $0.titel == "Sprungziel" }).id
        s.offenerDialog = .pruefungen
        var uebernommen = false
        Schreibende.vormerken(feld) { uebernommen = true }
        s.zeigeVorhaben(ziel)
        #expect(uebernommen && s.offenerDialog == nil && s.auswahl == [ziel])
    }

    @Test("Ein zweites ⌘Q gleich nach „Verwerfen“ fragt nicht noch einmal (A105-01, E2126)", arguments: Blatt.allCases)
    func zweitesBeendenNachVerwerfen(_ blatt: Blatt) async throws {
        let lage = Lage()
        let (s, uhr) = try speicher("zweites", blatt, lage)
        defer { aufraeumen(lage, uhr) }
        // Wie am Fenster hängt das Alert noch, wenn die Antwort fällt, und blendet dann aus.
        let sichtbar = s.rueckfrageSichtbar
        s.rueckfrageSichtbar = { lage.haengt || sichtbar() }
        s.beenden()
        lage.haengt = true
        s.rueckfrageBeantworten(true)
        lage.haengt = false
        // Bis das Beenden nicht mehr an der Lücke nach der Antwort abprallt.
        let frei = await uhr.vorruecken(bis: { !s.handlungAussteht }, hoechstens: .seconds(2))
        try #require(frei && steht(s, blatt) && lage.beendet == 0, "Vorbedingung: zwischen Antwort und Beenden")
        s.beenden()
        #expect(s.rueckfrage == nil, "keine zweite Frage — \(s.rueckfrage?.text ?? "keine")")
        let gegangen = await uhr.vorruecken(bis: { lage.beendet > 0 }, hoechstens: .seconds(2))
        #expect(gegangen && !steht(s, blatt), "die App endet")
    }

    @Test("Der getippte Name am Tisch meldet sich als offene Eingabe und gilt, sobald sie abgeschlossen wird (A105-01, E2126)")
    func nameAmTisch() throws {
        let plan = Sitzplan.anordnen(klasseId: "k-1", namen: ["Ada", "Alan"])
        let tisch = try #require(plan.tische.first)
        let ansicht = Sitzplanansicht(plan: plan, ton: Farbwelt.ton(0))
        var gemeldet: [Sitzplan] = []
        ansicht.beiAenderung = { neu, _ in gemeldet.append(neu) }
        let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 500), styleMask: [.titled], backing: .buffered, defer: true)
        fenster.contentView = ansicht
        ansicht.umbenennenBeginnen(tisch.id)
        defer { Schreibende.abschliessen() }
        let editor = try #require(fenster.firstResponder as? NSTextView, "das Feld hat die Schreibmarke")
        editor.insertText("Neuer Name", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        #expect(gemeldet.isEmpty, "im Feld, noch nicht im Plan")
        Schreibende.abschliessen()
        #expect(gemeldet.count == 1 && gemeldet.last?.tische.first?.name == "Neuer Name", "\(gemeldet.last?.tische.first?.name ?? "nicht gemeldet")")
        Schreibende.abschliessen()
        #expect(gemeldet.count == 1, "nur einmal")
    }

    @Test("Im Sitzplan-Editor zählt eine getippte Namensliste auch an einem bestehenden Plan als Änderung (E2127)")
    func getippteNamensliste() {
        let plan = Sitzplan.anordnen(klasseId: "k-1", namen: ["Ada", "Alan"])
        let liste = plan.namenstext
        func geaendert(_ plan: Sitzplan?, _ ausgang: Sitzplan?, _ eingabe: Bool, _ text: String) -> Bool {
            SitzplanDialog.veraendert(plan: plan, ausgang: ausgang, namenEingeben: eingabe, namenstext: text)
        }
        #expect(geaendert(plan, plan, true, liste + "\nGrace"), "getippt")
        #expect(!geaendert(plan, plan, true, liste), "nur geöffnet")
        #expect(!geaendert(plan, plan, true, " \n"), "geleert: nichts Getipptes geht verloren")
        #expect(!geaendert(plan, plan, false, liste + "\nGrace"), "mit „Zurück zur Fläche“ aufgegeben")
        // Wie bisher:
        #expect(geaendert(nil, nil, false, "Ada") && !geaendert(nil, nil, false, " \n"), "ohne Plan zählt jede Liste")
        #expect(geaendert(nil, plan, false, "") && geaendert(plan, nil, false, ""), "entfernt oder neu angelegt")
        #expect(!geaendert(plan, plan, false, "") && geaendert(plan.ohne(plan.tische[0].id), plan, false, ""))
    }

    @Test("„Verschlüsselung einrichten …“ im Sitzplan-Editor ist gesperrt, solange eine getippte Namensliste verloren ginge (E2127, E2129)")
    func einrichtenSperrtBeiGetippterListe() {
        let plan = Sitzplan.anordnen(klasseId: "k-1", namen: ["Ada", "Alan"])
        let liste = plan.namenstext
        func gesperrt(_ plan: Sitzplan?, _ ausgang: Sitzplan?, _ eingabe: Bool, _ text: String) -> Bool {
            SitzplanDialog.listeGingeVerloren(plan: plan, ausgang: ausgang, namenEingeben: eingabe, namenstext: text)
        }
        #expect(gesperrt(plan, plan, true, liste + "\nGrace"), "getippt nach „Namen neu eingeben …“")
        #expect(!gesperrt(plan, plan, true, liste) && !gesperrt(plan, plan, true, " \n"), "nur geöffnet oder geleert")
        #expect(!gesperrt(plan, plan, false, liste + "\nGrace"), "mit „Zurück zur Fläche“ aufgegeben")
        // Wie bisher: ohne Plan jede Änderung; ein geänderter Plan wird übernommen.
        #expect(gesperrt(nil, nil, false, "Ada") && gesperrt(nil, plan, false, "") && !gesperrt(nil, nil, false, ""))
        #expect(!gesperrt(plan.ohne(plan.tische[0].id), plan, false, "") && !gesperrt(plan, nil, false, ""))
    }
}
