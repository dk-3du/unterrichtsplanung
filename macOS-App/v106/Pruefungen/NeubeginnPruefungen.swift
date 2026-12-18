// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Unser `Tag`, nicht der von `Testing`.
private typealias Tag = Unterrichtsplanung.Tag

// E1386, E1387: „Neue Planung …“ muss immer gehen — auch wenn die Ablage verschlüsselt ist und sich nicht entsperren
// lässt (Passphrase vergessen, kein Touch ID). Bis 2.9.3 lehnte „Planung anlegen“ dann ab, der gesperrte Startbildschirm
// bot nur das Entsperren. Jetzt fragt die App zuerst; bestätigt, geht die versiegelte Ablage als Ganzes, Byte für Byte, in
// einen gestempelten Unterordner `versiegelt-<Stempel>` — außerhalb des Registers, unter dem alten Schlüssel, nichts
// gelöscht — und der Start läuft wie beim ersten Mal. Das direkte Anlegen über `neuePlanung` bleibt gesperrt (Prüfung
// `startGesperrt` in VerschluesselungPruefungen.swift): Nur die Rückfrage legt beiseite. Seit E1402 gilt das auch, wenn
// eine neuere Fassung der App die Planung geschrieben hat — dann in einen Unterordner `neuere-fassung-<Stempel>`.

@Suite("E1387: Neue Planung ohne Entsperren — die versiegelte Ablage geht beiseite, nichts wird gelöscht")
@MainActor
struct NeubeginnPruefungen {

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

    private let passphrase = "Vergessen und wiedergefunden"

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "neubeginn-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func speicher(_ ordner: URL, _ merker: Merkerattrappe) -> Planungsspeicher {
        Planungsspeicher(ablage: Ablage(ordner: ordner, merker: merker))
    }

    private func anlegen(_ s: Planungsspeicher, _ titel: String) throws {
        s.neuePlanung(titel: titel, start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                      klassen: Standardkurse.aufbauen([("G7b", "Informatik")]), ersterSchultag: nil,
                      uebernahme: [], ohneMitglieder: [])
    }

    /// „Echt“ angelegt, verschlüsselt, „Echt 2“ gesichert — dazu eine versiegelte Jahresdatei unter einem eigenen Schlüssel
    /// wie im Betrieb. Gibt den Wiederherstellungsschlüssel zurück.
    private func eingerichtet(_ o: URL, _ merker: Merkerattrappe) throws -> String {
        let s = speicher(o, merker)
        s.starten()
        try anlegen(s, "Echt")
        s.jetztSichern()
        let blatt = try s.pruefverschluesselung(passphrase)
        #expect(s.aendern("Titel ändern") { $0.titel = "Echt 2" })
        s.jetztSichern()
        try Tresor.neu().versiegeln(Data("{}".utf8), inhalt: .planung, ziel: .ablage)
            .write(to: s.sicherung.ablage.lernende, options: [.atomic])
        return blatt
    }

    /// Gesperrter Start, das Entsperren abgebrochen — der Fall „Passphrase vergessen, kein Touch ID“.
    private func gesperrt(_ o: URL, _ merker: Merkerattrappe) -> Planungsspeicher {
        let s = speicher(o, merker)
        s.starten()
        // Der Start selbst ruft „Neue Planung“ nicht — kein Hinweis aus `neuePlanungOeffnen` (Z-BL7R-03).
        #expect(!s.meldungen.contains { $0.text == s.neubeginnHinweis }, "\(s.meldungen.map(\.text))")
        s.entsperrungAbbrechen()
        return s
    }

    /// Name → Inhalt jeder Datei unmittelbar in `o`, die kein Unterordner ist (Verweise gefolgt).
    private func abdruck(_ o: URL) throws -> [String: Data] {
        var ergebnis: [String: Data] = [:]
        for name in try FileManager.default.contentsOfDirectory(atPath: o.path) {
            let url = o.appending(component: name)
            var ordner: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &ordner), !ordner.boolValue else { continue }
            ergebnis[name] = try Data(contentsOf: url)
        }
        return ergebnis
    }

    private func unterordner(_ o: URL, _ vorsatz: String = "versiegelt-") throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: o.path).filter { $0.hasPrefix(vorsatz) }.sorted()
    }

    /// Eine Planung, wie sie eine neuere Fassung der App schriebe: Fassung der Datei um eins höher (E1402).
    private func neuere(_ titel: String) throws -> Data {
        let p = Planung.leer(titel: titel, start: try #require(Tag(iso: "2026-08-10")), wochen: 6, basis: "",
                             klassen: Standardkurse.aufbauen([("X1", "Mathe")]), fachfarben: [:])
        var objekt = try #require(JSONSerialization.jsonObject(with: try Planungsdatei.schreiben(p)) as? [String: Any])
        objekt["version"] = Kennwerte.dateiVersion + 1
        return try JSONSerialization.data(withJSONObject: objekt)
    }

    private func behaelter(_ url: URL) throws -> Bool { Tresor.istBehaelter(try Data(contentsOf: url)) }

    // ── Die Schranke ──────────────────────────────────────────────────────

    @Test("Angeboten nur bei gesperrter Ablage — nie während einer Freigabe, nie bei einer Blockade; seit E1402 auch ohne Kopf")
    func schranke() {
        #expect(Planungsspeicher.neubeginnMoeglich(stand: .gesperrt, freigabeOffen: false, blockade: false))
        #expect(!Planungsspeicher.neubeginnMoeglich(stand: .gesperrt, freigabeOffen: true, blockade: false),
                "Touch ID oder das Blatt stehen noch")
        #expect(!Planungsspeicher.neubeginnMoeglich(stand: .gesperrt, freigabeOffen: false, blockade: true),
                "eine Blockade hat ihren eigenen Ausweg (E67)")
        #expect(!Planungsspeicher.neubeginnMoeglich(stand: .an, freigabeOffen: false, blockade: false))
        #expect(!Planungsspeicher.neubeginnMoeglich(stand: .aus, freigabeOffen: false, blockade: false))
    }

    @Test("Gesperrt, Entsperren abgebrochen: `neuePlanungOeffnen` (der Weg von ⌘N und Werkzeugleiste) fragt zuerst — die Frage allein ändert nichts")
    func fragtZuerst() throws {
        let o = try ordner("fragt")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker)
        let vorher = try abdruck(o)
        let s = speicher(o, merker)
        s.starten()
        // Das Blatt der Freigabe steht: keine Rückfrage, kein ablehnendes Blatt — ein Hinweis (Z-BL7-06, Z-BL7-10).
        #expect(s.offenerDialog == .entsperren && !s.neubeginnMoeglich)
        s.neuePlanungOeffnen()
        #expect(s.rueckfrage == nil && s.offenerDialog == .entsperren)
        #expect(s.meldungen.last?.text == "Die Freigabe läuft noch — erst wenn sie beendet oder abgebrochen ist, lässt sich "
                + "„Neue Planung …“ wählen.")
        s.entsperrungAbbrechen()
        #expect(s.verschluesselungsstand == .gesperrt)
        #expect(s.neubeginnMoeglich)
        s.neuePlanungOeffnen()
        let frage = try #require(s.rueckfrage)
        #expect(frage.bestaetigung == "Beiseitelegen und neu beginnen")
        #expect(frage.text.contains("die App löscht nichts"), Comment(rawValue: frage.text))
        #expect(s.offenerDialog != .neuePlanung, "nicht das Blatt, das dann doch ablehnt")
        #expect(try abdruck(o) == vorher)
        s.rueckfrageBeantworten(false)
        #expect(try abdruck(o) == vorher, "abgelehnt: nichts geändert")
        #expect(try unterordner(o).isEmpty)
        #expect(s.verschluesselungsstand == .gesperrt)
    }

    @Test("Entsperrt: „Neue Planung“ öffnet wie immer das Blatt, ohne Rückfrage")
    func entsperrtOhneFrage() async throws {
        let o = try ordner("entsperrt")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker)
        let s = speicher(o, merker)
        s.starten()
        await s.entsperren(passphrase: passphrase)
        #expect(s.planung?.titel == "Echt 2")
        #expect(!s.neubeginnMoeglich)
        s.neuePlanungOeffnen()
        #expect(s.rueckfrage == nil)
        #expect(s.offenerDialog == .neuePlanung)
    }

    // ── Bestätigt ─────────────────────────────────────────────────────────

    /// Bestätigt: Jede Datei der Ablage liegt Byte für Byte im Unterordner; der Start läuft wie beim ersten Mal.
    private func neuBegonnen(_ o: URL, _ merker: Merkerattrappe) throws -> (Planungsspeicher, [String: Data], URL) {
        let vorher = try abdruck(o)
        let s = gesperrt(o, merker)
        s.neuePlanungOeffnen()
        s.rueckfrageBeantworten(true)
        let name = try #require(try unterordner(o).first, "ein Unterordner versiegelt-…")
        return (s, vorher, o.appending(component: name, directoryHint: .isDirectory))
    }

    @Test("Bestätigt: Die versiegelte Ablage liegt unverändert im Unterordner, die neue Planung entsteht und gilt nach dem Neustart")
    func bestaetigt() throws {
        let o = try ordner("bestaetigt")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker)
        #expect(Ablage(ordner: o, merker: merker).zuletztVersiegelt, "Voraussetzung: der Merker steht")
        let (s, vorher, beiseite) = try neuBegonnen(o, merker)
        #expect(vorher.keys.contains("planung.json") && vorher.keys.contains("planung-vorher.json")
                && vorher.keys.contains("lernende.json"), "\(vorher.keys.sorted())")
        #expect(try abdruck(beiseite) == vorher, "Byte für Byte, keine Datei fehlt, keine dazu")
        #expect(!FileManager.default.fileExists(atPath: s.sicherung.ablage.datei.path))
        #expect(try unterordner(o).count == 1)
        #expect(s.verschluesselungsstand == .aus)
        #expect(s.offenerDialog == .neuePlanung, "danach wie beim ersten Start")
        #expect(!Ablage(ordner: o, merker: merker).zuletztVersiegelt, "der Merker ist fort — kein Alarm über eigenem Klartext")
        let meldung = try #require(s.meldungen.last?.text)
        #expect(meldung.contains(beiseite.lastPathComponent), Comment(rawValue: meldung))
        #expect(!s.klartextAlarm && !s.sicherung.startsperre && !s.sicherung.gesperrt && !s.sicherung.gestoert)
        #expect(s.zugriff.schreibbar && s.zugriff.quelle == .einstellungen, "der Ordnerzugriff steht offen wie beim ersten Start")
        #expect(!s.entsperrungOffen, "keine Freigabe steht mehr aus")
        #expect(meldung == Planungsspeicher.neubeginnMeldung(unterordner: beiseite.lastPathComponent, nachAlarm: false))
        try anlegen(s, "Neu")
        #expect(s.planung?.titel == "Neu", "\(s.meldungen.map(\.text))")
        s.jetztSichern()
        #expect(try !behaelter(s.sicherung.ablage.datei), "die neue Planung beginnt unverschlüsselt")
        #expect(!s.sicherung.gestoert)
        let n = speicher(o, merker)
        n.starten()
        #expect(n.planung?.titel == "Neu" && !n.klartextAlarm && n.verschluesselungsstand == .aus)
        #expect(try abdruck(beiseite) == vorher, "der Unterordner bleibt, wie er war")
    }

    @Test("Die alte Planung lässt sich danach über „Öffnen …“ übernehmen — mit Passphrase oder Wiederherstellungsschlüssel",
          arguments: [false, true])
    func alteUebernehmen(mitBlatt: Bool) async throws {
        let o = try ordner("uebernehmen")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let blatt = try eingerichtet(o, merker)
        let (s, vorher, beiseite) = try neuBegonnen(o, merker)
        s.offenerDialog = nil
        s.importieren(von: beiseite.appending(component: "planung.json"))
        #expect(s.entsperrungUebernimmt, "\(s.meldungen.map(\.text))")
        if mitBlatt {
            await s.entsperren(wiederherstellung: blatt)
        } else {
            await s.entsperren(passphrase: passphrase)
        }
        #expect(s.planung?.titel == "Echt 2", "\(s.meldungen.map(\.text))")
        #expect(s.verschluesselungsstand == .an)
        #expect(try abdruck(beiseite) == vorher, "übernommen wird eine Kopie — der Unterordner bleibt")
        #expect(!FileManager.default.fileExists(atPath: s.sicherung.ablage.lernende.path),
                "nur die Planung kommt zurück — die Jahresdatei bleibt im Unterordner, wie die Rückfrage sagt (Z-BL7R-01)")
    }

    @Test("E1439, E1444 (Z-E1439-02): Nach der Übernahme über „Öffnen …“ bleibt die Sicherungskopie aus, wie die Rückfrage sagt — die Wahl ihres Ordners bleibt mit den Lesezeichen im Unterordner")
    func uebernahmeOhneKopie() async throws {
        let o = try ordner("uebernahme-kopie")
        let ziel = try ordner("uebernahme-ziel")
        defer { for x in [o, ziel] { try? FileManager.default.removeItem(at: x) } }
        let merker = Merkerattrappe()
        let alt = speicher(o, merker)
        alt.starten()
        try anlegen(alt, "Echt")
        alt.jetztSichern()
        _ = try alt.pruefverschluesselung(passphrase)
        alt.autoexportZielSetzen(ziel.path)
        alt.jetztSichern()
        #expect(alt.autoexportAktiv && !alt.autoexportOrdner.isEmpty)
        let s = gesperrt(o, merker)
        s.autoexportAktiv = true  // so läse die App den Schalter aus den Einstellungen; der Prüfstand hat keine
        s.neuePlanungOeffnen()
        s.rueckfrageBeantworten(true)
        let beiseite = o.appending(component: try #require(try unterordner(o).first), directoryHint: .isDirectory)
        s.offenerDialog = nil
        s.importieren(von: beiseite.appending(component: "planung.json"))
        #expect(s.entsperrungUebernimmt, "\(s.meldungen.map(\.text))")
        await s.entsperren(passphrase: passphrase)
        #expect(s.planung?.titel == "Echt" && s.verschluesselungsstand == .an, "\(s.meldungen.map(\.text))")
        #expect(!s.autoexportAktiv && s.autoexportOrdner.isEmpty, "die Kopie bleibt aus, ohne Ordner")
        let lesezeichen = s.sicherung.ablage.lesezeichen.lastPathComponent
        #expect(FileManager.default.fileExists(atPath: beiseite.appending(component: lesezeichen).path),
                "die Lesezeichen samt Zielordner liegen weiter im Unterordner")
    }

    @Test("Liegt schon eine neue unverschlüsselte Planung vor, sagt „Öffnen …“ den Weg: erst einschalten — danach übernimmt es die alte mit ihrer Passphrase oder ihrem Wiederherstellungsschlüssel (RR100-01)",
          arguments: [false, true])
    func alteNebenNeuer(mitBlatt: Bool) async throws {
        let o = try ordner("neben-neuer")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let blatt = try eingerichtet(o, merker)
        let (s, vorher, beiseite) = try neuBegonnen(o, merker)
        try anlegen(s, "Neu")
        s.offenerDialog = nil  // das Blatt „Neue Planung“ ist nach dem Anlegen fort
        s.jetztSichern()
        let alt = beiseite.appending(component: "planung.json")
        // Gemessen 27.11.2026, 11:49 (BL7, M4): wie vor 2.9.4 für jede versiegelte Datei neben einer Klartext-Ablage.
        s.importieren(von: alt)
        #expect(!s.entsperrungUebernimmt && s.planung?.titel == "Neu")
        #expect(s.meldungen.last?.text == "Die Datei ist verschlüsselt, die Ablage auf diesem Mac ist es nicht. Bitte zuerst "
                + "unter „Einstellungen“ die Verschlüsselung einschalten, dann die Datei erneut öffnen.")
        _ = try s.pruefverschluesselung("Eine neue Passphrase")
        s.importieren(von: alt)
        // Eingeschaltet: Die alte Datei liegt unter fremdem Schlüssel — erst ihre Passphrase, dann das Blatt
        // „Schuljahr öffnen“ wie für jede andere Planung (gemessen 11:51).
        #expect(s.offenerDialog == .entsperren && !s.entsperrungUebernimmt)
        if mitBlatt {
            await s.entsperren(wiederherstellung: blatt)
        } else {
            await s.entsperren(passphrase: passphrase)
        }
        #expect(s.offenerDialog == .schuljahrOeffnen, "\(String(describing: s.offenerDialog))")
        s.schuljahrOeffnen(gruppen: [], ohneMitglieder: [])
        #expect(s.planung?.titel == "Echt 2", "\(s.meldungen.map(\.text))")
        #expect(try abdruck(beiseite) == vorher, "der Unterordner bleibt in jedem Fall")
    }

    @Test("Danach lässt sich die Verschlüsselung neu einschalten — der Unterordner bleibt unberührt, der Neustart entsperrt")
    func einschaltenDanach() async throws {
        let o = try ordner("einschalten")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker)
        let (s, vorher, beiseite) = try neuBegonnen(o, merker)
        try anlegen(s, "Neu")
        s.jetztSichern()
        _ = try s.pruefverschluesselung("Eine neue Passphrase")
        #expect(s.verschluesselungsstand == .an)
        #expect(try behaelter(s.sicherung.ablage.datei))
        #expect(try abdruck(beiseite) == vorher, "kein Wechsel des Schutzes fasst den Unterordner an")
        let n = speicher(o, merker)
        n.starten()
        #expect(!n.blockadeOffen)
        await n.entsperren(passphrase: "Eine neue Passphrase")
        #expect(n.planung?.titel == "Neu" && !n.klartextAlarm)
        #expect(try abdruck(beiseite) == vorher)
    }

    @Test("Z-BL7-01: Scheitert eine Datei mitten im Beiseitelegen, gehen die schon verschobenen zurück — kein Unterordner bleibt")
    func rueckwegBeiTeilscheitern() throws {
        let o = try ordner("rueckweg")
        let verwaltung = FileManager.default
        let gesperrteDatei = o.appending(component: "planung.json")
        defer {
            try? verwaltung.setAttributes([.immutable: false], ofItemAtPath: gesperrteDatei.path)
            try? verwaltung.removeItem(at: o)
        }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker)
        let vorher = try abdruck(o)
        // `planung.json` kommt in der Folge nach Namen zuletzt — die übrigen sind dann schon drüben.
        #expect(vorher.keys.sorted().last == "planung.json", "\(vorher.keys.sorted())")
        let s = gesperrt(o, merker)
        try verwaltung.setAttributes([.immutable: true], ofItemAtPath: gesperrteDatei.path)
        s.neuePlanungOeffnen()
        s.rueckfrageBeantworten(true)
        #expect(try abdruck(o) == vorher, "alles wieder an seinem Platz")
        #expect(try unterordner(o).isEmpty, "der leere Unterordner ist fort")
        #expect(s.verschluesselungsstand == .gesperrt)
        #expect(Ablage(ordner: o, merker: merker).zuletztVersiegelt, "der Merker bleibt, solange die Ablage liegt")
        let meldung = try #require(s.meldungen.last)
        #expect(meldung.art == .warnung && meldung.text.hasPrefix("Die verschlüsselte Planung ließ sich nicht beiseitelegen")
                && meldung.text.hasSuffix("Die Ablage bleibt gesperrt."), Comment(rawValue: meldung.text))
    }

    @Test("Z-BL7-03: Nach einem Alarm F-23.3, Entsperren abgebrochen: Auch die unverschlüsselte Datei geht mit, die neue Planung beginnt ohne Alarm")
    func nachAlarm() throws {
        let o = try ordner("alarm")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker)
        let ablage = Ablage(ordner: o, merker: merker)
        try Planungsdatei.schreiben(Planung.leer(titel: "Fremd", start: try #require(Tag(iso: "2026-08-10")), wochen: 6,
                                                 basis: "", klassen: Standardkurse.aufbauen([("X1", "Mathe")]),
                                                 fachfarben: [:]))
            .write(to: ablage.datei, options: [.atomic])
        let s = speicher(o, merker)
        s.starten()
        #expect(s.klartextAlarm && s.verschluesselungsstand == .gesperrt, "\(s.meldungen.map(\.text))")
        s.entsperrungAbbrechen()
        let vorher = try abdruck(o)
        #expect(s.neubeginnMoeglich)
        s.neuePlanungOeffnen()
        s.rueckfrageBeantworten(true)
        let beiseite = o.appending(component: try #require(try unterordner(o).first), directoryHint: .isDirectory)
        #expect(try abdruck(beiseite) == vorher, "die unverschlüsselte Datei und die versiegelte Fassung davor, unverändert")
        #expect(s.planung == nil && s.verschluesselungsstand == .aus && !s.klartextAlarm)
        #expect(!s.sicherung.startsperre && !s.sicherung.gesperrt && !s.sicherung.gestoert)
        #expect(s.offenerDialog == .neuePlanung && s.zugriff.schreibbar && !s.entsperrungOffen)
        // Welche Datei die versiegelte Fassung ist (Z-BL7R-02).
        #expect(s.meldungen.last?.text == Planungsspeicher.neubeginnMeldung(unterordner: beiseite.lastPathComponent,
                                                                             nachAlarm: true))
        #expect(s.meldungen.last?.text.contains("die verschlüsselte Fassung als „planung-vorher.json“") == true)
        #expect(try Tresor.istBehaelter(Data(contentsOf: beiseite.appending(component: "planung-vorher.json"))))
        #expect(try !Tresor.istBehaelter(Data(contentsOf: beiseite.appending(component: "planung.json"))))
        s.jetztSichern()
        #expect(!FileManager.default.fileExists(atPath: ablage.datei.path), "ohne Planung wird nichts geschrieben")
        try anlegen(s, "Neu")
        s.jetztSichern()
        let n = speicher(o, merker)
        n.starten()
        #expect(n.planung?.titel == "Neu" && !n.klartextAlarm)
    }

    @Test("Z-BL7-05, -10: Versteckte Dateien und Verweise wandern mit, Unterordner bleiben; ein zweiter Neubeginn im selben Augenblick bekommt „-2“")
    func wasWandert() throws {
        let o = try ordner("was")
        defer { try? FileManager.default.removeItem(at: o) }
        let verwaltung = FileManager.default
        let ablage = Ablage(ordner: o)
        func belegen() throws {
            try Data("versiegelt".utf8).write(to: ablage.datei)
            try Data("versteckt".utf8).write(to: o.appending(component: ".versteckt"))
            try verwaltung.createSymbolicLink(at: o.appending(component: "verweis.json"),
                                              withDestinationURL: o.appending(component: "nirgends.json"))
        }
        try verwaltung.createDirectory(at: o.appending(component: "material"), withIntermediateDirectories: false)
        try belegen()
        let erster = try ablage.versiegeltenStandBeiseitelegen(stempel: "probe")
        #expect(erster == "versiegelt-probe")
        let drueben = try verwaltung.contentsOfDirectory(atPath: o.appending(component: erster).path).sorted()
        #expect(drueben == [".versteckt", "planung.json", "verweis.json"], "\(drueben)")
        #expect(try verwaltung.destinationOfSymbolicLink(atPath: o.appending(component: erster).appending(component: "verweis.json").path)
                .hasSuffix("nirgends.json"), "der Verweis wandert als Verweis")
        #expect(try verwaltung.contentsOfDirectory(atPath: o.path).sorted() == ["material", "versiegelt-probe"])
        try belegen()
        let zweiter = try ablage.versiegeltenStandBeiseitelegen(stempel: "probe")
        #expect(zweiter == "versiegelt-probe-2")
        #expect(try verwaltung.contentsOfDirectory(atPath: o.path).sorted() == ["material", "versiegelt-probe", "versiegelt-probe-2"])
    }

    // ── Aus einer neueren Fassung (E1402, E1405) ──────────────────────────
    // Bis v100 BL7 fasste die App eine solche Planung nicht an (B04, B07a seit v41) und bot keine neue an; ⌘N gab nur einen
    // Hinweis, der Startbildschirm zeigte „Planung verschlüsselt“ mit einem Knopf „Entsperren“, der nichts bewirkte
    // (gemessen 27.11.2026). Jetzt derselbe Weg wie oben, mit eigenem Unterordner und Wortlaut.

    @Test("Neuere Fassung, unverschlüsselt: ⌘N fragt zuerst, mit eigenem Wortlaut — die Frage allein ändert nichts")
    func neuereFragtZuerst() throws {
        let o = try ordner("neuere-fragt")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        try neuere("Neuer").write(to: Ablage(ordner: o, merker: merker).datei)
        let vorher = try abdruck(o)
        let s = speicher(o, merker)
        s.starten()
        #expect(s.ausNeuererFassung && s.neubeginnMoeglich, "\(s.meldungen.map(\.text))")
        s.neuePlanungOeffnen()
        let frage = try #require(s.rueckfrage, "\(s.meldungen.map(\.text))")
        #expect(frage.text == Planungsspeicher.neubeginnTextNeuere() && frage.bestaetigung == "Beiseitelegen und neu beginnen")
        #expect(frage.text.contains("gelöscht wird nichts") && frage.text.contains("neuere-fassung-"),
                Comment(rawValue: frage.text))
        #expect(!s.meldungen.contains { $0.text.hasPrefix("Eine neuere Fassung der App hat die Planung geschrieben") },
                "kein Hinweis mehr statt der Frage")
        #expect(s.offenerDialog != .neuePlanung)
        s.rueckfrageBeantworten(false)
        #expect(try abdruck(o) == vorher, "abgelehnt: nichts geändert")
        #expect(try unterordner(o, "neuere-fassung-").isEmpty && s.ausNeuererFassung)
    }

    @Test("Neuere Fassung, unverschlüsselt, bestätigt: alles unverändert im Unterordner „neuere-fassung-…“, die neue Planung entsteht und gilt nach dem Neustart")
    func neuereBestaetigt() throws {
        let o = try ordner("neuere-bestaetigt")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        try neuere("Neuer").write(to: Ablage(ordner: o, merker: merker).datei)
        let vorher = try abdruck(o)
        let s = speicher(o, merker)
        s.starten()
        s.neuePlanungOeffnen()
        s.rueckfrageBeantworten(true)
        let name = try #require(try unterordner(o, "neuere-fassung-").first, "\(s.meldungen.map(\.text))")
        let beiseite = o.appending(component: name, directoryHint: .isDirectory)
        #expect(try abdruck(beiseite) == vorher, "Byte für Byte")
        #expect(try unterordner(o).isEmpty, "kein Unterordner „versiegelt-…“")
        #expect(!s.ausNeuererFassung && s.verschluesselungsstand == .aus && s.planung == nil)
        #expect(s.offenerDialog == .neuePlanung, "danach wie beim ersten Start")
        #expect(s.meldungen.last?.text == Planungsspeicher.neubeginnMeldung(unterordner: name, nachAlarm: false, neuere: true))
        #expect(s.meldungen.last?.text.contains("aus der neueren Fassung") == true)
        #expect(!s.sicherung.gesperrt && !s.sicherung.startsperre && s.zugriff.schreibbar)
        try anlegen(s, "Neu")
        s.jetztSichern()
        #expect(s.planung?.titel == "Neu" && !s.sicherung.gestoert, "\(s.meldungen.map(\.text))")
        #expect(try !behaelter(s.sicherung.ablage.datei))
        let n = speicher(o, merker)
        n.starten()
        #expect(n.planung?.titel == "Neu" && n.verschluesselungsstand == .aus && !n.klartextAlarm)
        #expect(try abdruck(beiseite) == vorher, "der Unterordner bleibt, wie er war")
    }

    @Test("Neuere Fassung in der verschlüsselten Ablage: nach dem Entsperren ohne Kopf — bestätigt, gehen alle Dateien beiseite, die neue Planung beginnt unverschlüsselt")
    func neuereVerschluesselt() async throws {
        let o = try ordner("neuere-versiegelt")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = speicher(o, merker)
        s.starten()
        try anlegen(s, "Echt")
        s.jetztSichern()
        _ = try s.pruefverschluesselung(passphrase)
        s.jetztSichern()
        let tresor = try #require(s.tresor)
        try tresor.versiegeln(try neuere("Neuer"), inhalt: .planung, ziel: .ablage)
            .write(to: s.sicherung.ablage.datei, options: [.atomic])
        let vorher = try abdruck(o)
        #expect(Set(vorher.keys) == ["planung.json", "planung-vorher.json", "lesezeichen.json"], "\(vorher.keys.sorted())")
        let n = speicher(o, merker)
        n.starten()
        await n.entsperren(passphrase: passphrase)
        #expect(n.ausNeuererFassung && n.neubeginnMoeglich, "\(n.meldungen.map(\.text))")
        n.neuePlanungOeffnen()
        #expect(n.rueckfrage?.text == Planungsspeicher.neubeginnTextNeuere())
        n.rueckfrageBeantworten(true)
        let name = try #require(try unterordner(o, "neuere-fassung-").first, "\(n.meldungen.map(\.text))")
        let beiseite = o.appending(component: name, directoryHint: .isDirectory)
        #expect(try abdruck(beiseite) == vorher, "Planung, Fassung davor und Lesezeichen, unverändert")
        #expect(n.verschluesselungsstand == .aus && n.offenerDialog == .neuePlanung)
        try anlegen(n, "Neu")
        n.jetztSichern()
        #expect(n.planung?.titel == "Neu" && !n.sicherung.gestoert, "\(n.meldungen.map(\.text))")
        #expect(try !behaelter(n.sicherung.ablage.datei), "die neue Planung beginnt unverschlüsselt")
        let m = speicher(o, merker)
        m.starten()
        #expect(m.planung?.titel == "Neu" && m.verschluesselungsstand == .aus && !m.klartextAlarm,
                "\(m.meldungen.map(\.text))")
    }

    @Test("Wechselt die Lage zwischen Frage und Antwort — gefragt bei versiegelter Ablage, nach dem Entsperren aus einer neueren Fassung —, wird nichts beiseitegelegt")
    func lageGewechselt() async throws {
        let o = try ordner("neuere-wechsel")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        let s = speicher(o, merker)
        s.starten()
        try anlegen(s, "Echt")
        s.jetztSichern()
        _ = try s.pruefverschluesselung(passphrase)
        s.jetztSichern()
        let tresor = try #require(s.tresor)
        try tresor.versiegeln(try neuere("Neuer"), inhalt: .planung, ziel: .ablage)
            .write(to: s.sicherung.ablage.datei, options: [.atomic])
        let vorher = try abdruck(o)
        let n = speicher(o, merker)
        n.starten()
        n.entsperrungAbbrechen()
        #expect(n.neubeginnMoeglich && !n.ausNeuererFassung)
        n.neuePlanungOeffnen()
        let frage = try #require(n.rueckfrage)
        #expect(frage.text != Planungsspeicher.neubeginnTextNeuere(), "gefragt wurde nach der versiegelten Ablage")
        await n.entsperren(passphrase: passphrase)
        #expect(n.ausNeuererFassung && n.neubeginnMoeglich, "\(n.meldungen.map(\.text))")
        n.rueckfrageBeantworten(true)
        #expect(try abdruck(o) == vorher, "nichts verschoben")
        #expect(try unterordner(o).isEmpty)
        #expect(try unterordner(o, "neuere-fassung-").isEmpty)
        #expect(n.meldungen.last?.text == "Es wurde nichts beiseitegelegt — die Lage der Ablage hat sich seit der Frage geändert.",
                "\(n.meldungen.map(\.text))")
    }

    /// Den Bildschirm selbst (Überschrift, Text, keine Entsperren-Knöpfe) belegt das Abbild `neubeginn-neuere` am festen
    /// Halt; hier die Lage, nach der `Leerzustand` wählt (Z-BL7b-04).
    @Test("E1405: Die Lage „aus einer neueren Fassung“ — nur ohne Kopf, nicht beim gewöhnlichen gesperrten Start, nicht ohne Ablage")
    func lageNeuere() throws {
        let o = try ordner("neuere-start")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker)
        let s = gesperrt(o, merker)
        #expect(s.verschluesselungsstand == .gesperrt && !s.ausNeuererFassung, "versiegelt: der gewohnte gesperrte Start")
        let p = try ordner("neuere-start-k")
        defer { try? FileManager.default.removeItem(at: p) }
        try neuere("Neuer").write(to: Ablage(ordner: p).datei)
        let n = Planungsspeicher(ablage: Ablage(ordner: p))
        n.starten()
        #expect(n.ausNeuererFassung)
        let leer = try ordner("neuere-start-leer")
        defer { try? FileManager.default.removeItem(at: leer) }
        let l = Planungsspeicher(ablage: Ablage(ordner: leer))
        l.starten()
        #expect(!l.ausNeuererFassung && l.verschluesselungsstand == .aus)
    }

    /// Gemessen 27.11.2026 (Z-BL7b-01): „Gesperrt ohne Kopf“ entsteht nur, wo
    /// eine neuere Fassung geschrieben hat — auch ein Behälter mit neuerem Kopf gehört dazu. Hier festgehalten, damit der
    /// Startbildschirm „aus einer neueren Fassung“ nie bei einer anderen Lage erscheint.
    @Test("Z-BL7b-01: Falsche Passphrase, beschädigter Behälter, Blockade — nicht „aus einer neueren Fassung“; ein neuerer Behälterkopf schon")
    func lagenOhneKopf() async throws {
        func verschluesseltAngelegt(_ o: URL, _ merker: Merkerattrappe) throws {
            let s = speicher(o, merker)
            s.starten()
            try anlegen(s, "Echt")
            s.jetztSichern()
            _ = try s.pruefverschluesselung(passphrase)
            s.jetztSichern()
        }
        func behaelterAendern(_ url: URL, _ aendern: (inout [String: Any]) -> Void) throws {
            var objekt = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            aendern(&objekt)
            try JSONSerialization.data(withJSONObject: objekt).write(to: url, options: [.atomic])
        }
        // Falsche Passphrase, danach abgebrochen: der gewohnte gesperrte Start.
        let a = try ordner("ohnekopf-falsch")
        defer { try? FileManager.default.removeItem(at: a) }
        let ma = Merkerattrappe()
        try verschluesseltAngelegt(a, ma)
        let sa = speicher(a, ma)
        sa.starten()
        await sa.entsperren(passphrase: "Eine ganz andere Passphrase")
        #expect(sa.verschluesselungsstand == .gesperrt && !sa.ausNeuererFassung)
        sa.entsperrungAbbrechen()
        #expect(!sa.ausNeuererFassung && sa.neubeginnMoeglich)
        // Beschädigter Behälter.
        let b = try ordner("ohnekopf-beschaedigt")
        defer { try? FileManager.default.removeItem(at: b) }
        let mb = Merkerattrappe()
        try verschluesseltAngelegt(b, mb)
        try behaelterAendern(Ablage(ordner: b).datei) { $0["verfahren"] = "unbekannt" }
        let sb = speicher(b, mb)
        sb.starten()
        #expect(!sb.ausNeuererFassung, "\(sb.meldungen.map(\.text))")
        // Blockade des Wiederanlaufs (wie `blockierenderOrdner` in ErststartFolgePruefungen.swift).
        let c = try ordner("ohnekopf-blockade")
        defer { try? FileManager.default.removeItem(at: c) }
        try Data("{\"typ\":\"unterrichtsplanung\",\"version\":2,\"titel\":\"alt\"}".utf8)
            .write(to: c.appending(component: "planung.json"))
        try Data("alt".utf8).write(to: c.appending(component: "sitzplaene.json"))
        let dienst = Uebergangsdienst(ordner: c)
        #expect(dienst.vorbereiten(.erneuern, kennung: Data([3]), stempel: "s",
                                   dateien: ["planung.json": .daten(Data("neu-planung".utf8)),
                                             "sitzplaene.json": .daten(Data("neu-sitzplaene".utf8))]) == nil)
        #expect(dienst.uebergeben() == nil)
        _ = try FileManager.default.replaceItemAt(c.appending(component: "planung.json"),
                                                  withItemAt: c.appending(component: "planung.json.uebergang"),
                                                  backupItemName: "planung.json.vorgaenger",
                                                  options: [.withoutDeletingBackupItem])
        for name in [Uebergangsdienst.markenname, Uebergangsdienst.zweitschriftname] {
            try Data("{\"typ\":\"unterrichtsplanung-uebergang\",\"version\":9".utf8).write(to: c.appending(component: name))
        }
        let sc = Planungsspeicher(ablage: Ablage(ordner: c))
        sc.starten()
        #expect(sc.blockadeOffen && !sc.ausNeuererFassung && !sc.neubeginnMoeglich)
        // Ein Behälter mit neuerem Kopf: aus einer neueren Fassung — zu Recht.
        let d = try ordner("ohnekopf-kopf")
        defer { try? FileManager.default.removeItem(at: d) }
        let md = Merkerattrappe()
        try verschluesseltAngelegt(d, md)
        try behaelterAendern(Ablage(ordner: d).datei) { $0["version"] = (($0["version"] as? Int) ?? 1) + 1 }
        let sd = speicher(d, md)
        sd.starten()
        #expect(sd.ausNeuererFassung && sd.neubeginnMoeglich, "\(sd.meldungen.map(\.text))")
        #expect(sd.meldungen.last?.text.contains("neueren Fassung") == true)
    }

    @Test("Z-BL7b-02: Scheitert das Beiseitelegen bei einer Planung aus einer neueren Fassung, gehen die schon verschobenen zurück — mit eigenem Satz")
    func neuereScheitert() throws {
        let o = try ordner("neuere-scheitert")
        let verwaltung = FileManager.default
        let gesperrteDatei = o.appending(component: "planung.json")
        defer {
            try? verwaltung.setAttributes([.immutable: false], ofItemAtPath: gesperrteDatei.path)
            try? verwaltung.removeItem(at: o)
        }
        let merker = Merkerattrappe()
        try neuere("Neuer").write(to: gesperrteDatei)
        // Kommt in der Folge nach Namen vor `planung.json` — der Rückweg läuft also.
        try Data("{}".utf8).write(to: o.appending(component: "lesezeichen.json"))
        let vorher = try abdruck(o)
        let s = speicher(o, merker)
        s.starten()
        #expect(s.ausNeuererFassung)
        try verwaltung.setAttributes([.immutable: true], ofItemAtPath: gesperrteDatei.path)
        s.neuePlanungOeffnen()
        s.rueckfrageBeantworten(true)
        #expect(try abdruck(o) == vorher, "alles wieder an seinem Platz")
        #expect(try unterordner(o, "neuere-fassung-").isEmpty)
        #expect(s.ausNeuererFassung && s.verschluesselungsstand == .gesperrt)
        let meldung = try #require(s.meldungen.last)
        #expect(meldung.art == .warnung
                && meldung.text.hasPrefix("Die Planung aus der neueren Fassung ließ sich nicht beiseitelegen")
                && meldung.text.hasSuffix("Die Ablage bleibt gesperrt."), Comment(rawValue: meldung.text))
    }

    @Test("E1402: Der Unterordner trägt den Vorsatz — „neuere-fassung-…“, im selben Augenblick mit „-2“")
    func neuererUnterordner() throws {
        let o = try ordner("neuere-name")
        defer { try? FileManager.default.removeItem(at: o) }
        let ablage = Ablage(ordner: o)
        try Data("neuer".utf8).write(to: ablage.datei)
        #expect(try ablage.versiegeltenStandBeiseitelegen(stempel: "probe", vorsatz: .neuereFassung) == "neuere-fassung-probe")
        try Data("neuer".utf8).write(to: ablage.datei)
        #expect(try ablage.versiegeltenStandBeiseitelegen(stempel: "probe", vorsatz: .neuereFassung) == "neuere-fassung-probe-2")
    }

    @Test("Z-BL7R-05: Der Text, wenn der Rückweg nicht alles zurückbrachte")
    func teilscheiternText() {
        #expect(Ablage.teilscheiternText(grund: "Keine Berechtigung.", unterordner: "versiegelt-x", uebrig: ["b.json", "a.json"])
                == "Keine Berechtigung. „a.json“, „b.json“ liegen noch im Unterordner „versiegelt-x“. Bitte diese Dateien "
                   + "zurück in den Ordner der Ablage legen.")
    }

    @Test("H-D1-01 (E1432): Die Rückfrage nennt die Sicherungskopie — die Meldung danach steht nur, während das Blatt „Neue Planung“ sich öffnet")
    func rueckfrageNenntSicherungskopie() {
        let text = Planungsspeicher.neubeginnText(freigabe: "Touch ID oder das Anmeldepasswort")
        #expect(text.contains("die neue Planung beginnt ohne sie, unverschlüsselt und ohne Sicherungskopie."),
                Comment(rawValue: text))
        // Auch nach der Übernahme bleibt die Kopie aus (E1439); gesagt wird die Folge, nicht der Ort der Wahl (E1444).
        #expect(text.hasSuffix("übernehmen; Lernende und Sitzpläne bleiben dabei im Unterordner, die Sicherungskopie "
                               + "bleibt aus."), Comment(rawValue: text))
        // Seit der Neubeginn die Kopie auch dort ausschaltet (Z-E1430-01).
        let neuere = Planungsspeicher.neubeginnTextNeuere()
        #expect(neuere.contains("die neue Planung beginnt ohne sie, unverschlüsselt und ohne Sicherungskopie."),
                Comment(rawValue: neuere))
    }

    @Test("Z-E1430-01: Der Neubeginn schaltet die Sicherungskopie aus — ihr Schalter liegt in den Einstellungen und stünde sonst „an“, ohne Zielordner")
    func neubeginnSchaltetKopieAus() throws {
        let o = try ordner("kopie-aus")
        defer { try? FileManager.default.removeItem(at: o) }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker)
        let s = gesperrt(o, merker)
        // Am Prüfstand liegen keine Einstellungen; die App läse den Schalter so, wie er vor dem Beenden stand
        // (gemessen 28.11.2026 mit nachgestelltem Schalter).
        s.autoexportAktiv = true
        s.neuePlanungOeffnen()
        s.rueckfrageBeantworten(true)
        #expect(!s.autoexportAktiv && s.autoexportOrdner.isEmpty)
        s.nachwahlProbe = true
        s.freigabenNachfuehren()
        #expect(!s.ausstehendeFreigaben.contains { $0.zweck == .zielordner },
                "keine Nachwahl für einen Zielordner, der mit dem Unterordner beiseiteging")

        // Ebenso nach einer Planung aus einer neueren Fassung, hier im Klartext (ZR-E1430-03). Dass „aus“ dauerhaft in die
        // Einstellungen kommt (`kopieAktiv`, didSet), zeigt der Prüfstand nicht — nur am Code gelesen.
        let p = try ordner("kopie-aus-neuere")
        defer { try? FileManager.default.removeItem(at: p) }
        let merkerNeuere = Merkerattrappe()
        try neuere("Neuer").write(to: Ablage(ordner: p, merker: merkerNeuere).datei)
        let n = speicher(p, merkerNeuere)
        n.starten()
        n.autoexportAktiv = true
        #expect(n.ausNeuererFassung)
        n.neuePlanungOeffnen()
        n.rueckfrageBeantworten(true)
        #expect(!n.autoexportAktiv && !n.ausNeuererFassung, "\(n.meldungen.map(\.text))")
    }

    @Test("F100-08: Der Neubeginn setzt den Stand der letzten Sicherungskopie zurück — er galt der beiseitegelegten Planung, und bis 2.9.7 nannten die Einstellungen ihn weiter (RS-A3, E1849)")
    func f10008NeubeginnVergisstKopiestand() throws {
        let p = try ordner("kopiestand")
        let ziel = try ordner("kopiestand-ziel")
        defer {
            try? FileManager.default.removeItem(at: p)
            try? FileManager.default.removeItem(at: ziel)
        }
        let merker = Merkerattrappe()
        try neuere("Neuer").write(to: Ablage(ordner: p, merker: merker).datei)
        let n = speicher(p, merker)
        // Am Prüfstand liegen keine Einstellungen; die App läse den Stand beim Start aus ihnen. Nachgestellt im selben
        // Speicher, vor dem Start: eine Kopie über den Dienst. Der Zielordner muss gelten — ein leerer Pfad hieße das
        // Arbeitsverzeichnis des Prüflaufs.
        n.autoexportOrdner = ziel.path
        try #require(n.autoexportOrdner == ziel.path, "Vorbedingung: Der Zielordner gilt")
        let planung = Planung.leer(titel: "Davor", start: try #require(Tag(iso: "2026-08-03")), wochen: 10, basis: "",
                                   klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
        let kopie = try n.sicherung.kopieSchreiben(.verschluesselt(planung, Tresor.neu()), name: "Kopie.json")
        try #require(kopie.ziel.deletingLastPathComponent().resolvingSymlinksInPath().path == ziel.resolvingSymlinksInPath().path
                     && n.letzterAutoexport != nil, "Vorbedingung: Die Kopie liegt im Zielordner, der Speicher kennt ihren Stand")
        n.starten()
        try #require(n.ausNeuererFassung && n.letzterAutoexport != nil, "Vorbedingung: eine Planung aus einer neueren Fassung")
        n.autoexportAktiv = true
        n.neuePlanungOeffnen()
        n.rueckfrageBeantworten(true)
        try #require(!n.ausNeuererFassung && !n.autoexportAktiv, "Vorbedingung: neu begonnen — \(n.meldungen.map(\.text))")
        #expect(n.letzterAutoexport == nil, "die neue Planung hat noch keine Kopie")
        // Auch in den Einstellungen, sonst läse ihn der nächste Start wieder. Am Prüfstand ohne Einstellungen nur am
        // Quelltext zu sehen.
        let dienst = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Speicher/Sicherungsdienst.swift"))
        let teile = dienst.components(separatedBy: "func kopiestandVergessen() {")
        try #require(teile.count == 2, "genau eine Stelle")
        let rumpf = teile[1].components(separatedBy: "\n    }").first ?? ""
        #expect(rumpf.contains("Einstellungen.entfernen(Einstellungen.Schluessel.autoexportStand)"), "\(rumpf)")
    }

    @Test("Scheitert das Beiseitelegen (Ordner schreibgeschützt): nichts verschoben, nichts angelegt, gesperrt, mit Grund")
    func scheitert() throws {
        let o = try ordner("scheitert")
        let verwaltung = FileManager.default
        defer {
            try? verwaltung.setAttributes([.posixPermissions: 0o755], ofItemAtPath: o.path)
            try? verwaltung.removeItem(at: o)
        }
        let merker = Merkerattrappe()
        _ = try eingerichtet(o, merker)
        let vorher = try abdruck(o)
        let s = gesperrt(o, merker)
        try verwaltung.setAttributes([.posixPermissions: 0o555], ofItemAtPath: o.path)
        s.neuePlanungOeffnen()
        s.rueckfrageBeantworten(true)
        #expect(try abdruck(o) == vorher)
        #expect(try unterordner(o).isEmpty)
        #expect(s.verschluesselungsstand == .gesperrt)
        #expect(s.offenerDialog != .neuePlanung)
        let meldung = try #require(s.meldungen.last)
        #expect(meldung.art == .warnung && meldung.text.hasPrefix("Die verschlüsselte Planung ließ sich nicht beiseitelegen"),
                Comment(rawValue: meldung.text))
    }
}
