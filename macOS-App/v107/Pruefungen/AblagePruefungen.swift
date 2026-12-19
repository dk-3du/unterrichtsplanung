// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@testable import Unterrichtsplanung

/// Der Schreibweg auf die Platte — geprüft an einer eigenen Ablage, damit
/// `Ablage.shared` und der Ordner des Prüflaufs unberührt bleiben.
@Suite("Ablage")
struct AblagePruefungen {

    private func ablage() throws -> (Ablage, URL) {
        let ordner = URL.temporaryDirectory
            .appending(component: "ablage-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return (Ablage(ordner: ordner), ordner)
    }

    private func inhalt(_ ziel: URL) -> String? {
        (try? Data(contentsOf: ziel)).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Ein Klartext, wie ihn nur diese App schreibt: JSON. Seit E108 sperrt der
    /// Formwächter, was sich nicht deuten lässt — ein bloßes Wort in der
    /// Planungsdatei wäre kein Klartext mehr, sondern ungewiss.
    private func probe(_ wort: String) -> Data { Data("{\"probe\":\"\(wort)\"}".utf8) }

    private func probenwort(_ ziel: URL) -> String? {
        guard let roh = try? Data(contentsOf: ziel),
              let objekt = try? JSONSerialization.jsonObject(with: roh) as? [String: Any] else { return nil }
        return objekt["probe"] as? String
    }

    @Test("Im Prüfziel gibt es ohne PLANUNGSORDNER einen eigenen Ort — nie Application Support")
    func pruefziel() {
        #expect(Ablage.imPruefziel, "diese Prüfung läuft im Prüfziel")
        #expect(Ablage.istPruefstand)
        #expect(Ablage.ablageort(umgebung: "/tmp/eigener", imPruefziel: true).path == "/tmp/eigener")
        let eigen = Ablage.ablageort(umgebung: "", imPruefziel: true)
        #expect(eigen.path.hasPrefix(URL.temporaryDirectory.path))
        #expect(eigen.lastPathComponent.hasPrefix("Unterrichtsplanung-Pruefziel-"))
        let echt = Ablage.ablageort(umgebung: "", imPruefziel: false)
        #expect(echt.lastPathComponent == "Unterrichtsplanung" && echt.path.contains("Application Support"))
    }

    @Test("Der erste Schreibvorgang legt die Datei an, ohne Vorgängerfassung")
    func ersterSchreibvorgang() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }

        try ablage.schreiben(Data("eins".utf8), tresor: nil)
        #expect(inhalt(ablage.datei) == "eins")
        #expect(ablage.vorigeFassungLesen(hoechstens: Planungsdatei.hoechstgroesse) == nil)
    }

    @Test("Der zweite Schreibvorgang schiebt den bisherigen Stand zur Seite")
    func vorgaengerfassung() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }

        try ablage.schreiben(probe("eins"), tresor: nil)
        try ablage.schreiben(probe("zwei"), tresor: nil)
        #expect(probenwort(ablage.datei) == "zwei")
        #expect(ablage.vorigeFassungLesen(hoechstens: Planungsdatei.hoechstgroesse) == probe("eins"))

        try ablage.schreiben(probe("drei"), tresor: nil)
        #expect(probenwort(ablage.datei) == "drei")
        #expect(ablage.vorigeFassungLesen(hoechstens: Planungsdatei.hoechstgroesse) == probe("zwei"))
    }

    @Test("Die Nebendatei des Fortschreibens bleibt nicht liegen")
    func keineNebendatei() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }

        try ablage.schreiben(probe("eins"), tresor: nil)
        try ablage.schreiben(probe("zwei"), tresor: nil)
        let liegt = try FileManager.default.contentsOfDirectory(atPath: ordner.path)
        #expect(!liegt.contains { $0.hasSuffix(".neu") }, "übrig: \(liegt)")
    }

    @Test("Die Versiegelung der Nebendateien benennt, was übrig bleibt")
    func nebendateienBilanz() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let tresor = Tresor.neu()
        try tresor.passphraseSetzen("Ein Satz, den man behält", runden: Tresor.rundenMindestens)
        let vorher = ordner.appending(component: "planung-vorher.json")
        let unlesbar = ordner.appending(component: "planung-beschaedigt-1.json")
        let fremd = ordner.appending(component: "planung-beschaedigt-2.json")
        try Data("{\"typ\":\"unterrichtsplanung\"}".utf8).write(to: vorher)
        try Data("kein JSON".utf8).write(to: unlesbar)
        let anderer = Tresor.neu()
        try anderer.passphraseSetzen("Ein ganz anderer Satz", runden: Tresor.rundenMindestens)
        try anderer.versiegeln(Data("x".utf8), inhalt: .rohdaten, ziel: .ablage).write(to: fremd)
        // Ein eigener Behälter im Register (Z-BL8b-12): An ihm zeigt sich, was das Nachholen noch tut — neu versiegeln,
        // mit `nurAbweichende` liegen lassen —, und dass der Rückweg ihn öffnet.
        let eigen = ordner.appending(component: "planung-beschaedigt-3.json")
        let eigenVorher = try tresor.versiegeln(Data("eigen".utf8), inhalt: .rohdaten, ziel: .ablage)
        try eigenVorher.write(to: eigen)
        let verwaltung = FileManager.default
        try verwaltung.setAttributes([.posixPermissions: 0o000], ofItemAtPath: unlesbar.path)
        defer { try? verwaltung.setAttributes([.posixPermissions: 0o644], ofItemAtPath: unlesbar.path) }

        let bilanz = ablage.altbestaendeVersiegeln(mit: tresor, hoechstens: Planungsdatei.hoechstgroesse)
        // E1399: Klartext versiegelt das Nachholen nie — er stammt nicht nachweislich vom Nutzer; er zählt auch nicht.
        // Der eigene Behälter wird neu versiegelt (frische Nonce), seine Inhaltsart bleibt.
        #expect(bilanz.umgestellt == ["planung-beschaedigt-3.json"])
        let eigenNeu = try Data(contentsOf: eigen)
        #expect(eigenNeu != eigenVorher)
        #expect(try Tresor.kopfLesen(eigenNeu).inhalt == "rohdaten")
        #expect(try tresor.oeffnen(eigenNeu) == Data("eigen".utf8))
        #expect(bilanz.uebrig.map(\.name) == ["planung-beschaedigt-1.json", "planung-beschaedigt-2.json"])
        #expect(!bilanz.vollstaendig)
        #expect(bilanz.beschreibung.contains("anderen Schlüssel"))
        #expect(try Data(contentsOf: vorher) == Data("{\"typ\":\"unterrichtsplanung\"}".utf8), "bleibt, wie er ist (E1399)")

        // Nachholen beim Start: Klartext bleibt (E1399), ein Behälter unter dem
        // eigenen Schlüssel bleibt liegen, der fremde wird weiter benannt.
        try verwaltung.setAttributes([.posixPermissions: 0o644], ofItemAtPath: unlesbar.path)
        let nachgeholt = ablage.altbestaendeVersiegeln(mit: tresor, nurAbweichende: true, hoechstens: Planungsdatei.hoechstgroesse)
        #expect(nachgeholt.umgestellt.isEmpty, "der lesbare Klartext bleibt (E1399), der eigene Behälter auch (N52-03)")
        #expect(nachgeholt.uebrig.map(\.name) == ["planung-beschaedigt-2.json"])
        #expect(try Data(contentsOf: unlesbar) == Data("kein JSON".utf8))
        #expect(try Data(contentsOf: eigen) == eigenNeu, "byte-gleich: schon unter Schlüssel und Hülle der Sitzung")
        #expect(ablage.altbestaendeVersiegeln(mit: tresor, nurAbweichende: true, hoechstens: Planungsdatei.hoechstgroesse).umgestellt.isEmpty, "auch beim zweiten Lauf nichts")

        // Ein Ordner, den es nicht gibt, hat keine Nebendateien — seit 2.9.8 kein Rest mehr (N2 a, E1894); bis 2.9.7
        // stand er als übrig in der Bilanz.
        let weg = Ablage(ordner: ordner.appending(component: "gibt-es-nicht", directoryHint: .isDirectory))
        let ohneOrdner = weg.altbestaendeVersiegeln(mit: tresor, hoechstens: Planungsdatei.hoechstgroesse)
        #expect(ohneOrdner.vollstaendig && ohneOrdner.umgestellt.isEmpty, "\(ohneOrdner.uebrig)")
        // Ein Ordner, der sich nicht lesen lässt, ist kein leerer Ordner.
        let zu = ordner.appending(component: "ohne-leserecht", directoryHint: .isDirectory)
        try verwaltung.createDirectory(at: zu, withIntermediateDirectories: false)
        try verwaltung.setAttributes([.posixPermissions: 0o000], ofItemAtPath: zu.path)
        defer { try? verwaltung.setAttributes([.posixPermissions: 0o755], ofItemAtPath: zu.path) }
        let ohneLeserecht = Ablage(ordner: zu).altbestaendeVersiegeln(mit: tresor, hoechstens: Planungsdatei.hoechstgroesse)
        #expect(!ohneLeserecht.vollstaendig && ohneLeserecht.uebrig.first?.name == "ohne-leserecht"
                && ohneLeserecht.uebrig.first?.grund == Ablage.ordnerUnlesbarGrund, "\(ohneLeserecht.uebrig)")

        // Der Rückweg (die Generation des Aufhebens) benennt ebenso, was nicht
        // aufging — und schreibt nichts.
        let zurueck = ablage.generationErzeugen(neu: nil, alter: tresor, hoechstens: Planungsdatei.hoechstgroesse)
        #expect(zurueck.bilanz.umgestellt == ["planung-beschaedigt-3.json"], "nur der eigene Behälter — Klartext braucht nichts")
        #expect(zurueck.bilanz.uebrig.map(\.name) == ["planung-beschaedigt-2.json"])
        #expect(zurueck.dateien["planung-beschaedigt-3.json"] == Data("eigen".utf8))
        #expect(zurueck.dateien["planung-vorher.json"] == nil && zurueck.dateien["planung-beschaedigt-1.json"] == nil)
        #expect(try Data(contentsOf: vorher) == Data("{\"typ\":\"unterrichtsplanung\"}".utf8), "die Platte ist unberührt")
        #expect(try Data(contentsOf: eigen) == eigenNeu, "auch der Behälter: geschrieben wird nichts")
    }

    @Test("Rettungskopien der Lernendenverwaltung (v80) stehen im Register und behalten im Übergang ihre Inhaltsart")
    func lernendenkopienImRegister() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let alt = Tresor.neu()
        try alt.passphraseSetzen("Ein Satz, den man behält", runden: Tresor.rundenMindestens)
        let neu = Tresor.neu()
        try neu.passphraseSetzen("Ein anderer Satz, den man behält", runden: Tresor.rundenMindestens)
        let kopien: [(String, Tresor.Inhalt)] = [("lernende-bereinigt-1.json", .lernende), ("archiv-bereinigt-1.json", .archiv)]
        for (name, inhalt) in kopien {
            try alt.versiegeln(Data("x".utf8), inhalt: inhalt, ziel: .ablage).write(to: ordner.appending(component: name))
        }
        // Die Dateien selbst haben ihren Dienst; sie sind keine Nebendateien.
        try Data("{}".utf8).write(to: ablage.lernende)
        try Data("{}".utf8).write(to: ablage.archiv)
        #expect(ablage.lernende.lastPathComponent == "lernende.json" && ablage.archiv.lastPathComponent == "archiv.json")
        #expect(Set(try ablage.nebendateien().map(\.lastPathComponent)) == ["archiv-bereinigt-1.json", "lernende-bereinigt-1.json"])
        let generation = ablage.generationErzeugen(neu: neu, alter: alt, hoechstens: Planungsdatei.hoechstgroesse)
        for (name, inhalt) in kopien {
            let kopf = try Tresor.kopfLesen(try #require(generation.dateien[name]))
            #expect(kopf.inhalt == inhalt.rawValue && kopf.kennung == neu.kennung, "\(name)")
        }
    }

    @Test("Eine übergroße Nebendatei wird nicht gelesen, sondern benannt — beim Nachholen und in der Generation")
    func nebendateiGebunden() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let tresor = Tresor.neu()
        try tresor.passphraseSetzen("Ein Satz, den man behält", runden: Tresor.rundenMindestens)
        let gross = ordner.appending(component: "planung-vorher-2026-09-10-0900-00.json")
        try Data(repeating: UInt8(ascii: "x"), count: 5_000).write(to: gross)
        let klein = ordner.appending(component: "planung-beschaedigt-1.json")
        try Data("{}".utf8).write(to: klein)

        let hin = ablage.altbestaendeVersiegeln(mit: tresor, hoechstens: 4_096)
        #expect(hin.umgestellt.isEmpty, "Klartext versiegelt das Nachholen nie (E1399)")
        #expect(hin.uebrig.map(\.name) == [gross.lastPathComponent] && hin.beschreibung.contains("nicht gelesen"))
        #expect(try Data(contentsOf: gross).count == 5_000, "unangetastet")
        let zurueck = ablage.generationErzeugen(neu: nil, alter: tresor, hoechstens: 4_096)
        #expect(zurueck.bilanz.umgestellt.isEmpty, "der Klartext blieb Klartext (E1399)")
        #expect(zurueck.bilanz.uebrig.map(\.name) == [gross.lastPathComponent])
        #expect(zurueck.dateien["planung-beschaedigt-1.json"] == nil)
        #expect(try Data(contentsOf: klein) == Data("{}".utf8))
        // Beim Einschalten ist es die eigene, bis dahin unverschlüsselte Ablage: Die Generation nimmt die kleine Datei
        // unter den Schlüssel und benennt die große (E1399).
        let ein = ablage.generationErzeugen(neu: tresor, alter: nil, hoechstens: 4_096)
        #expect(ein.bilanz.umgestellt == ["planung-beschaedigt-1.json"] && ein.bilanz.uebrig.map(\.name) == [gross.lastPathComponent])
    }

    @Test("Ein leerer Ordner meldet keinen Bestand, kein Fehler")
    func keinBestand() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }

        guard case .keine = ablage.lesen(hoechstens: Planungsdatei.hoechstgroesse) else {
            Issue.record("erwartet war .keine")
            return
        }
        #expect(ablage.stand().zeitpunkt == nil && ablage.stand().groesse == nil)
    }

    @Test("Was geschrieben wurde, kommt unverändert zurück")
    func lesen() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }

        let planung = Planung.leer(titel: "Ablageprobe",
                                   start: try #require(Tag(iso: "2026-08-10")), wochen: 4,
                                   basis: "", klassen: [], fachfarben: [:])
        try ablage.schreiben(try Planungsdatei.schreiben(planung), tresor: nil)
        guard case .daten(let gelesen) = ablage.lesen(hoechstens: Planungsdatei.hoechstgroesse) else {
            Issue.record("erwartet war .daten")
            return
        }
        #expect(try Planungsdatei.lesen(gelesen).titel == "Ablageprobe")
    }

    @Test("Ein unlesbarer Stand wird als solcher gemeldet, nicht als leer")
    func unlesbar() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }

        // Ein Ordner an der Stelle der Datei: vorhanden, aber nicht lesbar.
        try FileManager.default.createDirectory(at: ablage.datei, withIntermediateDirectories: true)
        guard case .unlesbar = ablage.lesen(hoechstens: Planungsdatei.hoechstgroesse) else {
            Issue.record("erwartet war .unlesbar")
            return
        }
    }

    /// Die Grenze reicht der Aufrufer herein; ein Ordner oder eine Pipe an der
    /// Stelle der Datei wird gar nicht erst gelesen.
    @Test("Übergroß oder keine reguläre Datei: nicht gelesen, benannt — und die Fassung davor ebenso")
    func gebundenLesen() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        // Genau 100 Byte deutbarer Klartext.
        let hundert = probe(String(repeating: "x", count: 100 - probe("").count))
        #expect(hundert.count == 100)
        try ablage.schreiben(hundert, tresor: nil)
        guard case .zuGross(let groesse) = ablage.lesen(hoechstens: 99) else {
            Issue.record("erwartet .zuGross"); return
        }
        #expect(groesse == 100)
        guard case .daten(let gelesen) = ablage.lesen(hoechstens: 100) else {
            Issue.record("erwartet .daten"); return
        }
        #expect(gelesen.count == 100)

        try ablage.schreiben(probe("neu"), tresor: nil)
        #expect(ablage.vorigeFassungLesen(hoechstens: 100)?.count == 100)
        #expect(ablage.vorigeFassungLesen(hoechstens: 99) == nil, "die Fassung davor ist ebenso gebunden")
    }

    @Test("Gebunden gelesen: am geöffneten Objekt gemessen — gewachsen nach dem Messen, Pipe, Symlink, fehlend")
    func gebundenAmObjekt() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        try ablage.schreiben(Data(repeating: UInt8(ascii: "x"), count: 100), tresor: nil)
        func anhaengen(_ zahl: Int) {
            guard let griff = try? FileHandle(forWritingTo: ablage.datei) else { return }
            _ = try? griff.seekToEnd()
            try? griff.write(contentsOf: Data(repeating: UInt8(ascii: "y"), count: zahl))
            try? griff.close()
        }
        // Wächst die Datei zwischen Messen und Lesen über die Grenze, endet das Lesen dort.
        guard case .zuGross(let groesse) = Ablage.gebundenLesen(ablage.datei, hoechstens: 120,
                                                                 nachDemMessen: { anhaengen(50) }) else {
            Issue.record("erwartet .zuGross"); return
        }
        #expect(groesse == 150)
        // Wächst sie unter der Grenze, kommt sie, wie sie jetzt ist.
        guard case .daten(let gelesen) = Ablage.gebundenLesen(ablage.datei, hoechstens: 200,
                                                               nachDemMessen: { anhaengen(10) }) else {
            Issue.record("erwartet .daten"); return
        }
        #expect(gelesen.count == 160)
        // Eine Pipe blockiert nicht und ist keine reguläre Datei.
        let pipe = ordner.appending(component: "pipe")
        #expect(mkfifo(pipe.path, 0o600) == 0)
        guard case .unlesbar(let fehler) = Ablage.gebundenLesen(pipe, hoechstens: 100) else {
            Issue.record("erwartet .unlesbar"); return
        }
        #expect(fehler.localizedDescription.contains("keine reguläre Datei"))
        // Ein Symlink führt zu seinem Ziel; gemessen wird das Ziel (E11).
        let verweis = ordner.appending(component: "verweis.json")
        try FileManager.default.createSymbolicLink(at: verweis, withDestinationURL: ablage.datei)
        guard case .daten(let ueberVerweis) = Ablage.gebundenLesen(verweis, hoechstens: 200) else {
            Issue.record("erwartet .daten über den Verweis"); return
        }
        #expect(ueberVerweis.count == 160)
        guard case .zuGross = Ablage.gebundenLesen(verweis, hoechstens: 159) else {
            Issue.record("erwartet .zuGross über den Verweis"); return
        }
        // Fehlt die Datei: kein Bestand, kein Fehler.
        guard case .keine = Ablage.gebundenLesen(ordner.appending(component: "fehlt"), hoechstens: 10) else {
            Issue.record("erwartet .keine"); return
        }
    }

    @Test("Lässt sich die Fassung davor nicht fortschreiben, wird die Ablage trotzdem geschrieben — und der Grund benannt")
    func vorgaengerStoerung() throws {
        let (ablage, ordner) = try ablage()
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: ablage.vorherigeFassung.path)
            try? FileManager.default.removeItem(at: ordner)
        }
        try ablage.schreiben(probe("eins"), tresor: nil)
        try ablage.schreiben(probe("zwei"), tresor: nil)
        #expect(ablage.vorgaengerStoerung == nil)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: ablage.vorherigeFassung.path)
        try ablage.schreiben(probe("drei"), tresor: nil)
        #expect(probenwort(ablage.datei) == "drei", "die Ablage ist geschrieben")
        #expect(probenwort(ablage.vorherigeFassung) == "eins", "die ältere Fassung davor bleibt liegen")
        #expect(ablage.vorgaengerStoerung != nil)
        let liegt = try FileManager.default.contentsOfDirectory(atPath: ordner.path)
        #expect(!liegt.contains { $0.hasSuffix(".neu") }, "übrig: \(liegt)")
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: ablage.vorherigeFassung.path)
        try ablage.schreiben(probe("vier"), tresor: nil)
        #expect(probenwort(ablage.vorherigeFassung) == "drei" && ablage.vorgaengerStoerung == nil)
    }

    /// Was diese App nicht mehr liest, legt sie auch nicht hin: Gemessen wird,
    /// was auf die Platte ginge — bei einem Behälter der Behälter.
    @Test("Über der Schreibgrenze wird nicht geschrieben, der letzte Stand bleibt liegen")
    func gebundenSchreiben() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let eins = probe("eins")
        let grenze = eins.count
        #expect(try ablage.schreiben(eins, tresor: nil, hoechstens: grenze) == grenze)
        #expect(throws: Ablage.Schreibfehler.self) {
            try ablage.schreiben(probe("fuenf"), tresor: nil, hoechstens: grenze)
        }
        #expect(probenwort(ablage.datei) == "eins")
        #expect(ablage.vorigeFassungLesen(hoechstens: 100) == nil, "nichts fortgeschrieben")
        #expect(ablage.stand().groesse == grenze)

        let tresor = Tresor.neu()
        try tresor.passphraseSetzen("Ein Satz, den man behält", runden: Tresor.rundenMindestens)
        do {
            try ablage.schreiben(eins, tresor: tresor, hoechstens: grenze)
            Issue.record("der Behälter ist größer als sein Klartext")
        } catch let fehler as Ablage.Schreibfehler {
            #expect(fehler.groesse > grenze && fehler.grenze == grenze)
            #expect(fehler.localizedDescription.contains("nicht geschrieben"))
        }
        #expect(probenwort(ablage.datei) == "eins")

        try FileManager.default.createDirectory(at: ablage.lesezeichen, withIntermediateDirectories: false)
        guard case .unlesbar(let fehler) = ablage.lesezeichenLesen(hoechstens: 1_000_000) else {
            Issue.record("erwartet .unlesbar"); return
        }
        #expect(fehler.localizedDescription.contains("keine reguläre Datei"))
    }

    @Test("Der beschädigte Stand wird beiseitegelegt und macht den Platz frei")
    func beiseitelegen() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }

        try ablage.schreiben(Data("kaputt".utf8), tresor: nil)
        #expect(ablage.beschaedigtenStandBeiseitelegen(stempel: "2026-08-28-0130-00"))
        #expect(!FileManager.default.fileExists(atPath: ablage.datei.path))
        let liegt = try FileManager.default.contentsOfDirectory(atPath: ordner.path)
        #expect(liegt.contains("planung-beschaedigt-2026-08-28-0130-00.json"))
    }

    @Test("Zwei Störungen bekommen verschiedene Rettungskopien")
    func zweiRettungskopien() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }

        try ablage.schreiben(Data("erste".utf8), tresor: nil)
        #expect(ablage.beschaedigtenStandBeiseitelegen(stempel: "2026-08-28-0130-00"))
        try ablage.schreiben(Data("zweite".utf8), tresor: nil)
        #expect(ablage.beschaedigtenStandBeiseitelegen(stempel: "2026-08-28-0130-07"))

        let liegt = try FileManager.default.contentsOfDirectory(atPath: ordner.path)
            .filter { $0.hasPrefix("planung-beschaedigt-") }
        #expect(liegt.count == 2, "beide Stände müssen erhalten bleiben: \(liegt)")
    }

    @Test("Ohne Datei ist nichts beiseitezulegen — und der Platz gilt als frei")
    func nichtsBeiseitezulegen() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }

        #expect(ablage.beschaedigtenStandBeiseitelegen(stempel: "2026-08-28-0130-00"))
    }

    @Test("Das Tor der Schreibsperre gilt für jede Änderung der Ablage — nur das Schreiben selbst fragt nicht (E62, N52-03, B25)")
    func torDerSchreibsperre() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let tresor = Tresor.neu()
        try tresor.passphraseSetzen("Ein Satz, den man behält", runden: Tresor.rundenMindestens)
        try Data("{\"typ\":\"unterrichtsplanung\"}".utf8).write(to: ablage.datei)
        try Data("{}".utf8).write(to: ablage.lesezeichen)
        try Data("{}".utf8).write(to: ablage.sitzplaene)
        try Data("{\"typ\":\"unterrichtsplanung\"}".utf8).write(to: ordner.appending(component: "planung-vorher.json"))
        let vorher = try FileManager.default.contentsOfDirectory(atPath: ordner.path).sorted()
        let abdruck = try vorher.map { try Data(contentsOf: ordner.appending(component: $0)) }

        ablage.schreibsperre = { "ein Übergang ist übergeben, aber nicht eingesetzt" }

        #expect(!ablage.beschaedigtenStandBeiseitelegen(stempel: "s"), "beiseitelegen")
        #expect(ablage.lesezeichenEntfernen() != nil, "Lesezeichen entfernen")
        #expect(ablage.lesezeichenBeiseitelegen(stempel: "s", fremd: false) == nil, "Lesezeichen beiseite")
        #expect(ablage.sitzplaeneEntfernen() != nil, "Sitzpläne entfernen")
        #expect(ablage.sitzplaeneBeiseitelegen(als: "sitzplaene-unerwartet-s.json") == nil, "Sitzpläne beiseite")
        #expect(ablage.sitzplaeneKopieren(als: "sitzplaene-bereinigt-s.json") == nil, "Sitzpläne kopieren")
        #expect(throws: Ablage.Uebergangssperre.self, "Lesezeichen schreiben") {
            try ablage.lesezeichenSchreiben(Data("neu".utf8))
        }
        #expect(throws: Ablage.Uebergangssperre.self, "Sitzpläne schreiben") {
            try ablage.sitzplaeneSchreiben(Data("neu".utf8))
        }
        #expect(throws: Ablage.Uebergangssperre.self, "Rettungskopie der Sitzpläne") {
            _ = try ablage.sitzplaeneRettungSchreiben(Data("neu".utf8), als: "sitzplaene-verwaist-s.json")
        }
        // Die Nebendateien nennen den Grund an einem Namen — dem des Ordners:
        // Es lag nicht an einer einzelnen Datei (N52-03).
        let gesperrt = ablage.altbestaendeVersiegeln(mit: tresor, nurAbweichende: true,
                                                     hoechstens: Planungsdatei.hoechstgroesse)
        #expect(gesperrt.umgestellt.isEmpty && !gesperrt.vollstaendig)
        #expect(gesperrt.uebrig.map(\.name) == [ordner.lastPathComponent])
        #expect(gesperrt.beschreibung.contains("nicht eingesetzt"))

        let nachher = try FileManager.default.contentsOfDirectory(atPath: ordner.path).sorted()
        #expect(nachher == vorher, "kein Name kam dazu oder ging fort")
        let jetzt = try nachher.map { try Data(contentsOf: ordner.appending(component: $0)) }
        #expect(jetzt == abdruck, "keine Datei wurde geändert")

        // Das Schreiben selbst fragt nicht: Dort hält die Sicherungsfolge schon
        // ihre Sperre und hat vorher nachgeholt.
        #expect(throws: Never.self) {
            _ = try ablage.schreiben(Data("{\"typ\":\"unterrichtsplanung\"}".utf8), tresor: nil)
        }

        // Offenes Tor: Alles geht wieder.
        ablage.schreibsperre = nil
        #expect(ablage.sitzplaeneKopieren(als: "sitzplaene-bereinigt-s.json") == "sitzplaene-bereinigt-s.json")
        #expect(ablage.lesezeichenEntfernen() == nil)
        #expect(ablage.beschaedigtenStandBeiseitelegen(stempel: "s"))
        // Das Nachholen läuft wieder — es nennt das Tor nicht mehr (Klartext versiegelt es nicht, E1399).
        #expect(!ablage.altbestaendeVersiegeln(mit: tresor, nurAbweichende: true, hoechstens: Planungsdatei.hoechstgroesse)
                    .uebrig.contains { $0.name == ordner.lastPathComponent })
    }

    @Test("Eine Vorschau setzt kein Tor — sie teilt sich die Ablage mit der Sitzung und darf deren Sperre nicht öffnen (R1)")
    @MainActor
    func vorschauSetztKeinTor() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        ablage.schreibsperre = { "ein Übergang ist übergeben, aber nicht eingesetzt" }
        // Ein Druckfenster geht auf, während das Einsetzen offen ist.
        _ = Sicherungsdienst(ablage: ablage, vorschau: true)
        #expect(ablage.schreibsperre?() == "ein Übergang ist übergeben, aber nicht eingesetzt",
                "das Tor der Sitzung bleibt stehen")
        // Der Dienst der Sitzung setzt es dagegen.
        _ = Sicherungsdienst(ablage: ablage)
        #expect(ablage.schreibsperre?() == nil, "ohne offenen Übergang steht es offen")
    }


    // ── Der Formwächter (E72) ─────────────────────────────────────────────

    @Test("Die Form auf der Platte wird am Kopf gelesen — ohne die ganze Datei (E72)")
    func formAmKopf() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        #expect(Ablage.formAufDerPlatte(ablage.datei) == .nichts)

        try Data("{\"typ\":\"unterrichtsplanung\",\"titel\":\"offen\"}".utf8).write(to: ablage.datei)
        #expect(Ablage.formAufDerPlatte(ablage.datei) == .klartext)

        let tresor = Tresor.neu()
        try tresor.versiegeln(Data("geheim".utf8), inhalt: .planung, ziel: .ablage).write(to: ablage.datei)
        #expect(Ablage.formAufDerPlatte(ablage.datei) == .behaelter(tresor.kennungHex))
    }

    @Test("Kein Klartext über einen Behälter — auch nicht aus einer Sitzung ohne Schlüssel (E72)")
    func formwaechterHaeltDenSchutz() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let tresor = Tresor.neu()
        let behaelter = try tresor.versiegeln(Data("geheim".utf8), inhalt: .planung, ziel: .ablage)
        try behaelter.write(to: ablage.datei)

        // Ohne Schlüssel: nichts.
        #expect(throws: Ablage.Formsperre.self) {
            try ablage.schreiben(Data("Klartext".utf8), tresor: nil)
        }
        #expect(try Data(contentsOf: ablage.datei) == behaelter, "der Behälter liegt unberührt")

        // Mit einem fremden Schlüssel: auch nichts.
        #expect(throws: Ablage.Formsperre.self) {
            try ablage.schreiben(Data("Klartext".utf8), tresor: Tresor.neu())
        }
        #expect(try Data(contentsOf: ablage.datei) == behaelter)

        // Mit demselben Schlüssel: geschrieben.
        #expect(throws: Never.self) { try ablage.schreiben(Data("neu".utf8), tresor: tresor) }
        #expect(Ablage.formAufDerPlatte(ablage.datei) == .behaelter(tresor.kennungHex))
    }

    @Test("Ein Behälter, den der Leser abweist, wird nicht ersetzt (E72, N57-01)")
    func formwaechterOhneKennung() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        // Der Vorsatz sagt „Behälter“, alles Weitere fehlt: Der Leser öffnet das
        // nicht — also ersetzt der Wächter es auch nicht, unter keinem Schlüssel.
        try Data("{\"typ\":\"unterrichtsplanung-tresor\",\"version\":1}".utf8).write(to: ablage.datei)
        guard case .unbrauchbar = Ablage.formAufDerPlatte(ablage.datei) else {
            Issue.record("erwartet: unbrauchbar, bekommen: \(Ablage.formAufDerPlatte(ablage.datei))")
            return
        }
        #expect(throws: Ablage.Formsperre.self) {
            try ablage.schreiben(Data("Klartext".utf8), tresor: Tresor.neu())
        }
    }

    @Test("Klartext und ein leerer Ort bleiben beschreibbar (E72)")
    func formwaechterLaesstDurch() throws {
        let (ablage, ordner) = try ablage()
        defer { try? FileManager.default.removeItem(at: ordner) }
        #expect(Ablage.formwaechter(ablage.datei, tresor: nil) == nil, "nichts liegt")
        try probe("Klartext").write(to: ablage.datei)
        #expect(Ablage.formwaechter(ablage.datei, tresor: nil) == nil, "Klartext über Klartext")
        #expect(Ablage.formwaechter(ablage.datei, tresor: Tresor.neu()) == nil, "versiegeln darf man ihn")
        // Klartext heißt seit E108: deutbar. Ein bloßes Wort ist ungewiss und sperrt.
        try Data("Klartext".utf8).write(to: ablage.datei)
        #expect(Ablage.formwaechter(ablage.datei, tresor: nil)?.anlass == .ungewiss, "kein JSON — ungewiss")
    }
}

// ── Der Sicherungsweg der App ─────────────────────────────────────────────

/// Der Weg, den die App wirklich geht: `Planungsspeicher` über `Ablage.shared`.
///
/// Nicht `Planungsspeicher(vorschau:)` — der ist schreibgesperrt und käme an
/// `starten()`, `sichern()` und `jetztSichern()` nie vorbei. Geschrieben wird
/// deshalb in den Ordner aus `PLANUNGSORDNER`, den der Prüflauf mitbringt.
@Suite("Sicherungsweg", .serialized)
@MainActor
struct SicherungswegPruefungen {

    /// Die Vorbedingung jeder Prüfung dieser Reihe, hart statt gemeldet: Ohne
    /// eigenen Ablageort zeigte `Ablage.shared` auf die echte Planung.
    init() throws {
        try #require(Ablage.istPruefstand,
                     "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    /// Nur die Dateien der Ablage, nicht der ganze Ordner: Was der Prüflauf
    /// sonst dort abgelegt hat, bleibt liegen.
    private func ablageLeeren() {
        let verwaltung = FileManager.default
        try? verwaltung.removeItem(at: Ablage.shared.datei)
        try? verwaltung.removeItem(at: Ablage.shared.vorherigeFassung)
        for name in rettungskopien() {
            try? verwaltung.removeItem(at: Ablage.shared.ordner.appendingPathComponent(name))
        }
    }

    private func rettungskopien() -> [String] {
        let inhalt = try? FileManager.default
            .contentsOfDirectory(atPath: Ablage.shared.ordner.path)
        return (inhalt ?? []).filter { $0.hasPrefix("planung-beschaedigt-") }
    }

    private func planung(_ titel: String) throws -> Planung {
        Planung.leer(titel: titel, start: try #require(Tag(iso: "2026-08-10")), wochen: 6,
                     basis: "", klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                     fachfarben: [:])
    }

    private func anlegen(_ speicher: Planungsspeicher, titel: String) throws {
        speicher.neuePlanung(titel: titel, start: try #require(Tag(iso: "2026-08-10")),
                             wochen: 6, basis: "",
                             klassen: Standardkurse.aufbauen([("G6a", "Informatik")]),
                             ersterSchultag: nil, uebernahme: [], ohneMitglieder: [])
    }

    /// Der Änderungsstempel löst in Millisekunden auf, und `jetztSichern`
    /// schreibt nur bei abweichendem Stempel. Zwei Änderungen im selben
    /// Programmlauf fallen ohne Abstand in dieselbe Millisekunde.
    private func stempelweiter() {
        Thread.sleep(forTimeInterval: 0.003)  // E145: Uhr (Stempel) — Stempelvorschub: Der nächste Stempel liegt sicher in einer späteren Millisekunde
    }

    private func aufDerPlatte() throws -> Planung {
        try Planungsdatei.lesen(try Data(contentsOf: Ablage.shared.datei))
    }

    private func vorigeFassung() throws -> Planung {
        try Planungsdatei.lesen(try #require(Ablage.shared.vorigeFassungLesen(hoechstens: Planungsdatei.hoechstgroesse)))
    }

    /// Über der Decke hat diese App nicht geschrieben: Beiseite wie ein
    /// beschädigter Stand, die Fassung davor kommt zurück — mit der Größe im Satz.
    @Test("Eine Autosicherung über der Decke wird beiseitegelegt und die Fassung davor geladen")
    func ueberDerDecke() throws {
        ablageLeeren()
        defer { ablageLeeren() }
        try Planungsdatei.schreiben(try planung("Davor")).write(to: Ablage.shared.vorherigeFassung)
        try Data(count: Sicherungsdienst.lesedecke + 1).write(to: Ablage.shared.datei)

        let speicher = Planungsspeicher()
        speicher.starten()
        #expect(speicher.planung?.titel == "Davor")
        #expect(rettungskopien().count == 1)
        #expect(try aufDerPlatte().titel == "Davor", "die gerettete Fassung liegt wieder als planung.json")
        let meldung = try #require(speicher.meldungen.last?.text)
        #expect(meldung.contains("größer als die Decke") && meldung.contains("128 MB"), "\(meldung)")
    }

    /// Eine Planung über der Lesegrenze — etwa 1 700 Vorhaben mit je 20 000
    /// Zeichen Beschreibung.
    private func riesenplanung(_ titel: String) throws -> Planung {
        var p = try planung(titel)
        let text = String(repeating: "x", count: Planungsdatei.maxTextlaenge)
        p.eintraege = (0..<1_700).map {
            Vorhaben(id: "r-\($0)", klasseId: p.klassen[0].id, woche: $0 % 6, titel: "Riese \($0)",
                     text: text, erledigt: false, materialien: [], links: [])
        }
        return p
    }

    /// Bis v42 schrieb die Autosicherung jede Größe; ein solcher Bestand wird
    /// noch geladen — und liegt still, bis er kürzer ist. Der Weg zurück: nicht
    /// schreiben, den letzten guten Stand behalten, einmal benennen.
    @Test("Über der Lesegrenze: geladen, nicht mehr geschrieben, nach dem Kürzen wieder — und nur einmal gemeldet")
    func schreibgrenze() throws {
        ablageLeeren()
        defer { ablageLeeren() }
        let daten = try Planungsdatei.schreiben(try riesenplanung("Zu groß"))
        #expect(daten.count > Sicherungsdienst.schreibgrenze && daten.count < Sicherungsdienst.lesedecke)
        try Ablage.shared.schreiben(daten, tresor: nil)

        let speicher = Planungsspeicher()
        speicher.starten()
        #expect(speicher.planung?.eintraege.count == 1_700)
        #expect(speicher.sicherung.stoerung == .zuGross(daten.count))
        // Der Sicherungsdienst liest die eigene Ablage mit derselben Decke wie der Start.
        #expect(speicher.sicherung.ablagelage() == .klartext)
        #expect(speicher.schutzuebergangGesperrt?.contains("Schreibgrenze") == true)
        #expect(speicher.sicherung.ablagegroesse == daten.count)
        #expect(speicher.sicherungLiegtStill && !speicher.verlustDroht, "die Platte trägt diesen Stand")
        let warnungen = speicher.meldungen.filter { $0.art == .warnung }
        #expect(warnungen.count == 1 && warnungen[0].text.contains("über der Schreibgrenze"), "\(warnungen)")

        // Geändert und noch zu groß: nicht geschrieben, kein zweiter Satz.
        stempelweiter()
        speicher.titelSetzen("Immer noch zu groß")
        speicher.jetztSichern()
        #expect(try aufDerPlatte().titel == "Zu groß", "der letzte gute Stand bleibt liegen")
        #expect(speicher.verlustDroht)
        #expect(speicher.meldungen.count(where: { $0.art == .warnung }) == 1)

        // Gekürzt: geschrieben, Störung vorbei.
        speicher.planung?.eintraege.removeAll()
        stempelweiter()
        speicher.titelSetzen("Gekürzt")
        speicher.jetztSichern()
        #expect(try aufDerPlatte().titel == "Gekürzt")
        #expect(!speicher.sicherungLiegtStill && !speicher.verlustDroht)
        #expect(speicher.sicherung.ablagegroesse.map { $0 < Sicherungsdienst.schreibgrenze } == true)
        #expect(speicher.schutzuebergangGesperrt == nil)

        // Über der Decke liest auch der Sicherungsdienst nicht.
        try Data(count: Sicherungsdienst.lesedecke + 1).write(to: Ablage.shared.datei)
        guard case .unlesbar(let grund) = speicher.sicherung.ablagelage() else {
            Issue.record("erwartet: unlesbar, war \(speicher.sicherung.ablagelage())")
            return
        }
        #expect(grund.contains("ungewöhnlich groß"))
    }

    @Test("Die Fassung davor bleibt stehen: Einmal gemeldet, die Sicherung läuft weiter — still, wenn es wieder geht")
    func vorgaengerGemeldet() throws {
        ablageLeeren()
        let vorige = Ablage.shared.vorherigeFassung
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: vorige.path)
            ablageLeeren()
        }
        let speicher = Planungsspeicher()
        try anlegen(speicher, titel: "Eins")
        speicher.jetztSichern()
        stempelweiter()
        speicher.titelSetzen("Zwei")
        speicher.jetztSichern()
        #expect(try vorigeFassung().titel == "Eins" && speicher.sicherung.vorgaengerStoerung == nil)

        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: vorige.path)
        stempelweiter()
        speicher.titelSetzen("Drei")
        speicher.jetztSichern()
        #expect(try aufDerPlatte().titel == "Drei", "die Ablage ist geschrieben")
        #expect(try vorigeFassung().titel == "Eins", "die ältere Fassung davor bleibt liegen")
        #expect(speicher.sicherung.vorgaengerStoerung != nil)
        #expect(!speicher.sicherungLiegtStill && speicher.sicherung.stoerung == nil, "keine Störung der Sicherung")
        let warnungen = speicher.meldungen.filter { $0.art == .warnung }
        #expect(warnungen.count == 1 && warnungen[0].text.contains("Fassung davor"), "\(warnungen)")

        stempelweiter()
        speicher.titelSetzen("Vier")
        speicher.jetztSichern()
        #expect(speicher.meldungen.count(where: { $0.art == .warnung }) == 1, "kein zweiter Satz")

        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: vorige.path)
        stempelweiter()
        speicher.titelSetzen("Fünf")
        speicher.jetztSichern()
        #expect(try vorigeFassung().titel == "Vier" && speicher.sicherung.vorgaengerStoerung == nil)
        #expect(speicher.meldungen.count(where: { $0.art == .warnung }) == 1, "still, wenn es wieder geht")
    }

    @Test("Ohne Bestand fragt der Start nach einer neuen Planung")
    func startOhneBestand() {
        ablageLeeren()
        let speicher = Planungsspeicher()
        speicher.starten()

        #expect(speicher.planung == nil)
        #expect(speicher.offenerDialog == .neuePlanung)
        #expect(!speicher.sicherungLiegtStill)
    }

    @Test("Der Start lädt den Stand von der Platte — und nur einmal")
    func startMitBestand() throws {
        ablageLeeren()
        defer { ablageLeeren() }
        try Ablage.shared.schreiben(try Planungsdatei.schreiben(try planung("Erster Stand")), tresor: nil)
        let speicher = Planungsspeicher()
        speicher.starten()
        #expect(speicher.planung?.titel == "Erster Stand")
        #expect(speicher.offenerDialog == nil)
        #expect(speicher.letzteSicherung != nil)

        // Der zweite Aufruf darf den geladenen Stand nicht ersetzen.
        try Ablage.shared.schreiben(try Planungsdatei.schreiben(try planung("Zweiter Stand")), tresor: nil)
        speicher.starten()
        #expect(speicher.planung?.titel == "Erster Stand")
    }

    @Test("Ein unlesbarer Stand sperrt das Schreiben, statt ihn zu überschreiben")
    func startMitUnlesbaremStand() throws {
        ablageLeeren()
        defer { ablageLeeren() }
        // Ein Ordner an der Stelle der Datei: vorhanden, aber nicht lesbar.
        try FileManager.default.createDirectory(at: Ablage.shared.datei,
                                                withIntermediateDirectories: true)
        let speicher = Planungsspeicher()
        speicher.starten()

        #expect(speicher.planung == nil)
        #expect(speicher.offenerDialog == .neuePlanung)
        #expect(speicher.sicherungLiegtStill)
        #expect(speicher.meldungen.contains { $0.art == .warnung })
        #expect(rettungskopien().isEmpty)
    }

    @Test("Eine neue Planung hebt die Startsperre auf und legt den Stand beiseite")
    func startsperreWirdAufgehoben() throws {
        ablageLeeren()
        defer { ablageLeeren() }
        try FileManager.default.createDirectory(at: Ablage.shared.datei,
                                                withIntermediateDirectories: true)
        let speicher = Planungsspeicher()
        speicher.starten()
        #expect(speicher.sicherungLiegtStill)

        try anlegen(speicher, titel: "Nach der Sperre")
        stempelweiter()
        speicher.jetztSichern()

        #expect(!speicher.sicherungLiegtStill)
        #expect(try aufDerPlatte().titel == "Nach der Sperre")
        #expect(rettungskopien().count == 1)
    }

    @Test("Ein beschädigter Stand wird gerettet und wieder hingelegt")
    func beschaedigterStandWirdGerettet() throws {
        ablageLeeren()
        defer { ablageLeeren() }
        try Ablage.shared.schreiben(try Planungsdatei.schreiben(try planung("Die Rettung")), tresor: nil)
        try Ablage.shared.schreiben(Data("{kein JSON".utf8), tresor: nil)
        let speicher = Planungsspeicher()
        speicher.starten()

        #expect(speicher.planung?.titel == "Die Rettung")
        #expect(rettungskopien().count == 1)
        // Sonst fände der nächste Start nichts mehr vor.
        #expect(try aufDerPlatte().titel == "Die Rettung")
        #expect(speicher.meldungen.contains { $0.art == .warnung })
    }

    @Test("Ohne Vorgängerfassung bleibt vom beschädigten Stand die Rettungskopie")
    func beschaedigterStandOhneVorgaenger() throws {
        ablageLeeren()
        defer { ablageLeeren() }
        try Ablage.shared.schreiben(Data("{kein JSON".utf8), tresor: nil)
        let speicher = Planungsspeicher()
        speicher.starten()

        #expect(speicher.planung == nil)
        #expect(speicher.offenerDialog == .neuePlanung)
        #expect(rettungskopien().count == 1)
        #expect(!FileManager.default.fileExists(atPath: Ablage.shared.datei.path))
    }

    @Test("Der entprellte Weg schreibt einmal, und zwar den jüngsten Stand")
    func entprellteSicherung() async throws {
        ablageLeeren()
        defer { ablageLeeren() }
        let speicher = Planungsspeicher()
        let uhr = Stelluhr()
        speicher.takt = uhr
        defer { uhr.abraeumen() }
        speicher.starten()
        try anlegen(speicher, titel: "Entprellt")
        stempelweiter()
        speicher.titelSetzen("Zwischenstand")
        stempelweiter()
        speicher.titelSetzen("Endstand")

        // Auf der Stelluhr: Nach dem Schritt ist geschrieben — das Ende der Aufgabe schließt das Schreiben ein; ein
        // zweites Schreiben, dessen Frist im Schritt abläuft, liefe im selben Schritt.
        await uhr.vorruecken(um: .seconds(5))
        #expect(speicher.letzteSicherung != nil, "das entprellte Schreiben")

        #expect(try aufDerPlatte().titel == "Endstand")
        // Ein einziger Schreibvorgang — sonst läge hier schon eine Vorgängerfassung.
        #expect(Ablage.shared.vorigeFassungLesen(hoechstens: Planungsdatei.hoechstgroesse) == nil)
    }

    @Test("Jetzt sichern macht aus der Vorgängerfassung keine Kopie")
    func vorgaengerfassungBleibtStehen() throws {
        ablageLeeren()
        defer { ablageLeeren() }
        let speicher = Planungsspeicher()
        speicher.starten()
        try anlegen(speicher, titel: "Erster Wurf")
        speicher.jetztSichern()
        #expect(try aufDerPlatte().titel == "Erster Wurf")

        stempelweiter()
        speicher.titelSetzen("Zweiter Wurf")
        speicher.jetztSichern()
        #expect(try aufDerPlatte().titel == "Zweiter Wurf")
        #expect(try vorigeFassung().titel == "Erster Wurf")

        // Ohne Änderung wird nicht noch einmal geschrieben.
        speicher.jetztSichern()
        speicher.jetztSichern()
        #expect(try aufDerPlatte().titel == "Zweiter Wurf")
        #expect(try vorigeFassung().titel == "Erster Wurf")
    }

    @Test("Eine Vorschau rührt die Ablage auf keinem der beiden Wege an")
    func vorschauSchreibtNicht() async throws {
        ablageLeeren()
        defer { ablageLeeren() }
        let speicher = Planungsspeicher(vorschau: try planung("Nur Vorschau"))
        stempelweiter()
        speicher.titelSetzen("Trotzdem geändert")
        // Was der entprellte Weg täte, tut er jetzt — bei einer Vorschau nichts (E145).
        await speicher.sicherung.entprelltJetzt()
        speicher.jetztSichern()

        #expect(!FileManager.default.fileExists(atPath: Ablage.shared.datei.path))
        // Eine Vorschau schreibt absichtlich nicht; das ist keine Störung.
        #expect(!speicher.sicherungLiegtStill)
    }

}

/// BO3 (v103, E1623): Die Ablage nennt Systemfehler auf Deutsch statt mit `strerror` („Permission denied“).
@Suite("Ablage: Gründe auf Deutsch (BO3)")
struct AblageGruendePruefungen {

    @Test("Die Tabelle der Gründe: drei mit Namen, sonst die Nummer")
    func tabelle() {
        #expect(Ablage.grund(errno: EACCES) == "keine Berechtigung")
        #expect(Ablage.grund(errno: EPERM) == "nicht erlaubt")
        #expect(Ablage.grund(errno: EIO) == "Fehler der Platte")
        #expect(Ablage.grund(errno: ELOOP) == "Fehler 62")
    }

    @Test("Ohne Leserecht: „ließ sich nicht öffnen (keine Berechtigung)“ und „ließ sich nicht einsehen (keine Berechtigung)“ (N1, N2)")
    func ohneLeserecht() throws {
        let ordner = URL.temporaryDirectory
            .appending(component: "ablage-gruende-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let datei = ordner.appending(component: "planung.json")
        try Data("{}".utf8).write(to: datei)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: datei.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: datei.path) }
        guard case .unlesbar(let fehler) = Ablage.gebundenLesen(datei, hoechstens: 1024) else {
            Issue.record("erwartet .unlesbar ohne Leserecht"); return
        }
        #expect(fehler.localizedDescription == "„planung.json“ ließ sich nicht öffnen (keine Berechtigung).",
                "\(fehler.localizedDescription)")
        #expect(Ablage.formAufDerPlatte(datei) == .unklar("„planung.json“ ließ sich nicht einsehen (keine Berechtigung)"))
    }

    @Test("RS-D1 Teil 3 (E1888, Z-BP7-01): Die Ablage verwirft eine Kopie der Sitzpläne nur, solange das Original Byte für Byte so liegt wie sie — nicht bei abweichendem Inhalt, nicht ohne Original, nicht bei einem Verweis und nicht unter der Schreibsperre")
    func rsD1KopieNurBeiGleichemInhaltVerworfen() throws {
        let ordner = URL.temporaryDirectory
            .appending(component: "ablage-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let ablage = Ablage(ordner: ordner)
        let name = "sitzplaene-fremd-2026-12-11-220000.json"
        let kopie = ordner.appending(component: name)
        let inhalt = Data("{\"typ\":\"unterrichtsplanung-sitzplaene\",\"version\":2,\"plaene\":{}}".utf8)
        // Ohne Original bleibt die Kopie.
        try inhalt.write(to: kopie)
        #expect(!ablage.sitzplaeneKopieVerwerfen(name) && FileManager.default.fileExists(atPath: kopie.path), "ohne Original")
        // Abweichender Inhalt: bleibt.
        try Data("{\"typ\":\"unterrichtsplanung-sitzplaene\",\"version\":2,\"plaene\":{\"k-1\":{}}}".utf8).write(to: ablage.sitzplaene)
        #expect(!ablage.sitzplaeneKopieVerwerfen(name) && FileManager.default.fileExists(atPath: kopie.path), "abweichend")
        // Gleicher Inhalt unter der Schreibsperre: bleibt.
        try inhalt.write(to: ablage.sitzplaene)
        ablage.schreibsperre = { "gesperrt" }
        #expect(!ablage.sitzplaeneKopieVerwerfen(name) && FileManager.default.fileExists(atPath: kopie.path), "Schreibsperre")
        ablage.schreibsperre = nil
        // Ein Verweis auf das Original unter dem Namen der Kopie: bleibt.
        try FileManager.default.removeItem(at: kopie)
        try FileManager.default.createSymbolicLink(at: kopie, withDestinationURL: ablage.sitzplaene)
        #expect(!ablage.sitzplaeneKopieVerwerfen(name), "Verweis")
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: kopie.path)) != nil, "der Verweis liegt noch")
        // Gleicher Inhalt, reguläre Datei: verworfen, das Original bleibt.
        try FileManager.default.removeItem(at: kopie)
        try inhalt.write(to: kopie)
        #expect(ablage.sitzplaeneKopieVerwerfen(name), "gleich")
        #expect(!FileManager.default.fileExists(atPath: kopie.path) && (try? Data(contentsOf: ablage.sitzplaene)) == inhalt)
    }

    @Test("V-BP7-1 (E1995): Die Ablage verwirft eine Kopie der Lesezeichen nur, solange „lesezeichen.json“ Byte für Byte so liegt wie sie — nicht bei abweichendem Inhalt, nicht ohne Behälter, nicht bei einem Verweis, nicht unter der Schreibsperre und nicht, wenn nur die Sitzplandatei gleich ist")
    func vBP71LesezeichenKopieNurBeiGleichemInhaltVerworfen() throws {
        let ordner = URL.temporaryDirectory
            .appending(component: "ablage-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let ablage = Ablage(ordner: ordner)
        let name = "lesezeichen-fremd-2026-12-12-110000.json"
        let kopie = ordner.appending(component: name)
        let inhalt = Data("Behälter der Lesezeichen, für die Ablage nur Bytes".utf8)
        // Ohne Behälter bleibt die Kopie — auch wenn die Sitzplandatei denselben Inhalt trägt.
        try inhalt.write(to: kopie)
        try inhalt.write(to: ablage.sitzplaene)
        #expect(!ablage.lesezeichenKopieVerwerfen(name) && FileManager.default.fileExists(atPath: kopie.path), "ohne Behälter")
        // Abweichender Inhalt: bleibt.
        try Data("ein anderer Behälter".utf8).write(to: ablage.lesezeichen)
        #expect(!ablage.lesezeichenKopieVerwerfen(name) && FileManager.default.fileExists(atPath: kopie.path), "abweichend")
        // Gleicher Inhalt unter der Schreibsperre: bleibt.
        try inhalt.write(to: ablage.lesezeichen)
        ablage.schreibsperre = { "gesperrt" }
        #expect(!ablage.lesezeichenKopieVerwerfen(name) && FileManager.default.fileExists(atPath: kopie.path), "Schreibsperre")
        ablage.schreibsperre = nil
        // Ein Verweis auf den Behälter unter dem Namen der Kopie: bleibt.
        try FileManager.default.removeItem(at: kopie)
        try FileManager.default.createSymbolicLink(at: kopie, withDestinationURL: ablage.lesezeichen)
        #expect(!ablage.lesezeichenKopieVerwerfen(name), "Verweis")
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: kopie.path)) != nil, "der Verweis liegt noch")
        // Gleicher Inhalt, reguläre Datei: verworfen, der Behälter bleibt.
        try FileManager.default.removeItem(at: kopie)
        try inhalt.write(to: kopie)
        #expect(ablage.lesezeichenKopieVerwerfen(name), "gleich")
        #expect(!FileManager.default.fileExists(atPath: kopie.path) && (try? Data(contentsOf: ablage.lesezeichen)) == inhalt)
    }
}
