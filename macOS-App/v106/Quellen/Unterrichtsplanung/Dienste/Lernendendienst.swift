// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

/// Die Lernendenverwaltung auf der Platte (v80): die Jahresdatei
/// `lernende.json` und das Archiv der Vorjahre `archiv.json` — **beide nur als
/// Behälter unter dem Datenschlüssel der Sitzung, nie im Klartext** (E249).
/// Ohne eingeschaltete Verschlüsselung ist das Modul **aus**; bis zum
/// Entsperren **zu**.
///
/// Nach dem Muster des Sitzplandienstes, mit einem Unterschied: Es gibt keinen
/// Klartext. Liegt Klartext unter einem der Namen, wird er beiseitegelegt
/// (`lernende-unerwartet-<Stempel>.json`) und nie übernommen. Geschrieben wird
/// atomar und zurückgelesen; was sich nicht schreiben lässt, gilt für die
/// Sitzung (`ungesichert` nennt den Grund). Eine Datei, die sich nicht deuten
/// lässt, ungewöhnlich groß oder mit einem anderen Schlüssel versiegelt ist,
/// wird beiseitegelegt. Eine, die sich nicht lesen lässt oder aus einer neueren
/// Fassung stammt, bleibt unangetastet, und das Modul ist **gesperrt**, ebenso,
/// wenn sich die Rettungskopie nicht anlegen lässt. Was das Lesen mit Verlust bereinigt, wird
/// gemeldet und als `lernende-bereinigt-<Stempel>.json` bewahrt; ebenso
/// ersetzte Kennungen — danach wird die Datei in beiden Fällen einmal
/// geschrieben (B93, E419, B100). Aus einer älteren Fassung ebenso: bewahrt als
/// `lernende-fassung1-<Stempel>.json`, dann in Fassung 2 geschrieben (E970);
/// treffen beide Anlässe zusammen, gilt `-bereinigt-` (Z-BB1-04).
///
/// Das Archiv wird nur auf Abruf gelesen und nie im Speicher gehalten; ein
/// Archiv, das sich nicht lesen lässt, bleibt liegen, und nichts geht darüber.
/// Im Archiv des Blatts „Lernende“, bei einer Löschung und vor dem Aufheben wird
/// es abseits des Hauptstrangs gelesen; vor dem Beenden, beim Jahreswechsel
/// (E953), in den Übergängen und in den Rückfällen einer Löschung auf ihm (F-02,
/// v89).
/// Mit Verlust oder ersetzten Kennungen gelesen — oder aus einer älteren Fassung
/// (E970) —, wird es zuerst bewahrt und dann einmal geschrieben (B101, E456);
/// misslingt die Kopie, gilt es bei Verlust oder ersetzten Kennungen — anders
/// als die Jahresdatei — als nicht lesbar, aus einer älteren Fassung allein
/// bleibt es lesbar (Z-BB1-08). Ist das Schreiben gesperrt, wird
/// weder kopiert noch geschrieben; der bereinigte Stand gilt dann nur für diesen
/// Aufruf und gibt kein Schreiben frei (E472, Z-AV10-01).
/// Die Übergänge des Schutzes gehen über den Übergabestand (E47): Der Dienst
/// liefert beide Dateien unter dem neuen Schlüssel und schaltet nach der Marke
/// um — entsiegelt wird nie.
@MainActor
@Observable
final class Lernendendienst {

    enum Quelle: Equatable, Sendable {
        /// Die Verschlüsselung ist nicht eingeschaltet — das Modul ist aus (E249).
        case aus
        /// Die Ablage liegt versiegelt, der Schlüssel ist noch zu.
        case zu
        /// Versiegelt unter dem Datenschlüssel, offen.
        case behaelter
        /// Die Datei liegt, wird aber nicht angefasst — bis ein späterer Start sie liest oder beiseitelegt, aus einer
        /// neueren Fassung bis zu einer neueren App.
        case gesperrt(String)
    }

    private(set) var quelle: Quelle = .aus
    /// Kommt die Sperre aus einer neueren Fassung der App? Dann nennt der Hinweis keinen späteren Start, der nicht
    /// hilft (H6, E1732; E1823), ebenso das Abweisen der Verschlüsselung (H12, E1739). Gilt nur bei gesperrter
    /// `quelle`; jedes Sperren setzt es neu.
    private(set) var sperreAusNeuererFassung = false

    /// Die Jahresdatei — `nil`, solange keine angelegt ist; gilt nur, solange `schreibbar`.
    private(set) var bestand: Lernendenbestand?

    /// Die Platte trägt nicht den Stand der Sitzung — der Grund; `nil` heißt gesichert.
    private(set) var ungesichert: String?

    /// Das Original einer verlustbehaftet, mit ersetzten Kennungen oder aus einer
    /// älteren Fassung (E970) gelesenen Jahresdatei ist noch nicht bewahrt — bis die Kopie liegt, geht nichts über
    /// die Datei (E46, E419).
    private(set) var ausstehendeKopie: String?

    /// Die Kopie, die erst ein Schreiben nach dem Öffnen anlegte — für dessen Befund (Z-AU6-02, Z-AU6-10).
    @ObservationIgnored private var nachgeholteKopie: String?

    /// Ohne Planung zurückgestellt (E1517): Die Jahresdatei auf der Platte ist nicht gelesen. Das Modul ist dabei aus wie
    /// neben einer Klartext-Planung — ein Übergang des Schutzes übergeht es.
    private(set) var zurueckgestellt = false

    /// Ein Übergang hat das Modul aus „aus“ eingeschaltet, während schon eine Jahresdatei lag (E1517): Sie ist noch nicht
    /// gelesen. Bis `oeffnen` sie aufnimmt — gleich nach dem Einsetzen, sonst beim nächsten Start —, schreibt der Dienst
    /// die Jahresdatei nicht, nimmt keinen Stand an und geht in keinen weiteren Übergang, auch nicht in den Wechsel des
    /// Schuljahrs (R102-W1-01, R102-W1-09). Ein Lesen kann dabei das Archiv wie sonst bereinigen, mit Kopie. Für die
    /// Oberfläche ist er so lange zu (`sperrhinweis`). Bis 2.9.5 begann das Blatt dann leer, und das nächste Schreiben
    /// ging über die Datei (M102-02).
    private(set) var aufnahmeOffen = false

    /// Ein Übergang hat das Modul aus „aus“ eingeschaltet, ohne Jahresdatei, aber neben einem Archiv (F103-03, RS-D5):
    /// Sein Kopf ist noch nicht geprüft — `oeffnen` läuft ohne Jahresdatei nicht. Die Nacharbeit des Übergangs nimmt
    /// den Merker und prüft den Kopf. Bis 2.9.7 blieb ein fremdes oder beschädigtes Archiv bis zum nächsten Start unter
    /// seinem Namen.
    private var archivkopfOffen = false

    /// Einmal, für die Nacharbeit des Übergangs.
    func archivkopfOffenNehmen() -> Bool {
        defer { archivkopfOffen = false }
        return archivkopfOffen
    }

    /// Die Prüfmarke zu F-02: wie oft Lesen, Zurücklesen und Bauen von Jahresdatei und Archiv auf dem Hauptstrang
    /// liefen — für die Prüfungen, ohne Uhr. Je Dienst eine, damit parallele Prüfungen einander nicht mitzählen.
    @ObservationIgnored let hauptstrang = Hauptstrangzaehler()

    /// Wie oft Lesen und Setzen das Archiv auf dem Hauptstrang zu entschlüsseln versuchten — für die Prüfungen (B94).
    /// Seit F-02 aus der Prüfmarke: Lesen und Zurücklesen des Archivs, an denselben Stellen gezählt wie bisher.
    var archivEntschluesselungen: Int {
        hauptstrang.zahl(.archiv, .lesen) + hauptstrang.zahl(.archiv, .zuruecklesen)
    }

    @ObservationIgnored private let ablage: Ablage
    @ObservationIgnored private let vorschau: Bool
    @ObservationIgnored private var tresor: Tresor?

    /// Die Meldungssenke des Speichers — ein Schreibfehler, einmal je Störung.
    @ObservationIgnored var melden: @MainActor (String, Meldung.Art) -> Void = { _, _ in }
    /// Vor jedem Schreiben gefragt, wie beim Sitzplandienst (E54).
    @ObservationIgnored var schreibsperre: (@MainActor () -> String?)?

    static let hoechstgroesse = Lernendendatei.hoechstgroesse
    static let archivgroesse = Archivdatei.hoechstgroesse

    // ── Technische Grenzen mit Warnung (E978, BB4): ab 90 % gesagt, beim Erreichen mit Grund abgelehnt ──

    /// Ab hier warnen die Lernendendaten, einmal je Sitzung — und das Archiv nach dem Jahreswechsel. Veränderlich
    /// nur für die Prüfungen am Weg (eine Datei von 14 MB oder ein Archiv von 115 MB wäre im Prüfstand zu schwer).
    @ObservationIgnored var warnschwelle = Lernendendienst.hoechstgroesse / 10 * 9
    @ObservationIgnored var archivwarnschwelle = Lernendendienst.archivgroesse / 10 * 9
    /// Bis hier schreiben Jahresdatei und Archiv — die Lesegrenzen; veränderlich ebenso nur für die Prüfungen am Weg der
    /// Ablehnung (Z-BB4-03). Gelesen wird immer mit der festen Grenze.
    @ObservationIgnored var schreibgrenze = Lernendendienst.hoechstgroesse
    @ObservationIgnored var archivschreibgrenze = Lernendendienst.archivgroesse
    /// Die Größe der zuletzt geschriebenen Jahresdatei — und ob ihre Warnung in dieser Sitzung schon kam.
    @ObservationIgnored private var geschrieben = 0
    @ObservationIgnored private var groesseGewarnt = false

    /// „Die Lernendendaten dieses Schuljahrs sind 14,6 MB groß. Ab 16 MB lassen sie sich nicht mehr sichern.“
    static func groessenwarnung(_ bytes: Int, ab schwelle: Int = hoechstgroesse / 10 * 9) -> String? {
        guard bytes >= schwelle else { return nil }
        return "Die Lernendendaten dieses Schuljahrs sind \(Lernendenbestand.megabyte(bytes, stellen: 1)) MB groß. Ab "
            + "\(hoechstgroesse / 1_048_576) MB lassen sie sich nicht mehr sichern."
    }

    /// Der Grund, wenn die Jahresdatei die Grenze überschritte — in der Meldung „ließen sich nicht sichern (…)“.
    static func groessengrund(_ bytes: Int) -> String {
        "die Lernendendaten wären mit \(Lernendenbestand.megabyte(bytes, stellen: 1, aufrunden: true)) MB größer als die "
            + "Grenze von "
            + "\(hoechstgroesse / 1_048_576) MB"
    }

    /// „Das Archiv ist jetzt 117 MB groß. Ab 128 MB nimmt es kein weiteres Schuljahr auf. Ältere Schuljahre lassen
    /// sich im Archiv löschen.“ (E2095) — in ganzen MB wie die Warnung der Archiv-Ansicht ab 64 MB (E798).
    static func archivwarnung(_ bytes: Int, ab schwelle: Int = archivgroesse / 10 * 9) -> String? {
        guard bytes >= schwelle else { return nil }
        return "Das Archiv ist jetzt \(bytes / 1_048_576) MB groß. Ab \(archivgroesse / 1_048_576) MB nimmt es "
            + "kein weiteres Schuljahr auf. Ältere Schuljahre lassen sich im Archiv löschen."
    }

    /// Der Grund, wenn das Archiv die Grenze überschritte — Jahreswechsel, Löschung, Übergang.
    static func archivgrund(_ bytes: Int) -> String {
        "das Archiv wäre mit \((bytes + 1_048_575) / 1_048_576) MB größer als die Grenze von \(archivgroesse / 1_048_576) MB. "
            + "Ältere Schuljahre lassen sich im Archiv löschen."
    }

    init(ablage: Ablage, vorschau: Bool = false) {
        self.ablage = ablage
        self.vorschau = vorschau
    }

    var schreibbar: Bool { quelle == .behaelter }

    var sperrgrund: String? {
        if case .gesperrt(let grund) = quelle { grund } else { nil }
    }

    /// Warum gerade nichts zu haben ist — für die Oberfläche. Auch bei offenem Behälter, solange die Jahresdatei auf der
    /// Platte ungelesen ist (`aufnahmeOffen`).
    var sperrhinweis: String? {
        switch quelle {
        case .behaelter: aufnahmeOffen ? Lernendendienst.aufnahmeOffenHinweis : nil
        case .aus: "Die Lernendenverwaltung ist nur mit eingeschalteter Verschlüsselung verfügbar."
        case .zu: "Die Lernendenverwaltung ist noch versiegelt. Bitte zuerst die Planung entsperren."
        case .gesperrt(let grund):
            // Aus einer neueren Fassung ohne Satz zum Start — ein Neustart hilft dort nicht (RB6-4, E1699, H6, E1732).
            // Sonst als eigener Satz (R14, E1728) die Wege eines späteren Starts wie im Abweisen (E1822, E1823, E1825).
            "Die Lernendenverwaltung ist gerade nicht verfügbar\(grund.alsGrund)."
                + (sperreAusNeuererFassung ? ""
                   : " Die App kann die Lernendendaten erst bei einem späteren Start lesen oder beiseitelegen.")
        }
    }

    /// Trägt die Jahresdatei etwas, das beim Aufheben verloren ginge (E250)?
    var traegtInhalt: Bool {
        guard let b = bestand else { return false }
        return !(b.lernende.isEmpty && b.lerngruppen.isEmpty && b.anliegen.isEmpty && b.rueckmeldungen.isEmpty
                 && b.erfassung.isEmpty && b.beurteilung.isEmpty)
    }

    // ── Lesen ─────────────────────────────────────────────────────────────

    enum Ladebefund: Equatable, Sendable {
        /// Keine Datei — nichts angelegt.
        case keine
        /// So viele Personen trägt die Jahresdatei.
        case geladen(Int)
        /// Gelesen, aber mit Verlust oder ersetzten Kennungen bereinigt; das
        /// Original liegt als `kopie` daneben — `nil`, wenn die Kopie misslang.
        case bereinigt(Int, Lernendendatei.Bilanz, kopie: String?)
        /// Aus einer älteren Fassung gelesen und in die jetzige umgeschrieben (E970); das Original liegt als
        /// `kopie` daneben — `nil`, solange die Kopie aussteht: Dann wird nichts darüber geschrieben (E46).
        case umgeschrieben(Int, kopie: String?)
        /// Beschädigt oder fremd versiegelt: beiseitegelegt unter `rettung`.
        case beiseitegelegt(String, rettung: String)
        /// Klartext unter dem Namen: beiseitegelegt, nie übernommen.
        case klartextBeiseitegelegt(rettung: String)
        /// Die Datei liegt und bleibt unangetastet.
        case gesperrt(String)
    }

    private struct Deutung {
        var bestand: Lernendenbestand
        var bilanz: Lernendendatei.Bilanz
        var huelleVeraltet: Bool
    }

    /// Ein Behälter dieser Art unter diesem Schlüssel — sonst ein Fehler mit Grund.
    /// Ohne Zustand, damit das Archiv auch abseits des Hauptstrangs so geöffnet wird.
    nonisolated private static func geoeffnet(_ roh: Data, inhalt: Tresor.Inhalt,
                                              tresor: Tresor) throws -> (Data, Behaelterkopf) {
        let kopf = try Tresor.kopfLesen(roh)
        guard kopf.inhalt == inhalt.rawValue else {
            throw Tresorfehler(art: .beschaedigt, text: "Behälter mit dem Inhalt „\(kopf.inhalt)“")
        }
        guard tresor.passt(zu: kopf) else {
            throw Tresorfehler(art: .falscherSchluessel, text: "mit einem anderen Schlüssel versiegelt")
        }
        return (try tresor.oeffnen(kopf: kopf), kopf)
    }

    /// Der eine Weg von der Platte zur Jahresdatei — beim Laden und beim Zurücklesen derselbe.
    private func gedeutet(_ roh: Data, tresor: Tresor) throws -> Deutung {
        let (klartext, kopf) = try Lernendendienst.geoeffnet(roh, inhalt: .lernende, tresor: tresor)
        let (bestand, bilanz) = try Lernendendatei.lesenMitBilanz(klartext)
        return Deutung(bestand: bestand, bilanz: bilanz, huelleVeraltet: !tresor.huelleGleich(kopf, ziel: .ablage))
    }

    /// Beim Start neben einer Klartext-Planung (oder ohne Planung): Das Modul
    /// ist aus. Klartext unter dem Namen wird beiseitegelegt; ein Behälter
    /// bleibt unangetastet — ohne Schlüssel ist nichts mit ihm zu tun.
    func laden(stempel: String) -> Ladebefund {
        tresor = nil
        bestand = nil
        ungesichert = nil
        ausstehendeKopie = nil
        zurueckgestellt = false
        aufnahmeOffen = false
        quelle = .aus
        guard !vorschau else { return .keine }
        switch ablage.dateiLesen(ablage.lernende, hoechstens: Lernendendienst.hoechstgroesse) {
        case .keine:
            return .keine
        case .daten(let roh):
            switch Tresor.deuten(roh) {
            case .klartext:
                return klartextBeiseitelegen(stempel: stempel)
            case .undeutbar:
                return beiseitelegen(grund: "die Datei lässt sich nicht deuten", fremd: false, stempel: stempel)
            case .behaelter:
                return .gesperrt("die Lernendendatei ist versiegelt, die Planung daneben aber nicht")
            }
        case .zuGross, .unlesbar:
            return .gesperrt("die Lernendendatei lässt sich nicht lesen")
        }
    }

    /// Nach dem Entsperren: die Jahresdatei unter dem Datenschlüssel öffnen.
    func oeffnen(mit tresor: Tresor, stempel: String) -> Ladebefund {
        self.tresor = tresor
        bestand = nil
        ungesichert = nil
        ausstehendeKopie = nil
        nachgeholteKopie = nil
        zurueckgestellt = false
        aufnahmeOffen = false
        quelle = .behaelter
        guard !vorschau else { return .keine }
        let roh: Data
        switch ablage.dateiLesen(ablage.lernende, hoechstens: Lernendendienst.hoechstgroesse) {
        case .keine:
            return .keine
        case .unlesbar(let fehler):
            return sperren(fehler.localizedDescription)
        case .zuGross(let groesse):
            return beiseitelegen(grund: "mit \(groesse / 1024 / 1024) MB ungewöhnlich groß", fremd: false, stempel: stempel)
        case .daten(let daten):
            roh = daten
        }
        switch Tresor.deuten(roh) {
        case .klartext: return klartextBeiseitelegen(stempel: stempel)
        case .undeutbar: return beiseitelegen(grund: "die Datei lässt sich nicht deuten", fremd: false, stempel: stempel)
        case .behaelter: break
        }
        do {
            hauptstrang.zaehlen(.jahresdatei, .lesen)
            let deutung = try gedeutet(roh, tresor: tresor)
            // Erst das Original bewahren (E46) — beim Verlust und bei ersetzten Kennungen, ebenso aus einer älteren
            // Fassung, bevor sie umgeschrieben wird (E970).
            let bewahren = deutung.bilanz.verlust || deutung.bilanz.festzuschreiben
            let umschreiben = !bewahren && deutung.bilanz.umzuschreiben
            var kopie: String?
            if bewahren || umschreiben {
                let name = (bewahren ? "lernende-bereinigt-" : "lernende-fassung1-") + "\(stempel).json"
                kopie = ablage.dateiKopieren(ablage.lernende, als: name)
                if kopie == nil { ausstehendeKopie = name }
            }
            bestand = deutung.bestand
            // Eine ältere Hülle: still neu schreiben. Ersetzte Kennungen einmal schreiben — sonst
            // gäbe jedes Lesen neue, und die Bindungen an sie lösten sich beim nächsten Start (B93, E419).
            // Ebenso den Verlust — sonst läse jeder Start erneut mit Verlust und legte eine neue Kopie an (B100).
            // Ist das Original danach noch nicht bewahrt, sagt das der Befund — keine zweite Warnung (Z-AU6-01).
            if deutung.huelleVeraltet || bewahren || umschreiben { ablegen(stillOhneKopie: true) }
            let anzahl = deutung.bestand.lernende.count
            // Auch die Kopie aus dem zweiten Versuch beim Schreiben — nur eine, die liegt (Z-AU6-02, Z-AU6-10).
            if bewahren { return .bereinigt(anzahl, deutung.bilanz, kopie: kopie ?? nachgeholteKopie) }
            return umschreiben ? .umgeschrieben(anzahl, kopie: kopie ?? nachgeholteKopie) : .geladen(anzahl)
        } catch let fehler as Tresorfehler where fehler.art == .neuereFassung {
            return sperren(fehler.text, neuereFassung: true)
        } catch let fehler as Lernendendatei.Fehler where fehler.art == .neuereFassung {
            return sperren(fehler.text, neuereFassung: true)
        } catch {
            return beiseitelegen(grund: error.localizedDescription,
                                 fremd: (error as? Tresorfehler)?.art == .falscherSchluessel, stempel: stempel)
        }
    }

    private func klartextBeiseitelegen(stempel: String) -> Ladebefund {
        let name = "lernende-unerwartet-\(stempel).json"
        // Gemeldet wird der Name, unter dem die Datei liegt: Bei belegtem Namen trägt er einen Zähler (RR-BP2-01, E1909).
        guard let rettung = ablage.dateiBeiseitelegen(ablage.lernende, als: name) else {
            return sperren("Klartext liegt unter dem Namen der Lernendendatei, und er ließ sich nicht beiseitelegen")
        }
        return .klartextBeiseitegelegt(rettung: rettung)
    }

    private func beiseitelegen(grund: String, fremd: Bool, stempel: String) -> Ladebefund {
        let name = "lernende-\(fremd ? "fremd" : "beschaedigt")-\(stempel).json"
        guard let rettung = ablage.dateiBeiseitelegen(ablage.lernende, als: name) else {
            return sperren(grund.mitZusatz("Die Rettungskopie ließ sich nicht anlegen.",
                                           sonst: "die Rettungskopie ließ sich nicht anlegen"))
        }
        bestand = nil
        return .beiseitegelegt(grund, rettung: rettung)
    }

    /// Jeder Sperrgrund geht hier durch und steht danach ohne Steuer- und Richtungszeichen da, wie jede Meldung und
    /// Rückfrage (E1852): Er kann Text aus der Datei tragen, etwa den Inhalt eines fremden Behälterkopfs, und die Oberfläche
    /// zeigt ihn als Sperrgrund oder Sperrhinweis (F104-08 (2)). Zeilenumbrüche bleiben.
    private func sperren(_ roh: String, neuereFassung: Bool = false) -> Ladebefund {
        let grund = Planungsdatei.ohneSteuerzeichen(roh)
        bestand = nil
        sperreAusNeuererFassung = neuereFassung
        quelle = .gesperrt(grund)
        return .gesperrt(grund)
    }

    /// Die Ablage liegt versiegelt, der Schlüssel ist noch zu.
    func schliessen() {
        quelle = .zu
        tresor = nil
        bestand = nil
        ungesichert = nil
        ausstehendeKopie = nil
        zurueckgestellt = false
        aufnahmeOffen = false
    }

    /// Ohne Planung (E1517): nichts lesen, nichts umbenennen. Das Modul ist aus wie neben einer Klartext-Planung — ein
    /// Übergang des Schutzes übergeht es; eine Jahresdatei auf der Platte öffnet `oeffnen` nach seinem Einsetzen.
    func zurueckstellen() {
        quelle = .aus
        tresor = nil
        bestand = nil
        ungesichert = nil
        ausstehendeKopie = nil
        nachgeholteKopie = nil
        aufnahmeOffen = false
        zurueckgestellt = true
    }

    // ── Schreiben ─────────────────────────────────────────────────────────

    /// Erst das Original bewahren (E46).
    private func originalBewahren() throws {
        guard let name = ausstehendeKopie else { return }
        // Liegt keine Datei mehr, ist nichts zu bewahren — eine Kopie gibt es dann nicht (Z-AU6-10).
        if !FileManager.default.fileExists(atPath: ablage.lernende.path) {
            ausstehendeKopie = nil
            return
        }
        if let kopie = ablage.dateiKopieren(ablage.lernende, als: name) {
            ausstehendeKopie = nil
            nachgeholteKopie = kopie
            return
        }
        throw Uebergangsfehler(text: "das Original ist noch nicht bewahrt — die Kopie „\(name)“ ließ sich nicht anlegen")
    }

    /// Die Jahresdatei als Behälter unter `tresor`, im Speicher gebaut und
    /// geprüft — derselbe Weg für das Schreiben und für die Generation.
    private func dateiBauen(_ bestand: Lernendenbestand, unter tresor: Tresor) throws -> Data {
        hauptstrang.zaehlen(.jahresdatei, .bauen)
        let klartext = try Lernendendatei.schreiben(bestand)
        // Erst die Größe, dann das Zurücklesen, wie beim Archiv (RB7-10): Der Behälter ist größer als sein Klartext,
        // so greift stets diese Grenze mit der Größe — nie die Lesegrenze des Zurücklesens, die nur die Grenze nennt.
        let daten = try tresor.versiegeln(klartext, inhalt: .lernende, ziel: .ablage)
        guard daten.count <= schreibgrenze else {
            throw Uebergangsfehler(text: Self.groessengrund(daten.count))
        }
        guard try Lernendendatei.lesen(klartext) == bestand else {
            throw Uebergangsfehler(text: "die Lernendendatei weicht beim Zurücklesen vom Geschriebenen ab")
        }
        return daten
    }

    /// Bauen, atomar ablegen, über denselben Weg wie das Lesen zurücklesen und vergleichen.
    private func schreiben() -> String? {
        guard !vorschau else { return nil }
        // Die Jahresdatei auf der Platte ist noch nicht gelesen (E1517): nichts geht über sie.
        guard !aufnahmeOffen else { return Lernendendienst.aufnahmeOffenGrund }
        guard let tresor, let bestand else { return "es gibt nichts zu schreiben" }
        if let grund = schreibsperre?() { return grund }
        // Was fremd versiegelt liegt, wird nicht überschrieben (E72).
        if let sperre = Ablage.formwaechter(ablage.lernende, tresor: tresor) { return sperre.grund }
        do { try originalBewahren() } catch { return error.localizedDescription }
        do {
            let daten = try dateiBauen(bestand, unter: tresor)
            try ablage.dateiSchreiben(daten, nach: ablage.lernende)
            geschrieben = daten.count
        } catch {
            return error.localizedDescription
        }
        guard case .daten(let roh) = ablage.dateiLesen(ablage.lernende, hoechstens: Lernendendienst.hoechstgroesse) else {
            return "die Datei ließ sich nicht zurücklesen"
        }
        hauptstrang.zaehlen(.jahresdatei, .zuruecklesen)
        guard (try? gedeutet(roh, tresor: tresor).bestand) == bestand else {
            return "auf der Platte liegt ein anderer Stand"
        }
        return nil
    }

    /// Schreiben und den Grund festhalten — gemeldet einmal je Störung. `stillOhneKopie`: Ist das
    /// Original danach noch nicht bewahrt, sagt das der Befund beim Öffnen (Z-AU6-01).
    private func ablegen(stillOhneKopie: Bool = false) {
        guard schreibbar, bestand != nil else { return }
        if let grund = schreiben() {
            if ungesichert == nil, !(stillOhneKopie && ausstehendeKopie != nil) {
                // RS-B11 (A15, E1873): kürzer, damit der Satz in den Fuß eines Blatts passt.
                melden("Die Lernendendaten ließen sich nicht sichern\(grund.alsGrund). Die App behält sie und versucht es "
                       + "beim nächsten Schreiben und beim Beenden erneut.", .warnung)
            }
            ungesichert = grund
        } else {
            ungesichert = nil
            if !groesseGewarnt, let warnung = Self.groessenwarnung(geschrieben, ab: warnschwelle) {
                groesseGewarnt = true
                melden(warnung, .warnung)
            }
        }
    }

    /// Die Jahresdatei setzen — der ganze Stand, wie ihn ein Blatt beim
    /// „Übernehmen“ reicht. Liefert den Grund, wenn die Platte ihn nicht trägt;
    /// er gilt dann für die Sitzung.
    @discardableResult
    func setzen(_ neu: Lernendenbestand) -> String? {
        // Solange die Jahresdatei auf der Platte ungelesen ist, nimmt die Sitzung keinen Stand an: Er käme nie auf die
        // Platte, und der nächste Start verwürfe ihn (R102-W1-09).
        guard schreibbar, !aufnahmeOffen else { return sperrhinweis }
        bestand = neu
        ablegen()
        return ungesichert
    }

    /// Ein Stand, den die Platte nicht trägt, noch einmal — beim Sichern und beim Beenden.
    func nachholen() {
        guard schreibbar, ungesichert != nil else { return }
        ablegen()
    }

    // ── Das Archiv: nur auf Abruf ─────────────────────────────────────────

    enum Archivbefund: Equatable, Sendable {
        case gelesen(Archivbestand, Archivdatei.Bilanz, kopie: String?)
        case nichtLesbar(String)
    }

    /// Das Archiv lesen. Ohne Datei ist es leer. Mit Verlust oder ersetzten
    /// Kennungen gelesen, wird das Original zuerst bewahrt
    /// (`archiv-bereinigt-<Stempel>.json`) und das Archiv danach einmal
    /// geschrieben; gelingt die Kopie nicht, gilt das Archiv als nicht lesbar. Aus
    /// einer älteren Fassung ebenso (`archiv-fassung1-<Stempel>.json`, E970) — ohne
    /// Kopie bleibt es dann lesbar und gibt kein Schreiben frei (Z-BB1-08). Ist
    /// das Schreiben gesperrt: weder Kopie noch Schreiben (E472).
    /// Gleichlaufend, auf dem Hauptstrang — seit F-02 für den Jahreswechsel (E953),
    /// vor dem Beenden, als Rückfall, wenn ein Lesen abseits nicht trägt, und für
    /// Prüfungen und Proben.
    func archivLesen(stempel: String) -> Archivbefund {
        guard schreibbar, let tresor else { return .nichtLesbar(sperrhinweis ?? "gesperrt") }
        guard !vorschau else { return .gelesen(.leer, .init(), kopie: nil) }
        let roh = Lernendendienst.archivEntziffern(ablage, tresor, zaehler: hauptstrang)
        return archivAbschliessen(roh, stempel: stempel, tresor: tresor)
    }

    /// Dasselbe abseits des Hauptstrangs — fürs Blatt, das ein Archiv von
    /// 64 MB lesen können muss, ohne zu stocken, und für die Frage vor dem
    /// Aufheben (F-02). Gilt der Schlüssel danach nicht mehr (geschlossen,
    /// gewechselt), ist das Ergebnis verworfen. Bewahrt und festgeschrieben wird
    /// nur, was noch so liegt, wie es gelesen wurde, und nur für einen Aufrufer,
    /// der noch wartet — nicht abgebrochen (Z-AV6-01): Sonst kopierte
    /// ein spätes Lesen eine inzwischen geschriebene Datei und schriebe einen
    /// älteren Stand darüber.
    func archivLesenAsynchron(stempel: String) async -> Archivbefund {
        await archivLesenAbseits(stempel: stempel).befund
    }

    /// Für ein Schreiben danach — eine Löschung (F-02): abseits gelesen; `nil`, wenn das Archiv beim Lesen nicht so
    /// liegen blieb, der Schlüssel wechselte oder fehlt (geschlossen, nicht schreibbar) oder das Lesen abgebrochen ist.
    /// Dann liest der Aufrufer selbst, gleichlaufend wie bisher: Ein Befund von vorher trüge sonst einen älteren Stand
    /// in das Schreiben (Z-AS2a-02).
    func archivLesenFuerSchreiben(stempel: String) async -> Archivbefund? {
        let (befund, unveraendert) = await archivLesenAbseits(stempel: stempel)
        return unveraendert ? befund : nil
    }

    /// Nur für die Prüfungen: läuft auf dem Hauptstrang, unmittelbar bevor abseits gelesen wird (E967) — dort hält eine
    /// Prüfung fest, was bis dahin geschrieben ist. In der App `nil`.
    @ObservationIgnored var vorDemAbseitsLesen: (@MainActor () -> Void)?

    /// Nur für die Prüfungen: läuft, wenn das Lesen abseits fertig ist, vor dem Abgleich mit der Platte — dort kann
    /// eine Prüfung das Archiv ändern, als hätte es derweil ein anderer geschrieben.
    @ObservationIgnored var nachDemAbseitsLesen: (@MainActor () -> Void)?

    /// Der eine Weg abseits des Hauptstrangs: entziffert wird in einer abgetrennten Aufgabe, abgeschlossen hier.
    /// `unveraendert`: Das Archiv lag nach dem Lesen noch so wie davor (Größe, Änderungszeit, Knoten), derselbe Schlüssel
    /// gilt, und niemand hat abgebrochen.
    private func archivLesenAbseits(stempel: String) async -> (befund: Archivbefund, unveraendert: Bool) {
        guard schreibbar, let tresor else { return (.nichtLesbar(sperrhinweis ?? "gesperrt"), false) }
        guard !vorschau else { return (.gelesen(.leer, .init(), kopie: nil), true) }
        vorDemAbseitsLesen?()
        let ablage = ablage
        let zaehler = hauptstrang
        let (roh, vorher) = await Task.detached(priority: .userInitiated) {
            let vorher = Lernendendienst.dateistand(ablage.archiv)
            return (Lernendendienst.archivEntziffern(ablage, tresor, zaehler: zaehler), vorher)
        }.value
        nachDemAbseitsLesen?()
        guard schreibbar, self.tresor === tresor else {
            return (.nichtLesbar(sperrhinweis ?? "der Schlüssel hat gewechselt"), false)
        }
        let jetzt = Lernendendienst.dateistand(ablage.archiv)
        let unveraendert = !Task.isCancelled && vorher == jetzt
        let darf = Lernendendienst.darfFestschreiben(abgebrochen: Task.isCancelled, vorher: vorher, jetzt: jetzt)
        return (archivAbschliessen(roh, stempel: stempel, tresor: tresor, festschreiben: darf), unveraendert)
    }

    @ObservationIgnored private var verzeichnisVorrat: (bestand: Lernendenbestand, verzeichnis: Lernendenverzeichnis)?

    /// Das Verzeichnis des jetzigen Stands — neu gebaut, wenn er sich geändert
    /// hat; für die Zeilen des Rasters, die je Neuzeichnen fragen.
    var verzeichnis: Lernendenverzeichnis? {
        guard let bestand else { return nil }
        if let vorrat = verzeichnisVorrat, vorrat.bestand == bestand { return vorrat.verzeichnis }
        let neu = Lernendenverzeichnis(bestand)
        verzeichnisVorrat = (bestand, neu)
        return neu
    }

    /// Die Größe des Archivs auf der Platte — `nil` ohne Datei.
    func archivGroesse() -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: ablage.archiv.path)[.size] as? NSNumber)?.intValue
    }

    /// Woran sich zeigt, ob eine Datei seit dem Lesen ersetzt wurde: Größe, Änderungszeit, Knoten.
    struct Dateistand: Equatable, Sendable {
        let groesse: Int
        let geaendert: Date
        let knoten: Int
    }

    nonisolated static func dateistand(_ url: URL) -> Dateistand? {
        guard let merkmale = try? FileManager.default.attributesOfItem(atPath: url.path),
              let groesse = (merkmale[.size] as? NSNumber)?.intValue,
              let geaendert = merkmale[.modificationDate] as? Date,
              let knoten = (merkmale[.systemFileNumber] as? NSNumber)?.intValue else { return nil }
        return Dateistand(groesse: groesse, geaendert: geaendert, knoten: knoten)
    }

    /// Darf ein Lesen abseits des Hauptstrangs bewahren und festschreiben? Rein, damit die Prüfungen es halten.
    nonisolated static func darfFestschreiben(abgebrochen: Bool, vorher: Dateistand?, jetzt: Dateistand?) -> Bool {
        !abgebrochen && vorher != nil && vorher == jetzt
    }

    /// Was das Lesen fand, bevor der Dienst es übernimmt.
    enum Archivroh: Sendable {
        case keins
        case gelesen(Archivbestand, Archivdatei.Bilanz)
        case nichtLesbar(String)
    }

    /// Lesen und entziffern — ohne Zustand, auf jedem Strang derselbe Weg. `zaehler`: die Prüfmarke; sie zählt nur
    /// auf dem Hauptstrang (B94, F-02).
    nonisolated static func archivEntziffern(_ ablage: Ablage, _ tresor: Tresor,
                                             zaehler: Hauptstrangzaehler) -> Archivroh {
        switch ablage.dateiLesen(ablage.archiv, hoechstens: Archivdatei.hoechstgroesse) {
        case .keine:
            return .keins
        case .unlesbar(let fehler):
            return .nichtLesbar(fehler.localizedDescription)
        case .zuGross(let groesse):
            return .nichtLesbar("mit \(groesse / 1024 / 1024) MB ungewöhnlich groß")
        case .daten(let roh):
            zaehler.zaehlen(.archiv, .lesen)
            do {
                let (archiv, bilanz) = try Archivdatei.lesenMitBilanz(try archivKlartext(roh, tresor: tresor))
                return .gelesen(archiv, bilanz)
            } catch {
                return .nichtLesbar(error.localizedDescription)
            }
        }
    }

    /// Mit Verlust oder ersetzten Kennungen gelesen: erst das Original bewahren
    /// (`archiv-bereinigt-<Stempel>.json`) — gelingt das nicht, gilt das Archiv als
    /// nicht lesbar —, dann das Archiv einmal schreiben (E46, E456 a). Ist das
    /// Schreiben gesperrt, weder Kopie noch Schreiben (E472). Aus einer älteren
    /// Fassung allein: bewahrt als `archiv-fassung1-<Stempel>.json`, dann in
    /// Fassung 2 geschrieben (E970); ohne Kopie bleibt es lesbar, mit Warnung, und
    /// `zuBewahren` sperrt jede Freigabe (Z-BB1-08).
    private func archivAbschliessen(_ roh: Archivroh, stempel: String, tresor: Tresor,
                                    festschreiben: Bool = true) -> Archivbefund {
        switch roh {
        case .keins:
            return .gelesen(.leer, .init(), kopie: nil)
        case .nichtLesbar(let grund):
            return .nichtLesbar(grund)
        case .gelesen(let archiv, let bilanz):
            guard festschreiben, bilanz.zuBewahren else { return .gelesen(archiv, bilanz, kopie: nil) }
            // Nur, wenn geschrieben werden kann — sonst entstünde bei jedem Lesen eine weitere Kopie samt Warnung
            // (E472, wie die Planung, Z-AV7-02). Der bereinigte Stand gilt dann nur für diesen Aufruf; auf der Platte
            // bleibt das Archiv, wie es liegt, und `archivSetzen` nimmt diesen Befund nicht als Freigabe (Z-AV10-01).
            guard schreibsperre?() == nil, Ablage.formwaechter(ablage.archiv, tresor: tresor) == nil else {
                return .gelesen(archiv, bilanz, kopie: nil)
            }
            // Aus einer älteren Fassung allein: umgeschrieben, nicht bereinigt (E970).
            let bereinigt = bilanz.verlust || bilanz.festzuschreiben
            let name = (bereinigt ? "archiv-bereinigt-" : "archiv-fassung1-") + "\(stempel).json"
            guard let kopie = ablage.dateiKopieren(ablage.archiv, als: name) else {
                // Aus einer älteren Fassung ohne Verlust bleibt das Archiv zu sehen; jede Freigabe zum Schreiben
                // sperrt `zuBewahren`, bis die Kopie gelingt (Z-BB1-08).
                guard bereinigt else {
                    melden("Das Archiv liegt in einer älteren Fassung vor, und das Original ließ sich nicht bewahren. Bis "
                           + "das gelingt, überschreibt die App das Archiv nicht.", .warnung)
                    return .gelesen(archiv, bilanz, kopie: nil)
                }
                let anlass = bilanz.verlust ? "Verlust" : "ersetzten Kennungen"
                return .nichtLesbar("Das Archiv wurde mit \(anlass) gelesen, und das Original ließ sich nicht "
                                    + "bewahren.")
            }
            // Dann einmal schreiben — sonst läse jedes Lesen erneut mit Verlust, gäbe ersetzten Kennungen
            // neue, und eine Löschung nach Kennung ginge beim ersten Versuch ins Leere (B101). Misslingt es,
            // bleibt die Datei, wie sie lag, und die Warnung nennt den Grund (E472).
            let grund = archivAblegen(archiv, unter: tresor)
            // Einmal gemeldet, wo die Kopie entsteht — auf jedem Weg, nicht nur im Blatt (Z-AV6-03).
            if let grund {
                melden(Self.archivUmschreibenGescheitert(grund: grund, bereinigt: bereinigt, kopie: kopie), .warnung)
            } else {
                melden((bereinigt ? "Das Archiv wurde beim Lesen bereinigt" : "Das Archiv liegt jetzt in der neuen Fassung von 2.5.0")
                       + " — das Original liegt als „\(kopie)“ neben der Planung.", bereinigt ? .warnung : .hinweis)
            }
            return .gelesen(archiv, bilanz, kopie: kopie)
        }
    }

    /// Beim Entsperren nur der Kopf des Archivs (B71): Was nicht als Archiv
    /// unter diesem Schlüssel liegt — fremd versiegelt, anderer Inhalt,
    /// Klartext, undeutbar —, wird beiseitegelegt und nie übernommen; sonst
    /// hielte es jeden Übergang des Schutzes auf. Ein Archiv aus einer neueren
    /// Fassung bleibt liegen. Gelesen wird das Archiv erst auf Abruf. Liefert
    /// den Namen der Rettungskopie.
    func archivkopfPruefen(stempel: String) -> String? {
        guard schreibbar, let tresor, !vorschau,
              case .daten(let roh) = ablage.dateiLesen(ablage.archiv, hoechstens: Lernendendienst.archivgroesse) else {
            return nil
        }
        let name: String
        switch Tresor.deuten(roh) {
        case .klartext:
            name = "archiv-unerwartet-\(stempel).json"
        case .undeutbar:
            name = "archiv-beschaedigt-\(stempel).json"
        case .behaelter:
            do {
                let kopf = try Tresor.kopfLesen(roh)
                guard tresor.passt(zu: kopf) else {
                    name = "archiv-fremd-\(stempel).json"
                    break
                }
                guard kopf.inhalt != Tresor.Inhalt.archiv.rawValue else { return nil }
                name = "archiv-beschaedigt-\(stempel).json"
            } catch let fehler as Tresorfehler where fehler.art == .neuereFassung {
                return nil
            } catch {
                name = "archiv-beschaedigt-\(stempel).json"
            }
        }
        return ablage.dateiBeiseitelegen(ablage.archiv, als: name)
    }

    nonisolated private static func archivKlartext(_ roh: Data, tresor: Tresor) throws -> Data {
        guard Tresor.istBehaelter(roh) else {
            throw Tresorfehler(art: .beschaedigt, text: "kein Behälter")
        }
        return try geoeffnet(roh, inhalt: .archiv, tresor: tresor).0
    }

    private func archivBauen(_ archiv: Archivbestand, unter tresor: Tresor) throws -> Data {
        hauptstrang.zaehlen(.archiv, .bauen)
        let klartext = try Archivdatei.schreiben(archiv)
        // Erst die Größe, dann das Zurücklesen (RB7-10): Der Behälter ist größer als sein Klartext, so greift stets
        // diese Grenze mit Grund und Ausweg — nie die Lesegrenze des Zurücklesens, die nur die Grenze nennt.
        let daten = try tresor.versiegeln(klartext, inhalt: .archiv, ziel: .ablage)
        guard daten.count <= archivschreibgrenze else {
            throw Uebergangsfehler(text: Self.archivgrund(daten.count))
        }
        guard try Archivdatei.schreiben(try Archivdatei.lesen(klartext)) == klartext else {
            throw Uebergangsfehler(text: "das Archiv weicht beim Zurücklesen vom Geschriebenen ab")
        }
        return daten
    }

    /// Das Archiv setzen — für die Löschungen (E276). Ein Archiv, das sich
    /// nicht lesen lässt, wird nicht überschrieben. `gelesen`: was die Löschung
    /// eben las — dann wird es nicht noch einmal entschlüsselt (B94, E454). Ohne ihn
    /// liest es selbst, gleichlaufend; kein Weg der App kommt ohne ihn hierher (B94),
    /// nur Prüfungen und Proben.
    /// Liefert den Grund, wenn nicht geschrieben wurde.
    @discardableResult
    func archivSetzen(_ archiv: Archivbestand, stempel: String, gelesen: Archivbefund? = nil) -> String? {
        guard schreibbar, let tresor else { return sperrhinweis }
        guard !vorschau else { return nil }
        if let grund = schreibsperre?() { return grund }
        if let sperre = Ablage.formwaechter(ablage.archiv, tresor: tresor) { return sperre.grund }
        if FileManager.default.fileExists(atPath: ablage.archiv.path) {
            switch gelesen ?? archivLesen(stempel: stempel) {
            case .nichtLesbar(let grund):
                return "das Archiv lässt sich nicht lesen\(grund.alsGrund)"
            case .gelesen(_, let bilanz, nil) where bilanz.zuBewahren:
                // Bereinigt oder aus einer älteren Fassung gelesen, das Original aber nicht bewahrt (E472, E970): keine
                // Freigabe — die Sperre antwortet nicht zweimal gleich, ihr Nachholen kann einen Übergang
                // vollenden (Z-AV10-01, E456).
                return "das Original des Archivs ist noch nicht bewahrt"
            case .gelesen:
                break
            }
        }
        return archivAblegen(archiv, unter: tresor)
    }

    /// Der Grund, wenn nach dem Schreiben des Archivs etwas anderes auf der Platte liegt.
    nonisolated static let archivAndererStand = "Nach dem Schreiben liegt ein anderer Stand des Archivs auf der Platte."

    /// Die Warnung, wenn das Archiv beim Lesen umgeschrieben oder bereinigt wurde und sich danach nicht schreiben ließ
    /// (RS-B11, A15, E1873): kurz, damit sie in den Fuß eines Blatts passt. Der Satz „Beim nächsten Lesen versucht die
    /// App es erneut.“ fiel dafür; die App versucht es weiter. Der Grund „anderer Stand“ lautet hier kurz wie bei
    /// Sitzplänen und Lesezeichen — anderswo bleibt er, wie `archivAblegen` ihn nennt.
    nonisolated static func archivUmschreibenGescheitert(grund: String, bereinigt: Bool, kopie: String) -> String {
        let andererStand = grund == archivAndererStand
        let vorgang = bereinigt ? "Das bereinigte Archiv ließ sich nicht schreiben"
            : andererStand ? "Das Archiv ließ sich nicht umschreiben"
            : "Das Archiv ließ sich nicht in die neue Fassung umschreiben"
        return vorgang + (andererStand ? "auf der Platte liegt ein anderer Stand" : grund).alsGrund
            + ". Das Original liegt als „\(kopie)“ daneben."
    }

    /// Bauen, atomar ablegen und über den Weg des Lesens zurückprüfen — beim Setzen und beim
    /// einmaligen Schreiben nach dem Lesen (B101). Liefert den Grund, wenn es misslang.
    private func archivAblegen(_ archiv: Archivbestand, unter tresor: Tresor) -> String? {
        do {
            try ablage.dateiSchreiben(try archivBauen(archiv, unter: tresor), nach: ablage.archiv)
            guard case .daten(let roh) = ablage.dateiLesen(ablage.archiv, hoechstens: Lernendendienst.archivgroesse) else {
                return Self.archivAndererStand
            }
            hauptstrang.zaehlen(.archiv, .zuruecklesen)
            guard try Archivdatei.schreiben(try Archivdatei.lesen(try Lernendendienst.archivKlartext(roh, tresor: tresor)))
                    == (try Archivdatei.schreiben(archiv)) else {
                return Self.archivAndererStand
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    // ── Der Übergang des Schutzes (E47): Inhalt liefern, dann umschalten ──

    /// Die Jahresdatei unter `neu`, im Speicher gebaut und geprüft. `nil`: keine
    /// Jahresdatei — oder beim Aufheben eine, die nichts trägt; sie entfällt.
    /// **Entsiegelt wird nie** (E249, E250): Trägt sie etwas, wirft das
    /// Aufheben. Wirft auch, wenn das Modul zu oder gesperrt ist.
    func inhalt(unter neu: Tresor?) throws -> Data? {
        guard schreibbar else {
            throw Uebergangsfehler(text: quelle == .zu ? "die Lernendenverwaltung ist noch nicht entsperrt"
                                   : (sperrgrund ?? "die Lernendenverwaltung ist aus"))
        }
        // Ohne Bestand trüge der Übergang die ungelesene Datei zum Entfernen ein (E1517).
        guard !aufnahmeOffen else {
            throw Uebergangsfehler(text: Lernendendienst.aufnahmeOffenGrund + ". Bitte nach dem nächsten Sichern oder einem Neustart erneut versuchen.")
        }
        guard let bestand else { return nil }
        guard let neu else {
            if traegtInhalt {
                throw Uebergangsfehler(text: "die Lernendenverwaltung ist nicht leer. Bitte die Lernenden zuerst exportieren und löschen, dann die Verschlüsselung aufheben.")
            }
            return nil
        }
        if !vorschau { try originalBewahren() }
        return try dateiBauen(bestand, unter: neu)
    }

    /// Warum der Dienst gerade nicht schreibt und in keinen Übergang geht, solange `aufnahmeOffen` (E1517). Seit 2.9.8
    /// „noch nicht gelesen“ (R104-W3a-05, E2066), passend zum „noch nicht verfügbar“ des Sperrhinweises darunter: Die
    /// Nacharbeit aus A4 kann das Lesen in derselben Sitzung nachholen.
    static let aufnahmeOffenGrund = "die App hat die Jahresdatei in dieser Sitzung noch nicht gelesen"

    /// Der Sperrhinweis dazu (R102-W1-09); seit v103 mit eigenem Wortlaut (W6-17, E1593). Seit 2.9.8 (E1923) ohne „bis
    /// zum nächsten Start“: Die Nacharbeit aus A4 liest die Jahresdatei, sobald ein späteres Sichern das Einsetzen
    /// nachholt; entsprechend der Rat in den Abweisungen. So kurz, dass er im Fuß des Blatts „Klassen“ in zwei Zeilen
    /// ganz zu lesen ist (F64-01, E2110).
    static let aufnahmeOffenHinweis = "Die Lernendenverwaltung ist noch nicht verfügbar. Die App liest die Jahresdatei "
        + "nach dem Übergang der Verschlüsselung, spätestens beim nächsten Start."

    /// Das Archiv unter `neu` — geöffnet und geprüft, dann neu versiegelt. Ohne
    /// Archiv `nil`; beim Aufheben entfällt ein Archiv ohne Jahre, eines mit
    /// Jahren wird nie entsiegelt. Ein Archiv, das sich nicht lesen lässt, geht
    /// in keine Generation.
    func archivInhalt(unter neu: Tresor?) throws -> Data? {
        guard schreibbar, let tresor else {
            throw Uebergangsfehler(text: sperrhinweis ?? "die Lernendenverwaltung ist nicht offen")
        }
        guard !vorschau else { return nil }
        let roh: Data
        switch ablage.dateiLesen(ablage.archiv, hoechstens: Lernendendienst.archivgroesse) {
        case .keine:
            return nil
        case .unlesbar(let fehler):
            throw Uebergangsfehler(text: "das Archiv ist nicht lesbar\(fehler.localizedDescription.alsGrund)")
        case .zuGross(let groesse):
            throw Uebergangsfehler(text: "das Archiv ist mit \(groesse / 1024 / 1024) MB ungewöhnlich groß")
        case .daten(let daten):
            roh = daten
        }
        hauptstrang.zaehlen(.archiv, .uebergang)
        let klartext: Data
        let archiv: Archivbestand
        do {
            klartext = try Lernendendienst.archivKlartext(roh, tresor: tresor)
            archiv = try Archivdatei.lesen(klartext)
        } catch {
            // Mit Rahmen wie das Lesen oben — die Gründe des Archivs sind kurz (H5, E1731).
            throw Uebergangsfehler(text: "das Archiv ist nicht lesbar\(error.localizedDescription.alsGrund)")
        }
        guard let neu else {
            if archiv.jahre.isEmpty { return nil }
            throw Uebergangsfehler(text: "das Archiv der Lernendenverwaltung ist nicht leer. Bitte das Archiv zuerst exportieren und löschen, dann die Verschlüsselung aufheben.")
        }
        let daten = try neu.versiegeln(klartext, inhalt: .archiv, ziel: .ablage)
        guard daten.count <= archivschreibgrenze else {
            throw Uebergangsfehler(text: Self.archivgrund(daten.count))
        }
        return daten
    }

    // ── Der Schuljahreswechsel (AP5): dieselben Bausteine, derselbe Schlüssel ──

    /// Eine Jahresdatei als Behälter unter dem Schlüssel der Sitzung — für die
    /// Generation des Wechsels. Ein ausstehendes Original wird zuerst bewahrt.
    func jahresdatei(_ neu: Lernendenbestand) throws -> Data {
        guard schreibbar, let tresor else {
            throw Uebergangsfehler(text: sperrhinweis ?? "die Lernendenverwaltung ist nicht offen")
        }
        // Wie in `inhalt(unter:)`: Über die ungelesene Jahresdatei geht kein Wechsel des Schuljahrs (R102-W1-01).
        guard !aufnahmeOffen else {
            throw Uebergangsfehler(text: Lernendendienst.aufnahmeOffenGrund + ". Bitte nach dem nächsten Sichern oder einem Neustart erneut versuchen.")
        }
        if !vorschau { try originalBewahren() }
        return try dateiBauen(neu, unter: tresor)
    }

    /// Ein Archiv als Behälter unter dem Schlüssel der Sitzung — für die Generation des Wechsels.
    func archivdatei(_ archiv: Archivbestand) throws -> Data {
        guard schreibbar, let tresor else {
            throw Uebergangsfehler(text: sperrhinweis ?? "die Lernendenverwaltung ist nicht offen")
        }
        // Das Archiv des Wechsels trüge das alte Jahr ohne die ungelesene Jahresdatei (R102-W1-01).
        guard !aufnahmeOffen else {
            throw Uebergangsfehler(text: Lernendendienst.aufnahmeOffenGrund + ". Bitte nach dem nächsten Sichern oder einem Neustart erneut versuchen.")
        }
        return try archivBauen(archiv, unter: tresor)
    }

    /// Nach dem Einsetzen des Wechsels: Die Platte trägt die neue Jahresdatei —
    /// die Sitzung folgt, nichts wird geschrieben.
    func nachJahreswechsel(_ neu: Lernendenbestand, groesse: Int = 0) {
        guard schreibbar else { return }
        bestand = neu
        ungesichert = nil
        ausstehendeKopie = nil
        // Ein neues Schuljahr: Seine Jahresdatei warnt neu, wenn sie schon groß beginnt (Z-BB4-05).
        geschrieben = groesse
        groesseGewarnt = false
        if let warnung = Self.groessenwarnung(groesse, ab: warnschwelle) {
            groesseGewarnt = true
            melden(warnung, .warnung)
        }
    }

    /// Nach dem Einsetzen der Generation: Die Platte trägt beide Dateien unter
    /// `neu` — oder, nach dem Aufheben, keine mehr; dann ist das Modul aus.
    /// Nach dem Einschalten wird es offen, noch ohne Datei. Nichts wird
    /// geschrieben. Zu oder gesperrt bleibt, was es war.
    func umschalten(auf neu: Tresor?) {
        guard schreibbar || (quelle == .aus && neu != nil) else { return }
        ungesichert = nil
        if let neu {
            let ausAus = quelle == .aus
            tresor = neu
            quelle = .behaelter
            zurueckgestellt = false
            // Aus „aus“ (E1517): Liegt schon eine Jahresdatei, ist sie noch nicht gelesen — `oeffnen` nimmt sie nach dem
            // Einsetzen auf. Der Übergang hat sie nicht in seiner Generation; sie liegt, wie sie lag.
            if ausAus, !vorschau { aufnahmeOffen = FileManager.default.fileExists(atPath: ablage.lernende.path) }
            // Ohne Jahresdatei nimmt nach dem Einsetzen niemand das Archiv am Kopf (F103-03, RS-D5): vormerken.
            archivkopfOffen = ausAus && !vorschau && !aufnahmeOffen
                && FileManager.default.fileExists(atPath: ablage.archiv.path)
        } else {
            tresor = nil
            bestand = nil
            ausstehendeKopie = nil
            zurueckgestellt = false
            aufnahmeOffen = false
            archivkopfOffen = false
            quelle = .aus
        }
    }
}

/// Die Prüfmarke zu F-02 (v89) — ohne Uhr: Sie zählt, wie oft die Arbeit an Jahresdatei und Archiv auf dem
/// Hauptstrang läuft (`Thread.isMainThread`). Gezählt wird in der Arbeit selbst, nicht bei ihrem Aufrufer: Was abseits
/// des Hauptstrangs läuft, zählt nicht. Die Prüfungen vergleichen die Zahl vor und nach einem Handgriff — an den
/// Stellen des engen Umfangs (E949 c) vor F-02 über null, danach null; an den Grenzen (Schreiben, Setzen, Entsperren,
/// Jahreswechsel, Übergang, Beenden) mit Absicht über null. Wartete der Hauptstrang gleichlaufend auf Arbeit abseits
/// (Semaphor, `sync`), sähe die Marke das nicht — das zeigt nur die Messung (M1). Wie `Sicherungsfolge` eine Sperre und
/// kein Akteur: gerufen wird auch aus abgetrennten Aufgaben.
final class Hauptstrangzaehler: @unchecked Sendable {
    enum Datei: Sendable { case jahresdatei, archiv }

    enum Schritt: Sendable {
        /// Lesen und Entziffern — beim Öffnen und auf Abruf.
        case lesen
        /// Entziffern zur Prüfung nach dem Schreiben.
        case zuruecklesen
        /// Serialisieren, gegenlesen und versiegeln.
        case bauen
        /// Im Übergang des Schutzes — er bleibt gleichlaufend (E959).
        case uebergang
    }

    private struct Arbeit: Hashable {
        let datei: Datei
        let schritt: Schritt
    }

    private let sperre = NSLock()
    private var zahlen: [Arbeit: Int] = [:]

    /// Nur auf dem Hauptstrang gezählt.
    func zaehlen(_ datei: Datei, _ schritt: Schritt) {
        guard Thread.isMainThread else { return }
        sperre.withLock { zahlen[Arbeit(datei: datei, schritt: schritt), default: 0] += 1 }
    }

    func zahl(_ datei: Datei, _ schritt: Schritt) -> Int {
        sperre.withLock { zahlen[Arbeit(datei: datei, schritt: schritt)] ?? 0 }
    }
}
