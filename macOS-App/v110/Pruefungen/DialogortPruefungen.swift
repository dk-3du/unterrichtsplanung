// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

/// Ein Zustand, den ein Abschluss liest und die Prüfung umstellt — hier: Das Alert blendet noch aus.
@MainActor
private final class Merker {
    var an = false
}

/// Wo ein Dialog aufgeht (E114–E116, v61).
///
/// Der Befund des Nutzers: Der Druckdialog stand als freies Fenster über dem
/// Sitzplan-Blatt und flackerte. Die Regel dagegen ist eine, nicht eine Liste
/// von Aufrufstellen: Ist das Schlüsselfenster ein Blatt, wird der Dialog ein
/// Bogen an diesem Blatt; ist es das Hauptfenster, hängt der Dialog seit
/// 2.9.8 als Bogen daran (HP7-03). Die Kette (Hauptfenster → Blatt → Rückfrage)
/// wird hier mit gestellten Elternteilen geprüft — `sheetParent` setzt allein
/// AppKit, und ein Prüfziel ohne sichtbare Fenster hängt keine Bögen an.
@Suite("Dialogort")
@MainActor
struct DialogortPruefungen {

    private func fenster(_ titel: String) -> NSWindow {
        let f = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                         styleMask: [.titled], backing: .buffered, defer: true)
        f.title = titel
        return f
    }

    @Test("Ist das Hauptfenster vorn, hat kein Blatt die Eingabe: Der Weg heißt „ohne Blatt“ (seit 2.9.8, HP7-03)")
    func hauptfensterOhneBlatt() {
        let haupt = fenster("Haupt")
        #expect(Dialogort.weg(fuer: haupt, elternVon: { _ in nil }) == .ohneBlatt)
    }

    @Test("Ohne Schlüsselfenster hat kein Blatt die Eingabe (seit 2.9.8, HP7-03)")
    func ohneSchluesselOhneBlatt() {
        #expect(Dialogort.weg(fuer: nil, elternVon: { _ in nil }) == .ohneBlatt)
    }

    @Test("Ein Blatt am Hauptfenster bekommt den Dialog als Bogen")
    func blattBogen() {
        let haupt = fenster("Haupt")
        let blatt = fenster("Sitzplan")
        let eltern: [ObjectIdentifier: NSWindow] = [ObjectIdentifier(blatt): haupt]
        #expect(Dialogort.weg(fuer: blatt, elternVon: { eltern[ObjectIdentifier($0)] }) == .bogen(blatt))
    }

    @Test("Liegt eine Rückfrage auf dem Blatt, ist das Blatt das Ziel — nicht die Rückfrage (E116)")
    func rueckfrageObenaufTrifftDasBlatt() {
        let haupt = fenster("Haupt")
        let blatt = fenster("Sitzplan")
        let frage = fenster("Rückfrage")
        let eltern: [ObjectIdentifier: NSWindow] = [ObjectIdentifier(blatt): haupt,
                                                    ObjectIdentifier(frage): blatt]
        #expect(Dialogort.weg(fuer: frage, elternVon: { eltern[ObjectIdentifier($0)] }) == .bogen(blatt))
        // Und ein Blatt auf dem Blatt (Farbwahl über dem Klassen-Blatt) ebenso:
        // Das oberste Blatt unter dem Hauptfenster ist immer das Ziel.
        let noch = fenster("noch eins")
        var tiefer = eltern; tiefer[ObjectIdentifier(noch)] = frage
        #expect(Dialogort.weg(fuer: noch, elternVon: { tiefer[ObjectIdentifier($0)] }) == .bogen(blatt))
    }

    @Test("Ein freies Fenster ohne Elternteil ist kein Blatt — auch wenn es vorn ist")
    func freiesFensterFrei() {
        let frei = fenster("frei")
        let haupt = fenster("Haupt")
        let eltern: [ObjectIdentifier: NSWindow] = [ObjectIdentifier(haupt): frei]
        // Das Hauptfenster hätte hier einen „Elternteil“ — gefragt wird aber nach `frei`.
        #expect(Dialogort.weg(fuer: frei, elternVon: { eltern[ObjectIdentifier($0)] }) == .ohneBlatt)
    }

    @Test("Die Rückfragen des Blatts „Lernende“ hängen am Blatt — mit den Zahlen dessen, was geht (v80)")
    func lernendenRueckfragenAmBlatt() throws {
        let speicher = Planungsspeicher(vorschau: nil)
        let entwurf = RuecknahmeLernendenPruefungen.entwurf()
        var gereicht: Lernendenbestand?
        speicher.offenerDialog = .lernende  // Die Fragen hängen am Blatt (E418).

        speicher.lerngruppeLoeschenFragen("g-1", in: entwurf) { gereicht = $0 }
        var frage = try #require(speicher.rueckfrage)
        #expect(frage.ort == .lernende && frage.gefahr)
        #expect(frage.text.contains("„6a“") && frage.text.contains("1 Mitteilung samt 1 Rücklauf"),
                Comment(rawValue: frage.text))
        // W1-46 im ganzen Wortlaut (Vorlage D, D11).
        #expect(frage.text.hasPrefix("Die Lerngruppe „6a“ löschen?\n\nMit ihr werden 1 Mitteilung samt 1 Rücklauf sowie "
                                     + "0 Einträge gelöscht. Die Personen bleiben, ebenso ihre Maßnahmen und Termine.\n\n"
                                     + "Archivieren nimmt die Gruppe nur aus den Listen."), Comment(rawValue: frage.text))
        speicher.rueckfrageBeantworten(true)
        #expect(gereicht == entwurf.ohneGruppe("g-1").bestand)

        speicher.personLoeschenFragen("l-1", in: entwurf) { gereicht = $0 }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.ort == .lernende && frage.gefahr && frage.bestaetigung == "Löschen")
        #expect(frage.text.contains("„Abel, Anna“") && frage.text.contains("1 Rücklauf"), Comment(rawValue: frage.text))
        speicher.rueckfrageBeantworten(true)
        #expect(gereicht == entwurf.ohnePerson("l-1").bestand)

        speicher.anliegenLoeschenFragen("m-1", in: entwurf) { gereicht = $0 }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.ort == .lernende && frage.gefahr && frage.bestaetigung == "Löschen")
        #expect(frage.text.contains("Die Mitteilung „Elternbrief“") && frage.text.contains("1 Rücklauf"),
                Comment(rawValue: frage.text))
        speicher.rueckfrageBeantworten(true)
        #expect(gereicht == entwurf.ohneAnliegen("m-1").bestand)
        speicher.anliegenLoeschenFragen("m-2", in: entwurf) { gereicht = $0 }
        #expect(speicher.rueckfrage?.text.contains("Die Maßnahme „Nacharbeit“") == true)
        speicher.rueckfrageBeantworten(false)

        var verworfen = false
        speicher.lernendenVerwerfenFragen { verworfen = true }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.ort == .lernende && frage.ablehnung == "Weiter bearbeiten")
        speicher.rueckfrageBeantworten(false)
        #expect(!verworfen)
    }

    @Test("Termine in den Rückfragen (E290): „Den Termin … löschen?“, bei der Person eigens genannt, die Gruppe lässt sie stehen; ohne Rücklauf kein Satz dazu, im Blatt und im Archiv (Vorlage D, D10)")
    func termineInRueckfragen() throws {
        let speicher = Planungsspeicher(vorschau: nil)
        // Die Vorlage trägt den Termin m-3 ohne Gruppe für Ben (l-2).
        let entwurf = RuecknahmeLernendenPruefungen.entwurf()
        var gereicht: Lernendenbestand?
        speicher.offenerDialog = .lernende  // Die Fragen hängen am Blatt (E418).
        speicher.anliegenLoeschenFragen("m-3", in: entwurf) { gereicht = $0 }
        var frage = try #require(speicher.rueckfrage)
        // Ohne Rücklauf entfällt der Satz dazu, ohne Leerzeilen an seiner Stelle (Vorlage D, D10).
        #expect(frage.text == "Den Termin „Elterngespräch“ löschen?", Comment(rawValue: frage.text))
        speicher.rueckfrageBeantworten(true)
        #expect(gereicht == entwurf.ohneAnliegen("m-3").bestand)

        speicher.personLoeschenFragen("l-2", in: entwurf) { gereicht = $0 }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.text.contains("1 Maßnahme, 1 Termin und "), Comment(rawValue: frage.text))
        speicher.rueckfrageBeantworten(false)
        speicher.personLoeschenFragen("l-1", in: entwurf) { gereicht = $0 }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.text.contains("0 Maßnahmen und ") && !frage.text.contains("Termin"), "ohne Termine wie bisher")
        speicher.rueckfrageBeantworten(false)

        speicher.lerngruppeLoeschenFragen("g-1", in: entwurf) { gereicht = $0 }
        #expect(speicher.rueckfrage?.text.contains("ebenso ihre Maßnahmen und Termine") == true)
        speicher.rueckfrageBeantworten(false)

        // Im Archiv ebenso: ohne Rücklauf kein Satz dazu und keine Leerzeilen an seiner Stelle (Vorlage D, D10).
        let start = try #require(Tag(iso: "2025-08-04"))
        let jahr = Archivjahr(id: "j-1", schuljahr: "2025/26", archiviert: RuecknahmeLernendenPruefungen.stempel,
                              planung: Planung.leer(titel: "Prüfvektor 2025/26", start: start, wochen: 4, basis: "",
                                                    klassen: [], fachfarben: [:]),
                              lernende: entwurf)
        speicher.archivAnliegenLoeschenFragen("m-3", imJahr: "j-1", in: Archivbestand(geaendert: "", jahre: [jahr])) { _ in }
        let imArchiv = try #require(speicher.rueckfrage)
        #expect(imArchiv.text == "Den Termin „Elterngespräch“ aus dem Schuljahr 2025/26 löschen?\n\n"
                + Planungsspeicher.archivEndgueltig, Comment(rawValue: imArchiv.text))
        speicher.rueckfrageBeantworten(false)
    }

    @Test("Vereinbarungen in den Rückfragen (E811, Z-AX3-02 b): „Die Vereinbarung … löschen?“ nennt die Stände — im Blatt und im Archiv; bei der Person eigens gezählt")
    func vereinbarungenInRueckfragen() throws {
        let speicher = Planungsspeicher(vorschau: nil)
        // Die Vorlage trägt die Vereinbarung v-1 „Handyregel“ für Anna (l-1) und Ben (l-2).
        let entwurf = RuecknahmeLernendenPruefungen.mitVereinbarung()
        var gereicht: Lernendenbestand?
        speicher.offenerDialog = .lernende  // Die Fragen hängen am Blatt (E418).
        speicher.anliegenLoeschenFragen("v-1", in: entwurf) { gereicht = $0 }
        var frage = try #require(speicher.rueckfrage)
        #expect(frage.text == "Die Vereinbarung „Handyregel“ löschen?\n\nMit ihr werden auch die Stände von 2 Personen "
                + "gelöscht.",
                Comment(rawValue: frage.text))
        speicher.rueckfrageBeantworten(true)
        #expect(gereicht == entwurf.ohneAnliegen("v-1").bestand)

        // Nur noch für Ben: „1 Person“ — und beim Löschen Bens geht sie mit und wird gezählt.
        let nurBen = entwurf.mitBetroffenem("v-1", "l-1", false, jetzt: RuecknahmeLernendenPruefungen.stempel)
        speicher.anliegenLoeschenFragen("v-1", in: nurBen) { gereicht = $0 }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.text.hasSuffix("\n\nMit ihr wird auch der Stand von 1 Person gelöscht."),
                Comment(rawValue: frage.text))
        speicher.rueckfrageBeantworten(false)
        speicher.personLoeschenFragen("l-2", in: nurBen) { gereicht = $0 }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.text.contains("1 Maßnahme, 1 Vereinbarung, 1 Termin und "), Comment(rawValue: frage.text))
        speicher.rueckfrageBeantworten(false)

        // Im Archiv dieselbe Zeile.
        let start = try #require(Tag(iso: "2025-08-04"))
        let planung = Planung.leer(titel: "Prüfvektor 2025/26", start: start, wochen: 4, basis: "", klassen: [], fachfarben: [:])
        let jahr = Archivjahr(id: "j-1", schuljahr: "2025/26", archiviert: RuecknahmeLernendenPruefungen.stempel,
                              planung: planung, lernende: entwurf)
        speicher.archivAnliegenLoeschenFragen("v-1", imJahr: "j-1", in: Archivbestand(geaendert: "", jahre: [jahr])) { _ in }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.text.hasPrefix("Die Vereinbarung „Handyregel“ aus dem Schuljahr 2025/26 löschen?\n\n"
                + "Mit ihr werden auch die Stände von 2 Personen gelöscht.\n\n"),
                Comment(rawValue: frage.text))
        speicher.rueckfrageBeantworten(false)
    }

    @Test("Die Löschungen im Archiv fragen am Blatt — mit Zahlen, endgültig (E276); gelöscht wird erst, wenn das Alert fort ist (B88)")
    func archivLoeschungenFragen() async throws {
        let speicher = Planungsspeicher(vorschau: nil)
        let uhr = Stelluhr()
        speicher.takt = uhr
        defer { uhr.abraeumen() }
        // Das Alert hängt, solange die Frage steht — und während es nach der Antwort ausblendet.
        let blendetAus = Merker()
        speicher.rueckfrageSichtbar = { [weak speicher] in speicher?.rueckfrage != nil || blendetAus.an }
        let start = try #require(Tag(iso: "2025-08-04"))
        let planung = Planung.leer(titel: "Prüfvektor 2025/26", start: start, wochen: 4, basis: "", klassen: [], fachfarben: [:])
        let jahr = Archivjahr(id: "j-1", schuljahr: "2025/26", archiviert: RuecknahmeLernendenPruefungen.stempel,
                              planung: planung, lernende: RuecknahmeLernendenPruefungen.entwurf())
        let archiv = Archivbestand(geaendert: "", jahre: [jahr])
        var gereicht: Archivbestand?
        speicher.offenerDialog = .lernende  // Das Archiv steht im Blatt; dort hängen die Fragen (E418).

        speicher.archivJahrLoeschenFragen("j-1", in: archiv) { gereicht = $0 }
        var frage = try #require(speicher.rueckfrage)
        #expect(frage.ort == .lernende && frage.gefahr && frage.bestaetigung == "Schuljahr löschen")
        #expect(frage.text.contains("Das Schuljahr 2025/26") && frage.text.contains("„Prüfvektor 2025/26“")
                && frage.text.contains("3 Personen") && frage.text.contains("nicht widerrufen"), Comment(rawValue: frage.text))
        // Schrieben die Handlungen noch im Klick, baute die Ansicht um, während das Alert schließt (B88).
        // Länger als der Verzug der Fortsetzung: Die Fortsetzung muss das ausblendende Alert sehen, nicht nur den Klick
        // (Z-AS2a-03).
        blendetAus.an = true
        speicher.rueckfrageBeantworten(true)
        await uhr.vorruecken(um: .seconds(1))  // über den Verzug der Fortsetzung hinaus
        #expect(gereicht == nil, "Schuljahr: solange das Alert ausblendet, noch nicht gelöscht")
        blendetAus.an = false
        await uhr.vorruecken(um: .seconds(1))
        #expect(gereicht != nil, "Schuljahr gelöscht, wenn das Alert fort ist")
        #expect(gereicht?.jahre.isEmpty == true && speicher.ausstehendeFortsetzungen == 0)
        gereicht = nil

        speicher.archivPersonLoeschenFragen("l-1", in: archiv) { gereicht = $0 }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.ort == .lernende && frage.gefahr && frage.bestaetigung == "In allen Schuljahren löschen")
        #expect(frage.text.contains("„Abel, Anna“") && frage.text.contains("allen archivierten Schuljahren")
                && frage.text.contains("1 Schuljahr") && frage.text.contains("1 Rücklauf"), Comment(rawValue: frage.text))
        blendetAus.an = true
        speicher.rueckfrageBeantworten(true)
        #expect(gereicht == nil, "Person: solange das Alert ausblendet, noch nicht gelöscht")
        blendetAus.an = false
        await uhr.vorruecken(um: .seconds(1))
        #expect(gereicht != nil, "Person gelöscht, wenn das Alert fort ist")
        #expect(gereicht?.jahre.first?.lernende?.lernende.contains { $0.id == "l-1" } == false)
        gereicht = nil

        speicher.archivAnliegenLoeschenFragen("m-1", imJahr: "j-1", in: archiv) { gereicht = $0 }
        frage = try #require(speicher.rueckfrage)
        #expect(frage.ort == .lernende && frage.gefahr && frage.bestaetigung == "Löschen")
        #expect(frage.text.contains("Die Mitteilung „Elternbrief“ aus dem Schuljahr 2025/26") && frage.text.contains("1 Rücklauf"),
                Comment(rawValue: frage.text))
        blendetAus.an = true
        speicher.rueckfrageBeantworten(true)
        #expect(gereicht == nil, "Anliegen: solange das Alert ausblendet, noch nicht gelöscht")
        blendetAus.an = false
        await uhr.vorruecken(um: .seconds(1))
        #expect(gereicht != nil, "Anliegen gelöscht, wenn das Alert fort ist")
        #expect(gereicht?.jahre.first?.lernende?.anliegen.contains { $0.id == "m-1" } == false)
    }

    @Test("Eine bestätigte Löschung im Archiv geht nie verloren: Steht bis zur Fortsetzung eine andere Frage, geschieht sie nach deren Antwort (Z-AS2a-01)")
    func archivLoeschungNieVerworfen() async throws {
        let speicher = Planungsspeicher(vorschau: nil)
        let uhr = Stelluhr()
        speicher.takt = uhr
        defer { uhr.abraeumen() }
        let blendetAus = Merker()
        speicher.rueckfrageSichtbar = { [weak speicher] in speicher?.rueckfrage != nil || blendetAus.an }
        let start = try #require(Tag(iso: "2025-08-04"))
        let planung = Planung.leer(titel: "Prüfvektor 2025/26", start: start, wochen: 4, basis: "", klassen: [], fachfarben: [:])
        let jahr = Archivjahr(id: "j-1", schuljahr: "2025/26", archiviert: RuecknahmeLernendenPruefungen.stempel,
                              planung: planung, lernende: RuecknahmeLernendenPruefungen.entwurf())
        let archiv = Archivbestand(geaendert: "", jahre: [jahr])
        var gereicht: Archivbestand?
        speicher.offenerDialog = .lernende  // Das Archiv steht im Blatt; dort hängen die Fragen (E418).
        speicher.archivPersonLoeschenFragen("l-1", in: archiv) { gereicht = $0 }
        speicher.rueckfrageBeantworten(true)
        // Gleich danach, vor der Fortsetzung, eine andere Frage — wie ⎋ bei geändertem Entwurf.
        speicher.fragen("Die Änderungen an den Lernenden verwerfen?", bestaetigung: "Verwerfen", ort: .lernende) {}
        #expect(speicher.ausstehendeFortsetzungen == 1, "die Löschung steht noch aus")
        await uhr.vorruecken(um: .seconds(1))
        #expect(speicher.ausstehendeFortsetzungen == 0, "die Fortsetzung sieht die andere Frage")
        #expect(gereicht == nil, "unter der anderen Frage noch nicht gelöscht — aber nicht verworfen")
        // Auch nach ihrer Antwort erst, wenn ihr Alert fort ist — nicht im Klick (Z-AS2a-06).
        blendetAus.an = true
        speicher.rueckfrageBeantworten(false)
        await uhr.vorruecken(um: .seconds(1))  // über den Verzug der Fortsetzung hinaus
        #expect(gereicht == nil, "solange ihr Alert ausblendet, noch nicht gelöscht")
        blendetAus.an = false
        await uhr.vorruecken(um: .seconds(1))
        #expect(gereicht != nil, "nach ihrer Antwort gelöscht")
        #expect(gereicht?.jahre.first?.lernende?.lernende.contains { $0.id == "l-1" } == false
                && speicher.ausstehendeFortsetzungen == 0)
    }

    @Test("Die Rückfrage vor „Neue Planung“ ohne Verschlüsselung hängt am Blatt „Neue Planung“ (E275)")
    func neuePlanungFragtAmBlatt() throws {
        let start = try #require(Tag(iso: "2026-08-03"))
        let speicher = Planungsspeicher(vorschau: Planung.leer(titel: "Bisher", start: start, wochen: 4, basis: "",
                                                               klassen: [], fachfarben: [:]))
        var angelegt = false
        speicher.offenerDialog = .neuePlanung  // Aus dem Blatt, an dem die Frage hängt (E418).
        speicher.neuePlanungFragen(ort: .neuePlanung) { angelegt = true }
        let frage = try #require(speicher.rueckfrage)
        #expect(frage.ort == .neuePlanung && frage.bestaetigung == "Ohne Archiv fortfahren")
        speicher.rueckfrageBeantworten(true)
        #expect(angelegt)
    }

    @Test("Im Prüfziel ohne Fenster meldet der wirkliche Weg „ohne Blatt“ (seit 2.9.8, HP7-03)")
    func wirklicherWegOhneFenster() {
        // Kein Schlüsselfenster im Prüfziel: Kein Blatt hat die Eingabe. Ohne Hauptfenster nähme `zeigen` das Netz,
        // den freien Dialog — den Weg, den die App bis v60 immer nahm.
        #expect(Dialogort.aktuell == .ohneBlatt)
    }

    @Test("E627: Ein Finder-Blatt am Blatt ist nicht breiter als das Blatt, nie schmaler als seine Mindestbreite")
    func bogenbreite() {
        // Die Werte wie gemessen: Mindestbreite 924, Blätter 1000 („Lernende“), 980 (das Vorhaben-Blatt und ⌘K seit
        // v95, E1103, E1136), 800 (⌘K bis v94), 720 (Neue Planung) (Z-AW1-02).
        #expect(Dialogort.bogenbreite(dialog: 1400, mindest: 924, blatt: 980) == 980, "am Vorhaben-Blatt von 980")
        #expect(Dialogort.bogenbreite(dialog: 1400, mindest: 924, blatt: 1000) == 1000,
                "von Hand 1400 gezogen, am Blatt „Lernende“")
        #expect(Dialogort.bogenbreite(dialog: 1400, mindest: 924, blatt: 800) == 924, "an einem 800 breiten Blatt nie unter die Mindestbreite")
        #expect(Dialogort.bogenbreite(dialog: 1400, mindest: 924, blatt: 720) == 924, "an einem 720 breiten Blatt nie unter die Mindestbreite")
        #expect(Dialogort.bogenbreite(dialog: 950, mindest: 924, blatt: 1000) == 950, "schmaler als das Blatt bleibt er, wie er ist")
    }
    @Test("HP7-03 (E2024), HP7-01: Ein Dialog des Systems am Hauptfenster zählt wie ein offenes Blatt, solange er hängt — danach ist die Sperre fort, und der Anstoß kommt genau einmal")
    func hp703SystembogenZaehltWieEinBlatt() throws {
        let start = try #require(Tag(iso: "2026-08-03"))
        let speicher = Planungsspeicher(vorschau: Planung.leer(titel: "Bogen", start: start, wochen: 4, basis: "",
                                                               klassen: Standardkurse.aufbauen([("K6a", "Informatik")]),
                                                               fachfarben: [:]))
        let vorher = Dialogort.nachDemSchliessen, davor = Dialogort.vorDemBogen
        defer {
            Dialogort.nachDemSchliessen = vorher
            Dialogort.vorDemBogen = davor
        }
        var anstoesse = 0, angekuendigt = 0
        Dialogort.nachDemSchliessen = { anstoesse += 1 }
        // Wie der Anwendungsdelegat (E2042): Der Bogen beendet die Tour, bevor er hängt.
        Dialogort.vorDemBogen = {
            angekuendigt += 1
            speicher.tourBeenden()
        }
        speicher.tourBeginnen()
        #expect(speicher.tourLaeuft, "die Tour läuft")
        #expect(!speicher.dialogOffen && !speicher.schreibstelleAktiv && Dialogort.systemdialoge == 0)
        Dialogort.systembogenAuf()
        #expect(angekuendigt == 1 && !speicher.tourLaeuft, "der Bogen beendet die Tour wie ein Blatt (E2042)")
        #expect(speicher.dialogOffen && speicher.schreibstelleAktiv && speicher.statusMussWarten, "wie ein offenes Blatt")
        #expect(Dialogort.systemboegen == 1 && Dialogort.freieDialoge == 0 && Dialogort.systemdialoge == 1)
        Dialogort.frei {
            #expect(Dialogort.systemdialoge == 2 && Dialogort.freieDialoge == 1)
        }
        #expect(anstoesse == 0, "der Bogen hängt noch: kein Anstoß nach dem freien Dialog")
        Dialogort.systembogenZu()
        #expect(!speicher.dialogOffen && !speicher.schreibstelleAktiv && !speicher.statusMussWarten)
        #expect(Dialogort.systemdialoge == 0 && anstoesse == 1)
        Dialogort.systembogenZu()
        #expect(Dialogort.systemboegen == 0 && anstoesse == 1, "ein zweiter Abschluss zählt nicht unter null")
    }

    @Test("HP7-03 (E2043, Z-BP7C-01): Hinter einem Dialog des Systems am Hauptfenster ruht der Verlauf der Planung — „Widerrufen“ und „Wiederholen“ ändern nichts, das Menü nennt keinen Schritt, danach gilt der Verlauf wieder")
    func hp703VerlaufRuhtHinterDemBogen() throws {
        let start = try #require(Tag(iso: "2026-08-03"))
        let speicher = Planungsspeicher(vorschau: Planung.leer(titel: "Bogen", start: start, wochen: 4, basis: "",
                                                               klassen: Standardkurse.aufbauen([("K6a", "Informatik")]),
                                                               fachfarben: [:]))
        let vorher = Dialogort.nachDemSchliessen, davor = Dialogort.vorDemBogen
        defer {
            Dialogort.nachDemSchliessen = vorher
            Dialogort.vorDemBogen = davor
        }
        Dialogort.nachDemSchliessen = nil
        Dialogort.vorDemBogen = nil
        speicher.titelSetzen("Bogen, geändert")
        let schritt = speicher.widerrufenTitel
        #expect(speicher.planung?.titel == "Bogen, geändert" && speicher.kannWiderrufen && schritt.hasPrefix("Widerrufen: "))
        Dialogort.systembogenAuf()
        #expect(speicher.blattVorDemSchauplatz && !speicher.kannWiderrufen, "hinter dem Bogen ruht der Verlauf")
        #expect(speicher.widerrufenTitel == "Widerrufen", "das Menü nennt keinen Schritt")
        speicher.widerrufen()
        #expect(speicher.planung?.titel == "Bogen, geändert", "„Widerrufen“ ändert hinter dem Bogen nichts")
        Dialogort.systembogenZu()
        #expect(!speicher.blattVorDemSchauplatz && speicher.kannWiderrufen && speicher.widerrufenTitel == schritt)
        speicher.widerrufen()
        #expect(speicher.planung?.titel == "Bogen" && speicher.kannWiederholen, "ohne Bogen gilt der Verlauf wieder")
        Dialogort.systembogenAuf()
        #expect(!speicher.kannWiederholen && speicher.wiederholenTitel == "Wiederholen")
        speicher.wiederholen()
        #expect(speicher.planung?.titel == "Bogen", "„Wiederholen“ ändert hinter dem Bogen nichts")
        Dialogort.systembogenZu()
        speicher.wiederholen()
        #expect(speicher.planung?.titel == "Bogen, geändert")
        #expect(Dialogort.systemboegen == 0)
    }

    @Test("R104-W1a-02 (E2064): Hinter einem Dialog des Systems am Sitzplan-Editor ruht der Verlauf des Sitzplans — „Widerrufen“ und „Wiederholen“ ändern nichts, das Menü nennt keinen Schritt, danach gilt der Verlauf wieder; ohne den Editor ändert ein Bogen an einem Blatt daran nichts")
    func r104W1a02VerlaufRuhtAmSitzplanEditor() throws {
        let start = try #require(Tag(iso: "2026-08-03"))
        let speicher = Planungsspeicher(vorschau: Planung.leer(titel: "Bogen", start: start, wochen: 4, basis: "",
                                                               klassen: Standardkurse.aufbauen([("K6a", "Informatik")]),
                                                               fachfarben: [:]))
        try #require(Dialogort.blattboegen == 0, "Vorbedingung: kein Bogen an einem Blatt gezählt")
        Dialogort.blattbogenAuf()
        #expect(Dialogort.blattbogenHaengt && !speicher.systembogenAmBlatt, "gezählt, aber kein Blatt mit eigenem Verlauf offen")
        Dialogort.blattbogenZu()
        var entwurf = RuecknahmeSitzplanPruefungen.entwurf()
        speicher.sitzplanblattUebernimmt { entwurf = $0 }
        defer { speicher.sitzplanblattGibtAb() }
        let vorher = entwurf, nachher = entwurf.umbenannt(entwurf.tische[0].id, name: "Ada Lovelace")
        speicher.sitzplanverlauf.anmelden(Schrittname.tischUmbenennen, kennung: entwurf.tische[0].id,
                                          vorher: vorher, nachher: nachher)
        entwurf = nachher
        let schritt = "Widerrufen: " + Schrittname.tischUmbenennen
        #expect(speicher.kannWiderrufen && speicher.widerrufenTitel == schritt)
        Dialogort.blattbogenAuf()
        #expect(speicher.systembogenAmBlatt && !speicher.kannWiderrufen, "hinter dem Bogen ruht der Verlauf des Sitzplans")
        #expect(speicher.widerrufenTitel == "Widerrufen", "das Menü nennt keinen Schritt")
        speicher.widerrufen()
        #expect(entwurf == nachher && speicher.sitzplanverlauf.kannZurueck, "„Widerrufen“ ändert hinter dem Bogen nichts")
        Dialogort.blattbogenZu()
        #expect(!speicher.systembogenAmBlatt && speicher.kannWiderrufen && speicher.widerrufenTitel == schritt)
        speicher.widerrufen()
        #expect(entwurf == vorher && speicher.kannWiederholen, "ohne Bogen gilt der Verlauf wieder")
        Dialogort.blattbogenAuf()
        #expect(!speicher.kannWiederholen && speicher.wiederholenTitel == "Wiederholen")
        speicher.wiederholen()
        #expect(entwurf == vorher, "„Wiederholen“ ändert hinter dem Bogen nichts")
        Dialogort.blattbogenZu()
        speicher.wiederholen()
        #expect(entwurf == nachher)
        Dialogort.blattbogenZu()
        #expect(Dialogort.blattboegen == 0 && !Dialogort.blattbogenHaengt, "ein zweiter Abschluss zählt nicht unter null")
    }

    @Test("Z-N1-06 (E2089): Hängt ein Dialog des Systems am Blatt „Lernende“, ruht der Verlauf des Blatts — das Menü nennt keinen Schritt, „Widerrufen“ und „Wiederholen“ ändern nichts")
    func zN106VerlaufRuhtAmLernendenblatt() throws {
        try #require(Ablage.istPruefstand, "die Prüfung braucht einen eigenen Ablageort (PLANUNGSORDNER)")
        let ordner = URL.temporaryDirectory.appending(component: "bogen-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let speicher = Planungsspeicher(ablage: Ablage(ordner: ordner))
        try #require(Dialogort.blattboegen == 0, "Vorbedingung: kein Bogen an einem Blatt gezählt")
        let vorher = Lernendenbestand.leer(planung: "p-1", schuljahr: "2026/27", jetzt: "2026-10-23T10:00:00Z")
        let nachher = Lernendenbestand.leer(planung: "p-1", schuljahr: "2026/27", jetzt: "2026-10-23T10:05:00Z")
        var entwurf = nachher
        speicher.lernendenblattUebernimmt { entwurf = $0 }
        defer { speicher.lernendenblattGibtAb() }
        speicher.lernendenverlauf.anmelden(Schrittname.lerngruppeAnlegen, vorher: vorher, nachher: nachher)
        let schritt = "Widerrufen: " + Schrittname.lerngruppeAnlegen
        #expect(speicher.kannWiderrufen && speicher.widerrufenTitel == schritt)
        let toene = speicher.systemtoene
        Dialogort.blattbogenAuf()
        #expect(speicher.systembogenAmBlatt && !speicher.kannWiderrufen, "hinter dem Bogen ruht der Verlauf des Blatts")
        #expect(speicher.widerrufenTitel == "Widerrufen", "das Menü nennt keinen Schritt")
        speicher.widerrufen()
        #expect(entwurf == nachher && speicher.lernendenverlauf.kannZurueck, "„Widerrufen“ ändert hinter dem Bogen nichts")
        Dialogort.blattbogenZu()
        #expect(!speicher.systembogenAmBlatt && speicher.kannWiderrufen && speicher.widerrufenTitel == schritt)
        speicher.widerrufen()
        #expect(entwurf == vorher && speicher.kannWiederholen, "ohne Bogen gilt der Verlauf wieder")
        Dialogort.blattbogenAuf()
        #expect(!speicher.kannWiederholen && speicher.wiederholenTitel == "Wiederholen")
        speicher.wiederholen()
        #expect(entwurf == vorher, "„Wiederholen“ ändert hinter dem Bogen nichts")
        Dialogort.blattbogenZu()
        speicher.wiederholen()
        #expect(entwurf == nachher && Dialogort.blattboegen == 0)
        #expect(speicher.systemtoene == toene, "wie am Sitzplan-Editor ohne Ton")
    }

    @Test("RR104-04 (E2088): Öffnet der Knopf einer Rückfrage einen Dialog des Systems, läuft er erst nach dem Schließen der Rückfrage — sonst ginge der Dialog nicht auf")
    func rr10404DialogErstNachDerRueckfrage() throws {
        // Am Quelltext: Das Alert einer Rückfrage gibt es im Prüfziel nicht. Dass die Dialoge danach wirklich stehen, misst
        // `--dialogtest` am Fenster. Erkannt wird eine Stufe: Der Knopf ruft den Dialog selbst oder eine Funktion, die ihn
        // ruft. Über zwei Funktionen hinweg findet die Prüfung nichts, ebenso in einer Rückfrage, die der Code ohne
        // `fragen(…)` selbst baut (`Rueckfrage(…)`, Z-N7-01).
        let wurzel = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung")
        var quellen: [(datei: String, text: String)] = []
        let dateien = FileManager.default.enumerator(at: wurzel, includingPropertiesForKeys: nil)
        while let datei = dateien?.nextObject() as? URL {
            guard datei.pathExtension == "swift", datei.deletingLastPathComponent().lastPathComponent != "App" else { continue }
            quellen.append((datei.lastPathComponent, HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8))))
        }
        #expect(quellen.count >= 80, "der Durchlauf hat die Quellen gelesen — \(quellen.count) Dateien")
        func wort(_ z: Character) -> Bool { z.isLetter || z.isNumber || z == "_" }
        func stellen(_ muster: String, in text: String) -> [Range<String.Index>] {
            var fund: [Range<String.Index>] = [], ab = text.startIndex
            while let stelle = text.range(of: muster, range: ab..<text.endIndex) {
                fund.append(stelle)
                ab = stelle.upperBound
            }
            return fund
        }
        // Die Funktionen, in denen ein Dialog des Systems aufgeht. Die benannten gehen über `auswahl` oder sind der Dialog.
        var oeffner: Set<String> = ["dateienWaehlen", "dateiWaehlen", "ordnerWaehlen", "Dialogort.zeigen", "Dialogort.drucken"]
        for (_, text) in quellen {
            for muster in ["Dialogort.zeigen(", "Dialogort.drucken(", "Waehlen(", "Waehlen {"] {
                for stelle in stellen(muster, in: text) {
                    let zeile = text[..<stelle.lowerBound].split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
                    guard !muster.hasPrefix("Waehlen") || zeile.contains("Systemzugriff."),
                          let kopf = text.range(of: "func ", options: .backwards, range: text.startIndex..<stelle.lowerBound)
                    else { continue }
                    oeffner.insert(String(text[kopf.upperBound...].prefix(while: wort)))
                }
            }
        }
        #expect(oeffner.isSuperset(of: ["zielWaehlen", "zugriffWaehlen", "exportSchreiben", "lernendenCSVZielWaehlen", "importDialog"]),
                "die bekannten Wege sind erkannt — \(oeffner.sorted())")
        /// Der Text von `anfang` bis zur Klammer, die ihn schließt.
        func klammer(_ text: String, ab anfang: String.Index, _ auf: Character, _ zu: Character) -> Substring {
            var tiefe = 0, stelle = anfang
            while stelle < text.endIndex {
                if text[stelle] == auf { tiefe += 1 }
                if text[stelle] == zu {
                    tiefe -= 1
                    if tiefe == 0 { return text[anfang...stelle] }
                }
                stelle = text.index(after: stelle)
            }
            return text[anfang...]
        }
        var rueckfragen = 0, mitDialog = 0, ohne: [String] = []
        for (datei, text) in quellen {
            for stelle in stellen("fragen(", in: text) {
                let davor = text[..<stelle.lowerBound]
                guard !davor.hasSuffix("func "), !(davor.last.map(wort) ?? false) else { continue }
                rueckfragen += 1
                let angaben = klammer(text, ab: text.index(before: stelle.upperBound), "(", ")")
                let rest = text[angaben.endIndex...].drop { $0.isWhitespace }
                let handlung = rest.first == "{" ? klammer(text, ab: rest.startIndex, "{", "}") : ""
                let ganz = String(angaben) + String(handlung)
                let ruft = oeffner.filter { name in
                    (stellen(name + "(", in: ganz) + stellen(name + " {", in: ganz))
                        .contains { !(ganz[..<$0.lowerBound].last.map(wort) ?? false) }
                }
                guard !ruft.isEmpty else { continue }
                mitDialog += 1
                if !angaben.contains("nachDemSchliessen: true") { ohne.append("\(datei): \(ruft.sorted())") }
            }
        }
        #expect(rueckfragen >= 30 && mitDialog >= 3, "gefunden: \(rueckfragen) Rückfragen, \(mitDialog) mit einem Dialog des Systems")
        #expect(ohne == [], "ohne `nachDemSchliessen: true` geht der Dialog nicht auf — \(ohne)")
    }

    @Test("RR104-01 (E2090): Wird eine hinter dem Dialog abgewiesene Datei danach im Dialog gewählt, steht nach „Abbrechen“ kein „nicht geöffnet“")
    func rr10401WahlImDialogVerwirftDieMeldung() async throws {
        let ordner = URL.temporaryDirectory.appending(component: "bogen-\(UUID().uuidString)", directoryHint: .isDirectory)
        let ablage = ordner.appending(component: "ablage", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ablage, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let start = try #require(Tag(iso: "2026-08-03"))
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        // Mit einer Klasse: Dann fragt die App vor dem Ersetzen.
        s.planung = Planung.leer(titel: "Geöffnet", start: start, wochen: 4, basis: "",
                                 klassen: Standardkurse.aufbauen([("K5a", "Informatik")]), fachfarben: [:])
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        var dateien: [URL] = []
        for name in ["gewaehlt", "andere"] {
            let datei = ordner.appending(component: "\(name).json")
            try Planungsdatei.schreiben(Planung.leer(titel: name, start: start, wochen: 6, basis: "",
                                                     klassen: Standardkurse.aufbauen([("K6a", "Informatik")]), fachfarben: [:])).write(to: datei)
            dateien.append(datei)
        }
        do {
            let vorher = Dialogort.nachDemSchliessen, davor = Dialogort.vorDemBogen
            defer {
                Dialogort.nachDemSchliessen = vorher
                Dialogort.vorDemBogen = davor
            }
            Dialogort.nachDemSchliessen = nil
            Dialogort.vorDemBogen = nil
            Dialogort.systembogenAuf()
            for datei in dateien { s.vonAussenOeffnen(datei) }
            Dialogort.systembogenZu()
        }
        // Wie am Dialog: erst der Anstoß aus dem Schließen, gleich danach die Wahl.
        s.vorgemerkteMeldungenZeigen()
        s.ausDialogOeffnen(dateien[0])
        let frage = try #require(s.rueckfrage, "die Frage „… wird ersetzt“")
        #expect(frage.ablehnung == "Abbrechen" && s.planung?.titel == "Geöffnet")
        s.rueckfrageBeantworten(false)
        s.vorgemerkteMeldungenZeigen()
        let andere = Planungsspeicher.dialogOffenText("andere.json")
        let gesehen = await uhr.vorruecken(bis: { s.meldungen.contains { $0.text == andere } }, hoechstens: .seconds(1))
        #expect(gesehen, "die Meldung zu einer anderen Datei bleibt — \(s.meldungen.map(\.text))")
        #expect(!s.meldungen.contains { $0.text == Planungsspeicher.dialogOffenText("gewaehlt.json") },
                "kein „nicht geöffnet“ zur gewählten Datei — \(s.meldungen.map(\.text))")
        #expect(s.planung?.titel == "Geöffnet", "abgebrochen: die Planung blieb")
        // „Lernende einlesen …“ nimmt denselben Schritt, am Quelltext gelesen: Sein Dialog geht im Prüfziel nicht auf.
        let quelle = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Speicher/Planungsspeicher+Lernende.swift"))
        let teile = quelle.components(separatedBy: "func lernendenEinlesenWaehlen() {")
        try #require(teile.count == 2, "genau ein Weg „Lernende einlesen …“")
        let rumpf = teile[1].components(separatedBy: "func ")[0]
        let verwerfen = try #require(rumpf.range(of: "vorgemerkteMeldungenVerwerfen(datei: url)"), Comment(rawValue: rumpf))
        let einlesen = try #require(rumpf.range(of: "lernendenEinlesen(von: url)"), Comment(rawValue: rumpf))
        #expect(verwerfen.lowerBound < einlesen.lowerBound, "erst verwerfen, dann einlesen")
    }

    @Test("R104-W1a-01 (E2059): Hängt ein Dialog des Systems am Hauptfenster, öffnet die App keine Datei aus Finder oder Dock — der Ton sofort, „… weil ein Dialog offen war“ erst nach dem Schließen und nur einmal; ohne Dialog geht dieselbe Datei auf")
    func r104W1a01DateiVonAussenHinterDemBogen() async throws {
        let ordner = URL.temporaryDirectory.appending(component: "bogen-\(UUID().uuidString)", directoryHint: .isDirectory)
        let ablage = ordner.appending(component: "ablage", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ablage, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let start = try #require(Tag(iso: "2026-08-03"))
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        // Ohne jeden Inhalt: Ohne die Schranke ersetzte die App diese Planung still.
        s.planung = Planung.leer(titel: "Geöffnet", start: start, wochen: 4, basis: "", klassen: [], fachfarben: [:])
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        let fremd = Planung.leer(titel: "Von draußen", start: start, wochen: 6, basis: "",
                                 klassen: Standardkurse.aufbauen([("K6a", "Informatik")]), fachfarben: [:])
        let datei = ordner.appending(component: "von-draussen.json")
        try Planungsdatei.schreiben(fremd).write(to: datei)
        let satz = "„von-draussen.json“ wurde nicht geöffnet, weil ein Dialog offen war. Bitte die Datei erneut öffnen."
        #expect(Planungsspeicher.dialogOffenText("von-draussen.json") == satz)
        let toene = s.systemtoene
        do {
            let vorher = Dialogort.nachDemSchliessen, davor = Dialogort.vorDemBogen
            defer {
                Dialogort.nachDemSchliessen = vorher
                Dialogort.vorDemBogen = davor
            }
            Dialogort.nachDemSchliessen = nil
            Dialogort.vorDemBogen = nil
            Dialogort.systembogenAuf()
            s.vonAussenOeffnen(datei)
            #expect(s.planung?.titel == "Geöffnet" && s.rueckfrage == nil && s.wartendeRueckfragen.isEmpty
                        && s.offenerDialog == nil && s.naechsterDialog == nil, "hinter dem Dialog geht nichts auf")
            #expect(s.systemtoene == toene + 1, "der Ton kommt sofort")
            #expect(!s.meldungen.contains { $0.text == satz }, "hinter dem Dialog noch keine Meldung")
            s.vonAussenOeffnen(datei)
            #expect(s.systemtoene == toene + 2 && s.planung?.titel == "Geöffnet", "ein zweiter Doppelklick: wieder nur der Ton")
            Dialogort.systembogenZu()
        }
        try #require(Dialogort.systemboegen == 0)
        s.vorgemerkteMeldungenZeigen()
        let gesehen = await uhr.vorruecken(bis: { s.meldungen.contains { $0.text == satz } }, hoechstens: .seconds(1))
        #expect(gesehen, "nach dem Schließen steht der Satz")
        let treffer = s.meldungen.filter { $0.text == satz }
        #expect(treffer.count == 1 && treffer.first?.art == .warnung, "einmal, als Warnung — \(s.meldungen.map(\.text))")
        #expect(s.planung?.titel == "Geöffnet", "die Planung blieb")
        s.vonAussenOeffnen(datei)
        #expect(s.planung?.titel == "Von draußen", "ohne Dialog geht dieselbe Datei auf — \(s.meldungen.map(\.text))")
    }

    @Test("R104-W1a-01 (E2059): Der Anwendungsdelegat gibt eine Datei aus Finder oder Dock über die Schranke am Dialog des Systems, nicht geradewegs an das Öffnen")
    func r104W1a01DelegatNimmtDieSchranke() throws {
        let quelle = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("App/UnterrichtsplanungApp.swift"))
        let teile = quelle.components(separatedBy: "func application(_ anwendung: NSApplication, open urls: [URL]) {")
        try #require(teile.count == 2, "genau ein Einstieg für geöffnete Dateien")
        let ende = try #require(teile[1].range(of: "\n    }\n"), "Ende des Einstiegs")
        let rumpf = String(teile[1][..<ende.lowerBound])
        #expect(rumpf.contains("speicher.vonAussenOeffnen(erste)") && !rumpf.contains("importieren(von:"), Comment(rawValue: rumpf))
    }

    @Test("HP7-03 (E2044, Z-BP7C-08, RR-BP7C-02): „Beenden“ prallt an einem Dialog des Systems nur ab, wenn er gezählt ist und wirklich hängt — ein Skript erfährt dann denselben Grund wie an einem Blatt")
    func hp703BeendenPralltAmBogenAb() throws {
        #expect(Planungsspeicher.beendenPralltAmBogenAb(boegen: 1, haengt: true))
        #expect(!Planungsspeicher.beendenPralltAmBogenAb(boegen: 1, haengt: false), "ein Zähler ohne Bogen hält das Beenden nicht auf")
        #expect(!Planungsspeicher.beendenPralltAmBogenAb(boegen: 0, haengt: true), "ein Blatt der App geht seinen eigenen Weg")
        let start = try #require(Tag(iso: "2026-08-03"))
        let speicher = Planungsspeicher(vorschau: Planung.leer(titel: "Bogen", start: start, wochen: 4, basis: "",
                                                               klassen: Standardkurse.aufbauen([("K6a", "Informatik")]),
                                                               fachfarben: [:]))
        let vorher = Dialogort.nachDemSchliessen, davor = Dialogort.vorDemBogen
        defer {
            Dialogort.nachDemSchliessen = vorher
            Dialogort.vorDemBogen = davor
        }
        Dialogort.nachDemSchliessen = nil
        Dialogort.vorDemBogen = nil
        // Im Prüfziel hängt kein Bogen. Der Grund für ein Skript liest darum auch den Zähler (RR-BP7C-01): Kommt das
        // Fenster erst aus dem Dock, hängt noch nichts, und ohne den Zähler hieße es, die Planung ließe sich nicht sichern.
        let ohne = speicher.beendengrundJetzt(wartete: false)
        Dialogort.systembogenAuf()
        let mit = speicher.beendengrundJetzt(wartete: false)
        Dialogort.systembogenZu()
        #expect(mit == "Ein Blatt ließ sich nicht schließen; das Beenden wurde abgelehnt.")
        #expect(ohne != mit, "ohne Bogen gilt der Grund nicht")
        #expect(Dialogort.systemboegen == 0)
    }

    @Test("HP7-03 (E2033): Im Prüfziel ohne Anwendung gibt es kein Hauptfenster für einen Bogen, und kein Dateidialog hat die Eingabe — ein gewöhnliches Fenster ist keiner")
    func hp703OhneAnwendungKeinBogenKeinDateidialog() {
        // Nur die Verneinung: Ein Dateidialog steht im Prüfziel nie vorn. Dass `dateidialogVorn` einen erkennt, misst der
        // Prüfstand am Fenster (`--uebergangstest dialogkuerzel`: „Widerrufen“ erreicht das Namensfeld).
        #expect(Dialogort.hauptfenster == nil)
        #expect(!Dialogort.dateidialogVorn() && !Dialogort.dateidialogVorn(nil))
        #expect(!Dialogort.dateidialogVorn(fenster("Hauptfenster")))
    }

    @Test("R104-W3b-02 (E2042, E2043): Die App hängt an den Bogen am Hauptfenster das Ende der Tour und das Nachführen des Menüs, an sein Schließen den Statusabruf, die vorgemerkten Meldungen und alles, was auf ein freies Fenster gewartet hat")
    func r104W3b02HakenAmBogenVerdrahtet() throws {
        // Die Prüfungen oben setzen die Haken selbst. Was die App an sie hängt, steht nur im Delegaten — am Quelltext gelesen.
        let quelle = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("App/UnterrichtsplanungApp.swift"))
        func rumpf(_ kopf: String) throws -> String {
            let teile = quelle.components(separatedBy: kopf)
            try #require(teile.count == 2, "genau eine Zuweisung „\(kopf)“")
            let ende = try #require(teile[1].range(of: "\n        }\n"), "Ende der Schließung „\(kopf)“")
            return String(teile[1][..<ende.lowerBound])
        }
        let vor = try rumpf("Dialogort.vorDemBogen = { [speicher] in")
        #expect(vor.contains("speicher.tourBeenden()") && vor.contains("Menuetitel.nachfuehren(speicher)"), Comment(rawValue: vor))
        let nach = try rumpf("Dialogort.nachDemSchliessen = { [speicher] in")
        for aufruf in ["speicher.statusNachholenWennFrei()", "speicher.vorgemerkteMeldungenZeigen()",
                       "Menuetitel.nachfuehren(speicher)", "speicher.nachAbgeloestemBlatt()"] {
            #expect(nach.contains(aufruf), "nach dem Schließen fehlt „\(aufruf)“ — \(nach)")
        }
    }

    @Test("E2017: Ein Meldungsfenster mit nur einem Knopf trägt die Überschrift „Hinweis“, mit zwei oder drei Knöpfen „Rückfrage“")
    func e2017UeberschriftNachKnoepfen() {
        #expect(Rueckfrage(text: "Nur zur Kenntnis.", bestaetigung: "OK", ablehnung: "", handlung: {}).ueberschrift == "Hinweis")
        #expect(Rueckfrage(text: "Wirklich?", bestaetigung: "Ja", handlung: {}).ueberschrift == "Rückfrage")
        #expect(Rueckfrage(text: "Wirklich?", bestaetigung: "Versiegeln", ablehnung: "Liegen lassen", handlung: {}).ueberschrift
                == "Rückfrage")
        #expect(Rueckfrage(text: "Wirklich?", bestaetigung: "Ja", weitere: "Einrichten …", handlung: {}).ueberschrift
                == "Rückfrage")
    }
}
