// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Testing

@testable import Unterrichtsplanung

// BP4 von 2.9.8: Anzeige und Wortlaute. Der Grundsatz V7 (E1852) zu F103-07, dem dritten Fund ungefilterter Namen in
// der Anzeige: Bereinigt wird, wo Meldung und Rückfrage entstehen, nicht an jedem Aufrufer. Die Ansage liest die
// Meldung, sie kommt also mit. Dazu die Stellen, die einen Namen oder Pfad direkt zeigen (RS-D8, E1883).

@Suite("BP4: Anzeige und Wortlaute (2.9.8)")
@MainActor
struct AnzeigeUndWortlautePruefungen {

    init() throws {
        try #require(Ablage.istPruefstand, "die Prüfungen brauchen einen eigenen Ablageort (PLANUNGSORDNER)")
    }

    private static let umkehr = "\u{202E}"

    private static func richtungszeichen(_ text: String) -> Bool {
        text.unicodeScalars.contains { $0.properties.isBidiControl }
    }

    /// Wie oft `wort` im Code steht, ohne Buchstaben davor — „Rueckmeldung(text:“ zählt nicht als „Meldung(text:“.
    private static func stellen(_ code: String, _ wort: String) -> Int {
        var zahl = 0
        var rest = code[...]
        while let treffer = rest.range(of: wort) {
            let davor: Character = treffer.lowerBound > code.startIndex ? code[code.index(before: treffer.lowerBound)] : " "
            if !(davor.isLetter || davor == "_") { zahl += 1 }
            rest = rest[treffer.upperBound...]
        }
        return zahl
    }

    private func ordner(_ name: String) throws -> URL {
        let ziel = URL.temporaryDirectory
            .appending(component: "bp4-\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        return ziel
    }

    private func planung(_ titel: String) throws -> Planung {
        Planung.leer(titel: titel, start: try #require(Tag(iso: "2026-08-03")), wochen: 10, basis: "",
                     klassen: Standardkurse.aufbauen([("6a", "Biologie")]), fachfarben: [:])
    }

    @Test("F103-07, V7 (E1852): Jede Meldung entsteht bereinigt — ein Richtungszeichen fällt, Zeilenumbrüche bleiben, auch im Meldungsfang")
    func f10307MeldungEntstehtBereinigt() throws {
        let ablage = try ordner("meldung")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.melden("„Plan\(Self.umkehr)nosj.exe.json“ ist nicht mehr da.\n\nZweiter Absatz.", .warnung)
        #expect(s.meldungen.last?.text == "„Plannosj.exe.json“ ist nicht mehr da.\n\nZweiter Absatz.")
        s.meldungsfang = []
        s.melden("vorn\(Self.umkehr)hinten")
        #expect(s.meldungsfang?.map(\.text) == ["vornhinten"], "auch was der Fang hält, ist bereinigt")
    }

    @Test("F103-07: Eine Datei mit Richtungszeichen im Namen ist nicht mehr da — die Meldung nennt den Namen ohne das Zeichen (in BP1 nachgestellt)")
    func f10307DateiNichtMehrDa() async throws {
        let ablage = try ordner("ablage")
        let quelle = try ordner("quelle")
        defer { for o in [ablage, quelle] { try? FileManager.default.removeItem(at: o) } }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.starten()
        s.planung = try planung("Klar")
        s.jetztSichern()
        let davor = Set(s.meldungen.map(\.id))
        s.importieren(von: quelle.appending(component: "Plan\(Self.umkehr)nosj.exe.json"))
        if s.naechsterDialog != nil { s.naechstenDialogOeffnen() }
        s.offenerDialog = nil
        let gesehen = await uhr.vorruecken(bis: { s.meldungen.contains { !davor.contains($0.id) } }, hoechstens: .seconds(1))
        let neu = s.meldungen.filter { !davor.contains($0.id) }.map(\.text)
        #expect(gesehen && neu.contains { $0.contains("Plannosj.exe.json") }, "gemeldet: \(neu.map { $0.unicodeScalars.map(\.value) })")
        #expect(!neu.contains(where: Self.richtungszeichen), "kein Richtungszeichen in der Meldung")
    }

    @Test("C104-02, V7: Ein Systemtext, der den rohen Dateinamen trägt, kommt in der Meldung ohne Richtungszeichen an")
    func c10402SystemtextMitRohemNamen() throws {
        let ablage = try ordner("systemtext")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let fehlt = ablage.appending(component: "Plan\(Self.umkehr)nosj.exe.json")
        var systemtext = ""
        do { _ = try Data(contentsOf: fehlt) } catch { systemtext = error.localizedDescription }
        try #require(Self.richtungszeichen(systemtext), "Vorbedingung: Der Systemtext nennt den rohen Namen — \(systemtext)")
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.melden("Die Datei ließ sich nicht lesen (\(systemtext)).", .warnung)
        let text = try #require(s.meldungen.last?.text)
        #expect(!Self.richtungszeichen(text) && text.contains("Plannosj.exe.json"), "\(text.unicodeScalars.map(\.value))")
    }

    @Test("F103-07, V7: Jede Rückfrage entsteht bereinigt — über `fragen` und über `frageStellen`; Absätze und die Kennung der Frage bleiben")
    func f10307RueckfrageEntstehtBereinigt() throws {
        let ablage = try ordner("frage")
        defer { try? FileManager.default.removeItem(at: ablage) }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        s.fragen("Die geöffnete Planung „A\(Self.umkehr)B“ wird ersetzt.\n\nFortfahren?", bestaetigung: "Ersetzen") {}
        #expect(s.rueckfrage?.text == "Die geöffnete Planung „AB“ wird ersetzt.\n\nFortfahren?")
        s.rueckfrage = nil
        let frage = Rueckfrage(text: "„x\(Self.umkehr)y.json“ ersetzen?", bestaetigung: "Ersetzen", handlung: {})
        s.frageStellen(frage)
        #expect(s.rueckfrage?.text == "„xy.json“ ersetzen?")
        #expect(s.rueckfrage?.id == frage.id, "die Kennung bleibt — „Datei in Entscheidung“ hängt an ihr (Z-AS2-10)")
    }

    @Test("F103-07, V7 (V-BP4-7, E1949): Meldung und Rückfrage bereinigen ihren Text selbst, wenn sie entstehen — auch am zentralen Weg vorbei entsteht keine mit Steuer- oder Richtungszeichen")
    func f10307KeinWegVorbei() throws {
        let roh = "Plan\(Self.umkehr)nosj.exe\u{07} liegt\nim\tOrdner"
        let rein = "Plannosj.exe liegt\nim\tOrdner"
        #expect(Meldung(text: roh, art: .warnung).text == rein)
        var handlungen = 0
        let frage = Rueckfrage(text: roh, bestaetigung: "Ersetzen", gefahr: true, ort: .vorhaben) { handlungen += 1 }
        #expect(frage.text == rein && frage.bestaetigung == "Ersetzen" && frage.gefahr && frage.ort == .vorhaben)
        #expect(frage.ablehnung == "Abbrechen" && frage.weitere == nil && !frage.weitereGefahr && !frage.bestaetigungZuerst
                && !frage.ohneAbbrechen && frage.skriptgrund == nil && frage.beiAblehnung == nil && frage.beiWeitere == nil,
                "die Vorgaben des eigenen Initialisierers sind die bisherigen")
        frage.handlung()
        #expect(handlungen == 1)
        // Am Quelltext, nur in den Rümpfen der beiden Typen (Z-BP4M-01): Jeder setzt seinen Text an genau einer Stelle,
        // bereinigt, in seinem einen Initialisierer; der Text ist unveränderlich.
        let quelle = try HuelltabellePruefungen.quelle("Speicher/Planungsspeicher.swift")
        let von = quelle.range(of: "\nstruct Meldung: Identifiable, Sendable {")
        let bis = quelle.range(of: "\nstruct Rastersprung: Equatable {")
        let anfang = try #require(von), ende = try #require(bis)
        let typen = HuelltabellePruefungen.code(String(quelle[anfang.lowerBound..<ende.lowerBound]))
        #expect(typen.contains("struct Rueckfrage: Identifiable {"))
        #expect(Self.stellen(typen, "self.text = ") == 2 && Self.stellen(typen, "self.text = Planungsdatei.ohneSteuerzeichen(text)") == 2)
        #expect(!typen.contains("var text: String") && Self.stellen(typen, "init(") == 2)
        // Ein zweiter Initialisierer könnte nur in einer Erweiterung entstehen: Keine Quelldatei erweitert die zwei Typen.
        let wurzel = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung")
        var erweiterungen: [String] = []
        // R104-W3b-03: Der Durchlauf zählt, was er liest — ein leerer Durchlauf wäre sonst grün. Bei einem Fund steht nur
        // die Datei in der Meldung, keine Zeile einer Quelle.
        var gelesen = 0
        let dateien = FileManager.default.enumerator(at: wurzel, includingPropertiesForKeys: nil)
        while let datei = dateien?.nextObject() as? URL {
            guard datei.pathExtension == "swift" else { continue }
            gelesen += 1
            for zeile in HuelltabellePruefungen.code(try String(contentsOf: datei, encoding: .utf8)).components(separatedBy: "\n") {
                let worte = zeile.split(whereSeparator: { " :{<".contains($0) })
                if let stelle = worte.firstIndex(of: "extension"), worte.count > stelle + 1,
                   ["Meldung", "Rueckfrage"].contains(String(worte[stelle + 1])) {
                    erweiterungen.append(datei.lastPathComponent)
                }
            }
        }
        #expect(gelesen >= 100, "der Durchlauf hat die Quellen gelesen — \(gelesen) Dateien")
        #expect(erweiterungen == [], "keine Erweiterung von `Meldung` oder `Rueckfrage` — \(erweiterungen)")
    }

    @Test("RS-D8 (A25, E1883): Die Kachel zeigt den Dateinamen eines Materials ohne Titel ohne Richtungszeichen — Zeile und VoiceOver-Namen; der Pfad im Modell bleibt roh")
    func rsD8KachelZeigtDenDateinamenBereinigt() throws {
        var p = try planung("Kachel")
        let pfad = "/Unterricht/aufgaben_\(Self.umkehr)fdp.exe"
        p.eintraege = [Vorhaben(id: "e1", klasseId: p.klassen[0].id, woche: 0, titel: "E", text: "",
                                erledigt: false, materialien: [Material(titel: "", pfad: pfad)], links: [])]
        let stand = try #require(Rasterdaten(p, stand: 1, breite: 280).kacheln(zeile: 0, woche: 0).first)
        let kachel = Kachelansicht(frame: .zero)
        kachel.setzen(stand, ton: Farbwelt.ton(p.klassen[0].farbe), angewaehlt: false, griffe: .init())
        let knoepfe = kachel.subviews.compactMap { $0 as? NSButton }
        let texte = knoepfe.flatMap { [$0.title, $0.attributedTitle.string, $0.accessibilityLabel() ?? ""] }
        #expect(texte.contains { $0.contains("aufgaben_fdp.exe") }, "\(texte)")
        #expect(texte.contains("Im Finder zeigen: aufgaben_fdp.exe") && texte.contains("Datei öffnen: aufgaben_fdp.exe"), "\(texte)")
        #expect(!texte.contains(where: Self.richtungszeichen), "\(texte.map { $0.unicodeScalars.map(\.value) })")
        #expect(stand.vorhaben.materialien.first?.pfad == pfad, "der Pfad im Modell bleibt roh")
    }

    @Test("RS-B11 (A15, E1873): Die Sätze, die im Fuß stehen können, sind kürzer — Lernendendaten, Sitzpläne und Lesezeichen gleich gebaut, die gesicherte Planung, das Archiv mit drei Anfängen")
    func rsB11KuerzereFusssaetze() throws {
        let satz = HuelltabellePruefungen.satz
        let behaelt = ". Die App behält sie und versucht es beim nächsten Schreiben und beim "
        #expect(try satz("Dienste/Lernendendienst.swift", "Die Lernendendaten ließen sich nicht sichern")
                == "Die Lernendendaten ließen sich nicht sichern\\(grund.alsGrund)" + behaelt + "Beenden erneut.")
        #expect(try satz("Dienste/Sitzplandienst.swift", "Die Sitzpläne ließen sich nicht sichern")
                == "Die Sitzpläne ließen sich nicht sichern\\(grund.alsGrund)" + behaelt + "Beenden erneut")
        let lesezeichen = "Die Lesezeichen ließen sich nicht versiegelt sichern\\(grund.alsGrund)" + behaelt + "nächsten Start erneut."
        #expect(try satz("Dienste/Ordnerzugriff.swift", "Die Lesezeichen ließen sich nicht versiegelt sichern") == lesezeichen)
        #expect(try satz("Oberflaeche/Dialoge/VerschluesselungDialog.swift", "Die Lesezeichen ließen sich nicht versiegelt sichern")
                == lesezeichen, "der Zwilling im Blatt „Verschlüsselung“ lautet wie die Meldung (S2, E1805)")
        #expect(try satz("Speicher/Planungsspeicher+Lernende.swift", "Die Planung „\\(jahr.planung.titel)“")
                == "Die Planung „\\(jahr.planung.titel)“ (\\(jahr.schuljahr)) ist verschlüsselt gesichert. App und Web App "
                + "öffnen sie mit der Passphrase oder dem Wiederherstellungsschlüssel.")
        let dienst = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Dienste/Lernendendienst.swift"))
        for anfang in ["Das bereinigte Archiv ließ sich nicht schreiben", "Das Archiv ließ sich nicht umschreiben",
                       "Das Archiv ließ sich nicht in die neue Fassung umschreiben"] {
            #expect(dienst.contains("\"" + anfang + "\""), "\(anfang)")
        }
        #expect(dienst.contains("\". Das Original liegt als „\\(kopie)“ daneben.\""))
        #expect(!dienst.contains("Beim nächsten Lesen versucht die App es erneut"), "der Satz fiel mit der Kürzung (Preis nach E1873)")
    }

    @Test("RS-B11 (A15, E1873): Scheitert das Umschreiben des Archivs, nennt die Meldung den kurzen Grund „auf der Platte liegt ein anderer Stand“ — anderswo bleibt der Grund, wie er war")
    func rsB11GrundAndererStand() {
        let lang = Lernendendienst.archivAndererStand
        #expect(lang == "Nach dem Schreiben liegt ein anderer Stand des Archivs auf der Platte.")
        #expect(Lernendendienst.archivUmschreibenGescheitert(grund: lang, bereinigt: false, kopie: "archiv-fassung1-s1.json")
                == "Das Archiv ließ sich nicht umschreiben (auf der Platte liegt ein anderer Stand). Das Original liegt als "
                + "„archiv-fassung1-s1.json“ daneben.")
        #expect(Lernendendienst.archivUmschreibenGescheitert(grund: "keine Berechtigung", bereinigt: false, kopie: "archiv-fassung1-s1.json")
                == "Das Archiv ließ sich nicht in die neue Fassung umschreiben (keine Berechtigung). Das Original liegt als "
                + "„archiv-fassung1-s1.json“ daneben.")
        #expect(Lernendendienst.archivUmschreibenGescheitert(grund: "keine Berechtigung", bereinigt: true, kopie: "archiv-bereinigt-s1.json")
                == "Das bereinigte Archiv ließ sich nicht schreiben (keine Berechtigung). Das Original liegt als "
                + "„archiv-bereinigt-s1.json“ daneben.")
        let systemtext = "Die Datei „archiv.json“ konnte nicht gesichert werden, da du nicht über die erforderlichen Zugriffsrechte verfügst."
        #expect(Lernendendienst.archivUmschreibenGescheitert(grund: systemtext, bereinigt: false, kopie: "k.json")
                == "Das Archiv ließ sich nicht in die neue Fassung umschreiben: " + systemtext + " Das Original liegt als „k.json“ daneben.",
                "ein Systemtext als ganzer Satz folgt dem Doppelpunkt (R14) und endet mit einem Punkt")
    }

    @Test("RS-B11, R1b-02 (E1873): Der Text eines Lesezeichen-Fehlers kommt beim Öffnen und beim Zeigen eines Materials als Rückfrage am Blatt „Vorhaben“ mit vollem Wortlaut, nie als Meldung im Fuß — B13 und B14 bleiben darum, wie sie sind")
    func rsB11R1b02FehlertextAlsRueckfrage() throws {
        let ablage = try ordner("r1b02-ablage")
        let material = try ordner("r1b02-material")
        defer { for o in [ablage, material] { try? FileManager.default.removeItem(at: o) } }
        let s = Planungsspeicher(ablage: Ablage(ordner: ablage))
        let uhr = Stelluhr()
        s.takt = uhr
        defer { uhr.abraeumen() }
        var p = try planung("R1b-02")
        p.eintraege = [Vorhaben(id: "e1", klasseId: p.klassen[0].id, woche: 0, titel: "E", text: "", erledigt: false,
                                materialien: [], links: [])]
        s.planung = p
        _ = try s.zugriff.merken(material)
        let datei = material.appending(component: "Arbeitsblatt Photosynthese Klasse 5.pdf").path
        // Das Lesezeichen gilt für den Pfad, lässt sich aber nicht mehr auflösen: der Zweig, der einen Fehlertext der
        // Lesezeichen trägt (wie „kein Zugriff“, B13, das nur im Sandbox entsteht).
        try FileManager.default.removeItem(at: material)
        try #require(s.zugriff.zustaendig(fuer: datei) != nil, "Vorbedingung: Ein Lesezeichen ist zuständig")
        s.vorhabenDialog = VorhabenEntwurf(klasseId: p.klassen[0].id, woche: 0)
        s.bogenSichtbar = { false }
        try #require(s.ortslage(.vorhaben) == .sichtbar, "Vorbedingung: Das Blatt „Vorhaben“ steht")
        for (name, handlung) in [("öffnen", { s.dateiOeffnen(datei, ort: .vorhaben) }),
                                 ("zeigen", { s.imFinderZeigen(datei, ort: .vorhaben) })] {
            let davor = s.meldungen.count
            handlung()
            let frage = s.rueckfrage
            #expect(frage?.ort == .vorhaben && frage?.text.contains("ließ sich nicht wiederfinden") == true
                    && frage?.text.contains("Die App darf nur auf Orte zugreifen") == true,
                    "\(name): als Rückfrage am Blatt — \(frage?.text ?? "keine")")
            #expect(s.meldungen.count == davor, "\(name): keine Meldung, also nichts im Fuß — \(s.meldungen.map(\.text))")
            s.rueckfrage = nil
        }
        // B14: Bei gesperrtem Vorrat ist kein Lesezeichen zuständig — der Satz „Die Lesezeichen sind gerade nicht
        // verfügbar …“ entsteht auf diesem Weg gar nicht.
        let gesperrt = Ordnerzugriff.Fehler(.gesperrt, pfad: datei, grund: "„lesezeichen.json“ ließ sich nicht öffnen (keine Berechtigung).")
        let code = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Speicher/Planungsspeicher+Materialien.swift"))
        #expect(gesperrt.text.hasPrefix("Die Lesezeichen sind gerade nicht verfügbar: "))
        #expect(code.components(separatedBy: "case .keinZugriff(let text):\n            zugriffErbitten(").count == 3,
                "beide Wege reichen den Text an die Rückfrage, keiner an `melden`")
    }

    @Test("RS-B3 (A18, E1876): Trägt ein nachgeholter Dateifehler selbst einen Doppelpunkt oder Gedankenstrich, steht der Name in einem eigenen Satz — sonst wie bisher hinter dem Doppelpunkt")
    func rsB3NameAlsEigenerSatz() {
        let datei = URL(fileURLWithPath: "/tmp/x.json")
        #expect(Planungsspeicher.nachgeholterDateifehler("Die Datei ist beschädigt: Fehler 5.", datei: datei)
                == "„x.json“ wurde nicht geöffnet. Die Datei ist beschädigt: Fehler 5.")
        #expect(Planungsspeicher.nachgeholterDateifehler("Die Datei bleibt unangetastet — bitte die App aktualisieren.", datei: datei)
                == "„x.json“ wurde nicht geöffnet. Die Datei bleibt unangetastet — bitte die App aktualisieren.")
        #expect(Planungsspeicher.nachgeholterDateifehler("Die Datei gehört zu einer anderen Anwendung.", datei: datei)
                == "„x.json“: Die Datei gehört zu einer anderen Anwendung.", "ohne Doppelpunkt und Strich wie bisher")
    }

    @Test("RS-B3 (A18, E1876): Ließ sich eine Datei nicht lesen, nennt ein Systemtext den Grund hinter „… wurde nicht geöffnet“ — die eigenen Texte des Lesewegs nennen die Datei schon und bleiben (E1941)")
    func rsB3SystemtextAlsGrund() {
        let system = NSError(domain: NSPOSIXErrorDomain, code: 5,
                             userInfo: [NSLocalizedDescriptionKey: "Ein-/Ausgabefehler beim Lesen."])
        #expect(Planungsspeicher.unlesbarText(system, name: "x.json") == "„x.json“ wurde nicht geöffnet: Ein-/Ausgabefehler beim Lesen.")
        let mitDoppelpunkt = NSError(domain: NSPOSIXErrorDomain, code: 5,
                                     userInfo: [NSLocalizedDescriptionKey: "Lesefehler: Die Platte antwortet nicht."])
        #expect(Planungsspeicher.unlesbarText(mitDoppelpunkt, name: "x.json")
                == "„x.json“ wurde nicht geöffnet. Lesefehler: Die Platte antwortet nicht.", "ein Doppelpunkt im Systemtext: eigener Satz (R15)")
        let eigen = Ablage.Lesefehler(text: "„x.json“ ist keine reguläre Datei.")
        #expect(Planungsspeicher.unlesbarText(eigen, name: "x.json") == "„x.json“ ist keine reguläre Datei — die Datei wurde nicht geöffnet.")
        let datei = URL(fileURLWithPath: "/tmp/x.json")
        for text in [Planungsspeicher.unlesbarText(system, name: "x.json"), Planungsspeicher.unlesbarText(eigen, name: "x.json")] {
            #expect(Planungsspeicher.nachgeholterDateifehler(text, datei: datei) == text, "nachgeholt kein zweiter Name davor")
        }
    }

    @Test("RS-B8 (A19, E1877): Anweisungen stehen in einem eigenen Satz — der Grund „mehr als ein Komma“ der Namensliste und der Einwand zum langen Kennwort")
    func rsB8AnweisungAlsEigenerSatz() {
        let fehler = Namenszeilen.lesen("Abel, Anna, Maria").fehler
        #expect(fehler.map(\.grund) == ["Der Name enthält mehr als ein Komma. Bitte den Namen als „Nachname, Vorname“ schreiben."])
        let lang = String(repeating: "a", count: 40)
        #expect(Sitzplandruck.kennwortEinwand(lang)
                == "Der Kennwortschutz des PDF-Formats nimmt höchstens \(Sitzplandruck.kennwortHoechstens) Zeichen. Dieses Kennwort hat 40.")
    }

    @Test("RS-B8 (A19, E1877): Die Gründe des Formwächters sagen nicht mehr „die App schreibt nichts“ — der Rahmen der Autosicherung sagt es selbst, und kein Satz trägt zwei Punkte hintereinander")
    func rsB8FormwaechterOhneDoppelteZusage() throws {
        let ort = try ordner("formwaechter")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: ort.appending(component: "planung.json").path)
            try? FileManager.default.removeItem(at: ort)
        }
        let ablage = Ablage(ordner: ort)
        let eigener = Tresor.neu()
        try eigener.passphraseSetzen("Eine Passphrase für BP4", runden: Tresor.rundenMindestens)
        let fremder = Tresor.neu()
        try fremder.passphraseSetzen("Eine andere Passphrase für BP4", runden: Tresor.rundenMindestens)
        try fremder.versiegeln(try Planungsdatei.schreiben(try planung("Form")), inhalt: .planung, ziel: .ablage).write(to: ablage.datei)
        let ohneSchluessel = try #require(Ablage.formwaechter(ablage.datei, tresor: nil))
        #expect(ohneSchluessel.grund == "„planung.json“ ist verschlüsselt, und diese Sitzung hat keinen Schlüssel dafür")
        let andererSchluessel = try #require(Ablage.formwaechter(ablage.datei, tresor: eigener))
        #expect(andererSchluessel.grund == "„planung.json“ ist mit einem anderen Schlüssel verschlüsselt als dem dieser Sitzung")
        #expect(Sicherungsdienst.Stoerung.form(ohneSchluessel.grund).text.hasPrefix(
            "Die Ablage auf der Platte ist anders geschützt, als diese Sitzung erwartet: „planung.json“ ist verschlüsselt, und "
            + "diese Sitzung hat keinen Schlüssel dafür. Die Autosicherung ruht, und die App überschreibt nichts. "))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: ablage.datei.path)
        let unklar = try #require(Ablage.formwaechter(ablage.datei, tresor: eigener))
        #expect(unklar.anlass == .ungewiss && unklar.grund == "„planung.json“ ließ sich nicht einsehen (keine Berechtigung). "
                + "Es ist unklar, ob die Datei verschlüsselt ist.", Comment(rawValue: unklar.grund))
        let stoerung = Sicherungsdienst.Stoerung.formUnklar(unklar.grund).text
        // V-BP4-3 (E1945): In der Störung entfällt der Zusatz — ihr Rahmen sagt die Unklarheit selbst.
        #expect(stoerung.hasPrefix("Es ließ sich nicht feststellen, was auf der Platte liegt: „planung.json“ ließ sich nicht einsehen "
                                   + "(keine Berechtigung). Die Autosicherung ruht — solange offen ist, ob dort Schutz liegt, "),
                Comment(rawValue: stoerung))
        #expect(!stoerung.contains("Es ist unklar"), Comment(rawValue: stoerung))
        for text in [stoerung, Sicherungsdienst.Stoerung.form(ohneSchluessel.grund).text] {
            #expect(!text.contains("..") && !text.contains("App schreibt nichts"), Comment(rawValue: text))
        }
        // Im Rahmen der Dienste: als eigener Satz hinter dem Doppelpunkt.
        #expect("Die Sitzpläne ließen sich nicht sichern\(unklar.grund.alsGrund)."
                == "Die Sitzpläne ließen sich nicht sichern: „planung.json“ ließ sich nicht einsehen (keine Berechtigung). "
                + "Es ist unklar, ob die Datei verschlüsselt ist.")
    }

    @Test("RS-B8 (V-BP4-4, E1946): Eine Datei, die sich nicht deuten lässt, nennt der Grund ohne Gedankenstrich — „… lässt sich weder als Planung noch als Behälter deuten“; die Störung sagt die Unklarheit nicht dreimal (V-BP4-3, E1945)")
    func rsB8UndeutbarOhneGedankenstrich() throws {
        let ort = try ordner("undeutbar")
        defer { try? FileManager.default.removeItem(at: ort) }
        let ablage = Ablage(ordner: ort)
        try Data([0x00, 0xFF, 0x7B, 0x22, 0x68, 0x61, 0x6C, 0x62]).write(to: ablage.datei)
        let sperre = try #require(Ablage.formwaechter(ablage.datei, tresor: nil))
        #expect(sperre.anlass == .ungewiss)
        #expect(sperre.grund == "„planung.json“ lässt sich weder als Planung noch als Behälter deuten. Es ist unklar, ob die Datei "
                + "verschlüsselt ist.", Comment(rawValue: sperre.grund))
        let stoerung = Sicherungsdienst.Stoerung.formUnklar(sperre.grund).text
        #expect(stoerung.hasPrefix("Es ließ sich nicht feststellen, was auf der Platte liegt: „planung.json“ lässt sich weder als "
                                   + "Planung noch als Behälter deuten. Die Autosicherung ruht — "), Comment(rawValue: stoerung))
        // In den Warnungen der Dienste bleibt der Zusatz (E1877) — dort steht er allein.
        #expect("Die Sitzpläne ließen sich nicht sichern\(sperre.grund.alsGrund)."
                == "Die Sitzpläne ließen sich nicht sichern: „planung.json“ lässt sich weder als Planung noch als Behälter deuten. "
                + "Es ist unklar, ob die Datei verschlüsselt ist.")
        // Ein Grund ohne den Zusatz bleibt in der Störung, wie er ist.
        #expect(Sicherungsdienst.Stoerung.formUnklar("etwas anderes").text.hasPrefix(
            "Es ließ sich nicht feststellen, was auf der Platte liegt: etwas anderes. Die Autosicherung ruht — "))
    }

    @Test("RS-D4 (V-BP4-5, E1947; Z-BP4-08): Eine Sitzplandatei aus einer älteren Fassung ohne Sitzplan — die Rückfrage spricht von der Datei, nicht von Sitzplänen")
    func rsD4LeereDateiAusAeltererFassung() {
        #expect(Planungsspeicher.klartextfrage(0, bereinigt: nil, ausAeltererFassung: true, kopie: "sitzplaene-fassung1-s1.json")
                == "Eine Sitzplandatei liegt im Klartext neben der versiegelten Planung, enthält aber keinen lesbaren Sitzplan. "
                + "Jetzt versiegeln oder beiseitelegen?\n\nDie Datei stammt aus einer älteren Fassung. Das Original liegt als "
                + "„sitzplaene-fassung1-s1.json“ neben der Planung.\n\nVersiegelt gehört die Datei zu dieser Planung. "
                + "Beiseitegelegtes bleibt als Rettungskopie neben der Planung.")
        #expect(Planungsspeicher.klartextfrage(2, bereinigt: nil, ausAeltererFassung: true, kopie: "sitzplaene-fassung1-s1.json")
                .contains("\n\nDie Sitzpläne stammen aus einer älteren Fassung; das Original liegt als „sitzplaene-fassung1-s1.json“ "
                          + "neben der Planung.\n\n"), "mit Sitzplänen bleibt der Wortlaut (Z-BB1-03)")
    }

    @Test("RS-C1 (V-BP4-8, E1950; Z-BP4N-02): Die Gründe der Importbilanz tragen keinen Gedankenstrich mehr — „Zeile 14: Zwei Gleichnamige in „7b“. Die App rät nicht.“")
    func rsC1ImportbilanzOhneKette() throws {
        let quelle = try HuelltabellePruefungen.quelle("Modell/IServImport.swift")
        #expect(!quelle.contains("— die App rät nicht"))
        #expect(quelle.contains(#"grund: "Zwei Gleichnamige in „\(beschriftung)“. Die App rät nicht.""#))
        #expect(quelle.contains(#"grund: "Mehrere Gleichnamige in diesem Schuljahr. Die App rät nicht.""#))
        #expect(quelle.contains(#"return "Gleichnamig in der Datei (Zeilen \(liste)). Die App rät nicht.""#))
        let bogen = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/ImportBogen.swift")
        #expect(bogen.contains(#"Text("Zeile \(f.nummer): \(f.grund)")"#), "der Rahmen der Bilanz")
        // Das Verhalten der zwei Gründe zu Gleichnamigen hält `ImportPruefungen` wörtlich, das des dritten
        // `ImportLastPruefungen` (Z-BP4M-03).
    }

    @Test("RS-C1 (V-BP4-9, E1951; Z-BP4N-06): Die Hilfe am Knopf „Aus IServ importieren …“ beginnt im Blatt „Lernende“ und, solange der Knopf aktiv ist, im Blatt „Neue Planung“ mit denselben zwei Sätzen")
    func rsC1HilfeAmImportknopfGleich() throws {
        let saetze = "Eine Exportdatei der IServ-Benutzerverwaltung lesen. Die App liest nur Vorname, Nachname und Klasse"
        let lernende = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/LernendenDialog.swift")
        #expect(lernende.contains(".help(\"\(saetze)\")"))
        let knopf = NeuePlanungDialog.importknopf(moeglich: true, sperrhinweis: nil, uebernommen: false)
        #expect(knopf.aktiv && knopf.hilfe.hasPrefix(saetze + ". "), Comment(rawValue: knopf.hilfe))
    }

    @Test("RS-D4 (A23, E1881): Blieb beim Lesen kein Sitzplan übrig, sagt die Rückfrage das, statt „0 Sitzpläne“ zu zählen — und der Satz zum Original steht für jede Zahl allein")
    func rsD4KeinLesbarerSitzplan() {
        let bereinigt = "2 Sitzpläne ohne lesbare Tische entfernt"
        #expect(Planungsspeicher.klartextfrage(0, bereinigt: bereinigt, ausAeltererFassung: false, kopie: "sitzplaene-bereinigt-s1.json")
                == "Eine Sitzplandatei liegt im Klartext neben der versiegelten Planung, enthält aber keinen lesbaren Sitzplan. "
                + "Jetzt versiegeln oder beiseitelegen?\n\nBeim Lesen bereinigt: 2 Sitzpläne ohne lesbare Tische entfernt. Das "
                + "Original liegt als „sitzplaene-bereinigt-s1.json“ neben der Planung.\n\nVersiegelt gehört die Datei zu dieser "
                + "Planung. Beiseitegelegtes bleibt als Rettungskopie neben der Planung.")
        #expect(Planungsspeicher.klartextVersiegelt(0) == "Die Sitzplandatei ist jetzt versiegelt und enthält keinen Sitzplan.")
        #expect(Planungsspeicher.klartextfrage(2, bereinigt: "1 Sitzplan ohne lesbare Tische entfernt", ausAeltererFassung: false,
                                               kopie: "sitzplaene-bereinigt-s1.json")
                == "2 Sitzpläne liegen im Klartext neben der versiegelten Planung. Jetzt versiegeln oder beiseitelegen?\n\n"
                + "Beim Lesen bereinigt: 1 Sitzplan ohne lesbare Tische entfernt. Das Original liegt als "
                + "„sitzplaene-bereinigt-s1.json“ neben der Planung.\n\nVersiegelt gehören sie zu dieser Planung. "
                + "Beiseitegelegtes bleibt als Rettungskopie neben der Planung.")
        #expect(Planungsspeicher.klartextfrage(1, bereinigt: nil, ausAeltererFassung: false, kopie: nil)
                == "1 Sitzplan liegt im Klartext neben der versiegelten Planung. Jetzt versiegeln oder beiseitelegen?\n\n"
                + "Versiegelt gehört er zu dieser Planung. Beiseitegelegtes bleibt als Rettungskopie neben der Planung.",
                "ohne Bereinigung der Wortlaut aus E1540")
        #expect(Planungsspeicher.klartextVersiegelt(1) == "1 Sitzplan ist jetzt versiegelt."
                && Planungsspeicher.klartextVersiegelt(3) == "3 Sitzpläne sind jetzt versiegelt.")
    }

    @Test("RS-E13 (A24, E1882): Nach dem Neubeginn heißt es „einrichten“, nicht „wieder einrichten“ — auch wo vorher nichts eingerichtet war")
    func rsE13OhneWieder() {
        for (alarm, neuere) in [(false, false), (true, false), (false, true)] {
            let text = Planungsspeicher.neubeginnMeldung(unterordner: "beiseite-1", nachAlarm: alarm, neuere: neuere)
            #expect(text.hasSuffix(" Verschlüsselung und Sicherungskopie sind jetzt aus; beides lässt sich unter „Einstellungen“ einrichten."),
                    Comment(rawValue: text))
            #expect(!text.contains("wieder"))
        }
    }

    @Test("RS-C8 (A22, E1880): Die Meldung zum unvollendeten Schuljahreswechsel nennt ihn „diesen Übergang“ — wie die Werkzeugleiste")
    func rsC8WechselUndUebergang() throws {
        let satz = try #require(try HuelltabellePruefungen.satz("Speicher/Planungsspeicher+Jahreswechsel.swift",
                                                               ab: "Die App hat noch nicht alle Dateien des Schuljahreswechsels"))
        #expect(satz.contains("Bis dieser Übergang eingesetzt ist, ruht die Autosicherung. Die App versucht es")
                && satz.hasSuffix("vollendet den Übergang spätestens beim nächsten Start."), Comment(rawValue: satz))
        #expect(Sicherungsdienst.Stoerung.uebergangOffen("x").text.contains("Bis der Übergang eingesetzt ist"),
                "die Werkzeugleiste spricht vom Übergang")
    }

    @Test("F103-07, V7: Die Stellen, die einen Namen oder Pfad direkt zeigen, bereinigen ihn — Unterzeile des Import-Bogens, Zeile nach dem Bogen und Zielordner der Kopie")
    func f10307DirektGezeigteNamen() throws {
        #expect(ImportBogen.quellzeile(name: "kla\(Self.umkehr)ssen.csv", bytes: 120) == "„klassen.csv“ · 120 Byte")
        let lesung = IServImport.Lesung(zeilen: [IServImport.Zeile(nummer: 2, vorname: "Ada", nachname: "Abel", klasse: "5a")])
        #expect(NeuePlanungDialog.importzeile(lesung, datei: "kla\(Self.umkehr)ssen.csv").hasPrefix("Aus „klassen.csv“"),
                "die Zeile nach dem Import-Bogen in „Neue Planung“")
        let dialoge = HuelltabellePruefungen.code(try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/WeitereDialoge.swift"))
        #expect(dialoge.components(separatedBy: "Pfade.angezeigt(speicher.autoexportOrdner)").count == 3,
                "Text und Hilfe des Zielordners")
        #expect(!dialoge.contains("? speicher.autoexportOrdner :"), "kein roher Pfad in der Anzeige")
    }

    @Test("N4 (E1896): Solange die Planung verschlüsselt und nicht geöffnet ist, lautet der Untertitel der Kopfleiste „Planung verschlüsselt“ — geöffnet nennt er die Kennzahlen")
    func n4UntertitelVerschluesselt() async throws {
        let ort = try ordner("n4")
        defer { try? FileManager.default.removeItem(at: ort) }
        let ablage = Ablage(ordner: ort)
        let wort = "Ein Satz für den Untertitel in BP4"
        let tresor = Tresor.neu()
        try tresor.passphraseSetzen(wort, runden: Tresor.rundenMindestens)
        let plan = try planung("Untertitel")
        try tresor.versiegeln(try Planungsdatei.schreiben(plan), inhalt: .planung, ziel: .ablage).write(to: ablage.datei)
        let s = Planungsspeicher(ablage: ablage)
        #expect(s.kennzahlen == "Noch keine Planung angelegt", "vor dem Start")
        s.starten()
        #expect(s.verschluesselungsstand == .gesperrt && !s.ausNeuererFassung)
        #expect(s.kennzahlen == "Planung verschlüsselt" && s.kennzahlen == Planungsspeicher.planungVerschluesselt,
                Comment(rawValue: s.kennzahlen))
        s.entsperrungAbbrechen()
        #expect(s.kennzahlen == "Planung verschlüsselt", "auch nach abgebrochenem Entsperren")
        await s.entsperren(passphrase: wort)
        #expect(s.planung != nil && s.kennzahlen == plan.kennzahlen, Comment(rawValue: s.kennzahlen))
    }

    @Test("N4 (E1896, E1944): Ohne Planung und ohne Verschlüsselung bleibt der Untertitel „Noch keine Planung angelegt“ — bei einer Planung aus einer neueren Fassung lautet er wie die Mitte")
    func n4UntertitelOhnePlanung() throws {
        #expect(Planungsspeicher.untertitelOhnePlanung(gesperrt: false, ausNeuererFassung: false) == "Noch keine Planung angelegt")
        #expect(Planungsspeicher.untertitelOhnePlanung(gesperrt: true, ausNeuererFassung: false) == "Planung verschlüsselt")
        #expect(Planungsspeicher.untertitelOhnePlanung(gesperrt: true, ausNeuererFassung: true) == "Planung aus einer neueren Fassung")
        let leer = try ordner("n4-leer")
        let neuere = try ordner("n4-neuere")
        defer {
            try? FileManager.default.removeItem(at: leer)
            try? FileManager.default.removeItem(at: neuere)
        }
        let ohne = Planungsspeicher(ablage: Ablage(ordner: leer))
        ohne.starten()
        #expect(ohne.planung == nil && ohne.kennzahlen == "Noch keine Planung angelegt")
        var objekt = try #require(JSONSerialization.jsonObject(with: try Planungsdatei.schreiben(try planung("Neuer"))) as? [String: Any])
        objekt["version"] = Kennwerte.dateiVersion + 1
        try JSONSerialization.data(withJSONObject: objekt).write(to: Ablage(ordner: neuere).datei)
        let s = Planungsspeicher(ablage: Ablage(ordner: neuere))
        s.starten()
        #expect(s.ausNeuererFassung, "\(s.meldungen.map(\.text))")
        #expect(s.kennzahlen == "Planung aus einer neueren Fassung" && s.kennzahlen == Planungsspeicher.planungAusNeuererFassung,
                Comment(rawValue: s.kennzahlen))
        let ansicht = try HuelltabellePruefungen.quelle("Oberflaeche/Hauptansicht.swift")
        #expect(ansicht.contains("Label(Planungsspeicher.planungAusNeuererFassung, systemImage: Zeichen.warnung)"),
                "Mitte und Untertitel nehmen denselben Wortlaut")
    }

    @Test("RS-B8 (A19, E1877; Z-BP4-01): Der Grund „unbrauchbar“ endet ohne Punkt — im kurzen Rahmen der Störung, wie die zwei Blätter zur Verschlüsselung ihn bauen, steht kein doppelter Punkt")
    func rsB8UnbrauchbarOhneDoppeltenPunkt() throws {
        let ort = try ordner("unbrauchbar")
        defer { try? FileManager.default.removeItem(at: ort) }
        let ablage = Ablage(ordner: ort)
        let tresor = Tresor.neu()
        try tresor.passphraseSetzen("Ein Satz für den Behälter in BP4", runden: Tresor.rundenMindestens)
        try FormwaechterPruefungen.neuereFassung(tresor).write(to: ablage.datei)
        let sperre = try #require(Ablage.formwaechter(ablage.datei, tresor: tresor))
        #expect(sperre.anlass == .unbrauchbar && sperre.grund.hasSuffix("bitte die App aktualisieren"), Comment(rawValue: sperre.grund))
        // Der kurze Rahmen, wie die zwei Blätter ihn bauen (Z-BP4N-04) — mit dem Kurztext der Störung als Sperrgrund;
        // dass der Übergang ihn so durchreicht, steht in einer gesperrten Datei und ist hier nicht geprüft.
        let kurz = Sicherungsdienst.Stoerung.formUnbrauchbar(sperre.grund).kurz
        let zeile = kurz.satzanfang.nachVorgangAlsSatz("Die Verschlüsselung lässt sich gerade nicht ändern") + " "
            + "Sobald die Sicherung wieder gelingt, geht es weiter."
        #expect(!zeile.contains("..") && zeile.contains("aktualisieren. Sobald"), Comment(rawValue: zeile))
        for (blatt, vorgang) in [("VerschluesselungDialog", "ändern"), ("ErsteinrichtungDialog", "einschalten")] {
            let quelle = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/\(blatt).swift")
            #expect(quelle.contains("Erlaeuterung(sperrgrund.satzanfang.nachVorgangAlsSatz(\"Die Verschlüsselung lässt sich gerade nicht \(vorgang)\")\n"
                                    + "                                 + \" \"\n"), "\(blatt): der Rahmen der Warnzeile")
        }
    }

    @Test("F103-07, V7 (Z-BP4-04): Die allgemeine Warnung des Übergangs wird auch erkannt, wenn ihr Grund ein Richtungszeichen trug — der Fang hält sie bereinigt")
    func f10307AllgemeineWarnungMitRichtungszeichen() {
        let grund = "die Datei „pla\(Self.umkehr)n.json“ ließ sich nicht schreiben"
        let roh = grund.satzanfang.nachVorgangAlsSatz("Verschlüsselung nicht eingeschaltet") + " Die Planung bleibt, wie sie war. Zusatz."
        let gefangen = [(text: Planungsdatei.ohneSteuerzeichen(roh), art: Meldung.Art.warnung)]
        let ergebnis = Planungsspeicher.allgemeineAbtrennen(gefangen, grund: grund)
        #expect(ergebnis.uebrige.isEmpty && ergebnis.zusatz == " Zusatz.", "\(ergebnis.uebrige.map(\.text)) — \(ergebnis.zusatz)")
    }

    @Test("N3 (E1895): Die Knopfreihe im Startbildschirm „Planung verschlüsselt“ behält ihre volle Breite — und Mitte und Untertitel nehmen denselben Wortlaut")
    func n3KnopfreiheInVollerBreite() throws {
        let quelle = try HuelltabellePruefungen.quelle("Oberflaeche/Hauptansicht.swift")
        let anfang = try #require(quelle.range(of: "private var gesperrt: some View {"))
        let ende = try #require(quelle.range(of: "private var willkommen: some View {"))
        let rumpf = String(quelle[anfang.upperBound..<ende.lowerBound])
        #expect(rumpf.contains("            .fixedSize()\n            .controlSize(.large)\n            .disabled(speicher.entsperrungLaeuft)\n"),
                "die Reihe nimmt ihre eigene Breite, statt mit „…“ zu kürzen")
        #expect(rumpf.contains("Label(Planungsspeicher.planungVerschluesselt, systemImage: Zeichen.schloss)"))
    }

    @Test("RS-C1 (A20, E1878): In den sechs Dialogen trägt kein Satz eines Hinweistexts zwei der Zeichen Gedankenstrich, Semikolon und Doppelpunkt")
    func rsC1KeineKettenInHinweistexten() throws {
        let marken = [" — ", "; ", ": "]
        var funde: [String] = []
        for name in ["ArchivAnsicht", "ImportBogen", "LernendenDialog", "NeuePlanungDialog", "VorhabenDialog", "WeitereDialoge"] {
            let quelle = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/\(name).swift")
            // Je Zeile die Zeichenketten; beginnt die Zeile mit „+“, setzt ihre erste die letzte der Zeile davor fort.
            var texte: [String] = []
            for zeile in quelle.components(separatedBy: "\n") {
                let knapp = zeile.trimmingCharacters(in: .whitespaces)
                guard !knapp.hasPrefix("//") else { continue }
                var teile = Self.literale(zeile)
                guard !teile.isEmpty else { continue }
                if knapp.hasPrefix("+"), !texte.isEmpty { texte[texte.count - 1] += teile.removeFirst() }
                texte += teile
            }
            for text in texte {
                for satz in Self.saetze(text)
                where marken.reduce(0, { $0 + satz.components(separatedBy: $1).count - 1 }) >= 2 {
                    funde.append("\(name): \(satz)")
                }
            }
        }
        #expect(funde.isEmpty, Comment(rawValue: funde.joined(separator: "\n")))
        // Die Satzteilung selbst (Z-BP4N-01): Eine Kette mit Abkürzungen bleibt ein Satz, zwei Sätze bleiben zwei.
        #expect(Self.saetze("⌘K — je Zeile Mo. bis Fr. ankreuzen; der Dialog hebt sie hervor").count == 1)
        #expect(Self.saetze("Ab der 5. Woche gilt es — z. B. hier; dann dort").count == 1)
        #expect(Self.saetze("⌘K — je Zeile ggf. Tage ankreuzen; siehe Nr. 5 bzw. Kurs").count == 1, "groß weiter (Z-BP4M-02)")
        #expect(Self.saetze("Das Archiv ist 70 MB groß. Ab 128 MB nimmt es kein weiteres Schuljahr auf.").count == 2)
        // Die Prüfung sieht nicht in Interpolationen und nicht über zwei Ausdrücke hinweg: die Zeile nach dem Import und
        // die Fehlerzeilen („Zeile 3 („…“): ‹Grund›“) halten eigene Prüfungen und der Quelltext unten.
        for name in ["LernendenDialog", "NeuePlanungDialog"] {
            let quelle = try HuelltabellePruefungen.quelle("Oberflaeche/Dialoge/\(name).swift")
            #expect(quelle.contains(#"return kopf + AttributedString(" („\(fehler.zeile)“): \(fehler.grund)")"#), "\(name): Fehlerzeile")
        }
    }

    /// Die Zeichenketten einer Quellzeile, ohne Interpolationen zu deuten. Grenze: Steht in einer Interpolation selbst
    /// eine Zeichenkette („\(x ? "a" : "b")“), endet der Text dort. Eine Kette über diese Stelle hinweg sieht die Prüfung
    /// nicht.
    private static func literale(_ zeile: String) -> [String] {
        var aus: [String] = []
        var offen: String?
        var flucht = false
        for zeichen in zeile {
            if let text = offen {
                if flucht {
                    offen = text + String(zeichen)
                    flucht = false
                } else if zeichen == "\\" {
                    offen = text + "\\"
                    flucht = true
                } else if zeichen == "\"" {
                    aus.append(text)
                    offen = nil
                } else {
                    offen = text + String(zeichen)
                }
            } else if zeichen == "\"" {
                offen = ""
            }
        }
        return aus
    }

    private static let abkuerzungen: Set<String> = ["bzw", "ggf", "ca", "Nr", "inkl", "evtl", "usw", "Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]

    /// Die Sätze eines Texts: getrennt hinter „.“, „!“ oder „?“ mit folgendem Leerzeichen. Kein Satzende ist ein Punkt
    /// in vier Fällen: Es geht klein weiter („Mo. bis Fr. ankreuzen“), vor dem Punkt steht ein einzelner Buchstabe
    /// („z. B.“), eine Ziffer („5. Woche“) oder eine der Abkürzungen aus `abkuerzungen` („ggf. Tage“, „Nr. 5“). Sonst
    /// zerfiele eine Kette in Stücke mit je einer Marke (Z-BP4N-01, Z-BP4M-02). Eine Abkürzung, die nicht in der Liste
    /// steht, trennt vor einem großgeschriebenen Wort weiter.
    private static func saetze(_ text: String) -> [String] {
        let zeichen = Array(text)
        var aus: [String] = []
        var satz = ""
        for (stelle, eines) in zeichen.enumerated() {
            let nachSchluss = eines == " " && stelle > 0 && ".!?".contains(zeichen[stelle - 1])
            let kleinWeiter = stelle + 1 < zeichen.count && zeichen[stelle + 1].isLowercase
            let nachZiffer = stelle > 1 && zeichen[stelle - 1] == "." && zeichen[stelle - 2].isNumber
            let nachEinzelbuchstabe = stelle > 1 && zeichen[stelle - 1] == "." && zeichen[stelle - 2].isLetter
                && (stelle == 2 || !zeichen[stelle - 3].isLetter)
            var wort = ""
            var davor = stelle - 2
            while nachSchluss, davor >= 0, zeichen[davor].isLetter {
                wort.insert(zeichen[davor], at: wort.startIndex)
                davor -= 1
            }
            let nachAbkuerzung = nachSchluss && zeichen[stelle - 1] == "." && abkuerzungen.contains(wort)
            if nachSchluss && !kleinWeiter && !nachZiffer && !nachEinzelbuchstabe && !nachAbkuerzung {
                aus.append(satz)
                satz = ""
            } else {
                satz.append(eines)
            }
        }
        aus.append(satz)
        return aus
    }

    // ── BP7 (v104): der Baustein mit Schlusspunkt (A17) ─────────────────────────────────────────────────────────────

    @Test("RS-B2, RS-B5 (A17, E1875; F103-09 Teil 3b): Der Baustein nachVorgangAlsSatz endet mit genau einem Punkt — nach einem kurzen Grund, nach einem Grund mit eigenem Schlusspunkt und nach einem Grund mit Doppelpunkt")
    func rsB2NachVorgangAlsSatz() {
        let rahmen = "Die Datei konnte nicht geschrieben werden"
        #expect("Die Lernendenverwaltung ist nicht offen".nachVorgangAlsSatz(rahmen)
                == "Die Datei konnte nicht geschrieben werden: Die Lernendenverwaltung ist nicht offen.")
        #expect("Der Datenträger ist voll.".nachVorgangAlsSatz(rahmen)
                == "Die Datei konnte nicht geschrieben werden: Der Datenträger ist voll.", "kein zweiter Punkt")
        let mitDoppelpunkt = "der neue Stand ließ sich nicht anlegen: „planung.json“ ließ sich nicht ersetzen (nicht erlaubt)."
        #expect(mitDoppelpunkt.nachVorgangAlsSatz("Passphrase nicht geändert") + " Die Planung bleibt, wie sie war."
                == "Passphrase nicht geändert. Der neue Stand ließ sich nicht anlegen: „planung.json“ ließ sich nicht "
                + "ersetzen (nicht erlaubt). Die Planung bleibt, wie sie war.")
    }

    @Test("RS-B4, RS-B9 (A17, E1875): Keiner der zwölf umgestellten Aufrufer setzt den Schlusspunkt hinter nachVorgang noch selbst, und die drei Stellen aus RS-B9 nehmen den Baustein mit Punkt",
          arguments: ["Oberflaeche/Dialoge/ErsteinrichtungDialog.swift", "Oberflaeche/Dialoge/VerschluesselungDialog.swift",
                      "Dienste/Listendruck.swift", "Dienste/Sitzplandruck.swift", "Speicher/Planungsspeicher+Dateien.swift",
                      "Speicher/Planungsspeicher+Termine.swift", "Speicher/Planungsspeicher+Lernende.swift",
                      "Speicher/Planungsspeicher+Sicherungskopie.swift", "Speicher/Planungsspeicher.swift",
                      "Speicher/Statusabgleich.swift", "Speicher/Sicherungsdienst.swift",
                      "Speicher/Planungsspeicher+Status.swift"])
    func rsB4KeinAufruferOhneSchlusspunkt(_ datei: String) throws {
        let quelle = try HuelltabellePruefungen.quelle(datei)
        #expect(!quelle.contains(".nachVorgang(") && quelle.contains(".nachVorgangAlsSatz("), Comment(rawValue: datei))
        if datei.hasSuffix("+Termine.swift") {
            #expect(quelle.components(separatedBy: ".nachVorgangAlsSatz(").count == 4, "die drei Stellen aus RS-B9")
        }
    }

    @Test("RS-B4 (A17, E1875, Z-BP7-05): Über alle lesbaren Quelldateien steht der Baustein ohne Schlusspunkt genau einmal, im Blatt der Sicherung, und hinter keinem nachVorgangAlsSatz hängt ein Rahmen noch einen Punkt an")
    func rsB4UeberAlleQuellenEinPunkt() throws {
        let ordner = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung")
        let aufzaehlung = try #require(FileManager.default.enumerator(at: ordner, includingPropertiesForKeys: nil))
        var ohnePunkt: [String] = []
        var doppelt: [String] = []
        var aufrufe = 0
        for case let datei as URL in aufzaehlung where datei.pathExtension == "swift" {
            // Die gesperrten Dateien liest die Prüfung nicht (wie `keinTextUnterDemKasten`).
            guard !["Tresor.swift", "Uebergang.swift", "Planungsspeicher+Verschluesselung.swift"]
                .contains(datei.lastPathComponent) else { continue }
            let quelle = try String(contentsOf: datei, encoding: .utf8)
            let name = datei.lastPathComponent
            ohnePunkt += Array(repeating: name, count: quelle.components(separatedBy: ".nachVorgang(").count - 1)
            // Hinter der schließenden Klammer jedes Aufrufs darf kein `+ "."` und kein `+ ". …"` folgen.
            let teile = quelle.components(separatedBy: ".nachVorgangAlsSatz(")
            for teil in teile.dropFirst() {
                aufrufe += 1
                var tiefe = 1
                var ende = teil.startIndex
                for i in teil.indices {
                    if teil[i] == "(" { tiefe += 1 } else if teil[i] == ")" { tiefe -= 1 }
                    if tiefe == 0 { ende = teil.index(after: i); break }
                }
                try #require(tiefe == 0, "Klammer gefunden — \(name)")
                let danach = teil[ende...].drop { $0.isWhitespace }
                if danach.hasPrefix("+ \".\"") || danach.hasPrefix("+ \". ") { doppelt.append(name) }
            }
        }
        // Zwei Fundstellen: die Zeile im Blatt und der Kern von `nachVorgangAlsSatz` selbst.
        #expect(ohnePunkt.sorted() == ["Satzbausteine.swift", "WeitereDialoge.swift"],
                "genau eine Zeile ohne Schlusspunkt, dazu der Kern des neuen Bausteins — \(ohnePunkt)")
        #expect(doppelt.isEmpty, "kein zweiter Punkt hinter dem Baustein — \(doppelt)")
        #expect(aufrufe >= 25, "die Aufrufer gefunden: \(aufrufe)")
        let bausteine = try HuelltabellePruefungen.quelle("Modell/Satzbausteine.swift")
            .replacingOccurrences(of: "\n    /// ", with: " ")
        #expect(bausteine.contains("gilt dieser Baustein nur noch für eine Zeile, die bewusst ohne Schlusspunkt steht "
                                   + "(die Zeile zur Fassung davor im Blatt der Sicherung"))
    }

    @Test("RS-B8 (A19, E1877), Gründe für gesperrte Rahmen: Archivgrenze und unvollständiger Rückweg stehen als zwei Sätze, und ein Grund aus zwei Sätzen folgt dem Vorgang nach einem Doppelpunkt statt in einer Klammer")
    func rsB8GruendeAlsZweiSaetze() {
        #expect(Lernendendienst.archivgrund(129 * 1_048_576)
                == "das Archiv wäre mit 129 MB größer als die Grenze von 128 MB. Ältere Schuljahre lassen sich im Archiv löschen.")
        #expect(Ablage.teilscheiternText(grund: "Keine Berechtigung.", unterordner: "versiegelt-x", uebrig: ["a.json"])
                == "Keine Berechtigung. „a.json“ liegt noch im Unterordner „versiegelt-x“. Bitte diese Datei zurück in den "
                + "Ordner der Ablage legen.")
        // Der Rahmen von „Neue Planung“ bekommt den Grund ohne Schlusspunkt; in der Klammer stünden zwei Sätze.
        let grund = "die App hat die Jahresdatei in dieser Sitzung noch nicht gelesen. Bitte nach dem nächsten Sichern oder "
            + "einem Neustart erneut versuchen"
        #expect("Die neue Planung wurde nicht angelegt\(grund.alsGrund). Die bisherige gilt weiter."
                == "Die neue Planung wurde nicht angelegt: Die App hat die Jahresdatei in dieser Sitzung noch nicht gelesen. "
                + "Bitte nach dem nächsten Sichern oder einem Neustart erneut versuchen. Die bisherige gilt weiter.")
        #expect("kein lesbares JSON".alsGrund == " (kein lesbares JSON)", "ein kurzer Grund bleibt in der Klammer")
    }

    @Test("F104-08 (2): Jeder Sperrgrund der drei Dienste geht durch die Bereinigung wie Meldungen und Rückfragen, und jeder Fehlertext mit dem Inhalt eines Behälterkopfs ist bekannt")
    func f10408SperrgruendeBereinigt() throws {
        let dienste = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Quellen/Unterrichtsplanung/Dienste")
        // Je Dienst sperrt nur `sperren` die Quelle mit einem Grund von außen, und `sperren` bereinigt zuerst. Ein fester
        // Grund der App selbst darf auch woanders stehen.
        for name in ["Sitzplandienst.swift", "Lernendendienst.swift", "Ordnerzugriff.swift"] {
            let quelle = HuelltabellePruefungen.code(try String(contentsOf: dienste.appending(path: name), encoding: .utf8))
            let teile = quelle.components(separatedBy: "private func sperren(_ roh: String, neuereFassung: Bool = false)")
            #expect(teile.count == 2, "\(name): eine Stelle zum Sperren")
            let erste = teile.count == 2 ? teile[1].split(separator: "\n").dropFirst().first : nil
            #expect(erste?.trimmingCharacters(in: .whitespaces) == "let grund = Planungsdatei.ohneSteuerzeichen(roh)",
                    "\(name): zuerst bereinigt")
            let gruende = quelle.components(separatedBy: "quelle = .gesperrt(").dropFirst().map { String($0.prefix { $0 != ")" }) }
            #expect(gruende.filter { $0 == "grund" }.count == 1, "\(name): ein Grund von außen nur in `sperren` — \(gruende)")
            #expect(gruende.allSatisfy { $0 == "grund" || $0.hasPrefix("Sitzplandienst.") }, "\(name): sonst feste Gründe — \(gruende)")
        }
        // Fehlertexte, die den Inhalt eines Behälterkopfs einsetzen, in allen Quellen (R106-07): je einer in den drei
        // Diensten, einer im Sicherungsdienst (Statusdatei; der Satz geht in eine Meldung, und die bereinigt, E1852) und eine
        // Protokollzeile der Ordnerprobe. Kommt einer dazu, muss sein Weg in die Anzeige bereinigt sein; dann hier eintragen.
        // Die gesperrten Dateien liest die Prüfung nicht.
        var funde: [String] = []
        var gelesen = 0
        let aufzaehlung = try #require(FileManager.default.enumerator(at: dienste.deletingLastPathComponent(),
                                                                      includingPropertiesForKeys: nil))
        for case let datei as URL in aufzaehlung where datei.pathExtension == "swift" {
            guard !["Tresor.swift", "Uebergang.swift", "Planungsspeicher+Verschluesselung.swift"].contains(datei.lastPathComponent)
            else { continue }
            gelesen += 1
            let quelle = try String(contentsOf: datei, encoding: .utf8)
            funde += Array(repeating: datei.lastPathComponent, count: quelle.components(separatedBy: "\\(kopf.inhalt)").count - 1)
        }
        #expect(gelesen >= 100, "der Durchlauf hat die Quellen gelesen — \(gelesen) Dateien")
        #expect(funde.sorted() == ["Lernendendienst.swift", "Ordnerprobe.swift", "Ordnerzugriff.swift", "Sicherungsdienst.swift",
                                   "Sitzplandienst.swift"], "\(funde)")
    }
}
