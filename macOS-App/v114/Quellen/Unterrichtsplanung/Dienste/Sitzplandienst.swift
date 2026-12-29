// SPDX-FileCopyrightText: 2026 Dominik Kluge
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

/// Die Sitzpläne der Klassen — in `sitzplaene.json` neben der Planung, und
/// **unter demselben Schutz** (E22): Klartext, solange die Planung Klartext
/// ist; versiegelt unter dem Datenschlüssel, sobald sie es ist; entsiegelt,
/// wenn die Verschlüsselung aufgehoben wird. Bis zum Entsperren sind die
/// Pläne **zu**, nicht leer.
///
/// Nach dem Muster des Ordnerzugriffs, ohne ihn umzubauen: Geschrieben wird
/// atomar und zurückgelesen; ein Behälter, der sich nicht schreiben lässt,
/// lässt die Pläne für die Sitzung gelten (`ungesichert` nennt den Grund),
/// der nächste Schreibanlass, das Sichern beim Beenden und der nächste Start
/// versuchen es erneut. Eine Datei, die nicht zu lesen ist, wird nicht
/// angefasst — die Pläne sind dann **gesperrt**, bis ein späterer Start sie
/// liest oder beiseitelegt; stammen sie aus einer neueren Fassung, kann erst
/// eine neuere App sie lesen. Beschädigt oder fremd versiegelt heißt: beiseitegelegt als
/// `sitzplaene-beschaedigt-`/`-fremd-<Stempel>.json`. Die Übergänge des
/// Schutzes gehen über den Übergabestand (E47): Der Dienst liefert den
/// Inhalt unter dem neuen Schutz und schaltet nach der Marke um; ein Behälter
/// unter einer älteren Hülle (aus einer Fassung davor) wird beim Öffnen still
/// neu versiegelt. Was das Lesen mit Verlust bereinigt, wird einmal gemeldet, als
/// `sitzplaene-bereinigt-<Stempel>.json` bewahrt und danach einmal geschrieben
/// (E456 a, E467) — gelingt die Kopie nicht, geht nichts über die Datei.
/// Aus einer älteren Fassung ebenso, als `sitzplaene-fassung1-<Stempel>.json`,
/// dann in Fassung 2 (E970); treffen beide Anlässe zusammen, gilt
/// `-bereinigt-` (Z-BB1-04).
///
/// Einer je Sicherungsdienst, an dessen Ablage; eine Vorschau (Prüfungen)
/// rührt die Platte nicht an.
@MainActor
@Observable
final class Sitzplandienst {

    enum Quelle: Equatable, Sendable {
        /// Die Planung liegt im Klartext — die Sitzpläne auch.
        case klartext
        /// Die Ablage liegt versiegelt, der Schlüssel ist noch zu.
        case zu
        /// Versiegelt unter dem Datenschlüssel, offen.
        case behaelter
        /// Die Datei liegt, wird aber nicht angefasst — bis ein späterer Start
        /// sie liest oder beiseitelegt, aus einer neueren Fassung bis zu einer neueren App.
        case gesperrt(String)
    }

    private(set) var quelle: Quelle = .klartext
    /// Kommt die Sperre aus einer neueren Fassung der App? Dann nennt der Hinweis keinen späteren Start, der nicht
    /// hilft (H6, E1732; E1823), ebenso das Abweisen der Verschlüsselung (H12, E1739). Gilt nur bei gesperrter
    /// `quelle`; jedes Sperren setzt es neu.
    private(set) var sperreAusNeuererFassung = false

    /// Alle Pläne je Klassen-Kennung — gilt nur, solange `schreibbar`.
    private(set) var plaene: [String: Sitzplan] = [:]

    /// Die Platte trägt nicht den Stand der Sitzung — der Grund; `nil` heißt gesichert.
    private(set) var ungesichert: String?

    /// Das Original einer verlustbehaftet oder aus einer älteren Fassung (E970) gelesenen Datei ist noch nicht
    /// bewahrt: der Name der ausstehenden Kopie. Bis sie liegt, geht nichts
    /// über die Datei — jedes Schreiben versucht die Kopie zuerst (E46).
    private(set) var ausstehendeKopie: String?

    /// Die Kopie, die erst ein Schreiben nach dem Lesen anlegte — für dessen Befund (B103, wie Z-AU6-02).
    @ObservationIgnored private var nachgeholteKopie: String?

    /// Klartext neben der versiegelten Planung liegt, und der Nutzer hat noch
    /// nicht gesagt, ob er versiegelt oder beiseitegelegt wird (E43 (b)). Bis zur
    /// Antwort trägt die Sitzung seine Pläne nicht, und nichts geht über die Datei (E1544).
    private(set) var klartextUnbestaetigt = false

    /// Die Pläne dieser Datei, solange die Antwort aussteht (E1544): Erst „Versiegeln“ nimmt sie in die Sitzung.
    @ObservationIgnored private var unbestaetigtePlaene: [String: Sitzplan]?

    /// Ohne Planung zurückgestellt (E1517): Die Datei auf der Platte ist nicht gedeutet — es steht kein Schlüssel fest,
    /// auch „kein Schlüssel“ nicht. Der Dienst bleibt dabei für einen Übergang des Schutzes fragbar (`schreibbar`,
    /// `inhalt(unter:)`); für die Oberfläche ist er zu, und geschrieben wird nichts, bis `laden`, `oeffnen` oder ein
    /// Übergang die Datei aufgenommen hat.
    private(set) var zurueckgestellt = false

    /// Was ein Übergang aus dem Zurückgestellten aufnahm (E1517): die Pläne der Datei auf der Platte. Sie gelten erst
    /// nach seiner Marke (`umschalten`) — scheitert er vorher, hat sich in der Sitzung nichts geändert.
    @ObservationIgnored private var aufgenommen: [String: Sitzplan]?
    /// Der Befund dieser Aufnahme — für die Meldung nach dem Einsetzen.
    @ObservationIgnored private var aufnahmebefund: Ladebefund?
    /// Unter dem Namen liegen Sitzpläne im Klartext, und ein Übergang legt gerade einen Schlüssel fest (E1531): Sie
    /// werden nicht übernommen. Die Datei geht unverändert in seine Generation und bleibt damit liegen.
    @ObservationIgnored private var klartextLiegt: Data?
    /// Nach der Marke eines solchen Übergangs: Die Datei ist noch nicht gelesen, und der Dienst ist gesperrt, bis
    /// `oeffnen` sie liest. Danach steht die Rückfrage (E43 (b)), und bis zur Antwort trägt die Sitzung die Pläne nicht.
    @ObservationIgnored private var klartextWartet = false

    @ObservationIgnored private let ablage: Ablage
    @ObservationIgnored private let vorschau: Bool
    @ObservationIgnored private var tresor: Tresor?

    /// Die Meldungssenke des Speichers — ein Schreibfehler, einmal je Störung.
    @ObservationIgnored var melden: @MainActor (String, Meldung.Art) -> Void = { _, _ in }
    /// Vor jedem Schreiben gefragt: Ein offener Übergang wird zuerst
    /// nachgeholt; bleibt er offen, nennt die Sperre den Grund, und die Datei
    /// bleibt, wie sie ist (E54). Gesetzt vom Sicherungsdienst.
    @ObservationIgnored var schreibsperre: (@MainActor () -> String?)?

    static let hoechstgroesse = Sitzplandatei.hoechstgroesse

    /// Die Größe der zuletzt geschriebenen Datei — und ob ihre Warnung in dieser Sitzung schon kam (E978, BB4).
    @ObservationIgnored private var geschrieben = 0
    @ObservationIgnored private var groesseGewarnt = false

    /// Ab 90 % der Lesegrenze, einmal je Sitzung: „Die Sitzpläne sind zusammen 0,93 MB groß. Ab 1 MB lassen sie sich nicht
    /// mehr sichern.“ Die Grenze bleibt 1 MB (Z-BB3-03, `Sitzplandatei.hoechstgroesse`).
    static func groessenwarnung(_ bytes: Int) -> String? {
        guard bytes >= hoechstgroesse / 10 * 9 else { return nil }
        return "Die Sitzpläne sind zusammen \(Lernendenbestand.megabyte(bytes, stellen: 2)) MB groß. Ab "
            + "\(hoechstgroesse / 1_048_576) MB lassen sie sich nicht mehr sichern."
    }

    /// Der Grund, wenn die Datei die Grenze überschritte — in der Meldung „ließen sich nicht sichern (…)“.
    static func groessengrund(_ bytes: Int) -> String {
        "die Sitzpläne wären mit \(Lernendenbestand.megabyte(bytes, stellen: 2, aufrunden: true)) MB größer als die Grenze von "
            + "\(hoechstgroesse / 1_048_576) MB"
    }

    init(ablage: Ablage, vorschau: Bool = false) {
        self.ablage = ablage
        self.vorschau = vorschau
    }

    var schreibbar: Bool {
        switch quelle {
        case .klartext, .behaelter: true
        case .zu, .gesperrt: false
        }
    }

    var sperrgrund: String? {
        if case .gesperrt(let grund) = quelle { grund } else { nil }
    }

    /// Warum gerade kein Sitzplan zu haben ist — für die Oberfläche.
    var sperrhinweis: String? {
        if zurueckgestellt { return Sitzplandienst.zurueckgestelltHinweis }
        if klartextUnbestaetigt { return Sitzplandienst.unbestaetigtHinweis }
        return switch quelle {
        case .klartext, .behaelter: nil
        case .zu: "Die Sitzpläne sind noch versiegelt. Bitte zuerst die Planung entsperren."
        case .gesperrt(let grund):
            // Aus einer neueren Fassung ohne Satz zum Start — ein Neustart hilft dort nicht (H6, E1732). Sonst als
            // eigener Satz (R14, E1728) die Wege eines späteren Starts wie in der Meldung beim Start (E1814, E1823).
            "Die Sitzpläne sind gerade nicht verfügbar\(grund.alsGrund)."
                + (sperreAusNeuererFassung ? ""
                   : " Die App kann die Sitzpläne erst bei einem späteren Start lesen oder beiseitelegen.")
        }
    }

    /// Zurückgestellt (E1517): für die Oberfläche zu — was jemand jetzt anlegte, käme nicht auf die Platte. Die
    /// Oberfläche zeigt den Hinweis an einer Klasse, also neben einer geöffneten Planung: wenn die Fassung davor
    /// gerettet ist und der unlesbare Stand noch im Weg liegt. Darum nennt er nicht „Planung anlegen oder öffnen“.
    static let zurueckgestelltHinweis = "Die Sitzpläne sind noch nicht geladen."

    /// Klartext wartet auf die Antwort (E1544): Bis dahin ist kein Sitzplan zu haben und keiner anzulegen — was jemand
    /// jetzt anlegte, ginge über die Datei, deren Pläne die Sitzung noch nicht trägt. Zu sehen ist der Hinweis erst,
    /// wenn die Rückfrage entfiel oder das Beiseitelegen scheiterte; der nächste Start fragt dann erneut (W6-19, E1602).
    static let unbestaetigtHinweis =
        "Die Sitzpläne liegen im Klartext neben der versiegelten Planung und sind noch nicht übernommen. "
        + "Beim nächsten Start fragt die App erneut."

    var hatPlaene: Bool { schreibbar && !plaene.isEmpty }

    func plan(fuer klasseId: String) -> Sitzplan? {
        schreibbar ? plaene[klasseId] : nil
    }

    // ── Lesen ─────────────────────────────────────────────────────────────

    enum Ladebefund: Equatable, Sendable {
        /// So viele Pläne liegen und sind offen.
        case geladen(Int)
        /// Keine Datei — nichts angelegt.
        case keine
        /// Klartext neben einer versiegelten Ablage: nicht stillschweigend
        /// übernommen — der Nutzer entscheidet, versiegeln oder beiseitelegen
        /// (E43 (b)); was das Lesen dabei bereinigt hat, steht in der Bilanz.
        case klartextGefunden(Int, Sitzplandatei.Bilanz, kopie: String?)
        /// Gelesen, aber mit Verlust bereinigt (B14); das Original liegt als
        /// `kopie` daneben — `nil`, wenn die Kopie misslang.
        case bereinigt(Int, Sitzplandatei.Bilanz, kopie: String?)
        /// Aus einer älteren Fassung gelesen und in die jetzige umgeschrieben (E970); das Original liegt als
        /// `kopie` daneben — `nil`, solange die Kopie aussteht: Dann wird nichts darüber geschrieben (E46).
        case umgeschrieben(Int, kopie: String?)
        /// Beschädigt, fremd versiegelt oder Behälter neben einer
        /// Klartext-Planung: beiseitegelegt unter `rettung`; die Pläne sind leer.
        case beiseitegelegt(String, rettung: String)
        /// Die Datei liegt und bleibt unangetastet; die Pläne sind gesperrt.
        case gesperrt(String)
    }

    private struct Deutung {
        var plaene: [String: Sitzplan]
        var bilanz: Sitzplandatei.Bilanz
        var huelleVeraltet: Bool
    }

    /// Der eine Weg von der Platte zu den Plänen — beim Laden und beim
    /// Zurücklesen derselbe: Behälter oder Klartext, Inhalt, Schlüssel, Datei.
    private func gedeutet(_ roh: Data, tresor: Tresor?) throws -> Deutung {
        guard Tresor.istBehaelter(roh) else {
            let (plaene, bilanz) = try Sitzplandatei.lesenMitBilanz(roh)
            return Deutung(plaene: plaene, bilanz: bilanz, huelleVeraltet: false)
        }
        guard let tresor else {
            throw Tresorfehler(art: .falscherSchluessel, text: "sie sind versiegelt, die Planung aber nicht")
        }
        let kopf = try Tresor.kopfLesen(roh)
        guard kopf.inhalt == Tresor.Inhalt.sitzplaene.rawValue else {
            throw Tresorfehler(art: .beschaedigt, text: "Behälter mit dem Inhalt „\(kopf.inhalt)“")
        }
        guard tresor.passt(zu: kopf) else {
            throw Tresorfehler(art: .falscherSchluessel, text: "mit einem anderen Schlüssel versiegelt")
        }
        let (plaene, bilanz) = try Sitzplandatei.lesenMitBilanz(try tresor.oeffnen(kopf: kopf))
        return Deutung(plaene: plaene, bilanz: bilanz,
                       huelleVeraltet: !tresor.huelleGleich(kopf, ziel: .ablage))
    }

    /// Beim Start neben einer Klartext-Planung (oder ohne Planung).
    func laden(stempel: String) -> Ladebefund {
        tresor = nil
        ungesichert = nil
        klartextUnbestaetigt = false
        zurueckstellungBeenden()
        return lesen(stempel: stempel)
    }

    /// Nach dem Entsperren: den Behälter unter dem Datenschlüssel öffnen.
    /// Klartext neben der versiegelten Ablage (aus einer früheren Fassung oder
    /// von fremder Hand) wird nicht still übernommen (E43); ein beschädigter
    /// oder fremd versiegelter Behälter wird beiseitegelegt; einer, der sich
    /// nicht lesen lässt oder aus einer neueren Fassung stammt, bleibt liegen.
    func oeffnen(mit tresor: Tresor, stempel: String) -> Ladebefund {
        self.tresor = tresor
        ungesichert = nil
        zurueckstellungBeenden()
        return lesen(stempel: stempel)
    }

    private func lesen(stempel: String) -> Ladebefund {
        let offen: Quelle = tresor == nil ? .klartext : .behaelter
        nachgeholteKopie = nil
        ausstehendeKopie = nil
        // Eine Antwort, die noch ausstand, galt der Datei, wie sie beim letzten Lesen lag (E1544).
        klartextUnbestaetigt = false
        unbestaetigtePlaene = nil
        guard !vorschau else {
            quelle = offen
            return .keine
        }
        let roh: Data
        switch ablage.sitzplaeneLesen(hoechstens: Sitzplandienst.hoechstgroesse) {
        case .keine:
            plaene = [:]
            quelle = offen
            return .keine
        case .unlesbar(let fehler):
            return sperren(fehler.localizedDescription)
        case .zuGross(let groesse):
            return beiseitelegen(grund: "mit \(groesse / 1024 / 1024) MB ungewöhnlich groß",
                                 fremd: false, stempel: stempel)
        case .daten(let daten):
            roh = daten
        }
        do {
            let deutung = try gedeutet(roh, tresor: tresor)
            // Das Original bewahren, bevor die bereinigte Fassung darüber geht —
            // gleich unten einmal (E467) oder beim nächsten Schreiben. Gelingt
            // das nicht, bleibt die Kopie ausstehend, und nichts geht über die
            // Datei (E46).
            var kopie: String?
            // Ebenso aus einer älteren Fassung, bevor sie umgeschrieben wird (E970).
            let umschreiben = !deutung.bilanz.verlust && deutung.bilanz.umzuschreiben
            if deutung.bilanz.verlust || umschreiben {
                let name = (umschreiben ? "sitzplaene-fassung1-" : "sitzplaene-bereinigt-") + "\(stempel).json"
                kopie = ablage.sitzplaeneKopieren(als: name)
                ausstehendeKopie = kopie == nil ? name : nil
            }
            if tresor != nil, !Tresor.istBehaelter(roh) {
                // Klartext neben der versiegelten Ablage: nicht stillschweigend
                // übernehmen — der Nutzer entscheidet (E43 (b)). Bis dahin trägt die Sitzung die
                // Pläne nicht (E1544): Sie warten, und erst „Versiegeln“ nimmt sie auf.
                unbestaetigtePlaene = deutung.plaene
                plaene = [:]
                quelle = offen
                klartextUnbestaetigt = true
                return .klartextGefunden(deutung.plaene.count, deutung.bilanz, kopie: kopie)
            }
            plaene = deutung.plaene
            quelle = offen
            let anzahl = plaene.count
            // Eine ältere Hülle (aus einer Fassung vor dem Übergabestand) oder ein Verlust: still neu
            // schreiben — das Original ist bewahrt, der nächste Start liest sauber (E456). Ist es danach
            // noch nicht bewahrt, sagt das der Befund — keine zweite Meldung (B103, wie Z-AU6-01).
            if deutung.huelleVeraltet || deutung.bilanz.verlust || umschreiben { ablegen(stillOhneKopie: true) }
            // Auch die Kopie aus dem zweiten Versuch beim Schreiben — nur eine, die liegt (B103, wie Z-AU6-02).
            if deutung.bilanz.verlust { return .bereinigt(anzahl, deutung.bilanz, kopie: kopie ?? nachgeholteKopie) }
            return umschreiben ? .umgeschrieben(anzahl, kopie: kopie ?? nachgeholteKopie) : .geladen(anzahl)
        } catch let fehler as Tresorfehler where fehler.art == .neuereFassung {
            return sperren(fehler.text, neuereFassung: true)
        } catch let fehler as Sitzplandatei.Fehler where fehler.art == .neuereFassung {
            return sperren(fehler.text, neuereFassung: true)
        } catch {
            return beiseitelegen(grund: error.localizedDescription,
                                 fremd: (error as? Tresorfehler)?.art == .falscherSchluessel,
                                 stempel: stempel)
        }
    }

    private func beiseitelegen(grund: String, fremd: Bool, stempel: String) -> Ladebefund {
        guard let rettung = ablage.sitzplaeneBeiseitelegen(stempel: stempel, fremd: fremd) else {
            return sperren(grund.mitZusatz("Die Rettungskopie ließ sich nicht anlegen.",
                                           sonst: "die Rettungskopie ließ sich nicht anlegen"))
        }
        plaene = [:]
        quelle = tresor == nil ? .klartext : .behaelter
        return .beiseitegelegt(grund, rettung: rettung)
    }

    /// Jeder Sperrgrund geht hier durch und steht danach ohne Steuer- und Richtungszeichen da, wie jede Meldung und
    /// Rückfrage (E1852): Er kann Text aus der Datei tragen, etwa den Inhalt eines fremden Behälterkopfs, und die Oberfläche
    /// zeigt ihn als Sperrgrund oder Sperrhinweis (F104-08 (2)). Zeilenumbrüche bleiben.
    private func sperren(_ roh: String, neuereFassung: Bool = false) -> Ladebefund {
        let grund = Planungsdatei.ohneSteuerzeichen(roh)
        plaene = [:]
        sperreAusNeuererFassung = neuereFassung
        quelle = .gesperrt(grund)
        return .gesperrt(grund)
    }

    /// Die Ablage liegt versiegelt, der Schlüssel ist noch zu.
    func schliessen() {
        quelle = .zu
        tresor = nil
        ungesichert = nil
        klartextUnbestaetigt = false
        unbestaetigtePlaene = nil
        ausstehendeKopie = nil
        plaene = [:]
        zurueckstellungBeenden()
    }

    /// Ohne Planung (E1517): nichts aufnehmen, nichts umbenennen, nichts schreiben. Der Dienst bleibt fragbar — ein
    /// Übergang des Schutzes nimmt die Datei unter seinem Schlüssel auf (`inhalt(unter:)`); ein Weg im Klartext liest
    /// sie mit `laden`. Lässt sich die Datei schon jetzt nicht lesen, ist der Dienst gesperrt wie nach `laden`: Ein
    /// Übergang lässt sie dann liegen, statt an ihr zu scheitern. Ebenso Klartext aus einer neueren Fassung der App,
    /// wie er beim Start liegt: Er bleibt liegen wie bis 2.9.5.
    func zurueckstellen() -> Ladebefund {
        tresor = nil
        ungesichert = nil
        klartextUnbestaetigt = false
        unbestaetigtePlaene = nil
        ausstehendeKopie = nil
        nachgeholteKopie = nil
        plaene = [:]
        zurueckstellungBeenden()
        if !vorschau {
            switch ablage.sitzplaeneLesen(hoechstens: Sitzplandienst.hoechstgroesse) {
            case .unlesbar(let fehler):
                return sperren(fehler.localizedDescription)
            case .daten(let roh):
                // Ohne Schlüssel zu erkennen: Klartext aus einer neueren Fassung der App. Gesperrt nimmt kein Übergang
                // die Datei mit, und keiner entfernt sie. Kommt solcher Klartext erst nach dem Start unter den Namen,
                // bewahrt ihn die Aufnahme als Kopie.
                if !Tresor.istBehaelter(roh), let grund = Sitzplandienst.grundNeuereFassung(roh) {
                    return sperren(grund, neuereFassung: true)
                }
            case .keine, .zuGross:
                break
            }
        }
        quelle = .klartext
        zurueckgestellt = true
        return .keine
    }

    /// Warum Klartext aus einer neueren Fassung der App stammt — `nil`, wenn er es nicht tut (auch beschädigt).
    private static func grundNeuereFassung(_ klartext: Data) -> String? {
        do {
            _ = try Sitzplandatei.lesenMitBilanz(klartext)
            return nil
        } catch let fehler as Sitzplandatei.Fehler where fehler.art == .neuereFassung {
            return fehler.text
        } catch {
            return nil
        }
    }

    private func zurueckstellungBeenden() {
        zurueckgestellt = false
        aufgenommen = nil
        aufnahmebefund = nil
        klartextLiegt = nil
        klartextWartet = false
    }

    /// Der Befund der Aufnahme im letzten Übergang — einmal, für die Meldung nach dem Einsetzen.
    func aufnahmebefundNehmen() -> Ladebefund? {
        defer { aufnahmebefund = nil }
        return aufnahmebefund
    }

    /// Nach einem abgewiesenen Übergang (RS-D1 Teil 3, E1888): Die Kopie, die die Aufnahme eben erst angelegt hat,
    /// bewahrt nichts — der Übergang hat das Original nicht entfernt. Die Kopie wird verworfen, solange das Original
    /// Byte für Byte so liegt wie sie; sonst bleibt sie. Bis 2.9.7 blieb sie liegen, und die nächste Übernahme legte
    /// eine zweite daneben (R2-04).
    func aufnahmeNachAbweisungVerwerfen() {
        guard case .beiseitegelegt(_, let rettung)? = aufnahmebefund else { return }
        if ablage.sitzplaeneKopieVerwerfen(rettung) { aufnahmebefund = nil }
    }

    /// Der Name der Kopie, die die Aufnahme in diesem Übergang eben erst angelegt hat — die Meldung der Sitzpläne nennt
    /// sie mit ihrem Grund, die Liste der übrigen Dateien darum nicht noch einmal (RS-B7 Teil 4, E1849).
    var frischBewahrt: String? {
        if case .beiseitegelegt(_, let rettung)? = aufnahmebefund { rettung } else { nil }
    }

    /// Was unter dem Namen der Sitzpläne liegt, soweit die App es feststellen kann.
    enum Plattenform: Equatable, Sendable {
        case behaelter, klartext, unbekannt
    }

    /// Die Form der Datei unter dem Namen der Sitzpläne — gelesen wie jedes Lesen der Ablage, gebunden und nur eine
    /// reguläre Datei (R86-05). Für den Satz nach dem Einschalten: Was versiegelt liegt, liegt nicht „im Klartext“
    /// (W9, F103-09 Teil 3a), und was sich nicht lesen lässt, hat keine Form, die der Satz nennen dürfte (V-BP7-2,
    /// E1996). Zu groß, nicht lesbar oder fort ergibt `unbekannt`. Bis 2.9.7 galt das alles als Klartext. Seit 2.9.10 auch
    /// eine Datei, die sich nicht als JSON deuten lässt: Sie ist kein Klartext, wie beim Formwächter (F104-11 (3)).
    var formAufDerPlatte: Plattenform {
        guard case .daten(let roh) = ablage.sitzplaeneLesen(hoechstens: Sitzplandienst.hoechstgroesse) else { return .unbekannt }
        switch Tresor.deuten(roh) {
        case .behaelter: return .behaelter
        case .klartext: return .klartext
        case .undeutbar: return .unbekannt
        }
    }

    /// Der Sperrgrund, solange Sitzpläne im Klartext nach einem Übergang noch nicht gelesen sind (E1531).
    static let klartextLiegtGrund = "sie liegen im Klartext neben der verschlüsselten Planung"

    /// Wahr, einmal: Der letzte Übergang ließ Sitzpläne im Klartext liegen — der Speicher öffnet sie jetzt wie nach dem
    /// Entsperren.
    func klartextWartetNehmen() -> Bool {
        defer { klartextWartet = false }
        return klartextWartet
    }

    /// Die Datei auf der Platte unter `neu` aufnehmen, ohne die Platte zu ändern (E1517) — bis auf eine Kopie, die
    /// bewahrt, was der Übergang gleich entfernt. Öffnet der Schlüssel den Behälter, gelten seine Pläne nach der Marke.
    /// Klartext, der sich lesen lässt, wird nicht übernommen (E1531): Die Datei bleibt liegen, und nach dem Übergang
    /// entscheidet der Nutzer in der Rückfrage (E43 (b)). Alles, was
    /// sich nicht aufnehmen lässt — anderer Schlüssel, beschädigt, zu groß, aus einer neueren Fassung —, bleibt als Kopie
    /// unter dem Namen einer Rettungskopie daneben: Der Übergang entfernt das Original, weil die Sitzung keine Pläne trägt.
    /// Abgewiesen wird nur, wenn sich die Kopie nicht anlegen lässt oder die Datei nicht mehr zu lesen ist.
    private func aufDerPlatteAufnehmen(unter neu: Tresor) throws {
        let stempel = Zeitrechnung.dateistempel(Pruefuhr.jetzt)
        func bewahren(_ grund: String, fremd: Bool) throws {
            let name = "sitzplaene-\(fremd ? "fremd" : "beschaedigt")-\(stempel).json"
            guard let kopie = ablage.sitzplaeneKopieren(als: name) else {
                throw Uebergangsfehler(text: "die Sitzpläne auf der Platte ließen sich nicht bewahren")
            }
            aufnahmebefund = .beiseitegelegt(grund, rettung: kopie)
        }
        let roh: Data
        switch ablage.sitzplaeneLesen(hoechstens: Sitzplandienst.hoechstgroesse) {
        case .keine:
            return
        case .unlesbar(let fehler):
            throw Uebergangsfehler(text: fehler.localizedDescription.ohneSchlusspunkt)
        case .zuGross(let groesse):
            try bewahren("mit \(groesse / 1024 / 1024) MB ungewöhnlich groß", fremd: false)
            return
        case .daten(let daten):
            roh = daten
        }
        do {
            let deutung = try gedeutet(roh, tresor: Tresor.istBehaelter(roh) ? neu : nil)
            // Klartext, der sich lesen lässt (E1531): nicht übernommen. Ob er versiegelt wird, entscheidet der Nutzer
            // in der Rückfrage nach dem Übergang (E43 (b)) — hier bleibt die Datei, wie sie liegt.
            guard Tresor.istBehaelter(roh) else {
                klartextLiegt = roh
                return
            }
            // Verlust oder ältere Fassung: Das Original bewahrt `originalBewahren` gleich danach (E46, E970).
            let umschreiben = !deutung.bilanz.verlust && deutung.bilanz.umzuschreiben
            if deutung.bilanz.verlust || umschreiben {
                let name = (umschreiben ? "sitzplaene-fassung1-" : "sitzplaene-bereinigt-") + "\(stempel).json"
                ausstehendeKopie = name
                aufnahmebefund = deutung.bilanz.verlust ? .bereinigt(deutung.plaene.count, deutung.bilanz, kopie: name)
                                                        : .umgeschrieben(deutung.plaene.count, kopie: name)
            }
            aufgenommen = deutung.plaene
        } catch let fehler as Tresorfehler where fehler.art == .neuereFassung {
            // Ebenso eine Hülle aus einer neueren Fassung: ohne „… bleibt unangetastet“, denn die Datei liegt danach
            // als Kopie daneben (E1814).
            try bewahren("aus einer neueren Fassung der App", fremd: false)
        } catch let fehler as Sitzplandatei.Fehler where fehler.art == .neuereFassung {
            // Der Grund ohne den Rat des Lesers („bitte die App aktualisieren“): Die Meldung rät selbst, und zwar anders.
            try bewahren("aus einer neueren Fassung der App", fremd: false)
        } catch {
            try bewahren(error.localizedDescription.ohneSchlusspunkt,
                         fremd: (error as? Tresorfehler)?.art == .falscherSchluessel)
        }
    }

    // ── Schreiben ─────────────────────────────────────────────────────────

    enum Schreibbefund: Equatable {
        case gelungen
        case nichtGeschrieben(String)
        /// Atomar abgelegt, aber nicht bestätigt.
        case ungeprueft(String)

        var grund: String? {
            switch self {
            case .gelungen: nil
            case .nichtGeschrieben(let grund), .ungeprueft(let grund): grund
            }
        }
    }

    /// Erst das Original bewahren (E46): Liegt die Datei nicht mehr, gibt es
    /// nichts zu bewahren; sonst geht ohne Kopie nichts darüber.
    private func originalBewahren() throws {
        guard let name = ausstehendeKopie else { return }
        if !FileManager.default.fileExists(atPath: ablage.sitzplaene.path) {
            ausstehendeKopie = nil
            return
        }
        if let kopie = ablage.sitzplaeneKopieren(als: name) {
            ausstehendeKopie = nil
            nachgeholteKopie = kopie
            // Der Befund einer Aufnahme trägt den vorgesehenen Namen; bei belegtem Namen liegt die Kopie seit 2.9.8
            // unter einem Zähler (F103-06). Die Meldung nennt, wo sie liegt (Z-BP2-07, E1905).
            if kopie != name {
                switch aufnahmebefund {
                case .bereinigt(let anzahl, let bilanz, let vorgesehen)? where vorgesehen == name:
                    aufnahmebefund = .bereinigt(anzahl, bilanz, kopie: kopie)
                case .umgeschrieben(let anzahl, let vorgesehen)? where vorgesehen == name:
                    aufnahmebefund = .umgeschrieben(anzahl, kopie: kopie)
                default:
                    break
                }
            }
            return
        }
        throw Uebergangsfehler(text: "das Original ist noch nicht bewahrt — die Kopie „\(name)“ ließ sich nicht anlegen")
    }

    /// Die Datei im Speicher bauen und prüfen — Klartext oder Behälter unter
    /// `tresor`, in der Grenze, die das Lesen anlegt. Derselbe Weg für das
    /// Schreiben und für die Generation eines Übergangs. Ohne Pläne `nil`.
    private func dateiBauen(unter tresor: Tresor?, aus vorgabe: [String: Sitzplan]? = nil) throws -> Data? {
        // Ab hier meint `plaene` die Vorgabe eines Übergangs oder, ohne sie, die Pläne der Sitzung.
        let plaene = vorgabe ?? self.plaene
        guard !plaene.isEmpty else { return nil }
        let klartext = try Sitzplandatei.schreiben(plaene)
        guard try Sitzplandatei.lesen(klartext) == plaene else {
            throw Uebergangsfehler(text: "die Sitzpläne weichen beim Zurücklesen vom Geschriebenen ab")
        }
        let daten = try tresor.map { try $0.versiegeln(klartext, inhalt: .sitzplaene, ziel: .ablage) } ?? klartext
        guard daten.count <= Sitzplandienst.hoechstgroesse else {
            throw Uebergangsfehler(text: Self.groessengrund(daten.count))
        }
        return daten
    }

    /// Bauen, atomar ablegen, über denselben Weg wie das Lesen zurücklesen und
    /// vergleichen. Ohne Pläne liegt keine Datei.
    private func schreiben() -> Schreibbefund {
        guard !vorschau else { return .gelungen }
        // Zurückgestellt (E1517): Die Datei auf der Platte ist nicht gedeutet — nichts geht über sie, nichts entfernt sie.
        guard !zurueckgestellt else { return .nichtGeschrieben("die Sitzpläne sind zurückgestellt und noch nicht gelesen") }
        // Klartext wartet auf die Antwort (E1544): Die Sitzung trägt seine Pläne nicht — ein Schreiben ersetzte sie.
        guard !klartextUnbestaetigt else {
            return .nichtGeschrieben("die Frage zu den Sitzplänen ist noch offen: versiegeln oder beiseitelegen")
        }
        if let grund = schreibsperre?() { return .nichtGeschrieben(grund) }
        // Vor dem Bewahren wie vor dem Schreiben: Was versiegelt liegt, wird
        // nicht durch Klartext ersetzt und nicht entfernt (E72).
        if let sperre = Ablage.formwaechter(ablage.sitzplaene, tresor: tresor) {
            return .nichtGeschrieben(sperre.grund)
        }
        do { try originalBewahren() } catch { return .nichtGeschrieben(error.localizedDescription) }
        var abgelegt = false
        do {
            guard let daten = try dateiBauen(unter: tresor) else {
                geschrieben = 0
                ablage.sitzplaeneEntfernen()
                return FileManager.default.fileExists(atPath: ablage.sitzplaene.path)
                    ? .nichtGeschrieben("die leere Datei ließ sich nicht entfernen") : .gelungen
            }
            try ablage.sitzplaeneSchreiben(daten)
            abgelegt = true
            geschrieben = daten.count
            guard case .daten(let roh) = ablage.sitzplaeneLesen(hoechstens: Sitzplandienst.hoechstgroesse) else {
                return .ungeprueft("nicht zurücklesbar")
            }
            guard try gedeutet(roh, tresor: tresor).plaene == plaene else {
                return .ungeprueft("auf der Platte liegt ein anderer Stand")
            }
            return .gelungen
        } catch {
            return abgelegt ? .ungeprueft(error.localizedDescription) : .nichtGeschrieben(error.localizedDescription)
        }
    }

    /// Ob das, was auf der Platte liegt, beim nächsten Start als Stand gälte:
    /// dieselbe Form wie die Sitzung — Klartext neben Klartext, Behälter unter
    /// diesem Schlüssel. Sonst legte der nächste Start die Datei beiseite, und
    /// die Meldung darf ihn nicht versprechen (B02).
    private var standAufDerPlatteGilt: Bool {
        guard case .daten(let roh) = ablage.sitzplaeneLesen(hoechstens: Sitzplandienst.hoechstgroesse) else {
            return true
        }
        guard Tresor.istBehaelter(roh) else { return tresor == nil }
        guard let tresor, let kopf = try? Tresor.kopfLesen(roh) else { return false }
        return tresor.passt(zu: kopf)
    }

    /// Schreiben und den Grund festhalten — gemeldet einmal je Störung. `stillOhneKopie`: Ist das
    /// Original danach noch nicht bewahrt, sagt das der Befund beim Lesen (B103, wie Z-AU6-01).
    private func ablegen(stillOhneKopie: Bool = false) {
        guard schreibbar else { return }
        if let grund = schreiben().grund {
            if ungesichert == nil, !(stillOhneKopie && ausstehendeKopie != nil) {
                // RS-B11 (A15, E1873): gebaut wie der Satz zu den Lernendendaten.
                melden("Die Sitzpläne ließen sich nicht sichern\(grund.alsGrund). Die App behält sie und versucht es "
                       + "beim nächsten Schreiben und beim Beenden erneut"
                       + (standAufDerPlatteGilt
                          ? ". Nach einem Neustart lädt die App den zuletzt gesicherten Stand."
                          : ". Die Datei auf der Platte hat eine andere Form und würde nach einem Neustart nicht "
                            + "geladen — bitte vor dem Beenden noch einmal übernehmen."),
                       .warnung)
            }
            ungesichert = grund
        } else {
            ungesichert = nil
            if !groesseGewarnt, let warnung = Self.groessenwarnung(geschrieben) {
                groesseGewarnt = true
                melden(warnung, .warnung)
            }
        }
    }

    /// E43 (b), Antwort „Versiegeln“: die Pläne in die Sitzung nehmen (E1544) und unter den Schlüssel bringen.
    func klartextVersiegeln() {
        guard klartextUnbestaetigt else { return }
        if let unbestaetigtePlaene { plaene = unbestaetigtePlaene }
        unbestaetigtePlaene = nil
        klartextUnbestaetigt = false
        ablegen()
    }

    /// E43 (b), Antwort „Beiseitelegen“: die Datei als
    /// `sitzplaene-unerwartet-<Stempel>.json` ins Register, die Pläne leer.
    /// Liefert den Namen der Kopie; `nil`, wenn die Datei im Weg bleibt — dann
    /// bleibt auch die Frage offen, der nächste Start stellt sie erneut.
    func klartextBeiseitelegen(stempel: String) -> String? {
        guard klartextUnbestaetigt else { return nil }
        guard let name = ablage.sitzplaeneBeiseitelegen(als: "sitzplaene-unerwartet-\(stempel).json") else {
            return nil
        }
        klartextUnbestaetigt = false
        unbestaetigtePlaene = nil
        ausstehendeKopie = nil
        plaene = [:]
        ungesichert = nil
        return name
    }

    /// Ein Stand, den die Platte nicht trägt, noch einmal — beim Sichern und
    /// beim Beenden (B10).
    func nachholen() {
        guard schreibbar, ungesichert != nil else { return }
        ablegen()
    }

    /// Den Plan einer Klasse setzen oder mit `nil` entfernen. Liefert den
    /// Grund, wenn die Platte ihn nicht trägt — der Plan gilt dann für die Sitzung.
    @discardableResult
    func setzen(_ plan: Sitzplan?, fuer klasseId: String) -> String? {
        guard schreibbar, !zurueckgestellt, !klartextUnbestaetigt else { return sperrhinweis }
        if let plan {
            var stand = plan
            stand.klasseId = klasseId
            stand.geaendert = Zeitrechnung.jetztAlsZeitstempel()
            plaene[klasseId] = stand
        } else {
            guard plaene.removeValue(forKey: klasseId) != nil else { return nil }
        }
        ablegen()
        return ungesichert
    }

    /// Klassen sind fort (entfernt, nicht übernommen): ihre Pläne mit.
    @discardableResult
    func entfernen(klassen: Set<String>) -> String? {
        guard schreibbar else { return sperrhinweis }
        let vorher = plaene.count
        plaene = plaene.filter { !klassen.contains($0.key) }
        guard plaene.count != vorher else { return nil }
        ablegen()
        return ungesichert
    }

    /// Wie viele Tische an diese Personen gebunden sind — für die Rückfrage (E304).
    /// `klassen`: nur die Pläne dieser Klassen — der Abgleich (C) lässt verwaiste Pläne aus (Z-AS5a-05).
    func bindungen(an personen: Set<String>, in klassen: Set<String>? = nil) -> Int {
        plaene.filter { klassen?.contains($0.key) ?? true }.values
            .reduce(0) { $0 + $1.tische.filter { personen.contains($0.lernender) }.count }
    }

    /// In wie vielen Plänen ein Tisch an diese Personen gebunden ist — für den Satz der Rückfrage (E899 b).
    func plaeneMitBindungen(an personen: Set<String>) -> Int {
        plaene.values.filter { $0.tische.contains { !$0.lernender.isEmpty && personen.contains($0.lernender) } }.count
    }

    /// Die Kennungen aller gebundenen Personen — für den Abgleich mit der Jahresdatei (C, E325).
    func gebundene(in klassen: Set<String>? = nil) -> Set<String> {
        Set(plaene.filter { klassen?.contains($0.key) ?? true }.values
            .flatMap { $0.tische.map(\.lernender) }.filter { !$0.isEmpty })
    }

    /// Endgültig gelöschte Personen: ihre Bindungen an Tischen gehen, der Name
    /// am Tisch bleibt (E304, W1-07). Geschrieben nur, wenn sich etwas ändert.
    @discardableResult
    func bindungenLoesen(_ personen: Set<String>, in klassen: Set<String>? = nil) -> String? {
        guard schreibbar, !personen.isEmpty else { return nil }
        var neu = plaene
        for (klasse, plan) in plaene where klassen?.contains(klasse) ?? true {
            var geloest = plan
            for stelle in geloest.tische.indices where personen.contains(geloest.tische[stelle].lernender) {
                geloest.tische[stelle].lernender = ""
            }
            if geloest != plan {
                geloest.geaendert = Zeitrechnung.jetztAlsZeitstempel()
                neu[klasse] = geloest
            }
        }
        guard neu != plaene else { return nil }
        plaene = neu
        ablegen()
        return ungesichert
    }

    /// Endgültig gelöschte Personen, für die „Löschen und Tisch(e) entfernen“ gewählt war (AY6a, E884 b): Die an sie
    /// gebundenen Tische gehen aus den Plänen; alle übrigen behalten Platz, Name und Bindung — die Lücke bleibt, bis jemand
    /// einen Tisch von Hand dorthin schiebt. Geschrieben nur, wenn sich etwas ändert.
    @discardableResult
    func tischeEntfernen(_ personen: Set<String>) -> String? {
        guard schreibbar, !personen.isEmpty else { return nil }
        var neu = plaene
        for (klasse, plan) in plaene {
            var ohne = plan
            ohne.tische.removeAll { !$0.lernender.isEmpty && personen.contains($0.lernender) }
            if ohne != plan {
                ohne.geaendert = Zeitrechnung.jetztAlsZeitstempel()
                neu[klasse] = ohne
            }
        }
        guard neu != plaene else { return nil }
        plaene = neu
        ablegen()
        return ungesichert
    }

    /// Was die Folgen der Lernendenverwaltung an den Plänen ändern: wer aus welchen Plänen geht, wessen Name in
    /// welchen Plänen nachgeführt wird (E367, E390) — für Meldung und Frage gezählt nach Personen und Plänen.
    struct Folgen: Equatable, Sendable {
        var entfernt: Set<String> = []
        var entferntIn: Set<String> = []
        var nachgefuehrt: Set<String> = []
        var nachgefuehrtIn: Set<String> = []

        var istLeer: Bool { entfernt.isEmpty && nachgefuehrt.isEmpty }
    }

    /// Was „Übernehmen“ im Blatt „Lernende“ an den Plänen ändert (E367, E390): je Klasse die Tische der Personen
    /// entfernen, die die dort gebundene Lerngruppe verlassen haben; danach an gebundenen Tischen die Namen
    /// nachführen, wo noch der übernommene steht. Geschrieben einmal, nur wenn sich etwas ändert.
    @discardableResult
    func verwaltungFolgen(entfernen: [String: Set<String>], namen: [String: Sitzplan.Namenswechsel]) -> Folgen {
        let (neu, folgen) = verwaltungFolgenRechnen(entfernen: entfernen, namen: namen)
        guard neu != plaene else { return Folgen() }
        plaene = neu
        ablegen()
        return folgen
    }

    /// Dieselben Folgen, gezählt, ohne zu schreiben — für die Frage beim Beenden (E495).
    func verwaltungFolgenVorschau(entfernen: [String: Set<String>], namen: [String: Sitzplan.Namenswechsel]) -> Folgen {
        verwaltungFolgenRechnen(entfernen: entfernen, namen: namen).folgen
    }

    private func verwaltungFolgenRechnen(entfernen: [String: Set<String>], namen: [String: Sitzplan.Namenswechsel])
        -> (plaene: [String: Sitzplan], folgen: Folgen) {
        guard schreibbar, !entfernen.isEmpty || !namen.isEmpty else { return (plaene, Folgen()) }
        var neu = plaene
        var folgen = Folgen()
        for (klasse, plan) in plaene {
            // Erst entfernen, dann nachführen: Ein Tisch, der geht, zählt nicht als nachgeführt.
            let gehen = entfernen[klasse] ?? []
            let ohne = plan.ohneTische(von: gehen)
            let nach = ohne.plan.mitNachgefuehrtenNamen(namen)
            guard ohne.zahl + nach.zahl > 0 else { continue }
            if ohne.zahl > 0 {
                folgen.entfernt.formUnion(plan.tische.map(\.lernender).filter { !$0.isEmpty && gehen.contains($0) })
                folgen.entferntIn.insert(klasse)
            }
            if nach.zahl > 0 {
                for (vorher, danach) in zip(ohne.plan.tische, nach.plan.tische) where vorher.name != danach.name {
                    folgen.nachgefuehrt.insert(danach.lernender)
                }
                folgen.nachgefuehrtIn.insert(klasse)
            }
            var geaendert = nach.plan
            geaendert.geaendert = Zeitrechnung.jetztAlsZeitstempel()
            neu[klasse] = geaendert
        }
        return (neu, folgen)
    }

    /// „Neue Planung“: Die Pläne der übernommenen Klassen folgen der neuen
    /// Kennung, alle übrigen werden entfernt.
    @discardableResult
    func umschreiben(zuordnung: [String: String]) -> String? {
        guard schreibbar else { return sperrhinweis }
        var neu: [String: Sitzplan] = [:]
        for (alt, plan) in plaene {
            guard let ziel = zuordnung[alt] else { continue }
            neu[ziel] = plan.mitKlasse(ziel)
        }
        guard neu != plaene else { return nil }
        plaene = neu
        ablegen()
        return ungesichert
    }

    /// Pläne, deren Klasse die Planung nicht kennt (E41): weg, aber nicht
    /// verloren — vorher als `sitzplaene-verwaist-<Stempel>.json` ins Register,
    /// in der Form der Sitzung (Klartext oder Behälter). Ohne Rettungskopie
    /// wird nichts entfernt. Liefert, wie viele gingen, und den Namen der Kopie — oder, seit 2.9.8, wie viele blieben,
    /// weil sich die Rettungskopie nicht schreiben ließ, mit dem Grund (F103-06: bis dahin kam der Fehler nicht zurück,
    /// und niemand meldete ihn).
    func aufraeumen(behalte klassen: Set<String>, stempel: String)
        -> (entfernt: Int, kopie: String?, gescheitert: (anzahl: Int, grund: String)?) {
        guard schreibbar else { return (0, nil, nil) }
        let verwaiste = plaene.filter { !klassen.contains($0.key) }
        guard !verwaiste.isEmpty else { return (0, nil, nil) }
        var kopie: String?
        if !vorschau {
            do {
                let klartext = try Sitzplandatei.schreiben(verwaiste)
                let daten = try tresor.map { try $0.versiegeln(klartext, inhalt: .sitzplaene, ziel: .ablage) } ?? klartext
                kopie = try ablage.sitzplaeneRettungSchreiben(daten, als: "sitzplaene-verwaist-\(stempel).json")
            } catch {
                return (0, nil, (verwaiste.count, error.localizedDescription))
            }
        }
        plaene = plaene.filter { klassen.contains($0.key) }
        ablegen()
        return (verwaiste.count, kopie, nil)
    }

    // ── Der Übergang des Schutzes (E47): Inhalt liefern, dann umschalten ──
    // Geschrieben wird im Übergang nichts hier: Der Übergangsdienst legt die
    // Datei als Zwilling daneben und setzt sie nach der Marke ein.

    /// Ein neues Schuljahr: Seine Sitzpläne warnen beim nächsten Schreiben neu, wie die Jahresdatei (Z-BB4-05,
    /// Z-BB8-W1-B2).
    func nachJahreswechsel() { groesseGewarnt = false }

    /// Die Sitzpläne unter `neu` (Klartext bei `nil`), im Speicher gebaut und
    /// geprüft. `nil`: keine Pläne — nach dem Übergang liegt keine Datei.
    /// Eine Ausnahme (E1531): Liegt zurückgestellt lesbarer Klartext unter dem Namen, kommt die Datei unverändert
    /// zurück — der Übergang setzt dieselben Byte wieder ein, und nach ihm entscheidet der Nutzer (E43 (b)).
    /// Wirft, wenn die Pläne zu oder gesperrt sind (ihre Datei gehört dann
    /// nicht in die Generation), wenn Klartext noch auf die Antwort des
    /// Nutzers wartet (E43 — kein Übergang versiegelt, was er nicht bestätigt
    /// hat, F04) oder das Original einer verlustbehaftet oder aus einer älteren Fassung gelesenen Datei noch
    /// nicht bewahrt ist (E46) — die Kopie wird zuvor noch einmal versucht.
    func inhalt(unter neu: Tresor?) throws -> Data? {
        guard schreibbar else {
            throw Uebergangsfehler(text: quelle == .zu ? "noch nicht entsperrt" : (sperrgrund ?? "gesperrt"))
        }
        guard !klartextUnbestaetigt else {
            throw Uebergangsfehler(text: "die Frage zu den Sitzplänen ist noch offen: versiegeln oder beiseitelegen")
        }
        // Zurückgestellt (E1517): Die Datei auf der Platte ist noch nicht gedeutet, und jetzt steht der Schlüssel fest.
        // Ohne diesen Schritt trüge der Übergang sie zum Entfernen ein — die Sitzung hat ja keine Pläne. Was ein früherer,
        // abgewiesener Übergang aufnahm, gilt nicht mehr.
        if zurueckgestellt, !vorschau {
            aufgenommen = nil
            aufnahmebefund = nil
            klartextLiegt = nil
            ausstehendeKopie = nil
            guard let neu else { throw Uebergangsfehler(text: "die Sitzpläne sind zurückgestellt und noch nicht gelesen") }
            try aufDerPlatteAufnehmen(unter: neu)
            // Klartext (E1531): die Datei, wie sie liegt — die Generation setzt dieselben Byte wieder ein.
            if let klartextLiegt { return klartextLiegt }
        }
        if !vorschau { try originalBewahren() }
        return try dateiBauen(unter: neu, aus: zurueckgestellt ? aufgenommen : nil)
    }

    /// Nach der Marke, vor dem Einsetzen der Generation: Sie trägt die Pläne unter
    /// `neu` (Klartext bei `nil`) — Schlüssel und Quelle der Sitzung folgen.
    /// Nichts wird geschrieben. Eine Ausnahme (E1531): Lag zurückgestellt lesbarer Klartext unter dem Namen, trägt
    /// die Generation ihn unverändert — der Dienst ist danach gesperrt, bis `oeffnen` die Datei liest. Eine offene
    /// Frage zu Klartext (E43) bleibt offen — `inhalt(unter:)` lässt keinen Übergang über sie hinweg. Zu oder
    /// gesperrt bleibt, was es war: Die Datei war nicht in der Generation.
    func umschalten(auf neu: Tresor?) {
        guard schreibbar else { return }
        tresor = neu
        quelle = neu == nil ? .klartext : .behaelter
        ungesichert = nil
        // Was dieser Übergang aus dem Zurückgestellten aufnahm, gilt ab jetzt (E1517).
        if zurueckgestellt, let aufgenommen { plaene = aufgenommen }
        // Klartext lag unter dem Namen (E1531): nichts übernommen. Gesperrt, bis `oeffnen` die Datei liest — bleibt das
        // Einsetzen unvollendet, geht bis zum nächsten Start nichts über sie.
        if zurueckgestellt, klartextLiegt != nil {
            sperreAusNeuererFassung = false
            quelle = .gesperrt(Sitzplandienst.klartextLiegtGrund)
            klartextWartet = true
        }
        klartextLiegt = nil
        aufgenommen = nil
        zurueckgestellt = false
    }
}
