// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import Unterrichtsplanung

// ── Wurzelprüfung zu H12 (E1739): keine Zusage eines Starts bei einer Sperre aus einer neueren Fassung ─────────────
// Der Fall kam in v102 und v103 mehrfach auf, jedes Mal an einer einzelnen Stelle (H12, Q2, zuletzt die Meldung der
// gesperrten Sitzpläne). Diese Prüfung geht stattdessen die Wege, auf denen eine Sperre aus einer neueren Fassung einen
// Satz erzeugt, für Lesezeichen (Hülle), Sitzpläne und Lernende (je Hülle und Datei): Start und Entsperren, das Merken
// eines Orts, den Zielordner, „Passphrase ändern“, „Schlüssel erneuern“, die Rückfrage vor dem Aufheben und das
// Aufheben selbst. Bei den Lesezeichen gelingt das Aufheben, und die Prüfung schaltet die Verschlüsselung wieder ein.
// Danach geht sie einen weiteren Übergang (bei den Lesezeichen mit der Kopie aus einer neueren Fassung neben der
// Ablage) und zuletzt einen späteren Start. Dazu das Einschalten aus einer unverschlüsselten Planung neben Sitzplänen
// oder neben einer Jahresdatei der Lernenden aus einer neueren Fassung. `OhnePlanungPruefungen` prüft die Übernahme in
// eine Ablage ohne Planung mit demselben Muster, `GesamtreviewV103Pruefungen` die Zeile zu gesperrten Lesezeichen im
// Blatt „Verschlüsselung“ und in den Einstellungen am Quelltext, in beiden Zweigen. Die Prüfung sammelt Meldungen,
// Rückfragen, Sperrgründe, Sperrhinweise, Fehlertexte und Abweisungen und verlangt, dass keiner dieser Sätze einen
// Start oder Neustart zusagt (`sagtEinenStartZu`). Dazu die Meldung der gesperrten Sitzpläne im ganzen Wortlaut, mit
// und ohne neuere Fassung (E1814).

@Suite("H12 (E1739): Bei einer Sperre aus einer neueren Fassung sagt kein Satz einen Start oder Neustart zu")
@MainActor
struct NeuereFassungOhneStartzusagePruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfung braucht einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private let passphrase = "Ein Satz, den man behält"

    /// Sagt der Satz einen Start oder Neustart zu? Ein Muster statt fester Bruchstücke, damit auch „ein späterer Start“,
    /// „der nächste Start“, „neu startet“, „beim Start erneut“ (ZR-BO9V-01), „bei einem erneuten Start“, „wieder
    /// starten“, „Programmstart“ und „das nächste Mal“ auffallen (ZR-BO9WX-01). „Beim Start fragt die App deshalb nach
    /// der Passphrase“ (ohne Secure Enclave) bleibt erlaubt: Der Satz sagt nichts zu.
    nonisolated static let zusagemuster = [
        #"(nächst|später|erneut)\w*\s+[\w-]*start"#, #"(neu|wieder)\s*start"#, #"\bStart\w*\b[^.]*\berneut"#,
        #"bis\s+zum\s+nächsten"#, #"nächste[ns]?\s+Mal"#,
    ].joined(separator: "|")

    nonisolated static func sagtEinenStartZu(_ text: String) -> Bool {
        text.range(of: zusagemuster, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Der Rat hinter der Liste neben der Ablage für eine Datei aus einer neueren Fassung, im Wortlaut (ZR-BO9WX-09).
    nonisolated static let ratZurNeuerenDatei =
        "Diese Fassung der App kann die Datei aus einer neueren Fassung nicht lesen und lässt sie unverändert liegen."

    @Test("ZR-BO9WX-09: Der Rat hinter der Liste neben der Ablage passt zu den Gründen, in Einzahl, Mehrzahl und gemischt")
    func ratZurListeNebenDerAblage() {
        typealias Bilanz = Ablage.Nebendateienbilanz
        let neuere = Bilanz.Uebrig(name: "a.json", grund: "aus einer neueren Fassung der App", ausNeuererFassung: true)
        let zweite = Bilanz.Uebrig(name: "b.json", grund: "aus einer neueren Fassung der App", ausNeuererFassung: true)
        let andere = Bilanz.Uebrig(name: "c.json", grund: "nicht mehr da")
        let nachsehen = "Bitte im Ordner der Ablage nachsehen."
        #expect(Bilanz(uebrig: [neuere]).rat == Self.ratZurNeuerenDatei)
        #expect(Bilanz(uebrig: [neuere, zweite]).rat == "Diese Fassung der App kann die Dateien aus einer neueren Fassung "
                + "nicht lesen und lässt sie unverändert liegen.")
        #expect(Bilanz(uebrig: [andere]).rat == nachsehen)
        #expect(Bilanz(uebrig: [neuere, andere]).rat == Self.ratZurNeuerenDatei + " " + nachsehen)
        for bilanz in [Bilanz(uebrig: [neuere]), Bilanz(uebrig: [neuere, zweite, andere])] {
            #expect(!Self.sagtEinenStartZu(bilanz.rat), Comment(rawValue: bilanz.rat))
        }
    }

    @Test("ZR-BO9V-01, ZR-BO9WX-01: Das Muster erkennt die üblichen Formen einer Zusage eines Starts und lässt die Sätze ohne Zusage durch")
    func musterErkenntJedeZusage() {
        let zusagen = [
            "Bitte erneut versuchen, sobald ein späterer Start die Sitzpläne gelesen oder beiseitegelegt hat.",
            "Bis die App die Sitzpläne bei einem späteren Start lesen kann, lässt sich kein Sitzplan öffnen.",
            "Die Pläne bleiben gesperrt, bis der nächste Start sie liest.",
            "Die App liest die Sitzpläne beim nächsten Start erneut.",
            "Bitte die App neu starten.",
            "Nach einem Neustart erneut versuchen.",
            "Sobald die App neu startet, liest sie die Datei.",
            "Die App liest die Datei beim Start erneut.",
            "Bis zum nächsten Start lässt sich kein Sitzplan öffnen.",
            "Die App lässt sich erneut starten.",
            "Bei einem erneuten Start liest die App die Datei.",
            "Beim Start liest die App die Sitzpläne erneut.",
            "Bitte die App wieder starten.",
            "Beim nächsten Programmstart liest die App die Datei.",
            "Beim nächsten App-Start liest die App die Datei.",
            "Das nächste Mal liest die App die Datei.",
        ]
        for satz in zusagen { #expect(Self.sagtEinenStartZu(satz), Comment(rawValue: satz)) }
        let ohneZusage = [
            "Beim Start fragt die App deshalb nach der Passphrase.",
            "Die Sicherungskopie folgt beim nächsten Beenden.",
            "Sobald sie sich lesen lassen, fragt die App beim Start, ob sie versiegelt oder beiseitegelegt werden.",
            "Die Sitzpläne stammen aus einer neueren Fassung der App (Fassung 99) — bitte die App aktualisieren.",
            "Bitte erneut versuchen, sobald die Datei wieder lesbar ist.",
            "Neben der Ablage liegt noch: „a.json“ (aus einer neueren Fassung der App). " + Self.ratZurNeuerenDatei,
        ]
        for satz in ohneZusage { #expect(!Self.sagtEinenStartZu(satz), Comment(rawValue: satz)) }
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "neuere-fassung-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func aufraeumen(_ orte: URL...) {
        for ort in orte { try? FileManager.default.removeItem(at: ort) }
    }

    private func planung() throws -> Planung {
        var p = Planung.leer(titel: "Versiegelt", start: try #require(Tag(iso: "2026-08-03")), wochen: 4,
                             basis: "", klassen: Standardkurse.aufbauen([("K6a", "Informatik")]),
                             fachfarben: [:])
        p.eintraege = [Vorhaben(id: "e-1", klasseId: p.klassen[0].id, woche: 1, titel: "Bits",
                                text: "", erledigt: false, materialien: [], links: [])]
        return p
    }

    /// Planung mit einem Sitzplan, Zielordner samt Lesezeichen, Verschlüsselung an — wie eine Lehrkraft sie einrichtet.
    private func eingerichtet(_ ablage: Ablage, ziel: URL) throws -> Tresor {
        let erster = Planungsspeicher(ablage: ablage)
        erster.planung = try planung()
        erster.sitzplaeneLaden()
        let klasse = try #require(erster.planung?.klassen.first?.id)
        #expect(erster.sitzplanUebernehmen(Sitzplan.anordnen(klasseId: klasse, namen: ["A", "B", "C"])) == nil)
        erster.autoexportZielSetzen(ziel.path)
        _ = try erster.verschluesselungVorbereiten(passphrase: passphrase)
        _ = erster.verschluesselungEinschalten()
        return try #require(erster.tresor)
    }

    /// Dieselbe Hülle, nur die Fassung um eins höher.
    private func neuereHuelle(_ daten: Data) throws -> Data {
        let alt = String(decoding: daten, as: UTF8.self)
        let neu = alt.replacingOccurrences(of: "\"version\":\(Tresor.version),", with: "\"version\":\(Tresor.version + 1),")
        try #require(neu != alt, "die Fassung steht, wo sie erwartet wird")
        return Data(neu.utf8)
    }

    /// Alles, was der Speicher gerade zu den drei Nebendateien sagt, samt einer offenen Rückfrage.
    private func gesagt(_ s: Planungsspeicher) -> [String] {
        s.meldungen.map(\.text)
            + [s.zugriff.sperrgrund, s.sitzplaene.sperrgrund, s.sitzplaene.sperrhinweis, s.lernende.sperrhinweis,
               s.rueckfrage?.text].compactMap { $0 }
    }

    enum Datei: String, CaseIterable, Sendable {
        case lesezeichenHuelle, sitzplaeneHuelle, sitzplaeneDatei, lernendeHuelle, lernendeDatei
    }

    @Test("Die Wege bei einer Sperre aus einer neueren Fassung: Kein Satz sagt einen Start oder Neustart zu",
          arguments: Datei.allCases)
    func keinSatzSagtEinenStartZu(_ datei: Datei) async throws {
        let o = try ordner(datei.rawValue)
        let ziel = try ordner(datei.rawValue + "-ziel")
        defer { aufraeumen(o, ziel) }
        let ablage = Ablage(ordner: o)
        let tresor = try eingerichtet(ablage, ziel: ziel)
        // Die eine Datei in einer neueren Fassung.
        switch datei {
        case .lesezeichenHuelle:
            try neuereHuelle(try Data(contentsOf: ablage.lesezeichen)).write(to: ablage.lesezeichen)
        case .sitzplaeneHuelle:
            try neuereHuelle(try Data(contentsOf: ablage.sitzplaene)).write(to: ablage.sitzplaene)
        case .sitzplaeneDatei:
            let neuere = Data(#"{"plaene":{},"typ":"unterrichtsplanung-sitzplaene","version":99}"#.utf8)
            try tresor.versiegeln(neuere, inhalt: .sitzplaene, ziel: .ablage).write(to: ablage.sitzplaene)
        case .lernendeHuelle, .lernendeDatei:
            let leer = Lernendenbestand.leer(planung: "p", schuljahr: "2026/27", jetzt: "2026-09-01T08:00:00.000Z")
            var objekt = try #require(JSONSerialization.jsonObject(with: try Lernendendatei.schreiben(leer)) as? [String: Any])
            if datei == .lernendeDatei { objekt["version"] = Lernendendatei.version + 1 }
            let versiegelt = try tresor.versiegeln(try JSONSerialization.data(withJSONObject: objekt), inhalt: .lernende,
                                                   ziel: .ablage)
            let geschrieben = datei == .lernendeHuelle ? try neuereHuelle(versiegelt) : versiegelt
            try geschrieben.write(to: ablage.lernende)
        }

        // Ein späterer Start: Die Datei ist gesperrt, und zwar aus einer neueren Fassung — sonst prüfte die Prüfung nichts.
        let s = Planungsspeicher(ablage: ablage)
        s.starten()
        await s.entsperren(passphrase: passphrase)
        switch datei {
        case .lesezeichenHuelle:
            try #require(s.zugriff.sperrgrund != nil && s.zugriff.sperreAusNeuererFassung, "\(gesagt(s))")
        case .sitzplaeneHuelle, .sitzplaeneDatei:
            try #require(s.sitzplaene.sperrgrund != nil && s.sitzplaene.sperreAusNeuererFassung, "\(gesagt(s))")
        case .lernendeHuelle, .lernendeDatei:
            try #require(s.lernende.sperrhinweis != nil && s.lernende.sperreAusNeuererFassung, "\(gesagt(s))")
        }
        var texte = gesagt(s)
        // Einen Ort merken: ein Fehler nur bei gesperrten Lesezeichen.
        do { _ = try s.zugriff.merken(ziel) } catch let fehler as Ordnerzugriff.Fehler { texte.append(fehler.text) }
        // Den Zielordner wählen.
        s.autoexportZielSetzen(ziel.path)
        // Die Passphrase ändern: abgewiesen, solange etwas gesperrt ist.
        var aktuell = passphrase
        let geaendert = try s.passphraseAendern(alt: passphrase, neu: "Ein anderer Satz, den man auch behält")
        switch geaendert.ablage {
        case .zurueckgenommen(let grund):
            #expect(grund.contains("gerade nicht lesbar"), "abgewiesen wegen der Sperre — \(grund)")
            texte.append(grund)
        default: aktuell = "Ein anderer Satz, den man auch behält"
        }
        // Den Schlüssel erneuern: abgewiesen wie „Passphrase ändern“, solange etwas gesperrt ist (ZR-BO9WX-03).
        _ = try s.schluesselErneuernVorbereiten(alt: aktuell, neu: "Ein Satz für einen neuen Schlüssel")
        if case .zurueckgenommen(let grund) = s.verschluesselungEinschalten().ablage {
            #expect(grund.contains("gerade nicht lesbar"), "abgewiesen wegen der Sperre — \(grund)")
            texte.append(grund)
        } else {
            Issue.record("erwartet abgewiesen — \(gesagt(s))")
            return
        }
        // Die Rückfrage vor dem Aufheben: die Sperre der Lernendenverwaltung, sonst der Text der Rückfrage.
        texte.append(await s.lernendenAufhebenSperrePruefen() ?? s.aufhebenRueckfrage)
        // Aufheben: abgewiesen bei gesperrten Sitzplänen und Lernenden, bei gesperrten Lesezeichen gelingt es.
        if case .zurueckgenommen(let grund) = s.verschluesselungAufheben().ablage { texte.append(grund) }
        let aufgehoben = s.verschluesselungsstand == .aus
        #expect(aufgehoben == (datei == .lesezeichenHuelle), "\(gesagt(s))")
        // Nach dem Aufheben wieder einschalten.
        if aufgehoben {
            aktuell = passphrase
            _ = try s.verschluesselungVorbereiten(passphrase: aktuell)
            _ = s.verschluesselungEinschalten()
        }
        #expect(s.verschluesselungsstand == .an, "\(gesagt(s))")
        // Ein weiterer Übergang: Nach dem Wiedereinschalten liegt die Kopie aus einer neueren Fassung neben der Ablage,
        // und die Meldung nennt sie in der Liste. Ein späterer Start holt sie nicht nach (E1821).
        let zweite = "Noch ein Satz, den man auch behält"
        let vorDemUebergang = s.meldungen.count
        let wieder = try s.passphraseAendern(alt: aktuell, neu: zweite)
        if case .zurueckgenommen(let grund) = wieder.ablage {
            #expect(datei != .lesezeichenHuelle, "bei den Lesezeichen gelingt der Übergang (ZR-BO9WX-04) — \(grund)")
            texte.append(grund)
        } else {
            aktuell = zweite
        }
        var kopie: String?
        if datei == .lesezeichenHuelle {
            // Der Weg über die Liste ist erreicht, in der Meldung dieses Übergangs, mit dem kurzen Grund in der Klammer
            // (R14) und dem Rat zu einer Datei aus einer neueren Fassung (ZR-BO9WX-09).
            let kopieOderNil = try FileManager.default.contentsOfDirectory(atPath: o.path)
                .first { $0.hasPrefix("lesezeichen-beschaedigt-") }
            let name = try #require(kopieOderNil)
            kopie = name
            // Ohne gewählten Ordner für die Sicherungskopie endet die Meldung mit dem Rat (N2 b, E1894).
            let liste = "Neben der Ablage liegt noch: „\(name)“ (aus einer neueren Fassung der App). "
                + Self.ratZurNeuerenDatei
            #expect(s.meldungen.dropFirst(vorDemUebergang).contains { $0.text.hasSuffix(liste) }, "\(gesagt(s))")
        }
        texte += gesagt(s)
        // Noch ein späterer Start: entsperrt, und bei den Lesezeichen nennt er die Kopie wieder (E1821, ZR-BO9WX-04).
        let r = Planungsspeicher(ablage: ablage)
        r.starten()
        await r.entsperren(passphrase: aktuell)
        try #require(r.tresor != nil, "\(gesagt(r))")
        if let kopie {
            #expect(r.meldungen.contains { $0.text.contains("„\(kopie)“ (aus einer neueren Fassung der App). "
                                                            + Self.ratZurNeuerenDatei) }, "\(gesagt(r))")
        }
        texte += gesagt(r)

        #expect(texte.count >= 3, "die Wege haben etwas gesagt — \(texte)")
        let mitZusage = texte.filter(Self.sagtEinenStartZu)
        #expect(mitZusage.isEmpty, Comment(rawValue: mitZusage.joined(separator: "\n")))
    }

    /// Die Lagen der Sicherungskopie beim Einschalten: Ordner und Schalter, und ob sich die Kopie gleich schreiben lässt.
    enum Kopielage: CaseIterable, Sendable { case ohneOrdner, ohneOrdnerSchalterAn, schalterAus, kopieGelingt, zielordnerFehlt }

    @Test("N2 b (E1894), R104-W3b-01 (E2058): Bleibt beim Einschalten etwas offen, verspricht die Meldung die Sicherungskopie beim nächsten Beenden nur mit gewähltem Ordner und eingeschaltetem Schalter — ohne Schalter steht nur der Satz zur Statusdatei, ohne Ordner keiner", arguments: Kopielage.allCases)
    func n2bSaetzeZurSicherungskopieNurMitOrdner(_ lage: Kopielage) throws {
        let mitOrdner = lage != .ohneOrdner && lage != .ohneOrdnerSchalterAn
        let o = try ordner("n2b-\(lage)")
        let ziel = try ordner("n2b-ziel-\(lage)")
        defer { aufraeumen(o, ziel) }
        let ablage = Ablage(ordner: o)
        let erster = Planungsspeicher(ablage: ablage)
        erster.planung = try planung()
        erster.jetztSichern()
        try Data(#"{"plaene":{},"typ":"unterrichtsplanung-sitzplaene","version":99}"#.utf8).write(to: ablage.sitzplaene)
        let s = Planungsspeicher(ablage: ablage)
        s.starten()
        try #require(s.planung != nil && s.sitzplaene.sperrgrund != nil, "Vorbedingung: etwas bleibt offen — \(gesagt(s))")
        if mitOrdner {
            s.autoexportOrdner = lage == .zielordnerFehlt ? ziel.appending(component: "fehlt").path : ziel.path
        }
        s.autoexportAktiv = lage == .kopieGelingt || lage == .zielordnerFehlt || lage == .ohneOrdnerSchalterAn
        try #require(s.autoexportOrdner.isEmpty != mitOrdner, "Vorbedingung: der Ordner ist \(mitOrdner ? "gewählt" : "nicht gewählt")")
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        let meldung = try #require(s.meldungen.map(\.text).first { $0.hasPrefix("Die Verschlüsselung ist eingeschaltet.") },
                                   "\(s.meldungen.map(\.text))")
        let saetze = "Die Sicherungskopie folgt beim nächsten Beenden. Die App liest eine liegengebliebene Statusdatei "
            + "nicht mehr. Bitte in der Web App die neue Kopie öffnen."
        let nachgezogen = meldung.contains("Die App hat die Sicherungskopie")
        #expect(meldung.contains("Die Sitzpläne liegen noch im Klartext"), Comment(rawValue: meldung))
        #expect(nachgezogen == (lage == .kopieGelingt), Comment(rawValue: meldung))
        #expect(meldung.hasSuffix(saetze) == (lage == .zielordnerFehlt), Comment(rawValue: meldung))
        // Der Satz zur Web App steht nur mit den beiden anderen (Z-N6-02), und die Kopie liegt, wo die Meldung es sagt
        // (Z-N6-03).
        #expect(meldung.contains("Bitte in der Web App die neue Kopie öffnen") == (lage == .zielordnerFehlt), Comment(rawValue: meldung))
        let kopie = ziel.appending(component: s.autoexportDateiname).path
        #expect(FileManager.default.fileExists(atPath: kopie) == (lage == .kopieGelingt), Comment(rawValue: meldung))
        switch lage {
        case .ohneOrdner, .ohneOrdnerSchalterAn:
            #expect(!meldung.contains("Sicherungskopie") && !meldung.contains("Statusdatei"), Comment(rawValue: meldung))
        case .schalterAus:
            // Beim Beenden entsteht keine Kopie: Davon und von der neuen Kopie in der Web App steht nichts mehr da.
            #expect(meldung.hasSuffix(". Die App liest eine liegengebliebene Statusdatei nicht mehr."), Comment(rawValue: meldung))
            #expect(!meldung.contains("Sicherungskopie") && !meldung.contains("neue Kopie"), Comment(rawValue: meldung))
        case .kopieGelingt:
            #expect(!meldung.contains("nächsten Beenden") && !meldung.contains("liegengebliebene"), Comment(rawValue: meldung))
        case .zielordnerFehlt:
            #expect(meldung.contains("Die Sicherungskopie ist noch nicht nachgezogen"), Comment(rawValue: meldung))
        }
    }

    @Test("F103-09 Teil 3a (W9): Liegen die Sitzpläne versiegelt neben einer Planung im Klartext und ließen sich beim Start nicht beiseitelegen, sagt die Meldung des Einschaltens nicht, sie lägen im Klartext")
    func f10309VersiegelteSitzplaeneNichtImKlartext() async throws {
        let o = try ordner("w9")
        defer { aufraeumen(o) }
        let ablage = Ablage(ordner: o)
        let erster = Planungsspeicher(ablage: ablage)
        erster.planung = try planung()
        erster.jetztSichern()
        try Tresor.neu().versiegeln(Data(#"{"plaene":{},"typ":"unterrichtsplanung-sitzplaene","version":2}"#.utf8),
                                    inhalt: .sitzplaene, ziel: .ablage).write(to: ablage.sitzplaene)
        // Beim Start lässt sich die Rettungskopie nicht anlegen: Der Ordner hat kein Schreibrecht.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: o.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: o.path) }
        let s = Planungsspeicher(ablage: Ablage(ordner: o))
        s.starten()
        try #require(s.planung != nil && s.sitzplaene.sperrgrund != nil, "Vorbedingung: die Sitzpläne sind gesperrt — \(gesagt(s))")
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: o.path)
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        let meldung = try #require(s.meldungen.map(\.text).first { $0.hasPrefix("Die Verschlüsselung ist eingeschaltet.") },
                                   "\(s.meldungen.map(\.text))")
        #expect(Tresor.istBehaelter(try Data(contentsOf: ablage.sitzplaene)), "Vorbedingung: Der Behälter liegt weiter")
        #expect(!meldung.contains("im Klartext"), Comment(rawValue: meldung))
        #expect(meldung.hasSuffix("Die Sitzpläne sind versiegelt, ließen sich aber nicht beiseitelegen. Die App versucht "
                                  + "es bei einem späteren Start erneut."), Comment(rawValue: meldung))
        // Der spätere Start hält die Zusage: Er legt den Behälter beiseite.
        let r = Planungsspeicher(ablage: Ablage(ordner: o))
        r.starten()
        await r.entsperren(passphrase: passphrase)
        try #require(r.tresor != nil, "\(gesagt(r))")
        let liegend = try FileManager.default.contentsOfDirectory(atPath: o.path)
        #expect(liegend.contains { $0.hasPrefix("sitzplaene-fremd-") }, "\(liegend) — \(gesagt(r))")
    }

    @Test("V-BP7-2 (E1996): Lässt sich „sitzplaene.json“ beim Einschalten nicht lesen, nennt die Meldung keine Form — sie sagt „bleiben unangetastet“ mit dem Sperrgrund, gleich ob dort ein Behälter oder Klartext liegt", arguments: ["behaelter", "klartext"])
    func vBP72UnlesbareSitzplaeneOhneForm(_ form: String) async throws {
        let o = try ordner("v-bp7-2-" + form)
        defer { aufraeumen(o) }
        let ablage = Ablage(ordner: o)
        let erster = Planungsspeicher(ablage: ablage)
        erster.planung = try planung()
        erster.jetztSichern()
        let klar = Data(#"{"plaene":{},"typ":"unterrichtsplanung-sitzplaene","version":2}"#.utf8)
        if form == "behaelter" {
            try Tresor.neu().versiegeln(klar, inhalt: .sitzplaene, ziel: .ablage).write(to: ablage.sitzplaene)
        } else {
            try klar.write(to: ablage.sitzplaene)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: ablage.sitzplaene.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: ablage.sitzplaene.path) }
        let s = Planungsspeicher(ablage: Ablage(ordner: o))
        s.starten()
        try #require(s.planung != nil && s.sitzplaene.sperrgrund != nil, "Vorbedingung: die Sitzpläne sind gesperrt — \(gesagt(s))")
        #expect(s.sitzplaene.formAufDerPlatte == .unbekannt)
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        let meldung = try #require(s.meldungen.map(\.text).first { $0.hasPrefix("Die Verschlüsselung ist eingeschaltet.") },
                                   "\(s.meldungen.map(\.text))")
        #expect(!meldung.contains("im Klartext") && !meldung.contains("versiegelt,"), Comment(rawValue: meldung))
        #expect(meldung.hasSuffix("Die Sitzpläne bleiben unangetastet: „sitzplaene.json“ ließ sich nicht öffnen (keine "
                                  + "Berechtigung). Sobald sie sich lesen lassen, prüft die App sie bei einem späteren Start."),
                Comment(rawValue: meldung))
    }

    @Test("V-BP7-2 (E1996): Die Form auf der Platte kennt drei Werte — Behälter, Klartext und unbekannt, wenn die Datei fehlt, zu groß ist oder sich nicht lesen lässt")
    func vBP72FormAufDerPlatte() throws {
        let o = try ordner("v-bp7-2-form")
        defer { aufraeumen(o) }
        let ablage = Ablage(ordner: o)
        let dienst = Planungsspeicher(ablage: ablage).sitzplaene
        #expect(dienst.formAufDerPlatte == .unbekannt, "ohne Datei")
        let klar = Data(#"{"plaene":{},"typ":"unterrichtsplanung-sitzplaene","version":2}"#.utf8)
        try klar.write(to: ablage.sitzplaene)
        #expect(dienst.formAufDerPlatte == .klartext)
        try Tresor.neu().versiegeln(klar, inhalt: .sitzplaene, ziel: .ablage).write(to: ablage.sitzplaene)
        #expect(dienst.formAufDerPlatte == .behaelter)
        try Data(count: Sitzplandienst.hoechstgroesse + 1).write(to: ablage.sitzplaene)
        #expect(dienst.formAufDerPlatte == .unbekannt, "zu groß")
        // Wieder die kleine Datei: Sonst wäre „unbekannt“ schon wegen der Größe wahr (Z-BP7B-07).
        try klar.write(to: ablage.sitzplaene)
        #expect(dienst.formAufDerPlatte == .klartext)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: ablage.sitzplaene.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: ablage.sitzplaene.path) }
        #expect(dienst.formAufDerPlatte == .unbekannt, "ohne Leserecht")
    }

    @Test("F104-11 (3): Eine Datei der Sitzpläne, die sich nicht als JSON deuten lässt, hat keine bekannte Form — „unbekannt“, nicht „Klartext“")
    func f10411UndeutbareSitzplaene() throws {
        // Sonst hieße es nach dem Einschalten „Die Sitzpläne liegen noch im Klartext …“, obwohl die Datei gar nicht lesbar
        // ist. Mit „unbekannt“ kommt der vorhandene Satz „Die Sitzpläne bleiben unangetastet …“ (E1996).
        let o = try ordner("f104-11-undeutbar")
        defer { aufraeumen(o) }
        let ablage = Ablage(ordner: o)
        let dienst = Planungsspeicher(ablage: ablage).sitzplaene
        try Data("kaputt{".utf8).write(to: ablage.sitzplaene)
        #expect(dienst.formAufDerPlatte == .unbekannt, "kein JSON")
        // Leer und deutbares JSON ohne den Typ bleiben Klartext, wie beim Tresor: Eine frisch angelegte Datei darf
        // beschrieben werden.
        try Data().write(to: ablage.sitzplaene)
        #expect(dienst.formAufDerPlatte == .klartext, "leer")
        try Data(#"{"plaene":{}}"#.utf8).write(to: ablage.sitzplaene)
        #expect(dienst.formAufDerPlatte == .klartext, "JSON ohne Typ")
    }

    @Test("E1821: Einschalten neben Sitzplänen im Klartext aus einer neueren Fassung — kein Satz sagt einen Start oder Neustart zu")
    func einschaltenNebenSitzplaenenAusEinerNeuerenFassung() async throws {
        let o = try ordner("einschalten-klartext")
        defer { aufraeumen(o) }
        let ablage = Ablage(ordner: o)
        let erster = Planungsspeicher(ablage: ablage)
        erster.planung = try planung()
        erster.jetztSichern()
        try Data(#"{"plaene":{},"typ":"unterrichtsplanung-sitzplaene","version":99}"#.utf8).write(to: ablage.sitzplaene)
        let s = Planungsspeicher(ablage: ablage)
        s.starten()
        try #require(s.planung != nil && s.sitzplaene.sperrgrund != nil && s.sitzplaene.sperreAusNeuererFassung,
                     "\(gesagt(s))")
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        var texte = gesagt(s)
        // Die ganze Meldung: Der Satz zu den Sitzplänen sagt selbst, was gilt; ein Satz zum nächsten Start folgt nicht.
        #expect(s.verschluesselungsstand == .an && texte.contains("Die Verschlüsselung ist eingeschaltet. Die Ablage auf "
                    + "diesem Mac, 1 älterer Stand daneben und die Lesezeichen sind jetzt verschlüsselt. Die Sitzpläne liegen "
                    + "noch im Klartext: Die Sitzpläne stammen aus einer neueren Fassung der App (Fassung 99) — bitte die App "
                    + "aktualisieren. Sobald sie sich lesen lassen, fragt die App beim Start, ob sie versiegelt oder "
                    + "beiseitegelegt werden."),
                Comment(rawValue: texte.joined(separator: "\n")))
        let r = Planungsspeicher(ablage: ablage)
        r.starten()
        await r.entsperren(passphrase: passphrase)
        texte += gesagt(r)
        let mitZusage = texte.filter(Self.sagtEinenStartZu)
        #expect(mitZusage.isEmpty, Comment(rawValue: mitZusage.joined(separator: "\n")))
    }

    @Test("ZR-BO9WX-05: Einschalten neben einer Jahresdatei der Lernenden aus einer neueren Fassung — kein Satz sagt einen Start oder Neustart zu")
    func einschaltenNebenLernendenAusEinerNeuerenFassung() async throws {
        let o = try ordner("einschalten-lernende")
        let quelle = try ordner("einschalten-lernende-quelle")
        let quellziel = try ordner("einschalten-lernende-quellziel")
        defer { aufraeumen(o, quelle, quellziel) }
        // Eine versiegelte Jahresdatei in einer neueren Hülle, gebaut in einer anderen Ablage.
        let anderer = try eingerichtet(Ablage(ordner: quelle), ziel: quellziel)
        let leer = Lernendenbestand.leer(planung: "p", schuljahr: "2026/27", jetzt: "2026-09-01T08:00:00.000Z")
        let versiegelt = try anderer.versiegeln(try Lernendendatei.schreiben(leer), inhalt: .lernende, ziel: .ablage)
        let ablage = Ablage(ordner: o)
        let erster = Planungsspeicher(ablage: ablage)
        erster.planung = try planung()
        erster.jetztSichern()
        try neuereHuelle(versiegelt).write(to: ablage.lernende)
        let s = Planungsspeicher(ablage: ablage)
        s.starten()
        try #require(s.planung != nil && s.verschluesselungsstand == .aus, "\(gesagt(s))")
        _ = try s.verschluesselungVorbereiten(passphrase: passphrase)
        _ = s.verschluesselungEinschalten()
        var texte = gesagt(s)
        #expect(s.verschluesselungsstand == .an, "\(texte)")
        // Die Jahresdatei liegt, gesperrt aus einer neueren Fassung — sonst prüfte die Prüfung nichts.
        try #require(s.lernende.sperrhinweis != nil && s.lernende.sperreAusNeuererFassung, "\(texte)")
        let r = Planungsspeicher(ablage: ablage)
        r.starten()
        await r.entsperren(passphrase: passphrase)
        try #require(r.tresor != nil, "\(gesagt(r))")
        texte += gesagt(r)
        let mitZusage = texte.filter(Self.sagtEinenStartZu)
        #expect(mitZusage.isEmpty, Comment(rawValue: mitZusage.joined(separator: "\n")))
    }

    @Test("E1814: Die Meldung gesperrter Sitzpläne im ganzen Wortlaut — aus einer neueren Fassung ohne Satz zum Start, sonst mit beiden Wegen eines späteren Starts")
    func meldungGesperrterSitzplaene() async throws {
        let o = try ordner("sitzplaene-meldung")
        let ziel = try ordner("sitzplaene-meldung-ziel")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Ablage(ordner: o).sitzplaene.path)
            aufraeumen(o, ziel)
        }
        let ablage = Ablage(ordner: o)
        _ = try eingerichtet(ablage, ziel: ziel)
        let gueltig = try Data(contentsOf: ablage.sitzplaene)

        // Aus einer neueren Fassung: Der Grund rät zum Aktualisieren, die Meldung sagt, was bis dahin gilt.
        try neuereHuelle(gueltig).write(to: ablage.sitzplaene)
        let zweiter = Planungsspeicher(ablage: ablage)
        zweiter.starten()
        await zweiter.entsperren(passphrase: passphrase)
        let neuere = "Die Sitzpläne bleiben unangetastet: Der Behälter stammt aus einer neueren Fassung "
            + "(\(Tresor.version + 1)) und bleibt unangetastet — bitte die App aktualisieren. Bis dahin lässt sich kein "
            + "Sitzplan öffnen."
        #expect(zweiter.meldungen.map(\.text).contains(neuere), Comment(rawValue: gesagt(zweiter).joined(separator: "\n")))

        // Erst nach dem Start unlesbar: Ein späterer Start liest die Sitzpläne oder legt sie beiseite.
        try gueltig.write(to: ablage.sitzplaene)
        let dritter = Planungsspeicher(ablage: ablage)
        dritter.starten()
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: ablage.sitzplaene.path)
        await dritter.entsperren(passphrase: passphrase)
        #expect(dritter.sitzplaene.sperrgrund != nil && !dritter.sitzplaene.sperreAusNeuererFassung, "\(gesagt(dritter))")
        let unlesbar = "Die Sitzpläne bleiben unangetastet: „sitzplaene.json“ ließ sich nicht öffnen (keine Berechtigung). "
            + "Bis die App die Sitzpläne bei einem späteren Start lesen oder beiseitelegen kann, lässt sich kein Sitzplan "
            + "öffnen."
        #expect(dritter.meldungen.map(\.text).contains(unlesbar), Comment(rawValue: gesagt(dritter).joined(separator: "\n")))
    }
}
