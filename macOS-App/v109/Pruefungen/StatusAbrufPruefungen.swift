// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import Testing

@testable import Unterrichtsplanung

/// Der Stand der Web App bei geöffneter App (E216 d, E217 a, v75): einmal nach
/// dem Aufwachen des Macs aus dem Ruhezustand und jederzeit über „Stand der Web
/// App abrufen“. Ein offenes Blatt lässt die Übernahme warten, bis es zu ist;
/// der Verlauf beginnt nur neu, wenn Haken oder Kommentare kommen — und die
/// Meldung sagt es. Die 15 Sekunden nach dem Aufwachen hält der Prüfstand
/// `--statustest` am Paket; hier wird die Übernahme direkt gerufen (E145).
/// Seit v76 liest sie nach dem Aufwachen und auf Befehl abseits des
/// Hauptstrangs (R75-01); die Prüfungen warten auf das Ende ihrer Aufgabe.
/// Wo eine Stelluhr gesetzt ist, hält sie den Takt an — von Belang ist hier nur
/// der Verfall der Meldungen; gelesen wird außerhalb des Takts, gewartet mit
/// `abwarten` (E570). Die Stelluhr steht überall, wo nach einem `await` Meldungen
/// gezählt werden, auch ihr Ausbleiben: Sonst verfiele eine Meldung gestaucht davor (E600).
@Suite("Stand der Web App: nach dem Aufwachen und auf Befehl")
@MainActor
struct StatusAbrufPruefungen {

    /// `autoexportOrdner` schreibt in die Einstellungen — nur mit eigenem Ablageort.
    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func planung() throws -> Planung {
        var p = Planung.leer(titel: "Abruf", start: try #require(Tag(iso: "2026-08-03")), wochen: 4,
                             basis: "", klassen: Standardkurse.aufbauen([("K6a", "Informatik")]),
                             fachfarben: [:])
        p.eintraege = [Vorhaben(id: "e-1", klasseId: p.klassen[0].id, woche: 1, titel: "Bits",
                                text: "", erledigt: false, materialien: [], links: []),
                       Vorhaben(id: "e-2", klasseId: p.klassen[0].id, woche: 2, titel: "Bytes",
                                text: "", erledigt: false, materialien: [], links: [])]
        return p
    }

    /// Ein Speicher mit Planung und Zielordner — und die Ordner zum Aufräumen.
    private func speicher() throws -> (Planungsspeicher, URL, URL) {
        let ablageOrdner = try ordner("abruf-ablage")
        let ziel = try ordner("abruf-ziel")
        let s = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        s.planung = try planung()
        s.autoexportOrdner = ziel.path
        return (s, ablageOrdner, ziel)
    }

    private func aufraeumen(_ ordner: URL...) {
        for o in ordner { try? FileManager.default.removeItem(at: o) }
    }

    /// Die Statusdatei, wie die Web App sie ablegt — jeder Eintrag mit eigenem Stempel.
    private func statusSchreiben(_ ziel: URL, _ eintraege: [String: Statusstand.Eintrag]) throws {
        let stand = Statusstand(gespeichert: Zeitrechnung.jetztAlsZeitstempel(), planungstitel: "Abruf",
                                eintraege: eintraege)
        try Statusdatei.schreiben(stand).write(to: ziel.appending(component: Statusdatei.name), options: [.atomic])
    }

    private func erledigt(_ s: Planungsspeicher, _ id: String) -> Bool {
        s.planung?.eintraege.first { $0.id == id }?.erledigt == true
    }

    private func gemeldet(_ s: Planungsspeicher, _ teil: String) -> Int {
        s.meldungen.count { $0.text.contains(teil) }
    }

    /// Die Kennungen der Meldungen, die gerade stehen. Eine Meldung verschwindet
    /// nach 2,8 s — gezählt wird darum an der Kennung und gleich nach dem Abruf,
    /// nie über mehrere Abrufe im Hintergrund hinweg (v76).
    private func kennungen(_ s: Planungsspeicher) -> Set<UUID> { Set(s.meldungen.map(\.id)) }

    /// Was seit `vorher` gemeldet wurde.
    private func neu(_ s: Planungsspeicher, seit vorher: Set<UUID>) -> [String] {
        s.meldungen.filter { !vorher.contains($0.id) }.map(\.text)
    }

    @Test("Nach dem Aufwachen: Ein neuer Stand wird übernommen und gemeldet — derselbe noch einmal ändert nichts")
    func nachDemAufwachen() async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])

        var vorher = kennungen(s)
        #expect(await s.statusNachAufwachen()?.value == .uebernommen)
        #expect(erledigt(s, "e-1"))
        #expect(neu(s, seit: vorher) == ["Aus der Web App übernommen: 1 Markierung."])

        vorher = kennungen(s)
        #expect(await s.statusNachAufwachen()?.value == .nichtsNeues)
        #expect(neu(s, seit: vorher).isEmpty, "derselbe Stand meldet nichts")
    }

    /// Hinter einem offenen Blatt soll sich die Planung nicht ändern (E216 d).
    @Test("Ist ein Blatt, ein Dialog oder eine Rückfrage offen, wartet die Übernahme — und kommt einmal, wenn es zu ist",
          arguments: ["Dialog", "Vorhaben-Blatt", "Rückfrage", "Farbwahl", "Wiederkehrendes Vorhaben", "Neuer Plan"])
    func wartetAufDasBlatt(_ was: String) async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        let kurs = try #require(s.planung?.klassen.first?.id)
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "vom Gerät", geaendert: Zeitrechnung.jetztAlsZeitstempel())])

        func oeffnen() {
            switch was {
            case "Dialog": s.offenerDialog = .hilfe
            case "Vorhaben-Blatt": s.vorhabenDialog = VorhabenEntwurf(klasseId: kurs, woche: 0)
            case "Rückfrage": s.rueckfrage = Rueckfrage(text: "?", bestaetigung: "Ja", handlung: {})
            case "Wiederkehrendes Vorhaben":
                s.unterrichtsstundeFuer = Unterrichtsstundenwahl(
                    eintrag: Stundenplan.Eintrag(klasseId: kurs, tag: .montag, lage: .ohneUhrzeit), plan: 0)
            case "Neuer Plan": s.neuenPlanOeffnen()
            default: s.farbwahlFuer = .kurs(kurs)
            }
        }
        func schliessen() {
            switch was {
            case "Dialog": s.offenerDialog = nil
            case "Vorhaben-Blatt": s.vorhabenDialog = nil
            case "Rückfrage": s.rueckfrage = nil
            case "Wiederkehrendes Vorhaben": s.unterrichtsstundeFuer = nil
            case "Neuer Plan": s.neuerPlan = nil
            default: s.farbwahlFuer = nil
            }
        }

        oeffnen()
        // Gewartet heißt: Es beginnt keine Übernahme. Sofort danach nachzusehen genügte nicht, sie liefe erst später.
        let aufgabe = s.statusNachAufwachen()
        #expect(aufgabe == nil && s.statusVorgemerkt, "hinter dem offenen \(was) beginnt keine Übernahme")
        #expect(!erledigt(s, "e-1"), "hinter dem offenen \(was) ändert sich nichts")
        schliessen()
        try await abwarten("Übernahme nach dem Schließen (\(was))") { erledigt(s, "e-1") }
        #expect(gemeldet(s, "Aus der Web App übernommen") == 1)

        // Einmal nachgeholt ist erledigt: Ein weiteres Blatt holt nichts mehr nach.
        try statusSchreiben(ziel, ["e-2": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        oeffnen()
        schliessen()
        let vorher = kennungen(s)
        #expect(await s.statusAbrufen()?.value == .uebernommen, "der Befehl liest — nur so kommt der zweite Stand")
        #expect(erledigt(s, "e-2"))
        #expect(neu(s, seit: vorher) == ["Aus der Web App übernommen: 1 Markierung."])
    }

    @Test("Ohne Planung oder ohne Zielordner geschieht nach dem Aufwachen nichts")
    func ohneZielordner() throws {
        let (s, ablage, ziel) = try speicher()
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        s.autoexportOrdner = ""
        let meldungen = s.meldungen.count
        s.statusNachAufwachen()
        #expect(!erledigt(s, "e-1"))
        #expect(s.meldungen.count == meldungen)
    }

    @Test("Der Befehl liest sofort — und sagt, wenn nichts Neues vorliegt oder kein Zielordner gewählt ist")
    func befehl() async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }

        var vorher = kennungen(s)
        #expect(await s.statusAbrufen()?.value == .nichtsNeues)
        #expect(neu(s, seit: vorher) == ["Von der Web App liegt nichts Neues vor."], "ohne Datei")

        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        vorher = kennungen(s)
        #expect(await s.statusAbrufen()?.value == .uebernommen)
        #expect(erledigt(s, "e-1"))
        #expect(neu(s, seit: vorher) == ["Aus der Web App übernommen: 1 Markierung."])

        vorher = kennungen(s)
        #expect(await s.statusAbrufen()?.value == .nichtsNeues)
        #expect(neu(s, seit: vorher) == ["Von der Web App liegt nichts Neues vor."], "derselbe Stand")

        s.autoexportOrdner = ""
        #expect(s.statusAbrufen() == nil, "ohne Zielordner: keine Aufgabe, gleich die Meldung")
        #expect(gemeldet(s, "Für den Stand der Web App ist kein Zielordner gewählt") == 1)
    }

    /// B61 (v75): Gewählt, aber nicht erreichbar — ein abgezogener
    /// Wechseldatenträger, ein Cloud-Ordner, der fehlt. Der Befehl sagte
    /// „nichts Neues“, weil das Lesen den Ordner wie eine fehlende Datei nahm.
    @Test("Zielordner gewählt, aber nicht erreichbar: Der Befehl nennt ihn — nach dem Aufwachen bleibt es still")
    func zielordnerNichtErreichbar() async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        try FileManager.default.removeItem(at: ziel)

        #expect(s.statusUebernehmen() == .zielordnerFehlt)
        var vorher = kennungen(s)
        #expect(await s.statusNachAufwachen()?.value == .zielordnerFehlt)
        #expect(neu(s, seit: vorher).isEmpty, "nach dem Aufwachen still — das Schreiben der Kopie meldet den Ordner")

        vorher = kennungen(s)
        #expect(await s.statusAbrufen()?.value == .zielordnerFehlt)
        #expect(neu(s, seit: vorher) == ["Der Zielordner ist gerade nicht erreichbar — der Stand der Web App wurde nicht gelesen."])
    }

    /// Liest, was `StatusAbrufBefehl` liest, und sagt, ob eine Handlung es
    /// ändert — so erfährt SwiftUI, dass der Eintrag im Menü nachzuführen ist.
    private func loestAus(_ s: Planungsspeicher, _ handlung: () async throws -> Void) async rethrows -> Bool {
        final class Schalter: @unchecked Sendable { var ausgeloest = false }
        let schalter = Schalter()
        withObservationTracking {
            _ = s.statusAbrufAngeboten
        } onChange: {
            schalter.ausgeloest = true
        }
        try await handlung()
        return schalter.ausgeloest
    }

    /// E223, E224 (v75): Der Eintrag „Stand der Web App abrufen“ ist grau ohne
    /// Zielordner und ohne geöffnete Planung. Er folgt beidem ohne Neustart —
    /// und nichts anderem: Hinge er an jeder Bearbeitung oder an einem Blatt,
    /// baute SwiftUI das Menü laufend neu (N04, v49: ⌘⏎ im Blatt ging verloren).
    @Test("Im Menü angeboten nur mit Planung und Zielordner — nachgeführt bei beidem, bei nichts sonst")
    func imMenueAngeboten() async throws {
        let (s, ablage, ziel) = try speicher()
        defer { aufraeumen(ablage, ziel) }
        #expect(s.statusAbrufAngeboten, "Planung und Zielordner: angeboten")

        #expect(await loestAus(s) { s.aendern(Schrittname.titelAendern) { $0.titel = "Anders" } } == false,
                "eine Bearbeitung führt den Eintrag nicht nach")
        #expect(await loestAus(s) {
            s.offenerDialog = .hilfe
            s.offenerDialog = nil
            s.vorhabenDialog = nil
            s.rueckfrage = nil
        } == false, "ein Blatt führt den Eintrag nicht nach")

        #expect(await loestAus(s) { s.autoexportOrdner = "" })
        #expect(!s.statusAbrufAngeboten, "ohne Zielordner: grau")
        #expect(await loestAus(s) { s.autoexportOrdner = ziel.path })
        #expect(s.statusAbrufAngeboten)

        let offen = s.planung
        #expect(await loestAus(s) { s.planung = nil })
        #expect(!s.statusAbrufAngeboten, "ohne Planung: grau, auch mit Zielordner (E224)")
        #expect(await loestAus(s) { s.planung = offen })
        #expect(s.statusAbrufAngeboten)
    }

    @Test("Versiegelte Ablage: gesperrt nach dem Start grau, nach dem Entsperren angeboten")
    func imMenueVersiegelt() async throws {
        let ablageOrdner = try ordner("abruf-ablage")
        let ziel = try ordner("abruf-ziel")
        defer { aufraeumen(ablageOrdner, ziel) }
        let passphrase = "Ein Satz, den man behält"
        let erster = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        erster.planung = try planung()
        erster.autoexportZielSetzen(ziel.path)
        _ = try erster.verschluesselungVorbereiten(passphrase: passphrase)
        #expect(erster.verschluesselungEinschalten().lesezeichen == .erledigt)

        // Neuer Prozessstart nachgestellt: ein zweiter Speicher an derselben Ablage.
        let zweiter = Planungsspeicher(ablage: Ablage(ordner: ablageOrdner))
        zweiter.nachwahlProbe = true
        zweiter.starten()
        #expect(zweiter.verschluesselungsstand == .gesperrt)
        #expect(!zweiter.statusAbrufAngeboten, "gesperrt: grau")
        #expect(await loestAus(zweiter) { await zweiter.entsperren(passphrase: passphrase) })
        #expect(zweiter.statusAbrufAngeboten, "entsperrt: angeboten")
    }

    /// Eine Datei unter fremdem Schlüssel, geöffnet: Das Blatt zum Entsperren steht.
    private func fremdeDateiOeffnen(_ s: Planungsspeicher) throws -> URL {
        let fremder = Tresor.neu()
        try fremder.passphraseSetzen("Fremde Passphrase 2026", runden: Tresor.rundenMindestens)
        let datei = URL.temporaryDirectory.appending(component: "abruf-fremde-\(UUID().uuidString).json")
        var p = try planung()
        p.titel = "Von draußen"
        try fremder.versiegeln(try Planungsdatei.schreiben(p), inhalt: .planung, ziel: .export).write(to: datei)
        s.importieren(von: datei)
        return datei
    }

    /// B62 (v75): Jede Bedingung von `statusMussWarten`, auf ihrem echten Weg
    /// geöffnet und geschlossen. Das Entsperren einer fremden Datei endete mit
    /// dem Blatt zuerst und der Datei danach — die Übernahme wartete dann auf
    /// die nächste eigene Änderung und nahm deren Widerrufen mit.
    @Test("Jede Bedingung, die warten lässt, holt beim Ende einmal nach — auf ihrem echten Weg",
          arguments: ["fremde Datei, abgebrochen", "fremde Datei, entsperrt", "Schlüsselarbeit", "nächster Dialog"])
    func wartetAufJedeBedingung(_ was: String) async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        let fremd = was.hasPrefix("fremde Datei")
        if fremd { try s.pruefverschluesselung() }
        let stempel = Zeitrechnung.jetztAlsZeitstempel()
        let stand = Statusstand(gespeichert: stempel, planungstitel: "Abruf",
                                eintraege: ["e-1": .init(erledigt: true, kommentar: "", geaendert: stempel)])
        var daten = try Statusdatei.schreiben(stand)
        if let tresor = s.tresor { daten = try tresor.versiegeln(daten, inhalt: .status, ziel: .kopie) }
        try daten.write(to: ziel.appending(component: Statusdatei.name), options: [.atomic])

        var aufgabe: Task<String?, any Error>?
        var datei: URL?
        defer { if let datei { try? FileManager.default.removeItem(at: datei) } }
        /// Solange die Bedingung steht: wartet, merkt vor, übernimmt nichts.
        @MainActor func vormerkenStattUebernehmen() {
            #expect(s.statusMussWarten)
            s.statusNachAufwachen()
            #expect(s.statusVorgemerkt && !erledigt(s, "e-1"), "\(was): vorgemerkt, nichts übernommen")
        }
        switch was {
        case "Schlüsselarbeit":
            let vorher = s.schluesselarbeitBegonnen
            aufgabe = Task { @MainActor in try await s.verschluesselungVorbereitenAsynchron(passphrase: "Ein Satz, den man behält") }
            // Folge statt Abfrage (H-AX9-08, E860, Z-H8-01): die Prüfschritte im Schritt — er läuft, während die Arbeit läuft.
            try await folgeAufDemHauptakteur {
                try #require(s.schluesselarbeitBegonnen == vorher + 1, "die Arbeit begann")
                try #require(s.schluesselarbeitLaeuft, "die Arbeit läuft noch")
                vormerkenStattUebernehmen()
            }
        case "nächster Dialog":
            s.dialogOeffnen(.hilfe)
            s.dialogOeffnen(.einstellungen)
            try #require(s.offenerDialog == nil && s.naechsterDialog == .einstellungen)
            vormerkenStattUebernehmen()
        default:
            datei = try fremdeDateiOeffnen(s)
            try #require(s.entsperrungOffen && s.offenerDialog == .entsperren)
            vormerkenStattUebernehmen()
        }

        switch was {
        case "Schlüsselarbeit":
            _ = try await aufgabe?.value
        case "nächster Dialog":
            s.naechstenDialogOeffnen()
            #expect(s.offenerDialog == .einstellungen)
            s.offenerDialog = nil
        case "fremde Datei, abgebrochen":
            s.entsperrungAbbrechen()
        default:
            await s.entsperren(passphrase: "Fremde Passphrase 2026")
            // Eine Planung anderer Herkunft: das Blatt „Neues Schuljahr öffnen“ (E305) statt der Rückfrage.
            let wechsel = try #require(s.schuljahrwechsel)
            s.schuljahrOeffnen(gruppen: wechsel.mitkommend, ohneMitglieder: [])
            #expect(s.naechsterDialog == nil && s.offenerDialog == nil)
        }
        #expect(!s.statusMussWarten)
        // Ohne eigene Änderung: Die Übernahme kommt mit dem Ende, nicht mit der nächsten Änderung.
        try await abwarten("Übernahme nach dem Ende (\(was))") { erledigt(s, "e-1") }
        #expect(!s.statusVorgemerkt)
        #expect(gemeldet(s, "Aus der Web App übernommen") == 1)
    }

    /// B64 (v76): Hinter einem Dialog des Systems am Hauptfenster
    /// (`Dialogort.frei`, dort `runModal()` oder `run()`) läuft die
    /// Hauptschleife weiter — die Übernahme wartet trotzdem, bis er zu ist.
    /// Im Prüfziel geht kein Dialog auf; `frei` bekommt statt seiner, was
    /// während des Dialogs geschieht. Den echten Dialog hält `--statustest`.
    @Test("Ein Dialog des Systems lässt warten und holt beim Schließen des letzten einmal nach")
    func wartetHinterDemDialogDesSystems() async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        let vorher = Dialogort.nachDemSchliessen
        Dialogort.nachDemSchliessen = { s.statusNachholenWennFrei() }
        defer {
            Dialogort.nachDemSchliessen = vorher
            aufraeumen(ablage, ziel)
        }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])

        #expect(!s.statusMussWarten)
        Dialogort.frei {
            #expect(s.statusMussWarten, "ein Dialog des Systems steht")
            s.statusNachAufwachen()
            #expect(s.statusVorgemerkt && !erledigt(s, "e-1"), "vorgemerkt, nichts übernommen")
            Dialogort.frei {
                #expect(Dialogort.freieDialoge == 2)
            }
            #expect(s.statusMussWarten, "der äußere Dialog steht noch")
        }
        #expect(Dialogort.freieDialoge == 0 && !s.statusMussWarten)
        try await abwarten("Übernahme nach dem Dialog des Systems") { erledigt(s, "e-1") }
        #expect(!s.statusVorgemerkt)
        #expect(gemeldet(s, "Aus der Web App übernommen") == 1)
    }

    /// Ein Wert, den ein anderer Faden setzt und die Prüfung liest.
    private final class Messwert: @unchecked Sendable {
        private let sperre = NSLock()
        private var wert: Double?
        func setzen(_ neu: Double) { sperre.withLock { wert = neu } }
        var gelesen: Double? { sperre.withLock { wert } }
    }

    /// R75-01 (v76): Nach dem Aufwachen und auf Befehl liest die App nicht auf
    /// dem Hauptstrang. Die Naht hält fest, auf welchem Faden das Lesen läuft —
    /// der Beweis am Faden selbst, ohne Frist. (Ein erster Anlauf wartete auf
    /// einen Block am Hauptstrang; im vollen Parallellauf maß er damit das
    /// Gedränge am Hauptakteur mit und wurde gelegentlich rot.)
    @Test("Nach dem Aufwachen und auf Befehl liest die App nicht auf dem Hauptstrang",
          arguments: ["Befehl", "Aufwachen"])
    func hauptstrangFrei(_ weg: String) async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let aufDemHauptstrang = Messwert()
        var aufgabe: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue({ aufDemHauptstrang.setzen(pthread_main_np() != 0 ? 1 : 0) }) {
            aufgabe = weg == "Befehl" ? s.statusAbrufen() : s.statusNachAufwachen()
        }
        let vorher = kennungen(s)
        let ergebnis = await aufgabe?.value
        #expect(aufDemHauptstrang.gelesen == 0, "\(weg): Die Statusdatei wurde auf dem Hauptstrang gelesen")
        #expect(ergebnis == .some(.uebernommen) && erledigt(s, "e-1"))
        #expect(neu(s, seit: vorher) == ["Aus der Web App übernommen: 1 Markierung."])
    }

    /// Zählt über Stränge hinweg.
    private final class Durchgaenge: @unchecked Sendable {
        private let sperre = NSLock()
        private var stand = 0
        var zahl: Int { sperre.withLock { stand } }
        func plus() { sperre.withLock { stand += 1 } }
    }

    @Test("E2307: Das Lesetor der Prüfungen hält Leser an, bis es offen ist, danach keinen mehr, und den Hauptstrang nie")
    func lesetorOhneZeitgrenze() async throws {
        let tor = Lesetor(meldet: false)
        defer { tor.oeffnen() }
        let durch = Durchgaenge()
        let halten = tor.halten
        for _ in 0..<3 { Thread.detachNewThread { halten(); durch.plus() } }
        try await abwarten("drei Leser hängen") { tor.zahl == 3 }
        #expect(durch.zahl == 0, "ohne Freigabe kommt keiner durch")
        halten()
        #expect(tor.zahl == 4 && durch.zahl == 0, "der Hauptstrang läuft weiter, die anderen warten")
        tor.oeffnen()
        try await abwarten("alle sind durch") { durch.zahl == 3 }
        Thread.detachNewThread { halten(); durch.plus() }
        try await abwarten("auch wer erst danach kommt (R-H1-03)") { durch.zahl == 4 }
        #expect(tor.zahl == 5)
    }

    /// R75-01 (v76): Was im Hintergrund gelesen wurde, gilt nur für die Lage,
    /// in der es angefragt wurde. Wechseln während des Lesens die Planung, der
    /// Zielordner oder der Schlüssel, wird es verworfen — ohne Meldung; jeder
    /// dieser Wechsel liest die Datei auf seinem eigenen Weg.
    @Test("Wechselt während des Lesens Planung, Zielordner oder Schlüssel, wird das Ergebnis verworfen",
          arguments: ["Planung", "Zielordner", "Schlüssel"])
    func veraltetesErgebnisVerworfen(_ was: String) async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        let anderer = try ordner("abruf-anderer")
        defer { aufraeumen(ablage, ziel, anderer) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let tor = Lesetor()
        defer { tor.oeffnen() }
        var aufgabe: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue(tor.halten) { aufgabe = s.statusAbrufen() }
        try await abwarten("das Lesen hängt (\(was))") { tor.haengt }
        switch was {
        case "Planung":
            var andere = try planung()
            andere.erstellt = "2000-01-01T00:00:00.000Z"
            s.planung = andere
        case "Zielordner":
            s.autoexportOrdner = anderer.path
        default:
            s.sitzung = .verschluesselt(s.planung, Tresor.neu())
        }
        tor.oeffnen()
        #expect(await aufgabe?.value == .some(nil), "\(was): verworfen")
        #expect(tor.zahl == 1, "gelesen wurde einmal")
        #expect(!erledigt(s, "e-1"), "\(was): nichts übernommen")
        // Nur die Sätze der Übernahme — ein neuer Schlüssel kann eine Meldung der Sicherung bringen.
        #expect(gemeldet(s, "Web App") == 0, "\(was): verworfen, ohne Meldung der Übernahme")
    }

    // ── Die Politik des Abbruchs (R77-01, E242, v78) ─────────────────────

    /// **Eine zugelassene Übernahme läuft zu Ende.** Die Aufgabe, die
    /// `statusAbrufen()` und `statusNachAufwachen()` zurückgeben, ist eine
    /// Wartemarke für Prüfungen, kein Griff zum Abbrechen; wer sie abbricht,
    /// hält die Übernahme nicht auf.
    ///
    /// Die dreiundzwanzigste Review (R77-01) hat gefragt, ob das so gemeint
    /// ist. Es ist so gemeint, und zwar aus zwei Gründen: Erstens bricht im
    /// Betrieb niemand ab — der Menübefehl und der Anwendungsdelegat verwerfen
    /// die Aufgabe, und der Abbruch im `Aufwachabruf` trifft die Wartezeit von
    /// 15 Sekunden, nach der gar nicht mehr gelesen wird. Zweitens gäbe ein
    /// Abbruch den Leser nicht frei: Gelesen wird in einem Block auf einer
    /// GCD-Warteschlange hinter `withCheckedContinuation`, und der ist nicht
    /// abbruchfähig — ein Wächter auf `Task.isCancelled` unterdrückte also das
    /// Anwenden, während Faden und Sicherheitsbereich weiter hingen. Das wäre
    /// ein Versprechen, das die Stelle nicht halten kann.
    ///
    /// Diese Prüfung hält die Politik fest: Ohne sie fiele ein später
    /// eingefügter Abbruchwächter niemandem auf.
    @Test("Ein Abbruch der zurückgegebenen Aufgabe hält die Übernahme nicht auf",
          arguments: ["Befehl", "Aufwachen"])
    func abbruchHaeltDieUebernahmeNichtAuf(_ weg: String) async throws {
        let (s, ablage, ziel) = try speicher()
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let tor = Lesetor()
        defer { tor.oeffnen() }
        var aufgabe: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue(tor.halten) {
            aufgabe = weg == "Befehl" ? s.statusAbrufen() : s.statusNachAufwachen()
        }
        try await abwarten("das Lesen hängt (\(weg))") { tor.haengt }
        aufgabe?.cancel()
        tor.oeffnen()
        #expect(await aufgabe?.value == .some(.uebernommen), "\(weg): Die Übernahme läuft zu Ende")
        #expect(tor.zahl == 1, "gelesen wurde einmal")
        #expect(erledigt(s, "e-1"), "\(weg): Der Haken ist angekommen")
    }

    /// Dieselbe Politik an der Nachführung (E237): Auch das erneuerte
    /// Lesezeichen und der Pfad eines verlegten Ordners gehören zum Ergebnis
    /// und werden nach einem Abbruch angewandt. Ein Wächter, der hier
    /// aussteigt, verlöre beides — unschädlich, weil der nächste Lauf es
    /// wieder erzeugt, aber eben kein Ausstieg ohne Folgen.
    @Test("Ein Abbruch verwirft auch die Nachführung des Zielordners nicht")
    func abbruchVerwirftDieNachfuehrungNicht() async throws {
        let (s, ablage, ziel) = try speicher()
        let verlegt = ziel.deletingLastPathComponent()
            .appending(component: "abruf-verlegt-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { aufraeumen(ablage, ziel, verlegt) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        // Ohne Lesezeichen gäbe es nichts zu erneuern — der Zugang liefe über
        // den gemerkten Pfad, und der zeigt nach dem Verlegen ins Leere.
        s.sicherung.lesezeichenAblegen(ziel)
        try FileManager.default.moveItem(at: ziel, to: verlegt)

        let tor = Lesetor()
        defer { tor.oeffnen() }
        var aufgabe: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue(tor.halten) { aufgabe = s.statusAbrufen() }
        try await abwarten("das Lesen hängt") { tor.haengt }
        aufgabe?.cancel()
        tor.oeffnen()
        #expect(await aufgabe?.value == .some(.uebernommen))
        #expect(tor.zahl == 1, "gelesen wurde einmal")
        #expect(erledigt(s, "e-1"), "aus dem verlegten Ordner gelesen")
        // Verglichen wird aufgelöst: Der Pfad kommt aus dem erneuerten
        // Lesezeichen und kann /var gegen /private/var tauschen — die beiden
        // Ordnernamen unterscheiden sich trotzdem, die Prüfung bleibt scharf.
        #expect(URL(fileURLWithPath: s.autoexportOrdner).resolvingSymlinksInPath()
                == verlegt.resolvingSymlinksInPath(), "der Pfad ist nachgeführt, trotz Abbruch")
    }

    /// R76-02 (v77, E237): Auch der **Zugang** verlässt den Hauptstrang — das
    /// Auflösen des Lesezeichens fasst den Zielordner an und dauert dort so
    /// lange, wie der Speicher braucht.
    ///
    /// Die Naht `haltenBeimZugang` liegt vor dem Auflösen, `halten` dahinter:
    /// Bis 1.9.5 lag der Zugang **vor** dem Sprung in den Arbeiter, die alte
    /// Naht wurde also nie erreicht, solange der Zugang hing — und der
    /// Hauptstrang stand. Gemessen wird am Faden selbst, ohne Frist.
    @Test("Auch das Auflösen des Lesezeichens läuft nicht auf dem Hauptstrang",
          arguments: ["Befehl", "Aufwachen"])
    func zugangNichtAufDemHauptstrang(_ weg: String) async throws {
        let (s, ablage, ziel) = try speicher()
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let aufDemHauptstrang = Messwert()
        var aufgabe: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$haltenBeimZugang.withValue({ aufDemHauptstrang.setzen(pthread_main_np() != 0 ? 1 : 0) }) {
            aufgabe = weg == "Befehl" ? s.statusAbrufen() : s.statusNachAufwachen()
        }
        let ergebnis = await aufgabe?.value
        #expect(aufDemHauptstrang.gelesen == 0,
                "\(weg): Das Lesezeichen wurde auf dem Hauptstrang aufgelöst")
        #expect(ergebnis == .some(.uebernommen) && erledigt(s, "e-1"))
    }

    /// R76-02 (v77): Hängt der Zugang, steht der Hauptstrang nicht still —
    /// und was während des Hängens die Lage wechselt, verwirft das Ergebnis
    /// samt allem, was nachzuführen wäre (E236, E237).
    @Test("Hängt das Auflösen, wird bei einem Wechsel der Lage nichts nachgeführt")
    func zugangHaengtUndLageWechselt() async throws {
        let (s, ablage, ziel) = try speicher()
        let anderer = try ordner("abruf-anderer-zugang")
        defer { aufraeumen(ablage, ziel, anderer) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let tor = Lesetor()
        defer { tor.oeffnen() }
        var aufgabe: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$haltenBeimZugang.withValue(tor.halten) { aufgabe = s.statusAbrufen() }
        try await abwarten("der Zugang hängt") { tor.haengt }
        // Der Hauptstrang lebt: Diese Zuweisung käme sonst nicht durch.
        s.autoexportOrdner = anderer.path
        tor.oeffnen()
        #expect(await aufgabe?.value == .some(nil), "verworfen")
        #expect(tor.zahl == 1, "gelesen wurde einmal")
        #expect(!erledigt(s, "e-1"), "nichts übernommen")
        #expect(s.autoexportOrdner == anderer.path, "der Zielordner wurde nicht zurückgeführt")
    }

    /// R76-01 (v77, E236): Was im Hintergrund gelesen wurde, gilt für **die
    /// Sitzung**, in der es angefragt wurde — erkannt an einer Marke des
    /// Speichers, nicht am Zeitstempel der Planungsdatei.
    ///
    /// Bis 1.9.5 prüfte der Wächter `planung?.erstellt`. Der Stempel steht in
    /// der Datei und überlebt jedes Sichern und Öffnen: Wer während des Lesens
    /// dieselbe Datei erneut öffnet oder eine Sicherungskopie zurückholt,
    /// bekam das alte Ergebnis in die frisch geladene Planung — und mit ihm
    /// einen geleerten Verlauf zum Widerrufen (am Lauf nachgestellt, v77).
    @Test("Wird während des Lesens dieselbe Planung erneut geladen, wird das Ergebnis verworfen",
          arguments: ["dieselbe Datei", "andere Ausfertigung, gleicher Stempel"])
    func gleicherStempelVerworfen(_ was: String) async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let vorher = try #require(s.planung)
        _ = s.aendern("Titel") { $0.titel = "Vor dem Lesen" }
        #expect(s.verlauf.kannZurueck, "es gibt etwas zu widerrufen")

        let tor = Lesetor()
        defer { tor.oeffnen() }
        var aufgabe: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue(tor.halten) { aufgabe = s.statusAbrufen() }
        try await abwarten("das Lesen hängt (\(was))") { tor.haengt }

        // „Planung öffnen …“ mit derselben Datei — oder eine andere
        // Ausfertigung derselben Herkunft. Beide tragen denselben `erstellt`.
        if was == "dieselbe Datei" {
            s.sitzung = .klartext(vorher)
        } else {
            var andere = try planung()
            andere.erstellt = vorher.erstellt
            andere.titel = "Andere Ausfertigung"
            s.sitzung = .klartext(andere)
        }
        #expect(s.planung?.erstellt == vorher.erstellt, "der Stempel ist unverändert")

        tor.oeffnen()
        #expect(await aufgabe?.value == .some(nil), "\(was): verworfen")
        #expect(tor.zahl == 1, "gelesen wurde einmal")
        #expect(!erledigt(s, "e-1"), "\(was): nichts übernommen")
        #expect(gemeldet(s, "Web App") == 0, "\(was): verworfen, ohne Meldung")
    }

    /// Die Kehrseite von E236: Eine gewöhnliche Bearbeitung ist **kein**
    /// Wechsel des Schauplatzes. Die Bearbeitung darf das Lesen nicht aussperren — dafür
    /// gibt es den Abgleich je Vorhaben nach Zeitstempel (E120). Das gilt auch
    /// für Widerrufen und Wiederholen: Beide gehen über den eigenen Weg.
    @Test("Eine Bearbeitung während des Lesens verwirft nicht — auch Widerrufen nicht",
          arguments: ["Bearbeitung", "Widerrufen"])
    func gewoehnlicheBearbeitungVerwirftNicht(_ was: String) async throws {
        let (s, ablage, ziel) = try speicher()
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        _ = s.aendern("Titel") { $0.titel = "Etwas zum Widerrufen" }

        let tor = Lesetor()
        defer { tor.oeffnen() }
        var aufgabe: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue(tor.halten) { aufgabe = s.statusAbrufen() }
        try await abwarten("das Lesen hängt (\(was))") { tor.haengt }
        if was == "Bearbeitung" {
            _ = s.aendern("Titel") { $0.titel = "Während des Lesens" }
        } else {
            s.widerrufen()
        }
        tor.oeffnen()
        #expect(await aufgabe?.value == .some(.uebernommen), "\(was): übernommen")
        #expect(tor.zahl == 1, "gelesen wurde einmal")
        #expect(erledigt(s, "e-1"), "\(was): Der Haken kam an")
    }

    /// R75-01 (v76): Öffnet sich während des Lesens ein Blatt, wird nicht
    /// dahinter übernommen, sondern vorgemerkt — und beim Schließen einmal nachgeholt.
    @Test("Öffnet sich während des Lesens ein Blatt, wird vorgemerkt und nach dem Schließen einmal übernommen")
    func blattWaehrendDesLesens() async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let tor = Lesetor()
        defer { tor.oeffnen() }
        var aufgabe: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue(tor.halten) { aufgabe = s.statusAbrufen() }
        try await abwarten("das Lesen hängt") { tor.haengt }
        s.offenerDialog = .hilfe
        tor.oeffnen()
        #expect(await aufgabe?.value == .some(nil), "vorgemerkt statt übernommen")
        #expect(tor.zahl == 1, "gelesen wurde einmal")
        #expect(s.statusVorgemerkt && !erledigt(s, "e-1"), "vorgemerkt, nichts übernommen")
        s.offenerDialog = nil
        try await abwarten("nach dem Schließen übernommen") { erledigt(s, "e-1") }
        #expect(!s.statusVorgemerkt)
        #expect(gemeldet(s, "Aus der Web App übernommen") == 1)
    }

    /// R76-03 (v77, E238): Eine zweite Anfrage **überholt die erste nicht
    /// mehr, sie wird gebündelt.** Bis 1.9.5 legte jede Anfrage einen weiteren
    /// Leser an; wer gegen einen hängenden Speicher mehrfach ins Menü griff,
    /// häufte Fäden an. Jetzt liest einer, die zweite wartet und kommt danach
    /// genau einmal — übernommen und gemeldet wird trotzdem einmal.
    ///
    /// Das Überholen war nie eine Zusage an den Nutzer, sondern die Folge
    /// davon, dass es keine Grenze gab; was die zweite Anfrage geliefert
    /// hätte, liefert die Wiederholung.
    @Test("Eine zweite Anfrage wird gebündelt — übernommen und gemeldet wird einmal")
    func zweiteAnfrageGebuendelt() async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let tor = Lesetor()
        defer { tor.oeffnen() }
        var erste: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue(tor.halten) { erste = s.statusAbrufen() }
        try await abwarten("das erste Lesen hängt") { tor.haengt }
        let vorher = kennungen(s)
        #expect(s.statusAbrufen() == nil, "die zweite Anfrage wird gebündelt")
        #expect(!erledigt(s, "e-1"), "solange das erste Lesen hängt, ändert sich nichts")
        #expect(s.statusVorgemerkt)
        tor.oeffnen()
        #expect(await erste?.value == .uebernommen, "das erste Lesen übernimmt")
        // Die Stelluhr hält den Verfall an — auch über das gehaltene Tor hinweg steht, was gesagt wurde.
        #expect(erledigt(s, "e-1"))
        #expect(neu(s, seit: vorher) == ["Der Stand der Web App wird gerade gelesen.",
                                        "Aus der Web App übernommen: 1 Markierung."],
                "der Befehl antwortete, und übernommen wurde einmal")

        // Die Wiederholung entsteht als Kindaufgabe der ersten und erbt damit
        // deren Naht — sie geht durch dasselbe, jetzt offene Tor und zählt dort mit.
        try await abwarten("die Wiederholung ist durch") { !s.statusVorgemerkt && !s.statusLaeuft }
        #expect(tor.zahl == 2, "genau eine Wiederholung")
        #expect(erledigt(s, "e-1"), "die Wiederholung nimmt nichts zurück")
    }

    /// R76-03 (v77, E238): Es liest nur einer zugleich. Viele Anfragen gegen
    /// einen hängenden Zielordner legten bis 1.9.5 ebenso viele Leser an, und
    /// jeder hielt einen Faden und einen Sicherheitsbereich fest (am Lauf
    /// gemessen: 40 Anfragen, 40 hängende Leser). Seit 1.9.6 wartet die
    /// zweite Anfrage, und alle weiteren bündeln sich zu **einer**.
    @Test("Viele Anfragen während eines hängenden Lesens ergeben einen Leser — und danach genau eine Wiederholung")
    func vieleAnfragenGebuendelt() async throws {
        let (s, ablage, ziel) = try speicher()
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let tor = Lesetor()
        defer { tor.oeffnen() }
        var erste: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue(tor.halten) { erste = s.statusAbrufen() }
        try await abwarten("das erste Lesen hängt") { tor.zahl == 1 }

        // Zwanzig weitere Griffe ins Menü, während es hängt.
        for _ in 0..<20 { #expect(s.statusAbrufen() == nil, "gebündelt, nicht gelesen") }
        #expect(tor.zahl == 1, "es liest genau einer")
        #expect(s.statusVorgemerkt, "die übrigen sind zu einer Wiederholung gebündelt")
        #expect(!s.statusAbrufAngeboten, "der Menüeintrag ist grau, solange gelesen wird")

        tor.oeffnen()
        #expect(await erste?.value == .uebernommen)
        // Die Wiederholung erbt die Naht der ersten Anfrage und geht durch
        // dasselbe Tor — genau eine, nicht zwanzig.
        try await abwarten("die eine Wiederholung ist durch") { !s.statusVorgemerkt && !s.statusLaeuft }
        #expect(tor.zahl == 2, "genau eine Wiederholung, nicht zwanzig")
        #expect(erledigt(s, "e-1"))
        #expect(s.statusAbrufAngeboten, "danach ist der Eintrag wieder wählbar")
    }

    /// B68 (v77, aus der Review am Diff): Der Befehl antwortet **immer** —
    /// auch, wenn schon gelesen wird. Das Grau am Menüeintrag deckt den
    /// Normalfall, wird aber beim Öffnen des Menüs ausgewertet; eine Aufgabe
    /// des Hauptakteurs läuft bei offenem Menü weiter. Wer während eines
    /// anlaufenden Abrufs klickt, bekäme sonst im Fall „nichts Neues“ gar
    /// keine Antwort — entgegen der Zusage aus 1.9.4 (B61).
    @Test("Wird schon gelesen, sagt der Befehl es — und hängt kein zweites Lesen an")
    func befehlWaehrendGelesenWird() async throws {
        let (s, ablage, ziel) = try speicher()
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        let tor = Lesetor()
        defer { tor.oeffnen() }
        var erste: Task<Planungsspeicher.Statusuebernahme?, Never>?
        Statusnaht.$halten.withValue(tor.halten) { erste = s.statusAbrufen() }
        try await abwarten("das erste Lesen hängt") { tor.haengt }

        let vorher = kennungen(s)
        #expect(s.statusAbrufen() == nil, "kein zweites Lesen zugleich")
        #expect(neu(s, seit: vorher) == ["Der Stand der Web App wird gerade gelesen."],
                "der Befehl antwortet")
        #expect(s.statusVorgemerkt,
                "und die Anfrage bleibt bestehen — sie bündelt sich zu einer Wiederholung (E238)")

        tor.oeffnen()
        #expect(await erste?.value == .uebernommen)
        #expect(erledigt(s, "e-1"))
        try await abwarten("die Wiederholung ist durch") { !s.statusVorgemerkt && !s.statusLaeuft }
        #expect(tor.zahl == 2, "genau eine Wiederholung")
    }

    /// Die Gegenprobe zu E238: Ohne hängenden Speicher ändert sich nichts —
    /// zwei Abrufe nacheinander lesen zweimal.
    @Test("Nacheinander gerufen liest die App jedes Mal")
    func nacheinanderGerufen() async throws {
        let (s, ablage, ziel) = try speicher()
        defer { aufraeumen(ablage, ziel) }
        try statusSchreiben(ziel, ["e-1": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        #expect(await s.statusAbrufen()?.value == .uebernommen)
        #expect(!s.statusLaeuft, "danach liest niemand mehr")
        #expect(await s.statusAbrufen()?.value == .nichtsNeues)
    }

    /// R75-01 (v76): Die größte zulässige Datei (knapp 8 MiB, 380 Einträge mit
    /// je 20 000 Zeichen) wird im Hintergrund vollständig übernommen.
    @Test("Die größte zulässige Statusdatei wird im Hintergrund vollständig übernommen")
    func groessteDatei() async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        let anzahl = 380
        let kurs = try #require(s.planung?.klassen.first?.id)
        s.planung?.eintraege = (0..<anzahl).map {
            Vorhaben(id: "g-\($0)", klasseId: kurs, woche: 1 + $0 % 4, titel: "V\($0)",
                     text: "", erledigt: false, materialien: [], links: [])
        }
        let satz = "Die Klasse hat das Thema gut bearbeitet. "
        let kommentar = String(String(repeating: satz, count: 20_000 / satz.count + 1).prefix(20_000))
        let stempel = Zeitrechnung.jetztAlsZeitstempel()
        var eintraege: [String: Statusstand.Eintrag] = [:]
        for i in 0..<anzahl { eintraege["g-\(i)"] = .init(erledigt: true, kommentar: kommentar, geaendert: stempel) }
        try statusSchreiben(ziel, eintraege)
        let groesse = try #require(try FileManager.default.attributesOfItem(
            atPath: ziel.appending(component: Statusdatei.name).path)[.size] as? Int)
        try #require(groesse > 7 * 1024 * 1024 && groesse <= Statusdatei.hoechstgroesse, "Größe \(groesse)")

        let vorher = kennungen(s)
        #expect(await s.statusAbrufen()?.value == .uebernommen)
        #expect(s.planung?.eintraege.allSatisfy { $0.erledigt && $0.kommentar == kommentar } == true)
        #expect(neu(s, seit: vorher) == ["Aus der Web App übernommen: \(anzahl) Markierungen und \(anzahl) Kommentare."])
    }

    /// E84, bestätigt als E217: Was von außen kommt, ist nicht widerrufbar —
    /// der Verlauf beginnt neu, und die Meldung sagt es, wenn es etwas zu
    /// widerrufen gab.
    @Test("Kommen Haken oder Kommentare, beginnt der Verlauf neu — die Meldung sagt es, wenn es etwas zu widerrufen gab")
    func verlaufBeginntNeu() async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        s.aendern(Schrittname.titelAendern) { $0.titel = "Eigene Änderung" }
        #expect(s.kannWiderrufen)

        try statusSchreiben(ziel, ["e-1": .init(erledigt: false, kommentar: "lief gut", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        var vorher = kennungen(s)
        #expect(await s.statusNachAufwachen()?.value == .uebernommen)
        #expect(!s.kannWiderrufen)
        #expect(neu(s, seit: vorher)
                == ["Aus der Web App übernommen: 1 Kommentar. Der Verlauf zum Widerrufen beginnt hier neu."])

        // Ohne Schritte davor kein Nachsatz.
        try statusSchreiben(ziel, ["e-2": .init(erledigt: true, kommentar: "", geaendert: Zeitrechnung.jetztAlsZeitstempel())])
        vorher = kennungen(s)
        #expect(await s.statusAbrufen()?.value == .uebernommen)
        #expect(neu(s, seit: vorher) == ["Aus der Web App übernommen: 1 Markierung."])
    }

    /// B59 (v75): Ein Stand, der nur Stempel bringt — auf dem Gerät ein Haken
    /// gesetzt und wieder entfernt —, änderte bis 1.9.3 die Planung und leerte
    /// damit still den Verlauf. Er ändert nichts, was man sieht: Der Verlauf
    /// bleibt (E217), und ein Widerrufen senkt den Stempel nicht (E120).
    @Test("Nur ein neuer Stempel: Der Verlauf bleibt, und Widerrufen senkt den Stempel nicht")
    func nurStempel() async throws {
        let (s, ablage, ziel) = try speicher()
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        defer { aufraeumen(ablage, ziel) }
        s.aendern(Schrittname.titelAendern) { $0.titel = "Eigene Änderung" }
        let stempel = Zeitrechnung.jetztAlsZeitstempel()
        try statusSchreiben(ziel, ["e-1": .init(erledigt: false, kommentar: "", geaendert: stempel)])
        let vorher = kennungen(s)

        #expect(await s.statusNachAufwachen()?.value == .nichtsNeues)
        #expect(s.planung?.eintraege.first { $0.id == "e-1" }?.statusGeaendert == stempel, "der Stempel ist übernommen")
        #expect(s.kannWiderrufen, "nichts Sichtbares kam — der Verlauf bleibt")
        #expect(neu(s, seit: vorher).isEmpty)

        s.widerrufen()
        #expect(s.planung?.titel == "Abruf")
        #expect(s.planung?.eintraege.first { $0.id == "e-1" }?.statusGeaendert == stempel,
                "ein Widerrufen senkt keinen Stempel (E120)")
    }
}
